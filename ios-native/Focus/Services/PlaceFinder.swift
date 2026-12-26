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
        var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    }
    enum State: Equatable { case idle, searching, results([Found]), nothing, offline }

    @Published private(set) var state = State.idle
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
            let answer = await Self.look(for: query)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { self?.state = answer }
        }
    }

    /// Deja de buscar. Lo que ya encontró queda: quien vuelve elige otro de la lista.
    func stop() {
        task?.cancel()
        if state == .searching { state = .idle }
    }

    /// Lo que hay con ese nombre o en esa dirección, primero lo más cercano a la persona.
    static func look(for query: String) async -> State {
        #if DEBUG
        if preview != nil { return query.localizedCaseInsensitiveContains("nada") ? .nothing : .results(previewResults) }
        #endif
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let here = HomeCity.shared.lastKnown {
            request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 50_000, longitudinalMeters: 50_000)
        }
        do {
            let items = try await MKLocalSearch(request: request).start().mapItems
            let found = items.prefix(8).map { item in
                let place = item.placemark
                return Found(name: item.name ?? query, address: address(place), latitude: place.coordinate.latitude, longitude: place.coordinate.longitude)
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
    static let previewResults = [
        Found(name: "Avenida Principal 123", address: "Avenida Principal 123, Valparaíso", latitude: -33.0458, longitude: -71.6197),
        Found(name: "Avenida Principal 1230", address: "Avenida Principal 1230, La Serena", latitude: -29.9027, longitude: -71.2520),
    ]
    #endif
}
