import Foundation

/// Algo que se repite, hasta un día o para siempre. Cada vez es una actividad de la agenda como
/// cualquier otra: se marca, se mueve o se borra sola. La regla va poniendo las que siguen.
/// Vive en este iPhone, igual que las alarmas: la nube guarda las actividades, no la regla.
struct RepeatRule: Codable, Equatable, Identifiable {
    enum Every: Codable, Equatable, Hashable {
        /// 1 es todos los días; 2, día por medio.
        case days(Int)
        /// Días de la semana (1 = domingo … 7 = sábado), cada tantas semanas.
        case weekdays([Int], weeks: Int)
        /// El mismo día del mes, cada tantos meses; en un mes corto, el último.
        case month(day: Int, every: Int)
        /// «El primer lunes de cada mes». El -1 es el último.
        case monthWeekday(Int, nth: Int)

        static let everyDay = Every.days(1)
        static let workdays = Every.weekdays([2, 3, 4, 5, 6], weeks: 1)

        /// Las dos a la vez: los martes, y ahora también los jueves. `nil` si no caben en una.
        func joined(with other: Every) -> Every? {
            if self == other { return self }
            switch (self, other) {
            case (.weekdays(let mine, 1), .weekdays(let more, 1)):
                let all = Set(mine + more)
                return all.count == 7 ? .everyDay : .weekdays(all.sorted(), weeks: 1)
            case (.days(1), .weekdays(_, 1)), (.weekdays(_, 1), .days(1)): return .everyDay
            default: return nil
            }
        }

        /// Lo que queda al sacarle unos días de la semana. `nil` si no queda ninguno o si no va por semana.
        func without(_ days: Set<Int>) -> Every? {
            switch self {
            case .days(1): return Set(1...7).subtracting(days).isEmpty ? nil : .weekdays(Set(1...7).subtracting(days).sorted(), weeks: 1)
            case .weekdays(let list, let weeks): return Set(list).subtracting(days).isEmpty ? nil : .weekdays(Set(list).subtracting(days).sorted(), weeks: weeks)
            default: return nil
            }
        }

        /// Solo esos días de la semana, cada tantas semanas como ahora.
        func only(_ days: Set<Int>) -> Every? {
            switch self {
            case .days(1): return days.isEmpty ? nil : .weekdays(days.sorted(), weeks: 1)
            case .weekdays(let list, let weeks): return Set(list).isDisjoint(with: days) ? nil : .weekdays(Set(list).intersection(days).sorted(), weeks: weeks)
            default: return nil
            }
        }

        /// ¿Es uno de sus días, sin mirar cada cuántas semanas o meses?
        func suits(_ day: Date, calendar: Calendar = .current) -> Bool {
            let weekday = calendar.component(.weekday, from: day), number = calendar.component(.day, from: day)
            let last = calendar.range(of: .day, in: .month, for: day)?.count ?? 31
            switch self {
            case .days: return true
            case .weekdays(let list, _): return list.contains(weekday)
            case .month(let wanted, _): return number == min(wanted, last)
            case .monthWeekday(let wanted, let nth): return weekday == wanted && (nth < 0 ? number + 7 > last : (number - 1) / 7 + 1 == nth)
            }
        }

        /// Desde qué día le toca: el que se dijo, o el primero que calza después.
        func first(from day: Date, calendar: Calendar = .current) -> Date? {
            let day = calendar.startOfDay(for: day)
            // Un mes corto puede no tener quinto lunes ni día 31: dos meses alcanzan siempre.
            return (0..<62).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: day) }.first { suits($0, calendar: calendar) }.map { calendar.startOfDay(for: $0) }
        }
    }

    let id: UUID
    var every: Every
    /// Cómo es cada vez: el nombre, la hora, los avisos. Su fecha es la de la primera.
    var model: FocusEvent
    /// El último día que le toca, si lo dijo. Sin él, sigue siempre.
    var until: Date?
    /// Hasta qué día ya están en la agenda. Una que se borró antes de ese día no vuelve.
    var filled: Date

    /// Lo que se deja puesto por adelantado, en días. Los avisos no dependen de esto: el iPhone los repite solo.
    var reach: Int {
        switch every {
        case .days(let step): return step == 1 ? 35 : 60
        case .weekdays(let days, let weeks): return weeks > 1 ? 26 * 7 : days.count > 2 ? 35 : 12 * 7
        // Siempre queda puesta la que sigue, también si es una vez al año.
        case .month(_, let months): return max(190, min(800, months * 67))
        case .monthWeekday: return 190
        }
    }

    // MARK: Las fechas

    func falls(on day: Date, calendar: Calendar = .current) -> Bool { !days(from: day, through: day, calendar: calendar).isEmpty }

    /// Los días que le tocan entre los dos, incluidos.
    func days(from start: Date, through end: Date, calendar: Calendar = .current) -> [Date] {
        let first = calendar.startOfDay(for: model.startTime), from = max(calendar.startOfDay(for: start), first)
        let to = min(calendar.startOfDay(for: end), until.map { calendar.startOfDay(for: $0) } ?? .distantFuture)
        guard from <= to else { return [] }
        func gap(_ from: Date, _ to: Date) -> Int { calendar.dateComponents([.day], from: from, to: to).day ?? 0 }
        // El día en que se adelanta el reloj puede empezar a la 1.
        func day(_ offset: Int) -> Date? { calendar.date(byAdding: .day, value: offset, to: from).map { calendar.startOfDay(for: $0) } }
        let passed = gap(first, from), count = min(gap(from, to), 800)
        switch every {
        case .days(let step):
            let step = max(1, step)
            return stride(from: (step - passed % step) % step, through: count, by: step).compactMap(day)
        case .weekdays(let list, let weeks):
            // La semana parte el lunes.
            let weekday = calendar.component(.weekday, from: from), sinceMonday = (calendar.component(.weekday, from: first) + 5) % 7
            return (0...count).filter { list.contains((weekday - 1 + $0) % 7 + 1) && (passed + $0 + sinceMonday) / 7 % max(1, weeks) == 0 }.compactMap(day)
        case .month(let number, let months):
            return eachMonth(from: from, to: to, first: first, step: months, calendar: calendar) { _, last in min(number, last) }
        case .monthWeekday(let weekday, let nth):
            return eachMonth(from: from, to: to, first: first, step: 1, calendar: calendar) { month, last in
                // El número del primero de esos días, y de ahí de a siete.
                let start = (weekday - calendar.component(.weekday, from: month) + 7) % 7 + 1
                return nth < 0 ? start + (last - start) / 7 * 7 : start + (nth - 1) * 7 <= last ? start + (nth - 1) * 7 : nil
            }
        }
    }

    /// Una vez por mes, cada tantos: `number` dice qué día, con el primero del mes y cuántos tiene.
    private func eachMonth(from: Date, to: Date, first: Date, step: Int, calendar: Calendar, number: (Date, Int) -> Int?) -> [Date] {
        func start(_ day: Date) -> Date { calendar.dateInterval(of: .month, for: day)?.start ?? day }
        let origin = start(first)
        var month = start(from), result: [Date] = []
        while month <= to, result.count < 60 {
            let passed = calendar.dateComponents([.month], from: origin, to: month).month ?? 0
            if passed % max(1, step) == 0, let wanted = number(month, calendar.range(of: .day, in: .month, for: month)?.count ?? 28),
               let day = calendar.date(byAdding: .day, value: wanted - 1, to: month).map({ calendar.startOfDay(for: $0) }), day >= from, day <= to { result.append(day) }
            guard let next = calendar.date(byAdding: .month, value: 1, to: month).map(start), next > month else { break }
            month = next
        }
        return result
    }

    /// La actividad de ese día, siempre con el mismo identificador.
    func occurrence(on day: Date, calendar: Calendar = .current) -> FocusEvent? {
        guard let start = Self.moment(model.startTime, on: day, calendar: calendar) else { return nil }
        return FocusEvent(
            id: SeriesDay.id(of: id, on: day, calendar: calendar), title: model.title, notes: model.notes, startTime: start,
            endTime: model.endTime.map { start.addingTimeInterval($0.timeIntervalSince(model.startTime)) },
            section: model.section, location: model.location, url: model.url, isReminder: model.isReminder,
            inferredDuration: model.inferredDuration, reminderOffsets: model.reminderOffsets,
            reminderNotes: model.reminderNotes, subtitle: model.subtitle, alarm: model.alarm, seriesID: id
        )
    }

    /// Esa hora, otro día. Si el reloj se adelanta justo ahí, la que sigue.
    static func moment(_ time: Date, on day: Date, calendar: Calendar = .current) -> Date? {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: calendar.startOfDay(for: day))
    }

    // MARK: Con el iPhone

    /// Cuándo repite el iPhone un aviso `lead` minutos antes, sin que nadie abra Focus.
    /// `nil` si no sabe repetirlo así («cada 15 días», el 31 de cada mes).
    func beats(lead: Int, calendar: Calendar = .current) -> [DateComponents]? {
        let alert = model.startTime.addingTimeInterval(-Double(lead) * 60)
        let before = calendar.dateComponents([.day], from: calendar.startOfDay(for: alert), to: calendar.startOfDay(for: model.startTime)).day ?? 0
        let time = calendar.dateComponents([.hour, .minute], from: alert)
        func at(weekday: Int? = nil, day: Int? = nil) -> DateComponents {
            DateComponents(day: day, hour: time.hour, minute: time.minute, second: 0, weekday: weekday)
        }
        switch every {
        case .days(let step): return step == 1 ? [at()] : nil
        case .weekdays(let list, let weeks):
            guard weeks == 1 else { return nil }
            return list.sorted().map { at(weekday: (($0 - 1 - before) % 7 + 7) % 7 + 1) }
        case .month(let day, let months): return months == 1 && day <= 28 && day > before ? [at(day: day - before)] : nil
        case .monthWeekday: return nil
        }
    }

    /// Si todo lo que viene está tal como dice la regla (nada borrado, movido ni hecho antes de tiempo), esas
    /// actividades: el iPhone puede avisar solo de ellas. Si no, `nil`, y sus avisos se ponen uno por uno.
    func steady(in events: [FocusEvent], now: Date, calendar: Calendar = .current) -> Set<UUID>? {
        guard until == nil else { return nil }
        let mine = Dictionary(events.filter { $0.seriesID == id && $0.startTime > now }.map { (calendar.startOfDay(for: $0.startTime), $0) }, uniquingKeysWith: { first, _ in first })
        let ahead = days(from: now, through: filled, calendar: calendar).compactMap { day in occurrence(on: day, calendar: calendar).map { (day, $0) } }.filter { $0.1.startTime > now }
        let placed = ahead.compactMap { day, wanted in mine[day].flatMap { $0.status == .scheduled && $0.reads(like: wanted) ? $0.id : nil } }
        return !ahead.isEmpty && placed.count == ahead.count ? Set(placed) : nil
    }

    /// La próxima vez que suena, o `nil` si repetirla desde ahora la haría sonar antes de que empiece.
    func next(_ beat: DateComponents, lead: Int, now: Date, calendar: Calendar = .current) -> Date? {
        guard let next = calendar.nextDate(after: now, matching: beat, matchingPolicy: .nextTime) else { return nil }
        return calendar.startOfDay(for: next.addingTimeInterval(Double(lead) * 60)) >= calendar.startOfDay(for: model.startTime) ? next : nil
    }

    // MARK: En palabras

    /// «todos los días», «de lunes a viernes», «los martes y jueves».
    var label: String { every.label }

    /// Lo mismo, con el último día si lo tiene: «todos los días, hasta el 10 de enero».
    var fullLabel: String { until.map { "\(label), hasta \(Self.dayName($0))" } ?? label }

    /// Hasta cuándo, dicho en un recibo.
    var end: String { until.map { "hasta \(Self.dayName($0))" } ?? "hasta que me digas que pare" }

    static func dayName(_ day: Date) -> String {
        "el " + day.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es")))
    }

    /// El último día que dijo, cuando no hay internet y nadie más puede leerlo: «hasta el viernes», «hasta el 10 de
    /// enero», «hasta fin de mes», «por 5 días». «Hasta las 6» es a qué hora termina.
    static func lastDay(in text: String, from first: Date, calendar: Calendar = .current) -> Date? {
        let said = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
        let words = ["un": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "diez": 10, "quince": 15, "treinta": 30]
        let weekdays = ["domingo", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado"]
        let months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
        let start = calendar.startOfDay(for: first)
        if let span = said.firstMatch(of: /\b(?:por|durante) (?:los |las )?(?:proxim[oa]s )?(\d{1,2}|[a-z]+) (dia|semana|mes)(?:e?s)?\b/), let count = Int(span.1) ?? words[String(span.1)], count > 0 {
            let end = span.2 == "dia" ? calendar.date(byAdding: .day, value: count, to: start) : span.2 == "semana" ? calendar.date(byAdding: .day, value: count * 7, to: start)
                : calendar.date(byAdding: .month, value: count, to: start)
            return end.flatMap { calendar.date(byAdding: .day, value: -1, to: $0) }.map { calendar.startOfDay(for: $0) }
        }
        func last(of unit: Calendar.Component, _ day: Date) -> Date? {
            calendar.dateInterval(of: unit, for: day).flatMap { calendar.date(byAdding: .day, value: -1, to: $0.end) }.map { calendar.startOfDay(for: $0) }
        }
        /// El primero que calza, contando el día en que empieza.
        func next(_ parts: DateComponents) -> Date? {
            (0..<366).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: start) }.first { calendar.date($0, matchesComponents: parts) }.map { calendar.startOfDay(for: $0) }
        }
        for limit in said.matches(of: /\bhasta (?:el dia |el |este |esta |(?:el )?(?:fin|fines|final|finales) del? )?(\d{1,2}|[a-z]+)(?: de ([a-z]+))?/) {
            let name = String(limit.1)
            if let number = Int(name) {
                // «Hasta el 15»: el próximo 15, o el del mes que nombró.
                let month = limit.2.flatMap { months.firstIndex(of: String($0)) }.map { $0 + 1 }
                guard (1...31).contains(number), limit.2 == nil || month != nil else { continue }
                return next(DateComponents(month: month, day: number))
            }
            if let weekday = weekdays.firstIndex(of: name) {
                return (1...7).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: start) }.first { calendar.component(.weekday, from: $0) == weekday + 1 }.map { calendar.startOfDay(for: $0) }
            }
            if name == "mes" || name == "ano" { return last(of: name == "mes" ? .month : .year, start) }
            if let month = months.firstIndex(of: name) { return next(DateComponents(month: month + 1)).flatMap { last(of: .month, $0) } }
        }
        return nil
    }

    /// Lo mismo a la misma hora: la clave para no repetir algo que ya se repite.
    var key: String { DailySeries.key(model) }
}

extension FocusEvent {
    /// Se lee y avisa igual, el mismo día y a la misma hora.
    func reads(like other: FocusEvent) -> Bool {
        title == other.title && startTime == other.startTime && isReminder == other.isReminder && section == other.section
            && reminderOffsets == other.reminderOffsets && reminderNotes == other.reminderNotes && location == other.location
            && (alarm == true) == (other.alarm == true)
    }
}

extension RepeatRule.Every {
    /// «los martes y jueves». La semana parte el lunes.
    static func names(_ days: [Int]) -> String {
        let said = days.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.compactMap { weekdayNames.indices.contains($0 - 1) ? weekdayNames[$0 - 1] : nil }
        return "los " + (said.count < 2 ? said.first ?? "" : said.dropLast().joined(separator: ", ") + " y " + (said.last ?? ""))
    }

    private static let weekdayNames = ["domingos", "lunes", "martes", "miércoles", "jueves", "viernes", "sábados"]

    /// «todos los días», «de lunes a viernes», «los martes y jueves».
    var label: String {
        switch self {
        case .days(let step):
            if step == 1 { return "todos los días" }
            return step == 2 ? "día por medio" : step == 7 ? "cada semana" : step % 7 == 0 ? "cada \(step / 7) semanas" : "cada \(step) días"
        case .weekdays(let list, let weeks):
            if Set(list) == [2, 3, 4, 5, 6], weeks == 1 { return "de lunes a viernes" }
            if Set(list).count == 7, weeks == 1 { return "todos los días" }
            return weeks == 1 ? (list.count == 1 ? "todos " : "") + Self.names(list) : "\(Self.names(list)), " + (weeks == 2 ? "semana por medio" : "cada \(weeks) semanas")
        case .month(let day, let months):
            if months == 12 { return "todos los años" }
            if months > 1 { return "cada \(months) meses" }
            return day == 31 ? "el último día de cada mes" : "el \(day) de cada mes"
        case .monthWeekday(let weekday, let nth):
            let which = nth < 0 ? "último" : ["primer", "segundo", "tercer", "cuarto"].indices.contains(nth - 1) ? ["primer", "segundo", "tercer", "cuarto"][nth - 1] : "\(nth)º"
            let name = Self.weekdayNames.indices.contains(weekday - 1) ? Self.weekdayNames[weekday - 1] : ""
            return "el \(which) \(["domingos", "sábados"].contains(name) ? String(name.dropLast()) : name) de cada mes"
        }
    }
}

/// Lo que se repetía antes de que Focus supiera seguir para siempre: fechas sueltas, sin una regla.
/// «Todos los días» eran 14 y «todos los martes», 12.
enum LooseSeries {
    /// Una regla para cada una que todavía sigue, o que se acabó hace muy poco, y las actividades que son suyas.
    static func rules(in events: [FocusEvent], except unwanted: Set<UUID>, now: Date, calendar: Calendar = .current) -> [(rule: RepeatRule, own: [UUID])] {
        let loose = events.filter { $0.seriesID == nil && $0.effectiveSource == .local && $0.status != .cancelled }
        let today = calendar.startOfDay(for: now)
        guard let recent = calendar.date(byAdding: .day, value: -3, to: today) else { return [] }
        var result: [(RepeatRule, [UUID])] = []
        func add(_ last: FocusEvent, _ every: RepeatRule.Every, _ group: [FocusEvent]) {
            var model = last
            model.status = .scheduled
            model.linkedTaskIds = []
            // Empieza en la próxima, no en la última: así el iPhone ya puede repetir su aviso desde hoy.
            let mine = group.filter { $0.startTime >= today }
            if let next = mine.map(\.startTime).min(), let start = RepeatRule.moment(last.startTime, on: next, calendar: calendar) {
                model.endTime = last.endTime.map { start.addingTimeInterval($0.timeIntervalSince(last.startTime)) }
                model.startTime = start
            }
            // El mismo identificador en todos los iPhone de la cuenta: así ponen la misma actividad y no dos.
            result.append((RepeatRule(id: last.id, every: every, model: model, until: nil, filled: calendar.startOfDay(for: last.startTime)),
                           mine.map(\.id)))
        }
        let current = DailySeries.all(in: loose, calendar: calendar).filter { $0.last.startTime >= recent && !unwanted.contains($0.last.id) }
        // Lo mismo a varias horas del día («cada 8 horas por 14 días») es un tratamiento: se ofrece seguir, no sigue solo.
        let times = Dictionary(grouping: current) { PersonalHabits.normalized($0.last.title) }
        let daily = current.filter { times[PersonalHabits.normalized($0.last.title)]?.count == 1 }
        let groups = Dictionary(grouping: loose) { DailySeries.key($0, calendar: calendar) }
        for series in daily {
            add(series.last, series.weekdaysOnly ? .workdays : .everyDay, groups[DailySeries.key(series.last, calendar: calendar)] ?? [])
        }
        let taken = Set(current.map { DailySeries.key($0.last, calendar: calendar) })
        for (key, group) in groups where !taken.contains(key) {
            // Seis semanas seguidas o más del mismo día: «todos los martes».
            let days = Dictionary(grouping: group.filter { $0.startTime >= recent }) { calendar.component(.weekday, from: $0.startTime) }.filter { _, dates in
                let sorted = dates.map { calendar.startOfDay(for: $0.startTime) }.sorted()
                return sorted.count >= 6 && zip(sorted, sorted.dropFirst()).allSatisfy { calendar.dateComponents([.day], from: $0, to: $1).day == 7 }
            }
            guard let last = days.values.joined().max(by: { $0.startTime < $1.startTime }), !unwanted.contains(last.id) else { continue }
            add(last, .weekdays(days.keys.sorted(), weeks: 1), days.values.flatMap { $0 })
        }
        return result.sorted { ($0.0.model.startTime, $0.0.id.uuidString) < ($1.0.model.startTime, $1.0.id.uuidString) }.map { (rule: $0.0, own: $0.1) }
    }
}
