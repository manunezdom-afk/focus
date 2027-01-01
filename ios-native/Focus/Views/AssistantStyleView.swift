import SwiftUI

/// Cómo habla Focus: con qué tono, cuánto se extiende y lo que la persona agregue. Arriba se oye cómo queda. Se entra desde
/// Ajustes, desde lo que Focus sabe de la persona y desde las novedades.
struct AssistantStyleView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var auth: AuthStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Fuera de Ajustes, cuánto escribe no está a la vista.
    var showsPace = true
    @State private var own = ""
    @FocusState private var isWriting: Bool

    private var tone: NovaPersonality { store.settings.novaPersonality }
    /// Sin cuenta no conversa: solo cambian sus avisos.
    private var talks: Bool { auth.isLoggedIn }

    var body: some View {
        FocusForm {
            Section { sample }
            Section {
                ForEach(NovaPersonality.allCases) { option in
                    Button { pick(option) } label: { toneRow(option) }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(option.displayName). \(option.description) Por ejemplo: \(OwnClock.show(option.reply(store.settings.replies), certain: true))")
                        .accessibilityAddTraits(option == tone ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("style.tone.\(option.rawValue)")
                }
            } header: {
                Text("Con qué tono")
            } footer: {
                Text(talks ? "Cambia lo que te contesta, lo que te escribe y tus avisos." : "Cambia cómo están escritos tus avisos. Con una cuenta, también cómo te contesta.")
            }
            if talks { ownWords }
            NameSection()
            if showsPace {
                Section {
                    NavigationLink { WritingSettings() } label: { ValueRow("Cuándo te escribe", store.assistantPace.label) }
                        .accessibilityIdentifier("style.pace")
                }
            }
        }
        .navigationTitle("Cómo te habla")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { own = store.settings.ownStyle ?? "" }
        .onChange(of: isWriting) { _, writing in if !writing { saveOwn() } }
        .onDisappear { saveOwn() }
    }

    // MARK: Cómo queda

    private var sample: some View {
        VStack(alignment: .leading, spacing: 14) {
            if talks {
                Text("Hoy no alcancé a hacer el informe")
                    .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            HStack(alignment: .top, spacing: 10) {
                FocusOrbits(size: 22).accessibilityHidden(true)
                Turning(tone.rawValue + store.settings.replies.rawValue) {
                    Text(OwnClock.show(talks ? tone.reply(store.settings.replies) : tone.example, certain: true))
                        .font(.body).foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("style.sample")
            }
            if talks { length }
        }
        .padding(.vertical, 8)
    }

    /// Al lado de la respuesta que cambia: se ve al tiro qué hace.
    @ViewBuilder private var length: some View {
        let chosen = Binding(get: { store.settings.replies }, set: { value in
            guard value != store.settings.replies else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { _ = store.updateSettings { $0.replyLength = value == .normal ? nil : value } }
            HapticManager.shared.tick()
        })
        if typeSize.isAccessibilitySize {
            ChoiceRow("Cuánto se extiende", ReplyLength.allCases, selection: chosen) { $0.label }.accessibilityIdentifier("style.length")
        } else {
            Picker("Cuánto se extiende", selection: chosen) {
                ForEach(ReplyLength.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(minHeight: 44)
            .accessibilityIdentifier("style.length")
        }
    }

    private func toneRow(_ option: NovaPersonality) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(option.displayName).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                Text(option.description).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            ChoiceMark(isOn: option == tone)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private func pick(_ option: NovaPersonality) {
        guard option != tone else { return }
        var saved = false
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { saved = store.updateSettings { $0.novaPersonality = option } }
        if saved { HapticManager.shared.tick() }
    }

    // MARK: Con sus palabras

    private var ownWords: some View {
        Section {
            TextField("Dilo como quieras", text: $own, axis: .vertical)
                .lineLimit(1...4)
                .submitLabel(.done)
                .focused($isWriting)
                // Con varias líneas, «Listo» escribía un salto en vez de cerrar el teclado.
                .onChange(of: own) { _, text in
                    if text.contains("\n") { own = text.replacingOccurrences(of: "\n", with: " "); isWriting = false }
                    if own.count > OwnStyle.limit { own = String(own.prefix(OwnStyle.limit)) }
                }
                .accessibilityIdentifier("style.own")
            ChipFlow(spacing: 8) {
                ForEach(OwnStyle.ideas, id: \.self) { idea in
                    let isOn = OwnStyle.has(idea, in: own)
                    Button {
                        own = OwnStyle.toggling(idea, in: own)
                        saveOwn()
                        HapticManager.shared.tick()
                    } label: {
                        Text(idea).font(.footnote.weight(.medium))
                            .foregroundStyle(isOn ? Color.white : Theme.Colors.textPrimary)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(isOn ? Theme.Colors.actionFill : Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                            .focusTapTarget()
                    }
                    .buttonStyle(.borderless)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("style.idea")
                }
            }
            .padding(.vertical, 2)
        } header: {
            Text("Algo más sobre cómo te habla")
        } footer: {
            Text("Vale para lo que te contesta y te escribe. Lo que hace por ti no cambia.")
        }
    }

    private func saveOwn() {
        let said = OwnStyle.clean(own)
        guard said != (store.settings.ownStyle ?? "") else { return }
        store.updateSettings { $0.ownStyle = said.isEmpty ? nil : said }
        if own != said, !isWriting { own = said }
    }
}
