import EventKit

/// Escribe en el calendario que la persona eligió. Trabaja aparte de la pantalla: con muchas actividades toma un momento.
actor CalendarCopier {
    static let shared = CalendarCopier()
    #if DEBUG
    /// Las pruebas ponen el suyo.
    nonisolated(unsafe) static var testShelf: ((String) throws -> CalendarShelf)?
    #endif

    private lazy var store = EKEventStore()

    func update(_ copies: CalendarCopies, with events: [FocusEvent], now: Date) -> Result<CalendarCopies, CalendarCopies.Problem> {
        run(copies) { try copies.updated(events, on: $0, now: now) }
    }

    func remove(_ copies: CalendarCopies, of events: [FocusEvent], now: Date) -> Result<CalendarCopies, CalendarCopies.Problem> {
        run(copies) { shelf in
            try copies.removed(events, from: shelf, now: now)
            var next = copies
            next.written = []
            return next
        }
    }

    private func run(_ copies: CalendarCopies, _ work: (CalendarShelf) throws -> CalendarCopies) -> Result<CalendarCopies, CalendarCopies.Problem> {
        guard let target = copies.target else { return .success(copies) }
        do { return .success(try work(shelf(target.id))) }
        catch {
            debugLog("[CalendarCopier] \(error)")
            return .failure(error as? CalendarCopies.Problem ?? .notSaved)
        }
    }

    private func shelf(_ id: String) throws -> CalendarShelf {
        #if DEBUG
        if let testShelf = Self.testShelf { return try testShelf(id) }
        #endif
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw CalendarCopies.Problem.noAccess }
        guard let calendar = store.calendar(withIdentifier: id), calendar.allowsContentModifications else { throw CalendarCopies.Problem.noCalendar }
        return PhoneShelf(store: store, calendar: calendar)
    }
}

/// Un calendario del iPhone.
final class PhoneShelf: CalendarShelf {
    private let store: EKEventStore, calendar: EKCalendar
    private var found: [EKEvent] = []

    init(store: EKEventStore, calendar: EKCalendar) { (self.store, self.calendar) = (store, calendar) }

    func events(in window: DateInterval) throws -> [ShelfEvent] {
        found = []
        // EventKit entrega cuatro años como máximo.
        for start in stride(from: window.start, to: window.end, by: 3 * 365 * 86_400) {
            let end = min(start.addingTimeInterval(3 * 365 * 86_400), window.end)
            // Lo que empezó en el tramo anterior ya está.
            found += store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: [calendar])).filter { start == window.start || $0.startDate >= start }
        }
        return found.enumerated().compactMap { place, event in
            guard let start = event.startDate, let end = event.endDate else { return nil }
            return ShelfEvent(place: place, title: event.title ?? "", start: start, end: end, notes: event.notes, canChange: !event.hasAttendees && !event.hasRecurrenceRules)
        }
    }

    func write(_ copy: CalendarCopies.Copy, over known: ShelfEvent?) throws {
        let event = known.map { found[$0.place] } ?? EKEvent(eventStore: store)
        if known == nil {
            event.calendar = calendar
            // El aviso ya lo da Focus.
            event.alarms = nil
            if calendar.supportedEventAvailabilities.contains(.busy) { event.availability = .busy }
        }
        (event.title, event.location, event.notes, event.isAllDay) = (copy.title, copy.place, copy.signedNotes, false)
        // Sin zona queda «a las 9 donde estés», y otro calendario lo puede leer a otra hora.
        (event.startDate, event.endDate, event.timeZone) = (copy.start, copy.end, .current)
        try save { try store.save(event, span: .thisEvent, commit: false) }
    }

    func remove(_ event: ShelfEvent) throws { try save { try store.remove(found[event.place], span: .thisEvent, commit: false) } }

    func commit() throws { try save { try store.commit() } }

    /// Si algo no se pudo, no queda nada a medias.
    private func save(_ work: () throws -> Void) throws {
        do { try work() } catch {
            store.reset()
            throw error
        }
    }
}

#if DEBUG
/// Un calendario de mentira para las pruebas. Como el de verdad, no cambia hasta `commit`.
final class ListShelf: CalendarShelf {
    struct Entry: Equatable {
        var title: String
        var start: Date, end: Date
        var place: String?
        var notes: String?
        var canChange = true
    }

    /// QA (`--ui-testing --calendar-preview`): los de alguien con el del trabajo en su iPhone.
    static let targets = [("trabajo", "Trabajo · Outlook"), ("casa", "Casa · iCloud"), ("equipo", "Calendario del equipo de Comunicaciones · Exchange")].map { CalendarCopies.Target(id: $0.0, name: $0.1) }

    private(set) var entries: [Entry]
    /// Cuántas veces se escribió algo.
    private(set) var commits = 0
    var isFull = false
    /// Con muchas actividades, guardar toma un momento.
    var delay: TimeInterval = 0
    private var draft: [Entry?] = []

    init(_ entries: [Entry] = []) { self.entries = entries }

    func events(in window: DateInterval) throws -> [ShelfEvent] {
        draft = entries
        return entries.enumerated().filter { $1.end >= window.start && $1.start <= window.end }
            .map { ShelfEvent(place: $0, title: $1.title, start: $1.start, end: $1.end, notes: $1.notes, canChange: $1.canChange) }
    }

    func write(_ copy: CalendarCopies.Copy, over event: ShelfEvent?) throws {
        let entry = Entry(title: copy.title, start: copy.start, end: copy.end, place: copy.place, notes: copy.signedNotes)
        if let event { draft[event.place] = entry } else { draft.append(entry) }
    }

    func remove(_ event: ShelfEvent) throws { draft[event.place] = nil }

    func commit() throws {
        if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        guard !isFull else { throw CalendarCopies.Problem.notSaved }
        entries = draft.compactMap { $0 }
        commits += 1
    }
}
#endif
