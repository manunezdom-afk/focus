import CoreLocation
import MapKit
import SwiftUI

/// Busca en Apple Maps dónde queda un lugar mientras se escribe. Nada se guarda hasta que la persona elige.
@MainActor
final class PlaceFinder: ObservableObject {
    struct Found: Identifiable, Equatable {
        let id = UUID()
        var name: String
        var address: String?
        var latitude: Double
        var longitude: Double
        /// Todo lo que el mapa dice de dónde queda, para saber si es el que se buscaba: con la región y el código postal.
        var text: String?
        var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    }
    enum State: Equatable { case idle, searching, results([Found]), nothing, offline }

    @Published private(set) var state = State.idle
    /// Dónde vive. Sin saber dónde está, evita el mismo nombre en otro país.
    var city: String?
    private var task: Task<Void, Never>?

    /// Espera a que se deje de escribir: Apple limita cuántas búsquedas acepta por minuto.
    func search(_ text: String) {
        task?.cancel()
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 3 else { return state = .idle }
        state = .searching
        task = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            var answer = await Self.look(for: LeaveTime.searched(query), city: self?.city, limit: 25)
            guard !Task.isCancelled else { return }
            if case .results(let found) = answer { answer = .results(Array(PlaceGuess.ordered(found, for: query, here: HomeCity.shared.lastKnown).prefix(8))) }
            withAnimation(.easeOut(duration: 0.2)) { self?.state = answer }
        }
    }

    /// Deja de buscar. Lo que ya encontró queda: quien vuelve elige otro de la lista.
    func stop() {
        task?.cancel()
        if state == .searching { state = .idle }
    }

    /// Lo que hay con ese nombre o en esa dirección, primero lo más cercano a la persona.
    static func look(for query: String, city: String? = nil, limit: Int = 8) async -> State {
        #if DEBUG
        if preview != nil || OutsideApps.preview != nil { return previewAnswer(query) }
        #endif
        // «Una pizzería» no es un local que se llame «UNA Pizza»: ese artículo no es de ningún nombre.
        let query = query.replacingOccurrences(of: #"^(?:un|una|alg[uú]n|alguna)\s+(?=\S)"#, with: "", options: [.regularExpression, .caseInsensitive])
        let bare = query.replacingOccurrences(of: #"^(?:el|la|los|las)\s+(?=\S)"#, with: "", options: [.regularExpression, .caseInsensitive]), said = AboutMe.fold(query)
        let here = HomeCity.shared.lastKnown
        // «Banco», «cine»: el mapa contesta con los de la capital aunque haya uno a la vuelta. Lo que sirve en cualquier parte se busca solo alrededor.
        if here != nil, LeaveTime.isAnyNearby(query), case .results(let near) = await ask(for: bare, city: city, limit: limit, isAround: true) { return .results(near) }
        var first = await ask(for: query, city: city, limit: limit)
        // «El Jumbo» trae primero los de calles que empiezan con «El», aunque queden lejos: el mapa busca también el artículo. «La Serena» sí se llama así.
        if bare != query {
            var isNamedSo = false
            if case .results(let found) = first { isNamedSo = found.contains { AboutMe.fold($0.name).contains(said) } }
            if !isNamedSo, case .results(let found) = await ask(for: bare, city: city, limit: limit) { first = .results(found) }
        }
        // «Notaría»: trae muchas y todas lejos. Van primero las de la zona. Un nombre que sí existe allá, o una ciudad, queda como está.
        guard let here, case .results(let found) = first, found.count > 1,
              !found.contains(where: { $0.isTown || $0.distance(from: here) <= PlaceGuess.far || PlaceGuess.isSameName($0.name, query) }),
              case .results(let near) = await ask(for: bare, city: city, limit: limit, isAround: true) else { return first }
        return .results(Array((near.prefix(max(limit / 2, 1)) + found).prefix(limit)))
    }

    /// - Parameter isAround: solo lo que queda en la zona. Sin eso, la zona es apenas una preferencia para el mapa.
    private static func ask(for query: String, city: String?, limit: Int, isAround: Bool = false) async -> State {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let here = HomeCity.shared.lastKnown {
            var reach: CLLocationDistance = 50_000
            if isAround {
                // Antes de iOS 18 no se puede exigir: con una zona chica, casi siempre la respeta.
                if #available(iOS 18.0, *) { request.regionPriority = .required } else { reach = 12_000 }
            }
            request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: reach, longitudinalMeters: reach)
        } else if let city { request.naturalLanguageQuery = "\(query), \(city)" }
        let search = MKLocalSearch(request: request)
        // Con mala señal no contesta nunca: a los seis segundos sigue sin eso.
        let patience = Task {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { search.cancel() }
        }
        defer { patience.cancel() }
        do {
            let items = try await search.start().mapItems, places = items.filter { $0.pointOfInterestCategory != .publicTransport }
            // «Hospital» es también el nombre de un paradero.
            let isStop = AboutMe.fold(query).range(of: #"\b(?:estacion|metro|paradero|parada|terminal|tren|bus|buses)\b"#, options: .regularExpression) != nil
            let found = (isStop || places.isEmpty ? items : places).prefix(limit).map { item in
                let place = item.placemark
                return Found(name: item.name ?? query, address: address(place), latitude: place.coordinate.latitude, longitude: place.coordinate.longitude, text: place.title)
            }
            return found.isEmpty ? .nothing : .results(found)
        } catch {
            return (error as? MKError)?.code == .placemarkNotFound ? .nothing : .offline
        }
    }

    /// «Av. Principal 123, Viña del Mar».
    static func address(_ place: CLPlacemark) -> String? {
        let street = [place.thoroughfare, place.subThoroughfare].compactMap { $0 }.joined(separator: " ")
        let parts = [street, place.subLocality == place.locality ? nil : street.isEmpty ? place.subLocality : nil, place.locality].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    #if DEBUG
    /// Solo para las pruebas de lógica.
    static var testAccess: PlaceAccess?
    /// QA (`--ui-testing --place-preview[=denied|approximate|ask]`): sin permiso, GPS ni internet.
    static var preview: PlaceAccess? {
        if let testAccess { return testAccess }
        let args = CommandLine.arguments, flag = "--place-preview"
        guard args.contains("--ui-testing"), let value = args.first(where: { $0.hasPrefix(flag) }) else { return nil }
        switch value.dropFirst(flag.count) {
        case "=denied": return .denied
        case "=approximate": return .approximate
        default: return .ready
        }
    }
    /// «Jumbo» son tres, «Santiago» queda a 97 km y «Perdido» no está en el mapa. Lo demás aparece a la primera.
    private static func previewAnswer(_ query: String) -> State {
        let plain = AboutMe.fold(query)
        if plain.contains("nada") || plain.contains("perdid") { return .nothing }
        if plain.contains("sin internet") { return .offline }
        guard preview == nil else { return .results(previewResults) }
        if plain.contains("jumbo") {
            return .results([("Camino Real 3850, Placilla", -33.1142, -71.5664), ("Av. Argentina 51, Valparaíso", -33.0477, -71.6021), ("Gran Avenida 675, Valparaíso", -33.0262, -71.6391)]
                .map { Found(name: "Jumbo", address: $0.0, latitude: $0.1, longitude: $0.2, text: $0.0) })
        }
        let isFar = plain.contains("santiago"), address = isFar ? "Alameda 340, Santiago" : "Avenida Principal 123, Valparaíso"
        return .results([Found(name: query, address: address, latitude: isFar ? -33.4372 : -33.0458, longitude: isFar ? -70.6506 : -71.6197, text: address)])
    }
    static let previewResults = [
        Found(name: "Avenida Principal 123", address: "Avenida Principal 123, Valparaíso", latitude: -33.0458, longitude: -71.6197),
        Found(name: "Avenida Principal 1230", address: "Avenida Principal 1230, La Serena", latitude: -29.9027, longitude: -71.2520),
    ]
    #endif
}
