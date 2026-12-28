import EventKit
import XCTest
@testable import Focus

/// La copia, con el calendario de verdad del iPhone: crea uno de prueba y lo borra al terminar. Corre solo donde Focus ya tiene
/// permiso: en el simulador se da con `xcrun simctl privacy <id> grant calendar me.usefocus.app`.
@MainActor
final class PhoneCalendarTests: XCTestCase {
    private let store = EKEventStore()
    private var shelf: EKCalendar!
    private let calendar = Calendar.current

    override func setUpWithError() throws {
        try XCTSkipUnless(EKEventStore.authorizationStatus(for: .event) == .fullAccess, "Focus no tiene permiso para el calendario de este iPhone")
        #if !targetEnvironment(simulator)
        throw XCTSkip("Nunca en el calendario de una persona")
        #endif
        let new = EKCalendar(for: .event, eventStore: store)
        new.title = "Prueba de Focus"
        new.source = try XCTUnwrap(store.sources.first { $0.sourceType == .local } ?? store.defaultCalendarForNewEvents?.source)
        try store.saveCalendar(new, commit: true)
        shelf = new
    }

    override func tearDownWithError() throws {
        guard let shelf else { return }
        try store.removeCalendar(shelf, commit: true)
    }

    private func at(_ day: Int, _ hour: Int) -> Date {
        calendar.date(bySettingHour: hour, minute: 0, second: 0, of: calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: Date()))!)!
    }

    private var there: [EKEvent] {
        let store = EKEventStore()
        guard let calendar = store.calendar(withIdentifier: shelf.calendarIdentifier) else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: at(-5, 0), end: at(60, 0), calendars: [calendar]))
    }

    private func add(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false) throws {
        let event = EKEvent(eventStore: store)
        (event.title, event.startDate, event.endDate, event.isAllDay, event.calendar) = (title, start, end, allDay, shelf)
        try store.save(event, span: .thisEvent)
    }

    private func updated(_ copies: CalendarCopies, _ events: [FocusEvent]) async throws -> CalendarCopies {
        try await CalendarCopier.shared.update(copies, with: events, now: at(0, 9)).get()
    }

    func testTheWholeWay() async throws {
        try add("Comité", at(1, 10), at(1, 11))
        var copies = CalendarCopies(target: .init(id: shelf.calendarIdentifier, name: shelf.title))
        var dentist = FocusEvent(title: "Dentista", notes: "Llevar la ficha", startTime: at(1, 16), endTime: at(1, 17), location: "Av. del Mar 100")
        let gym = FocusEvent(title: "Gimnasio", startTime: at(30, 7), endTime: at(30, 8))
        copies = try await updated(copies, [dentist, gym])
        XCTAssertEqual(there.map(\.title), ["Comité", "Dentista", "Gimnasio"])
        let copy = try XCTUnwrap(there.first { $0.title == "Dentista" })
        XCTAssertEqual([copy.startDate, copy.endDate], [at(1, 16), at(1, 17)])
        XCTAssertEqual(copy.location, "Av. del Mar 100")
        XCTAssertEqual(CalendarCopies.code(in: copy.notes), CalendarCopies.code(dentist.id))
        XCTAssertFalse(copy.hasAlarms, "El aviso lo da Focus")

        // Al leer el calendario salen el comité y nada de lo copiado.
        try add("Retiro de equipo", at(2, 0), at(3, 0), allDay: true)
        let seen = SystemCalendarService.shared.events(from: at(0, 0), to: at(45, 0), owner: nil, hiding: copies.codes([dentist, gym]))
        XCTAssertEqual(seen.timed.filter { $0.externalCalendarId == shelf.calendarIdentifier }.map(\.title), ["Comité"])
        XCTAssertEqual(seen.allDay.filter { $0.externalCalendarId == shelf.calendarIdentifier }.map(\.title), ["Retiro de equipo"])

        dentist.startTime = at(2, 12)
        dentist.endTime = at(2, 13)
        copies = try await updated(copies, [dentist, gym])
        XCTAssertEqual(there.filter { $0.title == "Dentista" }.map(\.startDate), [at(2, 12)], "Cambió de día y sigue siendo una")

        copies.hidesDetails = true
        copies = try await updated(copies, [dentist, gym])
        XCTAssertEqual(there.filter { !$0.isAllDay }.map(\.title), ["Comité", "Ocupado", "Ocupado"])
        XCTAssertFalse(there.contains { $0.notes?.contains("ficha") == true || $0.location?.isEmpty == false })

        copies = try await updated(copies, [gym])
        XCTAssertEqual(there.filter { $0.title == "Ocupado" }.map(\.startDate), [at(30, 7)])

        copies = try await CalendarCopier.shared.remove(copies, of: [gym], now: at(0, 9)).get()
        XCTAssertEqual(there.map(\.title).sorted(), ["Comité", "Retiro de equipo"], "Lo de la persona sigue ahí")
        XCTAssertEqual(copies.written, [])
    }

    func testACalendarThatIsGoneIsSaid() async {
        let result = await CalendarCopier.shared.update(CalendarCopies(target: .init(id: "no-existe", name: "Viejo")), with: [FocusEvent(title: "Dentista", startTime: at(1, 16))], now: at(0, 9))
        XCTAssertEqual(result.map(\.written.count), .failure(.noCalendar))
    }

    func testOnlyTheOnesThatLetAddAreOffered() {
        let offered = SystemCalendarService.shared.writableCalendars()
        XCTAssertTrue(offered.contains { $0.id == shelf.calendarIdentifier && $0.name.hasPrefix("Prueba de Focus") })
        XCTAssertFalse(offered.contains { target in EKEventStore().calendar(withIdentifier: target.id)?.allowsContentModifications == false })
    }
}
