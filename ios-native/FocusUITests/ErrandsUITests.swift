import XCTest

/// Dejarle un encargo a Focus, como lo hace una persona: pedirlo, seguir con otra cosa, ver lo que trajo,
/// agendarlo, contestar lo que falta y dejar algo en vigilancia. Lo que contesta el servidor es inventado.
final class ErrandsUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String] = ["--nova-preview-flow", "--nova-preview-delay=1.5"]) {
        app.launchArguments = ["--ui-testing", "--reset-fixture"] + arguments
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
        openTab("Focus", in: app)
        XCTAssertTrue(element("desk.title").waitForExistence(timeout: 20))
        openDoor("errands", titled: "Encargos", in: app)
    }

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

    /// Lo que se ve de la página: entre su título y las pestañas, o el aviso con «Deshacer» si está.
    private var bounds: (top: CGFloat, bottom: CGFloat) {
        // El aviso dura diez segundos: puede irse entre que se mira si está y se mide.
        let undo = ["errands.undo", "errands.undoDelete"].compactMap { app.buttons[$0].exists ? try? app.buttons[$0].snapshot().frame.minY : nil }.first
        return (app.navigationBars.firstMatch.frame.maxY, (undo ?? app.tabBars.firstMatch.frame.minY) - 12)
    }

    /// Baja o sube hasta que algo quede a la vista.
    @discardableResult
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        let (top, bottom) = bounds
        for _ in 0..<14 {
            let frame = element.exists ? element.frame : nil
            // Con la letra más grande hay filas más altas que lo que se ve: basta con que llenen la mitad.
            if let frame, frame.minY >= top && frame.maxY <= bottom || min(frame.maxY, bottom) - max(frame.minY, top) > (bottom - top) / 2 { break }
            scroll(app, down: !(frame.map { $0.minY < top } ?? false))
        }
        Thread.sleep(forTimeInterval: 0.8)
        return element
    }

    /// Con la letra más grande, en un iPhone chico, una fila no cabe entera: se toca donde se ve, no en su centro,
    /// que queda detrás de las pestañas.
    private func tapWhereItShows(_ element: XCUIElement) {
        let frame = reveal(element).frame, (top, bottom) = bounds
        let y = (max(frame.minY, top) + min(frame.maxY, bottom)) / 2
        element.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.width / 2, dy: y - frame.minY)).tap()
    }

    /// Lo escribe y lo manda. La primera vez Focus pide permiso para usar la IA.
    private func ask(_ text: String) {
        element("errand.new").tap()
        let say = element("errand.say")
        XCTAssertTrue(say.waitForExistence(timeout: 20), app.debugDescription)
        say.tap()
        write(text)
        app.buttons["errand.send"].tap()
        let accept = app.buttons["Aceptar y continuar"]
        if accept.waitForExistence(timeout: 2) { accept.tap() }
        waitUntilGone(element("errand.field"))
    }

    /// El teclado no sale solo: hay que tocar el texto.
    private func write(_ text: String, line: UInt = #line) {
        let field = element("errand.field")
        XCTAssertTrue(field.waitForExistence(timeout: 20), app.debugDescription, line: line)
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertNotEqual(field.value(forKey: "hasKeyboardFocus") as? Bool, true, "El teclado se abrió solo", line: line)
        openKeyboard(in: field)
        field.typeText(text)
    }

    /// Una de las opciones que Focus ofrece para contestar.
    private func choose(_ label: String, line: UInt = #line) {
        let choice = app.buttons.matching(NSPredicate(format: "identifier == 'errand.choice' AND label BEGINSWITH %@", label)).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 20), "\(label)\n\(app.debugDescription)", line: line)
        // En un iPhone chico las últimas quedan más abajo.
        for _ in 0..<5 where !choice.isHittable || choice.frame.maxY > bottomOfTheSheet { app.swipeUp(velocity: .slow) }
        Thread.sleep(forTimeInterval: 0.5)
        choice.tap()
    }

    /// Lo que va más abajo queda detrás de los botones fijos.
    private var bottomOfTheSheet: CGFloat {
        let fixed = ["errand.send", "errand.next", "errand.say"].map { app.buttons[$0] }.filter(\.exists).map(\.frame.minY)
        return (fixed.min() ?? app.frame.maxY) - 8
    }

    /// Un encargo entero sin escribir nada: lo que Focus ya sabe de Ana queda puesto, y lo demás se toca.
    func testAnErrandArrivesAndGoesToTheAgenda() {
        // En un Mac lento, con menos llegaba antes de mirar cómo se ve mientras busca.
        // Y «Deshacer» dura 10 segundos: en iOS 17.5 la prueba llegó a tocarlo a los 11,7.
        launch(["--nova-preview-flow", "--nova-preview-delay=25", "--ask-ai-consent", "--birthday-preview=12", "--notice-seconds=60"])
        reveal(element("errand.idea.gift"))
        shot("Encargos: por dónde empezar")
        XCTAssertTrue(element("errand.new").isHittable, "También se puede pedir sin una idea")
        XCTAssertEqual(element("errand.idea.gift").label, "Un regalo para Ana")
        element("errand.idea.gift").tap()
        let sentence = element("errand.sentence")
        XCTAssertTrue(sentence.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(sentence.label.hasPrefix("Búscame un regalo para mi hermana Ana, a quien le gusta"), sentence.label)
        XCTAssertEqual(element("errand.ask").label, "¿Hasta cuánto?", "Solo pregunta lo que no sabe")
        XCTAssertEqual(app.keyboards.count, 0, "El teclado no sale al empezar")
        shot("Encargos: armarlo")
        choose("Hasta")
        XCTAssertTrue(element("errand.ready").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(sentence.label.contains(", hasta "), sentence.label)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Encargos: armado")
        app.buttons["errand.send"].tap()
        let accept = app.buttons["Aceptar y continuar"]
        XCTAssertTrue(accept.waitForExistence(timeout: 20))
        shot("Encargos: el permiso la primera vez")
        accept.tap()
        wait(element("errand.title"), says: "Un regalo para mi hermana Ana")
        shot("Encargos: buscando")
        // La portada también lo cuenta, en una línea.
        backToDesk(in: app)
        XCTAssertEqual(element("desk.title").label, "Estoy en eso")
        XCTAssertTrue(element("desk.door.errands").label.contains("Buscando: Un regalo para mi hermana Ana"), element("desk.door.errands").label)
        shot("Encargos: buscando, en la portada")
        openDoor("errands", titled: "Encargos", in: app)

        XCTAssertTrue(element("errand.option").waitForExistence(timeout: 60))
        XCTAssertEqual(count("errand.option"), 3)
        wait(element("errand.option"), says: "$14.990")
        reveal(element("errand.more"))
        shot("Encargos: listo")
        element("errand.more").tap()
        let fourth = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in count("errand.option") == 4 }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [fourth], timeout: 60), .completed, app.debugDescription)
        XCTAssertTrue(element("errand.option").label.contains("Taza térmica"), "Lo nuevo va primero")

        reveal(element("errand.schedule")).tap()
        let choice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cafetera italiana'")).allElementsBoundByIndex.first { $0.identifier != "errand.option" }
        XCTAssertNotNil(choice, app.debugDescription)
        shot("Encargos: cuál agendar")
        choice?.tap()
        XCTAssertTrue(element("desk.slot").waitForExistence(timeout: 20))
        shot("Encargos: cuándo")
        element("desk.slot").tap()
        XCTAssertTrue(element("errands.undo").waitForExistence(timeout: 20))
        let booked = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'En tu agenda'")).firstMatch
        XCTAssertTrue(booked.waitForExistence(timeout: 20), app.debugDescription)
        // «Deshacer» se va solo a los 10 segundos: con el Mac cargado, buscar el texto en la pantalla tomaba más que eso.
        shot("Encargos: agendado")
        element("errands.undo").tap()
        waitUntilGone(booked)

        reveal(element("errand.close")).tap()
        waitUntilGone(element("errand.card"))
        element("errands.undo").tap()
        XCTAssertTrue(element("errand.card").waitForExistence(timeout: 20), "Deshacer lo devuelve")
    }

    /// Lo que encontró queda también en la conversación, y Focus pregunta lo que le falta.
    /// Un pedido grande: cabe entero, se dice que toma más y la respuesta se lee completa, con sus páginas.
    func testAResearchIsReadWhole() {
        // En los Mac de GitHub, con 12 segundos la respuesta llegaba antes de alcanzar a mirar.
        launch(["--nova-preview-flow", "--nova-preview-delay=25"])
        ask("Averigua qué necesito para mudarnos en marzo. Somos cuatro, con dos niños que van al colegio en el centro. No tenemos auto, trabajo cerca de la estación y nos gustaría que tuviera tres piezas, cerca de un parque, sin pasar de setecientos mil al mes.")
        wait(element("errand.text"), says: "Es una investigación grande")
        reveal(element("errand.text"))
        shot("Investigación: buscando")
        let report = element("errand.report")
        XCTAssertTrue(report.waitForExistence(timeout: 60), app.debugDescription)
        XCTAssertTrue(report.label.contains("Dónde buscar · Cuánto cuesta"), report.label)
        XCTAssertEqual(count("errand.option"), 1)
        reveal(report)
        shot("Investigación: la tarjeta")
        report.tap()
        XCTAssertTrue(element("research.title").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.buttons["research.share"].exists)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Investigación completa")
        let last = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'De dónde salió'")).firstMatch
        for _ in 0..<8 where !last.exists || !last.isHittable { app.swipeUp() }
        XCTAssertTrue(last.isHittable, app.debugDescription)
        app.swipeUp()
        Thread.sleep(forTimeInterval: 0.6)
        shot("Investigación: de dónde salió")
        app.buttons["research.close"].tap()
        waitUntilGone(element("research.title"))
    }

    /// La página completa se lee igual de bien de noche y con la letra más grande.
    func testAResearchIsReadableInBothAppearancesAndWithLargeText() throws {
        func open(_ arguments: [String]) {
            launch(["--nova-preview-flow", "--nova-preview-delay=1"] + arguments)
            ask("Averigua qué necesito para mudarnos en marzo. Somos cuatro, con dos niños que van al colegio en el centro. No tenemos auto, trabajo cerca de la estación y nos gustaría que tuviera tres piezas, cerca de un parque, sin pasar de setecientos mil al mes.")
            tapWhereItShows(element("errand.report"))
            XCTAssertTrue(element("research.title").waitForExistence(timeout: 20), app.debugDescription)
            Thread.sleep(forTimeInterval: 1.2)
        }
        var issues: [String] = []
        for appearance in ["light", "dark"] {
            open(["--appearance=\(appearance)"])
            for part in 1...2 {
                if part > 1 { app.swipeUp(); Thread.sleep(forTimeInterval: 1.2) }
                shot("Investigación \(appearance) \(part)")
                let bar = app.navigationBars.containing(.button, identifier: "research.close").firstMatch
                try app.audit(for: [.contrast, .sufficientElementDescription]) { issue in
                    // Lo que va pasando por debajo del título no se está leyendo.
                    if let element = issue.element, element.frame.minY < bar.frame.maxY { return true }
                    issues.append("\(appearance) \(part): \(issue.compactDescription) · \(issue.element?.label ?? "sin elemento")")
                    return true
                }
            }
            app.terminate()
        }
        XCTAssertEqual(issues, [])
        open(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        func widest(_ piece: XCUIElementSnapshot) -> CGFloat { piece.children.map(widest).reduce(piece.frame.maxX, max) }
        let page = app.scrollViews.containing(.staticText, identifier: "research.title").firstMatch
        // Un punto de margen: las medidas vienen redondeadas.
        XCTAssertLessThanOrEqual(widest(try page.snapshot()), app.windows.firstMatch.frame.maxX + 1, "Algo se sale de la pantalla")
        for part in 1...3 {
            shot("Investigación letra grande \(part)")
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.6)
        }
    }

    /// Nada puesto de antes: se contesta de a una, se cambia tocando la frase y lo que no está se dice.
    func testAnErrandIsMadeByTapping() {
        launch(["--nova-preview-flow", "--nova-preview-delay=600"])
        element("errand.new").tap()
        let start = element("errand.start.gift")
        XCTAssertTrue(start.waitForExistence(timeout: 20), app.debugDescription)
        shot("Encargo nuevo: las ideas")
        start.tap()
        let sentence = element("errand.sentence"), send = app.buttons["errand.send"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(send.isEnabled, "Sin saber para quién no hay qué buscar")
        XCTAssertEqual(element("errand.ask").label, "¿Para quién es?")
        choose("Mi papá")
        wait(sentence, says: "para mi papá, a quien le gusta qué le gusta")
        wait(element("errand.ask"), says: "¿Qué le gusta?")
        XCTAssertTrue(send.isEnabled, "Con eso ya se puede encargar")
        choose("La música")
        choose("Cocinar")
        wait(sentence, says: "a quien le gusta la música y cocinar")
        XCTAssertTrue(app.buttons["errand.next"].exists, "Puede elegir más: seguir lo decide la persona")
        Thread.sleep(forTimeInterval: 0.6)
        shot("Encargo nuevo: varias a la vez")
        app.buttons["errand.next"].tap()
        wait(element("errand.ask"), says: "¿Hasta cuánto?")
        choose("Da lo mismo")
        wait(element("errand.ask"), says: "¿Para cuándo?")
        choose("Sin apuro")
        XCTAssertTrue(element("errand.ready").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertEqual(sentence.label, "Búscame un regalo para mi papá, a quien le gusta la música y cocinar.")
        XCTAssertTrue(element("errand.add.budget").exists, "Lo que pasó de largo se puede sumar")
        // Cambia de persona tocándola en la frase, y dice una que no está.
        element("errand.piece.who").tap()
        wait(element("errand.ask"), says: "¿Para quién es?")
        element("errand.own").tap()
        write("Mi profesora de piano")
        shot("Encargo nuevo: otra persona")
        app.buttons["errand.own.done"].tap()
        wait(sentence, says: "para mi profesora de piano, a quien le gusta la música y cocinar")
        XCTAssertTrue(element("errand.ready").waitForExistence(timeout: 20), "No vuelve a preguntar lo ya contestado")
        // Un detalle más, con sus palabras, sigue desde la frase armada.
        element("errand.say").tap()
        XCTAssertTrue(element("errand.field").waitForExistence(timeout: 20))
        XCTAssertTrue((element("errand.field").value as? String ?? "").hasPrefix("Búscame un regalo para mi profesora de piano"), element("errand.field").value as? String ?? "")
        element("errand.back").tap()
        XCTAssertTrue(element("errand.ready").waitForExistence(timeout: 20), "Volver deja el encargo como estaba")
        send.tap()
        let accept = app.buttons["Aceptar y continuar"]
        if accept.waitForExistence(timeout: 2) { accept.tap() }
        wait(element("errand.title"), says: "Un regalo para mi profesora de piano")
    }

    /// Hablarle: la hoja abre escuchando, y lo dicho se encarga sin tocar el teclado.
    func testAnErrandCanBeSaid() {
        launch(["--nova-preview-flow", "--nova-preview-delay=600", "--voice-preview=phrase"])
        reveal(element("errand.tell")).tap()
        let field = element("errand.field")
        XCTAssertTrue(field.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.buttons["voice.stop"].waitForExistence(timeout: 20), "Abre escuchando: " + app.debugDescription)
        let heard = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in ((element("errand.field").value as? String) ?? "").split(separator: " ").count >= 3 }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [heard], timeout: 20), .completed, app.debugDescription)
        XCTAssertEqual(app.keyboards.count, 0)
        shot("Encargo nuevo: dicho")
        app.buttons["errand.send"].tap()
        let accept = app.buttons["Aceptar y continuar"]
        if accept.waitForExistence(timeout: 3) { accept.tap() }
        XCTAssertTrue(element("errand.card").waitForExistence(timeout: 20), app.debugDescription)
    }

    func testTheMissingDetailAndTheConversation() {
        launch()
        ask("Búscame un gimnasio con piscina")
        XCTAssertTrue(element("errand.answer").waitForExistence(timeout: 20))
        wait(element("errand.text"), says: "¿En qué comuna")
        reveal(element("errand.answer"))
        shot("Encargos: falta un dato")
        element("errand.answer").tap()
        XCTAssertTrue(element("errand.question").waitForExistence(timeout: 20))
        XCTAssertEqual(app.keyboards.count, 0, "Se contesta con un toque: el teclado no sale")
        Thread.sleep(forTimeInterval: 0.8)
        shot("Encargos: contestar")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'errand.choice' AND label == 'Donde sea'")).firstMatch.exists, app.debugDescription)
        write("En el centro")
        app.buttons["errand.send"].tap()
        XCTAssertTrue(element("errand.option").waitForExistence(timeout: 20))
        XCTAssertTrue(element("errand.title").label.contains("Un gimnasio con piscina"))

        backToDesk(in: app)
        XCTAssertTrue(element("desk.door.errands").label.contains("Listo: Un gimnasio con piscina"), element("desk.door.errands").label)
        app.buttons["desk.conversation"].tap()
        let told = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Ya está tu encargo'")).firstMatch
        XCTAssertTrue(told.waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        shot("Encargos: en la conversación")
    }

    func testWatchingSomethingUntilItChanges() {
        launch()
        ask("Avísame si cambia la hora del partido del sábado")
        XCTAssertTrue(element("errand.option").waitForExistence(timeout: 20))
        // Con el reloj del iPhone: «a las 18:00» o «a las 6:00 p. m.».
        let hour = NSPredicate(format: "label CONTAINS 'a las 18:00' OR label CONTAINS 'a las 6:00'")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: hour, object: element("errand.option"))], timeout: 20), .completed, element("errand.option").label)
        reveal(element("errand.schedule"))
        shot("Encargos: lo que vigila, recién llegado")
        element("errand.schedule").tap()
        XCTAssertTrue(element("errands.undo").waitForExistence(timeout: 20), "Con día y hora va directo a la agenda")

        reveal(element("errand.close")).tap()
        XCTAssertTrue(element("errand.watch").waitForExistence(timeout: 20))
        waitUntilGone(element("errand.card"))
        wait(element("errand.watch"), says: "Sin cambios. Lo revisé hoy")
        reveal(element("errand.watch"))
        shot("Encargos: atento")
        element("errand.watch.options").tap()
        app.buttons["Dejar de vigilar"].tap()
        waitUntilGone(element("errand.watch"))
        XCTAssertTrue(element("errand.invitation").waitForExistence(timeout: 20))
    }

    func testWhatCouldNotBeDone() {
        launch(["--nova-preview-flow", "--nova-preview-delay=0.4"])
        ask("Búscame una lámpara. Esto falla")
        XCTAssertTrue(element("errand.retry").waitForExistence(timeout: 20))
        reveal(element("errand.retry"))
        shot("Encargos: no pudo")
        element("errand.close").tap()
        waitUntilGone(element("errand.card"))

        ask("Búscame un unicornio")
        XCTAssertTrue(element("errand.again").waitForExistence(timeout: 20))
        reveal(element("errand.again")).tap()
        XCTAssertTrue(element("errand.field").waitForExistence(timeout: 20))
        XCTAssertTrue((element("errand.field").value as? String)?.contains("unicornio") == true, "Se corrige lo que ya había escrito")
        // Un cambio se pide tocando, y tocarlo otra vez lo saca.
        let change = app.buttons.matching(NSPredicate(format: "identifier == 'errand.change' AND label == 'Más barato'")).firstMatch
        change.tap()
        let cheaper = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS 'Que sea más barato.'"), object: element("errand.field"))
        XCTAssertEqual(XCTWaiter.wait(for: [cheaper], timeout: 10), .completed, element("errand.field").value as? String ?? "")
        shot("Encargos: de otra forma")
        change.tap()
        let asBefore = XCTNSPredicateExpectation(predicate: NSPredicate(format: "NOT (value CONTAINS 'barato')"), object: element("errand.field"))
        XCTAssertEqual(XCTWaiter.wait(for: [asBefore], timeout: 10), .completed, element("errand.field").value as? String ?? "")
        app.buttons["Cancelar"].tap()

        ask("Llama a mi dentista")
        XCTAssertTrue(element("errand.talk").waitForExistence(timeout: 20))
        reveal(element("errand.talk"))
        shot("Encargos: eso no se busca")
        element("errand.talk").tap()
        XCTAssertTrue(app.buttons["nova.back"].waitForExistence(timeout: 20), "Sigue conversando")
    }

    func testTheSectionIsReadableInBothAppearancesAndWithLargeText() throws {
        var issues: [String] = []
        for appearance in ["light", "dark"] {
            launch(["--errand-preview", "--nova-preview-flow", "--nova-preview-delay=600", "--appearance=\(appearance)"])
            reveal(element("errand.more"))
            shot("Encargos \(appearance)")
            let bar = app.navigationBars.firstMatch, chat = bounds.bottom
            try app.audit(for: [.contrast, .sufficientElementDescription]) { issue in
                if let element = issue.element {
                    // Lo que va pasando por debajo del título o de las pestañas no se está leyendo.
                    if element.frame.minY < bar.frame.maxY, !bar.staticTexts[element.label].exists { return true }
                    if element.frame.maxY > chat { return true }
                }
                issues.append("\(appearance): \(issue.compactDescription) · \(issue.element?.label ?? "sin elemento")")
                return true
            }
            reveal(element("errand.watch"))
            shot("Encargos \(appearance), lo que vigila")
            app.terminate()
        }
        XCTAssertEqual(issues, [])
        launch(["--errand-preview", "--nova-preview-flow", "--nova-preview-delay=600", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        for part in 1...4 {
            scroll(app)
            Thread.sleep(forTimeInterval: 0.8)
            shot("Encargos letra grande \(part)")
        }
        let window = app.windows.firstMatch.frame
        for index in 0..<count("errand.option") {
            XCTAssertLessThanOrEqual(app.descendants(matching: .any).matching(identifier: "errand.option").element(boundBy: index).frame.maxX, window.maxX)
        }
    }
}
