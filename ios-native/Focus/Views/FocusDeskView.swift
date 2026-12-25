import SwiftUI

/// La portada de la pestaña Focus: qué hay para decidir, qué averiguó y qué sigue de cerca.
/// La conversación queda a un toque.
struct FocusDeskView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @ObservedObject private var memory = NovaMemoryStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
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
    @State private var minute = 0
    @State private var movingHour: Choice?

    static let top = "desk.top"

    struct Choice: Identifiable, Equatable {
        let initiative: HilanteInitiative
        let decision: FocusDesk.Decision
        var id: String { decision.id }
    }

    private struct Content: Equatable {
        var choices: [Choice] = []
        var notes: [DayNote] = []
        var schedulable: Set<UUID> = []
        var followed: [FocusDesk.Followed] = []
        var isQuiet: Bool { choices.isEmpty && notes.isEmpty }
    }

    /// Todo lo que cambia esta página.
    private struct Key: Equatable {
        let tasks: [FocusTask], events: [FocusEvent], phone: [FocusEvent], initiatives: [HilanteInitiative]
        let notes: DayNoteBook, goals: GoalBook, birthdays: BirthdayBook, memories: [NovaMemory], settings: AppSettings
        let isBusy: Bool, minute: Int
    }

    private var key: Key {
        Key(tasks: store.tasks, events: store.events, phone: store.systemEvents, initiatives: store.hilanteInitiatives,
            notes: store.dayNotes, goals: store.goalBook, birthdays: store.birthdayBook, memories: memory.activeMemories, settings: store.settings,
            isBusy: store.isNovaTyping || store.novaPendingProposal != nil, minute: minute)
    }

    private var showsFeedback: Bool {
        showsReply || store.isNovaTyping || store.novaPendingProposal != nil || store.novaErrorMessage != nil
            || store.novaAccountGateText != nil || store.cityOffer != nil
    }

    var body: some View {
        let content = content ?? make()
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                #if DEBUG
                HilanteQABadge()
                #endif
                heading(content).id(Self.top)
                if showsFeedback { NovaFeedbackView(showLatestReply: showsReply, tab: .nova) }
                if !canAsk, store.novaAccountGateText == nil { AccountInvitation() }
                if !content.choices.isEmpty { decide(content.choices) }
                if !content.notes.isEmpty { findings(content) }
                else if store.offersDayNotes, canAsk { DayNotesInvitation(surface: "desk") }
                following(content.followed)
                if content.isQuiet { starters }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: key, initial: true) { _, _ in
            let next = make()
            if next != self.content { self.content = next }
        }
        .onChange(of: content.isQuiet, initial: true) { _, quiet in onOffering(quiet) }
        .task {
            // Lo que se propone depende de la hora: al pasar, se vuelve a mirar.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                minute += 1
            }
        }
        .sheet(item: $movingHour) { choice in
            OtherTimeSheet(decision: choice.decision, options: otherTimes(choice)) { slot in
                movingHour = nil
                resolve(choice, accepting: true, at: slot)
            }
        }
    }

    private func make() -> Content {
        let now = NovaResponder.referenceNow, agenda = store.events + store.systemEvents
        let goals = store.goalProgress()
        let notes = FocusDesk.notes(store.dayNotes.notes, opinions: store.dayNotes.opinions ?? [], now: now)
        return Content(
            choices: store.isNovaTyping ? [] : store.deskProposals(now: now).compactMap { initiative in
                FocusDesk.decision(initiative, tasks: store.tasks, events: agenda, goals: goals, now: now).map { Choice(initiative: initiative, decision: $0) }
            },
            notes: notes,
            schedulable: Set(notes.filter { FocusDesk.canSchedule($0, events: agenda, now: now) }.map(\.id)),
            followed: FocusDesk.followed(
                birthdays: Birthdays.upcoming(store.birthdayBook.people, now: now), goals: goals,
                topics: store.settings.novaMemoryEnabled ? FollowedTopics.all(memory.activeMemories) : [],
                seen: store.dayNotes.topicsSeen ?? [:], topicsPaused: !store.dayNotesOn, now: now))
    }

    // MARK: El saludo

    private func heading(_ content: Content) -> some View {
        let text = FocusDesk.summary(decisions: content.choices.count, notes: content.notes, follows: !content.followed.isEmpty)
        return VStack(alignment: .leading, spacing: 6) {
            Text(text.title).font(.largeTitle.weight(.bold)).foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("desk.title")
            Text(text.detail).font(.body).foregroundStyle(Theme.Colors.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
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
                            Text("\(index + 1) de \(choices.count)")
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
            card(choices[index])
                .id(choices[index].id)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .offset(x: 40).combined(with: .opacity), removal: .offset(x: -40).combined(with: .opacity)))
        }
    }

    private var change: Animation? { reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88) }

    private func card(_ choice: Choice) -> some View {
        let decision = choice.decision, stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 8))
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
            .accessibilityIdentifier("desk.decision")
            layout {
                Button(decision.action) { resolve(choice, accepting: true) }
                    .buttonStyle(FocusPrimaryButtonStyle())
                    .lineLimit(stacked ? nil : 2).minimumScaleFactor(0.8)
                    .accessibilityIdentifier("desk.accept")
                if decision.slot != nil {
                    Button { movingHour = choice } label: { Text("Otra hora").focusQuietPill(wide: stacked) }
                        .buttonStyle(.plain)
                        .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                        .accessibilityIdentifier("desk.otherTime")
                }
                Button { resolve(choice, accepting: false) } label: {
                    if stacked { Text("Ahora no").focusQuietPill(wide: true) }
                    else { Image(systemName: "xmark").font(.footnote.weight(.semibold)).focusQuietPill(wide: false) }
                }
                .buttonStyle(.plain)
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                .accessibilityLabel("Ahora no")
                .accessibilityIdentifier("desk.dismiss")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Colors.surface, in: Self.shape)
        .overlay(Self.shape.strokeBorder(Theme.Colors.actionGradient.opacity(0.6), lineWidth: 1.2))
        .contextMenu {
            Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                openURL(HilanteReport.mailURL(for: choice.initiative.message))
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func resolve(_ choice: Choice, accepting: Bool, at slot: DateInterval? = nil) {
        withAnimation(change) {
            if !store.decide(choice.initiative, accepting: accepting, at: slot) {
                toast.show(.warning("Eso ya cambió. Abajo te dejo lo que hay ahora."))
            }
            content = make()
        }
    }

    private func otherTimes(_ choice: Choice) -> [DateInterval] {
        guard let slot = choice.decision.slot else { return [] }
        let days = FreeTime.days(events: store.events + store.systemEvents, tasks: [], about: store.aboutMe, now: NovaResponder.referenceNow, calendar: .current)
        return FocusDesk.otherTimes(slot, days: days)
    }

    // MARK: Te averigüé

    private func findings(_ content: Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            title(FocusDesk.notesTitle(content.notes))
            VStack(spacing: 0) {
                ForEach(Array(content.notes.enumerated()), id: \.element.id) { index, note in
                    if index > 0 { Divider().padding(.leading, 54) }
                    finding(note, canSchedule: canAsk && content.schedulable.contains(note.id))
                }
            }
            .background(Theme.Colors.surface.opacity(0.85), in: Self.shape)
        }
    }

    private func finding(_ note: DayNote, canSchedule: Bool) -> some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let row = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 12))
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: note.source == nil ? "text.bubble" : "magnifyingglass")
                .font(.body).foregroundStyle(Theme.Colors.focusAccent)
                .frame(width: 24).padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(note.text)
                    .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                    .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
                    .accessibilityIdentifier("desk.note")
                row {
                    if let source = note.source { WebSourceLink(source: source) }
                    if canSchedule {
                        if !stacked { Spacer(minLength: 0) }
                        Button { onAsk(FocusDesk.scheduleRequest(note)) } label: { Text("Agendar").deskPill() }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("desk.note.schedule")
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
                        if page != missing.first { Divider().padding(.leading, 54) }
                        row(page, symbol: page.symbol, title: page.invitation.title, detail: page.invitation.detail)
                            .accessibilityIdentifier("desk.add.\(page.rawValue)")
                    }
                } else {
                    ForEach(items) { item in
                        if item != items.first { Divider().padding(.leading, 54) }
                        row(item.page, symbol: item.symbol, title: item.title, detail: item.detail)
                            .accessibilityIdentifier("desk.followed.\(item.page.rawValue)")
                    }
                }
            }
            .background(Theme.Colors.surface.opacity(0.85), in: Self.shape)
            if !items.isEmpty, !missing.isEmpty {
                ChipFlow(spacing: 8) {
                    ForEach(missing) { page in
                        NavigationLink(value: page) {
                            Label(page.invitation.title, systemImage: "plus")
                                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                                .padding(.horizontal, 14).frame(minHeight: 44)
                                .background(Theme.Colors.surface, in: Capsule())
                                .overlay(Capsule().strokeBorder(Theme.Colors.border, lineWidth: 1))
                                .contentShape(Capsule())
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
                    .frame(width: 24).accessibilityHidden(true)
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

/// Los próximos ratos libres para lo mismo, o el día y la hora que elija la persona.
private struct OtherTimeSheet: View {
    let decision: FocusDesk.Decision
    let options: [DateInterval]
    let onPick: (DateInterval) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Date

    init(decision: FocusDesk.Decision, options: [DateInterval], onPick: @escaping (DateInterval) -> Void) {
        self.decision = decision
        self.options = options
        self.onPick = onPick
        _chosen = State(initialValue: decision.slot?.start ?? NovaResponder.referenceNow)
    }

    private var duration: TimeInterval { decision.slot?.duration ?? 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(decision.title).font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                }
                .listSectionSpacing(.compact)
                if !options.isEmpty {
                    Section("Ratos libres") {
                        ForEach(options, id: \.start) { slot in
                            Button { onPick(slot) } label: {
                                HStack {
                                    Text(FocusDesk.span(slot.start, duration > 0 ? slot.end : nil, now: NovaResponder.referenceNow, calendar: .current))
                                        .foregroundStyle(Theme.Colors.textPrimary)
                                    Spacer(minLength: 8)
                                    Text("Agendar").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("desk.slot")
                        }
                    }
                }
                Section("Otro momento") {
                    DatePicker("Día y hora", selection: $chosen, in: NovaResponder.referenceNow..., displayedComponents: [.date, .hourAndMinute])
                        .accessibilityIdentifier("desk.picker")
                    Button("Agendar a esa hora") { onPick(DateInterval(start: chosen, duration: duration)) }
                        .disabled(chosen <= NovaResponder.referenceNow)
                        .accessibilityIdentifier("desk.pick")
                }
            }
            .navigationTitle("Otra hora")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
        .presentationDetents([.fraction(0.7), .large])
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
        .background(Theme.Colors.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nova.accountInvitation")
    }
}
