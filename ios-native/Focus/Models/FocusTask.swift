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
        dueDate.map { calendar.startOfDay(for: $0) <= now } ?? false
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

    /// "Hoy", "Mañana 09:00", o nil si no tiene fecha.
    func dueLabel(today: Date) -> String? {
        guard let dueDate else { return nil }
        let dayPart: String
        switch Calendar.current.days(from: today, to: dueDate) {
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
