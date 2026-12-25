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
                        .accessibilityLabel("\(tone.displayName). \(tone.description) Por ejemplo: \(tone.example)")
                        .accessibilityAddTraits(tone == store.settings.novaPersonality ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("style.tone.\(tone.rawValue)")
                }
            } footer: {
                Text("Cambia sus respuestas, sus mensajes y tus avisos. Los mensajes que ya te escribió hoy quedan igual.")
            }
            if showsPace {
                Section {
                    NavigationLink { WritingSettings() } label: { LabeledContent("Cuándo te escribe", value: store.assistantPace.label) }
                        .accessibilityIdentifier("style.pace")
                }
            }
        }
        .navigationTitle("Cómo te habla")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toneRow(_ tone: NovaPersonality) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(tone.displayName).font(.body.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text(tone.description).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                Text(tone.example)
                    .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            check(tone == store.settings.novaPersonality)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func check(_ selected: Bool) -> some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .font(.title3).foregroundStyle(selected ? Theme.Colors.focusAccent : Theme.Colors.textTertiary)
            .accessibilityHidden(true)
    }

    private func pick(_ tone: NovaPersonality) {
        guard tone != store.settings.novaPersonality else { return }
        if store.updateSettings({ $0.novaPersonality = tone }) { HapticManager.shared.tick() }
    }
}
