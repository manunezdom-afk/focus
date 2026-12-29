import SwiftUI

/// Cómo habla Focus. Se entra desde Ajustes, desde lo que Focus sabe de la persona y desde las novedades.
struct AssistantStyleView: View {
    @EnvironmentObject private var store: FocusDataStore
    /// Fuera de Ajustes, cuánto escribe no está a la vista.
    var showsPace = true

    var body: some View {
        FocusForm {
            Section {
                ForEach(NovaPersonality.allCases) { tone in
                    Button { pick(tone) } label: { toneRow(tone) }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(tone.displayName). \(tone.description) Por ejemplo: \(OwnClock.show(tone.example, certain: true))")
                        .accessibilityAddTraits(tone == store.settings.novaPersonality ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("style.tone.\(tone.rawValue)")
                }
            } footer: {
                Text("Cambia sus respuestas, sus mensajes y tus avisos. Los mensajes que ya te escribió hoy quedan igual.")
            }
            if showsPace {
                Section {
                    NavigationLink { WritingSettings() } label: { ValueRow("Cuándo te escribe", store.assistantPace.label) }
                        .accessibilityIdentifier("style.pace")
                }
            }
        }
        .navigationTitle("Cómo te habla")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toneRow(_ tone: NovaPersonality) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Text(tone.displayName).font(.body.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text(tone.description).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                Text(OwnClock.show(tone.example, certain: true))
                    .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            ChoiceMark(isOn: tone == store.settings.novaPersonality)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func pick(_ tone: NovaPersonality) {
        guard tone != store.settings.novaPersonality else { return }
        if store.updateSettings({ $0.novaPersonality = tone }) { HapticManager.shared.tick() }
    }
}
