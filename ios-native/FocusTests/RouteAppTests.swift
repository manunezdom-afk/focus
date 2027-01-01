import CoreLocation
import XCTest
@testable import Focus

/// «Cómo llegar»: el enlace que entiende cada app, y qué lugares lo tienen.
@MainActor
final class RouteAppTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("RouteAppTests-\(UUID().uuidString)", isDirectory: true)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        OutsideApps.preview = nil
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore() -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                            deleteEvent: { _, _ in }, deleteTask: { _, _ in }), restoreAccount: false, schedulesNotifications: false)
    }

    private let words = Destination("Café & Pan, Av. Brasil 1420")
    private let point = Destination("Casa de Ana", address: "Los Aromos 12, Valdivia", latitude: -39.8142, longitude: -73.2459)

    private func items(_ url: URL?) -> [String: String] {
        let parts = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
        return Dictionary((parts?.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { first, _ in first }
    }

    func testAPlaceSaidWithWordsGoesWholeToTheAppsThatSearch() {
        // Un «&» en el nombre cortaba el enlace.
        XCTAssertEqual(items(RouteApp.maps.url(to: words, mode: .driving)), ["daddr": words.name, "dirflg": "d"])
        XCTAssertEqual(items(RouteApp.google.url(to: words, mode: .transit)), ["daddr": words.name, "directionsmode": "transit"])
        XCTAssertEqual(RouteApp.waze.url(to: words, mode: .driving)?.absoluteString, "waze://?q=Caf%C3%A9%20%26%20Pan%2C%20Av.%20Brasil%201420")
        XCTAssertTrue(RouteApp.google.url(to: words, mode: .walking)?.absoluteString.hasPrefix("comgooglemaps://?daddr=Caf%C3%A9%20%26%20Pan") == true)
        // Uber y Moovit no buscan un nombre.
        XCTAssertNil(RouteApp.uber.url(to: words, mode: .driving))
        XCTAssertNil(RouteApp.moovit.url(to: words, mode: .transit))
    }

    func testAKnownPointIsTheDestination() {
        let place = "-39.814200,-73.245900"
        XCTAssertEqual(point.point, place)
        XCTAssertEqual(items(RouteApp.maps.url(to: point, mode: .walking)), ["daddr": place, "dirflg": "w"])
        XCTAssertEqual(items(RouteApp.google.url(to: point, mode: .driving)), ["daddr": place, "directionsmode": "driving"])
        // Así abre la app de una, ya navegando: con las palabras Waze solo busca, y el enlace de su página puede terminar en Safari.
        XCTAssertEqual(RouteApp.waze.url(to: point, mode: .driving)?.absoluteString, "waze://?ll=-39.814200,-73.245900&navigate=yes")
        XCTAssertEqual(RouteApp.wazeOwn("mi casa")?.absoluteString, "waze://?favorite=home&navigate=yes")
        XCTAssertEqual(RouteApp.wazeOwn("la pega")?.absoluteString, "waze://?favorite=work&navigate=yes")
        XCTAssertNil(RouteApp.wazeOwn("casa de Ana"))
        XCTAssertEqual(items(RouteApp.uber.url(to: point, mode: .driving)), [
            "action": "setPickup", "pickup": "my_location", "dropoff[latitude]": "-39.814200", "dropoff[longitude]": "-73.245900",
            "dropoff[nickname]": "Casa de Ana", "dropoff[formatted_address]": "Los Aromos 12, Valdivia",
        ])
        XCTAssertEqual(items(RouteApp.moovit.url(to: point, mode: .transit)),
                       ["dest_lat": "-39.814200", "dest_lon": "-73.245900", "dest_name": "Casa de Ana", "auto_run": "true", "partner_id": "Focus"])
        // Como lo publica Uber.
        XCTAssertTrue(RouteApp.uber.url(to: point, mode: .driving)?.absoluteString.hasPrefix("uber://?action=setPickup&pickup=my_location&dropoff%5Blatitude%5D=-39.814200") == true)
    }

    /// Sin esto el iPhone contesta que no están, y nunca se ofrecerían.
    func testTheAppMayAskAboutEveryOne() throws {
        let asked = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "LSApplicationQueriesSchemes") as? [String])
        for scheme in RouteApp.allCases.compactMap(\.scheme) { XCTAssertTrue(asked.contains(scheme), scheme) }
        XCTAssertEqual(OutsideApps.shared.routes.last, .maps)
    }

    func testASettingFromANewerVersionKeepsTheRest() throws {
        var settings = AppSettings.defaults
        settings.routeApp = .waze
        settings.preferredName = "Leo"
        let saved = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: saved), settings)
        let newer = try XCTUnwrap(String(data: saved, encoding: .utf8)).replacingOccurrences(of: "\"waze\"", with: "\"otra\"")
        let read = try JSONDecoder().decode(AppSettings.self, from: Data(newer.utf8))
        XCTAssertEqual(read.routeApp, .maps)
        XCTAssertEqual(read.preferredName, "Leo")
    }

    func testOnlyWhatIsOnAMapHasAWay() {
        let store = makeStore()
        func event(_ place: String?, url: String? = nil, status: EventStatus = .scheduled) -> FocusEvent {
            FocusEvent(title: "Dentista", startTime: Date(), section: .personal, status: status, location: place, url: url)
        }
        XCTAssertEqual(store.destination(of: event("Clínica del Parque")), Destination("Clínica del Parque"))
        for place in [nil, "", "Sala 4", "la casa", "en línea"] { XCTAssertNil(store.destination(of: event(place)), place ?? "nil") }
        // «La oficina» no está en el mapa, y solo la persona sabe cuál es: también tiene camino, y se le pregunta una vez.
        XCTAssertEqual(store.destination(of: event("la oficina")), Destination("la oficina"))
        // La videollamada tiene su propio botón, y a lo que se canceló no se va.
        XCTAssertNil(store.destination(of: event("Clínica del Parque", url: "https://meet.google.com/abc-defg-hij")))
        XCTAssertNil(store.destination(of: event("Clínica del Parque", status: .cancelled)))
        // Después ya no se pregunta.
        XCTAssertTrue(store.savePlace(SavedPlace(name: "Oficina", latitude: -39.8142, longitude: -73.2459, address: "Los Aromos 12")))
        XCTAssertEqual(store.destination(of: event("la oficina"))?.point, "-39.814200,-73.245900")
    }

    /// Se pregunta una vez, y de nuevo solo si borró la que había elegido.
    func testTheAppIsChosenOnce() async {
        let store = makeStore()
        OutsideApps.preview = []
        XCTAssertEqual(store.routeApp, .maps, "Con Mapas sola no hay nada que elegir")
        OutsideApps.preview = ["waze", "uber"]
        XCTAssertEqual(OutsideApps.shared.routes, [.waze, .uber, .maps])
        XCTAssertNil(store.routeApp)
        store.updateSettings { $0.routeApp = .waze }
        XCTAssertEqual(store.routeApp, .waze)
        let place = Destination("Clínica del Parque")
        let opened = await store.openRoute(to: place, with: .waze, mode: nil)
        XCTAssertEqual(opened, .opened)
        XCTAssertEqual(OutsideApps.shared.opened, "waze://?ll=-33.045800,-71.619700&navigate=yes")
        // Uber también necesita el punto: se busca, y si no aparece se pregunta dónde queda. Nunca se abre vacía.
        let found = await store.openRoute(to: place, with: .uber, mode: nil), lost = await store.openRoute(to: Destination("Galpón Perdido"), with: .uber, mode: nil)
        XCTAssertEqual(found, .opened)
        XCTAssertTrue(OutsideApps.shared.opened?.contains("dropoff%5Blatitude%5D=-33.045800") == true)
        XCTAssertEqual(lost, .which([]))
        OutsideApps.preview = ["uber"]
        XCTAssertNil(store.routeApp)
    }

    /// Los avisos de lo que queda en otra parte traen «Cómo llegar»; los demás siguen igual.
    func testTheAlertBringsTheWay() throws {
        let start = Date().addingTimeInterval(7_200), fire = start.addingTimeInterval(-600)
        func category(_ place: String?, url: String? = nil, isReminder: Bool = false) -> String {
            let event = FocusEvent(title: "Dentista", startTime: start, section: .personal, location: place, url: url, isReminder: isReminder)
            return FocusAlerts.eventRequest(for: event, at: fire, owner: "yo", style: .focus, name: nil).content.categoryIdentifier
        }
        XCTAssertEqual(category("Clínica del Parque"), FocusAlerts.awayCategory)
        XCTAssertEqual(category("Sala 4"), FocusAlerts.eventCategory)
        XCTAssertEqual(category(nil), FocusAlerts.eventCategory)
        XCTAssertEqual(category("Clínica del Parque", url: "https://meet.google.com/abc-defg-hij"), FocusAlerts.eventCategory)
        XCTAssertEqual(category("Clínica del Parque", isReminder: true), FocusAlerts.reminderCategory)
        let leave = FocusAlerts.leaveRequest(LeaveAlert(eventID: UUID(), fireDate: fire, title: LeaveTime.title, body: ""), owner: "yo")
        XCTAssertEqual(leave.content.categoryIdentifier, FocusAlerts.leaveCategory)
        let actions = Dictionary(FocusAlerts.categories().map { ($0.identifier, $0.actions) }) { first, _ in first }
        XCTAssertEqual(actions[FocusAlerts.awayCategory]?.map(\.title), ["Cómo llegar", "Posponer 10 min"])
        XCTAssertEqual(actions[FocusAlerts.leaveCategory]?.map(\.title), ["Cómo llegar"])
    }
}

/// Cuál es el lugar, entre los que encontró el mapa. Waze parte a navegar apenas recibe el punto: llevar a la persona a otra parte es
/// peor que preguntarle (pedido del dueño, 01-01-2027). Los casos son como los contesta Apple Maps, con otros lugares.
@MainActor
final class PlaceGuessTests: XCTestCase {
    private var directory: URL!
    private let here = CLLocation(latitude: -33.0458, longitude: -71.6197)

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("PlaceGuessTests-\(UUID().uuidString)", isDirectory: true)
        FocusLocalStore.useTestingDirectory(directory)
        OutsideApps.preview = ["waze", "comgooglemaps"]
    }

    override func tearDown() async throws {
        OutsideApps.preview = nil
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore() -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                            deleteEvent: { _, _ in }, deleteTask: { _, _ in }), restoreAccount: false, schedulesNotifications: false)
    }
    /// `km`: a cuántos kilómetros al norte de aquí.
    private func found(_ name: String, _ address: String?, km: Double = 1, text: String? = nil) -> PlaceFinder.Found {
        .init(name: name, address: address, latitude: here.coordinate.latitude + km / 111.2, longitude: here.coordinate.longitude, text: text)
    }
    private func guess(_ said: String, _ all: [PlaceFinder.Found], from: CLLocation?? = nil) -> String {
        switch PlaceGuess(all, for: said, here: from ?? here) {
        case .sure(let one): return "es \(one.name)"
        case .unsure(let some): return "¿" + some.map(\.name).joined(separator: " | ")
        case .nothing: return "nada"
        case .offline: return "sin internet"
        }
    }

    func testTheOneThatWasSaid() {
        for (said, all) in [
            ("Café Turri", [found("Café Turri", "Templeman 147, Valparaíso")]),
            // Con otra forma de escribirlo, sigue siendo ese.
            ("Av. Brasil 1420", [found("Avenida Brasil 1420", "Avenida Brasil 1420, Valparaíso")]),
            ("Biblioteca Severín", [found("Biblioteca Santiago Severín", "Plaza Simón Bolívar 1653, Valparaíso")]),
            ("la biblioteca Severín", [found("Biblioteca Santiago Severín", "Plaza Simón Bolívar 1653, Valparaíso")]),
            // La dirección entera de una invitación, con su código postal y su país.
            ("Av. Brasil 1420, 2340000 Valparaíso, Región de Valparaíso, Chile", [found("Avenida Brasil 1420", "Avenida Brasil 1420, Valparaíso", text: "Avenida Brasil 1420, Valparaíso, Chile")]),
            // El que se llama igual, y no su estacionamiento.
            ("Museo Artequín", [found("Estacionamiento Museo Artequín", "Av. Portales 3530"), found("Museo Artequín", "Av. Portales 3530")]),
            // El mapa lo repite: es el mismo.
            ("Starbucks", [found("Starbucks", "Condell 1200"), found("Starbucks", "Condell 1200", km: 1.02)]),
            // Una ciudad: quien la nombra sabe que queda lejos.
            ("Valdivia", [found("Valdivia", nil, km: 800)]),
        ] { XCTAssertTrue(guess(said, all).hasPrefix("es "), "\(said): \(guess(said, all))") }
        XCTAssertEqual(guess("Museo Artequín", [found("Estacionamiento Museo Artequín", "Av. Portales 3530"), found("Museo Artequín", "Av. Portales 3530")]), "es Museo Artequín")
        XCTAssertEqual(guess("Clínica del Norte", [found("Clínica del Norte", "Los Carrera 1", km: 97)], from: .some(nil)), "es Clínica del Norte", "Sin saber dónde está no se puede decir que quede lejos")
    }

    func testWhenItIsNotClearItAsks() {
        // Hay varios: del más cercano al más lejano.
        XCTAssertEqual(guess("Jumbo", [found("Jumbo", "Lejos 1", km: 9), found("Jumbo", "Cerca 2", km: 2), found("Jumbo Bío Bío", "Más lejos 3", km: 40)]), "¿Jumbo | Jumbo | Jumbo Bío Bío")
        // Ninguno se llama así, sin más: va el orden del mapa, que pone el aeropuerto antes que su hotel.
        XCTAssertEqual(guess("Aeropuerto", [found("Aeropuerto del Norte", "Ruta 5", km: 82), found("Hotel Aeropuerto", "Ruta 5", km: 81)]), "¿Aeropuerto del Norte | Hotel Aeropuerto")
        // Las sugerencias al escribir van en el mismo orden.
        XCTAssertEqual(PlaceGuess.ordered([found("Jumbo", "Lejos 1", km: 9), found("Jumbo Bío Bío", "Más lejos 3", km: 40), found("Jumbo", "Cerca 2", km: 2)], for: "el jumbo", here: here).compactMap(\.address),
                       ["Cerca 2", "Lejos 1", "Más lejos 3"])
        // Cualquiera sirve: el más cercano, pero antes la que de verdad es una ferretería.
        XCTAssertEqual(guess("la ferretería", [found("Cerrajería Félix", "Quinta 1", km: 0.2), found("Ferretería La Sierra", "Quinta 2", km: 0.4), found("Ferretería Norte", "Quinta 3", km: 2.9)]),
                       "¿Ferretería La Sierra | Ferretería Norte | Cerrajería Félix")
        XCTAssertEqual(guess("lavandería", [found("Lavandería Sol", "Lejos 1", km: 50), found("Lavaseco Uno", "Cerca 2", km: 0.5)]), "¿Lavaseco Uno | Lavandería Sol")
        // Una sola se llama como lo dijo, y eso no la hace la que quería; si es la única que hay, sí.
        XCTAssertEqual(guess("farmacia", [found("Farmacia", "Lejos 9", km: 30), found("Cruz Verde", "Cerca 3", km: 0.3)]), "¿Cruz Verde | Farmacia")
        XCTAssertEqual(guess("farmacia", [found("Farmacia", "Cerca 9", km: 2)]), "es Farmacia")
        // Una calle que se llama parecido, con un número que nadie dijo.
        XCTAssertEqual(guess("terminal de buses", [found("Terminal de Buses 511-512", "Terminal de Buses 511-512, Valparaíso", km: 3)]), "¿Terminal de Buses 511-512")
        XCTAssertEqual(guess("Av. Brasil 2950", [found("Avenida Brasil 2950", "Avenida Brasil 2950, Valparaíso", km: 1)]), "es Avenida Brasil 2950")
        // Otra cosa que se parece: antes Waze partía a la avenida.
        XCTAssertEqual(guess("Universidad de Valparaíso", [found("Avenida Universidad", "Avenida Universidad, Valparaíso")]), "¿Avenida Universidad")
        // La mitad de la calle no es el número que dijo.
        XCTAssertEqual(guess("Libertad 1234", [found("Avenida Libertad", "Avenida Libertad, La Serena")]), "¿Avenida Libertad")
        // Se llama igual y queda a una hora: ¿es ese?
        XCTAssertEqual(guess("Clínica del Norte", [found("Clínica del Norte", "Los Carrera 1", km: 97)]), "¿Clínica del Norte")
        // Sirve cualquiera: los más cercanos, se llamen como se llamen.
        XCTAssertEqual(guess("supermercado", [found("Líder", "A 1", km: 5), found("Unimarc", "B 2", km: 1)]), "¿Unimarc | Líder")
        XCTAssertEqual(guess("Galpón Perdido", []), "nada")
        if case .unsure(let some) = PlaceGuess((1...25).map { found("Jumbo", "Calle \($0)", km: Double($0)) }, for: "Jumbo", here: here) { XCTAssertEqual(some.count, PlaceGuess.limit) } else { XCTFail() }
    }

    func testHowFarIsSaidAsAPersonWould() {
        let here = Locale(identifier: "es_CL")
        XCTAssertEqual([12, 420, 940, 1_700, 9_960, 97_300].map { PlaceFinder.Found.away($0, locale: here) }, ["a 50 m", "a 400 m", "a 950 m", "a 1,7 km", "a 10 km", "a 97 km"])
        XCTAssertEqual(found("Jumbo", "Av. Argentina 51, Valparaíso").label, "Jumbo, Av. Argentina 51, Valparaíso")
        XCTAssertEqual(found("Avenida Brasil 1420", "Avenida Brasil 1420, Valparaíso").label, "Avenida Brasil 1420, Valparaíso")
    }

    func testWhichPlacesHaveAWay() {
        for place in ["la oficina", "casa de Ana", "el dentista", "la consulta", "el colegio"] {
            XCTAssertTrue(LeaveTime.isSomewhere(place), place)
            XCTAssertFalse(LeaveTime.isOnTheMap(place), "\(place): el mapa traería los de otros")
        }
        for place in ["la casa", "mi casa", "Sala 4", "en línea", "por confirmar"] { XCTAssertFalse(LeaveTime.isSomewhere(place), place) }
        for place in ["la farmacia", "supermercado", "el cajero", "la bomba de bencina", "el cine", "un banco", "el centro comercial", "la veterinaria más cercana", "el Jumbo más cercano"] { XCTAssertTrue(LeaveTime.isAnyNearby(place), place) }
        for place in ["el dentista", "Farmacia Cruz Verde", "la oficina"] { XCTAssertFalse(LeaveTime.isAnyNearby(place), place) }
        XCTAssertEqual(["la farmacia más cercana", "un cajero que esté cerca", "el Jumbo más cerca de aquí", "una farmacia cercana", "la farmacia", "Cerca del río"].map { LeaveTime.nearest($0) ?? "—" },
                       ["Farmacia", "Cajero", "Jumbo", "Farmacia", "—", "—"])
        XCTAssertEqual(["la bomba de bencina más cercana", "gasolinera", "el centro comercial", "Café Turri"].map(LeaveTime.searched), ["Bencinera", "Bencinera", "Mall", "Café Turri"])
        // Una reunión por videollamada no pide camino aunque diga un lugar.
        let start = NovaResponder.referenceNow
        XCTAssertTrue(FocusEvent(title: "Dentista", startTime: start, location: "Clínica del Parque").isAway)
        XCTAssertFalse(FocusEvent(title: "Reunión", startTime: start, location: "https://meet.google.com/abc-defg-hij").isAway)
        XCTAssertFalse(FocusEvent(title: "Clase", startTime: start, location: "Sala 4").isAway)
        XCTAssertEqual(FocusEvent(title: "Cena", startTime: start, location: "Café Turri, Templeman 147, 2340000 Valparaíso, Chile").shownPlace, "Café Turri, Templeman 147")
        XCTAssertEqual(FocusEvent(title: "Cena en Café Turri", startTime: start, location: "Café Turri, Templeman 147, 2340000 Valparaíso, Chile").shownPlace, "Templeman 147, 2340000 Valparaíso")
    }

    /// Lo que pidió: que funcione perfecto. Se pregunta una vez cuál es, y desde ahí Waze parte directo hacia él.
    func testItAsksOnceAndThenGoesStraight() async {
        let store = makeStore(), place = Destination("Jumbo")
        let first = await store.openRoute(to: place, with: .waze, mode: nil)
        guard case .which(let all) = first, all.count == 3 else { return XCTFail("\(first)") }
        XCTAssertNil(OutsideApps.shared.opened, "Nada se abre sin saber cuál es")
        let chosen = store.remember(all[1], as: place)
        let opened = await store.openRoute(to: chosen, with: .waze, mode: nil)
        XCTAssertEqual(opened, .opened)
        let link = "waze://?ll=\(all[1].latitude.formatted(.number.precision(.fractionLength(6)).locale(Locale(identifier: "en_US_POSIX")))),\(all[1].longitude.formatted(.number.precision(.fractionLength(6)).locale(Locale(identifier: "en_US_POSIX"))))&navigate=yes"
        XCTAssertEqual(OutsideApps.shared.opened, link)
        // «Llévame al Jumbo», otra vez: ya sabe cuál.
        XCTAssertEqual(store.way(said: "el Jumbo"), .to(Destination("el Jumbo", address: chosen.address, latitude: chosen.latitude, longitude: chosen.longitude)))
        // Al volver a abrir Focus sigue sabiéndolo, también cuando una actividad lo nombra.
        FocusLocalStore.flush()
        let later = makeStore(), event = FocusEvent(title: "Compras", startTime: NovaResponder.referenceNow, location: "Jumbo")
        XCTAssertEqual(later.destination(of: event)?.point, chosen.point)
        // «Llévame a otro Jumbo»: se pregunta de nuevo.
        XCTAssertEqual(FocusDataStore.another("otro Jumbo"), "Jumbo")
        later.forgetPoint("Jumbo")
        XCTAssertNil(later.destination(of: event)?.point)
    }

    func testWhatOnlyThePersonKnowsIsAskedAndKept() async {
        let store = makeStore(), office = Destination("la oficina")
        let asked = await store.openRoute(to: office, with: .waze, mode: nil)
        XCTAssertEqual(asked, .which([]), "Lo que encontrara el mapa serían las de otros")
        store.remember(found("Edificio Mar", "Av. Errázuriz 755, Valparaíso"), as: office)
        XCTAssertNotNil(store.placeBook.place(named: "la oficina"), "Queda en «Tus lugares», donde se cambia")
        // «La farmacia» es la que quede más cerca cada vez.
        store.remember(found("Farmacia Ahumada", "Condell 1200"), as: Destination("la farmacia"))
        XCTAssertNil(store.destination(named: "la farmacia")?.point)
        // «Casa» ya está guardada en Waze: parte hacia ella sin que Focus sepa dónde queda.
        let home = Destination("mi casa")
        let unknown = await store.openRoute(to: home, with: .waze, mode: nil)
        XCTAssertEqual(unknown, .which([]))
        store.useWazeOwn(home)
        let own = await store.openRoute(to: home, with: .waze, mode: nil)
        XCTAssertEqual(own, .opened)
        XCTAssertEqual(OutsideApps.shared.opened, "waze://?favorite=home&navigate=yes")
    }

    /// «La farmacia más cercana»: ya dijo cuál. No pregunta ni la guarda, porque mañana puede ser otra.
    func testTheNearestOneIsNotAsked() async {
        let store = makeStore()
        let nearest = Destination("El Jumbo más cercano")
        XCTAssertEqual(store.way(said: "el Jumbo más cercano"), .to(nearest))
        let result = await store.openRoute(to: nearest, with: .waze, mode: nil)
        XCTAssertEqual(result, .opened)
        XCTAssertEqual(OutsideApps.shared.opened, "waze://?ll=-33.047700,-71.602100&navigate=yes")
        // Mapas buscaría un lugar que se llame así: también recibe el punto.
        let onMaps = await store.openRoute(to: nearest, with: .maps, mode: nil)
        XCTAssertEqual(onMaps, .opened)
        XCTAssertEqual(OutsideApps.shared.opened, "https://maps.apple.com/?daddr=-33.047700,-71.602100&dirflg=d")
        XCTAssertNil(store.placeBook.known)
        // Lo elegido queda como se llama, sin el artículo con que lo dijo.
        store.remember(found("Jumbo", "Av. Argentina 51"), as: Destination("El Jumbo"))
        XCTAssertEqual(store.placeBook.known?.map(\.name), ["Jumbo"])
        // «La serena» puede ser La Serena: no pierde su artículo. «El aeropuerto», sí.
        XCTAssertEqual(store.way(said: "la serena"), .to(Destination("La serena")))
        XCTAssertEqual(store.way(said: "el aeropuerto"), .to(Destination("Aeropuerto")))
        // «Una pizzería» buscaba un local que se llama «UNA Pizza».
        XCTAssertEqual(["un banco", "una pizzería", "algún cajero"].map { store.way(said: $0) }, [.to(Destination("Banco")), .to(Destination("Pizzería")), .to(Destination("Cajero"))])
    }

    /// Sin internet no se puede saber el punto: Waze lo busca con las palabras, que es mejor que nada.
    func testWithoutInternetWazeLooksForIt() async {
        let result = await makeStore().openRoute(to: Destination("Café sin internet"), with: .waze, mode: nil)
        XCTAssertEqual(result, .opened)
        XCTAssertEqual(OutsideApps.shared.opened?.hasPrefix("waze://?q="), true, OutsideApps.shared.opened ?? "nada")
    }

    /// Lo que guardó una versión anterior sigue ahí.
    func testPlacesSavedBeforeAreStillRead() throws {
        let old = #"{"places":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Casa","latitude":-33.04,"longitude":-71.62}],"alerts":[],"phone":"uno"}"#
        var book = try JSONDecoder().decode(PlaceBook.self, from: Data(old.utf8))
        XCTAssertEqual(book.places.map(\.name), ["Casa"])
        XCTAssertNil(book.known)
        for index in 0..<(PlaceBook.mostKnown + 5) { book.remember(KnownPoint(name: "Lugar \(index)", address: nil, latitude: 1, longitude: 2)) }
        book.remember(KnownPoint(name: "el lugar 64", address: "Otra 1", latitude: 3, longitude: 4))
        XCTAssertEqual(book.known?.count, PlaceBook.mostKnown, "Salen los más antiguos, y uno no queda dos veces")
        XCTAssertEqual(book.point(of: "Lugar 64")?.latitude, 3)
    }

    /// Lo que se entiende de un mensaje, y lo que no: abrir otra app cuando no lo pidió es peor que conversar.
    func testWhatIsAWayAndWhatIsNot() {
        func told(_ text: String) -> String {
            switch AppDoor(text) {
            case .route(let place, let app, _)?: return "ir \(place)" + (app.map { " [\($0)]" } ?? "")
            case .next(let app)?: return "sigue" + (app.map { " [\($0)]" } ?? "")
            case nil: return "nada"
            default: return "otra"
            }
        }
        for (text, door) in [
            ("abre waze", "sigue [waze]"), ("Waze", "sigue [waze]"), ("llévame", "sigue"), ("Llévame a lo que sigue", "sigue"), ("pídeme un uber", "sigue [uber]"),
            ("llévame a la farmacia más cercana", "ir la farmacia más cercana"), ("llévame a la bomba de bencina", "ir la bomba de bencina"),
            ("llévame al Jumbo con Waze", "ir el Jumbo [waze]"), ("pon Waze para ir al aeropuerto", "ir el aeropuerto [waze]"), ("quiero ir a la biblioteca en Waze", "ir la biblioteca [waze]"),
            ("quiero ir a la playa", "nada"), ("Uber a la casa", "nada"), ("Llévame a dormir temprano", "nada"), ("¿qué es Waze?", "nada"), ("revisar Waze mañana", "nada"), ("¿cuánto me demoro en llegar?", "nada"),
            ("borra el camino a casa", "nada"), ("descargar Waze", "nada"),
        ] { XCTAssertEqual(told(text), door, text) }
    }
}
