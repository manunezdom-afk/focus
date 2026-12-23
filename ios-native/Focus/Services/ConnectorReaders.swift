import EventKit
import Foundation

/// Lo que se lee en cada app conectada. Todo es lectura: aquí no hay ninguna operación que cree,
/// cambie o borre algo fuera de Focus.
enum ConnectorReaders {

    // MARK: - Todoist

    static let todoistAPI = "https://api.todoist.com/api/v1/"

    static func todoist(token: String, transport: ConnectorTransport, calendar: Calendar = .current) async throws -> [ConnectedItem] {
        struct Page: Decodable {
            struct Task: Decodable {
                struct Due: Decodable { let date: String? }
                let id: String
                let content: String
                let description: String?
                let checked: Bool?
                let due: Due?
            }
            let results: [Task]
            let next_cursor: String?
        }
        var found: [ConnectedItem] = [], cursor: String?
        for _ in 0..<4 {
            var parts = URLComponents(string: todoistAPI + "tasks")!
            parts.queryItems = [URLQueryItem(name: "limit", value: "200")] + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
            let page: Page = try await get(parts.url!, token: token, transport: transport)
            found += page.results.filter { $0.checked != true }.map { task in
                let due = moment(task.due?.date, calendar: calendar)
                return ConnectedItem(id: "todoist-" + task.id, source: .todoist, title: plain(task.content), from: nil,
                                     text: plain(task.description), date: due?.date, hasTime: due?.hasTime ?? false)
            }
            cursor = page.next_cursor
            if cursor == nil { break }
        }
        return found
    }

    static func todoistAccount(token: String, transport: ConnectorTransport) async throws -> String? {
        struct User: Decodable { let email: String?; let full_name: String? }
        let user: User = try await get(URL(string: todoistAPI + "user")!, token: token, transport: transport)
        return user.email ?? user.full_name
    }

    /// «2026-12-24», «2026-12-24T15:00:00» (la hora de donde esté la persona) o «…T18:00:00Z» (una hora fija).
    static func moment(_ text: String?, calendar: Calendar) -> (date: Date, hasTime: Bool)? {
        guard let text, text.count >= 10 else { return nil }
        let numbers = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard numbers.count >= 3 else { return nil }
        var zone = calendar
        if text.hasSuffix("Z") { zone.timeZone = TimeZone(secondsFromGMT: 0)! }
        let timed = numbers.count >= 5
        let parts = DateComponents(year: numbers[0], month: numbers[1], day: numbers[2],
                                   hour: timed ? numbers[3] : 0, minute: timed ? numbers[4] : 0)
        return zone.date(from: parts).map { ($0, timed) }
    }

    // MARK: - Notion

    static let notionAPI = URL(string: "https://mcp.notion.com/mcp")!

    static func searchNotion(_ question: ConnectedQuestion, token: String, transport: ConnectorTransport) async throws -> [ConnectedItem] {
        let words = question.words.isEmpty ? question.text : question.text + " " + question.words.joined(separator: " ")
        let answer = try await callNotion("notion-search", ["query": String(words.prefix(300))], token: token, transport: transport)
        var pages = Array(notionResults(answer).prefix(6))
        // De la que más calza se lee el contenido: con el título solo no se puede contestar.
        if let first = pages.first, let id = first.page,
           let body = try? await callNotion("notion-fetch", ["id": id], token: token, transport: transport) {
            pages[0].item.text = notionBody(body) ?? first.item.text
        }
        return pages.map(\.item)
    }

    static func notionResults(_ text: String) -> [(item: ConnectedItem, page: String?)] {
        guard let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
              let results = object["results"] as? [[String: Any]] else { return [] }
        return results.enumerated().compactMap { index, result in
            func value(_ names: String...) -> String? { names.lazy.compactMap { result[$0] as? String }.first { !$0.isEmpty } }
            guard let title = value("title", "name") else { return nil }
            let edited = value("timestamp", "page_last_edited_at", "last_edited_time")
            let item = ConnectedItem(id: "notion-" + (value("id", "url") ?? String(index)), source: .notion, title: plain(title),
                                     from: value("path"), text: plain(value("highlight", "text", "snippet")),
                                     date: moment(edited, calendar: .current)?.date)
            return (item, value("id", "url"))
        }
    }

    /// La página llega como texto con marcas, a veces dentro de un JSON.
    static func notionBody(_ text: String) -> String? {
        let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
        var body = (object?["text"] as? String) ?? (object == nil ? text : "")
        if let content = body.range(of: #"<content>[\s\S]*?</content>"#, options: .regularExpression) { body = String(body[content]) }
        let clean = plain(body.replacingOccurrences(of: #"<[^>]{1,400}>"#, with: " ", options: .regularExpression))
        return clean.isEmpty ? nil : String(clean.prefix(1_200))
    }

    /// Notion se lee con su servidor para asistentes (MCP): un pedido y una respuesta, sin sesión.
    private static func callNotion(_ tool: String, _ arguments: [String: String], token: String, transport: ConnectorTransport) async throws -> String {
        let version = "2026-07-28"
        var request = URLRequest(url: notionAPI)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        for (name, value) in ["Authorization": "Bearer " + token, "Content-Type": "application/json", "Accept": "application/json, text/event-stream",
                              "MCP-Protocol-Version": version, "Mcp-Method": "tools/call", "Mcp-Name": tool] {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let meta: [String: Any] = ["io.modelcontextprotocol/protocolVersion": version,
                                   "io.modelcontextprotocol/clientInfo": ["name": "Focus", "version": "1.0"],
                                   "io.modelcontextprotocol/clientCapabilities": [String: Any]()]
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": ["name": tool, "arguments": arguments, "_meta": meta]
        ] as [String: Any])
        return try toolText(in: try await read(request, transport: transport))
    }

    /// La respuesta llega entera o como una serie de eventos (`data: {…}`); vale la que trae el resultado.
    static func toolText(in data: Data) throws -> String {
        var candidates = [data]
        if let text = String(data: data, encoding: .utf8), text.contains("data:") {
            candidates += text.split(whereSeparator: \.isNewline).filter { $0.hasPrefix("data:") }.map { Data($0.dropFirst(5).utf8) }
        }
        for candidate in candidates {
            guard let object = try? JSONSerialization.jsonObject(with: candidate) as? [String: Any],
                  let result = object["result"] as? [String: Any], result["isError"] as? Bool != true,
                  let content = result["content"] as? [[String: Any]] else { continue }
            return content.compactMap { $0["text"] as? String }.joined(separator: "\n")
        }
        throw ConnectorError.unavailable
    }

    // MARK: - Gmail

    private static let gmailAPI = "https://gmail.googleapis.com/gmail/v1/users/me/"

    static func gmail(token: String, transport: @escaping ConnectorTransport) async throws -> [ConnectedItem] {
        struct List: Decodable { struct Entry: Decodable { let id: String }; let messages: [Entry]? }
        var parts = URLComponents(string: gmailAPI + "messages")!
        parts.queryItems = [URLQueryItem(name: "q", value: "newer_than:7d -from:me -category:promotions -category:social"),
                            URLQueryItem(name: "labelIds", value: "INBOX"), URLQueryItem(name: "maxResults", value: "25")]
        let list: List = try await get(parts.url!, token: token, transport: transport)
        var found: [ConnectedItem] = []
        // De a cinco: Gmail limita los pedidos simultáneos.
        let ids = (list.messages ?? []).map(\.id)
        for start in stride(from: 0, to: ids.count, by: 5) {
            try await withThrowingTaskGroup(of: ConnectedItem?.self) { group in
                for id in ids[start..<min(start + 5, ids.count)] {
                    group.addTask { try await gmailMessage(id, token: token, transport: transport) }
                }
                for try await item in group { if let item { found.append(item) } }
            }
        }
        return found.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    static func gmailAccount(token: String, transport: ConnectorTransport) async throws -> String? {
        struct Profile: Decodable { let emailAddress: String? }
        let profile: Profile = try await get(URL(string: gmailAPI + "profile")!, token: token, transport: transport)
        return profile.emailAddress
    }

    private static func gmailMessage(_ id: String, token: String, transport: ConnectorTransport) async throws -> ConnectedItem? {
        struct Message: Decodable {
            struct Payload: Decodable { struct Header: Decodable { let name: String; let value: String }; let headers: [Header]? }
            let id: String
            let snippet: String?
            let internalDate: String?
            let payload: Payload?
        }
        var parts = URLComponents(string: gmailAPI + "messages/" + id)!
        parts.queryItems = [URLQueryItem(name: "format", value: "metadata"), URLQueryItem(name: "metadataHeaders", value: "Subject"),
                            URLQueryItem(name: "metadataHeaders", value: "From")]
        let message: Message = try await get(parts.url!, token: token, transport: transport)
        func header(_ name: String) -> String? { message.payload?.headers?.first { $0.name.lowercased() == name }?.value }
        let title = plain(header("subject")), text = plain(message.snippet)
        guard !carriesCode(title + " " + text) else { return nil }
        let sender = header("from")?.components(separatedBy: "<").first?.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        let arrived = message.internalDate.flatMap(Double.init).map { Date(timeIntervalSince1970: $0 / 1_000) }
        return ConnectedItem(id: "gmail-" + message.id, source: .gmail, title: title.isEmpty ? "Sin asunto" : title,
                             from: sender?.isEmpty == false ? sender : header("from"), text: text, date: arrived, hasTime: arrived != nil)
    }

    /// Un código para entrar a una cuenta no le sirve de nada al asistente y es justo lo que no debe salir del iPhone.
    static func carriesCode(_ text: String) -> Bool {
        let said = ConnectedQuestion.normalized(text)
        return said.range(of: #"\b(?:codigo|clave|contrasena|password|passcode|otp|2fa|pin|verification|security code|one.time|token de acceso)\b"#, options: .regularExpression) != nil
    }

    // MARK: - Común

    static func get<T: Decodable>(_ url: URL, token: String, transport: ConnectorTransport) async throws -> T {
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await read(request, transport: transport)
        guard let value = try? JSONDecoder().decode(T.self, from: data) else { throw ConnectorError.unavailable }
        return value
    }

    private static func read(_ request: URLRequest, transport: ConnectorTransport) async throws -> Data {
        let (data, http) = try await ConnectorOAuth.reach { try await transport(request) }
        switch http.statusCode {
        case 200: return data
        case 401: throw ConnectorError.expired
        default: throw ConnectorError.unavailable
        }
    }

    /// Texto corrido, sin saltos ni los códigos de HTML que traen los correos.
    static func plain(_ text: String?) -> String {
        decoded(text ?? "").split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }

    static func decoded(_ text: String) -> String {
        var value = text
        for (code, sign) in [("&#39;", "'"), ("&quot;", "\""), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&amp;", "&")] {
            value = value.replacingOccurrences(of: code, with: sign)
        }
        return value
    }
}

/// Los recordatorios del iPhone (EventKit). Apple solo ofrece el permiso completo; Focus únicamente lee.
@MainActor
final class SystemRemindersService {
    static let shared = SystemRemindersService()
    private let store = EKEventStore()

    var isAuthorized: Bool { EKEventStore.authorizationStatus(for: .reminder) == .fullAccess }

    func requestAccess() async -> Bool {
        if isAuthorized { return true }
        do { return try await store.requestFullAccessToReminders() } catch {
            debugLog("[Reminders] requestFullAccessToReminders falló: \(error)")
            return false
        }
    }

    func pending(calendar: Calendar = .current) async throws -> [ConnectedItem] {
        guard isAuthorized else { throw ConnectorError.denied }
        // Con el permiso recién dado, sin esto la primera lectura llega vacía.
        store.refreshSourcesIfNecessary()
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        return await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: (reminders ?? []).compactMap { Self.item($0, calendar: calendar) })
            }
        }
    }

    nonisolated static func item(_ reminder: EKReminder, calendar: Calendar) -> ConnectedItem? {
        let title = ConnectorReaders.plain(reminder.title)
        guard !title.isEmpty else { return nil }
        var due = reminder.dueDateComponents
        due?.calendar = calendar
        let notes = ConnectorReaders.plain(reminder.notes)
        return ConnectedItem(id: "reminders-" + reminder.calendarItemIdentifier, source: .reminders, title: title,
                             from: reminder.calendar?.title, text: notes.isEmpty ? nil : notes,
                             date: due.flatMap { calendar.date(from: $0) }, hasTime: due?.hour != nil)
    }
}
