import Foundation

/// Un mensaje leído sin tildes ni mayúsculas. El largo es el mismo letra a letra, así que lo que calza se saca como se escribió.
struct PlainText {
    let said: String
    private let plain: String

    init?(_ said: String) {
        (self.said, plain) = (said, AboutMe.fold(said))
        guard !said.isEmpty, plain.count == said.count else { return nil }
    }

    /// Las partes de la frase, si entera es esa.
    func parts(_ pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: "^(?:\(pattern))$"), let match = regex.firstMatch(in: plain, range: NSRange(plain.startIndex..., in: plain)) else { return nil }
        return (1..<max(match.numberOfRanges, 1)).map { group in
            guard let range = Range(match.range(at: group), in: plain) else { return "" }
            let start = said.index(said.startIndex, offsetBy: plain.distance(from: plain.startIndex, to: range.lowerBound))
            return String(said[start..<said.index(start, offsetBy: plain.distance(from: range.lowerBound, to: range.upperBound))]).trimmingCharacters(in: .whitespaces)
        }
    }

    func says(_ pattern: String) -> Bool { parts(pattern) != nil }
}

/// Lo que se le dice a Focus para que lo lleve: «Dejé las llaves en el bolso», «¿dónde estacioné?», «agrega leche a las compras», «Ana me debe
/// 10 lucas», «tengo 20 minutos». Lo resuelve el iPhone al instante, sin internet y sin gastar un mensaje. El mensaje entero es eso: si trae
/// algo más, se conversa como siempre.
enum HandyAsk: Equatable {
    /// `isSure`: dijo que lo dejó ahí. «El pasaporte está en el cajón» solo cuenta si ya se sabía de él.
    case left(String, String, isSure: Bool)
    case find(String)
    /// Con `isHere`, el punto del mapa es donde está ahora.
    case parked(String?, isHere: Bool)
    case whereCar, toCar, foundCar
    case buy(String)
    case bought(String)
    case unlist(String)
    case list, doneShopping, clearList
    case owed(who: String, what: String, isMine: Bool)
    case paid(who: String, what: String?, isMine: Bool)
    case owing(who: String?, isMine: Bool)
    /// Cuántos minutos tiene, si lo dijo.
    case spare(Int?)

    init?(_ message: String) {
        let text = AppDoor.bare(message)
        guard text.count <= 160, !text.contains("\n"), let said = PlainText(text) else { return nil }
        guard let found = Self.parking(said) ?? Self.spare(said) ?? Self.thing(said) ?? Self.shopping(said) ?? Self.loan(said) else { return nil }
        self = found
    }

    // MARK: Dónde quedó

    static let car = "(?:auto|autito|coche|carro|camioneta|vehiculo|moto|motito|bici|bicicleta|jeep|furgon)"
    private static let near = "(?:aqui|aca|ahi|ahi mismo|aqui mismo|aca mismo|por aqui|en este lugar|en esta calle|donde estoy)"
    private static let at = "(?:en|(?:dentro|adentro|debajo|abajo|encima|arriba|detras|atras|al lado|al fondo) del?|sobre|(?:junto|frente) al?|entre|donde)"
    private static let lead = "(?:(?:hoy|ayer|anoche|recien|ojo|mira|anota|anotame|recuerda|recuerdame|acuerdate|guarda|no olvides|que sepas|de|que)[ ,]+)*"
    private static let asks = "(?:(?:y|no me acuerdo|no recuerdo|no se|sabes|dime|me dices|me recuerdas|recuerdame|recuerdas|te acuerdas|cuentame|de)[ ,]+)*"

    private static func parking(_ said: PlainText) -> HandyAsk? {
        // «Guarda dónde estacioné».
        if said.says("(?:guarda|guardame|anota|anotame|recuerda|recuerdame|marca|acuerdate de)(?: el lugar)? donde (?:me )?(?:estacione|parquee|aparque|deje (?:el|mi|la) \(car)|(?:esta|quedo) (?:el|mi|la) \(car))(?: \(near))?") {
            return .parked(nil, isHere: true)
        }
        if said.says("\(asks)(?:en )?donde (?:me )?(?:estacione|parquee|aparque|habre estacionado)(?: (?:el|mi|la) \(car))?")
            || said.says("\(asks)(?:en )?donde (?:deje|esta|quedo|puse|habre dejado|tengo|anda)(?: estacionad[oa])? (?:el|mi|la) \(car)(?: estacionad[oa])?")
            || said.says("(?:no encuentro|busco|estoy buscando|ando buscando|encuentra|buscame) (?:el|mi|la) \(car)") { return .whereCar }
        if said.says("(?:llevame|guiame|volver|vuelve|vamos|ir|quiero (?:ir|volver)|necesito (?:ir|volver)|como (?:vuelvo|llego|volver|llegar|me devuelvo)|camino|ruta)(?: de vuelta)? (?:al|a mi|a la|a el|donde (?:esta|deje|quedo) (?:el|mi|la)) \(car)") { return .toCar }
        if said.says("(?:ya )?(?:encontre|halle|llegue a|estoy en|me subi a)(?: ?l)? ?(?:al |el |mi |la )?\(car)") { return .foundCar }
        // «Estacioné en el piso −2», «me estacioné aquí».
        if let parts = said.parts("\(lead)(?:ya )?(?:(?:me )?(?:estacione|parquee|aparque)|acabo de (?:estacionar|parquear|aparcar)(?:me)?)(?: (?:el|mi|la) \(car))?(?: (.+))?") { return parked(parts[0], isParking: true) }
        if let parts = said.parts("\(lead)(?:deje|puse|quedo|tengo)(?: estacionad[oa])? (?:el|mi|la) \(car)(?: estacionad[oa])? (.+)") { return parked(parts[0], isParking: false) }
        if let parts = said.parts("(?:el|mi|la) \(car) (?:esta|quedo)(?: estacionad[oa])? (.+)") { return parked(parts[0], isParking: false) }
        return nil
    }

    /// `isParking`: dijo «estacioné», y eso se dice recién bajando. «Dejé el auto en el taller» puede decirse desde la casa.
    private static func parked(_ place: String, isParking: Bool) -> HandyAsk? {
        let plain = AboutMe.fold(place)
        func has(_ pattern: String) -> Bool { plain.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        if plain.isEmpty || has(near) { return .parked(nil, isHere: true) }
        // «El auto está sucio», «el auto está en pana», «en el taller a las 5»: no es un lugar, o es para después.
        let isPlace = has("\(near).*") || has(#"(?:en|dentro|adentro|debajo|abajo|encima|arriba|detras|atras|al|afuera|fuera|frente|junto|sobre|entre|donde|a la vuelta|a una|a dos|a media) .+"#)
            || has(#"(?:piso|nivel|subterraneo|sotano|zona|sector|fila|columna|puesto)\b.*|[a-z]{0,2}-? ?\d{1,4}[a-z]?"#)
        guard plain.count <= 80, isPlace, !isTime(plain), plain.range(of: #"\ba las? \d|^en (?:pana|panne|venta|arriendo|marcha|orden|reparacion|garantia|(?:buen|mal|perfect|pesim)\w* )"#, options: .regularExpression) == nil else { return nil }
        // «Aquí, en el piso −2».
        let note = place.replacingOccurrences(of: #"^(?:aquí|aqui|acá|aca|ahí|ahi)[ ,]+"#, with: "", options: [.regularExpression, .caseInsensitive])
        let isSpot = note != place || has(#"(?:en )?(?:el |la |un |una )?(?:piso|nivel|subterraneo|sotano|planta|estacionamiento|parking|zona|sector|fila|columna|letra|numero|puesto|calle|esquina|vereda|cuadra|[a-z]?-?\d+[a-z]?)\b.*"#)
            || has("(?:frente a|afuera de|al lado de|a la vuelta|en la esquina|en la calle).*")
        return .parked(floor(note), isHere: isParking || isSpot)
    }

    /// «En el piso menos dos» → «Piso −2».
    private static func floor(_ said: String) -> String {
        let text = AboutMe.fold(said), numbers = ["uno": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6]
        let pattern = #"^(?:en )?(?:el )?(piso|nivel|subterraneo|sotano)?(?: numero)? ?(menos |- ?|−)?(\d{1,2}|uno|dos|tres|cuatro|cinco|seis)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let last = Range(match.range(at: 3), in: text) else {
            return said.prefix(1).uppercased() + said.dropFirst()
        }
        let kind = Range(match.range(at: 1), in: text).map { String(text[$0]) }, isBelow = match.range(at: 2).location != NSNotFound || ["subterraneo", "sotano"].contains(kind ?? "")
        guard kind != nil || isBelow else { return said.prefix(1).uppercased() + said.dropFirst() }
        return "Piso \(isBelow ? "−" : "")\(numbers[String(text[last])] ?? Int(text[last]) ?? 1)"
    }

    private static func thing(_ said: PlainText) -> HandyAsk? {
        let did = "(?:deje|guarde|puse|escondi|meti|acabo de (?:dejar|guardar|poner|esconder|meter)|dejamos|guardamos)"
        if let parts = said.parts("\(lead)\(did)(?: guardad[oa]s?| escondid[oa]s?)? (.+?) (\(at) .+)") { return thing(parts[0], parts[1], isSure: true) }
        // «Dejé en el cajón las llaves».
        if let parts = said.parts("\(lead)\(did) (\(at) (?:el|la|los|las|mi|tu|su|un|una) \\S+(?: de (?:la |el )?\\S+)?) ((?:el|la|los|las|mi|mis) .+)") { return thing(parts[1], parts[0], isSure: true) }
        if let parts = said.parts("((?:el|la|los|las|mi|mis|lo) .+?) (?:esta|estan|quedo|quedaron|los deje|las deje|lo deje|la deje)(?: guardad[oa]s?)? (\(at) .+)") { return thing(parts[0], parts[1], isSure: false) }
        if let parts = said.parts("\(asks)(?:en )?donde (?:fue que |es que )?(?:deje|guarde|puse|escondi|meti|habre (?:dejado|guardado|puesto)|tengo|esta|estan|quedo|quedaron|andan?|estaran?|pueden? estar)(?: guardad[oa]s?)? (.+)")
            ?? said.parts("(?:no encuentro|busco|ando buscando|estoy buscando|perdi|se me perdio|se me perdieron) (.+)") { return .find(parts[0]) }
        return nil
    }

    private static func thing(_ what: String, _ place: String, isSure: Bool) -> HandyAsk? {
        let name = AboutMe.fold(what), at = AboutMe.fold(place).replacingOccurrences(of: #"^\S+ (?:(?:de|a) )?"#, with: "", options: .regularExpression)
        func has(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        // El auto tiene lo suyo, y lo que trae hora es para la agenda.
        guard name.split(separator: " ").count <= 8, place.count <= 80, !isTime(at), !has(at, #"\ba las? \d"#), !has(name, "^(?:\\S+ )?\(car)$") else { return nil }
        // «Dejé de fumar», «dejé a los niños en el colegio», «puse la reunión en la tarde», «metí la pata».
        guard !has(name, #"^(?:a|al|de|del|que|por|para|muy|listo|lista|hecho|hecha|pagad\w*|claro|todo|nada|mucho|la pata|el pie|presion)\b"#),
              !has(name, #"\b(?:alarma|aviso|recordatorio|reunion|cita|hora|evento|actividad|tarea|clase|examen|prueba|fin|cargo|trabajo|pega|universidad|colegio|carrera|curso|mensaje|recado|comentario|propina|gol|goles|atencion|empeno|esfuerzo|energia|ganas|musica|cancion)\b"#) else { return nil }
        // «En la agenda», «en manos de Ana», «en silencio», «en venta».
        guard !has(at, #"^(?:(?:la|el|mi|tu|su) )?(?:agenda|calendario|lista|tareas|recordatorios|focus|app|aplicacion|chat|conversacion|mitad|pausa|espera|silencio|modo|blanco|cero|visto|remojo|duda|claro|orden|venta|arriendo|manos|pie|marcha|veremos|total|secreto|borrador|comun|general|vez|riesgo|peligro|paz|evidencia|eso|esto|cuenta|nada)\b"#) else { return nil }
        return .left(Handy.yours(what), Handy.yours(place), isSure: isSure)
    }

    /// «En la tarde», «en 10 minutos», «en abril»: es cuándo, no dónde.
    private static func isTime(_ plain: String) -> Bool {
        plain.range(of: #"^(?:en )?(?:(?:la|el|las|los|un|una|este|esta) )?(?:manana|tarde|noche|madrugada|mediodia|rato|momento|semana|mes|ano|lunes|martes|miercoles|jueves|viernes|sabado|domingo|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre|verano|invierno|vacaciones|\d{1,2}(?::\d{2})?(?: (?:am|pm|de la .*|minutos?|horas?|dias?|semanas?|meses|anos?))?|\d{4})$"#, options: .regularExpression) != nil
    }

    // MARK: Compras

    private static let adds = "(?:agrega(?:r|me|le)?|anota(?:r|me)?|pon(?:er|me|le)?|suma(?:r|me|le)?|mete(?:r|le)?|apunta(?:r|me)?|anade(?:me|le)?|anadir|incluye|incluir|echa(?:r|le)?|sumale)"
    private static let market = "(?:las compras|la compra|compras|el super|super|el supermercado|supermercado|la feria|el mercado|mercado|el almacen)"
    /// Dice para qué es: ahí entra lo que sea. En «la lista» a secas, solo lo que se sabe que se compra.
    private static let shop = "(?:(?:la|mi|nuestra|tu) lista (?:de(?:l)?|para) \(market)|(?:las|mis|nuestras) compras|la compra)"

    private static func shopping(_ said: PlainText) -> HandyAsk? {
        for pattern in ["\(adds) (?:a|en|para) \(shop)[:,]? (.+)", "\(adds) (.+?) (?:a|en|para) \(shop)", "(?:la |mi )?lista de(?:l)? \(market)(?: ?[:,]| son) ?(.+)", "compras ?: ?(.+)"] {
            if let parts = said.parts(pattern) { return ShoppingWords.items(in: parts[0]).isEmpty ? nil : .buy(parts[0]) }
        }
        for pattern in ["\(adds) (.+?) (?:a|en) (?:la|mi) lista", "\(adds) (?:a|en) (?:la|mi) lista[:,]? (.+)",
                        "(?:me |nos )?(?:falta|faltan|queda poc[oa]|quedan poc[oa]s|no queda|no quedan|se (?:me |nos )?(?:acabo|acabaron|termino|terminaron|esta acabando|estan acabando))(?: mas)? (.+)"] {
            if let parts = said.parts(pattern) { return ShoppingWords.groceries(in: parts[0]) == nil ? nil : .buy(parts[0]) }
        }
        if said.says("(?:(?:muestrame|ver|abre|abreme|dame|dime|leeme|cual es|que hay en|que tiene|que tengo en|que falta en|revisa|mira) )?(?:la |mi |tu )?lista de(?:l)? \(market)")
            || said.says("(?:que|cuanto) (?:me falta|nos falta|tengo que|hay que|falta|necesito|debo)(?: por)? comprar") || said.says("(?:ya )?(?:estoy|llegue|entre|voy entrando)(?: en)?(?: ?el| ?al) (?:super|supermercado|mercado|almacen)") { return .list }
        if said.says("(?:ya )?(?:termine (?:de comprar|las compras|la compra|en el super)|hice las compras|compre todo)") { return .doneShopping }
        if said.says("(?:borra|vacia|limpia|elimina) (?:toda )?(?:la|mi) lista de(?:l)? \(market)") { return .clearList }
        if let parts = said.parts("(?:borra|saca|quita|elimina|tacha) (.+?) (?:de|del) (?:\(shop)|(?:la|mi) lista)") { return .unlist(parts[0]) }
        if let parts = said.parts("(?:ya )?(?:compre|eche|lleve|agarre|saque|encontre|tengo (?=(?:el|la|los|las) ))(?: )?(.+)") { return .bought(parts[0]) }
        return nil
    }

    // MARK: Lo que le deben

    private static let thingLead = #"(?:un|una|unos|unas|el|la|los|las|mi|mis|su|sus|dos|tres|cuatro|cinco|diez|veinte|cien|plata|dinero|\$|\d)"#

    private static func loan(_ said: PlainText) -> HandyAsk? {
        if said.says("(?:dime |y )?(?:quien|quienes) (?:es (?:el |la )?que )?me (?:debe|deben)(?: (?:plata|dinero|algo|cosas))?") { return .owing(who: nil, isMine: false) }
        if let parts = said.parts("(?:dime |y )?(?:que|cuanto|cuanta plata|cuanto dinero) me (?:debe|deben)(?: (.+))?") { return asked(parts[0], isMine: false) }
        if said.says("(?:dime |y )?a quien(?:es)? (?:le |les )?debo(?: (?:plata|dinero|algo))?") { return .owing(who: nil, isMine: true) }
        if let parts = said.parts("(?:dime |y )?(?:que|cuanto|cuanta plata|cuanto dinero) (?:le )?debo(?: a (.+))?") { return asked(parts[0], isMine: true) }

        if let parts = said.parts("\(lead)(.+?) (?:ya )?me (pago|pagaron|transfirio|transfirieron|devolvio|devolvieron|entrego)(?: (.+))?") { return paid(parts[0], parts[2], verb: parts[1], isMine: false) }
        if let parts = said.parts("\(lead)(?:ya )?(?:le )?(pague|devolvi|transferi)(?: (.+?))? a (.+)") { return paid(parts[2], parts[1], verb: parts[0], isMine: true) }

        if let parts = said.parts("\(lead)(.+?) me (?:debe|deben|quedo debiendo|quedaron debiendo) (.+)") { return loan(parts[0], parts[1], isMine: false) }
        if let parts = said.parts("\(lead)(?:yo )?(?:le )?(?:preste|pase prestad[oa]s?) a (.+?) (\(thingLead).*)") { return loan(parts[0], parts[1], isMine: false) }
        if let parts = said.parts("\(lead)(?:yo )?(?:le )?(?:preste|pase prestad[oa]s?) (.+) a (.+)") { return loan(parts[1], parts[0], isMine: false) }
        if let parts = said.parts("\(lead)(?:yo )?le debo a (.+?) (\(thingLead).*)") { return loan(parts[0], parts[1], isMine: true) }
        if let parts = said.parts("\(lead)(?:yo )?(?:le )?debo (.+) a (.+)") { return loan(parts[1], parts[0], isMine: true) }
        if let parts = said.parts("\(lead)(.+?) me (?:presto|paso prestad[oa]s?) (.+)") { return loan(parts[0], parts[1], isMine: true) }
        return nil
    }

    private static func asked(_ who: String, isMine: Bool) -> HandyAsk? { who.isEmpty ? .owing(who: nil, isMine: isMine) : isSomeone(who) ? .owing(who: named(who), isMine: isMine) : nil }

    /// «Me pagó» es plata; «me devolvió» puede ser cualquier cosa.
    private static func paid(_ who: String, _ what: String, verb: String, isMine: Bool) -> HandyAsk? {
        let isMoney = ["pag", "tra"].contains { AboutMe.fold(verb).hasPrefix($0) }
        return isSomeone(who) ? .paid(who: named(who), what: !what.isEmpty ? what : isMoney ? "plata" : nil, isMine: isMine) : nil
    }

    private static func loan(_ who: String, _ what: String, isMine: Bool) -> HandyAsk? {
        isSomeone(who) && isLoan(what) ? .owed(who: named(who), what: what, isMine: isMine) : nil
    }

    /// «Ana», «mi hermana», «el vecino»: alguien a quien se le presta.
    private static func isSomeone(_ who: String) -> Bool {
        let words = AboutMe.fold(who).split(separator: " ").map(String.init)
        guard (1...4).contains(words.count), !words.contains(where: { $0.contains(where: \.isNumber) }) else { return false }
        let nobody: Set<String> = ["quien", "quienes", "que", "cuanto", "cuando", "como", "donde", "nadie", "alguien", "todos", "todo", "eso", "esto", "esa", "ese", "vida", "mundo", "no", "si", "ella", "el", "ellos", "ellas", "usted", "tu", "yo", "ya", "aun", "todavia", "solo", "siempre", "nunca", "porque", "pero", "y", "o"]
        let isRelation = ["mi", "mis", "el", "la", "don", "dona", "tia", "tio"].contains(words[0]) && words.count > 1
        return nobody.isDisjoint(with: isRelation ? Array(words.dropFirst()) : words) && (isRelation || who.first?.isUppercase == true || words.count <= 2)
    }

    /// «La Pía» es Pía; «el vecino» sigue siendo el vecino.
    private static func named(_ who: String) -> String {
        let words = who.split(separator: " ")
        if words.count > 1, ["el", "la"].contains(words[0].lowercased()), words[1].first?.isUppercase == true { return words.dropFirst().joined(separator: " ") }
        return Handy.yours(who)
    }

    /// «10.000», «un libro». «Me debe llamar», «me debe una explicación», «me debe una»: eso no se presta.
    private static func isLoan(_ what: String) -> Bool {
        let words = AboutMe.fold(what).split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard let first = words.first, words.count <= 12 else { return false }
        if first.contains(where: \.isNumber) || ["plata", "dinero", "mil"].contains(first) { return true }
        guard ["un", "una", "unos", "unas", "el", "la", "los", "las", "mi", "mis", "su", "sus", "dos", "tres", "cuatro", "cinco", "diez", "veinte", "cien", "unas", "varios", "varias"].contains(first), let noun = words.dropFirst().first else { return false }
        return Set(words).isDisjoint(with: ["explicacion", "respuesta", "disculpa", "disculpas", "llamada", "reunion", "conversacion", "visita", "favor", "favores", "beso", "abrazo", "cita", "informe", "correo", "vida", "atencion", "ayuda", "mano", "oportunidad"])
            && noun.count > 2
    }

    // MARK: Un rato

    private static let amount = #"(?:media hora|(?:una |1 )?hora y media|(?:un )?cuarto de hora|tres cuartos de hora|(?:una|dos|tres|\d{1,2}) horas?(?: y (?:media|cuarto))?|(?:\d{1,3}|diez|quince|veinte|veinticinco|treinta|cuarenta|cuarenta y cinco|cincuenta) ?(?:minutos?|min|minutitos))"#

    private static func spare(_ said: PlainText) -> HandyAsk? {
        // Los signos de en medio («Tengo 20 minutos, ¿qué hago?») no cambian nada.
        let clean = said.said.replacingOccurrences(of: #"[¿?¡!.,;]+"#, with: " ", options: .regularExpression).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard let said = PlainText(clean.trimmingCharacters(in: .whitespaces)) else { return nil }
        let about = "(?:(?:unos|unas|como|solo|apenas|por ahi|los|estos|casi) )*", free = "(?: (?:libres?|ahora|ahora mismo|de sobra|muertos?|sin nada que hacer|sin hacer nada))"
        let doing = "(?: (?:y )?(?:que (?:hago|puedo hacer|alcanzo a hacer|puedo avanzar|me recomiendas|hay que hacer)|en que (?:avanzo|aprovecho)))"
        for pattern in ["(?:tengo|me quedan?|me sobran?) \(about)(\(amount))(?:\(free))+\(doing)?", "(?:tengo|me quedan?|me sobran?) \(about)(\(amount))\(doing)",
                        "(?:tengo|me sobran?) \(about)((?:media hora|(?:\\d{1,2}|diez|quince|veinte|treinta|cuarenta) ?(?:minutos?|min|minutitos)))",
                        "que (?:hago|puedo hacer|alcanzo a hacer|puedo avanzar|alcanzo) (?:en|con|si tengo) \(about)(\(amount))\(free)?"] {
            if let parts = said.parts(pattern) { return minutes(parts[0]).map { .spare($0) } }
        }
        if said.says("(?:tengo|me queda) (?:un )?(?:rato|ratito|tiempito|tiempo)\(free)*\(doing)?") && !said.says("tengo tiempo") { return .spare(nil) }
        return nil
    }

    static func minutes(_ said: String) -> Int? {
        let text = AboutMe.fold(said), names = ["una": 1, "un": 1, "dos": 2, "tres": 3, "diez": 10, "quince": 15, "veinte": 20, "veinticinco": 25, "treinta": 30, "cuarenta": 40, "cincuenta": 50]
        if text == "media hora" { return 30 }
        if text.hasPrefix("tres cuartos") { return 45 }
        if text.hasSuffix("cuarto de hora") { return 15 }
        if text.hasPrefix("cuarenta y cinco") { return 45 }
        let first = text.prefix { $0.isLetter || $0.isNumber }
        let number = Int(first.prefix(while: \.isNumber)) ?? names[String(first)] ?? 1
        guard text.contains("hora") else { return (5...600).contains(number) ? number : nil }
        let total = number * 60 + (text.hasSuffix("y media") ? 30 : text.hasSuffix("y cuarto") ? 15 : 0)
        return total <= 600 ? total : nil
    }
}
