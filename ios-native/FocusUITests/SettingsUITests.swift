import XCTest

/// Ajustes: cada fila abre lo que dice su nombre y cuenta cómo está. También con cuenta, con la sesión cerrada y sin permisos.
final class SettingsUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String] = [], reset: Bool = true) {
        app.launchArguments = ["--ui-testing", "--palette=blue"] + (reset ? ["--reset-fixture"] : []) + arguments
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch
        return button.exists ? button : app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func shot(_ title: String) {
        Thread.sleep(forTimeInterval: 0.7)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func waitUntilSelected(_ id: String, line: UInt = #line) {
        let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: element(id))
        XCTAssertEqual(XCTWaiter.wait(for: [chosen], timeout: 20), .completed, id, line: line)
    }

    private func check(_ id: String, says words: String, line: UInt = #line) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.element(id).label.contains(words) }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, "«\(element(id).label)» no dice «\(words)»", line: line)
    }

    func testEveryRowOpensWhatItSays() {
        launch(["--home-preview=three"])
        openSettings(in: app)
        shot("Ajustes")
        for (id, title) in [("account", "Tu cuenta"), ("personality", "Cómo te habla"), ("writing", "Cuándo te escribe"), ("memories", "Lo que sabe de ti"),
                            ("mode", "Vacaciones, pruebas o calma"), ("alerts", "Avisos"), ("connections", "Conexiones"), ("birthdays", "Cumpleaños"),
                            ("places", "Tus lugares"), ("look", "Color e ícono"), ("shortcuts", "Siri y botón de acción"), ("privacy", "Privacidad"), ("news", "Novedades")] {
            openRow("settings.\(id)", in: app)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), "\(id) no abre «\(title)»\n" + app.debugDescription)
            shot(title)
            backToSettings(in: app)
        }
        shot("Ajustes, abajo")
        XCTAssertTrue(element("settings.version").label.contains("build"))
        openRow("settings.tour", in: app)
        XCTAssertTrue(app.buttons["onboarding.start"].waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Lo que se cambia adentro se lee afuera, y sigue igual al volver a abrir Focus.
    func testTheRowsSayHowThingsAre() {
        launch()
        openSettings("settings.account", in: app)
        let name = app.textFields["settings.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 20))
        name.tap()
        name.typeText("Ana\n")
        backToSettings(in: app)
        check("settings.account", says: "Ana")

        openRow("settings.writing", in: app)
        openRow("style.pace.0", in: app)
        waitUntilSelected("style.pace.0")
        backToSettings(in: app)
        check("settings.writing", says: "Solo cuando le hablas")

        openRow("settings.alerts", in: app)
        let reminders = app.switches["settings.reminders"].firstMatch
        XCTAssertTrue(reminders.waitForExistence(timeout: 20))
        reminders.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
        let off = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0'"), object: reminders)
        XCTAssertEqual(XCTWaiter.wait(for: [off], timeout: 20), .completed)
        XCTAssertFalse(element("settings.eventAlerts").exists, "Apagados no hay cuándo elegir")
        backToSettings(in: app)
        check("settings.alerts", says: "Apagados")

        openRow("settings.appearance", in: app)
        app.buttons["Oscuro"].tap()
        check("settings.appearance", says: "Oscuro")
        shot("Ajustes con lo elegido")
        app.terminate()

        launch(reset: false)
        openSettings(in: app)
        check("settings.account", says: "Ana")
        check("settings.writing", says: "Solo cuando le hablas")
        check("settings.alerts", says: "Apagados")
        check("settings.appearance", says: "Oscuro")
    }

    /// Lo que hay que arreglar está arriba de todo, y se arregla desde ahí.
    func testWhatNeedsAttentionIsOnTop() {
        launch(["--home-preview=activities", "--session-ended", "--notifications=denied"])
        openSettings(in: app)
        XCTAssertTrue(element("settings.signInAgain").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(element("settings.notificationsDenied").waitForExistence(timeout: 20), app.debugDescription)
        check("settings.account", says: "Tu sesión se cerró")
        check("settings.alerts", says: "El iPhone no los permite")
        shot("Lo que hay que arreglar")
        openRow("settings.alerts", in: app)
        XCTAssertTrue(element("settings.openNotificationSettings").waitForExistence(timeout: 20))
        XCTAssertFalse(element("settings.requestNotifications").exists)
        shot("Avisos sin permiso")
        app.terminate()

        launch(["--home-preview=sync-error", "--signed-in"])
        openSettings(in: app)
        check("settings.account", says: "Falta guardar")
        openRow("settings.account", in: app)
        XCTAssertTrue(element("settings.sync").waitForExistence(timeout: 20))
        shot("Falta guardar lo último")
    }

    /// Con cuenta: el correo, salir y eliminarla, que pide escribirlo.
    func testTheAccountPage() {
        launch(["--signed-in"])
        openSettings("settings.account", in: app)
        XCTAssertTrue(app.staticTexts["qa@example.com"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(element("settings.account.signIn").exists)
        shot("Con cuenta")
        openRow("settings.signOut", in: app)
        let cancel = app.buttons["Cancelar"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 20), app.debugDescription)
        shot("Cerrar sesión pregunta antes")
        cancel.tap()
        openRow("settings.deleteAccount", in: app)
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        shot("Eliminar la cuenta pide escribirlo")
        app.alerts.buttons["Cancelar"].tap()
        XCTAssertTrue(element("settings.deleteAccount").waitForExistence(timeout: 20))
    }

    func testInDarkAndWithTheLargestText() {
        for (name, arguments) in [("oscuro", ["--appearance=dark"]), ("letra grande", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])] {
            for page in ["account", "writing", "alerts", "privacy", "about", "mode"] {
                launch(["--home-preview=three", "--signed-in", "--settings-preview=\(page)"] + arguments)
                XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 30))
                shot("\(page), \(name)")
                scroll(app)
                shot("\(page), \(name), más abajo")
            }
            launch(["--home-preview=three", "--settings-preview"] + arguments)
            XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 30))
            shot("Ajustes, \(name)")
            for step in 1...3 { scroll(app); shot("Ajustes, \(name), más abajo \(step)") }
        }
    }
}
