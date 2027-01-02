import SwiftUI

/// Ajustes › «Qué puede hacer Focus»: todo por temas, y no por actualización como en Novedades. Al tocar algo se ve su ejemplo, y desde
/// ahí se prueba. Al final, la bienvenida otra vez.
struct GuideView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager
    let onWelcome: () -> Void
    @State private var opened: WhatsNew.Feature?

    /// Lo que la persona puede hacer, con el nombre que tiene en la app. Lo que Focus hace solo, o ya está a la vista, no va.
    static let themes: [(title: String, items: [(feature: WhatsNew.Feature, name: String)])] = [
        ("Tus cosas", [(.things, "Recordar dónde dejaste algo"), (.shopping, "Hacer las compras"), (.kits, "Saber qué llevar"), (.expiries, "Lo que está por vencer")]),
        ("Con otros", [(.loans, "Lo que te deben"), (.split, "Dividir la cuenta"), (.meet, "Encontrar cuándo juntarse"), (.mentions, "Qué decirle cuando se vean")]),
        ("Ahora mismo", [(.car, "Volver al auto"), (.spare, "Aprovechar un rato")]),
        ("Tu día", [(.dayPlan, "Armar mi día"), (.late, "Se me atrasó todo"), (.session, "Sesión de foco"), (.together, "Anotar varias cosas de una vez"),
                    (.repeats, "Lo que se repite"), (.places, "Avisarme al llegar a un lugar"), (.quietDay, "Ideas para un día libre")]),
        ("Con tus otras apps", [(.music, "Spotify y tu música"), (.rest, "Salud: sueño y ejercicio"), (.waze, "Waze y Google Maps"), (.reach, "WhatsApp y llamadas"),
                                (.school, "Canvas y Moodle"), (.copies, "Tu otro calendario")]),
        ("Lo hago por ti", [(.shifts, "Agendar desde una foto"), (.tapped, "Buscar algo en internet"), (.report, "Un pedido grande"), (.birthdays, "Cumpleaños y regalos"), (.goals, "Metas de la semana"),
                            (.topics, "Seguir un tema")]),
        ("A tu manera", [(.manner, "Cómo te habla"), (.hours, "A qué horas te escribe"), (.portrait, "Lo que sabe de ti"), (.modes, "Vacaciones, pruebas o calma"), (.look, "Color e ícono")]),
    ]

    var body: some View {
        FocusList(glow: 0.45) {
            ForEach(Self.themes, id: \.title) { theme in
                Section(theme.title) { ForEach(theme.items, id: \.feature) { row($0.feature, $0.name) } }
            }
            Section {
                Button("Ver la bienvenida otra vez", systemImage: "arrow.counterclockwise", action: onWelcome)
                    .accessibilityHint("Repite la bienvenida y muestra los primeros pasos que falten")
                    .accessibilityIdentifier("settings.tour")
            } footer: {
                Text("Lo que trajo cada actualización está en Novedades, más abajo en Ajustes.")
            }
        }
        .navigationTitle(SettingsPage.guide.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $opened) { feature in
            WhatsNewView(name: store.personName, again: [feature]).environmentObject(nav).environmentObject(toast)
        }
    }

    private func row(_ feature: WhatsNew.Feature, _ name: String) -> some View {
        Button { opened = feature } label: {
            HStack(spacing: 14) {
                Image(systemName: feature.symbol).font(.body.weight(.light)).foregroundStyle(Theme.Colors.focusAccent)
                    .iconColumn().leavesRoomForWords(from: .accessibility3).accessibilityHidden(true)
                Text(name).foregroundStyle(Theme.Colors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "play.circle").foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true)
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Muestra el ejemplo")
        .accessibilityIdentifier("guide.\(feature.rawValue)")
    }
}
