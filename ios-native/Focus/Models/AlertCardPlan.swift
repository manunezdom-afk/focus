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

    /// Una actividad: hasta cuándo, si se sabe, y el botón, si es algo que hace la persona.
    static func state(_ event: FocusEvent) -> State {
        State(now: WidgetFeed.activity(event), done: canBeDone(event) ? DoneWord.of(event.title) : nil)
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
                     done: alert.canBeDone ? DoneWord.of(alert.title) : nil)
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

    /// Ningún aviso puede perderse: el del iPhone queda puesto para un poco después. Cuando la tarjeta llega, Focus despierta y lo quita.
    static let backupDelay: TimeInterval = 90
    /// A qué hora llegaba la tarjeta que respalda.
    static let backupKey = "card"

    /// El mismo aviso, para un minuto y medio después. El que se repite solo también, hasta que la tarjeta llegue. `nil` si no se puede
    /// correr: pasada la medianoche serían otro día.
    static func backup(of request: UNNotificationRequest, for fireDate: Date, calendar: Calendar = .current) -> UNNotificationRequest? {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent, let trigger = request.trigger as? UNCalendarNotificationTrigger else { return nil }
        content.userInfo[backupKey] = fireDate.timeIntervalSince1970
        guard trigger.repeats else {
            return UNNotificationRequest(identifier: request.identifier, content: content, trigger: FocusAlerts.trigger(at: fireDate.addingTimeInterval(backupDelay)))
        }
        // De qué día es lo saca de la hora en que suena (`SeriesDay.current`).
        let moment = fireDate.addingTimeInterval(Double(content.userInfo[SeriesDay.leadKey] as? Int ?? 0) * 60)
        guard let beat = moved(trigger.dateComponents, by: backupDelay), calendar.isDate(moment, inSameDayAs: moment.addingTimeInterval(backupDelay)) else { return nil }
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: beat, repeats: true))
    }

    /// El que se repite vuelve a su hora: el de hoy ya llegó como tarjeta.
    static func restored(_ request: UNNotificationRequest) -> UNNotificationRequest? {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent, let trigger = request.trigger as? UNCalendarNotificationTrigger, trigger.repeats,
              content.userInfo.removeValue(forKey: backupKey) != nil, let beat = moved(trigger.dateComponents, by: -backupDelay) else { return nil }
        // El archivo del dibujo era del que se quita.
        content.attachments = []
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: beat, repeats: true))
    }

    /// Solo dentro del mismo día: pasada la medianoche serían otro día de la semana y otro día del mes.
    static func moved(_ beat: DateComponents, by seconds: TimeInterval) -> DateComponents? {
        guard let hour = beat.hour, let minute = beat.minute else { return nil }
        let total = hour * 3600 + minute * 60 + (beat.second ?? 0) + Int(seconds)
        guard (0..<86_400).contains(total) else { return nil }
        var result = beat
        (result.hour, result.minute, result.second) = (total / 3600, total / 60 % 60, total % 60)
        return result
    }

    /// A qué hora tenía que llegar la tarjeta de un respaldo que está por sonar. Mientras no llegue, ese aviso no se toca.
    static func missed(_ request: UNNotificationRequest, now: Date) -> Date? {
        guard let at = (request.content.userInfo[backupKey] as? Double).map(Date.init(timeIntervalSince1970:)), at <= now, now < at.addingTimeInterval(backupDelay + 5) else { return nil }
        return at
    }
}
