import ActivityKit
import Foundation

/// Pone, actualiza y quita la actividad de la pantalla de bloqueo. Solo puede empezar con Focus
/// abierto; desde iOS 26, además queda programada la siguiente y aparece sola media hora antes.
@MainActor
final class DayActivityService {
    static let shared = DayActivityService()
    private typealias Live = Activity<DayActivityAttributes>
    private typealias State = DayActivityAttributes.ContentState

    private struct Request { let events: [WidgetSnapshot.Event], owner: String, quietUntil: Date? }
    private var latest: Request?
    private var isWorking = false

    private init() {}

    /// Vacío si está apagada en Ajustes: así se quita lo que hubiera. `quietUntil`: hasta cuándo ese lugar es de una sesión de foco.
    func synchronize(_ events: [WidgetSnapshot.Event], owner: String, quietUntil: Date? = nil) {
        latest = Request(events: events, owner: owner, quietUntil: quietUntil)
        guard !isWorking else { return }
        isWorking = true
        Task {
            while let request = latest {
                latest = nil
                await apply(request)
            }
            isWorking = false
        }
    }

    private func apply(_ request: Request) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let now = Date(), plan = DayActivityPlan.states(request.events, quietUntil: request.quietUntil, now: now)
        var shown = Self.shown.filter { now.timeIntervalSince($0.value) < 2 * 86_400 }
        var kept = Set<String>()
        let running = Live.activities.filter { $0.attributes.owner == request.owner }

        if let state = plan.live {
            let key = Self.key(state.now), content = ActivityContent(state: state, staleDate: DayActivityPlan.staleDate(state, now: now), relevanceScore: 100)
            if let current = running.first(where: { !Self.isPending($0) && $0.content.state.now.id == state.now.id }) {
                kept.insert(current.id)
                if current.content.state != state || current.content.staleDate != content.staleDate { await current.update(content) }
            } else if shown[key] == nil || running.contains(where: { Self.isPending($0) && $0.content.state.now.id == state.now.id }) {
                // Una que la persona quitó de la pantalla no vuelve a aparecer.
                if let new = try? Live.request(attributes: .init(owner: request.owner), content: content) {
                    kept.insert(new.id)
                    shown[key] = state.now.start
                }
            }
        }
        if #available(iOS 26.0, *), let state = plan.later {
            let key = Self.key(state.now), date = DayActivityPlan.appears(state, after: plan.live, quietUntil: request.quietUntil)
            if let current = running.first(where: { Self.isPending($0) && $0.content.state == state }), Self.planned[current.id] == date {
                kept.insert(current.id)
            } else {
                let content = ActivityContent(state: state, staleDate: DayActivityPlan.staleDate(state, now: date), relevanceScore: 100)
                // El aviso de la actividad ya suena a esa hora: esto aparece en silencio.
                // `ActivityStyle` dice estar desde iOS 16.1, pero en iOS 17 no existe: por eso ActivityKit se
                // enlaza como opcional (`-weak_framework`). Sin eso, Focus no abre en iOS 17.
                let start = date < state.now.start ? DayActivityText.when(state.now, .upcoming) : DayMoment(state.now) == nil ? "Empieza ahora" : "Ya es hora"
                let alert = AlertConfiguration(title: "\(state.now.title)", body: "\(start)", sound: .named("silencio.wav"))
                if let new = try? Live.request(attributes: .init(owner: request.owner), content: content, pushType: nil, style: .standard, alertConfiguration: alert, start: date) {
                    kept.insert(new.id)
                    shown[key] = state.now.start
                    Self.planned = [new.id: date]
                }
            }
        }
        Self.shown = shown
        // Lo que terminó, se borró, cambió de hora o era de otra cuenta.
        for old in Live.activities where !kept.contains(old.id) { await old.end(nil, dismissalPolicy: .immediate) }
    }

    private static func isPending(_ activity: Live) -> Bool {
        if #available(iOS 26.0, *) { return activity.activityState == .pending }
        return false
    }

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
