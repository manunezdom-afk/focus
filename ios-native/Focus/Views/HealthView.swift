import SwiftUI

/// Ajustes › Salud: el sueño y los entrenamientos que ya están en la app Salud, con permiso de la persona. También se abre desde
/// Conexiones y desde Novedades.
struct HealthView: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var reader = HealthReader.shared
    @State private var isAsking = false
    @State private var couldNotAsk = false
    @State private var showsExample = false

    private var isOn: Bool { store.settings.usesHealth == true }
    private static let promise = "Se lee y se calcula en este iPhone. Cuánto dormiste y qué entrenaste no se guarda ni sale de aquí: tampoco lo recibe el asistente."

    var body: some View {
        FocusList {
            HowToHeader(symbol: "heart", title: "Si dormiste poco, te aliviano el día", detail: "Y lo que entrenas cuenta para tus metas, sin que tengas que anotarlo.")
            if isOn { found } else { offer }
            Section { ExampleRow(isShown: $showsExample) }
            if isOn {
                Section { Button("Desconectar", role: .destructive) { turn(false) }.accessibilityIdentifier("health.disconnect") } footer: { Text(Self.promise) }
            }
        }
        .navigationTitle("Salud")
        .navigationBarTitleDisplayMode(.inline)
        .example(.rest, isShown: $showsExample)
        .task { await store.refreshRest() }
    }

    private var offer: some View {
        Section {
            HowToSteps(steps: ["Conecta Salud. En la hoja que muestra el iPhone, activa todo y toca «Permitir».", Self.source,
                               "Y ya está. Si dormiste poco, ese día te propongo pasar a mañana lo que puede esperar."])
            Button { turn(true) } label: { Text(isAsking ? "Conectando…" : "Conectar con Salud") }
                .buttonStyle(FocusPrimaryButtonStyle())
                .disabled(isAsking)
                .padding(.vertical, 6)
                .accessibilityIdentifier("health.connect")
            if couldNotAsk {
                Label("No pude pedir el permiso de Salud. Intenta otra vez en un momento.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(Theme.Colors.warning).fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("Cómo se usa")
        } footer: {
            Text(Self.promise)
        }
    }

    /// Sin un reloj, Salud no sabe cuánto durmió: era lo primero que no se entendía.
    private static let source = "Duerme y entrena con tu Apple Watch, o con otro reloj o app que lo anote en Salud."

    private var found: some View {
        Section {
            Label { Text("Conectada").accessibilityIdentifier("health.connected") } icon: { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                .foregroundStyle(Theme.Colors.focusAccent)
            if let rest = reader.rest {
                line("moon.zzz", rest.night, id: "health.night")
                line("figure.run", rest.training(now: NovaResponder.referenceNow), id: "health.training")
            }
        } header: {
            Text("Lo que veo ahora")
        } footer: {
            // iOS no dice si el permiso falta: se ve igual que no tener nada anotado.
            if reader.rest?.slept == nil { Text("\(Self.source) Si ya lo haces, revisa el permiso: en la app Salud toca tu foto, luego «Apps» y «Focus».") }
            else { Text("Si dormiste poco, ese día te propongo pasar a mañana lo que puede esperar.") }
        }
    }

    private func line(_ symbol: String, _ text: String, id: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier(id)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true)
        }
    }

    private func turn(_ on: Bool) {
        isAsking = on
        Task {
            couldNotAsk = !(await store.useHealth(on))
            if on, !couldNotAsk { HapticManager.shared.success() }
            isAsking = false
        }
    }
}
