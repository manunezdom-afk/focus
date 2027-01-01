import Foundation

/// Un aviso al día sobre lo que hay en su agenda, calculado en el iPhone: un rato libre para algo de
/// hoy, o dos cosas casi juntas. Nombra la actividad, como los demás avisos: iOS ya oculta el texto si
/// la persona lo pidió así. Nunca le dice cómo hacer algo: «deja a mano el agua» le parecía obvio.
struct ProactiveAdvice: Identifiable, Equatable {
    enum Destination: String { case today, tasks, desk }
    enum Kind: String { case tightAgenda, taskWindow, goals }

    static let identifierPrefix = "focus-advice-"
    let id: String
    let fireDate: Date
    let expiresAt: Date
    let title: String
    let body: String
    let destination: Destination
    let kind: Kind
    var taskID: UUID? = nil

    /// Cuenta como uno de los mensajes que la persona aceptó recibir ese día.
    static func fits(_ date: Date, beside notes: [Date], limit: Int, calendar: Calendar = .current) -> Bool {
        notes.filter { calendar.isDate($0, inSameDayAs: date) }.count < limit
    }

    @MainActor
    static func plan(
        events: [FocusEvent], tasks: [FocusTask], now: Date = Date(), calendar: Calendar = .current,
        kinds: Set<Kind> = [.taskWindow, .tightAgenda], standard: [Int] = [],
        others: [Date] = [], about: AboutMe = AboutMe([]), own: ((Date) -> WritingHours.Span?)? = nil
    ) -> [Self] {
        guard !kinds.isEmpty else { return [] }
        let active = events.filter { $0.status != .done && $0.status != .cancelled }
        let quietMargin: TimeInterval = 30 * 60, ahead: TimeInterval = 45 * 60
        let reminders = active.flatMap {
            LocalNotificationService.plannedFireDates(for: $0, now: now.addingTimeInterval(-quietMargin), standard: standard)
        }.sorted()
        let today = calendar.startOfDay(for: now), hours = about.hours(from: 9 * 60, to: 20 * 60)
        return (0...1).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  // Las horas que eligió para ese día. Después de las 21:00 ya no queda día sobre el que avisar.
                  let (first, last) = own.map({ $0(day).map { ($0.open, min($0.close, 21 * 60)) } }) ?? (max(9 * 60, hours.open), min(20 * 60, hours.close)),
                  let nextDay = calendar.date(byAdding: .day, value: 1, to: day),
                  let opening = calendar.date(bySettingHour: first / 60, minute: first % 60, second: 0, of: day),
                  let closing = calendar.date(bySettingHour: last / 60, minute: last % 60, second: 0, of: day)
            else { return nil }

            let agenda = active.filter {
                $0.startTime < nextDay && max($0.startTime, $0.endTime ?? $0.startTime) >= day
            }.sorted {
                if $0.startTime != $1.startTime { return $0.startTime < $1.startTime }
                return $0.id.uuidString < $1.id.uuidString
            }
            // Reuse the actual event notification times, including offsets on
            // tomorrow's events that may fire today.
            func canNotify(at date: Date) -> Bool {
                date > now && date >= opening && date < closing
                    && !reminders.contains { abs($0.timeIntervalSince(date)) <= quietMargin }
                    // El resumen y los mensajes de Focus: nunca dos en la misma hora.
                    && !others.contains { abs($0.timeIntervalSince(date)) < 3600 }
            }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            guard let year = parts.year, let month = parts.month, let dayOfMonth = parts.day else { return nil }
            let id = identifierPrefix + String(format: "%04d-%02d-%02d", year, month, dayOfMonth)
            let commitments = agenda.filter { $0.isReminder != true }
            let tightAgenda = kinds.contains(.tightAgenda) ? zip(commitments, commitments.dropFirst()).compactMap { first, second -> Self? in
                guard let end = first.endTime, !first.displayAsPointInTime,
                      first.id != second.id, end > first.startTime,
                      second.startTime.timeIntervalSince(end) <= 10 * 60
                else { return nil }
                // Antes que el aviso de la actividad, para no llegar pegado a él.
                let fire = first.startTime.addingTimeInterval(-ahead)
                guard canNotify(at: fire), !agenda.contains(where: { occupies($0, from: fire, to: fire.addingTimeInterval(1)) })
                else { return nil }
                func at(_ date: Date) -> String { NotificationCopy.atClock(date, timeZone: calendar.timeZone) }
                let (one, other) = (SpokenTitle(first.title).cited, SpokenTitle(second.title).cited)
                let crossed = second.startTime < end
                return Self(id: id, fireDate: fire, expiresAt: first.startTime,
                            title: crossed ? "Se te cruzan dos cosas" : "Dos cosas casi seguidas",
                            body: "\(one) termina \(at(end)) y \(other) empieza \(at(second.startTime)). "
                                + (crossed ? "¿Mueves una?" : "¿Alcanzas a llegar?"),
                            destination: .today, kind: .tightAgenda)
            }.first : nil
            guard kinds.contains(.taskWindow), !about.keepsFree(day, calendar: calendar) else { return tightAgenda }
            let taken = agenda + about.busy(from: day, to: nextDay, calendar: calendar)

            let agendaIDs = Set(commitments.map(\.id))
            let scheduledTasks = Set(commitments.flatMap(\.linkedTaskIds))
            let pending = tasks.compactMap { task -> (task: FocusTask, deadline: Date)? in
                guard !task.done, task.parentTaskId == nil, !scheduledTasks.contains(task.id),
                      task.linkedEventId.map(agendaIDs.contains) != true,
                      let due = task.dueDate, calendar.isDate(due, inSameDayAs: day), task.lastDay(calendar: calendar) == nil else { return nil }
                guard let time = task.dueTime else { return (task, closing) }
                let clock = calendar.dateComponents([.hour, .minute], from: time)
                guard let hour = clock.hour, let minute = clock.minute,
                      let deadline = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) else { return nil }
                return (task, deadline)
            }.sorted {
                if $0.deadline != $1.deadline { return $0.deadline < $1.deadline }
                if $0.task.priority != $1.task.priority { return $0.task.priority.rankForAdvice < $1.task.priority.rankForAdvice }
                return $0.task.id.uuidString < $1.task.id.uuidString
            }
            guard let latest = pending.last?.deadline else { return tightAgenda }

            // Fixed opportunities survive app launches. Reopening Focus never
            // pushes the same candidate forward by another N minutes.
            let anchors = [9, 13, 17].compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: day) }
            let ends = commitments.compactMap { $0.displayAsPointInTime ? nil : $0.endTime }
            let windowLength: TimeInterval = 25 * 60
            let cutoff = min(latest, closing)
            guard let fire = Set(anchors + ends).sorted().first(where: { start in
                let finish = start.addingTimeInterval(windowLength)
                return canNotify(at: start) && finish <= cutoff
                    && !taken.contains { occupies($0, from: start, to: finish) }
            }) else { return tightAgenda }
            if let tightAgenda, tightAgenda.fireDate <= fire { return tightAgenda }
            let finish = fire.addingTimeInterval(windowLength)
            guard let task = pending.first(where: { $0.deadline >= finish })?.task else { return tightAgenda }
            return Self(id: id, fireDate: fire, expiresAt: fire.addingTimeInterval(windowLength),
                        title: "Tienes un rato libre", body: "Buen momento para \(SpokenTitle(task.title).pursuit). Es para hoy.",
                        destination: .tasks, kind: .taskWindow, taskID: task.id)
        }
    }

    private static func occupies(_ event: FocusEvent, from start: Date, to end: Date) -> Bool {
        if event.isReminder != true, let until = event.endTime, until > event.startTime {
            return event.startTime < end && until > start
        }
        return event.startTime >= start && event.startTime < end
    }
}

private extension TaskPriority {
    var rankForAdvice: Int {
        switch self {
        case .alta: return 0
        case .media: return 1
        case .baja: return 2
        }
    }
}
