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

    /// «16:00» o «16:00–17:30».
    var hours: String? {
        guard let start else { return nil }
        let from = DateFormatters.hourMinute.string(from: start)
        return end.map { from + "–" + DateFormatters.hourMinute.string(from: $0) } ?? from
    }

    /// Lo que cambia, en palabras: «Antes: mañana a las 15:00».
    static func before(_ date: Date, hasTime: Bool = true, now: Date, calendar: Calendar = .current) -> String {
        let day = ProposalDay.title(date, now: now, calendar: calendar), spoken = day.prefix(1).lowercased() + day.dropFirst()
        return "Antes: " + spoken + (hasTime ? " a las " + DateFormatters.hourMinute.string(from: date) : "")
    }

    /// «Cada martes · 26 veces».
    static func rhythm(_ recurrence: BackendRecurrence) -> String {
        let pattern = recurrence.pattern.lowercased()
        let weekdays = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
        let often = pattern == "daily" ? "Todos los días" : pattern == "weekdays" ? "De lunes a viernes"
            : recurrence.weekday.flatMap { weekdays.indices.contains($0) ? "Cada \(weekdays[$0])" : nil } ?? "Cada semana"
        return "\(often) · \(count(recurrence)) veces"
    }

    /// Las fechas que se crean de verdad: sin una cantidad, un mes o medio año.
    static func count(_ recurrence: BackendRecurrence) -> Int {
        let pattern = recurrence.pattern.lowercased()
        return min(recurrence.count ?? (pattern == "daily" ? 30 : pattern == "weekdays" ? 44 : 26), pattern == "weekly" ? 52 : 60)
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
