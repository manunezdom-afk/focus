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
    /// Cuántas palabras se ven. `nil`: todas.
    var words: Int?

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

    static func wordCount(_ content: String) -> Int {
        blocks(content).reduce(0) { $0 + inline($1.text).characters.split(whereSeparator: \.isWhitespace).count }
    }

    /// Las primeras `count` palabras. Las últimas van apareciendo; con `holdsPlace` lo que falta
    /// ocupa su lugar sin verse, para que la tarjeta no cambie de tamaño.
    static func revealed(_ text: AttributedString, words count: Int, holdsPlace: Bool = false) -> AttributedString {
        var result = text, seen = 0, inWord = false, starts: [AttributedString.Index] = []
        for index in text.characters.indices {
            let blank = text.characters[index].isWhitespace
            if !blank, !inWord { starts.append(index); seen += 1; if seen > count { break } }
            inWord = !blank
        }
        guard seen > count, let cut = starts.last else { return result }
        let fresh = starts.dropLast().suffix(3)
        for (step, start) in fresh.enumerated() {
            let end = step + 1 < fresh.count ? fresh[fresh.startIndex + step + 1] : cut
            result[start..<end].foregroundColor = Theme.Colors.textPrimary.opacity([0.75, 0.5, 0.25][step + 3 - fresh.count])
        }
        if holdsPlace { result[cut...].foregroundColor = .clear; return result }
        return AttributedString(result[..<cut])
    }

    /// Los párrafos que ya empezaron, con cuántas palabras se ven de cada uno.
    private var visible: [(block: Block, words: Int?)] {
        guard var left = words else { return Self.blocks(content).map { ($0, nil) } }
        var found: [(Block, Int?)] = []
        for block in Self.blocks(content) {
            guard left > 0 else { break }
            let total = Self.inline(block.text).characters.split(whereSeparator: \.isWhitespace).count
            found.append((block, left >= total ? nil : left))
            left -= total
        }
        return found
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            ForEach(visible, id: \.block.id) { block, words in
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    if let marker = block.marker {
                        Text(marker).monospacedDigit().foregroundStyle(Theme.Colors.textSecondary)
                            .frame(minWidth: 12, alignment: .leading).accessibilityHidden(true)
                    }
                    Text(words.map { Self.revealed(Self.inline(block.text), words: $0) } ?? Self.inline(block.text))
                        .accessibilityLabel(Text(Self.inline(block.text)))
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

/// Una respuesta recién llegada se escribe sola, palabra por palabra. Ya viene completa y
/// revisada: esto es solo cómo aparece, y nunca demora más de un par de segundos.
struct LiveReply<Content: View>: View {
    let content: String
    /// Se escribe de a poco solo si la persona la está viendo llegar.
    let isArriving: Bool
    var onGrow: () -> Void = {}
    @ViewBuilder let draw: (Int?) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var words: Int?

    init(content: String, isArriving: Bool, onGrow: @escaping () -> Void = {}, @ViewBuilder draw: @escaping (Int?) -> Content) {
        self.content = content
        self.isArriving = isArriving
        self.onGrow = onGrow
        self.draw = draw
        _words = State(initialValue: isArriving ? 0 : nil)
    }

    var body: some View {
        draw(reduceMotion || voiceOver ? nil : words)
            .task { await write() }
            .onChange(of: content) { _, _ in words = nil }
    }

    private func write() async {
        guard words != nil, !reduceMotion, !voiceOver else { words = nil; return }
        let total = HilanteText.wordCount(content), step = LiveReplyPace.step(words: total)
        while let shown = words, shown < total {
            words = shown + step
            onGrow()
            try? await Task.sleep(for: LiveReplyPace.beat)
            guard !Task.isCancelled else { break }
        }
        words = nil
        onGrow()
    }
}

enum LiveReplyPace {
    static let beat = Duration.milliseconds(42)
    /// Una respuesta corta va de a una palabra; una larga avanza más por vez para no hacer esperar.
    static func step(words: Int) -> Int { max(1, Int((Double(words) / 52).rounded(.up))) }
    /// Llegó recién: la que ya estaba en la conversación aparece completa.
    static func isArriving(_ message: NovaMessage, now: Date = Date()) -> Bool {
        message.role == .nova && message.failed != true && abs(now.timeIntervalSince(message.timestamp)) < 3
    }
}

extension UIApplication {
    /// Quien elige una sugerencia o una foto dejó de escribir. Una hoja recuerda el teclado que encontró
    /// abierto y lo vuelve a abrir al cerrarse: se cierra antes.
    static func closeKeyboard() {
        shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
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
    var accessibilityLabel = "Escribe a Focus"
    /// Quien dicta en este campo escribe directamente en él, palabra por palabra.
    var dictation: FieldDictation? = nil
    /// Una respuesta corta se manda con la tecla del teclado. `nil`: esa tecla baja de línea.
    var onReturn: (() -> Void)? = nil
    var returnKey = UIReturnKeyType.default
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
        view.returnKeyType = returnKey
        // La sugerencia gris que iOS escribe delante del cursor cuenta como texto del campo:
        // se podía enviar algo que nadie escribió. El corrector y la barra siguen igual.
        view.inlinePredictionType = .no
        view.accessibilityLabel = accessibilityLabel
        view.accessibilityIdentifier = identifier
        view.text = text
        view.selectedRange = NSRange(location: (text as NSString).length, length: 0)
        view.isScrollEnabled = false
        view.heightChanged = { [weak coordinator = context.coordinator, weak view] value in
            // Al dictar nadie está mirando el teclado: el campo crece suave con cada línea.
            let glides = view?.isDictating == true && !UIAccessibility.isReduceMotionEnabled
            DispatchQueue.main.async {
                guard let coordinator, abs(coordinator.parent.height - value) > 0.5 else { return }
                withAnimation(glides ? .snappy(duration: 0.22) : nil) { coordinator.parent.height = value }
            }
        }
        dictation?.input = view
        return view
    }

    func updateUIView(_ view: ComposerTextView, context: Context) {
        context.coordinator.parent = self
        // Resetting font/text during marked-text composition can invalidate glyph layout.
        let font = UIFont.preferredFont(forTextStyle: .body)
        if view.font != font { view.font = font }
        view.accessibilityLabel = accessibilityLabel
        view.placeholderLabel.text = !sizeCategory.isAccessibilityCategory ? placeholder
            : dictation?.isActive == true ? "Habla…" : "Escribe aquí…"
        context.coordinator.showText(in: view)
        view.refreshLayout()
        context.coordinator.settleFocus(of: view)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: HilanteTextInput
        private var settling = false
        init(_ parent: HilanteTextInput) { self.parent = parent }

        /// El teclado se abre y se cierra después de dibujar, nunca a la mitad. Al cerrarlo,
        /// iOS 26 vuelve a pedirle la pantalla a SwiftUI; pedírsela mientras la está armando
        /// podía dejar la app congelada justo después de enviar.
        func settleFocus(of view: ComposerTextView) {
            guard !settling, parent.focused != view.isFirstResponder else { return }
            settling = true
            DispatchQueue.main.async { [weak self, weak view] in
                guard let self else { return }
                self.settling = false
                guard let view else { return }
                if !self.parent.focused {
                    // Al cerrarse, el teclado corrige la última palabra. Si el texto ya cambió
                    // por otro lado (se envió), esa corrección llega tarde y lo devolvería.
                    view.isWriting = self.parent.text.isEmpty || view.text != self.parent.text
                    if view.isFirstResponder { view.resignFirstResponder() }
                    view.isWriting = false
                }
                self.showText(in: view)
                if self.parent.focused, !view.isFirstResponder { view.becomeFirstResponder() }
            }
        }

        /// While editing or dictating, UIKit is authoritative. A queued SwiftUI height update
        /// can carry an older binding value; replaying it here duplicates glyphs or restores
        /// characters that the user just deleted.
        func showText(in view: ComposerTextView) {
            guard !view.isFirstResponder, !view.isDictating, view.text != parent.text else { return }
            view.isWriting = true
            defer { view.isWriting = false }
            if parent.text.isEmpty { view.unmarkText() }
            guard view.markedTextRange == nil else { return }
            view.finishDrying()
            view.text = parent.text
            view.undoManager?.removeAllActions()
            // Al final, donde se sigue escribiendo: al principio, lo nuevo quedaba delante.
            view.selectedRange = NSRange(location: (parent.text as NSString).length, length: 0)
            view.refreshLayout()
        }

        /// La última palabra ya llegó corregida: el teclado la cambia antes de avisar de esta tecla.
        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard text == "\n", parent.onReturn != nil else { return true }
            DispatchQueue.main.async { [weak self] in self?.parent.onReturn?() }
            return false
        }

        func textViewDidChange(_ textView: UITextView) {
            guard let view = textView as? ComposerTextView, !view.isWriting else { return }
            if view.isDictating, let dictation = parent.dictation {
                // iOS a veces avisa de un cambio que no cambió nada: eso no es escribir.
                guard view.text != dictation.shown.text else { return }
                if view.isClosing || !view.isFirstResponder, dictation.corrected(view.text) { return }
            }
            view.awaitedCaret = nil
            // Primero lo escrito: si no, un mensaje que falló mientras se dictaba cree que el campo está libre.
            parent.onTextChange(textView.text)
            if view.isDictating { parent.dictation?.typed() }
            view.finishDrying()
            view.refreshLayout()
        }
        func textViewDidChangeSelection(_ textView: UITextView) {
            guard let view = textView as? ComposerTextView, view.isDictating, !view.isWriting, !view.isClosing,
                  view.selectedRange != view.writtenSelection else { return }
            parent.dictation?.touched()
        }
        func textViewDidBeginEditing(_ textView: UITextView) {
            // Al cerrar una pregunta («¿Qué hago con lo que dictaste?») iOS abre otra vez el teclado que
            // estaba abierto: nadie tocó el texto, y se sigue escuchando.
            if let view = textView as? ComposerTextView, view.isDictating,
               !view.dictatesWithKeyboard || view.selectedRange != view.writtenSelection {
                view.expectCaret()
                parent.dictation?.touched()
            }
            parent.onFocusChange(true)
        }
        func textViewDidEndEditing(_ textView: UITextView) { parent.onFocusChange(false) }
        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            guard let view = scrollView as? ComposerTextView else { return }
            view.isReading = true
            view.touch = nil
            view.awaitedCaret = nil
        }
    }

    final class ComposerTextView: UITextView {
        let placeholderLabel = UILabel()
        var heightChanged: ((CGFloat) -> Void)?
        /// Cambia el texto la app y no la persona.
        var isWriting = false
        private var pen: DictationPen?
        /// El cursor que dejó el dictado: si aparece en otra parte, lo movió la persona.
        private(set) var writtenSelection = NSRange()
        /// El teclado se está cerrando: lo que cambie ahora lo cambia él, no la persona.
        private(set) var isClosing = false
        /// El teclado ya estaba abierto al empezar a dictar.
        private(set) var dictatesWithKeyboard = false
        /// La persona subió a leer lo dictado: el campo se queda ahí hasta que llegue algo nuevo.
        var isReading = false
        var isDictating: Bool { pen?.isDrying == false }
        private var measuredHeight: CGFloat = 0
        private var updatingLayout = false
        /// Cuánto se puede achicar el texto de ejemplo antes de pasar a dos renglones.
        private static let leastHint: CGFloat = 0.86
        override init(frame: CGRect, textContainer: NSTextContainer?) {
            super.init(frame: frame, textContainer: textContainer)
            font = .preferredFont(forTextStyle: .body)
            placeholderLabel.adjustsFontSizeToFitWidth = true
            placeholderLabel.minimumScaleFactor = Self.leastHint
            placeholderLabel.textColor = .secondaryLabel
            placeholderLabel.isUserInteractionEnabled = false
            placeholderLabel.isAccessibilityElement = false
            addSubview(placeholderLabel)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func layoutSubviews() {
            super.layoutSubviews()
            refreshLayout()
            pen?.aim()
        }

        @discardableResult override func resignFirstResponder() -> Bool {
            isClosing = true
            defer { isClosing = false }
            return super.resignFirstResponder()
        }

        /// Se envía lo que se ve: el teclado se cierra en ese momento, sin corregir la última palabra.
        func leave() {
            guard isFirstResponder else { return }
            isWriting = true
            defer { isWriting = false }
            resignFirstResponder()
        }

        /// Lo escrito se envió: se va en ese mismo cuadro, no cuando termina de cerrarse el teclado.
        func clear() {
            guard !isDictating, !text.isEmpty else { return }
            isWriting = true
            defer { isWriting = false }
            unmarkText()
            finishDrying()
            text = ""
            undoManager?.removeAllActions()
            refreshLayout()
        }

        // MARK: Tocar el texto mientras se dicta

        /// Dónde se tocó, hasta que el cursor llega.
        fileprivate(set) var touch: CGPoint?
        /// Se tocó aquí para corregir y el cursor todavía no llega.
        fileprivate var awaitedCaret: CGPoint?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let point = touches.first?.location(in: self) { touched(at: point) }
            super.touchesBegan(touches, with: event)
        }

        func touched(at point: CGPoint) {
            touch = point
            // Con el teclado ya abierto nadie más avisa del toque: iOS a veces solo muestra
            // «Seleccionar», y Focus seguía escuchando.
            if isDictating, isFirstResponder { expectCaret() }
        }

        /// En un iPhone lento, iOS abre el teclado al tocar el texto y a veces no lleva el cursor
        /// a ese lugar: quedaba al final de lo dictado. Se le da un momento y, si no, se pone aquí.
        fileprivate func expectCaret() {
            guard let touch else { return }
            self.touch = nil
            guard selectedRange == writtenSelection else { return }
            awaitedCaret = touch
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.placeAwaitedCaret() }
        }

        private func placeAwaitedCaret() {
            guard let point = awaitedCaret else { return }
            awaitedCaret = nil
            guard isFirstResponder, markedTextRange == nil, selectedRange == writtenSelection, let place = caretPlace(near: point) else { return }
            selectedRange = NSRange(location: place, length: 0)
        }

        /// El lugar del texto más cerca de un punto, según dónde se vería el cursor. En iOS 27, `closestPosition`
        /// responde a veces el final del texto aunque se haya tocado al comienzo.
        func caretPlace(near point: CGPoint) -> Int? {
            let text = textStorage.string as NSString
            func caret(_ place: Int) -> CGRect? {
                guard let position = position(from: beginningOfDocument, offset: place) else { return nil }
                let caret = caretRect(for: position)
                // Lo que todavía no cabe en el campo no tiene lugar: iOS responde uno arriba del texto.
                return caret.midX.isFinite && caret.maxY > textContainerInset.top ? caret : nil
            }
            var last = text.length
            /// El primer lugar que ya no queda antes: el cursor avanza de izquierda a derecha y de arriba abajo.
            func first(_ isBefore: (CGRect) -> Bool) -> Int {
                var low = 0, high = last
                while low < high {
                    let middle = (low + high) / 2
                    if let caret = caret(middle), isBefore(caret) { low = middle + 1 } else { high = middle }
                }
                return low
            }
            last = first { _ in true }
            if last > 0, caret(last) == nil { last -= 1 }
            // El renglón: un toque debajo del último que se ve es de ese.
            guard let line = caret(first { $0.maxY < point.y })?.midY else { return nil }
            var next = first { $0.maxY < line || $0.minY <= line && $0.midX < point.x }
            // Una letra compuesta o un emoji no se parten.
            if next > 0, next < text.length {
                let whole = text.rangeOfComposedCharacterSequence(at: next)
                if whole.location < next { next = min(NSMaxRange(whole), last) }
            }
            guard next > 0 else { return 0 }
            let previous = text.rangeOfComposedCharacterSequence(at: next - 1).location
            guard let before = caret(previous), before.maxY >= line else { return next }
            guard let after = caret(next), after.minY <= line else { return previous }
            return point.x - before.midX <= after.midX - point.x ? previous : next
        }

        // MARK: Dictado

        var dictationPhase = FieldDictation.Phase.off { didSet { pen?.phase = dictationPhase } }

        func beginDictation(_ dictated: DictatedText, meter: VoiceMeter) {
            if markedTextRange != nil { unmarkText() }
            finishDrying()
            isReading = false
            touch = nil
            awaitedCaret = nil
            dictatesWithKeyboard = isFirstResponder
            // Deshacer volvería a rangos que el dictado ya movió.
            undoManager?.removeAllActions()
            // El cursor del sistema se guarda mientras se ve el que sigue la voz.
            tintColor = .clear
            pen = DictationPen(in: self, meter: meter)
            dictationPhase = .opening
            writtenSelection = selectedRange
            refreshLayout()
            pen?.follow(dictated, changedFrom: nil)
        }

        /// Solo cambia el tramo distinto: ni el cursor ni el teclado se enteran del resto.
        /// `last`: no viene otro después, así que se escribe pase lo que pase.
        func show(_ dictated: DictatedText, movingCaret: Bool, last: Bool = false) {
            guard let pen else { return }
            // Una letra a medio componer, o las herramientas de escritura del iPhone: el
            // siguiente texto trae también lo que ahora no se escribe.
            guard last || (markedTextRange == nil && !isRewriting) else { return }
            if selectedRange != writtenSelection { awaitedCaret = nil }
            isWriting = true
            defer { isWriting = false }
            if markedTextRange != nil { unmarkText() }
            let old = textStorage.string as NSString, new = dictated.text as NSString
            let (cut, piece) = Self.difference(old, new)
            let changes = cut.length > 0 || piece.length > 0
            var selection = selectedRange
            if changes {
                if !isTracking, !isDecelerating { isReading = false }
                inputDelegate?.textWillChange(self)
                let replace = { [textStorage] in
                    textStorage.replaceCharacters(in: cut, with: NSAttributedString(string: new.substring(with: piece), attributes: self.ink))
                }
                if let content = textLayoutManager?.textContentManager { content.performEditingTransaction(replace) } else { replace() }
                // Quien puso el cursor en otra parte lo encuentra en el mismo lugar del texto.
                if selection.location >= NSMaxRange(cut) { selection.location += piece.length - cut.length }
                else if NSMaxRange(selection) > cut.location { selection = NSRange(location: min(selection.location, new.length), length: 0) }
            }
            if movingCaret { selection = NSRange(location: NSMaxRange(dictated.range), length: 0) }
            if selectedRange != selection { selectedRange = selection }
            if changes {
                typingAttributes = ink
                inputDelegate?.textDidChange(self)
                // Deshacer (o agitar el iPhone) volvería a tramos que ya no existen.
                undoManager?.removeAllActions()
            }
            writtenSelection = selectedRange
            pen.follow(dictated, changedFrom: changes ? cut.location : nil)
            refreshLayout()
        }

        /// Cómo se ve lo que se escribe aquí.
        private var ink: [NSAttributedString.Key: Any] {
            [.font: font ?? .preferredFont(forTextStyle: .body), .foregroundColor: UIColor.label]
        }

        private var isRewriting: Bool {
            if #available(iOS 18.0, *) { return isWritingToolsActive }
            return false
        }

        /// El dictado del teclado usa el mismo micrófono y escribe en el mismo texto: antes
        /// de empezar el de Focus, ese termina.
        func closeSystemDictation() {
            guard isFirstResponder, isRewriting || textInputMode?.primaryLanguage == "dictation" else { return }
            resignFirstResponder()
        }

        /// iOS no siempre avisa que el cursor cambió de lugar: se mira en cada cuadro y antes de escribir.
        func noticeCaret() { delegate?.textViewDidChangeSelection?(self) }

        /// La persona puso el cursor en otra parte: vuelve a verse el suyo.
        func releaseCaret() {
            guard let pen, isDictating else { return }
            pen.isYielding = true
            tintColor = UIColor(Theme.Colors.focusAccent)
        }

        func endDictation() {
            guard let pen, isDictating else { return }
            pen.dry()
            tintColor = UIColor(Theme.Colors.focusAccent)
            refreshLayout()
        }

        /// La tinta queda del color del texto, también para lo que se escriba después.
        func finishDrying() {
            // Una letra a medio componer no se toca: se termina cuando se confirma.
            guard let pen, markedTextRange == nil else { return }
            pen.remove()
            self.pen = nil
            textStorage.addAttribute(.foregroundColor, value: UIColor.label, range: NSRange(location: 0, length: textStorage.length))
            typingAttributes = ink
        }

        /// El tramo que cambia entre dos textos, sin partir una letra compuesta.
        static func difference(_ old: NSString, _ new: NSString) -> (old: NSRange, new: NSRange) {
            let shortest = min(old.length, new.length)
            var head = 0
            while head < shortest, old.character(at: head) == new.character(at: head) { head += 1 }
            for text in [old, new] where head < text.length { head = min(head, text.rangeOfComposedCharacterSequence(at: head).location) }
            var tail = 0
            while tail < shortest - head, old.character(at: old.length - 1 - tail) == new.character(at: new.length - 1 - tail) { tail += 1 }
            for text in [old, new] where tail > 0 && tail < text.length {
                let start = text.length - tail
                let whole = text.rangeOfComposedCharacterSequence(at: start)
                if whole.location < start { tail = min(tail, text.length - NSMaxRange(whole)) }
            }
            return (NSRange(location: head, length: old.length - tail - head), NSRange(location: head, length: new.length - tail - head))
        }

        /// El cursor del dictado siempre a la vista, también en un texto de muchas líneas.
        private func keepCaretVisible(in textHeight: CGFloat) {
            guard isDictating, isScrollEnabled, !isTracking, !isDecelerating, !isReading, let pen, !pen.isYielding,
                  let end = position(from: beginningOfDocument, offset: min(pen.end, textStorage.length)) else { return }
            let caret = caretRect(for: end)
            guard caret.minY.isFinite, caret.maxY.isFinite else { return }
            let lowest = max(0, textHeight - bounds.height)
            var y = contentOffset.y
            if caret.maxY + 7 > y + bounds.height { y = caret.maxY + 7 - bounds.height }
            if caret.minY - 7 < y { y = caret.minY - 7 }
            y = min(max(0, y), lowest)
            guard abs(y - contentOffset.y) > 0.5 else { return }
            let glide = { self.contentOffset = CGPoint(x: 0, y: y) }
            if UIAccessibility.isReduceMotionEnabled { glide() }
            else { UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .curveEaseOut, .allowUserInteraction], animations: glide) }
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
            // El cursor del dictado es más ancho: el texto de ejemplo le hace lugar.
            let indent: CGFloat = isDictating ? 9 : 0
            let room = bounds.width - indent
            // En un iPhone chico «Pregunta o pide un plan» no cabía por poco, y la barra crecía a dos renglones sin nada escrito.
            let whole = ((placeholderLabel.text ?? "") as NSString).size(withAttributes: [.font: font ?? .preferredFont(forTextStyle: .body)]).width
            placeholderLabel.numberOfLines = whole * Self.leastHint <= room ? 1 : 0
            let hint = placeholderLabel.numberOfLines == 1 ? line : placeholderLabel.sizeThatFits(CGSize(width: room, height: .greatestFiniteMagnitude)).height
            let natural = max(text.isEmpty ? hint + 14 : 0, sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height)
            let viewportHeight = window?.bounds.height ?? 700
            let accessible = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            let cap = min(accessible ? 220 : 160, viewportHeight * (accessible ? 0.32 : 0.24))
            let target = min(min(cap, line * 5 + 14), max(line + 14, natural))
            let needsScroll = natural > target + 1
            if isScrollEnabled != needsScroll { isScrollEnabled = needsScroll }
            placeholderLabel.frame = CGRect(x: indent, y: 7, width: room, height: hint)
            if abs(measuredHeight - ceil(target)) > 0.5 {
                measuredHeight = ceil(target)
                heightChanged?(measuredHeight)
            }
            keepCaretVisible(in: natural)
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
                TimelineView(.animation) { timeline in
                    symbol(at: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                symbol(at: 0)
            }
        }
        .frame(width: size, height: size)
        // Se dibuja de nuevo en cada cuadro: si su tarjeta se mueve con una animación, va con ella y no la espera en el final.
        .geometryGroup()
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
                .blur(radius: size * 0.25)
                .scaleEffect(motion.haloScale)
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
    @ObservedObject private var outside = OutsideApps.shared

    var body: some View {
        // `--store-pictures`: las capturas de la ficha del App Store van sin la insignia.
        if CommandLine.arguments.contains("--ui-testing"), !CommandLine.arguments.contains("--store-pictures"),
           CommandLine.arguments.contains(where: { $0.contains("-preview") }) {
            Text("QA · datos locales")
                .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Theme.Colors.background, in: Capsule())
                .accessibilityIdentifier("hilante.qa")
                // Lo que habría abierto en otra app: en el simulador no están.
                .accessibilityValue(outside.opened ?? "")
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
        // «Organízame el día» se arma en el iPhone: aquí también sigue su camino de verdad.
        // «Llama a Ana» lo abre el iPhone, y el enlace de un calendario lo lee el iPhone.
        // «Dejé las llaves en el bolso» también lo lleva el iPhone.
        guard DayAsk(text) == nil, AppDoor(text) == nil, HandyAsk(text) == nil, PlanAsk(text) == nil, CalendarAddress.found(in: text) == nil else { return false }
        guard !store.isNovaTyping else { return true }
        let message = NovaMessage(role: .user, content: text)
        store.novaMessages.append(message)
        store.isNovaTyping = true
        let delay = args.first { $0.hasPrefix("--nova-preview-delay=") }.flatMap { Double($0.dropFirst("--nova-preview-delay=".count)) } ?? 4
        // El mismo tiempo extra que pide un envío real, ni más ni menos.
        let extraTime = BackgroundTime("Respuesta de Focus")
        Task { @MainActor [weak store] in
            defer { extraTime.end() }
            // `--nova-preview-away`: el servidor contesta cuando la persona ya se fue.
            while args.contains("--nova-preview-away"), UIApplication.shared.applicationState != .background, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
            }
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let store, store.isNovaTyping,
                  store.novaMessages.last(where: { $0.role == .user })?.id == message.id else { return }
            store.isNovaTyping = false
            if args.contains("--photo-preview=turnos") { return store.receiveNovaResult(shifts(text), userText: text) }
            if PhotoNote.parse(text) != nil { return store.receiveNovaResult(invitation, userText: text) }
            if let sample = sample(text) { return store.receiveNovaResult(sample, userText: text) }
            if let mode = mode(text) { return store.receiveNovaResult(mode, userText: text) }
            if let session = session(text) { return store.receiveNovaResult(session, userText: text) }
            if let arrival = arrival(text) ?? late(text) ?? noted(text) ?? written(text) { return store.receiveNovaResult(arrival, userText: text) }
            if text == DayNote.yes { return store.receiveNovaResult(accepted, userText: text) }
            if args.contains("--nova-preview-city") { return store.receiveNovaResult(place(in: store), userText: text) }
            store.receiveNovaResult(result(mode: .chatWithAction, soon: soon), userText: soon == nil ? "Hoy tengo fútbol a las 21:00" : text)
        }
        return true
    }

    /// Lo que contesta el servidor al «Sí, hazlo» de `--day-note-preview=offer`.
    private static var accepted: NovaService.Result {
        result(mode: .chatWithAction, soon: BackendEventCreate(title: "Regar las plantas", timeString: "16:30", endTimeString: "17:00",
            dateString: NovaTimeFormatter.formatISODate(from: NovaResponder.referenceNow), section: nil, icon: "event", reminderOffsets: nil,
            reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
    }

    /// Con `--store-pictures`, lo que contesta el servidor a la frase de la ficha del App Store: tres cosas dichas de una vez.
    private static func sample(_ text: String) -> NovaService.Result? {
        guard CommandLine.arguments.contains("--store-pictures"), AboutMe.fold(text).contains("dentista") else { return nil }
        func plan(_ title: String, _ days: Int, _ from: String, _ to: String) -> BackendAction {
            let day = Calendar.current.date(byAdding: .day, value: days, to: NovaResponder.referenceNow) ?? NovaResponder.referenceNow
            return .addEvent(BackendEventCreate(title: title, timeString: from, endTimeString: to, dateString: NovaTimeFormatter.formatISODate(from: day),
                section: nil, icon: "event", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
        }
        return NovaService.Result(reply: "", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .proposal,
            proposedActions: [plan("Dentista", 1, "16:00", "17:00"), plan("Almuerzo con Ana", 3, "13:30", "14:30"),
                .addTask(BackendTaskCreate(label: "Comprar el regalo de Paula", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil, dateString: nil))],
            requestId: UUID().uuidString, followUpQuestion: "Esto es lo que entendí. ¿Lo dejo así?")
    }

    /// Lo que contesta el servidor a la invitación de `--photo-preview`.
    private static var invitation: NovaService.Result {
        NovaService.Result(reply: "", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
            mode: .proposal, proposedActions: [.addEvent(BackendEventCreate(title: "Cumpleaños de Sofía", timeString: "16:00", endTimeString: "19:00",
                dateString: "2027-01-09", section: nil, icon: "event", reminderOffsets: nil, reminderNotes: nil, location: "Parque Central", notes: nil, subtitle: nil))],
            requestId: UUID().uuidString, followUpQuestion: "Encontré un cumpleaños en la foto; revísalo antes de guardarlo.")
    }

    /// Lo que contesta el servidor a la tabla de `--photo-preview=turnos`: pregunta de quién, y con «Ana» propone solo los suyos.
    private static func shifts(_ text: String) -> NovaService.Result {
        guard AboutMe.fold(PhotoNote.parse(text)?.note ?? text).contains("ana") else {
            return NovaService.Result(reply: "¿De quién agendo los turnos: Ana, Leo o Pía?", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
                                      shouldAskUser: true, mode: .chatOnly, proposedActions: [], requestId: UUID().uuidString)
        }
        let hers = [(0, "9:00 AM", "3:00 PM"), (2, "3:00 PM", "9:00 PM"), (3, "9:00 AM", "3:00 PM")].map { day, from, to in
            BackendAction.addEvent(BackendEventCreate(title: "Turno", timeString: from, endTimeString: to, dateString: NovaTimeFormatter.formatISODate(from: PhotoReader.sampleDay(day)),
                                                      section: nil, icon: "event", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
        }
        return NovaService.Result(reply: "", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .proposal,
                                  proposedActions: hers, requestId: UUID().uuidString, followUpQuestion: "Encontré 3 turnos de Ana.")
    }

    /// Lo que contesta el servidor a «voy a estudiar 45 minutos», «pausa», «sigue», «10 minutos más» y «ya terminé».
    private static func session(_ text: String) -> NovaService.Result? {
        let asked = AboutMe.fold(text)
        let value = asked.contains("estudiar 45") ? "45 | Estudiar" : asked == "pausa" ? "pausa" : asked == "sigue" ? "sigue" : asked.contains("minutos mas") ? "+10" : asked == "ya termine" ? "termina" : nil
        return value.map { NovaService.Result(reply: "", actions: [.saveMemory(key: "sesion_foco", value: $0, category: "preference")], smartActionsBlocked: false, smartActionsMessage: nil,
                                              confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString) }
    }

    /// Lo que contesta el servidor a «en el aviso recuérdame llevar las toallas»: una frase, sin nada que decidir.
    private static func noted(_ text: String) -> NovaService.Result? {
        guard AboutMe.fold(text).contains("en el aviso") else { return nil }
        return NovaService.Result(reply: "En el aviso de las 8:08 te recuerdo «Llevar las toallas».", actions: [], smartActionsBlocked: false, smartActionsMessage: nil,
                                  confidence: 1, shouldAskUser: false, mode: .chatOnly, proposedActions: [], requestId: UUID().uuidString)
    }

    /// Lo que contesta el servidor a «avísale a Ana que voy atrasado»: el mensaje, listo para mandarlo.
    private static func written(_ text: String) -> NovaService.Result? {
        guard AboutMe.fold(text).hasPrefix("avisale a ana") else { return nil }
        let letter = Letter(to: "Ana", text: "Hola, Ana. Voy un poco atrasado, pero ya estoy en camino. Nos vemos en un rato.")
        return NovaService.Result(reply: letter.text, actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
                                  mode: .chatOnly, proposedActions: [], requestId: UUID().uuidString, letter: letter)
    }

    /// Lo que contesta el servidor a «cuando llegue a la casa…» y «cuando salga del trabajo…».
    private static func arrival(_ text: String) -> NovaService.Result? {
        let asked = AboutMe.fold(text)
        guard asked.contains("cuando llegue a la casa") || asked.contains("cuando salga del trabajo") else { return nil }
        let value = asked.contains("salga") ? "salir | trabajo | Comprar pan" : "llegar | casa | Sacar la ropa"
        return NovaService.Result(reply: "", actions: [.saveMemory(key: "aviso_lugar", value: value, category: "preference")], smartActionsBlocked: false, smartActionsMessage: nil,
                                  confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
    }

    /// Lo que contesta el servidor a «se me atrasó todo» y «corre todo una hora».
    private static func late(_ text: String) -> NovaService.Result? {
        let asked = AboutMe.fold(text)
        let value = asked.contains("se me atraso") ? "ahora" : asked.contains("corre todo una hora") ? "+60" : nil
        return value.map { NovaService.Result(reply: "", actions: [.saveMemory(key: "dia_atrasado", value: $0, category: "preference")], smartActionsBlocked: false, smartActionsMessage: nil,
                                              confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString) }
    }

    /// Lo que contesta el servidor a «estoy de vacaciones hasta…» y «ya volví de vacaciones».
    private static func mode(_ text: String) -> NovaService.Result? {
        let asked = AboutMe.fold(text)
        guard asked.contains("vacaciones"), !asked.contains("reparte") else { return nil }
        let until = Calendar.current.date(byAdding: .day, value: 5, to: NovaResponder.referenceNow) ?? NovaResponder.referenceNow
        let action = asked.contains("volvi") ? BackendAction.forgetMemory(key: "modo_vacaciones")
            : .saveMemory(key: "modo_vacaciones", value: "hasta \(NovaTimeFormatter.formatISODate(from: until))", category: "preference")
        return NovaService.Result(reply: "", actions: [action], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
                                  mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
    }

    /// `--mode-preview=exams|vacation|back`: tres pruebas en la semana, de vacaciones desde ayer, o recién de vuelta. Todo inventado.
    private static func previewMode(_ name: String, in store: FocusDataStore) {
        let calendar = Calendar.current, day = calendar.startOfDay(for: Date())
        NovaResponder.testReferenceDate = day.addingTimeInterval(10 * 3600)
        func at(_ days: Int, _ hour: Double) -> Date { (calendar.date(byAdding: .day, value: days, to: day) ?? day).addingTimeInterval(hour * 3600) }
        _ = store.addEvent(FocusEvent(title: "Almuerzo con Ana", startTime: at(0, 13), endTime: at(0, 14.5), section: .personal))
        switch name {
        case "exams":
            for (title, days, hour) in [("Prueba de historia", 2, 8.5), ("Control 2 de física", 4, 10), ("Examen de inglés", 5, 9)] {
                _ = store.addEvent(FocusEvent(title: title, startTime: at(days, hour), endTime: at(days, hour + 1.5), section: .estudio))
            }
        default:
            for (title, days) in [("Pagar la luz", -2), ("Responder a Diego", -1), ("Comprar pan", 0)] { _ = store.addTask(FocusTask(title: title, priority: .alta, dueDate: at(days, 0))) }
            _ = store.addEvent(FocusEvent(title: "Despertar", startTime: at(1, 7), endTime: at(1, 7), section: .personal, isReminder: true, reminderOffsets: [0], alarm: true))
            store.previewMode(FocusMode(kind: .vacation, from: at(-5, 0), until: at(name == "back" ? -1 : 6, 0), calendar: calendar))
        }
    }

    /// `--nova-preview-city`: «quiero ir a la playa» sin saber dónde vive, y sabiéndolo.
    private static func place(in store: FocusDataStore) -> NovaService.Result {
        let city = AboutMe(NovaMemoryStore.shared.activeMemories).city
        return NovaService.Result(reply: city.map { "Entonces te recomiendo un lugar cerca de \($0), el jueves 31 a las 10:00. ¿Te lo agendo?" }
                ?? "Te recomiendo ir el jueves 31 a las 10:00 a Viña del Mar: es víspera de Año Nuevo. ¿Te lo agendo?",
            actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
            mode: .chatOnly, proposedActions: [], requestId: UUID().uuidString, wantsCity: city == nil)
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
            followUpQuestion: "Repartí tus tareas entre mañana y pasado, y moví la reunión para que no se cruce. ¿Te parece?")
    }

    /// Se llama al aparecer Hoy y otra vez al revisar la cuenta: en iOS 17 y 18 eso pasa
    /// después, y dejaba la prueba mirando un día vacío en vez del que pidió.
    static func previewSync(in store: FocusDataStore) {
        let args = CommandLine.arguments
        guard args.contains("--ui-testing") else { return }
        if args.contains("--home-preview=loading"), store.syncState != .syncing { store.syncState = .syncing }
        if args.contains("--home-preview=sync-error") {
            store.previewSyncError("QA · No hay conexión. Tus cambios locales siguen en este iPhone.")
        }
    }

    /// Un martes cualquiera, desde hoy: en un fin de semana o en un feriado Focus propone otras cosas, y las pruebas corren cualquier día.
    private static var usualDay: Date {
        let calendar = Calendar.current, today = calendar.startOfDay(for: Date())
        return (0..<21).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.first { day in
            calendar.component(.weekday, from: day) == 3 && !(-1...7).contains { DayOff.isFeast(calendar.date(byAdding: .day, value: $0, to: day) ?? day, calendar) }
        } ?? today
    }

    /// `--desk-preview`: algo para decidir, algo averiguado y algo que seguir de cerca. Todo inventado.
    private static func previewDesk(in store: FocusDataStore) {
        let day = usualDay
        NovaResponder.testReferenceDate = day.addingTimeInterval(10 * 3600)
        func at(_ days: Int, _ hour: Double) -> Date { (Calendar.current.date(byAdding: .day, value: days, to: day) ?? day).addingTimeInterval(hour * 3600) }
        // `--desk-one`: una sola cosa por acomodar, que se decide sin armar el día.
        let isOne = CommandLine.arguments.contains("--desk-one")
        for (title, due) in [("Estudiar para la prueba de historia", at(0, 0)), ("Comprar pan", at(-1, 0))].prefix(isOne ? 1 : 2) {
            _ = store.addTask(FocusTask(title: title, priority: .alta, dueDate: due))
        }
        _ = store.addEvent(FocusEvent(title: "Reunión de equipo", startTime: at(0, 11), endTime: at(0, 12), section: .reunion))
        _ = store.addEvent(FocusEvent(title: "Prueba de historia", startTime: at(2, 8.5), endTime: at(2, 10)))
        let memory = NovaMemoryStore.shared
        if !isOne { try? memory.answer(.metas, options: ["ejercicio"], own: "") }
        _ = try? memory.follow("Selección femenina", kind: .equipo)
        store.previewDeskNote(DayNote(id: UUID(), at: at(0, 9), text: "La selección femenina juega el sábado a las 18:00 en Rancagua. Las entradas ya están a la venta.",
                                      kind: "tema", source: WebSource(title: "Federación de Fútbol", url: "https://example.com/partidos",
                                                                      date: NovaTimeFormatter.formatISODate(from: at(3, 0)), time: "18:00")))
    }

    /// `--health-preview=short|usual|empty`: lo que habría en Salud. Todo inventado.
    static var health: ((DateInterval) async throws -> (asleep: [DateInterval], workouts: [RecordedWorkout]))? {
        guard CommandLine.arguments.contains("--ui-testing"),
              let name = CommandLine.arguments.first(where: { $0.hasPrefix("--health-preview=") })?.dropFirst("--health-preview=".count) else { return nil }
        return { _ in
            guard name != "empty" else { return ([], []) }
            let calendar = Calendar.current, today = calendar.startOfDay(for: NovaResponder.referenceNow)
            func night(_ back: Int, _ hours: Double) -> DateInterval {
                let wakes = (calendar.date(byAdding: .day, value: -back, to: today) ?? today).addingTimeInterval(7 * 3600)
                return DateInterval(start: wakes.addingTimeInterval(-hours * 3600), end: wakes)
            }
            let run = Goals.week(of: today, calendar).start.addingTimeInterval(7 * 3600)
            return ((1...9).map { night($0, 7.5) } + [night(0, name == "short" ? 4.8 : 7.25)],
                    [RecordedWorkout(id: UUID(uuidString: "00000000-0000-4000-8000-000000000089")!, name: "Correr", span: DateInterval(start: run, duration: 2400))])
        }
    }

    /// Los encargos de las pruebas de pantalla: lo que contestaría el servidor, sin salir a internet. Todo inventado.
    static var worksOnErrands: Bool { CommandLine.arguments.contains("--ui-testing") && CommandLine.arguments.contains("--nova-preview-flow") }

    static func errand(_ request: NovaService.ErrandRequest) async throws -> Errand.Answer {
        let flag = "--nova-preview-delay=", delay = CommandLine.arguments.first { $0.hasPrefix(flag) }.flatMap { Double($0.dropFirst(flag.count)) } ?? 4
        try await Task.sleep(for: .seconds(delay))
        let asked = AboutMe.fold(request.errand.request)
        if request.attempt.kind == .check { return Errand.Answer(outcome: "same", watch: request.errand.watch) }
        if request.attempt.kind == .more {
            return Errand.Answer(outcome: "found", options: [option("Taza térmica de medio litro", "Mantiene el café caliente seis horas.", "$9.990", "Todo Hogar", "taza-termica")])
        }
        if asked.contains("falla") { throw ErrandProblem.failed }
        if asked.contains("unicornio") { return Errand.Answer(outcome: "nothing", title: "Un unicornio", summary: "Ninguna página lo vende de verdad: solo peluches y disfraces.") }
        if asked.contains("llama a") { return Errand.Answer(outcome: "cannot", title: "Llamar al dentista") }
        if asked.contains("gimnasio"), !asked.contains("centro") { return Errand.Answer(outcome: "question", title: "Un gimnasio con piscina", summary: "¿En qué comuna o barrio lo buscas?") }
        if asked.contains("gimnasio") {
            return Errand.Answer(outcome: "found", title: "Un gimnasio con piscina", summary: "Dos con piscina temperada, a pocas cuadras.",
                options: [option("Club Central", "Piscina de 25 metros, abierto desde las 6:30.", "$32.000 al mes", "Club Central", "club"),
                          option("Polideportivo Norte", "Se paga por clase y no pide matrícula.", nil, "Polideportivo Norte", "poli")])
        }
        if asked.contains("partido") {
            return Errand.Answer(outcome: "found", title: "La hora del partido del sábado", summary: "Se juega a las 18:00. Si la cambian, te aviso.",
                options: [match(hour: "18:00")], watch: watch)
        }
        if asked.contains("mudarnos") {
            return Errand.Answer(outcome: "found", title: "Dónde mudarnos en marzo", summary: "Conviene buscar cerca del metro: hay más oferta, y el colegio y tu trabajo quedan a menos de media hora.",
                options: [option("Departamento de tres piezas", "A dos cuadras del metro, con bodega.", "$620.000 al mes", "Arriendos Centro", "depto")], report: report)
        }
        return Errand.Answer(outcome: "found", title: "Un regalo para Ana, hasta $20.000", summary: "Tres ideas para alguien que disfruta el café, todas bajo tu tope.", options: gifts)
    }

    private static let report = Errand.Report(sections: [
        .init(title: "Dónde buscar", text: "Las cuadras que rodean la estación tienen la mejor mezcla de precio y distancia. Más al sur baja el arriendo, pero el viaje al colegio pasa de una hora.\n- **Cerca de la estación:** todo a pie.\n- **Al sur del parque:** más espacio, con auto."),
        .init(title: "Cuánto cuesta", text: "Un departamento de tres piezas pide entre $560.000 y $700.000 al mes, más gastos comunes.\nPara entrar se paga el primer mes, uno de garantía y la comisión."),
        .init(title: "Qué papeles piden", text: "1. Tus tres últimas liquidaciones de sueldo.\n2. Un certificado de cotizaciones de doce meses.\n3. Un aval, si el arriendo pasa de un tercio de lo que ganas."),
        .init(title: "Qué haría ahora", text: "Visitar esta semana el departamento cerca de la estación y pedir el certificado, que se saca en línea en el momento. No encontré cuánto cobran por los gastos comunes: pregúntalo antes de firmar."),
    ], sources: [WebSource(title: "Arriendos Centro", url: "https://example.com/depto"), WebSource(title: "Guía para arrendar", url: "https://example.com/guia"),
                 WebSource(title: "Municipalidad", url: "https://example.com/municipalidad")])
    private static let watch = Errand.Watch(text: "El partido es el sábado a las 18:00", url: "https://example.com/partidos")
    private static var gifts: [Errand.Option] {
        [option("Cafetera italiana de tres tazas", "Sirve en cualquier cocina y no usa cápsulas.", "$14.990", "Casa Café", "cafetera"),
         option("Molinillo manual", "Muele justo para una taza, sin electricidad.", "$18.500", "Tostaduría Sur", "molinillo"),
         option("Dos tazas de greda", "Hechas a mano, con envío a todo el país.", "$16.000", "Taller Greda", "tazas", unsure: true)]
    }

    private static func option(_ title: String, _ detail: String, _ price: String?, _ site: String, _ page: String, unsure: Bool? = nil) -> Errand.Option {
        Errand.Option(title: title, detail: detail, price: price, unsure: unsure, source: WebSource(title: site, url: "https://example.com/\(page)"))
    }

    private static func match(hour: String) -> Errand.Option {
        let day = Calendar.current.date(byAdding: .day, value: 3, to: NovaResponder.referenceNow) ?? NovaResponder.referenceNow
        return Errand.Option(title: "Partido de la selección femenina", detail: "En el estadio de Rancagua.",
                             source: WebSource(title: "Federación de Fútbol", url: "https://example.com/partidos", date: NovaTimeFormatter.formatISODate(from: day), time: hour))
    }

    /// `--session-preview=running|rest|paused|done`: 45 minutos que empezaron hace 12, en el descanso, detenidos, o que acaban de terminar
    /// y suman a una meta inventada.
    private static func previewSession(_ name: String, in store: FocusDataStore) {
        try? NovaMemoryStore.shared.answer(.metas, options: ["estudios"], own: "")
        let now = Date(), minutes: Double = name == "done" ? 45.5 : name == "rest" ? 22 : 12
        _ = store.startSession(SessionDraft(title: "Estudiar matemáticas"), minutes: 45, rests: true, now: now.addingTimeInterval(-minutes * 60))
        if name == "paused" { store.sessions.change(.pause, now: now) }
        store.settleSession(now: now)
    }

    /// `--errand-preview`: uno listo, uno en camino y uno que vigila.
    private static func previewErrands(in store: FocusDataStore) {
        let now = NovaResponder.referenceNow
        var gift = Errand(request: "Búscame un regalo para Ana, hasta $20.000", title: "Un regalo para Ana, hasta $20.000", createdAt: now.addingTimeInterval(-900))
        (gift.outcome, gift.summary, gift.options, gift.answeredAt) = (.found, "Tres ideas para alguien que disfruta el café, todas bajo tu tope.", gifts, now.addingTimeInterval(-840))
        var match = Errand(request: "Avísame si cambia la hora del partido del sábado", title: "La hora del partido del sábado", createdAt: now.addingTimeInterval(-7200))
        (match.outcome, match.options, match.answeredAt, match.checkedAt) = (.found, [Self.match(hour: "18:00")], now.addingTimeInterval(-7100), now.addingTimeInterval(-3600))
        (match.watch, match.watchUntil, match.closed) = (watch, now.addingTimeInterval(3 * 86_400), true)
        let going = Errand(request: "Averigua qué necesito para renovar el pasaporte", title: "Qué necesito para renovar el pasaporte", createdAt: now,
                           attempt: .init(id: UUID(), kind: .find, since: now))
        store.previewErrands([match, gift, going])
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
        // Se cuenta desde que la actividad quedó guardada y la app terminó de ordenar su cola:
        // lo que ella no puso, lo quita.
        while store.events.isEmpty { try? await Task.sleep(for: .seconds(1)) }
        while await service.currentStatus() != .authorized { try? await Task.sleep(for: .seconds(1)) }
        try? await Task.sleep(for: .seconds(8))
        let fire = Date().addingTimeInterval(seconds)
        let tip = ProactiveAdvice(id: ProactiveAdvice.identifierPrefix + "qa", fireDate: fire, expiresAt: fire.addingTimeInterval(1_500),
                                  title: "Tienes un rato libre", body: "Buen momento para preparar la reunión QA. Es para hoy.",
                                  destination: .tasks, kind: .taskWindow, taskID: task.id)
        try? await UNUserNotificationCenter.current().add(LocalNotificationService.adviceRequest(tip, owner: owner))
    }

    /// En iOS 18 la lista de Hoy vuelve a aparecer cada vez que se redibuja: fijar un ajuste en cada pasada la redibujaba
    /// otra vez, y la prueba no terminaba nunca. También devolvía el tema al del comienzo después de elegir otro.
    private static var isSet = false, isPrepared = false

    static func install(in store: FocusDataStore) {
        let args = CommandLine.arguments, isFirst = !isSet
        isSet = true
        if args.contains("--ui-testing") {
            if isFirst, args.contains("--appearance=dark") { store.settings.appearance = .dark }
            if isFirst, args.contains("--appearance=light") { store.settings.appearance = .light }
            if let flag = args.first(where: { $0.hasPrefix("--day-note-preview") && !$0.hasPrefix("--day-note-preview-") }) { store.previewDayNote(offers: flag.hasSuffix("=offer")) }
            // Como si tocara «Sí, hazlo» en su aviso.
            if args.contains("--day-note-yes"), let note = store.dayNotes.notes.last {
                LocalNotificationService.shared.pendingNoteTap = .init(action: FocusAlerts.yesAction,
                    info: ["note": note.id.uuidString, "owner": FocusLocalStore.scopedStorageKey(for: "advice")])
            }
            // `--birthday-preview=0`: hoy cumple años alguien inventado; con otro número, en esos días.
            if let flag = args.first(where: { $0.hasPrefix("--birthday-preview=") }), store.birthdayBook.people.isEmpty,
               let days = Int(flag.dropFirst("--birthday-preview=".count)), let day = Calendar.current.date(byAdding: .day, value: days, to: Date()) {
                let parts = Calendar.current.dateComponents([.year, .month, .day], from: day)
                store.saveBirthday(Birthday(name: "Ana", month: parts.month ?? 1, day: parts.day ?? 1, year: (parts.year ?? 2026) - 29,
                                            relation: "hermana", likes: "el café y las plantas"))
            }
            if args.contains("--desk-preview"), store.tasks.isEmpty, store.events.isEmpty { previewDesk(in: store) }
            if args.contains("--errand-preview"), store.errands.isEmpty { previewErrands(in: store) }
            if args.contains("--handy-preview"), store.handyBook.isEmpty { store.previewHandy() }
            if let flag = args.first(where: { $0.hasPrefix("--session-preview=") }), store.sessions.session == nil, args.contains("--reset-fixture") {
                previewSession(String(flag.dropFirst("--session-preview=".count)), in: store)
            }
            if let flag = args.first(where: { $0.hasPrefix("--mode-preview=") }), store.events.isEmpty {
                previewMode(String(flag.dropFirst("--mode-preview=".count)), in: store)
            }
            // Ya dio el permiso: lee lo de anoche al abrir.
            if health != nil, args.contains("--health-on"), store.settings.usesHealth != true { Task { await store.useHealth(true) } }
            if isFirst, args.contains("--reminders-off") { store.settings.remindersEnabled = false }
            if let flag = args.first(where: { $0.hasPrefix("--tip-soon=") }), !tipRequested {
                tipRequested = true
                let seconds = Double(flag.dropFirst("--tip-soon=".count)) ?? 0
                Task { await deliverTip(in: store, after: seconds) }
            }
            // Con la bienvenida, el calendario llega cuando la persona lo pide.
            if args.contains("--calendar-preview"), !args.contains("--onboarding"), store.systemEvents.isEmpty {
                store.updateSettings { $0.showSystemCalendar = true }
                store.previewSystemCalendar()
                store.previewShelves()
            }
        }
        if args.contains("--ui-testing"), let preview = args.first(where: { $0.hasPrefix("--home-preview=") }) {
            let mode = String(preview.split(separator: "=").last ?? "")
            let today = Calendar.current.startOfDay(for: Date())
            // `--home-day=1`: la misma pantalla, mañana. En Año Nuevo y en Navidad Focus no propone nada, y hay pruebas que esperan su idea.
            let ahead = args.first { $0.hasPrefix("--home-day=") }.flatMap { Int($0.dropFirst("--home-day=".count)) } ?? 0
            let day = mode == "plan" ? usualDay : Calendar.current.date(byAdding: .day, value: ahead, to: today) ?? today
            // `--home-hour=23`: la misma pantalla a otra hora.
            let hour = args.first { $0.hasPrefix("--home-hour=") }.flatMap { Double($0.dropFirst("--home-hour=".count)) }
            NovaResponder.testReferenceDate = day.addingTimeInterval((hour ?? (mode == "overnight" ? 40.0 / 60 : 10)) * 3600)
            // Tareas y Agenda miran el mismo día que Hoy.
            if ahead != 0 { DayClock.shared.turn() }
            previewSync(in: store)
            if isFirst, mode == "calendar-permission" {
                // Presentation preference in the isolated QA store only. Never
                // request, grant or reset the device's actual calendar permission.
                store.settings.showSystemCalendar = true
            }
            if isFirst, mode == "guest" { store.previewGuestOffer(3) }
            if store.tasks.isEmpty && store.events.isEmpty && store.novaMessages.isEmpty {
                let count = ["three", "activities"].contains(mode) ? 3 : mode == "one" ? 1 : 0
                for title in ["Cerrar la propuesta", "Revisar el presupuesto", "Preparar la reunión"].prefix(count) {
                    _ = store.addTask(FocusTask(title: title, priority: .alta, dueDate: day))
                }
                // Más tareas y avisos de los que caben en «Lo importante», y nada en la agenda.
                if mode == "crowded" {
                    for title in ["Cerrar la propuesta", "Revisar el presupuesto", "Preparar la reunión", "Comprar pan", "Lavar el auto"] {
                        _ = store.addTask(FocusTask(title: title, priority: .alta, dueDate: day))
                    }
                    for (title, hour) in [("Llamar al banco", 7.0), ("Comprar medicamentos", 7.5), ("Regar las plantas", 8), ("Pagar la luz", 8.5), ("Escribirle a Ana", 9)] {
                        _ = store.addEvent(FocusEvent(title: title, startTime: day.addingTimeInterval(hour * 3600), section: .personal, isReminder: true))
                    }
                }
                if mode == "reminders" {
                    for (title, hour) in [("Llamar al banco QA", 11.0), ("Comprar medicamentos QA", 12.5)] {
                        _ = store.addEvent(FocusEvent(title: title, startTime: day.addingTimeInterval(hour * 3600), section: .personal, isReminder: true))
                    }
                }
                // Algo sin hora de término que empezó hace 17 minutos, y lo que sigue en 3.
                if mode == "handoff" {
                    for (title, minutes) in [("Estudiar matemáticas QA", 583.0), ("Jugar fútbol QA", 603)] {
                        let start = day.addingTimeInterval(minutes * 60)
                        _ = store.addEvent(FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(300), inferredDuration: true))
                    }
                }
                // Una clase de todos los días: Focus ofrece avisar antes, una vez para todas.
                if mode == "daily" {
                    let start = day.addingTimeInterval(19 * 3600)
                    _ = store.startSeries(.everyDay, like: FocusEvent(title: "Clase de yoga", startTime: start, endTime: start.addingTimeInterval(3600), section: .entrenamiento))
                    store.refreshHilanteInitiatives()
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
                // Algo con un lugar que está en un mapa: Focus ofrece avisar cuándo salir.
                if mode == "place" {
                    let start = day.addingTimeInterval(15.5 * 3600)
                    _ = store.addEvent(FocusEvent(title: "Dentista", startTime: start, endTime: start.addingTimeInterval(3600), section: .personal,
                                                  location: "Clínica Santa María"))
                }
                // A quién llamar y a quién escribirle: en una tarea, en una actividad y en un aviso.
                if mode == "people" {
                    for title in ["Llamar a Ana", "Escribirle a Diego", "Comprar pan"] { _ = store.addTask(FocusTask(title: title, priority: .alta, dueDate: day)) }
                    for (title, hour, isReminder) in [("Llamar al dentista", 11.5, false), ("Reunión con Paula", 15.0, false), ("Llamar a la mamá de Leo", 18.0, true)] {
                        let start = day.addingTimeInterval(hour * 3600)
                        _ = store.addEvent(FocusEvent(title: title, startTime: start, endTime: isReminder ? nil : start.addingTimeInterval(1800), section: .personal, isReminder: isReminder))
                    }
                }
                // Alguien que está en varias partes: una tarea, algo a solas, algo con otra persona, y lo que Focus sabe de ella.
                if mode == "person" {
                    for title in ["Llamar a Ana", "Comprar pan"] { _ = store.addTask(FocusTask(title: title, priority: .alta, dueDate: day)) }
                    for (title, hour) in [("Café con Ana", 16.0), ("Cena con Ana y Diego", 20.0)] {
                        let start = day.addingTimeInterval(hour * 3600)
                        _ = store.addEvent(FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(3600), section: .personal))
                    }
                    try? NovaMemoryStore.shared.answer(.gente, options: [], own: "Ana es tu prima")
                }
                // Avisos que dicen qué llevar, uno corto y uno largo.
                if mode == "noted" {
                    for (title, hour, section, note) in [("Yoga", 12.0, EventSection.entrenamiento, "Llevar la toalla"), ("Clase de inglés", 17, .estudio, "Llevar el libro nuevo y los apuntes de la última clase")] {
                        let start = day.addingTimeInterval(hour * 3600)
                        _ = store.addEvent(FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(3600), section: section,
                                                      reminderOffsets: [30, 0], reminderNotes: [note, ""]))
                    }
                }
                // Nada hoy: dos tareas sin apuro, tres cosas en la semana y una de todos los días.
                if mode == "free" {
                    func at(_ days: Int, _ hour: Double) -> Date { (Calendar.current.date(byAdding: .day, value: days, to: day) ?? day).addingTimeInterval(hour * 3600) }
                    _ = store.addTask(FocusTask(title: "Ordenar las fotos del viaje", priority: .media, category: .algunDia))
                    _ = store.addTask(FocusTask(title: "Renovar el pasaporte", priority: .media, category: .semana, dueDate: at(4, 0)))
                    for (title, days, hour, section) in [("Dentista", 1, 9.0, EventSection.personal), ("Cumpleaños de Tomás", 3, 20, .personal), ("Reunión de equipo", 5, 10.5, .reunion)] {
                        _ = store.addEvent(FocusEvent(title: title, startTime: at(days, hour), endTime: at(days, hour + 1), section: section))
                    }
                    for days in 1...6 { _ = store.addEvent(FocusEvent(title: "Tomar la vitamina", startTime: at(days, 8), section: .personal, isReminder: true)) }
                    try? NovaMemoryStore.shared.answer(.lugar, options: [], own: "Vives en Valparaíso, Chile")
                }
                // Lo de hoy ya pasó, y todo lo que viene es de mañana.
                if mode == "over" {
                    let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day
                    for (title, start, section) in [("Desayuno con Ana", day.addingTimeInterval(8 * 3600), EventSection.personal),
                                                    ("Ir al gimnasio", tomorrow.addingTimeInterval(7 * 3600), .entrenamiento),
                                                    ("Reunión de equipo", tomorrow.addingTimeInterval(10.5 * 3600), .reunion),
                                                    ("Cena en casa de Diego", tomorrow.addingTimeInterval(20 * 3600), .personal)] {
                        _ = store.addEvent(FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(3600), section: section))
                    }
                }
                // Son las 10:00 y lo de las 8:30 sigue sin partir. La reunión tiene su hora; lo último de la noche ya no alcanza.
                if mode == "late" {
                    let plans: [(String, Double, Double, EventSection)] = [
                        ("Estudiar historia", 8.5, 1.5, .estudio), ("Reunión de equipo", 11, 1, .reunion), ("Gimnasio", 12, 1, .entrenamiento),
                        ("Escribir el informe", 16, 2, .foco), ("Leer", 21, 1, .personal),
                    ]
                    for (title, hour, length, section) in plans {
                        let start = day.addingTimeInterval(hour * 3600)
                        _ = store.addEvent(FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(length * 3600), section: section))
                    }
                }
                // Son las 10:00, con cosas por hacer y ninguna con su hora: Focus arma el día completo. Con `--home-hour=20`, el de mañana.
                if mode == "plan" {
                    func at(_ days: Int, _ hour: Double) -> Date { (Calendar.current.date(byAdding: .day, value: days, to: day) ?? day).addingTimeInterval(hour * 3600) }
                    for (title, due, priority) in [("Escribir el informe", 0, TaskPriority.alta), ("Llamar al banco", 0, .media), ("Comprar pan", 0, .media), ("Pagar la luz", -1, .media), ("Peluquería", 0, .baja),
                                                   ("Preparar la presentación", 1, .alta), ("Comprar el regalo de Ana", 1, .media), ("Retirar el paquete", 3, .media)] {
                        _ = store.addTask(FocusTask(title: title, priority: priority, dueDate: at(due, 0)))
                    }
                    for (title, days, hour, length, section) in [("Reunión de equipo", 0, 11.0, 1.0, EventSection.reunion), ("Almuerzo con Diego", 0, 13, 1, .personal), ("Clase de inglés", 0, 18, 1, .estudio), ("Dentista", 1, 16, 1, .personal)] {
                        _ = store.addEvent(FocusEvent(title: title, startTime: at(days, hour), endTime: at(days, hour + length), section: section))
                    }
                }
                // Son las 00:40: la fiesta de anoche sigue hasta las 4, y el aviso de anoche ya no es de hoy.
                if mode == "overnight" {
                    let last = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day
                    _ = store.addEvent(FocusEvent(title: "Fiesta de fin de año", startTime: last.addingTimeInterval(22 * 3600), endTime: day.addingTimeInterval(4 * 3600), section: .personal))
                    _ = store.addEvent(FocusEvent(title: "Regar las plantas", startTime: last.addingTimeInterval(20 * 3600), section: .personal, isReminder: true))
                    _ = store.addEvent(FocusEvent(title: "Almuerzo con la Fran", startTime: day.addingTimeInterval(14 * 3600), endTime: day.addingTimeInterval(16 * 3600), section: .personal))
                }
                // Va en la mitad de un viaje, otro terminó ayer y mañana hay algo de todo el día. Quedan como tareas, con hasta cuándo en el nombre.
                if mode == "trip" {
                    func after(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: day) ?? day }
                    func until(_ last: Date, from first: Date) -> String {
                        let words = DateFormatter()
                        words.locale = Locale(identifier: "es_CL")
                        words.dateFormat = Calendar.current.isDate(first, equalTo: last, toGranularity: .month) ? "EEEE d" : "EEEE d 'de' MMMM"
                        return "hasta el \(words.string(from: last))"
                    }
                    for (title, from, to) in [("Viaje a La Serena", -2, 3), ("Hotel en Valdivia", -6, -1)] {
                        _ = store.addTask(FocusTask(title: "\(title), \(until(after(to), from: after(from)))", dueDate: after(from)))
                    }
                    _ = store.addTask(FocusTask(title: "Excursión, todo el día", dueDate: after(1)))
                    _ = store.addTask(FocusTask(title: "Regar las plantas", dueDate: after(-1)))
                }
                // Dos cosas que se cruzan, y una jornada entera que no cuenta.
                if mode == "clash" {
                    for (title, hour, length, section) in [("Trabajo", 9.0, 9.0, EventSection.foco), ("Clase de yoga", 18.5, 1, .entrenamiento), ("Cena con Diego", 19, 2, .personal)] {
                        let start = day.addingTimeInterval(hour * 3600)
                        _ = store.addEvent(FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(length * 3600), section: section))
                    }
                }
                // Nombres que ocupan dos líneas al lado de uno corto, y una tarea con pasos.
                if mode == "long" {
                    for title in ["Pagar la cuenta de la luz", "Preparar la presentación de historia del martes", "Comprar los pasajes para el viaje de febrero con todos"] {
                        _ = store.addTask(FocusTask(title: title, priority: .alta, dueDate: day))
                    }
                    _ = store.addTask(FocusTask(title: "Llevar el auto al taller y pedir la hora de la próxima revisión", priority: .media, category: .semana,
                                                dueDate: Calendar.current.date(byAdding: .day, value: 12, to: day),
                                                subtasks: ["Buscar el papel de la última revisión", "Preguntar cuánto se demoran"].map { FocusSubtask(title: $0) }))
                }
                // Un día variado: cada cosa con su dibujo.
                if mode == "drawings" {
                    let plans: [(String, Double, EventSection)] = [
                        ("Reunión de equipo", 10.5, .reunion), ("Almuerzo con la Fran", 13, .personal), ("Dentista", 15.5, .personal),
                        ("Buscar a mi hermano", 17, .personal), ("Fútbol", 20, .entrenamiento), ("Cumpleaños de Tomás", 21.5, .personal),
                    ]
                    for (title, hour, section) in plans {
                        let start = day.addingTimeInterval(hour * 3600)
                        _ = store.addEvent(FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(3600), section: section))
                    }
                    for title in ["Pagar la cuenta de la luz", "Comprar pan", "Ordenar ideas sueltas"] {
                        _ = store.addTask(FocusTask(title: title, priority: .media, dueDate: day))
                    }
                }
                if ["agenda", "activities"].contains(mode) {
                    _ = store.addEvent(FocusEvent(title: "Reunión de equipo", startTime: day.addingTimeInterval(10.5 * 3600),
                        endTime: day.addingTimeInterval(11 * 3600), section: .reunion))
                }
            }
        }
        // Una sola vez: al cerrar una hoja, iOS 18 vuelve a pasar por aquí, y el ejemplo volvía encima de lo que la prueba ya había resuelto.
        guard args.contains("--ui-testing"), let flag = args.first(where: { $0.hasPrefix("--hilante-preview=") }),
              store.novaMessages.isEmpty, !isPrepared else { return }
        isPrepared = true
        let mode = String(flag.split(separator: "=").last ?? "")
        if ["receipt", "proposal", "error"].contains(mode) {
            store.novaMessages = [NovaMessage(role: .user, content: "QA · Hoy tengo fútbol a las 21:00")]
            store.receiveNovaResult(result(mode: mode == "proposal" ? .proposal : .chatWithAction,
                                           blocked: mode == "error"), userText: "Hoy tengo fútbol a las 21:00")
            return
        }
        if mode == "limit" {
            store.novaMessages = [NovaMessage(role: .user, content: "Dentista el jueves a las 11")]
            store.previewOutOfMessages("Dentista el jueves a las 11")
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
        if mode == "long" {
            let ask = "Queremos mudarnos en marzo y necesito que me ayudes a decidir. Somos cuatro, con dos niños que van al colegio en el centro. " +
                String(repeating: "Trabajo cerca de la estación, no tenemos auto y nos gustaría que quedara cerca de un parque, con tres piezas y sin pasar de setecientos mil al mes. ", count: 9) + "¿Qué harías tú?"
            store.novaMessages[0] = NovaMessage(role: .user, content: ask)
        }
        FocusLocalStore.saveSync(store.novaMessages, forKey: .novaMessages)
    }
}
#endif
