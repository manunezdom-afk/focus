import SwiftUI
import UIKit

/// Ajustes → Conexiones: las otras apps que Focus puede leer.
struct ConnectionsView: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var connections = ConnectionsStore.shared

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Mientras más ve, más te ayuda.")
                        .font(.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("Conecta las apps que ya usas y Focus las tendrá en cuenta cuando le escribas. Solo lee: nunca cambia nada en ellas.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)
            }
            Section {
                ForEach(Connector.available) { connector in
                    NavigationLink { ConnectorView(connector: connector) } label: { row(connector) }
                        .accessibilityIdentifier("connections.\(connector.rawValue)")
                }
            } footer: {
                Text("Tú eliges cuáles, y puedes desconectarlas cuando quieras.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.Colors.background)
        .navigationTitle("Conexiones")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { connections.refresh() }
    }

    private func row(_ connector: Connector) -> some View {
        HStack(spacing: 14) {
            IconBadge(symbol: connector.symbol, tint: Theme.Colors.focusAccent, size: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(connector.name).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                Text(status(connector) ?? connector.summary)
                    .font(.footnote)
                    .foregroundStyle(connections.needsReconnect(connector) ? Theme.Colors.warning : Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if isOn(connector), !connections.needsReconnect(connector) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Colors.focusAccent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func isOn(_ connector: Connector) -> Bool {
        connector == .calendar ? store.showsPhoneCalendar : connections.isConnected(connector)
    }

    private func status(_ connector: Connector) -> String? {
        if connections.needsReconnect(connector) { return "Hay que conectar de nuevo" }
        guard isOn(connector) else { return nil }
        if connector == .calendar, store.settings.assistantUsesCalendar != true { return "Conectado, pero el asistente no lo usa" }
        guard let account = connections.records[connector]?.account else { return "Conectado" }
        return "Conectado · \(account)"
    }
}

/// Una conexión: qué lee Focus, qué se envía a la IA y el botón para conectar o desconectar. Todo eso
/// está antes del botón. El permiso del iPhone lo pide después el sistema.
struct ConnectorView: View {
    let connector: Connector

    @Environment(\.focusSignIn) private var focusSignIn
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var connections = ConnectionsStore.shared
    @State private var problem: String?
    @State private var deniedByPhone = false
    @State private var asksToDisconnect = false
    @State private var requestingCalendar = false

    private var isOn: Bool {
        connector == .calendar ? store.showsPhoneCalendar : connections.isConnected(connector)
    }
    private var needsReconnect: Bool { connections.needsReconnect(connector) }
    private var isBusy: Bool { connections.connecting != nil || requestingCalendar }
    private var lacksAccount: Bool { connector.needsAccount && store.syncCredentials == nil && !previewsAccount }

    var body: some View {
        List {
            header
            if isOn { state } else { offer }
            if connector == .calendar { calendarGuide }
            details
            examples
            if isOn { disconnection }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.Colors.background)
        .navigationTitle(connector.name)
        .navigationBarTitleDisplayMode(.inline)
        .alert("No se conectó", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            if deniedByPhone { Button("Abrir Ajustes del iPhone", action: openSettings) }
            Button("Entendido", role: .cancel) {}
        } message: { Text(problem ?? "") }
        .confirmationDialog("¿Desconectar \(connector.name)?", isPresented: $asksToDisconnect, titleVisibility: .visible) {
            Button("Desconectar", role: .destructive, action: disconnect)
            Button("Cancelar", role: .cancel) {}
        } message: { Text(disconnectNote) }
    }

    // MARK: - Partes

    private var header: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                IconBadge(symbol: connector.symbol, tint: Theme.Colors.focusAccent, size: 52).accessibilityHidden(true)
                Text(connector.promise)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 6)
        }
    }

    private var offer: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Label(connector.reads, systemImage: "eye")
                Label("Focus no crea, cambia ni borra nada ahí.", systemImage: "lock")
                Label(connector.sharing, systemImage: "arrow.up.forward")
            }
            .font(.subheadline)
            .foregroundStyle(Theme.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
            Button { lacksAccount ? focusSignIn() : connect() } label: { Text(isBusy ? "Conectando…" : lacksAccount ? "Entrar con mi cuenta" : connectLabel) }
                .buttonStyle(FocusPrimaryButtonStyle())
                .disabled(isBusy)
                .padding(.vertical, 6)
                .accessibilityIdentifier("connector.connect")
        } footer: {
            if lacksAccount { Text(connector == .google ? "La conexión queda en tu cuenta de Focus." : "El asistente es quien usa esta conexión, y funciona con tu cuenta de Focus.") }
        }
    }

    /// Apple pide que el botón previo a su alerta no diga «Permitir».
    private var connectLabel: String {
        switch connector {
        case .calendar, .reminders: return "Conectar"
        case .google: return "Entrar con Google"
        default: return "Entrar en \(connector.name)"
        }
    }

    @ViewBuilder
    private var state: some View {
        Section {
            if needsReconnect {
                Label(connector == .reminders ? "El iPhone ya no le da permiso a Focus." : "El permiso venció o lo quitaste en \(connector.name).",
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Theme.Colors.warning)
                    .fixedSize(horizontal: false, vertical: true)
                Button(isBusy ? "Conectando…" : "Conectar de nuevo", action: connect)
                    .disabled(isBusy)
                    .accessibilityIdentifier("connector.reconnect")
            } else {
                Label("Conectado", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Colors.focusAccent)
                    .accessibilityIdentifier("connector.connected")
                if let account = connections.records[connector]?.account { LabeledContent("Cuenta", value: account) }
                if let found = connections.items[connector], connector != .notion {
                    LabeledContent("Leyó", value: count(connector == .google ? connections.googleEvents.count : found.count))
                        .accessibilityIdentifier("connector.count")
                }
                if connector != .calendar, connector != .notion {
                    Button(connections.reading.contains(connector) ? "Leyendo…" : "Leer ahora") { connections.read(connector) }
                        .disabled(connections.reading.contains(connector))
                }
                if connections.problems[connector] != nil, !connections.reading.contains(connector) {
                    Label(connections.items[connector] == nil ? "No se pudo leer. Revisa tu conexión a internet e inténtalo de nuevo."
                          : "No se pudo leer de nuevo. Focus usa lo último que alcanzó a leer.", systemImage: "wifi.exclamationmark")
                        .font(.footnote)
                        .foregroundStyle(Theme.Colors.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        if connector == .calendar {
            Section {
                Toggle("El asistente también los usa", isOn: Binding(
                    get: { store.settings.assistantUsesCalendar == true },
                    set: { value in store.updateSettings { $0.assistantUsesCalendar = value } }
                ))
                .accessibilityIdentifier("connector.calendar.assistant")
            } footer: { Text(connector.sharing) }
        }
    }

    /// Focus lee los calendarios que ya están en el iPhone: para ver el de Google o el del trabajo basta con agregarlo ahí.
    private var calendarGuide: some View {
        Section {
            step(1, "Abre la app Ajustes de tu iPhone.")
            step(2, Self.accountsPath)
            step(3, "Toca «Añadir cuenta», elige Google o Microsoft y deja encendido «Calendarios».")
        } header: {
            Text("Para traer Google u Outlook")
        } footer: {
            Text("Si ya ves esos eventos en la app Calendario, no tienes que hacer nada más.")
        }
    }

    private static var accountsPath: String {
        if #available(iOS 18, *) { return "Entra en Apps → Calendario → Cuentas de calendario." }
        return "Entra en Calendario → Cuentas."
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.Colors.focusAccent)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var details: some View {
        if isOn, connector != .calendar {
            Section("Qué usa Focus") {
                Label(connector.reads, systemImage: "eye")
                Label("Focus no crea, cambia ni borra nada ahí.", systemImage: "lock")
                Label(connector.sharing, systemImage: "arrow.up.forward")
            }
            .font(.subheadline)
            .foregroundStyle(Theme.Colors.textSecondary)
        }
    }

    private var examples: some View {
        Section("Puedes pedirle") {
            ForEach(connector.examples, id: \.self) { example in
                Label("«\(example)»", systemImage: "quote.opening")
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var disconnection: some View {
        Section {
            Button("Desconectar", role: .destructive) { asksToDisconnect = true }
                .accessibilityIdentifier("connector.disconnect")
        } footer: {
            if connector == .todoist { Text("Para quitar también el permiso en Todoist: Ajustes → Integraciones, dentro de Todoist.") }
        }
    }

    private var disconnectNote: String {
        switch connector {
        case .calendar: return "Tus eventos del iPhone dejan de verse en Focus. El Calendario no cambia."
        case .google: return "Tus eventos de Google dejan de verse en Focus. Allá no se borra nada."
        case .reminders: return "Focus deja de leer tus recordatorios. No se borra ninguno."
        default: return "Focus borra su llave de este iPhone y deja de leer \(connector.name). Ahí no se borra nada."
        }
    }

    private func count(_ value: Int) -> String {
        switch connector {
        case .gmail: return value == 1 ? "1 correo reciente" : "\(value) correos recientes"
        case .reminders: return value == 1 ? "1 recordatorio" : "\(value) recordatorios"
        case .google: return value == 1 ? "1 evento próximo" : "\(value) eventos próximos"
        default: return value == 1 ? "1 tarea" : "\(value) tareas"
        }
    }

    // MARK: - Acciones

    private func connect() {
        guard !isBusy else { return }
        Task {
            if connector == .calendar {
                requestingCalendar = true
                let granted = await store.connectSystemCalendar()
                requestingCalendar = false
                if granted {
                    // Lo que se envía a la IA está escrito arriba del botón, y el interruptor queda a la vista.
                    store.updateSettings { $0.assistantUsesCalendar = true }
                    return HapticManager.shared.success()
                }
                deniedByPhone = true
                problem = "Focus no tiene permiso para ver tu calendario. Actívalo en Ajustes del iPhone → Privacidad y seguridad → Calendarios → Focus."
                return
            }
            do {
                try await connections.connect(connector)
                if connections.isConnected(connector) { HapticManager.shared.success() }
            } catch {
                let reason = error as? ConnectorError ?? .unavailable
                deniedByPhone = reason == .denied && connector == .reminders
                problem = reason.message(for: connector)
            }
        }
    }

    private func disconnect() {
        if connector == .calendar {
            store.updateSettings {
                $0.showSystemCalendar = false
                // El permiso para la IA termina aquí: si vuelve a mostrarlo, se le pregunta otra vez.
                if $0.assistantUsesCalendar == true { $0.assistantUsesCalendar = nil }
            }
            store.refreshSystemEvents()
        } else { connections.disconnect(connector) }
        HapticManager.shared.tick()
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private var previewsAccount: Bool {
        #if DEBUG
        return ConnectionsStore.isPreview
        #else
        return false
        #endif
    }
}
