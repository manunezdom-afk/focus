import SwiftUI
import UIKit

/// El dibujo de una actividad, junto a su nombre: tres personas en una reunión, una pelota en
/// el fútbol. Línea fina, chico, de un color apagado y quieto (así los pidió el dueño).
struct ActivityArtView: View {
    let art: ActivityArt
    var tint: Color
    var size: CGFloat = 22

    var body: some View {
        ActivityArtCanvas(art: art, tint: Self.quiet(tint))
            .frame(width: size, height: size)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Casi el gris de los textos secundarios, con un toque del color: varios colores vivos
    /// juntos en una lista pesaban más que los nombres.
    static func quiet(_ tint: Color) -> UIColor {
        let color = UIColor(tint), gray = UIColor(Theme.Colors.textSecondary)
        return UIColor { traits in
            var from = (r: CGFloat(0), g: CGFloat(0), b: CGFloat(0), a: CGFloat(0)), to = from
            gray.resolvedColor(with: traits).getRed(&from.r, green: &from.g, blue: &from.b, alpha: &from.a)
            color.resolvedColor(with: traits).getRed(&to.r, green: &to.g, blue: &to.b, alpha: &to.a)
            func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * 0.38 }
            return UIColor(red: mix(from.r, to.r), green: mix(from.g, to.g), blue: mix(from.b, to.b), alpha: 1)
        }
    }
}

extension ActivityArt {
    /// `other`: el color del tipo de actividad, para lo que no tiene uno propio.
    func color(or other: Color) -> Color { hue.map { Theme.Colors.adaptive(light: UInt($0.light), dark: UInt($0.dark)) } ?? other }
}

extension FocusEvent {
    /// Lo que viene del calendario del iPhone conserva el color de su calendario.
    var artColor: Color { effectiveSource != .local && externalCalendarColorHex != nil ? accentColor : art.color(or: accentColor) }
}

/// El dibujo de una tarea, solo si se reconoce de qué es.
struct TaskArtView: View {
    let task: FocusTask
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if !task.done, !dynamicTypeSize.isAccessibilitySize, let art = ActivityArt.recognize(task.title) {
            ActivityArtView(art: art, tint: art.color(or: Theme.Colors.focusAccent), size: 20)
        }
    }
}

private struct ActivityArtCanvas: UIViewRepresentable {
    let art: ActivityArt
    let tint: UIColor

    func makeUIView(context: Context) -> ActivityArtUIView { ActivityArtUIView() }

    func updateUIView(_ view: ActivityArtUIView, context: Context) { view.show(art, tint: tint) }
}

final class ActivityArtUIView: UIView {
    private var art: ActivityArt?
    private var tint: UIColor = .label
    private var builtSide: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ art: ActivityArt, tint: UIColor) {
        // Un color que cambia entre claro y oscuro nunca es igual a otro, aunque se vean igual:
        // se comparan los dos que muestra. Si no, se volvía a dibujar en cada cambio de pantalla.
        guard art != self.art || !Self.looksTheSame(tint, self.tint) else { return }
        self.art = art
        self.tint = tint
        builtSide = 0
        setNeedsLayout()
    }

    static func looksTheSame(_ one: UIColor, _ other: UIColor) -> Bool {
        [UIUserInterfaceStyle.light, .dark].allSatisfy { style in
            let traits = UITraitCollection(userInterfaceStyle: style)
            return one.resolvedColor(with: traits) == other.resolvedColor(with: traits)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(bounds.width, bounds.height)
        guard side > 0, side != builtSide, let art else { return }
        builtSide = side
        subviews.forEach { $0.removeFromSuperview() }
        art.parts.forEach { addSubview($0.view(side: side, tint: tint)) }
    }
}

// MARK: - Piezas

/// Un símbolo y su lugar. Medidas en fracciones del lado del dibujo.
private struct Part {
    /// `nil`: el diente, que el sistema no trae.
    var symbol: String?
    /// Como el de una letra: así todos se ven del mismo peso, sean anchos o altos.
    var size: CGFloat = 0.7
    /// Lo chico lleva un trazo más grueso, para que las líneas se vean iguales.
    var weight = UIImage.SymbolWeight.regular
    /// Cuánto se aparta del centro.
    var x: CGFloat = 0
    var y: CGFloat = 0

    func view(side: CGFloat, tint: UIColor) -> UIView {
        let view = UIImageView(image: symbol.map { Self.image($0, size: size * side, weight: weight, widest: side) } ?? Self.tooth(size * side))
        view.tintColor = tint
        view.sizeToFit()
        view.center = CGPoint(x: (0.5 + x) * side, y: (0.5 + y) * side)
        return view
    }

    private static func image(_ name: String, size: CGFloat, weight: UIImage.SymbolWeight, widest: CGFloat) -> UIImage? {
        func at(_ size: CGFloat) -> UIImage? { UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight)) }
        guard let image = at(size) else { return nil }
        let length = max(image.size.width, image.size.height)
        return length > widest ? at(size * widest / length) : image
    }

    private static func tooth(_ side: CGFloat) -> UIImage {
        let box = CGSize(width: side, height: side * 1.1)
        return UIGraphicsImageRenderer(size: box).image { _ in
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: box.width * x, y: box.height * y) }
            let path = UIBezierPath()
            path.move(to: at(0.5, 0.19))
            path.addCurve(to: at(0.9, 0.34), controlPoint1: at(0.66, 0.04), controlPoint2: at(0.9, 0.08))
            path.addCurve(to: at(0.72, 0.93), controlPoint1: at(0.9, 0.58), controlPoint2: at(0.8, 0.93))
            path.addCurve(to: at(0.5, 0.62), controlPoint1: at(0.62, 0.93), controlPoint2: at(0.62, 0.62))
            path.addCurve(to: at(0.28, 0.93), controlPoint1: at(0.38, 0.62), controlPoint2: at(0.38, 0.93))
            path.addCurve(to: at(0.1, 0.34), controlPoint1: at(0.2, 0.93), controlPoint2: at(0.1, 0.58))
            path.addCurve(to: at(0.5, 0.19), controlPoint1: at(0.1, 0.08), controlPoint2: at(0.34, 0.04))
            path.close()
            path.lineWidth = side * 0.078
            path.lineJoinStyle = .round
            UIColor.black.setStroke()
            path.stroke()
        }.withRenderingMode(.alwaysTemplate)
    }
}

// MARK: - Cada actividad

private extension ActivityArt {
    var parts: [Part] {
        switch self {
        case .meeting, .friends:
            return [Part(symbol: "person", size: 0.42, weight: .semibold, x: -0.4, y: 0.04),
                    Part(symbol: "person", size: 0.42, weight: .semibold, x: 0.4, y: 0.04),
                    Part(symbol: "person", size: 0.58, weight: .medium)]
        case .dentist: return [Part(symbol: nil)]
        default: return [Part(symbol: symbol)]
        }
    }
}
