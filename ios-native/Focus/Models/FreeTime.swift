import Foundation

/// Cuándo tiene tiempo la persona en los próximos días, y qué tarea cabe en cada rato.
/// Se calcula en el iPhone, sin IA: su agenda, a qué hora se levanta y se duerme, sus
/// horas siempre ocupadas y lo que quiere dejar libre.
enum FreeTime {
    struct Gap: Identifiable, Equatable {
        let start: Date
        let end: Date
        /// La tarea que cabe aquí, con su hora.
        var task: FocusTask?
        var slot: DateInterval?
        var id: Date { start }
        var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
    }

    struct Day: Identifiable, Equatable {
        let date: Date
        var gaps: [Gap]
        /// Pidió dejarlo libre: se muestra, y no se le propone nada.
        let isKeptFree: Bool
        /// Desde ahora hasta que termina el día no hay nada.
        let isWide: Bool
        var id: Date { date }
        var minutes: Int { gaps.reduce(0) { $0 + $1.minutes } }
    }

    static let dayCount = 7
    static let shortest = 30

    static func days(events: [FocusEvent], tasks: [FocusTask], about: AboutMe, now: Date, calendar: Calendar, count: Int = dayCount) -> [Day] {
        let today = calendar.startOfDay(for: now), hours = about.hours(from: 8 * 60, to: 22 * 60)
        guard let limit = calendar.date(byAdding: .day, value: count, to: today) else { return [] }
        let active = events.filter { $0.status != .done && $0.status != .cancelled }
        // Un recordatorio no ocupa un rato. Sin término conocido, se cuenta una hora.
        let busy = (active.filter { $0.isReminder != true } + about.busy(from: today, to: limit, calendar: calendar))
            .map { (from: $0.startTime, to: $0.lastsUntil) }.sorted { $0.from < $1.from }
        let earliest = calendar.date(byAdding: .minute, value: 5, to: now).map { roundedUp($0, calendar) } ?? now

        var days: [Day] = (0..<count).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let opening = calendar.date(bySettingHour: hours.open / 60, minute: hours.open % 60, second: 0, of: day),
                  let closing = calendar.date(bySettingHour: hours.close / 60, minute: hours.close % 60, second: 0, of: day) else { return nil }
            var gaps: [Gap] = [], from = max(opening, earliest)
            func add(until end: Date) {
                if end.timeIntervalSince(from) >= TimeInterval(shortest * 60) { gaps.append(Gap(start: from, end: end)) }
            }
            for item in busy where item.to > from && item.from < closing {
                add(until: min(item.from, closing))
                from = max(from, item.to)
            }
            add(until: closing)
            // Un recordatorio no parte el rato, ni lo que es muy tarde, pero ese día sí hay algo.
            let since = max(day, now), midnight = calendar.date(byAdding: .day, value: 1, to: day) ?? closing
            let hasSomething = active.contains { $0.startTime < midnight && ($0.startTime >= since || $0.lastsUntil > since) }
            let isWide = !hasSomething && gaps.count == 1 && gaps[0].start == max(opening, earliest) && gaps[0].end == closing
            return Day(date: day, gaps: gaps, isKeptFree: about.keepsFree(day, calendar: calendar), isWide: isWide)
        }
        // Lo que se agendó y ya pasó sin completarse vuelve a buscar su rato.
        place(tasks, scheduledIn: active.filter { $0.lastsUntil > now }, best: about.bestPart?.hours, in: &days, now: now, calendar: calendar)
        return days
    }

    /// Una tarea por rato y dos por día: lo que vence primero, primero, y nunca después de su plazo.
    private static func place(_ tasks: [FocusTask], scheduledIn events: [FocusEvent], best: ClosedRange<Int>?, in days: inout [Day],
                              now: Date, calendar: Calendar) {
        let ids = Set(events.map(\.id)), scheduled = Set(events.flatMap(\.linkedTaskIds))
        let waiting = tasks.filter {
            !$0.done && $0.parentTaskId == nil && !scheduled.contains($0.id) && $0.linkedEventId.map(ids.contains) != true && $0.lastDay(calendar: calendar) == nil
        }.sorted {
            let (one, other) = ($0.dueDate ?? .distantFuture, $1.dueDate ?? .distantFuture)
            if one != other { return one < other }
            if $0.priority != $1.priority { return rank($0.priority) < rank($1.priority) }
            return $0.createdOrder < $1.createdOrder
        }
        for task in waiting {
            // Con el plazo vencido, cualquier rato sirve.
            let due = task.dueDate.flatMap { deadline($0, task.dueTime, calendar) }.flatMap { $0 > now ? $0 : nil } ?? .distantFuture
            // Lo que toma de verdad: llamar al banco no ocupa una hora.
            let length = TimeInterval(task.usualMinutes * 60), least = min(length, TimeInterval(shortest * 60))
            var options: [(day: Int, gap: Int, slot: DateInterval)] = []
            for (index, day) in days.enumerated() where !day.isKeptFree && day.gaps.filter({ $0.task != nil }).count < 2 {
                for (position, gap) in day.gaps.enumerated() where gap.task == nil {
                    let end = min(gap.end, due)
                    guard end.timeIntervalSince(gap.start) >= least else { continue }
                    options.append((index, position, DateInterval(start: gap.start, end: min(end, gap.start.addingTimeInterval(length)))))
                }
            }
            guard let first = options.first else { continue }
            var chosen = first
            // Lo más importante va en su mejor hora, si ese mismo día o el siguiente se puede.
            if task.priority == .alta, let best {
                for option in options where option.day <= first.day + 1 {
                    let day = days[option.day], gap = day.gaps[option.gap]
                    guard let from = calendar.date(byAdding: .minute, value: best.lowerBound, to: day.date),
                          let to = calendar.date(byAdding: .minute, value: best.upperBound, to: day.date) else { continue }
                    let start = max(gap.start, from), end = min(gap.end, to, due, start.addingTimeInterval(length))
                    if end.timeIntervalSince(start) >= least {
                        chosen = (option.day, option.gap, DateInterval(start: start, end: end))
                        break
                    }
                }
            }
            days[chosen.day].gaps[chosen.gap].task = task
            days[chosen.day].gaps[chosen.gap].slot = chosen.slot
        }
    }

    private static func deadline(_ day: Date, _ time: Date?, _ calendar: Calendar) -> Date? {
        if let time {
            let parts = calendar.dateComponents([.hour, .minute], from: time)
            return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: day)
        }
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day))
    }

    private static func rank(_ priority: TaskPriority) -> Int {
        switch priority { case .alta: return 0; case .media: return 1; case .baja: return 2 }
    }

    static func roundedUp(_ date: Date, _ calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: date), minutes = Int((date.timeIntervalSince(start) / 60).rounded(.up))
        return start.addingTimeInterval(TimeInterval((minutes + 14) / 15 * 15 * 60))
    }

    /// «45 min», «1 h», «2 h 30 min».
    static func length(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}

private extension FocusTask {
    var createdOrder: String { id.uuidString }
}

/// Un día en que casi nadie atiende ni parte temprano: el fin de semana y los feriados.
enum DayOff {
    /// Año Nuevo y Navidad. Esos días Focus no propone sumar nada, salvo que se lo pidan.
    static func isFeast(_ date: Date, _ calendar: Calendar) -> Bool {
        let parts = calendar.dateComponents([.month, .day], from: date)
        return parts.month == 1 && parts.day == 1 || parts.month == 12 && parts.day == 25
    }

    /// Los demás se leen de su calendario del iPhone, si lo conectó: ahí vienen como algo de todo el día. Una víspera no es feriado.
    static func isHoliday(_ date: Date, wholeDays: [FocusEvent], _ calendar: Calendar) -> Bool {
        let start = calendar.startOfDay(for: date), next = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        return isFeast(date, calendar) || wholeDays.contains { event in
            guard event.startTime < next, event.startTime >= start || (event.endTime ?? event.startTime) > start else { return false }
            let name = AboutMe.fold(event.title)
            return name.range(of: names, options: .regularExpression) != nil && !name.contains("vispera")
        }
    }

    private static let names = #"\b(?:feriado|festivo|ano nuevo|navidad|(?:jueves|viernes|sabado) santo|lunes de pascua|dia (?:internacional )?(?:del trabajo|del trabajador|de los trabajadores)|"#
        + #"fiestas? (?:patrias?|nacional)|independencia|glorias (?:navales|del ejercito)|pueblos (?:indigenas|originarios)|san pedro y san pablo|virgen del carmen|asuncion de|"#
        + #"encuentro de dos mundos|iglesias evangelicas|todos los santos|inmaculada|dia de (?:los )?reyes|epifania|carnaval|dia de la (?:constitucion|raza|hispanidad))\b"#

    /// Desde cuándo tiene sentido partir algo. El 1 de enero, después de almuerzo.
    static func opening(_ date: Date, _ calendar: Calendar) -> Int { calendar.component(.month, from: date) == 1 && isFeast(date, calendar) ? 14 * 60 : 10 * 60 }
}

extension AboutMe {
    /// Días en el orden de `Calendar`: 1 es domingo. Minutos desde la medianoche.
    typealias Block = (days: Set<Int>, from: Int, to: Int)

    /// Sus horas siempre ocupadas: «clases lunes y miércoles de 10 a 13».
    var busyBlocks: [Block] {
        known.values.flatMap { $0 }.filter { AboutTopic.horario.isCovered(by: $0) && !Self.isWish(Self.fold($0.value)) }
            .flatMap { Self.busyBlocks(Self.fold($0.value)) }
    }

    /// Lo que quiere dejar libre y no es un día entero: las noches, el almuerzo.
    private var keptBlocks: [Block] { (known[.libre] ?? []).flatMap { Self.keptBlocks(Self.fold($0.value)) } }

    var keepsSomethingFree: Bool {
        !keptBlocks.isEmpty || (0..<7).contains { keepsFree(Date(timeIntervalSinceReferenceDate: Double($0) * 86_400), calendar: .current) }
    }

    /// Esos dos tiempos como bloques de su agenda: ahí Focus no propone nada.
    func busy(from first: Date, to limit: Date, calendar: Calendar) -> [FocusEvent] {
        let blocks = busyBlocks + keptBlocks
        guard !blocks.isEmpty else { return [] }
        var found: [FocusEvent] = [], day = calendar.startOfDay(for: first)
        while day < limit {
            let weekday = calendar.component(.weekday, from: day)
            for block in blocks where block.days.contains(weekday) {
                if let start = calendar.date(bySettingHour: block.from / 60, minute: block.from % 60, second: 0, of: day),
                   let end = calendar.date(bySettingHour: block.to / 60, minute: block.to % 60, second: 0, of: day) {
                    found.append(FocusEvent(title: "Horas ocupadas", startTime: start, endTime: end))
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return found
    }

    private static func matches(_ pattern: String, _ text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }

    private static func days(_ text: String) -> Set<Int> {
        let names = ["domingo", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado"], name = "(" + names.joined(separator: "|") + ")"
        if let range = matches(#"\b"# + name + " a " + name + #"\b"#, text).first,
           var day = names.firstIndex(of: range[1]), let last = names.firstIndex(of: range[2]) {
            var found: Set<Int> = [day + 1]
            while day != last { day = (day + 1) % 7; found.insert(day + 1) }
            return found
        }
        if !matches(#"\b(?:todos los dias|cada dia)\b"#, text).isEmpty { return Set(1...7) }
        var found = Set(names.indices.filter { !matches(#"\b"# + names[$0] + #"s?\b"#, text).isEmpty }.map { $0 + 1 })
        if !matches(#"\bfin(?:es)? de semana\b"#, text).isEmpty { found.formUnion([1, 7]) }
        if !matches(#"\b(?:dias de semana|entre semana|dias (?:habiles|laborales))\b"#, text).isEmpty { found.formUnion(2...6) }
        return found
    }

    /// Un momento de la semana: «los jueves en la noche» es uno; «los domingos y las noches», dos.
    private struct Moment {
        var text: String
        var days: Set<Int>
        /// Es una parte del día y no el día entero.
        var isPart: Bool
    }

    private static let part = #"\b(?:mananas?|tardes?|noches?|almuerzo|desde|hasta|antes|despues|a partir)\b"#

    private static func moments(_ text: String) -> [Moment] {
        func moment(_ text: String) -> Moment {
            Moment(text: text, days: days(text), isPart: !matches(part, text).isEmpty || !matches(clock, text).isEmpty)
        }
        let cut = "\u{1}"
        var found: [Moment] = []
        for piece in clean(text).replacingOccurrences(of: #"\s*(?:[,;.\n]|\by\b)\s*"#, with: cut, options: .regularExpression)
            .components(separatedBy: cut) where !piece.isEmpty {
            let next = moment(piece)
            guard let last = found.last else { found.append(next); continue }
            if !last.isPart, !next.days.isEmpty || !next.isPart {
                // «Sábados y domingos en la mañana»: los dos en la mañana.
                found[found.count - 1] = moment(last.text + " y " + piece)
            } else if next.days.isEmpty, piece.range(of: #"^(?:en|por|de|desde|al?) "#, options: .regularExpression) != nil {
                // «Los lunes en la mañana y en la noche», «de 9 a 13 y de 15 a 18».
                found.append(Moment(text: piece, days: last.days, isPart: true))
            } else { found.append(next) }
        }
        // «De 9 a 13 y de 15 a 18, de lunes a viernes»: los días vienen al final.
        for index in found.indices.dropLast().reversed() where found[index].days.isEmpty && !matches(clock, found[index].text).isEmpty {
            found[index].days = found[index + 1].days
        }
        return found
    }

    /// «8 a.m. – 5 p.m.», «entre las 9 y las 18» y «9 y media» se leen como «8am a 5pm», «de 9 a 18» y «9:30».
    private static func clean(_ text: String) -> String {
        let rules = [(#"\b([ap])\. ?m\b\.?"#, "$1m"), (#"(\d) (am|pm)\b"#, "$1$2"), (#"(\d) ?hrs?\b\.?"#, "$1"),
                     (#"\b(\d{1,2}) y media\b"#, "$1:30"), (#"\b(\d{1,2}) y cuarto\b"#, "$1:15"),
                     (#"\bentre (?:las? )?(\d[\d:apm]*) y (?:las? )?(\d)"#, "de $1 a $2"),
                     (#"(\d(?:[ap]m)?) ?[-–—] ?(\d)"#, "$1 a $2"), (#"(\d) (?:al?|hasta) (?:el )?mediodia\b"#, "$1 a 12:00")]
        return rules.reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1, options: .regularExpression) }
    }

    private static let clock = #"(?:\b(?:de|desde) )?(?:\blas? )?\b(\d{1,2})(?::(\d{2}))?(am|pm)?(?: de la (manana|tarde|noche|madrugada))? (?:a|hasta) (?:las? )?(\d{1,2})(?::(\d{2}))?(am|pm)?\b(?: de la (manana|tarde|noche|madrugada))?(?! (?:veces|horas|clases|dias|semanas|meses|minutos|min)\b)"#

    private static func hour(_ text: String, _ mark: String) -> Int? {
        guard let hour = Int(text), hour <= 24 else { return nil }
        switch mark {
        case "am", "madrugada": return hour == 12 ? 0 : hour
        case "pm", "tarde", "noche": return hour < 12 ? hour + 12 : hour == 12 && mark == "noche" ? 24 : hour
        default: return hour
        }
    }

    /// «Lunes de 10 a 13 y viernes de 15 a 17»: cada horario es de los días que lo anteceden.
    /// Sin días claros no se supone nada, salvo que `usual` diga cuáles.
    private static func ranges(_ text: String, usual: Set<Int>) -> [Block] {
        var blocks: [Block] = [], current = Set<Int>(), rest = text[...]
        for part in matches(clock, text) {
            guard let place = rest.range(of: part[0]) else { continue }
            let named = days(String(rest[..<place.lowerBound]))
            rest = rest[place.upperBound...]
            if !named.isEmpty { current = named }
            else if current.isEmpty { current = days(String(rest)) }
            if current.isEmpty { current = usual }
            let opens = part[3] + part[4], closes = part[7] + part[8]
            guard !current.isEmpty, var from = hour(part[1], opens), var to = hour(part[5], closes), from < 24 else { continue }
            if opens.isEmpty, ["pm", "tarde", "noche"].contains(closes) {
                // «De 8 a 10 de la noche» son las 20; «de 8 a 5 de la tarde», las 8.
                if from < 12, from + 12 < to { from += 12 }
            } else if opens.isEmpty, closes.isEmpty, from < 7, to <= 12, to > from, part[1].count == 1 {
                // «De 2 a 6»: así se dice la tarde. «06:00» ya viene en 24 horas.
                from += 12; to += 12
            }
            if to <= from, closes.isEmpty, to + 12 > from, to < 12 { to += 12 }
            let start = from * 60 + (Int(part[2]) ?? 0), end = to * 60 + (Int(part[6]) ?? 0)
            if end > start { blocks.append((current, start, min(end, 24 * 60 - 1))) }
            else {
                // Un turno de noche termina al otro día.
                blocks.append((current, start, 24 * 60 - 1))
                if end > 0 { blocks.append((Set(current.map { $0 % 7 + 1 }), 0, end)) }
            }
        }
        return blocks
    }

    static func busyBlocks(_ text: String) -> [Block] {
        var before = Set<Int>()
        return moments(text).flatMap { moment -> [Block] in
            let when = moment.days.isEmpty ? before : moment.days
            before = when
            let exact = ranges(moment.text, usual: when)
            guard exact.isEmpty, !when.isEmpty else { return exact }
            if moment.text.contains("todo el dia") { return [(when, 9 * 60, 18 * 60)] }
            return partOfDay(moment.text, when)
        }
    }

    static func keptBlocks(_ text: String) -> [Block] {
        guard !text.contains("no necesitas") else { return [] }
        return moments(text).filter(\.isPart).flatMap { moment -> [Block] in
            let when = moment.days.isEmpty ? Set(1...7) : moment.days, exact = ranges(moment.text, usual: when)
            return exact.isEmpty ? partOfDay(moment.text, when) : exact
        }
    }

    private static func partOfDay(_ text: String, _ when: Set<Int>) -> [Block] {
        let late = 24 * 60 - 1, limit = #" (?:las? )?(\d{1,2})(?::(\d{2}))?(am|pm)?\b(?: de la (manana|tarde|noche))?"#
        if let part = matches(#"\b(?:desde|despues de|a partir de)"# + limit, text).first, var from = hour(part[1], part[3] + part[4]), from < 24 {
            if from < 12, part[3].isEmpty, part[4].isEmpty, !text.contains("manana") { from += 12 }
            return [(when, from * 60 + (Int(part[2]) ?? 0), late)]
        }
        if let part = matches(#"\b(?:hasta|antes de)"# + limit, text).first, var to = hour(part[1], part[3] + part[4]), to < 24 {
            if to < 7, part[3].isEmpty, part[4].isEmpty { to += 12 }
            return [(when, 0, to * 60 + (Int(part[2]) ?? 0))]
        }
        if text.contains("almuerzo") { return [(when, 13 * 60, 14 * 60 + 30)] }
        if !matches(#"\bmananas?\b"#, text).isEmpty { return [(when, 8 * 60, 13 * 60)] }
        if !matches(#"\btardes?\b"#, text).isEmpty { return [(when, 14 * 60, 19 * 60)] }
        if !matches(#"\bnoches?\b"#, text).isEmpty { return [(when, 20 * 60, late)] }
        return []
    }

    /// Los días que quiere libres enteros. «Los jueves en la noche» no es el jueves completo.
    static func keptDays(_ text: String) -> Set<Int> {
        guard !text.contains("no necesitas") else { return [] }
        return moments(text).filter { !$0.isPart }.reduce(into: []) { $0.formUnion($1.days) }
    }

    /// Cuándo rinde mejor: lo último que dijo.
    var bestPart: (name: String, hours: ClosedRange<Int>)? {
        for memory in (known[.energia] ?? []).sorted(by: { $0.updatedAt > $1.updatedAt }) {
            let text = Self.fold(memory.value)
            if !Self.matches(#"\b(?:manana|mananas|temprano)\b"#, text).isEmpty { return ("en la mañana", 7 * 60...12 * 60) }
            if text.contains("mediodia") { return ("al mediodía", 11 * 60...15 * 60) }
            if !Self.matches(#"\btardes?\b"#, text).isEmpty { return ("en la tarde", 14 * 60...20 * 60) }
            if !Self.matches(#"\bnoches?\b"#, text).isEmpty { return ("en la noche", 19 * 60...24 * 60) }
        }
        return nil
    }
}
