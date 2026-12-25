import SwiftUI

/// Lo nuevo de una actualización: una página por novedad, con un ejemplo que se mueve y se toca (`NewsScene`).
/// Sale una vez, apenas se abre Focus ya actualizado, y se puede cerrar en cualquier momento.
struct WhatsNewView: View {
    typealias Feature = WhatsNew.Feature

    enum Page: Hashable {
        case feature(Feature)
        /// Lo que no alcanzó a tener página, y lo que se corrigió.
        case more([Feature], [String])
        case connect([Connector])
    }

    enum Step: Hashable { case all, one(Connector), feature(Feature) }

    private let name: String?
    /// Se arma una vez: lo que se anuncia queda fijo mientras está abierta, aunque se conecte algo.
    @State private var pages: [Page]
    @State private var current: Page?
    /// Al abrirse sola saluda. Desde Ajustes no: ahí nadie llega recién.
    @State private var greets: Bool
    private let isRecap: Bool
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var connections = ConnectionsStore.shared
    @ObservedObject private var look = FocusLook.shared
    @State private var isOpen = false
    @State private var path: [Step] = []

    init(name: String?, seen: Int, connectors: [Connector] = []) {
        let pages = Self.pages(seen: seen, connectors: connectors)
        self.name = name
        isRecap = false
        _pages = State(initialValue: pages)
        _current = State(initialValue: pages.first)
        _greets = State(initialValue: true)
    }

    /// Para volver a ver algo que ya se contó.
    init(name: String?, again features: [Feature]) {
        self.name = name
        isRecap = true
        _pages = State(initialValue: features.map(Page.feature))
        _current = State(initialValue: features.first.map(Page.feature))
        _greets = State(initialValue: false)
    }

    static func pages(seen: Int, connectors: [Connector] = []) -> [Page] {
        let more = WhatsNew.more(since: seen), notes = WhatsNew.notes(since: seen)
        return WhatsNew.features(since: seen).map(Page.feature)
            + (more.isEmpty && notes.isEmpty ? [] : [.more(more, notes)])
            + (connectors.isEmpty ? [] : [.connect(connectors)])
    }

    private var position: Int { current.flatMap(pages.firstIndex) ?? 0 }
    /// Solo hay correcciones que contar: ocupa toda la pantalla, con las novedades anteriores a mano.
    private var isAlone: Bool { if pages.count == 1, case .more = pages.first { return true } else { return false } }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                if greets {
                    hello.transition(reduceMotion ? .opacity : .scale(scale: 1.12).combined(with: .opacity))
                } else {
                    tour.transition(reduceMotion ? .opacity : .offset(y: 40).combined(with: .opacity))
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
                case .feature: AssistantStyleView()
                }
            }
        }
        .task { await greet() }
        .onChange(of: current) { old, _ in if old != nil { HapticManager.shared.tick() } }
    }

    // MARK: El saludo

    private var hello: some View {
        VStack(spacing: 28) {
            FocusOrbits(size: 124, spread: isOpen ? 38 : 90)
                .scaleEffect(isOpen ? 1 : 0.5)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(name.map { "Hola, \($0)" } ?? "Hola").font(.largeTitle.weight(.bold)).foregroundStyle(Theme.Colors.textPrimary)
                Text("Focus se actualizó").font(.title3).foregroundStyle(Theme.Colors.textSecondary)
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
                            .scrollTransition(.interactive, axis: .horizontal) { view, phase in
                                view
                                    .scaleEffect(reduceMotion ? 1 : 1 - abs(phase.value) * 0.1)
                                    .opacity(1 - abs(phase.value) * 0.6)
                                    .rotation3DEffect(.degrees(reduceMotion ? 0 : phase.value * -14), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                            }
                            .accessibilityHidden(page != current)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .scrollDisabled(pages.count == 1)
            bottomBar.id(look.redraw)
        }
    }

    private func content(_ page: Page) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                switch page {
                case .feature(let feature):
                    stage { NewsScene(feature: feature, isActive: page == current && path.isEmpty) }
                    words(feature.title, feature.detail, id: "news.\(feature.rawValue)")
                case .more(let features, let notes):
                    if isAlone {
                        stage { NewsDeck(features: Self.latest) }
                        words("Focus se actualizó", notes.joined(separator: "\n\n"), id: "news.notes")
                    } else {
                        more(features, notes)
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
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
    }

    /// El ejemplo ocupa poco más de la mitad, y nunca menos de lo que necesita para verse entero.
    private func stage<Scene: View>(@ViewBuilder _ scene: () -> Scene) -> some View {
        scene().containerRelativeFrame(.vertical) { height, _ in min(max(height * 0.57, 280), 400) }
    }

    private func words(_ title: String, _ detail: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if position == 0, !isRecap, reduceMotion || voiceOver, !isAlone {
                Text(name.map { "Hola, \($0). Focus se actualizó." } ?? "Focus se actualizó.").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
            }
            Text(title).font(.title.weight(.bold)).foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(id)
            Text(detail).font(.body).foregroundStyle(Theme.Colors.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func more(_ features: [Feature], _ notes: [String]) -> some View {
        Text("Y además").font(.title.weight(.bold)).foregroundStyle(Theme.Colors.textPrimary)
            .padding(.top, 14)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("news.more")
        if !features.isEmpty {
            VStack(spacing: 0) {
                ForEach(features, id: \.self) { feature in
                    if feature != features.first { Divider().overlay(Theme.Colors.border.opacity(0.4)).padding(.leading, 38) }
                    if feature.place == .page {
                        Button { path = [.feature(feature)] } label: { line(feature.symbol, feature.title, opens: true) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("news.\(feature.rawValue)")
                    } else {
                        line(feature.symbol, feature.title, opens: false)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("news.\(feature.rawValue)")
                    }
                }
            }
            .padding(.horizontal, 16)
            .background(Theme.Colors.surface.opacity(0.8), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        ForEach(notes, id: \.self) { note in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true)
                Text(note).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
        }
    }

    private func line(_ symbol: String, _ title: String, opens: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent).frame(width: 24).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if opens { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary).accessibilityHidden(true) }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func connect(_ connectors: [Connector]) -> some View {
        words("Conéctame con tus apps", "Tú eliges cuáles: solo leo, nunca cambio nada ahí.", id: "news.connect").padding(.top, 14)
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
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary).accessibilityHidden(true)
                    }
                    .padding(14)
                    .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(.plain)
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

    private var topBar: some View {
        HStack(spacing: 14) {
            if pages.count > 1 {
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
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.Colors.textSecondary)
                    .frame(width: 32, height: 32).background(Theme.Colors.surfaceHigh, in: Circle())
                    .focusTapTarget(minWidth: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar las novedades")
            .accessibilityIdentifier("news.close")
        }
        .frame(maxWidth: 560)
        .padding(.leading, 20).padding(.trailing, 14).padding(.top, 10)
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
            .buttonStyle(.plain)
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
            guard let place = feature.place else { return nil }
            return ("Probar", "news.try", {
                switch place {
                case .page: path = [.feature(feature)]
                case .session: nav.openSession(fromOutside: true)
                case .lateDay: nav.openLateDay(fromOutside: true)
                case .focusTab: if feature == .errands { nav.openErrands() } else { nav.openDesk() }
                }
            })
        case .more? where isAlone:
            return ("Ver las anteriores", "news.previous", replay)
        case .connect?:
            return (connections.records.isEmpty && !store.showsPhoneCalendar ? "Ahora no" : "Listo", "news.later", { dismiss() })
        default:
            return nil
        }
    }

    private func go(to index: Int) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9)) { current = pages[index] }
    }

    /// Las últimas, con sus ejemplos: para quien ya las vio pasar.
    private static var latest: [Feature] { Array(WhatsNew.releases.flatMap(\.features).prefix(WhatsNew.limit)) }

    private func replay() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9)) {
            pages = Self.latest.map(Page.feature)
            current = pages.first
        }
    }
}

/// Ajustes › Novedades: lo que trajo cada actualización. Tocar una muestra otra vez su ejemplo.
struct NewsHistoryView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @State private var opened: WhatsNew.Feature?

    var body: some View {
        List {
            ForEach(WhatsNew.releases) { release in
                Section("Actualización \(release.build)") {
                    ForEach(release.features, id: \.self) { feature in
                        Button { opened = feature } label: {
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
        .scrollContentBackground(.hidden)
        .background { FocusAmbientBackground(intensity: 0.45) }
        .navigationTitle("Novedades")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $opened) { feature in
            WhatsNewView(name: store.personName, again: [feature]).environmentObject(nav)
        }
    }
}
