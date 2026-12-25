import XCTest

/// Tu día en voz alta, como lo usa una persona: escucharlo desde Hoy, pausarlo, aceptar lo que conviene mover y
/// elegir la voz. En las pruebas avanza igual, pero no suena.
final class DayVoiceUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String]) {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--nova-preview-flow", "--nova-preview-delay=0.3"] + arguments
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func wait(_ element: XCUIElement, says text: String, timeout: TimeInterval = 20, line: UInt = #line) {
        let found = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [found], timeout: timeout), .completed, element.exists ? element.label : app.debugDescription, line: line)
    }

    private func waitUntilGone(_ element: XCUIElement, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, app.debugDescription, line: line)
    }

    func testTheDayIsToldAndCanBePaused() {
        launch(["--home-preview=agenda", "--voice-pace=0.6"])
        let listen = element("today.listen")
        XCTAssertTrue(listen.waitForExistence(timeout: 20), app.debugDescription)
        shot("Escuchar, en Hoy")
        listen.tap()
        wait(element("voice.line"), says: "Buenos días")
        shot("Contando el día")
        let toggle = app.buttons["voice.toggle"]
        wait(toggle, says: "Pausar")
        toggle.tap()
        wait(toggle, says: "Seguir")
        toggle.tap()
        wait(toggle, says: "Escuchar otra vez", timeout: 60)
        shot("Ya lo contó")
        app.buttons["voice.close"].tap()
        waitUntilGone(toggle)
        XCTAssertTrue(listen.exists)
    }

    func testWhatToMoveIsDecidedRightThere() {
        launch(["--desk-preview"])
        element("today.listen").tap()
        let accept = app.buttons["voice.accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 60), app.debugDescription)
        shot("Lo que conviene mover")
        accept.tap()
        // «Deshacer» se va solo a los 10 segundos.
        element("voice.undo").tap()
        waitUntilGone(element("voice.undo"))
    }

    func testAfterTheWakeUpAlarmItTellsTheDay() {
        launch(["--home-preview=agenda", "--voice-morning"])
        wait(element("voice.line"), says: "Buenos días")
        shot("Al abrir después del despertador")
        app.buttons["voice.close"].tap()
        waitUntilGone(app.buttons["voice.toggle"])
        // Una vez al día: al volver a Focus no empieza otra vez.
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(app.buttons["voice.toggle"].exists)
    }

    func testTheVoiceIsChosenInSettings() {
        launch(["--home-preview=agenda"])
        XCTAssertTrue(app.buttons["today.settings"].waitForExistence(timeout: 20))
        app.buttons["today.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 20))
        // La fila de más abajo no existe hasta que se llega a ella.
        let voice = element("settings.voice"), morning = app.switches["settings.tellsMorning"].firstMatch
        for _ in 0..<10 where !morning.exists || !morning.isHittable { app.swipeUp(velocity: .slow) }
        shot("Ajustes: tu día en voz alta")
        XCTAssertEqual(morning.value as? String, "0", "Nadie lo recibe sin pedirlo")
        voice.tap()
        XCTAssertTrue(app.navigationBars["Voz"].waitForExistence(timeout: 20))
        shot("Ajustes: la voz")
        if element("voice.option").exists {
            let options = app.buttons.matching(identifier: "voice.option")
            options.element(boundBy: options.count - 1).tap()
            XCTAssertTrue(options.element(boundBy: options.count - 1).isSelected)
        }
    }

    func testItIsReadableInDarkAndWithLargeText() {
        for (name, arguments) in [("oscuro", ["--appearance=dark"]), ("letra grande", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])] {
            launch(["--desk-preview"] + arguments)
            shot("Hoy, \(name)")
            element("today.listen").tap()
            wait(element("voice.line"), says: "Buenos días")
            Thread.sleep(forTimeInterval: 4)
            shot("Contando, \(name)")
            XCTAssertTrue(app.buttons["voice.accept"].waitForExistence(timeout: 60))
            shot("Al final, \(name)")
            app.terminate()
        }
    }
}
