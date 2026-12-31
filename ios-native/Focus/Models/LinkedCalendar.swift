import Foundation

/// Un calendario que la persona agregó con su enlace: el de la universidad, el de los turnos, uno de Google u Outlook.
/// El enlace es secreto y vive en el Llavero (`LinkedCalendars`): aquí queda solo lo que se muestra.
struct LinkedCalendar: Codable, Identifiable, Equatable {
    /// De dónde viene, por su dirección.
    enum Kind: String, Codable, CaseIterable {
        case canvas, moodle, blackboard, google, outlook, other

        init(from decoder: Decoder) throws { self = Kind(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other }

        /// `nil`: se llama como diga el calendario.
        var name: String? {
            switch self {
            case .canvas: return "Canvas"
            case .moodle: return "Moodle"
            case .blackboard: return "Blackboard"
            case .google, .outlook, .other: return nil
            }
        }

        /// Trae pruebas y entregas.
        var isSchool: Bool { self == .canvas || self == .moodle || self == .blackboard }
    }

    let id: UUID
    var name: String
    let kind: Kind
    /// «canvas.example.edu»: para reconocerlo sin mostrar el enlace.
    let host: String
    var colorHex: String
    let addedAt: Date
    var lastRead: Date?
    /// Cuánto trae por venir.
    var count = 0
    /// `true`: Focus no avisa lo que trae.
    var isSilent: Bool?
    /// Lo que el servicio dijo de su última versión: con eso, si no cambió, no se baja de nuevo.
    var tag: String?
    var modified: String?

    /// Los colores se reparten en orden: dos calendarios no quedan iguales.
    static let colors = ["E07A5F", "3D9A8B", "B56BD6", "D99A2B", "4C8BF5", "D65C8D"]
}

/// La dirección de un calendario, sacada de lo que la persona pegó.
struct CalendarAddress: Equatable {
    let url: URL
    let kind: LinkedCalendar.Kind
    var host: String { url.host ?? "" }

    /// Lo que se pegó en el campo: cualquier dirección vale, y si no es un calendario se sabe al leerla.
    init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "<>\"'«»“”.,;")))
        // Un correo o una nota lo parten en dos renglones.
        text = text.components(separatedBy: .whitespacesAndNewlines).joined()
        // «canvas.example.edu/feeds/…», copiado sin el principio.
        if text.range(of: #"^[a-z0-9.-]+\.[a-z]{2,}/\S+$"#, options: [.regularExpression, .caseInsensitive]) != nil { text = "https://" + text }
        guard let match = text.range(of: #"^(?:webcals?|https?|feed)://"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        // Todas van por la conexión segura: el enlace es la única llave.
        let rest = String(text[match.upperBound...])
        guard var parts = URLComponents(string: "https://" + rest) ?? rest.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap({ URLComponents(string: "https://" + $0) }),
              let host = parts.host?.lowercased(), host.contains(".") else { return nil }
        parts.host = host
        parts.fragment = nil
        kind = Self.kind(host: host, path: parts.path.lowercased())
        // El que Outlook da para verlo en una página: el del calendario es el mismo, con otra terminación.
        if kind == .outlook, parts.path.hasSuffix("/calendar.html") { parts.path = String(parts.path.dropLast(4)) + "ics" }
        // Moodle pregunta qué días: con «Esta semana», lo que viene después no llegaría nunca.
        if kind == .moodle, let span = parts.queryItems?.firstIndex(where: { $0.name == "preset_time" && $0.value != "custom" }) { parts.queryItems?[span].value = "recentupcoming" }
        guard let url = parts.url else { return nil }
        self.url = url
    }

    private static func kind(host: String, path: String) -> LinkedCalendar.Kind {
        if path.contains("/feeds/calendars/") { return .canvas }
        if path.contains("/calendar/export_execute.php") { return .moodle }
        if path.contains("/webapps/calendar/") || path.contains("/calendarfeed/") { return .blackboard }
        if host == "calendar.google.com" || host == "www.google.com" && path.hasPrefix("/calendar/") { return .google }
        if host.hasPrefix("outlook.") && path.contains("/calendar/") { return .outlook }
        return .other
    }

    /// La que viene en un mensaje. Solo si no hay duda de que es un calendario: un enlace cualquiera es para conversarlo.
    static func found(in message: String) -> CalendarAddress? {
        guard let range = message.range(of: #"(?:webcals?|https?)://\S+"#, options: [.regularExpression, .caseInsensitive]),
              let address = CalendarAddress(String(message[range])) else { return nil }
        let raw = message[range].lowercased(), path = address.url.path.lowercased()
        return raw.hasPrefix("webcal") || path.hasSuffix(".ics") || path.contains("/calendar/export_execute.php") ? address : nil
    }

    /// El mensaje sin la dirección, que abre el calendario a quien la tenga: «Mi calendario: (enlace de canvas.example.edu)».
    func hidden(in message: String) -> String {
        guard let range = message.range(of: #"(?:webcals?|https?)://\S+"#, options: [.regularExpression, .caseInsensitive]) else { return message }
        return message.replacingCharacters(in: range, with: "(enlace de \(host))")
    }

    /// Se ve en el navegador, pero no es el calendario: qué pedir en su lugar.
    var isPage: Bool { kind == .google && !url.path.lowercased().hasSuffix(".ics") }
}

// MARK: - A la agenda

extension LinkedCalendar {
    /// Lo que trajo, listo para la agenda.
    struct Shelf: Codable, Equatable {
        var events: [FocusEvent] = []
        /// Lo que dura todo el día.
        var wholeDays: [FocusEvent] = []
        /// Cómo se ve lo mismo si también está en el calendario del iPhone: ahí no se repite.
        var twins: Set<String> = []
    }

    static func twin(_ title: String, _ start: Date) -> String { "\(title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(Int(start.timeIntervalSince1970 / 60))" }

    /// Las entregas de todo el semestre caben; de lo que se repite cada semana, bastan dos meses.
    static func window(now: Date, calendar: Calendar) -> (from: Date, to: Date, series: Date) {
        let today = calendar.startOfDay(for: now)
        func day(_ count: Int) -> Date { calendar.date(byAdding: .day, value: count, to: today) ?? today }
        return (day(-1), day(200), day(60))
    }
    static let maximumEvents = 500

    /// `owner`: la cuenta de Focus. Algo que se cambia aquí conserva su id, y en la nube no puede repetirse entre dos cuentas.
    func shelf(_ page: ICalendar.Page, owner: String, now: Date, calendar: Calendar = .current) -> Shelf {
        let limit = Self.window(now: now, calendar: calendar).series
        var shelf = Shelf()
        for entry in page.entries where shelf.events.count + shelf.wholeDays.count < Self.maximumEvents {
            // «uid|hora» es una de las veces de algo que se repite.
            if entry.key.contains("|"), entry.start >= limit { continue }
            shelf.twins.insert(Self.twin(entry.title, entry.day ?? entry.start))
            let event = event(entry, owner: owner, calendar: calendar)
            if entry.isAllDay { shelf.wholeDays.append(event) } else { shelf.events.append(event) }
        }
        return shelf
    }

    private func event(_ entry: ICalendar.Entry, owner: String, calendar: Calendar) -> FocusEvent {
        let read = SchoolTitle(entry.title, category: entry.category, kind: kind)
        // Un control tiene una hora, y una entrega vence: ninguno de los dos es un rato ocupado.
        let isTest = kind.isSchool && StudyPlan.isExam(read.title, isStudy: true), isDue = kind.isSchool && !entry.isAllDay && entry.end == nil
        var event = FocusEvent(
            id: SystemCalendarService.stableUUID("\(owner)|ics|\(id)|\(entry.key)"),
            title: isDue && !isTest ? read.toHandIn : read.title, notes: GoogleCalendarReader.notes(entry.notes),
            startTime: entry.start, endTime: entry.end, section: kind.isSchool ? .estudio : .personal, status: .scheduled,
            location: entry.place, source: .ics, externalCalendarId: "\(id.uuidString)|\(name)", externalEventId: "ics|\(id.uuidString)|\(entry.key)", url: entry.url
        )
        event.subtitle = read.course
        event.externalCalendarColorHex = colorHex
        if entry.end == nil { event.inferredDuration = true }
        if isDue, !isTest { event.isReminder = true }
        return alerting(event, isAllDay: entry.isAllDay, calendar: calendar)
    }

    /// Con sus avisos. Una prueba y una entrega tienen los suyos; lo demás, los de cualquier actividad.
    func alerting(_ event: FocusEvent, isAllDay: Bool = false, calendar: Calendar = .current) -> FocusEvent {
        var event = event
        let isTest = kind.isSchool && event.isReminder != true && StudyPlan.isExam(event.title, isStudy: true)
        event.reminderOffsets = isSilent == true ? [] : !isAllDay && (event.isDelivery || isTest) ? Self.leads(to: event.startTime, isTest: isTest, calendar: calendar) : nil
        return event
    }

    /// Cuándo recordar algo que vence: el día antes por la tarde y, el mismo día, con tiempo para terminarlo. Diez minutos antes ya no sirve.
    static func leads(to due: Date, isTest: Bool, calendar: Calendar = .current) -> [Int] {
        let day = calendar.startOfDay(for: due), before = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        func lead(_ hour: Int, on day: Date) -> Int? {
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day).map { Int(due.timeIntervalSince($0) / 60) }
        }
        // Una prueba no se termina: una hora antes es para salir o conectarse.
        let same = isTest ? 60 : calendar.component(.hour, from: due) >= 21 ? lead(18, on: day) : calendar.component(.hour, from: due) >= 12 ? lead(9, on: day) : nil
        return [lead(18, on: before), same].compactMap { $0 }.filter { $0 > 0 }
    }
}

/// Cómo se llama lo que viene de la universidad: «Ensayo 2 [HIS101-1]» es «Ensayo 2», de HIS101-1.
struct SchoolTitle: Equatable {
    var title: String
    var course: String?

    init(_ text: String, category: String?, kind: LinkedCalendar.Kind) {
        (title, course) = (text, nil)
        guard kind.isSchool else { return }
        if kind == .canvas, text.hasSuffix("]"), let open = text.lastIndex(of: "["), open > text.startIndex {
            let name = text[..<open].trimmingCharacters(in: .whitespaces), inside = text[text.index(after: open)...].dropLast().trimmingCharacters(in: .whitespaces)
            if !name.isEmpty, !inside.isEmpty { (title, course) = (name, inside) }
        }
        if course == nil, let category, AboutMe.fold(category) != AboutMe.fold(title) { course = category }
        // Moodle lo cuenta con una frase: «Tarea 4 está en fecha de entrega», «Vencimiento de Tarea 4».
        for pattern in [#"^(?:vencimiento|entrega) de (.+)$"#, #"^(.+?) (?:está en fecha de entrega|debe entregarse|vence|is due|due)$"#] {
            guard let found = title.firstMatch(pattern) else { continue }
            title = found
            break
        }
    }

    /// «Entregar Ensayo 2». Si ya lo dice, queda igual.
    var toHandIn: String {
        AboutMe.fold(title).range(of: #"^(?:entreg|vence|venc|cierr|abr|subir|enviar|se (?:cierra|abre))|\b(?:cierra|abre|closes|opens)$"#, options: .regularExpression) != nil ? title : "Entregar \(title)"
    }
}

private extension String {
    func firstMatch(_ pattern: String) -> String? {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let found = expression.firstMatch(in: self, range: NSRange(startIndex..., in: self)), let range = Range(found.range(at: 1), in: self) else { return nil }
        return String(self[range])
    }
}
