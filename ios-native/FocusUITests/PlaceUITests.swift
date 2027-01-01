import XCTest

/// «Cuando llegue a la casa, recuérdame sacar la ropa»: pedirlo, decir dónde queda, verlo en Tareas y Ajustes, y quitarlo.
final class PlaceUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String] = [], access: String = "--place-preview") {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--nova-preview-flow", "--nova-preview-delay=0.3", "--notices-stay", access] + arguments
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

    private func waitForText(_ words: String, _ line: UInt = #line) {
        let text = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 30), words + "\n" + app.debugDescription, line: line)
    }

    private func waitUntilGone(_ id: String, _ line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element(id))
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, id, line: line)
    }

    private func say(_ text: String) {
        let input = app.textViews["capture.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 30))
        openKeyboard(in: input)
        input.typeText(text)
        element("capture.send").tap()
    }

    /// Un interruptor de la hoja, no el medio de su fila.
    private func flip(_ id: String, _ line: UInt = #line) {
        let toggle = reach(id, until: 0.94, line), before = toggle.value as? String
        tapSwitch(toggle)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in toggle.value as? String != before }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 15), .completed, id, line: line)
    }

    /// Sube la hoja hasta que la fila se vea entera. En Hoy, `until` deja fuera lo que tapa la barra de escribir.
    @discardableResult private func reach(_ id: String, until: CGFloat = 0.94, _ line: UInt = #line) -> XCUIElement {
        let window = app.windows.firstMatch, low = until > 0.9 ? 0.72 : 0.55, high = until > 0.9 ? 0.42 : 0.3
        var isAhead = true, wasSeen = false
        for _ in 0..<12 {
            // Al cerrarse el teclado la hoja se encoge y la fila puede dejar de existir justo ahora.
            if let frame = try? element(id).snapshot().frame {
                if frame.minY > 90, frame.maxY < app.frame.height * until { return element(id) }
                isAhead = frame.minY > 90
                wasSeen = true
            } else if wasSeen { isAhead = false } // En un Mac lento un gesto avanza de más y la deja atrás: se vuelve de a poco.
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: isAhead ? low : high))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: isAhead ? high : high + 0.12)), withVelocity: .default, thenHoldForDuration: 0.15)
        }
        XCTAssertTrue(element(id).exists, id + "\n" + app.debugDescription, line: line)
        return element(id)
    }

    func testAskingForItWhereTheyLive() {
        launch(["--home-preview=one"])
        say("cuando llegue a la casa recuérdame sacar la ropa")
        wait("place.offer")
        waitForText("¿Dónde queda tu casa?")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Falta saber dónde")
        reach("place.here", until: 0.8).tap()
        waitUntilGone("place.offer")
        waitForText("te aviso al llegar a tu casa")
        shot("Listo")

        // Otro lugar, buscándolo en el mapa.
        say("cuando salga del trabajo recuérdame comprar pan")
        wait("place.search")
        reach("place.search", until: 0.8).tap()
        wait("place.query")
        shot("Buscar")
        element("place.query").tap()
        element("place.query").typeText("Principal")
        wait("place.result.1")
        shot("Lo que encontró")
        element("place.result.1").tap()
        wait("place.save")
        // «Buscar otro» vuelve a lo que ya había encontrado.
        reach("place.change").tap()
        wait("place.result.0")
        element("place.result.1").tap()
        wait("place.save")
        Thread.sleep(forTimeInterval: 1.5)
        shot("En el mapa")
        XCTAssertEqual(element("place.address").label, "Avenida Principal 1230, La Serena")
        element("place.save").tap()
        waitUntilGone("place.save")
        waitForText("te aviso al salir de tu trabajo")

        openTab("Tareas", in: app)
        waitForText("Al llegar a tu casa")
        waitForText("Al salir de tu trabajo")
        shot("En Tareas")

        openTab("Hoy", in: app)
        openSettings("settings.places", in: app)
        wait("places.row.Casa")
        wait("places.row.Trabajo")
        shot("Tus lugares")
        element("places.row.Casa").swipeLeft()
        app.buttons["Quitar"].firstMatch.tap()
        wait("places.undo")
        XCTAssertFalse(element("places.row.Casa").exists)
        element("places.undo").tap()
        wait("places.row.Casa")
        element("places.row.Casa").tap()
        wait("place.save")
        element("place.cancel").tap()
        wait("places.add")

        // Uno nuevo: si se arrepiente y elige otro, el nombre cambia con él.
        element("places.add").tap()
        wait("place.query")
        element("place.query").tap()
        element("place.query").typeText("Principal")
        wait("place.result.0")
        element("place.result.0").tap()
        wait("place.save")
        XCTAssertEqual(element("place.name").value as? String, "Avenida Principal 123")
        reach("place.change").tap()
        wait("place.result.1")
        element("place.result.1").tap()
        wait("place.save")
        XCTAssertEqual(element("place.name").value as? String, "Avenida Principal 1230")
        element("place.cancel").tap()
        wait("places.add")
    }

    func testFromATask() {
        launch(["--home-preview=one"])
        openTab("Tareas", in: app)
        wait("task.new")
        element("task.new").tap()
        wait("task.title")
        element("task.title").tap()
        element("task.title").typeText("Llevar las llaves\n")
        flip("task.place")
        _ = reach("task.place.locate")
        shot("Falta el lugar")
        element("task.place.locate").tap()
        wait("place.current")
        element("place.current").tap()
        wait("place.save")
        element("place.save").tap()
        waitUntilGone("place.save")
        _ = reach("task.place.always")
        shot("Con su lugar")
        XCTAssertFalse(element("task.place.locate").exists)
        element("task.save").tap()
        waitUntilGone("task.save")
        waitForText("Al llegar a tu casa")
    }

    func testWithoutPermissionItIsStillPossible() {
        launch(["--home-preview=one"], access: "--place-preview=denied")
        say("cuando llegue a la casa recuérdame sacar la ropa")
        wait("place.here")
        reach("place.here", until: 0.8).tap()
        waitForText("No tengo permiso para ver dónde estás")
        shot("Sin permiso")
        XCTAssertFalse(element("place.here").exists, "Sin permiso no va a resultar")
        reach("place.search", until: 0.8).tap()
        wait("place.query")
        element("place.query").tap()
        element("place.query").typeText("Principal")
        wait("place.result.0")
        element("place.result.0").tap()
        wait("place.save")
        element("place.save").tap()
        // El lugar ya se sabe; lo que falta es el permiso.
        wait("place.settings")
        waitForText("Falta tu permiso de ubicación")
        shot("Falta el permiso")
        reach("place.notNow", until: 0.8).tap()
        waitUntilGone("place.offer")
        openTab("Tareas", in: app)
        waitForText("Sacar la ropa")
        shot("En Tareas, sin permiso")
    }

    func testInDarkWithLargeText() {
        launch(["--home-preview=one", "--appearance=dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"], access: "--place-preview=approximate")
        say("cuando llegue a la casa recuérdame sacar la ropa")
        wait("place.offer")
        Thread.sleep(forTimeInterval: 1)
        shot("Letra grande, la pregunta")
        reach("place.search", until: 0.68).tap()
        wait("place.query")
        shot("Letra grande, buscar")
        element("place.query").tap()
        element("place.query").typeText("Principal")
        wait("place.result.0")
        element("place.result.0").tap()
        wait("place.save")
        Thread.sleep(forTimeInterval: 1.5)
        shot("Letra grande, el mapa")
        element("place.save").tap()
        waitUntilGone("place.save")
        waitForText("Falta la ubicación exacta")
        shot("Letra grande, falta la exacta")
    }
}
