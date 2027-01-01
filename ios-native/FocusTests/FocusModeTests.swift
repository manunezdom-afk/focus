import XCTest
@testable import Focus

@MainActor
final class FocusModeTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        return calendar
    }()

    /// Lunes 9 de marzo de 2026.
    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func event(_ title: String, _ start: Date, hours: Double = 1, section: EventSection = .estudio) -> FocusEvent {
        FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(hours * 3600), section: section)
    }

    private func days(_ events: [FocusEvent], now: Date) -> [FreeTime.Day] {
        FreeTime.days(events: events, tasks: [], about: AboutMe([]), now: now, calendar: calendar)
    }

    // MARK: Cuándo vale

    func testItLastsUntilTheLastDayIncluded() {
        let mode = FocusMode(kind: .vacation, from: at(10), until: at(10, day: 13), calendar: calendar)
        XCTAssertEqual([mode.from, mode.until], ["2026-03-09", "2026-03-13"])
        XCTAssertTrue(mode.covers(at(0), calendar: calendar) && mode.covers(at(23, 59, day: 13), calendar: calendar))
        XCTAssertFalse(mode.covers(at(0, day: 14), calendar: calendar) || mode.covers(at(23, day: 8), calendar: calendar))
        XCTAssertFalse(mode.isOver(at: at(23, 59, day: 13), calendar: calendar))
        XCTAssertTrue(mode.isOver(at: at(0, day: 14), calendar: calendar))
        // De viaje, el último día sigue siendo el 13.
        var tokyo = calendar
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let noon = tokyo.date(from: DateComponents(year: 2026, month: 3, day: 13, hour: 12))!
        XCTAssertTrue(mode.covers(noon, calendar: tokyo))
        XCTAssertTrue(mode.isOver(at: noon.addingTimeInterval(86_400), calendar: tokyo))
    }

    /// Hasta cuándo, con un toque. El 9 de marzo de 2026 es lunes.
    func testTheLengthsToChooseFrom() {
        func told(_ kind: FocusMode.Kind, _ events: [FocusEvent] = [], day: Int = 9) -> [String] {
            FocusMode.lengths(kind, events: events, now: at(10, day: day), calendar: calendar).map { "\($0.name): \($0.from.suffix(2)) a \($0.until.suffix(2))" }
        }
        XCTAssertEqual(told(.calm), ["Solo hoy: 09 a 09", "Hasta mañana: 09 a 10", "El fin de semana: 14 a 15", "Una semana: 09 a 15"])
        XCTAssertEqual(told(.calm, day: 14), ["Solo hoy: 14 a 14", "Hasta mañana: 14 a 15", "Una semana: 14 a 20"], "El sábado, «Hasta mañana» ya es el fin de semana")
        XCTAssertEqual(told(.calm, day: 15), ["Solo hoy: 15 a 15", "Hasta mañana: 15 a 16", "Una semana: 15 a 21"], "El domingo, «Solo hoy» es lo que queda")
        XCTAssertEqual(told(.vacation), ["El fin de semana: 14 a 15", "Una semana: 09 a 15", "Dos semanas: 09 a 22", "Un mes: 09 a 07"])
        XCTAssertEqual(told(.exams), ["Una semana: 09 a 15", "Dos semanas: 09 a 22"])
        let exams = [event("Prueba de química", at(9, day: 11)), event("Prueba de historia", at(9, day: 13))]
        XCTAssertEqual(told(.exams, exams).first, "Hasta tu última prueba: 09 a 13")
        let mode = FocusMode(kind: .vacation, from: "2026-03-09", until: "2026-03-15")
        XCTAssertEqual(mode.days(calendar: calendar), 7)
    }

    func testItSaysUntilWhen() {
        func label(_ from: Date, _ until: Date, now: Date) -> String {
            FocusMode(kind: .vacation, from: from, until: until, calendar: calendar).label(now: now, calendar: calendar)
        }
        XCTAssertEqual(label(at(0), at(0, day: 22), now: at(10)), "Vacaciones · hasta el 22 de marzo")
        XCTAssertEqual(label(at(0), at(0, day: 13), now: at(10)), "Vacaciones · hasta el viernes")
        XCTAssertEqual(label(at(0), at(0, day: 10), now: at(10)), "Vacaciones · hasta mañana")
        XCTAssertEqual(label(at(0), at(0), now: at(10)), "Vacaciones · hasta hoy")
        XCTAssertEqual(label(at(0, day: 12), at(0, day: 22), now: at(10)), "Vacaciones · desde el jueves")
    }

    func testWhatChangesInEachOne() {
        func mode(_ kind: FocusMode.Kind) -> FocusMode { FocusMode(kind: kind, from: "2026-03-09", until: "2026-03-13") }
        XCTAssertEqual(FocusMode.Kind.allCases.map { mode($0).notesLimit(3) }, [1, 1, 0])
        XCTAssertEqual(mode(.vacation).summaryMinutes(7 * 60 + 30), 10 * 60)
        XCTAssertEqual(mode(.vacation).summaryMinutes(11 * 60), 11 * 60, "Quien lo recibe más tarde lo sigue recibiendo a su hora")
        XCTAssertEqual(mode(.exams).summaryMinutes(7 * 60 + 30), 7 * 60 + 30)
        XCTAssertTrue(mode(.vacation).silences(.moveOverdue) && mode(.vacation).silences(.goal) && !mode(.vacation).silences(.eventReminder))
        XCTAssertTrue(mode(.exams).silences(.habit) && !mode(.exams).silences(.study) && !mode(.exams).silences(.scheduleTask))
        XCTAssertTrue([HilanteInitiative.Kind.morningBrief, .series, .study].allSatisfy(mode(.calm).silences))
        for kind in FocusMode.Kind.allCases {
            let line = mode(kind).line(now: at(10), calendar: calendar)
            XCTAssertTrue(line.count <= 200 && line.hasPrefix("\(kind.key): ") && line.contains("2026-03-13"), "\(line.count) · \(line)")
        }
    }

    // MARK: Conversando

    func testWhatTheConversationSaves() {
        func read(_ key: String, _ value: String, events: [FocusEvent] = []) -> FocusMode? {
            FocusMode(key: key, value: value, events: events, now: at(10), calendar: calendar)
        }
        XCTAssertEqual(read("modo_vacaciones", "hasta 2026-03-22"), FocusMode(kind: .vacation, from: "2026-03-09", until: "2026-03-22"))
        XCTAssertEqual(read("modo_vacaciones", "desde 2026-03-12 hasta 2026-03-22"), FocusMode(kind: .vacation, from: "2026-03-12", until: "2026-03-22"))
        XCTAssertEqual(read("modo_semana_de_pruebas", "hasta 2026-03-13")?.kind, .exams)
        XCTAssertEqual(read("modo_calma", "")?.until, "2026-03-11", "Sin fecha, la que propondría la hoja")
        XCTAssertEqual(read("modo_pruebas", "", events: [event("Prueba de historia", at(9, day: 12))])?.until, "2026-03-12")
        XCTAssertEqual(read("modo_vacaciones", "desde 2026-03-10"), FocusMode(kind: .vacation, from: "2026-03-10", until: "2026-03-16"), "Dijo cuándo sale: una semana")
        let trip = event("Vacaciones en familia", at(0, day: 10), hours: 24 * 9, section: .personal)
        XCTAssertEqual(read("modo_vacaciones", "desde 2026-03-10", events: [trip])?.until, "2026-03-18", "Lo que duran en su agenda")
        let coming = FocusMode(kind: .vacation, from: "2026-03-10", until: "2026-03-16")
        XCTAssertEqual(FocusMode(key: "modo_vacaciones", value: "hasta 2026-03-22", events: [], current: coming, now: at(10), calendar: calendar),
                       FocusMode(kind: .vacation, from: "2026-03-10", until: "2026-03-22"), "Cambió el último día, no el primero")
        XCTAssertEqual(FocusMode(key: "modo_calma", value: "hasta 2026-03-12", events: [], current: coming, now: at(10), calendar: calendar)?.from, "2026-03-09")
        XCTAssertNil(read("modo_vacaciones", "desde 2026-03-01"), "Ya pasó")
        XCTAssertNil(read("modo_vacaciones", "hasta 2026-03-01"), "Ya pasó")
        XCTAssertNil(read("modo_vacaciones", "hasta 2027-03-01"), "Un año no son vacaciones")
        XCTAssertNil(read("modo_avion", "hasta 2026-03-22"))
        XCTAssertTrue(FocusMode.isMode(key: "Modo vacaciones") && !FocusMode.isMode(key: "moda_favorita") && !FocusMode.isMode(key: "vacaciones"))
    }

    // MARK: Lo que ofrece

    func testItOffersAStudyPlanWhenTestsPileUp() throws {
        let tests = [event("Prueba de historia", at(9, day: 12)), event("Examen final de cálculo", at(11, day: 13)), event("Control médico", at(9, day: 11), section: .personal)]
        let offer = try XCTUnwrap(ModeBook().offer(events: tests, now: at(10), calendar: calendar))
        XCTAssertEqual(offer.title, "Tienes 2 pruebas en los próximos días")
        XCTAssertEqual(offer.mode, FocusMode(kind: .exams, from: "2026-03-09", until: "2026-03-13"))
        XCTAssertFalse(offer.isForToday, "Son de otros días: se ofrece en la pestaña Focus")
        XCTAssertNil(ModeBook().offer(events: Array(tests.prefix(1)), now: at(10), calendar: calendar), "Una sola no es una semana de pruebas")
        XCTAssertNil(ModeBook(mode: offer.mode).offer(events: tests, now: at(10), calendar: calendar))
        XCTAssertNotNil(ModeBook(mode: FocusMode(kind: .calm, from: "2026-03-01", until: "2026-03-08")).offer(events: tests, now: at(10), calendar: calendar), "Ese ya terminó")
        XCTAssertNil(ModeBook(declined: ["exams": at(9)]).offer(events: tests, now: at(10), calendar: calendar))
        XCTAssertNotNil(ModeBook(declined: ["exams": at(9).addingTimeInterval(-13 * 86_400)]).offer(events: tests, now: at(10), calendar: calendar))
    }

    func testItOffersVacationsOnlyForRealOnes() {
        func offer(_ title: String, _ start: Date, days: Double) -> ModeBook.Offer? {
            ModeBook().offer(events: [event(title, start, hours: days * 24, section: .personal)], now: at(10), calendar: calendar)
        }
        XCTAssertEqual(offer("Vacaciones en Pucón", at(0, day: 12), days: 10)?.mode, FocusMode(kind: .vacation, from: "2026-03-12", until: "2026-03-21"))
        XCTAssertEqual(offer("Vacaciones", at(0, day: 12), days: 4)?.title, "Se vienen tus vacaciones")
        XCTAssertEqual(offer("Viaje al sur", at(0, day: 8), days: 5)?.title, "Estás de vacaciones")
        XCTAssertEqual(offer("Vacaciones", at(0, day: 12), days: 4)?.isForToday, false)
        XCTAssertEqual(offer("Viaje al sur", at(0, day: 8), days: 5)?.isForToday, true, "Ya empezaron: también se ofrece en Hoy")
        XCTAssertNil(offer("Definir las vacaciones con Ana", at(12), days: 1 / 24), "Hablar de ellas no es estar de vacaciones")
        XCTAssertNil(offer("Viaje al trabajo", at(18), days: 1 / 24))
        XCTAssertNil(offer("Vacaciones", at(0, day: 25), days: 10), "Falta mucho")
    }

    func testComingBackCountsWhatWasWaiting() {
        // Terminaron solas: nadie tuvo que decirlo.
        let book = ModeBook(mode: FocusMode(kind: .vacation, from: "2026-03-01", until: "2026-03-08"))
        let tasks = [FocusTask(title: "Pagar la luz", dueDate: at(0, day: 5)), FocusTask(title: "Informe", dueDate: at(0)), FocusTask(title: "Sin fecha"),
                     FocusTask(title: "La otra semana", dueDate: at(0, day: 16)), FocusTask(title: "Lista", done: true, dueDate: at(0, day: 5))]
        XCTAssertEqual(book.waiting(tasks, now: at(10), calendar: calendar), 2)
        XCTAssertEqual(book.waiting(tasks, now: at(10, day: 14), calendar: calendar), 0, "Días después ya no es la vuelta")
        XCTAssertEqual(ModeBook(ended: FocusMode(kind: .exams, from: "2026-03-01", until: "2026-03-08")).waiting(tasks, now: at(10), calendar: calendar), 0)
    }

    func testOnlyMorningWakeUpsAreTurnedOff() {
        func alarm(_ title: String, _ start: Date) -> FocusEvent {
            var event = FocusEvent(title: title, startTime: start, section: .reminder, isReminder: true)
            event.alarm = true
            return event
        }
        let mode = FocusMode(kind: .vacation, from: "2026-03-10", until: "2026-03-13")
        let list = [alarm("Despertar", at(7, day: 10)), alarm("Alarma", at(6, 30, day: 11)), alarm("Levantarme temprano", at(7, day: 12)),
                    alarm("Tomar el remedio", at(8, day: 10)), alarm("Despertar", at(7, day: 16)), alarm("Alarma", at(16, day: 10)), alarm("Despertar", at(7))]
        XCTAssertEqual(FocusMode.wakeUps(in: list, mode: mode, now: at(5), calendar: calendar).map(\.id), list.prefix(3).map(\.id))
    }

    // MARK: Las pruebas

    func testWhatIsATest() {
        for title in ["Prueba de historia", "Examen de grado", "Control 2 de física", "Solemne de derecho romano", "PAES", "Disertación de biología", "Certamen 1", "Examen final"] {
            XCTAssertTrue(StudyPlan.isExam(title), title)
        }
        // Una sola de estas palabras puede ser de la salud o del trabajo: hace falta que esté en estudio.
        for title in ["Prueba", "Examen", "Control", "Presentación al curso", "Prueba de Ana"] {
            XCTAssertFalse(StudyPlan.isExam(title), title)
            XCTAssertTrue(StudyPlan.isExam(title, isStudy: true), title)
        }
        for title in ["Control médico", "Examen de sangre", "Estudiar para la prueba", "Prueba de vestido", "Reunión de control de calidad", "Prueba de esfuerzo", "Defensa personal",
                      "Pagar la inscripción", "Fútbol", "Probar la bici", "Corregir pruebas de historia", "Control con la doctora"] {
            XCTAssertFalse(StudyPlan.isExam(title) || StudyPlan.isExam(title, isStudy: true), title)
        }
    }

    func testTheBlockSaysWhatToStudy() {
        let names = ["Prueba de historia": "Estudiar historia", "Examen final de cálculo": "Estudiar cálculo", "Control 2 de física": "Estudiar física",
                     "Prueba matemáticas": "Estudiar matemáticas", "Prueba de la Revolución Francesa": "Estudiar Revolución Francesa", "Examen": "Estudiar para el examen",
                     "Prueba": "Estudiar para la prueba", "PAES": "Estudiar para la PAES", "Disertación de historia": "Preparar la disertación de historia",
                     "Solemne de derecho romano": "Estudiar derecho romano", "Prueba de historia con la profe Ana": "Estudiar historia", "Certamen 1": "Estudiar para el certamen 1",
                     "Historia: prueba global": "Estudiar para «Historia: prueba global»"]
        for (exam, block) in names { XCTAssertEqual(StudyPlan.title(for: exam), block) }
    }

    /// Un rato lo antes posible, otro el día antes y ninguno encima de lo que ya tiene.
    func testThePlanSpreadsTheBlocks() {
        let history = event("Prueba de historia", at(9, day: 13)), physics = event("Control de física", at(11, day: 12))
        let agenda = [history, physics, event("Clases", at(8), hours: 8), event("Clases", at(8, day: 10), hours: 8), event("Clases", at(8, day: 11), hours: 8),
                      event("Fútbol", at(18, day: 11), hours: 2, section: .entrenamiento)]
        let exams = StudyPlan.exams(in: agenda, now: at(16), days: 7, calendar: calendar)
        XCTAssertEqual(exams.map(\.title), ["Control de física", "Prueba de historia"])
        let plan = StudyPlan.plan(for: exams, events: agenda, days: days(agenda, now: at(16)), best: nil, now: at(16), calendar: calendar)
        XCTAssertEqual(plan.filter { $0.examID == physics.id }.count, 3)
        XCTAssertEqual(plan.filter { $0.examID == history.id }.count, 3)
        for block in plan {
            let exam = exams.first { $0.id == block.examID }!
            XCTAssertLessThan(block.slot.end, exam.startTime)
            XCTAssertFalse(agenda.contains { $0.startTime < block.slot.end && $0.lastsUntil > block.slot.start }, "Encima de algo: \(block)")
        }
        for (one, other) in zip(plan, plan.dropFirst()) { XCTAssertLessThanOrEqual(one.slot.end, other.slot.start) }
        for (_, blocks) in Dictionary(grouping: plan, by: { calendar.startOfDay(for: $0.slot.start) }) { XCTAssertLessThanOrEqual(blocks.count, StudyPlan.perDay) }
        for exam in exams {
            let own = plan.filter { $0.examID == exam.id }.map { calendar.startOfDay(for: $0.slot.start) }
            XCTAssertEqual(Set(own).count, own.count, "Uno por prueba al día")
        }
    }

    func testWhatIsAlreadyPlannedCounts() {
        let exam = event("Prueba de historia", at(9, day: 12)), planned = event("Repasar historia", at(17, day: 10))
        let agenda = [exam, planned, event("Estudiar cálculo", at(17, day: 11))]
        XCTAssertEqual(StudyPlan.blocks(for: exam, in: agenda, calendar: calendar).map(\.id), [planned.id])
        let plan = StudyPlan.plan(for: [exam], events: agenda, days: days(agenda, now: at(10)), best: nil, now: at(10), calendar: calendar)
        XCTAssertEqual(plan.count, 2)
        XCTAssertFalse(plan.contains { calendar.isDate($0.slot.start, inSameDayAs: at(12, day: 10)) }, "Ese día ya la estudia")
    }

    func testTomorrowsTestGetsOneBlockToday() {
        let exam = event("Prueba de historia", at(9, day: 10))
        let plan = StudyPlan.plan(for: [exam], events: [exam], days: days([exam], now: at(15)), best: nil, now: at(15), calendar: calendar)
        XCTAssertEqual(plan.map(\.slot.start), [at(17)])
        // En plena tarde libre, dentro de un rato: lo que queda del día también sirve.
        let evening = StudyPlan.plan(for: [exam], events: [exam], days: days([exam], now: at(17, 30)), best: nil, now: at(17, 30), calendar: calendar)
        XCTAssertEqual(evening.map(\.slot.start), [at(18, 15)])
        // Muy tarde para hoy y la prueba es temprano: no se inventa un rato de noche.
        XCTAssertTrue(StudyPlan.plan(for: [exam], events: [exam], days: days([exam], now: at(21, 45)), best: nil, now: at(21, 45), calendar: calendar).isEmpty)
        // La de esta tarde alcanza a repasarse en la mañana.
        let today = event("Prueba de historia", at(16))
        let review = StudyPlan.plan(for: [today], events: [today], days: days([today], now: at(9)), best: nil, now: at(9), calendar: calendar)
        XCTAssertEqual(review.count, 1)
        XCTAssertEqual(review.first?.slot.start, at(9, 45))
    }

    func testTheSameStudySaidAnotherWay() {
        let isSame = StudyPlan.sameStudy(as: "Estudiar para la prueba de historia")
        for title in ["Estudiar historia", "Repasar historia para el viernes", "estudiar para la prueba de Historia"] { XCTAssertTrue(isSame(title), title) }
        for title in ["Estudiar cálculo", "Prueba de historia", "Estudiar para el examen", "Historia de la familia"] { XCTAssertFalse(isSame(title), title) }
        XCTAssertTrue(StudyPlan.sameStudy(as: "Comprar pan")("comprar pan"))
        XCTAssertFalse(StudyPlan.sameStudy(as: "Estudiar para la prueba")("Estudiar para el examen"), "Sin el ramo no se sabe si es la misma")
    }

    func testStudyingForATestIsOfferedOnce() {
        let exam = event("Prueba de historia", at(9, day: 13))
        let step = StudyPlan.Step(block: .init(examID: exam.id, title: "Estudiar historia", slot: DateInterval(start: at(17), duration: 3600)), exam: exam)
        let noted = FocusTask(title: "Estudiar para la prueba de historia", dueDate: at(0)), bread = FocusTask(title: "Comprar pan", dueDate: at(0))
        func offers(_ tasks: [FocusTask], _ events: [FocusEvent] = [], study: StudyPlan.Step?) -> [String] {
            HilanteInitiativePlanner.candidates(tasks: tasks, events: events, now: at(10), calendar: calendar, study: study).compactMap {
                switch $0.proposal {
                case .scheduleTask(let id, _, _): return tasks.first { $0.id == id }?.title
                case .addHabit(let title, _, _, _, _, _): return title
                default: return nil
                }
            }
        }
        XCTAssertEqual(offers([bread], study: step), ["Estudiar historia", "Comprar pan"])
        XCTAssertEqual(Set(offers([noted, bread], study: step)), [noted.title, bread.title], "Se agenda la tarea que ya anotó, no otra igual")
        XCTAssertEqual(offers([noted, bread], [event("Estudiar historia", at(17))], study: nil), [bread.title], "Hoy ya tiene ese rato")
    }

    func testTheProposalTellsWhyAndWhen() {
        let exam = event("Prueba de historia", at(9, day: 13))
        let block = StudyPlan.Block(examID: exam.id, title: "Estudiar historia", slot: DateInterval(start: at(17), duration: 3600))
        XCTAssertEqual(StudyPlan.message(block, exam: exam, now: at(10), calendar: calendar),
                       "Tienes «Prueba de historia» el viernes. Hoy a las 17:00 tienes libre: ¿agendo 1 h de «Estudiar historia»?")
    }
}
