import SwiftUI

/// Cómo habla Focus y cuánto escribe por su cuenta. Se entra desde Ajustes, desde lo que Focus
/// sabe de la persona y desde las novedades.
struct AssistantStyleView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var auth: AuthStore
    @State private var changing: AssistantPace?
    /// Lo que eligió antes de permitir la IA.
    @State private var waiting: AssistantPace?

    /// Los mensajes escritos con IA piden una cuenta; sin ella queda el consejo diario del iPhone.
    private var paces: [AssistantPace] { auth.isLoggedIn ? AssistantPace.allCases : [.quiet, .one] }

    var body: some View {
        Form {
            Section {
                ForEach(NovaPersonality.allCases) { tone in
                    Button { pick(tone) } label: { toneRow(tone) }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(tone.displayName). \(tone.description) Por ejemplo: \(tone.example)")
                        .accessibilityAddTraits(tone == store.settings.novaPersonality ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("style.tone.\(tone.rawValue)")
                }
            } header: {
                Text("Cómo te habla")
            } footer: {
                Text("Cambia sus respuestas, sus mensajes y el texto de tus avisos. Los avisos que ya te programó toman el tono nuevo enseguida; los mensajes de hoy que ya escribió, no.")
            }
            Section {
                ForEach(paces) { pace in
                    Button { pick(pace) } label: {
                        HStack {
                            Text(pace.label).foregroundStyle(Theme.Colors.textPrimary)
                            Spacer(minLength: 8)
                            if changing == pace { ProgressView() } else { check(pace == store.assistantPace) }
                        }
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(pace == store.assistantPace ? .isSelected : [])
                    .accessibilityIdentifier("style.pace.\(pace.rawValue)")
                }
            } header: {
                Text("Cuánto te escribe")
            } footer: {
                Text(auth.isLoggedIn
                     ? "Cuenta lo que te escribe por su cuenta: preguntas, ideas y consejos. Tus recordatorios, tus alarmas y el resumen de la mañana llegan igual."
                     : "Sin una cuenta te llega, a lo más, un consejo al día calculado en este iPhone. Tus recordatorios y tus alarmas llegan igual.")
            }
        }
        .scrollContentBackground(.hidden)
        .background { FocusAmbientBackground(intensity: 0.3) }
        .tint(Theme.Colors.focusAccent)
        .navigationTitle("Cómo te habla")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(changing != nil)
        .sheet(isPresented: Binding(get: { waiting != nil }, set: { if !$0 { waiting = nil } })) {
            NovaAIConsentSheet {
                let pace = waiting
                store.grantAIConsent()
                waiting = nil
                if let pace { apply(pace) }
            } onDecline: { waiting = nil }
        }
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

    private func pick(_ pace: AssistantPace) {
        guard pace != store.assistantPace || pace == .one else { return }
        if auth.isLoggedIn, pace != .quiet, !NovaAIConsent.granted { waiting = pace } else { apply(pace) }
    }

    private func apply(_ pace: AssistantPace) {
        changing = pace
        Task { @MainActor in
            await store.setAssistantPace(pace)
            changing = nil
            HapticManager.shared.tick()
        }
    }
}
