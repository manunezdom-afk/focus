import SwiftUI

/// «Tus metas»: lo que la persona quiere lograr, cómo va la semana y el próximo rato para avanzar.
struct GoalsView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @ObservedObject private var memory = NovaMemoryStore.shared
    @State private var asking = false
    @State private var session: SessionDraft?

    var body: some View {
        let about = store.aboutMe, progress = store.goalProgress(about: about)
        List {
            if progress.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("¿Qué te gustaría lograr?").font(.headline)
                        Text("Elige una o más metas y te propongo ratos concretos cada semana. El domingo te cuento cómo te fue.")
                            .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    }.fixedSize(horizontal: false, vertical: true).padding(.vertical, 4)
                    Button("Elegir mis metas") { asking = true }.accessibilityIdentifier("goals.choose")
                }
            } else {
                ForEach(progress) { item in GoalSection(item: item, about: about) { session = $0 } }
                Section {
                    Button("Cambiar mis metas") { asking = true }.accessibilityIdentifier("goals.change")
                } footer: {
                    Text("La semana va de lunes a domingo. Cuento como hecho lo que ya pasó en tu agenda; si algo no lo hiciste, desmárcalo. Se guarda en este iPhone.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.Colors.background)
        .navigationTitle("Tus metas")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $asking) { KnowMeView(only: .topic(.metas)) }
        .sheet(item: $session) { SessionSheet(draft: $0) }
    }
}

private struct GoalSection: View {
    let item: Goals.Progress
    let about: AboutMe
    let onStart: (SessionDraft) -> Void
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text(item.goal.phrase).font(.headline).fixedSize(horizontal: false, vertical: true)
                GoalDots(item: item)
                Text(summary).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("goals.\(item.goal.id)")

            ForEach(item.done + item.skipped) { event in
                Button { store.markGoalEvent(event.id, done: isSkipped(event)) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: isSkipped(event) ? "circle" : "checkmark.circle.fill")
                            .foregroundStyle(isSkipped(event) ? Theme.Colors.textTertiary : Theme.Colors.success)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title).foregroundStyle(Theme.Colors.textPrimary)
                            Text(Self.day(event.startTime)).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .accessibilityLabel("\(event.title), \(Self.day(event.startTime)). \(isSkipped(event) ? "No lo hiciste" : "Hecho")")
                .accessibilityHint("Toca para cambiarlo")
            }
            if item.missing > 0, let slot = store.freeSlot(for: item, about: about) {
                Button {
                    if store.schedule(item.goal, at: slot) { toast.success("Quedó \(Self.day(slot.start, inSentence: true))") }
                } label: { Label("Agendar \(Self.day(slot.start, inSentence: true))", systemImage: "calendar.badge.plus") }
                .accessibilityIdentifier("goals.\(item.goal.id).schedule")
            }
            if [.foco, .estudio, .entrenamiento].contains(item.goal.section), store.focusSession == nil {
                Button { onStart(SessionDraft(title: item.goal.block.replacingOccurrences(of: "Avanzar: ", with: ""), minutes: item.goal.minutes)) } label: {
                    Label("Empezar ahora", systemImage: "timer")
                }
                .accessibilityIdentifier("goals.\(item.goal.id).session")
            }
            Stepper(value: Binding(get: { item.goal.perWeek }, set: { store.setGoalTarget(item.goal, $0) }), in: Goals.range) {
                Text(item.goal.perWeek == 1 ? "1 vez por semana" : "\(item.goal.perWeek) veces por semana")
            }
            .accessibilityIdentifier("goals.\(item.goal.id).target")
        }
    }

    private func isSkipped(_ event: FocusEvent) -> Bool { store.goalBook.skipped[event.id] != nil }

    private var summary: String {
        if item.isReached { return "Listo por esta semana: \(item.done.count) de \(item.goal.perWeek)." }
        let planned = item.planned.isEmpty ? "" : " y \(item.planned.count) en tu agenda"
        return "Llevas \(item.done.count) de \(item.goal.perWeek)\(planned)."
    }

    /// «Hoy a las 18:00», «el jueves a las 18:00».
    static func day(_ date: Date, inSentence: Bool = false) -> String {
        "\(FreeTimeView.dayName(date, inSentence: inSentence)) a las \(HilanteInitiativePlanner.clock(date, .current))"
    }
}

/// Un punto por vez: lleno si ya la hizo, con borde si está en la agenda.
struct GoalDots: View {
    let item: Goals.Progress

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<max(item.goal.perWeek, min(item.done.count, Goals.range.upperBound)), id: \.self) { index in
                Capsule()
                    .fill(index < item.done.count ? Theme.Colors.success : index < item.done.count + item.planned.count ? Theme.Colors.focusAccent.opacity(0.45) : Theme.Colors.textTertiary.opacity(0.25))
                    .frame(maxWidth: 44, minHeight: 6, maxHeight: 6)
            }
        }.accessibilityHidden(true)
    }
}

/// En Agenda › Libre: cómo van, o la invitación a elegirlas.
struct GoalsCard: View {
    @EnvironmentObject private var store: FocusDataStore
    let about: AboutMe

    var body: some View {
        let progress = store.goalProgress(about: about)
        NavigationLink { GoalsView() } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(progress.isEmpty ? "¿Qué quieres lograr?" : "Tus metas de la semana", systemImage: "flag")
                        .font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                }
                if progress.isEmpty {
                    Text("Elige una meta y te propongo ratos concretos para avanzar.")
                        .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                } else {
                    ForEach(progress.prefix(3)) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(item.goal.block).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                                Spacer(minLength: 8)
                                Text("\(item.done.count) de \(item.goal.perWeek)").font(.subheadline.monospacedDigit()).foregroundStyle(Theme.Colors.textSecondary)
                            }
                            GoalDots(item: item)
                        }
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("agenda.goals")
    }
}
