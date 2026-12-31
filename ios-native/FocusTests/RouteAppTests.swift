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
        XCTAssertEqual(items(RouteApp.waze.url(to: words, mode: .driving)), ["q": words.name])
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
        XCTAssertEqual(items(RouteApp.waze.url(to: point, mode: .driving)), ["ll": place, "navigate": "yes"])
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
        for place in [nil, "", "Sala 4", "la oficina", "en línea"] { XCTAssertNil(store.destination(of: event(place)), place ?? "nil") }
        // La videollamada tiene su propio botón, y a lo que se canceló no se va.
        XCTAssertNil(store.destination(of: event("Clínica del Parque", url: "https://meet.google.com/abc-defg-hij")))
        XCTAssertNil(store.destination(of: event("Clínica del Parque", status: .cancelled)))
        // «La oficina» sí, cuando guardó dónde queda.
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
        XCTAssertTrue(opened)
        XCTAssertEqual(OutsideApps.shared.opened, "https://waze.com/ul?q=Cl%C3%ADnica%20del%20Parque")
        // Uber necesita el punto: se busca, y si no aparece no se abre vacía.
        let found = await store.openRoute(to: place, with: .uber, mode: nil), lost = await store.openRoute(to: Destination("Galpón Perdido"), with: .uber, mode: nil)
        XCTAssertTrue(found)
        XCTAssertTrue(OutsideApps.shared.opened?.contains("dropoff%5Blatitude%5D=-33.045800") == true)
        XCTAssertFalse(lost)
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
