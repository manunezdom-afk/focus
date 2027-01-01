import Foundation

/// Lo que a Focus le sirve saber de una persona. El servidor usa los mismos temas y
/// las mismas claves (`api/_lib/knowMe.js`): «gente_tomas» es del tema gente.
enum AboutTopic: String, CaseIterable, Identifiable {
    case ocupacion, lugar, metas, energia, horario, gente, gustos, ritmo, cuesta, libre

    struct Option: Identifiable, Equatable {
        let id: String
        let label: String
        /// Cómo lo recuerda Focus, en segunda persona.
        let value: String
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ocupacion: return "A qué te dedicas"
        case .lugar: return "Dónde vives"
        case .metas: return "Lo que quieres lograr"
        case .energia: return "Cuándo rindes mejor"
        case .horario: return "Tus horas ocupadas"
        case .gente: return "Personas importantes"
        case .gustos: return "Lo que te gusta"
        case .ritmo: return "Tu día"
        case .cuesta: return "Lo que te cuesta"
        case .libre: return "Lo que quieres dejar libre"
        }
    }

    var symbol: String {
        switch self {
        case .ocupacion: return "briefcase"
        case .lugar: return "mappin.and.ellipse"
        case .metas: return "flag"
        case .energia: return "bolt"
        case .horario: return "calendar"
        case .gente: return "person.2"
        case .gustos: return "heart"
        case .ritmo: return "sun.horizon"
        case .cuesta: return "tortoise"
        case .libre: return "leaf"
        }
    }

    var question: String {
        switch self {
        case .ocupacion: return "¿A qué te dedicas?"
        case .lugar: return "¿En qué ciudad vives?"
        case .metas: return "¿Qué te gustaría lograr en los próximos meses?"
        case .energia: return "¿En qué momento del día rindes mejor?"
        case .horario: return "¿Qué horas tienes siempre ocupadas?"
        case .gente: return "¿Quiénes son las personas más importantes para ti?"
        case .gustos: return "¿Qué te gusta hacer en tu tiempo libre?"
        case .ritmo: return "¿A qué hora te levantas y a qué hora te duermes?"
        case .cuesta: return "¿Qué es lo que más te cuesta en el día a día?"
        case .libre: return "¿Qué prefieres dejar siempre libre?"
        }
    }

    /// Para qué sirve contestar.
    var purpose: String {
        switch self {
        case .ocupacion: return "Para entender de qué hablas cuando anotas algo."
        case .lugar: return "Para recomendarte lugares cerca y tener en cuenta los feriados. Basta con la ciudad, sin tu dirección."
        case .metas: return "Para proponerte pasos concretos, y no solo recordarte cosas."
        case .energia: return "Para poner ahí lo que pide más cabeza."
        case .horario: return "Para no proponerte nada encima."
        case .gente: return "Para saber de quién hablas cuando dices su nombre."
        case .gustos: return "Para darte ideas que te den ganas."
        case .ritmo: return "Para no escribirte ni proponerte nada mientras duermes."
        case .cuesta: return "Para ayudarte justo en eso."
        case .libre: return "Para cuidarlo cuando arme tus planes."
        }
    }

    var placeholder: String {
        switch self {
        case .ocupacion: return "Qué estudias o en qué trabajas"
        case .lugar: return "Por ejemplo: Viña del Mar"
        case .metas: return "Por ejemplo: titularme en marzo"
        case .energia: return "Algo más, si quieres"
        case .horario: return "Por ejemplo: clases de 10 a 13"
        case .gente: return "Su nombre"
        case .gustos: return "Otra cosa que te guste"
        case .ritmo: return "Por ejemplo: el domingo, más tarde"
        case .cuesta: return "Dilo con tus palabras"
        case .libre: return "Por ejemplo: los jueves en la noche"
        }
    }

    /// Una sola respuesta calza, o varias a la vez.
    var takesOne: Bool { [.ocupacion, .energia, .horario].contains(self) }

    var category: NovaMemoryCategory {
        switch self {
        case .ocupacion: return .academicContext
        case .metas: return .projectContext
        case .gente: return .personAlias
        case .lugar, .gustos, .cuesta: return .preference
        case .energia, .horario, .ritmo, .libre: return .schedulingRule
        }
    }

    var options: [Option] {
        func option(_ id: String, _ label: String, _ value: String) -> Option { Option(id: id, label: label, value: value) }
        switch self {
        case .ocupacion: return [
            option("estudio", "Estudio", "Estudias"), option("trabajo", "Trabajo", "Trabajas"),
            option("ambas", "Estudio y trabajo", "Estudias y trabajas"),
            option("negocio", "Tengo mi negocio", "Tienes tu propio negocio"),
            option("casa", "Cuido mi casa y mi familia", "Te dedicas a tu casa y tu familia"),
            option("busco", "Busco trabajo", "Estás buscando trabajo"), option("jubilacion", "Me jubilé", "Ya te jubilaste")]
        case .metas: return [
            option("estudios", "Avanzar en mis estudios", "Quieres avanzar en tus estudios"),
            option("trabajo", "Crecer en mi trabajo", "Quieres crecer en tu trabajo"),
            option("proyecto", "Sacar adelante un proyecto", "Quieres sacar adelante un proyecto propio"),
            option("ejercicio", "Hacer ejercicio", "Quieres hacer ejercicio seguido"),
            option("orden", "Organizarme mejor", "Quieres organizarte mejor"),
            option("aprender", "Aprender algo nuevo", "Quieres aprender algo nuevo"),
            option("descanso", "Descansar más", "Quieres descansar más"),
            option("familia", "Pasar más tiempo con mi familia y amigos", "Quieres pasar más tiempo con tu familia y tus amigos")]
        case .energia: return [
            option("manana", "En la mañana", "Rindes mejor en la mañana"),
            option("mediodia", "Al mediodía", "Rindes mejor al mediodía"),
            option("tarde", "En la tarde", "Rindes mejor en la tarde"),
            option("noche", "En la noche", "Rindes mejor en la noche"),
            option("depende", "Depende del día", "Tu mejor momento cambia según el día")]
        case .horario: return [
            option("completo", "Lunes a viernes, todo el día", "Tienes ocupado de lunes a viernes, todo el día"),
            option("mananas", "Las mañanas", "Tienes ocupadas las mañanas de lunes a viernes"),
            option("tardes", "Las tardes", "Tienes ocupadas las tardes de lunes a viernes"),
            option("turnos", "Trabajo por turnos", "Trabajas por turnos"),
            option("cambia", "Cambia cada semana", "Tus horas ocupadas cambian cada semana"),
            option("flexible", "Manejo mi tiempo", "Manejas tu propio tiempo")]
        case .gustos: return [
            option("deporte", "Hacer deporte", "Te gusta hacer deporte"), option("musica", "Escuchar música", "Te gusta escuchar música"),
            option("series", "Series y películas", "Te gustan las series y las películas"), option("leer", "Leer", "Te gusta leer"),
            option("cocinar", "Cocinar", "Te gusta cocinar"), option("amigos", "Salir con amigos", "Te gusta salir con tus amigos"),
            option("aire", "Estar al aire libre", "Te gusta estar al aire libre"), option("juegos", "Los videojuegos", "Te gustan los videojuegos"),
            option("viajar", "Viajar", "Te gusta viajar"), option("arte", "Crear cosas", "Te gusta crear cosas")]
        case .cuesta: return [
            option("empezar", "Empezar las cosas", "Te cuesta empezar las cosas"),
            option("recordar", "Acordarme de todo", "Te cuesta acordarte de todo"),
            option("puntual", "Llegar a la hora", "Te cuesta llegar a la hora"),
            option("concentrarse", "Concentrarme", "Te cuesta concentrarte"),
            option("decirno", "Decir que no", "Te cuesta decir que no"),
            option("terminar", "Terminar lo que empiezo", "Te cuesta terminar lo que empiezas"),
            option("descansar", "Descansar", "Te cuesta descansar")]
        case .libre: return [
            option("domingos", "Los domingos", "Prefieres dejar libres los domingos"),
            option("finde", "Los fines de semana", "Prefieres dejar libres los fines de semana"),
            option("noches", "Las noches", "Prefieres dejar libres las noches"),
            option("almuerzo", "La hora de almuerzo", "Prefieres dejar libre la hora de almuerzo"),
            option("nada", "Nada en especial", "No necesitas dejar libre ningún momento fijo")]
        case .lugar, .gente, .ritmo: return []
        }
    }

    /// Cómo se reconoce en lo que ya se sabía antes de los temas, o si lo contó conversando.
    private var evidence: String {
        switch self {
        case .ocupacion: return #"\b(?:estudias|trabajas (?:en|de|como|para)|te dedicas|eres (?:estudiante|profesor\w*|enfermer\w*|medic\w*|abogad\w*|ingenier\w*|disenador\w*|periodista|vendedor\w*|contador\w*))\b"#
        case .lugar: return #"\bvives en (?!(?:un|una|tu)\b|(?:(?:la|el) )?(?:casa|depto|departamento|edificio|pieza|residencia|campo|pareja|familia)\b)"#
        case .metas: return #"\b(?:quieres (?!evitar|que)|tu meta|te gustaria (?:lograr|aprender|terminar))"#
        case .energia: return #"\b(?:rindes|te concentras|prefieres (?:estudiar|trabajar|entrenar|hacer|ir)\b.*\b(?:manana|tarde|noche|temprano))\b"#
        case .horario: return #"\b(?:turnos?|trabajas de (?=\D{0,12}\d|lunes|noche|dia\b)|tienes (?:clases|ocupad\w+)|entras a|de lunes a)\b"#
        case .gente: return #"\b(?:tus? (?:herman|mama\b|papas?\b|madre|padre|hij|polol|novi[oa]|pareja|espos|abuel|ti[oa]s?\b|prim[oa]s?\b|jef[ea])|tu (?:mejor )?amig[oa]\b|personas importantes)"#
        case .gustos: return #"\b(?:te gustan?|te encantan?|disfrutas)\b"#
        case .ritmo: return #"\b(?:te (?:levantas|despiertas|duermes|acuestas)|levantarte|despertarte|dormirte|acostarte)\b[^.\n]{0,40}\d"#
        case .cuesta: return #"\b(?:te cuesta|se te olvida|postergas|dejas (?:todo )?para)\b"#
        case .libre: return #"\b(?:prefieres (?:dejar|no)|(?<!aire )(?<!tiempo )libres?)\b"#
        }
    }

    static func named(in key: String) -> AboutTopic? {
        guard let name = AboutMe.fold(key).split(whereSeparator: { "_ :-".contains($0) }).first else { return nil }
        return AboutTopic(rawValue: String(name)) ?? AboutTopic(rawValue: name + "s")
    }

    /// Ese recuerdo contesta este tema, aunque se guarde en otro: «eres enfermera y trabajas por turnos».
    func isCovered(by memory: NovaMemory) -> Bool {
        let named = AboutTopic.named(in: memory.key), value = AboutMe.fold(memory.value)
        if named == self { return true }
        // «Te gusta estar al aire libre» es un gusto: no contesta qué quiere dejar libre. Solo lo que
        // hace y sus horas se dicen juntos.
        let schedule: [AboutTopic] = [.ocupacion, .horario, .ritmo]
        if let named, !(schedule.contains(named) && schedule.contains(self)) { return false }
        // «Quieres levantarte a las 6» es una meta, no la hora a la que se levanta.
        if self == .ritmo, AboutMe.isWish(value) { return false }
        return value.range(of: evidence, options: .regularExpression) != nil
    }

    static func of(_ memory: NovaMemory) -> AboutTopic? {
        if let named = named(in: memory.key) { return named }
        if memory.category == .personAlias { return .gente }
        if memory.category == .courseAlias { return .ocupacion }
        return allCases.first { $0.isCovered(by: memory) }
    }
}

/// Quién es alguien para la persona. Con su nombre: «Fran es tu hermana».
enum Relation: String, CaseIterable, Identifiable {
    case pareja = "pareja", mama = "mamá", papa = "papá", hermana = "hermana", hermano = "hermano", hija = "hija", hijo = "hijo"
    case amiga = "amiga", amigo = "amigo", jefa = "jefa", jefe = "jefe", colega = "colega"
    var id: String { rawValue }
    var label: String { "Mi " + rawValue }
}

/// Lo que Focus sabe de la persona, ordenado por tema.
struct AboutMe {
    let known: [AboutTopic: [NovaMemory]]
    let others: [NovaMemory]
    /// Nombres que aparecen en su agenda y nadie ha dicho quiénes son.
    let strangers: [NovaMemory]
    let missing: [AboutTopic]

    init(_ memories: [NovaMemory]) {
        // Los temas que sigue tienen su propia página: no son algo que Focus sepa de ella.
        let sorted = memories.filter { !FollowedTopics.isTopic(key: $0.key) }.sorted { $0.createdAt < $1.createdAt }
        let told = sorted.filter { !$0.isOnlyAName }
        var known: [AboutTopic: [NovaMemory]] = [:], others: [NovaMemory] = []
        for memory in told {
            if let topic = AboutTopic.of(memory) { known[topic, default: []].append(memory) } else { others.append(memory) }
        }
        self.known = known
        self.others = others
        let people = Self.fold((known[.gente] ?? []).map { $0.key.replacingOccurrences(of: "_", with: " ") + " " + $0.value }.joined(separator: " "))
        // Por palabra completa: «Ana» también está dentro de «hermana».
        strangers = sorted.filter { memory in
            memory.isOnlyAName && people.range(of: #"\b"# + NSRegularExpression.escapedPattern(for: Self.fold(memory.value)) + #"\b"#, options: .regularExpression) == nil
        }
        missing = AboutTopic.allCases.filter { topic in !told.contains(where: topic.isCovered) }
    }

    static let topicCount = AboutTopic.allCases.count
    var answered: Int { Self.topicCount - missing.count }
    var isEmpty: Bool { known.isEmpty && others.isEmpty && strangers.isEmpty }
    /// «Te conoce en 5 de 10 temas». Un nombre suelto de la agenda todavía no es conocerla.
    var summary: String {
        if missing.isEmpty { return "Te conoce bien" }
        return answered == 0 ? "Todavía no te conoce" : "Te conoce en \(answered) de \(Self.topicCount) temas"
    }

    // MARK: - Contado de corrido

    /// «Estudias y trabajas. Vives en La Serena. Te gusta leer, cocinar y viajar.» Solo lo que ya está dicho en segunda persona: lo
    /// que alguien escribió con sus palabras se lee abajo, tal cual. Lo que se guarda solo en el iPhone tampoco va.
    var portrait: String? {
        let order: [AboutTopic] = [.ocupacion, .lugar, .gente, .metas, .energia, .gustos, .cuesta, .libre]
        let lines = order.compactMap { topic -> String? in
            let told = (known[topic] ?? []).filter { !NovaMemoryPrivacy.isSensitive(key: $0.key, value: $0.value) }
                .map { $0.value.trimmingCharacters(in: CharacterSet(charactersIn: ". ")) }.filter(Self.speaksToThem)
            return Self.joined(Array(told.suffix(3)))
        }
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }

    /// «Vives en…», «Te gusta…», «Fran es tu hermana». «Clases de 10 a 13» y «Tengo un perro», no.
    private static func speaksToThem(_ value: String) -> Bool {
        guard value.count <= 90, !value.contains(where: ".:;\n".contains), value != "No necesitas dejar libre ningún momento fijo" else { return false }
        if isSomeone(value) { return true }
        let first = fold(value).split(separator: " ").first.map(String.init) ?? ""
        return ["te", "tu", "tus", "estudias", "trabajas", "vives", "quieres", "rindes", "prefieres", "tienes", "manejas", "eres", "estas", "haces", "cuidas", "sueles", "entrenas"].contains(first)
    }

    /// «Fran es tu hermana»: empieza con un nombre, que conserva su mayúscula.
    private static func isSomeone(_ value: String) -> Bool { value.range(of: #"^\p{Lu}[\p{L} ]{1,40} es tu \p{L}"#, options: .regularExpression) != nil }

    /// «Te gusta leer», «Te gusta cocinar» → «Te gusta leer y cocinar.» Lo que se repite al partir se dice una vez.
    static func joined(_ lines: [String]) -> String? {
        guard let first = lines.first else { return nil }
        let leads = ["Te gusta ", "Te gustan ", "Te cuesta ", "Quieres ", "Prefieres dejar libres ", "Prefieres dejar libre ", "Prefieres "]
        var parts: [(lead: String, rest: [String])] = []
        for line in lines {
            let lead = leads.first { line.hasPrefix($0) } ?? "", rest = String(line.dropFirst(lead.count))
            if !lead.isEmpty, let same = parts.firstIndex(where: { $0.lead == lead }) { parts[same].rest.append(rest) } else { parts.append((lead, [rest])) }
        }
        let told = parts.enumerated().map { index, part in
            let text = part.lead + ListFormatter.localizedString(byJoining: part.rest)
            return index == 0 || isSomeone(text) ? text : text.prefix(1).lowercased() + text.dropFirst()
        }
        guard told.count > 1 else { return (told.first ?? first) + "." }
        return ListFormatter.localizedString(byJoining: told) + "."
    }

    /// Lo que anotó conversando en la última semana: se ve al lado, para corregirlo si no era así.
    static func learnt(_ memory: NovaMemory, now: Date = Date(), calendar: Calendar = .current) -> String? {
        guard memory.source != NovaMemory.answerSource, !memory.isOnlyAName else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: memory.createdAt), to: calendar.startOfDay(for: now)).day ?? 99
        switch days {
        case 0: return "Lo anotó hoy"
        case 1: return "Lo anotó ayer"
        case 2...6: return "Lo anotó el " + memory.createdAt.formatted(.dateTime.weekday(.wide)).lowercased()
        default: return nil
        }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es")).lowercased()
    }

    /// «Quieres levantarte a las 6», «te cuesta dormirte a las 11»: no es lo que hace.
    static func isWish(_ folded: String) -> Bool {
        folded.range(of: #"\b(?:quieres|quisieras|te cuesta|te gustaria|tu meta|te propusiste|intentas|deberias)\b"#, options: .regularExpression) != nil
    }

    // MARK: - Lo que cambia

    /// Lo último que dijo va primero. «Los sábados me levanto a las 11» no es su día normal.
    private var rhythm: String {
        let topics: [AboutTopic] = [.ritmo, .ocupacion, .horario]
        let latest: [NovaMemory] = topics.flatMap { known[$0] ?? [] }.sorted { $0.updatedAt > $1.updatedAt }
        // «Los lunes te levantas a las 5» tampoco: borraba la hora de siempre. «De lunes a viernes», sí.
        let week = #"\b(?:lunes|martes) a (?:jueves|viernes|sabado|domingo)\b"#
        let oneDay = #"\b(?:fin(?:es)? de semana|lunes|martes|miercoles|jueves|viernes|sabados?|domingos?|feriados?|vacaciones)\b"#
        let usual: [String] = latest.map { Self.fold($0.value) }.filter { line in
            let rest = line.replacingOccurrences(of: week, with: "", options: .regularExpression)
            return !Self.isWish(line) && rest.range(of: oneDay, options: .regularExpression) == nil
        }
        return usual.joined(separator: "\n")
    }

    private static func minutes(_ pattern: String, in text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let hourRange = Range(match.range(at: 1), in: text), let hour = Int(text[hourRange]), hour <= 24 else { return nil }
        let rest = Range(match.range(at: 2), in: text).flatMap { Int(text[$0]) } ?? 0
        return hour % 24 * 60 + rest
    }

    /// «Te levantas temprano y te acuestas a las 11», «…y entras a las 8»: esa hora es de otra cosa.
    private static let upToTheHour = #"\b(?:(?!\b(?:te (?:duermes|acuestas|levantas|despiertas)|dormirte|acostarte|levantarte|despertarte|entras|sales|trabajas|empiezas|tienes)\b)[^.\n]){0,40}?\b(?:las?|tipo) (\d{1,2})(?::(\d{2}))?"#

    var wakesAt: Int? {
        Self.minutes(#"\b(?:te (?:levantas|despiertas)|levantarte|despertarte)"# + Self.upToTheHour, in: rhythm)
    }
    var sleepsAt: Int? {
        let verb = #"\b(?:te (?:duermes|acuestas)|dormirte|acostarte)"#
        guard let found = Self.minutes(verb + Self.upToTheHour, in: rhythm) else { return nil }
        // «Te acuestas a las 11» es de noche. «09:00» y «11:00» ya vienen en 24 horas.
        let isSpoken = rhythm.range(of: verb + Self.upToTheHour + #"(?<=\D(?:[7-9]|1[0-2]))(?!:|\d)"#, options: .regularExpression) != nil
        return isSpoken && (7 * 60...12 * 60).contains(found) ? (found + 12 * 60) % (24 * 60) : found
    }

    /// Entre qué minutos del día se le propone algo. Un rato para partir y otro para terminar.
    /// Quien trabaja de noche no cabe en un solo tramo: queda lo de siempre.
    func hours(from opening: Int, to closing: Int) -> (open: Int, close: Int) {
        var open = opening, close = closing
        if let wakesAt, (4 * 60...12 * 60).contains(wakesAt) { open = min((wakesAt + 45 + 29) / 30 * 30, 13 * 60) }
        if let sleepsAt {
            let night = sleepsAt <= 3 * 60 ? 24 * 60 : sleepsAt >= 20 * 60 ? sleepsAt : nil
            if let night { close = max(19 * 60, min(night - 60, 22 * 60)) }
        }
        return (open, close)
    }

    /// «Prefieres dejar libres los domingos»: ese día Focus no reparte pendientes.
    func keepsFree(_ day: Date, calendar: Calendar) -> Bool {
        let weekday = calendar.component(.weekday, from: day)
        return (known[.libre] ?? []).contains { Self.keptDays(Self.fold($0.value)).contains(weekday) }
    }

    /// «Vives en Viña del Mar, Chile» → «Viña del Mar, Chile».
    var home: String? {
        guard let said = known[.lugar]?.max(by: { $0.updatedAt < $1.updatedAt })?.value else { return nil }
        return said.range(of: "vives en ", options: .caseInsensitive).map { String(said[$0.upperBound...]) } ?? said
    }
    /// Solo la ciudad, para nombrarla en una frase.
    var city: String? {
        guard let name = home?.prefix(while: { !",.;(".contains($0) }).trimmingCharacters(in: .whitespaces) else { return nil }
        return name.isEmpty || name.count > 40 ? nil : Self.placeName(name)
    }

    /// «la serena» → «La Serena», «Viña del mar» → «Viña del Mar». Si ya trae otra mayúscula, queda como lo escribió.
    static func placeName(_ text: String) -> String {
        guard text.dropFirst() == text.dropFirst().lowercased() else { return text }
        let joins: Set = ["de", "del", "la", "las", "los", "el", "y"]
        return text.split(separator: " ").enumerated().map { index, word in
            index > 0 && joins.contains(String(word)) ? String(word) : word.prefix(1).uppercased() + word.dropFirst()
        }.joined(separator: " ")
    }

    /// Lo que Focus hace distinto con lo que ya sabe.
    var effects: [String] {
        var found: [String] = []
        if wakesAt != nil {
            let open = hours(from: 8 * 60, to: 21 * 60).open
            found.append("No te propone nada antes de las \(open / 60):\(String(format: "%02d", open % 60)).")
        }
        if let bestPart { found.append("Pone lo más difícil \(bestPart.name).") }
        if known[.metas] != nil { found.append("Te propone pasos para lo que quieres lograr.") }
        // «Manejo mi tiempo» no trae horas que cuidar.
        if !busyBlocks.isEmpty { found.append("Cuida tus horas ocupadas.") }
        if let city { found.append("Te recomienda lugares cerca de \(city).") }
        if let person = known[.gente]?.compactMap(\.personName).last { found.append("Sabe quién es \(person).") }
        if keepsSomethingFree { found.append("Respeta lo que quieres dejar libre.") }
        if known[.gustos] != nil { found.append("Te da ideas según lo que te gusta.") }
        if known[.cuesta] != nil { found.append("Te ayuda en lo que más te cuesta.") }
        return found
    }
}

extension NovaMemory {
    static let answerSource = "about_me"

    /// Focus lo leyó en un título («Almuerzo con Ana») y no sabe nada más.
    var isOnlyAName: Bool {
        source.hasPrefix("inferred") && category == .personAlias && AboutMe.fold(value) == AboutMe.fold(key)
    }

    /// «Fran es tu hermana» → «Fran».
    var personName: String? {
        guard let range = value.range(of: #" es tu "#), range.lowerBound > value.startIndex else { return nil }
        let name = value[..<range.lowerBound]
        return name.count <= 40 && name.first?.isUppercase == true ? String(name) : nil
    }
}

// MARK: - Guardar lo que contesta

extension NovaMemoryStore {
    /// Lo que cabe en un recuerdo: el servidor recibe hasta 240 con su clave.
    static let longest = 180

    enum AnswerProblem: Error {
        case secret, tooLong, notSaved

        static func message(_ error: Error) -> String {
            switch error as? AnswerProblem {
            case .secret: return "Eso parece una clave o un dato de pago. Focus no guarda ese tipo de datos."
            case .tooLong: return "Es muy largo para guardarlo entero. Déjalo en \(NovaMemoryStore.longest) letras o menos."
            default: return "No pude guardarlo en este iPhone. Libera espacio e inténtalo de nuevo."
            }
        }
    }

    static func answerKey(_ topic: AboutTopic, _ detail: String) -> String {
        let clean = AboutMe.fold(detail).split { !$0.isLetter && !$0.isNumber }.joined(separator: "_")
        return topic.rawValue + "_" + String(clean.prefix(40))
    }

    static func tidy(_ text: String) -> String {
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return flat.prefix(1).uppercased() + flat.dropFirst()
    }

    private func keep(_ topic: AboutTopic, _ detail: String, _ value: String) throws {
        try store(topic.category, Self.answerKey(topic, detail), value)
    }

    private func store(_ category: NovaMemoryCategory, _ key: String, _ value: String) throws {
        // Una clave o el número de una tarjeta no se guardan nunca.
        guard NovaMemoryPrivacy.canRemember(value, userText: "recuerda que") else { throw AnswerProblem.secret }
        // Cortarlo sin decirlo perdía el final.
        guard value.count <= Self.longest else { throw AnswerProblem.tooLong }
        upsert(NovaMemory(category: category, key: key, value: value, source: NovaMemory.answerSource))
        guard lastPersistenceSucceeded else { throw AnswerProblem.notSaved }
    }

    private func remove(_ memory: NovaMemory) throws {
        delete(id: memory.id)
        guard lastPersistenceSucceeded else { throw AnswerProblem.notSaved }
    }

    /// La misma clave con otro dato lo pisaba: «ballet los lunes» se perdía al agregar «ballet los viernes».
    private func freeKey(_ base: String, for value: String) -> String {
        let taken = Dictionary(activeMemories.map { ($0.key, $0.value) }, uniquingKeysWith: { first, _ in first })
        return ([base] + (2...99).map { "\(base)_\($0)" }).first { key in taken[key].map { AboutMe.fold($0) == AboutMe.fold(value) } ?? true } ?? base
    }

    private func drop(_ topic: AboutTopic, _ detail: String) throws {
        let key = Self.answerKey(topic, detail)
        for memory in activeMemories where memory.key == key { try remove(memory) }
    }

    /// Esta opción ya está guardada, aunque la haya contado conversando y tenga otra clave.
    private func holds(_ option: AboutTopic.Option, _ topic: AboutTopic, _ memory: NovaMemory) -> Bool {
        memory.key == Self.answerKey(topic, option.id) || AboutTopic.of(memory) == topic && AboutMe.fold(memory.value) == AboutMe.fold(option.value)
    }

    /// En lo que tiene una sola respuesta, lo que contó con otras palabras: se muestra escrito para
    /// cambiarlo ahí mismo. Si no, la respuesta nueva quedaba al lado de la anterior.
    private func toldOtherwise(_ topic: AboutTopic) -> [NovaMemory] {
        guard topic.takesOne else { return [] }
        // Solo lo que cabe entero en el campo: lo que no se muestra no se cambia ni se borra.
        var length = activeMemories.first { $0.key == Self.answerKey(topic, "propio") }.map { $0.value.count + 2 } ?? 0
        return activeMemories.filter { memory in
            guard AboutTopic.of(memory) == topic, memory.category != .courseAlias, memory.key != Self.answerKey(topic, "propio"),
                  !topic.options.contains(where: { holds($0, topic, memory) }) else { return false }
            guard length + memory.value.count <= Self.longest else { return false }
            length += memory.value.count + 2
            return true
        }
    }

    /// Las opciones elegidas y lo escrito. Lo que se desmarcó se olvida.
    func answer(_ topic: AboutTopic, options chosen: Set<String>, own: String) throws {
        if topic == .lugar { return try answerHome(own) }
        let text = Self.tidy(own), before = toldOtherwise(topic)
        if !text.isEmpty { try keep(topic, "propio", text) } else { try drop(topic, "propio") }
        for memory in before { try remove(memory) }
        for option in topic.options {
            let saved = activeMemories.filter { holds(option, topic, $0) }
            // Lo que ya estaba se deja como está: puede haberlo corregido a mano.
            if !chosen.contains(option.id) { for memory in saved { try remove(memory) } }
            else if saved.isEmpty { try keep(topic, option.id, option.value) }
        }
    }

    func chosen(_ topic: AboutTopic) -> (options: Set<String>, own: String) {
        if topic == .lugar { return ([], AboutMe(activeMemories).home ?? "") }
        let saved = activeMemories
        let options = topic.options.filter { option in saved.contains { holds(option, topic, $0) } }
        let own = [saved.first { $0.key == Self.answerKey(topic, "propio") }?.value].compactMap { $0 } + toldOtherwise(topic).map(\.value)
        return (Set(options.map(\.id)), own.joined(separator: ". "))
    }

    /// «viña del mar» o «vivo en Viña del Mar» → «Vives en Viña del Mar», con la misma clave que usa la IA.
    /// Se vive en un solo lugar: lo que se sabía antes se olvida.
    private func answerHome(_ text: String) throws {
        let said = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let place = Self.tidy(said.replacingOccurrences(of: #"^(?:(?:ahora )?viv(?:o|es) )?en (?=\S)"#, with: "", options: [.regularExpression, .caseInsensitive]))
        if !place.isEmpty { try store(AboutTopic.lugar.category, Self.answerKey(.lugar, "ciudad"), "Vives en \(place)") }
        for memory in activeMemories where AboutTopic.of(memory) == .lugar && (place.isEmpty || memory.key != Self.answerKey(.lugar, "ciudad")) { try remove(memory) }
    }

    func answerRhythm(wake: Int, sleep: Int, own: String) throws {
        func clock(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }
        try keep(.ritmo, "despertar", "Te levantas a las \(clock(wake))")
        try keep(.ritmo, "dormir", "Te duermes a las \(clock(sleep))")
        let text = Self.tidy(own)
        if !text.isEmpty { try keep(.ritmo, "propio", text) } else { try drop(.ritmo, "propio") }
        let keys = ["despertar", "dormir"].map { Self.answerKey(.ritmo, $0) }
        forgetOlderHours(than: activeMemories.filter { keys.contains($0.key) })
    }

    /// «Ahora me levanto a las 8»: la hora de antes se olvida, porque dos horas distintas se contradicen.
    /// Lo que además dice otra cosa («te levantas a las 6 y entras a trabajar a las 8») se queda.
    func forgetOlderHours(than saved: NovaMemory) { forgetOlderHours(than: [saved]) }

    private func forgetOlderHours(than saved: [NovaMemory]) {
        // Las dos juntas: «te levantas a las 6 y te duermes a las 22» lo reemplazan las dos horas nuevas.
        let new = AboutMe(saved), kept = Set(saved.map(\.id))
        for memory in activeMemories where !kept.contains(memory.id) {
            let old = AboutMe([memory]), facts = [old.wakesAt, old.sleepsAt].compactMap { $0 }.count
            let said = memory.value.ranges(of: /\b\d{1,2}(?::\d{2})?\b/).count
            guard facts > 0, said == facts, old.wakesAt == nil || new.wakesAt != nil, old.sleepsAt == nil || new.sleepsAt != nil else { continue }
            delete(id: memory.id)
        }
    }

    /// «Fran», hermana → «Fran es tu hermana». Sin parentesco, lo que haya escrito.
    /// `corrects`: volvió a la misma pregunta, así que habla de la misma persona.
    func answerPerson(_ name: String, relation: Relation?, detail: String = "", corrects: Bool = false) throws {
        let name = Self.tidy(name), detail = detail.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !name.isEmpty else { return }
        let value = relation.map { "\(name) es tu \($0.rawValue)" + (detail.isEmpty ? "" : ": \(detail)") } ?? (detail.isEmpty ? name : "\(name): \(detail)")
        var key = Self.answerKey(.gente, name)
        if !corrects, let known = activeMemories.first(where: { $0.key == key && !$0.isOnlyAName }), AboutMe.fold(known.value) != AboutMe.fold(name) {
            // Escribir solo su nombre no borra lo que ya se sabía de esa persona.
            if relation == nil, detail.isEmpty { return }
            if let relation {
                let same = AboutMe.fold(known.value).hasPrefix(AboutMe.fold("\(name) es tu \(relation.rawValue)"))
                if same, detail.isEmpty { return }
                // Su papá y su hermano se llaman Juan: son dos personas.
                if !same { key = Self.answerKey(.gente, "\(name) \(relation.rawValue)") }
            } else { key = freeKey(key, for: value) }
        }
        try store(.personAlias, key, value)
        for memory in activeMemories where memory.isOnlyAName && AboutMe.fold(memory.value) == AboutMe.fold(name) { delete(id: memory.id) }
    }

    /// Lo que contestó sobre alguien en esta visita, para corregirlo.
    func person(_ name: String) -> (memory: NovaMemory, relation: Relation?, detail: String)? {
        guard let known = activeMemories.first(where: { $0.key == Self.answerKey(.gente, name) && !$0.isOnlyAName }) else { return nil }
        let relation = Relation.allCases.first { known.value == "\(name) es tu \($0.rawValue)" || known.value.hasPrefix("\(name) es tu \($0.rawValue): ") }
        return (known, relation, known.value.range(of: ": ").map { String(known.value[$0.upperBound...]) } ?? "")
    }

    /// Lo que agrega a mano en «Lo que Focus sabe de ti».
    func addFact(_ text: String) throws {
        let value = Self.tidy(text)
        guard !value.isEmpty else { return }
        try store(.preference, freeKey("otro_" + Self.answerKey(.gustos, value).dropFirst("gustos_".count), for: value), value)
    }

    func correct(_ id: UUID, to text: String) throws {
        let value = Self.tidy(text)
        guard let memory = activeMemories.first(where: { $0.id == id }) else { return }
        guard !value.isEmpty else { return delete(id: id) }
        guard AboutMe.fold(value) != AboutMe.fold(memory.value) || value != memory.value else { return }
        // Una opción corregida deja de ser esa opción: «Hacer deporte» no puede seguir marcada
        // si ahora dice «Te gusta jugar fútbol los jueves».
        if let topic = AboutTopic.named(in: memory.key), let option = topic.options.first(where: { memory.key == Self.answerKey(topic, $0.id) }), option.value != value {
            let other = topic.options.first { AboutMe.fold($0.value) == AboutMe.fold(value) }
            let key = other.map { Self.answerKey(topic, $0.id) } ?? freeKey(Self.answerKey(topic, value), for: value)
            try store(memory.category, key, value)
            // «Música» por «musica» es la misma opción, con la misma clave: borrarla era perderla.
            if key != memory.key { try remove(memory) }
            return
        }
        // Quien corrige un nombre leído en la agenda ya está diciendo quién es.
        try store(memory.category, memory.isOnlyAName ? Self.answerKey(.gente, memory.key) : memory.key, value)
        if memory.isOnlyAName { try remove(memory) }
    }

    /// Contestó sin cuenta y acaba de entrar: sus respuestas siguen con ella, y no quedan
    /// para la próxima persona que use el iPhone sin cuenta.
    func takeAnswers() -> [NovaMemory] {
        let answers = activeMemories.filter { $0.source == NovaMemory.answerSource }
        for memory in answers { delete(id: memory.id) }
        return answers
    }

    func receive(_ answers: [NovaMemory]) {
        let keys = Set(activeMemories.map(\.key))
        for memory in answers.reversed() where !keys.contains(memory.key) { upsert(memory) }
    }
}
