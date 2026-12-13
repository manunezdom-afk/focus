import Foundation

// MARK: - Errores

enum SupabaseSyncError: Error, LocalizedError {
    case notAuthenticated
    case configMissing
    case tableNotFound      // 404: probablemente falta correr migración 018
    case rlsRejected        // 401/403: RLS rechazó (user_id no matchea)
    case network(String)
    case server(Int, String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        // Copy visible en Ajustes → Sincronización: sin jerga técnica ni
        // respuestas crudas del servidor. El detalle va en `debugDetail`.
        case .notAuthenticated:
            return "Inicia sesión para sincronizar tus datos."
        case .configMissing:
            return "No pudimos conectar con el servidor. Inténtalo más tarde."
        case .tableNotFound:
            return "No pudimos sincronizar. Inténtalo más tarde."
        case .rlsRejected:
            return "No pudimos verificar tu sesión. Si el problema sigue, cierra sesión y vuelve a entrar."
        case .network:
            return "Sin conexión. Tus cambios se enviarán cuando vuelva la red."
        case .server:
            return "El servidor no respondió bien. Inténtalo más tarde."
        case .decoding:
            return "No pudimos leer tus datos. Inténtalo más tarde."
        }
    }

    /// Detalle técnico para logs de desarrollo. Nunca se muestra en la UI.
    var debugDetail: String {
        switch self {
        case .notAuthenticated:       return "notAuthenticated"
        case .configMissing:          return "configMissing"
        case .tableNotFound:          return "tableNotFound (404)"
        case .rlsRejected:            return "rlsRejected (401/403)"
        case .network(let msg):       return "network: \(msg)"
        case .server(let code, let msg): return "server \(code): \(msg)"
        case .decoding(let msg):      return "decoding: \(msg)"
        }
    }
}

// MARK: - Service

/// Cliente REST contra Supabase para sincronizar eventos y tareas iOS-native.
///
/// Reglas:
/// - **Stateless** y `actor`-free. Cada método toma `accessToken` + `userId`
///   explícitos; nada de singletons de auth global.
/// - **Solo se invoca cuando `auth.state == .loggedIn`**. Modo demo NO llega
///   acá (FocusDataStore es responsable de gatear).
/// - **Falla suave**: si la red falla o la migración no está aplicada, se
///   lanza un error específico pero la app NO crashea. El caller (sync
///   coordinator en `FocusDataStore`) decide si lo ignora o lo expone al usuario.
/// - **NUNCA loguea tokens completos**. Si necesita debug, los redacta.
/// - **Idempotente**: upsert usa `Prefer: resolution=merge-duplicates`, así
///   re-enviar la misma fila no falla.
///
/// Endpoints:
/// - `POST /rest/v1/focus_events?on_conflict=id` (upsert)
/// - `GET  /rest/v1/focus_events?user_id=eq.<uid>&deleted_at=is.null`
/// - `PATCH /rest/v1/focus_events?id=eq.<id>` (update específico — usado
///   para soft delete con `deleted_at=now()`)
/// - Mismo patrón para `focus_tasks`.
enum SupabaseSyncService {

    // MARK: - Network

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()

    /// Encoder de compatibilidad: omite `subtitle` / `reminder_offsets` /
    /// `reminder_notes` cuando son nil. Solo se usa como reintento si el
    /// servidor todavía no tiene esas columnas (migración 019 sin aplicar).
    private static let legacyEncoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.keyEncodingStrategy = .convertToSnakeCase
        e.userInfo[RemoteFocusEvent.omitExtendedColumnsKey] = true
        return e
    }()

    private static let isoWithFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoPlain = ISO8601DateFormatter()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        // Postgres devuelve `timestamptz` con microsegundos
        // ("2026-05-10T12:34:56.123456+00:00"). La estrategia `.iso8601`
        // estándar no acepta fracciones de segundo → el fetch completo
        // fallaba al decodificar. Probamos con fracción y luego sin ella.
        d.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = SupabaseSyncService.isoWithFraction.date(from: raw)
                ?? SupabaseSyncService.isoPlain.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Fecha inválida: \(raw)"
            )
        }
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    /// Decodifica cada fila por separado: una fila corrupta no debe tirar
    /// abajo la sincronización completa.
    private struct LossyRow<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws {
            value = try? T(from: decoder)
        }
    }

    /// Tamaño de página para los GET. Supabase corta las respuestas en
    /// 1000 filas por defecto, así que pedimos por páginas hasta agotar.
    private static let pageSize = 1000
    private static let maxPages = 25

    // MARK: - Helpers

    /// Construye la URL para una tabla con query params opcionales.
    private static func url(table: String, query: [URLQueryItem] = []) throws -> URL {
        var comps = URLComponents(
            url: FocusConfig.supabaseURL.appendingPathComponent("/rest/v1/\(table)"),
            resolvingAgainstBaseURL: false
        )
        comps?.queryItems = query.isEmpty ? nil : query
        guard let url = comps?.url else {
            throw SupabaseSyncError.configMissing
        }
        return url
    }

    /// Headers comunes: apikey (publishable) + Authorization Bearer del
    /// usuario + Content-Type. NO loguear estos headers.
    private static func authHeaders(accessToken: String) -> [String: String] {
        [
            "apikey": FocusConfig.supabaseAnonKey,
            "Authorization": "Bearer \(accessToken)",
            "Content-Type": "application/json"
        ]
    }

    private static func performRequest(_ req: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw SupabaseSyncError.network("respuesta HTTP inválida")
            }
            return (data, http)
        } catch let err as URLError {
            throw SupabaseSyncError.network(err.localizedDescription)
        } catch let err as SupabaseSyncError {
            throw err
        } catch {
            throw SupabaseSyncError.network(error.localizedDescription)
        }
    }

    private static func interpretError(_ http: HTTPURLResponse, body: Data) throws -> Never {
        let bodyString = String(data: body, encoding: .utf8) ?? ""
        switch http.statusCode {
        case 404:
            throw SupabaseSyncError.tableNotFound
        case 401, 403:
            throw SupabaseSyncError.rlsRejected
        default:
            throw SupabaseSyncError.server(http.statusCode, bodyString)
        }
    }

    // MARK: - Focus events

    /// GET focus_events del usuario actual, **incluyendo** las filas con
    /// `deleted_at` (tombstones): así un evento borrado en otro dispositivo
    /// también desaparece en este. Pagina hasta agotar para no perder los
    /// eventos más nuevos cuando hay más de 1000 filas.
    static func fetchEvents(accessToken: String, userId: String) async throws -> [RemoteFocusEvent] {
        var all: [RemoteFocusEvent] = []
        var offset = 0
        for _ in 0..<maxPages {
            let pageURL = try url(
                table: "focus_events",
                query: [
                    URLQueryItem(name: "user_id", value: "eq.\(userId)"),
                    URLQueryItem(name: "order", value: "start_time.asc,id.asc"),
                    URLQueryItem(name: "limit", value: String(pageSize)),
                    URLQueryItem(name: "offset", value: String(offset))
                ]
            )
            var req = URLRequest(url: pageURL)
            req.httpMethod = "GET"
            for (k, v) in authHeaders(accessToken: accessToken) {
                req.setValue(v, forHTTPHeaderField: k)
            }

            let (data, http) = try await performRequest(req)
            guard (200..<300).contains(http.statusCode) else {
                try interpretError(http, body: data)
            }
            let rows: [LossyRow<RemoteFocusEvent>]
            do {
                rows = try decoder.decode([LossyRow<RemoteFocusEvent>].self, from: data)
            } catch {
                throw SupabaseSyncError.decoding("\(error)")
            }
            if rows.isEmpty { break }
            all.append(contentsOf: rows.compactMap { $0.value })
            offset += rows.count
        }
        return all
    }

    /// Upsert de un evento. Ver `upsertEvents`.
    static func upsertEvent(_ event: RemoteFocusEvent, accessToken: String) async throws {
        try await upsertEvents([event], accessToken: accessToken)
    }

    /// Upsert en lote (insert o update si existe el id). Requiere `Prefer:
    /// resolution=merge-duplicates` + `on_conflict=id` query param.
    ///
    /// El payload lleva `null` explícito en los campos opcionales vacíos:
    /// con `merge-duplicates` PostgREST solo toca las columnas presentes,
    /// así que omitirlas impedía "borrar" un lugar, una nota o un aviso
    /// (el valor viejo volvía en la siguiente sincronización).
    static func upsertEvents(_ events: [RemoteFocusEvent], accessToken: String) async throws {
        guard !events.isEmpty else { return }
        let upsertURL = try url(
            table: "focus_events",
            query: [URLQueryItem(name: "on_conflict", value: "id")]
        )
        var req = URLRequest(url: upsertURL)
        req.httpMethod = "POST"
        for (k, v) in authHeaders(accessToken: accessToken) {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        req.httpBody = try encoder.encode(events)

        let (data, http) = try await performRequest(req)
        if (200..<300).contains(http.statusCode) { return }

        // Compatibilidad: si el servidor aún no conoce las columnas de la
        // migración 019 (PGRST204 = columna inexistente), reintentamos
        // fila por fila con el formato anterior para no bloquear el sync.
        let bodyText = String(data: data, encoding: .utf8) ?? ""
        if http.statusCode == 400, bodyText.contains("PGRST204") {
            for event in events {
                var retry = req
                retry.httpBody = try legacyEncoder.encode([event])
                let (retryData, retryHTTP) = try await performRequest(retry)
                guard (200..<300).contains(retryHTTP.statusCode) else {
                    try interpretError(retryHTTP, body: retryData)
                }
            }
            return
        }
        try interpretError(http, body: data)
    }

    /// Soft delete: marca `deleted_at = now()`. Usamos PATCH en vez de
    /// DELETE para conservar histórico (útil para futuro undo + sync).
    static func softDeleteEvent(id: UUID, accessToken: String) async throws {
        let url = try url(
            table: "focus_events",
            query: [URLQueryItem(name: "id", value: "eq.\(id.uuidString)")]
        )
        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        for (k, v) in authHeaders(accessToken: accessToken) {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        let body: [String: String] = [
            "deleted_at": ISO8601DateFormatter().string(from: Date())
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, http) = try await performRequest(req)
        guard (200..<300).contains(http.statusCode) else {
            try interpretError(http, body: data)
        }
    }

    // MARK: - Focus tasks

    static func fetchTasks(accessToken: String, userId: String) async throws -> [RemoteFocusTask] {
        let url = try url(
            table: "focus_tasks",
            query: [
                URLQueryItem(name: "user_id", value: "eq.\(userId)"),
                URLQueryItem(name: "deleted_at", value: "is.null"),
                URLQueryItem(name: "order", value: "created_at.desc")
            ]
        )
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        for (k, v) in authHeaders(accessToken: accessToken) {
            req.setValue(v, forHTTPHeaderField: k)
        }

        let (data, http) = try await performRequest(req)
        guard (200..<300).contains(http.statusCode) else {
            try interpretError(http, body: data)
        }
        do {
            return try decoder.decode([RemoteFocusTask].self, from: data)
        } catch {
            throw SupabaseSyncError.decoding("\(error)")
        }
    }

    static func upsertTask(_ task: RemoteFocusTask, accessToken: String) async throws {
        let url = try url(
            table: "focus_tasks",
            query: [URLQueryItem(name: "on_conflict", value: "id")]
        )
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        for (k, v) in authHeaders(accessToken: accessToken) {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        req.httpBody = try encoder.encode([task])

        let (data, http) = try await performRequest(req)
        guard (200..<300).contains(http.statusCode) else {
            try interpretError(http, body: data)
        }
    }

    static func softDeleteTask(id: UUID, accessToken: String) async throws {
        let url = try url(
            table: "focus_tasks",
            query: [URLQueryItem(name: "id", value: "eq.\(id.uuidString)")]
        )
        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        for (k, v) in authHeaders(accessToken: accessToken) {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        let body: [String: String] = [
            "deleted_at": ISO8601DateFormatter().string(from: Date())
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, http) = try await performRequest(req)
        guard (200..<300).contains(http.statusCode) else {
            try interpretError(http, body: data)
        }
    }
}

// MARK: - Remote DTOs

/// Shape exacto del row de `public.focus_events`. Usa snake_case porque el
/// `keyEncodingStrategy = .convertToSnakeCase` se aplica al encoder JSON.
/// Convención: campos opcionales son nullable; los obligatorios coinciden con
/// `NOT NULL` en la migración 018.
struct RemoteFocusEvent: Codable, Hashable {
    let id: UUID
    let userId: UUID
    var title: String
    var notes: String?
    var startTime: Date?
    var endTime: Date?
    var isReminder: Bool
    var inferredDuration: Bool
    var section: String?
    var location: String?
    var source: String
    var externalCalendarId: String?
    var externalEventId: String?
    var url: String?
    var lastSyncedAt: Date?
    var createdAt: Date?
    var updatedAt: Date?
    var deletedAt: Date?
    // Campos que viven en el modelo iOS (`FocusEvent`) y antes se perdían en
    // el round-trip a la nube por no tener columna: detalle bajo el título y
    // avisos previos. Ver migración 019_focus_events_subtitle_reminders.
    var subtitle: String?
    var reminderOffsets: [Int]?
    var reminderNotes: [String]?

    /// Flag de `userInfo` para el encoder de compatibilidad (servidor sin
    /// las columnas de la migración 019).
    static let omitExtendedColumnsKey = CodingUserInfoKey(rawValue: "focus.omitExtendedColumns")!

    enum CodingKeys: String, CodingKey {
        case id, userId, title, notes, startTime, endTime
        case isReminder, inferredDuration, section, location, source
        case externalCalendarId, externalEventId, url, lastSyncedAt
        case createdAt, updatedAt, deletedAt
        case subtitle, reminderOffsets, reminderNotes
    }

    /// Encode manual: los opcionales vacíos viajan como `null` explícito
    /// (el encode sintetizado los omite y el servidor conservaba el valor
    /// viejo). `created_at` / `updated_at` / `deleted_at` los maneja el
    /// servidor y nunca se envían desde aquí.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(userId, forKey: .userId)
        try c.encode(title, forKey: .title)
        try c.encode(notes, forKey: .notes)
        try c.encode(startTime, forKey: .startTime)
        try c.encode(endTime, forKey: .endTime)
        try c.encode(isReminder, forKey: .isReminder)
        try c.encode(inferredDuration, forKey: .inferredDuration)
        try c.encode(section, forKey: .section)
        try c.encode(location, forKey: .location)
        try c.encode(source, forKey: .source)
        try c.encode(externalCalendarId, forKey: .externalCalendarId)
        try c.encode(externalEventId, forKey: .externalEventId)
        try c.encode(url, forKey: .url)
        try c.encode(lastSyncedAt, forKey: .lastSyncedAt)
        let omitExtended = (encoder.userInfo[Self.omitExtendedColumnsKey] as? Bool) == true
        if omitExtended {
            try c.encodeIfPresent(subtitle, forKey: .subtitle)
            try c.encodeIfPresent(reminderOffsets, forKey: .reminderOffsets)
            try c.encodeIfPresent(reminderNotes, forKey: .reminderNotes)
        } else {
            try c.encode(subtitle, forKey: .subtitle)
            try c.encode(reminderOffsets, forKey: .reminderOffsets)
            try c.encode(reminderNotes, forKey: .reminderNotes)
        }
    }

    /// Construye desde `FocusEvent` local más `userId` de sesión.
    init(local event: FocusEvent, userId: UUID) {
        self.id = event.id
        self.userId = userId
        self.title = event.title
        self.notes = event.notes
        self.startTime = event.startTime
        self.endTime = event.endTime
        self.isReminder = event.isReminder == true
        self.inferredDuration = event.inferredDuration == true
        self.section = event.section.rawValue
        self.location = event.location
        self.source = event.effectiveSource.rawValue
        self.externalCalendarId = event.externalCalendarId
        self.externalEventId = event.externalEventId
        self.url = event.url
        self.lastSyncedAt = event.lastSyncedAt
        self.createdAt = nil   // server default
        self.updatedAt = nil   // server-managed via trigger
        self.deletedAt = nil
        self.subtitle = event.subtitle
        self.reminderOffsets = event.reminderOffsets
        self.reminderNotes = event.reminderNotes
    }

    /// Convierte el row remoto a `FocusEvent` local.
    func toLocal() -> FocusEvent? {
        guard let startTime else { return nil }
        let sec: EventSection = EventSection(rawValue: section ?? "") ?? .reunion
        return FocusEvent(
            id: id,
            title: title,
            notes: notes,
            startTime: startTime,
            endTime: endTime,
            section: sec,
            status: .scheduled,
            location: location,
            featured: false,
            linkedTaskIds: [],
            source: EventSource(rawValue: source) ?? .local,
            externalCalendarId: externalCalendarId,
            externalEventId: externalEventId,
            url: url,
            lastSyncedAt: lastSyncedAt,
            isReminder: isReminder ? true : nil,
            inferredDuration: inferredDuration ? true : nil,
            reminderOffsets: reminderOffsets,
            reminderNotes: reminderNotes,
            subtitle: subtitle
        )
    }
}

struct RemoteFocusTask: Codable, Hashable {
    let id: UUID
    let userId: UUID
    var title: String
    var notes: String?
    var category: String?
    var priority: String?
    var isCompleted: Bool
    var doneAt: Date?
    var dueDate: String?      // YYYY-MM-DD (DATE en Postgres)
    var dueTime: String?      // HH:MM:SS (TIME en Postgres)
    var linkedEventId: UUID?
    var subtasks: [RemoteSubtask]?
    var createdAt: Date?
    var updatedAt: Date?
    var deletedAt: Date?

    struct RemoteSubtask: Codable, Hashable {
        let id: UUID
        var title: String
        var isCompleted: Bool
    }

    init(local task: FocusTask, userId: UUID) {
        self.id = task.id
        self.userId = userId
        self.title = task.title
        self.notes = task.notes
        self.category = task.category.rawValue
        self.priority = task.priority.rawValue
        self.isCompleted = task.done
        self.doneAt = task.doneAt
        if let date = task.dueDate {
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd"
            fmt.timeZone = TimeZone(identifier: "UTC")
            self.dueDate = fmt.string(from: date)
        } else {
            self.dueDate = nil
        }
        if let time = task.dueTime {
            let fmt = DateFormatter()
            fmt.dateFormat = "HH:mm:ss"
            fmt.timeZone = TimeZone(identifier: "UTC")
            self.dueTime = fmt.string(from: time)
        } else {
            self.dueTime = nil
        }
        self.linkedEventId = task.linkedEventId
        self.subtasks = task.subtasks.map { sub in
            RemoteSubtask(id: sub.id, title: sub.title, isCompleted: sub.isCompleted)
        }
        self.createdAt = nil
        self.updatedAt = nil
        self.deletedAt = nil
    }

    func toLocal() -> FocusTask {
        let cat = TaskCategory(rawValue: category ?? "") ?? .hoy
        let prio = TaskPriority(rawValue: priority ?? "") ?? .media
        let local = FocusTask(
            id: id,
            title: title,
            notes: notes,
            done: isCompleted,
            doneAt: doneAt,
            priority: prio,
            category: cat,
            dueDate: parseDueDate(),
            dueTime: parseDueTime(),
            subtasks: subtasks?.map { FocusSubtask(id: $0.id, title: $0.title, isCompleted: $0.isCompleted) } ?? [],
            linkedEventId: linkedEventId,
            parentTaskId: nil
        )
        return local
    }

    private func parseDueDate() -> Date? {
        guard let dueDate else { return nil }
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        fmt.timeZone = TimeZone(identifier: "UTC")
        return fmt.date(from: dueDate)
    }

    private func parseDueTime() -> Date? {
        guard let dueTime else { return nil }
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm:ss"
        fmt.timeZone = TimeZone(identifier: "UTC")
        return fmt.date(from: dueTime)
    }
}
