import SwiftUI
import UIKit

/// El nivel de la voz mientras se dicta: líneas finas que nacen a la derecha, crecen con
/// lo que se dice y se van alejando a la izquierda. En silencio son puntos. Nunca se
/// inventa movimiento: lo que sube y baja es la voz medida.
struct VoiceWaveView: UIViewRepresentable {
    let meter: VoiceMeter
    let phase: FieldDictation.Phase

    func makeUIView(context: Context) -> VoiceWaveCanvas { VoiceWaveCanvas(meter: meter) }
    func updateUIView(_ view: VoiceWaveCanvas, context: Context) { view.isListening = phase == .listening }
    static func dismantleUIView(_ view: VoiceWaveCanvas, coordinator: ()) { view.rest() }
}

/// Las líneas y dónde va cada una, sin dibujar nada: así se puede probar.
struct VoiceWave {
    static let gap: CGFloat = 5.5, line: CGFloat = 2.5
    /// Lo que tarda en nacer una línea. Más rápido se vuelve nervioso.
    static let pace: TimeInterval = 0.075

    /// De la más nueva a la más vieja, de 0 a 1.
    private(set) var heights: [CGFloat] = []
    /// Cuánto ha nacido la más nueva, de 0 a 1.
    private(set) var growth: CGFloat = 0
    private var level: CGFloat = 0
    private var loudest: CGFloat = 0
    let capacity: Int

    init(capacity: Int) { self.capacity = max(capacity, 1) }

    /// `voice`: el nivel medido; `nil`: ya no escucha, y lo dibujado se apaga en su lugar.
    mutating func advance(by time: TimeInterval, voice: CGFloat?) {
        // Tras una pausa del sistema no se dibuja de golpe todo lo que faltó.
        let time = min(max(time, 0), 0.1)
        guard let voice, voice.isFinite else {
            let fall = pow(0.02, time)
            heights = heights.map { $0 * fall }
            loudest *= fall
            level *= fall
            return
        }
        // Hablar normal da entre 0,4 y 0,7, y el ruido de una pieza, hasta 0,2: ese tramo se
        // abre para que se note, y lo demás queda en puntos.
        let heard = min(max((voice - 0.2) / 0.55, 0), 1)
        level += (heard - level) * (1 - pow(heard > level ? 0.000_01 : 0.002, time))
        loudest = max(loudest, level)
        growth += CGFloat(time / Self.pace)
        while growth >= 1 {
            growth -= 1
            heights.insert(loudest, at: 0)
            loudest = level
            if heights.count > capacity { heights.removeLast(heights.count - capacity) }
        }
    }

    /// Dónde va cada línea en un ancho: su centro y su alto. La nueva crece mientras entra.
    func lines(in size: CGSize) -> [(x: CGFloat, height: CGFloat)] {
        let room = size.height - Self.line
        func height(_ value: CGFloat) -> CGFloat { Self.line + room * value }
        let start = size.width - Self.line / 2 - growth * Self.gap
        var lines = [(x: size.width - Self.line / 2, height: height(loudest * growth))]
        for (index, value) in heights.enumerated() { lines.append((x: start - CGFloat(index) * Self.gap, height: height(value))) }
        // Al empezar, lo que todavía no tiene voz son puntos en su lugar.
        var next = heights.count
        while start - CGFloat(next) * Self.gap > 0 { lines.append((x: start - CGFloat(next) * Self.gap, height: Self.line)); next += 1 }
        return lines
    }
}

final class VoiceWaveCanvas: UIView {
    private let meter: VoiceMeter
    private var wave = VoiceWave(capacity: 1)
    private let strokes = CAShapeLayer()
    private let edges = CAGradientLayer()
    private var link: CADisplayLink?
    private var last: TimeInterval?
    var isListening = false

    init(meter: VoiceMeter) {
        self.meter = meter
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        strokes.lineWidth = VoiceWave.line
        strokes.lineCap = .round
        strokes.fillColor = nil
        layer.addSublayer(strokes)
        // Se van alejando: a la izquierda se desvanecen en vez de cortarse. A la derecha, la
        // que nace pegada a la anterior aparece de a poco.
        edges.startPoint = CGPoint(x: 0, y: 0.5)
        edges.endPoint = CGPoint(x: 1, y: 0.5)
        edges.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.45).cgColor, UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        layer.mask = edges
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: VoiceWaveCanvas, _) in view.colorize() }
        colorize()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        strokes.frame = bounds
        edges.frame = bounds
        let birth = max(1 - 1.6 * VoiceWave.gap / max(bounds.width, 1), 0.75)
        edges.locations = [0, 0.3, 0.75, birth as NSNumber, 1]
        CATransaction.commit()
        let capacity = Int(bounds.width / VoiceWave.gap) + 2
        if capacity != wave.capacity { wave = VoiceWave(capacity: capacity) }
        draw()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { return rest() }
        guard link == nil else { return }
        // El reloj de la pantalla retiene a quien avisa: se suelta en `rest`, al irse de la pantalla.
        let link = CADisplayLink(target: self, selector: #selector(step))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func rest() {
        link?.invalidate()
        link = nil
        last = nil
    }

    private func colorize() { strokes.strokeColor = UIColor(Theme.Colors.focusAccent).resolvedColor(with: traitCollection).cgColor }

    @objc private func step(_ link: CADisplayLink) {
        let now = link.targetTimestamp
        wave.advance(by: now - (last ?? now), voice: isListening ? CGFloat(meter.now) : nil)
        last = now
        draw()
    }

    private func draw() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let path = CGMutablePath(), middle = bounds.midY
        for line in wave.lines(in: bounds.size) {
            // Una línea con extremos redondos mide su largo más el grueso.
            let half = max((line.height - VoiceWave.line) / 2, 0.01)
            path.move(to: CGPoint(x: line.x, y: middle - half))
            path.addLine(to: CGPoint(x: line.x, y: middle + half))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        strokes.path = path
        CATransaction.commit()
    }
}
