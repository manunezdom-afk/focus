import ActivityKit
import Foundation
import UIKit
import UserNotifications

/// La sesión de foco que está corriendo, detenida o recién terminada, con sus avisos y su lugar en la pantalla de
/// bloqueo. Vive fuera de las pantallas y de la cuenta: un botón de la pantalla de bloqueo puede despertar a Focus sin
/// abrirlo, y ahí todavía no hay agenda. Cómo queda la agenda lo resuelve `FocusDataStore.settleSession`.
@MainActor
final class FocusSessionCenter: ObservableObject {
    static let shared = FocusSessionCenter()
    static let key = "focus.v2.focusSession"

    @Published private(set) var session: FocusSession? {
        didSet {
            guard session != oldValue else { return }
            defaults.set(session.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.key)
        }
    }
    private let defaults: UserDefaults
    /// Las pruebas no avisan ni ponen nada en la pantalla de bloqueo, salvo las que lo piden.
    private let alerts: Bool, live: Bool
    private var outside: Task<Void, Never>?
    private var ending: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, alerts: Bool? = nil, live: Bool? = nil) {
        self.defaults = defaults
        self.alerts = alerts ?? Self.reaches("--real-alerts")
        self.live = live ?? Self.reaches("--live-preview")
        #if DEBUG
        if CommandLine.arguments.contains("--reset-fixture") { defaults.removeObject(forKey: Self.key) }
        #endif
        session = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(FocusSession.self, from: $0) }
        waitForEnd()
    }

    private static func reaches(_ flag: String) -> Bool { FocusDataStore.sharesWithWidgets || CommandLine.arguments.contains(flag) }

    // MARK: Lo que se le hace

    /// `next`: lo que viene después en la agenda. `onLockScreen`: si la persona lo tiene encendido en Ajustes.
    func start(_ session: FocusSession, next: WidgetSnapshot.Event? = nil, onLockScreen: Bool = true) {
        self.session = session
        waitForEnd()
        tellOutside(startingWith: next, onLockScreen: onLockScreen)
    }

    /// Un botón de la pantalla de bloqueo. Espera a que quede hecho: apenas vuelve, el iPhone puede dormir a Focus.
    func take(_ step: SessionStep, of id: UUID) async {
        guard session?.id == id else { return await clearLockScreen(except: session?.id) }
        change(step)
        await outside?.value
    }

    func change(_ step: SessionStep, now: Date = Date()) {
        guard var next = session else { return }
        switch step {
        case .pause: next.pause(at: now)
        case .resume: next.resume(at: now)
        case .finish: next.finish(at: now)
        case .close:
            next.finish(at: now)
            next.isClosed = true
        }
        apply(next)
    }

    /// Sigue desde donde quedó, aunque la hubiera terminado.
    func reopen(now: Date = Date()) {
        guard var next = session, next.endedAt != nil else { return }
        next.reopen(at: now)
        next.isClosed = false
        apply(next)
    }

    /// Un rato más. Si ya había terminado, sigue desde ahora.
    func extend(by minutes: Int, now: Date = Date()) {
        guard var next = session else { return }
        next.reopen(at: now)
        next.extend(by: minutes)
        apply(next)
    }

    /// La que llegó a su hora terminó, y la que quedó detenida mucho rato también: nadie la retomó.
    func catchUp(now: Date = Date()) {
        guard let session, session.endedAt == nil else { return }
        guard session.isOver(at: now) || session.pausedAt.map({ now.timeIntervalSince($0) > FocusSession.forgotten }) == true else { return }
        change(.finish, now: now)
    }

    /// La agenda ya quedó como fue. Se olvida.
    func forget() {
        guard session != nil else { return }
        session = nil
        ending?.cancel()
        tellOutside()
    }

    /// Lo que cambia sin que la persona haya tocado la sesión.
    func note(_ change: (inout FocusSession) -> Void) {
        guard var next = session else { return }
        change(&next)
        session = next
    }

    private func apply(_ next: FocusSession) {
        guard next != session else { return }
        session = next
        waitForEnd()
        tellOutside()
    }

    /// Con Focus abierto, termina en el momento.
    private func waitForEnd() {
        ending?.cancel()
        guard let session, !session.isPaused, session.endedAt == nil else { return }
        let wait = session.end(at: Date()).timeIntervalSinceNow
        ending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(wait, 0) + 0.05))
            guard !Task.isCancelled else { return }
            self?.catchUp()
        }
    }

    // MARK: Avisos y pantalla de bloqueo

    /// Uno detrás de otro: detener y seguir muy rápido no puede dejar puesto lo de antes.
    private func tellOutside(startingWith next: WidgetSnapshot.Event? = nil, onLockScreen: Bool = false) {
        guard alerts || live else { return }
        let session = session, before = outside
        outside = Task {
            await before?.value
            if alerts { await schedule(session) }
            if live { await show(session, next: next, starts: onLockScreen) }
        }
    }

    static func request(_ alert: FocusSession.Alert, _ index: Int, of session: FocusSession) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        (content.title, content.body) = (alert.title, alert.body)
        content.sound = .default
        content.threadIdentifier = "focus-session"
        content.userInfo = ["session": session.id.uuidString]
        AlertPicture.mark(content, symbol: "timer")
        return UNNotificationRequest(identifier: FocusAlerts.sessionPrefix + String(index), content: content, trigger: FocusAlerts.trigger(at: alert.at))
    }

    private func schedule(_ session: FocusSession?) async {
        // Mientras esperaba su turno cambió otra vez: lo hace el que sigue.
        guard session == self.session else { return }
        let center = UNUserNotificationCenter.current(), alerts = session?.alerts(after: Date()) ?? []
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(FocusAlerts.sessionPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        // Los de antes ya no dicen la verdad: un descanso que pasó, o un final que se corrió.
        let shown = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(FocusAlerts.sessionPrefix) }
        center.removeDeliveredNotifications(withIdentifiers: shown)
        guard let session, !alerts.isEmpty, await LocalNotificationService.shared.requestAuthorization() != .denied else { return }
        let requests = alerts.enumerated().map { Self.request($1, $0, of: session) }
        await Task.detached(priority: .userInitiated) { AlertPicture.put(requests) }.value
    }

    private typealias Live = Activity<SessionActivityAttributes>

    private func show(_ session: FocusSession?, next: WidgetSnapshot.Event?, starts: Bool) async {
        guard session == self.session else { return }
        guard let session, !session.isClosed else { return await clearLockScreen() }
        await clearLockScreen(except: session.id)
        let current = Live.activities.first { $0.content.state.session.id == session.id }
        let state = SessionActivityAttributes.ContentState(session: session, next: next ?? current?.content.state.next)
        let content = ActivityContent(state: state, staleDate: session.isPaused || session.endedAt != nil ? nil : session.end(at: Date()), relevanceScore: 100)
        if let current {
            guard session.endedAt != nil else { return await current.update(content) }
            // Mirando Focus ya lo ve ahí. Desde la pantalla de bloqueo queda un rato, para que sepa cómo le fue.
            await current.end(content, dismissalPolicy: UIApplication.shared.applicationState == .active ? .immediate : .after(Date().addingTimeInterval(15 * 60)))
        } else if starts, session.endedAt == nil, ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Live.request(attributes: .init(owner: session.owner), content: content)
        }
    }

    private func clearLockScreen(except id: UUID? = nil) async {
        for old in Live.activities where old.content.state.session.id != id { await old.end(nil, dismissalPolicy: .immediate) }
    }
}
