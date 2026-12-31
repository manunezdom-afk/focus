import SwiftUI

/// Lo que Hoy tiene para ofrecer y cuesta averiguar. Se arma al cambiar algo, no con cada letra que se escribe en la barra.
struct TodayBoard: Equatable {
    var choice: FocusDeskView.Choice?
    var mode: ModeHint?
    var clash: TodayClash?
    /// Lo que falta de hoy, armado. De noche se arma mañana, y eso se decide en la pestaña Focus.
    var plan: DayPlan?
    var looksLate = false

    /// Con algo en la agenda, para decidir va lo que Focus ya propuso para hoy. Sin nada, también una tarea para avanzar.
    /// `listed`: las tareas que ya están en «Lo importante».
    @MainActor init(_ store: FocusDataStore, isFree: Bool, listed: Set<UUID>, now: Date) {
        mode = ModeHint.current(store, onlyToday: true, now: now)
        clash = store.clashToday(now: now)
        looksLate = LateDay.looksLate(events: store.events, now: now)
        guard !store.isNovaTyping else { return }
        plan = store.offeredDayPlan(now: now).flatMap { $0.scope == .today ? $0 : nil }
        let found = (isFree ? store.quietDayProposals(besides: plan, now: now).filter { !QuietDay.repeats($0, listed: listed) } : [store.initiativeForToday(besides: plan, now: now)].compactMap { $0 })
            .filter { $0.kind != .dayPlan && plan.map($0.isPart) != true }
        guard !found.isEmpty else { return }
        let agenda = store.events + store.systemEvents, goals = store.goalProgress()
        choice = found.lazy.compactMap { initiative in
            FocusDesk.decision(initiative, tasks: store.tasks, events: agenda, goals: goals, standardAlerts: store.settings.eventAlerts.offsets, onlyToday: true, now: now)
                .map { FocusDeskView.Choice(initiative: initiative, decision: $0) }
        }.first
    }
}

/// Mantiene al día `TodayBoard`.
struct KeepsTodayBoard: ViewModifier {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var memory = NovaMemoryStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var board: TodayBoard?
    let now: Date
    let isFree: Bool
    let make: () -> TodayBoard

    private struct Key: Equatable {
        let desk: DeskKey
        let isFree: Bool
    }

    func body(content: Content) -> some View {
        content.onChange(of: Key(desk: DeskKey(store, memories: memory.activeMemories, minute: Int(now.timeIntervalSince1970 / 60)), isFree: isFree), initial: true) { _, _ in
            let next = make()
            guard next != board else { return }
            withAnimation(reduceMotion || Returning.isOn || board == nil ? nil : .easeOut(duration: 0.24)) { board = next }
        }
    }
}

/// Lo único que Focus pone en Hoy sin que se lo pidan (`TodayOffer`). Los primeros pasos van aparte: ocupan más de la pantalla.
struct TodayOfferView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    let offer: TodayOffer
    let board: TodayBoard
    let idea: NovaSuggestion?
    /// Nulo si va siempre abierta.
    let fold: Fold?
    let now: Date
    let onMove: (FocusDeskView.Choice) -> Void
    let onResolve: (FocusDeskView.Choice, Bool) -> Void
    let onSettle: (DayPlan, Bool) -> Void
    /// Lo dice la persona, con un toque: la respuesta sale ahí mismo.
    let onSay: (String) -> Void

    var body: some View {
        switch offer {
        case .lateDay:
            OfferPanel(title: "¿Se te atrasó el día?", detail: "Mira cómo puede quedar.", identifier: "today.lateDay",
                       fold: Fold(leadsElsewhere: true) { nav.openLateDay() }) { Image(systemName: "clock.arrow.circlepath") } content: { EmptyView() }
        case .clash:
            if let clash = board.clash {
                OfferPanel(title: "Dos cosas se cruzan", detail: clash.detail, identifier: "today.clash", fold: fold) { Image(systemName: "square.on.square") } content: {
                    OfferColumn {
                        OfferActions(main: .init(title: "Ver agenda", identifier: "today.clash.open") { nav.openCalendar(on: now) },
                                     other: .init(title: "Ocultar", identifier: "today.clash.hide") { store.hideClash(clash) })
                    }
                }
            }
        case .plan:
            if let plan = board.plan { DayPlanCard(plan: plan, surface: "today", fold: fold, onAdjust: { nav.openDayPlan(.today, isOffer: true) }) { onSettle(plan, $0) } }
        case .note: if let note = store.noteForToday(now: now) { NoteCard(note: note, fold: fold, onSay: onSay) }
        case .decision:
            if let choice = board.choice { DecisionCard(choice: choice, surface: "today", fold: fold, onMove: { onMove(choice) }) { onResolve(choice, $0) } }
        case .firstSteps: EmptyView()
        case .mode: if let hint = board.mode { ModeCard(hint: hint, surface: "today", fold: fold, now: now) }
        case .calendarUse: CalendarUseQuestion(fold: fold)
        case .dayNotes: DayNotesInvitation(surface: "today", fold: fold)
        case .idea:
            if let idea {
                OfferPanel(title: idea.title, detail: idea.detail, identifier: "today.priority.recommendation", fold: fold) { FocusMark(size: 26) } content: {
                    OfferColumn {
                        OfferActions(main: .init(title: "Revisar con Focus", identifier: "today.priority.recommendation.open") {
                                         nav.openNova(prompt: "Ayúdame con esta recomendación: \(idea.title). \(idea.detail)")
                                     },
                                     other: .init(title: "Ahora no", identifier: "today.priority.recommendation.dismiss") {
                                         store.updateSuggestion(idea.id, status: .dismissed)
                                     })
                    }
                }
            }
        }
    }
}

/// Un mensaje que Focus escribió por su cuenta, a la vista en Hoy hasta que la persona lo contesta o lo oculta. En la
/// conversación ya está en su lugar.
private struct NoteCard: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @Environment(\.openURL) private var openURL
    let note: DayNote
    let fold: Fold?
    let onSay: (String) -> Void

    var body: some View {
        // Lo que ofrece se acepta aquí. Con otras palabras, en la barra de abajo: es lo último que se dijo.
        let canAccept = store.canAccept(note.id)
        OfferPanel(title: "\(AssistantBrand.displayName) te escribió", detail: note.text.ownClock, detailColor: Theme.Colors.textPrimary,
                   aside: note.at.formatted(.dateTime.hour().minute()), identifier: "daynote", fold: fold) {
            FocusMark(size: 26)
        } content: {
            OfferColumn {
                if let source = note.source { WebSourceLink(source: source) }
                NoteOpinionBar(noteID: note.id)
                OfferActions(main: canAccept ? .init(title: DayNote.yes, identifier: "daynote.yes") { onSay(DayNote.yes) }
                                             : .init(title: "Responder", identifier: "daynote.reply") { nav.openNova() },
                             other: .init(title: canAccept ? "Ahora no" : "Ocultar", identifier: "daynote.hide") { store.markDayNotesRead() })
            }
        }
        .contextMenu {
            Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) { openURL(HilanteReport.mailURL(for: note.text)) }
                .labelStyle(.automatic)
        }
    }
}
