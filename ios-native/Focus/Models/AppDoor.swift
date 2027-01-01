import Foundation

/// Un pedido que es solo abrir algo: «Llama a mi mamá», «Llévame al dentista», «Pídeme un Uber a la casa», «Conecta Spotify» (pedidos
/// del dueño, 31-12-2026). Lo resuelve el iPhone al instante, sin internet y sin gastar un mensaje. Si trae algo más («llama a Ana
/// mañana», «dile a Diego que llego tarde»), se conversa como siempre.
enum AppDoor: Equatable {
    case reach(Reach)
    /// El lugar como lo dijo, y la app si la nombró.
    case route(String, RouteApp?)
    /// La página de Ajustes donde se conecta o se explica.
    case page(SettingsPage)
    /// Cómo y cuándo quiere que le hablen: no abre nada, lo cambia.
    case wish(OwnWish)

    init?(_ message: String) {
        let text = Self.bare(message)
        guard !text.isEmpty, text.count <= 120, !text.contains("\n") else { return nil }
        guard let found = Self.route(text) ?? Self.reach(text) ?? OwnWish(text).map(AppDoor.wish) ?? Self.page(text) else { return nil }
        self = found
    }

    // MARK: Leerlo

    /// Sin el saludo ni el «por favor»: «Oye Focus, ¿puedes llamar a Ana, por favor?» → «llamar a Ana».
    private static func bare(_ message: String) -> String {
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

    private static func route(_ text: String) -> AppDoor? {
        let apps = #"(waze|google maps|maps|uber|moovit|(?:el |los )?mapas?)"#
        let patterns = [
            #"^(?:llevame|guiame|navega|navegar|(?:me )?puedes llevar(?:me)?|(?:muestrame|abre(?:me)?|dame|ponme|pon) (?:el camino|la ruta)|(?:el )?camino|ruta|como llego|como llegar|como llegamos|como me voy|como puedo llegar|como se llega) (?:para (?:ir|llegar) )?(?:hasta |hacia )?(a la|a el|al|a|hasta|hacia) (.+?)(?: (?:en|con|por) \#(apps))?$"#,
            #"^(?:abre(?:me)?|usa|pon|ponme) \#(apps) (?:para (?:ir|llegar|irme|llegar) )?(a la|al|a|hasta|hacia|para) (.+)$"#,
            #"^(?:(?:me )?(?:puedes|podrias) )?(?:pide|pideme|pedir|pedirme|quiero|necesito|consigueme|llama) (?:un )?(uber) (?:para (?:ir|irme|llegar) )?(a la|al|a|hasta|hacia|para) (.+)$"#,
        ]
        for (index, pattern) in patterns.enumerated() {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let plain = AboutMe.fold(text)
            // Sin tildes el largo es el mismo letra a letra: el lugar se saca del texto como se escribió.
            guard plain.count == text.count, let match = regex.firstMatch(in: plain, range: NSRange(plain.startIndex..., in: plain)) else { continue }
            func part(_ group: Int, of source: String) -> String? {
                guard let range = Range(match.range(at: group), in: plain) else { return nil }
                let from = plain.distance(from: plain.startIndex, to: range.lowerBound), length = plain.distance(from: range.lowerBound, to: range.upperBound)
                let start = source.index(source.startIndex, offsetBy: from)
                return String(source[start..<source.index(start, offsetBy: length)])
            }
            let (article, place, app) = index == 0 ? (part(1, of: plain), part(2, of: text), part(3, of: plain)) : (part(2, of: plain), part(3, of: text), part(1, of: plain))
            guard let place = place?.trimmingCharacters(in: .whitespaces), !place.isEmpty, isPlace(place, after: article ?? "") else { return nil }
            return .route((article == "a la" ? "la " : ["al", "a el"].contains(article) ? "el " : "") + place, named(app))
        }
        return nil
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
        if plain.range(of: #"^(?:fin\b|final|tiempo|ser\b|un |una |acuerdo|esa?\b|eso\b|mi meta|mis metas|meta\b|hora\b|las? \d|\d|tener|estar|todo\b|cero|nada\b|conclusion|entender|poder\b|saber\b)"#, options: .regularExpression) != nil { return false }
        // Dos pedidos en uno, o con su hora: eso se conversa.
        return plain.range(of: #"\b(?:y (?:avisa|recuerda|agenda|anota|dile|despues|luego)|porque|si |que |cuando|a las? (?:\d|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce))"#, options: .regularExpression) == nil
    }
}
