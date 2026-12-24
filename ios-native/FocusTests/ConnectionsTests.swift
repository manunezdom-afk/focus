import XCTest
@testable import Focus

/// Las conexiones con otras apps, sin salir a internet: cada servicio está imitado con las
/// respuestas que describe su documentación.
@MainActor
final class ConnectionsTests: XCTestCase {
    private var directory: URL!
    private var vault: [String: Data] = [:]
    private var requests: [URLRequest] = []
    private var now = Date()

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    /// Marzo de 2026: el 10 es martes.
    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Connections-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        vault = [:]
        requests = []
        now = date(10, 9)
    }

    override func tearDown() async throws {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    private func store(answer: @escaping (URLRequest) async throws -> (Int, String) = { _ in (200, "{}") },
                       reminders: @escaping () async throws -> [ConnectedItem] = { [] }, allows: Bool = true,
                       window: ((URL, String) async throws -> URL)? = nil) -> ConnectionsStore {
        let store = ConnectionsStore(
            vault: ConnectorVault(read: { self.vault[$0] }, write: { self.vault[$0] = $1; return true }, delete: { self.vault[$0] = nil }),
            transport: { request in
                self.requests.append(request)
                let (status, body) = try await answer(request)
                return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
            },
            readReminders: reminders, askReminders: { allows },
            openWindow: window ?? { url, _ in
                let state = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
                return URL(string: "me.usefocus.app://conectar?code=c0digo&state=\(state)")!
            }, clock: { self.now })
        store.reloadForCurrentAccount()
        return store
    }

    private func body(_ request: URLRequest) -> [String: String] {
        let items = URLComponents(string: "?" + String(data: request.httpBody ?? Data(), encoding: .utf8)!)?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 })
    }

    private func reminder(_ title: String, _ due: Date? = nil, time: Bool = false, list: String? = nil, text: String? = nil) -> ConnectedItem {
        ConnectedItem(id: "reminders-\(title)", source: .reminders, title: title, from: list, text: text, date: due, hasTime: time)
    }

    private func todoist(_ request: URLRequest, token: String = "a1") -> (Int, String) {
        if request.url!.path.hasSuffix("access_token") {
            return (200, #"{"access_token":"\#(token)","token_type":"Bearer","expires_in":3600,"refresh_token":"r1","scope":"data:read"}"#)
        }
        if request.url!.path.hasSuffix("/user") { return (200, #"{"id":"1","email":"persona@ejemplo.com","full_name":"Una Persona"}"#) }
        return (200, #"{"results":[{"id":"7","content":"Entregar el informe","description":"Capítulo 3","checked":false,"due":{"date":"2026-03-11T18:00:00","string":"mañana","is_recurring":false}},{"id":"8","content":"Ya está","description":"","checked":true,"due":null}],"next_cursor":null}"#)
    }

    // MARK: - Conectar

    func testTheRequestToEnterCarriesNoSecretAndIsDifferentEachTime() throws {
        let first = ConnectorAttempt(.notion), second = ConnectorAttempt(.notion)
        let items = Dictionary(uniqueKeysWithValues: URLComponents(url: first.url, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value!) })
        XCTAssertEqual(first.url.host, "mcp.notion.com")
        XCTAssertEqual(items["client_id"], "https://www.usefocus.me/conexiones/focus-ios.json")
        XCTAssertEqual(items["redirect_uri"], "https://www.usefocus.me/conectar")
        XCTAssertEqual(items["code_challenge_method"], "S256")
        XCTAssertEqual(items["resource"], "https://mcp.notion.com/mcp")
        XCTAssertEqual(items["state"], first.state)
        XCTAssertFalse(first.url.absoluteString.contains(first.verifier), "La clave de un solo uso no sale del iPhone al entrar")
        XCTAssertNotEqual(first.state, second.state)
        XCTAssertNotEqual(first.verifier, second.verifier)
        XCTAssertGreaterThanOrEqual(first.verifier.count, 43)
        // Vector de la norma (RFC 7636, apéndice B): 32 bytes conocidos.
        let known = Data([116, 24, 223, 180, 151, 153, 224, 37, 79, 250, 96, 125, 216, 173, 187, 186, 22, 212, 37, 77, 105, 214, 191, 240, 91, 88, 5, 88, 83, 132, 141, 121])
        let attempt = ConnectorAttempt(.todoist, random: { known })
        XCTAssertEqual(attempt.verifier, "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        XCTAssertTrue(attempt.url.absoluteString.contains("code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"))
        XCTAssertTrue(attempt.url.absoluteString.contains("scope=data:read&") || attempt.url.absoluteString.hasSuffix("scope=data:read"), "Solo lectura")
    }

    func testOnlyTheAnswerToThisAttemptIsAccepted() {
        let attempt = ConnectorAttempt(.notion)
        func code(_ query: String) throws -> String { try attempt.code(from: URL(string: "me.usefocus.app://conectar?" + query)!) }
        XCTAssertEqual(try code("code=abc&state=\(attempt.state)&iss=https%3A%2F%2Fmcp.notion.com"), "abc")
        XCTAssertThrowsError(try code("code=abc&state=otro")) { XCTAssertEqual($0 as? ConnectorError, .unavailable) }
        XCTAssertThrowsError(try code("code=abc")) { XCTAssertEqual($0 as? ConnectorError, .unavailable) }
        XCTAssertThrowsError(try code("code=abc&state=\(attempt.state)&iss=https%3A%2F%2Fotro.com")) { XCTAssertEqual($0 as? ConnectorError, .unavailable) }
        XCTAssertThrowsError(try code("error=access_denied&state=\(attempt.state)")) { XCTAssertEqual($0 as? ConnectorError, .denied) }
    }

    func testConnectingTodoistReadsTheTasksAndRemembersTheAccount() async throws {
        let store = store(answer: { self.todoist($0) })
        try await store.connect(.todoist)
        XCTAssertTrue(store.isConnected(.todoist))
        XCTAssertEqual(store.records[.todoist]?.account, "persona@ejemplo.com")
        XCTAssertNil(store.connecting)
        let exchange = body(requests[0])
        XCTAssertEqual(exchange["grant_type"], "authorization_code")
        XCTAssertEqual(exchange["code"], "c0digo")
        XCTAssertNotNil(exchange["code_verifier"])
        XCTAssertNil(exchange["client_secret"])
        XCTAssertEqual(store.items[.todoist]?.map(\.title), ["Entregar el informe"], "Lo terminado no se lee")
        XCTAssertEqual(store.items[.todoist]?.first?.hasTime, true)
        XCTAssertTrue(requests.dropFirst().allSatisfy { $0.httpMethod == "GET" }, "Focus solo lee")

        // Al abrir otra vez sigue conectada; lo leído no quedó escrito en el iPhone.
        let again = self.store(answer: { self.todoist($0) })
        XCTAssertTrue(again.isConnected(.todoist))
        XCTAssertNil(again.items[.todoist])
        FocusLocalStore.flush()
        let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)!.allObjects as! [URL]
        for file in files where !file.hasDirectoryPath {
            let text = String(data: try Data(contentsOf: file), encoding: .utf8) ?? ""
            XCTAssertFalse(text.contains("Entregar el informe") || text.contains("r1") || text.contains("a1\""), file.lastPathComponent)
        }
    }

    func testClosingTheWindowOrSayingNoLeavesNothingConnected() async {
        for (window, expected) in [({ _, _ in throw ConnectorError.canceled }, ConnectorError.canceled),
                                   ({ url, _ in
                                       let state = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
                                       return URL(string: "me.usefocus.app://conectar?error=access_denied&state=\(state)")!
                                   }, .denied)] as [((URL, String) async throws -> URL, ConnectorError)] {
            let store = store(window: window)
            do { try await store.connect(.notion); XCTFail("No debía conectarse") } catch { XCTAssertEqual(error as? ConnectorError, expected) }
            XCTAssertFalse(store.isConnected(.notion))
            XCTAssertNil(store.connecting)
            XCTAssertTrue(vault.isEmpty)
            XCTAssertTrue(requests.isEmpty)
        }
        XCTAssertNil(ConnectorError.canceled.message(for: .notion), "Cerrar la ventana no es un error")
    }

    func testRemindersNeedThePermissionOfTheIPhone() async throws {
        let denied = store(allows: false)
        do { try await denied.connect(.reminders); XCTFail("Sin permiso no se conecta") } catch { XCTAssertEqual(error as? ConnectorError, .denied) }
        XCTAssertFalse(denied.isConnected(.reminders))

        var access = true
        let store = store(reminders: { if access { return [self.reminder("Pagar la luz", self.date(10))] }; throw ConnectorError.denied })
        try await store.connect(.reminders)
        XCTAssertEqual(store.items[.reminders]?.count, 1)
        // Lo quitó en Ajustes del iPhone: se dice, y no se sigue usando lo viejo.
        access = false
        await store.read(.reminders).value
        XCTAssertTrue(store.needsReconnect(.reminders))
        XCTAssertNil(store.items[.reminders])
        let context = await store.context(for: "¿Qué tengo hoy?", calendar: calendar)
        XCTAssertEqual(context.expired, ["reminders"], "Hay que darle permiso otra vez")
        XCTAssertTrue(context.unavailable.isEmpty)
        XCTAssertTrue(context.items.isEmpty)
        access = true
        try await store.connect(.reminders)
        XCTAssertFalse(store.needsReconnect(.reminders))
    }

    // MARK: - Las llaves

    func testAnExpiredKeyIsRenewedOnceEvenWithTwoReadersAtTheSameTime() async throws {
        var renewals = 0
        let store = store(answer: { request in
            if request.url!.path.hasSuffix("access_token"), self.body(request)["grant_type"] == "refresh_token" {
                renewals += 1
                XCTAssertEqual(self.body(request)["refresh_token"], "r1")
                try await Task.sleep(nanoseconds: 50_000_000)
                return (200, #"{"access_token":"a2","expires_in":3600,"refresh_token":"r2"}"#)
            }
            if request.url!.path.hasSuffix("tasks"), self.now > self.date(10, 10) {
                XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer a2")
            }
            return self.todoist(request)
        })
        try await store.connect(.todoist)
        now = date(10, 11)
        async let one: Void = store.read(.todoist).value
        async let two = store.context(for: "¿Qué vence en Todoist?", calendar: calendar)
        let (_, context) = await (one, two)
        XCTAssertEqual(renewals, 1, "Dos renovaciones a la vez dejarían a la persona sin conexión")
        XCTAssertEqual(context.items.map(\.title), ["Entregar el informe"])
        let kept = try JSONDecoder().decode(ConnectorTokens.self, from: try XCTUnwrap(vault.values.first))
        XCTAssertEqual(kept.refresh, "r2", "Queda la llave nueva: la anterior ya no vale")
    }

    func testAServiceThatRejectsTheKeyGetsANewOneAndThenAsksToReconnect() async throws {
        var revoked = false, rejected = true
        let store = store(answer: { request in
            if self.body(request)["grant_type"] == "refresh_token" {
                return revoked ? (400, #"{"error":"invalid_grant"}"#) : (200, #"{"access_token":"a2","expires_in":3600,"refresh_token":"r2"}"#)
            }
            if request.url!.path.hasSuffix("tasks"), rejected || revoked, request.value(forHTTPHeaderField: "Authorization") != "Bearer a2" || revoked { return (401, "{}") }
            return self.todoist(request)
        })
        try await store.connect(.todoist)
        XCTAssertEqual(store.items[.todoist]?.count, 1, "Rechazó la primera, sirvió la renovada")
        rejected = false
        revoked = true
        await store.read(.todoist).value
        XCTAssertTrue(store.needsReconnect(.todoist))
        let context = await store.context(for: "¿Qué vence en Todoist?", calendar: calendar)
        XCTAssertEqual(context.sources, ["todoist"])
        XCTAssertEqual(context.expired, ["todoist"], "No puede decir «no tienes nada» ni «prueba en un rato»")
    }

    func testLosingTheConnectionKeepsWhatWasRead() async throws {
        var offline = false
        let store = store(answer: { if offline { throw URLError(.notConnectedToInternet) }; return self.todoist($0) })
        try await store.connect(.todoist)
        offline = true
        await store.read(.todoist).value
        XCTAssertFalse(store.needsReconnect(.todoist))
        XCTAssertEqual(store.items[.todoist]?.count, 1)
        XCTAssertEqual(store.problems[.todoist], .offline, "La pantalla dice que no se pudo leer")
        // Sin internet y con la llave vencida tampoco se pierde la conexión.
        now = date(10, 15)
        await store.read(.todoist).value
        XCTAssertFalse(store.needsReconnect(.todoist))
        XCTAssertFalse(vault.isEmpty)
        offline = false
        await store.read(.todoist).value
        XCTAssertNil(store.problems[.todoist])
    }

    /// La cuenta tarda en llegar: desde que dice «Conectado» se puede conectar otra app o desconectar esta.
    func testASlowAccountNameBlocksNothing() async throws {
        var slow = true
        let store = store(answer: { request in
            if request.url!.path.hasSuffix("/user") { while slow { try await Task.sleep(nanoseconds: 10_000_000) } }
            return self.todoist(request)
        }, reminders: { [self.reminder("Pagar la luz", self.date(10))] })
        let first = Task { try await store.connect(.todoist) }
        while !store.isConnected(.todoist) { try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertNil(store.connecting)
        try await store.connect(.reminders)
        XCTAssertTrue(store.isConnected(.reminders))
        store.disconnect(.todoist)
        slow = false
        try await first.value
        XCTAssertFalse(store.isConnected(.todoist))
        XCTAssertTrue(store.reading.isEmpty, "No queda «Leyendo…» para siempre")
        try await store.connect(.todoist)
        XCTAssertEqual(store.items[.todoist]?.count, 1)
    }

    func testDisconnectingErasesTheKeyAndTellsTheService() async throws {
        let told = expectation(description: "Avisó al servicio")
        let store = store(answer: { request in
            if request.url!.path.hasSuffix("revoke") { told.fulfill(); return (200, "") }
            return self.todoist(request)
        })
        try await store.connect(.todoist)
        store.disconnect(.todoist)
        XCTAssertTrue(vault.isEmpty)
        XCTAssertFalse(store.isConnected(.todoist))
        XCTAssertNil(store.items[.todoist])
        await fulfillment(of: [told], timeout: 5)
        XCTAssertFalse(self.store().isConnected(.todoist), "Tampoco vuelve al abrir la app")
    }

    func testAnotherAccountNeverSeesTheConnectionsOfThisOne() async throws {
        let store = store(answer: { self.todoist($0) })
        try await store.connect(.todoist)
        FocusLocalStore.activateAccount(UUID())
        store.reloadForCurrentAccount()
        XCTAssertFalse(store.isConnected(.todoist))
        XCTAssertTrue(store.items.isEmpty)
        let context = await store.context(for: "¿Qué vence en Todoist?")
        XCTAssertTrue(context.sources.isEmpty)
        FocusLocalStore.activateAccount(nil)
        store.reloadForCurrentAccount()
        XCTAssertTrue(store.isConnected(.todoist))
    }

    // MARK: - Lo que se lee

    func testDatesFromTodoistKeepTheDayAndTheHour() {
        func read(_ text: String?) -> (date: Date, hasTime: Bool)? { ConnectorReaders.moment(text, calendar: calendar) }
        XCTAssertEqual(read("2026-03-11")?.date, date(11))
        XCTAssertEqual(read("2026-03-11")?.hasTime, false)
        XCTAssertEqual(read("2026-03-11T18:30:00")?.date, date(11, 18, 30))
        // En marzo, Santiago está tres horas detrás de la hora universal.
        XCTAssertEqual(read("2026-03-11T18:30:00.000000Z")?.date, date(11, 15, 30))
        XCTAssertNil(read(nil))
        XCTAssertNil(read("mañana"))
    }

    func testNotionAnswersComeWholeOrAsEvents() throws {
        let results = #"{\"results\":[{\"id\":\"p1\",\"title\":\"Viaje al sur\",\"url\":\"https://www.notion.so/p1\",\"type\":\"page\",\"highlight\":\"Reservar <b>cabaña</b>\",\"timestamp\":\"2026-03-02T10:00:00.000Z\"}],\"type\":\"workspace_search\"}"#
        let whole = #"{"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"\#(results)"}],"isError":false}}"#
        let events = "event: message\ndata: {\"jsonrpc\":\"2.0\",\"method\":\"notifications/progress\"}\n\nevent: message\ndata: \(whole)\n\n"
        for answer in [whole, events] {
            let found = ConnectorReaders.notionResults(try ConnectorReaders.toolText(in: Data(answer.utf8)))
            XCTAssertEqual(found.map(\.item.title), ["Viaje al sur"])
            XCTAssertEqual(found.first?.page, "p1")
        }
        XCTAssertThrowsError(try ConnectorReaders.toolText(in: Data(#"{"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"no"}],"isError":true}}"#.utf8)))
        XCTAssertThrowsError(try ConnectorReaders.toolText(in: Data(#"{"jsonrpc":"2.0","id":1,"error":{"code":-32601,"message":"x"}}"#.utf8)))
        XCTAssertTrue(ConnectorReaders.notionResults("no es un JSON").isEmpty)
        XCTAssertEqual(ConnectorReaders.notionBody(#"{"title":"Viaje","text":"<page url=\"x\"><content>\nLlevar  parka\n<b>y botas</b></content></page>"}"#), "Llevar parka y botas")
    }

    func testNotionIsAskedOnlyWhenTheMessageTalksAboutIt() async throws {
        var tools: [String] = []
        let store = store(answer: { request in
            if request.url!.path.hasSuffix("token") { return (200, #"{"access_token":"n1","expires_in":28800,"refresh_token":"nr1","workspace_name":"Mi espacio"}"#) }
            let tool = request.value(forHTTPHeaderField: "Mcp-Name") ?? ""
            tools.append(tool)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Mcp-Method"), "tools/call")
            XCTAssertTrue(request.value(forHTTPHeaderField: "Accept")!.contains("text/event-stream"))
            let text = tool == "notion-search" ? #"{\"results\":[{\"id\":\"p1\",\"title\":\"Viaje al sur\"},{\"id\":\"p2\",\"title\":\"Otra\"}]}"# : #"Llevar parka y botas"#
            return (200, #"{"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"\#(text)"}]}}"#)
        })
        try await store.connect(.notion)
        XCTAssertEqual(store.records[.notion]?.account, "Mi espacio")
        _ = await store.context(for: "Agenda dentista mañana a las 5", calendar: calendar)
        XCTAssertTrue(tools.isEmpty)
        let context = await store.context(for: "¿Qué anoté en Notion sobre el viaje?", calendar: calendar)
        XCTAssertEqual(tools, ["notion-search", "notion-fetch"], "Busca y lee la que más calza; no escribe")
        XCTAssertEqual(context.items.map(\.title), ["Viaje al sur", "Otra"])
        XCTAssertEqual(context.items.first?.text, "Llevar parka y botas")
        XCTAssertTrue(context.unavailable.isEmpty)
    }

    func testCodesToEnterAnAccountNeverReachTheAssistant() {
        for text in ["Tu código de verificación es 482913", "Your verification code", "Restablece tu contraseña", "482913 is your one-time password"] {
            XCTAssertTrue(ConnectorReaders.carriesCode(text), text)
        }
        XCTAssertFalse(ConnectorReaders.carriesCode("Tu reserva está confirmada para el viernes"))
    }

    func testGmailIsNotOfferedUntilItWorks() {
        let works = FocusConfig.gmailEnabled && FocusConfig.googleClientID != nil
        XCTAssertEqual(Connector.available.contains(.gmail), works)
        XCTAssertEqual(WhatsNewView.messages(name: "Ana").contains(.connector(.gmail)), works)
        let auth = ConnectorAuth.gmail(clientID: "123-abc.apps.googleusercontent.com")
        XCTAssertEqual(auth.redirect, "com.googleusercontent.apps.123-abc:/oauth2redirect")
        XCTAssertEqual(auth.callbackScheme, "com.googleusercontent.apps.123-abc")
    }

    // MARK: - Qué acompaña a cada mensaje

    func testOnlyWhatMattersGoesWithTheMessage() {
        let items = [reminder("Pagar la luz", date(10)), reminder("Comprar pilas"), reminder("Renovar el pasaporte", date(25)),
                     reminder("Regar", date(11)), reminder("Trámite viejo", date(1).addingTimeInterval(-90 * 86_400))]
        func picked(_ message: String, previous: String? = nil) -> [String] {
            ConnectedContext.pick(items, for: ConnectedQuestion(message, previous: previous), now: now, calendar: calendar).map(\.title)
        }
        XCTAssertEqual(picked("Hola"), ["Pagar la luz", "Regar"], "Lo que vence pronto está siempre presente")
        XCTAssertEqual(picked("¿Cuándo renuevo el pasaporte?").first, "Renovar el pasaporte")
        XCTAssertEqual(picked("¿Y eso?", previous: "Háblame del pasaporte").first, "Renovar el pasaporte")
        XCTAssertEqual(picked("¿Qué tengo pendiente?"), ["Pagar la luz", "Regar", "Renovar el pasaporte", "Comprar pilas"])
        XCTAssertEqual(picked("¿Qué hay en mis recordatorios?").count, 5, "Si nombra la app, va todo lo que cabe")
        XCTAssertEqual(picked("Lo del trámite viejo").first, "Trámite viejo")
    }

    func testAskingForAnotherMonthBringsWhatIsDueThen() {
        let may = calendar.date(from: DateComponents(year: 2026, month: 5, day: 20))!
        let items = [reminder("Pagar la luz", date(10)), reminder("Renovar el pasaporte", may)]
        func picked(_ message: String) -> [String] { ConnectedContext.pick(items, for: ConnectedQuestion(message), now: now, calendar: calendar).map(\.title) }
        XCTAssertEqual(picked("¿Qué tengo en mayo?").first, "Renovar el pasaporte")
        XCTAssertEqual(picked("¿Qué tengo pendiente?"), ["Pagar la luz", "Renovar el pasaporte"], "Lo próximo va primero")
        XCTAssertEqual(picked("Hola"), ["Pagar la luz"])
    }

    /// Lo que se escribe después de preguntar por Notion solo viaja a Notion si sigue hablando de eso.
    func testOnlyWhatRefersToTheLastQuestionInheritsTheApp() {
        for same in ["¿Y la segunda?", "Resúmelo", "¿Qué dice esa?"] {
            XCTAssertEqual(ConnectedQuestion(same, previous: "¿Qué anoté en Notion sobre el viaje?").mentions, [.notion], same)
        }
        for other in ["Gracias", "Ok, muchas gracias", "Sí", "Agenda psiquiatra mañana a las 10", "Ponme gimnasio a esa hora", "Agenda dentista a primera hora", "Comprar regalo", "¿Qué tengo mañana?", "¿Y mañana qué tengo?"] {
            XCTAssertTrue(ConnectedQuestion(other, previous: "¿Qué anoté en Notion sobre el viaje?").mentions.isEmpty, other)
        }
    }

    func testManyOverdueThingsDoNotHideToday() {
        let late = (1...20).map { reminder("Atrasado \($0)", calendar.date(byAdding: .day, value: -$0, to: date(10))!) }
        let items = late + [reminder("Pagar la luz", date(10)), reminder("Regar", date(11))]
        func picked(_ message: String) -> [String] { ConnectedContext.pick(items, for: ConnectedQuestion(message), now: now, calendar: calendar).map(\.title) }
        XCTAssertEqual(Array(picked("¿Qué tengo hoy?").prefix(3)), ["Pagar la luz", "Atrasado 1", "Regar"])
        XCTAssertEqual(picked("¿Qué vence esta semana?").count, ConnectedContext.maximumItems)
        XCTAssertEqual(Array(picked("Hola").prefix(3)), ["Pagar la luz", "Atrasado 1", "Regar"])
        XCTAssertEqual(picked("Hola").count, ConnectedContext.maximumUnasked)
    }

    func testWhatGoesIsShortAndCounted() async throws {
        let long = String(repeating: "palabra ", count: 400)
        let many = (0..<60).map { reminder("Recordatorio número \($0) " + long, date(10), text: long) }
        let store = store(reminders: { many })
        try await store.connect(.reminders)
        let context = await store.context(for: "¿Qué hay en mis recordatorios?", calendarShared: true, calendar: calendar)
        XCTAssertEqual(context.sources, ["calendar", "reminders"])
        XCTAssertEqual(context.counts, ["reminders": 60])
        XCTAssertLessThanOrEqual(context.items.count, ConnectedContext.maximumItems)
        XCTAssertGreaterThan(context.items.count, 5)
        XCTAssertEqual(context.items.map(\.id), (1...context.items.count).map { "C\($0)" })
        let size = context.items.reduce(0) { $0 + $1.title.count + ($1.from?.count ?? 0) + ($1.text?.count ?? 0) }
        XCTAssertLessThanOrEqual(size, 4_800)
        XCTAssertTrue(context.items.allSatisfy { $0.title.count <= 120 && ($0.text?.count ?? 0) <= 300 })
        XCTAssertEqual(context.items.first?.date, "2026-03-10")
        XCTAssertNil(context.items.first?.time)
    }

    func testWithNothingConnectedTheMessageDoesNotWait() async {
        let store = store(answer: { _ in XCTFail("No debía salir nada"); return (500, "") })
        let context = await store.context(for: "¿Qué correos tengo?")
        XCTAssertEqual(context.available, Connector.available.map(\.rawValue))
        XCTAssertTrue(context.sources.isEmpty && context.items.isEmpty && context.unavailable.isEmpty)
    }

    func testASlowServiceDoesNotHoldTheAnswer() async throws {
        var slow = false
        let store = store(answer: { if slow { try await Task.sleep(nanoseconds: 5_000_000_000) }; return self.todoist($0) })
        try await store.connect(.todoist)
        store.disconnect(.todoist)
        try await store.connect(.todoist)
        slow = true
        now = date(10, 9, 30)
        let start = Date()
        let context = await store.context(for: "¿Qué vence en Todoist?", patience: 0.3, calendar: calendar)
        XCTAssertLessThan(Date().timeIntervalSince(start), 2.5)
        XCTAssertEqual(context.items.count, 1, "Sirve lo último que se leyó")
        store.disconnect(.todoist)
    }

    func testTheMessageCarriesTheConnectionsToTheAssistant() async throws {
        let context = ConnectedContext(available: ["calendar"], sources: ["reminders"], counts: ["reminders": 1],
                                       items: [.init(id: "C1", source: "reminders", title: "Pagar la luz", from: "Casa", text: nil, date: "2026-03-10", time: nil)])
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(context)) as? [String: Any]
        XCTAssertEqual(Set(object?.keys.map { $0 } ?? []), ["available", "sources", "unavailable", "expired", "counts", "items"])
        let item = (object?["items"] as? [[String: Any]])?.first
        XCTAssertEqual(item?["title"] as? String, "Pagar la luz")
        XCTAssertNil(item?["time"])
    }

    // MARK: - Focus propone

    func testWhatIsDueTodayInAnotherAppIsProposedOnce() {
        let today = calendar.startOfDay(for: now)
        func proposals(tasks: [FocusTask] = [], items: [ConnectedItem]) -> [HilanteInitiative] {
            HilanteInitiativePlanner.candidates(tasks: tasks, events: [], now: now, calendar: calendar, connected: items).filter { $0.kind == .connected }
        }
        let found = proposals(items: [reminder("Pagar la luz", today), reminder("Mañana", date(11)), reminder("Sin fecha"),
                                      reminder("Ya pasó", date(10, 8), time: true), reminder("Llamar al banco", date(10, 16), time: true)])
        XCTAssertEqual(found.map(\.id), ["connected-reminders-Pagar la luz", "connected-reminders-Llamar al banco"])
        XCTAssertTrue(found[0].message.hasPrefix("En tus Recordatorios tienes «Pagar la luz» para hoy"))
        XCTAssertEqual(found[0].proposal, .addConnected(title: "Pagar la luz", day: today, time: nil))
        XCTAssertEqual(found[1].proposal, .addConnected(title: "Llamar al banco", day: today, time: date(10, 16)))
        // Si ya está en Focus, no se ofrece; y si lo agregó entretanto, la propuesta deja de valer.
        let task = FocusTask(title: "pagar la luz")
        XCTAssertTrue(proposals(tasks: [task], items: [reminder("Pagar la luz", today)]).isEmpty)
        XCTAssertTrue(HilanteInitiativePlanner.isStillValid(found[0], tasks: [], events: [], now: now, calendar: calendar))
        XCTAssertFalse(HilanteInitiativePlanner.isStillValid(found[0], tasks: [task], events: [], now: now, calendar: calendar))
    }

    func testAcceptingAddsTheTaskAndDecliningIsNotAskedAgain() async throws {
        now = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: now)!
        let today = Calendar.current.startOfDay(for: now)
        func open(_ name: String) async throws -> FocusDataStore {
            FocusLocalStore.useTestingDirectory(directory.appendingPathComponent(name))
            let focus = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
            focus.connections = store(reminders: { [self.reminder("Pagar la luz", today)] })
            try await focus.connections.connect(.reminders)
            focus.refreshHilanteInitiatives(now: now)
            return focus
        }
        let accepts = try await open("si")
        let offer = try XCTUnwrap(accepts.pendingHilanteInitiative)
        XCTAssertEqual(offer.kind, .connected)
        XCTAssertTrue(accepts.acceptHilanteInitiative(offer.id, now: now.addingTimeInterval(60)))
        XCTAssertEqual(accepts.tasks.map(\.title), ["Pagar la luz"])
        XCTAssertEqual(accepts.tasks.first?.dueDate, today)
        XCTAssertEqual(accepts.novaMessages.last?.content, "Listo. «Pagar la luz» quedó en tus tareas para hoy.")
        accepts.refreshHilanteInitiatives(now: now.addingTimeInterval(4 * 3_600))
        XCTAssertNotEqual(accepts.pendingHilanteInitiative?.kind, .connected)

        let declines = try await open("no")
        declines.dismissHilanteInitiative(try XCTUnwrap(declines.pendingHilanteInitiative).id, now: now)
        declines.refreshHilanteInitiatives(now: now.addingTimeInterval(4 * 3_600))
        XCTAssertNotEqual(declines.pendingHilanteInitiative?.kind, .connected, "Dijo que no: no se insiste")
        XCTAssertTrue(declines.tasks.isEmpty)
    }

    func testAProposalEndsWhenItIsDoneInTheOtherAppOrDisconnected() async throws {
        now = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: now)!
        let today = Calendar.current.startOfDay(for: now)
        var pending = [reminder("Pagar la luz", today)]
        func open(_ name: String) async throws -> FocusDataStore {
            FocusLocalStore.useTestingDirectory(directory.appendingPathComponent(name))
            let focus = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
            focus.connections = store(reminders: { pending })
            try await focus.connections.connect(.reminders)
            return focus
        }
        let done = try await open("hecho")
        done.refreshHilanteInitiatives(now: now)
        let offer = try XCTUnwrap(done.pendingHilanteInitiative)
        XCTAssertEqual(offer.kind, .connected)
        pending = []
        await done.connections.read(.reminders).value
        done.refreshHilanteInitiatives(now: now.addingTimeInterval(60))
        XCTAssertNotEqual(done.pendingHilanteInitiative?.kind, .connected, "Ya la hizo en Recordatorios")
        XCTAssertFalse(done.acceptHilanteInitiative(offer.id, now: now.addingTimeInterval(120)))
        XCTAssertTrue(done.tasks.isEmpty)

        pending = [reminder("Pagar la luz", today)]
        let cut = try await open("desconectado")
        cut.refreshHilanteInitiatives(now: now)
        XCTAssertEqual(cut.pendingHilanteInitiative?.kind, .connected)
        cut.connections.disconnect(.reminders)
        cut.refreshHilanteInitiatives(now: now.addingTimeInterval(60))
        XCTAssertNotEqual(cut.pendingHilanteInitiative?.kind, .connected)

        // La cambió de hora allá: la propuesta con la hora vieja no se puede aceptar.
        let four = now.addingTimeInterval(6 * 3_600)
        pending = [reminder("Llamar al banco", four, time: true)]
        let moved = try await open("movido")
        moved.refreshHilanteInitiatives(now: now)
        let call = try XCTUnwrap(moved.pendingHilanteInitiative)
        XCTAssertEqual(call.proposal, .addConnected(title: "Llamar al banco", day: today, time: four))
        pending = [reminder("Llamar al banco", four.addingTimeInterval(7_200), time: true)]
        await moved.connections.read(.reminders).value
        XCTAssertFalse(moved.acceptHilanteInitiative(call.id, now: now.addingTimeInterval(60)))
        XCTAssertTrue(moved.tasks.isEmpty)

        // Con una lectura de hace rato no se propone: allá pudo cambiar.
        let old = try await open("viejo")
        old.refreshHilanteInitiatives(now: now.addingTimeInterval(3_600))
        XCTAssertNotEqual(old.pendingHilanteInitiative?.kind, .connected)
    }

    /// Al abrir la app nadie escribe hasta saber qué vence en las otras; si no se puede leer, no se espera.
    func testOpeningTheAppWaitsForTheOtherApps() async throws {
        now = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: now)!
        let today = Calendar.current.startOfDay(for: now)
        var fails = false
        let focus = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        focus.connections = store(reminders: { if fails { throw URLError(.notConnectedToInternet) }; return [self.reminder("Pagar la luz", today)] })
        try await focus.connections.connect(.reminders)
        now = now.addingTimeInterval(3_600)
        focus.refreshHilanteInitiatives(now: now)
        XCTAssertNil(focus.pendingHilanteInitiative, "Lo leído tiene una hora: primero se lee de nuevo")
        await focus.connections.read(.reminders).value
        focus.refreshHilanteInitiatives(now: now)
        XCTAssertEqual(focus.pendingHilanteInitiative?.kind, .connected)

        fails = true
        now = now.addingTimeInterval(3_600)
        XCTAssertTrue(focus.connections.isCatchingUp())
        await focus.connections.read(.reminders).value
        XCTAssertFalse(focus.connections.isCatchingUp())
    }

    // MARK: - Las novedades

    func testNewsDoNotCoverWhatThePersonCameFor() {
        let nav = NavigationCoordinator()
        nav.showNews = true
        nav.showSettings = true
        nav.open(.capture)
        XCTAssertFalse(nav.showNews || nav.showSettings)
        XCTAssertTrue(nav.cameForSomething)
        // Ya está escribiendo: las novedades quedan para la próxima vez que abra Focus.
        let writing = NavigationCoordinator()
        XCTAssertFalse(writing.cameForSomething)
        writing.startedSomething()
        XCTAssertTrue(writing.cameForSomething)
    }

    func testNewsAreShownOnceAndOnlyToWhoAlreadyUsedFocus() {
        let name = "news-" + UUID().uuidString, defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        // Quien recién instala ve la bienvenida, no las novedades.
        WhatsNew.prepare(defaults: defaults)
        XCTAssertEqual(defaults.integer(forKey: "focus.v1.newsSeen"), WhatsNew.current)
        // Quien viene de una versión anterior ya pasó por la bienvenida.
        defaults.removeObject(forKey: "focus.v1.newsSeen")
        defaults.set(true, forKey: "focus.v1.hasSeenOnboarding")
        WhatsNew.prepare(defaults: defaults)
        XCTAssertTrue(WhatsNew.isPending(seen: defaults.integer(forKey: "focus.v1.newsSeen"), isNewPerson: false))
        XCTAssertFalse(WhatsNew.isPending(seen: WhatsNew.current, isNewPerson: false))
        let messages = WhatsNewView.messages(name: nil, connectors: [.calendar, .todoist])
        XCTAssertLessThanOrEqual(messages.count, 10, "Más que eso no se lee")
        XCTAssertEqual(messages.first, .text("Hola. Tengo cosas nuevas para ti."))
        XCTAssertEqual(WhatsNewView.announcement(.todoist), "Ahora puedes conectar Todoist")
    }
}
