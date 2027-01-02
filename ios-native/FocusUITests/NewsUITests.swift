import XCTest

/// Las novedades de una actualización: salen al abrir, cada una con su ejemplo, y todos responden al tocarlos.
final class NewsUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String]) {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=one", "--palette=blue"] + arguments
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch
        return button.exists ? button : app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func option(_ id: String, _ index: Int = 0) -> XCUIElement { app.buttons.matching(identifier: id).element(boundBy: index) }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    /// Hasta dónde llega de verdad lo dibujado en una franja: las medidas de accesibilidad decían que la página
    /// estaba entera, y en la foto se veía más chica.
    private func drawnEnd(of frame: CGRect) throws -> CGFloat {
        let screen = try XCTUnwrap(app.screenshot().image.cgImage), width = app.windows.firstMatch.frame.width, scale = CGFloat(screen.width) / width
        let crop = try XCTUnwrap(screen.cropping(to: CGRect(x: 0, y: frame.midY * scale, width: width * scale, height: max(frame.height * 0.3 * scale, 4)).integral))
        var pixels = [UInt8](repeating: 0, count: crop.width * crop.height)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: crop.width, height: crop.height, bitsPerComponent: 8, bytesPerRow: crop.width,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
        let last = (0..<crop.width).last { column in
            (0..<crop.height).contains { abs(Int(pixels[$0 * crop.width + column]) - Int(pixels[$0 * crop.width + crop.width - 1])) > 100 }
        }
        return CGFloat(try XCTUnwrap(last)) / scale
    }

    private func waitUntilSelected(_ element: XCUIElement, line: UInt = #line) {
        let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [chosen], timeout: 20), .completed, line: line)
    }

    /// Quien se saltó varias las ve todas, tocando cada ejemplo, y puede ir directo a la que quiera.
    func testEveryExampleAnswers() throws {
        launch(["--whats-new=76", "--whats-new-until=89"])
        XCTAssertTrue(element("news.look").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(element("news.index").label, "Novedad 1 de 11")
        let coral = app.buttons.matching(NSPredicate(format: "identifier == 'scene.color' AND label == 'Coral'")).firstMatch
        XCTAssertTrue(coral.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1.2)
        shot("Novedad 1: color")
        coral.tap()
        waitUntilSelected(coral)
        Thread.sleep(forTimeInterval: 0.6)
        shot("Novedad 1: color, tocada")
        app.buttons.matching(NSPredicate(format: "identifier == 'scene.color' AND label == 'Azul'")).firstMatch.tap()

        turnNews(to: "news.quietDay", in: app)
        option("scene.idea", 1).tap()
        waitUntilSelected(option("scene.idea", 1))
        Thread.sleep(forTimeInterval: 0.6)
        shot("Novedad 2: día libre")

        turnNews(to: "news.modes", in: app)
        app.buttons["Semana de pruebas"].tap()
        waitUntilSelected(app.buttons["Semana de pruebas"])
        // Pasaban solos: el que se toca se queda.
        Thread.sleep(forTimeInterval: 2.4)
        XCTAssertTrue(app.buttons["Semana de pruebas"].isSelected, "Se queda en el que se eligió")
        shot("Novedad 3: modos")

        turnNews(to: "news.errands", in: app)
        Thread.sleep(forTimeInterval: 2)
        shot("Novedad 4: encargo, buscando")
        Thread.sleep(forTimeInterval: 2.5)
        option("scene.option", 1).tap()
        waitUntilSelected(option("scene.option", 1))
        shot("Novedad 4: encargo, elegido")

        turnNews(to: "news.desk", in: app)
        Thread.sleep(forTimeInterval: 0.9)
        shot("Novedad 5: decidir")
        for answer in ["scene.yes", "scene.no", "scene.yes"] {
            let button = app.buttons.matching(identifier: answer).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20))
            button.tap()
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertTrue(element("scene.again").waitForExistence(timeout: 20))
        shot("Novedad 5: todo decidido")

        turnNews(to: "news.birthdays", in: app)
        Thread.sleep(forTimeInterval: 0.6)
        shot("Novedad 6: el regalo")
        option("scene.gift").tap()
        XCTAssertTrue(app.buttons["Regalo abierto"].waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 0.35)
        shot("Novedad 6: el regalo, abierto")

        // Las que faltan están en la lista: se va directo a una, y a otra.
        for (title, id, count) in [("Y además", "news.more", "Novedad 11 de 11"), ("Dime qué te sirve", "news.opinions", "Novedad 8 de 11")] {
            element("news.index").tap()
            let row = app.buttons[title]
            XCTAssertTrue(row.waitForExistence(timeout: 20), app.debugDescription)
            shot("Novedades, la lista")
            row.tap()
            XCTAssertTrue(element(id).waitForExistence(timeout: 20), app.debugDescription)
            Thread.sleep(forTimeInterval: 1)
            XCTAssertEqual(element("news.index").label, count)
            shot("Novedades, directo a \(title)")
            // La página queda de frente y a todo el ancho, no como cuando va pasando.
            let name = element(id).frame
            XCTAssertEqual(try drawnEnd(of: name), name.maxX, accuracy: 9, "\(title) quedó dibujada de otro tamaño")
        }
        // Se cierra antes del final: dice dónde quedaron las demás.
        element("news.close").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Las demás quedan en Ajustes'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 20))
    }

    /// Las primeras de todas, que antes solo se nombraban.
    func testTheFirstExamplesAnswer() {
        launch(["--whats-new=63", "--whats-new-until=82"])
        XCTAssertTrue(element("news.topics").waitForExistence(timeout: 30), app.debugDescription)
        option("scene.topic", 2).tap()
        waitUntilSelected(option("scene.topic", 2))
        Thread.sleep(forTimeInterval: 0.6)
        shot("Primeras: temas")

        turnNews(to: "news.opinions", in: app)
        option("scene.opinion", 0).tap()
        waitUntilSelected(option("scene.opinion", 0))
        shot("Primeras: más así")

        turnNews(to: "news.research", in: app)
        let search = element("scene.research")
        func waitFor(_ words: String, line: UInt = #line) {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", words), object: search)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, search.label, line: line)
        }
        Thread.sleep(forTimeInterval: 1)
        shot("Primeras: investigar, buscando")
        waitFor("feria del libro")
        Thread.sleep(forTimeInterval: 0.7)
        shot("Primeras: investigar, encontró")
        search.tap()
        waitFor("maratón")
        Thread.sleep(forTimeInterval: 0.7)
        shot("Primeras: investigar, otra")

        turnNews(to: "news.bar", in: app)
        Thread.sleep(forTimeInterval: 1.4)
        shot("Primeras: la barra, escribiendo")
        let agenda = app.buttons.matching(NSPredicate(format: "identifier == 'scene.tab' AND label == 'Agenda'")).firstMatch
        agenda.tap()
        waitUntilSelected(agenda)
        Thread.sleep(forTimeInterval: 3.4)
        XCTAssertTrue(agenda.isSelected, "La que se toca se queda")
        shot("Primeras: la barra, en Agenda")

        turnNews(to: "news.goals", in: app)
        Thread.sleep(forTimeInterval: 2.2)
        shot("Primeras: metas, la primera")
        for index in 0..<3 where !option("scene.slot", index).isSelected { option("scene.slot", index).tap(); waitUntilSelected(option("scene.slot", index)) }
        XCTAssertTrue(app.staticTexts["¡Lo lograste!"].waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 0.8)
        shot("Primeras: metas, completa")

        turnNews(to: "news.style", in: app)
        let firm = app.buttons.matching(NSPredicate(format: "identifier == 'scene.tone' AND label == 'Exigente'")).firstMatch
        firm.tap()
        waitUntilSelected(firm)
        Thread.sleep(forTimeInterval: 2.6)
        XCTAssertTrue(firm.isSelected, "El que se elige se queda")
        shot("Primeras: cómo habla")

        turnNews(to: "news.more", in: app)
        shot("Primeras: lo que se corrigió")
        element("news.later").tap()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 20))
    }

    /// Quien recién instala Focus no vio pasar nada: lo tiene en los primeros pasos.
    func testWhoJustArrivedCanSeeThemAll() {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--first-steps=account", "--palette=blue"]
        app.launch()
        let see = element("today.firstSteps.tour.action")
        XCTAssertTrue(element("today.firstSteps").waitForExistence(timeout: 30))
        // La barra de escribir flota encima: en un iPhone chico hay que sacar de debajo el botón y, después, el último paso.
        let bar = app.textViews["capture.input"].frame.minY - 30, all = element("today.firstSteps.all")
        for _ in 1...4 where all.frame.maxY > bar { scroll(app); Thread.sleep(forTimeInterval: 0.6) }
        all.tap()
        for _ in 1...6 where !(see.exists && see.isHittable && see.frame.maxY < bar) { scroll(app) }
        XCTAssertLessThan(see.frame.maxY, bar)
        shot("Primeros pasos: ver todo")
        see.tap()
        XCTAssertTrue(element("news.index").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(element("news.index").label.hasPrefix("Novedad 1 de "))
        Thread.sleep(forTimeInterval: 1)
        shot("Todo lo que hace Focus")
        element("news.close").tap()
        let step = element("today.firstSteps.tour")
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'Hecho'"), object: step)
        XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: 20), .completed)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Las demás quedan'")).firstMatch.exists, "Eso es para quien actualizó")
    }

    /// Hoy es solo hoy: lo de otros días se va solo a su día, y tocar un día muestra lo que tiene.
    func testTheTodayExample() {
        launch(["--whats-new=101", "--whats-new-until=102"])
        XCTAssertTrue(element("news.today").waitForExistence(timeout: 30), app.debugDescription)
        let list = element("scene.today"), days = app.buttons.matching(identifier: "scene.today.day")
        func waitFor(_ words: String, line: UInt = #line) {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", words), object: list)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, list.label, line: line)
        }
        waitFor("Clase de piano")
        shot("Hoy es solo hoy: llega")
        XCTAssertEqual(days.count, 5)
        days.element(boundBy: 0).tap()
        waitFor("Hoy, Clase de piano")
        for other in ["Dentista", "Ordenar las fotos"] { XCTAssertFalse(list.label.contains(other), list.label) }
        XCTAssertTrue(list.label.contains("Gimnasio"), list.label)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Hoy es solo hoy: ordenado")
        days.element(boundBy: 2).tap()
        waitFor("Nada todavía")
        days.element(boundBy: 1).tap()
        waitFor("Mañana, Dentista")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Hoy es solo hoy: mañana")
    }

    /// Avisos que no se repiten: llegan tres solos, cada toque trae otro y ninguno termina como los anteriores.
    func testThePhraseExample() {
        launch(["--whats-new=101", "--whats-new-until=102"])
        turnNews(to: "news.phrases", in: app)
        let scene = element("scene.phrases")
        func waitFor(_ words: String, line: UInt = #line) {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", words), object: scene)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, scene.label, line: line)
        }
        waitFor("gimnasio")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Avisos: llegaron solos")
        var endings = Set<String>()
        for words in ["pagar la luz", "estudiar historia", "visitar a tu tía", "reunión con Ana", "gimnasio", "pagar la luz"] {
            scene.tap()
            waitFor(words)
            XCTAssertTrue(endings.insert(scene.label.components(separatedBy: ". ").suffix(1).joined()).inserted, scene.label)
        }
        Thread.sleep(forTimeInterval: 0.8)
        shot("Avisos: después de tocar")
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Cómo te habla"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Avisos: probar")
    }

    /// Ajustes en orden: lo revuelto se acomoda solo, cada grupo se abre al tocarlo y «Probar» abre los de verdad.
    func testTheSettingsExample() {
        launch(["--whats-new=98", "--whats-new-until=99"])
        XCTAssertTrue(element("news.settings").waitForExistence(timeout: 30), app.debugDescription)
        waitUntilSelected(option("scene.group", 0))
        Thread.sleep(forTimeInterval: 0.6)
        shot("Ajustes en orden: el primer grupo")
        option("scene.group", 1).tap()
        waitUntilSelected(option("scene.group", 1))
        XCTAssertFalse(option("scene.group", 0).isSelected, "Se abre uno a la vez")
        XCTAssertTrue((option("scene.group", 1).value as? String ?? "").contains("Avisos"))
        Thread.sleep(forTimeInterval: 0.6)
        shot("Ajustes en orden: otro grupo")
        element("news.try").tap()
        XCTAssertTrue(element("settings.close").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(element("settings.writing").waitForExistence(timeout: 20))
        shot("Ajustes en orden: probar")
        element("settings.close").tap()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 20))
    }

    /// Un pedido grande: se escribe solo, vuelve por partes y cada parte se abre al tocarla.
    func testTheReportExample() {
        launch(["--whats-new=96", "--whats-new-until=97"])
        XCTAssertTrue(element("news.report").waitForExistence(timeout: 30), app.debugDescription)
        waitUntilSelected(option("scene.part", 0))
        Thread.sleep(forTimeInterval: 0.6)
        shot("Pedido grande: contestado")
        option("scene.part", 2).tap()
        waitUntilSelected(option("scene.part", 2))
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == false"), object: option("scene.part", 0))
        XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 20), .completed, "Se abre una a la vez")
        Thread.sleep(forTimeInterval: 0.6)
        shot("Pedido grande: otra parte")
    }

    /// Cuánto falta: la hora avanza sola hasta que empieza, cada toque la adelanta, y los días de arriba se eligen.
    func testTheCountdownExample() {
        launch(["--whats-new=95", "--whats-new-until=96"])
        XCTAssertTrue(element("news.countdown").waitForExistence(timeout: 30), app.debugDescription)
        let scene = element("scene.countdown")
        func waitFor(_ words: String, line: UInt = #line) {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", words), object: scene)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, scene.label, line: line)
        }
        waitFor("Quedan 55 min")
        shot("Cuánto falta: ya empezó")
        for (words, name) in [("Quedan 30 min", "Cuánto falta: a la mitad"), ("Quedan 10 min", "Cuánto falta: al final"), ("En 25 min", "Cuánto falta: antes")] {
            scene.tap()
            waitFor(words)
            Thread.sleep(forTimeInterval: 0.6)
            shot(name)
        }
        option("scene.day", 3).tap()
        waitUntilSelected(option("scene.day", 3))
        waitFor("Un día libre")
        Thread.sleep(forTimeInterval: 0.5)
        shot("Cuánto falta: otro día")
        scene.tap()
        waitFor("En 25 min")
    }

    /// El día atrasado: cada toque son más minutos, lo que tiene su hora no se mueve y lo que no alcanza pasa a mañana.
    func testTheLateExample() {
        launch(["--home-preview=late", "--whats-new=93", "--whats-new-until=94"])
        XCTAssertTrue(element("news.late").waitForExistence(timeout: 30), app.debugDescription)
        let scene = element("scene.late")
        func waitFor(_ words: String, line: UInt = #line) {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", words), object: scene)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, scene.label, line: line)
        }
        waitFor("Retomo ahora")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Atraso: retomo ahora")
        for (words, name) in [("Retomo en 30 min", "Atraso: en 30 minutos"), ("Retomo en 1 h", "Atraso: en una hora"), ("Gimnasio, mañana", "Atraso: en dos horas")] {
            scene.tap()
            waitFor(words)
            Thread.sleep(forTimeInterval: 0.6)
            shot(name)
        }
        element("news.try").tap()
        XCTAssertTrue(element("late.headline").waitForExistence(timeout: 20), app.debugDescription)
        shot("Atraso: probar")
        XCTAssertLessThan(element("late.headline").frame.minX, 40, "Con el día vacío la hoja ocupa todo el ancho")
    }

    /// Llegar a un lugar: el punto camina solo y llega el aviso. Al tocarlo sale y vuelve, y «Probar» abre los lugares.
    func testThePlaceExample() {
        launch(["--whats-new=92", "--whats-new-until=93"])
        XCTAssertTrue(element("news.places").waitForExistence(timeout: 30), app.debugDescription)
        let scene = element("scene.places")
        func waitFor(_ words: String, line: UInt = #line) {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", words), object: scene)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, scene.label, line: line)
        }
        waitFor("Llegaste a tu casa")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Lugares: llegó")
        scene.tap()
        waitFor("Vas camino a tu casa")
        shot("Lugares: en camino")
        waitFor("Llegaste a tu casa")
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Tus lugares"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Lugares: probar")
    }

    /// Lo que se repite: se eligen los días y se lee cómo queda.
    func testTheRepeatingExample() {
        launch(["--whats-new=91", "--whats-new-until=92"])
        XCTAssertTrue(element("news.repeats").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Todos los días"].waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2.4)
        shot("Repetir: todos los días")
        for day in [5, 6] { option("scene.repeat", day).tap() }
        XCTAssertTrue(app.staticTexts["De lunes a viernes"].waitForExistence(timeout: 20), app.debugDescription)
        for day in [0, 2, 4] { option("scene.repeat", day).tap() }
        XCTAssertTrue(app.staticTexts["Los martes y jueves"].waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Repetir: martes y jueves")
        element("news.later").tap()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 20))
    }

    /// La sesión de foco corre sola, se detiene al tocarla y «Probar» abre la de verdad.
    func testTheSessionExample() {
        launch(["--whats-new=90", "--whats-new-until=91"])
        XCTAssertTrue(element("news.session").waitForExistence(timeout: 30), app.debugDescription)
        let ring = element("scene.session")
        XCTAssertTrue(ring.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1)
        // En un equipo lento la de muestra, que dura 9 segundos, termina antes del primer toque, y ese toque la empieza de
        // nuevo. El que sigue va al mismo lugar: buscar otra vez el botón tomaba más que eso.
        let spot = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: ring.frame.midX, dy: ring.frame.midY))
        for _ in 0..<6 where ring.label != "Seguir" { spot.tap() }
        XCTAssertEqual(ring.label, "Seguir")
        shot("Sesión: detenida")
        ring.tap()
        let ended = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Repetir'"), object: ring)
        XCTAssertEqual(XCTWaiter.wait(for: [ended], timeout: 40), .completed, ring.label)
        shot("Sesión: terminó")
        element("news.try").tap()
        XCTAssertTrue(element("session.start").waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Se pasan con el dedo, para los dos lados, y se cierran cuando uno quiere.
    func testTheyTurnWithTheFinger() {
        launch(["--whats-new=83", "--whats-new-until=89"])
        XCTAssertTrue(element("news.look").waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1)
        let window = app.windows.firstMatch
        func drag(from: Double, to: Double) {
            window.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.72)).press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.72)))
        }
        drag(from: 0.85, to: 0.15)
        XCTAssertTrue(element("news.quietDay").waitForExistence(timeout: 20))
        drag(from: 0.85, to: 0.15)
        XCTAssertTrue(element("news.modes").waitForExistence(timeout: 20))
        drag(from: 0.15, to: 0.85)
        XCTAssertTrue(element("news.quietDay").waitForExistence(timeout: 20))
        element("news.close").tap()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 20))
        openTab("Agenda", in: app); openTab("Hoy", in: app)
        XCTAssertFalse(element("news.close").waitForExistence(timeout: 3), "Salen una sola vez")
    }

    /// «Probar» lleva a la función de verdad.
    func testTryingOpensTheRealThing() {
        launch(["--whats-new=83", "--whats-new-until=89"])
        XCTAssertTrue(element("news.look").waitForExistence(timeout: 30))
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Color e ícono"].waitForExistence(timeout: 20))
        app.navigationBars.buttons.firstMatch.tap()
        turnNews(to: "news.errands", in: app)
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Encargos"].waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Las tres sin hora llegan solas a su lugar. Al tocar una sale y vuelve, y «Probar» abre la hoja de verdad.
    func testTheDayPlanExample() {
        launch(["--home-preview=plan", "--whats-new=131", "--whats-new-until=132"])
        XCTAssertTrue(element("news.dayPlan").waitForExistence(timeout: 30), app.debugDescription)
        let tally = element("scene.plan.tally"), rows = app.buttons.matching(identifier: "scene.plan")
        func wait(_ words: String, line: UInt = #line) {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", words), object: tally)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, tally.label, line: line)
        }
        wait("3 cosas · 1 h 45 min")
        XCTAssertEqual(rows.count, 3)
        Thread.sleep(forTimeInterval: 0.6)
        shot("Día armado: todo en su lugar")
        let first = rows.firstMatch.label
        rows.firstMatch.tap()
        wait("1 sin hora")
        Thread.sleep(forTimeInterval: 0.6)
        shot("Día armado: una afuera")
        XCTAssertEqual(rows.count, 2)
        element("scene.plan.add").tap()
        wait("3 cosas")
        XCTAssertEqual(rows.firstMatch.label, first, "Vuelve a la misma hora")
        element("news.try").tap()
        XCTAssertTrue(element("plan.headline").waitForExistence(timeout: 20), app.debugDescription)
        shot("Día armado: probar")
    }

    /// El aviso llega, se queda un par de segundos y se va hacia el lado; al tocar otra, sale el suyo. Aquí se queda más: en un Mac
    /// cargado se mira una vez cada siete segundos.
    func testTheNoticeExample() {
        launch(["--whats-new=125", "--whats-new-until=126", "--notice-seconds=12"])
        XCTAssertTrue(element("news.notice").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(app.buttons.matching(identifier: "news.try").count, 0, "Ya está puesto: no hay nada que probar")
        let card = element("scene.notice.card"), choices = app.buttons.matching(identifier: "scene.notice")
        func wait(_ format: String, _ words: String, timeout: TimeInterval = 20, line: UInt = #line) {
            let told = XCTNSPredicateExpectation(predicate: NSPredicate(format: format, words), object: card)
            XCTAssertEqual(XCTWaiter.wait(for: [told], timeout: timeout), .completed, app.debugDescription, line: line)
        }
        for (index, title) in ["Yoga", "Cena con Ana", "Llamar al banco"].enumerated() {
            if index > 0 { choices.element(boundBy: index).tap() }
            wait("label BEGINSWITH %@", "Focus te lo agendó. \(title), hoy a las ")
            shot("Me hago a un lado: \(title)")
            wait("label == %@", "El aviso ya se fue", timeout: 40)
            XCTAssertTrue((choices.element(boundBy: index).value as? String)?.hasPrefix("Hoy a las ") == true)
        }
        shot("Me hago a un lado: ya se fueron")
        turnNews(to: "news.more", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'partes en hoy'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Con su botón se marca y llega otro; con un color cambian los dos.
    func testTheAlertsExample() {
        launch(["--whats-new=139", "--whats-new-until=140"])
        XCTAssertTrue(element("news.alerts").waitForExistence(timeout: 30), app.debugDescription)
        let done = element("scene.alerts.done"), colors = app.buttons.matching(identifier: "scene.alerts.color")
        func waitFor(_ word: String) {
            let says = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", word), object: done)
            XCTAssertEqual(XCTWaiter.wait(for: [says], timeout: 20), .completed, "\(word): \(app.debugDescription)")
        }
        for (index, word) in ["Ya las regué", "Ya la pagué", "Ya llamé"].enumerated() {
            waitFor(word)
            shot("Avisos: \(word)")
            colors.element(boundBy: index + 2).tap()
            XCTAssertTrue(colors.element(boundBy: index + 2).isSelected)
            done.tap()
        }
        waitFor("Ya las regué")
        shot("Avisos: otro color")
        turnNews(to: "news.more", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Permitir siempre'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        shot("Avisos: los dos permisos")
    }

    /// Dos lugares con el mismo nombre: el camino va al que se toca. «Probar» lleva a donde se elige un lugar y se parte.
    /// La segunda tanda de ayudas, con sus ejemplos.
    func testThePlanExamples() {
        launch(["--whats-new=144", "--whats-new-until=145"])
        XCTAssertTrue(element("news.shifts").waitForExistence(timeout: 30), app.debugDescription)
        func wait(_ id: String, _ text: String, line: UInt = #line) {
            let said = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text), object: app.descendants(matching: .any).matching(identifier: id).firstMatch)
            XCTAssertEqual(XCTWaiter.wait(for: [said], timeout: 25), .completed, app.debugDescription, line: line)
        }
        wait("scene.shifts.told", "Encontré 3 turnos de Ana")
        option("scene.shifts", 1).tap()
        wait("scene.shifts.told", "Encontré 4 turnos de Leo")
        XCTAssertTrue(option("scene.shifts", 1).isSelected)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Turnos: los de Leo")

        turnNews(to: "news.kits", in: app)
        wait("scene.kits.card", "Lleva toalla, lentes y gorro")
        option("scene.kits", 2).tap()
        wait("scene.kits.card", "Lleva carnet")
        Thread.sleep(forTimeInterval: 1.6)
        shot("Llevar: el viaje")

        turnNews(to: "news.mentions", in: app)
        wait("scene.mentions.card", "Con Ana: devolverle el libro")
        option("scene.mentions", 1).tap()
        wait("scene.mentions.card", "devolverle el libro y preguntarle por el viaje")
        Thread.sleep(forTimeInterval: 0.6)
        shot("Decirle: dos cosas")

        turnNews(to: "news.meet", in: app)
        wait("scene.meet.told", "Puedes estos tres días")
        Thread.sleep(forTimeInterval: 1.2)
        option("scene.meet", 1).tap()
        wait("scene.meet.told", "Agendado: Café con Ana, el viernes")
        Thread.sleep(forTimeInterval: 0.6)
        shot("Vernos: agendado")

        turnNews(to: "news.split", in: app)
        wait("scene.split.each", "Cada uno pone")
        Thread.sleep(forTimeInterval: 2.2)
        let four = app.descendants(matching: .any).matching(identifier: "scene.split.each").firstMatch.label
        option("scene.split", 0).tap()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertNotEqual(app.descendants(matching: .any).matching(identifier: "scene.split.each").firstMatch.label, four)
        element("scene.split.tip").tap()
        Thread.sleep(forTimeInterval: 0.8)
        shot("Cuenta: entre dos, con propina")

        turnNews(to: "news.expiries", in: app)
        wait("scene.expiries.card", "El pasaporte vence")
        option("scene.expiries", 1).tap()
        wait("scene.expiries.card", "El cupón vence")
        Thread.sleep(forTimeInterval: 0.9)
        shot("Vence: un cupón")
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Lo que vence"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(element("expiries.add").waitForExistence(timeout: 20), app.debugDescription)
    }

    /// «Probar» en la de los turnos pide la foto ahí mismo, en la barra de Hoy.
    func testTheShiftsExampleAsksForThePhoto() {
        launch(["--whats-new=144", "--whats-new-until=145", "--photo-preview"])
        XCTAssertTrue(element("news.shifts").waitForExistence(timeout: 30), app.debugDescription)
        element("news.try").tap()
        // Con cámara pregunta cuál; un simulador sin ella va directo a las fotos.
        let choose = app.buttons["Elegir una foto"]
        if choose.waitForExistence(timeout: 20) {
            shot("Turnos: cuál foto")
            choose.tap()
        }
        XCTAssertTrue(app.navigationBars["Desde una foto"].waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(element("photo.note").waitForExistence(timeout: 120), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.6)
        shot("Turnos: la foto")
    }

    /// Las cinco ayudas: cada ejemplo se mueve solo, responde al tocarlo, y «Probar» abre la de verdad.
    func testTheHelpExamples() {
        launch(["--whats-new=143", "--whats-new-until=144"])
        XCTAssertTrue(element("news.things").waitForExistence(timeout: 30), app.debugDescription)
        func wait(_ id: String, _ text: String, line: UInt = #line) {
            let said = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text), object: app.descendants(matching: .any).matching(identifier: id).firstMatch)
            XCTAssertEqual(XCTWaiter.wait(for: [said], timeout: 25), .completed, app.debugDescription, line: line)
        }
        wait("scene.things.answer", "Está en el cajón")
        option("scene.things", 1).tap()
        wait("scene.things.answer", "Están en la mochila")
        XCTAssertTrue(option("scene.things", 1).isSelected)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Cosas: preguntado")

        turnNews(to: "news.shopping", in: app)
        wait("scene.shopping.left", "Te faltan 2 cosas")
        for _ in 0..<2 {
            let next = app.buttons.matching(NSPredicate(format: "identifier == 'scene.shopping' AND selected == false")).firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 20), app.debugDescription)
            next.tap()
            Thread.sleep(forTimeInterval: 0.7)
        }
        wait("scene.shopping.left", "Listo, tienes todo")
        shot("Compras: todo")

        turnNews(to: "news.car", in: app)
        wait("scene.car.map", "Ya llegaste")
        option("scene.car").tap()
        wait("scene.car.map", "El camino de vuelta")
        shot("Auto: de vuelta")

        turnNews(to: "news.loans", in: app)
        XCTAssertTrue(element("scene.loans.message").waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.6)
        option("scene.loans", 1).tap()
        wait("scene.loans.state", "Ana ya no te debe nada")
        Thread.sleep(forTimeInterval: 0.6)
        shot("Deben: devuelto")

        turnNews(to: "news.spare", in: app)
        wait("scene.spare.count", "Te caben 2")
        option("scene.spare", 0).tap()
        wait("scene.spare.count", "Te cabe una")
        Thread.sleep(forTimeInterval: 0.6)
        shot("Rato: 10 minutos")
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Tengo un rato"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(element("spare.length").waitForExistence(timeout: 20), app.debugDescription)
        shot("Rato: probarlo")
    }

    func testTheTappedErrandExample() {
        launch(["--whats-new=142", "--whats-new-until=143"])
        XCTAssertTrue(element("news.tapped").waitForExistence(timeout: 30), app.debugDescription)
        let sentence = element("scene.sentence")
        func wait(_ words: String, line: UInt = #line) {
            let said = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", words), object: sentence)
            XCTAssertEqual(XCTWaiter.wait(for: [said], timeout: 20), .completed, sentence.label, line: line)
        }
        // Se contesta sola hasta que la tocan.
        wait("para mi mamá")
        XCTAssertTrue(element("scene.ready").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertEqual(sentence.label, "Búscame un regalo para mi mamá, a quien le gusta el café, hasta $10.000, para este mes.")
        Thread.sleep(forTimeInterval: 0.5)
        shot("Encargo: se armó solo")
        element("scene.piece.who").tap()
        XCTAssertTrue(app.buttons["Mi pareja"].waitForExistence(timeout: 20), app.debugDescription)
        app.buttons["Mi pareja"].tap()
        wait("para mi pareja, a quien le gusta el café")
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertTrue(element("scene.ready").exists, "No vuelve a preguntar lo contestado")
        shot("Encargo: cambiado al tocarlo")
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Encargos"].waitForExistence(timeout: 20), app.debugDescription)
    }

    func testTheWazeExample() {
        launch(["--whats-new=141", "--whats-new-until=142", "--outside-apps=waze"])
        XCTAssertTrue(element("news.waze").waitForExistence(timeout: 30), app.debugDescription)
        shot("Waze: cuál")
        let map = element("scene.waze.map")
        for (index, street) in [(0, "Av. Brasil 240"), (1, "Av. Argentina 51"), (0, "Av. Brasil 240")] {
            if index != 0 || option("scene.waze", 1).isSelected { option("scene.waze", index).tap() }
            let drawn = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", street), object: map)
            XCTAssertEqual(XCTWaiter.wait(for: [drawn], timeout: 20), .completed, app.debugDescription)
            XCTAssertTrue(option("scene.waze", index).isSelected)
            Thread.sleep(forTimeInterval: 1.4)
            shot("Waze: \(street)")
        }
        element("news.try").tap()
        XCTAssertTrue(element("routes.go").waitForExistence(timeout: 20), app.debugDescription)
        shot("Waze: probarlo")
    }

    /// El camino se dibuja solo la primera vez, y de nuevo con cada app que se toca.
    func testTheRoutesExample() {
        launch(["--whats-new=133", "--whats-new-until=134"])
        XCTAssertTrue(element("news.routes").waitForExistence(timeout: 30), app.debugDescription)
        let map = element("scene.routes.map"), choices = app.buttons.matching(identifier: "scene.routes")
        for (index, name) in ["Waze", "Google Maps", "Uber"].enumerated() {
            if index != 0 { choices.element(boundBy: index).tap() }
            let drawn = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value ENDSWITH %@", name), object: map)
            XCTAssertEqual(XCTWaiter.wait(for: [drawn], timeout: 20), .completed, app.debugDescription)
            XCTAssertTrue(choices.element(boundBy: index).isSelected)
            Thread.sleep(forTimeInterval: 1.4)
            shot("Cómo llegar: \(name)")
        }
        turnNews(to: "news.more", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Al volver de vacaciones'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
    }

    /// El teléfono suena, y los mensajes quedan escritos.
    func testTheReachExample() {
        launch(["--whats-new=134", "--whats-new-until=135"])
        XCTAssertTrue(element("news.reach").waitForExistence(timeout: 30), app.debugDescription)
        let card = element("scene.reach.card"), choices = app.buttons.matching(identifier: "scene.reach")
        for (index, value) in ["Llamando", "Mensaje listo: Voy con un poco de retraso", "Mensaje listo: ¡Feliz cumpleaños, Ana!"].enumerated() {
            if index != 0 { choices.element(boundBy: index).tap() }
            let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH %@", value), object: card)
            XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: 20), .completed, app.debugDescription)
            XCTAssertTrue(choices.element(boundBy: index).isSelected)
            Thread.sleep(forTimeInterval: 1.2)
            shot("Llamar y escribir: \(index + 1)")
        }
        turnNews(to: "news.more", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'llama a mi mamá'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Una mala noche pasa a mañana lo que puede esperar; con una como las suyas no se mueve nada. «Probar» lleva a encenderlo.
    func testTheRestExample() {
        launch(["--whats-new=137", "--whats-new-until=138", "--health-preview=usual"])
        XCTAssertTrue(element("news.rest").waitForExistence(timeout: 30), app.debugDescription)
        let card = element("scene.rest.card"), nights = app.buttons.matching(identifier: "scene.rest")
        for (index, label, value) in [(0, "Dormiste cinco horas", "Dos tareas pasan a mañana"), (2, "Dormiste siete horas y media", "Tu día queda igual"), (1, "Dormiste seis horas", "Dos tareas pasan a mañana")] {
            if index != 0 { nights.element(boundBy: index).tap() }
            let told = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@ AND value == %@", label, value), object: card)
            XCTAssertEqual(XCTWaiter.wait(for: [told], timeout: 20), .completed, app.debugDescription)
            XCTAssertTrue(nights.element(boundBy: index).isSelected)
            Thread.sleep(forTimeInterval: 1.2)
            shot("Dormir poco: \(label)")
        }
        element("news.try").tap()
        openRow("health.connect", in: app)
        XCTAssertTrue(element("health.connected").waitForExistence(timeout: 20), app.debugDescription)
        shot("Salud, conectada desde Novedades")
    }

    /// Tu manera, tus horas y lo que sabe de ti: se pide y cambia ahí mismo. «Probar» lleva a la página de cada uno.
    func testTheFocusAndYouExamples() {
        launch(["--whats-new=140", "--whats-new-until=141"])
        func tells(_ id: String, _ text: String) {
            let told = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", text), object: element(id))
            XCTAssertEqual(XCTWaiter.wait(for: [told], timeout: 20), .completed, text + "\n" + app.debugDescription)
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertTrue(element("news.manner").waitForExistence(timeout: 30), app.debugDescription)
        for (index, text) in [(0, "No pasa nada. ¿Lo dejo"), (1, "Van dos días"), (2, "No pasa nada: hoy tuviste tres")] {
            if index != 0 { option("scene.manner", index).tap() }
            tells("scene.manner.reply", text)
            XCTAssertTrue(option("scene.manner", index).isSelected)
            shot("A tu manera: \(index + 1)")
        }
        turnNews(to: "scene.hours.day", in: app)
        // Con el reloj de 24 horas o con el de 12, como lo tenga el iPhone.
        for (index, ends, other) in [(0, "18:00", "6:00"), (1, "20:00", "8:00"), (2, "Sábado y domingo no te escribo.", "no te escribo")] {
            if index != 0 { option("scene.hours", index).tap() }
            let told = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", ends, other), object: element("scene.hours.day"))
            XCTAssertEqual(XCTWaiter.wait(for: [told], timeout: 20), .completed, ends + "\n" + app.debugDescription)
            Thread.sleep(forTimeInterval: 0.8)
            shot("A tus horas: \(index + 1)")
        }
        turnNews(to: "scene.portrait.told", in: app)
        tells("scene.portrait.told", "Estudias. Vives en Valdivia. Fran es tu hermana. Te gusta leer y cocinar.")
        shot("Lo que sabe de ti")
        option("scene.portrait", 1).tap()
        tells("scene.portrait.told", "Estudias. Fran es tu hermana.")
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Lo que sabe de ti"].waitForExistence(timeout: 20), app.debugDescription)
    }

    /// Se pide escribiendo y llegan los pasos de esa app; tocar otra muestra los suyos. «Probar» lleva a todas.
    func testTheAppsExample() {
        launch(["--whats-new=138", "--whats-new-until=139", "--health-preview=usual"])
        XCTAssertTrue(element("news.apps").waitForExistence(timeout: 30), app.debugDescription)
        let card = element("scene.apps.card"), choices = app.buttons.matching(identifier: "scene.apps")
        for (index, name, last) in [(0, "Spotify", "Empieza una sesión de foco"), (2, "Waze", "Se abre Waze con el destino"), (1, "Salud", "Si dormiste poco, aliviano tu día")] {
            if index != 0 { choices.element(boundBy: index).tap() }
            let told = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@ AND value ENDSWITH %@", name, last), object: card)
            XCTAssertEqual(XCTWaiter.wait(for: [told], timeout: 20), .completed, app.debugDescription)
            XCTAssertTrue(choices.element(boundBy: index).isSelected)
            Thread.sleep(forTimeInterval: 0.8)
            shot("Tus otras apps: \(name)")
        }
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Conexiones"].waitForExistence(timeout: 20), app.debugDescription)
        openRow("connections.music", in: app)
        XCTAssertTrue(app.navigationBars["Tu música"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Tu música, desde Novedades")
    }

    /// Se pega el enlace y caen las pruebas; después, la música de la sesión.
    func testTheSchoolAndMusicExamples() {
        launch(["--whats-new=135", "--whats-new-until=136"])
        XCTAssertTrue(element("news.school").waitForExistence(timeout: 30), app.debugDescription)
        let calendar = element("scene.school.card"), sources = app.buttons.matching(identifier: "scene.school")
        for (index, value) in ["Lun, Ensayo 2", "Mar, Cuestionario 1", "Lun, Reunión de equipo"].enumerated() {
            if index != 0 { sources.element(boundBy: index).tap() }
            let landed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH %@", value), object: calendar)
            XCTAssertEqual(XCTWaiter.wait(for: [landed], timeout: 20), .completed, app.debugDescription)
            XCTAssertTrue(sources.element(boundBy: index).isSelected)
            Thread.sleep(forTimeInterval: 1.2)
            shot("Tus pruebas: \(index + 1)")
        }
        turnNews(to: "scene.music.card", in: app)
        let session = element("scene.music.card"), places = app.buttons.matching(identifier: "scene.music")
        for (index, value) in ["Se abrió tu lista de Spotify", "Se abrió tu lista de Apple Music", "Se abrió tu lista de YouTube Music"].enumerated() {
            if index != 0 { places.element(boundBy: index).tap() }
            let open = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: session)
            XCTAssertEqual(XCTWaiter.wait(for: [open], timeout: 20), .completed, app.debugDescription)
            Thread.sleep(forTimeInterval: 1.2)
            shot("Tu música: \(index + 1)")
        }
        turnNews(to: "news.more", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Outlook o Blackboard'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
    }

    /// El primer aviso llega solo con lo que hay que llevar; los otros, al tocarlos.
    func testTheNotedExample() {
        launch(["--whats-new=124", "--whats-new-until=125"])
        XCTAssertTrue(element("news.noted").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(app.buttons.matching(identifier: "news.try").count, 0, "Ya está puesto: no hay nada que probar")
        let card = element("scene.noted.card"), choices = app.buttons.matching(identifier: "scene.noted")
        for (index, words) in [(0, "Llevar la toalla"), (1, "Llevar el libro"), (2, "Llevar el postre"), (0, "Llevar la toalla")] {
            if index != 0 || choices.element(boundBy: 2).isSelected { choices.element(boundBy: index).tap() }
            let told = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label ENDSWITH %@", words), object: card)
            XCTAssertEqual(XCTWaiter.wait(for: [told], timeout: 20), .completed, app.debugDescription)
            XCTAssertTrue(card.label.hasPrefix("En 30 minutos. Recuerda que "), card.label)
            XCTAssertTrue(choices.element(boundBy: index).isSelected)
            Thread.sleep(forTimeInterval: 0.9)
            shot("Avisos que dicen qué llevar: \(words)")
        }
        turnNews(to: "news.more", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'mejor despiértame'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.9)
        shot("Avisos que dicen qué llevar: y además")
    }

    /// «Aplícala y anota comprar leche»: la primera respuesta se da sola; las otras, al tocarlas.
    func testTheTogetherExample() {
        launch(["--whats-new=122", "--whats-new-until=123"])
        XCTAssertTrue(element("news.together").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(app.buttons.matching(identifier: "news.try").count, 0, "Ya está puesto: no hay nada que probar")
        let card = element("scene.together.card"), choices = app.buttons.matching(identifier: "scene.together")
        func wait(_ words: String, _ isOn: Int) {
            let told = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", words), object: card)
            XCTAssertEqual(XCTWaiter.wait(for: [told], timeout: 20), .completed, app.debugDescription)
            XCTAssertTrue(choices.element(boundBy: isOn).isSelected)
            Thread.sleep(forTimeInterval: 0.9)
        }
        wait("Listo: Estudiar", 0)
        XCTAssertTrue(card.label.hasSuffix("comprar leche"), card.label)
        shot("Todo junto: aceptar y pedir")
        choices.element(boundBy: 1).tap()
        wait("Te propongo: Estudiar", 1)
        XCTAssertTrue(card.label.hasSuffix("una hora antes"), card.label)
        shot("Todo junto: corregir")
        choices.element(boundBy: 2).tap()
        wait("Mañana: Dentista", 2)
        shot("Todo junto: preguntar")
        choices.element(boundBy: 0).tap()
        wait("Listo: Estudiar", 0)
        shot("Todo junto: de vuelta")
        // Lo que se corrigió va en «Y además».
        turnNews(to: "news.more", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Un viaje de varios días'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.9)
        shot("Todo junto: y además")
    }

    /// La fiesta cruza sola la medianoche; las otras, al tocarlas.
    func testTheOvernightExample() {
        launch(["--whats-new=121", "--whats-new-until=122"])
        XCTAssertTrue(element("news.overnight").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(app.buttons.matching(identifier: "news.try").count, 0, "Ya está puesto: no hay nada que probar")
        let night = element("scene.overnight.night"), choices = app.buttons.matching(identifier: "scene.overnight")
        func wait(_ words: String) {
            let told = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@ AND value == 'Termina al otro día'", words), object: night)
            XCTAssertEqual(XCTWaiter.wait(for: [told], timeout: 20), .completed, app.debugDescription)
            Thread.sleep(forTimeInterval: 0.9)
        }
        // La primera cruza sola la medianoche.
        wait("Fiesta")
        shot("De madrugada: la fiesta")
        choices.element(boundBy: 1).tap()
        wait("Turno de noche")
        XCTAssertTrue(choices.element(boundBy: 1).isSelected)
        shot("De madrugada: el turno")
        choices.element(boundBy: 2).tap()
        wait("Vuelo")
        shot("De madrugada: el vuelo")
    }

    /// «Ya llamé al banco»: la actividad se tacha sola; las otras, al tocarlas.
    func testTheDoneExample() {
        launch(["--whats-new=120", "--whats-new-until=121"])
        XCTAssertTrue(element("news.done").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(app.buttons.matching(identifier: "news.try").count, 0, "Ya está puesto: no hay nada que probar")
        let rows = app.buttons.matching(identifier: "scene.done")
        func wait(_ index: Int, _ value: String) {
            let told = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH %@", value), object: rows.element(boundBy: index))
            XCTAssertEqual(XCTWaiter.wait(for: [told], timeout: 20), .completed, app.debugDescription)
        }
        // La primera la cuenta sola.
        wait(0, "Completada")
        Thread.sleep(forTimeInterval: 0.9)
        shot("Lo que ya hiciste: contado")
        rows.element(boundBy: 2).tap()
        wait(2, "Completada")
        Thread.sleep(forTimeInterval: 0.9)
        shot("Lo que ya hiciste: otra")
        // Otro toque la devuelve, y las demás quedan como estaban.
        rows.element(boundBy: 0).tap()
        wait(0, "A las")
        XCTAssertEqual(rows.element(boundBy: 2).value as? String, "Completada")
        shot("Lo que ya hiciste: devuelta")
    }

    /// Una cosa a la vez: cuatro avisos se ordenan en una línea, un toque la abre y al contestar pasa la siguiente.
    func testTheSimpleExample() {
        launch(["--whats-new=114", "--whats-new-until=115"])
        XCTAssertTrue(element("news.simple").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(app.buttons.matching(identifier: "news.try").count, 0, "Ya está puesto: no hay nada que probar")
        let lines = app.buttons.matching(identifier: "scene.simple"), line = lines.firstMatch
        let one = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 1"), object: lines)
        XCTAssertEqual(XCTWaiter.wait(for: [one], timeout: 20), .completed, app.debugDescription)
        XCTAssertEqual(line.value as? String, "Cerrado")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Una cosa a la vez: ordenado")
        var titles: Set<String> = []
        for (index, answer) in ["scene.simple.yes", "scene.simple.no", "scene.simple.yes"].enumerated() {
            XCTAssertTrue(titles.insert(line.label).inserted, "Pasa la siguiente: \(line.label)")
            line.tap()
            let button = app.buttons[answer]
            XCTAssertTrue(button.waitForExistence(timeout: 20), app.debugDescription)
            Thread.sleep(forTimeInterval: 0.6)
            if index == 0 { shot("Una cosa a la vez: abierta") }
            button.tap()
            let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: button)
            XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 20), .completed)
            Thread.sleep(forTimeInterval: 0.6)
        }
        shot("Una cosa a la vez: contestadas")
    }

    /// La pantalla de bloqueo cuenta lo que falta para empezar y, al empezar, dice hasta cuándo va.
    func testTheLockScreenExample() {
        launch(["--whats-new=114", "--whats-new-until=115"])
        turnNews(to: "news.lockScreen", in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "news.try").count, 0, "Aparece sola: no hay nada que probar")
        let scene = element("scene.lock")
        func waitFor(_ words: String, line: UInt = #line) {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", words), object: scene)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, scene.label, line: line)
        }
        // En un Mac lento, cuando se alcanza a mirar ya empezó: se vuelve tocando, y desde ahí la hora la adelanta quien toca.
        let before = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Hoy, ' AND label CONTAINS 'En '"), object: scene)
        let isEarly = XCTWaiter.wait(for: [before], timeout: 3) == .completed
        func skipTwo() { for _ in 0..<2 { scene.tap(); Thread.sleep(forTimeInterval: 0.8) } }
        // Si ya se vio antes de empezar, no se mira otra vez: avanza sola mientras tanto.
        if !isEarly { skipTwo(); waitFor("Hoy, ") }
        shot("Cuánto falta: antes")
        if !isEarly { skipTwo() }
        // Llega sola a la hora en que empieza.
        waitFor("Ahora")
        XCTAssertTrue(scene.label.contains("hasta las"), scene.label)
        XCTAssertFalse(scene.label.contains("En "), scene.label)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Cuánto falta: empezó")
        scene.tap()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(scene.label.contains("Ahora"), scene.label)
        scene.tap()
        waitFor("En 25 min")
    }

    /// Lo de Focus, también en el calendario del trabajo: al mover la hora, la copia la sigue. «Probar» lleva a elegirlo.
    func testTheCopiesExample() {
        launch(["--whats-new=114", "--whats-new-until=115", "--calendar-preview"])
        turnNews(to: "news.copies", in: app)
        let mine = element("scene.copies"), copy = element("scene.copies.busy")
        let arrives = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Dentista'"), object: copy)
        XCTAssertEqual(XCTWaiter.wait(for: [arrives], timeout: 20), .completed, copy.label)
        Thread.sleep(forTimeInterval: 0.8)
        shot("En tu otro calendario: copiada")
        let before = copy.label
        mine.tap()
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", before), object: copy)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 20), .completed, "La copia sigue a la actividad")
        copy.tap()
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Ocupado' AND NOT label CONTAINS 'Dentista'"), object: copy)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 20), .completed, copy.label)
        Thread.sleep(forTimeInterval: 0.8)
        shot("En tu otro calendario: ocupado")
        element("news.try").tap()
        XCTAssertTrue(app.navigationBars["Tu calendario"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(settled("calendar.copy.place", in: app).exists)
        shot("En tu otro calendario: probar")
    }

    /// A quien se saltó muchas le salen las últimas notas, no todas juntas: las demás quedan en Ajustes.
    func testTheNotesAreShort() {
        launch(["--whats-new=101", "--whats-new-until=115"])
        turnNews(to: "news.more", in: app)
        XCTAssertTrue(app.staticTexts["Lo demás está en Ajustes › Novedades."].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'En Hoy salen solo las tareas de hoy'")).firstMatch.exists, "La más nueva, primero")
        Thread.sleep(forTimeInterval: 1)
        shot("Y además, corta")
    }

    /// Una actualización que solo corrige cosas también se cuenta, y deja ver las anteriores.
    func testAnUpdateWithoutNewThings() {
        launch(["--whats-new=89", "--whats-new-until=90"])
        XCTAssertTrue(element("news.notes").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(element("news.next").exists)
        Thread.sleep(forTimeInterval: 1.2)
        shot("Solo correcciones")
        let deck = element("scene.deck"), first = deck.value as? String
        deck.tap()
        let turned = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in deck.value as? String != first }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [turned], timeout: 15), .completed, "Pasa a la siguiente")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Solo correcciones, el mazo tocado")
        element("news.previous").tap()
        XCTAssertTrue(element("news.look").waitForExistence(timeout: 20))
        // La primera de todas: ahí ya no queda otra que pasar.
        turnNews(to: "news.style", in: app)
        element("news.later").tap()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 20))
    }

    func testInDarkAndWithLargeText() {
        launch(["--whats-new=76", "--whats-new-until=89", "--appearance=dark"])
        for news in ["look", "quietDay", "modes", "errands", "desk", "birthdays", "topics", "opinions", "research", "bar", "more"] {
            turnNews(to: "news.\(news)", in: app)
            Thread.sleep(forTimeInterval: ["errands", "research"].contains(news) ? 4.2 : 1.2)
            shot("Oscuro, \(news)")
        }
        app.terminate()
        launch(["--whats-new=76", "--whats-new-until=89", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        for news in ["look", "quietDay", "errands", "desk", "birthdays", "research", "bar", "more"] {
            turnNews(to: "news.\(news)", in: app)
            Thread.sleep(forTimeInterval: 1.2)
            shot("Letra grande, \(news)")
            // «Probar» va al final del texto: abajo queda un solo botón y la página que se ve es la que toca.
            guard news == "look" || news == "errands" else { continue }
            for _ in 0..<3 where !element("news.try").isHittable || element("news.try").frame.maxY > element("news.next").frame.minY { scroll(app) }
            XCTAssertLessThanOrEqual(element("news.try").frame.maxY, element("news.next").frame.minY, news)
            shot("Letra grande, \(news), abajo")
        }
        XCTAssertTrue(element("news.later").isHittable)
    }
}
