import CoreLocation
import Foundation
import UserNotifications
import Combine
import WidgetKit

extension Notification.Name {
    /// Llegó un aviso con Focus abierto.
    static let focusNotificationDelivered = Notification.Name("focus.notification.delivered")
    /// Alguien tocó «Listo» o «Hecho» en un aviso: hay marcas por aplicar.
    static let focusOutsideMarks = Notification.Name("focus.outside.marks")
}

/// Nombres, botones y armado de los avisos. Sin estado y fuera del actor
/// principal: el sistema responde a los botones de un aviso desde donde quiera,
/// también con Focus cerrado.
enum FocusAlerts {
    /// Avisos de actividades de la agenda.
    static let eventReminderPrefix = "focus-reminder-event-"
    /// Un aviso que la persona pospuso. Uno por actividad o pendiente.
    static let snoozePrefix = "focus-snooze-"
    /// Volvió con un encargo. Llega en el momento: no pasa por la cola que se rearma.
    static let errandPrefix = "focus-errand-"
    /// Los descansos y el final de una sesión de foco. Los pone y los quita `FocusSessionCenter`.
    static let sessionPrefix = "focus-session-"

    static let eventCategory = "focus.event"
    /// La de algo que queda en otra parte: trae «Cómo llegar».
    static let awayCategory = "focus.event.away"
    static let leaveCategory = "focus.leave"
    /// La de algo que es llamar o escribirle a alguien: trae ese botón primero. Una por tipo de aviso y por forma.
    static func reachCategory(_ base: String, _ way: Reach.Way) -> String { base + (way == .write ? ".write" : ".call") }
    static let reminderCategory = "focus.reminder"
    static let taskCategory = "focus.task"
    /// «Cada vez que llegue…»: marcarla hecha la apagaría para siempre, así que no lleva «Hecho».
    static let placeCategory = "focus.place"
    static let alarmCategory = "focus.alarm"
    static let noteCategory = "focus.note"
    /// Un mensaje que ofrece algo.
    static let offerCategory = "focus.note.offer"

    /// Cuántas veces seguidas suena una alarma que llega como notificación: unos 4 minutos.
    /// El sonido dura 28 segundos, y el iPhone no acepta uno de más de 30.
    static let rings = 8
    static let ringEvery: TimeInterval = 30
    /// Las próximas alarmas que se repiten; las demás suenan una vez hasta que les toque.
    static let ringingAlarms = 3
    /// Si la alarma del iPhone no sonó, o nadie la detuvo, un minuto después avisa Focus.
    static let backupDelay: TimeInterval = 60
    static let backupRings = 3

    static let snoozeAction = "focus.action.snooze10"
    static let snoozeLongAction = "focus.action.snooze60"
    static let doneAction = "focus.action.done"
    static let stopAction = "focus.action.stop"
    static let moreLikeThisAction = "focus.action.more"
    static let lessLikeThisAction = "focus.action.less"
    static let yesAction = "focus.action.yes"
    static let routeAction = "focus.action.route"
    static let reachAction = "focus.action.reach"

    static func snoozeMinutes(for action: String) -> Int? {
        switch action {
        case snoozeAction: return 10
        case snoozeLongAction: return 60
        default: return nil
        }
    }

    /// Los botones de cada tipo de aviso. Abren Focus solo el «sí» a lo que ofrece, porque ahí se lee lo que contesta, y los que pasan de
    /// largo a otra app: «Cómo llegar», «Llamar» y «Escribir».
    static func categories(route words: String = "Cómo llegar") -> Set<UNNotificationCategory> {
        func action(_ id: String, _ title: String, _ symbol: String) -> UNNotificationAction {
            UNNotificationAction(identifier: id, title: title, options: [],
                                 icon: UNNotificationActionIcon(systemImageName: symbol))
        }
        let soon = action(snoozeAction, "Posponer 10 min", "clock")
        let later = action(snoozeLongAction, "Posponer 1 hora", "clock.arrow.circlepath")
        let opinions = [action(moreLikeThisAction, "Más así", "hand.thumbsup"), action(lessLikeThisAction, "Menos así", "hand.thumbsdown")]
        let yes = UNNotificationAction(identifier: yesAction, title: DayNote.yes, options: .foreground, icon: UNNotificationActionIcon(systemImageName: "checkmark"))
        let route = UNNotificationAction(identifier: routeAction, title: words, options: .foreground,
                                         icon: UNNotificationActionIcon(systemImageName: "arrow.triangle.turn.up.right.diamond"))
        let done = action(doneAction, "Listo", "checkmark.circle"), made = action(doneAction, "Hecho", "checkmark.circle")
        let reaching = [Reach.Way.call, .write].flatMap { way in
            let reach = UNNotificationAction(identifier: reachAction, title: way == .write ? "Escribir" : "Llamar", options: .foreground,
                                             icon: UNNotificationActionIcon(systemImageName: way == .write ? "message" : "phone"))
            return [(eventCategory, [reach, soon]), (reminderCategory, [reach, done, soon]), (taskCategory, [reach, made, soon])].map {
                UNNotificationCategory(identifier: reachCategory($0.0, way), actions: $0.1, intentIdentifiers: [])
            }
        }
        return Set(reaching).union([
            UNNotificationCategory(identifier: eventCategory, actions: [soon], intentIdentifiers: []),
            UNNotificationCategory(identifier: awayCategory, actions: [route, soon], intentIdentifiers: []),
            UNNotificationCategory(identifier: leaveCategory, actions: [route], intentIdentifiers: []),
            // Quitar el aviso también la detiene: Focus tiene que enterarse.
            UNNotificationCategory(identifier: alarmCategory, actions: [action(stopAction, "Detener", "stop.circle"), soon],
                                   intentIdentifiers: [], options: .customDismissAction),
            UNNotificationCategory(identifier: reminderCategory,
                                   actions: [done, soon, later], intentIdentifiers: []),
            UNNotificationCategory(identifier: taskCategory,
                                   actions: [made, soon, later], intentIdentifiers: []),
            UNNotificationCategory(identifier: placeCategory, actions: [soon, later], intentIdentifiers: []),
            UNNotificationCategory(identifier: noteCategory, actions: opinions, intentIdentifiers: []),
            UNNotificationCategory(identifier: offerCategory, actions: [yes] + opinions, intentIdentifiers: []),
        ])
    }

    /// Un aviso que el iPhone repite solo, para siempre: uno por serie y anticipación, o uno por día de la semana.
    struct Repeating: Equatable {
        let rule: RepeatRule
        let lead: Int
        let beat: DateComponents
        let next: Date
        /// Cuándo sonaría el del día que sirve de modelo.
        var usual: Date { rule.model.startTime.addingTimeInterval(-Double(lead) * 60) }
    }

    static func repeatingRequest(_ alert: Repeating, owner: String, style: NovaPersonality, name: String?, closing: String? = nil) -> UNNotificationRequest {
        // El texto es el de cualquiera de las veces. Los datos se ponen al día cuando suena (`SeriesDay.current`).
        let model = alert.rule.model
        let first = eventRequest(for: model, at: alert.usual, owner: owner, style: style, name: name, closing: closing)
        let content = (first.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        content.userInfo[SeriesDay.key] = alert.rule.id.uuidString
        content.userInfo[SeriesDay.leadKey] = alert.lead
        content.threadIdentifier = alert.rule.id.uuidString
        return UNNotificationRequest(identifier: repeatingID(alert), content: content, trigger: UNCalendarNotificationTrigger(dateMatching: alert.beat, repeats: true))
    }

    static func repeatingID(_ alert: Repeating) -> String { "\(eventReminderPrefix)\(alert.rule.id.uuidString)-siempre-\(alert.lead)-\(alert.beat.weekday ?? 0)" }
    static func eventID(_ event: FocusEvent, at fireDate: Date) -> String { eventReminderPrefix + event.id.uuidString + "-" + String(Int(fireDate.timeIntervalSince1970)) }
    static func taskID(_ task: FocusTask) -> String { TaskAlert.identifierPrefix + task.id.uuidString }

    static func isOurs(_ identifier: String) -> Bool {
        [eventReminderPrefix, snoozePrefix, TaskAlert.identifierPrefix, MorningSummary.identifierPrefix,
         ProactiveAdvice.identifierPrefix, DayNote.identifierPrefix, LeaveAlert.identifierPrefix, BirthdayAlert.identifierPrefix, PlannedPlaceAlert.identifierPrefix].contains { identifier.hasPrefix($0) }
    }

    static func trigger(at date: Date) -> UNCalendarNotificationTrigger {
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second, .timeZone], from: date)
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }

    static func category(for payload: AlertPayload) -> String {
        if payload.isAlarm { return alarmCategory }
        // «Buscar a mi hermano» también se marca desde el aviso, salvo que lo que haga falta ahí sea cómo llegar.
        let base = payload.kind == .task ? taskCategory : payload.isReminder || payload.canBeDone && !payload.isAway ? reminderCategory : eventCategory
        if let reach = Reach.of(payload.title) { return reachCategory(base, reach.way) }
        return base == eventCategory && payload.isAway ? awayCategory : base
    }

    /// El aviso tal como se verá si suena en `fireDate`.
    static func content(for payload: AlertPayload, firingAt fireDate: Date, closing: String? = nil) -> UNMutableNotificationContent {
        let text = payload.text(firingAt: fireDate, closing: closing)
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.subtitle = text.subtitle
        content.body = payload.isAlarm ? text.body + "\nToca este aviso para que deje de sonar." : text.body
        content.sound = payload.isAlarm ? UNNotificationSound(named: UNNotificationSoundName("alarma.caf")) : .default
        content.userInfo = payload.userInfo
        content.categoryIdentifier = category(for: payload)
        // Los avisos de una misma actividad se apilan juntos.
        content.threadIdentifier = payload.id.uuidString
        AlertPicture.mark(content, AlertPicture.look(for: payload, firingAt: fireDate))
        return content
    }

    /// Lo que la persona pidió recordar en ese aviso: «llevar el informe».
    static func note(of event: FocusEvent, at fireDate: Date) -> String? {
        let offset = NotificationCopy.minutes(from: fireDate, to: event.startTime)
        let note = event.reminderOffsets?.firstIndex(of: offset).flatMap { event.reminderNote(at: $0) }
        return note?.isEmpty == false ? note : nil
    }

    /// Lo que Focus le agrega: qué llevar, mientras todavía sirve, y qué tiene pendiente con quien va a ver.
    static func extra(of event: FocusEvent, at fireDate: Date) -> String? {
        let parts = [fireDate < event.startTime ? event.toTake : nil, event.extra].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }

    private static func payload(for event: FocusEvent, at fireDate: Date, owner: String, style: NovaPersonality, name: String?) -> AlertPayload {
        let note = note(of: event, at: fireDate), place = event.placeLabel
        return AlertPayload(
            kind: .event, id: event.id, owner: owner, title: event.title, moment: event.startTime, end: event.knownEnd,
            section: event.section, isReminder: event.isReminder == true, style: style,
            name: PersonalGreeting.preferred(name), note: note, extra: extra(of: event, at: fireDate),
            location: place?.isEmpty == false ? place : nil, isAlarm: event.alarm == true,
            isAway: event.isAway, canBeDone: AlertCard.canBeDone(event)
        )
    }

    static func eventRequest(for event: FocusEvent, at fireDate: Date, owner: String, style: NovaPersonality,
                             name: String?, closing: String? = nil, endsSeries: Bool = false, offersMore: Bool = true) -> UNNotificationRequest {
        let payload = payload(for: event, at: fireDate, owner: owner, style: style, name: name)
        let content = content(for: payload, firingAt: fireDate, closing: closing)
        if let series = event.seriesID { content.userInfo[SeriesDay.key] = series.uuidString }
        // Quien solo ve los avisos no se entera de que los de todos los días se acaban.
        if endsSeries, fireDate >= event.startTime {
            content.body = [content.body, "Es el último de esta serie" + (offersMore ? ": abre Focus si quieres seguir." : ".")]
                .filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return UNNotificationRequest(identifier: eventID(event, at: fireDate), content: content, trigger: trigger(at: fireDate))
    }

    /// Una de las veces que se repite una alarma, con el mismo texto que la primera.
    static func ringRequest(_ ring: Ring, for event: FocusEvent, owner: String, style: NovaPersonality,
                            name: String?, closing: String? = nil) -> UNNotificationRequest {
        let first = eventRequest(for: event, at: ring.alarm, owner: owner, style: style, name: name, closing: closing)
        return repeated(first.content, of: ring.alarm, as: "\(first.identifier)-\(Int(ring.fireDate.timeIntervalSince(ring.alarm)))",
                        trigger: trigger(at: ring.fireDate))
    }

    private static func repeated(_ content: UNNotificationContent, of alarm: Date, as identifier: String,
                                 trigger: UNNotificationTrigger) -> UNNotificationRequest {
        let copy = (content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        copy.userInfo[AlarmRings.key] = alarm.timeIntervalSince1970
        return UNNotificationRequest(identifier: identifier, content: copy, trigger: trigger)
    }

    struct Ring: Equatable {
        let eventID: UUID
        /// La hora de la alarma, y cuándo suena esta vez.
        let alarm: Date
        let fireDate: Date
    }

    private static func payload(for task: FocusTask, alert: TaskAlert, owner: String, style: NovaPersonality, name: String?) -> AlertPayload {
        AlertPayload(kind: .task, id: task.id, owner: owner, title: task.title, moment: alert.dueAt, style: style, name: PersonalGreeting.preferred(name))
    }

    static func taskRequest(for task: FocusTask, alert: TaskAlert, owner: String, style: NovaPersonality,
                            name: String?, closing: String? = nil) -> UNNotificationRequest {
        UNNotificationRequest(identifier: taskID(task),
                              content: content(for: payload(for: task, alert: alert, owner: owner, style: style, name: name), firingAt: alert.fireDate, closing: closing),
                              trigger: trigger(at: alert.fireDate))
    }

    // MARK: Con qué termina cada uno

    /// El nombre de un aviso en `ClosingBook`: cambia con su hora, así que lo que se mueve o se repite toma otra frase.
    static func closingKey(_ id: UUID, at date: Date) -> String { "\(id.uuidString)-\(Int(date.timeIntervalSince1970))" }
    static func closingKey(_ alert: Repeating) -> String { closingKey(alert.rule.id, at: alert.next) + "-\(alert.lead)" }

    /// Los que esperan una frase, con las que les sirven.
    static func waiting(_ share: LocalNotificationService.Share, events: [UUID: FocusEvent], tasks: [UUID: FocusTask],
                        style: NovaPersonality) -> [ClosingBook.Waiting] {
        var result: [String: ClosingBook.Waiting] = [:]
        func ask(_ key: String, _ payload: AlertPayload, from fireDate: Date, at date: Date) {
            let lines = payload.closings(firingAt: fireDate)
            if !lines.isEmpty { result[key] = .init(alert: key, at: date, lines: lines) }
        }
        func ask(_ id: UUID, at date: Date) {
            guard let event = events[id] else { return }
            ask(closingKey(id, at: date), payload(for: event, at: date, owner: "", style: style, name: nil), from: date, at: date)
        }
        for alert in share.alerts {
            switch alert {
            case .event(let id, let date): ask(id, at: date)
            case .task(let due):
                guard let task = tasks[due.taskID] else { continue }
                ask(closingKey(due.taskID, at: due.fireDate), payload(for: task, alert: due, owner: "", style: style, name: nil), from: due.fireDate, at: due.fireDate)
            }
        }
        for ring in share.rings { ask(ring.eventID, at: ring.alarm) }
        for alert in share.repeating {
            ask(closingKey(alert), payload(for: alert.rule.model, at: alert.usual, owner: "", style: style, name: nil), from: alert.usual, at: alert.next)
        }
        return result.values.sorted { ($0.at, $0.alert) < ($1.at, $1.alert) }
    }

    /// Un mensaje de Focus: sin título, para que se lea como quien escribe.
    static func noteRequest(_ note: DayNote, owner: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.body = note.text.ownClock
        content.sound = .default
        content.threadIdentifier = "focus-day-notes"
        content.categoryIdentifier = note.isAnOffer ? offerCategory : noteCategory
        content.userInfo = ["note": note.id.uuidString, "owner": owner]
        return UNNotificationRequest(identifier: DayNote.identifierPrefix + note.id.uuidString, content: content, trigger: trigger(at: note.at))
    }

    /// Llega en el momento, o a `date` si no es hora de escribirle.
    static func errandRequest(_ errand: Errand, at date: Date? = nil) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        let alert = Errands.alert(errand)
        (content.title, content.body) = (alert.title, alert.body.ownClock)
        content.sound = .default
        content.threadIdentifier = "focus-errands"
        content.userInfo = ["errand": errand.id.uuidString]
        return UNNotificationRequest(identifier: errandPrefix + errand.id.uuidString, content: content, trigger: date.map(trigger(at:)))
    }

    /// Silencioso: se queda esperando en la pantalla de bloqueo sin interrumpir.
    static func summaryRequest(_ summary: MorningSummary, owner: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = summary.text.title
        content.subtitle = summary.text.subtitle
        content.body = summary.text.body
        content.interruptionLevel = .passive
        content.threadIdentifier = "focus-summary"
        content.userInfo = ["summary": summary.id, "owner": owner]
        return UNNotificationRequest(identifier: summary.id, content: content, trigger: trigger(at: summary.fireDate))
    }

    /// El mismo aviso, vuelto a armar para dentro de `minutes`: el texto
    /// dice lo que será cierto a esa hora («Empieza ahora», «Venció a las…»).
    static func snoozedRequest(from info: [AnyHashable: Any], minutes: Int, now: Date) -> UNNotificationRequest? {
        guard minutes > 0, var payload = AlertPayload(userInfo: info) else { return nil }
        // Un rato después, «Llegaste a tu casa» ya no viene al caso.
        if payload.arrival != nil { payload.arrival = "Te lo recuerdo de nuevo" }
        let interval = Double(minutes) * 60, date = now.addingTimeInterval(interval)
        return UNNotificationRequest(
            identifier: snoozePrefix + payload.id.uuidString,
            content: self.content(for: payload, firingAt: date, closing: ClosingBook.pick(payload.closings(firingAt: date), for: payload.id, at: date)),
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        )
    }

    /// Lo mismo, y si es una alarma, con todas sus repeticiones.
    static func snoozedRequests(from info: [AnyHashable: Any], minutes: Int, now: Date) -> [UNNotificationRequest] {
        guard let first = snoozedRequest(from: info, minutes: minutes, now: now) else { return [] }
        guard AlertPayload(userInfo: info)?.isAlarm == true else { return [first] }
        let wait = Double(minutes) * 60, alarm = now.addingTimeInterval(wait)
        return (0..<rings).map { turn in
            repeated(first.content, of: alarm, as: turn == 0 ? first.identifier : "\(first.identifier)-\(Int(alarm.timeIntervalSince1970))-\(turn)",
                     trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait + Double(turn) * ringEvery, repeats: false))
        }
    }

    /// Al tocarlo lleva a la actividad, igual que su recordatorio.
    static func leaveRequest(_ alert: LeaveAlert, owner: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default
        content.userInfo = ["eventId": alert.eventID.uuidString, "owner": owner]
        content.categoryIdentifier = leaveCategory
        AlertPicture.mark(content, symbol: "arrow.triangle.turn.up.right.diamond")
        return UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger(at: alert.fireDate))
    }

    static func birthdayRequest(_ alert: BirthdayAlert, owner: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default
        content.userInfo = ["owner": owner]
        AlertPicture.mark(content, symbol: "gift")
        return UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger(at: alert.fireDate))
    }

    /// Al llegar al lugar o al salir de él. Cuándo pasa lo nota el iPhone, también con Focus cerrado.
    static func placeRequest(_ planned: PlannedPlaceAlert, owner: String, style: NovaPersonality, name: String?) -> UNNotificationRequest {
        let payload = AlertPayload(kind: .task, id: planned.alert.taskID, owner: owner, title: planned.title, moment: planned.alert.createdAt,
                                   style: style, name: PersonalGreeting.preferred(name), arrival: planned.alert.headline)
        let content = content(for: payload, firingAt: planned.alert.createdAt)
        if planned.alert.always { content.categoryIdentifier = placeCategory }
        return UNNotificationRequest(identifier: planned.id, content: content,
                                     trigger: UNLocationNotificationTrigger(region: planned.region, repeats: planned.alert.always))
    }

    /// Un aviso pospuesto sigue en pie mientras aquello exista, siga sin
    /// hacer y no haya cambiado de hora.
    static func snoozeStillValid(_ info: [AnyHashable: Any], owner: String, events: [UUID: FocusEvent],
                                 tasks: [UUID: FocusTask], calendar: Calendar = .current) -> Bool {
        guard let payload = AlertPayload(userInfo: info), payload.owner == owner else { return false }
        switch payload.kind {
        case .event:
            guard let event = events[payload.id], event.status != .done, event.status != .cancelled else { return false }
            return abs(event.startTime.timeIntervalSince(payload.moment)) < 1
        case .task:
            if payload.arrival != nil { return tasks[payload.id]?.done == false }
            guard let task = tasks[payload.id], !task.done,
                  let due = TaskAlert.dueMoment(of: task, calendar: calendar) else { return false }
            return abs(due.timeIntervalSince(payload.moment)) < 1
        }
    }

    enum Planned: Equatable {
        case event(id: UUID, fireDate: Date)
        case task(TaskAlert)

        var fireDate: Date {
            switch self {
            case .event(_, let date): return date
            case .task(let alert): return alert.fireDate
            }
        }
        var id: UUID {
            switch self {
            case .event(let id, _): return id
            case .task(let alert): return alert.taskID
            }
        }
    }

    /// Avisos de actividades y de pendientes en una sola fila, los más
    /// próximos primero: el iPhone guarda una cantidad limitada.
    static func plannedAlerts(reminders: [LocalNotificationService.PlannedReminder], tasks: [TaskAlert],
                              capacity: Int) -> [Planned] {
        let all = reminders.map { Planned.event(id: $0.eventID, fireDate: $0.fireDate) } + tasks.map(Planned.task)
        return Array(all.sorted {
            if $0.fireDate != $1.fireDate { return $0.fireDate < $1.fireDate }
            return $0.id.uuidString < $1.id.uuidString
        }.prefix(max(0, capacity)))
    }

    /// El aviso que sigue ya no hace falta, y los demás días sí: hasta que se abra Focus, van uno por uno.
    private static func spare(_ event: String, from queued: UNNotificationRequest, calendar: Calendar = .current) {
        // El que respalda a una tarjeta vuelve primero a su hora.
        let request = AlertBackup.restored(queued) ?? queued, info = request.content.userInfo
        guard info[SeriesDay.leadKey] != nil, let trigger = request.trigger as? UNCalendarNotificationTrigger, trigger.repeats,
              let next = trigger.nextTriggerDate(), SeriesDay.current(info, deliveredAt: next)["eventId"] as? String == event else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
        var date = next, days: [UNNotificationRequest] = []
        for _ in 0..<14 {
            guard let later = calendar.nextDate(after: date, matching: trigger.dateComponents, matchingPolicy: .nextTime) else { break }
            date = later
            let content = (request.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
            content.userInfo = SeriesDay.current(info, deliveredAt: later)
            // El archivo del dibujo es del que se quitó: cada uno lleva el suyo.
            content.attachments = []
            days.append(UNNotificationRequest(identifier: "\(request.identifier)-\(Int(later.timeIntervalSince1970))", content: content, trigger: Self.trigger(at: later)))
        }
        AlertPicture.put(days)
    }

    /// «Listo» o «Hecho» en un aviso: deja la marca en la cola que la app
    /// aplica al abrirse y quita lo que quedara programado para lo mismo.
    static func markDone(_ payload: AlertPayload, now: Date) {
        WidgetBridge.mark(id: payload.id, owner: payload.owner, isEvent: payload.kind == .event, now: now,
                          in: WidgetBridge.defaults)
        WidgetCenter.shared.reloadAllTimelines()
        let key = payload.kind == .event ? "eventId" : "taskId", value = payload.id.uuidString
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            let ids = requests.filter { $0.content.userInfo[key] as? String == value && $0.content.userInfo[SeriesDay.leadKey] == nil }.map(\.identifier)
            if !ids.isEmpty { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids) }
            // Algo que se repite solo y todavía iba a avisar de esto mismo hoy («una hora antes y a la hora»).
            for request in requests { spare(value, from: request) }
        }
        DispatchQueue.main.async { NotificationCenter.default.post(name: .focusOutsideMarks, object: nil) }
    }
}

/// «Más así» o «Menos así» tocado en el aviso de un mensaje, sin abrir Focus. Espera aquí a
/// que la app lo aplique.
struct NoteVote: Codable, Equatable {
    let note: UUID
    let owner: String
    let liked: Bool
    let at: Date

    private static let key = "focus.v2.noteVotes"

    static func all(in defaults: UserDefaults) -> [NoteVote] {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([NoteVote].self, from: $0) } ?? []
    }

    static func add(_ vote: NoteVote, to defaults: UserDefaults = .standard) {
        save(Array((all(in: defaults).filter { $0.note != vote.note } + [vote]).suffix(40)), to: defaults)
    }

    /// Los de esta cuenta salen de la espera; los de otra siguen ahí.
    static func take(owner: String, from defaults: UserDefaults) -> [NoteVote] {
        let votes = all(in: defaults), mine = votes.filter { $0.owner == owner }
        if !mine.isEmpty { save(votes.filter { $0.owner != owner }, to: defaults) }
        return mine
    }

    private static func save(_ votes: [NoteVote], to defaults: UserDefaults) {
        if votes.isEmpty { defaults.removeObject(forKey: key) } else { defaults.set(try? JSONEncoder().encode(votes), forKey: key) }
    }
}

/// Local notification queue: event reminders, alerts for tasks that are about
/// to be due, the morning summary, suggestions and Focus's own messages. All of it
/// works from the device's snapshot, including while offline.
@MainActor
final class LocalNotificationService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {

    static let shared = LocalNotificationService()

    /// Todo lo que Focus quiere tener en la cola de avisos del iPhone.
    struct QueuePlan {
        /// Actividades de Focus (vacío si los avisos están apagados).
        var events: [FocusEvent] = []
        /// Avisos de una actividad a la que no se le eligió ninguno.
        var standardAlerts = EventAlertStyle.beforeAndStart.offsets
        /// Actividades que ya suenan como alarma: no avisan dos veces.
        var alarms: Set<UUID> = []
        /// Pendientes: de aquí salen los avisos de vencimiento.
        var tasks: [FocusTask] = []
        var advice: [ProactiveAdvice] = []
        var summaries: [MorningSummary] = []
        /// Lo que Focus escribe durante el día, ya redactado.
        var notes: [DayNote] = []
        var birthdays: [BirthdayAlert] = []
        /// Al llegar a un lugar o al salir de él.
        var places: [PlannedPlaceAlert] = []
        /// «Es hora de salir», con el tiempo de viaje ya calculado.
        var departures: [LeaveAlert] = []
        /// Estilo elegido para el asistente: da el tono de los avisos.
        var style: NovaPersonality = .focus
        var name: String? = nil
        /// Las series que Focus de verdad va a ofrecer seguir.
        var offeredSeries: Set<UUID> = []
        /// Lo que se repite para siempre: sus avisos los repite el iPhone, sin ocupar un lugar por día.
        var repeats: [RepeatRule] = []
        /// Los próximos llegan como tarjeta de Focus, en el color de la persona (`AlertCards`).
        var cards = false
    }

    private struct QueueSnapshot {
        let revision = UUID()
        let owner: String
        /// Cuenta a la que pertenecen las marcas de «Listo» y «Hecho».
        let markOwner: String
        let plan: QueuePlan
    }
    /// Los avisos por lugar que tenía el iPhone antes de esta vuelta (`nil`: sin permiso no se sabe), los que tiene ahora y de
    /// qué cuenta son.
    var onPlaces: ((_ before: Set<String>?, _ after: Set<String>, _ owner: String) -> Void)?
    private var latest: QueueSnapshot?
    private var syncing = false
    private var revision = UUID()

    struct AdviceTap: Equatable {
        let destination: ProactiveAdvice.Destination
        let taskID: UUID?
        let expiresAt: Date
        let owner: String
    }
    @Published var pendingAdviceTap: AdviceTap?

    /// Toque en el aviso de un pendiente: lleva a ese pendiente.
    struct TaskTap: Equatable {
        let taskID: UUID
        let owner: String
    }
    @Published var pendingTaskTap: TaskTap?

    /// Toque en el aviso de una actividad: lleva a esa actividad.
    struct EventTap: Equatable {
        /// Sin actividad en el resumen de la mañana y en el aviso de un cumpleaños.
        let eventID: UUID?
        let owner: String?
        var isBirthday = false
        /// Tocó «Cómo llegar», o el aviso de que es hora de salir.
        var wantsRoute = false
    }
    @Published var pendingEventTap: EventTap?

    /// Tocó «Llamar» o «Escribir» en el aviso de «Llamar al dentista».
    struct ReachTap: Equatable {
        let title: String
        let owner: String
    }
    @Published var pendingReach: ReachTap?

    /// Toque en un mensaje de Focus: abre la conversación en ese mensaje.
    struct NoteTap: Equatable {
        let noteID: UUID
        let owner: String
        /// Tocó «Sí, hazlo».
        var accepts = false

        /// Solo tocar el aviso o su «Sí, hazlo» abren Focus.
        init?(action: String, info: [AnyHashable: Any]) {
            guard [UNNotificationDefaultActionIdentifier, FocusAlerts.yesAction].contains(action),
                  let id = (info["note"] as? String).flatMap(UUID.init(uuidString:)), let owner = info["owner"] as? String else { return nil }
            (noteID, self.owner, accepts) = (id, owner, action == FocusAlerts.yesAction)
        }
    }
    @Published var pendingNoteTap: NoteTap?
    /// Toque en el aviso de un encargo: abre la pestaña Focus.
    @Published var pendingErrandTap: UUID?
    /// Toque en el aviso de una sesión de foco: la abre.
    @Published var pendingSessionTap: UUID?
    /// El aviso que tocó sale del centro de notificaciones: se guarda aquí mientras Focus siga abierto.
    private var touched: (alert: NovaService.HeardAlert, owner: String)?

    private override init() {
        super.init()
        // Registramos self como delegate ANTES de que llegue ninguna
        // notificación. Sin delegate, iOS suprime el banner cuando la app
        // está en foreground — el usuario crearía un recordatorio, lo
        // dejaría arriba y la notif nunca se vería.
        //
        // El delegate se accede vía singleton: al primer touch de
        // `LocalNotificationService.shared` (boot bootstrap, Ajustes,
        // addEvent), iOS recibe el binding.
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories(FocusAlerts.categories())
    }

    private var routeWords = "Cómo llegar"
    /// El botón dice con qué app va: «Ir con Waze».
    func nameRoute(_ words: String) {
        guard words != routeWords else { return }
        routeWords = words
        UNUserNotificationCenter.current().setNotificationCategories(FocusAlerts.categories(route: words))
    }

    // MARK: - Identifier convention

    static func identifier(for eventId: UUID) -> String {
        FocusAlerts.eventReminderPrefix + eventId.uuidString
    }

    // MARK: - Authorization

    /// Pide permiso al usuario (alert/badge/sound). Si ya está autorizado,
    /// devuelve `.authorized` inmediato sin mostrar prompt.
    ///
    /// `provisional: false` — pedimos permiso explícito porque queremos
    /// que la notificación realmente alerte al usuario (no entrega
    /// silenciosa). Si el usuario rechaza, `currentStatus()` devolverá
    /// `.denied` y el caller mostrará un mensaje.
    @discardableResult
    func requestAuthorization() async -> UNAuthorizationStatus {
        #if DEBUG
        if let status = Self.testStatus { Self.testRequests += 1; return status }
        #endif
        let center = UNUserNotificationCenter.current()
        let current = await center.notificationSettings().authorizationStatus
        // Si ya hay decisión, respetamos. iOS no muestra prompt dos veces.
        if current != .notDetermined {
            return current
        }
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
            if granted {
                // Recién concedido → aprovechar para pedir el device token
                // de APNs (push remotas). Sin esto, el token solo se pedía
                // en el próximo relanzamiento de la app.
                await PushRegistrationService.shared.registerIfAuthorized()
            }
            return granted ? .authorized : .denied
        } catch {
            // El request falló por una razón rara (raro). Tratamos como denied.
            return .denied
        }
    }

    /// Estado actual del permiso. No bloquea ni dispara prompt.
    func currentStatus() async -> UNAuthorizationStatus {
        #if DEBUG
        if let status = Self.testStatus { return status }
        if CommandLine.arguments.contains("--notifications=denied") { return .denied }
        #endif
        return await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    #if DEBUG
    static var testStatus: UNAuthorizationStatus?
    static var testRequests = 0
    #endif

    // MARK: - Scheduling

    struct PlannedReminder: Equatable {
        let eventID: UUID
        let fireDate: Date
    }

    /// iOS keeps a finite pending queue. Select the nearest reminders globally,
    /// rather than allowing a distant recurrence to occupy all available slots.
    static func plannedWindow(events: [FocusEvent], now: Date, capacity: Int = 64,
                              standard: [Int] = EventAlertStyle.beforeAndStart.offsets) -> [PlannedReminder] {
        let candidates = events.filter { $0.status != .done && $0.status != .cancelled }
            .flatMap { event in
                plannedFireDates(for: event, now: now, standard: standard).map { PlannedReminder(eventID: event.id, fireDate: $0) }
            }
            .sorted {
                if $0.fireDate != $1.fireDate { return $0.fireDate < $1.fireDate }
                return $0.eventID.uuidString < $1.eventID.uuidString
            }
        return Array(candidates.prefix(max(0, min(64, capacity))))
    }

    /// One writer owns the device queue. If another edit arrives during an
    /// await, drain the newest account snapshot before this writer exits.
    func synchronize(_ plan: QueuePlan) async {
        let snapshot = QueueSnapshot(owner: FocusLocalStore.scopedStorageKey(for: "advice"),
                                     markOwner: FocusLocalStore.scopedStorageKey(for: "widget"), plan: plan)
        revision = snapshot.revision
        latest = snapshot
        guard !syncing else { return }
        syncing = true
        defer { syncing = false }
        while let next = latest {
            latest = nil
            await reconcile(next)
        }
    }

    /// Solo avisos de actividades y consejos, con el estilo por defecto.
    func synchronizeReminders(for events: [FocusEvent], advice: [ProactiveAdvice] = []) async {
        await synchronize(QueuePlan(events: events, advice: advice))
    }

    // MARK: Lo que se acaba de anotar

    /// Si el iPhone deja avisar, según lo último que dijo.
    var isAllowed = false
    private var known: (owner: String, plan: QueuePlan)?

    /// Lo nuevo y lo que cambió queda puesto en el mismo instante en que se guarda, sin su tarjeta ni su dibujo. El resto de la cola espera
    /// a que la pantalla termine de moverse: en un iPhone lento, quien anotaba algo y cerraba Focus enseguida se quedaba sin su aviso.
    func putNow(_ plan: QueuePlan, now: Date = Date()) {
        let owner = FocusLocalStore.scopedStorageKey(for: "widget"), before = known
        known = (owner, plan)
        guard isAllowed, let before, before.owner == owner else { return }
        let changes = Self.justChanged(plan, since: before.plan, owner: owner, now: now), center = UNUserNotificationCenter.current()
        if !changes.remove.isEmpty { center.removePendingNotificationRequests(withIdentifiers: changes.remove) }
        for request in changes.add { center.add(request, withCompletionHandler: nil) }
    }

    /// Los próximos avisos de lo que es nuevo, se movió, se marcó o se borró. De lo demás se encarga la cola.
    static func justChanged(_ plan: QueuePlan, since old: QueuePlan, owner: String, now: Date) -> (remove: [String], add: [UNNotificationRequest]) {
        guard plan.events != old.events || plan.tasks != old.tasks else { return ([], []) }
        // Sincronizar cambia esa hora en todas, y eso no se oye en ningún aviso.
        func same(_ one: FocusEvent?, _ other: FocusEvent) -> Bool {
            guard var one else { return false }
            one.lastSyncedAt = other.lastSyncedAt
            return one == other
        }
        func alerts(of plan: QueuePlan, unlike other: QueuePlan) -> [UNNotificationRequest] {
            let events = Dictionary(other.events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let tasks = Dictionary(other.tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let ownEvents = Dictionary(plan.events.filter { !same(events[$0.id], $0) }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let ownTasks = Dictionary(plan.tasks.filter { tasks[$0.id] != $0 }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            return plannedWindow(events: Array(ownEvents.values), now: now, capacity: 8, standard: plan.standardAlerts).compactMap { alert in
                ownEvents[alert.eventID].map { FocusAlerts.eventRequest(for: $0, at: alert.fireDate, owner: owner, style: plan.style, name: plan.name) }
            } + TaskAlert.plan(tasks: Array(ownTasks.values), events: plan.events, now: now).prefix(8).compactMap { alert in
                ownTasks[alert.taskID].map { FocusAlerts.taskRequest(for: $0, alert: alert, owner: owner, style: plan.style, name: plan.name) }
            }
        }
        let before = alerts(of: old, unlike: plan), after = alerts(of: plan, unlike: old)
        return (gone((before.map(\.identifier), after)), missing(after, among: before).map(AlertPicture.bare))
    }

    private func current(_ snapshot: QueueSnapshot) -> Bool {
        snapshot.revision == revision && snapshot.owner == FocusLocalStore.scopedStorageKey(for: "advice")
    }

    private func reconcile(_ snapshot: QueueSnapshot) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        guard current(snapshot) else { return }
        let plan = snapshot.plan
        let ours = pending.filter { FocusAlerts.isOurs($0.identifier) }
        let now = Date()

        // Lo que se marcó desde un aviso o un widget no vuelve a avisar,
        // aunque la app todavía no haya aplicado esa marca.
        let marks = FocusDataStore.sharesWithWidgets
            ? WidgetBridge.loadCompletions(from: WidgetBridge.defaults).filter { $0.owner == snapshot.markOwner } : []
        let markedEvents = Set(marks.filter(\.isEvent).map(\.taskID))
        let markedTasks = Set(marks.filter { !$0.isEvent }.map(\.taskID))
        let events = plan.events.filter { markedEvents.isDisjoint(with: $0.alertIDs) && !plan.alarms.contains($0.id) }
        let tasks = plan.tasks.filter { !markedTasks.contains($0.id) }
        let byID = Dictionary(events.flatMap { event in event.alertIDs.map { ($0, event) } }, uniquingKeysWith: { first, _ in first })
        let tasksByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let snoozed = ours.filter { $0.identifier.hasPrefix(FocusAlerts.snoozePrefix) }
        let staleSnoozes = snoozed.filter {
            !FocusAlerts.snoozeStillValid($0.content.userInfo, owner: snapshot.markOwner, events: byID, tasks: tasksByID)
                || AlarmRings.started($0.content.userInfo, by: now)
        }
        let scheduled = ours.filter { !$0.identifier.hasPrefix(FocusAlerts.snoozePrefix) }

        // Uno que ya avisó no está en la lista del iPhone: volver a ponerlo avisaría otra vez.
        let waiting = Set(scheduled.map(\.identifier).filter { $0.hasPrefix(PlannedPlaceAlert.identifierPrefix) })
        let places = plan.places.filter { !markedTasks.contains($0.alert.taskID) && !$0.alert.hasFired(waiting: waiting) }
        let available = max(0, 64 - (pending.count - ours.count) - (snoozed.count - staleSnoozes.count) - places.count)
        // Persist scheduled times per account. Clearing a delivered notification
        // while Focus is closed must not release that day's allowance again.
        let bookings = FocusLocalStore.load([String: Date].self, forKey: .adviceBookings) ?? [:]
        let share = Self.share(plan, events: events, tasks: tasks, bookings: bookings, available: available, now: now)
        let endings = Set(DailySeries.all(in: events).map(\.last.id))
        let placeRequests = places.map { FocusAlerts.placeRequest($0, owner: snapshot.markOwner, style: plan.style, name: plan.name) }
        let ringing = Dictionary(plan.events.filter { markedEvents.isDisjoint(with: $0.alertIDs) }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // Cada aviso conserva su frase mientras espera: si cambiara en cada pasada, habría que volver a ponerlos todos.
        let book = FocusLocalStore.load(ClosingBook.self, forKey: .alertClosings) ?? ClosingBook()
        var pages = book
        let closings = pages.hand(to: FocusAlerts.waiting(share, events: byID.merging(ringing) { first, _ in first }, tasks: tasksByID, style: plan.style), now: now)
        if pages != book { FocusLocalStore.saveSync(pages, forKey: .alertClosings) }
        var desired: [UNNotificationRequest] = share.alerts.compactMap { alert in
            switch alert {
            case .event(let id, let fireDate):
                return byID[id].map {
                    FocusAlerts.eventRequest(for: $0, at: fireDate, owner: snapshot.markOwner, style: plan.style, name: plan.name,
                                             closing: closings[FocusAlerts.closingKey(id, at: fireDate)],
                                             endsSeries: endings.contains(id), offersMore: plan.offeredSeries.contains(id))
                }
            case .task(let due):
                return tasksByID[due.taskID].map {
                    FocusAlerts.taskRequest(for: $0, alert: due, owner: snapshot.markOwner, style: plan.style, name: plan.name,
                                            closing: closings[FocusAlerts.closingKey(due.taskID, at: due.fireDate)])
                }
            }
        }
        desired.append(contentsOf: share.rings.compactMap { ring in
            ringing[ring.eventID].map {
                FocusAlerts.ringRequest(ring, for: $0, owner: snapshot.markOwner, style: plan.style, name: plan.name,
                                        closing: closings[FocusAlerts.closingKey(ring.eventID, at: ring.alarm)])
            }
        })
        desired.append(contentsOf: share.repeating.map {
            FocusAlerts.repeatingRequest($0, owner: snapshot.markOwner, style: plan.style, name: plan.name, closing: closings[FocusAlerts.closingKey($0)])
        })
        desired.append(contentsOf: placeRequests)
        desired.append(contentsOf: share.summaries.map { FocusAlerts.summaryRequest($0, owner: snapshot.owner) })
        desired.append(contentsOf: share.notes.map { FocusAlerts.noteRequest($0, owner: snapshot.owner) })
        desired.append(contentsOf: share.birthdays.map { FocusAlerts.birthdayRequest($0, owner: snapshot.owner) })
        desired.append(contentsOf: share.departures.filter { !markedEvents.contains($0.eventID) }.map { FocusAlerts.leaveRequest($0, owner: snapshot.markOwner) })
        var reserved = bookings.filter { $0.value <= now && now.timeIntervalSince($0.value) < 2 * 86_400 }
        for tip in share.tips { reserved[tip.id] = tip.fireDate }
        if bookings == reserved || FocusLocalStore.saveSync(reserved, forKey: .adviceBookings) {
            desired.append(contentsOf: share.tips.map { Self.adviceRequest($0, owner: snapshot.owner) })
        }

        // Un respaldo cuya tarjeta no llegó se queda hasta que suene: si se quitara ahora, ese aviso se perdería.
        let kept = Set(scheduled.filter { request in
            guard let at = AlertCard.missed(request, now: now), !AlertLog.has(request.identifier, at: at) else { return false }
            return FocusAlerts.snoozeStillValid(SeriesDay.current(request.content.userInfo, deliveredAt: at), owner: snapshot.markOwner, events: byID, tasks: tasksByID)
        }.map(\.identifier))
        let before = scheduled.filter { !kept.contains($0.identifier) }
        func drop(_ ids: [String]) { if !ids.isEmpty { center.removePendingNotificationRequests(withIdentifiers: ids) } }
        // Lo que ya no corre se va antes: el iPhone guarda 64, y uno nuevo podría quedar fuera.
        let first = Self.queueChanges(pending: before, desired: desired.filter { !kept.contains($0.identifier) })
        drop(Self.gone(first) + staleSnoozes.map(\.identifier))
        // Lo primero es que el aviso quede puesto, y recién después la tarjeta y el dibujo: quien anota algo y cierra Focus enseguida lo
        // recibe igual. El de un lugar va completo de una vez: puesto de nuevo, le avisaría otra vez a quien ya está ahí.
        var early: [UNNotificationRequest] = []
        for request in Self.missing(first.add, among: before) {
            let ready = request.trigger is UNLocationNotificationTrigger ? await Self.drawn(request) : AlertPicture.bare(request)
            guard current(snapshot) else { return }
            if (try? await center.add(ready)) != nil { early.append(ready) }
        }

        // Los próximos llegan como tarjeta, con el color de la persona. El aviso del iPhone queda de respaldo, un poco después.
        let phone = await center.notificationSettings()
        let cards = plan.cards && AlertCard.isWelcome(previews: phone.showPreviewsSetting, lockScreen: phone.lockScreenSetting)
            ? Self.cards(share, among: desired, events: byID, tasks: tasksByID, endings: endings) : []
        let placed = await AlertCards.place(cards, owner: snapshot.markOwner, sounds: phone.soundSetting != .disabled) { id, isTask in
            isTask ? tasksByID[id].flatMap { task in TaskAlert.dueMoment(of: task).flatMap { task.done ? nil : AlertCard.state(task, dueAt: $0) } }
                : byID[id].flatMap { $0.status == .done || $0.status == .cancelled ? nil : AlertCard.state($0) }
        }
        guard current(snapshot) else { return }
        for card in cards where placed.contains(card.request) {
            guard let index = desired.firstIndex(where: { $0.identifier == card.request }), let backup = AlertCard.backup(of: desired[index], for: card.fireDate) else { continue }
            desired[index] = backup
        }
        desired.removeAll { kept.contains($0.identifier) }
        let fresh = Set(early.map(\.identifier))
        let changes = Self.queueChanges(pending: before.filter { !fresh.contains($0.identifier) } + early, desired: desired)
        let add = changes.add.filter { $0.trigger is UNLocationNotificationTrigger || ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() != nil }
        var queued = Set(placeRequests.map(\.identifier))
        drop(Self.gone(changes))
        // Manual reminders are first. A task edit never removes an unchanged
        // imminent reminder, including a request with the older identifier format.
        for request in add {
            guard current(snapshot) else { return }
            let ready = await Self.drawn(request)
            guard current(snapshot) else { return }
            do { try await center.add(ready) }
            catch {
                // Con su dibujo no lo aceptó: llega sin él.
                if !ready.content.attachments.isEmpty, (try? await center.add(request)) != nil { continue }
                queued.remove(request.identifier)
                if current(snapshot), request.identifier.hasPrefix(ProactiveAdvice.identifierPrefix) {
                    reserved.removeValue(forKey: request.identifier)
                    FocusLocalStore.saveSync(reserved, forKey: .adviceBookings)
                }
                debugLog("[LocalNotificationService] scheduling failed")
            }
        }
        onPlaces?(plan.places.isEmpty ? nil : waiting, queued, snapshot.markOwner)
        let delivered = await center.deliveredNotifications()
        guard current(snapshot) else { return }
        let old = Self.stale(delivered.map { ($0.request.identifier, $0.date) }, now: Date())
        if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }
    }

    /// Los avisos con hora que pueden llegar como tarjeta. Una alarma sigue sonando hasta que la detengan, y el último de una serie
    /// trae algo más que decir: esos los muestra el iPhone.
    static func cards(_ share: Share, among requests: [UNNotificationRequest], events: [UUID: FocusEvent], tasks: [UUID: FocusTask], endings: Set<UUID> = []) -> [AlertCard] {
        let queued = Dictionary(requests.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
        func card(_ event: FocusEvent, _ id: String, _ date: Date) -> AlertCard? {
            guard let request = queued[id], event.alarm != true, AlertCard.backup(of: request, for: date) != nil else { return nil }
            return AlertCard(request, at: date, state: AlertCard.state(event, at: date))
        }
        return share.alerts.compactMap { alert -> AlertCard? in
            switch alert {
            case .event(let id, let date): return endings.contains(id) && events[id].map { date >= $0.startTime } == true ? nil : events[id].flatMap { card($0, FocusAlerts.eventID($0, at: date), date) }
            case .task(let due):
                guard let task = tasks[due.taskID], let request = queued[FocusAlerts.taskID(task)], AlertCard.backup(of: request, for: due.fireDate) != nil else { return nil }
                return AlertCard(request, at: due.fireDate, state: AlertCard.state(task, dueAt: due.dueAt))
            }
        } + share.repeating.compactMap { alert -> AlertCard? in
            let day = alert.next.addingTimeInterval(Double(alert.lead) * 60)
            return events[SeriesDay.id(of: alert.rule.id, on: day)].flatMap { card($0, FocusAlerts.repeatingID(alert), alert.next) }
        }
    }

    /// Lo que entra en los lugares libres del iPhone.
    struct Share {
        var summaries: [MorningSummary]
        var notes: [DayNote]
        var tips: [ProactiveAdvice]
        var birthdays: [BirthdayAlert] = []
        var departures: [LeaveAlert] = []
        var alerts: [FocusAlerts.Planned]
        var rings: [FocusAlerts.Ring] = []
        var repeating: [FocusAlerts.Repeating] = []
    }

    /// Lo que el iPhone puede repetir solo. Con un día borrado, movido o ya hecho no puede saltárselo: esa serie
    /// vuelve a avisar fecha por fecha hasta que ese día pase.
    static func repeating(_ plan: QueuePlan, events: [FocusEvent], now: Date, room: Int = 32, calendar: Calendar = .current) -> (alerts: [FocusAlerts.Repeating], covered: Set<UUID>) {
        let open = Set(events.map(\.id))
        var result: [FocusAlerts.Repeating] = [], covered = Set<UUID>()
        for rule in plan.repeats {
            // Todas las que vienen tienen que avisar con una notificación: ni marcadas afuera, ni puestas como alarma del iPhone.
            guard let mine = rule.steady(in: plan.events, now: now, calendar: calendar), mine.isSubset(of: open) else { continue }
            let leads = rule.model.alertOffsets(standard: plan.standardAlerts), beats = leads.compactMap { rule.beats(lead: $0, calendar: calendar) }
            guard !leads.isEmpty, beats.count == leads.count else { continue }
            let own = zip(leads, beats).flatMap { lead, beats in beats.compactMap { beat in
                rule.next(beat, lead: lead, now: now, calendar: calendar).map { FocusAlerts.Repeating(rule: rule, lead: lead, beat: beat, next: $0) }
            } }
            // El iPhone guarda 64 avisos en total: la mitad queda para lo demás.
            guard own.count == beats.reduce(0, { $0 + $1.count }), result.count + own.count <= room else { continue }
            result += own
            covered.formUnion(mine)
        }
        return (result, covered)
    }

    /// Las veces que vuelven a sonar las próximas alarmas. Las que pone el iPhone (`plan.alarms`) solo
    /// llevan un respaldo, que se quita al detenerlas; las demás se repiten desde que llegan.
    static func rings(_ plan: QueuePlan, events: [FocusEvent], now: Date) -> [FocusAlerts.Ring] {
        let candidates = events.filter { !plan.alarms.contains($0.id) } + plan.events.filter { plan.alarms.contains($0.id) }
        return AlarmService.planned(candidates, now: now, capacity: FocusAlerts.ringingAlarms).flatMap { alarm in
            let waits = plan.alarms.contains(alarm.eventID)
                ? (0..<FocusAlerts.backupRings).map { FocusAlerts.backupDelay + Double($0) * FocusAlerts.ringEvery }
                : (1..<FocusAlerts.rings).map { Double($0) * FocusAlerts.ringEvery }
            return waits.map { FocusAlerts.Ring(eventID: alarm.eventID, alarm: alarm.date, fireDate: alarm.date.addingTimeInterval($0)) }
        }
    }

    /// Reparte los lugares libres. El resumen, los mensajes y los consejos son
    /// pocos y para hoy o mañana, así que toman el suyo primero; los avisos de
    /// actividades usan el resto, por orden de llegada. Al revés, quien tenía unas
    /// 30 actividades por delante no recibía ningún consejo: el aviso más lejano,
    /// de aquí a un mes, ocupaba su lugar. Ese entra cuando se libera uno.
    static func share(_ plan: QueuePlan, events: [FocusEvent], tasks: [FocusTask], bookings: [String: Date],
                      available total: Int, now: Date) -> Share {
        let (repeating, covered) = repeating(plan, events: events, now: now, room: max(0, total / 2)), alone = events.filter { !covered.contains($0.id) }
        let total = total - repeating.count
        let ringing = Array(rings(plan, events: events, now: now).prefix(max(0, total / 2)))
        // Son pocos y están lejos: se dejan puestos los que siguen, aunque no se abra Focus en semanas.
        let birthdays = Array(plan.birthdays.filter { $0.fireDate > now }.prefix(min(Birthdays.scheduled, total - ringing.count)))
        let available = total - ringing.count - birthdays.count
        let summaries = Array(plan.summaries.filter { $0.fireDate > now }.prefix(min(MorningSummary.daysAhead, available)))
        let notes = Array(plan.notes.filter { $0.at > now }.sorted { $0.at < $1.at }.prefix(max(0, min(6, available - summaries.count))))
        let tips = availableAdvice(plan.advice, bookings: bookings, now: now, capacity: available - summaries.count - notes.count)
        let departures = Array(plan.departures.filter { $0.fireDate > now }.prefix(max(0, available - summaries.count - notes.count - tips.count)))
        let alerts = FocusAlerts.plannedAlerts(
            reminders: plannedWindow(events: alone, now: now, capacity: 64, standard: plan.standardAlerts),
            tasks: TaskAlert.plan(tasks: tasks, events: events, now: now),
            capacity: available - summaries.count - notes.count - tips.count - departures.count
        )
        // Una repetición sin su primer aviso no se entendería.
        let kept = ringing.filter { plan.alarms.contains($0.eventID) || covered.contains($0.eventID) || alerts.contains(.event(id: $0.eventID, fireDate: $0.alarm)) }
        return Share(summaries: summaries, notes: notes, tips: tips, birthdays: birthdays, departures: departures, alerts: alerts, rings: kept, repeating: repeating)
    }

    /// Con Focus abierto ya se ve lo de ahora: se retiran los consejos, mensajes y
    /// resúmenes de antes. El que acaba de llegar se queda: antes se borraba solo, un
    /// segundo después de aparecer.
    static func stale(_ delivered: [(id: String, at: Date)], now: Date) -> [String] {
        delivered.filter { item in
            now.timeIntervalSince(item.at) >= 3600
                && [ProactiveAdvice.identifierPrefix, MorningSummary.identifierPrefix, DayNote.identifierPrefix,
                    LeaveAlert.identifierPrefix, BirthdayAlert.identifierPrefix].contains { item.id.hasPrefix($0) }
        }.map(\.id)
    }

    /// Se dibuja fuera del hilo principal: con otro color se vuelven a poner todos.
    private static func drawn(_ request: UNNotificationRequest) async -> UNNotificationRequest {
        await Task.detached(priority: .userInitiated) { AlertPicture.adding(to: request) }.value
    }

    /// Los que el iPhone todavía no tiene: nadie avisaría a esa hora, o diría otra cosa. Uno que solo cambia de color, o que espera detrás
    /// de su tarjeta, ya está.
    static func missing(_ wanted: [UNNotificationRequest], among pending: [UNNotificationRequest]) -> [UNNotificationRequest] {
        let waiting = Dictionary(pending.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
        return wanted.filter { request in
            let next = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            guard next != nil || request.trigger is UNLocationNotificationTrigger else { return false }
            guard let old = waiting[request.identifier], old.content.title == request.content.title, old.content.subtitle == request.content.subtitle,
                  old.content.body == request.content.body else { return true }
            if let next, let card = AlertBackup.date(of: old) { return abs(next.timeIntervalSince(card)) >= 1 }
            return !sameTrigger(old.trigger, request.trigger)
        }
    }

    /// Los que ya no corren. Uno que sigue no se quita: con el mismo identificador el nuevo lo reemplaza, y quitarlo antes dejaría un rato
    /// sin ninguno.
    static func gone(_ changes: (remove: [String], add: [UNNotificationRequest])) -> [String] {
        let replaced = Set(changes.add.map(\.identifier))
        return changes.remove.filter { !replaced.contains($0) }
    }

    static func queueChanges(pending: [UNNotificationRequest], desired: [UNNotificationRequest])
        -> (remove: [String], add: [UNNotificationRequest]) {
        var remaining = pending
        var add: [UNNotificationRequest] = []
        for wanted in desired {
            if let index = remaining.firstIndex(where: { existing in
                // Previous builds used a revision suffix per reminder. Compare
                // the payload and delivery time to retain a matching old request.
                let sameEvent = wanted.identifier.hasPrefix(FocusAlerts.eventReminderPrefix)
                    && existing.identifier.hasPrefix(FocusAlerts.eventReminderPrefix)
                guard wanted.identifier == existing.identifier || sameEvent else { return false }
                return existing.content.title == wanted.content.title && existing.content.body == wanted.content.body &&
                    existing.content.subtitle == wanted.content.subtitle &&
                    existing.content.categoryIdentifier == wanted.content.categoryIdentifier &&
                    (existing.content.userInfo as NSDictionary).isEqual(wanted.content.userInfo as NSDictionary) &&
                    sameTrigger(existing.trigger, wanted.trigger)
            }) {
                remaining.remove(at: index)
            } else {
                add.append(wanted)
            }
        }
        return (remaining.map(\.identifier), add)
    }

    private static func sameTrigger(_ one: UNNotificationTrigger?, _ other: UNNotificationTrigger?) -> Bool {
        if one is UNLocationNotificationTrigger || other is UNLocationNotificationTrigger {
            guard let one = one as? UNLocationNotificationTrigger, let other = other as? UNLocationNotificationTrigger,
                  let a = one.region as? CLCircularRegion, let b = other.region as? CLCircularRegion else { return false }
            return one.repeats == other.repeats && a.notifyOnEntry == b.notifyOnEntry && a.notifyOnExit == b.notifyOnExit && a.radius == b.radius
                && abs(a.center.latitude - b.center.latitude) < 0.00001 && abs(a.center.longitude - b.center.longitude) < 0.00001
        }
        return one?.repeats == other?.repeats
            && (one as? UNCalendarNotificationTrigger)?.dateComponents == (other as? UNCalendarNotificationTrigger)?.dateComponents
    }

    static func availableAdvice(_ tips: [ProactiveAdvice], bookings: [String: Date], now: Date,
                                capacity: Int) -> [ProactiveAdvice] {
        var seen = Set<String>()
        return Array(tips.sorted { $0.fireDate < $1.fireDate }.filter { tip in
            tip.fireDate > now && tip.expiresAt > tip.fireDate &&
                bookings[tip.id].map { $0 > now } != false && seen.insert(tip.id).inserted
        }.prefix(max(0, capacity)))
    }

    static func adviceRequest(_ tip: ProactiveAdvice, owner: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = tip.title
        content.body = tip.body
        content.sound = .default
        content.threadIdentifier = "focus-hilante-advice"
        var info: [String: Any] = ["dayID": tip.id, "owner": owner, "destination": tip.destination.rawValue,
                                   "fire": tip.fireDate.timeIntervalSince1970, "expiry": tip.expiresAt.timeIntervalSince1970]
        if let task = tip.taskID { info["task"] = task.uuidString }
        content.userInfo = info
        return UNNotificationRequest(identifier: tip.id, content: content, trigger: FocusAlerts.trigger(at: tip.fireDate))
    }

    /// Las horas en que de verdad va a avisar una actividad: sin las que ya
    /// pasaron. Toda actividad con hora avisa, aunque nadie lo haya pedido con
    /// esas palabras («tengo que ir a buscar a mi hermano en 20 minutos»).
    /// Pure planning boundary: tests can verify delivery dates without asking
    /// for permission or enqueuing a system notification.
    static func plannedFireDates(for event: FocusEvent, now: Date,
                                 standard: [Int] = EventAlertStyle.beforeAndStart.offsets) -> [Date] {
        event.alertOffsets(standard: standard)
            .map { event.startTime.addingTimeInterval(-Double($0) * 60) }
            .filter { $0 > now }
    }

    // MARK: - Debug

    /// Devuelve count de notificaciones pendientes propias. Solo para
    /// debugging interno o sección Ajustes "estado". No expone contenido.
    func pendingReminderCount() async -> Int {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        return pending.filter { $0.identifier.hasPrefix(FocusAlerts.eventReminderPrefix) }.count
    }

    // MARK: El último que sonó

    /// El último aviso de una actividad o una tarea que le sonó a esta cuenta: lo tocó, o sigue en el centro de notificaciones.
    func lastHeard(owner: String, now: Date = Date()) async -> NovaService.HeardAlert? {
        let shown = await UNUserNotificationCenter.current().deliveredNotifications()
            .compactMap { Self.heard($0.request.content.userInfo, saying: $0.request.content.body, at: $0.date) }
        return Self.latest(shown + AlertLog.heard() + (touched.map { [$0] } ?? []), owner: owner, now: now)
    }

    nonisolated static func heard(_ info: [AnyHashable: Any], saying text: String, at date: Date) -> (alert: NovaService.HeardAlert, owner: String)? {
        guard !text.isEmpty, let payload = AlertPayload(userInfo: SeriesDay.current(info, deliveredAt: date)) else { return nil }
        return (.init(id: payload.id.uuidString, title: payload.title, text: text, at: Int(date.timeIntervalSince1970 * 1_000)), payload.owner)
    }

    /// Pasadas dos horas ya nadie le contesta a un aviso.
    nonisolated static func latest(_ alerts: [(alert: NovaService.HeardAlert, owner: String)], owner: String, now: Date) -> NovaService.HeardAlert? {
        let today = Int(now.timeIntervalSince1970 * 1_000)
        return alerts.filter { $0.owner == owner && $0.alert.at <= today && today - $0.alert.at < 7_200_000 }.map(\.alert).max { $0.at < $1.at }
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Con Focus abierto todo aviso llega igual que con la app cerrada: arriba, con
    /// sonido y en el centro de notificaciones. El resumen de la mañana nunca suena.
    /// Sin `badge`: la persona no tendría cómo quitar ese número.
    nonisolated static func presentation(for identifier: String) -> UNNotificationPresentationOptions {
        identifier.hasPrefix(MorningSummary.identifierPrefix) ? [.banner, .list] : [.banner, .sound, .list]
    }

    /// Lo que muestra Focus cuando suena con la app abierta. Una alarma no: se detiene desde su propio aviso.
    nonisolated static func card(for info: [AnyHashable: Any], deliveredAt date: Date) -> (state: AlertCard.State, owner: String)? {
        guard let payload = AlertPayload(userInfo: SeriesDay.current(info, deliveredAt: date)), !payload.isAlarm, payload.arrival == nil else { return nil }
        return (AlertCard.state(payload), payload.owner)
    }

    /// Lo llama iOS cuando un aviso está por mostrarse y Focus está abierto. Sin esto
    /// no se vería nada.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Lo que tiene hora se ve igual que afuera: la tarjeta de Focus, en el color de la persona.
        let card = Self.card(for: notification.request.content.userInfo, deliveredAt: notification.date)
        completionHandler(card == nil ? Self.presentation(for: notification.request.identifier) : [.sound, .list])
        // Refill the finite queue and write the day note into the conversation.
        Task { @MainActor in
            if let card { AlertBanner.shared.show(card.state, owner: card.owner) }
            NotificationCenter.default.post(name: .focusNotificationDelivered, object: nil)
        }
    }

    /// Llamado por iOS cuando el usuario interactúa con la notificación
    /// (tap o swipe-to-open). Solo se pasa el identificador, sin contenido del
    /// recordatorio; `MainTabView` decide a qué pantalla lleva.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // Uno que el iPhone repite solo trae los datos del día en que se puso: aquí pasan a ser los de hoy.
        let info = SeriesDay.current(response.notification.request.content.userInfo, deliveredAt: response.notification.date)
        if let heard = Self.heard(info, saying: response.notification.request.content.body, at: response.notification.date) {
            Task { @MainActor in self.touched = heard }
        }
        // Tocarla, detenerla, posponerla o quitarla: una alarma deja de repetirse.
        if let payload = AlertPayload(userInfo: info), payload.isAlarm {
            let again = FocusAlerts.snoozeMinutes(for: response.actionIdentifier).map {
                FocusAlerts.snoozedRequests(from: info, minutes: $0, now: Date())
            } ?? []
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
                let tap = EventTap(eventID: payload.id, owner: payload.owner)
                Task { @MainActor in self.pendingEventTap = tap }
            }
            AlarmRings.silence(payload.id.uuidString, of: info[SeriesDay.key] as? String) {
                AlertPicture.put(again)
                completionHandler()
            }
            return
        }
        // Los botones del aviso funcionan sin abrir Focus.
        if let minutes = FocusAlerts.snoozeMinutes(for: response.actionIdentifier) {
            if let later = FocusAlerts.snoozedRequest(from: info, minutes: minutes, now: Date()) { AlertPicture.put([later]) }
            completionHandler()
            return
        }
        if response.actionIdentifier == FocusAlerts.doneAction {
            if let payload = AlertPayload(userInfo: info) {
                FocusAlerts.markDone(payload, now: Date())
                // Lo mismo podía estar además en una tarjeta.
                Task { @MainActor in await AlertCards.showDone(payload.id) }
            }
            completionHandler()
            return
        }
        if [FocusAlerts.moreLikeThisAction, FocusAlerts.lessLikeThisAction].contains(response.actionIdentifier) {
            if let id = (info["note"] as? String).flatMap(UUID.init(uuidString:)), let owner = info["owner"] as? String {
                NoteVote.add(NoteVote(note: id, owner: owner, liked: response.actionIdentifier == FocusAlerts.moreLikeThisAction, at: Date()))
                DispatchQueue.main.async { NotificationCenter.default.post(name: .focusOutsideMarks, object: nil) }
            }
            completionHandler()
            return
        }
        if let tap = NoteTap(action: response.actionIdentifier, info: info) {
            Task { @MainActor in self.pendingNoteTap = tap }
            completionHandler()
            return
        }
        if response.actionIdentifier == FocusAlerts.routeAction {
            let tap = EventTap(eventID: (info["eventId"] as? String).flatMap(UUID.init(uuidString:)), owner: info["owner"] as? String, wantsRoute: true)
            Task { @MainActor in self.pendingEventTap = tap }
            completionHandler()
            return
        }
        if response.actionIdentifier == FocusAlerts.reachAction {
            if let payload = AlertPayload(userInfo: info) {
                let tap = ReachTap(title: payload.title, owner: payload.owner)
                Task { @MainActor in self.pendingReach = tap }
            }
            completionHandler()
            return
        }
        // Solo respondemos al action default (tap del banner). Dismiss
        // y otras acciones del system no deberían navegar.
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else {
            completionHandler()
            return
        }
        if response.notification.request.identifier.hasPrefix(ProactiveAdvice.identifierPrefix) {
            if let value = info["destination"] as? String, let destination = ProactiveAdvice.Destination(rawValue: value),
               let expiry = info["expiry"] as? Double, let owner = info["owner"] as? String {
                let tap = AdviceTap(destination: destination, taskID: (info["task"] as? String).flatMap(UUID.init(uuidString:)),
                                    expiresAt: Date(timeIntervalSince1970: expiry), owner: owner)
                Task { @MainActor in self.pendingAdviceTap = tap }
            }
            completionHandler()
            return
        }
        if response.notification.request.identifier.hasPrefix(FocusAlerts.errandPrefix) {
            let id = (info["errand"] as? String).flatMap(UUID.init(uuidString:))
            Task { @MainActor in self.pendingErrandTap = id }
            completionHandler()
            return
        }
        if response.notification.request.identifier.hasPrefix(FocusAlerts.sessionPrefix) {
            let id = (info["session"] as? String).flatMap(UUID.init(uuidString:))
            Task { @MainActor in self.pendingSessionTap = id }
            completionHandler()
            return
        }
        if let payload = AlertPayload(userInfo: info), payload.kind == .task {
            let tap = TaskTap(taskID: payload.id, owner: payload.owner)
            Task { @MainActor in self.pendingTaskTap = tap }
            completionHandler()
            return
        }
        // «Es hora de salir» ya dice que se toca para ir: abre el camino, sin dejarlo apretado para buscar el botón.
        let asked = response.notification.request.identifier
        let tap = EventTap(eventID: (info["eventId"] as? String).flatMap(UUID.init(uuidString:)), owner: info["owner"] as? String,
                           isBirthday: asked.hasPrefix(BirthdayAlert.identifierPrefix), wantsRoute: asked.hasPrefix(LeaveAlert.identifierPrefix))
        Task { @MainActor in self.pendingEventTap = tap }
        completionHandler()
    }
}

#if DEBUG
extension LocalNotificationService {
    /// Fuera de los prefijos propios: la cola real de avisos no los toca.
    static let previewPrefix = "focus-preview-"

    /// QA (`--alert-preview`): avisos de muestra con los textos y botones
    /// reales, para dentro de unos segundos. No tocan la agenda ni los pendientes.
    func schedulePreviewAlerts(style: NovaPersonality, name: String?) async {
        let status = await requestAuthorization()
        guard [.authorized, .provisional, .ephemeral].contains(status) else { return }
        let center = UNUserNotificationCenter.current()
        let owner = FocusLocalStore.scopedStorageKey(for: "widget")
        let now = Date()
        func add(_ payload: AlertPayload, in seconds: TimeInterval) async {
            let request = UNNotificationRequest(
                identifier: Self.previewPrefix + payload.id.uuidString,
                content: FocusAlerts.content(for: payload, firingAt: now.addingTimeInterval(seconds)),
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false))
            try? await center.add(AlertPicture.adding(to: request))
        }
        await add(AlertPayload(kind: .event, id: UUID(), owner: owner, title: "Ir a buscar a tu hermano",
                               moment: now.addingTimeInterval(6), section: .personal, isReminder: true,
                               style: style, name: name), in: 6)
        await add(AlertPayload(kind: .event, id: UUID(), owner: owner, title: "Reunión con Ana",
                               moment: now.addingTimeInterval(14 + 600), section: .reunion, style: style, name: name,
                               location: "Sala 3"), in: 14)
        await add(AlertPayload(kind: .task, id: UUID(), owner: owner, title: "Enviar informe",
                               moment: now.addingTimeInterval(22 + 1_800), style: style, name: name), in: 22)
        let note = UNMutableNotificationContent()
        note.body = "¿Cómo te fue en la entrevista? Dijiste que estabas nervioso."
        note.sound = .default
        try? await center.add(UNNotificationRequest(identifier: Self.previewPrefix + "note", content: note,
                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 38, repeats: false)))
        var day = NotificationCopy.DayOverview()
        day.commitments = 3
        day.tasks = 2
        day.overdue = 1
        day.firstTitle = "Reunión con Ana"
        day.firstStart = now.addingTimeInterval(3_600)
        let summary = MorningSummary(id: Self.previewPrefix + "summary", fireDate: now.addingTimeInterval(30),
                                     text: NotificationCopy.summary(day, at: now, name: name, style: style))
        try? await center.add(FocusAlerts.summaryRequest(summary, owner: owner))
    }

    /// QA (`--alert-preview=clear`): quita los avisos de muestra, pendientes y
    /// ya entregados, para dejar la cola como estaba.
    func clearPreviewAlerts() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.previewPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let delivered = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(Self.previewPrefix) }
        center.removeDeliveredNotifications(withIdentifiers: delivered)
    }
}
#endif
