import XCTest
@testable import Focus

@MainActor
final class HomePriorityTests: XCTestCase {
    private var directory: URL!
    private var calendar: Calendar!
    private var now: Date!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("HomePriorityTests-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        FocusLocalStore.activateAccount(nil)
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Santiago"))
        now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 9, day: 9, hour: 14)))
    }

    override func tearDownWithError() throws {
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        FocusLocalStore.activateAccount(nil)
        try? FileManager.default.removeItem(at: directory)
    }

    func testPrioritizesUrgencyTodayAndHighWithoutFillingArbitraryTasks() throws {
        let yesterday = try date(day: 8)
        let today = try date(day: 9)
        let tomorrow = try date(day: 10)
        let dueAtFive = try date(day: 9, hour: 17)
        let overdue = FocusTask(title: "Atrasada", priority: .baja, category: .semana, dueDate: yesterday)
        let dueToday = FocusTask(title: "Entrega de hoy", priority: .media, category: .hoy, dueDate: today, dueTime: dueAtFive)
        let high = FocusTask(title: "Llamada importante", priority: .alta, category: .algunDia)
        let withoutDay = FocusTask(title: "Ordenar notas", priority: .media, category: .hoy)
        let someday = FocusTask(title: "Leer algún día", priority: .media, category: .algunDia)
        let futureHigh = FocusTask(title: "Importante pero futura", priority: .alta, category: .semana, dueDate: tomorrow)
        let done = FocusTask(title: "Ya hecha", done: true, priority: .alta, category: .hoy)

        let plan = HomePriorityPlanner.makePlan(
            tasks: [someday, withoutDay, high, dueToday, overdue, futureHigh, done],
            events: [], now: now, calendar: calendar, limit: 3
        )

        XCTAssertEqual(taskTitles(in: plan), ["Atrasada", "Entrega de hoy", "Llamada importante"])
        XCTAssertEqual(plan.totalTaskCount, 3)
        XCTAssertEqual(plan.hiddenTaskCount, 0, "Lo que nadie fechó no espera escondido en Hoy: está en Tareas")
        XCTAssertFalse(plan.items.contains { $0.taskID == someday.id || $0.taskID == futureHigh.id || $0.taskID == done.id })
        // La hora, con el reloj del iPhone: la misma que dice la tarea en Tareas.
        XCTAssertEqual(plan.items.map(\.reason), ["Atrasada", clock(dueAtFive), "Prioridad alta"])
    }

    func testMergesOverdueReminderAndDoesNotRepeatTaskAlreadyInTodaysAgenda() throws {
        let linkedTask = FocusTask(title: "Preparar reunión", priority: .alta, category: .hoy, linkedEventId: UUID())
        let meeting = FocusEvent(
            id: try XCTUnwrap(linkedTask.linkedEventId),
            title: "Preparar reunión",
            startTime: try date(day: 9, hour: 16),
            endTime: try date(day: 9, hour: 17)
        )
        let reminder = FocusEvent(
            title: "Enviar documento",
            startTime: try date(day: 9, hour: 12),
            isReminder: true
        )
        let independent = FocusTask(title: "Responder correo", priority: .alta, category: .hoy)

        let plan = HomePriorityPlanner.makePlan(
            tasks: [linkedTask, independent], events: [meeting, reminder],
            now: now, calendar: calendar
        )

        XCTAssertEqual(plan.items.count, 2)
        guard case .reminder(let first) = plan.items[0].content else {
            return XCTFail("El aviso vencido debe encabezar la selección")
        }
        XCTAssertEqual(first.id, reminder.id)
        XCTAssertEqual(taskTitles(in: plan), ["Responder correo"])
        XCTAssertFalse(plan.items.contains { $0.taskID == linkedTask.id })
    }

    func testTodaysTimedDeadlineStaysVisibleAboveThreeTasksWithoutAnHour() throws {
        let today = try date(day: 9)
        let deadline = FocusTask(title: "Entregar informe", dueDate: today,
                                 dueTime: now.addingTimeInterval(15 * 60))
        let flexible = [
            FocusTask(title: "Archivar", priority: .baja, dueDate: today),
            FocusTask(title: "Comprar", priority: .media, dueDate: today),
            FocusTask(title: "Revisar", priority: .alta, dueDate: today)
        ]
        let tasks = flexible + [deadline]
        let plan = HomePriorityPlanner.makePlan(tasks: tasks, events: [], now: now, calendar: calendar)

        XCTAssertEqual(taskTitles(in: plan), ["Entregar informe", "Revisar", "Comprar"])
        XCTAssertEqual(plan.hiddenTaskCount, 1)
        XCTAssertEqual(HomePriorityPlanner.visibleTaskIDs(tasks, now: now, timezone: calendar.timeZone),
                       Set(plan.items.compactMap(\.taskID)))
    }

    func testPendingTaskReturnsAfterItsAgendaBlockEnds() throws {
        let start = try date(day: 9, hour: 13)
        let end = try date(day: 9, hour: 15)
        let block = FocusEvent(title: "Preparar informe", startTime: start, endTime: end)
        let task = FocusTask(title: "Preparar informe", priority: .alta, linkedEventId: block.id)

        let during = HomePriorityPlanner.makePlan(tasks: [task], events: [block], now: now, calendar: calendar)
        XCTAssertTrue(during.items.isEmpty)
        let after = HomePriorityPlanner.makePlan(tasks: [task], events: [block],
                                                 now: end.addingTimeInterval(60), calendar: calendar)
        XCTAssertEqual(after.items.compactMap(\.taskID), [task.id])
    }

    /// Hoy es hoy: el aviso de ayer se ve en su día, en Agenda. Su tarea sigue por hacer.
    func testAReminderFromYesterdayLeavesAndItsTaskStays() throws {
        let reminder = FocusEvent(title: "Llamar", startTime: try date(day: 8, hour: 16), isReminder: true)
        let task = FocusTask(title: "Llamar", priority: .alta, linkedEventId: reminder.id)
        let plan = HomePriorityPlanner.makePlan(tasks: [task], events: [reminder], now: now, calendar: calendar)

        XCTAssertEqual(plan.totalReminderCount, 0)
        XCTAssertEqual(plan.items.map(\.taskID), [task.id])
    }

    /// Quien no marca sus avisos veía siempre los más viejos, y los de hoy no aparecían.
    func testOnlyTheRemindersOfTodayAreImportant() throws {
        func reminder(_ title: String, _ day: Int, _ hour: Int) throws -> FocusEvent {
            FocusEvent(title: title, startTime: try date(day: day, hour: hour), isReminder: true)
        }
        let old = try reminder("Pagar la luz", 2, 10), recent = try reminder("Llamar al banco", 8, 10)
        let today = try reminder("Sacar la ropa", 9, 13)
        let pills = try (3...9).map { try reminder("Pastilla", $0, 8) }
        let plan = HomePriorityPlanner.makePlan(tasks: [], events: pills + [old, recent, today], now: now, calendar: calendar)
        let shown = plan.items.compactMap { item -> UUID? in if case .reminder(let event) = item.content { event.id } else { nil } }
        XCTAssertEqual(shown, [pills[6].id, today.id])
        XCTAssertEqual(plan.totalReminderCount, 2)
        XCTAssertEqual(plan.hiddenReminderCount, 0)
    }

    /// A las 7:27, «Estudiar» de las 7:10 seguía arriba y tapaba el fútbol de las 7:30.
    func testAnActivityWithoutAnEndMakesRoomForTheNextOne() throws {
        let start = try date(day: 9, hour: 19)
        func at(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }
        func event(_ title: String, _ minutes: Double, ends: Double? = nil, reminder: Bool = false) -> FocusEvent {
            FocusEvent(title: title, startTime: at(minutes), endTime: at(ends ?? minutes + 5), isReminder: reminder, inferredDuration: ends == nil)
        }
        func shown(_ events: [FocusEvent], at minutes: Double) -> [String] {
            HomePriorityPlanner.agenda(events, now: at(minutes)).map(\.title)
        }
        let study = event("Estudiar", 10), football = event("Fútbol", 30)
        XCTAssertEqual(shown([study, football], at: 5), ["Estudiar", "Fútbol"])
        XCTAssertEqual(shown([study, football], at: 20), ["Estudiar", "Fútbol"], "Acaba de empezar")
        XCTAssertEqual(shown([study, football], at: 27), ["Fútbol"])
        XCTAssertEqual(shown([study, event("Cena", 18)], at: 18), ["Cena"], "Al empezar lo siguiente, lo anterior terminó")
        XCTAssertEqual(shown([study], at: 60), ["Estudiar"], "Sola, cuenta una hora")
        XCTAssertEqual(shown([study, event("Cine", 120)], at: 60), ["Estudiar", "Cine"], "Lo siguiente está lejos")
        XCTAssertEqual(shown([event("Clase", 10, ends: 90), football], at: 27), ["Clase", "Fútbol"], "Con término, manda el término")
        XCTAssertEqual(shown([study, event("Tomar agua", 30, reminder: true)], at: 27), ["Estudiar", "Tomar agua"], "Un recordatorio no ocupa un rato")
        XCTAssertEqual(shown([study, event("Llamar", 10)], at: 27), ["Estudiar", "Llamar"], "Las dos a la vez")
        // Su tarea no se pierde: vuelve a Lo importante cuando el evento sale de Hoy.
        let task = FocusTask(title: "Estudiar", priority: .alta, linkedEventId: study.id)
        func tasks(at minutes: Double) -> Int {
            HomePriorityPlanner.makePlan(tasks: [task], events: [study, football], now: at(minutes), calendar: calendar).items.count
        }
        XCTAssertEqual([tasks(at: 20), tasks(at: 27)], [0, 1])
    }

    /// Sin hora de término se guardan cinco minutos de relleno: a los cinco minutos desaparecía de Hoy.
    func testAnActivityWithoutAnEndLastsAnHour() throws {
        let start = try date(day: 9, hour: 13)
        let filler = FocusEvent(title: "Dentista", startTime: start, endTime: start.addingTimeInterval(300), inferredDuration: true)
        let open = FocusEvent(title: "Dentista", startTime: start)
        let real = FocusEvent(title: "Dentista", startTime: start, endTime: start.addingTimeInterval(300))
        XCTAssertEqual([filler, open, real].map { $0.lastsUntil.timeIntervalSince(start) }, [3600, 3600, 300])
        let task = FocusTask(title: "Ir al dentista", priority: .alta, linkedEventId: filler.id)
        XCTAssertTrue(HomePriorityPlanner.makePlan(tasks: [task], events: [filler], now: start.addingTimeInterval(1800), calendar: calendar).items.isEmpty)
    }

    func testRecommendationAppearsOnlyWhenCurrentUsefulAndNotDuplicated() throws {
        let currentHigh = NovaSuggestion(
            title: "Deja aire antes de la reunión", detail: "Dos bloques están pegados.",
            kind: .break_, priority: .high, suggestedAction: "Reservar una pausa",
            createdAt: try date(day: 9, hour: 13)
        )
        let currentNormal = NovaSuggestion(
            title: "Tienes un hueco", detail: "Hay noventa minutos libres.",
            kind: .schedule, suggestedAction: "Usar el hueco",
            createdAt: try date(day: 9, hour: 12)
        )
        let stale = NovaSuggestion(
            title: "Ayer", detail: "Ya no aplica.", kind: .prep, priority: .high,
            suggestedAction: "Preparar ayer", createdAt: try date(day: 8, hour: 12)
        )
        let task = FocusTask(title: "Pendiente prioritario", priority: .alta, category: .hoy)

        let busyPlan = HomePriorityPlanner.makePlan(
            tasks: [task], events: [], suggestions: [currentNormal, stale, currentHigh],
            now: now, calendar: calendar
        )
        XCTAssertEqual(busyPlan.recommendation?.id, currentHigh.id)

        let quietPlan = HomePriorityPlanner.makePlan(
            tasks: [], events: [], suggestions: [currentNormal, stale],
            now: now, calendar: calendar
        )
        XCTAssertEqual(quietPlan.recommendation?.id, currentNormal.id)

        let duplicate = NovaSuggestion(
            title: "Duplicada", detail: "No debe repetirse.", kind: .task, priority: .high,
            suggestedAction: "Pendiente prioritario", createdAt: try date(day: 9, hour: 13)
        )
        let duplicatePlan = HomePriorityPlanner.makePlan(
            tasks: [task], events: [], suggestions: [duplicate], now: now, calendar: calendar
        )
        XCTAssertNil(duplicatePlan.recommendation)
    }

    func testVisibleMembershipUsesTheSameThreeItemsAsHome() throws {
        let today = try date(day: 9)
        let tasks = (0..<5).map { index in
            FocusTask(title: "Pendiente \(index)", priority: .media, category: .hoy, dueDate: today)
        }
        let plan = HomePriorityPlanner.makePlan(tasks: tasks, events: [], now: now, calendar: calendar)
        let ids = HomePriorityPlanner.visibleTaskIDs(tasks, now: now, timezone: calendar.timeZone)

        XCTAssertEqual(ids, Set(plan.items.compactMap(\.taskID)))
        XCTAssertEqual(ids.count, 3)
        XCTAssertEqual(plan.hiddenTaskCount, 2)
    }

    func testCompletionPersistsAndRemovesTaskFromHomeAfterRestart() {
        let task = FocusTask(title: "Persistente", priority: .alta, category: .hoy)
        var store: FocusDataStore? = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store?.events = []
        store?.tasks = []
        store?.settings.notificationsEnabled = false
        XCTAssertTrue(store?.addTask(task) == true)
        XCTAssertTrue(store?.toggleTask(task.id) == true)
        FocusLocalStore.flush()
        store = nil

        let restored = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        let persisted = restored.tasks.first { $0.id == task.id }
        XCTAssertEqual(persisted?.done, true)
        let plan = HomePriorityPlanner.makePlan(tasks: restored.tasks, events: restored.events, now: now, calendar: calendar)
        XCTAssertFalse(plan.items.contains { $0.taskID == task.id })
    }

    /// «Me siguen saliendo en Hoy mis tareas»: una tarea sin fecha quedaba ahí para siempre, como «Elegida para hoy».
    func testATaskWithoutADateLivesInTasksAndNotInToday() throws {
        let today = try date(day: 9)
        let mine = [FocusTask(title: "Pintar la reja"), FocusTask(title: "Regar las plantas", category: .hoy), FocusTask(title: "Renovar el pasaporte", category: .semana),
                    FocusTask(title: "Comprar pan", dueDate: today), FocusTask(title: "Pagar la luz", dueDate: try date(day: 7)), FocusTask(title: "Taller", dueDate: try date(day: 10))]
        for day in [9, 9 + 5] {
            let plan = HomePriorityPlanner.makePlan(tasks: mine, events: [], now: try date(day: day, hour: 10), calendar: calendar, limit: 10)
            XCTAssertEqual(Set(taskTitles(in: plan)), day == 9 ? ["Comprar pan", "Pagar la luz"] : ["Comprar pan", "Pagar la luz", "Taller"], "Ningún otro día vuelve lo que no tiene fecha")
        }
        XCTAssertEqual(mine.map { $0.isForToday(now, calendar: calendar) }, [false, false, false, true, true, false])
    }

    /// Lo que espera un lugar sí es de hoy, y dice cuál.
    func testWhatWaitsForAPlaceSaysWhich() throws {
        let clothes = FocusTask(title: "Sacar la ropa", category: .algunDia), other = FocusTask(title: "Ordenar", category: .algunDia)
        let plan = HomePriorityPlanner.makePlan(tasks: [other, clothes], events: [], placed: [clothes.id: "Al llegar a tu casa"], now: now, calendar: calendar)
        XCTAssertEqual(plan.items.map(\.taskID), [clothes.id])
        XCTAssertEqual(plan.items.map(\.reason), ["Al llegar a tu casa"])
    }

    /// La hora se guarda con su fecha: con la de antes, lo que se pasaba a hoy nacía «Venció a las 18:00».
    func testATaskMovedToAnotherDayTakesItsHourWithIt() throws {
        var task = FocusTask(title: "Llamar", dueDate: try date(day: 7), dueTime: try date(day: 7, hour: 18))
        XCTAssertEqual(HomePriorityPlanner.makePlan(tasks: [task], events: [], now: now, calendar: calendar).items.map(\.reason), ["Atrasada"])
        task.move(to: now, calendar: calendar)
        XCTAssertEqual(task.dueDate, try date(day: 9))
        XCTAssertEqual(task.dueTime, try date(day: 9, hour: 18))
        XCTAssertEqual(HomePriorityPlanner.makePlan(tasks: [task], events: [], now: now, calendar: calendar).items.map(\.reason), [clock(try date(day: 9, hour: 18))], "Está en Hoy: basta la hora")
        // Las que quedaron con la fecha vieja en la hora también se leen bien.
        task.dueTime = try date(day: 3, hour: 18)
        XCTAssertEqual(HomePriorityPlanner.makePlan(tasks: [task], events: [], now: now, calendar: calendar).items.map(\.tone), [.today])
        task = FocusTask(title: "Sin hora")
        task.move(to: try date(day: 10, hour: 15), calendar: calendar)
        XCTAssertEqual([task.dueDate, task.dueTime], [try date(day: 10), nil])
    }

    /// Con un gesto pasa a hoy o a mañana, y se puede volver atrás.
    func testAGestureMovesATaskAndItCanBeUndone() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.events = []; store.tasks = []
        store.settings.notificationsEnabled = false
        let real = Calendar.current, today = real.startOfDay(for: Date()), tomorrow = try XCTUnwrap(real.date(byAdding: .day, value: 1, to: today))
        let task = FocusTask(title: "Ordenar las fotos", category: .algunDia)
        XCTAssertTrue(store.addTask(task))
        XCTAssertTrue(store.pendingTodayTasks.isEmpty)

        XCTAssertTrue(store.planTask(task.id, on: today))
        XCTAssertEqual(store.pendingTodayTasks.map(\.id), [task.id])
        XCTAssertEqual(store.pendingChange?.text, "«Ordenar las fotos» quedó para hoy")
        XCTAssertTrue(store.planTask(task.id, on: tomorrow))
        XCTAssertEqual(store.tasks.first?.dueDate, tomorrow)
        XCTAssertEqual(store.pendingChange?.text, "«Ordenar las fotos» quedó para mañana")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.tasks.first?.dueDate, today, "Vuelve a como estaba justo antes")

        XCTAssertTrue(store.toggleTask(task.id))
        XCTAssertFalse(store.planTask(task.id, on: tomorrow), "Lo hecho no se mueve")
    }

    private func clock(_ date: Date) -> String { NotificationCopy.clock(date, timeZone: calendar.timeZone) }

    /// «Venció a la 1:00», «Venció a las 7:00».
    func testWhatWasDueSaysTheHourLikeTheRest() throws {
        for (hour, now) in [(13, 15), (7, 9)] {
            let due = try date(day: 9, hour: hour)
            let task = FocusTask(title: "Pagar la luz", priority: .media, category: .hoy, dueDate: calendar.startOfDay(for: due), dueTime: due)
            let plan = HomePriorityPlanner.makePlan(tasks: [task], events: [], now: try date(day: 9, hour: now), calendar: calendar)
            XCTAssertEqual(plan.items.map(\.reason), ["Venció " + NotificationCopy.atClock(due, timeZone: calendar.timeZone)])
        }
    }

    /// Recién avisado dice «Ahora», como la tarjeta que se acaba de tocar; en rojo queda después.
    func testWhatJustRangIsNotLateYet() throws {
        let hour = try date(day: 9, hour: 18)
        let plants = FocusEvent(title: "Regar las plantas", startTime: hour, section: .personal, isReminder: true, reminderOffsets: [0])
        let light = FocusTask(title: "Pagar la luz", priority: .media, category: .hoy, dueDate: calendar.startOfDay(for: hour), dueTime: hour)
        func says(after minutes: Double) -> [HomePriorityPlan.Item] {
            HomePriorityPlanner.makePlan(tasks: [light], events: [plants], now: hour.addingTimeInterval(minutes * 60), calendar: calendar).items
        }
        XCTAssertEqual(Set(says(after: 2).map(\.reason)), ["Ahora · \(clock(hour))", "Vence ahora · \(clock(hour))"])
        XCTAssertEqual(Set(says(after: 2).map(\.tone)), [.now])
        XCTAssertEqual(Set(says(after: 20).map(\.reason)), ["Aviso vencido · \(clock(hour))", "Venció \(NotificationCopy.atClock(hour, timeZone: calendar.timeZone))"])
        XCTAssertEqual(Set(says(after: 20).map(\.tone)), [.urgent])
    }

    /// Al levantarse, Hoy no parte con «Despertar · Aviso vencido» en rojo. La alarma de un remedio sí sigue hasta que se marca.
    func testAWakeUpAlarmThatAlreadyRangLeavesNothingToDo() throws {
        let morning = try date(day: 9, hour: 8)
        let wake = FocusEvent(title: "Despertar", startTime: try date(day: 9, hour: 7), section: .personal, isReminder: true, reminderOffsets: [0], alarm: true)
        let block = FocusEvent(title: "Despertarme", startTime: try date(day: 9, hour: 7), reminderOffsets: [0], alarm: true)
        let later = FocusEvent(title: "Despertar", startTime: try date(day: 9, hour: 9), section: .personal, isReminder: true, reminderOffsets: [0], alarm: true)
        let pill = FocusEvent(title: "Tomar el remedio", startTime: try date(day: 9, hour: 7), section: .personal, isReminder: true, reminderOffsets: [0], alarm: true)
        let plan = HomePriorityPlanner.makePlan(tasks: [], events: [wake, block, later, pill], now: morning, calendar: calendar)
        XCTAssertEqual(plan.items.map(\.reason), ["Aviso vencido · \(clock(try date(day: 9, hour: 7)))"])
        XCTAssertEqual(plan.items.compactMap { if case .reminder(let event) = $0.content { return event.title } else { return nil } }, ["Tomar el remedio"])
        XCTAssertEqual(HomePriorityPlanner.agenda([wake, block, later, pill], now: morning).map(\.id), [later.id], "Lo que falta por sonar sí se ve")
    }

    /// Bajo «Ahora» y «Lo próximo»: cuánto falta o cuánto queda, dicho como lo diría una persona.
    func testWhatIsNextSaysHowMuchTimeIsLeft() throws {
        let starts = try date(day: 9, hour: 10), ends = starts.addingTimeInterval(90 * 60)
        let lesson = FocusEvent(title: "Clase", startTime: starts, endTime: ends, section: .estudio)
        func left(_ event: FocusEvent, minutes: Double) -> EventCountdown { EventCountdown(event, now: starts.addingTimeInterval(minutes * 60)) }

        XCTAssertEqual(left(lesson, minutes: -30).left, "En 30 min")
        XCTAssertEqual(left(lesson, minutes: -30).until, "hasta \(FocusSession.at(ends))")
        XCTAssertNil(left(lesson, minutes: -30).progress, "Todavía no empieza")
        XCTAssertEqual(left(lesson, minutes: -0.5).left, "Ya empieza")
        XCTAssertEqual(left(lesson, minutes: -75).left, "En 1 h 15 min")
        XCTAssertEqual(left(lesson, minutes: -6 * 60 - 10).left, "En unas 6 horas")

        XCTAssertEqual(left(lesson, minutes: 0).left, "Queda 1 h 30 min")
        XCTAssertEqual(try XCTUnwrap(left(lesson, minutes: 0).progress), 0, accuracy: 0.001)
        XCTAssertEqual(left(lesson, minutes: 45).left, "Quedan 45 min")
        XCTAssertEqual(try XCTUnwrap(left(lesson, minutes: 45).progress), 0.5, accuracy: 0.001)
        XCTAssertEqual(left(lesson, minutes: 89).left, "Está por terminar")
        XCTAssertEqual(left(lesson, minutes: 90), left(lesson, minutes: 120))
        XCTAssertEqual(left(lesson, minutes: 90).left, "Terminó a \(FocusSession.at(ends))")
        XCTAssertNil(left(lesson, minutes: 90).until)
        XCTAssertNil(left(lesson, minutes: 90).progress)

        // Los cinco minutos que se guardan para ordenar no son un término: no se muestran.
        let open = FocusEvent(title: "Ir al centro", startTime: starts, endTime: starts.addingTimeInterval(300), section: .personal, inferredDuration: true)
        XCTAssertNil(left(open, minutes: -30).until)
        XCTAssertEqual(left(open, minutes: 0), EventCountdown(open, now: starts))
        XCTAssertEqual(left(open, minutes: 0).left, "Empieza ahora")
        XCTAssertEqual(left(open, minutes: 12).left, "Empezó hace 12 min")
        XCTAssertNil(left(open, minutes: 12).progress)
        // «Llegar a la reunión · Empezó hace 12 min» se leía como que la reunión ya había empezado.
        let arrive = FocusEvent(title: "Llegar a la reunión de ventas", startTime: starts, endTime: starts.addingTimeInterval(300), section: .reunion, inferredDuration: true)
        XCTAssertEqual([-20, -0.5, 0, 12].map { left(arrive, minutes: $0).left }, ["En 20 min", "Ya es hora", "Ya es hora", "Hace 12 min"])
        let pill = FocusEvent(title: "Tomar la pastilla", startTime: starts, endTime: ends, section: .reminder, isReminder: true)
        XCTAssertNil(left(pill, minutes: -5).until, "Un recordatorio es un momento, no un rato")
    }

    private func date(day: Int, hour: Int = 0) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour)))
    }

    private func taskTitles(in plan: HomePriorityPlan) -> [String] {
        plan.items.compactMap { item in
            guard case .task(let task) = item.content else { return nil }
            return task.title
        }
    }
}
