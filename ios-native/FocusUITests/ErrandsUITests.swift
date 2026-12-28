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

    /// Lo escribe en la hoja y lo manda. La primera vez Focus pide permiso para usar la IA.
    private func ask(_ text: String, from button: String = "errand.new") {
        // «+» va arriba, junto al título.
        (button == "errand.new" ? element(button) : reveal(element(button))).tap()
        let field = element("errand.field")
        XCTAssertTrue(field.waitForExistence(timeout: 20), app.debugDescription)
        field.typeText(text)
        app.buttons["errand.send"].tap()
        let accept = app.buttons["Aceptar y continuar"]
        if accept.waitForExistence(timeout: 2) { accept.tap() }
        waitUntilGone(field)
    }

    func testAnErrandArrivesAndGoesToTheAgenda() {
        // En un Mac lento, con menos llegaba antes de mirar cómo se ve mientras busca.
        launch(["--nova-preview-flow", "--nova-preview-delay=25", "--ask-ai-consent"])
        reveal(element("errand.invitation"))
        shot("Encargos: por dónde empezar")
        XCTAssertTrue(element("errand.new").isHittable, "También se puede pedir sin una idea")
        element("errand.idea.gift").tap()
        XCTAssertTrue(element("errand.field").waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["errand.send"].isEnabled, "La frase empezada todavía no dice nada")
        element("errand.field").typeText("Ana, hasta $20.000. Le gusta el café")
        shot("Encargos: pedirlo")
        app.buttons["errand.send"].tap()
        let accept = app.buttons["Aceptar y continuar"]
        XCTAssertTrue(accept.waitForExistence(timeout: 20))
        shot("Encargos: el permiso la primera vez")
        accept.tap()
        wait(element("errand.title"), says: "Un regalo para Ana, hasta $20.000")
        shot("Encargos: buscando")
        // La portada también lo cuenta, en una línea.
        backToDesk(in: app)
        XCTAssertEqual(element("desk.title").label, "Estoy en eso")
        XCTAssertTrue(element("desk.door.errands").label.contains("Buscando: Un regalo para Ana"), element("desk.door.errands").label)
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
        ask("mudarnos en marzo. Somos cuatro, con dos niños que van al colegio en el centro. No tenemos auto, trabajo cerca de la estación y nos gustaría que tuviera tres piezas, cerca de un parque, sin pasar de setecientos mil al mes.", from: "errand.idea.paperwork")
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
            ask("mudarnos en marzo. Somos cuatro, con dos niños que van al colegio en el centro. No tenemos auto, trabajo cerca de la estación y nos gustaría que tuviera tres piezas, cerca de un parque, sin pasar de setecientos mil al mes.", from: "errand.idea.paperwork")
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

    func testTheMissingDetailAndTheConversation() {
        launch()
        ask("Ana. Búscame un gimnasio con piscina", from: "errand.idea.gift")
        XCTAssertTrue(element("errand.answer").waitForExistence(timeout: 20))
        wait(element("errand.text"), says: "¿En qué comuna")
        reveal(element("errand.answer"))
        shot("Encargos: falta un dato")
        element("errand.answer").tap()
        XCTAssertTrue(element("errand.question").waitForExistence(timeout: 20))
        element("errand.field").typeText("En el centro")
        shot("Encargos: contestar")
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
        ask("Avísame. Mira si cambia la hora del partido del sábado", from: "errand.idea.gift")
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
        ask("Ana. Esto falla", from: "errand.idea.gift")
        XCTAssertTrue(element("errand.retry").waitForExistence(timeout: 20))
        reveal(element("errand.retry"))
        shot("Encargos: no pudo")
        element("errand.close").tap()
        waitUntilGone(element("errand.card"))

        ask("Ana. Quiero un unicornio", from: "errand.idea.gift")
        XCTAssertTrue(element("errand.again").waitForExistence(timeout: 20))
        reveal(element("errand.again")).tap()
        XCTAssertTrue(element("errand.field").waitForExistence(timeout: 20))
        XCTAssertTrue((element("errand.field").value as? String)?.contains("unicornio") == true, "Se corrige lo que ya había escrito")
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
