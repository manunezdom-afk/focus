import AVFoundation
import SwiftUI

/// Dictar dentro del campo, sin otra pantalla: lo que se dice aparece palabra por
/// palabra donde está el cursor, en gris mientras el iPhone todavía puede corregirlo.
/// Lo que ya estaba escrito no se toca, y nada se envía hasta tocar «Enviar».
@MainActor
final class FieldDictation: ObservableObject {
    enum Phase { case off, opening, listening, finishing }
    enum Event {
        /// El campo cambió por el dictado.
        case wrote(String)
        /// Terminó: desde aquí el texto vuelve a ser de quien escribe.
        case ended
        /// «Enviar» se tocó con el micrófono abierto, y ya llegaron las últimas palabras.
        case send(String)
    }

    let service: NovaLiveService
    @Published private(set) var phase = Phase.off
    @Published private(set) var isSending = false
    /// Lo que hay que decir cuando ya no se está dictando.
    @Published private(set) var message: String?
    @Published private(set) var needsSettings = false
    weak var input: HilanteTextInput.ComposerTextView?

    var isActive: Bool { phase != .off }
    /// Un toque sin querer molesta; perder un minuto de dictado no puede pasar sin preguntar.
    var isLong: Bool { service.transcript.split(whereSeparator: \.isWhitespace).count >= 12 }

    private var place = DictationPlace(in: "")
    private(set) var shown = DictatedText()
    private var limit = Int.max
    /// `false` cuando la persona puso el cursor en otra parte: ahí se queda.
    private var movesCaret = true
    /// Se dejó de escuchar porque el mensaje no admite más, aunque al final quede más corto.
    private var filled = false
    /// La pantalla del campo se fue antes de terminar: lo dictado puede no tener dónde verse.
    private(set) var hasLeft = false
    private var report: (Event) -> Void = { _ in }
    private var opening: Task<Void, Never>?
    /// Con Focus oculta, iOS la dejaría quieta antes de que lleguen las últimas palabras.
    private var extraTime: BackgroundTime?

    static let hint = "Di lo que necesitas"
    static let full = "Este mensaje ya está completo. Envíalo y dicta el resto en otro."
    static let denied = "Activa Micrófono y Reconocimiento de voz para dictar. También puedes escribir aquí."
    static let missed = "El micrófono todavía se estaba abriendo. Inténtalo otra vez."
    static let unheard = "No entendí lo que dijiste, así que no lo envié. Díctalo otra vez o envíalo así."

    init(service: NovaLiveService? = nil) {
        #if DEBUG
        self.service = service ?? VoicePreview.service() ?? NovaLiveService()
        #else
        self.service = service ?? NovaLiveService()
        #endif
        self.service.onState = { [weak self] _, state in self?.follow(state) }
        self.service.onHeard = { [weak self] in self?.write() }
    }

    // MARK: Empezar y terminar

    /// `limit`: con ese largo deja de escuchar, para que el mensaje siempre se pueda enviar.
    func start(in text: String, limit: Int = .max, report: @escaping (Event) -> Void) {
        guard phase == .off else { return }
        // Al cerrarse, el dictado del teclado puede dejar un último cambio: vale el texto que queda.
        let typing = input?.isFirstResponder == true
        input?.closeSystemDictation()
        place = DictationPlace(in: typing ? input?.text ?? text : text, at: typing ? input?.selectedRange : nil)
        shown = place.filled(with: "", settled: 0)
        self.limit = limit
        self.report = report
        movesCaret = true
        filled = false
        hasLeft = false
        dismissMessage()
        guard shown.text.utf16.count < limit else { message = Self.full; return }
        // Con el micrófono abierto iOS calla las vibraciones: esta es la señal de que empezó.
        HapticManager.shared.tick()
        phase = .opening
        input?.beginDictation(shown, meter: service.meter)
        opening = Task { [service] in await service.beginDictation() }
    }

    /// Deja de escuchar. Las últimas palabras llegan un instante después.
    func stop() {
        if phase == .opening { cancel() } else { service.stop() }
    }

    func send() {
        guard isActive else { return }
        isSending = true
        service.stop()
    }

    /// Se arrepintió de enviarlo: lo dictado queda en el campo.
    func holdSend() { isSending = false }

    /// Como si nunca se hubiera dictado: vuelve lo que había antes.
    func cancel() {
        guard isActive else { return }
        shown = place.filled(with: "", settled: 0)
        input?.show(shown, movingCaret: movesCaret, last: true)
        end()
        service.cancel()
        report(.wrote(shown.text))
        report(.ended)
    }

    /// Lo que estaba escrito ya salió o se descartó: ni queda ni vuelve al arrepentirse.
    func forgetOriginal(_ text: String) {
        guard isActive, place.original.trimmingCharacters(in: .whitespacesAndNewlines) == text else { return }
        place = DictationPlace(in: "")
        write()
    }

    /// Al salir de la pantalla o de la app el micrófono se cierra. Lo dicho queda, y si se
    /// había tocado «Enviar» sale entero: las últimas palabras llegan un instante después.
    func leave(_ reason: NovaLiveService.Interruption) {
        hold?.cancel()
        hasLeft = true
        // Todavía no escuchaba: que no empiece cuando ya no se ve.
        guard phase != .opening else { return cancel() }
        service.pauseForInterruption(reason)
        if reason == .background, isActive, extraTime == nil { extraTime = BackgroundTime("Terminar el dictado") }
    }

    func dismissMessage() {
        if message != nil { message = nil }
        if needsSettings { needsSettings = false }
    }

    // MARK: La persona usa el campo mientras dicta

    /// Escribió: vale lo que tiene a la vista, y lo que venía en camino ya no entra.
    func typed() {
        guard isActive else { return }
        end()
        service.cancel()
        report(.ended)
    }

    /// Tocó el texto para corregirlo: se deja de escuchar y el cursor se queda donde lo puso.
    func touched() {
        guard isActive, movesCaret else { return }
        movesCaret = false
        input?.releaseCaret()
        switch phase {
        case .opening:
            // Todavía no hay nada dictado: vale lo que se ve, también la letra que se acaba de escribir.
            if let now = input?.text, now != shown.text { report(.wrote(now)) }
            typed()
        case .listening: stop()
        case .finishing, .off: break
        }
    }

    /// Al cerrarse, el teclado corrige la última palabra escrita. Eso no es escribir: se sigue
    /// escuchando. `false` si el cambio tocó lo dictado.
    func corrected(_ text: String) -> Bool {
        guard isActive, let moved = place.corrected(shown, to: text) else { return false }
        let next = moved.filled(with: service.transcript, settled: service.settled)
        guard next.text == text else { return false }
        place = moved
        shown = next
        input?.show(next, movingCaret: movesCaret, last: true)
        report(.wrote(text))
        return true
    }

    // MARK: El botón del micrófono

    /// Un toque empieza y otro termina. Mantenerlo apretado es hablar mientras se aprieta.
    private var hold: Task<Void, Never>?
    /// `false`: empezó con el dedo puesto, pero todavía puede ser un toque lento.
    private(set) var isHolding = false
    private var ignoresTap = false

    func pressed(_ down: Bool, start: @escaping () -> Void) {
        hold?.cancel()
        hold = nil
        if down {
            ignoresTap = false
            isHolding = false
            guard phase == .off else { return }
            hold = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, let self, self.phase == .off else { return }
                self.ignoresTap = true
                start()
                // Un toque lento no es hablar apretando: sigue escuchando. El rato se cuenta de a poco y no con el
                // reloj: con el iPhone ocupado, soltar se atiende tarde y un toque corto parecía largo.
                for _ in 0..<7 {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard !Task.isCancelled else { return }
                }
                self.isHolding = true
            }
        } else if isHolding {
            isHolding = false
            // Con la pregunta de los permisos en pantalla, soltar no es terminar.
            guard !service.isAskingPermission else { return }
            // Si todavía no escuchaba, lo que dijo no alcanzó a entrar: hay que decírselo.
            let missed = phase == .opening
            stop()
            if missed { message = Self.missed }
        }
    }

    func tapped(start: () -> Void) {
        guard !ignoresTap else { ignoresTap = false; return }
        if isActive { stop() } else { start() }
    }

    // MARK: Lo que pasa mientras escucha

    private func follow(_ state: NovaLiveService.State) {
        // Hablar un rato no toca la pantalla: sin esto el iPhone se bloquea y corta el dictado.
        UIApplication.shared.isIdleTimerDisabled = state == .listening
        guard isActive else { return }
        switch state {
        case .requestingPermissions: move(to: .opening)
        case .listening: move(to: .listening)
        case .processing: move(to: .finishing)
        case .idle: finish(service.notice)
        case .denied: finish(Self.denied, settings: true)
        case .error(let reason): finish(reason)
        }
    }

    private func move(to next: Phase) {
        guard phase != next else { return }
        phase = next
        input?.dictationPhase = next
    }

    private func write(last: Bool = false) {
        guard isActive else { return }
        let next = place.filled(with: service.transcript, settled: service.settled)
        guard last || next != shown else { return }
        let isNew = next.text != shown.text
        input?.noticeCaret()
        shown = next
        input?.show(next, movingCaret: movesCaret, last: last)
        if isNew { report(.wrote(next.text)) }
        if isFull { filled = true; service.stop() }
    }

    private var isFull: Bool { shown.text.utf16.count >= limit }

    private func finish(_ reason: String?, settings: Bool = false) {
        write(last: true)
        let text = shown.text, isEmpty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        // Habló y no se entendió nada: enviar solo lo que ya estaba escrito sería mandar la mitad.
        let isUnheard = isSending && !isEmpty && service.transcript.isEmpty && service.heardVoice
        let sends = isSending && !isEmpty && !isUnheard
        end()
        if !sends {
            message = isUnheard ? Self.unheard : reason ?? (filled ? Self.full : nil)
            needsSettings = settings
            if reason != nil, service.transcript.isEmpty { HapticManager.shared.warning() } else { HapticManager.shared.tick() }
            // Con el micrófono ya cerrado: el aviso o, si todo salió bien, lo que se escribió.
            UIAccessibility.post(notification: .announcement, argument: message ?? service.transcript)
        }
        report(.ended)
        if sends { report(.send(text)) }
    }

    private func end() {
        phase = .off
        isSending = false
        opening?.cancel()
        opening = nil
        input?.endDictation()
        // Al final de todo: guardar o enviar lo dictado todavía necesita ese tiempo.
        if let extraTime { Task { extraTime.end() } }
        extraTime = nil
    }
}

// MARK: - Dónde va lo dictado

/// Lo que muestra el campo mientras se dicta.
struct DictatedText: Equatable {
    var text = ""
    /// El tramo dictado, en UTF-16.
    var range = NSRange(location: 0, length: 0)
    /// Hasta dónde, dentro de ese tramo, ya no va a cambiar.
    var settled = 0
}

/// El lugar del texto donde se empezó a dictar: el cursor o, con el teclado
/// cerrado, el final. Lo seleccionado se reemplaza, pero solo al llegar palabras.
struct DictationPlace: Equatable {
    let original: String
    private let before: String
    private let after: String

    init(in text: String, at selection: NSRange? = nil) {
        original = text
        let all = text as NSString
        let start = min(selection?.location ?? all.length, all.length)
        before = all.substring(to: start)
        after = all.substring(from: min(start + (selection?.length ?? 0), all.length))
    }

    private init(original: String, before: String, after: String) {
        self.original = original
        self.before = before
        self.after = after
    }

    /// El mismo lugar, después de un cambio que quedó entero antes o después de lo dictado.
    func corrected(_ shown: DictatedText, to text: String) -> DictationPlace? {
        let old = shown.text as NSString, new = text as NSString, whole = original as NSString
        let cut = HilanteTextInput.ComposerTextView.difference(old, new).old
        let head = before.utf16.count, tail = after.utf16.count, grown = new.length - old.length
        if NSMaxRange(cut) <= head {
            let fixed = new.substring(to: head + grown)
            return DictationPlace(original: fixed + whole.substring(from: head), before: fixed, after: after)
        }
        if cut.location >= old.length - tail {
            let fixed = new.substring(from: old.length - tail)
            return DictationPlace(original: whole.substring(to: whole.length - tail) + fixed, before: before, after: fixed)
        }
        return nil
    }

    func filled(with words: String, settled: Int) -> DictatedText {
        guard !words.isEmpty else {
            return DictatedText(text: original, range: NSRange(location: before.utf16.count, length: 0))
        }
        let phrase = VoiceTranscript.continuing(before, with: words)
        var head = before
        if let last = before.last, !last.isWhitespace, !"(«“¿¡".contains(last) {
            // Al final de lo escrito se une igual que dos frases dictadas; en medio, un espacio.
            head += after.allSatisfy(\.isWhitespace) ? VoiceTranscript.glue(after: before) : " "
        }
        let gap = after.first.map { $0.isWhitespace || ",.;:!?…)»”".contains($0) } ?? true ? "" : " "
        return DictatedText(text: head + phrase + gap + after,
                            range: NSRange(location: head.utf16.count, length: phrase.utf16.count),
                            settled: min(settled, phrase.utf16.count))
    }
}

// MARK: - La tinta

/// Cada palabra dictada aparece suave y en gris, y se afirma cuando ya no va a cambiar.
struct DictationInk {
    struct Word {
        var range: NSRange
        /// Cuándo empezó a verse.
        var born: TimeInterval
        /// Cuándo dejó de estar en duda.
        var firm: TimeInterval?
    }
    static let appearing = 0.5, settling = 0.45
    /// Entre una palabra y la siguiente. Si llegan muchas juntas, la última no espera más que `longestWait`.
    static let step = 0.09, longestWait = 0.9
    private(set) var words: [Word] = []

    /// `calm`: sin transiciones, para «Reducir movimiento» y para textos muy largos.
    mutating func follow(_ dictated: DictatedText, at now: TimeInterval, calm: Bool = false) {
        let text = dictated.text as NSString, end = NSMaxRange(dictated.range)
        var next: [Word] = [], from = dictated.range.location
        while from < end {
            let gap = text.rangeOfCharacter(from: .whitespacesAndNewlines, range: NSRange(location: from, length: end - from))
            let stop = gap.location == NSNotFound ? end : gap.location
            if stop > from {
                let known = next.count < words.count ? words[next.count] : nil
                let isFirm = stop - dictated.range.location <= dictated.settled
                // Entran una tras otra, también cuando llegan varias de golpe o antes de que
                // se vea la anterior.
                let queued = next.last.map { max(now, $0.born + Self.step) } ?? now
                let born = known?.born ?? (calm ? now - 1 : min(queued, now + Self.longestWait))
                next.append(Word(range: NSRange(location: from, length: stop - from), born: born,
                                 firm: isFirm ? known?.firm ?? (calm ? now - 1 : max(now, born)) : nil))
            }
            from = gap.location == NSNotFound ? end : NSMaxRange(gap)
        }
        words = next
    }

    static func look(of word: Word, at now: TimeInterval) -> (opacity: Double, firmness: Double) {
        func done(_ since: TimeInterval, _ length: Double) -> Double {
            let t = min(max((now - since) / length, 0), 1)
            // Empieza y termina despacio.
            return t * t * (3 - 2 * t)
        }
        return (done(word.born, appearing), word.firm.map { done($0, settling) } ?? 0)
    }
}

/// Escribe en el campo con el teclado abierto o cerrado, y dibuja el cursor que sube y
/// baja con la voz. Vive lo que dura el dictado y el instante en que se seca la tinta.
@MainActor
final class DictationPen {
    private weak var view: HilanteTextInput.ComposerTextView?
    private let meter: VoiceMeter
    private let bar = UIView()
    /// Se mueve y no cambia de tamaño: la barra se estira adentro. Si cambiara, iOS mediría
    /// el texto entero en cada cuadro.
    private let holder = UIView()
    private var ink = DictationInk()
    private var clock: Ticker?
    private var shown = DictatedText()
    private var target = CGRect.zero
    private var x: CGFloat = 0
    private var level: CGFloat = 0
    /// La última vez que se pintó: lo que ya estaba terminado entonces no se repite.
    private var paintedAt = -TimeInterval.infinity
    var phase = FieldDictation.Phase.opening
    private(set) var isDrying = false
    /// La persona tomó el cursor: el suyo se ve y esta barra se va.
    var isYielding = false

    private static let solid = UIColor.label
    static let provisional = UIColor { traits in
        guard traits.accessibilityContrast != .high else { return .secondaryLabel.resolvedColor(with: traits) }
        return traits.userInterfaceStyle == .dark ? UIColor(red: 0.50, green: 0.55, blue: 0.65, alpha: 1)
                                                  : UIColor(red: 0.41, green: 0.455, blue: 0.555, alpha: 1)
    }
    /// Volver a pintar un texto muy largo en cada cuadro cuesta más de lo que aporta.
    private static let longest = 900

    init(in view: HilanteTextInput.ComposerTextView, meter: VoiceMeter) {
        self.view = view
        self.meter = meter
        bar.backgroundColor = UIColor(Theme.Colors.focusAccent)
        bar.layer.cornerRadius = 1.5
        bar.alpha = 0
        holder.isUserInteractionEnabled = false
        holder.addSubview(bar)
        view.addSubview(holder)
        clock = Ticker { [weak self] now in
            guard let self else { return false }
            return self.step(at: now)
        }
    }

    var end: Int { NSMaxRange(shown.range) }
    /// Hasta dónde se ve ya: el cursor acompaña a las palabras, no se les adelanta.
    private var visibleEnd: Int {
        let now = CACurrentMediaTime()
        return ink.words.last { $0.born <= now }.map { min(NSMaxRange($0.range), end) } ?? shown.range.location
    }
    private var aimedAt = -1
    private var isCalm: Bool { UIAccessibility.isReduceMotionEnabled || shown.text.utf16.count > Self.longest }

    /// Las palabras cuyo texto cambió desde `location` se pintan de nuevo.
    func follow(_ next: DictatedText, changedFrom location: Int?) {
        shown = next
        let now = CACurrentMediaTime()
        ink.follow(next, at: now, calm: isCalm)
        // Sin transiciones, lo que se afirma se pinta aquí: ningún cuadro lo hará después.
        paint(at: now, from: isCalm ? next.range.location : location)
        aim()
    }

    /// Terminó el dictado: lo que falta por aparecer aparece, y el cursor se va.
    func dry() {
        isDrying = true
        ink.follow(DictatedText(text: shown.text, range: shown.range, settled: shown.range.length),
                   at: CACurrentMediaTime(), calm: isCalm)
    }

    func remove() {
        clock?.stop()
        clock = nil
        holder.removeFromSuperview()
    }

    /// Dónde va el cursor. Dentro de la misma línea se desliza; a otra línea, salta.
    func aim() {
        aimedAt = ink.words.isEmpty ? end : visibleEnd
        guard let view, let end = view.position(from: view.beginningOfDocument, offset: aimedAt) else { return }
        let rect = view.caretRect(for: end)
        guard rect.minY.isFinite, rect.height.isFinite, rect.height > 0 else { return }
        let next = CGRect(x: min(max(rect.minX, 0), max(view.bounds.width - 3, 0)), y: rect.minY, width: 3, height: rect.height)
        if abs(next.midY - target.midY) > 1 || UIAccessibility.isReduceMotionEnabled || bar.alpha == 0 { x = next.minX }
        target = next
    }

    private func step(at now: TimeInterval) -> Bool {
        guard let view else { return false }
        // Fuera de la pantalla no se dibuja, pero las últimas palabras todavía pueden llegar.
        guard view.window != nil else {
            if isDrying { view.finishDrying() }
            return !isDrying
        }
        view.noticeCaret()
        paint(at: now, from: nil)
        if !ink.words.isEmpty, visibleEnd != aimedAt { aim() }
        let still = UIAccessibility.isReduceMotionEnabled
        x += (target.minX - x) * 0.2
        let voice = phase == .listening && !still ? CGFloat(meter.level(at: now)) : 0
        level += (voice - level) * 0.2
        let breath = still ? 1 : 0.6 + 0.4 * sin(now * 2 * .pi / 1.4)
        let light: CGFloat = isDrying || isYielding ? 0 : phase == .listening ? 1 : phase == .opening ? breath : 0.45
        bar.alpha += (light - bar.alpha) * (still ? 1 : 0.25)
        if holder.bounds.size != target.size { holder.bounds.size = target.size }
        holder.center = CGPoint(x: x + target.width / 2, y: target.midY)
        // La voz se ve en las ondas de arriba: aquí apenas respira con ella.
        let height = still ? target.height : target.height * min(0.7 + 0.4 * level, 1)
        bar.frame = CGRect(x: 0, y: (target.height - height) / 2, width: target.width, height: height)
        guard isDrying, bar.alpha < 0.02, ink.words.allSatisfy({ isDone($0, at: now) }) else { return true }
        view.finishDrying()
        return false
    }

    private func isDone(_ word: DictationInk.Word, at now: TimeInterval) -> Bool {
        let look = DictationInk.look(of: word, at: now)
        return look.opacity >= 1 && (word.firm == nil || look.firmness >= 1)
    }

    private func paint(at now: TimeInterval, from location: Int?) {
        guard let view, view.markedTextRange == nil, NSMaxRange(shown.range) <= view.textStorage.length else { return }
        let pending = ink.words.filter { word in
            location.map { NSMaxRange(word.range) > $0 } == true || !isDone(word, at: paintedAt)
        }
        paintedAt = now
        guard !pending.isEmpty else { return }
        view.textStorage.beginEditing()
        for word in pending {
            view.textStorage.addAttribute(.foregroundColor, value: color(of: word, at: now, for: view.traitCollection), range: word.range)
        }
        view.textStorage.endEditing()
    }

    private func color(of word: DictationInk.Word, at now: TimeInterval, for traits: UITraitCollection) -> UIColor {
        let (opacity, firmness) = DictationInk.look(of: word, at: now)
        if opacity >= 1, firmness >= 1 { return Self.solid }
        if opacity >= 1, firmness <= 0 { return Self.provisional }
        var from = (r: CGFloat(0), g: CGFloat(0), b: CGFloat(0), a: CGFloat(0)), to = from
        Self.provisional.resolvedColor(with: traits).getRed(&from.r, green: &from.g, blue: &from.b, alpha: &from.a)
        Self.solid.resolvedColor(with: traits).getRed(&to.r, green: &to.g, blue: &to.b, alpha: &to.a)
        let t = CGFloat(firmness)
        return UIColor(red: from.r + (to.r - from.r) * t, green: from.g + (to.g - from.g) * t,
                       blue: from.b + (to.b - from.b) * t, alpha: CGFloat(opacity))
    }

    /// El reloj de la pantalla retiene a quien avisa: aquí avisa un tercero, y se
    /// detiene solo si quien dibujaba ya no existe.
    private final class Ticker: NSObject {
        private var link: CADisplayLink?
        private let tick: @MainActor (TimeInterval) -> Bool

        init(_ tick: @escaping @MainActor (TimeInterval) -> Bool) {
            self.tick = tick
            super.init()
            let link = CADisplayLink(target: self, selector: #selector(step))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        func stop() { link?.invalidate(); link = nil }
        @objc private func step(_ link: CADisplayLink) {
            if !MainActor.assumeIsolated({ tick(link.targetTimestamp) }) { stop() }
        }
    }
}

// MARK: - Lo que se ve sobre el texto

/// Una línea dentro del mismo campo: dice que escucha y permite arrepentirse. Queda
/// arriba del texto: así los botones no se mueven bajo el dedo.
struct DictationRow: View {
    @ObservedObject var dictation: FieldDictation
    @ObservedObject var service: NovaLiveService
    @State private var asksFirst = false
    /// Abrir o terminar está tardando: ahí sí hay que decirlo.
    @State private var isSlow = false
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ dictation: FieldDictation) {
        self.dictation = dictation
        service = dictation.service
    }

    static func isNeeded(_ dictation: FieldDictation) -> Bool { dictation.isActive || dictation.message != nil }

    var body: some View {
        Group {
            if let message = dictation.message, !dictation.isActive { notice(message) } else { live }
        }
        .padding(.leading, 8)
        .padding(.bottom, 4)
        // Este campo no se desliza: con letra más grande, el aviso y su X quedaban fuera de la pantalla.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        // La pregunta es de este dictado: si termina solo, no queda pendiente para el próximo.
        .onChange(of: dictation.isActive) { _, active in if !active { asksFirst = false } }
        .task(id: dictation.phase) {
            isSlow = false
            guard dictation.phase == .opening || dictation.phase == .finishing else { return }
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { isSlow = true }
        }
    }

    private var live: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ZStack(alignment: .leading) {
                if showsWave {
                    VoiceWaveView(meter: service.meter, phase: dictation.phase)
                        .frame(height: 26).frame(maxWidth: .infinity)
                        .accessibilityElement().accessibilityLabel(status)
                        .accessibilityAddTraits([.isStaticText, .updatesFrequently]).accessibilityIdentifier("voice.status")
                        .transition(.page())
                } else {
                    Text(status)
                        .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.updatesFrequently).accessibilityIdentifier("voice.status")
                        .transition(.page())
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: showsWave)
            // Un dictado largo que ya está terminando queda en el campo: no hay tiempo de preguntar.
            if dictation.phase != .finishing || dictation.isSending || !dictation.isLong { cancel }
        }
        .frame(minHeight: 44)
    }

    /// Las ondas dicen que escucha mejor que un texto. Con «Reducir movimiento», al pedir un
    /// permiso, al enviar o cuando algo tarda, se lee qué pasa.
    private var showsWave: Bool {
        !reduceMotion && !isSlow && !dictation.isSending && !service.isAskingPermission
    }

    private var cancel: some View {
        Button {
            if !dictation.isLong { dictation.cancel() }
            // Ya no escucha: preguntar daba tiempo a que saliera igual.
            else if dictation.isSending { dictation.holdSend() }
            else { asksFirst = true }
        } label: {
            // Debajo de «Te escucho» empieza en la misma línea.
            Text("Cancelar").font(.subheadline.weight(.medium))
                .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 0 : 10).focusTapTarget()
        }
        .buttonStyle(.plain).foregroundStyle(Theme.Colors.focusAccent)
        .accessibilityLabel("Cancelar dictado").accessibilityIdentifier("voice.cancel")
        .confirmationDialog("¿Qué hago con lo que dictaste?", isPresented: $asksFirst, titleVisibility: .visible) {
            Button("Guardarlo para después") { dictation.stop() }
            Button("Descartarlo", role: .destructive) { dictation.cancel() }
            Button("Seguir dictando", role: .cancel) {}
        }
    }

    private func notice(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(message)
                    .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("voice.error")
                if dictation.needsSettings {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: { Text("Abrir Ajustes del iPhone").font(.subheadline.weight(.medium)).focusTapTarget() }
                        .buttonStyle(.plain).foregroundStyle(Theme.Colors.focusAccent)
                        .accessibilityIdentifier("voice.settings")
                }
            }
            .padding(.top, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { dictation.dismissMessage() } label: {
                Image(systemName: "xmark").font(.footnote.weight(.semibold)).focusTapTarget(minWidth: 44)
            }
            .buttonStyle(.plain).foregroundStyle(Theme.Colors.textSecondary)
            .accessibilityLabel("Cerrar aviso").accessibilityIdentifier("voice.dismiss")
        }
    }

    private var status: String {
        switch dictation.phase {
        case .off: return ""
        case .opening: return service.isAskingPermission ? "Permite usar el micrófono" : "Abriendo el micrófono…"
        case .listening: return service.isPausedForSilence ? "Sigue a tu ritmo" : "Te escucho"
        case .finishing: return dictation.isSending ? "Enviando…" : "Terminando de escribir…"
        }
    }
}

/// El mismo botón empieza y termina. También sirve mantenerlo apretado mientras se habla.
struct DictationButton: View {
    @ObservedObject var dictation: FieldDictation
    let identifier: String
    let start: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button { dictation.tapped(start: start) } label: {
            // Un fundido simple: el efecto propio de los símbolos prepara la tarjeta gráfica
            // la primera vez, justo al tocar, y la pantalla se detenía un instante.
            ZStack {
                icon("mic", size: 20, shown: !dictation.isActive)
                icon("stop.fill", size: 17, shown: dictation.isActive)
            }
            .frame(width: 44, height: 44)
            .background(dictation.isActive ? Theme.Colors.focusAccentSoft : .clear, in: Circle())
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: dictation.isActive)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressReportingStyle { dictation.pressed($0, start: start) })
        .foregroundStyle(dictation.isActive ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
        .opacity(dictation.phase == .finishing ? 0.5 : 1)
        .accessibilityLabel(dictation.isActive ? "Terminar dictado" : "Dictar")
        .accessibilityHint(dictation.isActive ? "Deja de escuchar y conserva el texto" : "Escribe en el campo lo que vas diciendo")
        // VoiceOver se calla al tocarlo: si no, su voz entraría en el dictado.
        .accessibilityAddTraits(.startsMediaSession)
        .accessibilityIdentifier(dictation.isActive ? "voice.stop" : identifier)
    }

    private func icon(_ name: String, size: CGFloat, shown: Bool) -> some View {
        Image(systemName: name).font(.system(size: size, weight: .medium))
            .opacity(shown ? 1 : 0).scaleEffect(shown || reduceMotion ? 1 : 0.7)
    }
}

private struct PressReportingStyle: ButtonStyle {
    let changed: (Bool) -> Void
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .onChange(of: configuration.isPressed) { _, down in changed(down) }
    }
}

#if DEBUG
/// `--voice-preview=…`: el dictado completo con un micrófono y un reconocedor de
/// mentira. No abre audio ni llama a ningún modelo; solo en pruebas de pantalla.
@MainActor
enum VoicePreview {
    private static let phrase = "Hoy tengo fútbol a las 21:00"
    private static let list = ["Mañana a las 10 tengo dentista", "Después a las 12 tengo que ir al banco", "A las 2 almuerzo con mi mamá",
                               "El jueves a las 9 de la noche partido de fútbol", "El viernes a las 9 clase de inglés",
                               "También tengo que comprar pan leche y huevos", "Y el sábado a las 8 cumpleaños de la Vale"]

    static func service() -> NovaLiveService? {
        guard CommandLine.arguments.contains("--ui-testing"),
              let mode = CommandLine.arguments.first(where: { $0.hasPrefix("--voice-preview=") })?.dropFirst(16) else { return nil }
        let microphone = Microphone(isQuiet: mode == "silence")
        let service = NovaLiveService(
            permissions: .init(currentStatus: { mode == "denied" ? .denied : .authorized }, requestSpeech: { true }, requestMicrophone: { true }),
            microphone: .init(open: { _, onSound in microphone.open(onSound); return .success(AVAudioEngine()) },
                              close: { _, feed in microphone.close(); feed?.end() }),
            recognition: .init(unavailable: { mode == "error" ? "QA · Se interrumpió el audio. Revisa tu texto o vuelve a dictar." : nil },
                               listener: {
                switch mode {
                case "silence": return Script([], pace: 0.1)
                case "long": return Script(list, pace: 0.03)
                case "slow": return Script(list, pace: 0.24)
                case "processing": return Script([phrase], pace: 0.05, finishes: false)
                case "late": return Script(["Mañana tengo fútbol a las 9"], pace: 0.1, last: "Mañana tengo fútbol a las 9 de la noche")
                default: return Script([phrase], pace: 0.12)
                }
            }))
        if mode == "processing" || mode == "late" { service.quietBeforeFinishing = 30 }
        // En silencio se cierra solo a los 10 s: una prueba lenta creía que lo había cerrado ella.
        if mode == "silence" { service.silenceWithoutWords = 120 }
        if mode == "long" || mode == "slow" { service.silenceAfterWords = 120 }
        return service
    }

    private final class Microphone: @unchecked Sendable {
        private let isQuiet: Bool
        private var timer: Timer?
        init(isQuiet: Bool) { self.isQuiet = isQuiet }
        func open(_ onSound: @escaping (VoiceSound) -> Void) {
            DispatchQueue.main.async { [self] in
                var tick = 0.0
                timer?.invalidate()
                // De a 0,1 s y al volumen de un iPhone de verdad: una pieza tranquila cerca de -72 y la voz, hasta -44.
                timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [isQuiet] _ in
                    onSound(VoiceSound(decibels: (0..<5).map { _ in
                        tick += 1
                        let room = -72 + 2 * sin(tick * 1.7)
                        return Float(isQuiet ? room : max(room, -58 + 10 * sin(tick * 0.21) + 4 * sin(tick * 0.73)))
                    }))
                }
            }
        }
        func close() { DispatchQueue.main.async { [self] in timer?.invalidate(); timer = nil } }
    }

    /// Entrega cada frase palabra por palabra, como el reconocedor de verdad.
    private final class Script: VoiceListener, @unchecked Sendable {
        private let phrases: [String], pace: Double, finishes: Bool
        /// Lo que se alcanzó a decir y llega cuando ya se tocó terminar.
        private let last: String?
        private var saying: Task<Void, Never>?
        private var update: (@MainActor (NovaLiveService.RecognitionUpdate) -> Void)?

        init(_ phrases: [String], pace: Double, finishes: Bool = true, last: String? = nil) {
            self.phrases = phrases; self.pace = pace; self.finishes = finishes; self.last = last
        }
        func append(_ buffer: AVAudioPCMBuffer) {}
        func cancel() { saying?.cancel() }
        func end() {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(last == nil ? 200 : 4_000))
                saying?.cancel()
                if finishes { update?(.init(text: last ?? "", isFinal: true)) }
            }
        }
        @MainActor func start(_ update: @escaping @MainActor (NovaLiveService.RecognitionUpdate) -> Void) {
            self.update = update
            saying = Task { [phrases, pace] in
                for phrase in phrases {
                    let words = phrase.split(separator: " ")
                    for count in 1...words.count {
                        try? await Task.sleep(for: .seconds(pace))
                        guard !Task.isCancelled else { return }
                        update(.init(text: words.prefix(count).joined(separator: " "), closesPhrase: count == words.count && phrases.count > 1))
                    }
                }
            }
        }
    }
}
#endif
