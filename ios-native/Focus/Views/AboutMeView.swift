import SwiftUI

/// Lo que Focus sabe de la persona, por tema. Todo se puede corregir, agregar o borrar.
struct AboutMeView: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var memory = NovaMemoryStore.shared
    var onAsk: ((String) -> Void)?
    /// En Ajustes, cómo te habla y los cumpleaños ya están en la página de afuera.
    var isInSettings = false

    @State private var asking: Asking?
    @State private var editing: NovaMemory?
    @State private var draft = ""
    /// Lo que se está contando, en la misma página.
    @State private var more = ""
    @FocusState private var isTelling: Bool
    @State private var problem: String?
    @State private var showClearAll = false

    private struct Asking: Identifiable {
        let id = UUID()
        var only: KnowMeView.Page?
    }

    private var about: AboutMe { AboutMe(memory.activeMemories) }

    var body: some View {
        let about = about
        FocusList {
            summary(about)
            uses(about)
            Section {
                if !isInSettings {
                    NavigationLink { AssistantStyleView() } label: {
                        ValueRow("Cómo te habla", store.settings.novaPersonality.displayName)
                    }
                    .accessibilityIdentifier("about.style")
                    NavigationLink { BirthdaysView() } label: { counted("Cumpleaños", store.birthdayBook.people.count) }
                    .accessibilityIdentifier("about.birthdays")
                }
                NavigationLink("Tus costumbres") { HabitSettings() }.accessibilityIdentifier("about.habits")
                if store.settings.novaMemoryEnabled {
                    NavigationLink("Tus metas") { GoalsView() }.accessibilityIdentifier("about.goals")
                    NavigationLink { TopicsView() } label: { counted("Temas que sigues", FollowedTopics.all(memory.activeMemories).count) }
                    .accessibilityIdentifier("about.topics")
                }
            }
            ForEach(AboutTopic.allCases.filter { about.known[$0] != nil }) { topic in
                Section {
                    ForEach(about.known[topic] ?? []) { row($0) }
                    Group {
                        Button { asking = Asking(only: .topic(topic)) } label: {
                            Label(topic == .gente ? "Agregar a alguien" : "Cambiar mi respuesta", systemImage: topic == .gente ? "plus" : "pencil")
                        }
                        .accessibilityIdentifier("about.change.\(topic.rawValue)")
                    }
                } header: { Label(topic.title, systemImage: topic.symbol) }
            }
            if !about.strangers.isEmpty {
                Section {
                    ForEach(about.strangers.suffix(6)) { person in
                        Button { asking = Asking(only: .person(person.value)) } label: { opens("¿Quién es \(person.value)?") }
                            .accessibilityIdentifier("about.person.\(person.value)")
                    }
                } header: { Text("Aparecen en tu agenda") }
            }
            if !about.others.isEmpty {
                Section("Otras cosas") { ForEach(about.others) { row($0) } }
            }
            if !about.missing.isEmpty, !about.isEmpty {
                Section("Lo que todavía no sabe") {
                    ForEach(about.missing) { topic in
                        Button { asking = Asking(only: .topic(topic)) } label: { opens(topic.question) }
                            .accessibilityIdentifier("about.missing.\(topic.rawValue)")
                    }
                }
            }
            Section {
                TextField("Por ejemplo: tengo un perro", text: $more, axis: .vertical)
                    .lineLimit(1...4)
                    .submitLabel(.done)
                    .focused($isTelling)
                    .onChange(of: more) { _, text in
                        guard text.contains("\n") else { return }
                        more = text.replacingOccurrences(of: "\n", with: " ")
                        tell()
                    }
                    .accessibilityIdentifier("about.add")
                if !more.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button("Guardar") { tell() }.accessibilityIdentifier("about.add.save")
                }
            } header: {
                Text("Contarle otra cosa")
            } footer: {
                Text("Esto se guarda en este iPhone: no se copia a tu cuenta, y se pierde si borras la app. La IA lo usa para responderte, menos lo que diga «Solo en este iPhone».")
            }
            Section {
                Toggle("Recordar lo que le cuentas", isOn: Binding(
                    get: { store.settings.novaMemoryEnabled },
                    set: { value in store.updateSettings { $0.novaMemoryEnabled = value } }
                ))
                .accessibilityIdentifier("settings.memory")
            } footer: {
                Text("Si lo apagas, \(AssistantBrand.displayName) deja de aprender y de usar lo que sabe. No borra nada.")
            }
            if !about.isEmpty {
                Section { Button("Borrar todo lo que sabe", role: .destructive) { showClearAll = true }.accessibilityIdentifier("about.clear") }
            }
        }
        .navigationTitle(SettingsPage.about.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $asking) { KnowMeView(only: $0.only, onAsk: onAsk) }
        .alert("Corregir", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }), presenting: editing) { memory in
            TextField("Lo que recuerda", text: $draft)
            Button("Guardar") { save { try self.memory.correct(memory.id, to: draft) } }
            Button("Borrar", role: .destructive) { self.memory.delete(id: memory.id) }
            Button("Cancelar", role: .cancel) {}
        }
        .alert("¿Borrar todo lo que Focus sabe de ti?", isPresented: $showClearAll) {
            Button("Cancelar", role: .cancel) {}
            Button("Borrar todo", role: .destructive) { memory.clearAll(); HapticManager.shared.warning() }
        } message: { Text("Tus tareas y tu agenda no cambian. Esta acción no se puede deshacer.") }
        .alert("No se guardó", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("Entendido", role: .cancel) {}
        } message: { Text(problem ?? "") }
    }

    private func summary(_ about: AboutMe) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                if let portrait = about.portrait {
                    HStack(alignment: .top, spacing: 10) {
                        FocusOrbits(size: 22).accessibilityHidden(true)
                        Text(portrait.ownClock)
                            .font(.body).foregroundStyle(Theme.Colors.textPrimary).lineSpacing(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("about.portrait")
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(about.summary)
                        .font(about.portrait == nil ? .headline : .footnote).foregroundStyle(about.portrait == nil ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
                        .accessibilityIdentifier("about.summary")
                    ProgressView(value: Double(about.answered), total: Double(AboutMe.topicCount))
                        .tint(Theme.Colors.focusAccent).accessibilityHidden(true)
                }
                if !store.settings.novaMemoryEnabled || about.portrait == nil {
                    Text(store.settings.novaMemoryEnabled
                         ? "Mientras más sabe de ti, más calza lo que te propone. Contesta aquí o cuéntaselo conversando."
                         : "La memoria está apagada: Focus no usa nada de esto.")
                        .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                }
                Button(!store.settings.novaMemoryEnabled ? "Encender la memoria" : about.missing.isEmpty ? "Repasar mis respuestas" : about.isEmpty ? "Empezar" : "Contestar lo que falta") {
                    if store.settings.novaMemoryEnabled { asking = Asking() } else { store.updateSettings { $0.novaMemoryEnabled = true } }
                }
                .buttonStyle(FocusPrimaryButtonStyle())
                .accessibilityIdentifier("about.start")
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 6)
        }
    }

    /// Para qué le sirve: lo que Focus ya hace distinto con eso.
    @ViewBuilder private func uses(_ about: AboutMe) -> some View {
        let effects = about.effects
        if store.settings.novaMemoryEnabled, !effects.isEmpty {
            Section("Con eso, Focus") {
                ForEach(effects.prefix(4), id: \.self) { effect in
                    Label {
                        Text(effect.ownClock).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                    } icon: {
                        Image(systemName: "checkmark").font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityIdentifier("about.uses")
        }
    }

    private func tell() {
        let text = more.trimmingCharacters(in: .whitespacesAndNewlines)
        isTelling = false
        guard !text.isEmpty else { return }
        do { try memory.addFact(text); more = ""; HapticManager.shared.success() }
        catch { problem = NovaMemoryStore.AnswerProblem.message(error) }
    }

    /// Sin nada que contar va solo el nombre: con la letra grande el número pasa abajo, y vacío dejaba un renglón en blanco.
    @ViewBuilder private func counted(_ name: String, _ count: Int) -> some View {
        if count == 0 { Text(name) } else { ValueRow(name, "\(count)") }
    }

    private func row(_ memory: NovaMemory) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Button { draft = memory.value; editing = memory } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(memory.category == .courseAlias ? "\(memory.key) → \(memory.value)" : memory.value.ownClock)
                        .foregroundStyle(Theme.Colors.textPrimary).multilineTextAlignment(.leading)
                    let notes = [NovaMemoryPrivacy.isSensitive(key: memory.key, value: memory.value) ? "Solo en este iPhone" : nil, AboutMe.learnt(memory)].compactMap { $0 }
                    if !notes.isEmpty { Text(notes.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.Colors.textSecondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityHint("Toca para corregirlo")
            Button { self.memory.delete(id: memory.id); HapticManager.shared.tick() } label: {
                Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(Theme.Colors.textSecondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Borrar: \(memory.value)")
            .accessibilityIdentifier("memory.delete.\(memory.id.uuidString)")
        }
        // En una lista, un botón sin estilo propio responde al tocar cualquier parte de la fila.
        .buttonStyle(.borderless)
        .swipeActions { Button("Borrar", role: .destructive) { self.memory.delete(id: memory.id) }.tint(.red) }
    }

    private func opens(_ text: String) -> some View {
        HStack {
            Text(text).foregroundStyle(Theme.Colors.textPrimary).multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            RowArrow()
        }
        .contentShape(Rectangle())
    }

    private func save(_ action: () throws -> Void) {
        do { try action(); HapticManager.shared.success() }
        catch { problem = NovaMemoryStore.AnswerProblem.message(error) }
    }
}
