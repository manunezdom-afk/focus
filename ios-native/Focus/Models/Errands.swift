import UIKit

/// Algo que la persona le deja a Focus para que lo averigüe en internet mientras sigue con lo suyo.
/// Lo trabaja el servidor (`errand.js`). La lista queda solo en este iPhone, por cuenta.
struct Errand: Identifiable, Codable, Equatable {
    /// Una opción, con la página que Focus abrió para comprobarla.
    struct Option: Codable, Hashable {
        let title: String
        let detail: String
        var price: String?
        /// Esa página no dejó comprobar el precio.
        var unsure: Bool?
        let source: WebSource
    }

    /// Lo que se sabe de algo que puede cambiar. Vuelve al servidor tal como llegó.
    struct Watch: Codable, Equatable {
        let text: String
        var search: String?
        var url: String?
    }

    /// Un viaje al servidor. Repetirlo con la misma identidad trae lo que ya averiguó.
    struct Attempt: Codable, Equatable {
        enum Kind: String, Codable { case find, more, check }
        let id: UUID
        let kind: Kind
        let since: Date
        /// Las veces que el servidor avisó que no pudo.
        var failures = 0
    }

    enum Outcome: String, Codable {
        case found, nothing, question, cannot

        /// Uno que esta versión no conozca no puede impedir leer los demás encargos.
        init(from decoder: Decoder) throws {
            self = Outcome(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .nothing
        }
    }

    /// Lo que contesta el servidor.
    struct Answer: Decodable, Equatable {
        let outcome: String
        var title: String?
        var summary: String?
        var options: [Option]?
        var watch: Watch?
        /// Dónde se vio lo que cambió.
        var source: WebSource?
    }

    var id = UUID()
    /// Lo que pidió, completo: es lo que viaja.
    var request: String
    var title: String
    let createdAt: Date
    /// Mientras falta traer algo.
    var attempt: Attempt?
    var outcome: Outcome?
    var summary = ""
    var options: [Option] = []
    /// Por qué falta algo, en palabras.
    var problem: String?
    /// Se acabó el cupo: lo intenta solo desde esta hora.
    var resumeAt: Date?
    var answeredAt: Date?
    var seen = true
    /// El mensaje que lo cuenta en la conversación.
    var messageID: UUID?
    /// Ya lo vio y salió de la portada. Si vigila algo, sigue abajo.
    var closed = false
    var watch: Watch?
    var watchUntil: Date?
    var checkedAt: Date?
    /// La última vez que lo miró no pudo saber si cambió.
    var uncertain: Bool?
    /// Lo último que trajo es un cambio en lo que vigila.
    var changed: Bool?

    enum Phase { case searching, waiting, failed, question, ready, nothing, cannot, watching }

    var phase: Phase {
        if let attempt, attempt.kind == .find { return resumeAt == nil ? .searching : .waiting }
        if closed { return .watching }
        switch outcome {
        case .found: return .ready
        case .question: return .question
        case .nothing: return .nothing
        case .cannot: return .cannot
        case nil: return .failed
        }
    }

    /// Está buscando más opciones, con las que ya trajo a la vista.
    var isLookingForMore: Bool { attempt?.kind == .more }

    /// Varias opciones admiten más. Un dato puntual, como una hora o un cambio, no.
    var canHaveMore: Bool { options.count > 1 && changed != true }
}

/// Por qué el servidor no lo trajo.
enum ErrandProblem: Error, Equatable {
    /// Sin cupo por hoy o por este mes: el servidor dice cuál.
    case limit(String)
    /// Sigue en eso o está ocupado: se pregunta otra vez en un momento, con la misma identidad.
    case busy
    /// Ese intento terminó sin resultado: el próximo es otro.
    case failed
    case signIn
    case offline
}

enum Errands {
    /// En la portada a la vez.
    static let limit = 10
    /// Cosas que se vigilan a la vez.
    static let watches = 2
    static let shortest = 4, longest = 500
    static let prefix = "encargo_"
    /// Cuánto se vigila algo que no tiene fecha.
    static let watchDays = 30
    /// El servidor guarda lo que contestó por 24 horas.
    static let replay: TimeInterval = 20 * 3600
    static let retention: TimeInterval = 14 * 86_400

    // MARK: Pedirlo

    static func tidy(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Lo suma a la lista. Pedido dos veces igual, es el mismo. `nil` si no se entiende o no cabe otro.
    @discardableResult
    static func add(_ text: String, to errands: inout [Errand], now: Date) -> Errand? {
        let request = tidy(text)
        guard (shortest...longest).contains(request.count) else { return nil }
        if let same = errands.first(where: { $0.outcome == nil && !$0.closed && AboutMe.fold($0.request) == AboutMe.fold(request) }) { return same }
        guard hasRoom(errands) else { return nil }
        let errand = Errand(request: request, title: shortTitle(request), createdAt: now, attempt: .init(id: UUID(), kind: .find, since: now))
        errands.append(errand)
        return errand
    }

    static func hasRoom(_ errands: [Errand]) -> Bool { errands.filter { !$0.closed }.count < limit }

    /// Contestó lo que faltaba: sigue el mismo encargo, con el dato.
    static func answer(_ id: UUID, with text: String, in errands: inout [Errand], now: Date) {
        guard let index = errands.firstIndex(where: { $0.id == id }) else { return }
        let said = tidy(text)
        guard !said.isEmpty else { return }
        let asked = errands[index].outcome == .question ? "\(errands[index].summary) " : ""
        restart(index, with: String("\(errands[index].request). \(asked)\(said)".prefix(longest)), in: &errands, now: now)
    }

    /// Lo mismo otra vez, o pedido de otra forma.
    static func restart(_ id: UUID, with text: String? = nil, in errands: inout [Errand], now: Date) {
        guard let index = errands.firstIndex(where: { $0.id == id }) else { return }
        restart(index, with: text.map(tidy) ?? errands[index].request, in: &errands, now: now)
    }

    private static func restart(_ index: Int, with request: String, in errands: inout [Errand], now: Date) {
        let old = errands[index]
        errands[index] = Errand(id: old.id, request: request, title: old.request == request || old.outcome == .question ? old.title : shortTitle(request),
                                createdAt: old.createdAt, attempt: .init(id: UUID(), kind: .find, since: now))
    }

    static func lookForMore(_ id: UUID, in errands: inout [Errand], now: Date) {
        guard let index = errands.firstIndex(where: { $0.id == id }), errands[index].canHaveMore, [nil, .check].contains(errands[index].attempt?.kind) else { return }
        errands[index].attempt = .init(id: UUID(), kind: .more, since: now)
        errands[index].problem = nil
    }

    /// «Búscame un regalo para Ana, hasta $20.000. Le gusta el café» → «Un regalo para Ana, hasta $20.000».
    static func shortTitle(_ request: String, max: Int = 60) -> String {
        var text = request.replacingOccurrences(
            of: #"^\s*(?:(?:por favor|oye|hola|focus)[,\s]+)*(?:(?:quiero|necesito|puedes|podrías|me puedes)\s+(?:que\s+)?(?:me\s+)?)?(?:b[uú]sca(?:me|r|rme|s)?|busques|encu[eé]ntra(?:me)?|encontrar(?:me)?|aver[ií]gua(?:me)?|averiguar(?:me)?|averig[uü]es|investiga(?:me|r)?)\s+"#,
            with: "", options: [.regularExpression, .caseInsensitive])
        if text.count < shortest { text = request }
        // Hasta donde termina la primera frase. El punto de «$20.000» no la termina.
        if let stop = text.range(of: #"[.;:](?=\s|$)|[?!]"#, options: .regularExpression), text.distance(from: text.startIndex, to: stop.lowerBound) >= 8 {
            text = String(text[..<("?!".contains(text[stop.lowerBound]) ? stop.upperBound : stop.lowerBound)])
        }
        if text.count > max {
            let cut = text.prefix(max), end = cut.lastIndex(of: " ") ?? cut.endIndex
            // «Un regalo para Ana, hasta $20.000, le gusta el café y…»: mejor en una coma que a media idea.
            if let comma = cut.range(of: ", ", options: .backwards), cut.distance(from: cut.startIndex, to: comma.lowerBound) >= max / 3 { text = String(cut[..<comma.lowerBound]) }
            else { text = cut[..<end].trimmingCharacters(in: CharacterSet(charactersIn: " ,;:")) + "…" }
        }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    // MARK: Hacerlo

    /// Deja la lista lista para seguir: lo que toca volver a mirar, lo que caducó y lo que ya no sirve.
    static func refresh(_ errands: inout [Errand], now: Date) {
        for index in errands.indices {
            if let attempt = errands[index].attempt {
                guard errands[index].resumeAt == nil else {
                    if let resume = errands[index].resumeAt, resume <= now {
                        errands[index].resumeAt = nil
                        errands[index].problem = nil
                        errands[index].attempt = .init(id: UUID(), kind: attempt.kind, since: now)
                    }
                    continue
                }
                // Pasado un día el servidor ya no recuerda ese intento: con la misma identidad fallaría siempre.
                if now.timeIntervalSince(attempt.since) > replay { errands[index].attempt = .init(id: UUID(), kind: attempt.kind, since: now, failures: attempt.failures) }
            } else if let watch = errands[index].watch {
                if let until = errands[index].watchUntil, until <= now { errands[index].watch = nil }
                else if now.timeIntervalSince(lastLook(errands[index])) >= pause(watch) { errands[index].attempt = .init(id: UUID(), kind: .check, since: now) }
            }
        }
        errands.removeAll { errand in
            errand.attempt == nil && errand.watch == nil && (errand.closed || now.timeIntervalSince(errand.answeredAt ?? errand.createdAt) > retention)
        }
    }

    private static func lastLook(_ errand: Errand) -> Date { errand.checkedAt ?? errand.answeredAt ?? errand.createdAt }

    /// Con la página a mano se mira cada día. Sin ella hay que buscar de nuevo, y es cada tres.
    private static func pause(_ watch: Errand.Watch) -> TimeInterval { watch.url == nil ? 3 * 86_400 : 20 * 3600 }

    /// Cuándo hay algo que hacer aunque nadie abra Focus.
    static func nextLook(_ errands: [Errand]) -> Date? {
        errands.compactMap { errand -> Date? in
            if errand.attempt != nil { return errand.resumeAt ?? errand.attempt?.since }
            return errand.watch.map { lastLook(errand).addingTimeInterval(pause($0)) }
        }.min()
    }

    /// El que toca ahora: de a uno, en el orden en que los pidió. Volver a mirar algo espera a lo nuevo.
    static func next(_ errands: [Errand]) -> Errand? {
        let open = errands.filter { $0.attempt != nil && $0.resumeAt == nil }
        func first(_ some: [Errand]) -> Errand? { some.min { ($0.attempt?.since ?? .distantFuture) < ($1.attempt?.since ?? .distantFuture) } }
        return first(open.filter { $0.attempt?.kind != .check }) ?? first(open)
    }

    /// Guarda lo que trajo. Devuelve el encargo solo si hay algo que contar.
    static func receive(_ answer: Errand.Answer, for id: UUID, attempt attemptID: UUID, in errands: inout [Errand], now: Date,
                        calendar: Calendar = .current) -> Errand? {
        guard let index = errands.firstIndex(where: { $0.id == id }), let attempt = errands[index].attempt, attempt.id == attemptID else { return nil }
        var errand = errands[index]
        defer { errands[index] = errand }
        errand.attempt = nil
        errand.problem = nil
        let summary = (answer.summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // Lo que no se puede abrir para comprobarlo no se muestra.
        let options = (answer.options ?? []).filter { $0.source.link != nil }

        func arrived() {
            errand.answeredAt = now
            errand.seen = false
            errand.closed = false
        }
        switch attempt.kind {
        case .find:
            errand.outcome = Errand.Outcome(rawValue: answer.outcome) ?? .nothing
            if errand.outcome == .found, options.isEmpty { errand.outcome = .nothing }
            if let title = answer.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty { errand.title = title }
            errand.summary = summary
            errand.options = options
            arrived()
            guard let watch = answer.watch else { break }
            guard errands.filter({ $0.id != id && $0.watch != nil }).count < watches else {
                errand.problem = "Ya vigilo \(watches) cosas a la vez. Deja una y vuelve a pedírmelo para que te avise si esto cambia."
                break
            }
            errand.watch = watch
            errand.watchUntil = until(options, now: now, calendar: calendar)
            // Todavía no hay nada que mostrar: queda abajo, con lo que vigila, y avisa cuando aparezca.
            if errand.outcome == .nothing { (errand.closed, errand.seen) = (true, true) }
        case .more:
            let known = Set(errand.options.map(\.source.url)), fresh = options.filter { !known.contains($0.source.url) }
            guard answer.outcome == Errand.Outcome.found.rawValue, !fresh.isEmpty else {
                errand.problem = "No encontré más que sirvan para esto."
                return nil
            }
            errand.options = fresh + errand.options
            if !summary.isEmpty { errand.summary = summary }
            arrived()
        case .check:
            errand.checkedAt = now
            guard answer.outcome == "changed", !summary.isEmpty, let source = answer.source, source.link != nil else {
                errand.uncertain = answer.outcome == "same" ? nil : true
                if answer.outcome == "same", let watch = answer.watch { errand.watch = watch }
                return nil
            }
            errand.uncertain = nil
            errand.watch = answer.watch ?? errand.watch
            errand.outcome = .found
            errand.summary = summary
            errand.options = [.init(title: source.title, detail: "", source: source)]
            errand.changed = true
            errand.messageID = nil
            // La fecha nueva dice hasta cuándo vale la pena mirar.
            if source.expires(calendar) != nil { errand.watchUntil = until(errand.options, now: now, calendar: calendar) }
            arrived()
        }
        return errand
    }

    /// Hasta que pase, si tiene fecha.
    private static func until(_ options: [Errand.Option], now: Date, calendar: Calendar) -> Date {
        let longest = now.addingTimeInterval(TimeInterval(watchDays) * 86_400)
        guard let day = options.compactMap({ $0.source.expires(calendar) }).filter({ $0 > now }).min() else { return longest }
        return day
    }

    /// Qué hacer cuando no lo trajo. Lo que solo hay que esperar queda igual.
    static func fail(_ problem: ErrandProblem, for id: UUID, attempt attemptID: UUID, in errands: inout [Errand], now: Date, calendar: Calendar = .current) {
        guard let index = errands.firstIndex(where: { $0.id == id }), let attempt = errands[index].attempt, attempt.id == attemptID else { return }
        switch problem {
        case .busy, .offline, .signIn: break
        case .limit(let said):
            guard attempt.kind == .find else { return giveUp(index, saying: attempt.kind == .more ? said : nil, in: &errands, now: now) }
            // Mañana lo hace solo: la persona no tiene que acordarse.
            errands[index].problem = said
            errands[index].resumeAt = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
        case .failed:
            if attempt.failures == 0 { errands[index].attempt = .init(id: UUID(), kind: attempt.kind, since: attempt.since, failures: 1) }
            else { giveUp(index, saying: attempt.kind == .find ? "No pude terminarlo. Puedo intentarlo otra vez." : "No pude buscar más ahora.", in: &errands, now: now) }
        }
    }

    private static func giveUp(_ index: Int, saying text: String?, in errands: inout [Errand], now: Date) {
        if errands[index].attempt?.kind == .check { (errands[index].checkedAt, errands[index].uncertain) = (now, true) } else { errands[index].problem = text }
        errands[index].attempt = nil
    }

    // MARK: En la portada

    private static let symbols: [(String, String)] = [
        ("regal", "gift"), ("pasaje|vuelo|hotel|aloja|viaj", "airplane"), ("partido|concierto|entrada|estreno|funcion|panorama|evento", "ticket"),
        ("tramite|pasaporte|licencia|certificad|document|requisito|matricula|beca", "doc.text"),
        ("restaurant|gimnasio|farmacia|peluquer|cafeter[ia]a|dentista|medic|clinica|taller|cerca|comuna|abiert|abre|cierra", "mappin.and.ellipse"),
        ("preci|compar|cotiz|barat|ofert|compr|cuest|vale", "tag"),
    ]

    static func symbol(_ errand: Errand) -> String {
        if errand.watch != nil, errand.changed == true { return "bell.badge" }
        let text = AboutMe.fold(errand.request)
        return symbols.first { text.range(of: #"\b(?:\#($0.0))"#, options: .regularExpression) != nil }?.1 ?? "magnifyingglass"
    }

    /// Primero lo que espera a la persona, y de eso lo último que llegó. Después lo que va en camino.
    static func cards(_ errands: [Errand]) -> [Errand] {
        func rank(_ errand: Errand) -> Int {
            switch errand.phase {
            case .question: return 0
            case .ready, .nothing, .cannot, .failed, .watching: return 1
            case .searching: return 2
            case .waiting: return 3
            }
        }
        return errands.filter { !$0.closed }.sorted { one, other in
            let (first, second) = (rank(one), rank(other))
            if first != second { return first < second }
            return first < 2 ? (one.answeredAt ?? one.createdAt) > (other.answeredAt ?? other.createdAt) : one.createdAt < other.createdAt
        }
    }

    /// Lo que ya vio y Focus sigue mirando.
    static func watched(_ errands: [Errand]) -> [Errand] { errands.filter { $0.closed && $0.watch != nil }.sorted { $0.createdAt < $1.createdAt } }

    static func lookedAt(_ errand: Errand, now: Date, calendar: Calendar = .current) -> String {
        if errand.attempt != nil { return "Lo estoy revisando ahora" }
        let last = lastLook(errand), wasYesterday = calendar.date(byAdding: .day, value: -1, to: now).map { calendar.isDate(last, inSameDayAs: $0) } == true
        let when = "\(wasYesterday ? "ayer" : FocusStarterPlanner.dayName(last, now: now, calendar: calendar)) a las \(HilanteInitiativePlanner.clock(last, calendar))"
        if errand.uncertain == true { return "No lo pude comprobar \(when). Lo vuelvo a intentar" }
        return "\(errand.outcome == .nothing ? "Todavía nada" : "Sin cambios"). Lo revisé \(when)"
    }

    /// «Sábado a las 18:00», solo si todavía no pasa.
    static func when(_ option: Errand.Option, now: Date, calendar: Calendar = .current) -> String? {
        guard let day = option.source.day(calendar), option.source.expires(calendar).map({ $0 > now }) == true else { return nil }
        if let at = option.source.moment(calendar) { return FocusDesk.span(at, nil, now: now, calendar: calendar) }
        let name = FocusStarterPlanner.dayName(day, now: now, calendar: calendar)
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    // MARK: Agendarlo

    static func scheduleLabel(_ errand: Errand, now: Date, calendar: Calendar = .current) -> String {
        if errand.options.contains(where: { when($0, now: now, calendar: calendar) != nil }) { return "Agendar" }
        return errand.options.contains { $0.price != nil } ? "Agendar la compra" : "Agendar un rato"
    }

    /// Con día y hora propios va ahí mismo; lo demás se elige entre los ratos libres.
    static func moment(_ option: Errand.Option, now: Date, calendar: Calendar = .current) -> DateInterval? {
        guard let at = option.source.moment(calendar), at > now else { return nil }
        return DateInterval(start: at, duration: 3600)
    }

    /// Marcas tan conocidas que el diccionario del iPhone las acepta en minúscula, como si fueran una cosa.
    private static let brands: Set<String> = [
        "adidas", "alexa", "amazon", "apple", "barbie", "bosch", "canon", "casio", "chanel", "converse", "crocs", "disney", "ford", "garmin", "google", "gucci",
        "honda", "huawei", "ikea", "kindle", "lego", "lenovo", "marvel", "microsoft", "motorola", "nike", "nikon", "nintendo", "nokia", "panasonic", "philips",
        "puma", "reebok", "rolex", "samsung", "sony", "stanley", "toshiba", "toyota", "vans", "xiaomi", "yamaha", "zara"
    ]

    /// «Cafetera italiana» → «Comprar cafetera italiana». Una marca queda como se escribe: «Comprar Samsung Galaxy».
    @MainActor
    static func buying(_ title: String) -> String {
        guard let first = title.split(separator: " ").first.map(String.init), first.dropFirst().allSatisfy(\.isLowercase),
              let spanish = UITextChecker.availableLanguages.first(where: { $0.hasPrefix("es") }) else { return "Comprar \(title)" }
        let word = first.lowercased()
        guard !brands.contains(word) else { return "Comprar \(title)" }
        let wrong = UITextChecker().rangeOfMisspelledWord(in: word, range: NSRange(location: 0, length: (word as NSString).length), startingAt: 0,
                                                          wrap: false, language: spanish)
        return "Comprar " + (wrong.location == NSNotFound ? word + title.dropFirst(first.count) : title)
    }

    /// Queda en la agenda con su página, para abrirla en ese momento.
    @MainActor
    static func event(_ option: Errand.Option, of errand: Errand, at slot: DateInterval, now: Date, calendar: Calendar = .current) -> FocusEvent {
        let buys = option.price != nil && when(option, now: now, calendar: calendar) == nil
        var event = FocusEvent(title: buys ? buying(option.title) : option.title, startTime: slot.start, endTime: slot.end, section: .personal)
        event.notes = [option.price.map { "Precio: \($0)" + (option.unsure == true ? " (por confirmar)" : "") }, "Encargo: \(errand.title)"].compactMap { $0 }.joined(separator: "\n")
        event.url = option.source.link?.absoluteString
        return event
    }

    /// Ratos libres para eso, uno por día y de mañana en adelante si se puede. Con día propio, los de ese día.
    static func slots(_ option: Errand.Option, days: [FreeTime.Day], now: Date, calendar: Calendar = .current, limit: Int = 4) -> [DateInterval] {
        let own = option.source.day(calendar).flatMap { $0 >= calendar.startOfDay(for: now) ? $0 : nil }
        let length: TimeInterval = own == nil ? 1800 : 3600
        let chosen = days.filter { day in own.map { calendar.isDate(day.date, inSameDayAs: $0) } ?? !day.isKeptFree }
        let slots = chosen.flatMap { day -> [DateInterval] in
            let ten = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day.date) ?? day.date
            let starts = day.gaps.compactMap { gap -> Date? in
                let last = gap.end.addingTimeInterval(-length)
                return last >= gap.start ? max(gap.start, min(ten, last)) : nil
            }
            // Desde las diez si ese día se puede; si no, lo primero que haya.
            let found = own == nil ? [starts.first { $0 >= ten } ?? starts.first].compactMap { $0 } : starts
            return found.map { DateInterval(start: $0, duration: length) }
        }
        return Array(slots.prefix(limit))
    }

    // MARK: Contarlo

    /// Lo que Focus escribe en la conversación al traerlo. Cada opción lleva su página.
    static func message(_ errand: Errand, now: Date, calendar: Calendar = .current) -> String {
        let name = "«\(errand.title)»"
        switch errand.outcome {
        case .question: return "Para seguir con tu encargo \(name) me falta un dato: \(errand.summary)"
        case .cannot: return "Tu encargo \(name) no lo puedo resolver buscando en internet, pero podemos verlo aquí."
        case .nothing, nil:
            if errand.watch != nil { return ["Todavía no hay nada sobre \(name).", errand.summary, "Lo sigo mirando y te aviso cuando aparezca."].filter { !$0.isEmpty }.joined(separator: " ") }
            return "Busqué \(name) y no encontré algo que sirva. \(errand.summary)".trimmingCharacters(in: .whitespaces)
        case .found:
            let lead = errand.changed == true ? "Cambió algo que vigilo, \(name)." : "Ya está tu encargo \(name)."
            let list = errand.options.prefix(4).map { option -> String in
                let price = option.price.map { $0 + (option.unsure == true ? " (por confirmar)" : "") }
                let rest = [when(option, now: now, calendar: calendar), price, option.detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                return "- \(WebLinks.written(option.title, option.source))" + (rest.isEmpty ? "" : ": \(rest)")
            }
            return "\(lead) \(errand.summary)".trimmingCharacters(in: .whitespaces) + "\n\n" + list.joined(separator: "\n")
        }
    }

    /// El aviso: de qué era y qué encontró, sin abrir nada.
    static func alert(_ errand: Errand) -> (title: String, body: String) {
        switch errand.outcome {
        case .question: return (errand.title, "Me falta un dato para seguir: \(errand.summary)")
        case .cannot: return (errand.title, "Esto no lo puedo resolver buscando en internet.")
        case .nothing, nil: return (errand.title, errand.summary.isEmpty ? "Busqué y no encontré algo que sirva." : errand.summary)
        case .found:
            let first = errand.options.first.map { [$0.title, $0.price].compactMap { $0 }.joined(separator: ", ") } ?? ""
            let body = errand.summary.isEmpty ? first : errand.summary
            return (errand.changed == true ? "Cambió: \(errand.title)" : errand.title, body)
        }
    }

    /// Un cambio en algo que vigila puede verse de madrugada: el aviso espera a una hora decente. `nil` es ahora.
    static func alertTime(_ errand: Errand, now: Date, hours: (open: Int, close: Int), calendar: Calendar = .current) -> Date? {
        guard errand.changed == true else { return nil }
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        guard minute < hours.open || minute >= hours.close else { return nil }
        let day = calendar.startOfDay(for: now), opening = calendar.date(byAdding: .minute, value: hours.open, to: day) ?? now
        return opening > now ? opening : calendar.date(byAdding: .day, value: 1, to: opening)
    }

    // MARK: Conversando

    static func promise(_ titles: [String], canAlert: Bool) -> String {
        let one = titles.count == 1, later = canAlert ? "te aviso cuando \(one ? "lo" : "los") tenga" : "\(one ? "lo dejo" : "los dejo") en la pestaña Focus"
        return "\(one ? "Me encargo: \(titles[0])" : "Me encargo de esto:\n" + titles.map { "• \($0)" }.joined(separator: "\n") + "\n")\(one ? (titles[0].hasSuffix("?") || titles[0].hasSuffix("…") ? " " : ". ") : "")Sigue con lo tuyo y \(later)."
    }

    static func isErrand(key: String) -> Bool { AboutMe.fold(key).replacingOccurrences(of: " ", with: "_").hasPrefix(prefix) }

    /// «encargo_un_regalo_para_ana»: así lo nombra el asistente.
    static func key(_ errand: Errand) -> String {
        let words = AboutMe.fold(errand.title).split { !($0.isLetter || $0.isNumber) }.joined(separator: "_")
        return prefix + String(words.prefix(40)).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    static func named(_ key: String, in errands: [Errand]) -> Errand? {
        let wanted = AboutMe.fold(key).replacingOccurrences(of: " ", with: "_")
        return errands.first { self.key($0) == wanted }
    }

    /// Lo que el asistente sabe de ellos, para decir cómo van o dejar uno.
    static func lines(_ errands: [Errand], now: Date, calendar: Calendar = .current) -> [String] {
        errands.sorted { $0.createdAt > $1.createdAt }.prefix(8).map { errand in
            let state: String
            switch errand.phase {
            case .searching: state = "Lo estoy buscando."
            case .waiting, .failed: state = errand.problem ?? "Falta hacerlo."
            case .question: state = "Me falta un dato: \(errand.summary)"
            case .ready: state = "Ya está, con sus páginas en la pestaña Focus."
            case .nothing: state = "No encontré algo que sirva."
            case .cannot: state = "No se resuelve buscando en internet."
            case .watching: state = "Lo vigilo. \(lookedAt(errand, now: now, calendar: calendar))."
            }
            return String("\(key(errand)): \(errand.title). \(state)".prefix(200))
        }
    }
}

/// Los enlaces dentro de un mensaje: «[Cafetera](https://…)».
enum WebLinks {
    private static let pattern = #"\[([^\[\]]+)\]\((https:[^()\s]+)\)"#

    static func written(_ title: String, _ source: WebSource) -> String {
        let name = title.replacingOccurrences(of: #"[\[\]]"#, with: "", options: .regularExpression)
        guard let link = source.link else { return name }
        let address = link.absoluteString.replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
        return "[\(name)](\(address))"
    }

    /// Lo mismo, solo con los nombres: así se lo recuerda al asistente, que no necesita las direcciones.
    static func removed(from text: String) -> String {
        guard text.contains("](https:") else { return text }
        return text.replacingOccurrences(of: pattern, with: "$1", options: .regularExpression)
    }

    /// Para copiarlo fuera de Focus: «Cafetera (https://…)».
    static func spelledOut(in text: String) -> String {
        guard text.contains("](https:") else { return text }
        return text.replacingOccurrences(of: pattern, with: "$1 ($2)", options: .regularExpression)
    }
}
