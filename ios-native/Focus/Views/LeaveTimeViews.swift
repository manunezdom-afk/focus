import SwiftUI

/// Debajo de una actividad con lugar, en Hoy: a qué hora salir, o la oferta de avisarlo.
struct LeaveTimeRow: View {
    let event: FocusEvent
    let now: Date
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var asking = false

    var body: some View {
        if let trip = store.trip(to: event), event.startTime > now {
            way(trip)
            if let note = LeaveTime.lateNote(trip, now: now) {
                Button { ReachDesk.shared.ask = ReachAsk(who: store.known(in: event.title), means: store.writingMeans, text: note) } label: {
                    Label("Avisar que llegas tarde", systemImage: "message").labelStyle(WholeLabel(keepsIcon: true, isClose: true))
                        .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent).focusTapTarget()
                }
                .buttonStyle(.plain)
                .accessibilityHint("Deja escrito a qué hora llegas. Lo mandas tú")
                .accessibilityIdentifier("event.late")
            }
        } else if asking || store.offersLeaveAlert(for: event, now: now) {
            offer
        }
    }

    private func way(_ trip: Trip) -> some View {
        RouteButton(place: store.destination(of: event) ?? Destination(trip.place), mode: trip.mode) {
            HStack(spacing: 6) {
                Image(systemName: trip.mode.symbol).accessibilityHidden(true)
                Text(LeaveTime.line(trip, now: now)).multilineTextAlignment(.leading)
                Image(systemName: "arrow.up.right").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(trip.leaveAt <= now ? Theme.Colors.warning : Theme.Colors.focusAccent)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
    }

    private var offer: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("¿Te aviso a qué hora salir?").font(.subheadline.weight(.semibold))
            Text("Con tu ubicación y el tráfico de Apple Maps.")
                .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 16))
            layout {
                Button(action: enable) { Text(asking ? "Calculando…" : "Sí, avísame").focusTapTarget() }
                    .font(.subheadline.weight(.semibold))
                Button { store.declineLeaveAlerts() } label: { Text("Ahora no").focusTapTarget() }
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .buttonStyle(.borderless)
            .disabled(asking)
        }
        // Los dos textos: si lo lleva uno solo, el otro pierde su último renglón en un iPhone de 375 puntos.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func enable() {
        guard !asking else { return }
        asking = true
        Task { @MainActor in
            defer { asking = false }
            guard await store.enableLeaveAlerts() else {
                return toast.show(.warning("Falta el permiso de ubicación. Está en los Ajustes del iPhone, en Focus."))
            }
            if store.trip(to: event) == nil {
                toast.show(.warning("Quedó activado, pero no pude calcular este viaje. Lo intento otra vez al abrir Focus."))
            } else {
                toast.success("Listo. Te aviso cuándo salir")
            }
        }
    }
}

/// En Ajustes: la hora de salir y la pantalla de bloqueo.
struct DayCompanionSettings: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.openURL) private var openURL
    @State private var working = false
    @State private var denied = false
    private var routes: [RouteApp] { OutsideApps.shared.routes }

    var body: some View {
        Section {
            Toggle(isOn: Binding(
                get: { store.settings.leaveAlertsOn },
                set: { enabled in
                    denied = false
                    guard enabled else { return store.declineLeaveAlerts() }
                    working = true
                    Task { @MainActor in
                        denied = await !store.enableLeaveAlerts()
                        working = false
                    }
                }
            )) {
                SettingsLabel("Avisarme cuándo salir", "Para lo que tenga un lugar, según el tráfico")
            }
            .disabled(working)
            .accessibilityIdentifier("settings.leave")
            ChoiceRow("Cómo te mueves", TravelMode.allCases, selection: Binding(
                get: { store.settings.travelMode ?? .driving },
                set: { mode in store.updateSettings { $0.travelMode = mode } }
            )) { $0.label }
            .accessibilityIdentifier("settings.leave.mode")
            // Con Mapas sola no hay nada que elegir.
            if routes.count > 1 {
                ChoiceRow("Abrir el camino en", [nil] + routes.map(Optional.some), selection: Binding(
                    get: { store.routeApp },
                    set: { app in store.updateSettings { $0.routeApp = app } }
                )) { $0?.name ?? "Preguntarme" }
                .accessibilityIdentifier("settings.route")
            }
            if denied {
                Button("Permitir la ubicación en Ajustes del iPhone") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        } header: {
            Text("Llegar a tiempo")
        } footer: {
            Text("Se calcula con Apple Maps para hoy y mañana, desde donde estés al abrir Focus, con \(LeaveTime.margin) minutos de sobra. Tu ubicación va a Apple para eso; Focus no la guarda.")
        }
        Section {
            Toggle(isOn: Binding(
                get: { store.settings.liveActivityOn },
                set: { enabled in store.updateSettings { $0.liveActivityEnabled = enabled } }
            )) {
                SettingsLabel("Avisos con tarjeta", "Tus avisos y lo de ahora, en tu color")
            }
            .accessibilityIdentifier("settings.liveActivity")
        } header: {
            Text("Pantalla de bloqueo")
        } footer: {
            Text(Self.startHint)
        }
    }

    private static var startHint: String {
        if #available(iOS 26.0, *) { return "El iPhone deja preparar cinco a la vez: cada vez que abres Focus se ponen los próximos. Los demás llegan como los avisos de siempre." }
        return "Con iOS 26 o más nuevo, tus avisos llegan así. En este iPhone aparece lo de ahora al abrir Focus, desde una hora antes."
    }

}
