import SwiftUI
import UIKit

/// El dibujo de una actividad, junto a su nombre: tres personas que se asoman en
/// una reunión, una pelota que bota en el fútbol. Línea fina, chico, de un color apagado y
/// con un gesto corto (el dueño los pidió minimalistas y que no se impongan). El movimiento lo lleva el sistema (Core
/// Animation), así que una lista llena de dibujos no ocupa a la app.
struct ActivityArtView: View {
    enum Motion: Equatable {
        /// Se mueve un momento, descansa y vuelve a moverse.
        case loop
        /// Una sola vez, al aparecer o al cambiar de dibujo.
        case once
        case still
    }

    let art: ActivityArt
    var tint: Color
    var size: CGFloat = 22
    var motion: Motion = .loop
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ActivityArtCanvas(art: art, tint: Self.quiet(tint), motion: reduceMotion ? .still : motion)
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

/// El dibujo de una tarea, solo si se reconoce de qué es. Se mueve una vez al
/// aparecer: en una lista de cosas por hacer, más que eso distrae.
struct TaskArtView: View {
    let task: FocusTask
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if !task.done, !dynamicTypeSize.isAccessibilitySize, let art = ActivityArt.recognize(task.title) {
            ActivityArtView(art: art, tint: art.color(or: Theme.Colors.focusAccent), size: 20, motion: .once)
        }
    }
}

private struct ActivityArtCanvas: UIViewRepresentable {
    let art: ActivityArt
    let tint: UIColor
    let motion: ActivityArtView.Motion

    func makeUIView(context: Context) -> ActivityArtUIView { ActivityArtUIView() }

    func updateUIView(_ view: ActivityArtUIView, context: Context) { view.show(art, tint: tint, motion: motion) }
}

final class ActivityArtUIView: UIView {
    private var art: ActivityArt?
    private var shown: ActivityArt?
    private var tint: UIColor = .label
    private var motion = ActivityArtView.Motion.still
    private var builtSide: CGFloat = 0
    /// Aparte de esta vista, que la acomoda SwiftUI.
    private let stage = UIView()
    private var parts: [(view: UIView, moves: [Move])] = []

    /// Las pruebas miran pantallas quietas, salvo la que comprueba que esto se mueve.
    static let isQuiet: Bool = {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--ui-testing") && !arguments.contains("--activity-motion")
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        addSubview(stage)
        // El sistema quita las animaciones al salir de la app.
        NotificationCenter.default.addObserver(self, selector: #selector(play), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ art: ActivityArt, tint: UIColor, motion: ActivityArtView.Motion) {
        // Un color que cambia entre claro y oscuro nunca es igual a otro, aunque se vean igual:
        // se comparan los dos que muestra. Si no, el dibujo partía de cero en cada redibujo.
        let changed = art != self.art || !Self.looksTheSame(tint, self.tint)
        let replay = art != self.art || motion != self.motion
        self.art = art
        self.tint = tint
        self.motion = motion
        if changed { builtSide = 0; setNeedsLayout() } else if replay { play() }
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
        let replaces = !parts.isEmpty && shown != art
        shown = art
        stage.transform = .identity
        stage.frame = CGRect(x: 0, y: 0, width: side, height: side)
        stage.subviews.forEach { $0.removeFromSuperview() }
        parts = art.parts.map { part in
            let view = part.view(side: side, tint: tint)
            stage.addSubview(view)
            return (view, part.moves)
        }
        play()
        // Al escribir «fútbol» en un evento, la pelota entra de un salto.
        guard replaces, window != nil, motion != .still, !Self.isQuiet else { return }
        stage.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
        UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.55, initialSpringVelocity: 0, options: .allowUserInteraction) {
            self.stage.transform = .identity
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { play() }
    }

    @objc private func play() {
        for part in parts { part.view.layer.removeAllAnimations() }
        guard window != nil, motion != .still, !Self.isQuiet else { return }
        // Dos dibujos vecinos no se mueven a la vez, como si fueran uno solo.
        let start = CACurrentMediaTime() + Double.random(in: 0.25...0.9), cycle = Double.random(in: 6.5...8)
        let forever = motion == .loop && !ProcessInfo.processInfo.isLowPowerModeEnabled
        for part in parts {
            for move in part.moves {
                let animation = move.animation(side: builtSide, cycle: cycle)
                animation.beginTime = start
                animation.repeatCount = forever ? .infinity : 1
                // Antes de partir ya está como empieza, y si no se repite queda como termina.
                animation.fillMode = .both
                animation.isRemovedOnCompletion = false
                part.view.layer.add(animation, forKey: move.path)
            }
        }
    }
}

// MARK: - Piezas

/// Un símbolo y cómo se mueve. Medidas en fracciones del lado del dibujo.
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
    var moves: [Move]
    /// El punto alrededor del que gira, dentro del símbolo.
    var pivot = CGPoint(x: 0.5, y: 0.5)

    func view(side: CGFloat, tint: UIColor) -> UIView {
        let view = UIImageView(image: symbol.map { Self.image($0, size: size * side, weight: weight, widest: side) } ?? Self.tooth(size * side))
        view.tintColor = tint
        view.sizeToFit()
        view.layer.anchorPoint = pivot
        view.center = CGPoint(x: (0.5 + x) * side + (pivot.x - 0.5) * view.bounds.width, y: (0.5 + y) * side + (pivot.y - 0.5) * view.bounds.height)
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

/// Un cambio en el tiempo: segundos y valor. Los desplazamientos van en fracciones del lado.
private struct Move {
    let path: String
    let keys: [(at: Double, value: CGFloat)]
    /// Sube frenando y cae acelerando, como algo con peso.
    var weighs = false

    func animation(side: CGFloat, cycle: Double) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: path)
        let scale: CGFloat = path.contains("translation") ? side : path.contains("rotation") ? .pi / 180 : 1
        let all = keys + [(cycle, keys.last?.value ?? 0)]
        animation.duration = cycle
        animation.keyTimes = all.map { NSNumber(value: min(1, $0.at / cycle)) }
        animation.values = all.map { $0.value * scale }
        animation.timingFunctions = zip(all, all.dropFirst()).map { from, to in
            CAMediaTimingFunction(name: !weighs ? .easeInEaseOut : to.value < from.value ? .easeOut : .easeIn)
        }
        return animation
    }

    static func y(_ keys: (Double, CGFloat)..., weighs: Bool = false) -> Move { Move(path: "transform.translation.y", keys: keys.map { ($0.0, $0.1) }, weighs: weighs) }
    static func x(_ keys: (Double, CGFloat)...) -> Move { Move(path: "transform.translation.x", keys: keys.map { ($0.0, $0.1) }) }
    static func turn(_ keys: (Double, CGFloat)...) -> Move { Move(path: "transform.rotation.z", keys: keys.map { ($0.0, $0.1) }) }
    static func scale(_ keys: (Double, CGFloat)...) -> Move { Move(path: "transform.scale", keys: keys.map { ($0.0, $0.1) }) }

    /// Un saltito y otro más bajo.
    static func hop(_ at: Double = 0, _ height: CGFloat = 0.12) -> Move {
        y((0, 0), (at + 0.001, 0), (at + 0.22, -height), (at + 0.44, 0), (at + 0.57, -height * 0.35), (at + 0.7, 0), weighs: true)
    }

    /// Se inclina a un lado y al otro hasta quedar quieto.
    static let sway = turn((0, 0), (0.3, -8), (0.75, 7), (1.15, -4), (1.5, 0))
    /// Como algo que suena.
    static let ring = turn((0, 0), (0.08, 11), (0.2, -11), (0.32, 11), (0.44, -11), (0.56, 7), (0.7, 0))
    static let breathe = scale((0, 1), (0.8, 1.09), (1.7, 1))
    /// Avanza un poco y vuelve.
    static let glide = x((0, 0), (0.55, 0.13), (1.3, -0.04), (1.7, 0))
    static let bounce = y((0, 0), (0.3, -0.2), (0.6, 0), (0.82, -0.09), (1.04, 0), (1.18, -0.03), (1.32, 0), weighs: true)
    static let roll = turn((0, 0), (1.32, 360))
}

// MARK: - Cada actividad

private extension ActivityArt {
    var parts: [Part] {
        switch self {
        case .meeting, .friends:
            // Se asoman de a una.
            return [Part(symbol: "person", size: 0.42, weight: .semibold, x: -0.4, y: 0.04, moves: [.hop(0)]),
                    Part(symbol: "person", size: 0.42, weight: .semibold, x: 0.4, y: 0.04, moves: [.hop(0.44)]),
                    Part(symbol: "person", size: 0.58, weight: .medium, moves: [.hop(0.22, 0.14)])]
        case .football, .basketball, .tennis, .volleyball, .baseball, .rugby, .dice:
            return [Part(symbol: symbol, moves: [.bounce, .roll])]
        case .call, .wake: return [Part(symbol: symbol, moves: [.ring])]
        case .reminder: return [Part(symbol: symbol, moves: [.ring], pivot: CGPoint(x: 0.5, y: 0.1))]
        case .flight: return [Part(symbol: symbol, moves: [.glide, .y((0, 0), (0.55, -0.1), (1.3, 0.03), (1.7, 0))])]
        case .pickup, .bus, .train, .boat, .luggage, .bike, .run, .walk, .swim, .ski, .surf, .skate, .hockey, .boxing, .baby, .shopping, .writing:
            return [Part(symbol: symbol, moves: [.glide])]
        case .date, .video, .photo, .record, .yoga, .therapy, .doctor, .beauty, .cleaning, .museum, .hike, .focus, .farewell:
            return [Part(symbol: symbol, moves: [.breathe])]
        case .meal, .cooking, .coffee, .drinks, .water, .talk, .golf, .dance, .party, .beach, .shower, .haircut, .medicine, .vaccine, .repair,
             .plants, .theatre, .concert, .music, .game, .paint, .faith, .sleep, .graduation:
            return [Part(symbol: symbol, moves: [.sway], pivot: CGPoint(x: 0.5, y: 0.85))]
        case .dentist: return [Part(symbol: nil, moves: [.hop()])]
        case .family, .work, .mail, .paperwork, .study, .exam, .lesson, .reading, .language, .gym, .birthday, .gift, .fuel, .hotel, .camping,
             .pet, .pay, .laundry, .trash, .package, .home, .movie, .personal, .calendar:
            return [Part(symbol: symbol, moves: [.hop()])]
        }
    }
}
