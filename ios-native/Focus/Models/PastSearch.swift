import Foundation

/// Algo de la agenda que ya pasó: de Focus, del calendario del iPhone o de Google Calendar.
struct PastEvent: Hashable, Sendable {
    enum Source: String, CaseIterable, Sendable { case focus, calendar, google }
    let title: String
    /// Subtítulo o lugar. Sirve para encontrarlo («la reunión en la clínica»); no se envía.
    var detail: String?
    let start: Date
    /// Lo que dura todo el día no tiene hora.
    var hasTime = true
    let source: Source
}

/// «¿Cuándo fue la última vez que…?», «¿cuántas veces fui al gimnasio en noviembre?», «¿qué hice
/// ayer?». Solo decide si Focus busca hacia atrás en la agenda; entender la pregunta es de la IA.
struct PastQuestion: Equatable {
    /// De qué pregunta. Vacío en «¿qué hice ayer?».
    let words: [String]
    /// El período que nombra, si nombra alguno.
    let range: DateInterval?

    /// `before`: lo anterior que escribió la persona, de lo más nuevo a lo más viejo. «¿Y al dentista?»
    /// sigue preguntando por lo que pasó.
    init?(_ message: String, before: [String] = [], now: Date, calendar: Calendar = .current) {
        let text = ConnectedQuestion.normalized(message)
        let own = Self.subject(of: message), named = Self.period(in: text, now: now, calendar: calendar)
        func earlier() -> PastQuestion? {
            before.first.flatMap { PastQuestion($0, before: Array(before.dropFirst().prefix(2)), now: now, calendar: calendar) }
        }
        if Self.looksBack(message) {
            if own.isEmpty, named == nil {
                // «¿Qué hice hoy?» es de hoy; «¿cuándo fue la última vez?», de lo que venían hablando.
                if text.range(of: #"\bhoy\b"#, options: .regularExpression) != nil {
                    // A las 00:30, el día que se cuenta es el que acaba de terminar.
                    let today = calendar.startOfDay(for: now), isLate = calendar.component(.hour, from: now) < 5
                    (words, range) = ([], DateInterval(start: isLate ? calendar.date(byAdding: .day, value: -1, to: today) ?? today : today, end: now))
                } else { (words, range) = (earlier()?.words ?? [], nil) }
            } else { (words, range) = (own, named) }
        } else if text.range(of: #"^\W*(?:y|pero y|e)\b"#, options: .regularExpression) != nil, own.count <= 3, let earlier = earlier() {
            (words, range) = (own.isEmpty ? earlier.words : own, named)
        } else { return nil }
    }

    // MARK: - Si pregunta por el pasado

    static func looksBack(_ message: String) -> Bool {
        let text = ConnectedQuestion.normalized(message)
        func has(_ pattern: String) -> Bool { text.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        if has("(?:ultima|primera|anterior) vez|ultimas veces|vez (?:pasada|anterior)|hace cuant[oa]|cuanto (?:tiempo )?(?:hace|ha pasado|paso|llevo)|cuando fue(?:ron)?") { return true }
        // «¿Qué guardaste ayer?» habla de Focus, no de su agenda.
        guard !NovaService.asksWhatWasDone(message) else { return false }
        let asks = message.contains("?") || text.range(of: #"^\W*(?:que|cual|cuales|cuando|cuant[oa]s?|donde|con quien|a que hora|dime|cuentame|muestrame|busca|buscame|revisa|sabes|recuerdas|te acuerdas|acuerdate)\b"#, options: .regularExpression) != nil
        guard asks else { return false }
        if has("ultim[oa]s?(?! hora)") { return true }
        if has("ayer|anteayer|antier|anoche|(?:semana|mes|ano|lunes|martes|miercoles|jueves|viernes|sabado|domingo|finde|fin de semana|verano|invierno) pasad[oa]|hace (?:\\w+ )?(?:poco|mucho|tiempo|dias?|semanas?|mes|meses|anos?)") { return true }
        if has("fui|fuimos|fue|fueron|hice|hicimos|hizo|tuve|tuvimos|tuvo|estuve|estuvimos|estuvo|vi|vimos|di|vine|vinimos|vino|pude|anduve|sali|comi|jugue|corri|estudie|entrene|viaje a|visite|almorce|cene|empece|termine|(?:he|hemos|ha) (?:\\w*[ai]do|hecho|visto|vuelto|puesto|escrito)") { return true }
        // «Iré» y «tendré» son lo que viene.
        if didIt(message).contains(where: { $0.range(of: #"(?:ar|er|ir|dr|rr)é$"#, options: .regularExpression) == nil }) { return true }
        // «¿Cuándo jugamos?», «¿qué día viajaron?».
        if has("(?:cuando|que dia|que fecha) (?:me |nos |te |le |lo |la |se )?\\w{2,}(?:aste|iste|imos|aron|ieron|amos)") { return !has("cuando (?:nos )?(?:vamos|estamos|andamos|tenemos|podemos)") }
        return false
    }

    // MARK: - De qué pregunta

    private static let common: Set<String> = Set([
        "que", "fue", "fui", "una", "uno", "unos", "unas", "del", "los", "las", "con", "por", "mis", "tus", "sus", "mas", "muy", "sin", "hoy", "mes", "meses",
        "ano", "anos", "dia", "vez", "veces", "hay", "era", "son", "ver", "voy", "nos", "les", "tan", "asi", "eso", "esa", "ese", "aun", "casi", "ayer",
        "anteayer", "antier", "anoche", "ultima", "ultimo", "ultimas", "ultimos", "primera", "primer", "primero", "anterior", "pasada", "pasado", "pasadas",
        "pasados", "hace", "hice", "hicimos", "hizo", "hecho", "tuve", "tuvimos", "tuvo", "tenia", "tenido", "estuve", "estuvimos", "estuvo", "estado", "fuimos",
        "fueron", "fecha", "tiempo", "cada", "frecuencia", "llevo", "lleva", "paso", "cuentame", "muestrame", "busca", "buscame", "revisa", "sabes", "recuerdas",
        "acuerdas", "acuerdate", "decir", "saber", "vine", "vino", "hemos", "mucho", "muchas", "poco", "varios", "varias", "tres", "cuatro", "cinco", "seis",
        "antes", "despues", "tambien", "entonces", "otra", "otro", "otras", "otros", "cuanta", "cuantas", "cuantos", "dos", "semanas", "veo", "sido", "ultimamente", "calendario", "google", "calendar", "registro", "historial", "fin", "finde", "ido", "visto", "verano", "invierno", "tal", "tipo", "realmente", "alguna", "alguno"
    ]).union(ConnectedQuestion.months)

    /// «Compré», «salí»: así termina lo que ya se hizo. «Café» y «bebé», no.
    private static func didIt(_ message: String) -> [String] {
        message.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter {
            $0.count >= 3 && ($0.hasSuffix("é") || $0.hasSuffix("í")) && !nouns.contains($0)
        }
    }

    private static let nouns: Set<String> = ["qué", "porqué", "así", "aquí", "ahí", "allí", "esté", "café", "bebé", "josé", "rené", "noemí", "sofí", "ají", "maní",
                                             "puré", "paté", "chalé", "comité", "carné", "esquí", "rubí", "jabalí"]

    private static func subject(of message: String) -> [String] {
        var seen = Set<String>()
        let all = ConnectedQuestion.normalized(message).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter {
            $0.count >= 3 && Int($0) == nil && !common.contains($0) && !ConnectedQuestion.common.contains($0) && seen.insert($0).inserted
        }
        // En «¿cuándo compré la bici?» el tema es la bici; en «la última vez que corrí», correr.
        let verbs = Set(didIt(message).map(ConnectedQuestion.normalized)), things = all.filter { !verbs.contains($0) }
        return things.isEmpty ? all : things
    }

    /// «Bici» y «bicicleta», «cumple» y «cumpleaños».
    static func alike(_ a: String, _ b: String) -> Bool {
        ConnectedQuestion.alike(a, b) || (min(a.count, b.count) >= 4 && (a.hasPrefix(b) || b.hasPrefix(a)))
    }

    // MARK: - El período

    private static let numbers = ["un": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6]
    private static let weekdays = ["domingo", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado"]

    static func period(in text: String, now: Date, calendar source: Calendar) -> DateInterval? {
        var calendar = source
        calendar.firstWeekday = 2
        let today = calendar.startOfDay(for: now)
        func has(_ pattern: String) -> Bool { text.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        func captured(_ pattern: String) -> [String]? {
            guard let match = try? NSRegularExpression(pattern: pattern).firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            return (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
        func day(_ offset: Int) -> DateInterval? {
            guard let start = calendar.date(byAdding: .day, value: offset, to: today), let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
            return DateInterval(start: start, end: min(end, max(now, start)))
        }
        func whole(_ unit: Calendar.Component, back: Int) -> DateInterval? {
            guard let date = calendar.date(byAdding: unit, value: -back, to: now), let found = calendar.dateInterval(of: unit, for: date) else { return nil }
            return DateInterval(start: found.start, end: min(found.end, now))
        }
        if has("anteayer|antier|antes de ayer") { return day(-2) }
        if has("ayer|anoche") { return day(-1) }
        if has("(?:finde|fin de semana) pasado|pasado (?:finde|fin de semana)") {
            guard let week = whole(.weekOfYear, back: 0), let start = calendar.date(byAdding: .day, value: -2, to: week.start) else { return nil }
            return DateInterval(start: start, end: week.start)
        }
        if has("semana pasada|pasada semana") { return whole(.weekOfYear, back: 1) }
        if has("mes pasado|pasado mes") { return whole(.month, back: 1) }
        if let ago = captured(#"\bhace (\d{1,3}|un|una|dos|tres|cuatro|cinco|seis) (dias?|semanas?|mes|meses|anos?)\b"#), let count = Int(ago[0]) ?? numbers[ago[0]] {
            switch ago[1].prefix(3) {
            case "dia": return day(-count)
            case "sem": return whole(.weekOfYear, back: count)
            case "mes": return whole(.month, back: count)
            default: return whole(.year, back: count)
            }
        }
        // «En marzo del año pasado»: manda el mes.
        let year = captured(#"\b(20\d\d)\b"#).flatMap { Int($0[0]) } ?? (has("ano pasado") ? calendar.component(.year, from: now) - 1 : nil)
        if let name = captured("\\b(\(ConnectedQuestion.months.joined(separator: "|")))\\b")?[0], let month = ConnectedQuestion.months.firstIndex(of: name).map({ $0 + 1 }) {
            let current = calendar.dateComponents([.year, .month], from: now)
            let chosen = year ?? (month > current.month! ? current.year! - 1 : current.year!)
            guard let start = calendar.date(from: DateComponents(year: chosen, month: month, day: 1)), start <= now,
                  let end = calendar.date(byAdding: .month, value: 1, to: start) else { return nil }
            return DateInterval(start: start, end: min(end, now))
        }
        if let year {
            guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)), start <= now,
                  let end = calendar.date(byAdding: .year, value: 1, to: start) else { return nil }
            return DateInterval(start: start, end: min(end, now))
        }
        if has("esta semana") { return whole(.weekOfYear, back: 0) }
        if has("este mes") { return whole(.month, back: 0) }
        if has("este ano") { return whole(.year, back: 0) }
        if let last = captured(#"\bultim[oa]s? (?:(\d{1,3}|un|una|dos|tres|cuatro|cinco|seis) )?(dias|semanas?|mes|meses|anos?)\b"#) {
            let unit: Calendar.Component = last[1].hasPrefix("dia") ? .day : last[1].hasPrefix("semana") ? .weekOfYear : last[1].hasPrefix("mes") ? .month : .year
            let count = Int(last[0]) ?? numbers[last[0]] ?? (last[1].hasPrefix("dia") ? 7 : last[1].hasSuffix("s") && last[1] != "mes" ? 3 : 1)
            return calendar.date(byAdding: unit, value: -count, to: today).map { DateInterval(start: $0, end: now) }
        }
        // «El viernes»: el último que pasó. «Los viernes» son todos.
        if let name = captured("(?<!los )\\b(\(weekdays.joined(separator: "|")))\\b")?[0], let wanted = weekdays.firstIndex(of: name) {
            let back = (calendar.component(.weekday, from: today) - 1 - wanted + 7) % 7
            return day(-(back == 0 ? 7 : back))
        }
        return nil
    }
}

/// Lo que ya pasó y puede servir para contestar. Va solo cuando el mensaje pregunta por eso: el
/// título y las fechas, nunca el lugar, las notas ni los invitados.
struct PastContext: Encodable, Equatable {
    struct Group: Encodable, Equatable {
        let title: String
        let total: Int
        /// De la más nueva a la más vieja: «2026-12-01 19:00», o solo el día.
        let times: [String]
    }
    enum Match: String, Encodable {
        /// Calza con lo que preguntó.
        case name
        /// Calza, pero fuera del período que nombró.
        case elsewhere
        /// Nada calza: van otras actividades, por si ahí se llama distinto.
        case other
    }

    /// Hasta dónde se buscó.
    let since: String
    var from: String?
    var to: String?
    let apps: [String]
    let unavailable: [String]
    let match: Match
    let groups: [Group]

    static let maximumGroups = 30

    init(_ question: PastQuestion, in events: [PastEvent], since: Date, apps: [PastEvent.Source], unavailable: [PastEvent.Source] = [],
         now: Date, calendar: Calendar = .current) {
        self.since = Self.day(since, calendar)
        self.apps = apps.map(\.rawValue)
        self.unavailable = unavailable.map(\.rawValue)
        if let range = question.range {
            from = Self.day(range.start, calendar)
            to = Self.day(range.end > range.start ? range.end.addingTimeInterval(-1) : range.end, calendar)
        }
        // La misma actividad puede estar en Focus, en el iPhone y en Google: cuenta una vez.
        var seen = Set<String>()
        let sources = PastEvent.Source.allCases
        let ordered = events.filter { $0.start < now && $0.start >= since }.sorted { left, right in
            left.start != right.start ? left.start > right.start : sources.firstIndex(of: left.source)! < sources.firstIndex(of: right.source)!
        }
        let past = ordered.filter { event in
            let moment = event.hasTime ? String(Int(event.start.timeIntervalSince1970 / 60)) : Self.day(event.start, calendar)
            return seen.insert(Self.key(event.title) + "|" + moment).inserted
        }
        let within = question.range.map { range in past.filter { $0.start >= range.start && $0.start < range.end } } ?? past

        func grouped(_ list: [PastEvent]) -> [[PastEvent]] {
            var order: [String] = [], groups: [String: [PastEvent]] = [:]
            for event in list {
                let key = Self.key(event.title)
                if groups[key] == nil { order.append(key) }
                groups[key, default: []].append(event)
            }
            return order.map { groups[$0]! }
        }
        func described(_ groups: [[PastEvent]], most: Int, times: Int) -> [Group] {
            groups.prefix(most).map { group in
                Group(title: String(group[0].title.prefix(100)), total: group.count,
                      times: group.prefix(times).map { Self.day($0.start, calendar) + ($0.hasTime ? " " + Self.clock($0.start, calendar) : "") })
            }
        }
        /// Las que comparten más palabras con la pregunta van primero; al final, las que comparten el
        /// dibujo: «gym» y «Gimnasio», «doctora» y «Consulta médica».
        func matching(_ list: [PastEvent]) -> [[PastEvent]] {
            let arts = Set(question.words.compactMap(ActivityArt.recognize))
            var found: [(group: [PastEvent], score: Int)] = []
            for group in grouped(list) {
                let title = Self.words(group[0].title), detail = Set(group.prefix(40).flatMap { Self.words($0.detail ?? "") })
                var score = 0
                for word in question.words {
                    if title.contains(where: { PastQuestion.alike($0, word) }) { score += 6 } else if detail.contains(where: { PastQuestion.alike($0, word) }) { score += 4 }
                }
                if let art = ActivityArt.recognize(group[0].title), arts.contains(art) { score += 1 }
                if score > 0 { found.append((group, score)) }
            }
            return found.sorted { $0.score != $1.score ? $0.score > $1.score : $0.group[0].start > $1.group[0].start }.map(\.group)
        }

        if question.words.isEmpty {
            // Sin período, «¿qué he hecho?» habla de lo reciente.
            let recent = question.range == nil ? past.filter { $0.start >= now.addingTimeInterval(-14 * 86_400) } : within
            match = .name
            groups = described(grouped(recent), most: Self.maximumGroups, times: 4)
            return
        }
        let direct = matching(within)
        if !direct.isEmpty {
            match = .name
            groups = described(direct, most: 6, times: 12)
        } else if question.range != nil, case let around = matching(past), !around.isEmpty {
            match = .elsewhere
            groups = described(around, most: 4, times: 4)
        } else {
            match = .other
            groups = described(grouped(within), most: Self.maximumGroups, times: 1)
        }
    }

    private static func key(_ title: String) -> String { words(title).joined(separator: " ") }

    private static func words(_ text: String) -> [String] {
        ConnectedQuestion.normalized(text).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    private static func day(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func clock(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
