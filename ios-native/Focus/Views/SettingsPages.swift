import SwiftUI
import UserNotifications
import UIKit

// Las páginas de Ajustes. La primera, con lo que hay en cada una, está en `AjustesView.swift`.

// MARK: - Piezas comunes

/// Una fila de Ajustes: qué es y, debajo, cómo está ahora.
struct SettingsRow: View {
    let symbol: String
    let title: String
    var detail: String?
    /// Falta algo de la persona para que funcione.
    var isUrgent = false
    var trailing: String? = "chevron.right"

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.body.weight(.light))
                .foregroundStyle(isUrgent ? Theme.Colors.warning : Theme.Colors.focusAccent)
                .iconColumn().accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body).foregroundStyle(Theme.Colors.textPrimary)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(isUrgent ? Theme.Colors.warning : Theme.Colors.textSecondary)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let trailing {
                Image(systemName: trailing).font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(minHeight: 58)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Lo que dice un interruptor: el nombre y, debajo, qué hace.
struct SettingsLabel: View {
    let title: String
    let detail: String

    init(_ title: String, _ detail: String) { (self.title, self.detail) = (title, detail) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(Theme.Colors.textPrimary)
            Text(detail).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// El título y el aviso de que algo no se guardó, iguales en cada parte de Ajustes.
private struct SettingsPageStyle: ViewModifier {
    @EnvironmentObject private var store: FocusDataStore
    let title: String

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) {
                if let error = store.localSaveError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Theme.Colors.surface)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("settings.saveError")
                }
            }
    }
}

extension View {
    func settingsPage(_ title: String) -> some View { modifier(SettingsPageStyle(title: title)) }
}

/// Con la letra muy grande, el menú corta lo elegido: ahí se elige en otra página.
private struct ReadablePicker: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        if typeSize.isAccessibilitySize { content.pickerStyle(.navigationLink) } else { content.pickerStyle(.menu) }
    }
}

@MainActor
private func openPhoneSettings(_ openURL: OpenURLAction) {
    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
}

// MARK: - Tu cuenta

/// El nombre, dónde se guarda todo, y cómo salir o borrar la cuenta.
struct AccountSettings: View {
    @Environment(\.focusSignIn) private var focusSignIn
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var auth: AuthStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @State private var nameDraft = ""
    @FocusState private var nameFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showSignOutConfirm = false
    @State private var showDeleteAccountAlert = false
    @State private var deleteConfirmText = ""
    @State private var isDeletingAccount = false
    @State private var deleteAccountError: String?
    @State private var showRecoveryConfirm = false
    @State private var recoverySource: RecoverySource = .legacy
    @State private var recoveryCount = 0
    @State private var recoveryTarget = ""
    @State private var recoveryTargetID = ""
    @State private var recoveryMessage: String?

    private enum RecoverySource { case legacy, guest }

    // En partes: junta, esta pantalla no compila en los Mac más lentos.
    var body: some View {
        withRecovery
            .alert("¿Eliminar tu cuenta?", isPresented: $showDeleteAccountAlert) {
                TextField("Escribe ELIMINAR", text: $deleteConfirmText)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.characters)
                Button("Eliminar definitivamente", role: .destructive) {
                    let typed = deleteConfirmText.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    deleteConfirmText = ""
                    guard typed == "ELIMINAR" else {
                        deleteAccountError = "Escribe ELIMINAR para confirmar."
                        return
                    }
                    Task { await performDeleteAccount() }
                }
                Button("Cancelar", role: .cancel) { deleteConfirmText = "" }
            } message: {
                Text("Se borrarán tu cuenta y sus datos de Focus. Esta acción no se puede deshacer.")
            }
            .alert("Eliminar cuenta", isPresented: Binding(
                get: { deleteAccountError != nil },
                set: { if !$0 { deleteAccountError = nil } }
            )) {
                Button("Entendido", role: .cancel) { deleteAccountError = nil }
            } message: {
                Text(deleteAccountError ?? "")
            }
    }

    private var form: some View {
        FocusForm {
            nameSection
            savedSection
            recoverySection
            leaveSections
        }
        .settingsPage("Tu cuenta")
    }

    private var withRecovery: some View {
        form
            // Alertas y no hojas de opciones: puestas sobre la página, en iOS 26 salen lejos del botón y sin «Cancelar».
            .alert("¿Cerrar sesión?", isPresented: $showSignOutConfirm) {
                Button("Cerrar sesión", role: .destructive) {
                    nav.showSettings = false
                    ConnectionsStore.shared.disconnectAll()
                    auth.signOut()
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Tus datos seguirán en tu cuenta. En este iPhone, tus avisos y alarmas dejarán de sonar hasta que entres otra vez."
                     + (ConnectionsStore.shared.records.isEmpty ? "" : " También se cerrarán tus conexiones con otras apps."))
            }
            .alert("¿Recuperar datos anteriores?", isPresented: $showRecoveryConfirm) {
                Button("Recuperar datos", action: performRecovery)
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se añadirán \(recoveryCount) tareas y eventos a \(recoveryTarget). Tus datos actuales se conservarán.")
            }
            .alert("Recuperar datos", isPresented: Binding(
                get: { recoveryMessage != nil },
                set: { if !$0 { recoveryMessage = nil } }
            )) {
                Button("Entendido", role: .cancel) { recoveryMessage = nil }
            } message: {
                Text(recoveryMessage ?? "")
            }
    }

    private var nameSection: some View {
        Section {
            let isTall = typeSize.isAccessibilitySize
            (isTall ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))) {
                Text("Tu nombre")
                TextField("Cómo te llamo", text: $nameDraft)
                    .multilineTextAlignment(isTall ? .leading : .trailing)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .onSubmit { nameFocused = false }
                    .accessibilityIdentifier("settings.name")
            }
        } footer: {
            Text("Focus te saluda por tu nombre en la app, en los widgets y en los avisos. Déjalo vacío si prefieres que no lo use.")
        }
        .onAppear { nameDraft = store.personName ?? "" }
        .onChange(of: nameFocused) { _, editing in if !editing { saveName() } }
        .onDisappear { saveName() }
    }

    /// Guarda el nombre solo si cambió. Vacío significa «no uses mi nombre»,
    /// que no es lo mismo que no haberlo dicho nunca.
    private func saveName() {
        let cleaned = PersonalGreeting.preferred(nameDraft) ?? ""
        guard cleaned != (store.personName ?? "") else { return }
        store.updateSettings { $0.preferredName = cleaned }
        nameDraft = cleaned
    }

    private var savedSection: some View {
        Section {
            if auth.isLoggedIn {
                LabeledContent("Correo", value: auth.currentEmail ?? auth.displayName)
                SettingsLabel(syncTitle, syncDetail)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("settings.syncStatus")
                if auth.endedSession != nil {
                    Button(SessionEndedCard.action, action: signIn).accessibilityIdentifier("settings.account.signInAgain")
                } else {
                    Button {
                        Task { await store.fetchRemoteAndMerge() }
                    } label: {
                        HStack {
                            Text("Sincronizar ahora")
                            Spacer()
                            if store.syncState == .syncing { ProgressView() }
                        }
                    }
                    .disabled(store.syncState == .syncing)
                    .accessibilityIdentifier("settings.sync")
                }
            } else {
                SettingsLabel("En este iPhone", "Con una cuenta, tu agenda y tus tareas no se pierden si cambias de iPhone, y el asistente puede responderte.")
                    .accessibilityElement(children: .combine)
                Button("Iniciar sesión", action: signIn).accessibilityIdentifier("settings.account.signIn")
            }
        } header: {
            Text("Dónde se guardan tus cosas")
        } footer: {
            if auth.isLoggedIn { Text("A tu cuenta van tu agenda y tus tareas. La conversación y lo que Focus sabe de ti quedan en este iPhone.") }
        }
    }

    private func signIn() {
        nav.showSettings = false
        focusSignIn()
    }

    @ViewBuilder
    private var recoverySection: some View {
        if store.legacyRecoveryCount > 0 || (auth.isLoggedIn && store.guestRecoveryCount > 0) {
            Section {
                if store.legacyRecoveryCount > 0 {
                    Button("Recuperar datos anteriores (\(store.legacyRecoveryCount))") { requestRecovery(.legacy) }
                        .accessibilityIdentifier("settings.recoverLegacy")
                }
                if auth.isLoggedIn && store.guestRecoveryCount > 0 {
                    Button("Añadir datos de este iPhone (\(store.guestRecoveryCount))") { requestRecovery(.guest) }
                        .accessibilityIdentifier("settings.recoverGuest")
                }
            } header: {
                Text("Datos anteriores")
            } footer: {
                Text("Encontramos tareas y eventos guardados antes. Elige recuperarlos y revisa dónde se añadirán.")
            }
        }
    }

    @ViewBuilder
    private var leaveSections: some View {
        if auth.isLoggedIn {
            Section {
                Button("Cerrar sesión", role: .destructive) { showSignOutConfirm = true }
                    .accessibilityIdentifier("settings.signOut")
            }
            Section {
                Button(isDeletingAccount ? "Eliminando cuenta…" : "Eliminar cuenta", role: .destructive) {
                    showDeleteAccountAlert = true
                }
                .disabled(isDeletingAccount || auth.endedSession != nil)
                .accessibilityIdentifier("settings.deleteAccount")
            } footer: {
                Text("Borra tu cuenta y todo lo guardado en ella, sin vuelta atrás.")
            }
        }
    }

    private var syncTitle: String {
        if auth.endedSession != nil { return "Tu sesión se cerró" }
        switch store.syncState {
        case .idle where store.lastSyncAt != nil: return "Todo al día"
        case .demo, .loggedOut, .idle: return "Se guarda solo"
        case .syncing: return "Guardando…"
        case .error: return "Falta guardar lo último"
        }
    }

    private var syncDetail: String {
        if auth.endedSession != nil { return "Tus cosas siguen aquí, con sus avisos. Entra otra vez para que se guarden en tu cuenta." }
        switch store.syncState {
        case .demo, .loggedOut, .idle:
            return store.lastSyncAt.map { "Guardado en tu cuenta a las \(DateFormatters.hourMinute.string(from: $0))" } ?? "Cada vez que cambias algo"
        case .syncing: return "Tu agenda y tus tareas van a tu cuenta"
        case .error(let message): return message
        }
    }

    private var currentRecoveryTargetID: String {
        if case .loggedIn(let session) = auth.state { return session.userId }
        return "local"
    }

    private func requestRecovery(_ source: RecoverySource) {
        recoverySource = source
        recoveryCount = source == .legacy ? store.legacyRecoveryCount : store.guestRecoveryCount
        recoveryTargetID = currentRecoveryTargetID
        recoveryTarget = auth.isLoggedIn ? "tu cuenta \(auth.currentEmail ?? auth.displayName)" : "este iPhone"
        showRecoveryConfirm = true
    }

    private func performRecovery() {
        guard currentRecoveryTargetID == recoveryTargetID else {
            recoveryMessage = "La cuenta cambió. Revisa el destino y vuelve a intentarlo."
            return
        }
        let success = recoverySource == .legacy
            ? store.importLegacyDataIntoCurrentAccount()
            : store.importGuestDataIntoCurrentAccount()
        recoveryMessage = success ? "Datos recuperados." : (store.localSaveError ?? "No pudimos recuperar los datos. Vuelve a intentarlo.")
    }

    @MainActor
    private func performDeleteAccount() async {
        guard !isDeletingAccount else { return }
        let generation = store.accountGeneration
        isDeletingAccount = true
        defer { isDeletingAccount = false }
        do {
            try await auth.deleteAccount()
            ConnectionsStore.shared.disconnectAll()
            guard store.accountGeneration == generation else { return }
            store.clearAllLocalData()
            nav.showSettings = false
        } catch {
            deleteAccountError = "No pudimos eliminar tu cuenta. Revisa tu conexión e inténtalo de nuevo."
            HapticManager.shared.warning()
        }
    }
}

// MARK: - Cuándo te escribe

/// Todo lo que Focus escribe sin que se lo pidan, junto: cuánto, en qué momentos y sobre qué.
struct WritingSettings: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var auth: AuthStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var memory = NovaMemoryStore.shared
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var aiConsentGranted = NovaAIConsent.granted
    @State private var changing: AssistantPace?
    @State private var isBusy = false
    /// Lo que quiso encender antes de permitir la IA.
    @State private var wish: Wish?

    private enum Wish { case pace(AssistantPace), notes }

    /// Los mensajes escritos con IA piden una cuenta; sin ella queda el consejo diario del iPhone.
    private var paces: [AssistantPace] { auth.isLoggedIn ? AssistantPace.allCases : [.quiet, .one] }
    private var writesNotes: Bool { store.dayNotesOn && aiConsentGranted }

    var body: some View {
        FocusForm {
            if status == .denied { permission }
            pace
            moments
            subjects
        }
        .disabled(changing != nil)
        .settingsPage("Cuándo te escribe")
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refresh() } } }
        .sheet(isPresented: Binding(get: { wish != nil }, set: { if !$0 { wish = nil } })) {
            NovaAIConsentSheet {
                let granted = wish
                store.grantAIConsent()
                aiConsentGranted = true
                wish = nil
                switch granted {
                case .pace(let pace): apply(pace)
                case .notes: setDayNotes(true)
                case nil: break
                }
            } onDecline: { wish = nil }
        }
    }

    private var permission: some View {
        Section {
            Text("El iPhone no deja que Focus te avise: lo que te escriba lo verás solo al abrir la app.")
                .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            Button("Permitir en Ajustes del iPhone") { openPhoneSettings(openURL) }
                .accessibilityIdentifier("settings.writing.system")
        }
    }

    private var pace: some View {
        Section {
            ForEach(paces) { pace in
                Button { pick(pace) } label: {
                    HStack {
                        Text(pace.label).foregroundStyle(Theme.Colors.textPrimary)
                        Spacer(minLength: 8)
                        if changing == pace {
                            ProgressView()
                        } else {
                            Image(systemName: pace == store.assistantPace ? "checkmark.circle.fill" : "circle")
                                .font(.title3).foregroundStyle(pace == store.assistantPace ? Theme.Colors.focusAccent : Theme.Colors.textTertiary)
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(pace == store.assistantPace ? .isSelected : [])
                .accessibilityIdentifier("style.pace.\(pace.rawValue)")
            }
        } header: {
            Text("Cuánto")
        } footer: {
            Text(auth.isLoggedIn
                 ? "Cuenta lo que te escribe sin que se lo pidas. Tus recordatorios, tus alarmas y el resumen de la mañana llegan igual."
                 : "Sin una cuenta te llega, a lo más, un consejo al día calculado en este iPhone. Tus recordatorios y tus alarmas llegan igual.")
        }
    }

    private var moments: some View {
        Section {
            Toggle(isOn: Binding(
                get: { store.hilanteInitiativeEnabled },
                set: { enabled in store.updateSettings { $0.hilanteInitiativeEnabled = enabled } }
            )) {
                SettingsLabel("Al abrir la app", "Una propuesta para tu día, como agendar una tarea en un rato libre. Se calcula en este iPhone.")
            }
            .accessibilityIdentifier("settings.hilanteInitiative")
            Toggle(isOn: Binding(
                get: { writesNotes },
                set: { enabled in if enabled, !aiConsentGranted { wish = .notes } else { setDayNotes(enabled) } }
            )) {
                SettingsLabel("Durante el día", auth.isLoggedIn
                              ? "Cómo te fue en algo, una idea para un rato libre o algo que te averiguó, entre las 10:00 y las 21:00"
                              : "Inicia sesión para que te escriba durante el día")
            }
            .disabled(isBusy || !auth.isLoggedIn)
            .accessibilityIdentifier("settings.daynotes")
            Toggle(isOn: Binding(
                get: { store.settings.proactiveAdviceOn },
                set: { enabled in setAdvice(enabled) }
            )) {
                SettingsLabel("Un consejo al día", "Según tus tareas y tu agenda, entre las 9:00 y las 20:00")
            }
            .disabled(isBusy)
            .accessibilityIdentifier("settings.advice")
        } header: {
            Text("En qué momentos")
        } footer: {
            if writesNotes {
                Text("Para escribirte durante el día, una o dos veces al día, al abrir Focus, se envían a OpenAI tu agenda, tus tareas, parte de la conversación y lo que Focus recuerda de ti. A veces Focus averigua algo en internet antes de escribirte: busca el tema, sin tu nombre ni tus datos, y te deja el enlace. No cuentan como mensajes tuyos.")
            }
        }
    }

    private var subjects: some View {
        Section {
            NavigationLink { TopicsView() } label: {
                let topics = FollowedTopics.all(memory.activeMemories).map(\.name)
                SettingsLabel("Temas que sigues", topics.isEmpty ? "Tu equipo, un artista, un juego" : ListFormatter.localizedString(byJoining: topics))
            }
            .accessibilityIdentifier("settings.daynotes.topics")
            NavigationLink { HabitSettings() } label: { SettingsLabel("Tus costumbres", "Lo que repites cada semana") }
                .accessibilityIdentifier("settings.habits.open")
            if store.dayNotes.opinions?.isEmpty == false {
                NavigationLink { NoteOpinionsView() } label: { SettingsLabel("Lo que te sirve y lo que no", "Lo que opinaste de sus mensajes") }
                    .accessibilityIdentifier("settings.daynotes.opinions")
            }
            if store.settings.proactiveAdviceOn {
                Picker("Consejos sobre", selection: Binding(
                    get: { store.settings.adviceTopic ?? .all },
                    set: { topic in store.updateSettings { $0.adviceTopic = topic } }
                )) {
                    ForEach(AdviceTopic.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .modifier(ReadablePicker())
                .accessibilityIdentifier("settings.adviceTopic")
                Picker(selection: Binding(
                    get: { store.settings.adviceInterest },
                    set: { interest in store.updateSettings { $0.adviceInterest = interest } }
                )) {
                    Text("Nada").tag(nil as EventSection?)
                    ForEach([EventSection.estudio, .entrenamiento, .descanso, .foco]) { section in
                        Text(section.displayName).tag(Optional(section))
                    }
                } label: {
                    SettingsLabel("Prepararte para", "Una idea 45 minutos antes de empezar")
                }
                .modifier(ReadablePicker())
                .accessibilityIdentifier("settings.adviceInterest")
            }
        } header: {
            Text("Sobre qué")
        }
    }

    // MARK: Cambios

    private func pick(_ pace: AssistantPace) {
        guard pace != store.assistantPace || pace == .one else { return }
        if auth.isLoggedIn, pace != .quiet, !NovaAIConsent.granted { wish = .pace(pace) } else { apply(pace) }
    }

    private func apply(_ pace: AssistantPace) {
        changing = pace
        Task { @MainActor in
            await store.setAssistantPace(pace)
            changing = nil
            await refresh()
            HapticManager.shared.tick()
        }
    }

    private func setDayNotes(_ enabled: Bool) {
        isBusy = true
        Task { @MainActor in
            _ = await store.setDayNotesEnabled(enabled)
            isBusy = false
            await refresh()
        }
    }

    private func setAdvice(_ enabled: Bool) {
        isBusy = true
        Task { @MainActor in
            _ = await store.setProactiveAdviceEnabled(enabled)
            isBusy = false
            await refresh()
        }
    }

    @MainActor
    private func refresh() async {
        aiConsentGranted = NovaAIConsent.granted
        status = await LocalNotificationService.shared.currentStatus()
    }
}

// MARK: - Tus costumbres

/// Lo que Focus aprendió de la agenda de la persona, a la vista: qué repite cada semana y cómo le gustan sus avisos.
struct HabitSettings: View {
    @EnvironmentObject private var store: FocusDataStore

    var body: some View {
        let proposes = store.settings.habitProposalsOn
        let habits = store.learnedHabits()
        FocusForm {
            Section {
                if habits.isEmpty {
                    Text("Todavía no hay costumbres. Cuando repitas algo el mismo día de la semana durante tres semanas, aparecerá aquí.")
                        .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityIdentifier("settings.habits.empty")
                } else {
                    ForEach(habits) { habit in
                        LabeledContent(habit.title, value: "\(PersonalHabits.weekdayPlural(habit.weekday)) · \(time(habit.startMinutes))")
                    }
                }
                if let lead = store.usualReminderLead() {
                    LabeledContent("Tus avisos", value: "\(HilanteInitiativePlanner.span(lead)) antes")
                }
                if let start = PersonalHabits.usualDayStart(events: store.events, now: Date()) {
                    LabeledContent("Tu día suele empezar", value: time(start))
                }
            } header: {
                Text("Lo que haces siempre")
            } footer: {
                Text("Focus las deduce de tu agenda en este iPhone, sin IA.")
            }
            Section {
                Toggle(isOn: Binding(
                    get: { proposes },
                    set: { enabled in store.updateSettings { $0.habitProposalsEnabled = enabled } }
                )) {
                    SettingsLabel("Proponerte lo que falte", "Si un día no está algo que haces siempre, te propone agendarlo a tu hora")
                }
                .disabled(!store.hilanteInitiativeEnabled)
                .accessibilityIdentifier("settings.habits")
            } footer: {
                if !store.hilanteInitiativeEnabled { Text("Para que te lo proponga, enciende «Al abrir la app» en Ajustes › Cuándo te escribe.") }
            }
        }
        .settingsPage("Tus costumbres")
    }

    /// Una hora del día en el formato del iPhone («20:00» o «8:00 p. m.»).
    private func time(_ minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: - Avisos

/// Los avisos de lo que la persona tiene: de sus actividades, en la mañana, para salir a tiempo y en la pantalla de bloqueo.
struct AlertSettings: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var status: UNAuthorizationStatus = .authorized
    @State private var isAsking = false
    @State private var changingSummary = false

    var body: some View {
        FocusForm {
            permission
            activities
            morning
            DayCompanionSettings()
        }
        .settingsPage("Avisos")
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refresh() } } }
    }

    /// Solo aparece si falta el permiso: cuando está todo bien no hay nada que decir.
    @ViewBuilder
    private var permission: some View {
        switch status {
        case .denied:
            Section {
                Text("El iPhone no deja que Focus te avise. Tus eventos se guardan igual.")
                    .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                Button("Permitir en Ajustes del iPhone") { openPhoneSettings(openURL) }
                    .accessibilityIdentifier("settings.openNotificationSettings")
            }
        case .notDetermined:
            Section {
                Button("Permitir notificaciones") { setReminders(true) }
                    .disabled(isAsking)
                    .accessibilityIdentifier("settings.requestNotifications")
            } footer: {
                Text("Sin este permiso, Focus no puede avisarte.")
            }
        default: EmptyView()
        }
    }

    private var activities: some View {
        Section {
            Toggle("Avisarme de lo que tengo", isOn: Binding(
                get: { store.settings.remindersEnabled },
                set: { value in setReminders(value) }
            ))
            .disabled(isAsking)
            .accessibilityIdentifier("settings.reminders")
            if store.settings.remindersEnabled {
                Picker("Cuándo", selection: Binding(
                    get: { store.settings.eventAlerts },
                    set: { value in store.updateSettings { $0.eventAlertStyle = value } }
                )) {
                    ForEach(EventAlertStyle.allCases) { Text($0.label).tag($0) }
                }
                .modifier(ReadablePicker())
                .accessibilityIdentifier("settings.eventAlerts")
            }
        } header: {
            Text("Actividades y tareas")
        } footer: {
            // De lo que está en el Calendario del iPhone ya avisa el Calendario.
            let calendarAlerts = status == .denied || store.systemEvents.isEmpty ? "" : " De los eventos de tus otros calendarios te avisa cada app."
            Text(Self.alertsHint(for: store.settings, denied: status == .denied) + calendarAlerts + alarmHint)
        }
    }

    /// Lo que de verdad va a avisar con lo elegido arriba.
    static func alertsHint(for settings: AppSettings, denied: Bool) -> String {
        if denied { return "Cuando permitas las notificaciones, Focus te avisará según lo que elijas aquí." }
        guard settings.remindersEnabled else {
            return "Con los avisos apagados, de tus actividades y tareas solo te avisa lo que pidas como alarma."
        }
        return (settings.eventAlerts == .onRequest
                ? "Solo te avisan las actividades en las que pidas un aviso."
                : "Toda actividad con hora te avisa; en cada una puedes elegir otro aviso.")
            + " Una tarea con hora te avisa 30 minutos antes de vencer."
    }

    /// Antes de iOS 26 ninguna app puede poner una alarma: ahí no se ofrece.
    private var alarmHint: String {
        switch AlarmService.shared.access {
        case .unavailable: return ""
        case .denied: return " Para que una alarma suene aunque el iPhone esté en silencio, permite las alarmas de Focus en Ajustes del iPhone."
        case .authorized, .notDetermined: return " Si quieres que suene aunque el iPhone esté en silencio, pídele a Focus una alarma."
        }
    }

    private var morning: some View {
        Section {
            Toggle(isOn: Binding(
                get: { store.settings.morningSummaryOn },
                set: { enabled in
                    changingSummary = true
                    Task { @MainActor in
                        _ = await store.setMorningSummaryEnabled(enabled)
                        changingSummary = false
                        await refresh()
                    }
                }
            )) {
                SettingsLabel("Resumen de la mañana", "Te cuenta tu día, sin sonido, cuando tienes algo")
            }
            .disabled(changingSummary || isAsking)
            .accessibilityIdentifier("settings.morningSummary")
            if store.settings.morningSummaryOn {
                DatePicker("Hora", selection: Binding(
                    get: { time(store.morningSummaryTime) },
                    set: { date in
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                        let minutes = MorningSummary.clamp((parts.hour ?? 8) * 60 + (parts.minute ?? 0))
                        guard minutes != store.morningSummaryTime else { return }
                        store.updateSettings { $0.morningSummaryMinutes = minutes }
                    }
                ), in: time(MorningSummary.allowedMinutes.lowerBound)...time(MorningSummary.allowedMinutes.upperBound),
                   displayedComponents: .hourAndMinute)
                .accessibilityIdentifier("settings.morningSummaryTime")
            }
        } header: {
            Text("Al empezar el día")
        }
    }

    /// Una hora del día (en minutos desde la medianoche) como fecha de hoy: lo que necesita el selector de hora.
    private func time(_ minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }

    private func setReminders(_ enabled: Bool) {
        guard !isAsking else { return }
        if !enabled {
            store.updateSettings { $0.remindersEnabled = false; $0.notificationsEnabled = false }
            return
        }
        isAsking = true
        Task { @MainActor in
            defer { isAsking = false }
            let current = await LocalNotificationService.shared.currentStatus()
            status = current == .notDetermined ? await LocalNotificationService.shared.requestAuthorization() : current
            let allowed = [.authorized, .provisional, .ephemeral].contains(status)
            store.updateSettings { $0.remindersEnabled = allowed; $0.notificationsEnabled = allowed }
            if allowed { store.bootstrapLocalNotifications() }
        }
    }

    @MainActor
    private func refresh() async { status = await LocalNotificationService.shared.currentStatus() }
}

// MARK: - Privacidad

/// Qué se envía a la IA y los textos legales.
struct PrivacySettings: View {
    @EnvironmentObject private var store: FocusDataStore
    @State private var aiConsentGranted = NovaAIConsent.granted
    @State private var showAIConsent = false

    var body: some View {
        FocusForm {
            Section {
                Toggle("Usar inteligencia artificial", isOn: Binding(
                    get: { aiConsentGranted },
                    set: { enabled in
                        if enabled {
                            showAIConsent = true
                        } else {
                            store.cancelNovaRequest()
                            NovaAIConsent.revoke()
                            aiConsentGranted = false
                        }
                    }
                ))
                .accessibilityIdentifier("settings.aiConsent")
            } footer: {
                Text("Con tu permiso, Focus envía a OpenAI lo que le escribes y lo que necesita de tu agenda para responderte. Si la apagas, el asistente deja de responder y puedes seguir creando tareas y eventos a mano.")
            }
            Section {
                Link(destination: URL(string: "https://www.usefocus.me/privacidad")!) { outside("Política de privacidad") }
                Link(destination: URL(string: "https://www.usefocus.me/terminos")!) { outside("Términos del servicio") }
            }
        }
        .settingsPage("Privacidad")
        .onAppear { aiConsentGranted = NovaAIConsent.granted }
        .sheet(isPresented: $showAIConsent) {
            NovaAIConsentSheet(onAccept: {
                store.grantAIConsent()
                aiConsentGranted = true
                showAIConsent = false
            }, onDecline: { showAIConsent = false })
        }
    }

    private func outside(_ title: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.Colors.textPrimary)
            Spacer(minLength: 8)
            Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary).accessibilityHidden(true)
        }
    }
}
