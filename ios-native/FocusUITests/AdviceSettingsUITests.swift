import XCTest

final class AdviceSettingsUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testEmptyHomeIsQuietAndTopicPersistsWithoutEnablingNotifications() {
        launch("empty")
        XCTAssertTrue(app.descendants(matching: .any)["today.priority.empty"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["today.advice.enable"].exists)
        openAdviceSettings()
        let toggle = app.switches["settings.advice"].firstMatch
        XCTAssertEqual(toggle.value as? String, "0")
        let picker = app.buttons["settings.adviceTopic"].firstMatch
        reveal(picker)
        picker.tap()
        app.buttons["Compromisos seguidos"].tap()
        let interest = app.buttons["settings.adviceInterest"].firstMatch
        reveal(interest)
        interest.tap()
        app.buttons["Estudio"].tap()
        let screen = XCTAttachment(screenshot: app.screenshot())
        screen.name = "Ajustes de consejos con Estudio seleccionado"
        screen.lifetime = .keepAlways
        add(screen)
        app.terminate()

        launch("empty", reset: false)
        openAdviceSettings()
        reveal(picker)
        XCTAssertTrue([picker.label, picker.value as? String ?? ""].joined(separator: " ").contains("Compromisos seguidos"))
        reveal(interest)
        XCTAssertTrue([interest.label, interest.value as? String ?? ""].joined(separator: " ").contains("Estudio"))
        XCTAssertEqual(toggle.value as? String, "0")
    }

    func testContextualInvitationCanBeDismissedAcrossLaunches() {
        launch("one")
        let dismiss = app.buttons["today.advice.dismiss"]
        reveal(dismiss)
        dismiss.tap()
        XCTAssertTrue(dismiss.waitForNonExistence(timeout: 5))
        app.terminate()

        launch("one", reset: false)
        let pending = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "today.priority.task.open.")).firstMatch
        XCTAssertTrue(pending.waitForExistence(timeout: 8))
        app.swipeUp()
        XCTAssertFalse(app.buttons["today.advice.enable"].exists)
    }

    #if targetEnvironment(simulator)
    func testOptInAcceptsSystemPermissionAndCanBeTurnedOffIndependently() {
        launch("one")
        app.buttons["today.settings"].tap()
        let manual = app.switches["settings.reminders"].firstMatch
        reveal(manual)
        let prior = manual.value as? String
        XCTAssertNotNil(prior)
        app.buttons["settings.close"].tap()
        let enable = app.buttons["today.advice.enable"]
        reveal(enable)
        enable.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons.matching(NSPredicate(
            format: "label IN %@", ["Allow", "Permitir"]
        )).firstMatch
        let firstPermission = allow.waitForExistence(timeout: 5)
        if firstPermission { allow.tap() }
        let evidence = XCTAttachment(string: firstPermission
            ? "Se aceptó el primer permiso de iOS desde la invitación en Hoy."
            : "No apareció el diálogo de iOS. Se comprueba a continuación que los consejos quedaron activos.")
        evidence.lifetime = .keepAlways
        add(evidence)
        XCTAssertTrue(enable.waitForNonExistence(timeout: 8))
        openAdviceSettings()
        let toggle = app.switches["settings.advice"].firstMatch
        XCTAssertEqual(toggle.value as? String, "1")
        // SwiftUI exposes the full Form row as a switch. Touch its trailing
        // control, which is where a person would turn off the setting.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.5)).tap()
        let off = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in toggle.value as? String == "0" }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [off], timeout: 5), .completed)
        app.buttons["settings.close"].tap()
        app.buttons["today.settings"].tap()
        reveal(manual)
        XCTAssertEqual(manual.value as? String, prior)
    }
    #endif

    private func launch(_ scenario: String, reset: Bool = true) {
        app.launchArguments = ["--ui-testing", "--home-preview=" + scenario]
        if reset { app.launchArguments.append("--reset-fixture") }
        app.launch()
        XCTAssertTrue(app.buttons["today.settings"].waitForExistence(timeout: 15))
    }

    private func openAdviceSettings() {
        app.buttons["today.settings"].tap()
        reveal(app.switches["settings.advice"].firstMatch)
    }

    private func reveal(_ element: XCUIElement) {
        for _ in 0..<6 where !element.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable)
    }
}
