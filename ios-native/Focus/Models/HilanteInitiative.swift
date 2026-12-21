import Foundation

/// Algo que Hilante escribe por iniciativa propia, con una propuesta concreta
/// opcional. Se calcula con las tareas y la agenda guardadas en este iPhone:
/// no llama a ningún servicio de IA ni envía datos fuera del dispositivo.
struct HilanteInitiative: Identifiable, Codable, Hashable {
    /// `morningBrief` es el saludo del día, a la hora en que se abra Focus.
    enum Kind: String, Codable { case morningBrief, scheduleTask, eveningWrap, moveOverdue, tightAgenda, eventReminder }

    /// `delivered` es un mensaje sin decisión pendiente. Los demás estados
    /// describen el ciclo de una propuesta.
    enum Status: String, Codable { case pending, accepted, dismissed, expired, delivered }

    enum Proposal: Codable, Hashable {
        case scheduleTask(taskID: UUID, start: Date, end: Date)
        case moveTasks(taskIDs: [UUID], to: Date)
        case remind(eventID: UUID, minutes: Int)
    }

    /// Estable para el mismo motivo y el mismo día: evita repetir un mensaje
    /// que ya se escribió, se aceptó o se descartó.
    let id: String
    let kind: Kind
    let message: String
    var proposal: Proposal?
    var actionLabel: String?
    let createdAt: Date
    var status: Status
    /// Mensaje de la conversación que lleva este texto.
    var messageID: UUID?
    var resolvedAt: Date?
}

enum HilanteInitiativePlanner {
    static let windowLength: TimeInterval = 30 * 60
    static let proposalSpacing: TimeInterval = 30 * 60
    static let dailyProposalLimit = 4
    static let retention: TimeInterval = 14 * 24 * 60 * 60
    private static let openingHour = 8
    private static let closingHour = 21
    private static let eveningHour = 19
    /// Minutos de anticipación del aviso que se propone para una actividad.
    static let reminderLead = 30

    /// Candidatos en orden de preferencia. Quien los guarda decide cuántos
    /// escribe; esta función es pura y no depende del reloj del sistema.
    /// `events` trae hoy y mañana. `canRemind` indica si los avisos están
    /// activos: sin ellos no tiene sentido proponer uno. `name` es cómo quiere
    /// la persona que Focus la llame; el saludo funciona igual sin nombre.
    static func candidates(
        tasks: [FocusTask], events: [FocusEvent], now: Date, calendar: Calendar = .current, canRemind: Bool = false,
        name: String? = nil
    ) -> [HilanteInitiative] {
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let dayAfter = calendar.date(byAdding: .day, value: 2, to: today),
              let closing = calendar.date(bySettingHour: closingHour, minute: 0, second: 0, of: today)
        else { return [] }
        let day = dayKey(today, calendar)
        let hour = calendar.component(.hour, from: now)
        let agenda = activeAgenda(events, from: today, to: tomorrow)
        let commitments = agenda.filter { $0.isReminder != true }
        let roots = tasks.filter { !$0.done && $0.parentTaskId == nil }
        let dueToday = roots.filter { $0.dueDate.map { calendar.isDate($0, inSameDayAs: now) } == true }
        let overdue = roots.filter { $0.dueDate.map { $0 < today } == true }
            .sorted { ($0.dueDate ?? today, $0.id.uuidString) < ($1.dueDate ?? today, $1.id.uuidString) }
        func make(_ id: String, _ kind: HilanteInitiative.Kind, _ message: String,
                  proposal: HilanteInitiative.Proposal? = nil, action: String? = nil) -> HilanteInitiative {
            HilanteInitiative(id: id, kind: kind, message: message, proposal: proposal, actionLabel: action,
                              createdAt: now, status: proposal == nil ? .delivered : .pending)
        }
        var result: [HilanteInitiative] = []

        let ahead = commitments.filter { $0.startTime >= now }
        let nextDay = activeAgenda(events, from: tomorrow, to: dayAfter).filter { $0.isReminder != true && $0.startTime >= tomorrow }
        if let text = brief(hour: hour, greeting: PersonalGreeting.text(name: name, at: now, calendar: calendar) + ".",
                            commitments: commitments, ahead: ahead, tomorrow: nextDay,
                            dueToday: dueToday.count, overdue: overdue.count, calendar: calendar) {
            result.append(make("brief-\(day)", .morningBrief, text))
        }

        // Un candidato por pendiente: si se descarta uno, el siguiente puede proponerse más tarde.
        for slot in scheduleSlots(dueToday: dueToday, agenda: agenda, now: now, closing: closing, calendar: calendar) {
            let from = clock(slot.start, calendar), to = clock(slot.end, calendar)
            let deadline = slot.task.dueTime.flatMap { time -> String? in
                guard let due = moment(of: time, on: today, calendar), due > now else { return nil }
                return " Vence hoy a las \(clock(due, calendar))."
            } ?? " Vence hoy."
            result.append(make(
                "schedule-\(slot.task.id.uuidString)-\(day)", .scheduleTask,
                "Tienes libre de \(from) a \(to). ¿Agendo «\(slot.task.title)» en ese espacio?\(deadline)",
                proposal: .scheduleTask(taskID: slot.task.id, start: slot.start, end: slot.end),
                action: "Agendar a las \(from)"
            ))
        }

        if hour >= eveningHour, !dueToday.isEmpty {
            let ordered = dueToday.sorted { $0.id.uuidString < $1.id.uuidString }
            let lead = ordered.count == 1 ? "Quedó 1 pendiente de hoy" : "Quedaron \(ordered.count) pendientes de hoy"
            let ask = ordered.count == 1 ? "¿Lo paso a mañana?" : "¿Los paso a mañana?"
            result.append(make(
                "wrap-\(day)", .eveningWrap, "\(lead): \(titles(ordered)). \(ask)",
                proposal: .moveTasks(taskIDs: ordered.map(\.id), to: tomorrow), action: "Pasar a mañana"
            ))
        }

        if hour < eveningHour, !overdue.isEmpty {
            let lead = overdue.count == 1 ? "Tienes 1 pendiente atrasado" : "Tienes \(overdue.count) pendientes atrasados"
            let ask = overdue.count == 1 ? "¿Lo paso a hoy?" : "¿Los paso a hoy?"
            result.append(make(
                "overdue-\(day)", .moveOverdue, "\(lead): \(titles(overdue)). \(ask)",
                proposal: .moveTasks(taskIDs: overdue.map(\.id), to: today), action: "Pasar a hoy"
            ))
        }

        if canRemind {
            // Con margen: proponer un aviso que sonaría en minutos no ayuda.
            let margin = TimeInterval((reminderLead + 15) * 60)
            for event in ahead.filter({
                $0.effectiveSource == .local && ($0.reminderOffsets ?? []).isEmpty
                    && $0.startTime.timeIntervalSince(now) >= margin
            }).prefix(3) {
                result.append(make(
                    "remind-\(event.id.uuidString)-\(day)", .eventReminder,
                    "«\(event.title)» es hoy a las \(clock(event.startTime, calendar)). ¿Te aviso \(reminderLead) minutos antes?",
                    proposal: .remind(eventID: event.id, minutes: reminderLead), action: "Avisarme \(reminderLead) min antes"
                ))
            }
        }

        let blocks = commitments.filter { !$0.displayAsPointInTime && ($0.endTime ?? $0.startTime) > $0.startTime }
        for (first, second) in zip(blocks, blocks.dropFirst()) {
            guard let end = first.endTime, first.startTime > now,
                  calendar.isDate(first.startTime, inSameDayAs: now),
                  second.startTime.timeIntervalSince(end) <= 10 * 60 else { continue }
            let text = second.startTime < end
                ? "«\(first.title)» y «\(second.title)» se cruzan a las \(clock(second.startTime, calendar)). Puedes ajustar uno en Agenda."
                : "«\(first.title)» termina a las \(clock(end, calendar)) y «\(second.title)» empieza a las \(clock(second.startTime, calendar)). Si necesitas margen, puedes mover uno en Agenda."
            result.append(make("tight-\(first.id.uuidString)-\(second.id.uuidString)-\(day)", .tightAgenda, text))
            break
        }
        return result
    }

    /// Una propuesta pendiente deja de mostrarse cuando lo que la motivó cambió.
    static func isStillValid(
        _ initiative: HilanteInitiative, tasks: [FocusTask], events: [FocusEvent], now: Date, calendar: Calendar = .current
    ) -> Bool {
        guard initiative.status == .pending, let proposal = initiative.proposal,
              calendar.isDate(initiative.createdAt, inSameDayAs: now) else { return false }
        switch proposal {
        case .scheduleTask(let taskID, let start, let end):
            guard start > now, let task = tasks.first(where: { $0.id == taskID }), !task.done else { return false }
            let today = calendar.startOfDay(for: now)
            let agenda = activeAgenda(events, from: today, to: calendar.date(byAdding: .day, value: 1, to: today) ?? end)
            guard task.linkedEventId.map(Set(agenda.map(\.id)).contains) != true else { return false }
            return !agenda.contains { $0.linkedTaskIds.contains(taskID) || occupies($0, from: start, to: end) }
        case .moveTasks(let taskIDs, let day):
            return tasks.contains { task in
                taskIDs.contains(task.id) && !task.done
                    && task.dueDate.map { !calendar.isDate($0, inSameDayAs: day) } == true
            }
        case .remind(let eventID, let minutes):
            guard let event = events.first(where: { $0.id == eventID }),
                  event.status != .done, event.status != .cancelled else { return false }
            return (event.reminderOffsets ?? []).isEmpty
                && event.startTime.timeIntervalSince(now) > TimeInterval(minutes * 60)
        }
    }

    /// Respuesta corta a una propuesta: `true` acepta, `false` la descarta y
    /// `nil` significa que el texto es otra cosa y sigue su camino normal.
    static func decision(in text: String) -> Bool? {
        let normalized = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
        if ["si", "si por favor", "si gracias", "dale", "ok", "okay", "vale", "bueno", "claro", "perfecto", "de acuerdo",
            "hazlo", "agendalo", "agendala", "pasalos", "pasalo", "avisame", "si avisame", "adelante", "listo", "ya"]
            .contains(normalized) { return true }
        if ["no", "no gracias", "ahora no", "mejor no", "despues", "mas tarde", "dejalo", "dejalo asi", "descartalo",
            "cancela", "cancelalo"].contains(normalized) { return false }
        return nil
    }

    // MARK: - Detalles

    /// El saludo del día. Se escribe una vez, la primera vez que Focus se abre
    /// con algo que contar: en la mañana el día completo, en la tarde lo que
    /// queda y en la noche lo que viene mañana.
    private static func brief(hour: Int, greeting: String, commitments: [FocusEvent], ahead: [FocusEvent],
                              tomorrow: [FocusEvent], dueToday: Int, overdue: Int, calendar: Calendar) -> String? {
        func named(_ event: FocusEvent) -> String { "«\(event.title)» a las \(clock(event.startTime, calendar))" }
        let tasksText = dueToday == 0 ? nil : count(dueToday, "pendiente", "pendientes")
        var lines: [String]
        switch hour {
        case 5..<12:
            guard !(commitments.isEmpty && dueToday == 0 && overdue == 0) else { return nil }
            lines = [greeting]
            let eventsText = commitments.isEmpty ? nil : count(commitments.count, "compromiso", "compromisos")
            switch (eventsText, tasksText) {
            case let (agendaCount?, taskCount?): lines.append("Hoy tienes \(agendaCount) y \(taskCount).")
            case let (agendaCount?, nil): lines.append("Hoy tienes \(agendaCount).")
            case let (nil, taskCount?): lines.append("Hoy tienes \(taskCount).")
            default: lines.append("Hoy no tienes compromisos en la agenda.")
            }
            if let next = ahead.first { lines.append("Lo próximo es \(named(next)).") }
        case 12..<eveningHour:
            let remaining = ahead.count + dueToday
            guard remaining > 0 || overdue > 0 else { return nil }
            lines = [greeting]
            if remaining > 0 {
                let parts = [ahead.isEmpty ? nil : count(ahead.count, "compromiso", "compromisos"), tasksText].compactMap { $0 }
                lines.append("Hoy te \(remaining == 1 ? "queda" : "quedan") \(parts.joined(separator: " y ")).")
            }
            if let next = ahead.first { lines.append("Lo próximo es \(named(next)).") }
        case eveningHour...:
            // Los pendientes de hoy ya tienen su propia propuesta de cierre.
            guard !ahead.isEmpty || !tomorrow.isEmpty else { return nil }
            lines = [greeting]
            if let next = ahead.first {
                lines.append(ahead.count == 1 ? "Hoy todavía tienes \(named(next))."
                             : "Hoy todavía tienes \(ahead.count) compromisos. Lo próximo es \(named(next)).")
            }
            if let first = tomorrow.first {
                lines.append(tomorrow.count == 1 ? "Mañana tienes \(named(first))."
                             : "Mañana tienes \(tomorrow.count) compromisos. El primero es \(named(first)).")
            }
            return lines.joined(separator: " ")
        default:
            return nil
        }
        if overdue > 0 { lines.append(overdue == 1 ? "Hay 1 pendiente atrasado." : "Hay \(overdue) pendientes atrasados.") }
        return lines.joined(separator: " ")
    }

    private static func scheduleSlots(
        dueToday: [FocusTask], agenda: [FocusEvent], now: Date, closing: Date, calendar: Calendar
    ) -> [(task: FocusTask, start: Date, end: Date)] {
        let today = calendar.startOfDay(for: now)
        guard let opening = calendar.date(bySettingHour: openingHour, minute: 0, second: 0, of: today) else { return [] }
        let agendaIDs = Set(agenda.map(\.id))
        let scheduled = Set(agenda.flatMap(\.linkedTaskIds))
        let pending = dueToday.filter { $0.linkedEventId.map(agendaIDs.contains) != true && !scheduled.contains($0.id) }
            .map { task -> (task: FocusTask, deadline: Date) in
                // Un plazo que ya pasó no impide avanzar el pendiente antes del cierre del día.
                let due = task.dueTime.flatMap { moment(of: $0, on: today, calendar) }
                return (task, due.map { $0 > now ? min($0, closing) : closing } ?? closing)
            }
            .sorted {
                if $0.deadline != $1.deadline { return $0.deadline < $1.deadline }
                if $0.task.priority != $1.task.priority { return rank($0.task.priority) < rank($1.task.priority) }
                return $0.task.id.uuidString < $1.task.id.uuidString
            }
        guard !pending.isEmpty else { return [] }
        let earliest = roundedUp(max(now.addingTimeInterval(10 * 60), opening), toMinutes: 15, calendar)
        let ends = agenda.compactMap { $0.displayAsPointInTime ? nil : $0.endTime }.filter { $0 >= earliest }
        let starts = ([earliest] + ends).sorted()
        return pending.prefix(5).compactMap { item in
            for start in starts {
                let end = start.addingTimeInterval(windowLength)
                guard end <= item.deadline else { break }
                if !agenda.contains(where: { occupies($0, from: start, to: end) }) { return (item.task, start, end) }
            }
            return nil
        }
    }

    private static func activeAgenda(_ events: [FocusEvent], from day: Date, to nextDay: Date) -> [FocusEvent] {
        events.filter {
            $0.status != .done && $0.status != .cancelled
                && $0.startTime < nextDay && max($0.startTime, $0.endTime ?? $0.startTime) >= day
        }.sorted {
            if $0.startTime != $1.startTime { return $0.startTime < $1.startTime }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    private static func occupies(_ event: FocusEvent, from start: Date, to end: Date) -> Bool {
        if event.isReminder != true, let until = event.endTime, until > event.startTime {
            return event.startTime < end && until > start
        }
        return event.startTime >= start && event.startTime < end
    }

    private static func moment(of time: Date, on day: Date, _ calendar: Calendar) -> Date? {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        guard let hour = parts.hour, let minute = parts.minute else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    private static func roundedUp(_ date: Date, toMinutes step: Int, _ calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: date)
        let minutes = Int((date.timeIntervalSince(start) / 60).rounded(.up))
        let rounded = ((minutes + step - 1) / step) * step
        return start.addingTimeInterval(TimeInterval(rounded * 60))
    }

    static func clock(_ date: Date, _ calendar: Calendar) -> String {
        String(format: "%02d:%02d", calendar.component(.hour, from: date), calendar.component(.minute, from: date))
    }

    private static func dayKey(_ day: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func count(_ value: Int, _ singular: String, _ plural: String) -> String {
        value == 1 ? "1 \(singular)" : "\(value) \(plural)"
    }

    private static func titles(_ tasks: [FocusTask]) -> String {
        let named = tasks.prefix(2).map { "«\($0.title)»" }
        let rest = tasks.count - named.count
        if rest > 0 { return named.joined(separator: ", ") + " y \(rest) más" }
        return named.joined(separator: " y ")
    }

    private static func rank(_ priority: TaskPriority) -> Int {
        switch priority {
        case .alta: return 0
        case .media: return 1
        case .baja: return 2
        }
    }
}
