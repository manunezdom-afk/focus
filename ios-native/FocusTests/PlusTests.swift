import StoreKit
import StoreKitTest
import XCTest
@testable import Focus

/// Focus Plus: lo que dice el servidor, lo que cobra el App Store y lo que pasa entre los dos.
final class PlusPlanTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        return calendar
    }()

    private func plan(_ plus: String) throws -> PlusPlan { try JSONDecoder().decode(PlusAnswer.self, from: Data("{\"plan\":\"x\",\"usage\":{},\"plus\":\(plus)}".utf8)).plan }

    /// El mismo formato que escribe `api/me/plan.js`.
    func testWhatTheServerSays() throws {
        let free = try plan(#"{"onSale":false,"isActive":false,"source":null,"until":null,"free":{"messages":10,"errands":3},"paid":{"messages":50,"errands":30}}"#)
        XCTAssertEqual(free, PlusPlan(onSale: false, isActive: false, free: .init(messages: 10, errands: 3), paid: .init(messages: 50, errands: 30)))
        let bought = try plan(#"{"onSale":false,"isActive":true,"source":"app_store","until":"2027-02-01T15:30:00.000Z","free":{"messages":10,"errands":3},"paid":{"messages":50,"errands":30}}"#)
        XCTAssertEqual(bought.source, .store)
        XCTAssertEqual(bought.until, ISO8601DateFormatter().date(from: "2027-02-01T15:30:00Z"))
        XCTAssertEqual(try plan(#"{"onSale":false,"isActive":true,"source":"app_store","until":"2027-02-01T15:30:00Z","free":{"messages":10,"errands":3},"paid":{"messages":50,"errands":30}}"#).until, bought.until)
        XCTAssertNil(try plan(#"{"onSale":false,"isActive":true,"source":"algo_nuevo","until":"ayer","free":{"messages":10,"errands":3},"paid":{"messages":50,"errands":30}}"#).source,
                     "Lo que esta versión no conoce no puede botar lo demás")
        for (word, purchase) in [("saved", PlusAnswer.Purchase.saved), ("older", .older), ("kept", .kept), ("other_account", .elsewhere), ("over", .over), ("no_account", .noAccount)] {
            let answer = try JSONDecoder().decode(PlusAnswer.self, from: Data(#"{"plus":{"onSale":true,"isActive":false,"free":{"messages":10,"errands":3},"paid":{"messages":50,"errands":30}},"purchase":"\#(word)"}"#.utf8))
            XCTAssertEqual(answer.purchase, purchase)
        }
    }

    func testHowItIsTold() {
        let until = calendar.date(from: DateComponents(year: 2027, month: 2, day: 1, hour: 12))!
        func standing(_ source: PlusPlan.Source, until: Date? = nil, _ renewal: PlusRenewal? = nil) -> String {
            PlusPlan(onSale: false, isActive: true, source: source, until: until, free: .init(messages: 10, errands: 3), paid: .init(messages: 50, errands: 30)).standing(renewal, calendar: calendar)
        }
        XCTAssertEqual(standing(.founder), "Lo tienes sin pagar, por usar Focus desde el principio.")
        XCTAssertEqual(standing(.gift), "Lo tienes sin pagar.")
        XCTAssertEqual(standing(.store), "Tu suscripción está activa.")
        XCTAssertEqual(standing(.store, until: until), "Está pagado hasta el 1 de febrero.")
        XCTAssertEqual(standing(.store, until: until, PlusRenewal(renews: true, price: "$4.990")), "Se renueva el 1 de febrero por $4.990.")
        XCTAssertEqual(standing(.store, until: until, PlusRenewal(renews: true, price: "$4.990", isTrial: true)), "Estás en tus días gratis. El 1 de febrero empieza a pagarse por $4.990.")
        XCTAssertEqual(standing(.store, until: until, PlusRenewal(renews: false, isTrial: true)), "Lo tienes hasta el 1 de febrero. Después no se renueva ni se cobra.")
    }

    /// Antes de comprar se lee cuánto se cobra, cada cuánto y cómo se deja.
    func testTheWordsBeforeBuying() {
        let year = PlusOffer(period: .year, price: "$34.990", perMonth: "$2.916", saving: 41, freeDays: 7), month = PlusOffer(period: .month, price: "$4.990")
        XCTAssertEqual(year.detail, "$2.916 al mes · 41\u{00A0}% menos")
        XCTAssertEqual(year.action, "Probar 7 días gratis")
        XCTAssertEqual(year.terms, "Los primeros 7 días son gratis y después son $34.990 al año. Lo cobra Apple y se renueva solo. Para dejarlo, cancela en tu cuenta de Apple al menos un día antes.")
        XCTAssertNil(month.detail)
        XCTAssertEqual(month.action, "Suscribirme por $4.990")
        XCTAssertTrue(month.terms.hasPrefix("Son $4.990 al mes."))
        XCTAssertEqual(PlusOffer.saving(year: 34_990, month: 4_990), 41, "Hacia abajo: es 41,6")
        XCTAssertEqual(PlusOffer.saving(year: Decimal(string: "39.99")!, month: Decimal(string: "4.99")!), 33)
        XCTAssertEqual(PlusOffer.saving(year: 50, month: Decimal(string: "8.3333333333")!), 49, "Nunca de más")
        XCTAssertNil(PlusOffer.saving(year: 59_880, month: 4_990), "Lo mismo no es menos")
        XCTAssertNil(PlusOffer.saving(year: 58_000, month: 4_990), "Un 3 % no se anuncia")
    }

    func testAskingForIt() {
        for text in ["focus plus", "Quiero Focus Plus", "¿Cómo cancelo Focus Plus?", "cancelar mi suscripción a Focus", "ver Focus Plus", "¿cómo me suscribo a focus plus?"] {
            XCTAssertEqual(AppDoor(text), .page(.plus), text)
        }
        for text in ["cancelar mi suscripción", "cancela la suscripción de Netflix", "Cancelar Focus", "el plan de Focus Group", "pagar la luz"] { XCTAssertNotEqual(AppDoor(text), .page(.plus), text) }
    }
}

/// La compra, desde el toque hasta la cuenta, con un App Store y un servidor de mentira.
@MainActor
final class PlusStoreTests: XCTestCase {
    private final class Stage: @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [(method: String, token: String, body: [String: Any])] = [], finishes: [String] = []
        var answers: [(Int, String)] = []
        var offers: Result<[PlusOffer], Error> = .success([PlusOffer(period: .year, price: "$34.990"), PlusOffer(period: .month, price: "$4.990")])
        var outcome: Result<PlusShop.Outcome, Error> = .success(.cancelled)
        var owned: [String] = []

        var requests: [(method: String, token: String, body: [String: Any])] { lock.withLock { asked } }
        var finished: [String] { lock.withLock { finishes } }

        func receipt(_ signed: String) -> PlusShop.Receipt { .init(signed: signed) { [self] in lock.withLock { finishes.append(signed) } } }

        @Sendable func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
            XCTAssertEqual(request.url?.absoluteString, FocusConfig.apiOrigin.absoluteString + "/api/me/plan")
            let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            let answer: (Int, String)? = lock.withLock {
                asked.append((request.httpMethod ?? "GET", request.value(forHTTPHeaderField: "Authorization") ?? "", body))
                return answers.isEmpty ? nil : answers.count == 1 ? answers[0] : answers.removeFirst()
            }
            guard let answer, answer.0 > 0 else { throw URLError(.notConnectedToInternet) }
            return (Data(answer.1.utf8), HTTPURLResponse(url: request.url!, statusCode: answer.0, httpVersion: nil, headerFields: nil)!)
        }

        var shop: PlusShop {
            PlusShop(offers: { [self] in try offers.get() }, buy: { [self] _, _ in try outcome.get() }, owned: { [self] in owned.map(receipt) }, restore: {},
                     news: { AsyncStream { $0.finish() } }, renewal: { PlusRenewal(renews: true, price: "$4.990") })
        }
    }

    private let account = PlusStore.Account(accessToken: "uno", userId: UUID())
    private var defaults: UserDefaults!
    private static let amounts = #""free":{"messages":10,"errands":3},"paid":{"messages":50,"errands":30}}"#
    private static let offered = #"{"plus":{"onSale":true,"isActive":false,"source":null,"until":null,"# + amounts + "}"
    private static let hidden = #"{"plus":{"onSale":false,"isActive":false,"source":null,"until":null,"# + amounts + "}"
    private static func bought(_ purchase: String) -> String { #"{"plus":{"onSale":false,"isActive":true,"source":"app_store","until":"2099-02-01T15:30:00.000Z","# + amounts + #","purchase":"\#(purchase)"}"# }
    private static func still(_ purchase: String) -> String { #"{"plus":{"onSale":true,"isActive":false,"source":null,"until":null,"# + amounts + #","purchase":"\#(purchase)"}"# }

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "plus-tests")
        defaults.removePersistentDomain(forName: "plus-tests")
    }

    private func store(_ stage: Stage) -> PlusStore { PlusStore(shop: stage.shop, defaults: defaults, pauses: [0, 0], send: stage.send) }

    /// Entra con su cuenta y espera a que termine de mirar.
    private func open(_ stage: Stage, renew: ((String) async -> String?)? = nil) async -> PlusStore {
        let plus = store(stage)
        plus.use(account, renew: renew)
        await settle(plus)
        return plus
    }

    private func settle(_ plus: PlusStore) async {
        for _ in 0..<400 where plus.isLooking { try? await Task.sleep(for: .milliseconds(5)) }
        XCTAssertFalse(plus.isLooking)
    }

    func testNobodySeesItUntilItIsOnSale() async {
        let stage = Stage()
        stage.answers = [(200, Self.hidden)]
        let plus = await open(stage)
        XCTAssertEqual(plus.plan?.onSale, false)
        XCTAssertFalse(plus.isShown); XCTAssertFalse(plus.isOffered)
        XCTAssertEqual(stage.requests.map(\.method), ["GET"])
        XCTAssertEqual(stage.requests.first?.token, "Bearer uno")
        // En venta, pero el App Store todavía no tiene los productos: tampoco.
        stage.answers = [(200, Self.offered)]; stage.offers = .success([])
        await plus.look()
        XCTAssertFalse(plus.isShown)
        stage.offers = .success([PlusOffer(period: .month, price: "$4.990")])
        await plus.look()
        XCTAssertTrue(plus.isShown); XCTAssertTrue(plus.isOffered)
    }

    func testBuyingReachesTheAccount() async {
        let stage = Stage()
        stage.answers = [(200, Self.offered), (200, Self.bought("saved"))]
        stage.outcome = .success(.bought(stage.receipt("firmada")))
        let plus = await open(stage)
        var improved = 0
        plus.onImproved = { improved += 1 }
        await plus.buy(plus.offers[0])
        XCTAssertEqual(stage.requests.map(\.method), ["GET", "POST"])
        XCTAssertEqual(stage.requests.last?.body["transaction"] as? String, "firmada")
        XCTAssertEqual(stage.requests.last?.body["move"] as? Bool, true, "La compró desde esta cuenta: es de esta")
        XCTAssertEqual(stage.finished, ["firmada"])
        XCTAssertEqual(plus.plan?.source, .store); XCTAssertEqual(improved, 1)
        XCTAssertNil(plus.news); XCTAssertNil(plus.work)
        XCTAssertEqual(plus.renewal?.price, "$4.990")
        XCTAssertTrue(plus.isShown); XCTAssertFalse(plus.isOffered)
        // La próxima vez se ve desde el primer momento, sin esperar al servidor.
        stage.answers = []
        let later = store(stage)
        later.use(account)
        XCTAssertEqual(later.plan?.isActive, true)
        await settle(later)
        XCTAssertEqual(later.plan?.isActive, true, "Sin internet sigue como estaba")
    }

    /// Pagó y se cortó la conexión: no se da por terminada, y la cuenta la recibe después sin que la persona haga nada.
    func testAPurchaseIsNeverLost() async {
        let stage = Stage()
        stage.answers = [(200, Self.offered), (0, "")]
        stage.outcome = .success(.bought(stage.receipt("firmada")))
        let plus = await open(stage)
        await plus.buy(plus.offers[1])
        XCTAssertEqual(plus.news, .activating)
        XCTAssertEqual(stage.finished, [], "El iPhone la vuelve a entregar")
        XCTAssertEqual(stage.requests.count, 3, "Lo intentó dos veces")
        stage.owned = ["firmada"]
        stage.answers = [(200, Self.offered), (200, Self.bought("saved"))]
        plus.news = nil
        await plus.look()
        XCTAssertEqual(stage.requests.last?.body["move"] as? Bool, false, "Sin pedirlo no se la quita a otra cuenta")
        XCTAssertEqual(stage.finished, ["firmada"]); XCTAssertEqual(plus.plan?.isActive, true)
        XCTAssertNil(plus.news, "Llegó sola: no hay nada que contar")
    }

    func testOneThatBelongsToAnotherAccount() async {
        let stage = Stage()
        stage.owned = ["de otra"]
        stage.answers = [(200, Self.offered), (200, Self.still("other_account"))]
        let plus = await open(stage)
        XCTAssertNil(plus.news, "Mirando solo, no se interrumpe a nadie")
        XCTAssertEqual(stage.finished, [])
        await plus.restore()
        XCTAssertEqual(plus.news, .elsewhere)
        stage.answers = [(200, Self.bought("saved"))]
        await plus.bringHere()
        XCTAssertEqual(stage.requests.last?.body["move"] as? Bool, true)
        XCTAssertEqual(plus.plan?.isActive, true); XCTAssertEqual(stage.finished, ["de otra"])
    }

    func testWhatCanGoWrong() async {
        let stage = Stage()
        stage.answers = [(200, Self.offered)]
        let plus = await open(stage), offer = plus.offers[0]
        for (outcome, news) in [(.success(.cancelled), nil), (.success(.waiting), .waiting), (.failure(PlusShop.Problem.offline), .offline), (.failure(PlusShop.Problem.notAllowed), .notAllowed),
                                (.failure(URLError(.unknown)), .failed)] as [(Result<PlusShop.Outcome, Error>, PlusStore.News?)] {
            (stage.outcome, plus.news) = (outcome, nil)
            await plus.buy(offer)
            XCTAssertEqual(plus.news, news); XCTAssertNil(plus.work)
        }
        XCTAssertEqual(stage.requests.count, 1, "Sin compra no hay nada que mandar")
        plus.news = nil
        await plus.restore()
        XCTAssertEqual(plus.news, .nothing)
        for news in [PlusStore.News.waiting, .activating, .elsewhere, .nothing, .offline, .notAllowed, .failed] { XCTAssertFalse(news.title.isEmpty); XCTAssertTrue(news.detail.hasSuffix(".")) }
    }

    /// El permiso dura una hora.
    func testAnExpiredPermissionIsRenewed() async {
        let stage = Stage()
        stage.answers = [(401, "{}"), (200, Self.offered)]
        let plus = await open(stage) { rejected in rejected == "uno" ? "dos" : nil }
        XCTAssertEqual(stage.requests.map(\.token), ["Bearer uno", "Bearer dos"])
        XCTAssertEqual(plus.plan?.onSale, true)
    }

    func testEachAccountHasItsOwn() async {
        let stage = Stage()
        stage.answers = [(200, Self.bought("saved"))]
        let plus = await open(stage)
        XCTAssertTrue(plus.isShown)
        plus.use(nil)
        XCTAssertNil(plus.plan); XCTAssertFalse(plus.isShown)
        stage.answers = [(200, Self.hidden)]
        plus.use(.init(accessToken: "tres", userId: UUID()))
        XCTAssertNil(plus.plan, "Lo de la otra cuenta no se ve ni un momento")
        await settle(plus)
        XCTAssertFalse(plus.isShown)
    }
}

/// Lo que pasa cuando se acaban los mensajes del día o los encargos.
@MainActor
final class PlusLimitTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("plus-\(UUID().uuidString)")
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: directory) }

    private func store() -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in }, deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
                       restoreAccount: false, schedulesNotifications: false)
    }

    func testItSaysWhenTheyComeBack() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        let noon = calendar.date(from: DateComponents(year: 2027, month: 2, day: 3, hour: 12))!
        func said(_ hours: Double, period: String = "daily", type: String = "nova_message") -> String {
            NovaQuotaDetails(actionType: type, period: period, used: 10, limit: 10, resetAt: noon.addingTimeInterval(hours * 3600).ISO8601Format()).displayMessage(now: noon, calendar: calendar)
        }
        func clock(_ hours: Double) -> String { NotificationCopy.atClock(noon.addingTimeInterval(hours * 3600), timeZone: calendar.timeZone) }
        func whole(_ text: String) -> String { NotificationCopy.closed(text) + " Tu agenda, tus tareas y tus avisos siguen igual." }
        XCTAssertEqual(said(9), whole("Se acabaron tus mensajes de hoy. Usaste los 10 y vuelves a tener hoy \(clock(9))"))
        XCTAssertEqual(said(12), whole("Se acabaron tus mensajes de hoy. Usaste los 10 y vuelves a tener mañana \(clock(12))"))
        XCTAssertEqual(said(-1), whole("Se acabaron tus mensajes de hoy. Usaste los 10 y vuelves a tener mañana"))
        XCTAssertEqual(NovaQuotaDetails(actionType: "nova_message", period: "daily", used: nil, limit: nil, resetAt: nil).displayMessage(now: noon, calendar: calendar), whole("Se acabaron tus mensajes de hoy. Vuelves a tener mañana"))
        XCTAssertEqual(NovaQuotaDetails.afterOutOfMessages(said(9))?.hasPrefix("Usaste los 10"), true)
        XCTAssertNil(NovaQuotaDetails.afterOutOfMessages(said(9, period: "monthly")), "El del mes es otro")
        XCTAssertNil(NovaQuotaDetails.afterOutOfMessages("No pude terminar la solicitud."))
    }

    func testWhatYouWroteIsKeptAsATask() {
        let store = store()
        store.novaMessages = [NovaMessage(role: .user, content: "Dentista el jueves a las 11")]
        store.previewOutOfMessages("Dentista el jueves a las 11")
        XCTAssertNotNil(store.novaErrorMessage.flatMap(NovaQuotaDetails.afterOutOfMessages))
        XCTAssertTrue(store.saveFailedMessageAsTask())
        XCTAssertEqual(store.tasks.map(\.title), ["Dentista el jueves a las 11"])
        XCTAssertNil(store.novaErrorMessage); XCTAssertNil(store.novaLastFailedInput)
        XCTAssertEqual(store.novaMessages.last?.content, "Se acabaron tus mensajes de hoy. Esto lo dejé en Tareas, tal como lo escribiste.")
        XCTAssertEqual(store.novaMessages.count, 2)
        XCTAssertEqual(store.novaRetriedText, "Dentista el jueves a las 11", "También se va de su campo")
        XCTAssertFalse(store.saveFailedMessageAsTask())
    }

    /// Recién lo compró: lo que había escrito vuelve a salir. Aquí no hay cuenta, así que llega hasta pedirla.
    func testWhatYouWroteGoesOutAgain() {
        let store = store()
        store.novaMessages = [NovaMessage(role: .user, content: "Dentista el jueves a las 11")]
        store.previewOutOfMessages("Dentista el jueves a las 11")
        store.planImproved()
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(store.novaAccountGateText, "Dentista el jueves a las 11")
        XCTAssertLessThanOrEqual(store.novaMessages.filter { $0.role == .user }.count, 1, "No se repite en la conversación")
        // Otra falla no se reintenta por tener Plus.
        let other = self.store()
        other.previewOutOfMessages("Dentista el jueves a las 11", period: "monthly")
        let error = other.novaErrorMessage
        other.planImproved()
        XCTAssertNotNil(error); XCTAssertEqual(other.novaErrorMessage, error)
    }

    /// Recién lo compró: el encargo que esperaba para mañana sigue ahora.
    func testWhatWasWaitingGoesOn() throws {
        let now = NovaResponder.referenceNow
        var errand = Errand(request: "Un regalo", title: "Un regalo", createdAt: now, attempt: .init(id: UUID(), kind: .find, since: now))
        let first = try XCTUnwrap(errand.attempt?.id)
        var errands = [errand]
        Errands.fail(.limit("Este mes ya hice 3 encargos tuyos."), for: errand.id, attempt: first, in: &errands, now: now)
        XCTAssertEqual(errands[0].phase, .waiting)
        XCTAssertNil(Errands.next(errands))
        Errands.wake(&errands)
        Errands.refresh(&errands, now: now)
        errand = errands[0]
        XCTAssertEqual(errand.phase, .searching); XCTAssertNil(errand.problem)
        XCTAssertNotEqual(errand.attempt?.id, first, "El servidor ya contestó a ese: el próximo es otro")
        XCTAssertEqual(Errands.next(errands)?.id, errand.id)
    }
}

/// La conexión de verdad con StoreKit, contra el App Store de pruebas que trae Xcode: precios, compra, renovación y cancelación.
@MainActor
final class PlusShopTests: XCTestCase {
    private var session: SKTestSession?

    override func setUp() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("FocusPlus.storekit")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "El App Store de pruebas se lee del código, que en un iPhone no está")
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        // Desde iOS 26.3, fuera de Xcode el simulador no recibe el archivo y no hay productos: falla de Apple (FB22237318,
        // https://developer.apple.com/forums/thread/826971). En iOS 17 y 18 esto sí corre, en GitHub.
        let products = try await Product.products(for: PlusOffer.Period.allCases.map(\.productID))
        if #available(iOS 26.0, *) { try XCTSkipIf(products.isEmpty, "El simulador no cargó el App Store de pruebas") }
        self.session = session
    }

    override func tearDown() async throws { session?.clearTransactions() }

    private func payload(_ signed: String) throws -> [String: Any] {
        let part = try XCTUnwrap(signed.split(separator: ".").dropFirst().first).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let data = try XCTUnwrap(Data(base64Encoded: part + String(repeating: "=", count: (4 - part.count % 4) % 4)))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testPricesAndAPurchase() async throws {
        let shop = PlusShop.appStore, offers = try await shop.offers()
        XCTAssertEqual(offers.map(\.period), [.year, .month])
        guard offers.count == 2 else { return }
        XCTAssertEqual(offers.map(\.freeDays), [7, 7])
        XCTAssertEqual(offers.first?.saving, 41); XCTAssertNil(offers.last?.saving)
        XCTAssertTrue(offers[0].price.contains("34"), offers[0].price)
        XCTAssertTrue(offers[0].perMonth?.contains("2") == true, offers[0].perMonth ?? "nada")
        let none = await shop.owned()
        XCTAssertEqual(none.count, 0)
        let account = UUID()
        guard case .bought(let receipt) = try await shop.buy(.month, account) else { return XCTFail("No se compró") }
        let said = try payload(receipt.signed)
        // Lo que lee `plusFrom` en el servidor.
        XCTAssertEqual(said["productId"] as? String, "me.usefocus.app.plus.monthly")
        XCTAssertEqual(said["bundleId"] as? String, "me.usefocus.app")
        XCTAssertEqual((said["appAccountToken"] as? String)?.lowercased(), account.uuidString.lowercased())
        XCTAssertNotNil(said["originalTransactionId"]); XCTAssertNotNil(said["expiresDate"]); XCTAssertNotNil(said["signedDate"])
        let owned = await shop.owned()
        XCTAssertEqual(owned.count, 1)
        await receipt.finish()
        let renewal = await shop.renewal()
        XCTAssertEqual(renewal?.renews, true); XCTAssertEqual(renewal?.isTrial, true)
        XCTAssertEqual(renewal?.price, offers.last?.price)
        let after = try await shop.offers()
        XCTAssertEqual(after.map(\.freeDays), [nil, nil], "Los días gratis son una sola vez")
    }

    func testItWaitsWhenSomeoneHasToApproveIt() async throws {
        session?.askToBuyEnabled = true
        guard case .waiting = try await PlusShop.appStore.buy(.month, UUID()) else { return XCTFail("Tenía que quedar esperando") }
        let owned = await PlusShop.appStore.owned()
        XCTAssertEqual(owned.count, 0)
    }
}
