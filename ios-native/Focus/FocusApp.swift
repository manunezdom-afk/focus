import SwiftUI
import UIKit

/// Delegate mínimo para recibir el device token de APNs. SwiftUI no expone
/// estos callbacks — el adaptor lo conecta al ciclo de vida de UIKit.
final class FocusAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in
            PushRegistrationService.shared.handleDeviceToken(token)
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        // Esperado en simulador sin soporte APNs — no es un error de app.
        debugLog("[Push] registro APNs falló: \(error.localizedDescription)")
    }

    /// Un encargo llegó con Focus cerrado: iOS lo despierta unos segundos para recibirlo.
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        guard identifier == ErrandCourier.identifier else { return completionHandler() }
        ErrandCourier.shared.wake(then: completionHandler)
    }
}

#if DEBUG
/// Las pruebas del dictado con grabaciones no abren la app, ni la cuenta, ni los datos.
@main
enum FocusLauncher {
    static func main() {
        if VoiceLab.requested { VoiceLabApp.main() } else { FocusApp.main() }
    }
}
#endif

#if !DEBUG
@main
#endif
struct FocusApp: App {
    @UIApplicationDelegateAdaptor(FocusAppDelegate.self) private var appDelegate
    @StateObject private var dataStore = FocusDataStore()
    @StateObject private var authStore = AuthStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        _ = LocalNotificationService.shared
        // También cuando el iPhone abre Focus solo porque llegó una tarjeta: ahí no hay pantalla que lo haga.
        AlertCards.watch()
        // Una compra de Focus Plus que quedó a medio camino llega apenas se abre la app.
        PlusStore.shared.watch()
        Theme.Colors.softenTabBar()
        WhatsNew.prepare()
        #if DEBUG
        if CommandLine.arguments.contains("--ui-testing") {
            UserDefaults.standard.set(!CommandLine.arguments.contains("--onboarding"), forKey: "focus.v1.hasSeenOnboarding")
            // La lista de primeros pasos solo aparece en las pruebas que la
            // piden: al terminar la bienvenida (`--onboarding`) o con
            // `--first-steps` (`--first-steps=account` la muestra como a quien
            // tiene cuenta; es solo presentación, no crea ninguna sesión).
            UserDefaults.standard.set(CommandLine.arguments.contains { $0.hasPrefix("--first-steps") },
                                      forKey: FirstStepsStorage.activeKey)
            UserDefaults.standard.set(false, forKey: FirstStepsStorage.hiddenKey)
            UserDefaults.standard.removeObject(forKey: FirstStepsStorage.tourKey)
            UserDefaults.standard.removeObject(forKey: FocusDataStore.welcomeKey)
        }
        // Test runner gate: `FOCUS_RUN_TESTS=1` env var (preferido —
        // `SIMCTL_CHILD_FOCUS_RUN_TESTS=1` desde el host) o argumento
        // `--run-nova-tests` en argv. Algunas combinaciones de simulador/
        // versión de iOS no propagan SIMCTL_CHILD_* a `ProcessInfo`, así
        // que aceptamos ambas formas.
        let testFlag = ProcessInfo.processInfo.environment["FOCUS_RUN_TESTS"]
        let argRunAll = CommandLine.arguments.contains("--run-nova-tests")
        let argRun50 = CommandLine.arguments.contains("--run-nova-50")
        let argRunSubtitle50 = CommandLine.arguments.contains("--run-subtitle-50")
        let argRun50Final = CommandLine.arguments.contains("--run-50-final")
        let argRunMemory = CommandLine.arguments.contains("--run-memory")
        let argRunBattery = CommandLine.arguments.contains("--run-battery")
        if testFlag != nil || argRunAll || argRun50 || argRunSubtitle50 || argRun50Final || argRunMemory || argRunBattery {
            if let docs = FileManager.default.urls(
                for: .documentDirectory, in: .userDomainMask
            ).first {
                let marker = docs.appendingPathComponent("focus-tests-started.log")
                try? "init reached test branch at \(Date())".write(
                    to: marker, atomically: true, encoding: .utf8
                )
            }

            // Flag "memory" → suite de memoria Nova (Phase 1-3 wire-up).
            // Flag "subtitle50" → suite del user spec 2026-05-27 (50 casos
            // con expectativa de subtitle).
            // Flag "50" → suite anterior (kind/hour/end-time).
            // Flag "1" o default → runAll() legacy.
            let runMemory = (testFlag == "memory") || argRunMemory
            let runSubtitle50 = (testFlag == "subtitle50") || argRunSubtitle50
            let run50Final = (testFlag == "final50") || argRun50Final
            let runFiftyOnly = (testFlag == "50") || argRun50
            let runBattery = (testFlag == "battery") || argRunBattery
            let result: String
            let outName: String
            if runBattery {
                // Batería integral eventos + subtítulos + recordatorios
                // (35 complejas + 15 simples). User spec 2026-06-13.
                result = NovaActionNormalizerTests.runEventReminderBattery()
                outName = "focus-validation-battery.log"
            } else if runMemory {
                result = NovaActionNormalizerTests.runValidationMemoryCases()
                outName = "focus-validation-memory.log"
            } else if run50Final {
                result = NovaActionNormalizerTests.runValidation50FinalCases()
                outName = "focus-validation-50final.log"
            } else if runSubtitle50 {
                result = NovaActionNormalizerTests.runValidationSubtitle50Cases()
                outName = "focus-validation-subtitle50.log"
            } else if runFiftyOnly {
                result = NovaActionNormalizerTests.runValidation50Cases()
                outName = "focus-validation-50.log"
            } else {
                result = NovaActionNormalizerTests.runAll()
                outName = "focus-tests.log"
            }
            print("===== NOVA TESTS =====\n\(result)\n=====================")
            if let docs = FileManager.default.urls(
                for: .documentDirectory, in: .userDomainMask
            ).first {
                let path = docs.appendingPathComponent(outName)
                try? result.write(to: path, atomically: true, encoding: .utf8)
            }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
            #if DEBUG
            .safeAreaInset(edge: .top, spacing: 0) { AccountLabBanner() }
            #endif
            .environmentObject(dataStore)
            .environmentObject(authStore)
            .modifier(ChosenTheme(appearance: dataStore.settings.appearance))
            .tint(Theme.Colors.focusAccent)
            .onReceive(NotificationCenter.default.publisher(for: .focusNotificationDelivered)) { _ in
                dataStore.refreshHilanteInitiativesIfAutomatic()
                dataStore.bootstrapLocalNotifications()
            }
            // «Listo» o «Hecho» en un aviso con Focus en marcha: se aplica ya.
            .onReceive(NotificationCenter.default.publisher(for: .focusOutsideMarks)) { _ in
                dataStore.applyOutsideMarks()
            }
            .onChange(of: dataStore.settings.remindersEnabled) { _, enabled in
                PushRegistrationService.shared.setEnabled(enabled)
            }
            // Conexión Auth → DataStore para sync Supabase. Cuando
            // cambia el estado de auth (login, refresh, logout, demo),
            // empujamos credenciales al store. Si hay sesión, dispara
            // fetch remoto + habilita upserts en mutaciones.
            .task(id: authChangeId) {
                syncAuthIntoDataStore()
                #if DEBUG
                HilantePresentationFixture.previewSync(in: dataStore)
                #endif
                dataStore.accountFullName = authStore.currentFullName
                dataStore.applyOutsideMarks()
                dataStore.refreshHilanteInitiativesIfAutomatic()
            }
            // Un toque en un widget: el sistema entrega el enlace solo a Focus.
            .onOpenURL { DeepLinkInbox.shared.receive($0) }
            // Lo que cambió con Focus en pausa ya se ve al abrir: lo marcado en un widget, el mensaje de la mañana, la propuesta
            // de hoy. Al esperar a `active`, lo de anoche se alcanzaba a ver y lo nuevo llegaba después, empujando lo demás.
            .onReturn {
                dataStore.applyOutsideMarks()
                dataStore.refreshHomeReply()
                dataStore.refreshHilanteInitiativesIfAutomatic(returning: true)
            }
            .onReceive(DayClock.shared.$today.dropFirst()) { _ in dataStore.refreshProposalDays() }
            // Al reactivarse la app, renovar el token si está por expirar.
            // Antes el refresh solo corría en AuthStore.init() → una sesión
            // viva > TTL del token quedaba con token muerto y Nova caía al
            // parser local (bug 2026-05-28).
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    // Antes de traer lo remoto: lo marcado en un widget ya es
                    // un cambio local más, y el día pudo haber cambiado.
                    dataStore.applyOutsideMarks()
                    dataStore.settleSession()
                    // Pudo dar o quitar el permiso de ubicación en Ajustes.
                    dataStore.placesMayHaveChanged()
                    dataStore.syncWidgetSnapshot()
                    dataStore.refreshHomeReply()
                    authStore.refreshIfNeeded()
                    dataStore.resumeErrands()
                    PlusStore.shared.refresh()
                    Task { await dataStore.refreshRest() }
                    Task { await dataStore.fetchRemoteAndMerge() }
                    dataStore.refreshSystemEvents()
                    // Con algo propuesto desde otra app se lee siempre: quizás viene de hacerlo allá.
                    ConnectionsStore.shared.refresh(force: dataStore.pendingHilanteInitiative?.kind == .connected)
                    LinkedCalendars.shared.refresh()
                    dataStore.bootstrapLocalNotifications()
                    // Push remotas: si el permiso de notificaciones ya está
                    // concedido, pedir/renovar el device token de APNs.
                    // Idempotente y barato — iOS re-entrega el token cacheado.
                    Task { await PushRegistrationService.shared.registerIfAuthorized() }
                } else if phase == .background { dataStore.scheduleErrandLook() }
            }
            // Bootstrap notificaciones locales: al arrancar la app,
            // re-asegurar que cada recordatorio futuro tenga su notif
            // programada. iOS no persiste notifs locales al reinstalar
            // ni siempre tras updates, así que esto cubre el gap.
            // Solo dispara una vez por sesión.
            .task {
                dataStore.bootstrapLocalNotifications()
                ConnectionsStore.shared.refresh()
                LinkedCalendars.shared.refresh()
                #if DEBUG
                if AccountLab.requested { await AccountLab.shared.run(dataStore) } else { await AccountLab.shared.tidy(dataStore) }
                // QA: `--alert-preview` deja ver los avisos reales en unos segundos.
                if let flag = CommandLine.arguments.first(where: { $0.hasPrefix("--alert-preview") }) {
                    if flag.hasSuffix("=clear") {
                        await LocalNotificationService.shared.clearPreviewAlerts()
                    } else {
                        await LocalNotificationService.shared.schedulePreviewAlerts(
                            style: dataStore.settings.novaPersonality, name: dataStore.personName)
                    }
                }
                #endif
            }
        }
        // Un momento con Focus cerrado para volver a mirar lo que vigila. Cuándo, lo decide iOS.
        .backgroundTask(.appRefresh(ErrandCourier.lookIdentifier)) { await lookAtErrands() }
    }

    @MainActor private func lookAtErrands() async {
        syncAuthIntoDataStore()
        await dataStore.lookAtErrandsAway()
    }

    /// Identidad que cambia cada vez que el `AuthState` produce credenciales
    /// distintas. Sirve como key del `.task(id:)` para re-evaluar.
    private var authChangeId: String {
        guard let session = authStore.openSession else { return authStore.isDemo ? "demo" : "loggedOut" }
        // Incluir expiresAt → cuando un refresh renueva el token, el id
        // cambia y `.task(id:)` re-empuja las nuevas credenciales al
        // dataStore (si solo usáramos userId, el token renovado no
        // llegaría a syncCredentials y Nova seguiría con el viejo).
        return "loggedIn:\(session.userId):\(session.expiresAt.timeIntervalSince1970):\(authStore.endedSession == nil)"
    }

    private func syncAuthIntoDataStore() {
        dataStore.renewAccessToken = { [weak authStore, weak dataStore] rejected in
            let fresh = await authStore?.accessToken(replacing: rejected)
            // Quien espera ese permiso tiene que saber ya si falló la red o si la sesión se cerró.
            dataStore?.sessionChanged(ended: authStore?.endedSession != nil)
            return fresh
        }
        authStore.willSignIn = { [weak dataStore] in dataStore?.holdDraftsForSignIn() }
        PlusStore.shared.onImproved = { [weak dataStore] in dataStore?.planImproved() }
        dataStore.sessionChanged(ended: authStore.endedSession != nil)
        if let session = authStore.openSession, let userId = UUID(uuidString: session.userId) {
            dataStore.applyAuthChange(
                accessToken: session.accessToken,
                userId: userId
            )
            PlusStore.shared.use(.init(accessToken: session.accessToken, userId: userId)) { [weak authStore] in await authStore?.accessToken(replacing: $0) }
            PushRegistrationService.shared.setEnabled(dataStore.settings.remindersEnabled)
            // Con sesión activa: subir el device token de APNs al backend
            // (si ya llegó) y pedirlo si el permiso de notifs existe.
            PushRegistrationService.shared.updateCredentials(
                accessToken: session.accessToken,
                userId: session.userId
            )
            Task { await PushRegistrationService.shared.registerIfAuthorized() }
        } else {
            dataStore.applyAuthChange(accessToken: nil, userId: nil)
            PlusStore.shared.use(nil)
            PushRegistrationService.shared.setEnabled(dataStore.settings.remindersEnabled)
            PushRegistrationService.shared.updateCredentials(accessToken: nil, userId: nil)
        }
    }
}
