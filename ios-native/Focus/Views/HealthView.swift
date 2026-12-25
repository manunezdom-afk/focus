import SwiftUI

/// Sueño y ejercicio, leídos de Salud con permiso de la persona. Está en Ajustes y en Novedades.
struct HealthView: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var reader = HealthReader.shared
    @State private var isAsking = false
    @State private var couldNotAsk = false

    private var isOn: Bool { store.settings.usesHealth == true }

    var body: some View {
        Form {
            Section {
                Toggle("Mirar en Salud", isOn: Binding(get: { isOn || isAsking }, set: turn))
                    .disabled(isAsking)
                    .accessibilityIdentifier("health.toggle")
                if isOn, let rest = reader.rest {
                    Text(rest.summary(now: NovaResponder.referenceNow))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("health.summary")
                }
            } footer: {
                Text(note)
            }
            Section("Para qué me sirve") {
                use("moon.zzz", "Si dormiste poco, te propongo pasar a mañana lo que puede esperar.")
                use("figure.run", "Tus entrenamientos cuentan para tus metas, aunque no estén en tu agenda.")
            }
        }
        .scrollContentBackground(.hidden)
        .background { FocusAmbientBackground(intensity: 0.3) }
        .tint(Theme.Colors.focusAccent)
        .navigationTitle("Sueño y ejercicio")
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.refreshRest() }
    }

    private var note: String {
        if couldNotAsk { return "No pude pedir el permiso de Salud. Intenta otra vez en un momento." }
        // iOS no dice si el permiso falta: se ve igual que no tener nada anotado.
        if isOn, reader.rest?.slept == nil { return "Si Salud sí tiene tu sueño, revisa el permiso: en la app Salud toca tu foto, luego «Apps» y «Focus»." }
        return "Se lee y se calcula en este iPhone. Cuánto dormiste y qué entrenaste no se guarda ni sale de aquí: tampoco lo recibe el asistente."
    }

    private func use(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.Colors.focusAccent)
        }
    }

    private func turn(_ on: Bool) {
        isAsking = on
        Task {
            couldNotAsk = !(await store.useHealth(on))
            isAsking = false
        }
    }
}
