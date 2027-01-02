import SwiftUI

// Este archivo se compila en la app y en la extensión de widgets.

/// Cómo se ve un aviso de Focus: el dibujo en un círculo, qué es, a qué hora y, a la derecha, cuánto falta o el botón para
/// marcarlo. Todo en el color que la persona eligió. Es la misma en la pantalla de bloqueo, en la isla y en los ejemplos de la app.
struct AlertCardView<Trailing: View>: View {
    let title: String
    let detail: String
    let symbol: String
    var iconSize: CGFloat = 44
    /// Hasta dónde crece un nombre largo cuando el botón va abajo. En la pantalla de bloqueo no cabe más.
    var lines = 2
    /// «Lleva toalla y lentes»: lo que hay que alcanzar a leer antes de salir.
    var note: String?
    @ViewBuilder var trailing: Trailing

    /// Lo primero que cabe entero: el nombre en una línea, en dos o, en un iPhone angosto, con el botón abajo. Nunca «Regar…» porque
    /// el botón ocupa su lugar.
    var body: some View {
        let less = AlertCardDetail.short(detail).map { [$0] } ?? detail.components(separatedBy: " · ")
        VStack(alignment: .leading, spacing: 7) {
            ViewThatFits(in: .horizontal) {
                beside([title], [detail])
                if less != [detail] { beside([title], less) }
                if let halves = AlertCardDetail.halves(title) { beside(halves, less) }
                VStack(alignment: .leading, spacing: note == nil ? 12 : 8) {
                    HStack(spacing: 14) {
                        AlertCardIcon(symbol: symbol, size: iconSize)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).font(.headline).lineLimit(lines).minimumScaleFactor(0.85)
                            AlertCardDetail(text: detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    trailing.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            // A todo el ancho que dejan las palabras de arriba: así cabe en uno o dos renglones.
            if let note { Text(note).font(.subheadline).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true).padding(.leading, iconSize + 14) }
        }
    }

    private func beside(_ name: [String], _ detail: [String]) -> some View {
        HStack(spacing: 14) {
            AlertCardIcon(symbol: symbol, size: iconSize)
            VStack(alignment: .leading, spacing: 2) {
                rows(name).font(.headline).accessibilityElement(children: .ignore).accessibilityLabel(title)
                rows(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
    }

    private func rows(_ texts: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) { ForEach(Array(texts.enumerated()), id: \.offset) { Text($0.element).lineLimit(1) } }
    }
}

/// «Hoy, 20:00», «Ahora · 8:00». Si no cabe en una línea no se corta: «Ahora · 8:00» queda en «Ahora», y «Hoy, 11:00 · llegar a las
/// 10:45» pasa a dos.
struct AlertCardDetail: View {
    let text: String

    /// Lo que se puede decir más corto sin perder nada: la hora de algo que es ahora.
    static func short(_ text: String) -> String? {
        let parts = text.components(separatedBy: " · ")
        return parts.count == 2 && parts[1].first?.isNumber == true ? parts[0] : nil
    }

    /// «Llevar los libros a la biblioteca» → «Llevar los libros» y «a la biblioteca»: las dos mitades más parejas.
    static func halves(_ title: String) -> [String]? {
        let words = title.split(separator: " ")
        guard words.count > 1 else { return nil }
        return (1..<words.count).map { [words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")] }
            .min { max($0[0].count, $0[1].count) < max($1[0].count, $1[1].count) }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text).lineLimit(1)
            if let short = Self.short(text) { Text(short).lineLimit(1) }
            Text(text.replacingOccurrences(of: " · ", with: "\n")).lineLimit(2).minimumScaleFactor(0.8)
        }
    }
}

struct AlertCardIcon: View {
    @Environment(\.cardPalette) private var palette
    let symbol: String
    var size: CGFloat = 44

    var body: some View {
        AlertCardSymbol(name: symbol, size: size * 0.44)
            .foregroundStyle(palette.cardAccent)
            .frame(width: size, height: size)
            .background(palette.cardAccent.opacity(0.18), in: Circle())
            .accessibilityHidden(true)
    }
}

/// El dibujo de lo que es, del tamaño de una letra.
struct AlertCardSymbol: View {
    let name: String
    var size: CGFloat = 16

    var body: some View {
        // El iPhone no trae una muela: es la misma que se ve en Hoy.
        if name == ActivityArt.dentist.symbol {
            Tooth().stroke(style: StrokeStyle(lineWidth: size * 0.09, lineJoin: .round)).frame(width: size, height: size * 1.1)
        } else {
            // Los dibujos anchos (tres personas, un billete) se achican: no llegan al borde del círculo.
            ViewThatFits(in: .horizontal) {
                ForEach([1, 0.86, 0.72, 0.6], id: \.self) { Image(systemName: name).font(.system(size: size * $0, weight: .medium)) }
            }
            .frame(maxWidth: size * 1.5)
        }
    }
}

struct Tooth: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y) }
        return Path { path in
            path.move(to: at(0.5, 0.19))
            path.addCurve(to: at(0.9, 0.34), control1: at(0.66, 0.04), control2: at(0.9, 0.08))
            path.addCurve(to: at(0.72, 0.93), control1: at(0.9, 0.58), control2: at(0.8, 0.93))
            path.addCurve(to: at(0.5, 0.62), control1: at(0.62, 0.93), control2: at(0.62, 0.62))
            path.addCurve(to: at(0.28, 0.93), control1: at(0.38, 0.62), control2: at(0.38, 0.93))
            path.addCurve(to: at(0.1, 0.34), control1: at(0.2, 0.93), control2: at(0.1, 0.58))
            path.addCurve(to: at(0.5, 0.19), control1: at(0.1, 0.08), control2: at(0.34, 0.04))
            path.closeSubpath()
        }
    }
}

/// «En 9 min», en el color de la persona.
struct AlertCardTint: ViewModifier {
    @Environment(\.cardPalette) private var palette
    func body(content: Content) -> some View { content.foregroundStyle(palette.cardAccent) }
}

/// «Ya las regué»: relleno con el color de la persona y la letra que se lee encima. Tocado queda vacío y dice «Hecho», del mismo ancho:
/// en la tarjeta no salta nada.
struct AlertCardPill: View {
    @Environment(\.cardPalette) private var palette
    let text: String
    var isOn = false

    var body: some View {
        ZStack {
            Text(text).foregroundStyle(palette.onCardAccent).opacity(isOn ? 0 : 1).accessibilityHidden(isOn)
            HStack(spacing: 5) {
                Image(systemName: "checkmark").imageScale(.small)
                Text("Hecho")
            }
            .foregroundStyle(palette.cardAccent).opacity(isOn ? 1 : 0).accessibilityHidden(!isOn)
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .padding(.horizontal, 15)
        .frame(minHeight: 36)
        .background(palette.cardAccent.opacity(isOn ? 0.18 : 1), in: Capsule())
        .contentShape(Capsule())
    }
}

/// Oscura y un poco transparente, con cualquier fondo de pantalla y también en claro: ahí el color de la persona es el que resalta.
enum AlertCardLook {
    static let ink = Color(uiColor: FocusPalette.rgb(0x15171D))
    static let edge = Color.white.opacity(0.12)
}

/// La tarjeta dentro de la app, igual que en la pantalla de bloqueo. Allá el fondo lo pone el iPhone.
struct AlertCardSurface: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return content
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 15)
            .background(AlertCardLook.ink.opacity(0.94), in: shape)
            .overlay { shape.strokeBorder(AlertCardLook.edge, lineWidth: 1) }
            .environment(\.colorScheme, .dark)
    }
}

private struct CardPaletteKey: EnvironmentKey {
    /// El elegido en Ajustes, leído de donde también lo leen los widgets.
    static var defaultValue: FocusPalette { .saved }
}

extension EnvironmentValues {
    var cardPalette: FocusPalette {
        get { self[CardPaletteKey.self] }
        set { self[CardPaletteKey.self] = newValue }
    }
}

extension FocusPalette {
    var cardAccent: Color { Self.color(tones.accent) }
    /// En claro el color es oscuro y la letra va blanca; en oscuro es al revés.
    var onCardAccent: Color { Self.color((0xFFFFFF, tones.ink)) }

    private static func color(_ tone: (light: Int, dark: Int)) -> Color {
        Color(uiColor: UIColor { rgb($0.userInterfaceStyle == .dark ? tone.dark : tone.light) })
    }
}
