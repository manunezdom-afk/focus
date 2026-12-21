import XCTest
@testable import Focus

@MainActor
final class PersonalHabitsTests: XCTestCase {
    private var directory: URL!

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    /// Marzo de 2026: el 2, 9, 16, 23 y 30 son lunes.
    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, month: Int = 3) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func block(_ title: String, _ day: Int, _ hour: Int, _ minute: Int = 0, minutes: Int = 60,
                       section: EventSection = .personal, offsets: [Int]? = nil) -> FocusEvent {
        let start = date(day, hour, minute)
        return FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(TimeInterval(minutes * 60)),
                          section: section, reminderOffsets: offsets)
    }

    private func habit(_ title: String, weekday: Int, at minutes: Int, duration: Int? = 60,
                       section: EventSection = .personal, isReminder: Bool = false,
                       offsets: [Int] = []) -> PersonalHabits.Weekly {
        PersonalHabits.Weekly(id: "habit-\(weekday)-\(PersonalHabits.normalized(title))", title: title, weekday: weekday,
                              startMinutes: minutes, durationMinutes: duration, section: section, isReminder: isReminder,
                              reminderOffsets: offsets, weeks: 3)
    }

    private func plan(_ events: [FocusEvent], habits: [PersonalHabits.Weekly], at now: Date) -> [HilanteInitiative] {
        HilanteInitiativePlanner.candidates(tasks: [], events: events, now: now, calendar: calendar, habits: habits)
            .filter { $0.kind == .habit }
    }

    /// Para las pruebas con el almacén, que usa el calendario del sistema. El 10 de marzo de 2026 es martes.
    private func local(_ hour: Int, _ minute: Int = 0, dayOffset: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 10 + dayOffset, hour: hour, minute: minute))!
    }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("PersonalHabits-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Lo que se repite

    func testFindsWhatRepeatsOnTheSameWeekdayAtAboutTheSameTime() throws {
        let events = [
            block("Fútbol", 9, 20, section: .entrenamiento, offsets: [60]),
            block("fútbol", 16, 20, 15, section: .entrenamiento, offsets: [60]),
            block("Futbol!", 23, 19, 50, minutes: 90, section: .entrenamiento, offsets: [30]),
            block("Dentista", 17, 10),
        ]
        let habits = PersonalHabits.weekly(events: events, now: date(30, 10), calendar: calendar)

        XCTAssertEqual(habits.count, 1, "Una visita al dentista no es una costumbre")
        let habit = try XCTUnwrap(habits.first)
        XCTAssertEqual(habit.id, "habit-2-futbol", "Mayúsculas, tildes y signos no cambian la costumbre")
        XCTAssertEqual(habit.title, "Futbol!", "Se usa el título de la última vez")
        XCTAssertEqual(habit.weekday, 2)
        XCTAssertEqual(habit.startMinutes, 20 * 60)
        XCTAssertEqual(habit.durationMinutes, 60)
        XCTAssertEqual(habit.section, .entrenamiento)
        XCTAssertFalse(habit.isReminder)
        XCTAssertEqual(habit.reminderOffsets, [30], "Los avisos de la última vez")
        XCTAssertEqual(habit.weeks, 3)
    }

    func testNeedsThreeWeeksAndARecentOne() {
        let twice = [block("Fútbol", 16, 20), block("Fútbol", 23, 20)]
        XCTAssertTrue(PersonalHabits.weekly(events: twice, now: date(30, 10), calendar: calendar).isEmpty)

        let three = [block("Fútbol", 9, 20), block("Fútbol", 16, 20), block("Fútbol", 23, 20)]
        XCTAssertEqual(PersonalHabits.weekly(events: three, now: date(30, 10), calendar: calendar).count, 1)
        // Se saltó una semana: sigue siendo una costumbre y hoy toca.
        XCTAssertEqual(PersonalHabits.weekly(events: three, now: date(6, 10, month: 4), calendar: calendar).count, 1)
        // Dos semanas sin hacerlo: ya no se propone.
        XCTAssertTrue(PersonalHabits.weekly(events: three, now: date(13, 10, month: 4), calendar: calendar).isEmpty)
        // Fuera de las seis semanas que se miran.
        XCTAssertTrue(PersonalHabits.weekly(events: three, now: date(18, 10, month: 5), calendar: calendar).isEmpty)
    }

    func testTheSameTitleAtVeryDifferentHoursIsNotAHabit() {
        let scattered = [block("Estudiar", 9, 8), block("Estudiar", 16, 14), block("Estudiar", 23, 20)]
        XCTAssertTrue(PersonalHabits.weekly(events: scattered, now: date(30, 10), calendar: calendar).isEmpty)

        // Dos veces el mismo día de una semana cuentan como una sola semana.
        let sameWeek = [block("Estudiar", 23, 9), block("Estudiar", 23, 10), block("Estudiar", 16, 9)]
        XCTAssertTrue(PersonalHabits.weekly(events: sameWeek, now: date(30, 10), calendar: calendar).isEmpty)
    }

    func testIgnoresCalendarCancelledAndTodaysActivities() {
        func imported(_ day: Int) -> FocusEvent {
            FocusEvent(title: "Reunión de equipo", startTime: date(day, 9), endTime: date(day, 10), source: .apple)
        }
        func cancelled(_ day: Int) -> FocusEvent {
            FocusEvent(title: "Piano", startTime: date(day, 18), endTime: date(day, 19), status: .cancelled)
        }
        let events = [imported(9), imported(16), imported(23), cancelled(9), cancelled(16), cancelled(23),
                      // Solo dos semanas de historia: lo de hoy no cuenta como tercera.
                      block("Yoga", 16, 7), block("Yoga", 23, 7), block("Yoga", 30, 7)]
        XCTAssertTrue(PersonalHabits.weekly(events: events, now: date(30, 10), calendar: calendar).isEmpty)
    }

    func testSortsByWeekdayAndKeepsSomethingPunctualWithoutDuration() throws {
        func trash(_ day: Int) -> FocusEvent {
            let start = date(day, 21)
            return FocusEvent(title: "Sacar la basura", startTime: start, endTime: start.addingTimeInterval(300),
                              section: .reminder, isReminder: true, reminderOffsets: [0])
        }
        // Martes 3, 10, 17 y 24; lunes 9, 16 y 23.
        let events = [trash(3), trash(10), trash(17), trash(24),
                      block("Clase de inglés", 9, 18, minutes: 90), block("Clase de inglés", 16, 18, minutes: 90),
                      block("Clase de inglés", 23, 18, 30, minutes: 90)]
        let habits = PersonalHabits.weekly(events: events, now: date(30, 10), calendar: calendar)

        XCTAssertEqual(habits.map(\.title), ["Clase de inglés", "Sacar la basura"])
        let english = try XCTUnwrap(habits.first), basura = try XCTUnwrap(habits.last)
        XCTAssertEqual(english.startMinutes, 18 * 60)
        XCTAssertEqual(english.durationMinutes, 90)
        XCTAssertEqual(basura.weekday, 3)
        XCTAssertEqual(basura.startMinutes, 21 * 60)
        XCTAssertNil(basura.durationMinutes, "El relleno de cinco minutos no es una duración")
        XCTAssertTrue(basura.isReminder)
        XCTAssertEqual(basura.section, .reminder)
        XCTAssertEqual(basura.reminderOffsets, [0])
        XCTAssertEqual(basura.weeks, 4)
    }

    // MARK: - Cómo le gustan sus avisos

    func testUsualReminderLeadNeedsEnoughAlertsAndAClearFavorite() {
        let hourBefore = (20...23).map { block("Reunión", $0, 9, offsets: [60]) }
        XCTAssertEqual(PersonalHabits.usualReminderLead(events: hourBefore + [block("Cita", 24, 9, offsets: [10])],
                                                        now: date(30, 10), calendar: calendar), 60)
        XCTAssertNil(PersonalHabits.usualReminderLead(events: Array(hourBefore.prefix(3)), now: date(30, 10), calendar: calendar),
                     "Con tres avisos todavía no se sabe")
        let mixed = [block("A", 20, 9, offsets: [60]), block("B", 21, 9, offsets: [60]), block("C", 22, 9, offsets: [10]),
                     block("D", 23, 9, offsets: [10]), block("E", 24, 9, offsets: [30])]
        XCTAssertNil(PersonalHabits.usualReminderLead(events: mixed, now: date(30, 10), calendar: calendar),
                     "Sin una anticipación que domine se usa la de siempre")
        let atTheTime = (20...24).map { block("Aviso", $0, 9, offsets: [0]) }
        XCTAssertNil(PersonalHabits.usualReminderLead(events: atTheTime, now: date(30, 10), calendar: calendar),
                     "Avisar a la hora no es una anticipación")
        // El aviso más corto de cada actividad es el que cuenta.
        let double = (20...23).map { block("Viaje", $0, 9, offsets: [1440, 45]) }
        XCTAssertEqual(PersonalHabits.usualReminderLead(events: double, now: date(30, 10), calendar: calendar), 45)
    }

    func testLeadForAProposalStaysReasonable() {
        XCTAssertEqual(HilanteInitiativePlanner.lead(usual: nil), 30)
        XCTAssertEqual(HilanteInitiativePlanner.lead(usual: 45), 45)
        XCTAssertEqual(HilanteInitiativePlanner.lead(usual: 2), 30)
        XCTAssertEqual(HilanteInitiativePlanner.lead(usual: 1440), 30)
        XCTAssertEqual(HilanteInitiativePlanner.span(1), "1 minuto")
        XCTAssertEqual(HilanteInitiativePlanner.span(30), "30 minutos")
        XCTAssertEqual(HilanteInitiativePlanner.span(60), "1 hora")
        XCTAssertEqual(HilanteInitiativePlanner.span(90), "90 minutos")
        XCTAssertEqual(HilanteInitiativePlanner.span(120), "2 horas")
        XCTAssertEqual(HilanteInitiativePlanner.shortSpan(30), "30 min")
        XCTAssertEqual(HilanteInitiativePlanner.shortSpan(60), "1 h")
    }

    func testReminderProposalUsesThePersonsUsualLead() throws {
        let football = FocusEvent(title: "Jugar fútbol", startTime: date(30, 20), endTime: date(30, 21))
        let usual = try XCTUnwrap(HilanteInitiativePlanner.candidates(
            tasks: [], events: [football], now: date(30, 15), calendar: calendar, canRemind: true, lead: 60
        ).first { $0.kind == .eventReminder })
        XCTAssertEqual(usual.message, "«Jugar fútbol» es hoy a las 20:00. ¿Te aviso 1 hora antes?")
        XCTAssertEqual(usual.actionLabel, "Avisarme 1 h antes")
        XCTAssertEqual(usual.proposal, .remind(eventID: football.id, minutes: 60))

        let standard = try XCTUnwrap(HilanteInitiativePlanner.candidates(
            tasks: [], events: [football], now: date(30, 15), calendar: calendar, canRemind: true
        ).first { $0.kind == .eventReminder })
        XCTAssertEqual(standard.message, "«Jugar fútbol» es hoy a las 20:00. ¿Te aviso 30 minutos antes?")
        XCTAssertEqual(standard.actionLabel, "Avisarme 30 min antes")
    }

    func testUsualDayStartSuggestsWhenToSendTheSummary() {
        XCTAssertNil(PersonalHabits.usualDayStart(events: [], now: date(30, 10), calendar: calendar))
        XCTAssertEqual(PersonalHabits.suggestedSummaryMinutes(events: [], now: date(30, 10), calendar: calendar), 8 * 60)

        // Cinco mañanas que empiezan a las 9:00; lo de la tarde no cuenta.
        let mornings = (23...27).flatMap { [block("Trabajo", $0, 9), block("Almuerzo", $0, 13), block("Correo", $0, 10)] }
        XCTAssertEqual(PersonalHabits.usualDayStart(events: mornings, now: date(30, 10), calendar: calendar), 9 * 60)
        XCTAssertEqual(PersonalHabits.suggestedSummaryMinutes(events: mornings, now: date(30, 10), calendar: calendar), 8 * 60 + 30)
        XCTAssertNil(PersonalHabits.usualDayStart(events: Array(mornings.prefix(9)), now: date(30, 10), calendar: calendar),
                     "Con tres mañanas todavía no se sabe")

        // Quien madruga recibe el resumen a la primera hora permitida.
        let early = (23...27).map { block("Trote", $0, 5, 10) }
        XCTAssertEqual(PersonalHabits.suggestedSummaryMinutes(events: early, now: date(30, 10), calendar: calendar), 5 * 60)
    }

    // MARK: - Propuestas

    func testProposesTodaysHabitWhenItIsMissingFromTheAgenda() throws {
        let football = habit("Fútbol", weekday: 2, at: 20 * 60, section: .entrenamiento, offsets: [30])
        let proposal = try XCTUnwrap(plan([block("Dentista", 30, 12)], habits: [football], at: date(30, 10)).first)

        XCTAssertEqual(proposal.message, "Los lunes sueles tener fútbol a las 20:00 y hoy no está en tu agenda. ¿Lo agendo?")
        XCTAssertEqual(proposal.actionLabel, "Agendar a las 20:00")
        XCTAssertEqual(proposal.proposal, .addHabit(title: "Fútbol", start: date(30, 20), end: date(30, 21),
                                                    section: .entrenamiento, isReminder: false, reminderOffsets: [30]))
        XCTAssertEqual(proposal.id, "habit-2-futbol-2026-03-30")
        XCTAssertEqual(proposal.status, .pending)
        XCTAssertTrue(HilanteInitiativePlanner.isStillValid(proposal, tasks: [], events: [], now: date(30, 11), calendar: calendar))
        XCTAssertFalse(HilanteInitiativePlanner.isStillValid(proposal, tasks: [], events: [block("futbol", 30, 19)],
                                                             now: date(30, 11), calendar: calendar), "Ya lo agendó a mano")
        XCTAssertFalse(HilanteInitiativePlanner.isStillValid(proposal, tasks: [], events: [], now: date(30, 20, 1), calendar: calendar),
                       "La hora ya pasó")
    }

    func testDoesNotProposeWhatIsAlreadyThereOrTooClose() {
        let football = habit("Fútbol", weekday: 2, at: 20 * 60)
        XCTAssertTrue(plan([block("FUTBOL", 30, 18)], habits: [football], at: date(30, 10)).isEmpty, "Ya está, a otra hora")
        XCTAssertTrue(plan([], habits: [football], at: date(30, 19, 45)).isEmpty, "Faltan menos de 20 minutos")
        XCTAssertEqual(plan([], habits: [football], at: date(30, 19, 40)).count, 1)
        XCTAssertTrue(plan([], habits: [football], at: date(31, 10)).isEmpty, "Hoy es martes")
        XCTAssertTrue(plan([], habits: [], at: date(30, 10)).isEmpty)
    }

    func testPhrasesTheHabitTheWayThePersonWroteIt() throws {
        func message(_ title: String) throws -> String {
            try XCTUnwrap(plan([], habits: [habit(title, weekday: 2, at: 7 * 60 + 30)], at: date(30, 6)).first).message
        }
        XCTAssertEqual(try message("Entrenar piernas"),
                       "Los lunes sueles entrenar piernas a las 07:30 y hoy no está en tu agenda. ¿Lo agendo?")
        XCTAssertEqual(try message("Reunión de equipo"),
                       "Los lunes sueles tener reunión de equipo a las 07:30 y hoy no está en tu agenda. ¿Lo agendo?")
        XCTAssertEqual(try message("Pádel con Tomás"),
                       "Los lunes sueles tener pádel con Tomás a las 07:30 y hoy no está en tu agenda. ¿Lo agendo?")
        XCTAssertEqual(try message("Deep work"),
                       "Los lunes sueles tener «Deep work» a las 07:30 y hoy no está en tu agenda. ¿Lo agendo?")
    }

    func testInTheEveningProposesTomorrowsHabitWithItsOwnIdentifier() throws {
        let training = habit("Entrenar", weekday: 3, at: 7 * 60, duration: nil)
        XCTAssertTrue(plan([], habits: [training], at: date(30, 18)).isEmpty, "Antes de las 19:00 solo se mira hoy")

        let proposal = try XCTUnwrap(plan([], habits: [training], at: date(30, 21)).first)
        XCTAssertEqual(proposal.message, "Los martes sueles entrenar a las 07:00 y mañana no está en tu agenda. ¿Lo agendo?")
        XCTAssertEqual(proposal.actionLabel, "Agendar mañana a las 07:00")
        XCTAssertEqual(proposal.proposal, .addHabit(title: "Entrenar", start: date(31, 7), end: nil, section: .personal,
                                                    isReminder: false, reminderOffsets: []))
        XCTAssertEqual(proposal.id, "habit-3-entrenar-2026-03-31-eve")
        XCTAssertTrue(plan([block("Entrenar", 31, 8)], habits: [training], at: date(30, 21)).isEmpty, "Mañana ya lo tiene")

        var declined = proposal
        declined.status = .dismissed
        XCTAssertEqual(HilanteInitiativePlanner.declinedTheNightBefore([declined]), ["habit-3-entrenar-2026-03-31"])
        XCTAssertTrue(HilanteInitiativePlanner.declinedTheNightBefore([proposal]).isEmpty, "Sin respuesta no es un no")
    }

    // MARK: - En la app

    func testFocusProposesAHabitAndAcceptingAddsItToTheAgenda() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        for week in 1...3 {
            XCTAssertTrue(store.addEvent(FocusEvent(
                title: "Entrenar piernas", startTime: local(20, dayOffset: -7 * week),
                endTime: local(21, 30, dayOffset: -7 * week), section: .entrenamiento, reminderOffsets: [30])))
        }
        XCTAssertEqual(store.learnedHabits(now: local(10)).map(\.title), ["Entrenar piernas"])
        let now = local(10)

        store.refreshHilanteInitiatives(now: now)
        let pending = try XCTUnwrap(store.pendingHilanteInitiative)
        XCTAssertEqual(pending.kind, .habit)
        XCTAssertEqual(store.novaMessages.last?.content,
                       "Los martes sueles entrenar piernas a las 20:00 y hoy no está en tu agenda. ¿Lo agendo?")

        XCTAssertTrue(store.acceptHilanteInitiative(pending.id, now: now.addingTimeInterval(60)))
        let added = try XCTUnwrap(store.events.first { Calendar.current.isDate($0.startTime, inSameDayAs: now) })
        XCTAssertEqual(added.title, "Entrenar piernas")
        XCTAssertEqual(added.startTime, local(20))
        XCTAssertEqual(added.endTime, local(21, 30))
        XCTAssertEqual(added.section, .entrenamiento)
        XCTAssertEqual(added.reminderOffsets, [30])
        XCTAssertFalse(added.displayAsPointInTime)
        XCTAssertEqual(store.novaMessages.last?.content, "Listo. «Entrenar piernas» quedó hoy a las 20:00.")
        XCTAssertNil(store.pendingHilanteInitiative)

        store.refreshHilanteInitiatives(now: now.addingTimeInterval(3600))
        XCTAssertNil(store.pendingHilanteInitiative, "Ya está en la agenda: no se vuelve a proponer")
    }

    func testHabitProposalsCanBeTurnedOff() {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        for week in 1...3 {
            XCTAssertTrue(store.addEvent(FocusEvent(title: "Yoga", startTime: local(18, dayOffset: -7 * week),
                                                    endTime: local(19, dayOffset: -7 * week))))
        }
        XCTAssertTrue(store.settings.habitProposalsOn, "Encendido si la persona no dijo nada")
        store.updateSettings { $0.habitProposalsEnabled = false }

        store.refreshHilanteInitiatives(now: local(10))
        XCTAssertNil(store.pendingHilanteInitiative)
    }

    func testAHabitDeclinedTheNightBeforeIsNotProposedAgainInTheMorning() throws {
        func storeWithMorningHabit() -> FocusDataStore {
            let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
            for week in 1...3 {
                // Miércoles a las 7:00, algo puntual.
                let start = local(7, dayOffset: 1 - 7 * week)
                XCTAssertTrue(store.addEvent(FocusEvent(title: "Sacar al perro", startTime: start,
                                                        endTime: start.addingTimeInterval(300), isReminder: true)))
            }
            return store
        }
        let declining = storeWithMorningHabit()
        declining.refreshHilanteInitiatives(now: local(21))
        let evening = try XCTUnwrap(declining.pendingHilanteInitiative)
        XCTAssertEqual(evening.message, "Los miércoles sueles sacar al perro a las 07:00 y mañana no está en tu agenda. ¿Lo agendo?")
        declining.dismissHilanteInitiative(evening.id, now: local(21, 1))
        declining.refreshHilanteInitiatives(now: local(6, dayOffset: 1))
        XCTAssertNil(declining.pendingHilanteInitiative, "Dijo que no: no se insiste")

        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
        FocusLocalStore.useTestingDirectory(directory)
        let silent = storeWithMorningHabit()
        silent.refreshHilanteInitiatives(now: local(21))
        XCTAssertNotNil(silent.pendingHilanteInitiative)
        silent.refreshHilanteInitiatives(now: local(6, dayOffset: 1))
        let morning = try XCTUnwrap(silent.pendingHilanteInitiative, "Nadie respondió anoche: hoy se propone de nuevo")
        XCTAssertEqual(morning.message, "Los miércoles sueles sacar al perro a las 07:00 y hoy no está en tu agenda. ¿Lo agendo?")

        XCTAssertTrue(silent.acceptHilanteInitiative(morning.id, now: local(6, 1, dayOffset: 1)))
        let added = try XCTUnwrap(silent.events.first { $0.startTime == local(7, dayOffset: 1) })
        XCTAssertEqual(added.isReminder, true)
        XCTAssertTrue(added.displayAsPointInTime)
        XCTAssertEqual(silent.novaMessages.last?.content, "Listo. «Sacar al perro» quedó hoy a las 07:00.")
    }
}
