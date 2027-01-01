import XCTest

/// «Se me atrasó todo»: verlo desde Hoy o pedirlo conversando, decidir sobre cada cosa, aceptarlo y deshacerlo.
/// En el día de muestra son las 10:00 y lo de las 8:30 sigue sin partir.
final class LateDayUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String] = []) {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--nova-preview-flow", "--nova-preview-delay=0.3", "--home-preview=late"] + arguments
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch
        return button.exists ? button : app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func shot(_ title: String) {
        Thread.sleep(forTimeInterval: 0.7)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func wait(_ id: String, _ line: UInt = #line) { XCTAssertTrue(element(id).waitForExistence(timeout: 30), id + "\n" + app.debugDescription, line: line) }

    private func waitUntilGone(_ id: String, _ line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element(id))
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, id, line: line)
    }

    private func wait(_ id: String, says words: String, _ line: UInt = #line) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.element(id).exists && self.element(id).label.contains(words) }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed, "\(words) no está en «\(element(id).exists ? element(id).label : "nada")»", line: line)
    }

    /// Sube hasta que se vea entero, sobre la barra o el botón de abajo. Con letra grande es alto y se lo puede pasar: ahí
    /// vuelve de a poco.
    private func reach(_ id: String, until bottom: Double = 0.78, _ line: UInt = #line) -> XCUIElement {
        let window = app.windows.firstMatch
        for _ in 0..<12 {
            let row = element(id)
            // La lista se reacomoda al cambiar el modo: la fila puede dejar de existir justo ahora.
            guard let frame = try? row.snapshot().frame, frame.height > 0 else { scroll(app); continue }
            if frame.minY > 90, frame.maxY < app.frame.height * bottom { return row }
            guard frame.minY <= 90 else { scroll(app); continue }
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)),
                                                                                      withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(element(id).exists, id + "\n" + app.debugDescription, line: line)
        return element(id)
    }

    /// Elige en un menú, por su nombre.
    private func pick(_ option: String, in menu: String, _ line: UInt = #line) {
        reach(menu, line).tap()
        let button = app.buttons[option].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), option + "\n" + app.debugDescription, line: line)
        button.tap()
    }

    func testFromTodayToANewDay() {
        launch()
        wait("today.new")
        let offer = reach("today.lateDay", until: 0.72)
        shot("Hoy, atrasado")
        offer.tap()
        wait("late.headline", says: "Así puede quedar tu día")
        wait("late.detail", says: "Muevo 2 más tarde")
        for (title, words) in [("Reunión de equipo", "A su hora"), ("Estudiar historia", "Antes a las"), ("Gimnasio", "Antes a las"), ("Escribir el informe", "Sigue igual")] {
            wait("late.item.\(title)", says: words)
        }
        shot("Cómo queda")

        pick("1 h más tarde", in: "late.pace")
        wait("late.pace", says: "Todo 1 h más tarde")
        wait("late.detail", says: "1 pasa a mañana")
        shot("Todo una hora más tarde")
        XCTAssertTrue(reach("late.item.Leer").label.contains("Era hoy a las"))
        shot("Lo que pasa a mañana")

        for _ in 0..<3 { scroll(app, down: false) }
        pick("Ya la hice", in: "late.options.Estudiar historia")
        pick("Dejarla a su hora", in: "late.options.Gimnasio")
        wait("late.item.Gimnasio", says: "Sigue igual")
        element("late.apply").tap()
        waitUntilGone("late.apply")
        wait("today.undo")
        shot("Hoy, ordenado")
        XCTAssertFalse(element("today.lateDay").exists, "Ya no hay nada atrasado")
        element("today.undo").tap()
        // En un iPhone chico queda más abajo.
        _ = reach("today.lateDay", until: 0.72)
        shot("Hoy, como estaba")
    }

    func testAskingForItWhileTalking() {
        launch()
        let input = app.textViews["capture.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 30))
        openKeyboard(in: input)
        input.typeText("corre todo una hora")
        element("capture.send").tap()
        wait("late.headline", says: "Así puede quedar tu día")
        wait("late.pace", says: "Todo 1 h más tarde")
        shot("Pedido conversando")
        element("late.close").tap()
        waitUntilGone("late.close")
        XCTAssertFalse(element("today.undo").exists, "Cerrarla no cambia nada")
        XCTAssertFalse(element("today.lateDay").exists, "Ya dijo que no: hoy no insiste")

        element("today.new").tap()
        let option = app.buttons["Se me atrasó todo"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 20), app.debugDescription)
        shot("En el botón +")
        option.tap()
        wait("late.pace", says: "Retomo ahora")
    }

    func testInDarkWithLargeText() {
        launch(["--appearance=dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        wait("today.new")
        reach("today.lateDay", until: 0.72).tap()
        wait("late.headline")
        shot("Letra grande, arriba")
        XCTAssertTrue(reach("late.item.Estudiar historia").label.contains("Antes a las"))
        shot("Letra grande, la lista")
        XCTAssertTrue(element("late.apply").isHittable)
        element("late.apply").tap()
        waitUntilGone("late.apply")
        wait("today.undo")
        shot("Letra grande, listo")
        // Con esta letra una línea mide unos cuarenta y cuatro puntos: partido en «Desha-cer» medía el doble.
        XCTAssertLessThan(element("today.undo").frame.height, 70, app.debugDescription)
    }
}
