import SwiftUI

/// Hoy sin nada en la agenda: cómo está el día, dicho antes que nada.
struct QuietDayHeading: View {
    @EnvironmentObject private var store: FocusDataStore
    let isOver: Bool
    let hasPriorities: Bool
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(QuietDay.title(isOver: isOver, inSession: store.focusSession.map { $0.endedAt == nil } == true))
                .font(.title2.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("today.quiet.title")
            Text(QuietDay.detail(isOver: isOver, hasPriorities: hasPriorities, mode: store.mode(on: now)?.kind,
                                 isKeptFree: store.aboutMe.keepsFree(now, calendar: .current), canAsk: store.canAskFocus))
                .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                .accessibilityIdentifier("today.quiet.detail")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(hasPriorities ? "today.agenda.empty" : "today.priority.empty")
    }
}

/// Lo que llena un día libre, con las mismas piezas de la pestaña Focus: algo que decidir, lo que viene
/// en la semana y lo que se le puede pedir.
struct QuietDayView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager
    @ObservedObject private var memory = NovaMemoryStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let now: Date
    /// Con otra cosa por contestar arriba, no se suma esta.
    let offersChoice: Bool
    let onMove: (FocusDeskView.Choice) -> Void
    let onPick: (FocusStarter) -> Void
    /// Se arma al cambiar algo, no con cada letra que se escribe en la barra.
    @State private var content: Content?

    private struct Content: Equatable {
        var choice: FocusDeskView.Choice?
        var coming: [FocusEvent] = []
    }

    private static let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        let content = content ?? make()
        VStack(alignment: .leading, spacing: 28) {
            if offersChoice, let choice = content.choice {
                section(choice.id.hasPrefix(QuietDay.ideaPrefix) ? "Una idea para hoy" : "Decide") {
                    DecisionCard(choice: choice, surface: "today", onMove: { onMove(choice) }) { resolve(choice, accepting: $0) }
                        .id(choice.id)
                        .transition(.opacity)
                }
            }
            if !content.coming.isEmpty { coming(content.coming) }
            if store.canAskFocus {
                section("Puedes pedirme") {
                    FocusStartersView(style: .cards, first: QuietDay.outing(city: store.aboutMe.city, now: now), onPick: onPick)
                }
            } else if !store.sessionEnded {
                FocusStartersView(style: .cards, onlyKnow: true, onPick: onPick)
            }
        }
        .onChange(of: DeskKey(store, memories: memory.activeMemories, minute: Int(now.timeIntervalSince1970 / 60)), initial: true) { _, _ in
            let next = make()
            if next != self.content { self.content = next }
        }
    }

    private func make() -> Content {
        let agenda = store.events + store.systemEvents, goals = store.goalProgress()
        let choice = store.isNovaTyping ? nil : store.quietDayProposals(now: now).lazy.compactMap { initiative in
            FocusDesk.decision(initiative, tasks: store.tasks, events: agenda, goals: goals, now: now)
                .map { FocusDeskView.Choice(initiative: initiative, decision: $0) }
        }.first
        return Content(choice: choice, coming: QuietDay.upcoming(store.agendaWithSystemEvents, now: now))
    }

    private func resolve(_ choice: FocusDeskView.Choice, accepting: Bool) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88)) {
            if !store.decide(choice.initiative, accepting: accepting, now: now) { toast.show(.warning("Eso ya cambió. Te dejo lo que hay ahora.")) }
            content = make()
        }
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    // MARK: Lo que viene

    private func coming(_ events: [FocusEvent]) -> some View {
        section("Lo que viene") {
            VStack(spacing: 0) {
                ForEach(events) { event in
                    if event.id != events.first?.id { Divider().padding(.leading, 54) }
                    row(event)
                }
            }
            .background(Theme.Colors.surface.opacity(0.82), in: Self.shape)
        }
    }

    private func row(_ event: FocusEvent) -> some View {
        Button { nav.openCalendar(on: event.startTime) } label: {
            HStack(spacing: 14) {
                ActivityArtView(art: event.art, tint: event.artColor, size: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    Text(QuietDay.when(event, now: now)).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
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
        .accessibilityHint("Abre ese día en la agenda")
        .accessibilityIdentifier("today.coming.\(event.id.uuidString)")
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
