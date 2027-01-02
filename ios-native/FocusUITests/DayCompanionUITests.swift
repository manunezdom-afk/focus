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
        // Va arriba en Hoy: más abajo en la lista no está.
        for _ in 0..<4 where !badge.exists { app.swipeDown() }
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", part), object: badge)
        XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: 20), .completed, "\(badge.value ?? "nada")", file: file, line: line)
    }

    /// La primera vez pregunta con qué app; después, un toque basta. Con otra app, dejándolo apretado.
    func testAPlaceOpensTheWayInTheChosenApp() {
        launch(["--home-preview=place", "--outside-apps=waze,comgooglemaps,uber"])
        // Antes de elegir con cuál dice «Cómo llegar»; después, «Ir con Waze».
        let place = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'a Clínica Santa María'")).firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 30), app.debugDescription)
        screenshot("El lugar se toca")
        revealed(place).tap()
        let waze = app.buttons["Waze"].firstMatch
        XCTAssertTrue(waze.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Con qué app")
        waze.tap()
        // Con el punto exacto: Waze parte a navegar. Con las palabras solo buscaba.
        opened("waze://?ll=-33.045800,-71.619700&navigate=yes")
        // Ya sabe cuál.
        place.press(forDuration: 1.2)
        let uber = app.buttons["Ir con Uber"].firstMatch
        XCTAssertTrue(uber.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Todas las apps")
        uber.tap()
        opened("uber://?action=setPickup")
        XCTAssertTrue(app.buttons["Ir con Uber"].firstMatch.waitForNonExistence(timeout: 10))
        place.tap()
        opened("waze://?ll=")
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

    private func say(_ text: String) {
        let input = element("capture.input")
        XCTAssertTrue(input.waitForExistence(timeout: 30), app.debugDescription)
        openKeyboard(in: input)
        input.typeText(text)
        element("capture.send").tap()
    }

    /// Hay varios con ese nombre: se pregunta cuál, y la próxima vez va directo. Lo que solo sabe la persona, también, ahí mismo.
    func testWazeAsksOnceAndThenGoesStraight() {
        launch(["--home-preview=three", "--outside-apps=waze", "--notices-stay"])
        say("Llévame al Jumbo")
        let waze = app.buttons["Waze"].firstMatch
        XCTAssertTrue(waze.waitForExistence(timeout: 20), app.debugDescription)
        waze.tap()
        XCTAssertTrue(app.buttons["where.result.1"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.staticTexts["¿A cuál vas?"].exists, app.debugDescription)
        screenshot("A cuál vas")
        app.buttons["where.result.1"].tap()
        opened("waze://?ll=-33.026200,-71.639100&navigate=yes")
        // «La oficina» no está en el mapa: se pregunta dónde queda, o se usa la que Waze ya tiene.
        say("Abre Waze para ir a la oficina")
        XCTAssertTrue(app.buttons["where.waze"].waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Dónde queda la oficina")
        app.buttons["where.waze"].tap()
        opened("waze://?favorite=work&navigate=yes")
        // Ya sabe cuál: no vuelve a preguntar.
        say("Llévame al Jumbo")
        opened("waze://?ll=-33.026200,-71.639100&navigate=yes")
        XCTAssertFalse(app.buttons["where.cancel"].exists)
        say("Llévame a otro Jumbo")
        XCTAssertTrue(app.buttons["where.result.2"].waitForExistence(timeout: 20), app.debugDescription)
        app.buttons["where.result.0"].tap()
        opened("waze://?ll=-33.047700,-71.602100&navigate=yes")
    }

    /// Mientras se escribe el lugar, el mapa propone cuál es: elegirlo deja el camino listo. Y «Elegir otro lugar», si no era.
    func testThePlaceIsChosenWhileWritingTheActivity() {
        launch(["--home-preview=place", "--outside-apps=waze"])
        openTab("Agenda", in: app)
        element("event.new").tap()
        let title = element("event.title")
        XCTAssertTrue(title.waitForExistence(timeout: 20), app.debugDescription)
        openKeyboard(in: title)
        title.typeText("Compras del mes")
        let place = element("event.location")
        // En un iPhone chico, el medio de la pantalla ya es el teclado: se arrastra desde el formulario.
        for _ in 1...6 where !place.exists || !place.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22)))
        }
        openKeyboard(in: place)
        place.typeText("Jumbo")
        let second = app.buttons["event.location.result.1"].firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("El mapa propone el lugar")
        if !second.isHittable { app.swipeUp(velocity: .slow) }
        second.tap()
        XCTAssertEqual(place.value as? String, "Jumbo, Gran Avenida 675, Valparaíso")
        screenshot("El lugar elegido")
        element("event.save").tap()
        XCTAssertTrue(element("event.title").waitForNonExistence(timeout: 20), app.debugDescription)
        // Ya se sabe cuál es: al tocarlo, Waze parte hacia él sin preguntar nada.
        let route = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Cómo llegar a Jumbo'")).firstMatch
        XCTAssertTrue(route.waitForExistence(timeout: 20), app.debugDescription)
        for _ in 1...5 where !route.isHittable || route.frame.maxY > element("capture.input").frame.minY { app.swipeUp(velocity: .slow) }
        screenshot("El lugar en la agenda")
        route.tap()
        let waze = app.buttons["Waze"].firstMatch
        XCTAssertTrue(waze.waitForExistence(timeout: 20), app.debugDescription)
        waze.tap()
        openTab("Hoy", in: app)
        opened("waze://?ll=-33.026200,-71.639100&navigate=yes")
    }

    /// Ajustes › Conexiones › Cómo llegar: se prueba ahí mismo.
    func testGoingSomewhereNowFromItsPage() {
        launch(["--home-preview=three", "--outside-apps=waze"])
        openSettings("settings.connections", in: app)
        openRow("connections.routes", in: app)
        screenshot("Cómo llegar")
        element("routes.go").tap()
        let waze = app.buttons["Waze"].firstMatch
        XCTAssertTrue(waze.waitForExistence(timeout: 20), app.debugDescription)
        waze.tap()
        let query = app.textFields["where.query"].firstMatch
        XCTAssertTrue(query.waitForExistence(timeout: 20), app.debugDescription)
        openKeyboard(in: query)
        query.typeText("Café Turri")
        XCTAssertTrue(app.buttons["where.result.0"].waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Ir a un lugar ahora")
        app.buttons["where.result.0"].tap()
        XCTAssertTrue(query.waitForNonExistence(timeout: 20), app.debugDescription)
        screenshot("Cómo llegar, con Waze elegido")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Conexiones"].waitForExistence(timeout: 20), app.debugDescription)
        backToSettings(in: app)
        element("settings.close").tap()
        opened("waze://?ll=-33.045800,-71.619700&navigate=yes")
    }

    /// La falla que mandó el dueño (01-01-2027): «borra a … de todo» contestaba que no podía. Se ve qué se va, y se va al aplicar.
    func testSomeoneLeavesEverything() {
        launch(["--home-preview=person", "--notices-stay"])
        say("borra a ana de todo")
        openConversation(in: app)
        let plan = element("nova.proposal"), confirm = app.buttons["nova.confirm"].firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 20), app.debugDescription)
        func line(_ text: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
        for text in ["Llamar a Ana", "Café con Ana", "Cena con Diego", "Ana es tu prima"] { XCTAssertTrue(line(text).exists, "\(text)\n\(app.debugDescription)") }
        XCTAssertFalse(line("Comprar pan").exists)
        screenshot("Qué se va")
        for _ in 1...5 where !confirm.isHittable { app.swipeUp(velocity: .slow) }
        screenshot("Qué se va, abajo")
        confirm.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 20), app.debugDescription)
        screenshot("Ya no está")
        openTab("Tareas", in: app)
        XCTAssertTrue(line("Comprar pan").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(line("Llamar a Ana").exists, app.debugDescription)
        openTab("Agenda", in: app)
        XCTAssertTrue(line("Cena con Diego").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(line("Café con Ana").exists, app.debugDescription)
        screenshot("La agenda sin ella")
    }

    /// El número se elige una vez, y desde ahí un toque llama o abre WhatsApp. También pidiéndolo.
    func testACallIsOneTapAway() {
        launch(["--home-preview=people", "--outside-apps=whatsapp", "--notices-stay"])
        let call = app.buttons["Llamar a Ana"].firstMatch
        XCTAssertTrue(call.waitForExistence(timeout: 30), app.debugDescription)
        screenshot("Llamar y escribir en Hoy")
        revealed(call).tap()
        let number = app.textFields["phone.number"].firstMatch
        XCTAssertTrue(number.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(app.buttons["phone.save"].isEnabled)
        screenshot("A qué número")
        number.tap()
        number.typeText("+56912345678")
        app.buttons["phone.save"].tap()
        opened("tel:+56912345678")
        // Ya lo sabe: no lo vuelve a preguntar.
        XCTAssertTrue(number.waitForNonExistence(timeout: 20))
        let whatsApp = app.buttons["WhatsApp"].firstMatch
        // Mantenerlo apretado solo abre el menú: en un Mac lento a veces se pierde, y se repite.
        for _ in 0..<3 where !whatsApp.exists {
            revealed(call).press(forDuration: 1.2)
            _ = whatsApp.waitForExistence(timeout: 10)
        }
        XCTAssertTrue(whatsApp.exists, app.debugDescription)
        XCTAssertTrue(app.buttons["Cambiar el número"].exists)
        screenshot("Todas las formas")
        whatsApp.tap()
        opened("https://wa.me/56912345678")
        // «Llama a Ana», pedido desde la barra.
        element("capture.input").tap()
        element("capture.input").typeText("Llama a Ana")
        element("capture.send").tap()
        opened("tel:+56912345678")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Te dejo lista la llamada a Ana'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        // Y en Tareas.
        openTab("Tareas", in: app)
        XCTAssertTrue(app.buttons["WhatsApp a Diego"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Llamar y escribir en Tareas")
    }

    /// «Avísale a Ana que…»: el mensaje queda escrito y a un toque de mandarse.
    func testAMessageIsWrittenAndReadyToSend() {
        launch(["--home-preview=people", "--outside-apps=whatsapp", "--nova-preview-flow", "--nova-preview-delay=0.4"])
        let input = element("capture.input")
        XCTAssertTrue(input.waitForExistence(timeout: 30), app.debugDescription)
        openKeyboard(in: input)
        input.typeText("Avísale a Ana que voy un poco atrasado")
        element("capture.send").tap()
        let send = app.buttons["letter.send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 20), app.debugDescription)
        // No se va solo: es para mandarlo.
        Thread.sleep(forTimeInterval: 7)
        XCTAssertTrue(send.isHittable, app.debugDescription)
        XCTAssertTrue(app.staticTexts["Mensaje para Ana"].exists)
        screenshot("Mensaje listo, en Hoy")
        send.tap()
        opened("wa.me/?text=Hola%2C%20Ana.%20Voy%20un%20poco%20atrasado")
        openTab("Focus", in: app)
        openConversation(in: app)
        XCTAssertTrue(app.buttons["letter.send"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Mensaje listo, en la conversación")
        app.buttons["letter.copy"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Copiado"].firstMatch.waitForExistence(timeout: 10))
    }

    /// Si ya no alcanza a llegar, deja escrito a qué hora llega.
    func testRunningLateIsToldWithOneTap() {
        launch(["--home-preview=place", "--home-hour=15.2", "--travel-preview=25", "--outside-apps=whatsapp"])
        let accept = app.buttons["Sí, avísame"].firstMatch
        XCTAssertTrue(accept.waitForExistence(timeout: 30), app.debugDescription)
        revealed(accept).tap()
        let late = app.buttons["Avisar que llegas tarde"].firstMatch
        XCTAssertTrue(late.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Avisar que llega tarde")
        revealed(late).tap()
        opened("wa.me/?text=Voy%20con%20un%20poco%20de%20retraso%3A%20llego%20como%20a%20las")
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
