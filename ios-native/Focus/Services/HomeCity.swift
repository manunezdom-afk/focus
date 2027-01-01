import CoreLocation

/// Qué tan listo está el iPhone para avisar al llegar a un lugar.
enum PlaceAccess: Equatable { case ready, ask, denied, approximate }

/// En qué ciudad está la persona, con el permiso de ubicación del iPhone. Se mira una vez y solo
/// cuando ella lo toca. Queda el nombre de la ciudad: las coordenadas no se guardan ni se envían a Focus.
@MainActor
final class HomeCity: NSObject, CLLocationManagerDelegate {
    enum Answer: Equatable {
        /// «Viña del Mar, Chile».
        case found(String)
        case denied
        /// Sin señal, sin internet o en medio de otra búsqueda.
        case unavailable
    }

    static let shared = HomeCity()

    private let manager = CLLocationManager()
    private var permission: CheckedContinuation<Void, Never>?
    private var position: CheckedContinuation<CLLocation?, Never>?
    private var isSearching = false

    private override init() {
        super.init()
        manager.delegate = self
        // Con la aproximada el punto puede caer en la comuna de al lado o en el mar. Aquí basta con un kilómetro.
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// Dijo que no antes: iOS no vuelve a mostrar la pregunta.
    var isDenied: Bool {
        #if DEBUG
        if let preview = Self.preview { return preview == .denied }
        #endif
        return [.denied, .restricted].contains(manager.authorizationStatus)
    }

    /// Muestra el permiso de Apple si todavía no se contesta, y busca la ciudad.
    func find() async -> Answer {
        #if DEBUG
        if let preview = Self.preview { return preview }
        #endif
        guard !isSearching else { return .unavailable }
        isSearching = true
        defer { isSearching = false }
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { permission = $0; manager.requestWhenInUseAuthorization() }
        }
        guard !isDenied else { return .denied }
        guard let place = await locate() else { return .unavailable }
        guard let found = await placemark(around: place), let name = Self.name(city: found.locality, province: found.subAdministrativeArea, region: found.administrativeArea,
                                              country: found.country, code: found.isoCountryCode) else { return .unavailable }
        return .found(name)
    }

    /// Para calcular cuánto se demora en llegar. Muestra el permiso de Apple si todavía no se contesta.
    func allow() async -> Bool {
        #if DEBUG
        if let preview = PlaceFinder.preview { return preview != .denied }
        if TravelTimes.preview != nil || Self.preview != nil { return Self.preview != .denied }
        #endif
        if manager.authorizationStatus == .notDetermined, permission == nil {
            await withCheckedContinuation { permission = $0; manager.requestWhenInUseAuthorization() }
        }
        return [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus)
    }

    /// Dónde está ahora, si ya lo permitió. No muestra ninguna pregunta.
    func whereabouts(within seconds: Double = 20) async -> CLLocation? {
        guard !isSearching, [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) else { return nil }
        // Una de hace un rato basta: nadie cambia de barrio en dos minutos.
        if let last = manager.location, last.timestamp.timeIntervalSinceNow > -120, last.horizontalAccuracy >= 0, last.horizontalAccuracy < 500 { return last }
        isSearching = true
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        defer { isSearching = false; manager.desiredAccuracy = kCLLocationAccuracyKilometer }
        return await locate(within: seconds)
    }

    /// Para saber qué hay cerca. Basta con lo último que supo el iPhone, salvo `isNow`: «la más cercana» parte de donde está en este momento.
    /// No muestra ninguna pregunta ni hace esperar: quien tocó «Ir con Waze» va saliendo.
    func near(isNow: Bool = false) async -> CLLocation? {
        if let last = lastKnown, !isNow || last.timestamp.timeIntervalSinceNow > -180 { return last }
        return await whereabouts(within: 5)
    }

    /// Si el iPhone puede notar que llegó a un lugar. Con la ubicación aproximada no se entera.
    var access: PlaceAccess {
        #if DEBUG
        if let preview = PlaceFinder.preview { return preview }
        #endif
        switch manager.authorizationStatus {
        case .notDetermined: return .ask
        case .authorizedWhenInUse, .authorizedAlways: return manager.accuracyAuthorization == .fullAccuracy ? .ready : .approximate
        default: return .denied
        }
    }

    /// Lo último que supo el iPhone, para buscar cerca. No enciende el GPS.
    var lastKnown: CLLocation? {
        #if DEBUG
        if OutsideApps.preview != nil { return CLLocation(latitude: -33.0458, longitude: -71.6197) }
        #endif
        return [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) ? manager.location : nil
    }

    /// El punto en que está ahora, para guardar un lugar suyo. `nil`: sin permiso, sin señal o con la aproximada.
    func spot() async -> PlaceFinder.Found? {
        #if DEBUG
        if let preview = PlaceFinder.preview { return preview == .ready ? PlaceFinder.previewResults[0] : nil }
        #endif
        guard await allow(), !isSearching, manager.accuracyAuthorization == .fullAccuracy else { return nil }
        isSearching = true
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        defer { isSearching = false; manager.desiredAccuracy = kCLLocationAccuracyKilometer }
        // Peor que eso, avisaría en la casa de al lado o a la vuelta de la esquina.
        guard let here = await locate(), here.horizontalAccuracy >= 0, here.horizontalAccuracy <= 100 else { return nil }
        let address = await placemark(at: here).flatMap(PlaceFinder.address)
        return PlaceFinder.Found(name: address ?? "Aquí", address: address, latitude: here.coordinate.latitude, longitude: here.coordinate.longitude)
    }

    /// La dirección de un punto del mapa, para mostrarla. Se la pregunta a Apple.
    func address(at point: CLLocationCoordinate2D) async -> String? {
        #if DEBUG
        if PlaceFinder.preview != nil { return PlaceFinder.previewResults[0].address }
        #endif
        return await placemark(at: CLLocation(latitude: point.latitude, longitude: point.longitude)).flatMap(PlaceFinder.address)
    }

    /// Quien da solo la ubicación aproximada puede quedar en el mar o en un cerro, donde no hay
    /// ciudad: se mira alrededor y vale la que más se repite.
    private func placemark(around place: CLLocation) async -> CLPlacemark? {
        let center = await placemark(at: place)
        guard center?.locality == nil else { return center }
        let point = place.coordinate, reach = min(max(place.horizontalAccuracy, 3_000), 10_000) / 111_000
        var near: [CLPlacemark] = []
        for (north, east) in [(0.0, 1.0), (1.0, 0.0), (-1.0, 0.0), (0.0, -1.0)] {
            let side = CLLocation(latitude: point.latitude + north * reach,
                                  longitude: point.longitude + east * reach / max(cos(point.latitude * .pi / 180), 0.2))
            if let found = await placemark(at: side), found.locality != nil { near.append(found) }
        }
        func votes(_ mark: CLPlacemark) -> Int { near.filter { $0.locality == mark.locality }.count }
        return near.max { votes($0) < votes($1) } ?? center
    }

    private func placemark(at place: CLLocation) async -> CLPlacemark? {
        try? await CLGeocoder().reverseGeocodeLocation(place, preferredLocale: Locale(identifier: "es")).first
    }

    private func locate(within seconds: Double = 20) async -> CLLocation? {
        let limit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.finish(nil) }
        }
        defer { limit.cancel() }
        return await withCheckedContinuation { position = $0; manager.requestLocation() }
    }

    private func finish(_ location: CLLocation?) {
        position?.resume(returning: location)
        position = nil
    }

    // iOS avisa en el hilo donde se creó `manager`, que es el principal.
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let answered = manager.authorizationStatus != .notDetermined
        MainActor.assumeIsolated {
            guard answered else { return }
            permission?.resume()
            permission = nil
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        MainActor.assumeIsolated { finish(last) }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { finish(nil) }
    }

    /// «Viña del Mar, Chile». Lejos de una ciudad vale la provincia; «Vivo en Región de Valparaíso» no lo
    /// dice nadie, así que con solo la región es mejor no saberlo.
    static func name(city: String?, province: String?, region: String?, country: String?, code: String?) -> String? {
        let places = [city, province, region].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { place in
            !place.isEmpty && !["Región", "Provincia", "Departamento", "Estado", "Conurbación"].contains { place.hasPrefix($0) }
        }
        guard var place = places.first else { return nil }
        // Quien vive en Providencia dice que vive en Santiago. Apple llama «Santiago de Chile» a la provincia.
        if code == "CL", region?.contains("Metropolitana") == true,
           [city, province].contains(where: { ["santiago", "santiago de chile", "cordillera"].contains(AboutMe.fold(($0 ?? "").replacingOccurrences(of: "Provincia de ", with: ""))) }) {
            place = "Santiago"
        }
        // Y en la capital de México, Apple da la alcaldía.
        if code == "MX", [province, region].contains(where: { ["Ciudad de México", "CDMX"].contains($0 ?? "") }) { place = "Ciudad de México" }
        return country.map { "\(place), \($0)" } ?? place
    }

    #if DEBUG
    /// QA (`--ui-testing --city-preview=Valdivia, Chile`, o `=denied`): sin permiso, GPS ni internet.
    private static var preview: Answer? {
        let args = CommandLine.arguments, flag = "--city-preview="
        guard args.contains("--ui-testing"), let value = args.first(where: { $0.hasPrefix(flag) })?.dropFirst(flag.count) else { return nil }
        return value == "denied" ? .denied : value == "unavailable" ? .unavailable : .found(String(value))
    }
    #endif
}
