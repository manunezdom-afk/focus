import SwiftUI
import UserNotifications
import UIKit

/// Una parte de Ajustes. Desde el resto de la app se puede abrir justo la que hace falta.
enum SettingsPage: String, Hashable {
    case account, style, writing, about, mode, alerts, connections, calendar, birthdays, places, health, look, shortcuts, privacy, news

    var title: String {
        switch self {
        case .account: return "Tu cuenta"
        case .style: return "Cómo te habla"
        case .writing: return "Cuándo te escribe"
        case .about: return "Lo que sabe de ti"
        case .mode: return "Vacaciones, pruebas o calma"
        case .alerts: return "Avisos"
        case .connections: return "Conexiones"
        case .calendar: return "Calendario del iPhone"
        case .birthdays: return "Cumpleaños"
        case .places: return "Tus lugares"
        case .health: return "Sueño y ejercicio"
        case .look: return "Color e ícono"
        case .shortcuts: return "Siri y botón de acción"
        case .privacy: return "Privacidad"
        case .news: return "Novedades"
        }
    }

    var symbol: String {
        switch self {
        case .account: return "person"
        case .style: return "quote.bubble"
        case .writing: return "clock"
        case .about: return "person.text.rectangle"
        case .mode: return "beach.umbrella"
        case .alerts: return "bell"
        case .connections: return "link"
        case .calendar: return "calendar"
        case .birthdays: return "gift"
        case .places: return "mappin.and.ellipse"
        case .health: return "bed.double"
        case .look: return "paintpalette"
        case .shortcuts: return "mic"
        case .privacy: return "lock"
        case .news: return "sparkles"
        }
    }

    /// Con el que lo buscan las pruebas.
    var identifier: String {
        switch self {
        case .style: return "settings.personality"
        case .about: return "settings.memories"
        default: return "settings.\(rawValue)"
        }
    }
}

/// La primera página de Ajustes: cuatro grupos cortos. Cada fila dice qué es y cómo está ahora; lo demás está adentro
/// (`SettingsPages.swift`). Antes era una sola lista de diecisiete partes (pedido del dueño, 25-12-2026).
struct AjustesView: View {
    @Environment(\.focusSignIn) private var focusSignIn
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var auth: AuthStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @ObservedObject private var look = FocusLook.shared
    @ObservedObject private var memory = NovaMemoryStore.shared
    @ObservedObject private var connections = ConnectionsStore.shared
    @ObservedObject private var links = LinkedCalendars.shared
    /// El color con que se dibujó esta página.
    @State private var painted = FocusLook.shared.redraw
    @State private var path: [SettingsPage]
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var showTour = false

    /// `start`: la parte con que se abre. Nada: la primera página.
    init(start: SettingsPage? = nil) { _path = State(initialValue: start.map { [$0] } ?? []) }

    var body: some View {
        NavigationStack(path: $path) {
            home
                .modifier(FocusListLook())
                .settingsPage("Ajustes")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        CloseButton("settings.close") { nav.showSettings = false }
                    }
                }
                .navigationDestination(for: SettingsPage.self) { open($0) }
        }
        .task { await refreshPermissions() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refreshPermissions() } } }
        .onChange(of: path) { _, pages in if pages.isEmpty { Task { await refreshPermissions() } } }
        .onChange(of: store.localSaveError) { _, error in
            if let error { UIAccessibility.post(notification: .announcement, argument: error) }
        }
        .fullScreenCover(isPresented: $showTour) {
            OnboardingView(replayOnClose: { showTour = false }).environmentObject(auth)
        }
    }

    @ViewBuilder
    private func open(_ page: SettingsPage) -> some View {
        switch page {
        case .account: AccountSettings()
        case .style: AssistantStyleView(showsPace: false)
        case .writing: WritingSettings()
        case .about: AboutMeView(isInSettings: true)
        case .mode: ModeView(start: store.mode, onTell: nav.write)
        case .alerts: AlertSettings()
        case .connections: ConnectionsView()
        case .calendar: ConnectorView(connector: .calendar)
        case .birthdays: BirthdaysView()
        case .places: PlacesView()
        case .health: HealthView()
        // Al volver, no antes: dibujar otra vez la primera página cierra lo que se abrió desde ella.
        case .look: LookView().onDisappear { painted = look.redraw }
        case .shortcuts: ShortcutsHelpView()
        case .privacy: PrivacySettings()
        case .news: NewsHistoryView()
        }
    }

    // MARK: - La primera página

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Apart { you }
                Apart { group("\(AssistantBrand.displayName) y tú", [.style, .writing, .about, .mode]) }
                Apart { group("Tu día", [.alerts, .connections, .birthdays, .places] + (HealthReader.isAvailable ? [.health] : [])) }
                Apart { app }
                Apart { help }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .id(painted)
    }

    private func panel<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).focusSectionTitle()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0, content: rows).focusPanel()
        }
    }

    private func group(_ title: String, _ pages: [SettingsPage]) -> some View {
        panel(title) {
            ForEach(pages, id: \.self) { page in
                if page != pages.first { FocusDivider.row(54) }
                link(page)
            }
        }
    }

    private func link(_ page: SettingsPage) -> some View {
        let now = state(page)
        return NavigationLink(value: page) { SettingsRow(symbol: page.symbol, title: page.title, detail: now.text, isUrgent: now.isUrgent) }
            .buttonStyle(.focusPress)
            .accessibilityIdentifier(page.identifier)
    }

    private var app: some View {
        panel("La app") {
            Menu {
                Picker("Tema", selection: Binding(
                    get: { store.settings.appearance },
                    set: { value in store.updateSettings { $0.appearance = value } }
                )) {
                    ForEach(AppearancePreference.allCases) { Text($0.displayName).tag($0) }
                }
            } label: {
                SettingsRow(symbol: "circle.lefthalf.filled", title: "Tema", detail: store.settings.appearance.displayName, trailing: "chevron.up.chevron.down")
            }
            .buttonStyle(.focusPress)
            .accessibilityIdentifier("settings.appearance")
            ForEach([SettingsPage.look, .shortcuts, .privacy], id: \.self) { page in
                FocusDivider.row(54)
                link(page)
            }
        }
    }

    private var help: some View {
        panel("Acerca de Focus") {
            Button { showTour = true } label: {
                SettingsRow(symbol: "questionmark.circle", title: "Cómo funciona Focus", detail: "La bienvenida y los primeros pasos")
            }
            .buttonStyle(.focusPress)
            .accessibilityHint("Repite la bienvenida y muestra los primeros pasos que falten")
            .accessibilityIdentifier("settings.tour")
            FocusDivider.row(54)
            link(.news)
            FocusDivider.row(54)
            SettingsRow(symbol: "info.circle", title: "Versión", detail: AppVersion.displayString, trailing: nil)
                .accessibilityIdentifier("settings.version")
        }
    }

    // MARK: - Tú

    /// Quién es, dónde se guardan sus cosas y, solo si hace falta, lo que tiene que arreglar.
    private var you: some View {
        let account = accountState
        return VStack(spacing: 0) {
            NavigationLink(value: SettingsPage.account) {
                HStack(spacing: 14) {
                    portrait.leavesRoomForWords()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.personName ?? (auth.isLoggedIn ? "Tu cuenta" : "Tu nombre y tu cuenta"))
                            .font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        Text(account.text).font(.footnote).foregroundStyle(account.isUrgent ? Theme.Colors.warning : Theme.Colors.textSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    RowArrow()
                }
                .padding(16)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.focusPress)
            .accessibilityHint("Tu nombre, tu cuenta y cómo salir")
            .accessibilityIdentifier("settings.account")
            if auth.endedSession != nil {
                entry(SessionEndedCard.action, id: "settings.signInAgain")
            } else if !auth.isLoggedIn {
                entry("Iniciar sesión", id: "settings.signIn")
            }
            if notificationStatus == .denied {
                FocusDivider.row(16)
                Button { openPhoneSettings() } label: {
                    SettingsRow(symbol: "bell.slash", title: "El iPhone no deja que Focus te avise", detail: "Permítelo en Ajustes del iPhone", isUrgent: true, trailing: "arrow.up.right")
                }
                .buttonStyle(.focusPress)
                .accessibilityIdentifier("settings.notificationsDenied")
            }
            if store.legacyRecoveryCount > 0 || (auth.isLoggedIn && store.guestRecoveryCount > 0) {
                FocusDivider.row(16)
                NavigationLink(value: SettingsPage.account) {
                    SettingsRow(symbol: "tray.and.arrow.down", title: "Hay tareas y eventos de antes", detail: "Puedes recuperarlos")
                }
                .buttonStyle(.focusPress)
                .accessibilityIdentifier("settings.recovery")
            }
        }
        .focusPanel()
    }

    private var portrait: some View {
        Circle().fill(Theme.Colors.focusAccentSoft)
            .overlay {
                if let first = store.personName?.first {
                    Text(String(first).uppercased()).font(.title3.weight(.semibold))
                } else {
                    Image(systemName: "person").font(.title3.weight(.light))
                }
            }
            .foregroundStyle(Theme.Colors.focusAccent)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
    }

    private func entry(_ title: String, id: String) -> some View {
        VStack(spacing: 0) {
            FocusDivider.row(16)
            Button {
                nav.showSettings = false
                focusSignIn()
            } label: {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.focusPress)
            .accessibilityIdentifier(id)
        }
    }

    // MARK: - Cómo está cada cosa

    private typealias Now = (text: String, isUrgent: Bool)

    private var accountState: Now {
        if auth.endedSession != nil { return ("Tu sesión se cerró", true) }
        guard auth.isLoggedIn else { return ("Todo queda en este iPhone", false) }
        switch store.syncState {
        case .error: return ("Falta guardar lo último en tu cuenta", true)
        case .syncing: return ("Guardando en tu cuenta…", false)
        default: return ("Agenda y tareas, en tu cuenta", false)
        }
    }

    private func state(_ page: SettingsPage) -> Now {
        switch page {
        case .account: return accountState
        case .style: return (store.settings.novaPersonality.displayName, false)
        case .writing: return (store.assistantPace.summary, false)
        case .about: return (knowledge, false)
        case .mode: return (store.mode?.label(now: NovaResponder.referenceNow) ?? "Por unos días, cambia cuánto te escribe", false)
        case .alerts:
            if notificationStatus == .denied { return ("El iPhone no los permite", true) }
            return (store.settings.remindersEnabled ? store.settings.eventAlerts.label : "Apagados", false)
        case .connections: return connected
        case .calendar: return (store.showsPhoneCalendar ? "Conectado" : "Sin conectar", false)
        case .birthdays:
            let next = Birthdays.upcoming(store.birthdayBook.people, now: NovaResponder.referenceNow).first
            return (next.map { "\($0.person.name), \(Birthdays.when($0))" } ?? "Para que no se te pase ninguno", false)
        case .places:
            let names = store.placeBook.places.map(\.name)
            return (names.isEmpty ? "Para avisarte al llegar o al salir" : Self.list(names), false)
        case .health: return (store.settings.usesHealth == true ? "Encendido" : "Apagado", false)
        case .look: return (look.palette.name, false)
        case .shortcuts: return ("Para hablarle sin abrir la app", false)
        case .privacy: return ("Qué se envía a la IA y qué no", false)
        case .news: return ("Lo que trajo cada actualización", false)
        }
    }

    private var knowledge: String {
        store.settings.novaMemoryEnabled ? AboutMe(memory.activeMemories).summary : "La memoria está apagada"
    }

    private var connected: Now {
        if let expired = Connector.available.first(where: connections.needsReconnect) { return ("Hay que conectar \(expired.name) de nuevo", true) }
        if store.calendarCopies.target != nil, store.calendarCopyProblem != nil { return ("No se pudo copiar en tu calendario", true) }
        if let gone = links.calendars.first(where: { links.problems[$0.id] == .gone }) { return ("El enlace de \(gone.name) ya no sirve", true) }
        let names = Connector.available.filter { $0 == .calendar ? store.showsPhoneCalendar : connections.isConnected($0) }.map(\.name) + links.calendars.map(\.name)
        return (names.isEmpty ? "Trae tu calendario y otras apps" : Self.list(names), false)
    }

    /// «Casa, Trabajo y 2 más».
    private static func list(_ names: [String]) -> String {
        guard names.count > 3 else { return ListFormatter.localizedString(byJoining: names) }
        return names.prefix(2).joined(separator: ", ") + " y \(names.count - 2) más"
    }

    // MARK: - Permisos

    @MainActor
    private func refreshPermissions() async {
        notificationStatus = await LocalNotificationService.shared.currentStatus()
        if store.settings.systemCalendarOn && !store.canReadCalendar {
            store.updateSettings { $0.showSystemCalendar = false }
            store.refreshSystemEvents()
        }
    }

    private func openPhoneSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}
