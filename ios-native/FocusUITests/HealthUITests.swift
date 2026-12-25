import XCTest

/// Lo de Salud como lo vive una persona: encenderlo, una mañana después de dormir poco, y pasar a mañana lo que puede
/// esperar. Lo que habría en Salud es inventado.
final class HealthUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String]) {
        app.launchArguments = ["--ui-testing", "--reset-fixture"] + arguments
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    func testAShortNightOffersALighterDay() {
        launch(["--home-preview=drawings", "--health-preview=short", "--health-on"])
        openTab("Focus", in: app)
        XCTAssertTrue(app.staticTexts["Un día más liviano"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Dormiste casi cinco horas.'")).firstMatch.exists)
        shot("Un día más liviano")
        app.buttons["desk.accept"].tap()
        let undo = app.buttons.matching(NSPredicate(format: "label == 'Deshacer'")).firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 10))
        shot("Pasadas a mañana")
        undo.tap()
        XCTAssertTrue(app.staticTexts["Un día más liviano"].waitForExistence(timeout: 20), "Al deshacer vuelve a ofrecerlo")
    }

    func testItIsTurnedOnFromSettings() {
        launch(["--health-preview=usual"])
        openHealth()
        let toggle = app.switches["health.toggle"]
        XCTAssertEqual(toggle.value as? String, "0")
        shot("Salud, apagado")
        toggle.switches.firstMatch.tap()
        let summary = element("health.summary")
        XCTAssertTrue(summary.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(summary.label.hasPrefix("Anoche dormiste siete horas y cuarto; lo tuyo son siete horas y media."), summary.label)
        shot("Salud, encendido")
    }

    func testNothingFromLastNight() {
        launch(["--health-preview=empty", "--health-on", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL", "--appearance=dark"])
        openHealth()
        XCTAssertTrue(element("health.summary").waitForExistence(timeout: 20))
        XCTAssertEqual(element("health.summary").label, "Salud no tiene nada de anoche.")
        shot("Salud, sin datos")
    }

    private func openHealth() {
        app.buttons["today.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 20))
        let row = element("settings.health")
        for _ in 0..<10 where !row.exists || !row.isHittable { app.swipeUp(velocity: .slow) }
        Thread.sleep(forTimeInterval: 0.6)
        row.tap()
        XCTAssertTrue(element("health.toggle").waitForExistence(timeout: 20), app.debugDescription)
    }
}
