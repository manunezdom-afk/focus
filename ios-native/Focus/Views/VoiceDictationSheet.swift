import SwiftUI

/// A voice extension of the composer. Audio stays on device and the reviewed
/// text uses the same consent, submission and execution boundary as typing.
struct VoiceDictationSheet: View {
    @StateObject private var service = NovaLiveService()
    @State private var retryTask: Task<Void, Never>?
    @State private var draft: String
    @State private var prefix = ""
    /// The sheet opens straight into listening, so it starts at that layout's
    /// height. A different first value makes it resize while it is still rising.
    @State private var contentHeight: CGFloat = Self.listeningHeight
    @State private var selectedDetent: PresentationDetent = .height(Self.listeningHeight)
    /// True from the first frame until the first dictation starts or fails.
    @State private var opening = true
    @State private var inputHeight: CGFloat = 48
    @State private var editing = false
    /// «Enviar» se tocó con el micrófono abierto: se envía al recibir las últimas palabras.
    @State private var sending = false
    @State private var confirmingDiscard = false
    @State private var intentionalDismissal = false
    @State private var keptAt = Date.distantPast
    @State private var previewMode: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var initialText = ""
    var onTranscript: (String) -> Void
    var onSend: ((String) -> Void)? = nil
    /// Copia de lo que va, por si iOS cierra la app antes de terminar.
    var onProgress: ((String) -> Void)? = nil

    /// Height of the listening layout at the default text size.
    private static let listeningHeight: CGFloat = 434

    init(initialText: String = "", onTranscript: @escaping (String) -> Void, onSend: ((String) -> Void)? = nil,
         onProgress: ((String) -> Void)? = nil) {
        self.initialText = initialText
        self.onTranscript = onTranscript
        self.onSend = onSend
        self.onProgress = onProgress
        _draft = State(initialValue: initialText)
    }

    /// The microphone is on its way: the sheet has just appeared, or a
    /// permission lookup or the audio start is in flight. The layout already
    /// matches listening, so nothing moves when the microphone goes live.
    private var connecting: Bool {
        service.state == .requestingPermissions || (opening && service.state == .idle)
    }
    private var busy: Bool {
        connecting || service.state == .listening || service.state == .processing
    }
    private var hasText: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var canUseText: Bool { !busy && hasText }
    /// What was already written plus everything heard in this take.
    private var composed: String { VoiceTranscript.join(prefix, service.transcript) }
    /// One message has a maximum length. Dictation ends a little before it, so
    /// the last words still fit and the text can always be sent.
    private var isFull: Bool { draft.utf16.count >= NovaService.maximumMessageLength - 150 }
    /// Losing a sentence to a stray tap is a nuisance; losing a minute of
    /// dictation is not acceptable without asking.
    private var isLongTake: Bool {
        draft.split(whereSeparator: \.isWhitespace).count - initialText.split(whereSeparator: \.isWhitespace).count >= 12
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(AssistantBrand.displayName).font(.subheadline.weight(.semibold))
                    Text("Voz").font(.caption.weight(.medium))
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Theme.Colors.surface, in: Capsule())
                    Spacer(minLength: 8)
                    Button { if isLongTake { confirmingDiscard = true } else { close(discarding: true) } } label: {
                        Image(systemName: "xmark").font(.body.weight(.medium)).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityLabel("Cancelar dictado").accessibilityIdentifier("voice.cancel")
                    .confirmationDialog("¿Qué hago con lo que dictaste?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                        Button("Guardarlo para después") { close(discarding: false) }
                        Button("Descartarlo", role: .destructive) { close(discarding: true) }
                        Button("Seguir dictando", role: .cancel) {}
                    }
                }

                HilanteVoicePresence(mode: presenceMode, level: service.audioLevel,
                                     quiet: service.isPausedForSilence, size: editing ? 96 : 260)
                    // The light around the mark may reach past its row; it
                    // stays behind the header and never takes its touches.
                    .frame(maxWidth: .infinity).frame(height: editing ? 50 : 168)
                    .zIndex(-1)

                Text(statusTitle)
                    .font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
                    .accessibilityIdentifier("voice.status")
                    .contentTransition(.opacity)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: statusTitle)
                    .padding(.bottom, 6)

                if !editing {
                    Text(statusDetail)
                        .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 18)
                }

                // The transcript keeps its place from the first frame, so the
                // sheet does not jump taller when the first word arrives. At
                // accessibility sizes the sheet is full height and the empty
                // field would only push the controls down.
                if !draft.isEmpty || !busy || !dynamicTypeSize.isAccessibilitySize {
                    HilanteTextInput(text: draft, focused: editing,
                        onTextChange: { draft = $0 }, onFocusChange: { editing = $0 },
                        height: $inputHeight,
                        placeholder: busy ? "Tus palabras aparecerán aquí…" : "Escribe o vuelve a dictar…",
                        identifier: "voice.transcript",
                        isEditable: !busy, accessibilityLabel: busy ? "Transcripción en vivo" : "Editar transcripción",
                        textStyle: .body, maximumHeight: 150, followsEnd: busy)
                        .frame(height: inputHeight)
                        .padding(.horizontal, 15).padding(.vertical, 8)
                        .background(Theme.Colors.surface.opacity(0.8), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(alignment: .leading) {
                            Capsule().fill(Theme.Colors.focusAccent.opacity(busy ? 0.65 : 0.25))
                                .frame(width: 3).padding(.vertical, 15)
                        }
                        .padding(.bottom, 14)
                        .transaction { $0.animation = nil }
                }

                if let message {
                    Text(message).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("voice.error").padding(.bottom, 14)
                }

                if !editing { controls }
                #if DEBUG
                if previewMode != nil {
                    Text("QA · audio simulado · sin micrófono")
                        .font(.caption2.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                        .padding(.top, 12).accessibilityIdentifier("voice.qa")
                }
                #endif
            }
            .padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 24)
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(key: DictationHeightKey.self, value: geometry.size.height)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if editing {
                VStack(spacing: 0) { controls }
                    .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 6)
                    .background(Theme.Colors.background)
            }
        }
        .background { FocusAmbientBackground(intensity: 0.55) }
        .onPreferenceChange(DictationHeightKey.self) { height in
            let next = min(560, max(330, ceil(height)))
            guard abs(contentHeight - next) > 1 else { return }
            // A longer transcript or the review buttons change the height:
            // the sheet glides to its new size instead of snapping.
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) {
                contentHeight = next
                if !editing && !dynamicTypeSize.isAccessibilitySize { selectedDetent = .height(next) }
            }
        }
        .onChange(of: editing) { _, value in
            if value { selectedDetent = .large }
            else if !dynamicTypeSize.isAccessibilitySize { selectedDetent = .height(contentHeight) }
        }
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(contentHeight), .large], selection: $selectedDetent)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(30)
        .task {
            if dynamicTypeSize.isAccessibilitySize { selectedDetent = .large }
            #if DEBUG
            if CommandLine.arguments.contains("--ui-testing"),
               let fixture = CommandLine.arguments.first(where: { $0.hasPrefix("--voice-preview=") }) {
                previewMode = String(fixture.split(separator: "=").last ?? "review")
                opening = false
                await installVoicePreview(previewMode ?? "review")
                return
            }
            #endif
            await startDictation()
            opening = false
        }
        .onChange(of: service.transcript) { _, transcript in
            // The service clears its transcript on cancellation. It must not
            // erase the reviewed draft or a prefix after the sheet is closed.
            guard !intentionalDismissal else { return }
            draft = VoiceTranscript.join(prefix, transcript)
            if Date().timeIntervalSince(keptAt) > 5 { keptAt = Date(); onProgress?(draft) }
            if isFull { service.stop() }
        }
        .onChange(of: service.state) { old, new in
            // Talking for a while never touches the screen. Without this the
            // iPhone locks itself and the dictation is cut.
            UIApplication.shared.isIdleTimerDisabled = new == .listening
            if sending, new != .listening, new != .processing {
                sending = false
                // También si salió de la app justo después de tocar «Enviar»,
                // pero nunca si se arrepintió y tocó la X.
                if new == .idle, !intentionalDismissal {
                    draft = composed
                    if hasText { deliver(); return }
                }
            }
            guard scenePhase == .active else { return }
            if old == .processing && new == .idle { HapticManager.shared.tick() }
            if case .error = new { HapticManager.shared.warning() }
            if new == .denied && old != .denied { HapticManager.shared.warning() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                retryTask?.cancel(); retryTask = nil
                service.pauseForInterruption(.background)
                editing = false
                onProgress?(draft); FocusLocalStore.flush()
            }
        }
        .onDisappear {
            // A system dismissal/tab interruption preserves the draft; explicit
            // Cancel retains the composer's original text and discards this take.
            if !intentionalDismissal && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                onTranscript(draft)
            }
            stopActivity()
        }
    }

    /// The same two places in every state: on the left the microphone, on the
    /// right «Enviar». Nothing moves under the finger when a take ends.
    @ViewBuilder private var controls: some View {
        if service.state == .denied {
            Button("Abrir Ajustes del iPhone") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(.bordered).frame(minHeight: 44).accessibilityIdentifier("voice.settings")
        }
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            if busy { stopButton } else if service.state != .denied { dictateButton }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            if busy || canUseText { sendButton }
        }
        // While the microphone opens this row already holds its place, so
        // the sheet keeps one height from its first frame.
        .opacity(connecting ? 0 : 1)
        .allowsHitTesting(!connecting)
        .accessibilityHidden(connecting)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: connecting)
        if canUseText && onSend != nil {
            Button { close(discarding: false) } label: { Text("Volver al texto").focusTapTarget() }
                .font(.subheadline).frame(maxWidth: .infinity)
                .accessibilityIdentifier("voice.review")
        }
    }

    private var stopButton: some View {
        Button { retryTask?.cancel(); retryTask = nil; service.stop() } label: {
            Label("Listo", systemImage: "stop.fill")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 22).frame(minHeight: 48)
                .background(Theme.Colors.focusAccentSoft, in: Capsule())
        }
        .buttonStyle(.plain).foregroundStyle(Theme.Colors.focusAccent)
        .disabled(service.state == .processing).opacity(service.state == .processing ? 0.5 : 1)
        .accessibilityLabel("Terminar dictado").accessibilityIdentifier("voice.stop")
    }

    private var dictateButton: some View {
        Button {
            editing = false
            retryTask?.cancel()
            retryTask = Task { await startDictation() }
        } label: {
            Label(canUseText ? "Dictar más" : "Dictar", systemImage: "mic")
                .font(.subheadline.weight(.medium)).frame(minHeight: 46)
        }
        .buttonStyle(.bordered).buttonBorderShape(.capsule)
        .disabled(isFull)
        .accessibilityIdentifier("voice.retry")
    }

    private var sendButton: some View {
        Button(action: send) {
            Label(onSend == nil ? "Usar texto" : "Enviar", systemImage: "arrow.up")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 24).frame(minHeight: 48)
                .foregroundStyle(.white).background(Theme.Colors.actionFill, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!hasText || sending).opacity(!hasText || sending ? 0.45 : 1)
        .accessibilityIdentifier("voice.use")
    }

    /// With the microphone open, the last words are still on their way: close
    /// it and send when they arrive (`onChange` of the service's state).
    private func send() {
        if service.state == .listening || service.state == .processing {
            sending = true
            service.stop()
        } else {
            deliver()
        }
    }

    private func deliver() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        intentionalDismissal = true
        editing = false
        stopActivity()
        if let onSend { onSend(text) } else { onTranscript(text) }
        dismiss()
    }

    private func close(discarding: Bool) {
        let text = draft
        intentionalDismissal = true
        editing = false
        stopActivity()
        if !discarding { onTranscript(text) }
        dismiss()
    }

    private func stopActivity() {
        retryTask?.cancel(); retryTask = nil
        service.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func startDictation() async {
        prefix = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        HapticManager.shared.tick()
        #if DEBUG
        if previewMode != nil {
            await installVoicePreview("sequence", continuing: true)
            return
        }
        #endif
        await service.beginDictation()
    }

    private var presenceMode: HilanteVoicePresence.Mode {
        switch service.state {
        case .listening: return .listening
        case .processing: return .processing
        case .requestingPermissions: return .connecting
        case .idle: return connecting ? .connecting : .resting
        case .denied, .error: return .unavailable
        }
    }

    private var statusTitle: String {
        switch service.state {
        case .listening: return service.isPausedForSilence ? "Sigue a tu ritmo" : "Te escucho"
        case .processing: return sending ? "Enviando a Focus" : "Preparando tu texto"
        // "Activa tu voz" belongs to the system permission dialogs. With
        // permission already granted the microphone is simply opening.
        case .requestingPermissions: return service.isAskingPermission ? "Activa tu voz" : "Tu voz, en palabras"
        // Un error solo llega aquí si no se oyó nada: el dictado no alcanzó a
        // empezar, y decir que se interrumpió confundía.
        case .denied, .error: return "Puedes seguir escribiendo"
        case .idle: return canUseText && !connecting ? "Revisa y envía" : "Tu voz, en palabras"
        }
    }

    private var statusDetail: String {
        switch service.state {
        case .listening:
            if hasText { return "Cuando termines, toca Enviar." }
            return service.isPausedForSilence ? "El micrófono sigue abierto. Nada se envía solo." : "Di lo que necesitas organizar."
        case .processing: return "Micrófono cerrado. Un momento…"
        case .requestingPermissions: return "El audio se transcribe en este iPhone."
        case .idle: return canUseText ? "Corrige una palabra o continúa dictando." : "El audio se transcribe en este iPhone."
        case .denied, .error: return hasText ? "Tu texto sigue disponible." : "Anótalo aquí y envíalo a Focus."
        }
    }

    private var message: String? {
        if case .error(let message) = service.state { return message }
        if service.state == .denied { return "Activa Micrófono y Reconocimiento de voz para dictar. También puedes escribir aquí." }
        if isFull && !busy { return "Este mensaje ya está completo. Envíalo y dicta el resto en otro." }
        return service.notice
    }

    #if DEBUG
    /// Visible, opt-in QA only. This never opens audio hardware or calls a model.
    private func installVoicePreview(_ mode: String, continuing: Bool = false) async {
        guard CommandLine.arguments.contains("--ui-testing") else { return }
        if !continuing { prefix = initialText.trimmingCharacters(in: .whitespacesAndNewlines) }
        switch mode {
        case "denied": service.state = .denied
        case "error":
            draft = "Hoy tengo fútbol a las 21:00"
            service.state = .error("QA · Se interrumpió el audio. Revisa tu texto o vuelve a dictar.")
        case "processing":
            draft = "Hoy tengo fútbol a las 21:00"
            service.state = .processing
        case "long":
            // Hablar mucho y con pausas: el reconocedor cierra una frase en cada
            // una y el micrófono sigue abierto.
            service.beginListening(at: ProcessInfo.processInfo.systemUptime)
            for phrase in ["Mañana a las 10 tengo dentista", "Después a las 12 tengo que ir al banco", "A las 2 almuerzo con mi mamá",
                           "El jueves a las 9 de la noche partido de fútbol", "El viernes a las 9 clase de inglés",
                           "También tengo que comprar pan leche y huevos", "Y el sábado a las 8 cumpleaños de la Vale"] {
                service.receiveRecognitionUpdate(text: phrase, closesPhrase: true, isFinal: false, error: nil, generation: service.sessionGeneration)
                try? await Task.sleep(for: .milliseconds(150))
            }
        case "listening", "silence", "sequence":
            let started = ProcessInfo.processInfo.systemUptime
            service.beginListening(at: started)
            let generation = service.sessionGeneration
            let words = continuing ? ["y", "y lleva", "y lleva la pelota"] : ["Hoy", "Hoy tengo fútbol", "Hoy tengo fútbol a las 21:00"]
            let totalTicks = mode == "sequence" ? 75 : 900
            for tick in 0..<totalTicks {
                guard !Task.isCancelled, service.sessionGeneration == generation, service.state == .listening else { return }
                let quiet = mode == "silence" || (mode == "sequence" && tick >= 42)
                let signal: Float = quiet ? 0 : Float(0.16 + (sin(Double(tick) * 0.65) + 1) * 0.30)
                for _ in 0..<3 { service.receiveAudioLevel(signal, generation: generation) }
                if !quiet && [5, 18, 34].contains(tick) {
                    let index = tick == 5 ? 0 : tick == 18 ? 1 : 2
                    service.receiveRecognitionUpdate(text: words[index], isFinal: false, error: nil, generation: generation)
                }
                service.checkSilence(at: ProcessInfo.processInfo.systemUptime)
                try? await Task.sleep(for: .milliseconds(70))
            }
            guard !Task.isCancelled, service.state == .listening else { return }
            service.stop()
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, service.state == .processing else { return }
            service.receiveRecognitionUpdate(text: service.transcript, isFinal: true, error: nil, generation: generation)
        default: draft = "Hoy tengo fútbol a las 21:00"
        }
    }
    #endif
}

private struct DictationHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

// MARK: - Presencia de voz

/// One display frame of the voice presence. Every value is derived from the
/// clock and the measured microphone level, so it can be verified without
/// audio hardware or a rendered view.
struct HilanteVoiceFrame: Equatable {
    /// Organic drift of the contours, in radians of phase.
    var flow: Double = 0
    /// Rotation shared by both petals, in radians.
    var spin: Double = 0
    /// Eased microphone level, 0…1. Falls back to zero outside listening.
    var energy: Double = 0
    /// A slower follower of `energy`; the second petal answers a beat later.
    var trail: Double = 0
    /// Progress of the outgoing rings, 0…1.
    var ripple: Double = 0
    /// Level measured when each ring left the center. Silence emits none.
    var rippleLevels: [Double] = [0, 0, 0]

    static let still = HilanteVoiceFrame()
}

/// Advances the presence between display frames. Attack is quick and release
/// is slow, like the voice it follows. Motion comes from elapsed time; height
/// and light come only from the measured level, never from invented peaks.
final class HilanteVoiceClock {
    private(set) var frame = HilanteVoiceFrame()
    private var lastTime: TimeInterval?

    func advance(to time: TimeInterval, mode: HilanteVoicePresence.Mode,
                 level: Double, quiet: Bool) -> HilanteVoiceFrame {
        // A long gap (background, a paused timeline) must not jump the motion.
        let elapsed = lastTime.map { time - $0 } ?? 0
        let dt = min(max(elapsed, 0), 0.1)
        lastTime = time

        let measured = level.isFinite ? min(max(level, 0), 1) : 0
        let target = mode == .listening ? measured : 0
        let rate = target > frame.energy ? 14.0 : 5.0
        frame.energy += (target - frame.energy) * (1 - exp(-dt * rate))
        frame.trail += (frame.energy - frame.trail) * (1 - exp(-dt * 4.0))

        let flowSpeed: Double
        switch mode {
        case .listening: flowSpeed = quiet ? 0.7 : 1.15 + 2.2 * frame.energy
        case .processing: flowSpeed = 2.4
        case .connecting: flowSpeed = 1.7
        case .resting, .unavailable: flowSpeed = 0.55
        }
        frame.flow += dt * flowSpeed

        switch mode {
        case .processing: frame.spin += dt * 1.5
        case .connecting: frame.spin += dt * 0.9
        case .listening, .resting, .unavailable:
            // The mark is the same every quarter turn: settle on the nearest.
            let quarter = Double.pi / 2
            let rest = (frame.spin / quarter).rounded() * quarter
            frame.spin += (rest - frame.spin) * (1 - exp(-dt * 5.0))
        }

        if mode == .listening {
            let next = frame.ripple + dt * 0.55
            for index in 0..<frame.rippleLevels.count {
                let offset = Double(index) / Double(frame.rippleLevels.count)
                if floor(frame.ripple + offset) != floor(next + offset) {
                    frame.rippleLevels[index] = frame.energy
                }
            }
            frame.ripple = next.truncatingRemainder(dividingBy: 1)
        } else {
            let fade = exp(-dt * 4.0)
            for index in 0..<frame.rippleLevels.count { frame.rippleLevels[index] *= fade }
        }
        return frame
    }
}

/// Focus's orbital mark, alive while Hilante listens: two translucent petals
/// that breathe at rest, bloom with the voice and weave while the text is
/// prepared. With Reduce Motion it is a still mark with a status badge.
struct HilanteVoicePresence: View {
    enum Mode: Equatable { case resting, connecting, listening, processing, unavailable }

    let mode: Mode
    var level: Float = 0
    var quiet = false
    /// Side of the drawing area. The petals use under half of it; the rest
    /// leaves room for the light and the rings around them.
    var size: CGFloat = 260

    @State private var clock = HilanteVoiceClock()
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    private var animated: Bool {
        visible && scenePhase == .active && !reduceMotion && mode != .unavailable
    }

    private var badgeSymbol: String? {
        if mode == .unavailable { return "mic.slash" }
        guard !animated else { return nil }
        switch mode {
        case .listening: return "mic.fill"
        case .processing, .connecting: return "ellipsis"
        case .resting, .unavailable: return nil
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !animated)) { timeline in
            let frame = animated
                ? clock.advance(to: timeline.date.timeIntervalSinceReferenceDate, mode: mode,
                                level: Double(level), quiet: quiet)
                : HilanteVoiceFrame.still
            let dark = colorScheme == .dark
            let live = animated
            Canvas { context, canvasSize in
                HilanteVoiceRenderer.draw(frame, live: live, listening: mode == .listening,
                                          dark: dark, in: &context, size: canvasSize)
            }
        }
        .frame(width: size, height: size)
        .saturation(mode == .unavailable ? 0.25 : 1)
        .opacity(mode == .unavailable ? 0.7 : 1)
        .overlay {
            if let badgeSymbol {
                Image(systemName: badgeSymbol)
                    .font(.system(size: max(size * 0.075, 9), weight: .semibold))
                    .foregroundStyle(Theme.Colors.focusAccent)
                    .padding(size * 0.035)
                    .background(Theme.Colors.background, in: Circle())
                    .offset(x: size * 0.2, y: size * 0.17)
            }
        }
        .allowsHitTesting(false)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityHidden(true)
    }
}

/// Draws one frame. Geometry is expressed in units of the petal radius so the
/// same mark works at the full size and beside the keyboard.
enum HilanteVoiceRenderer {
    /// Radius of a rounded-diamond contour (a superellipse) at `theta`.
    static func contourRadius(theta: Double, halfWidth: Double, halfHeight: Double,
                              exponent: Double) -> Double {
        let horizontal = pow(abs(cos(theta)) / halfWidth, exponent)
        let vertical = pow(abs(sin(theta)) / halfHeight, exponent)
        return pow(horizontal + vertical, -1 / exponent)
    }

    static func contour(center: CGPoint, radius: Double, halfWidth: Double, halfHeight: Double,
                        exponent: Double, rotation: Double, wobble: Double,
                        flow: Double, seed: Double) -> Path {
        var path = Path()
        let count = 96
        let cosR = cos(rotation)
        let sinR = sin(rotation)
        for index in 0..<count {
            let theta = Double(index) / Double(count) * 2 * Double.pi
            let base = contourRadius(theta: theta, halfWidth: halfWidth,
                                     halfHeight: halfHeight, exponent: exponent)
            let slow = sin(3 * theta + flow + seed) * 0.55
            let fine = sin(5 * theta - flow * 1.6 + seed * 2.1) * 0.3
            let wide = sin(2 * theta + flow * 0.7 + seed * 0.6) * 0.35
            let r = base * (1 + wobble * (slow + fine + wide))
            let x = r * cos(theta)
            let y = r * sin(theta)
            let px = Double(center.x) + (x * cosR - y * sinR) * radius
            let py = Double(center.y) + (x * sinR + y * cosR) * radius
            let point = CGPoint(x: px, y: py)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    static func draw(_ frame: HilanteVoiceFrame, live: Bool, listening: Bool, dark: Bool,
                     in context: inout GraphicsContext, size: CGSize) {
        let side = Double(min(size.width, size.height))
        guard side > 0 else { return }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        // Petals reach about 0.75 units and the light 1.7: it fades out
        // before the edge of the drawing area instead of being cut by it.
        let unit = side * 0.3

        // Light around the mark. It grows only with the measured voice.
        let auraRadius = unit * (1.0 + 0.32 * frame.energy)
        let auraStrength = (dark ? 0.55 : 0.42) * (live ? 0.7 + 0.3 * frame.energy : 0.45)
        let auraColors: [Color] = dark
            ? [Color(red: 0.125, green: 0.239, blue: 0.533), Color(red: 0.322, green: 0.227, blue: 0.627)]
            : [Color(red: 0.588, green: 0.706, blue: 1.0), Color(red: 0.745, green: 0.667, blue: 1.0)]
        for index in 0..<auraColors.count {
            let angle = frame.flow * 0.35 + Double(index) * Double.pi
            let lean: Double = index == 0 ? -1 : 1
            let cx = Double(center.x) + cos(angle) * unit * 0.14 + lean * unit * 0.22
            let cy = Double(center.y) + sin(angle) * unit * 0.14 + lean * unit * 0.18
            let auraCenter = CGPoint(x: cx, y: cy)
            let rect = CGRect(x: cx - auraRadius, y: cy - auraRadius,
                              width: auraRadius * 2, height: auraRadius * 2)
            let gradient = Gradient(colors: [auraColors[index].opacity(auraStrength),
                                             auraColors[index].opacity(0)])
            context.fill(Path(ellipseIn: rect),
                         with: .radialGradient(gradient, center: auraCenter,
                                               startRadius: 0, endRadius: CGFloat(auraRadius)))
        }

        // Rings that leave the center carry the level heard at that moment.
        if listening && live {
            let ringColor = dark ? Color(red: 0.655, green: 0.733, blue: 1.0)
                                 : Color(red: 0.208, green: 0.329, blue: 0.8)
            for index in 0..<frame.rippleLevels.count {
                let heard = frame.rippleLevels[index]
                guard heard > 0.02 else { continue }
                let offset = Double(index) / Double(frame.rippleLevels.count)
                let progress = (frame.ripple + offset).truncatingRemainder(dividingBy: 1)
                let ring = contour(center: center, radius: unit * (0.9 + progress * 0.55),
                                   halfWidth: 0.62, halfHeight: 0.62, exponent: 1.7,
                                   rotation: frame.spin, wobble: 0, flow: 0, seed: 0)
                let alpha = (1 - progress) * (dark ? 0.5 : 0.4) * heard
                context.stroke(ring, with: .color(ringColor.opacity(alpha)), lineWidth: 1.5)
            }
        }

        // Two petals crossed at a right angle: the Focus mark.
        let sway = live ? sin(frame.flow * 0.6) * 0.10 : 0
        let breath = live ? sin(frame.flow * 1.1) * 0.018 : 0
        let stops: [Color] = dark
            ? [Color(red: 0.886, green: 0.925, blue: 1.0), Color(red: 0.525, green: 0.627, blue: 1.0),
               Color(red: 0.655, green: 0.482, blue: 0.961)]
            : [Color(red: 0.525, green: 0.651, blue: 1.0), Color(red: 0.239, green: 0.357, blue: 0.839),
               Color(red: 0.541, green: 0.333, blue: 0.816)]
        let gradient = Gradient(stops: [.init(color: stops[0], location: 0.05),
                                        .init(color: stops[1], location: 0.5),
                                        .init(color: stops[2], location: 0.95)])
        let gradientStart = CGPoint(x: Double(center.x) - unit * 0.6, y: Double(center.y) - unit * 0.76)
        let gradientEnd = CGPoint(x: Double(center.x) + unit * 0.6, y: Double(center.y) + unit * 0.76)
        let glow = dark ? Color(red: 0.549, green: 0.588, blue: 1.0).opacity(0.55)
                        : Color(red: 0.275, green: 0.353, blue: 0.824).opacity(0.30)
        let rim = Color.white.opacity(dark ? 0.35 : 0.55)

        for index in 0..<2 {
            let grow = index == 0 ? frame.energy : frame.trail
            let rotation = index == 0 ? frame.spin + sway : frame.spin + Double.pi / 2 - sway
            let seed = index == 0 ? 0.0 : 1.9
            let wobble = (live ? 0.012 : 0) + 0.05 * grow
            let scale = (0.90 + (index == 0 ? breath : -breath)) * (1 + 0.08 * grow)
            let outer = contour(center: center, radius: unit * scale,
                                halfWidth: 0.44, halfHeight: 0.72 * (1 + 0.16 * grow), exponent: 1.6,
                                rotation: rotation, wobble: wobble, flow: frame.flow, seed: seed)
            let inner = contour(center: center, radius: unit * scale,
                                halfWidth: 0.375, halfHeight: 0.47 * (1 + 0.04 * grow), exponent: 1.42,
                                rotation: rotation, wobble: wobble * 0.6,
                                flow: frame.flow + 0.8, seed: seed + 0.7)
            var band = outer
            band.addPath(inner)

            var layer = context
            layer.opacity = live ? 0.72 + 0.2 * grow : 0.62
            layer.addFilter(.shadow(color: glow, radius: CGFloat(unit * (0.08 + 0.14 * grow))))
            layer.fill(band, with: .linearGradient(gradient, startPoint: gradientStart, endPoint: gradientEnd),
                       style: FillStyle(eoFill: true))
            context.stroke(outer, with: .color(rim), lineWidth: 0.8)
        }
    }
}
