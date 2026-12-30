import XCTest

/// La portada de la pestaña Focus: decidir con un toque, una cosa a la vez, abrir lo que averiguó o lo que sigue de cerca y pasar
/// a la conversación sin perder lo escrito.
final class FocusDeskUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private static let full = ["--desk-preview", "--birthday-preview=6", "--nova-preview-flow", "--nova-preview-delay=0.3"]

    private func launch(_ arguments: [String]) {
        app.launchArguments = ["--ui-testing", "--reset-fixture"] + arguments
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
        openTab("Focus", in: app)
        XCTAssertTrue(element("desk.title").waitForExistence(timeout: 20))
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func wait(_ element: XCUIElement, says text: String) -> Bool {
        let found = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)
        return XCTWaiter.wait(for: [found], timeout: 20) == .completed
    }

    func testDecidingWithOneTapAndUndoingIt() {
        launch(Self.full)
        XCTAssertEqual(element("desk.title").label, "Esto tengo para ti")
        shot("Portada")
        let first = element("desk.decision").label
        XCTAssertTrue(first.contains("Estudiar para la prueba de historia"), first)
        XCTAssertTrue(element("desk.next").label.hasPrefix("Propuesta 1 de"), element("desk.next").label)

        element("desk.accept").tap()
        XCTAssertTrue(element("nova.undo").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(element("desk.decision").label.contains("Estudiar para la prueba"), "Pasa a la siguiente")
        shot("Portada: agendado, con deshacer")
        element("nova.undo").tap()
        XCTAssertTrue(wait(element("desk.decision"), says: "Estudiar para la prueba"), "Vuelve a estar por decidir")

        element("desk.otherTime").tap()
        XCTAssertTrue(element("desk.slot").waitForExistence(timeout: 20))
        shot("Portada: otra hora")
        element("desk.slot").tap()
        XCTAssertTrue(element("nova.undo").waitForExistence(timeout: 20))
        element("nova.undo").tap()

        element("desk.dismiss").tap()
        XCTAssertTrue(element("nova.undo").waitForExistence(timeout: 20))
        XCTAssertFalse(element("desk.decision").label.contains("Estudiar para la prueba"))
    }

    /// Todo lo que tiene para la persona se ve de una vez, y lo que hay para decidir pasa de a una.
    func testEverythingFitsAndOneThingIsAskedAtATime() {
        launch(Self.full)
        let chat = app.buttons["desk.conversation"], doors = ["errands", "findings", "birthdays", "goals", "topics"]
        XCTAssertTrue(element("desk.door.topics").waitForExistence(timeout: 20), app.debugDescription)
        for page in doors { XCTAssertEqual(app.buttons.matching(identifier: "desk.door.\(page)").count, 1, page) }
        // En un iPhone chico hay que bajar un poco. Uno de 852 puntos tiene 19 menos de lugar que el de 874.
        let height = app.windows.firstMatch.frame.height
        if height > 800 {
            XCTAssertLessThanOrEqual(element("desk.door.topics").frame.maxY + min(max(height - 852, 0), 19), chat.frame.minY, "La portada no cabe en la pantalla")
        }
        shot("Portada: de un vistazo")
        let next = element("desk.next"), count = Int(next.label.components(separatedBy: " ").last ?? "") ?? 0
        XCTAssertGreaterThan(count, 1, next.label)
        var seen: Set<String> = []
        for index in 1...count {
            XCTAssertTrue(wait(next, says: "Propuesta \(index) de \(count)"), next.label)
            let cards = ["desk.decision", "desk.birthday", "desk.mode.offer", "desk.daynotes"].filter { element($0).exists }
            XCTAssertEqual(cards.count, 1, "Una a la vez: \(cards)")
            seen.insert(cards.first.map { $0 == "desk.decision" ? element($0).label : $0 } ?? "")
            next.tap()
            // La que se va termina de irse.
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertEqual(seen.count, count, "\(seen)")
        XCTAssertTrue(seen.contains("desk.birthday"), "\(seen)")
        XCTAssertTrue(wait(next, says: "Propuesta 1 de \(count)"), "Después de la última vuelve la primera")
    }

    func testWhatItFoundAndWhatItFollows() {
        launch(Self.full)
        XCTAssertFalse(element("desk.door.birthdays").label.contains("Ana"), "Su tarjeta ya está más arriba")
        XCTAssertTrue(element("desk.door.goals").label.contains(" 0 de 3"), element("desk.door.goals").label)
        openDoor("goals", titled: "Tus metas", in: app)
        XCTAssertFalse(app.textViews["nova.input"].isHittable, "La barra se queda en la portada")
        shot("Portada: las metas, en su página")
        app.tabBars.buttons["Focus"].tap()
        XCTAssertTrue(element("desk.title").waitForExistence(timeout: 20), "Tocar la pestaña vuelve al principio")

        openDoor("findings", titled: "Te averigüé", in: app)
        XCTAssertTrue(element("desk.note").exists)
        XCTAssertTrue(element("daynote.source").exists, "Siempre con su página")
        shot("Portada: lo que averiguó")
        // Agendar lo que averiguó es pedírselo a Focus, en la conversación.
        element("desk.note.schedule").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Tú: Agenda esto que me averiguaste'")).firstMatch.waitForExistence(timeout: 20))
        shot("Agendar lo averiguado")
        app.buttons["nova.back"].tap()
        XCTAssertTrue(element("desk.title").waitForExistence(timeout: 20), "De la conversación se vuelve a la portada")
    }

    func testWritingFromTheDeskOpensTheConversationAndComingBackIsOneTap() {
        launch(Self.full)
        let input = app.textViews["nova.input"]
        input.tap(); input.typeText("hoy tengo fútbol a las 9 de la noche")
        XCTAssertTrue(element("desk.title").exists, "Escribir no la saca de la portada")
        app.buttons["nova.send"].tap()
        XCTAssertTrue(app.buttons["nova.back"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Fútbol")).firstMatch.waitForExistence(timeout: 30))
        shot("De la portada a la conversación")
        app.tabBars.buttons["Agenda"].tap()
        app.tabBars.buttons["Focus"].tap()
        XCTAssertTrue(app.buttons["nova.back"].waitForExistence(timeout: 20), "Vuelve a la conversación que dejó")
        input.tap(); input.typeText("mi borrador")
        app.buttons["nova.back"].tap()
        XCTAssertTrue(element("desk.title").waitForExistence(timeout: 20))
        XCTAssertEqual(input.value as? String, "mi borrador", "Lo escrito pasa con ella")
        XCTAssertFalse(element("capture.result").exists, "Lo que ya leyó no se repite")
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 11))
        // Arrastrar hacia abajo cierra el teclado, también en la portada.
        let screen = app.windows.firstMatch
        screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32)).press(forDuration: 0.05, thenDragTo: screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92)))
        XCTAssertTrue(app.buttons["desk.conversation"].waitForExistence(timeout: 20))
        app.buttons["desk.conversation"].tap()
        XCTAssertTrue(app.buttons["nova.back"].waitForExistence(timeout: 20))
        // Desde el borde, como en el resto del iPhone.
        screen.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.4)).press(forDuration: 0.05, thenDragTo: screen.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.4)))
        XCTAssertTrue(element("desk.title").waitForExistence(timeout: 20))
    }

    func testAnAnswerThatArrivesOnTheDeskIsShownThere() {
        launch(["--desk-preview", "--nova-preview-flow", "--nova-preview-delay=20", "--notices-stay"])
        let input = app.textViews["nova.input"]
        input.tap(); input.typeText("hoy tengo fútbol a las 9 de la noche")
        app.buttons["nova.send"].tap()
        XCTAssertTrue(app.buttons["nova.back"].waitForExistence(timeout: 20))
        app.buttons["nova.back"].tap()
        XCTAssertTrue(app.otherElements["nova.progress"].waitForExistence(timeout: 20), "Se ve que sigue trabajando")
        shot("Portada mientras responde")
        XCTAssertTrue(app.staticTexts["capture.result"].waitForExistence(timeout: 60))
        shot("Portada con la respuesta")
        // Lo guardado se toca para verlo en la conversación.
        app.staticTexts["capture.result"].tap()
        XCTAssertTrue(app.buttons["nova.back"].waitForExistence(timeout: 20))
    }

    func testAnEmptyDeskSaysWhatItDoesAndInvites() {
        launch(["--nova-preview-flow"])
        XCTAssertEqual(element("desk.title").label, "Trabajo para ti")
        for page in ["errands", "birthdays", "goals", "topics"] { XCTAssertTrue(element("desk.door.\(page)").exists, page) }
        XCTAssertFalse(element("desk.door.findings").exists, "Todavía no averigua nada")
        XCTAssertFalse(element("desk.next").exists)
        // Sin nada que decidir, sobre la barra van ideas para pedir.
        XCTAssertTrue(app.buttons["nova.starter.week"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.buttons.matching(identifier: "nova.starter.week").count, 1)
        shot("Portada sin nada todavía")
        app.terminate()
        launch([])
        XCTAssertTrue(element("nova.signIn").waitForExistence(timeout: 20))
        XCTAssertFalse(element("desk.conversation").exists)
        shot("Portada sin cuenta")
    }

    /// Legible en claro, en oscuro y con la letra más grande.
    func testTheDeskIsReadableInBothAppearancesAndWithLargeText() throws {
        var issues: [String] = []
        for appearance in ["light", "dark"] {
            launch(Self.full + ["--appearance=\(appearance)"])
            for moment in ["arriba", "abajo"] {
                if moment == "abajo" { for _ in 0..<5 { scroll(app) }; Thread.sleep(forTimeInterval: 1) }
                shot("Portada \(appearance) \(moment)")
                let bar = app.navigationBars.firstMatch, chat = app.buttons["desk.conversation"].frame.minY - 20
                try app.audit(for: [.contrast, .sufficientElementDescription]) { issue in
                    if let element = issue.element {
                        // Lo que va pasando por debajo del título o de la barra de escribir no se está leyendo.
                        if element.frame.minY < bar.frame.maxY, !bar.staticTexts[element.label].exists { return true }
                        if element.frame.maxY > chat { return true }
                    }
                    issues.append("\(appearance) \(moment): \(issue.compactDescription) · \(issue.element?.label ?? "sin elemento")")
                    return true
                }
            }
            app.terminate()
        }
        XCTAssertEqual(issues, [])
        launch(Self.full + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        shot("Portada letra grande 1")
        let accept = element("desk.accept")
        // En un iPhone chico con la letra más grande queda libre una franja angosta: se arrastra desde ahí, no desde los botones.
        let window = app.windows.firstMatch
        for _ in 0..<24 where !(accept.exists && accept.isHittable) || accept.frame.maxY > app.buttons["desk.conversation"].frame.minY {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.44))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)), withVelocity: .default, thenHoldForDuration: 0.1)
        }
        shot("Portada letra grande 2")
        XCTAssertTrue(accept.isHittable)
        XCTAssertLessThanOrEqual(accept.frame.maxX, app.windows.firstMatch.frame.maxX)
    }
}
