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
        XCTAssertTrue(app.buttons["onboarding.close"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Cómo funciona Focus")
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
        settled("settings.appearance", in: app)
        settingsFollow(isDark: true, "Al abrir Focus otra vez")
    }

    /// Cerrar con una respuesta a medias pregunta qué hacer con ella, y cada salida hace lo que dice.
    func testClosingWithAnAnswerHalfWayAsksFirst() {
        launch()
        openSettings("settings.memories", in: app)
        func answer(_ option: String) {
            openRow("about.start", in: app)
            let choice = app.buttons["know.option.\(option)"]
            XCTAssertTrue(choice.waitForExistence(timeout: 20), app.debugDescription)
            choice.tap()
            app.buttons["know.close"].tap()
            XCTAssertTrue(question.waitForExistence(timeout: 20), app.debugDescription)
        }
        let question = app.alerts["¿Guardo esta respuesta?"]
        answer("estudio")
        shot("¿Guardo esta respuesta?")
        question.buttons["Seguir aquí"].tap()
        waitUntilGone(question)
        XCTAssertTrue(app.buttons["know.option.estudio"].isSelected, "Seguir aquí no pierde la respuesta")
        app.buttons["know.close"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 20))
        question.buttons["Cerrar sin guardarla"].tap()
        XCTAssertTrue(element("about.start").waitForExistence(timeout: 20))
        XCTAssertFalse(element("about.change.ocupacion").exists, "No la guarda")
        answer("trabajo")
        question.buttons["Guardar y cerrar"].tap()
        XCTAssertTrue(element("about.change.ocupacion").waitForExistence(timeout: 20), app.debugDescription)
        shot("Con la respuesta guardada")
    }

    private func waitUntilGone(_ element: XCUIElement, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, line: line)
    }

    /// El tema se cambia con la hoja abierta: el título tiene que seguir leyéndose (quedaba negro sobre negro).
    func testTheTitleIsReadableAfterChangingTheTheme() {
        launch(["--appearance=light"])
        openSettings(in: app)
        for (theme, isDark) in [("Oscuro", true), ("Claro", false), ("Oscuro", true), ("Como el iPhone", false)] {
            openRow("settings.appearance", in: app)
            let option = app.buttons[theme].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 20), theme)
            option.tap()
            check("settings.appearance", says: theme)
            settingsFollow(isDark: isDark, "Tema: \(theme)")
            // Lo que se abre desde ahí salía con el tema anterior.
            openRow("settings.tour", in: app)
            let close = app.buttons["onboarding.close"]
            XCTAssertTrue(close.waitForExistence(timeout: 20), app.debugDescription)
            follows(isDark: isDark, [close], "Cómo funciona Focus, \(theme)")
            close.tap()
            XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 20))
        }
        // Y con «Como el iPhone», cuando el iPhone cambia solo.
        addTeardownBlock { @MainActor in XCUIDevice.shared.appearance = .light }
        for isDark in [true, false] {
            XCUIDevice.shared.appearance = isDark ? .dark : .light
            settingsFollow(isDark: isDark, isDark ? "El iPhone pasa a oscuro" : "El iPhone pasa a claro")
        }
        openRow("settings.alerts", in: app)
        XCTAssertTrue(app.navigationBars["Avisos"].waitForExistence(timeout: 20))
        shot("Avisos después de cambiar el tema")
    }

    /// El título y la fila del tema: el fondo es el del tema, y las letras se leen encima.
    private func settingsFollow(isDark: Bool, _ moment: String) {
        follows(isDark: isDark, [app.navigationBars["Ajustes"].staticTexts["Ajustes"].firstMatch, element("settings.appearance")], moment)
    }

    private func follows(isDark: Bool, _ parts: [XCUIElement], _ moment: String) {
        let followed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            parts.map(self.brightness).allSatisfy { isDark ? $0.background < 0.3 && $0.words > 0.7 : $0.background > 0.85 && $0.words < 0.4 }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [followed], timeout: 10), .completed, "\(moment): \(parts.map(brightness))")
        shot(moment)
    }

    /// El tono que más se repite en una parte de la pantalla y el que más se aleja de él, de 0 (negro) a 1 (blanco).
    private func brightness(of element: XCUIElement) -> (background: Double, words: Double) {
        guard element.exists, let image = element.screenshot().image.cgImage else { return (0, 0) }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height)
        let context = CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        var times = [Int](repeating: 0, count: 256)
        for pixel in pixels { times[Int(pixel)] += 1 }
        let background = times.indices.max { times[$0] < times[$1] } ?? 0
        let words = pixels.max { abs(Int($0) - background) < abs(Int($1) - background) } ?? 0
        return (Double(background) / 255, Double(words) / 255)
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
        let mail = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'qa@example.com'")).firstMatch
        XCTAssertTrue(mail.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(element("settings.account.signIn").exists)
        shot("Con cuenta")
        openRow("settings.signOut", in: app)
        // Al centro y con las dos salidas a la vista: en iOS 26 salía arriba, junto al correo, y sin «Cancelar».
        let question = app.alerts["¿Cerrar sesión?"]
        XCTAssertTrue(question.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(question.buttons["Cerrar sesión"].exists)
        shot("Cerrar sesión pregunta antes")
        question.buttons["Cancelar"].tap()
        waitUntilGone(question)
        XCTAssertTrue(mail.exists, "Cancelar no cierra la sesión")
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
