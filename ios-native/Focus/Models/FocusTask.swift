import SwiftUI
import Foundation

enum TaskPriority: String, Codable, CaseIterable, Hashable, Identifiable {
    case alta
    case media
    case baja

    var id: String { rawValue }

    var label: String {
        switch self {
        case .alta: return "Alta"
        case .media: return "Media"
        case .baja: return "Baja"
        }
    }

    var color: Color {
        switch self {
        case .alta: return Theme.Colors.priorityHigh
        case .media: return Theme.Colors.priorityMedium
        case .baja: return Theme.Colors.priorityLow
        }
    }

    var symbol: String {
        switch self {
        case .alta: return "exclamationmark.circle.fill"
        case .media: return "circle.fill"
        case .baja: return "circle"
        }
    }
}

enum TaskCategory: String, Codable, CaseIterable, Hashable, Identifiable {
    case hoy
    case semana
    case algunDia = "algun_dia"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hoy: return "Hoy"
        case .semana: return "Esta semana"
        case .algunDia: return "Algún día"
        }
    }
}

struct FocusSubtask: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var isCompleted: Bool

    init(id: UUID = UUID(), title: String, isCompleted: Bool = false) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
    }
}

struct FocusTask: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var notes: String?
    var done: Bool
    var doneAt: Date?
    var priority: TaskPriority
    var category: TaskCategory
    var dueDate: Date?
    var dueTime: Date?
    var subtasks: [FocusSubtask]
    var linkedEventId: UUID?
    var parentTaskId: UUID?

    init(
        id: UUID = UUID(),
        title: String,
        notes: String? = nil,
        done: Bool = false,
        doneAt: Date? = nil,
        priority: TaskPriority = .media,
        category: TaskCategory = .hoy,
        dueDate: Date? = nil,
        dueTime: Date? = nil,
        subtasks: [FocusSubtask] = [],
        linkedEventId: UUID? = nil,
        parentTaskId: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.done = done
        self.doneAt = doneAt
        self.priority = priority
        self.category = category
        self.dueDate = dueDate
        self.dueTime = dueTime
        self.subtasks = subtasks
        self.linkedEventId = linkedEventId
        self.parentTaskId = parentTaskId
    }

    /// De hoy es lo que tiene fecha de hoy o de antes. Lo que nadie fechó vive en Tareas: antes quedaba en Hoy todos los días,
    /// como si la persona lo hubiera elegido.
    func isForToday(_ now: Date, calendar: Calendar = .current) -> Bool {
        dueDate.map { calendar.startOfDay(for: $0) <= now } == true && !isOver(now, calendar: calendar)
    }

    private static let weekdays = ["domingo", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado"]
    private static let months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]

    /// «Excursión», si se llama «Excursión, todo el día».
    var nameOfWholeDay: String? {
        title.range(of: ", todo el día", options: [.backwards, .anchored, .caseInsensitive, .diacriticInsensitive]).map { String(title[..<$0.lowerBound]) }
    }

    /// «Hotel en La Serena, hasta el sábado 16», «Excursión, todo el día»: así lo deja el asistente (`wholeDay.js`), porque una actividad
    /// necesita hora. Es su último día; `nil` en una tarea como cualquiera. Mientras dura no está atrasada, y Focus no le busca un rato
    /// ni ofrece pasarla a mañana.
    func lastDay(calendar: Calendar = .current) -> Date? {
        guard dueTime == nil, let first = dueDate.map(calendar.startOfDay(for:)) else { return nil }
        if nameOfWholeDay != nil { return first }
        guard let comma = title.range(of: ", ", options: .backwards) else { return nil }
        let words = title[comma.upperBound...].folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .split(separator: " ").map(String.init)
        guard words.count == 4 || words.count == 6 && words[4] == "de", words[0] == "hasta", words[1] == "el",
              let weekday = Self.weekdays.firstIndex(of: words[2]), let number = Int(words[3]) else { return nil }
        // Sin el mes, termina en el mismo en que empieza.
        let start = calendar.dateComponents([.year, .month], from: first)
        guard let year = start.year, let month = words.count == 6 ? Self.months.firstIndex(of: words[5]).map({ $0 + 1 }) : start.month else { return nil }
        for year in [year, year + 1] {
            guard let day = calendar.date(from: DateComponents(year: year, month: month, day: number)), day >= first else { continue }
            let found = calendar.dateComponents([.month, .day, .weekday], from: day)
            return found.month == month && found.day == number && found.weekday == weekday + 1 ? day : nil
        }
        return nil
    }

    /// Un viaje que terminó no queda atrasado: deja Hoy solo, como una actividad. Lo que había que hacer («Estudiar, hasta el viernes 8»), sí.
    func isOver(_ now: Date, calendar: Calendar = .current) -> Bool {
        guard let last = lastDay(calendar: calendar), last < calendar.startOfDay(for: now) else { return false }
        if case .action = SpokenTitle(title) { return false }
        return true
    }

    /// Era para un día anterior y sigue sin hacer.
    func isLate(_ now: Date, calendar: Calendar = .current) -> Bool {
        guard let dueDate, dueDate < calendar.startOfDay(for: now) else { return false }
        guard let last = lastDay(calendar: calendar) else { return true }
        return last < calendar.startOfDay(for: now) && !isOver(now, calendar: calendar)
    }

    /// Su hora, puesta en su día.
    func dueAt(calendar: Calendar = .current) -> Date? {
        guard let dueDate, let dueTime else { return nil }
        let parts = calendar.dateComponents([.hour, .minute], from: dueTime)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: dueDate)
    }

    /// Pasa a ese día y conserva su hora. La hora se guarda con su fecha: con la de antes, lo que se pasaba a hoy nacía vencido.
    mutating func move(to day: Date, calendar: Calendar = .current) {
        dueDate = calendar.startOfDay(for: day)
        dueTime = dueAt(calendar: calendar)
        category = calendar.isDateInToday(day) ? .hoy : .semana
    }

    /// "Hoy", "Mañana 09:00", "Desde el 9 ene" si dura varios días y ya empezó, o nil si no tiene fecha.
    func dueLabel(today: Date) -> String? {
        guard let dueDate else { return nil }
        let dayPart: String
        switch Calendar.current.days(from: today, to: dueDate) {
        case ..<0 where lastDay().map { $0 >= today } == true: dayPart = "Desde el \(DateFormatters.shortDayMonth.string(from: dueDate))"
        case 0: dayPart = "Hoy"
        case 1: dayPart = "Mañana"
        default: dayPart = DateFormatters.shortDayMonth.string(from: dueDate)
        }
        guard let dueTime else { return dayPart }
        return "\(dayPart) · \(dueTime.formatted(date: .omitted, time: .shortened))"
    }

    var hasSubtasks: Bool { !subtasks.isEmpty }
    var completedSubtaskCount: Int { subtasks.filter { $0.isCompleted }.count }
}
