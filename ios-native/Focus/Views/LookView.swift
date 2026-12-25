import SwiftUI
import UIKit
import WidgetKit

/// El color y el ícono que la persona eligió. El color cambia en toda la app en el momento, sin volver a abrirla.
@MainActor
final class FocusLook: ObservableObject {
    static let shared = FocusLook()
    @Published private(set) var palette: FocusPalette
    @Published private(set) var icon: FocusPalette
    /// Cambia con el color solo donde lo ya dibujado no se pinta de nuevo por su cuenta, iOS 17 y 18: va en el `.id` de lo que
    /// haya que dibujar otra vez (`redrawn(for:)`). **Siempre adentro de un `NavigationStack`, nunca alrededor**: en iOS 17, volver a
    /// crear una barra de navegación que se está viendo cierra la app (visto el 25-12-2026).
    var redraw: FocusPalette? {
        if #available(iOS 26.0, *) { return nil }
        return palette
    }
    private let changeIcon: (String?) async throws -> Void

    init(changeIcon: @escaping (String?) async throws -> Void = { try await UIApplication.shared.setAlternateIconName($0) }) {
        self.changeIcon = changeIcon
        palette = .saved
        icon = FocusPalette.allCases.first { $0.iconName == UIApplication.shared.alternateIconName } ?? .blue
    }

    func choose(_ palette: FocusPalette) {
        guard palette != self.palette else { return }
        self.palette = palette
        FocusPalette.saved = palette
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.traitOverrides.focusPalette = palette }
        }
        WidgetCenter.shared.reloadAllTimelines()
        // En iOS 17 una vista puede alcanzar a dibujarse con el color de antes mientras este cambia, y quedarse así:
        // se le avisa otra vez, ya con el nuevo.
        if redraw != nil { DispatchQueue.main.async { self.objectWillChange.send() } }
    }

    /// El iPhone muestra su propio aviso al cambiarlo. `false` si no se pudo.
    @discardableResult
    func chooseIcon(_ icon: FocusPalette) async -> Bool {
        guard icon != self.icon else { return true }
        // Desde iOS 26.1 el iPhone a veces contesta «no disponible por ahora» y al rato sí lo cambia.
        for wait in [0, 600, 1500] {
            if wait > 0 { try? await Task.sleep(for: .milliseconds(wait)) }
            do {
                try await changeIcon(icon.iconName)
                self.icon = icon
                return true
            } catch { continue }
        }
        return false
    }
}

extension View {
    /// Se dibuja otra vez al cambiar el color, sin animarlo: lo de antes y lo nuevo no conviven.
    func redrawn(for look: FocusLook) -> some View {
        id(look.redraw).transaction(value: look.redraw) { $0.animation = nil }
    }
}

/// El color de Focus y su ícono en la pantalla de inicio.
struct LookView: View {
    @ObservedObject private var look = FocusLook.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var iconFailed = false

    private var columns: [GridItem] { [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 110 : 72), spacing: 12)] }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 22) {
                    FocusOrbits(size: 92)
                        .id(look.redraw)
                        .accessibilityHidden(true)
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(FocusPalette.allCases) { colour($0) }
                    }
                }
                .padding(.vertical, 12)
            } header: {
                Text("Color")
            } footer: {
                Text("Cambia los botones, la marca y las luces del fondo. El color de cada tipo de actividad sigue igual.")
            }
            Section {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(FocusPalette.allCases) { iconChoice($0) }
                }
                .padding(.vertical, 10)
            } header: {
                Text("Ícono")
            } footer: {
                Text(iconFailed ? "El iPhone no dejó cambiar el ícono. Prueba otra vez y, si sigue igual, reinicia el iPhone." : "Así se ve Focus en tu pantalla de inicio.")
            }
        }
        .scrollContentBackground(.hidden)
        .background { FocusAmbientBackground(intensity: 0.5).id(look.redraw) }
        .navigationTitle("Color e ícono")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func colour(_ palette: FocusPalette) -> some View {
        choice(palette.name, isOn: look.palette == palette, id: "look.color") {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { look.choose(palette) }
            HapticManager.shared.tick()
        } picture: {
            Circle()
                .fill(LinearGradient(colors: [palette.accent, palette.second], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 44, height: 44)
        }
    }

    private func iconChoice(_ palette: FocusPalette) -> some View {
        choice(palette.name, isOn: look.icon == palette, id: "look.icon") {
            Task { iconFailed = !(await look.chooseIcon(palette)) }
        } picture: {
            Image(palette.previewName).resizable().scaledToFit()
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 13.5, style: .continuous))
        }
    }

    private func choice<Picture: View>(_ name: String, isOn: Bool, id: String, action: @escaping () -> Void, @ViewBuilder picture: () -> Picture) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                picture()
                    .padding(4)
                    .overlay { if isOn { RoundedRectangle(cornerRadius: id == "look.icon" ? 17 : 26, style: .continuous).strokeBorder(Theme.Colors.focusAccent, lineWidth: 2) } }
                Text(name).font(.caption).foregroundStyle(isOn ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        // En una fila de lista, sin esto tocar una elige todas.
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(id)
    }
}
