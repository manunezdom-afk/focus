import SwiftUI
import UserNotifications
import UIKit

struct AjustesView: View {
    @Environment(\.focusSignIn) private var focusSignIn
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var auth: AuthStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var requestingNotifications = false
    @State private var changingAdvice = false
    @State private var changingSummary = false
    @State private var requestingCalendar = false
    @State private var showCalendarDeniedAlert = false
    @State private var showSignOutConfirm = false
    @State private var showDeleteAccountAlert = false
    @State private var deleteConfirmText = ""
    @State private var isDeletingAccount = false
    @State private var deleteAccountError: String?
    @State private var aiConsentGranted = NovaAIConsent.granted
    @State private var showAIConsent = false
    /// Quiso activar los mensajes del día antes de permitir la IA externa.
    @State private var dayNotesAwaitConsent = false
    @State private var changingDayNotes = false
    @State private var showRecoveryConfirm = false
    @State private var recoverySource: RecoverySource = .legacy
    @State private var recoveryCount = 0
    @State private var recoveryTarget = ""
    @State private var recoveryTargetID = ""
    @State private var recoveryMessage: String?
    @State private var showTour = false
    @State private var nameDraft = ""
    @FocusState private var nameFocused: Bool

    private enum RecoverySource { case legacy, guest }

    // En partes: junta, esta pantalla no compila en los Mac más lentos.
    var body: some View {
        NavigationStack { settingsWithDialogs }
    }

    private var settingsForm: some View {
        Form {
            Section {
                FocusPageIntro(
                    title: "A tu manera.",
                    subtitle: "Tu cuenta, tus preferencias y tu privacidad.",
                    symbol: "slider.horizontal.3",
                    compact: true
                )
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                .listRowBackground(Color.clear)
            }
            accountSection
            recoverySection
            aboutYouSection
            novaSection
            notificationsSection
            dayNotesSection
            initiativeSection
            adviceSection
            habitsSection
            calendarSection
            appearanceSection
            privacySection
            aboutFocusSection
        }
        .scrollContentBackground(.hidden)
        .background { FocusAmbientBackground(intensity: 0.3) }
        .tint(Theme.Colors.focusAccent)
        .navigationTitle("Ajustes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Cerrar") { nav.showSettings = false }
                    .accessibilityIdentifier("settings.close")
            }
        }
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

    private var settingsWithSheets: some View {
        settingsForm
            .task { await refreshPermissions() }
            .onChange(of: store.localSaveError) { _, error in
                if let error {
                    UIAccessibility.post(notification: .announcement, argument: error)
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await refreshPermissions() } }
            }
            .fullScreenCover(isPresented: $showTour) {
                OnboardingView(replayOnClose: { showTour = false })
                    .environmentObject(auth)
            }
            .sheet(isPresented: $showAIConsent) {
                NovaAIConsentSheet(onAccept: {
                    store.grantAIConsent()
                    aiConsentGranted = true
                    showAIConsent = false
                    if dayNotesAwaitConsent { dayNotesAwaitConsent = false; setDayNotes(true) }
                }, onDecline: {
                    dayNotesAwaitConsent = false
                    showAIConsent = false
                })
            }
    }

    private var settingsWithDialogs: some View {
        settingsWithSheets
            .confirmationDialog("Cerrar sesión", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
                Button("Cerrar sesión", role: .destructive) {
                    nav.showSettings = false
                    auth.signOut()
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Tus datos seguirán asociados a tu cuenta.")
            }
            .alert("Acceso al calendario", isPresented: $showCalendarDeniedAlert) {
                Button("Abrir Ajustes del iPhone", action: openSystemSettings)
                Button("Ahora no", role: .cancel) {}
            } message: {
                Text("Para mostrar los eventos del iPhone, permite a Focus acceder a Calendarios.")
            }
            .confirmationDialog("Recuperar datos anteriores", isPresented: $showRecoveryConfirm, titleVisibility: .visible) {
                Button("Recuperar datos", action: performRecovery)
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se añadirán \(recoveryCount) pendientes y eventos a \(recoveryTarget). Tus datos actuales se conservarán.")
            }
            .alert("Recuperar datos", isPresented: Binding(
                get: { recoveryMessage != nil },
                set: { if !$0 { recoveryMessage = nil } }
            )) {
                Button("Entendido", role: .cancel) { recoveryMessage = nil }
            } message: {
                Text(recoveryMessage ?? "")
            }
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

    private var aboutFocusSection: some View {
        Section("Acerca de Focus") {
            Button { showTour = true } label: {
                HStack {
                    Label("Cómo funciona Focus", systemImage: "questionmark.circle")
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.Colors.textSecondary.opacity(0.6))
                        .accessibilityHidden(true)
                }
            }
            .accessibilityHint("Repite la bienvenida y muestra los primeros pasos que falten")
            .accessibilityIdentifier("settings.tour")
            LabeledContent("Versión", value: AppVersion.displayString)
        }
    }

    private var accountSection: some View {
        Section {
            if auth.isLoggedIn {
                LabeledContent("Cuenta", value: auth.currentEmail ?? auth.displayName)
                VStack(alignment: .leading, spacing: 4) {
                    Label(syncTitle, systemImage: syncSymbol)
                        .font(.body)
                    Text(syncDetail)
                        .font(.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings.syncStatus")
                if auth.endedSession != nil {
                    Button(SessionEndedCard.action) {
                        nav.showSettings = false
                        focusSignIn()
                    }
                    .accessibilityIdentifier("settings.signInAgain")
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
                Button("Cerrar sesión", role: .destructive) { showSignOutConfirm = true }
                    .accessibilityIdentifier("settings.signOut")
            } else {
                Label("En este iPhone", systemImage: "iphone")
                Text("Tus pendientes y eventos se guardan aquí. Inicia sesión para sincronizarlos.")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
                Button("Iniciar sesión") {
                    nav.showSettings = false
                    focusSignIn()
                }
                .accessibilityIdentifier("settings.signIn")
            }
        } header: {
            Text("Cuenta y datos")
        }
    }

    /// Lo que Focus sabe de la persona para tratarla como a ella le gusta.
    private var aboutYouSection: some View {
        Section {
            HStack(spacing: 12) {
                Text("Tu nombre")
                TextField("Cómo te llamo", text: $nameDraft)
                    .multilineTextAlignment(.trailing)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .onSubmit { nameFocused = false }
                    .accessibilityIdentifier("settings.name")
            }
        } header: {
            Text("Sobre ti")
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

    private var novaSection: some View {
        Section {
            Picker("Estilo de respuesta", selection: Binding(
                get: { store.settings.novaPersonality },
                set: { value in store.updateSettings { $0.novaPersonality = value } }
            )) {
                ForEach(NovaPersonality.allCases) { personality in
                    Text(personality.displayName).tag(personality)
                }
            }
            .accessibilityIdentifier("settings.personality")
            Toggle("Usar memoria", isOn: Binding(
                get: { store.settings.novaMemoryEnabled },
                set: { value in store.updateSettings { $0.novaMemoryEnabled = value } }
            ))
            .accessibilityIdentifier("settings.memory")
            NavigationLink("Lo que \(AssistantBrand.displayName) recuerda") { NovaMemoryListView() }
                .accessibilityIdentifier("settings.memories")
        } header: {
            Text("Asistente")
        } footer: {
            Text("Al desactivar la memoria, \(AssistantBrand.displayName) deja de aprender y usar tus preferencias guardadas. Puedes revisarlas o borrarlas.")
        }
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
                Text("Encontramos pendientes y eventos guardados antes. Elige recuperarlos y revisa dónde se añadirán.")
            }
        }
    }

    private var notificationsSection: some View {
        Section {
            Toggle("Avisos de eventos y pendientes", isOn: Binding(
                get: { store.settings.remindersEnabled },
                set: { value in setRemindersEnabled(value) }
            ))
            .disabled(requestingNotifications)
            .accessibilityIdentifier("settings.reminders")

            if store.settings.remindersEnabled {
                Picker("Cuándo avisar", selection: Binding(
                    get: { store.settings.eventAlerts },
                    set: { value in store.updateSettings { $0.eventAlertStyle = value } }
                )) {
                    ForEach(EventAlertStyle.allCases) { Text($0.label).tag($0) }
                }
                .accessibilityIdentifier("settings.eventAlerts")
            }

            Toggle("Resumen de la mañana", isOn: Binding(
                get: { store.settings.morningSummaryOn },
                set: { enabled in
                    changingSummary = true
                    Task { @MainActor in
                        defer { changingSummary = false }
                        _ = await store.setMorningSummaryEnabled(enabled)
                        notificationStatus = await LocalNotificationService.shared.currentStatus()
                    }
                }
            ))
            .disabled(changingSummary || requestingNotifications)
            .accessibilityIdentifier("settings.morningSummary")

            if store.settings.morningSummaryOn {
                DatePicker("Hora del resumen", selection: Binding(
                    get: { summaryTime(store.morningSummaryTime) },
                    set: { date in
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                        let minutes = MorningSummary.clamp((parts.hour ?? 8) * 60 + (parts.minute ?? 0))
                        guard minutes != store.morningSummaryTime else { return }
                        store.updateSettings { $0.morningSummaryMinutes = minutes }
                    }
                ), in: summaryTime(MorningSummary.allowedMinutes.lowerBound)...summaryTime(MorningSummary.allowedMinutes.upperBound),
                   displayedComponents: .hourAndMinute)
                .accessibilityIdentifier("settings.morningSummaryTime")
            }

            switch notificationStatus {
            case .authorized, .provisional, .ephemeral:
                Label("Notificaciones permitidas", systemImage: "checkmark.circle")
                    .foregroundStyle(Theme.Colors.textSecondary)
            case .notDetermined:
                Button("Permitir notificaciones") {
                    setRemindersEnabled(true)
                }
                .disabled(requestingNotifications)
                .accessibilityIdentifier("settings.requestNotifications")
            case .denied:
                Button("Permitir en Ajustes del iPhone", action: openSystemSettings)
                    .accessibilityIdentifier("settings.openNotificationSettings")
                Text("Los eventos se guardan, pero el iPhone no puede avisarte.")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
            @unknown default:
                Button("Revisar Ajustes del iPhone", action: openSystemSettings)
            }
        } header: {
            Text("Notificaciones")
        } footer: {
            let denied = notificationStatus == .denied
            // De lo que está en el Calendario del iPhone ya avisa el Calendario.
            let calendarAlerts = denied || store.systemEvents.isEmpty ? "" : "De los eventos de tu calendario del iPhone te avisa el Calendario. "
            Text("\(Self.alertsHint(for: store.settings, denied: denied)) \(calendarAlerts)\(alarmHint)\(denied ? "" : "El resumen de la mañana te cuenta tu día, sin sonido, a la hora que elijas. ")El tono de los avisos sigue el estilo de respuesta que eliges arriba, en Asistente.")
        }
    }

    /// Lo que de verdad va a avisar con lo elegido arriba.
    static func alertsHint(for settings: AppSettings, denied: Bool) -> String {
        if denied { return "Cuando permitas las notificaciones, Focus te avisará según lo que elijas aquí." }
        guard settings.remindersEnabled else {
            return "Con los avisos apagados, de tus actividades y pendientes solo te avisa lo que pidas como alarma."
        }
        return (settings.eventAlerts == .onRequest
                ? "Solo te avisan las actividades en las que pidas un aviso."
                : "Toda actividad con hora te avisa; en cada una puedes elegir otro aviso.")
            + " Un pendiente con hora te avisa 30 minutos antes de vencer."
    }

    /// Antes de iOS 26 ninguna app puede poner una alarma: ahí no se ofrece.
    private var alarmHint: String {
        switch AlarmService.shared.access {
        case .unavailable: return ""
        case .denied: return "Para que una alarma suene aunque el iPhone esté en silencio, permite las alarmas de Focus en Ajustes del iPhone. "
        case .authorized, .notDetermined: return "Si quieres que suene aunque el iPhone esté en silencio, pídele a Focus una alarma. "
        }
    }

    /// Una hora del día (en minutos desde la medianoche) como fecha de hoy:
    /// lo que necesita el selector de hora.
    private func summaryTime(_ minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }

    private var adviceSection: some View {
        Section {
            Toggle("Recibir consejos", isOn: Binding(
                get: { store.settings.proactiveAdviceOn },
                set: { enabled in
                    changingAdvice = true
                    Task { @MainActor in
                        defer { changingAdvice = false }
                        _ = await store.setProactiveAdviceEnabled(enabled)
                        notificationStatus = await LocalNotificationService.shared.currentStatus()
                    }
                }
            ))
            .disabled(changingAdvice || requestingNotifications)
            .accessibilityIdentifier("settings.advice")

            Picker("Qué te interesa", selection: Binding(
                get: { store.settings.adviceTopic ?? .all },
                set: { topic in store.updateSettings { $0.adviceTopic = topic } }
            )) {
                ForEach(AdviceTopic.allCases, id: \.self) { topic in
                    Text(topic.label).tag(topic)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("settings.adviceTopic")

            Picker("También me interesa", selection: Binding(
                get: { store.settings.adviceInterest },
                set: { interest in store.updateSettings { $0.adviceInterest = interest } }
            )) {
                Text("Ningún tema").tag(nil as EventSection?)
                ForEach([EventSection.estudio, .entrenamiento, .descanso, .foco]) { section in
                    Text(section.displayName).tag(Optional(section))
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("settings.adviceInterest")

            if notificationStatus == .denied {
                Button("Permitir consejos en Ajustes del iPhone", action: openSystemSettings)
                    .accessibilityIdentifier("settings.adviceSystemSettings")
            }
        } header: {
            Text("Consejos de Focus")
        } footer: {
            Text("Hasta un consejo al día entre las 9:00 y las 20:00, según tus pendientes, tu agenda y el interés que elijas.")
        }
    }

    private var dayNotesSection: some View {
        Section {
            Toggle("Focus te escribe durante el día", isOn: Binding(
                get: { store.dayNotesOn && aiConsentGranted },
                set: { enabled in
                    if enabled && !aiConsentGranted {
                        dayNotesAwaitConsent = true
                        showAIConsent = true
                    } else {
                        setDayNotes(enabled)
                    }
                }
            ))
            .disabled(changingDayNotes || !auth.isLoggedIn)
            .accessibilityIdentifier("settings.daynotes")
            if store.dayNotesOn && aiConsentGranted {
                Picker("Cuántos mensajes", selection: Binding(
                    get: { store.settings.dayNotesLimit },
                    set: { limit in store.updateSettings { $0.dayNotesPerDay = limit } }
                )) {
                    Text("Uno al día").tag(1)
                    Text("Hasta dos").tag(2)
                    Text("Hasta tres").tag(3)
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("settings.daynotes.limit")
                if notificationStatus == .denied {
                    Button("Permitir avisos en Ajustes del iPhone", action: openSystemSettings)
                        .accessibilityIdentifier("settings.daynotes.system")
                }
            }
        } header: {
            Text("Mensajes del día")
        } footer: {
            Text(auth.isLoggedIn
                 ? "Mensajes cortos pensados para ti, entre las 10:00 y las 21:00: cómo te fue en algo, una idea para un rato libre o un dato de lo que te gusta. Para prepararlos, una o dos veces al día, al abrir Focus, se envían a OpenAI tu agenda, tus pendientes, parte de la conversación y lo que Focus recuerda de ti. No cuentan como mensajes tuyos."
                 : "Inicia sesión para que Focus te escriba durante el día.")
        }
    }

    private func setDayNotes(_ enabled: Bool) {
        changingDayNotes = true
        Task { @MainActor in
            defer { changingDayNotes = false }
            _ = await store.setDayNotesEnabled(enabled)
            notificationStatus = await LocalNotificationService.shared.currentStatus()
        }
    }

    private var initiativeSection: some View {
        Section {
            Toggle("\(AssistantBrand.displayName) toma la iniciativa", isOn: Binding(
                get: { store.hilanteInitiativeEnabled },
                set: { enabled in store.updateSettings { $0.hilanteInitiativeEnabled = enabled } }
            ))
            .accessibilityIdentifier("settings.hilanteInitiative")
        } footer: {
            Text("Te escribe al abrir Focus con un resumen o una propuesta, por ejemplo agendar un pendiente en un espacio libre. Se calcula en este iPhone y no envía tus datos.")
        }
    }

    /// Lo que Focus aprendió de la agenda de la persona, a la vista: qué
    /// repite cada semana y cómo le gustan sus avisos.
    private var habitsSection: some View {
        let proposes = store.settings.habitProposalsOn
        let habits = proposes ? store.learnedHabits() : []
        let lead = store.usualReminderLead()
        let dayStart = PersonalHabits.usualDayStart(events: store.events, now: Date())
        return Section {
            Toggle("Proponer lo que sueles hacer", isOn: Binding(
                get: { store.settings.habitProposalsOn },
                set: { enabled in store.updateSettings { $0.habitProposalsEnabled = enabled } }
            ))
            .disabled(!store.hilanteInitiativeEnabled)
            .accessibilityIdentifier("settings.habits")
            if proposes {
                if habits.isEmpty {
                    Text("Todavía no hay costumbres. Cuando repitas algo el mismo día de la semana durante tres semanas, aparecerá aquí.")
                        .font(.footnote)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityIdentifier("settings.habits.empty")
                } else {
                    ForEach(habits) { habit in
                        LabeledContent(habit.title,
                                       value: "\(PersonalHabits.weekdayPlural(habit.weekday)) · \(habitTime(habit.startMinutes))")
                    }
                }
            }
            if let lead {
                LabeledContent("Tus avisos", value: "\(HilanteInitiativePlanner.span(lead)) antes")
            }
            if let dayStart {
                LabeledContent("Tu día suele empezar", value: habitTime(dayStart))
            }
        } header: {
            Text("Tus costumbres")
        } footer: {
            Text(store.hilanteInitiativeEnabled
                 ? "Focus las deduce de tu agenda en este iPhone, sin IA. Si un día falta algo que sueles hacer, te propone agendarlo a tu hora de siempre."
                 : "Focus las deduce de tu agenda en este iPhone, sin IA. Para que te las proponga, activa primero que Focus tome la iniciativa.")
        }
    }

    /// Una hora del día en el formato del iPhone («20:00» o «8:00 p. m.»).
    private func habitTime(_ minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    private var calendarSection: some View {
        Section {
            Toggle("Mostrar eventos del iPhone", isOn: Binding(
                get: { store.settings.systemCalendarOn },
                set: { value in setSystemCalendarEnabled(value) }
            ))
            .disabled(requestingCalendar)
            .accessibilityIdentifier("settings.calendar")
            if store.settings.systemCalendarOn {
                Toggle("El asistente también los usa", isOn: Binding(
                    get: { store.settings.assistantUsesCalendar == true },
                    set: { value in store.updateSettings { $0.assistantUsesCalendar = value } }
                ))
                .accessibilityIdentifier("settings.calendar.assistant")
            }
        } header: {
            Text("Calendario del iPhone")
        } footer: {
            Text("Trae los eventos de tus calendarios a Focus. Lo que cambies o elimines aquí queda en Focus: el Calendario no se modifica."
                 + (store.settings.systemCalendarOn ? " Si el asistente los usa, cuando le escribes se envían a OpenAI el título, el día y la hora." : ""))
        }
    }

    private var appearanceSection: some View {
        Section("Apariencia") {
            Picker("Tema", selection: Binding(
                get: { store.settings.appearance },
                set: { value in store.updateSettings { $0.appearance = value } }
            )) {
                ForEach(AppearancePreference.allCases) { Text($0.displayName).tag($0) }
            }
            .accessibilityIdentifier("settings.appearance")
        }
    }

    private var privacySection: some View {
        Section {
            Toggle("Permitir IA externa", isOn: Binding(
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
            Link("Política de privacidad", destination: URL(string: "https://www.usefocus.me/privacidad")!)
            Link("Términos del servicio", destination: URL(string: "https://www.usefocus.me/terminos")!)
            if auth.isLoggedIn {
                Button(isDeletingAccount ? "Eliminando cuenta…" : "Eliminar cuenta", role: .destructive) {
                    showDeleteAccountAlert = true
                }
                .disabled(isDeletingAccount || auth.endedSession != nil)
                .accessibilityIdentifier("settings.deleteAccount")
            }
        } header: {
            Text("Privacidad")
        } footer: {
            Text("Con tu permiso, \(AssistantBrand.displayName) envía tu mensaje y el contexto necesario a proveedores de IA. Puedes retirar el permiso cuando quieras y seguir creando tareas y eventos a mano.")
        }
    }

    private var syncTitle: String {
        if auth.endedSession != nil { return "Tu sesión se cerró" }
        switch store.syncState {
        case .demo, .loggedOut: return "En este iPhone"
        case .idle: return store.lastSyncAt == nil ? "Sincronización disponible" : "Sincronizado"
        case .syncing: return "Sincronizando…"
        case .error: return "Sincronización pendiente"
        }
    }

    private var syncDetail: String {
        if auth.endedSession != nil { return "Tus cosas siguen aquí, con sus avisos. Entra otra vez para que se guarden en tu cuenta." }
        switch store.syncState {
        case .demo, .loggedOut: return "Inicia sesión para sincronizar tus datos."
        case .idle:
            if let date = store.lastSyncAt { return "Última actualización: \(DateFormatters.hourMinute.string(from: date))." }
            return "Tus datos se sincronizan con tu cuenta."
        case .syncing: return "Actualizando tus pendientes y eventos."
        case .error(let message): return message
        }
    }

    private var syncSymbol: String {
        if auth.endedSession != nil { return "person.crop.circle.badge.exclamationmark" }
        switch store.syncState {
        case .demo, .loggedOut: return "iphone"
        case .idle: return "checkmark.icloud"
        case .syncing: return "arrow.triangle.2.circlepath"
        case .error: return "exclamationmark.icloud"
        }
    }

    @MainActor
    private func refreshPermissions() async {
        notificationStatus = await LocalNotificationService.shared.currentStatus()
        aiConsentGranted = NovaAIConsent.granted
        if store.settings.systemCalendarOn && !SystemCalendarService.shared.isAuthorized {
            store.updateSettings { $0.showSystemCalendar = false }
            store.refreshSystemEvents()
        }
    }

    private func setRemindersEnabled(_ enabled: Bool) {
        guard !requestingNotifications else { return }
        if !enabled {
            store.updateSettings { $0.remindersEnabled = false; $0.notificationsEnabled = false }
            return
        }
        requestingNotifications = true
        Task { @MainActor in
            defer { requestingNotifications = false }
            let status = await LocalNotificationService.shared.currentStatus()
            notificationStatus = status == .notDetermined
                ? await LocalNotificationService.shared.requestAuthorization()
                : status
            let allowed = [.authorized, .provisional, .ephemeral].contains(notificationStatus)
            store.updateSettings { $0.remindersEnabled = allowed; $0.notificationsEnabled = allowed }
            if allowed { store.bootstrapLocalNotifications() }
        }
    }

    private func setSystemCalendarEnabled(_ enabled: Bool) {
        guard !requestingCalendar else { return }
        if !enabled {
            store.updateSettings { $0.showSystemCalendar = false }
            store.refreshSystemEvents()
            return
        }
        requestingCalendar = true
        Task { @MainActor in
            defer { requestingCalendar = false }
            if !(await store.connectSystemCalendar()) { showCalendarDeniedAlert = true }
        }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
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
            guard store.accountGeneration == generation else { return }
            store.clearAllLocalData()
            nav.showSettings = false
        } catch {
            deleteAccountError = "No pudimos eliminar tu cuenta. Revisa tu conexión e inténtalo de nuevo."
            HapticManager.shared.warning()
        }
    }
}

// Memories remain on the device and can always be reviewed or deleted.
struct NovaMemoryListView: View {
    /// State local — recargamos al hacer un delete porque NovaMemoryStore
    /// no es @Published. Si en el futuro lo convertimos a ObservableObject,
    /// quitamos esta capa.
    @State private var entries: [(category: NovaMemoryCategory, text: String, id: UUID)] = []
    @State private var showClearAll = false

    var body: some View {
        ZStack {
            Theme.Colors.surface.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    Text(headerText)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .padding(.horizontal, Theme.Spacing.lg)
                        .padding(.top, Theme.Spacing.md)

                    if entries.isEmpty {
                        emptyState
                    } else {
                        ForEach(NovaMemoryCategory.allCases, id: \.self) { cat in
                            let group = entries.filter { $0.category == cat }
                            if !group.isEmpty {
                                section(for: cat, entries: group)
                            }
                        }
                    }

                    if !entries.isEmpty {
                        Button(role: .destructive) {
                            showClearAll = true
                        } label: {
                            Text("Borrar todas las memorias")
                                .font(Theme.Typography.bodyEmphasized)
                                .foregroundStyle(Theme.Colors.danger)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(Theme.Colors.danger.opacity(0.08))
                                )
                        }
                        .padding(.horizontal, Theme.Spacing.lg)
                        .padding(.top, Theme.Spacing.md)
                    }
                }
                .padding(.bottom, Theme.Spacing.xxl)
            }
        }
        .navigationTitle("Lo que \(AssistantBrand.displayName) recuerda")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reload() }
        .alert("¿Borrar todas las memorias?", isPresented: $showClearAll) {
            Button("Cancelar", role: .cancel) { }
            Button("Borrar todo", role: .destructive) {
                NovaMemoryStore.shared.clearAll()
                reload()
                HapticManager.shared.warning()
            }
        } message: {
            Text("Esto borra todos los nombres, preferencias y reglas que \(AssistantBrand.displayName) aprendió de ti. Esta acción no se puede deshacer.")
        }
    }

    // MARK: - Subvistas

    private var headerText: String {
        if entries.isEmpty {
            return "Cuando le cuentas cosas a \(AssistantBrand.displayName) («Juan Pablo es mi coordinador», «teorías es Teorías de la Comunicación»), las guarda aquí para entenderte mejor después."
        }
        let n = entries.count
        return "\(AssistantBrand.displayName) recuerda \(n) cosa\(n == 1 ? "" : "s") sobre ti. Toca la X para que olvide \(n == 1 ? "eso" : "una"), o pídeselo en el chat."
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Theme.Colors.textTertiary)
            Text("Sin memorias guardadas")
                .font(Theme.Typography.bodyEmphasized)
                .foregroundStyle(Theme.Colors.textPrimary)
            Text("Ejemplo: dile a \(AssistantBrand.displayName) «mi mamá se llama Susana» y se acordará la próxima vez.")
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Theme.Spacing.lg)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Spacing.xxl)
    }

    private func section(
        for cat: NovaMemoryCategory,
        entries group: [(category: NovaMemoryCategory, text: String, id: UUID)]
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(label(for: cat))
                .font(Theme.Typography.captionEmphasized)
                .foregroundStyle(Theme.Colors.textTertiary)
                .padding(.horizontal, Theme.Spacing.lg)

            VStack(spacing: 0) {
                ForEach(Array(group.enumerated()), id: \.element.id) { idx, entry in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: icon(for: cat))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Theme.Colors.novaAccent)
                            .frame(width: 22, alignment: .center)
                        Text(entry.text)
                            .font(Theme.Typography.body)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button {
                            NovaMemoryStore.shared.deactivate(id: entry.id)
                            reload()
                            HapticManager.shared.tick()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Borrar memoria: \(entry.text)")
                        .accessibilityIdentifier("memory.delete.\(entry.id.uuidString)")
                    }
                    .padding(.horizontal, Theme.Spacing.md)
                    .padding(.vertical, 12)
                    if idx < group.count - 1 {
                        Divider().overlay(Theme.Colors.border)
                            .padding(.leading, Theme.Spacing.md + 22 + 12)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(Theme.Colors.surfaceElevated)
            )
            .padding(.horizontal, Theme.Spacing.lg)
        }
    }

    // MARK: - Helpers

    private func reload() {
        entries = NovaMemoryStore.shared.allActiveMemoriesHuman(maxEntries: 100)
    }

    private func label(for cat: NovaMemoryCategory) -> String {
        switch cat {
        case .personAlias:     return "PERSONAS"
        case .courseAlias:     return "RAMOS / CURSOS"
        case .preference:      return "PREFERENCIAS"
        case .schedulingRule:  return "REGLAS DE HORARIO"
        case .appBehaviorRule: return "REGLAS DE LA APP"
        case .projectContext:  return "PROYECTOS"
        case .academicContext: return "CONTEXTO ACADÉMICO"
        }
    }

    private func icon(for cat: NovaMemoryCategory) -> String {
        switch cat {
        case .personAlias:     return "person.fill"
        case .courseAlias:     return "book.fill"
        case .preference:      return "heart.fill"
        case .schedulingRule:  return "calendar"
        case .appBehaviorRule: return "gearshape.fill"
        case .projectContext:  return "folder.fill"
        case .academicContext: return "graduationcap.fill"
        }
    }
}
