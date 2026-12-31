import SwiftUI
import UIKit

/// Ajustes → Conexiones: todas las apps con que trabaja Focus, las que lee y las que abre. Cada una lleva a su página, con sus pasos.
struct ConnectionsView: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var connections = ConnectionsStore.shared
    @ObservedObject private var links = LinkedCalendars.shared

    var body: some View {
        FocusList {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Focus con tus otras apps")
                        .font(.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("Toca una para ver cómo se usa. También puedes escribirme «conecta Spotify» o «conecta mi calendario».")
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)
            }
            Section {
                ForEach(Connector.available) { connector in
                    NavigationLink { ConnectorView(connector: connector) } label: {
                        row(connector.symbol, connector.name, status(connector) ?? connector.summary, isOn: isOn(connector) && !connections.needsReconnect(connector),
                            isBroken: connections.needsReconnect(connector) || cannotCopy(connector))
                    }
                    .accessibilityIdentifier("connections.\(connector.rawValue)")
                }
                NavigationLink { LinkedCalendarsView() } label: {
                    row("graduationcap", "Canvas, Moodle y otros", linked, isOn: !links.calendars.isEmpty && links.problems.isEmpty, isBroken: !links.problems.isEmpty)
                }
                .accessibilityIdentifier("connections.links")
                if HealthReader.isAvailable {
                    NavigationLink { HealthView() } label: {
                        row("heart", "Salud", store.settings.usesHealth == true ? "Conectada" : "Cómo dormiste y tus entrenamientos", isOn: store.settings.usesHealth == true)
                    }
                    .accessibilityIdentifier("connections.health")
                }
            } header: {
                Text("Focus las lee")
            } footer: {
                Text("Tú eliges cuáles, y puedes desconectarlas cuando quieras. No cambia nada de lo que tienes en ellas.")
            }
            Section {
                NavigationLink { MusicView() } label: {
                    row("music.note", "Spotify, Apple Music y otras", store.settings.focusMusic?.name ?? "Tu lista se abre sola al concentrarte", isOn: store.settings.focusMusic != nil)
                }
                .accessibilityIdentifier("connections.music")
                NavigationLink { RoutesView() } label: { row("map", "Waze, Google Maps y más", "El camino a tu próxima actividad, con un toque") }
                    .accessibilityIdentifier("connections.routes")
                NavigationLink { ReachHelpView() } label: { row("phone", "WhatsApp, llamadas y FaceTime", "Llama o escribe desde tus tareas y tu agenda") }
                    .accessibilityIdentifier("connections.reach")
            } header: {
                Text("Focus las abre")
            } footer: {
                Text("Las abre con lo que hace falta ya puesto. No entra en ellas ni lee lo que tienes ahí.")
            }
        }
        .navigationTitle("Conexiones")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            connections.refresh()
            links.refresh()
        }
    }

    /// Los que agregó con su enlace, o para qué sirve.
    private var linked: String {
        if let broken = links.calendars.first(where: { links.problems[$0.id] != nil }) { return links.problems[broken.id] == .gone ? "El enlace de \(broken.name) ya no sirve" : "No se pudo leer \(broken.name)" }
        return links.calendars.isEmpty ? "Tus pruebas y entregas, con el enlace de tu calendario" : ListFormatter.localizedString(byJoining: links.calendars.map(\.name))
    }

    private func row(_ symbol: String, _ name: String, _ detail: String, isOn: Bool = false, isBroken: Bool = false) -> some View {
        HStack(spacing: 14) {
            IconBadge(symbol: symbol, tint: Theme.Colors.focusAccent, size: 40)
                .accessibilityHidden(true)
                // «Recordatorios» se partía en dos.
                .leavesRoomForWords(from: .accessibility3)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(isBroken ? Theme.Colors.warning : Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if isOn {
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

    private func cannotCopy(_ connector: Connector) -> Bool { connector == .calendar && store.calendarCopies.target != nil && store.calendarCopyProblem != nil }

    private func status(_ connector: Connector) -> String? {
        if connections.needsReconnect(connector) { return "Hay que conectar de nuevo" }
        guard isOn(connector) else { return nil }
        if connector == .calendar, let target = store.calendarCopies.target {
            return cannotCopy(connector) ? "No se pudo copiar en \(target.name)" : "Conectado · copia lo tuyo en \(target.name)"
        }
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
    @State private var calendars: [CalendarCopies.Target] = []
    /// El calendario que eligió para copiar, mientras dice cómo.
    @State private var choosing: CalendarCopies.Target?
    @State private var asksAboutCopies = false

    private var isOn: Bool {
        connector == .calendar ? store.showsPhoneCalendar : connections.isConnected(connector)
    }
    private var needsReconnect: Bool { connections.needsReconnect(connector) }
    private var isBusy: Bool { connections.connecting != nil || requestingCalendar }
    private var lacksAccount: Bool { connector.needsAccount && store.syncCredentials == nil && !previewsAccount }

    var body: some View {
        FocusList {
            header
            if isOn { state } else { offer }
            if connector == .calendar, isOn { copying }
            if connector == .calendar { calendarGuide }
            details
            examples
            if isOn { disconnection }
        }
        .navigationTitle(connector.name)
        .navigationBarTitleDisplayMode(.inline)
        .alert("No se conectó", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            if deniedByPhone { Button("Abrir Ajustes del iPhone", action: openSettings) }
            Button("Entendido", role: .cancel) {}
        } message: { Text(problem ?? "") }
        .alert("¿Desconectar \(connector.name)?", isPresented: $asksToDisconnect) {
            Button("Desconectar", role: .destructive, action: disconnect)
            Button("Cancelar", role: .cancel) {}
        } message: { Text(disconnectNote) }
        .alert("¿Cómo se copian tus actividades?", isPresented: Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } }), presenting: choosing) { target in
            Button("Con sus nombres") { copy(to: target, hidesDetails: false) }
            Button("Solo como «Ocupado»") { copy(to: target, hidesDetails: true) }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in Text("Si otras personas ven ese calendario, también verán lo que copies.") }
        .alert("¿Quitar también lo que ya se copió?", isPresented: $asksAboutCopies) {
            Button("Quitarlo de ese calendario", role: .destructive) { stopCopying(removing: true) }
            Button("Dejarlo ahí") { stopCopying(removing: false) }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Son copias: en Focus no cambia nada.") }
        .onAppear(perform: readCalendars)
        .onReturn { readCalendars() }
        .onChange(of: isOn) { _, _ in readCalendars() }
    }

    // MARK: - Copiar lo de Focus

    /// Para quien también tiene que llevar otro calendario, como el del trabajo: con elegirlo, lo de Focus queda ahí.
    private var copying: some View {
        let copies = store.calendarCopies
        // El elegido sale siempre, aunque ya no esté en el iPhone.
        let gone = copies.target.map { target in calendars.contains { $0.id == target.id } ? [] : [target] } ?? []
        return Section {
            ChoiceRow("Copiar en", [nil] + (calendars + gone).map(Optional.some), selection: Binding(get: { store.calendarCopies.target }, set: choose)) { $0?.name ?? "Ninguno" }
                .accessibilityIdentifier("calendar.copy.place")
            if copies.target != nil {
                Toggle("Que solo se lea «Ocupado»", isOn: Binding(get: { store.calendarCopies.hidesDetails }, set: { store.hideDetailsInCalendar($0) }))
                    .accessibilityIdentifier("calendar.copy.busy")
                if let problem = store.calendarCopyProblem {
                    Label(problem.text, systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("calendar.copy.problem")
                    if problem == .notSaved { Button("Intentar de nuevo") { store.copyToCalendar() } }
                } else {
                    ValueRow("Copiadas", copied(copies)).accessibilityIdentifier("calendar.copy.count")
                }
            }
        } header: {
            Text("Lo de Focus en tu calendario")
        } footer: {
            Text(copies.target == nil ? "Si también llevas otro calendario, como el del trabajo, elígelo: lo que anotes en Focus quedará ahí. Lo que ya tiene no se toca."
                 : "Se copian tus actividades desde hoy, sin tus tareas ni recordatorios. Cámbialas en Focus: lo que muevas allá no vuelve.")
        }
    }

    private func copied(_ copies: CalendarCopies) -> String {
        let today = Calendar.current.startOfDay(for: Date()), count = copies.written.filter { $0.start >= today }.count
        if store.isCopyingToCalendar { return "Copiando…" }
        return count == 0 ? "Todavía ninguna" : count == 1 ? "1 actividad" : "\(count) actividades"
    }

    private func readCalendars() {
        guard connector == .calendar, isOn else { return }
        calendars = store.calendarsToCopyTo
    }

    private func choose(_ target: CalendarCopies.Target?) {
        guard target?.id != store.calendarCopies.target?.id else { return }
        if let target { choosing = target } else if store.calendarCopies.written.isEmpty { stopCopying(removing: false) } else { asksAboutCopies = true }
    }

    /// Lo que estaba en otro calendario se muda con la elección.
    private func copy(to target: CalendarCopies.Target, hidesDetails: Bool) {
        store.copyEvents(to: target, hidesDetails: hidesDetails, removing: true)
        HapticManager.shared.success()
    }

    private func stopCopying(removing: Bool) {
        store.copyEvents(to: nil, removing: removing)
        HapticManager.shared.tick()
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
                Label(connector == .calendar ? "Focus no cambia ni borra nada de lo que ya tienes ahí." : "Focus no crea, cambia ni borra nada ahí.", systemImage: "lock")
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
                if let account = connections.records[connector]?.account { ValueRow("Cuenta", account) }
                if let found = connections.items[connector], connector != .notion {
                    ValueRow("Leyó", count(connector == .google ? connections.googleEvents.count : found.count))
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
        } footer: {
            if connector == .calendar { Text("Lo que agregues en el Calendario y las invitaciones que te manden aparecen solos en Focus.") }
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
            HowToSteps(steps: ["Abre la app Ajustes de tu iPhone.", Self.accountsPath, "Toca «Añadir cuenta», elige Google o Microsoft y deja encendido «Calendarios»."])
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
        case .calendar:
            return "Tus eventos del iPhone dejan de verse en Focus" + (store.calendarCopies.target == nil ? ". El Calendario no cambia."
                : ", y lo de Focus deja de copiarse ahí. Lo que ya está en el Calendario no cambia.")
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
            // Sin verlo no hay cómo saber qué se copia: volver a conectarlo no lo enciende solo.
            if store.calendarCopies.target != nil { store.copyEvents(to: nil) }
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

extension CalendarCopies.Problem {
    var text: String {
        switch self {
        case .noAccess: return "Focus ya no tiene permiso para usar tu calendario."
        case .noCalendar: return "Ese calendario ya no está o no deja agregar eventos. Elige otro."
        case .notSaved: return "No se pudo copiar. Se intentará de nuevo al abrir Focus."
        }
    }
}
