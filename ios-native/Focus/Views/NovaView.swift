import SwiftUI

/// El historial explica las acciones; la captura se comparte con Hoy.
struct NovaView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @Environment(\.focusSignIn) private var focusSignIn
    @State private var draft = ""

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        #if DEBUG
                        HilanteQABadge()
                        #endif
                        if store.novaMessages.isEmpty { introduction }
                        ForEach(store.novaMessages) { message in
                            NovaConversationEntry(message: message).id(message.id)
                        }
                        NovaFeedbackView(showLatestReply: false)
                        if store.asksAboutCalendarUse && !store.isNovaTyping { CalendarUseQuestion() }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: store.novaMessages.count) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
                .onChange(of: store.isNovaTyping) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    NovaCaptureField(text: $draft, identifier: "nova", placeholder: "¿Qué tienes en mente?") {}
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 8)
                        .background(Theme.Colors.background.opacity(0.96))
                }
            }
            .background { FocusAmbientBackground() }
            .navigationTitle(AssistantBrand.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { nav.openSettings() } label: {
                        Image(systemName: "gearshape").foregroundStyle(Theme.Colors.textSecondary)
                    }.accessibilityLabel("Ajustes")
                }
            }
            .onAppear(perform: consumePrompt)
            .onChange(of: nav.pendingNovaPrompt) { _, _ in consumePrompt() }
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 12) {
                HilanteLivingMark(phase: .resting, size: 64)
                    .padding(.bottom, 4)
                Text("Dale un lugar\na lo que tienes en mente.")
                .foregroundStyle(Theme.Colors.textPrimary)
                .font(.title.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                Text("Escribe o dicta. Puedes revisar cada propuesta antes de aplicarla.")
                    .font(.body).foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Las frases sugeridas son para el asistente: sin cuenta llevarían
            // a un mensaje que no se puede enviar, así que su lugar lo ocupa
            // la invitación a crearla.
            if store.syncCredentials == nil {
                accountInvitation
            } else {
                VStack(spacing: 0) {
                    intentionCard("Guardar un pendiente", example: "Estudiar economía mañana",
                                  icon: "checkmark.circle", prompt: "Tengo que estudiar economía mañana")
                    Divider().padding(.leading, 48)
                    intentionCard("Agendar una actividad", example: "Fútbol mañana a las 8 de la noche",
                                  icon: "calendar.badge.plus", prompt: FocusExamples.prompts[0])
                    Divider().padding(.leading, 48)
                    intentionCard("Ordenar lo que sigue", example: "Empezar por lo importante",
                                  icon: "line.3.horizontal.decrease", prompt: "Ordena mis pendientes")
                }
            }
        }.padding(.top, 4)
    }

    /// Quien entró sin cuenta ve aquí, antes de escribir, qué falta y cómo
    /// resolverlo: no se entera por un mensaje de error.
    private var accountInvitation: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("La conversación necesita tu cuenta", systemImage: "person.crop.circle.badge.plus")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
            Text("Es gratis y entras con un código que llega a tu correo. Mientras tanto puedes crear tareas y eventos a mano en Hoy, Pendientes y Agenda.")
                .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Crear cuenta o iniciar sesión") { focusSignIn() }
                .buttonStyle(FocusPrimaryButtonStyle())
                .accessibilityIdentifier("nova.signIn")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Colors.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nova.accountInvitation")
    }

    private func intentionCard(_ title: String, example: String, icon: String, prompt: String) -> some View {
        Button { draft = prompt } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.Colors.focusAccent)
                    .frame(width: 36, height: 36)
                    .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    Text(example).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up.left")
                    .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Completa el borrador para que puedas revisarlo y enviarlo")
    }

    private func consumePrompt() {
        guard let text = nav.pendingNovaPrompt else { return }
        draft = text
        nav.pendingNovaPrompt = nil
    }
}

private struct NovaConversationEntry: View {
    let message: NovaMessage
    @Environment(\.openURL) private var openURL

    var body: some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 28)
                Text(message.content).font(.body).foregroundStyle(Theme.Colors.textPrimary)
                    .textSelection(.enabled)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 20))
                    .accessibilityLabel("Tú: \(message.content)")
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                HilanteLivingMark(phase: message.actionLabels.isEmpty ? .resting : .ready, size: 28)
                VStack(alignment: .leading, spacing: 12) {
                    if !message.actionLabels.isEmpty {
                        NovaSavedActionsView(labels: message.actionLabels)
                    }
                    // Lo que ya dice el recibo no se repite debajo.
                    if message.actionLabels != [message.content] { HilanteText(content: message.textBesideReceipt) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(AssistantBrand.displayName)
            // Pulsación larga: copiar o reportar la respuesta (guía 1.2).
            .contextMenu {
                Button("Copiar", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = message.content
                }
                Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                    openURL(HilanteReport.mailURL(for: message.content))
                }
            }
            .accessibilityAction(named: HilanteReport.actionTitle) {
                openURL(HilanteReport.mailURL(for: message.content))
            }
            .accessibilityIdentifier("nova.reply")
        }
    }
}

private struct NovaSavedActionsView: View {
    var labels: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(labels.count == 1 ? "Guardado en este iPhone" : "Guardados en este iPhone")
                .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            ForEach(Array(labels.enumerated()), id: \.offset) { _, label in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.Colors.success).accessibilityHidden(true)
                    Text(label).fontWeight(.medium).foregroundStyle(Theme.Colors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.font(.subheadline)
            }
        }
        .padding(12)
        .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Puerta de captura única: preserva el borrador, pide consentimiento cuando
/// corresponde y usa el mismo ejecutor tanto en Hoy como en Nova.
struct NovaCaptureField: View {
    @EnvironmentObject private var store: FocusDataStore
    @Binding var text: String
    var identifier: String
    var placeholder: String
    /// Solo el campo de Hoy: es donde aterriza quien vuelve de iniciar sesión.
    var restoresCarriedDraft = false
    /// Cada vez que este número cambia, el campo toma el cursor (lo pide el
    /// «+» de un widget).
    var focusRequests = 0
    var onFocusChange: (Bool) -> Void = { _ in }
    var onSend: () -> Void
    @State private var focused = false
    @State private var inputHeight: CGFloat = 40
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var showVoice = false
    @State private var voiceGeneration: UUID?
    @State private var sendAfterDictation = false
    @State private var reviewAfterDictation = false
    @State private var showConsent = false
    @State private var consentGeneration: UUID?
    @State private var pendingText: String?

    private let maxLength = NovaService.maximumMessageLength
    private var length: Int { text.utf16.count }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Ya se tocó «Enviar» y espera a que Focus termine de responder.
    private var waiting: Bool { !trimmed.isEmpty && store.novaWaitingText == trimmed }
    private var canSend: Bool { !trimmed.isEmpty && length <= maxLength && !waiting }
    private var composerLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            composerLayout {
                HilanteTextInput(text: text, focused: focused,
                                 onTextChange: {
                                     if waiting { store.holdWaitingMessage() }
                                     text = $0; store.forgetCarriedDraft(); prepareAssistant()
                                 },
                                 onFocusChange: { focused = $0 },
                                 height: $inputHeight, placeholder: placeholder, identifier: "\(identifier).input")
                    .transaction { $0.animation = nil }
                    .frame(height: inputHeight)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity)
                controls
            }
            .focusSurface(radius: 26, padding: 8)
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(focused ? Theme.Colors.focusAccent.opacity(0.7) : .clear, lineWidth: 1)
            }
            if waiting {
                Text("Lo envío apenas termine de responderte.")
                    .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            } else if length > maxLength {
                Text("Haz tu mensaje un poco más corto (máximo \(maxLength) caracteres).")
                    .font(.caption).foregroundStyle(Theme.Colors.danger)
            } else if length > maxLength - 400 {
                Text("\(length)/\(maxLength)")
                    .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .onChange(of: focused) { _, value in
            onFocusChange(value)
            if value { prepareAssistant() }
        }
        .onChange(of: focusRequests) { _, _ in focused = true }
        .onChange(of: store.accountGeneration) { _, _ in
            // Invalidate sheet callbacks before dismissing: voice preserves its
            // draft on a system dismissal, but that draft belongs to this account.
            focused = false
            text = ""
            pendingText = nil
            sendAfterDictation = false
            reviewAfterDictation = false
            voiceGeneration = nil
            consentGeneration = nil
            showVoice = false
            showConsent = false
            restoreCarriedDraft()
        }
        .onAppear(perform: restoreCarriedDraft)
        .onChange(of: scenePhase) { _, phase in
            // Con el dictado abierto, su hoja guarda lo que va.
            if phase == .background, !showVoice { store.keepDraft(text, in: identifier); FocusLocalStore.flush() }
        }
        .onChange(of: text) { _, value in
            if let kept = store.unsentDraft(in: identifier), kept != value { store.keepDraft("", in: identifier) }
        }
        .onChange(of: store.novaAccountGateText) { previous, current in
            // Al guardarlo como pendiente el texto ya tiene su lugar.
            if current == nil, store.novaLastFailedInput == nil, let previous, text == previous { text = "" }
        }
        .task {
            // Ready speech recognition while the screen is idle, so the first
            // tap on the microphone opens the voice sheet without a pause.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            NovaLiveService.prepare()
        }
        .sheet(isPresented: $showVoice, onDismiss: {
            guard voiceGeneration == store.accountGeneration else { return }
            voiceGeneration = nil
            store.keepDraft("", in: identifier)
            if sendAfterDictation {
                sendAfterDictation = false
                submit()
            } else if reviewAfterDictation {
                reviewAfterDictation = false
                focused = true
            }
        }) {
            let generation = voiceGeneration
            VoiceDictationSheet(initialText: text, onTranscript: { transcript in
                guard let generation, generation == store.accountGeneration else { return }
                text = transcript; reviewAfterDictation = true
            }, onSend: { transcript in
                guard let generation, generation == store.accountGeneration else { return }
                text = transcript
                // Sale ya, sin esperar a que la hoja baje: así da lo mismo si la
                // persona deja la app en ese instante.
                if sendsAtOnce { submit(transcript) } else { sendAfterDictation = true }
            }, onProgress: { transcript in
                guard let generation, generation == store.accountGeneration else { return }
                store.keepDraft(transcript, in: identifier)
            })
            .onAppear(perform: prepareAssistant)
            .onDisappear(perform: prepareAssistant)
        }
        .onChange(of: store.novaLastFailedInput) { _, failed in
            if text.isEmpty, let failed { text = failed }
        }
        .onChange(of: store.novaWaitingText) { waited, current in
            if current == nil, let waited, waited == trimmed, waited == store.novaWaitingTextSent { text = "" }
        }
        .sheet(isPresented: $showConsent, onDismiss: {
            guard consentGeneration == store.accountGeneration else { return }
            consentGeneration = nil
            store.cancelNovaConsentRequest()
            pendingText = nil
        }) {
            let generation = consentGeneration
            NovaAIConsentSheet {
                guard let generation, generation == store.accountGeneration,
                      store.novaConsentPendingText != nil else {
                    showConsent = false
                    return
                }
                NovaAIConsent.grant()
                pendingText = nil
                showConsent = false
                text = ""
                store.resumeNovaMessageAfterConsent()
            } onDecline: {
                guard let generation, generation == store.accountGeneration else { return }
                store.cancelNovaConsentRequest()
                pendingText = nil
                showConsent = false
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 4) {
            Button {
                focused = false
                sendAfterDictation = false
                reviewAfterDictation = false
                voiceGeneration = store.accountGeneration
                showVoice = true
            } label: {
                Image(systemName: "mic")
                    .font(.system(size: 20, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(Theme.Colors.textSecondary)
            .accessibilityLabel("Dictar").accessibilityIdentifier("\(identifier).voice")
            .accessibilityHint("Abre el micrófono; podrás revisar el texto antes de enviarlo")
            .disabled(waiting)
            if dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Button(action: submit) {
                Image(systemName: "arrow.up").font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(canSend ? Color.white : Theme.Colors.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(canSend ? Theme.Colors.actionFill : Theme.Colors.surfaceHigh, in: Circle())
            }
            .buttonStyle(.plain).disabled(!canSend)
            .accessibilityLabel("Enviar a \(AssistantBrand.displayName)").accessibilityIdentifier("\(identifier).send")
        }
    }

    /// Lo que la persona escribió antes de crear su cuenta la espera aquí. Se
    /// lee sin consumirlo: el cambio de cuenta llega justo después de que la
    /// pantalla aparece y limpia el campo, y entonces hay que reponerlo.
    private func restoreCarriedDraft() {
        guard text.isEmpty else { return }
        if restoresCarriedDraft, let carried = store.carriedDraft { text = carried }
        else if let kept = store.unsentDraft(in: identifier) { text = kept }
    }

    /// Sin cuenta o sin permiso para la IA hay otra pantalla que mostrar antes.
    private var sendsAtOnce: Bool {
        #if DEBUG
        if CommandLine.arguments.contains("--nova-preview-flow") { return true }
        #endif
        return store.syncCredentials != nil && NovaAIConsent.granted
    }

    /// Deja lista la conexión mientras se escribe, para que responder tarde menos.
    private func prepareAssistant() {
        guard store.syncCredentials != nil, NovaAIConsent.granted else { return }
        Task { await NovaService.RuntimeCheck.shared.prepare() }
    }

    private func submit() { submit(text) }

    private func submit(_ text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf16.count <= maxLength, store.novaWaitingText != value else { return }
        guard !store.isNovaTyping else {
            focused = false
            store.sendNovaMessageWhenFree(value)
            return
        }
        send(value)
    }

    private func send(_ value: String) {
        focused = false
        onSend()
        #if DEBUG
        if HilantePresentationFixture.submitIfNeeded(in: store, text: value) {
            text = ""
            return
        }
        #endif
        store.sendNovaMessage(value)
        if store.novaConsentPendingText == value {
            pendingText = value
            consentGeneration = store.accountGeneration
            showConsent = true
        } else if store.novaLastFailedInput != value {
            text = ""
        }
    }
}

/// Mismo estado de progreso, propuesta y recuperación en ambas superficies.
struct NovaFeedbackView: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager
    @Environment(\.openURL) private var openURL
    @Environment(\.focusSignIn) private var focusSignIn
    @State private var progressStartedAt = Date()
    var showLatestReply: Bool

    private var isSurfaceActive: Bool {
        scenePhase == .active && nav.selectedTab == (showLatestReply ? .miDia : .nova)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if store.isNovaTyping {
                progress
            } else if showLatestReply, store.novaPendingProposal == nil, store.novaErrorMessage == nil,
                      let reply = store.homeReply, reply.id != store.pendingHilanteInitiative?.messageID {
                replyCard(reply)
                    .id(reply.id)
                    .transition(.opacity)
            }
            if let proposal = store.novaPendingProposal {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Propuesta por revisar", systemImage: "square.and.pencil")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    HilanteText(content: proposal.summary, compact: true)
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(proposal.actionLabels.enumerated()), id: \.offset) { _, label in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "arrow.right").foregroundStyle(Theme.Colors.focusAccent)
                                    .accessibilityHidden(true)
                                Text(HilanteText.inline(label)).foregroundStyle(Theme.Colors.textPrimary)
                            }.font(.subheadline)
                        }
                    }
                    proposalControls
                }
                .padding(16)
                .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.Colors.focusAccent.opacity(0.25), lineWidth: 1))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("nova.proposal")
                .contextMenu {
                    Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                        openURL(HilanteReport.mailURL(for: ([proposal.summary] + proposal.actionLabels).joined(separator: "\n")))
                    }
                }
            }
            if !store.isNovaTyping, store.novaPendingProposal == nil, let initiative = store.pendingHilanteInitiative {
                initiativeCard(initiative)
                    .id(initiative.id)
                    .transition(.opacity)
            }
            if showLatestReply, !store.isNovaTyping, store.novaPendingProposal == nil, store.pendingHilanteInitiative == nil,
               let note = store.unreadDayNote {
                dayNoteCard(note)
                    .id(note.id)
                    .transition(.opacity)
            }
            if let error = store.novaErrorMessage { errorCard(error) }
            if let pending = store.novaAccountGateText { accountGateCard(pending) }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: store.homeReply?.id)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: store.pendingHilanteInitiative?.id)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: store.unreadDayNote?.id)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if showLatestReply, !store.isNovaTyping, store.novaPendingProposal == nil,
               store.novaErrorMessage == nil, let reply = store.homeReply {
                Button { dismissReply(reply.id) } label: { Label("Ocultar", systemImage: "eye.slash") }
                    .tint(Theme.Colors.focusAccent)
                    .accessibilityIdentifier("capture.hide")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func dismissReply(_ id: UUID) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) {
            if store.dismissHomeReply(id) { HapticManager.shared.tick() }
            else { toast.show(.warning("No pude ocultar la tarjeta. Inténtalo de nuevo.")) }
        }
    }

    private func replyCard(_ reply: NovaMessage) -> some View {
        HStack(alignment: .top, spacing: 10) {
            HilanteLivingMark(phase: reply.actionLabels.isEmpty ? .resting : .ready, size: 32)
            VStack(alignment: .leading, spacing: 6) {
                if reply.actionLabels.isEmpty {
                    Text(AssistantBrand.displayName)
                        .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                    let excerpt = HilanteText.blocks(reply.content).prefix(2)
                        .map { ($0.marker.map { "\($0) " } ?? "") + $0.text }.joined(separator: "\n")
                    Text(HilanteText.inline(excerpt))
                        .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                        .lineSpacing(2).lineLimit(store.homeReplyPhase == .compact ? 3 : 4)
                        .accessibilityIdentifier("capture.result")
                } else {
                    Text(reply.actionLabels.count == 1 ? "Guardado en este iPhone" : "Guardados en este iPhone")
                        .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                    ForEach(Array(reply.actionLabels.prefix(2).enumerated()), id: \.offset) { index, label in
                        Text(label)
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                            // Una edición dice la hora nueva y la anterior: se lee entera.
                            .lineLimit(4)
                            .accessibilityIdentifier(index == 0 ? "capture.result" : "capture.result.additional")
                    }
                    if reply.actionLabels.count > 2 {
                        Text("Y \(reply.actionLabels.count - 2) más")
                            .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    if let notes = reply.receiptNotes {
                        Text(notes).font(.caption).foregroundStyle(Theme.Colors.textSecondary).lineLimit(4)
                            .accessibilityIdentifier("capture.result.notes")
                    }
                }
                Button { nav.openNova() } label: {
                    HStack(spacing: 5) {
                        Text("Ver la conversación")
                        Image(systemName: "arrow.up.right").font(.caption2.weight(.semibold))
                    }.font(.caption.weight(.medium)).frame(minHeight: 44)
                }
                .foregroundStyle(Theme.Colors.focusAccent)
                .accessibilityIdentifier("capture.history")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.Colors.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 20))
        .accessibilityAction(named: "Ocultar") { dismissReply(reply.id) }
        .accessibilityAction(named: HilanteReport.actionTitle) { openURL(HilanteReport.mailURL(for: reply.content)) }
        .contextMenu {
            Button("Ocultar", systemImage: "eye.slash") { dismissReply(reply.id) }
            Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                openURL(HilanteReport.mailURL(for: reply.content))
            }
        }
        .onAppear { store.setHomeReplyReading(reply.id, reading: isSurfaceActive) }
        .onDisappear { store.setHomeReplyReading(reply.id, reading: false) }
        .onChange(of: isSurfaceActive) { _, active in store.setHomeReplyReading(reply.id, reading: active) }
    }

    private var progress: some View {
        HStack(alignment: .center, spacing: 10) {
            HilanteLivingMark(phase: isSurfaceActive ? .processing : .resting, size: 48)
            if isSurfaceActive {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    progressText(prolonged: context.date.timeIntervalSince(progressStartedAt) >= 20)
                }
            } else {
                progressText(prolonged: false)
            }
            Button("Cancelar") { store.cancelNovaRequest(preservingProposal: true, preservingInput: true) }
                .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                .frame(minWidth: 60, minHeight: 44)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear { progressStartedAt = Date() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nova.progress")
    }

    /// Un dictado largo tarda más: decir que llegó entero evita que parezca perdido.
    private var sentALongMessage: Bool {
        (store.novaMessages.last { $0.role == .user }?.content.count ?? 0) > 160
    }

    private func progressText(prolonged: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(sentALongMessage ? "Recibí todo. Estoy ordenando cada cosa…" : "Preparando tu respuesta…")
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
            if prolonged {
                Text("Está tardando un poco. Puedes cancelar y conservar tu mensaje.")
                    .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Lo que Hilante escribió por iniciativa propia. En la conversación el
    /// texto ya está en el historial, así que ahí solo se muestran los botones.
    private func initiativeCard(_ initiative: HilanteInitiative) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                HilanteLivingMark(phase: .ready, size: 26).accessibilityHidden(true)
                Text("\(AssistantBrand.displayName) te propone")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.novaAccent)
            }
            if showLatestReply {
                Text(initiative.message)
                    .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                    .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("hilante.initiative.message")
            }
            layout {
                Button(initiative.actionLabel ?? "Aceptar") { store.acceptHilanteInitiative(initiative.id) }
                    .buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("hilante.initiative.accept")
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8)
                // La acción ocupa el ancho; descartar queda compacto a su lado.
                Button("Ahora no") { store.dismissHilanteInitiative(initiative.id) }
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: 54)
                    .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .accessibilityIdentifier("hilante.initiative.dismiss")
            }
        }
        .padding(16)
        .background(Theme.Colors.novaAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(Theme.Colors.novaAccent.opacity(0.22), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hilante.initiative")
    }

    /// Un mensaje que Focus escribió por su cuenta, a la vista en Hoy hasta que
    /// la persona lo abre o lo oculta. En la conversación ya está en su lugar.
    private func dayNoteCard(_ note: DayNote) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                HilanteLivingMark(phase: .ready, size: 26).accessibilityHidden(true)
                Text("\(AssistantBrand.displayName) te escribió")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.novaAccent)
                Spacer(minLength: 0)
                Text(note.at, format: .dateTime.hour().minute())
                    .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
            Text(note.text)
                .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("daynote.text")
            layout {
                Button("Responder") { nav.openNova() }
                    .buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("daynote.reply")
                Button("Ocultar") { store.markDayNotesRead() }
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: 54)
                    .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .accessibilityIdentifier("daynote.hide")
            }
        }
        .padding(16)
        .background(Theme.Colors.novaAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(Theme.Colors.novaAccent.opacity(0.22), lineWidth: 1))
        .contextMenu {
            Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                openURL(HilanteReport.mailURL(for: note.text))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("daynote")
    }

    private var proposalControls: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button("Aplicar") { store.confirmNovaProposal() }
                .buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("nova.confirm")
                .disabled(store.isNovaTyping)
            Button("Descartar") { store.cancelNovaProposal() }
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityIdentifier("nova.discard")
        }
    }

    /// Sin cuenta la conversación no puede empezar. En vez de un error, la
    /// tarjeta muestra el mensaje, dice qué falta y deja dos salidas: crear la
    /// cuenta (el texto vuelve al campo) o guardarlo tal cual como pendiente.
    private func accountGateCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 8) {
                HilanteLivingMark(phase: .resting, size: 26).accessibilityHidden(true)
                Text("Para que Focus lo organice, entra con tu cuenta")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { store.dismissAccountGate() } label: {
                    Image(systemName: "xmark").font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .frame(width: 44, height: 44, alignment: .topTrailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar").accessibilityIdentifier("capture.gate.close")
            }
            Text(text)
                .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(4)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityIdentifier("capture.gate.text")
            Text("Con una cuenta gratis, Focus entiende lo que escribes o dictas y lo convierte en actividades y pendientes. Entras con un código que llega a tu correo.")
                .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                Button("Crear cuenta o iniciar sesión") {
                    store.holdAccountGateDraftForSignIn()
                    focusSignIn()
                }
                .buttonStyle(FocusPrimaryButtonStyle())
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8)
                .accessibilityIdentifier("capture.gate.signIn")
                Button("Guardar tal cual como pendiente") {
                    if store.saveAccountGateTextAsTask() { toast.success("Guardado en Pendientes") }
                    else { toast.show(.warning("No pude guardarlo. Inténtalo de nuevo.")) }
                }
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityIdentifier("capture.gate.saveTask")
            }
        }
        .padding(16)
        .background(Theme.Colors.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(Theme.Colors.focusAccent.opacity(0.22), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("capture.gate")
    }

    private func errorCard(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("No pude terminar", systemImage: "exclamationmark.circle")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.danger)
            HStack(alignment: .top, spacing: 10) {
                HilanteText(content: error, compact: true)
            }.font(.subheadline)
            if store.novaLastFailedInput != nil {
                Button { store.retryNovaMessage() } label: {
                    Label("Reintentar", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
                .foregroundStyle(Theme.Colors.focusAccent)
                .accessibilityIdentifier("nova.retry")
            }
        }
        .padding(16)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.Colors.danger.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nova.error")
    }
}
