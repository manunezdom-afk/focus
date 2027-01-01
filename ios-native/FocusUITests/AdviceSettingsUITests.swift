import XCTest

final class AdviceSettingsUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAdviceComesOnAndTheTopicPersists() {
        launch("empty")
        XCTAssertTrue(app.descendants(matching: .any)["today.priority.empty"].waitForExistence(timeout: 20))
        openAdviceSettings()
        let toggle = app.switches["settings.advice"].firstMatch
        XCTAssertEqual(toggle.value as? String, "1")
        let picker = app.buttons["settings.adviceTopic"].firstMatch
        reveal(picker)
        picker.tap()
        app.buttons["Días muy llenos"].tap()
        // Cómo prepararse para lo que viene se lo decía Focus: era un consejo, y obvio.
        XCTAssertFalse(app.buttons["settings.adviceInterest"].exists)
        let screen = XCTAttachment(screenshot: app.screenshot())
        screen.name = "El aviso sobre su día, solo de días muy llenos"
        screen.lifetime = .keepAlways
        add(screen)
        app.terminate()

        launch("empty", reset: false)
        openAdviceSettings()
        reveal(picker)
        XCTAssertTrue([picker.label, picker.value as? String ?? ""].joined(separator: " ").contains("Días muy llenos"))
        XCTAssertEqual(toggle.value as? String, "1")
    }

    /// El aviso sobre su día llega solo: Hoy no pide activarlo. Se apaga en Ajustes, sin
    /// tocar los recordatorios, y sigue apagado al volver a abrir.
    func testTheyTurnOffInSettingsOnTheirOwnAndStayOff() {
        launch("one")
        let pending = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "today.priority.task.open.")).firstMatch
        XCTAssertTrue(pending.waitForExistence(timeout: 20))
        app.swipeUp()
        XCTAssertFalse(app.buttons["today.advice.enable"].exists)
        openSettings("settings.alerts", in: app)
        let manual = app.switches["settings.reminders"].firstMatch
        reveal(manual)
        let prior = manual.value as? String
        XCTAssertNotNil(prior)
        backToSettings(in: app)
        app.buttons["settings.close"].tap()
        openAdviceSettings()
        let toggle = app.switches["settings.advice"].firstMatch
        XCTAssertEqual(toggle.value as? String, "1")
        // SwiftUI exposes the full Form row as a switch. Touch its trailing
        // control, which is where a person would turn off the setting.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
        let off = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in toggle.value as? String == "0" }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [off], timeout: 20), .completed)
        app.terminate()
        launch("one", reset: false)
        openAdviceSettings()
        XCTAssertEqual(toggle.value as? String, "0")
        backToSettings(in: app)
        openRow("settings.alerts", in: app)
        reveal(manual)
        XCTAssertEqual(manual.value as? String, prior)
    }

    /// «No me escribas después de las 8», en la barra: lo cambia al decirlo, cuenta cómo quedó y la página lo muestra igual.
    func testItIsChangedByAskingForIt() {
        launch("one", extra: ["--nova-preview-flow", "--nova-preview-delay=0.3", "--notices-stay"])
        // La hora se lee «20:00» u «8:00 p. m.», según el iPhone; cuántas veces al día depende de si ya dio permiso para la IA.
        func ask(_ message: String, _ answer: String, or other: String) {
            let input = app.descendants(matching: .any)["capture.input"].firstMatch
            XCTAssertTrue(input.waitForExistence(timeout: 20), app.debugDescription)
            openKeyboard(in: input)
            input.typeText(message)
            app.buttons["capture.send"].tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", answer, other)).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
            shot(message)
        }
        ask("No me escribas después de las 8", "y las 8:00", or: "y las 20:00")
        ask("Respóndeme más corto", "desde ahora te contesto más breve", or: "Ya te contesto breve")
        openSettings("settings.writing", in: app)
        let until = app.descendants(matching: .any)["settings.hours.until"].firstMatch
        reveal(until)
        XCTAssertTrue([until.label, until.value as? String ?? ""].joined(separator: " ").contains("8"), app.debugDescription)
        shot("Cuándo te escribe, como lo pidió")
        // Aquí se cambia igual que hablando: los fines de semana.
        let weekend = app.descendants(matching: .any)["settings.hours.weekend"].firstMatch
        reveal(weekend)
        weekend.tap()
        app.buttons["Sin mensajes"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Sábado y domingo no te escribe'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        backToSettings(in: app)
        openRow("settings.personality", in: app)
        let sample = app.descendants(matching: .any)["style.sample"].firstMatch
        XCTAssertTrue(sample.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(sample.label.count < 90, "Quedó en breve: " + sample.label)
        shot("Cómo te habla, como lo pidió")
    }

    private func shot(_ name: String) {
        let screen = XCTAttachment(screenshot: app.screenshot())
        (screen.name, screen.lifetime) = (name, .keepAlways)
        add(screen)
    }

    private func launch(_ scenario: String, reset: Bool = true, extra: [String] = []) {
        app.launchArguments = ["--ui-testing", "--home-preview=" + scenario] + extra
        if reset { app.launchArguments.append("--reset-fixture") }
        app.launch()
        XCTAssertTrue(app.buttons["today.settings"].waitForExistence(timeout: 15))
    }

    private func openAdviceSettings() {
        openSettings("settings.writing", in: app)
        reveal(app.switches["settings.advice"].firstMatch)
    }

    private func reveal(_ element: XCUIElement) {
        // Con que asome un borde ya es «tocable», pero el toque va al centro de la fila.
        func ready() -> Bool { element.isHittable && element.frame.maxY <= app.frame.maxY }
        for _ in 0..<8 where !ready() { app.swipeUp(velocity: .slow) }
        // Si una deslizada se pasó de largo, vuelve, como lo haría una persona.
        for _ in 0..<8 where !ready() { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(ready(), app.debugDescription)
    }
}
