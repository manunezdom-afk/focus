import SwiftUI
import UIKit

/// El color de Focus, a elección de la persona: botones, marca y las luces del fondo. Los tonos de cada tipo de
/// actividad y los de aviso no cambian, porque ahí el color dice algo.
enum FocusPalette: String, CaseIterable, Identifiable {
    case blue, sea, forest, honey, coral, rose, graphite

    var id: String { rawValue }

    var name: String {
        switch self {
        case .blue: return "Azul"
        case .sea: return "Mar"
        case .forest: return "Bosque"
        case .honey: return "Miel"
        case .coral: return "Coral"
        case .rose: return "Rosa"
        case .graphite: return "Grafito"
        }
    }

    /// Cada tono en claro y en oscuro.
    struct Tones {
        let accent: (light: Int, dark: Int)
        let second: (light: Int, dark: Int)
        /// Fondo de los botones principales: siempre con letra blanca encima.
        let action: (Int, Int)
        /// Letra sobre el acento cuando está oscuro.
        let ink: Int
        let glow: (light: Int, dark: Int)
        let halo: (light: Int, dark: Int)
        let tint: (light: Int, dark: Int)
        /// Fondo de los botones secundarios.
        let quiet: (light: Int, dark: Int)
    }

    var tones: Tones {
        switch self {
        case .blue: return Tones(accent: (0x3554CC, 0xA7BBFF), second: (0x7050BA, 0xC3B4FF), action: (0x3355CE, 0x6450C5), ink: 0x111D40,
                                 glow: (0xC4D9FF, 0x203D88), halo: (0xE3D9FF, 0x413078), tint: (0xEAF0FF, 0x202C48), quiet: (0xEAF0FA, 0x252E43))
        case .sea: return Tones(accent: (0x0F6B80, 0x8FD8EA), second: (0x3A63B0, 0xAFC4FF), action: (0x116C82, 0x3F62B4), ink: 0x08262E,
                                glow: (0xBFE8F2, 0x114B5A), halo: (0xD3DFFF, 0x223A70), tint: (0xE3F4F8, 0x14313A), quiet: (0xE6F1F5, 0x20323C))
        case .forest: return Tones(accent: (0x1F6F54, 0x8FDDBB), second: (0x2F6A84, 0x9CCBE6), action: (0x1E7055, 0x2C6B84), ink: 0x0B2A1F,
                                   glow: (0xC3EADB, 0x14503D), halo: (0xD3E8F4, 0x1E4258), tint: (0xE6F5EF, 0x17352C), quiet: (0xE8F2EE, 0x21352F))
        case .honey: return Tones(accent: (0x7D5A0B, 0xF3CC7A), second: (0x8A4B22, 0xF0B48C), action: (0x7E590C, 0x8C4A20), ink: 0x322303,
                                  glow: (0xFBE5B4, 0x5A4212), halo: (0xF9DCC6, 0x5C3118), tint: (0xFAF2DF, 0x34290F), quiet: (0xF5EFE2, 0x342E22))
        case .coral: return Tones(accent: (0xB4442E, 0xFFB3A0), second: (0x9A4A72, 0xF2B3D0), action: (0xB5452F, 0xA0446E), ink: 0x3A120A,
                                  glow: (0xFFD6CA, 0x6B2A1C), halo: (0xF8DAE8, 0x5A2740), tint: (0xFDEEE9, 0x3B211C), quiet: (0xF9ECE8, 0x3A2A29))
        case .rose: return Tones(accent: (0xA83A72, 0xFFAFD3), second: (0x7A4BB0, 0xD3B5FF), action: (0xAB3B75, 0x7B49B3), ink: 0x3B0E26,
                                 glow: (0xFFD0E5, 0x6A2247), halo: (0xE9DBFF, 0x44296E), tint: (0xFCEBF3, 0x3A1F2E), quiet: (0xF8EAF1, 0x382835))
        case .graphite: return Tones(accent: (0x3F4A5E, 0xC9D2E3), second: (0x5D5870, 0xD2CCE4), action: (0x3D485C, 0x565169), ink: 0x1A2130,
                                     glow: (0xD7DEEA, 0x2F3A50), halo: (0xDFDCE9, 0x38344A), tint: (0xEDF0F5, 0x232B3A), quiet: (0xECEFF4, 0x282F3C))
        }
    }

    /// El ícono que hace juego. `nil`: el de siempre.
    var iconName: String? { self == .blue ? nil : "AppIcon-\(rawValue)" }
    /// La imagen de ese ícono para elegirlo dentro de Focus.
    var previewName: String { "IconPreview-\(rawValue)" }

    var accent: Color { Self.color(tones.accent) }
    var second: Color { Self.color(tones.second) }

    /// El acento en un color fijo, para lo que el iPhone guarda por su cuenta: una alarma.
    var fixedAccent: Color {
        let tone = tones.accent.dark
        return Color(red: Double((tone >> 16) & 0xFF) / 255, green: Double((tone >> 8) & 0xFF) / 255, blue: Double(tone & 0xFF) / 255)
    }

    private static func color(_ tone: (light: Int, dark: Int)) -> Color {
        Color(uiColor: UIColor { rgb($0.userInterfaceStyle == .dark ? tone.dark : tone.light) })
    }

    /// El tono a mitad de camino entre dos.
    static func between(_ one: Int, _ other: Int) -> Int {
        [16, 8, 0].reduce(0) { tone, shift in
            // En Swift `<<` va antes que `/`: sin separarlos, el tono salía azul puro.
            let half = (((one >> shift) & 0xFF) + ((other >> shift) & 0xFF)) / 2
            return tone | (half << shift)
        }
    }

    static func rgb(_ value: Int) -> UIColor {
        UIColor(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    /// Lo que tiene que mirar una vista de UIKit que pinta sus propios colores.
    static var traits: [UITrait] { [UITraitUserInterfaceStyle.self, FocusPaletteTrait.self] }

    // MARK: El que está puesto

    private static let key = "focus.palette"
    /// Los widgets leen el mismo valor.
    static var saved: FocusPalette {
        get { (WidgetBridge.defaults?.string(forKey: key)).flatMap(FocusPalette.init(rawValue:)) ?? .blue }
        set {
            WidgetBridge.defaults?.set(newValue.rawValue, forKey: key)
            current = newValue
        }
    }
    /// El mismo, a mano: `Theme` lo pregunta cada vez que dibuja algo en iOS 17 y 18.
    private(set) static var current = saved
}

// MARK: - Que cambie en vivo

/// El color viaja con la pantalla, como el modo oscuro: al cambiarlo, todo lo que lo usa se vuelve a pintar solo.
private struct FocusPaletteTrait: UITraitDefinition {
    static let defaultValue = FocusPalette.saved
    static let affectsColorAppearance = true
    static let name = "Color de Focus"
    static let identifier = "me.usefocus.palette"
}

extension UITraitCollection {
    var focusPalette: FocusPalette { self[FocusPaletteTrait.self] }
}

extension UIMutableTraits {
    var focusPalette: FocusPalette {
        get { self[FocusPaletteTrait.self] }
        set { self[FocusPaletteTrait.self] = newValue }
    }
}

private struct FocusPaletteKey: UITraitBridgedEnvironmentKey {
    static let defaultValue = FocusPalette.saved
    static func read(from traits: UITraitCollection) -> FocusPalette { traits.focusPalette }
    static func write(to traits: inout UIMutableTraits, value: FocusPalette) { traits.focusPalette = value }
}

extension EnvironmentValues {
    var focusPalette: FocusPalette {
        get { self[FocusPaletteKey.self] }
        set { self[FocusPaletteKey.self] = newValue }
    }
}
