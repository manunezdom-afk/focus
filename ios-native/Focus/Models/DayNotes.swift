import Foundation

/// Una página que Focus leyó para averiguar algo. Se muestra siempre junto a lo que dice.
struct WebSource: Codable, Hashable {
    let title: String
    let url: String
    /// Cuándo pasa lo que cuenta, en la hora de la persona: «2026-12-28» y «18:00». Sin eso, no tiene fecha.
    var date: String?
    var time: String?

    /// Solo páginas seguras: lo que llega de fuera no puede abrir otra cosa.
    var link: URL? {
        guard let link = URL(string: url), link.scheme?.lowercased() == "https", link.host?.contains(".") == true else { return nil }
        return link
    }

    func day(_ calendar: Calendar) -> Date? {
        let parts = (date ?? "").split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Solo si se sabe la hora.
    func moment(_ calendar: Calendar) -> Date? {
        let parts = (time ?? "").split(separator: ":").compactMap { Int($0) }
        guard let day = day(calendar), parts.count == 2 else { return nil }
        return calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day)
    }

    /// Cuándo deja de servir: a su hora, o al terminar ese día.
    func expires(_ calendar: Calendar) -> Date? {
        moment(calendar) ?? day(calendar).flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
    }
}

/// Un mensaje que Focus le escribe a la persona en un momento del día, sin que
/// ella haya preguntado: cómo le fue en algo, una ayuda que le ofrece o un hecho que averiguó. Nunca un consejo.
/// Llega como aviso y queda en la conversación con el mismo `id`.
struct DayNote: Identifiable, Codable, Hashable {
    enum Status: String, Codable { case scheduled, unread, read }

    let id: UUID
    let at: Date
    let text: String
    let kind: String
    /// La actividad de la que habla, tal como estaba al escribirlo: si se mueve
    /// o se borra, el mensaje ya no corresponde.
    var eventID: UUID?
    var eventStart: Date?
    var eventTitle: String?
    var status: Status = .scheduled
    /// La página de donde salió, si Focus lo averiguó en internet.
    var source: WebSource?

    static let identifierPrefix = "focus-note-"

    /// Hasta el build 117 Focus también mandaba trucos («dato») y ánimos, y se leían obvios. Ya no los escribe.
    static let advice: Set<String> = ["dato", "animo"]

    /// Habla de hoy: ni la actividad ni lo que averiguó son de otro día, y el texto tampoco nombra uno. Solo esos
    /// aparecen en Hoy; los demás esperan en la pestaña Focus, y su aviso llega igual.
    func isAbout(_ today: Date, calendar: Calendar = .current) -> Bool {
        [eventStart, source?.day(calendar)].compactMap { $0 }.allSatisfy { calendar.isDate($0, inSameDayAs: today) }
            && !Self.namesAnotherDay(text, today: today, calendar: calendar)
    }

    /// «mañana», «el jueves», «el 31 de diciembre», «este fin de semana». «Esta mañana» es de hoy.
    static func namesAnotherDay(_ text: String, today: Date, calendar: Calendar = .current) -> Bool {
        let days = ["domingo", "lunes", "martes", "miercoles", "jueves", "viernes", "sabado"], weekday = calendar.component(.weekday, from: today) - 1
        let others = days.indices.filter { $0 != weekday }.map { days[$0] }.joined(separator: "|")
        let months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
        let date = "\(calendar.component(.day, from: today)) de \(months[calendar.component(.month, from: today) - 1])"
        let words = AboutMe.fold(text)
            .replacingOccurrences(of: #"\b(?:la|esta|una|cada|media) manana\b"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\b\(date)\\b", with: " ", options: .regularExpression)
        let weekend = weekday == 0 || weekday == 6 ? "" : "fin de semana|"
        return words.range(of: "\\b(?:manana|ayer|anoche|\(weekend)proxima semana|semana que viene|(?:\(others))s?|\\d{1,2} de (?:\(months.joined(separator: "|"))))\\b",
                           options: .regularExpression) != nil
    }

    /// Lo que se contesta con un toque a lo que ofrece.
    static let yes = "Sí, hazlo"

    /// Termina ofreciendo algo que se acepta con un sí: «¿Te lo agendo?», «¿Quieres que te arme una lista?». «¿Cómo te fue?» y
    /// «¿Hoy o mañana?» piden palabras.
    var isAnOffer: Bool {
        guard text.hasSuffix("?"), let start = text.lastIndex(of: "¿") else { return false }
        let asked = text[start...].lowercased()
        return !asked.contains(" o ") && asked.range(of: #"^¿\s*(?:(?:quieres|prefieres|te gustaría|te interesa|te sirve|te parece) (?:que|si)|(?:te|lo|la|los|las)(?: l[oa]s?)? \p{L}{2,}o)\b"#,
                                                     options: .regularExpression) != nil
    }

    /// Hablaba de más tarde ese mismo día y esa hora ya pasó: «¿te lo agendo hoy a las 11:30?», leído en la tarde. Las horas que
    /// escribe Focus son de 24.
    func hasLapsed(at now: Date, calendar: Calendar = .current) -> Bool {
        guard isAbout(at, calendar: calendar) else { return false }
        let ahead = text.matches(of: /(?<h>[01]?\d|2[0-3]):(?<m>[0-5]\d)/).compactMap { found -> Date? in
            guard let hour = Int(found.h), let minute = Int(found.m) else { return nil }
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: at)
        }.filter { $0 > at }
        return !ahead.isEmpty && ahead.allSatisfy { $0 <= now }
    }

    func stillApplies(to events: [FocusEvent]) -> Bool {
        guard let eventID else { return true }
        guard let event = events.first(where: { $0.id == eventID }) else { return false }
        return event.status != .cancelled && event.startTime == eventStart && event.title == eventTitle
    }
}

/// Lo que la persona dijo de un mensaje de Focus, con un toque. Se guarda en el iPhone y
/// acompaña al próximo pedido: así los siguientes se parecen a los que le sirven.
struct NoteOpinion: Identifiable, Codable, Hashable {
    enum Reason: String, Codable, CaseIterable, Identifiable {
        case known, topic, moment, long
        var id: Self { self }

        var label: String {
            switch self {
            case .known: return "Ya lo sabía"
            case .topic: return "No me interesa"
            case .moment: return "Mal momento"
            case .long: return "Muy largo"
            }
        }
    }

    /// El del mensaje.
    let id: UUID
    let text: String
    let kind: String
    /// Cuándo llegó el mensaje.
    let at: Date
    let saidAt: Date
    var liked: Bool
    var reason: Reason?

    /// Lo reciente dice más de lo que le gusta que lo de hace meses.
    static let limit = 20
}

/// Lo que redacta el servidor para uno de los momentos que propuso el iPhone.
struct DayNoteDraft: Decodable, Equatable {
    let moment: String
    let kind: String
    let text: String
    let eventId: String?
    var source: WebSource?
}

/// Los mensajes preparados y cuándo se pidieron.
struct DayNoteBook: Codable, Equatable {
    var notes: [DayNote] = []
    var askedAt: [Date] = []
    var failedAt: [Date] = []
    /// Opcional: lo guardado por versiones anteriores no lo trae.
    var opinions: [NoteOpinion]?
    /// Cuándo se miró cada tema que sigue, por su identificador.
    var topicsSeen: [String: Date]?

    func opinion(on id: UUID) -> NoteOpinion? { opinions?.last { $0.id == id } }

    /// Los consejos que un build anterior dejó preparados no llegan, y el que estaba en Hoy se da por leído: queda en la conversación.
    var withoutAdvice: Self {
        var book = self
        book.notes.removeAll { $0.status == .scheduled && DayNote.advice.contains($0.kind) }
        for index in book.notes.indices where book.notes[index].status == .unread && DayNote.advice.contains(book.notes[index].kind) {
            book.notes[index].status = .read
        }
        return book
    }

    /// Una opinión por mensaje: la última que dio.
    mutating func judge(_ note: DayNote, liked: Bool, reason: NoteOpinion.Reason? = nil, now: Date) {
        let others = (opinions ?? []).filter { $0.id != note.id }
        opinions = Array((others + [NoteOpinion(id: note.id, text: note.text, kind: note.kind, at: note.at, saidAt: now, liked: liked,
                                                reason: liked ? nil : reason)]).suffix(NoteOpinion.limit))
    }

    /// Una vez al día, y una segunda si desde entonces la persona contó algo más u opinó. Un tema recién
    /// agregado no espera tres horas: quien lo acaba de pedir quiere ver qué viene.
    func mayAsk(now: Date, lastUserMessage: Date?, newTopic: Bool = false, calendar: Calendar) -> Bool {
        let today = askedAt.filter { calendar.isDate($0, inSameDayAs: now) }
        guard let last = today.max() else {
            let failures = failedAt.filter { calendar.isDate($0, inSameDayAs: now) }
            return failures.count < 4 && (failures.max().map { now.timeIntervalSince($0) >= 30 * 60 } ?? true)
        }
        return today.count < 2 && (newTopic || now.timeIntervalSince(last) >= 3 * 3600 && (lastUserMessage.map { $0 > last } ?? false))
            && !failedAt.contains { $0 > last }
    }
}

/// Elige cuándo escribir. Es determinista y no usa IA: el servidor solo decide qué decir.
enum DayNotePlanner {
    static let perDayRange = 1...3
    /// Tres ratos del día, en minutos: media mañana, tarde y noche.
    static let windows = [(from: 10 * 60 + 15, to: 12 * 60 + 40), (from: 15 * 60 + 30, to: 18 * 60 + 20), (from: 20 * 60, to: 21 * 60)]
    static let spacing: TimeInterval = 90 * 60

    /// Con sus propias horas, los tres ratos se reparten dentro de ellas: quien eligió de 7:00 a 10:00 se quedaba sin ninguno.
    static func windows(within span: WritingHours.Span) -> [(from: Int, to: Int)] {
        let usual = windows.map { (from: max($0.from, span.open), to: min($0.to, span.close)) }.filter { $0.to - $0.from >= 30 }
        guard usual.count < windows.count else { return usual }
        let length = span.close - span.open, apart = Int(spacing / 60)
        guard length > 0 else { return [] }
        let parts = min(windows.count, max(1, length / apart)), part = length / parts
        // Entre uno y otro queda aire, para que no salgan pegados.
        return (0..<parts).map { (from: span.open + $0 * part, to: span.open + ($0 + 1) * part - (parts > 1 ? min(60, part / 3) : 0)) }
    }
    /// Después de la última actividad se espera un poco antes de preguntar.
    static let afterEvent: TimeInterval = 15 * 60
    static let retention: TimeInterval = 14 * 86_400

    /// Mañana, tarde o noche. Un «mal momento» deja sin mensajes esa parte del día.
    enum Part: CaseIterable {
        case morning, afternoon, evening

        var label: String {
            switch self {
            case .morning: return "en la mañana"
            case .afternoon: return "en la tarde"
            case .evening: return "en la noche"
            }
        }
    }

    static func part(of date: Date, calendar: Calendar = .current) -> Part {
        let minutes = minutes(date, calendar)
        return minutes < 13 * 60 ? .morning : minutes < 19 * 60 ? .afternoon : .evening
    }

    /// Cuánto dura: después vuelve a probar.
    static let quietFor: TimeInterval = 21 * 86_400

    /// Las partes del día en que pidió que no le escriba. Siempre queda una: la de la queja más antigua.
    static func quietParts(_ opinions: [NoteOpinion], now: Date, calendar: Calendar) -> [Part] {
        var found: [Part] = []
        for opinion in opinions.sorted(by: { $0.saidAt > $1.saidAt }) where opinion.reason == .moment && now.timeIntervalSince(opinion.saidAt) < quietFor {
            let part = part(of: opinion.at, calendar: calendar)
            if !found.contains(part) { found.append(part) }
        }
        return Part.allCases.filter(found.prefix(Part.allCases.count - 1).contains)
    }

    struct Moment: Equatable {
        let id: String
        let at: Date
        var afterEventID: UUID?
        /// El que llega recién activados los mensajes: no puede quedar vacío.
        var isFirst = false
    }

    /// Hoy y mañana, para que mañana llegue algo aunque la persona no abra Focus. `own`: las horas que eligió para cada día, si eligió;
    /// nada es un día sin mensajes.
    static func moments(events: [FocusEvent], notes: [DayNote], now: Date, perDay: Int, calendar: Calendar,
                        hours usual: (open: Int, close: Int) = (0, 24 * 60), quiet: [Part] = [], own: ((Date) -> WritingHours.Span?)? = nil) -> [Moment] {
        let active = events.filter { $0.status != .cancelled }
        var found: [(at: Date, after: UUID?)] = [], first: Date?
        for offset in 0...1 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { continue }
            let already = notes.filter { $0.status != .scheduled && calendar.isDate($0.at, inSameDayAs: day) }
            guard already.count < perDay, let hours = own.map({ $0(day) }) ?? usual else { continue }
            func open(_ at: Date) -> Bool {
                at.timeIntervalSince(now) >= 10 * 60 && isFree(at, events: active)
                    && (hours.open...hours.close).contains(minutes(at, calendar))
                    && !quiet.contains(part(of: at, calendar: calendar))
                    && already.allSatisfy { abs($0.at.timeIntervalSince(at)) >= spacing }
            }
            // El primer mensaje llega al rato de activarlos, para saber cómo son.
            if offset == 0, notes.allSatisfy({ $0.status == .scheduled }) {
                let soon = now.addingTimeInterval(3 * 60), minutes = Self.minutes(soon, calendar)
                let awake = own == nil ? 9 * 60...21 * 60 + 30 : hours.open...hours.close
                if awake.contains(minutes), isFree(soon, events: active) { found.append((soon, nil)); first = soon }
            }
            for window in own == nil ? windows : windows(within: hours) {
                // No siempre a la misma hora, pero sin azar: se puede probar.
                let jitter = min((calendar.component(.day, from: day) * 7 + window.from) % 5 * 10, max(0, window.to - window.from))
                let slot = stride(from: window.from + jitter, through: window.to, by: 10).lazy
                    .compactMap { calendar.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: day) }.first(where: open)
                if let slot { found.append((slot, nil)) }
            }
            // Lo que se repite cada semana no es noticia; lo de una sola vez, sí.
            let ended = active.compactMap { event -> (at: Date, after: UUID?)? in
                // De haber llegado a la casa no hay nada que contar.
                guard event.isReminder != true, event.effectiveSource == .local, !isRoutine(event, in: active),
                      DayMoment(event.title, end: event.knownEnd)?.isJustAnHour != true else { return nil }
                let end = event.lastsUntil
                guard calendar.isDate(end, inSameDayAs: day), own != nil || (9 * 60 + 30...20 * 60 + 45).contains(minutes(end, calendar)) else { return nil }
                let at = end.addingTimeInterval(afterEvent)
                return open(at) ? (at, event.id) : nil
            }.sorted { $0.at < $1.at }
            found += ended.prefix(2)
        }
        return found.sorted { $0.at < $1.at }.prefix(12).enumerated().map { 
            Moment(id: "m\($0.offset + 1)", at: $0.element.at, afterEventID: $0.element.after, isFirst: $0.element.at == first)
        }
    }

    /// Une lo que redactó el servidor con sus momentos, sin amontonar mensajes:
    /// primero lo que Focus averiguó, luego lo que sigue a algo que la persona vivió y después el resto.
    static func accept(_ drafts: [DayNoteDraft], moments: [Moment], events: [FocusEvent], notes: [DayNote],
                       now: Date, perDay: Int, calendar: Calendar) -> [DayNote] {
        let byID = Dictionary(moments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let written = notes.filter { $0.status != .scheduled }
        var accepted: [DayNote] = []
        func rank(_ draft: DayNoteDraft) -> Int { byID[draft.moment]?.isFirst == true ? 0 : draft.source != nil ? 1 : draft.kind == "seguimiento" ? 2 : 3 }
        for draft in drafts.sorted(by: { rank($0) < rank($1) }) {
            let text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let moment = byID[draft.moment], moment.at > now, !text.isEmpty, text.count <= 300,
                  draft.source == nil || draft.source?.link != nil,
                  !NovaService.claimsExecutedMutation(text) else { continue }
            let near = written + accepted
            guard near.allSatisfy({ abs($0.at.timeIntervalSince(moment.at)) >= spacing }),
                  near.filter({ calendar.isDate($0.at, inSameDayAs: moment.at) }).count < perDay else { continue }
            var note = DayNote(id: UUID(), at: moment.at, text: text, kind: draft.kind, source: draft.source)
            if let raw = draft.eventId {
                guard let event = events.first(where: { $0.id == UUID(uuidString: raw) }) else { continue }
                note.eventID = event.id; note.eventStart = event.startTime; note.eventTitle = event.title
            }
            accepted.append(note)
        }
        return accepted.sorted { $0.at < $1.at }
    }

    private static func minutes(_ date: Date, _ calendar: Calendar) -> Int {
        calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }

    /// Ni durante una actividad, ni encima de otro aviso.
    private static func isFree(_ at: Date, events: [FocusEvent]) -> Bool {
        events.allSatisfy { event in
            if event.isReminder == true { return abs(event.startTime.timeIntervalSince(at)) >= 15 * 60 }
            let alerts = event.alertOffsets(standard: EventAlertStyle.beforeAndStart.offsets)
                .map { event.startTime.addingTimeInterval(-Double($0) * 60) }
            return !(at > event.startTime.addingTimeInterval(-20 * 60) && at < event.lastsUntil.addingTimeInterval(10 * 60))
                && alerts.allSatisfy { abs($0.timeIntervalSince(at)) >= 15 * 60 }
        }
    }

    private static func isRoutine(_ event: FocusEvent, in events: [FocusEvent]) -> Bool {
        func name(_ value: String) -> String {
            value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es")).trimmingCharacters(in: .whitespaces)
        }
        let title = name(event.title)
        return events.filter { abs($0.startTime.timeIntervalSince(event.startTime)) <= 21 * 86_400 && name($0.title) == title }.count >= 3
    }
}
