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
                            ("mode", "Vacaciones, pruebas o calma"), ("connections", "Conexiones"), ("music", "Tu música"), ("health", "Salud"), ("alerts", "Avisos"), ("birthdays", "Cumpleaños"),
                            ("places", "Tus lugares"), ("look", "Color e ícono"), ("shortcuts", "Siri y botón de acción"), ("privacy", "Privacidad"), ("news", "Novedades")] {
            openRow("settings.\(id)", in: app)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), "\(id) no abre «\(title)»\n" + app.debugDescription)
            shot(title)
            backToSettings(in: app)
        }
        shot("Ajustes, abajo")
        XCTAssertTrue(element("settings.version").label.contains("build"))
    }

    /// «Qué puede hacer Focus»: cada cosa muestra su ejemplo, desde ahí se prueba, y al final está la bienvenida.
    func testWhatFocusCanDo() {
        launch(["--home-preview=three"])
        openSettings("settings.guide", in: app)
        XCTAssertTrue(app.navigationBars["Qué puede hacer Focus"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Qué puede hacer Focus")
        openRow("guide.music", in: app)
        XCTAssertTrue(element("scene.music.card").waitForExistence(timeout: 20), app.debugDescription)
        shot("Su ejemplo")
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Tu música"].waitForExistence(timeout: 20), app.debugDescription)
        // Con un solo ejemplo no hay «Siguiente»: se cierra con «Listo».
        let close = element("news.later")
        // Justo cuando la página termina de entrar, el simulador a veces pierde el primer toque en «Atrás».
        for _ in 0..<3 {
            app.navigationBars.buttons.firstMatch.tap()
            if close.waitForExistence(timeout: 8) { break }
        }
        XCTAssertTrue(close.exists, app.debugDescription)
        close.tap()
        openRow("settings.tour", in: app)
        XCTAssertTrue(app.buttons["onboarding.close"].waitForExistence(timeout: 20), app.debugDescription)
        shot("La bienvenida otra vez")
        app.buttons["onboarding.close"].tap()
        XCTAssertTrue(app.navigationBars["Qué puede hacer Focus"].waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Conexiones tiene todas las apps, y cada una dice cómo se usa.
    func testEveryAppSaysHowItIsUsed() {
        launch(["--home-preview=three", "--connections-preview", "--outside-apps=spotify,waze,comgooglemaps,whatsapp"])
        openSettings("settings.connections", in: app)
        shot("Conexiones")
        for (id, title) in [("links", "Pruebas y entregas"), ("health", "Salud"), ("music", "Tu música"), ("routes", "Cómo llegar"), ("reach", "Llamar y escribir")] {
            openRow("connections.\(id)", in: app)
            if id == "links" { XCTAssertTrue(element("links.field").waitForExistence(timeout: 20), app.debugDescription) }
            else { XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), "\(id) no abre «\(title)»\n" + app.debugDescription) }
            shot(title)
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.navigationBars["Conexiones"].waitForExistence(timeout: 20), app.debugDescription)
        }
    }

    /// Quien también lleva el calendario del trabajo: lo de Focus queda ahí, con su nombre o solo como «Ocupado», y se puede dejar.
    func testWhatIsInFocusIsCopiedToAnotherCalendar() {
        launch(["--calendar-preview", "--home-preview=activities"])
        openSettings("settings.connections", in: app)
        openRow("connections.calendar", in: app)
        XCTAssertTrue(app.navigationBars["Tu calendario"].waitForExistence(timeout: 20), app.debugDescription)
        func choose(_ option: String) {
            openRow("calendar.copy.place", in: app)
            let wanted = app.buttons[option].firstMatch
            XCTAssertTrue(wanted.waitForExistence(timeout: 20), app.debugDescription)
            wanted.tap()
        }
        func answer(_ option: String, to question: String) {
            let alert = app.alerts[question]
            XCTAssertTrue(alert.waitForExistence(timeout: 20), app.debugDescription)
            shot(question.filter { $0.isLetter || $0 == " " })
            alert.buttons[option].tap()
        }
        XCTAssertFalse(element("calendar.copy.busy").exists, "Apagado hasta que la persona elige")
        choose("Trabajo · Outlook")
        answer("Cancelar", to: "¿Cómo se copian tus actividades?")
        XCTAssertFalse(element("calendar.copy.busy").exists)
        choose("Trabajo · Outlook")
        answer("Con sus nombres", to: "¿Cómo se copian tus actividades?")
        check("calendar.copy.count", says: "1 actividad")
        shot("Copiando en el del trabajo")
        let busy = app.switches["calendar.copy.busy"].firstMatch
        XCTAssertEqual(busy.value as? String, "0")
        settled("calendar.copy.busy", in: app)
        tapSwitch(busy)
        let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: busy)
        XCTAssertEqual(XCTWaiter.wait(for: [on], timeout: 20), .completed, "Solo se lee «Ocupado»")
        check("calendar.copy.count", says: "1 actividad")
        app.navigationBars.buttons.firstMatch.tap()
        check("connections.calendar", says: "copia lo tuyo en Trabajo · Outlook")
        shot("Conexiones, copiando")

        openRow("connections.calendar", in: app)
        choose("Ninguno")
        answer("Quitarlo de ese calendario", to: "¿Quitar también lo que ya se copió?")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: busy)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, app.debugDescription)
        check("calendar.copy.place", says: "Copiar en")
        shot("Sin copiar")
    }

    /// Arriba en Avisos se ve cómo llegan. El color se elige desde ahí, y el de prueba dice qué hacer para verlo.
    func testHowTheAlertsLook() {
        launch()
        openSettings("settings.alerts", in: app)
        XCTAssertTrue(element("alerts.look").waitForExistence(timeout: 20), app.debugDescription)
        shot("Cómo se ven")
        element("alerts.look.color").tap()
        let coral = app.buttons.matching(NSPredicate(format: "identifier == 'look.color' AND label == 'Coral'")).firstMatch
        XCTAssertTrue(coral.waitForExistence(timeout: 20), app.debugDescription)
        coral.tap()
        XCTAssertTrue(coral.isSelected)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        check("alerts.look.color", says: "Coral")
        shot("Cómo se ven, en coral")
        element("alerts.look.try").tap()
        check("alerts.look.try", says: "Bloquea el iPhone")
        shot("Uno de prueba, en camino")
    }

    /// Si el iPhone dejó en blanco una tarjeta, ahí mismo dice por qué los avisos llegan distintos y cómo se arregla. Si no, no dice nada.
    func testItSaysWhenTheCardsAreNotShowing() {
        launch()
        openSettings("settings.alerts", in: app)
        XCTAssertTrue(element("alerts.look").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(element("alerts.look.blank").exists)
        app.terminate()
        launch(["--cards-blank"])
        openSettings("settings.alerts", in: app)
        check("alerts.look.blank", says: "reiniciar el iPhone")
        shot("Sin tarjetas por ahora")
    }

    /// Bajar por una página con el dedo sobre un interruptor no lo cambia; un toque sí. Hasta iOS 18 también lo cambiaba.
    func testSlidingOverASwitchDoesNotChangeIt() {
        launch()
        openSettings("settings.alerts", in: app)
        let reminders = app.switches["settings.reminders"].firstMatch
        XCTAssertTrue(reminders.waitForExistence(timeout: 20), app.debugDescription)
        shot("Avisos")
        XCTAssertEqual(reminders.frame.height, 44, accuracy: 9, "La fila mide como siempre")
        let before = reminders.value as? String
        // Como quien desliza, y con el dedo quieto un momento antes. Desde iOS 26 es el interruptor del iPhone, tal cual.
        var stills = [0.0]
        if #unavailable(iOS 26.0) { stills.append(0.2) }
        for still in stills {
            for distance in [-90.0, 90] {
                let knob = reminders.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5))
                knob.press(forDuration: still, thenDragTo: knob.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .default, thenHoldForDuration: 0.3)
                Thread.sleep(forTimeInterval: 1)
                // En un iPhone chico la fila se fue de la pantalla: se vuelve a ella, por fuera de los interruptores, para mirarla.
                for _ in 0..<4 where !reminders.exists { scroll(app, down: false); Thread.sleep(forTimeInterval: 0.6) }
                XCTAssertEqual(reminders.value as? String, before, "Deslizar \(distance) tras \(still) s lo cambió")
            }
        }
        reminders.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", before ?? ""), object: reminders)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed, "Un toque sí lo cambia")
        shot("Avisos, después del toque")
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

    /// Deslizar partiendo sobre un botón solo mueve la página. En iOS 18, dentro de una hoja, también lo apretaba.
    func testSlidingOverAButtonDoesNotPressIt() {
        launch()
        openSettings(in: app)
        func slide(_ row: XCUIElement, by distance: CGFloat, _ velocity: XCUIGestureVelocity, hold: TimeInterval) {
            let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: velocity, thenHoldForDuration: hold)
            // Lo que se abre tarda un momento en llegar.
            Thread.sleep(forTimeInterval: 1.2)
        }
        for id in ["settings.personality", "settings.writing", "settings.memories"] {
            let row = settled(id, in: app), before = row.frame
            slide(row, by: -180, .default, hold: 0.1)
            XCTAssertTrue(app.buttons["settings.close"].exists, "Deslizar abrió \(id)")
            XCTAssertLessThan(row.frame.minY, before.minY - 60, "La página no bajó")
        }
        // El tema abre un menú, y tampoco puede abrirlo.
        slide(settled("settings.appearance", in: app), by: 180, .default, hold: 0.1)
        XCTAssertFalse(app.buttons["Oscuro"].exists, "Deslizar abrió el menú del tema")
        // Un toque sí abre. Adentro, mover la hoja tampoco elige la respuesta que quedó bajo el dedo.
        openRow("settings.memories", in: app)
        openRow("about.start", in: app)
        let option = app.buttons["know.option.estudio"]
        XCTAssertTrue(option.waitForExistence(timeout: 20), app.debugDescription)
        slide(option, by: 90, .slow, hold: 0.3)
        XCTAssertTrue(option.exists)
        XCTAssertFalse(option.isSelected, "Mover la hoja eligió una respuesta")
        option.tap()
        waitUntilSelected("know.option.estudio")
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
        for (theme, isDark, opens) in [("Oscuro", true, true), ("Claro", false, false), ("Oscuro", true, false), ("Como el iPhone", false, true)] {
            openRow("settings.appearance", in: app)
            let option = app.buttons[theme].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 20), theme)
            option.tap()
            check("settings.appearance", says: theme)
            settingsFollow(isDark: isDark, "Tema: \(theme)")
            // Lo que se abre desde ahí salía con el tema anterior.
            guard opens else { continue }
            openRow("settings.guide", in: app)
            openRow("settings.tour", in: app)
            let close = app.buttons["onboarding.close"]
            XCTAssertTrue(close.waitForExistence(timeout: 20), app.debugDescription)
            follows(isDark: isDark, [close], "La bienvenida, \(theme)")
            close.tap()
            backToSettings(in: app)
        }
        // Y con «Como el iPhone», cuando el iPhone cambia solo.
        addTeardownBlock { @MainActor in XCUIDevice.shared.appearance = .light }
        for isDark in [true, false] {
            // Al volver de la guía, que está arriba, la fila del tema queda fuera de la pantalla: ahí no hay tono que mirar.
            settled("settings.appearance", in: app)
            XCUIDevice.shared.appearance = isDark ? .dark : .light
            // Hay simuladores que siguen claros aunque se les pida (los de iOS 17.5 y 27.2 en GitHub): ahí no hay qué seguir.
            if !isFollowing(isDark, titleAndTheme), phoneStays(isDark: isDark) { break }
            settingsFollow(isDark: isDark, isDark ? "El iPhone pasa a oscuro" : "El iPhone pasa a claro")
        }
        openRow("settings.alerts", in: app)
        XCTAssertTrue(app.navigationBars["Avisos"].waitForExistence(timeout: 20))
        shot("Avisos después de cambiar el tema")
    }

    /// El título y la fila del tema: el fondo es el del tema, y las letras se leen encima.
    private func settingsFollow(isDark: Bool, _ moment: String) { follows(isDark: isDark, titleAndTheme, moment) }

    private var titleAndTheme: [XCUIElement] {
        [app.navigationBars["Ajustes"].staticTexts["Ajustes"].firstMatch, element("settings.appearance")]
    }

    private func follows(isDark: Bool, _ parts: [XCUIElement], _ moment: String) {
        XCTAssertTrue(isFollowing(isDark, parts), "\(moment): \(parts.map(brightness))")
        shot(moment)
    }

    /// El iPhone no hizo caso: Configuración, que siempre lo sigue, tampoco cambió.
    private func phoneStays(isDark: Bool) -> Bool {
        let phone = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        phone.launch()
        XCTAssertTrue(phone.cells.firstMatch.waitForExistence(timeout: 40), phone.debugDescription)
        let tone = phone.screenshot().image.cgImage.map { self.tones(of: $0).background } ?? 0
        phone.terminate()
        app.activate()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 20), app.debugDescription)
        return isDark ? tone > 0.5 : tone < 0.5
    }

    private func isFollowing(_ isDark: Bool, _ parts: [XCUIElement]) -> Bool {
        let followed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            parts.map(self.brightness).allSatisfy { isDark ? $0.background < 0.3 && $0.words > 0.7 : $0.background > 0.85 && $0.words < 0.4 }
        }, object: nil)
        return XCTWaiter.wait(for: [followed], timeout: 10) == .completed
    }

    /// El tono que más se repite en una parte de la pantalla y el que más se aleja de él, de 0 (negro) a 1 (blanco).
    /// Se recorta de la pantalla entera: pedir la foto de una fila, o la de la app, justo cuando se vuelve a dibujar hace fallar la prueba.
    private func brightness(of element: XCUIElement) -> (background: Double, words: Double) {
        let picture = XCUIScreen.main.screenshot().image, scale = picture.scale
        guard let part = try? element.snapshot().frame, let screen = picture.cgImage else { return (0, 0) }
        guard let image = screen.cropping(to: part.applying(CGAffineTransform(scaleX: scale, y: scale)).integral) else { return (0, 0) }
        return tones(of: image)
    }

    private func tones(of image: CGImage) -> (background: Double, words: Double) {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height)
        let context = CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        var times = [Int](repeating: 0, count: 256)
        for pixel in pixels { times[Int(pixel)] += 1 }
        // El del medio, no el más repetido: en iOS 27 la barra de vidrio tiene muchos tonos, y las letras, uno solo.
        var seen = 0
        let background = times.indices.first { seen += times[$0]; return seen * 2 >= pixels.count } ?? 0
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

    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]

    /// Con la letra muy grande el menú del iPhone corta lo elegido: la fila lo dice entero y se elige sin salir de la página.
    /// Cuando abría otra página, en iOS 17 se redibujaba sin parar y la app quedaba pegada.
    func testWithTheLargestTextAChoiceIsReadWhole() {
        launch(["--birthday-preview=9"] + Self.largest)
        openSettings(in: app)
        for (row, title, choice, option) in [("settings.birthdays", "Cumpleaños", "birthdays.lead", "2 semanas antes"), ("settings.alerts", "Avisos", "settings.eventAlerts", "Solo si lo pido")] {
            openRow(row, in: app)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), app.debugDescription)
            openRow(choice, in: app)
            let wanted = app.buttons[option].firstMatch
            XCTAssertTrue(wanted.waitForExistence(timeout: 20), app.debugDescription)
            shot("\(title), para elegir")
            wanted.tap()
            check(choice, says: option)
            XCTAssertTrue(app.navigationBars[title].exists, "Elegir no sale de \(title)\n" + app.debugDescription)
            shot("\(title), elegido")
            backToSettings(in: app)
        }
    }

    /// Las páginas que están dentro de otra abren y vuelven a la suya, con la letra de siempre y con una muy grande.
    func testEveryPageInsideAPageOpens() {
        for (name, size) in [("", []), (", letra grande", Self.largest)] {
            launch(["--home-preview=three", "--birthday-preview=9"] + size)
            openSettings(in: app)
            for (page, title, inner) in [
                ("writing", "Cuándo te escribe", [("settings.daynotes.topics", "Temas que sigues"), ("settings.habits.open", "Tus costumbres")]),
                ("memories", "Lo que sabe de ti", [("about.habits", "Tus costumbres"), ("about.goals", "Tus metas"), ("about.topics", "Temas que sigues")]),
                ("connections", "Conexiones", [("connections.calendar", "Tu calendario"), ("connections.notion", "Notion")])
            ] {
                openRow("settings.\(page)", in: app)
                XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), "\(page)\(name)\n" + app.debugDescription)
                for (id, into) in inner {
                    openRow(id, in: app)
                    XCTAssertTrue(app.navigationBars[into].waitForExistence(timeout: 20), "\(id)\(name) no abre «\(into)»\n" + app.debugDescription)
                    shot("\(title) › \(into)\(name)")
                    app.navigationBars.buttons.firstMatch.tap()
                    XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), "\(id)\(name) no vuelve a «\(title)»\n" + app.debugDescription)
                }
                backToSettings(in: app)
            }
        }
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
