import SwiftUI

/// Un camino por abrir. `app`: la que eligió esta vez; sin ella, la de siempre.
struct RouteAsk: Equatable {
    /// Sin nombre, todavía no dijo a dónde.
    let place: Destination
    var mode: TravelMode?
    var app: RouteApp?
    /// La actividad que no decía dónde es: el lugar que elija queda anotado en ella.
    var event: FocusEvent?
    /// «Elegir otro lugar»: no era ese, aunque ya se sepa dónde queda.
    var isWrong = false
}

/// Lo que falta saber antes de partir: cuál es, o dónde queda.
struct WhereQuestion: Identifiable {
    let id = UUID()
    let ask: RouteAsk
    let app: RouteApp
    let found: [PlaceFinder.Found]
}

/// El camino que se pidió desde cualquier parte de la app. Lo atiende la página que está a la vista: una hoja que sale de una fila se
/// cierra si la fila se va, y toma el aspecto de su lista.
@MainActor
final class RouteDesk: ObservableObject {
    static let shared = RouteDesk()
    @Published var ask: RouteAsk?
    private var pages: [UUID] = []

    fileprivate func enter(_ page: UUID) {
        leave(page)
        pages.append(page)
    }
    fileprivate func leave(_ page: UUID) { pages.removeAll { $0 == page } }
    /// Lo pedido, si le toca a esa página.
    fileprivate func take(_ page: UUID) -> RouteAsk? {
        guard pages.last == page, let next = ask else { return nil }
        ask = nil
        return next
    }
}

/// Abre el camino. La primera vez, si tiene más de una app para eso, pregunta con cuál; y si no está claro a dónde, también.
private struct RouteOpener: ViewModifier {
    @ObservedObject private var desk = RouteDesk.shared
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = UUID()
    @State private var choosing: RouteAsk?
    @State private var question: WhereQuestion?
    @State private var lost: RouteAsk?
    /// Con mala señal el mapa se demora: se dice qué se está haciendo.
    @State private var looking: String?

    func body(content: Content) -> some View {
        content
            .onAppear {
                desk.enter(page)
                take()
            }
            .onDisappear { desk.leave(page) }
            .onChange(of: desk.ask) { _, next in if next != nil { take() } }
            .choosesRouteApp($choosing) { open($0, with: $1) }
            .sheet(item: $question) { question in
                WhereView(question: question) { answer in
                    // El iPhone no abre otra app mientras la hoja se está cerrando.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(450))
                        go(answer, question)
                    }
                }
            }
            .alert("No pude abrir \(lost?.app?.name ?? "esa app")", isPresented: isShown($lost), presenting: lost) { ask in
                if ask.app != .maps { Button("Abrir en Mapas") { open(ask, with: .maps) } }
                Button("Cerrar", role: .cancel) {}
            } message: { _ in Text("Revisa que siga instalada, o llega con otra.") }
            .overlay(alignment: .top) {
                if let looking {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Buscando \(looking)").font(Theme.Typography.subheadEmphasized).foregroundStyle(Theme.Colors.textPrimary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
                    .shadow(color: .black.opacity(0.1), radius: 18, y: 6)
                    .padding(.horizontal, Theme.Spacing.xl).padding(.top, 8)
                    .transition(.page(from: reduceMotion ? .identity : .offset(y: -10)))
                    .accessibilityIdentifier("route.looking")
                }
            }
    }

    private func take() {
        guard let next = desk.take(page) else { return }
        if let app = next.app ?? store.routeApp { open(next, with: app) } else { choosing = next }
    }

    private func open(_ ask: RouteAsk, with app: RouteApp) {
        guard !ask.place.name.isEmpty, !ask.isWrong, ask.event == nil else { return question = WhereQuestion(ask: ask, app: app, found: []) }
        Task { @MainActor in
            let slow = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.2)) { looking = ask.place.name }
            }
            let result = await store.openRoute(to: ask.place, with: app, mode: ask.mode)
            slow.cancel()
            if looking != nil { withAnimation(.easeOut(duration: 0.2)) { looking = nil } }
            switch result {
            case .opened: break
            case .which(let found): question = WhereQuestion(ask: ask, app: app, found: found)
            case .failed: lost = RouteAsk(place: ask.place, mode: ask.mode, app: app)
            }
        }
    }

    private func go(_ answer: WhereView.Answer, _ question: WhereQuestion) {
        let ask = question.ask
        switch answer {
        case .place(let found):
            // Lo de una actividad que no decía dónde es queda anotado en ella; un lugar elegido ahora mismo, sin nombre previo, no se guarda.
            let there = ask.event.map { store.note(found, on: $0) } ?? (ask.place.name.isEmpty ? Destination(found.name, address: found.address, latitude: found.latitude, longitude: found.longitude)
                                                                         : store.remember(found, as: ask.place))
            open(RouteAsk(place: there, mode: ask.mode), with: question.app)
        case .wazeOwn:
            store.useWazeOwn(ask.place)
            open(RouteAsk(place: Destination(ask.place.name), mode: ask.mode), with: .waze)
        case .words(let words):
            guard let url = question.app.url(to: Destination(words), mode: ask.mode ?? store.settings.travelMode ?? .driving) else { return lost = RouteAsk(place: ask.place, app: question.app) }
            Task { @MainActor in if await !OutsideApps.shared.open(url) { lost = RouteAsk(place: ask.place, app: question.app) } }
        }
    }
}

private func isShown<Value>(_ value: Binding<Value?>) -> Binding<Bool> { Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } }) }

/// «¿Con qué app quieres llegar?», una sola vez.
private struct RouteAppChoice: ViewModifier {
    @Binding var ask: RouteAsk?
    let then: (RouteAsk, RouteApp) -> Void
    @EnvironmentObject private var store: FocusDataStore

    func body(content: Content) -> some View {
        content.confirmationDialog("¿Con qué app quieres llegar?", isPresented: isShown($ask), titleVisibility: .visible, presenting: ask) { ask in
            ForEach(OutsideApps.shared.routes) { app in
                Button(app.name) {
                    store.updateSettings { $0.routeApp = app }
                    then(ask, app)
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in Text("Queda guardada. La cambias en Ajustes › Avisos.") }
    }
}

extension View {
    /// Atiende lo que se pide en `RouteDesk`. Va en la pantalla principal y en cada hoja que tenga un «Cómo llegar».
    func opensRoutes() -> some View { modifier(RouteOpener()) }

    fileprivate func choosesRouteApp(_ ask: Binding<RouteAsk?>, then: @escaping (RouteAsk, RouteApp) -> Void) -> some View { modifier(RouteAppChoice(ask: ask, then: then)) }
}

/// Un toque abre el camino con la app elegida. Si lo deja apretado, salen todas.
struct RouteButton<Label: View>: View {
    let place: Destination
    var mode: TravelMode?
    @ViewBuilder let label: Label
    @EnvironmentObject private var store: FocusDataStore
    /// La pregunta sale del botón que se tocó, no del medio de la pantalla.
    @State private var choosing: RouteAsk?

    var body: some View {
        Button {
            HapticManager.shared.tap()
            let ask = RouteAsk(place: place, mode: mode)
            if store.routeApp == nil { choosing = ask } else { RouteDesk.shared.ask = ask }
        } label: { label }
            .buttonStyle(.plain)
            .contextMenu {
                ForEach(OutsideApps.shared.routes) { app in
                    Button("Ir con \(app.name)") { RouteDesk.shared.ask = RouteAsk(place: place, mode: mode, app: app) }
                }
                Divider()
                Button("Elegir otro lugar") { RouteDesk.shared.ask = RouteAsk(place: place, mode: mode, isWrong: true) }
                Button("Copiar el lugar") { UIPasteboard.general.string = place.address ?? place.name }
            }
            .choosesRouteApp($choosing) { ask, app in RouteDesk.shared.ask = RouteAsk(place: ask.place, mode: ask.mode, app: app) }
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

/// «Ir con Waze», en la tarjeta de lo próximo: el lugar en azul no se notaba que se tocaba.
struct RouteLine: View {
    let place: Destination
    var mode: TravelMode?
    @EnvironmentObject private var store: FocusDataStore

    var body: some View {
        RouteButton(place: place, mode: mode) {
            Label(store.routeWords, systemImage: RouteApp.symbol).labelStyle(WholeLabel(keepsIcon: true, isClose: true))
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                .focusTapTarget()
        }
        .accessibilityLabel("\(store.routeWords) a \(place.name)")
        .accessibilityIdentifier("event.route")
    }
}

extension RouteApp {
    static let symbol = "arrow.triangle.turn.up.right.diamond"
}

extension FocusDataStore {
    /// «Ir con Waze»; antes de elegir con cuál, «Cómo llegar».
    var routeWords: String { routeApp.map { "Ir con \($0.name)" } ?? "Cómo llegar" }
}
