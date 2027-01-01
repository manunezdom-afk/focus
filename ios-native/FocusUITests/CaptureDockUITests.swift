import XCTest

/// Lo que estrena la build 78: la barra para escribir o hablar en Tareas y Agenda, y las novedades
/// de cada actualización.
final class CaptureDockUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    /// El aviso de lo guardado se va solo: `notice` lo deja puesto para mirarlo con calma, o dice cuánto dura.
    private func launch(_ arguments: [String], notice: String = "--notices-stay") {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--nova-preview-flow", "--nova-preview-delay=0.3", notice] + arguments
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch
        if button.exists { return button }
        return app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private var input: XCUIElement { app.textViews["capture.input"] }

    private func tab(_ title: String) {
        let button = app.tabBars.buttons[title]
        XCTAssertTrue(button.waitForExistence(timeout: 30), title)
        button.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: button)
        if XCTWaiter.wait(for: [selected], timeout: 3) != .completed { button.tap() }
        XCTAssertTrue(button.isSelected, "No se abrió \(title)")
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func wait(_ element: XCUIElement, _ format: String, _ words: String) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: format, words), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed, element.debugDescription)
    }

    private func isGone(_ element: XCUIElement) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)], timeout: 25) == .completed
    }

    private func day(_ days: Int) -> XCUIElement {
        let calendar = Calendar.current
        let date = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: Date()))!
        return element("agenda.day.\(Int(date.timeIntervalSince1970))")
    }

    /// Se pide mirando la agenda: la respuesta sale ahí mismo y la agenda va al día de lo que se agendó.
    func testAskingFromTheAgendaAnswersThere() {
        launch(["--home-preview=activities"])
        tab("Agenda")
        XCTAssertTrue(input.waitForExistence(timeout: 20), app.debugDescription)
        day(1).tap()
        screenshot("Agenda con la barra")
        input.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20))
        input.typeText("Hoy tengo fútbol a las 21:00")
        screenshot("Agenda, escribiendo")
        // En un iPhone chico la tira de días queda más arriba: se ve el día elegido.
        XCTAssertTrue(app.staticTexts["Mañana"].firstMatch.isHittable, "Se sigue viendo la agenda mientras se escribe")
        element("capture.send").tap()
        let result = element("capture.result")
        XCTAssertTrue(result.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(result.label.contains("Fútbol"), result.label)
        XCTAssertTrue(app.tabBars.buttons["Agenda"].isSelected || !app.tabBars.buttons["Agenda"].isHittable)
        screenshot("Agenda, respuesta")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'event.edit.' AND label CONTAINS 'Fútbol'")).firstMatch
            .waitForExistence(timeout: 20), "La agenda vuelve al día de lo que se agendó")
        element("capture.answer.close").tap()
        XCTAssertTrue(isGone(result))
        screenshot("Agenda, respuesta cerrada")
    }

    /// El aviso de lo guardado se va solo en cada lugar donde Focus responde, y deja la pestaña como estaba. Lo que dijo sigue en
    /// la conversación.
    func testTheNoticeLeavesByItself() {
        for (index, title) in ["Agenda", "Tareas", "Hoy"].enumerated() {
            app.terminate()
            launch(["--home-preview=activities"], notice: "--notice-seconds=8")
            tab(title)
            XCTAssertTrue(input.waitForExistence(timeout: 20), app.debugDescription)
            openKeyboard(in: input)
            input.typeText("Hoy tengo fútbol a las 21:00")
            element("capture.send").tap()
            let result = element("capture.result")
            XCTAssertTrue(result.waitForExistence(timeout: 30), app.debugDescription)
            XCTAssertEqual(element("capture.done").label, "Focus te lo agendó")
            XCTAssertTrue(result.label.contains("Fútbol"), result.label)
            XCTAssertFalse(app.buttons["capture.answer.close"].exists, "Se va solo: no lleva equis")
            XCTAssertFalse(app.buttons["capture.history"].exists)
            screenshot("\(title), aviso")
            XCTAssertTrue(isGone(result), "El aviso sigue en \(title)")
            screenshot("\(title), aviso que se fue")
            // No vuelve al cambiar de pestaña.
            for other in ["Tareas", "Hoy", "Agenda"] where other != title { tab(other) }
            tab(title)
            XCTAssertFalse(result.exists)
            guard index == 0 else { continue }
            openConversation(in: app)
            XCTAssertTrue(app.staticTexts["Guardado en Focus"].waitForExistence(timeout: 20), app.debugDescription)
        }
    }

    /// Una respuesta corta se va sola, igual que lo guardado; lo que pregunta algo espera, con su equis.
    func testAShortAnswerLeavesByItself() {
        for (title, look) in [("Agenda", []), ("Hoy", ["--appearance=dark"]), ("Hoy", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])] {
            app.terminate()
            // En un equipo lento, mirar el aviso toma varios segundos.
            launch(["--home-preview=activities"] + look, notice: "--notice-seconds=14")
            tab(title)
            XCTAssertTrue(input.waitForExistence(timeout: 20), app.debugDescription)
            openKeyboard(in: input)
            input.typeText("En el aviso recuérdame llevar las toallas")
            element("capture.send").tap()
            let result = element("capture.result")
            XCTAssertTrue(result.waitForExistence(timeout: 30), app.debugDescription)
            XCTAssertTrue(result.label.contains("Llevar las toallas"), result.label)
            XCTAssertTrue(app.buttons["capture.history"].isHittable)
            XCTAssertFalse(app.buttons["capture.answer.close"].exists, "Se va sola: no lleva equis")
            screenshot("\(title), respuesta corta \(look.last ?? "en claro")")
            XCTAssertTrue(isGone(result), "La respuesta sigue en \(title)")
            screenshot("\(title), respuesta que se fue \(look.last ?? "en claro")")
        }
        app.terminate()
        launch(["--home-preview=activities", "--nova-preview-city"], notice: "--notice-seconds=1")
        tab("Tareas")
        openKeyboard(in: input)
        input.typeText("Quiero ir a la playa")
        element("capture.send").tap()
        let question = element("capture.result")
        XCTAssertTrue(question.waitForExistence(timeout: 30), app.debugDescription)
        Thread.sleep(forTimeInterval: 4)
        XCTAssertTrue(question.exists, "Una pregunta espera su respuesta")
        element("capture.answer.close").tap()
        XCTAssertTrue(isGone(question))
    }

    /// Con la letra más grande se lee qué quedó guardado, y se va igual.
    func testTheNoticeWithTheBiggestLetters() {
        for title in ["Agenda", "Hoy"] {
            app.terminate()
            launch(["--home-preview=activities", "--appearance=dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"],
                   notice: "--notice-seconds=8")
            tab(title)
            XCTAssertTrue(input.waitForExistence(timeout: 20), app.debugDescription)
            openKeyboard(in: input)
            input.typeText("Hoy tengo fútbol a las 21:00")
            element("capture.send").tap()
            let result = element("capture.result")
            XCTAssertTrue(result.waitForExistence(timeout: 30), app.debugDescription)
            XCTAssertTrue(element("capture.done").isHittable, "No se alcanza a leer en \(title)")
            screenshot("\(title), aviso con la letra más grande")
            XCTAssertTrue(isGone(result), "El aviso sigue en \(title)")
            screenshot("\(title), sin el aviso, con la letra más grande")
        }
    }

    /// Con lo que dura de verdad: a los pocos segundos ya no está. Tocarlo antes abre la conversación.
    func testTheNoticeIsShortAndOpensTheConversation() {
        launch(["--home-preview=activities"], notice: "--reduce-nothing")
        tab("Agenda")
        openKeyboard(in: input)
        input.typeText("Hoy tengo fútbol a las 21:00")
        element("capture.send").tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'event.edit.' AND label CONTAINS 'Fútbol'")).firstMatch
            .waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(isGone(element("capture.result")))
        app.terminate()
        launch(["--home-preview=activities"])
        tab("Tareas")
        openKeyboard(in: input)
        input.typeText("Hoy tengo fútbol a las 21:00")
        element("capture.send").tap()
        XCTAssertTrue(element("capture.done").waitForExistence(timeout: 30))
        element("capture.done").tap()
        XCTAssertTrue(app.buttons["nova.back"].waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Lo mismo desde un día del final de la tira: además de decir «Hoy», el día elegido queda a la vista.
    func testAskingFromAFarAwayDayBringsTheDayIntoView() {
        launch(["--home-preview=activities"])
        tab("Agenda")
        openDay(11, in: app)
        openKeyboard(in: input)
        input.typeText("Hoy tengo fútbol a las 21:00")
        element("capture.send").tap()
        XCTAssertTrue(element("capture.result").waitForExistence(timeout: 30), app.debugDescription)
        let today = day(0), screen = app.windows.firstMatch.frame
        let arrived = NSPredicate { _, _ in today.isSelected && screen.contains(today.frame) }
        let wait = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: arrived, object: nil)], timeout: 12)
        screenshot("Agenda, de un día lejano a hoy")
        XCTAssertTrue(wait == .completed || arrived.evaluate(with: nil), "Hoy quedó en \(today.frame)")
    }

    func testAskingFromTasksAnswersThereAndTheDraftFollowsTheTabs() {
        launch(["--home-preview=three", "--appearance=dark"])
        tab("Tareas")
        XCTAssertTrue(input.waitForExistence(timeout: 20), app.debugDescription)
        openKeyboard(in: input)
        input.typeText("Comprar pan")
        // Bajar el teclado con el dedo, como en Mensajes.
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.98)))
        XCTAssertTrue(isGone(app.keyboards.firstMatch))
        for title in ["Agenda", "Hoy", "Tareas"] {
            tab(title)
            wait(input, "value == %@", "Comprar pan")
        }
        screenshot("Tareas en oscuro, con lo escrito")
        element("capture.send").tap()
        XCTAssertTrue(element("capture.result").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(input.value as? String, "")
        screenshot("Tareas en oscuro, respuesta")
        tab("Agenda")
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        XCTAssertFalse(element("capture.result").exists, "Se responde donde se preguntó")
    }

    func testDictatingFromTheAgenda() {
        launch(["--home-preview=activities", "--voice-preview=review"])
        tab("Agenda")
        XCTAssertTrue(element("capture.voice").waitForExistence(timeout: 20), app.debugDescription)
        element("capture.voice").tap()
        wait(input, "value CONTAINS %@", "21:00")
        screenshot("Agenda, dictando")
        // Cambiar de pestaña no borra lo dictado. En un equipo lento puede haber terminado sola, por el silencio.
        if element("voice.stop").exists { element("voice.stop").tap() }
        XCTAssertTrue(element("capture.voice").waitForExistence(timeout: 30))
        tab("Hoy")
        wait(input, "value CONTAINS %@", "21:00")
        element("capture.send").tap()
        XCTAssertTrue(element("capture.result").waitForExistence(timeout: 30), app.debugDescription)
    }

    /// Quien se saltó algunas ve solo lo de esas, con lo que corrigieron; lo demás queda en Ajustes.
    func testTheNewsTellOnlyWhatIsNew() {
        launch(["--home-preview=one", "--whats-new=83", "--whats-new-until=89"])
        for news in ["look", "quietDay", "modes", "errands", "desk", "more"] { turnNews(to: "news.\(news)", in: app) }
        XCTAssertFalse(element("news.birthdays").exists)
        XCTAssertFalse(element("news.choose").exists, "No hay nada que elegir")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'ya no va a tirones'")).firstMatch.exists)
        screenshot("Novedades, lo que se corrigió")
        element("news.later").tap()
        XCTAssertTrue(isGone(element("news.more")))
        openSettings("settings.news", in: app)
        // Lo más nuevo va arriba; lo de antes no existe hasta que se llega a ello.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'history.'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Novedades en Ajustes")
        // Todas juntas, una por una.
        element("history.all").tap()
        XCTAssertTrue(element("news.index").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(element("news.next").exists)
        element("news.close").tap()
        XCTAssertTrue(isGone(element("news.index")))
        for _ in 1...12 where !(element("history.quietDay").exists && element("history.quietDay").isHittable) { scroll(app) }
        element("history.quietDay").tap()
        XCTAssertTrue(element("news.quietDay").waitForExistence(timeout: 20), "Ahí se vuelve a ver su ejemplo")
        element("news.later").tap()
        XCTAssertTrue(isGone(element("news.quietDay")))
        for _ in 1...12 where !element("history.goals").exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element("history.goals").exists, "Ahí queda también lo de antes")
    }
}
