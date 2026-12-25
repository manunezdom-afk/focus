import SwiftUI

/// El ejemplo de una novedad: se mueve solo al llegar a su página y después responde al dedo. Es de muestra y
/// nada queda guardado, salvo el color, que se elige ahí mismo.
///
/// Una novedad nueva no necesita más que su texto: sin escena propia sale `SymbolScene`.
struct NewsScene: View {
    let feature: WhatsNew.Feature
    /// Solo se mueve la página que se está viendo.
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var touched = false
    @State private var showsHint = false

    var body: some View {
        VStack(spacing: 0) {
            scene.frame(maxWidth: .infinity, maxHeight: .infinity)
            Label(feature.hint, systemImage: "hand.tap")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.Colors.textSecondary)
                .opacity(touched ? 0 : showsHint ? 1 : 0)
                .offset(y: showsHint || reduceMotion ? 0 : 6)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        // El escenario tiene un alto fijo: con letra más grande que esta no cabría entero.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .modifier(NewsStage())
        .task(id: isActive) {
            guard isActive, !showsHint else { return }
            // Se ofrece tocar cuando ya hay algo que tocar: el encargo primero se escribe y se busca.
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : feature == .errands ? 4 : 0.9))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { showsHint = true }
        }
    }

    @ViewBuilder private var scene: some View {
        switch feature {
        case .late: LateScene(isActive: isActive, onTouch: touch)
        case .places: PlaceScene(isActive: isActive, onTouch: touch)
        case .repeats: RepeatScene(isActive: isActive, onTouch: touch)
        case .session: SessionScene(isActive: isActive, onTouch: touch)
        case .look: LookScene(isActive: isActive, onTouch: touch)
        case .quietDay: QuietDayScene(isActive: isActive, onTouch: touch)
        case .modes: ModesScene(isActive: isActive, isTouched: touched, onTouch: touch)
        case .errands: ErrandScene(isActive: isActive, onTouch: touch)
        case .desk: DeskScene(isActive: isActive, onTouch: touch)
        case .birthdays: GiftScene(isActive: isActive, onTouch: touch)
        case .topics: TopicsScene(isActive: isActive, onTouch: touch)
        case .opinions: OpinionScene(isActive: isActive, onTouch: touch)
        case .research, .bar, .goals, .style: SymbolScene(symbol: feature.symbol, isActive: isActive, onTouch: touch)
        }
    }

    private func touch() {
        HapticManager.shared.tick()
        guard !touched else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { touched = true }
    }
}

/// Donde pasan los ejemplos: un vidrio con las luces de Focus.
struct NewsStage: ViewModifier {
    @ObservedObject private var look = FocusLook.shared

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
        return content
            .background {
                ZStack {
                    Theme.Colors.surface.opacity(0.5)
                    RadialGradient(colors: [Theme.Colors.ambientBlue.opacity(0.7), .clear], center: .topLeading, startRadius: 0, endRadius: 340)
                    RadialGradient(colors: [Theme.Colors.ambientIris.opacity(0.7), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 340)
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Theme.Colors.border.opacity(0.5), lineWidth: 1) }
    }
}

private extension Animation {
    /// Lo que aparece en los ejemplos rebota apenas.
    static func arrival(_ index: Int = 0) -> Animation { .spring(response: 0.46, dampingFraction: 0.68).delay(0.1 + Double(index) * 0.07) }
    static let answer = Animation.spring(response: 0.36, dampingFraction: 0.72)
}

private extension View {
    /// Aparece creciendo desde un poco más abajo.
    func arrives(_ isHere: Bool, _ index: Int = 0, reduceMotion: Bool) -> some View {
        scaleEffect(isHere || reduceMotion ? 1 : 0.86)
            .offset(y: isHere || reduceMotion ? 0 : 18)
            .opacity(isHere ? 1 : 0)
            .animation(reduceMotion ? nil : .arrival(index), value: isHere)
    }
}

// MARK: - Se atrasó todo

/// Un día de muestra que se vuelve a acomodar. Lo ordena lo mismo que ordena el de verdad: cada toque son más minutos.
private struct LateScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    /// `nil` es como estaba, antes de acomodarlo.
    @State private var step: Int?
    private static let steps = [0, 30, 60, 120]
    private static let day = Calendar.current.startOfDay(for: Date()), now = day.addingTimeInterval(16 * 3600 + 8 * 60)
    private static let events: [FocusEvent] = [("Estudiar", 15.0, 1.0, EventSection.estudio), ("Gimnasio", 17, 1, .entrenamiento), ("Cena con Ana", 20, 1.5, .personal), ("Leer", 21.5, 0.5, .personal)].map { title, hour, length, kind in
        let start = day.addingTimeInterval(hour * 3600)
        return FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(length * 3600), section: kind)
    }

    private var plan: LateDay? { step.map { LateDay.plan(events: Self.events, about: AboutMe([]), pace: .resume(after: Self.steps[$0]), now: Self.now) } }

    var body: some View {
        let plan = plan, rows = plan?.items ?? []
        Button {
            onTouch()
            withAnimation(reduceMotion ? nil : .answer) { step = step.map { ($0 + 1) % Self.steps.count } ?? 0 }
        } label: {
            VStack(alignment: .leading, spacing: 16) {
                Label(step.map { LateDay.Pace.resume(after: Self.steps[$0]).label } ?? "Son las \(Self.hour(Self.now))", systemImage: "clock")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Theme.Colors.focusAccentSoft, in: Capsule())
                    .contentTransition(.numericText())
                VStack(spacing: 0) {
                    ForEach(rows.isEmpty ? Self.events.map { Row(event: $0, start: $0.startTime, fate: nil) } : rows.map { Row(event: $0.event, start: $0.slot.start, fate: $0) }) { row in
                        line(row, of: plan)
                    }
                }
                .background(Theme.Colors.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .frame(maxWidth: 320, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .arrives(isHere, reduceMotion: reduceMotion)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(plan))
        .accessibilityHint("Te atrasa un poco más")
        .accessibilityIdentifier("scene.late")
        .onChange(of: isActive, initial: true) { _, active in if active { isHere = true } }
        .task(id: isActive) {
            guard isActive, step == nil else { return }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, step == nil else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.86)) { step = 0 }
        }
    }

    private struct Row: Identifiable {
        let event: FocusEvent
        let start: Date
        let fate: LateDay.Item?
        var id: UUID { event.id }
    }

    private func line(_ row: Row, of plan: LateDay?) -> some View {
        let isMoved = row.start != row.event.startTime, isLater = !Calendar.current.isDate(row.start, inSameDayAs: Self.day)
        return HStack(spacing: 12) {
            ActivityArtView(art: row.event.art, tint: row.event.artColor, size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.event.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                if let item = row.fate, item.isFixed { Text("A su hora").font(.caption).foregroundStyle(Theme.Colors.textSecondary).transition(.opacity) }
                else if isLater { Text("Mañana").font(.caption).foregroundStyle(Theme.Colors.textSecondary).transition(.opacity) }
            }
            Spacer(minLength: 8)
            Text(Self.hour(row.start)).font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(isMoved ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                .contentTransition(.numericText())
        }
        .frame(minHeight: 48)
        .padding(.horizontal, 14)
    }

    private func spoken(_ plan: LateDay?) -> String {
        guard let plan, let step else { return "Tu día, como estaba" }
        return ([LateDay.Pace.resume(after: Self.steps[step]).label] + plan.items.map { item in
            "\(item.event.title), \(Calendar.current.isDate(item.slot.start, inSameDayAs: Self.day) ? "" : "mañana ")\(Self.hour(item.slot.start))"
        }).joined(separator: ". ")
    }

    private static func hour(_ date: Date) -> String { date.formatted(.dateTime.hour().minute()) }
}

// MARK: - Al llegar a un lugar

/// Va por la calle, entra al círculo de su casa y le llega el aviso. Al tocar sale, y vuelve.
private struct PlaceScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    /// Qué tan cerca va: 0 lejos, 1 en la puerta.
    @State private var way: CGFloat = 0
    @State private var arrived = false
    @State private var trip = 0

    var body: some View {
        Button {
            onTouch()
            trip += 1
        } label: {
            ZStack(alignment: .top) {
                map
                notice.padding(.top, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .arrives(isHere, reduceMotion: reduceMotion)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(arrived ? "Llegaste a tu casa. Recuerda que tienes que sacar la ropa." : "Vas camino a tu casa")
        .accessibilityHint("Sale y vuelve a llegar")
        .accessibilityIdentifier("scene.places")
        .onChange(of: isActive, initial: true) { _, active in if active { isHere = true } }
        .task(id: Walk(trip: trip, isActive: isActive)) { await walk() }
    }

    private struct Walk: Equatable { let trip: Int, isActive: Bool }

    private func walk() async {
        guard isActive else { return }
        guard !reduceMotion else {
            arrived = trip % 2 == 0
            way = arrived ? 1 : 0
            return
        }
        withAnimation(.easeOut(duration: 0.25)) { arrived = false }
        if way > 0 { withAnimation(.easeInOut(duration: 0.7)) { way = 0 } }
        try? await Task.sleep(for: .seconds(trip == 0 ? 0.7 : 0.8))
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 2.1)) { way = 1 }
        try? await Task.sleep(for: .seconds(1.75))
        guard !Task.isCancelled else { return }
        HapticManager.shared.tick()
        withAnimation(.answer) { arrived = true }
    }

    private var map: some View {
        GeometryReader { frame in
            let size = frame.size, home = CGPoint(x: size.width * 0.66, y: size.height * 0.66)
            ZStack {
                Streets().stroke(Theme.Colors.textTertiary.opacity(0.28), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                Route().trim(from: 0, to: way).stroke(Theme.Colors.focusAccent.opacity(0.55), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                Circle().fill(Theme.Colors.focusAccent.opacity(arrived ? 0.22 : 0.1))
                    .overlay(Circle().strokeBorder(Theme.Colors.focusAccent.opacity(arrived ? 0.8 : 0.4), lineWidth: 1.5))
                    .frame(width: 112, height: 112)
                    .scaleEffect(arrived && !reduceMotion ? 1.06 : 1)
                    .position(home)
                Image(systemName: "house.fill").font(.system(size: 26, weight: .medium)).foregroundStyle(Theme.Colors.focusAccent).position(home)
                Circle().fill(Theme.Colors.actionFill).overlay(Circle().strokeBorder(.white, lineWidth: 3)).frame(width: 20, height: 20)
                    .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
                    .modifier(Along(way: way, size: size))
            }
        }
    }

    private var notice: some View {
        HStack(spacing: 10) {
            FocusMark(size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Llegaste a tu casa").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text("Recuerda que tienes que sacar la ropa.").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 12, y: 5)
        .offset(y: arrived || reduceMotion ? 0 : -34)
        .opacity(arrived ? 1 : 0)
    }

    /// Las calles de los alrededores.
    private struct Streets: Shape {
        func path(in box: CGRect) -> Path {
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: box.minX + box.width * x, y: box.minY + box.height * y) }
            var path = Path()
            for (from, to) in [((0.02, 0.44), (0.98, 0.36)), ((0.0, 0.93), (0.98, 0.84)), ((0.3, 0.3), (0.36, 0.98)), ((0.86, 0.3), (0.92, 0.98))] {
                path.move(to: point(from.0, from.1))
                path.addLine(to: point(to.0, to.1))
            }
            return path
        }
    }

    /// Por dónde viene, hasta quedar en la puerta.
    private struct Route: Shape {
        static let stops: [(CGFloat, CGFloat)] = [(0.08, 0.435), (0.31, 0.415), (0.35, 0.86), (0.61, 0.835), (0.62, 0.74)]

        func path(in box: CGRect) -> Path {
            var path = Path()
            for (index, stop) in Self.stops.enumerated() {
                let point = CGPoint(x: box.minX + box.width * stop.0, y: box.minY + box.height * stop.1)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            return path
        }

        static func point(at way: CGFloat, in size: CGSize) -> CGPoint {
            let points = stops.map { CGPoint(x: size.width * $0.0, y: size.height * $0.1) }
            let lengths = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
            var left = min(max(way, 0), 1) * lengths.reduce(0, +)
            for (index, length) in lengths.enumerated() {
                if left <= length || index == lengths.count - 1 {
                    let part = length > 0 ? min(left / length, 1) : 0
                    return CGPoint(x: points[index].x + (points[index + 1].x - points[index].x) * part, y: points[index].y + (points[index + 1].y - points[index].y) * part)
                }
                left -= length
            }
            return points[0]
        }
    }

    /// El punto sigue la calle, no la línea recta entre una esquina y otra.
    private struct Along: ViewModifier, Animatable {
        var way: CGFloat
        let size: CGSize
        var animatableData: CGFloat {
            get { way }
            set { way = newValue }
        }
        func body(content: Content) -> some View { content.position(Route.point(at: way, in: size)) }
    }
}

// MARK: - Lo que se repite

/// Semana tras semana, sin un final. Se eligen los días tocándolos.
private struct RepeatScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    /// 1 es domingo; la semana parte el lunes.
    @State private var days = Set(1...7)
    private static let week = [2, 3, 4, 5, 6, 7, 1], letters = ["L", "M", "M", "J", "V", "S", "D"], rows = 6
    private static let art = ActivityArt.of("Regar las plantas", kind: EventSection.personal.rawValue)

    private var label: String {
        let label = (days.count == 7 ? RepeatRule.Every.everyDay : .weekdays(days.sorted(), weeks: 1)).label
        return label.prefix(1).uppercased() + label.dropFirst()
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                ActivityArtView(art: Self.art, tint: Self.art.color(or: Theme.Colors.focusAccent), size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Regar las plantas").font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    Text(label).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .contentTransition(.opacity).lineLimit(2, reservesSpace: true)
                }
                Spacer(minLength: 0)
            }
            .arrives(isHere, reduceMotion: reduceMotion)
            HStack(spacing: 0) {
                ForEach(Array(Self.week.enumerated()), id: \.element) { column, day in
                    Button { toggle(day) } label: { line(day, column) }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
                        .accessibilityAddTraits(days.contains(day) ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("scene.repeat")
                }
            }
            // Las últimas semanas se pierden de vista: sigue.
            .mask { LinearGradient(stops: [.init(color: .black, location: 0.62), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
        }
        .frame(maxWidth: 320)
        .onChange(of: isActive, initial: true) { _, active in if active { isHere = true } }
    }

    private func line(_ day: Int, _ column: Int) -> some View {
        let isOn = days.contains(day)
        return VStack(spacing: 13) {
            Text(Self.letters[column]).font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? .white : Theme.Colors.textSecondary)
                .frame(width: 34, height: 34)
                .background(Circle().fill(isOn ? Theme.Colors.focusAccent : Theme.Colors.textTertiary.opacity(0.16)))
            ForEach(0..<Self.rows, id: \.self) { row in
                Circle().fill(isOn ? Theme.Colors.focusAccent : Theme.Colors.textTertiary.opacity(0.35))
                    .frame(width: 13, height: 13)
                    .scaleEffect(isHere || reduceMotion ? isOn ? 1 : 0.42 : 0.01)
                    // Al llegar, un día después del otro; al tocarlos, de arriba abajo.
                    .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.6).delay(0.35 + Double(row * 7 + column) * 0.035), value: isHere)
                    .animation(reduceMotion ? nil : Animation.answer.delay(Double(row) * 0.05), value: isOn)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private func toggle(_ day: Int) {
        // Sin ninguno no se repite nada.
        guard days != [day] else { return onTouch() }
        withAnimation(reduceMotion ? nil : .answer) { if days.remove(day) == nil { days.insert(day) } }
        onTouch()
    }
}

// MARK: - Una sesión de foco

/// Cuarenta y cinco minutos en nueve segundos, con su descanso. Se detiene y sigue al tocarla.
private struct SessionScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    /// Desde cuándo corre esta vez, y cuánto llevaba.
    @State private var since: Date?
    @State private var played: TimeInterval = 0
    @State private var isPaused = false
    private static let parts = FocusSession.split(45, rests: true), length: TimeInterval = 45 * 60, speed: TimeInterval = 300

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: since == nil)) { timeline in
            let seconds = seconds(at: timeline.date), isOver = seconds >= Self.length
            Button { toggle(isOver: isOver) } label: {
                VStack(spacing: 26) {
                    ZStack {
                        SessionRing(parts: Self.parts, fractions: fractions(seconds), size: 172, width: 10)
                        if isOver {
                            Image(systemName: "checkmark").font(.system(size: 54, weight: .light)).foregroundStyle(Theme.Colors.focusAccent)
                                .transition(reduceMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                        } else {
                            VStack(spacing: 0) {
                                Text("\(Int(((Self.length - seconds) / 60).rounded(.up)))").font(.system(size: 56, weight: .light)).monospacedDigit()
                                    .foregroundStyle(isPaused ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                                Text("minutos").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                            }
                        }
                    }
                    Label(status(seconds, isOver), systemImage: isOver ? "arrow.counterclockwise" : isPaused ? "play.fill" : "pause.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                        .padding(.horizontal, 18).frame(height: 44)
                        .background(Theme.Colors.focusAccentSoft, in: Capsule())
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(reduceMotion ? nil : .answer, value: isOver)
            .animation(reduceMotion ? nil : .answer, value: isPaused)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isOver ? "Repetir" : isPaused ? "Seguir" : "Detener")
            .accessibilityValue(status(seconds, isOver))
            .accessibilityIdentifier("scene.session")
            .onChange(of: isOver) { _, over in if over { rest() } }
        }
        .arrives(isHere, reduceMotion: reduceMotion)
        .onChange(of: isActive, initial: true) { _, active in
            guard active else { return rest() }
            isHere = true
            if reduceMotion { played = Self.length * 0.36 } else if !isPaused, played < Self.length { since = Date().addingTimeInterval(0.7) }
        }
    }

    private func seconds(at now: Date) -> TimeInterval { min(played + max(since.map { now.timeIntervalSince($0) } ?? 0, 0) * Self.speed, Self.length) }

    private func fractions(_ seconds: TimeInterval) -> [Double] {
        var left = seconds
        return Self.parts.map { part in
            let length = TimeInterval(part.minutes * 60), done = min(max(left, 0), length)
            left -= length
            return done / length
        }
    }

    private func status(_ seconds: TimeInterval, _ isOver: Bool) -> String {
        if isOver { return "Terminaste" }
        if isPaused { return "Detenida" }
        let first = TimeInterval(Self.parts[0].minutes * 60)
        return (first..<(first + TimeInterval(FocusSession.rest * 60))).contains(seconds) ? "Descanso" : "Estudiar"
    }

    /// Guarda cuánto llevaba y se queda quieta.
    private func rest() {
        played = seconds(at: Date())
        since = nil
    }

    private func toggle(isOver: Bool) {
        onTouch()
        if isOver {
            (played, isPaused) = (0, false)
        } else {
            rest()
            isPaused.toggle()
        }
        if !isPaused, !reduceMotion { since = Date() }
    }
}

// MARK: - El color

/// Tocar uno cambia toda la app en el momento, esta página incluida.
private struct LookScene: View {
    @ObservedObject private var look = FocusLook.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isOpen = false
    @State private var beats = 0

    var body: some View {
        VStack(spacing: 32) {
            FocusOrbits(size: 116, spread: isOpen || reduceMotion ? 38 : 90)
                .id(look.redraw)
                .scaleEffect(isOpen || reduceMotion ? 1 : 0.6)
                .animation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.6), value: isOpen)
                .keyframeAnimator(initialValue: 1.0, trigger: beats) { mark, scale in
                    mark.scaleEffect(reduceMotion ? 1 : scale)
                } keyframes: { _ in
                    SpringKeyframe(1.16, duration: 0.16, spring: .snappy)
                    SpringKeyframe(1, duration: 0.5, spring: .bouncy)
                }
                .accessibilityHidden(true)
            HStack(spacing: 2) {
                ForEach(Array(FocusPalette.allCases.enumerated()), id: \.element) { index, palette in
                    dot(palette).arrives(isOpen, index, reduceMotion: reduceMotion)
                }
            }
        }
        .onChange(of: isActive, initial: true) { _, active in if active { isOpen = true } }
    }

    private func dot(_ palette: FocusPalette) -> some View {
        let isOn = look.palette == palette
        return Button {
            onTouch()
            beats += 1
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { look.choose(palette) }
        } label: {
            Circle()
                .fill(LinearGradient(colors: [palette.accent, palette.second], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 28, height: 28)
                .padding(5)
                .overlay { Circle().strokeBorder(palette.accent, lineWidth: 2).scaleEffect(isOn ? 1 : 0.7).opacity(isOn ? 1 : 0) }
                .animation(reduceMotion ? nil : .answer, value: isOn)
                .frame(width: 40, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(palette.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("scene.color")
    }
}

// MARK: - Un día libre

/// Sale el sol y con él tres ideas. La que se elige queda con su hora.
private struct QuietDayScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isOpen = false
    @State private var chosen: Int?
    private static let ideas = [("book", "Leer un rato", 17), ("figure.walk", "Salir a caminar", 18), ("fork.knife", "Cocinar algo rico", 20)]

    var body: some View {
        VStack(spacing: 0) {
            Circle()
                .fill(LinearGradient(colors: [Theme.Colors.focusAccent, Theme.Colors.novaAccent], startPoint: .top, endPoint: .bottom))
                .frame(width: 92, height: 92)
                .offset(y: isOpen || reduceMotion ? 8 : 96)
                .frame(height: 58, alignment: .top)
                .frame(maxWidth: .infinity)
                .clipped()
                .animation(reduceMotion ? nil : .spring(response: 1.1, dampingFraction: 0.75), value: isOpen)
                .accessibilityHidden(true)
            Rectangle().fill(Theme.Colors.border).frame(height: 1).padding(.horizontal, 20).padding(.bottom, 12)
            VStack(spacing: 7) {
                ForEach(Self.ideas.indices, id: \.self) { index in
                    row(index).arrives(isOpen, index + 2, reduceMotion: reduceMotion)
                }
            }
        }
        .onChange(of: isActive, initial: true) { _, active in if active { isOpen = true } }
    }

    private func row(_ index: Int) -> some View {
        let (symbol, title, hour) = Self.ideas[index], isOn = chosen == index
        return Button {
            onTouch()
            withAnimation(reduceMotion ? nil : .answer) { chosen = index }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Theme.Colors.focusAccent).frame(width: 24)
                Text(title).foregroundStyle(Theme.Colors.textPrimary)
                Spacer(minLength: 8)
                if isOn {
                    Label(exampleClock(hour), systemImage: "checkmark").foregroundStyle(Theme.Colors.focusAccent).transition(.scale.combined(with: .opacity))
                } else {
                    Image(systemName: "plus").foregroundStyle(Theme.Colors.textTertiary)
                }
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14).frame(height: 42)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.Colors.focusAccent.opacity(isOn ? 0.7 : 0), lineWidth: 1.5) }
            .scaleEffect(isOn && !reduceMotion ? 1.02 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("scene.idea")
    }
}

// MARK: - Los modos

/// Pasan solos hasta que se toca uno.
private struct ModesScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let isTouched: Bool
    let onTouch: () -> Void
    @State private var kind = FocusMode.Kind.vacation

    var body: some View {
        VStack(spacing: 24) {
            HStack(spacing: 14) {
                ForEach(FocusMode.Kind.allCases) { option in choice(option) }
            }
            .frame(height: 100)
            VStack(spacing: 4) {
                Text(kind.name).font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text(kind.summary).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .multilineTextAlignment(.center)
            .id(kind)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(y: 12).combined(with: .opacity), removal: .offset(y: -12).combined(with: .opacity)))
        }
        // Tocarlo lo detiene ahí mismo: si no, a los dos segundos cambiaría lo que se eligió.
        .task(id: isActive && !isTouched) {
            guard isActive, !isTouched, !reduceMotion else { return }
            // Dos vueltas y se queda quieto.
            for _ in 0..<(FocusMode.Kind.allCases.count * 2) {
                try? await Task.sleep(for: .seconds(1.7))
                guard !Task.isCancelled else { return }
                choose(FocusMode.Kind.allCases[((FocusMode.Kind.allCases.firstIndex(of: kind) ?? 0) + 1) % FocusMode.Kind.allCases.count])
            }
        }
    }

    private func choose(_ option: FocusMode.Kind) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.72)) { kind = option }
    }

    private func choice(_ option: FocusMode.Kind) -> some View {
        let isOn = option == kind
        return Button {
            onTouch()
            choose(option)
        } label: {
            Image(systemName: option.symbol)
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(isOn ? Color.white : Theme.Colors.textSecondary)
                .frame(width: 92, height: 92)
                .background {
                    Circle().fill(Theme.Colors.surface)
                    Circle().fill(Theme.Colors.actionGradient).opacity(isOn ? 1 : 0)
                }
                .scaleEffect(isOn ? 1 : 0.68)
                .frame(width: isOn ? 96 : 66)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("scene.mode")
    }
}

// MARK: - Un encargo

/// Se escribe un pedido, pasa la barra de la búsqueda y llegan tres opciones.
private struct ErrandScene: View {
    private enum Stage { case writing, searching, done }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var typed = 0
    @State private var stage = Stage.writing
    @State private var chosen: Int?
    private static let ask = "Un regalo para mi hermana"
    private static let options = [("headphones", "Audífonos", "El mejor evaluado"), ("camera", "Cámara instantánea", "Llega mañana"), ("book.closed", "Libro ilustrado", "El más barato")]

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(Self.ask).hidden()
                .overlay(alignment: .leading) { Text(String(Self.ask.prefix(typed))).foregroundStyle(.white) }
                .font(.subheadline.weight(.medium)).lineLimit(1)
                .padding(.horizontal, 14).frame(height: 38)
                .background(Theme.Colors.actionGradient, in: Capsule())
                .frame(maxWidth: .infinity, alignment: .trailing)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    FocusOrbits(size: 18, spread: stage == .searching ? 62 : 38)
                    Text(chosen != nil ? "Te dejo el enlace" : stage == .done ? "Encontré tres" : "Busco y reviso cada página")
                        .font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                        .contentTransition(.opacity)
                }
                FlowingLight(isStill: reduceMotion)
                    .frame(height: 4).background(Theme.Colors.focusAccentSoft).clipShape(Capsule())
                    .opacity(stage == .searching ? 1 : 0)
            }
            .opacity(stage == .writing ? 0 : 1)
            VStack(spacing: 7) {
                ForEach(Self.options.indices, id: \.self) { index in
                    row(index).arrives(stage == .done, index, reduceMotion: reduceMotion)
                }
            }
            .allowsHitTesting(stage == .done)
        }
        .task(id: isActive) { await play() }
    }

    private func row(_ index: Int) -> some View {
        let (symbol, title, detail) = Self.options[index], isOn = chosen == index
        return Button {
            onTouch()
            withAnimation(reduceMotion ? nil : .answer) { chosen = index }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Theme.Colors.focusAccent).frame(width: 24)
                Text(title).foregroundStyle(Theme.Colors.textPrimary)
                Spacer(minLength: 8)
                Text(detail).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).opacity(isOn ? 0 : 1)
                    .overlay(alignment: .trailing) { if isOn { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.Colors.focusAccent).transition(.scale.combined(with: .opacity)) } }
            }
            .font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 14).frame(height: 42)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.Colors.focusAccent.opacity(isOn ? 0.7 : 0), lineWidth: 1.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("scene.option")
    }

    private func play() async {
        guard isActive, stage != .done else { return }
        guard !reduceMotion else { return (typed, stage) = (Self.ask.count, .done) }
        (typed, stage) = (0, .writing)
        try? await Task.sleep(for: .milliseconds(420))
        for count in 1...Self.ask.count {
            guard !Task.isCancelled else { return }
            typed = count
            try? await Task.sleep(for: .milliseconds(34))
        }
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.25)) { stage = .searching }
        try? await Task.sleep(for: .seconds(1.9))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.25)) { stage = .done }
    }
}

// MARK: - Lo que hay para decidir

/// Tres propuestas apiladas: al contestar una se va volando y sube la que sigue.
private struct DeskScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isOpen = false
    /// Cómo se contestó cada una: al llegar a la última, quedó todo decidido.
    @State private var answers: [Bool] = []
    private static let cards: [(symbol: String, text: String)] = [
        ("book", "Tienes prueba el jueves. ¿Agendo estudiar hoy a las \(exampleClock(17))?"),
        ("bell.badge", "El dentista es a las \(exampleClock(19)). ¿Te aviso 30 minutos antes?"),
        ("arrow.turn.up.right", "Hoy no alcanzas a lavar el auto. ¿Lo paso a mañana?"),
    ]

    var body: some View {
        ZStack {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 62)).foregroundStyle(Theme.Colors.actionGradient)
                    .symbolEffect(.bounce, options: .nonRepeating, value: isDone)
                    .accessibilityHidden(true)
                Text("Todo decidido").font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                Button { withAnimation(reduceMotion ? nil : .answer) { answers = [] } } label: { Text("Otra vez").focusTapTarget(minWidth: 88) }
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                    .accessibilityIdentifier("scene.again")
            }
            .scaleEffect(isDone || reduceMotion ? 1 : 0.7).opacity(isDone ? 1 : 0)
            .allowsHitTesting(isDone)
            .accessibilityHidden(!isDone)
            ForEach(Self.cards.indices.reversed(), id: \.self) { index in card(index) }
        }
        .onChange(of: isActive, initial: true) { _, active in if active { isOpen = true } }
    }

    private var isDone: Bool { answers.count == Self.cards.count }

    private func card(_ index: Int) -> some View {
        let depth = index - answers.count, isGone = depth < 0, isTop = depth == 0
        let side: CGFloat = isGone && !answers[index] ? -1 : 1
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: Self.cards[index].symbol).font(.headline).foregroundStyle(Theme.Colors.focusAccent)
                    .frame(width: 38, height: 38).background(Theme.Colors.focusAccentSoft, in: Circle())
                    .accessibilityHidden(true)
                Text(Self.cards[index].text).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
            }
            HStack(spacing: 10) {
                Button { answer(true) } label: {
                    Text("Sí").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.Colors.actionGradient, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .accessibilityIdentifier("scene.yes")
                Button { answer(false) } label: {
                    Text("Ahora no").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .accessibilityIdentifier("scene.no")
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.Colors.border.opacity(0.7), lineWidth: 1) }
        .shadow(color: .black.opacity(isTop ? 0.10 : 0.04), radius: 14, y: 8)
        .scaleEffect(isGone || !isOpen ? 1 : 1 - CGFloat(depth) * 0.06, anchor: .bottom)
        .offset(x: isGone && !reduceMotion ? side * 420 : 0, y: isGone ? -36 : isOpen ? CGFloat(depth) * 13 : 60)
        .rotationEffect(.degrees(isGone && !reduceMotion ? Double(side) * 16 : 0))
        .opacity(isGone || !isOpen ? 0 : 1)
        .animation(reduceMotion ? nil : .arrival(Self.cards.count - index), value: isOpen)
        .allowsHitTesting(isTop)
        .accessibilityHidden(!isTop)
    }

    private func answer(_ accepted: Bool) {
        guard !isDone else { return }
        onTouch()
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.82)) { answers.append(accepted) }
        if isDone { HapticManager.shared.success() }
    }
}

// MARK: - Los cumpleaños

/// Un regalo que se abre.
private struct GiftScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isOpen = false
    @State private var wiggles = 0

    var body: some View {
        VStack(spacing: 20) {
            Button {
                guard !isOpen else { return wiggles += 1 }
                onTouch()
                HapticManager.shared.success()
                withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.55)) { isOpen = true }
            } label: {
                ZStack {
                    if !reduceMotion { ForEach(0..<26, id: \.self) { piece($0) } }
                    Image(systemName: isOpen ? "birthday.cake.fill" : "gift.fill")
                        .font(.system(size: 78)).foregroundStyle(Theme.Colors.actionGradient)
                        .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                        .scaleEffect(isOpen && !reduceMotion ? 1.08 : 1)
                        .keyframeAnimator(initialValue: 0.0, trigger: wiggles) { gift, angle in
                            gift.rotationEffect(.degrees(reduceMotion ? 0 : angle), anchor: .bottom)
                        } keyframes: { _ in
                            CubicKeyframe(-9, duration: 0.1); CubicKeyframe(9, duration: 0.14); CubicKeyframe(-6, duration: 0.13)
                            CubicKeyframe(4, duration: 0.12); CubicKeyframe(0, duration: 0.12)
                        }
                }
                .frame(width: 150, height: 120).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isOpen ? "Regalo abierto" : "Abrir el regalo")
            .accessibilityIdentifier("scene.gift")
            VStack(spacing: 4) {
                Text("Ana cumple años el jueves").font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                Text("Ya tengo tres ideas de regalo").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .multilineTextAlignment(.center)
            .opacity(isOpen ? 1 : 0).offset(y: isOpen || reduceMotion ? 0 : 14)
        }
        .task(id: isActive) {
            guard isActive, !reduceMotion else { return }
            // Se mueve un par de veces para que se note que hay algo adentro.
            for _ in 0..<3 {
                try? await Task.sleep(for: .seconds(1.1))
                guard !Task.isCancelled, !isOpen else { return }
                wiggles += 1
            }
        }
    }

    private func piece(_ index: Int) -> some View {
        let turn = Double(index) / 26 * 2 * .pi, reach = 92 + Double((index * 37) % 46)
        let colors = [Theme.Colors.focusAccent, Theme.Colors.novaAccent, Theme.Colors.success, Theme.Colors.warning]
        return RoundedRectangle(cornerRadius: 2)
            .fill(colors[index % colors.count])
            .frame(width: 7, height: 12)
            .rotationEffect(.degrees(isOpen ? Double(index * 53) : 0))
            .offset(x: isOpen ? cos(turn) * reach : 0, y: isOpen ? sin(turn) * reach * 0.8 + 18 : 0)
            .opacity(isOpen ? 0 : 1)
            .scaleEffect(isOpen ? 1 : 0.4)
            .animation(.easeOut(duration: 1.25), value: isOpen)
    }
}

// MARK: - Los temas

/// Se elige uno y llega el aviso que mandaría.
private struct TopicsScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isOpen = false
    @State private var chosen: Int?
    private static let topics = [
        ("soccerball", "Tu equipo", "Tu equipo juega el sábado a las \(exampleClock(18))"),
        ("tv", "Una serie", "El viernes sale la temporada nueva"),
        ("music.mic", "Un artista", "Anunció un concierto para marzo"),
        ("gamecontroller", "Un juego", "El lunes llega la actualización"),
    ]

    var body: some View {
        VStack(spacing: 22) {
            HStack(spacing: 12) {
                FocusOrbits(size: 26).accessibilityHidden(true)
                Text(chosen.map { Self.topics[$0].2 } ?? " ").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14).frame(minHeight: 58)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.08), radius: 12, y: 6)
            .id(chosen)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(y: -70).combined(with: .opacity), removal: .opacity))
            .opacity(chosen == nil ? 0 : 1)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(Self.topics.indices, id: \.self) { index in
                    chip(index).arrives(isOpen, index, reduceMotion: reduceMotion)
                }
            }
        }
        .onChange(of: isActive, initial: true) { _, active in if active { isOpen = true } }
    }

    private func chip(_ index: Int) -> some View {
        let isOn = chosen == index
        return Button {
            onTouch()
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.74)) { chosen = index }
        } label: {
            Label(Self.topics[index].1, systemImage: isOn ? "star.fill" : Self.topics[index].0)
                .font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .foregroundStyle(isOn ? Color.white : Theme.Colors.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(isOn ? AnyShapeStyle(Theme.Colors.actionGradient) : AnyShapeStyle(Theme.Colors.surface), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("scene.topic")
    }
}

// MARK: - «Más así»

private struct OpinionScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isOpen = false
    @State private var likes: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                FocusOrbits(size: 24).accessibilityHidden(true)
                Text("Mañana llueve justo cuando sales de clases. Lleva paraguas.")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .arrives(isOpen, reduceMotion: reduceMotion)
            HStack(spacing: 10) {
                choice(true, "Más así", "hand.thumbsup").arrives(isOpen, 2, reduceMotion: reduceMotion)
                choice(false, "Menos así", "hand.thumbsdown").arrives(isOpen, 3, reduceMotion: reduceMotion)
            }
            Text(likes == false ? "Anotado: menos mensajes como este." : "Anotado: te escribo más cosas así.")
                .font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                .opacity(likes == nil ? 0 : 1)
        }
        .onChange(of: isActive, initial: true) { _, active in if active { isOpen = true } }
    }

    private func choice(_ value: Bool, _ title: String, _ symbol: String) -> some View {
        let isOn = likes == value
        return Button {
            onTouch()
            withAnimation(reduceMotion ? nil : .answer) { likes = value }
        } label: {
            Label(title, systemImage: isOn ? symbol + ".fill" : symbol)
                .font(.subheadline.weight(.medium))
                .symbolEffect(.bounce, options: .nonRepeating, value: isOn)
                .foregroundStyle(isOn ? Color.white : Theme.Colors.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(isOn ? AnyShapeStyle(Theme.Colors.actionGradient) : AnyShapeStyle(Theme.Colors.surface), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("scene.opinion")
    }
}

// MARK: - La de todas

/// El símbolo de la novedad entre las órbitas. Al tocarlo giran.
struct SymbolScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let symbol: String
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isOpen = false
    @State private var turns = 0

    var body: some View {
        Button {
            onTouch()
            withAnimation(reduceMotion ? nil : .spring(response: 0.9, dampingFraction: 0.6)) { turns += 1 }
        } label: {
            ZStack {
                FocusOrbits(size: 190, spread: (isOpen || reduceMotion ? 38 : 90) + Double(turns) * 180).opacity(0.55)
                Image(systemName: symbol).font(.system(size: 50, weight: .medium)).foregroundStyle(Theme.Colors.focusAccent)
                    .symbolEffect(.bounce, value: turns)
                    .scaleEffect(isOpen || reduceMotion ? 1 : 0.4)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.6), value: isOpen)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ejemplo")
        .accessibilityIdentifier("scene.symbol")
        .onChange(of: isActive, initial: true) { _, active in if active { isOpen = true } }
    }
}

/// Las novedades anteriores como un mazo: al tocarlo pasa a la siguiente.
struct NewsDeck: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let features: [WhatsNew.Feature]
    @State private var isOpen = false
    @State private var front = 0

    var body: some View {
        Button {
            HapticManager.shared.tick()
            withAnimation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.74)) { front += 1 }
        } label: {
            ZStack {
                ForEach(Array(features.enumerated()), id: \.element) { index, feature in card(feature, index) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .modifier(NewsStage())
        .accessibilityLabel("Novedades anteriores")
        .accessibilityValue(features.isEmpty ? "" : features[front % features.count].title)
        .accessibilityIdentifier("scene.deck")
        .task {
            guard !reduceMotion else { return isOpen = true }
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(.spring(response: 0.8, dampingFraction: 0.62)) { isOpen = true }
        }
    }

    private func card(_ feature: WhatsNew.Feature, _ index: Int) -> some View {
        let depth = ((index - front) % features.count + features.count) % features.count, spread = isOpen ? 1.0 : 0
        return VStack(spacing: 14) {
            Image(systemName: feature.symbol).font(.system(size: 38, weight: .medium)).foregroundStyle(Theme.Colors.focusAccent)
            Text(feature.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.85)
        }
        // De las de atrás solo asoma el borde: con texto se verían letras cortadas.
        .opacity(depth == 0 ? 1 : 0)
        .padding(14)
        .frame(width: 148, height: 184)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Theme.Colors.border.opacity(0.7), lineWidth: 1) }
        .shadow(color: .black.opacity(depth == 0 ? 0.12 : 0.05), radius: 14, y: 8)
        .rotationEffect(.degrees((Double(depth) * 9 - 6) * spread), anchor: .bottom)
        .offset(x: (CGFloat(depth) * 26 - 38) * spread, y: CGFloat(depth) * -4 * spread)
        .scaleEffect(1 - CGFloat(min(depth, 4)) * 0.05)
        .opacity(depth < 4 ? 1 : 0)
        .zIndex(Double(features.count - depth))
    }
}
