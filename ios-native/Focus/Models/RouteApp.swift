import Foundation

/// Un lugar al que se llega: como lo dijo la persona y, si se sabe, su punto en el mapa.
struct Destination: Codable, Equatable, Hashable {
    let name: String
    var address: String?
    var latitude: Double?
    var longitude: Double?

    init(_ name: String, address: String? = nil, latitude: Double? = nil, longitude: Double? = nil) {
        (self.name, self.address, self.latitude, self.longitude) = (name, address, latitude, longitude)
    }

    init(_ place: SavedPlace) { self.init(place.name, address: place.address, latitude: place.latitude, longitude: place.longitude) }

    /// «-33.4372,-70.6506»: con punto, aunque el iPhone escriba los decimales con coma.
    var point: String? {
        guard let latitude, let longitude else { return nil }
        return String(format: "%.6f,%.6f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
    }
}

/// Con qué app se abre el camino (pedido del dueño, 31-12-2026). Focus solo la abre con el destino puesto: no le pide datos ni
/// recibe nada de ella. Los enlaces son los que publica cada una (`docs/focus-2/CONEXIONES.md`).
enum RouteApp: String, Codable, CaseIterable, Identifiable {
    case maps, google, waze, uber, moovit

    var id: String { rawValue }
    /// Una que esta versión no conoce no puede borrar el resto de los ajustes.
    init(from decoder: Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .maps
    }

    var name: String {
        switch self {
        case .maps: return "Mapas"
        case .google: return "Google Maps"
        case .waze: return "Waze"
        case .uber: return "Uber"
        case .moovit: return "Moovit"
        }
    }

    /// Para saber si está en este iPhone. Tienen que estar también en `LSApplicationQueriesSchemes`. Mapas viene siempre.
    var scheme: String? {
        switch self {
        case .maps: return nil
        case .google: return "comgooglemaps"
        case .waze: return "waze"
        case .uber: return "uber"
        case .moovit: return "moovit"
        }
    }

    /// Uber y Moovit no buscan un nombre. Waze sí, pero entonces muestra una lista en vez de partir a navegar: con el punto, parte sola.
    var needsPoint: Bool { [.uber, .moovit, .waze].contains(self) }
    /// Las que, sin el punto, igual pueden buscar lo que se les escribe.
    var canSearch: Bool { ![.uber, .moovit].contains(self) }

    /// La app sola, sin destino. «Abre Waze».
    var front: URL? { URL(string: scheme.map { "\($0)://" } ?? "https://maps.apple.com/") }

    /// «La casa» y «el trabajo» que la persona ya tiene guardados en Waze. Focus no los ve: Waze parte hacia ellos.
    static func wazeOwn(_ place: String) -> URL? {
        let favorite = ["casa": "home", "trabajo": "work"][PlaceName.key(place)]
        return favorite.flatMap { link("waze://", [("favorite", $0), ("navigate", "yes")]) }
    }

    /// `nil`: a esta app le falta saber dónde queda.
    func url(to place: Destination, mode: TravelMode) -> URL? {
        let words = place.address ?? place.name
        switch self {
        case .maps:
            let way = switch mode { case .driving: "d"; case .transit: "r"; case .walking: "w" }
            return Self.link("https://maps.apple.com/", [("daddr", place.point ?? words), ("dirflg", way)])
        case .google:
            let way = switch mode { case .driving: "driving"; case .transit: "transit"; case .walking: "walking" }
            return Self.link("comgooglemaps://", [("daddr", place.point ?? words), ("directionsmode", way)])
        case .waze:
            // `waze://` la abre siempre. Con `https://waze.com/ul` terminaba en Safari quien alguna vez eligió quedarse en la página.
            return Self.link("waze://", place.point.map { [("ll", $0), ("navigate", "yes")] } ?? [("q", words)])
        case .uber:
            guard let latitude = place.latitude, let longitude = place.longitude else { return nil }
            return Self.link("uber://", [("action", "setPickup"), ("pickup", "my_location"), ("dropoff[latitude]", Self.number(latitude)), ("dropoff[longitude]", Self.number(longitude)),
                                         ("dropoff[nickname]", place.name), ("dropoff[formatted_address]", words)])
        case .moovit:
            guard let latitude = place.latitude, let longitude = place.longitude else { return nil }
            return Self.link("moovit://directions", [("dest_lat", Self.number(latitude)), ("dest_lon", Self.number(longitude)), ("dest_name", place.name), ("auto_run", "true"),
                                                     ("partner_id", "Focus")])
        }
    }

    private static func number(_ value: Double) -> String { String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), value) }

    /// Todo lo que no es letra ni número va codificado: un «&» o un «+» en el nombre de un lugar cortaba el enlace.
    static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    /// Un punto («-33.04,-71.62») va con su coma: así están los ejemplos de Waze y de Google para el iPhone.
    static func link(_ base: String, _ items: [(String, String)]) -> URL? {
        func coded(_ text: String) -> String {
            text.range(of: #"^-?[\d.]+,-?[\d.]+$"#, options: .regularExpression) != nil ? text : text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
        }
        let query = items.map { "\(coded($0.0))=\(coded($0.1))" }.joined(separator: "&")
        return URL(string: query.isEmpty ? base : "\(base)?\(query)")
    }
}
