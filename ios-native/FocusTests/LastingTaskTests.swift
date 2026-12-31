import XCTest
@testable import Focus

/// «Hotel en La Serena, hasta el sábado 16», «Excursión, todo el día»: una actividad necesita hora, así que el asistente lo deja como
/// tarea con hasta cuándo en el nombre. Mientras dura no está atrasado, no se ofrece agendarlo en un rato libre, y al terminar deja Hoy.
@MainActor
final class LastingTaskTests: XCTestCase {
    private var directory: URL!
    private var calendar: Calendar!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("LastingTaskTests-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        calendar = Calendar.current
    }

    override func tearDownWithError() throws {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    private func date(_ day: Int, _ hour: Int = 0, month: Int = 1, year: Int = 2027) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }

    private func hotel() throws -> FocusTask { FocusTask(title: "Hotel en La Serena, hasta el sábado 16", dueDate: try date(9)) }

    func testItsNameSaysItsLastDay() throws {
        func last(_ title: String, _ due: Date?, time: Date? = nil) -> Date? { FocusTask(title: title, dueDate: due, dueTime: time).lastDay(calendar: calendar) }
        XCTAssertEqual(last("Hotel en La Serena, hasta el sábado 16", try date(9)), try date(16))
        XCTAssertEqual(last("Viaje, hasta el miércoles 3 de febrero", try date(28)), try date(3, month: 2))
        XCTAssertEqual(last("Vacaciones, hasta el domingo 3 de enero", try date(28, month: 12, year: 2026)), try date(3), "Pasa de un año a otro")
        XCTAssertEqual(last("Excursión, todo el día", try date(12)), try date(12))
        for (title, due, time) in [
            ("Comprar pan", try date(9), nil), ("Hotel en La Serena hasta el sábado 16", try date(9), nil),
            // Ese día no cae ahí: lo escribió la persona, o la tarea ya se movió a otra fecha.
            ("Hotel, hasta el lunes 16", try date(9), nil), ("Hotel, hasta el sábado 16", try date(17), nil), ("Hotel, hasta el sábado 32", try date(9), nil),
            ("Pan, leche y huevos", try date(9), nil), ("Hotel, hasta el sábado 16", nil, nil), ("Hotel, hasta el sábado 16", try date(9), try date(9, 15)),
        ] as [(String, Date?, Date?)] {
            XCTAssertNil(last(title, due, time: time), title)
        }
    }

    func testWhileItLastsItIsOfTodayAndNotLate() throws {
        let trip = try hotel(), study = FocusTask(title: "Estudiar química, hasta el sábado 16", dueDate: try date(9))
        func reasons(_ day: Int) throws -> [String?] {
            HomePriorityPlanner.makePlan(tasks: [trip, study], events: [], now: try date(day, 11), calendar: calendar).items.map(\.reason)
        }
        XCTAssertEqual(try reasons(8), [], "Todavía no empieza")
        XCTAssertEqual(try reasons(9), [nil, nil], "Empieza hoy: en Hoy no hace falta decirlo")
        XCTAssertEqual(try reasons(12), ["En curso", "En curso"]); XCTAssertEqual(try reasons(16), ["En curso", "En curso"], "Su último día también cuenta")
        XCTAssertEqual(try reasons(17), ["Atrasada"], "El viaje terminó; lo que había que estudiar sigue pendiente")
        XCTAssertTrue(trip.isForToday(try date(16, 11), calendar: calendar)); XCTAssertFalse(trip.isForToday(try date(17, 11), calendar: calendar))
        XCTAssertFalse(trip.isLate(try date(17, 11), calendar: calendar)); XCTAssertTrue(study.isLate(try date(17, 11), calendar: calendar))
        // En Tareas dice desde cuándo, y no «9 ene» en rojo.
        XCTAssertEqual(trip.dueLabel(today: try date(12)), "Desde el \(DateFormatters.shortDayMonth.string(from: try date(9)))")
        XCTAssertEqual(trip.dueLabel(today: try date(9)), "Hoy"); XCTAssertEqual(trip.dueLabel(today: try date(17)), DateFormatters.shortDayMonth.string(from: try date(9)))
    }

    func testFocusOffersNoHourForItNorToMoveIt() throws {
        let outing = FocusTask(title: "Excursión, todo el día", dueDate: try date(9)), bread = FocusTask(title: "Comprar pan", dueDate: try date(9))
        func kinds(_ tasks: [FocusTask], _ day: Int, _ hour: Int) throws -> [HilanteInitiative.Kind] {
            HilanteInitiativePlanner.candidates(tasks: tasks, events: [], now: try date(day, hour), calendar: calendar).map(\.kind)
                .filter { [.scheduleTask, .eveningWrap, .moveOverdue].contains($0) }
        }
        XCTAssertEqual(try kinds([bread], 9, 11), [.scheduleTask]); XCTAssertEqual(try kinds([bread], 9, 21), [.eveningWrap]); XCTAssertEqual(try kinds([bread], 10, 11), [.moveOverdue])
        for (day, hour) in [(9, 11), (9, 21), (12, 11), (12, 21), (17, 11)] {
            XCTAssertEqual(try kinds([try hotel(), outing], day, hour), [], "día \(day) a las \(hour)")
        }
        let morning = try date(8, 9), about = AboutMe([])
        func offered(_ task: FocusTask) -> Bool {
            FreeTime.days(events: [], tasks: [task], about: about, now: morning, calendar: calendar).contains { $0.gaps.contains { $0.task != nil } }
                || QuietDay.idea(tasks: [task], events: [], about: about, seen: [], now: morning, calendar: calendar) != nil
                || FocusStarterPlanner.starters(tasks: [task], events: [], unknown: nil, now: morning, calendar: calendar).contains { $0.id == "slot" }
        }
        XCTAssertTrue(offered(bread)); XCTAssertFalse(offered(try hotel())); XCTAssertFalse(offered(outing))
        // Tampoco cuenta como atrasado en el aviso de la mañana ni en «Ordenar mis tareas».
        let day = try date(12), next = try date(13)
        XCTAssertEqual(MorningSummary.overview(events: [], tasks: [try hotel(), outing, bread], from: day, day: day, nextDay: next, calendar: calendar).overdue, 1)
        XCTAssertFalse(FocusStarterPlanner.starters(tasks: [try hotel(), outing], events: [], unknown: nil, now: try date(12, 9), calendar: calendar).contains { $0.id == "tidy" })
    }

    /// «La excursión es de 9 a 18»: es la misma, y ya no dura todo el día. Quedaba dos veces en Hoy.
    func testWithItsHourItIsNoLongerWholeDay() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false), today = calendar.startOfDay(for: Date())
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: today)), after = try XCTUnwrap(calendar.date(byAdding: .day, value: 2, to: today))
        store.events = []; store.tasks = [FocusTask(title: "Excursión, todo el día", dueDate: tomorrow), FocusTask(title: "Paseo, todo el día", dueDate: tomorrow)]
        func tell(_ title: String, _ day: Date) {
            store.receiveNovaResult(NovaService.Result(reply: "", actions: [.addEvent(BackendEventCreate(title: title, timeString: "9:00 AM", endTimeString: "6:00 PM", dateString: NovaTimeFormatter.formatISODate(from: day),
                section: nil, icon: "event", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil, endSaid: true))], smartActionsBlocked: false, smartActionsMessage: nil,
                confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString), userText: "\(title) de 9 a 18")
        }
        tell("Excursión", tomorrow); tell("Paseo", after)
        XCTAssertEqual(store.events.count, 2)
        XCTAssertEqual(store.tasks.map(\.title), ["Excursión", "Paseo, todo el día"], "El paseo del otro día es otro")
        XCTAssertEqual(store.tasks.map(\.linkedEventId), [store.events.first { $0.title == "Excursión" }?.id, nil])
    }

    func testTheWidgetCountsItsDaysWithoutOpeningFocus() throws {
        let study = FocusTask(title: "Estudiar química, hasta el sábado 16", dueDate: try date(12)), trip = FocusTask(title: "Hotel, hasta el sábado 16", dueDate: try date(12))
        let snapshot = WidgetFeed.snapshot(events: [], tasks: [trip, study], owner: "prueba", name: nil, now: try date(12, 9), calendar: calendar)
        func shown(_ day: Int) throws -> [String] {
            WidgetPlanner.tasks(snapshot, completions: [], now: try date(day, 9), calendar: calendar).map { "\($0.task.title.prefix(5)) \($0.isOverdue)" }.sorted()
        }
        XCTAssertEqual(try shown(12), ["Estud false", "Hotel false"]); XCTAssertEqual(try shown(15), ["Estud false", "Hotel false"])
        XCTAssertEqual(try shown(17), ["Estud true"], "El viaje se va solo")
        // Lo que guardó una app anterior no trae esos datos, y se sigue leyendo.
        let old = #"{"id":"\#(UUID().uuidString)","title":"Pan","priority":1,"today":false}"#
        XCTAssertNil(try JSONDecoder().decode(WidgetSnapshot.Task.self, from: Data(old.utf8)).until)
    }
}
