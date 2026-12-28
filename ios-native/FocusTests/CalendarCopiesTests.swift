import XCTest
@testable import Focus

/// Lo de Focus en un calendario del iPhone: qué se copia, cómo se pone al día y qué nunca se toca.
@MainActor
final class CalendarCopiesTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current
    private var today: Date { calendar.startOfDay(for: Date()) }
    private var now: Date { at(0, 9) }
    private let work = CalendarCopies.Target(id: "trabajo", name: "Trabajo")

    override func setUp() {
        super.setUp()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        FocusDataStore.calendarCopyPause = 0
    }

    override func tearDown() {
        CalendarCopier.testShelf = nil
        FocusDataStore.calendarCopyPause = 1
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: calendar.date(byAdding: .day, value: day, to: today)!)!
    }

    private func event(_ title: String, _ start: Date, hours: Double? = 1, place: String? = nil, notes: String? = nil) -> FocusEvent {
        FocusEvent(title: title, notes: notes, startTime: start, endTime: hours.map { start.addingTimeInterval($0 * 3600) }, location: place)
    }

    private func theirs(_ title: String, _ start: Date) -> ListShelf.Entry { .init(title: title, start: start, end: start.addingTimeInterval(3600)) }

    // MARK: Qué se copia

    func testOnlyActivitiesFromFocusAreCopied() {
        var reminder = event("Tomar agua", at(1, 9)), wakeUp = event("Despertar", at(1, 7), hours: nil), fromPhone = event("Comité", at(1, 10))
        var changed = event("Comité movido", at(1, 11)), cancelled = event("Cine", at(1, 20)), withAlarm = event("Vuelo", at(1, 6), hours: 2), done = event("Gimnasio", at(0, 7))
        reminder.isReminder = true
        wakeUp.alarm = true
        fromPhone.source = .apple
        (changed.source, changed.externalEventId) = (.local, "abc|1")
        cancelled.status = .cancelled
        withAlarm.alarm = true
        done.status = .done
        let all = [event("Dentista", at(1, 16)), reminder, wakeUp, fromPhone, changed, cancelled, withAlarm, done]
        XCTAssertEqual(all.filter(CalendarCopies.isCopied).map(\.title), ["Dentista", "Vuelo", "Gimnasio"])
    }

    func testACopySaysWhatFocusSays() {
        let copies = CalendarCopies(target: work)
        var meeting = event("Reunión", at(1, 10), hours: nil, place: "Sala 2", notes: "Llevar el informe")
        (meeting.subtitle, meeting.url) = ("Presupuesto", "https://example.com/sala")
        let copy = copies.copy(meeting)
        XCTAssertEqual(copy.title, "Reunión: Presupuesto")
        XCTAssertEqual(copy.end, at(1, 11), "Sin término, la hora que Focus le cuenta")
        XCTAssertEqual(copy.place, "Sala 2")
        XCTAssertEqual(copy.signedNotes, "Llevar el informe\nhttps://example.com/sala\n\nCopiado desde Focus · \(CalendarCopies.code(meeting.id))")
        XCTAssertEqual(CalendarCopies.code(in: copy.signedNotes), CalendarCopies.code(meeting.id))
        XCTAssertEqual(CalendarCopies.code(in: copy.signedNotes + "\n"), CalendarCopies.code(meeting.id), "Otros programas agregan saltos")
        for other in [nil, "", "Llevar el informe", "Copiado desde Focus ·", "Copiado desde Focus · 12"] { XCTAssertNil(CalendarCopies.code(in: other)) }

        var hidden = copies
        hidden.hidesDetails = true
        let busy = hidden.copy(meeting)
        XCTAssertEqual([busy.title, busy.place ?? "-", busy.notes ?? "-"], ["Ocupado", "-", "-"])
        XCTAssertFalse(busy.signedNotes.contains("informe"))
    }

    // MARK: Ponerlo al día

    func testItFollowsFocus() throws {
        let shelf = ListShelf([theirs("Comité", at(1, 10))]), before = shelf.entries
        var copies = CalendarCopies(target: work), dentist = event("Dentista", at(1, 16)), events = [dentist, event("Gimnasio", at(2, 7))]
        copies = try copies.updated(events, on: shelf, now: now)
        XCTAssertEqual(shelf.entries.map(\.title), ["Comité", "Dentista", "Gimnasio"])
        XCTAssertEqual(shelf.commits, 1, "Todo de una vez")

        copies = try copies.updated(events, on: shelf, now: now)
        XCTAssertEqual(shelf.commits, 1, "Sin cambios no se toca")

        dentist.startTime = at(1, 17)
        dentist.endTime = at(1, 18)
        events[0] = dentist
        copies = try copies.updated(events, on: shelf, now: now)
        XCTAssertEqual(shelf.entries.filter { $0.title == "Dentista" }.map(\.start), [at(1, 17)], "La misma, movida")

        copies = try copies.updated([events[1]], on: shelf, now: now)
        XCTAssertEqual(shelf.entries.map(\.title), ["Comité", "Gimnasio"])
        copies = try copies.updated(events, on: shelf, now: now)
        XCTAssertEqual(shelf.entries.map(\.title), ["Comité", "Gimnasio", "Dentista"], "«Deshacer» la vuelve a poner")
        XCTAssertEqual(shelf.entries.first, before.first)
        XCTAssertEqual(copies.written.count, 2)
    }

    func testItStartsToday() throws {
        let shelf = ListShelf(), old = event("Cine", at(-3, 20)), earlier = event("Desayuno", at(0, 8), hours: 0.5), next = event("Cena", at(0, 21))
        var copies = try CalendarCopies(target: work).updated([old, earlier, next], on: shelf, now: now)
        XCTAssertEqual(shelf.entries.map(\.title), ["Desayuno", "Cena"], "Lo de antes no aparece de golpe")

        // A los dos meses Focus ya no sigue lo de hoy: queda allá, aunque aquí se borre.
        copies = try copies.updated([], on: shelf, now: at(60, 9))
        XCTAssertEqual(shelf.entries.count, 2)
        XCTAssertEqual(copies.written, [])
    }

    func testNothingOfTheirsIsTouched() throws {
        let dentist = event("Dentista", at(1, 16)), team = event("Reunión de equipo", at(1, 10))
        let shelf = ListShelf([.init(title: "dentista ", start: at(1, 16), end: at(1, 18))])
        var copies = try CalendarCopies(target: work).updated([dentist, team], on: shelf, now: now)
        XCTAssertEqual(shelf.entries.map(\.title), ["dentista ", "Reunión de equipo"], "Ya la tenía anotada: no sale dos veces")
        XCTAssertEqual(copies.written.count, 2)

        // Allá invitó a alguien a la copia: cambiarla o quitarla le llegaría a esa persona.
        let invited = ListShelf(shelf.entries.map { var entry = $0; entry.canChange = entry.title != team.title; return entry })
        var moved = team
        moved.startTime = at(1, 12)
        copies = try copies.updated([dentist, moved], on: invited, now: now)
        XCTAssertEqual(invited.entries.map(\.start), [at(1, 16), at(1, 10)])
        copies = try copies.updated([], on: invited, now: now)
        XCTAssertEqual(invited.entries.count, 2)
        XCTAssertEqual(copies.written, [])
    }

    func testEverythingGoneAtOnceIsNotErasedThere() throws {
        let shelf = ListShelf(), events = (1...4).map { event("Clase \($0)", at($0, 9)) }
        let copies = try CalendarCopies(target: work).updated(events, on: shelf, now: now)
        XCTAssertEqual(try copies.updated([], on: shelf, now: now).written.count, 4, "Focus no alcanzó a leer lo suyo")
        XCTAssertEqual(shelf.entries.count, 4)
        XCTAssertEqual(try copies.updated([events[0]], on: shelf, now: now).written.count, 1)
        XCTAssertEqual(shelf.entries.count, 1)
    }

    func testBusyHidesAndShowsAgain() throws {
        let shelf = ListShelf(), events = [event("Terapia", at(1, 16), place: "Consulta"), event("Cena con Ana", at(1, 21))]
        var copies = try CalendarCopies(target: work, hidesDetails: true).updated(events, on: shelf, now: now)
        XCTAssertEqual(shelf.entries.map(\.title), ["Ocupado", "Ocupado"])
        XCTAssertFalse(shelf.entries.contains { ($0.notes ?? "").contains("Terapia") || $0.place != nil })
        copies.hidesDetails = false
        copies = try copies.updated(events, on: shelf, now: now)
        XCTAssertEqual(shelf.entries.map(\.title), ["Terapia", "Cena con Ana"])
        XCTAssertEqual(shelf.entries.count, 2)
    }

    /// Otro iPhone con la misma cuenta, o Focus instalado de nuevo: no recuerda qué puso, pero lo reconoce.
    func testAnotherPhoneDoesNotRepeatThem() throws {
        let shelf = ListShelf(), events = [event("Dentista", at(1, 16)), event("Gimnasio", at(2, 7))]
        _ = try CalendarCopies(target: work).updated(events, on: shelf, now: now)
        let again = try CalendarCopies(target: work).updated(events, on: shelf, now: now)
        XCTAssertEqual(shelf.entries.count, 2)
        XCTAssertEqual(again.written.count, 2)
        XCTAssertEqual(CalendarCopies(target: work).codes(events), Set(shelf.entries.compactMap { CalendarCopies.code(in: $0.notes) }), "Y al leer el calendario no salen dos veces")
        XCTAssertFalse(CalendarCopies().codes([]).contains(CalendarCopies.code(events[0].id)), "Lo que copió otra persona se ve como cualquier evento")
    }

    func testWhatCouldNotBeSavedIsTriedAgain() throws {
        let shelf = ListShelf(), events = [event("Dentista", at(1, 16))], copies = CalendarCopies(target: work)
        shelf.isFull = true
        XCTAssertThrowsError(try copies.updated(events, on: shelf, now: now)) { XCTAssertEqual($0 as? CalendarCopies.Problem, .notSaved) }
        XCTAssertEqual(shelf.entries, [])
        shelf.isFull = false
        XCTAssertEqual(try copies.updated(events, on: shelf, now: now).written.count, 1)
    }

    // MARK: En la app

    private func store(_ shelves: [String: ListShelf]) -> FocusDataStore {
        CalendarCopier.testShelf = { id in
            guard let shelf = shelves[id] else { throw CalendarCopies.Problem.noCalendar }
            return shelf
        }
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.settings.notificationsEnabled = false
        store.settings.showSystemCalendar = true
        return store
    }

    private func wait(_ what: String, _ isDone: () -> Bool) async {
        for _ in 0..<200 where !isDone() { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(isDone(), what)
    }

    func testChoosingACalendarKeepsItUpToDate() async {
        let shelf = ListShelf(), home = ListShelf(), store = store(["trabajo": shelf, "casa": home])
        let dentist = event("Dentista", at(1, 16))
        XCTAssertTrue(store.addEvent(dentist))
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(shelf.entries, [], "Apagado hasta que la persona elige uno")

        store.copyEvents(to: work)
        await wait("Se copia") { store.calendarCopies.written.count == 1 }
        XCTAssertEqual(shelf.entries.map(\.title), ["Dentista"])
        XCTAssertTrue(store.addEvent(event("Gimnasio", at(2, 7))))
        await wait("Lo nuevo también") { store.calendarCopies.written.count == 2 }
        FocusLocalStore.flush()
        XCTAssertEqual(FocusLocalStore.load(CalendarCopies.self, forKey: .calendarCopies), store.calendarCopies, "Queda para la próxima vez")

        XCTAssertNotNil(store.deleteEventWithUndo(dentist.id))
        await wait("Lo que se borra se quita") { store.calendarCopies.written.count == 1 }
        XCTAssertEqual(shelf.entries.map(\.title), ["Gimnasio"])

        store.copyEvents(to: .init(id: "casa", name: "Casa"), removing: true)
        await wait("Se muda") { store.calendarCopies.written.count == 1 && shelf.entries.isEmpty }
        XCTAssertEqual(home.entries.map(\.title), ["Gimnasio"])

        store.copyEvents(to: nil, removing: false)
        XCTAssertTrue(store.addEvent(event("Cena", at(3, 21))))
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(home.entries.map(\.title), ["Gimnasio"], "Al apagarlo, lo de allá queda como estaba")
    }

    /// Borrar algo, o pedir «Ocupado», mientras Focus todavía escribe: queda como lo dejó la persona, sin copias olvidadas.
    func testAChangeWhileCopyingIsNotLost() async {
        let shelf = ListShelf(), store = store(["trabajo": shelf]), dentist = event("Dentista", at(1, 16))
        shelf.delay = 0.3
        XCTAssertTrue(store.addEvent(dentist))
        XCTAssertTrue(store.addEvent(event("Gimnasio", at(2, 7))))
        store.copyEvents(to: work)
        await wait("Empieza a copiar") { store.isCopyingToCalendar }
        XCTAssertNotNil(store.deleteEventWithUndo(dentist.id))
        store.hideDetailsInCalendar(true)
        await wait("Termina con lo último") { !store.isCopyingToCalendar && shelf.entries.map(\.title) == ["Ocupado"] }
        XCTAssertEqual(store.calendarCopies.written.count, 1)
        XCTAssertTrue(store.calendarCopies.hidesDetails)
    }

    func testAProblemIsSaidAndGoesAway() async {
        let shelf = ListShelf(), store = store(["trabajo": shelf])
        XCTAssertTrue(store.addEvent(event("Dentista", at(1, 16))))
        store.copyEvents(to: .init(id: "borrado", name: "Uno que ya no está"))
        await wait("Se avisa") { store.calendarCopyProblem == .noCalendar }
        XCTAssertFalse(store.isCopyingToCalendar)
        store.copyEvents(to: work)
        await wait("Con otro funciona") { store.calendarCopies.written.count == 1 }
        XCTAssertNil(store.calendarCopyProblem)
    }

    func testEachAccountHasItsOwn() async {
        let shelf = ListShelf(), store = store(["trabajo": shelf])
        XCTAssertTrue(store.addEvent(event("Dentista", at(1, 16))))
        store.copyEvents(to: work)
        await wait("Se copia") { store.calendarCopies.written.count == 1 }
        store.clearAllLocalData()
        XCTAssertNil(store.calendarCopies.target)
        try? await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(shelf.entries.map(\.title), ["Dentista"], "Borrar los datos de Focus no borra la agenda de la persona")
    }
}

/// Lo que dura todo el día en el calendario del iPhone: se ve en su día, sin ocupar horas.
@MainActor
final class AllDayTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current
    private var today: Date { calendar.startOfDay(for: Date()) }

    override func setUp() {
        super.setUp()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }

    /// Como lo entrega el iPhone: desde la medianoche hasta un segundo antes de la otra.
    private func whole(_ title: String, _ first: Int, _ last: Int) -> FocusEvent {
        FocusEvent(title: title, startTime: day(first), endTime: day(last + 1).addingTimeInterval(-1), section: .personal, source: .apple, externalEventId: title)
    }

    func testEachOneIsInItsDays() {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.receiveSystemEventsForTesting([], allDay: [whole("Retiro de equipo", 1, 3), whole("Feriado", 0, 0)])
        XCTAssertEqual((-1...4).map { store.allDay(on: day($0)).map(\.title) }, [[], ["Feriado"], ["Retiro de equipo"], ["Retiro de equipo"], ["Retiro de equipo"], []])
        XCTAssertEqual(store.allDay(on: day(3).addingTimeInterval(23 * 3600)).count, 1, "A cualquier hora de ese día")
        XCTAssertTrue(store.eventsFor(date: day(1)).isEmpty, "No es una actividad con hora")
        XCTAssertEqual(AllDayLine.text(store.allDayEvents), "Todo el día: Retiro de equipo y 1 más")
        XCTAssertEqual(AllDayLine.text([whole("Feriado", 0, 0)]), "Todo el día: Feriado")
    }

    func testItCanBeTakenOutAndComesBack() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        let holiday = whole("Feriado", 1, 1)
        store.receiveSystemEventsForTesting([], allDay: [holiday])
        let receipt = try XCTUnwrap(store.deleteEventWithUndo(holiday.id))
        XCTAssertTrue(store.allDayEvents.isEmpty)
        XCTAssertTrue(store.undoEventDeletion(receipt))
        XCTAssertEqual(store.allDayEvents.map(\.title), ["Feriado"])
        XCTAssertTrue(store.events.isEmpty, "Nunca pasa a ser de Focus")
    }

    /// Con su permiso, el asistente sabe del feriado: desde hoy y por cuántos días. Sin él, no sale del iPhone.
    func testTheAssistantKnowsThemOnlyWithPermission() {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.receiveSystemEventsForTesting([], allDay: [whole("Feriado", 0, 0), whole("Viaje a Valdivia", -2, 1), whole("Retiro de equipo", 1, 3), whole("Ya pasó", -3, -2), whole("Visita", -1, 0)])
        store.settings.assistantUsesCalendar = nil
        XCTAssertTrue(store.allDayItems(now: day(0)).isEmpty)
        store.settings.assistantUsesCalendar = true
        let items = store.allDayItems(now: day(0).addingTimeInterval(9 * 3600)).sorted { $0.title < $1.title }
        XCTAssertEqual(items.map(\.title), ["Feriado", "Retiro de equipo", "Viaje a Valdivia", "Visita"])
        XCTAssertEqual([items.first?.text, items.last?.text], ["Dura todo el día", "Ya empezó y dura todo el día, hasta hoy"])
        for (item, last, start) in [(items[1], 3, "Dura"), (items[2], 1, "Ya empezó y dura")] {
            let text = item.text ?? "", names = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
            XCTAssertTrue(text.hasPrefix("\(start) todo el día, hasta el \(names[calendar.component(.weekday, from: day(last)) - 1]) \(calendar.component(.day, from: day(last))) de "), text)
        }
        XCTAssertEqual(items.map(\.date), [day(0), day(1), day(0), day(0)], "Lo que ya empezó cuenta desde hoy")
    }

    /// Van cuando la persona pregunta por sus planes o nombra el calendario, no con cada mensaje.
    func testTheyGoOnlyWhenTheyMatter() {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false), now = day(0).addingTimeInterval(9 * 3600)
        store.settings.assistantUsesCalendar = true
        store.receiveSystemEventsForTesting([], allDay: [whole("Retiro de equipo", 1, 3)])
        func sent(_ message: String) -> [String] { ConnectedContext.pick(store.allDayItems(now: now), for: ConnectedQuestion(message), now: now).map(\.title) }
        for asked in ["¿Qué tengo mañana?", "¿Qué hay en mi calendario?", "¿Cuándo es el retiro?"] { XCTAssertEqual(sent(asked), ["Retiro de equipo"], asked) }
        for other in ["Hola", "Gracias", "Ponme gimnasio a las 7"] { XCTAssertTrue(sent(other).isEmpty, other) }
        store.receiveSystemEventsForTesting([], allDay: [whole("Año Nuevo", 4, 4)])
        XCTAssertEqual(sent("¿Cuándo es el próximo feriado?"), ["Año Nuevo"], "En el calendario no dice «feriado»")
        for connector in [Connector.todoist, .reminders] {
            XCTAssertTrue(ConnectedQuestion("¿Qué tengo mañana en mi calendario?").couldUse(connector), "Nombrar el calendario no deja fuera las tareas")
            XCTAssertFalse(ConnectedQuestion("¿Qué correos tengo?").couldUse(connector))
        }
    }

    /// Un feriado no ocupa horas: el día sigue libre, y se dice sin contradecir la línea de arriba.
    func testAHolidayLeavesTheDayFree() {
        XCTAssertEqual(QuietDay.title(isOver: false, hasAllDay: true), "Hoy no tienes nada con hora")
        XCTAssertEqual(QuietDay.title(isOver: false), "Hoy tienes la agenda libre")
        XCTAssertEqual(QuietDay.title(isOver: true, hasAllDay: true), QuietDay.title(isOver: true), "Al final del día da lo mismo")
    }

    func testChangingAnInvitationKeepsNoTrace() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        var invitation = FocusEvent(title: "Comité", startTime: day(1).addingTimeInterval(36_000), endTime: day(1).addingTimeInterval(39_600), source: .apple, externalEventId: "comite")
        invitation.awaitsReply = true
        store.receiveSystemEventsForTesting([invitation])
        var changed = try XCTUnwrap(store.systemEvents.first)
        XCTAssertEqual(changed.awaitsReply, true)
        changed.title = "Comité largo"
        XCTAssertTrue(store.updateEvent(changed))
        XCTAssertNil(try XCTUnwrap(store.events.first).awaitsReply)
    }
}
