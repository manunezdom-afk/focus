import XCTest

final class HomePriorityUITests: FocusUITestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset-fixture"]
        app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 15))
    }

    func testHomeDoesNotPromoteAnUnscheduledSomedayTaskAndPersistsTheDecision() {
        openTab("Tareas")
        element("task.new").tap()
        let title = element("task.title")
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        title.tap()
        title.typeText("Leer cuando tenga tiempo")
        element("task.save").tap()
        openTab("Hoy")

        XCTAssertTrue(element("today.priority.empty").waitForExistence(timeout: 20))
        XCTAssertEqual(priorityRows.count, 0)
        attachScreenshot("Home sin prioridades artificiales")

        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        XCTAssertTrue(element("today.priority.empty").waitForExistence(timeout: 20))
    }

    func testHomeShowsOnlyThreePrioritiesAndReplenishesAfterCompletion() {
        openTab("Tareas")
        for title in ["Cerrar presupuesto", "Enviar propuesta", "Llamar al proveedor", "Revisar contrato"] {
            createHighPriorityTask(title)
        }

        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        XCTAssertTrue(priorityRows.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(priorityRows.count, 3)
        XCTAssertTrue(app.buttons["Ver las demás tareas"].exists)
        attachScreenshot("Home con tres prioridades")

        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "today.complete.")).firstMatch.tap()
        // El círculo se llena y recién ahí la tarea se va y entra la cuarta.
        let more = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["Ver las demás tareas"])
        XCTAssertEqual(XCTWaiter.wait(for: [more], timeout: 10), .completed)
        XCTAssertEqual(priorityRows.count, 3)
    }

    /// Con más de lo que cabe en «Lo importante», debajo dice dónde está el resto. Con la letra grande los dos enlaces no
    /// caben lado a lado: van uno debajo del otro, cada uno en su renglón.
    func testWhatDoesNotFitIsOneTapAway() {
        let tasks = app.buttons["Ver las demás tareas"], reminders = app.buttons["Revisar avisos"]
        for size in ["AccessibilityL", "XXXL", "L"] {
            app.terminate()
            app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=crowded",
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
            app.launch()
            let title = element("today.quiet.title")
            XCTAssertTrue(title.waitForExistence(timeout: 30))
            // Faltan cinco tareas y cinco avisos: lo que se terminó es la agenda, no el día.
            XCTAssertEqual(title.label, "Ya no te queda nada en la agenda")
            attachScreenshot("Más de lo que cabe, letra \(size)")
            let bar = element("capture.input")
            for _ in 0..<8 where !(reminders.exists && reminders.frame.maxY < bar.frame.minY - 70) { scroll(app) }
            XCTAssertTrue(tasks.exists && reminders.exists, app.debugDescription)
            let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(rawValue: "UICTContentSizeCategory\(size)"))
            let line = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traits).lineHeight
            for link in [tasks, reminders] {
                XCTAssertLessThan(link.frame.height, max(44, line) + 6, "Letra \(size): «\(link.label)» ocupa dos renglones")
                XCTAssertLessThanOrEqual(link.frame.maxX, app.frame.maxX - 8)
            }
            XCTAssertFalse(tasks.frame.insetBy(dx: 1, dy: 1).intersects(reminders.frame.insetBy(dx: 1, dy: 1)))
            attachScreenshot("Dónde está el resto, letra \(size)")
        }
        tasks.tap()
        XCTAssertTrue(element("task.new").waitForExistence(timeout: 20))
        openTab("Hoy")
        XCTAssertTrue(reminders.waitForExistence(timeout: 20))
        reminders.tap()
        XCTAssertTrue(app.staticTexts["Agenda"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Agenda"].firstMatch.isSelected || app.tabBars.buttons["Agenda"].isSelected)
    }

    /// Lo que empezó hace rato y no tiene hora de término no tapa lo que viene en tres minutos.
    func testWhatComesNextTakesThePlaceOfWhatAlreadyStarted() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=handoff"]
        app.launch()
        let next = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Jugar fútbol QA'")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 30))
        attachScreenshot("Lo que sigue, arriba")
        XCTAssertTrue(app.staticTexts["Lo próximo"].exists)
        XCTAssertFalse(app.staticTexts["Ahora"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Estudiar matemáticas QA'")).firstMatch.exists)
    }

    /// Como en la app de verdad: con la hora real y los consejos encendidos. En iOS 18.6, Hoy se
    /// redibujaba sin fin al guardar algo o cambiar de pestaña, y Focus no respondía más.
    func testFocusKeepsRespondingWithTheRealClockAndAdvice() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--hilante-initiative"]
        app.launch()
        openTab("Tareas")
        createHighPriorityTask("Cerrar presupuesto")
        // La hoja de la tarea todavía se está yendo: el primer toque caía en nada.
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: app.tabBars.buttons["Hoy"])
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 60), .completed)
        for round in 1...4 {
            for tab in ["Hoy", "Focus", "Agenda", "Tareas"] {
                app.tabBars.buttons[tab].tap()
                XCTAssertTrue(app.tabBars.buttons[tab].isSelected, "vuelta \(round), \(tab)")
            }
        }
        createHighPriorityTask("Enviar propuesta")
        openTab("Hoy")
        XCTAssertTrue(priorityRows.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(priorityRows.count, 2)
        attachScreenshot("Hoy después de cambiar de pestaña")
    }

    /// Cada actividad lleva su dibujo en Hoy, en Agenda, en Tareas y al editar.
    func testEachActivityHasItsOwnDrawing() throws {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=drawings"]
        app.launch()
        let meeting = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Reunión de equipo"))
        for tab in ["Hoy", "Agenda"] {
            openTab(tab)
            let first = meeting.firstMatch
            XCTAssertTrue(first.waitForExistence(timeout: 30))
            attachScreenshot("Dibujos en \(tab)")
            app.swipeUp()
            attachScreenshot("Más dibujos en \(tab)")
            app.swipeDown()
        }
        openTab("Tareas")
        attachScreenshot("Dibujos en Tareas")
        openTab("Hoy")
        meeting.firstMatch.tap()
        XCTAssertTrue(element("event.title").waitForExistence(timeout: 20))
        attachScreenshot("Dibujo al editar")
    }

    /// Con letra grande el dibujo no le quita el espacio al nombre ni se sale de la pantalla.
    func testTheDrawingsMakeRoomForLargeText() {
        for size in ["XL", "AccessibilityXL"] {
            app.terminate()
            app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=drawings",
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
            app.launch()
            for tab in ["Hoy", "Agenda"] {
                openTab(tab)
                let meeting = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Reunión de equipo")).firstMatch
                XCTAssertTrue(meeting.waitForExistence(timeout: 30))
                attachScreenshot("\(tab) con letra \(size)")
                for _ in 0..<2 { app.swipeUp() }
                attachScreenshot("\(tab) más abajo con letra \(size)")
                for row in app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Dentista")).allElementsBoundByIndex where row.isHittable {
                    XCTAssertGreaterThanOrEqual(row.frame.minX, 0)
                    XCTAssertLessThanOrEqual(row.frame.maxX, app.frame.width)
                }
            }
        }
    }

    /// Los botones que salen al deslizar una fila dicen qué hacen con cualquier letra. Con la muy grande, el estilo de las
    /// etiquetas de una lista les quitaba el nombre, también para VoiceOver.
    func testTheButtonsBehindARowSayWhatTheyDo() {
        for size in ["L", "AccessibilityL"] {
            for (day, tab, id, names) in [("three", "Tareas", "task.edit.", ["Editar", "Eliminar"]), ("late", "Hoy", "today.event.", ["Eliminar"]), ("late", "Hoy", "today.event.", ["Completar"])] {
                app.terminate()
                app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=\(day)",
                                       "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
                app.launch()
                openTab(tab)
                let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", id)).firstMatch
                XCTAssertTrue(row.waitForExistence(timeout: 30), app.debugDescription)
                // En un iPhone chico la fila puede quedar detrás de la barra.
                let bar = app.descendants(matching: .any).matching(identifier: "capture.input").firstMatch
                for _ in 0..<4 where row.frame.midY > bar.frame.minY - 60 { slide(from: app.frame.height * 0.45, dx: 0, dy: -140) }
                // Hacia la izquierda se elimina, y hacia la derecha se completa.
                slide(from: row.frame.midY, dx: names == ["Completar"] ? 170 : -170, dy: 0)
                for name in names {
                    XCTAssertTrue(app.buttons[name].firstMatch.waitForExistence(timeout: 10), "\(tab), letra \(size): falta «\(name)»\n" + app.debugDescription)
                }
                attachScreenshot("\(tab) con la fila deslizada, \(names[0]), letra \(size)")
            }
        }
    }

    /// Lo que ya se hizo sale de Hoy sin borrarse: queda en Agenda como completado, vuelve con «Deshacer» o desde su menú.
    func testWhatIsAlreadyDoneLeavesTodayAndStaysInTheAgenda() throws {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=late"]
        app.launch()
        openTab("Hoy")
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'today.event.'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        let bar = app.descendants(matching: .any).matching(identifier: "capture.input").firstMatch
        let id = rows.firstMatch.identifier, row = app.descendants(matching: .any).matching(identifier: id).firstMatch, uuid = String(id.dropFirst("today.event.".count))
        for _ in 0..<4 where row.frame.midY > bar.frame.minY - 60 { slide(from: app.frame.height * 0.45, dx: 0, dy: -140) }
        let button = app.buttons["Completar"].firstMatch, undo = app.descendants(matching: .any).matching(identifier: "today.undo").firstMatch
        func complete() {
            slide(from: row.frame.midY, dx: 170, dy: 0)
            // En un Mac cargado el gesto puede quedar en nada: se repite solo mientras no haya completado.
            if !button.waitForExistence(timeout: 6), row.exists, !undo.exists { slide(from: row.frame.midY, dx: 170, dy: 0) }
            XCTAssertTrue(button.waitForExistence(timeout: 20), app.debugDescription)
            button.tap()
            XCTAssertTrue(undo.waitForExistence(timeout: 20), app.debugDescription)
        }
        complete()
        undo.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 20), "«Deshacer» la devuelve")
        Thread.sleep(forTimeInterval: 0.8)
        complete()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed)
        attachScreenshot("Hoy sin lo que ya se hizo")
        openTab("Agenda")
        let card = app.buttons["event.edit.\(uuid)"].firstMatch, options = app.buttons["event.options.\(uuid)"].firstMatch
        for _ in 0..<5 where !(card.exists && options.isHittable) || options.frame.maxY > bar.frame.minY - 12 { slide(from: app.frame.height * 0.45, dx: 0, dy: -140) }
        XCTAssertTrue(card.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(card.label.contains("Completado"), card.label)
        attachScreenshot("Agenda con lo completado")
        options.tap()
        let back = app.buttons["Volver a pendiente"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 20), app.debugDescription)
        attachScreenshot("Menú de lo completado")
        back.tap()
        let pending = XCTNSPredicateExpectation(predicate: NSPredicate(format: "NOT (label CONTAINS 'Completado')"), object: card)
        XCTAssertEqual(XCTWaiter.wait(for: [pending], timeout: 20), .completed, card.label)
        options.tap()
        XCTAssertTrue(app.buttons["Completar"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        app.buttons["Completar"].firstMatch.tap()
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Completado'"), object: card)
        XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: 20), .completed, card.label)
    }

    /// Son las 00:40 y la fiesta de anoche termina a las 4: sigue en Hoy con lo que le queda, y en Agenda. El aviso de anoche no.
    func testLastNightIsStillOnAfterMidnight() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=overnight"]
        app.launch()
        openTab("Hoy")
        func row(_ words: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'today.event.' AND label CONTAINS %@", words)).firstMatch
        }
        let party = row("Fiesta de fin de año")
        XCTAssertTrue(party.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Quedan 3 h 20 min'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(row("Almuerzo con la Fran").exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Regar las plantas'")).firstMatch.exists, "Es de ayer")
        attachScreenshot("Pasada la medianoche: Hoy")
        let uuid = String(party.identifier.dropFirst("today.event.".count))
        openTab("Agenda")
        XCTAssertTrue(app.buttons["event.edit.\(uuid)"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        attachScreenshot("Pasada la medianoche: Agenda")
        openTab("Hoy")
        XCTAssertTrue(party.waitForExistence(timeout: 20), app.debugDescription)
        attachScreenshot("Pasada la medianoche: de vuelta")
    }

    /// Va en la mitad de un viaje: es de hoy y no está atrasado. El que terminó ayer ya no sale en Hoy, y en Tareas queda aparte.
    func testATripStaysUntilItEnds() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=trip"]
        app.launch()
        openTab("Hoy")
        func shown(_ words: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch }
        let trip = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'today.priority.task.open.' AND label CONTAINS 'Viaje a La Serena'")).firstMatch
        XCTAssertTrue(trip.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(trip.label.contains("En curso"), trip.label)
        XCTAssertTrue(shown("Regar las plantas").exists)
        XCTAssertFalse(shown("Hotel en Valdivia").exists, "Terminó ayer"); XCTAssertFalse(shown("Excursión").exists, "Es de mañana")
        attachScreenshot("En la mitad de un viaje: Hoy")
        openTab("Tareas")
        XCTAssertTrue(app.staticTexts["1 para hoy · 1 atrasada"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(shown("Desde el ").exists, "Dice desde cuándo, y no una fecha en rojo")
        attachScreenshot("En la mitad de un viaje: Tareas")
        for _ in 0..<4 where !shown("Hotel en Valdivia").exists || !shown("Hotel en Valdivia").isHittable { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["Ya pasó"].firstMatch.exists, app.debugDescription)
        attachScreenshot("En la mitad de un viaje: lo que ya pasó")
        openTab("Hoy")
        XCTAssertTrue(trip.waitForExistence(timeout: 20), app.debugDescription)
    }

    /// «Avísame media hora antes que lleve la toalla»: se lee en Hoy y en Agenda, se cambia en la ficha y sigue ahí con otro aviso.
    func testWhatAnAlertRemindsIsSeenAndChanged() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=noted"]
        app.launch()
        openTab("Hoy")
        func shown(_ words: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch }
        XCTAssertTrue(shown("Llevar la toalla").waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(shown("30 minutos antes y a la hora").exists)
        XCTAssertFalse(shown("Aviso configurado").exists)
        attachScreenshot("Avisos con texto: Hoy")
        shown("Llevar la toalla").tap()
        let text = element("event.alertText")
        for _ in 0..<4 where !text.exists || !text.isHittable { scroll(app) }
        XCTAssertTrue(text.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertEqual(text.value as? String, "Llevar la toalla")
        attachScreenshot("Avisos con texto: la ficha")
        text.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        text.typeText(" y agua")
        // En un Mac lento, lo escrito tarda en leerse.
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Llevar la toalla y agua"), object: text)
        XCTAssertEqual(XCTWaiter().wait(for: [typed], timeout: 40), .completed, text.value as? String ?? "sin texto")
        element("event.save").tap()
        XCTAssertTrue(shown("Llevar la toalla y agua").waitForExistence(timeout: 20), app.debugDescription)
        // Con otro aviso, lo que había que recordar pasa a ese.
        shown("Llevar la toalla y agua").tap()
        let alert = element("event.reminder")
        for _ in 0..<4 where !alert.exists || !alert.isHittable { scroll(app) }
        alert.tap()
        let hour = app.buttons["1 hora antes y a la hora"]
        XCTAssertTrue(hour.waitForExistence(timeout: 20), app.debugDescription)
        hour.tap()
        XCTAssertTrue(text.waitForExistence(timeout: 20))
        element("event.save").tap()
        XCTAssertTrue(shown("1 hora antes y a la hora").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(shown("Llevar la toalla y agua").exists, app.debugDescription)
        openTab("Agenda")
        XCTAssertTrue(shown("Llevar la toalla y agua").waitForExistence(timeout: 20), app.debugDescription)
        attachScreenshot("Avisos con texto: Agenda")
    }

    private func slide(from y: CGFloat, dx: CGFloat, dy: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.midX - dx / 2, dy: y))
        start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)), withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    /// Un nombre largo se lee entero, también al lado de uno corto. En una lista, la tarjeta reparte entre sus filas el alto
    /// que le proponen, y a un nombre largo le podía faltar: «Preparar la presentación de hist…».
    func testLongTitlesAreReadWhole() {
        let titles = ["Comprar los pasajes para el viaje de febrero con todos", "Pagar la cuenta de la luz", "Preparar la presentación de historia del martes"]
        for size in ["L", "XXXL", "AccessibilityL"] {
            app.terminate()
            app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=long",
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
            app.launch()
            let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(rawValue: "UICTContentSizeCategory\(size)"))
            func height(_ text: String, _ style: UIFont.TextStyle, _ weight: UIFont.Weight, in width: CGFloat) -> CGFloat {
                let font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: style, compatibleWith: traits).pointSize, weight: weight)
                return (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
                                                       attributes: [.font: font], context: nil).height
            }
            for (tab, id, detail) in [("Hoy", "today.priority.task.open.", UIFont.TextStyle.footnote), ("Tareas", "task.edit.", .footnote)] {
                openTab(tab)
                for title in titles {
                    let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", id, title)).firstMatch
                    for _ in 0..<8 where !row.exists { scroll(app) }
                    XCTAssertTrue(row.waitForExistence(timeout: 20), title)
                    // Lo que dice debajo del nombre, cada cosa en su renglón con letra muy grande.
                    let rest = String(row.label.dropFirst(title.count + 2)), width = row.frame.width
                    let details = rest.isEmpty ? [] : tab == "Tareas" && size.hasPrefix("Accessibility") ? rest.components(separatedBy: ", ") : [rest]
                    let needs = height(title, .body, .medium, in: width) + details.reduce(0) { $0 + 4 + height($1, detail, .regular, in: width) }
                    print("ALTO · \(tab) \(size) · \(title) · \(rest) · mide \(row.frame.height), necesita \(needs)")
                    XCTAssertGreaterThan(row.frame.height, needs - 3, "\(tab), letra \(size): se corta «\(title)» o «\(rest)»")
                }
                attachScreenshot("\(tab) con nombres largos, letra \(size)")
            }
        }
    }

    /// Antes de iOS 26 el sistema no difumina lo que pasa bajo la barra: al deslizar, el
    /// saludo se leía encima de los botones.
    func testTheGreetingNeverShowsThroughTheTopBar() throws {
        if #available(iOS 26.0, *) { throw XCTSkip("Desde iOS 26 lo difumina el sistema.") }
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=activities"]
        app.launch()
        let greeting = element("today.greeting"), bar = app.navigationBars.firstMatch
        XCTAssertTrue(greeting.waitForExistence(timeout: 15))
        XCTAssertGreaterThanOrEqual(greeting.frame.minY, bar.frame.maxY - 2)
        attachScreenshot("Hoy sin deslizar")
        let distance = greeting.frame.midY - bar.frame.midY + 10
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.4)
        Thread.sleep(forTimeInterval: 0.6)
        attachScreenshot("Hoy con el saludo bajo la barra")
        // Entre el botón de Ajustes y el nombre de la app: ahí solo puede verse el fondo.
        let left = app.buttons["today.settings"].frame.maxX + 6
        let area = CGRect(x: left, y: bar.frame.minY + 4, width: app.frame.midX - 52 - left, height: bar.frame.height - 8)
        let contrast = try contrast(in: area)
        print("BARRA · saludo \(greeting.frame) · barra \(bar.frame) · contraste \(contrast)")
        XCTAssertLessThan(contrast, 0.35, "El saludo se lee a través de la barra.")
    }

    /// Diferencia entre lo más claro y lo más oscuro de una zona de la pantalla, de 0 a 1.
    private func contrast(in area: CGRect) throws -> Double {
        let screen = try XCTUnwrap(app.screenshot().image.cgImage)
        let scale = CGFloat(screen.width) / app.frame.width
        let crop = try XCTUnwrap(screen.cropping(to: area.applying(CGAffineTransform(scaleX: scale, y: scale)).integral))
        var pixels = [UInt8](repeating: 0, count: crop.width * crop.height)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: crop.width, height: crop.height, bitsPerComponent: 8, bytesPerRow: crop.width,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
        let sorted = pixels.sorted()
        return Double(sorted[sorted.count * 99 / 100] - sorted[sorted.count / 100]) / 255
    }

    private func createHighPriorityTask(_ title: String) {
        element("task.new").tap()
        let field = element("task.title")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText(title)
        let priority = element("task.priority")
        // Con el teclado abierto, en un iPhone chico `swipeUp` parte sobre las teclas y no mueve nada.
        for _ in 0..<5 where !priority.isHittable { scroll(app) }
        XCTAssertTrue(priority.isHittable)
        priority.tap()
        let high = app.buttons["Alta"].firstMatch
        XCTAssertTrue(high.waitForExistence(timeout: 20))
        high.tap()
        element("task.save").tap()
        let saved = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "task.edit.", title
        )).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 20))
    }

    private var priorityRows: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "today.priority.task.open."))
    }

    private func element(_ id: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch
        if button.exists { return button }
        return app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func openTab(_ title: String) {
        let button = app.tabBars.buttons[title]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        if !button.isSelected { button.tap() }
        XCTAssertTrue(button.isSelected)
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
