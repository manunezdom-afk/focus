import Foundation

/// Focus Plus en este iPhone: cómo está la cuenta, cuánto cuesta, y comprar. Quién lo tiene lo decide siempre el servidor; el App Store
/// cobra y firma la compra, y aquí solo se lleva de uno al otro. Mientras no esté en venta, `isShown` es falso y nadie ve que existe.
@MainActor
final class PlusStore: ObservableObject {
    static let shared: PlusStore = {
        #if DEBUG
        if let mode = PlusStage.mode {
            let stage = PlusStage(mode: mode)
            return PlusStore(shop: stage.shop, defaults: UserDefaults(suiteName: "plus-preview") ?? .standard, pauses: [0], send: stage.send)
        }
        #endif
        return PlusStore()
    }()

    typealias Account = FocusDataStore.SyncCredentials
    enum Work: Equatable { case buying, restoring, moving }
    /// Lo que hay que contarle a la persona después de comprar o de buscar su compra.
    enum News: Identifiable, Equatable {
        case waiting, activating, elsewhere, nothing, offline, notAllowed, failed
        var id: Self { self }
    }

    /// Lo último que dijo el servidor de esta cuenta.
    @Published private(set) var plan: PlusPlan?
    @Published private(set) var offers: [PlusOffer] = []
    @Published private(set) var renewal: PlusRenewal?
    @Published private(set) var work: Work?
    @Published var news: News?

    /// Hay algo que mostrar: se puede comprar o ya lo tiene.
    var isShown: Bool { plan.map { $0.onSale ? !offers.isEmpty : $0.isActive } ?? false }
    /// Se le puede ofrecer ahora mismo.
    var isOffered: Bool { plan?.onSale == true && !offers.isEmpty }

    /// Recién lo tiene: lo que esperaba cupo puede seguir.
    var onImproved: (() -> Void)?

    private let shop: PlusShop
    private let send: @Sendable (URLRequest) async throws -> (Data, URLResponse)
    private let defaults: UserDefaults
    private let pauses: [Double]
    private var account: Account?
    private var renew: ((String) async -> String?)?
    private var looking: Task<Void, Never>?
    private var watching: Task<Void, Never>?
    private var lookedAt: Date?
    /// La compra que está en otra cuenta de Focus, mientras la persona decide si la trae.
    private var elsewhere: PlusShop.Receipt?

    init(shop: PlusShop = .appStore, defaults: UserDefaults = .standard, pauses: [Double] = [0, 2, 6],
         send: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }) {
        (self.shop, self.defaults, self.pauses, self.send) = (shop, defaults, pauses, send)
    }

    // MARK: - La cuenta

    /// Con qué cuenta se habla con el servidor. Lo pone `FocusApp` cada vez que cambia la sesión.
    func use(_ account: Account?, renew: ((String) async -> String?)? = nil) {
        #if DEBUG
        let account = PlusStage.mode == nil || self !== Self.shared ? account : PlusStage.account
        #endif
        let isAnother = self.account?.userId != account?.userId
        (self.account, self.renew) = (account, renew)
        guard isAnother else { return }
        looking?.cancel()
        (looking, lookedAt, elsewhere) = (nil, nil, nil)
        (plan, offers, renewal, news) = (nil, [], nil, nil)
        guard let account else { return }
        if let data = defaults.data(forKey: Self.key(account)) { plan = try? JSONDecoder().decode(PlusAnswer.self, from: data).plan }
        refresh()
    }

    /// Mira cómo está la cuenta. Al volver a la app basta de vez en cuando; `now`: en su página, siempre.
    func refresh(now: Bool = false) {
        guard account != nil, looking == nil else { return }
        let isOver = plan?.source == .store && plan?.until.map { $0 < Date() } == true
        guard now || isOver || lookedAt.map({ Date().timeIntervalSince($0) > 6 * 3600 }) ?? true else { return }
        looking = Task { await look(); looking = nil }
    }

    var isLooking: Bool { looking != nil }

    /// Lo mismo, esperando a que termine.
    func look() async {
        guard let account else { return }
        if let answer = try? await ask(nil, of: account) { accept(answer, of: account); lookedAt = Date() }
        guard self.account?.userId == account.userId, let plan else { return }
        if plan.onSale, offers.isEmpty, let found = try? await shop.offers(), self.account?.userId == account.userId { offers = found }
        // Lo compró y su cuenta no lo sabe: cambió de iPhone, reinstaló la app o se cortó justo después de pagar.
        if plan.source != .store { for receipt in await shop.owned() { await hand(receipt, tells: false) } }
        guard self.account?.userId == account.userId else { return }
        renewal = self.plan?.source == .store ? await shop.renewal() : nil
    }

    /// Lo que pasa fuera de la página. Empieza con la app: Apple entrega ahí lo que quedó pendiente.
    func watch() {
        guard watching == nil else { return }
        watching = Task { [weak self, shop] in for await receipt in shop.news() { await self?.hand(receipt, tells: false) } }
    }

    // MARK: - Comprar

    func buy(_ offer: PlusOffer) async {
        guard let account, work == nil else { return }
        work = .buying
        defer { work = nil }
        do {
            switch try await shop.buy(offer.period, account.userId) {
            // La compró desde esta cuenta: es de esta, aunque antes la haya tenido otra.
            case .bought(let receipt): await hand(receipt, move: true, tells: true)
            case .waiting: news = .waiting
            case .cancelled: break
            }
        } catch { tell(error) }
    }

    /// «Restaurar»: pregunta a Apple y lo trae.
    func restore() async {
        guard account != nil, work == nil else { return }
        work = .restoring
        defer { work = nil }
        do { try await shop.restore() } catch is CancellationError { return } catch { return tell(error) }
        let receipts = await shop.owned()
        for receipt in receipts { await hand(receipt, tells: true) }
        if receipts.isEmpty { news = .nothing }
    }

    /// Sí, que pase de la otra cuenta de Focus a esta.
    func bringHere() async {
        guard let receipt = elsewhere, work == nil else { return }
        work = .moving
        defer { work = nil }
        await hand(receipt, move: true, tells: true)
    }

    private func tell(_ error: Error) {
        switch error as? PlusShop.Problem {
        case .offline: news = .offline
        case .notAllowed: news = .notAllowed
        default: news = .failed
        }
    }

    /// Le lleva la compra a la cuenta. Solo cuando la cuenta la tiene se le dice al iPhone que terminó: si se corta, la entrega de nuevo.
    private func hand(_ receipt: PlusShop.Receipt, move: Bool = false, tells: Bool) async {
        guard let account else { return }
        for pause in pauses {
            if pause > 0 { try? await Task.sleep(for: .seconds(pause)) }
            guard self.account?.userId == account.userId else { return }
            guard let answer = try? await ask(receipt, move: move, of: account) else { continue }
            accept(answer, of: account)
            switch answer.purchase {
            case .saved, .older, .kept, .over, nil:
                elsewhere = nil
                await receipt.finish()
                if answer.plan.source == .store { renewal = await shop.renewal() }
                if tells, !answer.plan.isActive { news = .nothing }
            case .elsewhere:
                elsewhere = receipt
                if tells { news = .elsewhere }
            case .noAccount: if tells { news = .failed }
            }
            return
        }
        if tells { news = .activating }
    }

    // MARK: - El servidor

    private func accept(_ answer: PlusAnswer, of account: Account) {
        guard self.account?.userId == account.userId, plan != answer.plan else { return }
        let had = plan?.isActive == true
        plan = answer.plan
        if !had, answer.plan.isActive { onImproved?() }
    }

    private func ask(_ receipt: PlusShop.Receipt?, move: Bool = false, of account: Account) async throws -> PlusAnswer {
        struct Sent: Encodable { let transaction: String, move: Bool }
        func request(_ token: String) throws -> URLRequest {
            var request = URLRequest(url: FocusConfig.apiOrigin.appendingPathComponent("api/me/plan"), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            request.httpShouldHandleCookies = false
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            guard let receipt else { return request }
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(Sent(transaction: receipt.signed, move: move))
            return request
        }
        var (data, response) = try await send(try request(self.account?.accessToken ?? account.accessToken))
        // El permiso dura una hora.
        if (response as? HTTPURLResponse)?.statusCode == 401, let fresh = await renew?(account.accessToken) { (data, response) = try await send(try request(fresh)) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let answer = try JSONDecoder().decode(PlusAnswer.self, from: data)
        defaults.set(data, forKey: Self.key(account))
        return answer
    }

    private static func key(_ account: Account) -> String { "focus.plus.v1.\(account.userId.uuidString.lowercased())" }
}

#if DEBUG
/// `--ui-testing --plus-preview=…`: el App Store y el servidor, de mentira. Nada se cobra ni sale a internet. `offer` (con días gratis),
/// `plain` (sin ellos), `bought`, `ended`, `founder`, `gift`; y comprando: `waiting`, `offline`, `elsewhere`.
final class PlusStage: @unchecked Sendable {
    static let mode: String? = CommandLine.arguments.contains("--ui-testing")
        ? CommandLine.arguments.first { $0.hasPrefix("--plus-preview=") }.map { String($0.dropFirst("--plus-preview=".count)) } : nil
    static let account = FocusDataStore.SyncCredentials(accessToken: "qa", userId: UUID(uuidString: "00000000-0000-4000-8000-000000000146")!)

    private let lock = NSLock()
    private let mode: String
    private var bought: PlusOffer.Period?

    init(mode: String) {
        self.mode = mode
        if ["bought", "ended"].contains(mode) { bought = .month }
    }

    private func read<Value>(_ body: () -> Value) -> Value { lock.withLock(body) }

    private func answer(_ purchase: String?) -> Data {
        let owned = read { bought }, source = owned != nil ? "app_store" : ["founder", "gift"].contains(mode) ? mode : nil
        let until = owned.flatMap { Calendar.current.date(byAdding: $0 == .year ? .year : .month, value: 1, to: Date()) }
        func quoted(_ text: String?) -> String { text.map { "\"\($0)\"" } ?? "null" }
        return Data("""
        {"plan":"\(source == nil ? "free" : "plus")","plus":{"onSale":\(source == nil),"isActive":\(source != nil),"source":\(quoted(source)),\
        "until":\(quoted(until.map { $0.ISO8601Format(.init(includingFractionalSeconds: true)) })),\
        "free":{"messages":10,"errands":3},"paid":{"messages":50,"errands":30}}\(purchase.map { ",\"purchase\":\"\($0)\"" } ?? "")}
        """.utf8)
    }

    @Sendable func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        var purchase: String?
        if request.httpMethod == "POST" {
            if mode == "offline" { throw URLError(.notConnectedToInternet) }
            let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self), moves = body.contains("\"move\":true") && read { asked }
            purchase = mode == "elsewhere" && !moves ? "other_account" : "saved"
            read { if purchase == "saved" { bought = body.contains("year") ? .year : .month } else { asked = true } }
        }
        return (answer(purchase), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
    /// Ya se le dijo que está en otra cuenta: el siguiente intento es porque la persona la quiso traer.
    private var asked = false

    var shop: PlusShop {
        let days = mode == "plain" ? nil : 7
        return PlusShop(
            offers: { [PlusOffer(period: .year, price: "$34.990", perMonth: "$2.916", saving: 41, freeDays: days), PlusOffer(period: .month, price: "$4.990", freeDays: days)] },
            buy: { [mode] period, _ in
                try? await Task.sleep(for: .milliseconds(600))
                return mode == "waiting" ? .waiting : .bought(.init(signed: period.rawValue))
            },
            owned: { [] }, restore: {}, news: { AsyncStream { $0.finish() } },
            renewal: { [self] in
                let period = read { bought } ?? .month
                return PlusRenewal(renews: mode != "ended", price: period == .year ? "$34.990" : "$4.990", isTrial: days != nil && mode == "offer")
            })
    }
}
#endif
