import Accelerate
import SwiftUI
import UIKit

// MARK: - Date formatters (cached, locale es_ES)

/// DateFormatters compartidos. Crear `DateFormatter` es caro (~1ms) y SwiftUI
/// recomputa bodies con frecuencia — cacheamos como `static let`.
enum DateFormatters {
    static let hourMinute: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "HH:mm"
        return f
    }()

    /// "Lunes, 11 de mayo" (capitalizar primera letra al usar)
    static let weekdayDayMonth: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE, d 'de' MMMM"
        return f
    }()

    /// "Mayo 2026" (capitalizar primera letra al usar)
    static let monthYear: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "MMMM yyyy"
        return f
    }()

    /// "diciembre"
    static let month = written("LLLL")

    /// "Lun" / "Mar" / "Mié" (uppercased al usar)
    static let weekdayShort: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEE"
        return f
    }()

    /// "Lunes 12" / "Sábado 17" (capitalizar primera letra al usar)
    static let weekdayDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "EEEE d"
        return f
    }()

    private static func written(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = format
        return f
    }
    private static let farDay = written("EEEE d 'de' MMMM"), farYear = written("EEEE d 'de' MMMM 'de' yyyy")

    /// «hoy», «mañana», «el jueves 31»; a más de seis días, también su mes: «el lunes 11 de enero», y el año si no es el que
    /// viene. «El lunes 15» podía ser de cualquier mes. Igual que `dayWords` del servidor (`api/_lib/pointedAt.js`).
    static func dayWords(_ date: Date, today: Date = Date(), calendar: Calendar = .current) -> String {
        let away = calendar.days(from: today, to: date)
        if away == 0 { return "hoy" }
        if away == 1 { return "mañana" }
        let format = abs(away) <= 6 ? weekdayDay : away > 330 || away < -180 ? farYear : farDay
        return "el " + format.string(from: date).lowercased()
    }

    /// "11 may" / "23 dic"
    static let shortDayMonth: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d MMM"
        return f
    }()

    /// Capitaliza solo la primera letra de un string.
    static func capitalizeFirst(_ s: String) -> String {
        guard let first = s.first else { return s }
        return first.uppercased() + s.dropFirst()
    }
}

// MARK: - Título de una tarea o un evento

/// Un título puede ocupar varias líneas en pantalla, pero es un solo renglón de texto.
enum TitleText {
    /// Qué hacer cuando aparece un salto de línea; `nil` si no hay ninguno.
    static func settle(_ value: String, previous: String) -> (text: String, done: Bool)? {
        guard value.contains(where: \.isNewline) else { return nil }
        let typed = value.filter { !$0.isNewline }
        // Con una palabra seleccionada, el salto la reemplaza: el título vuelve a como estaba.
        // Si solo falta el final de una palabra, iOS le corrigió una letra de más.
        let sides = value.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        if sides.count == 2, !previous.contains(where: \.isNewline), sides[0].count + sides[1].count <= previous.count,
           previous.hasPrefix(sides[0]), previous.hasSuffix(sides[1]) {
            let gone = previous.dropFirst(sides[0].count).dropLast(sides[1].count)
            let corrected = sides[0].last?.isLetter == true && gone.first?.isLetter == true
            return (corrected ? typed : previous, true)
        }
        let lines = value.split(whereSeparator: \.isNewline)
        // «Listo» lo pone donde está el cursor. A veces iOS corrige antes la última palabra.
        if typed == previous || (lines.count < 2 && value.last?.isNewline == true) { return (typed, true) }
        // Un texto pegado en varias líneas sigue siendo un título.
        return (lines.joined(separator: " "), false)
    }
}

extension View {
    /// «Listo» cierra el teclado en vez de agregar un renglón que no se ve. En un
    /// iPhone chico el teclado tapa casi todo el formulario.
    func titleField(_ text: Binding<String>, focused: FocusState<Bool>.Binding) -> some View {
        self.focused(focused)
            .submitLabel(.done)
            .onChange(of: text.wrappedValue) { previous, value in
                guard let title = TitleText.settle(value, previous: previous) else { return }
                if #available(iOS 18.0, *) {
                    text.wrappedValue = title.text
                    if title.done { focused.wrappedValue = false }
                    return
                }
                // iOS 17 no vuelve a dibujar el campo si el texto regresa, en el mismo cambio, a lo
                // que ya mostraba: el renglón de más quedaba a la vista. Primero el texto, cuando el
                // salto ya se dibujó; el teclado, en el paso siguiente.
                DispatchQueue.main.async {
                    guard text.wrappedValue == value else { return }
                    text.wrappedValue = title.text
                    guard title.done else { return }
                    DispatchQueue.main.async { focused.wrappedValue = false }
                }
            }
    }
}

// MARK: - App version helper

enum AppVersion {
    /// "1.0 · build 1" leído del Info.plist de la app.
    static var displayString: String {
        let info = Bundle.main.infoDictionary
        let marketing = (info?["CFBundleShortVersionString"] as? String) ?? "—"
        let build = (info?["CFBundleVersion"] as? String) ?? "—"
        return "\(marketing) · build \(build)"
    }
}

// MARK: - Toast (banner transitorio de feedback)

/// Toast efímero — se muestra arriba de la pantalla y desaparece solo.
/// Usado para confirmar acciones ("Evento creado", "Sugerencia aprobada", etc).
struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let symbol: String
    let tint: Color

    static func success(_ message: String, symbol: String = "checkmark.circle.fill") -> Toast {
        Toast(message: message, symbol: symbol, tint: Color(red: 0.20, green: 0.66, blue: 0.32))
    }

    static func info(_ message: String, symbol: String = "info.circle.fill") -> Toast {
        Toast(message: message, symbol: symbol, tint: Color(red: 0.18, green: 0.39, blue: 0.92))
    }

    static func warning(_ message: String, symbol: String = "exclamationmark.triangle.fill") -> Toast {
        Toast(message: message, symbol: symbol, tint: Color(red: 0.95, green: 0.65, blue: 0.15))
    }
}

/// Un aviso que ya se leyó se va hacia el lado (pedidos del dueño, 30 y 31-12-2026): parte despacio, y en el camino se ablanda y se
/// apaga, así que no se ve cortado en el borde. Se mueve una foto suya (`LeavingPhoto`). Con Reducir movimiento se desvanece.
struct SlidesAway: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isLeaving: Bool
    /// La esquina de la tarjeta, y su sombra si flota.
    var corner = FocusPanel.radius
    var shadow: LeavingPhoto.Shadow?

    /// Lo que tarda en dejar de verse. Ahí mismo lo de abajo ocupa su lugar.
    static let time = 0.58

    func body(content: Content) -> some View {
        content
            .opacity(isLeaving ? 0 : 1)
            .animation(reduceMotion ? .easeOut(duration: 0.25) : nil, value: isLeaving)
            .overlay { LeavingPhoto(isLeaving: isLeaving && !reduceMotion, corner: corner, shadow: shadow).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

/// La foto de una tarjeta que se va. La mueve Core Animation, fuera de la app: justo ahí Focus puede estar guardando, sincronizando o
/// poniendo avisos, y movida cuadro a cuadro se veía a saltos.
struct LeavingPhoto: UIViewRepresentable {
    struct Shadow { let opacity: Float, radius: CGFloat, y: CGFloat }
    let isLeaving: Bool
    let corner: CGFloat
    let shadow: Shadow?

    func makeUIView(context: Context) -> Stage { Stage() }
    func updateUIView(_ stage: Stage, context: Context) {
        guard stage.isLeaving != isLeaving else { return }
        stage.isLeaving = isLeaving
        if isLeaving { stage.leave(corner: corner, shadow: shadow) } else { stage.clear() }
    }

    final class Stage: UIView {
        var isLeaving = false
        private let card = CALayer()
        /// Lo que se extiende más allá del borde al ablandarse.
        private static let bleed: CGFloat = 16

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { nil }

        func clear() { card.removeFromSuperlayer() }

        func leave(corner: CGFloat, shadow: Shadow?) {
            let shape = RoundedRectangle(cornerRadius: corner, style: .continuous).path(in: bounds).cgPath
            guard let photo = photo(shape) else { return }
            let sharp = CALayer(), soft = CALayer()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            (sharp.frame, sharp.contents) = (bounds, photo.cgImage)
            (soft.frame, soft.contents) = (bounds.insetBy(dx: -Self.bleed, dy: -Self.bleed), softened(photo))
            card.sublayers = [sharp, soft]
            // Se achica hacia el lado por donde sale.
            (card.anchorPoint, card.bounds, card.position) = (CGPoint(x: 1, y: 0.5), bounds, CGPoint(x: bounds.maxX, y: bounds.midY))
            if let shadow { (card.shadowPath, card.shadowOpacity, card.shadowRadius, card.shadowOffset) = (shape, shadow.opacity, shadow.radius, CGSize(width: 0, height: shadow.y)) }
            // Queda como termina: si la pantalla cambia a medio camino, no reaparece.
            (card.opacity, sharp.opacity) = (0, 0)
            layer.addSublayer(card)
            let glide = CAMediaTimingFunction(controlPoints: 0.5, 0, 0.2, 1)
            run(card, [("transform.translation.x", 0, bounds.width * 0.75, 0, 0.7, glide), ("transform.scale", 1, 0.94, 0, 0.7, glide), ("opacity", 1, 0, 0.18, 0.42, .init(name: .easeIn))])
            run(soft, [("opacity", 0, 1, 0.18, 0.22, .init(name: .easeInEaseOut))])
            run(sharp, [("opacity", 1, 0, 0.28, 0.2, .init(name: .easeInEaseOut))])
            CATransaction.commit()
        }

        /// Parten juntas, cuando la foto llega a la pantalla.
        private func run(_ layer: CALayer, _ moves: [(key: String, from: CGFloat, to: CGFloat, delay: Double, time: Double, curve: CAMediaTimingFunction)]) {
            let all = CAAnimationGroup()
            all.animations = moves.map { move in
                let one = CABasicAnimation(keyPath: move.key)
                (one.fromValue, one.toValue, one.beginTime, one.duration, one.timingFunction, one.fillMode) = (move.from, move.to, move.delay, move.time, move.curve, .both)
                return one
            }
            (all.duration, all.fillMode) = (0.7, .both)
            layer.add(all, forKey: "leaving")
        }

        /// La tarjeta tal como se ve ahora. Se toma de su fila o de lo que la contiene: así no sale lo que pueda tener encima.
        private func photo(_ shape: CGPath) -> UIImage? {
            guard bounds.width > 0, bounds.height > 0, let window else { return nil }
            let home = sequence(first: self as UIView, next: \.superview).first { $0 is UICollectionViewCell || $0 is UIScrollView } ?? window
            let place = convert(bounds, to: home), format = UIGraphicsImageRendererFormat(for: traitCollection)
            (format.opaque, format.preferredRange) = (false, .standard)
            return UIGraphicsImageRenderer(size: bounds.size, format: format).image { context in
                context.cgContext.addPath(shape)
                context.cgContext.clip()
                home.drawHierarchy(in: CGRect(origin: CGPoint(x: home.bounds.minX - place.minX, y: home.bounds.minY - place.minY), size: home.bounds.size), afterScreenUpdates: false)
            }
        }

        /// La misma, desenfocada: en baja resolución, que no se nota y sale al instante.
        private func softened(_ photo: UIImage) -> CGImage? {
            let format = UIGraphicsImageRendererFormat()
            (format.scale, format.opaque, format.preferredRange) = (1, false, .standard)
            let size = CGSize(width: photo.size.width + Self.bleed * 2, height: photo.size.height + Self.bleed * 2)
            let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in photo.draw(at: CGPoint(x: Self.bleed, y: Self.bleed)) }
            guard let image = small.cgImage, let kind = vImage_CGImageFormat(bitsPerComponent: 8, bitsPerPixel: 32, colorSpace: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)),
                  var from = try? vImage_Buffer(cgImage: image, format: kind) else { return small.cgImage }
            defer { from.free() }
            guard var to = try? vImage_Buffer(width: Int(from.width), height: Int(from.height), bitsPerPixel: 32) else { return image }
            defer { to.free() }
            let side: UInt32 = 13
            guard vImageTentConvolve_ARGB8888(&from, &to, nil, 0, 0, side, side, nil, vImage_Flags(kvImageEdgeExtend)) == kvImageNoError else { return image }
            return try? to.createCGImage(format: kind)
        }
    }
}

/// Lo que se lee de una mirada: se queda unos segundos y se va solo. El tiempo corre mientras está a la vista, así que
/// a quien cambió de pestaña, o tiene encima un permiso del iPhone, lo espera.
struct PassingNotice: ViewModifier {
    let seconds: Double
    let isInSight: Bool
    let onGone: () -> Void
    @State private var isLeaving = false

    #if DEBUG
    /// `--notices-stay` y `--notice-seconds=8`: las pruebas que miran el aviso con calma.
    static let stays = CommandLine.arguments.contains("--notices-stay")
    private static let asked = CommandLine.arguments.first { $0.hasPrefix("--notice-seconds=") }?.split(separator: "=").last.flatMap { Double($0) }
    #else
    static let stays = false
    private static let asked: Double? = nil
    #endif

    /// Lo que se queda a la vista, o lo que pidió la prueba que lo mira con calma.
    static func time(_ seconds: Double) -> Double { asked ?? seconds }

    func body(content: Content) -> some View {
        content
            .modifier(SlidesAway(isLeaving: isLeaving))
            .task(id: isInSight) {
                guard isInSight, !Self.stays else { return }
                if !isLeaving {
                    guard (try? await Task.sleep(for: .seconds(Self.time(seconds)))) != nil else { return }
                    isLeaving = true
                }
                guard (try? await Task.sleep(for: .seconds(SlidesAway.time))) != nil else { return }
                onGone()
            }
    }
}

@MainActor
final class ToastManager: ObservableObject {
    @Published var current: Toast?
    /// El de ahora ya se leyó y va saliendo.
    @Published private(set) var isLeaving = false

    /// Muestra un toast el tiempo que toma leerlo: uno de dos frases se iba a la mitad. Si ya hay uno, lo reemplaza.
    func show(_ toast: Toast) {
        let duration = max(2.4, 1.2 + Double(toast.message.count) * 0.055)
        current = toast
        isLeaving = false
        // Dura un par de segundos: con VoiceOver no se alcanzaba a encontrar.
        UIAccessibility.post(notification: .announcement, argument: toast.message)
        HapticManager.shared.tick()
        let id = toast.id
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard let self, self.current?.id == id else { return }
            self.isLeaving = true
            try? await Task.sleep(for: .seconds(SlidesAway.time))
            guard self.current?.id == id else { return }
            self.current = nil
            self.isLeaving = false
        }
    }

    func success(_ message: String, symbol: String = "checkmark.circle.fill") {
        show(.success(message, symbol: symbol))
    }
}

/// Algo que se puede deshacer, en una franja encima de la barra.
struct UndoBanner: View {
    let text: String
    var action = "Deshacer"
    let identifier: String
    let perform: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Con letra muy grande, si no caben lado a lado el botón va debajo: «Deshacer» se partía en dos.
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(BesideOrAbove()) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            TurningText(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                // Un renglón cabe en el alto del botón. Con más, el texto quedaba pegado al borde.
                .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 0 : 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: perform) { Text(action).focusTapTarget() }
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 8 : 0)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.Colors.border.opacity(0.65), lineWidth: 0.5) }
        .shadow(color: Theme.Colors.cardShadow, radius: 14, y: 5)
    }
}

struct ToastBanner: View {
    let toast: Toast
    let isLeaving: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Image(systemName: toast.symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(toast.tint)
                .leavesRoomForWords()
            Text(toast.message)
                .font(Theme.Typography.subheadEmphasized)
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        // Del ancho de lo que dice.
        .background {
            let shape = RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
            shape.fill(Theme.Colors.surface)
                .overlay { shape.strokeBorder(Theme.Colors.border.opacity(0.65), lineWidth: 0.5) }
                .shadow(color: Color.black.opacity(0.1), radius: 18, y: 6)
        }
        .modifier(SlidesAway(isLeaving: isLeaving, corner: Self.corner, shadow: .init(opacity: 0.1, radius: 18, y: 6)))
        .padding(.horizontal, Theme.Spacing.xl)
    }

    private static let corner: CGFloat = 23
}

// MARK: - InlineNovaResponse — respuesta corta de Nova en Mi Día

/// Acción opcional asociada a una respuesta inline de Nova. La interpreta el
/// padre (Mi Día) para no acoplar este componente al `NavigationCoordinator`.
enum InlineNovaAction: Hashable {
    case openCalendar
    case openTasksList
    case openBandeja
    case openChat
    case dismiss

    var label: String {
        switch self {
        case .openCalendar:  return "Ver en Calendario"
        case .openTasksList: return "Ver tarea"
        case .openBandeja:   return "Ver en Bandeja"
        case .openChat:      return "Abrir chat"
        case .dismiss:       return "Cerrar"
        }
    }
}

/// Tono visual de una respuesta inline. Determina el color del acento, el
/// icono del diamante y la animación. Si se deja `nil`, se deriva de
/// `isLoading`/`isError` para mantener compat con call sites antiguos.
enum NovaResponseTone: Equatable {
    /// Acción ejecutada exitosamente (recordatorio/tarea/evento creado).
    /// Tinte verde sutil + ícono ✓ pequeño junto al diamante.
    case success
    /// Nova entendió pero necesita confirmar (típicamente clarify con título
    /// y/o fecha tentativos). Tinte violeta — color de marca. Acompaña con
    /// quick chips si hay.
    case clarify
    /// Algo no salió como esperado y queremos avisar sin alarmar (errores de
    /// red, ambigüedad fuerte, etc). Tinte ámbar cálido, NO rojo.
    case error
    /// Nova está procesando la petición (spinner reemplazado por diamante
    /// breathing).
    case processing
    /// Nova respondió en modo conversación abierta — sin ejecutar nada,
    /// solo charlando o dando consejo. Tono neutral, sin badge de
    /// acción. Introducido 2026-05-15 con el mode classification.
    case chat
}

/// Acción que dispara un chip de propuesta. Si está seteado, el chip NO
/// envía texto — el caller (MiDiaView) ejecuta la acción correspondiente.
enum NovaProposalAction: Equatable {
    /// Aplica las propuestas pendientes (mode=proposal). El caller ejecuta
    /// `proposedActions` del último Result via applyBackendActions.
    case apply
    /// Descarta la propuesta sin hacer nada. Cierra la card.
    case dismiss
    /// Abre Nova chat para que el user edite/elabore la propuesta.
    case edit
}

/// Chip de respuesta rápida que aparece en estado `.clarify` o como
/// acción rápida de una propuesta. Tres modos:
/// 1. `sendText` no-nil: el chip "escribe" ese texto en nombre del user.
/// 2. `proposalAction` no-nil: el chip dispara una acción de propuesta
///    (Aplicar / Editar / Descartar).
/// 3. Ambos nil: el chip solo dispara un callback custom del caller.
struct NovaQuickChip: Equatable {
    let id: UUID
    let label: String
    /// Texto que se envía a Nova como si el usuario lo hubiera escrito.
    /// Si es `nil`, el chip solo dispara un callback custom (manejado por
    /// el caller que setea el chip).
    let sendText: String?
    /// Acción de propuesta (Aplicar / Editar / Descartar). Solo se usa
    /// cuando InlineNovaResponse tiene una proposal pendiente en
    /// MiDiaView. Si es no-nil, `sendText` debe ser nil.
    let proposalAction: NovaProposalAction?

    init(label: String, sendText: String? = nil,
         proposalAction: NovaProposalAction? = nil) {
        self.id = UUID()
        self.label = label
        self.sendText = sendText
        self.proposalAction = proposalAction
    }
}

/// Respuesta inline de Nova que se muestra debajo del FocusBar en Mi Día.
/// Es transitoria: el usuario la puede cerrar manualmente o se reemplaza al
/// enviar otra petición. NO va al historial del chat por defecto — para eso
/// existe el tab Nova → Chat.
struct InlineNovaResponse: Identifiable, Equatable {
    let id: UUID
    var userText: String
    var summary: String
    var details: String?
    var action: InlineNovaAction?
    var createdAt: Date
    var isLoading: Bool
    var isError: Bool
    /// Tono visual (success/clarify/error/processing). Si nil, se deriva.
    var tone: NovaResponseTone?
    /// Chips de respuesta rápida — solo se muestran en estado `.clarify`.
    var quickChips: [NovaQuickChip]

    init(
        userText: String,
        summary: String,
        details: String? = nil,
        action: InlineNovaAction? = nil,
        isLoading: Bool = false,
        isError: Bool = false,
        tone: NovaResponseTone? = nil,
        quickChips: [NovaQuickChip] = []
    ) {
        self.id = UUID()
        self.userText = userText
        self.summary = summary
        self.details = details
        self.action = action
        self.createdAt = Date()
        self.isLoading = isLoading
        self.isError = isError
        self.tone = tone
        self.quickChips = quickChips
    }

    /// Tono efectivo — usa el override si se proveyó, sino deriva de los flags.
    var effectiveTone: NovaResponseTone {
        if let tone { return tone }
        if isLoading { return .processing }
        if isError { return .error }
        // Si tiene acción de "abrir" algo creado (calendario/tarea) y no es
        // error → claramente success. Sino, asumir clarify (Nova hizo una
        // pregunta o no creó nada).
        switch action {
        case .openCalendar, .openTasksList, .openBandeja:
            return .success
        default:
            return .clarify
        }
    }
}

// MARK: - SwipeToDelete (arrastrar para borrar)

/// Wrapper reutilizable que permite arrastrar una fila hacia la izquierda
/// para borrarla, estilo nativo iOS.
///
/// Funcionamiento:
/// - El gesto se registra como `simultaneousGesture` para no pelear con el
///   scroll vertical del padre.
/// - Solo responde cuando el movimiento es **dominantemente horizontal hacia
///   la izquierda** (`abs(width) > abs(height)` y `width < 0`).
/// - Pasa el umbral (`commitThreshold`) → confirma el delete al soltar.
/// - Animación de salida hacia la izquierda + callback `onDelete`.
/// - Tap en el fondo rojo expuesto también dispara delete (atajo para iPad/uso
///   con accesibilidad).
struct SwipeToDelete<Content: View>: View {
    let content: Content
    let onDelete: () -> Void
    var enabled: Bool = true

    @State private var offset: CGFloat = 0
    @State private var isDeleting: Bool = false

    private let maxReveal: CGFloat = 92
    private let commitThreshold: CGFloat = 70

    init(enabled: Bool = true, onDelete: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.enabled = enabled
        self.onDelete = onDelete
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            // Fondo rojo con basurero (visible cuando el usuario arrastra).
            if enabled && offset < -2 {
                Button(action: commitDelete) {
                    HStack {
                        Spacer()
                        Image(systemName: "trash.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.trailing, 22)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                            .fill(Theme.Colors.danger)
                    )
                    .opacity(min(1, Double(-offset) / Double(maxReveal)))
                }
                .buttonStyle(.plain)
                .transition(.opacity)
            }

            // Contenido offsetteado horizontalmente. La rama explícita evita
            // pasar `nil` a `simultaneousGesture` (no es un overload válido y
            // puede hacer que SwiftUI ignore el gesto silenciosamente).
            Group {
                if enabled {
                    content
                        .offset(x: offset)
                        .simultaneousGesture(swipeGesture)
                } else {
                    content
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.85), value: offset)
        }
        .clipped()
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                let h = value.translation.width
                let v = value.translation.height
                // Solo responder a drags dominantemente horizontales a la izquierda.
                guard h < 0, abs(h) > abs(v) else { return }
                offset = max(h, -maxReveal)
            }
            .onEnded { value in
                if value.translation.width < -commitThreshold {
                    commitDelete()
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        offset = 0
                    }
                }
            }
    }

    private func commitDelete() {
        guard !isDeleting else { return }
        isDeleting = true
        HapticManager.shared.warning()
        withAnimation(.easeIn(duration: 0.20)) {
            offset = -UIScreen.main.bounds.width
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            onDelete()
        }
    }
}

// MARK: - "Próximamente" sheet reutilizable

/// Sheet informativo para features que todavía no están implementadas.
/// Reemplaza botones muertos por explicaciones honestas.
struct ComingSoonSheet: View {
    let title: String
    let message: String
    var icon: String = "clock.badge"
    var iconTint: Color = Theme.Colors.focusAccent
    var secondaryAction: (label: String, action: () -> Void)? = nil

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: Theme.Spacing.lg) {
            ZStack {
                Circle()
                    .fill(iconTint.opacity(0.12))
                    .frame(width: 64, height: 64)
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(iconTint)
            }
            .padding(.top, Theme.Spacing.xl)

            VStack(spacing: Theme.Spacing.sm) {
                Text(title)
                    .font(Theme.Typography.title2)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Theme.Spacing.xl)

            Spacer(minLength: Theme.Spacing.md)

            VStack(spacing: Theme.Spacing.sm) {
                if let secondary = secondaryAction {
                    Button {
                        dismiss()
                        // Pequeño delay para que el sheet cierre antes de
                        // disparar la siguiente acción.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            secondary.action()
                        }
                    } label: {
                        Text(secondary.label)
                            .font(Theme.Typography.bodyBold)
                            .foregroundStyle(Theme.Colors.focusAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, Theme.Spacing.md + 2)
                            .background(
                                Capsule()
                                    .fill(Theme.Colors.focusAccentSoft)
                            )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    dismiss()
                } label: {
                    Text("Entendido")
                        .font(Theme.Typography.bodyBold)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.Spacing.md + 2)
                        .background(
                            Capsule()
                                .fill(Theme.Colors.focusAccent)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Theme.Spacing.xl)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .frame(maxWidth: .infinity)
        .background(Theme.Colors.background)
    }
}

// MARK: - Haptics

final class HapticManager {
    static let shared = HapticManager()

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let selection = UISelectionFeedbackGenerator()
    private let notification = UINotificationFeedbackGenerator()

    private init() {
        lightImpact.prepare()
        mediumImpact.prepare()
        selection.prepare()
        notification.prepare()
    }

    func tap() { lightImpact.impactOccurred(intensity: 0.7) }
    func tick() { selection.selectionChanged() }
    func success() { notification.notificationOccurred(.success) }
    func warning() { notification.notificationOccurred(.warning) }
    func error() { notification.notificationOccurred(.error) }
}

// MARK: - Contenido que se arma aparte

/// Guarda cómo se arma su contenido, no el contenido. Cada modificador de SwiftUI copia entera la vista a la que se le
/// pone: la lista de Hoy pesaba 22 KB y sus treinta modificadores llenaban la pila del hilo principal, que en un iPhone
/// es de 1 MB y en el simulador de 8. La build 96 se cerraba al abrir. Va dentro de una lista larga con muchos
/// modificadores; las pruebas corren con menos pila que un iPhone para notarlo (`scripts/pila-de-iphone.py`).
struct Apart<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View { content() }
}

// MARK: - Piezas chicas, iguales en todas las pantallas

/// Una hora escrita en grande, con «a. m.» más chico, como el reloj del iPhone. Con el de 24 horas no hay nada que achicar.
struct HourText: View {
    private let hour: AttributedString

    init(_ date: Date, half: Font) {
        var hour = date.formatted(.dateTime.hour().minute().attributed)
        let halves = hour.runs.filter { $0.dateField == .amPM }.map(\.range)
        for range in halves { hour[range].swiftUI.font = half }
        self.hour = hour
    }

    var body: some View { Text(hour) }
}

/// La flecha de una fila: que se abre ahí mismo o que lleva a otra parte. Chica, y del mismo gris que en las listas del iPhone.
struct RowArrow: View {
    private let name: String

    init(_ name: String = "chevron.right") { self.name = name }

    var body: some View {
        Image(systemName: name).font(.caption.weight(.semibold)).foregroundStyle(Color(uiColor: .tertiaryLabel)).accessibilityHidden(true)
    }
}

/// Los tres puntos que abren lo que se puede hacer con una fila.
struct MoreMark: View {
    var body: some View {
        Image(systemName: "ellipsis").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textSecondary)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }
}

/// La misma equis en una pantalla sin barra de arriba, como las novedades.
struct CloseMark: View {
    var body: some View {
        Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.Colors.textSecondary)
            .frame(width: 32, height: 32).background(Theme.Colors.surfaceHigh, in: Circle())
            .focusTapTarget(minWidth: 44)
    }
}

/// La equis que cierra una hoja, en su barra de arriba.
struct CloseButton: View {
    let identifier: String
    let close: () -> Void

    init(_ identifier: String, close: @escaping () -> Void) { (self.identifier, self.close) = (identifier, close) }

    var body: some View {
        Button(action: close) { Image(systemName: "xmark") }
            .accessibilityLabel("Cerrar").accessibilityIdentifier(identifier)
    }
}

// MARK: - Listas y formularios

/// Un dato con su nombre al lado. Si no caben en una línea, o con la letra grande, va debajo: hasta iOS 18 se repartían el
/// ancho, y «Hasta un mensaje al día» o un correo salían en pedazos.
struct ValueRow: View {
    let name: String, value: String
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ name: String, _ value: String) { self.name = name; self.value = value }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) { Text(name); Text(value).foregroundStyle(Theme.Colors.textSecondary) }
                .accessibilityElement(children: .combine)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { Text(name); Spacer(minLength: 0); told }.lineLimit(1)
                VStack(alignment: .leading, spacing: 2) { Text(name); told }.fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var told: some View { Text(value).foregroundStyle(Theme.Colors.textSecondary) }
}

/// Un día o una hora con su nombre al lado; si no caben los dos, el nombre va arriba. Con letra grande, en un iPhone chico
/// el del sistema partía «Inicio» letra por letra.
struct DateRow<Choice: View>: View {
    let name: String
    /// El nombre más largo de las filas que van juntas: así se acomodan todas de la misma forma.
    let longest: String
    let choice: Choice

    init(_ name: String, longest: String? = nil, @ViewBuilder choice: () -> Choice) {
        (self.name, self.longest, self.choice) = (name, longest ?? name, choice())
    }

    var body: some View {
        BesideOrAbove {
            Text(longest).hidden().overlay(alignment: .leading) { Text(name).frame(maxWidth: .infinity, alignment: .leading) }
            choice.labelsHidden()
        }
    }
}

extension ProposedViewSize {
    /// El ancho con que se midió algo, para acomodarlo con el mismo. El lugar que le toca puede diferir en una fracción de punto,
    /// y en el límite justo se medía de una forma y se ponía de otra: sobraba, o faltaba, un renglón.
    func measuredWidth(in bounds: CGRect) -> CGFloat { width.flatMap { $0.isFinite ? $0 : nil } ?? bounds.width }
}

/// Dos cosas, una a cada lado; si no caben, la primera arriba de la otra. Son las mismas vistas de las dos formas: un
/// calendario abierto no se cierra si cambia el ancho de lo elegido.
struct BesideOrAbove: Layout {
    private static let gap: CGFloat = 12, lift: CGFloat = 6

    private func areBeside(_ width: CGFloat, _ parts: Subviews) -> Bool {
        parts.reduce(0) { $0 + $1.sizeThatFits(.unspecified).width } + Self.gap <= width + 0.5
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let whole = subviews.map { $0.sizeThatFits(.unspecified) }
        guard let width = proposal.width, width.isFinite else {
            return CGSize(width: whole.reduce(0) { $0 + $1.width } + Self.gap, height: whole.map(\.height).max() ?? 0)
        }
        guard !areBeside(width, subviews) else { return CGSize(width: width, height: whole.map(\.height).max() ?? 0) }
        return CGSize(width: width, height: subviews.reduce(0) { $0 + $1.sizeThatFits(ProposedViewSize(width: width, height: nil)).height } + Self.lift)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let name = subviews.first, let choice = subviews.last else { return }
        if areBeside(proposal.measuredWidth(in: bounds), subviews) {
            name.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            choice.place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        } else {
            let row = ProposedViewSize(width: bounds.width, height: nil)
            name.place(at: bounds.origin, proposal: row)
            choice.place(at: CGPoint(x: bounds.minX, y: bounds.maxY), anchor: .bottomLeading, proposal: row)
        }
    }
}

/// Botones del mismo peso, lado a lado y del mismo ancho mientras sus palabras quepan enteras; si no, uno debajo del otro.
/// En un iPhone chico «Crear evento» se partía en dos y quedaba más alto que «Crear tarea».
struct EvenButtons: Layout {
    var spacing: CGFloat = 12
    private static let gap: CGFloat = 8

    /// El ancho de cada uno, o nada si van uno debajo del otro.
    private func widths(_ width: CGFloat, _ buttons: Subviews) -> [CGFloat]? {
        let own = buttons.map { $0.sizeThatFits(.unspecified).width.rounded(.up) }, count = CGFloat(max(buttons.count, 1))
        let room = width - spacing * (count - 1), spare = room - own.reduce(0, +)
        if own.allSatisfy({ $0 <= room / count }) { return own.map { _ in room / count } }
        return spare >= 0 ? own.map { $0 + spare / count } : nil
    }

    private func height(_ button: LayoutSubview, _ width: CGFloat) -> CGFloat { button.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let width = proposal.width, width.isFinite else {
            let own = subviews.map { $0.sizeThatFits(.unspecified) }
            return CGSize(width: own.reduce(0) { $0 + $1.width.rounded(.up) } + spacing * CGFloat(max(own.count - 1, 0)), height: own.map(\.height).max() ?? 0)
        }
        if let widths = widths(width, subviews) {
            return CGSize(width: width, height: zip(subviews, widths).map { height($0, $1) }.max() ?? 0)
        }
        return CGSize(width: width, height: subviews.reduce(0) { $0 + height($1, width) } + Self.gap * CGFloat(max(subviews.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var place = bounds.origin
        let whole = proposal.measuredWidth(in: bounds)
        guard let widths = widths(whole, subviews) else {
            for button in subviews {
                button.place(at: place, proposal: ProposedViewSize(width: whole, height: nil))
                place.y += height(button, whole) + Self.gap
            }
            return
        }
        for (button, width) in zip(subviews, widths) {
            button.place(at: place, proposal: ProposedViewSize(width: width, height: nil))
            place.x += width + spacing
        }
    }
}

/// Un formulario de Focus, igual en toda la app: las filas del color de las tarjetas (en oscuro, el iPhone las pinta de
/// un gris que no calza con el resto), el fondo de Focus y un título que no se mezcla con lo que pasa por debajo.
struct FocusForm<Content: View>: View {
    var glow = 0.3
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Form { Group(content: content).listRowBackground(FocusListLook.row(scheme)) }
            .modifier(FocusListLook(glow: glow))
    }
}

/// Lo mismo, para una lista.
struct FocusList<Content: View>: View {
    var glow = 0.3
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        List { Group(content: content).listRowBackground(FocusListLook.row(scheme)) }
            .listStyle(.insetGrouped)
            .modifier(FocusListLook(glow: glow))
    }
}

struct FocusListLook: ViewModifier {
    var glow = 0.3

    /// En claro sirve el del iPhone, que es el mismo y marca la fila al presionarla. En oscuro no se puede tener las dos cosas.
    static func row(_ scheme: ColorScheme) -> Color? { scheme == .dark ? Theme.Colors.surface : nil }

    func body(content: Content) -> some View {
        content
            .modifier(ReadableTitleBar())
            .scrollContentBackground(.hidden)
            // El `id`: al elegir otro color, las luces del fondo cambian con él.
            .background { FocusAmbientBackground(intensity: glow).id(FocusLook.shared.redraw) }
            .tint(Theme.Colors.focusAccent)
            .labelStyle(WholeLabel())
            .tapSwitches()
    }
}

/// Elegir una cosa entre varias, en la fila de una ficha o de una lista. Con la letra muy grande el menú del iPhone corta
/// lo elegido: ahí va entero debajo de su nombre, y al tocarlo salen las mismas opciones. Nunca con
/// `.pickerStyle(.navigationLink)`: en iOS 17 su página se redibujaba sin parar y la app quedaba pegada.
struct ChoiceRow<Value: Hashable>: View {
    private let name: String, detail: String?
    private let values: [Value]
    @Binding private var selection: Value
    private let label: (Value) -> String
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isTall = false

    init(_ name: String, detail: String? = nil, _ values: [Value], selection: Binding<Value>, label: @escaping (Value) -> String) {
        self.name = name
        self.detail = detail
        self.values = values
        _selection = selection
        self.label = label
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            Menu { picker } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        title.foregroundStyle(Theme.Colors.textPrimary)
                        Text(label(selection)).foregroundStyle(Theme.Colors.focusAccent)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(Theme.Colors.focusAccent)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
        } else {
            picker.pickerStyle(.menu)
                .onGeometryChange(for: Bool.self) { $0.size.height > 52 } action: { isTall = $0 }
                // Un valor largo no cabe al lado: el iPhone lo pone debajo y deja el nombre pegado al borde.
                .padding(.vertical, isTall ? 8 : 0)
        }
    }

    private var picker: some View {
        Picker(selection: $selection) { ForEach(values, id: \.self) { Text(label($0)).tag($0) } } label: { title }
    }

    @ViewBuilder private var title: some View {
        if let detail { SettingsLabel(name, detail) } else { Text(name) }
    }
}

extension View {
    /// El título de una hoja con un botón a cada lado. Si no cabe entre los dos se achica: el del iPhone se corta. Hasta la
    /// mitad, porque con letra grande crecen también los botones: en un iPhone chico, con menos se leía «Nuevo even…».
    func focusSheetTitle(_ title: String) -> some View {
        navigationTitle(title).navigationBarTitleDisplayMode(.inline).toolbar {
            ToolbarItem(placement: .principal) {
                Text(title).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    /// Una hoja que no llena la pantalla. Desde iOS 26 es de vidrio y, sin este fondo, las filas quedan grises. Antes no hace falta, y en
    /// iOS 17 congelaba Focus: con altura, fondo y `opensRoutes` u `opensReach` a la vez, la hoja se mide sin parar.
    @ViewBuilder
    func focusPartialSheet(_ heights: Set<PresentationDetent>) -> some View {
        if #available(iOS 26, *) {
            presentationDetents(heights).presentationBackground(Theme.Colors.background)
        } else {
            presentationDetents(heights)
        }
    }
}

/// El papel del botón que borra al deslizar una fila. Con `.destructive`, iOS saca la fila antes de que cambie lo que muestra la lista,
/// y después la pone al día otra vez. En iOS 17 Focus se cerró una vez en ese segundo paso: ahí va sin papel, con un solo cambio.
extension ButtonRole {
    static var sweep: ButtonRole? {
        if #available(iOS 18, *) { return .destructive } else { return nil }
    }
}

/// El alto de las hojas donde se arma una frase o un encargo. En un iPhone chico, una parte de la pantalla no basta: la última línea
/// quedaba detrás del botón.
extension PresentationDetent {
    static let sentence = custom(SentenceHeight.self), errand = custom(ErrandHeight.self)
    static func enough(_ share: CGFloat, of whole: CGFloat) -> CGFloat { min(whole, max(whole * share, 540)) }

    private struct SentenceHeight: CustomPresentationDetent {
        static func height(in context: Context) -> CGFloat? { PresentationDetent.enough(0.7, of: context.maxDetentValue) }
    }
    private struct ErrandHeight: CustomPresentationDetent {
        static func height(in context: Context) -> CGFloat? { PresentationDetent.enough(0.76, of: context.maxDetentValue) }
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    let symbol: String
    let title: String
    var message: String? = nil
    var actionLabel: String? = nil
    var action: (() -> Void)? = nil
    /// Keeps an optional Nova symbol while using the same native button style.
    var aiStyledAction: Bool = false

    var body: some View {
        VStack(spacing: Theme.Spacing.lg) {
            Image(systemName: symbol)
                .font(.largeTitle.weight(.light))
                .foregroundStyle(Theme.Colors.focusAccent)
                .accessibilityHidden(true)

            VStack(spacing: Theme.Spacing.sm) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                if let message {
                    Text(message)
                        .font(.body)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 360)

            if let actionLabel, let action {
                Button {
                    HapticManager.shared.tap()
                    action()
                } label: {
                    HStack(spacing: Theme.Spacing.sm) {
                        if aiStyledAction {
                            Image(systemName: "sparkles")
                                .accessibilityHidden(true)
                        }
                        Text(actionLabel)
                    }
                    .font(.headline)
                    .frame(minWidth: 44)
                }
                .buttonStyle(FocusPrimaryButtonStyle())
                .tint(Theme.Colors.focusAccent)
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Filter chip

struct FilterChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: {
            HapticManager.shared.tick()
            action()
        }) {
            Text(label)
                .font(Theme.Typography.subheadEmphasized)
                .foregroundStyle(isSelected ? .white : Theme.Colors.textSecondary)
                .padding(.horizontal, Theme.Spacing.md + 2)
                .padding(.vertical, Theme.Spacing.sm)
                .background(
                    Capsule()
                        .fill(isSelected ? Theme.Colors.focusAccent : Theme.Colors.surface)
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isSelected ? Color.clear : Theme.Colors.border,
                                    lineWidth: Theme.Stroke.hairline
                                )
                        )
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - StatePill (etiqueta de tipo/sección/estado)

struct StatePill: View {
    let label: String
    let tint: Color
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .semibold))
            }
            // Theme 2.0: caption mono + tracking opinado. SF Mono medium
            // da mejor density visual para badges UPPERCASE que SF Pro.
            Text(label.uppercased())
                .font(Theme.Typography.captionMono)
                .tracking(Theme.Tracking.captionMono)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(tint.opacity(0.10))
        )
    }
}

// MARK: - Section header

/// El encabezado de una pantalla: en Tareas y Agenda queda a la misma altura que el saludo de Hoy.
struct FocusPageIntro: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).focusScreenTitle()
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("page.title")
            TurningText(subtitle)
                .font(.subheadline.weight(.medium)).monospacedDigit()
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
    }
}

/// El círculo de una opción, elegida o no. Con las letras de accesibilidad crece menos que el texto: si no, le quita
/// lugar y parte las palabras largas («Vacacio-nes»).
struct ChoiceMark: View {
    let isOn: Bool

    var body: some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.title3)
            .foregroundStyle(isOn ? Theme.Colors.focusAccent : Theme.Colors.textTertiary)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .accessibilityHidden(true)
    }
}

/// El círculo de una tarea: se llena antes de que se vaya, para alcanzar a ver que quedó hecha.
struct TaskCheck: View {
    let isDone: Bool
    var height: CGFloat = 44
    let action: () -> Void
    @State private var isFilling = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isFull = isDone || isFilling
        Button {
            guard !isDone, !reduceMotion else { return action() }
            guard !isFilling else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.7)) { isFilling = true }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(260))
                action()
                // La fila que se va conserva su círculo lleno: vaciándolo al tiro, se iba en azul.
                try? await Task.sleep(for: .milliseconds(500))
                isFilling = false
            }
        } label: {
            Image(systemName: isFull ? "checkmark.circle.fill" : "circle")
                .font(.title2.weight(.light))
                .foregroundStyle(isFull ? Theme.Colors.success : Theme.Colors.focusAccent)
                .contentTransition(.symbolEffect(.replace))
                // Con la letra más grande de todas se salía de su espacio y tocaba el título.
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .frame(width: 44, height: height)
                .contentShape(Rectangle())
        }
    }
}

/// Cuánto falta o cuánto queda. Cambia cada minuto sin saltos.
struct EventCountdownView: View {
    let countdown: EventCountdown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            TurningText([countdown.left, countdown.until].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline).monospacedDigit().foregroundStyle(Theme.Colors.textSecondary)
                .accessibilityIdentifier("today.countdown")
            if let progress = countdown.progress { FocusProgressLine(progress: progress) }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: countdown)
    }
}

/// El título de una parte de la pantalla, con cuántas cosas tiene.
struct FocusSectionTitle: View {
    let title: String
    var count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            // Una sola palabra se achica antes de partirse: «Próximamente», con la letra más grande de todas.
            Text(title).focusSectionTitle()
                .lineLimit(title.contains(" ") ? nil : 1).minimumScaleFactor(title.contains(" ") ? 1 : 0.6)
            if let count {
                Text("\(count)").font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(Theme.Colors.textSecondary)
                    .contentTransition(.numericText())
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack {
            Text(title.uppercased())
                .sectionLabelStyle()
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textTertiary)
                    .tracking(0.4)
            }
        }
    }
}

// MARK: - Round icon badge

struct IconBadge: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 36
    var filled: Bool = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(filled ? .white : tint)
            .frame(width: size, height: size)
            .background(
                Circle()
                    .fill(filled ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.12)))
            )
    }
}

// MARK: - FocusAmbientCanvas (background animado tipo Gemini)
//
// Componente reutilizable que pinta el FONDO de las pantallas principales
// con sensación de IA viva: 2 halos radiales (cobalto + violet) que se
// desplazan lentamente en direcciones opuestas. Cuando Nova está activa
// (listening/thinking) los halos se intensifican y se mueven más rápido.
//
// Objetivo: que Focus se sienta como una app IA premium, no plana. Sin
// blur dinámico, sin TimelineView por frame — solo 2 Circles con
// RadialGradient + withAnimation repeatForever. Performance estable.
//
// Reemplaza el patrón anterior `Theme.Colors.background.ignoresSafeArea()
// + AmbientCalmRadial` con un solo componente coherente para Mi Día,
// Nova, Calendario, Tareas.

enum FocusAmbientState: Equatable {
    case idle        // Pantalla en reposo — halos calmados, ciclo lento (12s).
    case listening   // Nova escuchando voz — halos intensificados (5s).
    case thinking    // Nova procesando — halos respirando (7s).
    case success     // Acción completada — pulso breve (8s).
}

struct FocusAmbientCanvas: View {
    var state: FocusAmbientState = .idle

    @State private var phase: Bool = false

    var body: some View {
        // v5 fix: GeometryReader + .position() + .clipped() para que el
        // background NUNCA empuje el layout del contenido encima. La
        // versión anterior usaba `.offset()` con frames gigantes (640x640)
        // — al ser child de un ZStack padre, el ZStack heredaba ese
        // tamaño y desplazaba el contenido a la izquierda.
        //
        // Reglas del nuevo container:
        // - GeometryReader provee dimensiones reales de la pantalla.
        // - Halos posicionados con .position() absoluta (no .offset()).
        // - Tamaños de halos relativos a screen width (siempre proporcional).
        // - El ZStack interno se clava a width/height de la pantalla.
        // - .clipped() corta cualquier halo que se desborde.
        // - .ignoresSafeArea() afuera del GeometryReader para llenar bordes.
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                // Canvas base — el cobalto-slate del Theme.
                Theme.Colors.background

                // v6: gradiente lineal vertical canvas→blanco. Da la
                // sensación "respira hacia blanco" en la mitad inferior:
                // arriba mantiene la identidad cobalto, abajo abre aire.
                // Menos saturación general sin perder el tinte azul.
                LinearGradient(
                    gradient: Gradient(stops: [
                        .init(color: Color.white.opacity(0.0), location: 0.0),
                        .init(color: Color.white.opacity(0.0), location: 0.30),
                        .init(color: Color.white.opacity(0.55), location: 1.0),
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Halo COBALTO — flota arriba-izquierda.
                haloCircle(
                    color: Theme.Colors.focusAccent,
                    diameter: w * 1.4
                )
                .opacity(focusOpacity)
                .position(
                    x: phase ? w * 0.10 : -w * 0.05,
                    y: phase ? -h * 0.20 : -h * 0.05
                )

                // Halo VIOLET (Nova) — flota abajo-derecha.
                haloCircle(
                    color: Theme.Colors.novaAccent,
                    diameter: w * 1.25
                )
                .opacity(novaOpacity)
                .position(
                    x: phase ? w * 1.05 : w * 0.85,
                    y: phase ? h * 1.20 : h * 1.05
                )

                // Halo extra solo cuando IA está activa — cruza el centro.
                if state == .listening || state == .thinking {
                    haloCircle(
                        color: Theme.Colors.novaAccent,
                        diameter: w * 0.85
                    )
                    .opacity(0.22)
                    .position(
                        x: phase ? w * 0.35 : w * 0.65,
                        y: phase ? h * 0.60 : h * 0.40
                    )
                }
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            // v7 fix performance: diferimos el inicio de la animación de
            // halos 450ms. SwiftUI monta las 4 vistas tab eager — si cada
            // FocusAmbientCanvas arranca su `withAnimation(repeatForever)`
            // simultáneamente en el primer mount, se compite por el main
            // thread y se siente jank en la primera interacción. Con el
            // delay, el primer paint y el primer tap entran limpios; los
            // halos arrancan a moverse después.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 450_000_000)
                startAnimation()
            }
        }
        .onChange(of: state) { _, _ in startAnimation() }
    }

    private func startAnimation() {
        // Reinicia el ciclo con la duración del estado actual. SwiftUI
        // interpola desde la posición actual hacia el target — la
        // transición entre states se siente fluida.
        withAnimation(.easeInOut(duration: cycleDuration).repeatForever(autoreverses: true)) {
            phase.toggle()
        }
    }

    /// Intensidad del halo COBALTO según estado. v6: bajamos un punto para
    /// que el canvas respire — antes 1.00 idle saturaba sobre el fondo
    /// claro. Sigue dando presencia cobalto sin sentirse pesado.
    private var focusOpacity: Double {
        switch state {
        case .idle:      return 0.75
        case .listening: return 1.05
        case .thinking:  return 0.95
        case .success:   return 0.95
        }
    }

    /// Intensidad del halo VIOLET (Nova) según estado.
    private var novaOpacity: Double {
        switch state {
        case .idle:      return 0.62
        case .listening: return 1.15
        case .thinking:  return 1.05
        case .success:   return 0.85
        }
    }

    /// Duración del ciclo (segundos). Idle muy lento (calma); listening
    /// más rápido (energía visible).
    private var cycleDuration: Double {
        switch state {
        case .idle:      return 12.0
        case .listening: return 5.0
        case .thinking:  return 7.0
        case .success:   return 8.0
        }
    }

    /// Un halo radial gaussian-like. RadialGradient nativo — cero blur
    /// dinámico. v6: bajamos opacidades de stops (0.42→0.32 centro,
    /// 0.20→0.12 medio) para que respire más limpio. El fade vertical
    /// del LinearGradient encima da la sensación "respira hacia blanco".
    private func haloCircle(color: Color, diameter: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    gradient: Gradient(stops: [
                        .init(color: color.opacity(0.32), location: 0.0),
                        .init(color: color.opacity(0.12), location: 0.50),
                        .init(color: color.opacity(0.0),  location: 1.0),
                    ]),
                    center: .center,
                    startRadius: 0,
                    endRadius: diameter / 2
                )
            )
            .frame(width: diameter, height: diameter)
    }
}

// MARK: - Buttons system (Theme 2.0 — Precision Etherealism)
//
// Familia de 4 botones primarios usados en toda la app. Antes cada vista
// definía sus propios botones a mano (capsule + fill + shadow + text);
// con Theme 2.0 unificamos en componentes con motion + haptics tokenizados.
//
// Reglas comunes:
// - Altura 48pt fija (área táctil generosa Apple HIG).
// - Radius 14 (md) — más recto que los chips/cards (lg=18) por contraste.
// - Texto callout 13pt medium (size de botón estándar Apple).
// - Scale 0.96 + MotionSnap (120ms) al tap, return spring settle.

/// Botón primario — gradient FocusDeep + texto blanco.
/// Para CTAs principales: "Empezar", "Enviar código", "Crear evento".
struct FocusPrimaryButton: View {
    let label: String
    var icon: String? = nil
    var fullWidth: Bool = true
    var action: () -> Void

    @State private var isPressed: Bool = false

    var body: some View {
        Button(action: {
            HapticManager.shared.tap()
            action()
        }) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .bold))
                }
                Text(label)
                    .font(Theme.Typography.callout)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: 48)
            .padding(.horizontal, fullWidth ? 0 : Theme.Spacing.xl)
            .background(
                Capsule()
                    .fill(Theme.Colors.focusDeepGradient)
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.5)
            )
            .shadow(
                color: Theme.Colors.focusAccent.opacity(0.32),
                radius: 14,
                x: 0,
                y: 5
            )
            .scaleEffect(isPressed ? 0.96 : 1.0)
            .animation(Theme.Motion.snapTap, value: isPressed)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

/// Botón secundario — surface elevated + border hairline + texto secondary.
/// Para acciones de soporte: "Cancelar", "Volver", "Reintentar".
struct FocusSecondaryButton: View {
    let label: String
    var icon: String? = nil
    var fullWidth: Bool = true
    var action: () -> Void

    @State private var isPressed: Bool = false

    var body: some View {
        Button(action: {
            HapticManager.shared.tick()
            action()
        }) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .medium))
                }
                Text(label)
                    .font(Theme.Typography.callout)
                    .fontWeight(.medium)
            }
            .foregroundStyle(Theme.Colors.textSecondary)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: 48)
            .padding(.horizontal, fullWidth ? 0 : Theme.Spacing.xl)
            .background(
                Capsule()
                    .fill(Theme.Colors.surfaceL2)
                    .overlay(
                        Capsule()
                            .strokeBorder(Theme.Colors.borderHairline, lineWidth: Theme.Stroke.hairline)
                    )
            )
            .scaleEffect(isPressed ? 0.98 : 1.0)
            .animation(Theme.Motion.snapTap, value: isPressed)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

/// Botón ghost — sin fill ni border. Solo texto colored.
/// Para acciones discretas inline: "Saltar", "Más tarde", "Ver detalles".
struct FocusGhostButton: View {
    let label: String
    var icon: String? = nil
    var tint: Color = Theme.Colors.focusAccent
    var action: () -> Void

    @State private var isPressed: Bool = false

    var body: some View {
        Button(action: {
            HapticManager.shared.tick()
            action()
        }) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                }
                Text(label)
                    .font(Theme.Typography.callout)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(tint)
            .opacity(isPressed ? 0.6 : 1.0)
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, Theme.Spacing.sm)
            .contentShape(Rectangle())
            .animation(Theme.Motion.snapTap, value: isPressed)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

/// Botón destructivo — fondo dangerSoft + texto danger.
/// Para acciones irreversibles: "Eliminar evento", "Borrar todo".
///
/// Variante hold-to-confirm: cuando `holdToConfirm = true`, el botón debe
/// mantenerse presionado por 1 segundo. Durante ese tiempo, una barra
/// horizontal rojo sólido crece como confirmación visual. Soltar antes
/// cancela el hold y vuelve a vacío.
struct FocusDestructiveButton: View {
    let label: String
    var icon: String? = "trash"
    var holdToConfirm: Bool = false
    var fullWidth: Bool = true
    var action: () -> Void

    @State private var isPressed: Bool = false
    @State private var holdProgress: CGFloat = 0
    @State private var holdTask: Task<Void, Never>? = nil

    var body: some View {
        Button(action: {
            if !holdToConfirm {
                HapticManager.shared.warning()
                action()
            }
        }) {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.Colors.dangerSoft)

                // Barra de progreso del hold (sólo si holdToConfirm).
                if holdToConfirm {
                    GeometryReader { geo in
                        Capsule()
                            .fill(Theme.Colors.danger)
                            .frame(width: geo.size.width * holdProgress)
                            .opacity(0.85)
                    }
                }

                HStack(spacing: 8) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .bold))
                    }
                    Text(label)
                        .font(Theme.Typography.callout)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(holdProgress > 0.6 ? Color.white : Theme.Colors.danger)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .padding(.horizontal, fullWidth ? 0 : Theme.Spacing.xl)
            }
            .frame(height: 48)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Theme.Colors.danger.opacity(0.20), lineWidth: 0.5)
            )
            .scaleEffect(isPressed && !holdToConfirm ? 0.96 : 1.0)
            .animation(Theme.Motion.snapTap, value: isPressed)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        isPressed = true
                        if holdToConfirm {
                            startHold()
                        }
                    }
                }
                .onEnded { _ in
                    isPressed = false
                    if holdToConfirm {
                        cancelHold()
                    }
                }
        )
    }

    private func startHold() {
        holdTask?.cancel()
        holdTask = Task {
            let steps = 60
            for i in 1...steps {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: 1_000_000_000 / UInt64(steps))
                await MainActor.run {
                    withAnimation(.linear(duration: 0.016)) {
                        holdProgress = CGFloat(i) / CGFloat(steps)
                    }
                }
            }
            // Hold completo → ejecutar acción.
            await MainActor.run {
                HapticManager.shared.warning()
                action()
                holdProgress = 0
            }
        }
    }

    private func cancelHold() {
        holdTask?.cancel()
        withAnimation(Theme.Motion.snapTap) {
            holdProgress = 0
        }
    }
}

// MARK: - FocusBadge — pill numérico/indicador

/// Badge pequeño para notificaciones / contadores. Usa CaptionMono.
/// Para usar como indicador de status (PRÓXIMO/EN CURSO/etc) preferir StatePill.
struct FocusBadge: View {
    let label: String
    var tint: Color = Theme.Colors.novaAccent
    var fillStyle: AnyShapeStyle? = nil

    var body: some View {
        Text(label)
            .font(Theme.Typography.captionMono)
            .tracking(Theme.Tracking.captionMono)
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .frame(minWidth: 18, minHeight: 18)
            .background(
                Capsule()
                    .fill(fillStyle ?? AnyShapeStyle(tint))
            )
    }
}

// MARK: - FocusToggle — switch custom con FocusDeep gradient

/// Toggle custom que reemplaza UISwitch nativo (verde sistema) por uno
/// con gradient FocusDeep cuando activo. Más coherente con la marca Focus.
///
/// Uso: `FocusToggle(isOn: $value)` — drop-in replacement para `Toggle`
/// SwiftUI estándar. El label se renderiza separado por convención.
struct FocusToggle: View {
    @Binding var isOn: Bool
    var disabled: Bool = false

    private let width: CGFloat = 51
    private let height: CGFloat = 31
    private let nodeSize: CGFloat = 27

    var body: some View {
        Button {
            HapticManager.shared.tick()
            withAnimation(Theme.Spring.settle) {
                isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                // Track — gradient FocusDeep cuando activo, gris cuando off.
                Capsule()
                    .fill(
                        isOn
                            ? AnyShapeStyle(Theme.Colors.focusDeepGradient)
                            : AnyShapeStyle(Theme.Colors.surfaceL2)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                isOn ? Color.clear : Theme.Colors.borderSoft,
                                lineWidth: Theme.Stroke.hairline
                            )
                    )
                    .frame(width: width, height: height)

                // Node deslizante — blanco con sombra táctil + leve overhang.
                Circle()
                    .fill(Color.white)
                    .frame(width: nodeSize, height: nodeSize)
                    .shadow(color: .black.opacity(0.18), radius: 2.5, y: 1.5)
                    .padding(.horizontal, 2)
            }
            .opacity(disabled ? 0.45 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

// MARK: - El lugar y el aviso de una actividad

/// El lugar o el aviso de una actividad, debajo de su nombre. Los dibujos comparten columna: así las palabras parten a la
/// misma altura en todos los renglones, en Hoy y en Agenda.
struct ActivityNote: View {
    private let text: String, symbol: String

    init(_ text: String, _ symbol: String) {
        self.text = text
        self.symbol = symbol
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: symbol).iconColumn(13).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
    }
}

/// Cuándo avisa y qué recuerda ese aviso: «30 minutos antes y a la hora», «Llevar la toalla». Y lo que Focus le suma: «Lleva toalla y lentes».
struct AlertNotes: View {
    @EnvironmentObject private var store: FocusDataStore
    let event: FocusEvent

    var body: some View {
        if let alert = event.alertLabel { ActivityNote(alert, event.alertSymbol) }
        ForEach(event.alertNotes, id: \.self) { ActivityNote($0, "text.bubble") }
        ForEach(store.companions(of: event)) { ActivityNote($0.text, $0.symbol) }
    }
}

/// Lo que dura todo el día: una línea, sin tarjeta. `isShort` (en Hoy): si hay más de una, cuántas más.
struct AllDayLine: View {
    let events: [FocusEvent]
    var isShort = false

    /// «Todo el día: Retiro de equipo y 2 más».
    static func text(_ events: [FocusEvent]) -> String {
        guard let first = events.first else { return "" }
        return "Todo el día: \(first.title)" + (events.count > 1 ? " y \(events.count - 1) más" : "")
    }

    var body: some View {
        if isShort { line(Self.text(events)) } else { ForEach(events) { line("Todo el día: \($0.title)") } }
    }

    private func line(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "sun.horizon").font(.footnote).foregroundStyle(Theme.Colors.focusAccent).leavesRoomForWords().accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).multilineTextAlignment(.leading)
    }
}

// MARK: - Link de un evento

/// Entra a la videollamada con un toque, como el botón del Calendario del iPhone.
struct EventLinkButton: View {
    let link: EventLink
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            HapticManager.shared.tap()
            openURL(link.url)
        } label: {
            Label(link.title, systemImage: link.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.Colors.focusAccent)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Copiar link", systemImage: "doc.on.doc") { UIPasteboard.general.url = link.url }.labelStyle(.automatic)
        }
        .accessibilityHint("Abre \(link.url.host ?? "el link")")
        .accessibilityIdentifier("event.link")
    }
}

// MARK: - El asistente y el calendario del iPhone

/// Los eventos del iPhone van a la IA solo si la persona dice que sí: se
/// explica y se pregunta una vez. Después se cambia en Ajustes.
struct CalendarUseQuestion: View {
    @EnvironmentObject private var store: FocusDataStore
    var fold: Fold?

    static let title = "¿El asistente usa tu calendario?"
    static let detail = "Ya ves los eventos de tu iPhone en Focus. Si lo permites, puedes pedirle «mueve la reunión de las 11» o preguntarle a qué hora te desocupas."
    static let footnote = "Cuando le escribes, el título, el día y la hora de tus próximos eventos se envían a OpenAI; si preguntas por algo que ya pasó, también los de eventos anteriores que sirvan para responderte. Tu Calendario del iPhone no se modifica."

    var body: some View {
        OfferPanel(title: Self.title, detail: Self.detail, identifier: "calendarUse", fold: fold) {
            Image(systemName: "calendar")
        } content: {
            OfferColumn {
                Text(Self.footnote).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                OfferActions(main: .init(title: "Sí, que lo use", identifier: "calendarUse.allow") { store.updateSettings { $0.assistantUsesCalendar = true } },
                             other: .init(title: "Solo mostrarlo", identifier: "calendarUse.deny") { store.updateSettings { $0.assistantUsesCalendar = false } })
            }
        }
    }
}

// MARK: - Su ciudad

/// Debajo de una recomendación, cuando Focus no sabe dónde vive la persona: con un toque sale el
/// permiso de ubicación de Apple y Focus recomienda de nuevo, más cerca.
struct CityOfferCard: View {
    let offer: FocusDataStore.CityOffer
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: "location")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if offer == .searching {
                ProgressView().frame(minHeight: 44)
            } else {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 16))
                layout {
                    Button(action: accept) { Text(action).focusTapTarget() }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("city.use")
                    Button { store.declineCity() } label: { Text("Ahora no").focusTapTarget() }
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityIdentifier("city.notNow")
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city.offer")
    }

    private var title: String {
        switch offer {
        case .offered: return "¿Te recomiendo lugares más cerca?"
        case .searching: return "Buscando tu ciudad…"
        case .denied: return "Falta el permiso de ubicación"
        case .unavailable: return "No encontré tu ciudad"
        }
    }

    private var detail: String {
        switch offer {
        case .offered: return "El iPhone te pide permiso y Focus sabe en qué ciudad estás. Guarda solo la ciudad, no tu ubicación exacta."
        case .searching: return "Toma unos segundos."
        case .denied: return "Actívalo en los Ajustes del iPhone, en Ubicación, y vuelve a tocar aquí. O escríbele a Focus en qué ciudad vives."
        case .unavailable: return "Puede ser la señal. Prueba otra vez o escríbele a Focus en qué ciudad vives."
        }
    }

    private var action: String {
        switch offer {
        case .offered, .searching: return "Usar mi ubicación"
        case .denied: return "Abrir Ajustes"
        case .unavailable: return "Probar otra vez"
        }
    }

    private func accept() {
        guard offer == .denied else { return store.useMyCity() }
        store.reofferCity()
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}

// MARK: - Lo guardado antes de entrar

/// Al entrar a su cuenta, la persona deja de ver lo que anotó sin ella: es otra agenda.
/// Se le ofrece llevarlo, y no se hace solo porque el iPhone puede ser de otra persona.
struct GuestDataOffer: View {
    let count: Int
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager

    static func title(_ count: Int) -> String {
        count == 1 ? "Hay 1 cosa guardada en este iPhone" : "Hay \(count) cosas guardadas en este iPhone"
    }

    var body: some View {
        OfferPanel(title: Self.title(count),
                   detail: count == 1 ? "Se anotó sin entrar a ninguna cuenta. ¿La añades a la tuya?" : "Se anotaron sin entrar a ninguna cuenta. ¿Las añades a la tuya?",
                   identifier: "today.guest") {
            Image(systemName: "tray.and.arrow.down")
        } content: {
            OfferColumn {
                OfferActions(main: .init(title: "Añadir a mi cuenta", identifier: "today.guest.add", act: add),
                             other: .init(title: "Ahora no", identifier: "today.guest.dismiss") {
                                 store.declineGuestOffer()
                                 toast.show(.info("Quedan en Ajustes › Tu cuenta"))
                             })
            }
        }
    }

    private func add() {
        let one = count == 1
        guard store.importGuestDataIntoCurrentAccount(onlyOffered: true) else {
            return toast.show(.warning(store.localSaveError ?? "No pude añadirlas. Inténtalo de nuevo."))
        }
        toast.show(.success(one ? "Ya está en tu cuenta. Mírala en Tareas o en Agenda." : "Ya están en tu cuenta. Míralas en Tareas y en Agenda."))
    }
}

/// La sesión se cerró desde la web o en otro aparato. El día sigue a la vista y avisando:
/// lo que falta es volver a entrar para que se guarde en la cuenta.
struct SessionEndedCard: View {
    static let detail = "Tu sesión se cerró. Tus cosas siguen aquí, con sus avisos. Entra otra vez para que se guarden en tu cuenta."
    static let detailWithNothingHere = "Tu sesión se cerró. Entra otra vez para traer tus cosas a este iPhone."
    static let action = "Entrar otra vez"

    /// En este iPhone hay algo guardado de la cuenta.
    var hasThings = true
    @Environment(\.focusSignIn) private var focusSignIn

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Entra otra vez a tu cuenta", systemImage: "person.crop.circle.badge.exclamationmark")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(hasThings ? Self.detail : Self.detailWithNothingHere)
                .font(.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { focusSignIn() } label: { Text(Self.action).focusTapTarget() }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
                .accessibilityIdentifier("today.sessionEnded.signIn")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.sessionEnded")
    }
}

// MARK: - Consentimiento IA (Guideline 5.1.2(i))

/// Sheet que se presenta ANTES del primer mensaje a Nova que sale al
/// backend: nombra a los proveedores de IA externos y pide permiso
/// explícito. El caller retiene el texto pendiente y decide qué hacer en
/// cada cierre (`onAccept` reenvía; `onDecline` devuelve el texto al input).
/// Compartida por Mi Día (inline) y la tab Nova (chat).
struct NovaAIConsentSheet: View {
    let onAccept: () -> Void
    let onDecline: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                HStack(alignment: .top, spacing: Theme.Spacing.md) {
                    IconBadge(symbol: "sparkles", tint: Theme.Colors.novaAccent, size: 40)
                    Text("\(AssistantBrand.displayName) usa IA externa")
                        .font(Theme.Typography.title2)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                .padding(.top, Theme.Spacing.xl)

                Text("Para responder, tu mensaje, parte de la conversación reciente y el contexto necesario de Focus (eventos, tareas y memorias cuyo uso esté activado) se envían a **OpenAI**, nuestro proveedor de inteligencia artificial. Los eventos del calendario del iPhone y lo de otras apps van solo si las conectas y lo permites. No usamos tus datos para publicidad ni los vendemos.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Focus también te escribe durante el día. Para prepararlo, lo mismo se envía una o dos veces al día, al abrir Focus. Puedes apagarlo cuando quieras en Ajustes › Cuándo te escribe.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Si le dejas un encargo, OpenAI lo busca en internet. La búsqueda no lleva tu nombre, los de otras personas ni tu agenda.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("El audio del dictado se transcribe en tu iPhone. Puedes revisar el texto antes de enviarlo. Puedes retirar este permiso en Ajustes › Privacidad y seguir creando tareas y eventos manualmente.")
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let url = URL(string: "https://www.usefocus.me/privacidad") {
                    Link("Más información en la Política de Privacidad", destination: url).tapsOnly()
                        .font(Theme.Typography.bodyBold)
                        .foregroundStyle(Theme.Colors.novaAccent)
                        .fixedSize(horizontal: false, vertical: true)
                }

            }
            .padding(.horizontal, Theme.Spacing.xl)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Theme.Spacing.md) {
                Button(action: onAccept) {
                    Label("Aceptar y continuar", systemImage: "checkmark")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(FocusPrimaryButtonStyle())
                Button {
                    HapticManager.shared.tap()
                    onDecline()
                } label: {
                    Text("Ahora no")
                        .font(Theme.Typography.bodyBold)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).tapsOnly()
            }
            .padding(.horizontal, Theme.Spacing.xl)
            .padding(.vertical, Theme.Spacing.lg)
            .background(Theme.Colors.background.opacity(0.96))
        }
        .background { FocusAmbientBackground(intensity: 0.25) }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        // Cerrar con swipe = no aceptar; el caller conserva el borrador.
        .interactiveDismissDisabled(false)
    }
}
