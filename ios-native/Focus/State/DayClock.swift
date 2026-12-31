import Combine
import SwiftUI

/// Qué día es hoy, para lo que la pantalla deja puesto: el día elegido en la agenda, los grupos de Tareas, el «Hoy» de la
/// conversación. El iPhone no cierra Focus en la noche, lo deja en pausa: al volver en la mañana, todo eso seguía en ayer.
@MainActor
final class DayClock: ObservableObject {
    static let shared: DayClock = {
        let clock = DayClock()
        clock.watch()
        return clock
    }()

    @Published private(set) var today: Date
    var tomorrow: Date { Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400) }
    /// Cambió con Focus en la mano, a medianoche: el día que la persona está mirando no se le mueve.
    private(set) var changedInHand = false
    private var news: Set<AnyCancellable> = []

    init(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) { today = calendar.startOfDay(for: now) }

    func turn(now: Date = NovaResponder.referenceNow, inHand: Bool = false, calendar: Calendar = .current) {
        let day = calendar.startOfDay(for: now)
        guard day != today else { return }
        changedInHand = inHand
        // Al volver no se anima: es otro día, no algo que cambió recién.
        if inHand { today = day } else { withoutAnimation { today = day } }
    }

    /// El día que muestra la agenda después del cambio. Al volver otro día se parte en hoy.
    func day(showing shown: Date, whenTodayWas before: Date, calendar: Calendar = .current) -> Date {
        changedInHand && !calendar.isDate(shown, inSameDayAs: before) ? shown : today
    }

    private func watch() {
        let center = NotificationCenter.default
        #if DEBUG
        center.publisher(for: UIApplication.didEnterBackgroundNotification).sink { _ in NovaResponder.testDelay = 0 }.store(in: &news)
        #endif
        center.publisher(for: UIApplication.willEnterForegroundNotification)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.turn() } }
            .store(in: &news)
        center.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.turn(inHand: UIApplication.shared.applicationState == .active) } }
            .store(in: &news)
    }
}

/// Focus se está abriendo de nuevo: lo que se puso al día se ve puesto desde el primer dibujo.
enum Returning {
    /// Lo miran las transiciones con su propia animación (`.page()`, `Turning`), que no hacen caso de `disablesAnimations`.
    nonisolated(unsafe) fileprivate(set) static var isOn = false
}

/// Cambia lo que se ve al volver sin animarlo. La lista de iOS mide sus filas un momento después y las acomoda
/// deslizándolas: eso también queda quieto mientras la app se abre.
@MainActor private func withoutAnimation(_ change: () -> Void) {
    var still = Transaction()
    still.disablesAnimations = true
    UIView.setAnimationsEnabled(false)
    Returning.isOn = true
    withTransaction(still, change)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
        UIView.setAnimationsEnabled(true)
        Returning.isOn = false
    }
}

extension View {
    /// Al volver a Focus, antes de que se dibuje. `scenePhase` avisa recién cuando la app terminó de abrirse: en la mañana
    /// Hoy se abría con el día anterior y después el de hoy aparecía encima.
    func onReturn(perform change: @escaping @MainActor () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in withoutAnimation(change) }
    }
}

/// Un día nuevo parte arriba, en el saludo o el título: quien había bajado en la noche abría Focus en la mitad de la lista.
/// Al volver el mismo día, o si cambió con Focus en la mano, cada lista queda donde la dejó.
private struct NewDayOnTop<ID: Hashable>: ViewModifier {
    @ObservedObject private var clock = DayClock.shared
    let top: ID, proxy: ScrollViewProxy

    func body(content: Content) -> some View {
        content.onChange(of: clock.today) { _, _ in
            guard !clock.changedInHand else { return }
            goUp()
            // Lo del día nuevo todavía no tiene su tamaño: se repite ya medido.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                goUp()
            }
        }
    }

    /// Anclado abajo, lo primero de la lista queda en su lugar de siempre, con el aire que lleva encima.
    private func goUp() { proxy.scrollTo(top, anchor: .bottom) }
}

extension View {
    func startsNewDays(at top: some Hashable, in proxy: ScrollViewProxy) -> some View { modifier(NewDayOnTop(top: top, proxy: proxy)) }
}

extension Calendar {
    /// Cuántos días hay de una fecha a otra, sin mirar la hora. Contar días de 24 horas fallaba donde la hora cambia a
    /// medianoche, como en Chile: ese domingo parte a la 1, y el lunes quedaba a «0 días», o sea, «hoy».
    func days(from start: Date, to end: Date) -> Int {
        Int((startOfDay(for: end).timeIntervalSince(startOfDay(for: start)) / 86_400).rounded())
    }
}

extension Sequence {
    /// Lo primero que da con algo. `lazy.compactMap { … }.first` hace la cuenta dos veces: una para encontrarlo y otra para entregarlo.
    func firstFound<Found>(_ find: (Element) -> Found?) -> Found? {
        for one in self { if let found = find(one) { return found } }
        return nil
    }
}
