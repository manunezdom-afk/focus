import SwiftUI

/// Lo nuevo de una actualización: una página por novedad, con un ejemplo que se mueve y se toca (`NewsScene`).
/// Sale una vez, apenas se abre Focus ya actualizado, y se puede cerrar en cualquier momento. Quien se saltó
/// versiones las ve todas; tocando la cuenta elige a cuál ir.
struct WhatsNewView: View {
    typealias Feature = WhatsNew.Feature

    enum Page: Hashable {
        case feature(Feature)
        /// Lo que se corrigió: lo último, y si hay más.
        case more([String], others: Bool)
        case connect([Connector])

        var title: String {
            switch self {
            case .feature(let feature): return feature.title
            case .more: return "Y además"
            case .connect: return "Conéctame con tus apps"
            }
        }
    }

    enum Step: Hashable { case all, one(Connector), feature(Feature) }

    private let name: String?
    /// Se arma una vez: lo que se anuncia queda fijo mientras está abierta, aunque se conecte algo.
    @State private var pages: [Page]
    @State private var current: Page?
    /// Al abrirse sola saluda. Desde Ajustes no: ahí nadie llega recién.
    @State private var greets: Bool
    private let isRecap: Bool
    /// Abierta desde la página donde se prueba, «Probar» daba una vuelta para volver ahí mismo.
    private let offersTry: Bool
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var connections = ConnectionsStore.shared
    @ObservedObject private var look = FocusLook.shared
    @State private var isOpen = false
    @State private var isJumping = false
    @State private var path: [Step] = []

    init(name: String?, seen: Int, connectors: [Connector] = []) {
        let pages = Self.pages(seen: seen, connectors: connectors)
        self.name = name
        isRecap = false
        offersTry = true
        _pages = State(initialValue: pages)
        _current = State(initialValue: pages.first)
        _greets = State(initialValue: true)
    }

    /// Para volver a ver algo que ya se contó.
    init(name: String?, again features: [Feature], offersTry: Bool = true) {
        self.name = name
        self.offersTry = offersTry
        isRecap = true
        _pages = State(initialValue: features.map(Page.feature))
        _current = State(initialValue: features.first.map(Page.feature))
        _greets = State(initialValue: false)
    }

    static func pages(seen: Int, connectors: [Connector] = []) -> [Page] {
        let notes = WhatsNew.notes(since: seen)
        return WhatsNew.features(since: seen).map(Page.feature)
            + (notes.isEmpty ? [] : [.more(Array(notes.prefix(WhatsNew.mostNotes)), others: notes.count > WhatsNew.mostNotes)])
            + (connectors.isEmpty ? [] : [.connect(connectors)])
    }

    private var position: Int { current.flatMap(pages.firstIndex) ?? 0 }
    /// Solo hay correcciones que contar: ocupa toda la pantalla, con las novedades anteriores a mano.
    private var isAlone: Bool { if pages.count == 1, case .more = pages.first { return true } else { return false } }
    private var featureCount: Int { pages.filter { if case .feature = $0 { return true } else { return false } }.count }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                if greets {
                    hello.transition(.page())
                } else {
                    tour.transition(reduceMotion ? .opacity : .page(from: .offset(y: 40)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { FocusAmbientBackground().id(look.redraw) }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .all: ConnectionsView()
                case .one(let connector): ConnectorView(connector: connector)
                case .feature(.goals): GoalsView()
                case .feature(.topics): TopicsView()
                case .feature(.birthdays): BirthdaysView()
                case .feature(.modes): ModeView(start: store.mode, onTell: nav.write)
                case .feature(.look): LookView()
                case .feature(.places): PlacesView()
                case .feature(.copies): ConnectorView(connector: .calendar)
                case .feature(.school): LinkedCalendarsView()
                case .feature(.rest): HealthView()
                case .feature(.music): MusicView()
                case .feature(.routes), .feature(.waze): RoutesView()
                case .feature(.reach): ReachHelpView()
                case .feature(.alerts): AlertSettings()
                case .feature(.apps): ConnectionsView()
                case .feature(.hours): WritingSettings()
                case .feature(.portrait): AboutMeView()
                case .feature: AssistantStyleView()
                }
            }
        }
        .task { await greet() }
        .onAppear { if pages.count > 1 { UserDefaults.standard.set(true, forKey: FirstStepsStorage.tourKey) } }
        .onChange(of: current) { old, _ in if old != nil { HapticManager.shared.tick() } }
    }

    // MARK: El saludo

    private var hello: some View {
        VStack(spacing: 28) {
            FocusOrbits(size: 124, spread: isOpen ? 38 : 90)
                .scaleEffect(isOpen ? 1 : 0.5)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(name.map { "Hola, \($0)" } ?? "Hola").font(.largeTitle.weight(.semibold)).tracking(-0.8).foregroundStyle(Theme.Colors.textPrimary)
                Text("Focus se actualizó").font(.title3).foregroundStyle(Theme.Colors.textSecondary)
                if featureCount > 1 {
                    Text("\(featureCount) novedades desde la última vez").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent).padding(.top, 8)
                }
            }
            .multilineTextAlignment(.center)
            .opacity(isOpen ? 1 : 0)
            .offset(y: isOpen ? 0 : 16)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        // Quien no quiere esperar toca la pantalla.
        .onTapGesture { start() }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("news.hello")
    }

    private func greet() async {
        guard greets else { return }
        // Con VoiceOver o sin movimiento no hay nada que esperar: el saludo va escrito arriba de la primera.
        guard !reduceMotion, !voiceOver else { return greets = false }
        withAnimation(.spring(response: 0.8, dampingFraction: 0.62)) { isOpen = true }
        HapticManager.shared.tick()
        try? await Task.sleep(for: .seconds(1.7))
        start()
    }

    private func start() {
        guard greets else { return }
        withAnimation(.spring(response: 0.6, dampingFraction: 0.88)) { greets = false }
    }

    // MARK: Las páginas

    private var tour: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(pages, id: \.self) { page in
                        content(page)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .accessibilityHidden(page != current)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .scrollDisabled(pages.count == 1)
            .opacity(isJumping ? 0 : 1)
            bottomBar.id(look.redraw)
        }
    }

    private func content(_ page: Page) -> some View {
        let isStill = reduceMotion
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                switch page {
                case .feature(let feature):
                    stage { NewsScene(feature: feature, isActive: page == current && path.isEmpty) }
                    words(feature.title, feature.detail, id: "news.\(feature.rawValue)")
                case .more(let notes, let others):
                    if isAlone {
                        stage { NewsDeck(features: WhatsNew.features) }
                        words("Focus se actualizó", (notes + (others ? [Self.elsewhere] : [])).joined(separator: "\n\n"), id: "news.notes")
                    } else {
                        more(notes, others: others)
                    }
                case .connect(let connectors):
                    connect(connectors)
                }
                // Con letra muy grande no caben los dos botones abajo, y uno sobre otro cambian el alto de la barra: en
                // iOS 17 eso deja a la vista una página que no es la que toca.
                if typeSize.isAccessibilitySize, let side = side(of: page) { sideButton(side, wide: true) }
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 18)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            // Según dónde va la página, de -1 a 1: de frente es 0. Va en lo de adentro: al saltar desde la lista, el
            // `ScrollView` se quedaba con el tamaño de cuando iba pasando y la página seguía chica.
            .visualEffect { view, area in
                let away = max(-1, min(1, area.frame(in: .scrollView(axis: .horizontal)).minX / max(area.size.width, 1)))
                return view
                    .scaleEffect(isStill ? 1 : 1 - abs(away) * 0.1)
                    .opacity(1 - abs(away) * 0.6)
                    .rotation3DEffect(.degrees(isStill ? 0 : away * -14), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        // En un iPhone chico, o con la letra grande, el texto sigue por debajo del botón: se desvanece ahí, en vez de cortarse a media
        // línea. El fondo es un degradado, y por eso no se puede tapar con un color. Los últimos 18 puntos de la página van vacíos.
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 18)
            }
        }
    }

    /// El ejemplo ocupa poco más de la mitad, y nunca menos de lo que necesita para verse entero.
    private func stage<Scene: View>(@ViewBuilder _ scene: () -> Scene) -> some View {
        NewsStageHeight {
            Color.clear.frame(width: 1).containerRelativeFrame(.vertical) { height, _ in min(max(height * 0.57, 280), 400) }
            scene()
        }
    }

    private func words(_ title: String, _ detail: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if position == 0, !isRecap, reduceMotion || voiceOver, !isAlone {
                Text(name.map { "Hola, \($0). Focus se actualizó." } ?? "Focus se actualizó.").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
            }
            Text(title).font(.title.weight(.semibold)).tracking(-0.6).foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(id)
            Text(detail).font(.body).foregroundStyle(Theme.Colors.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static let elsewhere = "Lo demás está en Ajustes › Novedades."

    @ViewBuilder
    private func more(_ notes: [String], others: Bool) -> some View {
        Text("Y además").font(.title.weight(.semibold)).tracking(-0.6).foregroundStyle(Theme.Colors.textPrimary)
            .padding(.top, 14)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("news.more")
        ForEach(notes, id: \.self) { note in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true)
                Text(note).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
        }
        if others {
            Text(Self.elsewhere).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
        }
    }

    @ViewBuilder
    private func connect(_ connectors: [Connector]) -> some View {
        words("Conéctame con tus apps", "Tú eliges cuáles. No cambio nada de lo que tienes ahí.", id: "news.connect").padding(.top, 14)
        VStack(spacing: 10) {
            ForEach(connectors) { connector in
                Button { path = [.one(connector)] } label: {
                    HStack(spacing: 14) {
                        IconBadge(symbol: connector.symbol, tint: Theme.Colors.focusAccent, size: 40).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Self.announcement(connector)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                            Text(connector.summary).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        RowArrow()
                    }
                    .padding(14)
                    .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
                }
                .buttonStyle(.plain).tapsOnly()
                .accessibilityIdentifier("news.\(connector.rawValue)")
            }
        }
    }

    static func announcement(_ connector: Connector) -> String {
        switch connector {
        case .calendar: return "Ahora puedes conectar tu calendario"
        case .reminders: return "Ahora puedes conectar tus Recordatorios"
        default: return "Ahora puedes conectar \(connector.name)"
        }
    }

    // MARK: Las barras

    /// Con más páginas que estas, una raya por página ya no se distingue: va una sola, con la cuenta al lado.
    private static let dashes = 9

    private var topBar: some View {
        HStack(spacing: 14) {
            if pages.count > Self.dashes {
                progress
            } else if pages.count > 1 {
                HStack(spacing: 5) {
                    ForEach(pages.indices, id: \.self) { index in
                        Capsule().fill(Theme.Colors.textTertiary.opacity(0.28))
                            .overlay(alignment: .leading) { Capsule().fill(Theme.Colors.focusAccent).scaleEffect(x: index <= position ? 1 : 0, anchor: .leading) }
                            .clipShape(Capsule())
                            .frame(height: 4)
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: position)
                .accessibilityElement()
                .accessibilityLabel("Novedad \(position + 1) de \(pages.count)")
            } else {
                Spacer(minLength: 0)
            }
            Button(action: close) { CloseMark() }.buttonStyle(.plain).tapsOnly()
            .accessibilityLabel("Cerrar las novedades")
            .accessibilityIdentifier("news.close")
        }
        .frame(maxWidth: 560)
        .padding(.leading, 20).padding(.trailing, 14).padding(.top, 10)
    }

    private var progress: some View {
        HStack(spacing: 12) {
            FocusProgressLine(progress: Double(position + 1) / Double(pages.count))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: position)
            Menu {
                Picker("Ir a", selection: Binding(get: { position }, set: { jump(to: $0) })) {
                    ForEach(pages.indices, id: \.self) { Text(pages[$0].title).tag($0) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("\(position + 1) de \(pages.count)").monospacedDigit().contentTransition(.numericText())
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                }
                .font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize()
                .focusTapTarget(minWidth: 44)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .accessibilityLabel("Novedad \(position + 1) de \(pages.count)")
            .accessibilityHint("Elige a cuál ir")
            .accessibilityIdentifier("news.index")
        }
    }

    /// Quien cierra antes de llegar al final sabe dónde quedó el resto.
    private func close() {
        if !isRecap, position < featureCount - 1 { toast.show(.info("Las demás quedan en Ajustes › Novedades.", symbol: "sparkles")) }
        dismiss()
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize, let side = side(of: current) { sideButton(side, wide: false) }
            Button(main.title, action: main.action)
                .buttonStyle(FocusPrimaryButtonStyle())
                .accessibilityIdentifier(main.id)
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8)
    }

    private func sideButton(_ side: Choice, wide: Bool) -> some View {
        Button(action: side.action) { Text(side.title).focusQuietPill(wide: wide) }
            .buttonStyle(.plain).tapsOnly()
            .font(.headline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
            .accessibilityIdentifier(side.id)
    }

    private typealias Choice = (title: String, id: String, action: () -> Void)

    private var main: Choice {
        if pages.indices.contains(position + 1) { return ("Siguiente", "news.next", { go(to: position + 1) }) }
        if case .connect = current { return ("Elegir qué conectar", "news.choose", { path = [.all] }) }
        return ("Listo", "news.later", { dismiss() })
    }

    private func side(of page: Page?) -> Choice? {
        switch page {
        case .feature(let feature)?:
            guard offersTry, let place = feature.place else { return nil }
            return ("Probar", "news.try", {
                switch place {
                case .page: path = [.feature(feature)]
                case .session: nav.openSession(fromOutside: true)
                case .lateDay: nav.openLateDay(fromOutside: true)
                case .dayPlan: nav.openDayPlan(fromOutside: true)
                case .settings: nav.openSettings(fromOutside: true)
                case .help: nav.openHelp(feature.help)
                case .photo: nav.openPhoto()
                case .focusTab: if feature == .errands || feature == .tapped { nav.openErrands() } else { nav.openDesk() }
                }
            })
        case .more? where isAlone:
            return ("Verlas todas", "news.previous", replay)
        case .connect?:
            return (connections.records.isEmpty && !store.showsPhoneCalendar ? "Ahora no" : "Listo", "news.later", { dismiss() })
        default:
            return nil
        }
    }

    private func go(to index: Int) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9)) { current = pages[index] }
    }

    /// A una que está lejos se llega con un fundido: pasar por todas las de en medio marea.
    private func jump(to index: Int) {
        guard index != position, pages.indices.contains(index) else { return }
        guard abs(index - position) > 1 else { return go(to: index) }
        withAnimation(.easeOut(duration: 0.14)) { isJumping = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            current = pages[index]
            try? await Task.sleep(for: .milliseconds(80))
            withAnimation(.easeIn(duration: 0.22)) { isJumping = false }
        }
    }

    /// Todas otra vez, con sus ejemplos: para quien ya las vio pasar.
    private func replay() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9)) {
            pages = WhatsNew.features.map(Page.feature)
            current = pages.first
        }
    }
}

/// El alto previsto (el de lo primero que lleva) o más, si el ejemplo lo pide: en un iPhone SE más de la mitad se salían de su tarjeta,
/// que quedaba sin su borde de arriba y pegada al título. Crece con el ejemplo y no vuelve a achicarse: el texto de abajo no sube y baja.
private struct NewsStageHeight: Layout {
    struct Tallest { var width: CGFloat = 0, height: CGFloat = 0 }

    func makeCache(subviews: Subviews) -> Tallest { Tallest() }
    func updateCache(_ cache: inout Tallest, subviews: Subviews) {}

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Tallest) -> CGSize {
        let planned = subviews[0].sizeThatFits(.unspecified).height
        let scene = subviews[1].sizeThatFits(.init(width: proposal.width, height: planned))
        // Se recuerda solo lo que no cupo: lo previsto baja cuando aparece la barra de abajo. Con otro ancho, tampoco cuenta.
        let asked = scene.height > planned ? scene.height : 0
        guard let width = proposal.width else { return CGSize(width: scene.width, height: max(planned, asked)) }
        cache = Tallest(width: width, height: max(asked, width == cache.width ? cache.height : 0))
        return CGSize(width: width, height: max(planned, cache.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Tallest) {
        subviews[0].place(at: bounds.origin, proposal: .unspecified)
        subviews[1].place(at: bounds.origin, proposal: .init(bounds.size))
    }
}

/// Ajustes › Novedades: lo que trajo cada actualización. Tocar una muestra otra vez su ejemplo.
struct NewsHistoryView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager
    @State private var opened: Showing?

    private struct Showing: Identifiable {
        let features: [WhatsNew.Feature]
        var id: String { features.map(\.rawValue).joined(separator: ",") }
    }

    var body: some View {
        FocusList(glow: 0.45) {
            Section {
                Button { opened = Showing(features: WhatsNew.features) } label: {
                    HStack(spacing: 14) {
                        IconBadge(symbol: "play.fill", tint: Theme.Colors.focusAccent, size: 36).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Verlas todas, una por una").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                            Text("\(WhatsNew.features.count) ejemplos para tocar").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("history.all")
            }
            ForEach(WhatsNew.releases) { release in
                Section("Actualización \(release.build)") {
                    ForEach(release.features, id: \.self) { feature in
                        Button { opened = Showing(features: [feature]) } label: {
                            HStack(alignment: .top, spacing: 14) {
                                IconBadge(symbol: feature.symbol, tint: Theme.Colors.focusAccent, size: 36)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(feature.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                                    Text(feature.detail).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                                }
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                Image(systemName: "play.circle").foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityHint("Muestra el ejemplo")
                        .accessibilityIdentifier("history.\(feature.rawValue)")
                    }
                    if let note = release.note {
                        Text(note).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .navigationTitle("Novedades")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $opened) { showing in
            WhatsNewView(name: store.personName, again: showing.features).environmentObject(nav).environmentObject(toast)
        }
    }
}
