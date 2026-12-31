import Contacts
import Foundation

/// El cumpleaños de alguien importante para la persona. Se guarda solo en este iPhone: al asistente
/// le llega el de quien se esté hablando, y nada más.
struct Birthday: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var month: Int
    var day: Int
    /// Solo si se sabe: para decir cuántos cumple.
    var year: Int?
    /// «hermana», «amigo»: lo que es para la persona.
    var relation: String?
    var likes: String?
    /// Cuándo tocó «Listo»: el regalo ya está visto. Ese día Focus igual le recuerda saludar.
    var settled: Date?

    /// «Ana», o «tu mamá» si no se anotó otro nombre.
    var who: String {
        guard let relation, AboutMe.fold(name) == AboutMe.fold(relation) else { return name }
        return "tu \(relation)"
    }

    /// Lo que se le deja escrito para saludarla ese día. La persona lo cambia si quiere, y lo manda.
    var greeting: String {
        let words = name.split(separator: " ").map(String.init), own = ["mi", "tu", "mis"].contains(AboutMe.fold(words.first ?? ""))
        // «Mi mamá» y «Mamá» se escriben «mamá» al hablarle.
        let isKin = own || relation.map { AboutMe.fold($0) == AboutMe.fold(name) } ?? false
        let said = (own ? Array(words.dropFirst()) : words).joined(separator: " ")
        // «Don Pedro» y «Tía Marta» no se quedan en la primera palabra.
        let titled = ["don", "dona", "tia", "tio", "sr", "sra", "dr", "dra", "la", "el"].contains(AboutMe.fold(words.first ?? "").filter(\.isLetter))
        return "¡Feliz cumpleaños, \(isKin ? said.lowercased() : words.prefix(titled ? 2 : 1).joined(separator: " "))! Que lo pases muy bien hoy. Un abrazo grande."
    }

    /// La clave con que el asistente la nombra: «cumple_ana».
    var key: String { Birthdays.prefix + NovaMemoryStore.answerKey(.gente, name).dropFirst("gente_".count) }
}

struct BirthdayBook: Codable, Equatable {
    var people: [Birthday] = []
    /// Cuántos días antes llega el primer aviso. 0: solo ese día. -1: ninguno.
    var lead: Int?
    var leadDays: Int { lead ?? Birthdays.usualLead }
}

/// El aviso de un cumpleaños: días antes, para el regalo, y ese día, para saludar.
struct BirthdayAlert: Equatable {
    static let identifierPrefix = "focus-birthday-"
    let id: String
    let fireDate: Date
    let title: String
    let body: String
}

enum Birthdays {
    static let prefix = "cumple_"
    static let usualLead = 7
    static let leads = [14, 7, 3, 0, -1]
    static let limit = 80
    static let longestLikes = 80
    /// Los avisos que se dejan puestos. Al abrir Focus se ponen los que siguen.
    static let scheduled = 6

    private static let months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
    private static let weekdays = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]

    static func leadLabel(_ days: Int) -> String {
        switch days {
        case ..<0: return "No me avises"
        case 0: return "Solo ese día"
        case 7: return "1 semana antes"
        case 14: return "2 semanas antes"
        default: return "\(days) días antes"
        }
    }

    static func monthName(_ month: Int) -> String { months.indices.contains(month - 1) ? months[month - 1] : "" }

    static func isValid(month: Int, day: Int) -> Bool {
        let days = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return days.indices.contains(month - 1) && (1...days[month - 1]).contains(day)
    }

    // MARK: - Cuándo es

    struct Next: Equatable {
        let person: Birthday
        let date: Date
        /// 0 es hoy.
        let days: Int
        /// Cuántos cumple ese día, si se sabe.
        let turning: Int?
    }

    /// El próximo, contando hoy. El 29 de febrero se celebra el 28 cuando el año no lo tiene.
    static func next(_ person: Birthday, now: Date, calendar: Calendar = .current) -> Next? {
        guard isValid(month: person.month, day: person.day) else { return nil }
        let today = calendar.startOfDay(for: now), year = calendar.component(.year, from: today)
        for candidate in year...(year + 1) {
            guard let first = calendar.date(from: DateComponents(year: candidate, month: person.month, day: 1)),
                  let length = calendar.range(of: .day, in: .month, for: first)?.count,
                  let date = calendar.date(from: DateComponents(year: candidate, month: person.month, day: min(person.day, length))), date >= today
            else { continue }
            let age = person.year.map { candidate - $0 }
            return Next(person: person, date: date, days: calendar.days(from: today, to: date), turning: age.flatMap { (1...120).contains($0) ? $0 : nil })
        }
        return nil
    }

    static func upcoming(_ people: [Birthday], now: Date, calendar: Calendar = .current) -> [Next] {
        people.compactMap { next($0, now: now, calendar: calendar) }
            .sorted { ($0.days, $0.person.name) < ($1.days, $1.person.name) }
    }

    /// Los que ya toca preparar y nadie ha dado por listos. Antes de ese día se ven en la pestaña Focus; ese día, en Hoy.
    static func due(_ book: BirthdayBook, now: Date, calendar: Calendar = .current) -> [Next] {
        upcoming(book.people, now: now, calendar: calendar).filter { $0.days <= max(book.leadDays, 0) && !isSettled($0, calendar: calendar) }
    }

    private static func isSettled(_ next: Next, calendar: Calendar) -> Bool {
        guard let settled = next.person.settled else { return false }
        return next.days == 0 ? calendar.isDate(settled, inSameDayAs: next.date) : next.date.timeIntervalSince(settled) < 60 * 86_400
    }

    // MARK: - Cómo se dice

    /// «hoy», «mañana», «el sábado», «el sábado 9», «el 5 de marzo».
    static func when(_ next: Next, calendar: Calendar = .current) -> String {
        let weekday = weekdays[calendar.component(.weekday, from: next.date) - 1], day = calendar.component(.day, from: next.date)
        switch next.days {
        case 0: return "hoy"
        case 1: return "mañana"
        case 2...6: return "el \(weekday)"
        case 7...20: return "el \(weekday) \(day)"
        default: return "el \(day) de \(monthName(calendar.component(.month, from: next.date)))"
        }
    }

    static func headline(_ next: Next, calendar: Calendar = .current) -> String {
        let when = when(next, calendar: calendar)
        return "\(when.prefix(1).uppercased() + when.dropFirst()) cumple años \(next.person.who)"
    }

    /// «Cumple 29 · Tu hermana · Le gusta: el café».
    static func detail(_ next: Next) -> String? {
        let person = next.person
        let parts = [next.turning.map { "Cumple \($0)" },
                     person.who == person.name ? person.relation.map { "Tu \($0)" } : nil,
                     person.likes.map { "Le gusta: \($0)" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Lo que la persona le preguntaría al asistente, con lo que se sabe de quien cumple.
    static func question(_ next: Next, calendar: Calendar = .current) -> String {
        let person = next.person
        let whom = person.who == person.name ? [person.name, person.relation.map { "mi \($0)" }].compactMap { $0 }.joined(separator: ", ") : "mi \(person.relation ?? "")"
        let age = next.turning.map { "Cumple \($0) \(when(next, calendar: calendar))." } ?? "Está de cumpleaños \(when(next, calendar: calendar))."
        let likes = person.likes.map { "Le gusta: \($0)." }
        let ask = next.days == 0 ? "Ayúdame a escribirle un saludo de cumpleaños a \(whom)." : "Dame tres ideas de regalo para \(whom)."
        return [ask, age, likes].compactMap { $0 }.joined(separator: " ")
    }

    // MARK: - Avisos

    /// Con qué termina el aviso de ese día. A cada persona le toca una, y al año siguiente otra.
    static let greetings = [
        "Que no se te pase el saludo.", "Un mensaje tuyo le va a alegrar el día.", "Un saludo temprano se agradece.", "Si puedes, llama: vale más que un mensaje.",
        "Dile algo que solo tú le dirías.", "Con un par de líneas basta.", "Busca una foto y mándasela con el saludo.", "Pregunta cómo lo va a celebrar.", "¿Te ayudo con el saludo?"
    ]

    static func alerts(_ book: BirthdayBook, now: Date, opening: Int = 9 * 60, calendar: Calendar = .current) -> [BirthdayAlert] {
        guard book.leadDays >= 0 else { return [] }
        func moment(_ day: Date, _ minutes: Int) -> Date? { calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) }
        return upcoming(book.people, now: now, calendar: calendar).flatMap { next -> [BirthdayAlert] in
            let id = BirthdayAlert.identifierPrefix + next.person.id.uuidString + "-\(calendar.component(.year, from: next.date))"
            var alerts: [BirthdayAlert] = []
            let ahead = Next(person: next.person, date: next.date, days: book.leadDays, turning: next.turning)
            if book.leadDays > 0, !isSettled(ahead, calendar: calendar),
               let day = calendar.date(byAdding: .day, value: -book.leadDays, to: next.date), let at = moment(day, max(opening, 10 * 60 + 30)), at > now {
                let left = book.leadDays == 7 ? "Falta una semana." : book.leadDays == 14 ? "Faltan dos semanas." : "Faltan \(book.leadDays) días."
                alerts.append(BirthdayAlert(id: id + "-antes", fireDate: at, title: headline(ahead, calendar: calendar),
                                            body: [left, next.person.likes.map { "Le gusta: \($0)." }, "¿Vemos qué regalarle?"].compactMap { $0 }.joined(separator: " ")))
            }
            let then = Next(person: next.person, date: next.date, days: 0, turning: next.turning)
            if !isSettled(then, calendar: calendar), let at = moment(next.date, opening), at > now {
                alerts.append(BirthdayAlert(id: id, fireDate: at, title: headline(then, calendar: calendar),
                                            body: (next.turning.map { "Cumple \($0). " } ?? "") + (ClosingBook.pick(greetings, for: next.person.id, at: next.date) ?? greetings[0])))
            }
            return alerts
        }.sorted { $0.fireDate < $1.fireDate }
    }

    // MARK: - Con el asistente

    static func isBirthday(key: String) -> Bool { AboutMe.fold(key).hasPrefix(prefix) }

    /// A quién nombra el asistente con «cumple_ana». Puede haber dos personas con el mismo nombre.
    static func people(for key: String, in book: BirthdayBook) -> [Birthday] {
        let wanted = AboutMe.fold(key)
        return book.people.filter { AboutMe.fold($0.key) == wanted }
    }

    /// «cumple_ana: Ana, tu hermana, cumple años el 5 de marzo (cumple 29). Le gusta: el café.»
    static func line(_ next: Next) -> String {
        var person = next.person
        // Lo delicado que anotó de alguien no sale del iPhone.
        if let likes = person.likes, NovaMemoryPrivacy.isSensitive(likes) { person.likes = nil }
        let who = person.who == person.name ? [person.name, person.relation.map { "tu \($0)," }].compactMap { $0 }.joined(separator: ", ")
            : person.who.prefix(1).uppercased() + person.who.dropFirst()
        return "\(person.key): \(who) cumple años el \(person.day) de \(monthName(person.month))"
            + (next.turning.map { " (cumple \($0))" } ?? "") + "." + (person.likes.map { " Le gusta: \($0)." } ?? "")
    }

    /// Los que vienen al caso: el de quien se nombra, o los próximos si pregunta por cumpleaños.
    static func context(for text: String, in book: BirthdayBook, now: Date, calendar: Calendar = .current) -> [String] {
        let said = AboutMe.fold(text), words = Set(said.split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let all = upcoming(book.people, now: now, calendar: calendar)
        let named = all.filter { next in
            let names = AboutMe.fold(next.person.name).split(separator: " ").map(String.init)
            return names.first.map(words.contains) == true || next.person.relation.map { said.contains("mi \(AboutMe.fold($0))") } == true
        }
        let asks = said.range(of: #"\b(?:cumple|regal|celebr|saludar)"#, options: .regularExpression) != nil
        return (named.isEmpty && asks ? all.prefix(8) : named.prefix(4)).map(line)
    }

    /// Para los mensajes del día: los de estas dos semanas, sin repetir el día en que ya lo avisa él mismo.
    static func forNotes(_ book: BirthdayBook, now: Date, calendar: Calendar = .current) -> [String] {
        upcoming(book.people, now: now, calendar: calendar)
            .filter { (1...14).contains($0.days) && $0.days != book.leadDays && !isSettled($0, calendar: calendar) }.prefix(3).map(line)
    }

    /// «Ana cumple años el 5 de marzo de 1998»: lo que el asistente entendió de lo que contó la persona.
    static func read(_ value: String) -> Birthday? {
        guard let regex = try? NSRegularExpression(pattern: #"^\s*(.{1,60}?)\s+cumple(?: años)? el (\d{1,2}) de ([a-záéíóú]+)(?: de (\d{4}))?\s*\.?\s*$"#, options: .caseInsensitive),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) else { return nil }
        func part(_ index: Int) -> String? { Range(match.range(at: index), in: value).map { String(value[$0]) } }
        guard let said = part(1), let day = part(2).flatMap(Int.init), let named = part(3).map(AboutMe.fold),
              let month = months.firstIndex(of: named == "setiembre" ? "septiembre" : named).map({ $0 + 1 }), isValid(month: month, day: day) else { return nil }
        // «Tu mamá» es mamá; «Ana, tu hermana» es Ana.
        let pieces = said.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        let relation = pieces.firstFound(relative)
        guard let first = pieces.first, !first.isEmpty else { return nil }
        let name = relative(first).map { NovaMemoryStore.tidy($0) } ?? NovaMemoryStore.tidy(first)
        return Birthday(name: name, month: month, day: day, year: part(4).flatMap(Int.init), relation: relation)
    }

    /// «tu hermana», «mi mamá» → «hermana», «mamá».
    static func relative(_ text: String) -> String? {
        let folded = AboutMe.fold(text)
        guard folded.hasPrefix("tu ") || folded.hasPrefix("mi ") else { return nil }
        let word = String(text.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        return Relation.allCases.first { AboutMe.fold($0.rawValue) == AboutMe.fold(word) }?.rawValue ?? word.lowercased()
    }

    /// Lo elegido en los contactos. Un contacto guardado como «Mamá» ya dice quién es.
    static func from(_ contact: CNContact) -> Birthday? {
        guard var person = undated(contact), let birthday = contact.birthday, let month = birthday.month, let day = birthday.day, isValid(month: month, day: day) else { return nil }
        // Sin año, iOS no trae ninguno o trae 1604.
        (person.month, person.day, person.year) = (month, day, birthday.year.flatMap { $0 > 1900 ? $0 : nil })
        return person
    }

    /// La mayoría de los contactos no tiene su cumpleaños guardado: se sabe quién es y falta la fecha (mes 0).
    static func undated(_ contact: CNContact) -> Birthday? {
        let full = [contact.givenName, contact.familyName].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        let name = String((full.isEmpty ? contact.nickname : full).prefix(60))
        guard !name.isEmpty else { return nil }
        return Birthday(name: name, month: 0, day: 0, relation: Relation.allCases.first { AboutMe.fold($0.rawValue) == AboutMe.fold(name) }?.rawValue)
    }

    /// De los que se encontraron, los que todavía no están: ni con ese nombre ni dos veces en los contactos.
    static func fresh(_ found: [Birthday], for book: BirthdayBook) -> [Birthday] {
        found.reduce(into: []) { fresh, person in
            if !(book.people + fresh).contains(where: { isSame($0, person) }) { fresh.append(person) }
        }
    }

    // MARK: - Agregar

    /// «Ana» y «Ana Pérez» del mismo día son la misma persona. «Ana, tu hermana» y «Ana, tu amiga», no.
    private static func isSame(_ one: Birthday, _ other: Birthday) -> Bool {
        if let first = one.relation, let second = other.relation, first != second { return false }
        let name = AboutMe.fold(one.name), otherName = AboutMe.fold(other.name)
        return name == otherName || one.month == other.month && one.day == other.day
            && (name.hasPrefix(otherName + " ") || otherName.hasPrefix(name + " "))
    }

    /// La misma persona no queda dos veces: la fecha nueva corrige la anterior y lo demás se conserva.
    /// `nil` si ya no caben más.
    @discardableResult
    static func add(_ new: Birthday, to book: inout BirthdayBook) -> Birthday? {
        if let index = book.people.firstIndex(where: { $0.id == new.id }) ?? book.people.firstIndex(where: { isSame($0, new) }) {
            var known = book.people[index]
            let isEdit = known.id == new.id, moved = known.month != new.month || known.day != new.day
            known.name = isEdit ? new.name : known.name
            known.month = new.month
            known.day = new.day
            known.year = isEdit ? new.year : new.year ?? known.year
            known.relation = isEdit ? new.relation : new.relation ?? known.relation
            known.likes = isEdit ? new.likes : new.likes ?? known.likes
            if moved { known.settled = nil }
            book.people[index] = known
            return known
        }
        guard book.people.count < limit else { return nil }
        book.people.append(new)
        return new
    }
}
