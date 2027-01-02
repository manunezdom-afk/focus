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
        /// Lo mismo en pocas palabras, para completar «Focus te propone».
        let brief: String
        var when: String?
        var why: String?
        let action: String
        /// Solo lo que se agenda puede ir a otra hora.
        var slot: DateInterval?
    }

    static let decisionLimit = 5

    /// `onlyToday`: así se cuenta en Hoy, sin nombrar otros días.
    static func decision(_ initiative: HilanteInitiative, tasks: [FocusTask], events: [FocusEvent], goals: [Goals.Progress], rest: RestedDay? = nil,
                         standardAlerts: [Int] = EventAlertStyle.beforeAndStart.offsets, onlyToday: Bool = false, now: Date, calendar: Calendar = .current) -> Decision? {
        guard let proposal = initiative.proposal else { return nil }
        switch proposal {
        case .scheduleTask(let taskID, let start, let end):
            guard let task = tasks.first(where: { $0.id == taskID }) else { return nil }
            let isLater = task.dueDate.map { calendar.startOfDay(for: $0) > now } == true
            return Decision(id: initiative.id, title: task.title, brief: "Agendar «\(task.title)» \(at(start, now: now, calendar: calendar))", when: span(start, end, now: now, calendar: calendar),
                            why: onlyToday && isLater ? "Puedes adelantarla: ese rato lo tienes libre." : "\(due(task, now: now, calendar: calendar)) y ese rato lo tienes libre.",
                            action: "Agendar", slot: DateInterval(start: start, end: end))
        case .addHabit(let title, let start, let end, _, let isReminder, _):
            let why: String?
            if initiative.kind == .goal {
                why = goals.first { $0.goal.block == title }.map { week($0) + "." } ?? withoutQuestion(initiative.message)
            } else if initiative.kind == .study {
                // «Tienes «Prueba de historia» el viernes.»
                let exam = initiative.message.components(separatedBy: ". ").first
                let name = exam.flatMap { text in text.range(of: "«.+»", options: .regularExpression).map { String(text[$0]) } }
                why = onlyToday ? name.map { "Se acerca \($0)." } : exam.map { $0 + "." }
            } else {
                why = "\(PersonalHabits.weekdayPlural(calendar.component(.weekday, from: start))) lo haces a esta hora."
            }
            return Decision(id: initiative.id, title: title, brief: "Agendar «\(title)» \(at(start, now: now, calendar: calendar))",
                            when: span(start, isReminder ? nil : end, now: now, calendar: calendar), why: why, action: "Agendar",
                            slot: DateInterval(start: start, end: max(end ?? start, start)))
        case .moveTasks(let taskIDs, let day):
            let moving = taskIDs.compactMap { id in tasks.first { $0.id == id && !$0.done } }
            guard let first = moving.first else { return nil }
            let late = initiative.kind == .moveOverdue
            let to = calendar.isDate(day, inSameDayAs: now) ? "hoy" : "mañana", action = "Pasar a \(to)"
            let brief = "Pasar \(moving.count == 1 ? "«\(first.title)»" : "\(moving.count) tareas") a \(to)"
            if initiative.kind == .rest {
                // «Dormiste casi cinco horas. Comprar pan y Pagar la luz pueden esperar.»
                return Decision(id: initiative.id, title: "Un día más liviano", brief: brief,
                                why: [rest?.reason, "\(list(moving.map(\.title))) \(moving.count == 1 ? "puede" : "pueden") esperar."].compactMap { $0 }.joined(separator: " "),
                                action: action)
            }
            guard moving.count > 1 else {
                return Decision(id: initiative.id, title: first.title, brief: brief, why: late ? "Quedó atrasada." : "Quedó sin hacer hoy.", action: action)
            }
            return Decision(id: initiative.id, title: late ? "\(moving.count) tareas atrasadas" : "\(moving.count) tareas de hoy sin hacer", brief: brief,
                            why: list(moving.map(\.title)), action: action)
        case .remind(let eventID, let minutes):
            guard let event = events.first(where: { $0.id == eventID }) else { return nil }
            return Decision(id: initiative.id, title: event.title, brief: "Avisarte \(HilanteInitiativePlanner.shortSpan(minutes)) antes de «\(event.title)»",
                            when: span(event.startTime, nil, now: now, calendar: calendar), why: alertsNow(standardAlerts),
                            action: "Avisarme \(HilanteInitiativePlanner.shortSpan(minutes)) antes")
        case .remindAlways(let eventID, let minutes):
            guard let event = events.first(where: { $0.id == eventID }) else { return nil }
            return Decision(id: initiative.id, title: event.title, brief: "Avisarte siempre \(HilanteInitiativePlanner.shortSpan(minutes)) antes de «\(event.title)»",
                            when: span(event.startTime, nil, now: now, calendar: calendar),
                            why: "Se repite: te avisaría siempre \(HilanteInitiativePlanner.span(minutes)) antes.", action: "Avisarme siempre")
        case .extendSeries(let lastID):
            guard let last = events.first(where: { $0.id == lastID }) else { return nil }
            let ended = calendar.startOfDay(for: last.startTime) < calendar.startOfDay(for: now)
            return Decision(id: initiative.id, title: last.title, brief: "Seguir con «\(last.title)» todos los días",
                            when: "\(ended ? "Terminó" : "Termina") \(ended ? "ayer" : FocusStarterPlanner.dayName(last.startTime, now: now, calendar: calendar))",
                            why: "Es algo de todos los días. ¿Sigo hasta que me digas que pare?", action: initiative.actionLabel ?? "Seguir siempre")
        case .addConnected(let title, _, let time):
            let place = initiative.message.components(separatedBy: " tienes «").first.map { $0.prefix(1).lowercased() + $0.dropFirst() }
            return Decision(id: initiative.id, title: title, brief: "Sumar «\(title)» a tus tareas", when: time.map { span($0, nil, now: now, calendar: calendar) } ?? "Para hoy",
                            why: place.map { "Lo tienes \($0) y no en Focus." }, action: initiative.actionLabel ?? "Sumar a mis tareas")
        // El día armado tiene su propia tarjeta (`DayPlanCard`).
        case .arrange: return nil
        }
    }

    /// «a las 17:00», y con su día si no es hoy.
    private static func at(_ start: Date, now: Date, calendar: Calendar) -> String {
        let clock = NotificationCopy.atClock(start, timeZone: calendar.timeZone)
        return calendar.isDate(start, inSameDayAs: now) ? clock : "\(FocusStarterPlanner.dayName(start, now: now, calendar: calendar)) \(clock)"
    }

    /// Con cuánto tiempo avisa hoy, para decidir si hace falta más.
    private static func alertsNow(_ standard: [Int]) -> String {
        guard let first = standard.max() else { return "Todavía no tiene aviso." }
        return first == 0 ? "Por ahora te aviso a la hora." : "Por ahora te aviso \(FocusEvent.leadLabel(first)) antes."
    }

    /// «Mañana, de 17:00 a 18:00» o «de 5:00 a 6:00 p. m.», según el reloj del iPhone.
    static func span(_ start: Date, _ end: Date?, now: Date, calendar: Calendar) -> String {
        let day = FocusStarterPlanner.dayName(start, now: now, calendar: calendar)
        let when = day.prefix(1).uppercased() + day.dropFirst()
        guard let end, end > start else { return "\(when) \(NotificationCopy.atClock(start, timeZone: calendar.timeZone))" }
        return "\(when), \(NotificationCopy.fromTo(start, end, timeZone: calendar.timeZone))"
    }

    private static func due(_ task: FocusTask, now: Date, calendar: Calendar) -> String {
        guard let day = task.dueDate else { return task.category == .semana ? "Es para esta semana" : "No tiene fecha" }
        if calendar.startOfDay(for: day) > now { return "Es para \(FocusStarterPlanner.dayName(day, now: now, calendar: calendar))" }
        guard let time = task.dueTime else { return "Vence hoy" }
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        guard let at = calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: now), at > now else { return "Vence hoy" }
        return "Vence hoy \(NotificationCopy.atClock(at, timeZone: calendar.timeZone))"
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

    private static let request = "Agenda esto que me averiguaste: «"

    /// Lo que se le pide a Focus al tocar «Agendar» en algo que averiguó.
    static func scheduleRequest(_ note: DayNote) -> String { "\(request)\(note.text)»" }

    /// Ese pedido no lo escribió la persona: en la conversación sus horas se ven con el reloj del iPhone, como en la tarjeta
    /// que tocó. Lo que la persona escribe se ve tal como lo escribió.
    static func shown(_ message: String, locale: Locale = .current) -> String {
        guard message.hasPrefix(request), message.hasSuffix("»") else { return message }
        return "\(request)\(OwnClock.show(String(message.dropFirst(request.count).dropLast()), locale: locale))»"
    }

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

    // MARK: Lo que Focus lleva

    /// Las páginas de la pestaña Focus. En la portada hay una línea por cada una.
    enum Page: String, Hashable, CaseIterable, Identifiable {
        case errands, findings, birthdays, goals, topics
        /// «Ayudas» y cada una de ellas.
        case help, things, car, shopping, loans, spare, split, meet, mentions, kits, expiries
        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .errands: return "magnifyingglass"
            case .findings: return "text.bubble"
            case .birthdays: return "gift"
            case .goals: return "flag"
            case .topics: return "star"
            case .help: return "square.grid.2x2"
            case .things, .car, .shopping, .loans, .spare, .split, .meet, .mentions, .kits, .expiries: return help?.symbol ?? "square.grid.2x2"
            }
        }
    }

    /// Una línea de la portada: siempre el mismo nombre, y cómo va. Si todavía no hay nada, para qué sirve.
    struct Door: Identifiable, Equatable {
        let page: Page
        let title: String
        let detail: String
        /// Llegó algo que no ha visto, o tiene que contestar.
        var calls = false
        var isWorking = false
        var id: Page { page }
    }

    /// `shown`: los cumpleaños que ya tienen su tarjeta más arriba. No se repiten.
    static func doors(errands: [Errand], canAsk: Bool, notes: [DayNote], isUnread: Bool = false, birthdays: [Birthdays.Next], shown: Set<UUID> = [], goals: [Goals.Progress],
                      topics: [String], topicsPaused: Bool, help: String? = nil, calendar: Calendar = .current) -> [Door] {
        var doors: [Door] = []
        // Con más de cuatro, cada una en su renglón: así la portada entera cabe en un iPhone de tamaño normal.
        let isFull = [canAsk || !errands.isEmpty, help != nil, !notes.isEmpty].filter { $0 }.count > 1
        func idle(_ detail: String, _ short: String) -> String { isFull ? short : detail }
        if canAsk || !errands.isEmpty { doors.append(door(to: errands, idle: idle("Lo busco en internet y te aviso.", "Lo busco y te aviso."))) }
        if let help { doors.append(Door(page: .help, title: "Ayudas", detail: help)) }
        if let last = notes.first { doors.append(Door(page: .findings, title: notesTitle(notes), detail: last.text, calls: isUnread)) }
        let next = birthdays.first { !shown.contains($0.person.id) }
        doors.append(Door(page: .birthdays, title: "Cumpleaños",
                          detail: next.map { countdown($0, calendar: calendar) } ?? (birthdays.isEmpty ? idle("Te aviso antes, con ideas para el regalo.", "Te aviso con tiempo.")
                              : birthdays.count == 1 ? "Uno anotado" : "\(birthdays.count) anotados")))
        doors.append(Door(page: .goals, title: "Metas", detail: goals.isEmpty ? idle("Te propongo ratos y llevo la cuenta.", "Te busco los ratos.")
            : list(goals.map { "\($0.goal.block) \($0.done.count) de \($0.goal.perWeek)" })))
        doors.append(Door(page: .topics, title: "Temas", detail: topics.isEmpty ? idle("Sigo a tu equipo o artista y te cuento.", "Te cuento qué pasa.")
            : topicsPaused ? "En pausa" : list(topics)))
        return doors
    }

    /// Primero lo que espera a la persona; después, lo que va en camino.
    private static func door(to errands: [Errand], idle: String) -> Door {
        func door(_ detail: String, calls: Bool = false, isWorking: Bool = false) -> Door {
            Door(page: .errands, title: "Encargos", detail: detail, calls: calls, isWorking: isWorking)
        }
        let cards = Errands.cards(errands), isNew = cards.contains { !$0.seen }
        func titles(_ phases: Set<Errand.Phase>) -> [String] { cards.filter { phases.contains($0.phase) }.map(\.title) }
        let ready = titles([.ready]), moving = titles([.searching]), watched = Errands.watched(errands)
        if let asked = titles([.question]).first { return door("Me falta un dato: \(asked)", calls: true) }
        if !ready.isEmpty { return door(ready.count == 1 ? "Listo: \(ready[0])" : "\(ready.count) listos", calls: isNew) }
        if let other = titles([.nothing, .cannot, .failed]).first { return door("Novedades: \(other)", calls: isNew) }
        if !moving.isEmpty { return door(moving.count == 1 ? "Buscando: \(moving[0])" : "Buscando \(moving.count) cosas", isWorking: true) }
        if let later = titles([.waiting]).first { return door("Lo retomo mañana: \(later)") }
        guard let first = watched.first else { return door(idle) }
        return door(watched.count == 1 ? "Atento a: \(first.title)" : "Atento a \(watched.count) cosas")
    }

    /// «Ana, en 6 días».
    private static func countdown(_ next: Birthdays.Next, calendar: Calendar) -> String {
        let who = next.person.who, when = (2...30).contains(next.days) ? "en \(next.days) días" : Birthdays.when(next, calendar: calendar)
        return "\(who.prefix(1).uppercased() + who.dropFirst()), \(when)"
    }

    /// «Esta semana llevas 2 de 3 y tienes 1 en la agenda».
    static func week(_ item: Goals.Progress) -> String {
        if item.isReached { return "Cumplida esta semana: \(item.done.count) de \(item.goal.perWeek)" }
        let ahead = item.planned.isEmpty ? "" : " y tienes \(item.planned.count) en la agenda"
        return "Esta semana llevas \(item.done.count) de \(item.goal.perWeek)\(ahead)"
    }

    // MARK: El saludo

    /// Con algo por decidir basta el título: lo demás está a la vista. Si no, «Un encargo listo y algo que te averigüé».
    static func summary(cards: Int, errands: [Errand] = [], notes: [DayNote], follows: Bool) -> (title: String, detail: String?) {
        let ours = "Esto tengo para ti", open = errands.filter { !$0.closed }, ready = open.filter { $0.phase == .ready }.count
        if cards > 0 { return (ours, nil) }
        var parts: [String] = []
        if ready > 0 { parts.append(ready == 1 ? "un encargo listo" : "\(number(ready)) encargos listos") }
        else if open.contains(where: { [.question, .nothing, .cannot, .failed].contains($0.phase) }) { parts.append("novedades de tu encargo") }
        if !notes.isEmpty { parts.append(notes.allSatisfy { $0.source != nil } ? "algo que te averigüé" : notes.count == 1 ? "un mensaje" : "\(number(notes.count)) mensajes") }
        let text = parts.joined(separator: " y ")
        if !text.isEmpty { return (ours, text.prefix(1).uppercased() + text.dropFirst()) }
        if open.contains(where: { $0.phase == .searching }) { return ("Estoy en eso", "Busco lo que me pediste. Puedes seguir con lo tuyo.") }
        return follows ? ("Todo al día", "Cuando vea algo que te sirva, te lo dejo aquí.") : ("Trabajo para ti", "Averiguo, te propongo y te aviso. Tú decides.")
    }

    private static func number(_ value: Int) -> String {
        let names = ["cero", "una", "dos", "tres", "cuatro", "cinco"]
        return names.indices.contains(value) ? names[value] : "\(value)"
    }
}
