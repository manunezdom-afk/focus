import Foundation

/// «Se me atrasó todo»: ordena otra vez lo que queda de hoy. Lo calcula el iPhone, sin IA ni internet.
///
/// Lo que tiene su hora (con otras personas, de salud, un viaje, lo que viene del calendario) no se toca. Lo propio se
/// corre en el mismo orden al primer rato donde cabe, y lo que ya no alcanza pasa a otro día. Nada cambia hasta que la
/// persona lo acepta, y cada actividad se puede decidir aparte.
struct LateDay: Equatable {
    enum Pace: Hashable {
        /// Retoma en tantos minutos: se corre solo lo necesario.
        case resume(after: Int)
        /// Todo lo propio, tantos minutos más tarde.
        case push(by: Int)

        static let now = Pace.resume(after: 0)
        /// Lo que se ofrece en la hoja.
        static let resumes = [0, 15, 30, 60, 120].map { Pace.resume(after: $0) }
        static let pushes = [15, 30, 60, 120].map { Pace.push(by: $0) }
    }

    /// Lo que la persona decidió sobre una actividad.
    enum Choice: Hashable { case move, keep, later, done }

    enum Fate: Equatable {
        /// Sigue a su hora.
        case stays
        /// Más tarde hoy, o el día en que cabe.
        case moves(DateInterval)
        /// Hoy no alcanza y no hace falta buscarle otro día: ese le toca de nuevo.
        case repeats(on: Date)
        /// No cupo en toda la semana: queda como está.
        case homeless
        /// Quedó más temprano y puede que ya la haya hecho: solo se mueve si lo dice.
        case left
        case done
    }

    struct Item: Identifiable, Equatable {
        let event: FocusEvent
        /// Su hora ya llegó.
        let isBehind: Bool
        /// Tiene su hora: no se mueve si no lo pide.
        let isFixed: Bool
        let fate: Fate

        var id: UUID { event.id }
        var slot: DateInterval {
            if case .moves(let slot) = fate { return slot }
            return DateInterval(start: event.startTime, end: max(event.lastsUntil, event.startTime))
        }
        /// Los minutos que ocupa.
        var minutes: Int { Int(event.lastsUntil.timeIntervalSince(event.startTime) / 60) }
        var comesAgain: Bool { if case .repeats = fate { return true } else { return false } }
        /// Se mueve si la persona lo pide: lo del calendario se cambia en el calendario.
        var canMove: Bool { event.effectiveSource == .local }
    }

    let now: Date
    /// En el orden en que van a quedar.
    let items: [Item]
    private let midnight: Date

    /// Lo que va a pasar hoy.
    var today: [Item] {
        items.filter { item in
            switch item.fate {
            case .stays: return true
            case .moves(let slot): return slot.start < midnight
            default: return false
            }
        }
    }
    /// Lo que pasa a otro día.
    var later: [Item] { items.filter { if case .moves(let slot) = $0.fate { return slot.start >= midnight } else { return false } } }
    var skipped: [Item] { items.filter { $0.comesAgain || $0.fate == .homeless } }
    var finished: [Item] { items.filter { $0.fate == .done } }
    var earlier: [Item] { items.filter { $0.fate == .left } }

    // MARK: Lo que cambia al aceptarlo

    var moved: [FocusEvent] {
        items.compactMap { item in
            guard case .moves(let slot) = item.fate else { return nil }
            var event = item.event
            event.endTime = event.endTime.map { slot.start.addingTimeInterval($0.timeIntervalSince(event.startTime)) }
            event.startTime = slot.start
            event.status = .scheduled
            return event
        }
    }
    var completed: [FocusEvent] {
        finished.map { item in
            var event = item.event
            event.status = .done
            return event
        }
    }
    /// Lo que se salta hoy y todavía ocupaba su hora. Lo que ya pasó se queda donde está.
    var dropped: [FocusEvent] { items.filter { $0.comesAgain && !$0.isBehind }.map(\.event) }
    var changes: Int { moved.count + completed.count + dropped.count }
    /// Queda algo propio que se pueda correr.
    var hasSomethingToMove: Bool { items.contains { !$0.isFixed && $0.fate != .left } }

    // MARK: Ordenar

    /// Lo que quedó más atrás que esto, lo más probable es que ya lo haya hecho.
    static let recent: TimeInterval = 3 * 3600

    /// - Parameter doing: lo que está haciendo ahora con una sesión de foco, y hasta cuándo.
    static func plan(events: [FocusEvent], about: AboutMe, pace: Pace = .now, choices: [UUID: Choice] = [:],
                     doing: (id: UUID?, until: Date)? = nil, now: Date, calendar: Calendar = .current) -> LateDay {
        let today = calendar.startOfDay(for: now)
        guard let next = calendar.date(byAdding: .day, value: 1, to: today) else { return LateDay(now: now, items: [], midnight: now) }
        let midnight = calendar.startOfDay(for: next), hours = about.hours(from: 8 * 60, to: 22 * 60)
        let closing = calendar.date(bySettingHour: hours.close / 60, minute: hours.close % 60, second: 0, of: today) ?? midnight
        let agenda = events.filter { $0.startTime >= today && $0.startTime < midnight && counts($0) }.sorted { $0.startTime < $1.startTime }

        var delay = 0, push = 0
        switch pace {
        case .resume(let minutes): delay = max(minutes, 0)
        case .push(let minutes): push = max(minutes, 0)
        }
        var opening = rounded(now.addingTimeInterval(TimeInterval(delay * 60)), calendar)
        if let doing { opening = max(opening, rounded(doing.until, calendar)) }
        let busy = about.busy(from: today, to: midnight, calendar: calendar).map { DateInterval(start: $0.startTime, end: max($0.lastsUntil, $0.startTime)) }

        // Primero lo que no se mueve: lo demás se acomoda a su alrededor.
        func stays(_ event: FocusEvent) -> Bool {
            if event.effectiveSource != .local || event.id == doing?.id { return true }
            switch choices[event.id] {
            case .keep: return true
            case .move, .later, .done: return false
            case nil: return hasItsHour(event)
            }
        }
        var taken = agenda.filter { stays($0) && $0.lastsUntil > now }.map { DateInterval(start: $0.startTime, end: $0.lastsUntil) }
        var found: [Item] = [], elsewhere: [FocusEvent] = []

        for event in agenda {
            let isBehind = event.startTime <= now, fixed = event.effectiveSource != .local || hasItsHour(event), choice = choices[event.id]
            func add(_ fate: Fate) { found.append(Item(event: event, isBehind: isBehind, isFixed: fixed, fate: fate)) }
            if choice == .done { add(.done); continue }
            if stays(event) {
                // Una reunión que ya fue no tiene nada que decidir.
                if event.lastsUntil > now { add(.stays) } else if choice == .keep { add(.left) }
                continue
            }
            if choice == nil, event.lastsUntil <= now.addingTimeInterval(-recent) { add(.left); continue }
            let length = event.lastsUntil.timeIntervalSince(event.startTime)
            if choice != .later {
                // Lo que ya tenía tarde puede seguir siendo tarde; lo demás no pasa de la hora en que se acuesta.
                let limit = min(midnight, max(closing, event.lastsUntil.addingTimeInterval(1800)))
                let own = DateInterval(start: event.startTime, duration: length)
                // Lo que estaba dentro de sus horas de trabajo o de clases es parte de ellas.
                let walls = taken + (busy.contains { overlap($0, own) } ? [] : busy)
                let wanted = max(opening, event.startTime.addingTimeInterval(TimeInterval(push * 60)))
                if let slot = room(for: length, from: wanted, until: limit, around: walls, calendar) {
                    taken.append(slot)
                    add(slot.start == event.startTime ? .stays : .moves(slot))
                    continue
                }
            }
            // Mañana ya le toca otra vez: correrlo la dejaría dos veces.
            let name = AboutMe.fold(event.title)
            func again(on day: Date) -> Bool {
                events.contains { $0.id != event.id && $0.status != .cancelled && AboutMe.fold($0.title) == name && calendar.isDate($0.startTime, inSameDayAs: day) }
            }
            if again(on: next) { add(.repeats(on: next)); continue }
            let days = FreeTime.days(events: events + elsewhere, tasks: [], about: about, now: now, calendar: calendar, count: 8).dropFirst()
            guard let slot = another(length, near: event.startTime, in: Array(days), calendar) else { add(.homeless); continue }
            if again(on: slot.start) { add(.repeats(on: slot.start)); continue }
            elsewhere.append(FocusEvent(title: event.title, startTime: slot.start, endTime: slot.end))
            add(.moves(slot))
        }
        return LateDay(now: now, items: found.sorted { $0.slot.start < $1.slot.start }, midnight: midnight)
    }

    /// Hoy tiene algo propio que pudo atrasarse: quedó atrás hace poco, o viene.
    static func isUseful(events: [FocusEvent], now: Date, calendar: Calendar = .current) -> Bool { !own(events, now, calendar).isEmpty }

    /// Algo suyo ya debería haber partido y todavía viene otra cosa suya: es el momento de ofrecerlo. El resto del
    /// tiempo está en el botón +.
    static func looksLate(events: [FocusEvent], now: Date, calendar: Calendar = .current) -> Bool {
        let own = own(events, now, calendar)
        return own.contains { $0.startTime <= now.addingTimeInterval(-600) } && own.contains { $0.startTime > now }
    }

    private static func own(_ events: [FocusEvent], _ now: Date, _ calendar: Calendar) -> [FocusEvent] {
        events.filter {
            $0.effectiveSource == .local && calendar.isDate($0.startTime, inSameDayAs: now) && counts($0) && $0.lastsUntil > now.addingTimeInterval(-recent) && !hasItsHour($0)
        }
    }

    /// Un recordatorio o una alarma no ocupan un rato.
    private static func counts(_ event: FocusEvent) -> Bool {
        event.status != .done && event.status != .cancelled && event.isReminder != true && event.alarm != true && ![.wake, .medicine].contains(event.art)
    }

    /// Depende de otras personas, de un lugar que atiende a esa hora o de un transporte. Es solo el punto de partida:
    /// en la hoja se cambia con un toque.
    static func hasItsHour(_ event: FocusEvent) -> Bool {
        let text = AboutMe.fold([event.title, event.subtitle ?? ""].joined(separator: " ")).trimmingCharacters(in: .whitespaces)
        func says(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        // «Llegar a la reunión» se corre con la reunión, no sola.
        if DayMoment(event.title, end: event.knownEnd)?.standsAlone == false { return true }
        // Una jornada entera no es un rato que se pueda correr.
        if event.link?.service != nil || says(withSomeone) || says(shift) || event.lastsUntil.timeIntervalSince(event.startTime) >= 5 * 3600 { return true }
        // Estudiar para la prueba no es la prueba, y almorzar en casa no espera a nadie.
        if says(ownDoing) || says(ownBreak) { return false }
        return event.section == .reunion || says(appointment) || appointments.contains(event.art)
    }
    private static let withSomeone = #"\bcon (?!calma\b|tiempo\b|musica\b|todo\b)\w+"#
    private static let shift = #"^(?:el |la )?(?:trabajo|pega|oficina|colegio|liceo|escuela|universidad|u|jornada)$"#
    private static let ownDoing = #"^(?:estudi(?:ar|o)|prepar(?:ar|acion)|repas(?:ar|o)|practicar|escribir|redactar|terminar|avanzar|leer|ordenar|limpiar|lavar|cocinar|llamar|comprar|revisar|corregir|planificar|organizar|armar|investigar|descans(?:ar|o)|meditar|dibujar|editar|planchar|regar)\b"#
    private static let ownBreak = #"^(?:(?:tomar|el|la|una) )?(?:almorzar|almuerzo|cenar|cena|desayunar|desayuno|comer|comida|once|merienda|colacion|siesta)$"#
    private static let appointment = #"\b(?:clases?|curso|taller|partidos?|citas?|consultas?|control|turno|hora (?:al|en|de)|examen(?:es)?|pruebas?|certamen|solemne|ensayo general|entrega|entrevistas?|cine|funcion|estreno|misa|culto|reservas?|veterinari[ao]|matrimonio|boda|funeral|velorio|acto|ceremonia)\b"#
    private static let appointments: Set<ActivityArt> = [
        .meeting, .call, .video, .friends, .family, .date, .talk, .exam, .lesson, .graduation, .football, .basketball, .tennis, .volleyball,
        .rugby, .baseball, .golf, .hockey, .meal, .drinks, .birthday, .party, .pickup, .flight, .hotel, .bus, .train, .boat, .doctor, .dentist,
        .vaccine, .therapy, .haircut, .beauty, .sleep, .theatre, .concert, .faith, .farewell,
    ]

    /// Cada cinco minutos: «16:35», nunca «16:33».
    private static func rounded(_ date: Date, _ calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: date), minutes = Int((date.timeIntervalSince(start) / 60).rounded(.up))
        return start.addingTimeInterval(TimeInterval((minutes + 4) / 5 * 5 * 60))
    }

    private static func overlap(_ one: DateInterval, _ other: DateInterval) -> Bool { one.start < other.end && other.start < one.end }

    /// El primer rato de ese largo que no choca con nada.
    private static func room(for length: TimeInterval, from earliest: Date, until limit: Date, around walls: [DateInterval], _ calendar: Calendar) -> DateInterval? {
        var start = earliest
        for wall in walls.sorted(by: { $0.start < $1.start }) where wall.end > start {
            if wall.start.timeIntervalSince(start) >= length { break }
            start = rounded(wall.end, calendar)
        }
        return start.addingTimeInterval(length) <= limit ? DateInterval(start: start, duration: length) : nil
    }

    /// El primer día con un rato de ese largo, lo más cerca posible de la hora que tenía.
    private static func another(_ length: TimeInterval, near old: Date, in days: [FreeTime.Day], _ calendar: Calendar) -> DateInterval? {
        let hour = calendar.component(.hour, from: old), minute = calendar.component(.minute, from: old)
        for day in days where !day.isKeptFree {
            guard let ideal = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day.date) else { continue }
            let starts = day.gaps.filter { $0.end.timeIntervalSince($0.start) >= length }.map { min(max(ideal, $0.start), $0.end.addingTimeInterval(-length)) }
            if let start = starts.min(by: { abs($0.timeIntervalSince(ideal)) < abs($1.timeIntervalSince(ideal)) }) { return DateInterval(start: start, duration: length) }
        }
        return nil
    }
}

// MARK: - Lo que se lee

extension LateDay.Pace {
    /// «Retomo ahora», «Retomo en 30 min», «Todo 1 h más tarde».
    var label: String {
        switch self {
        case .resume(let minutes): return minutes <= 0 ? "Retomo ahora" : "Retomo en \(FreeTime.length(minutes))"
        case .push(let minutes): return "Todo \(FreeTime.length(minutes)) más tarde"
        }
    }

    /// En el menú, bajo su título.
    var option: String {
        switch self {
        case .resume(let minutes): return minutes <= 0 ? "Ahora" : "En \(FreeTime.length(minutes))"
        case .push(let minutes): return "\(FreeTime.length(minutes)) más tarde"
        }
    }
}

extension LateDay {
    var headline: String {
        guard hasSomethingToMove else { return today.isEmpty ? "Hoy no te queda nada más" : "No hay nada que correr" }
        if changes == 0 { return skipped.isEmpty ? "Vas bien: alcanzas todo" : "Hoy ya no alcanza" }
        return "Así puede quedar tu día"
    }

    func detail(calendar: Calendar = .current) -> String {
        guard hasSomethingToMove else {
            if !today.isEmpty { return "Lo que te queda tiene su hora: es con otras personas o en un lugar que te espera." }
            return earlier.isEmpty ? "Cuando algo se te atrase, dímelo y te muestro cómo puede quedar el resto del día." : "Si algo de más temprano te faltó, súmalo y le busco un rato."
        }
        guard changes > 0 else {
            if skipped.isEmpty { return "Nada se te cruza. Si vas a tardar más, cambia desde cuándo retomas." }
            return skipped.allSatisfy(\.comesAgain) ? "Pronto te toca otra vez: por hoy puedes dejarlo." : "No le encontré otro rato esta semana: queda como está."
        }
        let here = today.filter { if case .moves = $0.fate { return true } else { return false } }.count
        var parts: [String] = []
        if here > 0 { parts.append("muevo \(here) más tarde") }
        if !later.isEmpty {
            let isTomorrow = later.allSatisfy { calendar.isDate($0.slot.start, inSameDayAs: midnight) }
            parts.append("\(later.count) \(later.count == 1 ? "pasa" : "pasan") a \(isTomorrow ? "mañana" : "otro día")")
        }
        if !dropped.isEmpty { parts.append("\(dropped.count) \(dropped.count == 1 ? "queda" : "quedan") para la próxima vez") }
        if !finished.isEmpty { parts.append("\(finished.count) ya \(finished.count == 1 ? "está hecha" : "están hechas")") }
        let all = parts.count > 1 ? parts.dropLast().joined(separator: ", ") + " y " + parts[parts.count - 1] : parts.first ?? ""
        let keeps = today.contains { $0.isFixed && $0.fate == .stays } ? " Lo que tiene su hora sigue igual." : ""
        return all.prefix(1).uppercased() + all.dropFirst() + "." + keeps
    }

    /// Bajo el nombre de cada una.
    func caption(_ item: Item, calendar: Calendar = .current) -> String {
        // «1 h 30 min» no se parte entre dos líneas.
        let length = item.event.knownEnd == nil ? "" : " · " + FreeTime.length(item.minutes).replacingOccurrences(of: " ", with: "\u{00A0}")
        let at = FocusSession.at(item.event.startTime)
        switch item.fate {
        case .moves(let slot): return (slot.start < midnight ? "Antes a \(at)" : "Era hoy a \(at)") + length
        case .stays: return (item.isBehind ? "En curso" : item.isFixed ? "A su hora" : "Sigue igual") + length
        case .repeats(let day):
            return "\(calendar.isDate(day, inSameDayAs: midnight) ? "Mañana" : "El " + DateFormatters.weekdayDay.string(from: day).lowercased()) te toca otra vez"
        case .homeless: return "No encontré un rato esta semana"
        case .left: return "Era a \(at)"
        case .done: return "Hecha"
        }
    }

    /// Lo que se puede decidir sobre ella, además de lo que ya se propone. `nil` vuelve a lo de siempre.
    struct Option: Identifiable, Equatable {
        let title: String
        let symbol: String
        let choice: Choice?
        var id: String { title }
    }

    func options(_ item: Item) -> [Option] {
        guard item.canMove else { return [] }
        let isOver = item.event.lastsUntil <= now
        let keep = Option(title: isOver ? "No moverla" : "Dejarla a su hora", symbol: "clock", choice: .keep)
        let later = Option(title: "Pasarla a otro día", symbol: "calendar", choice: .later), done = Option(title: "Ya la hice", symbol: "checkmark", choice: .done)
        let here = Option(title: "Moverla hoy", symbol: "arrow.down", choice: .move)
        switch item.fate {
        case .stays: return (item.isFixed ? [here] : []) + [later] + (item.isBehind ? [done] : [])
        case .moves(let slot): return (slot.start < midnight ? [keep, later] : [keep]) + (item.isBehind ? [done] : [])
        case .repeats, .homeless: return [keep] + (item.isBehind ? [done] : [])
        case .left: return [Option(title: "Me faltó", symbol: "arrow.down", choice: .move), done]
        case .done: return [Option(title: "No la hice", symbol: "arrow.uturn.backward", choice: .move)]
        }
    }
}
