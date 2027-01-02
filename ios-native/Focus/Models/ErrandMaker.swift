import Foundation

/// Una frase que se arma tocando: Focus pregunta de a una y se completa sola. Tener que escribir un encargo ahí mismo le quitaba la
/// magia (pedido del dueño, 01-01-2027). Escribir o hablar queda para lo que no está entre las opciones. Sirve igual para lo que no es un
/// encargo: «Le presté a Ana un libro».
struct ErrandMaker: Equatable, Identifiable {
    enum Idea: String, CaseIterable, Identifiable {
        case gift, prices, eat, outing, trip, fix, paperwork, watch
        var id: String { rawValue }

        var title: String {
            switch self {
            case .gift: return "Un regalo"
            case .prices: return "Comparar precios"
            case .eat: return "Dónde comer"
            case .outing: return "Algo que hacer"
            case .trip: return "Un viaje"
            case .fix: return "Alguien que ayude"
            case .paperwork: return "Un trámite"
            case .watch: return "Avísame si cambia"
            }
        }

        var symbol: String {
            switch self {
            case .gift: return "gift"
            case .prices: return "tag"
            case .eat: return "fork.knife"
            case .outing: return "ticket"
            case .trip: return "airplane"
            case .fix: return "wrench.and.screwdriver"
            case .paperwork: return "doc.text"
            case .watch: return "eye"
            }
        }
    }

    /// Una respuesta que se toca.
    struct Choice: Identifiable, Hashable {
        /// Lo que se lee en el botón: «Mi mamá».
        let label: String
        /// Cómo queda dentro de la frase: «mi mamá».
        let said: String
        var symbol: String?
        /// Lo que Focus ya sabía: «Cumple en 12 días», «Lo tienes en tus tareas».
        var note: String?
        /// «Da lo mismo» también contesta: la frase queda sin esa parte.
        var isAny = false
        /// El día exacto, si la pregunta era cuándo.
        var day: Date?
        var id: String { label }

        init(_ label: String, _ said: String? = nil, symbol: String? = nil, note: String? = nil, isAny: Bool = false) {
            (self.label, self.said, self.symbol, self.note, self.isAny) = (label, said ?? label.lowercasedFirst, symbol, note, isAny)
        }

        /// En qué ciudad está lo sabe el iPhone: al tocarla se le pregunta, y queda «en Valdivia».
        static let here = Choice("Donde estoy ahora", symbol: "location")
        var isHere: Bool { self == .here }
        static func city(_ name: String) -> Choice { Choice("En \(name)", "en \(name)", symbol: "house") }
    }

    struct Question: Identifiable, Equatable {
        let id: String
        let text: String
        /// Cómo se llama el hueco mientras nadie lo llena.
        let blank: String
        /// Lo que lo une a lo de antes: una coma o dos puntos, y unas palabras.
        var mark = ""
        var lead = ""
        var choices: [Choice]
        var takesMany = false
        /// Sin esto no hay qué buscar.
        var isNeeded = false
        /// Con qué se invita a decir otra cosa. `nil`: las opciones bastan.
        var own: String?
        /// Lo que va antes de algo dicho con sus palabras.
        var ownLead: Lead?
        /// Puede contestar con el nombre de alguien.
        var takesName = false
        /// Se contesta con un día del calendario: la frase lo va diciendo mientras se elige.
        var asksDay = false
    }

    enum Lead { case place, day, deadline }

    /// Un trozo de la frase, tal como se lee.
    struct Piece: Identifiable, Equatable {
        enum Kind: Equatable { case word, answer, blank }
        let id: String
        let kind: Kind
        var text: String
        var question: String?
        /// La coma que va pegada.
        var tail = ""
        /// Con qué renglón va. Cada respuesta completa el suyo: así, al llegar una, las otras no se mueven de su lugar.
        var line = ""
    }

    /// `nil`: no es un encargo.
    let idea: Idea?
    /// «Búscame un regalo»: así parte la frase.
    let opening: String
    private(set) var questions: [Question]
    private(set) var answers: [String: [Choice]] = [:]
    /// Las que la persona ya dio por contestadas. Una con varias respuestas sigue abierta hasta que toca «Seguir».
    private(set) var closed: Set<String> = []
    /// La que se está contestando. `nil`: ya están todas.
    private(set) var current: String?
    /// Lo que Focus contestó solo, porque ya lo sabía.
    private(set) var known: Set<String> = []

    var id: String { idea?.rawValue ?? opening }
    var question: Question? { questions.first { $0.id == current } }
    /// Las que pasó de largo: al final se pueden sumar.
    var skipped: [Question] { questions.filter { closed.contains($0.id) && $0.id != current && (answers[$0.id] ?? []).allSatisfy(\.isAny) } }
    var isReady: Bool { questions.allSatisfy { !$0.isNeeded || answers[$0.id]?.isEmpty == false } }

    // MARK: Contestar

    /// Lo que se puede tocar en una pregunta: lo que ofrece y, si acepta varias, lo que ya dijo con sus palabras, para poder sacarlo.
    func options(of question: Question) -> [Choice] {
        let own = question.takesMany ? (answers[question.id] ?? []).filter { answer in !answer.isAny && !question.choices.contains { $0.id == answer.id } } : []
        return question.choices + own
    }

    func isChosen(_ choice: Choice, in question: Question) -> Bool { answers[question.id]?.contains(where: { $0.id == choice.id }) == true }

    mutating func take(_ choice: Choice) {
        guard let question else { return }
        known.remove(question.id)
        if question.takesMany, !choice.isAny {
            var all = (answers[question.id] ?? []).filter { !$0.isAny }
            if let index = all.firstIndex(where: { $0.id == choice.id }) { all.remove(at: index) } else { all.append(choice) }
            answers[question.id] = all
            return
        }
        answers[question.id] = [choice]
        follow(choice, in: question)
        next()
    }

    /// Un día, mientras se busca: la pregunta sigue abierta hasta que toca «Seguir».
    mutating func take(day: Date, said: String) {
        guard let question, question.asksDay else { return }
        var choice = Choice(said, said)
        choice.day = day
        answers[question.id] = [choice]
    }

    /// Parte con esta ya contestada: «Un regalo para Ana».
    mutating func begin(with label: String) {
        guard let choice = question?.choices.first(where: { $0.label == label }) else { return }
        take(choice)
    }

    /// Parte por otra pregunta: «Un libro», y falta a quién.
    mutating func begin(_ id: String, with choice: Choice) {
        open(id)
        take(choice)
    }

    /// Lo dijo con sus palabras.
    mutating func take(own text: String) {
        guard let question, question.own != nil else { return }
        var said = text.split(whereSeparator: \.isWhitespace).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .,;:"))
        // «En el cajón», cuando la frase ya dice «en».
        if !question.lead.isEmpty, AboutMe.fold(said).hasPrefix(AboutMe.fold(question.lead) + " ") { said = String(said.dropFirst(question.lead.count + 1)) }
        guard !said.isEmpty else { return }
        if Self.isPlain(said, mayBeName: question.takesName) { said = said.lowercasedFirst }
        if let lead = question.ownLead { said = Self.led(said, by: lead) }
        take(Choice(said, said))
    }

    /// Después de la que está contestando queda otra.
    var hasMore: Bool { questions.contains { $0.id != current && !closed.contains($0.id) && !known.contains($0.id) && answers[$0.id] == nil } }

    /// Terminó con esta, o toca un hueco para contestar otra.
    mutating func next() {
        if let current { closed.insert(current) }
        current = questions.first { !closed.contains($0.id) && !known.contains($0.id) && answers[$0.id] == nil }?.id
    }

    mutating func open(_ id: String) {
        guard questions.contains(where: { $0.id == id }) else { return }
        if let current, answers[current]?.isEmpty == false { closed.insert(current) }
        closed.remove(id)
        known.remove(id)
        current = id
    }

    /// Lo que se sabe de quien eligió contesta otras preguntas: qué le gusta, para cuándo.
    private mutating func follow(_ choice: Choice, in question: Question) {
        if let fits = kinds[choice.id], let index = questions.firstIndex(where: { $0.id == "of" }) { questions[index].choices = fits }
        guard let more = Self.linked[question.id] else { return }
        let next = people[choice.id] ?? Told()
        for id in more {
            guard let index = questions.firstIndex(where: { $0.id == id }) else { continue }
            let before = questions[index].choices.filter { $0.note == Self.toldNote || $0.note == Self.dayNote }
            questions[index].choices.removeAll { before.contains($0) }
            // Lo que ella contestó para la otra persona se queda; lo que puso Focus, no.
            if !before.isEmpty { answers[id]?.removeAll { before.contains($0) } }
            if answers[id]?.isEmpty != false { answers[id] = nil; closed.remove(id) }
            known.remove(id)
            guard answers[id] == nil, let answer = id == "likes" ? next.likes : next.day else { continue }
            questions[index].choices.insert(answer, at: 0)
            answers[id] = [answer]
            known.insert(id)
        }
    }

    private static let linked = ["who": ["likes", "when"]]
    static let toldNote = "Me lo contaste", dayNote = "Es su cumpleaños"

    /// Lo que se sabe de cada persona que se ofrece.
    private struct Told: Equatable { var likes: Choice?, day: Choice? }
    private var people: [String: Told] = [:]
    /// Qué ofrecer según lo que vigila: el precio es de una cosa; las entradas, de algo que sigue.
    private var kinds: [String: [Choice]] = [:]

    // MARK: La frase

    /// Como se ve en la pantalla: lo contestado y el hueco de lo que se está preguntando. La frase crece con cada respuesta.
    var pieces: [Piece] { told(withBlanks: true) }
    /// Lo mismo, por renglones.
    var lines: [[Piece]] {
        pieces.reduce(into: []) { lines, piece in
            if lines.last?.last?.line == piece.line { lines[lines.count - 1].append(piece) } else { lines.append([piece]) }
        }
    }

    /// Lo que se le pide a Focus: la misma frase que se ve, sin los huecos.
    var request: String { told(withBlanks: false).map { $0.text + $0.tail }.joined(separator: " ") + "." }

    /// Lo que se ve, leído de corrido: con el hueco, mientras falte.
    var reading: String { pieces.map { $0.text + $0.tail }.joined(separator: " ") + (question == nil ? "." : "") }

    private func told(withBlanks: Bool) -> [Piece] {
        let first = questions.first?.id ?? ""
        var pieces = opening.split(separator: " ").enumerated().map { Piece(id: "w\($0.offset)", kind: .word, text: String($0.element), line: first) }
        for question in questions {
            let said = answers[question.id] ?? [], isOpen = said.isEmpty
            // Le da lo mismo, o la pasó de largo: no se nombra.
            if isOpen ? !withBlanks || question.id != current : said.allSatisfy(\.isAny) { continue }
            let answer = isOpen ? question.blank : Self.joined(said.map(\.said))
            if !pieces.isEmpty { pieces[pieces.count - 1].tail = question.mark }
            // «Mi pasaporte vence», «las entradas vencen».
            let lead = question.lead == "vence" && pieces.last.map { Handy.isMany($0.text) } == true ? "vencen" : question.lead
            pieces += lead.split(separator: " ").enumerated().map { Piece(id: "\(question.id).\($0.offset)", kind: .word, text: String($0.element), line: question.id) }
            pieces.append(Piece(id: question.id, kind: isOpen ? .blank : .answer, text: answer, question: question.id, line: question.id))
            guard !isOpen else { continue }
            let last = pieces.count - 1
            guard last > 0 else { continue }
            // «De el taller» es «del taller», y «le gusta los autos», «le gustan los autos».
            if answer.hasPrefix("el "), pieces[last - 1].tail.isEmpty, let word = pieces[last - 1].text.split(separator: " ").last, ["de", "a"].contains(word) {
                pieces[last - 1].text += "l"
                pieces[last].text = String(answer.dropFirst(3))
            }
            if pieces[last - 1].text == "gusta", answer.hasPrefix("los ") || answer.hasPrefix("las ") { pieces[last - 1].text = "gustan" }
        }
        return pieces
    }

    /// «El café, la música y leer».
    static func joined(_ parts: [String]) -> String {
        guard let last = parts.last, parts.count > 1 else { return parts.first ?? "" }
        // «Cine e ir a la playa».
        let and = AboutMe.fold(last).range(of: #"^h?i(?!e)"#, options: .regularExpression) != nil ? "e" : "y"
        return "\(parts.dropLast().joined(separator: ", ")) \(and) \(last)"
    }

    /// El dictado parte con mayúscula: «Audífonos con cable» va en medio de una frase y la pierde; «Inés», «MacBook Air» y «Las Condes», no.
    private static func isPlain(_ text: String, mayBeName: Bool) -> Bool {
        let words = text.split(separator: " ")
        guard let first = words.first, first.dropFirst().allSatisfy(\.isLowercase), words.count < 2 || words[1].first?.isUppercase != true else { return false }
        let word = AboutMe.fold(String(first))
        if ["el", "la", "los", "las", "un", "una", "unos", "unas", "mi", "mis", "algo", "alguien", "otro", "otra", "para", "que", "con", "sin", "en", "por", "cerca", "este", "esta", "hoy", "manana", "antes"].contains(word) { return true }
        return !mayBeName && (word.hasSuffix("s") || ["ar", "er", "ir"].contains(String(word.suffix(2))) || ["ropa", "comida", "cafe", "te", "pizza", "arroz"].contains(word))
    }

    /// «El centro» → «en el centro»; «14 de febrero» → «el 14 de febrero»; «Navidad» → «en Navidad».
    private static func led(_ text: String, by lead: Lead) -> String {
        func starts(_ words: String) -> Bool { AboutMe.fold(text).range(of: "^(?:" + words + #")\b"#, options: .regularExpression) != nil }
        let isDate = starts(#"\d{1,2}|lunes|martes|miercoles|jueves|viernes|sabado|domingo|proximo|primer|ultimo|fin"#)
        switch lead {
        case .place: return starts("en|por|cerca|al?|desde|hasta|donde|junto|frente|lejos|dentro|adentro|debajo|abajo|encima|arriba|sobre|detras|atras|entre|afuera") ? text : "en " + text
        case .day:
            if isDate { return "el " + text }
            return starts("el|la|los|las|este|esta|hoy|manana|pasado|en|para|antes|despues|un|una|cualquier|dentro|desde|apenas|cuando") ? text : "en " + text
        case .deadline:
            if isDate { return "para el " + text }
            return starts("para|antes|en|pasado|dentro|apenas|cuando|lo antes") ? text : "para " + text
        }
    }
}

// MARK: - Lo que se pregunta en cada uno

extension ErrandMaker {
    /// Lo que Focus ya sabe, para no partir de cero.
    struct Known: Equatable {
        var birthdays: [Birthdays.Next] = []
        /// De quién le ha hablado.
        var names: [String] = []
        /// Lo que tiene anotado por comprar.
        var things: [String] = []
        /// Lo que sigue, y lo que ya le trajo otro encargo.
        var topics: [String] = []
        var found: [String] = []
        var city: String?
        var region = Locale.current.region?.identifier ?? "CL"
        /// Ya es tarde: lo que queda de hoy es la noche.
        var isEvening = false
        var calendar = Calendar.current

        /// A quién suele nombrar: los próximos cumpleaños primero.
        var people: [Choice] {
            (birthdays.prefix(3).map { ErrandMaker.label(of: $0.person) } + names.prefix(4)).map(Handy.mine).reduce(into: [String]()) { all, name in
                if !all.contains(where: { AboutMe.fold($0) == AboutMe.fold(name) }) { all.append(name) }
            }.prefix(5).map { ErrandMaker.person($0) }
        }
    }

    /// Con sus propias preguntas.
    /// `kinds`: qué se ofrece en la pregunta «of», según lo que se eligió antes.
    init(_ opening: String, _ questions: [Question], kinds: [String: [Choice]] = [:]) {
        (idea, self.opening, self.questions, self.kinds) = (nil, opening, questions, kinds)
        current = questions.first?.id
    }

    /// Lo contestado, como se dijo.
    func said(_ id: String) -> String? { answers[id].flatMap { $0.allSatisfy(\.isAny) ? nil : Self.joined($0.map(\.said)) } }

    init(_ idea: Idea, known: Known = Known()) {
        self.idea = idea
        switch idea {
        case .gift: (opening, questions, people) = Self.gift(known)
        case .prices:
            opening = "Compara precios"
            questions = [
                Question(id: "what", text: "¿De qué?", blank: "qué", lead: "de",
                         choices: known.things.prefix(3).map { Choice($0, $0.lowercasedFirst, symbol: "checklist", note: "Lo tienes en tus tareas") }
                            + Self.some([("Audífonos", nil, "headphones"), ("Zapatillas", nil, "shoe"), ("Un celular", nil, "iphone"), ("Un computador", nil, "laptopcomputer"), ("Un televisor", nil, "tv"),
                                         ("Una bicicleta", nil, "bicycle"), ("Una silla", nil, "chair")], besides: known.things),
                         isNeeded: true, own: "Otra cosa"),
                Question(id: "matters", text: "¿Qué te importa más?", blank: "qué te importa", mark: ",", lead: "fijándote en",
                         choices: [Choice("El precio"), Choice("La calidad"), Choice("La garantía"), Choice("Que llegue rápido"), Choice("Que quede cerca"), Choice("Todo un poco", isAny: true)], takesMany: true),
                Self.budget([2, 5, 10, 20], region: known.region),
            ]
        case .eat:
            opening = "Busca dónde comer"
            questions = [
                Question(id: "what", text: "¿Qué se te antoja?", blank: "qué",
                         choices: [Choice("Sushi"), Choice("Pizza"), Choice("Hamburguesas"), Choice("Pastas"), Choice("Carne a la parrilla"), Choice("Mariscos"), Choice("Comida vegetariana"),
                                   Choice("Algo dulce"), Choice("Sorpréndeme", "algo rico y distinto", symbol: "sparkles")],
                         isNeeded: true, own: "Otra cosa"),
                Question(id: "who", text: "¿Cuántos van?", blank: "cuántos", mark: ",", lead: "para",
                         choices: [Choice("Uno", "una persona"), Choice("Dos"), Choice("Cuatro"), Choice("Un grupo grande"), Choice("Una familia con niños")]),
                Self.day(known), Self.place(known.city),
            ]
        case .outing:
            opening = "Búscame algo que hacer"
            questions = [
                Question(id: "when", text: "¿Cuándo?", blank: "cuándo", choices: Self.day(known).choices.filter { !$0.isAny }, isNeeded: true, own: "Otro día", ownLead: .day),
                Question(id: "who", text: "¿Con quién?", blank: "con quién", mark: ",",
                         choices: [Choice("Por mi cuenta"), Choice("En pareja"), Choice("Con amigos"), Choice("Con niños"), Choice("En familia")]),
                Question(id: "kind", text: "¿Cómo te gustaría?", blank: "cómo", mark: ",",
                         choices: [Choice("Al aire libre", symbol: "leaf"), Choice("Con música", symbol: "music.note"), Choice("Que sea gratis", symbol: "banknote"), Choice("Con algo de deporte", symbol: "figure.run"),
                                   Choice("Cultural", symbol: "building.columns"), Choice("Tranquilo", symbol: "cup.and.saucer"), Choice("Lo que sea", isAny: true)], takesMany: true),
                Self.place(known.city),
            ]
        case .trip:
            opening = "Búscame un viaje"
            questions = [
                Question(id: "where", text: "¿A dónde?", blank: "dónde", lead: "a",
                         choices: [Choice("La playa", symbol: "beach.umbrella"), Choice("La montaña", symbol: "mountain.2"), Choice("El campo", symbol: "tree"), Choice("Una ciudad", symbol: "building.2"),
                                   Choice("Otro país", symbol: "globe.americas")], isNeeded: true, own: "Otro lugar"),
                Question(id: "when", text: "¿Cuándo?", blank: "cuándo", mark: ",",
                         choices: [Choice("Este fin de semana"), Choice("El próximo mes"), Choice("En un feriado largo"), Choice("En vacaciones"), Choice("Todavía no sé", isAny: true)], own: "Otra fecha", ownLead: .day),
                Self.budget([10, 20, 50, 100], region: known.region),
                Question(id: "know", text: "¿Qué te averiguo?", blank: "qué averiguo", mark: ":",
                         choices: [Choice("Pasajes", symbol: "ticket"), Choice("Dónde alojar", symbol: "bed.double"), Choice("Qué hacer allá", symbol: "map"), Choice("Cuánto cuesta en total", symbol: "banknote")],
                         takesMany: true),
            ]
        case .fix:
            opening = "Busca"
            questions = [
                Question(id: "who", text: "¿A quién necesitas?", blank: "a quién",
                         choices: [Choice("Un electricista", symbol: "bolt"), Choice("Un gásfiter o plomero", symbol: "drop"), Choice("Un cerrajero", symbol: "key"), Choice("Un mecánico", symbol: "car"),
                                   Choice("Un flete", "un flete para una mudanza", symbol: "shippingbox"), Choice("Un técnico", "un técnico de electrodomésticos", symbol: "washer"),
                                   Choice("Clases particulares", symbol: "graduationcap"), Choice("Un veterinario", symbol: "pawprint")], isNeeded: true, own: "Otra persona"),
                Question(id: "matters", text: "¿Qué te importa más?", blank: "qué te importa", mark: ",",
                         choices: [Choice("Que tenga buenas opiniones"), Choice("Que cobre poco"), Choice("Que pueda venir hoy"), Choice("Que dé garantía"), Choice("Todo un poco", isAny: true)], takesMany: true),
                Self.place(known.city),
            ]
        case .paperwork:
            opening = "Averigua qué necesito"
            questions = [
                Question(id: "what", text: "¿Qué trámite es?", blank: "qué trámite", lead: "para",
                         choices: [Choice("Renovar el pasaporte"), Choice("Renovar la licencia", "renovar la licencia de conducir"), Choice("Renovar mi identificación"), Choice("Cambiar de domicilio"),
                                   Choice("Vender un auto"), Choice("Pedir un certificado"), Choice("Sacar una visa")], isNeeded: true, own: "Otro trámite"),
                Self.place(known.city, isInPerson: false),
                Question(id: "know", text: "¿Qué quieres saber?", blank: "qué saber", mark: ":",
                         choices: [Choice("Qué papeles piden"), Choice("Cuánto cuesta"), Choice("Dónde se hace"), Choice("Cómo pedir hora"), Choice("Cuánto demora")], takesMany: true),
            ]
        case .watch:
            opening = "Avísame si"
            questions = [
                Question(id: "what", text: "¿Qué quieres que vigile?", blank: "qué pasa",
                         choices: [Choice("Salen entradas", "salen entradas para", symbol: "ticket"), Choice("Baja un precio", "baja el precio de", symbol: "tag"),
                                   Choice("Vuelve a haber", "vuelve a haber", symbol: "shippingbox"), Choice("Abren inscripciones", "abren las inscripciones de", symbol: "pencil.and.list.clipboard"),
                                   Choice("Cambia una fecha", "cambia la fecha de", symbol: "calendar"), Choice("Salen resultados", "salen los resultados de", symbol: "checkmark.seal")], isNeeded: true),
                Question(id: "of", text: "¿De qué se trata?", blank: "qué", choices: [], isNeeded: true, own: "Otra cosa"),
            ]
            let followed = known.topics.prefix(4).map { Choice($0, $0, symbol: "star", note: "Lo sigues") }
            let things = known.found.prefix(3).map { Choice($0, $0, symbol: "magnifyingglass", note: "Te lo busqué") }
                + known.things.prefix(3).map { Choice($0, $0.lowercasedFirst, symbol: "checklist", note: "Lo tienes en tus tareas") }
            for label in ["Salen entradas", "Cambia una fecha", "Salen resultados"] { kinds[label] = followed }
            for label in ["Baja un precio", "Vuelve a haber"] { kinds[label] = things }
            kinds["Abren inscripciones"] = []
        }
        current = questions.first { answers[$0.id] == nil }?.id
        // En qué ciudad vive ya lo sabe: no se pregunta, y se puede cambiar.
        if let city = known.city, let place = questions.first(where: { $0.id == "place" }), let choice = place.choices.first(where: { $0.said.hasSuffix(city) }) {
            answers["place"] = [choice]
            self.known.insert("place")
        }
    }

    private static func some(_ list: [(String, String?, String)], besides known: [String]) -> [Choice] {
        let have = known.map(AboutMe.fold)
        return list.filter { item in !have.contains { $0.contains(AboutMe.fold(item.0).replacingOccurrences(of: #"^una? "#, with: "", options: .regularExpression)) } }.map { Choice($0.0, $0.1, symbol: $0.2) }
    }

    private static func day(_ known: Known) -> Question {
        Question(id: "day", text: "¿Cuándo?", blank: "cuándo", mark: ",",
                 choices: [known.isEvening ? Choice("Esta noche", symbol: "moon.stars") : Choice("Hoy", symbol: "sun.max"), Choice("Mañana", symbol: "sunrise"), Choice("Este fin de semana", symbol: "calendar"),
                           Choice("Da lo mismo", isAny: true)], own: "Otro día", ownLead: .day)
    }

    /// Un trámite se puede hacer desde la casa. Comer, salir o que alguien venga a arreglar algo, no: ahí hace falta la ciudad.
    private static func place(_ city: String?, isInPerson: Bool = true) -> Question {
        var choices = [city.map(Choice.city) ?? .here]
        if !isInPerson { choices += [Choice("Por internet", symbol: "wifi"), Choice("Donde sea", isAny: true)] }
        return Question(id: "place", text: "¿Dónde?", blank: "dónde", mark: ",", choices: choices, own: "Otro lugar", ownLead: .place)
    }

    private static func gift(_ known: Known) -> (String, [Question], [String: Told]) {
        var people: [String: Told] = [:], choices: [Choice] = [], taken: Set<String> = []
        for next in known.birthdays.prefix(4) {
            let person = next.person, label = label(of: person), isNamed = label == person.name
            let said = !isNamed ? label.lowercasedFirst : person.relation.map { "mi \($0) \(person.name)" } ?? person.name
            guard taken.insert(AboutMe.fold(label)).inserted else { continue }
            if let relation = person.relation { taken.insert(AboutMe.fold("mi \(relation)")) }
            let isNear = next.days <= 45
            choices.append(Choice(label, said, symbol: "gift", note: isNear ? next.days == 0 ? "Cumple hoy" : next.days == 1 ? "Cumple mañana" : "Cumple en \(next.days) días" : nil))
            people[label] = Told(likes: person.likes.flatMap(liked), day: isNear && next.days > 0 ? Choice("Antes del \(dayAndMonth(next.date, known.calendar))", symbol: "calendar", note: dayNote) : nil)
        }
        for name in known.names.prefix(3).map(Handy.mine) where taken.insert(AboutMe.fold(name)).inserted { choices.append(person(name, symbol: "person")) }
        for (label, symbol) in [("Mi mamá", "heart"), ("Mi papá", "heart"), ("Mi pareja", "heart"), ("Un amigo o amiga", "person.2"), ("Un niño o niña", "teddybear"), ("Alguien del trabajo", "briefcase")]
        where choices.count < 8 && taken.insert(AboutMe.fold(label)).inserted { choices.append(Choice(label, symbol: symbol)) }
        return ("Búscame un regalo", [
            Question(id: "who", text: "¿Para quién es?", blank: "quién", lead: "para", choices: choices, isNeeded: true, own: "Otra persona", takesName: true),
            Question(id: "likes", text: "¿Qué le gusta?", blank: "qué le gusta", mark: ",", lead: "a quien le gusta",
                     choices: [Choice("El café", symbol: "cup.and.saucer"), Choice("La música", symbol: "music.note"), Choice("Cocinar", symbol: "frying.pan"), Choice("Leer", symbol: "book"), Choice("El deporte", symbol: "figure.run"),
                               Choice("La tecnología", symbol: "desktopcomputer"), Choice("La jardinería", symbol: "leaf"), Choice("Viajar", symbol: "airplane"), Choice("El arte", symbol: "paintpalette"), Choice("No sé", isAny: true)],
                     takesMany: true, own: "Otra cosa"),
            budget([1, 2, 4, 8], region: known.region),
            Question(id: "when", text: "¿Para cuándo?", blank: "cuándo", mark: ",", choices: [Choice("Para esta semana"), Choice("Para este mes"), Choice("Sin apuro", isAny: true)], own: "Otra fecha", ownLead: .deadline),
        ], people)
    }

    /// «Le gusta el café» → «el café».
    private static func liked(_ text: String) -> Choice? {
        let plain = text.trimmingCharacters(in: CharacterSet(charactersIn: " .")).replacingOccurrences(of: #"^(?:le|les) gustan? (?:mucho )?"#, with: "", options: [.regularExpression, .caseInsensitive])
        guard plain.count > 1 else { return nil }
        return Choice(plain.prefix(1).uppercased() + plain.dropFirst(), plain.lowercasedFirst, symbol: "heart", note: toldNote)
    }

    private static func dayAndMonth(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.day, .month], from: date)
        return "\(parts.day ?? 1) de \(Birthdays.monthName(parts.month ?? 1))"
    }

    /// «Ana» sigue siendo Ana en medio de la frase; «Mi mamá» pasa a «mi mamá».
    static func person(_ name: String, symbol: String? = nil, note: String? = nil) -> Choice {
        Choice(name, name.hasPrefix("Mi ") || name.hasPrefix("Mis ") ? name.lowercasedFirst : name, symbol: symbol, note: note)
    }

    /// Cómo se ofrece a una persona: «Ana», «Mi mamá».
    static func label(of person: Birthday) -> String {
        guard let relation = person.relation, AboutMe.fold(relation) == AboutMe.fold(person.name) else { return person.name }
        return "Mi \(person.name.lowercasedFirst)"
    }

    /// «Comprar una lavadora» → «Una lavadora». Lo del almacén no se compara ni se vigila.
    static func thing(in title: String) -> String? {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let verb = text.range(of: #"^(?:comprar(?:me|le)?|cotizar|conseguir|reponer|cambiar|renovar)\s+"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        // «Comprar toallas para el viaje»: lo que se busca son toallas.
        let said = text[verb.upperBound...].replacingOccurrences(of: #"\s+(?:para|antes|cuando|en|el|a las|hoy|mañana)\b.*$"#, with: "", options: .regularExpression)
        let plain = AboutMe.fold(said)
        guard (3...40).contains(said.count), plain.range(of: groceries, options: .regularExpression) == nil else { return nil }
        return said.prefix(1).uppercased() + said.dropFirst()
    }

    private static let groceries = #"\b(?:pan|leche|huevos?|queso|mantequilla|yogur\w*|frutas?|verduras?|paltas?|tomates?|papas?|cebollas?|carne|pollo|pescado|arroz|fideos|azucar|sal|aceite|cafe|te|agua|bebidas?|cervezas?|vino|hielo|jugos?|cereal\w*|galletas?|dulces|chocolate|comida|almuerzo|cena|desayuno|once|cosas|eso|supermercado|super|feria|confort|papel higienico|detergente|jabon|entradas?|pasajes?|remedios?|regalos?)\b"#

    // MARK: Cuánto

    /// Un monto redondo y corriente en cada moneda: lo que cuesta un regalo sencillo.
    private static let units: [String: Int] = ["CLP": 10_000, "COP": 50_000, "ARS": 20_000, "MXN": 250, "PEN": 50, "UYU": 500, "PYG": 100_000, "BOB": 100, "CRC": 10_000, "DOP": 1_000, "GTQ": 150, "HNL": 500, "NIO": 500]

    static func amounts(_ steps: [Int], region: String, isLimit: Bool = true) -> [Choice] {
        let locale = Locale(identifier: "es_\(region)"), code = locale.currency?.identifier ?? "USD", unit = units[code] ?? 25
        return steps.map { step in
            let text = Decimal(step * unit).formatted(.currency(code: code).precision(.fractionLength(0)).locale(locale)).replacingOccurrences(of: "\u{a0}", with: " ")
            return Choice(isLimit ? "Hasta \(text)" : text, text)
        }
    }

    private static func budget(_ steps: [Int], region: String) -> Question {
        Question(id: "budget", text: "¿Hasta cuánto?", blank: "cuánto", mark: ",", lead: "hasta", choices: amounts(steps, region: region) + [Choice("Da lo mismo", isAny: true)], own: "Otro monto")
    }

    // MARK: Cuando falta un dato

    /// Con qué contestar lo que Focus preguntó, sin escribir. Vacío: eso solo lo sabe la persona.
    static func replies(to question: String, known: Known) -> [Choice] {
        let text = AboutMe.fold(question)
        func asks(_ words: String) -> Bool { text.range(of: #"\b(?:"# + words + #")\b"#, options: .regularExpression) != nil }
        if asks("cuanto (?:quieres|puedes|piensas|te gustaria) gastar|presupuesto|hasta cuanto|monto") { return amounts([1, 2, 5, 10], region: known.region) + [Choice("Da lo mismo", "Da lo mismo", isAny: true)] }
        if asks("para quien|a quien") { return gift(known).1[0].choices }
        if asks("cuantas personas|para cuantos|cuantos (?:son|van)") { return ["Una", "Dos", "Cuatro", "Más de cuatro"].map { Choice($0, $0) } }
        if asks("edad|cuantos anos") { return ["Es un niño o niña", "Es adolescente", "Es una persona adulta", "Es una persona mayor"].map { Choice($0, $0) } }
        if asks("cuando|que (?:fechas?|dias?)") { return ["Hoy", "Mañana", "Este fin de semana", "La próxima semana", "Me da lo mismo"].map { Choice($0, $0) } }
        if asks("comuna|ciudad|sector|zona|donde|que lugar") {
            return [known.city.map(Choice.city) ?? .here] + (asks("internet|online|tienda|comprar(?:lo|la)?") ? [Choice("Por internet", "Por internet", symbol: "wifi")] : []) + [Choice("Donde sea", "Donde sea")]
        }
        if asks("marca|modelo|talla|color") { return [Choice("Cualquiera sirve", "Cualquiera sirve")] }
        return []
    }
}

extension String {
    /// Para seguir una frase: «Mi mamá» → «mi mamá».
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
