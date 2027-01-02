import XCTest

/// Focus Plus de punta a punta, con un App Store y un servidor de mentira: qué trae, comprarlo, lo que puede salir mal y lo que pasa cuando
/// se acaban los mensajes del día. Aquí no se cobra nada ni se sale a internet.
final class PlusUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func wait(_ element: XCUIElement, says text: String, line: UInt = #line) {
        let found = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [found], timeout: 20), .completed, element.exists ? element.label : app.debugDescription, line: line)
    }

    private func reach(_ element: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 20), app.debugDescription, line: line)
        for _ in 0..<6 where !element.isHittable || element.frame.maxY > app.windows.firstMatch.frame.maxY - 20 { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable, app.debugDescription, line: line)
    }

    private func launch(_ arguments: [String]) {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=one"] + arguments
        app.launch()
    }

    private func openPage(_ mode: String, line: UInt = #line) {
        launch(["--plus-preview=\(mode)", "--settings-preview=plus"])
        XCTAssertTrue(element("plus.messages").waitForExistence(timeout: 30), app.debugDescription, line: line)
    }

    /// Mientras no esté en venta, la app no lo nombra en ninguna parte.
    func testNobodySeesItBeforeItIsOnSale() {
        launch(["--settings-preview"])
        XCTAssertTrue(element("settings.account").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(element("settings.plus").exists)
        launch(["--hilante-preview=limit"])
        openConversation(in: app)
        XCTAssertTrue(element("nova.limit.save").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(element("nova.plus").exists)
    }

    /// Ajustes › Focus Plus: lo que trae, lo que cuesta y la compra.
    func testSeeingItAndBuyingIt() {
        launch(["--plus-preview=offer", "--settings-preview"])
        let row = element("settings.plus")
        reach(row)
        row.tap()
        // Pasa solo de lo gratis a lo que trae Plus, y con un toque se vuelve.
        wait(element("plus.messages"), says: "50 mensajes al día"); wait(element("plus.errands"), says: "30 encargos al mes")
        element("plus.free").tap()
        wait(element("plus.messages"), says: "10 mensajes al día"); wait(element("plus.errands"), says: "3 encargos al mes")
        element("plus.paid").tap()
        wait(element("plus.messages"), says: "50 mensajes al día")
        // El año viene elegido, con lo que se cobra a la vista.
        let year = element("plus.year"), month = element("plus.month"), buy = app.buttons["plus.buy"], terms = app.staticTexts["plus.terms"]
        reach(buy)
        XCTAssertTrue(year.isSelected); XCTAssertFalse(month.isSelected)
        XCTAssertTrue(year.label.contains("$34.990"), year.label)
        wait(terms, says: "$34.990 al año")
        month.tap()
        wait(terms, says: "$4.990 al mes")
        XCTAssertTrue(month.isSelected)
        XCTAssertEqual(buy.label, "Probar 7 días gratis")
        shot("Antes de comprar")
        buy.tap()
        XCTAssertTrue(element("plus.active").waitForExistence(timeout: 20), app.debugDescription)
        wait(app.staticTexts["plus.standing"], says: "días gratis")
        XCTAssertTrue(app.buttons["plus.manage"].exists)
        XCTAssertFalse(buy.exists)
        shot("Recién comprado")
    }

    func testWhatCanGoWrongIsSaidPlainly() {
        openPage("waiting")
        reach(app.buttons["plus.buy"])
        app.buttons["plus.buy"].tap()
        let waiting = app.alerts["Falta que la aprueben"]
        XCTAssertTrue(waiting.waitForExistence(timeout: 20), app.debugDescription)
        waiting.buttons["Entendido"].tap()
        XCTAssertFalse(element("plus.active").exists)
        reach(app.buttons["plus.restore"])
        app.buttons["plus.restore"].tap()
        let nothing = app.alerts["No encontré una suscripción"]
        XCTAssertTrue(nothing.waitForExistence(timeout: 20), app.debugDescription)
        nothing.buttons["Entendido"].tap()
    }

    /// Se acabaron los mensajes: dice cuándo vuelven, ofrece Plus y, al tenerlo, lo que había escrito sale solo.
    func testRunningOutOfMessages() {
        launch(["--plus-preview=offer", "--hilante-preview=limit"])
        openConversation(in: app)
        let card = element("nova.limit")
        XCTAssertTrue(card.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Se acabaron tus mensajes de hoy"].exists, app.debugDescription)
        let more = app.buttons["nova.plus"]
        XCTAssertTrue(more.waitForExistence(timeout: 20), app.debugDescription)
        more.tap()
        XCTAssertTrue(app.navigationBars["Focus Plus"].waitForExistence(timeout: 20), app.debugDescription)
        reach(app.buttons["plus.buy"])
        app.buttons["plus.buy"].tap()
        let done = app.buttons["plus.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 20), app.debugDescription)
        reach(done)
        done.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: card)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, app.debugDescription)
    }

    /// Sin Plus a la vista queda lo que sirve: anotarlo.
    func testWhatYouWroteBecomesATask() {
        launch(["--hilante-preview=limit"])
        openConversation(in: app)
        let save = app.buttons["nova.limit.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 30), app.debugDescription)
        save.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element("nova.limit"))
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, app.debugDescription)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'lo dejé en Tareas'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        let field = app.textViews["nova.input"]
        XCTAssertTrue(field.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertNotEqual(field.value as? String, "Dentista el jueves a las 11", "También se va de su campo")
    }
}
