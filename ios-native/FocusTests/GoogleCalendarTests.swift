import XCTest
@testable import Focus

/// Google Calendar, imitado con las respuestas que describe su documentación.
@MainActor
final class GoogleCalendarTests: XCTestCase {
    private var directory: URL!
    private var vault: [String: Data] = [:]
    private var requests: [URLRequest] = []
    private var scopes = "\(GoogleCalendarReader.eventsScope) \(GoogleCalendarReader.listScope)"
    private var calendars = ##"{"id":"ana@ejemplo.com","primary":true,"selected":true,"backgroundColor":"#9a9cff"},{"id":"ramos@import.calendar.google.com","selected":true,"backgroundColor":"#42d692"},{"id":"otro@group.calendar.google.com","selected":false},{"id":"es.cl#holiday@group.v.calendar.google.com","selected":true}"##
    /// Por calendario y según si pide lo que viene o lo que ya pasó.
    private var answers: [String: (Int, String)] = [:]
    private let day = Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400)

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Google-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        ConnectorAuth.testGoogleID = "123-abc.apps.googleusercontent.com"
        answers = ["ana@ejemplo.com": (200, page([
            event("a1", "Reunión del curso", 10, more: #","hangoutLink":"https://meet.google.com/abc-defg-hij","location":"Sala 4","description":"Trae el <b>informe</b>.<br>Más en <a href=\"https://ejemplo.com/x\">la guía</a> &amp; ya","attendees":[{"self":true,"responseStatus":"accepted"}]"#),
            event("a2", "La que rechacé", 11, more: #","attendees":[{"self":true,"responseStatus":"declined"}]"#),
            event("a3", "Oficina", 9, more: #","eventType":"workingLocation""#), event("a4", "Cancelada", 9, status: "cancelled"),
            #"{"id":"a5","status":"confirmed","summary":"Semana de receso","start":{"date":"2026-12-28"},"end":{"date":"2026-12-31"}}"#
        ])), "ramos@import.calendar.google.com": (200, page([event("b1", "Clase de Teorías", 12), event("b2", "Reunión del curso", 10)]))]
    }

    override func tearDown() async throws {
        ConnectorAuth.testGoogleID = nil
        NovaAIConsent.revoke()
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    private func page(_ events: [String], next: String? = nil) -> String {
        "{\"items\":[\(events.joined(separator: ","))]\(next.map { ",\"nextPageToken\":\"\($0)\"" } ?? "")}"
    }

    private func event(_ id: String, _ title: String, _ hour: Double, day offset: Int = 0, status: String = "confirmed", more: String = "") -> String {
        let format = ISO8601DateFormatter()
        format.timeZone = TimeZone(identifier: "America/Santiago")
        let start = Calendar.current.date(byAdding: .day, value: offset, to: day)!.addingTimeInterval(hour * 3_600)
        return "{\"id\":\"\(id)\",\"status\":\"\(status)\",\"summary\":\"\(title)\",\"start\":{\"dateTime\":\"\(format.string(from: start))\"},\"end\":{\"dateTime\":\"\(format.string(from: start.addingTimeInterval(3_600)))\"}\(more)}"
    }

    private func query(_ request: URLRequest) -> [String: String] {
        Dictionary(uniqueKeysWithValues: (URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    private func answer(_ request: URLRequest) throws -> (Int, String) {
        let url = request.url!, path = url.path
        if url.host == "oauth2.googleapis.com" {
            return (200, #"{"access_token":"g1","expires_in":3599,"refresh_token":"gr1","scope":"\#(scopes)","token_type":"Bearer"}"#)
        }
        XCTAssertEqual(request.httpMethod ?? "GET", "GET", "Solo lee")
        if path.hasSuffix("/calendarList") { return (200, "{\"items\":[\(calendars)]}") }
        let id = path.components(separatedBy: "/calendars/")[1].components(separatedBy: "/events")[0]
        let isPast = ISO8601DateFormatter().date(from: query(request)["timeMax"] ?? "")! <= Date()
        return answers[(isPast ? "past:" : "") + id] ?? (200, page([]))
    }

    private func connections() -> ConnectionsStore {
        let store = ConnectionsStore(
            vault: ConnectorVault(read: { self.vault[$0] }, write: { self.vault[$0] = $1; return true }, delete: { self.vault[$0] = nil }),
            transport: { request in
                try await MainActor.run {
                    self.requests.append(request)
                    let (status, body) = try self.answer(request)
                    return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
                }
            },
            openWindow: { url, scheme in
                XCTAssertEqual(scheme, "com.googleusercontent.apps.123-abc")
                let state = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
                return URL(string: "\(scheme):/oauth2redirect?code=c0digo&state=\(state)")!
            })
        store.reloadForCurrentAccount()
        return store
    }

    // MARK: - Conectar y leer

    func testItAsksOnlyToReadAndLetsYouChooseTheAccount() throws {
        let auth = try XCTUnwrap(ConnectorAuth.of(.google)), items = query(URLRequest(url: ConnectorAttempt(auth).url))
        XCTAssertEqual(items["redirect_uri"], "com.googleusercontent.apps.123-abc:/oauth2redirect")
        XCTAssertEqual(items["prompt"], "select_account")
        XCTAssertEqual(items["scope"]?.components(separatedBy: " ").allSatisfy { $0.hasSuffix(".readonly") }, true)
        XCTAssertTrue(Connector.available.contains(.google))
        XCTAssertFalse(Connector.available.contains(.gmail), "Gmail pide otro permiso de Google: va aparte")
        ConnectorAuth.testGoogleID = nil
        XCTAssertEqual(Connector.available.contains(.google), FocusConfig.googleClientID != nil, "Mientras no funcione no se ofrece")
    }

    func testConnectingBringsTheEventsOfEveryCalendarInView() async throws {
        let store = connections()
        try await store.connect(.google)
        XCTAssertEqual(store.records[.google]?.account, "ana@ejemplo.com")
        XCTAssertEqual(store.googleEvents.map(\.title), ["Reunión del curso", "Clase de Teorías"], "Sin lo rechazado, lo cancelado, lo de todo el día ni lo repetido")
        let meeting = try XCTUnwrap(store.googleEvents.first)
        XCTAssertEqual(meeting.startTime, day.addingTimeInterval(36_000))
        XCTAssertEqual(meeting.endTime, day.addingTimeInterval(39_600))
        XCTAssertEqual(meeting.effectiveSource, .google)
        XCTAssertEqual(meeting.section, .reunion)
        XCTAssertEqual(meeting.link?.service, "Meet")
        XCTAssertEqual(meeting.location, "Sala 4")
        XCTAssertEqual(meeting.notes, "Trae el informe.\nMás en la guía https://ejemplo.com/x & ya")
        XCTAssertEqual(meeting.externalCalendarColorHex, "9A9CFF")
        let read = requests.filter { $0.url!.path.contains("/calendars/") }
        XCTAssertEqual(read.count, 2, "Ni feriados ni calendarios ocultos")
        XCTAssertTrue(read.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer g1" && query($0)["singleEvents"] == "true" })
        XCTAssertTrue(read.contains { $0.url!.absoluteString.contains("/calendars/ana%40ejemplo.com/events") })
        let before = store.googleEvents
        await store.read(.google).value
        XCTAssertEqual(store.googleEvents, before, "Leer otra vez no cambia nada")
    }

    func testItSaysWhatToDoIfThePermissionWasUnticked() async {
        scopes = GoogleCalendarReader.listScope
        let store = connections()
        do { try await store.connect(.google); XCTFail("Sin permiso no se conecta") } catch {
            XCTAssertEqual(error as? ConnectorError, .incomplete)
            XCTAssertTrue((error as? ConnectorError)?.message(for: .google)?.contains("casillas") == true)
        }
        XCTAssertFalse(store.isConnected(.google))
        XCTAssertTrue(vault.isEmpty)
        XCTAssertTrue(requests.contains { $0.url!.path == "/revoke" }, "Se devuelve el permiso que no sirve")
    }

    func testWithoutTheListItReadsTheMainCalendar() async throws {
        scopes = GoogleCalendarReader.eventsScope
        answers["primary"] = answers["ana@ejemplo.com"]
        let store = connections()
        try await store.connect(.google)
        XCTAssertEqual(store.googleEvents.map(\.title), ["Reunión del curso"])
        XCTAssertFalse(requests.contains { $0.url!.path.hasSuffix("/calendarList") })
    }

    // MARK: - Que no parpadee

    func testACutKeepsWhatWasReadAndTheNextLaunchStartsWithIt() async throws {
        let store = connections()
        try await store.connect(.google)
        let before = store.googleEvents
        answers["ramos@import.calendar.google.com"] = (500, "{}")
        await store.read(.google).value
        XCTAssertEqual(store.googleEvents, before, "Si un calendario no contesta, vale lo último que se leyó")
        answers["ana@ejemplo.com"] = (503, "{}")
        await store.read(.google).value
        XCTAssertEqual(store.googleEvents, before)
        XCTAssertEqual(store.problems[.google], .unavailable)
        FocusLocalStore.flush()
        let relaunched = connections()
        XCTAssertEqual(relaunched.googleEvents.map(\.id), before.map(\.id))
        relaunched.disconnect(.google)
        XCTAssertTrue(relaunched.googleEvents.isEmpty)
        XCTAssertNil(FocusLocalStore.load([FocusEvent].self, forKey: .googleEvents), "Al desconectar no queda nada en el iPhone")
    }

    func testAnExpiredPermissionAsksToConnectAgainWithoutEmptyingTheDay() async throws {
        let store = connections()
        try await store.connect(.google)
        answers["ana@ejemplo.com"] = (401, "{}")
        await store.read(.google).value
        XCTAssertTrue(store.needsReconnect(.google))
        XCTAssertEqual(store.googleEvents.count, 2)
        let context = await store.context(for: "¿Qué tengo mañana?")
        XCTAssertEqual(context.expired, ["google"])
    }

    // MARK: - En la agenda y con el asistente

    private var noNetwork: FocusSyncTransport {
        let offline = SupabaseSyncError.network("test offline")
        return FocusSyncTransport(fetchEvents: { _, _ in throw offline }, fetchTasks: { _, _ in throw offline }, upsertEvent: { _, _ in throw offline },
                                  upsertTask: { _, _ in throw offline }, deleteEvent: { _, _ in throw offline }, deleteTask: { _, _ in throw offline })
    }

    private func agenda(_ connections: ConnectionsStore, transport: @escaping (NovaService.Request) async throws -> NovaService.Result) -> FocusDataStore {
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: transport)
        store.connections = connections
        store.events = []
        store.tasks = []
        store.settings.novaMemoryEnabled = false
        return store
    }

    func testItsEventsShowInTheAgendaAndTheAssistantUsesThem() async throws {
        answers["past:ana@ejemplo.com"] = (200, page([event("p1", "Dentista", 10, day: -40), event("p2", "Dentista", 10, day: -200)]))
        var sent: [NovaService.Request] = []
        let connections = connections()
        let store = agenda(connections) { request in
            sent.append(request)
            return NovaService.Result(reply: "Hace un tiempo", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
                                      shouldAskUser: false, mode: .chatOnly, proposedActions: [], requestId: request.requestID.uuidString)
        }
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil }
        try await connections.connect(.google)
        XCTAssertEqual(store.eventsFor(date: day).map(\.title), ["Reunión del curso", "Clase de Teorías"])
        XCTAssertFalse(store.asksAboutCalendarUse, "Esa pregunta es del calendario del iPhone")

        store.sendNovaMessage("¿cuándo fue la última vez que fui al dentista?")
        for _ in 0..<100 where store.isNovaTyping { try await Task.sleep(nanoseconds: 30_000_000) }
        let request = try XCTUnwrap(sent.first)
        XCTAssertEqual(request.events.map(\.title), ["Reunión del curso", "Clase de Teorías"])
        XCTAssertEqual(request.past?.groups.map(\.title), ["Dentista"])
        XCTAssertEqual(request.past?.groups.first?.total, 2)
        XCTAssertEqual(request.past?.apps, ["focus", "google"])
        XCTAssertEqual(request.connected?.sources, ["google"])
        XCTAssertEqual(request.connected?.unavailable, [])

        store.sendNovaMessage("gracias")
        for _ in 0..<100 where store.isNovaTyping { try await Task.sleep(nanoseconds: 30_000_000) }
        XCTAssertEqual(sent.count, 2)
        XCTAssertNil(sent.last?.past, "Los años anteriores van solo si pregunta por ellos")
    }

    func testRemovingOrChangingOneLeavesGoogleAlone() async throws {
        let connections = connections()
        let store = agenda(connections) { _ in throw NovaServiceError.timeout }
        try await connections.connect(.google)
        let meeting = try XCTUnwrap(store.eventsFor(date: day).first), asked = requests.count
        let receipt = try XCTUnwrap(store.deleteEventWithUndo(meeting.id))
        XCTAssertEqual(store.eventsFor(date: day).map(\.title), ["Clase de Teorías"])
        XCTAssertTrue(store.undoEventDeletion(receipt))
        XCTAssertEqual(store.eventsFor(date: day).map(\.title), ["Reunión del curso", "Clase de Teorías"])
        var moved = meeting
        moved.startTime += 7_200
        moved.endTime = meeting.endTime?.addingTimeInterval(7_200)
        XCTAssertTrue(store.updateEvent(moved))
        XCTAssertEqual(store.eventsFor(date: day).filter { $0.title == "Reunión del curso" }.map(\.effectiveSource), [.local], "La de Google deja de verse: queda una sola")
        XCTAssertEqual(requests.count, asked, "A Google no se le escribe nada")
        store.connections = ConnectionsStore.shared
    }

    /// Cada cuenta de Focus tiene las suyas.
    func testAnotherAccountDoesNotSeeThem() async throws {
        let connections = connections()
        let store = agenda(connections) { _ in throw NovaServiceError.timeout }
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        defer { store.applyAuthChange(accessToken: nil, userId: nil) }
        try await connections.connect(.google)
        XCTAssertEqual(store.systemEvents.count, 2)
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertTrue(store.systemEvents.isEmpty)
        XCTAssertTrue(store.eventsFor(date: day).isEmpty)
        XCTAssertFalse(connections.isConnected(.google))
    }
}
