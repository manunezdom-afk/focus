import XCTest
@testable import Focus

@MainActor
final class DayBriefingTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        return calendar
    }()

    /// Lunes 9 de marzo de 2026.
    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func event(_ title: String, _ start: Date, minutes: Double = 60, reminder: Bool = false, alarm: Bool? = nil) -> FocusEvent {
        FocusEvent(title: title, startTime: start, endTime: reminder ? nil : start.addingTimeInterval(minutes * 60), section: .personal, isReminder: reminder, alarm: alarm)
    }

    private func make(_ now: Date, _ events: [FocusEvent] = [], tasks: [FocusTask] = [], name: String? = "Ana", birthdays: [Int: [String]] = [:],
                      suggestion: (id: String, text: String)? = nil, mode: FocusMode? = nil) -> DayBriefing {
        DayBriefing.make(.init(name: name, events: events, tasks: tasks, birthdays: birthdays, suggestion: suggestion, mode: mode), now: now, calendar: calendar)
    }

    func testAWholeDayInHalfAMinute() {
        let day = make(at(7), [event("Despertar", at(6, 50), alarm: true), event("Reunión de equipo", at(9, 30)), event("Almuerzo con Diego", at(13)),
                               event("Buscar a tu hermano", at(18)), event("Fútbol", at(21))],
                       tasks: [FocusTask(title: "Pagar la luz", dueDate: at(0)), FocusTask(title: "Enviar el informe", dueDate: at(0))])
        XCTAssertEqual(day.text, "Buenos días, Ana. Hoy tienes cuatro cosas. Partes a las nueve y media de la mañana con reunión de equipo. "
            + "Después, almuerzo con Diego a la una de la tarde. Después, a las seis, tienes que buscar a tu hermano. Y terminas con fútbol a las nueve de la noche. "
            + "Además tienes que pagar la luz y enviar el informe.")
        XCTAssertTrue((15...35).contains(day.seconds), "\(day.seconds)")
        XCTAssertFalse(day.isTomorrow)
    }

    func testTheHoursSoundLikeAPerson() {
        func say(_ hour: Int, _ minute: Int = 0) -> String { DayBriefing.clock(at(hour, minute), calendar) }
        XCTAssertEqual(say(9, 30), "las nueve y media de la mañana")
        XCTAssertEqual(say(13), "la una de la tarde")
        XCTAssertEqual(say(12, 15), "las doce y cuarto del día")
        XCTAssertEqual(say(16, 45), "las cuatro cuarenta y cinco de la tarde")
        XCTAssertEqual(say(20, 5), "las ocho y cinco de la noche")
        XCTAssertEqual(say(0), "las doce de la noche")
        XCTAssertEqual(say(6, 20), "las seis y veinte de la mañana")
    }

    func testAnEmptyDayAndAnEmptyEvening() {
        XCTAssertEqual(make(at(8)).text, "Buenos días, Ana. Hoy no tienes nada en la agenda.")
        XCTAssertEqual(make(at(15), name: nil).text, "Buenas tardes. Hoy ya no tienes nada más en la agenda.")
        XCTAssertEqual(make(at(8), tasks: [FocusTask(title: "Pagar la luz", dueDate: at(0))]).text, "Buenos días, Ana. Hoy no tienes nada en la agenda. Sí tienes que pagar la luz.")
    }

    func testAtNightItTellsTomorrow() {
        let day = make(at(21), [event("Gimnasio", at(18)), event("Clase de inglés", at(8, day: 10)), event("Dentista", at(11, day: 10))])
        XCTAssertTrue(day.isTomorrow)
        XCTAssertEqual(day.text, "Buenas noches, Ana. Mañana martes tienes dos cosas. Partes a las ocho de la mañana con clase de inglés. Después, dentista a las once. "
            + "Desde las doce del día quedas libre.")
    }

    func testWhatIsHappeningNow() {
        let day = make(at(10), [event("Reunión de equipo", at(9, 30), minutes: 90), event("Llamar a mamá", at(12), reminder: true)])
        XCTAssertTrue(day.text.contains("Ahora tienes reunión de equipo, hasta las once de la mañana."), day.text)
        XCTAssertTrue(day.text.contains("a las doce del día, tienes que llamar a mamá"), day.text)
    }

    func testTooManyThingsAreSummedUp() {
        let day = make(at(7), (8...15).map { event("Clase \($0)", at($0), minutes: 50) })
        XCTAssertTrue(day.text.contains("Hoy tienes ocho cosas."), day.text)
        XCTAssertTrue(day.text.contains("Y cuatro cosas más, la última a las tres de la tarde."), day.text)
        XCTAssertLessThanOrEqual(day.seconds, 35)
    }

    func testItSaysWhatOverlaps() {
        let dentist = event("Dentista", at(16)), meeting = event("Reunión de equipo", at(16, 30))
        let day = make(at(8), [dentist, meeting], suggestion: ("x", "Otra cosa."))
        XCTAssertEqual(day.lines.last?.kind, .clash([dentist.id, meeting.id]))
        XCTAssertEqual(day.lines.last?.text, "Ojo: dentista y reunión de equipo se cruzan a las cuatro y media de la tarde. Te conviene mover una de las dos.")
        XCTAssertFalse(day.text.contains("Otra cosa"), "Una sola cosa por decidir")
        // Una termina cuando empieza la otra.
        XCTAssertNil(DayBriefing.clash(in: [event("Dentista", at(16)), event("Reunión", at(17))], now: at(8), calendar: calendar))
    }

    func testTheProposalsInWords() throws {
        let task = FocusTask(title: "Pagar la luz", dueDate: at(0))
        func say(_ kind: HilanteInitiative.Kind, _ proposal: HilanteInitiative.Proposal, message: String = "", tasks: [FocusTask] = [], events: [FocusEvent] = []) throws -> String? {
            let initiative = HilanteInitiative(id: "x", kind: kind, message: message, proposal: proposal, actionLabel: nil, createdAt: at(8), status: .pending)
            let decision = try XCTUnwrap(FocusDesk.decision(initiative, tasks: tasks, events: events, goals: [], now: at(8), calendar: calendar))
            return DayBriefing.suggestion(initiative, decision: decision, now: at(8), calendar: calendar)
        }
        XCTAssertEqual(try say(.scheduleTask, .scheduleTask(taskID: task.id, start: at(16), end: at(17)), tasks: [task]),
                       "Te conviene pagar la luz de cuatro a cinco de la tarde: ese rato lo tienes libre.")
        XCTAssertEqual(try say(.moveOverdue, .moveTasks(taskIDs: [task.id], to: at(0)), tasks: [task]), "«Pagar la luz» quedó atrasada: te conviene pasarla a hoy.")
        let other = FocusTask(title: "Comprar pan", dueDate: at(0, day: 8))
        XCTAssertEqual(try say(.moveOverdue, .moveTasks(taskIDs: [task.id, other.id], to: at(0)), tasks: [task, other]), "Tienes dos tareas atrasadas: te conviene pasarlas a hoy.")
    }

    func testVacationAndBirthdays() {
        let mode = FocusMode(kind: .vacation, from: "2026-03-08", until: "2026-03-15")
        let day = make(at(10), tasks: [FocusTask(title: "Pagar la luz", dueDate: at(0))], birthdays: [0: ["tu mamá"], 1: ["Diego"]], mode: mode)
        XCTAssertEqual(day.text, "Buenos días, Ana. Hoy está de cumpleaños tu mamá. Estás de vacaciones y no tienes nada en la agenda.")
    }

    func testAllDayAndAHalfNamedEvent() {
        let holiday = FocusEvent(title: "Feriado", startTime: at(0), endTime: at(0, day: 10), section: .personal)
        var test = event("Prueba", at(8, 30), minutes: 90)
        test.subtitle = "Historia"
        let day = make(at(7), [holiday, test])
        XCTAssertTrue(day.text.contains("Hoy tienes una sola cosa. Todo el día: Feriado. Partes a las ocho y media de la mañana con prueba de Historia."), day.text)
        XCTAssertTrue(day.text.hasSuffix("con prueba de Historia."), "Termina a las diez: no hace falta decir desde cuándo queda libre")
    }
}
