import Foundation

/// Lo de Focus en un calendario del iPhone, si la persona elige uno en Conexiones › Calendario del iPhone. Va en un solo sentido:
/// manda lo que dice Focus. Al pie de cada copia va un código con el que Focus la reconoce, y nunca toca un evento que no lo
/// lleve ni uno al que alguien le sumó invitados.
struct CalendarCopies: Codable, Equatable {
    struct Target: Codable, Hashable {
        let id: String
        let name: String
    }

    /// Lo que ya está allá, como quedó la última vez.
    struct Written: Codable, Equatable {
        let id: UUID
        let print: String
        let start: Date
        /// Ya estaba puesto ahí, o alguien le sumó invitados: es de la persona.
        var isTheirs: Bool?
    }

    /// El calendario elegido en este iPhone. Sin él no se copia nada.
    var target: Target?
    /// Quien vea ese calendario lee solo «Ocupado».
    var hidesDetails = false
    var written: [Written] = []

    enum Problem: Error, Equatable { case noAccess, noCalendar, notSaved }

    // MARK: Qué se copia

    /// Una actividad como queda allá.
    struct Copy: Equatable {
        let id: UUID
        let title: String
        /// Cómo se llama en Focus, aunque allá diga «Ocupado».
        let name: String
        let start: Date, end: Date
        var place: String?
        /// Con el enlace al final: no todos los calendarios tienen dónde ponerlo aparte.
        var notes: String?

        var print: String {
            ([title, "\(Int(start.timeIntervalSince1970))", "\(Int(end.timeIntervalSince1970))", place, notes] as [String?]).map { $0 ?? "" }.joined(separator: "\u{1F}")
        }
        var code: String { CalendarCopies.code(id) }
        /// Las notas con el código al pie.
        var signedNotes: String { [notes, "\(CalendarCopies.mark) \(code)"].compactMap { $0 }.joined(separator: "\n\n") }
    }

    static let hiddenTitle = "Ocupado"
    private static let mark = "Copiado desde Focus ·"

    static func code(_ id: UUID) -> String { String(id.uuidString.prefix(8)) }

    /// El código al pie de una copia. `nil` si el evento no lo puso Focus.
    static func code(in notes: String?) -> String? {
        guard let notes, let mark = notes.range(of: mark, options: .backwards) else { return nil }
        let code = notes[mark.upperBound...].drop { $0.isWhitespace }.prefix(8)
        return code.count == 8 && code.allSatisfy(\.isHexDigit) ? code.uppercased() : nil
    }

    /// Las actividades de Focus: ni recordatorios, ni alarmas para despertar, ni lo que ya viene de otro calendario.
    static func isCopied(_ event: FocusEvent) -> Bool {
        event.effectiveSource == .local && event.externalEventId == nil && event.status != .cancelled
            && event.isReminder != true && !(event.alarm == true && event.knownEnd == nil)
    }

    func copy(_ event: FocusEvent) -> Copy {
        // Allá todo tiene hora de término. Sin una, la hora que Focus le cuenta.
        let end = event.lastsUntil
        func text(_ value: String?) -> String? {
            let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }
        guard !hidesDetails else { return Copy(id: event.id, title: Self.hiddenTitle, name: event.title, start: event.startTime, end: end) }
        return Copy(id: event.id, title: [text(event.title), text(event.subtitle)].compactMap { $0 }.joined(separator: ": "), name: event.title, start: event.startTime, end: end,
                    place: text(event.location), notes: text([text(event.notes), text(event.url)].compactMap { $0 }.joined(separator: "\n")))
    }

    /// Los códigos de lo que es de Focus: al leer el calendario no se muestra dos veces.
    func codes(_ events: [FocusEvent]) -> Set<String> { Set(events.map { Self.code($0.id) } + written.map { Self.code($0.id) }) }

    // MARK: Ponerlo al día

    struct Plan: Equatable {
        var put: [Copy] = []
        var remove: [Written] = []
        var isEmpty: Bool { put.isEmpty && remove.isEmpty }
    }

    /// Lo que pasó hace más de un mes queda allá como historia: Focus ya no lo sigue.
    private static func isRemembered(_ written: Written, now: Date) -> Bool { written.start > now.addingTimeInterval(-35 * 86_400) }

    /// Qué falta poner, cambiar o quitar. Se copia desde hoy: lo de antes no aparece de golpe.
    func plan(_ events: [FocusEvent], now: Date, calendar: Calendar = .current) -> Plan {
        let known = Dictionary(written.map { ($0.id, $0) }) { $1 }, today = calendar.startOfDay(for: now)
        let copies = events.filter(Self.isCopied).map(copy), here = Set(copies.map(\.id))
        var plan = Plan()
        plan.put = copies.filter { copy in known[copy.id].map { $0.print != copy.print } ?? (copy.end > today) }
        // Si Focus quedó de golpe sin nada, algo falló al leerlo: borrar allá lo dejaría sin su única copia.
        guard !events.isEmpty || written.count < 3 else { return plan }
        plan.remove = written.filter { !here.contains($0.id) && Self.isRemembered($0, now: now) }
        return plan
    }

    /// Deja allá lo que dice Focus y devuelve cómo quedó.
    func updated(_ events: [FocusEvent], on shelf: CalendarShelf, now: Date, calendar: Calendar = .current) throws -> CalendarCopies {
        var next = self
        next.written.removeAll { !Self.isRemembered($0, now: now) }
        let plan = plan(events, now: now, calendar: calendar)
        guard !plan.isEmpty else { return next }
        let there = try shelf.events(in: Self.window(plan.put.map(\.start) + written.map(\.start), now: now))
        let mine = Dictionary(grouping: there.filter { $0.code != nil }) { $0.code ?? "" }
        for gone in plan.remove {
            for event in mine[Self.code(gone.id)] ?? [] where event.canChange { try shelf.remove(event) }
            next.written.removeAll { $0.id == gone.id }
        }
        for copy in plan.put {
            let known = mine[copy.code] ?? []
            var isTheirs = false
            if known.contains(where: { !$0.canChange }) { isTheirs = true }
            else if let event = known.first {
                try shelf.write(copy, over: event)
                for extra in known.dropFirst() { try shelf.remove(extra) }
            } else if there.contains(where: { $0.code == nil && $0.isSame(as: copy) }) { isTheirs = true }
            else { try shelf.write(copy, over: nil) }
            next.written.removeAll { $0.id == copy.id }
            next.written.append(Written(id: copy.id, print: copy.print, start: copy.start, isTheirs: isTheirs ? true : nil))
        }
        try shelf.commit()
        return next
    }

    /// Quita de allá todo lo que Focus copió y todavía conoce.
    func removed(_ events: [FocusEvent], from shelf: CalendarShelf, now: Date) throws {
        let codes = codes(events)
        for event in try shelf.events(in: Self.window(written.map(\.start) + events.map(\.startTime), now: now)) where event.canChange && event.code.map(codes.contains) == true {
            try shelf.remove(event)
        }
        try shelf.commit()
    }

    /// Holgado: allá alguien pudo mover una copia de día.
    private static func window(_ dates: [Date], now: Date) -> DateInterval {
        let first = min(dates.min() ?? now, now).addingTimeInterval(-40 * 86_400), last = max(dates.max() ?? now, now).addingTimeInterval(60 * 86_400)
        return DateInterval(start: first, end: last)
    }
}

/// Un evento que ya está en el calendario elegido.
struct ShelfEvent: Equatable {
    /// Cuál es, para cambiarlo o quitarlo.
    let place: Int
    let title: String
    let start: Date, end: Date
    let notes: String?
    /// No tiene invitados ni se repite: cambiarlo no le avisa a nadie.
    let canChange: Bool

    var code: String? { CalendarCopies.code(in: notes) }

    /// La persona ya la tenía anotada ahí.
    func isSame(as copy: CalendarCopies.Copy) -> Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(copy.name) == .orderedSame && abs(start.timeIntervalSince(copy.start)) < 60
    }
}

/// El calendario elegido. En la app es el del iPhone (`CalendarCopier`); en las pruebas, una lista.
protocol CalendarShelf: AnyObject {
    func events(in window: DateInterval) throws -> [ShelfEvent]
    func write(_ copy: CalendarCopies.Copy, over event: ShelfEvent?) throws
    func remove(_ event: ShelfEvent) throws
    /// Nada queda escrito antes de esto.
    func commit() throws
}
