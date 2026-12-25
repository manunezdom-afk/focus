import SwiftUI
import Foundation

/// Estado actual de la autenticación.
enum AuthState: Equatable {
    case loading                    // Resolviendo Keychain (instantáneo en práctica)
    case loggedOut                  // Sin sesión, sin demo
    case codeSent(email: String)    // Email enviado, esperando código
    case loggedIn(SupabaseSession)  // Sesión activa
    case demo                       // Modo demo (sin login real)
}

/// Store de autenticación. Se inyecta como `@EnvironmentObject` y reacciona
/// a cambios de `state`.
@MainActor
final class AuthStore: ObservableObject {
    @Published var state: AuthState = .loading
    @Published var lastError: String? = nil
    @Published var isWorking: Bool = false
    /// La sesión que el servidor ya no reconoce: se cerró desde la web o en otro aparato.
    /// La cuenta sigue abierta en este iPhone, con su día, sus avisos y sus alarmas, y
    /// Focus pide entrar otra vez. Volver a la bienvenida parecía haberlo borrado todo.
    @Published private(set) var endedSession: SupabaseSession?

    private let expiresAtKey = "focus.v1.auth.expiresAt"
    private let localModeKey = "focus.v2.auth.localMode"
    private static let codeKey = "focus.v2.auth.codeSent"
    /// Guard de reentrancia para que múltiples gatillos de refresh (init +
    /// scenePhase) no disparen llamadas concurrentes al endpoint de token.
    private var isRefreshing = false
    private var authGeneration = UUID()
    /// Timer proactivo de refresh. `refreshIfNeeded()` solo corría en init +
    /// scenePhase `.active`; una app mucho rato en primer plano (sin
    /// transición de escena) dejaba expirar el access token → Nova caía al
    /// parser local mid-sesión. Este timer renueva proactivamente.
    private var refreshTimer: Timer?

    init() {
        #if DEBUG
        if CommandLine.arguments.contains("--ui-testing") {
            state = CommandLine.arguments.contains("--onboarding") ? .loggedOut : .demo
            if CommandLine.arguments.contains("--session-ended") {
                let session = SupabaseSession(accessToken: "", refreshToken: "", expiresAt: .distantPast,
                                              userId: "qa", email: "qa@example.com", fullName: "")
                endedSession = session
                state = .loggedIn(session)
            }
            // Con cuenta y sin servidor: lo que ve quien ya entró.
            if CommandLine.arguments.contains("--signed-in") {
                state = .loggedIn(SupabaseSession(accessToken: "", refreshToken: "", expiresAt: .distantFuture,
                                                  userId: "qa", email: "qa@example.com", fullName: "Ana"))
            }
            return
        }
        // Camino completo contra el servidor: una sesión que de verdad ya no existe.
        if CommandLine.arguments.contains("--dead-session") {
            persistSession(SupabaseSession(accessToken: "qa", refreshToken: "qa-no-existe", expiresAt: .distantPast,
                                           userId: "00000000-0000-4000-8000-0000000000AA", email: "qa@example.com", fullName: ""))
        }
        #endif
        if let session = loadPersistedSession() {
            if !session.isExpired {
                // Sesión válida — entrar directo.
                state = .loggedIn(session)
            } else if !session.refreshToken.isEmpty {
                // Access token expirado pero hay refresh token: arrancar en
                // loading y disparar refresh asíncrono. Si funciona, la sesión
                // se renueva sin que el usuario vea Login.
                // Keep account-owned local data usable without connectivity.
                state = .loggedIn(session)
                Task { [weak self] in
                    await self?.attemptRefresh(using: session)
                }
            } else {
                // Hay cuenta, pero nada con qué renovarla.
                endedSession = session
                state = .loggedIn(session)
            }
        } else {
            state = Self.emailAwaitingCode().map { .codeSent(email: $0) }
                ?? (UserDefaults.standard.bool(forKey: localModeKey) ? .demo : .loggedOut)
        }
        startRefreshTimer()
    }

    deinit { refreshTimer?.invalidate() }

    // MARK: - Refresh

    /// Renueva proactivamente cada 60s aunque la app siga en primer plano (sin
    /// transición de escena). Arregla el bug donde el access token expiraba
    /// mid-sesión y Nova caía al parser local. `refreshIfNeeded()` es no-op
    /// hasta 120s antes de expirar, así que el costo es nulo el resto del tiempo.
    private func startRefreshTimer() {
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            // Cerrada, solo se vuelve a probar al abrir la app o al escribirle a Focus.
            Task { @MainActor in if self?.endedSession == nil { self?.refreshIfNeeded() } }
        }
    }

    /// Refresca proactivamente si el access token ya expiró o está por
    /// expirar (buffer 120s). Seguro de llamar seguido. Se invoca al volver
    /// la app a primer plano (scenePhase `.active`).
    ///
    /// **Por qué existe (bug 2026-05-28):** antes el refresh SOLO corría en
    /// `init()`. Una sesión viva más que el TTL del access token (~1h) — app
    /// mucho rato en foreground o reanudada de background sin matarla —
    /// quedaba con el token expirado: Nova recibía 401 y el cliente caía al
    /// parser local en silencio, y `Sincronizar ahora` devolvía "rechazado
    /// por RLS". Ahora renovamos al reactivarse la app.
    func refreshIfNeeded() {
        guard case .loggedIn(let session) = state else { return }
        guard !session.refreshToken.isEmpty else { return }
        let secondsToExpiry = session.expiresAt.timeIntervalSinceNow
        guard secondsToExpiry < 120 else { return }   // todavía fresco
        guard !isRefreshing else { return }
        // El día de la cuenta sigue a la vista pase lo que pase: sin red se vuelve a
        // intentar, y si el servidor la rechaza se pide entrar otra vez.
        Task { [weak self] in
            await self?.attemptRefresh(using: session)
        }
    }

    /// Un permiso distinto del que el servidor rechazó. Espera la renovación que
    /// ya esté en marcha o la pide; `nil` si no se pudo.
    func accessToken(replacing rejected: String) async -> String? {
        for _ in 0..<40 where isRefreshing { try? await Task.sleep(nanoseconds: 250_000_000) }
        if case .loggedIn(let session) = state, session.accessToken == rejected { await attemptRefresh(using: session) }
        guard case .loggedIn(let session) = state, session.accessToken != rejected else { return nil }
        return session.accessToken
    }

    private func attemptRefresh(using expired: SupabaseSession) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        let generation = authGeneration
        defer { if authGeneration == generation { isRefreshing = false } }
        do {
            let renewed = try await AuthService.refreshSession(refreshToken: expired.refreshToken)
            guard authGeneration == generation,
                  case .loggedIn(let current) = state,
                  current.userId == expired.userId else { return }
            let merged = SupabaseSession(
                accessToken: renewed.accessToken,
                refreshToken: renewed.refreshToken,
                expiresAt: renewed.expiresAt,
                userId: renewed.userId.isEmpty ? expired.userId : renewed.userId,
                email: renewed.email.isEmpty ? expired.email : renewed.email,
                fullName: renewed.fullName.isEmpty ? expired.fullName : renewed.fullName
            )
            persistSession(merged)
            lastError = nil
            endedSession = nil
            state = .loggedIn(merged)
        } catch {
            guard authGeneration == generation else { return }
            refreshFailed(error, for: expired)
        }
    }

    /// Un corte de red no dice nada de la sesión: se conserva para el siguiente intento.
    func refreshFailed(_ error: Error, for session: SupabaseSession) {
        if Self.requiresLogin(after: error) {
            lastError = nil
            endedSession = session
        } else {
            lastError = "No pudimos renovar la conexión. Tus datos siguen disponibles en este iPhone."
        }
    }

    static func requiresLogin(after error: Error) -> Bool {
        guard let authError = error as? AuthError else { return false }
        switch authError {
        case .otpExpired, .invalidCode: return true
        default: return false
        }
    }

    /// El correo al que se envió un código hace poco. Al buscarlo en Correo, iOS puede cerrar
    /// Focus: al volver no había dónde escribirlo.
    static func emailAwaitingCode(now: Date = Date()) -> String? {
        guard let saved = UserDefaults.standard.dictionary(forKey: codeKey), let email = saved["email"] as? String,
              let at = saved["at"] as? Date, (0..<30 * 60).contains(now.timeIntervalSince(at)) else { return nil }
        return email
    }

    static func rememberCode(sentTo email: String?, at now: Date = Date()) {
        guard let email else { return UserDefaults.standard.removeObject(forKey: codeKey) }
        UserDefaults.standard.set(["email": email, "at": now], forKey: codeKey)
    }

    private func invalidatePendingAuthentication() {
        Self.rememberCode(sentTo: nil)
        authGeneration = UUID()
        isRefreshing = false
        isWorking = false
    }

    // MARK: - Entrar otra vez

    /// La cuenta de los datos que muestra la app. No cambia mientras se entra otra vez:
    /// soltarla quitaría los avisos y las alarmas de la persona a mitad de camino.
    var openSession: SupabaseSession? {
        if case .loggedIn(let session) = state { return session }
        return isDemo ? nil : endedSession
    }

    /// Lo que hay que guardar antes de que el inicio de sesión reemplace las pantallas.
    var willSignIn: () -> Void = {}

    /// Abre el inicio de sesión sin soltar la cuenta que está a la vista.
    func signInAgain() {
        guard endedSession != nil, isLoggedIn else { return }
        invalidatePendingAuthentication()
        lastError = nil
        state = .loggedOut
    }

    /// «Ahora no»: de vuelta a lo que estaba viendo.
    func returnToEndedSession() {
        guard let session = endedSession, !isLoggedIn else { return }
        invalidatePendingAuthentication()
        lastError = nil
        state = .loggedIn(session)
    }

    // MARK: - Computed

    var isLoggedIn: Bool {
        if case .loggedIn = state { return true }
        return false
    }

    var isDemo: Bool {
        if case .demo = state { return true }
        return false
    }

    var isAuthenticatedOrDemo: Bool {
        isLoggedIn || isDemo
    }

    var currentEmail: String? {
        if case .loggedIn(let s) = state { return s.email }
        return nil
    }

    /// Nombre completo de la sesión activa si el provider lo dio
    /// (Google name/full_name o user_metadata.full_name). Vacío para
    /// usuarios OTP-only sin perfil enriquecido. La UI cae al email.
    var currentFullName: String? {
        if case .loggedIn(let s) = state {
            let trimmed = s.fullName.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return nil
    }

    /// Nombre que la UI muestra arriba en Ajustes/Perfil. Prioriza
    /// `fullName` real; si no hay, cae al email; si tampoco hay, devuelve
    /// "Usuario Focus".
    var displayName: String {
        if let name = currentFullName { return name }
        if let email = currentEmail, !email.isEmpty { return email }
        return "Usuario Focus"
    }

    /// True cuando la sesión activa tiene nombre real (no email). Útil
    /// para decidir si mostramos el email debajo como subtitle.
    var hasRealName: Bool {
        currentFullName != nil
    }

    var accessToken: String? {
        if case .loggedIn(let s) = state { return s.accessToken }
        return nil
    }

    // MARK: - Actions

    /// Pide código OTP al servidor.
    func sendOTP(email: String) async {
        guard !isWorking else { return }
        let generation = authGeneration
        lastError = nil
        isWorking = true
        defer { if authGeneration == generation { isWorking = false } }
        do {
            try await AuthService.sendOTP(email: email)
            guard authGeneration == generation else { return }
            let clean = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            state = .codeSent(email: clean)
            // Con una cuenta abierta se arranca en su día: ahí se pide entrar otra vez.
            if endedSession == nil { Self.rememberCode(sentTo: clean) }
            HapticManager.shared.success()
        } catch let err as AuthError {
            guard authGeneration == generation else { return }
            lastError = err.errorDescription
            HapticManager.shared.warning()
        } catch {
            guard authGeneration == generation else { return }
            lastError = error.localizedDescription
            HapticManager.shared.warning()
        }
    }

    /// Verifica el código y crea sesión.
    func verifyOTP(token: String) async {
        guard case .codeSent(let email) = state else { return }
        guard !isWorking else { return }
        let generation = authGeneration
        lastError = nil
        isWorking = true
        defer { if authGeneration == generation { isWorking = false } }
        do {
            let session = try await AuthService.verifyOTP(email: email, token: token)
            guard authGeneration == generation else { return }
            Self.rememberCode(sentTo: nil)
            persistSession(session)
            endedSession = nil
            state = .loggedIn(session)
            HapticManager.shared.success()
        } catch let err as AuthError {
            guard authGeneration == generation else { return }
            lastError = err.errorDescription
            HapticManager.shared.warning()
        } catch {
            guard authGeneration == generation else { return }
            lastError = error.localizedDescription
            HapticManager.shared.warning()
        }
    }

    /// Acceso con contraseña de la cuenta de revisión de Apple (solo esa cuenta).
    func signInWithPassword(email: String, password: String) async {
        guard !isWorking else { return }
        let generation = authGeneration
        lastError = nil
        isWorking = true
        defer { if authGeneration == generation { isWorking = false } }
        do {
            let session = try await AuthService.signInWithPassword(email: email, password: password)
            guard authGeneration == generation else { return }
            persistSession(session)
            endedSession = nil
            state = .loggedIn(session)
            HapticManager.shared.success()
        } catch let err as AuthError {
            guard authGeneration == generation else { return }
            lastError = err.errorDescription
            HapticManager.shared.warning()
        } catch {
            guard authGeneration == generation else { return }
            lastError = error.localizedDescription
            HapticManager.shared.warning()
        }
    }

    /// Vuelve al paso "ingresar email".
    func changeEmail() {
        invalidatePendingAuthentication()
        lastError = nil
        state = .loggedOut
    }

    /// Pide otro código (re-send) sin volver al paso anterior.
    func resendCode() async {
        guard case .codeSent(let email) = state else { return }
        await sendOTP(email: email)
        // sendOTP setea state = .codeSent(email) de nuevo, lo que es correcto.
    }

    /// Entra en modo demo (sin login).
    func enterDemo() {
        invalidatePendingAuthentication()
        UserDefaults.standard.set(true, forKey: localModeKey)
        lastError = nil
        endedSession = nil
        state = .demo
        HapticManager.shared.tap()
    }

    /// Cierra sesión.
    /// NO borra datos locales (FocusDataStore) — eso queda en Ajustes
    /// como acción manual del usuario.
    func signOut() {
        invalidatePendingAuthentication()
        UserDefaults.standard.removeObject(forKey: localModeKey)
        AuthService.signOut()
        UserDefaults.standard.removeObject(forKey: expiresAtKey)
        lastError = nil
        endedSession = nil
        state = .loggedOut
        HapticManager.shared.tick()
    }

    /// Sale de modo demo y vuelve a LoginView.
    func exitDemo() {
        invalidatePendingAuthentication()
        UserDefaults.standard.removeObject(forKey: localModeKey)
        lastError = nil
        endedSession = nil
        state = .loggedOut
        HapticManager.shared.tick()
    }

    /// Borra la cuenta en el backend (irreversible) y limpia la sesión
    /// local. Los datos locales (FocusDataStore) los borra la vista que
    /// llama — este store no conoce al data store.
    /// Lanza `AuthError` si el backend falla; en ese caso la sesión local
    /// queda intacta para poder reintentar.
    func deleteAccount() async throws {
        guard case .loggedIn(let session) = state else {
            throw AuthError.unknown("Necesitas una sesión activa para eliminar la cuenta.")
        }
        let generation = authGeneration
        try await AuthService.deleteAccount(accessToken: session.accessToken)
        guard generation == authGeneration else { throw CancellationError() }
        invalidatePendingAuthentication()
        // La cuenta ya no existe en el backend: limpiar todo rastro local
        // de auth (Keychain + expiración persistida).
        AuthService.signOut()
        UserDefaults.standard.removeObject(forKey: expiresAtKey)
        lastError = nil
        endedSession = nil
        state = .loggedOut
        HapticManager.shared.tick()
    }

    // MARK: - Persistencia

    private func loadPersistedSession() -> SupabaseSession? {
        guard let access = KeychainStore.get(.accessToken),
              let refresh = KeychainStore.get(.refreshToken),
              let userId = KeychainStore.get(.userId),
              let email = KeychainStore.get(.email),
              let expiresAt = UserDefaults.standard.object(forKey: expiresAtKey) as? Date else {
            return nil
        }
        // fullName puede no estar (data legacy persistida antes de pase 64).
        // Si está vacío, la UI cae al email.
        let fullName = KeychainStore.get(.fullName) ?? ""
        return SupabaseSession(
            accessToken: access,
            refreshToken: refresh,
            expiresAt: expiresAt,
            userId: userId,
            email: email,
            fullName: fullName
        )
    }

    private func persistSession(_ s: SupabaseSession) {
        UserDefaults.standard.removeObject(forKey: localModeKey)
        KeychainStore.set(s.accessToken, forKey: .accessToken)
        KeychainStore.set(s.refreshToken, forKey: .refreshToken)
        KeychainStore.set(s.userId, forKey: .userId)
        KeychainStore.set(s.email, forKey: .email)
        KeychainStore.set(s.fullName, forKey: .fullName)
        UserDefaults.standard.set(s.expiresAt, forKey: expiresAtKey)
    }
}
