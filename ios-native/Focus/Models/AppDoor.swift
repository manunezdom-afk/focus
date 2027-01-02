import Foundation

/// Un pedido que es solo abrir algo: «Llama a mi mamá», «Llévame al dentista», «Pídeme un Uber a la casa», «Conecta Spotify» (pedidos
/// del dueño, 31-12-2026). Lo resuelve el iPhone al instante, sin internet y sin gastar un mensaje. Si trae algo más («llama a Ana
/// mañana», «dile a Diego que llego tarde»), se conversa como siempre.
enum AppDoor: Equatable {
    case reach(Reach)
    /// El lugar como lo dijo, y la app y en qué va, si lo nombró.
    case route(String, RouteApp?, TravelMode? = nil)
    /// «Abre Waze», «llévame a lo que sigue»: a lo próximo de su agenda que queda en otra parte.
    case next(RouteApp?)
    /// La página de Ajustes donde se conecta o se explica.
    case page(SettingsPage)
    /// Cómo y cuándo quiere que le hablen: no abre nada, lo cambia.
    case wish(OwnWish)
    /// Una de las ayudas. No sale de estas frases: la pide `takeHandy`.
    case help(HelpDoor)

    init?(_ message: String) {
        let text = Self.bare(message)
        guard !text.isEmpty, text.count <= 120, !text.contains("\n") else { return nil }
        // «Focus Plus» entero: ahí «Focus» no es a quien se le habla.
        let asked = text.lowercased() == "plus" ? "focus plus" : text
        guard let found = Self.route(text) ?? Self.reach(text) ?? OwnWish(text).map(AppDoor.wish) ?? Self.page(asked) else { return nil }
        self = found
    }

    // MARK: Leerlo

    /// Sin el saludo ni el «por favor»: «Oye Focus, ¿puedes llamar a Ana, por favor?» → «llamar a Ana».
    static func bare(_ message: String) -> String {
        var text = message.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "¿?¡!.,")))
        func cut(_ pattern: String, in text: String) -> String {
            guard let found = match(pattern, in: text) else { return text }
            return text.replacingCharacters(in: found, with: "").trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "¿?¡!,")))
        }
        for _ in 0..<3 {
            text = cut(#"^(?:oye|hola|ey|focus|por favor|porfa(?:vor)?|ya|ahora|bueno|ok)\b[\s,]*"#, in: text)
            text = cut(#"[\s,]+(?:por favor|porfa(?:vor)?|ahora(?: mismo)?|ya|gracias)$"#, in: text)
        }
        return text
    }

    /// Los patrones van sin tildes. Sin ellas el largo es el mismo letra a letra: el lugar vale también en el texto como se escribió.
    private static func match(_ pattern: String, in text: String) -> Range<String.Index>? {
        let plain = AboutMe.fold(text)
        guard plain.count == text.count, let found = plain.range(of: pattern, options: .regularExpression) else { return nil }
        let start = text.index(text.startIndex, offsetBy: plain.distance(from: plain.startIndex, to: found.lowerBound))
        return start..<text.index(start, offsetBy: plain.distance(from: found.lowerBound, to: found.upperBound))
    }

    /// Pedirlo («llama», «¿puedes llamar?») no es anotarlo («llamar a Ana»).
    private static func reach(_ text: String) -> AppDoor? {
        let orders = [
            (#"^(?:me )?(?:puedes|podrias|puedo|quiero|necesito) (?=(?:video)?llamar\w* (?:a|al|con)\b|hacer(?:le)? una (?:video)?llamada\b|escribir(?:le)? (?:a|al|por)\b)"#, ""),
            (#"^(?:llama|llamale|llamalo|llamala|marca|marcale|telefonea)(?= (?:a|al|por facetime|por telefono)\b)"#, "llamar"),
            (#"^(?:haz|hazle|inicia|empieza) una (?:llamada|video ?llamada)(?= (?:a|al|con)\b)"#, "llamar"),
            (#"^(?:video ?llama|haz un facetime|facetime|abre facetime)(?= (?:a|al|con)\b)"#, "videollamar"),
            (#"^(?:escribele|escribe|mandale un (?:mensaje|whats ?app|wsp)|manda un (?:mensaje|whats ?app|wsp)|abre (?:el )?(?:whats ?app|chat))(?= (?:a|al|con|de)\b)"#, "escribirle"),
        ]
        for (pattern, verb) in orders {
            guard let found = match(pattern, in: text) else { continue }
            var said = text.replacingCharacters(in: found, with: verb).trimmingCharacters(in: .whitespaces)
            let isVideo = match(#"\b(?:video ?llam\w+|facetime)\b"#, in: text) != nil
            // «Escribe con Ana», «abre el chat de Ana»: la persona es la misma.
            said = said.replacingOccurrences(of: #"^(\w+) (?:con|de) "#, with: "$1 a ", options: .regularExpression)
            said = said.replacingOccurrences(of: #"^(\w+) por (?:facetime|telefono|teléfono) "#, with: "$1 ", options: [.regularExpression, .caseInsensitive])
            guard var read = Reach.read(said), read.rest.isEmpty else { return nil }
            if isVideo { read.reach.way = .video }
            return .reach(read.reach)
        }
        return nil
    }

    /// A dónde ir, dicho de las formas en que se dice. Cada una con el lugar de sus partes: cómo sigue («al», «a la»), a dónde, en qué va y
    /// con qué app.
    private static let ways: [(pattern: String, to: Int, place: Int, mode: Int?, app: Int?)] = {
        let apps = "(waze|google maps|maps|uber|moovit|(?:el |los )?mapas?)", to = "(a la|a el|al|a|hasta|hacia|donde)"
        let go = "(?:ir(?:me|nos)?|llegar|llevar(?:me|nos)?)", by = "(?:en|con|por|usando)"
        let mode = "(en (?:auto|coche|carro|transporte publico|metro|micro|bus|tren)|manejando|caminando|andando|a pie)"
        let show = "(?:muestrame|abre(?:me)?|dame|ponme|pon|calcula(?:me)?|busca(?:me)?|quiero|necesito|cual es)"
        let order = """
        (?:llevame|llevanos|guiame|guianos|(?:me|nos) llevas|(?:me |nos )?(?:puedes|podrias) (?:llevar|guiar)(?:me|nos)?|navega|navegar\
        |(?:inicia|empieza|pon|ponme|abre) la navegacion|(?:(?:pon|ponme|prende|abre) el )?gps\
        |(?:\(show) )?(?:el (?:mejor )?camino|la (?:mejor )?ruta|(?:las )?indicaciones|(?:las )?direcciones)|camino|ruta\
        |(?:como|por donde) (?:llego|llegar|llegamos|voy|me voy|nos vamos|puedo (?:llegar|ir)|se (?:llega|va)|hago para (?:llegar|ir)))
        """
        return [
            ("^\(order) (?:mas rapido )?(?:para \(go) )?(?:hasta |hacia )?\(to) (.+?)(?: (?:desde|de) (?:aqui|aca|donde estoy))?(?: \(mode))?(?: \(by) \(apps))?$", 1, 2, 3, 4),
            ("^(?:abre(?:me)?|abrir|usa|pon|ponme|inicia) \(apps) (?:para \(go) |y (?:llevame|llevanos|guiame|vamos) )?(a la|al|a|hasta|hacia|para|donde) (.+)$", 2, 3, nil, 1),
            // «Waze al Jumbo» es pedirlo; «Uber a la casa» puede ser algo que anotar.
            ("^(waze|google maps|moovit) (a la|al|a|hasta|hacia|para|donde) (.+)$", 2, 3, nil, 1),
            ("^(?:quiero|quisiera|necesito|tengo que|hay que|me gustaria) (?:ir(?:me|nos)?|llegar|viajar) \(to) (.+?) \(by) \(apps)$", 1, 2, nil, 3),
            ("^(?:vamos|vamonos|voy|ir|irme) \(to) (.+?) \(by) (waze|google maps|moovit)$", 1, 2, nil, 3),
            ("^(?:(?:me )?(?:puedes|podrias) )?(?:pide|pideme|pedir|pedirme|quiero|necesito|consigueme|llama) (?:un )?(uber) (?:para \(go) )?(a la|al|a|hasta|hacia|para|donde) (.+)$", 2, 3, nil, 1),
        ]
    }()

    private static func route(_ text: String) -> AppDoor? {
        if let next = next(text) { return next }
        let plain = AboutMe.fold(text)
        // Sin tildes el largo es el mismo letra a letra: el lugar se saca del texto como se escribió.
        guard plain.count == text.count else { return nil }
        for way in ways {
            guard let regex = try? NSRegularExpression(pattern: way.pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: plain, range: NSRange(plain.startIndex..., in: plain)) else { continue }
            func part(_ group: Int?, of source: String) -> String? {
                guard let group, let range = Range(match.range(at: group), in: plain) else { return nil }
                let from = plain.distance(from: plain.startIndex, to: range.lowerBound), length = plain.distance(from: range.lowerBound, to: range.upperBound)
                let start = source.index(source.startIndex, offsetBy: from)
                return String(source[start..<source.index(start, offsetBy: length)])
            }
            let to = part(way.to, of: plain) ?? ""
            guard let place = part(way.place, of: text)?.trimmingCharacters(in: .whitespaces), !place.isEmpty, isPlace(place, after: to) else { return nil }
            return .route(whole(place, after: to), named(part(way.app, of: plain)), moving(part(way.mode, of: plain)))
        }
        return nil
    }

    /// «Abre Waze», «pídeme un Uber», «llévame a lo que sigue»: no dice a dónde, y lo próximo de su agenda sí.
    private static func next(_ text: String) -> AppDoor? {
        let plain = AboutMe.fold(text), coming = "(?:lo que (?:sigue|viene)(?: ahora)?|lo (?:proximo|siguiente)|(?:mi|la) (?:proxima|siguiente) (?:actividad|cita|reunion|clase|hora)|(?:mi|el) (?:proximo|siguiente) (?:evento|compromiso))"
        func says(_ pattern: String) -> Bool { plain.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        if says("(?:llevame|llevanos|guiame)(?: a \(coming))?|(?:como llego|ruta|camino|navega) a \(coming)") { return .next(nil) }
        for app in ["waze", "google maps", "moovit", "(?:el )?mapas?", "uber"] {
            let isUber = app == "uber", verb = isUber ? "(?:abre(?:me)?|abrir|pide(?:me)?|pedir|(?:me )?(?:puedes|podrias) pedir(?:me)?|quiero|necesito|consigueme|llama)(?: un)?" : "(?:abre(?:me)?|abrir|pon|ponme|inicia|(?:me )?(?:puedes|podrias) abrir(?:me)?)"
            guard says("\(verb) \(app)(?: (?:para (?:ir|llegar) )?a \(coming))?\(app == "waze" ? "|waze" : "")") else { continue }
            return .next(app.hasPrefix("(") ? .maps : named(app))
        }
        return nil
    }

    /// «Al dentista» → «el dentista»; «donde mi mamá» → «la casa de mi mamá».
    private static func whole(_ place: String, after to: String) -> String {
        switch to {
        case "a la": return "la " + place
        case "al", "a el": return "el " + place
        case "donde": return AboutMe.fold(place).range(of: #"^(?:el|la|los|las) "#, options: .regularExpression) == nil ? "la casa de " + place : place
        default: return place
        }
    }

    private static func moving(_ said: String?) -> TravelMode? {
        switch said {
        case nil: return nil
        case "manejando", "en auto", "en coche", "en carro": return .driving
        case "caminando", "andando", "a pie": return .walking
        default: return .transit
        }
    }

    /// «Conecta Spotify», «¿cómo uso lo de Salud?», «pon mi música», «¿cuánto dormí?»: el mensaje es eso y nada más. «Pon música a las 8»,
    /// «conecta la impresora» o «¿cómo funciona Notion?» se conversan.
    private static func page(_ text: String) -> AppDoor? {
        let text = AboutMe.fold(text)
        func says(_ pattern: String) -> Bool { text.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }
        if says(#"(?:(?:dime|sabes|me dices|puedes ver) )?(?:cuanto|cuantas horas|como|que tal) (?:he )?dormi(?:do)?(?: (?:anoche|hoy|ayer|esta (?:noche|semana)))?"#) { return .page(.health) }
        // Lo que no dice cómo lo quiere se elige en su página, viendo cómo queda.
        let change = #"(?:(?:quiero |puedo |como |donde )?cambi(?:a|ar|o)|elegir|configurar?) "#
        if says(change + #"(?:(?:tu|el) tono|como me (?:hablas|respondes|contestas)|(?:tu|la) (?:forma|manera) (?:de hablar(?:me)?|en que me hablas)|tu personalidad)"#) { return .page(.style) }
        if says(change + #"(?:cuando|a que horas?|cuanto) me escribes|(?:cuando|a que horas?) me (?:escribes|vas a escribir)|no me escribas (?:tan (?:temprano|seguido)|tanto)|me escribes (?:mucho|demasiado)"#) { return .page(.writing) }
        // «Cancelar mi suscripción», a secas, puede ser la de otra cosa.
        let plan = #"(?:(?:mi |la |el |tu )?(?:suscripcion|plan) (?:a|de|en) focus|(?:(?:mi |la )?suscripcion (?:a|de) )?focus plus)"#
        if says(#"(?:(?:me |te |se )?(?:quiero|quisiera|puedo|puedes|como|donde|ver|muestrame|abre|abreme|compro|comprar|activo|activar|probar|cancelo|cancela|cancelar|cambio|cambiar|dejo|dejar|renuevo|renovar|pago|pagar|suscribirme a|suscribo a|tener)(?:me)? )*"# + plan) { return .page(.plus) }
        let asks = #"(?:(?:me |te |se )?(?:quiero|quisiera|necesito|puedes|puedo|podrias|puede) |(?:me ayudas|ayudame) a |(?:como|donde)(?: (?:puedo|me|se|hago para))? )?(?:me |te |se )?"#
        let connect = asks + #"(?:des)?(?:conect|vincul|sincroni|enlaz)\w*(?: a focus)?(?: (?:a|con|de))? "#
        let turnOn = asks + #"(?:activ|desactiv|encend|enciend|configur)\w* "#
        let how = #"(?:como (?:uso|usar|usas|pongo|poner|se (?:usa|pone)|puedo (?:usar|poner)|hago para (?:usar|poner))|donde (?:esta|pongo|encuentro|se pone)|no (?:entiendo|encuentro)|no se (?:como )?(?:usar|poner)|explicame|ensename(?: a usar)?|ayudame con|como (?:funciona|es)|para que (?:sirve|es)) "#
        let play = #"(?:pon|ponme|poner|quiero poner|puedes poner|abre|abreme|toca|reproduce|prende) (?:(?:algo|un poco) de )?"#
        let music = #"(?:(?:mi |la |una )?(?:lista|playlist|musica|cuenta) (?:de|en) )?(?:mi |el )?(?:spotify|apple music|youtube music|deezer|tidal|soundcloud|amazon music)|(?:mi |la |una )?(?:musica|playlist|lista de (?:musica|canciones))"#
        let health = #"(?:la app )?(?:de )?(?:apple )?(?:salud|health)|(?:el |mi )?sueno y (?:el |mi )?ejercicio"#
        // «¿Cómo funciona…?» de las demás sería preguntar por la app, no por Focus: ahí hace falta «lo de Waze» o «Waze en Focus».
        let apps: [(names: String, page: SettingsPage, isPlain: Bool)] = [
            (music, .music, true), (health, .health, true), (#"(?:mi |el )?(?:apple watch|reloj)"#, .health, false),
            (#"canvas|moodle|blackboard|(?:el |mi )?aula virtual"#, .school, false),
            (#"(?:(?:mi |el )?calendario de |(?:mi |la )?cuenta de |mi )?google(?: calendar)?"#, .google, false), (#"(?:mi )?(?:gmail|correo)"#, .gmail, false),
            (#"(?:la app )?(?:de )?(?:mis |los )?recordatorios(?: del iphone)?"#, .reminders, false), (#"(?:mi )?(?:cuenta de )?todoist"#, .todoist, false), (#"(?:mi )?(?:cuenta de )?notion"#, .notion, false),
            (#"(?:mi |el |mis |los )?calendarios?(?: (?:del (?:iphone|telefono|celular|trabajo)|de (?:apple|outlook|icloud)))?|(?:mi )?outlook|icloud"#, .calendar, false),
            (#"waze|google maps|uber|moovit"#, .routes, false), (#"(?:mi )?whats ?app|facetime"#, .reach, false),
            (#"(?:(?:mis |las )?otras |mis |las )?(?:apps|aplicaciones)|(?:mas|otra) (?:apps?|aplicacion)"#, .connections, false),
        ]
        for app in apps {
            let own = "(?:lo|eso|esto) de (?:\(app.names))", inside = "(?: (?:a|con|en) (?:focus|la app|esta app)| aqui)"
            let asked = says("\(connect)(?:\(own)|\(app.names))\(inside)?") || says("\(how)\(own)\(inside)?") || says("\(how)(?:\(app.names))\(inside)")
                || app.isPlain && (says("\(turnOn)(?:\(own)|\(app.names))\(inside)?") || says("\(how)(?:\(app.names))"))
                || app.page == .music && says("\(play)(?:\(app.names))(?: (?:para|mientras) (?:concentrarme|estudiar|estudio|trabajar|trabajo|leer|leo|la sesion(?: de foco)?))?")
            guard asked else { continue }
            guard let connector = app.page.connector, !Connector.available.contains(connector) else { return .page(app.page) }
            // El calendario del iPhone también trae el de Google. Gmail todavía no se puede: eso se conversa.
            return connector == .google ? .page(.calendar) : nil
        }
        return nil
    }

    private static func named(_ app: String?) -> RouteApp? {
        switch app {
        case "waze": return .waze
        case "google maps", "maps": return .google
        case "uber": return .uber
        case "moovit": return .moovit
        case .some: return .maps
        case nil: return nil
        }
    }

    /// «¿Cómo llego a fin de mes?», «¿cómo llego a tiempo?», «¿cómo llego a un acuerdo?»: no es un viaje.
    private static func isPlace(_ place: String, after article: String) -> Bool {
        let plain = AboutMe.fold(place)
        // «A comer», «a dormir temprano»: es algo que hacer.
        if article == "a", let first = plain.split(separator: " ").first, first.count > 3, ["ar", "er", "ir"].contains(where: first.hasSuffix), place.first?.isUppercase != true { return false }
        if plain.range(of: #"^(?:fin\b|final|tiempo|ser\b|un |una |acuerdo|esa?\b|eso\b|mi meta|mis metas|meta\b|hora\b|las? \d|\d|tener|estar|todo\b|cero|nada\b|conclusion|entender|poder\b|saber\b|pie\b)"#, options: .regularExpression) != nil { return false }
        // Dos pedidos en uno, con su hora, o que pregunta otra cosa: eso se conversa.
        return plain.range(of: #"\b(?:y (?:avisa|recuerda|agenda|anota|dile|despues|luego)|porque|si |que |cuando|sin|gratis|temprano|antes|a las? (?:\d|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce))"#, options: .regularExpression) == nil
    }
}
