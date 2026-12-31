import SwiftUI
import XCTest
@testable import Focus

/// El color a elección: que siempre se lea, que cambie en el momento y que cada ícono exista.
@MainActor
final class FocusPaletteTests: XCTestCase {
    private var before = FocusPalette.blue

    override func setUp() async throws { before = FocusPalette.saved }
    override func tearDown() async throws { FocusPalette.saved = before }

    /// Antes de iOS 26 cada color trae sus propios tonos: hay que pedirlos con ese ya puesto.
    private func resolved(_ color: @autoclosure () -> Color, _ palette: FocusPalette, dark: Bool) -> [CGFloat] {
        FocusPalette.saved = palette
        let traits = UITraitCollection { traits in
            traits.userInterfaceStyle = dark ? .dark : .light
            traits.focusPalette = palette
        }
        var (r, g, b, a) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        UIColor(color()).resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b]
    }

    private func contrast(_ one: [CGFloat], _ two: [CGFloat]) -> CGFloat {
        func light(_ color: [CGFloat]) -> CGFloat {
            let linear = color.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        let pair = [light(one), light(two)].sorted()
        return (pair[1] + 0.05) / (pair[0] + 0.05)
    }

    func testEveryColourIsReadableInBothAppearances() {
        for palette in FocusPalette.allCases {
            for dark in [false, true] {
                func seen(_ color: @autoclosure () -> Color) -> [CGFloat] { resolved(color(), palette, dark: dark) }
                FocusPalette.saved = palette
                let place = "\(palette.name), \(dark ? "oscuro" : "claro")"
                for ground in [Theme.Colors.background, Theme.Colors.surface, Theme.Colors.surfaceHigh, Theme.Colors.surfaceTinted] {
                    XCTAssertGreaterThanOrEqual(contrast(seen(Theme.Colors.focusAccent), seen(ground)), 4.5, place)
                    XCTAssertGreaterThanOrEqual(contrast(seen(Theme.Colors.novaAccent), seen(ground)), 4.5, place)
                }
                XCTAssertGreaterThanOrEqual(contrast(seen(Theme.Colors.textOnAccent), seen(Theme.Colors.focusAccent)), 4.5, place)
                XCTAssertGreaterThanOrEqual(contrast([1, 1, 1], seen(Theme.Colors.actionFill)), 4.5, place)
                XCTAssertGreaterThanOrEqual(contrast(seen(Theme.Colors.textPrimary), seen(Theme.Colors.surfaceTinted)), 7, place)
            }
        }
    }

    /// El botón blanco de un interruptor encendido tiene que distinguirse, y el interruptor, de su tarjeta.
    func testASwitchThatIsOnIsSeen() {
        XCTAssertEqual(FocusPalette.between(0xA7BBFF, 0x3355CE), 0x6D88E6)
        XCTAssertEqual(FocusPalette.between(0x000000, 0xFFFFFF), 0x7F7F7F)
        for palette in FocusPalette.allCases {
            for dark in [false, true] {
                let place = "\(palette.name), \(dark ? "oscuro" : "claro")", on = resolved(Theme.Colors.switchOn, palette, dark: dark)
                XCTAssertGreaterThanOrEqual(contrast([1, 1, 1], on), 2.8, place)
                XCTAssertGreaterThanOrEqual(contrast(on, resolved(Theme.Colors.surface, palette, dark: dark)), 4.5, place)
            }
        }
    }

    func testBlueIsExactlyTheOneFromBefore() {
        XCTAssertEqual(FocusPalette.blue.tones.accent.light, 0x3554CC)
        XCTAssertEqual(FocusPalette.blue.tones.accent.dark, 0xA7BBFF)
        XCTAssertEqual(FocusPalette.blue.tones.second.light, 0x7050BA)
        XCTAssertNil(FocusPalette.blue.iconName)
    }

    func testTheChoiceStaysAndAnUnknownOneIsBlue() {
        FocusPalette.saved = .coral
        XCTAssertEqual(FocusPalette.saved, .coral)
        WidgetBridge.defaults?.set("turquesa", forKey: "focus.palette")
        XCTAssertEqual(FocusPalette.saved, .blue, "Un color que esta versión no conoce")
    }

    func testTheColourChangesWithoutReopening() {
        XCTAssertNotEqual(resolved(Theme.Colors.focusAccent, .blue, dark: false), resolved(Theme.Colors.focusAccent, .rose, dark: false))
        XCTAssertEqual(resolved(Theme.Colors.sectionReunion, .blue, dark: false), resolved(Theme.Colors.sectionReunion, .rose, dark: false), "El de una actividad no cambia")
        XCTAssertEqual(resolved(Theme.Colors.danger, .blue, dark: true), resolved(Theme.Colors.danger, .coral, dark: true))
    }

    func testEveryIconExists() throws {
        let icons = try XCTUnwrap(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
        let others = try XCTUnwrap(icons["CFBundleAlternateIcons"] as? [String: Any])
        for palette in FocusPalette.allCases {
            if let name = palette.iconName { XCTAssertNotNil(others[name], name) }
            XCTAssertNotNil(UIImage(named: palette.previewName), palette.previewName)
        }
        XCTAssertEqual(others.count, FocusPalette.allCases.count - 1)
    }

    func testAnIconThatDidNotChangeIsNotShownAsChosen() async {
        struct Refused: Error {}
        var tries = 0
        let refusing = FocusLook { _ in tries += 1; throw Refused() }
        let changed = await refusing.chooseIcon(.sea)
        XCTAssertFalse(changed)
        XCTAssertEqual(tries, 3, "Insiste antes de decir que no se pudo")
        XCTAssertNotEqual(refusing.icon, .sea)
        // Desde iOS 26.1 el iPhone a veces contesta «no disponible por ahora» la primera vez.
        var isBusy = true
        let late = FocusLook { _ in defer { isBusy = false }; if isBusy { throw Refused() } }
        let atLast = await late.chooseIcon(.sea)
        XCTAssertTrue(atLast)
        XCTAssertEqual(late.icon, .sea)
        var asked: [String?] = []
        let look = FocusLook { asked.append($0) }
        let sea = await look.chooseIcon(.sea), again = await look.chooseIcon(.sea), blue = await look.chooseIcon(.blue)
        XCTAssertTrue(sea && again && blue)
        XCTAssertEqual(asked, ["AppIcon-sea", nil], "Elegir el que ya está puesto no molesta con el aviso del iPhone")
    }
}
