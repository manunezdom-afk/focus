import Foundation

/// Google Calendar, leído directo: para quien lo usa y no tiene esa cuenta en el calendario del
/// iPhone. Igual que las demás conexiones, solo lee.
enum GoogleCalendarReader {
    struct Agenda {
        /// El correo de la cuenta: es el nombre del calendario principal.
        var account: String?
        var events: [FocusEvent]
        /// Calendarios que esta vez no contestaron: de esos vale lo último que se leyó.
        var missing: Set<String> = []
    }

    static let api = "https://www.googleapis.com/calendar/v3/"
    static let eventsScope = "https://www.googleapis.com/auth/calendar.events.readonly"
    static let listScope = "https://www.googleapis.com/auth/calendar.calendarlist.readonly"

    struct Source: Equatable {
        let id: String
        var color: String?
        var isMain = false
    }

    // MARK: - Qué calendarios

    private static let maximumCalendars = 12

    /// El principal y los que la persona tiene a la vista en Google. `onlyMain`: no dejó ver la lista.
    static func sources(token: String, onlyMain: Bool, transport: ConnectorTransport) async throws -> [Source] {
        guard !onlyMain else { return [Source(id: "primary", isMain: true)] }
        struct List: Decodable {
            struct Entry: Decodable { let id: String?; let backgroundColor: String?; let primary: Bool?; let selected: Bool?; let deleted: Bool? }
            let items: [Entry]?
        }
        var parts = URLComponents(string: api + "users/me/calendarList")!
        parts.queryItems = [URLQueryItem(name: "minAccessRole", value: "reader"), URLQueryItem(name: "maxResults", value: "250"),
                            URLQueryItem(name: "fields", value: "items(id,backgroundColor,primary,selected,deleted)")]
        let list: List = try await ConnectorReaders.get(parts.url!, token: token, transport: transport)
        let shown = (list.items ?? []).compactMap { entry -> Source? in
            guard let id = entry.id, entry.deleted != true, entry.primary == true || entry.selected == true,
                  // Feriados, cumpleaños de contactos y el clima: los pone Google, no la persona.
                  !id.hasSuffix("@group.v.calendar.google.com") else { return nil }
            return Source(id: id, color: entry.backgroundColor.flatMap(hex), isMain: entry.primary == true)
        }
        let sorted = shown.filter(\.isMain) + shown.filter { !$0.isMain }
        return sorted.isEmpty ? [Source(id: "primary", isMain: true)] : Array(sorted.prefix(maximumCalendars))
    }

    private static func hex(_ color: String) -> String? {
        let digits = color.drop { $0 == "#" }.uppercased()
        return digits.count == 6 && digits.allSatisfy(\.isHexDigit) ? digits : nil
    }

    // MARK: - Lo que viene

    /// `owner`: la cuenta de Focus. Un evento que se cambia en Focus conserva su id, y en la nube ese id
    /// no puede repetirse entre dos cuentas.
    static func agenda(from: Date, to: Date, owner: String, token: String, onlyMain: Bool = false,
                       transport: @escaping ConnectorTransport) async throws -> Agenda {
        let calendars = try await sources(token: token, onlyMain: onlyMain, transport: transport)
        let answers = try await each(calendars) { source in
            try await entries(in: source, from: from, to: to, size: 250, pages: 4, fields: agendaFields, token: token, transport: transport)
        }
        var result = Agenda(account: calendars.first { $0.isMain && $0.id.contains("@") }?.id, events: [])
        var seen = Set<String>()
        for (source, answer) in zip(calendars, answers) {
            guard let answer else { result.missing.insert(source.id); continue }
            // La misma reunión puede estar en dos calendarios: se muestra una sola vez.
            result.events += answer.compactMap { event($0, in: source, owner: owner) }.filter { seen.insert($0.calendarDuplicateKey).inserted }
        }
        result.events.sort { ($0.startTime, $0.title) < ($1.startTime, $1.title) }
        return result
    }

    private static let agendaFields = "nextPageToken,items(id,status,summary,description,location,start,end,hangoutLink,conferenceData/entryPoints(entryPointType,uri),attendees(self,responseStatus),eventType)"

    private static func event(_ entry: Entry, in source: Source, owner: String) -> FocusEvent? {
        // Lo que dura todo el día taparía la agenda entera, igual que con el calendario del iPhone.
        guard entry.counts, let id = entry.id, let start = entry.start?.moment(), start.hasTime else { return nil }
        let title = ConnectorReaders.plain(entry.summary)
        guard !title.isEmpty else { return nil }
        let occurrence = "google|\(source.id)|\(id)", place = ConnectorReaders.plain(entry.location)
        let end = entry.end?.moment()?.date
        var event = FocusEvent(
            id: SystemCalendarService.stableUUID(owner + "|" + occurrence), title: title, notes: notes(entry.description),
            startTime: start.date, endTime: end.flatMap { $0 > start.date ? $0 : nil }, section: entry.attendees?.isEmpty == false ? .reunion : .personal,
            status: .scheduled, location: place.isEmpty ? nil : place, source: .google, externalCalendarId: source.id, externalEventId: occurrence,
            url: entry.hangoutLink ?? entry.conferenceData?.entryPoints?.first { $0.entryPointType == "video" }?.uri
        )
        event.externalCalendarColorHex = source.color
        return event
    }

    /// Google guarda las notas como una página web: aquí quedan como texto, con sus saltos y sus enlaces.
    static func notes(_ html: String?) -> String? {
        var text = html ?? ""
        for (pattern, sign) in [(#"(?i)<a\b[^>]*href="([^"]+)"[^>]*>\1</a>"#, "$1"), (#"(?i)<a\b[^>]*href="([^"]+)"[^>]*>(.*?)</a>"#, "$2 $1"),
                                (#"(?i)<br\s*/?>|</(?:p|li|div|h\d|tr)>"#, "\n"), (#"<[^>]{1,400}>"#, "")] {
            text = text.replacingOccurrences(of: pattern, with: sign, options: .regularExpression)
        }
        text = ConnectorReaders.decoded(text).replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : String(text.prefix(4_000))
    }

    // MARK: - Lo que ya pasó

    /// Un año por pedido y por calendario, varios a la vez. El título, el lugar y la fecha: nada más.
    static func past(since: Date, until: Date, token: String, onlyMain: Bool = false, calendar: Calendar = .current,
                     transport: @escaping ConnectorTransport) async throws -> [PastEvent] {
        let calendars = try await sources(token: token, onlyMain: onlyMain, transport: transport)
        var spans: [(source: Source, from: Date, to: Date)] = [], end = until
        while end > since {
            let start = max(since, calendar.date(byAdding: .year, value: -1, to: end) ?? since)
            spans += calendars.map { ($0, start, end) }
            end = start
        }
        let fields = "nextPageToken,items(id,status,summary,location,start,attendees(self,responseStatus),eventType)"
        let answers = try await each(spans.map { Span(source: $0.source, from: $0.from, to: $0.to) }) { span in
            try await entries(in: span.source, from: span.from, to: span.to, size: 2_500, pages: 4, fields: fields, token: token, transport: transport)
        }
        // Con un año sin leer, «no hay nada» podría no ser cierto.
        guard !answers.contains(where: { $0 == nil }) else { throw ConnectorError.unavailable }
        var seen = Set<String>()
        return answers.flatMap { $0 ?? [] }.compactMap { entry in
            let title = ConnectorReaders.plain(entry.summary)
            guard entry.counts, !title.isEmpty, let start = entry.start?.moment(calendar: calendar), start.date < until,
                  // Lo que cruza el fin de un año llega en los dos pedidos.
                  seen.insert("\(title)|\(start.date.timeIntervalSince1970)").inserted else { return nil }
            return PastEvent(title: title, detail: entry.location, start: start.date, hasTime: start.hasTime, source: .google)
        }
    }

    private struct Span { let source: Source; let from: Date; let to: Date; var isMain: Bool { source.isMain } }

    // MARK: - Pedidos

    struct Entry: Decodable {
        struct Moment: Decodable {
            let date: String?
            let dateTime: String?

            func moment(calendar: Calendar = .current) -> (date: Date, hasTime: Bool)? {
                if let dateTime { return ISO8601DateFormatter().date(from: dateTime).map { ($0, true) } }
                return ConnectorReaders.moment(date, calendar: calendar).map { ($0.date, false) }
            }
        }
        struct Guest: Decodable {
            let me: Bool?
            let responseStatus: String?
            enum CodingKeys: String, CodingKey { case me = "self", responseStatus }
        }
        struct Conference: Decodable {
            struct Entrance: Decodable { let entryPointType: String?; let uri: String? }
            let entryPoints: [Entrance]?
        }
        let id: String?
        let status: String?
        let summary: String?
        let description: String?
        let location: String?
        let start: Moment?
        let end: Moment?
        let hangoutLink: String?
        let conferenceData: Conference?
        let attendees: [Guest]?
        let eventType: String?

        /// Fuera lo cancelado, lo que la persona rechazó, y dónde trabaja ese día, que no es un evento.
        var counts: Bool {
            status != "cancelled" && !["workingLocation", "birthday"].contains(eventType ?? "")
                && !(attendees?.contains { $0.me == true && $0.responseStatus == "declined" } ?? false)
        }
    }

    private static func entries(in source: Source, from: Date, to: Date, size: Int, pages: Int, fields: String, token: String,
                                transport: ConnectorTransport) async throws -> [Entry] {
        struct Page: Decodable { let items: [Entry]?; let nextPageToken: String? }
        // «primary» y los correos van en la dirección: la arroba y el numeral se codifican.
        let id = source.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._"))) ?? "primary"
        let stamp = ISO8601DateFormatter()
        var found: [Entry] = [], next: String?
        for _ in 0..<pages {
            var parts = URLComponents(string: api + "calendars/\(id)/events")!
            parts.queryItems = [
                ("singleEvents", "true"), ("orderBy", "startTime"), ("timeMin", stamp.string(from: from)), ("timeMax", stamp.string(from: to)),
                // Con muchos invitados llega solo la persona: basta para saber si la rechazó.
                ("maxAttendees", "1"), ("maxResults", String(size)), ("fields", fields), ("pageToken", next)
            ].compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
            let page: Page = try await ConnectorReaders.get(parts.url!, token: token, transport: transport)
            found += page.items ?? []
            next = page.nextPageToken
            if next == nil { break }
        }
        return found
    }

    /// De a seis a la vez, y en el mismo orden. `nil`: ese no contestó. Si falla el calendario principal,
    /// se corta internet o venció el permiso, falla todo.
    private static func each<Item, Value>(_ items: [Item], _ work: @escaping (Item) async throws -> Value) async throws -> [Value?] {
        var results = [Value?](repeating: nil, count: items.count)
        for start in stride(from: 0, to: items.count, by: 6) {
            try await withThrowingTaskGroup(of: (Int, Value?).self) { group in
                for index in start..<min(start + 6, items.count) {
                    let item = items[index], isMain = (item as? Source)?.isMain ?? (item as? Span)?.isMain ?? false
                    group.addTask {
                        do { return (index, try await work(item)) } catch ConnectorError.unavailable where !isMain { return (index, nil) }
                    }
                }
                for try await (index, value) in group { results[index] = value }
            }
        }
        return results
    }
}
