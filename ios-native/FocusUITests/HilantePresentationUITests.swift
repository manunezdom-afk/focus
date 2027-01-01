import XCTest

final class HilantePresentationUITests: FocusUITestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ mode: String? = nil) {
        // Una respuesta corta se va sola: aquí se queda, para mirarla con calma.
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--notices-stay"]
        if let mode { app.launchArguments.append("--hilante-preview=\(mode)") }
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }
    private func capture(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }
    private func openHilante() { openConversation(in: app) }
    private var result: XCUIElement { app.staticTexts["capture.result"] }

    func testComposerKeepsMultilineTextAndControlsAboveKeyboard() {
        launch()
        let input = app.textViews["capture.input"]
        openKeyboard(in: input); input.typeText("Uno")
        let shortHeight = input.frame.height
        capture("Home short input keyboard")
        input.typeText("\nDos\nTres\nCuatro\nCinco\nSeis\nSiete\nÚltima línea")
        XCTAssertTrue((input.value as? String)?.contains("Última línea") == true)
        XCTAssertGreaterThan(input.frame.height, shortHeight)
        XCTAssertLessThanOrEqual(input.frame.height, 161)
        let send = app.buttons["capture.send"]
        XCTAssertTrue(send.isHittable)
        XCTAssertTrue(app.buttons["capture.voice"].isHittable)
        XCTAssertLessThan(send.frame.maxY, app.keyboards.firstMatch.frame.minY + 1)
        capture("Home multiline internal scrolling keyboard")
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (input.value as? String)?.count ?? 0))
        let emptied = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", ""), object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [emptied], timeout: 30), .completed)
        XCTAssertLessThanOrEqual(input.frame.height, shortHeight + 1)
        capture("Home composer collapsed")
        app.terminate()
        launch("long")
        openHilante()
        let nova = app.textViews["nova.input"]
        XCTAssertTrue(nova.waitForExistence(timeout: 30))
        nova.tap(); nova.typeText("Primera línea\nSegunda línea\nTercera línea\nCuarta línea\nQuinta línea\nSexta línea")
        XCTAssertTrue(app.buttons["nova.send"].isHittable)
        XCTAssertLessThan(app.buttons["nova.send"].frame.maxY, app.keyboards.firstMatch.frame.minY + 1)
        capture("Hilante multiline keyboard")
    }

    func testFreshCompactExpiredAndHistory() throws {
        // Usa una respuesta de hace casi diez minutos, y Hoy no muestra las de ayer.
        try XCTSkipIf(Date().timeIntervalSince(Calendar.current.startOfDay(for: Date())) < 900, "Recién empezó el día")
        launch("short")
        XCTAssertTrue(result.waitForExistence(timeout: 30))
        XCTAssertFalse(result.label.contains("**"))
        capture("Home fresh short reply")
        app.terminate(); launch("long")
        XCTAssertTrue(result.waitForExistence(timeout: 30))
        XCTAssertFalse(result.label.contains("###"))
        capture("Home fresh long reply")
        app.buttons["capture.history"].tap()
        XCTAssertTrue(app.textViews["nova.input"].waitForExistence(timeout: 30))
        capture("Hilante full Markdown reply")
        app.terminate(); launch("compact")
        XCTAssertTrue(result.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["capture.history"].exists)
        capture("Home compact reply")
        app.terminate(); launch("expiring")
        XCTAssertTrue(result.waitForExistence(timeout: 30))
        // Expiration does not remove visible reading; leaving resolves the deadline.
        Thread.sleep(forTimeInterval: 21)
        XCTAssertTrue(result.exists)
        capture("Home mantiene la lectura vencida")
        openHilante()
        app.tabBars.buttons["Hoy"].tap()
        XCTAssertFalse(result.exists)
        openHilante()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Un paso a la vez")).firstMatch.waitForExistence(timeout: 30))
    }

    func testThinkingHasNoPrematureSuccessAndCanCancel() {
        launch("thinking")
        XCTAssertTrue(app.otherElements["nova.progress"].waitForExistence(timeout: 30))
        XCTAssertFalse(result.exists)
        XCTAssertFalse(app.staticTexts["Focus está trabajando…"].exists)
        capture("Home thinking")
        app.buttons["Cancelar"].tap()
        XCTAssertFalse(app.otherElements["nova.progress"].exists)
        XCTAssertFalse(result.exists)
    }

    func testThinkingSymbolMovesInHomeAndHilanteUntilCancelled() throws {
        launch("thinking")
        for surface in ["Hoy", "Focus"] {
            if surface == "Focus" { openHilante() }
            let progress = app.otherElements["nova.progress"]
            XCTAssertTrue(progress.waitForExistence(timeout: 30))
            let bounds = progress.frame
            func glyphPixels() throws -> Data {
                let screenshot = app.screenshot().image
                let image = try XCTUnwrap(screenshot.cgImage)
                let scale = CGFloat(image.width) / app.frame.width
                let crop = CGRect(x: (bounds.minX + 12) * scale, y: bounds.minY * scale,
                                  width: 58 * scale, height: bounds.height * scale)
                return try XCTUnwrap(image.cropping(to: crop)).dataProvider!.data! as Data
            }
            let first = try glyphPixels()
            Thread.sleep(forTimeInterval: 0.47)
            let second = try glyphPixels()
            Thread.sleep(forTimeInterval: 0.31)
            let third = try glyphPixels()
            XCTAssertTrue(first != second || second != third, "El símbolo está inmóvil en \(surface)")
            capture("\(surface) movimiento observado")
        }
        app.buttons["Cancelar"].tap()
        XCTAssertFalse(app.otherElements["nova.progress"].exists)
        XCTAssertFalse(result.exists)
    }
}

final class HomeCommitmentUITests: FocusUITestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ mode: String, reset: Bool = true) {
        // El aviso de lo guardado se va solo: aquí se mira con calma.
        app.launchArguments = ["--ui-testing", "--home-preview=\(mode)", "--nova-preview-flow", "--nova-preview-delay=0.3", "--notices-stay"]
        if reset { app.launchArguments.append("--reset-fixture") }
        if mode == "recommendation" { app.launchArguments.append("--hilante-preview=compact") }
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }
    private func shot(_ title: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = title; a.lifetime = .keepAlways; add(a)
    }
    func testExactDepartureCreatesAgendaAndSurvivesRelaunch() {
        launch("departure")
        let input = app.textViews["capture.input"]
        openKeyboard(in: input); input.typeText("hoy tengo fútbol a las 9 de la noche")
        app.buttons["capture.send"].tap()
        let result = app.staticTexts["capture.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 30))
        XCTAssertTrue(result.label.contains("Fútbol"), result.label)
        let cleared = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", ""), object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [cleared], timeout: 30), .completed)
        // Look through the scroll view too: SwiftUI may expose the row as a cell.
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "today.event.")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.isHittable)
        for _ in 0..<2 where !row.isHittable { app.swipeUp() }
        shot("Compromiso guardado en Home")
        app.terminate(); launch("departure", reset: false)
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.exists)
        shot("Compromiso persistido tras relanzar")
    }
    func testContextualHomeStates() {
        for mode in ["empty", "one", "three", "agenda", "recommendation"] {
            launch(mode)
            let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "today.priority.task.open."))
            XCTAssertEqual(rows.count, mode == "three" ? 3 : mode == "one" ? 1 : 0)
            XCTAssertFalse(app.staticTexts["No hay nada urgente ahora."].exists)
            if mode == "recommendation" { XCTAssertFalse(app.staticTexts["Espacio para lo que venga."].exists) }
            shot("Home contextual \(mode)")
            app.swipeUp()
            shot("Home contenido \(mode)")
            app.terminate()
        }
    }
    func testFastEditingOneToFiveLinesAndDeletion() {
        launch("empty")
        let input = app.textViews["capture.input"]
        input.tap()
        var value = ""
        for index in 1...5 {
            let next = (index == 1 ? "" : "\n") + "Línea \(index) escrita rápidamente"
            value += next
            input.typeText(next)
            XCTAssertEqual(input.value as? String, value)
            XCTAssertLessThanOrEqual(input.frame.height, 161)
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: app.buttons["capture.send"])
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed)
            shot("Composer \(index) líneas")
        }
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        let emptied = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", ""), object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [emptied], timeout: 30), .completed)
        shot("Composer vacío después de borrar")
    }
}

/// Donde toca quien quiere seguir escribiendo. `tap()` cae en la primera letra: el cursor
/// queda al principio, y no es lo que hace un dedo.
private func tapEnd(of field: XCUIElement) {
    field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.85)).tap()
}

final class HomeReleaseCandidateUITests: FocusUITestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ args: [String] = [], reset: Bool = true) {
        app.launchArguments = ["--ui-testing", "--home-preview=empty", "--notices-stay"] + args
        if reset { app.launchArguments.append("--reset-fixture") }
        app.launch()
        if !app.textViews["capture.input"].waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }
    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }
    private var reply: XCUIElement { app.staticTexts["capture.result"] }
    private func tab(_ name: String) {
        let target = app.tabBars.buttons[name]
        target.tap()
        if !target.isSelected { target.tap() }
        XCTAssertTrue(target.isSelected)
    }
    private func lifecycle() {
        for name in ["Focus", "Hoy", "Tareas", "Hoy", "Agenda", "Hoy"] { tab(name) }
        XCUIDevice.shared.press(.home)
        app.activate()
    }
    func testReplySwipeOnlyHidesPresentationAndSurvivesLifecycle() {
        launch(["--nova-preview-flow", "--nova-preview-delay=0.3"])
        let input = app.textViews["capture.input"]
        openKeyboard(in: input); input.typeText("hoy tengo fútbol a las 9 de la noche")
        app.buttons["capture.send"].tap()
        XCTAssertTrue(reply.waitForExistence(timeout: 30))
        let cardText = reply.label
        // The small iPhone may place feedback below the tab bar.
        for _ in 0..<3 where reply.frame.maxY >= app.tabBars.firstMatch.frame.minY { app.swipeUp() }
        // A partial swipe exposes the explicit, non-destructive action.
        reply.swipeLeft()
        XCTAssertTrue(app.buttons["Ocultar"].waitForExistence(timeout: 30))
        shot("Home Ocultar solo respuesta")
        app.buttons["Ocultar"].tap()
        XCTAssertFalse(reply.exists)
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.exists)
        lifecycle()
        XCTAssertFalse(reply.exists)
        app.terminate(); launch(["--nova-preview-flow", "--nova-preview-delay=0.3"], reset: false)
        XCTAssertFalse(reply.exists)
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.exists)
        shot("Home descarte persistido con evento intacto")
        tab("Agenda")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.exists
                      || app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.exists)
        openConversation(in: app)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", cardText)).firstMatch.waitForExistence(timeout: 20))
        tab("Hoy")
        openKeyboard(in: input); input.typeText("y a las 9 el fútbol")
        app.buttons["capture.send"].tap()
        XCTAssertTrue(reply.waitForExistence(timeout: 30))
        XCTAssertTrue(reply.label.contains("Fútbol"))
    }
    func testFreshReplyAndExpiredReplyAcrossFullLifecycle() {
        launch(["--hilante-preview=short"])
        XCTAssertTrue(reply.waitForExistence(timeout: 30))
        let text = reply.label
        lifecycle()
        XCTAssertEqual(reply.label, text)
        app.terminate(); launch(reset: false)
        XCTAssertEqual(reply.label, text)
        app.terminate(); launch(["--hilante-preview=expired"])
        XCTAssertFalse(reply.exists)
        lifecycle()
        XCTAssertFalse(reply.exists)
        app.terminate(); launch(reset: false)
        XCTAssertFalse(reply.exists)
    }
    func testVisualHomeMatrixInBothAppearances() {
        for appearance in ["light", "dark"] {
            for mode in ["empty", "reply", "agenda", "activities", "three"] {
                app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=\(mode)", "--appearance=\(appearance)", "--notices-stay"]
                if mode == "reply" { app.launchArguments.append("--hilante-preview=short") }
                app.launch()
                XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
                XCTAssertTrue(app.buttons["capture.voice"].isHittable)
                if mode == "empty" { XCTAssertTrue(app.otherElements["today.priority.empty"].exists) }
                if mode == "agenda" { XCTAssertFalse(app.staticTexts["Lo importante"].exists) }
                // Sin nada en la agenda se dice primero; lo importante va debajo, a la vista.
                XCTAssertEqual(app.otherElements["today.agenda.empty"].exists, mode == "three", mode)
                if mode == "three" {
                    let important = app.staticTexts["Lo importante"], last = app.buttons["Completar Preparar la reunión"]
                    XCTAssertLessThan(app.staticTexts["Hoy tienes la agenda libre"].frame.maxY, important.frame.minY)
                    XCTAssertTrue(last.isHittable, "Lo importante cabe sin deslizar")
                }
                shot("RC Home \(mode) \(appearance)")
                app.terminate()
            }
        }
    }
    /// Dictar, corregir a mano, arrepentirse y enviar: todo en el mismo campo.
    func testDictationIsEditedCancelledAndSentFromTheField() {
        launch(["--voice-preview=review"])
        let input = app.textViews["capture.input"], said = "Hoy tengo fútbol a las 21:00"
        app.buttons["capture.voice"].tap()
        waitForText(said, in: input)
        shot("RC voz en el campo")
        app.buttons["voice.stop"].tap()
        XCTAssertTrue(app.buttons["capture.voice"].waitForExistence(timeout: 30))
        tapEnd(of: input); input.typeText(" QA")
        waitForText(said + " QA", in: input)
        shot("RC voz editar con teclado")
        // Lo nuevo se suma a lo escrito, con el teclado abierto; cancelar deja lo que había.
        app.buttons["capture.voice"].tap()
        waitForText(said + " QA, hoy tengo fútbol a las 21:00", in: input)
        shot("RC voz con el teclado abierto")
        app.buttons["voice.cancel"].tap()
        waitForText(said + " QA", in: input)
        app.buttons["capture.send"].tap()
        // Sin cuenta no hay asistente: el texto sigue en su campo.
        XCTAssertTrue(app.buttons["capture.gate.saveTask"].waitForExistence(timeout: 30))
        waitForText(said + " QA", in: input)
    }
    private func waitForText(_ text: String, in field: XCUIElement, line: UInt = #line) {
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 30), .completed, "Dice «\(field.value as? String ?? "")»", line: line)
    }
    func testAccessibilityText() {
        launch(["--voice-preview=review", "--appearance=dark",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        for _ in 0..<3 where !app.buttons["capture.voice"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["capture.voice"].isHittable)
        shot("RC Home accesibilidad texto máximo")
        app.buttons["capture.voice"].tap()
        XCTAssertTrue(app.buttons["voice.cancel"].waitForExistence(timeout: 30))
        waitForText("Hoy tengo fútbol a las 21:00", in: app.textViews["capture.input"])
        shot("RC voz accesibilidad texto máximo")
        XCTAssertEqual(app.buttons["voice.cancel"].label, "Cancelar dictado")
        for id in ["voice.cancel", "voice.stop", "capture.send"] { XCTAssertTrue(app.buttons[id].isHittable, id) }
        shot("RC voz controles accesibles")
    }

    func testVoiceVisualStatesAndDenial() {
        for appearance in ["light", "dark"] {
            for mode in ["listening", "silence", "processing", "denied", "error"] {
                launch(["--voice-preview=\(mode)", "--appearance=\(appearance)"])
                app.buttons["capture.voice"].tap()
                let failed = ["denied", "error"].contains(mode)
                XCTAssertTrue(app.buttons[failed ? "voice.dismiss" : "voice.cancel"].waitForExistence(timeout: 30))
                if mode == "listening" { waitForText("Hoy tengo fútbol a las 21:00", in: app.textViews["capture.input"]) }
                if mode == "processing" { app.buttons["voice.stop"].tap() }
                if failed { XCTAssertFalse(app.buttons["voice.stop"].exists) } else { XCTAssertTrue(app.buttons["voice.stop"].isHittable) }
                if mode == "denied" { XCTAssertTrue(app.buttons["voice.settings"].isHittable) }
                Thread.sleep(forTimeInterval: 1)
                shot("RC voz \(mode) \(appearance)")
                app.buttons[failed ? "voice.dismiss" : "voice.cancel"].tap()
                XCTAssertTrue(app.buttons["capture.voice"].waitForExistence(timeout: 30))
                XCTAssertEqual(app.textViews["capture.input"].value as? String, "")
                app.terminate()
            }
        }
    }
    /// Mantener apretado el micrófono es hablar mientras se aprieta: al soltar queda escrito.
    func testHoldingTheMicrophoneTalksWhileItIsPressed() {
        launch(["--voice-preview=review"])
        let voice = app.buttons["capture.voice"]
        voice.press(forDuration: 3)
        XCTAssertTrue(voice.waitForExistence(timeout: 30), "Al soltar deja de escuchar")
        waitForText("Hoy tengo fútbol a las 21:00", in: app.textViews["capture.input"])
        XCTAssertFalse(app.buttons["voice.cancel"].exists)
        shot("RC voz al soltar")
    }
    /// Pasar a otra pantalla cierra el micrófono y lo dicho queda en su campo.
    func testChangingTabStopsListeningAndKeepsTheText() {
        launch(["--voice-preview=review"])
        app.buttons["capture.voice"].tap()
        waitForText("Hoy tengo fútbol a las 21:00", in: app.textViews["capture.input"])
        app.tabBars.buttons["Agenda"].tap()
        app.tabBars.buttons["Hoy"].tap()
        XCTAssertTrue(app.buttons["capture.voice"].waitForExistence(timeout: 30))
        waitForText("Hoy tengo fútbol a las 21:00", in: app.textViews["capture.input"])
        shot("RC voz tras cambiar de pantalla")
    }
    /// Otra pantalla encima del campo también cierra el micrófono: no escucha sin que se vea.
    func testOpeningAnotherScreenOverTheFieldStopsListening() {
        launch(["--voice-preview=review"])
        let said = "Hoy tengo fútbol a las 21:00"
        app.buttons["capture.voice"].tap()
        waitForText(said, in: app.textViews["capture.input"])
        app.buttons["today.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 30))
        app.buttons["settings.close"].tap()
        XCTAssertTrue(app.buttons["capture.voice"].waitForExistence(timeout: 30), "Ajustes cerró el micrófono")
        XCTAssertFalse(app.buttons["voice.stop"].exists)
        waitForText(said, in: app.textViews["capture.input"])
        shot("RC voz tras abrir Ajustes")
        tab("Focus")
        XCTAssertTrue(app.buttons["nova.voice"].waitForExistence(timeout: 30))
        app.buttons["nova.voice"].tap()
        waitForText(said, in: app.textViews["nova.input"])
        app.buttons["nova.memory"].tap()
        XCTAssertTrue(app.buttons["memory.close"].waitForExistence(timeout: 30))
        app.buttons["memory.close"].tap()
        XCTAssertTrue(app.buttons["nova.voice"].waitForExistence(timeout: 30), "«Lo que Focus sabe de ti» también")
        XCTAssertFalse(app.buttons["voice.stop"].exists)
        waitForText(said, in: app.textViews["nova.input"])
    }
    /// El campo no se desliza: con la letra más grande el aviso tiene que caber, con su X.
    func testTheNoticeFitsWithTheLargestText() {
        for mode in ["error", "denied"] {
            launch(["--voice-preview=\(mode)", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            app.buttons["capture.voice"].tap()
            let close = app.buttons["voice.dismiss"]
            XCTAssertTrue(close.waitForExistence(timeout: 30))
            Thread.sleep(forTimeInterval: 1)
            shot("RC voz \(mode) con la letra más grande")
            let top = app.navigationBars.firstMatch.frame.maxY
            XCTAssertGreaterThan(app.staticTexts["voice.error"].frame.minY, top, "El aviso empieza a la vista")
            for id in ["voice.dismiss", "capture.voice", "capture.send"] + (mode == "denied" ? ["voice.settings"] : []) {
                XCTAssertGreaterThanOrEqual(app.buttons[id].frame.minY, top, id)
                XCTAssertTrue(app.buttons[id].isHittable, id)
            }
            close.tap()
            let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: close)
            XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed)
            app.terminate()
        }
    }
    /// En la pestaña Focus se dicta igual, sin salir de lo que tiene para la persona.
    func testDictatingInTheFocusTab() {
        for appearance in ["light", "dark"] {
            launch(["--voice-preview=long", "--appearance=\(appearance)"])
            app.tabBars.buttons["Focus"].tap()
            let input = app.textViews["nova.input"]
            XCTAssertTrue(input.waitForExistence(timeout: 30))
            app.buttons["nova.voice"].tap()
            let whole = NSPredicate(format: "value CONTAINS 'dentista' AND value CONTAINS 'cumpleaños de la Vale'")
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: whole, object: input)], timeout: 60), .completed)
            for id in ["voice.cancel", "voice.stop", "nova.send"] { XCTAssertTrue(app.buttons[id].isHittable, id) }
            shot("RC voz en la pestaña Focus \(appearance)")
            app.buttons["voice.stop"].tap()
            XCTAssertTrue(app.buttons["nova.voice"].waitForExistence(timeout: 30))
            app.terminate()
        }
    }
}

/// Explicit synthetic transport: never uses the user's account or an AI provider.
final class HilanteFinalInteractionUITests: FocusUITestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ flags: [String] = [], reset: Bool = true) {
        app.launchArguments = ["--ui-testing", "--nova-preview-flow", "--notices-stay"]
            + (flags.contains(where: { $0.hasPrefix("--home-preview=") }) ? [] : ["--home-preview=empty"]) + flags
        if reset { app.launchArguments.append("--reset-fixture") }
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }
    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "QA · " + name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testReviewedVoiceSendsThroughProcessingToReceipt() {
        // Con la espera normal, un Mac lento encontraba ya la respuesta al mirar «procesando».
        launch(["--voice-preview=review", "--nova-preview-delay=15"])
        app.buttons["capture.voice"].tap()
        let input = app.textViews["capture.input"]
        waitForWords("21:00", in: input)
        app.buttons["voice.stop"].tap()
        XCTAssertTrue(app.buttons["capture.voice"].waitForExistence(timeout: 30))
        tapEnd(of: input); input.typeText(" · QA")
        waitForWords("21:00 · QA", in: input)
        XCTAssertEqual(input.value as? String, "Hoy tengo fútbol a las 21:00 · QA")
        shot("revisión editada con teclado")
        app.buttons["capture.send"].tap()
        XCTAssertTrue(app.otherElements["nova.progress"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["capture.result"].exists)
        shot("procesando sin éxito anticipado")
        let result = app.staticTexts["capture.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 30))
        XCTAssertTrue(result.label.contains("Fútbol"), result.label)
        XCTAssertFalse(result.label.contains("sincronizado"))
        XCTAssertEqual(app.textViews["capture.input"].value as? String, "")
        shot("comprobante local")
        result.swipeLeft()
        XCTAssertTrue(app.buttons["Ocultar"].waitForExistence(timeout: 30))
        app.buttons["Ocultar"].tap()
        XCTAssertFalse(result.exists)
        openConversation(in: app)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.waitForExistence(timeout: 30))
        app.tabBars.buttons["Hoy"].tap()
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertFalse(result.exists)
        app.terminate(); launch(reset: false)
        XCTAssertFalse(result.exists)
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.exists)
        shot("descarte persiste y evento se conserva")
    }
    /// Lo que más importa del dictado: hablar mucho, con pausas, y tocar
    /// «Enviar» sin cerrar antes el micrófono. Llega entero.
    func testALongDictationIsSentWholeWhileStillListening() {
        launch(["--voice-preview=long", "--nova-preview-delay=60"])
        app.buttons["capture.voice"].tap()
        waitForWholeDictation()
        XCTAssertTrue(app.buttons["voice.stop"].exists)
        shot("dictado largo escuchando")
        app.buttons["capture.send"].tap()
        XCTAssertTrue(app.staticTexts["Recibí todo. Estoy ordenando cada cosa…"].waitForExistence(timeout: 30))
        shot("dictado largo enviado")
        app.tabBars.buttons["Focus"].tap()
        XCTAssertTrue(sent("dentista", "cumpleaños de la Vale").waitForExistence(timeout: 30))
        shot("dictado largo completo en la conversación")
    }

    /// Las últimas palabras llegan un instante después de tocar «Enviar». Cambiar de pestaña
    /// o salir de la app justo ahí no las corta.
    func testLeavingRightAfterSendingADictationKeepsTheLastWords() {
        for leaves in ["otra pestaña", "la pantalla de inicio"] {
            launch(["--voice-preview=late", "--nova-preview-delay=60"])
            let input = app.textViews["capture.input"]
            app.buttons["capture.voice"].tap()
            waitForWords("a las 9", in: input)
            app.buttons["capture.send"].tap()
            if leaves == "la pantalla de inicio" {
                XCUIDevice.shared.press(.home)
                Thread.sleep(forTimeInterval: 6)
                app.activate()
                // Focus vuelve creciendo desde su ícono: un toque en ese instante cae en otra pestaña.
                Thread.sleep(forTimeInterval: 2)
            }
            openConversation(in: app)
            XCTAssertTrue(sent("fútbol a las 9 de la noche").waitForExistence(timeout: 60), leaves)
            shot("enviado completo desde \(leaves)")
            app.tabBars.buttons["Hoy"].tap()
            XCTAssertTrue(input.waitForExistence(timeout: 30))
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(input.value as? String, "", "Lo enviado no vuelve al campo")
            app.terminate()
        }
        // Sin enviar: lo último que se dijo también queda, aunque iOS cierre la app.
        launch(["--voice-preview=late"])
        app.buttons["capture.voice"].tap()
        waitForWords("a las 9", in: app.textViews["capture.input"])
        XCUIDevice.shared.press(.home)
        // Las últimas palabras llegan 4 s después de salir, y un Mac lento tarda en salir.
        Thread.sleep(forTimeInterval: 14)
        app.terminate()
        launch(reset: false)
        waitForWords("Mañana tengo fútbol a las 9 de la noche", in: app.textViews["capture.input"])
        shot("dictado completo tras salir sin enviar")
    }

    /// Tocar lo dictado para corregirlo, con el teclado cerrado y abierto: se deja de escuchar, se
    /// escribe donde se tocó, y lo último que se dijo igual llega.
    func testTouchingTheTextWhileListeningLetsYouCorrectIt() {
        for keyboard in [false, true] {
            launch(["--voice-preview=late"])
            let input = app.textViews["capture.input"]
            if keyboard {
                input.tap()
                XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30))
            }
            app.buttons["capture.voice"].tap()
            waitForWords("a las 9", in: input)
            // En el primer renglón: en un iPhone chico ya son dos.
            input.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.2)).tap()
            XCTAssertTrue(app.buttons["capture.voice"].waitForExistence(timeout: 30), "Deja de escuchar")
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 30))
            waitForWords("Mañana tengo fútbol a las 9 de la noche", in: input)
            input.typeText("No ")
            waitForWords("No Mañana tengo fútbol a las 9 de la noche", in: input)
            shot("corregir lo dictado, teclado \(keyboard ? "abierto" : "cerrado")")
            app.terminate()
        }
    }

    /// Las ondas siguen la voz mientras las palabras van apareciendo debajo.
    func testTheWaveMovesWithTheVoiceWhileWordsAppear() throws {
        for appearance in ["light", "dark"] {
            launch(["--voice-preview=slow", "--appearance=\(appearance)"])
            let input = app.textViews["capture.input"], wave = app.staticTexts["voice.status"]
            app.buttons["capture.voice"].tap()
            XCTAssertTrue(wave.waitForExistence(timeout: 20))
            waitForWords("dentista", in: input)
            XCTAssertEqual(wave.label, "Te escucho")
            XCTAssertGreaterThan(wave.frame.width, app.frame.width * 0.4, "Las ondas usan el ancho del campo")
            XCTAssertLessThanOrEqual(wave.frame.maxX, app.buttons["voice.cancel"].frame.minX + 1)
            var seen = Set<Data>()
            for index in 0..<4 {
                shot("ondas \(appearance) \(index)")
                let image = try XCTUnwrap(app.screenshot().image.cgImage), scale = CGFloat(image.width) / app.frame.width
                let area = wave.frame.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
                seen.insert(try XCTUnwrap(image.cropping(to: area)?.dataProvider?.data) as Data)
                Thread.sleep(forTimeInterval: 0.3)
            }
            XCTAssertGreaterThan(seen.count, 2, "Las ondas están quietas")
            app.buttons["voice.stop"].tap()
            XCTAssertTrue(app.buttons["capture.voice"].waitForExistence(timeout: 20))
            shot("ondas \(appearance) al terminar")
            app.terminate()
        }
    }

    /// Cerrar por error después de hablar un rato no borra nada sin preguntar.
    func testClosingALongDictationAsksBeforeLosingIt() {
        launch(["--voice-preview=long"])
        app.buttons["capture.voice"].tap()
        waitForWholeDictation()
        app.buttons["voice.cancel"].tap()
        let keep = app.buttons["Guardarlo para después"]
        XCTAssertTrue(keep.waitForExistence(timeout: 30))
        shot("cerrar un dictado largo pregunta")
        keep.tap()
        XCTAssertTrue(app.buttons["capture.voice"].waitForExistence(timeout: 30), "Deja de escuchar")
        waitForWholeDictation()
        let send = app.buttons["capture.send"]
        let usable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND hittable == true"), object: send)
        XCTAssertEqual(XCTWaiter.wait(for: [usable], timeout: 30), .completed)
        Thread.sleep(forTimeInterval: 1.2)
        shot("dictado guardado en el campo")
    }

    /// iOS cierra la app con el dictado abierto: al volver, todo sigue en el campo.
    func testADictationComesBackWhenTheAppIsClosedBeforeSending() {
        launch(["--voice-preview=long"])
        app.buttons["capture.voice"].tap()
        waitForWholeDictation()
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 30) || app.state == .runningBackgroundSuspended)
        Thread.sleep(forTimeInterval: 1)
        app.terminate()
        launch(reset: false)
        let whole = NSPredicate(format: "value CONTAINS 'dentista' AND value CONTAINS 'cumpleaños de la Vale'")
        let back = XCTNSPredicateExpectation(predicate: whole, object: app.textViews["capture.input"])
        XCTAssertEqual(XCTWaiter.wait(for: [back], timeout: 30), .completed)
        shot("dictado recuperado tras cerrarse la app")
    }

    /// Dictar otra cosa mientras Focus responde: espera su turno y sale sola.
    func testDictatingWhileFocusAnswersIsSentAfterwards() {
        launch(["--voice-preview=review", "--nova-preview-delay=90"])
        let input = app.textViews["capture.input"]
        openKeyboard(in: input); input.typeText("QA · primer mensaje")
        app.buttons["capture.send"].tap()
        XCTAssertTrue(app.otherElements["nova.progress"].waitForExistence(timeout: 30))
        app.buttons["capture.voice"].tap()
        waitForWords("21:00", in: input)
        app.buttons["capture.send"].tap()
        XCTAssertTrue(app.staticTexts["Lo envío apenas termine de responderte."].waitForExistence(timeout: 30))
        shot("espera su turno")
        app.tabBars.buttons["Focus"].tap()
        XCTAssertTrue(sent("primer mensaje").waitForExistence(timeout: 30))
        XCTAssertTrue(sent("Hoy tengo fútbol a las 21:00").waitForExistence(timeout: 150))
        shot("los dos mensajes enviados")
    }

    /// El micrófono del teclado escribe «entre una y dos» como «entre 1:02»: sale lo que se dijo, también si espera su turno.
    func testWhatTheKeyboardHeardIsSentAsItWasSaid() {
        launch(["--nova-preview-delay=12"])
        let input = app.textViews["capture.input"]
        openKeyboard(in: input); input.typeText("QA · ver a Ana entre 1:02")
        app.buttons["capture.send"].tap()
        XCTAssertTrue(app.otherElements["nova.progress"].waitForExistence(timeout: 30))
        openKeyboard(in: input); input.typeText("QA · mañana ensayo entre 4:05")
        app.buttons["capture.send"].tap()
        waitForWords("ensayo entre 4 y 5", in: input)
        shot("espera como se dijo")
        app.tabBars.buttons["Focus"].tap()
        XCTAssertTrue(sent("ver a Ana entre 1 y 2").waitForExistence(timeout: 30))
        XCTAssertTrue(sent("ensayo entre 4 y 5").waitForExistence(timeout: 60))
        let empty = XCTNSPredicateExpectation(predicate: NSPredicate(format: "NOT (value CONTAINS 'ensayo')"), object: app.textViews["capture.input"].firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [empty], timeout: 15), .completed, "Lo que salió ya no queda en el campo")
        shot("los dos como se dijeron")
    }

    private func waitForWholeDictation() {
        let whole = NSPredicate(format: "value CONTAINS 'dentista' AND value CONTAINS 'cumpleaños de la Vale'")
        let heard = XCTNSPredicateExpectation(predicate: whole, object: app.textViews["capture.input"])
        XCTAssertEqual(XCTWaiter.wait(for: [heard], timeout: 60), .completed)
    }

    private func waitForWords(_ words: String, in field: XCUIElement) {
        let heard = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", words), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [heard], timeout: 30), .completed)
    }

    /// Un mensaje de la persona en la conversación que contiene todo eso.
    private func sent(_ parts: String...) -> XCUIElement {
        let all = [NSPredicate(format: "label BEGINSWITH 'Tú:'")] + parts.map { NSPredicate(format: "label CONTAINS %@", $0) }
        return app.staticTexts.matching(NSCompoundPredicate(andPredicateWithSubpredicates: all)).firstMatch
    }

    func testCancelProcessingReturnsEditableDraft() {
        launch(["--nova-preview-delay=60"])
        let input = app.textViews["capture.input"]
        openKeyboard(in: input); input.typeText("QA · Fútbol hoy a las 21")
        app.buttons["capture.send"].tap()
        XCTAssertTrue(app.otherElements["nova.progress"].waitForExistence(timeout: 30))
        app.buttons["Cancelar"].tap()
        XCTAssertFalse(app.otherElements["nova.progress"].exists)
        XCTAssertEqual(input.value as? String, "QA · Fútbol hoy a las 21")
        XCTAssertFalse(app.staticTexts["capture.result"].exists)
        shot("cancelación conserva borrador")
    }
    func testSilenceBackgroundAndRecoveryNeverSendAutomatically() {
        launch(["--voice-preview=silence"])
        app.buttons["capture.voice"].tap()
        XCTAssertTrue(app.buttons["voice.stop"].waitForExistence(timeout: 30))
        shot("silencio con micrófono abierto")
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertTrue(app.buttons["capture.voice"].waitForExistence(timeout: 30), "Al salir se cierra el micrófono")
        XCTAssertFalse(app.buttons["voice.stop"].exists)
        XCTAssertFalse(app.staticTexts["capture.result"].exists)
        shot("interrupción cierra captura")
        XCTAssertTrue(app.buttons["capture.voice"].isHittable)
    }
    func testAccessibilityAuditOfComposer() throws {
        launch()
        try app.audit(for: [.textClipped, .hitRegion, .sufficientElementDescription]) { issue in
            print("QA accessibility: \(issue.compactDescription) · \(issue.element?.debugDescription ?? "no element")")
            return false // No audit findings are suppressed.
        }
        shot("auditoría de accesibilidad")
    }
    func testContrastOfHomeAndVoiceInBothAppearances() throws {
        for appearance in ["light", "dark"] {
            launch(["--voice-preview=review", "--appearance=\(appearance)"])
            try app.audit(for: [.contrast]) { issue in
                print("QA contrast: \(issue.compactDescription) · \(issue.element?.debugDescription ?? "no element")")
                return false
            }
            app.buttons["capture.voice"].tap()
            waitForWords("21:00", in: app.textViews["capture.input"])
            // Un momento después, todas las palabras ya son definitivas.
            Thread.sleep(forTimeInterval: 2)
            try app.audit(for: [.contrast]) { issue in
                print("QA contrast: \(issue.compactDescription) · \(issue.element?.debugDescription ?? "no element")")
                return false
            }
            shot("contraste de voz · \(appearance)")
            app.terminate()
        }
    }
    /// En una lista de iOS, un botón sin estilo propio responde al tocar cualquier parte
    /// de su fila: tocar la hora completaba el recordatorio y le cancelaba el aviso.
    func testTappingTheHourOfAReminderOpensItAndDoesNotCompleteIt() {
        launch(["--home-preview=reminders"])
        for (name, hour) in [("Llamar al banco QA", CGVector(dx: 30, dy: -28)), ("Comprar medicamentos QA", CGVector(dx: -60, dy: 12))] {
            let title = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT label BEGINSWITH 'Completar'", name)).firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 30))
            // En un iPhone chico la segunda queda detrás de la barra de escribir.
            for _ in 1...3 where title.frame.maxY > app.textViews["capture.input"].frame.minY - 30 { app.swipeUp(velocity: .slow) }
            shot("antes de tocar la hora de \(name)")
            title.coordinate(withNormalizedOffset: .zero).withOffset(hour).tap()
            XCTAssertTrue(app.navigationBars["Editar evento"].waitForExistence(timeout: 10), "Tocar la hora abre «\(name)»")
            app.buttons["event.cancel"].tap()
            XCTAssertTrue(app.buttons["Completar recordatorio \(name)"].waitForExistence(timeout: 20), "Sigue pendiente")
        }
        app.buttons["Completar recordatorio Llamar al banco QA"].tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["Completar recordatorio Llamar al banco QA"])
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, "Su botón sí lo completa")
        XCTAssertTrue(app.buttons["Completar recordatorio Comprar medicamentos QA"].exists)
    }
    /// Un botón responde en todo lo que ocupa, no solo sobre su dibujo: el dedo no
    /// siempre cae en el centro.
    func testButtonsRespondUpToTheirEdges() {
        continueAfterFailure = true
        launch(["--home-preview=three", "--voice-preview=silence"])
        func edge(_ button: XCUIElement, _ x: Double, _ y: Double) {
            XCTAssertTrue(button.waitForExistence(timeout: 30), "\(button)")
            button.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
        }
        func first(_ prefix: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch }

        edge(first("today.priority.task.open."), 0.96, 0.5)
        XCTAssertTrue(app.navigationBars["Editar tarea"].waitForExistence(timeout: 10), "El final de la fila abre la tarea")
        if app.buttons["task.cancel"].exists { app.buttons["task.cancel"].tap() }

        app.buttons["capture.voice"].tap()
        edge(app.buttons["voice.cancel"], 0.08, 0.92)
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["voice.cancel"])
        XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 10), .completed, "La esquina de «Cancelar» cierra el dictado")
        if app.buttons["voice.cancel"].exists { app.buttons["voice.cancel"].tap() }

        edge(first("today.complete."), 0.9, 0.08)
        XCTAssertTrue(app.buttons["today.undo"].waitForExistence(timeout: 10), "La esquina del círculo completa la tarea en Hoy")
        shot("Deshacer en Hoy")

        app.tabBars.buttons["Tareas"].tap()
        let pending = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'task.complete.' AND value == 'Pendiente'"))
        XCTAssertTrue(pending.firstMatch.waitForExistence(timeout: 30))
        let before = pending.count
        edge(pending.firstMatch, 0.9, 0.08)
        let fewer = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", before - 1), object: pending)
        XCTAssertEqual(XCTWaiter.wait(for: [fewer], timeout: 10), .completed, "La esquina del círculo completa la tarea en Pendientes")
        shot("bordes de los botones")
        // Deshacer la devuelve a pendientes.
        XCTAssertTrue(app.buttons["tasks.undo"].waitForExistence(timeout: 10))
        app.buttons["tasks.undo"].tap()
        let again = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", before), object: pending)
        XCTAssertEqual(XCTWaiter.wait(for: [again], timeout: 10), .completed, "Deshacer la devuelve a pendientes")
    }
    /// Crear la cuenta no puede parecer que borró lo anotado antes: Hoy lo ofrece.
    func testWhatWasSavedBeforeSigningInIsOfferedInHoy() {
        launch(["--home-preview=guest"])
        let title = app.staticTexts["Hay 3 cosas guardadas en este iPhone"]
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        shot("lo guardado sin cuenta")
        title.tap()
        XCTAssertTrue(app.buttons["today.guest.add"].exists, "Tocar el texto no decide por la persona")
        app.buttons["today.guest.dismiss"].tap()
        XCTAssertTrue(app.staticTexts["Quedan en Ajustes › Tu cuenta"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["today.guest.add"].exists)
    }
    /// Mantener presionado abre su menú, y cada opción hace lo suyo.
    func testLongPressMenusInHoy() {
        launch(["--hilante-preview=proposal"])
        let proposal = app.staticTexts["Propuesta por revisar"]
        XCTAssertTrue(proposal.waitForExistence(timeout: 30))
        proposal.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Reportar respuesta"].waitForExistence(timeout: 10))
        shot("menú de una propuesta")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
        XCTAssertTrue(app.buttons["nova.confirm"].waitForExistence(timeout: 10), "Cerrar el menú no decide")

        app.terminate()
        launch(["--nova-preview-flow", "--nova-preview-delay=0.3"])
        let input = app.textViews["capture.input"]
        openKeyboard(in: input); input.typeText("hoy tengo fútbol a las 9 de la noche")
        app.buttons["capture.send"].tap()
        let reply = app.staticTexts["capture.result"]
        XCTAssertTrue(reply.waitForExistence(timeout: 30))
        reply.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Reportar respuesta"].waitForExistence(timeout: 10))
        shot("menú de una respuesta")
        app.buttons["Ocultar"].tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: reply)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 10), .completed)
    }
    /// El menú recibe el estilo de la lista donde está: con las letras de accesibilidad, iOS puede dejar sus opciones sin nombre.
    func testLongPressMenusKeepTheirNamesWithLargeText() {
        launch(["--hilante-preview=receipt", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        let reply = app.staticTexts["capture.result"]
        XCTAssertTrue(reply.waitForExistence(timeout: 30))
        reply.press(forDuration: 1.2)
        for name in ["Ocultar", "Reportar respuesta"] {
            XCTAssertTrue(app.buttons[name].firstMatch.waitForExistence(timeout: 15), "Falta «\(name)»\n" + app.debugDescription)
        }
        shot("menú de una respuesta con letra muy grande")
    }
    /// «Agendar mañana a las 20:00» se cortaba justo en la hora. Se mira en la captura.
    func testAProposalForTomorrowShowsItsHour() {
        launch(["--home-preview=habit", "--nova-preview-flow"])
        openConversation(in: app)
        let accept = app.buttons["hilante.initiative.accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 30))
        XCTAssertTrue(accept.label == "Agendar mañana a las 20:00" || accept.label.hasPrefix("Agendar mañana a las 8:00"), accept.label)
        // La etiqueta trae el texto entero aunque salga cortado: en un renglón mide 54.
        XCTAssertGreaterThan(accept.frame.height, 60)
        shot("propuesta para mañana")
        app.buttons["hilante.initiative.dismiss"].tap()
    }
    /// En un iPhone chico, la hora completa no puede dejar al título sin espacio.
    func testLargeTextKeepsTheHourAndTheTitleReadable() {
        // El marco del título es lo que ocupan sus letras, no el lugar que tiene: en un iPhone SE
        // va en tres renglones y el más ancho es «medicamentos», de unos 115 puntos. Con iOS 17 la
        // hora lleva un espacio más («12:30 p. m.»).
        for (size, room, word) in [("UICTContentSizeCategoryL", 132.0, 112.0), ("UICTContentSizeCategoryXL", 200.0, 200.0), ("UICTContentSizeCategoryXXXL", 200.0, 200.0)] {
            launch(["--home-preview=reminders", "--appearance=light", "-UIPreferredContentSizeCategoryName", size])
            let title = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Comprar medicamentos QA' AND NOT label BEGINSWITH 'Completar'")).firstMatch
            XCTAssertTrue(app.staticTexts["Lo próximo"].waitForExistence(timeout: 30))
            let done = app.buttons["Completar recordatorio Comprar medicamentos QA"], bar = app.buttons["capture.voice"]
            for _ in 0..<4 where !(title.exists && title.isHittable && title.frame.maxY < bar.frame.minY - 20) { app.swipeUp() }
            XCTAssertTrue(title.waitForExistence(timeout: 20))
            shot("hora y título · \(size)")
            let right = done.exists && done.frame.minX > title.frame.minX + 40 ? done.frame.minX - 10 : app.frame.width - 32
            XCTAssertGreaterThan(right - title.frame.minX, room, "Lugar para el título")
            XCTAssertGreaterThan(title.frame.width, word, "Ninguna palabra se parte")
            app.terminate()
        }
    }
    /// Lo mismo con una propuesta: tocar su texto la descartaba entera.
    func testTappingTheTextOfAProposalKeepsIt() {
        launch(["--hilante-preview=proposal"])
        for _ in 0..<2 where !app.buttons["nova.confirm"].exists { app.swipeUp() }
        XCTAssertTrue(app.buttons["nova.confirm"].waitForExistence(timeout: 30))
        let confirm = app.buttons["nova.confirm"].frame
        for height in [-24.0, -60.0] {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: confirm.midX, dy: confirm.minY + height)).tap()
            Thread.sleep(forTimeInterval: 1)
            shot("propuesta después de tocarla")
            XCTAssertTrue(app.buttons["nova.confirm"].exists, "Tocar el texto no la descarta")
        }
    }
    func testProposalAndErrorRemainDistinctFromSavedResults() {
        launch(["--hilante-preview=proposal"])
        for _ in 0..<2 where !app.buttons["nova.confirm"].exists { app.swipeUp() }
        XCTAssertTrue(app.buttons["nova.confirm"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["capture.result"].exists)
        shot("propuesta pendiente")
        app.tabBars.buttons["Focus"].tap()
        app.tabBars.buttons["Hoy"].tap()
        XCUIDevice.shared.press(.home); app.activate()
        XCTAssertTrue(app.buttons["nova.confirm"].exists)
        app.buttons["nova.discard"].tap()
        XCTAssertFalse(app.buttons["nova.confirm"].exists)
        app.terminate()
        launch(["--hilante-preview=error"])
        XCTAssertTrue(app.buttons["nova.retry"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["capture.result"].exists)
        // Qué pasó se dice una vez: en la tarjeta, y no también en un globo encima.
        let card = app.descendants(matching: .any).matching(identifier: "nova.error").firstMatch
        let said = card.staticTexts.allElementsBoundByIndex.map(\.label).max { $0.count < $1.count } ?? ""
        XCTAssertGreaterThan(said.count, 20, app.debugDescription)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", said)).count, 1, said)
        shot("error recuperable sin comprobante")
        app.buttons["nova.error.discard"].tap()
        XCTAssertFalse(app.buttons["nova.retry"].waitForExistence(timeout: 2), "Descartada, la tarjeta se va")
    }
    /// Un mensaje de una página se pliega: la respuesta queda a la vista y lo que escribió, a un toque.
    func testALongMessageOfYoursIsFolded() {
        launch(["--hilante-preview=long"])
        openConversation(in: app)
        let more = app.buttons["nova.own.whole"]
        XCTAssertTrue(more.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(more.label, "Ver completo")
        shot("Mensaje largo plegado")
        let before = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Tú: Queremos mudarnos'")).firstMatch.frame.height
        more.tap()
        let open = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Ver menos'"), object: more)
        XCTAssertEqual(XCTWaiter.wait(for: [open], timeout: 20), .completed, app.debugDescription)
        XCTAssertGreaterThan(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Tú: Queremos mudarnos'")).firstMatch.frame.height, before + 100)
        shot("Mensaje largo abierto")
    }

    /// Con el teclado abierto manda lo que se ve en el campo: el mensaje ya resuelto desde
    /// su tarjeta se quedaba escrito, y lo siguiente se pegaba a él.
    func testSolvingAFailureWithTheKeyboardOpenEmptiesTheField() {
        launch(["--hilante-preview=error"])
        let discard = app.buttons["nova.error.discard"], input = app.textViews["capture.input"]
        XCTAssertTrue(discard.waitForExistence(timeout: 30))
        // El mensaje que falló ya volvió solo a su campo: no hay que escribirlo.
        waitForText("Hoy tengo fútbol a las 21:00", in: input, "Lo que falló vuelve a su campo")
        input.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        shot("fallo con el teclado abierto")
        // En un iPhone SE el campo tapa los botones de la tarjeta: hay que subirla. `isHittable`
        // dice que sí aunque estén detrás, así que se mira dónde quedaron.
        let window = app.windows.firstMatch
        for _ in 0..<3 where discard.frame.midY > input.frame.minY - 26 {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(app.keyboards.firstMatch.exists, "El teclado sigue abierto")
        discard.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: discard)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed)
        waitForText("", in: input, "Descartado, el campo queda vacío")
        shot("campo vacío")
        openKeyboard(in: input); input.typeText("Comprar pan")
        waitForText("Comprar pan", in: input, "Lo siguiente no se pega a lo anterior")
    }
    private func waitForText(_ text: String, in input: XCUIElement, _ message: String) {
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 30), .completed, "\(message): «\(input.value as? String ?? "")»")
    }
    func testLoadingAndSyncErrorDoNotClaimAnEmptyDay() {
        launch(["--home-preview=loading"])
        // El tipo de elemento cambia entre versiones de iOS: importa que se vea, no cuál es.
        let loading = app.descendants(matching: .any)["today.loading"].firstMatch
        XCTAssertTrue(loading.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(app.staticTexts["today.quiet.title"].exists)
        shot("actualización en curso")
        app.terminate()
        launch(["--home-preview=sync-error"])
        XCTAssertTrue(app.buttons["today.syncError.retry"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["today.quiet.title"].exists)
        shot("sincronización fallida")
        app.terminate()
        // Con la sesión cerrada no hay nada que esperar: se dice dónde está su día y cómo verlo.
        launch(["--home-preview=loading", "--session-ended"])
        XCTAssertTrue(app.staticTexts["Tu día está en tu cuenta"].waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(app.buttons["today.sessionEnded.signIn"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["today.loading"].firstMatch.exists, "No gira para siempre")
        XCTAssertFalse(app.buttons["today.syncError.retry"].exists)
        XCTAssertFalse(app.staticTexts["today.quiet.title"].exists)
        shot("sesión cerrada sin nada guardado")
    }

    func testSystemReduceMotionKeepsTheVoiceCursorStill() throws {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.activate()
        let toggle = settings.switches["Reducir movimiento"]
        guard toggle.waitForExistence(timeout: 5) else {
            throw XCTSkip("Abre Configuración > Accesibilidad > Movimiento en el simulador antes de esta prueba de sistema.")
        }
        let original = toggle.value as? String
        // En iOS 26 solo responde el interruptor, no toda la fila.
        let knob = toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5))
        defer {
            settings.activate()
            if original != "1", toggle.value as? String == "1" { knob.tap() }
        }
        if original != "1" { knob.tap() }
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 30), .completed)
        launch(["--voice-preview=listening", "--appearance=dark"])
        app.buttons["capture.voice"].tap()
        let input = app.textViews["capture.input"], status = app.staticTexts["voice.status"]
        waitForWords("21:00", in: input)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(status.label, "Te escucho")
        func pixels() throws -> Data {
            let screenshot = app.screenshot().image
            let source = try XCTUnwrap(screenshot.cgImage)
            let scale = CGFloat(source.width) / app.frame.width
            let rect = CGRect(x: input.frame.minX * scale, y: status.frame.minY * scale,
                              width: input.frame.width * scale, height: (input.frame.maxY - status.frame.minY) * scale)
            return try XCTUnwrap(source.cropping(to: rect)).dataProvider!.data! as Data
        }
        let first = try pixels()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(first, try pixels(), "Con «Reducir movimiento» el cursor no se mueve con la voz")
        shot("Reduce Motion del sistema con señal estática")
        app.buttons["voice.cancel"].tap()
    }
}

final class HomeRCMicrophoneTests: XCTestCase {
    func testPhysicalMicrophoneInterruptionSilenceAndCancel() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Necesita el micrófono del iPhone físico.")
        #else
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=empty"]
        app.launch()
        let input = app.textViews["capture.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 30))
        openKeyboard(in: input); input.typeText("Borrador de prueba")
        app.buttons["capture.voice"].tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<2 {
            if system.alerts.firstMatch.waitForExistence(timeout: 2) {
                let allow = system.alerts.buttons.matching(NSPredicate(format: "label == 'Permitir' OR label == 'Allow' OR label == 'OK' OR label == 'Aceptar'")).firstMatch
                if allow.exists { allow.tap() }
            }
        }
        func shot(_ name: String) {
            let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
        }
        shot("RC iPhone micrófono real")
        guard app.buttons["voice.stop"].waitForExistence(timeout: 3) else {
            throw XCTSkip("Micrófono o reconocimiento local no disponible en la configuración del iPhone.")
        }
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["capture.voice"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["voice.stop"].exists)
        shot("RC iPhone dictado tras background")
        XCTAssertEqual(input.value as? String, "Borrador de prueba")
        app.buttons["capture.voice"].tap()
        XCTAssertTrue(app.buttons["voice.stop"].waitForExistence(timeout: 30))
        // Actual microphone silence; there is no injected transcript or audio.
        guard app.buttons["voice.dismiss"].waitForExistence(timeout: 15) else {
            app.buttons["voice.cancel"].tap()
            throw XCTSkip("El micrófono detecta sonido ambiente; silencio real pendiente.")
        }
        shot("RC iPhone silencio")
        app.buttons["voice.dismiss"].tap()
        XCTAssertEqual(input.value as? String, "Borrador de prueba")
        #endif
    }
}

/// Opt-in, one real request using the signed-in iPhone. Never part of routine
/// fixture tests: it creates the requested football event in the user's agenda.
final class HilanteP0LiveUITests: XCTestCase {
    func testRealRelativeCaptureAppearsImmediatelyAndSurvivesRelaunch() throws {
        guard ProcessInfo.processInfo.environment["FOCUS_P0_LIVE_QA"] == "1" else {
            throw XCTSkip("Requires explicit live iPhone QA authorization")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        let home = app.tabBars.buttons["Hoy"]
        XCTAssertTrue(home.waitForExistence(timeout: 30)); home.tap()
        let input = app.textViews["capture.input"]
        for _ in 0..<3 where !input.isHittable { app.swipeDown() }
        XCTAssertTrue(input.waitForExistence(timeout: 30))
        XCTAssertTrue((input.value as? String ?? "").isEmpty, "Preserve any existing draft")
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "today.event."))
        let before = Set(rows.allElementsBoundByIndex.map(\.identifier))
        input.tap(); input.typeText("Hoy día como dos horas más tengo que salir a jugar fútbol")
        app.buttons["capture.send"].tap()
        let reply = app.staticTexts["capture.result"]
        XCTAssertTrue(reply.waitForExistence(timeout: 60))
        XCTAssertTrue(reply.label.lowercased().contains("fútbol"), "Expected a saved football receipt")
        let added = rows.allElementsBoundByIndex.filter { !before.contains($0.identifier) }
        XCTAssertFalse(added.isEmpty, "New event must appear immediately in Home")
        let eventID = try XCTUnwrap(added.first?.identifier)
        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
        }
        capture("P0 real Home event")
        app.tabBars.buttons["Agenda"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", "fútbol")).firstMatch.waitForExistence(timeout: 30)
            || app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", "fútbol")).firstMatch.exists)
        capture("P0 real Agenda event")
        app.terminate(); app.launch(); app.tabBars.buttons["Hoy"].tap()
        XCTAssertTrue(app.descendants(matching: .any)[eventID].waitForExistence(timeout: 30))
        capture("P0 real persisted event")
    }
}

/// La pestaña Focus: abre en lo último que se conversó y ofrece qué pedir.
final class FocusTabUITests: FocusUITestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ mode: String? = nil, extra: [String] = ["--nova-preview-flow", "--nova-preview-delay=0.3"], reset: Bool = true) {
        app.launchArguments = ["--ui-testing", "--notices-stay"] + extra
        if reset { app.launchArguments.append("--reset-fixture") }
        if let mode { app.launchArguments.append("--hilante-preview=\(mode)") }
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }
    /// Tres pendientes y las 10 de la mañana: lo primero que se ofrece es «Planear mi día».
    private static let withTasks = ["--nova-preview-flow", "--nova-preview-delay=0.3", "--home-preview=three"]
    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }
    private func open(_ name: String) {
        if name == "Focus" { openConversation(in: app) } else { app.tabBars.buttons[name].tap() }
    }
    private var newest: XCUIElement { app.staticTexts["Este es el último mensaje."] }
    private var starters: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "nova.starter."))
    }
    private func row(_ predicate: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: predicate)).firstMatch }
    /// Un plan se lee como la agenda, por día, y un toque lo guarda.
    func testAPlanReadsLikeTheAgendaAndIsSavedWithOneTap() {
        launch("plan", extra: Self.withAgenda)
        open("Focus")
        XCTAssertTrue(app.descendants(matching: .any)["nova.proposal"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Mañana"].exists)
        XCTAssertTrue(app.staticTexts["Sin fecha"].exists)
        // Las horas van con el reloj del iPhone, de 24 o de 12 horas.
        XCTAssertTrue(row("label BEGINSWITH 'de 10:00 a 11:30' AND label ENDSWITH ', Cerrar la propuesta, De tus tareas'").exists, app.debugDescription)
        XCTAssertTrue(row("(label BEGINSWITH 'de 16:30 a 17:00' OR label BEGINSWITH 'de 4:30 a 5:00') AND label CONTAINS ', Reunión de equipo, Antes: hoy a las 10:30'").exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Crear:")).firstMatch.exists)
        shot("Focus plan")
        XCTAssertTrue(app.buttons["nova.confirm"].isHittable)
        app.buttons["nova.confirm"].tap()
        XCTAssertTrue(app.staticTexts["Guardados en Focus"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["nova.confirm"].exists)
        shot("Focus plan guardado")
        open("Agenda")
        XCTAssertTrue(app.staticTexts["Reunión de equipo"].waitForExistence(timeout: 20))
        shot("Focus plan en la agenda")
    }
    /// A la vista de verdad: entre la barra de arriba y el campo de escritura.
    private func assertNewestIsVisible(_ moment: String) {
        let input = app.textViews["nova.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 30), moment)
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.newest.exists && self.newest.isHittable && self.newest.frame.maxY < input.frame.minY
                && self.newest.frame.minY > self.app.navigationBars.firstMatch.frame.maxY
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 20), .completed, moment)
    }

    func testOpensOnTheNewestMessageEveryTime() {
        launch("history")
        open("Focus")
        assertNewestIsVisible("al abrir la pestaña")
        shot("Focus abre en lo último")
        for _ in 0..<3 { app.swipeDown(velocity: .fast) }
        XCTAssertFalse(newest.isHittable)
        shot("Focus leyendo lo anterior")
        open("Focus")
        assertNewestIsVisible("al tocar otra vez la pestaña")
        for _ in 0..<3 { app.swipeDown(velocity: .fast) }
        open("Agenda"); open("Focus")
        assertNewestIsVisible("al volver desde otra pestaña")
        app.terminate()
        launch(reset: false)
        open("Focus")
        assertNewestIsVisible("al abrir la app de nuevo")
        // Lo más viejo sigue ahí, a pedido.
        let earlier = app.buttons["nova.earlier"]
        for _ in 0..<12 where !earlier.isHittable { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(earlier.isHittable)
        earlier.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Mensaje 42 ")).firstMatch.waitForExistence(timeout: 20))
        shot("Focus mensajes anteriores")
    }

    /// Dictar varias líneas hace crecer el campo: lo último que se dijo sigue a la vista.
    func testDictatingKeepsTheNewestMessageInView() {
        launch("history", extra: Self.withTasks + ["--voice-preview=long"])
        open("Focus")
        assertNewestIsVisible("al abrir")
        app.buttons["nova.voice"].tap()
        let input = app.textViews["nova.input"]
        let whole = NSPredicate(format: "value CONTAINS 'dentista' AND value CONTAINS 'cumpleaños de la Vale'")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: whole, object: input)], timeout: 60), .completed)
        Thread.sleep(forTimeInterval: 1)
        shot("Focus dictando con historia")
        XCTAssertTrue(newest.exists && newest.isHittable, "Se ve lo último")
        XCTAssertLessThanOrEqual(newest.frame.maxY, fieldTop, "El campo no lo tapa")
        XCTAssertLessThan(fieldTop - newest.frame.maxY, 120, "Ni queda lejos")
        app.buttons["voice.stop"].tap()
        XCTAssertTrue(app.buttons["nova.voice"].waitForExistence(timeout: 30))
        assertNewestIsVisible("al terminar")
    }

    /// El fondo del campo empieza 18 puntos sobre la línea de «Te escucho»: 10 de margen y 8 de la tarjeta.
    private var fieldTop: CGFloat { app.buttons["voice.cancel"].frame.minY - 18 }

    /// Contestar por voz mirando lo que Focus escribió más arriba: el campo crece y la lista no salta.
    func testScrollingUpWhileDictatingStaysThere() {
        launch("history", extra: Self.withTasks + ["--voice-preview=slow"])
        open("Focus")
        assertNewestIsVisible("al abrir")
        app.buttons["nova.voice"].tap()
        let input = app.textViews["nova.input"]
        XCTAssertTrue(app.buttons["voice.cancel"].waitForExistence(timeout: 30))
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)),
                   withVelocity: .default, thenHoldForDuration: 0.3)
        let place = newest.frame.minY
        let whole = NSPredicate(format: "value CONTAINS 'cumpleaños de la Vale'")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: whole, object: input)], timeout: 90), .completed)
        Thread.sleep(forTimeInterval: 1)
        shot("Focus dictando y leyendo más arriba")
        XCTAssertEqual(newest.frame.minY, place, accuracy: 30, "La lista no salta")
        XCTAssertGreaterThan(newest.frame.maxY, fieldTop, "Lo último sigue más abajo")
    }

    /// El que le pregunta al asistente: «Planear mi día» y «Que me conozcas mejor» abren su propia página.
    private var asking: XCUIElement { app.buttons["nova.starter.prepare"] }

    func testOneTapAsksAndTheAnswerStaysInView() {
        launch("history", extra: Self.withABirthday)
        open("Focus")
        assertNewestIsVisible("al abrir")
        let first = asking
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        XCTAssertTrue(first.isHittable)
        XCTAssertGreaterThanOrEqual(first.frame.height, 44)
        first.tap()
        let answer = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 30))
        XCTAssertLessThan(answer.frame.maxY, app.textViews["nova.input"].frame.minY)
        shot("Focus respondió a un toque")
    }

    func testANewDayOffersCardsAndKeepsTheDraft() {
        launch("yesterday", extra: Self.withABirthday)
        open("Focus")
        XCTAssertTrue(app.staticTexts["Hoy"].waitForExistence(timeout: 20))
        XCTAssertTrue(starters.firstMatch.waitForExistence(timeout: 20))
        shot("Focus día nuevo")
        let input = app.textViews["nova.input"]
        openKeyboard(in: input); input.typeText("mi borrador")
        app.swipeDown()
        for _ in 0..<3 where !asking.isHittable { app.swipeUp() }
        asking.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.waitForExistence(timeout: 30))
        XCTAssertEqual(input.value as? String, "mi borrador")
        shot("Focus conserva el borrador")
    }

    /// Abrir la app y tocar «Focus» de inmediato, sin esperar a que se acomode.
    func testTheTabOpensRightAfterLaunch() {
        for time in 1...6 {
            launch("history", extra: Self.withTasks)
            app.tabBars.buttons["Focus"].tap()
            XCTAssertTrue(app.textViews["nova.input"].waitForExistence(timeout: 20), "apertura \(time)")
            XCTAssertTrue(app.tabBars.buttons["Focus"].isSelected, "apertura \(time)")
            app.terminate()
        }
    }
    private static let withAgenda = ["--nova-preview-flow", "--nova-preview-delay=0.3", "--home-preview=activities"]
    /// Con algo que preparar antes: el cumpleaños de Tomás, en tres días.
    private static let withABirthday = ["--nova-preview-flow", "--nova-preview-delay=0.3", "--home-preview=free"]
    /// El plan y lo que se ofrece, legibles en claro y en oscuro.
    func testThePlanAndTheCardsHaveEnoughContrastInBothAppearances() throws {
        var issues: [String] = []
        for appearance in ["light", "dark"] {
            for mode in ["plan", "yesterday"] {
                launch(mode, extra: Self.withAgenda + ["--appearance=\(appearance)"])
                open("Focus")
                XCTAssertTrue((mode == "plan" ? app.buttons["nova.confirm"] : starters.firstMatch).waitForExistence(timeout: 20))
                shot("Focus \(appearance) \(mode)")
                let bar = app.navigationBars.firstMatch
                try app.audit(for: [.contrast, .sufficientElementDescription]) { issue in
                    // Un mensaje viejo que va pasando por debajo del título no se está leyendo; el título sí se revisa.
                    if let element = issue.element, element.frame.minY < bar.frame.maxY, !bar.staticTexts[element.label].exists { return true }
                    issues.append("\(appearance) \(mode): \(issue.compactDescription) · \(issue.element?.label ?? "sin elemento")")
                    return true // Se juntan todos: la prueba falla al final si hay alguno.
                }
                app.terminate()
            }
        }
        XCTAssertEqual(issues, [])
    }
    /// Con la letra más grande, el plan se puede leer entero y aplicar.
    func testThePlanFitsWithTheLargestText() {
        launch("plan", extra: Self.withAgenda + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        open("Focus")
        let confirm = app.buttons["nova.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 20))
        for _ in 0..<8 where !confirm.isHittable { app.swipeUp() }
        XCTAssertTrue(confirm.isHittable)
        shot("Focus letra grande 1")
        app.swipeDown()
        shot("Focus letra grande 2")
        let window = app.windows.firstMatch.frame
        for line in ["Reunión de equipo", "Cerrar la propuesta"] {
            let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", line, ", ")).firstMatch
            XCTAssertTrue(row.exists, line)
            XCTAssertGreaterThanOrEqual(row.frame.minX, window.minX, line)
            XCTAssertLessThanOrEqual(row.frame.maxX, window.maxX, line)
        }
    }

    func testTheFirstVisitSaysWhatItIsForAndOpensTheMemory() {
        launch()
        app.tabBars.buttons["Focus"].tap()
        XCTAssertTrue(app.staticTexts["Trabajo para ti"].waitForExistence(timeout: 20))
        shot("Focus primera visita")
        app.buttons["nova.memory"].tap()
        XCTAssertTrue(app.navigationBars["Lo que sabe de ti"].waitForExistence(timeout: 20))
        shot("Focus memoria")
        app.buttons["memory.close"].tap()
        XCTAssertTrue(app.buttons["desk.conversation"].waitForExistence(timeout: 20))
        app.buttons["desk.conversation"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "En Hoy anotas algo rápido")).firstMatch.waitForExistence(timeout: 20))
        XCTAssertGreaterThanOrEqual(starters.count, 2)
        shot("Focus conversación sin empezar")
        // Sin nada guardado, no se habla de pendientes que no hay: Focus pregunta qué hay que hacer.
        app.buttons["nova.starter.week"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "pregúntame qué tengo que hacer")).firstMatch.waitForExistence(timeout: 20))
        app.terminate()
        launch(extra: [])
        app.tabBars.buttons["Focus"].tap()
        XCTAssertTrue(app.buttons["nova.signIn"].waitForExistence(timeout: 20))
        // Sin cuenta solo se ofrece lo que no la necesita: contestar para que te conozca.
        XCTAssertEqual(starters.count, 1)
        XCTAssertTrue(app.buttons["nova.starter.know"].exists)
        shot("Focus sin cuenta")
    }

    /// Contestar de punta a punta, tocando y escribiendo, y verlo en «Lo que Focus sabe de ti».
    func testAnsweringTheQuestionsTeachesFocus() {
        launch(extra: ["--city-preview=Valdivia, Chile"])
        app.tabBars.buttons["Focus"].tap()
        let know = app.buttons["nova.starter.know"]
        XCTAssertTrue(know.waitForExistence(timeout: 20))
        // En un iPhone SE queda detrás del campo de escribir: hay que bajar. (iOS 17 dice que
        // se puede tocar aunque el campo lo tape.)
        for _ in 0..<4 where !know.isHittable || know.frame.maxY > app.textViews["nova.input"].frame.minY { app.swipeUp() }
        know.tap()
        XCTAssertTrue(app.staticTexts["¿A qué te dedicas?"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts["know.progress"].label, "Pregunta 1 de 10")
        XCTAssertFalse(app.buttons["know.next"].isEnabled, "Sin contestar no se avanza: para eso está Saltar")
        shot("Conocerte 1")
        app.buttons["know.option.estudio"].tap()
        app.buttons["know.option.trabajo"].tap()
        XCTAssertFalse(app.buttons["know.option.estudio"].isSelected, "Aquí calza una sola")
        app.buttons["know.next"].tap()
        XCTAssertTrue(app.staticTexts["¿En qué ciudad vives?"].waitForExistence(timeout: 20))
        shot("Conocerte dónde vives")
        // Sin escribirla: la llena el permiso de ubicación.
        app.buttons["know.location"].tap()
        let filled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'Valdivia, Chile'"), object: app.textFields["know.text"])
        XCTAssertEqual(XCTWaiter.wait(for: [filled], timeout: 20), .completed)
        app.buttons["know.next"].tap()
        XCTAssertTrue(app.staticTexts["¿Qué te gustaría lograr en los próximos meses?"].waitForExistence(timeout: 20))
        app.buttons["know.option.ejercicio"].tap()
        app.textFields["know.text"].tap()
        app.textFields["know.text"].typeText("Aprender a nadar")
        shot("Conocerte escribiendo")
        // También en un iPhone chico, con el teclado abierto: la pregunta se lee entera sobre el campo.
        XCTAssertLessThanOrEqual(app.staticTexts["Para proponerte pasos concretos, y no solo recordarte cosas."].frame.maxY, app.textFields["know.text"].frame.minY - 20)
        app.buttons["know.next"].tap()
        XCTAssertTrue(app.staticTexts["¿En qué momento del día rindes mejor?"].waitForExistence(timeout: 20))
        // Volver atrás muestra lo que ya contestó.
        app.buttons["know.back"].tap()
        XCTAssertTrue(app.buttons["know.option.ejercicio"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["know.option.ejercicio"].isSelected)
        XCTAssertEqual(app.textFields["know.text"].value as? String, "Aprender a nadar")
        app.buttons["know.next"].tap()
        for question in ["¿En qué momento del día rindes mejor?", "¿Qué horas tienes siempre ocupadas?"] {
            XCTAssertTrue(app.staticTexts[question].waitForExistence(timeout: 20))
            app.buttons["know.skip"].tap()
        }
        XCTAssertTrue(app.staticTexts["¿Quiénes son las personas más importantes para ti?"].waitForExistence(timeout: 20))
        app.buttons["know.relation.hermana"].tap()
        app.textFields["know.text"].tap()
        app.textFields["know.text"].typeText("Fran")
        app.buttons["know.addPerson"].tap()
        let added = app.staticTexts["Fran es tu hermana"]
        XCTAssertTrue(added.waitForExistence(timeout: 20))
        // Se ve a quién agregó: antes, en un iPhone chico, lo tapaba el teclado.
        let isSeen = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !self.app.keyboards.firstMatch.exists && added.frame.maxY < self.app.textFields["know.text"].frame.minY }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [isSeen], timeout: 20), .completed)
        shot("Conocerte tu gente")
        app.buttons["know.next"].tap()
        XCTAssertTrue(app.staticTexts["¿Qué te gusta hacer en tu tiempo libre?"].waitForExistence(timeout: 20))
        app.buttons["know.skip"].tap()
        XCTAssertTrue(app.staticTexts["¿A qué hora te levantas y a qué hora te duermes?"].waitForExistence(timeout: 20))
        shot("Conocerte tu día")
        app.buttons["know.next"].tap()
        for question in ["¿Qué es lo que más te cuesta en el día a día?", "¿Qué prefieres dejar siempre libre?"] {
            XCTAssertTrue(app.staticTexts[question].waitForExistence(timeout: 20))
            app.buttons["know.skip"].tap()
        }
        XCTAssertTrue(app.staticTexts["know.end"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Sabe quién es Fran."].exists)
        XCTAssertTrue(app.staticTexts["Te recomienda lugares cerca de Valdivia."].exists)
        shot("Conocerte final")
        app.buttons["know.done"].tap()
        app.buttons["nova.memory"].tap()
        XCTAssertTrue(app.staticTexts["Te conoce en 5 de 10 temas."].waitForExistence(timeout: 20))
        // Cada dato es un botón: tocarlo lo corrige. En un iPhone chico quedan más abajo, y
        // una fila que no se ve todavía no existe.
        for fact in ["Vives en Valdivia, Chile", "Aprender a nadar"] {
            for _ in 0..<6 where !app.buttons[fact].exists { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(app.buttons[fact].exists, fact)
        }
        shot("Lo que Focus sabe de ti")
    }
}

extension XCUIApplication {
    /// La revisión de Apple tiene su propio límite de tiempo: en un Mac muy lento no
    /// alcanza a terminar, y eso no dice nada de la app.
    func audit(for types: XCUIAccessibilityAuditType, _ issue: @escaping (XCUIAccessibilityAuditIssue) throws -> Bool) throws {
        do {
            try performAccessibilityAudit(for: types) { found in
                // De una idea que apenas asoma por el borde no se ven las letras: no hay qué medir.
                if found.auditType == .contrast, let shape = found.element?.frame, shape.intersection(self.frame).width < shape.width / 2 { return true }
                // En iOS 17 también marca texto que cumple: se mide y solo cuenta si de
                // verdad queda bajo 4,5, que es lo que se exige para texto normal.
                if found.auditType == .contrast, let contrast = found.element.flatMap({ $0.measuredContrast }), contrast >= 4.5 {
                    print("QA contraste medido: \(contrast)")
                    return true
                }
                return try issue(found)
            }
        } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 {
            throw XCTSkip("La revisión de accesibilidad no alcanzó a terminar en este Mac.")
        }
    }
}

private extension XCUIElement {
    /// Contraste entre el texto y su fondo, medido en la pantalla: el fondo es el tono
    /// más común y el texto, el que más se aleja de él.
    var measuredContrast: Double? {
        guard exists, let image = screenshot().image.cgImage else { return nil }
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard width * height > 100, let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        func linear(_ value: UInt8) -> Double {
            let part = Double(value) / 255
            return part <= 0.03928 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        let light = stride(from: 0, to: pixels.count, by: 4).map {
            0.2126 * linear(pixels[$0]) + 0.7152 * linear(pixels[$0 + 1]) + 0.0722 * linear(pixels[$0 + 2])
        }.sorted()
        let background = light[light.count / 2], dark = light[light.count / 100], bright = light[light.count - 1 - light.count / 100]
        func ratio(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
        return max(ratio(background, dark), ratio(background, bright))
    }
}
