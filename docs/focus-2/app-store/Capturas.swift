import XCTest

/// Las capturas de la ficha del App Store. No corre con las demás pruebas: se agrega a FocusUITests solo para tomarlas (ver README.md).
/// Todo lo que se ve es inventado. Las que empiezan con «sembrada» usan lo que escribió `seed-demo-data.mjs`; por eso corren sin `--reset-fixture`.
final class Capturas: FocusUITestCase {
    private let app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = true }
    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    private func shot(_ title: String) {
        let attachment = XCTAttachment(data: app.screenshot().pngRepresentation, uniformTypeIdentifier: "public.png")
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }
    private func pause(_ seconds: Double = 1) { Thread.sleep(forTimeInterval: seconds) }

    /// El próximo martes: un día cualquiera de trabajo, igual que en `seed-demo-data.mjs`.
    private var tuesday: Int { (1...7).first { Calendar.current.component(.weekday, from: Calendar.current.date(byAdding: .day, value: $0, to: Date()) ?? Date()) == 3 } ?? 1 }

    /// `today`: con la fecha de verdad. Los nombres para contestar con un toque solo salen si lo que preguntó Focus es de hoy.
    private func launch(_ arguments: [String], seeded: Bool = false, look: String = "light", today: Bool = false) {
        app.terminate()
        app.launchArguments = ["--ui-testing", "--store-pictures", "--appearance=\(look)", "--home-hour=9.69", "--notice-seconds=90"]
            + (today ? [] : ["--home-day=\(tuesday)"]) + (seeded ? [] : ["--reset-fixture"]) + arguments
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 40), app.debugDescription)
        pause(2.5)
    }

    func testA_Hoy() { launch(["--home-preview=seeded"], seeded: true); shot("hoy") }
    func testB_HoyDeNoche() { launch(["--home-preview=seeded"], seeded: true, look: "dark"); shot("hoy-oscuro") }
    func testC_Agenda() {
        launch(["--home-preview=seeded"], seeded: true)
        openTab("Agenda", in: app); pause(2); shot("agenda")
        openTab("Tareas", in: app); pause(2); shot("tareas")
    }
    /// Tres cosas dichas de una vez, y lo que entendió Focus.
    func testD_Conversacion() {
        launch(["--home-preview=quiet", "--nova-preview-flow", "--nova-preview-delay=0.5"])
        openConversation(in: app)
        let input = app.textViews["nova.input"]
        openKeyboard(in: input)
        input.typeText("Mañana tengo dentista a las 4, el viernes almuerzo con Ana y hay que comprar el regalo de Paula")
        element("nova.send").tap()
        XCTAssertTrue(element("nova.proposal").waitForExistence(timeout: 30), app.debugDescription)
        pause(2); shot("conversacion")
    }
    /// La tabla de turnos de una foto: de quién, y solo los suyos.
    func testE_Turnos() {
        launch(["--home-preview=quiet", "--nova-preview-flow", "--nova-preview-delay=0.5", "--photo-preview=turnos"], today: true)
        element("capture.photo").tap()
        XCTAssertTrue(app.buttons["Elegir una foto"].waitForExistence(timeout: 20)); app.buttons["Elegir una foto"].tap()
        XCTAssertTrue(element("photo.send").waitForExistence(timeout: 120)); pause(1); shot("turnos-foto")
        element("photo.send").tap()
        let names = app.buttons.matching(identifier: "nova.answer")
        XCTAssertTrue(names.firstMatch.waitForExistence(timeout: 30), app.debugDescription); pause(1)
        names.element(boundBy: 0).tap()
        XCTAssertTrue(element("nova.proposal").waitForExistence(timeout: 30), app.debugDescription); pause(1.5); shot("turnos-hoy")
        openConversation(in: app); pause(2); shot("turnos-conversacion")
    }
    func testF_Encargos() {
        launch(["--home-preview=quiet", "--errand-preview", "--nova-preview-flow", "--nova-preview-delay=600"])
        openTab("Focus", in: app); pause(2); shot("encargos-portada")
        openDoor("errands", titled: "Encargos", in: app); pause(2); shot("encargos")
    }
    func testG_Ayudas() {
        launch(["--home-preview=quiet"])
        openTab("Focus", in: app); pause(1.5); shot("focus")
        openDoor("help", titled: "Ayudas", in: app); pause(2); shot("ayudas")
    }
}
