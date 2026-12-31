import Foundation

/// El calendario que se comparte con un enlace (iCalendar, RFC 5545): Canvas, Moodle, Google, Outlook, un horario de turnos.
/// Aquí solo se lee su texto. Quién lo baja y dónde queda está en `LinkedCalendars`.
enum ICalendar {
    struct Entry: Equatable {
        /// La misma cosa conserva su clave aunque cambie de hora. Cada vez de algo que se repite tiene la suya.
        var key: String
        var title: String
        var start: Date
        /// `nil`: es un momento y no un rato, como la hora de una entrega.
        var end: Date?
        var isAllDay = false
        var place: String?
        var notes: String?
        var url: String?
        /// La primera: en Moodle es el curso.
        var category: String?
        /// El día en que estaba anotada, si vino como un día entero y es una hora.
        var day: Date?
    }

    struct Page: Equatable {
        var name: String?
        var entries: [Entry] = []
    }

    /// Todo lo que cae entre `from` y `to`. `nil`: no es un calendario, sino una página web o un archivo cortado.
    static func read(_ data: Data, from: Date, to: Date, zone: TimeZone = .current) -> Page? {
        var page = Page(), drafts: [Draft] = [], draft: Draft?, inside: [String] = [], isCalendar = false, isWhole = false
        var zones = Zones(own: zone), zoneName: String?
        for raw in lines(data) {
            guard let line = Line(raw) else { continue }
            switch (line.name, inside.last) {
            case ("BEGIN", _):
                let kind = line.value.uppercased()
                inside.append(kind)
                if kind == "VCALENDAR" { isCalendar = true }
                if kind == "VEVENT" { draft = Draft() }
                if kind == "VTIMEZONE" { zoneName = nil }
            case ("END", _):
                let kind = line.value.uppercased()
                if kind == "VEVENT", let done = draft { drafts.append(done); draft = nil }
                if kind == "VCALENDAR" { isWhole = true }
                if let last = inside.lastIndex(of: kind) { inside.removeSubrange(last...) }
            case ("X-WR-CALNAME", "VCALENDAR"), ("NAME", "VCALENDAR"): page.name = page.name ?? clean(line.value)
            case ("X-WR-TIMEZONE", "VCALENDAR"): zones.useForLoose(line.value)
            case ("TZID", "VTIMEZONE"): zoneName = line.value
            // Solo por si el nombre de la zona no dice nada: con esto al menos queda a la hora de invierno.
            case ("TZOFFSETTO", "STANDARD"): if let zoneName { zones.learn(zoneName, offset: line.value) }
            case (_, "VEVENT"): draft?.lines[line.name, default: []].append(line)
            default: break
            }
        }
        guard isCalendar, isWhole || !drafts.isEmpty else { return nil }

        // Una sola vez de algo que se repite puede venir aparte, con su hora nueva: esa reemplaza a la de la serie.
        var changed: [String: Set<Date>] = [:]
        for draft in drafts {
            guard let uid = draft.uid, let was = draft.first("RECURRENCE-ID").flatMap({ zones.moment($0) }) else { continue }
            changed[uid, default: []].insert(was.date)
        }
        var seen = Set<String>()
        for draft in drafts {
            for entry in draft.entries(from: from, to: to, zones: &zones, changed: changed) where seen.insert(entry.key).inserted { page.entries.append(entry) }
        }
        page.entries.sort { ($0.start, $0.title, $0.key) < ($1.start, $1.title, $1.key) }
        return page
    }

    // MARK: Líneas

    /// Una línea larga viene partida, y la que sigue empieza con un espacio. Se une antes de leer las letras: el corte puede caer dentro de una tilde.
    static func lines(_ data: Data) -> [String] {
        var result: [String] = [], current: [UInt8] = []
        func close() {
            if !current.isEmpty { result.append(String(bytes: current, encoding: .utf8) ?? String(bytes: current, encoding: .isoLatin1) ?? "") }
            current.removeAll(keepingCapacity: true)
        }
        var isStart = true
        for byte in data {
            switch byte {
            case 0x0A: isStart = true
            case 0x0D: continue
            case 0x20 where isStart, 0x09 where isStart: isStart = false
            default:
                if isStart { close(); isStart = false }
                current.append(byte)
            }
        }
        close()
        return result
    }

    /// «DTSTART;TZID=America/Santiago:20270112T100000».
    struct Line {
        let name: String
        var settings: [String: String] = [:]
        let value: String

        init?(_ text: String) {
            var parts: [String] = [], part = "", isQuoted = false, rest: Substring?
            for index in text.indices {
                let letter = text[index]
                if letter == "\"" { isQuoted.toggle() } else if letter == ":", !isQuoted {
                    rest = text[text.index(after: index)...]
                    break
                } else if letter == ";", !isQuoted { parts.append(part); part = "" } else { part.append(letter) }
            }
            guard let rest else { return nil }
            parts.append(part)
            name = parts[0].trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF} ")).uppercased()
            value = String(rest).trimmingCharacters(in: .whitespaces)
            for part in parts.dropFirst() {
                guard let equal = part.firstIndex(of: "=") else { continue }
                settings[part[..<equal].uppercased()] = String(part[part.index(after: equal)...])
            }
        }
    }

    /// El texto como lo escribió la persona: «\n» es un salto y «\,» una coma.
    static func plain(_ value: String) -> String {
        var result = "", isEscaped = false
        for letter in value {
            if isEscaped {
                result.append(letter == "n" || letter == "N" ? "\n" : letter)
                isEscaped = false
            } else if letter == "\\" { isEscaped = true } else { result.append(letter) }
        }
        return result
    }

    /// En una sola línea.
    static func clean(_ value: String) -> String? {
        var text = plain(value)
        for (code, sign) in [("&nbsp;", " "), ("&quot;", "\""), ("&#39;", "'"), ("&#039;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")] {
            text = text.replacingOccurrences(of: code, with: sign)
        }
        text = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
        return text.isEmpty ? nil : text
    }

    // MARK: Horas

    /// Un día, o una hora exacta. `loose`: sin zona, es la hora del reloj de donde esté la persona.
    struct Moment: Equatable { var date: Date; var isDay = false; var zone: TimeZone }

    struct Zones {
        let own: TimeZone
        private var loose: TimeZone
        private var known: [String: TimeZone] = [:]
        private var offsets: [String: Int] = [:]
        private var calendars: [TimeZone: Calendar] = [:]

        init(own: TimeZone) { self.own = own; loose = own }

        /// La zona del calendario entero, para las horas que no traen la suya.
        mutating func useForLoose(_ name: String) { loose = named(name) ?? own }

        mutating func learn(_ name: String, offset: String) {
            let digits = offset.filter(\.isNumber)
            guard digits.count >= 4, let hours = Int(digits.prefix(2)), let minutes = Int(digits.dropFirst(2).prefix(2)) else { return }
            offsets[name] = (hours * 60 + minutes) * 60 * (offset.hasPrefix("-") ? -1 : 1)
        }

        /// «America/Santiago», «/mozilla.org/20050126_1/America/Santiago» o, en Outlook, «Pacific SA Standard Time».
        mutating func named(_ name: String) -> TimeZone? {
            if let zone = known[name] { return zone }
            let short = name.trimmingCharacters(in: CharacterSet(charactersIn: "\" ")), parts = short.split(separator: "/")
            let found = (short.contains("/") || short == "UTC" || short == "GMT" ? TimeZone(identifier: short) : nil)
                ?? (parts.count > 2 ? TimeZone(identifier: parts.suffix(2).joined(separator: "/")) ?? TimeZone(identifier: parts.suffix(3).joined(separator: "/")) : nil)
                ?? ICalendar.windows[short].flatMap(TimeZone.init(identifier:))
                ?? offsets[name].flatMap(TimeZone.init(secondsFromGMT:))
                ?? TimeZone(identifier: short)
            known[name] = found
            return found
        }

        mutating func calendar(_ zone: TimeZone) -> Calendar {
            if let calendar = calendars[zone] { return calendar }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            calendars[zone] = calendar
            return calendar
        }

        mutating func moment(_ line: Line) -> Moment? { moments(line).first }

        /// Una línea puede traer varias, separadas por comas (EXDATE).
        mutating func moments(_ line: Line) -> [Moment] {
            line.value.split(separator: ",").compactMap { moment(String($0), zone: line.settings["TZID"]) }
        }

        /// «20270112», «20270112T100000» o «20270112T130000Z».
        mutating func moment(_ text: String, zone name: String? = nil) -> Moment? {
            // Un período («…/PT1H») vale por su comienzo.
            let text = text.split(separator: "/").first.map(String.init) ?? text
            let isExact = text.uppercased().hasSuffix("Z"), pieces = text.uppercased().replacingOccurrences(of: "Z", with: "").split(separator: "T")
            guard let day = pieces.first, day.count == 8, let number = Int(day) else { return nil }
            var parts = DateComponents(year: number / 10_000, month: number / 100 % 100, day: number % 100)
            guard (1...12).contains(parts.month ?? 0), (1...31).contains(parts.day ?? 0) else { return nil }
            guard pieces.count > 1 else { return calendar(own).date(from: parts).map { Moment(date: $0, isDay: true, zone: own) } }
            guard pieces[1].count >= 4, let clock = Int(pieces[1].padding(toLength: 6, withPad: "0", startingAt: 0)) else { return nil }
            (parts.hour, parts.minute, parts.second) = (clock / 10_000, clock / 100 % 100, clock % 100)
            let zone = isExact ? TimeZone(identifier: "UTC") ?? own : name.flatMap { named($0) } ?? loose
            return calendar(zone).date(from: parts).map { Moment(date: $0, zone: zone) }
        }
    }

    /// «PT1H30M», «P1D», «-PT15M».
    static func seconds(_ duration: String) -> TimeInterval? {
        var total = 0.0, number = "", isTime = false, found = false
        for letter in duration.uppercased() {
            switch letter {
            case "0"..."9": number.append(letter)
            case "T": isTime = true
            case "W", "D", "H", "M", "S":
                guard let amount = Double(number) else { return nil }
                let size: Double = letter == "W" ? 604_800 : letter == "D" ? 86_400 : letter == "H" ? 3_600 : letter == "S" ? 1 : isTime ? 60 : 0
                total += amount * size
                (number, found) = ("", true)
            default: continue
            }
        }
        return found && !duration.hasPrefix("-") ? total : nil
    }

    /// Outlook nombra las zonas a su manera.
    static let windows: [String: String] = [
        "Pacific SA Standard Time": "America/Santiago", "Magallanes Standard Time": "America/Punta_Arenas", "Easter Island Standard Time": "Pacific/Easter",
        "SA Pacific Standard Time": "America/Bogota", "SA Western Standard Time": "America/La_Paz", "SA Eastern Standard Time": "America/Cayenne",
        "Argentina Standard Time": "America/Argentina/Buenos_Aires", "Montevideo Standard Time": "America/Montevideo", "Paraguay Standard Time": "America/Asuncion",
        "E. South America Standard Time": "America/Sao_Paulo", "Venezuela Standard Time": "America/Caracas", "Central America Standard Time": "America/Guatemala",
        "Central Standard Time (Mexico)": "America/Mexico_City", "Mountain Standard Time (Mexico)": "America/Mazatlan", "Pacific Standard Time (Mexico)": "America/Tijuana",
        "Eastern Standard Time (Mexico)": "America/Cancun", "Cuba Standard Time": "America/Havana", "Haiti Standard Time": "America/Port-au-Prince",
        "Eastern Standard Time": "America/New_York", "Central Standard Time": "America/Chicago", "Mountain Standard Time": "America/Denver",
        "US Mountain Standard Time": "America/Phoenix", "Pacific Standard Time": "America/Los_Angeles", "Atlantic Standard Time": "America/Halifax",
        "Alaskan Standard Time": "America/Anchorage", "Hawaiian Standard Time": "Pacific/Honolulu",
        "Romance Standard Time": "Europe/Madrid", "W. Europe Standard Time": "Europe/Berlin", "Central European Standard Time": "Europe/Warsaw",
        "Central Europe Standard Time": "Europe/Budapest", "GMT Standard Time": "Europe/London", "Greenwich Standard Time": "Atlantic/Reykjavik",
        "E. Europe Standard Time": "Europe/Chisinau", "FLE Standard Time": "Europe/Kiev", "GTB Standard Time": "Europe/Bucharest", "Russian Standard Time": "Europe/Moscow",
        "Turkey Standard Time": "Europe/Istanbul", "Israel Standard Time": "Asia/Jerusalem", "India Standard Time": "Asia/Kolkata", "China Standard Time": "Asia/Shanghai",
        "Tokyo Standard Time": "Asia/Tokyo", "AUS Eastern Standard Time": "Australia/Sydney", "New Zealand Standard Time": "Pacific/Auckland",
    ]

    // MARK: Un evento

    struct Draft {
        var lines: [String: [Line]] = [:]
        func first(_ name: String) -> Line? { lines[name]?.first }
        var uid: String? { first("UID")?.value }

        func entries(from: Date, to: Date, zones: inout Zones, changed: [String: Set<Date>]) -> [Entry] {
            guard first("STATUS")?.value.uppercased() != "CANCELLED", let start = first("DTSTART").flatMap({ zones.moment($0) }),
                  let title = first("SUMMARY").flatMap({ ICalendar.clean($0.value) }) else { return [] }
            var isAllDay = start.isDay, length: TimeInterval?, days = 1
            let calendar = zones.calendar(start.zone)
            if let end = first("DTEND").flatMap({ zones.moment($0) }) {
                if isAllDay { days = max(calendar.dateComponents([.day], from: start.date, to: end.date).day ?? 1, 1) } else { length = end.date.timeIntervalSince(start.date) }
            } else if let span = first("DURATION").flatMap({ ICalendar.seconds($0.value) }) {
                if isAllDay { days = max(Int((span / 86_400).rounded()), 1) } else { length = span }
            }
            var first = start.date, day: Date?
            let uid = uid ?? "\(title)|\(Int(start.date.timeIntervalSince1970))"
            // En Canvas, lo que se entrega a las 23:59 viene como si durara todo el día.
            if isAllDay, uid.lowercased().hasPrefix("event-") && uid.lowercased().contains("assignment") {
                isAllDay = false
                day = first
                first = calendar.date(bySettingHour: 23, minute: 59, second: 0, of: first) ?? first
            }
            let place = self.first("LOCATION").flatMap { ICalendar.clean($0.value) }, notes = self.first("DESCRIPTION").map { ICalendar.plain($0.value) }.flatMap { $0.isEmpty ? nil : $0 }
            let category = self.first("CATEGORIES").flatMap { ICalendar.clean($0.value) }
            let url = (self.first("X-GOOGLE-CONFERENCE") ?? self.first("X-MICROSOFT-SKYPETEAMSMEETINGURL") ?? self.first("URL")).map(\.value).flatMap { $0.lowercased().hasPrefix("http") ? $0 : nil }
            func entry(_ date: Date, _ key: String) -> Entry? {
                let end = isAllDay ? calendar.date(byAdding: .day, value: days, to: date) : length.flatMap { $0 > 0 ? date.addingTimeInterval($0) : nil }
                guard date < to, (end ?? date) >= from, end.map({ $0 > from }) ?? true else { return nil }
                return Entry(key: key, title: title, start: date, end: end, isAllDay: isAllDay, place: place, notes: notes, url: url, category: category, day: day)
            }
            // La que viene aparte de su serie se reconoce por la hora que tenía.
            if let was = self.first("RECURRENCE-ID").flatMap({ zones.moment($0) }) { return entry(first, "\(uid)|\(Int(was.date.timeIntervalSince1970))").map { [$0] } ?? [] }
            guard let rule = self.first("RRULE").flatMap({ Rule($0.value, zones: &zones) }) else {
                let more = (lines["RDATE"] ?? []).flatMap { zones.moments($0) }
                guard !more.isEmpty else { return entry(first, uid).map { [$0] } ?? [] }
                return ([first] + more.map(\.date)).compactMap { entry($0, "\(uid)|\(Int($0.timeIntervalSince1970))") }
            }
            var skipped = changed[uid] ?? [], skippedDays = Set<Date>()
            for off in (lines["EXDATE"] ?? []).flatMap({ zones.moments($0) }) {
                if off.isDay { skippedDays.insert(calendar.startOfDay(for: off.date)) } else { skipped.insert(off.date) }
            }
            let reach = from.addingTimeInterval(-max(length ?? 0, Double(days) * 86_400))
            let extra = (lines["RDATE"] ?? []).flatMap { zones.moments($0) }.map(\.date)
            return (rule.dates(from: first, after: reach, until: to, calendar: calendar) + extra).filter { !skipped.contains($0) && !skippedDays.contains(calendar.startOfDay(for: $0)) }
                .compactMap { entry($0, "\(uid)|\(Int($0.timeIntervalSince1970))") }
        }
    }

    // MARK: Lo que se repite

    /// «FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;UNTIL=20270630T235959Z».
    struct Rule: Equatable {
        enum Pace: String { case daily = "DAILY", weekly = "WEEKLY", monthly = "MONTHLY", yearly = "YEARLY" }
        /// «MO» es todos los lunes; «2MO», el segundo del mes; «-1FR», el último viernes.
        struct Weekday: Equatable { var place = 0; var day: Int }
        let pace: Pace
        var step = 1
        var count: Int?
        var until: Date?
        var days: [Weekday] = []
        var monthDays: [Int] = []
        var months: [Int] = []
        var places: [Int] = []
        var weekStart = 2

        private static let names = ["SU": 1, "MO": 2, "TU": 3, "WE": 4, "TH": 5, "FR": 6, "SA": 7]

        init?(_ text: String, zones: inout Zones) {
            var parts: [String: String] = [:]
            for part in text.uppercased().split(separator: ";") {
                let pair = part.split(separator: "=", maxSplits: 1).map(String.init)
                if pair.count == 2 { parts[pair[0]] = pair[1] }
            }
            guard let pace = parts["FREQ"].flatMap(Pace.init(rawValue:)) else { return nil }
            func numbers(_ name: String) -> [Int] { (parts[name] ?? "").split(separator: ",").compactMap { Int($0) } }
            self.pace = pace
            step = max(numbers("INTERVAL").first ?? 1, 1)
            count = numbers("COUNT").first
            until = parts["UNTIL"].flatMap { zones.moment($0) }.map { $0.isDay ? $0.date.addingTimeInterval(86_399) : $0.date }
            days = (parts["BYDAY"] ?? "").split(separator: ",").compactMap { name in Self.names[String(name.suffix(2))].map { Weekday(place: Int(name.dropLast(2)) ?? 0, day: $0) } }
            (monthDays, months, places) = (numbers("BYMONTHDAY"), numbers("BYMONTH"), numbers("BYSETPOS"))
            weekStart = parts["WKST"].flatMap { Self.names[$0] } ?? 2
        }

        /// Las veces entre `after` y `end`, a la misma hora del reloj aunque cambie el horario de verano.
        func dates(from first: Date, after: Date, until end: Date, calendar: Calendar) -> [Date] {
            let clock = calendar.dateComponents([.hour, .minute, .second], from: first), last = min(until ?? end, end)
            func at(_ day: Date) -> Date? { calendar.date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0, second: clock.second ?? 0, of: day) }
            var found: [Date] = [], told = 0
            // Una serie sin cuenta puede llevar años: se parte cerca de lo que interesa.
            var turn = count == nil && after > first ? max(skips(from: first, to: after, calendar: calendar), 0) : 0
            for _ in 0..<5_000 {
                guard let period = period(turn, from: first, calendar: calendar) else { break }
                if period.start > last { break }
                for date in period.days.compactMap(at).sorted() where date >= first {
                    if date > last { return found }
                    told += 1
                    if let count, told > count { return found }
                    if date >= after { found.append(date) }
                }
                if let count, told >= count { break }
                turn += 1
            }
            return found
        }

        private func skips(from first: Date, to after: Date, calendar: Calendar) -> Int {
            let days = after.timeIntervalSince(first) / 86_400
            let length: Double
            switch pace { case .daily: length = 1; case .weekly: length = 7; case .monthly: length = 31; case .yearly: length = 366 }
            return Int(days / (length * Double(step))) - 1
        }

        /// Los días que tocan en la vuelta `turn`: ese día, esa semana, ese mes o ese año.
        private func period(_ turn: Int, from first: Date, calendar: Calendar) -> (start: Date, days: [Date])? {
            let today = calendar.startOfDay(for: first), weekday = calendar.component(.weekday, from: first)
            func fits(_ day: Date) -> Bool {
                (months.isEmpty || months.contains(calendar.component(.month, from: day))) && (monthDays.isEmpty || Self.matches(monthDays, day, calendar))
            }
            switch pace {
            case .daily:
                guard let day = calendar.date(byAdding: .day, value: turn * step, to: today) else { return nil }
                return (day, fits(day) && (days.isEmpty || days.contains { $0.day == calendar.component(.weekday, from: day) }) ? [day] : [])
            case .weekly:
                guard let monday = calendar.date(byAdding: .day, value: -((weekday - weekStart + 7) % 7), to: today),
                      let start = calendar.date(byAdding: .day, value: turn * step * 7, to: monday) else { return nil }
                let wanted = days.isEmpty ? [weekday] : days.map(\.day)
                return (start, pick(wanted.compactMap { calendar.date(byAdding: .day, value: ($0 - weekStart + 7) % 7, to: start) }.filter(fits)))
            case .monthly:
                guard let month = calendar.dateInterval(of: .month, for: first)?.start, let start = calendar.date(byAdding: .month, value: turn * step, to: month) else { return nil }
                guard months.isEmpty || months.contains(calendar.component(.month, from: start)) else { return (start, []) }
                return (start, pick(inMonth(start, first: first, calendar: calendar)))
            case .yearly:
                guard let year = calendar.dateInterval(of: .year, for: first)?.start, let start = calendar.date(byAdding: .year, value: turn * step, to: year) else { return nil }
                let wanted = months.isEmpty ? [calendar.component(.month, from: first)] : months
                return (start, pick(wanted.compactMap { calendar.date(byAdding: .month, value: $0 - 1, to: start) }.flatMap { inMonth($0, first: first, calendar: calendar) }))
            }
        }

        private func inMonth(_ month: Date, first: Date, calendar: Calendar) -> [Date] {
            let all = (calendar.range(of: .day, in: .month, for: month) ?? 1..<29).compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
            if days.isEmpty {
                let wanted = monthDays.isEmpty ? [calendar.component(.day, from: first)] : monthDays
                return all.filter { Self.matches(wanted, $0, calendar) }
            }
            return days.flatMap { weekday -> [Date] in
                let same = all.filter { calendar.component(.weekday, from: $0) == weekday.day }
                guard weekday.place != 0 else { return same }
                let index = weekday.place > 0 ? weekday.place - 1 : same.count + weekday.place
                return same.indices.contains(index) ? [same[index]] : []
            }.filter { monthDays.isEmpty || Self.matches(monthDays, $0, calendar) }
        }

        /// «BYSETPOS=-1»: de los que tocan, el último.
        private func pick(_ found: [Date]) -> [Date] {
            let sorted = Array(Set(found)).sorted()
            guard !places.isEmpty else { return sorted }
            return places.compactMap { place in
                let index = place > 0 ? place - 1 : sorted.count + place
                return sorted.indices.contains(index) ? sorted[index] : nil
            }
        }

        /// El 31, o el -1, que es el último del mes.
        private static func matches(_ wanted: [Int], _ day: Date, _ calendar: Calendar) -> Bool {
            let number = calendar.component(.day, from: day), size = calendar.range(of: .day, in: .month, for: day)?.count ?? 31
            return wanted.contains(number) || wanted.contains(number - size - 1)
        }
    }
}
