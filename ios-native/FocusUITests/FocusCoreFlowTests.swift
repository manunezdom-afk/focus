import XCTest

/// Al fallar guarda lo que se veía en el iPhone: en GitHub, donde corren iOS 17 y 18,
/// es la única forma de saber qué pasó.
class FocusUITestCase: XCTestCase {
    private static var isWarm = false

    /// El primer toque después de encender el simulador se pierde a veces: él mismo cambia de pantalla táctil a la mitad y
    /// cancela el dedo («digitizer did disappear» en su registro). Se gasta aquí, antes de abrir Focus.
    override class func setUp() {
        super.setUp()
        guard !isWarm else { return }
        isWarm = true
        XCUIApplication(bundleIdentifier: "com.apple.springboard").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// Una pestaña, desde la barra de abajo. Con el Mac muy cargado el simulador a veces cancela el dedo a la mitad y la
    /// app recibe un toque cancelado: se comprueba que quedó elegida antes de seguir. Solo se repite la navegación,
    /// nunca algo que cambie datos. Si otro botón «no hace nada» en una prueba, se confirma en el registro del
    /// simulador: `backboardd` dice «didn't see a previous touch down» en ese toque.
    func openTab(_ title: String, in app: XCUIApplication, line: UInt = #line) {
        let button = app.tabBars.buttons[title]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "Falta la pestaña \(title)", line: line)
        for _ in 0..<4 {
            button.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: button)
            // En un Mac lento, una sola mirada tarda más que la espera.
            if XCTWaiter.wait(for: [selected], timeout: 4) == .completed || button.isSelected { return }
        }
        XCTFail("No se abrió la pestaña \(title)", line: line)
    }

    /// Abre el teclado en un campo, para escribir enseguida. En un Mac muy lento ese toque también se pierde (GitHub, iOS 27.2): se repite
    /// solo si el campo no quedó elegido.
    func openKeyboard(in field: XCUIElement) {
        for _ in 0..<3 {
            field.tap()
            let chosen = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in field.value(forKey: "hasKeyboardFocus") as? Bool == true }, object: nil)
            if XCTWaiter.wait(for: [chosen], timeout: 6) == .completed { return }
        }
    }

    override func record(_ issue: XCTIssue) {
        var issue = issue
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "Al fallar"; picture.lifetime = .keepAlways
        issue.add(picture)
        super.record(issue)
    }

    /// Desliza solo dentro del contenido. En un iPhone SE `app.swipeUp()` parte sobre la barra de escribir, y ahí no se
    /// mueve nada. Se detiene antes de soltar: un toque mientras la lista todavía corre solo la frena.
    func scroll(_ app: XCUIApplication, down: Bool = true) {
        let window = app.windows.firstMatch
        func at(_ y: Double) -> XCUICoordinate { window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)) }
        at(down ? 0.52 : 0.24).press(forDuration: 0.05, thenDragTo: at(down ? 0.24 : 0.52), withVelocity: .default, thenHoldForDuration: 0.1)
    }

    /// La portada de la pestaña Focus se ve entera, sin bajar. En un iPhone chico hay que bajar un poco; uno de 852 puntos tiene 19
    /// menos de lugar que el de 874.
    func assertTheDeskFits(in app: XCUIApplication, line: UInt = #line) {
        let height = app.windows.firstMatch.frame.height, last = app.buttons["desk.door.topics"].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 20), line: line)
        guard height > 800 else { return }
        XCTAssertLessThanOrEqual(last.frame.maxY + min(max(height - 852, 0), 19), app.buttons["desk.conversation"].frame.minY, "La portada no cabe en la pantalla", line: line)
    }

    /// El interruptor mismo, no el medio de su fila. Hasta iOS 18 el de Focus es propio y el de adentro no tiene posición:
    /// se toca donde se ve.
    func tapSwitch(_ toggle: XCUIElement) {
        let knob = toggle.switches.firstMatch
        if knob.exists, !knob.frame.isEmpty { return knob.tap() }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -26, dy: 0)).tap()
    }

    /// En la semana de Agenda, el día que está a tantos de hoy.
    func openDay(_ days: Int, in app: XCUIApplication, line: UInt = #line) {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: Date()))!)
        let button = app.descendants(matching: .any).matching(identifier: "agenda.day.\(Int(day.timeIntervalSince1970))").firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), app.debugDescription, line: line)
        let width = app.windows.firstMatch.frame.width
        // La tira muestra una semana y iOS 17 no la corre solo para llegar a un día que quedó afuera, a un lado o al otro.
        for _ in 0..<6 {
            let frame = button.frame, isBefore = frame.minX < 0
            guard isBefore || frame.maxX > width else { break }
            // Solo lo que falta para dejarlo al medio, y sin impulso: un tirón largo lo sacaba por el otro lado, una y otra vez.
            let missing = min(max(width / 2 - frame.midX, 100 - width), width - 100)
            let edge = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: isBefore ? 40 : width - 40, dy: frame.midY))
            edge.press(forDuration: 0.05, thenDragTo: edge.withOffset(CGVector(dx: missing, dy: 0)), withVelocity: .default, thenHoldForDuration: 0.2)
            Thread.sleep(forTimeInterval: 0.6)
        }
        button.tap()
    }

    /// Abre Ajustes desde Hoy y entra a una de sus partes; sin nombre, se queda en la primera página.
    func openSettings(_ page: String? = nil, in app: XCUIApplication, line: UInt = #line) {
        let gear = app.buttons["today.settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 30), "Falta el engranaje", line: line)
        gear.tap()
        if !app.buttons["settings.close"].waitForExistence(timeout: 8), gear.isHittable {
            NSLog("BARRA toque perdido en today.settings")
            gear.tap()
        }
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 20), "No se abrió Ajustes", line: line)
        guard let page else { return }
        openRow(page, in: app, line: line)
        // Recién encendido, el simulador a veces pierde un toque, y la prueba seguía buscando en la página equivocada.
        let close = app.buttons["settings.close"], row = app.buttons[page]
        var waits = 0
        while waits < 16, close.exists { waits += 1; Thread.sleep(forTimeInterval: 0.25) }
        if waits == 16, close.exists, row.isHittable {
            NSLog("BARRA toque perdido en %@", page)
            row.tap()
        }
    }

    /// Toca una fila de Ajustes, a la vista entera y quieta: con la lista en movimiento un toque solo la detiene.
    func openRow(_ id: String, in app: XCUIApplication, line: UInt = #line) {
        settled(id, in: app, line: line).tap()
    }

    @discardableResult
    func settled(_ id: String, in app: XCUIApplication, line: UInt = #line) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch, any = app.descendants(matching: .any).matching(identifier: id).firstMatch
        var row: XCUIElement { button.exists ? button : any }
        _ = any.waitForExistence(timeout: 3)
        let top = app.navigationBars.firstMatch.exists ? app.navigationBars.firstMatch.frame.maxY : 0, bottom = app.frame.maxY - 34
        for _ in 0..<16 {
            guard let frame = try? row.snapshot().frame else { scroll(app); continue }
            if frame.minY >= top - 2, frame.maxY <= bottom { break }
            scroll(app, down: frame.maxY > bottom)
        }
        XCTAssertTrue(row.exists, "Falta \(id)\n" + app.debugDescription, line: line)
        var last = row.frame
        for _ in 1...20 { Thread.sleep(forTimeInterval: 0.25); if row.frame == last { break }; last = row.frame }
        return row
    }

    /// Vuelve a la primera página de Ajustes.
    func backToSettings(in app: XCUIApplication, line: UInt = #line) {
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 20), "No volvió a Ajustes", line: line)
    }

    /// Lo que Focus ofrece o cuenta en Hoy parte cerrado en una línea: la abre y espera a que se vea lo de adentro.
    @discardableResult
    func openLine(_ id: String, in app: XCUIApplication, line: UInt = #line) -> XCUIElement {
        let heading = app.buttons["\(id).line"]
        // Con la letra más grande puede estar más abajo de lo que la lista alcanzó a dibujar: no existe hasta que se baja.
        if !heading.waitForExistence(timeout: 12) { for _ in 0..<10 where !heading.exists { scroll(app); Thread.sleep(forTimeInterval: 0.5) } }
        XCTAssertTrue(heading.waitForExistence(timeout: 8), "Falta \(id)\n" + app.debugDescription, line: line)
        // En un iPhone chico puede quedar detrás de la barra de escribir.
        for _ in 0..<6 where heading.exists && heading.frame.maxY > app.textViews["capture.input"].frame.minY - 20 { scroll(app); Thread.sleep(forTimeInterval: 0.5) }
        for _ in 0..<3 where heading.value as? String != "Abierto" {
            heading.tap()
            _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'Abierto'"), object: heading)], timeout: 8)
        }
        XCTAssertEqual(heading.value as? String, "Abierto", id, line: line)
        // Un toque mientras la lista todavía se mueve solo la detiene.
        Thread.sleep(forTimeInterval: 0.6)
        return heading
    }

    /// Desde la portada de Focus, la página de una de las cosas que lleva: «errands», «findings», «birthdays», «goals» o «topics».
    func openDoor(_ page: String, titled title: String, in app: XCUIApplication, line: UInt = #line) {
        let door = app.buttons["desk.door.\(page)"]
        XCTAssertTrue(door.waitForExistence(timeout: 20), "Falta \(page)\n" + app.debugDescription, line: line)
        for _ in 0..<8 where door.frame.maxY > app.textViews["nova.input"].frame.minY - 60 { scroll(app) }
        Thread.sleep(forTimeInterval: 0.6)
        // Con la letra muy grande es más alta que lo que se deslizó y su medio puede quedar bajo la barra de arriba: se toca lo que se ve.
        let top = max(door.frame.minY, 120), bottom = min(door.frame.maxY, app.textViews["nova.input"].frame.minY - 60)
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: door.frame.midX, dy: (top + bottom) / 2)).tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 20), app.debugDescription, line: line)
        // La portada sigue a la vista mientras la página entra.
        Thread.sleep(forTimeInterval: 0.6)
    }

    /// La pestaña Focus pregunta de a una cosa: pasa a la siguiente hasta ver esa.
    func showCard(_ id: String, in app: XCUIApplication, line: UInt = #line) {
        let card = app.descendants(matching: .any).matching(identifier: id).firstMatch, next = app.buttons["desk.next"]
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "desk.title").firstMatch.waitForExistence(timeout: 20), line: line)
        for _ in 0..<6 where !card.waitForExistence(timeout: 3) && next.exists { next.tap() }
        XCTAssertTrue(card.exists, "Falta \(id)\n" + app.debugDescription, line: line)
        Thread.sleep(forTimeInterval: 0.6)
    }

    /// Vuelve de una de esas páginas a la portada.
    func backToDesk(in app: XCUIApplication, line: UInt = #line) {
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "desk.title").firstMatch.waitForExistence(timeout: 20), "No volvió a la portada", line: line)
        Thread.sleep(forTimeInterval: 0.6)
    }

    /// Pasa las páginas de las novedades hasta que aparece algo.
    func turnNews(to id: String, in app: XCUIApplication, line: UInt = #line) {
        let wanted = app.descendants(matching: .any).matching(identifier: id).firstMatch, next = app.buttons["news.next"]
        // Primero saluda: antes de eso no hay página que mirar.
        XCTAssertTrue(app.buttons["news.close"].waitForExistence(timeout: 30), "No se abrieron las novedades", line: line)
        for _ in 0..<30 {
            if wanted.waitForExistence(timeout: 1.5) { return }
            guard next.exists else { break }
            next.tap()
        }
        XCTFail("No llegó a \(id)", line: line)
    }

    /// La pestaña Focus abre en lo que tiene para la persona; la conversación está a un toque.
    func openConversation(in app: XCUIApplication, line: UInt = #line) {
        let back = app.buttons["nova.back"], chat = app.buttons["desk.conversation"]
        openTab("Focus", in: app, line: line)
        // La página que se va sigue en pantalla mientras cambia.
        Thread.sleep(forTimeInterval: 0.8)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in back.exists || chat.exists }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, line: line)
        if !back.exists { chat.tap() }
        XCTAssertTrue(back.waitForExistence(timeout: 20), line: line)
    }
}

final class FocusCoreFlowTests: FocusUITestCase {
    /// Un evento de Hoy: su nombre es el botón que lo abre.
    private func inHome(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset-fixture"]
        app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 15))
    }

    private func element(_ id: String) -> XCUIElement {
        let button = app.buttons.matching(identifier: id).firstMatch
        if button.exists { return button }
        return app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// «Deshacer» dura diez segundos, y un iPhone simulado y cargado tarda cuatro en cada mirada: aquí espera más.
    private func openWithTimeToUndo(_ arguments: [String] = []) {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--notice-seconds=90"] + arguments
        app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 30))
    }

    private func tab(_ title: String) {
        let button = app.tabBars.buttons[title]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "Falta tab \(title)")
        button.tap()
        // A cold simulator can miss the first navigation tap while the native
        // tab bar is settling. Verify selection before interacting with content;
        // this retries navigation only, never a mutation or message submission.
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: button)
        if XCTWaiter.wait(for: [selected], timeout: 3) != .completed { button.tap() }
        XCTAssertTrue(button.isSelected, "No se abrió la pestaña \(title)")
    }

    private func taskRow(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "task.edit.", title)).firstMatch
    }

    private func createTask(_ title: String) {
        tab("Tareas")
        element("task.new").tap()
        let field = element("task.title")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap(); write(title, in: field)
        save("task")
        XCTAssertTrue(taskRow(title).waitForExistence(timeout: 20), app.debugDescription)
    }

    /// En los Mac de GitHub el texto ha tardado más de 5 segundos en llegar al campo.
    private func write(_ text: String, in field: XCUIElement) {
        field.typeText(text)
        waitForValue(text, in: field)
    }

    private func waitForValue(_ text: String, in field: XCUIElement, _ message: String = "") {
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 40), .completed, "\(message) Quedó: «\(field.value as? String ?? "")»")
    }

    /// Un solo toque: si «Guardar» no responde, la prueba falla y dice qué pasó.
    private func save(_ sheet: String) {
        let button = element("\(sheet).save")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND enabled == true AND hittable == true"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, "«Guardar» no quedó listo para tocar")
        button.tap()
        if waitUntilGone(button) { return }
        let place = button.exists ? "\(button.frame)" : "ya no está"
        element("\(sheet).cancel").tap()
        let saved = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "\(sheet).edit.")).firstMatch.waitForExistence(timeout: 5)
        XCTFail("\(saved ? "Se guardó, pero la ficha no se cerró" : "El toque en «Guardar» no hizo nada"). El botón: \(place)")
    }

    /// En un iPhone chico lo último de Hoy queda detrás de la barra para escribir. Ahí el
    /// toque lo recibe la barra, y XCUITest no avisa: se sube hasta verlo entero, como
    /// haría la persona.
    private func bringAboveTheBar(_ row: XCUIElement) {
        XCTAssertTrue(waitUntilGone(app.keyboards.firstMatch))
        let bar = element("capture.input")
        for _ in 1...4 where row.frame.maxY > bar.frame.minY - 26 { dragForm() }
        XCTAssertLessThanOrEqual(row.frame.maxY, bar.frame.minY - 16, "«\(row.label)» se puede ver entera")
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 20) -> Bool {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND hittable == true"),
                                                 object: element)
        return XCTWaiter.wait(for: [hittable], timeout: timeout) == .completed
    }

    /// El teclado de la bienvenida sube solo, medio segundo después: un toque apuntado antes de eso caía en una tecla.
    private func skipName(line: UInt = #line) {
        let skip = element("onboarding.name.skip")
        XCTAssertTrue(skip.waitForExistence(timeout: 20), line: line)
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 10)
        var last = skip.frame
        for _ in 1...20 { Thread.sleep(forTimeInterval: 0.25); if skip.frame == last { break }; last = skip.frame }
        skip.tap()
    }

    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval = 20) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed
    }

    /// Un evento nuevo empieza en el próximo cuarto de hora: casi a medianoche ya es de
    /// mañana y no sale en Hoy.
    private func skipJustBeforeMidnight() throws {
        let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
        try XCTSkipIf(now.hour == 23 && (now.minute ?? 0) >= 40, "Un evento nuevo ya empieza mañana")
    }

    func testAMessageFromFocusIsShownOnceAndCanBeAnswered() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--day-note-preview"]
        app.launch()
        // En Hoy parte en una línea, con el comienzo a la vista: no tapa el día.
        let text = app.buttons["daynote.line"]
        XCTAssertTrue(text.waitForExistence(timeout: 15))
        XCTAssertTrue(text.label.contains("Focus te escribió"), text.label)
        XCTAssertFalse(app.buttons["daynote.reply"].exists)
        XCTAssertFalse(app.staticTexts["capture.result"].exists)
        screenshot("Mensaje de Focus en Hoy, en una línea")
        openLine("daynote", in: app)
        // Lo que averiguó en internet va con su página, en Hoy y en la conversación.
        XCTAssertTrue(element("daynote.source").exists)
        screenshot("Mensaje con su fuente en Hoy")
        app.buttons["daynote.reply"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "canchas de la costanera")).firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(element("daynote.source").waitForExistence(timeout: 5))
        screenshot("Mensaje con su fuente en la conversación")
        app.tabBars.buttons["Hoy"].tap()
        XCTAssertFalse(text.waitForExistence(timeout: 2))
    }

    /// Lo que Focus ofrece se acepta con un toque, en Hoy y en la conversación, sin escribir «sí».
    func testWhatFocusOffersIsAcceptedWithOneTap() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--day-note-preview=offer", "--home-preview=one", "--nova-preview-flow", "--nova-preview-delay=0.5"]
        app.launch()
        openLine("daynote", in: app)
        XCTAssertFalse(app.buttons["daynote.reply"].exists)
        screenshot("Aceptar en Hoy, antes")
        app.buttons["daynote.yes"].tap()
        // La respuesta sale ahí mismo, y el mensaje ya no está: se contestó.
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Regar las plantas")).firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons["Hoy"].isSelected)
        XCTAssertFalse(app.buttons["daynote.line"].exists)
        screenshot("Aceptar en Hoy, después")
        app.terminate()
        app.launch()
        openConversation(in: app)
        let yes = app.buttons["daynote.yes"]
        XCTAssertTrue(waitUntilHittable(yes), app.debugDescription)
        screenshot("Aceptar en la conversación, antes")
        yes.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Regar las plantas")).firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(yes.exists, "Ya contestado, el botón sobra")
        Thread.sleep(forTimeInterval: 0.8)
        screenshot("Aceptar en la conversación, después")
        app.terminate()
        // En su página de la pestaña Focus.
        app.launchArguments.removeAll { $0.hasPrefix("--home-preview") }
        app.launch()
        openTab("Focus", in: app)
        openDoor("findings", titled: "Te escribí", in: app)
        let there = app.buttons["desk.note.yes"]
        XCTAssertTrue(waitUntilHittable(there), app.debugDescription)
        there.tap()
        XCTAssertTrue(app.buttons["nova.back"].waitForExistence(timeout: 20), "Se ve lo que contesta\n" + app.debugDescription)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Regar las plantas")).firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        app.terminate()
        // Y desde su aviso: Focus se abre en la conversación, ya contestado.
        app.launchArguments.append("--day-note-yes")
        app.launch()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Regar las plantas")).firstMatch.waitForExistence(timeout: 40), app.debugDescription)
        XCTAssertTrue(app.buttons["nova.back"].exists, app.debugDescription)
        screenshot("Aceptar desde el aviso")
    }

    /// Con la letra más grande los dos botones se alcanzan, sin que los tape la barra.
    func testWhatFocusOffersIsAcceptedWithTheLargestText() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--day-note-preview=offer", "--home-preview=one", "--nova-preview-flow", "--nova-preview-delay=0.5",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        openLine("daynote", in: app)
        let yes = app.buttons["daynote.yes"], later = app.buttons["daynote.hide"], bar = app.descendants(matching: .any).matching(identifier: "capture.input").firstMatch
        XCTAssertTrue(yes.waitForExistence(timeout: 20), app.debugDescription)
        for _ in 0..<8 where later.frame.maxY > bar.frame.minY - 20 { scroll(app); Thread.sleep(forTimeInterval: 0.6) }
        screenshot("Aceptar con la letra grande")
        XCTAssertTrue(waitUntilHittable(yes), app.debugDescription)
        XCTAssertEqual(yes.label, "Sí, hazlo")
        XCTAssertEqual(later.label, "Ahora no")
        yes.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Regar las plantas")).firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        screenshot("Aceptar con la letra grande, después")
    }

    /// Lo que se abre en Hoy queda a la vista, también si después crece. En un iPhone chico, o con la letra grande, sus botones
    /// quedaban detrás de la barra de escribir.
    func testWhatIsOpenedInTodayStaysInSight() {
        for (line, button, arguments) in [("daynote", "daynote.reply", ["--day-note-preview"]),
                                          ("today.mode.offer", "today.mode.offer.act", ["--mode-preview=back", "--nova-preview-flow"])] {
            for size in ["L", "XXXL"] {
                app.terminate()
                app.launchArguments = ["--ui-testing", "--reset-fixture", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory" + size] + arguments
                app.launch()
                openLine(line, in: app)
                let bar = element("capture.input")
                func isInSight(_ id: String) -> Bool {
                    let end = Date().addingTimeInterval(12)
                    repeat {
                        let thing = element(id)
                        if thing.exists, thing.frame.maxY < bar.frame.minY - 12 { return true }
                        Thread.sleep(forTimeInterval: 0.4)
                    } while Date() < end
                    return false
                }
                XCTAssertTrue(isInSight(button), "\(line), \(size): sus botones quedan sobre la barra")
                Thread.sleep(forTimeInterval: 0.6)
                screenshot("A la vista, \(line) \(size): abierto")
                guard line == "daynote" else { continue }
                element("daynote.less").tap()
                XCTAssertTrue(element("daynote.reason.long").waitForExistence(timeout: 20))
                XCTAssertTrue(isInSight(button), "\(size): también después de crecer")
                Thread.sleep(forTimeInterval: 0.6)
                // La tarjeta mide lo que tiene: con las opciones justas en un renglón le sobraba uno.
                XCTAssertLessThan(element(line).frame.maxY - element(button).frame.maxY, 16, "\(size): le sobra abajo")
                screenshot("A la vista, \(line) \(size): creció")
            }
            // Con la letra más grande puede ser más alta que la pantalla: entonces se lee desde el comienzo.
            app.terminate()
            app.launchArguments = ["--ui-testing", "--reset-fixture", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"] + arguments
            app.launch()
            let heading = openLine(line, in: app), top = app.navigationBars.firstMatch.frame.maxY
            func isPlaced() -> Bool {
                let start = heading.frame.minY - top
                return start > -8 && (start < 40 || element(button).frame.maxY < element("capture.input").frame.minY - 12)
            }
            let end = Date().addingTimeInterval(12)
            while !isPlaced(), Date() < end { Thread.sleep(forTimeInterval: 0.4) }
            XCTAssertTrue(isPlaced(), "\(line): desde el comienzo, o entera. Empieza en \(heading.frame.minY) y la barra termina en \(top)")
            Thread.sleep(forTimeInterval: 0.6)
            screenshot("A la vista, \(line) AccessibilityXL: abierto")
            guard line == "daynote" else { continue }
            // Y lo que aparece al tocar «Menos así», que va abajo, se ve entero: la pantalla volvía al comienzo y lo dejaba escondido.
            let less = element("daynote.less"), bar = element("capture.input")
            func isAbove(_ thing: XCUIElement) -> Bool { thing.exists && thing.frame.maxY < bar.frame.minY - 12 && thing.frame.minY > top }
            for _ in 0..<8 where !isAbove(less) { scroll(app); Thread.sleep(forTimeInterval: 0.5) }
            less.tap()
            let last = element("daynote.reason.long")
            XCTAssertTrue(last.waitForExistence(timeout: 20))
            let shown = Date().addingTimeInterval(12)
            while !isAbove(last), Date() < shown { Thread.sleep(forTimeInterval: 0.4) }
            XCTAssertTrue(isAbove(last), "Las opciones quedan a la vista: \(last.frame), la barra parte en \(bar.frame.minY)")
            Thread.sleep(forTimeInterval: 0.6)
            screenshot("A la vista, daynote AccessibilityXL: creció")
        }
    }

    /// «Más así» y «Menos así»: se dice con un toque, se cuenta qué cambia y queda en Ajustes.
    func testThePersonTeachesFocusWhichMessagesHelp() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--day-note-preview"]
        app.launch()
        openLine("daynote", in: app)
        let less = element("daynote.less")
        XCTAssertTrue(less.waitForExistence(timeout: 20))
        screenshot("Opinar 1: el mensaje en Hoy")
        less.tap()
        XCTAssertTrue(element("daynote.reason.moment").waitForExistence(timeout: 20))
        screenshot("Opinar 2: por qué no")
        element("daynote.reason.moment").tap()
        let said = app.staticTexts["daynote.opinion"]
        XCTAssertTrue(said.waitForExistence(timeout: 20))
        XCTAssertTrue(said.label.contains("no te escribo"), said.label)
        screenshot("Opinar 3: anotado")
        element("daynote.more").tap()
        let more = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "más así"), object: said)
        XCTAssertEqual(XCTWaiter.wait(for: [more], timeout: 20), .completed, "Se puede cambiar de opinión")
        // En la conversación el mismo mensaje queda marcado.
        element("daynote.reply").tap()
        XCTAssertTrue(waitUntilHittable(element("daynote.more")))
        XCTAssertTrue(element("daynote.more").isSelected)
        XCTAssertFalse(element("daynote.less").isSelected)
        screenshot("Opinar 4: en la conversación")
        // Y en Ajustes se ve y se olvida.
        tab("Hoy")
        openSettings("settings.writing", in: app)
        openRow("settings.daynotes.opinions", in: app)
        XCTAssertTrue(element("opinions.clear").waitForExistence(timeout: 20))
        screenshot("Opinar 5: en Ajustes")
        element("opinions.clear").tap()
        XCTAssertTrue(element("opinions.empty").waitForExistence(timeout: 20))
    }

    func testThePersonChoosesTopicsToFollow() {
        openWithTimeToUndo(["--day-note-preview"])
        openSettings("settings.writing", in: app)
        openRow("settings.daynotes.topics", in: app)
        let name = app.textFields["topics.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 20))
        screenshot("Temas 1: sin ninguno")
        func follow(_ text: String, _ kind: String) {
            element("topics.kind.\(kind)").tap()
            name.tap()
            name.typeText(text)
            element("topics.add").tap()
        }
        // En un iPhone SE con el teclado abierto la lista queda más arriba: el aviso se ve igual.
        follow("Universidad Católica", "equipo")
        XCTAssertTrue(element("topics.added").waitForExistence(timeout: 20))
        XCTAssertTrue(element("topics.added").label.contains("Universidad Católica"))
        follow("Bad Bunny", "artista")
        XCTAssertTrue(element("topics.added").waitForExistence(timeout: 20))
        follow("mi diabetes", "otro")
        XCTAssertTrue(element("topics.problem").waitForExistence(timeout: 20))
        screenshot("Temas 2: dos temas y uno que no")
        // Con el teclado abierto, el primero queda más arriba.
        let remove = element("topics.remove.Universidad Católica")
        for _ in 1...5 where !(remove.exists && remove.isHittable) { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(waitUntilStill(remove))
        remove.tap()
        XCTAssertTrue(element("topics.undo").waitForExistence(timeout: 20))
        XCTAssertFalse(element("topics.row.Universidad Católica").exists)
        screenshot("Temas 3: quitado, con Deshacer")
        element("topics.undo").tap()
        XCTAssertTrue(element("topics.row.Universidad Católica").waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilGone(element("topics.undo")))
    }

    func testThePersonKeepsBirthdays() {
        openWithTimeToUndo(["--home-preview=one", "--birthday-preview=7"])
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 30))
        // Una semana antes se prepara en la pestaña Focus. Hoy es solo de hoy.
        openTab("Focus", in: app)
        showCard("desk.birthday", in: app)
        screenshot("Cumpleaños 1: en la pestaña Focus, una semana antes")
        element("desk.birthday.done").tap()
        XCTAssertTrue(waitUntilGone(element("desk.birthday")))
        app.buttons["Deshacer"].firstMatch.tap()
        showCard("desk.birthday", in: app)
        openTab("Hoy", in: app)
        XCTAssertTrue(app.staticTexts["Lo importante"].waitForExistence(timeout: 20))
        XCTAssertFalse(element("today.birthday").exists)

        openSettings("settings.birthdays", in: app)
        XCTAssertTrue(element("birthdays.row.Ana").waitForExistence(timeout: 20))
        // De los contactos del iPhone, sin pedir permiso. Se puede elegir a cualquiera: al que no tiene fecha, se le pone ahí mismo.
        element("birthdays.contacts").tap()
        let kate = app.cells.staticTexts["Kate Bell"], daniel = app.cells.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Daniel'")).firstMatch
        XCTAssertTrue(kate.waitForExistence(timeout: 30), app.debugDescription)
        screenshot("Cumpleaños 2: contactos del iPhone")
        kate.tap()
        daniel.tap()
        let done = app.navigationBars.buttons.matching(NSPredicate(format: "label IN {'Done', 'OK', 'Listo', 'Aceptar'}")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10), app.debugDescription)
        done.tap()
        XCTAssertTrue(app.staticTexts["¿Cuándo cumple?"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue((app.textFields["birthday.name"].value as? String)?.hasPrefix("Daniel") == true)
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "9")
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "abril")
        screenshot("Cumpleaños 2b: le falta la fecha")
        element("birthday.save").tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'birthdays.row.Daniel'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(element("birthdays.row.Kate Bell").exists)

        element("birthdays.add").tap()
        let name = app.textFields["birthday.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 20))
        name.tap()
        name.typeText("Mamá")
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "5")
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "marzo")
        element("birthday.relation.mamá").tap()
        screenshot("Cumpleaños 3: agregar a mano")
        element("birthday.save").tap()
        let mom = element("birthdays.row.Mamá")
        XCTAssertTrue(mom.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilStill(mom))
        screenshot("Cumpleaños 4: la lista")
        mom.tap()
        let remove = element("birthday.remove")
        for _ in 1...4 where !(remove.exists && remove.isHittable) { app.swipeUp() }
        XCTAssertTrue(waitUntilStill(remove))
        remove.tap()
        XCTAssertTrue(element("birthdays.undo").waitForExistence(timeout: 20))
        XCTAssertFalse(mom.exists)
        element("birthdays.undo").tap()
        XCTAssertTrue(mom.waitForExistence(timeout: 20))
    }

    /// Con acceso a los contactos, trae los que ya tienen fecha; si dijo que no, lleva a los permisos del iPhone.
    func testBirthdaysFromAllTheContacts() {
        func open(_ access: String, _ extra: [String] = []) -> XCUIElement {
            app.terminate()
            app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=one", "--birthday-preview=7", "--contacts-preview=\(access)"] + extra
            app.launch()
            XCTAssertTrue(element("capture.input").waitForExistence(timeout: 30))
            openSettings("settings.birthdays", in: app)
            let row = element("birthdays.access")
            XCTAssertTrue(row.waitForExistence(timeout: 20), app.debugDescription)
            return row
        }
        let row = open("unasked")
        XCTAssertTrue(row.label.hasPrefix("Dar acceso a tus contactos"), row.label)
        screenshot("Contactos 1: dar acceso")
        row.tap()
        let marta = element("birthdays.found.Marta Ríos")
        XCTAssertTrue(marta.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(waitUntilStill(marta))
        element("birthdays.found.Diego Paz").tap()
        screenshot("Contactos 2: los que encontró")
        XCTAssertEqual(element("birthdays.found.add").label, "Agregar 3")
        element("birthdays.found.add").tap()
        XCTAssertTrue(element("birthdays.row.Marta Ríos").waitForExistence(timeout: 20))
        XCTAssertFalse(element("birthdays.row.Diego Paz").exists)
        XCTAssertEqual(element("birthdays.notice").label, "Agregué 3 cumpleaños.")
        screenshot("Contactos 3: agregados")

        open("none", ["--appearance=dark"]).tap()
        XCTAssertTrue(element("birthdays.notice").waitForExistence(timeout: 20))
        XCTAssertTrue(element("birthdays.notice").label.hasPrefix("Revisé tus 214 contactos y ninguno"), element("birthdays.notice").label)
        screenshot("Contactos 4: ninguno tiene fecha")

        for access in ["some", "denied"] {
            let row = open(access, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
            XCTAssertTrue(row.label.contains("Te llevo a los permisos del iPhone"), row.label)
            screenshot("Contactos 5: \(access)")
            settled("birthdays.access", in: app).tap()
            let phone = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
            XCTAssertTrue(phone.wait(for: .runningForeground, timeout: 20), "No llevó a los Ajustes del iPhone")
            phone.terminate()
        }
    }

    func testTheBirthdayAsksForGiftIdeas() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=empty", "--birthday-preview=0", "--nova-preview-flow", "--outside-apps=whatsapp"]
        app.launch()
        XCTAssertTrue(element("today.birthday.line").waitForExistence(timeout: 20))
        XCTAssertTrue(element("today.birthday.line").label.hasPrefix("Hoy cumple años Ana"), element("today.birthday.line").label)
        screenshot("Cumpleaños 5: el mismo día, sin nada en la agenda")
        openLine("today.birthday", in: app)
        // El saludo queda escrito en WhatsApp: la persona elige la conversación y lo manda.
        let greet = element("today.birthday.greet"), whatsApp = app.buttons["WhatsApp"].firstMatch
        greet.tap()
        if !whatsApp.waitForExistence(timeout: 10) { greet.tap() }
        XCTAssertTrue(whatsApp.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Cumpleaños 6: cómo saludar")
        whatsApp.tap()
        let opened = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS 'wa.me/?text=%C2%A1Feliz%20cumplea%C3%B1os%2C%20Ana%21'"), object: app.staticTexts["hilante.qa"].firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [opened], timeout: 20), .completed, "\(app.staticTexts["hilante.qa"].firstMatch.value ?? "nada")")
        XCTAssertTrue(whatsApp.waitForNonExistence(timeout: 10))
        greet.tap()
        let ideas = app.buttons["Que Focus me dé ideas"].firstMatch
        if !ideas.waitForExistence(timeout: 10) { greet.tap() }
        ideas.tap()
        let asked = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Ayúdame a escribirle un saludo de cumpleaños a Ana, mi hermana'")).firstMatch
        XCTAssertTrue(asked.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Cumpleaños 7: se lo pide al asistente")
    }

    /// Un toque mientras la lista todavía se mueve solo la detiene.
    private func waitUntilStill(_ element: XCUIElement) -> Bool {
        guard waitUntilHittable(element) else { return false }
        var last = element.frame
        for _ in 1...20 {
            Thread.sleep(forTimeInterval: 0.4)
            if element.frame == last { return true }
            last = element.frame
        }
        return false
    }

    func testFirstLaunchHasOneClearStepAndNoFakeData() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--onboarding"]
        app.launch()
        // Lo primero es cómo se llama; se puede no decir.
        XCTAssertTrue(element("onboarding.name.field").waitForExistence(timeout: 20))
        XCTAssertFalse(element("onboarding.name.save").isEnabled)
        element("onboarding.name.field").tap()
        write("Valentina", in: element("onboarding.name.field"))
        Thread.sleep(forTimeInterval: 1.2)
        screenshot("Bienvenida 0: cómo te llamas")
        // En un iPhone SE el teclado cortaba el campo por abajo.
        XCTAssertLessThanOrEqual(element("onboarding.name.field").frame.maxY, element("onboarding.name.save").frame.minY)
        element("onboarding.name.save").tap()
        // La bienvenida muestra el producto antes de hablar de cuentas.
        XCTAssertTrue(element("onboarding.next").waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilHittable(app.staticTexts["Di lo que tienes en mente."]))
        XCTAssertTrue(element("onboarding.skip").exists)
        XCTAssertFalse(element("onboarding.start").exists)
        XCTAssertFalse(element("onboarding.signIn").exists)
        screenshot("Bienvenida 1: di lo que tienes en mente")
        element("onboarding.next").tap()
        XCTAssertTrue(waitUntilHittable(app.staticTexts["Cada cosa en su lugar."]))
        screenshot("Bienvenida 2: cada cosa en su lugar")
        element("onboarding.next").tap()
        XCTAssertTrue(waitUntilHittable(app.staticTexts["Focus también te escribe."]))
        // La propuesta de ejemplo se responde de un toque y no guarda nada.
        XCTAssertTrue(waitUntilHittable(element("onboarding.proposal.accept")))
        element("onboarding.proposal.accept").tap()
        XCTAssertTrue(element("onboarding.proposal.result").waitForExistence(timeout: 20))
        screenshot("Bienvenida 3: Focus también te escribe")
        element("onboarding.next").tap()
        // El calendario del iPhone se ofrece a la vista, no en Ajustes.
        XCTAssertTrue(waitUntilHittable(element("onboarding.calendar.connect")))
        screenshot("Bienvenida 4: trae tu calendario")
        element("onboarding.calendar.skip").tap()
        // Su ciudad sale del permiso de ubicación: no hay que escribirla.
        XCTAssertTrue(waitUntilHittable(element("onboarding.city.use")))
        screenshot("Bienvenida 5: tu ciudad")
        element("onboarding.city.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.start")))
        XCTAssertTrue(element("onboarding.signIn").exists)
        XCTAssertFalse(element("onboarding.skip").exists)
        screenshot("Bienvenida 6: cómo quieres empezar")
        element("onboarding.start").tap()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
        // Hoy recibe con los primeros pasos, sin datos de ejemplo guardados.
        XCTAssertTrue(element("today.firstSteps").waitForExistence(timeout: 20))
        XCTAssertTrue(element("today.greeting").label.hasSuffix(", Valentina"))
        // Se ve solo el que sigue. Lo que ya contestó en la bienvenida cuenta como hecho.
        XCTAssertFalse(element("today.firstSteps.name").exists)
        XCTAssertFalse(element("today.firstSteps.calendar").exists)
        XCTAssertTrue(element("today.empty.newTask").exists)
        XCTAssertTrue(element("today.empty.newEvent").exists)
        XCTAssertFalse(app.buttons["today.advice.enable"].exists)
        screenshot("Hoy con primeros pasos")
        showAllSteps()
        XCTAssertEqual(element("today.firstSteps.name").value as? String, "Hecho")
        XCTAssertEqual(element("today.firstSteps.calendar").value as? String, "Pendiente")
        screenshot("Hoy con todos los primeros pasos")
        tab("Tareas")
        XCTAssertTrue(app.staticTexts["Todo en orden"].waitForExistence(timeout: 20))
        tab("Agenda")
        XCTAssertFalse(inHome("Fútbol").exists, "Los ejemplos de la bienvenida no se guardan")
    }

    /// De los primeros pasos se ve el que sigue: los demás, a un toque.
    private func showAllSteps(line: UInt = #line) {
        let all = element("today.firstSteps.all")
        XCTAssertTrue(all.waitForExistence(timeout: 20), app.debugDescription, line: line)
        bringAboveTheBar(all)
        all.tap()
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Ver solo el que sigue'"), object: all)
        XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 20), .completed, line: line)
        Thread.sleep(forTimeInterval: 0.6)
    }

    /// En un iPhone chico «Crear evento» se partía en dos y quedaba más alto que «Crear tarea».
    func testCreateTaskAndCreateEventMatch() {
        for (place, arguments) in [("Primeros pasos", ["--first-steps"]), ("Día vacío", [])] {
            for size in ["L", "XXL", "AccessibilityM"] {
                app.terminate()
                app.launchArguments = ["--ui-testing", "--reset-fixture", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory" + size] + arguments
                app.launch()
                let task = app.buttons["today.empty.newTask"].firstMatch, event = app.buttons["today.empty.newEvent"].firstMatch
                XCTAssertTrue(element("today.greeting").waitForExistence(timeout: 30))
                for _ in 0..<4 where !event.waitForExistence(timeout: 5) { scroll(app) }
                let first = task.frame, second = event.frame, name = "\(place), \(size)"
                // En un iPhone chico con letra grande no caben iguales: cada uno recibe lo que piden sus palabras.
                if size != "XXL" { XCTAssertEqual(first.width, second.width, accuracy: 1, name) }
                // Con letra grande cada uno mide lo que su dibujo; una palabra partida son veinte puntos más.
                XCTAssertEqual(first.height, second.height, accuracy: 4, name)
                XCTAssertTrue((44...60).contains(second.height), "\(name): en una línea, y mide \(second.height)")
                XCTAssertTrue(first.maxX < second.minX || first.maxY < second.minY, "\(name): \(first) \(second)")
                screenshot("Crear, \(name)")
            }
        }
    }

    func testFirstStepsGuideManualCreationWithoutAccountAndCanBeHidden() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--first-steps"]
        app.launch()
        XCTAssertTrue(element("today.firstSteps").waitForExistence(timeout: 20))
        XCTAssertEqual(element("today.firstSteps.capture").value as? String, "Pendiente")
        // En un iPhone chico el título del paso ocupa dos líneas, y tocaba su explicación.
        let step = app.staticTexts["Guarda lo primero que tengas en mente"].firstMatch
        let why = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Crea una tarea o un evento a mano'")).firstMatch
        XCTAssertTrue(why.waitForExistence(timeout: 20))
        XCTAssertLessThanOrEqual(step.frame.maxY + 4, why.frame.minY, "El título del paso toca su explicación")
        screenshot("Primeros pasos sin cuenta")
        // Sin cuenta no se ofrecen frases para el asistente: se crea a mano.
        XCTAssertFalse(element("today.firstSteps.example.0").exists)
        XCTAssertFalse(element("today.firstSteps.account.action").exists, "Uno a la vez")
        XCTAssertEqual(app.buttons.matching(identifier: "today.empty.newTask").count, 1, "Los botones no se repiten debajo")
        showAllSteps()
        XCTAssertTrue(element("today.firstSteps.account.action").exists)
        screenshot("Primeros pasos sin cuenta, todos")
        bringAboveTheBar(element("today.empty.newTask"))
        element("today.empty.newTask").tap()
        let field = element("task.title")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap(); write("Primera tarea QA", in: field)
        save("task")
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Hecho"),
                                             object: element("today.firstSteps.capture"))
        XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: 20), .completed, "El paso se tacha solo al guardar algo")
        screenshot("Primeros pasos con el primero hecho")
        // Tocar el texto de un paso no elige por la persona: activaba «Prefiero que no use mi nombre».
        XCTAssertTrue(element("today.firstSteps.name.field").waitForExistence(timeout: 20))
        element("today.firstSteps.capture").tap()
        app.staticTexts["Dile a Focus cómo llamarte"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(element("today.firstSteps.name.field").exists)
        element("today.firstSteps.hide").tap()
        XCTAssertTrue(waitUntilGone(element("today.firstSteps")))
        XCTAssertTrue(element("capture.input").exists)
    }

    func testFirstStepsExampleFillsTheDraftWithoutSendingIt() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--first-steps=account"]
        app.launch()
        let example = element("today.firstSteps.example.0")
        XCTAssertTrue(example.waitForExistence(timeout: 20))
        screenshot("Primeros pasos con cuenta")
        showAllSteps()
        XCTAssertFalse(element("today.firstSteps.account.action").exists, "Con cuenta, crearla no es un paso")
        bringAboveTheBar(example)
        example.tap()
        let input = element("capture.input")
        let filled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Mañana tengo fútbol a las 8 de la noche"),
                                               object: input)
        XCTAssertEqual(XCTWaiter.wait(for: [filled], timeout: 20), .completed, "El ejemplo completa el borrador")
        XCTAssertTrue(element("capture.send").isEnabled)
        XCTAssertFalse(element("capture.gate").exists, "Enviar es decisión de la persona")
        XCTAssertFalse(element("capture.result").exists)
    }

    /// Tocar un ejemplo con algo escrito lo reemplaza, y se puede volver a lo propio.
    func testWhatWasWrittenComesBackAfterAnExample() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--first-steps=account"]
        app.launch()
        let input = element("capture.input"), example = element("today.firstSteps.example.0")
        XCTAssertTrue(example.waitForExistence(timeout: 20))
        openKeyboard(in: input); write("Comprar pan", in: input)
        // El teclado se cierra arrastrando la lista hacia abajo, hasta él.
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.95)))
        bringAboveTheBar(example)
        example.tap()
        waitForValue("Mañana tengo fútbol a las 8 de la noche", in: input)
        XCTAssertTrue(element("today.recoverDraft").waitForExistence(timeout: 20))
        // También con el teclado abierto: el campo seguía mostrando el ejemplo.
        input.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20))
        element("today.recoverDraft").tap()
        waitForValue("Comprar pan", in: input, "Vuelve lo que había escrito.")
        XCTAssertTrue(waitUntilGone(element("today.recoverDraft")))
    }

    /// Tocar un ejemplo mientras se dicta: vale el ejemplo y se deja de escuchar.
    func testFirstStepsExampleReplacesWhatWasBeingDictated() {
        for voice in ["silence", "review"] {
            app.terminate()
            app.launchArguments = ["--ui-testing", "--reset-fixture", "--first-steps=account", "--voice-preview=\(voice)"]
            app.launch()
            let input = element("capture.input"), example = element("today.firstSteps.example.0")
            XCTAssertTrue(example.waitForExistence(timeout: 20))
            element("capture.voice").tap()
            XCTAssertTrue(element("voice.stop").waitForExistence(timeout: 20))
            if voice == "review" { waitForValue("Hoy tengo fútbol a las 21:00", in: input) }
            bringAboveTheBar(example)
            example.tap()
            waitForValue("Mañana tengo fútbol a las 8 de la noche", in: input, "El ejemplo queda escrito.")
            XCTAssertTrue(element("capture.voice").waitForExistence(timeout: 20), "Deja de escuchar")
            waitForValue("Mañana tengo fútbol a las 8 de la noche", in: input, "Y sigue ahí.")
            XCTAssertTrue(element("capture.send").isEnabled)
            screenshot("Ejemplo tocado mientras se dictaba (\(voice))")
        }
    }

    /// La bienvenida también se pasa deslizando: el nombre ya escrito no se pierde.
    func testTheNameWrittenInTheWelcomeSurvivesASwipe() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--onboarding"]
        app.launch()
        let field = element("onboarding.name.field")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap(); write("Valentina", in: field)
        // Lo mide todo igual con el teclado abierto que cerrado: antes cambiaba de tamaños al cerrarse.
        let heading = app.staticTexts["Hola. ¿Cómo te llamas?"]
        let gap = field.frame.minY - heading.frame.minY
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.2))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.2)))
        XCTAssertTrue(waitUntilHittable(app.staticTexts["Di lo que tienes en mente."]), "Un gesto pasa una sola página")
        XCTAssertTrue(waitUntilGone(app.keyboards.firstMatch))
        // Volver, cambiarlo y seguir deslizando también vale: antes quedaba el primero.
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.2))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.2)))
        XCTAssertTrue(waitUntilHittable(field))
        waitForValue("Valentina", in: field, "Al volver sigue escrito.")
        XCTAssertEqual(field.frame.minY - heading.frame.minY, gap, accuracy: 2)
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + "Ana")
        waitForValue("Ana", in: field)
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.2))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.2)))
        XCTAssertTrue(waitUntilHittable(app.staticTexts["Di lo que tienes en mente."]), "Un gesto pasa una sola página")
        element("onboarding.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.calendar.skip")))
        element("onboarding.calendar.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.city.skip")))
        element("onboarding.city.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.start")))
        element("onboarding.start").tap()
        XCTAssertTrue(element("today.greeting").waitForExistence(timeout: 20))
        XCTAssertTrue(element("today.greeting").label.hasSuffix(", Ana"), element("today.greeting").label)
    }

    /// Focus sabe dónde vive sin que lo escriba, y con eso recomienda de nuevo.
    func testTheCityComesFromTheLocationPermission() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--onboarding", "--city-preview=Valdivia, Chile"]
        app.launch()
        skipName()
        XCTAssertTrue(waitUntilHittable(element("onboarding.skip")))
        element("onboarding.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.calendar.skip")))
        element("onboarding.calendar.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.city.use")))
        element("onboarding.city.use").tap()
        XCTAssertTrue(app.staticTexts["Vives en Valdivia."].waitForExistence(timeout: 20))
        screenshot("Bienvenida: la ciudad que encontró")
        // Estaba de viaje: no se queda con esa.
        element("onboarding.city.wrong").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.start")))
        app.terminate()

        app.launchArguments = ["--ui-testing", "--nova-preview-flow", "--nova-preview-delay=0.3", "--nova-preview-city", "--city-preview=Valdivia, Chile"]
        app.launch()
        app.tabBars.buttons["Focus"].tap()
        let input = app.textViews["nova.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        openKeyboard(in: input)
        input.typeText("quiero ir a la playa")
        element("nova.send").tap()
        XCTAssertTrue(waitUntilHittable(app.buttons["city.use"]))
        screenshot("Chat: ofrece usar la ubicación")
        app.buttons["city.use"].tap()
        XCTAssertTrue(app.staticTexts["Tú: Vivo en Valdivia"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "un lugar cerca de Valdivia")).firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilGone(app.buttons["city.use"]))
        screenshot("Chat: recomienda cerca")
        app.terminate()

        app.launchArguments = ["--ui-testing", "--reset-fixture", "--onboarding", "--city-preview=denied"]
        app.launch()
        skipName()
        XCTAssertTrue(waitUntilHittable(element("onboarding.skip")))
        element("onboarding.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.calendar.skip")))
        element("onboarding.calendar.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.city.use")))
        element("onboarding.city.use").tap()
        XCTAssertTrue(app.staticTexts["Falta el permiso."].waitForExistence(timeout: 20))
        screenshot("Bienvenida: sin permiso de ubicación")
        element("onboarding.city.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.start")))
    }

    /// Con la letra muy grande primero se lee la pregunta entera, y al escribir el teclado no deja el campo debajo de los botones.
    func testWithTheLargestTextTheNameIsSeenWhileWriting() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--onboarding"] + Self.largest
        app.launch()
        let field = element("onboarding.name.field")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 3), "El teclado espera a que lo pidan")
        screenshot("Bienvenida con la letra muy grande")
        XCTAssertTrue(app.staticTexts["Hola. ¿Cómo te llamas?"].isHittable)
        XCTAssertTrue(waitUntilStill(field), app.debugDescription)
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilStill(field), app.debugDescription)
        screenshot("Bienvenida con la letra muy grande, para escribir")
        XCTAssertLessThanOrEqual(field.frame.maxY, element("onboarding.name.save").frame.minY)
        write("Ana", in: field)
        element("onboarding.name.save").tap()
        XCTAssertTrue(element("onboarding.next").waitForExistence(timeout: 20))
    }

    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]

    /// Con la letra muy grande, en la hoja de un evento también se elige sin salir de ella.
    func testWithTheLargestTextAnEventIsChosenInItsSheet() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture"] + Self.largest
        app.launch()
        tab("Agenda")
        element("event.new").tap()
        XCTAssertTrue(element("event.title").waitForExistence(timeout: 20))
        for (row, option) in [("event.reminder", "Sin aviso"), ("event.section", "Reunión")] {
            openRow(row, in: app)
            let wanted = app.buttons[option].firstMatch
            XCTAssertTrue(waitUntilHittable(wanted), app.debugDescription)
            screenshot("Evento con la letra muy grande: \(option)")
            wanted.tap()
            let chosen = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in self.element(row).label.contains(option) }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [chosen], timeout: 20), .completed, app.debugDescription)
        }
        XCTAssertTrue(element("event.cancel").exists, "Sigue en la hoja")
        screenshot("Evento con la letra muy grande, elegido")
    }

    /// Un gesto, una página, también cuando entre ellas cambian el teclado o los botones.
    func testEachSwipeInTheWelcomeMovesOnePage() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--onboarding"]
        app.launch()
        let titles = ["Hola. ¿Cómo te llamas?", "Di lo que tienes en mente.", "Cada cosa en su lugar.",
                      "Focus también te escribe.", "Trae tu calendario a Focus.", "Recomendaciones cerca de ti.", "¿Cómo quieres empezar?"]
        XCTAssertTrue(waitUntilHittable(app.staticTexts[titles[0]]))
        if !app.keyboards.firstMatch.waitForExistence(timeout: 5) { element("onboarding.name.field").tap() }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20), "Con el teclado abierto")
        let window = app.windows.firstMatch
        func swipe(from start: CGFloat, to end: CGFloat) {
            window.coordinate(withNormalizedOffset: CGVector(dx: start, dy: 0.2))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: end, dy: 0.2)))
        }
        for title in titles.dropFirst() {
            swipe(from: 0.9, to: 0.05)
            XCTAssertTrue(waitUntilHittable(app.staticTexts[title]), "Hacia adelante: \(title)")
        }
        for title in titles.dropLast().reversed() {
            swipe(from: 0.05, to: 0.95)
            XCTAssertTrue(waitUntilHittable(app.staticTexts[title]), "Hacia atrás: \(title)")
        }
    }

    func testLoginRejectsInvalidEmailAndCanReturnToLocalMode() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--onboarding"]
        app.launch()
        skipName()
        // «Saltar» pasa por alto la explicación, no la oferta del calendario.
        XCTAssertTrue(waitUntilHittable(element("onboarding.skip")))
        element("onboarding.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.calendar.skip")))
        element("onboarding.calendar.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.city.skip")))
        element("onboarding.city.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.signIn")))
        element("onboarding.signIn").tap()
        XCTAssertTrue(element("login.email").waitForExistence(timeout: 20))
        element("login.email").tap()
        element("login.email").typeText("correo-invalido")
        element("login.sendCode").tap()
        XCTAssertTrue(element("login.error").waitForExistence(timeout: 20))
        screenshot("Login sin correo válido")
        if app.buttons["Listo"].exists { app.buttons["Listo"].tap() }
        element("login.local").tap()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
    }

    func testTheIPhoneCalendarLivesInFocusFromTheWelcome() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--onboarding", "--calendar-preview"]
        app.launch()
        skipName()
        XCTAssertTrue(waitUntilHittable(element("onboarding.skip")))
        element("onboarding.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.calendar.connect")))
        element("onboarding.calendar.connect").tap()
        XCTAssertTrue(app.staticTexts["Listo. Traje 3 eventos."].waitForExistence(timeout: 20))
        screenshot("Bienvenida: calendario conectado")
        element("onboarding.calendar.allow").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.city.skip")))
        element("onboarding.city.skip").tap()
        XCTAssertTrue(waitUntilHittable(element("onboarding.start")))
        element("onboarding.start").tap()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
        XCTAssertFalse(element("calendarUse").exists, "Ya se contestó en la bienvenida")

        // Son de mañana: Hoy es solo de hoy, y están en su día, en Agenda.
        XCTAssertFalse(app.staticTexts["Mañana"].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Dentista'")).firstMatch.exists)
        openTab("Agenda", in: app)
        openDay(1, in: app)
        // El link no se lee: es un botón. Y nada manda al Calendario.
        XCTAssertTrue(app.buttons["Unirse a Zoom"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Unirse a Teams"].exists)
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "zoom.us")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts["Calendario del iPhone"].exists)
        screenshot("Agenda con videollamadas")

        // La tercera tarjeta asoma detrás de la barra de abajo.
        let dentist = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "event.edit.", "Dentista")).firstMatch
        for _ in 1...3 where dentist.frame.maxY > app.tabBars.firstMatch.frame.minY { app.swipeUp() }
        dentist.tap()
        let title = element("event.title")
        XCTAssertTrue(title.waitForExistence(timeout: 20), "Se abre en Focus")
        // En un iPhone chico la ficha abre a media altura y esta nota queda más abajo.
        let origin = element("event.fromIPhone")
        for _ in 1...3 where !origin.exists { app.swipeUp() }
        XCTAssertTrue(origin.waitForExistence(timeout: 10))
        screenshot("Un evento del iPhone abierto en Focus")
        // Focus no avisa lo que solo muestra del Calendario: la ficha decía «10 minutos antes».
        let reminder = element("event.reminder"), note = element("event.alertNote")
        for _ in 1...4 where !note.exists { app.swipeUp() }
        XCTAssertTrue(note.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(note.label.contains("lo hace el Calendario de tu iPhone"), note.label)
        screenshot("El aviso de un evento del iPhone")
        reminder.tap()
        let own = app.buttons["10 minutos antes y a la hora"]
        XCTAssertTrue(waitUntilHittable(own))
        screenshot("Avisos para un evento del iPhone")
        own.tap()
        XCTAssertTrue(waitUntilGone(note), "Ahora sí avisa Focus")
        for _ in 1...4 where !title.isHittable { app.swipeDown() }
        title.tap()
        title.typeText("QA")
        element("event.save").tap()
        let changed = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@ AND label CONTAINS %@", "event.edit.", "Dentista", "QA"))
        XCTAssertTrue(changed.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "event.edit.", "Dentista")).count, 1,
                       "No se ve dos veces")
    }

    func testSettingsSignInOpensEmailAndCanReturnToWelcome() {
        element("today.settings").tap()
        XCTAssertTrue(element("settings.signIn").waitForExistence(timeout: 20))
        element("settings.signIn").tap()
        XCTAssertTrue(element("login.email").waitForExistence(timeout: 20))
        element("login.back").tap()
        XCTAssertTrue(element("onboarding.start").waitForExistence(timeout: 20))
        XCTAssertFalse(element("login.email").exists)
        element("onboarding.start").tap()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
    }

    func testManualTaskPersistsCanBeEditedCompletedAndReopened() {
        createTask("Preparar presentación QA")
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "task.edit.")).firstMatch
        row.tap()
        let field = element("task.title")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        // Al final del texto: un toque en el medio deja el cursor dentro de una palabra.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Preparar presentación QA".count))
        write("Preparar exposición QA", in: field)
        // «Listo» cierra el teclado y no deja un renglón de más.
        field.typeText("\n")
        XCTAssertTrue(waitUntilGone(app.keyboards.firstMatch))
        waitForValue("Preparar exposición QA", in: field, "Sin un renglón de más.")
        save("task")
        XCTAssertTrue(taskRow("Preparar exposición QA").waitForExistence(timeout: 20))
        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        tab("Tareas")
        XCTAssertTrue(taskRow("Preparar exposición QA").waitForExistence(timeout: 20))
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "task.complete.")).firstMatch.tap()
        app.segmentedControls.buttons["Completadas"].tap()
        XCTAssertTrue(taskRow("Preparar exposición QA").waitForExistence(timeout: 20))
        screenshot("Tarea completada")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "task.complete.")).firstMatch.tap()
        app.segmentedControls.buttons["Por hacer"].tap()
        XCTAssertTrue(taskRow("Preparar exposición QA").waitForExistence(timeout: 20))
    }

    /// En iOS 17 el renglón que agrega «Listo» quedaba en el campo: al corregir el final se veía
    /// un título y se guardaba otro.
    func testCorrectingATitleAfterDoneSavesWhatIsSeen() throws {
        try skipJustBeforeMidnight()
        tab("Agenda")
        element("event.new").tap()
        let title = element("event.title")
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        title.tap(); write("Cena 21", in: title)
        title.typeText("\n")
        XCTAssertTrue(waitUntilGone(app.keyboards.firstMatch))
        waitForValue("Cena 21", in: title, "Sin un renglón de más.")
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.25)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20))
        title.typeText(XCUIKeyboardKey.delete.rawValue)
        waitForValue("Cena 2", in: title, "Se borró una cifra.")
        save("event")
        func saved(_ name: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "event.edit.", name)).firstMatch
        }
        XCTAssertTrue(saved("Cena 2").waitForExistence(timeout: 20))
        XCTAssertFalse(saved("Cena 21").exists, "Se guardó el título anterior")
    }

    /// Deslizar y soltar de más borraba la tarea sin vuelta atrás.
    func testADeletedTaskCanBeBroughtBack() {
        openWithTimeToUndo()
        createTask("Recuperable QA")
        taskRow("Recuperable QA").swipeLeft()
        app.buttons["Eliminar"].firstMatch.tap()
        XCTAssertTrue(waitUntilGone(taskRow("Recuperable QA")))
        XCTAssertTrue(element("tasks.undoDelete").waitForExistence(timeout: 20))
        screenshot("Tarea eliminada con Deshacer")
        element("tasks.undoDelete").tap()
        XCTAssertTrue(taskRow("Recuperable QA").waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntilGone(element("tasks.undoDelete")))
    }

    /// Bajar la hoja con algo escrito lo perdía. Vacía, se cierra igual que siempre.
    func testSwipingDownDoesNotLoseAWrittenTask() {
        tab("Tareas")
        element("task.new").tap()
        let field = element("task.title")
        func pullDown() {
            let top = app.navigationBars.element(boundBy: app.navigationBars.count - 1).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            top.press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 600)))
        }
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap(); write("Llamar al dentista QA", in: field)
        pullDown()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(field.exists, "Se cerró con texto escrito")
        waitForValue("Llamar al dentista QA", in: field)
        element("task.cancel").tap()
        XCTAssertTrue(waitUntilGone(field))
        element("task.new").tap()
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        pullDown()
        XCTAssertTrue(waitUntilGone(field), "Sin nada escrito, se cierra deslizando")
    }

    func testTaskDeleteDoesNotReappearAfterRelaunch() {
        createTask("Descartable QA")
        taskRow("Descartable QA").swipeLeft()
        app.buttons["Eliminar"].firstMatch.tap()
        XCTAssertTrue(waitUntilGone(taskRow("Descartable QA")), "La tarea sigue en la lista")
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        tab("Tareas")
        // Primero, que la pantalla ya se dibujó: mirar antes no prueba nada.
        XCTAssertTrue(app.staticTexts["Todo en orden"].waitForExistence(timeout: 20), "La tarea volvió al abrir la app")
        XCTAssertFalse(taskRow("Descartable QA").exists)
    }

    /// Sin cuenta la conversación no puede empezar. En vez de un error sin
    /// salida, la persona conserva lo que escribió y elige: crear la cuenta o
    /// guardarlo tal cual como pendiente (acción manual, sin interpretarlo).
    func testCaptureWithoutAccountOffersSignInOrSavingAsTask() {
        let input = element("capture.input")
        openKeyboard(in: input); input.typeText("Tengo que estudiar economía mañana")
        element("capture.send").tap()
        XCTAssertTrue(element("capture.gate").waitForExistence(timeout: 20))
        XCTAssertTrue(element("capture.gate.signIn").exists)
        XCTAssertFalse(element("nova.retry").exists, "No es un error que se reintente")
        XCTAssertEqual(input.value as? String, "Tengo que estudiar economía mañana", "El borrador se conserva")
        screenshot("Sin cuenta: dos salidas")
        element("capture.gate.saveTask").tap()
        XCTAssertTrue(waitUntilGone(element("capture.gate")))
        XCTAssertNotEqual(input.value as? String, "Tengo que estudiar economía mañana", "Al guardarlo, el campo queda libre")
        tab("Tareas")
        XCTAssertTrue(taskRow("Tengo que estudiar economía mañana").waitForExistence(timeout: 20))
        tab("Focus")
        XCTAssertFalse(app.staticTexts["Tengo que estudiar economía mañana"].exists, "Lo que no se envió no queda en la conversación")
        XCTAssertTrue(element("nova.signIn").exists)
    }

    func testDraftComesBackAfterGoingToSignIn() {
        let input = element("capture.input")
        openKeyboard(in: input); input.typeText("Mañana tengo fútbol a las 8")
        element("capture.send").tap()
        XCTAssertTrue(element("capture.gate.signIn").waitForExistence(timeout: 20))
        element("capture.gate.signIn").tap()
        XCTAssertTrue(element("login.email").waitForExistence(timeout: 20))
        element("login.local").tap()
        let restored = element("capture.input")
        XCTAssertTrue(restored.waitForExistence(timeout: 20))
        XCTAssertEqual(restored.value as? String, "Mañana tengo fútbol a las 8", "Lo escrito espera a quien vuelve")
    }

    /// La sesión se cerró desde la web: su día sigue a la vista y se le pide entrar otra vez,
    /// con su correo puesto. Nunca la bienvenida, que parecía haberlo borrado todo.
    func testAnEndedSessionKeepsTheDayAndAsksToSignInAgain() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=activities", "--session-ended"]
        app.launch()
        XCTAssertTrue(element("today.sessionEnded.signIn").waitForExistence(timeout: 30))
        XCTAssertTrue(inHome("Reunión de equipo").exists, "Su día sigue ahí")
        screenshot("Sesión cerrada, en Hoy")
        app.staticTexts["Entra otra vez a tu cuenta"].tap()
        XCTAssertTrue(element("today.sessionEnded.signIn").exists, "Tocar el texto no abre nada")

        element("today.sessionEnded.signIn").tap()
        XCTAssertTrue(element("login.email").waitForExistence(timeout: 20))
        XCTAssertEqual(element("login.email").value as? String, "qa@example.com")
        XCTAssertTrue(element("login.sendCode").isEnabled)
        XCTAssertFalse(element("login.local").exists)
        screenshot("Entrar otra vez")
        element("login.notNow").tap()
        XCTAssertTrue(element("today.sessionEnded.signIn").waitForExistence(timeout: 20))
        XCTAssertTrue(inHome("Reunión de equipo").exists)

        element("capture.input").tap(); element("capture.input").typeText("Mañana tengo fútbol a las 8")
        element("capture.send").tap()
        XCTAssertTrue(element("capture.gate.signIn").waitForExistence(timeout: 20))
        XCTAssertEqual(element("capture.gate.signIn").label, "Entrar otra vez")
        XCTAssertFalse(element("today.sessionEnded.signIn").exists, "Se pide una sola vez")
        screenshot("Escribirle a Focus con la sesión cerrada")
        element("capture.gate.signIn").tap()
        XCTAssertTrue(element("login.notNow").waitForExistence(timeout: 20))
        element("login.notNow").tap()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
        XCTAssertEqual(element("capture.input").value as? String, "Mañana tengo fútbol a las 8")

        tab("Focus")
        XCTAssertTrue(app.buttons["Entrar otra vez"].waitForExistence(timeout: 20))
        screenshot("Sesión cerrada, en Focus")
        tab("Hoy")
        openSettings(in: app)
        XCTAssertTrue(element("settings.signInAgain").waitForExistence(timeout: 20))
        screenshot("Sesión cerrada, en Ajustes")
        openRow("settings.account", in: app)
        XCTAssertTrue(element("settings.account.signInAgain").waitForExistence(timeout: 20))
        XCTAssertFalse(element("settings.sync").exists)
        screenshot("Sesión cerrada, en su cuenta")
        backToSettings(in: app)
        element("settings.signInAgain").tap()
        XCTAssertTrue(element("login.notNow").waitForExistence(timeout: 20))
    }

    /// El aviso sale de una fila de la lista, donde los botones heredan estilos.
    func testADeniedCalendarExplainsHowToAllowIt() {
        app.resetAuthorizationStatus(for: .calendar)
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--first-steps=account"]
        app.launch()
        XCTAssertTrue(element("today.firstSteps").waitForExistence(timeout: 20))
        showAllSteps()
        let connect = element("today.firstSteps.calendar.action")
        XCTAssertTrue(connect.waitForExistence(timeout: 20))
        bringAboveTheBar(connect)
        element("today.firstSteps.calendar").tap()
        connect.tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = system.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["No permitir", "Don’t Allow", "Don't Allow"])).firstMatch
        let asked = deny.waitForExistence(timeout: 40)
        XCTAssertFalse(app.buttons["voice.cancel"].exists, "El toque abrió el dictado, no el calendario")
        if asked { deny.tap() }
        XCTAssertTrue(app.alerts["Permite el acceso al calendario"].waitForExistence(timeout: 20))
        screenshot("Calendario sin permiso")
        XCTAssertTrue(app.alerts.buttons["Abrir Ajustes del iPhone"].isHittable)
        app.alerts.buttons["Ahora no"].tap()
        XCTAssertTrue(waitUntilGone(app.alerts.firstMatch))
        XCTAssertEqual(element("today.firstSteps.calendar").value as? String, "Pendiente")
    }

    func testManualEventRoundTripAndEmptyTitleValidation() throws {
        try skipJustBeforeMidnight()
        tab("Agenda")
        element("event.new").tap()
        XCTAssertTrue(element("event.title").waitForExistence(timeout: 20))
        XCTAssertFalse(element("event.save").isEnabled)
        element("event.title").tap(); write("Revisión QA", in: element("event.title"))
        save("event")
        XCTAssertTrue(app.staticTexts["Revisión QA"].waitForExistence(timeout: 20))
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "event.edit.")).firstMatch.tap()
        XCTAssertTrue(element("event.title").waitForExistence(timeout: 20))
        XCTAssertEqual(element("event.title").value as? String, "Revisión QA")
        screenshot("Editar evento")
        element("event.cancel").tap()
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        tab("Agenda")
        XCTAssertTrue(app.staticTexts["Revisión QA"].waitForExistence(timeout: 20))
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "event.options.")).firstMatch.tap()
        app.buttons["Eliminar"].firstMatch.tap()
        XCTAssertTrue(waitUntilGone(app.staticTexts["Revisión QA"]))
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        tab("Agenda")
        XCTAssertTrue(app.staticTexts["Día libre"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["Revisión QA"].exists)
    }

    func testAgendaCanUndoDeletionFromItsMenu() throws {
        try skipJustBeforeMidnight()
        openWithTimeToUndo()
        tab("Agenda")
        element("event.new").tap()
        let field = element("event.title")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        write("Clase de dibujo QA", in: field)
        save("event")
        let options = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "event.options.")).firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 20))
        options.tap()
        app.buttons["Eliminar"].firstMatch.tap()
        let undo = element("agenda.undoDelete")
        XCTAssertTrue(undo.waitForExistence(timeout: 20))
        XCTAssertFalse(options.exists)
        undo.tap()
        XCTAssertTrue(options.waitForExistence(timeout: 20))
        XCTAssertFalse(undo.exists)
        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        tab("Agenda")
        XCTAssertTrue(app.staticTexts["Clase de dibujo QA"].waitForExistence(timeout: 20))
    }

    func testNovaKeyboardNavigationAndEmptySend() {
        tab("Focus")
        XCTAssertFalse(element("nova.send").isEnabled)
        element("nova.input").tap()
        element("nova.input").typeText("Tengo que comprar pan")
        XCTAssertTrue(element("nova.send").isHittable)
        screenshot("Hilante con teclado")
        element("nova.send").tap()
        XCTAssertTrue(app.staticTexts["Tengo que comprar pan"].waitForExistence(timeout: 20))
        tab("Hoy")
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
        element("today.settings").tap()
        XCTAssertTrue(element("settings.close").waitForExistence(timeout: 20))
        screenshot("Ajustes")
        element("settings.close").tap()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
    }

    func testHomeSwipeDeleteUndoAndRestart() throws {
        try skipJustBeforeMidnight()
        openWithTimeToUndo()
        tab("Agenda")
        element("event.new").tap()
        let title = element("event.title")
        XCTAssertTrue(app.navigationBars["Nuevo evento"].waitForExistence(timeout: 20))
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        title.tap()
        // The medium sheet can expose its field while its presentation is
        // settling. Retry focus only; never retry typing or saving a mutation.
        if !app.keyboards.firstMatch.waitForExistence(timeout: 2) { title.tap() }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        title.typeText("Fútbol gesto QA")
        // Con el Mac cargado, las últimas letras llegan un momento después.
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Fútbol gesto QA"), object: title)
        XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 40), .completed, title.value as? String ?? "")
        element("event.save").tap()
        tab("Hoy")
        // The row identifier is inherited by its hour label and button.
        // Swipe the containing native cell, not the first 49-point text child.
        let row = app.cells.containing(NSPredicate(format: "label == %@", "Fútbol gesto QA")).firstMatch
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        // Resolve the row once. Following its moving frame throughout a drag
        // can turn the gesture into a long press on a busy simulator.
        func swipe(_ cell: XCUIElement, from: CGFloat, to: CGFloat) {
            let frame = cell.frame
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: frame.minX + frame.width * from, dy: frame.midY))
            let end = origin.withOffset(CGVector(dx: frame.minX + frame.width * to, dy: frame.midY))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.15)
        }
        let delete = app.buttons["Eliminar"].firstMatch
        let undo = app.buttons["today.undoDelete"].firstMatch
        swipe(row, from: 0.9, to: 0.52)
        if !delete.waitForExistence(timeout: 4), row.isHittable, !undo.exists {
            // Only retry revealing the menu. Never retry a deletion.
            swipe(row, from: 0.85, to: 0.48)
        }
        XCTAssertTrue(delete.waitForExistence(timeout: 20))
        delete.tap()
        // Screenshot capture on CI can take longer than the 10 s undo window.
        XCTAssertTrue(undo.waitForExistence(timeout: 20))
        undo.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertFalse(undo.exists)
        swipe(row, from: 0.98, to: 0.02)
        XCTAssertTrue(undo.waitForExistence(timeout: 20))
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
        XCTAssertFalse(inHome("Fútbol gesto QA").exists)
        tab("Agenda")
        XCTAssertTrue(app.staticTexts["Día libre"].waitForExistence(timeout: 20))
        XCTAssertFalse(inHome("Fútbol gesto QA").exists)
    }

    // MARK: - Avisos y alarmas de verdad

    /// Espera a que el iPhone entregue cada aviso: tarda unos minutos. Se corre
    /// aparte con `TEST_RUNNER_FOCUS_REAL_ALERTS=1`.
    ///
    /// Los Mac que corren iOS 17 y 18 son lentos: con un minuto, la hora pasaba antes
    /// de alcanzar a dar el permiso.
    private var minutesToAlert: Int { if #available(iOS 26.0, *) { return 1 } else { return 3 } }
    private var patience: TimeInterval { Double(minutesToAlert) * 60 + 90 }

    private func openForRealAlerts(_ extra: [String] = [], minutes: Int? = nil, answersIn seconds: Int = 1) throws -> XCUIApplication {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FOCUS_REAL_ALERTS"] == "1", "Tarda unos minutos: TEST_RUNNER_FOCUS_REAL_ALERTS=1")
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--real-alerts", "--notices-stay", "--nova-preview-flow", "--nova-preview-delay=\(seconds)", "--nova-preview-soon=\(minutes ?? minutesToAlert)"] + extra
        app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 40))
        return XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    private func ask(_ message: String, allowingIn system: XCUIApplication, firstTime: Bool = true) {
        // Recién encendido, un Mac de GitHub tarda en mostrar el teclado.
        for _ in 1...3 where !app.keyboards.firstMatch.exists {
            element("capture.input").tap()
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 20)
        }
        element("capture.input").typeText(message)
        element("capture.send").tap()
        let allow = system.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["Permitir", "Allow"])).firstMatch
        guard firstTime else { return }
        if allow.waitForExistence(timeout: 30) {
            screenshotOfThePhone("Permiso")
            allow.tap()
        }
    }

    private func screenshotOfThePhone(_ name: String, says element: XCUIElement? = nil) {
        if let element {
            let text = XCTAttachment(string: element.label)
            text.name = name; text.lifetime = .keepAlways
            add(text)
            // Existe antes de terminar de dibujarse.
            Thread.sleep(forTimeInterval: 1.2)
        }
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// El cartel de iOS y nada más: el widget también nombra la actividad. Uno nuevo en cada
    /// espera: con uno ya visto, cada mirada tarda hasta 10 segundos en GitHub y el cartel
    /// puede irse sin que nadie lo vea.
    private func banner(_ text: String, in system: XCUIApplication) -> XCUIElement {
        system.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'NotificationShortLookView' AND label CONTAINS[c] %@", text)).firstMatch
    }

    /// «No llegó» y «no lo vi» son fallas distintas: si no se ve el cartel, queda la foto del
    /// centro de notificaciones y lo que dice.
    private func waitForBanner(_ text: String, in system: XCUIApplication, _ when: String) -> XCUIElement? {
        let notice = banner(text, in: system)
        if notice.waitForExistence(timeout: patience) { return notice }
        system.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0))
            .press(forDuration: 0.1, thenDragTo: system.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8)))
        Thread.sleep(forTimeInterval: 2)
        let arrived = system.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).allElementsBoundByIndex.map(\.label)
        screenshotOfThePhone("Centro de notificaciones. \(when)")
        XCTFail("\(when): no se vio el cartel. En el centro de notificaciones: \(arrived)")
        return nil
    }

    /// El aviso de algo con hora es una tarjeta de Focus: dentro de la app, si está abierta; si no, en la isla o en la pantalla de
    /// bloqueo. Antes de iOS 26, con Focus cerrado es el cartel de siempre.
    private func waitForCard(_ text: String, in system: XCUIApplication, isOpen: Bool, _ when: String) -> XCUIElement? {
        if !isOpen { guard #available(iOS 26.0, *) else { return waitForBanner(text, in: system, when) } }
        let here = NSPredicate(format: "label CONTAINS[c] %@", text), place = isOpen ? element("alert.banner") : system
        let card = place.descendants(matching: .any).matching(here).firstMatch
        if card.waitForExistence(timeout: patience) { return card }
        screenshotOfThePhone("No llegó. \(when)")
        XCTFail("\(when): no llegó la tarjeta\n" + (isOpen ? app : system).debugDescription)
        return nil
    }

    /// La primera vez, el iPhone pregunta si Focus puede avisar. En iOS 17.5 Focus se cerró sola
    /// una vez justo después de aceptar.
    func testAllowingNotificationsKeepsFocusOpen() throws {
        let system = try openForRealAlerts()
        ask("Tengo que ir a buscar a mi hermano en \(minutesToAlert) minutos", allowingIn: system)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Te aviso a esa hora")).firstMatch.waitForExistence(timeout: 40))
        Thread.sleep(forTimeInterval: 5)
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// Sin decir «recuérdame»: «tengo que ir a buscar a mi hermano en 1 minuto».
    func testAnActivityReallyAlertsWithFocusOpenAndClosed() throws {
        // Primero el permiso, con una actividad que queda lejos: en iOS 17 la pieza que Xcode mete en la app se cae al volver
        // de la pregunta (`UITextInputSessionActionAnalytics`), y la prueba terminaba antes de llegar al aviso.
        var system = try openForRealAlerts(minutes: 30)
        ask("Tengo que ir a buscar a mi hermano en 30 minutos", allowingIn: system)
        system = try openForRealAlerts()
        ask("Tengo que ir a buscar a mi hermano en \(minutesToAlert) minutos", allowingIn: system, firstTime: false)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Te aviso a esa hora")).firstMatch.waitForExistence(timeout: 40))
        guard let notice = waitForCard("hermano QA", in: system, isOpen: true, "Con Focus abierto") else { return }
        screenshotOfThePhone("Aviso con Focus abierto", says: notice)
        XCTAssertFalse(banner("hermano QA", in: system).exists, "Un aviso, no dos")
        // Se marca ahí mismo, y queda marcada de verdad.
        element("alert.banner.done").tap()
        XCTAssertTrue(waitUntilGone(element("alert.banner"), timeout: 40))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Completaste'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)

        app.terminate()
        app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 40))
        ask("Tengo que ir a buscar a mi hermano en \(minutesToAlert) minutos", allowingIn: system, firstTime: false)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Te aviso a esa hora")).firstMatch.waitForExistence(timeout: 40))
        // Se cierra apenas lo dice: es lo que haría quien ya anotó lo suyo.
        XCUIDevice.shared.press(.home)
        app.terminate()
        guard let late = waitForCard("hermano QA", in: system, isOpen: false, "Con Focus cerrado") else { return }
        screenshotOfThePhone("Aviso con Focus cerrado", says: late)
    }

    /// Enviar y bloquear el iPhone sin esperar: la respuesta llega con Focus atrás y el aviso
    /// queda puesto igual.
    func testLeavingRightAfterSendingStillAlerts() throws {
        // Primero el permiso, con una actividad que queda lejos.
        var system = try openForRealAlerts(minutes: 30)
        ask("Tengo que ir a buscar a mi hermano en 30 minutos", allowingIn: system)
        // La respuesta espera a que Focus ya no esté a la vista, por lento que sea el Mac.
        system = try openForRealAlerts(["--nova-preview-away"], answersIn: 8)
        ask("Tengo que ir a buscar a mi hermano en \(minutesToAlert) minutos", allowingIn: system, firstTime: false)
        XCUIDevice.shared.press(.home)
        // Con Focus atrás el iPhone no deja poner la tarjeta: llega el cartel de siempre.
        guard let notice = waitForBanner("hermano QA", in: system, "Al salir sin esperar la respuesta") else { return }
        screenshotOfThePhone("Aviso después de salir sin esperar", says: notice)
    }

    /// Un consejo llega con Focus abierto y, al tocarlo, abre la tarea que anuncia.
    func testATipReallyArrivesAndOpensItsTask() throws {
        // El consejo sale después de los 30 segundos que `ask` espera el permiso. La actividad
        // va lejos: su propio aviso taparía el consejo.
        let system = try openForRealAlerts(["--tip-soon=45"], minutes: 30)
        ask("Tengo que ir a buscar a mi hermano en 30 minutos", allowingIn: system)
        guard let tip = waitForBanner("Tienes un rato libre", in: system, "Con Focus abierto") else { return }
        tip.tap()
        waitForTab("Tareas")
        XCTAssertTrue(element("task.title").waitForExistence(timeout: 20))
        XCTAssertEqual(element("task.title").value as? String, "Preparar la reunión QA")
        screenshotOfThePhone("Consejo tocado")
    }

    /// Lo mismo sin esperar al iPhone, y sin haber movido nunca «Recibir consejos».
    func testTappingATipOpensItsTask() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--tip-soon=0"]
        app.launch()
        waitForTab("Tareas")
        XCTAssertTrue(element("task.title").waitForExistence(timeout: 20))
        XCTAssertEqual(element("task.title").value as? String, "Preparar la reunión QA")
        screenshot("Consejo tocado")
    }

    private func waitForTab(_ title: String) {
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: app.tabBars.buttons[title])
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 40), .completed, title)
    }

    /// Antes de iOS 26 ninguna app puede poner alarmas: la actividad no promete que va a
    /// sonar con el iPhone en silencio. Desde iOS 26 depende del permiso: se prueban los dos
    /// casos, sin depender del que tenga este simulador.
    func testAnAlarmOnlyPromisesWhatThisIPhoneCanDo() throws {
        try skipJustBeforeMidnight()
        if #available(iOS 26.0, *) {
            // Una persona nueva: el iPhone todavía no le pregunta por las alarmas.
            let fresh = alarmNote(access: "notDetermined")
            XCTAssertTrue(fresh.contains("Suena aunque el iPhone esté en silencio"), fresh)
            let denied = alarmNote(access: "denied")
            XCTAssertTrue(denied.contains("Te llegará una notificación") && denied.contains("permite las alarmas de Focus en Ajustes"), denied)
            element("event.cancel").tap()
            // Agenda y Ajustes dicen lo mismo que la ficha.
            tab("Agenda")
            XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Despertar QA", "te llegará una notificación")).firstMatch
                .waitForExistence(timeout: 20), app.debugDescription)
            screenshot("Agenda con una alarma sin permiso")
            tab("Hoy")
            openSettings("settings.alerts", in: app)
            let hint = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "permite las alarmas de Focus en Ajustes del iPhone")).firstMatch
            for _ in 1...8 where !hint.exists { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(hint.waitForExistence(timeout: 20), app.debugDescription)
            screenshot("Ajustes con las alarmas sin permiso")
        } else {
            let note = alarmNote()
            XCTAssertTrue(note.contains("no suena con el iPhone en silencio"), note)
            XCTAssertTrue(app.switches["event.alarm"].exists, "También suena, aunque como notificación")
        }
    }

    /// Pide una alarma, la abre desde Hoy y devuelve lo que promete su ficha.
    private func alarmNote(access: String? = nil) -> String {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--nova-preview-flow", "--nova-preview-delay=1", "--nova-preview-soon=10", "--nova-preview-alarm"]
            + (access.map { ["--alarm-access=\($0)"] } ?? [])
        app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 30))
        element("capture.input").tap()
        element("capture.input").typeText("Despiértame en 10 minutos")
        element("capture.send").tap()
        let saved = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Despertar QA")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 40))
        screenshot("Hoy con una alarma \(access ?? "")")
        bringAboveTheBar(saved)
        saved.tap()
        XCTAssertTrue(app.navigationBars["Editar evento"].waitForExistence(timeout: 20), "Tocar la tarjeta abre la actividad\n" + app.debugDescription)
        let note = element("event.alertNote")
        for _ in 1...4 where !note.exists { app.swipeUp() }
        XCTAssertTrue(note.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Ficha de una alarma \(access ?? "")")
        return note.label
    }

    /// «Despiértame» suena como alarma, con «Posponer» y «Detener», también con los
    /// demás avisos apagados. Antes de iOS 26 llega como notificación y Focus lo dice.
    func testAnAlarmReallyRings() throws {
        let system = try openForRealAlerts(["--nova-preview-alarm", "--reminders-off"])
        guard #available(iOS 26.0, *) else {
            ask("Despiértame en \(minutesToAlert) minutos", allowingIn: system)
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "no suena con el iPhone en silencio")).firstMatch.waitForExistence(timeout: 40))
            // Con el iPhone bloqueado o en otra app, se repite hasta que la persona la toca.
            XCUIDevice.shared.press(.home)
            guard let notice = waitForBanner("deje de sonar", in: system, "Despiértame, antes de iOS 26") else { return }
            screenshotOfThePhone("Alarma como notificación", says: notice)
            XCTAssertTrue(waitUntilGone(notice, timeout: 28), "El cartel se esconde solo")
            guard let again = waitForBanner("deje de sonar", in: system, "Suena otra vez") else { return }
            screenshotOfThePhone("La alarma se repite", says: again)
            again.tap()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "Tocarla abre Focus")
            XCUIDevice.shared.press(.home)
            XCTAssertFalse(banner("deje de sonar", in: system).waitForExistence(timeout: 70), "Al tocarla deja de sonar")
            return
        }
        ask("Despiértame en 1 minuto", allowingIn: system)
        // Las notificaciones y las alarmas tienen cada una su permiso.
        let allow = system.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["Permitir", "Allow"])).firstMatch
        if allow.waitForExistence(timeout: 5) { screenshotOfThePhone("Permiso de alarmas"); allow.tap() }
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Suena como alarma")).firstMatch.waitForExistence(timeout: 20))
        XCUIDevice.shared.press(.home)
        let ringing = system.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Despertar QA")).firstMatch
        XCTAssertTrue(ringing.waitForExistence(timeout: 130), "Debe sonar")
        screenshotOfThePhone("La alarma", says: ringing)
        let tree = XCTAttachment(string: system.debugDescription)
        tree.name = "La alarma por dentro"; tree.lifetime = .keepAlways
        add(tree)
        // Sigue sonando hasta que la persona la detiene. Ese botón lo pone iOS.
        let stop = system.buttons.matching(NSPredicate(format: "label IN %@", ["Detener", "Parar", "Cerrar", "Stop", "Close"])).firstMatch
        Thread.sleep(forTimeInterval: 5)
        XCTAssertTrue(ringing.exists)
        stop.tap()
        XCTAssertTrue(waitUntilGone(stop, timeout: 20))
    }

    /// Pide «despiértame en 1 minuto» con las notificaciones y las alarmas permitidas, y espera a que suene.
    private func ringTheAlarmOfThePhone() throws -> (system: XCUIApplication, stop: XCUIElement) {
        guard #available(iOS 26.0, *) else { throw XCTSkip("La alarma del iPhone existe desde iOS 26") }
        let system = try openForRealAlerts(["--nova-preview-alarm"])
        ask("Despiértame en 1 minuto", allowingIn: system)
        let allow = system.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["Permitir", "Allow"])).firstMatch
        if allow.waitForExistence(timeout: 8) { screenshotOfThePhone("Segundo permiso"); allow.tap() }
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Suena como alarma")).firstMatch.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 2)
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(system.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Despertar QA")).firstMatch.waitForExistence(timeout: 130), "Debe sonar")
        return (system, system.buttons.matching(NSPredicate(format: "label IN %@", ["Detener", "Parar", "Cerrar", "Stop", "Close"])).firstMatch)
    }

    /// Si la alarma del iPhone falla o nadie la detiene, un minuto después avisa Focus.
    func testFocusAlertsWhenNobodyStopsTheAlarm() throws {
        let (system, stop) = try ringTheAlarmOfThePhone()
        let backup = system.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "deje de sonar")).firstMatch
        let arrived = backup.waitForExistence(timeout: 130)
        screenshotOfThePhone("El respaldo de la alarma")
        XCTAssertTrue(arrived, "Debe llegar el respaldo\n" + system.debugDescription)
        if stop.exists { stop.tap() }
    }

    /// Detenida a tiempo, no vuelve a molestar.
    func testStoppingTheAlarmAlsoRemovesItsBackup() throws {
        let (system, stop) = try ringTheAlarmOfThePhone()
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.tap()
        XCTAssertTrue(waitUntilGone(stop, timeout: 20))
        let backup = system.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "deje de sonar")).firstMatch
        let arrived = backup.waitForExistence(timeout: 140)
        screenshotOfThePhone("Después de detenerla")
        XCTAssertFalse(arrived, "Ya la detuvo")
    }

    func testCompactVoiceCanCancelPermissionsAndReturnToUnchangedDraft() {
        let input = element("capture.input")
        openKeyboard(in: input); input.typeText("Borrador para conservar")
        if app.buttons["Listo"].exists { app.buttons["Listo"].tap() }
        element("capture.voice").tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if system.alerts.firstMatch.waitForExistence(timeout: 3) {
            let deny = system.alerts.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'permitir' OR label CONTAINS[c] 'allow'")).firstMatch
            if deny.exists { deny.tap() }
        }
        // Sin permiso, o sin el español descargado, lo dice ahí mismo y se puede cerrar.
        let closes = app.buttons.matching(NSPredicate(format: "identifier IN {'voice.cancel', 'voice.dismiss'}")).firstMatch
        XCTAssertTrue(closes.waitForExistence(timeout: 20))
        screenshot("Dictado compacto")
        closes.tap()
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        XCTAssertEqual(input.value as? String, "Borrador para conservar")
    }

    /// «Libre»: los ratos de la semana y qué tarea cabe. De un toque queda agendada.
    func testFreeTimeShowsWhatFitsAndSchedulesIt() {
        tab("Tareas")
        element("task.new").tap()
        element("task.title").tap()
        write("Ordenar las fotos", in: element("task.title"))
        save("task")
        tab("Agenda")
        app.segmentedControls["agenda.mode"].buttons["Libre"].tap()
        XCTAssertTrue(element("agenda.free.summary").waitForExistence(timeout: 20))
        XCTAssertFalse(app.segmentedControls["agenda.mode"].buttons["Día"].exists)
        screenshot("Agenda, ratos libres")
        let schedule = app.buttons.matching(NSPredicate(format: "identifier == 'agenda.free.schedule' AND label BEGINSWITH 'Agendar Ordenar las fotos'")).firstMatch
        // Debajo de la barra para escribir, iOS lo da por tocable igual.
        func isCovered(_ button: XCUIElement) -> Bool { !button.isHittable || button.frame.maxY > element("capture.input").frame.minY }
        for _ in 1...6 where isCovered(schedule) { dragForm() }
        XCTAssertTrue(schedule.waitForExistence(timeout: 20))
        schedule.tap()
        XCTAssertTrue(waitUntilGone(schedule))
        // Un rato vacío abre un evento nuevo a esa hora.
        let gap = app.buttons.matching(identifier: "agenda.free.gap").firstMatch
        for _ in 1...6 where isCovered(gap) { dragForm() }
        gap.tap()
        XCTAssertTrue(element("event.title").waitForExistence(timeout: 20))
        element("event.cancel").tap()
    }

    /// Con letra muy grande, el día elegido se partía en dos («2» arriba y «6» abajo) y su semana quedaba más alta.
    func testTheChosenDayOfTheMonthIsAsTallAsTheRest() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--home-preview=activities", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        tab("Agenda")
        app.segmentedControls["agenda.mode"].buttons["Mes"].tap()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es")
        formatter.dateFormat = "MMMM"
        let days = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", " de " + formatter.string(from: Date())))
        let chosen = days.matching(NSPredicate(format: "selected == true")).firstMatch, other = days.matching(NSPredicate(format: "selected == false")).firstMatch
        // En un iPhone chico, con esa letra la grilla empieza más abajo de lo que se ve.
        for _ in 1...5 where !chosen.waitForExistence(timeout: 3) { dragForm() }
        XCTAssertTrue(chosen.exists)
        XCTAssertEqual(chosen.frame.height, other.frame.height, accuracy: 4, "\(chosen.label) y \(other.label)")
        screenshot("Mes con letra muy grande")
    }

    /// Las novedades llegan como mensajes, llevan a la conexión elegida y no vuelven a salir.
    func testTheNewsLeadToConnectingAnApp() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--whats-new", "--whats-new-until=78", "--connections-preview"]
        app.launch()
        XCTAssertTrue(element("news.next").waitForExistence(timeout: 20))
        XCTAssertTrue(element("news.close").isHittable, "Se puede cerrar desde la primera")
        turnNews(to: "news.choose", in: app)
        let todoist = element("news.todoist")
        XCTAssertTrue(todoist.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Tú eliges cuáles'")).firstMatch.waitForExistence(timeout: 20))
        screenshot("Novedades")
        XCTAssertFalse(element("news.gmail").exists, "Gmail no se anuncia hasta que funcione")
        XCTAssertTrue(todoist.isHittable)
        todoist.tap()
        let connect = element("connector.connect")
        XCTAssertTrue(connect.waitForExistence(timeout: 20))
        screenshot("Todoist, antes de conectar")
        for _ in 1...4 where !connect.isHittable { dragForm() }
        connect.tap()
        XCTAssertTrue(element("connector.connected").waitForExistence(timeout: 20))
        XCTAssertTrue(element("connector.count").label.contains("2 tareas"), app.debugDescription)
        screenshot("Todoist conectado")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Listo"].waitForExistence(timeout: 20))
        element("news.later").tap()
        XCTAssertTrue(waitUntilGone(element("news.choose")))
        XCTAssertTrue(element("capture.input").isHittable)
        tab("Agenda"); tab("Hoy")
        XCTAssertFalse(element("news.choose").waitForExistence(timeout: 3), "Se cuentan una sola vez")
    }

    /// Ajustes → Conexiones: conectar, ver qué leyó y desconectar.
    func testConnectionsInSettings() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--connections-preview"]
        app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
        openSettings("settings.connections", in: app)
        for id in ["calendar", "reminders", "todoist", "notion"] { XCTAssertTrue(element("connections.\(id)").waitForExistence(timeout: 20), id) }
        XCTAssertFalse(element("connections.gmail").exists)
        screenshot("Conexiones")
        element("connections.calendar").tap()
        XCTAssertTrue(element("connector.connect").waitForExistence(timeout: 20))
        screenshot("Conexión del calendario")
        app.navigationBars.buttons.firstMatch.tap()
        element("connections.reminders").tap()
        let connect = element("connector.connect")
        XCTAssertTrue(connect.waitForExistence(timeout: 20))
        for _ in 1...4 where !connect.isHittable { dragForm() }
        connect.tap()
        XCTAssertTrue(element("connector.connected").waitForExistence(timeout: 20))
        XCTAssertTrue(element("connector.count").label.contains("3 recordatorios"), app.debugDescription)
        let disconnect = element("connector.disconnect")
        for _ in 1...6 where !(disconnect.exists && disconnect.isHittable) { dragForm() }
        disconnect.tap()
        let confirm = app.alerts.buttons["Desconectar"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.alerts.buttons["Cancelar"].exists, "Siempre se puede volver atrás")
        screenshot("Desconectar pregunta antes")
        confirm.tap()
        XCTAssertTrue(element("connector.connect").waitForExistence(timeout: 20))
    }

    /// Al conectar Google Calendar, sus eventos se ven en Hoy y en Agenda, y la ficha dice de dónde vienen.
    func testGoogleCalendarShowsItsEvents() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--connections-preview", "--google-preview"]
        app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
        openSettings("settings.connections", in: app)
        XCTAssertTrue(element("connections.google").waitForExistence(timeout: 20))
        screenshot("Conexiones con Google Calendar")
        element("connections.google").tap()
        let connect = element("connector.connect")
        XCTAssertTrue(app.navigationBars["Google Calendar"].waitForExistence(timeout: 20))
        screenshot("Google Calendar, antes de conectar")
        // En un iPhone SE el botón queda más abajo y recién existe al llegar a él.
        for _ in 1...5 where !(connect.exists && connect.isHittable) { dragForm() }
        screenshot("Google Calendar, el botón")
        connect.tap()
        XCTAssertTrue(element("connector.connected").waitForExistence(timeout: 20))
        XCTAssertTrue(element("connector.count").label.contains("4 eventos próximos"), app.debugDescription)
        screenshot("Google Calendar conectado")
        app.terminate()
        // Al abrir otra vez ya están, sin esperar a que Google conteste.
        app.launchArguments = ["--ui-testing", "--connections-preview", "--google-preview"]
        app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 20))
        let event = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Llamada con Bruno'")).firstMatch
        XCTAssertTrue(event.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Hoy con Google Calendar")
        tab("Agenda")
        let inAgenda = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Llamada con Bruno'")).firstMatch
        XCTAssertTrue(inAgenda.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("Agenda con Google Calendar")
        inAgenda.tap()
        XCTAssertTrue(element("event.title").waitForExistence(timeout: 20))
        let origin = element("event.fromIPhone")
        for _ in 1...4 where !origin.exists { app.swipeUp() }
        XCTAssertTrue(origin.label.contains("Viene de Google Calendar"), origin.label)
        screenshot("Evento de Google Calendar")
    }

    /// Tras pasar de mes, tocar un día hacía saltar la cuadrícula a otro mes.
    func testTappingADayOfAnotherMonthKeepsThatMonth() {
        tab("Agenda")
        app.segmentedControls["agenda.mode"].buttons["Mes"].tap()
        let calendar = Calendar.current
        let next = calendar.date(byAdding: .month, value: 1, to: Date())!
        let format = DateFormatter()
        format.locale = Locale(identifier: "es_ES"); format.dateFormat = "MMMM yyyy"
        let header = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", format.string(from: next))).firstMatch
        element("agenda.nextMonth").tap()
        XCTAssertTrue(header.waitForExistence(timeout: 20))
        let tenth = calendar.date(bySetting: .day, value: 10, of: calendar.dateInterval(of: .month, for: next)!.start)!
        format.dateFormat = "d 'de' MMMM"
        let day = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", format.string(from: tenth))).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 20), app.debugDescription)
        day.tap()
        Thread.sleep(forTimeInterval: 1)
        screenshot("Mes siguiente con un día elegido")
        XCTAssertTrue(header.exists, "Sigue en el mes del día tocado")
        XCTAssertTrue(day.isSelected, app.debugDescription)
    }

    /// Con los avisos apagados, la ficha dejaba elegir uno sin decir que no iba a llegar.
    func testTheFormSaysThatAlertsAreOff() {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--reset-fixture", "--reminders-off"]
        app.launch()
        tab("Agenda")
        element("event.new").tap()
        XCTAssertTrue(element("event.title").waitForExistence(timeout: 20))
        let note = element("event.alertNote")
        for _ in 1...4 where !note.exists { app.swipeUp() }
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        XCTAssertTrue(note.label.contains("los avisos están apagados"), note.label)
        screenshot("Ficha con los avisos apagados")
        element("event.reminder").tap()
        let none = app.buttons["Sin aviso"]
        XCTAssertTrue(waitUntilHittable(none))
        none.tap()
        XCTAssertTrue(waitUntilGone(note), "Sin aviso no hay nada que advertir")
    }

    /// Pasar el inicio a la tarde dejaba el término en la mañana y «Guardar» apagado.
    func testMovingTheStartOfAnEventMovesItsEnd() {
        tab("Agenda")
        // Mañana, un evento nuevo parte a las 9:00 y termina a las 10:00.
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!
        element("agenda.day.\(Int(tomorrow.timeIntervalSince1970))").tap()
        element("event.new").tap()
        let title = element("event.title")
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        title.tap(); title.typeText("Cena QA\n")
        XCTAssertTrue(waitUntilGone(app.keyboards.firstMatch))
        waitForValue("Cena QA", in: title, "Sin un renglón de más.")
        let start = app.datePickers["event.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        start.buttons.element(boundBy: start.buttons.count - 1).tap()
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.element(boundBy: 1).waitForExistence(timeout: 20), app.debugDescription)
        // «a.m.» se escribe distinto en cada iOS, y con reloj de 24 horas no está.
        if wheels.count > 2, let morning = wheels.element(boundBy: 2).value as? String {
            wheels.element(boundBy: 2).adjust(toPickerWheelValue: "p" + morning.dropFirst())
        } else { wheels.element(boundBy: 0).adjust(toPickerWheelValue: "21") }
        screenshot("Inicio en la noche")
        // Fuera del selector, sobre la palabra «Inicio»: lo cierra sin mover nada.
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.width * 0.09, dy: start.frame.midY)).tap()
        XCTAssertTrue(waitUntilGone(wheels.firstMatch))
        XCTAssertFalse(element("event.dateError").waitForExistence(timeout: 3), "El término va con el inicio")
        XCTAssertTrue(element("event.save").isEnabled)
        screenshot("El término siguió al inicio")
        element("event.save").tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "event.edit.", "Cena QA")).firstMatch
            .waitForExistence(timeout: 20))
    }

    /// De 9 a 4 de la mañana: con un toque termina al otro día. Antes solo decía que estaba mal, y «Guardar» seguía apagado.
    func testAnEndAfterMidnightIsOneTap() {
        tab("Agenda")
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!
        element("agenda.day.\(Int(tomorrow.timeIntervalSince1970))").tap()
        element("event.new").tap()
        let title = element("event.title")
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        title.tap(); title.typeText("Turno QA\n")
        XCTAssertTrue(waitUntilGone(app.keyboards.firstMatch))
        let end = app.datePickers["event.end"]
        XCTAssertTrue(end.waitForExistence(timeout: 20))
        end.buttons.element(boundBy: end.buttons.count - 1).tap()
        let hour = app.pickerWheels.element(boundBy: 0)
        XCTAssertTrue(hour.waitForExistence(timeout: 20), app.debugDescription)
        hour.adjust(toPickerWheelValue: "4")
        let start = app.datePickers["event.start"]
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.width * 0.09, dy: start.frame.midY)).tap()
        XCTAssertTrue(waitUntilGone(app.pickerWheels.firstMatch))
        let fix = element("event.endNextDay")
        XCTAssertTrue(fix.waitForExistence(timeout: 20))
        XCTAssertFalse(element("event.save").isEnabled)
        screenshot("Termina antes de empezar")
        fix.tap()
        XCTAssertTrue(waitUntilGone(element("event.dateError")))
        XCTAssertTrue(element("event.save").isEnabled)
        screenshot("Termina al otro día")
        element("event.save").tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "event.edit.", "Turno QA")).firstMatch
            .waitForExistence(timeout: 20))
        screenshot("Turno que termina al otro día en Agenda")
    }

    /// Con el dedo sobre el formulario. `app.swipeUp()` parte más abajo de la mitad de
    /// la pantalla: en un iPhone chico eso es el teclado, y no mueve nada.
    private func dragForm() {
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.22)))
    }

    func testManualCategoriesKeepTheirTypesAndColorsAfterRestart() throws {
        try skipJustBeforeMidnight()
        let examples = [("Estudio QA", "Estudio"), ("Entrenamiento QA", "Entrenamiento"), ("Reunión QA", "Reunión")]
        tab("Agenda")
        for (name, category) in examples {
            element("event.new").tap()
            let title = element("event.title")
            XCTAssertTrue(title.waitForExistence(timeout: 20))
            title.tap()
            if !app.keyboards.firstMatch.waitForExistence(timeout: 2) { title.tap() }
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20))
            title.typeText(name)
            // Las dos formas de llegar a lo que tapa el teclado: «Listo» o mover el formulario.
            if category == "Estudio" {
                title.typeText("\n")
                XCTAssertTrue(waitUntilGone(app.keyboards.firstMatch), "«Listo» cierra el teclado")
                waitForValue(name, in: title, "Sin un renglón de más.")
            } else {
                dragForm()
                XCTAssertTrue(waitUntilGone(app.keyboards.firstMatch), "Mover el formulario cierra el teclado")
            }
            // Se busca en cada vuelta: al principio esa fila todavía no está dibujada.
            for _ in 1...3 where !element("event.section").isHittable { dragForm() }
            screenshot("Formulario de evento sin teclado, \(category)")
            let type = element("event.section")
            XCTAssertTrue(type.isHittable, app.debugDescription)
            type.tap()
            let option = app.buttons[category].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 15), app.debugDescription)
            option.tap()
            let chosen = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                (type.value as? String) == category || type.label.contains(category)
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [chosen], timeout: 15), .completed, app.debugDescription)
            element("event.save").tap()
            XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 20))
        }
        tab("Hoy")
        for (name, _) in examples { XCTAssertTrue(inHome(name).waitForExistence(timeout: 20)) }
        screenshot("Hoy con Estudio, Entrenamiento y Reunión")
        tab("Agenda")
        screenshot("Agenda con tres tipos explícitos")
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        XCTAssertTrue(element("capture.input").waitForExistence(timeout: 15))
        tab("Hoy")
        for (name, _) in examples { XCTAssertTrue(inHome(name).waitForExistence(timeout: 20)) }
        screenshot("Tres tipos conservados al reiniciar")
        for (name, category) in examples {
            // En un iPhone chico las últimas quedan bajo la barra para escribir.
            bringAboveTheBar(inHome(name))
            inHome(name).tap()
            XCTAssertTrue(app.navigationBars["Editar evento"].waitForExistence(timeout: 20))
            for _ in 0..<5 where !element("event.section").isHittable { app.swipeUp() }
            let type = element("event.section")
            XCTAssertTrue((type.value as? String) == category || type.label.contains(category), "El tipo elegido debe persistir")
            element("event.cancel").tap()
        }
    }

}

/// Opt-in by selecting this class on a physical device. It never inherits the
/// synthetic fixture setup or accepts permissions, enters text, or sends chat.
final class FocusPhysicalSmokeTests: XCTestCase {
    func testExistingHomeAndDictationCanBeOpenedAndCancelledWithoutChangingDraft() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Comprobación reservada al iPhone físico; no usa fixtures.")
        #else
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "me.usefocus.app")
        app.launchArguments = []
        if app.state == .notRunning { app.launch() } else { app.activate() }
        let today = app.tabBars.buttons["Hoy"]
        guard today.waitForExistence(timeout: 15) else {
            throw XCTSkip("Hoy no está disponible en la sesión actual; no se inicia sesión ni se cambia el modo de uso.")
        }
        today.tap()
        let input = app.textViews["capture.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        let originalDraft = input.value as? String
        let home = XCTAttachment(screenshot: app.screenshot())
        home.name = "iPhone Home — evidencia privada"; home.lifetime = .keepAlways
        add(home)
        let voice = app.buttons["capture.voice"]
        guard voice.isEnabled else { throw XCTSkip("Dictado no disponible mientras existe una operación en curso.") }
        voice.tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if system.alerts.firstMatch.waitForExistence(timeout: 3) {
            let cancel = system.alerts.buttons.matching(NSPredicate(format: "label == 'Cancelar' OR label == 'Cancel'")).firstMatch
            if cancel.exists { cancel.tap() }
            else { XCUIDevice.shared.press(.home) }
            throw XCTSkip("Apareció un permiso del sistema: no se aceptó ni rechazó automáticamente; dictado real pendiente.")
        }
        let cancel = app.buttons["voice.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 20))
        let dictating = XCTAttachment(screenshot: app.screenshot())
        dictating.name = "iPhone dictado — evidencia privada"; dictating.lifetime = .keepAlways
        add(dictating)
        cancel.tap()
        XCTAssertTrue(input.waitForExistence(timeout: 20))
        // A failed assertion must not print the user's draft into test logs.
        XCTAssertTrue((input.value as? String) == originalDraft, "Cancelar debe conservar el borrador previo.")
        #endif
    }
}
