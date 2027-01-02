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
        /// Lo que mide en un iPhone concreto; si no, todo el ancho.
        @Published var width: CGFloat?
        var dictation: FieldDictation?
    }
    private struct FieldHost: View {
        @ObservedObject var field: Field
        var body: some View {
            HilanteTextInput(text: field.text, focused: field.focused,
                             onTextChange: { field.text = $0 }, onFocusChange: { field.focused = $0 },
                             height: $field.height, placeholder: field.placeholder, identifier: "field.test",
                             dictation: field.dictation)
                .frame(width: field.width, height: field.height)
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

        // Con el botón de enviar, lo escrito se va antes de que se cierre el teclado, y tampoco vuelve.
        field.focused = true
        await wait("Se puede escribir de nuevo") { input.isFirstResponder }
        input.insertText("mañana futbol y después una frase que ocupa más de una línea en el campo de escribir")
        await wait("Llega lo escrito de nuevo") { !field.text.isEmpty }
        input.clear(); field.text = ""; field.focused = false
        XCTAssertEqual(input.text, "", "Se va en ese mismo momento")
        XCTAssertFalse(input.placeholderLabel.isHidden)
        host.view.setNeedsLayout(); host.view.layoutIfNeeded()
        await wait("El teclado se esconde después") { !input.isFirstResponder }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(field.text, "", "La corrección tardía tampoco devuelve lo que ya se fue")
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
        private(set) var opened = 0
        private(set) var closed = 0
        /// Lo que tarda el micrófono en abrirse.
        var opensIn = 0.0
        private func open() async {
            if opensIn > 0 { try? await Task.sleep(for: .seconds(opensIn)) }
            opened += 1
        }
        lazy var service: NovaLiveService = {
            let service = NovaLiveService(
                permissions: .init(currentStatus: { .authorized }, requestSpeech: { true }, requestMicrophone: { true }),
                microphone: .init(open: { [weak self] _, _ in
                    await self?.open()
                    return .success(AVAudioEngine())
                }, close: { [weak self] _, _ in DispatchQueue.main.async { self?.closed += 1 } }),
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
        /// Las últimas palabras las dice la prueba: en un Mac lento llegaban después del plazo y parecían perdidas.
        func waitsForTheEnd() { speaker.service.quietBeforeFinishing = 30 }
        /// Lo que se ve y lo que se guarda son lo mismo.
        func expect(_ text: String, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertEqual(input.text, text, message, file: file, line: line)
            XCTAssertEqual(field.text, text, message, file: file, line: line)
        }
        /// Las palabras que se ven en gris porque todavía pueden cambiar, también mientras aparecen: el
        /// gris completo dura un instante, y un Mac ocupado no alcanza a verlo.
        var doubtful: String {
            var words = ""
            input.textStorage.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: input.textStorage.length)) { color, range, _ in
                if let color = color as? UIColor, color == DictationPen.provisional || color.cgColor.alpha < 1 { words += (input.text as NSString).substring(with: range) }
            }
            return words
        }
        /// El color con que se ve una palabra.
        func color(of word: String) -> UIColor? {
            let range = (input.text as NSString).range(of: word)
            return range.location == NSNotFound ? nil
                : input.textStorage.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? UIColor
        }
        /// Todo el texto tiene ya su color definitivo, no uno a medio camino.
        var isFirm: Bool {
            var firm = true
            input.textStorage.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: input.textStorage.length)) { color, _, _ in
                if color as? UIColor != .label { firm = false }
            }
            return firm
        }
    }

    @MainActor func testSpokenWordsAppearInTheFieldAsTheyAreSaid() async throws {
        var turns = [false, true], retries = 2
        while let keyboard = turns.first {
            let screen = try await Screen(keyboard: keyboard)
            // Ninguna se afirma sola: en un Mac lento, lo nuevo ya estaba firme al mirarlo.
            screen.speaker.service.quietBeforeSettling = 60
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
            await screen.wait("Lo terminado se afirma") {
                screen.color(of: "Mañana") == .label && screen.color(of: "dentista") == .label
                    && screen.color(of: "comprar") == DictationPen.provisional
            }
            // En un Mac muy cargado, iOS pierde la conexión con su teclado y lo cierra él (`_UIRemoteKeyboards queue_failedConnection`, en
            // iOS 27.2): si a la tercera sigue abierto, no lo cerró Focus.
            if keyboard, !screen.input.isFirstResponder, retries > 0 {
                retries -= 1
                screen.dictation.stop()
                screen.speaker.say("Comprar pan", final: true)
                screen.close()
                continue
            }
            XCTAssertEqual(screen.input.isFirstResponder, keyboard, "Dictar no abre ni cierra el teclado")
            screen.dictation.stop()
            screen.speaker.say("Comprar pan y leche", final: true)
            screen.expect("Mañana a las 3 dentista, comprar pan y leche")
            XCTAssertEqual(screen.dictation.phase, .off)
            XCTAssertTrue(screen.sent.isEmpty, "Terminar no envía")
            await screen.wait("Al final todo queda firme") { !screen.input.isDictating && screen.isFirm }
            // Después se sigue escribiendo como siempre.
            screen.field.focused = true
            await screen.wait("Se puede escribir") { screen.input.isFirstResponder }
            screen.input.insertText(" y huevos")
            await screen.wait("Llega lo escrito") { screen.field.text.hasSuffix("leche y huevos") }
            XCTAssertEqual(screen.input.typingAttributes[.foregroundColor] as? UIColor, .label)
            screen.close()
            turns.removeFirst()
        }
    }

    /// Con el iPhone ocupado, soltar se atiende tarde: un toque corto se tomaba por hablar apretando y cortaba el dictado.
    @MainActor func testAQuickTapOnABusyPhoneKeepsListening() async throws {
        let screen = try await Screen()
        func press(blocking seconds: Double) {
            screen.dictation.pressed(true) {
                Task { await screen.dictate() }
                Thread.sleep(forTimeInterval: seconds)
            }
        }
        press(blocking: 0.9)
        await screen.wait("Empieza con el dedo puesto") { screen.dictation.isActive }
        screen.dictation.pressed(false) {}
        screen.dictation.tapped { XCTFail("Ya había empezado") }
        await screen.wait("Escucha") { screen.dictation.phase == .listening }
        screen.speaker.say("Mañana a las 10 dentista")
        XCTAssertEqual(screen.dictation.phase, .listening, "Un toque corto no lo corta")
        screen.dictation.tapped {}
        screen.speaker.say("Mañana a las 10 dentista", final: true)
        XCTAssertEqual(screen.dictation.phase, .off, "Otro toque lo termina")
        screen.expect("Mañana a las 10 dentista")
        // Hablar apretando sigue terminando al soltar.
        press(blocking: 0)
        await screen.wait("Escucha con el dedo puesto") { screen.dictation.phase == .listening }
        await screen.wait("Ya es hablar apretando") { screen.dictation.isHolding }
        screen.speaker.say("con Ana")
        screen.dictation.pressed(false) {}
        XCTAssertEqual(screen.dictation.phase, .finishing, "Al soltar deja de escuchar")
        screen.speaker.say("con Ana", final: true)
        XCTAssertEqual(screen.dictation.phase, .off)
        screen.expect("Mañana a las 10 dentista, con Ana")
        screen.close()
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
    /// lista deslizable de SwiftUI. El de cada pestaña está fuera.
    @MainActor func testTheFieldsLiveOutsideTheScrollingContent() async throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        func find(_ view: UIView) -> HilanteTextInput.ComposerTextView? {
            view as? HilanteTextInput.ComposerTextView ?? view.subviews.lazy.compactMap(find).first
        }
        let nav = NavigationCoordinator()
        for screen in [AnyView(MiDiaView()), AnyView(TareasView()), AnyView(CalendarioView()), AnyView(NovaView())] {
            let window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(rootView: screen
                .environmentObject(store).environmentObject(nav).environmentObject(nav.bar).environmentObject(ToastManager()))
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

    /// Escribir, borrar o reemplazar mientras el micrófono todavía se abre: vale lo que se escribe.
    @MainActor func testWritingWhileTheMicrophoneOpensKeepsEveryLetter() async throws {
        for (edit, expected) in [("escribir", "Comprar pan hoy"), ("borrar", "Comprar pa"), ("reemplazar", "Comprar leche")] {
            let screen = try await Screen("Comprar pan", keyboard: true)
            screen.speaker.opensIn = 0.6
            screen.dictation.start(in: screen.field.text) { if case .wrote(let text) = $0 { screen.field.text = text } }
            await screen.wait("Se está abriendo") { screen.dictation.phase == .opening }
            switch edit {
            case "escribir": screen.input.insertText(" hoy")
            case "borrar": screen.input.deleteBackward()
            default:
                screen.input.selectedRange = (screen.input.text as NSString).range(of: "pan")
                screen.input.insertText("leche")
            }
            await screen.wait("Escribir manda: \(edit)") { screen.dictation.phase == .off && screen.field.text == expected }
            try await Task.sleep(for: .milliseconds(900))
            XCTAssertEqual(screen.dictation.phase, .off, "Y no empieza a escuchar después")
            screen.expect(expected, edit)
            screen.close()
        }
    }

    /// En un iPhone lento, iOS abre el teclado y no lleva el cursor adonde se tocó.
    @MainActor func testTheCaretGoesWhereTheTextWasTouched() async throws {
        for (iOSMovesIt, opensAfter) in [(false, 0), (true, 0), (false, 4.5)] {
            let screen = try await Screen()
            await screen.dictate()
            screen.speaker.say("Mañana tengo fútbol")
            screen.expect("Mañana tengo fútbol")
            screen.input.touched(at: CGPoint(x: 3, y: screen.input.bounds.height / 2))
            // Un iPhone muy cargado puede tardar varios segundos en abrir el teclado.
            try await Task.sleep(for: .seconds(opensAfter))
            screen.input.becomeFirstResponder()
            await screen.wait("Deja de escuchar") { screen.dictation.phase != .listening }
            if iOSMovesIt { screen.input.selectedRange = NSRange(location: 6, length: 0) }
            screen.speaker.say("Mañana tengo fútbol a las 9", final: true)
            await screen.wait("Llega el resto") { screen.dictation.phase == .off && screen.field.text == "Mañana tengo fútbol a las 9" }
            try await Task.sleep(for: .milliseconds(600))
            XCTAssertEqual(screen.input.selectedRange, NSRange(location: iOSMovesIt ? 6 : 0, length: 0), iOSMovesIt ? "Manda iOS" : "Donde se tocó")
            screen.close()
        }
        // Con el teclado ya abierto, iOS a veces solo muestra «Seleccionar» y no mueve el cursor.
        for start in [true, false] {
            let screen = try await Screen(keyboard: true)
            await screen.dictate()
            screen.speaker.say("Mañana tengo fútbol")
            screen.expect("Mañana tengo fútbol")
            screen.input.touched(at: CGPoint(x: start ? 3 : screen.input.bounds.width - 3, y: screen.input.bounds.height / 2))
            if start {
                await screen.wait("Deja de escuchar") { screen.dictation.phase != .listening }
                await screen.wait("Donde se tocó") { screen.input.selectedRange == NSRange(location: 0, length: 0) }
            } else {
                try await Task.sleep(for: .milliseconds(700))
                XCTAssertEqual(screen.dictation.phase, .listening, "Al final, donde ya está el cursor, se sigue escuchando")
            }
            screen.close()
        }
        // Moverse por el texto con el dedo no es tocarlo.
        let reading = try await Screen(keyboard: true)
        await reading.dictate()
        reading.speaker.say("Mañana tengo fútbol")
        reading.input.touched(at: CGPoint(x: 3, y: reading.input.bounds.height / 2))
        reading.input.delegate?.scrollViewWillBeginDragging?(reading.input)
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(reading.dictation.phase, .listening)
        reading.close()
        // Abrir el teclado sin haber tocado el texto deja el cursor al final.
        let screen = try await Screen()
        await screen.dictate()
        screen.speaker.say("Mañana tengo fútbol", final: true)
        screen.input.becomeFirstResponder()
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(screen.input.selectedRange.location, 19)
        screen.close()
    }

    /// Donde se vería el cursor es donde queda, en cualquier renglón y con letras de más de un signo.
    @MainActor func testThePlaceNearATouchIsWhereTheCaretWouldBe() async throws {
        let long = "Comprar 🥖 y 👨‍👩‍👧 café, después llamar a Ana para confirmar la hora del ensayo y avisarle a Leo que lleve las partituras"
        // La última no cabe en el campo: queda más texto arriba o abajo de lo que se ve.
        for text in ["Mañana tengo clase", long, "Pan\nLeche\n\nCafé", "", Array(repeating: long, count: 12).joined(separator: ". ")] {
            let screen = try await Screen(text)
            let input = try XCTUnwrap(screen.input), whole = text as NSString
            func caret(_ place: Int) throws -> CGRect { input.caretRect(for: try XCTUnwrap(input.position(from: input.beginningOfDocument, offset: place))) }
            func isSeen(_ caret: CGRect) -> Bool { caret.maxY > input.textContainerInset.top }
            // Recién puesto, el campo todavía mide un renglón y lo de abajo no tiene lugar; después ya creció.
            for hasGrown in [false, true] {
                if hasGrown { await screen.wait("Crece el campo") { (try? caret(whole.length)).map(isSeen) == true } }
                var place = 0, last = 0
                while place <= whole.length {
                    let here = try caret(place)
                    guard isSeen(here) else { XCTAssertFalse(hasGrown); break }
                    last = place
                    let found = try XCTUnwrap(input.caretPlace(near: CGPoint(x: here.midX, y: here.midY)))
                    XCTAssertEqual(try caret(found), here, "\(text.prefix(12)) en \(place)")
                    XCTAssertTrue(found == whole.length || whole.rangeOfComposedCharacterSequence(at: found).location == found, "Parte una letra en \(found)")
                    guard place < whole.length else { break }
                    place = NSMaxRange(whole.rangeOfComposedCharacterSequence(at: place))
                }
                // Arriba del primer renglón y debajo del último que se ve, al comienzo y al final.
                XCTAssertEqual(input.caretPlace(near: CGPoint(x: -20, y: -20)), 0)
                XCTAssertEqual(input.caretPlace(near: CGPoint(x: 9_999, y: 9_999)), last)
                if hasGrown { XCTAssertEqual(last, whole.length) }
            }
            screen.close()
        }
    }

    /// iOS a veces avisa de un cambio que no cambió nada, y con eso se dejaba de escuchar.
    @MainActor func testANoticeWithoutChangesKeepsListening() async throws {
        for keyboard in [false, true] {
            let screen = try await Screen("Comprar", keyboard: keyboard)
            await screen.dictate()
            screen.speaker.say("pan")
            screen.input.delegate?.textViewDidChange?(screen.input)
            XCTAssertEqual(screen.dictation.phase, .listening)
            screen.speaker.say("pan y leche", final: true)
            screen.expect("Comprar, pan y leche")
            screen.close()
        }
    }

    /// Al cerrarse, el teclado corrige la última palabra escrita: se sigue escuchando con la corrección.
    @MainActor func testACorrectionFromTheKeyboardKeepsListening() async throws {
        let screen = try await Screen("Comprar oan")
        await screen.dictate()
        screen.speaker.say("y leche")
        screen.input.textStorage.replaceCharacters(in: (screen.input.text as NSString).range(of: "oan"), with: "pan")
        screen.input.delegate?.textViewDidChange?(screen.input)
        XCTAssertEqual(screen.dictation.phase, .listening)
        screen.expect("Comprar pan, y leche")
        screen.speaker.say("y leche descremada")
        screen.expect("Comprar pan, y leche descremada")
        screen.dictation.cancel()
        await screen.wait("Cancelar deja lo escrito, ya corregido") { screen.field.text == "Comprar pan" }
        screen.close()
    }

    /// Una pregunta encima cierra el teclado y iOS lo vuelve a abrir solo: nadie tocó el texto.
    @MainActor func testTheKeyboardComingBackOnItsOwnKeepsListening() async throws {
        let screen = try await Screen(keyboard: true)
        await screen.dictate()
        screen.speaker.say("Comprar pan")
        screen.input.resignFirstResponder()
        await screen.wait("Se cierra") { !screen.input.isFirstResponder }
        XCTAssertEqual(screen.dictation.phase, .listening)
        screen.input.becomeFirstResponder()
        await screen.wait("Vuelve") { screen.input.isFirstResponder }
        XCTAssertEqual(screen.dictation.phase, .listening)
        screen.speaker.say("Comprar pan y leche", final: true)
        screen.expect("Comprar pan y leche")
        screen.close()
    }

    /// Habló, no se le entendió y tocó «Enviar»: mandar solo lo que ya estaba escrito es mandar la mitad.
    @MainActor func testSendingWithoutUnderstandingTheVoiceAsksInsteadOfSendingHalf() async throws {
        for spoke in [true, false] {
            let screen = try await Screen("Comprar pan")
            await screen.dictate()
            let service = screen.speaker.service
            for _ in 0..<8 {
                service.receiveSound(.init(decibels: spoke ? [-72, -45, -42, -44, -46] : [-72, -70, -73, -71, -69]), generation: service.sessionGeneration)
            }
            screen.dictation.send()
            screen.speaker.say("", final: true)
            await screen.wait("Termina") { screen.dictation.phase == .off }
            XCTAssertEqual(screen.sent, spoke ? [] : ["Comprar pan"])
            XCTAssertEqual(screen.dictation.message, spoke ? FieldDictation.unheard : nil)
            screen.expect("Comprar pan")
            screen.close()
        }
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
        for reason in [NovaLiveService.Interruption.background, .leftScreen, .audioSession, .routeChanged] {
            let screen = try await Screen()
            screen.waitsForTheEnd()
            await screen.dictate()
            XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled, "Mientras escucha, la pantalla no se apaga")
            screen.speaker.say("Llamar a mi")
            screen.dictation.leave(reason)
            await screen.wait("El micrófono se cierra en el acto") { screen.speaker.closed == 1 }
            XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
            XCTAssertEqual(screen.dictation.phase, .finishing)
            screen.speaker.say("Llamar a mi hermano", final: true)
            screen.expect("Llamar a mi hermano", "Lo que se alcanzó a decir llega igual")
            XCTAssertEqual(screen.dictation.phase, .off)
            XCTAssertEqual(screen.dictation.message?.contains("Tu texto sigue aquí"), true)
            XCTAssertTrue(screen.sent.isEmpty, "Salir no envía")
            screen.close()
        }
    }

    /// Tocar «Enviar» y cambiar de pestaña o bloquear el iPhone en ese instante: sale completo.
    @MainActor func testLeavingAfterSendingWaitsForTheLastWords() async throws {
        for reason in [NovaLiveService.Interruption.background, .leftScreen, .audioSession] {
            let screen = try await Screen("Hoy")
            await screen.dictate()
            screen.speaker.say("fútbol a las 9")
            screen.dictation.send()
            screen.dictation.leave(reason)
            XCTAssertTrue(screen.sent.isEmpty)
            screen.speaker.say("fútbol a las 9 de la noche", final: true)
            XCTAssertEqual(screen.sent, ["Hoy, fútbol a las 9 de la noche"])
            await screen.wait("Se cierra una sola vez") { screen.speaker.closed == 1 }
            screen.close()
        }
    }

    /// Cambiar de pestaña saca el campo de la pantalla antes de que lleguen las últimas palabras:
    /// al volver están ahí, y el cursor se ve.
    @MainActor func testTheLastWordsArriveWithTheFieldOffScreen() async throws {
        let screen = try await Screen()
        screen.waitsForTheEnd()
        await screen.dictate()
        screen.speaker.say("Comprar pan")
        let host = screen.window.rootViewController
        screen.window.rootViewController = UIViewController()
        await screen.wait("El campo salió de la pantalla") { screen.input.window == nil }
        screen.dictation.leave(.leftScreen)
        try await Task.sleep(for: .milliseconds(300))
        screen.speaker.say("Comprar pan y leche", final: true)
        screen.expect("Comprar pan y leche")
        XCTAssertEqual(screen.input.tintColor.cgColor.alpha, 1, "El cursor vuelve a verse")
        screen.window.rootViewController = host
        await screen.wait("Vuelve") { screen.input.window != nil }
        await screen.wait("Con su color definitivo") { screen.isFirm }
        screen.expect("Comprar pan y leche")
        screen.close()
    }

    /// Escribir mientras se dicta avisa primero lo escrito: con el campo todavía vacío, un mensaje
    /// que había fallado se ponía encima y cerraba el teclado.
    @MainActor func testTypingWhileDictatingTellsTheTextBeforeTheEnd() async throws {
        let screen = try await Screen(keyboard: true)
        var atEnd: String?
        screen.dictation.start(in: "") { event in if case .ended = event { atEnd = screen.field.text } }
        await screen.wait("Está escuchando") { screen.dictation.phase == .listening }
        screen.input.insertText("h")
        await screen.wait("Se deja de escuchar") { screen.dictation.phase == .off }
        XCTAssertEqual(atEnd, "h")
        XCTAssertTrue(screen.input.isFirstResponder)
        screen.close()
    }

    /// La barra que sigue la voz no hace medir el texto en cada cuadro.
    @MainActor func testTheVoiceBarDoesNotLayOutTheTextOnEveryFrame() async throws {
        let screen = try await Screen()
        await screen.dictate()
        screen.speaker.say("Comprar pan")
        try await Task.sleep(for: .milliseconds(1_200))
        // Cada vez que se mide, el texto de ejemplo se vuelve a esconder.
        var measured = 0
        for turn in 0..<10 {
            screen.input.placeholderLabel.isHidden = false
            // La voz sube y baja, y la barra con ella.
            screen.speaker.service.meter.hear(.init(decibels: [turn.isMultiple(of: 2) ? -30 : -75]), at: ProcessInfo.processInfo.systemUptime)
            try await Task.sleep(for: .milliseconds(80))
            if screen.input.placeholderLabel.isHidden { measured += 1 }
        }
        XCTAssertLessThan(measured, 4)
        screen.close()
    }

    /// Salir antes de que el micrófono abra: no empieza a escuchar cuando ya nadie lo ve.
    @MainActor func testLeavingWhileOpeningNeverListens() async throws {
        for wait in [0, 0.3] {
            let screen = try await Screen("Comprar pan")
            screen.speaker.opensIn = wait
            screen.dictation.start(in: screen.field.text) { _ in }
            // Primero en el mismo instante, y después con el micrófono ya abriéndose.
            if wait > 0 { try await Task.sleep(for: .milliseconds(100)) }
            screen.dictation.leave(.leftScreen)
            XCTAssertEqual(screen.dictation.phase, .off)
            try await Task.sleep(for: .milliseconds(700))
            XCTAssertEqual(screen.speaker.opened, wait > 0 ? 1 : 0)
            XCTAssertEqual(screen.speaker.opened, screen.speaker.closed)
            XCTAssertEqual(screen.dictation.phase, .off)
            screen.expect("Comprar pan")
            XCTAssertNil(screen.dictation.message)
            screen.close()
        }
    }

    /// Mantener apretado y soltar antes de que abra: no queda escuchando solo, y se explica.
    @MainActor func testReleasingBeforeTheMicrophoneOpensDoesNotLeaveItListening() async throws {
        let screen = try await Screen()
        screen.speaker.opensIn = 2
        func start() { screen.dictation.start(in: screen.field.text) { _ in } }
        screen.dictation.pressed(true, start: start)
        await screen.wait("Mantenerlo apretado empieza") { screen.dictation.phase == .opening }
        try await Task.sleep(for: .seconds(1.5))
        XCTAssertEqual(screen.dictation.phase, .opening)
        screen.dictation.pressed(false, start: start)
        screen.dictation.tapped(start: start)
        XCTAssertEqual(screen.dictation.phase, .off)
        XCTAssertEqual(screen.dictation.message, FieldDictation.missed)
        await screen.wait("El que llega tarde se cierra") { screen.speaker.opened == 1 && screen.speaker.closed == 1 }
        XCTAssertEqual(screen.dictation.phase, .off)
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
        // «A las nueve de la noche» puede terminar en «a las 9»: igual se dice por qué dejó de escuchar.
        let other = try await Screen("Hoy")
        await other.dictate(limit: 20)
        other.speaker.say("fútbol a las nueve de la noche")
        other.speaker.say("fútbol a las 9", final: true)
        other.expect("Hoy, fútbol a las 9")
        XCTAssertEqual(other.dictation.message, FieldDictation.full)
        other.close()
    }

    /// El texto de ejemplo se ve entero en todos los iPhone (desde el SE hasta el más ancho), y
    /// la primera palabra no cambia el alto del campo.
    @MainActor func testTheHintFitsWhileListeningAtEveryWidth() async throws {
        for width in [207, 215, 222, 225, 230, 234, 272] as [CGFloat] {
            let screen = try await Screen()
            screen.field.width = width
            screen.field.placeholder = FieldDictation.hint
            await screen.dictate()
            try await Task.sleep(for: .milliseconds(200))
            let height = screen.field.height
            XCTAssertLessThanOrEqual(screen.input.placeholderLabel.frame.maxY, screen.input.bounds.height + 0.5, "Se corta con \(width)")
            screen.speaker.say("Hoy")
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertEqual(screen.field.height, height, "El campo salta con \(width)")
            screen.close()
        }
    }

    /// Un texto muy largo se pinta sin transiciones, igual que con «Reducir movimiento»: lo que
    /// el iPhone ya no va a cambiar se afirma en el momento, no al terminar.
    @MainActor func testALongDictationBecomesFirmWhileStillListening() async throws {
        let screen = try await Screen()
        await screen.dictate()
        let words = String(repeating: "comprar pan y leche ", count: 60).trimmingCharacters(in: .whitespaces)
        screen.speaker.say(words)
        await screen.wait("Se ve en gris") { !screen.doubtful.isEmpty }
        screen.speaker.say(words, closes: true)
        await screen.wait("Se afirma sin dejar de escuchar") { screen.isFirm }
        XCTAssertEqual(screen.dictation.phase, .listening)
        screen.close()
    }

    /// Subir a releer lo dictado no pelea con el campo, que vuelve abajo solo con algo nuevo.
    @MainActor func testScrollingUpToReadStaysUntilSomethingNewArrives() async throws {
        let screen = try await Screen()
        await screen.dictate()
        let words = String(repeating: "comprar pan y leche ", count: 30).trimmingCharacters(in: .whitespaces)
        func redraw() { screen.input.setNeedsLayout(); screen.input.layoutIfNeeded() }
        screen.speaker.say(words)
        await screen.wait("Sigue a lo último") { screen.input.isScrollEnabled && screen.input.contentOffset.y > 20 }
        try await Task.sleep(for: .milliseconds(400))
        screen.input.delegate?.scrollViewWillBeginDragging?(screen.input)
        screen.input.contentOffset = .zero
        for _ in 0..<5 { redraw(); try await Task.sleep(for: .milliseconds(60)) }
        XCTAssertEqual(screen.input.contentOffset.y, 0, accuracy: 1, "Se queda donde está leyendo")
        screen.speaker.say(words + " y huevos")
        await screen.wait("Lo nuevo se ve") { screen.input.contentOffset.y > 20 }
        screen.close()

        // Tocar una palabra de arriba para corregirla: el campo tampoco se va de ahí.
        let editing = try await Screen(keyboard: true)
        await editing.dictate()
        editing.speaker.say(words)
        await editing.wait("Sigue a lo último") { editing.input.isScrollEnabled && editing.input.contentOffset.y > 20 }
        try await Task.sleep(for: .milliseconds(400))
        editing.input.delegate?.scrollViewWillBeginDragging?(editing.input)
        editing.input.contentOffset = .zero
        editing.input.selectedRange = NSRange(location: 6, length: 0)
        await editing.wait("Deja de escuchar") { editing.dictation.phase == .finishing }
        editing.speaker.say(words + " y huevos", final: true)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(editing.input.contentOffset.y, 0, accuracy: 8, "Se ve la palabra que tocó")
        editing.close()
    }

    /// Tocar el texto cuando el micrófono todavía se está abriendo: no se dicta, y el cursor queda ahí.
    @MainActor func testTouchingTheTextWhileOpeningKeepsTheCursorThere() async throws {
        let screen = try await Screen("Comprar pan mañana", keyboard: true)
        screen.dictation.start(in: screen.field.text) { _ in }
        XCTAssertEqual(screen.dictation.phase, .opening)
        screen.input.selectedRange = NSRange(location: 8, length: 0)
        XCTAssertEqual(screen.dictation.phase, .off)
        XCTAssertEqual(screen.input.selectedRange, NSRange(location: 8, length: 0))
        screen.expect("Comprar pan mañana")
        screen.close()
    }

    /// Una tilde a medio componer (teclado físico) no deja en gris lo dictado.
    @MainActor func testAHalfComposedLetterDoesNotLeaveTheInkGrey() async throws {
        let screen = try await Screen(keyboard: true)
        await screen.dictate()
        screen.speaker.say("Comprar pan")
        await screen.wait("Se ve en gris") { !screen.doubtful.isEmpty }
        screen.input.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0))
        await screen.wait("Escribir termina el dictado") { screen.dictation.phase == .off }
        // Terminar la letra toma un momento: la tinta ya se habría secado.
        try await Task.sleep(for: .milliseconds(600))
        screen.input.insertText("á")
        await screen.wait("Llega lo escrito") { screen.field.text == "Comprar paná" }
        await screen.wait("Todo queda firme") { screen.isFirm }
        screen.close()
    }

    /// Arrepentirse mientras dice «Enviando…»: no sale, y lo dictado queda escrito.
    @MainActor func testChangingYourMindWhileSendingKeepsTheText() async throws {
        let screen = try await Screen()
        await screen.dictate()
        screen.speaker.say("Mañana dentista")
        screen.dictation.send()
        screen.dictation.holdSend()
        screen.speaker.say("Mañana dentista a las 10", final: true)
        XCTAssertTrue(screen.sent.isEmpty)
        XCTAssertEqual(screen.dictation.phase, .off)
        screen.expect("Mañana dentista a las 10")
        screen.close()
    }

    /// Lo que había fallado salió mientras se dictaba encima: en el campo queda solo lo nuevo.
    @MainActor func testWhatWasSentMeanwhileLeavesTheField() async throws {
        let screen = try await Screen("Hoy tengo fútbol")
        await screen.dictate()
        screen.speaker.say("Comprar pan")
        screen.dictation.forgetOriginal("Otro mensaje")
        screen.expect("Hoy tengo fútbol, comprar pan", "Uno distinto no lo toca")
        screen.dictation.forgetOriginal("Hoy tengo fútbol")
        screen.expect("Comprar pan")
        screen.speaker.say("Comprar pan y leche")
        screen.expect("Comprar pan y leche")
        screen.dictation.cancel()
        screen.expect("", "Cancelar tampoco trae de vuelta lo que ya se envió")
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
        // El rato apretado se cuenta de a poco: en un equipo ocupado toma más que por el reloj.
        await screen.wait("Se mantiene apretado") { dictation.isHolding }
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

    /// En un iPhone chico «Pregunta o pide un plan» pasaba a dos renglones y la barra crecía sin nada escrito.
    @MainActor func testTheHintTakesOneLineWhenItAlmostFits() {
        let view = HilanteTextInput.ComposerTextView(frame: CGRect(x: 0, y: 0, width: 174, height: 36), textContainer: nil)
        view.font = .systemFont(ofSize: 17)
        view.textContainerInset = UIEdgeInsets(top: 7, left: 0, bottom: 7, right: 0)
        view.textContainer.lineFragmentPadding = 0
        var height: CGFloat = 0
        view.heightChanged = { height = $0 }
        view.placeholderLabel.text = "Pregunta o pide un plan"
        view.refreshLayout()
        let one = height
        XCTAssertEqual(view.placeholderLabel.numberOfLines, 1)
        XCTAssertLessThan(one, 40)
        XCTAssertLessThanOrEqual(view.placeholderLabel.frame.height, 21)
        // Donde no cabe ni achicado, sigue en dos renglones y se lee entero.
        view.frame.size.width = 120
        view.refreshLayout()
        XCTAssertEqual(view.placeholderLabel.numberOfLines, 0)
        XCTAssertGreaterThan(height, one + 15)
        // Con algo escrito, la barra mide lo que lo escrito.
        view.text = "Pan"
        view.refreshLayout()
        XCTAssertEqual(height, one, accuracy: 1)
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
        let halfway = DictationInk.look(of: ink.words[0], at: 10.25).opacity
        XCTAssertGreaterThan(halfway, 0.3, "Aparece de a poco")
        XCTAssertLessThan(halfway, 0.7, "Aparece de a poco")
        XCTAssertEqual(DictationInk.look(of: ink.words[0], at: 10.5).opacity, 1)
        XCTAssertEqual(DictationInk.look(of: ink.words[0], at: 10.5).firmness, 0)
        // Corregir una palabra no la hace parpadear.
        ink.follow(text("Mañana al dentista"), at: 11)
        XCTAssertEqual(DictationInk.look(of: ink.words[1], at: 11).opacity, 1)
        XCTAssertEqual(DictationInk.look(of: ink.words[2], at: 11).opacity, 0)
        ink.follow(text("Mañana al dentista", settled: 9), at: 12)
        XCTAssertEqual(DictationInk.look(of: ink.words[0], at: 12.5).firmness, 1)
        XCTAssertNil(ink.words[2].firm)
        // Lo que llega antes de que se vea lo anterior espera su turno, pero nunca mucho.
        var fast = DictationInk()
        fast.follow(text("uno dos tres cuatro"), at: 30)
        fast.follow(text("uno dos tres cuatro cinco"), at: 30.05)
        XCTAssertGreaterThan(fast.words[4].born, fast.words[3].born)
        fast.follow(text((1...60).map(String.init).joined(separator: " ")), at: 31)
        XCTAssertTrue(fast.words.allSatisfy { $0.born <= 31 + DictationInk.longestWait })
        // Con «Reducir movimiento» cada cosa aparece ya terminada.
        var calm = DictationInk()
        calm.follow(text("Mañana", settled: 6), at: 20, calm: true)
        XCTAssertEqual(DictationInk.look(of: calm.words[0], at: 20).opacity, 1)
        XCTAssertEqual(DictationInk.look(of: calm.words[0], at: 20).firmness, 1)
    }

    func testTheWaveFollowsTheVoiceAndNothingElse() throws {
        let size = CGSize(width: 220, height: 26)
        func wave(_ voice: [CGFloat?]) -> VoiceWave {
            var wave = VoiceWave(capacity: 42)
            for level in voice { for _ in 0..<60 { wave.advance(by: 1.0 / 60, voice: level) } }
            return wave
        }
        let silence = wave([0, 0]).lines(in: size)
        XCTAssertTrue(silence.allSatisfy { $0.height < VoiceWave.line + 0.5 }, "En silencio son puntos")
        XCTAssertGreaterThan(silence.count, 35, "Los puntos llenan la línea desde el principio")
        let speaking = wave([0.8]), quietly = wave([0.4])
        XCTAssertGreaterThan(speaking.heights[2], 0.6)
        XCTAssertLessThan(quietly.heights[2], speaking.heights[2] - 0.2, "Hablar más bajo se ve más bajo")
        XCTAssertLessThan(try XCTUnwrap(wave([0.8, 0]).heights.first), 0.05, "Al callar, baja")
        XCTAssertTrue(wave([0.8, nil]).heights.allSatisfy { $0 < 0.05 }, "Al terminar se apaga")
        XCTAssertTrue(speaking.lines(in: size).allSatisfy { $0.height <= size.height && $0.x <= size.width }, "No se sale de su lugar")
        // Avanzan sin saltos: entre un cuadro y otro, cada línea se mueve apenas.
        var moving = speaking
        for _ in 0..<30 {
            let before = moving.lines(in: size)
            moving.advance(by: 1.0 / 60, voice: 0.8)
            let after = moving.lines(in: size)
            for line in before.dropFirst(2).dropLast(3) {
                XCTAssertLessThan(after.map { abs($0.x - line.x) }.min() ?? 99, 1.3)
            }
        }
        // Un nivel imposible o una pausa larga del sistema no lo rompen.
        var odd = VoiceWave(capacity: 0)
        odd.advance(by: 40, voice: .nan)
        odd.advance(by: 40, voice: 7)
        XCTAssertTrue(odd.lines(in: size).allSatisfy { $0.height.isFinite && $0.height <= size.height })
    }

    /// En un iPhone la voz llega muy baja: el texto se escribía y las ondas quedaban quietas.
    /// Del audio a las líneas, con el volumen de cada micrófono y como lo entrega iOS, de a 0,1 s.
    @MainActor func testTheWaveMovesWithAnyVoiceAndMicrophone() throws {
        let rate = 48_000.0, chunk = 4_800
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        /// Tres segundos de lugar y cuatro de voz: sílabas, y una pausa entre palabras.
        /// Al ruido se acostumbra en los primeros dos segundos.
        func heights(voice: Float?, room: Float) throws -> (quiet: [CGFloat], talking: [CGFloat]) {
            let meter = VoiceMeter()
            var wave = VoiceWave(capacity: 40), quiet: [CGFloat] = [], talking: [CGFloat] = [], noise = SystemRandomNumberGenerator()
            for part in 0..<70 {
                let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(chunk)))
                buffer.frameLength = AVAudioFrameCount(chunk)
                let samples = try XCTUnwrap(buffer.floatChannelData?.pointee)
                for index in 0..<chunk {
                    let time = Double(part * chunk + index) / rate
                    // Corrido, como puede entregarlo un micrófono: eso no suena.
                    var sample = 0.01 + Float.random(in: -1...1, using: &noise) * 1.73 * pow(10, room / 20)
                    if let voice, time >= 3, time.truncatingRemainder(dividingBy: 0.9) < 0.75 {
                        let syllable = Float(abs(sin(time * 4 * .pi)))
                        sample += syllable * Float(sin(time * 2 * .pi * 160)) * 2 * pow(10, voice / 20)
                    }
                    samples[index] = sample
                }
                let start = Double(part) * 0.1
                meter.hear(VoiceSound(buffer), at: start)
                for frame in 0..<6 {
                    wave.advance(by: 1.0 / 60, voice: CGFloat(meter.level(at: start + Double(frame) / 60)))
                    guard let newest = wave.heights.first else { continue }
                    if start < 3 { if start > 2.2 { quiet.append(newest) } } else if start > 3.3 { talking.append(newest) }
                }
            }
            return (quiet, talking)
        }
        for voice in [Float(-22), -35, -45, -52] {
            let drawn = try heights(voice: voice, room: -75)
            XCTAssertLessThan(drawn.quiet.max() ?? 1, 0.05, "En silencio son puntos")
            XCTAssertGreaterThan(drawn.talking.max() ?? 0, 0.7, "Voz a \(voice) dB")
            XCTAssertGreaterThan((drawn.talking.max() ?? 0) - (drawn.talking.min() ?? 1), 0.4, "Sube y baja con las palabras, a \(voice) dB")
        }
        XCTAssertGreaterThan(try heights(voice: -60, room: -78).talking.max() ?? 0, 0.3, "Hablar muy bajo también se nota")
        for room in [Float(-75), -55, -38] {
            let drawn = try heights(voice: nil, room: room)
            XCTAssertLessThan((drawn.quiet + drawn.talking).max() ?? 1, 0.05, "El ruido parejo de un lugar no es voz, a \(room) dB")
        }
        // Quien habla apenas toca el micrófono se ve desde la primera palabra.
        let early = VoiceMeter()
        early.hear(VoiceSound(decibels: [-46, -44, -45, -47, -45]), at: 5)
        XCTAssertGreaterThan(early.level(at: 5.05), 0.5)
        // Un trozo sin audio o con un valor imposible no lo rompe, y sin audio nuevo no queda arriba.
        let meter = VoiceMeter()
        meter.hear(VoiceSound(decibels: []), at: 10)
        XCTAssertEqual(meter.level(at: 10), 0)
        meter.hear(VoiceSound(decibels: [.nan, -.infinity, -160, 20]), at: 10)
        XCTAssertTrue((0..<50).allSatisfy { (0...1).contains(meter.level(at: 9.9 + Double($0) / 50)) })
        XCTAssertGreaterThan(meter.level(at: 10.07), 0.5)
        XCTAssertEqual(meter.level(at: 11), 0)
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

    /// La misma respuesta se ve en Hoy y en Agenda: la pestaña que se deja no apaga la lectura de la que se abre.
    func testLeavingATabDoesNotStopTheReadingInAnother() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Texto para leer")
        let reply = try XCTUnwrap(subject.homeReply)
        subject.setHomeReplyReading(reply.id, reading: true, on: .calendario)
        subject.setHomeReplyReading(reply.id, reading: true, on: .miDia)
        subject.setHomeReplyReading(reply.id, reading: false, on: .calendario)
        subject.refreshHomeReply(now: reply.timestamp.addingTimeInterval(601))
        XCTAssertEqual(subject.homeReply?.id, reply.id)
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
        XCTAssertEqual(reply.receiptNotes, "Ya tenías «QA pan» en tus tareas.")
    }
}
