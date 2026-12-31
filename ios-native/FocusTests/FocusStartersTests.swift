import XCTest
@testable import Focus

/// Lo que la pestaña Focus ofrece pedir con un toque, y lo que pasa al aplicarlo.
final class FocusStartersTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    /// Marzo de 2026: el 10 es martes, el 8 domingo y el 9 lunes.
    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func starters(_ tasks: [FocusTask] = [], _ events: [FocusEvent] = [], unknown: Int? = 0, at now: Date) -> [FocusStarter] {
        FocusStarterPlanner.starters(tasks: tasks, events: events, unknown: unknown, now: now, calendar: calendar)
    }

    func testAnEmptyAccountStartsByTellingItsWeek() {
        let found = starters(unknown: AboutMe.topicCount, at: date(10, 9))
        XCTAssertEqual(found.map(\.id), ["week", "know", "help"])
        XCTAssertEqual(found.first?.reason, "Dile qué tienes que hacer y te lo reparte.")
        // Con la memoria apagada no se ofrece algo que no se guardaría.
        XCTAssertEqual(starters(unknown: nil, at: date(10, 9)).map(\.id), ["week", "help"])
    }

    /// Visto en la cuenta del dueño (22-12): sin pendientes anotados, el pedido
    /// hablaba de ellos y la respuesta no servía de nada.
    func testWithoutPendingTasksItAsksWhatThereIsToDo() {
        let class9 = FocusEvent(title: "Clases", startTime: date(11, 8), endTime: date(11, 10))
        var done = FocusTask(title: "Comprar pan"); done.done = true
        for hour in 0..<24 {
            let found = starters([done], [class9], at: date(10, hour))
            XCTAssertTrue(found.allSatisfy { !$0.request.contains("mis tareas") && !$0.reason.contains("tarea") }, "\(hour): \(found.map(\.request))")
            XCTAssertTrue(found.first { $0.id == "week" }?.request.contains("pregúntame qué tengo que hacer") == true)
        }
        XCTAssertEqual(starters([], [class9], at: date(10, 21)).first?.request,
                       "Ayúdame a preparar mañana: pregúntame qué tengo que hacer y busca a qué hora me conviene cada cosa.")
        XCTAssertTrue(starters([FocusTask(title: "Comprar pan")], [class9], at: date(10, 21)).first?.request.contains("mis tareas") == true)
    }

    func testKnowingThePersonIsOfferedWhileThereIsMuchToLearn() throws {
        let class9 = FocusEvent(title: "Clases", startTime: date(11, 8), endTime: date(11, 10))
        XCTAssertEqual(starters([], [class9], unknown: 7, at: date(10, 21)).map(\.id).prefix(2), ["tomorrow", "know"], "Sabiendo poco, va entre lo primero")
        XCTAssertNotEqual(starters([], [class9], unknown: 4, at: date(10, 21)).map(\.id)[1], "know")
        XCTAssertFalse(starters(unknown: 2, at: date(10, 21)).contains { $0.id == "know" }, "Ya la conoce")
        XCTAssertEqual(try XCTUnwrap(FocusStarterPlanner.know(5)).reason, "Ya sé 5 de 10 cosas de ti. Sigue con el resto.")
    }

    /// «a las 17:00» o «a las 5:00 p. m.», según el reloj del iPhone donde corren las pruebas.
    private func clock(_ date: Date) -> String { NotificationCopy.atClock(date, timeZone: calendar.timeZone) }

    func testTheOfferFollowsTheTimeOfDay() {
        let class9 = FocusEvent(title: "Clases", startTime: date(11, 8), endTime: date(11, 10))
        let dentist = FocusEvent(title: "Dentista", startTime: date(10, 17), endTime: date(10, 18))
        let morning = starters([], [dentist, class9], at: date(10, 9))
        XCTAssertEqual(morning.first?.id, "day")
        XCTAssertEqual(morning.first?.reason, NotificationCopy.closed("Lo próximo: Dentista, \(clock(date(10, 17)))"))
        let afternoon = starters([], [dentist, class9], at: date(10, 14))
        XCTAssertEqual(afternoon.first?.id, "now")
        XCTAssertEqual(afternoon.first?.reason, NotificationCopy.closed("Tienes libre hasta \(clock(date(10, 17)).dropFirst(2))"))
        XCTAssertEqual(starters([], [dentist, class9], at: date(10, 17, 20)).first?.reason, "Estás en Dentista.")
        let night = starters([], [dentist, class9], at: date(10, 21))
        XCTAssertEqual(night.first?.id, "tomorrow")
        XCTAssertEqual(night.first?.reason, "Empiezas \(clock(date(11, 8))) con Clases.")
        // Pasada la medianoche, «hoy» es el día que empieza.
        XCTAssertEqual(starters([], [class9], at: date(11, 1)).first?.id, "day")
        // Domingo por la tarde y lunes por la mañana: primero la semana.
        XCTAssertEqual(starters([], [class9], at: date(8, 18)).first?.id, "week")
        XCTAssertEqual(starters([], [class9], at: date(9, 9)).first?.id, "week")
    }

    func testAnExamIsPreparedOnceAndAppointmentsAreNot() {
        let exam = FocusEvent(title: "Prueba de historia", startTime: date(13, 10))
        let found = starters([], [exam], at: date(10, 9)).first
        XCTAssertEqual(found?.id, "prepare")
        XCTAssertEqual(found?.title, "Preparar la prueba de historia")
        XCTAssertEqual(found?.reason, NotificationCopy.closed("Es el viernes \(clock(date(13, 10)))"))
        XCTAssertEqual(found?.request, "Ayúdame a preparar «Prueba de historia» del viernes: ármame un plan con mis horas libres.")
        XCTAssertEqual(starters([], [exam], at: date(12, 9)).first?.request, "Ayúdame a preparar «Prueba de historia» de mañana: ármame un plan con mis horas libres.")
        let study = FocusEvent(title: "Estudiar para prueba de historia", startTime: date(12, 16), endTime: date(12, 18))
        XCTAssertFalse(starters([], [exam, study], at: date(10, 9)).contains { $0.id == "prepare" })
        for title in ["Control médico", "Control dental", "Clases", "Preparar la presentación"] {
            XCTAssertFalse(FocusStarterPlanner.needsPreparation(title), title)
        }
        for title in ["Examen final", "Entrevista de trabajo", "Viaje a Concepción", "Presentación con el equipo"] {
            XCTAssertTrue(FocusStarterPlanner.needsPreparation(title), title)
        }
    }

    func testPendingWorkGetsOrderAndATimeUnlessItIsAlreadyPlanned() {
        let report = FocusTask(title: "Informe de química", dueDate: date(12))
        let late = FocusTask(title: "Pagar la luz", dueDate: date(8)), loose = [FocusTask(title: "Regalo"), FocusTask(title: "Lavar el auto")]
        let found = starters([report, late] + loose, at: date(10, 14))
        XCTAssertEqual(found.first { $0.id == "tidy" }?.reason, "Tienes 1 atrasada y 2 sin fecha.")
        let slot = found.first { $0.id == "slot" }
        XCTAssertEqual(slot?.title, "Buscar un rato para informe de química")
        XCTAssertEqual(slot?.reason, "Es para el jueves.")
        XCTAssertEqual(slot?.request, "¿Cuándo me conviene hacer «Informe de química»? Proponme un horario libre antes del jueves.")
        let block = FocusEvent(title: "Informe de química", startTime: date(11, 9), endTime: date(11, 11), linkedTaskIds: [report.id])
        XCTAssertFalse(starters([report], [block], at: date(10, 14)).contains { $0.id == "slot" })
        var done = report; done.done = true
        XCTAssertEqual(starters([done], at: date(10, 14)).first?.id, "week")
    }

    /// Hoy es hoy: ahí no se ofrece preparar mañana, planear la semana ni buscar un rato para otro día.
    func testInHoyEverythingIsAboutToday() {
        func hoy(_ tasks: [FocusTask], _ events: [FocusEvent] = [], unknown: Int? = 0, _ now: Date) -> [FocusStarter] {
            FocusStarterPlanner.starters(tasks: tasks, events: events, unknown: unknown, now: now, calendar: calendar, isFree: true, onlyToday: true)
        }
        let events = [FocusEvent(title: "Prueba de historia", startTime: date(13, 10)), FocusEvent(title: "Clases", startTime: date(11, 8), endTime: date(11, 10))]
        let tasks = [FocusTask(title: "Informe de química", dueDate: date(12)), FocusTask(title: "Pagar la luz", dueDate: date(8)), FocusTask(title: "Regalo")]
        for day in 8...10 {
            for hour in 0..<24 {
                let found = hoy(tasks, events, date(day, hour))
                XCTAssertFalse(found.isEmpty)
                for starter in found {
                    let said = "\(starter.title) \(starter.reason) \(starter.request)".lowercased()
                    XCTAssertTrue(["mañana", "semana", "jueves", "viernes", "historia", "química", "clases"].allSatisfy { !said.contains($0) }, "\(day) \(hour): \(said)")
                }
            }
        }
        let evening = hoy(tasks, events, date(10, 21)).first
        XCTAssertEqual(evening?.id, "close")
        XCTAssertEqual(evening?.reason, "Te queda una tarea.", "La atrasada. La del jueves y la que no tiene fecha no son de hoy")
        let exam = FocusEvent(title: "Prueba de historia", startTime: date(10, 15))
        XCTAssertEqual(hoy([], [exam], date(10, 9)).first?.reason, NotificationCopy.closed("Es hoy \(clock(date(10, 15)))"))
        // Con otras cosas solo en los próximos días, hoy se empieza de cero.
        XCTAssertEqual(hoy([], events, date(10, 9)).map(\.id), ["day"])
        XCTAssertEqual(hoy([], unknown: AboutMe.topicCount, date(10, 9)).map(\.id), ["day", "know", "help"])
        XCTAssertEqual(hoy([], unknown: AboutMe.topicCount, date(10, 20)).map(\.id), ["know", "help"])
    }

    func testNeverOffersMoreThanFourAndEveryRequestIsReadable() {
        let events = [FocusEvent(title: "Entrevista de práctica profesional en la universidad", startTime: date(12, 10)),
                      FocusEvent(title: "Clases", startTime: date(10, 16), endTime: date(10, 18))]
        let tasks = [FocusTask(title: "A"), FocusTask(title: "B"), FocusTask(title: "Informe", dueDate: date(12))]
        for hour in 0..<24 {
            let found = starters(tasks, events, unknown: 8, at: date(10, hour))
            XCTAssertEqual(found.count, 4)
            XCTAssertEqual(Set(found.map(\.id)).count, 4)
            XCTAssertTrue(found.allSatisfy { $0.title.count <= 48 && !$0.reason.contains("\n") && $0.reason.hasSuffix(".") }, "\(found)")
        }
    }

    func testTheConversationIsSplitByDay() {
        let messages = [date(8, 23, 50), date(9, 0, 10), date(9, 12), date(10, 9)].map { NovaMessage(role: .user, content: "x", timestamp: $0) }
        let days = ConversationDay.group(messages, calendar: calendar)
        XCTAssertEqual(days.map(\.messages.count), [1, 2, 1])
        XCTAssertEqual(days.map { ConversationDay.title($0.id, now: date(10, 20), calendar: calendar) }, ["Domingo 8 de marzo", "Ayer", "Hoy"])
        // En enero, lo de diciembre se dice con su día; el año, solo cuando queda lejos.
        func day(_ text: String) -> Date { ISO8601DateFormatter().date(from: text + "T12:00:00Z")! }
        XCTAssertEqual(["2026-12-24", "2025-03-03"].map { ConversationDay.title(day($0), now: day("2027-01-02"), calendar: calendar) }, ["Jueves 24 de diciembre", "3 de marzo de 2025"])
        XCTAssertEqual(ProposalDay.title(day("2027-01-02"), now: day("2026-12-31"), calendar: calendar), "Sábado 2 de enero")
        // Un mensaje con la hora corrida no repite un día que ya pasó.
        let back = ConversationDay.group(messages + [NovaMessage(role: .nova, content: "y", timestamp: date(9, 13))], calendar: calendar)
        XCTAssertEqual(back.map(\.messages.count), [1, 2, 2])
    }
}
