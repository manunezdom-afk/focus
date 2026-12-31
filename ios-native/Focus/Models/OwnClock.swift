import Foundation

/// Las horas de una frase, con el reloj del iPhone de la persona: «a las 18:00» se ve «a las 6:00 p. m.» si usa 12 horas.
/// La IA lee y escribe en 24 horas, y así queda guardado: con eso calcula y entiende lo conversado. Esto cambia solo cómo
/// se ve, al dibujar el texto o al armar un aviso.
enum OwnClock {
    /// En una frase de la IA, «a las 4:30» puede ser de la tarde: cambian solo las que no dejan duda, como «16:30» o
    /// «09:00». Con `certain`, todas: la frase la armó Focus. Lo que va entre comillas se lee tal como está.
    static func show(_ text: String, certain: Bool = false, locale: Locale = .current) -> String {
        guard text.contains(":"), usesTwelveHours(locale) else { return text }
        let source = text as NSString
        var times = hour.matches(in: text, range: NSRange(location: 0, length: source.length)).map { Time($0, in: source) }
        guard !times.isEmpty else { return text }
        let quotes = quoted.matches(in: text, range: NSRange(location: 0, length: source.length)).map(\.range)
        times.removeAll { time in time.isTwelveHours || quotes.contains { NSLocationInRange(time.range.location, $0) } }

        for index in times.indices {
            let time = times[index], follows = index > 0 ? source.between(times[index - 1].range, time.range) : nil
            // «a las 10:00, 15:00 y 18:00»: la que sigue a una hora también lo es.
            times[index].isHour = time.isSpoken || !time.isLength && (time.isPlaced || (follows.map(list.matches) == true && times[index - 1].isHour))
            times[index].isSure = certain || time.isExact
        }
        // Una lista con la hora al comienzo de cada renglón: si una está en 24 horas («08:30»), «10:15» también, y se ven iguales.
        let listed = times.indices.filter { times[$0].startsLine }
        if listed.contains(where: { times[$0].isExact }) { for index in listed { times[index].isSure = true } }
        // De una hora a otra: las dos lo son, y «de 9:00 a 13:00» no deja duda de que empieza en la mañana.
        for index in times.indices.dropFirst() {
            let first = times[index - 1], last = times[index]
            guard let link = Link.between(source.between(first.range, last.range), opened: first.isOpen), !last.isLength || last.isSpoken else { continue }
            guard link == .dash || first.isOpen || first.isHour, first.isSure || last.isSure else { continue }
            if first.minutes < last.minutes { times[index - 1].isSure = true; times[index].isSure = true }
            times[index - 1].isHour = true
            times[index].isHour = true
            if times[index - 1].isSure, times[index].isSure, link != .and, first.closing == nil { times[index].opens = link }
        }

        var shown = text
        for index in times.indices.reversed() where times[index].isHour && times[index].isSure {
            let time = times[index], next = index + 1 < times.count ? times[index + 1] : nil
            var clock = self.clock(time.minutes, locale)
            var range = time.range
            // «de 6:00 a 7:30 p. m.»: si las dos son de la tarde, se dice una vez. El guion lleva aire si van las dos completas.
            if let next, let link = next.opens {
                clock = short(time.minutes, until: next.minutes, locale)
                if link == .dash { range.length = next.range.location - range.location; clock += clock.contains(where: \.isLetter) ? " – " : "–" }
            } else if time.saysPart, let digits = clock.range(of: #"\d{1,2}\D\d{2}"#, options: .regularExpression) {
                clock = String(clock[digits])
            }
            if let article = time.article {
                let one = time.minutes / 60 % 12 == 1, capital = source.substring(with: article).first == "L"
                clock = (capital ? "L" : "l") + (one ? "a" : "as") + source.substring(with: NSRange(article.upperBound..<time.range.location)) + clock
                range = NSRange(article.location..<range.upperBound)
            }
            if let closing = time.closing { range.length = closing.upperBound - range.location }
            // «p. m.» ya trae su punto: la frase no lleva otro.
            let rest = source.substring(from: range.upperBound)
            if clock.hasSuffix("."), let marks = doubled.firstMatch(in: rest, range: NSRange(location: 0, length: (rest as NSString).length)) {
                clock += (rest as NSString).substring(with: marks.range(at: 1))
                range.length += marks.range.length
            }
            shown = (shown as NSString).replacingCharacters(in: range, with: clock)
        }
        return shown
    }

    /// «QA · Fútbol · 26 dic, 21:00»: lo primero es el nombre que puso la persona, y se lee tal cual.
    static func label(_ text: String, locale: Locale = .current) -> String {
        guard let name = text.range(of: " · ") else { return show(text, certain: true, locale: locale) }
        return String(text[..<name.upperBound]) + show(String(text[name.upperBound...]), certain: true, locale: locale)
    }

    static func usesTwelveHours(_ locale: Locale = .current) -> Bool { !clock(13 * 60, locale).contains("13") }

    // MARK: Una hora escrita

    private struct Time {
        let range: NSRange
        /// Desde la medianoche.
        let minutes: Int
        /// «18:00», «09:00» o «0:30»: así solo se escribe en 24 horas.
        let isExact: Bool
        /// Ya dice «p. m.».
        let isTwelveHours: Bool
        /// La sigue «de la tarde»: «p. m.» sobra.
        let saysPart: Bool
        /// «las» o «la», justo antes.
        let article: NSRange?
        /// «de», «desde» o «entre», justo antes.
        let isOpen: Bool
        /// La sigue «horas» o «hrs», que sobra al lado de «p. m.».
        let closing: NSRange?
        /// Es cuánto dura algo, no una hora.
        let isLength: Bool
        /// Lo que hay antes dice que es una hora: un día, un guion, el comienzo del renglón…
        let isPlaced: Bool
        /// Es lo primero de su renglón en una lista: «- 10:15 Informe», «- **martes** 10:15 Informe».
        let startsLine: Bool
        var isSpoken: Bool { article != nil }
        var isHour = false, isSure = false
        /// Es la segunda de un rato, y cómo se une a la primera.
        var opens: Link?

        init(_ match: NSTextCheckingResult, in text: NSString) {
            range = match.range
            let hours = text.substring(with: match.range(at: 1)), hour = Int(hours) ?? 0
            minutes = hour * 60 + (Int(text.substring(with: match.range(at: 2))) ?? 0)
            isExact = hour > 12 || hour == 0 || hours.hasPrefix("0")

            // Alcanza con el mismo renglón y unas pocas palabras.
            let line = text.range(of: "\n", options: .backwards, range: NSRange(location: 0, length: range.location))
            let start = line.location == NSNotFound ? 0 : line.upperBound, from = max(start, range.location - 48)
            let before = (from > start ? "…" : "") + text.substring(with: NSRange(from..<range.location)), offset = from - (from > start ? 1 : 0)
            let after = text.substring(with: NSRange(range.upperBound..<min(text.length, range.upperBound + 32)))

            isTwelveHours = OwnClock.meridiem.matches(after)
            saysPart = OwnClock.part.matches(after)
            let article = OwnClock.article.find(before, 1), lasts = OwnClock.length.matches(after)
            let closing = lasts && article == nil ? nil : OwnClock.closing.find(after, 0), end = range.upperBound
            self.article = article.map { NSRange(location: $0.location + offset, length: $0.length) }
            self.closing = closing.map { NSRange(location: $0.location + end, length: $0.length) }
            isOpen = OwnClock.opening.matches(before)
            isLength = lasts
            startsLine = !lasts && OwnClock.starting.matches(before)
            isPlaced = !OwnClock.taking.matches(before) && (startsLine || OwnClock.placed.matches(before) || (hour > 12 && (closing != nil || before.hasSuffix("("))))
        }
    }

    /// Cómo se une una hora con la que sigue: «18:00–19:00», «de 18:00 a 19:00», «entre las 18:00 y las 19:00».
    private enum Link {
        case dash, until, and

        static func between(_ text: String, opened: Bool) -> Link? {
            guard let word = joined.find(text, 1).map({ (text as NSString).substring(with: $0).lowercased() }) else { return nil }
            if word == "y" { return opened ? .and : nil }
            return ["–", "—", "-"].contains(word) ? .dash : .until
        }
    }

    // MARK: Cómo se reconoce

    private static let hour = pattern(#"(?<![\p{L}\d:])([01]?\d|2[0-3]):([0-5]\d)(?!\d|[:.,]\d)"#)
    private static let quoted = pattern(#"«[^»\n]*»"#)
    private static let meridiem = pattern(#"^[*_]{0,2}\s?[ap]\.?\s?m\b"#)
    private static let part = pattern(#"^[*_]{0,2}(?:\s?(?:horas|hrs|hr|hs|h)\b\.?)?\s+(?:(?:de|en|por)\s+la\s+(?:mañana|tarde|noche|madrugada)|del\s+(?:mediod[íi]a|d[íi]a))\b"#)
    private static let article = pattern(#"(?<!\p{L})(las?)\s+[*_]{0,2}$"#)
    private static let opening = pattern(#"(?<!\p{L})(?:de|desde|entre)\s+(?:las?\s+)?[*_]{0,2}$"#)
    private static let length = pattern(#"^[*_]{0,2}\s?(?:min(?:utos?)?|seg(?:undos?)?|km|(?:horas|hrs?|h)\s+(?:de|diarias?|semanales?|al|por))\b"#)
    private static let closing = pattern(#"^\s?(?:horas|hrs|hr|hs|h)\b\.?"#)
    /// «Corriste 5 km en 22:45», «Ritmo medio: 05:30»: hablan de cuánto toma algo, no de a qué hora es.
    private static let taking = pattern(#"(?<!\p{L})(?:en\s+[*_]{0,2}$|(?:dura|duraci[óo]n|tiempos?|marcas?|r[ée]cord|ritmo|vueltas?|km)(?!\p{L}))"#)
    private static let placed = pattern(#"(?:^\s*(?:[-*•+]\s+|\d{1,2}[.)]\s+)?|[·—–|:]\s*|(?<!\p{L})(?:"# + days
        + #"|desde|hasta|tipo|aviso|inicio|t[ée]rmino|hora|antes de|despu[ée]s de|cerca de|a eso de)\.?,?\s+|(?<!\d)\d{1,2},?\s+|\d{4},?\s+)[*_]{0,2}$"#)
    private static let days = #"hoy|mañana|ayer|anoche|noche|tarde|lunes|martes|mi[ée]rcoles|jueves|viernes|s[áa]bados?|domingos?|d[íi]as?|semanas?|mes(?:es)?|años?|"#
        + #"ene(?:ro)?|feb(?:rero)?|mar(?:zo)?|abr(?:il)?|mayo?|jun(?:io)?|jul(?:io)?|ago(?:sto)?|sept?(?:iembre)?|oct(?:ubre)?|nov(?:iembre)?|dic(?:iembre)?"#
    private static let starting = pattern(#"^\s*(?:[-*•+]|\d{1,2}[.)])\s+[*_]{0,2}(?:(?:el\s+)?(?:hoy|mañana|lunes|martes|mi[ée]rcoles|jueves|viernes|s[áa]bado|domingo)(?:\s+\d{1,2})?[*_]{0,2}[:,]?\s+)?[*_]{0,2}$"#)
    private static let list = pattern(#"^[*_]{0,2}\s*(?:,|/|(?:,\s*)?(?:y|e|o|u)(?!\p{L}))\s*(?:a\s+)?(?:las?\s+)?[*_]{0,2}$"#)
    private static let joined = pattern(#"^[*_]{0,2}\s*(–|—|-|a|hasta|y)\s*(?:las?\s+)?[*_]{0,2}$"#)
    /// El punto que cierra la frase, también detrás de una negrita.
    private static let doubled = pattern(#"^([*_]{0,2})\.(?!\.)"#)

    /// Son textos fijos: `OwnClockTests` los usa todos.
    private static func pattern(_ text: String) -> NSRegularExpression {
        do { return try NSRegularExpression(pattern: text, options: .caseInsensitive) } catch { preconditionFailure("\(error)") }
    }

    // MARK: Cómo se escribe

    private static let utc = TimeZone(identifier: "UTC") ?? .current

    private static func date(_ minutes: Int) -> Date { Date(timeIntervalSince1970: Double(minutes) * 60) }

    private static func clock(_ minutes: Int, _ locale: Locale) -> String { NotificationCopy.clock(date(minutes), locale: locale, timeZone: utc) }

    /// La primera hora de un rato, sin «p. m.» si la otra lo dice por las dos.
    private static func short(_ minutes: Int, until end: Int, _ locale: Locale) -> String {
        NotificationCopy.range(date(minutes), date(end), locale: locale, timeZone: utc).components(separatedBy: "–")[0].trimmingCharacters(in: .whitespaces)
    }
}

extension String {
    /// Un texto de la IA o de la conversación, con el reloj de la persona.
    var ownClock: String { OwnClock.show(self) }
}

private extension NSRegularExpression {
    func matches(_ text: String) -> Bool { firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil }

    func find(_ text: String, _ group: Int) -> NSRange? {
        firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)).map { $0.range(at: group) }
    }
}

private extension NSString {
    func between(_ first: NSRange, _ last: NSRange) -> String {
        last.location > first.upperBound ? substring(with: NSRange(first.upperBound..<last.location)) : ""
    }
}
