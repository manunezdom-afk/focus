import CoreLocation
import Foundation

/// Un lugar de la persona: «Casa», «Gimnasio». Vive solo en este iPhone. Al asistente le llega el nombre, nunca dónde queda.
struct SavedPlace: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    /// Para reconocerlo en la lista: «Av. Principal 123».
    var address: String?

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

/// «Cuando llegue a la casa, recuérdame sacar la ropa»: avisa al llegar a un lugar o al salir de él, sin hora. Qué hay
/// que hacer lo dice su tarea; al completarla o borrarla, el aviso se va con ella.
struct PlaceAlert: Codable, Identifiable, Equatable {
    var id: UUID { taskID }
    let taskID: UUID
    /// Como lo dijo la persona. Puede que todavía no se sepa dónde queda.
    var place: String
    var leaving = false
    /// Cada vez, y no solo la próxima.
    var always = false
    var createdAt = Date()
    /// Desde cuándo lo tiene el iPhone en su lista de avisos.
    var queuedAt: Date?
    /// Cuándo se supo que ya avisó. El de cada vez no se agota.
    var firedAt: Date?

    /// El iPhone lo tenía en su lista y ya no: avisó. El de cada vez sigue en ella.
    func hasFired(waiting: Set<String>?) -> Bool {
        guard let waiting, queuedAt != nil, !always else { return false }
        return !waiting.contains(PlannedPlaceAlert.identifierPrefix + taskID.uuidString)
    }

    /// «Al llegar a tu casa», «Cada vez que salgas del trabajo».
    var label: String {
        if always { return "Cada vez que \(leaving ? "salgas \(PlaceName.from(place))" : "llegues \(PlaceName.to(place))")" }
        return leaving ? "Al salir \(PlaceName.from(place))" : "Al llegar \(PlaceName.to(place))"
    }
    /// Cuando el lugar ya se nombró: «al llegar», «cada vez que salgas».
    var moment: String { always ? "cada vez que \(leaving ? "salgas" : "llegues")" : leaving ? "al salir" : "al llegar" }
    /// «Llegaste a tu casa»: así empieza el aviso.
    var headline: String { leaving ? "Saliste \(PlaceName.from(place))" : "Llegaste \(PlaceName.to(place))" }
}

/// Lo que está listo para avisar: la tarea sigue pendiente y se sabe dónde queda el lugar.
struct PlannedPlaceAlert: Equatable {
    static let identifierPrefix = "focus-place-"
    /// Más chico, el iPhone no alcanza a notarlo; más grande, avisa en la esquina anterior.
    static let radius: CLLocationDistance = 150

    let alert: PlaceAlert
    let place: SavedPlace
    let title: String

    var id: String { Self.identifierPrefix + alert.taskID.uuidString }

    var region: CLCircularRegion {
        let region = CLCircularRegion(center: place.coordinate, radius: Self.radius, identifier: id)
        region.notifyOnEntry = !alert.leaving
        region.notifyOnExit = alert.leaving
        return region
    }
}

/// Dónde queda algo que tiene nombre y no es suyo: «Jumbo», «Clínica del Parque». Lo eligió una vez, entre los que mostró el mapa.
struct KnownPoint: Codable, Equatable {
    /// Como lo dijo.
    var name: String
    var address: String?
    var latitude: Double
    var longitude: Double

    /// El que quedó escrito en una actividad trae también su dirección, que va debajo.
    var shortName: String {
        guard let address, name.hasSuffix(", " + address) else { return name }
        return String(name.dropLast(address.count + 2))
    }
}

/// Los lugares y los avisos de esta cuenta en este iPhone.
struct PlaceBook: Codable, Equatable {
    /// iOS sigue veinte lugares por app como mucho: quedan unos de sobra.
    static let limit = 15
    /// Una tarea borrada se puede recuperar un rato: su aviso la espera.
    static let keepsFor: TimeInterval = 86_400

    var places: [SavedPlace] = []
    var alerts: [PlaceAlert] = []
    /// El iPhone que los tiene en su lista de avisos.
    var phone: String?
    /// Los que ya eligió para «Cómo llegar», el último al final.
    var known: [KnownPoint]?
    /// «Casa» y «Trabajo», si dijo que Waze ya sabe dónde quedan.
    var inWaze: [String]?
    static let mostKnown = 60

    /// Con una copia de seguridad en otro iPhone hay que ponerlos de nuevo: ese nunca los tuvo.
    func on(_ phone: String?) -> PlaceBook {
        guard phone != self.phone else { return self }
        var book = self
        book.phone = phone
        for index in book.alerts.indices where book.alerts[index].firedAt == nil { book.alerts[index].queuedAt = nil }
        return book
    }

    func place(named name: String) -> SavedPlace? {
        let key = PlaceName.key(name)
        return places.first { PlaceName.key($0.name) == key }
    }
    func alert(of taskID: UUID) -> PlaceAlert? { alerts.first { $0.taskID == taskID } }
    func point(of place: String) -> KnownPoint? {
        let key = Self.key(place)
        return known?.last { Self.key($0.name) == key }
    }
    mutating func remember(_ point: KnownPoint) {
        forget(point.name)
        known = ((known ?? []) + [point]).suffix(Self.mostKnown)
    }
    mutating func forget(_ place: String) {
        let key = Self.key(place)
        known = known?.filter { Self.key($0.name) != key }
    }
    /// «Llévame al Jumbo» y «Jumbo», escrito en una actividad, son el mismo.
    private static func key(_ place: String) -> String { PlaceName.key(place).replacingOccurrences(of: #"^(?:el|la|los|las) "#, with: "", options: .regularExpression) }

    /// Reemplaza al que tuviera esa tarea. Cambiar el lugar o el momento lo deja como nuevo.
    mutating func set(_ alert: PlaceAlert) {
        var alert = alert
        (alert.queuedAt, alert.firedAt) = (nil, nil)
        if let index = alerts.firstIndex(where: { $0.taskID == alert.taskID }) { alerts[index] = alert } else { alerts.append(alert) }
    }
    mutating func remove(_ taskID: UUID) { alerts.removeAll { $0.taskID == taskID } }

    /// Guarda dónde queda un lugar. Con el mismo nombre, se muda.
    mutating func save(_ place: SavedPlace) {
        let key = PlaceName.key(place.name)
        if let index = places.firstIndex(where: { $0.id == place.id || PlaceName.key($0.name) == key }) {
            let before = places[index]
            // Con otro nombre, sus avisos lo siguen.
            if PlaceName.key(before.name) != key { for item in alerts.indices where PlaceName.key(alerts[item].place) == PlaceName.key(before.name) { alerts[item].place = place.name } }
            places[index] = place
            places[index].id = before.id
        } else { places.append(place) }
    }

    /// Los que el iPhone tiene que vigilar, los más nuevos primero.
    func planned(tasks: [FocusTask]) -> [PlannedPlaceAlert] {
        let open = Dictionary(tasks.filter { !$0.done }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return Array(alerts.filter { $0.firedAt == nil }.sorted { $0.createdAt > $1.createdAt }.compactMap { alert -> PlannedPlaceAlert? in
            guard let task = open[alert.taskID], let place = place(named: alert.place) else { return nil }
            return PlannedPlaceAlert(alert: alert, place: place, title: task.title)
        }.prefix(Self.limit))
    }

    /// Cómo quedó la lista de avisos del iPhone. El que estaba en ella y ya no está, avisó. El que sacó Focus (sin permiso, con la
    /// tarea hecha) vuelve a esperar. `before`: la lista antes de tocarla; `nil`, no se sabe. Devuelve si algo cambió.
    mutating func note(before: Set<String>?, after: Set<String>, now: Date) -> Bool {
        let previous = alerts
        for index in alerts.indices where alerts[index].firedAt == nil {
            let id = PlannedPlaceAlert.identifierPrefix + alerts[index].taskID.uuidString
            if alerts[index].hasFired(waiting: before) { alerts[index].firedAt = now }
            else if after.contains(id) { alerts[index].queuedAt = alerts[index].queuedAt ?? now }
            else { alerts[index].queuedAt = nil }
        }
        return alerts != previous
    }

    /// Los de tareas que ya no existen. Una hecha los conserva por si la desmarcan.
    mutating func prune(tasks: [FocusTask], now: Date) {
        let known = Set(tasks.map(\.id))
        alerts.removeAll { !known.contains($0.taskID) && now.timeIntervalSince($0.createdAt) > Self.keepsFor }
    }

    /// Lo que se le cuenta al asistente: qué espera en qué lugar. Sin direcciones.
    func lines(tasks: [FocusTask]) -> [String] {
        let open = Dictionary(tasks.filter { !$0.done }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let waiting = alerts.filter { $0.firedAt == nil }.compactMap { alert in open[alert.taskID].map { "\(alert.label): \($0.title)" } }
        return waiting.isEmpty ? [] : ["avisos_lugar: " + String(waiting.prefix(6).joined(separator: ". ").prefix(180)) + "."]
    }
}

/// Lo que pidió conversando: «llegar | casa | Sacar la ropa», «siempre salir | trabajo | Marcar la salida».
struct PlaceAsk: Equatable {
    var place: String
    var title: String
    var leaving = false
    var always = false

    /// «Al llegar a tu casa».
    var label: String { PlaceAlert(taskID: UUID(), place: place, leaving: leaving, always: always).label }

    static func isPlace(key: String) -> Bool {
        AboutMe.fold(key).replacingOccurrences(of: " ", with: "_").hasPrefix("aviso_lugar")
    }

    init(place: String, title: String, leaving: Bool = false, always: Bool = false) {
        (self.place, self.title, self.leaving, self.always) = (place, title, leaving, always)
    }

    init?(_ value: String) {
        let parts = value.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count >= 3 else { return nil }
        let when = AboutMe.fold(parts[0]), title = parts[2...].joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard when.contains("llegar") || when.contains("salir"), !PlaceName.display(parts[1]).isEmpty, !title.isEmpty else { return nil }
        self.init(place: PlaceName.display(parts[1]), title: title, leaving: when.contains("salir"), always: when.contains("siempre"))
    }
}

/// Cómo se nombra un lugar. «La pega», «mi trabajo» y «la oficina» son el mismo; lo demás queda como lo dijo.
enum PlaceName {
    /// Las que se ofrecen con un toque.
    static let usual = ["Casa", "Trabajo", "Universidad", "Gimnasio", "Supermercado"]

    private static let same: [(name: String, words: Set<String>)] = [
        ("Casa", ["casa", "depa", "departamento", "depto", "apartamento", "hogar"]),
        ("Trabajo", ["trabajo", "oficina", "pega", "laburo", "chamba", "curro"]),
        ("Universidad", ["universidad", "u", "uni", "facultad", "campus"]),
        ("Colegio", ["colegio", "escuela", "liceo", "cole"]),
        ("Gimnasio", ["gimnasio", "gym", "gim"]),
        ("Supermercado", ["supermercado", "super"]),
    ]
    /// Se entienden igual y se escriben con la palabra de todos.
    private static let casual: Set<String> = ["depa", "depto", "hogar", "pega", "laburo", "chamba", "curro", "u", "uni", "cole", "gym", "gim", "super"]
    private static let own: Set<String> = ["casa", "departamento", "apartamento", "trabajo", "oficina", "universidad", "facultad", "colegio", "escuela", "liceo"]
    private static let feminine: Set<String> = [
        "casa", "oficina", "universidad", "facultad", "escuela", "farmacia", "feria", "clinica", "consulta", "iglesia", "plaza", "playa", "estacion", "biblioteca", "peluqueria", "barberia",
        "veterinaria", "panaderia", "ferreteria", "libreria", "tienda", "bodega", "parcela", "piscina", "cancha", "municipalidad", "comisaria", "parroquia", "verduleria", "carniceria", "lavanderia",
        "bencinera", "gasolinera", "guarderia", "sala", "cafeteria", "pieza", "obra", "fabrica", "empresa", "cocina", "sede", "bomba",
    ]
    private static let masculine: Set<String> = [
        "departamento", "apartamento", "trabajo", "campus", "colegio", "liceo", "gimnasio", "supermercado", "hospital", "consultorio", "aeropuerto", "banco", "parque", "mall", "terminal", "metro", "centro",
        "taller", "veterinario", "dentista", "medico", "jardin", "club", "estadio", "correo", "registro", "restaurante", "cafe", "local", "negocio", "almacen", "minimarket", "paradero", "estacionamiento", "campo",
        "edificio", "condominio", "refugio", "templo", "cementerio", "hotel", "teatro", "cine", "museo", "puerto", "muelle",
    ]

    /// «la casa» → «Casa»; «mi pega» → «Trabajo»; «La Serena» queda igual.
    static func display(_ said: String) -> String {
        var words = said.split(whereSeparator: \.isWhitespace).map(String.init)
        while let first = words.first, words.count > 1, [".", ","].contains(first) == false,
              ["mi", "mis", "tu", "tus", "su", "sus"].contains(AboutMe.fold(first)) || (["la", "el", "lo", "los", "las", "al", "a", "en", "de", "del"].contains(AboutMe.fold(first)) && isCommon(words[1])) {
            words.removeFirst()
        }
        while let last = words.last, let mark = last.last, ".,;:".contains(mark) { words[words.count - 1] = String(last.dropLast()) }
        guard let first = words.first, !first.isEmpty else { return "" }
        if words.count == 1, casual.contains(AboutMe.fold(first)), let known = same.first(where: { $0.words.contains(AboutMe.fold(first)) }) { return known.name }
        return ([first.prefix(1).uppercased() + first.dropFirst()] + words.dropFirst()).joined(separator: " ")
    }

    /// «Mi casa», «el trabajo»: solo la persona sabe dónde quedan.
    static func isTheirs(_ place: String) -> Bool { !isFoundByName(display(place)) }

    /// «Farmacia», «Costanera Center»: el mapa los encuentra por su nombre. La casa y el trabajo de alguien, no.
    static func isFoundByName(_ name: String) -> Bool {
        let first = AboutMe.fold(name.split(separator: " ").first.map(String.init) ?? "")
        return !own.contains(first) && !["pieza", "obra", "sala", "bodega", "parcela", "local", "negocio", "taller", "empresa", "sede"].contains(first)
    }

    static func isCommon(_ word: String) -> Bool {
        let plain = AboutMe.fold(word).trimmingCharacters(in: .punctuationCharacters)
        return feminine.contains(plain) || masculine.contains(plain) || same.contains { $0.words.contains(plain) }
    }

    /// Dos nombres con la misma clave son el mismo lugar.
    static func key(_ name: String) -> String {
        let plain = AboutMe.fold(display(name))
        return same.first { $0.words.contains(plain) }.map { AboutMe.fold($0.name) } ?? plain
    }

    /// «a tu casa», «al gimnasio», «a la farmacia», «a la casa de tu mamá», «a Costanera Center».
    static func to(_ name: String) -> String { joined("a", name) }
    /// «de tu casa», «del gimnasio», «de la farmacia».
    static func from(_ name: String) -> String { joined("de", name) }
    /// «tu casa», «el gimnasio», «la farmacia».
    static func the(_ name: String) -> String {
        let text = to(name)
        return text.hasPrefix("al ") ? "el " + text.dropFirst(3) : String(text.dropFirst(2))
    }

    private static func joined(_ link: String, _ name: String) -> String {
        let words = name.split(separator: " ").map(String.init)
        guard let first = words.first else { return link }
        let plain = AboutMe.fold(first), rest = words.dropFirst().map(SpokenTitle.secondPerson)
        let whole = ([first.lowercased()] + rest).joined(separator: " ")
        if words.count == 1, own.contains(plain) { return "\(link) tu \(whole)" }
        if feminine.contains(plain) { return "\(link) la \(whole)" }
        if masculine.contains(plain) { return "\(link)l \(whole)" }
        return "\(link) " + ([first] + rest).joined(separator: " ")
    }
}
