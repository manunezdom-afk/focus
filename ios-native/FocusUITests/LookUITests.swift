import XCTest

/// Focus en el color de cada persona: elegirlo en Ajustes, verlo en todas las pestañas y que siga al volver a abrir.
final class LookUITests: FocusUITestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ arguments: [String], reset: Bool = true) {
        app.launchArguments = ["--ui-testing"] + (reset ? ["--reset-fixture"] : []) + arguments
        app.launch()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 30))
    }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func option(_ name: String, _ id: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", id, name)).firstMatch
    }

    /// Cuánto más rojo que azul se ve algo en la pantalla: con Azul da negativo y con Coral, positivo.
    private func warmth(_ element: XCUIElement) -> Int {
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { bytes in
            guard let image = element.screenshot().image.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return Int(pixel[0]) - Int(pixel[2])
    }

    private func openLook() {
        app.buttons["today.settings"].tap()
        XCTAssertTrue(app.buttons["settings.close"].waitForExistence(timeout: 20))
        let row = app.descendants(matching: .any).matching(identifier: "settings.look").firstMatch
        // Con el marco basta: preguntar si se puede tocar mientras la lista se mueve a veces falla.
        for _ in 0..<24 {
            if row.exists, row.frame.minY > app.frame.height * 0.15, row.frame.maxY < app.frame.height * 0.9 { break }
            app.swipeUp(velocity: .slow)
        }
        Thread.sleep(forTimeInterval: 0.6)
        row.tap()
        XCTAssertTrue(option("Coral", "look.color").waitForExistence(timeout: 20), app.debugDescription)
    }

    func testAColourIsChosenAndStays() {
        launch(["--home-preview=activities"])
        XCTAssertLessThan(warmth(app.buttons["today.settings"]), 0, "Azul, el de siempre")
        openLook()
        XCTAssertTrue(option("Azul", "look.color").isSelected)
        shot("Tu estilo")
        option("Coral", "look.color").tap()
        XCTAssertTrue(option("Coral", "look.color").isSelected)
        XCTAssertFalse(option("Azul", "look.color").isSelected)
        Thread.sleep(forTimeInterval: 0.6)
        shot("Tu estilo, coral")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["settings.close"].tap()
        XCTAssertTrue(app.textViews["capture.input"].waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 0.8)
        shot("Hoy, coral")
        XCTAssertGreaterThan(warmth(app.buttons["today.settings"]), 0, "Lo que ya estaba dibujado también cambia, sin volver a abrir")
        openTab("Agenda", in: app)
        shot("Agenda, coral")
        openTab("Focus", in: app)
        shot("Focus, coral")
        app.terminate()

        launch(["--home-preview=activities"], reset: false)
        shot("Hoy al volver a abrir, coral")
        XCTAssertGreaterThan(warmth(app.buttons["today.settings"]), 0)
        openLook()
        XCTAssertTrue(option("Coral", "look.color").isSelected, "Sigue el que eligió")
    }

    func testTheIconMatches() {
        launch([])
        openLook()
        let sea = option("Mar", "look.icon")
        for _ in 0..<4 where !sea.exists || !sea.isHittable { app.swipeUp(velocity: .slow) }
        shot("Los íconos")
        sea.tap()
        closeIconAlert()
        let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: sea)
        XCTAssertEqual(XCTWaiter.wait(for: [chosen], timeout: 20), .completed)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "En la pantalla de inicio"; picture.lifetime = .keepAlways; add(picture)
        app.activate()
        let blue = option("Azul", "look.icon")
        XCTAssertTrue(blue.waitForExistence(timeout: 20))
        blue.tap()
        closeIconAlert()
    }

    /// El aviso del iPhone al cambiar el ícono. Según la versión, sale de Focus o de la pantalla de inicio.
    private func closeIconAlert(line: UInt = #line) {
        let places = [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")]
        func button() -> XCUIElement? { places.map { $0.alerts.buttons.firstMatch }.first { $0.exists } }
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in button() != nil }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 20), .completed, "El aviso del iPhone", line: line)
        button()?.tap()
    }

    func testEveryColourInDarkAndWithLargeText() {
        for palette in ["sea", "forest", "honey", "rose", "graphite"] {
            launch(["--home-preview=activities", "--appearance=dark", "--palette=\(palette)"])
            shot("Hoy oscuro, \(palette)")
            app.terminate()
        }
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        openLook()
        shot("Tu estilo, letra grande")
    }
}
