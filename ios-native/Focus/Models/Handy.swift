import Foundation

/// Lo que Focus le lleva a la persona en el día a día: dónde dejó algo, dónde quedó el auto, qué falta comprar y quién le debe (pedido del
/// dueño, 01-01-2027). Vive solo en este iPhone: ni se sincroniza ni le llega al asistente.
struct HandyBook: Codable, Equatable {
    /// «Las llaves», «en el cajón de la entrada».
    struct Thing: Codable, Equatable, Identifiable {
        var id = UUID()
        var name: String
        var place: String
        var at: Date
    }

    struct Car: Codable, Equatable {
        /// Sin punto, solo se sabe lo que dijo: «en el taller».
        var latitude: Double?
        var longitude: Double?
        var address: String?
        /// «Piso −2», «E14».
        var note: String?
        var at: Date
        var hasPoint: Bool { latitude != nil && longitude != nil }
    }

    struct Item: Codable, Equatable, Identifiable {
        var id = UUID()
        var name: String
        /// «2 kilos».
        var amount: String?
        /// Ya está en el carro.
        var isTaken = false
        var at: Date
        var aisle: Aisle { Aisle(of: name) }
    }

    struct Loan: Codable, Equatable, Identifiable {
        var id = UUID()
        var who: String
        /// «$10.000», «un libro».
        var what: String
        /// Lo debe la persona.
        var isMine = false
        var at: Date
    }

    /// Lo que siempre lleva a algo: «Natación», toalla y lentes.
    struct Kit: Codable, Equatable, Identifiable {
        var id = UUID()
        var what: String
        var things: [String]
        var at: Date
    }

    /// Lo que quiere decirle o entregarle a alguien cuando se vean.
    struct Mention: Codable, Equatable, Identifiable {
        var id = UUID()
        var who: String
        /// «Devolverle el libro».
        var what: String
        var at: Date
    }

    /// Las horas que le mandó a alguien, hasta que esa persona elija.
    struct Meeting: Codable, Equatable, Identifiable {
        var id = UUID()
        var who: String
        /// «Tomar un café».
        var plan: String
        var slots: [Date]
        var at: Date
        /// Para cuándo lo pidió, y las que ya le mostró: «Otras horas» trae otras de verdad.
        var when: Meetup.When?
        var shown: [Date]?
    }

    struct Expiry: Codable, Equatable, Identifiable {
        var id = UUID()
        var what: String
        var day: Date
        /// Dijo solo el mes.
        var isMonth: Bool?
        /// El recordatorio que quedó en la agenda.
        var event: UUID?
        var at: Date
    }

    var things: [Thing] = []
    var car: Car?
    var items: [Item] = []
    /// Cuántas veces compró cada cosa, para «Lo de siempre».
    var bought: [String: Int] = [:]
    var loans: [Loan] = []
    var kits: [Kit] = []
    var mentions: [Mention] = []
    var meetings: [Meeting] = []
    var expiries: [Expiry] = []

    /// Con esto basta para una vida ordenada, y la página sigue leyéndose.
    static let limit = 80

    init() {}
    /// Lo que una versión no conoce no puede borrar el resto.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        things = try box.decodeIfPresent([Thing].self, forKey: .things) ?? []
        car = try box.decodeIfPresent(Car.self, forKey: .car)
        items = try box.decodeIfPresent([Item].self, forKey: .items) ?? []
        bought = try box.decodeIfPresent([String: Int].self, forKey: .bought) ?? [:]
        loans = try box.decodeIfPresent([Loan].self, forKey: .loans) ?? []
        kits = try box.decodeIfPresent([Kit].self, forKey: .kits) ?? []
        mentions = try box.decodeIfPresent([Mention].self, forKey: .mentions) ?? []
        meetings = try box.decodeIfPresent([Meeting].self, forKey: .meetings) ?? []
        expiries = try box.decodeIfPresent([Expiry].self, forKey: .expiries) ?? []
    }

    var isEmpty: Bool { self == HandyBook() }

    // MARK: Dónde lo dejé

    /// Lo mismo dicho otra vez es que cambió de lugar.
    mutating func keep(_ thing: Thing) {
        things.removeAll { Handy.isSame($0.name, thing.name) }
        things.insert(thing, at: 0)
        things = Array(things.prefix(Self.limit))
    }

    /// Lo que mejor calza con lo que preguntó. Con dos igual de parecidas, las dos.
    func things(like asked: String) -> [Thing] {
        let words = Handy.words(asked)
        guard !words.isEmpty else { return [] }
        if let same = things.first(where: { Handy.isSame($0.name, asked) }) { return [same] }
        // «Las llaves» encuentra «las llaves del auto»; «las llaves de la casa», no.
        return things.filter { thing in
            let has = Handy.words(thing.name)
            return words.isSubset(of: has) || has.isSubset(of: words)
        }
    }

    // MARK: Compras

    /// Lo que falta, por pasillo. Lo frío al final, para que llegue frío.
    var aisles: [(aisle: Aisle, items: [Item])] {
        Aisle.allCases.compactMap { aisle in
            let here = items.filter { !$0.isTaken && $0.aisle == aisle }
            return here.isEmpty ? nil : (aisle, here)
        }
    }

    /// Lo que ya estaba no se repite: si trae cantidad, vale la nueva. Devuelve cuántas se sumaron.
    @discardableResult
    mutating func add(_ new: [(name: String, amount: String?)], at now: Date) -> Int {
        var added = 0
        for item in new.prefix(40) {
            if let index = items.firstIndex(where: { Handy.isSame($0.name, item.name) }) {
                if let amount = item.amount { items[index].amount = amount }
                if items[index].isTaken { items[index].isTaken = false; added += 1 }
            } else if items.count < Self.limit {
                items.append(Item(name: item.name, amount: item.amount, at: now))
                added += 1
            }
        }
        return added
    }

    /// Terminó de comprar: lo del carro se va, y cuenta para «Lo de siempre».
    mutating func checkOut() {
        for item in items where item.isTaken { bought[item.name, default: 0] += 1 }
        items.removeAll(where: \.isTaken)
        // Lo que compró una vez hace meses no desplaza a lo de siempre.
        if bought.count > 120 { bought = Dictionary(uniqueKeysWithValues: bought.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(80).map { ($0.key, $0.value) }) }
    }

    /// Lo que compra seguido y no está en la lista.
    func usual(_ count: Int = 6) -> [String] {
        bought.filter { entry in entry.value > 1 && !items.contains { Handy.isSame($0.name, entry.key) } }
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(count).map(\.key)
    }

    // MARK: Lo que le deben

    /// Lo que le debe esa persona (`isMine`: lo que le debe a ella). Sin nombre, todo.
    func loans(of who: String?, isMine: Bool) -> [Loan] {
        loans.filter { loan in
            guard loan.isMine == isMine else { return false }
            guard let who else { return true }
            let asked = Handy.words(who), has = Handy.words(loan.who)
            return !asked.isEmpty && (asked.isSubset(of: has) || has.isSubset(of: asked))
        }
    }

    // MARK: Qué llevar

    /// Lo que se agrega a algo que ya estaba se suma: «para natación también llevo gorro».
    mutating func pack(_ what: String, _ things: [String], at now: Date) {
        if let index = kits.firstIndex(where: { Handy.isSame($0.what, what) }) {
            kits[index].things += things.filter { thing in !kits[index].things.contains { Handy.isSame($0, thing) } }
        } else {
            kits.insert(Kit(what: what, things: things, at: now), at: 0)
            kits = Array(kits.prefix(Self.limit))
        }
    }

    /// Lo que lleva a una actividad, por las palabras de su nombre: «Clase de natación» es natación.
    func carried(to title: String) -> [String] {
        let words = Handy.words(title)
        return kits.filter { kit in
            let wanted = Handy.words(kit.what)
            return !wanted.isEmpty && wanted.isSubset(of: words)
        }.flatMap(\.things).reduce(into: [String]()) { all, thing in if !all.contains(where: { Handy.isSame($0, thing) }) { all.append(thing) } }
    }

    // MARK: Cuando se vean

    /// Lo que tiene pendiente con alguien.
    func mentions(for who: String) -> [Mention] {
        let asked = Handy.words(who)
        return mentions.filter { mention in
            let has = Handy.words(mention.who)
            return !asked.isEmpty && (asked.isSubset(of: has) || has.isSubset(of: asked))
        }
    }

    /// Lo que tiene pendiente con quien nombra esa actividad: «Café con Ana».
    func mentions(in title: String) -> [Mention] {
        let words = Handy.words(title)
        return mentions.filter { mention in
            let named = Handy.words(mention.who)
            return !named.isEmpty && named.isSubset(of: words)
        }
    }

    /// Con quién tiene algo pendiente, lo último primero.
    var mentioned: [String] { Self.once(mentions.map(\.who)) }

    /// De quién hay algo anotado, lo último primero: al anotar otra cosa, se ofrecen.
    var people: [String] {
        let all = mentions.map { ($0.who, $0.at) } + loans.map { ($0.who, $0.at) } + meetings.map { ($0.who, $0.at) }
        return Self.once(all.sorted { $0.1 > $1.1 }.map(\.0))
    }

    private static func once(_ names: [String]) -> [String] {
        names.reduce(into: [String]()) { all, name in if !all.contains(where: { Handy.isSame($0, name) }) { all.append(name) } }
    }

    // MARK: Lo que Focus agrega a una actividad

    /// «Lleva toalla y lentes», «Con Ana: devolverle el libro». Se lee en la agenda y en su aviso.
    struct Companion: Equatable, Identifiable {
        let text: String
        let symbol: String
        /// Sirve antes de salir, no al llegar.
        var isToTake = false
        var id: String { text }
    }

    /// Solo si de verdad va: «Pagar natación» no necesita toalla, y «Regalo para Ana» no es verla.
    func companions(to title: String, isReminder: Bool = false) -> [Companion] {
        guard !(kits.isEmpty && mentions.isEmpty) else { return [] }
        var all: [Companion] = []
        let isChore = Self.isChore(title), things = isChore || isReminder && !kits.contains(where: { Handy.isSame($0.what, title) }) ? [] : carried(to: title)
        if !things.isEmpty { all.append(Companion(text: "Lleva \(Handy.and(things.map(Handy.lower)))", symbol: "bag", isToTake: true)) }
        // «Buscar a Ana» es verla; «Llamar a Ana», no. En un recordatorio, solo si dice que se ven: «Ver a Ana».
        guard !isChore || Self.isPickUp(title) else { return all }
        let theirs = mentions(in: isReminder ? Handy.people(in: title).joined(separator: ", ") : title)
        for who in theirs.map(\.who).reduce(into: [String](), { names, name in if !names.contains(where: { Handy.isSame($0, name) }) { names.append(name) } }) {
            let what = theirs.filter { Handy.isSame($0.who, who) }.map { Handy.lower($0.what) }
            all.append(Companion(text: "Con \(Handy.inside(who)): \(Handy.and(what))", symbol: "quote.bubble"))
        }
        return all
    }

    /// Algo que se hace por esa actividad o por esa persona, y no estar ahí.
    static func isChore(_ title: String) -> Bool {
        AboutMe.fold(title).range(of: #"^(?:(?:ir|pasar) a )?(?:pagar|comprar|inscribir\w*|anotar\w*|llamar|escribir\w*|cancelar|renovar|buscar|agendar|reservar|pedir|cotizar|mandar|enviar|responder|avisar\w*|regalo|cumpleanos)\b"#, options: .regularExpression) != nil
    }

    private static func isPickUp(_ title: String) -> Bool {
        AboutMe.fold(title).range(of: #"^(?:(?:ir|pasar) a )?buscar a\b"#, options: .regularExpression) != nil
    }

    // MARK: Lo que vence

    func expiries(like asked: String) -> [Expiry] {
        let words = Handy.words(asked)
        guard !words.isEmpty else { return [] }
        if let same = expiries.first(where: { Handy.isSame($0.what, asked) }) { return [same] }
        return expiries.filter { expiry in
            let has = Handy.words(expiry.what)
            return words.isSubset(of: has) || has.isSubset(of: words)
        }
    }
}

// MARK: - Cómo se dice

enum Handy {
    /// Las páginas de «Ayudas».
    enum Page: String, Hashable, CaseIterable, Identifiable {
        case things, shopping, kits, expiries
        case loans, split, meet, mentions
        case car, spare
        var id: String { rawValue }

        /// Por dónde se buscan: diez seguidas no se leen.
        static let groups: [(title: String, pages: [Page])] = [
            ("Tus cosas", [.things, .shopping, .kits, .expiries]), ("Con otros", [.loans, .split, .meet, .mentions]), ("Ahora mismo", [.car, .spare]),
        ]

        var title: String {
            switch self {
            case .things: return "¿Dónde lo dejé?"
            case .car: return "Volver al auto"
            case .shopping: return "Compras"
            case .loans: return "Lo que te deben"
            case .spare: return "Tengo un rato"
            case .expiries: return "Lo que vence"
            case .split: return "Dividir la cuenta"
            case .meet: return "¿Cuándo nos vemos?"
            case .mentions: return "Cuando vea a…"
            case .kits: return "Qué llevar"
            }
        }
        var symbol: String {
            switch self {
            case .things: return "key"
            case .car: return "car"
            case .shopping: return "cart"
            case .loans: return "arrow.left.arrow.right"
            case .spare: return "hourglass"
            case .expiries: return "calendar.badge.exclamationmark"
            case .split: return "divide"
            case .meet: return "person.2"
            case .mentions: return "quote.bubble"
            case .kits: return "bag"
            }
        }
        /// Para qué sirve, mientras no hay nada.
        var use: String {
            switch self {
            case .things: return "Dime dónde guardas algo y te lo recuerdo."
            case .car: return "Guardo dónde estacionaste y te llevo."
            case .shopping: return "Tu lista, ordenada por pasillo."
            case .loans: return "Lo anoto y te dejo listo el mensaje."
            case .spare: return "Qué alcanzas a hacer ahora."
            case .expiries: return "Te aviso con tiempo para renovarlo."
            case .split: return "Cuánto pone cada uno, con propina."
            case .meet: return "Busco tres horas y te dejo el mensaje."
            case .mentions: return "Te recuerdo qué decirle o devolverle."
            case .kits: return "Te lo digo antes de cada actividad."
            }
        }
    }

    private static let filler: Set<String> = ["el", "la", "los", "las", "lo", "mi", "mis", "tu", "tus", "su", "sus", "un", "una", "unos", "unas", "de", "del", "al", "a", "que", "y", "en", "con", "para", "ese", "esa", "este", "esta"]

    /// Las palabras que dicen qué es, en singular: «mis llaves» y «la llave» son lo mismo.
    static func words(_ text: String) -> Set<String> {
        Set(AboutMe.fold(text).split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !filler.contains($0) }.map(single))
    }

    static func isSame(_ one: String, _ other: String) -> Bool {
        let first = words(one)
        return !first.isEmpty && first == words(other)
    }

    /// «Tomates» → «tomate», «limones» → «limon», «lápices» → «lapiz».
    static func single(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s") else { return word }
        if word.hasSuffix("ces") { return word.dropLast(3) + "z" }
        if word.hasSuffix("es"), let before = word.dropLast(2).last, "lnrdj".contains(before) { return String(word.dropLast(2)) }
        return String(word.dropLast())
    }

    /// «Mis llaves» → «tus llaves»: lo suyo, dicho por Focus.
    static func yours(_ text: String) -> String {
        let words = text.split(separator: " ", omittingEmptySubsequences: true).map { word -> String in
            switch word.lowercased() {
            case "mi": return "tu"
            case "mis": return "tus"
            case "mío": return "tuyo"
            case "mía": return "tuya"
            case "conmigo": return "contigo"
            default: return String(word)
            }
        }
        return words.joined(separator: " ")
    }

    /// «las llaves» → «Las llaves».
    static func title(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    /// Al revés que `yours`: «Tu mamá», dicho por la persona, es «Mi mamá».
    static func mine(_ name: String) -> String {
        for (yours, mine) in [("tu ", "Mi "), ("tus ", "Mis ")] where name.lowercased().hasPrefix(yours) { return mine + name.dropFirst(yours.count) }
        return name
    }

    /// «Las llaves» → «las llaves», en medio de una frase. «Ana» sigue siendo Ana.
    static func inside(_ text: String) -> String {
        guard let first = text.split(separator: " ").first.map({ AboutMe.fold(String($0)) }) else { return text }
        let isName = !filler.contains(first) && !["sobre", "dentro", "adentro", "debajo", "abajo", "encima", "arriba", "detras", "atras", "frente", "junto", "entre", "donde", "afuera", "don", "dona", "unos", "unas"].contains(first)
        return isName ? text : text.prefix(1).lowercased() + text.dropFirst()
    }

    /// «Devolverle el libro» → «devolverle el libro»; «PDF del contrato» se queda.
    static func lower(_ text: String) -> String { text.dropFirst().first?.isUppercase == true ? text : text.prefix(1).lowercased() + text.dropFirst() }

    /// A quién nombra una actividad: «Café con Ana», «Ver a Diego y Pía», «Cena con mi mamá». «Ir a Valparaíso» no nombra a nadie.
    static func people(in title: String) -> [String] {
        let person = #"(?:(?:mi|mis) \p{Ll}+|\p{Lu}\p{Ll}+(?: \p{Lu}\p{Ll}+)?)"#
        guard let regex = try? NSRegularExpression(pattern: "(?:\\b(?i:con|ver a|visitar a|buscar a)) (\(person)(?:(?:, | y | e )\(person))*)"),
              let match = regex.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)), let range = Range(match.range(at: 1), in: title) else { return [] }
        return names(String(title[range]))
    }

    /// «Ana, Diego y mi mamá» → los tres.
    static func names(_ said: String) -> [String] {
        said.components(separatedBy: ",").flatMap { $0.replacingOccurrences(of: " e ", with: " y ").components(separatedBy: " y ") }
            .map { $0.trimmingCharacters(in: .whitespaces) }.map { $0.hasPrefix("y ") ? String($0.dropFirst(2)) : $0 }.filter { !$0.isEmpty }
    }

    /// Dónde quedó el auto, dicho: «Piso −2» → «en el piso −2»; «E14» → «en E14».
    static func at(_ note: String) -> String {
        if note.hasPrefix("Piso") { return "en el piso" + note.dropFirst(4) }
        return inside(note) != note || ["a ", "en "].contains(where: { note.lowercased().hasPrefix($0) }) ? note.prefix(1).lowercased() + note.dropFirst() : "en \(note)"
    }

    /// «Están», no «está».
    static func isMany(_ text: String) -> Bool {
        let words = AboutMe.fold(text).split(separator: " ")
        guard let first = words.first else { return false }
        return ["los", "las", "mis", "tus", "sus", "unos", "unas", "dos", "tres", "cuatro", "cinco"].contains(first) || words.count == 1 && first.count > 3 && first.hasSuffix("s")
    }

    /// «Leche, pan, tomates y 3 más».
    static func list(_ names: [String], limit: Int = 4) -> String {
        let shown = names.count > limit + 1 ? Array(names.prefix(limit)) : names, rest = names.count - shown.count
        return and(shown.map { $0.count > 1 && $0 == $0.uppercased() ? $0 : $0.prefix(1).lowercased() + $0.dropFirst() } + (rest > 0 ? ["\(rest) más"] : []))
    }

    static func and(_ parts: [String]) -> String {
        guard let last = parts.last, parts.count > 1 else { return parts.first ?? "" }
        // «Pan e hilo», no «pan y hilo».
        let first = AboutMe.fold(last), joins = first.hasPrefix("i") || first.hasPrefix("hi") && !first.hasPrefix("hie") ? "e" : "y"
        return parts.dropLast().joined(separator: ", ") + " \(joins) " + last
    }

    /// Lo que dijo que le pagaron o devolvieron es eso que estaba anotado.
    static func isSame(loan what: String, said: String) -> Bool {
        if AboutMe.fold(said).range(of: #"^(?:la |el |toda la |todo el )?(?:plata|dinero|deuda)$"#, options: .regularExpression) != nil { return isMoney(what.components(separatedBy: " por ").first ?? what) }
        let digits = said.filter(\.isNumber)
        if !digits.isEmpty || money(said, region: "CL") != nil { return owed(said, region: ErrandMaker.Known().region).filter(\.isNumber) == what.filter(\.isNumber) }
        return !words(said).isDisjoint(with: words(what))
    }

    /// «Hace 20 minutos», «ayer a las 18:10», «el lunes 4».
    static func ago(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 2 { return "recién" }
        if minutes < 60 { return "hace \(minutes) minutos" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if days == 0 { return minutes < 120 ? "hace una hora" : "hace \(minutes / 60) horas" }
        if days == 1 { return "ayer" }
        if days < 30 { return "hace \(days) días" }
        let months = calendar.dateComponents([.month], from: date, to: now).month ?? 1
        if months < 12 { return months < 2 ? "hace un mes" : "hace \(months) meses" }
        return months < 24 ? "hace un año" : "hace \(months / 12) años"
    }

    // MARK: Plata

    /// «5000», «5 mil», «5 lucas», «$5.000» → «$5.000», como se escribe donde vive. `nil`: no es plata. `isOwed`: «me debe 50» son 50 pesos.
    static func money(_ said: String, region: String, isOwed: Bool = false) -> String? {
        sum(said, region: region, isOwed: isOwed).map { price($0.value, region: region, code: $0.code) }
    }

    /// Cuánto es, y en qué moneda: «10 lucas», «$5.000», «20 dólares».
    static func sum(_ said: String, region: String, isOwed: Bool = false) -> (value: Double, code: String)? {
        let text = AboutMe.fold(said).trimmingCharacters(in: .whitespaces)
        let pattern = #"^(?:us)?\$? ?(\d{1,3}(?:[.,]\d{3})+|\d+(?:[.,]\d{1,2})?|un|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|quince|veinte|treinta|cincuenta|cien)?(?: ?(mil|lucas?|palos?|millon(?:es)?))?(?: (?:de )?(pesos|dolares|euros|soles|bolivianos|quetzales))?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        func part(_ group: Int) -> String? { Range(match.range(at: group), in: text).map { String(text[$0]) } }
        let scale = part(2), coin = part(3), hasSign = text.contains("$")
        let names = ["un": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "nueve": 9, "diez": 10, "quince": 15, "veinte": 20, "treinta": 30, "cincuenta": 50, "cien": 100]
        guard let digits = part(1) ?? (scale != nil ? "un" : nil) else { return nil }
        // «Un libro» no es plata, y «una» tampoco.
        guard scale != nil || coin != nil || hasSign || Double(digits.filter(\.isNumber)) ?? 0 >= (isOwed ? 1 : 100) else { return nil }
        let isGrouped = digits.range(of: #"^\d{1,3}(?:[.,]\d{3})+$"#, options: .regularExpression) != nil
        let number = names[digits].map(Double.init) ?? Double(isGrouped ? digits.filter(\.isNumber) : digits.replacingOccurrences(of: ",", with: ".")) ?? 0
        let times: Double = scale.map { $0.hasPrefix("mil") && !$0.hasPrefix("millon") || $0.hasPrefix("luca") ? 1_000 : 1_000_000 } ?? 1
        let locale = Locale(identifier: "es_\(region)")
        let code = coin == "dolares" || text.hasPrefix("us$") ? "USD" : coin == "euros" ? "EUR" : locale.currency?.identifier ?? "USD"
        return (number * times, code)
    }

    static func price(_ value: Double, region: String, code: String? = nil) -> String {
        // «48.000 más 10 %» da 52.800,00000000001: sin redondear salía con centavos.
        let locale = Locale(identifier: "es_\(region)"), value = (value * 100).rounded() / 100
        return value.formatted(.currency(code: code ?? locale.currency?.identifier ?? "USD").precision(.fractionLength(value == value.rounded() ? 0 : 2)).locale(locale)).replacingOccurrences(of: "\u{a0}", with: " ")
    }

    /// Lo que se debe, como se lee: «5 lucas por el almuerzo» → «$5.000 por el almuerzo».
    static func owed(_ said: String, region: String) -> String {
        let text = said.trimmingCharacters(in: .whitespaces)
        if let all = money(text, region: region, isOwed: true) { return all }
        for (index, letter) in text.enumerated() where letter == " " {
            let start = text.index(text.startIndex, offsetBy: index), rest = String(text[text.index(after: start)...])
            if ["por ", "de ", "del "].contains(where: { rest.lowercased().hasPrefix($0) }), let sum = money(String(text[..<start]), region: region, isOwed: true) { return "\(sum) \(rest)" }
        }
        return yours(text)
    }

    static func isMoney(_ what: String) -> Bool { what.contains(where: \.isNumber) && what.contains { "$€£".contains($0) } || ["plata", "dinero", "la plata", "el dinero"].contains(AboutMe.fold(what)) }

    /// «Lo», «la», «los», «las»: cómo se nombra después de haberlo dicho.
    static func it(_ what: String) -> String {
        let words = AboutMe.fold(what).split(separator: " ").map(String.init)
        guard let first = words.first else { return "lo" }
        if isMoney(what) { return what.contains(where: \.isNumber) ? "los" : first == "dinero" || first == "el" ? "lo" : "la" }
        let noun = words.count > 1 ? words[1] : first
        let isMany = ["los", "las", "unos", "unas", "mis", "tus", "sus", "dos", "tres", "cuatro", "cinco"].contains(first) || words.count == 1 && first.hasSuffix("s")
        let isHer = ["la", "las", "una", "unas"].contains(first) || !["el", "los", "un", "unos", "lo"].contains(first) && (noun.hasSuffix("a") || noun.hasSuffix("as") || noun.hasSuffix("llave") || noun.hasSuffix("llaves"))
        return (isHer ? "la" : "lo") + (isMany ? "s" : "")
    }

    /// El mensaje para quien le debe. Sin reproche: cualquiera se olvida.
    static func reminder(for loan: HandyBook.Loan, now: Date, calendar: Calendar = .current) -> String {
        let name = loan.who.split(separator: " ").first.map(String.init) ?? loan.who
        let hello = name.first?.isUppercase == true ? "Hola, \(name)" : "Hola"
        let it = it(loan.what), sum = loan.what.components(separatedBy: " por ").first ?? loan.what
        if !isMoney(sum) { return "\(hello), ¿cómo estás? Te escribo por \(theirs(loan.what)) que te presté. ¿Cuándo me \(it) puedes devolver? ¡Gracias!" }
        // «$5.000 por el almuerzo» → «los $5.000 del almuerzo».
        let why = loan.what.dropFirst(sum.count + 5), rest = why.isEmpty ? " que te presté" : why.lowercased().hasPrefix("el ") ? " del \(why.dropFirst(3))" : " de \(why)"
        let whole = sum.contains(where: \.isNumber) || ["plata", "dinero"].contains(sum) ? "\(article(sum)) \(sum)" : sum
        return "\(hello), ¿cómo estás? Te escribo por \(whole)\(rest). ¿Me \(it) transfieres cuando puedas? ¡Gracias!"
    }

    private static func article(_ what: String) -> String { ["lo": "el", "la": "la", "los": "los", "las": "las"][it(what)] ?? "el" }

    /// «Un libro» → «el libro»; «tu chaqueta» → «la chaqueta», que es como se le dice a quien la tiene.
    static func theirs(_ what: String) -> String {
        guard let first = what.split(separator: " ").first, ["un", "una", "unos", "unas", "tu", "tus"].contains(first.lowercased()) else { return what }
        return article(what) + what.dropFirst(first.count)
    }
}

// MARK: - Por pasillo

/// Dónde está cada cosa en el supermercado, en el orden en que conviene ir: lo frío al final.
enum Aisle: String, CaseIterable, Identifiable {
    case produce, bakery, pantry, drinks, cleaning, hygiene, pets, other, meat, dairy, frozen
    var id: String { rawValue }

    var name: String {
        switch self {
        case .produce: return "Frutas y verduras"
        case .bakery: return "Panadería"
        case .pantry: return "Despensa"
        case .drinks: return "Bebidas"
        case .cleaning: return "Limpieza"
        case .hygiene: return "Cuidado personal"
        case .pets: return "Mascotas"
        case .other: return "Otros"
        case .meat: return "Carnes y pescados"
        case .dairy: return "Lácteos y huevos"
        case .frozen: return "Congelados"
        }
    }

    /// Primero lo que lleva dos palabras: «papel higiénico» no está con los cuadernos ni «pan rallado» con el pan.
    private static let phrases: [(String, Aisle)] = [
        ("papel higienico", .hygiene), ("pasta de dientes", .hygiene), ("pasta dental", .hygiene), ("cepillo de dientes", .hygiene), ("toalla higienica", .hygiene), ("toalla humeda", .hygiene),
        ("papel absorbente", .cleaning), ("papel de cocina", .cleaning), ("toalla de papel", .cleaning), ("toalla nova", .cleaning), ("papel aluminio", .cleaning), ("bolsa de basura", .cleaning), ("film plastico", .cleaning),
        ("comida de perro", .pets), ("comida de gato", .pets), ("comida para perro", .pets), ("comida para gato", .pets), ("arena de gato", .pets), ("arena para gato", .pets),
        ("papa frita", .pantry), ("pan rallado", .pantry), ("salsa de tomate", .pantry), ("pure de tomate", .pantry), ("crema de mani", .pantry), ("mantequilla de mani", .pantry), ("leche condensada", .pantry),
        ("leche evaporada", .pantry), ("leche en polvo", .pantry), ("sal de mar", .pantry), ("agua oxigenada", .hygiene), ("crema dental", .hygiene), ("crema de manos", .hygiene), ("crema de afeitar", .hygiene), ("jabon de loza", .cleaning),
        ("pizza congelada", .frozen), ("verdura congelada", .frozen), ("fruta congelada", .frozen), ("papa prefrita", .frozen), ("torta helada", .frozen), ("aji de color", .pantry), ("pimienta negra", .pantry),
        ("frijol verde", .produce), ("poroto verde", .produce), ("poroto granado", .produce), ("leche de coco", .pantry), ("aceite de oliva", .pantry), ("vino blanco", .drinks), ("vino tinto", .drinks), ("huevo de chocolate", .pantry),
        ("salsa de soya", .pantry), ("te verde", .pantry), ("masa de pizza", .dairy), ("masa de empanada", .dairy), ("queso crema", .dairy), ("dulce de leche", .pantry), ("pan de molde", .bakery), ("pan de pascua", .bakery),
    ]

    private static let heads: [Aisle: Set<String>] = [
        .produce: words("""
        fruta verdura tomate lechuga palta aguacate cebolla cebollin ajo papa patata camote batata boniato zanahoria zapallo calabaza calabacin zapallito berenjena pepino pimenton pimiento morron aji chile choclo elote \
        maiz espinaca acelga apio brocoli coliflor repollo col betarraga remolacha beterraga rabano champinon hongo seta esparrago alcachofa arveja haba poroto_verde ejote perejil cilantro albahaca menta romero ciboulette \
        manzana platano banana banano naranja mandarina limon lima pomelo toronja pera durazno melocoton nectarin nectarina damasco ciruela uva frutilla fresa arandano frambuesa mora cereza sandia melon pina anana kiwi mango \
        papaya chirimoya maracuya higo tuna granada coco jengibre rucula berro puerro poro nopal jicama yuca mandioca ensalada
        """),
        .bakery: words("pan marraqueta hallulla baguette bollo bolillo tortilla pita croissant medialuna queque bizcocho torta pastel empanada dona berlin facturas molde dobladita ciabatta focaccia"),
        .pantry: words("""
        arroz fideo fideos pasta tallarin espagueti spaghetti lasana harina azucar sal aceite vinagre atun sardina lenteja garbanzo poroto frijol avena cereal granola galleta chocolate dulce caramelo miel mermelada manjar \
        cafe te mate yerba infusion salsa mayonesa ketchup mostaza sopa caldo pimienta oregano comino canela curry condimento especia levadura polvos gelatina flan nuez almendra mani pasa pistacho cajuela \
        snack cabritas palomitas papitas nachos tortillas quinoa cuscus couscous semola maicena conserva aceituna endulzante stevia cacao cocoa soya tofu barrita barra chicle alfajor picadillo
        """),
        .drinks: words("agua jugo zumo bebida gaseosa refresco soda cerveza vino pisco ron whisky vodka gin tequila champana espumante energetica isotonica tonica cola limonada nectar hielo"),
        .cleaning: words("""
        detergente suavizante cloro lejia lavaloza lavalozas lavavajilla lavavajillas limpiavidrios limpiador desinfectante esponja pano trapero escoba pala basurero bolsa servilleta ampolleta bombilla pila fosforo vela \
        encendedor insecticida desodorante_ambiental lustramuebles guante balde antigrasa quitamanchas
        """),
        .hygiene: words("""
        shampoo champu acondicionador balsamo jabon desodorante afeitadora rasuradora maquinilla toallita panal panuelo pañal cotonito hisopo algodon colonia perfume bloqueador protector enjuague hilo curita crema_corporal \
        tampon cepillo peineta esmalte maquillaje talco gel
        """),
        .pets: words("croqueta alpiste antipulgas arenero"),
        .meat: words("""
        carne pollo pavo cerdo chancho vacuno res cordero pescado salmon merluza reineta atun_fresco camaron marisco choro almeja pulpo calamar jamon salame tocino longaniza chorizo salchicha vienesa hamburguesa bistec lomo \
        filete posta costillar molida pechuga trutro muslo ala cecina mortadela pate chuleta albondiga asado entrana
        """),
        .dairy: words("leche huevo queso quesillo yogur yogurt yoghurt mantequilla margarina crema kefir ricotta mozzarella parmesano requeson nata leche_vegetal postre"),
        .frozen: words("helado congelado nuggets paleta"),
    ]
    private static func words(_ list: String) -> Set<String> { Set(list.split(whereSeparator: \.isWhitespace).map { Handy.single(String($0)) }) }

    init(of name: String) {
        let all = AboutMe.fold(name).split { !$0.isLetter }.map { Handy.single(String($0)) }
        // Lo que es va adelante: «jugo de naranja» es jugo, «pan con queso» es pan. Después, cualquier palabra que se conozca.
        self = Self.phrase(in: all) ?? all.lazy.compactMap(Self.of).first ?? .other
    }

    static func phrase(in words: [String]) -> Aisle? {
        let text = " " + words.joined(separator: " ") + " "
        return phrases.first { text.contains(" \($0.0) ") }?.1
    }

    /// Una palabra sola, en singular.
    static func of(word: String) -> Aisle? { allCases.first { heads[$0]?.contains(word) == true } }
}

/// Lo que se dice para comprar, separado: «leche, 2 kilos de tomates y pan» son tres cosas.
enum ShoppingWords {
    private static let units = "kilos?|kg|gramos?|gr|g|litros?|lts?|ml|cc|docenas?|paquetes?|bolsas?|cajas?|latas?|botellas?|frascos?|unidades|rollos?|barras?|potes?|sobres?|mallas?|atados?|cabezas?|bandejas?|packs?|tarros?|cuartos?|libras?|lb|onzas?"
    private static let numbers = #"\d+(?:[.,/]\d+)?|un|una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|doce|media|medio|un par de"#

    static func items(in text: String) -> [(name: String, amount: String?)] {
        text.components(separatedBy: CharacterSet(charactersIn: ",;\n•"))
            .flatMap { part -> [String] in
                // «Pan y queso» son dos; «sal y pimienta» también. «Mac y queso», ni modo.
                part.replacingOccurrences(of: #"\s+(?:y|e|más|mas)\s+"#, with: "\n", options: [.regularExpression, .caseInsensitive]).components(separatedBy: "\n")
            }
            .flatMap(apart)
            .compactMap(item)
    }

    /// Lo que va con su sabor detrás: «yogur frutilla» es una cosa.
    private static let flavored = Set("jugo yogur yogurt helado galleta te salsa sopa caldo agua bebida pizza gelatina flan nectar queque torta empanada mermelada cereal barrita chicle crema comida pate hamburguesa aceite vinagre shampoo jabon queso papa".split(separator: " ").map(String.init))

    /// El dictado no siempre escribe las comas: «leche pan queso» son tres cosas, porque cada una está en otro pasillo.
    private static func apart(_ said: String) -> [String] {
        let words = said.split(whereSeparator: \.isWhitespace).map(String.init), plain = words.map { Handy.single(AboutMe.fold($0)) }
        guard words.count > 1, Aisle.phrase(in: plain) == nil, !plain.contains(where: { ["de", "del", "con", "sin", "para", "en", "al", "a", "tipo"].contains($0) }) else { return [said] }
        var found: [[String]] = [[words[0]]]
        for index in 1..<words.count {
            if let before = Aisle.of(word: plain[index - 1]), let now = Aisle.of(word: plain[index]), before != now, !flavored.contains(plain[index - 1]) { found.append([words[index]]) }
            else { found[found.count - 1].append(words[index]) }
        }
        return found.map { $0.joined(separator: " ") }
    }

    private static func item(_ said: String) -> (name: String, amount: String?)? {
        var text = said.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".-–:¡!¿?")))
        text = text.replacingOccurrences(of: #"^(?:también|tambien|además|ademas|y|algo de|un poco de|más|mas)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
        var amount: String?
        // «2 kilos de tomates», «una docena de huevos», «3 yogures».
        for pattern in ["^((?:\(numbers))\\s*(?:y medi[oa]\\s+)?(?:\(units)))\\s+(?:de\\s+)?(.+)$", #"^(\d+|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|doce|un par de)\s+(.+)$"#] {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let first = Range(match.range(at: 1), in: text), let rest = Range(match.range(at: 2), in: text) else { continue }
            // «Dos kilos» → «2 kilos»: con el carro en la mano se lee de un vistazo.
            let said = text[first].lowercased(), word = said.prefix { $0.isLetter }
            amount = (["dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "nueve": 9, "diez": 10, "doce": 12] as [String: Int])[String(word)].map { "\($0)" + said.dropFirst(word.count) } ?? said
            text = String(text[rest])
            break
        }
        text = text.replacingOccurrences(of: #"^(?:el|la|los|las|un|una|unos|unas|mi|mis)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespaces)
        guard text.contains(where: \.isLetter), text.count <= 60 else { return nil }
        return (text.prefix(1).uppercased() + text.dropFirst(), amount)
    }

    /// Todo lo que nombra está en un pasillo que se conoce: así «se acabó el café» es una compra, y «se acabó la reunión» no.
    static func groceries(in text: String) -> [(name: String, amount: String?)]? {
        let found = items(in: text)
        return !found.isEmpty && found.allSatisfy { Aisle(of: $0.name) != .other } ? found : nil
    }
}
