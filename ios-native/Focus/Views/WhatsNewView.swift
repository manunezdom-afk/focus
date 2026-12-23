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

    init(name: String?, connectors: [Connector] = Connector.available) {
        self.name = name
        _connectors = State(initialValue: connectors)
    }

    enum Step: Hashable { case all, one(Connector) }

    enum Message: Hashable {
        case text(String)
        case connector(Connector)
    }

    static func messages(name: String?, connectors: [Connector] = Connector.available) -> [Message] {
        [.text("\(name.map { "Hola, \($0)" } ?? "Hola"). Tengo algo nuevo para ti."),
         .text("Ahora puedes conectarme con las apps que ya usas. Así conozco mejor tus días y te ayudo con todo junto.")]
            + connectors.map(Message.connector)
            + [.text("Tú eliges cuáles. Solo leo, nunca cambio nada ahí, y puedes desconectarlas cuando quieras.")]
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
                HStack(spacing: 14) {
                    IconBadge(symbol: connector.symbol, tint: Theme.Colors.focusAccent, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.announcement(connector)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        Text(connector.summary).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                }
                .padding(14)
                .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.Colors.focusAccent.opacity(0.35), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("news.\(connector.rawValue)")
        }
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
            Button("Elegir qué conectar") { path = [.all] }
                .buttonStyle(FocusPrimaryButtonStyle())
                .accessibilityIdentifier("news.choose")
            Button { dismiss() } label: {
                Text(connections.records.isEmpty && !store.showsPhoneCalendar ? "Ahora no" : "Listo").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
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
