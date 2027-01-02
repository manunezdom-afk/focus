import SwiftUI
import UIKit

/// Focus visual language: pearl / ink, a restrained blue–iris light, and native Dynamic Type.
enum Theme {
    enum Colors {
        static let background = adaptive(light: 0xF5F7FC, dark: 0x0D111C)
        static let canvasL0 = background
        static let surface = adaptive(light: 0xFFFFFF, dark: 0x191F2F)
        static let surfaceL1 = surface
        static let surfaceElevated = surface
        static var surfaceHigh: Color { chosen.quiet }
        static var surfaceL2: Color { surfaceHigh }
        static var surfaceTinted: Color { chosen.tint }
        static let border = adaptive(light: 0xDAE1F0, dark: 0x36425C)
        /// El filo de arriba de lo que brilla.
        static let light = Color(uiColor: UIColor { UIColor(white: 1, alpha: $0.userInterfaceStyle == .dark ? 0.16 : 0.8) })
        static let borderEmphasis = Color(uiColor: .separator)
        static let borderHairline = border
        static let borderSoft = border
        /// La línea entre una cosa y otra. La del sistema, de noche, casi no se veía sobre las tarjetas.
        static let line = Color(uiColor: UIColor {
            $0.userInterfaceStyle == .dark ? UIColor(red: 0.78, green: 0.84, blue: 1, alpha: 0.26) : UIColor(red: 0.2, green: 0.24, blue: 0.36, alpha: 0.26)
        })
        static let textPrimary = adaptive(light: 0x192238, dark: 0xF0F3FC)
        static let textSecondary = adaptive(light: 0x56627A, dark: 0xAFBBD2)
        static let textTertiary = textSecondary
        static let textQuaternary = Color(uiColor: .tertiaryLabel)

        // El color que la persona eligió: `FocusPalette`.
        static var focusAccent: Color { chosen.accent }
        static var accentGradient: LinearGradient { LinearGradient(colors: [focusAccent, novaAccent], startPoint: .topLeading, endPoint: .bottomTrailing) }
        // Saturated fills keep white button labels legible in either appearance.
        static var actionGradient: LinearGradient { LinearGradient(colors: [chosen.action, chosen.actionEnd], startPoint: .leading, endPoint: .trailing) }
        static var actionFill: Color { chosen.action }
        /// Un interruptor encendido. En oscuro el acento es pálido, y el botón blanco encima casi no se distinguía.
        static var switchOn: Color { chosen.on }
        static var textOnAccent: Color { chosen.ink }
        static var ambientBlue: Color { chosen.glow }
        static var ambientIris: Color { chosen.halo }
        static var focusAccentSoft: Color { focusAccent.opacity(0.10) }
        static var focusAccentHover: Color { focusAccent }
        static var novaAccent: Color { chosen.second }
        static var novaAccentSoft: Color { focusAccentSoft }
        static var novaAccentDeep: Color { focusAccent }
        static var novaElectric: Color { focusAccent }
        static let novaHalo = Color.clear

        static let success = adaptive(light: 0x187344, dark: 0x7AD6AA)
        static let successSoft = success.opacity(0.10)
        static let warning = adaptive(light: 0x875607, dark: 0xF7C56E)
        static let warningSoft = warning.opacity(0.10)
        static let danger = adaptive(light: 0xBB3344, dark: 0xFF97A6)
        static let dangerSoft = danger.opacity(0.10)
        static var info: Color { focusAccent }
        static var infoSoft: Color { focusAccentSoft }

        static var sectionFoco: Color { focusAccent }
        // Cada tipo de actividad tiene su propio tono para que la línea de la
        // agenda distinga de un vistazo fútbol, familia, trabajo o descanso.
        // «Personal» lleva el café: es el tipo de lo cotidiano (buscar a alguien,
        // comer, trámites).
        static let sectionReunion = adaptive(light: 0x9B526F, dark: 0xE8ACC4)
        static let sectionPersonal = adaptive(light: 0x746039, dark: 0xD8BC89)
        static let sectionEstudio = adaptive(light: 0x7653A4, dark: 0xC6ADF0)
        static let sectionDescanso = adaptive(light: 0x536D7A, dark: 0xADCBD6)
        static let sectionEntrenamiento = adaptive(light: 0x26715B, dark: 0x8DD9B8)
        static let sectionReminder = warning
        static let priorityHigh = danger
        static let priorityMedium = textSecondary
        static let priorityLow = textTertiary
        static let cardShadow = adaptive(light: 0x283F78, dark: 0x000000).opacity(0.06)
        static let cardShadowStrong = cardShadow.opacity(1.5)
        static let modalShadow = Color.clear

        // Source-compatible aliases for components being retired.
        static var focusDeepGradient: LinearGradient { actionGradient }
        static var novaPrismGradient: LinearGradient { flat(focusAccent) }
        static var novaGradient: LinearGradient { flat(focusAccent) }
        static let heroSunsetGradient = flat(surface)
        static let dangerMeltGradient = flat(danger)
        static let ambientCalmRadial = RadialGradient(colors: [.clear, .clear], center: .center, startRadius: 0, endRadius: 1)
        static let novaChatBackground = flat(background)
        static let novaChatHalo = ambientCalmRadial
        static let novaGlassFill = surface
        static var novaGlassUserFill: Color { focusAccentSoft }
        static let novaGlassStroke = border
        static var novaGlassStrokeEmphasis: Color { focusAccent }
        static let novaTextOnDark = textPrimary
        static let novaTextOnDarkSecondary = textSecondary
        static let novaTextOnDarkTertiary = textTertiary
        static var novaLabelOnDark: Color { focusAccent }
        static let novaGlow = Color.clear
        static var novaSendGradient: LinearGradient { flat(focusAccent) }

        /// Antes de iOS 26 las pestañas llevan una raya gris arriba. El contenido ya se desvanece antes de llegar a
        /// ellas: quedan del color del fondo, sin raya.
        @MainActor static func softenTabBar() {
            if #available(iOS 26.0, *) { return }
            let bar = UITabBarAppearance()
            bar.configureWithOpaqueBackground()
            bar.backgroundColor = UIColor { rgb($0.userInterfaceStyle == .dark ? 0x0D111C : 0xF5F7FC) }
            bar.shadowColor = .clear
            UITabBar.appearance().standardAppearance = bar
            UITabBar.appearance().scrollEdgeAppearance = bar
        }

        private static func rgb(_ value: UInt) -> UIColor {
            UIColor(red: CGFloat((value >> 16) & 0xFF) / 255,
                    green: CGFloat((value >> 8) & 0xFF) / 255,
                    blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        }

        /// Los tonos del color elegido. Desde iOS 26 se resuelven al dibujar y cambian solos con la pantalla. Antes, SwiftUI
        /// guarda para siempre lo que resolvió para cada `UIColor`: cada color trae los suyos y lo ya dibujado se dibuja otra
        /// vez (`FocusLook.redraw`). Por eso los que dependen de él son `var` y no `let`.
        private struct Chosen {
            let accent, second, action, actionEnd, on, ink, glow, halo, tint, quiet: Color

            /// `nil`: el que tenga puesto la pantalla.
            init(_ palette: FocusPalette?) {
                func tone(_ pick: @escaping (FocusPalette.Tones) -> (light: Int, dark: Int)) -> Color {
                    Color(uiColor: UIColor { traits in
                        let tone = pick((palette ?? traits.focusPalette).tones)
                        return FocusPalette.rgb(traits.userInterfaceStyle == .dark ? tone.dark : tone.light)
                    })
                }
                accent = tone(\.accent)
                second = tone(\.second)
                action = tone { ($0.action.0, $0.action.0) }
                actionEnd = tone { ($0.action.1, $0.action.1) }
                on = tone { ($0.accent.light, FocusPalette.between($0.accent.dark, $0.action.0)) }
                ink = tone { (0xFFFFFF, $0.ink) }
                glow = tone(\.glow)
                halo = tone(\.halo)
                tint = tone(\.tint)
                quiet = tone(\.quiet)
            }
        }
        private static let live = Chosen(nil)
        private static let fixed = Dictionary(uniqueKeysWithValues: FocusPalette.allCases.map { ($0, Chosen($0)) })
        private static var chosen: Chosen {
            if #available(iOS 26.0, *) { return live }
            return fixed[FocusPalette.current] ?? live
        }

        static func adaptive(light: UInt, dark: UInt) -> Color {
            Color(uiColor: UIColor { traits in
                rgb(traits.userInterfaceStyle == .dark ? dark : light)
            })
        }

        private static func flat(_ color: Color) -> LinearGradient {
            LinearGradient(colors: [color, color], startPoint: .top, endPoint: .bottom)
        }
    }

    enum Typography {
        static let displayHero = Font.system(.largeTitle, design: .default).weight(.medium)
        static let display = Font.largeTitle.weight(.medium)
        static let title = Font.title.bold()
        static let title1 = Font.title2.weight(.semibold)
        static let title2 = Font.title2.weight(.semibold)
        static let title3 = Font.title3.weight(.semibold)
        static let headline = Font.headline
        static let body = Font.body
        static let bodyEmphasized = Font.body.weight(.medium)
        static let bodyBold = Font.body.weight(.semibold)
        static let subhead = Font.subheadline
        static let subheadEmphasized = Font.subheadline.weight(.medium)
        static let callout = Font.callout.weight(.medium)
        static let footnote = Font.footnote
        static let caption = Font.caption
        static let captionEmphasized = Font.caption.weight(.semibold)
        static let timestamp = Font.subheadline.monospacedDigit()
        static let largeNumber = Font.title.bold().monospacedDigit()
        static let captionMono = Font.system(.caption, design: .monospaced)
        static let bodyMono = Font.system(.subheadline, design: .monospaced)
        static let displayMono = Font.system(.title, design: .monospaced).bold()
    }

    enum Tracking {
        static let displayHero: CGFloat = 0
        static let title1: CGFloat = 0
        static let title2: CGFloat = 0
        static let title3: CGFloat = 0
        static let headline: CGFloat = 0
        static let body: CGFloat = 0
        static let callout: CGFloat = 0
        static let captionMono: CGFloat = 0
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let xxxl: CGFloat = 32
        static let huge: CGFloat = 48
        static let bottomBarSafety: CGFloat = 24
    }

    enum Radius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let pill: CGFloat = 999
    }

    enum Stroke {
        static let hairline: CGFloat = 0.5
        static let thin: CGFloat = 1
        static let medium: CGFloat = 1.5
    }

    enum Motion {
        static let snap: Double = 0.12
        static let quick: Double = 0.18
        static let standard: Double = 0.24
        static let slow: Double = 0.3
        static let easeOutQuick = Animation.easeOut(duration: quick)
        static let easeInOutStandard = Animation.easeInOut(duration: standard)
        static let appleSpring = Animation.easeOut(duration: standard)
        static let snapTap = Animation.easeOut(duration: snap)
    }

    enum Spring {
        static let entrance = Animation.easeOut(duration: 0.2)
        static let dismiss = Animation.easeOut(duration: 0.18)
        static let interactive = Animation.interactiveSpring(response: 0.2, dampingFraction: 1)
        static let settle = Animation.easeOut(duration: 0.2)
        static let pop = Animation.easeOut(duration: 0.18)
    }
}

extension View {
    func sectionLabelStyle() -> some View {
        self.font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textSecondary)
    }

    func focusCard(radius: CGFloat = Theme.Radius.lg, padding: CGFloat = Theme.Spacing.lg, shadow: Bool = true) -> some View {
        self.padding(padding)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: radius))
    }

    func focusCardElevated(radius: CGFloat = Theme.Radius.xl, padding: CGFloat = Theme.Spacing.lg, tint: Color? = nil) -> some View {
        self.padding(padding)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.Colors.border, lineWidth: 0.5))
    }

    func novaResultCard(radius: CGFloat = Theme.Radius.xl, padding: CGFloat = Theme.Spacing.xl) -> some View {
        self.padding(padding)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.Colors.border, lineWidth: 0.5))
    }

    func focusCardShadow(strong: Bool = false) -> some View {
        shadow(color: Theme.Colors.cardShadow, radius: strong ? 20 : 12, x: 0, y: 6)
    }

    /// El título de una pantalla, igual en todas.
    func focusScreenTitle() -> some View {
        font(.largeTitle.weight(.semibold)).tracking(-0.8).foregroundStyle(Theme.Colors.textPrimary)
    }

    /// El título de una parte de la pantalla.
    func focusSectionTitle() -> some View {
        font(.title3.weight(.semibold)).tracking(-0.3).foregroundStyle(Theme.Colors.textPrimary)
    }

    /// La tarjeta de Focus, igual en toda la app (`FocusPanel`).
    func focusPanel(first: Bool = true, last: Bool = true) -> some View {
        background { FocusPanel(first: first, last: last) }
    }

    /// Lo que está pasando ahora: la misma tarjeta, con la luz del color elegido.
    func focusHighlight() -> some View {
        background {
            let shape = RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous)
            shape.fill(LinearGradient(colors: [Theme.Colors.focusAccent.opacity(0.17), Theme.Colors.novaAccent.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { shape.strokeBorder(LinearGradient(colors: [Theme.Colors.light, Theme.Colors.focusAccent.opacity(0.14)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
        }
    }

    /// Lo que flota sobre el contenido, como la barra de escribir.
    func focusSurface(radius: CGFloat = 24, padding: CGFloat = 20) -> some View {
        self.padding(padding)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Theme.Colors.border.opacity(0.65), lineWidth: 0.5))
            .shadow(color: Theme.Colors.cardShadow, radius: 18, x: 0, y: 7)
    }
}


/// Una raya fina que se llena.
struct FocusProgressLine: View {
    let progress: Double

    var body: some View {
        Capsule().fill(Theme.Colors.focusAccent.opacity(0.16))
            .overlay {
                GeometryReader { area in
                    Capsule().fill(Theme.Colors.actionGradient).frame(width: max(4, area.size.width * min(max(progress, 0), 1)))
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)
    }
}

/// Casi lisa y con un filo delgado; la sombra es solo de lo que flota. En una lista cada fila es una parte de la
/// misma tarjeta: `first` y `last` dicen qué bordes le tocan.
struct FocusPanel: View {
    /// La esquina de todas las tarjetas: la misma que las listas del iPhone desde iOS 26, que se ven al lado.
    static let radius: CGFloat = 26
    @Environment(\.colorSchemeContrast) private var contrast
    var first = true
    var last = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous), isStrong = contrast == .increased
        shape.fill(Theme.Colors.surface.opacity(isStrong ? 1 : 0.85))
            .overlay { shape.strokeBorder(Theme.Colors.border.opacity(isStrong ? 1 : 0.7), lineWidth: isStrong ? 1 : 0.5) }
            // El borde que comparte con la fila de al lado queda afuera y no se ve.
            .padding(.top, first ? 0 : -Self.radius * 2)
            .padding(.bottom, last ? 0 : -Self.radius * 2)
            .clipped()
    }
}

/// La línea que separa una cosa de otra dentro de una tarjeta: un solo píxel.
struct FocusDivider: View {
    /// Entre las filas de una tarjeta: empieza donde el nombre y termina antes del borde.
    static func row(_ leading: CGFloat = 14) -> some View { FocusDivider().modifier(RowInset(leading: leading)) }

    /// Donde el dibujo de la fila se va (`iconColumn`), la línea también empieza donde el nombre.
    private struct RowInset: ViewModifier {
        let leading: CGFloat
        @Environment(\.dynamicTypeSize) private var typeSize

        func body(content: Content) -> some View {
            content.padding(.leading, typeSize < .accessibility4 ? leading : min(leading, 16)).padding(.trailing, 14)
        }
    }

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var scale

    var body: some View {
        let isStrong = contrast == .increased
        Rectangle().fill(isStrong ? Theme.Colors.textSecondary : Theme.Colors.line)
            .frame(height: isStrong ? 1 : 1 / max(scale, 1))
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}

/// Static, inexpensive atmosphere. All decoration is excluded from accessibility
/// and hit testing; increased contrast removes the color wash altogether.
struct FocusAmbientBackground: View {
    var intensity: Double = 1
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                Theme.Colors.background
                if contrast != .increased {
                    Ellipse()
                        .fill(RadialGradient(colors: [Theme.Colors.ambientBlue.opacity(0.65 * intensity), .clear],
                                             center: .center, startRadius: 0, endRadius: geometry.size.width * 0.68))
                        .frame(width: geometry.size.width * 1.5, height: 500)
                        .offset(x: -geometry.size.width * 0.28, y: -150)
                    Ellipse()
                        .fill(RadialGradient(colors: [Theme.Colors.ambientIris.opacity(0.48 * intensity), .clear],
                                             center: .center, startRadius: 0, endRadius: geometry.size.width * 0.6))
                        .frame(width: geometry.size.width * 1.3, height: 480)
                        .offset(x: geometry.size.width * 0.4, y: -70)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// La marca orbital de Focus: dos órbitas redondas, azul y lavanda, que se
/// cruzan alrededor de un centro despejado. Es también la cara del asistente
/// (`HilanteLivingMark`) y el ícono de su pestaña (`OrbitalMark` en Assets).
/// Dibujada en SwiftUI, sin imágenes descargadas ni animación perpetua.
struct FocusMark: View {
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(Theme.Colors.surface.opacity(0.8))
            FocusOrbits(size: size * 0.86)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Las dos órbitas de la marca, sin fondo. `spread` abre o cierra el cruce.
struct FocusOrbits: View {
    var size: CGFloat
    var spread: Double = 38

    var body: some View {
        ZStack {
            orbit(Theme.Colors.focusAccent).rotationEffect(.degrees(spread))
            orbit(Theme.Colors.novaAccent).rotationEffect(.degrees(-spread))
        }
        .frame(width: size, height: size)
    }

    private func orbit(_ color: Color) -> some View {
        Ellipse()
            .stroke(color, style: StrokeStyle(lineWidth: size * 0.0625, lineCap: .round))
            .frame(width: size * 0.75, height: size * 0.39)
    }
}

/// El tema elegido va en la escena, y de ahí lo toma todo: la ventana, las hojas abiertas, las preguntas, el teclado y lo
/// que se abra después. Con `preferredColorScheme`, cada hoja se quedaba con el tema que había al abrir la primera.
struct ChosenTheme: ViewModifier {
    let appearance: AppearancePreference

    func body(content: Content) -> some View {
        content.modifier(TitleBarsFollowTheme()).onChange(of: appearance, initial: true) { _, chosen in
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes { Self.paint(scene, chosen) }
        }
    }

    @MainActor private static func paint(_ scene: UIWindowScene, _ chosen: AppearancePreference) {
        switch chosen {
        case .system: if scene.traitOverrides.contains(UITraitUserInterfaceStyle.self) { scene.traitOverrides.remove(UITraitUserInterfaceStyle.self) }
        case .light: scene.traitOverrides.userInterfaceStyle = .light
        case .dark: scene.traitOverrides.userInterfaceStyle = .dark
        }
    }
}

/// Desde iOS 26 la barra del título elige letras claras u oscuras según lo que pasa por debajo, y no lo vuelve a mirar
/// cuando cambia el tema: con la página bajada, el título quedaba negro sobre oscuro, también al anochecer en un iPhone
/// que cambia solo. Se acomoda otra vez cuando lo nuevo ya está dibujado.
private struct TitleBarsFollowTheme: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase

    private struct Moment: Equatable { let scheme: ColorScheme, isActive: Bool }

    func body(content: Content) -> some View {
        content.task(id: Moment(scheme: scheme, isActive: scenePhase == .active)) {
            guard #available(iOS 26.0, *), scenePhase == .active else { return }
            // Antes de unos 150 ms todavía ve lo anterior; la segunda es para un iPhone más lento.
            for wait in [220, 500] {
                try? await Task.sleep(for: .milliseconds(wait))
                if Task.isCancelled { return }
                for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
                    scene.windows.compactMap(\.rootViewController).forEach(Self.settleBars)
                }
            }
        }
    }

    /// Medio punto y de vuelta en el mismo instante: no se ve, y basta para que la barra mire otra vez.
    private static func settleBars(in controller: UIViewController) {
        if let bar = (controller as? UINavigationController)?.navigationBar {
            let place = bar.frame
            bar.frame = place.insetBy(dx: 0, dy: -0.5)
            bar.frame = place
        }
        controller.children.forEach(settleBars)
        if let shown = controller.presentedViewController, shown.presentingViewController === controller { settleBars(in: shown) }
    }
}

extension AnyTransition {
    /// Para lo que deja su lugar a otra cosa: llega suave y se va de inmediato. Si se desvaneciera, los dos textos
    /// se verían encimados.
    static var givesItsPlace: AnyTransition { .asymmetric(insertion: .opacity, removal: .opacity.animation(nil)) }

    /// Una página que cambia por otra en el mismo lugar: la que estaba se va primero y la nueva llega después. Con las dos
    /// a la vez, sus letras se cruzaban. Al volver a la app, la nueva ya está puesta.
    static func page(from arrival: AnyTransition = .identity) -> AnyTransition {
        .asymmetric(insertion: Returning.isOn ? .identity : arrival.combined(with: .opacity.animation(.easeOut(duration: 0.24).delay(0.1))),
                    removal: .opacity.animation(.easeOut(duration: 0.12)))
    }
}

/// La página que llega a una hoja donde había otra, animada con su propio estado y no con `.transition`: en una hoja con
/// `NavigationStack` que se abre desde una pestaña, iOS 26 no anima lo que entra y la página salía de golpe.
private struct TurnedPage: ViewModifier {
    let shift: CGFloat
    @State private var isHere: Bool

    init(arrives: Bool, shift: CGFloat) {
        self.shift = shift
        _isHere = State(initialValue: !arrives)
    }

    func body(content: Content) -> some View {
        content
            .fadesAway(!isHere)
            .offset(x: isHere ? 0 : shift)
            .onAppear {
                guard !isHere else { return }
                withAnimation(.easeOut(duration: 0.24).delay(0.1)) { isHere = true }
            }
    }
}

extension View {
    /// Se apaga sin dejar su lugar. Nunca llega a cero: a la fila de una lista que parte invisible, VoiceOver no la vuelve
    /// a encontrar aunque después se vea (medido en iOS 26.4).
    func fadesAway(_ isAway: Bool) -> some View { opacity(isAway ? 0.001 : 1) }

    /// Lo mismo que `.transition(.page())`, para las páginas de una hoja. `arrives` es falso en la primera: llega con la hoja.
    func turnedPage<ID: Hashable>(_ id: ID, arrives: Bool, from shift: CGFloat = 0) -> some View {
        modifier(TurnedPage(arrives: arrives && !Returning.isOn, shift: shift))
            .id(id)
            .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.12))))
    }
}

/// Una pantalla que se abre ya está en su lugar. Mientras se arma cambian cosas (llegan los datos, se mide lo que sobra) y las
/// animaciones de esos cambios se llevaban también el tamaño: al abrir Focus, todo crecía desde la esquina.
private struct ArrivesInPlace: ViewModifier {
    @State private var isHere = false

    func body(content: Content) -> some View {
        content
            .transaction { change in
                guard !isHere else { return }
                change.animation = nil
                change.disablesAnimations = true
            }
            .task {
                guard !isHere else { return }
                try? await Task.sleep(for: .milliseconds(400))
                isHere = true
            }
    }
}

extension View {
    /// Nada de adentro se mueve hasta que la pantalla terminó de abrirse, la primera vez.
    func arrivesInPlace() -> some View { modifier(ArrivesInPlace()) }
}

/// Lo que cambia por otra cosa en el mismo lugar, cada vez que cambia `id`: lo que estaba se va primero y lo nuevo llega
/// después. Lo primero que se ve no se anima: llega con su pantalla. Al volver a la app tampoco: se escribe en la misma
/// página. Con una nueva, iOS dejaba la vieja encima hasta terminar de abrirse.
struct Turning<ID: Hashable, Content: View>: View {
    private let id: ID
    private let content: Content
    @State private var pages: Pages

    /// Cuántas veces dio vuelta la página. Se cuenta al dibujar y con la misma `id` da siempre lo mismo.
    private final class Pages {
        private var last: ID
        private var count = 0

        init(_ first: ID) { last = first }

        func number(for id: ID) -> Int {
            guard id != last else { return count }
            last = id
            if !Returning.isOn { count += 1 }
            return count
        }
    }

    init(_ id: ID, @ViewBuilder content: () -> Content) {
        self.id = id
        self.content = content()
        _pages = State(initialValue: Pages(id))
    }

    var body: some View {
        let page = pages.number(for: id)
        content.turnedPage(page, arrives: page > 0)
    }
}

/// Una frase que cambia por otra en el mismo lugar. Dentro de una animación, SwiftUI cruza las letras de las dos y por un
/// momento no se lee ninguna. Si solo cambia un número, rueda. Va en su propia caja: mientras una se va y la otra llega hay
/// dos vistas, y el fondo de un botón se dibujaba en cada una.
struct TurningText: View {
    private let text: String
    /// Lleva partes unidas con « · »: van como en `PartsText`.
    private let hasParts: Bool

    init(_ text: String, hasParts: Bool = false) {
        self.text = text
        self.hasParts = hasParts
    }

    var body: some View {
        ZStack {
            Turning(text.filter { !$0.isNumber }) {
                if hasParts { PartsText(text) } else { Text(text).contentTransition(.numericText()) }
            }
        }
    }
}

/// «Antes a las 12:00 · 1 h», en un renglón. Si no cabe, cada parte va en el suyo y sin el punto: al partirlo el iPhone,
/// quedaba suelto al final.
struct PartsText: View {
    private let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        let parts = text.components(separatedBy: " · ")
        ViewThatFits(in: .horizontal) {
            Text(text).contentTransition(.numericText()).fixedSize()
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(parts.enumerated()), id: \.offset) { Text($1).contentTransition(.numericText()) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
        }
    }
}

/// En iOS 18, dentro de una hoja, deslizar partiendo sobre un botón también lo aprieta: al bajar en Ajustes se abría la
/// fila de abajo del dedo (developer.apple.com/forums/thread/763436). Pasa con `ScrollView`, no con las listas, y en
/// iOS 17 y 26 está bien. Un toque propio junto al del botón lo corrige: medido en iOS 18.6 con botones y enlaces.
private struct TapsOnly: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content } else if #available(iOS 18.0, *) { content.simultaneousGesture(TapGesture()) } else { content }
    }
}

extension View {
    /// Para los botones de una hoja que se desliza. `.focusPress` y `FocusPrimaryButtonStyle` ya lo traen.
    func tapsOnly() -> some View { modifier(TapsOnly()) }

    /// Para los interruptores de una página que se desliza. `FocusForm` y `FocusList` ya lo traen.
    func tapSwitches() -> some View { modifier(TapSwitches()) }
}

/// Hasta iOS 18, el interruptor del iPhone cambia aunque el dedo solo lo pise al deslizar la página: bajando por Ajustes
/// se podían apagar los avisos sin querer. Medido: 6 de 8 veces en una hoja con iOS 17.5 y 21 de 24 en Ajustes con
/// iOS 18.6. Desde iOS 26 ya no pasa.
private struct TapSwitches: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.toggleStyle(SwitchStyle()) } else { content.toggleStyle(TapSwitchStyle()) }
    }
}

/// El del iPhone, con el color de un interruptor encendido. El de la página es para sus letras y sus botones.
private struct SwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration).toggleStyle(.switch).tint(Theme.Colors.switchOn)
    }
}

/// Se ve como el del iPhone, y lo cambia un toque o correrlo de lado. Para VoiceOver es el del iPhone.
private struct TapSwitchStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.label.frame(maxWidth: .infinity, alignment: .leading)
            Toggle(isOn: .constant(configuration.isOn)) { EmptyView() }
                .toggleStyle(.switch).labelsHidden().tint(Theme.Colors.switchOn)
                .animation(.default, value: configuration.isOn)
                .allowsHitTesting(false)
                // El dedo tiene 44 puntos de alto y la fila mide lo mismo que con el del iPhone.
                .padding(.vertical, 7).padding(.horizontal, 8)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard isEnabled else { return }
                    configuration.isOn.toggle()
                    HapticManager.shared.tick()
                }
                .padding(.vertical, -12).padding(.horizontal, -8)
        }
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
    }
}

private struct IconColumn: ViewModifier {
    let width: CGFloat
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    func body(content: Content) -> some View { content.frame(width: width * max(scale, 1)) }
}

/// Con las letras más grandes el dibujo se va: su lugar es para que las palabras no se corten.
private struct RoomForWords: ViewModifier {
    let limit: DynamicTypeSize
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View { if typeSize < limit { content } }
}

/// Una etiqueta con dibujo dentro de una lista. Con la letra muy grande, el iPhone pone el dibujo dentro del primer renglón
/// y un texto largo quedaba sin su final. Aquí el dibujo va al lado y las palabras, enteras. Con los demás tamaños es la
/// del iPhone, sin cambios. Los botones que aparecen al deslizar una fila, y los del menú que se abre al dejarla
/// presionada, llevan `.labelStyle(.automatic)`: con este estilo iOS les quita el nombre.
struct WholeLabel: LabelStyle {
    /// El dibujo dice algo, como si un paso está hecho: se queda también con las dos letras más grandes.
    var keepsIcon = false
    /// El dibujo va junto a sus palabras. En una lista, el iPhone le da una columna ancha y lo agranda: sirve en Ajustes, donde
    /// todos los nombres parten a la misma altura, pero en una tarjeta de Hoy los botones quedaban con un hueco.
    var isClose = false
    @Environment(\.dynamicTypeSize) private var typeSize

    func makeBody(configuration: Configuration) -> some View {
        if isClose {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if keepsIcon || typeSize < .accessibility4 { configuration.icon }
                configuration.title.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
        } else if typeSize.isAccessibilitySize {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if keepsIcon || typeSize < .accessibility4 {
                    // El dibujo lo sigue poniendo el iPhone, junto a un texto vacío: suelto, perdía su color.
                    Label { Text(verbatim: "\u{200B}") } icon: { configuration.icon }
                        .labelStyle(.automatic).fixedSize().accessibilityHidden(true)
                }
                configuration.title.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
        } else { Label(configuration) }
    }
}

extension View {
    /// La columna del dibujo de una fila crece con la letra, hasta donde todavía deja lugar para leer. Con un
    /// ancho fijo, el dibujo terminaba tocando el borde y el título.
    func iconColumn(_ width: CGFloat = 24) -> some View {
        modifier(IconColumn(width: width)).dynamicTypeSize(...DynamicTypeSize.accessibility1).leavesRoomForWords()
    }

    /// Un dibujo que solo acompaña: con las dos letras más grandes no se muestra, o desde antes si es ancho.
    func leavesRoomForWords(from limit: DynamicTypeSize = .accessibility4) -> some View { modifier(RoomForWords(limit: limit)) }

    /// Ocupa el ancho que le dan, ni un píxel más. Un texto de varios renglones puede pedir uno de más, y una lista le hace caso y
    /// vuelve a medir: la fila crecía hasta dos puntos, y lo que iba justo cambiaba de renglón después de medido.
    func fillsWidth() -> some View { frame(minWidth: 0, maxWidth: .infinity, alignment: .leading) }

    /// Un botón de solo texto responde en todo su alto, no solo sobre las letras.
    func focusTapTarget(minWidth: CGFloat? = nil) -> some View {
        frame(minWidth: minWidth, minHeight: 44).contentShape(Rectangle())
    }

    /// El fondo de lo que queda fijo abajo: lo que pasa por debajo se desvanece en vez de cortarse, y no se
    /// transparenta detrás de las pestañas.
    func focusBottomFade(isShown: Bool = true) -> some View {
        background {
            if isShown {
                Theme.Colors.background.overlay(alignment: .top) {
                    LinearGradient(colors: [Theme.Colors.background.opacity(0), Theme.Colors.background], startPoint: .top, endPoint: .bottom)
                        .frame(height: 18).offset(y: -18).allowsHitTesting(false)
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
    }

    /// La opción tranquila junto a la principal («Ahora no», «Descartar»). La forma va
    /// dentro del botón: así se puede tocar entera.
    func focusQuietPill(fill: Color = Theme.Colors.surfaceHigh, wide: Bool, minHeight: CGFloat = 54) -> some View {
        let shape = RoundedRectangle(cornerRadius: FocusPrimaryButtonStyle.radius, style: .continuous)
        // El margen de arriba y abajo se nota recién con la letra grande, cuando el texto ocupa dos líneas.
        return padding(.horizontal, 18).padding(.vertical, 8)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: minHeight)
            .background(fill, in: shape)
            .contentShape(shape)
    }
}

/// Cede un poco bajo el dedo: así se siente que respondió, sin mover nada más.
struct FocusPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // Medido con la letra normal en una pantalla 3x: al lado de otra cosa, lo que lleva `scaleEffect` perdía el
            // último renglón de un nombre largo.
            .fixedSize(horizontal: false, vertical: true)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.75), value: configuration.isPressed)
            .tapsOnly()
    }
}

extension ButtonStyle where Self == FocusPressStyle {
    static var focusPress: FocusPressStyle { FocusPressStyle() }
}

struct FocusPrimaryButtonStyle: ButtonStyle {
    /// La mitad de su alto: con una línea es una cápsula; con la letra grande, un rectángulo redondeado.
    static let radius: CGFloat = 27
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous), isPressed = configuration.isPressed
        return configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(Color.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background {
                // Un filo de luz arriba y una sombra de su propio color: flota apenas.
                shape.fill(Theme.Colors.actionGradient)
                    .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
                    .shadow(color: Theme.Colors.actionFill.opacity(enabled ? (isPressed ? 0.12 : 0.24) : 0), radius: isPressed ? 5 : 10, y: isPressed ? 2 : 4)
            }
            .opacity(enabled ? (isPressed ? 0.9 : 1) : 0.5)
            .scaleEffect(isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.75), value: isPressed)
            .tapsOnly()
    }
}
