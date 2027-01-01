import SwiftUI

/// Con qué modo aparece la hoja.
struct ModeSheet: Identifiable, Equatable {
    let id = UUID()
    var start: FocusMode?
}

/// Elegir un modo, ver qué cambia y hasta cuándo. Con uno puesto, cambiar la fecha o terminarlo. Se abre
/// desde Hoy, la pestaña Focus y Ajustes.
struct ModeView: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Para contarle qué pruebas tiene.
    let onTell: (String) -> Void
    @State private var kind: FocusMode.Kind?
    @State private var from: Date
    @State private var until: Date
    @State private var exams: [FocusEvent] = []
    @State private var plan: [StudyPlan.Block] = []
    @State private var unwanted: Set<String> = []
    @State private var dropsWakeUps = false

    private let now = NovaResponder.referenceNow

    init(start: FocusMode?, onTell: @escaping (String) -> Void) {
        self.onTell = onTell
        let calendar = Calendar.current, today = NovaResponder.referenceNow
        _kind = State(initialValue: start?.kind)
        _from = State(initialValue: start.flatMap { FocusMode.date($0.from, calendar) } ?? today)
        _until = State(initialValue: start.flatMap { FocusMode.date($0.until, calendar) } ?? today)
    }

    private var active: FocusMode? { store.mode }
    private var isEditing: Bool { active != nil && active?.kind == kind }
    private var mode: FocusMode? { kind.map { FocusMode(kind: $0, from: from, until: until) } }
    private var chosen: [StudyPlan.Block] { kind == .exams ? plan.filter { !unwanted.contains($0.id) } : [] }
    private var wakeUps: [FocusEvent] { kind == .vacation ? mode.map { FocusMode.wakeUps(in: store.events, mode: $0, now: now) } ?? [] : [] }
    /// De aquí en adelante, sin pasar de tres meses.
    private var range: ClosedRange<Date> {
        let today = Calendar.current.startOfDay(for: now)
        return today...(Calendar.current.date(byAdding: .day, value: FocusMode.longest, to: today) ?? today)
    }

    var body: some View {
        FocusForm {
            kinds
            if let kind {
                // Lo que se va a agendar se ve antes de aceptarlo: debajo de las fechas lo tapaba el botón.
                if kind == .exams { study }
                dates(kind)
                if !wakeUps.isEmpty { alarms }
                changes(kind)
            }
            if active != nil { ending }
        }
        // Con la letra grande del iPhone el nombre completo no cabe en la barra.
        .focusSheetTitle(dynamicTypeSize.isAccessibilitySize ? "Modos" : "Vacaciones, pruebas o calma")
        .safeAreaInset(edge: .bottom, spacing: 0) { if kind != nil { confirm } }
        .onChange(of: Need(kind: kind, until: until, events: store.events), initial: true) { _, _ in lookForStudy() }
    }

    private struct Need: Equatable { let kind: FocusMode.Kind?, until: Date, events: [FocusEvent] }

    private func lookForStudy() {
        guard kind == .exams else { (exams, plan) = ([], []); return }
        let found = store.studyPlan(until: until, now: now)
        (exams, plan) = (found.exams, found.blocks)
    }

    // MARK: Cuál

    private var kinds: some View {
        Section {
            ForEach(FocusMode.Kind.allCases) { option in
                Button { choose(option) } label: {
                    HStack(spacing: 8) {
                        HStack(spacing: 14) {
                            Image(systemName: option.symbol).font(.body.weight(.light)).foregroundStyle(Theme.Colors.focusAccent).iconColumn(26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.name).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                                Text(option.summary).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        ChoiceMark(isOn: kind == option)
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(option.name). \(option.summary)")
                .accessibilityAddTraits(kind == option ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("mode.\(option.rawValue)")
            }
        } footer: {
            if kind == nil { Text("Por unos días cambia cuánto te escribo y sobre qué. Termina solo.") }
        }
    }

    private func choose(_ option: FocusMode.Kind) {
        guard option != kind else { return }
        let start = active?.kind == option ? active ?? .suggested(option, events: store.events + store.systemEvents, now: now)
            : FocusMode.suggested(option, events: store.events + store.systemEvents, now: now)
        kind = option
        from = FocusMode.date(start.from, .current) ?? now
        until = FocusMode.date(start.until, .current) ?? now
        unwanted = []
        HapticManager.shared.tick()
    }

    // MARK: Cuándo

    private func dates(_ kind: FocusMode.Kind) -> some View {
        Section {
            ChipFlow(spacing: 8) {
                ForEach(FocusMode.lengths(kind, events: store.events + store.systemEvents, now: now)) { length in lengthChip(length) }
            }
            .padding(.vertical, 4)
            DateRow("Desde") {
                DatePicker("Desde", selection: $from, in: range, displayedComponents: .date)
                    .accessibilityIdentifier("mode.from")
            }
            .onChange(of: from) { _, date in if until < date { until = date } }
            DateRow("Hasta") {
                DatePicker("Hasta", selection: $until, in: max(range.lowerBound, min(from, range.upperBound))...range.upperBound, displayedComponents: .date)
                    .accessibilityIdentifier("mode.until")
            }
        } header: {
            Text("Hasta cuándo")
        } footer: {
            let days = mode?.days() ?? 1
            Text(days == 1 ? "Un solo día. Después todo vuelve a como estaba." : "\(days) días, con el último incluido. Después todo vuelve a como estaba.")
        }
    }

    private func lengthChip(_ length: FocusMode.Length) -> some View {
        let isOn = mode.map { ($0.from, $0.until) == (length.from, length.until) } ?? false
        return Button {
            guard let first = FocusMode.date(length.from, .current), let last = FocusMode.date(length.until, .current) else { return }
            (from, until) = (first, last)
            HapticManager.shared.tick()
        } label: {
            Text(length.name).font(.footnote.weight(.medium))
                .foregroundStyle(isOn ? Color.white : Theme.Colors.textPrimary)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(isOn ? Theme.Colors.actionFill : Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .focusTapTarget()
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("mode.length")
    }

    // MARK: Estudiar

    @ViewBuilder private var study: some View {
        Section {
            if exams.isEmpty {
                Text("No veo pruebas en tu agenda para esos días.").foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityIdentifier("mode.exams.none")
                Button("Contarle a Focus cuáles tengo") {
                    dismiss()
                    onTell("Tengo estas pruebas: ")
                }
                .accessibilityIdentifier("mode.exams.tell")
            } else if plan.isEmpty {
                Text(exams.allSatisfy { !StudyPlan.blocks(for: $0, in: store.events + store.systemEvents).isEmpty }
                     ? "Ya tienes ratos para tus pruebas en la agenda." : "No encontré ratos libres antes de tus pruebas.")
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityIdentifier("mode.exams.done")
            } else {
                ForEach(plan) { block in blockRow(block) }
            }
        } header: {
            Text(exams.isEmpty ? "Tus pruebas" : "Ratos para estudiar")
        } footer: {
            if !exams.isEmpty {
                Text("Tus pruebas: \(exams.map { "\($0.title), \(FocusStarterPlanner.dayName($0.startTime, now: now, calendar: .current))" }.joined(separator: "; ")).")
                    .accessibilityIdentifier("mode.exams.list")
            }
        }
    }

    private func blockRow(_ block: StudyPlan.Block) -> some View {
        let wanted = !unwanted.contains(block.id)
        let when = FocusDesk.span(block.slot.start, block.slot.end, now: now, calendar: .current)
        return Button {
            if wanted { unwanted.insert(block.id) } else { unwanted.remove(block.id) }
            HapticManager.shared.tick()
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(block.title).foregroundStyle(Theme.Colors.textPrimary)
                    Text(when).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                ChoiceMark(isOn: wanted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(block.title). \(when)")
        .accessibilityAddTraits(wanted ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("mode.block")
    }

    // MARK: Lo demás

    private var alarms: some View {
        Section {
            Toggle("Sin despertador esos días", isOn: $dropsWakeUps).accessibilityIdentifier("mode.wakeUps")
        } footer: {
            Text(wakeUps.count == 1 ? "Quita de tu agenda el despertador que tienes puesto. Puedes deshacerlo."
                 : "Quita de tu agenda los \(wakeUps.count) despertadores que tienes puestos. Puedes deshacerlo.")
        }
    }

    private func changes(_ kind: FocusMode.Kind) -> some View {
        Section("Mientras dure") {
            ForEach(Self.changes(kind, summary: store.settings.morningSummaryOn, waiting: waiting, next: nextAlert), id: \.text) { change in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: change.symbol).font(.footnote).foregroundStyle(Theme.Colors.focusAccent).iconColumn(22).accessibilityHidden(true)
                    Text(change.text).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Las tareas que van a esperar.
    private var waiting: Int { store.tasks.filter { !$0.done }.count }

    /// «Dentista», el jueves a las 10:00: lo primero que va a avisar igual, con sus propios datos.
    private var nextAlert: String? {
        guard let mode, let first = FocusMode.date(mode.from, .current) else { return nil }
        let start = max(first, now), standard = store.settings.eventAlerts.offsets
        let next = store.events.filter { event in
            event.startTime > start && mode.covers(event.startTime) && event.status != .done && event.status != .cancelled && !event.alertOffsets(standard: standard).isEmpty
        }.min { $0.startTime < $1.startTime }
        return next.map { "«\($0.title)», \(FocusStarterPlanner.dayName($0.startTime, now: now, calendar: .current)) \(NotificationCopy.atClock($0.startTime))" }
    }

    struct Change { let symbol: String; let text: String }

    static func changes(_ kind: FocusMode.Kind, summary: Bool, waiting: Int = 0, next: String? = nil) -> [Change] {
        let alerts = Change(symbol: "bell", text: "Tus recordatorios y alarmas llegan igual." + (next.map { " Lo primero: \($0)." } ?? ""))
        switch kind {
        case .vacation:
            let tasks = waiting == 0 ? "Las tareas esperan" : waiting == 1 ? "Tu tarea espera" : "Tus \(waiting) tareas esperan"
            return [Change(symbol: "checkmark.circle", text: "\(tasks) en su pestaña: no te propongo ninguna, ni metas."),
                    summary ? Change(symbol: "sun.max", text: OwnClock.show("El resumen de la mañana llega desde las 10:00, y solo si hay algo.", certain: true)) : nil,
                    Change(symbol: "bubble.left", text: "Te escribo una vez al día como máximo, para disfrutar tus planes."), alerts].compactMap { $0 }
        case .exams:
            return [Change(symbol: "book", text: "Si falta un rato para una prueba, te lo propongo."),
                    Change(symbol: "flag", text: "Tus metas y tus costumbres esperan."),
                    Change(symbol: "bubble.left", text: "Te escribo una vez al día como máximo, sobre tus pruebas."), alerts]
        case .calm:
            return [Change(symbol: "bubble.left", text: "No te escribo ni te propongo nada, salvo que me hables."), alerts]
        }
    }

    private var ending: some View {
        Section {
            Button("Terminar ahora", role: .destructive) {
                store.endMode()
                dismiss()
            }
            .accessibilityIdentifier("mode.end")
        }
    }

    // MARK: Empezar

    private var confirm: some View {
        Button(confirmLabel) {
            guard let mode, store.startMode(mode, study: chosen, droppingWakeUps: dropsWakeUps && !wakeUps.isEmpty) else { return }
            dismiss()
        }
        .buttonStyle(FocusPrimaryButtonStyle())
        .accessibilityIdentifier("mode.start")
        .padding(.horizontal, 20).padding(.vertical, 10)
        .focusBottomFade()
    }

    private var confirmLabel: String {
        switch chosen.count {
        case 0:
            guard !isEditing, let mode, let last = FocusMode.date(mode.until, .current) else { return isEditing ? "Guardar" : "Empezar" }
            return "Empezar, hasta \(FocusStarterPlanner.dayName(last, now: now, calendar: .current))"
        case 1: return "\(isEditing ? "Guardar" : "Empezar") y agendar 1 rato"
        default: return "\(isEditing ? "Guardar" : "Empezar") y agendar \(chosen.count) ratos"
        }
    }
}

/// El modo puesto. Al tocarlo se cambia la fecha o se termina.
struct ModeChip: View {
    let mode: FocusMode
    let surface: String
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 7) {
                Image(systemName: mode.kind.symbol).font(.caption).accessibilityHidden(true)
                Text(mode.label(now: NovaResponder.referenceNow)).font(.footnote.weight(.medium)).multilineTextAlignment(.leading)
            }
            .foregroundStyle(Theme.Colors.focusAccent)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Theme.Colors.surface.opacity(0.7), in: Capsule())
            .focusTapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityHint("Cambia la fecha o termina este modo")
        .accessibilityIdentifier("\(surface).mode")
    }
}

/// Lo que Focus ofrece al ver venir unas vacaciones o varias pruebas, y al volver. En la pestaña Focus y, si ya es hoy, en Hoy.
enum ModeHint: Equatable {
    /// Volvió de vacaciones, y tantas tareas esperaron.
    case back(Int)
    case offer(ModeBook.Offer)

    @MainActor static func current(_ store: FocusDataStore, onlyToday: Bool = false, now: Date = NovaResponder.referenceNow) -> ModeHint? {
        let waiting = store.tasksAfterVacation(now: now)
        if waiting > 0 { return .back(waiting) }
        return store.modeOffer(now: now).flatMap { !onlyToday || $0.isForToday ? .offer($0) : nil }
    }

    var id: String {
        switch self {
        case .back: return "back"
        case .offer(let offer): return offer.id
        }
    }
}

struct ModeCard: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let hint: ModeHint
    let surface: String
    var fold: Fold?
    var isFramed = true
    var now = NovaResponder.referenceNow

    var body: some View {
        switch hint {
        case .back(let waiting):
            card("sun.horizon", "Volviste de vacaciones",
                 waiting == 1 ? "Hay una tarea que te esperó. ¿Le busco un rato esta semana?" : "Hay \(waiting) tareas que te esperaron. ¿Las reparto en esta semana?",
                 action: waiting == 1 ? "Buscarle un rato" : "Repartirlas") {
                store.forgetVacation()
                nav.answer(.say("Volví de vacaciones. Reparte en esta semana mis tareas atrasadas"))
            } onDismiss: { store.forgetVacation() }
        case .offer(let offer):
            card(offer.mode.kind.symbol, offer.title, offer.detail, action: offer.action) { nav.openModes(offer.mode) } onDismiss: { store.declineMode(offer, now: now) }
        }
    }

    private func card(_ symbol: String, _ title: String, _ detail: String, action: String, onAct: @escaping () -> Void, onDismiss: @escaping () -> Void) -> some View {
        OfferPanel(title: title, detail: detail, identifier: "\(surface).mode.offer", fold: fold, isFramed: isFramed) {
            Image(systemName: symbol)
        } content: {
            OfferColumn {
                OfferActions(main: .init(title: action, identifier: "\(surface).mode.offer.act", act: onAct),
                             other: .init(title: "Ahora no", identifier: "\(surface).mode.offer.dismiss") {
                                 withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { onDismiss() }
                             })
            }
        }
    }
}
