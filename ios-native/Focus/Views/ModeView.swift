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
    private var mode: FocusMode? { kind.map { FocusMode(kind: $0, from: $0 == .vacation || isEditing ? from : now, until: until) } }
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
                dates(kind)
                if kind == .exams { study }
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
                    HStack(spacing: 14) {
                        Image(systemName: option.symbol).font(.body).foregroundStyle(Theme.Colors.focusAccent).iconColumn(26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.name).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                            Text(option.summary).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: kind == option ? "checkmark.circle.fill" : "circle").font(.title3)
                            .foregroundStyle(kind == option ? Theme.Colors.focusAccent : Theme.Colors.textTertiary)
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
            if kind == .vacation {
                DateRow("Desde") {
                    DatePicker("Desde", selection: $from, in: range, displayedComponents: .date)
                        .accessibilityIdentifier("mode.from")
                }
                .onChange(of: from) { _, date in if until < date { until = date } }
            }
            DateRow("Hasta") {
                DatePicker("Hasta", selection: $until, in: max(range.lowerBound, kind == .vacation ? min(from, range.upperBound) : range.lowerBound)...range.upperBound,
                           displayedComponents: .date)
                    .accessibilityIdentifier("mode.until")
            }
        } footer: {
            Text("Ese día incluido. Después todo vuelve a como estaba.")
        }
    }

    // MARK: Estudiar

    @ViewBuilder private var study: some View {
        Section {
            if exams.isEmpty {
                Text("No veo pruebas en tu agenda hasta ese día.").foregroundStyle(Theme.Colors.textSecondary)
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
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(block.title).foregroundStyle(Theme.Colors.textPrimary)
                    Text(when).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: wanted ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(wanted ? Theme.Colors.focusAccent : Theme.Colors.textTertiary)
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
            ForEach(Self.changes(kind, summary: store.settings.morningSummaryOn), id: \.text) { change in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: change.symbol).font(.footnote).foregroundStyle(Theme.Colors.focusAccent).iconColumn(22).accessibilityHidden(true)
                    Text(change.text).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    struct Change { let symbol: String; let text: String }

    static func changes(_ kind: FocusMode.Kind, summary: Bool) -> [Change] {
        let alerts = Change(symbol: "bell", text: "Tus recordatorios y alarmas llegan igual.")
        switch kind {
        case .vacation:
            return [Change(symbol: "checkmark.circle", text: "Las tareas esperan en su pestaña: no te propongo ninguna, ni metas."),
                    summary ? Change(symbol: "sun.max", text: "El resumen de la mañana llega desde las 10:00, y solo si hay algo.") : nil,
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
        case 0: return isEditing ? "Guardar" : "Empezar"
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
struct ModeOffers: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let surface: String
    var onlyToday = false
    var now = NovaResponder.referenceNow

    var body: some View {
        let waiting = store.tasksAfterVacation(now: now)
        if waiting > 0 {
            ModeCard(symbol: "sun.horizon", title: "Volviste de vacaciones",
                     detail: waiting == 1 ? "Hay una tarea que te esperó. ¿Le busco un rato esta semana?" : "Hay \(waiting) tareas que te esperaron. ¿Las reparto en esta semana?",
                     action: waiting == 1 ? "Buscarle un rato" : "Repartirlas", surface: surface) {
                store.forgetVacation()
                nav.answer(.say("Volví de vacaciones. Reparte en esta semana mis tareas atrasadas"))
            } onDismiss: {
                withAnimation(change) { store.forgetVacation() }
            }
        } else if let offer = store.modeOffer(now: now), !onlyToday || offer.isForToday {
            ModeCard(symbol: offer.mode.kind.symbol, title: offer.title, detail: offer.detail, action: offer.action, surface: surface) {
                nav.openModes(offer.mode)
            } onDismiss: {
                withAnimation(change) { store.declineMode(offer, now: now) }
            }
        }
    }

    private var change: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.25) }
}

struct ModeCard: View {
    let symbol: String
    let title: String
    let detail: String
    let action: String
    let surface: String
    let onAct: () -> Void
    let onDismiss: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 18))
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.Colors.focusAccent).iconColumn(28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityIdentifier("\(surface).mode.offer")
                Text(detail).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                layout {
                    Button(action: onAct) { Text(action).focusTapTarget() }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("\(surface).mode.offer.act")
                    Button(action: onDismiss) { Text("Ahora no").focusTapTarget() }
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityIdentifier("\(surface).mode.offer.dismiss")
                }
                .buttonStyle(.borderless)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        // Los botones ya traen su propio aire abajo.
        .padding([.top, .horizontal], 16).padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
    }
}
