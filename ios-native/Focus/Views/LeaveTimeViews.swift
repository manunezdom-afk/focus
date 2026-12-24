import SwiftUI

/// Debajo de una actividad con lugar, en Hoy: a qué hora salir, o la oferta de avisarlo.
struct LeaveTimeRow: View {
    let event: FocusEvent
    let now: Date
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var asking = false

    var body: some View {
        if let trip = store.trip(to: event), event.startTime > now {
            Button {
                HapticManager.shared.tap()
                if let url = TravelTimes.route(to: trip.place, mode: trip.mode) { openURL(url) }
            } label: {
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
            .buttonStyle(.plain)
            .accessibilityHint("Abre la ruta en Mapas")
        } else if asking || store.offersLeaveAlert(for: event, now: now) {
            offer
        }
    }

    private var offer: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("¿Te aviso a qué hora salir?").font(.subheadline.weight(.semibold))
            Text("Con tu ubicación y el tráfico de Apple Maps.")
                .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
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

    var body: some View {
        Section {
            Toggle("Avisarme cuándo salir", isOn: Binding(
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
            ))
            .disabled(working)
            .accessibilityIdentifier("settings.leave")
            if store.settings.leaveAlertsOn {
                Picker("Cómo te mueves", selection: Binding(
                    get: { store.settings.travelMode ?? .driving },
                    set: { mode in store.updateSettings { $0.travelMode = mode } }
                )) {
                    ForEach(TravelMode.allCases) { Text($0.label).tag($0) }
                }
                .accessibilityIdentifier("settings.leave.mode")
            }
            if denied {
                Button("Permitir la ubicación en Ajustes del iPhone") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        } header: {
            Text("Llegar a tiempo")
        } footer: {
            Text("Para las actividades de hoy y mañana que tengan un lugar. Lo calculo con el tráfico de Apple Maps cada vez que abres Focus, desde donde estés en ese momento, y sumo \(LeaveTime.margin) minutos. Tu ubicación va a Apple para eso; Focus no la guarda.")
        }
        Section {
            Toggle("Mostrar lo de ahora", isOn: Binding(
                get: { store.settings.liveActivityOn },
                set: { enabled in store.updateSettings { $0.liveActivityEnabled = enabled } }
            ))
            .accessibilityIdentifier("settings.liveActivity")
        } header: {
            Text("Pantalla de bloqueo")
        } footer: {
            Text("Lo que estás haciendo, cuánto queda y qué sigue, sin desbloquear el iPhone. \(Self.startHint)")
        }
    }

    private static var startHint: String {
        if #available(iOS 26.0, *) { return "Aparece desde una hora antes si abres Focus; si no, la próxima actividad aparece sola al empezar." }
        return "Aparece al abrir Focus desde una hora antes."
    }
}
