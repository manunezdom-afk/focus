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
        // En un iPhone chico, el aviso de la cuenta deja el botón debajo de la barra: el toque caía en la pestaña Hoy.
        let accept = app.buttons["desk.accept"], bar = app.tabBars.firstMatch.frame.minY - 90
        for _ in 1...4 where accept.frame.maxY > bar { scroll(app) }
        accept.tap()
        let undo = app.buttons.matching(NSPredicate(format: "label == 'Deshacer'")).firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 10))
        shot("Pasadas a mañana")
        undo.tap()
        XCTAssertTrue(app.staticTexts["Un día más liviano"].waitForExistence(timeout: 20), "Al deshacer vuelve a ofrecerlo")
    }

    /// Se conecta con un toque desde su página, dice lo que ve, y se desconecta ahí mismo.
    func testItIsConnectedFromSettings() {
        launch(["--health-preview=usual"])
        openSettings("settings.health", in: app)
        XCTAssertTrue(app.navigationBars["Salud"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Salud, sin conectar")
        openRow("health.connect", in: app)
        XCTAssertTrue(element("health.connected").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertEqual(element("health.night").label, "Anoche dormiste siete horas y cuarto; lo tuyo son siete horas y media.")
        XCTAssertTrue(element("health.training").label.hasPrefix("Esta semana "), element("health.training").label)
        shot("Salud, conectada")
        openRow("health.disconnect", in: app)
        XCTAssertTrue(element("health.connect").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(element("health.connected").exists)
    }

    /// «Conecta Salud», en la barra: contesta y abre su página, sin internet.
    func testAskingForItOpensItsPage() {
        launch(["--health-preview=usual", "--home-preview=one", "--nova-preview-flow", "--nova-preview-delay=0.3", "--notices-stay"])
        let input = app.textViews["capture.input"]
        openKeyboard(in: input)
        input.typeText("Conecta Salud")
        element("capture.send").tap()
        XCTAssertTrue(app.navigationBars["Salud"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Conecta Salud")
        openRow("health.connect", in: app)
        XCTAssertTrue(element("health.connected").waitForExistence(timeout: 20), app.debugDescription)
    }

    func testNothingFromLastNight() {
        launch(["--health-preview=empty", "--health-on", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL", "--appearance=dark"])
        openSettings("settings.health", in: app)
        openRow("health.night", in: app)
        XCTAssertEqual(element("health.night").label, "Salud no tiene nada de anoche.")
        shot("Salud, sin datos")
    }
}
