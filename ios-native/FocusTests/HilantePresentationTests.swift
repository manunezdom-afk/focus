import XCTest
import AVFoundation
import SwiftUI
@testable import Focus

final class HilantePresentationTests: XCTestCase {
    func testReportMailIncludesReplyAndGoesToSupport() throws {
        let url = HilanteReport.mailURL(for: "Respuesta con **formato** & símbolos")
        XCTAssertEqual(url.scheme, "mailto")
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.path, HilanteReport.supportEmail)
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(items["subject"], "Reporte de respuesta de Focus")
        XCTAssertTrue(items["body"]?.contains("Respuesta con **formato** & símbolos") == true)
        // Respuestas largas no producen URLs que Mail rechace.
        let long = HilanteReport.mailURL(for: String(repeating: "a", count: 10_000))
        XCTAssertLessThan(long.absoluteString.count, 3_000)
    }

    @MainActor private final class Field: ObservableObject {
        @Published var text = ""
        @Published var focused = false
        @Published var height: CGFloat = 44
        @Published var placeholder = "Escribe"
        var dictation: FieldDictation?
    }
    private struct FieldHost: View {
        @ObservedObject var field: Field
        var body: some View {
            HilanteTextInput(text: field.text, focused: field.focused,
                             onTextChange: { field.text = $0 }, onFocusChange: { field.focused = $0 },
                             height: $field.height, placeholder: field.placeholder, identifier: "field.test",
                             dictation: field.dictation)
                .frame(height: field.height)
        }
    }
    /// El teclado de iOS corrige la última palabra justo cuando se cierra.
    @MainActor private final class CorrectsWhenClosing: NSObject, UITextViewDelegate {
        let coordinator: HilanteTextInput.Coordinator
        init(_ coordinator: HilanteTextInput.Coordinator) { self.coordinator = coordinator }
        func textViewDidBeginEditing(_ textView: UITextView) { coordinator.textViewDidBeginEditing(textView) }
        func textViewDidChange(_ textView: UITextView) { coordinator.textViewDidChange(textView) }
        func textViewDidEndEditing(_ textView: UITextView) {
            textView.text = "mañana fútbol"
            coordinator.textViewDidChange(textView)
            coordinator.textViewDidEndEditing(textView)
        }
    }

    /// Enviar vacía el campo y esconde el teclado en el mismo paso. Esconderlo mientras
    /// SwiftUI dibujaba la pantalla dejaba la app congelada en iOS 26.
    @MainActor func testDrawingNeverMovesTheKeyboardAndASentTextDoesNotComeBack() async throws {
        let field = Field()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: FieldHost(field: field))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func find(_ view: UIView) -> HilanteTextInput.ComposerTextView? {
            view as? HilanteTextInput.ComposerTextView ?? view.subviews.lazy.compactMap(find).first
        }
        func wait(_ what: String, _ ready: () -> Bool) async {
            for _ in 0..<100 where !ready() { try? await Task.sleep(for: .milliseconds(50)) }
            XCTAssertTrue(ready(), what)
        }
        await wait("Aparece el campo") { find(host.view) != nil }
        let input = try XCTUnwrap(find(host.view))
        let keyboard = CorrectsWhenClosing(try XCTUnwrap(input.delegate as? HilanteTextInput.Coordinator))
        input.delegate = keyboard

        field.focused = true
        await wait("Se puede escribir") { input.isFirstResponder }
        input.insertText("mañana futbol")
        await wait("Llega lo escrito") { field.text == "mañana futbol" }

        field.text = ""; field.focused = false; field.placeholder = "Enviado"
        host.view.setNeedsLayout(); host.view.layoutIfNeeded()
        XCTAssertEqual(input.placeholderLabel.text, "Enviado", "Ya se dibujó")
        XCTAssertTrue(input.isFirstResponder, "Dibujar no toca el teclado")
        await wait("Después se esconde") { !input.isFirstResponder }
        await wait("Y el campo queda vacío") { input.text.isEmpty }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(field.text, "", "La corrección tardía no devuelve lo enviado")
        XCTAssertEqual(input.text, "")

        // Sin enviar, esa corrección sí es lo que la persona quería escribir.
        field.focused = true
        await wait("Se puede volver a escribir") { input.isFirstResponder }
        input.insertText("mañana futbol")
        await wait("Llega lo escrito otra vez") { field.text == "mañana futbol" }
        field.focused = false
        await wait("Queda corregido") { field.text == "mañana fútbol" && input.text == "mañana fútbol" }
    }

    // MARK: Dictar dentro del campo

    /// Un micrófono y un reconocedor que dicen exactamente lo que pide la prueba.
    @MainActor private final class Speaker {
        private final class Listener: VoiceListener {
            var update: (@MainActor (NovaLiveService.RecognitionUpdate) -> Void)?
            func append(_ buffer: AVAudioPCMBuffer) {}
            func end() {}
            func cancel() {}
            @MainActor func start(_ update: @escaping @MainActor (NovaLiveService.RecognitionUpdate) -> Void) { self.update = update }
        }
        private var listener: Listener?
        private(set) var closed = 0
        lazy var service: NovaLiveService = {
            let service = NovaLiveService(
                permissions: .init(currentStatus: { .authorized }, requestSpeech: { true }, requestMicrophone: { true }),
                microphone: .init(open: { _, _ in .success(AVAudioEngine()) },
                                  close: { [weak self] _, _ in DispatchQueue.main.async { self?.closed += 1 } }),
                recognition: .init(unavailable: { nil }, listener: { [weak self] in
                    let next = Listener()
                    self?.listener = next
                    return next
                }))
            service.lastSyllable = 0
            return service
        }()
        func say(_ text: String, closes: Bool = false, final: Bool = false) {
            listener?.update?(.init(text: text, closesPhrase: closes, isFinal: final))
        }
    }

    @MainActor private final class Screen {
        let field = Field(), speaker = Speaker()
        let dictation: FieldDictation
        let window: UIWindow
        private(set) var input: HilanteTextInput.ComposerTextView!
        private(set) var sent: [String] = []

        init(_ text: String = "", keyboard: Bool = false) async throws {
            dictation = FieldDictation(service: speaker.service)
            field.text = text
            field.dictation = dictation
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(rootView: FieldHost(field: field))
            window.makeKeyAndVisible()
            func find(_ view: UIView) -> HilanteTextInput.ComposerTextView? {
                view as? HilanteTextInput.ComposerTextView ?? view.subviews.lazy.compactMap(find).first
            }
            await wait("Aparece el campo") { find(self.window.rootViewController!.view) != nil }
            input = find(window.rootViewController!.view)
            if keyboard {
                field.focused = true
                await wait("Se puede escribir") { self.input.isFirstResponder }
            }
        }
        func wait(_ what: String, _ ready: () -> Bool) async {
            for _ in 0..<100 where !ready() { try? await Task.sleep(for: .milliseconds(50)) }
            XCTAssertTrue(ready(), what)
        }
        func dictate(limit: Int = .max) async {
            dictation.start(in: field.text, limit: limit) { [weak self] event in
                switch event {
                case .wrote(let text): self?.field.text = text
                case .ended: break
                case .send(let text): self?.sent.append(text)
                }
            }
            await wait("Está escuchando") { self.dictation.phase == .listening }
        }
        func close() { window.isHidden = true }
        /// Lo que se ve y lo que se guarda son lo mismo.
        func expect(_ text: String, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertEqual(input.text, text, message, file: file, line: line)
            XCTAssertEqual(field.text, text, message, file: file, line: line)
        }
        /// Las palabras que se ven en gris porque todavía pueden cambiar.
        var doubtful: String {
            var words = ""
            input.textStorage.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: input.textStorage.length)) { color, range, _ in
                if color as? UIColor == DictationPen.provisional { words += (input.text as NSString).substring(with: range) }
            }
            return words
        }
    }

    @MainActor func testSpokenWordsAppearInTheFieldAsTheyAreSaid() async throws {
        for keyboard in [false, true] {
            let screen = try await Screen(keyboard: keyboard)
            await screen.dictate()
            screen.speaker.say("Mañana")
            screen.expect("Mañana", "La primera palabra ya se ve")
            screen.speaker.say("Mañana a las 3")
            screen.expect("Mañana a las 3")
            XCTAssertEqual(screen.input.selectedRange, NSRange(location: 14, length: 0), "El cursor va al final de lo dicho")
            await screen.wait("Lo que puede cambiar se ve en gris") { screen.doubtful.contains("Mañana") }
            screen.speaker.say("Mañana a las 3 dentista", closes: true)
            screen.speaker.say("Comprar pan")
            screen.expect("Mañana a las 3 dentista, comprar pan")
            await screen.wait("Lo terminado se afirma") { !screen.doubtful.contains("dentista") && screen.doubtful.contains("comprar") }
            XCTAssertEqual(screen.input.isFirstResponder, keyboard, "Dictar no abre ni cierra el teclado")
            screen.dictation.stop()
            screen.speaker.say("Comprar pan y leche", final: true)
            screen.expect("Mañana a las 3 dentista, comprar pan y leche")
            XCTAssertEqual(screen.dictation.phase, .off)
            XCTAssertTrue(screen.sent.isEmpty, "Terminar no envía")
            await screen.wait("Al final todo queda firme") { !screen.input.isDictating && screen.doubtful.isEmpty }
            // Después se sigue escribiendo como siempre.
            screen.field.focused = true
            await screen.wait("Se puede escribir") { screen.input.isFirstResponder }
            screen.input.insertText(" y huevos")
            await screen.wait("Llega lo escrito") { screen.field.text.hasSuffix("leche y huevos") }
            XCTAssertEqual(screen.input.typingAttributes[.foregroundColor] as? UIColor, .label)
            screen.close()
        }
    }

    /// Un mensaje que vuelve al campo, o el que pone un ejemplo, se sigue escribiendo por el final.
    @MainActor func testWhatFocusPutsInTheFieldIsContinuedAtItsEnd() async throws {
        for changes in [false, true] {
            let screen = try await Screen("Hoy tengo fútbol")
            if changes {
                screen.field.text = "Mañana tengo fútbol a las 21:00"
                await screen.wait("Se ve lo nuevo") { screen.input.text == screen.field.text }
            }
            let before = screen.field.text
            screen.field.focused = true
            await screen.wait("Se puede escribir") { screen.input.isFirstResponder }
            screen.input.insertText(" con Ana")
            await screen.wait("Va al final") { screen.field.text == before + " con Ana" }
            screen.close()
        }
    }

    /// iOS 26 puede congelarse si el teclado se abre para un campo que está dentro de una
    /// lista deslizable de SwiftUI. El de Hoy y el de Focus están fuera.
    @MainActor func testTheFieldsLiveOutsideTheScrollingContent() async throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        func find(_ view: UIView) -> HilanteTextInput.ComposerTextView? {
            view as? HilanteTextInput.ComposerTextView ?? view.subviews.lazy.compactMap(find).first
        }
        for screen in [AnyView(MiDiaView()), AnyView(NovaView())] {
            let window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(rootView: screen
                .environmentObject(store).environmentObject(NavigationCoordinator()).environmentObject(ToastManager()))
            window.makeKeyAndVisible()
            for _ in 0..<60 where find(window) == nil { try? await Task.sleep(for: .milliseconds(50)) }
            var above = try XCTUnwrap(find(window), "Está el campo").superview
            while let view = above {
                XCTAssertFalse(view is UIScrollView, "\(type(of: view))")
                above = view.superview
            }
            window.isHidden = true
        }
    }

    @MainActor func testDictationGoesWhereTheCursorIs() async throws {
        let screen = try await Screen("Comprar pan mañana", keyboard: true)
        screen.input.selectedRange = NSRange(location: 11, length: 0)
        await screen.dictate()
        screen.speaker.say("Y leche")
        screen.expect("Comprar pan y leche mañana")
        XCTAssertEqual(screen.input.selectedRange.location, 19, "El cursor sigue a lo dictado")
        screen.speaker.say("Y leche descremada")
        screen.expect("Comprar pan y leche descremada mañana")
        screen.dictation.cancel()
        screen.expect("Comprar pan mañana", "Cancelar devuelve lo que había")
        XCTAssertEqual(screen.input.selectedRange.location, 11)
        XCTAssertEqual(screen.dictation.phase, .off)
        screen.close()
    }

    @MainActor func testTypingWhileDictatingKeepsWhatIsOnScreen() async throws {
        let screen = try await Screen(keyboard: true)
        await screen.dictate()
        screen.speaker.say("Llamar a mi hermano")
        screen.input.insertText(" hoy")
        XCTAssertEqual(screen.dictation.phase, .off, "Escribir termina el dictado")
        screen.expect("Llamar a mi hermano hoy")
        screen.speaker.say("Llamar a mi hermana mayor", final: true)
        screen.expect("Llamar a mi hermano hoy", "Lo que venía en camino ya no cambia lo escrito")
        screen.input.deleteBackward()
        await screen.wait("Borrar también vale") { screen.field.text == "Llamar a mi hermano ho" }
        screen.close()
    }

    @MainActor func testMovingTheCursorStopsListeningAndRespectsThePlace() async throws {
        let screen = try await Screen(keyboard: true)
        await screen.dictate()
        screen.speaker.say("Llamar a mi hermano")
        screen.input.selectedRange = NSRange(location: 6, length: 0)
        await screen.wait("Deja de escuchar") { screen.dictation.phase == .finishing }
        screen.speaker.say("Llamar a mi hermano hoy", final: true)
        screen.expect("Llamar a mi hermano hoy", "Las últimas palabras igual llegan")
        XCTAssertEqual(screen.input.selectedRange, NSRange(location: 6, length: 0), "El cursor queda donde se puso")
        XCTAssertEqual(screen.dictation.phase, .off)
        screen.close()
    }

    @MainActor func testOpeningTheKeyboardKeepsTheDictatedText() async throws {
        let screen = try await Screen()
        await screen.dictate()
        screen.speaker.say("Llamar a mi hermano")
        screen.field.focused = true
        await screen.wait("Se abre el teclado") { screen.input.isFirstResponder }
        await screen.wait("Deja de escuchar") { screen.dictation.phase == .finishing }
        screen.speaker.say("Llamar a mi hermano hoy", final: true)
        screen.expect("Llamar a mi hermano hoy")
        screen.close()
    }

    @MainActor func testSendingWhileListeningWaitsForTheLastWords() async throws {
        let screen = try await Screen("Hoy")
        await screen.dictate()
        screen.speaker.say("fútbol a las")
        screen.dictation.send()
        XCTAssertTrue(screen.sent.isEmpty)
        screen.speaker.say("fútbol a las 9", final: true)
        XCTAssertEqual(screen.sent, ["Hoy, fútbol a las 9"])
        // Sin una palabra no hay nada que enviar.
        let quiet = try await Screen()
        await quiet.dictate()
        quiet.dictation.send()
        quiet.speaker.say("", final: true)
        XCTAssertTrue(quiet.sent.isEmpty)
        XCTAssertNotNil(quiet.dictation.message)
        screen.close(); quiet.close()
    }

    @MainActor func testLeavingClosesTheMicrophoneAndKeepsTheText() async throws {
        let screen = try await Screen()
        await screen.dictate()
        screen.speaker.say("Llamar a mi hermano")
        screen.dictation.leave(.background)
        screen.expect("Llamar a mi hermano")
        XCTAssertEqual(screen.dictation.phase, .off)
        await screen.wait("El micrófono queda cerrado") { screen.speaker.closed == 1 }
        XCTAssertNotNil(screen.dictation.message)
        XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
        screen.close()
    }

    @MainActor func testAFullMessageStopsListening() async throws {
        let screen = try await Screen("Hoy")
        await screen.dictate(limit: 20)
        screen.speaker.say("fútbol a las nueve de la noche")
        XCTAssertEqual(screen.dictation.phase, .finishing)
        screen.speaker.say("fútbol a las nueve de la noche", final: true)
        screen.expect("Hoy, fútbol a las nueve de la noche", "Lo dicho no se corta")
        XCTAssertEqual(screen.dictation.message, FieldDictation.full)
        // Así ya no empieza otro que no se podría enviar.
        screen.dictation.start(in: screen.field.text, limit: 20) { _ in XCTFail("No hay lugar para más") }
        XCTAssertEqual(screen.dictation.phase, .off)
        XCTAssertEqual(screen.dictation.message, FieldDictation.full)
        screen.close()
    }

    @MainActor func testTheSameButtonStartsStopsAndTalksWhileHeld() async throws {
        let screen = try await Screen()
        let dictation = screen.dictation
        var starts = 0
        let start = { starts += 1; dictation.start(in: "") { _ in } }
        // Un toque empieza y otro termina.
        dictation.pressed(true, start: start); dictation.pressed(false, start: start); dictation.tapped(start: start)
        await screen.wait("Escucha") { dictation.phase == .listening }
        screen.speaker.say("Hola")
        dictation.pressed(true, start: start); dictation.pressed(false, start: start); dictation.tapped(start: start)
        XCTAssertEqual(dictation.phase, .finishing)
        screen.speaker.say("Hola", final: true)
        XCTAssertEqual(starts, 1)
        // Mantenerlo apretado es hablar mientras se aprieta: al soltarlo termina.
        dictation.pressed(true, start: start)
        await screen.wait("Escucha mientras se aprieta") { dictation.phase == .listening }
        XCTAssertEqual(starts, 2)
        screen.speaker.say("Hola de nuevo")
        try await Task.sleep(for: .milliseconds(800))
        dictation.pressed(false, start: start); dictation.tapped(start: start)
        XCTAssertEqual(dictation.phase, .finishing)
        screen.speaker.say("Hola de nuevo", final: true)
        XCTAssertEqual(dictation.phase, .off)
        XCTAssertEqual(starts, 2)
        screen.close()
    }

    func testDictatedWordsJoinWhatWasAlreadyWritten() {
        func place(_ text: String, _ at: NSRange? = nil, _ words: String) -> String {
            DictationPlace(in: text, at: at).filled(with: words, settled: 0).text
        }
        XCTAssertEqual(place("", nil, "Mañana dentista"), "Mañana dentista")
        XCTAssertEqual(place("Comprar pan", nil, "Mañana dentista"), "Comprar pan, mañana dentista")
        XCTAssertEqual(place("Comprar pan.", nil, "Mañana dentista"), "Comprar pan. Mañana dentista")
        XCTAssertEqual(place("Comprar pan ", nil, "Leche"), "Comprar pan leche")
        XCTAssertEqual(place("Comprar pan\n", nil, "Leche"), "Comprar pan\nLeche")
        XCTAssertEqual(place("Comprar mañana", NSRange(location: 7, length: 0), "Pan"), "Comprar pan mañana")
        XCTAssertEqual(place("Comprar (hoy)", NSRange(location: 9, length: 3), "Mañana"), "Comprar (mañana)")
        // Lo seleccionado se reemplaza, pero solo cuando llegan palabras.
        XCTAssertEqual(place("Comprar pan hoy", NSRange(location: 8, length: 3), ""), "Comprar pan hoy")
        XCTAssertEqual(place("Comprar pan hoy", NSRange(location: 8, length: 3), "Leche"), "Comprar leche hoy")
        // Un lugar que ya no existe no rompe nada.
        XCTAssertEqual(place("Pan", NSRange(location: 40, length: 9), "Leche"), "Pan, leche")
        let filled = DictationPlace(in: "Hoy 👨‍👩‍👧", at: nil).filled(with: "Fútbol a las 9", settled: 6)
        XCTAssertEqual((filled.text as NSString).substring(with: filled.range), "fútbol a las 9")
        XCTAssertEqual(filled.settled, 6)
    }

    func testOnlyTheDifferentPartOfTheTextIsReplaced() {
        for (old, new, cut, piece) in [
            ("Hoy fútbol", "Hoy fútbol a las 9", "", " a las 9"), ("Hoy a las 9", "Hoy a las 10", "9", "10"),
            ("", "Hoy", "", "Hoy"), ("Hoy", "", "Hoy", ""), ("Hoy", "Hoy", "", ""), ("aaa", "aa", "a", ""),
            ("Pan 👨‍👩‍👧", "Pan 👨‍👩‍👦", "👨‍👩‍👧", "👨‍👩‍👦"), ("Pan 👍🏻 hoy", "Pan 👍🏽 hoy", "👍🏻", "👍🏽"), ("cafe", "cafe\u{301}", "e", "e\u{301}")] {
            let (from, to) = HilanteTextInput.ComposerTextView.difference(old as NSString, new as NSString)
            XCTAssertEqual((old as NSString).substring(with: from), cut, "\(old) → \(new)")
            XCTAssertEqual((new as NSString).substring(with: to), piece, "\(old) → \(new)")
            XCTAssertEqual((old as NSString).replacingCharacters(in: from, with: (new as NSString).substring(with: to)), new)
        }
    }

    func testInkAppearsOnceAndOnlyBecomesFirmer() {
        var ink = DictationInk()
        func text(_ words: String, settled: Int = 0) -> DictatedText {
            DictatedText(text: words, range: NSRange(location: 0, length: words.utf16.count), settled: settled)
        }
        ink.follow(text("Mañana a"), at: 10)
        XCTAssertEqual(ink.words.count, 2)
        XCTAssertEqual(DictationInk.look(of: ink.words[0], at: 10).opacity, 0)
        XCTAssertGreaterThan(ink.words[1].born, ink.words[0].born, "Dos palabras juntas entran una tras otra")
        XCTAssertEqual(DictationInk.look(of: ink.words[0], at: 10.2).opacity, 1)
        XCTAssertEqual(DictationInk.look(of: ink.words[0], at: 10.2).firmness, 0)
        // Corregir una palabra no la hace parpadear.
        ink.follow(text("Mañana al dentista"), at: 11)
        XCTAssertEqual(DictationInk.look(of: ink.words[1], at: 11).opacity, 1)
        XCTAssertEqual(DictationInk.look(of: ink.words[2], at: 11).opacity, 0)
        ink.follow(text("Mañana al dentista", settled: 9), at: 12)
        XCTAssertEqual(DictationInk.look(of: ink.words[0], at: 12.3).firmness, 1)
        XCTAssertNil(ink.words[2].firm)
        // Con «Reducir movimiento» cada cosa aparece ya terminada.
        var calm = DictationInk()
        calm.follow(text("Mañana", settled: 6), at: 20, calm: true)
        XCTAssertEqual(DictationInk.look(of: calm.words[0], at: 20).opacity, 1)
        XCTAssertEqual(DictationInk.look(of: calm.words[0], at: 20).firmness, 1)
    }

    func testReplyLifetimeAndConfirmedReceipt() {
        let now = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        var reply = NovaMessage(role: .nova, content: "**Paso siguiente**", timestamp: now)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now), .fresh)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now.addingTimeInterval(90)), .compact)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now.addingTimeInterval(600)), .hidden)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now, contextChanged: true), .hidden)
        reply.actionLabels = ["Tarea guardada"]
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now.addingTimeInterval(89)), .fresh)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now.addingTimeInterval(90)), .hidden)
    }

    func testMidnightAndFutureTimestampDoNotResurfaceOldAdvice() {
        let midnight = Calendar.current.startOfDay(for: Date())
        let reply = NovaMessage(role: .nova, content: "Hoy", timestamp: midnight.addingTimeInterval(-30))
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: midnight), .hidden)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: reply.timestamp.addingTimeInterval(-1)), .hidden)
        XCTAssertEqual(reply.content, "Hoy") // Presentation does not rewrite history.
    }

    func testMarkdownHierarchyListsAndEmphasis() {
        let blocks = HilanteText.blocks("## Plan\n\n**Empieza aquí**\n- Uno\n2. Dos\nSalto\nfinal")
        XCTAssertEqual(blocks.count, 6)
        XCTAssertTrue(blocks[0].heading)
        XCTAssertEqual(blocks[2].marker, "•")
        XCTAssertEqual(blocks[3].marker, "2.")
        let attributed = HilanteText.inline(blocks[1].text)
        XCTAssertEqual(String(attributed.characters), "Empieza aquí")
        XCTAssertTrue(attributed.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
    }

    func testListeningBreathAudioAndProcessingHaveDistinctGeometry() {
        let quiet = HilanteMarkMotion(phase: .listening, energy: 0, quiet: true, time: 1, animated: true)
        let speech = HilanteMarkMotion(phase: .listening, energy: 0.8, quiet: false, time: 1, animated: true)
        let processing = HilanteMarkMotion(phase: .processing, energy: 0.8, quiet: false, time: 1, animated: true)
        XCTAssertEqual(quiet.energy, 0)
        XCTAssertGreaterThan(speech.expansion, quiet.expansion)
        XCTAssertEqual(speech.weave, 0)
        XCTAssertNotEqual(processing.weave, 0)
        XCTAssertEqual(processing.energy, 0, "Processing never claims microphone energy")
        let stillA = HilanteMarkMotion(phase: .listening, energy: 0.8, quiet: false, time: 1, animated: false)
        let stillB = HilanteMarkMotion(phase: .listening, energy: 0.8, quiet: false, time: 4, animated: false)
        XCTAssertEqual(stillA.expansion, stillB.expansion)
        XCTAssertEqual(stillA.energy, 0)
        XCTAssertEqual(stillA.weave, 0)
    }
}


@MainActor
final class ScheduledCommitmentTests: XCTestCase {
    private var directory: URL!
    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Commitment-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        NovaResponder.testReferenceDate = Calendar.current.startOfDay(for: Date()).addingTimeInterval(10 * 3600)
    }
    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.testRejectSynchronousWrite = nil
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }
    private func store() -> FocusDataStore {
        FocusDataStore(restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            XCTFail("This persistence fixture must not perform network calls")
            throw URLError(.notConnectedToInternet)
        })
    }
    func testValidatedCommitmentsPersistAndKeepActionTitles() throws {
        let cases = [("tengo que salir a las 3:20", "Salir", 15, 20, 0),
                     ("a las 5 tengo que irme", "Salir", 17, 0, 0),
                     ("mañana tengo que estar en la U a las 10", "Estar en la U", 10, 0, 1),
                     ("a las 7 paso a buscar a Juan", "Pasar a buscar a Juan", 19, 0, 0)]
        let subject = store()
        var responses: [NovaService.Result] = []
        for (message, title, hour, minute, dayOffset) in cases {
            XCTAssertEqual(NovaLocalRoutingPolicy.decide(message).reason, "openai_required")
            let day = Calendar.current.date(byAdding: .day, value: dayOffset, to: NovaResponder.referenceNow)!
            let action = BackendAction.addEvent(BackendEventCreate(title: title, timeString: String(format: "%02d:%02d", hour, minute),
                endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: day), section: nil, icon: "event",
                reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
            let result = NovaService.Result(reply: "Preparado.", actions: [action], smartActionsBlocked: false, smartActionsMessage: nil,
                confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
            responses.append(result)
            subject.receiveNovaResult(result, userText: message)
            let event = try XCTUnwrap(subject.events.first { $0.title == title && Calendar.current.component(.hour, from: $0.startTime) == hour })
            XCTAssertEqual(event.title, title)
            XCTAssertEqual(Calendar.current.component(.hour, from: event.startTime), hour)
            XCTAssertEqual(Calendar.current.component(.minute, from: event.startTime), minute)
            let expected = Calendar.current.date(byAdding: .day, value: dayOffset, to: NovaResponder.referenceNow)!
            XCTAssertTrue(Calendar.current.isDate(event.startTime, inSameDayAs: expected))
            XCTAssertTrue(subject.novaMessages.last?.content.contains(title) == true)
            XCTAssertTrue(subject.novaMessages.last?.actionLabels.contains(FocusDataStore.savedEventLabel(event)) == true)
            XCTAssertTrue(FocusDataStore.savedEventLabel(event).contains(String(format: "%02d:%02d", hour, minute)))
            XCTAssertFalse(FocusDataStore.savedEventLabel(event).contains("Aviso"))
            XCTAssertNil(subject.novaErrorMessage)
        }
        FocusLocalStore.flush()
        let reloaded = store()
        XCTAssertEqual(reloaded.events.count, 4)
        XCTAssertEqual(Set(reloaded.events.map(\.title)), Set(cases.map { $0.1 }))
        subject.receiveNovaResult(responses[0], userText: cases[0].0)
        XCTAssertEqual(subject.events.count, 4)
    }
    func testQuestionsHypothesesAndReferencesDoNotAuthorizeMutation() {
        let subject = store()
        for message in ["¿tengo que salir a las 3:20?", "si tengo que salir a las 3:20 te aviso",
                        "quizás a las 5 tengo que irme", "mañana podría estar en la U a las 10",
                        "a las 7 paso a buscar a Juan o a Pedro", "tengo que ir ahí a las 5",
                        "no tengo que salir a las 3:20"] {
            XCTAssertFalse(NovaLocalRoutingPolicy.decide(message).permitsLocalMutation, message)
            subject.sendNovaMessage(message)
            XCTAssertTrue(subject.events.isEmpty, message)
            XCTAssertTrue(subject.tasks.isEmpty, message)
        }
    }
    func testCommitmentDoesNotClaimSuccessWhenPersistenceFails() {
        let subject = store()
        FocusLocalStore.testRejectSynchronousWrite = { $0 == .syncSnapshot }
        simulatedCapture(subject, title: "Salir", hour: 15)
        XCTAssertTrue(subject.events.isEmpty)
        XCTAssertFalse(subject.novaMessages.last?.content.contains("Te dejé") == true)
    }
}

@MainActor
private func simulatedCapture(_ subject: FocusDataStore, title: String, hour: Int) {
    let action = BackendAction.addEvent(BackendEventCreate(title: title, timeString: String(format: "%02d:00", hour),
        endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: NovaResponder.referenceNow), section: nil,
        icon: "event", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
    let result = NovaService.Result(reply: "Preparado.", actions: [action], smartActionsBlocked: false, smartActionsMessage: nil,
        confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
    subject.receiveNovaResult(result, userText: "\(title) hoy a las \(hour):00")
}

@MainActor
final class HomeReplyPersistenceTests: XCTestCase {
    private var directory: URL!
    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("HomeReply-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        NovaResponder.testReferenceDate = Calendar.current.startOfDay(for: Date()).addingTimeInterval(10 * 3600)
    }
    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.testRejectSynchronousWrite = nil
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }
    private func store() -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] },
            upsertEvent: { _, _ in }, upsertTask: { _, _ in }, deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
            restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            XCTFail("Home presentation must never call AI")
            throw URLError(.notConnectedToInternet)
        })
    }
    func testDismissalKeepsEventTasksHistoryAndOutboxAcrossRelaunch() throws {
        let subject = store()
        _ = subject.addTask(FocusTask(title: "Tarea que se conserva"))
        simulatedCapture(subject, title: "Salir", hour: 17)
        let reply = try XCTUnwrap(subject.homeReply)
        let events = subject.events, tasks = subject.tasks, history = subject.novaMessages
        let outbox = subject.pendingSyncCount
        XCTAssertTrue(subject.dismissHomeReply(reply.id))
        XCTAssertNil(subject.homeReply)
        subject.refreshHomeReply()
        XCTAssertNil(subject.homeReply)
        let restored = store()
        XCTAssertNil(restored.homeReply)
        XCTAssertEqual(restored.homeReplyState?.hiddenReason, .dismissed)
        XCTAssertEqual(restored.events.map(\.id), events.map(\.id))
        XCTAssertEqual(restored.tasks.map(\.id), tasks.map(\.id))
        XCTAssertEqual(restored.novaMessages.map(\.id), history.map(\.id))
        XCTAssertEqual(restored.pendingSyncCount, outbox)
        XCTAssertEqual(Calendar.current.component(.hour, from: try XCTUnwrap(restored.events.first).startTime), 17)
        simulatedCapture(restored, title: "Buscar a Juan", hour: 19)
        XCTAssertNotNil(restored.homeReply)
        XCTAssertNotEqual(restored.homeReply?.id, reply.id)
        XCTAssertFalse(restored.dismissHomeReply(reply.id))
        XCTAssertNotNil(restored.homeReply)
    }
    func testNewReplySurvivesReconstructionAndSemanticNoOpSync() throws {
        let subject = store()
        simulatedCapture(subject, title: "Salir", hour: 17)
        let id = try XCTUnwrap(subject.homeReply?.id)
        subject.events[0].lastSyncedAt = Date()
        XCTAssertEqual(subject.homeReply?.id, id)
        XCTAssertEqual(store().homeReply?.id, id)
    }
    func testContextInvalidationCannotResurrectEvenWhenContextIsRestored() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Tu día")
        let original = subject.tasks
        subject.tasks.append(FocusTask(title: "Cambio real"))
        XCTAssertNil(subject.homeReply)
        subject.tasks = original
        XCTAssertNil(subject.homeReply)
        XCTAssertEqual(store().homeReplyState?.hiddenReason, .contextChanged)
    }
    func testExpiryIsTerminalEvenIfClockMovesBackAndHistoryRemains() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Tu día")
        let reply = try XCTUnwrap(subject.homeReply)
        subject.refreshHomeReply(now: reply.timestamp.addingTimeInterval(91))
        XCTAssertEqual(subject.homeReplyPhase, .compact)
        subject.refreshHomeReply(now: reply.timestamp.addingTimeInterval(601))
        XCTAssertNil(subject.homeReply)
        subject.refreshHomeReply(now: reply.timestamp.addingTimeInterval(30))
        XCTAssertNil(subject.homeReply)
        XCTAssertNil(store().homeReply)
        XCTAssertEqual(subject.novaMessages.last?.id, reply.id)
    }
    func testFailedDismissalDoesNotPretendItWasSaved() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Tu día")
        let id = try XCTUnwrap(subject.homeReply?.id)
        FocusLocalStore.testRejectSynchronousWrite = { $0 == .homeReply }
        XCTAssertFalse(subject.dismissHomeReply(id))
        XCTAssertEqual(subject.homeReply?.id, id)
    }
    func testHistoryRemovalAndAccountSwitchCannotPublishOldReplies() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Tu día")
        let id = try XCTUnwrap(subject.homeReply?.id)
        subject.novaMessages.append(NovaMessage(role: .user, content: "Otro mensaje"))
        subject.novaMessages.removeLast()
        XCTAssertNil(subject.homeReply)
        XCTAssertEqual(subject.homeReplyState?.messageID, id)
        subject.applyAuthChange(accessToken: "synthetic", userId: UUID())
        XCTAssertNil(subject.homeReply)
        XCTAssertNil(subject.homeReplyState)
        subject.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertNil(subject.homeReply)
        XCTAssertEqual(subject.homeReplyState?.messageID, id)
    }
    func testLegacyHistoryIsNeverPromotedOnLaunch() {
        FocusLocalStore.saveSync([NovaMessage(role: .nova, content: "Antigua")], forKey: .novaMessages)
        let subject = store()
        XCTAssertEqual(subject.novaMessages.count, 1)
        XCTAssertNil(subject.homeReply)
    }

    func testReadingKeepsReplyUntilLeavingAndCannotUndoDismissal() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Texto para leer")
        let reply = try XCTUnwrap(subject.homeReply)
        subject.setHomeReplyReading(reply.id, reading: true)
        subject.refreshHomeReply(now: reply.timestamp.addingTimeInterval(601))
        XCTAssertEqual(subject.homeReply?.id, reply.id)
        XCTAssertTrue(subject.dismissHomeReply(reply.id))
        subject.setHomeReplyReading(reply.id, reading: false)
        subject.setHomeReplyReading(reply.id, reading: true)
        XCTAssertNil(subject.homeReply)
        XCTAssertNil(store().homeReply)
    }

    func testReadingHoldDoesNotCrossResponseOrAccountIdentity() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Uno", assistantReply: "Primero")
        let first = try XCTUnwrap(subject.homeReply)
        subject.setHomeReplyReading(first.id, reading: true)
        subject.recordInlineNovaTurn(userText: "Dos", assistantReply: "Segundo")
        let second = try XCTUnwrap(subject.homeReply)
        subject.setHomeReplyReading(first.id, reading: false)
        subject.refreshHomeReply(now: second.timestamp.addingTimeInterval(601))
        XCTAssertNil(subject.homeReply)
        subject.applyAuthChange(accessToken: "synthetic", userId: UUID())
        subject.setHomeReplyReading(first.id, reading: true)
        XCTAssertNil(subject.homeReply)
    }

    func testCancellingVisibleProcessingReturnsDraftWithoutCreatingActions() {
        let subject = store()
        subject.novaMessages = [NovaMessage(role: .user, content: "Borrador QA")]
        subject.isNovaTyping = true
        subject.cancelNovaRequest(preservingProposal: true, preservingInput: true)
        XCTAssertEqual(subject.novaLastFailedInput, "Borrador QA")
        XCTAssertFalse(subject.isNovaTyping)
        XCTAssertTrue(subject.events.isEmpty)
        XCTAssertTrue(subject.tasks.isEmpty)
        subject.cancelNovaRequest()
        XCTAssertNil(subject.novaLastFailedInput)
    }

    func testCompletedTaskUsesExecutorReceiptWithoutTrustingModelText() throws {
        let subject = store()
        let task = FocusTask(title: "QA lectura")
        XCTAssertTrue(subject.addTask(task))
        let result = NovaService.Result(reply: "Texto del modelo que no es un comprobante", actions: [.completeTask(id: task.id.uuidString, done: true)],
            smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
            mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
        subject.receiveNovaResult(result, userText: "Completa la tarea QA lectura")
        XCTAssertTrue(subject.tasks.first?.done == true)
        let reply = try XCTUnwrap(subject.homeReply)
        XCTAssertFalse(reply.actionLabels.isEmpty)
        XCTAssertFalse(reply.actionLabels.contains(result.reply))
    }

    func testMixedCompletionAndDuplicateDoesNotPromoteDuplicateAsSaved() throws {
        let subject = store()
        let task = FocusTask(title: "QA lectura")
        let existing = FocusTask(title: "QA pan")
        XCTAssertTrue(subject.addTask(task))
        XCTAssertTrue(subject.addTask(existing))
        let duplicate = BackendTaskCreate(label: existing.title, priority: nil, category: nil,
                                         linkedEventId: nil, parentTaskId: nil)
        let result = NovaService.Result(reply: "Todo guardado", actions: [
            .completeTask(id: task.id.uuidString, done: true), .addTask(duplicate)
        ], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
           mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
        subject.receiveNovaResult(result, userText: "Completa QA lectura y agrega QA pan")
        XCTAssertTrue(subject.tasks.first(where: { $0.id == task.id })?.done == true)
        XCTAssertEqual(subject.tasks.filter { $0.title == existing.title }.count, 1)
        let reply = try XCTUnwrap(subject.homeReply)
        XCTAssertEqual(reply.actionLabels, ["Completé «QA lectura»."])
        XCTAssertEqual(reply.receiptNotes, "Ya tenías «QA pan» en tus pendientes.")
    }
}
