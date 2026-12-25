import XCTest

/// Un día sin nada en la agenda, como lo vive una persona: ve qué puede avanzar, qué viene y qué pedir.
/// Lo que contesta el servidor es inventado.
final class QuietDayUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String] = []) {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--nova-preview-flow", "--nova-preview-delay=0.3", "--home-preview=free"] + arguments
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
        XCTAssertTrue(element("today.quiet.title").waitForExistence(timeout: 20), app.debugDescription)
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

    /// Baja hasta que algo quede entero sobre la barra de escribir.
    @discardableResult
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        let bottom = app.textViews["capture.input"].frame.minY - 30
        for _ in 0..<6 where !element.exists || element.frame.maxY > bottom { app.swipeUp(velocity: .slow) }
        // Un toque mientras la lista todavía se mueve solo la detiene.
        Thread.sleep(forTimeInterval: 0.8)
        return element
    }

    func testAnIdeaGoesToTheAgendaAndComesBack() {
        launch()
        XCTAssertEqual(element("today.quiet.title").label, "Hoy tienes la agenda libre")
        let decision = element("today.decision")
        XCTAssertTrue(decision.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(decision.label.contains("Renovar el pasaporte"), decision.label)
        XCTAssertTrue(app.staticTexts["Lo que viene"].exists)
        XCTAssertFalse(app.staticTexts["Tomar la vitamina"].exists, "Lo de todos los días no es noticia")
        XCTAssertFalse(app.staticTexts["Lo importante"].exists)
        shot("Un día libre")
        element("today.accept").tap()
        waitUntilGone(element("today.quiet.title"))
        XCTAssertTrue(app.staticTexts["Lo próximo"].waitForExistence(timeout: 20))
        shot("La idea, en la agenda")
        // «Deshacer» se va solo a los pocos segundos.
        element("today.undo").tap()
        XCTAssertTrue(element("today.quiet.title").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(decision.waitForExistence(timeout: 20), "Vuelve a su lugar, con la misma tarjeta")
        XCTAssertFalse(element("hilante.initiative").exists)
        shot("De vuelta al día libre")
    }

    func testAnotherTimeAndNotNow() {
        launch()
        XCTAssertTrue(element("today.otherTime").waitForExistence(timeout: 20))
        element("today.otherTime").tap()
        XCTAssertTrue(app.navigationBars["Otra hora"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Otra hora para la idea")
        app.buttons["Cancelar"].firstMatch.tap()
        XCTAssertTrue(element("today.dismiss").waitForExistence(timeout: 20))
        element("today.dismiss").tap()
        let next = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Ordenar las fotos'"), object: element("today.decision"))
        XCTAssertEqual(XCTWaiter.wait(for: [next], timeout: 20), .completed, "Ofrece otra cosa: \(app.debugDescription)")
    }

    func testAskingForSomethingToDoBecomesAnErrand() {
        launch()
        let outing = element("nova.starter.outing")
        reveal(outing)
        shot("Lo que viene y lo que puede pedir")
        outing.tap()
        let field = element("errand.field")
        XCTAssertTrue(field.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue((field.value as? String)?.contains("en Valparaíso") == true, "\(String(describing: field.value))")
        let send = app.buttons["errand.send"]
        XCTAssertTrue(send.isEnabled, "Con la ciudad, ya está dicho todo")
        shot("El encargo, listo para mandar")
        send.tap()
        let accept = app.buttons["Aceptar y continuar"]
        if accept.waitForExistence(timeout: 2) { accept.tap() }
        XCTAssertTrue(element("errand.title").waitForExistence(timeout: 20), "Se ve dónde quedó: \(app.debugDescription)")
        shot("El encargo, en la pestaña Focus")
    }

    func testWhatComesOpensItsDay() {
        launch()
        let dentist = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'today.coming.' AND label CONTAINS 'Dentista'")).firstMatch
        reveal(dentist).tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'event.edit.' AND label CONTAINS 'Dentista'")).firstMatch
            .waitForExistence(timeout: 20), app.debugDescription)
    }

    func testItReadsWellInDarkAndWithLargeText() {
        for (name, arguments) in [("oscuro", ["--appearance=dark"]), ("letra grande", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])] {
            app.terminate()
            launch(arguments)
            shot("Un día libre, \(name)")
            reveal(element("nova.starter.outing"))
            shot("Más abajo, \(name)")
        }
    }
}
