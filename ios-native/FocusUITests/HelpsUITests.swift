import XCTest

/// «Ayudas», como las usa una persona: guardar dónde dejó algo, la lista del súper, el auto, lo que le deben y el rato que tiene. Lo de
/// Ana y Diego es inventado, y nada de esto sale del iPhone.
final class HelpsUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    private func count(_ id: String) -> Int { app.descendants(matching: .any).matching(identifier: id).count }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func wait(_ element: XCUIElement, says text: String, line: UInt = #line) {
        let found = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [found], timeout: 20), .completed, element.exists ? element.label : app.debugDescription, line: line)
    }

    private func waitUntilGone(_ element: XCUIElement, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, app.debugDescription, line: line)
    }

    private func waitFor(_ id: String, count wanted: Int, line: UInt = #line) {
        let end = Date().addingTimeInterval(20)
        while count(id) != wanted, Date() < end { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(count(id), wanted, app.debugDescription, line: line)
    }

    private func launch(_ arguments: [String]) {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--nova-preview-flow", "--nova-preview-delay=0.3"] + arguments
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }

    /// Pestaña Focus › «Ayudas» › la que sea.
    private func open(_ page: String, titled title: String, _ arguments: [String] = [], line: UInt = #line) {
        launch(arguments)
        openTab("Focus", in: app)
        openDoor("help", titled: "Ayudas", in: app)
        let tile = element("help.\(page)")
        XCTAssertTrue(tile.waitForExistence(timeout: 20), app.debugDescription, line: line)
        for _ in 0..<6 where tile.frame.maxY > app.tabBars.firstMatch.frame.minY - 12 { scroll(app) }
        tile.tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), app.debugDescription, line: line)
        Thread.sleep(forTimeInterval: 0.6)
    }

    private func choose(_ label: String, _ tag: String, line: UInt = #line) {
        let chip = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "\(tag).choice", label)).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 20), label + "\n" + app.debugDescription, line: line)
        for _ in 0..<5 where !chip.isHittable { app.swipeUp(velocity: .slow) }
        // La pregunta anterior alcanza a estar a la vista mientras llega la siguiente.
        Thread.sleep(forTimeInterval: 0.5)
        chip.tap()
    }

    private func say(_ text: String, line: UInt = #line) {
        let input = app.textViews["capture.input"]
        openKeyboard(in: input)
        input.typeText(text)
        app.buttons["capture.send"].tap()
    }

    /// Se guarda con dos toques, sin teclado; se deshace, y preguntando se encuentra.
    func testAThingIsKeptByTapping() {
        open("things", titled: "¿Dónde lo dejé?")
        element("things.add").tap()
        choose("El pasaporte", "thing")
        wait(element("thing.sentence"), says: "Dejé el pasaporte")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Nada de esto abre el teclado")
        choose("El clóset", "thing")
        XCTAssertTrue(element("thing.done").waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Cosas: la frase")
        element("thing.done").tap()
        let row = element("things.row")
        XCTAssertTrue(row.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(row.label.contains("El pasaporte") && row.label.contains("En el clóset"), row.label)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Cosas: guardado")
        app.buttons["Deshacer"].firstMatch.tap()
        waitUntilGone(row)
    }

    /// Se dice desde Hoy, y se pregunta ahí mismo.
    func testItIsSaidAndAsked() {
        launch(["--home-preview=one", "--notices-stay"])
        say("Dejé las llaves en el bolso")
        let answer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'las llaves están en el bolso'")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 20), app.debugDescription)
        shot("Dicho en Hoy")
        say("¿Dónde están las llaves?")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Las llaves están en el bolso. Me lo dijiste'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Cada página se abre diciéndola en la barra, encima de lo que se estaba viendo. En iOS 17 congelaba Focus, y nadie lo probaba: las demás
    /// pruebas entran por la pestaña Focus.
    func testEveryHelpOpensWhenItIsSaid() {
        launch(["--home-preview=one", "--notices-stay", "--handy-preview"])
        for (said, title) in [("divide la cuenta", "Dividir la cuenta"), ("muéstrame la lista de compras", "Compras"), ("¿quién me debe?", "Lo que te deben"),
                              ("tengo 20 minutos libres", "Tengo un rato"), ("¿cuándo puedo ver a Ana?", "¿Cuándo nos vemos?"), ("¿qué vence pronto?", "Lo que vence"),
                              ("¿dónde dejé el auto?", "Volver al auto")] {
            say(said)
            let bar = app.navigationBars[title]
            XCTAssertTrue(bar.waitForExistence(timeout: 20), "«\(said)» no abrió «\(title)»\n" + app.debugDescription)
            Thread.sleep(forTimeInterval: 0.8)
            // Un toque que solo cierra se repite: con el Mac ocupado se pierde alguno. Y recién cerrada, también el de la barra.
            for _ in 0..<3 where bar.exists {
                element("help.close").tap()
                Thread.sleep(forTimeInterval: 1.2)
            }
            waitUntilGone(bar)
        }
    }

    /// Dictado de una vez, por pasillo; se tacha, y lo que faltó queda.
    func testShopping() {
        open("shopping", titled: "Compras")
        let field = app.textViews["shopping.field"]
        openKeyboard(in: field)
        field.typeText("leche, pan y dos kilos de tomates\n")
        waitFor("shopping.item", count: 3)
        XCTAssertEqual(app.buttons.matching(identifier: "shopping.item").allElementsBoundByIndex.map(\.label), ["Tomates, 2 kilos", "Pan", "Leche"], "Lo frío, al final")
        app.navigationBars["Compras"].tap()
        if app.keyboards.firstMatch.exists { app.swipeDown(velocity: .slow) }
        Thread.sleep(forTimeInterval: 1)
        shot("Compras: por pasillo")
        app.buttons.matching(NSPredicate(format: "identifier == 'shopping.item' AND label == 'Pan'")).firstMatch.tap()
        waitFor("shopping.taken", count: 1)
        let done = element("shopping.done")
        for _ in 0..<6 where !done.isHittable { scroll(app) }
        shot("Compras: una en el carro")
        done.tap()
        waitFor("shopping.item", count: 2)
        XCTAssertEqual(count("shopping.taken"), 0)
    }

    /// Un toque guarda el punto; otro dice el piso, y otro abre el camino a pie.
    func testTheCar() {
        open("car", titled: "Volver al auto", ["--place-preview", "--home-preview=one"])
        element("car.park").tap()
        XCTAssertTrue(element("car.place").waitForExistence(timeout: 20), app.debugDescription)
        let mark = app.buttons.matching(NSPredicate(format: "identifier == 'car.mark' AND label == 'Piso −2'")).firstMatch
        for _ in 0..<5 where !mark.isHittable { scroll(app) }
        mark.tap()
        Thread.sleep(forTimeInterval: 1.5)
        shot("Auto: guardado")
        XCTAssertTrue(mark.isSelected)
        app.navigationBars.buttons.firstMatch.tap()
        wait(element("help.car"), says: "piso −2")
        element("help.car").tap()
        let found = element("car.found")
        XCTAssertTrue(found.waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        // En una pantalla chica queda detrás de «Llévame al auto», e iOS 17 igual dice que se puede tocar.
        for _ in 0..<5 where !found.isHittable || found.frame.maxY > element("car.go").frame.minY { scroll(app) }
        found.tap()
        XCTAssertTrue(element("car.park").waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Sin el permiso no promete nada: dice por qué y lleva a los Ajustes del iPhone.
    func testTheCarWithoutPermission() {
        open("car", titled: "Volver al auto", ["--place-preview=denied"])
        element("car.park").tap()
        XCTAssertTrue(element("car.problem").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(element("car.settings").exists)
        XCTAssertFalse(element("car.place").exists)
        shot("Auto: sin permiso")
    }

    /// Lo que prestó, con su mensaje listo: un toque lo deja escrito en WhatsApp. Lo manda la persona.
    func testWhatTheyOwe() {
        open("loans", titled: "Lo que te deben", ["--handy-preview", "--home-preview=one", "--outside-apps=whatsapp"])
        XCTAssertEqual(count("loans.remind"), 2, "A quien se le debe no se le cobra")
        element("loans.remind").tap()
        openTab("Hoy", in: app)
        let badge = app.staticTexts["hilante.qa"].firstMatch
        for _ in 0..<4 where !badge.exists { app.swipeDown() }
        let opened = (badge.value as? String ?? "").removingPercentEncoding ?? ""
        XCTAssertTrue(opened.contains("text=Hola, Ana"), opened)
        XCTAssertTrue(opened.contains("$10.000 que te presté"), opened)
    }

    func testALoanIsNotedAndSettled() {
        open("loans", titled: "Lo que te deben")
        element("loans.lent").tap()
        // Focus todavía no conoce a nadie: el nombre se escribe o se dice ahí mismo.
        let field = app.textViews["loan.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.6)
        openKeyboard(in: field)
        field.typeText("Ana\n")
        choose("Un libro", "loan")
        wait(element("loan.sentence"), says: "Le presté a Ana un libro")
        element("loan.done").tap()
        XCTAssertTrue(element("loans.row").waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Deben: anotado")
        element("loans.done").tap()
        waitUntilGone(element("loans.row"))

        // Vacía otra vez, lo que más se presta queda a un toque: solo falta a quién.
        app.buttons.matching(NSPredicate(format: "identifier == 'loans.start' AND label == 'Un libro'")).firstMatch.tap()
        wait(element("loan.sentence"), says: "un libro")
        XCTAssertTrue(element("loan.ask").label.contains("quién"), element("loan.ask").label)
        XCTAssertFalse(element("loan.done").exists)
    }

    /// Con 10 minutos cabe menos que con una hora, y «Empezar» abre la sesión con esa tarea.
    func testAWhile() {
        open("spare", titled: "Tengo un rato", ["--home-preview=activities"])
        func length(_ label: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "identifier == 'spare.length' AND label == %@", label)).firstMatch }
        // Lo próximo es a las 10:30: con más que eso no promete nada.
        XCTAssertTrue(length("Todo ese rato").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(length("Todo ese rato").isSelected)
        XCTAssertFalse(length("1 hora").exists)
        XCTAssertGreaterThan(count("spare.start"), 0, app.debugDescription)
        XCTAssertFalse(element("spare.part").exists)
        shot("Rato: todo")
        // En 10 minutos ninguna cabe entera: ofrece avanzar.
        length("10 min").tap()
        XCTAssertTrue(element("spare.part").waitForExistence(timeout: 20), app.debugDescription)
        let start = app.buttons.matching(NSPredicate(format: "identifier == 'spare.start' AND label BEGINSWITH 'Avanzar en'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Rato: 10 minutos")
        start.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '10 min'")).firstMatch.waitForExistence(timeout: 20)
                      || app.buttons.matching(NSPredicate(format: "label CONTAINS '10 min'")).firstMatch.exists, app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Rato: a avanzar")
    }

    /// Lo que más se pierde parte con esa respuesta puesta: solo falta decir dónde. Con el teclado abierto, «Listo» se ve y «aceptar» también sirve.
    func testAStarterAndTheKeyboard() {
        open("things", titled: "¿Dónde lo dejé?")
        XCTAssertTrue(element("help.example").exists)
        shot("Cosas: vacío")
        app.buttons.matching(NSPredicate(format: "identifier == 'things.start' AND label == 'El pasaporte'")).firstMatch.tap()
        wait(element("thing.ask"), says: "¿Dónde quedó?")
        Thread.sleep(forTimeInterval: 0.6)
        element("thing.own").tap()
        let field = app.textViews["thing.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.6)
        openKeyboard(in: field)
        field.typeText("la repisa de arriba")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Cosas: con el teclado")
        let done = element("thing.own.done"), keyboard = app.keyboards.firstMatch
        XCTAssertTrue(done.isHittable, app.debugDescription)
        if keyboard.exists { XCTAssertLessThanOrEqual(done.frame.maxY, keyboard.frame.minY + 1, "El teclado no lo tapa") }
        XCTAssertLessThanOrEqual(field.frame.maxY, done.frame.minY + 1, "Se ve lo que va escribiendo")
        field.typeText("\n")
        wait(element("thing.sentence"), says: "Dejé el pasaporte en la repisa de arriba")
        element("thing.done").tap()
        wait(element("things.row"), says: "En la repisa de arriba")
    }
}
