import Foundation

/// Otra app de la persona que Focus puede leer para ayudarla mejor. Focus solo lee: nunca
/// crea, cambia ni borra nada ahí.
enum Connector: String, Codable, CaseIterable, Identifiable, Hashable {
    /// Los calendarios que ya están en el iPhone, con sus cuentas de Google, Outlook o iCloud.
    case calendar
    /// Google Calendar, directo con la cuenta de Google. Sus eventos se ven en la agenda.
    case google
    /// La app Recordatorios del iPhone.
    case reminders
    case todoist
    case notion
    case gmail

    var id: Self { self }

    /// Las que funcionan en esta versión. Lo que todavía no se puede conectar no se muestra ni se
    /// anuncia: Google Calendar aparece cuando Focus tiene su identificador de Google, y Gmail, además,
    /// cuando Google lo autorice.
    static var available: [Connector] {
        allCases.filter { connector in
            switch connector {
            case .google: return ConnectorAuth.googleID != nil || previewsGoogle
            case .gmail: return ConnectorAuth.googleID != nil && FocusConfig.gmailEnabled
            default: return true
            }
        }
    }

    private static var previewsGoogle: Bool {
        #if DEBUG
        return CommandLine.arguments.contains("--google-preview")
        #else
        return false
        #endif
    }

    var name: String {
        switch self {
        case .calendar: return Self.available.contains(.google) ? "Calendario del iPhone" : "Tu calendario"
        case .google: return "Google Calendar"
        case .reminders: return "Recordatorios"
        case .todoist: return "Todoist"
        case .notion: return "Notion"
        case .gmail: return "Gmail"
        }
    }

    var symbol: String {
        switch self {
        case .calendar: return "calendar"
        case .google: return "calendar.badge.clock"
        case .reminders: return "list.bullet"
        case .todoist: return "checkmark.circle"
        case .notion: return "doc.text"
        case .gmail: return "envelope"
        }
    }

    /// Una línea, para la lista.
    var summary: String {
        switch self {
        case .calendar: return Self.available.contains(.google) ? "Lo que ves en la app Calendario" : "Google, Outlook y iCloud, junto a tu día"
        case .google: return "Con tu cuenta de Google"
        case .reminders: return "Las listas de la app Recordatorios"
        case .todoist: return "Tus tareas y sus fechas"
        case .notion: return "Tus páginas y apuntes"
        case .gmail: return "Tus correos recientes"
        }
    }

    /// Lo que gana la persona.
    var promise: String {
        switch self {
        case .calendar: return "Tus reuniones y clases aparecen junto a lo que tienes en Focus, y el asistente las tiene en cuenta."
        case .google: return "Lo que tienes en Google aparece en tu agenda, y puedes preguntarle a Focus por lo que viene y por lo que ya pasó."
        case .reminders: return "Focus ve lo que ya anotaste en Recordatorios. No tienes que escribirlo dos veces."
        case .todoist: return "Focus ve tus tareas de Todoist y te ayuda a hacerles un espacio en tu semana."
        case .notion: return "Pregúntale a Focus por algo que escribiste en Notion y lo busca por ti."
        case .gmail: return "Focus ve lo que te llegó y te ayuda a que nada se quede sin responder o sin agendar."
        }
    }

    var reads: String {
        switch self {
        case .calendar: return "Tus eventos: el título, el día, la hora, el lugar, las notas y el enlace."
        case .google: return "Los eventos de tu calendario y de los que tienes a la vista en Google: el título, el día, la hora, el lugar, las notas y el enlace."
        case .reminders: return "Tus recordatorios sin hacer: el título, la lista, la fecha y la nota."
        case .todoist: return "Tus tareas sin hacer: el título, la fecha y la descripción."
        case .notion: return "Las páginas que puedes ver en el espacio que conectes, y solo cuando preguntas por algo de Notion."
        case .gmail: return "El asunto, quién escribe y las primeras líneas de los correos de los últimos días. Nunca los códigos de verificación."
        }
    }

    /// Qué sale del iPhone, a quién y cuándo. Es la explicación que acompaña al permiso.
    var sharing: String {
        switch self {
        case .calendar, .google: return "Cuando le escribes al asistente, o cuando Focus prepara tus mensajes del día, se envían a OpenAI el título, el día y la hora de tus próximos eventos. Si preguntas por algo que ya pasó, también los de eventos anteriores que puedan responderte. Nada más."
        case .reminders, .todoist: return "Cuando le escribes al asistente, lo que vence pronto y lo que tenga que ver con tu mensaje se envía a OpenAI para responderte. Lo demás se queda en tu iPhone."
        case .notion: return "Cuando preguntas por algo de Notion, tu pregunta va a Notion para buscarlo y lo que encuentra se envía a OpenAI para responderte."
        case .gmail: return "Cuando le escribes al asistente, los correos que tengan que ver con tu mensaje se envían a OpenAI para responderte. Los demás se quedan en tu iPhone."
        }
    }

    var examples: [String] {
        switch self {
        case .calendar: return ["¿A qué hora me desocupo mañana?", "¿Cuándo fue la última vez que fui al dentista?", "Mueve la reunión de las 11 a las 12"]
        case .google: return ["¿Cuándo fue la última vez que fui al dentista?", "¿Cuántas veces fui al gimnasio este mes?", "¿A qué hora me desocupo mañana?"]
        case .reminders: return ["¿Qué tengo pendiente en Recordatorios?", "Organiza mi semana con mis recordatorios"]
        case .todoist: return ["¿Qué vence esta semana en Todoist?", "Hazle un espacio mañana a lo más urgente de Todoist"]
        case .notion: return ["¿Qué anoté en Notion sobre el viaje?", "Resume mis apuntes de Notion de historia"]
        case .gmail: return ["¿Qué correos tengo que responder?", "¿Hay algo en mis correos que deba agendar?"]
        }
    }

    /// Todo menos el calendario del iPhone queda en la cuenta de Focus de la persona.
    var needsAccount: Bool { self != .calendar }
}

/// Algo que Focus leyó en otra app. Vive en la memoria del iPhone mientras la app está abierta:
/// no se guarda, no se sincroniza y nunca pasa a ser una memoria.
struct ConnectedItem: Identifiable, Hashable {
    let id: String
    let source: Connector
    let title: String
    /// Quién escribe, o la lista donde está.
    var from: String?
    var text: String?
    /// Para cuándo es. En un correo, cuándo llegó; en una página, la última edición.
    var date: Date?
    var hasTime = false

    /// Un correo y una página tienen fecha, pero no vencen.
    var isTask: Bool { source == .reminders || source == .todoist }
}

/// Lo que se le manda al asistente con un mensaje: solo lo que viene al caso.
struct ConnectedContext: Encodable, Equatable {
    struct Item: Encodable, Equatable {
        let id: String
        let source: String
        let title: String
        let from: String?
        let text: String?
        let date: String?
        let time: String?
    }

    var available: [String] = []
    var sources: [String] = []
    /// Conectadas, pero ahora no se pudieron leer: el asistente no puede decir «no tienes nada».
    var unavailable: [String] = []
    /// Conectadas, pero el permiso venció o lo quitaron: hay que conectarlas de nuevo.
    var expired: [String] = []
    /// Cuántas cosas hay en total, porque `items` son solo las más relevantes.
    var counts: [String: Int] = [:]
    var items: [Item] = []

    static let maximumItems = 12
    /// De lo que vence pronto pero nadie nombró van unas pocas, para que el asistente las tenga presentes.
    static let maximumUnasked = 5
    static let maximumLength = 4_500

    static func pick(_ all: [ConnectedItem], for question: ConnectedQuestion, now: Date, calendar: Calendar = .current) -> [ConnectedItem] {
        let scored = all.compactMap { item -> (item: ConnectedItem, score: Int)? in
            let score = question.score(item, now: now, calendar: calendar)
            return score > 0 ? (item, score) : nil
        }
        let sorted = scored.sorted { left, right in
            if left.score != right.score { return left.score > right.score }
            let a = left.item.date, b = right.item.date
            if a != b {
                // Lo que llegó, de lo más nuevo a lo más viejo. Lo que vence, desde hoy hacia los dos lados:
                // si no, una lista de atrasados deja fuera lo de hoy.
                guard left.item.isTask || right.item.isTask else { return (a ?? .distantPast) > (b ?? .distantPast) }
                let near = ConnectedQuestion.distance(a, now, calendar), far = ConnectedQuestion.distance(b, now, calendar)
                return near != far ? near < far : (a ?? .distantFuture) < (b ?? .distantFuture)
            }
            return (left.item.title, left.item.id) < (right.item.title, right.item.id)
        }
        var unasked = 0
        return sorted.filter { pair in
            guard pair.score == 1, !question.asksForPlans else { return true }
            unasked += 1
            return unasked <= maximumUnasked
        }.prefix(maximumItems).map(\.item)
    }

    static func describe(_ picked: [ConnectedItem], calendar: Calendar = .current) -> [Item] {
        var left = maximumLength, result: [Item] = []
        for (index, item) in picked.enumerated() {
            let title = clipped(item.title, 120) ?? "Sin título"
            let from = clipped(item.from, 80)
            left -= title.count + (from?.count ?? 0) + 40
            guard left > 0 else { break }
            let text = clipped(item.text, min(left, item.source == .notion ? 1_200 : 300))
            left -= text?.count ?? 0
            result.append(Item(id: "C\(index + 1)", source: item.source.rawValue, title: title, from: from, text: text,
                               date: item.date.map { day($0, calendar) }, time: item.hasTime ? item.date.map { clock($0, calendar) } : nil))
        }
        return result
    }

    private static func clipped(_ text: String?, _ limit: Int) -> String? {
        let words = (text ?? "").split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
        guard !words.isEmpty, limit > 0 else { return nil }
        return words.count <= limit ? words : String(words.prefix(max(limit - 1, 1))) + "…"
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

/// Un mensaje visto desde las conexiones: qué app nombra, de qué habla y si pregunta por lo que hay
/// que hacer. Solo elige qué contexto acompaña al mensaje; interpretar el mensaje es de la IA.
struct ConnectedQuestion {
    let text: String
    let words: [String]
    let mentions: Set<Connector>
    let asksForPlans: Bool

    /// `previous`: lo anterior que escribió la persona. «¿Y la segunda?» sigue hablando de lo mismo.
    init(_ message: String, previous: String? = nil) {
        let now = Self.normalized(message), before = Self.normalized(previous ?? "")
        text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        // Un mensaje corto se apoya en el anterior; uno largo ya dice de qué habla.
        let short = Self.significant(now).count <= 3
        words = Array(Set(Self.significant(now) + (short ? Self.significant(before) : [])))
        var named = Self.named(in: now)
        asksForPlans = Self.isAboutPlans(now)
        // La app se hereda solo si el mensaje se refiere a lo anterior: con Notion, la pregunta viaja a Notion.
        if named.isEmpty, short, !asksForPlans, Self.refersBack(now) { named = Self.named(in: before) }
        mentions = named
    }

    func score(_ item: ConnectedItem, now: Date, calendar: Calendar) -> Int {
        var score = 0
        let title = Self.significant(Self.normalized(item.title))
        let rest = Self.significant(Self.normalized([item.from, item.text].compactMap { $0 }.joined(separator: " ")))
        for word in words {
            if title.contains(where: { Self.alike($0, word) }) { score += 6 } else if rest.contains(where: { Self.alike($0, word) }) { score += 3 }
        }
        if mentions.contains(item.source) { score += 5 }
        guard item.isTask else { return score }
        if let due = item.date, namesMonth(of: due, calendar) { score += 5 }
        // Lo que venció hace meses y nadie marcó no es urgente: es ruido. Solo va si lo nombran.
        let near = item.date.map { calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: $0)).day ?? 0 }
        let asked = asksForPlans || mentions.contains(item.source)
        switch near {
        case .some(0): score += asked ? 4 : 1
        case .some(-1), .some(1): score += asked ? 3 : 1
        case .some(-7 ... -2): score += asked ? 2 : 1
        case .some(2...7): score += asked ? 2 : 0
        case .some(-30 ... -8): score += 1
        // «¿Qué tengo en enero?»: lo de más adelante también cuenta, detrás de lo próximo.
        case .some(8...90): score += asked ? 1 : 0
        case .some: break
        // Sin fecha también está por hacer.
        case .none: score += asksForPlans ? 1 : 0
        }
        return score
    }

    static let months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
    private func namesMonth(of date: Date, _ calendar: Calendar) -> Bool {
        words.contains(Self.months[calendar.component(.month, from: date) - 1])
    }

    /// Días que separan una fecha de hoy, sin importar para qué lado.
    static func distance(_ date: Date?, _ now: Date, _ calendar: Calendar) -> Int {
        guard let date else { return .max }
        return abs(calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? .max)
    }

    /// «¿Y la segunda?», «resúmelo»: sigue hablando de lo mismo. Un «gracias» o un pedido nuevo, no.
    private static func refersBack(_ text: String) -> Bool {
        // «A primera hora» y «a esa hora» son horarios, no «la primera» ni «esa».
        let words = text.replacingOccurrences(of: #"\b(?:primera|ultima|esa) hora\b"#, with: " ", options: .regularExpression)
            .split(whereSeparator: { !$0.isLetter }).map(String.init)
        return (words.first == "y" && text.contains("?")) || words.contains {
            ["eso", "esa", "ese", "esos", "esas", "ahi", "primera", "primero", "segunda", "segundo", "tercera", "tercero", "ultima", "ultimo",
             "dice", "dicen", "decia", "resumelo", "resumela", "resumemelo", "leelo", "leela", "leemelo", "leemela", "explicalo", "explicamelo", "detallalo"].contains($0)
        }
    }

    /// Si vale la pena esperar a que se lea esta app antes de contestar.
    func couldUse(_ connector: Connector) -> Bool {
        if mentions.contains(connector) { return true }
        guard mentions.isEmpty else { return false }
        return connector == .gmail || connector == .google ? false : asksForPlans
    }

    // MARK: - Palabras

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_CL")).lowercased()
    }

    static let common: Set<String> = [
        "para", "como", "pero", "porque", "cuando", "donde", "desde", "hasta", "sobre", "entre", "tengo", "tienes", "tiene",
        "quiero", "puedes", "puedo", "hacer", "algo", "todo", "toda", "todos", "todas", "este", "esta", "estos", "estas", "esto",
        "hola", "gracias", "favor", "manana", "semana", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo",
        "tarde", "noche", "hora", "horas", "dias", "agenda", "agendame", "agendar", "recuerdame", "acuerdame", "avisame", "dime", "ponme",
        "tarea", "tareas", "evento", "eventos", "recordatorio", "recordatorios", "correo", "correos", "gmail", "mail", "mails", "email",
        "notion", "todoist", "apuntes", "apunte", "pagina", "paginas", "nota", "notas", "lista", "listas", "pendiente", "pendientes",
        "focus", "cual", "cuales", "cuanto", "cuantos", "quien", "llego", "tener", "vence", "vencen", "queda", "quedan", "cosas"
    ]

    static func significant(_ normalized: String) -> [String] {
        normalized.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count >= 4 && !common.contains($0) }
    }

    /// «informe» e «informes», «compra» y «comprar».
    static func alike(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let root = min(a.count, b.count)
        guard root >= 5 else { return root == 4 && abs(a.count - b.count) <= 2 && (a.hasPrefix(b) || b.hasPrefix(a)) }
        return a.prefix(root - 1) == b.prefix(root - 1) && abs(a.count - b.count) <= 3
    }

    private static func named(in text: String) -> Set<Connector> {
        var found = Set<Connector>()
        func has(_ pattern: String) -> Bool { text.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }
        if has("recordatorios") { found.insert(.reminders) }
        if has("todoist") { found.insert(.todoist) }
        if has("notion|mis (?:apuntes|notas|paginas|documentos)|(?:anote|escribi|apunte) (?:en|sobre)") { found.insert(.notion) }
        if has("gmail|correos?|e-?mails?|bandeja de entrada") { found.insert(.gmail) }
        return found
    }

    private static func isAboutPlans(_ text: String) -> Bool {
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        if has("\\b(?:pendientes?|organiza\\w*|ordena\\w*|planific\\w*|prioriza\\w*|prioridad\\w*|urgentes?|atrasad\\w*|vencen?|por hacer|falta(?:n)?|resum(?!(?:em)?el[oa]\\b)\\w*|se me (?:olvida|pasa|esta olvidando))\\b") { return true }
        let asks = text.contains("?") || has("^\\W*(?:que|cual|cuales|cuando|cuanto|cuantos|como)\\b")
        return asks && has("\\b(?:hoy|manana|semana|dia|dias|tarde|noche|finde|mes|tareas?|tengo|hago|hacer)\\b")
    }
}

/// Lo que cambió en una actualización y vale la pena contar. Se muestra una sola vez a quien ya
/// usaba Focus; quien recién llega ve la bienvenida.
@MainActor
enum WhatsNew {
    /// La build donde se estrenó lo que cuenta la hoja.
    static let current = 74
    /// La que estrenó las conexiones: a quien viene de antes también se le cuentan.
    private static let connections = 63
    private static let key = "focus.v1.newsSeen"

    static func isPending(seen: Int, isNewPerson: Bool) -> Bool { !isNewPerson && seen < current }

    /// Al abrir la app, antes de mostrar nada. Quien todavía no pasó por la bienvenida no viene de otra versión.
    static func prepare(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: "focus.v1.hasSeenOnboarding") else { return }
        defaults.set(current, forKey: key)
    }

    /// Se pregunta antes de darlas por vistas.
    static func includesConnections(defaults: UserDefaults = .standard) -> Bool {
        #if DEBUG
        if CommandLine.arguments.contains("--whats-new") { return CommandLine.arguments.contains("--connections-preview") }
        #endif
        return includesConnections(seen: defaults.integer(forKey: key))
    }

    static func includesConnections(seen: Int) -> Bool { seen < connections }

    static func isPending(defaults: UserDefaults = .standard) -> Bool {
        #if DEBUG
        let arguments = CommandLine.arguments
        if arguments.contains("--whats-new") { return !shownInThisRun }
        if arguments.contains("--ui-testing") || AccountLab.requested { return false }
        #endif
        return isPending(seen: defaults.integer(forKey: key), isNewPerson: false)
    }

    static func markSeen(defaults: UserDefaults = .standard) {
        #if DEBUG
        shownInThisRun = true
        #endif
        defaults.set(current, forKey: key)
    }

    #if DEBUG
    private static var shownInThisRun = false
    #endif
}
