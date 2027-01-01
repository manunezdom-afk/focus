import SwiftUI

// Las apps con que trabaja Focus, cada una con su página: qué se gana, cómo se usa paso por paso y, ahí mismo, el botón para hacerlo.
// Estaban repartidas por la app y no se entendía cómo empezar (pedido del dueño, 31-12-2026).

// MARK: - Piezas comunes

/// Lo primero de una página: qué se gana, en una frase, y una línea más.
struct HowToHeader: View {
    let symbol: String, title: String, detail: String

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                IconBadge(symbol: symbol, tint: Theme.Colors.focusAccent, size: 52).accessibilityHidden(true)
                Text(title).font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(detail).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 6)
        }
    }
}

/// Un paso con su número y, si lo tiene, su botón: al lado si cabe y, si no, debajo de sus palabras.
struct HowToStep<Action: View>: View {
    let number: Int, text: String
    private let action: Action?

    init(_ number: Int, _ text: String, @ViewBuilder action: () -> Action) { (self.number, self.text, self.action) = (number, text, action()) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.Colors.focusAccent)
                .accessibilityHidden(true)
            if let action {
                // El botón de pegar del sistema se da por base su borde de arriba, y dejaba el número colgado sobre las palabras.
                BesideOrAbove { words; action.alignmentGuide(.firstTextBaseline) { $0[.bottom] } }
            } else {
                words
            }
        }
    }

    private var words: some View {
        Text(text).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary).fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("Paso \(number). \(text)")
    }
}

extension HowToStep where Action == EmptyView {
    init(_ number: Int, _ text: String) { (self.number, self.text, self.action) = (number, text, nil) }
}

/// Varios seguidos.
struct HowToSteps: View {
    let steps: [String]

    var body: some View { ForEach(Array(steps.enumerated()), id: \.offset) { HowToStep($0.offset + 1, $0.element) } }
}

/// «Ver un ejemplo»: el mismo de Novedades, que se mueve y se toca. Va con `example(_:isShown:)` en la página: abierto desde la fila,
/// tomaría el aspecto de la lista.
struct ExampleRow: View {
    @Binding var isShown: Bool

    var body: some View {
        Button("Ver un ejemplo", systemImage: "play.circle") { isShown = true }.accessibilityIdentifier("howto.example")
    }
}

extension View {
    func example(_ feature: WhatsNew.Feature, isShown: Binding<Bool>) -> some View { modifier(ExampleSheet(feature: feature, isShown: isShown)) }
}

private struct ExampleSheet: ViewModifier {
    let feature: WhatsNew.Feature
    @Binding var isShown: Bool
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isShown) {
            WhatsNewView(name: store.personName, again: [feature], offersTry: false).environmentObject(nav).environmentObject(toast)
        }
    }
}

// MARK: - Tu música

/// Elegir la lista que se abre al concentrarse. Se llega desde Ajustes, desde Conexiones y desde la hoja de una sesión.
struct MusicView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    /// Desde la hoja de una sesión basta con volver para empezar.
    var isInSession = false
    @State private var app = MusicApp.usual { OutsideApps.shared.has($0) }
    /// Lo que pegó no era un enlace de música.
    @State private var isNotMusic = false
    @State private var showsExample = false

    var body: some View {
        FocusList {
            HowToHeader(symbol: "music.note", title: "Tu lista se abre sola cuando te concentras",
                        detail: "La eliges una vez. Al empezar una sesión de foco, Focus abre tu app de música en esa lista.")
            if let list = store.settings.focusMusic {
                chosen(list)
                use(list)
                choosing(isAnother: true)
            } else {
                choosing(isAnother: false)
            }
            if !isInSession { Section { ExampleRow(isShown: $showsExample) } }
        }
        .navigationTitle("Tu música")
        .navigationBarTitleDisplayMode(.inline)
        .example(.music, isShown: $showsExample)
    }

    private func chosen(_ list: FocusMusic) -> some View {
        Section {
            Label { Text(list.name).accessibilityIdentifier("music.list") } icon: { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                .foregroundStyle(Theme.Colors.focusAccent)
            Toggle("Abrirla al empezar", isOn: Binding(get: { list.opensAtStart }, set: { opens in store.updateSettings { $0.focusMusic?.waits = opens ? nil : true } }))
                .accessibilityIdentifier("music.opens")
            Button("Abrirla ahora") { Task { await OutsideApps.shared.open(list.url) } }.accessibilityIdentifier("music.open")
            Button("Quitarla", role: .destructive) { store.updateSettings { $0.focusMusic = nil } }.accessibilityIdentifier("music.remove")
        }
    }

    private func use(_ list: FocusMusic) -> some View {
        Section("Cómo se usa") {
            HowToSteps(steps: [isInSession ? "Vuelve atrás y toca «Empezar»." : "Empieza una sesión de foco. También está en Hoy, en el «+».",
                               list.opensAtStart ? "Tu lista se abre sola en \(list.service)." : "Toca la nota musical de la sesión: tu lista se abre en \(list.service).",
                               "Vuelve a Focus cuando quieras: el tiempo sigue corriendo."])
            if !isInSession {
                Button("Empezar una sesión de foco") { nav.openSession(fromOutside: true) }
                    .buttonStyle(FocusPrimaryButtonStyle())
                    .padding(.vertical, 6)
                    .accessibilityIdentifier("music.session")
            }
        }
    }

    /// Los pasos, con el botón de cada uno al lado.
    private func choosing(isAnother: Bool) -> some View {
        Section {
            ChoiceRow("La escucho en", MusicApp.allCases, selection: $app) { $0.name }.accessibilityIdentifier("music.app")
            ForEach(Array(app.steps.enumerated()), id: \.offset) { index, step in
                switch index {
                case 0 where app.scheme.map(OutsideApps.shared.has) ?? true:
                    HowToStep(1, step) {
                        Button("Abrir \(app.name)") { if let link = app.link { Task { await OutsideApps.shared.open(link) } } }
                            .buttonStyle(.borderless).font(.subheadline.weight(.semibold)).accessibilityIdentifier("music.app.open")
                    }
                case app.steps.count - 1:
                    HowToStep(index + 1, step) { PasteLinkButton(use: keep) }
                default: HowToStep(index + 1, step)
                }
            }
            if isNotMusic {
                Label {
                    Text("Ahí no hay un enlace de música. Cópialo desde \(app.name) y vuelve a pegarlo.")
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("music.problem")
                } icon: { Image(systemName: "exclamationmark.triangle").accessibilityHidden(true) }
                .font(.subheadline).foregroundStyle(Theme.Colors.warning)
            }
        } header: {
            Text(isAnother ? "Cambiarla por otra" : "Elige tu lista")
        } footer: {
            if !isAnother { Text("También sirven Deezer, SoundCloud, TIDAL y Amazon Music. El enlace queda en este iPhone.") }
        }
    }

    private func keep(_ pasted: String?) {
        guard let music = pasted.flatMap(FocusMusic.init) else {
            isNotMusic = true
            return HapticManager.shared.warning()
        }
        isNotMusic = false
        store.updateSettings { $0.focusMusic = music }
        HapticManager.shared.success()
    }
}

// MARK: - Cómo llegar

/// Waze, Google Maps y las demás: dónde aparece «Cómo llegar» y con cuál se abre.
struct RoutesView: View {
    @EnvironmentObject private var store: FocusDataStore
    @State private var showsExample = false
    private var routes: [RouteApp] { OutsideApps.shared.routes }

    var body: some View {
        let app = store.routeApp
        FocusList {
            HowToHeader(symbol: "map", title: "Llega con \(app?.name ?? "tu app de siempre")",
                        detail: app == .waze ? "Focus abre Waze y parte a navegar, con el destino ya puesto." : "Focus abre \(app?.name ?? "Waze, Google Maps o la que uses") con el destino ya puesto.")
            Section {
                // Con Mapas sola no hay nada que elegir.
                if routes.count > 1 {
                    ChoiceRow("Abrir el camino en", [nil] + routes.map(Optional.some), selection: Binding(
                        get: { store.routeApp },
                        set: { app in store.updateSettings { $0.routeApp = app } }
                    )) { $0?.name ?? "Preguntarme" }
                    .accessibilityIdentifier("routes.app")
                } else {
                    ValueRow("Se abre en", RouteApp.maps.name).accessibilityIdentifier("routes.app")
                }
            } footer: {
                if routes.count == 1 { Text("Si instalas Waze, Google Maps, Uber o Moovit, aquí eliges cuál.") }
            }
            Section {
                // Sirve para usarlo y para probarlo.
                Button("Ir a un lugar ahora") { RouteDesk.shared.ask = RouteAsk(place: Destination("")) }
                    .accessibilityIdentifier("routes.go")
                NavigationLink { PlacesView() } label: { SettingsLabel("Tus lugares", "Tu casa, tu trabajo y los que elijas") }
                    .accessibilityIdentifier("routes.places")
            }
            Section("Cómo se usa") {
                HowToSteps(steps: ["Ponle un lugar a tu actividad: «Ensayo en el Teatro Municipal mañana a las 10».",
                                   "Cuando sea hora de partir, toca «\(store.routeWords)» en Hoy o el botón de su aviso.",
                                   "Si hay varios con ese nombre, eliges cuál una sola vez.",
                                   "O escríbeme «llévame a la casa», «a la farmacia más cercana» o «abre \((app ?? .waze).name)»."])
            }
            Section { ExampleRow(isShown: $showsExample) }
        }
        .navigationTitle("Cómo llegar")
        .navigationBarTitleDisplayMode(.inline)
        .example(.waze, isShown: $showsExample)
        .opensRoutes()
    }
}

// MARK: - Llamar y escribir

/// WhatsApp, el teléfono y FaceTime: dónde aparece el botón y qué hace.
struct ReachHelpView: View {
    @State private var showsExample = false

    var body: some View {
        FocusList {
            HowToHeader(symbol: "phone", title: "Llama y escribe con un toque", detail: "Focus abre el teléfono, FaceTime, WhatsApp o Mensajes con esa persona.")
            Section {
                HowToSteps(steps: ["En algo como «Llamar a Ana», toca el teléfono.", "La primera vez eliges su número. Queda guardado en este iPhone.",
                                   "O escríbeme: «llama a mi mamá», «avísale a Paula que no voy»."])
            } header: {
                Text("Cómo se usa")
            } footer: {
                Text("En WhatsApp dejo el mensaje escrito y lo mandas tú. No puedo leer tus conversaciones.")
            }
            Section { ExampleRow(isShown: $showsExample) }
        }
        .navigationTitle("Llamar y escribir")
        .navigationBarTitleDisplayMode(.inline)
        .example(.reach, isShown: $showsExample)
    }
}
