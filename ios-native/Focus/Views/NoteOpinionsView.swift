import SwiftUI

/// «Más así» y «Menos así» debajo de un mensaje que Focus escribió por su cuenta. Con un
/// toque aprende qué le sirve a la persona; decir por qué es opcional.
struct NoteOpinionBar: View {
    let noteID: UUID
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Recién tocado: se cuenta qué va a cambiar. En un mensaje de hace días basta con el botón marcado.
    @State private var justSaid = false
    @State private var asksWhy = false

    var body: some View {
        let opinion = store.opinion(on: noteID)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 20) {
                thumb("Más así", "hand.thumbsup", isOn: opinion?.liked == true, id: "daynote.more") { say(liked: true, was: opinion) }
                thumb("Menos así", "hand.thumbsdown", isOn: opinion?.liked == false, id: "daynote.less") { say(liked: false, was: opinion) }
            }
            if let opinion, justSaid {
                if asksWhy, !opinion.liked {
                    ChipFlow(spacing: 8) {
                        ForEach(NoteOpinion.Reason.allCases) { reason in
                            Button { choose(reason) } label: {
                                Text(reason.label).font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                                    .padding(.horizontal, 14).frame(minHeight: 38)
                                    .background(Theme.Colors.surface, in: Capsule())
                                    .overlay(Capsule().strokeBorder(Theme.Colors.border, lineWidth: 1))
                                    .padding(.vertical, 3).contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("daynote.reason.\(reason.rawValue)")
                        }
                    }
                    .transition(.page())
                } else {
                    TurningText(Self.result(opinion)).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("daynote.opinion")
                        .transition(.page())
                }
            }
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: asksWhy)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: opinion)
    }

    private func thumb(_ title: String, _ symbol: String, isOn: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: isOn ? symbol + ".fill" : symbol)
                .labelStyle(CloseLabel())
                .font(.footnote.weight(.medium))
                .foregroundStyle(isOn ? Theme.Colors.novaAccent : Theme.Colors.textSecondary)
                .focusTapTarget()
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private struct CloseLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 6) { configuration.icon; configuration.title }
        }
    }

    private func say(liked: Bool, was: NoteOpinion?) {
        HapticManager.shared.tick()
        // Tocar otra vez lo mismo lo retira.
        if was?.liked == liked {
            justSaid = false
            return store.forgetOpinions([noteID])
        }
        store.judgeDayNote(noteID, liked: liked)
        justSaid = true
        asksWhy = !liked
        if liked, let opinion = store.opinion(on: noteID) { announce(opinion) }
    }

    private func choose(_ reason: NoteOpinion.Reason) {
        HapticManager.shared.tick()
        store.judgeDayNote(noteID, liked: false, reason: reason)
        asksWhy = false
        if let opinion = store.opinion(on: noteID) { announce(opinion) }
    }

    private func announce(_ opinion: NoteOpinion) {
        UIAccessibility.post(notification: .announcement, argument: Self.result(opinion))
    }

    /// Qué va a cambiar con lo que dijo.
    static func result(_ opinion: NoteOpinion, calendar: Calendar = .current) -> String {
        guard !opinion.liked else { return "Anotado. Te escribiré más así." }
        switch opinion.reason {
        case .known: return "Anotado. La próxima busco algo que no sepas."
        case .topic: return "Anotado. No vuelvo a ese tema."
        case .moment: return "Anotado. Por unas semanas no te escribo \(DayNotePlanner.part(of: opinion.at, calendar: calendar).label)."
        case .long: return "Anotado. La próxima va más corta."
        case nil: return "Anotado. Te escribiré menos así."
        }
    }
}

/// Ajustes › Cuándo te escribe: lo que la persona opinó, a la vista y fácil de olvidar.
struct NoteOpinionsView: View {
    @EnvironmentObject private var store: FocusDataStore

    var body: some View {
        let opinions = (store.dayNotes.opinions ?? []).reversed().map { $0 }
        let quiet = DayNotePlanner.quietParts(opinions, now: NovaResponder.referenceNow, calendar: .current)
        FocusList {
            if opinions.isEmpty {
                Section {
                    Text("Toca «Más así» o «Menos así» debajo de un mensaje de \(AssistantBrand.displayName) y lo verás aquí.")
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityIdentifier("opinions.empty")
                }
            }
            if !quiet.isEmpty {
                Section {
                    ForEach(quiet, id: \.self) { part in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Por ahora no te escribo \(part.label).").foregroundStyle(Theme.Colors.textPrimary)
                            Button("Volver a escribirme \(part.label)") {
                                store.forgetOpinions(Set(opinions.filter { $0.reason == .moment && DayNotePlanner.part(of: $0.at) == part }.map(\.id)))
                                HapticManager.shared.tick()
                            }
                            .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                            .buttonStyle(.borderless).multilineTextAlignment(.leading)
                            .focusTapTarget()
                        }
                        .accessibilityIdentifier("opinions.quiet")
                    }
                }
            }
            group("Más así", opinions.filter(\.liked))
            group("Menos así", opinions.filter { !$0.liked })
            if !opinions.isEmpty {
                Section {
                    Button("Olvidar todo", role: .destructive) {
                        store.forgetOpinions(Set(opinions.map(\.id)))
                        HapticManager.shared.warning()
                    }
                    .accessibilityIdentifier("opinions.clear")
                } footer: {
                    Text("Se guarda en este iPhone. Cuando \(AssistantBrand.displayName) prepara tus mensajes, la IA lo lee para escribirte más como los que te sirvieron.")
                }
            }
        }
        .navigationTitle("Lo que te sirve")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func group(_ title: String, _ items: [NoteOpinion]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { item in
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.text.ownClock).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                            Text([item.at.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es"))), item.reason?.label]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        Button { store.forgetOpinions([item.id]); HapticManager.shared.tick() } label: {
                            Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(Theme.Colors.textSecondary)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        // En una lista, un botón sin estilo propio responde al tocar cualquier parte de la fila.
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Olvidar")
                        .accessibilityIdentifier("opinions.forget")
                    }
                }
            }
        }
    }
}

/// A quien ya conversa con Focus y no ha dicho si quiere que le escriba durante el día.
struct DayNotesInvitation: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var answering = false
    /// «today» o «desk».
    let surface: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("¿Te escribo durante el día?", systemImage: "bubble.left.and.text.bubble.right")
                .font(.subheadline.weight(.semibold))
            Text("Hasta tres mensajes pensados para ti: cómo te fue en algo, una idea para un rato libre o algo que averigüé para lo que tienes por delante.")
                .font(.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Para prepararlos, al abrir Focus se envían a OpenAI tu agenda, tus tareas, parte de la conversación y lo que Focus recuerda de ti. Si Focus busca algo en internet, lo hace sin tu nombre ni tus datos.")
                .font(.footnote)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 16))
            layout {
                Button { answer(true) } label: { Text("Sí, escríbeme").focusTapTarget() }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("\(surface).daynotes.enable")
                Button { answer(false) } label: { Text("Ahora no").focusTapTarget() }
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityIdentifier("\(surface).daynotes.dismiss")
            }
            .buttonStyle(.borderless)
            .disabled(answering)
            .controlSize(.large)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
    }

    private func answer(_ enabled: Bool) {
        guard !answering else { return }
        answering = true
        Task { @MainActor in
            defer { answering = false }
            if await store.setDayNotesEnabled(enabled), enabled { toast.success("Listo. Te escribiré durante el día") }
        }
    }
}
