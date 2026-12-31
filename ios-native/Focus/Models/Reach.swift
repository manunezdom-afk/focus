import Foundation

/// A quién hay que llamar o escribirle, según el nombre de lo que se anotó: «Llamar a Ana», «Avisarle a Diego que no voy» (pedido
/// del dueño, 31-12-2026). Focus deja la llamada o la conversación a un toque: ni llama ni manda nada por su cuenta.
struct Reach: Equatable {
    enum Way: String, Equatable { case call, video, write }

    var way: Way
    /// Como lo dijo, sin «a»: «Ana», «mi mamá», «el dentista».
    let who: String
    /// El número que ya venía escrito: «Llamar al 600 123 4567».
    var number: String?

    /// «mi mamá» y «la mamá» son la misma persona.
    var key: String { Self.key(who) }
    static func key(_ who: String) -> String {
        let words = AboutMe.fold(who).split { !$0.isLetter && !$0.isNumber }.map(String.init), first = words.firstIndex { !owners.contains($0) } ?? words.endIndex
        return words[first...].joined(separator: " ")
    }

    /// «Ana», «tu mamá», «el dentista»: como se lo dice Focus.
    var name: String {
        var words = who.split(separator: " ").map(String.init)
        guard let first = words.first else { return who }
        switch AboutMe.fold(first) {
        case "mi": words[0] = "tu"
        case "mis": words[0] = "tus"
        default: break
        }
        return words.joined(separator: " ")
    }
    /// «a tu mamá», «al dentista».
    var to: String { Self.joined("a", name) }
    /// «de tu mamá», «del dentista».
    var of: String { Self.joined("de", name) }
    static func joined(_ word: String, _ name: String) -> String { name.hasPrefix("el ") ? "\(word == "a" ? "al" : "del") \(name.dropFirst(3))" : "\(word) \(name)" }

    // MARK: Leerlo del nombre

    private static let owners: Set<String> = ["mi", "mis", "tu", "tus", "su", "sus", "el", "la", "los", "las", "un", "una"]
    /// Lo que puede ir antes del verbo sin cambiarlo: «Tengo que llamar a Ana», «Volver a llamar al banco».
    private static let leads: Set<String> = ["tengo", "tienes", "que", "hay", "recordar", "recordarme", "recuerda", "recordatorio", "acordarme", "acordarse", "de", "no", "olvidar", "olvides", "volver",
                                             "a", "debo", "necesito", "para", "hacer", "hacerle", "una", "la", "el", "un", "devolver", "devolverle", "urgente"]
    private static let calls: Set<String> = ["llamar", "llamarle", "llamarlo", "llamarla", "llamarles", "llamarlos", "llamarlas", "llama", "telefonear", "llamada", "llamado"]
    private static let videos: Set<String> = ["videollamar", "videollamada", "facetime"]
    private static let writes: Set<String> = ["escribir", "escribirle", "escribirles", "avisar", "avisarle", "avisarles", "responder", "responderle", "responderles", "contestar", "contestarle", "contestarles",
                                              "decirle", "decirles", "preguntarle", "preguntarles", "confirmarle", "confirmarles", "contarle", "contarles", "saludar", "felicitar", "whatsapp", "mensaje"]
    /// «Mandarle un mensaje a Ana». Mandarle el informe es otra cosa.
    private static let sends: Set<String> = ["mandar", "mandarle", "mandarles", "enviar", "enviarle", "enviarles", "dejarle", "dejar"]
    private static let messages: Set<String> = ["mensaje", "mensajes", "whatsapp", "wsp", "wasap", "guasap", "audio", "saludo", "saludos"]
    /// Aquí termina el nombre: lo que sigue es de qué se trata, o cuándo.
    private static let ends: Set<String> = [
        "que", "para", "por", "sobre", "porque", "si", "cuando", "antes", "despues", "luego", "hoy", "manana", "ayer", "temprano", "tarde", "urgente", "ahora", "pronto", "ya", "y", "e", "o", "u", "con",
        "desde", "en", "a", "al", "apenas", "mientras", "nuevamente", "otra", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo", "donde", "como", "cuanto",
    ]
    /// No son alguien a quien llamar o escribirle, o son muchos.
    private static let nobody: Set<String> = [
        "encuesta", "encuestas", "formulario", "formularios", "correo", "correos", "mail", "mails", "email", "emails", "carta", "cartas", "mensaje", "mensajes", "pregunta", "preguntas", "guia", "prueba",
        "solicitud", "reclamo", "anuncio", "oferta", "invitacion", "foro", "mano", "maquina", "tiempo", "todo", "todos", "todas", "alguien", "nadie", "ellos", "ellas", "comentario", "comentarios",
        "cuestionario", "puerta", "lista", "reunion", "votacion", "grupo", "grupos", "equipo", "chicos", "chicas", "ninos", "ninas", "amigos", "amigas", "companeros", "companeras", "vecinos", "familia",
        "trabajo", "ultima", "vez", "gente", "atencion", "concurso", "licitacion", "calma", "huelga", "paro",
    ]
    /// Un correo o una carta no se manda por aquí.
    private static let letters: Set<String> = ["correo", "correos", "mail", "mails", "email", "emails", "carta", "cartas", "postal"]

    /// «a la una», «a las 5»: es cuándo, no a quién.
    private static func isHour(_ words: ArraySlice<String>) -> Bool {
        let words = Array(words.prefix(3))
        guard words.count == 3, words[0] == "a", ["la", "las"].contains(words[1]) else { return false }
        return words[2].first?.isNumber == true || ["una", "dos", "tres", "cuatro", "cinco", "seis", "siete", "ocho", "nueve", "diez", "once", "doce"].contains(words[2])
    }

    /// `notes`: el número puede estar en las notas de la actividad.
    static func of(_ title: String, notes: String? = nil) -> Reach? { read(title, notes: notes)?.reach }

    /// `rest`: lo que venía después del nombre: «por lo del viaje», «mañana a las 5».
    static func read(_ title: String, notes: String? = nil) -> (reach: Reach, rest: String)? {
        let words = title.split(whereSeparator: \.isWhitespace).map(String.init), plain = words.map { AboutMe.fold($0).filter { $0.isLetter || $0.isNumber } }
        guard let start = plain.indices.prefix(6).first(where: { !leads.contains(plain[$0]) }) else { return nil }
        let way: Way
        var next = start + 1
        switch plain[start] {
        case let verb where calls.contains(verb): way = .call
        case let verb where videos.contains(verb): way = .video
        case let verb where writes.contains(verb): way = .write
        case let verb where sends.contains(verb):
            // Tiene que nombrar el mensaje antes que a la persona.
            guard let said = plain.indices.dropFirst(next).prefix(3).first(where: { messages.contains(plain[$0]) }) else { return nil }
            (way, next) = (.write, said + 1)
        default: return nil
        }
        if way == .write, plain.contains(where: letters.contains) { return nil }
        // «Escribir por WhatsApp a Ana», «Mandar un mensaje de cumpleaños a Diego», «Llamar urgente a Ana».
        if way == .write || next < plain.endIndex && ends.contains(plain[next]) && !["a", "al", "con"].contains(plain[next]),
           let to = plain.indices.dropFirst(next).prefix(4).first(where: { ["a", "al"].contains(plain[$0]) && !isHour(plain[$0...]) }) { next = to }
        let number = PhoneNumber.found(in: words[next...].joined(separator: " ")) ?? notes.flatMap(PhoneNumber.found(in:))
        var joins = false
        if next < words.endIndex, ["a", "al", "con"].contains(plain[next]) {
            joins = true
            next += 1
        }
        func onlyNumber() -> (reach: Reach, rest: String)? { number.map { (Reach(way: way, who: $0, number: $0), "") } }
        guard next >= plain.endIndex || !joins || !isHour(plain[(next - 1)...]) else { return onlyNumber() }
        // «Escribir el informe» no es para nadie; «Llamar dentista» sí.
        guard joins || way != .write else { return nil }
        var who: [String] = []
        let first = next
        while next < words.endIndex, who.count < 5 {
            let word = plain[next]
            if word.isEmpty || word.first?.isNumber == true { break }
            // «la mamá de Diego», pero no «Ana de 5 a 6» ni «Ana de nuevo».
            if word == "de" { guard !who.isEmpty, next + 1 < words.endIndex, !["nuevo", "vuelta", "parte", "urgencia", "inmediato"].contains(plain[next + 1]), plain[next + 1].first?.isNumber != true else { break } }
            if ends.contains(word) { break }
            // «a Ana el lunes»: el artículo va al principio, o después de «de».
            if owners.contains(word), let before = who.last, AboutMe.fold(before) != "de" { break }
            who.append(words[next].trimmingCharacters(in: .punctuationCharacters))
            // «Llamar a Ana, comprar pan».
            next += 1
            if let mark = words[next - 1].last, ",.;:!?)".contains(mark) { break }
        }
        while let last = who.last, owners.union(["de"]).contains(AboutMe.fold(last)) { who.removeLast() }
        // «al dentista» es «el dentista».
        if joins, plain[first - 1] == "al", !who.isEmpty { who.insert("el", at: 0) }
        let name = who.joined(separator: " "), key = key(name)
        guard !key.isEmpty, !nobody.contains(key.split(separator: " ").first.map(String.init) ?? "") else { return onlyNumber() }
        return (Reach(way: way, who: name, number: number), words[next...].joined(separator: " "))
    }
}

/// Los números, como los entiende el iPhone y como los pide WhatsApp.
enum PhoneNumber {
    /// «+56 9 1234 5678» → «+56912345678».
    static func dialed(_ raw: String) -> String {
        let digits = raw.filter(\.isNumber)
        return raw.trimmingCharacters(in: .whitespaces).hasPrefix("+") ? "+" + digits : digits
    }

    /// El primero que aparece. Una fecha o una hora no lo son.
    static func found(in text: String) -> String? {
        var run: [String] = [], best: String?
        func close(after word: String?) {
            defer { run = [] }
            guard best == nil, !run.isEmpty else { return }
            let joined = run.joined(separator: " "), digits = joined.filter(\.isNumber).count
            if (7...15).contains(digits), run.count > 1 || joined.range(of: #"^\d{1,4}[-/.]\d{1,2}[-/.]\d{1,4}$"#, options: .regularExpression) == nil { best = joined }
        }
        for word in text.split(whereSeparator: \.isWhitespace).map({ $0.trimmingCharacters(in: CharacterSet(charactersIn: ",;:.")) }) {
            if !word.isEmpty, word.contains(where: \.isNumber), word.allSatisfy({ $0.isNumber || "+-().".contains($0) }) { run.append(word) } else { close(after: word) }
        }
        close(after: nil)
        if let best { return best }
        // Los cortos solo si se llama a ellos: «Llamar al 131».
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count >= 2, AboutMe.fold(words[0]) == "al", (3...5).contains(words[1].count), words[1].allSatisfy(\.isNumber) else { return nil }
        return words[1]
    }

    /// El código de cada país, cuántos números tienen los suyos y qué va entre los dos en un celular.
    private static let countries: [String: (code: String, lengths: Set<Int>, mobile: String)] = [
        "CL": ("56", [9], ""), "AR": ("54", [10], "9"), "PE": ("51", [9], ""), "CO": ("57", [10], ""), "MX": ("52", [10], ""), "ES": ("34", [9], ""), "UY": ("598", [8], ""), "PY": ("595", [9], ""),
        "BO": ("591", [8], ""), "EC": ("593", [9], ""), "VE": ("58", [10], ""), "CR": ("506", [8], ""), "PA": ("507", [8], ""), "GT": ("502", [8], ""), "SV": ("503", [8], ""), "HN": ("504", [8], ""),
        "NI": ("505", [8], ""), "CU": ("53", [8], ""), "DO": ("1", [10], ""), "PR": ("1", [10], ""), "US": ("1", [10], ""), "CA": ("1", [10], ""), "BR": ("55", [10, 11], ""),
    ]

    /// Con el país y sin «+», como lo pide WhatsApp. `nil`: no se sabe de qué país es, y adivinar abriría la conversación de otra persona.
    static func international(_ raw: String, region: String? = Locale.current.region?.identifier) -> String? {
        let number = dialed(raw)
        if number.hasPrefix("+") { return (8...15).contains(number.count - 1) ? String(number.dropFirst()) : nil }
        if number.hasPrefix("00") { return (10...17).contains(number.count) ? String(number.dropFirst(2)) : nil }
        guard let country = region.flatMap({ countries[$0] }) else { return nil }
        let national = String(number.drop { $0 == "0" })
        if country.lengths.contains(national.count) { return country.code + country.mobile + national }
        // Ya traía el código, sin el «+».
        guard national.hasPrefix(country.code), country.lengths.contains(where: { [$0, $0 + country.mobile.count].contains(national.count - country.code.count) }) else { return nil }
        return national
    }
}

/// Los números que la persona ya eligió, para no preguntarlos de nuevo. Quedan solo en este iPhone: no van a su cuenta ni al asistente.
struct PhoneBook: Codable, Equatable {
    static let limit = 80

    struct Entry: Codable, Equatable, Identifiable {
        var id = UUID()
        /// Como lo dijo: «mi mamá».
        var name: String
        var number: String
        /// Cómo está en sus contactos, si lo eligió ahí.
        var contact: String?
        var savedAt = Date()
    }
    var entries: [Entry] = []

    func entry(for who: String) -> Entry? {
        let key = Reach.key(who)
        return entries.first { Reach.key($0.name) == key }
    }

    mutating func save(_ number: String, for who: String, contact: String? = nil, now: Date = Date()) {
        let key = Reach.key(who)
        guard !key.isEmpty, PhoneNumber.dialed(number).count >= 3 else { return }
        entries.removeAll { Reach.key($0.name) == key }
        entries.insert(Entry(name: who, number: number, contact: contact, savedAt: now), at: 0)
        if entries.count > Self.limit { entries.removeLast(entries.count - Self.limit) }
    }

    mutating func remove(_ who: String) {
        let key = Reach.key(who)
        entries.removeAll { Reach.key($0.name) == key }
    }
}

/// Lo que Focus abre para hablar con alguien, con todo ya puesto.
enum ReachLink {
    static func call(_ number: String) -> URL? { URL(string: "tel:\(PhoneNumber.dialed(number))") }
    static func faceTime(_ number: String) -> URL? { URL(string: "facetime:\(PhoneNumber.dialed(number))") }
    /// Sin número, la persona elige a quién en Mensajes.
    static func message(_ number: String?, text: String? = nil) -> URL? {
        let body = text.flatMap { $0.addingPercentEncoding(withAllowedCharacters: RouteApp.unreserved) }.map { "&body=\($0)" } ?? ""
        return URL(string: "sms:\(number.map(PhoneNumber.dialed) ?? "")\(body)")
    }

    /// Sin número, la persona elige la conversación en WhatsApp. El texto queda escrito: lo manda ella.
    static func whatsApp(_ number: String?, text: String? = nil) -> URL? {
        guard number != nil || text != nil else { return nil }
        return RouteApp.link("https://wa.me/\(number ?? "")", text.map { [("text", $0)] } ?? [])
    }
}
