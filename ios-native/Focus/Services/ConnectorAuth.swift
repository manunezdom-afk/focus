import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

enum ConnectorError: Error, Equatable {
    /// La persona cerró la ventana.
    case canceled
    /// Dijo que no, en la app conectada o en el permiso del iPhone.
    case denied
    case offline
    /// El permiso venció o lo quitaron desde la otra app: hay que conectar otra vez.
    case expired
    case unavailable
    case notSaved
    /// Google deja desmarcar permisos: sin el de los eventos no hay nada que leer.
    case incomplete

    func message(for connector: Connector) -> String? {
        switch self {
        case .canceled: return nil
        case .denied:
            return connector == .reminders
                ? "Focus no tiene permiso para leer tus recordatorios. Actívalo en Ajustes del iPhone → Privacidad y seguridad → Recordatorios → Focus."
                : "No diste permiso en \(connector.name), así que no se conectó. Puedes intentarlo cuando quieras."
        case .offline: return "No hay conexión a internet. Inténtalo de nuevo cuando vuelva."
        case .expired: return "\(connector.name) pidió conectar de nuevo."
        case .unavailable: return "\(connector.name) no respondió bien. Espera un momento e inténtalo de nuevo."
        case .incomplete: return "Faltó un permiso. Inténtalo de nuevo y, en la ventana de Google, deja marcadas las casillas del calendario."
        case .notSaved: return "No se pudo guardar la conexión en este iPhone. Revisa el espacio disponible e inténtalo de nuevo."
        }
    }
}

typealias ConnectorTransport = (URLRequest) async throws -> (Data, HTTPURLResponse)

/// Con qué direcciones y permisos se conecta cada servicio. Focus no tiene claves secretas: cada
/// conexión usa una clave de un solo uso (PKCE) que no sale del iPhone.
struct ConnectorAuth: Equatable {
    let authorize: URL
    let token: URL
    let revoke: URL
    let clientID: String
    let redirect: String
    let callbackScheme: String
    var scope: String?
    var resource: String?
    var issuer: String?
    /// Google entra directo con la última cuenta usada: así deja elegir.
    var prompt: String?

    /// La ficha pública de Focus (`public/conexiones/focus-ios.json`): su dirección es el identificador.
    private static let document = "https://www.usefocus.me/conexiones/focus-ios.json"
    /// Estos servicios solo devuelven a una dirección https: esa página le pasa la respuesta a la app.
    /// Cambiarla rompe la conexión por un tiempo: Todoist guarda la ficha y rechaza una dirección que no conoce.
    private static let bridge = "https://www.usefocus.me/conectar"
    private static let scheme = "me.usefocus.app"

    static let todoist = ConnectorAuth(
        authorize: URL(string: "https://app.todoist.com/oauth/authorize")!,
        token: URL(string: "https://api.todoist.com/oauth/access_token")!,
        revoke: URL(string: "https://api.todoist.com/api/v1/revoke")!,
        clientID: document, redirect: bridge, callbackScheme: scheme, scope: "data:read"
    )
    static let notion = ConnectorAuth(
        authorize: URL(string: "https://mcp.notion.com/authorize")!,
        token: URL(string: "https://mcp.notion.com/token")!,
        revoke: URL(string: "https://mcp.notion.com/token")!,
        clientID: document, redirect: bridge, callbackScheme: scheme, scope: "default",
        resource: "https://mcp.notion.com/mcp", issuer: "https://mcp.notion.com"
    )
    static func gmail(clientID: String) -> ConnectorAuth { google(clientID, scope: "https://www.googleapis.com/auth/gmail.readonly") }
    static func googleCalendar(clientID: String) -> ConnectorAuth {
        google(clientID, scope: GoogleCalendarReader.eventsScope + " " + GoogleCalendarReader.listScope)
    }

    private static func google(_ clientID: String, scope: String) -> ConnectorAuth {
        let scheme = clientID.split(separator: ".").reversed().joined(separator: ".")
        return ConnectorAuth(
            authorize: URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!,
            token: URL(string: "https://oauth2.googleapis.com/token")!,
            revoke: URL(string: "https://oauth2.googleapis.com/revoke")!,
            clientID: clientID, redirect: scheme + ":/oauth2redirect", callbackScheme: scheme,
            scope: scope, prompt: "select_account"
        )
    }

    /// Cuál es Focus para Google. `nil` mientras el dueño no lo haya creado.
    static var googleID: String? {
        #if DEBUG
        if let testGoogleID { return testGoogleID }
        #endif
        return FocusConfig.googleClientID
    }
    #if DEBUG
    static var testGoogleID: String?
    #endif

    static func of(_ connector: Connector) -> ConnectorAuth? {
        switch connector {
        case .calendar, .reminders: return nil
        case .todoist: return todoist
        case .notion: return notion
        case .google: return googleID.map(googleCalendar)
        case .gmail: return googleID.map(gmail)
        }
    }
}

struct ConnectorTokens: Codable, Equatable {
    var access: String
    var refresh: String?
    var expiresAt: Date?
}

/// Un intento de conexión. `state` y `verifier` nacen aquí y mueren aquí: una respuesta que no los
/// traiga no es de este intento.
struct ConnectorAttempt {
    let auth: ConnectorAuth
    let state: String
    let verifier: String

    init(_ auth: ConnectorAuth, random: () -> Data = ConnectorAttempt.secret) {
        self.auth = auth
        state = Self.encoded(random())
        verifier = Self.encoded(random())
    }

    private static func secret() -> Data {
        // `SymmetricKey` usa el generador seguro del sistema.
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }

    static func encoded(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    var url: URL {
        var parts = URLComponents(url: auth.authorize, resolvingAgainstBaseURL: false)!
        let challenge = Self.encoded(Data(SHA256.hash(data: Data(verifier.utf8))))
        parts.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: auth.clientID),
            URLQueryItem(name: "redirect_uri", value: auth.redirect),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ] + [("scope", auth.scope), ("resource", auth.resource), ("prompt", auth.prompt)].compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
        return parts.url!
    }

    func code(from callback: URL) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state else { throw ConnectorError.unavailable }
        if let error = value("error") { throw error == "access_denied" ? ConnectorError.denied : .unavailable }
        if let issuer = auth.issuer, let answered = value("iss"), answered != issuer { throw ConnectorError.unavailable }
        guard let code = value("code"), !code.isEmpty else { throw ConnectorError.unavailable }
        return code
    }
}

enum ConnectorOAuth {
    struct Grant {
        let tokens: ConnectorTokens
        /// Notion dice aquí cómo se llama el espacio conectado.
        let account: String?
        /// Lo que de verdad permitió. `nil` si el servicio no lo dice.
        let scopes: Set<String>?
    }

    static func exchange(_ code: String, attempt: ConnectorAttempt, now: Date = Date(), transport: ConnectorTransport) async throws -> Grant {
        try await ask(attempt.auth, [
            "grant_type": "authorization_code", "code": code, "client_id": attempt.auth.clientID,
            "redirect_uri": attempt.auth.redirect, "code_verifier": attempt.verifier, "resource": attempt.auth.resource
        ], previous: nil, now: now, transport: transport)
    }

    static func renew(_ tokens: ConnectorTokens, auth: ConnectorAuth, now: Date = Date(), transport: ConnectorTransport) async throws -> ConnectorTokens {
        guard let refresh = tokens.refresh else { throw ConnectorError.expired }
        return try await ask(auth, [
            "grant_type": "refresh_token", "refresh_token": refresh, "client_id": auth.clientID, "resource": auth.resource
        ], previous: refresh, now: now, transport: transport).tokens
    }

    /// Se intenta y no se insiste: la llave ya se borró del iPhone. Todoist no deja que una app sin clave
    /// secreta retire el permiso; por eso la pantalla cuenta dónde quitarlo también allá.
    static func revoke(_ tokens: ConnectorTokens, auth: ConnectorAuth, transport: ConnectorTransport) async {
        var request = form(auth.revoke, ["token": tokens.refresh ?? tokens.access, "client_id": auth.clientID])
        request.timeoutInterval = 10
        if auth == .todoist { request.setValue("Bearer " + tokens.access, forHTTPHeaderField: "Authorization") }
        _ = try? await transport(request)
    }

    private struct Answer: Decodable {
        let access_token: String?
        let refresh_token: String?
        let expires_in: Double?
        let workspace_name: String?
        let scope: String?
        let error: String?
    }

    private static func ask(_ auth: ConnectorAuth, _ fields: [String: String?], previous: String?, now: Date,
                            transport: ConnectorTransport) async throws -> Grant {
        let (data, http) = try await reach { try await transport(form(auth.token, fields)) }
        let answer = try? JSONDecoder().decode(Answer.self, from: data)
        guard http.statusCode == 200, let access = answer?.access_token, !access.isEmpty else {
            throw answer?.error == "invalid_grant" ? ConnectorError.expired : .unavailable
        }
        return Grant(tokens: ConnectorTokens(access: access, refresh: answer?.refresh_token ?? previous,
                                             expiresAt: answer?.expires_in.map { now.addingTimeInterval($0) }),
                     account: answer?.workspace_name, scopes: answer?.scope.map { Set($0.split(separator: " ").map(String.init)) })
    }

    /// Un corte de internet no es un permiso vencido.
    static func reach<T>(_ work: () async throws -> T) async throws -> T {
        do { return try await work() } catch let error as URLError {
            throw error.code == .cancelled ? ConnectorError.canceled : .offline
        }
    }

    private static func form(_ url: URL, _ fields: [String: String?]) -> URLRequest {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Data(fields.compactMap { name, value in
            value.flatMap { $0.addingPercentEncoding(withAllowedCharacters: allowed) }.map { "\(name)=\($0)" }
        }.sorted().joined(separator: "&").utf8)
        return request
    }

    /// Sin caché ni galletas propias: lo que se lee de otra app no queda guardado en el iPhone.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 15
        return URLSession(configuration: configuration)
    }()

    static func live(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ConnectorError.unavailable }
        return (data, http)
    }
}

/// Las llaves de cada conexión, en el Llavero de este iPhone. No viajan en las copias de seguridad.
struct ConnectorVault {
    var read: (String) -> Data?
    var write: (String, Data) -> Bool
    var delete: (String) -> Void

    static let keychain = ConnectorVault(
        read: { name in
            var query = Self.item(name)
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var found: AnyObject?
            return SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
        },
        write: { name, data in
            SecItemDelete(Self.item(name) as CFDictionary)
            var query = Self.item(name)
            query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
        },
        delete: { name in SecItemDelete(Self.item(name) as CFDictionary) }
    )

    private static func item(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "me.usefocus.app.connections", kSecAttrAccount as String: name]
    }
}

/// La ventana del sistema donde la persona entra en la otra app. Focus nunca ve su contraseña.
@MainActor
final class ConnectorWindow: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func open(_ url: URL, scheme: String) async throws -> URL {
        defer { session = nil }
        return try await withCheckedThrowingContinuation { continuation in
            var answered = false
            func answer(_ result: Result<URL, Error>) {
                guard !answered else { return }
                answered = true
                continuation.resume(with: result)
            }
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { callback, error in
                DispatchQueue.main.async {
                    if let callback { return answer(.success(callback)) }
                    let closed = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
                    answer(.failure(closed ? ConnectorError.canceled : .unavailable))
                }
            }
            session.presentationContextProvider = self
            self.session = session
            if !session.start() { answer(.failure(ConnectorError.unavailable)) }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return scene?.keyWindow ?? scene?.windows.first ?? ASPresentationAnchor()
    }
}
