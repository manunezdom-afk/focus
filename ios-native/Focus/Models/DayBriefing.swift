import Foundation

/// El día contado en voz alta en unos treinta segundos: qué hay, en orden, y qué conviene mover. Se arma en este
/// iPhone, sin IA, con palabras que suenan bien leídas: «a las nueve y media», no «9:30».
struct DayBriefing: Equatable {
    struct Line: Identifiable, Equatable {
        enum Kind: Equatable { case hello, agenda, event(UUID), tasks, birthday, clash([UUID]), suggestion(String), free }
        let id: Int
        let text: String
        let kind: Kind
    }

    let lines: [Line]
    /// Cuenta el de mañana cuando hoy ya no queda nada.
    let isTomorrow: Bool

    var text: String { lines.map(\.text).joined(separator: " ") }
    /// Lo que tarda en decirlo, de cinco en cinco.
    var seconds: Int {
        let words = text.split(whereSeparator: \.isWhitespace).count
        return max(5, Int((Double(words) / 2.6 / 5).rounded()) * 5)
    }

    /// Más cosas que estas no se retienen de oído.
    static let spokenEvents = 5

    struct Input {
        var name: String?
        var events: [FocusEvent] = []
        var tasks: [FocusTask] = []
        /// Quién está de cumpleaños hoy (0) y mañana (1), ya dicho: «Ana», «tu mamá».
        var birthdays: [Int: [String]] = [:]
        /// Lo que Focus propone, ya en palabras, y de qué propuesta es.
        var suggestion: (id: String, text: String)?
        var mode: FocusMode?
    }

    static func make(_ input: Input, now: Date, calendar: Calendar = .current) -> DayBriefing {
        let today = calendar.startOfDay(for: now), hour = calendar.component(.hour, from: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        let left = agenda(input.events, from: now, day: today, calendar: calendar)
        // De noche y sin nada pendiente, lo útil es lo de mañana.
        let isTomorrow = left.isEmpty && hour >= 19
        let day = isTomorrow ? tomorrow : today, start = isTomorrow ? tomorrow : now
        let agenda = isTomorrow ? Self.agenda(input.events, from: tomorrow, day: tomorrow, calendar: calendar) : left
        var texts: [(String, Line.Kind)] = []

        let greeting = hour < 5 || hour >= 20 ? "Buenas noches" : hour < 12 ? "Buenos días" : "Buenas tardes"
        texts.append(("\(greeting)\(input.name.map { ", \($0)" } ?? "").", .hello))
        for who in input.birthdays[isTomorrow ? 1 : 0] ?? [] { texts.append(("\(isTomorrow ? "Mañana" : "Hoy") está de cumpleaños \(who).", .birthday)) }

        let allDay = agenda.filter { isAllDay($0, calendar) }, timed = agenda.filter { !isAllDay($0, calendar) }
        let when = isTomorrow ? "Mañana" : hour < 12 ? "Hoy" : "Hoy todavía"
        let dayName = isTomorrow ? "Mañana \(day.formatted(style(calendar).weekday(.wide)))" : when
        if timed.isEmpty {
            let resting = input.mode?.kind == .vacation ? "Estás de vacaciones y no tienes nada en la agenda." : "\(isTomorrow || hour < 12 ? dayName : "Hoy ya") no tienes nada \(isTomorrow || hour < 12 ? "" : "más ")en la agenda."
            texts.append((resting, .agenda))
        } else {
            texts.append(("\(dayName) tienes \(count(timed.count, "cosa", "cosas", solo: "una sola cosa")).", .agenda))
        }
        for event in allDay.prefix(2) { texts.append(("Todo el día: \(bare(event.title)).", .event(event.id))) }
        texts += tell(timed, now: start, isTomorrow: isTomorrow, calendar: calendar)

        if input.mode?.hidesTasks != true, let line = tasks(input.tasks, agenda: agenda, day: day, hasAgenda: !timed.isEmpty, calendar: calendar) { texts.append((line, .tasks)) }
        if let clash = clash(in: timed, now: start, calendar: calendar) { texts.append((clash.text, .clash(clash.ids))) }
        else if let suggestion = input.suggestion { texts.append((suggestion.text, .suggestion(suggestion.id))) }
        else if let free = free(after: timed, now: start, calendar: calendar) { texts.append((free, .free)) }
        return DayBriefing(lines: texts.enumerated().map { Line(id: $0.offset, text: $0.element.0, kind: $0.element.1) }, isTomorrow: isTomorrow)
    }

    // MARK: Lo que hay

    /// Lo que queda de ese día, sin despertadores: para eso ya sonó la alarma.
    static func agenda(_ events: [FocusEvent], from moment: Date, day: Date, calendar: Calendar) -> [FocusEvent] {
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return [] }
        return events.filter { event in
            guard event.status != .done, event.status != .cancelled, event.startTime < next, !isWakeUp(event) else { return false }
            if event.isReminder == true || event.knownEnd == nil { return event.startTime >= moment }
            return (event.knownEnd ?? event.startTime) > moment
        }.sorted { ($0.startTime, $0.id.uuidString) < ($1.startTime, $1.id.uuidString) }
    }

    static func isWakeUp(_ event: FocusEvent) -> Bool {
        event.alarm == true && (SpokenTitle(event.title).wakesUp || AboutMe.fold(event.title).range(of: #"^(?:alarma|despertador)\b"#, options: .regularExpression) != nil)
    }

    static func isAllDay(_ event: FocusEvent, _ calendar: Calendar) -> Bool {
        guard let end = event.knownEnd else { return false }
        return calendar.startOfDay(for: event.startTime) == event.startTime && end.timeIntervalSince(event.startTime) >= 23 * 3600
    }

    private static func tell(_ agenda: [FocusEvent], now: Date, isTomorrow: Bool, calendar: Calendar) -> [(String, Line.Kind)] {
        var part: String?
        func at(_ date: Date) -> String {
            let said = partOfDay(date, calendar)
            defer { part = said }
            return clock(date, calendar, sayingPart: said != part)
        }
        let shown = agenda.count > spokenEvents ? Array(agenda.prefix(spokenEvents - 1)) : agenda
        var texts = shown.enumerated().map { index, event -> (String, Line.Kind) in
            let title = SpokenTitle(fullTitle(event))
            if event.startTime <= now, !isTomorrow, let end = event.knownEnd {
                let thing = title.obligation.replacingOccurrences(of: "^tienes ", with: "", options: .regularExpression)
                return ("Ahora tienes \(thing), hasta \(at(end)).", .event(event.id))
            }
            let time = at(event.startTime), isLast = index == agenda.count - 1 && agenda.count > 2
            switch title {
            case .action(let text):
                return ("\(index == 0 ? "A" : isLast ? "Y a" : "Después, a") \(time)\(index == 0 || isLast ? "" : ",") tienes que \(text).", .event(event.id))
            case .thing, .quoted:
                let name = bare(fullTitle(event))
                return (index == 0 ? "Partes a \(time) con \(name)." : isLast ? "Y terminas con \(name) a \(time)." : "Después, \(name) a \(time).", .event(event.id))
            }
        }
        if agenda.count > shown.count, let last = agenda.last {
            texts.append(("Y \(count(agenda.count - shown.count, "cosa más", "cosas más")), la última a \(at(last.startTime)).", .agenda))
        }
        return texts
    }

    /// «reunión de equipo»; lo que Focus no reconoce, tal como lo escribió la persona.
    private static func bare(_ title: String) -> String {
        switch SpokenTitle(title) {
        case .action(let text), .thing(let text): return text
        case .quoted(let text): return text.isEmpty ? "algo sin nombre" : text
        }
    }

    /// «Prueba» con «Historia» debajo es «Prueba de Historia».
    private static func fullTitle(_ event: FocusEvent) -> String {
        guard let subtitle = event.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines), !subtitle.isEmpty, subtitle.count <= 40,
              !AboutMe.fold(event.title).contains(AboutMe.fold(subtitle)) else { return event.title }
        return "\(event.title) de \(subtitle)"
    }

    private static func tasks(_ tasks: [FocusTask], agenda: [FocusEvent], day: Date, hasAgenda: Bool, calendar: Calendar) -> String? {
        let scheduled = Set(agenda.flatMap(\.linkedTaskIds)), shown = Set(agenda.map(\.id))
        let due = tasks.filter { task in
            guard !task.done, task.parentTaskId == nil, let date = task.dueDate, calendar.isDate(date, inSameDayAs: day) else { return false }
            return !scheduled.contains(task.id) && task.linkedEventId.map(shown.contains) != true
        }
        guard !due.isEmpty else { return nil }
        let names = due.prefix(3).map { SpokenTitle($0.title) }, rest = due.count - names.count
        let actions = names.compactMap { name -> String? in if case .action(let text) = name { return text } else { return nil } }
        let lead = hasAgenda ? "Además tienes" : "Sí tienes"
        if actions.count == names.count, rest == 0 { return "\(lead) que \(list(actions))." }
        return "\(lead) \(count(due.count, "tarea", "tareas")): \(list(names.enumerated().map { bare(due[$0.offset].title) }, rest: rest))."
    }

    // MARK: Qué conviene mover

    /// Dos compromisos que se pisan.
    static func clash(in agenda: [FocusEvent], now: Date, calendar: Calendar) -> (ids: [UUID], text: String)? {
        let busy = agenda.filter { $0.isReminder != true && $0.knownEnd != nil && $0.startTime > now }
        for (index, one) in busy.enumerated() {
            guard let end = one.knownEnd, let other = busy.dropFirst(index + 1).first(where: { $0.startTime < end.addingTimeInterval(-5 * 60) }) else { continue }
            return ([one.id, other.id], "Ojo: \(bare(one.title)) y \(bare(other.title)) se cruzan a \(clock(other.startTime, calendar)). Te conviene mover una de las dos.")
        }
        return nil
    }

    /// La primera propuesta de la pestaña Focus, dicha en voz alta. Lo que no se resuelve en una frase no se cuenta.
    static func suggestion(_ initiative: HilanteInitiative, decision: FocusDesk.Decision, rest: RestedDay? = nil, now: Date, calendar: Calendar = .current) -> String? {
        guard let proposal = initiative.proposal else { return nil }
        func span(_ slot: DateInterval) -> String {
            let day = calendar.isDate(slot.start, inSameDayAs: now) ? "" : FocusStarterPlanner.dayName(slot.start, now: now, calendar: calendar) + " "
            return "\(day)de \(clock(slot.start, calendar, article: false, sayingPart: partOfDay(slot.start, calendar) != partOfDay(slot.end, calendar))) a \(clock(slot.end, calendar, article: false))"
        }
        switch proposal {
        case .scheduleTask:
            let lead = initiative.id.hasPrefix(QuietDay.ideaPrefix) ? "Podrías" : "Te conviene"
            return decision.slot.map { "\(lead) \(SpokenTitle(decision.title).pursuit) \(span($0)): ese rato lo tienes libre." }
        case .addHabit:
            guard let slot = decision.slot else { return nil }
            let what = initiative.kind == .study ? "Te conviene \(bare(decision.title))" : "Te propongo \(bare(decision.title))"
            let day = calendar.isDate(slot.start, inSameDayAs: now) ? "" : " " + FocusStarterPlanner.dayName(slot.start, now: now, calendar: calendar)
            let time = slot.duration >= 15 * 60 ? span(slot) : "a \(clock(slot.start, calendar))"
            return "\(what)\(slot.duration >= 15 * 60 ? "" : day) \(time).\(decision.why.map { " \($0)" } ?? "")"
        case .moveTasks(let ids, let day):
            let to = calendar.isDate(day, inSameDayAs: now) ? "hoy" : "mañana"
            let late = initiative.kind == .moveOverdue
            if initiative.kind == .rest {
                return (rest?.reason.map { $0 + " " } ?? "") + "Para que hoy sea más liviano, te conviene pasar a \(to) \(ids.count == 1 ? "la tarea que puede" : "las \(words(ids.count)) tareas que pueden") esperar."
            }
            guard ids.count > 1, decision.title.first?.isNumber == true else {
                return "\(SpokenTitle(decision.title).cited) \(late ? "quedó atrasada" : "quedó sin hacer"): te conviene pasarla a \(to)."
            }
            return "Tienes \(count(ids.count, "tarea", "tareas")) \(late ? "atrasadas" : "sin hacer"): te conviene pasarlas a \(to)."
        case .remind(_, let minutes):
            return "\(SpokenTitle(decision.title).cited) todavía no tiene aviso: puedo avisarte \(HilanteInitiativePlanner.shortSpan(minutes)) antes."
        case .extendSeries, .addConnected: return nil
        }
    }

    private static func free(after agenda: [FocusEvent], now: Date, calendar: Calendar) -> String? {
        guard let last = agenda.compactMap({ $0.isReminder == true ? nil : $0.knownEnd }).max(), agenda.allSatisfy({ $0.startTime <= last }),
              (12...20).contains(calendar.component(.hour, from: last)) else { return nil }
        return "Desde \(clock(last, calendar)) quedas libre."
    }

    // MARK: Cómo se dice

    /// «las nueve y media de la mañana», «la una de la tarde», «las seis y cuarto».
    static func clock(_ date: Date, _ calendar: Calendar, article: Bool = true, sayingPart: Bool = true) -> String {
        let hour = calendar.component(.hour, from: date), minute = calendar.component(.minute, from: date)
        let twelve = hour % 12 == 0 ? 12 : hour % 12
        let name = twelve == 1 ? "una" : words(twelve)
        let past: String
        switch minute {
        case 0: past = ""
        case 15: past = " y cuarto"
        case 30: past = " y media"
        case 1..<30: past = " y \(words(minute))"
        default: past = " \(words(minute))"
        }
        return "\(article ? (twelve == 1 ? "la " : "las ") : "")\(name)\(past)\(sayingPart ? " " + partOfDay(date, calendar) : "")"
    }

    static func partOfDay(_ date: Date, _ calendar: Calendar) -> String {
        switch calendar.component(.hour, from: date) {
        case 0: return "de la noche"
        case 1...5: return "de la madrugada"
        case 6...11: return "de la mañana"
        case 12: return "del día"
        case 13...19: return "de la tarde"
        default: return "de la noche"
        }
    }

    private static let speller: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.numberStyle = .spellOut
        return formatter
    }()

    static func words(_ number: Int) -> String { speller.string(from: NSNumber(value: number)) ?? "\(number)" }

    /// «una tarea», «tres cosas».
    private static func count(_ number: Int, _ one: String, _ many: String, solo: String? = nil) -> String {
        number == 1 ? solo ?? "una \(one)" : "\(number == 21 ? "veintiuna" : words(number)) \(many)"
    }

    private static func list(_ names: [String], rest: Int = 0) -> String {
        if rest > 0 { return names.joined(separator: ", ") + " y \(words(rest)) más" }
        guard let last = names.last, names.count > 1 else { return names.first ?? "" }
        let and = last.range(of: "^(?:i|hi(?!e))", options: [.regularExpression, .caseInsensitive]) == nil ? "y" : "e"
        return names.dropLast().joined(separator: ", ") + " \(and) \(last)"
    }

    private static func style(_ calendar: Calendar) -> Date.FormatStyle {
        var style = Date.FormatStyle(locale: Locale(identifier: "es_MX"))
        style.timeZone = calendar.timeZone
        return style
    }
}
