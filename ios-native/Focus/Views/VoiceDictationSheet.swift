import SwiftUI

/// A voice extension of the composer. Audio stays on device and the reviewed
/// text uses the same consent, submission and execution boundary as typing.
struct VoiceDictationSheet: View {
    @StateObject private var service = NovaLiveService()
    @State private var retryTask: Task<Void, Never>?
    @State private var draft = ""
    @State private var prefix = ""
    @State private var contentHeight: CGFloat = 410
    @State private var selectedDetent: PresentationDetent = .height(410)
    @State private var inputHeight: CGFloat = 48
    @State private var editing = false
    @State private var intentionalDismissal = false
    @State private var previewMode: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var initialText = ""
    var onTranscript: (String) -> Void
    var onSend: ((String) -> Void)? = nil

    private var busy: Bool {
        service.state == .listening || service.state == .processing || service.state == .requestingPermissions
    }
    private var canUseText: Bool { !busy && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(AssistantBrand.displayName).font(.subheadline.weight(.semibold))
                    Text("Voz").font(.caption.weight(.medium))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Theme.Colors.focusAccentSoft, in: Capsule())
                    Spacer(minLength: 8)
                    Button { close(discarding: true) } label: {
                        Image(systemName: "xmark").font(.body.weight(.medium)).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain).foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityLabel("Cancelar dictado").accessibilityIdentifier("voice.cancel")
                }

                HilanteLivingMark(phase: markPhase, level: service.audioLevel,
                                  size: editing ? 42 : 116, quiet: service.isPausedForSilence)
                    .frame(maxWidth: .infinity).frame(height: editing ? 46 : 148)
                    .accessibilityHidden(true)

                Text(statusTitle)
                    .font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
                    .accessibilityIdentifier("voice.status")
                    .padding(.bottom, 6)

                if !editing {
                    Text(statusDetail)
                        .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 18)
                }

                if !draft.isEmpty || !busy {
                    HilanteTextInput(text: draft, focused: editing,
                        onTextChange: { draft = $0 }, onFocusChange: { editing = $0 },
                        height: $inputHeight, placeholder: "Escribe o vuelve a dictar…", identifier: "voice.transcript",
                        isEditable: !busy, accessibilityLabel: busy ? "Transcripción en vivo" : "Editar transcripción",
                        textStyle: .body, maximumHeight: 150)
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
        .background(Theme.Colors.background)
        .onPreferenceChange(DictationHeightKey.self) { height in
            let next = min(560, max(330, ceil(height)))
            guard abs(contentHeight - next) > 1 else { return }
            contentHeight = next
            if !editing && !dynamicTypeSize.isAccessibilitySize { selectedDetent = .height(next) }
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
            draft = initialText
            #if DEBUG
            if CommandLine.arguments.contains("--ui-testing"),
               let fixture = CommandLine.arguments.first(where: { $0.hasPrefix("--voice-preview=") }) {
                previewMode = String(fixture.split(separator: "=").last ?? "review")
                await installVoicePreview(previewMode ?? "review")
                return
            }
            #endif
            await startDictation()
        }
        .onChange(of: service.transcript) { _, transcript in
            // The service clears its transcript on cancellation. It must not
            // erase the reviewed draft or a prefix after the sheet is closed.
            guard !intentionalDismissal else { return }
            draft = [prefix, transcript].filter { !$0.isEmpty }.joined(separator: " ")
        }
        .onChange(of: service.state) { old, new in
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

    @ViewBuilder private var controls: some View {
        if service.state == .listening {
            HStack(spacing: 16) {
                Text("Tú decides cuándo enviar")
                    .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { retryTask?.cancel(); retryTask = nil; service.stop() } label: {
                    Label("Listo", systemImage: "stop.fill")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 22).frame(minHeight: 48)
                        .background(Theme.Colors.focusAccentSoft, in: Capsule())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.Colors.focusAccent)
                .accessibilityLabel("Terminar dictado").accessibilityIdentifier("voice.stop")
            }
        } else if !busy {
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
                if service.state != .denied {
                    Button {
                        editing = false
                        retryTask?.cancel()
                        retryTask = Task { await startDictation() }
                    } label: {
                        Label(canUseText ? "Dictar más" : "Dictar", systemImage: "mic")
                            .font(.subheadline.weight(.medium)).frame(minHeight: 46)
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule).accessibilityIdentifier("voice.retry")
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                if canUseText {
                    Button {
                        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        intentionalDismissal = true
                        editing = false
                        stopActivity()
                        if let onSend { onSend(text) } else { onTranscript(text) }
                        dismiss()
                    } label: {
                        Label(onSend == nil ? "Usar texto" : "Enviar", systemImage: "arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 24).frame(minHeight: 48)
                            .foregroundStyle(.white).background(Theme.Colors.actionGradient, in: Capsule())
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("voice.use")
                }
            }
            if canUseText && onSend != nil {
                Button("Volver al texto") { close(discarding: false) }
                    .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("voice.review")
            }
        }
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

    private var markPhase: HilanteLivingMark.Phase {
        switch service.state {
        case .listening: return .listening
        case .processing: return .processing
        case .requestingPermissions: return .resting
        case .idle: return .resting
        case .denied, .error: return .unavailable
        }
    }

    private var statusTitle: String {
        switch service.state {
        case .listening: return service.isPausedForSilence ? "Sigue a tu ritmo" : "Te escucho"
        case .processing: return "Preparando tu texto"
        case .requestingPermissions: return "Activa tu voz"
        case .denied: return "Puedes seguir escribiendo"
        case .error: return "El dictado se interrumpió"
        case .idle: return canUseText ? "Revisa y envía" : "Tu voz, en palabras"
        }
    }

    private var statusDetail: String {
        switch service.state {
        case .listening: return service.isPausedForSilence ? "El micrófono sigue abierto. Nada se envía solo." : "Di lo que necesitas organizar."
        case .processing: return "Micrófono cerrado. Un momento…"
        case .requestingPermissions: return "El audio se transcribe en este iPhone."
        case .idle: return canUseText ? "Corrige una palabra o continúa dictando." : "El audio se transcribe en este iPhone."
        case .denied, .error: return "Tu texto sigue disponible."
        }
    }

    private var message: String? {
        if case .error(let message) = service.state { return message }
        if service.state == .denied { return "Activa Micrófono y Reconocimiento de voz para dictar. También puedes escribir aquí." }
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
