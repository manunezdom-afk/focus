import XCTest

/// «Armar mi día»: verlo en la pestaña Focus o en Hoy, ajustar cada cosa, dejarlo así de un toque, deshacerlo y pedirlo conversando.
/// En el día de muestra son las 10:00, con una reunión a las 11:00, almuerzo a las 13:00 y clase a las 18:00.
final class DayPlanUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String] = []) {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--nova-preview-flow", "--nova-preview-delay=0.3", "--home-preview=plan"] + arguments
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }

    private func element(_ id: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch
        return button.exists ? button : app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func shot(_ title: String) {
        Thread.sleep(forTimeInterval: 0.8)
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

    /// Toca y espera lo que abre. Recién abierta la app, y con el Mac ocupado, el simulador se come un toque de vez en cuando.
    private func tap(_ id: String, opens next: String, _ line: UInt = #line) {
        wait(id, line)
        for _ in 0..<3 where !element(next).exists {
            if element(id).exists, element(id).isHittable { element(id).tap() }
            if element(next).waitForExistence(timeout: 10) { return }
        }
        wait(next, line)
    }

    /// Sube, o baja si se pasó, hasta que se vea entero sobre lo que haya abajo. Lo último de la lista no sube más: ahí se queda.
    private func reach(_ id: String, until bottom: Double = 0.78, _ line: UInt = #line) -> XCUIElement {
        let window = app.windows.firstMatch
        var last = CGRect.zero
        for _ in 0..<16 {
            // La lista se reacomoda con cada cambio: la fila puede dejar de existir justo ahora.
            guard let frame = try? element(id).snapshot().frame, frame.height > 0 else { scroll(app); continue }
            if frame.minY > 100, frame.maxY < app.frame.height * bottom || abs(frame.minY - last.minY) < 1 { return element(id) }
            last = frame
            guard frame.minY <= 100 else { scroll(app); continue }
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)),
                                                                                      withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(element(id).exists, id + "\n" + app.debugDescription, line: line)
        return element(id)
    }

    /// Elige en el menú de una fila, por su nombre. Con dos, la segunda está dentro de la primera.
    private func pick(_ options: String..., in menu: String, _ line: UInt = #line) {
        reach(menu, line).tap()
        for option in options {
            let button = app.buttons[option].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20), option + "\n" + app.debugDescription, line: line)
            button.tap()
        }
    }

    func testFromTheFocusTabToADayInItsPlace() {
        launch()
        openTab("Focus", in: app)
        wait("desk.plan.title", says: "Te armé el día")
        XCTAssertTrue(element("desk.plan.title").label.contains("5 cosas"), element("desk.plan.title").label)
        shot("La tarjeta en Focus")
        assertTheDeskFits(in: app)
        tap("desk.adjust", opens: "plan.headline")

        wait("plan.headline", says: "Así puede quedar tu día")
        for title in ["Reunión de equipo", "Almuerzo con Diego", "Clase de inglés"] { XCTAssertTrue(element("plan.fixed.\(title)").exists, title) }
        for title in ["Escribir el informe", "Llamar al banco", "Comprar pan", "Pagar la luz", "Preparar la presentación"] { XCTAssertTrue(element("plan.item.\(title)").exists, title) }
        XCTAssertTrue(element("plan.item.Pagar la luz").label.contains("Quedó de ayer"), element("plan.item.Pagar la luz").label)
        shot("Cómo queda")
        // Lo que depende de otra persona espera su hora.
        XCTAssertTrue(reach("plan.aside.Peluquería").label.contains("Tú sabes a qué hora"))
        shot("Lo que falta decidir")

        for _ in 0..<3 { scroll(app, down: false) }
        pick("Hoy no", in: "plan.options.Comprar pan")
        waitUntilGone("plan.item.Comprar pan")
        pick("Cuánto toma", "2 h", in: "plan.options.Escribir el informe")
        wait("plan.item.Escribir el informe", says: "2 h")
        pick("Ya la hice", in: "plan.options.Llamar al banco")
        waitUntilGone("plan.item.Llamar al banco")
        XCTAssertTrue(reach("plan.aside.Comprar pan").exists)
        shot("Ajustado")
        reach("plan.add.Comprar pan").tap()
        for _ in 0..<3 { scroll(app, down: false) }
        wait("plan.item.Comprar pan")

        element("plan.apply").tap()
        waitUntilGone("plan.apply")
        wait("nova.undo")
        XCTAssertFalse(element("desk.plan").exists, "Ya está armado")
        shot("Focus, con el día armado")
        element("nova.undo").tap()
        wait("desk.plan.title", says: "5 cosas")
    }

    /// Elegir la hora de lo que faltaba, y mirar mañana y la semana sin perder lo ajustado.
    func testChoosingAnHourAndLookingAtOtherDays() {
        launch()
        openTab("Focus", in: app)
        tap("desk.adjust", opens: "plan.headline")
        XCTAssertTrue(reach("plan.place.Peluquería").exists)
        tap("plan.place.Peluquería", opens: "desk.slot")
        shot("Elegir hora")
        tap("desk.slot", opens: "plan.item.Peluquería")
        waitUntilGone("plan.aside.Peluquería")
        for _ in 0..<4 { scroll(app, down: false) }

        app.segmentedControls.buttons["Mañana"].tap()
        wait("plan.item.Preparar la presentación")
        XCTAssertTrue(element("plan.fixed.Dentista").exists)
        shot("Mañana")
        app.segmentedControls.buttons["Semana"].tap()
        wait("plan.headline", says: "semana")
        shot("La semana")
        app.segmentedControls.buttons["Hoy"].tap()
        XCTAssertTrue(reach("plan.item.Peluquería").exists, "Lo que ajustó sigue ahí")
        for _ in 0..<4 { scroll(app, down: false) }
        element("plan.close").tap()
        waitUntilGone("plan.apply")
        XCTAssertFalse(element("nova.undo").exists, "Cerrarla no cambia nada")
        XCTAssertTrue(element("desk.plan").exists)
    }

    func testFromTodayAndAskingForIt() {
        launch(["--notices-stay"])
        openLine("today.plan", in: app)
        shot("La oferta en Hoy")
        reach("today.accept", until: 0.72).tap()
        wait("today.undo")
        XCTAssertFalse(element("today.plan").exists)
        shot("Hoy, con el día armado")
        element("today.undo").tap()
        wait("today.plan")

        let input = app.textViews["capture.input"]
        openKeyboard(in: input); input.typeText("organízame el día")
        element("capture.send").tap()
        wait("plan.headline", says: "Así puede quedar tu día")
        XCTAssertTrue(element("plan.item.Pagar la luz").exists)
        element("plan.close").tap()
        waitUntilGone("plan.close")
        XCTAssertFalse(element("today.undo").exists, "Cerrarla no cambia nada")
        XCTAssertNotEqual(input.value(forKey: "hasKeyboardFocus") as? Bool, true, "Ya había enviado lo que escribía: el teclado no vuelve solo")

        element("today.new").tap()
        let option = app.buttons["Armar mi día"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 20), app.debugDescription)
        shot("En el botón +")
        option.tap()
        wait("plan.headline")
        element("plan.close").tap()
        waitUntilGone("plan.close")

        reach("today.dismiss", until: 0.72).tap()
        wait("today.undo")
        XCTAssertFalse(element("today.plan").exists, "Dijo que no: hoy no vuelve")
        shot("Hoy, sin la oferta")
    }

    /// Escrito por Focus en la conversación, con las mismas salidas. De noche es el día de mañana.
    func testInTheConversationAtNight() {
        launch(["--hilante-initiative", "--home-hour=20"])
        openConversation(in: app)
        wait("hilante.initiative")
        XCTAssertTrue(element("hilante.initiative.accept").exists && element("hilante.initiative.adjust").exists, app.debugDescription)
        shot("En la conversación")
        element("hilante.initiative.adjust").tap()
        wait("plan.headline", says: "mañana")
        element("plan.close").tap()
        waitUntilGone("plan.close")
        element("hilante.initiative.accept").tap()
        wait("nova.undo")
        waitUntilGone("hilante.initiative.accept")
        shot("Aceptado conversando")
    }

    func testInDarkWithLargeText() {
        launch(["--appearance=dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        openTab("Focus", in: app)
        wait("desk.plan")
        shot("Letra grande, la tarjeta")
        reach("desk.adjust", until: 0.74).tap()
        wait("plan.headline")
        shot("Letra grande, arriba")
        XCTAssertTrue(reach("plan.item.Escribir el informe").exists)
        shot("Letra grande, la lista")
        XCTAssertTrue(reach("plan.place.Peluquería").isHittable)
        shot("Letra grande, por decidir")
        XCTAssertTrue(element("plan.apply").isHittable)
        element("plan.apply").tap()
        waitUntilGone("plan.apply")
        wait("nova.undo")
        shot("Letra grande, listo")
    }
}
