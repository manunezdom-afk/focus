import Foundation

// La segunda tanda de ayudas (build 145): dividir la cuenta, juntarse con alguien, qué decirle cuando se vean, qué llevar y lo que vence.

// MARK: - Dividir la cuenta

/// Una cuenta entre varios.
struct Split: Equatable {
    var total: Double = 0
    var people = 2
    /// Por ciento de propina.
    var tip = 0
    /// La moneda que dijo. `nil`: la de su país.
    var code: String?

    static let most = 30
    static let tips = [0, 10, 15, 20]

    var whole: Double { total * (1 + Double(tip) / 100) }

    /// Lo de cada uno, hacia arriba: donde no hay monedas de a uno, a la decena.
    func each(region: String) -> Double {
        guard total > 0 else { return 0 }
        let step = ["CLP", "COP", "PYG"].contains(code ?? Locale(identifier: "es_\(region)").currency?.identifier ?? "USD") ? 10 : whole >= 500 ? 1 : 0.01
        return (whole / Double(max(people, 1)) / step - 0.0001).rounded(.up) * step
    }

    /// Con qué moneda se paga, y si se escriben sus centavos.
    func hasCents(region: String) -> Bool {
        !["CLP", "COP", "PYG", "ARS", "CRC"].contains(code ?? Locale(identifier: "es_\(region)").currency?.identifier ?? "USD")
    }

    /// Lo que se manda al grupo: «La cuenta fue $48.000. Con el 10 % de propina, son $13.200 cada uno».
    func message(region: String) -> String {
        let each = Handy.price(each(region: region), region: region, code: code)
        return "La cuenta fue \(Handy.price(total, region: region, code: code)). \(tip > 0 ? "Con el \(tip) % de propina, son" : "Son") \(each) cada uno."
    }

    /// «$13.200 cada uno, con el 10 % de propina».
    func told(region: String) -> String {
        guard total > 0 else { return "Falta cuánto fue" }
        return "\(Handy.price(each(region: region), region: region, code: code)) cada uno" + (tip > 0 ? ", con el \(tip) % de propina" : "")
    }
}

// MARK: - Juntarse

/// Tres horas para juntarse con alguien, sacadas de la agenda.
enum Meetup {
    enum When: String, Codable, CaseIterable { case soon, week, weekend, nextWeek }

    /// Qué van a hacer: cuánto dura y a qué hora tiene sentido. La primera hora es la mejor.
    struct Plan: Equatable {
        /// «Tomar un café».
        let name: String
        /// «Café»: así queda en la agenda, «Café con Ana».
        let title: String
        let minutes: Int
        /// Minutos desde la medianoche.
        let hours: ClosedRange<Int>
        let best: Int
        var onWeekdays = false
    }

    static let plans = [
        Plan(name: "Tomar un café", title: "Café", minutes: 60, hours: 10 * 60...20 * 60, best: 18 * 60),
        Plan(name: "Almorzar", title: "Almuerzo", minutes: 90, hours: 12 * 60 + 30...15 * 60, best: 13 * 60),
        Plan(name: "Cenar", title: "Cena", minutes: 120, hours: 19 * 60...22 * 60, best: 20 * 60),
        Plan(name: "Reunirnos", title: "Reunión", minutes: 60, hours: 9 * 60...18 * 60, best: 11 * 60, onWeekdays: true),
        Plan(name: "Hablar por teléfono", title: "Llamada", minutes: 30, hours: 10 * 60...21 * 60, best: 19 * 60),
        Plan(name: "Vernos", title: "Ver", minutes: 90, hours: 10 * 60...21 * 60, best: 18 * 60),
    ]

    /// Lo que dijo, entre los que se conocen. «Ir al cine» no es ninguno: dura lo de siempre y conserva su nombre.
    static func plan(_ said: String?) -> Plan {
        guard let said, !said.isEmpty else { return plans[5] }
        let text = AboutMe.fold(said)
        func has(_ pattern: String) -> Bool { text.range(of: "\\b(?:\(pattern))", options: .regularExpression) != nil }
        if has("cafe|cafecito|tomar (?:un )?te\\b") { return plans[0] }
        if has("almorzar|almuerzo") { return plans[1] }
        if has("cenar|cena\\b|comer|comida") { return plans[2] }
        if has("reunir|reunion|trabajar|revisar") { return plans[3] }
        if has("hablar|llamar|llamada|videollamada") { return plans[4] }
        if has("juntar|ver(?:me|nos)?\\b|vernos") { return plans[5] }
        return Plan(name: Handy.title(said), title: Handy.title(said), minutes: 120, hours: 10 * 60...21 * 60, best: 18 * 60)
    }

    /// Una por día, en días distintos si se puede, y a la mejor hora que quede libre. `skipping`: las que ya le mostró.
    static func slots(_ days: [FreeTime.Day], for plan: Plan, when: When, now: Date, calendar: Calendar, skipping: Set<Date> = [], count: Int = 3) -> [Date] {
        let today = calendar.startOfDay(for: now)
        func offset(_ day: Date) -> Int { calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: day)).day ?? 0 }
        // Cuántos días faltan para el lunes que viene.
        let weekday = calendar.component(.weekday, from: today), monday = weekday == 2 ? 7 : (9 - weekday) % 7
        let allowed = days.filter { day in
            guard !day.isKeptFree, !DayOff.isFeast(day.date, calendar) else { return false }
            let isWeekend = calendar.isDateInWeekend(day.date), away = offset(day.date)
            if plan.onWeekdays, isWeekend { return false }
            switch when {
            case .soon: return away < 7
            case .week: return away < monday
            case .weekend: return isWeekend && away < 8
            case .nextWeek: return (monday..<monday + 7).contains(away)
            }
        }
        func options(_ day: FreeTime.Day) -> [Date] {
            // El fin de semana, lo que sería después del trabajo puede ser en la mañana.
            let best = calendar.isDateInWeekend(day.date) && plan.best > 15 * 60 && plan.hours.lowerBound <= 11 * 60 ? 11 * 60 : plan.best
            let steps = stride(from: plan.hours.lowerBound, through: plan.hours.upperBound - min(plan.minutes, 60), by: 30).sorted { (abs($0 - best), $0) < (abs($1 - best), $1) }
            return steps.compactMap { calendar.date(byAdding: .minute, value: $0, to: day.date) }.filter { start in
                // Nadie contesta un mensaje y llega en media hora.
                start.timeIntervalSince(now) >= 2 * 3600 && !skipping.contains(start) && day.gaps.contains { $0.start <= start && start.addingTimeInterval(TimeInterval(plan.minutes * 60)) <= $0.end }
            }
        }
        var found = allowed.compactMap { options($0).first }
        // Faltan días: otra hora del mismo día, lejos de la primera.
        if found.count < count {
            for day in allowed where found.count < count {
                if let other = options(day).first(where: { start in found.allSatisfy { abs($0.timeIntervalSince(start)) >= 2.5 * 3600 } }) { found.append(other) }
            }
        }
        return Array(found.sorted().prefix(count))
    }

    /// «El jueves 7 a las 18:00»: lo lee otra persona, quizás mañana. Nunca «mañana» a secas.
    static func told(_ date: Date, calendar: Calendar = .current) -> String {
        "el \(weekday(date, calendar: calendar)) \(calendar.component(.day, from: date)) \(NotificationCopy.atClock(date, timeZone: calendar.timeZone))"
    }

    static func weekday(_ date: Date, calendar: Calendar = .current) -> String {
        ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"][calendar.component(.weekday, from: date) - 1]
    }

    /// «El jueves, el viernes o el sábado».
    static func or(_ parts: [String]) -> String {
        guard let last = parts.last, parts.count > 1 else { return parts.first ?? "" }
        // «Siete u ocho», no «siete o ocho».
        return parts.dropLast().joined(separator: ", ") + (AboutMe.fold(last).hasPrefix("o") || AboutMe.fold(last).hasPrefix("ho") ? " u " : " o ") + last
    }

    /// El mensaje con las horas. Lo manda la persona.
    static func message(to who: String, plan: String, slots: [Date], calendar: Calendar = .current) -> String {
        let name = who.split(separator: " ").first.map(String.init) ?? who
        let hello = name.first?.isUppercase == true ? "Hola, \(name)" : "Hola"
        let what = self.plan(plan), times = slots.map { told($0, calendar: calendar) }
        let ask: String
        switch what.title {
        case "Ver": ask = "¿Nos vemos?"
        case "Reunión": ask = "¿Nos reunimos?"
        case "Llamada": ask = "¿Hablamos por teléfono?"
        default: ask = "¿Te animas a \(plan.prefix(1).lowercased() + plan.dropFirst())?"
        }
        let can = NotificationCopy.closed("Puedo \(times.isEmpty ? "esta semana" : or(times))") + (times.count > 1 ? " ¿Cuál te acomoda?" : " ¿Te acomoda?")
        return "\(hello). \(ask) \(can)"
    }

    /// «Café con Ana», «Ver a Ana», «Ir al cine con Ana».
    static func title(_ plan: String, with who: String) -> String {
        let what = self.plan(plan).title, name = Handy.inside(who)
        return what == "Ver" ? "Ver a \(name)" : "\(what) con \(name)"
    }
}

// MARK: - Qué llevar

/// Lo que suele ir con cada cosa, para no partir de cero.
enum Packing {
    static let usual = ["Natación", "Clases", "Yoga", "Trabajo", "Ensayo", "Playa"]

    /// «Clase de natación con Pía» → «Natación»: con el nombre corto sirve cada vez. `nil`: no es algo a lo que se lleven cosas.
    static func subject(of title: String) -> String? {
        guard !HandyBook.isChore(title), suggestions(for: title) != suggestions(for: "") else { return nil }
        var name = title
        for cut in [" con ", " en ", ", ", " (", ": "] { if let range = name.range(of: cut) { name = String(name[..<range.lowerBound]) } }
        if let range = name.range(of: #"^(?:clases?|taller|curso|entrenamiento|sesión|práctica) de "#, options: [.regularExpression, .caseInsensitive]) { name = String(name[range.upperBound...]) }
        return (3...28).contains(name.count) ? Handy.title(name) : nil
    }

    static func suggestions(for what: String) -> [String] {
        let text = AboutMe.fold(what)
        func has(_ pattern: String) -> Bool { text.range(of: "\\b(?:\(pattern))", options: .regularExpression) != nil }
        if has("natacion|nadar|piscina|acuagym") { return ["Toalla", "Traje de baño", "Lentes", "Gorro", "Sandalias", "Candado"] }
        if has("playa|lago|rio\\b") { return ["Toalla", "Bloqueador", "Traje de baño", "Agua", "Quitasol", "Lentes de sol"] }
        if has("yoga|pilates|meditacion") { return ["Mat", "Agua", "Toalla chica", "Ropa cómoda"] }
        if has("entren|gym|correr|trote|cross|futbol|tenis|padel|basquet|voleibol|partido|baile|danza") { return ["Agua", "Zapatillas", "Toalla chica", "Ropa de cambio", "Audífonos"] }
        if has("clase|universidad|colegio|curso|taller|estudi|prueba|examen|ayudantia|laboratorio") { return ["Computador", "Cuaderno", "Cargador", "Estuche", "Botella de agua", "Calculadora"] }
        if has("trabajo|oficina|reunion|presentacion|pega\\b") { return ["Computador", "Cargador", "Credencial", "Libreta", "Almuerzo"] }
        if has("ensayo|guitarra|piano|musica|banda|orquesta|coro|canto") { return ["Partituras", "Atril", "Instrumento", "Agua", "Lápiz"] }
        if has("viaje|vuelo|aeropuerto|bus\\b|camping|trekking|cerro") { return ["Carnet", "Cargador", "Batería externa", "Agua", "Audífonos", "Chaqueta"] }
        if has("asado|parrilla|picnic|once\\b|cumple") { return ["Bebidas", "Hielo", "Pan", "Servilletas", "Carbón"] }
        if has("perro|paseo") { return ["Correa", "Bolsas", "Agua"] }
        return ["Agua", "Cargador", "Audífonos", "Chaqueta", "Carnet"]
    }
}

// MARK: - Lo que vence

enum Expiring {
    enum Kind { case document, abroad, food, coupon, warranty, plan, supply, other }

    static func kind(_ what: String) -> Kind {
        let text = AboutMe.fold(what)
        func has(_ pattern: String) -> Bool { text.range(of: "\\b(?:\(pattern))", options: .regularExpression) != nil }
        if has("pasaporte|visas?\\b") { return .abroad }
        if has("carnet|cedula|dni\\b|licencia|permiso|revision|patente|seguro|poliza|contrato|credencial|tarjeta|certificado|residencia|membresia|pase\\b|dominio") { return .document }
        if has("garantia") { return .warranty }
        if has("extintor|filtro|lentes de contacto|bateria|neumaticos?|tinta|cartuchos?|maquillaje|bloqueador|protector solar|toner") { return .supply }
        if has("cupon|vale|gift|descuento|millas|puntos|entradas?|codigo|promo|oferta") { return .coupon }
        if has("suscripcion|prueba gratis|plan\\b|mensualidad") { return .plan }
        if has("yogur|yogurt|leche|queso|crema|pollo|carne|pescado|jamon|huevos?|fruta|verdura|ensalada|pan\\b|masa|salsa|comida") { return .food }
        return .other
    }

    /// Con cuántos días conviene enterarse.
    static func lead(_ what: String) -> Int {
        switch kind(what) {
        case .abroad: return 60
        case .document: return 30
        case .warranty: return 14
        case .supply: return 7
        case .coupon, .plan, .other: return 5
        case .food: return 1
        }
    }

    /// Por dónde parte el calendario: un yogur no dura un año, y un pasaporte no vence el viernes.
    static func guess(_ what: String, now: Date, calendar: Calendar = .current) -> Date {
        let (unit, count): (Calendar.Component, Int)
        switch kind(what) {
        case .abroad: (unit, count) = (.year, 2)
        case .document, .warranty, .supply: (unit, count) = (.year, 1)
        case .coupon, .plan, .other: (unit, count) = (.month, 1)
        case .food: (unit, count) = (.day, 4)
        }
        return calendar.date(byAdding: unit, value: count, to: calendar.startOfDay(for: now)) ?? now
    }

    /// Cómo se dice que ya pasó, y si lo que sigue es otra fecha. Un cupón usado no vuelve a vencer.
    static func done(_ what: String) -> (title: String, again: Bool) {
        switch kind(what) {
        case .abroad, .document: return ("Ya \(it(what)) renové", true)
        case .supply: return ("Ya \(it(what)) cambié", true)
        case .coupon, .food: return ("Ya \(it(what)) usé", false)
        case .warranty, .plan, .other: return ("Ya está", false)
        }
    }

    private static func it(_ what: String) -> String { Handy.it(what) }

    /// Lo que hay que hacer: «Renovar el pasaporte», «Usar el cupón».
    static func chore(_ what: String) -> String {
        let name = Handy.inside(what)
        switch kind(what) {
        case .abroad, .document: return "Renovar \(name)"
        case .coupon, .food: return "Usar \(name)"
        case .supply: return "Cambiar \(name)"
        case .warranty, .plan, .other: return "Revisar \(name)"
        }
    }

    /// Cuándo avisar: con esos días, a las 10. Si ya no quedan tantos, mañana; y si vence mañana o antes, hoy mismo dentro de una hora.
    static func alert(for what: String, day: Date, now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now), end = calendar.startOfDay(for: day)
        guard end >= today else { return nil }
        func ten(_ day: Date) -> Date? { calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day) }
        if let early = calendar.date(byAdding: .day, value: -lead(what), to: end).flatMap(ten), early > now { return early }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today).flatMap(ten), tomorrow < end { return tomorrow }
        return FreeTime.roundedUp(now.addingTimeInterval(3600), calendar)
    }

    /// «Hoy», «mañana», «en 12 días», «en 2 meses», «venció hace 3 días».
    static func left(_ day: Date, now: Date, calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now), end = calendar.startOfDay(for: day), days = calendar.dateComponents([.day], from: today, to: end).day ?? 0
        if days < 0 { return days == -1 ? "venció ayer" : days > -60 ? "venció hace \(-days) días" : "venció hace \(-days / 30) meses" }
        if days < 2 { return days == 0 ? "vence hoy" : "vence mañana" }
        if days < 60 { return "en \(days) días" }
        let months = calendar.dateComponents([.month], from: today, to: end).month ?? 2
        if months < 24 { return "en \(months) meses" }
        return "en \(months / 12) años"
    }

    /// «El 12 de marzo», y con su año si no es este. Si dijo solo el mes, «en marzo».
    static func date(_ day: Date, isMonth: Bool = false, now: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day), year = calendar.component(.year, from: now)
        return (isMonth ? "en " : "el \(parts.day ?? 1) de ") + Birthdays.monthName(parts.month ?? 1) + (parts.year == year ? "" : " de \(parts.year ?? year)")
    }
}

/// Un día dicho con palabras. Sin hora: «el 12 de marzo», «en junio de 2028», «en 3 meses», «el viernes».
enum SaidDay {
    private static let months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
    private static let weekdays = ["domingo", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado"]
    private static let numbers = ["un": 1, "una": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "nueve": 9, "diez": 10, "once": 11, "doce": 12, "quince": 15, "veinte": 20, "treinta": 30, "primero": 1]

    /// Con solo el mes, el primer día: enterarse antes es mejor que después.
    static func read(_ said: String, now: Date, calendar: Calendar) -> (date: Date, isMonth: Bool)? {
        guard let date = day(said, now: now, calendar: calendar) else { return nil }
        let text = AboutMe.fold(said).trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!?¡¿"))
        return (date, text.range(of: "^en (?:\(months.joined(separator: "|"))|setiembre)\\b", options: .regularExpression) != nil)
    }

    private static func day(_ said: String, now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now), thisYear = calendar.component(.year, from: now)
        let text = AboutMe.fold(said).trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!?¡¿"))
        func match(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: "^(?:\(pattern))$"), let found = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            return (1..<max(found.numberOfRanges, 1)).map { Range(found.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
        func number(_ word: String) -> Int? { Int(word) ?? numbers[word] }
        /// Ese día, este año o el que dijo. Sin año y ya pasado, el próximo.
        func that(_ number: Int, _ month: Int, _ year: String) -> Date? {
            guard Birthdays.isValid(month: month, day: number) else { return nil }
            let said = Int(year).map { $0 < 100 ? 2000 + $0 : $0 }
            func make(_ year: Int) -> Date? { calendar.date(from: DateComponents(year: year, month: month, day: number)).flatMap { calendar.component(.month, from: $0) == month ? $0 : nil } }
            if let said { return (2000...2100).contains(said) ? make(said) : nil }
            guard let here = make(thisYear) else { return make(thisYear + 1) }
            return here >= today ? here : make(thisYear + 1)
        }
        let month = "(\(months.joined(separator: "|"))|setiembre)", year = "(?:,? (?:de |del )?(?:este ano|(\\d{4}|\\d{2})))?"
        func index(_ name: String) -> Int { (months.firstIndex(of: name) ?? 8) + 1 }
        switch text {
        case "hoy": return today
        case "manana": return calendar.date(byAdding: .day, value: 1, to: today)
        case "pasado manana": return calendar.date(byAdding: .day, value: 2, to: today)
        case "a fin de mes", "a fines de mes", "a fin de este mes", "este mes", "fin de mes": return calendar.dateInterval(of: .month, for: today).flatMap { calendar.date(byAdding: .day, value: -1, to: $0.end) }
        case "a fin de ano", "a fines de ano", "este ano", "fin de ano", "el fin de ano": return calendar.date(from: DateComponents(year: thisYear, month: 12, day: 31))
        default: break
        }
        if let parts = match("(?:el )?(?:dia )?(\\d{1,2}|primero|\\w+) de \(month)\(year)"), let value = number(parts[0]) { return that(value, index(parts[1]), parts[2]) }
        if let parts = match("(?:el )?(\\d{1,2})[/.-](\\d{1,2})(?:[/.-](\\d{4}|\\d{2}))?"), let value = Int(parts[0]), let other = Int(parts[1]) { return that(value, other, parts[2]) }
        if let parts = match("(?:en|a (?:principios|fines|fin|mediados) de)? ?\(month)\(year)") {
            guard let first = that(1, index(parts[0]), parts[1]) else { return nil }
            // «En enero», dicho en enero, es este.
            let isThis = parts[1].isEmpty && index(parts[0]) == calendar.component(.month, from: today)
            let start = isThis ? today : first
            return text.contains("fin") ? calendar.dateInterval(of: .month, for: start).flatMap { calendar.date(byAdding: .day, value: -1, to: $0.end) }
                : isThis ? calendar.dateInterval(of: .month, for: start).flatMap { calendar.date(byAdding: .day, value: -1, to: $0.end) } : start
        }
        if let parts = match("(?:en|dentro de) (\\d{1,3}|\\w+) (dia|semana|mes|ano)(?:e?s)?"), let value = number(parts[0]) {
            let unit: Calendar.Component = parts[1] == "dia" ? .day : parts[1] == "semana" ? .weekOfYear : parts[1] == "mes" ? .month : .year
            return calendar.date(byAdding: unit, value: value, to: today)
        }
        if let parts = match("(?:el|este|el proximo|proximo) (\(weekdays.joined(separator: "|")))(?: (?:\\d{1,2}))?"), let wanted = weekdays.firstIndex(of: parts[0]) {
            return (1...7).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.first { calendar.component(.weekday, from: $0) == wanted + 1 }
        }
        if let parts = match("(?:el|el dia) (\\d{1,2})(?: de este mes)?"), let value = Int(parts[0]), (1...31).contains(value) {
            return (0..<62).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.first { calendar.component(.day, from: $0) == value }
        }
        return nil
    }
}
