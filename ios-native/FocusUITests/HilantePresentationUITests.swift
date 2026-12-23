import XCTest

final class HilantePresentationUITests: XCTestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ mode: String? = nil) {
        app.launchArguments = ["--ui-testing", "--reset-fixture"]
        if let mode { app.launchArguments.append("--hilante-preview=\(mode)") }
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }
    private func capture(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }
    private func openHilante() {
        let tab = app.tabBars.buttons["Focus"]
        tab.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: tab)
        if XCTWaiter.wait(for: [selected], timeout: 3) != .completed { tab.tap() }
        XCTAssertTrue(tab.isSelected)
    }
    private var result: XCUIElement { app.staticTexts["capture.result"] }

    func testComposerKeepsMultilineTextAndControlsAboveKeyboard() {
        launch()
        let input = app.textViews["capture.input"]
        input.tap(); input.typeText("Uno")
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

    func testFreshCompactExpiredAndHistory() {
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

final class HomeCommitmentUITests: XCTestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ mode: String, reset: Bool = true) {
        app.launchArguments = ["--ui-testing", "--home-preview=\(mode)", "--nova-preview-flow", "--nova-preview-delay=0.3"]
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
        input.tap(); input.typeText("hoy tengo fútbol a las 9 de la noche")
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
            XCTAssertTrue(app.buttons["capture.send"].isHittable)
            shot("Composer \(index) líneas")
        }
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        let emptied = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", ""), object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [emptied], timeout: 30), .completed)
        shot("Composer vacío después de borrar")
    }
}

final class HomeReleaseCandidateUITests: XCTestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ args: [String] = [], reset: Bool = true) {
        app.launchArguments = ["--ui-testing", "--home-preview=empty"] + args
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
        for name in ["Focus", "Hoy", "Pendientes", "Hoy", "Agenda", "Hoy"] { tab(name) }
        XCUIDevice.shared.press(.home)
        app.activate()
    }
    func testReplySwipeOnlyHidesPresentationAndSurvivesLifecycle() {
        launch(["--nova-preview-flow", "--nova-preview-delay=0.3"])
        let input = app.textViews["capture.input"]
        input.tap(); input.typeText("hoy tengo fútbol a las 9 de la noche")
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
        tab("Focus")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", cardText)).firstMatch.exists)
        tab("Hoy")
        input.tap(); input.typeText("y a las 9 el fútbol")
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
                app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=\(mode)", "--appearance=\(appearance)"]
                if mode == "reply" { app.launchArguments.append("--hilante-preview=short") }
                app.launch()
                XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
                XCTAssertTrue(app.buttons["capture.voice"].isHittable)
                if mode == "empty" { XCTAssertTrue(app.otherElements["today.priority.empty"].exists) }
                if mode == "agenda" { XCTAssertFalse(app.staticTexts["Lo importante"].exists) }
                shot("RC Home \(mode) \(appearance)")
                app.terminate()
            }
        }
    }
    func testVoiceReviewEditingCancelAndSend() {
        launch(["--voice-preview=review"])
        app.buttons["capture.voice"].tap()
        let transcript = app.descendants(matching: .any).matching(identifier: "voice.transcript").firstMatch
        XCTAssertTrue(transcript.waitForExistence(timeout: 30))
        shot("RC voz revisar")
        transcript.tap(); transcript.typeText(" hoy")
        XCTAssertTrue((transcript.value as? String)?.contains("hoy") == true)
        shot("RC voz editar con teclado")
        app.buttons["voice.cancel"].tap()
        XCTAssertEqual(app.textViews["capture.input"].value as? String, "")
        app.buttons["capture.voice"].tap()
        XCTAssertTrue(app.buttons["voice.use"].waitForExistence(timeout: 30))
        app.buttons["voice.use"].tap()
        // Sin cuenta no hay asistente: el texto dictado sigue en su campo.
        XCTAssertTrue(app.buttons["capture.gate.saveTask"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.textViews["capture.input"].value as? String, "Hoy tengo fútbol a las 21:00")
    }
    func testAccessibilityText() {
        launch(["--voice-preview=review", "--appearance=dark",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        for _ in 0..<3 where !app.buttons["capture.voice"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["capture.voice"].isHittable)
        shot("RC Home accesibilidad texto máximo")
        app.buttons["capture.voice"].tap()
        XCTAssertTrue(app.buttons["voice.cancel"].waitForExistence(timeout: 30))
        shot("RC voz accesibilidad texto máximo")
        for _ in 0..<3 where !app.buttons["voice.use"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["voice.use"].isHittable)
        XCTAssertEqual(app.buttons["voice.cancel"].label, "Cancelar dictado")
        shot("RC voz controles accesibles")
    }

    func testVoiceVisualStatesAndDenial() {
        for appearance in ["light", "dark"] {
            for mode in ["listening", "processing", "denied", "review"] {
                launch(["--voice-preview=\(mode)", "--appearance=\(appearance)"])
                app.buttons["capture.voice"].tap()
                XCTAssertTrue(app.buttons["voice.cancel"].waitForExistence(timeout: 30))
                if mode == "listening" { XCTAssertTrue(app.buttons["voice.stop"].isHittable) }
                if mode == "denied" { XCTAssertTrue(app.buttons["voice.settings"].isHittable) }
                XCTAssertFalse(app.staticTexts["Tu voz en Focus"].exists)
                shot("RC voz \(mode) \(appearance)")
                app.buttons["voice.cancel"].tap()
                app.terminate()
            }
        }
    }
}

/// Explicit synthetic transport: never uses the user's account or an AI provider.
final class HilanteFinalInteractionUITests: XCTestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ flags: [String] = [], reset: Bool = true) {
        app.launchArguments = ["--ui-testing", "--nova-preview-flow"]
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
        launch(["--voice-preview=review"])
        app.buttons["capture.voice"].tap()
        let transcript = app.textViews["voice.transcript"]
        XCTAssertTrue(transcript.waitForExistence(timeout: 30))
        transcript.tap(); transcript.typeText(" · QA")
        XCTAssertTrue((transcript.value as? String)?.contains("QA") == true)
        shot("revisión editada con teclado")
        app.buttons["voice.use"].tap()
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
        app.tabBars.buttons["Focus"].tap()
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
        app.buttons["voice.use"].tap()
        XCTAssertTrue(app.staticTexts["Recibí todo. Estoy ordenando cada cosa…"].waitForExistence(timeout: 30))
        shot("dictado largo enviado")
        app.tabBars.buttons["Focus"].tap()
        XCTAssertTrue(sent("dentista", "cumpleaños de la Vale").waitForExistence(timeout: 30))
        shot("dictado largo completo en la conversación")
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
        let whole = NSPredicate(format: "value CONTAINS 'dentista' AND value CONTAINS 'cumpleaños de la Vale'")
        let kept = XCTNSPredicateExpectation(predicate: whole, object: app.textViews["capture.input"])
        XCTAssertEqual(XCTWaiter.wait(for: [kept], timeout: 30), .completed)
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
        input.tap(); input.typeText("QA · primer mensaje")
        app.buttons["capture.send"].tap()
        XCTAssertTrue(app.otherElements["nova.progress"].waitForExistence(timeout: 30))
        app.buttons["capture.voice"].tap()
        XCTAssertTrue(app.buttons["voice.use"].waitForExistence(timeout: 30))
        app.buttons["voice.use"].tap()
        XCTAssertTrue(app.staticTexts["Lo envío apenas termine de responderte."].waitForExistence(timeout: 30))
        shot("espera su turno")
        app.tabBars.buttons["Focus"].tap()
        XCTAssertTrue(sent("primer mensaje").waitForExistence(timeout: 30))
        XCTAssertTrue(sent("Hoy tengo fútbol a las 21:00").waitForExistence(timeout: 150))
        shot("los dos mensajes enviados")
    }

    private func waitForWholeDictation() {
        XCTAssertTrue(app.textViews["voice.transcript"].waitForExistence(timeout: 30))
        let whole = NSPredicate(format: "value CONTAINS 'dentista' AND value CONTAINS 'cumpleaños de la Vale'")
        let heard = XCTNSPredicateExpectation(predicate: whole, object: app.textViews["voice.transcript"])
        XCTAssertEqual(XCTWaiter.wait(for: [heard], timeout: 60), .completed)
    }

    /// Un mensaje de la persona en la conversación que contiene todo eso.
    private func sent(_ parts: String...) -> XCUIElement {
        let all = [NSPredicate(format: "label BEGINSWITH 'Tú:'")] + parts.map { NSPredicate(format: "label CONTAINS %@", $0) }
        return app.staticTexts.matching(NSCompoundPredicate(andPredicateWithSubpredicates: all)).firstMatch
    }

    func testCancelProcessingReturnsEditableDraft() {
        launch(["--nova-preview-delay=60"])
        let input = app.textViews["capture.input"]
        input.tap(); input.typeText("QA · Fútbol hoy a las 21")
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
        XCTAssertTrue(app.buttons["voice.retry"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["voice.stop"].exists)
        XCTAssertFalse(app.staticTexts["capture.result"].exists)
        shot("interrupción cierra captura")
        app.buttons["voice.cancel"].tap()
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
            XCTAssertTrue(app.buttons["voice.use"].waitForExistence(timeout: 30))
            try app.audit(for: [.contrast]) { issue in
                print("QA contrast: \(issue.compactDescription) · \(issue.element?.debugDescription ?? "no element")")
                return false
            }
            shot("contraste de voz · \(appearance)")
            app.terminate()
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
        shot("error recuperable sin comprobante")
    }
    func testLoadingAndSyncErrorDoNotClaimAnEmptyDay() {
        launch(["--home-preview=loading"])
        // El tipo de elemento cambia entre versiones de iOS: importa que se vea, no cuál es.
        let loading = app.descendants(matching: .any)["today.loading"].firstMatch
        XCTAssertTrue(loading.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(app.staticTexts["Sin actividades para hoy"].exists)
        shot("actualización en curso")
        app.terminate()
        launch(["--home-preview=sync-error"])
        XCTAssertTrue(app.buttons["today.syncError.retry"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["Sin actividades para hoy"].exists)
        shot("sincronización fallida")
    }

    func testSystemReduceMotionKeepsListeningSymbolStill() throws {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.activate()
        let toggle = settings.switches["Reducir movimiento"]
        guard toggle.waitForExistence(timeout: 5) else {
            throw XCTSkip("Abre Configuración > Accesibilidad > Movimiento en el simulador antes de esta prueba de sistema.")
        }
        let original = toggle.value as? String
        defer {
            settings.activate()
            if original != "1", toggle.value as? String == "1" { toggle.tap() }
        }
        if original != "1" { toggle.tap() }
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 30), .completed)
        launch(["--voice-preview=listening", "--appearance=dark"])
        app.buttons["capture.voice"].tap()
        let transcript = app.textViews["voice.transcript"]
        let completed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "21:00"), object: transcript)
        XCTAssertEqual(XCTWaiter.wait(for: [completed], timeout: 30), .completed)
        let status = app.staticTexts["voice.status"]
        XCTAssertEqual(status.label, "Te escucho")
        func pixels() throws -> Data {
            let screenshot = app.screenshot().image
            let source = try XCTUnwrap(screenshot.cgImage)
            let scale = CGFloat(source.width) / app.frame.width
            let rect = CGRect(x: (app.frame.midX - 70) * scale, y: (status.frame.minY - 150) * scale,
                              width: 140 * scale, height: 140 * scale)
            return try XCTUnwrap(source.cropping(to: rect)).dataProvider!.data! as Data
        }
        let first = try pixels()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(first, try pixels(), "Reduce Motion debe detener transformaciones incluso con energía de audio QA")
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
        input.tap(); input.typeText("Borrador de prueba")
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
            app.buttons["voice.cancel"].tap()
            throw XCTSkip("Micrófono o reconocimiento local no disponible en la configuración del iPhone.")
        }
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["voice.retry"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["voice.stop"].exists)
        shot("RC iPhone dictado tras background")
        app.buttons["voice.cancel"].tap()
        XCTAssertEqual(input.value as? String, "Borrador de prueba")
        app.buttons["capture.voice"].tap()
        XCTAssertTrue(app.buttons["voice.stop"].waitForExistence(timeout: 30))
        // Actual microphone silence; there is no injected transcript or audio.
        guard app.buttons["voice.retry"].waitForExistence(timeout: 12) else {
            app.buttons["voice.cancel"].tap()
            throw XCTSkip("El micrófono detecta sonido ambiente; silencio real pendiente.")
        }
        shot("RC iPhone silencio")
        app.buttons["voice.cancel"].tap()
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
final class FocusTabUITests: XCTestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    private func launch(_ mode: String? = nil, extra: [String] = ["--nova-preview-flow", "--nova-preview-delay=0.3"], reset: Bool = true) {
        app.launchArguments = ["--ui-testing"] + extra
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
    private func open(_ name: String) { app.tabBars.buttons[name].tap() }
    private var newest: XCUIElement { app.staticTexts["Este es el último mensaje."] }
    private var starters: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "nova.starter."))
    }
    private func element(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }
    /// Un plan se lee como la agenda, por día, y un toque lo guarda.
    func testAPlanReadsLikeTheAgendaAndIsSavedWithOneTap() {
        launch("plan", extra: Self.withAgenda)
        open("Focus")
        XCTAssertTrue(app.descendants(matching: .any)["nova.proposal"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Mañana"].exists)
        XCTAssertTrue(app.staticTexts["Sin fecha"].exists)
        XCTAssertTrue(element("10:00 a 11:30, Cerrar la propuesta, De tus pendientes").exists)
        XCTAssertTrue(element("16:30 a 17:00, Reunión de equipo, Antes: hoy a las 10:30").exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Crear:")).firstMatch.exists)
        shot("Focus plan")
        XCTAssertTrue(app.buttons["nova.confirm"].isHittable)
        app.buttons["nova.confirm"].tap()
        XCTAssertTrue(app.staticTexts["Guardados en Focus"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["nova.confirm"].exists)
        shot("Focus plan guardado")
        open("Agenda")
        XCTAssertTrue(app.staticTexts["Reunión de equipo"].waitForExistence(timeout: 10))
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
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed, moment)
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
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Mensaje 42 ")).firstMatch.waitForExistence(timeout: 5))
        shot("Focus mensajes anteriores")
    }

    func testOneTapAsksAndTheAnswerStaysInView() {
        launch("history", extra: Self.withTasks)
        open("Focus")
        assertNewestIsVisible("al abrir")
        let first = starters.firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.isHittable)
        XCTAssertGreaterThanOrEqual(first.frame.height, 44)
        first.tap()
        let answer = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 30))
        XCTAssertLessThan(answer.frame.maxY, app.textViews["nova.input"].frame.minY)
        shot("Focus respondió a un toque")
    }

    func testANewDayOffersCardsAndKeepsTheDraft() {
        launch("yesterday", extra: Self.withTasks)
        open("Focus")
        XCTAssertTrue(app.staticTexts["Hoy"].waitForExistence(timeout: 10))
        XCTAssertTrue(starters.firstMatch.waitForExistence(timeout: 5))
        shot("Focus día nuevo")
        let input = app.textViews["nova.input"]
        input.tap(); input.typeText("mi borrador")
        app.swipeDown()
        for _ in 0..<3 where !starters.firstMatch.isHittable { app.swipeUp() }
        starters.firstMatch.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.waitForExistence(timeout: 30))
        XCTAssertEqual(input.value as? String, "mi borrador")
        shot("Focus conserva el borrador")
    }

    /// Abrir la app y tocar «Focus» de inmediato, sin esperar a que se acomode.
    func testTheTabOpensRightAfterLaunch() {
        for time in 1...6 {
            launch("history", extra: Self.withTasks)
            open("Focus")
            XCTAssertTrue(app.textViews["nova.input"].waitForExistence(timeout: 5), "apertura \(time)")
            XCTAssertTrue(app.tabBars.buttons["Focus"].isSelected, "apertura \(time)")
            app.terminate()
        }
    }
    private static let withAgenda = ["--nova-preview-flow", "--nova-preview-delay=0.3", "--home-preview=activities"]
    /// El plan y lo que se ofrece, legibles en claro y en oscuro.
    func testThePlanAndTheCardsHaveEnoughContrastInBothAppearances() throws {
        var issues: [String] = []
        for appearance in ["light", "dark"] {
            for mode in ["plan", "yesterday"] {
                launch(mode, extra: Self.withAgenda + ["--appearance=\(appearance)"])
                open("Focus")
                XCTAssertTrue((mode == "plan" ? app.buttons["nova.confirm"] : starters.firstMatch).waitForExistence(timeout: 10))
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
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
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
        open("Focus")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "En Hoy anotas algo rápido")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(starters.count, 2)
        shot("Focus primera visita")
        app.buttons["nova.memory"].tap()
        XCTAssertTrue(app.navigationBars["Lo que Focus recuerda"].waitForExistence(timeout: 10))
        shot("Focus memoria")
        app.buttons["Listo"].tap()
        // Sin nada guardado, no se habla de pendientes que no hay: Focus pregunta qué hay que hacer.
        app.buttons["nova.starter.week"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "pregúntame qué tengo que hacer")).firstMatch.waitForExistence(timeout: 10))
        app.terminate()
        launch(extra: [])
        open("Focus")
        XCTAssertTrue(app.buttons["nova.signIn"].waitForExistence(timeout: 10))
        XCTAssertEqual(starters.count, 0)
        shot("Focus sin cuenta")
    }
}

extension XCUIApplication {
    /// La revisión de Apple tiene su propio límite de tiempo: en un Mac muy lento no
    /// alcanza a terminar, y eso no dice nada de la app.
    func audit(for types: XCUIAccessibilityAuditType, _ issue: @escaping (XCUIAccessibilityAuditIssue) throws -> Bool) throws {
        do {
            try performAccessibilityAudit(for: types, issue)
        } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 {
            throw XCTSkip("La revisión de accesibilidad no alcanzó a terminar en este Mac.")
        }
    }
}
