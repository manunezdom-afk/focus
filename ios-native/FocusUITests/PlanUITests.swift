import XCTest

/// La segunda tanda de «Ayudas», como las usa una persona: la cuenta, cuándo juntarse, qué decirle, qué llevar y lo que vence. Ana y
/// Diego son inventados, y nada de esto sale del iPhone.
final class PlanUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    private func count(_ id: String) -> Int { app.descendants(matching: .any).matching(identifier: id).count }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func wait(_ id: String, says text: String, line: UInt = #line) {
        let found = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: element(id))
        XCTAssertEqual(XCTWaiter.wait(for: [found], timeout: 20), .completed, element(id).exists ? element(id).label : app.debugDescription, line: line)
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
        enter(page, titled: title, line: line)
    }

    private func enter(_ page: String, titled title: String, line: UInt = #line) {
        let tile = element("help.\(page)")
        XCTAssertTrue(tile.waitForExistence(timeout: 20), app.debugDescription, line: line)
        for _ in 0..<8 where tile.frame.maxY > app.tabBars.firstMatch.frame.minY - 12 { scroll(app) }
        tile.tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), app.debugDescription, line: line)
        Thread.sleep(forTimeInterval: 0.6)
    }

    private func choose(_ label: String, _ id: String, line: UInt = #line) {
        let chip = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", id, label)).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 20), label + "\n" + app.debugDescription, line: line)
        for _ in 0..<5 where !chip.isHittable { app.swipeUp(velocity: .slow) }
        // La pregunta anterior alcanza a estar a la vista mientras llega la siguiente.
        Thread.sleep(forTimeInterval: 0.5)
        chip.tap()
    }

    private func write(_ text: String, in tag: String, line: UInt = #line) {
        let field = app.textViews["\(tag).field"]
        XCTAssertTrue(field.waitForExistence(timeout: 20), app.debugDescription, line: line)
        Thread.sleep(forTimeInterval: 0.6)
        openKeyboard(in: field)
        field.typeText(text + "\n")
    }

    private func finish(_ tag: String, line: UInt = #line) {
        let done = app.buttons["\(tag).done"]
        XCTAssertTrue(done.waitForExistence(timeout: 20), app.debugDescription, line: line)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true AND isHittable == true"), object: done)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, app.debugDescription, line: line)
        done.tap()
    }

    /// Con sus números, sin el teclado del iPhone: cambia con cada toque, y quien pagó deja anotado quién le debe.
    func testTheBill() {
        open("split", titled: "Dividir la cuenta", ["--home-preview=one"])
        for key in ["4", "8", "000"] { element("split.key.\(key)").tap() }
        wait("split.each", says: "$24.000")
        element("split.more").tap(); element("split.more").tap()
        wait("split.each", says: "$12.000")
        app.buttons.matching(identifier: "split.tip").element(boundBy: 1).tap()
        wait("split.each", says: "$13.200")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertLessThanOrEqual(element("split.each").frame.maxY, element("split.key.1").frame.minY, "Lo de cada uno se ve con los números a la vista")
        shot("Cuenta: con propina")
        element("split.paid").tap()
        write("Ana y Diego", in: "split")
        wait("split.sentence", says: "Ana y Diego")
        finish("split")
        Thread.sleep(forTimeInterval: 1)
        app.navigationBars.buttons.firstMatch.tap()
        wait("help.loans", says: "Te deben Ana y Diego")
        enter("loans", titled: "Lo que te deben")
        waitFor("loans.row", count: 2)
        shot("Cuenta: quién te debe")
    }

    /// Dicho desde Hoy, abre con todo puesto.
    func testTheBillIsSaid() {
        launch(["--home-preview=one", "--notices-stay"])
        let input = app.textViews["capture.input"]
        openKeyboard(in: input)
        input.typeText("divide 48.000 entre 4 con propina")
        app.buttons["capture.send"].tap()
        wait("split.each", says: "$13.200")
        XCTAssertFalse(element("split.key.1").exists, "Ya dijo cuánto fue")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Cuenta: dicha")
    }

    /// De «un café con Ana» a la agenda: tres horas, el mensaje listo, y la que eligió queda agendada.
    func testAMeeting() {
        open("meet", titled: "¿Cuándo nos vemos?", ["--home-preview=one", "--outside-apps=whatsapp"])
        choose("Tomar un café", "meet.start")
        write("Ana", in: "meet")
        choose("Estos días", "meet.choice")
        wait("meet.sentence", says: "Quiero tomar un café con Ana estos días")
        wait("meet.ready", says: "Puedes el ")
        Thread.sleep(forTimeInterval: 0.6)
        shot("Vernos: las horas")
        finish("meet")
        wait("meet.card", says: "Café con Ana")
        let first = element("meet.slot").label
        element("meet.others").tap()
        Thread.sleep(forTimeInterval: 1.2)
        XCTAssertNotEqual(element("meet.slot").label, first, "Otras horas son otras")
        shot("Vernos: otras horas")
        element("meet.slot").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Agendé «Café con Ana»'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(element("meet.card").exists, "Ya no espera respuesta")
        shot("Vernos: agendado")
        app.buttons["Deshacer"].firstMatch.tap()
        wait("meet.card", says: "Café con Ana")
    }

    /// Lo que quiere decirle queda con su nombre, y se marca cuando ya está.
    func testWhatToTellThem() {
        open("mentions", titled: "Cuando vea a…", ["--home-preview=one"])
        element("mentions.add").tap()
        write("Ana", in: "mention")
        choose("Darle las gracias", "mention.choice")
        wait("mention.ready", says: "te lo recuerdo en ese aviso")
        Thread.sleep(forTimeInterval: 0.6)
        shot("Decirle: la frase")
        finish("mention")
        wait("mentions.row", says: "Darle las gracias")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Decirle: anotado")
        element("mentions.done").tap()
        waitFor("mentions.row", count: 0)
    }

    /// Dos toques por cosa, y se lee en la agenda el día que le toca.
    func testWhatToTake() {
        open("kits", titled: "Qué llevar", ["--home-preview=one"])
        element("kits.add").tap()
        choose("Yoga", "kit.choice")
        choose("Mat", "kit.choice")
        choose("Agua", "kit.choice")
        wait("kit.sentence", says: "Para yoga llevo mat y agua")
        Thread.sleep(forTimeInterval: 0.6)
        shot("Llevar: la frase")
        finish("kit")
        wait("kits.row", says: "Mat y agua")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Llevar: guardado")
    }

    func testItIsReadInTheAgenda() {
        launch(["--home-preview=one", "--handy-preview"])
        openTab("Agenda", in: app)
        openDay(1, in: app)
        let note = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Lleva toalla, lentes y gorro'")).firstMatch
        for _ in 0..<6 where !note.exists { scroll(app) }
        XCTAssertTrue(note.waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Llevar: en la agenda")
    }

    /// El día se gira, y la frase dice cuándo avisa. Al renovarlo se pide la fecha nueva.
    func testWhatExpires() {
        open("expiries", titled: "Lo que vence", ["--home-preview=one"])
        choose("El pasaporte", "expiries.start")
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.element(boundBy: 2).waitForExistence(timeout: 20), app.debugDescription)
        let year = Calendar.current.component(.year, from: Date()) + 3
        wheels.element(boundBy: 2).adjust(toPickerWheelValue: "\(year)")
        wait("expiry.sentence", says: "de \(year)")
        wait("expiry.ready", says: "Te aviso el ")
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertLessThanOrEqual(element("expiry.ready").frame.maxY, app.buttons["expiry.done"].frame.minY, "Cuándo avisa se lee sin deslizar")
        shot("Vence: qué día")
        finish("expiry")
        wait("expiries.row", says: "de \(year)")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Vence: anotado")
        element("expiries.done").tap()
        XCTAssertTrue(wheels.element(boundBy: 2).waitForExistence(timeout: 20), "Renovado: falta hasta cuándo vale el nuevo")
        app.buttons["Cancelar"].tap()
        XCTAssertTrue(element("expiries.more").waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 0.8)
        element("expiries.more").tap()
        app.buttons["Quitar"].tap()
        waitFor("expiries.row", count: 0)
    }
}
