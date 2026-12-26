import XCTest

/// La sesión de foco: empezarla, detenerla, verla en Hoy, terminarla y pedirla conversando.
final class SessionUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String]) {
        app.launchArguments = ["--ui-testing", "--reset-fixture"] + arguments
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch
        return button.exists ? button : app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func wait(_ id: String, _ line: UInt = #line) { XCTAssertTrue(element(id).waitForExistence(timeout: 30), id + "\n" + app.debugDescription, line: line) }

    private func waitForLabel(_ id: String, _ label: String, _ line: UInt = #line) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: element(id))
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, element(id).label, line: line)
    }

    private func waitUntilGone(_ id: String, _ line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element(id))
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, id, line: line)
    }

    /// Mover la hoja partiendo sobre el interruptor no lo cambia; un toque sí. En iOS 18 también lo cambiaba.
    func testSlidingOverTheBreaksDoesNotChangeThem() {
        launch(["--home-preview=one"])
        wait("today.new")
        element("today.new").tap()
        app.buttons["Sesión de foco"].firstMatch.tap()
        wait("session.start")
        element("session.length.45").tap()
        let rests = app.switches["session.rests"].firstMatch
        XCTAssertTrue(rests.waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        let before = rests.value as? String, knob = rests.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        for distance in [-120.0, 90] {
            // Se mueve apenas toca, como quien desliza: con el dedo quieto un momento, iOS 17 ya se lo da al interruptor.
            knob.press(forDuration: 0, thenDragTo: knob.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .default, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 1.2)
            XCTAssertEqual(rests.value as? String, before, "Deslizar cambió los descansos")
        }
        rests.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", before ?? ""), object: rests)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed, "Un toque sí los cambia")
    }

    func testStartItFromTodayPauseItAndEndIt() {
        launch(["--home-preview=one"])
        wait("today.new")
        element("today.new").tap()
        app.buttons["Sesión de foco"].firstMatch.tap()
        wait("session.start")
        shot("Empezar")
        let title = element("session.title")
        title.tap()
        title.typeText("estudiar física\n")
        element("session.length.60").tap()
        XCTAssertEqual(element("session.minutes").value as? String, "1 hora")
        element("session.more").tap()
        XCTAssertEqual(element("session.minutes").value as? String, "1 hora y 5 minutos")
        element("session.length.25").tap()
        XCTAssertFalse(element("session.rests").waitForExistence(timeout: 2), "25 minutos van de una vez")
        element("session.length.45").tap()
        wait("session.rests")
        shot("Empezar, lista")
        element("session.start").tap()
        wait("session.clock")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(element("session.name").label, "Estudiar física")
        shot("Andando")
        element("session.toggle").tap()
        waitForLabel("session.toggle", "Seguir")
        shot("Detenida")
        element("session.toggle").tap()
        waitForLabel("session.toggle", "Pausar")

        // Bajar la hoja no la detiene.
        element("session.close").tap()
        wait("today.session")
        Thread.sleep(forTimeInterval: 0.8)
        shot("En Hoy")
        XCTAssertFalse(app.staticTexts["Ahora"].exists && app.staticTexts.matching(NSPredicate(format: "label == 'Estudiar física'")).count > 1, "No se repite abajo")
        element("today.session.toggle").tap()
        waitForLabel("today.session.toggle", "Seguir")
        element("today.session").tap()
        wait("session.finish")
        element("session.finish").tap()
        wait("session.short")
        shot("Corta")
        XCTAssertEqual(element("session.again").label, "Seguir donde quedé")
        element("session.done").tap()
        waitUntilGone("today.session")
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 20))
    }

    func testAFinishedOneCountsForTheGoal() {
        launch(["--session-preview=done"])
        wait("today.session")
        XCTAssertTrue(element("today.session").label.contains("45 minutos · Estudiar matemáticas"), element("today.session").label)
        XCTAssertTrue(element("today.quiet.title").exists, "Debajo queda lo de siempre")
        shot("En Hoy, terminada")
        element("today.session").tap()
        wait("session.goal")
        XCTAssertTrue(element("session.goal").label.contains("Llevas 1 de 3 esta semana."), element("session.goal").label)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Terminó")
        element("session.again").tap()
        wait("session.clock")
        XCTAssertEqual(element("session.toggle").label, "Pausar")
        element("session.finish").tap()
        wait("session.done")
        element("session.done").tap()
        waitUntilGone("today.session")
    }

    func testAskForItInTheBar() {
        launch(["--home-preview=one", "--nova-preview-flow", "--nova-preview-delay=0.3"])
        let input = app.textViews["capture.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 30))
        func say(_ text: String) {
            input.tap()
            input.typeText(text)
            element("capture.send").tap()
        }
        say("Voy a estudiar 45 minutos")
        wait("today.session")
        Thread.sleep(forTimeInterval: 1.5)
        shot("Pedida en la barra")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Empezaron tus 45 minutos'")).firstMatch.exists, app.debugDescription)
        say("pausa")
        waitForLabel("today.session.toggle", "Seguir")
        openTab("Focus", in: app)
        wait("today.session")
        shot("En la pestaña Focus")
    }

    func testFromATask() {
        launch(["--home-preview=three"])
        openTab("Tareas", in: app)
        let row = app.staticTexts["Revisar el presupuesto"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        // En un iPhone chico queda debajo de la barra, y el toque caería en ella.
        for _ in 0..<3 where row.frame.maxY > app.frame.height * 0.62 { scroll(app) }
        row.swipeRight()
        let focus = app.buttons["Concentrarme"].firstMatch
        if focus.waitForExistence(timeout: 5) { focus.tap() }
        wait("session.start")
        XCTAssertEqual(element("session.title").value as? String, "Revisar el presupuesto")
        element("session.start").tap()
        wait("session.clock")
        element("session.finish").tap()
        wait("session.task")
        element("session.task").tap()
        waitForLabel("session.task", "Tarea hecha")
        shot("De una tarea")
        element("session.done").tap()
        XCTAssertFalse(row.waitForExistence(timeout: 3), "Quedó entre las completadas")
    }

    /// Con letra muy grande y de noche: nada queda cortado ni tapado.
    func testLargeTextAndDark() {
        for (name, arguments) in [("empezar", ["--home-preview=free", "--ask-preview=session"]), ("andando", ["--session-preview=running"]), ("descanso", ["--session-preview=rest"]), ("terminó", ["--session-preview=done"])] {
            launch(["--appearance=dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] + arguments)
            if name == "empezar" { wait("session.start") } else {
                wait("today.session")
                shot("Grande: \(name) en Hoy")
                element("today.session").tap()
                wait(name == "terminó" ? "session.done" : "session.toggle")
            }
            Thread.sleep(forTimeInterval: 1)
            shot("Grande: \(name)")
            app.terminate()
        }
    }
}
