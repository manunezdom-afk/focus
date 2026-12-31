import XCTest
@testable import Focus

/// Hoy sin nada en la agenda: qué idea se ofrece, qué se dice y a qué no se vuelve.
@MainActor
final class QuietDayTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current
    /// Un martes cualquiera: en un feriado no se ofrece nada.
    private lazy var today = calendar.startOfDay(for: calendar.date(from: DateComponents(year: 2027, month: 1, day: 12)) ?? Date())

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Quiet-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        NovaResponder.testReferenceDate = at(10)
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    /// Hoy a esa hora, o dentro de `days` días.
    private func at(_ hour: Double, _ days: Int = 0) -> Date {
        (calendar.date(byAdding: .day, value: days, to: today) ?? today).addingTimeInterval(hour * 3600)
    }

    private func makeStore() -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                            deleteEvent: { _, _ in }, deleteTask: { _, _ in }), restoreAccount: false, schedulesNotifications: false)
    }

    private func about(_ facts: (String, String)...) -> AboutMe {
        AboutMe(facts.map { NovaMemory(category: .schedulingRule, key: $0.0, value: $0.1) })
    }

    private func idea(_ tasks: [FocusTask], _ events: [FocusEvent] = [], about: AboutMe = AboutMe([]), now: Date? = nil) -> HilanteInitiative? {
        QuietDay.idea(tasks: tasks, events: events, about: about, seen: [], now: now ?? at(10), calendar: calendar)
    }

    // MARK: Qué avanzar

    func testATaskWithoutADateIsOfferedForTodayAndCanBeUndone() throws {
        let store = makeStore()
        XCTAssertTrue(store.addTask(FocusTask(title: "Ordenar las fotos", priority: .media, category: .algunDia)))
        let idea = try XCTUnwrap(store.quietDayProposals().first)
        guard case .scheduleTask(_, let start, let end) = idea.proposal else { return XCTFail("\(idea)") }
        XCTAssertTrue(calendar.isDate(start, inSameDayAs: at(0)))
        XCTAssertGreaterThan(start, at(10))
        XCTAssertEqual(end.timeIntervalSince(start), 45 * 60, "Lo que suele tomar ordenar")
        let decision = try XCTUnwrap(FocusDesk.decision(idea, tasks: store.tasks, events: [], goals: [], now: at(10)))
        XCTAssertEqual(decision.title, "Ordenar las fotos")
        XCTAssertEqual(decision.why, "No tiene fecha y ese rato lo tienes libre.")

        XCTAssertTrue(store.decide(idea, accepting: true))
        XCTAssertEqual(store.events.map(\.title), ["Ordenar las fotos"])
        XCTAssertEqual(store.events.first?.startTime, start)
        XCTAssertTrue(store.quietDayProposals().isEmpty, "Ya tiene su rato")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.quietDayProposals().map(\.id), [idea.id], "Al deshacer vuelve la misma, una sola vez")
    }

    func testItSaysWhenATaskWithoutADateIsFor() throws {
        for (category, why) in [(TaskCategory.hoy, "No tiene fecha"), (.semana, "Es para esta semana"), (.algunDia, "No tiene fecha")] {
            let task = FocusTask(title: "Ordenar las fotos", category: category)
            let decision = FocusDesk.decision(try XCTUnwrap(idea([task])), tasks: [task], events: [], goals: [], now: at(10), calendar: calendar)
            XCTAssertEqual(decision?.why, "\(why) y ese rato lo tienes libre.")
        }
    }

    func testWhatIsDueFirstGoesFirstAndARefusalIsRemembered() throws {
        let store = makeStore()
        XCTAssertTrue(store.addTask(FocusTask(title: "Ordenar las fotos", priority: .media)))
        XCTAssertTrue(store.addTask(FocusTask(title: "Renovar el pasaporte", priority: .media, dueDate: at(0, 4))))
        func offered(_ now: Date) -> FocusDesk.Decision? {
            store.quietDayProposals(now: now).first.flatMap { FocusDesk.decision($0, tasks: store.tasks, events: [], goals: [], now: now) }
        }
        let first = try XCTUnwrap(offered(at(10)))
        XCTAssertEqual(first.title, "Renovar el pasaporte")
        XCTAssertEqual(first.why, "Es para \(FocusStarterPlanner.dayName(at(0, 4), now: at(10), calendar: calendar)) y ese rato lo tienes libre.")
        XCTAssertTrue(store.decide(try XCTUnwrap(store.quietDayProposals().first), accepting: false))
        XCTAssertEqual(offered(at(10))?.title, "Ordenar las fotos")
        XCTAssertTrue(store.decide(try XCTUnwrap(store.quietDayProposals().first), accepting: false))
        XCTAssertNil(offered(at(10)))
        XCTAssertNil(offered(at(10, 1)), "A lo que dijo que no, mañana no se vuelve")
    }

    func testNoMoreThanThreeInADay() throws {
        let store = makeStore()
        for title in ["Uno", "Dos", "Tres", "Cuatro", "Cinco"] { XCTAssertTrue(store.addTask(FocusTask(title: title, priority: .media))) }
        for _ in 1...QuietDay.ideaLimit { XCTAssertTrue(store.decide(try XCTUnwrap(store.quietDayProposals().first), accepting: false)) }
        XCTAssertTrue(store.quietDayProposals().isEmpty)
        XCTAssertEqual(store.quietDayProposals(now: at(10, 1)).count, 1, "Mañana hay otra, de las que no rechazó")
    }

    func testWhatIsForTodayLateOrAlreadyPlannedIsNotAnIdea() {
        var done = FocusTask(title: "Leer")
        done.done = true
        let planned = FocusTask(title: "Llamar al banco")
        let event = FocusEvent(title: "Llamar al banco", startTime: at(12, 2), endTime: at(13, 2), linkedTaskIds: [planned.id])
        XCTAssertNil(idea([FocusTask(title: "Comprar pan", dueDate: at(0)), FocusTask(title: "Pagar la luz", dueDate: at(0, -1)), done, planned], [event]))
        XCTAssertNotNil(idea([FocusTask(title: "Ordenar las fotos")]))
    }

    func testNothingIsOfferedAtNightOrOnADayKeptFree() {
        let task = FocusTask(title: "Ordenar las fotos")
        XCTAssertNil(idea([task], now: at(22.5)), "Ya no queda un rato hoy")
        let today = ["domingos", "lunes", "martes", "miércoles", "jueves", "viernes", "sábados"][calendar.component(.weekday, from: at(10)) - 1]
        XCTAssertNil(idea([task], about: about(("libre_dia", "Prefieres dejar libres los \(today)"))))
    }

    func testModesAndSettingsAreRespected() {
        let store = makeStore()
        XCTAssertTrue(store.addTask(FocusTask(title: "Ordenar las fotos", priority: .media)))
        for kind in FocusMode.Kind.allCases {
            XCTAssertTrue(store.startMode(FocusMode(kind: kind, from: at(0), until: at(0, 3))))
            XCTAssertTrue(store.quietDayProposals().isEmpty, kind.rawValue)
            XCTAssertNotNil(store.endMode())
        }
        XCTAssertEqual(store.quietDayProposals().count, 1)
        store.updateSettings { $0.hilanteInitiativeEnabled = false }
        XCTAssertTrue(store.quietDayProposals().isEmpty, "Pidió que Focus no proponga")
    }

    func testWhatIsAlreadyListedIsNotOfferedAgain() {
        let task = UUID(), start = at(10)
        func offer(_ proposal: HilanteInitiative.Proposal) -> HilanteInitiative {
            HilanteInitiative(id: "x", kind: .scheduleTask, message: "", proposal: proposal, actionLabel: "", createdAt: start, status: .pending)
        }
        XCTAssertTrue(QuietDay.repeats(offer(.scheduleTask(taskID: task, start: start, end: start)), listed: [task]))
        XCTAssertFalse(QuietDay.repeats(offer(.scheduleTask(taskID: task, start: start, end: start)), listed: []))
        XCTAssertFalse(QuietDay.repeats(offer(.moveTasks(taskIDs: [task], to: start)), listed: [task]), "Mover varias es otra decisión")
    }

    // MARK: Lo que dice

    func testLookingForSomethingToDo() {
        let morning = QuietDay.outing(city: "Valparaíso", now: at(10), calendar: calendar)
        XCTAssertEqual(morning?.title, "Algo para hacer hoy")
        XCTAssertEqual(morning?.request, "Búscame algo para hacer hoy en Valparaíso, con horario y precio")
        let night = QuietDay.outing(city: nil, now: at(19), calendar: calendar)
        XCTAssertEqual(night?.title, "Algo para hacer esta noche")
        XCTAssertEqual(night?.request, "Búscame algo para hacer esta noche en ", "Sin ciudad, falta decirla")
        XCTAssertNil(QuietDay.outing(city: "Valparaíso", now: at(21), calendar: calendar), "Ya no alcanza a salir")
    }

    /// Con el día terminado, lo que se hizo hoy. Una sola cosa no es un resumen.
    func testADayThatEndedIsSummedUp() {
        var done = FocusTask(title: "Pagar la luz"), before = FocusTask(title: "Leer"), other = FocusTask(title: "Comprar pan")
        (done.done, done.doneAt, before.done, before.doneAt, other.done, other.doneAt) = (true, at(9), true, at(20, -1), true, at(11))
        let breakfast = FocusEvent(title: "Desayuno", startTime: at(8), endTime: at(9))
        let walk = FocusEvent(title: "Caminar", startTime: at(12), endTime: at(13), status: .done)
        let rest = [FocusEvent(title: "Cena", startTime: at(20), status: .cancelled), FocusEvent(title: "Agua", startTime: at(10), isReminder: true),
                    FocusEvent(title: "Despertar", startTime: at(7), alarm: true), FocusEvent(title: "Dentista", startTime: at(9, 1))]
        func recap(_ events: [FocusEvent], _ tasks: [FocusTask] = []) -> String? { QuietDay.recap(events: events + rest, tasks: tasks, now: at(21), calendar: calendar) }
        XCTAssertEqual(recap([breakfast, walk], [done, before]), "Tuviste 2 actividades y completaste una tarea.")
        XCTAssertEqual(recap([breakfast], [done, other]), "Tuviste una actividad y completaste 2 tareas.")
        XCTAssertEqual(recap([], [done, other]), "Completaste 2 tareas.")
        XCTAssertNil(recap([breakfast], [before]))
        XCTAssertNil(recap([]))
    }

    /// Un día libre se lee de un vistazo: solo se agrega lo que no se ve ya en la pantalla.
    func testWhatItSaysFitsTheDay() {
        func detail(priorities: Bool = false, mode: FocusMode.Kind? = nil, kept: Bool = false, blank: Bool = false, asks: Bool = true) -> String? {
            QuietDay.detail(hasPriorities: priorities, mode: mode, isKeptFree: kept, isBlank: blank, canAsk: asks)
        }
        XCTAssertEqual(QuietDay.title(isOver: false), "Hoy tienes la agenda libre")
        XCTAssertEqual(QuietDay.title(isOver: true), "Ya no te queda nada hoy")
        XCTAssertEqual(QuietDay.title(isOver: true, inSession: true), "Después no te queda nada hoy")
        // Con algo en «Lo importante», decir que no queda nada hoy no era verdad.
        XCTAssertEqual(QuietDay.title(isOver: true, hasPriorities: true), "Ya no te queda nada en la agenda")
        XCTAssertEqual(QuietDay.title(isOver: true, inSession: true, hasPriorities: true), "Después no te queda nada en la agenda")
        XCTAssertEqual(QuietDay.title(isOver: false, hasPriorities: true), "Hoy tienes la agenda libre")
        XCTAssertNil(detail())
        XCTAssertNil(detail(priorities: true), "«Lo importante» ya se ve debajo")
        XCTAssertEqual(detail(mode: .vacation), "Disfruta. Tus tareas y tus metas esperan.")
        XCTAssertEqual(detail(mode: .calm), "Con calma: nada te apura.")
        XCTAssertEqual(detail(kept: true), "Me pediste dejarte este día libre.")
        XCTAssertEqual(detail(asks: false), "Anota una idea, una tarea o un evento.")
        XCTAssertEqual(detail(blank: true), "Cuéntame qué tienes que hacer y lo ordeno contigo.")
        XCTAssertEqual(detail(kept: true, blank: true), "Me pediste dejarte este día libre.")
        func recap(priorities: Bool = false, mode: FocusMode.Kind? = nil) -> String? {
            QuietDay.detail(hasPriorities: priorities, mode: mode, isKeptFree: false, isBlank: false, canAsk: true, recap: "Tuviste 2 actividades.")
        }
        XCTAssertEqual(recap(), "Tuviste 2 actividades.")
        XCTAssertNil(recap(priorities: true), "Primero lo que falta")
        XCTAssertEqual(recap(mode: .vacation), "Disfruta. Tus tareas y tus metas esperan.")
    }

    /// El dibujo del día vacío: el sol sale, llega arriba a mediodía y se esconde; después, la luna hasta que amanece.
    func testTheSkyFollowsTheHour() {
        XCTAssertEqual([6.5, 13.5].map { QuietDay.sky(at: at($0), calendar: calendar).progress }, [0, 0.5])
        XCTAssertEqual([6.5, 13.5, 20.4, 20.5, 23, 0, 6.4].map { QuietDay.sky(at: at($0), calendar: calendar).isNight }, [false, false, false, true, true, true, true])
        let night = [20.5, 23, 0, 3, 6.4].map { QuietDay.sky(at: at($0), calendar: calendar).progress }
        XCTAssertEqual(night[0], 0)
        XCTAssertEqual(night, night.sorted(), "La luna no vuelve atrás a medianoche")
        for hour in stride(from: 0.0, to: 24, by: 0.25) { XCTAssertTrue((0...1).contains(QuietDay.sky(at: at(hour), calendar: calendar).progress), "\(hour)") }
    }

    /// Bajo el camino van sus horas, repartidas parejo, y en él queda marcado lo que ya pasó hoy.
    func testTheSkyHasItsHoursAndWhatAlreadyHappened() {
        for (now, isNight, hours) in [(at(10), false, [8, 12, 16, 20]), (at(22), true, [21, 0, 3, 6]), (at(3), true, [21, 0, 3, 6])] {
            let marks = QuietDay.hours(isNight: isNight, near: now, calendar: calendar)
            XCTAssertEqual(marks.map { calendar.component(.hour, from: $0) }, hours)
            let places = marks.map { QuietDay.sky(at: $0, calendar: calendar) }, steps = zip(places, places.dropFirst()).map { $1.progress - $0.progress }
            XCTAssertTrue(places.allSatisfy { $0.isNight == isNight }, "\(hours)")
            for step in steps { XCTAssertEqual(step, steps[0], accuracy: 0.001, "\(hours)") }
        }
        let breakfast = FocusEvent(title: "Desayuno", startTime: at(8), endTime: at(9)), class1 = FocusEvent(title: "Clase", startTime: at(11), status: .done)
        let rest = [FocusEvent(title: "Cena", startTime: at(20)), FocusEvent(title: "Ayer", startTime: at(9, -1)), FocusEvent(title: "Agua", startTime: at(9), isReminder: true),
                    FocusEvent(title: "Despertar", startTime: at(7), alarm: true), FocusEvent(title: "Gimnasio", startTime: at(10), status: .cancelled)]
        XCTAssertEqual(QuietDay.past([breakfast, class1] + rest, now: at(15), calendar: calendar), [at(8), at(11)])
    }

    /// Ya se le dijo que hoy no tiene nada: las sugerencias no lo repiten.
    func testTheStartersDoNotRepeatThatTheDayIsFree() {
        for hour in [9.0, 15] {
            func reasons(_ isFree: Bool) -> [String] {
                FocusStarterPlanner.starters(tasks: [FocusTask(title: "Ordenar las fotos")], events: [], unknown: nil, now: at(hour), calendar: calendar, isFree: isFree).map(\.reason)
            }
            XCTAssertTrue(reasons(false).contains("No tienes nada más agendado hoy."), "\(hour)")
            XCTAssertFalse(reasons(true).contains("No tienes nada más agendado hoy."), "\(hour)")
        }
    }
}
