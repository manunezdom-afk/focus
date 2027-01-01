import XCTest
@testable import Focus

/// De 22:00 a 4:00: lo que termina al otro día se guarda entero, y pasada la medianoche sigue en Hoy hasta que termina.
@MainActor
final class PastMidnightTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("PastMidnightTests-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    private func store() -> FocusDataStore {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.settings.novaMemoryEnabled = false
        return store
    }

    private func tell(_ store: FocusDataStore, _ text: String, _ actions: [BackendAction], proposed: [BackendAction] = []) {
        store.receiveNovaResult(NovaService.Result(reply: "Preparado.", actions: actions, smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
            shouldAskUser: false, mode: proposed.isEmpty ? .chatWithAction : .proposal, proposedActions: proposed, requestId: UUID().uuidString), userText: text)
    }

    private func party(_ day: Date, from: String = "10:00 PM", to: String? = "4:00 AM", said: Bool? = true, title: String = "Fiesta") -> BackendEventCreate {
        BackendEventCreate(title: title, timeString: from, endTimeString: to, dateString: NovaTimeFormatter.formatISODate(from: day), section: nil, icon: "event",
                           reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil, endSaid: said)
    }

    private func moment(_ day: Date, _ hour: Int, _ minute: Int = 0) throws -> Date { try XCTUnwrap(calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)) }
    private func after(_ days: Int, _ day: Date = Date()) throws -> Date { try XCTUnwrap(calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: day))) }

    func testTheEndIsCountedFromTheStart() throws {
        let day = try after(3), next = try after(4), ten = try moment(day, 22)
        XCTAssertEqual(NovaTimeFormatter.resolveEnd(timeString: "4:00 AM", after: ten), try moment(next, 4))
        XCTAssertEqual(NovaTimeFormatter.resolveEnd(timeString: "23:30", after: ten), try moment(day, 23, 30))
        XCTAssertEqual(NovaTimeFormatter.resolveEnd(timeString: "12:00 AM", after: ten), next, "Hasta las 12 de la noche")
        for wrong in ["10:00 PM", "25:99", "", nil] { XCTAssertNil(NovaTimeFormatter.resolveEnd(timeString: wrong, after: ten), wrong ?? "nil") }
    }

    func testItIsSavedWhole() throws {
        let store = store(), day = try after(3), next = try after(4)
        tell(store, "el jueves tengo fiesta de 10 de la noche a 4 de la mañana", [.addEvent(party(day))])
        let event = try XCTUnwrap(store.events.first)
        XCTAssertEqual([event.startTime, event.knownEnd], [try moment(day, 22), try moment(next, 4)])
        XCTAssertEqual(event.durationLabel, "6 h")
        // Dijo hasta cuándo en otro mensaje: el servidor lo comprobó, y no se pierde.
        tell(store, "ya, agéndalo", [.addEvent(party(day, from: "7:00 PM", to: "9:00 PM", title: "Ensayo"))])
        XCTAssertEqual(store.events.first { $0.title == "Ensayo" }?.knownEnd, try moment(day, 21))
        // El que nadie dijo sigue sin valer, y uno imposible tampoco.
        tell(store, "ya, agéndalo", [.addEvent(party(day, from: "5:00 PM", to: "6:00 PM", said: nil, title: "Dentista"))])
        XCTAssertNil(try XCTUnwrap(store.events.first { $0.title == "Dentista" }).knownEnd)
        tell(store, "clase de 10 a 9", [.addEvent(party(day, from: "10:00 AM", to: "9:00 AM", said: nil, title: "Clase"))])
        XCTAssertNil(try XCTUnwrap(store.events.first { $0.title == "Clase" }).knownEnd)
    }

    func testADateWithItsHourIsNotARange() {
        for text in ["dentista el viernes 1 a las 5", "quedó el lunes 4 a las 19:00", "el 31 a las 10", "el día 4 a las 11"] { XCTAssertFalse(NovaActionNormalizer.userMentionedExplicitEndTime(in: text), text) }
        for text in ["clase 5 a 7", "clase el viernes 5 a 7", "turno 8 a 20", "5 a las 7 clase", "el viernes 1 de 5 a 7"] { XCTAssertTrue(NovaActionNormalizer.userMentionedExplicitEndTime(in: text), text) }
    }

    func testChangingWhenItEnds() throws {
        let store = store(), day = try after(3), next = try after(4)
        let event = FocusEvent(title: "Fiesta", startTime: try moment(day, 22), endTime: try moment(next, 3), section: .personal)
        store.addEvent(event)
        func edit(_ time: String?, _ end: String?) -> BackendAction {
            .editEvent(id: event.id.uuidString, updates: BackendEventUpdates(title: nil, timeString: time, endTimeString: end, dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil))
        }
        tell(store, "la fiesta termina a las 5 al final", [edit(nil, "5:00 AM")])
        XCTAssertEqual([store.events[0].startTime, store.events[0].knownEnd], [try moment(day, 22), try moment(next, 5)])
        // Correrla conserva lo que dura, y ponerle un término antes de la medianoche la deja en su día.
        tell(store, "mejor a las 11", [edit("11:00 PM", nil)])
        XCTAssertEqual([store.events[0].startTime, store.events[0].knownEnd], [try moment(day, 23), try moment(next, 6)])
        tell(store, "termina a las 11 y media", [edit(nil, "11:30 PM")])
        XCTAssertEqual(store.events[0].knownEnd, try moment(day, 23, 30))
    }

    func testTheProposalSaysWhatWillBeSaved() throws {
        let store = store(), day = try after(3), next = try after(4)
        let work = FocusEvent(title: "Trabajo", startTime: try moment(day, 20), endTime: try moment(day, 23), section: .foco)
        store.addEvent(work)
        let actions: [BackendAction] = [.addEvent(party(day, said: nil)), .editEvent(id: work.id.uuidString, updates: BackendEventUpdates(title: nil, timeString: nil,
            endTimeString: "2:00 AM", dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil))]
        XCTAssertEqual(store.proposalLines(for: actions).map(\.end), [try moment(next, 4), try moment(next, 2)])
        tell(store, "ordéname el jueves", [], proposed: actions)
        store.confirmNovaProposal()
        XCTAssertEqual(store.events.first { $0.title == "Fiesta" }?.knownEnd, try moment(next, 4))
        XCTAssertEqual(store.events.first { $0.id == work.id }?.knownEnd, try moment(next, 2))
    }

    /// «Todos los viernes turno de noche de 22 a 6»: cada vez termina el sábado.
    func testEveryNightShiftEndsTheNextDay() throws {
        let store = store(), day = try after(3)
        let weekday = calendar.component(.weekday, from: day)
        let every = BackendRecurrence(pattern: "weekly", weekday: weekday - 1, count: nil, startDate: NovaTimeFormatter.formatISODate(from: day))
        tell(store, "turno de noche de 22 a 6 todas las semanas", [.addRecurringEvent(party(day, to: "6:00 AM", title: "Turno de noche"), every)])
        let shifts = store.events.sorted { $0.startTime < $1.startTime }
        XCTAssertGreaterThan(shifts.count, 3)
        for shift in shifts {
            let end = try XCTUnwrap(shift.knownEnd)
            XCTAssertEqual(calendar.dateComponents([.hour, .minute], from: end), DateComponents(hour: 6, minute: 0))
            XCTAssertEqual(calendar.days(from: shift.startTime, to: end), 1)
        }
    }

    func testAfterMidnightItIsStillToday() throws {
        let store = store(), today = try after(0), yesterday = try after(-1), tomorrow = try after(1)
        let party = FocusEvent(title: "Fiesta", startTime: try moment(yesterday, 22), endTime: try moment(today, 4), section: .personal)
        let call = FocusEvent(title: "Llamar a Leo", startTime: try moment(yesterday, 23), isReminder: true)
        let trip = FocusEvent(title: "Viaje", startTime: try moment(try after(-3), 9), endTime: try moment(try after(2), 9), section: .personal)
        let lunch = FocusEvent(title: "Almuerzo", startTime: try moment(today, 14), section: .personal)
        for event in [party, call, trip, lunch] { store.addEvent(event) }
        func titles(_ hour: Int, _ minute: Int = 0) throws -> [String] {
            NovaResponder.testReferenceDate = try moment(today, hour, minute)
            return store.eventsFor(date: NovaResponder.referenceNow).map(\.title)
        }
        XCTAssertEqual(try titles(0, 40), ["Fiesta", "Almuerzo"], "Lo de varios días y los avisos de anoche no")
        let now = NovaResponder.referenceNow
        XCTAssertEqual(HomePriorityPlanner.agenda(store.eventsFor(date: now), now: now).map(\.title), ["Fiesta", "Almuerzo"])
        XCTAssertEqual(EventCountdown(party, now: now).left, "Quedan 3 h 20 min")
        XCTAssertEqual(store.eventsFor(date: yesterday).map(\.title), ["Fiesta", "Llamar a Leo"], "Sigue en su día, en Agenda")
        XCTAssertEqual(store.eventsFor(date: tomorrow).map(\.title), [])
        // Terminada, ya no es de hoy.
        XCTAssertEqual(try titles(4, 1), ["Almuerzo"])
    }

    /// A las 00:30, «ya me tomé la pastilla» es la de anoche: la app la manda. Y no manda lo que quedó atrás de otros días.
    func testLastNightTravelsUntilFive() throws {
        let today = try after(0), yesterday = try after(-1), pill = UUID()
        func taken(_ day: Date) throws -> FocusEvent { FocusEvent(title: "Pastilla", startTime: try moment(day, 21), isReminder: true, seriesID: pill) }
        let call = FocusEvent(title: "Llamar a Leo", startTime: try moment(yesterday, 20), isReminder: true)
        let class1 = FocusEvent(title: "Clase", startTime: try moment(yesterday, 9), section: .estudio)
        let done = FocusEvent(title: "Yoga", startTime: try moment(yesterday, 19), section: .personal, status: .done)
        let work = FocusEvent(title: "Cena de trabajo", startTime: try moment(yesterday, 20), section: .reunion, source: .apple)
        let dentist = FocusEvent(title: "Dentista", startTime: try moment(today, 17), section: .personal)
        let events = try (-2...20).map { try taken(try after($0)) } + [call, class1, done, work, dentist]
        func sent(_ hour: Int, discussed: Set<UUID> = []) throws -> [FocusEvent] { FocusDataStore.agendaToSend(events, discussed: discussed, now: try moment(today, hour, 30)) }
        func before(_ hour: Int) throws -> [String] { try sent(hour).filter { $0.startTime < today }.map(\.title) }
        XCTAssertEqual(try before(0), ["Llamar a Leo", "Pastilla"])
        XCTAssertEqual([try before(4), try before(5), try before(9)], [["Llamar a Leo", "Pastilla"], [], []])
        // La de anoche no le quita el lugar a ninguna de las que vienen.
        XCTAssertEqual(try sent(0).filter { $0.title == "Pastilla" && $0.startTime >= today }.count, 14)
        XCTAssertEqual(try sent(9).filter { $0.title == "Pastilla" }.count, 14)
        // De lo que se venía hablando, siempre.
        XCTAssertEqual(try sent(9, discussed: [class1.id]).filter { $0.startTime < today }.map(\.title), ["Clase"])
    }

    func testWhatIDidTodayLooksAtTheDayThatEnded() throws {
        let today = try after(0), yesterday = try after(-1)
        func asked(_ hour: Int) throws -> DateInterval? { PastQuestion("¿Qué hice hoy?", now: try moment(today, hour, 30))?.range }
        XCTAssertEqual(try asked(0), DateInterval(start: yesterday, end: try moment(today, 0, 30)))
        XCTAssertEqual(try asked(9), DateInterval(start: today, end: try moment(today, 9, 30)))
    }

    /// En el widget y en la pantalla de bloqueo sigue siendo lo de ahora, con su término del otro día.
    func testTheCardAndTheWidgetCountUntilItEnds() throws {
        let today = try after(0), yesterday = try after(-1), end = try moment(today, 4)
        let party = FocusEvent(title: "Fiesta", startTime: try moment(yesterday, 22), endTime: end, section: .personal)
        let lunch = FocusEvent(title: "Almuerzo", startTime: try moment(today, 14), endTime: try moment(today, 15), section: .personal)
        let now = try moment(today, 0, 40), state = DayActivityPlan.states(WidgetFeed.activity([party, lunch]), now: now)
        let live = try XCTUnwrap(state.live?.now)
        XCTAssertEqual([live.title, state.later?.now.title], ["Fiesta", "Almuerzo"])
        XCTAssertEqual(DayActivityPlan.phase(of: live, at: now), .ongoing)
        XCTAssertEqual(DayActivityPlan.staleDate(try XCTUnwrap(state.live), now: now), end)
        XCTAssertEqual(DayActivityText.when(try XCTUnwrap(state.live), .ongoing, at: now), "Ahora · hasta las " + DayActivityText.hands(end))
        XCTAssertEqual(DayActivityPlan.phase(of: live, at: end), .finished)
        let shown = WidgetFeed.snapshot(events: [party, lunch], tasks: [], owner: "prueba", name: nil, now: now, calendar: calendar).events
        XCTAssertEqual(shown.map(\.title), ["Fiesta", "Almuerzo"]); XCTAssertEqual(shown.first?.end, end)
        XCTAssertEqual(WidgetFeed.snapshot(events: [party, lunch], tasks: [], owner: "prueba", name: nil, now: try moment(today, 9), calendar: calendar).events.count, 2, "Termina hoy: el widget la deja pasar sola")
    }

    /// En la ficha, a mano: las 4:00 del día en que empieza a las 22:00 son las del siguiente.
    func testByHandItIsOneTap() throws {
        let day = try after(3), next = try after(4)
        XCTAssertEqual(NuevoEventoSheet.nextDay(try moment(day, 4), after: try moment(day, 22)), try moment(next, 4))
        XCTAssertNil(NuevoEventoSheet.nextDay(try moment(day, 23), after: try moment(day, 22)), "Ya termina después")
        XCTAssertNil(NuevoEventoSheet.nextDay(try moment(day, 22), after: try moment(day, 22)), "Un día entero no")
        XCTAssertNil(NuevoEventoSheet.nextDay(try moment(day, 4), after: try moment(next, 22)), "Es de otro día: la fecha está mal")
    }

    /// Su tarea no aparece «Atrasada» mientras la fiesta sigue.
    func testItsTaskIsNotLateWhileItLasts() throws {
        let today = try after(0), yesterday = try after(-1)
        let task = FocusTask(title: "Turno de noche", dueDate: yesterday)
        let shift = FocusEvent(title: "Turno de noche", startTime: try moment(yesterday, 22), endTime: try moment(today, 6), section: .foco, linkedTaskIds: [task.id])
        var linked = task
        linked.linkedEventId = shift.id
        func shown(_ hour: Int) throws -> Int { HomePriorityPlanner.makePlan(tasks: [linked], events: [shift], now: try moment(today, hour)).items.count }
        XCTAssertEqual([try shown(1), try shown(7)], [0, 1])
    }

    func testTheMorningGreetingDoesNotCountLastNight() throws {
        let today = try after(0), yesterday = try after(-1), now = try moment(today, 7)
        let shift = FocusEvent(title: "Turno de noche", startTime: try moment(yesterday, 22), endTime: try moment(today, 8), section: .foco)
        let class1 = FocusEvent(title: "Clase", startTime: try moment(today, 11), section: .estudio)
        let said = HilanteInitiativePlanner.candidates(tasks: [], events: [shift, class1], now: now).map(\.message)
        XCTAssertTrue(said.contains { $0.contains("Hoy tienes 1 compromiso.") && $0.contains("«Clase»") }, said.joined(separator: " | "))
    }
}
