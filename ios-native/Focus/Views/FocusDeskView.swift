import SwiftUI

/// La portada de la pestaña Focus: qué hay para decidir, sus encargos, qué averiguó y qué sigue de cerca.
/// La conversación queda a un toque.
struct FocusDeskView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @EnvironmentObject private var nav: NavigationCoordinator
    @ObservedObject private var memory = NovaMemoryStore.shared
    @ObservedObject private var sessions = FocusSessionCenter.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    /// Lo que necesita el nombre de una página para que se entienda cuál es.
    @ScaledMetric(relativeTo: .footnote) private var sourceRoom: CGFloat = 130
    let canAsk: Bool
    /// La respuesta llegó mientras miraba esta página.
    let showsReply: Bool
    let onPick: (FocusStarter) -> Void
    let onAsk: (String) -> Void
    /// Avisa cuando las sugerencias están en la página: la barra no las repite.
    var onOffering: (Bool) -> Void = { _ in }
    /// Se arma al cambiar algo, no con cada letra que se escribe en la barra.
    @State private var content: Content?
    @State private var turn = 0
    @State private var minute = Self.thisMinute
    @State private var movingHour: Choice?

    static let top = "desk.top"

    struct Choice: Identifiable, Equatable {
        let initiative: HilanteInitiative
        let decision: FocusDesk.Decision
        var id: String { decision.id }
    }

    private struct Content: Equatable {
        var choices: [Choice] = []
        var birthdays: [Birthdays.Next] = []
        var notes: [DayNote] = []
        var schedulable: Set<UUID> = []
        var followed: [FocusDesk.Followed] = []
        var isQuiet: Bool { choices.isEmpty && birthdays.isEmpty && notes.isEmpty }
    }

    private static var thisMinute: Int { Int(NovaResponder.referenceNow.timeIntervalSince1970 / 60) }
    private var key: DeskKey { DeskKey(store, memories: memory.activeMemories, minute: minute) }

    private var showsFeedback: Bool {
        showsReply || store.isNovaTyping || store.novaPendingProposal != nil || store.novaErrorMessage != nil
            || store.novaAccountGateText != nil || store.cityOffer != nil || store.placeAwaiting != nil
    }

    var body: some View {
        let content = content ?? make()
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                #if DEBUG
                HilanteQABadge()
                #endif
                heading(content).id(Self.top)
                if let session = store.focusSession { SessionCard(session: session) { nav.openSession() } }
                if showsFeedback { NovaFeedbackView(showLatestReply: showsReply, tab: .nova) }
                if !canAsk, store.novaAccountGateText == nil { AccountInvitation() }
                ModeOffers(surface: "desk")
                if !content.choices.isEmpty { decide(content.choices) }
                if !content.birthdays.isEmpty { prepare(content.birthdays) }
                if canAsk || !store.errands.isEmpty { ErrandsSection(onAsk: onAsk).id(ErrandsSection.anchor) }
                if !content.notes.isEmpty { findings(content) }
                else if store.offersDayNotes, canAsk { DayNotesInvitation(surface: "desk") }
                following(content.followed)
                if content.isQuiet { starters }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .modifier(ReadableTitleBar())
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: key, initial: true) { _, _ in
            let next = make()
            if next != self.content { self.content = next }
        }
        .onChange(of: content.isQuiet, initial: true) { _, quiet in onOffering(quiet) }
        // Lo que se propone depende de la hora: se vuelve a mirar al llegar a la pestaña y a cada minuto. Volver después de
        // un rato mostraba primero lo de antes, con ratos que ya habían pasado.
        .onAppear { minute = Self.thisMinute }
        .onReturn { minute = Self.thisMinute }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                minute = Self.thisMinute
            }
        }
        .modifier(OtherTimeSheet(choice: $movingHour) { choice, slot in resolve(choice, accepting: true, at: slot) })
    }

    private func make() -> Content {
        let now = NovaResponder.referenceNow, agenda = store.events + store.systemEvents
        let goals = store.goalProgress()
        let notes = FocusDesk.notes(store.dayNotes.notes, opinions: store.dayNotes.opinions ?? [], now: now)
        // El de hoy se saluda en Hoy.
        let coming = Array(store.birthdaysDue(now: now).filter { $0.days > 0 }.prefix(2))
        return Content(
            choices: store.isNovaTyping ? [] : store.deskProposals(now: now).compactMap { initiative in
                FocusDesk.decision(initiative, tasks: store.tasks, events: agenda, goals: goals, rest: store.rest, standardAlerts: store.settings.eventAlerts.offsets, now: now)
                    .map { Choice(initiative: initiative, decision: $0) }
            },
            birthdays: coming,
            notes: notes,
            schedulable: Set(notes.filter { FocusDesk.canSchedule($0, events: agenda, now: now) }.map(\.id)),
            followed: FocusDesk.followed(
                birthdays: Birthdays.upcoming(store.birthdayBook.people, now: now), shown: Set(coming.map(\.person.id)), goals: goals,
                topics: store.settings.novaMemoryEnabled ? FollowedTopics.all(memory.activeMemories) : [],
                seen: store.dayNotes.topicsSeen ?? [:], topicsPaused: !store.dayNotesOn, now: now))
    }

    // MARK: El saludo

    private func heading(_ content: Content) -> some View {
        let text = FocusDesk.summary(decisions: content.choices.count, birthdays: content.birthdays.count, errands: store.errands, notes: content.notes, follows: !content.followed.isEmpty)
        return VStack(alignment: .leading, spacing: 6) {
            TurningText(text.title).focusScreenTitle()
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("desk.title")
            TurningText(text.detail).font(.body).foregroundStyle(Theme.Colors.textSecondary)
            if let mode = store.mode { ModeChip(mode: mode, surface: "desk") { nav.openModes(mode) }.padding(.top, 4) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func title(_ text: String) -> some View {
        Text(text).focusSectionTitle()
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private static let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    // MARK: Decide

    private func decide(_ choices: [Choice]) -> some View {
        let index = turn % choices.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                title("Decide")
                Spacer(minLength: 8)
                if choices.count > 1 {
                    Button { withAnimation(change) { turn = index + 1 } } label: {
                        HStack(spacing: 5) {
                            TurningText("\(index + 1) de \(choices.count)").monospacedDigit()
                            Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                        }
                        .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .focusTapTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Propuesta \(index + 1) de \(choices.count)")
                    .accessibilityHint("Muestra la siguiente")
                    .accessibilityIdentifier("desk.next")
                }
            }
            DecisionCard(choice: choices[index], surface: "desk", onMove: { movingHour = choices[index] }) { resolve(choices[index], accepting: $0) }
                .id(choices[index].id)
                .transition(reduceMotion ? .opacity : .page(from: .offset(x: 40)))
        }
    }

    private var change: Animation? { reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88) }

    private func resolve(_ choice: Choice, accepting: Bool, at slot: DateInterval? = nil) {
        withAnimation(change) {
            if !store.decide(choice.initiative, accepting: accepting, at: slot) {
                toast.show(.warning("Eso ya cambió. Abajo te dejo lo que hay ahora."))
            }
            content = make()
        }
    }

    // MARK: Cumpleaños que vienen

    private func prepare(_ birthdays: [Birthdays.Next]) -> some View {
        VStack(spacing: 10) {
            ForEach(birthdays, id: \.person.id) { next in
                BirthdayCard(next: next, surface: "desk") { onAsk(Birthdays.question(next)) } onDone: {
                    withAnimation(change) {
                        store.settleBirthday(next, now: NovaResponder.referenceNow)
                        content = make()
                    }
                }
            }
        }
    }

    // MARK: Te averigüé

    private func findings(_ content: Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            title(FocusDesk.notesTitle(content.notes))
            VStack(spacing: 0) {
                ForEach(Array(content.notes.enumerated()), id: \.element.id) { index, note in
                    if index > 0 { FocusDivider.row(54) }
                    finding(note, canSchedule: canAsk && content.schedulable.contains(note.id))
                }
            }
            .focusPanel()
        }
    }

    private func finding(_ note: DayNote, canSchedule: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: note.source == nil ? "text.bubble" : "magnifyingglass")
                .font(.body).foregroundStyle(Theme.Colors.focusAccent)
                .iconColumn().padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(note.text.ownClock)
                    .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                    .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
                    .accessibilityIdentifier("desk.note")
                // Juntos si el nombre de la página alcanza a leerse; si no, uno debajo del otro.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        if let source = note.source { WebSourceLink(source: source).frame(idealWidth: sourceRoom, maxWidth: .infinity, alignment: .leading) }
                        else { Spacer(minLength: 0) }
                        if canSchedule { schedule(note) }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        if let source = note.source { WebSourceLink(source: source) }
                        if canSchedule { schedule(note) }
                    }
                }
                NoteOpinionBar(noteID: note.id)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 6)
        .contextMenu {
            Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) { openURL(HilanteReport.mailURL(for: note.text)) }
        }
    }

    private func schedule(_ note: DayNote) -> some View {
        Button { onAsk(FocusDesk.scheduleRequest(note)) } label: { Text("Agendar").deskPill() }
            .buttonStyle(.plain)
            .accessibilityIdentifier("desk.note.schedule")
    }

    // MARK: Sigo de cerca

    private func following(_ items: [FocusDesk.Followed]) -> some View {
        let missing = FocusDesk.missing(items)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                title("Sigo de cerca")
                if items.isEmpty {
                    Text("Elige algo y me encargo de estar pendiente.").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(spacing: 0) {
                if items.isEmpty {
                    ForEach(missing) { page in
                        if page != missing.first { FocusDivider.row(54) }
                        row(page, symbol: page.symbol, title: page.invitation.title, detail: page.invitation.detail)
                            .accessibilityIdentifier("desk.add.\(page.rawValue)")
                    }
                } else {
                    ForEach(items) { item in
                        if item != items.first { FocusDivider.row(54) }
                        row(item.page, symbol: item.symbol, title: item.title, detail: item.detail)
                            .accessibilityIdentifier("desk.followed.\(item.page.rawValue)")
                    }
                }
            }
            .focusPanel()
            if !items.isEmpty, !missing.isEmpty {
                ChipFlow(spacing: 8) {
                    ForEach(missing) { page in
                        NavigationLink(value: page) {
                            Label(page.invitation.title, systemImage: "plus")
                                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                                .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 44)
                                .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.Colors.border, lineWidth: 1))
                                .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Agregar \(page.invitation.title.lowercased())")
                        .accessibilityIdentifier("desk.add.\(page.rawValue)")
                    }
                }
            }
        }
    }

    private func row(_ page: FocusDesk.Page, symbol: String, title: String, detail: String) -> some View {
        NavigationLink(value: page) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.body).foregroundStyle(Theme.Colors.focusAccent)
                    .iconColumn().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    Text(detail).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    // MARK: Pídeme

    /// Cuando no hay nada que decidir ni que contar, la página no queda vacía.
    @ViewBuilder private var starters: some View {
        if canAsk {
            VStack(alignment: .leading, spacing: 12) {
                title("Puedes pedirme")
                FocusStartersView(style: .cards, onPick: onPick)
            }
        } else if !store.sessionEnded {
            FocusStartersView(style: .cards, onlyKnow: true, onPick: onPick)
        }
    }
}

/// Una propuesta para decidir de un vistazo, en la pestaña Focus y en Hoy si el día está libre.
struct DecisionCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
    let choice: FocusDeskView.Choice
    /// «desk» o «today».
    let surface: String
    let onMove: () -> Void
    let onResolve: (Bool) -> Void

    private static let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        let decision = choice.decision
        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(decision.title).font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                if let when = decision.when {
                    Text(when).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                }
                if let why = decision.why {
                    Text(why).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("\(surface).decision")
            // En una fila mientras las palabras quepan enteras. Con la letra grande, «Agendar» se partía en dos.
            if dynamicTypeSize.isAccessibilitySize { buttons(decision, stacked: true) } else {
                ViewThatFits(in: .horizontal) {
                    buttons(decision, stacked: false)
                    buttons(decision, stacked: true)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // En Hoy es una tarjeta más: el botón ya dice que hay algo que decidir.
            if surface == "today" { FocusPanel() } else {
                Self.shape.fill(Theme.Colors.surface).overlay(Self.shape.strokeBorder(Theme.Colors.actionGradient.opacity(0.6), lineWidth: 1.2))
            }
        }
        .contextMenu {
            Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                openURL(HilanteReport.mailURL(for: choice.initiative.message))
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func buttons(_ decision: FocusDesk.Decision, stacked: Bool) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button(decision.action) { onResolve(true) }
                .buttonStyle(FocusPrimaryButtonStyle())
                .lineLimit(stacked ? nil : 1)
                .accessibilityIdentifier("\(surface).accept")
            if decision.slot != nil {
                Button { onMove() } label: { Text("Otra hora").focusQuietPill(wide: stacked) }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityIdentifier("\(surface).otherTime")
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

/// «Otra hora» para lo que se está decidiendo.
struct OtherTimeSheet: ViewModifier {
    @EnvironmentObject private var store: FocusDataStore
    @Binding var choice: FocusDeskView.Choice?
    let onPick: (FocusDeskView.Choice, DateInterval) -> Void

    func body(content: Content) -> some View {
        content.sheet(item: $choice) { choice in
            SlotSheet(title: choice.decision.title, heading: "Otra hora", start: choice.decision.slot?.start ?? NovaResponder.referenceNow,
                      duration: choice.decision.slot?.duration ?? 0, options: options(choice)) { slot in
                self.choice = nil
                onPick(choice, slot)
            }
        }
    }

    private func options(_ choice: FocusDeskView.Choice) -> [DateInterval] {
        guard let slot = choice.decision.slot else { return [] }
        let days = FreeTime.days(events: store.events + store.systemEvents, tasks: [], about: store.aboutMe, now: NovaResponder.referenceNow, calendar: .current)
        return FocusDesk.otherTimes(slot, days: days)
    }
}

/// Todo lo que cambia lo que Focus tiene para decidir o contar.
struct DeskKey: Equatable {
    let tasks: [FocusTask], events: [FocusEvent], phone: [FocusEvent], initiatives: [HilanteInitiative]
    let notes: DayNoteBook, goals: GoalBook, birthdays: BirthdayBook, modes: ModeBook, memories: [NovaMemory], settings: AppSettings
    let isBusy: Bool, minute: Int

    @MainActor init(_ store: FocusDataStore, memories: [NovaMemory], minute: Int) {
        (tasks, events, phone, initiatives) = (store.tasks, store.events, store.systemEvents, store.hilanteInitiatives)
        (notes, goals, birthdays, modes) = (store.dayNotes, store.goalBook, store.birthdayBook, store.modeBook)
        (self.memories, settings, self.minute) = (memories, store.settings, minute)
        isBusy = store.isNovaTyping || store.novaPendingProposal != nil
    }
}

extension View {
    /// Una acción dentro de una tarjeta de la portada: se ve chica y se toca entera.
    func deskPill() -> some View {
        font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 14).frame(minHeight: 34)
            .background(Theme.Colors.focusAccentSoft, in: Capsule())
            .padding(.vertical, 5).contentShape(Rectangle())
    }
}

/// Quien entró sin cuenta ve, antes de escribir, qué falta y cómo resolverlo: no se entera por un error.
struct AccountInvitation: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.focusSignIn) private var focusSignIn

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(store.sessionEnded ? "Entra otra vez a tu cuenta" : "La conversación necesita tu cuenta",
                  systemImage: store.sessionEnded ? "person.crop.circle.badge.exclamationmark" : "person.crop.circle.badge.plus")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
            Text(store.sessionEnded ? "Tu sesión se cerró. Tus cosas siguen aquí, con sus avisos. Entras con un código que llega a tu correo."
                 : "Es gratis y entras con un código que llega a tu correo. Mientras tanto puedes crear tareas y eventos a mano en Hoy, Tareas y Agenda.")
                .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(store.sessionEnded ? SessionEndedCard.action : "Crear cuenta o iniciar sesión") { focusSignIn() }
                .buttonStyle(FocusPrimaryButtonStyle())
                .accessibilityIdentifier("nova.signIn")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nova.accountInvitation")
    }
}
