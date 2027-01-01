import XCTest

/// Un día sin nada en la agenda, como lo vive una persona: despejado, solo de hoy, con qué avanzar y qué pedir.
/// Lo que contesta el servidor es inventado.
final class QuietDayUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    /// El día que se mira, contado desde hoy. En Año Nuevo y en Navidad Focus no propone nada, a propósito: ahí el día libre de ejemplo
    /// es el siguiente. El 1-01-2027 cinco pruebas esperaban su idea y fallaron por la fecha.
    private var ahead = 0

    private func launch(_ arguments: [String] = [], day: String = "free") {
        let today = Calendar.current.dateComponents([.month, .day], from: Date())
        ahead = day == "free" && [[1, 1], [12, 25]].contains([today.month, today.day]) ? 1 : 0
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--nova-preview-flow", "--nova-preview-delay=0.3", "--home-preview=\(day)", "--home-day=\(ahead)"] + arguments
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
        XCTAssertTrue(element("today.quiet.title").waitForExistence(timeout: 20), app.debugDescription)
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func waitUntilGone(_ element: XCUIElement, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, app.debugDescription, line: line)
    }

    /// Baja hasta que algo quede entero sobre la barra de escribir.
    @discardableResult
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        let bottom = app.textViews["capture.input"].frame.minY - 30
        for _ in 0..<10 where !element.exists || element.frame.maxY > bottom { scroll(app) }
        // Un toque mientras la lista todavía se mueve solo la detiene.
        Thread.sleep(forTimeInterval: 0.8)
        return element
    }

    /// Hoy es hoy: lo de otros días no se nombra.
    private func onlyShowsToday(_ moment: String, line: UInt = #line) {
        var words = ["Mañana", "Dentista", "Cumpleaños de Tomás", "Reunión de equipo", "Tomar la vitamina", "Lo que viene"]
        // Los días de la semana, menos el de hoy: el saludo lleva la fecha.
        let days = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
        let today = Calendar.current.component(.weekday, from: Calendar.current.date(byAdding: .day, value: ahead, to: Date()) ?? Date())
        words += days.enumerated().filter { $0.offset != today - 1 }.map(\.element)
        for word in words {
            XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", word)).firstMatch.exists, "\(moment): \(word)", line: line)
        }
    }

    /// Lo que no tiene fecha queda en Tareas. Deslizándolo hacia la derecha pasa a hoy, y se puede deshacer.
    func testATaskWithoutADateIsPassedToToday() {
        launch()
        let title = "Ordenar las fotos del viaje"
        func isInToday() -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'today.priority.task.open.' AND label CONTAINS %@", title)).firstMatch }
        XCTAssertFalse(isInToday().exists, "Sin fecha no es de hoy")
        openTab("Tareas", in: app)
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'task.edit.' AND label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Sin fecha"].firstMatch.exists, app.debugDescription)
        func slide(_ distance: CGFloat) {
            let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
            start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: distance, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        slide(130)
        let today = app.buttons["Pasar a hoy"].firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons["Concentrarme"].firstMatch.exists)
        Thread.sleep(forTimeInterval: 0.6)
        shot("Una tarea sin fecha, deslizada")
        today.tap()
        let undo = element("tasks.undo")
        XCTAssertTrue(undo.waitForExistence(timeout: 20), app.debugDescription)
        app.buttons["Deshacer"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Sin fecha"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        // El gesto completo hace lo mismo.
        Thread.sleep(forTimeInterval: 0.8)
        slide(app.frame.width * 0.8)
        waitUntilGone(app.staticTexts["Sin fecha"].firstMatch)
        Thread.sleep(forTimeInterval: 0.8)
        shot("La tarea, en Hoy de Tareas")
        openTab("Hoy", in: app)
        XCTAssertTrue(isInToday().waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(app.staticTexts["Atrasada"].firstMatch.exists, "Recién pasó a hoy")
        shot("La tarea, en Hoy")
    }

    func testAnIdeaGoesToTheAgendaAndComesBack() {
        launch()
        XCTAssertEqual(element("today.quiet.title").label, "Hoy tienes la agenda libre")
        let decision = element("today.decision")
        XCTAssertTrue(decision.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(decision.label.contains("Renovar el pasaporte"), decision.label)
        XCTAssertFalse(app.staticTexts["Lo importante"].exists)
        shot("Un día libre")
        element("today.accept").tap()
        waitUntilGone(element("today.quiet.title"))
        XCTAssertTrue(app.staticTexts["Lo próximo"].waitForExistence(timeout: 20))
        shot("La idea, en la agenda")
        // «Deshacer» se va solo a los pocos segundos.
        element("today.undo").tap()
        XCTAssertTrue(element("today.quiet.title").waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(decision.waitForExistence(timeout: 20), "Vuelve a su lugar, con la misma tarjeta")
        XCTAssertEqual(app.buttons.matching(identifier: "today.accept").count, 1, "Una sola vez")
        shot("De vuelta al día libre")
    }

    func testAnotherTimeAndNotNow() {
        launch()
        XCTAssertTrue(element("today.otherTime").waitForExistence(timeout: 20))
        element("today.otherTime").tap()
        XCTAssertTrue(app.navigationBars["Otra hora"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Otra hora para la idea")
        app.buttons["Cancelar"].firstMatch.tap()
        XCTAssertTrue(element("today.dismiss").waitForExistence(timeout: 20))
        element("today.dismiss").tap()
        let next = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Ordenar las fotos'"), object: element("today.decision"))
        XCTAssertEqual(XCTWaiter.wait(for: [next], timeout: 20), .completed, "Ofrece otra cosa: \(app.debugDescription)")
    }

    func testAskingForSomethingToDoBecomesAnErrand() {
        launch()
        // Con algo que decidir, sobre la barra no va nada más: una cosa a la vez.
        let outing = element("nova.starter.outing"), dismiss = element("today.dismiss")
        XCTAssertTrue(dismiss.waitForExistence(timeout: 20))
        XCTAssertFalse(outing.exists)
        for _ in 0..<6 where dismiss.waitForExistence(timeout: 3) { dismiss.tap(); Thread.sleep(forTimeInterval: 0.8) }
        // «Deshacer» ocupa ese lugar unos segundos. Las ideas van sobre la barra: se ven sin bajar.
        XCTAssertTrue(outing.waitForExistence(timeout: 40), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        outing.tap()
        let sentence = element("errand.sentence")
        XCTAssertTrue(sentence.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(sentence.label.contains("en Valparaíso"), sentence.label)
        XCTAssertTrue(sentence.label.hasPrefix("Búscame algo que hacer hoy") || sentence.label.hasPrefix("Búscame algo que hacer esta noche"), sentence.label)
        XCTAssertEqual(element("errand.ask").label, "¿Con quién?", "Cuándo y dónde ya se sabe")
        XCTAssertEqual(app.keyboards.count, 0)
        let send = app.buttons["errand.send"]
        XCTAssertTrue(send.isEnabled, "Con eso ya se puede encargar")
        shot("El encargo, listo para mandar")
        send.tap()
        let accept = app.buttons["Aceptar y continuar"]
        if accept.waitForExistence(timeout: 2) { accept.tap() }
        XCTAssertTrue(element("errand.title").waitForExistence(timeout: 20), "Se ve dónde quedó: \(app.debugDescription)")
        shot("El encargo, en la pestaña Focus")
    }

    /// Con la semana llena, Hoy sigue siendo hoy. Lo de mañana está en su día, en Agenda.
    func testNothingOfAnotherDayIsShown() {
        launch()
        XCTAssertTrue(element("today.decision").waitForExistence(timeout: 20))
        onlyShowsToday("Un día libre")
        scroll(app)
        onlyShowsToday("Un día libre, más abajo")
        openTab("Agenda", in: app)
        openDay(ahead + 1, in: app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'event.edit.' AND label CONTAINS 'Dentista'")).firstMatch
            .waitForExistence(timeout: 20), app.debugDescription)
        shot("Lo de mañana, en Agenda")
        // En la noche, el botón más largo es para mañana: se decide en la pestaña Focus.
        app.terminate()
        launch(day: "habit")
        for id in ["today.proposal.line", "today.decision"] { XCTAssertFalse(element(id).waitForExistence(timeout: 2), id) }
        shot("En la noche, con una propuesta para mañana")
    }

    /// Un feriado o un retiro del calendario del iPhone no ocupa horas: va en una línea, en su día.
    func testWhatLastsAllDayIsSeenInItsDay() {
        launch(["--calendar-preview", "--all-day-today"], day: "empty")
        let holiday = element("today.allDay")
        XCTAssertTrue(holiday.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertEqual(holiday.label, "Todo el día: Feriado")
        XCTAssertEqual(element("today.quiet.title").label, "Hoy no tienes nada con hora")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Retiro de equipo'")).firstMatch.exists, "Es de mañana")
        shot("Hoy, un feriado")
        holiday.tap()
        let there = element("agenda.allDay")
        XCTAssertTrue(there.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Nada con hora"].waitForExistence(timeout: 20), app.debugDescription)
        // En un iPhone chico hay que bajar un poco.
        if app.windows.firstMatch.frame.height > 800 {
            let isWhole = NSPredicate { _, _ in self.app.buttons["Nuevo evento"].firstMatch.frame.maxY <= self.element("capture.input").frame.minY }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: isWhole, object: nil)], timeout: 15), .completed, "El botón queda detrás de la barra")
        }
        shot("Agenda, un feriado")
        openDay(1, in: app)
        XCTAssertTrue(app.staticTexts["Todo el día: Retiro de equipo"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        shot("Agenda, un retiro y tres reuniones")
    }

    /// El iPhone no cierra Focus en la noche, lo deja en pausa. Al volver en la mañana, todo parte en hoy.
    func testComingBackAnotherDayEverythingStartsToday() {
        let calendar = Calendar.current, start = calendar.startOfDay(for: Date())
        func day(_ days: Int) -> XCUIElement { element("agenda.day.\(Int(calendar.date(byAdding: .day, value: days, to: start)!.timeIntervalSince1970))") }
        func isShown(_ day: XCUIElement) -> Bool {
            let shown = NSPredicate { _, _ in day.exists && day.isSelected && self.app.windows.firstMatch.frame.contains(day.frame) }
            return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shown, object: nil)], timeout: 15) == .completed || shown.evaluate(with: nil)
        }
        func sleepAndWakeUp() {
            XCUIDevice.shared.press(.home)
            XCTAssertTrue(app.wait(for: .runningBackground, timeout: 20) || app.state == .runningBackgroundSuspended)
            app.activate()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        }
        /// El número del día que dice Hoy, bajo el saludo.
        func homeSays(_ days: Int) -> Bool {
            let number = String(calendar.component(.day, from: calendar.date(byAdding: .day, value: days, to: start)!))
            let said = NSPredicate { _, _ in self.element("today.date").exists && self.element("today.date").label.filter(\.isNumber) == number }
            return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: said, object: nil)], timeout: 15) == .completed || said.evaluate(with: nil)
        }
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=three", "--since-yesterday"]
        app.launch()
        XCTAssertTrue(homeSays(-1), "Anoche, hoy era ayer")
        openTab("Tareas", in: app)
        XCTAssertTrue(app.staticTexts["Próximamente"].waitForExistence(timeout: 20), app.debugDescription)
        shot("Tareas, anoche")
        openTab("Agenda", in: app)
        XCTAssertTrue(isShown(day(-1)), "Anoche, hoy era ayer")
        shot("Agenda, anoche")
        sleepAndWakeUp()
        XCTAssertTrue(isShown(day(0)), "La agenda sigue en el día de ayer")
        shot("Agenda, en la mañana")
        openTab("Tareas", in: app)
        XCTAssertTrue(app.staticTexts["3 para hoy"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(app.staticTexts["Próximamente"].exists)
        shot("Tareas, en la mañana")
        openTab("Hoy", in: app)
        XCTAssertTrue(homeSays(0), "Hoy sigue diciendo ayer")

        // La conversación: lo de ayer deja de estar bajo «Hoy», y el saludo del día nuevo queda a la vista.
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--hilante-preview=yesterday", "--since-yesterday", "--nova-preview-flow"]
        app.launch()
        openConversation(in: app)
        XCTAssertTrue(app.staticTexts["Este es el último mensaje."].waitForExistence(timeout: 20))
        func endsWith(_ days: [String]) -> Bool {
            let said = NSPredicate { _, _ in self.app.staticTexts.matching(identifier: "nova.day").allElementsBoundByIndex.map(\.label).suffix(days.count).elementsEqual(days) }
            return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: said, object: nil)], timeout: 15) == .completed || said.evaluate(with: nil)
        }
        XCTAssertTrue(endsWith(["Hoy"]), "Anoche, lo último era de hoy")
        sleepAndWakeUp()
        XCTAssertTrue(endsWith(["Ayer", "Hoy"]), "Lo de anoche sigue bajo «Hoy»")
        let greeting = app.staticTexts["¿En qué te ayudo?"], field = element("nova.input")
        let isSeen = NSPredicate { _, _ in greeting.exists && field.exists && greeting.frame.maxY < field.frame.minY - 60 }
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: isSeen, object: nil)], timeout: 15) == .completed || isSeen.evaluate(with: nil),
                      "El saludo quedó tapado por la barra: \(greeting.frame) \(field.frame)")
        shot("Conversación, en la mañana")

        // Quien subió a leer lo de antes vuelve a donde estaba.
        app.terminate()
        app.launch()
        openConversation(in: app)
        let newest = app.staticTexts["Este es el último mensaje."]
        XCTAssertTrue(newest.waitForExistence(timeout: 20))
        app.swipeDown(velocity: .fast)
        let isBelow = NSPredicate { _, _ in newest.exists && field.exists && newest.frame.minY > field.frame.maxY }
        func staysBelow() -> Bool {
            XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: isBelow, object: nil)], timeout: 15) == .completed || isBelow.evaluate(with: nil)
        }
        XCTAssertTrue(staysBelow(), "No subió: \(newest.frame) \(field.frame)")
        sleepAndWakeUp()
        XCTAssertTrue(endsWith(["Ayer", "Hoy"]), "Lo de anoche sigue bajo «Hoy»")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(staysBelow(), "La conversación bajó sola: \(newest.frame) \(field.frame)")
        shot("Conversación, leyendo lo de antes")
    }

    /// Desde el margen y sobre la barra: en un iPhone chico con letra grande, `swipeUp()` partía encima de ella.
    private func goDown() {
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.58))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.18)))
        Thread.sleep(forTimeInterval: 1)
    }

    /// La fila del título deja de existir cuando queda lejos.
    private func isAway(_ title: XCUIElement, from place: CGFloat) -> Bool { !title.exists || title.frame.minY < place - 60 }

    private func rests(_ title: XCUIElement, at place: CGFloat) -> Bool {
        let there = NSPredicate { _, _ in title.exists && abs(title.frame.minY - place) < 2 }
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: there, object: nil)], timeout: 15) == .completed || there.evaluate(with: nil)
    }

    /// Quien bajó en la noche encuentra cada pestaña desde arriba en la mañana. Al volver el mismo día, como la dejó.
    func testANewDayStartsOnTop() {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--desk-preview", "--home-preview=three", "--since-yesterday",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        let tabs = [("Hoy", "today.greeting"), ("Tareas", "page.title"), ("Agenda", "page.title"), ("Focus", "desk.title")]
        var places: [String: CGFloat] = [:]
        func open(_ tab: String) -> XCUIElement {
            // Tocar la pestaña que ya está abierta la lleva arriba: eso no es lo que se prueba.
            if !app.tabBars.buttons[tab].isSelected { app.tabBars.buttons[tab].tap() }
            let title = element(tabs.first { $0.0 == tab }?.1 ?? "")
            Thread.sleep(forTimeInterval: 1)
            return title
        }
        func sleepAndWakeUp() {
            XCUIDevice.shared.press(.home)
            XCTAssertTrue(app.wait(for: .runningBackground, timeout: 20) || app.state == .runningBackgroundSuspended)
            app.activate()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        }
        for (tab, _) in tabs {
            let title = open(tab)
            XCTAssertTrue(title.waitForExistence(timeout: 20), app.debugDescription)
            places[tab] = title.frame.minY
            goDown()
            XCTAssertTrue(isAway(title, from: places[tab]!), "\(tab) no bajó")
        }
        sleepAndWakeUp()
        for (tab, _) in tabs.reversed() {
            let title = open(tab)
            XCTAssertTrue(rests(title, at: places[tab]!), "\(tab) sigue donde quedó anoche: \(title.exists ? title.frame.minY : -1), no \(places[tab]!)")
            shot("\(tab), en la mañana, desde arriba")
        }
        // El mismo día no se mueve.
        let greeting = open("Hoy")
        goDown()
        sleepAndWakeUp()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(isAway(greeting, from: places["Hoy"]!), "Hoy subió solo el mismo día")
    }

    /// Un plan que quedó por revisar en la noche dice, en la mañana, los días que son: lo de «Mañana» ya es de hoy.
    func testAPlanLeftOvernightSaysTheDayItIs() {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--nova-preview-flow", "--home-preview=activities", "--hilante-preview=plan", "--since-yesterday"]
        app.launch()
        openConversation(in: app)
        let plan = element("nova.proposal")
        XCTAssertTrue(plan.waitForExistence(timeout: 20), app.debugDescription)
        func meeting(_ day: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", ", Reunión de equipo, Antes: \(day) a las 10:30")).firstMatch
        }
        XCTAssertTrue(plan.staticTexts["Mañana"].exists, app.debugDescription)
        XCTAssertTrue(meeting("mañana").exists, app.debugDescription)
        XCTAssertFalse(plan.staticTexts["Hoy"].exists)
        shot("Plan, anoche")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 20) || app.state == .runningBackgroundSuspended)
        app.activate()
        XCTAssertTrue(plan.staticTexts["Hoy"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(meeting("hoy").exists, app.debugDescription)
        XCTAssertFalse(meeting("mañana").exists)
        shot("Plan, en la mañana")
        app.buttons["nova.confirm"].tap()
        XCTAssertTrue(app.staticTexts["Guardados en Focus"].waitForExistence(timeout: 20), app.debugDescription)
    }

    /// «Agenda ›» lleva a hoy aunque la agenda haya quedado lejos: en otro día, en otro mes o en los ratos libres.
    func testTheAgendaLinkAlwaysLandsOnToday() {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=activities"]
        app.launch()
        let link = app.buttons["Ver agenda"], mode = element("agenda.mode")
        let today = element("agenda.day.\(Int(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970))")
        func landsOnToday(_ moment: String, line: UInt = #line) {
            openTab("Hoy", in: app, line: line)
            XCTAssertTrue(link.waitForExistence(timeout: 20), app.debugDescription, line: line)
            link.tap()
            let arrived = NSPredicate { _, _ in today.exists && today.isSelected && self.app.windows.firstMatch.frame.contains(today.frame) }
            let wait = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: arrived, object: nil)], timeout: 12)
            shot(moment)
            XCTAssertTrue(wait == .completed || arrived.evaluate(with: nil), "\(moment): hoy quedó en \(today.exists ? today.frame : .zero)", line: line)
        }
        openTab("Agenda", in: app)
        openDay(11, in: app)
        landsOnToday("Desde un día lejano")
        mode.buttons["Mes"].tap()
        XCTAssertTrue(element("agenda.nextMonth").waitForExistence(timeout: 20))
        element("agenda.nextMonth").tap()
        landsOnToday("Desde otro mes")
        openDay(11, in: app)
        mode.buttons["Libre"].tap()
        XCTAssertTrue(element("agenda.free.summary").waitForExistence(timeout: 20))
        landsOnToday("Desde los ratos libres")
    }

    /// Quien bajó en Agenda y se fue la encuentra desde arriba al volver, en Semana y en Mes. Tareas queda como la dejó.
    func testComingBackToAgendaStartsOnTop() {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=three",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        let title = element("page.title")
        openTab("Agenda", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 20), app.debugDescription)
        Thread.sleep(forTimeInterval: 1)
        let place = title.frame.minY
        func comesBack(from other: String, _ moment: String, line: UInt = #line) {
            goDown()
            XCTAssertTrue(isAway(title, from: place), "\(moment): no bajó", line: line)
            openTab(other, in: app)
            openTab("Agenda", in: app)
            let isOnTop = rests(title, at: place)
            shot(moment)
            XCTAssertTrue(isOnTop, "\(moment): el título quedó en \(title.exists ? title.frame.minY : -1), no en \(place)", line: line)
        }
        comesBack(from: "Hoy", "Agenda, de vuelta de Hoy")
        comesBack(from: "Focus", "Agenda, de vuelta de Focus")
        element("agenda.mode").buttons["Mes"].tap()
        XCTAssertTrue(element("agenda.monthTitle").waitForExistence(timeout: 20))
        comesBack(from: "Tareas", "Agenda en Mes, de vuelta de Tareas")
        XCTAssertTrue(element("agenda.monthTitle").exists, "Sigue en Mes")
        // Tocar la pestaña abierta también la sube.
        goDown()
        app.tabBars.buttons["Agenda"].tap()
        XCTAssertTrue(rests(title, at: place), "Tocar Agenda: el título quedó en \(title.exists ? title.frame.minY : -1)")
        openTab("Tareas", in: app)
        let tasks = element("page.title")
        Thread.sleep(forTimeInterval: 1)
        let top = tasks.frame.minY
        goDown()
        XCTAssertTrue(isAway(tasks, from: top), "Tareas no bajó")
        openTab("Agenda", in: app)
        openTab("Tareas", in: app)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(isAway(tasks, from: top), "Tareas subió sola")
    }

    /// Al cambiar de pestaña y volver, Agenda está en hoy: en otro día, en otro mes, y también al tocar la pestaña estando ahí.
    func testComingBackToAgendaIsAlwaysToday() {
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=activities"]
        app.launch()
        let calendar = Calendar.current, start = calendar.startOfDay(for: Date()), mode = element("agenda.mode")
        func day(_ days: Int) -> XCUIElement { element("agenda.day.\(Int(calendar.date(byAdding: .day, value: days, to: start)!.timeIntervalSince1970))") }
        func isToday(_ moment: String, line: UInt = #line) {
            let today = day(0)
            let arrived = NSPredicate { _, _ in today.exists && today.isSelected && self.app.windows.firstMatch.frame.contains(today.frame) }
            let wait = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: arrived, object: nil)], timeout: 12)
            shot(moment)
            XCTAssertTrue(wait == .completed || arrived.evaluate(with: nil), "\(moment): hoy quedó en \(today.exists ? today.frame : .zero)", line: line)
        }
        openTab("Agenda", in: app)
        for (days, other) in [(3, "Hoy"), (11, "Tareas"), (4, "Focus")] {
            openDay(days, in: app)
            XCTAssertTrue(day(days).isSelected)
            openTab(other, in: app)
            openTab("Agenda", in: app)
            isToday("De \(other) a Agenda")
        }
        // Tocar la pestaña abierta, desde el final de la tira.
        openDay(11, in: app)
        app.tabBars.buttons["Agenda"].tap()
        isToday("Tocar Agenda estando ahí")
        // Otro mes: vuelve al de hoy, y sigue en «Mes».
        mode.buttons["Mes"].tap()
        let next = element("agenda.nextMonth"), title = element("agenda.monthTitle")
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        let month = title.label
        next.tap()
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", month), object: title)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 12), .completed)
        openTab("Hoy", in: app)
        openTab("Agenda", in: app)
        let back = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", month), object: title)
        XCTAssertEqual(XCTWaiter.wait(for: [back], timeout: 12), .completed, title.label)
        shot("Otro mes, de vuelta")
    }

    func testItReadsWellInDarkAndWithLargeText() {
        for (name, arguments) in [("oscuro", ["--appearance=dark"]), ("letra grande", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])] {
            app.terminate()
            launch(arguments)
            shot("Un día libre, \(name)")
            reveal(element("today.dismiss"))
            shot("Más abajo, \(name)")
        }
    }

    /// Lo de hoy ya pasó: un título, el camino del sol y qué pedir. Nada más.
    /// Con la letra grande, «Agendar» se partía en «Agen-dar» para caber al lado de los otros dos.
    func testTheButtonsReadWholeWithEveryLetterSize() {
        for size in ["L", "XL", "XXL", "XXXL", "AccessibilityM"] {
            launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory" + size])
            reveal(element("today.dismiss"))
            shot("Botones \(size)")
            let card = app.windows.firstMatch.frame.insetBy(dx: 16, dy: 0), all = ["today.accept", "today.otherTime", "today.dismiss"].map { app.buttons[$0].frame }
            for button in all {
                XCTAssertGreaterThanOrEqual(button.height, 43.9, size)
                // Dos líneas de esta letra miden más de setenta puntos.
                XCTAssertLessThan(button.height, size == "AccessibilityM" ? 90 : 70, size)
                XCTAssertTrue(card.minX <= button.minX && button.maxX <= card.maxX, "\(size): \(button)")
            }
            // En una fila o uno debajo del otro, nunca encima.
            XCTAssertFalse(all[0].insetBy(dx: 1, dy: 1).intersects(all[1]) || all[1].insetBy(dx: 1, dy: 1).intersects(all[2]), "\(size): \(all)")
            app.terminate()
        }
    }

    func testADayThatIsOverStaysClear() {
        launch(day: "over")
        XCTAssertEqual(element("today.quiet.title").label, "Ya no te queda nada hoy")
        XCTAssertFalse(element("today.quiet.detail").exists)
        onlyShowsToday("El día terminó")
        for title in ["Puedes pedirme", "Crear tarea", "Crear evento"] {
            XCTAssertFalse(app.descendants(matching: .any)[title].firstMatch.exists, title)
        }
        let ask = element("nova.starter.outing"), input = app.textViews["capture.input"]
        XCTAssertTrue(ask.isHittable)
        shot("Ya pasó todo")
        // Al escribir, las ideas dejan su lugar; sin nada escrito, vuelven.
        // Escribir y borrar una letra saca el teclado a la pantalla aunque el simulador use el del Mac.
        openKeyboard(in: input); input.typeText("a" + XCUIKeyboardKey.delete.rawValue)
        waitUntilGone(ask)
        shot("Escribiendo")
        // El teclado baja con el dedo: hay que llegar hasta él, que en un iPhone grande queda lejos del centro.
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)), withVelocity: .default, thenHoldForDuration: 0.1)
        XCTAssertTrue(ask.waitForExistence(timeout: 20), app.debugDescription)
        element("nova.starter.day").tap()
        waitUntilGone(ask)
        shot("Planear mi día, pedido")
    }

    /// Con algo importante y la agenda libre, cada tarea se ve una sola vez.
    func testWhatIsImportantIsNotRepeatedBelow() {
        launch(day: "one")
        XCTAssertTrue(app.staticTexts["Lo importante"].waitForExistence(timeout: 20))
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cerrar la propuesta'"))
        XCTAssertEqual(row.count, 1, app.debugDescription)
        // En iOS 17 el texto de un botón también se cuenta aparte: repetido sería el que está en otro lugar.
        let texts = app.staticTexts.matching(NSPredicate(format: "label == 'Cerrar la propuesta'")).allElementsBoundByIndex
        XCTAssertTrue(texts.allSatisfy { row.firstMatch.frame.contains($0.frame) }, app.debugDescription)
        XCTAssertFalse(element("today.decision").exists)
        XCTAssertTrue(element("nova.starter.outing").exists)
        shot("Libre, con algo importante")
    }

    /// Lo que queda libre lo llena el camino del sol, también con un cumpleaños arriba: sin él quedaba un hueco en blanco.
    func testTheSunFillsWhatIsLeft() {
        for (name, arguments) in [("Libre, sin nada", []), ("Libre, con un cumpleaños", ["--birthday-preview=0"])] {
            app.terminate()
            launch(arguments, day: "empty")
            XCTAssertTrue(element("nova.starter.outing").waitForExistence(timeout: 20), app.debugDescription)
            XCTAssertEqual(element("today.birthday").exists, !arguments.isEmpty)
            let top = element("today.quiet.detail").frame.maxY + 6, bottom = element("nova.starter.outing").frame.minY - 6
            // En un iPhone chico, la tarjeta del cumpleaños no deja lugar.
            if bottom - top >= 160 {
                let drawn = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.darkest(from: top, to: bottom) < 0.6 }, object: nil)
                XCTAssertEqual(XCTWaiter.wait(for: [drawn], timeout: 10), .completed, "\(name): en blanco de \(top) a \(bottom)")
            }
            shot(name)
        }
    }

    /// Al ir a otra pestaña y volver, el camino se borraba y Hoy quedaba en blanco: nada se había movido, y nadie medía otra vez.
    func testTheSunIsStillThereAfterGoingAndComingBack() throws {
        launch(day: "empty")
        XCTAssertTrue(element("nova.starter.outing").waitForExistence(timeout: 20), app.debugDescription)
        let top = element("today.quiet.detail").frame.maxY + 6, bottom = element("nova.starter.outing").frame.minY - 6
        try XCTSkipIf(bottom - top < 160, "En este iPhone no cabe")
        func isDrawn(_ moment: String, line: UInt = #line) {
            // Un poco después: tampoco puede aparecer y borrarse al rato.
            Thread.sleep(forTimeInterval: 1.6)
            shot(moment)
            XCTAssertLessThan(darkest(from: top, to: bottom), 0.6, "\(moment): en blanco de \(top) a \(bottom)", line: line)
        }
        isDrawn("Al abrir")
        for tab in ["Tareas", "Agenda", "Focus"] {
            openTab(tab, in: app)
            openTab("Hoy", in: app)
            isDrawn("De vuelta de \(tab)")
        }
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        app.activate()
        isDrawn("De vuelta de otra app")
        openSettings("settings.look", in: app)
        backToSettings(in: app)
        app.buttons["settings.close"].tap()
        XCTAssertTrue(element("nova.starter.outing").waitForExistence(timeout: 20))
        isDrawn("De vuelta de Ajustes")
        // Escribir lo esconde; al cerrar el teclado, vuelve.
        app.textViews["capture.input"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20))
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.98)))
        waitUntilGone(app.keyboards.firstMatch)
        XCTAssertTrue(element("nova.starter.outing").waitForExistence(timeout: 20))
        isDrawn("De vuelta de escribir")
    }

    /// El tono más oscuro de una franja de la pantalla, de 0 (negro) a 1 (blanco). El sol es lo único oscuro del camino.
    private func darkest(from top: CGFloat, to bottom: CGFloat) -> Double {
        let picture = XCUIScreen.main.screenshot().image, scale = picture.scale
        guard let image = picture.cgImage?.cropping(to: CGRect(x: 0, y: top * scale, width: picture.size.width * scale, height: (bottom - top) * scale)) else { return 1 }
        var pixels = [UInt8](repeating: 255, count: image.width * image.height)
        CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?
            .draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Double(pixels.min() ?? 255) / 255
    }

    func testAnEmptyWeekInvitesToTellIt() {
        launch(day: "quiet")
        XCTAssertEqual(element("today.quiet.detail").label, "Cuéntame qué tienes que hacer y lo ordeno contigo.")
        XCTAssertTrue(element("nova.starter.outing").exists)
        shot("Una semana en blanco")
    }
}
