import Foundation

/// Lo que la persona quiere que Focus mire por ella: su equipo, un artista, un torneo. Al preparar los
/// mensajes del día, el servidor busca en internet uno de esos temas y le escribe solo si viene o pasa algo.
/// Se guardan como recuerdos, con la clave `tema_…` que lee el servidor (`followedTopics` en `dayResearch.js`).
enum FollowedTopics {
    static let limit = 5
    static let longest = 60
    private static let prefix = "tema_", lead = "Tema que sigues: "

    /// Distingue «Inter», el equipo, de cualquier otro: viaja con el nombre, entre paréntesis.
    enum Kind: String, CaseIterable, Identifiable {
        case equipo, artista, serie, juego, torneo, otro
        var id: String { rawValue }

        var label: String {
            switch self {
            case .equipo: return "Un equipo"
            case .artista: return "Un artista"
            case .serie: return "Una serie o película"
            case .juego: return "Un videojuego"
            case .torneo: return "Una liga o torneo"
            case .otro: return "Otra cosa"
            }
        }

        var question: String {
            switch self {
            case .equipo: return "¿Qué equipo?"
            case .artista: return "¿Qué artista o banda?"
            case .serie: return "¿Qué serie o película?"
            case .juego: return "¿Qué videojuego?"
            case .torneo: return "¿Qué liga o torneo?"
            case .otro: return "¿Qué quieres seguir?"
            }
        }

        var symbol: String {
            switch self {
            case .equipo: return "figure.run"
            case .artista: return "music.mic"
            case .serie: return "film"
            case .juego: return "gamecontroller"
            case .torneo: return "trophy"
            case .otro: return "star"
            }
        }
    }

    struct Topic: Identifiable, Equatable {
        let id: UUID
        let name: String
        let kind: Kind
        let since: Date
        /// Tal como se guarda y se le envía al servidor.
        let line: String
    }

    static func isTopic(key: String) -> Bool { AboutMe.fold(key).hasPrefix(prefix) }

    static func all(_ memories: [NovaMemory]) -> [Topic] {
        memories.filter { isTopic(key: $0.key) }.sorted { $0.createdAt < $1.createdAt }.map { memory in
            let (name, kind) = read(memory.value)
            return Topic(id: memory.id, name: name, kind: kind, since: memory.createdAt, line: "\(memory.key): \(memory.value)")
        }
    }

    /// «Tema que sigues: Inter (equipo)» → «Inter», equipo.
    static func read(_ value: String) -> (name: String, kind: Kind) {
        var name = value
        if let range = name.range(of: #"^\s*tema que sigues:\s*"#, options: [.regularExpression, .caseInsensitive]) { name.removeSubrange(range) }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        guard name.hasSuffix(")"), let open = name.lastIndex(of: "("),
              let kind = Kind(rawValue: AboutMe.fold(String(name[name.index(after: open)...].dropLast()))) else { return (name, .otro) }
        return (name[..<open].trimmingCharacters(in: .whitespaces), kind)
    }

    static func value(_ name: String, _ kind: Kind) -> String { lead + name + (kind == .otro ? "" : " (\(kind.rawValue))") }

    /// El que toca mirar: primero el que nunca se ha mirado y después el que lleva más tiempo esperando.
    static func next(_ topics: [Topic], checked: [String: Date]) -> Topic? {
        topics.min { one, other in
            let first = checked[one.id.uuidString] ?? .distantPast, second = checked[other.id.uuidString] ?? .distantPast
            return first == second ? one.since < other.since : first < second
        }
    }

    /// Cuándo lo miró por última vez.
    static func status(_ topic: Topic, seen: [String: Date], now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let last = seen[topic.id.uuidString] else { return "Lo miro la próxima vez que prepare tus mensajes" }
        if calendar.isDate(last, inSameDayAs: now) { return "Lo miré hoy" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(last, inSameDayAs: yesterday) { return "Lo miré ayer" }
        return "Lo miré el \(DateFormatters.weekdayDay.string(from: last).lowercased())"
    }

    enum Problem: Error, Equatable {
        case tooMany, sensitive, tooLong, notSaved

        var message: String {
            switch self {
            case .tooMany: return "Ya sigo \(FollowedTopics.limit) temas por ti. Quita uno para agregar otro."
            case .sensitive: return "Ese tema no lo puedo seguir. Los de salud, dinero, política y religión quedan fuera, para que nunca salgan en un aviso."
            case .tooLong: return "Escribe solo el nombre, sin más detalles."
            case .notSaved: return "No pude guardarlo en este iPhone. Libera espacio e inténtalo de nuevo."
            }
        }
    }
}

extension NovaMemoryStore {
    /// Devuelve el tema que quedó, también si ya lo seguía.
    @discardableResult
    func follow(_ text: String, kind: FollowedTopics.Kind) throws -> FollowedTopics.Topic? {
        let name = Self.tidy(text).trimmingCharacters(in: CharacterSet(charactersIn: " .()"))
        guard !name.isEmpty else { return nil }
        let topics = FollowedTopics.all(activeMemories)
        if let known = topics.first(where: { AboutMe.fold($0.name) == AboutMe.fold(name) }) { return known }
        guard name.count <= FollowedTopics.longest else { throw FollowedTopics.Problem.tooLong }
        guard topics.count < FollowedTopics.limit else { throw FollowedTopics.Problem.tooMany }
        let key = "tema_" + Self.answerKey(.gustos, name).dropFirst("gustos_".count), value = FollowedTopics.value(name, kind)
        guard !NovaMemoryPrivacy.isSensitive(key: key, value: value) else { throw FollowedTopics.Problem.sensitive }
        let saved = upsert(NovaMemory(category: .preference, key: key, value: value, source: NovaMemory.answerSource))
        guard lastPersistenceSucceeded else { throw FollowedTopics.Problem.notSaved }
        return FollowedTopics.all([saved]).first
    }

    /// Para deshacer: vuelve tal como estaba, con su fecha.
    func unfollow(_ topic: FollowedTopics.Topic) -> NovaMemory? {
        guard let memory = activeMemories.first(where: { $0.id == topic.id }) else { return nil }
        delete(id: topic.id)
        return memory
    }
}
