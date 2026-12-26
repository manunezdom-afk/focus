import XCTest

final class HomePriorityUITests: FocusUITestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset-fixture"]
        app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 15))
    }

    func testHomeDoesNotPromoteAnUnscheduledSomedayTaskAndPersistsTheDecision() {
        openTab("Tareas")
        element("task.new").tap()
        let title = element("task.title")
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        title.tap()
        title.typeText("Leer cuando tenga tiempo")
        element("task.save").tap()
        openTab("Hoy")

        XCTAssertTrue(element("today.priority.empty").waitForExistence(timeout: 20))
        XCTAssertEqual(priorityRows.count, 0)
        attachScreenshot("Home sin prioridades artificiales")

        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        XCTAssertTrue(element("today.priority.empty").waitForExistence(timeout: 20))
    }

    func testHomeShowsOnlyThreePrioritiesAndReplenishesAfterCompletion() {
        openTab("Tareas")
        for title in ["Cerrar presupuesto", "Enviar propuesta", "Llamar al proveedor", "Revisar contrato"] {
            createHighPriorityTask(title)
        }

        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        XCTAssertTrue(priorityRows.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(priorityRows.count, 3)
        XCTAssertTrue(app.buttons["Ver las demás tareas"].exists)
        attachScreenshot("Home con tres prioridades")

        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "today.complete.")).firstMatch.tap()
        // El círculo se llena y recién ahí la tarea se va y entra la cuarta.
        let more = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["Ver las demás tareas"])
        XCTAssertEqual(XCTWaiter.wait(for: [more], timeout: 10), .completed)
        XCTAssertEqual(priorityRows.count, 3)
    }

    /// Lo que empezó hace rato y no tiene hora de término no tapa lo que viene en tres minutos.
    func testWhatComesNextTakesThePlaceOfWhatAlreadyStarted() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=handoff"]
        app.launch()
        let next = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Jugar fútbol QA'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 30))
        attachScreenshot("Lo que sigue, arriba")
        XCTAssertTrue(app.staticTexts["Lo próximo"].exists)
        XCTAssertFalse(app.staticTexts["Ahora"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Estudiar matemáticas QA'")).firstMatch.exists)
    }

    /// Como en la app de verdad: con la hora real y los consejos encendidos. En iOS 18.6, Hoy se
    /// redibujaba sin fin al guardar algo o cambiar de pestaña, y Focus no respondía más.
    func testFocusKeepsRespondingWithTheRealClockAndAdvice() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--hilante-initiative"]
        app.launch()
        openTab("Tareas")
        createHighPriorityTask("Cerrar presupuesto")
        // La hoja de la tarea todavía se está yendo: el primer toque caía en nada.
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: app.tabBars.buttons["Hoy"])
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed)
        for round in 1...4 {
            for tab in ["Hoy", "Focus", "Agenda", "Tareas"] {
                app.tabBars.buttons[tab].tap()
                XCTAssertTrue(app.tabBars.buttons[tab].isSelected, "vuelta \(round), \(tab)")
            }
        }
        createHighPriorityTask("Enviar propuesta")
        openTab("Hoy")
        XCTAssertTrue(priorityRows.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(priorityRows.count, 2)
        attachScreenshot("Hoy después de cambiar de pestaña")
    }

    /// Cada actividad lleva su dibujo en Hoy, en Agenda, en Tareas y al editar.
    func testEachActivityHasItsOwnDrawing() throws {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=drawings"]
        app.launch()
        let meeting = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Reunión de equipo"))
        for tab in ["Hoy", "Agenda"] {
            openTab(tab)
            let first = meeting.firstMatch
            XCTAssertTrue(first.waitForExistence(timeout: 30))
            attachScreenshot("Dibujos en \(tab)")
            app.swipeUp()
            attachScreenshot("Más dibujos en \(tab)")
            app.swipeDown()
        }
        openTab("Tareas")
        attachScreenshot("Dibujos en Tareas")
        openTab("Hoy")
        meeting.firstMatch.tap()
        XCTAssertTrue(element("event.title").waitForExistence(timeout: 20))
        attachScreenshot("Dibujo al editar")
    }

    /// Con letra grande el dibujo no le quita el espacio al nombre ni se sale de la pantalla.
    func testTheDrawingsMakeRoomForLargeText() {
        for size in ["XL", "AccessibilityXL"] {
            app.terminate()
            app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=drawings",
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
            app.launch()
            for tab in ["Hoy", "Agenda"] {
                openTab(tab)
                let meeting = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Reunión de equipo")).firstMatch
                XCTAssertTrue(meeting.waitForExistence(timeout: 30))
                attachScreenshot("\(tab) con letra \(size)")
                for _ in 0..<2 { app.swipeUp() }
                attachScreenshot("\(tab) más abajo con letra \(size)")
                for row in app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Dentista")).allElementsBoundByIndex where row.isHittable {
                    XCTAssertGreaterThanOrEqual(row.frame.minX, 0)
                    XCTAssertLessThanOrEqual(row.frame.maxX, app.frame.width)
                }
            }
        }
    }

    /// Antes de iOS 26 el sistema no difumina lo que pasa bajo la barra: al deslizar, el
    /// saludo se leía encima de los botones.
    func testTheGreetingNeverShowsThroughTheTopBar() throws {
        if #available(iOS 26.0, *) { throw XCTSkip("Desde iOS 26 lo difumina el sistema.") }
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=activities"]
        app.launch()
        let greeting = element("today.greeting"), bar = app.navigationBars.firstMatch
        XCTAssertTrue(greeting.waitForExistence(timeout: 15))
        XCTAssertGreaterThanOrEqual(greeting.frame.minY, bar.frame.maxY - 2)
        attachScreenshot("Hoy sin deslizar")
        let distance = greeting.frame.midY - bar.frame.midY + 10
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.4)
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("Hoy con el saludo bajo la barra")
        // Entre el botón de Ajustes y el nombre de la app: ahí solo puede verse el fondo.
        let left = app.buttons["today.settings"].frame.maxX + 6
        let area = CGRect(x: left, y: bar.frame.minY + 4, width: app.frame.midX - 52 - left, height: bar.frame.height - 8)
        let contrast = try contrast(in: area)
        print("BARRA · saludo \(greeting.frame) · barra \(bar.frame) · contraste \(contrast)")
        XCTAssertLessThan(contrast, 0.35, "El saludo se lee a través de la barra.")
    }

    /// Diferencia entre lo más claro y lo más oscuro de una zona de la pantalla, de 0 a 1.
    private func contrast(in area: CGRect) throws -> Double {
        let screen = try XCTUnwrap(app.screenshot().image.cgImage)
        let scale = CGFloat(screen.width) / app.frame.width
        let crop = try XCTUnwrap(screen.cropping(to: area.applying(CGAffineTransform(scaleX: scale, y: scale)).integral))
        var pixels = [UInt8](repeating: 0, count: crop.width * crop.height)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: crop.width, height: crop.height, bitsPerComponent: 8, bytesPerRow: crop.width,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
        let sorted = pixels.sorted()
        return Double(sorted[sorted.count * 99 / 100] - sorted[sorted.count / 100]) / 255
    }

    private func createHighPriorityTask(_ title: String) {
        element("task.new").tap()
        let field = element("task.title")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText(title)
        let priority = element("task.priority")
        // Con el teclado abierto, en un iPhone chico `swipeUp` parte sobre las teclas y no mueve nada.
        for _ in 0..<5 where !priority.isHittable { scroll(app) }
        XCTAssertTrue(priority.isHittable)
        priority.tap()
        let high = app.buttons["Alta"].firstMatch
        XCTAssertTrue(high.waitForExistence(timeout: 20))
        high.tap()
        element("task.save").tap()
        let saved = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "task.edit.", title
        )).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 20))
    }

    private var priorityRows: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "today.priority.task.open."))
    }

    private func element(_ id: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch
        if button.exists { return button }
        return app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func openTab(_ title: String) {
        let button = app.tabBars.buttons[title]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        if !button.isSelected { button.tap() }
        XCTAssertTrue(button.isSelected)
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
