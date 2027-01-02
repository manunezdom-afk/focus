import XCTest

/// Lo que estrena la build 74, como lo recorre una persona.
final class AssistantUpgradeUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String] = [], reset: Bool = true) {
        app.launchArguments = ["--ui-testing"] + (reset ? ["--reset-fixture"] : []) + arguments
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
        for _ in 1...12 where !element(id).isHittable {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.6))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.35)))
        }
        return element(id)
    }

    func testTheToneAndThePaceAreChosenAndStay() {
        launch()
        openSettings("settings.personality", in: app)
        XCTAssertTrue(element("style.tone.focus").waitForExistence(timeout: 20))
        screenshot("Cómo te habla")
        openRow("style.tone.exigente", in: app)
        let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: element("style.tone.exigente"))
        XCTAssertEqual(XCTWaiter.wait(for: [chosen], timeout: 20), .completed)
        XCTAssertFalse(element("style.tone.focus").isSelected)
        backToSettings(in: app)
        openRow("settings.writing", in: app)
        openRow("style.pace.0", in: app)
        let quiet = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: element("style.pace.0"))
        XCTAssertEqual(XCTWaiter.wait(for: [quiet], timeout: 20), .completed)
        screenshot("Exigente y en silencio")
        XCTAssertFalse(element("style.pace.3").exists, "Sin cuenta no se ofrecen mensajes escritos con IA")
        app.terminate()

        // La fila lo dice sin abrirla.
        launch(reset: false)
        openSettings(in: app)
        XCTAssertTrue(element("settings.personality").label.contains("Exigente"), element("settings.personality").debugDescription)
        XCTAssertTrue(element("settings.writing").label.contains("Solo cuando le hablas"), element("settings.writing").debugDescription)
        openRow("settings.personality", in: app)
        XCTAssertTrue(element("style.tone.exigente").waitForExistence(timeout: 20))
        XCTAssertTrue(element("style.tone.exigente").isSelected)
    }

    func testAPhotoBecomesAProposal() {
        launch(["--home-preview=one", "--nova-preview-flow", "--photo-preview"])
        let camera = element("capture.photo")
        XCTAssertTrue(camera.waitForExistence(timeout: 30))
        camera.tap()
        let choose = app.buttons["Elegir una foto"]
        XCTAssertTrue(choose.waitForExistence(timeout: 20))
        choose.tap()
        // La primera vez el simulador carga el lector sin el chip del iPhone.
        XCTAssertTrue(element("photo.send").waitForExistence(timeout: 120))
        XCTAssertTrue(element("photo.text").label.contains("Sofía"), element("photo.text").label)
        screenshot("Lo que leyó en la foto")
        element("photo.send").tap()
        XCTAssertTrue(element("nova.proposal").waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Cumpleaños de Sofía'")).firstMatch.exists, app.debugDescription)
        screenshot("Propuesta desde una foto")
        openConversation(in: app)
        let sent = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Tú: Una foto que dice'")).firstMatch
        XCTAssertTrue(sent.waitForExistence(timeout: 20))
        screenshot("La foto en la conversación")
    }

    /// La foto de una tabla de turnos, de punta a punta: se lee, pregunta de quién, se toca el nombre, se aplican solo los suyos y se deshacen de una vez.
    func testTheShiftsOfOnePersonAreScheduledWithATap() {
        launch(["--home-preview=quiet", "--nova-preview-flow", "--nova-preview-delay=0.5", "--photo-preview=turnos", "--notice-seconds=90"])
        XCTAssertTrue(element("capture.photo").waitForExistence(timeout: 30))
        element("capture.photo").tap()
        XCTAssertTrue(app.buttons["Elegir una foto"].waitForExistence(timeout: 20))
        app.buttons["Elegir una foto"].tap()
        XCTAssertTrue(element("photo.send").waitForExistence(timeout: 120))
        let read = element("photo.text").label
        XCTAssertTrue(read.contains("Ana: 9:00-15:00 | Leo: 15:00-21:00 | Pía: Libre"), read)
        screenshot("Turnos: lo que leyó")
        element("photo.send").tap()
        let names = app.buttons.matching(identifier: "nova.answer")
        XCTAssertTrue(names.firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(names.allElementsBoundByIndex.map(\.label), ["Ana", "Leo", "Pía"])
        Thread.sleep(forTimeInterval: 0.6)
        screenshot("Turnos: de quién")
        names.element(boundBy: 0).tap()
        XCTAssertTrue(element("nova.proposal").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(names.firstMatch.exists, "Con la propuesta a la vista, ya no se pregunta")
        Thread.sleep(forTimeInterval: 0.6)
        screenshot("Turnos: la propuesta")
        element("nova.confirm").tap()
        XCTAssertTrue(app.staticTexts["Agendé 3 actividades"].waitForExistence(timeout: 30), app.debugDescription)
        screenshot("Turnos: agendados")
        element("today.undo").tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.staticTexts["Agendé 3 actividades"])
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, app.debugDescription)
    }

    func testAPhotoWithoutTextSaysSo() {
        launch(["--home-preview=one", "--photo-preview=empty"])
        XCTAssertTrue(element("capture.photo").waitForExistence(timeout: 30))
        element("capture.photo").tap()
        XCTAssertTrue(app.buttons["Elegir una foto"].waitForExistence(timeout: 20))
        app.buttons["Elegir una foto"].tap()
        XCTAssertTrue(element("photo.empty").waitForExistence(timeout: 120))
        XCTAssertFalse(element("photo.send").exists)
        element("photo.cancel").tap()
        XCTAssertTrue(element("capture.photo").waitForExistence(timeout: 20))
    }

    /// Con algo escrito, la cámara deja su lugar al texto y vuelve al borrarlo.
    func testTheCameraLeavesRoomForTheText() {
        launch()
        let field = element("capture.input")
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        XCTAssertTrue(element("capture.photo").exists)
        field.tap()
        field.typeText("Hola")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element("capture.photo"))
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
        XCTAssertTrue(element("capture.photo").waitForExistence(timeout: 20))
    }

    func testSomethingToldToSiriIsSentInTheConversation() {
        launch(["--home-preview=one", "--nova-preview-flow", "--ask-preview=¿Qué me recomiendas hoy?"])
        let sent = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Tú: ¿Qué me recomiendas hoy?'")).firstMatch
        XCTAssertTrue(sent.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons["Focus"].isSelected)
        screenshot("Pedido desde Siri")
    }

    func testTheActionButtonStartsListening() {
        launch(["--home-preview=one", "--ask-preview=listen", "--voice-preview=phrase"])
        XCTAssertTrue(element("voice.stop").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons["Hoy"].isSelected)
        let words = XCTNSPredicateExpectation(predicate: NSPredicate { [app] _, _ in
            (app.textViews["capture.input"].value as? String ?? "").contains("fútbol")
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [words], timeout: 30), .completed)
        screenshot("Escuchando desde el botón de acción")
        element("voice.stop").tap()
    }

    func testSiriIsExplainedInSettings() {
        launch()
        openSettings("settings.shortcuts", in: app)
        XCTAssertTrue(element("shortcuts.tell").waitForExistence(timeout: 20))
        screenshot("Siri y botón de acción")
    }

    /// Desde la página de una novedad se abre lo que cuenta, y al volver sigue donde iba.
    func testTheNewsLeadToWhatTheyTell() {
        launch(["--home-preview=one", "--whats-new=81", "--whats-new-until=85"])
        turnNews(to: "news.topics", in: app)
        XCTAssertFalse(element("news.next").exists, "Eso es lo más viejo que se perdió")
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Temas que sigues"].waitForExistence(timeout: 20), app.debugDescription)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(element("news.later").waitForExistence(timeout: 20))
        XCTAssertTrue(element("news.topics").exists)
        element("news.later").tap()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
    }
}
