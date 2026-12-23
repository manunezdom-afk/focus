import SwiftUI
import UserNotifications
import UIKit
import CryptoKit

/// A presentation receipt, scoped to the account. Never owns domain mutations
/// or conversation text. Hidden is terminal for this exact message identity.
struct HomeReplyState: Codable, Equatable {
    enum HiddenReason: String, Codable { case dismissed, expired, contextChanged, superseded }
    let messageID: UUID
    let timestamp: Date
    let compactAt: Date
    let expiresAt: Date
    let context: String
    var hiddenReason: HiddenReason?

    init(message: NovaMessage, context: String, calendar: Calendar = .current) {
        messageID = message.id
        timestamp = message.timestamp
        compactAt = timestamp.addingTimeInterval(90)
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: timestamp))
            ?? timestamp.addingTimeInterval(600)
        expiresAt = min(timestamp.addingTimeInterval(message.actionLabels.isEmpty ? 600 : 90), midnight)
        self.context = context
    }

    func phase(at now: Date) -> HomeReplyPhase {
        guard hiddenReason == nil, now >= timestamp, now < expiresAt else { return .hidden }
        return now < compactAt ? .fresh : .compact
    }

    /// Stable across processes, array ordering and nonsemantic sync metadata.
    static func context(tasks: [FocusTask], events: [FocusEvent]) -> String {
        struct Snapshot: Encodable { let tasks: [FocusTask]; let events: [FocusEvent] }
        let normalized = events.map { event in
            var copy = event
            copy.lastSyncedAt = nil
            copy.externalCalendarColorHex = nil
            return copy
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let snapshot = Snapshot(tasks: tasks.sorted { $0.id.uuidString < $1.id.uuidString },
                                events: normalized.sorted { $0.id.uuidString < $1.id.uuidString })
        return SHA256.hash(data: (try? encoder.encode(snapshot)) ?? Data()).map { String(format: "%02x", $0) }.joined()
    }
}

/// Home is a glance at the present. History is never mutated by this policy.
enum HomeReplyPhase: Equatable {
    case fresh, compact, hidden

    static func resolve(_ message: NovaMessage, now: Date = Date(), contextChanged: Bool = false,
                        calendar: Calendar = .current) -> Self {
        guard message.role == .nova, !contextChanged else { return .hidden }
        return HomeReplyState(message: message, context: "", calendar: calendar).phase(at: now)
    }
}

/// Small native blocks, with inline Markdown handled by Foundation (no web view).
struct HilanteText: View {
    let content: String
    var compact = false

    struct Block: Identifiable {
        let id: Int
        var text: String
        var marker: String?
        var heading = false
    }

    static func blocks(_ content: String) -> [Block] {
        content.components(separatedBy: .newlines).enumerated().compactMap { index, line in
            let text = line.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty, !text.hasPrefix("```") else { return nil }
            if let range = text.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
                return Block(id: index, text: String(text[range.upperBound...]), heading: true)
            }
            if let range = text.range(of: #"^(?:[-*+] |\d+[.)] )"#, options: .regularExpression) {
                let prefix = String(text[range]).trimmingCharacters(in: .whitespaces)
                return Block(id: index, text: String(text[range.upperBound...]),
                             marker: prefix.first?.isNumber == true ? prefix : "•")
            }
            return Block(id: index, text: text)
        }
    }

    static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            ForEach(Self.blocks(content)) { block in
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    if let marker = block.marker {
                        Text(marker).foregroundStyle(Theme.Colors.textSecondary)
                            .frame(minWidth: 12, alignment: .leading).accessibilityHidden(true)
                    }
                    Text(Self.inline(block.text))
                        .fontWeight(block.heading ? .semibold : .regular)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(block.heading ? .isHeader : [])
                }
            }
        }
        .font(compact ? .subheadline : .body)
        .foregroundStyle(Theme.Colors.textPrimary)
        .lineSpacing(2)
        .textSelection(.enabled)
    }
}

/// One UIKit text system owns glyphs, placeholder, selection and caret scrolling.
/// Only the outer height animates; editing never cross-fades text snapshots.
struct HilanteTextInput: UIViewRepresentable {
    var text: String
    var focused: Bool
    var onTextChange: (String) -> Void
    var onFocusChange: (Bool) -> Void
    @Binding var height: CGFloat
    var placeholder: String
    var identifier: String
    var isEditable = true
    var accessibilityLabel = "Escribe a Focus"
    var textStyle: UIFont.TextStyle = .body
    var maximumHeight: CGFloat = 160
    /// Keeps the newest line in view while text arrives by itself (dictation).
    var followsEnd = false
    @Environment(\.sizeCategory) private var sizeCategory

    func makeUIView(context: Context) -> ComposerTextView {
        let view = ComposerTextView()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.adjustsFontForContentSizeCategory = true
        view.textColor = .label
        view.tintColor = UIColor(Theme.Colors.focusAccent)
        view.textContainerInset = UIEdgeInsets(top: 7, left: 0, bottom: 7, right: 0)
        view.textContainer.lineFragmentPadding = 0
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.keyboardDismissMode = .interactive
        view.returnKeyType = .default
        view.accessibilityLabel = accessibilityLabel
        view.accessibilityIdentifier = identifier
        view.text = text
        view.isScrollEnabled = false
        view.heightChanged = { [weak coordinator = context.coordinator] value in
            DispatchQueue.main.async {
                guard let coordinator, abs(coordinator.parent.height - value) > 0.5 else { return }
                coordinator.parent.height = value
            }
        }
        return view
    }

    func updateUIView(_ view: ComposerTextView, context: Context) {
        context.coordinator.parent = self
        // Resetting font/text during marked-text composition can invalidate glyph layout.
        let font = UIFont.preferredFont(forTextStyle: textStyle)
        if view.font != font { view.font = font }
        view.accessibilityLabel = accessibilityLabel
        view.maximumHeight = maximumHeight
        view.followsEnd = followsEnd
        view.placeholderLabel.text = sizeCategory.isAccessibilityCategory ? "Escribe aquí…" : placeholder
        context.coordinator.showText(in: view)
        view.refreshLayout()
        context.coordinator.settleFocus(of: view)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: HilanteTextInput
        private var settling = false
        private var replacing = false
        init(_ parent: HilanteTextInput) { self.parent = parent }

        /// El teclado se abre y se cierra después de dibujar, nunca a la mitad. Al cerrarlo,
        /// iOS 26 vuelve a pedirle la pantalla a SwiftUI; pedírsela mientras la está armando
        /// podía dejar la app congelada justo después de enviar.
        func settleFocus(of view: ComposerTextView) {
            guard !settling, (parent.focused && parent.isEditable) != view.isFirstResponder else { return }
            settling = true
            DispatchQueue.main.async { [weak self, weak view] in
                guard let self else { return }
                self.settling = false
                guard let view else { return }
                if !self.parent.focused || !self.parent.isEditable {
                    // Al cerrarse, el teclado corrige la última palabra. Si el texto ya cambió
                    // por otro lado (se envió), esa corrección llega tarde y lo devolvería.
                    self.replacing = view.text != self.parent.text
                    if view.isFirstResponder { view.resignFirstResponder() }
                    self.replacing = false
                }
                self.showText(in: view)
                if self.parent.focused, self.parent.isEditable, !view.isFirstResponder { view.becomeFirstResponder() }
            }
        }

        /// While editing, UIKit is authoritative. A queued SwiftUI height update can carry an
        /// older binding value; replaying it here duplicates glyphs or restores characters
        /// that the user just deleted.
        func showText(in view: ComposerTextView) {
            guard !view.isFirstResponder else { return }
            if view.isEditable != parent.isEditable { view.isEditable = parent.isEditable }
            guard view.text != parent.text else { return }
            replacing = true
            defer { replacing = false }
            if parent.text.isEmpty { view.unmarkText() }
            guard view.markedTextRange == nil else { return }
            let selection = view.selectedRange
            view.text = parent.text
            let length = (parent.text as NSString).length
            view.selectedRange = NSRange(location: min(selection.location, length), length: 0)
            view.refreshLayout()
        }

        func textViewDidChange(_ textView: UITextView) {
            guard !replacing else { return }
            (textView as? ComposerTextView)?.refreshLayout()
            parent.onTextChange(textView.text)
        }
        func textViewDidBeginEditing(_ textView: UITextView) { parent.onFocusChange(true) }
        func textViewDidEndEditing(_ textView: UITextView) { parent.onFocusChange(false) }
    }

    final class ComposerTextView: UITextView {
        let placeholderLabel = UILabel()
        var heightChanged: ((CGFloat) -> Void)?
        var maximumHeight: CGFloat = 160
        var followsEnd = false
        private var measuredHeight: CGFloat = 0
        private var updatingLayout = false
        override init(frame: CGRect, textContainer: NSTextContainer?) {
            super.init(frame: frame, textContainer: textContainer)
            font = .preferredFont(forTextStyle: .body)
            placeholderLabel.numberOfLines = 0
            placeholderLabel.textColor = .secondaryLabel
            placeholderLabel.isUserInteractionEnabled = false
            placeholderLabel.isAccessibilityElement = false
            addSubview(placeholderLabel)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func layoutSubviews() {
            super.layoutSubviews()
            refreshLayout()
        }
        func refreshLayout() {
            guard !updatingLayout else { return }
            updatingLayout = true
            defer { updatingLayout = false }
            // Hidden synchronously with UIKit's edit, without a SwiftUI removal transition.
            placeholderLabel.isHidden = !text.isEmpty
            placeholderLabel.font = font
            guard bounds.width > 0 else { return }
            let line = font?.lineHeight ?? 22
            let placeholderHeight = text.isEmpty
                ? placeholderLabel.sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height + 14 : 0
            let natural = max(placeholderHeight, sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height)
            let viewportHeight = window?.bounds.height ?? 700
            let accessible = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            let cap = min(accessible ? max(maximumHeight, 220) : maximumHeight,
                          viewportHeight * (accessible ? 0.32 : 0.24))
            let target = min(min(cap, line * 5 + 14), max(line + 14, natural))
            let needsScroll = natural > target + 1
            if isScrollEnabled != needsScroll { isScrollEnabled = needsScroll }
            placeholderLabel.frame = CGRect(x: 0, y: 7, width: bounds.width,
                height: placeholderLabel.sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height)
            if abs(measuredHeight - ceil(target)) > 0.5 {
                measuredHeight = ceil(target)
                heightChanged?(measuredHeight)
            }
            if followsEnd, needsScroll, !isTracking, !isDecelerating {
                contentOffset = CGPoint(x: 0, y: max(0, natural - bounds.height))
            }
        }
    }
}

/// The same interlaced Focus strokes accompany capture, work and its receipt.
/// Breathing conveys availability; only the measured microphone level adds
/// energy. Silence never generates pretend audio peaks.
struct HilanteLivingMark: View {
    enum Phase { case resting, listening, processing, ready, unavailable }
    let phase: Phase
    var level: Float = 0
    var size: CGFloat = 84
    var quiet = false
    @State private var visible = false
    @State private var inViewport = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var moving: Bool {
        visible && inViewport && scenePhase == .active && !reduceMotion && (phase == .listening || phase == .processing)
    }
    private var energy: CGFloat {
        guard moving, phase == .listening, level.isFinite else { return 0 }
        return CGFloat(min(max(level, 0), 1))
    }

    var body: some View {
        Group {
            if moving {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    symbol(at: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                symbol(at: 0)
            }
        }
        .frame(width: size, height: size)
        .animation(moving ? .easeOut(duration: 0.22) : nil, value: energy)
        .animation(moving ? .easeInOut(duration: 0.22) : nil, value: phase)
        .onGeometryChange(for: Bool.self) { geometry in
            // Eager scroll content can remain mounted after leaving the screen.
            guard let viewport = geometry.bounds(of: .scrollView(axis: .vertical)) else { return true }
            return CGRect(origin: .zero, size: geometry.size).intersects(viewport)
        } action: { inViewport = $0 }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityHidden(true)
    }

    private func symbol(at time: TimeInterval) -> some View {
        let motion = HilanteMarkMotion(phase: phase, energy: energy, quiet: quiet,
                                       time: time, animated: moving)
        return ZStack {
            Ellipse()
                .fill(Theme.Colors.accentGradient.opacity(phase == .resting ? 0.09 : 0.13 + energy * 0.15))
                .frame(width: size * 1.18, height: size * 0.9)
                .scaleEffect(motion.haloScale)
                .blur(radius: size * 0.25)
            HilanteMarkGlyph(size: size, motion: motion)
            if phase == .ready || phase == .unavailable || (!moving && phase != .resting) {
                Image(systemName: phase == .ready ? "checkmark" : phase == .unavailable ? "mic.slash" : phase == .processing ? "ellipsis" : "mic.fill")
                    .font(.system(size: size * 0.15, weight: .semibold))
                    .foregroundStyle(Theme.Colors.focusAccent)
                    .padding(size * 0.07).background(Theme.Colors.background, in: Circle())
                    .offset(x: size * 0.37, y: size * 0.3)
            }
        }
    }
}

/// Deterministic geometry makes motion and Reduce Motion testable without
/// recording audio. Listening expands together; processing weaves in opposition.
struct HilanteMarkMotion {
    let expansion: CGFloat
    let weave: CGFloat
    let lift: CGFloat
    let haloScale: CGFloat
    let energy: CGFloat

    init(phase: HilanteLivingMark.Phase, energy: CGFloat, quiet: Bool,
         time: TimeInterval, animated: Bool) {
        self.energy = animated && phase == .listening ? min(max(energy, 0), 1) : 0
        let breath = animated ? sin(time * 2 * .pi / (quiet ? 5.4 : 3.8)) : 0
        let working = animated && phase == .processing
        let cycle = working ? sin(time * 2 * .pi / 2.5) : 0
        expansion = phase == .listening
            ? 1 + breath * (quiet ? 0.035 : 0.065) + self.energy * 0.15
            : phase == .ready ? 0.94 : 1
        weave = working ? cycle : 0
        lift = working ? cos(time * 2 * .pi / 2.5) : 0
        haloScale = working ? 1.03 + cycle * 0.13 : expansion
    }
}

private struct HilanteMarkGlyph: View {
    let size: CGFloat
    let motion: HilanteMarkMotion
    var body: some View {
        // La marca orbital de Focus (ver `FocusOrbits`): dos órbitas redondas
        // que se cruzan. Al escuchar se abren; al procesar giran en sentidos opuestos.
        ZStack {
            Ellipse()
                .stroke(Theme.Colors.focusAccent, style: StrokeStyle(lineWidth: size * 0.0625, lineCap: .round))
                .frame(width: size * (0.75 + motion.energy * 0.08), height: size * (0.39 + motion.energy * 0.07))
                .rotationEffect(.degrees(38 + motion.energy * 9 + motion.weave * 21))
                .scaleEffect(x: 1 + motion.weave * 0.09, y: 1 - motion.weave * 0.06)
                .offset(x: size * motion.weave * 0.06, y: size * motion.lift * 0.04)
            Ellipse()
                .stroke(Theme.Colors.novaAccent, style: StrokeStyle(lineWidth: size * 0.0625, lineCap: .round))
                .frame(width: size * (0.75 + motion.energy * 0.06), height: size * (0.39 + motion.energy * 0.09))
                .rotationEffect(.degrees(-38 - motion.energy * 8 - motion.weave * 21))
                .scaleEffect(x: 1 - motion.weave * 0.09, y: 1 + motion.weave * 0.06)
                .offset(x: -size * motion.weave * 0.06, y: -size * motion.lift * 0.04)
        }
        .scaleEffect(motion.expansion)
    }
}

struct HilanteThinkingMark: View {
    var body: some View {
        HilanteLivingMark(phase: .processing, size: 38)
    }
}

#if DEBUG
struct HilanteQABadge: View {
    var body: some View {
        if CommandLine.arguments.contains("--ui-testing"),
           CommandLine.arguments.contains(where: { $0.contains("-preview") }) {
            Text("QA · datos locales")
                .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Theme.Colors.background, in: Capsule())
                .accessibilityIdentifier("hilante.qa")
        }
    }
}

/// Opt-in synthetic UI states in the isolated UI-test partition. No transport.
@MainActor
enum HilantePresentationFixture {
    /// This fixed scenario is intentionally not a local conversational parser.
    /// Production requests never enter it; QA receives a real local execution
    /// receipt from the same validator and persistence path, without a provider.
    static func submitIfNeeded(in store: FocusDataStore, text: String) -> Bool {
        let args = CommandLine.arguments
        guard args.contains("--ui-testing"), args.contains("--nova-preview-flow") else { return false }
        guard !store.isNovaTyping else { return true }
        let message = NovaMessage(role: .user, content: text)
        store.novaMessages.append(message)
        store.isNovaTyping = true
        let delay = args.first { $0.hasPrefix("--nova-preview-delay=") }.flatMap { Double($0.dropFirst("--nova-preview-delay=".count)) } ?? 4
        Task { @MainActor [weak store] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let store, store.isNovaTyping,
                  store.novaMessages.last(where: { $0.role == .user })?.id == message.id else { return }
            store.isNovaTyping = false
            store.receiveNovaResult(result(mode: .chatWithAction, soon: soon), userText: soon == nil ? "Hoy tengo fútbol a las 21:00" : text)
        }
        return true
    }

    /// `--nova-preview-soon=1`: lo que contesta el servidor a «tengo que… en 1
    /// minuto». Con `--nova-preview-alarm`, a «despiértame en 1 minuto».
    private static var soon: BackendEventCreate? {
        let args = CommandLine.arguments, flag = "--nova-preview-soon="
        guard let minutes = args.first(where: { $0.hasPrefix(flag) }).flatMap({ Double($0.dropFirst(flag.count)) }) else { return nil }
        // Al minuto más cercano, como el servidor.
        let start = Date().addingTimeInterval(minutes * 60 + 30), alarm = args.contains("--nova-preview-alarm")
        return BackendEventCreate(title: alarm ? "Despertar QA" : "Buscar a mi hermano QA", timeString: NovaTimeFormatter.formatHourMinute(from: start),
            endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: start), section: "evening", icon: alarm ? "alarm" : "event",
            reminderOffsets: alarm ? [0] : nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil, alarm: alarm ? true : nil)
    }

    private static func result(mode: NovaService.Mode, blocked: Bool = false, soon: BackendEventCreate? = nil) -> NovaService.Result {
        let action = BackendAction.addEvent(soon ?? BackendEventCreate(title: "QA · Fútbol", timeString: "21:00",
            endTimeString: "22:00", dateString: NovaTimeFormatter.formatISODate(from: NovaResponder.referenceNow),
            section: "evening", icon: "sports_soccer", reminderOffsets: nil, reminderNotes: nil,
            location: nil, notes: nil, subtitle: nil))
        return NovaService.Result(reply: "", actions: mode == .chatWithAction ? [action] : [],
            smartActionsBlocked: blocked, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
            mode: mode, proposedActions: mode == .proposal ? [action] : [], requestId: UUID().uuidString)
    }

    /// Un plan de varios días sobre lo que trae `--home-preview=activities`.
    private static func plan(in store: FocusDataStore) -> NovaService.Result {
        func block(_ title: String, _ days: Int, _ from: String, _ to: String) -> BackendAction {
            let day = Calendar.current.date(byAdding: .day, value: days, to: NovaResponder.referenceNow) ?? NovaResponder.referenceNow
            return .addEvent(BackendEventCreate(title: title, timeString: from, endTimeString: to, dateString: NovaTimeFormatter.formatISODate(from: day),
                section: nil, icon: "event", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
        }
        var actions = [block("Cerrar la propuesta", 1, "10:00", "11:30"), block("Entrenar", 1, "19:00", "20:00"),
                       block("Revisar el presupuesto", 2, "09:00", "10:00"), BackendAction.addTask(BackendTaskCreate(label: "Comprar pan",
                           priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil, dateString: nil))]
        if let meeting = store.events.first(where: { $0.title == "Reunión de equipo" }) {
            actions.append(.editEvent(id: meeting.id.uuidString, updates: BackendEventUpdates(title: nil, timeString: "16:30", endTimeString: "17:00",
                dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil)))
        }
        return NovaService.Result(reply: "", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
            mode: .proposal, proposedActions: actions, requestId: UUID().uuidString,
            followUpQuestion: "Repartí tus pendientes entre mañana y pasado, y moví la reunión para que no se cruce. ¿Te parece?")
    }

    /// Se llama al aparecer Hoy y otra vez al revisar la cuenta: en iOS 17 y 18 eso pasa
    /// después, y dejaba la prueba mirando un día vacío en vez del que pidió.
    static func previewSync(in store: FocusDataStore) {
        let args = CommandLine.arguments
        guard args.contains("--ui-testing") else { return }
        if args.contains("--home-preview=loading") { store.syncState = .syncing }
        if args.contains("--home-preview=sync-error") {
            store.previewSyncError("QA · No hay conexión. Tus cambios locales siguen en este iPhone.")
        }
    }

    private static var tipRequested = false

    /// `--tip-soon=0` hace como si la persona tocara un consejo recién abierta la
    /// app. Con más segundos (y `--real-alerts`), lo entrega el iPhone.
    private static func deliverTip(in store: FocusDataStore, after seconds: Double) async {
        let task = FocusTask(title: "Preparar la reunión QA", dueDate: Calendar.current.startOfDay(for: Date()))
        _ = store.addTask(task)
        let owner = FocusLocalStore.scopedStorageKey(for: "advice"), service = LocalNotificationService.shared
        guard seconds > 0 else {
            try? await Task.sleep(for: .seconds(1))
            service.pendingAdviceTap = .init(destination: .tasks, taskID: task.id, expiresAt: Date().addingTimeInterval(600), owner: owner)
            return
        }
        while await service.currentStatus() != .authorized { try? await Task.sleep(for: .seconds(1)) }
        // Después de que la app termine de ordenar su cola: lo que ella no puso, lo quita.
        try? await Task.sleep(for: .seconds(8))
        let fire = Date().addingTimeInterval(seconds)
        let tip = ProactiveAdvice(id: ProactiveAdvice.identifierPrefix + "qa", fireDate: fire, expiresAt: fire.addingTimeInterval(1_500),
                                  title: "Tienes un rato libre", body: "Buen momento para preparar la reunión QA. Es para hoy.",
                                  destination: .tasks, kind: .taskWindow, taskID: task.id)
        try? await UNUserNotificationCenter.current().add(LocalNotificationService.adviceRequest(tip, owner: owner))
    }

    static func install(in store: FocusDataStore) {
        let args = CommandLine.arguments
        if args.contains("--ui-testing") {
            if args.contains("--appearance=dark") { store.settings.appearance = .dark }
            if args.contains("--appearance=light") { store.settings.appearance = .light }
            if args.contains("--day-note-preview") { store.previewDayNote() }
            if args.contains("--reminders-off") { store.settings.remindersEnabled = false }
            if let flag = args.first(where: { $0.hasPrefix("--tip-soon=") }), !tipRequested {
                tipRequested = true
                let seconds = Double(flag.dropFirst("--tip-soon=".count)) ?? 0
                Task { await deliverTip(in: store, after: seconds) }
            }
            // Con la bienvenida, el calendario llega cuando la persona lo pide.
            if args.contains("--calendar-preview"), !args.contains("--onboarding"), store.systemEvents.isEmpty { store.previewSystemCalendar() }
        }
        if args.contains("--ui-testing"), let preview = args.first(where: { $0.hasPrefix("--home-preview=") }) {
            let day = Calendar.current.startOfDay(for: Date())
            NovaResponder.testReferenceDate = day.addingTimeInterval(10 * 3600)
            let mode = String(preview.split(separator: "=").last ?? "")
            previewSync(in: store)
            if mode == "calendar-permission" {
                // Presentation preference in the isolated QA store only. Never
                // request, grant or reset the device's actual calendar permission.
                store.settings.showSystemCalendar = true
            }
            if mode == "guest" { store.previewGuestOffer(3) }
            if store.tasks.isEmpty && store.events.isEmpty && store.novaMessages.isEmpty {
                let count = ["three", "activities"].contains(mode) ? 3 : mode == "one" ? 1 : 0
                for title in ["Cerrar la propuesta", "Revisar el presupuesto", "Preparar la reunión"].prefix(count) {
                    _ = store.addTask(FocusTask(title: title, priority: .alta, dueDate: day))
                }
                if mode == "reminders" {
                    for (title, hour) in [("Llamar al banco QA", 11.0), ("Comprar medicamentos QA", 12.5)] {
                        _ = store.addEvent(FocusEvent(title: title, startTime: day.addingTimeInterval(hour * 3600), section: .personal, isReminder: true))
                    }
                }
                // Una costumbre de mañana en la noche: el botón más largo que Focus propone.
                if mode == "habit" {
                    NovaResponder.testReferenceDate = day.addingTimeInterval(19.5 * 3600)
                    for week in 1...3 {
                        let start = Calendar.current.date(byAdding: .day, value: 1 - 7 * week, to: day)?.addingTimeInterval(20 * 3600) ?? day
                        _ = store.addEvent(FocusEvent(title: "Entrenar", startTime: start, endTime: start.addingTimeInterval(3600),
                                                      section: .entrenamiento, status: .done, reminderOffsets: [0]))
                    }
                    store.refreshHilanteInitiatives()
                }
                if ["agenda", "activities"].contains(mode) {
                    _ = store.addEvent(FocusEvent(title: "Reunión de equipo", startTime: day.addingTimeInterval(10.5 * 3600),
                        endTime: day.addingTimeInterval(11 * 3600), section: .reunion))
                }
            }
        }
        guard args.contains("--ui-testing"), let flag = args.first(where: { $0.hasPrefix("--hilante-preview=") }),
              store.novaMessages.isEmpty else { return }
        let mode = String(flag.split(separator: "=").last ?? "")
        if ["receipt", "proposal", "error"].contains(mode) {
            store.novaMessages = [NovaMessage(role: .user, content: "QA · Hoy tengo fútbol a las 21:00")]
            store.receiveNovaResult(result(mode: mode == "proposal" ? .proposal : .chatWithAction,
                                           blocked: mode == "error"), userText: "Hoy tengo fútbol a las 21:00")
            return
        }
        if mode == "plan" {
            let request = "Ayúdame a planear mi semana"
            store.novaMessages = [NovaMessage(role: .user, content: request)]
            store.receiveNovaResult(plan(in: store), userText: request)
            return
        }
        if mode == "history" || mode == "yesterday" {
            // Tres días de conversación: la pestaña debe abrir en lo último.
            let last = mode == "yesterday" ? 1 : 0
            store.novaMessages = (0..<72).map { index in
                let age = TimeInterval((last + 2 - index / 24) * 86_400 - (index % 24) * 30)
                let day = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-age + 60)
                return NovaMessage(role: index.isMultiple(of: 2) ? .user : .nova,
                                   content: index == 71 ? "Este es el último mensaje." : "Mensaje \(index + 1) de la conversación, con texto suficiente para ocupar un par de líneas.",
                                   timestamp: day)
            }
            FocusLocalStore.saveSync(store.novaMessages, forKey: .novaMessages)
            return
        }
        let content = mode == "short" ? "Tu siguiente paso: **revisar la propuesta**." : """
        ### Un paso a la vez
        Empieza por **revisar la propuesta**. Tienes espacio para avanzar con calma.

        - Lee las notas y marca lo esencial.
        - Prepara **tres ideas** para la reunión.
        - Deja los detalles para después.

        ### Después
        1. Revisa lo que falta por resolver.
        2. Reserva un momento para cerrar el día.

        No necesitas hacerlo todo ahora. Elige un paso pequeño y continúa desde ahí.
        """
        let age: TimeInterval = mode == "expired" ? 601 : mode == "compact" ? 100 : mode == "expiring" ? 580 : 0
        store.novaMessages = [NovaMessage(role: .user, content: "Ayúdame a ordenar el día"),
                              NovaMessage(role: .nova, content: content, timestamp: Date().addingTimeInterval(-age))]
        if mode == "thinking" { store.novaMessages.removeLast(); store.isNovaTyping = true }
        FocusLocalStore.saveSync(store.novaMessages, forKey: .novaMessages)
    }
}
#endif
