import SwiftUI

/// Cómo llegan los avisos: con el color de la persona y con lo próximo que tiene. Va arriba en Ajustes › Avisos.
struct AlertLookSection: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var look = FocusLook.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Cuándo se mandó el de prueba: el botón lo dice un momento.
    @State private var sent = false
    /// Lo último que se supo de este iPhone.
    private var isBlank: Bool { !CardCheck.allows() }

    var body: some View {
        Section {
            stage
                .listRowInsets(EdgeInsets())
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Así llegan tus avisos: el nombre, la hora, cuánto falta y un botón para marcarlos")
                .accessibilityIdentifier("alerts.look")
            Button(sent ? "Bloquea el iPhone: llega en unos segundos" : "Enviarme uno de prueba") { send() }
                .disabled(sent)
                .accessibilityIdentifier("alerts.look.try")
            NavigationLink { LookView() } label: { ValueRow("Color", look.palette.name) }.accessibilityIdentifier("alerts.look.color")
        } header: {
            Text("Cómo se ven")
        } footer: {
            if isBlank {
                Text("Tu iPhone dejó en blanco una tarjeta de Focus. Mientras tanto, tus avisos llegan como los de cualquier app. Suele arreglarse al reiniciar el iPhone.")
                    .accessibilityIdentifier("alerts.look.blank")
            }
        }
    }

    /// Una pantalla de bloqueo chica, con dos avisos.
    private var stage: some View {
        let now = NovaResponder.referenceNow, next = upcoming(now)
        return VStack(spacing: 10) {
            AlertCardView(title: next.title, detail: next.when, symbol: next.symbol, lines: 4) {
                Text(next.left).font(.headline).modifier(AlertCardTint()).monospacedDigit().lineLimit(1).fixedSize()
            }
            .modifier(AlertCardSurface())
            AlertCardView(title: "Regar las plantas", detail: "Ahora · " + DayActivityText.hands(now), symbol: ActivityArt.of("Regar las plantas", kind: EventSection.reminder.rawValue).symbol) {
                AlertCardPill(text: "Ya las regué").fixedSize()
            }
            .modifier(AlertCardSurface())
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .environment(\.cardPalette, look.palette)
        .padding(16)
        .background {
            LinearGradient(colors: [look.palette.accent.opacity(0.55), look.palette.second.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: look.palette)
    }

    /// Lo próximo de su agenda; sin nada por delante, un ejemplo.
    private func upcoming(_ now: Date) -> (title: String, when: String, left: String, symbol: String) {
        let next = store.events.filter { $0.startTime > now && $0.startTime.timeIntervalSince(now) < 24 * 3600 && $0.status != .done && $0.status != .cancelled }.min { $0.startTime < $1.startTime }
        let event = next ?? FocusEvent(title: "Dentista", startTime: now.addingTimeInterval(600), endTime: nil, section: .personal)
        let state = AlertCard.state(event)
        return (event.title, DayActivityText.detail(state, .upcoming, at: now), DayActivityText.besideHour(state, .upcoming, at: now) ?? DayActivityText.left(until: event.startTime, from: now),
                ActivityArt.of(event.title, kind: state.now.kind).symbol)
    }

    private func send() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { sent = true }
        HapticManager.shared.tick()
        Task {
            await AlertCards.sendSample()
            try? await Task.sleep(for: .seconds(8))
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { sent = false }
        }
    }
}
