import SwiftUI

/// «Temas que sigues»: su equipo, un artista, un torneo. Focus los mira en internet y le escribe
/// solo cuando viene o pasa algo.
struct TopicsView: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var memory = NovaMemoryStore.shared
    @State private var draft = ""
    @State private var kind = FollowedTopics.Kind.equipo
    @State private var problem: String?
    /// El que acaba de agregar. En un iPhone chico la lista queda más arriba, fuera de la vista.
    @State private var added: String?
    /// Lo último que quitó, para deshacerlo ahí mismo.
    @State private var removed: NovaMemory?
    @FocusState private var writing: Bool

    var body: some View {
        let topics = FollowedTopics.all(memory.activeMemories)
        List {
            if store.settings.novaMemoryEnabled {
                if topics.isEmpty, removed == nil { intro } else { following(topics) }
                if topics.count < FollowedTopics.limit { adding } else { full }
                if !store.dayNotesOn || !NovaAIConsent.granted { silent }
            } else {
                Section {
                    Text("Para seguir temas necesito la memoria, y está apagada.")
                        .foregroundStyle(Theme.Colors.textSecondary)
                    Button("Encender la memoria") { store.updateSettings { $0.novaMemoryEnabled = true } }
                        .accessibilityIdentifier("topics.memory")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.Colors.background)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Temas que sigues")
        .navigationBarTitleDisplayMode(.inline)
        // Al volver, si hay un tema nuevo, Focus lo mira sin esperar a mañana.
        .onDisappear { store.lookAtNewTopics() }
    }

    private var intro: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("¿Qué sigo por ti?").font(.headline)
                Text("Tu equipo, un artista, un juego. Lo miro en internet y te escribo solo cuando viene o pasa algo: un partido, un concierto, un estreno.")
                    .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
        }
    }

    private func following(_ topics: [FollowedTopics.Topic]) -> some View {
        Section {
            ForEach(topics) { topic in
                HStack(spacing: 12) {
                    Image(systemName: topic.kind.symbol).foregroundStyle(Theme.Colors.focusAccent).frame(width: 26).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(topic.name).foregroundStyle(Theme.Colors.textPrimary)
                        Text(FollowedTopics.status(topic, seen: store.dayNotes.topicsSeen ?? [:])).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("topics.row.\(topic.name)")
                    Spacer(minLength: 8)
                    Button { remove(topic) } label: {
                        Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(Theme.Colors.textSecondary)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    // En una lista, un botón sin estilo propio responde al tocar cualquier parte de la fila.
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Dejar de seguir: \(topic.name)")
                    .accessibilityIdentifier("topics.remove.\(topic.name)")
                }
            }
            if let removed {
                HStack {
                    Text("Quité «\(FollowedTopics.read(removed.value).name)».").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    Spacer(minLength: 8)
                    Button("Deshacer") {
                        memory.upsert(removed)
                        self.removed = nil
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("topics.undo")
                }
                .frame(minHeight: 44)
            }
        } header: { Text("Sigo por ti") }
    }

    private var adding: some View {
        Section {
            ChipFlow(spacing: 8) {
                ForEach(FollowedTopics.Kind.allCases) { option in
                    Button {
                        HapticManager.shared.tick()
                        kind = option
                        (problem, added) = (nil, nil)
                        writing = true
                    } label: {
                        Text(option.label).font(.footnote.weight(.medium))
                            .foregroundStyle(kind == option ? Color.white : Theme.Colors.textPrimary)
                            .padding(.horizontal, 13).frame(minHeight: 36)
                            .background(kind == option ? Theme.Colors.actionFill : Theme.Colors.background, in: Capsule())
                            .focusTapTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(kind == option ? .isSelected : [])
                    .accessibilityIdentifier("topics.kind.\(option.rawValue)")
                }
            }
            .padding(.vertical, 4)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            HStack(spacing: 8) {
                TextField(kind.question, text: $draft)
                    .focused($writing)
                    .submitLabel(.done)
                    .autocorrectionDisabled()
                    .onSubmit(add)
                    .onChange(of: draft) { _, text in
                        problem = nil
                        if !text.isEmpty { added = nil }
                    }
                    .accessibilityIdentifier("topics.name")
                Button("Seguir", action: add)
                    .buttonStyle(.borderless)
                    .fontWeight(.semibold)
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("topics.add")
            }
            .frame(minHeight: 44)
            .listRowSeparator(.hidden, edges: .bottom)
            if let problem {
                Text(problem).font(.footnote).foregroundStyle(Theme.Colors.danger).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("topics.problem")
            } else if let added {
                Label("Ya sigo «\(added)».", systemImage: "checkmark").font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.success)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("topics.added")
            }
        } header: { Text("Agregar") } footer: { footer }
    }

    private var full: some View {
        Section { } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Sigo hasta \(FollowedTopics.limit) temas. Quita uno para agregar otro.")
                footer
            }
        }
    }

    private var footer: some View {
        Text("Cada vez que preparo tus mensajes miro uno. En la búsqueda van el nombre del tema, la fecha y tu país; nada más sobre ti. Los temas se guardan en este iPhone.")
    }

    private var silent: some View {
        Section {
            Text("Para contarte lo que pase te escribo durante el día, y ahora eso está apagado.")
                .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
            if NovaAIConsent.granted {
                Button("Encender los mensajes del día") { Task { await store.setDayNotesEnabled(true) } }
                    .accessibilityIdentifier("topics.enable")
            } else {
                Text("Se enciende en Ajustes › Mensajes del día.").font(.subheadline)
            }
        }
    }

    private func add() {
        do {
            guard let topic = try memory.follow(draft, kind: kind) else { return }
            HapticManager.shared.success()
            draft = ""
            (problem, removed, added) = (nil, nil, topic.name)
            AccessibilityNotification.Announcement("Desde ahora sigo este tema: \(topic.name)").post()
        } catch {
            problem = (error as? FollowedTopics.Problem)?.message ?? FollowedTopics.Problem.notSaved.message
        }
    }

    private func remove(_ topic: FollowedTopics.Topic) {
        HapticManager.shared.tick()
        added = nil
        withAnimation(.easeOut(duration: 0.2)) { removed = memory.unfollow(topic) }
    }
}
