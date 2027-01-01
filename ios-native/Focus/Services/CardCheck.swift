import ActivityKit
import UIKit

/// Si el iPhone dejó en blanco una tarjeta de Focus, las que siguen tampoco se verían. Mientras tanto los avisos llegan como los de
/// cualquier app, y al abrir Focus se prueba con una en silencio: apenas la dibuja, vuelven las tarjetas.
@MainActor
enum CardCheck {
    /// La de prueba no es de ninguna cuenta ni acompaña a nada.
    static let owner = "comprobación"

    private static let key = "focus.v2.cardsBlank"
    private static var isRunning = false
    private static var last = Date.distantPast

    private static var version: String { "\(DrawnCards.build)|\(ProcessInfo.processInfo.operatingSystemVersionString)" }

    /// Las dibuja, o no hay motivo para dudarlo. Con otra build, con otro iOS o al día siguiente se empieza de nuevo: pudo haberse
    /// arreglado, y si no, el aviso llega igual.
    static func allows(now: Date = Date(), in defaults: UserDefaults = .standard) -> Bool {
        #if DEBUG
        if CommandLine.arguments.contains("--ui-testing") { return !CommandLine.arguments.contains("--cards-blank") }
        #endif
        guard let since = defaults.dictionary(forKey: key)?[version] as? Double else { return true }
        return now.timeIntervalSince1970 - since > 24 * 3600
    }
    /// Cuál fue y cuándo queda anotado aunque después vuelvan las tarjetas: es lo que se mira cuando un aviso llegó tarde.
    static func failed(_ card: String, now: Date = Date(), in defaults: UserDefaults = .standard) {
        defaults.set([version: now.timeIntervalSince1970], forKey: key)
        defaults.set(Array((blank(in: defaults) + ["\(version)|\(card)|\(Int(now.timeIntervalSince1970))"]).suffix(20)), forKey: "focus.v2.cardsLeftBlank")
    }
    static func blank(in defaults: UserDefaults = .standard) -> [String] { defaults.stringArray(forKey: "focus.v2.cardsLeftBlank") ?? [] }
    static func passed(in defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }

    /// `true`: las dibuja otra vez. Con Focus a la vista la de prueba no aparece en ninguna parte, y es la única forma de ponerla.
    static func passes() async -> Bool {
        func isInSight() -> Bool { UIApplication.shared.applicationState != .background }
        guard !allows(), !isRunning, Date().timeIntervalSince(last) > 60, isInSight(), ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
        isRunning = true
        defer { (isRunning, last) = (false, Date()) }
        let event = WidgetSnapshot.Event(id: UUID(), title: "Focus", start: Date(), end: nil, kind: EventSection.reminder.rawValue, pointInTime: true)
        guard let card = try? Activity.request(attributes: DayActivityAttributes(owner: owner), content: .init(state: .init(now: event), staleDate: nil)) else { return false }
        let isDrawn = await DrawnCards.waits(for: card.id, seconds: 10, while: isInSight)
        await card.end(nil, dismissalPolicy: .immediate)
        if isDrawn { passed() }
        return isDrawn
    }

    /// Si Focus se cerró en medio de una prueba, esa tarjeta quedó puesta.
    static func clean() {
        for card in Activity<DayActivityAttributes>.activities where card.attributes.owner == owner { Task { await card.end(nil, dismissalPolicy: .immediate) } }
    }
}
