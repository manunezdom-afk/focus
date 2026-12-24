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
        app.buttons["Compromisos seguidos"].tap()
        let interest = app.buttons["settings.adviceInterest"].firstMatch
        reveal(interest)
        interest.tap()
        app.buttons["Estudio"].tap()
        let screen = XCTAttachment(screenshot: app.screenshot())
        screen.name = "Ajustes de consejos con Estudio seleccionado"
        screen.lifetime = .keepAlways
        add(screen)
        app.terminate()

        launch("empty", reset: false)
        openAdviceSettings()
        reveal(picker)
        XCTAssertTrue([picker.label, picker.value as? String ?? ""].joined(separator: " ").contains("Compromisos seguidos"))
        reveal(interest)
        XCTAssertTrue([interest.label, interest.value as? String ?? ""].joined(separator: " ").contains("Estudio"))
        XCTAssertEqual(toggle.value as? String, "1")
    }

    /// Los consejos llegan solos: Hoy no pide activarlos. Se apagan en Ajustes, sin
    /// tocar los recordatorios, y siguen apagados al volver a abrir.
    func testTheyTurnOffInSettingsOnTheirOwnAndStayOff() {
        launch("one")
        let pending = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "today.priority.task.open.")).firstMatch
        XCTAssertTrue(pending.waitForExistence(timeout: 20))
        app.swipeUp()
        XCTAssertFalse(app.buttons["today.advice.enable"].exists)
        app.buttons["today.settings"].tap()
        let manual = app.switches["settings.reminders"].firstMatch
        reveal(manual)
        let prior = manual.value as? String
        XCTAssertNotNil(prior)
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
        app.buttons["settings.close"].tap()
        app.buttons["today.settings"].tap()
        reveal(manual)
        XCTAssertEqual(manual.value as? String, prior)
    }

    private func launch(_ scenario: String, reset: Bool = true) {
        app.launchArguments = ["--ui-testing", "--home-preview=" + scenario]
        if reset { app.launchArguments.append("--reset-fixture") }
        app.launch()
        XCTAssertTrue(app.buttons["today.settings"].waitForExistence(timeout: 15))
    }

    private func openAdviceSettings() {
        app.buttons["today.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 15), "Ajustes no se abrió")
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
