import Foundation

/// Lo que la app deja a la vista de sus widgets (`WidgetSnapshot`). Función
/// pura: elige qué actividades y pendientes viajan, y de cada uno solo el
/// título, el horario y el tipo. Notas, lugares y subtareas no salen de la app.
enum WidgetFeed {
    /// Días que un widget puede seguir al día sin que Focus se abra.
    static let daysAhead = 7
    static let maxEvents = 80
    static let maxTasks = 80

    /// `placed`: las que esperan un lugar y se pidieron hoy, como en «Lo importante».
    static func snapshot(events: [FocusEvent], systemEvents: [FocusEvent] = [], tasks: [FocusTask], placed: Set<UUID> = [], owner: String,
                         name: String?, now: Date, calendar: Calendar = .current) -> WidgetSnapshot {
        let dayStart = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? now.addingTimeInterval(86_400)
        let horizon = calendar.date(byAdding: .day, value: daysAhead, to: dayStart)
            ?? now.addingTimeInterval(TimeInterval(daysAhead) * 86_400)

        // Igual que en Hoy: si una actividad de Focus también está en el
        // calendario del iPhone, se cuenta una sola vez.
        let focusKeys = Set(events.map(\.calendarDuplicateKey))
        let merged = events + systemEvents.filter { !focusKeys.contains($0.calendarDuplicateKey) }
        let agenda = merged
            .filter { $0.status != .done && $0.status != .cancelled }
            .filter { $0.startTime < horizon && max($0.startTime, $0.endTime ?? $0.startTime) >= dayStart }
            .sorted {
                if $0.startTime != $1.startTime { return $0.startTime < $1.startTime }
                return $0.id.uuidString < $1.id.uuidString
            }
            .prefix(maxEvents)
            .map { event in
                WidgetSnapshot.Event(
                    id: event.id, title: event.title, start: event.startTime, end: event.endTime,
                    kind: event.section.rawValue, pointInTime: event.displayAsPointInTime,
                    tint: event.effectiveSource == .local ? nil : event.externalCalendarColorHex
                )
            }

        struct Ranked { let task: WidgetSnapshot.Task; let group: Int; let date: Date }
        let pending: [Ranked] = tasks.compactMap { task in
            guard !task.done, task.parentTaskId == nil, !task.isOver(now, calendar: calendar) else { return nil }
            if let due = task.dueDate {
                guard due < horizon else { return nil }
            } else if task.priority != .alta, !placed.contains(task.id) {
                return nil
            }
            let dueAt = task.dueDate.flatMap { day in task.dueTime.flatMap { moment(of: $0, on: day, calendar) } }
            let last = task.lastDay(calendar: calendar)
            let item = WidgetSnapshot.Task(
                id: task.id, title: task.title, due: task.dueDate, dueAt: dueAt, priority: rank(task.priority),
                today: task.dueDate == nil && placed.contains(task.id), linkedEvent: task.linkedEventId,
                until: last, ends: last.map { task.isOver($0.addingTimeInterval(2 * 86_400), calendar: calendar) }
            )
            // Si hubiera que recortar, primero se queda lo que ya cuenta hoy.
            let group = task.dueDate.map { $0 < tomorrow ? 0 : 2 } ?? 1
            return Ranked(task: item, group: group, date: task.dueDate ?? .distantFuture)
        }
        let shownTasks = pending.sorted {
            if $0.group != $1.group { return $0.group < $1.group }
            if $0.date != $1.date { return $0.date < $1.date }
            return $0.task.id.uuidString < $1.task.id.uuidString
        }.prefix(maxTasks).map(\.task)

        return WidgetSnapshot(owner: owner, generatedAt: now, events: Array(agenda), tasks: Array(shownTasks),
                              name: PersonalGreeting.preferred(name))
    }

    /// Lo que puede ir en la pantalla de bloqueo: actividades con hora, sin los recordatorios ni lo ya hecho.
    static func activity(_ events: [FocusEvent]) -> [WidgetSnapshot.Event] {
        events.filter { $0.status != .done && $0.status != .cancelled && $0.isReminder != true }.map(activity)
    }

    static func activity(_ event: FocusEvent) -> WidgetSnapshot.Event {
        .init(id: event.id, title: event.title, start: event.startTime, end: event.knownEnd, kind: event.section.rawValue,
              pointInTime: event.knownEnd == nil, tint: event.effectiveSource == .local ? nil : event.externalCalendarColorHex)
    }

    /// La hora de `time` puesta en el día `day`.
    private static func moment(of time: Date, on day: Date, _ calendar: Calendar) -> Date? {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        guard let hour = parts.hour, let minute = parts.minute else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    private static func rank(_ priority: TaskPriority) -> Int {
        switch priority {
        case .alta: return 0
        case .media: return 1
        case .baja: return 2
        }
    }
}
