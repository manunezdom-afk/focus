import SwiftUI

/// El ejemplo de una novedad: se mueve solo al llegar a su página y después responde al dedo. Es de muestra y
/// nada queda guardado, salvo el color, que se elige ahí mismo. Cada novedad tiene el suyo.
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
            // Se ofrece tocar cuando ya hay algo que tocar: un encargo primero se escribe y se busca.
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : feature == .errands || feature == .report ? 4 : feature == .tapped ? 6 : feature == .settings ? 2.4 : 0.9))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { showsHint = true }
        }
    }

    @ViewBuilder private var scene: some View {
        switch feature {
        case .shifts: ShiftsScene(isActive: isActive, onTouch: touch)
        case .kits: KitsScene(isActive: isActive, onTouch: touch)
        case .mentions: MentionsScene(isActive: isActive, onTouch: touch)
        case .meet: MeetScene(isActive: isActive, onTouch: touch)
        case .split: SplitScene(isActive: isActive, onTouch: touch)
        case .expiries: ExpiriesScene(isActive: isActive, onTouch: touch)
        case .things: ThingsScene(isActive: isActive, onTouch: touch)
        case .car: CarScene(isActive: isActive, onTouch: touch)
        case .shopping: ShoppingScene(isActive: isActive, onTouch: touch)
        case .loans: LoansScene(isActive: isActive, onTouch: touch)
        case .spare: SpareScene(isActive: isActive, onTouch: touch)
        case .tapped: TappedErrandScene(isActive: isActive, onTouch: touch)
        case .waze: WazeScene(isActive: isActive, onTouch: touch)
        case .manner: MannerScene(isActive: isActive, isTouched: touched, onTouch: touch)
        case .hours: HoursScene(isActive: isActive, isTouched: touched, onTouch: touch)
        case .portrait: PortraitScene(isActive: isActive, onTouch: touch)
        case .alerts: AlertsScene(isActive: isActive, onTouch: touch)
        case .apps: AppsScene(isActive: isActive, onTouch: touch)
        case .rest: RestScene(isActive: isActive, onTouch: touch)
        case .school: SchoolScene(isActive: isActive, onTouch: touch)
        case .music: MusicScene(isActive: isActive, onTouch: touch)
        case .reach: ReachScene(isActive: isActive, onTouch: touch)
        case .routes: RouteScene(isActive: isActive, onTouch: touch)
        case .dayPlan: DayPlanScene(isActive: isActive, onTouch: touch)
        case .notice: NoticeScene(isActive: isActive, onTouch: touch)
        case .noted: NotedScene(isActive: isActive, onTouch: touch)
        case .together: TogetherScene(isActive: isActive, onTouch: touch)
        case .overnight: OvernightScene(isActive: isActive, onTouch: touch)
        case .done: DoneScene(isActive: isActive, onTouch: touch)
        case .simple: SimpleScene(isActive: isActive, onTouch: touch)
        case .lockScreen: LockScene(isActive: isActive, onTouch: touch)
        case .copies: CopiesScene(isActive: isActive, onTouch: touch)
        case .today: TodayScene(isActive: isActive, onTouch: touch)
        case .phrases: PhraseScene(isActive: isActive, onTouch: touch)
        case .settings: SettingsScene(isActive: isActive, onTouch: touch)
        case .report: ReportScene(isActive: isActive, onTouch: touch)
        case .countdown: CountdownScene(isActive: isActive, onTouch: touch)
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
        case .research: ResearchScene(isActive: isActive, onTouch: touch)
        case .bar: BarScene(isActive: isActive, isTouched: touched, onTouch: touch)
        case .goals: GoalScene(isActive: isActive, onTouch: touch)
        case .style: ToneScene(isActive: isActive, isTouched: touched, onTouch: touch)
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

extension Animation {
    /// Lo que aparece en los ejemplos rebota apenas.
    static func arrival(_ index: Int = 0) -> Animation { .spring(response: 0.46, dampingFraction: 0.68).delay(0.1 + Double(index) * 0.07) }
    static let answer = Animation.spring(response: 0.36, dampingFraction: 0.72)
}

extension View {
    /// Aparece creciendo desde un poco más abajo.
    func arrives(_ isHere: Bool, _ index: Int = 0, reduceMotion: Bool) -> some View {
        scaleEffect(isHere || reduceMotion ? 1 : 0.86)
            .offset(y: isHere || reduceMotion ? 0 : 18)
            .opacity(isHere ? 1 : 0)
            .animation(reduceMotion ? nil : .arrival(index), value: isHere)
    }
}

// MARK: - El día armado

/// Tres cosas sin hora que se van a su lugar entre lo que ya estaba. Las ubica lo mismo que arma el día de verdad: al tocar una
/// sale, y al tocarla arriba vuelve.
private struct DayPlanScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    /// Cuántas ya llegaron a su lugar.
    @State private var placed = 0
    @State private var out: Set<String> = []
    @Namespace private var space

    private static let day = Calendar.current.startOfDay(for: Date()), now = day.addingTimeInterval(9 * 3600)
    private static let events = [("Reunión de equipo", 11.0, EventSection.reunion), ("Almuerzo con Ana", 13, .personal)].map {
        FocusEvent(title: $0.0, startTime: day.addingTimeInterval($0.1 * 3600), endTime: day.addingTimeInterval(($0.1 + 1) * 3600), section: $0.2)
    }
    private static let tasks = ["Escribir el informe", "Llamar al banco", "Comprar pan"].map { FocusTask(title: $0, dueDate: day) }

    private func plan(_ out: Set<String>) -> DayPlan {
        DayPlanner(.today, from: DayPlan.Sources(events: Self.events, tasks: Self.tasks), choices: Dictionary(uniqueKeysWithValues: out.map { ($0, DayPlan.Choice(fate: .out)) }), now: Self.now).plan()
    }

    var body: some View {
        let whole = plan([]).added, here = Set(whole.prefix(placed).map(\.id)).subtracting(out), plan = plan(out)
        let rows = (plan.days.first?.rows ?? []).filter { if case .added(let item) = $0 { return here.contains(item.id) } else { return true } }
        VStack(alignment: .leading, spacing: 14) {
            tray(whole.filter { !here.contains($0.id) }, all: whole.count, plan: plan)
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    line(row).transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.3).delay(reduceMotion ? 0 : 0.12)), removal: .opacity.animation(.easeOut(duration: 0.12))))
                }
            }
            .background(Theme.Colors.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .frame(maxWidth: 320, maxHeight: .infinity, alignment: .top)
        .padding(.top, 6)
        .arrives(isHere, reduceMotion: reduceMotion)
        .onChange(of: isActive, initial: true) { _, active in if active { isHere = true } }
        .task(id: isActive) {
            guard isActive, placed == 0 else { return }
            guard !reduceMotion else { placed = whole.count; return }
            try? await Task.sleep(for: .seconds(1))
            for _ in whole {
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.6, dampingFraction: 0.84)) { placed += 1 }
                try? await Task.sleep(for: .seconds(0.42))
            }
        }
    }

    /// Lo que todavía no tiene hora. Con todo puesto, cuánto suma.
    private func tray(_ waiting: [DayPlan.Item], all: Int, plan: DayPlan) -> some View {
        HStack(spacing: 8) {
            TurningText(waiting.count == all ? "\(all) cosas sin hora" : waiting.isEmpty ? plan.tally : waiting.count == 1 ? "1 sin hora" : "\(waiting.count) sin hora")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                .accessibilityIdentifier("scene.plan.tally")
            Spacer(minLength: 8)
            ForEach(waiting) { item in
                Button { move(item.id, isGoing: false) } label: {
                    drawing(item).frame(width: 40, height: 40).background(Theme.Colors.surface.opacity(0.75), in: Circle()).focusTapTarget(minWidth: 40)
                }
                .buttonStyle(.plain)
                .transition(.opacity)
                .accessibilityLabel("Sumar \(item.title)")
                .accessibilityIdentifier("scene.plan.add")
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 4)
    }

    @ViewBuilder private func line(_ row: DayPlan.Day.Row) -> some View {
        switch row {
        case .fixed(let event):
            HStack(spacing: 12) {
                ActivityArtView(art: event.art, tint: event.artColor, size: 20).opacity(0.7)
                words(event.title, hour: event.startTime, isNew: false)
            }
            .frame(minHeight: 44).padding(.horizontal, 14)
            .accessibilityElement(children: .combine)
        case .added(let item):
            Button { move(item.id, isGoing: true) } label: {
                HStack(spacing: 12) {
                    drawing(item)
                    words(item.title, hour: item.slot.start, isNew: true)
                }
                .frame(minHeight: 44).padding(.horizontal, 14).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("La saca de este día")
            .accessibilityIdentifier("scene.plan")
        }
    }

    /// El dibujo viaja de arriba a su línea, y de vuelta.
    private func drawing(_ item: DayPlan.Item) -> some View {
        ActivityArtView(art: item.event.art, tint: item.event.artColor, size: 20).matchedGeometryEffect(id: item.id, in: space)
    }

    private func words(_ title: String, hour: Date, isNew: Bool) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.subheadline.weight(isNew ? .medium : .regular)).foregroundStyle(isNew ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
            Spacer(minLength: 8)
            Text(hour.formatted(.dateTime.hour().minute())).font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(isNew ? Theme.Colors.focusAccent : Theme.Colors.textSecondary).contentTransition(.numericText())
        }
    }

    private func move(_ id: String, isGoing: Bool) {
        onTouch()
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86)) {
            // Tocar una que todavía no llega las deja a todas en su lugar.
            placed = Self.tasks.count
            if isGoing { out.insert(id) } else { out.remove(id) }
        }
    }
}

// MARK: - El aviso que se hace a un lado

/// Se agenda algo: sale el aviso y en un par de segundos se va hacia el lado, igual que el de verdad. La hora queda puesta en
/// el día. Al tocar otra, se agenda esa.
private struct NoticeScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    /// La que se está avisando, y si ya va saliendo.
    @State private var told: Int?
    @State private var isLeaving = false
    @State private var saved: Set<Int> = []
    @State private var turn = 0

    private static let plans = [("Yoga", 19.0, EventSection.entrenamiento), ("Cena con Ana", 21, .personal), ("Llamar al banco", 12, .personal)]
        .map { FocusEvent(title: $0.0, startTime: Calendar.current.startOfDay(for: Date()).addingTimeInterval($0.1 * 3600), section: $0.2) }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                if let told {
                    notice(Self.plans[told])
                        .modifier(SlidesAway(isLeaving: isLeaving, corner: 20, shadow: .init(opacity: 0.12, radius: 12, y: 5)))
                        .id(turn)
                        .transition(.page(from: .offset(y: 14).combined(with: .scale(scale: 0.96))))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(told.map { "\(Self.title). \(Self.plans[$0].title), hoy a las \(FocusSession.clock(Self.plans[$0].startTime))" } ?? "El aviso ya se fue")
            .accessibilityIdentifier("scene.notice.card")
            VStack(spacing: 0) {
                ForEach(Array(Self.plans.enumerated()), id: \.offset) { index, event in
                    if index > 0 { FocusDivider() }
                    row(event, index)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            guard turn > 0 else {
                try? await Task.sleep(for: .seconds(1.1))
                guard !Task.isCancelled else { return }
                return tell(0)
            }
            guard told != nil else { return }
            try? await Task.sleep(for: .seconds(PassingNotice.time(2.5)))
            guard !Task.isCancelled else { return }
            isLeaving = true
            try? await Task.sleep(for: .seconds(SlidesAway.time))
            guard !Task.isCancelled else { return }
            told = nil
            isLeaving = false
        }
    }

    private static var title: String { "\(AssistantBrand.displayName) te lo agendó" }

    private func tell(_ index: Int) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.84)) {
            isLeaving = false
            told = index
            turn += 1
            saved.insert(index)
        }
    }

    private func notice(_ event: FocusEvent) -> some View {
        HStack(spacing: 12) {
            FocusMark(size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text("\(event.title) · hoy, \(FocusSession.clock(event.startTime))").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 5)
    }

    private func row(_ event: FocusEvent, _ index: Int) -> some View {
        let isSaved = saved.contains(index)
        return Button {
            onTouch()
            tell(index)
        } label: {
            HStack(spacing: 12) {
                ActivityArtView(art: event.art, tint: event.artColor, size: 22).opacity(isSaved ? 1 : 0.5)
                Text(event.title).font(.subheadline.weight(.medium)).foregroundStyle(isSaved ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
                Spacer(minLength: 8)
                ZStack(alignment: .trailing) {
                    Text(FocusSession.clock(event.startTime)).monospacedDigit().foregroundStyle(Theme.Colors.textSecondary).opacity(isSaved ? 1 : 0)
                    Image(systemName: "plus").foregroundStyle(Theme.Colors.focusAccent).opacity(isSaved ? 0 : 1)
                }
                .font(.subheadline)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(event.title)
        .accessibilityValue(isSaved ? "Hoy a las \(FocusSession.clock(event.startTime))" : "Sin agendar")
        .accessibilityIdentifier("scene.notice")
    }
}

// MARK: - Avisos que dicen qué llevar

/// Lo que se pide arriba y, debajo, el aviso que llega media hora antes con eso escrito. Lo escribe lo mismo que escribe los de
/// verdad. Al tocar otra actividad se pide para esa y llega el suyo.
private struct NotedScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    /// Lo que se pidió, y el aviso que ya llegó: primero se lee la frase.
    @State private var asked: Int?
    @State private var rung: Int?
    @State private var turn = 0

    private struct Plan {
        let name: String, title: String, hour: Double, section: EventSection
        let brings: String
        var request: String { "Avísame media hora antes que lleve \(brings)" }
        var note: String { "Llevar \(brings)" }
        var text: NotificationCopy.Text {
            let start = Calendar.current.startOfDay(for: Date()).addingTimeInterval(hour * 3_600)
            return NotificationCopy.event(title: title, section: section, isReminder: false, fireDate: start.addingTimeInterval(-1_800), start: start, style: .focus)
        }
    }
    private static let plans = [
        Plan(name: "Yoga", title: "Yoga", hour: 19, section: .entrenamiento, brings: "la toalla"),
        Plan(name: "Inglés", title: "Clase de inglés", hour: 17, section: .estudio, brings: "el libro"),
        Plan(name: "Cena", title: "Cena con Ana", hour: 21, section: .personal, brings: "el postre"),
    ]

    var body: some View {
        VStack(spacing: 16) {
            ZStack(alignment: .trailing) {
                if let asked {
                    Text(Self.plans[asked].request)
                        .font(.subheadline.weight(.medium)).foregroundStyle(.white).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .frame(maxWidth: 236)
                        .background(Theme.Colors.actionGradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .id(asked).transition(.page())
                }
            }
            .frame(maxWidth: .infinity, minHeight: 62, maxHeight: 62, alignment: .trailing)
            .accessibilityHidden(true)
            ZStack {
                if let rung { notice(Self.plans[rung]).id(rung).transition(.page(from: .offset(y: 22).combined(with: .scale(scale: 0.95)))) }
            }
            .frame(maxWidth: .infinity, minHeight: 104)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(rung.map { told(Self.plans[$0]) } ?? "Todavía no llega el aviso")
            .accessibilityIdentifier("scene.noted.card")
            HStack(spacing: 8) {
                ForEach(Array(Self.plans.enumerated()), id: \.offset) { index, plan in
                    SceneChoice(name: plan.name, isOn: asked == index) {
                        onTouch()
                        guard asked != index else { return }
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { asked = index }
                        turn += 1
                    }
                    .accessibilityHint(plan.request)
                    .accessibilityIdentifier("scene.noted")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            if asked == nil {
                try? await Task.sleep(for: .seconds(0.6))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { asked = 0 }
            }
            guard rung != asked else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86)) { rung = asked }
        }
    }

    private func told(_ plan: Plan) -> String { "\(plan.text.title). \(plan.text.body) \(plan.note)" }

    private func notice(_ plan: Plan) -> some View {
        HStack(alignment: .top, spacing: 12) {
            FocusMark(size: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(plan.text.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text(plan.text.body).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                Text("Tu nota: \(plan.note)").font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 5)
    }
}

// MARK: - Dilo todo junto

/// Una propuesta de Focus y tres respuestas que además piden algo. La frase aparece arriba, y la tarjeta hace las dos cosas.
private struct TogetherScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    /// Lo que se dijo, y lo que la tarjeta ya hizo: primero se lee la frase.
    @State private var said: Int?
    @State private var answered: Int?
    @State private var turn = 0

    private static let answers = [("Aceptar", "Aplícala y anota comprar leche"), ("Corregir", "A las 7, y avísame una hora antes"), ("Preguntar", "No, gracias. ¿Qué tengo mañana?")]
    private static func plan(_ title: String, _ hour: Double, _ section: EventSection) -> FocusEvent {
        FocusEvent(title: title, startTime: Calendar.current.startOfDay(for: Date()).addingTimeInterval(hour * 3600), section: section)
    }
    private static let study = plan("Estudiar", 18, .estudio), later = plan("Estudiar", 19, .estudio)
    private static let dentist = plan("Dentista", 10, .personal), lunch = plan("Almuerzo con Ana", 13.5, .personal)

    var body: some View {
        VStack(spacing: 16) {
            ZStack(alignment: .trailing) {
                if let said {
                    Text(Self.answers[said].1)
                        .font(.subheadline.weight(.medium)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.horizontal, 16).frame(height: 42)
                        .background(Theme.Colors.actionGradient, in: Capsule())
                        .id(said).transition(.page())
                }
            }
            .frame(maxWidth: .infinity, minHeight: 42, maxHeight: 42, alignment: .trailing)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                TurningText(answered == 0 ? "Listo" : answered == 2 ? "Mañana" : "Te propongo")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    .frame(height: 26, alignment: .bottomLeading)
                Turning(answered == 2) {
                    if answered == 2 { row(Self.dentist) } else { row(answered == 1 ? Self.later : Self.study, note: answered == 1 ? "Te aviso 1 hora antes" : nil, isDone: answered == 0) }
                }
                FocusDivider()
                Turning(answered == 0 || answered == 2 ? answered : nil) {
                    switch answered {
                    case 0: task
                    case 2: row(Self.lunch)
                    default: buttons
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(told)
            .accessibilityIdentifier("scene.together.card")
            HStack(spacing: 8) {
                ForEach(Array(Self.answers.enumerated()), id: \.offset) { index, answer in
                    SceneChoice(name: answer.0, isOn: said == index) {
                        onTouch()
                        guard said != index else { return }
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { said = index }
                        turn += 1
                    }
                    .accessibilityHint(answer.1)
                    .accessibilityIdentifier("scene.together")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            if said == nil {
                try? await Task.sleep(for: .seconds(1.4))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { said = 0 }
            }
            guard answered != said else { return }
            try? await Task.sleep(for: .seconds(0.7))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86)) { answered = said }
        }
    }

    /// Lo que muestra la tarjeta, dicho de corrido.
    private var told: String {
        func at(_ event: FocusEvent) -> String { "\(event.title) \(NotificationCopy.atClock(event.startTime))" }
        switch answered {
        case 0: return "Listo: \(at(Self.study)) y comprar leche"
        case 1: return "Te propongo: \(at(Self.later)), con aviso una hora antes"
        case 2: return "Mañana: \(at(Self.dentist)) y \(at(Self.lunch))"
        default: return "Te propongo: \(at(Self.study))"
        }
    }

    private func row(_ event: FocusEvent, note: String? = nil, isDone: Bool = false) -> some View {
        HStack(spacing: 12) {
            ActivityArtView(art: event.art, tint: event.artColor, size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                if let note { Text(note).font(.caption).foregroundStyle(Theme.Colors.textSecondary).transition(.page()) }
            }
            Spacer(minLength: 8)
            Text(FocusSession.clock(event.startTime)).font(.subheadline.monospacedDigit()).contentTransition(.numericText())
                .foregroundStyle(note == nil ? Theme.Colors.textSecondary : Theme.Colors.focusAccent)
            if isDone { mark.transition(.scale(scale: 0.4).combined(with: .opacity)) }
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .frame(height: 50)
    }

    private var mark: some View { Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(Theme.Colors.focusAccent) }

    private var task: some View {
        HStack(spacing: 12) {
            Image(systemName: "checklist").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary).frame(width: 22)
            Text("Comprar leche").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
            Spacer(minLength: 8)
            mark
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .frame(height: 50)
    }

    /// Los botones de la propuesta: con lo que se dice no hace falta tocarlos.
    private var buttons: some View {
        HStack(spacing: 18) {
            Text("Aplicar").foregroundStyle(Theme.Colors.focusAccent)
            Text("Descartar").foregroundStyle(Theme.Colors.textSecondary)
            Spacer(minLength: 0)
        }
        .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        .frame(height: 50)
    }
}

// MARK: - Lo que termina de madrugada

/// Una noche de punta a punta, con la medianoche en su lugar: la actividad llega hasta ahí y sigue hasta la hora en que termina.
/// Tocar otra la cambia por esa.
private struct OvernightScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var shown = 0
    /// Hasta la medianoche, y después hasta el final.
    @State private var reaches = false
    @State private var turn = 0

    /// La línea va de las 6 de la tarde a las 9 de la mañana.
    private static let opens = 18.0, lasts = 15.0
    private static let nights = [("Fiesta", "Fiesta", 22.0, 28.0), ("Turno de noche", "Turno", 20, 32), ("Vuelo", "Vuelo", 23.5, 30.5)].map { title, short, from, to in
        let day = Calendar.current.startOfDay(for: Date())
        return (event: FocusEvent(title: title, startTime: day.addingTimeInterval(from * 3600), endTime: day.addingTimeInterval(to * 3600), section: title == "Fiesta" ? .personal : .reunion),
                short: short, from: (from - opens) / lasts, to: (to - opens) / lasts)
    }
    private static let midnight = (24 - opens) / lasts

    var body: some View {
        let night = Self.nights[shown]
        return VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ActivityArtView(art: night.event.art, tint: night.event.artColor, size: 24)
                        .id(shown).transition(.page())
                    VStack(alignment: .leading, spacing: 2) {
                        TurningText(night.event.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        TurningText(night.event.timeRangeLabel).font(.footnote.monospacedDigit()).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    Spacer(minLength: 8)
                    TurningText(night.event.durationLabel ?? "").font(.footnote.weight(.medium).monospacedDigit()).foregroundStyle(Theme.Colors.focusAccent)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                line(night.event.artColor, from: night.from, to: reaches ? night.to : Self.midnight)
            }
            .padding(16)
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(night.event.title), \(NotificationCopy.fromTo(night.event.startTime, night.event.endTime ?? night.event.startTime))")
            .accessibilityValue(reaches ? "Termina al otro día" : "Hasta la medianoche")
            .accessibilityIdentifier("scene.overnight.night")
            HStack(spacing: 8) {
                ForEach(Array(Self.nights.enumerated()), id: \.offset) { index, item in
                    SceneChoice(name: item.short, isOn: shown == index) {
                        onTouch()
                        guard shown != index else { return }
                        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86)) { shown = index; reaches = reduceMotion }
                        turn += 1
                    }
                    .accessibilityIdentifier("scene.overnight")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            let isFirst = !isHere
            isHere = true
            try? await Task.sleep(for: .seconds(isFirst ? 1.2 : 0.5))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.9, dampingFraction: 0.88)) { reaches = true }
        }
    }

    /// El tramo sobre la noche, con los dos días a cada lado de la medianoche.
    private func line(_ tint: Color, from: Double, to: Double) -> some View {
        VStack(spacing: 7) {
            GeometryReader { space in
                let width = space.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.Colors.border.opacity(0.55)).frame(height: 3)
                    Capsule().fill(tint.opacity(0.9)).frame(width: max(10, width * (to - from)), height: 10).offset(x: width * from)
                    Capsule().fill(Theme.Colors.textSecondary.opacity(0.7)).frame(width: 1.5, height: 26).offset(x: width * Self.midnight - 0.75)
                }
                .frame(height: 26)
            }
            .frame(height: 26)
            GeometryReader { space in
                let width = space.size.width
                Text("Hoy").frame(width: width * Self.midnight)
                Text("Mañana").frame(width: width * (1 - Self.midnight)).offset(x: width * Self.midnight)
            }
            .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            .frame(height: 16)
        }
    }

}

/// Una de las opciones que van debajo de un ejemplo.
struct SceneChoice: View {
    let name: String
    let isOn: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            Text(name).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(isOn ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(isOn ? Theme.Colors.focusAccent.opacity(0.13) : Theme.Colors.surface.opacity(0.6)))
                .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.Colors.focusAccent.opacity(isOn ? 0.45 : 0), lineWidth: 1) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Lo que ya hiciste

/// «Ya llamé al banco»: la actividad se tacha y deja de avisar. Las otras se completan al tocarlas, y otro toque las devuelve.
private struct DoneScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    /// Lo último que contó.
    @State private var said: Int?
    @State private var done: Set<Int> = []

    private static let plans = [("Llamar al banco", 12.0, "Ya llamé al banco"), ("Regar las plantas", 18, "Listo, regué las plantas"), ("Sacar la basura", 20, "Ya saqué la basura")]
        .map { (event: FocusEvent(title: $0.0, startTime: Calendar.current.startOfDay(for: Date()).addingTimeInterval($0.1 * 3600), section: .personal), words: $0.2) }

    var body: some View {
        VStack(spacing: 16) {
            ZStack(alignment: .trailing) {
                if let said {
                    Text(Self.plans[said].words)
                        .font(.subheadline.weight(.medium)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 16).frame(height: 42)
                        .background(Theme.Colors.actionGradient, in: Capsule())
                        .id(said).transition(.page())
                }
            }
            .frame(maxWidth: .infinity, minHeight: 42, maxHeight: 42, alignment: .trailing)
            .accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(Array(Self.plans.enumerated()), id: \.offset) { index, plan in
                    if index > 0 { FocusDivider() }
                    row(plan.event, index)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive) {
            guard isActive else { return }
            isHere = true
            guard said == nil else { return }
            try? await Task.sleep(for: .seconds(1.3))
            guard !Task.isCancelled, said == nil else { return }
            tell(0)
        }
    }

    /// Primero lo dice, y enseguida queda tachada.
    private func tell(_ index: Int) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { said = index }
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86).delay(0.35)) { _ = done.insert(index) }
    }

    private func row(_ event: FocusEvent, _ index: Int) -> some View {
        let isDone = done.contains(index)
        return Button {
            onTouch()
            guard isDone else { return tell(index) }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { _ = done.remove(index); if said == index { said = done.max() } }
        } label: {
            HStack(spacing: 12) {
                ActivityArtView(art: event.art, tint: event.artColor, size: 22).opacity(isDone ? 0.5 : 1)
                Text(event.title).font(.subheadline.weight(.medium)).foregroundStyle(isDone ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Theme.Colors.textSecondary).frame(height: 1.2).scaleEffect(x: isDone ? 1 : 0, anchor: .leading)
                    }
                Spacer(minLength: 8)
                ZStack(alignment: .trailing) {
                    Text(FocusSession.clock(event.startTime)).monospacedDigit().foregroundStyle(Theme.Colors.textSecondary).opacity(isDone ? 0 : 1)
                    Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(Theme.Colors.focusAccent)
                        .scaleEffect(isDone || reduceMotion ? 1 : 0.4).opacity(isDone ? 1 : 0)
                }
                .font(.subheadline)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(height: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(event.title)
        .accessibilityValue(isDone ? "Completada" : "A las \(FocusSession.clock(event.startTime))")
        .accessibilityIdentifier("scene.done")
    }
}

// MARK: - Una cosa a la vez

/// Hoy con todo lo que Focus tenía para decir a la vez: cada cosa espera su turno y queda una línea. Tocarla la abre, y al
/// contestar llega la que sigue.
private struct SimpleScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var isSimple = false
    @State private var isOpen = false
    @State private var turn = 0
    private static let event = FocusEvent(title: "Gimnasio", startTime: Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date(), section: .entrenamiento)
    private static let offers: [(symbol: String, title: String, detail: String, yes: String)] = [
        ("bell.badge", "¿Te aviso media hora antes?", "Así alcanzas a llegar al gimnasio.", "Sí, avísame"),
        ("gift", "Leo cumple años el jueves", "Te puedo buscar ideas para el regalo.", "Dame ideas"),
        ("checklist", "¿Pagas hoy la luz?", "Vence mañana y tienes un rato libre.", "Agéndalo"),
    ]

    private var shown: [Int] { isSimple ? [turn] : Array(Self.offers.indices) }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ActivityArtView(art: Self.event.art, tint: Self.event.artColor, size: 22)
                Text(Self.event.title).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                Spacer(minLength: 8)
                Text(FocusSession.clock(Self.event.startTime)).font(.headline).monospacedDigit().foregroundStyle(Theme.Colors.focusAccent)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 16).frame(height: 60)
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            ZStack(alignment: .top) {
                VStack(spacing: 8) {
                    ForEach(shown, id: \.self) { index in
                        offer(index).transition(.asymmetric(insertion: .page(), removal: reduceMotion ? .opacity : .scale(scale: 0.86, anchor: .top).combined(with: .opacity)))
                    }
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive) {
            guard isActive else { return }
            isHere = true
            guard !isSimple else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.5))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86)) { isSimple = true }
        }
    }

    private func offer(_ index: Int) -> some View {
        let offer = Self.offers[index], opened = isOpen && isSimple
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                onTouch()
                change { if isSimple { isOpen.toggle() } else { (isSimple, turn, isOpen) = (true, index, true) } }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: offer.symbol).font(.body).foregroundStyle(Theme.Colors.focusAccent).frame(width: 24)
                    Text(offer.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                        .rotationEffect(.degrees(opened ? 180 : 0))
                }
                .padding(.horizontal, 14).frame(height: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(offer.title)
            .accessibilityValue(opened ? "Abierto" : "Cerrado")
            .accessibilityIdentifier("scene.simple")
            if opened {
                VStack(alignment: .leading, spacing: 12) {
                    Text(offer.detail).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    HStack(spacing: 8) {
                        answer(offer.yes, isMain: true)
                        answer("Ahora no", isMain: false)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding([.horizontal, .bottom], 14)
                .transition(.page())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .geometryGroup()
    }

    private func answer(_ title: String, isMain: Bool) -> some View {
        Button {
            onTouch()
            HapticManager.shared.success()
            change { (turn, isOpen) = ((turn + 1) % Self.offers.count, false) }
        } label: {
            Text(title).font(.subheadline.weight(isMain ? .semibold : .medium)).foregroundStyle(isMain ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.Colors.textSecondary))
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isMain ? AnyShapeStyle(Theme.Colors.actionGradient) : AnyShapeStyle(Theme.Colors.surfaceHigh), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(isMain ? "scene.simple.yes" : "scene.simple.no")
    }

    private func change(_ change: () -> Void) { withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86), change) }
}

// MARK: - Lo mismo en otro calendario

/// Una actividad de Focus y su copia en el calendario del trabajo. Al tocarla cambia de hora, y la copia la sigue. Tocar el del
/// trabajo la deja en «Ocupado».
private struct CopiesScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var isCopied = false
    @State private var isTouched = false
    @State private var step = 0
    /// Dónde va la copia: llega un momento después.
    @State private var copyStep = 0
    @State private var hidesName = false
    @State private var following: Task<Void, Never>?
    private static let first = 15, steps = 3
    private static let row: CGFloat = 44
    private static let event = FocusEvent(title: "Dentista", startTime: Date(), section: .personal)

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            mine.arrives(isHere, reduceMotion: reduceMotion)
            theirs.arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 312)
        .task(id: isActive) {
            guard isActive else { return }
            isHere = true
            guard !isCopied else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.1))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.82)) { isCopied = true }
            guard !reduceMotion else { return }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, !isTouched else { return }
            move()
        }
    }

    private func title(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textSecondary).labelStyle(.titleAndIcon).lineLimit(1)
    }

    private var mine: some View {
        Button {
            isTouched = true
            onTouch()
            move()
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                title("Focus", "sun.max")
                VStack(alignment: .leading, spacing: 6) {
                    ActivityArtView(art: Self.event.art, tint: Self.event.artColor, size: 24)
                    Text(exampleClock(Self.first + step)).font(.title3.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                        .foregroundStyle(Theme.Colors.focusAccent).lineLimit(1).minimumScaleFactor(0.7)
                    Text(Self.event.title).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 28 + Self.row * 4)
            .padding(14)
            .focusHighlight()
            .contentShape(Rectangle())
        }
        .buttonStyle(.focusPress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Cambia la hora")
        .accessibilityIdentifier("scene.copies")
    }

    private var theirs: some View {
        Button {
            isTouched = true
            onTouch()
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { hidesName.toggle() }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                title("Trabajo", "briefcase")
                ZStack(alignment: .topLeading) {
                    ForEach(0..<4, id: \.self) { line in FocusDivider().offset(y: CGFloat(line) * Self.row) }
                    block("Comité", exampleClock(Self.first - 1), Theme.Colors.textTertiary)
                    if isCopied {
                        block(hidesName ? "Ocupado" : Self.event.title, exampleClock(Self.first + copyStep), Theme.Colors.focusAccent)
                            .offset(y: CGFloat(copyStep + 1) * Self.row)
                            .transition(reduceMotion ? .opacity : .offset(x: -150).combined(with: .opacity))
                    }
                }
                .frame(height: Self.row * 4, alignment: .top)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.focusPress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Cambia entre su nombre y «Ocupado»")
        .accessibilityIdentifier("scene.copies.busy")
    }

    private func block(_ name: String, _ hour: String, _ tint: Color) -> some View {
        HStack(spacing: 7) {
            Capsule().fill(tint).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                TurningText(name).font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text(hour).font(.caption2).monospacedDigit().contentTransition(.numericText()).foregroundStyle(Theme.Colors.textSecondary)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5).padding(.horizontal, 6)
        .frame(height: Self.row - 6)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .padding(.vertical, 3)
    }

    /// Cambia en Focus, y allá un momento después.
    private func move() {
        withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.84)) { step = (step + 1) % Self.steps }
        following?.cancel()
        following = Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 450))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8)) { (copyStep, isCopied) = (step, true) }
        }
    }
}

// MARK: - Cuánto falta para empezar

/// La pantalla de bloqueo media hora antes, con las mismas palabras que la de verdad: cuenta lo que falta para empezar y, al
/// empezar, dice hasta qué hora va. Cada toque adelanta la hora.
private struct LockScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var isTouched = false
    @State private var moment = 0
    /// Desde cuándo se ve esta hora: el reloj de la tarjeta corre de verdad.
    @State private var since = Date()
    /// Minutos desde que empieza.
    private static let moments: [Double] = [-25, -10, 0, 40]
    private static let event: FocusEvent = {
        let start = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()
        return FocusEvent(title: "Clase de inglés", startTime: start, endTime: start.addingTimeInterval(90 * 60), section: .estudio)
    }()
    private static let end = event.startTime.addingTimeInterval(90 * 60)
    private static let shown = WidgetSnapshot.Event(id: event.id, title: event.title, start: event.startTime, end: end, kind: event.section.rawValue, pointInTime: false)

    private var now: Date { Self.event.startTime.addingTimeInterval(Self.moments[moment] * 60) }
    private var phase: DayActivityPlan.Phase { DayActivityPlan.phase(of: Self.shown, at: now) }
    /// La de un iPhone bloqueado: «5:50», sin «p. m.». Pedida así al sistema, vuelve con un cero delante.
    private var bigClock: String {
        let whole = now.formatted(.dateTime.hour().minute().attributed)
        return whole.runs.filter { $0.dateField != .amPM }.map { String(whole[$0.range].characters) }.joined().trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        Button {
            isTouched = true
            onTouch()
            advance()
        } label: {
            VStack(spacing: 26) {
                VStack(spacing: 0) {
                    Text(DateFormatters.capitalizeFirst(now.formatted(.dateTime.weekday(.wide).day().month(.wide)))).font(.footnote.weight(.semibold))
                    Text(bigClock).font(.system(size: 60, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                }
                .foregroundStyle(Theme.Colors.textPrimary.opacity(0.8))
                .arrives(isHere, reduceMotion: reduceMotion)
                card.arrives(isHere, 1, reduceMotion: reduceMotion)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.focusPress)
        .frame(maxWidth: 312)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Adelanta la hora")
        .accessibilityIdentifier("scene.lock")
        .task(id: isActive) {
            guard isActive else { return }
            isHere = true
            // Pasa el rato hasta que empieza. Desde ahí es de quien toca.
            while moment < 2 {
                try? await Task.sleep(for: .seconds(1.9))
                guard !Task.isCancelled, !isTouched else { return }
                advance()
            }
        }
    }

    private var card: some View {
        let left = (phase == .upcoming ? Self.event.startTime : Self.end).timeIntervalSince(now)
        return AlertCardView(title: Self.event.title, detail: DayActivityText.when(.init(now: Self.shown), phase, at: now), symbol: Self.event.art.symbol) {
            ZStack(alignment: .trailing) {
                Group {
                    if phase == .upcoming { Text("En \(Int(left / 60)) min") } else { Text(timerInterval: since...since.addingTimeInterval(left), countsDown: true).monospacedDigit() }
                }
                .font(.headline).modifier(AlertCardTint()).multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.7)
                .id(moment).transition(.page())
            }
            .frame(width: 86, alignment: .trailing)
        }
        .modifier(AlertCardSurface())
    }

    private func advance() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) {
            moment = (moment + 1) % Self.moments.count
            since = Date()
        }
    }
}

// MARK: - Hoy es solo hoy

/// Hoy, con cosas de otros días mezcladas: cada una se va a su día, con las piezas de Agenda, la tarea sin fecha se va a
/// Tareas, y queda lo de hoy. Tocar un día muestra lo que tiene.
private struct TodayScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var isSorted = false
    @State private var isTouched = false
    @State private var chosen = 0
    @Namespace private var week

    private struct Plan: Identifiable {
        /// `day` -1: sin fecha.
        let id: Int, day: Int
        let event: FocusEvent
    }

    private static let today = Calendar.current.startOfDay(for: Date())
    private static let days = (0..<5).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    private static let plans = [(0, "Clase de piano", 10.0, EventSection.estudio), (1, "Dentista", 9, .personal), (-1, "Ordenar las fotos", 12, .personal), (0, "Gimnasio", 19, .entrenamiento)]
        .enumerated().map { index, plan in
            Plan(id: index, day: plan.0, event: FocusEvent(title: plan.1, startTime: days[max(0, plan.0)].addingTimeInterval(plan.2 * 3600), section: plan.3))
        }

    private var shown: [Plan] { isSorted ? Self.plans.filter { $0.day == chosen } : Self.plans }

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 2) {
                ForEach(Array(Self.days.enumerated()), id: \.offset) { index, date in
                    DayPill(date: date, isToday: Calendar.current.isDateInToday(date), isSelected: index == chosen, eventsCount: isSorted || index == 0 ? Self.plans.filter { $0.day == index }.count : 0, space: week) {
                        isTouched = true
                        onTouch()
                        open(index)
                    }
                    .accessibilityIdentifier("scene.today.day")
                }
            }
            .arrives(isHere, reduceMotion: reduceMotion)
            list.arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive) {
            guard isActive else { return }
            isHere = true
            // Se ordena, enseña lo de mañana y vuelve a hoy. Desde ahí es de quien toca.
            for day in [0, 1, 0] {
                try? await Task.sleep(for: .seconds(isSorted ? 1.9 : 1.4))
                guard !Task.isCancelled, !isTouched else { return }
                open(day)
            }
        }
    }

    private func open(_ day: Int) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86)) { (isSorted, chosen) = (true, day) }
    }

    private func name(_ day: Int) -> String {
        day < 0 ? "Sin fecha" : day == 0 ? "Hoy" : day == 1 ? "Mañana" : DateFormatters.capitalizeFirst(Self.days[day].formatted(.dateTime.weekday(.wide)))
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name(chosen)).font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                .id(chosen).transition(.page())
                .padding(.bottom, 4)
            ForEach(shown) { plan in
                VStack(spacing: 0) {
                    if plan.id != shown.first?.id { FocusDivider() }
                    HStack(spacing: 12) {
                        ActivityArtView(art: plan.event.art, tint: plan.event.artColor, size: 20)
                        Text(plan.event.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                        Spacer(minLength: 8)
                        // Mezclado se veía de qué día era; en su día, la hora.
                        Text(isSorted || plan.day == 0 ? FocusSession.clock(plan.event.startTime) : name(plan.day))
                            .font(.subheadline).monospacedDigit().foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(height: 44)
                }
                .transition(.asymmetric(insertion: .page(), removal: leaving(plan)))
            }
            if shown.isEmpty {
                Text("Nada todavía").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).frame(height: 44).transition(.page())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.vertical, 14)
        .focusHighlight()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("scene.today")
    }

    /// Lo de otro día sube hasta su lugar en la semana. Lo que no tiene fecha baja: su pestaña está abajo.
    private func leaving(_ plan: Plan) -> AnyTransition {
        if !isSorted, !reduceMotion, plan.day < 0 { return .offset(y: 120).combined(with: .scale(scale: 0.6)).combined(with: .opacity) }
        guard !isSorted, !reduceMotion, plan.day > 0 else { return .page() }
        return .offset(x: CGFloat(plan.day) * 54 - 108, y: -60 - CGFloat(plan.id) * 44).combined(with: .scale(scale: 0.4)).combined(with: .opacity)
    }
}

// MARK: - Avisos que no se repiten

/// Llega un aviso tras otro y su final sube a la lista: ninguno termina igual. Los escribe lo mismo que escribe los de
/// verdad. Al tocar llega el siguiente.
private struct PhraseScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    /// El último es el que acaba de llegar.
    @State private var notices: [Notice] = []
    @State private var book = ClosingBook()
    @State private var isTouched = false

    private struct Notice: Identifiable {
        let id: Int
        let event: FocusEvent
        let title: String, sentence: String, closing: String
    }

    private static let plans: [(title: String, section: EventSection)] = [
        ("Visitar a tu tía", .personal), ("Reunión con Ana", .reunion), ("Gimnasio", .entrenamiento), ("Pagar la luz", .personal), ("Estudiar historia", .estudio)
    ]
    private static let first = Date()

    var body: some View {
        Button {
            isTouched = true
            onTouch()
            arrive()
        } label: {
            VStack(spacing: 14) {
                past
                card
            }
            .frame(maxWidth: 320, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notices.last.map { "\($0.title). \($0.sentence) \($0.closing)" } ?? "Un aviso")
        .accessibilityHint("Muestra otro aviso")
        .accessibilityIdentifier("scene.phrases")
        .task(id: isActive) {
            guard isActive else { return }
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(350)) }
            while notices.count < 3, !isTouched, !Task.isCancelled {
                arrive()
                if !reduceMotion { try? await Task.sleep(for: .seconds(2)) }
            }
        }
    }

    /// Cómo terminaron los anteriores.
    private var past: some View {
        VStack(spacing: 0) {
            ForEach(notices.dropLast()) { notice in
                let age = (notices.last?.id ?? notice.id) - notice.id
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        ActivityArtView(art: notice.event.art, tint: notice.event.artColor, size: 18)
                        Text(notice.closing).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 36)
                    FocusDivider()
                }
                .opacity(age <= 1 ? 1 : age == 2 ? 0.6 : 0.3)
                .transition(.asymmetric(insertion: .offset(y: 34).combined(with: .opacity), removal: .opacity))
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: 112, alignment: .bottom)
        .clipped()
    }

    @ViewBuilder private var card: some View {
        ZStack {
            if let notice = notices.last {
                HStack(alignment: .top, spacing: 12) {
                    FocusMark(size: 30)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(notice.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        Text(notice.sentence).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        Text(notice.closing).font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
                .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 12, y: 5)
                .id(notice.id)
                .transition(.page(from: .offset(y: 26).combined(with: .scale(scale: 0.94))))
            }
        }
        .frame(minHeight: 104)
    }

    private func arrive() {
        let index = (notices.last?.id ?? -1) + 1, plan = Self.plans[index % Self.plans.count]
        let at = Self.first.addingTimeInterval(Double(index) * 3_600)
        let event = FocusEvent(title: plan.title, startTime: at, endTime: at.addingTimeInterval(3_600), section: plan.section)
        let lines = NotificationCopy.eventClosings(title: plan.title, section: plan.section, isReminder: false, fireDate: at, start: at, style: .cercana)
        guard let closing = book.hand(to: [.init(alert: "\(index)", at: at, lines: lines)], now: at.addingTimeInterval(-60))["\(index)"] else { return }
        let text = NotificationCopy.event(title: plan.title, section: plan.section, isReminder: false, fireDate: at, start: at, style: .cercana, closing: closing)
        let notice = Notice(id: index, event: event, title: text.title, sentence: String(text.body.dropLast(closing.count + 1)), closing: closing)
        withAnimation(reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.86)) { notices = notices.suffix(3) + [notice] }
    }
}

// MARK: - Ajustes en orden

/// Llega todo revuelto y se acomoda solo en tres grupos. Al tocar uno se ve qué tiene y cómo está cada cosa.
private struct SettingsScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var drawings
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isTidy = false
    @State private var opened: Int?
    private typealias Row = (page: SettingsPage, now: String, x: CGFloat, y: CGFloat, turn: Double)
    /// Las opciones de verdad, con un estado de muestra, y dónde parte cada dibujo.
    private static let groups: [(title: String, rows: [Row])] = [
        ("Focus y tú", [(.style, "Directo", -38, 116, -22), (.writing, "Hasta 1 al día", -196, -34, 16), (.about, "Te conoce bien", -46, 68, 34)]),
        ("Tu día", [(.alerts, "10 min antes", 52, -66, 20), (.birthdays, "Ana, el viernes", -174, 88, -30), (.places, "Casa y trabajo", -124, -96, -14)]),
        ("La app", [(.look, "Azul", -74, -64, 28), (.shortcuts, "Oye, Siri", 14, 56, -18), (.privacy, "Qué se envía", -254, -38, 12)]),
    ]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Self.groups.indices, id: \.self) { index in card(index) }
        }
        .task(id: isActive) {
            guard isActive, !isTidy else { return }
            guard !reduceMotion else {
                (isTidy, opened) = (true, 0)
                return
            }
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            isTidy = true
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled, opened == nil else { return }
            withAnimation(.answer) { opened = 0 }
        }
    }

    private func card(_ index: Int) -> some View {
        let group = Self.groups[index], isOpen = opened == index
        return Button {
            onTouch()
            isTidy = true
            withAnimation(reduceMotion ? nil : .answer) { opened = isOpen ? nil : index }
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 16) {
                    Text(group.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        .opacity(isTidy ? 1 : 0)
                    Spacer(minLength: 8)
                    if !isOpen {
                        ForEach(group.rows.indices, id: \.self) { row in drawing(group.rows[row], order: index * 3 + row) }
                    }
                }
                .frame(height: 38)
                if isOpen {
                    ForEach(group.rows.indices, id: \.self) { row in
                        HStack(spacing: 10) {
                            drawing(group.rows[row], order: 0)
                            Text(group.rows[row].page.title).foregroundStyle(Theme.Colors.textPrimary)
                            Spacer(minLength: 6)
                            Text(group.rows[row].now).foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .font(.footnote)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(height: 28)
                        .transition(.page())
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, isOpen ? 7 : 0)
            .background { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.Colors.surface).opacity(isTidy ? 1 : 0) }
            .contentShape(Rectangle())
            // Las tarjetas aparecen cuando los dibujos ya casi llegaron.
            .animation(reduceMotion ? nil : .easeOut(duration: 0.35).delay(0.45), value: isTidy)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(group.title)
        .accessibilityValue(isOpen ? group.rows.map { "\($0.page.title), \($0.now)" }.joined(separator: ". ") : "")
        .accessibilityAddTraits(isOpen ? .isSelected : [])
        .accessibilityIdentifier("scene.group")
    }

    private func drawing(_ row: Row, order: Int) -> some View {
        Image(systemName: row.page.symbol)
            .font(.system(size: 15))
            .foregroundStyle(Theme.Colors.focusAccent)
            .frame(width: 22, height: 22)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.Colors.surface).padding(-8).opacity(isTidy ? 0 : 1)
            }
            .matchedGeometryEffect(id: row.page, in: drawings)
            .rotationEffect(.degrees(isTidy ? 0 : row.turn))
            .offset(x: isTidy ? 0 : row.x, y: isTidy ? 0 : row.y)
            .animation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.74).delay(Double(order) * 0.045), value: isTidy)
    }
}

// MARK: - Un pedido grande

/// Un mensaje largo que se lee entero y vuelve contestado por partes. Cada parte se abre al tocarla.
private struct ReportScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var lines = 0
    @State private var done = 0
    @State private var opened: Int?
    private static let ask = ["Queremos ir al sur en febrero. Somos", "cinco, con dos niños y un perro. Nos", "gustaría un lago, cocinar ahí y gastar…"]
    private static let parts = [
        ("Dónde ir", "Un pueblo con playa de lago, a media hora del aeropuerto."),
        ("Cuánto cuesta", "El arriendo y los pasajes, con el total para los cinco."),
        ("Qué haría ahora", "Reservar esta semana la cabaña que acepta perros."),
    ]
    private static let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    var body: some View {
        VStack(alignment: .trailing, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Self.ask.indices, id: \.self) { index in
                    Text(Self.ask[index]).opacity(index < lines ? 1 : 0).offset(y: index < lines || reduceMotion ? 0 : 6)
                }
            }
            .font(.footnote.weight(.medium)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Theme.Colors.actionGradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .arrives(isHere, reduceMotion: reduceMotion)
            .accessibilityElement(children: .combine)
            // El alto ya cuenta con una parte abierta: abrir otra no mueve el resto.
            VStack(spacing: 0) {
                ForEach(Self.parts.indices, id: \.self) { index in
                    if index > 0 { FocusDivider.row(46) }
                    part(index)
                }
            }
            .background(Theme.Colors.surface, in: Self.shape)
            .frame(height: 172, alignment: .top)
            .arrives(lines == Self.ask.count, 1, reduceMotion: reduceMotion)
            .allowsHitTesting(done == Self.parts.count)
        }
        .frame(maxWidth: 320)
        .task(id: isActive) { await play() }
    }

    private func part(_ index: Int) -> some View {
        let (title, text) = Self.parts[index], isDone = index < done, isOpen = opened == index
        return Button {
            onTouch()
            withAnimation(reduceMotion ? nil : .answer) { opened = isOpen ? nil : index }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 12) {
                    Image(systemName: isDone ? "checkmark.circle.fill" : "circle.dotted")
                        .foregroundStyle(isDone ? Theme.Colors.focusAccent : Theme.Colors.textTertiary)
                        .contentTransition(.symbolEffect(.replace)).frame(width: 20)
                        // Un visto bueno dentro de un botón se lee «seleccionado», aunque la parte esté cerrada.
                        .accessibilityHidden(true)
                    Text(title).font(.subheadline.weight(.medium)).foregroundStyle(isDone ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0)).opacity(isDone ? 1 : 0)
                        .accessibilityHidden(true)
                }
                if isOpen {
                    Text(text).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 32).padding(.trailing, 12)
                        .transition(.page())
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOpen ? .isSelected : [])
        .accessibilityIdentifier("scene.part")
    }

    private func play() async {
        guard isActive, done < Self.parts.count else { return }
        guard !reduceMotion else { return (isHere, lines, done, opened) = (true, Self.ask.count, Self.parts.count, 0) }
        (isHere, lines, done, opened) = (true, 0, 0, nil)
        for line in 1...Self.ask.count {
            try? await Task.sleep(for: .milliseconds(line == 1 ? 450 : 330))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.35)) { lines = line }
        }
        for part in 1...Self.parts.count {
            try? await Task.sleep(for: .milliseconds(part == 1 ? 900 : 620))
            guard !Task.isCancelled else { return }
            withAnimation(.answer) { done = part }
        }
        try? await Task.sleep(for: .milliseconds(380))
        guard !Task.isCancelled else { return }
        withAnimation(.answer) { opened = 0 }
    }
}

// MARK: - Cuánto falta

/// Una semana y lo que viene hoy, con las piezas de verdad. Cada toque adelanta la hora: falta, empieza, queda.
private struct CountdownScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var moment = 0
    @State private var isTouched = false
    @State private var chosen = 0
    @Namespace private var week
    /// Minutos desde que empieza.
    private static let moments: [Double] = [-25, -10, 5, 30, 50]
    private static let loads = [2, 3, 1, 0, 2]
    private static let today = Calendar.current.startOfDay(for: Date())
    private static let days = (0..<5).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    private static let event: FocusEvent = {
        let start = Calendar.current.date(bySettingHour: 11, minute: 0, second: 0, of: today) ?? today
        return FocusEvent(title: "Reunión con Ana", startTime: start, endTime: start.addingTimeInterval(3600), section: .reunion)
    }()

    private var countdown: EventCountdown { EventCountdown(Self.event, now: Self.event.startTime.addingTimeInterval(Self.moments[moment] * 60)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 2) {
                ForEach(Array(Self.days.enumerated()), id: \.offset) { index, date in
                    DayPill(date: date, isToday: Calendar.current.isDateInToday(date), isSelected: index == chosen, eventsCount: Self.loads[index], space: week) {
                        isTouched = true
                        onTouch()
                        withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.84)) { chosen = index }
                    }
                    .accessibilityIdentifier("scene.day")
                }
            }
            .arrives(isHere, reduceMotion: reduceMotion)
            card.arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .onChange(of: isActive, initial: true) { _, active in if active { isHere = true } }
        .task(id: isActive) {
            guard isActive, !isTouched else { return }
            // El tiempo pasa solo hasta que empieza; desde ahí es de quien toca.
            for _ in 0..<2 {
                try? await Task.sleep(for: .seconds(1.3))
                guard !Task.isCancelled, !isTouched else { return }
                advance()
            }
        }
    }

    private var card: some View {
        Button {
            isTouched = true
            onTouch()
            if chosen != 0 { withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.84)) { chosen = 0 } } else { advance() }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                if chosen == 0 {
                    Group {
                        HStack(alignment: .firstTextBaseline) {
                            Text(countdown.progress == nil ? "Lo próximo" : "Ahora").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                                .id(countdown.progress == nil).transition(.page())
                            Spacer(minLength: 8)
                            ActivityArtView(art: Self.event.art, tint: Self.event.artColor, size: 24)
                        }
                        Text(FocusSession.clock(Self.event.startTime)).font(.largeTitle.weight(.semibold)).tracking(-0.8).monospacedDigit().foregroundStyle(Theme.Colors.focusAccent)
                        Text(Self.event.title).font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        EventCountdownView(countdown: countdown)
                    }
                    .transition(.page())
                } else {
                    let count = Self.loads[chosen]
                    VStack(alignment: .leading, spacing: 6) {
                        Text(DateFormatters.capitalizeFirst(Self.days[chosen].formatted(.dateTime.weekday(.wide)))).font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        Text(count == 0 ? "Un día libre" : count == 1 ? "1 actividad" : "\(count) actividades").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .id(chosen).transition(.page())
                }
            }
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
            .padding(18)
            .focusHighlight()
            .contentShape(Rectangle())
        }
        .buttonStyle(.focusPress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Adelanta la hora")
        .accessibilityIdentifier("scene.countdown")
    }

    private func advance() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.5)) { moment = (moment + 1) % Self.moments.count }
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
    /// Hasta quedar en la puerta.
    private static let stops: [(CGFloat, CGFloat)] = [(0.08, 0.435), (0.31, 0.415), (0.35, 0.86), (0.61, 0.835), (0.62, 0.74)]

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
                MapStreets().stroke(Theme.Colors.textTertiary.opacity(0.28), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                MapRoute(stops: Self.stops).trim(from: 0, to: way).stroke(Theme.Colors.focusAccent.opacity(0.55), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                Circle().fill(Theme.Colors.focusAccent.opacity(arrived ? 0.22 : 0.1))
                    .overlay(Circle().strokeBorder(Theme.Colors.focusAccent.opacity(arrived ? 0.8 : 0.4), lineWidth: 1.5))
                    .frame(width: 112, height: 112)
                    .scaleEffect(arrived && !reduceMotion ? 1.06 : 1)
                    .position(home)
                Image(systemName: "house.fill").font(.system(size: 26, weight: .medium)).foregroundStyle(Theme.Colors.focusAccent).position(home)
                Circle().fill(Theme.Colors.actionFill).overlay(Circle().strokeBorder(.white, lineWidth: 3)).frame(width: 20, height: 20)
                    .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
                    .modifier(AlongTheRoute(way: way, stops: Self.stops, size: size))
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
}

// MARK: - Cómo llegar

/// Se toca el lugar de una actividad y el camino se dibuja, con la app que se elija.
private struct RouteScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var app = RouteApp.waze
    /// Cuánto del camino está dibujado.
    @State private var way: CGFloat = 0
    /// El lugar se hunde apenas, como cuando se toca.
    @State private var pressed = false
    @State private var turn = 0

    private static let apps: [RouteApp] = [.waze, .google, .uber]
    private static let event = FocusEvent(title: "Dentista", startTime: Calendar.current.startOfDay(for: Date()).addingTimeInterval(16 * 3600), section: .personal, location: "Clínica del Parque")
    private static let stops: [(CGFloat, CGFloat)] = [(0.12, 0.905), (0.345, 0.888), (0.315, 0.418), (0.8, 0.375)]

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ActivityArtView(art: Self.event.art, tint: Self.event.artColor, size: 24)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(Self.event.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                            Spacer(minLength: 8)
                            HourText(Self.event.startTime, half: .caption2.weight(.medium)).font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                        }
                        (Text("\(Image(systemName: "mappin")) Clínica del Parque ") + Text(Image(systemName: "arrow.up.right")).font(.caption2.weight(.semibold)))
                            .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Theme.Colors.focusAccent.opacity(pressed ? 0.16 : 0), in: Capsule())
                            .scaleEffect(pressed && !reduceMotion ? 0.95 : 1)
                            .padding(.leading, -7)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 16).padding(.vertical, 12)
                map.frame(height: 118).clipped()
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Dentista en Clínica del Parque")
            .accessibilityValue(way == 1 ? "El camino, en \(app.name)" : "Sin abrir")
            .accessibilityIdentifier("scene.routes.map")
            HStack(spacing: 8) {
                ForEach(Self.apps) { one in
                    SceneChoice(name: one.name, isOn: app == one) {
                        onTouch()
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { app = one }
                        turn += 1
                    }
                    .accessibilityIdentifier("scene.routes")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) { await go() }
    }

    private func go() async {
        guard isActive else { return }
        let isFirst = !isHere
        isHere = true
        guard !reduceMotion else { way = 1; return }
        if way > 0 { withAnimation(.easeOut(duration: 0.25)) { way = 0 } }
        try? await Task.sleep(for: .seconds(isFirst ? 1 : 0.25))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.16)) { pressed = true }
        try? await Task.sleep(for: .seconds(0.2))
        guard !Task.isCancelled else { pressed = false; return }
        withAnimation(.easeOut(duration: 0.3)) { pressed = false }
        withAnimation(.easeInOut(duration: 1.15)) { way = 1 }
    }

    private var map: some View {
        GeometryReader { frame in
            let size = frame.size, place = CGPoint(x: size.width * Self.stops[3].0, y: size.height * Self.stops[3].1)
            ZStack {
                MapStreets().stroke(Theme.Colors.textTertiary.opacity(0.24), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                MapRoute(stops: Self.stops).trim(from: 0, to: way).stroke(Theme.Colors.focusAccent.opacity(0.75), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                Image(systemName: "mappin.circle.fill").font(.system(size: 24)).foregroundStyle(.white, Theme.Colors.actionFill)
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                    .scaleEffect(way == 1 || reduceMotion ? 1 : 0.8)
                    .position(place)
                Circle().fill(Theme.Colors.actionFill).overlay(Circle().strokeBorder(.white, lineWidth: 3)).frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
                    .position(MapRoute.point(at: 0, of: Self.stops, in: size))
                TurningText(app.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Theme.Colors.surface, in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(12)
            }
        }
    }
}

// MARK: - Un encargo que se arma tocando

/// La frase de verdad, que se completa sola con cada respuesta. Tocar otra la cambia, y nada se encarga.
private struct TappedErrandScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var maker = ErrandMaker(.gift, known: .init())
    @State private var isHere = false
    /// Sin que nadie toque, se contesta sola.
    @State private var turn = 0

    private static let choices = ["who": ["Mi mamá", "Mi pareja"], "likes": ["El café", "Leer"], "budget": [ErrandMaker.amounts([1], region: "CL")[0].label, ErrandMaker.amounts([2], region: "CL")[0].label],
                                  "when": ["Para este mes", "Sin apuro"]]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SentenceView(maker: maker, tag: "scene", font: .headline) { id in
                touched()
                withAnimation(reduceMotion ? nil : .answer) { maker.open(id) }
            }
            HStack(spacing: 8) {
                if let question = maker.question {
                    ForEach(Self.choices[question.id] ?? [], id: \.self) { label in
                        SceneChoice(name: label, isOn: false) {
                            touched()
                            answer(label)
                        }
                        .accessibilityIdentifier("scene.choice")
                    }
                } else {
                    HStack(spacing: 8) {
                        FocusOrbits(size: 18, spread: 62)
                        Text("Con esto me basta").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .accessibilityElement(children: .combine).accessibilityIdentifier("scene.ready")
                }
            }
            .id(maker.question?.id ?? "")
            .transition(.opacity)
        }
        // El alto de la frase entera: lo de abajo baja con ella, como en la hoja, y la tarjeta no cambia de tamaño.
        .frame(maxWidth: .infinity, minHeight: 182, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .padding(18)
        .background(Theme.Colors.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .focusHighlight()
        .arrives(isHere, reduceMotion: reduceMotion)
        .frame(maxWidth: 320)
        .task(id: isActive ? turn : -1) { await play() }
    }

    private func touched() {
        onTouch()
        turn += 1
    }

    private func answer(_ label: String) {
        guard let question = maker.question, let choice = question.choices.first(where: { $0.label == label }) else { return }
        withAnimation(reduceMotion ? nil : .answer) {
            maker.take(choice)
            if question.takesMany { maker.next() }
        }
    }

    private func play() async {
        guard isActive else { return }
        isHere = true
        guard turn == 0 else { return }
        if reduceMotion {
            for _ in 0..<4 { if let id = maker.question?.id, let label = Self.choices[id]?.first { answer(label) } }
            return
        }
        try? await Task.sleep(for: .seconds(1.1))
        while !Task.isCancelled, let id = maker.question?.id, let label = Self.choices[id]?.first {
            answer(label)
            try? await Task.sleep(for: .seconds(1.25))
        }
    }
}

// MARK: - Waze, directo al lugar

/// Dos lugares con el mismo nombre: se toca cuál, y el camino va directo hacia él.
private struct WazeScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var next = 0
    @State private var chosen: Int?
    /// Cuánto del camino está dibujado.
    @State private var way: CGFloat = 0
    @State private var turn = 0

    private static let name = "Café Central"
    private static let places: [(street: String, away: Double, stops: [(CGFloat, CGFloat)])] = [
        ("Av. Brasil 240", 800, [(0.12, 0.919), (0.352, 0.898), (0.311, 0.416), (0.58, 0.393)]),
        ("Av. Argentina 51", 3_100, [(0.12, 0.919), (0.908, 0.847), (0.884, 0.57)]),
    ]

    var body: some View {
        VStack(spacing: 0) {
            map.frame(height: 124).clipped()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Mapa")
                .accessibilityValue(chosen.map { "El camino a \(Self.places[$0].street), en Waze" } ?? "¿A cuál vas?")
                .accessibilityIdentifier("scene.waze.map")
            ForEach(Self.places.indices, id: \.self) { index in
                row(index)
            }
        }
        .background(Theme.Colors.surface.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .focusHighlight()
        .arrives(isHere, reduceMotion: reduceMotion)
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) { await go() }
    }

    private func row(_ index: Int) -> some View {
        let place = Self.places[index], isOn = chosen == index
        return Button {
            onTouch()
            next = index
            turn += 1
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(Self.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    Text(place.street).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                }
                Spacer(minLength: 8)
                Text(PlaceFinder.Found.away(place.away)).font(.footnote.weight(.medium).monospacedDigit()).foregroundStyle(isOn ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(Theme.Colors.focusAccent.opacity(isOn ? 0.1 : 0))
            .overlay(alignment: .top) { Rectangle().fill(Theme.Colors.border.opacity(0.7)).frame(height: 0.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.focusPress)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("scene.waze")
    }

    private func go() async {
        guard isActive else { return }
        let isFirst = !isHere
        isHere = true
        guard !reduceMotion else { (chosen, way) = (next, 1); return }
        if isFirst { try? await Task.sleep(for: .seconds(1.6)) } else if way > 0, chosen != next {
            withAnimation(.easeOut(duration: 0.2)) { way = 0 }
            try? await Task.sleep(for: .seconds(0.22))
        }
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.25)) { chosen = next }
        withAnimation(.easeInOut(duration: 1.1)) { way = 1 }
    }

    private var map: some View {
        GeometryReader { frame in
            ZStack {
                MapStreets().stroke(Theme.Colors.textTertiary.opacity(0.24), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                if let chosen {
                    MapRoute(stops: Self.places[chosen].stops).trim(from: 0, to: way).stroke(Theme.Colors.focusAccent.opacity(0.75), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                }
                ForEach(Self.places.indices, id: \.self) { index in
                    Image(systemName: "mappin.circle.fill").font(.system(size: 24))
                        .foregroundStyle(.white, chosen == index ? Theme.Colors.actionFill : Theme.Colors.textTertiary)
                        .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                        .scaleEffect(chosen == index ? 1.05 : 0.85)
                        .position(MapRoute.point(at: 1, of: Self.places[index].stops, in: frame.size))
                }
                Circle().fill(Theme.Colors.actionFill).overlay(Circle().strokeBorder(.white, lineWidth: 3)).frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
                    .position(MapRoute.point(at: 0, of: Self.places[0].stops, in: frame.size))
                TurningText(chosen == nil ? "¿A cuál vas?" : "Waze").font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Theme.Colors.surface, in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(12)
            }
        }
    }
}

// MARK: - Los avisos, con su color

/// Dos avisos como llegan de verdad. El de abajo se marca con su botón y se va; vuelve otro. Los colores son para mirar: el de la
/// persona se elige en Ajustes.
private struct AlertsScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var palette = FocusPalette.saved
    @State private var minutes = 10
    @State private var turn = 0
    @State private var isDone = false
    private static let hour = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()
    private static let alerts = [(title: "Regar las plantas", when: "Ahora · "), (title: "Pagar la luz", when: "Vence ahora · "), (title: "Llamar a Ana", when: "Ahora · ")]

    private static func symbol(_ title: String) -> String { ActivityArt.of(title, kind: EventSection.personal.rawValue).symbol }

    var body: some View {
        let alert = Self.alerts[turn % Self.alerts.count]
        VStack(spacing: 12) {
            card {
                AlertCardView(title: "Dentista", detail: "Hoy, " + DayActivityText.clock(Self.hour.addingTimeInterval(600)), symbol: Self.symbol("Dentista")) {
                    TurningText("En \(minutes) min").font(.headline).modifier(AlertCardTint()).monospacedDigit().lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .arrives(isHere, reduceMotion: reduceMotion)
            ZStack {
                card {
                    AlertCardView(title: alert.title, detail: alert.when + DayActivityText.hands(Self.hour), symbol: Self.symbol(alert.title)) {
                        Button(action: mark) { AlertCardPill(text: DoneWord.of(alert.title), isOn: isDone) }
                            .buttonStyle(.focusPress)
                            .fixedSize()
                            .accessibilityIdentifier("scene.alerts.done")
                    }
                }
                .id(turn)
                .transition(.asymmetric(insertion: .page(from: .offset(y: 30)), removal: .move(edge: .trailing).combined(with: .opacity)))
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
            HStack(spacing: 2) {
                ForEach(FocusPalette.allCases) { color in
                    let isOn = palette == color
                    Button {
                        onTouch()
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { palette = color }
                    } label: {
                        Circle().fill(color.cardAccent).frame(width: 18, height: 18)
                            .padding(4)
                            .overlay { Circle().strokeBorder(color.cardAccent, lineWidth: 1.5).opacity(isOn ? 1 : 0) }
                            .frame(width: 38, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(color.name)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("scene.alerts.color")
                }
            }
            .padding(.top, 6)
            .arrives(isHere, 2, reduceMotion: reduceMotion)
        }
        .environment(\.cardPalette, palette)
        .frame(maxWidth: 312)
        .task(id: isActive) {
            guard isActive else { return }
            isHere = true
            while minutes > 7 {
                try? await Task.sleep(for: .seconds(2.2))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { minutes -= 1 }
            }
        }
        .task(id: isDone) {
            guard isDone else { return }
            try? await Task.sleep(for: .seconds(1.1))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.86)) { (turn, isDone) = (turn + 1, false) }
        }
    }

    private func mark() {
        onTouch()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { isDone = true }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        content().modifier(AlertCardSurface())
    }
}

// MARK: - Tus otras apps

/// Se pide escribiendo y llega la página de esa app, con sus pasos de a uno. Cada app se toca.
private struct AppsScene: View {
    private enum App: String, CaseIterable {
        case spotify = "Spotify", health = "Salud", waze = "Waze"

        var ask: String { self == .waze ? "¿Cómo uso lo de Waze?" : "Conecta \(rawValue)" }
        var page: SettingsPage { self == .spotify ? .music : self == .health ? .health : .routes }
        var promise: String {
            switch self {
            case .spotify: return "Tu lista se abre sola"
            case .health: return "Un día más liviano"
            case .waze: return "El camino, con un toque"
            }
        }
        var steps: [String] {
            switch self {
            case .spotify: return ["Copia el enlace de tu lista", "Pégalo en Focus", "Empieza una sesión de foco"]
            case .health: return ["Toca «Conectar con Salud»", "Duerme con tu reloj", "Si dormiste poco, aliviano tu día"]
            case .waze: return ["Ponle un lugar a tu actividad", "Toca ese lugar", "Se abre Waze con el destino"]
            }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    /// Lo que se escribió, y la página que ya llegó.
    @State private var asked: App?
    @State private var opened = App.spotify
    /// Cuántos pasos se ven.
    @State private var steps = 0
    @State private var turn = 0

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .trailing) {
                if let asked {
                    Text(asked.ask)
                        .font(.subheadline.weight(.medium)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.horizontal, 16).frame(height: 42)
                        .background(Theme.Colors.actionGradient, in: Capsule())
                        .id(asked).transition(.page())
                }
            }
            .frame(maxWidth: .infinity, minHeight: 42, maxHeight: 42, alignment: .trailing)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Turning(opened) { Image(systemName: opened.page.symbol).font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent) }
                        .frame(width: 34, height: 34).background(Theme.Colors.focusAccentSoft, in: Circle())
                    TurningText(opened.promise).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                Rectangle().fill(Theme.Colors.border.opacity(0.6)).frame(height: 0.5)
                ForEach(Array(opened.steps.enumerated()), id: \.offset) { index, step in
                    HStack(spacing: 14) {
                        Text("\(index + 1)").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.Colors.focusAccent).frame(width: 12)
                        Text(step).font(.footnote).foregroundStyle(Theme.Colors.textPrimary)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 32)
                    .opacity(steps > index ? 1 : 0)
                    .offset(x: steps > index || reduceMotion ? 0 : -10)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, 16).padding(.bottom, 6)
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(opened.rawValue): \(opened.promise)")
            .accessibilityValue(steps == opened.steps.count ? opened.steps.joined(separator: ". ") : "")
            .accessibilityIdentifier("scene.apps.card")
            HStack(spacing: 8) {
                ForEach(App.allCases, id: \.self) { app in
                    SceneChoice(name: app.rawValue, isOn: (asked ?? opened) == app) {
                        onTouch()
                        guard asked != app else { return }
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { asked = app }
                        turn += 1
                    }
                    .accessibilityIdentifier("scene.apps")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) { await go() }
    }

    private func go() async {
        guard isActive else { return }
        isHere = true
        guard !reduceMotion else {
            (opened, asked, steps) = (asked ?? opened, asked ?? opened, 3)
            return
        }
        if asked == nil {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { asked = opened }
        }
        guard let asked, steps < 3 || opened != asked else { return }
        try? await Task.sleep(for: .seconds(0.5))
        guard !Task.isCancelled else { return }
        if opened != asked {
            withAnimation(.easeOut(duration: 0.18)) { steps = 0 }
            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { opened = asked }
        }
        for step in (steps + 1)...3 {
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.45, bounce: 0.15)) { steps = step }
        }
    }
}

// MARK: - Dormir poco

/// La noche se cuenta sola. Si fue corta, lo que puede esperar pasa a mañana y queda lo importante; con una noche como las suyas no se
/// mueve nada. Decide lo mismo que decide Focus de verdad (`RestedDay`). Cada noche se toca.
private struct RestScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var shown = 0
    /// La línea ya llegó a lo que durmió.
    @State private var isCounted = false
    /// Lo que puede esperar ya pasó a mañana.
    @State private var isLighter = false
    @State private var turn = 0

    private static let usual = 7.5
    private static let nights: [(name: String, hours: Double)] = [("5 horas", 5), ("6 horas", 6), ("7 y media", usual)]
    private static let tasks: [(title: String, waits: Bool)] = [("Escribir el informe", false), ("Ordenar el escritorio", true), ("Comprar pan", true)]

    private var hours: Double { Self.nights[shown].hours }
    private var isShort: Bool { RestedDay(slept: hours, usual: Self.usual).isShort }

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "moon.zzz").font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                        TurningText("Dormiste \(RestedDay.said(hours))").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    }
                    GeometryReader { space in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.Colors.border.opacity(0.55))
                            Capsule().fill(Theme.Colors.focusAccent.opacity(0.8)).frame(width: isCounted ? space.size.width * hours / Self.usual : 6)
                        }
                    }
                    .frame(height: 6)
                }
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
                Rectangle().fill(Theme.Colors.border.opacity(0.6)).frame(height: 0.5).padding(.horizontal, 16)
                ForEach(Array(Self.tasks.enumerated()), id: \.offset) { index, task in
                    row(task.title, goes: isLighter && task.waits)
                        .animation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.2).delay(Double(index) * 0.09), value: isLighter)
                }
            }
            .padding(.bottom, 6)
            .lineLimit(1).minimumScaleFactor(0.8)
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Dormiste \(RestedDay.said(hours))")
            .accessibilityValue(!isCounted ? "Contando" : isLighter ? "Dos tareas pasan a mañana" : "Tu día queda igual")
            .accessibilityIdentifier("scene.rest.card")
            HStack(spacing: 8) {
                ForEach(Array(Self.nights.enumerated()), id: \.offset) { index, night in
                    SceneChoice(name: night.name, isOn: shown == index) {
                        onTouch()
                        guard shown != index else { return }
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { shown = index; isCounted = false; isLighter = false }
                        turn += 1
                    }
                    .accessibilityIdentifier("scene.rest")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) { await go() }
    }

    private func row(_ title: String, goes: Bool) -> some View {
        HStack(spacing: 12) {
            Circle().strokeBorder(Theme.Colors.textTertiary, lineWidth: 1.2).frame(width: 16, height: 16)
            Text(title).font(.subheadline).foregroundStyle(goes ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
            Spacer(minLength: 8)
            ZStack(alignment: .trailing) {
                Text("Hoy").foregroundStyle(Theme.Colors.textTertiary).opacity(goes ? 0 : 1).offset(x: goes && !reduceMotion ? -14 : 0)
                Text("Mañana").fontWeight(.semibold).foregroundStyle(Theme.Colors.focusAccent).opacity(goes ? 1 : 0).offset(x: goes || reduceMotion ? 0 : 14)
            }
            .font(.footnote)
        }
        .padding(.horizontal, 16)
        .frame(height: 40)
    }

    private func go() async {
        guard isActive else { return }
        let isFirst = !isHere
        isHere = true
        guard !reduceMotion else { isCounted = true; isLighter = isShort; return }
        if !isCounted {
            try? await Task.sleep(for: .seconds(isFirst ? 1 : 0.3))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.9, dampingFraction: 0.9)) { isCounted = true }
        }
        guard isShort, !isLighter else { return }
        try? await Task.sleep(for: .seconds(0.9))
        guard !Task.isCancelled else { return }
        isLighter = true
    }
}

// MARK: - Pruebas y entregas

/// El enlace se pega una vez y lo que trae cae en la agenda, de a uno. Cada calendario trae lo suyo.
private struct SchoolScene: View {
    private struct Item: Identifiable {
        let day: String, title: String, detail: String
        var isDelivery = false
        var id: String { day + title }
    }
    private enum Source: String, CaseIterable {
        case canvas = "Canvas", moodle = "Moodle", google = "Google"

        var items: [Item] {
            switch self {
            case .canvas: return [Item(day: "Lun", title: "Ensayo 2", detail: "Historia, se entrega", isDelivery: true), Item(day: "Mié", title: "Control 3", detail: "Química"),
                                  Item(day: "Vie", title: "Informe", detail: "Biología, se entrega", isDelivery: true)]
            case .moodle: return [Item(day: "Mar", title: "Cuestionario 1", detail: "Estadística"), Item(day: "Jue", title: "Tarea 4", detail: "Dibujo, se entrega", isDelivery: true),
                                  Item(day: "Vie", title: "Certamen 1", detail: "Física")]
            case .google: return [Item(day: "Lun", title: "Reunión de equipo", detail: "A las 9:00"), Item(day: "Mié", title: "Clase de yoga", detail: "A las 19:00"),
                                  Item(day: "Sáb", title: "Almuerzo con Ana", detail: "A las 13:30")]
            }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var source = Source.canvas
    @State private var pressed = false
    /// Cuántas de las tres ya cayeron.
    @State private var landed = 0
    @State private var turn = 0

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "link").font(.footnote.weight(.medium))
                    TurningText("Calendario de \(source.rawValue)").font(.footnote.weight(.medium))
                    Spacer(minLength: 8)
                    Text("Pegar").font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Theme.Colors.focusAccent.opacity(pressed ? 0.26 : 0.12), in: Capsule())
                        .scaleEffect(pressed && !reduceMotion ? 0.93 : 1)
                }
                .foregroundStyle(Theme.Colors.textSecondary)
                .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 10)
                ForEach(Array(source.items.enumerated()), id: \.element.id) { index, item in
                    row(item)
                        .opacity(index < landed ? 1 : 0)
                        .offset(y: index < landed || reduceMotion ? 0 : -16)
                        .scaleEffect(index < landed || reduceMotion ? 1 : 0.96, anchor: .top)
                }
            }
            .padding(.bottom, 8)
            .lineLimit(1).minimumScaleFactor(0.8)
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Calendario de \(source.rawValue)")
            .accessibilityValue(landed == 0 ? "Sin pegar" : source.items.map { "\($0.day), \($0.title)" }.joined(separator: ". "))
            .accessibilityIdentifier("scene.school.card")
            HStack(spacing: 8) {
                ForEach(Source.allCases, id: \.self) { one in
                    SceneChoice(name: one.rawValue, isOn: source == one) {
                        onTouch()
                        landed = 0
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { source = one }
                        turn += 1
                    }
                    .accessibilityIdentifier("scene.school")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) { await go() }
    }

    private func row(_ item: Item) -> some View {
        HStack(spacing: 12) {
            Text(item.day).font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent).frame(width: 30, alignment: .leading)
            RoundedRectangle(cornerRadius: 1.5).fill(Theme.Colors.focusAccent.opacity(0.35)).frame(width: 3, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text(item.detail).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
            Spacer(minLength: 0)
            Image(systemName: item.isDelivery ? "tray.and.arrow.up" : "bell").font(.caption.weight(.light)).foregroundStyle(Theme.Colors.textTertiary)
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
    }

    private func go() async {
        guard isActive else { return }
        let isFirst = !isHere
        isHere = true
        guard !reduceMotion else { landed = 3; return }
        // Volver a la página no lo vacía: ya cayó todo.
        guard landed == 0 else { return landed = 3 }
        try? await Task.sleep(for: .seconds(isFirst ? 1 : 0.25))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.16)) { pressed = true }
        try? await Task.sleep(for: .seconds(0.2))
        guard !Task.isCancelled else { pressed = false; return }
        withAnimation(.easeOut(duration: 0.3)) { pressed = false }
        for count in 1...3 {
            withAnimation(.spring(duration: 0.5, bounce: 0.24)) { landed = count }
            try? await Task.sleep(for: .seconds(0.16))
            guard !Task.isCancelled else { return }
        }
    }
}

// MARK: - Tu música

/// Empieza la sesión y la lista suena en su app. Cada app se toca.
private struct MusicScene: View {
    private enum Place: String, CaseIterable {
        case spotify = "Spotify", apple = "Apple Music", youtube = "YouTube"
        var list: String { self == .youtube ? "Lista de YouTube Music" : "Lista de \(rawValue)" }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var place = Place.spotify
    /// Desde cuándo suena.
    @State private var since: Date?
    @State private var isOpen = false
    @State private var turn = 0
    private static let beats: [(speed: Double, phase: Double)] = [(4.1, 0), (5.3, 1.1), (3.7, 2.3), (4.7, 0.6), (3.3, 1.7)]

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: since == nil || !isActive)) { timeline in
                    let seconds = max(since.map { timeline.date.timeIntervalSince($0) } ?? 0, 0)
                    HStack(spacing: 16) {
                        ZStack {
                            SessionRing(parts: FocusSession.split(45, rests: false), fractions: [min(seconds / 45, 1)], size: 74, width: 6)
                            Text("45").font(.title2.weight(.light)).monospacedDigit().foregroundStyle(Theme.Colors.textPrimary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Escribir el informe").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                            Text("45 minutos").font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    Rectangle().fill(Theme.Colors.border.opacity(0.6)).frame(height: 0.5).padding(.horizontal, 16)
                    HStack(spacing: 12) {
                        Image(systemName: "music.note").font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                            .frame(width: 34, height: 34).background(Theme.Colors.focusAccentSoft, in: Circle())
                        TurningText(place.list).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                        Spacer(minLength: 8)
                        HStack(spacing: 3) {
                            ForEach(0..<Self.beats.count, id: \.self) { bar in
                                Capsule().fill(Theme.Colors.focusAccent.opacity(0.8)).frame(width: 3, height: height(bar, seconds))
                            }
                        }
                        .frame(height: 22)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .opacity(isOpen ? 1 : 0)
                    .offset(y: isOpen || reduceMotion ? 0 : 14)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sesión de foco de 45 minutos")
            .accessibilityValue(isOpen ? "Se abrió tu l\(place.list.dropFirst())" : "Sin música")
            .accessibilityIdentifier("scene.music.card")
            HStack(spacing: 8) {
                ForEach(Place.allCases, id: \.self) { one in
                    SceneChoice(name: one.rawValue, isOn: place == one) {
                        onTouch()
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { isOpen = false }
                        place = one
                        turn += 1
                    }
                    .accessibilityIdentifier("scene.music")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) { await go() }
    }

    /// Cada barra a su ritmo. Quietas con Reducir movimiento, a media altura.
    private func height(_ bar: Int, _ seconds: TimeInterval) -> CGFloat {
        guard !reduceMotion else { return [9, 15, 20, 13, 8][bar] }
        let beat = Self.beats[bar], rise = min(max(seconds - 0.4, 0) / 0.5, 1)
        return 4 + 16 * rise * abs(sin(seconds * beat.speed + beat.phase))
    }

    private func go() async {
        guard isActive else { return }
        let isFirst = !isHere
        isHere = true
        guard !reduceMotion else { isOpen = true; return }
        try? await Task.sleep(for: .seconds(isFirst ? 1 : 0.25))
        guard !Task.isCancelled else { return }
        if since == nil { since = Date() }
        withAnimation(.spring(duration: 0.5, bounce: 0.2)) { isOpen = true }
    }
}

// MARK: - Llamar y escribir

/// Con alguien: el teléfono suena, o el mensaje queda escrito. Cada forma se toca.
private struct ReachScene: View {
    private enum Way: String, CaseIterable {
        case call = "Llamar", late = "Avisar", greet = "Saludar"

        var title: String {
            switch self {
            case .call: return "Llamar a Ana"
            case .late: return "Almuerzo con Ana"
            case .greet: return "Hoy es el cumpleaños de Ana"
            }
        }
        var symbol: String {
            switch self {
            case .call: return "phone"
            case .late: return "message"
            case .greet: return "gift"
            }
        }
        var text: String? {
            switch self {
            case .call: return nil
            case .late: return "Voy con un poco de retraso: llego como a las 10:25."
            case .greet: return "¡Feliz cumpleaños, Ana! Que lo pases muy bien hoy. Un abrazo grande."
            }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var way = Way.call
    @State private var pressed = false
    /// La llamada suena, o el mensaje ya está escrito.
    @State private var isOpen = false
    @State private var turn = 0

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: way.symbol).contentTransition(.opacity)
                        .font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                        .frame(width: 34, height: 34).background(Theme.Colors.focusAccentSoft, in: Circle())
                        .scaleEffect(pressed && !reduceMotion ? 0.9 : 1)
                    TurningText(way.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    Spacer(minLength: 0)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 16).padding(.top, 14)
                ZStack {
                    if let text = way.text { bubble(text) } else { call }
                }
                .frame(maxWidth: .infinity).frame(height: 116)
            }
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(way.title)
            .accessibilityValue(way.text.map { isOpen ? "Mensaje listo: \($0)" : "Sin escribir" } ?? (isOpen ? "Llamando" : "Sin llamar"))
            .accessibilityIdentifier("scene.reach.card")
            HStack(spacing: 8) {
                ForEach(Way.allCases, id: \.self) { one in
                    SceneChoice(name: one.rawValue, isOn: way == one) {
                        onTouch()
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { (isOpen, way) = (false, one) }
                        turn += 1
                    }
                    .accessibilityIdentifier("scene.reach")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) { await go() }
    }

    private func go() async {
        guard isActive else { return }
        let isFirst = !isHere
        isHere = true
        guard !reduceMotion else { isOpen = true; return }
        if isOpen { withAnimation(.easeOut(duration: 0.2)) { isOpen = false } }
        try? await Task.sleep(for: .seconds(isFirst ? 1 : 0.3))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.14)) { pressed = true }
        try? await Task.sleep(for: .seconds(0.18))
        guard !Task.isCancelled else { pressed = false; return }
        withAnimation(.easeOut(duration: 0.3)) { pressed = false }
        withAnimation(.spring(duration: 0.45, bounce: 0.18)) { isOpen = true }
    }

    /// Tres ondas salen de su inicial, una detrás de otra.
    private var call: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { ring in
                Circle().strokeBorder(Theme.Colors.focusAccent.opacity(0.32 - Double(ring) * 0.09), lineWidth: 1.5)
                    .frame(width: 58 + CGFloat(ring) * 22, height: 58 + CGFloat(ring) * 22)
                    .scaleEffect(isOpen ? 1 : 0.5).opacity(isOpen ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.55).delay(isOpen ? Double(ring) * 0.13 : 0), value: isOpen)
            }
            Text("A").font(.title3.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 46, height: 46).background(Theme.Colors.actionFill, in: Circle())
        }
    }

    private func bubble(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.white).multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 13).padding(.vertical, 10)
            .background(Theme.Colors.actionFill, in: UnevenRoundedRectangle(topLeadingRadius: 17, bottomLeadingRadius: 17, bottomTrailingRadius: 5, topTrailingRadius: 17, style: .continuous))
            .padding(.leading, 46)
            .scaleEffect(isOpen ? 1 : 0.86, anchor: .bottomTrailing).opacity(isOpen ? 1 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .padding(.horizontal, 16)
            .minimumScaleFactor(0.8)
            .transition(.identity)
    }
}

/// Las calles de los alrededores.
struct MapStreets: Shape {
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

/// Por dónde viene, de esquina en esquina.
struct MapRoute: Shape {
    let stops: [(CGFloat, CGFloat)]

    func path(in box: CGRect) -> Path {
        var path = Path()
        for (index, stop) in stops.enumerated() {
            let point = CGPoint(x: box.minX + box.width * stop.0, y: box.minY + box.height * stop.1)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }

    static func point(at way: CGFloat, of stops: [(CGFloat, CGFloat)], in size: CGSize) -> CGPoint {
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
struct AlongTheRoute: ViewModifier, Animatable {
    var way: CGFloat
    let stops: [(CGFloat, CGFloat)], size: CGSize
    var animatableData: CGFloat {
        get { way }
        set { way = newValue }
    }
    func body(content: Content) -> some View { content.position(MapRoute.point(at: way, of: stops, in: size)) }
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
                    TurningText(label).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(2, reservesSpace: true)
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
            .transition(.page(from: reduceMotion ? .identity : .offset(y: 12)))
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
                    TurningText(chosen != nil ? "Te dejo el enlace" : stage == .done ? "Encontré tres" : "Busco y reviso cada página")
                        .font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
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
        ("bell.badge", "A las \(exampleClock(19)) tienes dentista. ¿Te aviso 30 minutos antes?"),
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
            .transition(.page(from: reduceMotion ? .identity : .offset(y: -70)))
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
                Text("El jueves a las \(exampleClock(16)) tienes libre. ¿Te agendo renovar el pasaporte?")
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

// MARK: - Lo que averigua antes de escribir

/// La lupa pasa por tres páginas, se queda con la que sirve y de ahí sale el mensaje. Al tocarla busca otro.
private struct ResearchScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var turn = 0
    @State private var shown = 0
    /// La página que está mirando.
    @State private var spot = 0
    @State private var isLooking = false
    @State private var found = false
    private static let finds = [
        (text: "La feria del libro cierra hoy a las \(exampleClock(21)) y tienes la tarde libre.", source: "La feria", page: 2),
        (text: "Mañana cortan calles por la maratón. ¿Te aviso antes para llegar a tu reunión?", source: "La maratón", page: 0),
        (text: "Ya puedes hacer el check-in de tu vuelo del viernes.", source: "La aerolínea", page: 1),
    ]
    private static let width: CGFloat = 78, gap: CGFloat = 14, lines: [CGFloat] = [0.55, 0.95, 0.8, 0.9, 0.5]

    var body: some View {
        let find = Self.finds[shown]
        return Button {
            onTouch()
            turn += 1
        } label: {
            VStack(spacing: 18) {
                ZStack {
                    HStack(spacing: Self.gap) {
                        ForEach(0..<3, id: \.self) { index in page(index, isChosen: found && index == find.page).arrives(isHere, index, reduceMotion: reduceMotion) }
                    }
                    lens
                }
                .frame(height: 94)
                ZStack(alignment: .top) {
                    message(find.text, find.source).arrives(found, reduceMotion: reduceMotion)
                    Text("Busco algo que te sirva hoy").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                        .padding(.top, 14)
                        .opacity(isLooking ? 1 : 0)
                }
            }
            .frame(maxWidth: 320)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(found ? "\(find.text) Fuente: \(find.source)." : "Buscando en internet")
        .accessibilityHint("Busca otra cosa")
        .accessibilityIdentifier("scene.research")
        .onChange(of: isActive, initial: true) { _, active in if active { isHere = true } }
        .task(id: Search(turn: turn, isActive: isActive)) { await search() }
    }

    private struct Search: Equatable { let turn: Int, isActive: Bool }

    private func search() async {
        guard isActive else { return }
        guard !reduceMotion else { return (shown, found) = (turn % Self.finds.count, true) }
        withAnimation(.easeOut(duration: 0.22)) { found = false }
        try? await Task.sleep(for: .milliseconds(turn == 0 ? 700 : 260))
        guard !Task.isCancelled else { return }
        shown = turn % Self.finds.count
        withAnimation(.answer) { (isLooking, spot) = (true, 0) }
        for next in [1, 2, Self.finds[shown].page] {
            try? await Task.sleep(for: .milliseconds(480))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { spot = next }
        }
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        withAnimation(.answer) { (isLooking, found) = (false, true) }
    }

    private func page(_ index: Int, isChosen: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous), isRead = isLooking && spot == index
        return VStack(alignment: .leading, spacing: 7) {
            ForEach(Self.lines.indices, id: \.self) { line in
                Capsule()
                    .fill(line == 0 ? Theme.Colors.focusAccent.opacity(isChosen || isRead ? 0.85 : 0.35) : Theme.Colors.textTertiary.opacity(isRead ? 0.6 : 0.3))
                    .frame(width: (Self.width - 20) * Self.lines[line], height: line == 0 ? 6 : 4)
            }
        }
        .padding(10)
        .frame(width: Self.width, height: 82, alignment: .topLeading)
        .background(Theme.Colors.surface, in: shape)
        .overlay { shape.strokeBorder(Theme.Colors.focusAccent.opacity(isChosen ? 0.8 : 0), lineWidth: 1.5) }
        .overlay(alignment: .topTrailing) {
            if isChosen {
                Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(.white, Theme.Colors.actionFill)
                    .offset(x: 8, y: -8)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .opacity(found && !isChosen ? 0.45 : 1)
        .scaleEffect(isChosen && !reduceMotion ? 1.06 : 1)
    }

    private var lens: some View {
        Image(systemName: "magnifyingglass").font(.system(size: 42, weight: .semibold)).foregroundStyle(Theme.Colors.actionGradient)
            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
            .scaleEffect(isLooking ? 1 : 0.5)
            .opacity(isLooking ? 1 : 0)
            .offset(x: CGFloat(spot - 1) * (Self.width + Self.gap) + 10, y: 12)
    }

    private func message(_ text: String, _ source: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            FocusOrbits(size: 24)
            VStack(alignment: .leading, spacing: 7) {
                Text(text).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    .multilineTextAlignment(.leading).lineLimit(3, reservesSpace: true)
                Label(source, systemImage: "link").font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - La barra en cada pestaña

/// Tres pestañas y una sola barra: lo que se escribe aparece ahí mismo. Pasan solas, una vez, hasta que se toca una.
private struct BarScene: View {
    private struct Tab {
        let symbol: String, name: String, ask: String
        /// La última es la que se escribe.
        let rows: [(title: String, detail: String)]
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var space
    let isActive: Bool
    let isTouched: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var tab = 0
    @State private var typed = 0
    @State private var landed = false
    /// Cuántas veces se ha escrito: tocar la pestaña que ya está a la vista lo escribe de nuevo.
    @State private var turn = 0
    private static let tabs = [
        Tab(symbol: "sun.max", name: "Hoy", ask: "Fútbol a las 8 de la noche", rows: [("Reunión", exampleClock(10)), ("Almuerzo con Ana", exampleClock(13)), ("Fútbol", exampleClock(20))]),
        Tab(symbol: "checklist", name: "Tareas", ask: "Comprar pan mañana", rows: [("Pagar la luz", "Hoy"), ("Llamar a Diego", "Hoy"), ("Comprar pan", "Mañana")]),
        Tab(symbol: "calendar", name: "Agenda", ask: "Dentista el jueves a las 10", rows: [("Clases", "Lunes"), ("Gimnasio", "Miércoles"), ("Dentista", "Jueves")]),
    ]

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { row($0) }
            }
            .id(tab)
            .transition(.page(from: reduceMotion ? .identity : .offset(x: 34)))
            .padding(.horizontal, 16).padding(.vertical, 2)
            .background(Theme.Colors.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            field
            HStack(spacing: 6) { ForEach(Self.tabs.indices, id: \.self) { choice($0) } }
        }
        .frame(maxWidth: 320)
        .arrives(isHere, reduceMotion: reduceMotion)
        .onChange(of: isActive, initial: true) { _, active in if active { isHere = true } }
        .task(id: Writing(turn: turn, isActive: isActive)) { await write() }
    }

    private struct Writing: Equatable { let turn: Int, isActive: Bool }

    private func write() async {
        guard isActive else { return }
        guard !reduceMotion else { return (typed, landed) = (0, true) }
        let ask = Self.tabs[tab].ask, mine = turn
        // Al tocar otra pestaña, SwiftUI detiene esto recién al dibujar de nuevo: si justo le tocaba seguir, pasaba a la
        // que viene después de la última y la app se cerraba.
        func isStillMine() -> Bool { !Task.isCancelled && turn == mine }
        (typed, landed) = (0, false)
        try? await Task.sleep(for: .milliseconds(turn == 0 ? 800 : 420))
        for count in 1...ask.count {
            guard isStillMine() else { return }
            typed = count
            try? await Task.sleep(for: .milliseconds(30))
        }
        try? await Task.sleep(for: .milliseconds(360))
        guard isStillMine() else { return }
        withAnimation(.answer) { (typed, landed) = (0, true) }
        guard !isTouched, tab < Self.tabs.count - 1 else { return }
        try? await Task.sleep(for: .seconds(1.4))
        guard isStillMine() else { return }
        show(tab + 1)
    }

    private func show(_ index: Int) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) { (tab, typed, landed) = (index, 0, false) }
        turn += 1
    }

    private func row(_ index: Int) -> some View {
        let row = Self.tabs[tab].rows[index], isNew = index == 2, isShown = !isNew || landed
        return HStack(spacing: 10) {
            Text(row.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
            Spacer(minLength: 8)
            Text(row.detail).font(.footnote.weight(isNew ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(isNew ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
        }
        .lineLimit(1)
        .frame(height: 35)
        // Sube desde la barra, que es donde se escribió.
        .scaleEffect(isShown || reduceMotion ? 1 : 0.9)
        .offset(y: isShown || reduceMotion ? 0 : 40)
        .opacity(isShown ? 1 : 0)
        .overlay(alignment: .top) { if index > 0 { FocusDivider().opacity(isShown ? 1 : 0) } }
    }

    private var field: some View {
        let ask = Self.tabs[tab].ask, isWriting = typed > 0
        return HStack(spacing: 8) {
            Text(isWriting ? String(ask.prefix(typed)) : "Anota o dicta algo")
                .font(.subheadline).foregroundStyle(isWriting ? Theme.Colors.textPrimary : Theme.Colors.textTertiary)
                .lineLimit(1).minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
                .transaction { $0.animation = nil }
            Image(systemName: "arrow.up").font(.footnote.weight(.bold)).foregroundStyle(isWriting ? Color.white : Theme.Colors.textTertiary)
                .frame(width: 30, height: 30)
                .background(isWriting ? Theme.Colors.actionFill : Theme.Colors.surfaceHigh, in: Circle())
        }
        .padding(.leading, 16).padding(.trailing, 6).frame(height: 42)
        .background(Theme.Colors.surface, in: Capsule())
        .overlay { Capsule().strokeBorder(Theme.Colors.focusAccent.opacity(isWriting ? 0.6 : 0.18), lineWidth: 1) }
        .accessibilityHidden(true)
    }

    private func choice(_ index: Int) -> some View {
        let isOn = index == tab
        return Button {
            onTouch()
            show(index)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: Self.tabs[index].symbol).font(.system(size: 17, weight: .medium)).frame(height: 20)
                Text(Self.tabs[index].name).font(.caption2.weight(.medium))
            }
            .foregroundStyle(isOn ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background { if isOn { Capsule().fill(Theme.Colors.focusAccentSoft).matchedGeometryEffect(id: "tab", in: space) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.tabs[index].name)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("scene.tab")
    }
}

// MARK: - Una meta

/// Tres ratos para una meta: cada uno que se marca llena un poco más el anillo.
private struct GoalScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var done: Set<Int> = []
    private static let slots = [("Martes", 7), ("Jueves", 19), ("Sábado", 10)]

    private var isComplete: Bool { done.count == Self.slots.count }
    private var status: String {
        switch done.count {
        case 0: return "Te busqué tres ratos esta semana"
        case 1: return "Va uno. Te quedan dos"
        case 2: return "Van dos. Te falta uno"
        default: return "¡Lo lograste!"
        }
    }

    var body: some View {
        VStack(spacing: 22) {
            HStack(spacing: 18) {
                ring
                VStack(alignment: .leading, spacing: 4) {
                    Text("Correr tres veces").font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    TurningText(status).font(.subheadline).foregroundStyle(isComplete ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                        .lineLimit(2, reservesSpace: true)
                }
                Spacer(minLength: 0)
            }
            .arrives(isHere, reduceMotion: reduceMotion)
            HStack(spacing: 10) {
                ForEach(Self.slots.indices, id: \.self) { index in slot(index).arrives(isHere, index + 1, reduceMotion: reduceMotion) }
            }
        }
        .frame(maxWidth: 320)
        .onChange(of: isActive, initial: true) { _, active in if active { isHere = true } }
        .task(id: isActive) {
            guard isActive, done.isEmpty, !reduceMotion else { return }
            // La primera se marca sola: así se entiende qué se toca.
            try? await Task.sleep(for: .seconds(1.3))
            guard !Task.isCancelled, done.isEmpty else { return }
            withAnimation(.answer) { done = [0] }
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Theme.Colors.focusAccent.opacity(0.16), lineWidth: 9)
            Circle().trim(from: 0, to: CGFloat(done.count) / CGFloat(Self.slots.count))
                .stroke(Theme.Colors.actionGradient, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(done.isEmpty ? 0 : 1)
                .animation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.8), value: done.count)
            if isComplete {
                Image(systemName: "checkmark").font(.system(size: 32, weight: .medium)).foregroundStyle(Theme.Colors.focusAccent)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
            } else {
                VStack(spacing: -2) {
                    Text("\(done.count)").font(.title.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.Colors.textPrimary).contentTransition(.numericText())
                    Text("de \(Self.slots.count)").font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                }
            }
        }
        .frame(width: 84, height: 84)
        .scaleEffect(isComplete && !reduceMotion ? 1.06 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done.count) de \(Self.slots.count)")
    }

    private func slot(_ index: Int) -> some View {
        let (day, hour) = Self.slots[index], isOn = done.contains(index), shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button {
            onTouch()
            withAnimation(reduceMotion ? nil : .answer) { if done.remove(index) == nil { done.insert(index) } }
            if isComplete { HapticManager.shared.success() }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.title2.weight(.light))
                    .foregroundStyle(isOn ? Theme.Colors.focusAccent : Theme.Colors.textTertiary)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                Text(day).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                Text(exampleClock(hour)).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.Colors.textPrimary)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 94)
            .background(Theme.Colors.surface, in: shape)
            .overlay { shape.strokeBorder(Theme.Colors.focusAccent.opacity(isOn ? 0.6 : 0), lineWidth: 1.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day), \(exampleClock(hour))")
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("scene.slot")
    }
}

// MARK: - A tu manera

/// Lo que se escribe, en los ejemplos de la conversación.
struct SaidBubble: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String?

    var body: some View {
        ZStack(alignment: .trailing) {
            if let text {
                Text(OwnClock.show(text, certain: true))
                    .font(.subheadline.weight(.medium)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                    .padding(.horizontal, 16).frame(height: 42)
                    .background(Theme.Colors.actionGradient, in: Capsule())
                    .id(text).transition(.page(from: reduceMotion ? .identity : .offset(y: 14)))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 42, maxHeight: 42, alignment: .trailing)
        .accessibilityHidden(true)
    }
}

/// Se pide escribiendo, y la misma respuesta cambia: más corta, más exigente, con detalle. Las respuestas son las de «Cómo te habla».
private struct MannerScene: View {
    private enum Ask: CaseIterable {
        case short, tough, long

        var name: String { self == .short ? "Más corto" : self == .tough ? "Más exigente" : "Más detalle" }
        var said: String { self == .short ? "Respóndeme más corto" : self == .tough ? "Sé más exigente" : "Quiero respuestas más largas" }
        var reply: String { self == .short ? NovaPersonality.cercana.reply(.short) : self == .tough ? NovaPersonality.exigente.reply(.normal) : NovaPersonality.cercana.reply(.long) }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let isTouched: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var asked: Ask?

    var body: some View {
        let reply = OwnClock.show(asked?.reply ?? NovaPersonality.cercana.reply(.normal), certain: true)
        VStack(spacing: 14) {
            SaidBubble(text: asked?.said)
            HStack(alignment: .top, spacing: 12) {
                FocusOrbits(size: 24).accessibilityHidden(true)
                Turning(reply) {
                    Text(reply).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(reply)
            .accessibilityIdentifier("scene.manner.reply")
            // La más larga cabe aquí: lo de abajo no se mueve al cambiar.
            .frame(height: 152, alignment: .top)
            .arrives(isHere, reduceMotion: reduceMotion)
            HStack(spacing: 8) {
                ForEach(Ask.allCases, id: \.self) { ask in
                    SceneChoice(name: ask.name, isOn: asked == ask) {
                        onTouch()
                        choose(asked == ask ? nil : ask)
                    }
                    .accessibilityIdentifier("scene.manner")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 320)
        .task(id: isActive && !isTouched) {
            guard isActive else { return }
            isHere = true
            guard !isTouched, asked == nil else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.9))
            guard !Task.isCancelled else { return }
            choose(.short)
        }
    }

    private func choose(_ ask: Ask?) { withAnimation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.86)) { asked = ask } }
}

// MARK: - A tus horas

/// El día y los ratos en que escribe, como en «Cuándo te escribe»: el tramo se corre con lo que se pide.
private struct HoursScene: View {
    private enum Ask: CaseIterable {
        case early, evening, weekend

        var name: String { self == .early ? "Hasta las 6" : self == .evening ? "En la tarde" : "Lun a vie" }
        var said: String { self == .early ? "No me escribas después de las 6" : self == .evening ? "Escríbeme entre las 3 y las 8" : "No me escribas los fines de semana" }
        var hours: WritingHours {
            switch self {
            case .early: return WritingHours(until: 18 * 60)
            case .evening: return WritingHours(from: 15 * 60, until: 20 * 60)
            case .weekend: return WritingHours(weekend: .never)
            }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let isTouched: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var asked: Ask?

    var body: some View {
        let hours = asked?.hours ?? WritingHours(), usual = WritingHours.usual
        let told = OwnClock.show(hours.said(.three), certain: true), weekend = hours.toldOfWeekend(isFocus: true) ?? "Sábado y domingo, igual."
        VStack(spacing: 14) {
            SaidBubble(text: asked?.said)
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    TurningText(told).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        .lineLimit(2, reservesSpace: true)
                    TurningText(weekend).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                WritingDay(span: (hours.from ?? usual.open, hours.until ?? usual.close), limit: 3)
            }
            .padding(16)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(told + " " + weekend)
            .accessibilityIdentifier("scene.hours.day")
            .arrives(isHere, reduceMotion: reduceMotion)
            HStack(spacing: 8) {
                ForEach(Ask.allCases, id: \.self) { ask in
                    SceneChoice(name: ask.name, isOn: asked == ask) {
                        onTouch()
                        choose(asked == ask ? nil : ask)
                    }
                    .accessibilityIdentifier("scene.hours")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 320)
        .task(id: isActive && !isTouched) {
            guard isActive else { return }
            isHere = true
            guard !isTouched, asked == nil else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.9))
            guard !Task.isCancelled else { return }
            choose(.early)
        }
    }

    private func choose(_ ask: Ask?) { withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86)) { asked = ask } }
}

// MARK: - Lo que sabe

/// Los datos caen de a uno y Focus los cuenta de corrido, con lo mismo que usa «Lo que sabe de ti». Tocar uno lo saca o lo devuelve.
private struct PortraitScene: View {
    private static let facts: [(name: String, key: String, value: String)] = [
        ("Estudio", "ocupacion_estudio", "Estudias"), ("Vivo en Valdivia", "lugar_ciudad", "Vives en Valdivia"), ("Fran, mi hermana", "gente_fran", "Fran es tu hermana"),
        ("Leer", "gustos_leer", "Te gusta leer"), ("Cocinar", "gustos_cocinar", "Te gusta cocinar"),
    ]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var known: Set<Int> = []
    @State private var turn = 0

    private var portrait: String {
        AboutMe(Self.facts.enumerated().filter { known.contains($0.offset) }.map { index, fact in
            NovaMemory(category: .preference, key: fact.key, value: fact.value, source: "example", createdAt: Date(timeIntervalSince1970: Double(index)), updatedAt: Date(timeIntervalSince1970: Double(index)))
        }).portrait ?? "Todavía no te conozco. Cuéntame algo."
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                FocusOrbits(size: 24).accessibilityHidden(true)
                Turning(portrait) {
                    Text(portrait).font(.callout.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary).lineSpacing(3)
                        .lineLimit(4, reservesSpace: true)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .padding(16)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(portrait)
            .accessibilityIdentifier("scene.portrait.told")
            .arrives(isHere, reduceMotion: reduceMotion)
            ChipFlow(spacing: 8) {
                ForEach(Array(Self.facts.enumerated()), id: \.offset) { index, fact in
                    let isOn = known.contains(index)
                    Button {
                        onTouch()
                        turn += 1
                        change { if isOn { known.remove(index) } else { known.insert(index) } }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isOn ? "checkmark" : "plus").font(.caption2.weight(.semibold))
                            Text(fact.name).font(.footnote.weight(.semibold)).lineLimit(1)
                        }
                        .foregroundStyle(isOn ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                        .padding(.horizontal, 13).frame(height: 38)
                        .background(Capsule().fill(isOn ? Theme.Colors.focusAccent.opacity(0.13) : Theme.Colors.surface.opacity(0.6)))
                        .overlay { Capsule().strokeBorder(Theme.Colors.focusAccent.opacity(isOn ? 0.45 : 0), lineWidth: 1) }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(fact.name)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("scene.portrait")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 320)
        .task(id: isActive) {
            guard isActive, !isHere else { return }
            isHere = true
            let mine = turn
            for index in Self.facts.indices {
                try? await Task.sleep(for: .seconds(reduceMotion ? 0 : index == 0 ? 0.9 : 1.1))
                // Si alguien tocó mientras tanto, sigue la persona.
                guard !Task.isCancelled, turn == mine else { return }
                change { known.insert(index) }
            }
        }
    }

    private func change(_ edit: () -> Void) { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3), edit) }
}

// MARK: - Cómo habla

/// Lo mismo, dicho en cada tono. Pasan solos, una vez, hasta que se elige uno.
private struct ToneScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let isTouched: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var tone = NovaPersonality.focus

    var body: some View {
        VStack(spacing: 20) {
            HStack(alignment: .top, spacing: 12) {
                FocusOrbits(size: 26).accessibilityHidden(true)
                Text(OwnClock.show(tone.example, certain: true)).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(3, reservesSpace: true)
                    .id(tone).transition(.page(from: reduceMotion ? .identity : .offset(y: 8)))
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .arrives(isHere, reduceMotion: reduceMotion)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(Array(NovaPersonality.allCases.enumerated()), id: \.element) { index, option in
                    choice(option).arrives(isHere, index + 1, reduceMotion: reduceMotion)
                }
            }
        }
        .frame(maxWidth: 320)
        .onChange(of: isActive, initial: true) { _, active in if active { isHere = true } }
        .task(id: isActive && !isTouched) {
            guard isActive, !isTouched, !reduceMotion else { return }
            for next in NovaPersonality.allCases.dropFirst() + [.focus] {
                try? await Task.sleep(for: .seconds(2.1))
                guard !Task.isCancelled else { return }
                choose(next)
            }
        }
    }

    private func choose(_ option: NovaPersonality) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.84)) { tone = option }
    }

    private func choice(_ option: NovaPersonality) -> some View {
        let isOn = option == tone
        return Button {
            onTouch()
            choose(option)
        } label: {
            Text(option.displayName).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(isOn ? Color.white : Theme.Colors.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(isOn ? AnyShapeStyle(Theme.Colors.actionGradient) : AnyShapeStyle(Theme.Colors.surface), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("scene.tone")
    }
}

// MARK: - Las anteriores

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
