import Foundation

/// Una meta de la persona, con lo que hace falta para que ocurra: un rato, cuánto dura y cuántas veces por semana.
struct Goal: Identifiable, Equatable {
    let id: String
    /// Cómo lo recuerda Focus: «Quieres hacer ejercicio seguido».
    let phrase: String
    /// Cómo queda en la agenda: «Ejercicio».
    let block: String
    let minutes: Int
    let perWeek: Int
    let section: EventSection
    /// Cuenta todo lo de ese tipo: un partido de fútbol también es ejercicio.
    var countsSection = false
}

/// Lo que la persona ajusta en «Tus metas». Vive en este iPhone, igual que lo que Focus sabe de ella.
struct GoalBook: Codable, Equatable {
    /// Veces por semana que eligió.
    var targets: [String: Int] = [:]
    /// Ratos que pasaron y dijo que no hizo.
    var skipped: [UUID: Date] = [:]
}

/// Metas con seguimiento. Se calcula en el iPhone, sin IA: con lo que la persona contó que quiere
/// lograr y su agenda de la semana, de lunes a domingo.
enum Goals {
    static let range = 1...7
    static let limit = 5

    struct Progress: Identifiable, Equatable {
        let goal: Goal
        /// Ya pasó en su agenda y no dijo que no lo hizo.
        let done: [FocusEvent]
        let skipped: [FocusEvent]
        let planned: [FocusEvent]
        var id: String { goal.id }
        var missing: Int { max(0, goal.perWeek - done.count - planned.count) }
        var isReached: Bool { done.count >= goal.perWeek }
    }

    /// El rato concreto que se propone.
    struct Step: Equatable {
        let progress: Progress
        let slot: DateInterval
        /// La cuenta incluye algo de Salud: en la conversación, que se le manda al asistente, no se dice.
        var usesHealth = false
    }

    // MARK: Cuáles son

    /// Lo que trae cada opción de «¿Qué te gustaría lograr?».
    private static let known: [String: (block: String, minutes: Int, perWeek: Int, section: EventSection, countsSection: Bool)] = [
        "estudios": ("Estudiar", 60, 3, .estudio, true),
        "trabajo": ("Avanzar en mi trabajo", 60, 2, .foco, false),
        "proyecto": ("Avanzar en mi proyecto", 60, 2, .foco, false),
        "ejercicio": ("Ejercicio", 45, 3, .entrenamiento, true),
        "orden": ("Ordenar mi semana", 30, 1, .foco, false),
        "aprender": ("Aprender algo nuevo", 45, 2, .estudio, false),
        "descanso": ("Descansar", 45, 2, .descanso, false),
        "familia": ("Tiempo con mi familia y amigos", 90, 1, .personal, false),
    ]

    /// Hasta el build 76 decía «mi gente», y no se entendía de quién hablaba. Lo ya guardado se lee con las palabras de ahora.
    static func reworded(_ text: String) -> String {
        guard text.localizedCaseInsensitiveContains("gente") else { return text }
        return [("Quieres tener más tiempo para tu gente", "Quieres pasar más tiempo con tu familia y tus amigos"),
                ("Tiempo con mi gente", "Tiempo con mi familia y amigos")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1, options: .caseInsensitive) }
    }

    static func all(in about: AboutMe, book: GoalBook) -> [Goal] {
        var seen = Set<String>()
        let goals = (about.known[.metas] ?? []).compactMap { memory -> Goal? in
            let value = memory.value.trimmingCharacters(in: CharacterSet(charactersIn: " .\n"))
            guard !value.isEmpty else { return nil }
            if let option = AboutTopic.metas.options.first(where: { AboutMe.fold($0.value) == AboutMe.fold(value) }), let plan = known[option.id] {
                guard seen.insert(option.id).inserted else { return nil }
                return Goal(id: option.id, phrase: option.value, block: plan.block, minutes: plan.minutes,
                            perWeek: book.targets[option.id] ?? plan.perWeek, section: plan.section, countsSection: plan.countsSection)
            }
            // Con sus palabras: «titularme en marzo», o «Quieres titularte en marzo» si lo contó conversando.
            let id = memory.key
            guard seen.insert(id).inserted else { return nil }
            let short = value.replacingOccurrences(of: #"^(?:quier(?:o|es)|me gustar[ií]a|te gustar[ií]a|(?:mi|tu) meta es) "#, with: "", options: [.regularExpression, .caseInsensitive])
            let isTold = AboutMe.fold(value).hasPrefix("quieres ") || AboutMe.fold(value).hasPrefix("te gustaria ")
            return Goal(id: id, phrase: isTold ? value : "Tu meta: «\(short)»", block: "Avanzar: " + clipped(short), minutes: 60,
                        perWeek: book.targets[id] ?? 2, section: section(of: short))
        }
        return Array(goals.prefix(limit))
    }

    private static func clipped(_ text: String) -> String {
        guard text.count > 48 else { return text }
        let words = text.prefix(47).split(separator: " ").dropLast()
        return words.joined(separator: " ") + "…"
    }

    private static func section(of text: String) -> EventSection {
        let folded = AboutMe.fold(text)
        if folded.range(of: #"\b(?:entren\w*|ejercicio|corr\w+|gimnasio|gym|deporte|nadar|maraton|peso)\b"#, options: .regularExpression) != nil { return .entrenamiento }
        if folded.range(of: #"\b(?:estudi\w*|titul\w*|examen|prueba|curso|aprend\w*|ingles|leer)\b"#, options: .regularExpression) != nil { return .estudio }
        return .foco
    }

    // MARK: Cómo va la semana

    static func week(of date: Date, _ calendar: Calendar) -> DateInterval {
        var monday = calendar
        monday.firstWeekday = 2
        return monday.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: calendar.startOfDay(for: date), duration: 7 * 86_400)
    }

    static func progress(_ goals: [Goal], events: [FocusEvent], book: GoalBook, now: Date, calendar: Calendar = .current) -> [Progress] {
        let week = week(of: now, calendar), blocks = Set(goals.map { PersonalHabits.normalized($0.block) })
        let agenda = events.filter { $0.status != .cancelled && $0.isReminder != true && $0.startTime >= week.start && $0.startTime < week.end }
            .sorted { $0.startTime < $1.startTime }
        return goals.map { goal in
            let own = PersonalHabits.normalized(goal.block)
            let mine = agenda.filter { event in
                let title = PersonalHabits.normalized(reworded(event.title))
                return title == own || goal.countsSection && event.section == goal.section && !blocks.contains(title)
            }
            let past = mine.filter { $0.status == .done || $0.lastsUntil <= now }
            return Progress(goal: goal, done: past.filter { book.skipped[$0.id] == nil }, skipped: past.filter { book.skipped[$0.id] != nil },
                            planned: mine.filter { $0.status != .done && $0.lastsUntil > now })
        }
    }

    // MARK: Qué proponer

    static let proposalPrefix = "goal-"

    /// La meta más atrasada que todavía tiene un rato hoy o mañana. Una al día; si esta semana ya
    /// dijo dos veces que no, esa meta espera a la próxima.
    static func step(_ progress: [Progress], days: [FreeTime.Day], best: ClosedRange<Int>?, initiatives: [HilanteInitiative],
                     now: Date, calendar: Calendar = .current) -> Step? {
        let week = week(of: now, calendar)
        let proposed = initiatives.filter { $0.id.hasPrefix(proposalPrefix) && $0.createdAt >= week.start }
        guard !proposed.contains(where: { calendar.isDate($0.createdAt, inSameDayAs: now) }) else { return nil }
        let behind = progress.filter { item in
            item.missing > 0 && proposed.filter { $0.status == .dismissed && $0.id.hasPrefix(proposalPrefix + item.goal.id + "|") }.count < 2
        }.sorted { Double($0.done.count + $0.planned.count) / Double($0.goal.perWeek) < Double($1.done.count + $1.planned.count) / Double($1.goal.perWeek) }
        for item in behind {
            if let slot = slot(for: item, in: days.prefix(2).filter { $0.date < week.end && !DayOff.isFeast($0.date, calendar) }, best: best, now: now, calendar: calendar) { return Step(progress: item, slot: slot) }
        }
        return nil
    }

    /// Un día en que ya la hace, o que quiere libre, no se le suma otra vez, aunque falten varias.
    static func slot(for item: Progress, in days: [FreeTime.Day], best: ClosedRange<Int>?, now: Date, calendar: Calendar = .current) -> DateInterval? {
        let taken = (item.done + item.planned).map { calendar.startOfDay(for: $0.startTime) }
        // Su mejor momento es para rendir: descansar o ver a los suyos se propone en la tarde.
        let calm = [.personal, .descanso].contains(item.goal.section)
        return slot(of: item.goal.minutes, in: days.filter { !$0.isKeptFree && !taken.contains($0.date) }, best: calm ? nil : best, now: now, calendar: calendar)
    }

    /// En su mejor momento, o al final de la tarde si no se sabe cuál es; si no cabe ahí, en el primer rato.
    static func slot(of minutes: Int, in days: [FreeTime.Day], best: ClosedRange<Int>?, now: Date, calendar: Calendar) -> DateInterval? {
        let length = TimeInterval(minutes * 60), soonest = now.addingTimeInterval(45 * 60), hours = best ?? (17 * 60)...(21 * 60)
        for day in days {
            guard let from = calendar.date(byAdding: .minute, value: hours.lowerBound, to: day.date),
                  let to = calendar.date(byAdding: .minute, value: hours.upperBound, to: day.date) else { continue }
            for gap in day.gaps {
                let start = max(gap.start, from)
                if start >= soonest, start.addingTimeInterval(length) <= min(gap.end, to) { return DateInterval(start: start, duration: length) }
            }
            for gap in day.gaps where gap.start >= soonest && gap.start.addingTimeInterval(length) <= gap.end {
                return DateInterval(start: gap.start, duration: length)
            }
        }
        return nil
    }

    static func proposalID(_ step: Step, now: Date, calendar: Calendar) -> String {
        proposalPrefix + step.progress.goal.id + "|" + key(now, calendar)
    }

    static func message(_ step: Step, now: Date, calendar: Calendar = .current) -> String {
        let item = step.progress, goal = item.goal
        let free = "\(calendar.isDate(step.slot.start, inSameDayAs: now) ? "Hoy" : "Mañana") a las \(HilanteInitiativePlanner.clock(step.slot.start, calendar)) tienes libre: "
            + "¿agendo \(FreeTime.length(goal.minutes)) de «\(goal.block)»?"
        guard !step.usesHealth else { return "\(goal.phrase). \(free)" }
        let ahead = item.planned.isEmpty ? "" : " y \(item.planned.count) en tu agenda"
        let week = item.done.isEmpty && item.planned.isEmpty ? "Esta semana todavía no tienes un rato para eso" : "Esta semana llevas \(item.done.count) de \(goal.perWeek)\(ahead)"
        return "\(goal.phrase). \(week). \(free)"
    }

    // MARK: El domingo

    private static func key(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func recapID(now: Date, calendar: Calendar) -> String { "goals-" + key(week(of: now, calendar).start, calendar) }

    /// «Ejercicio, 2 de 3».
    static func counts(_ progress: [Progress]) -> String {
        progress.map { "\($0.goal.block.replacingOccurrences(of: "Avanzar: ", with: "")), \($0.done.count) de \($0.goal.perWeek)" }.joined(separator: ". ") + "."
    }

    /// El domingo desde las 17:00, en la conversación y en Hoy.
    static func recap(_ progress: [Progress], usesHealth: Bool = false, now: Date, calendar: Calendar = .current) -> String? {
        guard !progress.isEmpty, calendar.component(.weekday, from: now) == 1, calendar.component(.hour, from: now) >= 17 else { return nil }
        guard !usesHealth else { return "Cerró tu semana. Cómo te fue con cada meta está en Agenda › Libre › Tus metas." }
        let reached = progress.filter(\.isReached).count
        let end = reached == progress.count ? "Cumpliste todo lo que te propusiste."
            : progress.contains { !$0.done.isEmpty } ? "Mañana empieza otra semana: te propongo los ratos que faltan."
            : "Esta semana no se dio. Mañana empieza otra y te propongo un primer rato."
        return "Así cerró tu semana. \(counts(progress)) \(end) Si algo no lo hiciste, corrígelo en Agenda › Libre › Tus metas."
    }

    /// El mismo resumen como notificación, el domingo a las 19:00 o lo más cerca que dejen las horas que eligió: con lo que habrá pasado
    /// a esa hora.
    static func sundayTip(_ goals: [Goal], events: [FocusEvent], book: GoalBook, now: Date, calendar: Calendar = .current,
                          own: ((Date) -> WritingHours.Span?)? = nil) -> ProactiveAdvice? {
        let week = week(of: now, calendar)
        guard !goals.isEmpty, let sunday = calendar.date(byAdding: .day, value: 6, to: week.start),
              let span = own.map({ $0(sunday) }) ?? (0, 24 * 60) else { return nil }
        let minutes = max(min(19 * 60, span.close), span.open)
        guard let fire = calendar.date(bySettingHour: minutes / 60 % 24, minute: minutes % 60, second: 0, of: sunday), fire > now else { return nil }
        let progress = progress(goals, events: events, book: book, now: fire, calendar: calendar)
        return ProactiveAdvice(id: ProactiveAdvice.identifierPrefix + recapID(now: now, calendar: calendar), fireDate: fire, expiresAt: week.end,
                               title: "Así va tu semana", body: counts(progress), destination: .desk, kind: .goals)
    }
}
