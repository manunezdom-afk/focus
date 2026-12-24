import SwiftUI

/// Lo nuevo de una actualización, contado por Focus: sus mensajes llegan de a uno, como en la
/// conversación. Se muestra una vez y se puede cerrar en cualquier momento.
struct WhatsNewView: View {
    let name: String?
    /// Lo que se anuncia. Queda fijo mientras la hoja está abierta, aunque se conecte algo.
    @State private var connectors: [Connector]
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @ObservedObject private var connections = ConnectionsStore.shared
    @State private var shown = 0
    @State private var typing = false
    /// Mientras los mensajes llegan de a uno, la lista baja con ellos.
    @State private var follows = true
    @State private var path: [Step] = []

    init(name: String?, connectors: [Connector] = []) {
        self.name = name
        _connectors = State(initialValue: connectors)
    }

    enum Step: Hashable { case all, one(Connector), feature(Feature) }

    enum Message: Hashable {
        case text(String)
        case feature(Feature)
        case connector(Connector)
    }

    enum Feature: String, CaseIterable, Hashable {
        case leave, goals, photo, style, shortcuts

        var title: String {
            switch self {
            case .leave: return "Te digo cuándo salir"
            case .goals: return "Te ayudo con tus metas"
            case .photo: return "Mándame una foto"
            case .style: return "Elige cómo te hablo"
            case .shortcuts: return "Háblame sin buscar la app"
            }
        }

        var detail: String {
            switch self {
            case .leave: return "Si una actividad tiene lugar, calculo el viaje con el tráfico y te aviso a qué hora salir. Lo activas en Hoy."
            case .goals: return "Cada semana te propongo ratos concretos para lo que quieres lograr, y el domingo te cuento cómo te fue."
            case .photo: return "Una invitación, un horario o un calendario de pruebas: te propongo lo que tenga fecha. Es la cámara al lado del micrófono."
            case .style: return "Directo, cercano, exigente o estratégico. Y cuánto te escribo."
            case .shortcuts: return "Con Siri, con el botón de acción o desde el Centro de control."
            }
        }

        var symbol: String {
            switch self {
            case .leave: return "car"
            case .goals: return "flag"
            case .photo: return "camera"
            case .style: return "text.bubble"
            case .shortcuts: return "mic"
            }
        }

        /// La cámara y la hora de salir están en la pantalla de atrás: ahí no hay nada que abrir.
        var opensPage: Bool { self != .photo && self != .leave }
    }

    static func messages(name: String?, connectors: [Connector] = []) -> [Message] {
        var all: [Message] = [.text("\(name.map { "Hola, \($0)" } ?? "Hola"). Tengo cosas nuevas para ti.")]
        all += Feature.allCases.map(Message.feature)
        all.append(.text("Además, en la pantalla de bloqueo ves lo que estás haciendo y qué sigue, y miro el pronóstico antes de recomendarte un día."))
        guard !connectors.isEmpty else { return all }
        all.append(.text("Y puedes conectarme con las apps que ya usas. Tú eliges cuáles: solo leo, nunca cambio nada ahí."))
        return all + connectors.map(Message.connector)
    }

    private var messages: [Message] { Self.messages(name: name, connectors: connectors) }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        // Las órbitas se abren al llegar y se mueven mientras escribe.
                        FocusOrbits(size: 52, spread: typing ? 62 : 38)
                            .animation(.spring(response: 0.7, dampingFraction: 0.6), value: typing)
                            .padding(.bottom, 4)
                            .accessibilityHidden(true)
                        ForEach(Array(messages.enumerated()), id: \.offset) { index, message in
                            if index < shown { bubble(message).id(index).transition(arrival) }
                        }
                        if typing { TypingDots().transition(.opacity).id("typing") }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                }
                .contentShape(Rectangle())
                // Quien no quiere esperar toca la pantalla y ve todo.
                .simultaneousGesture(TapGesture().onEnded { finish() })
                .onChange(of: shown) { _, _ in
                    guard follows else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { proxy.scrollTo("end", anchor: .bottom) }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
            .background { FocusAmbientBackground() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .all: ConnectionsView()
                case .one(let connector): ConnectorView(connector: connector)
                case .feature(.shortcuts): ShortcutsHelpView()
                case .feature(.goals): GoalsView()
                case .feature: AssistantStyleView()
                }
            }
        }
        .task { await play() }
        // Ya eligió: al volver encuentra todo escrito, y no sigue vibrando desde otra pantalla.
        .onChange(of: path) { _, next in if !next.isEmpty { finish() } }
    }

    private var arrival: AnyTransition {
        reduceMotion ? .opacity : .offset(x: -18, y: 14).combined(with: .scale(scale: 0.9, anchor: .topLeading)).combined(with: .opacity)
    }

    @ViewBuilder
    private func bubble(_ message: Message) -> some View {
        switch message {
        case .text(let text):
            Text(text)
                .font(.body)
                .foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        case .connector(let connector):
            Button { path = [.one(connector)] } label: {
                card(connector.symbol, Self.announcement(connector), connector.summary, opens: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("news.\(connector.rawValue)")
        case .feature(let feature) where feature.opensPage:
            Button { path = [.feature(feature)] } label: {
                card(feature.symbol, feature.title, feature.detail, opens: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("news.\(feature.rawValue)")
        case .feature(let feature):
            card(feature.symbol, feature.title, feature.detail, opens: false)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("news.\(feature.rawValue)")
        }
    }

    private func card(_ symbol: String, _ title: String, _ detail: String, opens: Bool) -> some View {
        HStack(spacing: 14) {
            IconBadge(symbol: symbol, tint: Theme.Colors.focusAccent, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text(detail).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if opens { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary) }
        }
        .padding(14)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.Colors.focusAccent.opacity(opens ? 0.35 : 0.15), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    static func announcement(_ connector: Connector) -> String {
        switch connector {
        case .calendar: return "Ahora puedes conectar tu calendario"
        case .reminders: return "Ahora puedes conectar tus Recordatorios"
        default: return "Ahora puedes conectar \(connector.name)"
        }
    }

    private var actions: some View {
        VStack(spacing: 6) {
            Button(connectors.isEmpty ? "Elegir cómo me habla" : "Elegir qué conectar") { path = [connectors.isEmpty ? .feature(.style) : .all] }
                .buttonStyle(FocusPrimaryButtonStyle())
                .accessibilityIdentifier("news.choose")
            Button { dismiss() } label: {
                Text(!connectors.isEmpty && connections.records.isEmpty && !store.showsPhoneCalendar ? "Ahora no" : "Listo").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("news.later")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .background(.bar)
    }

    private func play() async {
        guard shown == 0 else { return }
        // Con VoiceOver o sin movimiento no hay nada que esperar.
        guard !reduceMotion, !voiceOver else { return finish() }
        for index in messages.indices {
            guard shown == index, !Task.isCancelled else { return }
            let isText = if case .text = messages[index] { true } else { false }
            if isText {
                withAnimation(.easeOut(duration: 0.2)) { typing = true }
                try? await Task.sleep(nanoseconds: index == 0 ? 700_000_000 : 1_000_000_000)
            } else {
                try? await Task.sleep(nanoseconds: 480_000_000)
            }
            guard shown == index, !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) { typing = false; shown = index + 1 }
            HapticManager.shared.tick()
            if isText { try? await Task.sleep(nanoseconds: 350_000_000) }
        }
    }

    private func finish() {
        guard shown < messages.count else { return }
        follows = false
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { typing = false; shown = messages.count }
    }
}

/// Focus está escribiendo.
private struct TypingDots: View {
    @State private var lit = 0
    private let beat = Timer.publish(every: 0.28, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Circle().fill(Theme.Colors.textSecondary)
                    .frame(width: 7, height: 7)
                    .opacity(index == lit ? 0.9 : 0.3)
                    .offset(y: index == lit ? -3 : 0)
            }
        }
        .animation(.easeInOut(duration: 0.24), value: lit)
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onReceive(beat) { _ in lit = (lit + 1) % 3 }
        .accessibilityHidden(true)
    }
}
