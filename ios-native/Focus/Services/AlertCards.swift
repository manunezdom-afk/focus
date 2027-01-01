import ActivityKit
import UIKit
import UserNotifications

/// Los avisos que llegan como tarjeta de Focus, con el color de la persona, y no como los dibuja el iPhone. Desde iOS 26 se pueden
/// dejar puestos para su hora, pero solo con Focus abierto y cinco a la vez: entran los más próximos. Al llegar uno, el iPhone
/// despierta a Focus un momento, aunque la persona la haya cerrado.
@MainActor
enum AlertCards {
    typealias Live = Activity<DayActivityAttributes>

    /// El de prueba de Ajustes: su botón no marca nada.
    static let sampleOwner = "prueba"

    // MARK: Ponerlas

    /// Deja puestas las que caben y quita las que ya no van. `sounds`: no suenan si la persona les quitó el sonido en los Ajustes del
    /// iPhone. `open`: cómo está ahora cada cosa, si sigue sin hacer. Devuelve los avisos que van a llegar así; los demás los muestra el
    /// iPhone, como siempre.
    static func place(_ wanted: [AlertCard], owner: String, sounds: Bool, open: (_ id: UUID, _ isTask: Bool) -> AlertCard.State?) async -> Set<String> {
        let now = Date(), mine = Live.activities.filter { $0.attributes.alert != nil && $0.attributes.owner != sampleOwner }
        // Lo que se marcó, se borró, cambió de nombre o de hora, o ya terminó, sale de la pantalla.
        func stands(_ card: Live) -> Bool {
            let event = card.content.state.now
            guard card.attributes.owner == owner, !AlertCard.isOver(event, now: now), let state = open(event.id, card.content.state.isTask == true) else { return false }
            return abs(state.now.start.timeIntervalSince(event.start)) < 1 && state.now.title == event.title
        }
        for card in mine where !isPending(card) && card.activityState != .dismissed && !saying.contains(card.content.state.now.id) && !stands(card) { await card.end(nil, dismissalPolicy: .immediate) }
        guard #available(iOS 26.0, *) else { return [] }

        let showing = Live.activities.filter { $0.attributes.alert != nil && isAlive($0) && !isPending($0) }.count
        let sessions = Activity<SessionActivityAttributes>.activities.filter { [.active, .stale].contains($0.activityState) }.count
        // Lo que no avisa Focus (el calendario del iPhone) se acompaña en silencio: le queda un lugar.
        let silent = DayActivityService.shared.needsPlace(besides: Set(wanted.map(\.state.now.id)).union(things(of: owner))) ? 1 : 0
        let isAllowed = ActivityAuthorizationInfo().areActivitiesEnabled
        let fit = isAllowed ? AlertCard.fitting(wanted, room: AlertCard.limit - showing - sessions - silent, now: now) : []
        // Solo se pueden poner con Focus a la vista. Cuando el iPhone la despierta porque llegó una, las que siguen se quedan como están
        // mientras sirvan: no habría con qué reemplazarlas.
        let canPlace = UIApplication.shared.applicationState != .background
        var placed = Set<String>()
        for card in mine where isPending(card) {
            // La que justo ahora tiene que llegar se deja tranquila.
            if let alert = card.attributes.alert, alert.at <= now, stands(card) { continue }
            let match = canPlace ? fit.first { isSame($0, card) } : isAllowed ? wanted.first { isAt($0, card) } : nil
            if let match, stands(card) { placed.insert(match.request) } else { await card.end(nil, dismissalPolicy: .immediate) }
        }
        let missing = fit.filter { !placed.contains($0.request) }
        if !missing.isEmpty, canPlace {
            await DayActivityService.shared.makeRoom(for: missing.count, things: Set(fit.map(\.state.now.id)))
            for card in missing {
                let content = ActivityContent(state: card.state, staleDate: DayActivityPlan.staleDate(card.state, now: card.fireDate), relevanceScore: relevance(card.fireDate))
                let alert = AlertConfiguration(title: "\(card.title)", body: "\(card.body)", sound: sounds ? .default : .named("silencio.wav"))
                guard let new = try? Live.request(attributes: .init(owner: owner, alert: .init(request: card.request, at: card.fireDate, text: card.body)), content: content,
                                                  pushType: nil, style: .standard, alertConfiguration: alert, start: card.fireDate) else { break }
                placed.insert(card.request)
                follow(new)
            }
        }
        DayActivityService.shared.again()
        return placed
    }

    /// De qué hay una tarjeta de aviso, puesta o en espera: eso no se acompaña además en silencio.
    static func things(of owner: String) -> Set<UUID> {
        Set(Live.activities.filter { $0.attributes.alert != nil && $0.attributes.owner == owner && (isAlive($0) || $0.activityState == .ended) }.map(\.content.state.now.id))
    }

    /// Es el mismo aviso, a la misma hora.
    private static func isAt(_ card: AlertCard, _ live: Live) -> Bool {
        live.attributes.alert.map { $0.request == card.request && abs($0.at.timeIntervalSince(card.fireDate)) < 1 } == true
    }

    private static func isSame(_ card: AlertCard, _ live: Live) -> Bool {
        isAt(card, live) && live.attributes.alert?.text == card.body && AlertCard.isSame(live.content.state, card.state)
    }

    /// La última que llegó queda encima.
    private static func relevance(_ date: Date) -> Double { date.timeIntervalSince1970 / 60 }

    static func isPending(_ card: Live) -> Bool {
        if #available(iOS 26.0, *) { return card.activityState == .pending }
        return false
    }

    /// Cuenta entre las cinco.
    static func isAlive(_ card: Live) -> Bool { isPending(card) || [.active, .stale].contains(card.activityState) }

    // MARK: Cuando llegan

    private static var followed = Set<String>()

    /// Desde que arranca, también si el iPhone la abrió sola porque llegó una.
    static func watch() {
        CardCheck.clean()
        Live.activities.forEach(follow)
        Task { for await card in Live.activityUpdates { follow(card) } }
    }

    private static func follow(_ card: Live) {
        guard card.attributes.alert != nil, followed.insert(card.id).inserted else { return }
        Task { for await state in card.activityStateUpdates where state == .active { await arrived(card) } }
    }

    private static var arriving = Set<String>()

    private static func arrived(_ card: Live) async {
        guard let alert = card.attributes.alert, !AlertLog.knows(card.id), arriving.insert(card.id).inserted else { return }
        let extraTime = BackgroundTime("Aviso de Focus")
        defer {
            arriving.remove(card.id)
            extraTime.end()
        }
        // Con Focus abierto el iPhone solo la hace sonar. Si se abrió después, ya está en la pantalla de bloqueo.
        if UIApplication.shared.applicationState == .active, Date().timeIntervalSince(alert.at) < 20 { AlertBanner.shared.show(card.content.state, owner: card.attributes.owner) }
        else if !(await DrawnCards.waits(for: card.id, seconds: 8, while: { isAlive(card) })) {
            // Si salió de la pantalla sin dibujarse no se sabe qué pasó: queda su respaldo.
            return isAlive(card) ? await replace(card, alert) : ()
        }
        AlertLog.add(card.content.state, alert, owner: card.attributes.owner, card: card.id)
        await AlertBackup.withdraw(alert.request, of: alert.at)
        let now = Date(), thing = card.content.state.now.id
        for old in Live.activities where old.id != card.id && old.attributes.alert != nil && !isPending(old) {
            // La de «en 10 min» deja su lugar a la de «ahora», y lo que ya terminó no sigue ahí.
            let isOlder = old.content.state.now.id == thing && old.attributes.alert.map { $0.at <= alert.at } == true
            if isOlder || AlertCard.isOver(old.content.state.now, now: now) { await old.end(nil, dismissalPolicy: .immediate) }
        }
        NotificationCenter.default.post(name: .focusNotificationDelivered, object: nil)
        await settle(card)
    }

    /// Un momento después deja libre la isla y espera en la pantalla de bloqueo.
    private static func settle(_ card: Live) async {
        var state = card.content.state
        let next = Live.activities.filter { $0.id != card.id && isPending($0) && $0.content.state.now.id == state.now.id }.compactMap { $0.attributes.alert?.at }.min()
        guard !AlertCard.keepsCounting(state, next: next, now: Date()) else { return }
        try? await Task.sleep(for: .seconds(AlertCard.isle))
        guard [.active, .stale].contains(card.activityState), card.content.state.isMarked != true else { return }
        state.isStill = true
        let until = state.now.start.addingTimeInterval(DayActivityText.rest)
        await card.end(ActivityContent(state: state, staleDate: nil, relevanceScore: card.content.relevanceScore), dismissalPolicy: until > Date() ? .after(until) : .immediate)
    }

    /// Quedó en blanco: el aviso llega igual, ahora, como los de cualquier app. Las que esperaban tampoco se verían, así que cada uno de
    /// esos avisos vuelve a su hora.
    private static func replace(_ card: Live, _ alert: DayActivityAttributes.Alert) async {
        CardCheck.failed()
        DrawnCards.add(card.id + "|en blanco")
        let center = UNUserNotificationCenter.current(), pending = await center.pendingNotificationRequests()
        // Si ya no está, sonó: la tarjeta había llegado hace rato.
        let backup = pending.first { $0.identifier == alert.request && AlertBackup.date(of: $0).map { abs($0.timeIntervalSince(alert.at)) < 1 } == true }
        if let now = card.attributes.owner == sampleOwner ? sample(at: alert.at, trigger: nil) : backup.flatMap(AlertCard.atOnce) { await AlertPicture.ring(now) }
        await AlertBackup.withdraw(alert.request, of: alert.at)
        await card.end(nil, dismissalPolicy: .immediate)
        for other in Live.activities where other.attributes.alert != nil && isPending(other) { await other.end(nil, dismissalPolicy: .immediate) }
        AlertPicture.put(pending.filter { $0.identifier != alert.request }.compactMap { AlertCard.usual($0, now: Date()) })
        NotificationCenter.default.post(name: .focusNotificationDelivered, object: nil)
    }

    // MARK: El botón

    /// Focus se entera como si se hubiera marcado desde un aviso cualquiera.
    static func mark(_ id: UUID, owner: String, isTask: Bool) async {
        if owner != sampleOwner { FocusAlerts.markDone(AlertPayload(kind: isTask ? .task : .event, id: id, owner: owner, title: "", moment: Date()), now: Date()) }
        await showDone(id)
    }

    /// De qué se está diciendo «Hecho»: al enterarse, la app quitaba la tarjeta antes de que se alcanzara a leer.
    private static var saying = Set<UUID>()

    /// Se lee «Hecho» un momento y se va.
    static func showDone(_ id: UUID) async {
        guard saying.insert(id).inserted else { return }
        defer { saying.remove(id) }
        var shown: [Live] = []
        for card in Live.activities where card.attributes.alert != nil && card.content.state.now.id == id {
            // La de más tarde ya no viene al caso.
            if isPending(card) { await card.end(nil, dismissalPolicy: .immediate); continue }
            var state = card.content.state
            (state.isMarked, state.isStill) = (true, nil)
            // La que ya había dejado libre la isla no se puede volver a dibujar: ahí se ve lo que el botón dice apenas se toca.
            if card.activityState != .ended { await card.update(ActivityContent(state: state, staleDate: nil, relevanceScore: card.content.relevanceScore)) }
            shown.append(card)
        }
        guard !shown.isEmpty else { return }
        try? await Task.sleep(for: .seconds(1.8))
        for card in shown { await card.end(nil, dismissalPolicy: .immediate) }
    }

    // MARK: Probar

    /// Llega en unos segundos, como llega cualquiera. Sin tarjetas (antes de iOS 26, o apagadas), un aviso del iPhone.
    static func sendSample(in seconds: TimeInterval = 5) async {
        let at = Date().addingTimeInterval(seconds)
        let state = DayActivityAttributes.ContentState(now: .init(id: UUID(), title: sampleTitle, start: at, end: nil, kind: EventSection.reminder.rawValue, pointInTime: true), done: DoneWord.of(sampleTitle))
        for old in Live.activities where old.attributes.owner == sampleOwner { await old.end(nil, dismissalPolicy: .immediate) }
        if #available(iOS 26.0, *), CardCheck.allows(), ActivityAuthorizationInfo().areActivitiesEnabled {
            await DayActivityService.shared.makeRoom(for: 1, things: [])
            let content = ActivityContent(state: state, staleDate: DayActivityPlan.staleDate(state, now: at), relevanceScore: relevance(at))
            if let card = try? Live.request(attributes: .init(owner: sampleOwner, alert: .init(request: sampleID, at: at, text: sampleText)), content: content, pushType: nil,
                                            style: .standard, alertConfiguration: AlertConfiguration(title: "\(sampleTitle)", body: "\(sampleText)", sound: .default), start: at) { return follow(card) }
        }
        AlertPicture.put([sample(at: at, trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false))])
    }

    private static let sampleID = "focus-sample", sampleTitle = "Regar las plantas", sampleText = "Así te aviso."

    private static func sample(at date: Date, trigger: UNNotificationTrigger?) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        (content.title, content.body, content.sound) = (sampleTitle, sampleText, .default)
        AlertPicture.mark(content, AlertPicture.Look(symbol: ActivityArt.of(sampleTitle, kind: EventSection.reminder.rawValue).symbol, detail: "Ahora", hour: DayActivityText.clock(date)))
        return UNNotificationRequest(identifier: sampleID, content: content, trigger: trigger)
    }
}

/// Las tarjetas que ya llegaron. Ninguna se cuenta dos veces, y se le puede contestar como a cualquier aviso: «ya lo hice».
struct AlertLog: Codable, Equatable {
    let card: String
    let request: String
    let owner: String
    let id: UUID
    let title: String
    let text: String
    let at: Date
    /// Cuándo despertó Focus para quitar el aviso de respaldo.
    let seen: Date

    private static let key = "focus.v2.alertCards"

    static func all(in defaults: UserDefaults = .standard) -> [AlertLog] {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([AlertLog].self, from: $0) } ?? []
    }

    static func knows(_ card: String, in defaults: UserDefaults = .standard) -> Bool { all(in: defaults).contains { $0.card == card } }

    /// `false`: esa ya estaba.
    @discardableResult
    static func add(_ state: DayActivityAttributes.ContentState, _ alert: DayActivityAttributes.Alert, owner: String, card: String, now: Date = Date(), in defaults: UserDefaults = .standard) -> Bool {
        guard !knows(card, in: defaults) else { return false }
        let new = AlertLog(card: card, request: alert.request, owner: owner, id: state.now.id, title: state.now.title, text: alert.text, at: alert.at, seen: now)
        defaults.set(try? JSONEncoder().encode((all(in: defaults) + [new]).suffix(20)), forKey: key)
        return true
    }

    /// Ya llegó la tarjeta de ese aviso, a esa hora.
    static func has(_ request: String, at date: Date, in defaults: UserDefaults = .standard) -> Bool {
        all(in: defaults).contains { $0.request == request && abs($0.at.timeIntervalSince(date)) < 1 }
    }

    /// Como lo que se lee en los avisos del iPhone.
    static func heard(in defaults: UserDefaults = .standard) -> [(alert: NovaService.HeardAlert, owner: String)] {
        all(in: defaults).filter { $0.owner != AlertCards.sampleOwner && !$0.text.isEmpty }.map {
            (.init(id: $0.id.uuidString, title: $0.title, text: $0.text, at: Int($0.at.timeIntervalSince1970 * 1_000)), $0.owner)
        }
    }
}
