import Foundation
import UserNotifications

/// Un aviso que llega como tarjeta de Focus, con el color de la persona, y no como los dibuja el iPhone.
struct AlertCard: Equatable {
    typealias State = DayActivityAttributes.ContentState

    /// El aviso del iPhone al que reemplaza: si la tarjeta no se pudo poner, llega ese.
    let request: String
    let fireDate: Date
    let state: State
    /// Lo que leen el Apple Watch y VoiceOver.
    let title: String
    let body: String

    init(request: String, fireDate: Date, state: State, title: String, body: String) {
        (self.request, self.fireDate, self.state, self.title, self.body) = (request, fireDate, state, title, body)
    }

    init(_ request: UNNotificationRequest, at fireDate: Date, state: State) {
        self.init(request: request.identifier, fireDate: fireDate, state: state, title: request.content.title, body: request.content.body)
    }

    // MARK: Qué muestra

    /// Una actividad: hasta cuándo, si se sabe, y el botón, si es algo que hace la persona. `fireDate`: a qué hora llega, para decir
    /// lo de ese aviso.
    static func state(_ event: FocusEvent, at fireDate: Date? = nil) -> State {
        State(now: WidgetFeed.activity(event), done: canBeDone(event) ? DoneWord.of(event.title) : nil, isAway: event.isAway ? true : nil,
              note: fireDate.flatMap { note(FocusAlerts.note(of: event, at: $0), FocusAlerts.extra(of: event, at: $0)) })
    }

    /// Lo que hay que leer además del nombre y la hora. En la tarjeta caben dos renglones.
    static func note(_ note: String?, _ extra: String?) -> String? {
        let parts = ([note.map(Handy.title)].compactMap { $0 } + (extra ?? "").components(separatedBy: "\n")).filter { !$0.isEmpty }
        // Con tres cosas, una por renglón dejaba afuera la última.
        return parts.isEmpty ? nil : parts.joined(separator: parts.count > 2 ? ". " : "\n")
    }

    /// Las que llevan el botón: un recordatorio, y lo que hace la persona y no tiene hora de término, como «Buscar a mi hermano».
    /// «Dentista» o «Clase» pasan solas: ahí se lee cuánto queda. Lo que es de otro calendario se marca allá, menos una entrega.
    static func canBeDone(_ event: FocusEvent) -> Bool {
        guard event.effectiveSource == .local || event.isDelivery else { return false }
        if event.isReminder == true { return true }
        guard event.knownEnd == nil, case .action = SpokenTitle(event.title) else { return false }
        return true
    }

    /// Una tarea que vence.
    static func state(_ task: FocusTask, dueAt: Date) -> State { due(task.id, task.title, at: dueAt) }

    /// Con Focus abierto, lo que trae un aviso del iPhone.
    static func state(_ alert: AlertPayload) -> State {
        if alert.kind == .task { return due(alert.id, alert.title, at: alert.moment) }
        return State(now: .init(id: alert.id, title: alert.title, start: alert.moment, end: alert.end, kind: alert.section.rawValue, pointInTime: alert.end == nil),
                     done: alert.canBeDone ? DoneWord.of(alert.title) : nil, isAway: alert.isAway ? true : nil, note: note(alert.note, alert.extra))
    }

    private static func due(_ id: UUID, _ title: String, at date: Date) -> State {
        State(now: .init(id: id, title: title, start: date, end: nil, kind: EventSection.reminder.rawValue, pointInTime: true), done: DoneWord.of(title), isTask: true)
    }

    /// Las dos dicen lo mismo. Al guardar la agenda, una hora pierde sus decimales de segundo («en 5 minutos» los trae): sin este margen,
    /// al volver a arrancar parecía otra cosa y se quitaba.
    static func isSame(_ one: State, _ other: State) -> Bool {
        func near(_ a: Date?, _ b: Date?) -> Bool {
            guard let a, let b else { return a == nil && b == nil }
            return abs(a.timeIntervalSince(b)) < 1
        }
        func same(_ a: WidgetSnapshot.Event?, _ b: WidgetSnapshot.Event?) -> Bool {
            guard var a, let b else { return a == nil && b == nil }
            guard near(a.start, b.start), near(a.end, b.end) else { return false }
            (a.start, a.end) = (b.start, b.end)
            return a == b
        }
        var rest = one
        (rest.now, rest.next, rest.before) = (other.now, other.next, other.before)
        return rest == other && same(one.now, other.now) && same(one.next, other.next) && same(one.before, other.before)
    }

    // MARK: Cuáles caben

    /// La tarjeta se lee con el iPhone bloqueado. Quien pidió en los Ajustes del iPhone que los avisos no digan de qué son, o que no
    /// salgan ahí, sigue con los del iPhone.
    static func isWelcome(previews: UNShowPreviewsSetting, lockScreen: UNNotificationSetting) -> Bool { previews != .never && lockScreen != .disabled }

    /// Las que deja tener el iPhone a la vez, entre puestas y en espera.
    static let limit = 5
    /// Cada vez que se abre Focus se vuelven a elegir; más lejos que esto no hace falta mirar.
    static let horizon: TimeInterval = 48 * 3600

    /// Las próximas. De cada cosa van todas o ninguna: «en 10 min» de una forma y «ahora» de otra no parecería lo mismo.
    static func fitting(_ cards: [AlertCard], room: Int, now: Date) -> [AlertCard] {
        let near = cards.filter { $0.fireDate > now && $0.fireDate.timeIntervalSince(now) <= horizon }.sorted { ($0.fireDate, $0.request) < ($1.fireDate, $1.request) }
        let counts = Dictionary(grouping: near, by: \.state.now.id).mapValues(\.count)
        var chosen = Set<UUID>(), seen = Set<UUID>(), free = room
        for thing in near.map(\.state.now.id) where seen.insert(thing).inserted {
            guard let count = counts[thing], count <= free else { continue }
            chosen.insert(thing)
            free -= count
        }
        return near.filter { chosen.contains($0.state.now.id) }
    }

    // MARK: Cuánto ocupa la isla

    /// Lo que se alcanza a ver arriba antes de dejar libre la isla.
    static let isle: TimeInterval = 12

    /// Una sigue contando si falta una hora o menos para que empiece, o para que llegue la siguiente de lo mismo. Las demás dejan libre
    /// la isla y esperan en la pantalla de bloqueo, con su botón. `next`: cuándo llega otra de lo mismo.
    static func keepsCounting(_ state: State, next: Date?, now: Date) -> Bool {
        if let next, next.timeIntervalSince(now) <= DayActivityPlan.ahead { return true }
        return state.now.end != nil && state.now.start.timeIntervalSince(now) <= DayActivityPlan.ahead
    }

    /// Ya no hay nada que mirar ahí: terminó, o pasó demasiado rato.
    static func isOver(_ event: WidgetSnapshot.Event, now: Date) -> Bool { (event.end ?? event.start.addingTimeInterval(DayActivityText.rest)) <= now }

    // MARK: El aviso de respaldo

    /// El mismo aviso, para un minuto y medio después. El que se repite solo también, hasta que la tarjeta llegue. `nil` si no se puede
    /// correr: pasada la medianoche serían otro día.
    static func backup(of request: UNNotificationRequest, for fireDate: Date, calendar: Calendar = .current) -> UNNotificationRequest? {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent, let trigger = request.trigger as? UNCalendarNotificationTrigger else { return nil }
        content.userInfo[AlertBackup.key] = fireDate.timeIntervalSince1970
        guard trigger.repeats else {
            return UNNotificationRequest(identifier: request.identifier, content: content, trigger: FocusAlerts.trigger(at: fireDate.addingTimeInterval(AlertBackup.delay)))
        }
        // De qué día es lo saca de la hora en que suena (`SeriesDay.current`).
        let moment = fireDate.addingTimeInterval(Double(content.userInfo[SeriesDay.leadKey] as? Int ?? 0) * 60)
        guard let beat = AlertBackup.moved(trigger.dateComponents, by: AlertBackup.delay), calendar.isDate(moment, inSameDayAs: moment.addingTimeInterval(AlertBackup.delay)) else { return nil }
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: beat, repeats: true))
    }

    /// A qué hora tenía que llegar la tarjeta de un respaldo que está por sonar. Mientras no llegue, ese aviso no se toca.
    static func missed(_ request: UNNotificationRequest, now: Date) -> Date? {
        guard let at = AlertBackup.date(of: request), at <= now, now < at.addingTimeInterval(AlertBackup.delay + 5) else { return nil }
        return at
    }

    /// Sin tarjeta, el aviso vuelve a su hora. `nil`: no respaldaba a ninguna, o esa hora ya pasó.
    static func usual(_ request: UNNotificationRequest, now: Date) -> UNNotificationRequest? {
        guard let at = AlertBackup.date(of: request), at > now else { return nil }
        return AlertBackup.restored(request) ?? alone(request, info: request.content.userInfo, trigger: FocusAlerts.trigger(at: at))
    }

    /// El mismo aviso, ahora: la tarjeta que tenía que llegar quedó en blanco. Si se repite solo, este es el de hoy.
    static func atOnce(_ request: UNNotificationRequest) -> UNNotificationRequest? {
        guard let at = AlertBackup.date(of: request) else { return nil }
        let id = request.trigger?.repeats == true ? "\(request.identifier)-\(Int(at.timeIntervalSince1970))" : request.identifier
        return alone(request, id: id, info: SeriesDay.current(request.content.userInfo, deliveredAt: at), trigger: nil)
    }

    private static func alone(_ request: UNNotificationRequest, id: String? = nil, info: [AnyHashable: Any], trigger: UNNotificationTrigger?) -> UNNotificationRequest? {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return nil }
        content.userInfo = info
        content.userInfo[AlertBackup.key] = nil
        // El archivo del dibujo era del que se quita.
        content.attachments = []
        return UNNotificationRequest(identifier: id ?? request.identifier, content: content, trigger: trigger)
    }
}
