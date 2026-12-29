import SwiftUI

/// La portada de la pestaña Focus, hecha para leerse de un vistazo: una cosa para decidir a la vez y, debajo, una línea por cada
/// cosa que Focus lleva por la persona. Lo demás se abre al tocarla. La conversación queda a un toque.
struct FocusDeskView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @EnvironmentObject private var nav: NavigationCoordinator
    @ObservedObject private var memory = NovaMemoryStore.shared
    @ObservedObject private var sessions = FocusSessionCenter.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let canAsk: Bool
    /// La respuesta llegó mientras miraba esta página.
    let showsReply: Bool
    let onAsk: (String) -> Void
    /// Avisa cuando no hay nada que decidir ni que contar: sobre la barra van ideas para pedir.
    var onQuiet: (Bool) -> Void = { _ in }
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

    /// Lo que espera una respuesta de la persona.
    private enum Card: Identifiable, Equatable {
        case mode(ModeHint), choice(Choice), birthday(Birthdays.Next), dayNotes

        var id: String {
            switch self {
            case .mode(let hint): return "mode." + hint.id
            case .choice(let choice): return choice.id
            case .birthday(let next): return "birthday.\(next.person.id)"
            case .dayNotes: return "dayNotes"
            }
        }
    }

    private struct Content: Equatable {
        let title: String, detail: String?
        let cards: [Card], doors: [FocusDesk.Door]
        let isQuiet: Bool
    }

    private struct Key: Equatable {
        let desk: DeskKey, errands: [Errand], canAsk: Bool
    }

    private static var thisMinute: Int { Int(NovaResponder.referenceNow.timeIntervalSince1970 / 60) }

    private var showsFeedback: Bool {
        showsReply || store.isNovaTyping || store.novaPendingProposal != nil || store.novaErrorMessage != nil
            || store.novaAccountGateText != nil || store.cityOffer != nil || store.placeAwaiting != nil
    }

    var body: some View {
        // El título encabeza lo que hay que decidir si nada quedó en medio.
        let content = content ?? make(), leads = store.focusSession == nil && !showsFeedback
        ScrollView {
            // Apretado a propósito: en un iPhone de tamaño normal cabe entera, sin bajar.
            VStack(alignment: .leading, spacing: 18) {
                heading(content, count: leads ? content.cards.count : 0).id(Self.top)
                if let session = store.focusSession { SessionCard(session: session) { nav.openSession() } }
                if showsFeedback { NovaFeedbackView(showLatestReply: showsReply, tab: .nova) }
                if !content.cards.isEmpty { deck(content.cards, isHeaded: !leads) }
                if !canAsk, store.novaAccountGateText == nil { AccountInvitation() }
                doors(content.doors)
                #if DEBUG
                // Al final: arriba empujaba todo, y no se sabía si la página cabía.
                HilanteQABadge()
                #endif
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .modifier(ReadableTitleBar())
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: Key(desk: DeskKey(store, memories: memory.activeMemories, minute: minute), errands: store.errands, canAsk: canAsk), initial: true) { _, _ in
            let next = make()
            guard next != self.content else { return }
            withAnimation(self.content == nil || Returning.isOn ? nil : change) { self.content = next }
        }
        .onChange(of: content.isQuiet, initial: true) { _, quiet in onQuiet(quiet) }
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
        let now = NovaResponder.referenceNow, agenda = store.events + store.systemEvents, goals = store.goalProgress()
        let notes = FocusDesk.notes(store.dayNotes.notes, opinions: store.dayNotes.opinions ?? [], now: now)
        // El de hoy se saluda en Hoy.
        let coming = Array(store.birthdaysDue(now: now).filter { $0.days > 0 }.prefix(2)), people = Birthdays.upcoming(store.birthdayBook.people, now: now)
        let topics = store.settings.novaMemoryEnabled ? FollowedTopics.all(memory.activeMemories).map(\.name) : []
        let hint = ModeHint.current(store, now: now)
        let choices = store.isNovaTyping ? [] : store.deskProposals(now: now).compactMap { initiative in
            FocusDesk.decision(initiative, tasks: store.tasks, events: agenda, goals: goals, rest: store.rest, standardAlerts: store.settings.eventAlerts.offsets, now: now)
                .map { Choice(initiative: initiative, decision: $0) }
        }
        let asksToWrite = notes.isEmpty && canAsk && store.offersDayNotes
        let cards = [hint.map(Card.mode)].compactMap { $0 } + choices.map(Card.choice) + coming.map(Card.birthday) + (asksToWrite ? [.dayNotes] : [])
        let text = FocusDesk.summary(cards: cards.count, errands: store.errands, notes: notes, follows: !people.isEmpty || !goals.isEmpty || !topics.isEmpty)
        return Content(title: text.title, detail: text.detail, cards: cards,
                       doors: FocusDesk.doors(errands: store.errands, canAsk: canAsk, notes: notes, isUnread: store.newDayNote != nil, birthdays: people, shown: Set(coming.map(\.person.id)),
                                              goals: goals, topics: topics, topicsPaused: !store.dayNotesOn),
                       isQuiet: cards.isEmpty && notes.isEmpty)
    }

    private var change: Animation? { reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88) }

    // MARK: El saludo

    private func heading(_ content: Content, count: Int) -> some View {
        let title = TurningText(content.title).focusScreenTitle()
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("desk.title")
        return VStack(alignment: .leading, spacing: 6) {
            if count > 1 {
                BesideOrAbove { title; counter(count) }
            } else { title }
            if let detail = content.detail { TurningText(detail).font(.body).foregroundStyle(Theme.Colors.textSecondary) }
            if let mode = store.mode { ModeChip(mode: mode, surface: "desk") { nav.openModes(mode) }.padding(.top, 4) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Decide

    /// Una a la vez: con todas a la vista, la página era una lista de pendientes.
    private func deck(_ cards: [Card], isHeaded: Bool) -> some View {
        let card = cards[turn % cards.count]
        return VStack(alignment: .leading, spacing: cards.count > 1 ? 4 : 12) {
            if isHeaded {
                HStack(alignment: .firstTextBaseline) {
                    Text("Decide").focusSectionTitle()
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    if cards.count > 1 { counter(cards.count) }
                }
            }
            self.card(card)
                .id(card.id)
                .transition(reduceMotion ? .opacity : .page(from: .offset(x: 40)))
        }
    }

    /// «1 de 4»: al tocarlo pasa a la siguiente.
    private func counter(_ count: Int) -> some View {
        let index = turn % count
        // Al dar la vuelta parte de cero: si no, al resolver la primera se saltaba una.
        return Button { withAnimation(change) { turn = (index + 1) % count } } label: {
            HStack(spacing: 5) {
                TurningText("\(index + 1) de \(count)").monospacedDigit()
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
            }
            .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            .focusTapTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Propuesta \(index + 1) de \(count)")
        .accessibilityHint("Muestra la siguiente")
        .accessibilityIdentifier("desk.next")
    }

    @ViewBuilder private func card(_ card: Card) -> some View {
        switch card {
        case .choice(let choice): DecisionCard(choice: choice, surface: "desk", onMove: { movingHour = choice }) { resolve(choice, accepting: $0) }
        case .mode(let hint): ModeCard(hint: hint, surface: "desk", isFramed: false).padding(.bottom, -8).deskCard()
        case .birthday(let next):
            BirthdayCard(next: next, surface: "desk", isFramed: false) { onAsk(Birthdays.question(next)) } onDone: {
                withAnimation(change) {
                    store.settleBirthday(next, now: NovaResponder.referenceNow)
                    content = make()
                }
            }
            .padding(.bottom, -8).deskCard()
        case .dayNotes: DayNotesInvitation(surface: "desk", isFramed: false).padding(.bottom, -8).deskCard()
        }
    }

    private func resolve(_ choice: Choice, accepting: Bool, at slot: DateInterval? = nil) {
        withAnimation(change) {
            if !store.decide(choice.initiative, accepting: accepting, at: slot) {
                toast.show(.warning("Eso ya cambió. Abajo te dejo lo que hay ahora."))
            }
            content = make()
        }
    }

    // MARK: Lo que lleva

    private func doors(_ doors: [FocusDesk.Door]) -> some View {
        VStack(spacing: 0) {
            ForEach(doors) { door in
                if door.id != doors.first?.id { FocusDivider.row(54) }
                row(door)
            }
        }
        .focusPanel()
    }

    private func row(_ door: FocusDesk.Door) -> some View {
        let name = Text(door.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
        let state = Text(door.page == .findings ? door.detail.ownClock : door.detail).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
        return NavigationLink(value: door.page) {
            HStack(spacing: 14) {
                Image(systemName: door.page.symbol).font(.body).foregroundStyle(Theme.Colors.focusAccent)
                    .iconColumn().accessibilityHidden(true)
                // Cómo va, al lado del nombre si cabe entero; si no, debajo.
                ViewThatFits(in: .horizontal) {
                    if !typeSize.isAccessibilitySize {
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            name.fixedSize()
                            Spacer(minLength: 0)
                            state.lineLimit(1).fixedSize()
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        name
                        // De lo que averiguó va el comienzo: entero está en su página. Lo demás se lee completo.
                        state.lineLimit(door.page != .findings ? nil : typeSize.isAccessibilitySize ? 4 : 1)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if door.isWorking { ProgressView().controlSize(.small) }
                if door.calls { Circle().fill(Theme.Colors.focusAccent).frame(width: 7, height: 7).accessibilityHidden(true) }
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                    .leavesRoomForWords().accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("desk.door.\(door.page.rawValue)")
    }
}

/// Lo que Focus averiguó o le escribió, entero: con su página, «Agendar» y si sirvió.
struct FindingsPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var clock = DayClock.shared
    @Environment(\.openURL) private var openURL
    /// Lo que necesita el nombre de una página para que se entienda cuál es.
    @ScaledMetric(relativeTo: .footnote) private var sourceRoom: CGFloat = 130
    let canAsk: Bool
    let onAsk: (String) -> Void
    /// Lo que había al llegar. Decir «menos así» no saca de la vista lo que está leyendo: falta contar por qué.
    @State private var found: Set<UUID> = []

    private var notes: [DayNote] {
        FocusDesk.notes(store.dayNotes.notes, opinions: (store.dayNotes.opinions ?? []).filter { !found.contains($0.id) }, now: NovaResponder.referenceNow)
    }

    var body: some View {
        let notes = notes, agenda = store.events + store.systemEvents
        ScrollView {
            VStack(spacing: 0) {
                ForEach(notes) { note in
                    if note.id != notes.first?.id { FocusDivider.row(54) }
                    row(note, canSchedule: canAsk && FocusDesk.canSchedule(note, events: agenda, now: NovaResponder.referenceNow))
                }
                if notes.isEmpty {
                    Text("Cuando averigüe algo que te sirva, lo dejo aquí.")
                        .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                }
            }
            .focusPanel()
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 28)
        }
        .modifier(ReadableTitleBar())
        .background { FocusAmbientBackground() }
        .navigationTitle(notes.isEmpty ? "Te averigüé" : FocusDesk.notesTitle(notes))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { found = Set(notes.map(\.id)) }
    }

    private func row(_ note: DayNote, canSchedule: Bool) -> some View {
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
                        answer(note, canSchedule: canSchedule)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        if let source = note.source { WebSourceLink(source: source) }
                        answer(note, canSchedule: canSchedule)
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

    /// Lo que se hace con ese mensaje de un toque: agendar lo que averiguó o aceptar lo que ofrece.
    @ViewBuilder private func answer(_ note: DayNote, canSchedule: Bool) -> some View {
        if canSchedule { pill("Agendar", "desk.note.schedule") { onAsk(FocusDesk.scheduleRequest(note)) } }
        else if canAsk, store.canAccept(note.id) { pill(DayNote.yes, "desk.note.yes") { onAsk(DayNote.yes) } }
    }

    private func pill(_ title: String, _ identifier: String, act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(title).deskPill() }
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)
    }
}

/// Una propuesta para decidir de un vistazo, en la pestaña Focus y en Hoy si el día está libre.
struct DecisionCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
    let choice: FocusDeskView.Choice
    /// «desk» o «today».
    let surface: String
    /// En Hoy, con otras cosas en el día, parte cerrada en una línea.
    var fold: Fold?
    let onMove: () -> Void
    let onResolve: (Bool) -> Void

    var body: some View {
        Group {
            if let fold {
                OfferPanel(title: "\(AssistantBrand.displayName) te propone", detail: fold.isOpen ? nil : choice.decision.brief,
                           detailColor: Theme.Colors.textPrimary, identifier: "\(surface).proposal", fold: fold) {
                    FocusMark(size: 26)
                } content: { inside.padding(.bottom, 8) }
            } else if surface == "today" {
                // Una tarjeta más: el botón ya dice que hay algo que decidir.
                inside.padding(18).frame(maxWidth: .infinity, alignment: .leading).focusPanel()
            } else { inside.deskCard() }
        }
        .contextMenu {
            Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                openURL(HilanteReport.mailURL(for: choice.initiative.message))
            }
            .labelStyle(.automatic)
        }
        .accessibilityElement(children: .contain)
    }

    private var inside: some View {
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
    /// Lo que espera a la persona en la pestaña Focus: un borde con los colores de Focus.
    func deskCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { shape.fill(Theme.Colors.surface).overlay(shape.strokeBorder(Theme.Colors.actionGradient.opacity(0.6), lineWidth: 1.2)) }
    }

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
