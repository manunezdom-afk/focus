import SwiftUI
import Foundation

enum EventSection: String, Codable, CaseIterable, Hashable, Identifiable {
    case foco
    case reunion
    case personal
    case estudio
    case descanso
    case entrenamiento
    case reminder

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .foco: return "Foco"
        case .reunion: return "Reunión"
        case .personal: return "Personal"
        case .estudio: return "Estudio"
        case .descanso: return "Descanso"
        case .entrenamiento: return "Entrenamiento"
        case .reminder: return "Recordatorio"
        }
    }

    var color: Color {
        switch self {
        case .foco: return Theme.Colors.sectionFoco
        case .reunion: return Theme.Colors.sectionReunion
        case .personal: return Theme.Colors.sectionPersonal
        case .estudio: return Theme.Colors.sectionEstudio
        case .descanso: return Theme.Colors.sectionDescanso
        case .entrenamiento: return Theme.Colors.sectionEntrenamiento
        case .reminder: return Theme.Colors.sectionReminder
        }
    }

    var symbol: String {
        switch self {
        case .foco: return "scope"
        case .reunion: return "person.2.fill"
        case .personal: return "person.fill"
        case .estudio: return "book.fill"
        case .descanso: return "cup.and.saucer.fill"
        case .entrenamiento: return "figure.run"
        case .reminder: return "bell.fill"
        }
    }
}

enum EventStatus: String, Codable, Hashable {
    case scheduled
    case inProgress
    case done
    case cancelled
}

/// De dónde viene un evento. `local` = creado en Focus; `nil` se trata igual.
enum EventSource: String, Codable, Hashable {
    case local
    case google
    case apple
    /// De un calendario que la persona agregó con su enlace (`LinkedCalendars`).
    case ics
}

struct FocusEvent: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var notes: String?
    var startTime: Date
    var endTime: Date?
    var section: EventSection
    var status: EventStatus
    var location: String?
    var featured: Bool
    var linkedTaskIds: [UUID]

    // MARK: - Fields preparados para C5/C6 (integraciones externas)
    // Son **opcionales** a propósito: el `init(from decoder:)` sintetizado por
    // Swift usa `decodeIfPresent` para Optionals, así que el JSON guardado
    // antes de esta versión (sin estos keys) sigue decodificando sin error.
    /// Origen del evento. `nil` → tratar como `.local` (ver `effectiveSource`).
    var source: EventSource?
    /// ID del calendario externo (ej. el calendarId de Google).
    var externalCalendarId: String?
    /// ID del evento en el sistema externo (para detectar duplicados al sync).
    var externalEventId: String?
    /// EventKit calendar color, local read metadata only. Old snapshots decode nil.
    var externalCalendarColorHex: String? = nil
    /// URL asociada (ej. link de Meet/Zoom). Distinto de `location`.
    var url: String?
    /// Última vez que sincronizamos contra el servicio externo.
    var lastSyncedAt: Date?
    /// Si es `true`, el evento se muestra como punto en el tiempo (solo hora
    /// de inicio, sin rango). El usuario lo creó con "acuérdame"/"recuérdame"
    /// y conceptualmente es un recordatorio, no un bloque con duración.
    var isReminder: Bool?
    /// `true` cuando Nova creó el evento sin que el usuario haya dado hora
    /// fin explícita (no dijo "de X a Y", "hasta Y", "por N horas"). La UI
    /// muestra solo la hora puntual aunque internamente el evento tenga
    /// duración mínima para mantener orden en el timeline.
    var inferredDuration: Bool?
    /// Minutos antes del `startTime` en los que el usuario quiere ser
    /// notificado (ej. "acuérdame 5 minutos antes" → `[5]`). Si está vacío
    /// o nil y `isReminder == true`, se notifica al `startTime`. Permite
    /// múltiples avisos en el futuro (ej. `[60, 10]`) sin romper API.
    var reminderOffsets: [Int]?
    /// Texto custom POR cada offset — array paralelo a `reminderOffsets`.
    /// `reminderNotes[i]` es la acción concreta que el usuario quiere que
    /// le recuerden (ej. "Echar las zapatillas a la mochila") para el
    /// offset `reminderOffsets[i]`. Si es `nil`, "" o el array es más
    /// corto que offsets, la notificación usa el título del evento como
    /// texto genérico ("Recordatorio: Partido"). Permite el caso del user:
    /// "tengo partido tipo 3 acuérdame 20 min antes de echar las zapatillas
    /// a la mochila" → offset=20, note="Echar las zapatillas a la mochila"
    /// anclado al evento "Partido" 15:00.
    var reminderNotes: [String]?
    /// Subtítulo / contexto semántico del evento. Separación opcional
    /// "X de Y" → title=X, subtitle=Y. Usado para representaciones más
    /// legibles cuando el usuario menciona contexto al final:
    /// - "reunión a las 8 de mindfulness" → title=Reunión, subtitle=Mindfulness
    /// - "clase de teorías" → title=Clase, subtitle=Teorías
    /// - "prueba de historia" → title=Prueba, subtitle=Historia
    /// - "cumpleaños de Urrutia" → title=Cumpleaños, subtitle=Urrutia
    ///
    /// Optional para back-compat con eventos persistidos antes (el JSON
    /// decoder usa decodeIfPresent para Optionals). Nil cuando el evento
    /// es simple ("dentista hoy a las 4" → solo title, sin subtitle).
    var subtitle: String?
    /// Suena como alarma, aunque el iPhone esté en silencio («despiértame a las
    /// 9»). Vive en el iPhone donde se pidió: la nube no la guarda.
    var alarm: Bool? = nil
    /// La regla que la puso, si se repite. También vive solo en el iPhone.
    var seriesID: UUID? = nil
    /// Una invitación del calendario del iPhone que falta responder. Se lee cada vez: no se guarda.
    var awaitsReply: Bool? = nil
    /// Lo que Focus le agrega a sus avisos: «Con Ana: devolverle el libro». Lo pone la agenda al armarlos: no se guarda ni sale del iPhone.
    var extra: String? = nil
    /// Lo mismo, y solo sirve antes de llegar: «Lleva toalla y lentes».
    var toTake: String? = nil

    /// Minutos antes del inicio en que avisa: los elegidos para esta actividad
    /// (una lista vacía es «sin aviso») o, si nadie eligió, los de siempre.
    func alertOffsets(standard: [Int]) -> [Int] {
        let own = Set((reminderOffsets ?? []).filter { $0 >= 0 })
        if !own.isEmpty { return own.sorted(by: >) }
        if isReminder == true || alarm == true { return [0] }
        return reminderOffsets == nil ? standard : []
    }

    /// «10 minutos», «1 hora», «1 día».
    static func leadLabel(_ minutes: Int) -> String {
        func count(_ value: Int, _ unit: String) -> String { "\(value) \(unit)\(value == 1 ? "" : "s")" }
        if minutes >= 1440, minutes % 1440 == 0 { return count(minutes / 1440, "día") }
        if minutes >= 60, minutes % 60 == 0 { return count(minutes / 60, "hora") }
        if minutes > 60 { return "\(minutes / 60) h \(minutes % 60) min" }
        return count(minutes, "minuto")
    }

    /// Los avisos elegidos para esta actividad, en una línea. `nil` si avisa
    /// como siempre: no hace falta repetirlo en cada tarjeta.
    var alertLabel: String? {
        let own = Set((reminderOffsets ?? []).filter { $0 >= 0 }).sorted(by: >)
        // Los de lo que llegó con un enlace los puso Focus: se ven al abrirlo (`dueAlertLabel`).
        guard effectiveSource != .ics else { return nil }
        let text = own.map { $0 == 0 ? "a la hora" : Self.leadLabel($0) + " antes" }.joined(separator: " y ")
        if alarm == true {
            // Un iPhone que no puede poner alarmas no muestra una que no va a sonar.
            if AlarmService.exists { return own.isEmpty || own == [0] ? "Alarma" : "Alarma " + text }
            if own.isEmpty { return "A la hora" }
        }
        if own.isEmpty { return reminderOffsets != nil && isReminder != true && effectiveSource == .local ? "Sin aviso" : nil }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// «El día antes a las 18:00 y 1 hora antes»: los avisos de una prueba o una entrega que llegó con un enlace.
    func dueAlertLabel(calendar: Calendar = .current) -> String? {
        let own = Set((reminderOffsets ?? []).filter { $0 >= 0 }).sorted(by: >)
        guard effectiveSource == .ics, !own.isEmpty else { return nil }
        let text = own.map { lead -> String in
            let moment = startTime.addingTimeInterval(TimeInterval(-lead * 60)), days = calendar.days(from: moment, to: startTime)
            if days == 0, lead < 180 { return Self.leadLabel(lead) + " antes" }
            let hour = "a las \(moment.formatted(date: .omitted, time: .shortened))"
            return days == 0 ? "ese día \(hour)" : days == 1 ? "el día antes \(hour)" : Self.leadLabel(lead) + " antes"
        }.joined(separator: " y ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    var alertSymbol: String {
        alarm == true ? (AlarmService.exists ? "alarm" : "bell") : reminderOffsets?.isEmpty == true ? "bell.slash" : "bell"
    }

    /// Origen efectivo del evento. Si `source` es nil (data legacy) lo
    /// tratamos como `.local`.
    var effectiveSource: EventSource { source ?? .local }

    /// De dónde viene, si no es de Focus. Allá sigue igual aunque aquí se cambie o se elimine.
    var outsideName: String? {
        switch effectiveSource {
        case .local: return nil
        case .google: return "Google Calendar"
        case .apple: return "el Calendario del iPhone"
        // «id|Canvas»: el nombre que tiene ese calendario.
        case .ics: return externalCalendarId?.split(separator: "|", maxSplits: 1).dropFirst().first.map(String.init) ?? "tu calendario"
        }
    }

    var accentColor: Color { effectiveSource == .local ? section.color : externalCalendarColorHex.flatMap(Self.color(ofCalendar:)) ?? section.color }

    /// El color de un calendario, para verse bien en claro y en oscuro.
    static func color(ofCalendar hex: String) -> Color? {
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        // EventKit's color is an accent, never body text. Adapt its brightness
        // for the current surface while preserving hue and keeping a label/icon.
        return Color(uiColor: UIColor { traits in
            var r = CGFloat((value >> 16) & 255) / 255
            var g = CGFloat((value >> 8) & 255) / 255
            var b = CGFloat(value & 255) / 255
            func luminance(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGFloat {
                func linear(_ x: CGFloat) -> CGFloat { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
                return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
            }
            let dark = traits.userInterfaceStyle == .dark
            let background: CGFloat = dark ? luminance(25/255, 31/255, 47/255) : 1
            let target: CGFloat = traits.accessibilityContrast == .high ? 4.5 : 3
            for _ in 0..<30 {
                let foreground = luminance(r, g, b)
                if (max(foreground, background) + 0.05) / (min(foreground, background) + 0.05) >= target { break }
                r = dark ? r + (1-r)*0.08 : r*0.92
                g = dark ? g + (1-g)*0.08 : g*0.92
                b = dark ? b + (1-b)*0.08 : b*0.92
            }
            return UIColor(red: r, green: g, blue: b, alpha: 1)
        })
    }

    /// El dibujo que la acompaña: «Reunión», tres personas; «Fútbol», una pelota.
    var art: ActivityArt {
        let words = [title, subtitle ?? ""].joined(separator: " ")
        // Lo que viene del calendario del iPhone no tiene un tipo elegido por nadie.
        let kind = isReminder == true ? EventSection.reminder.rawValue : effectiveSource == .local ? section.rawValue : ""
        return ActivityArt.of(words, kind: kind)
    }

    /// True si la card debe mostrar solo la hora de inicio (sin "15:00–16:00").
    /// Es punto en el tiempo cuando es recordatorio O cuando la duración fue
    /// inferida (no explícita).
    var displayAsPointInTime: Bool {
        isReminder == true || inferredDuration == true
    }

    /// Algo que entregar, traído de la universidad: se marca hecho aunque la hora la ponga otro calendario.
    var isDelivery: Bool { effectiveSource == .ics && isReminder == true }

    /// Hasta cuándo sigue siendo lo de ahora. Sin término conocido se cuenta una hora: los
    /// cinco minutos que se guardan son relleno para ordenar.
    var lastsUntil: Date { knownEnd ?? startTime.addingTimeInterval(3600) }

    /// La hora de término que alguien eligió.
    var knownEnd: Date? {
        guard inferredDuration != true, let endTime, endTime > startTime else { return nil }
        return endTime
    }

    /// Empezó anoche y sigue: a la 1 de la mañana, una fiesta de 22:00 a 4:00 también es de hoy. Un viaje de varios días, no.
    func isStillOn(at now: Date, calendar: Calendar = .current) -> Bool {
        guard isReminder != true, let end = knownEnd, end > now, startTime < calendar.startOfDay(for: now) else { return false }
        return end.timeIntervalSince(startTime) <= 36 * 3600
    }

    /// Quien todavía no se acuesta habla de lo de anoche: a las 00:30, «ya me tomé la pastilla» o «al final no la llamé, pásalo a mañana».
    func isFromLastNight(at now: Date, calendar: Calendar = .current) -> Bool {
        let today = calendar.startOfDay(for: now)
        guard calendar.component(.hour, from: now) < 5, startTime < today, let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else { return false }
        return calendar.isDate(startTime, inSameDayAs: yesterday) && calendar.component(.hour, from: startTime) >= 18
    }

    init(
        id: UUID = UUID(),
        title: String,
        notes: String? = nil,
        startTime: Date,
        endTime: Date? = nil,
        section: EventSection = .reunion,
        status: EventStatus = .scheduled,
        location: String? = nil,
        featured: Bool = false,
        linkedTaskIds: [UUID] = [],
        source: EventSource? = nil,
        externalCalendarId: String? = nil,
        externalEventId: String? = nil,
        url: String? = nil,
        lastSyncedAt: Date? = nil,
        isReminder: Bool? = nil,
        inferredDuration: Bool? = nil,
        reminderOffsets: [Int]? = nil,
        reminderNotes: [String]? = nil,
        subtitle: String? = nil,
        alarm: Bool? = nil,
        seriesID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.startTime = startTime
        self.endTime = endTime
        self.section = section
        self.status = status
        self.location = location
        self.featured = featured
        self.linkedTaskIds = linkedTaskIds
        self.source = source
        self.externalCalendarId = externalCalendarId
        self.externalEventId = externalEventId
        self.url = url
        self.lastSyncedAt = lastSyncedAt
        self.isReminder = isReminder
        self.inferredDuration = inferredDuration
        self.reminderOffsets = reminderOffsets
        self.reminderNotes = reminderNotes
        self.subtitle = subtitle
        self.alarm = alarm
        self.seriesID = seriesID
    }

    /// Devuelve la nota custom para el offset en posición `index`. Maneja
    /// arrays desincronizados (notes más corto que offsets) y strings vacíos.
    /// Si no hay nota válida, devuelve `nil` → la notif usa el título genérico.
    func reminderNote(at index: Int) -> String? {
        guard let notes = reminderNotes, index < notes.count else { return nil }
        let trimmed = notes[index].trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Lo que la persona pidió recordar en sus avisos: «Llevar la toalla».
    var alertNotes: [String] {
        (reminderOffsets ?? []).indices.compactMap(reminderNote(at:)).reduce(into: []) { notes, note in
            if !notes.contains(note) { notes.append(note) }
        }
    }

    /// Sus textos, con ese en vez del primero.
    func alertNotes(saying text: String) -> [String]? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let notes = reminderNotes, let said = alertNotes.first, said != text else { return reminderNotes }
        let new = notes.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) == said ? text : $0 }
        return new.allSatisfy(\.isEmpty) ? nil : new
    }

    /// Sus textos con otros avisos: cada uno sigue en el suyo, y lo que decía uno que ya no está lo dice el de más antes.
    func alertNotes(in offsets: [Int]) -> [String]? {
        guard !alertNotes.isEmpty, let first = offsets.indices.max(by: { offsets[$0] < offsets[$1] }) else { return nil }
        var notes = offsets.map { offset in reminderOffsets?.firstIndex(of: offset).flatMap(reminderNote(at:)) ?? "" }
        notes[first] = ([notes[first]] + alertNotes.filter { !notes.contains($0) }).filter { !$0.isEmpty }.joined(separator: ". ")
        return notes
    }

    var timeRangeLabel: String {
        // Con el reloj del iPhone, de 12 o de 24 horas, como en Hoy.
        let start = startTime.formatted(date: .omitted, time: .shortened)
        // Recordatorios se muestran como punto en el tiempo (sin rango).
        guard !displayAsPointInTime, let endTime, endTime > startTime else { return start }
        return NotificationCopy.range(startTime, endTime)
    }

    var durationLabel: String? {
        // Para recordatorios no mostramos duración (no representa un bloque).
        if displayAsPointInTime { return nil }
        guard let end = endTime else { return nil }
        let mins = Int(end.timeIntervalSince(startTime) / 60)
        if mins < 60 {
            return "\(mins) min"
        }
        let h = mins / 60
        let m = mins % 60
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    var isNow: Bool {
        let now = Date()
        guard let end = endTime else { return false }
        return startTime <= now && end >= now
    }
}

// MARK: - Link del evento

/// A dónde entrar desde un evento: su videollamada o, si no hay, el link que trae.
struct EventLink: Equatable {
    let url: URL
    /// «Zoom», «Teams»… `nil` si es un link cualquiera.
    let service: String?

    var title: String { service.map { "Unirse a \($0)" } ?? "Abrir link" }
    var symbol: String { service == nil ? "link" : "video.fill" }

    private static let services: [(host: String, name: String)] = [
        ("zoom.us", "Zoom"), ("zoom.com", "Zoom"), ("zoomgov.com", "Zoom"),
        ("teams.microsoft.com", "Teams"), ("teams.live.com", "Teams"), ("teams.cloud.microsoft", "Teams"),
        ("webex.com", "Webex"), ("meet.google.com", "Meet"), ("facetime.apple.com", "FaceTime"),
        ("call.whatsapp.com", "WhatsApp"), ("meet.jit.si", "Jitsi"), ("whereby.com", "Whereby"),
        ("meet.goto.com", "GoTo"), ("gotomeeting.com", "GoTo"), ("chime.aws", "Chime"), ("discord.gg", "Discord")
    ]
    /// Las invitaciones de estos traen también links de ayuda y de ajustes.
    private static let mixed: Set<String> = ["Zoom", "Teams", "Webex"]
    private static let joins = ["/j/", "/w/", "/my/", "/wc/", "/s/", "/ej/", "/meet/", "meetup-join", "j.php", "/join"]
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    static func found(in text: String) -> [(link: EventLink, range: Range<String.Index>)] {
        guard text.contains("."), let detector else { return [] }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text), let raw = match.url.map(unwrapped),
                  ["http", "https"].contains(raw.scheme?.lowercased() ?? ""), let host = raw.host?.lowercased() else { return nil }
            let path = raw.absoluteString.lowercased()
            let service = services.first { host == $0.host || host.hasSuffix("." + $0.host) }?.name
            if let service, !mixed.contains(service) || joins.contains(where: path.contains) {
                var secure = URLComponents(url: raw, resolvingAgainstBaseURL: false)
                secure?.scheme = "https"
                return (EventLink(url: secure?.url ?? raw, service: service), range)
            }
            // «acta.md» no es un link: uno cualquiera tiene que venir escrito como tal.
            let written = text[range].lowercased()
            guard written.hasPrefix("http") || written.hasPrefix("www.") else { return nil }
            return (EventLink(url: raw, service: nil), range)
        }
    }

    /// Outlook envuelve los links en uno suyo; adentro viene el de verdad.
    private static func unwrapped(_ url: URL) -> URL {
        guard url.host?.lowercased().hasSuffix("safelinks.protection.outlook.com") == true,
              let inner = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "url" })?.value
        else { return url }
        return URL(string: inner) ?? url
    }
}

extension FocusEvent {
    /// La videollamada, esté donde esté. Si no hay, el link del evento o de su
    /// lugar; el de las notas solo si las escribió la persona.
    var link: EventLink? {
        var other: EventLink?
        for (text, counts) in [(url, true), (location, true), (notes, effectiveSource == .local)] {
            let links = EventLink.found(in: text ?? "").map(\.link)
            if let call = links.first(where: { $0.service != nil }) { return call }
            if counts, other == nil { other = links.first }
        }
        return other
    }

    /// El lugar para leer, sin el link: ese tiene su propio botón.
    var placeLabel: String? {
        guard var place = location, !place.isEmpty else { return nil }
        for match in EventLink.found(in: place).reversed() { place.removeSubrange(match.range) }
        let parts = place.split(whereSeparator: { ";|\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",-–·()<>"))) }
            .filter { !$0.isEmpty }
        // «Reunión de Microsoft Teams» ya lo dice el botón; «Sala 4» no.
        let shown = link?.service == nil ? parts : parts.filter { part in
            !part.lowercased().split(whereSeparator: { !$0.isLetter }).allSatisfy { Self.callWords.contains(String($0)) }
        }
        return shown.isEmpty ? nil : shown.joined(separator: " · ")
    }

    /// El lugar que hace falta leer: «Cena en Casa Piedra» ya lo dice. De una dirección entera, la calle: la región y el país sobran.
    var shownPlace: String? {
        guard var parts = placeLabel?.components(separatedBy: ", "), let first = parts.first else { return nil }
        if AboutMe.fold(title).contains(AboutMe.fold(first)) { parts.removeFirst() }
        return parts.isEmpty ? nil : parts.prefix(2).joined(separator: ", ")
    }

    /// Hay que ir: tiene un lugar al que se llega, y no es una videollamada. Su aviso lleva el botón para ir.
    var isAway: Bool { link?.service == nil && placeLabel.map { LeaveTime.isOnTheMap($0) || LeaveTime.isSomewhere($0) } == true }

    private static let callWords: Set<String> = [
        "reunión", "reunion", "meeting", "videollamada", "llamada", "online", "virtual", "en", "línea", "linea", "de", "por", "vía",
        "via", "microsoft", "google", "teams", "zoom", "meet", "webex", "facetime", "whatsapp"
    ]
}
