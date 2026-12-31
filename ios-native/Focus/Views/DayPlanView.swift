import SwiftUI

/// «Armar mi día»: hoy, mañana o la semana con cada cosa a su hora, para dejarlo así de un toque. Lo que ya tenía hora no se toca;
/// lo nuevo se puede cambiar, sacar o dar por hecho, y lo demás se acomoda alrededor.
struct DayPlanView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var scope: DayPlan.Scope
    /// Lo que la persona cambió en cada uno: ir a mirar la semana no bota lo que ajustó en hoy.
    @State private var drafts: [DayPlan.Scope: Draft] = [:]
    @State private var now = NovaResponder.referenceNow
    @State private var placing: Placing?
    /// Lo nuevo llega de a poco, una cosa tras otra.
    @State private var hasArrived = false
    /// El que ya se le había mostrado en una tarjeta.
    private let offered: DayPlan.Scope?

    private struct Draft {
        var choices: [String: DayPlan.Choice] = [:]
        /// Dónde estaba cada una justo antes del último cambio: las demás no saltan de lugar.
        var keeping: [String: Date] = [:]
    }

    /// A lo que se le está eligiendo la hora.
    private struct Placing: Identifiable {
        let id: String, title: String, start: Date, minutes: Int
    }

    init(start: DayPlanStart) {
        _scope = State(initialValue: start.scope)
        offered = start.isOffer ? start.scope : nil
    }

    var body: some View {
        let draft = drafts[scope] ?? Draft()
        let plan = store.dayPlan(scope, choices: draft.choices, keeping: draft.keeping, isAsked: scope != offered, now: now)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    scopePicker
                    heading(plan)
                    ForEach(days(of: plan)) { day in section(day, of: plan) }
                    aside("Falta decidir", [.needsHour, .noRoom], of: plan)
                    aside("Por ahora no", [.removed], of: plan)
                    aside("Hecho", [.done], of: plan)
                }
                // Con poco que mostrar, la hoja sigue ocupando todo el ancho.
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
                .animation(reduceMotion ? nil : .snappy(duration: 0.38), value: plan)
            }
            .modifier(ReadableTitleBar())
            .background { FocusAmbientBackground(intensity: 0.55) }
            .safeAreaInset(edge: .bottom, spacing: 0) { confirm(plan) }
            .navigationTitle("Armar mi día")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CloseButton("plan.close") { dismiss() }
                }
            }
        }
        .tint(Theme.Colors.focusAccent)
        .sheet(item: $placing) { wanted in
            SlotSheet(title: wanted.title, heading: "Elegir hora", start: wanted.start, duration: TimeInterval(wanted.minutes * 60), options: free(for: wanted), action: "Elegir") { slot in
                placing = nil
                change(wanted.id, in: plan) { ($0.start, $0.fate) = (slot.start, .wanted) }
            }
        }
        .onAppear { hasArrived = true }
        // Con la hoja abierta el tiempo sigue pasando: el plan siempre parte de ahora.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                now = NovaResponder.referenceNow
            }
        }
    }

    private var scopePicker: some View {
        Picker("Qué armar", selection: $scope) {
            ForEach(DayPlan.Scope.allCases) { Text($0.name).tag($0) }
        }
        .pickerStyle(.segmented)
        .frame(minHeight: 44)
        .accessibilityIdentifier("plan.scope")
    }

    private func heading(_ plan: DayPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TurningText(plan.headline())
                .font(.title2.weight(.semibold)).tracking(-0.4).foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("plan.headline")
            TurningText(plan.detail())
                .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                .accessibilityIdentifier("plan.detail")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Los días

    /// De la semana, solo los días con algo nuevo: el resto está en Agenda.
    private func days(of plan: DayPlan) -> [DayPlan.Day] { plan.days.filter { plan.scope == .week ? !$0.added.isEmpty : !$0.rows.isEmpty } }

    @ViewBuilder private func section(_ day: DayPlan.Day, of plan: DayPlan) -> some View {
        let isWeek = plan.scope == .week, rows = isWeek ? day.rows.filter(\.isNew) : day.rows
        // La hora más larga reserva el ancho de todas: los nombres empiezan a la misma altura.
        let widest = rows.map(\.slot.start).max { HourRow<EmptyView>.hour($0).count < HourRow<EmptyView>.hour($1).count }
        VStack(alignment: .leading, spacing: 10) {
            // Si la persona llevó algo a otro día, ese va aparte y con su nombre.
            if isWeek || day.id != plan.days.first?.id {
                VStack(alignment: .leading, spacing: 3) {
                    Text(FreeTimeView.dayName(day.date)).focusSectionTitle().accessibilityAddTraits(.isHeader)
                    if isWeek, !day.fixed.isEmpty {
                        TurningText(day.fixed.count == 1 ? "Ya tienes 1 actividad" : "Ya tienes \(day.fixed.count) actividades").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    line(row, of: plan, widest: widest, turn: rows[..<index].filter(\.isNew).count)
                        .overlay(alignment: .bottom) { if index < rows.count - 1 { FocusDivider.row() } }
                        .transition(Self.makesRoom)
                }
            }
            .focusPanel()
        }
        .transition(Self.makesRoom)
    }

    /// Lo que cambia de lugar se va de inmediato y llega cuando lo demás ya se corrió.
    private static var makesRoom: AnyTransition { .asymmetric(insertion: .page(), removal: .givesItsPlace) }

    @ViewBuilder private func line(_ row: DayPlan.Day.Row, of plan: DayPlan, widest: Date?, turn: Int) -> some View {
        switch row {
        case .fixed(let event):
            HourRow(start: event.startTime, widest: widest, event: event, caption: nil, tone: .quiet) { EmptyView() }
                .accessibilityIdentifier("plan.fixed.\(event.title)")
        case .added(let item):
            HourRow(start: item.slot.start, widest: widest, event: item.event, caption: item.caption, tone: .new, identifier: "plan.item.\(item.title)") { options(for: item, in: plan) }
                .opacity(hasArrived || reduceMotion ? 1 : 0)
                .offset(y: hasArrived || reduceMotion ? 0 : 10)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.34).delay(0.12 + 0.06 * Double(min(turn, 8))), value: hasArrived)
        }
    }

    private func options(for item: DayPlan.Item, in plan: DayPlan) -> some View {
        Menu {
            Button("Otra hora", systemImage: "clock") { placing = Placing(id: item.id, title: item.title, start: item.slot.start, minutes: item.minutes) }
            Menu("Cuánto toma", systemImage: "timer") {
                ForEach(DayPlan.lengths, id: \.self) { minutes in
                    Button { change(item.id, in: plan) { $0.minutes = minutes } } label: {
                        if minutes == item.minutes { Label(FreeTime.length(minutes), systemImage: "checkmark") } else { Text(FreeTime.length(minutes)) }
                    }
                }
            }
            if item.task != nil { Button("Ya la hice", systemImage: "checkmark.circle") { change(item.id, in: plan) { $0 = DayPlan.Choice(fate: .done) } } }
            Button(leavesOut(item), systemImage: "arrow.uturn.right") { change(item.id, in: plan) { $0 = DayPlan.Choice(fate: .out) } }
        } label: {
            MoreMark()
        }
        .accessibilityLabel("Cambiar \(item.title)")
        .accessibilityIdentifier("plan.options.\(item.title)")
    }

    /// «Hoy no», «Mañana no» o «Esta semana no».
    private func leavesOut(_ item: DayPlan.Item) -> String {
        switch scope {
        case .today: return "Hoy no"
        case .tomorrow: return "Mañana no"
        case .week: return "Esta semana no"
        }
    }

    private func change(_ id: String, in plan: DayPlan, _ edit: (inout DayPlan.Choice) -> Void) {
        HapticManager.shared.tick()
        var draft = drafts[scope] ?? Draft(), choice = draft.choices[id] ?? DayPlan.Choice()
        edit(&choice)
        draft.keeping = plan.starts
        // La que cambió busca su lugar de nuevo; si solo dura otra cosa, primero prueba donde estaba.
        if choice.start != nil || choice.fate == .out || choice.fate == .done { draft.keeping[id] = nil }
        draft.choices[id] = choice
        drafts[scope] = draft
    }

    // MARK: Lo que quedó fuera

    @ViewBuilder private func aside(_ title: String, _ reasons: [DayPlan.Aside.Reason], of plan: DayPlan) -> some View {
        let items = plan.aside.filter { reasons.contains($0.reason) }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).focusSectionTitle().accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        left(item, in: plan)
                            .overlay(alignment: .bottom) { if index < items.count - 1 { FocusDivider.row() } }
                            .transition(Self.makesRoom)
                    }
                }
                .focusPanel()
            }
            .transition(Self.makesRoom)
        }
    }

    private func left(_ item: DayPlan.Aside, in plan: DayPlan) -> some View {
        let asksHour = item.reason == .needsHour || item.reason == .noRoom
        // Con letra muy grande, «Elegir hora» al lado partía el nombre en dos.
        let layout = asksHour && typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.body.weight(.medium)).foregroundStyle(item.reason == .done ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                    .strikethrough(item.reason == .done)
                if let note = note(on: item) { Text(note).font(.footnote).foregroundStyle(Theme.Colors.textSecondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("plan.aside.\(item.title)")
            switch item.reason {
            case .needsHour, .noRoom:
                Button { placing = Placing(id: item.id, title: item.title, start: suggested(for: item, in: plan), minutes: item.minutes) } label: { Text("Elegir hora").deskPill() }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Elegir hora para \(item.title)")
                    .accessibilityIdentifier("plan.place.\(item.title)")
            case .removed, .done:
                Button { change(item.id, in: plan) { $0 = DayPlan.Choice(fate: .wanted) } } label: {
                    Image(systemName: item.reason == .done ? "arrow.uturn.backward" : "plus").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.reason == .done ? "Todavía no hago \(item.title)" : "Sumar \(item.title)")
                .accessibilityIdentifier("plan.add.\(item.title)")
            }
        }
        .padding(.leading, 14).padding(.vertical, 10)
        .padding(.trailing, asksHour ? 14 : 4)
    }

    private func note(on item: DayPlan.Aside) -> String? {
        switch item.reason {
        case .needsHour: return "Tú sabes a qué hora"
        case .noRoom: return "No cupo: toma \(FreeTime.length(item.minutes))"
        case .removed: return FreeTime.length(item.minutes)
        case .done: return nil
        }
    }

    // MARK: Elegir la hora

    /// Los ratos libres de estos días, contando lo que el plan ya ocupa.
    private func free(for wanted: Placing) -> [DateInterval] {
        let draft = drafts[scope] ?? Draft(), plan = store.dayPlan(scope, choices: draft.choices, keeping: draft.keeping, isAsked: scope != offered, now: now)
        let others = plan.added.filter { $0.id != wanted.id }.map(\.event)
        let days = FreeTime.days(events: store.agendaWithSystemEvents + others, tasks: [], about: store.aboutMe, now: now, calendar: .current)
        return FocusDesk.otherTimes(DateInterval(start: wanted.start, duration: TimeInterval(wanted.minutes * 60)), days: days)
    }

    /// Desde dónde parte el reloj al elegir: la próxima hora en punto de ese día.
    private func suggested(for item: DayPlan.Aside, in plan: DayPlan) -> Date {
        let calendar = Calendar.current, day = plan.scope == .tomorrow ? plan.days.first?.date ?? now : now
        let next = calendar.nextDate(after: now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        return calendar.isDate(day, inSameDayAs: now) ? next : calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day) ?? next
    }

    private func confirm(_ plan: DayPlan) -> some View {
        Button {
            guard plan.changes > 0 else { return dismiss() }
            if store.applyDayPlan(plan) { dismiss() } else { toast.show(.warning("No pude guardar los cambios. Inténtalo de nuevo.")) }
        } label: { TurningText(plan.changes > 0 ? Self.settles(plan.scope) : "Listo") }
            .buttonStyle(FocusPrimaryButtonStyle())
            .accessibilityIdentifier("plan.apply")
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8)
            .focusBottomFade()
    }

    private static func settles(_ scope: DayPlan.Scope) -> String {
        switch scope {
        case .today: return "Dejar mi día así"
        case .tomorrow: return "Dejar mañana así"
        case .week: return "Dejar mi semana así"
        }
    }
}

private extension DayPlan.Day.Row {
    var isNew: Bool { if case .added = self { return true } else { return false } }
}

/// Una línea de un día por ordenar: a qué hora, qué es y por qué. Al final, lo que se puede hacer con ella.
struct HourRow<Choices: View>: View {
    enum Tone {
        /// Ya estaba ahí.
        case quiet
        /// Sigue a su hora, y se puede cambiar.
        case kept
        /// Le toca una hora nueva.
        case new
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    let start: Date
    /// La hora más larga de la lista.
    let widest: Date?
    let event: FocusEvent
    let caption: String?
    let tone: Tone
    var identifier: String?
    /// Con algo que tocar al final, el margen de la derecha es el del botón.
    var hasChoices = true
    @ViewBuilder let choices: () -> Choices

    static func hour(_ date: Date) -> String { date.formatted(.dateTime.hour().minute()) }

    var body: some View {
        let isHuge = typeSize.isAccessibilitySize, canChoose = hasChoices && Choices.self != EmptyView.self
        let layout = isHuge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        HStack(alignment: .center, spacing: 4) {
            layout {
                ZStack(alignment: .leading) {
                    if let widest, !isHuge { Text(Self.hour(widest)).hidden().accessibilityHidden(true) }
                    Text(Self.hour(start)).contentTransition(.numericText())
                }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(tone == .new ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                // Con la letra más grande y un iPhone angosto, «12:45 p. m.» se achica un poco en vez de cortarse.
                .lineLimit(1).minimumScaleFactor(isHuge ? 0.6 : 1).fixedSize(horizontal: !isHuge, vertical: false)
                if !isHuge { ActivityArtView(art: event.art, tint: event.artColor).opacity(tone == .quiet ? 0.7 : 1) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(event.title).font(tone == .quiet ? .body : .body.weight(.medium)).foregroundStyle(tone == .quiet ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                    if let caption { TurningText(caption, hasParts: true).font(.footnote).foregroundStyle(Theme.Colors.textSecondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier ?? "")
            choices()
        }
        .padding(.leading, 14).padding(.vertical, 12)
        .padding(.trailing, canChoose ? 2 : 14)
    }
}

/// El día armado, para dejarlo así de un toque o ajustarlo antes. Va en la pestaña Focus y en Hoy.
struct DayPlanCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let plan: DayPlan
    /// «desk» o «today».
    let surface: String
    /// Cuántas se muestran, como mucho.
    var rows = 3
    /// En Hoy, con otras cosas en el día, parte cerrada en una línea.
    var fold: Fold?
    let onAdjust: () -> Void
    let onResolve: (Bool) -> Void

    var body: some View {
        Group {
            if let fold {
                let names = fold.isOpen ? nil : names
                OfferPanel(title: plan.offer(), detail: names ?? plan.tally, detailColor: names == nil ? Theme.Colors.focusAccent : Theme.Colors.textPrimary, identifier: "\(surface).plan", fold: fold) {
                    FocusMark(size: 26)
                } content: { inside(isHeaded: false).padding(.bottom, 8) }
            } else if surface == "today" {
                inside(isHeaded: true).padding(18).frame(maxWidth: .infinity, alignment: .leading).focusPanel()
            } else { inside(isHeaded: true).deskCard() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(surface).plan")
    }

    /// «Llamar al banco, Comprar pan y 1 más», si cabe en los dos renglones que tiene cerrada. Cortado no se sabría cuántas son: ahí
    /// va la cuenta.
    private var names: String? {
        let titles = plan.added.map(\.title)
        let text = titles.count <= 2 ? titles.joined(separator: " y ") : "\(titles.prefix(2).joined(separator: ", ")) y \(titles.count - 2) más"
        return typeSize > .xLarge || text.count > 44 ? nil : text
    }

    private func inside(isHeaded: Bool) -> some View {
        let all = plan.added, shown = Array(all.prefix(rows))
        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                if isHeaded {
                    BesideOrAbove {
                        TurningText(plan.offer()).font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        TurningText(plan.tally).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("\(surface).plan.title")
                }
                PlanLines(items: shown, more: all.count - shown.count)
            }
            DecisionButtons(action: "Dejarlo así", surface: surface, other: .init(title: "Ajustar", identifier: "\(surface).adjust", act: onAdjust), onResolve: onResolve)
        }
    }
}

/// Las cosas de un plan en pocas líneas: a qué hora y qué.
struct PlanLines: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let items: [DayPlan.Item]
    /// Las que no se muestran. Se cuentan en la última fila, sin ocupar otra.
    var more = 0

    var body: some View {
        let isHuge = typeSize.isAccessibilitySize, rest = more > 0 ? Text(more == 1 ? "y 1 más" : "y \(more) más").font(.footnote).foregroundStyle(Theme.Colors.textSecondary) : nil
        let widest = items.map(\.slot.start).max { HourRow<EmptyView>.hour($0).count < HourRow<EmptyView>.hour($1).count }
        VStack(alignment: .leading, spacing: isHuge ? 14 : 10) {
            ForEach(items) { item in
                let event = item.event, layout = isHuge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
                layout {
                    ZStack(alignment: .leading) {
                        if let widest, !isHuge { Text(HourRow<EmptyView>.hour(widest)).hidden().accessibilityHidden(true) }
                        Text(HourRow<EmptyView>.hour(item.slot.start)).contentTransition(.numericText())
                    }
                    .font(.subheadline.monospacedDigit()).foregroundStyle(Theme.Colors.textSecondary)
                    .lineLimit(1).fixedSize(horizontal: !isHuge, vertical: false)
                    Text(item.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                        .fillsWidth()
                    if !isHuge {
                        if let rest, item.id == items.last?.id { rest.lineLimit(1).fixedSize() }
                        else { ActivityArtView(art: event.art, tint: event.artColor, size: 18).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 } }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
            if isHuge { rest }
        }
        .fillsWidth()
    }
}

/// Las salidas de una tarjeta para decidir: lo que ofrece, cambiarlo y «ahora no». En una fila mientras las palabras quepan
/// enteras: con la letra grande, «Agendar» se partía en dos.
struct DecisionButtons: View {
    struct Other {
        let title: String
        let identifier: String
        let act: () -> Void
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    let action: String
    /// «desk» o «today».
    let surface: String
    var other: Other?
    let onResolve: (Bool) -> Void

    var body: some View {
        if typeSize.isAccessibilitySize { buttons(stacked: true) } else {
            ViewThatFits(in: .horizontal) {
                buttons(stacked: false)
                buttons(stacked: true)
            }
        }
    }

    private func buttons(stacked: Bool) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button(action) { onResolve(true) }
                .buttonStyle(FocusPrimaryButtonStyle())
                .lineLimit(stacked ? nil : 1)
                .accessibilityIdentifier("\(surface).accept")
            if let other {
                Button(action: other.act) { Text(other.title).focusQuietPill(wide: stacked) }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityIdentifier(other.identifier)
            }
            Button { onResolve(false) } label: {
                if stacked { Text("Ahora no").focusQuietPill(wide: true) }
                else { Image(systemName: "xmark").font(.footnote.weight(.semibold)).focusQuietPill(wide: false) }
            }
            .buttonStyle(.plain)
            .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
            .accessibilityLabel("Ahora no")
            .accessibilityIdentifier("\(surface).dismiss")
        }
    }
}
