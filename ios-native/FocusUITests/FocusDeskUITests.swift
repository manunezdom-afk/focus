import XCTest

/// La portada de la pestaña Focus: decidir con un toque, ver lo que averiguó, seguir algo de cerca y
/// pasar a la conversación sin perder lo escrito.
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

    /// Baja hasta que algo quede sobre la barra de escribir.
    private func reveal(_ element: XCUIElement) {
        for _ in 0..<14 where !element.exists || !element.isHittable || element.frame.maxY > app.textViews["nova.input"].frame.minY - 60 { scroll(app) }
        Thread.sleep(forTimeInterval: 0.8)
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

    func testWhatItFoundAndWhatItFollows() {
        launch(Self.full)
        reveal(element("desk.note.schedule"))
        XCTAssertTrue(element("daynote.source").exists, "Siempre con su página")
        shot("Portada: lo que averiguó")
        reveal(element("desk.followed.topics"))
        shot("Portada: lo que sigue")
        XCTAssertFalse(element("desk.followed.birthdays").label.contains("Ana"), "Su tarjeta ya está más arriba")
        XCTAssertTrue(element("desk.followed.goals").label.contains("Esta semana llevas 0 de 3"), element("desk.followed.goals").label)
        element("desk.followed.goals").tap()
        XCTAssertTrue(app.navigationBars["Tus metas"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(app.textViews["nova.input"].isHittable, "La barra se queda en la portada")
        app.tabBars.buttons["Focus"].tap()
        XCTAssertTrue(element("desk.title").waitForExistence(timeout: 20), "Tocar la pestaña vuelve al principio")

        // Agendar lo que averiguó es pedírselo a Focus, en la conversación.
        reveal(element("desk.note.schedule"))
        element("desk.note.schedule").tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Tú: Agenda esto que me averiguaste'")).firstMatch.waitForExistence(timeout: 20))
        shot("Agendar lo averiguado")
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
        launch(["--desk-preview", "--nova-preview-flow", "--nova-preview-delay=20"])
        let input = app.textViews["nova.input"]
        input.tap(); input.typeText("hoy tengo fútbol a las 9 de la noche")
        app.buttons["nova.send"].tap()
        XCTAssertTrue(app.buttons["nova.back"].waitForExistence(timeout: 20))
        app.buttons["nova.back"].tap()
        XCTAssertTrue(app.otherElements["nova.progress"].waitForExistence(timeout: 20), "Se ve que sigue trabajando")
        shot("Portada mientras responde")
        XCTAssertTrue(app.staticTexts["capture.result"].waitForExistence(timeout: 60))
        shot("Portada con la respuesta")
        app.buttons["capture.history"].tap()
        XCTAssertTrue(app.buttons["nova.back"].waitForExistence(timeout: 20))
    }

    func testAnEmptyDeskSaysWhatItDoesAndInvites() {
        launch(["--nova-preview-flow"])
        XCTAssertEqual(element("desk.title").label, "Trabajo para ti")
        for page in ["birthdays", "goals", "topics"] { XCTAssertTrue(element("desk.add.\(page)").exists, page) }
        // Las sugerencias están en la página: la barra no las repite.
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
