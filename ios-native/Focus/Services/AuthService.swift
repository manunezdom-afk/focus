import Foundation

// MARK: - Errors

enum AuthError: Error, LocalizedError {
    case configMissing
    case invalidEmail
    case rateLimited
    case emailNotConfigured
    case emailSendFailed
    case invalidCode
    case otpExpired
    case invalidPassword
    case network(String)
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .configMissing:
            return "El acceso a tu cuenta no está disponible ahora. Inténtalo de nuevo más tarde."
        case .invalidEmail:
            return "Revisa que el correo tenga el formato nombre@dominio.com."
        case .rateLimited:
            return "Hubo demasiados intentos. Espera un momento antes de intentarlo de nuevo."
        case .emailNotConfigured:
            return "No podemos enviar códigos en este momento. Inténtalo de nuevo más tarde."
        case .emailSendFailed:
            return "No pudimos enviar el código. Inténtalo de nuevo en unos momentos."
        case .invalidCode:
            return "El código es incorrecto. Revísalo o pide uno nuevo."
        case .otpExpired:
            return "El código expiró. Pide uno nuevo."
        case .invalidPassword:
            return "La contraseña no es correcta."
        case .network:
            return "No pudimos conectar con Focus. Revisa tu conexión a internet e inténtalo de nuevo."
        case .unknown:
            return "No pudimos completar la solicitud. Inténtalo de nuevo en unos momentos."
        }
    }
}

// MARK: - Session model

/// Sesión de Supabase persistible (in-memory + Keychain).
struct SupabaseSession: Codable, Hashable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    let userId: String
    let email: String
    /// Nombre completo (Google `name`/`full_name` o Supabase
    /// `user_metadata.full_name`). Vacío si el provider no lo dio (típico
    /// en OTP-only sin perfil enriquecido). La UI debe caer al email.
    var fullName: String

    var isExpired: Bool {
        expiresAt <= Date()
    }

    init(accessToken: String, refreshToken: String, expiresAt: Date,
         userId: String, email: String, fullName: String = "") {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.userId = userId
        self.email = email
        self.fullName = fullName
    }

    /// Decoder custom para no romper sesiones persistidas en disco antes de
    /// que existiera el campo `fullName`. Si la key no existe → string vacío.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.accessToken = try c.decode(String.self, forKey: .accessToken)
        self.refreshToken = try c.decode(String.self, forKey: .refreshToken)
        self.expiresAt = try c.decode(Date.self, forKey: .expiresAt)
        self.userId = try c.decode(String.self, forKey: .userId)
        self.email = try c.decode(String.self, forKey: .email)
        self.fullName = try c.decodeIfPresent(String.self, forKey: .fullName) ?? ""
    }
}

// MARK: - Service

/// Capa HTTP para autenticación. Stateless.
/// - `sendOTP`: pega contra nuestro `/api/auth/email/send-otp` (Resend SMTP).
/// - `verifyOTP`: pega contra `<supabase>/auth/v1/verify` directamente.
enum AuthService {

    // MARK: - Network plumbing

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    private static let decoder = JSONDecoder()
    private static let encoder = JSONEncoder()

    // MARK: - Send OTP

    private struct SendBody: Encodable { let email: String }

    /// Envía el código OTP al correo. No devuelve el código (se entrega por email).
    static func sendOTP(email: String) async throws {
        let clean = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard clean.contains("@"), clean.count > 3, clean.count <= 254 else {
            throw AuthError.invalidEmail
        }

        let url = FocusConfig.apiOrigin.appendingPathComponent("/api/auth/email/send-otp")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(SendBody(email: clean))

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw AuthError.unknown("Respuesta HTTP inválida")
            }
            switch http.statusCode {
            case 200:
                return
            case 400:
                let body = try? decoder.decode(ErrorBody.self, from: data)
                if body?.error == "invalid_email" {
                    throw AuthError.invalidEmail
                }
                throw AuthError.unknown("Solicitud inválida")
            case 429:
                throw AuthError.rateLimited
            case 503:
                let body = try? decoder.decode(ErrorBody.self, from: data)
                if body?.error == "email_not_configured" {
                    throw AuthError.emailNotConfigured
                }
                throw AuthError.unknown("Servicio no configurado")
            case 502:
                throw AuthError.emailSendFailed
            default:
                throw AuthError.unknown("HTTP \(http.statusCode)")
            }
        } catch let err as AuthError {
            throw err
        } catch let err as URLError {
            throw AuthError.network(err.localizedDescription)
        } catch {
            throw AuthError.network(error.localizedDescription)
        }
    }

    // MARK: - Verify OTP

    private struct VerifyBody: Encodable {
        let email: String
        let token: String
        let type: String
    }

    /// Verifica el código contra Supabase y devuelve la sesión completa.
    static func verifyOTP(email: String, token: String) async throws -> SupabaseSession {
        guard FocusConfig.isAuthConfigured else {
            throw AuthError.configMissing
        }

        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // Supabase puede estar configurado en 6 u 8 dígitos — no truncamos.
        let cleanToken = token.filter(\.isNumber)
        guard cleanToken.count >= 6, cleanToken.count <= 10 else {
            throw AuthError.invalidCode
        }

        let url = FocusConfig.supabaseURL.appendingPathComponent("/auth/v1/verify")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(FocusConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(FocusConfig.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try encoder.encode(VerifyBody(email: cleanEmail, token: cleanToken, type: "email"))

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw AuthError.unknown("Respuesta HTTP inválida")
            }

            if (200..<300).contains(http.statusCode) {
                let r = try decoder.decode(VerifyResponse.self, from: data)
                let expiresAt = Date(timeIntervalSince1970: r.expires_at)
                return SupabaseSession(
                    accessToken: r.access_token,
                    refreshToken: r.refresh_token,
                    expiresAt: expiresAt,
                    userId: r.user.id,
                    email: r.user.email ?? cleanEmail,
                    fullName: r.user.user_metadata?.bestDisplayName ?? ""
                )
            }

            // Errores de Supabase
            if http.statusCode == 429 { throw AuthError.rateLimited }
            let body = try? decoder.decode(ErrorBody.self, from: data)
            let raw = body?.error_description ?? body?.msg ?? body?.error ?? ""
            let msg = raw.lowercased()

            if msg.contains("expired") {
                throw AuthError.otpExpired
            }
            if msg.contains("invalid") || msg.contains("incorrect") || msg.contains("token") {
                throw AuthError.invalidCode
            }
            if http.statusCode == 400 || http.statusCode == 401 || http.statusCode == 403 {
                throw AuthError.invalidCode
            }
            throw AuthError.unknown(raw.isEmpty ? "HTTP \(http.statusCode)" : raw)
        } catch let err as AuthError {
            throw err
        } catch let err as URLError {
            throw AuthError.network(err.localizedDescription)
        } catch {
            throw AuthError.network(error.localizedDescription)
        }
    }

    // MARK: - App Review (guía 2.1)

    /// Cuenta exclusiva para la revisión de Apple. El revisor no puede recibir
    /// el código por correo, así que esta cuenta, y solo esta, entra con
    /// contraseña. La crea `scripts/create-review-account.mjs`. El resto de las
    /// cuentas no tiene contraseña: su login sigue siendo solo con código.
    static let appReviewEmail = "appreview@usefocus.me"

    static func isAppReviewEmail(_ email: String) -> Bool {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == appReviewEmail
    }

    private struct PasswordBody: Encodable {
        let email: String
        let password: String
    }

    /// `POST /auth/v1/token?grant_type=password`, limitado a `appReviewEmail`.
    static func signInWithPassword(email: String, password: String) async throws -> SupabaseSession {
        guard FocusConfig.isAuthConfigured else {
            throw AuthError.configMissing
        }
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard isAppReviewEmail(cleanEmail) else { throw AuthError.invalidEmail }
        guard !password.isEmpty, password.count <= 128 else { throw AuthError.invalidPassword }

        var components = URLComponents(
            url: FocusConfig.supabaseURL.appendingPathComponent("/auth/v1/token"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [URLQueryItem(name: "grant_type", value: "password")]
        guard let url = components?.url else {
            throw AuthError.unknown("URL de acceso inválida")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(FocusConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(FocusConfig.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try encoder.encode(PasswordBody(email: cleanEmail, password: password))

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw AuthError.unknown("Respuesta HTTP inválida")
            }
            if (200..<300).contains(http.statusCode) {
                let r = try decoder.decode(RefreshResponse.self, from: data)
                let expiresAt: Date
                if let absolute = r.expires_at {
                    expiresAt = Date(timeIntervalSince1970: absolute)
                } else if let ttl = r.expires_in {
                    expiresAt = Date().addingTimeInterval(TimeInterval(ttl))
                } else {
                    expiresAt = Date().addingTimeInterval(3600)
                }
                guard let refreshToken = r.refresh_token, let user = r.user else {
                    throw AuthError.unknown("Respuesta de acceso incompleta")
                }
                return SupabaseSession(
                    accessToken: r.access_token,
                    refreshToken: refreshToken,
                    expiresAt: expiresAt,
                    userId: user.id,
                    email: user.email ?? cleanEmail,
                    fullName: user.user_metadata?.bestDisplayName ?? ""
                )
            }
            if http.statusCode == 429 { throw AuthError.rateLimited }
            if http.statusCode == 400 || http.statusCode == 401 { throw AuthError.invalidPassword }
            throw AuthError.unknown("HTTP \(http.statusCode)")
        } catch let err as AuthError {
            throw err
        } catch let err as URLError {
            throw AuthError.network(err.localizedDescription)
        } catch {
            throw AuthError.network(error.localizedDescription)
        }
    }

    // MARK: - Refresh session

    private struct RefreshBody: Encodable {
        let refresh_token: String
    }

    /// Renueva la sesión usando el refresh token. Devuelve la nueva sesión
    /// (con nuevo access_token + posiblemente nuevo refresh_token rotado).
    ///
    /// Endpoint: `POST /auth/v1/token?grant_type=refresh_token`.
    /// Supabase a veces rota el refresh_token (recomendado) y a veces lo
    /// reutiliza — siempre tomamos el que viene en la respuesta.
    static func refreshSession(refreshToken: String) async throws -> SupabaseSession {
        guard FocusConfig.isAuthConfigured else {
            throw AuthError.configMissing
        }
        guard !refreshToken.isEmpty else {
            throw AuthError.invalidCode
        }

        var components = URLComponents(
            url: FocusConfig.supabaseURL.appendingPathComponent("/auth/v1/token"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]
        guard let url = components?.url else {
            throw AuthError.unknown("URL refresh inválida")
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(FocusConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(FocusConfig.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try encoder.encode(RefreshBody(refresh_token: refreshToken))

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw AuthError.unknown("Respuesta HTTP inválida")
            }

            if (200..<300).contains(http.statusCode) {
                let r = try decoder.decode(RefreshResponse.self, from: data)
                // Supabase puede devolver expires_at (Unix seconds) o sólo
                // expires_in (TTL en segundos). Preferimos expires_at; si
                // falta, derivamos de expires_in.
                let expiresAt: Date
                if let absolute = r.expires_at {
                    expiresAt = Date(timeIntervalSince1970: absolute)
                } else if let ttl = r.expires_in {
                    expiresAt = Date().addingTimeInterval(TimeInterval(ttl))
                } else {
                    // Fallback ultra-conservador: 1 hora desde ahora.
                    expiresAt = Date().addingTimeInterval(3600)
                }
                return SupabaseSession(
                    accessToken: r.access_token,
                    // Supabase a veces no devuelve refresh nuevo (raro). Si no
                    // viene, reutilizamos el viejo — sigue siendo válido hasta
                    // que el server lo rote.
                    refreshToken: r.refresh_token ?? refreshToken,
                    expiresAt: expiresAt,
                    userId: r.user?.id ?? "",
                    email: r.user?.email ?? "",
                    fullName: r.user?.user_metadata?.bestDisplayName ?? ""
                )
            }

            // Errores: refresh token vencido/revocado → forzar re-login.
            throw refreshError(status: http.statusCode, data: data)
        } catch let err as AuthError {
            throw err
        } catch let err as URLError {
            throw AuthError.network(err.localizedDescription)
        } catch {
            throw AuthError.network(error.localizedDescription)
        }
    }

    /// `code` viene como número en unas respuestas y como texto en otras: leerlo botaba la
    /// respuesta entera y la app nunca sabía por qué no podía renovar.
    private struct RefreshErrorBody: Decodable {
        let error_description: String?
        let error_code: String?
        let msg: String?
    }

    /// Supabase dijo que esa sesión ya no existe (se cerró desde la web o en otro aparato):
    /// hay que entrar otra vez. Un corte, un límite de intentos o la página de otro (el
    /// portal de un hotel, un filtro) son pasajeros, y la sesión se conserva.
    static func refreshError(status: Int, data: Data) -> AuthError {
        let body = try? decoder.decode(RefreshErrorBody.self, from: data)
        let reason = body?.error_description ?? body?.msg ?? body?.error_code ?? ""
        if [400, 401, 403].contains(status), !reason.isEmpty { return .otpExpired }
        return .unknown(reason.isEmpty ? "HTTP \(status)" : reason)
    }

    // MARK: - Sign out

    /// MVP: solo limpia local. Cuando agreguemos sync con backend, llamar
    /// `/auth/v1/logout` con el bearer para invalidar el refresh token server-side.
    static func signOut() {
        KeychainStore.clearAllAuth()
    }

    // MARK: - Delete account

    private struct DeleteAccountBody: Encodable { let confirm: String }

    /// Borra la cuenta del usuario y TODOS sus datos en el backend
    /// (Guideline 5.1.1(v) — eliminación de cuenta in-app). Irreversible.
    /// La UI pide confirmación tipeando "ELIMINAR" ANTES de llamar aquí; el
    /// literal "DELETE" del body es el cinturón que exige el endpoint
    /// (`api/auth/delete-account.js`), no el texto que ve el usuario.
    static func deleteAccount(accessToken: String) async throws {
        let url = FocusConfig.apiOrigin.appendingPathComponent("/api/auth/delete-account")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        req.httpBody = try encoder.encode(DeleteAccountBody(confirm: "DELETE"))

        do {
            let (_, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw AuthError.unknown("Respuesta HTTP inválida")
            }
            switch http.statusCode {
            case 200:
                return
            case 401:
                throw AuthError.unknown("Tu sesión expiró. Inicia sesión de nuevo e inténtalo otra vez.")
            case 429:
                throw AuthError.rateLimited
            default:
                throw AuthError.unknown("No se pudo eliminar la cuenta (HTTP \(http.statusCode)). Inténtalo de nuevo.")
            }
        } catch let err as AuthError {
            throw err
        } catch let err as URLError {
            throw AuthError.network(err.localizedDescription)
        } catch {
            throw AuthError.network(error.localizedDescription)
        }
    }
}

// MARK: - Wire types (privados al servicio)

private struct VerifyResponse: Decodable {
    let access_token: String
    let refresh_token: String
    let expires_at: Double
    let user: SBUser

    struct SBUser: Decodable {
        let id: String
        let email: String?
        let user_metadata: UserMetadata?
    }
}

private struct RefreshResponse: Decodable {
    let access_token: String
    let refresh_token: String?
    let expires_at: Double?
    let expires_in: Int?
    let user: SBUser?

    struct SBUser: Decodable {
        let id: String
        let email: String?
        let user_metadata: UserMetadata?
    }
}

/// Subset de `user_metadata` que nos interesa. Supabase guarda metadata
/// arbitraria pero estos campos son los que llenan Google y los proveedores
/// más comunes:
///   - `full_name`: "Martín Núñez" (Google `name`).
///   - `name`: a veces presente con el mismo valor que `full_name`.
///   - `given_name` / `family_name`: nombre/apellido por separado.
/// Si el usuario solo hizo OTP sin enriquecer perfil, todos vienen nil → la
/// UI cae al email.
struct UserMetadata: Decodable {
    let full_name: String?
    let name: String?
    let given_name: String?
    let family_name: String?

    /// Mejor nombre disponible, priorizando full_name → name → "given family".
    /// Devuelve string vacío si nada está disponible.
    var bestDisplayName: String {
        if let fn = full_name?.trimmingCharacters(in: .whitespacesAndNewlines), !fn.isEmpty {
            return fn
        }
        if let n = name?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
            return n
        }
        let given = given_name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let family = family_name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let combined = [given, family].filter { !$0.isEmpty }.joined(separator: " ")
        return combined
    }
}

private struct ErrorBody: Decodable {
    let error: String?
    let error_description: String?
    let msg: String?
    let code: String?
}
