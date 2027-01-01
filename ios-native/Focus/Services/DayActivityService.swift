import ActivityKit
import Foundation

/// Acompaña en silencio lo de ahora en la pantalla de bloqueo: lo que Focus no avisa con una tarjeta (`AlertCards`), como lo del
/// calendario del iPhone. Solo puede empezar con Focus abierto; desde iOS 26, además queda programada la siguiente y aparece sola
/// media hora antes.
@MainActor
final class DayActivityService {
    static let shared = DayActivityService()
    private typealias Live = Activity<DayActivityAttributes>
    private typealias State = DayActivityAttributes.ContentState

    private struct Request { let events: [WidgetSnapshot.Event], owner: String, quietUntil: Date? }
    private var latest: Request?
    private var waits = false
    private var line: Task<Void, Never>?

    private init() {}

    /// Vacío si está apagada en Ajustes: así se quita lo que hubiera. `quietUntil`: hasta cuándo ese lugar es de una sesión de foco.
    func synchronize(_ events: [WidgetSnapshot.Event], owner: String, quietUntil: Date? = nil) {
        latest = Request(events: events, owner: owner, quietUntil: quietUntil)
        again()
    }

    /// Los avisos que llegan como tarjeta cambiaron: lo que ya tiene una no se acompaña además en silencio.
    func again() {
        guard latest != nil, !waits else { return }
        waits = true
        Task {
            await inTurn {
                self.waits = false
                if let request = self.latest { await self.apply(request) }
            }
        }
    }

    /// Hay algo que acompañar aparte de lo que ya avisa Focus.
    func needsPlace(besides things: Set<UUID>) -> Bool {
        guard let latest else { return false }
        let plan = DayActivityPlan.states(latest.events.filter { !things.contains($0.id) }, quietUntil: latest.quietUntil, now: Date())
        return plan.live != nil || plan.later != nil
    }

    /// El iPhone deja pocas tarjetas a la vez. Las de `things` salen porque llega su aviso; las demás, solo si hace falta el lugar.
    func makeRoom(for count: Int, things: Set<UUID>) async {
        await inTurn {
            let silent = Live.activities.filter { Self.isMine($0) && AlertCards.isAlive($0) }
            var rest = silent.filter { !things.contains($0.content.state.now.id) }
            for old in silent where things.contains(old.content.state.now.id) { await old.end(nil, dismissalPolicy: .immediate) }
            let sessions = Activity<SessionActivityAttributes>.activities.filter { [.active, .stale].contains($0.activityState) }.count
            let others = Live.activities.filter { $0.attributes.alert != nil && AlertCards.isAlive($0) }.count + sessions
            // Primero la que todavía no aparece.
            rest.sort { AlertCards.isPending($0) && !AlertCards.isPending($1) }
            while !rest.isEmpty, others + rest.count + count > AlertCard.limit { await rest.removeFirst().end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// Una cosa a la vez: dos cambios seguidos no dejan dos tarjetas de lo mismo.
    private func inTurn(_ work: @escaping @MainActor () async -> Void) async {
        let before = line
        let mine = Task { @MainActor in
            await before?.value
            await work()
        }
        line = mine
        await mine.value
    }

    private func apply(_ request: Request) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let alerted = AlertCards.things(of: request.owner)
        let now = Date(), plan = DayActivityPlan.states(request.events.filter { !alerted.contains($0.id) }, quietUntil: request.quietUntil, now: now)
        var shown = Self.shown.filter { now.timeIntervalSince($0.value) < 2 * 86_400 }
        // La persona ya la vio llegar: si la quitó de la pantalla, no vuelve.
        for event in request.events where alerted.contains(event.id) { shown[Self.key(event)] = event.start }
        var kept = Set<String>()
        let running = Live.activities.filter { $0.attributes.owner == request.owner && $0.attributes.alert == nil }

        if let state = plan.live {
            let key = Self.key(state.now), content = ActivityContent(state: state, staleDate: DayActivityPlan.staleDate(state, now: now), relevanceScore: 0)
            if let current = running.first(where: { !AlertCards.isPending($0) && $0.content.state.now.id == state.now.id }) {
                kept.insert(current.id)
                if current.content.state != state || current.content.staleDate != content.staleDate { await current.update(content) }
            } else if shown[key] == nil || running.contains(where: { AlertCards.isPending($0) && $0.content.state.now.id == state.now.id }) {
                // Una que la persona quitó de la pantalla no vuelve a aparecer.
                if let new = try? Live.request(attributes: .init(owner: request.owner), content: content) {
                    kept.insert(new.id)
                    shown[key] = state.now.start
                }
            }
        }
        if #available(iOS 26.0, *), let state = plan.later {
            let key = Self.key(state.now), date = DayActivityPlan.appears(state, after: plan.live, quietUntil: request.quietUntil)
            if let current = running.first(where: { AlertCards.isPending($0) && AlertCard.isSame($0.content.state, state) }), Self.planned[current.id].map({ abs($0.timeIntervalSince(date)) < 1 }) == true {
                kept.insert(current.id)
            } else {
                let content = ActivityContent(state: state, staleDate: DayActivityPlan.staleDate(state, now: date), relevanceScore: 0)
                // Su propia app ya la avisa a esa hora: esto aparece en silencio.
                // `ActivityStyle` dice estar desde iOS 16.1, pero en iOS 17 no existe: por eso ActivityKit se
                // enlaza como opcional (`-weak_framework`). Sin eso, Focus no abre en iOS 17.
                let start = date < state.now.start ? DayActivityText.when(state, .upcoming, at: date) : DayMoment(state.now) == nil ? "Empieza ahora" : "Ya es hora"
                let alert = AlertConfiguration(title: "\(state.now.title)", body: "\(start)", sound: .named("silencio.wav"))
                if let new = try? Live.request(attributes: .init(owner: request.owner), content: content, pushType: nil, style: .standard, alertConfiguration: alert, start: date) {
                    kept.insert(new.id)
                    shown[key] = state.now.start
                    Self.planned = [new.id: date]
                }
            }
        }
        Self.shown = shown
        // Lo que terminó, se borró, cambió de hora o era de otra cuenta. De las de los avisos se ocupa `AlertCards`.
        for old in Live.activities where Self.isMine(old) && !kept.contains(old.id) { await old.end(nil, dismissalPolicy: .immediate) }
    }

    /// Ni la de un aviso ni la de prueba.
    private static func isMine(_ card: Live) -> Bool { card.attributes.alert == nil && card.attributes.owner != CardCheck.owner }

    /// Si la mueven de hora es otra: puede volver a salir aunque hoy ya la hubieran quitado.
    private static func key(_ event: WidgetSnapshot.Event) -> String { "\(event.id.uuidString)|\(Int(event.start.timeIntervalSince1970))" }

    /// Para cuándo quedó la programada: el iPhone no lo dice, y cambia si se mueve lo que va antes.
    private static var planned: [String: Date] {
        get { UserDefaults.standard.dictionary(forKey: "focus.v2.dayActivityPlanned") as? [String: Date] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "focus.v2.dayActivityPlanned") }
    }

    private static let shownKey = "focus.v2.dayActivityShown"
    private static var shown: [String: Date] {
        get { UserDefaults.standard.dictionary(forKey: shownKey) as? [String: Date] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: shownKey) }
    }
}
