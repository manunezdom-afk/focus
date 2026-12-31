import XCTest
@testable import Focus

@MainActor
final class RestedDayTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Jueves 12 de marzo de 2026.
    private func at(_ hour: Double, day: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day))!.addingTimeInterval(hour * 3600)
    }

    private func night(_ day: Int, _ hours: Double, wakes: Double = 7) -> DateInterval { DateInterval(start: at(wakes - hours, day: day), end: at(wakes, day: day)) }

    private func workout(_ hour: Double, day: Int, minutes: Double = 40, _ name: String = "Correr") -> RecordedWorkout {
        RecordedWorkout(id: UUID(), name: name, span: DateInterval(start: at(hour, day: day), duration: minutes * 60))
    }

    private func make(_ asleep: [DateInterval], workouts: [RecordedWorkout] = [], now: Date? = nil) -> RestedDay {
        RestedDay.make(asleep: asleep, workouts: workouts, now: now ?? at(8), calendar: calendar)
    }

    func testTheWatchAndThePhoneAreNotCountedTwice() {
        // El reloj anota por fases; el iPhone, todo de corrido.
        let rest = make([DateInterval(start: at(0), end: at(3)), DateInterval(start: at(3.5), end: at(6)), DateInterval(start: at(0.5), end: at(5.5))])
        XCTAssertEqual(rest.slept ?? 0, 6, accuracy: 0.01)
    }

    func testANightStartsTheEveningBeforeAndANapIsNotOne() {
        XCTAssertEqual(make([DateInterval(start: at(23, day: 11), end: at(6.5))]).slept ?? 0, 7.5, accuracy: 0.01)
        XCTAssertNil(make([DateInterval(start: at(15, day: 11), end: at(17, day: 11))]).slept, "La siesta de ayer")
        XCTAssertNil(make([DateInterval(start: at(6), end: at(7))]).slept, "Una hora suelta es el reloj sin batería")
        XCTAssertNil(make([]).slept)
    }

    func testShortIsShortForHer() {
        let usual = (5...11).map { night($0, 7.5) }
        XCTAssertFalse(make(usual + [night(12, 7)]).isShort)
        XCTAssertTrue(make(usual + [night(12, 5.75)]).isShort, "Casi dos horas menos que siempre")
        XCTAssertFalse(make((5...11).map { night($0, 6) } + [night(12, 5.75)]).isShort, "Es lo que duerme siempre")
        XCTAssertTrue(make((5...11).map { night($0, 5) } + [night(12, 4.5)]).isShort, "Menos de cinco es poco para cualquiera")
        XCTAssertFalse(make([night(12, 5.75)]).isShort, "Todavía no sabe cuánto duerme")
        XCTAssertFalse(RestedDay().isShort)
    }

    func testTheHoursAreSaidWithoutFalsePrecision() {
        XCTAssertEqual(RestedDay.said(4.5), "cuatro horas y media")
        XCTAssertEqual(RestedDay.said(4.83), "casi cinco horas")
        XCTAssertEqual(RestedDay.said(5.05), "cinco horas")
        XCTAssertEqual(RestedDay.said(5.3), "cinco horas y cuarto")
    }

    func testWhatSheTrainedCountsOnce() {
        let agenda = [FocusEvent(title: "Gimnasio", startTime: at(18, day: 10), endTime: at(19, day: 10), section: .entrenamiento, status: .done)]
        let run = workout(7, day: 11), stairs = workout(9, day: 9, minutes: 4)
        let missing = RecordedWorkout.missing([workout(18.1, day: 10), run, workout(20, day: 11, "Caminata"), stairs], from: agenda, calendar: calendar)
        XCTAssertEqual(missing.map(\.id), [run.id], "El del martes ya está en su agenda, y uno por día alcanza")
        XCTAssertEqual(missing.first?.title, "Correr")
        XCTAssertEqual(missing.first?.status, .done)
        let rest = make([night(12, 7.75)], workouts: [run, workout(18, day: 10), workout(18, day: 6), stairs])
        XCTAssertEqual(rest.night, "Anoche dormiste casi ocho horas.")
        XCTAssertEqual(rest.training(now: at(8), calendar: calendar), "Esta semana entrenaste dos días.")
        XCTAssertEqual(make([], workouts: [run]).training(now: at(8), calendar: calendar), "Esta semana entrenaste un día.")
        XCTAssertEqual(make([]).night, "Salud no tiene nada de anoche.")
        XCTAssertEqual(make([]).training(now: at(8), calendar: calendar), "Esta semana no hay entrenamientos.")
    }

    func testAWorkoutFromTheWatchCountsForTheGoal() throws {
        let goal = Goal(id: "ejercicio", phrase: "Quieres hacer ejercicio seguido", block: "Ejercicio", minutes: 45, perWeek: 3, section: .entrenamiento, countsSection: true)
        let workouts = RecordedWorkout.missing([workout(7, day: 11)], from: [], calendar: calendar)
        let progress = try XCTUnwrap(Goals.progress([goal], events: workouts, book: GoalBook(), now: at(8), calendar: calendar).first)
        XCTAssertEqual(progress.done.count, 1)
        XCTAssertEqual(progress.missing, 2)
        let skipped = Goals.progress([goal], events: workouts, book: GoalBook(skipped: [workouts[0].id: at(8)]), now: at(8), calendar: calendar)
        XCTAssertEqual(skipped.first?.done.count, 0, "Lo desmarcó: sigue desmarcado al volver a leer Salud")
    }

    func testWhatTheConversationSaysAboutGoalsHidesTheWorkouts() throws {
        let goal = Goal(id: "ejercicio", phrase: "Quieres hacer ejercicio seguido", block: "Ejercicio", minutes: 45, perWeek: 3, section: .entrenamiento, countsSection: true)
        let ran = RecordedWorkout.missing([workout(7, day: 11)], from: [], calendar: calendar)
        let progress = Goals.progress([goal], events: ran, book: GoalBook(), now: at(8), calendar: calendar)
        var step = Goals.Step(progress: progress[0], slot: DateInterval(start: at(18), duration: 2700))
        XCTAssertTrue(Goals.message(step, now: at(8), calendar: calendar).contains("llevas 1 de 3"))
        step.usesHealth = true
        XCTAssertEqual(Goals.message(step, now: at(8), calendar: calendar), "Quieres hacer ejercicio seguido. Hoy a las 18:00 tienes libre: ¿agendo 45 min de «Ejercicio»?")
        let sunday = at(18, day: 15), week = Goals.progress([goal], events: ran, book: GoalBook(), now: sunday, calendar: calendar)
        XCTAssertTrue(try XCTUnwrap(Goals.recap(week, now: sunday, calendar: calendar)).contains("1 de 3"))
        let told = try XCTUnwrap(Goals.recap(week, usesHealth: true, now: sunday, calendar: calendar))
        XCTAssertNil(told.rangeOfCharacter(from: .decimalDigits), told)
    }

    func testItOffersALighterDayOnlyWithWhatCanWait() throws {
        let rest = RestedDay(slept: 4.5, usual: 7.5)
        var urgent = FocusTask(title: "Entregar el informe", priority: .alta, dueDate: at(0)), other = FocusTask(title: "Ordenar el escritorio", dueDate: at(0))
        let tomorrow = FocusTask(title: "Comprar pan", dueDate: at(0, day: 13))
        let offer = try XCTUnwrap(LighterDay.proposal(rest, tasks: [urgent, other, tomorrow], now: at(8), calendar: calendar))
        XCTAssertEqual(offer.message, "«Ordenar el escritorio» puede esperar a mañana. ¿La paso para que hoy sea más liviano?",
                       "Va a la conversación, y esa la lee el asistente: no dice cuánto durmió")
        XCTAssertEqual(offer.proposal, .moveTasks(taskIDs: [other.id], to: at(0, day: 13)))
        XCTAssertNil(LighterDay.proposal(rest, tasks: [urgent], now: at(8), calendar: calendar), "Lo urgente no se mueve")
        XCTAssertNil(LighterDay.proposal(RestedDay(slept: 7, usual: 7.5), tasks: [other], now: at(8), calendar: calendar))
        XCTAssertNil(LighterDay.proposal(rest, tasks: [other], now: at(17), calendar: calendar), "A esa hora ya no sirve")
        let decision = try XCTUnwrap(FocusDesk.decision(offer, tasks: [urgent, other], events: [], goals: [], rest: rest, now: at(8), calendar: calendar))
        XCTAssertEqual(decision.title, "Un día más liviano")
        XCTAssertEqual(decision.why, "Dormiste cuatro horas y media. Ordenar el escritorio puede esperar.")
        other.done = true; urgent.priority = .media
        XCTAssertEqual(LighterDay.canWait([other, urgent], on: at(8), calendar: calendar).map(\.title), ["Entregar el informe"])
    }

    func testTheDayStaysLightUnlessTheySayNo() throws {
        let rest = RestedDay(slept: 4.5, usual: 7.5)
        var offer = try XCTUnwrap(LighterDay.proposal(rest, tasks: [FocusTask(title: "Ordenar el escritorio", dueDate: at(0))], now: at(8), calendar: calendar))
        func isOn(_ status: HilanteInitiative.Status) -> Bool { offer.status = status; return LighterDay.isOn(rest, answers: [offer], now: at(9)) }
        XCTAssertTrue(LighterDay.isOn(rest, answers: [], now: at(9)))
        XCTAssertTrue(isOn(.pending), "Al deshacer su respuesta se le ofrecía el día entero")
        XCTAssertTrue(isOn(.accepted), "Lo quiso liviano: no se le llena con otras cosas")
        XCTAssertFalse(isOn(.dismissed))
        XCTAssertFalse(LighterDay.isOn(RestedDay(slept: 7.5, usual: 7.5), answers: [], now: at(9)))
        XCTAssertFalse(LighterDay.isOn(nil, answers: [], now: at(9)))
    }

    func testWhatCanWaitIsNotScheduledToday() {
        let tasks = [FocusTask(title: "Ordenar el escritorio", dueDate: at(0)), FocusTask(title: "Entregar el informe", priority: .alta, dueDate: at(0))]
        func offered(_ rest: RestedDay?) -> [HilanteInitiative.Kind] {
            HilanteInitiativePlanner.candidates(tasks: tasks, events: [], now: at(9), calendar: calendar, rest: rest).filter { $0.proposal != nil }.map(\.kind)
        }
        XCTAssertEqual(offered(RestedDay(slept: 4.5, usual: 7.5)), [.rest, .scheduleTask], "Lo urgente sí se agenda")
        XCTAssertEqual(offered(RestedDay(slept: 7.5, usual: 7.5)), [.scheduleTask, .scheduleTask])
        XCTAssertEqual(offered(nil), [.scheduleTask, .scheduleTask])
    }

    func testItReadsOnceAndForgets() async {
        var asked: [DateInterval] = []
        let short = night(12, 4.5), reader = HealthReader(.init(read: { span in asked.append(span); return ([short], []) }))
        await reader.refresh(now: at(8), calendar: calendar)
        XCTAssertEqual(reader.rest?.slept ?? 0, 4.5, accuracy: 0.01)
        XCTAssertEqual(asked.first?.end, at(8))
        reader.forget()
        XCTAssertNil(reader.rest)
        let hidden = HealthReader(nil)
        await hidden.refresh(now: at(8), calendar: calendar)
        let asks = await hidden.ask()
        XCTAssertNil(hidden.rest)
        XCTAssertFalse(asks, "Sin el permiso de Apple no hay qué pedir")
    }
}
