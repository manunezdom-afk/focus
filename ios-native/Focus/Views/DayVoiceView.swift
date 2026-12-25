import SwiftUI

/// Tu día, contado: el texto aparece mientras suena y al final queda lo que conviene mover, a un toque. Se abre
/// desde Hoy, desde el resumen de la mañana y, si lo pidió, al abrir Focus después del despertador.
struct DayVoiceView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var voice = DayVoice()
    @State private var briefing: DayBriefing?
    @State private var proposal: (initiative: HilanteInitiative, decision: FocusDesk.Decision)?
    @State private var isResolved = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(briefing?.lines ?? []) { line in
                        text(line).id(line.id)
                    }
                    // El aire de abajo va con los botones: al llegar a ellos quedan enteros, sobre el desvanecido.
                    if showsDecision { decision.transition(reduceMotion ? .opacity : .offset(y: 16).combined(with: .opacity)).padding(.bottom, 24).id("decision") }
                }
                .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .onChange(of: voice.line) { _, line in withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) { proxy.scrollTo(line, anchor: UnitPoint(x: 0, y: 0.35)) } }
            .onChange(of: showsDecision) { _, shows in if shows { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) { proxy.scrollTo("decision", anchor: .bottom) } } }
        }
        .background { FocusAmbientBackground(intensity: 0.5) }
        .safeAreaInset(edge: .bottom, spacing: 0) { controls }
        .navigationTitle(briefing?.isTomorrow == true ? "Tu mañana" : "Tu día")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Cerrar") { dismiss() }.accessibilityIdentifier("voice.close") } }
        .onAppear(perform: start)
        .onDisappear { voice.stop() }
        // Al salir de Focus se calla: nadie quiere seguir escuchando su agenda en otra app.
        .onChange(of: scenePhase) { _, phase in if phase == .background { voice.pause() } }
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.9), value: showsDecision)
    }

    private func start() {
        guard briefing == nil else { return }
        let made = store.dayBriefing()
        (briefing, proposal) = (made.briefing, made.proposal)
        // Con VoiceOver hablarían los dos a la vez: el texto ya está para leerlo.
        guard !voiceOver else { return }
        voice.play(made.briefing.lines.map(\.text), voice: store.settings.dayVoice)
    }

    // MARK: El texto

    private func text(_ line: DayBriefing.Line) -> some View {
        let isDone = voice.state == .finished || voice.state == .idle || line.id < voice.line, isNow = line.id == voice.line && !isDone
        var said = AttributedString(line.text)
        said.foregroundColor = isDone ? Theme.Colors.textPrimary : Theme.Colors.textTertiary
        if isNow {
            let end = said.index(said.startIndex, offsetByCharacters: min(voice.spoken, line.text.count))
            said[said.startIndex..<end].foregroundColor = Theme.Colors.textPrimary
        }
        return Text(said)
            .font(.title2.weight(.semibold)).lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            // Tocar una línea la cuenta desde ahí.
            .onTapGesture { voice.play((briefing?.lines ?? []).map(\.text), from: line.id, voice: store.settings.dayVoice) }
            .accessibilityElement()
            .accessibilityLabel(line.text)
            .accessibilityIdentifier("voice.line")
    }

    // MARK: Qué conviene mover

    private var clash: DayBriefing.Line? { briefing?.lines.first { if case .clash = $0.kind { return true } else { return false } } }

    private var showsDecision: Bool {
        guard !isResolved, let last = briefing?.lines.last, proposal != nil || clash != nil else { return false }
        return voice.state == .finished || voice.state == .idle || voice.line >= last.id
    }

    private var decision: some View {
        HStack(spacing: 10) {
            if let clash {
                Button("Verlo con Focus") {
                    dismiss()
                    nav.answer(.say("\(clash.text.replacingOccurrences(of: "Ojo: ", with: "").components(separatedBy: ". ").first ?? clash.text). ¿Cuál me conviene mover y a qué hora?"))
                }
                .buttonStyle(FocusPrimaryButtonStyle())
                .accessibilityIdentifier("voice.clash")
            } else if let proposal {
                Button(proposal.decision.action) { resolve(accepting: true) }
                    .buttonStyle(FocusPrimaryButtonStyle())
                    .accessibilityIdentifier("voice.accept")
                Button { resolve(accepting: false) } label: { Text("Ahora no").focusQuietPill(wide: false) }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityIdentifier("voice.dismiss")
            }
        }
    }

    private func resolve(accepting: Bool) {
        guard let proposal else { return }
        if store.decide(proposal.initiative, accepting: accepting), accepting { HapticManager.shared.success() }
        isResolved = true
    }

    // MARK: Los controles

    private var controls: some View {
        VStack(spacing: 14) {
            LastChangeBanner(surface: "voice")
            Button(action: toggle) {
                Image(systemName: voice.state == .speaking ? "pause.fill" : voice.state == .finished ? "arrow.counterclockwise" : "play.fill")
                    .font(.title2.weight(.semibold)).foregroundStyle(.white)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    .frame(width: 64, height: 64)
                    .background(Theme.Colors.actionGradient, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voice.state == .speaking ? "Pausar" : voice.state == .finished ? "Escuchar otra vez" : "Seguir")
            .accessibilityIdentifier("voice.toggle")
        }
        .padding(.vertical, 14).frame(maxWidth: .infinity)
        .focusBottomFade()
    }

    private func toggle() {
        switch voice.state {
        case .speaking: voice.pause()
        case .paused: voice.resume()
        case .idle, .finished: voice.play((briefing?.lines ?? []).map(\.text), voice: store.settings.dayVoice)
        }
    }
}

/// «Escuchar», al lado de la fecha en Hoy.
struct ListenChip: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "speaker.wave.2")
                // Con letra muy grande no cabe entera al lado de la fecha.
                if !typeSize.isAccessibilitySize { Text("Escuchar").lineLimit(1).fixedSize() }
            }
                .font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                .padding(.horizontal, 11).frame(minHeight: 30)
                .background(Theme.Colors.surface.opacity(0.7), in: Capsule())
                .focusTapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Escuchar mi día")
        .accessibilityIdentifier("today.listen")
    }
}

/// Qué voz cuenta el día. Tocar una la elige y dice una frase con ella.
struct DayVoiceSettings: View {
    @EnvironmentObject private var store: FocusDataStore
    @StateObject private var voice = DayVoice()
    @State private var voices: [SpanishVoice] = []

    private var chosen: SpanishVoice? { SpanishVoice.best(voices, chosen: store.settings.dayVoice, region: Locale.current.region?.identifier) }

    var body: some View {
        Form {
            Section {
                ForEach(voices) { option in
                    Button {
                        store.updateSettings { $0.dayVoice = option.id }
                        voice.play([Self.sample(name: store.personName)], voice: option.id)
                    } label: {
                        HStack {
                            Text(option.label).foregroundStyle(Theme.Colors.textPrimary)
                            Spacer(minLength: 8)
                            if option.id == chosen?.id { Image(systemName: "checkmark").foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(option.id == chosen?.id ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("voice.option")
                }
                if voices.isEmpty { Text("Este iPhone no tiene voces en español.").foregroundStyle(Theme.Colors.textSecondary) }
            } footer: {
                Text("Para una voz más natural, descarga una mejorada en Ajustes del iPhone › Accesibilidad › Contenido leído › Voces › Español. Después aparece aquí.")
            }
        }
        .scrollContentBackground(.hidden)
        .background { FocusAmbientBackground(intensity: 0.3) }
        .navigationTitle("Voz")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { voices = SpanishVoice.installed() }
        .onDisappear { voice.stop() }
    }

    static func sample(name: String?) -> String { "Hola\(name.map { ", \($0)" } ?? ""). Así te voy a contar tu día." }
}
