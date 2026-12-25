import Foundation

/// La pestaña Focus: lo que hay para decidir, lo que Focus averiguó y lo que sigue de cerca por la persona.
/// Se arma con lo que ya está en este iPhone; no llama a la IA.
enum FocusDesk {
    // MARK: Decide

    /// Una propuesta contada para decidir de un vistazo: qué, cuándo y por qué.
    struct Decision: Identifiable, Equatable {
        /// El de la propuesta.
        let id: String
        let title: String
        var when: String?
        var why: String?
        let action: String
        /// Solo lo que se agenda puede ir a otra hora.
        var slot: DateInterval?
    }

    static let decisionLimit = 5

    static func decision(_ initiative: HilanteInitiative, tasks: [FocusTask], events: [FocusEvent], goals: [Goals.Progress], rest: RestedDay? = nil,
                         now: Date, calendar: Calendar = .current) -> Decision? {
        guard let proposal = initiative.proposal else { return nil }
        switch proposal {
        case .scheduleTask(let taskID, let start, let end):
            guard let task = tasks.first(where: { $0.id == taskID }) else { return nil }
            return Decision(id: initiative.id, title: task.title, when: span(start, end, now: now, calendar: calendar),
                            why: "\(due(task, now: now, calendar: calendar)) y ese rato lo tienes libre.", action: "Agendar", slot: DateInterval(start: start, end: end))
        case .addHabit(let title, let start, let end, _, let isReminder, _):
            let why: String?
            if initiative.kind == .goal {
                why = goals.first { $0.goal.block == title }.map { week($0) + "." } ?? withoutQuestion(initiative.message)
            } else if initiative.kind == .study {
                // «Tienes «Prueba de historia» el viernes.»
                why = initiative.message.components(separatedBy: ". ").first.map { $0 + "." }
            } else {
                why = "\(PersonalHabits.weekdayPlural(calendar.component(.weekday, from: start))) lo haces a esta hora."
            }
            return Decision(id: initiative.id, title: title, when: span(start, isReminder ? nil : end, now: now, calendar: calendar), why: why, action: "Agendar",
                            slot: DateInterval(start: start, end: max(end ?? start, start)))
        case .moveTasks(let taskIDs, let day):
            let moving = taskIDs.compactMap { id in tasks.first { $0.id == id && !$0.done } }
            guard let first = moving.first else { return nil }
            let late = initiative.kind == .moveOverdue
            let action = "Pasar a \(calendar.isDate(day, inSameDayAs: now) ? "hoy" : "mañana")"
            if initiative.kind == .rest {
                // «Dormiste casi cinco horas. Comprar pan y Pagar la luz pueden esperar.»
                return Decision(id: initiative.id, title: "Un día más liviano",
                                why: [rest?.reason, "\(list(moving.map(\.title))) \(moving.count == 1 ? "puede" : "pueden") esperar."].compactMap { $0 }.joined(separator: " "),
                                action: action)
            }
            guard moving.count > 1 else {
                return Decision(id: initiative.id, title: first.title, why: late ? "Quedó atrasada." : "Quedó sin hacer hoy.", action: action)
            }
            return Decision(id: initiative.id, title: late ? "\(moving.count) tareas atrasadas" : "\(moving.count) tareas de hoy sin hacer",
                            why: list(moving.map(\.title)), action: action)
        case .remind(let eventID, let minutes):
            guard let event = events.first(where: { $0.id == eventID }) else { return nil }
            return Decision(id: initiative.id, title: event.title, when: span(event.startTime, nil, now: now, calendar: calendar), why: "Todavía no tiene aviso.",
                            action: "Avisarme \(HilanteInitiativePlanner.shortSpan(minutes)) antes")
        case .extendSeries(let lastID):
            guard let last = events.first(where: { $0.id == lastID }) else { return nil }
            let ended = calendar.startOfDay(for: last.startTime) < calendar.startOfDay(for: now)
            return Decision(id: initiative.id, title: last.title,
                            when: "\(ended ? "Terminó" : "Termina") \(ended ? "ayer" : FocusStarterPlanner.dayName(last.startTime, now: now, calendar: calendar))",
                            why: "Es algo de todos los días. ¿Sigo hasta que me digas que pare?", action: initiative.actionLabel ?? "Seguir siempre")
        case .addConnected(let title, _, let time):
            let place = initiative.message.components(separatedBy: " tienes «").first.map { $0.prefix(1).lowercased() + $0.dropFirst() }
            return Decision(id: initiative.id, title: title, when: time.map { span($0, nil, now: now, calendar: calendar) } ?? "Para hoy",
                            why: place.map { "Lo tienes \($0) y no en Focus." }, action: initiative.actionLabel ?? "Sumar a mis tareas")
        }
    }

    /// «Mañana, de 17:00 a 18:00».
    static func span(_ start: Date, _ end: Date?, now: Date, calendar: Calendar) -> String {
        let day = FocusStarterPlanner.dayName(start, now: now, calendar: calendar), from = HilanteInitiativePlanner.clock(start, calendar)
        let when = day.prefix(1).uppercased() + day.dropFirst()
        guard let end, end > start else { return "\(when) a las \(from)" }
        return "\(when), de \(from) a \(HilanteInitiativePlanner.clock(end, calendar))"
    }

    private static func due(_ task: FocusTask, now: Date, calendar: Calendar) -> String {
        guard let day = task.dueDate else {
            switch task.category {
            case .hoy: return "La elegiste para hoy"
            case .semana: return "Es para esta semana"
            case .algunDia: return "No tiene fecha"
            }
        }
        if calendar.startOfDay(for: day) > now { return "Es para \(FocusStarterPlanner.dayName(day, now: now, calendar: calendar))" }
        guard let time = task.dueTime else { return "Vence hoy" }
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        guard let at = calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: now), at > now else { return "Vence hoy" }
        return "Vence hoy a las \(HilanteInitiativePlanner.clock(at, calendar))"
    }

    /// «Comprar pan, Pagar la luz y 2 más».
    private static func list(_ titles: [String]) -> String {
        if titles.count <= 2 { return titles.joined(separator: " y ") }
        return "\(titles.prefix(2).joined(separator: ", ")) y \(titles.count - 2) más"
    }

    /// Lo que dice una propuesta, sin lo que pregunta: los botones ya lo preguntan.
    static func withoutQuestion(_ text: String) -> String {
        text.replacingOccurrences(of: #"\s*¿[^?]*\?"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #":$"#, with: ".", options: .regularExpression)
    }

    /// Otros ratos libres para lo mismo, lo más cerca posible de la hora que se propuso: uno por día.
    static func otherTimes(_ slot: DateInterval, days: [FreeTime.Day], calendar: Calendar = .current, limit: Int = 4) -> [DateInterval] {
        let minutes = max(slot.duration, 15 * 60)
        let wanted = calendar.component(.hour, from: slot.start) * 60 + calendar.component(.minute, from: slot.start)
        return Array(days.filter { !$0.isKeptFree }.compactMap { day -> DateInterval? in
            guard let ideal = calendar.date(bySettingHour: wanted / 60, minute: wanted % 60, second: 0, of: day.date) else { return nil }
            return day.gaps.compactMap { gap -> DateInterval? in
                guard gap.end.timeIntervalSince(gap.start) >= minutes else { return nil }
                let start = min(max(ideal, gap.start), gap.end.addingTimeInterval(-minutes))
                // Ese mismo rato no es otra hora: en ese día se ofrece lo que queda después.
                guard abs(start.timeIntervalSince(slot.start)) < minutes else { return DateInterval(start: start, duration: minutes) }
                let later = slot.start.addingTimeInterval(max(minutes, 3600))
                return later >= gap.start && later.addingTimeInterval(minutes) <= gap.end ? DateInterval(start: later, duration: minutes) : nil
            }.min { abs($0.start.timeIntervalSince(ideal)) < abs($1.start.timeIntervalSince(ideal)) }
        }.prefix(limit))
    }

    // MARK: Te averigüé

    /// Lo de internet sirve hasta que pasa, o tres días si no tiene fecha. Lo demás, el día en que lo escribió.
    static func notes(_ notes: [DayNote], opinions: [NoteOpinion], now: Date, calendar: Calendar = .current) -> [DayNote] {
        let unwanted = Set(opinions.filter { !$0.liked }.map(\.id))
        return Array(notes.filter { note in
            guard note.status != .scheduled, note.at <= now, !unwanted.contains(note.id) else { return false }
            guard let source = note.source, source.link != nil else { return calendar.isDate(note.at, inSameDayAs: now) }
            return source.expires(calendar).map { $0 > now } ?? (now.timeIntervalSince(note.at) < 3 * 86_400)
        }.sorted { $0.at > $1.at }.prefix(3))
    }

    static func notesTitle(_ notes: [DayNote]) -> String { notes.allSatisfy { $0.source != nil } ? "Te averigüé" : "Te escribí" }

    /// Lo que se le pide a Focus al tocar «Agendar» en algo que averiguó.
    static func scheduleRequest(_ note: DayNote) -> String { "Agenda esto que me averiguaste: «\(note.text)»" }

    /// Tiene día u hora, y todavía no está en la agenda.
    static func canSchedule(_ note: DayNote, events: [FocusEvent], now: Date, calendar: Calendar = .current) -> Bool {
        guard let source = note.source, let day = source.day(calendar), source.expires(calendar).map({ $0 > now }) == true,
              !events.contains(where: { $0.id == note.eventID && calendar.isDate($0.startTime, inSameDayAs: day) }) else { return false }
        guard let at = source.moment(calendar) else { return !events.contains { calendar.isDate($0.startTime, inSameDayAs: day) && mentions(note.text, $0.title) } }
        return !events.contains { abs($0.startTime.timeIntervalSince(at)) < 60 && $0.status != .cancelled }
    }

    private static func mentions(_ text: String, _ title: String) -> Bool {
        let words = Set(AboutMe.fold(title).split(whereSeparator: { !$0.isLetter }).filter { $0.count >= 5 })
        return !words.isDisjoint(with: AboutMe.fold(text).split(whereSeparator: { !$0.isLetter }))
    }

    // MARK: Sigo de cerca

    enum Page: String, Hashable, CaseIterable, Identifiable {
        case birthdays, goals, topics
        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .birthdays: return "gift"
            case .goals: return "flag"
            case .topics: return "star"
            }
        }

        /// Para quien todavía no tiene ninguno.
        var invitation: (title: String, detail: String) {
            switch self {
            case .birthdays: return ("Un cumpleaños", "Te aviso antes, con ideas para el regalo.")
            case .goals: return ("Una meta", "Te propongo ratos y llevo la cuenta.")
            case .topics: return ("Un tema", "Tu equipo, un artista: te cuento si viene algo.")
            }
        }
    }

    struct Followed: Identifiable, Equatable {
        let id: String
        let page: Page
        let symbol: String
        let title: String
        let detail: String
    }

    static func followed(birthdays: [Birthdays.Next], goals: [Goals.Progress], topics: [FollowedTopics.Topic], seen: [String: Date],
                         topicsPaused: Bool, now: Date, calendar: Calendar = .current) -> [Followed] {
        let near = birthdays.filter { $0.days <= 45 }.prefix(2)
        // Sin ninguno cerca igual se ve el próximo: la persona sabe que están anotados.
        let people = (near.isEmpty ? birthdays.prefix(1) : near).map { next in
            Followed(id: "birthday.\(next.person.id.uuidString)", page: .birthdays, symbol: Page.birthdays.symbol,
                     title: "Cumpleaños de \(next.person.who)", detail: countdown(next, calendar: calendar))
        }
        let aims = goals.prefix(3).map { item in
            Followed(id: "goal.\(item.id)", page: .goals, symbol: item.isReached ? "checkmark.circle" : Page.goals.symbol, title: item.goal.block, detail: week(item))
        }
        let followed = topics.prefix(3).map { topic in
            Followed(id: "topic.\(topic.id.uuidString)", page: .topics, symbol: topic.kind.symbol, title: topic.name,
                     detail: topicsPaused ? "En pausa: los mensajes del día están apagados" : FollowedTopics.status(topic, seen: seen, now: now, calendar: calendar))
        }
        return people + aims + followed
    }

    /// Lo que todavía no sigue.
    static func missing(_ followed: [Followed]) -> [Page] {
        let there = Set(followed.map(\.page))
        return Page.allCases.filter { !there.contains($0) }
    }

    private static func countdown(_ next: Birthdays.Next, calendar: Calendar) -> String {
        switch next.days {
        case 0: return "Es hoy"
        case 1: return "Es mañana"
        case 2...30: return "En \(next.days) días, \(Birthdays.when(next, calendar: calendar))"
        default: return "Es \(Birthdays.when(next, calendar: calendar))"
        }
    }

    /// «Esta semana llevas 2 de 3 y tienes 1 en la agenda».
    static func week(_ item: Goals.Progress) -> String {
        if item.isReached { return "Cumplida esta semana: \(item.done.count) de \(item.goal.perWeek)" }
        let ahead = item.planned.isEmpty ? "" : " y tienes \(item.planned.count) en la agenda"
        return "Esta semana llevas \(item.done.count) de \(item.goal.perWeek)\(ahead)"
    }

    // MARK: El saludo

    /// «Un encargo listo, dos decisiones y algo que te averigüé».
    static func summary(decisions: Int, errands: [Errand] = [], notes: [DayNote], follows: Bool) -> (title: String, detail: String) {
        var parts: [String] = []
        let open = errands.filter { !$0.closed }, ready = open.filter { $0.phase == .ready }.count
        if ready > 0 { parts.append(ready == 1 ? "un encargo listo" : "\(number(ready)) encargos listos") }
        else if open.contains(where: { [.question, .nothing, .cannot, .failed].contains($0.phase) }) { parts.append("novedades de tu encargo") }
        if decisions > 0 { parts.append(decisions == 1 ? "una decisión" : "\(number(decisions)) decisiones") }
        if !notes.isEmpty { parts.append(notes.allSatisfy { $0.source != nil } ? "algo que te averigüé" : notes.count == 1 ? "un mensaje" : "\(number(notes.count)) mensajes") }
        guard !parts.isEmpty else {
            if open.contains(where: { $0.phase == .searching }) { return ("Estoy en eso", "Busco lo que me pediste. Puedes seguir con lo tuyo.") }
            return follows ? ("Todo al día", "Cuando vea algo que te sirva, te lo dejo aquí.")
                : ("Trabajo para ti", "Te propongo qué hacer y cuándo, averiguo lo que te sirve y sigo de cerca lo que me pidas.")
        }
        let text = parts.count > 2 ? "\(parts.dropLast().joined(separator: ", ")) y \(parts[parts.count - 1])" : parts.joined(separator: " y ")
        return ("Esto tengo para ti", text.prefix(1).uppercased() + text.dropFirst())
    }

    private static func number(_ value: Int) -> String {
        let names = ["cero", "una", "dos", "tres", "cuatro", "cinco"]
        return names.indices.contains(value) ? names[value] : "\(value)"
    }
}
