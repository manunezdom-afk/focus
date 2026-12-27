import SwiftUI

/// Hoy sin nada en la agenda: cómo está el día, dicho antes que nada.
struct QuietDayHeading: View {
    @EnvironmentObject private var store: FocusDataStore
    let isOver: Bool
    let hasPriorities: Bool
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            TurningText(QuietDay.title(isOver: isOver, inSession: store.focusSession.map { $0.endedAt == nil } == true, hasPriorities: hasPriorities))
                .font(.title2.weight(.semibold)).tracking(-0.4).foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("today.quiet.title")
            if let detail = QuietDay.detail(hasPriorities: hasPriorities, mode: store.mode(on: now)?.kind,
                                            isKeptFree: store.aboutMe.keepsFree(now, calendar: .current),
                                            isBlank: !isOver && store.tasks.allSatisfy(\.done), canAsk: store.canAskFocus,
                                            recap: isOver ? QuietDay.recap(events: store.eventsFor(date: now), tasks: store.tasks, now: now) : nil) {
                TurningText(detail).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityIdentifier("today.quiet.detail")
                    .transition(.givesItsPlace)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(hasPriorities ? "today.agenda.empty" : "today.priority.empty")
    }
}

/// Un día libre se ve despejado, pero no en blanco: algo que decidir para hoy, si lo hay. Lo que se le puede pedir va
/// sobre la barra de escribir y, si sobra espacio, entre los dos va el camino del sol (`QuietHorizon`).
struct QuietDayView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @ObservedObject private var memory = NovaMemoryStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let now: Date
    /// Con otra cosa por contestar arriba, no se suma esta.
    let offersChoice: Bool
    /// Las tareas que ya están en «Lo importante».
    let listed: Set<UUID>
    let onMove: (FocusDeskView.Choice) -> Void
    /// Se arma al cambiar algo, no con cada letra que se escribe en la barra.
    @State private var content: Content?

    private struct Content: Equatable {
        var choice: FocusDeskView.Choice?
    }

    var body: some View {
        let choice = offersChoice ? (content ?? make()).choice : nil
        VStack(spacing: 0) {
            if let choice {
                DecisionCard(choice: choice, surface: "today", onMove: { onMove(choice) }) { resolve(choice, accepting: $0) }
                    .id(choice.id)
                    .transition(.givesItsPlace)
            } else {
                Color.clear.frame(height: 1)
            }
        }
        // Sin nada que mostrar, la fila queda solo para notar cuando lo haya: sin aire, para no quitarle lugar al camino
        // del sol, y sin que VoiceOver se detenga ahí.
        .listRowInsets(choice == nil ? EdgeInsets() : EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
        .accessibilityHidden(choice == nil)
        .onChange(of: DeskKey(store, memories: memory.activeMemories, minute: Int(now.timeIntervalSince1970 / 60)), initial: true) { _, _ in
            let next = make()
            guard next != self.content else { return }
            withAnimation(reduceMotion || Returning.isOn || self.content == nil ? nil : .easeOut(duration: 0.22)) { self.content = next }
        }
    }

    private func make() -> Content {
        let agenda = store.events + store.systemEvents, goals = store.goalProgress()
        return Content(choice: store.isNovaTyping ? nil : store.quietDayProposals(now: now).lazy.filter { !QuietDay.repeats($0, listed: listed) }.compactMap { initiative in
            FocusDesk.decision(initiative, tasks: store.tasks, events: agenda, goals: goals, standardAlerts: store.settings.eventAlerts.offsets, onlyToday: true, now: now)
                .map { FocusDeskView.Choice(initiative: initiative, decision: $0) }
        }.first)
    }

    private func resolve(_ choice: FocusDeskView.Choice, accepting: Bool) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88)) {
            if !store.decide(choice.initiative, accepting: accepting, now: now) { toast.show(.warning("Eso ya cambió. Te dejo lo que hay ahora.")) }
            content = make()
        }
    }
}

/// El camino del sol, de lado a lado, con el sol donde va el día; de noche, la luna. Abajo van las horas, y lo que ya
/// pasó hoy queda marcado en el camino. Le quita lo blanco a un día despejado. Al abrir Hoy, sube hasta su lugar.
struct QuietHorizon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    let now: Date
    /// A qué horas fue lo que ya pasó hoy.
    let past: [Date]
    @State private var shown = 0.0

    /// Con menos que esto queda apretado; con más, se separa de las sugerencias.
    static let least: CGFloat = 128
    static let most: CGFloat = 320

    private static func place(_ progress: Double) -> Double { 0.08 + 0.84 * progress }

    var body: some View {
        let sky = QuietDay.sky(at: now), place = Self.place(sky.progress)
        GeometryReader { area in
            let path = CGRect(x: 0, y: area.size.height * 0.34, width: area.size.width, height: area.size.height * 0.4)
            ZStack {
                ZStack {
                    if contrast != .increased {
                        // La luz va con el sol.
                        Circle()
                            .fill(RadialGradient(colors: [Theme.Colors.ambientBlue.opacity(0.8), Theme.Colors.ambientIris.opacity(0.4), .clear],
                                                 center: .center, startRadius: 0, endRadius: area.size.height * 0.62))
                            .frame(width: area.size.height * 1.24, height: area.size.height * 1.24)
                            .modifier(OnSkyPath(at: shown, path: path))
                        SkyPath(isClosed: true, path: path)
                            .fill(LinearGradient(colors: [Theme.Colors.focusAccent.opacity(0.07), .clear], startPoint: UnitPoint(x: 0.5, y: 0.42), endPoint: .bottom))
                    }
                    SkyPath(path: path).stroke(Theme.Colors.focusAccent.opacity(0.2), lineWidth: 1)
                    SkyPath(to: shown, path: path)
                        .stroke(LinearGradient(colors: [Theme.Colors.focusAccent.opacity(0), Theme.Colors.focusAccent.opacity(0.7)],
                                               startPoint: .leading, endPoint: UnitPoint(x: max(place, 0.1), y: 0.5)),
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    ForEach(past.map { QuietDay.sky(at: $0) }.filter { $0.isNight == sky.isNight && $0.progress <= sky.progress }.map { Self.place($0.progress) }, id: \.self) { mark in
                        Circle().fill(Theme.Colors.background).frame(width: 7, height: 7)
                            .overlay { Circle().strokeBorder(Theme.Colors.focusAccent, lineWidth: 1.5) }
                            // Aparece cuando el sol pasa por ahí.
                            .opacity(shown >= mark ? 1 : 0)
                            .position(SkyPath.point(mark, in: path))
                    }
                    Group {
                        if sky.isNight { Crescent().fill(Theme.Colors.actionGradient).frame(width: 15, height: 15) }
                        else { Circle().fill(Theme.Colors.actionGradient).frame(width: 13, height: 13) }
                    }
                    .background { Circle().fill(Theme.Colors.background).overlay { Circle().fill(Theme.Colors.focusAccent.opacity(0.14)) }.frame(width: 29, height: 29) }
                    .modifier(OnSkyPath(at: shown, path: path))
                }
                // Se pierde en los bordes: es parte del fondo, no otra cosa puesta encima.
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.28), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.09), .init(color: .black, location: 0.91), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) }
                // Las horas van enteras: con el fundido encima no se alcanzaban a leer.
                ForEach(QuietDay.hours(isNight: sky.isNight, near: now), id: \.self) { hour in
                    // Solo el número, con el reloj de la persona: de 12 o de 24 horas.
                    Text(Int(FocusSession.clock(hour).prefix(while: \.isNumber)).map(String.init) ?? "").font(.caption2.weight(.medium)).monospacedDigit()
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .position(x: area.size.width * Self.place(QuietDay.sky(at: hour).progress), y: path.maxY + 13)
                }
            }
        }
        .onAppear { withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.3).delay(0.1)) { shown = place } }
        .onChange(of: place) { _, place in withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.6)) { shown = place } }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SkyPath: Shape {
    var to = 1.0
    var isClosed = false
    var path: CGRect
    /// También su lugar: al cambiar de alto, la línea saltaba y el sol quedaba fuera de ella.
    var animatableData: AnimatablePair<Double, CGRect.AnimatableData> {
        get { AnimatablePair(to, path.animatableData) }
        set { to = newValue.first; path.animatableData = newValue.second }
    }

    static func point(_ at: Double, in path: CGRect) -> CGPoint {
        CGPoint(x: path.minX + path.width * at, y: path.maxY - path.height * sin(.pi * at))
    }

    func path(in rect: CGRect) -> Path {
        var line = Path()
        line.addLines((0...48).map { Self.point(to * Double($0) / 48, in: path) })
        if isClosed {
            line.addLines([CGPoint(x: path.minX, y: path.maxY), CGPoint(x: path.minX, y: rect.maxY), CGPoint(x: path.maxX, y: rect.maxY), CGPoint(x: path.maxX, y: path.maxY)].reversed())
        }
        return line
    }
}

/// Lleva algo a su punto del camino, también mientras se mueve.
private struct OnSkyPath: ViewModifier, Animatable {
    var at: Double
    var path: CGRect
    var animatableData: AnimatablePair<Double, CGRect.AnimatableData> {
        get { AnimatablePair(at, path.animatableData) }
        set { at = newValue.first; path.animatableData = newValue.second }
    }
    func body(content: Content) -> some View { content.position(SkyPath.point(at, in: path)) }
}

private struct Crescent: Shape {
    func path(in rect: CGRect) -> Path {
        Path(ellipseIn: rect).subtracting(Path(ellipseIn: rect.offsetBy(dx: rect.width * 0.34, dy: -rect.height * 0.22)))
    }
}

/// Lo que se abre desde un día libre: otra hora para la idea, o el encargo de buscar qué hacer.
struct QuietDaySheets: ViewModifier {
    struct Open: Equatable {
        var choice: FocusDeskView.Choice?
        var errand: ErrandDraft?
        var isOpen: Bool { choice != nil || errand != nil }
        static func == (one: Open, other: Open) -> Bool { one.choice == other.choice && one.errand?.id == other.errand?.id }
    }

    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager
    @Binding var open: Open
    @State private var sent = false

    func body(content: Content) -> some View {
        content
            .modifier(OtherTimeSheet(choice: $open.choice) { choice, slot in
                if !store.decide(choice.initiative, accepting: true, at: slot) { toast.show(.warning("Eso ya cambió. Te dejo lo que hay ahora.")) }
            })
            .sheet(item: $open.errand, onDismiss: {
                guard sent else { return }
                sent = false
                nav.openErrands()
            }) { draft in
                ErrandSheet(draft: draft) { text in
                    if store.takeErrand(text) == nil { toast.show(.warning("No pude anotar el encargo. Inténtalo otra vez.")) } else { sent = true }
                }
            }
    }
}
