import SwiftUI

/// Un camino por abrir. `app`: la que eligió esta vez; sin ella, la de siempre.
struct RouteAsk: Equatable {
    let place: Destination
    var mode: TravelMode?
    var app: RouteApp?
}

/// Abre el camino. La primera vez, si tiene más de una app para eso, pregunta con cuál y la recuerda.
private struct RouteOpener: ViewModifier {
    @Binding var ask: RouteAsk?
    @EnvironmentObject private var store: FocusDataStore
    @State private var choosing: RouteAsk?
    @State private var lost: RouteAsk?

    func body(content: Content) -> some View {
        content
            .onChange(of: ask, initial: true) { _, next in
                guard let next else { return }
                ask = nil
                if let app = next.app ?? store.routeApp { open(next, with: app) } else { choosing = next }
            }
            .confirmationDialog("¿Con qué app quieres llegar?", isPresented: isShown($choosing), titleVisibility: .visible, presenting: choosing) { ask in
                ForEach(OutsideApps.shared.routes) { app in
                    Button(app.name) {
                        store.updateSettings { $0.routeApp = app }
                        open(ask, with: app)
                    }
                }
                Button("Cancelar", role: .cancel) {}
            } message: { _ in Text("Queda guardada. La cambias en Ajustes › Avisos.") }
            .alert("No encontré ese lugar", isPresented: isShown($lost), presenting: lost) { ask in
                Button("Abrir en Mapas") { open(ask, with: .maps) }
                Button("Cancelar", role: .cancel) {}
            } message: { ask in Text("\(ask.app?.name ?? "Esa app") necesita saber dónde queda. Escribe la dirección completa en la actividad, o búscalo en Mapas.") }
    }

    private func isShown(_ ask: Binding<RouteAsk?>) -> Binding<Bool> { Binding(get: { ask.wrappedValue != nil }, set: { if !$0 { ask.wrappedValue = nil } }) }

    private func open(_ ask: RouteAsk, with app: RouteApp) {
        Task { @MainActor in
            guard await !store.openRoute(to: ask.place, with: app, mode: ask.mode) else { return }
            lost = RouteAsk(place: ask.place, mode: ask.mode, app: app)
        }
    }
}

extension View {
    /// Al poner un camino en `ask`, se abre.
    func opensRoute(_ ask: Binding<RouteAsk?>) -> some View { modifier(RouteOpener(ask: ask)) }
}

/// Un toque abre el camino con la app elegida. Si lo deja apretado, salen todas.
struct RouteButton<Label: View>: View {
    let place: Destination
    var mode: TravelMode?
    @ViewBuilder let label: Label
    @EnvironmentObject private var store: FocusDataStore
    @State private var ask: RouteAsk?

    var body: some View {
        Button {
            HapticManager.shared.tap()
            ask = RouteAsk(place: place, mode: mode)
        } label: { label }
            .buttonStyle(.plain)
            .contextMenu {
                ForEach(OutsideApps.shared.routes) { app in
                    Button("Ir con \(app.name)") { ask = RouteAsk(place: place, mode: mode, app: app) }
                }
                Button("Copiar el lugar") { UIPasteboard.general.string = place.address ?? place.name }
            }
            .opensRoute($ask)
            .accessibilityHint(store.routeApp.map { "Abre el camino en \($0.name)" } ?? "Abre el camino")
    }
}

/// El lugar de una actividad, cuando se puede ir: se toca y abre el camino. Igual en Hoy y en Agenda.
struct PlaceLine: View {
    let event: FocusEvent, place: Destination

    var body: some View {
        RouteButton(place: place) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: "mappin").iconColumn(13).accessibilityHidden(true)
                // La flecha va pegada a la última palabra, también si el nombre ocupa dos líneas.
                (Text(event.shownPlace ?? "Cómo llegar") + Text("\u{00A0}\(Image(systemName: "arrow.up.right"))").font(.caption2.weight(.semibold)))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
            .contentShape(Around())
        }
        .accessibilityLabel("Cómo llegar a \(place.name)")
        .accessibilityIdentifier("event.route")
    }

    /// Se toca más de lo que se ve: es una línea chica, y hacia abajo no hay nada más.
    private struct Around: Shape {
        func path(in box: CGRect) -> Path { Path(CGRect(x: box.minX - 10, y: box.minY - 5, width: box.width + 30, height: max(box.height + 19, 40))) }
    }
}
