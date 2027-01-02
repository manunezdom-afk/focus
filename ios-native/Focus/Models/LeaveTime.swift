import Foundation

/// Cómo se mueve la persona.
enum TravelMode: String, Codable, CaseIterable, Identifiable {
    case driving, transit, walking

    var id: String { rawValue }
    /// Un modo que esta versión no conoce no puede borrar el resto de los ajustes.
    init(from decoder: Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .driving
    }

    var label: String {
        switch self {
        case .driving: return "En auto"
        case .transit: return "En transporte público"
        case .walking: return "Caminando"
        }
    }
    /// «25 min en auto».
    var phrase: String {
        switch self {
        case .driving: return "en auto"
        case .transit: return "en transporte público"
        case .walking: return "caminando"
        }
    }
    var symbol: String {
        switch self {
        case .driving: return "car.fill"
        case .transit: return "tram.fill"
        case .walking: return "figure.walk"
        }
    }
}

/// Cuánto se demora en llegar a una actividad y a qué hora conviene salir.
struct Trip: Codable, Equatable, Identifiable {
    let eventID: UUID
    /// Con qué se calculó: si la actividad cambia de hora o de lugar, ya no vale.
    let start: Date
    let place: String
    /// Cómo lo llama Apple Maps: la persona ve a dónde cree Focus que va.
    let found: String
    let seconds: TimeInterval
    /// Con el que se calculó: sin transporte público en la zona, es el auto.
    let mode: TravelMode
    let checkedAt: Date
    /// El lugar de la actividad anterior, cuando se sale desde ahí.
    var from: String?

    var id: UUID { eventID }
    var minutes: Int { max(1, Int((seconds / 60).rounded(.up))) }

    var leaveAt: Date { start.addingTimeInterval(-TimeInterval((minutes + LeaveTime.margin) * 60)) }

    func fits(_ event: FocusEvent) -> Bool {
        event.id == eventID && event.startTime == start && event.placeLabel == place && event.status != .done && event.status != .cancelled
    }
}

/// «Sal ahora»: qué actividades lo necesitan y cómo se dice. El tiempo de viaje lo da Apple Maps.
enum LeaveTime {
    /// Lo que se le deja escrito para avisar que va tarde: a qué hora llega si sale ahora, de cinco en cinco. `nil`: todavía alcanza.
    static func lateNote(_ trip: Trip, now: Date, calendar: Calendar = .current) -> String? {
        let there = now.addingTimeInterval(Double(trip.minutes) * 60)
        guard trip.leaveAt <= now, there > trip.start.addingTimeInterval(60) else { return nil }
        let step = 5.0 * 60, arrival = Date(timeIntervalSinceReferenceDate: (there.timeIntervalSinceReferenceDate / step).rounded(.up) * step)
        let hour = calendar.component(.hour, from: arrival) % 12
        return "Voy con un poco de retraso: llego como \(hour == 1 ? "a la" : "a las") \(arrival.formatted(.dateTime.hour().minute()))."
    }

    /// Minutos de aire para llegar, estacionar o esperar el ascensor.
    static let margin = 10
    static let window: TimeInterval = 18 * 3600
    /// Más cerca que esto, el aviso de siempre alcanza.
    static let shortest = 5
    /// Un resultado a más horas que estas es casi siempre otro lugar con el mismo nombre.
    static let longest: TimeInterval = 5 * 3600
    static let limit = 3

    /// Lo que viene, con un lugar que está en un mapa. Una videollamada no necesita salir de casa.
    static func upcoming(_ events: [FocusEvent], now: Date) -> [FocusEvent] {
        Array(events.filter { event in
            guard event.status != .done, event.status != .cancelled,
                  event.startTime > now, event.startTime.timeIntervalSince(now) <= window,
                  event.link?.service == nil, let place = event.placeLabel else { return false }
            return isOnTheMap(place) && !isDeparture(event, among: events) && !isAlreadyThere(for: event, among: events)
        }
        .sorted { ($0.startTime, $0.id.uuidString) < ($1.startTime, $1.id.uuidString) }
        .prefix(limit))
    }

    /// Va a estar ahí desde antes: «Llegar a la clínica» a las 3:30 y la hora a las 4, o dos clases seguidas en el mismo lugar.
    static func isAlreadyThere(for event: FocusEvent, among events: [FocusEvent]) -> Bool {
        events.contains { other in
            other.id != event.id && other.isReminder != true && other.status != .cancelled && other.placeLabel == event.placeLabel
                && other.startTime < event.startTime && (other.knownEnd ?? other.startTime.addingTimeInterval(3 * 3600)) >= event.startTime
                && !(other.knownEnd == nil && words(other.title).first == "salir")
        }
    }

    /// «Salir al dentista», con el dentista después en el mismo lugar: a esa hora se sale, no se llega.
    static func isDeparture(_ event: FocusEvent, among events: [FocusEvent]) -> Bool {
        words(event.title).first == "salir" && event.knownEnd == nil && events.contains { other in
            other.id != event.id && other.status != .cancelled && other.placeLabel == event.placeLabel
                && other.startTime > event.startTime && other.startTime.timeIntervalSince(event.startTime) <= 3 * 3600
        }
    }

    /// Si justo antes está en otra parte, sale desde ahí y no desde donde está ahora.
    static func previousPlace(to event: FocusEvent, among events: [FocusEvent]) -> String? {
        events.filter { other in
            guard other.id != event.id, other.isReminder != true, other.status != .done, other.status != .cancelled,
                  other.link?.service == nil, let place = other.placeLabel, isOnTheMap(place), place != event.placeLabel else { return false }
            let end = other.lastsUntil
            return other.startTime < event.startTime && end <= event.startTime && event.startTime.timeIntervalSince(end) <= 2 * 3600
        }.max { $0.startTime < $1.startTime }?.placeLabel
    }

    static let common: Set<String> = Set("""
    el la los las un una mi mis tu tus su sus de del en a al y por cerca donde mismo casa hogar departamento depto pieza patio living cocina \
    trabajo pega oficina colegio escuela liceo universidad u uni facultad campus biblioteca gimnasio gym cancha estadio pileta piscina parque plaza \
    playa mall tienda supermercado super banco notaria hospital clinica consulta doctor doctora dentista restaurante restaurant cafe bar iglesia \
    centro sala piso torre edificio local taller calle esquina ciudad pueblo norte sur aca aqui alla ahi afuera online virtual zoom meet teams google \
    microsoft whatsapp facetime telefono videollamada llamada internet linea lab laboratorio box oficinas aula salon auditorio bloque pabellon \
    modulo anexo remoto distancia presencial confirmar definir asignar pendiente
    """.split(whereSeparator: \.isWhitespace).map(String.init))

    static func words(_ text: String) -> [String] {
        AboutMe.fold(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// «La casa», «sala 4»: quien lo dijo lo entiende, pero buscarlo da cualquier parte.
    static func isOnTheMap(_ place: String) -> Bool {
        let text = AboutMe.fold(place).trimmingCharacters(in: .whitespaces)
        guard text.range(of: #"^(?:(?:el|la|mi|su|tu) )?(?:casa|depto|departamento|oficina|pieza) del? "#, options: .regularExpression) == nil else { return false }
        // «Sala B12»: lo que lleva un número es un código, no un nombre.
        if words(place).contains(where: { !common.contains($0) && $0.count > 1 && $0.allSatisfy(\.isLetter) }) { return true }
        // «Clínica del Parque» es un nombre; «la cancha del colegio», no.
        return place.split(whereSeparator: \.isWhitespace).filter { $0.count > 3 && $0.first?.isUppercase == true }.count > 1
    }

    /// «La oficina», «casa de Ana», «el dentista»: se va, y solo la persona sabe dónde queda. «Sala 4», «en línea» o «la casa», donde ya
    /// se está, no: eso no pide camino.
    static func isSomewhere(_ place: String) -> Bool {
        let said = words(place), there = said.filter { !["el", "la", "los", "las", "un", "una", "mi", "tu", "su", "en", "de", "del", "a", "al", "donde"].contains($0) }
        guard there != ["casa"], there != ["hogar"], there != ["depto"], there != ["departamento"] else { return false }
        return said.contains(where: goals.contains) && !said.contains(where: indoors.contains)
    }

    /// «Llévame a la farmacia»: sirve la que quede más cerca. «Al dentista» es uno, y solo la persona sabe cuál.
    static func isAnyNearby(_ place: String) -> Bool { nearest(place) != nil || nearby.contains(plain(place)) }
    private static let fuel: Set<String> = ["bencinera", "gasolinera", "servicentro", "bomba", "bomba de bencina", "estacion de servicio"]
    private static let nearby: Set<String> = Set("""
    supermercado super minimarket almacen farmacia banco cajero mall hospital cafe cafeteria restaurante restaurant panaderia ferreteria libreria \
    estacionamiento playa parque plaza correo lavanderia cine bar pizzeria heladeria verduleria carniceria pasteleria botilleria kiosco comisaria optica
    """.split(whereSeparator: \.isWhitespace).map(String.init)).union(fuel).union(["cajero automatico", "centro comercial", "registro civil"])
    private static func plain(_ place: String) -> String { words(place).drop { ["el", "la", "los", "las", "un", "una", "algun", "alguna"].contains($0) }.joined(separator: " ") }

    /// «La farmacia más cercana», «un cajero cerca»: pidió la que quede más cerca, así que no se le pregunta cuál. Devuelve de qué.
    static func nearest(_ place: String) -> String? {
        let tail = #",?\s+(?:que (?:me )?(?:quede|est[eé]) )?(?:m[aá]s )?(?:cercan[oa]s?|cerca)(?: (?:de|a) (?:aqu[ií]|ac[aá]|m[ií]|donde estoy))?[.!?\s]*$"#
        guard let range = place.range(of: tail, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let name = place[..<range.lowerBound].replacingOccurrences(of: #"^(?:el|la|los|las|un|una|alg[uú]n|alguna) "#, with: "", options: [.regularExpression, .caseInsensitive])
        return name.isEmpty ? nil : name.prefix(1).uppercased() + name.dropFirst()
    }

    /// Con qué palabras lo encuentra el mapa. «Bomba de bencina» trae una sola, y lejos; «centro comercial», una calle que se llama así.
    static func searched(_ place: String) -> String {
        let name = nearest(place) ?? place
        return fuel.contains(plain(name)) ? "Bencinera" : plain(name) == "centro comercial" ? "Mall" : name
    }

    private static let goals: Set<String> = Set("""
    casa departamento depto trabajo pega oficina oficinas colegio escuela liceo universidad uni facultad campus biblioteca gimnasio gym cancha estadio pileta \
    piscina parque plaza playa mall tienda supermercado super banco notaria hospital clinica consulta doctor doctora dentista restaurante restaurant cafe bar \
    iglesia taller
    """.split(whereSeparator: \.isWhitespace).map(String.init))
    private static let indoors: Set<String> = Set("""
    sala piso torre living cocina patio pieza online virtual zoom meet teams whatsapp facetime telefono videollamada llamada internet linea lab laboratorio box \
    aula salon auditorio bloque pabellon modulo anexo remoto distancia confirmar definir asignar pendiente aca aqui afuera
    """.split(whereSeparator: \.isWhitespace).map(String.init))

    /// Lo que encontró Apple Maps es lo que se buscaba: comparten alguna palabra propia.
    static func matches(_ place: String, found: [String?]) -> Bool {
        let wanted = words(place), own = wanted.filter { !common.contains($0) && $0.count > 2 && $0.contains(where: \.isLetter) }
        let names = Set(found.compactMap { $0 }.flatMap(words))
        return (own.isEmpty ? wanted.filter { $0.count > 3 } : own).contains(where: names.contains)
    }

    // MARK: Cómo se dice

    static func span(_ minutes: Int) -> String { FreeTime.length(minutes) }

    /// Debajo de la actividad, en Hoy.
    static func line(_ trip: Trip, now: Date, locale: Locale = .current, calendar: Calendar = .current) -> String {
        let travel = "\(span(trip.minutes)) \(trip.mode.phrase)"
        if trip.leaveAt <= now { return "Sal ahora · \(travel)" }
        return "Sal \(NotificationCopy.atClock(trip.leaveAt, locale: locale, timeZone: calendar.timeZone)) · \(travel)"
    }

    static let title = "Es hora de salir"

    /// Tocar el aviso abre el camino. `app`: con la que va siempre, si ya la eligió.
    static func body(_ event: FocusEvent, _ trip: Trip, app: RouteApp? = nil, calendar: Calendar = .current) -> String {
        let title = SpokenTitle(event.title), at = NotificationCopy.atClock(event.startTime, timeZone: calendar.timeZone), what: String
        // «Llegar a la reunión» no empieza: «Tienes que llegar a la reunión a las 3:30».
        if case .action = title { what = "T" + title.obligation.dropFirst() } else { what = "\(title.cited) empieza" }
        // Es el último momento en que sirve: todavía está en la casa.
        let take = event.toTake.map { " \($0)." } ?? ""
        return NotificationCopy.closed("\(what) \(at)") + take + " Son \(span(trip.minutes)) \(trip.mode.phrase) hasta \(trip.found). "
            + (app.map { "Toca para ir con \($0.name)." } ?? "Toca para ver el camino.")
    }

    /// El aviso de cada viaje que todavía sirve. Uno que ya pasó no suena: se ve en Hoy.
    static func alerts(_ trips: [Trip], events: [FocusEvent], app: RouteApp? = nil, now: Date) -> [LeaveAlert] {
        let byID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return trips.compactMap { trip in
            guard let event = byID[trip.eventID], trip.fits(event), trip.minutes >= shortest, trip.leaveAt > now else { return nil }
            return LeaveAlert(eventID: event.id, fireDate: trip.leaveAt, title: title, body: body(event, trip, app: app))
        }.sorted { $0.fireDate < $1.fireDate }
    }
}

struct LeaveAlert: Equatable, Identifiable {
    static let identifierPrefix = "focus-leave-"
    let eventID: UUID
    let fireDate: Date
    let title: String
    let body: String
    var id: String { Self.identifierPrefix + eventID.uuidString }
}
