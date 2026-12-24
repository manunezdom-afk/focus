import AppIntents
import SwiftUI

/// Cómo pedirle algo a Focus sin buscar la app.
struct ShortcutsHelpView: View {
    private struct Phrase: Identifiable {
        let id: String, say: String, does: String, symbol: String
    }

    private let phrases = [
        Phrase(id: "tell", say: "«Oye Siri, dile a Focus»", does: "Te pregunta qué decirle, lo dictas y se envía.", symbol: "text.bubble"),
        Phrase(id: "today", say: "«Oye Siri, qué tengo hoy en Focus»", does: "Te lo dice sin abrir la app.", symbol: "calendar"),
        Phrase(id: "talk", say: "«Oye Siri, hablar con Focus»", does: "Se abre ya escuchando.", symbol: "mic")]

    var body: some View {
        Form {
            Section {
                ForEach(phrases) { phrase in
                    HStack(alignment: .top, spacing: 14) {
                        IconBadge(symbol: phrase.symbol, tint: Theme.Colors.focusAccent, size: 36)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(phrase.say).font(.body.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                            Text(phrase.does).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 2)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("shortcuts.\(phrase.id)")
                }
            } header: {
                Text("Con Siri")
            } footer: {
                Text("Siri tiene que estar en español. Lo que dices lo entiende Siri; a Focus le llega solo el texto.")
            }
            Section {
                step(1, "Abre Ajustes del iPhone y entra a «Botón de acción».")
                step(2, "Desliza hasta «Atajo» y toca «Elegir un atajo».")
                step(3, "Busca Focus y elige «Hablar».")
            } header: {
                Text("Con el botón de acción")
            } footer: {
                Text("El botón de acción está en el iPhone 15 Pro y en los modelos posteriores. Al mantenerlo presionado, Focus se abre escuchando.")
            }
            if #available(iOS 18.0, *) {
                Section {
                    Text("Abre el Centro de control, toca el botón «+», elige «Agregar un control» y busca Focus.")
                        .foregroundStyle(Theme.Colors.textPrimary)
                } header: {
                    Text("En el Centro de control")
                } footer: {
                    Text("También puedes ponerlo en la pantalla de bloqueo, en el lugar de la linterna o de la cámara.")
                }
            }
            Section {
                ShortcutsLink()
                    .shortcutsLinkStyle(.automatic)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("shortcuts.link")
            }
        }
        .scrollContentBackground(.hidden)
        .background { FocusAmbientBackground(intensity: 0.3) }
        .tint(Theme.Colors.focusAccent)
        .navigationTitle("Siri y botón de acción")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Theme.Colors.focusAccent)
            Text(text).foregroundStyle(Theme.Colors.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
