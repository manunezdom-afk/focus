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

    private func openSettings() {
        XCTAssertTrue(element("today.settings").waitForExistence(timeout: 30))
        element("today.settings").tap()
        XCTAssertTrue(element("settings.close").waitForExistence(timeout: 20))
    }

    func testTheToneAndThePaceAreChosenAndStay() {
        launch()
        openSettings()
        reveal("settings.personality").tap()
        XCTAssertTrue(element("style.tone.focus").waitForExistence(timeout: 20))
        screenshot("Cómo te habla")
        reveal("style.tone.exigente").tap()
        let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: element("style.tone.exigente"))
        XCTAssertEqual(XCTWaiter.wait(for: [chosen], timeout: 20), .completed)
        XCTAssertFalse(element("style.tone.focus").isSelected)
        reveal("style.pace.0").tap()
        let quiet = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: element("style.pace.0"))
        XCTAssertEqual(XCTWaiter.wait(for: [quiet], timeout: 20), .completed)
        screenshot("Exigente y en silencio")
        XCTAssertFalse(element("style.pace.3").exists, "Sin cuenta no se ofrecen mensajes escritos con IA")
        app.terminate()

        launch(reset: false)
        openSettings()
        let row = reveal("settings.personality")
        XCTAssertTrue("\(row.label) \(row.value ?? "")".contains("Exigente"), row.debugDescription)
        row.tap()
        XCTAssertTrue(element("style.tone.exigente").waitForExistence(timeout: 20))
        XCTAssertTrue(reveal("style.pace.0").isSelected)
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
        openSettings()
        reveal("settings.shortcuts").tap()
        XCTAssertTrue(element("shortcuts.tell").waitForExistence(timeout: 20))
        screenshot("Siri y botón de acción")
    }

    /// Una novedad con su propia página se abre desde ahí, y al volver sigue todo escrito.
    func testTheNewsLeadToWhatTheyTell() {
        launch(["--home-preview=one", "--whats-new=81"])
        let topics = element("news.topics")
        XCTAssertTrue(topics.waitForExistence(timeout: 40), "Los mensajes llegan solos")
        XCTAssertTrue(element("news.errands").exists)
        XCTAssertFalse(element("news.opinions").exists, "Eso ya se le contó")
        XCTAssertFalse(element("news.choose").exists, "No hay nada que elegir")
        Thread.sleep(forTimeInterval: 1.5)
        screenshot("Novedades de esta build")
        topics.tap()
        XCTAssertTrue(app.navigationBars["Temas que sigues"].waitForExistence(timeout: 20), app.debugDescription)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(element("news.later").waitForExistence(timeout: 20))
        element("news.later").tap()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
    }
}
