import Foundation

/// Un cambio que Focus propone, como se lee en una agenda.
struct ProposalLine: Identifiable, Equatable {
    enum Kind { case event, task, change, removal, other }

    let id: Int
    var kind: Kind
    /// Nil cuando no tiene día: una tarea sin fecha, algo que recordar.
    var day: Date?
    var start: Date?
    var end: Date?
    var title: String
    var detail: String?
    var section: EventSection?

    /// Una tarea sin nada reconocible o algo para recordar no llevan dibujo.
    var art: ActivityArt? {
        guard kind != .other else { return nil }
        return section.map { ActivityArt.of(title, kind: $0.rawValue) } ?? ActivityArt.recognize(title)
    }

    /// «16:00» o «16:00 – 17:30», con el reloj del iPhone.
    var hours: String? { start.map { start in end.map { NotificationCopy.range(start, $0) } ?? NotificationCopy.clock(start) } }

    /// Lo mismo, para VoiceOver: «de 16:00 a 17:30».
    var spokenHours: String? { start.map { start in end.map { NotificationCopy.fromTo(start, $0) } ?? NotificationCopy.clock(start) } }

    /// Lo que cambia, en palabras: «Antes: mañana a las 15:00».
    static func before(_ date: Date, hasTime: Bool = true, now: Date, calendar: Calendar = .current) -> String {
        let day = ProposalDay.title(date, now: now, calendar: calendar), spoken = day.prefix(1).lowercased() + day.dropFirst()
        return "Antes: " + spoken + (hasTime ? " " + NotificationCopy.atClock(date, timeZone: calendar.timeZone) : "")
    }

    /// «Todos los martes», o «Todos los días, hasta el 10 de enero».
    static func rhythm(_ recurrence: BackendRecurrence, from day: Date) -> String {
        let text = recurrence.rule(from: day)?.fullLabel ?? "Se repite"
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// Un día de la propuesta con lo suyo en orden.
struct ProposalDay: Identifiable, Equatable {
    /// Nil para lo que no tiene día: va al final.
    let id: Date?
    var lines: [ProposalLine]

    static func group(_ lines: [ProposalLine], calendar: Calendar = .current) -> [ProposalDay] {
        Dictionary(grouping: lines) { $0.day.map(calendar.startOfDay) }
            .map { day, lines in
                ProposalDay(id: day, lines: lines.sorted { ($0.start ?? .distantFuture, $0.id) < ($1.start ?? .distantFuture, $1.id) })
            }
            .sorted { ($0.id ?? .distantFuture) < ($1.id ?? .distantFuture) }
    }

    /// El encabezado de este día. Lo que no tiene fecha solo lo dice si hay otros días con los que confundirse.
    func heading(among days: [ProposalDay], now: Date, calendar: Calendar = .current) -> String? {
        id.map { Self.title($0, now: now, calendar: calendar) } ?? (days.count > 1 ? "Sin fecha" : nil)
    }

    /// «Hoy», «Mañana» o «Jueves 24 de diciembre».
    static func title(_ day: Date, now: Date, calendar: Calendar = .current) -> String {
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(day, inSameDayAs: tomorrow) { return "Mañana" }
        return ConversationDay.title(day, now: now, calendar: calendar)
    }
}
