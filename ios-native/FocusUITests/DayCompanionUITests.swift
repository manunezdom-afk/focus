import XCTest

/// Lo que estrena la build 75, como lo recorre una persona.
final class DayCompanionUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String]) {
        app.launchArguments = ["--ui-testing", "--reset-fixture"] + arguments
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch
        if button.exists { return button }
        return app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func reveal(_ id: String) -> XCUIElement {
        let window = app.windows.firstMatch
        for _ in 1...14 where !element(id).isHittable {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.6))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.35)))
        }
        return element(id)
    }

    /// En Hoy todo lo de una actividad lleva su mismo identificador: se busca por lo que dice.
    private var leaveLine: XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sal a las'")).firstMatch }

    private func revealed(_ button: XCUIElement) -> XCUIElement {
        for _ in 1...8 where !button.isHittable || button.frame.maxY > element("capture.input").frame.minY { app.swipeUp(velocity: .slow) }
        return button
    }

    func testFocusOffersToSayWhenToLeave() {
        launch(["--home-preview=place", "--travel-preview=25"])
        let accept = app.buttons["Sí, avísame"].firstMatch
        XCTAssertTrue(accept.waitForExistence(timeout: 30), app.debugDescription)
        screenshot("Oferta de avisar cuándo salir")
        revealed(accept).tap()
        XCTAssertTrue(leaveLine.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(leaveLine.label.contains(":55") && leaveLine.label.contains("25 min en auto"), leaveLine.label)
        XCTAssertFalse(accept.exists)
        screenshot("Hora de salir en Hoy")
        openSettings("settings.alerts", in: app)
        XCTAssertTrue(reveal("settings.leave").isHittable)
        XCTAssertTrue(reveal("settings.liveActivity").isHittable)
        screenshot("Llegar a tiempo en Ajustes")
    }

    func testSayingNoHidesTheOffer() {
        launch(["--home-preview=place", "--travel-preview=25"])
        let decline = app.buttons["Ahora no"].firstMatch
        XCTAssertTrue(decline.waitForExistence(timeout: 30), app.debugDescription)
        revealed(decline).tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: decline)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed)
        XCTAssertFalse(leaveLine.exists)
    }

    /// Lo que habría abierto en otra app: en el simulador no están.
    private func opened(_ part: String, file: StaticString = #filePath, line: UInt = #line) {
        let badge = app.staticTexts["hilante.qa"].firstMatch
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", part), object: badge)
        XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: 20), .completed, "\(badge.value ?? "nada")", file: file, line: line)
    }

    /// La primera vez pregunta con qué app; después, un toque basta. Con otra app, dejándolo apretado.
    func testAPlaceOpensTheWayInTheChosenApp() {
        launch(["--home-preview=place", "--outside-apps=waze,comgooglemaps,uber"])
        let place = app.buttons["event.route"].firstMatch.waitForExistence(timeout: 30) ? app.buttons["event.route"].firstMatch : app.buttons["Cómo llegar a Clínica Santa María"].firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("El lugar se toca")
        revealed(place).tap()
        let waze = app.buttons["Waze"].firstMatch
        XCTAssertTrue(waze.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Con qué app")
        waze.tap()
        opened("waze.com/ul?q=Cl%C3%ADnica%20Santa%20Mar%C3%ADa")
        // Ya sabe cuál.
        place.press(forDuration: 1.2)
        let uber = app.buttons["Ir con Uber"].firstMatch
        XCTAssertTrue(uber.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Todas las apps")
        uber.tap()
        opened("uber://?action=setPickup")
        XCTAssertTrue(app.buttons["Ir con Uber"].firstMatch.waitForNonExistence(timeout: 10))
        place.tap()
        opened("waze.com/ul?q=")
        XCTAssertFalse(app.buttons["Google Maps"].exists)
        // En Agenda se toca igual, y en Ajustes se cambia.
        openTab("Agenda", in: app)
        XCTAssertTrue(app.buttons["event.route"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("El lugar en Agenda")
        openTab("Hoy", in: app)
        openSettings("settings.alerts", in: app)
        XCTAssertTrue(reveal("settings.route").isHittable)
        XCTAssertTrue(element("settings.route").label.contains("Waze") || (element("settings.route").value as? String)?.contains("Waze") == true, app.debugDescription)
        screenshot("Con qué app, en Ajustes")
    }

    func testGoalsAreChosenAndGetTheirTime() {
        launch(["--home-preview=quiet"])
        XCTAssertTrue(app.tabBars.buttons["Agenda"].waitForExistence(timeout: 30))
        app.tabBars.buttons["Agenda"].tap()
        XCTAssertTrue(app.buttons["Libre"].waitForExistence(timeout: 20))
        app.buttons["Libre"].tap()
        XCTAssertTrue(element("agenda.goals").waitForExistence(timeout: 20), app.debugDescription)
        element("agenda.goals").tap()
        let choose = element("goals.choose")
        XCTAssertTrue(choose.waitForExistence(timeout: 20), app.debugDescription)
        choose.tap()
        let option = app.buttons["Hacer ejercicio"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 20), app.debugDescription)
        option.tap()
        element("know.next").tap()
        if element("know.done").waitForExistence(timeout: 8) { element("know.done").tap() }
        XCTAssertTrue(element("goals.ejercicio").waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Tus metas")
        let schedule = reveal("goals.ejercicio.schedule")
        XCTAssertTrue(schedule.waitForExistence(timeout: 20))
        schedule.tap()
        let planned = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS '1 en tu agenda'"), object: element("goals.ejercicio"))
        XCTAssertEqual(XCTWaiter.wait(for: [planned], timeout: 20), .completed, element("goals.ejercicio").label)
        screenshot("Meta con un rato agendado")
        _ = reveal("goals.ejercicio.target")
        app.steppers.firstMatch.buttons.element(boundBy: 1).tap()
        let more = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS '0 de 4'"), object: element("goals.ejercicio"))
        XCTAssertEqual(XCTWaiter.wait(for: [more], timeout: 20), .completed, element("goals.ejercicio").label)
        screenshot("Meta con otra cuenta")
    }
}
