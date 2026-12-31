import XCTest

/// Un calendario que se agrega con su enlace, y la música de la sesión de foco.
final class SchoolUITests: FocusUITestCase {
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

    @discardableResult
    private func wait(_ id: String, _ line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(element(id).waitForExistence(timeout: 30), id + "\n" + app.debugDescription, line: line)
        return element(id)
    }

    private func waitForText(_ part: String, _ line: UInt = #line) {
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch.waitForExistence(timeout: 20), part + "\n" + app.debugDescription, line: line)
    }

    /// En un iPhone chico la hoja se abre hasta la mitad, y los avisos quedan más abajo de lo que se ve.
    private func reachText(_ part: String, _ line: UInt = #line) {
        let text = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
        for _ in 0..<6 where !text.waitForExistence(timeout: 2) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(text.exists, part + "\n" + app.debugDescription, line: line)
    }

    /// Lo busca bajando, y no lo toca mientras se mueve.
    private func reach(_ element: XCUIElement, _ line: UInt = #line) -> XCUIElement {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists && element.isHittable, app.debugDescription, line: line)
        Thread.sleep(forTimeInterval: 0.6)
        return element
    }

    /// Una página más atrás, hasta ver lo suyo.
    private func back(to id: String, _ line: UInt = #line) {
        app.navigationBars.buttons.firstMatch.tap()
        wait(id, line)
    }

    private func write(_ address: String) {
        // Con la letra grande puede haber quedado detrás de la barra de arriba.
        openRow("links.field", in: app)
        element("links.field").typeText(address)
        wait("links.add").tap()
    }

    private func openCalendars() {
        openSettings("settings.connections", in: app)
        openRow("connections.links", in: app)
        wait("links.field")
    }

    /// Lo que no sirve dice por qué; lo que sirve llena la agenda, se marca hecho y se quita.
    func testACalendarIsAddedWithItsLink() {
        launch(["--links-preview", "--home-preview=one", "--notices-stay"])
        openCalendars()
        shot("Sin calendarios")
        write("https://canvas.example.edu/pagina")
        waitForText("Ese enlace abre una página y no un calendario")
        shot("No es un calendario")
        app.buttons["Borrar el enlace"].firstMatch.tap()
        write("https://canvas.example.edu/feeds/calendars/user_abc.ics")

        // Se abre lo que trajo.
        wait("link.alerts")
        waitForText("Entregar Ensayo 2")
        waitForText("Control 3")
        shot("Lo que trajo")
        XCTAssertEqual(app.switches["link.alerts"].firstMatch.value as? String, "1", "Avisa de fábrica")
        back(to: "links.row.Canvas")
        shot("Con uno")
        back(to: "connections.links")
        backToSettings(in: app)
        wait("settings.close").tap()

        openTab("Agenda", in: app)
        openDay(1, in: app)
        let essay = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Entregar Ensayo 2'")).firstMatch
        XCTAssertTrue(essay.waitForExistence(timeout: 20), app.debugDescription)
        shot("En Agenda")
        essay.tap()
        XCTAssertTrue(wait("event.fromIPhone").label.contains("Canvas"), app.debugDescription)
        reachText("El día antes")
        shot("La entrega")
        wait("event.cancel").tap()

        openTab("Hoy", in: app)
        openCalendars()
        reach(element("links.row.Canvas")).tap()
        reach(element("link.remove")).tap()
        app.alerts.buttons["Quitar"].firstMatch.tap()
        wait("links.field")
        XCTAssertFalse(element("links.row.Canvas").exists)
    }

    /// Pegado en la conversación: se agrega solo, y el enlace no queda a la vista.
    func testPastingItInTheConversation() {
        launch(["--links-preview", "--home-preview=one", "--nova-preview-flow", "--nova-preview-delay=0.3", "--notices-stay"])
        wait("capture.input").tap()
        element("capture.input").typeText("Este es mi calendario: https://canvas.example.edu/feeds/calendars/user_abc.ics")
        wait("capture.send").tap()
        waitForText("Agregué «Canvas» a tu agenda")
        shot("Agregado en Hoy")
        openConversation(in: app)
        waitForText("(enlace de canvas.example.edu)")
        shot("En la conversación")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'user_abc'")).firstMatch.exists, "El enlace es secreto")
    }

    /// Pega su lista una vez: al empezar se abre en su app.
    func testTheMusicOfTheSession() {
        UIPasteboard.general.string = "https://open.spotify.com/playlist/37i9dQZF1DX?si=abc"
        launch(["--home-preview=one", "--outside-apps="])
        wait("today.new").tap()
        app.buttons["Sesión de foco"].firstMatch.tap()
        wait("session.start")
        // En un iPhone chico queda detrás de «Empezar».
        let choose = element("session.music.choose")
        for _ in 0..<6 where !choose.exists || choose.frame.maxY > element("session.start").frame.minY - 12 { app.swipeUp(velocity: .slow) }
        reach(choose).tap()
        wait("music.app")
        shot("Los pasos")
        let paste = app.buttons["Pegar"].firstMatch
        reach(paste).tap()
        waitForText("Lista de Spotify")
        shot("La lista, elegida")
        back(to: "session.start")
        let toggle = app.switches["session.music"].firstMatch
        for _ in 0..<6 where !toggle.exists || toggle.frame.maxY > element("session.start").frame.minY - 12 { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(toggle.waitForExistence(timeout: 20), app.debugDescription)
        waitForText("Lista de Spotify")
        XCTAssertEqual(toggle.value as? String, "1")
        shot("Con su lista")
        wait("session.start").tap()
        wait("session.music.open")
        shot("En la sesión")
        let badge = app.staticTexts["hilante.qa"].firstMatch
        wait("session.close").tap()
        let opened = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS 'open.spotify.com/playlist/37i9dQZF1DX'"), object: badge)
        XCTAssertEqual(XCTWaiter.wait(for: [opened], timeout: 20), .completed, app.debugDescription)
        XCTAssertFalse((badge.value as? String ?? "").contains("si=abc"), "No dice quién lo compartió")
    }

    /// Desde Ajustes: elige su lista siguiendo los pasos, la abre, y de ahí empieza una sesión. Lo que no es un enlace de música se dice.
    func testTheMusicIsChosenInSettings() {
        UIPasteboard.general.string = "una lista cualquiera"
        launch(["--home-preview=one", "--outside-apps=spotify"])
        openSettings("settings.music", in: app)
        XCTAssertTrue(app.navigationBars["Tu música"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Tu música, los pasos")
        openRow("music.app.open", in: app)
        let paste = app.buttons["Pegar"].firstMatch
        reach(paste).tap()
        wait("music.problem")
        shot("Lo copiado no es música")
        UIPasteboard.general.string = "https://music.apple.com/cl/playlist/para-leer/pl.u-1"
        reach(paste).tap()
        XCTAssertTrue(element("music.list").waitForExistence(timeout: 20) || app.staticTexts["Lista de Apple Music"].firstMatch.exists, app.debugDescription)
        XCTAssertFalse(element("music.problem").exists)
        shot("Tu música, elegida")
        openRow("music.session", in: app)
        wait("session.start")
        shot("La sesión, con su lista")
        XCTAssertTrue(reach(app.switches["session.music"].firstMatch).isHittable)
    }
}
