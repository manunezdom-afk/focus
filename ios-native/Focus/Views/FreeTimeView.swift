import SwiftUI

/// «Libre» en Agenda: cuándo hay tiempo en los próximos siete días y qué tarea cabe.
struct FreeTimeView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @ObservedObject private var memory = NovaMemoryStore.shared
    /// Agendar algo propio en un rato libre.
    let onPick: (DateInterval) -> Void
    /// Abrió una pregunta encima: la barra de abajo deja de escuchar.
    var onCover: (Bool) -> Void = { _ in }

    @State private var asking: AboutTopic?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let about = store.aboutMe
            let days = store.freeDays(about: about)
            VStack(alignment: .leading, spacing: 24) {
                summary(days)
                if store.settings.novaMemoryEnabled { GoalsCard(about: about) }
                ForEach(days) { section($0) }
                if store.settings.novaMemoryEnabled, let topic = [AboutTopic.ritmo, .horario].first(where: about.missing.contains) { question(topic) }
                Text("Cuenta tu agenda y lo que Focus sabe de ti: a qué hora te levantas, tus horas ocupadas y lo que quieres dejar libre.")
                    .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .sheet(item: $asking) { KnowMeView(only: .topic($0)) }
        .onChange(of: asking) { _, topic in onCover(topic != nil) }
    }

    /// «95 h» no se separa en dos renglones.
    private static func length(_ minutes: Int) -> String { FreeTime.length(minutes).replacingOccurrences(of: " h", with: "\u{00A0}h") }

    private func summary(_ days: [FreeTime.Day]) -> some View {
        let total = days.reduce(0) { $0 + $1.minutes }
        let longest = days.filter { !$0.isKeptFree }.flatMap(\.gaps).max { $0.minutes < $1.minutes }
        return VStack(alignment: .leading, spacing: 6) {
            Text(total == 0 ? "Sin ratos libres esta semana" : "Tienes \(Self.length(total / 60 * 60 == 0 ? total : total / 60 * 60)) libres")
                .font(Theme.Typography.title1).tracking(Theme.Tracking.title1)
                .foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("agenda.free.summary")
            Text(longest.map { "En los próximos 7 días. Tu rato más largo: \(Self.dayName($0.start, inSentence: true)), \(Self.length($0.minutes))." }
                 ?? "En los próximos 7 días no queda un espacio de media hora.")
                .font(Theme.Typography.subhead).foregroundStyle(Theme.Colors.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func section(_ day: FreeTime.Day) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(Self.dayName(day.date)).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                Spacer(minLength: 8)
                if day.minutes > 0 {
                    Text(FreeTime.length(day.minutes)).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if day.isKeptFree {
                Label("Quieres dejarlo libre: aquí no te propongo nada.", systemImage: "leaf")
                    .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if day.gaps.isEmpty {
                Text(Calendar.current.isDate(day.date, inSameDayAs: NovaResponder.referenceNow) ? "Ya no queda un rato libre hoy." : "Sin ratos libres.")
                    .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            } else {
                ForEach(day.gaps) { card($0, isWide: day.isWide) }
            }
        }
    }

    private func card(_ gap: FreeTime.Gap, isWide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { onPick(DateInterval(start: gap.start, end: min(gap.end, gap.start.addingTimeInterval(3600)))) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(NotificationCopy.range(gap.start, gap.end))
                            .font(.body.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.Colors.textPrimary)
                        Text(isWide ? "Nada agendado" : FreeTime.length(gap.minutes))
                            .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "plus").font(.body.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                        .accessibilityHidden(true)
                }
                .padding(16).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Crea un evento en este rato")
            .accessibilityIdentifier("agenda.free.gap")
            if let task = gap.task, let slot = gap.slot {
                FocusDivider.row(16)
                // Con letra muy grande el botón va debajo: al lado, el nombre de la tarea quedaba en una columna angosta.
                let row = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
                row {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cabe \(NotificationCopy.atClock(slot.start))").font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                        Text(task.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    Button { schedule(task, slot) } label: {
                        Text("Agendar").fixedSize()
                            .font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 44)
                            .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Agendar \(task.title) \(NotificationCopy.atClock(slot.start))")
                    .accessibilityIdentifier("agenda.free.schedule")
                }
                .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 10)
            }
        }
        .focusPanel()
    }

    private func question(_ topic: AboutTopic) -> some View {
        Button { asking = topic } label: {
            HStack(spacing: 12) {
                Image(systemName: topic.symbol).font(.title3).foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(topic.question).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    Text("Con eso, estos ratos calzan contigo.").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityIdentifier("agenda.free.question")
    }

    private func schedule(_ task: FocusTask, _ slot: DateInterval) {
        guard store.schedule(task.id, from: slot.start, to: slot.end) != nil else {
            return toast.show(.warning(store.localSaveError ?? "No pude agendarlo. Inténtalo de nuevo."))
        }
        HapticManager.shared.success()
        toast.success("Agendada \(Self.dayName(slot.start, inSentence: true)) \(NotificationCopy.atClock(slot.start))")
    }

    /// «Hoy», «Mañana», «Jueves 25»; en una frase, «hoy», «mañana», «el jueves 25».
    static func dayName(_ date: Date, inSentence: Bool = false) -> String {
        let calendar = Calendar.current, now = NovaResponder.referenceNow
        if calendar.isDate(date, inSameDayAs: now) { return inSentence ? "hoy" : "Hoy" }
        if let next = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: next) { return inSentence ? "mañana" : "Mañana" }
        let name = DateFormatters.weekdayDay.string(from: date)
        return inSentence ? "el " + name.lowercased() : DateFormatters.capitalizeFirst(name)
    }
}
