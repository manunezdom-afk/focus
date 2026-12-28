import XCTest

/// Lo que se repite: ponerlo en la hoja, verlo meses después, y cambiar o borrar uno solo o todos los que siguen.
final class RepeatUITests: FocusUITestCase {
    private let app = XCUIApplication()
    private let title = "Regar las plantas"

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String] = []) {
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

    private func waitUntilGone(_ element: XCUIElement, _ line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, app.debugDescription, line: line)
    }

    /// El botón que se lee así, en un menú o en una pregunta.
    private func tap(_ label: String, _ line: UInt = #line) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), label + "\n" + app.debugDescription, line: line)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, label, line: line)
        button.tap()
    }

    /// Una fila de la hoja, subiéndola hasta que se vea.
    private func row(_ id: String, _ line: UInt = #line) -> XCUIElement {
        let window = app.windows.firstMatch
        for _ in 0..<6 {
            // Al cerrarse el teclado la hoja se encoge y la fila puede dejar de existir justo ahora.
            if let frame = try? element(id).snapshot().frame, frame.minY > 90, frame.maxY < app.frame.height * 0.94 { return element(id) }
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42)), withVelocity: .default, thenHoldForDuration: 0.15)
        }
        XCTAssertTrue(element(id).exists, id + "\n" + app.debugDescription, line: line)
        return element(id)
    }

    /// El interruptor mismo, no el medio de su fila.
    private func flip(_ id: String, _ line: UInt = #line) {
        let toggle = row(id, line)
        let before = toggle.value as? String
        tapSwitch(toggle)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in toggle.value as? String != before }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 15), .completed, id, line: line)
    }

    private func openDay(_ days: Int) { openDay(days, in: app) }

    private var card: XCUIElement { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'event.edit.' AND label CONTAINS %@", title)).firstMatch }
    private var options: XCUIElement { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'event.options.'")).firstMatch }

    /// «Deshacer» dura diez segundos: se toca apenas sale.
    private func undo(_ line: UInt = #line) {
        let button = app.buttons["agenda.undo"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), app.debugDescription, line: line)
        button.tap()
    }

    /// Mañana a las 9, todos los días.
    private func createDaily() {
        openTab("Agenda", in: app)
        wait("event.new")
        openDay(1)
        element("event.new").tap()
        wait("event.title")
        element("event.title").tap()
        element("event.title").typeText(title + "\n")
        row("event.repeat").tap()
        tap("Todos los días")
        XCTAssertTrue(element("event.repeat.note").waitForExistence(timeout: 15), app.debugDescription)
    }

    private func save() {
        element("event.save").tap()
        waitUntilGone(element("event.save"))
    }

    func testItGoesOnForMonths() {
        launch()
        createDaily()
        shot("Todos los días, sin término")
        flip("event.repeat.ends")
        _ = row("event.repeat.until")
        shot("Con un último día")
        XCTAssertFalse(element("event.repeat.note").exists)
        flip("event.repeat.ends")
        save()
        XCTAssertTrue(app.staticTexts["«\(title)» queda todos los días"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        shot("En la agenda")
        // La tira de la semana llega hasta 11 días.
        for days in [2, 9, 11] {
            openDay(days)
            XCTAssertTrue(card.waitForExistence(timeout: 20), "En \(days) días")
        }
        // Lo que antes se acababa a las dos semanas está también en tres meses.
        app.buttons["Mes"].firstMatch.tap()
        for _ in 0..<3 {
            element("agenda.nextMonth").tap()
            Thread.sleep(forTimeInterval: 0.4)
        }
        let day = app.buttons.matching(NSPredicate(format: "label CONTAINS ' 15 de '")).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertEqual(day.value as? String, "1 evento")
        shot("Tres meses después")
        day.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 20))

        // Al abrir la app otra vez sigue ahí.
        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        openTab("Agenda", in: app)
        openDay(11)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        wait("event.title")
        let repeats = row("event.repeat")
        XCTAssertTrue(repeats.label.contains("Todos los días") || (repeats.value as? String)?.contains("Todos los días") == true, repeats.debugDescription)
    }

    func testAChangeIsForOneDayOrForAllThatFollow() {
        launch()
        createDaily()
        save()
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(card.label.contains("1 h"), card.label)

        func removeTheEnd(_ answer: String) {
            card.tap()
            wait("event.title")
            flip("event.hasEndTime")
            element("event.save").tap()
            XCTAssertTrue(app.alerts.buttons["Solo este día"].waitForExistence(timeout: 20), app.debugDescription)
            XCTAssertTrue(app.alerts.buttons["Cancelar"].exists, "Siempre se puede volver atrás")
            shot("¿Solo este día? \(answer)")
            tap(answer)
            waitUntilGone(element("event.save"))
            XCTAssertTrue(card.waitForExistence(timeout: 20))
        }
        removeTheEnd("Solo este día")
        XCTAssertFalse(card.label.contains("1 h"), card.label)
        openDay(2)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(card.label.contains("1 h"), "Los demás siguen igual: \(card.label)")

        openDay(3)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        removeTheEnd("Este y los que siguen")
        undo()
        openDay(6)
        let back = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS '1 h'"), object: card)
        XCTAssertEqual(XCTWaiter.wait(for: [back], timeout: 20), .completed, "«Deshacer» los devuelve: \(card.label)")

        openDay(3)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        removeTheEnd("Este y los que siguen")
        openDay(6)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertFalse(card.label.contains("1 h"), card.label)
        openDay(2)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(card.label.contains("1 h"), "El de antes sigue igual: \(card.label)")
    }

    /// Focus ofrece avisar antes de la clase de todos los días: un «sí» vale para todas.
    func testAnEarlierAlertIsAskedOnceForAll() {
        launch(["--home-preview=daily"])
        let offer = app.buttons["today.proposal.line"]
        XCTAssertTrue(offer.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(offer.label.contains("Avisarte siempre 30 min antes de «Clase de yoga»"), offer.label)
        shot("La pregunta en Hoy, en una línea")
        openLine("today.proposal", in: app)
        let asked = app.descendants(matching: .any).matching(identifier: "today.decision").firstMatch
        // Con el reloj del iPhone, de 24 o de 12 horas.
        XCTAssertTrue(asked.label.contains("Hoy a las 19:00") || asked.label.contains("Hoy a las 7:00"), asked.label)
        XCTAssertTrue(asked.label.contains("Se repite: te avisaría siempre 30 minutos antes."), asked.label)
        XCTAssertTrue(app.buttons["today.accept"].exists)
        shot("La pregunta en Hoy")
        openTab("Focus", in: app)
        XCTAssertTrue(app.staticTexts["Se repite: te avisaría siempre 30 minutos antes."].waitForExistence(timeout: 20), app.debugDescription)
        shot("La pregunta en Focus")
        // En un iPhone chico el botón queda detrás de la barra de escribir.
        let yes = app.buttons["desk.accept"].firstMatch, bar = app.textViews["nova.input"].firstMatch
        for _ in 0..<4 where yes.frame.maxY > bar.frame.minY - 16 { scroll(app); Thread.sleep(forTimeInterval: 0.6) }
        tap("Avisarme siempre")
        XCTAssertTrue(app.staticTexts["Aviso puesto para «Clase de yoga»"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Aviso puesto")
        openTab("Agenda", in: app)
        wait("event.new")
        for days in [1, 9] {
            openDay(days)
            let class_ = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'event.edit.' AND label CONTAINS 'Clase de yoga'")).firstMatch
            XCTAssertTrue(class_.waitForExistence(timeout: 20), app.debugDescription)
            XCTAssertTrue(class_.label.contains("30 minutos antes"), "En \(days) días: \(class_.label)")
        }
        shot("Otro día, con su aviso")
    }

    func testDeleteOneDayOrAllThatFollow() {
        launch()
        createDaily()
        save()
        openDay(2)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        options.tap()
        tap("Eliminar")
        XCTAssertTrue(app.staticTexts["«\(title)» se repite todos los días"].waitForExistence(timeout: 20), app.debugDescription)
        shot("¿Cuáles borro?")
        tap("Eliminar solo este día")
        waitUntilGone(card)
        openDay(3)
        XCTAssertTrue(card.waitForExistence(timeout: 20), "Los demás siguen")

        openDay(4)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        options.tap()
        tap("Eliminar")
        tap("Eliminar este y los que siguen")
        undo()
        XCTAssertTrue(card.waitForExistence(timeout: 20), "«Deshacer» la devuelve")
        openDay(10)
        XCTAssertTrue(card.waitForExistence(timeout: 20), "«Deshacer» devuelve también las que siguen")

        openDay(4)
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        options.tap()
        tap("Eliminar")
        tap("Eliminar este y los que siguen")
        waitUntilGone(card)
        openDay(10)
        XCTAssertTrue(app.staticTexts["Día libre"].waitForExistence(timeout: 20))
        openDay(3)
        XCTAssertTrue(card.waitForExistence(timeout: 20), "Los de antes se quedan")
    }

    /// Con letra grande y en oscuro, en Hoy: se desliza, pregunta y se va.
    func testFromTodayInDarkWithLargeText() throws {
        let hour = Calendar.current.component(.hour, from: Date())
        try XCTSkipIf(hour >= 23, "Lo que se crea ahora caería mañana")
        launch(["--appearance=dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"])
        openTab("Agenda", in: app)
        wait("event.new")
        element("event.new").tap()
        wait("event.title")
        element("event.title").tap()
        element("event.title").typeText(title + "\n")
        row("event.repeat").tap()
        tap("Todos los días")
        _ = row("event.repeat.note")
        shot("Hoja oscura, letra grande")
        save()
        openTab("Hoy", in: app)
        let today = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'today.event.'")).firstMatch
        for _ in 0..<4 where !(today.exists && today.frame.maxY < app.frame.height * 0.62) { scroll(app) }
        shot("Hoy, algo de todos los días")
        // A lo ancho de la fila: lo primero que se llama así es su dibujo.
        let height = today.frame.midY / app.frame.height, window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: height))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: height)), withVelocity: .default, thenHoldForDuration: 0.1)
        tap("Eliminar")
        shot("Hoy, ¿cuáles borro?")
        tap("Eliminar este y los que siguen")
        waitUntilGone(today)
        XCTAssertTrue(element("today.undo").waitForExistence(timeout: 20), app.debugDescription)
    }
}
