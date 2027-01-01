import XCTest

/// Los modos, como los usa una persona: aceptar en la pestaña Focus el plan para sus pruebas, irse de vacaciones desde Hoy o
/// conversando, y volver. Lo que contesta el servidor es inventado.
final class ModesUITests: FocusUITestCase {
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

    private func waitUntilGone(_ element: XCUIElement, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, app.debugDescription, line: line)
    }

    private func wait(_ element: XCUIElement, says text: String, line: UInt = #line) {
        let found = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [found], timeout: 20), .completed, element.exists ? element.label : app.debugDescription, line: line)
    }

    func testAnExamWeekGetsItsStudyPlan() {
        launch(["--mode-preview=exams"])
        XCTAssertFalse(element("today.mode.offer").exists, "Las pruebas son de otros días")
        openTab("Focus", in: app)
        XCTAssertTrue(element("desk.mode.offer").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Tienes 3 pruebas'")).firstMatch.exists, app.debugDescription)
        shot("La pestaña Focus ofrece el plan")
        element("desk.mode.offer.act").tap()
        XCTAssertTrue(element("mode.block").waitForExistence(timeout: 20), app.debugDescription)
        shot("Los ratos para estudiar")
        let start = app.buttons["mode.start"]
        XCTAssertTrue(start.label.contains("agendar"), start.label)
        XCTAssertLessThan(element("mode.block").frame.maxY, start.frame.minY, "Lo que se va a agendar se ve sin bajar")
        let all = start.label
        element("mode.block").tap()
        XCTAssertNotEqual(start.label, all, "Se puede dejar uno fuera")
        start.tap()
        // «Deshacer» se va solo a los 10 segundos: en un equipo lento, mirar antes la pantalla tomaba más que eso.
        XCTAssertTrue(element("nova.undo").waitForExistence(timeout: 20))
        element("nova.undo").tap()
        waitUntilGone(element("desk.mode"))
        XCTAssertTrue(element("desk.mode.offer").waitForExistence(timeout: 20), "Al deshacer vuelve a ofrecerlo: \(app.debugDescription)")
        element("desk.mode.offer.act").tap()
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        start.tap()
        wait(element("desk.mode"), says: "Semana de pruebas")
        XCTAssertFalse(element("desk.mode.offer").exists)
        shot("En semana de pruebas")
    }

    func testAnOfferCanBeTurnedDown() {
        launch(["--mode-preview=exams"])
        openTab("Focus", in: app)
        XCTAssertTrue(element("desk.mode.offer.dismiss").waitForExistence(timeout: 20))
        element("desk.mode.offer.dismiss").tap()
        waitUntilGone(element("desk.mode.offer"))
    }

    func testVacationsFromTodayAndBack() {
        launch(["--mode-preview=vacation"])
        wait(element("today.mode"), says: "Vacaciones")
        XCTAssertFalse(app.staticTexts["Pagar la luz"].exists, "Las tareas esperan en su pestaña")
        XCTAssertFalse(element("today.priority.header").exists)
        shot("Hoy de vacaciones")
        element("today.mode").tap()
        XCTAssertTrue(element("mode.start").waitForExistence(timeout: 20))
        shot("Cambiar o terminar")
        XCTAssertTrue(element("mode.wakeUps").exists, "Tiene un despertador puesto")
        openPage(until: element("mode.end"))
        element("mode.end").tap()
        waitUntilGone(element("today.mode"))
        wait(element("today.mode.offer.line"), says: "Volviste de vacaciones")
        XCTAssertTrue(element("today.priority.header").waitForExistence(timeout: 20), "Las tareas vuelven a Hoy")
        shot("De vuelta")
        openLine("today.mode.offer", in: app)
        shot("De vuelta: planear el día")
        element("today.mode.offer.act").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Tú: Volví de vacaciones'")).firstMatch.waitForExistence(timeout: 20))
    }

    func testTellingFocusInTheConversation() {
        launch([])
        openTab("Focus", in: app)
        let input = app.textViews["nova.input"]
        openKeyboard(in: input); input.typeText("Estoy de vacaciones hasta el domingo")
        app.buttons["nova.send"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'las tareas y las metas esperan'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        shot("Lo cuenta en la conversación")
        app.buttons["nova.back"].tap()
        wait(element("desk.mode"), says: "Vacaciones")
        shot("La portada de vacaciones")
    }

    func testTheSheetIsReadableInDarkAndWithLargeText() {
        for (name, arguments) in [("oscuro", ["--appearance=dark"]), ("letra grande", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])] {
            launch(["--mode-preview=exams"] + arguments)
            openTab("Focus", in: app)
            let act = element("desk.mode.offer.act")
            XCTAssertTrue(act.waitForExistence(timeout: 20))
            shot("Oferta, \(name)")
            // Con letra grande en un iPhone chico, el botón parte detrás de la barra de escribir.
            for _ in 0..<6 where act.frame.maxY > app.textViews["nova.input"].frame.minY - 12 { scroll(app) }
            act.tap()
            XCTAssertTrue(element("mode.start").waitForExistence(timeout: 20))
            shot("Hoja, \(name)")
            openPage(until: element("mode.exams.list"))
            shot("Hoja abajo, \(name)")
            app.terminate()
        }
    }

    /// Hasta que se vea entero arriba de la barra de abajo: en un iPhone chico, si solo se asoma, el toque cae en la barra.
    private func openPage(until element: XCUIElement) {
        let bar = self.element("mode.start")
        for _ in 0..<10 where !element.exists || !element.isHittable || element.frame.maxY > bar.frame.minY - 12 { scroll(app) }
        Thread.sleep(forTimeInterval: 0.6)
    }
}
