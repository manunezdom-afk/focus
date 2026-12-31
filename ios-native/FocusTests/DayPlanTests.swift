import XCTest
@testable import Focus

/// «Armar mi día»: qué va, a qué hora, cuánto toma, qué queda fuera, cómo se acepta entero y cómo se deshace.
@MainActor
final class DayPlanTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current
    /// Un martes cualquiera.
    private lazy var day = calendar.startOfDay(for: calendar.date(from: DateComponents(year: 2027, month: 1, day: 12)) ?? Date())

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Plan-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    private func at(_ hour: Double, _ days: Int = 0) -> Date {
        let date = calendar.date(byAdding: .day, value: days, to: day) ?? day
        return calendar.date(bySettingHour: Int(hour), minute: Int((hour * 60).rounded()) % 60, second: 0, of: date) ?? date
    }

    private func event(_ title: String, _ from: Double, _ to: Double, _ section: EventSection = .personal, days: Int = 0) -> FocusEvent {
        FocusEvent(title: title, startTime: at(from, days), endTime: at(to, days), section: section)
    }

    private func task(_ title: String, _ due: Int? = 0, _ priority: TaskPriority = .media, time: Double? = nil) -> FocusTask {
        FocusTask(title: title, priority: priority, dueDate: due.map { at(0, $0) }, dueTime: time.map { at($0, due ?? 0) })
    }

    private func plan(_ tasks: [FocusTask], _ events: [FocusEvent] = [], _ scope: DayPlan.Scope = .today, _ choices: [String: DayPlan.Choice] = [:], keeping: [String: Date] = [:],
                      facts: [(String, String)] = [], now: Double = 9, edit: (inout DayPlan.Sources) -> Void = { _ in }) -> DayPlan {
        var sources = DayPlan.Sources(events: events, tasks: tasks, about: AboutMe(facts.map { NovaMemory(category: .schedulingRule, key: $0.0, value: $0.1) }))
        edit(&sources)
        return DayPlanner(scope, from: sources, choices: choices, keeping: keeping, now: at(now), calendar: calendar).plan()
    }

    private func id(_ task: FocusTask) -> String { "task-" + task.id.uuidString }

    /// «Llamar al banco 9:15 (15)», en el orden en que queda; con el día si no es hoy.
    private func lines(_ plan: DayPlan) -> [String] {
        plan.added.map { item in
            let parts = calendar.dateComponents([.hour, .minute], from: item.slot.start), days = calendar.dateComponents([.day], from: day, to: item.slot.start).day ?? 0
            return "\(item.title) \(String(format: "%d:%02d", parts.hour ?? 0, parts.minute ?? 0)) (\(item.minutes))\(days > 0 ? " +\(days)" : "")"
        }
    }

    private func left(_ plan: DayPlan) -> [String] { plan.aside.map { "\($0.title): \($0.reason)" } }

    // MARK: Cuánto y cuándo

    func testEachThingTakesWhatItTakesAtAnHourThatMakesSense() {
        let plan = plan([task("Llamar al banco"), task("Comprar pan"), task("Escribir el informe")], [event("Reunión de equipo", 11, 12, .reunion)])
        XCTAssertEqual(lines(plan), ["Escribir el informe 9:15 (60)", "Llamar al banco 10:30 (15)", "Comprar pan 12:15 (30)"])
        XCTAssertEqual(plan.days.first?.rows.map(\.id).count, 4, "Con lo que ya tenía")
        XCTAssertEqual(plan.added.map(\.why), ["", "", ""], "Es para hoy: no hace falta decirlo en cada una")
        XCTAssertTrue(plan.aside.isEmpty)
    }

    func testWhatTheTitleSaysIsWhatItTakes() {
        let said: [(String, Int?)] = [
            ("Leer 20 minutos", 20), ("Repasar química 2 horas", 120), ("Caminar media hora", 30), ("Ensayar una hora y media", 90), ("Natación 1 h 30 min", 90), ("Ordenar 45 min", 45),
            ("Leer una hora", 60), ("Leer dos horas", 120), ("Leer veinte minutos", 20), ("Ordenar cuarenta y cinco minutos", 45), ("Ensayar dos horas y media", 150),
            ("Leer una hora y quince minutos", 75), ("Caminar tres cuartos de hora", 45), ("Caminar 3/4 de hora", 45), ("Caminar un cuarto de hora", 15), ("Caminar 1/2 hora", 30), ("Leer una hora y cuarto", 75),
            ("Leer treinta y cinco minutos", 35), ("Leer treinta y dos minutos", nil), ("Pedir una hora con el dentista", nil), ("Salir en una hora", nil), ("Tomar agua cada una hora", nil), ("Tomar agua cada dos horas", nil), ("Salir en veinte minutos", nil), ("Llamar a las dos", nil),
            ("Comprar dos entradas", nil), ("Reunión a las 3 hrs", nil), ("Tomar agua cada 2 horas", nil), ("Comprar 3 panes", nil), ("Salir en 20 minutos", nil), ("Leer 10 horas", nil),
        ]
        for (title, minutes) in said { XCTAssertEqual(DayPlanner.said(in: title), minutes, title) }
        XCTAssertEqual(plan([task("Leer 20 minutos")]).added.first?.minutes, 20)
    }

    func testItLearnsFromWhatItTookBefore() {
        let past = [14, 7].map { event("Regar las plantas", 18, 18.75, days: -$0) }
        XCTAssertEqual(plan([task("Regar las plantas")], past).added.first?.minutes, 45)
        XCTAssertEqual(plan([task("Regar las plantas")]).added.first?.minutes, 15)
    }

    func testADeadlineIsRespected() throws {
        let item = try XCTUnwrap(plan([task("Escribir el informe", 0, time: 13)], [event("Clase de inglés", 9, 11, .estudio)]).added.first)
        XCTAssertLessThanOrEqual(item.slot.end, at(13))
        XCTAssertGreaterThanOrEqual(item.slot.start, at(11))
        XCTAssertEqual(item.why.hasPrefix("Vence hoy a la"), true, item.why)
    }

    /// «Entregar el informe», a las 18:00, es hasta esa hora.
    func testHandingItInHappensBefore() throws {
        for title in ["Entregar el informe", "Enviar la postulación"] {
            let item = try XCTUnwrap(plan([task(title, 0, time: 18)]).added.first, title)
            XCTAssertLessThanOrEqual(item.slot.end, at(18), title); XCTAssertEqual(item.why, "Vence hoy a \(FocusSession.at(at(18)))", title)
        }
    }

    /// Una tarea breve con hora ya tiene la suya: se ve en el día, y ahí no va otra cosa.
    func testAShortTaskWithItsHourStaysThere() {
        let call = task("Llamar al banco", 0, time: 10), plan = plan([call, task("Escribir el informe")])
        XCTAssertEqual(plan.days.first?.fixed.map(\.title), ["Llamar al banco"])
        XCTAssertEqual(plan.added.map(\.title), ["Escribir el informe"])
        XCTAssertFalse(plan.added.contains { $0.slot.start < at(10.25) && $0.slot.end > at(10) })
    }

    func testTheirBestHoursAreForWhatNeedsAHead() throws {
        let night = [("energia", "Rindes mejor en la noche")]
        let item = try XCTUnwrap(plan([task("Escribir el informe")], facts: night, now: 14).added.first)
        XCTAssertGreaterThanOrEqual(item.slot.start, at(19))
        XCTAssertEqual(item.why, "En tu mejor rato")
        let usual = try XCTUnwrap(plan([task("Llamar al banco")], facts: night, now: 14).added.first)
        XCTAssertLessThan(usual.slot.start, at(15), "Un trámite no espera a la noche")
        // A quien se acuesta tarde y rinde de noche, de noche.
        let owl = night + [("ritmo_despertar", "Te levantas a las 11:00"), ("ritmo_dormir", "Te duermes a la 01:00")]
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(plan([task("Escribir el informe")], facts: owl, now: 11.5).added.first).slot.start, at(19))
    }

    func testLunchIsNotForErrands() {
        let plan = plan([task("Ordenar la pieza"), task("Llamar al banco")], [event("Reunión de equipo", 9, 13, .reunion)], now: 9)
        XCTAssertTrue(plan.added.allSatisfy { $0.slot.start >= at(14) }, "\(lines(plan))")
    }

    /// Lo que hay que hacer afuera, al volver de algo.
    func testAnErrandGoesOnTheWay() throws {
        let item = try XCTUnwrap(plan([task("Comprar pan")], [event("Dentista", 16, 17)], now: 9).added.first)
        XCTAssertEqual(item.slot.start, at(17.25))
        XCTAssertEqual(item.why, "De paso, después de «Dentista»")
        // Con un plazo antes, no se espera la vuelta.
        XCTAssertLessThanOrEqual(try XCTUnwrap(plan([task("Comprar el regalo de Ana", 0, time: 13)], [event("Dentista", 16, 17)]).added.first).slot.end, at(13))
    }

    /// Con el día lleno, el rato de la vuelta es para lo que hay que hacer afuera, no para lo más largo.
    func testTheWayBackIsForErrands() throws {
        let plan = plan(["Escribir el informe", "Llamar al banco", "Comprar pan", "Pagar la luz", "Ordenar la pieza", "Lavar la ropa", "Mandar el correo a Paula"].map { task($0) },
                        [event("Reunión de equipo", 11, 12.5, .reunion), event("Dentista", 16, 17)])
        XCTAssertEqual(try XCTUnwrap(plan.added.first { $0.title == "Comprar pan" }).slot.start, at(17.25), "\(lines(plan))")
    }

    /// Lo que se escribe como tarea es el trabajo de antes: «Terminar la presentación» es prepararla, no darla.
    func testTheTitleOfATaskSaysWhatItIs() {
        let said: [(String, AlertTheme)] = [
            ("Hacer la tarea de inglés", .study), ("Trabajo de historia", .study), ("Terminar el trabajo de historia", .study), ("Hacer la guía de física", .study), ("Hacer ejercicios de mate", .study),
            ("Terminar la presentación", .work), ("Preparar la disertación", .work), ("Armar el ppt", .work), ("Practicar la presentación", .practice), ("Subir la tarea", .send), ("Mandar la presentación", .send), ("Enviar la postulación", .send), ("Mandar un mensaje a Paula", .message),
            ("Trabajar en el proyecto", .work), ("Arreglar el bug", .work), ("Leer correo", .send), ("Cambiar la contraseña", .send), ("Imprimir documentos", .send), ("Cargar la tarjeta del metro", .send),
            ("Sacar la licencia", .paperwork), ("Permiso de circulación", .paperwork), ("Arreglar la llave", .chore), ("Armar el mueble", .chore), ("Cortar el pasto", .chore), ("Hacer la cama", .chore),
            ("Preparar la mochila", .luggage), ("Hacer la torta", .cooking), ("Hablar con el jefe", .talkWith), ("Imprimir la guía", .send), ("Ir al correo", .package), ("Felicitar a Pía", .message),
            ("Editar el video", .work), ("Diseño del folleto", .work), ("Hacer la lista del súper", .send), ("Publicar las fotos", .send), ("Pintar la pieza", .moving), ("Ver el departamento", .visit),
            ("Pedir hora al dentista", .arrange), ("Pedir una hora con el dentista", .arrange), ("Tomar hora con el oculista", .arrange), ("Sacar hora médica", .arrange), ("Buscar una hora para la peluquería", .arrange),
            ("Cambiar la hora del dentista", .arrange), ("Tomar la vitamina a la hora de almuerzo", AlertTheme(title: "Tomar la vitamina", section: .personal)),
            // Lo que ya se leía bien sigue igual.
            ("Trabajo de 9 a 18", .shift), ("Trabajo de noche", .shift), ("Clase de inglés", .lesson), ("Practicar inglés", .language), ("Comprar torta", .buy), ("Comprar pan", .buy), ("Llamar al banco", .call), ("Dentista", .dentist),
        ]
        for (title, theme) in said { XCTAssertEqual(AlertTheme(task: title), theme, title) }
        for title in ["Trabajo de 9 a 18", "Clase de inglés", "Dentista", "Presentación de ventas", "Cita con el banco"] { XCTAssertNil(AlertTheme.fit(task: title), "\(title): tiene su propia hora") }
        XCTAssertEqual(AlertTheme.fit(task: "Ir al banco")?.group, .out); XCTAssertEqual(AlertTheme.fit(task: "Llamar al banco")?.group, .desk)
        XCTAssertEqual(AlertTheme.fit(task: "Renovar el pasaporte")?.onWeekends, false); XCTAssertEqual(AlertTheme.fit(task: "Postular a la beca")?.onWeekends, true, "Sin ventanilla, cualquier día")
    }

    // MARK: Lo que no se inventa

    func testWhatDependsOnOthersWaitsForItsHour() {
        let visit = task("Dentista"), plan = plan([visit])
        XCTAssertTrue(plan.added.isEmpty)
        XCTAssertEqual(left(plan), ["Dentista: needsHour"])
        XCTAssertTrue(plan.isUseful)
        XCTAssertEqual([plan.headline(calendar), plan.detail(calendar)], ["Queda 1 cosa por decidir", "Elige tú a qué hora va."])
        let chosen = self.plan([visit], [], .today, [id(visit): DayPlan.Choice(start: at(16))])
        XCTAssertEqual(lines(chosen), ["Dentista 16:00 (60)"])
    }

    func testAskingForLessIsNotAskingForMore() {
        // Sin fecha van a lo más dos por día; lo de «Algún día» no se toca, y lo que ya tiene su rato tampoco.
        let undated = ["Ordenar la pieza", "Leer", "Escribir una carta", "Pintar la reja"].map { task($0, nil) }
        XCTAssertEqual(plan(undated).added.count, 2)
        XCTAssertEqual(plan(undated).added.first?.why, "Estaba sin fecha")
        XCTAssertTrue(plan([FocusTask(title: "Aprender a tejer", category: .algunDia)]).isEmpty)
        let done = FocusTask(title: "Llamar al banco", done: true, dueDate: at(0)), child = FocusTask(title: "Subtarea", dueDate: at(0), parentTaskId: UUID())
        let slot = event("Escribir el informe", 10, 11), linked = FocusTask(title: "Escribir el informe", dueDate: at(0), linkedEventId: slot.id)
        XCTAssertTrue(plan([done, child, linked], [slot]).added.isEmpty)
        XCTAssertTrue(plan([task("Excursión, todo el día")]).added.isEmpty)
        XCTAssertTrue(plan([task("Tomar la vitamina")]).added.isEmpty)
    }

    func testTheSameThingIsNotScheduledTwice() {
        XCTAssertTrue(plan([task("Escribir el informe")], [event("Escribir el informe", 16, 17)]).added.isEmpty)
        XCTAssertTrue(plan([task("Estudiar química")], [event("Estudiar para la prueba de química", 16, 17, .estudio)]).added.isEmpty)
    }

    // MARK: Lo que quedó de antes, los días que cuida

    func testWhatIsLateComesWithItsReason() {
        XCTAssertEqual(plan([task("Pagar la luz", -1)]).added.first?.why, "Quedó de ayer")
        XCTAssertEqual(plan([task("Pagar la luz", -4)]).added.first?.why, "Quedó del viernes")
        XCTAssertEqual(plan([task("Pagar la luz", -30)]).added.first?.why, "Atrasada")
        XCTAssertEqual(plan([task("Pagar la luz", 1)]).added.first?.why, "Vence mañana")
        XCTAssertTrue(plan([task("Pagar la luz", 6)]).added.isEmpty, "Falta: no se adelanta")
        // De noche se arma mañana, y lo que quedó de hoy pasa.
        let eve = plan([task("Pagar la luz"), task("Comprar pan", 1)], [], .tomorrow, now: 20)
        XCTAssertEqual(eve.added.map(\.why).sorted(), ["", "Quedó de hoy"])
        XCTAssertTrue(eve.added.allSatisfy { calendar.isDate($0.slot.start, inSameDayAs: at(0, 1)) })
        // De día, lo de hoy todavía se puede hacer hoy.
        XCTAssertEqual(plan([task("Pagar la luz"), task("Comprar pan", 1)], [], .tomorrow, now: 10).added.map(\.title), ["Comprar pan"])
    }

    func testAFreeDayOnlyTakesWhatIsForThatDay() {
        let free = [("libre_martes", "Prefieres dejar libres los martes")]
        XCTAssertEqual(plan([task("Pagar la luz"), task("Ordenar la pieza", nil)], facts: free).added.map(\.title), ["Pagar la luz"])
    }

    func testVacationAndCalmAndExams() {
        func mode(_ kind: FocusMode.Kind) -> (inout DayPlan.Sources) -> Void {
            { $0.modes.mode = FocusMode(kind: kind, from: self.at(0), until: self.at(0, 5)) }
        }
        let away = plan([task("Pagar la luz")], edit: mode(.vacation))
        XCTAssertTrue(away.added.isEmpty); XCTAssertTrue(away.isOnVacation)
        XCTAssertEqual(away.headline(calendar), "Estás de vacaciones")
        XCTAssertEqual(plan([task("Pagar la luz"), task("Ordenar la pieza", nil)], edit: mode(.calm)).added.map(\.title), ["Pagar la luz"])
        let goal = Goal(id: "leer", phrase: "Quieres leer más", block: "Leer", minutes: 30, perWeek: 3, section: .personal)
        XCTAssertEqual(plan([]) { $0.goals = [goal] }.added.map(\.title), ["Leer"])
        XCTAssertTrue(plan([]) { $0.goals = [goal]; mode(.exams)(&$0) }.added.isEmpty, "En pruebas no se insiste con las metas")
    }

    func testADayAfterLittleSleepIsLighter() {
        let plan = plan([task("Entregar el informe", 0, .alta), task("Ordenar la pieza", 0, .baja), task("Leer", nil)]) { $0.isLight = true }
        XCTAssertEqual(plan.added.map(\.title), ["Entregar el informe"])
    }

    // MARK: Estudio, costumbres y metas

    func testAnExamBringsItsStudy() throws {
        let exam = event("Prueba de química", 9, 10, .estudio, days: 1), plan = plan([], [exam], now: 14)
        let item = try XCTUnwrap(plan.added.first)
        XCTAssertEqual(item.source, .study(exam: exam.id))
        XCTAssertEqual(item.why, "«Prueba de química» es mañana")
        XCTAssertEqual(item.section, .estudio)
        // Si ya anotó estudiar, va lo suyo y no dos veces.
        XCTAssertEqual(self.plan([task("Estudiar química")], [exam], now: 14).added.map(\.title), ["Estudiar química"])
    }

    func testHabitsAndGoalsFindTheirPlace() throws {
        let habit = PersonalHabits.Weekly(id: "habit-3-yoga", title: "Yoga", weekday: 3, startMinutes: 18 * 60, durationMinutes: 60, section: .entrenamiento, isReminder: false, reminderOffsets: [30], weeks: 4)
        let goal = Goal(id: "ejercicio", phrase: "Quieres moverte más", block: "Ejercicio", minutes: 45, perWeek: 1, section: .entrenamiento, countsSection: true)
        let plan = plan([task("Pagar la luz")]) { $0.habits = [habit]; $0.goals = [goal] }
        XCTAssertEqual(lines(plan), ["Pagar la luz 9:15 (15)", "Yoga 18:00 (60)"], "El yoga ya cuenta para la meta")
        let yoga = try XCTUnwrap(plan.added.last)
        XCTAssertEqual(yoga.why, "Como todos los martes")
        XCTAssertEqual(yoga.event.reminderOffsets, [30], "Avisa como siempre")
        // Si a esa hora ya tiene algo, no va encima.
        XCTAssertFalse(self.plan([], [event("Reunión de equipo", 18, 19, .reunion)]) { $0.habits = [habit] }.added.contains { $0.title == "Yoga" })
        XCTAssertEqual(self.plan([]) { $0.goals = [goal] }.added.map(\.why), ["Tu meta: 1 por semana"])
    }

    // MARK: Una semana

    func testAWeekIsSpreadOut() throws {
        let tasks = ["Escribir el informe", "Preparar la presentación", "Estudiar química", "Ordenar la pieza", "Pagar la luz", "Llamar al banco"].map { task($0, 3) }
        let plan = plan(tasks, [], .week)
        XCTAssertEqual(plan.added.count, tasks.count)
        let perDay = plan.days.map(\.added.count).filter { $0 > 0 }
        XCTAssertGreaterThan(perDay.count, 1, "\(lines(plan))")
        XCTAssertLessThanOrEqual(perDay.max() ?? 0, 4, "\(lines(plan))")
        XCTAssertTrue(plan.added.allSatisfy { $0.slot.end <= at(0, 4) }, "Antes de que venzan")
        XCTAssertEqual(plan.days.count, 7)
        XCTAssertEqual(plan.added.first?.why, "Vence el viernes")
    }

    /// Con el día liviano caben dos metas; con el día cargado, una, y nunca dos veces la misma.
    func testALightDayHasRoomForTwoGoals() {
        let goals = [Goal(id: "ejercicio", phrase: "Quieres moverte más", block: "Ejercicio", minutes: 45, perWeek: 3, section: .entrenamiento, countsSection: true),
                     Goal(id: "leer", phrase: "Quieres leer más", block: "Leer", minutes: 30, perWeek: 3, section: .personal),
                     Goal(id: "idioma", phrase: "Quieres aprender italiano", block: "Practicar italiano", minutes: 30, perWeek: 3, section: .estudio)]
        let light = plan([]) { $0.goals = goals }.added
        XCTAssertEqual(light.count, 2, "\(light.map(\.title))"); XCTAssertEqual(Set(light.map(\.title)).count, 2)
        XCTAssertEqual(plan([], [event("Turno", 9.5, 17)]) { $0.goals = goals }.added.count, 1)
        let week = plan([], [], .week) { $0.goals = goals }
        XCTAssertTrue(week.days.allSatisfy { Set($0.added.map(\.title)).count == $0.added.count && $0.added.count <= 2 }, "\(lines(week))")
    }

    /// Cuando la semana que sigue se ve solo en parte, va la parte que le toca y no todo.
    func testAWeekSeenInPartGetsItsShare() {
        let goal = Goal(id: "leer", phrase: "Quieres leer más", block: "Leer", minutes: 30, perWeek: 3, section: .personal)
        // Un jueves: quedan cuatro días de esta semana y se ven tres de la otra.
        let thursday = at(9, 2), sources = DayPlan.Sources(goals: [goal]), plan = DayPlanner(.week, from: sources, now: thursday, calendar: calendar).plan()
        let days = plan.added.map { calendar.component(.weekday, from: $0.slot.start) }
        XCTAssertEqual(days.filter { (2...4).contains($0) }.count, 1, "\(days)")
        XCTAssertLessThanOrEqual(days.count, 4)
    }

    // MARK: Feriados

    /// El fin de semana y los feriados no se parte a las ocho ni se mandan trámites; una víspera es un día normal.
    func testADayOffStartsLaterAndHasNoErrands() throws {
        let whole = { (title: String) in FocusEvent(title: title, startTime: self.at(0), endTime: self.at(0, 1)) }
        let things = [task("Renovar el pasaporte", nil, .alta), task("Ordenar la pieza", nil, .alta)]
        XCTAssertEqual(Set(plan(things, now: 7).added.map(\.title)), ["Renovar el pasaporte", "Ordenar la pieza"])
        for name in ["Viernes Santo", "Feriado", "Día del Trabajo", "Fiestas Patrias", "Día de la Independencia"] {
            let plan = plan(things, now: 7) { $0.wholeDays = [whole(name)] }
            XCTAssertEqual(plan.added.map(\.title), ["Ordenar la pieza"], name)
            XCTAssertGreaterThanOrEqual(try XCTUnwrap(plan.added.first).slot.start, at(10), name)
        }
        for name in ["Víspera de Año Nuevo", "Retiro de equipo", "Día de la Madre"] { XCTAssertEqual(plan(things, now: 7) { $0.wholeDays = [whole(name)] }.added.count, 2, name) }
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(DayPlanner(.today, from: DayPlan.Sources(tasks: [task("Ordenar la pieza", nil, .alta)]), now: at(7, 4), calendar: calendar).plan().added.first).slot.start, at(10, 4), "Un sábado")
    }

    /// Año Nuevo y Navidad: sin que lo pidan, va solo lo que es para ese día; si lo piden, desde la tarde del 1.
    func testNothingIsOfferedOnNewYearsDay() throws {
        let goals = [Goal(id: "leer", phrase: "Quieres leer más", block: "Leer", minutes: 30, perWeek: 3, section: .personal),
                     Goal(id: "idioma", phrase: "Quieres aprender italiano", block: "Practicar italiano", minutes: 30, perWeek: 3, section: .estudio)]
        let eve = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 20))), first = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: eve)))
        var sources = DayPlan.Sources(tasks: [FocusTask(title: "Llamar a la abuela", dueDate: first), task("Ordenar la pieza", nil)], goals: goals, isOffer: true)
        XCTAssertEqual(DayPlanner(.tomorrow, from: sources, now: eve, calendar: calendar).plan().added.map(\.title), ["Llamar a la abuela"])
        sources.isOffer = false
        let asked = DayPlanner(.tomorrow, from: sources, now: eve, calendar: calendar).plan().added
        XCTAssertGreaterThan(asked.count, 1)
        XCTAssertTrue(asked.allSatisfy { calendar.component(.hour, from: $0.slot.start) >= 14 }, "\(asked.map(\.slot.start))")

        // La semana no le deja a ese día lo que se puede hacer antes, y la noche del 31 no se trabaja en algo que puede esperar.
        let morning = try XCTUnwrap(calendar.date(byAdding: .hour, value: -11, to: eve)), some = ["Preparar la presentación", "Escribir el informe", "Estudiar química", "Ordenar la pieza"].map { FocusTask(title: $0, dueDate: first) }
        let week = DayPlanner(.week, from: DayPlan.Sources(tasks: some, goals: goals), now: morning, calendar: calendar).plan().added
        XCTAssertFalse(week.contains { some.map(\.title).contains($0.title) && calendar.isDate($0.slot.start, inSameDayAs: first) }, "\(week.map(\.slot.start))")
        let late = try XCTUnwrap(calendar.date(byAdding: .hour, value: -3, to: eve)), dinner = FocusTask(title: "Preparar la cena", dueDate: calendar.startOfDay(for: eve))
        let night = DayPlanner(.today, from: DayPlan.Sources(tasks: [dinner] + ["Ordenar la pieza", "Escribir el informe"].map { FocusTask(title: $0, priority: .alta) }, goals: goals), now: late, calendar: calendar).plan().added
        XCTAssertTrue(night.contains { $0.title == "Preparar la cena" })
        XCTAssertTrue(night.allSatisfy { $0.title == "Preparar la cena" || calendar.component(.hour, from: $0.slot.end) <= 19 }, "\(night.map(\.title))")
        XCTAssertNil(QuietDay.idea(tasks: [task("Ordenar la pieza", nil)], events: [], about: AboutMe([]), seen: [], now: first.addingTimeInterval(11 * 3600), calendar: calendar))
    }

    /// Tres veces por semana, sin tres días seguidos; y de la semana que sigue, con un solo día a la vista, nada.
    func testAGoalIsSpreadOverTheWeek() {
        let goal = Goal(id: "ejercicio", phrase: "Quieres moverte más", block: "Ejercicio", minutes: 45, perWeek: 3, section: .entrenamiento, countsSection: true)
        let days = plan([], [], .week) { $0.goals = [goal] }.added.compactMap { calendar.dateComponents([.day], from: day, to: $0.slot.start).day }
        XCTAssertEqual(days.count, 3, "\(days)")
        XCTAssertTrue(zip(days, days.dropFirst()).allSatisfy { $1 - $0 > 1 }, "\(days)")
        XCTAssertLessThan(days.max() ?? 9, 6, "El lunes ya es otra semana")
    }

    /// Ir de una tienda a otra toma su rato; dos trámites desde el teléfono, no.
    func testThereIsTimeToGetToTheNextPlace() {
        let out = plan([task("Comprar pan"), task("Retirar el paquete")]).added, desk = plan([task("Llamar al banco"), task("Pagar la luz")]).added
        XCTAssertGreaterThanOrEqual(out[1].slot.start.timeIntervalSince(out[0].slot.end), 600)
        XCTAssertEqual(desk[1].slot.start, desk[0].slot.end)
    }

    // MARK: Lo que la persona cambia

    func testAChangeMovesOnlyWhatItMust() {
        let bank = task("Llamar al banco"), report = task("Escribir el informe"), bread = task("Comprar pan"), all = [bank, report, bread]
        let first = plan(all)
        XCTAssertEqual(lines(first), ["Escribir el informe 9:15 (60)", "Comprar pan 10:30 (30)", "Llamar al banco 11:15 (15)"])
        func after(_ choices: [String: DayPlan.Choice]) -> DayPlan { plan(all, [], .today, choices, keeping: first.starts.filter { choices[$0.key]?.start == nil }) }

        XCTAssertEqual(lines(after([id(report): DayPlan.Choice(start: at(16))])), ["Comprar pan 10:30 (30)", "Llamar al banco 11:15 (15)", "Escribir el informe 16:00 (60)"])
        // Más larga, se queda donde está y corre a la que quedó encima.
        let longer = after([id(report): DayPlan.Choice(minutes: 90)])
        XCTAssertEqual(longer.starts[id(report)], at(9.25)); XCTAssertEqual(longer.added.first { $0.task?.id == report.id }?.minutes, 90)
        XCTAssertGreaterThanOrEqual(longer.starts[id(bread)] ?? at(0), at(10.75))
        // «Hoy no» la deja abajo, y se puede volver a sumar.
        let without = after([id(bread): DayPlan.Choice(fate: .out)])
        XCTAssertEqual(left(without), ["Comprar pan: removed"]); XCTAssertEqual(without.added.count, 2)
        XCTAssertEqual(after([id(bread): DayPlan.Choice(fate: .wanted)]).added.count, 3)
        // «Ya la hice» también es un cambio por guardar.
        let done = after([id(bank): DayPlan.Choice(fate: .done), id(report): DayPlan.Choice(fate: .out), id(bread): DayPlan.Choice(fate: .out)])
        XCTAssertTrue(done.added.isEmpty); XCTAssertEqual(done.changes, 1)
    }

    func testWhatTheyChooseGoesWhereTheySay() {
        let report = task("Escribir el informe"), meeting = event("Reunión de equipo", 11, 12, .reunion)
        XCTAssertEqual(lines(plan([report], [meeting], .today, [id(report): DayPlan.Choice(start: at(11.5))])), ["Escribir el informe 11:30 (60)"], "Aunque se cruce")
        let tomorrow = plan([report], [meeting], .today, [id(report): DayPlan.Choice(start: at(10, 1))])
        XCTAssertEqual(lines(tomorrow), ["Escribir el informe 10:00 (60) +1"])
        XCTAssertEqual(tomorrow.days.count, 2, "Y ese día se muestra aparte")
        // Una hora que ya pasó no vale.
        XCTAssertFalse(plan([report], [], .today, [id(report): DayPlan.Choice(start: at(8))]).added.contains { $0.slot.start == at(8) })
    }

    func testAFullDaySaysWhatDidNotFit() {
        let day = event("Turno", 8, 21.5, .foco), plan = plan([task("Escribir el informe"), task("Ordenar la pieza", nil)], [day])
        XCTAssertTrue(plan.added.isEmpty)
        XCTAssertEqual(left(plan), ["Escribir el informe: noRoom"], "Lo que podía esperar no se nombra")
    }

    // MARK: Siempre

    /// Con cualquier agenda: nada encima de nada, nada en el pasado ni pasada la hora de dormir, nada de hoy perdido sin decirlo, y dos
    /// veces lo mismo da lo mismo.
    func testWhateverTheDayItAddsUp() {
        var seed: UInt64 = 7
        func roll(_ below: Int) -> Int { seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int((seed >> 33) % UInt64(below)) }
        let errands = ["Llamar al banco", "Comprar pan", "Escribir el informe", "Pagar la luz", "Ordenar la pieza", "Estudiar química", "Leer 20 minutos", "Enviar el correo", "Salir a caminar",
                       "Regar las plantas", "Retirar el paquete", "Preparar la presentación", "Dentista", "Lavar la ropa"]
        let busy = ["Reunión de equipo", "Clase de inglés", "Almuerzo con Ana", "Dentista", "Ensayo", "Turno"]
        for round in 0..<160 {
            let now = 7 + Double(roll(60)) / 4, scope = DayPlan.Scope.allCases[roll(3)]
            let tasks = (0..<roll(9)).map { _ in task(errands[roll(errands.count)], [nil, -1, 0, 0, 0, 1, 2, 4][roll(8)], TaskPriority.allCases[roll(3)], time: roll(6) == 0 ? 9 + Double(roll(12)) : nil) }
            let events = (0..<roll(8)).map { _ in let from = 8 + Double(roll(48)) / 4; return event(busy[roll(busy.count)], from, min(from + 0.5 + Double(roll(8)) / 4, 23.75), days: roll(3)) }
            let plan = plan(tasks, events, scope, now: now), all = plan.added, text = "vuelta \(round), \(scope), \(now): \(lines(plan))"
            for (index, item) in all.enumerated() {
                XCTAssertGreaterThanOrEqual(item.slot.start, at(now).addingTimeInterval(600), text)
                XCTAssertLessThanOrEqual(calendar.component(.hour, from: item.slot.end.addingTimeInterval(-60)), 21, text)
                XCTAssertGreaterThanOrEqual(item.minutes, 10, text)
                for other in all[(index + 1)...] { XCTAssertFalse(item.slot.start < other.slot.end && other.slot.start < item.slot.end, "\(item.title) y \(other.title), \(text)") }
                for wall in events { XCTAssertFalse(item.slot.start < wall.lastsUntil && wall.startTime < item.slot.end, "\(item.title) sobre \(wall.title), \(text)") }
            }
            XCTAssertEqual(Set(all.map(\.id)).count, all.count, text)
            if scope == .today {
                let told = Set(all.compactMap { $0.task?.id } + plan.aside.compactMap(\.task) + (plan.days.first?.fixed.map(\.id) ?? []))
                let names = Set(events.map { PersonalHabits.normalized($0.title) })
                for task in tasks where task.dueDate == at(0) && !names.contains(PersonalHabits.normalized(task.title)) && !told.contains(task.id) {
                    // La hora ya pasó: sigue en Tareas, y aquí busca otra.
                    XCTFail("«\(task.title)» se perdió, \(text)")
                }
            }
            XCTAssertEqual(plan, self.plan(tasks, events, scope, now: now), text)
        }
    }

    func testItIsQuickEvenWithALot() {
        let tasks = (0..<120).map { task(["Llamar al banco", "Comprar pan", "Escribir el informe", "Ordenar la pieza"][$0 % 4] + " \($0)", [nil, -2, 0, 1, 3][$0 % 5]) }
        let events = (0..<400).map { event("Reunión \($0)", 9 + Double($0 % 20) / 2, 9.5 + Double($0 % 20) / 2, .reunion, days: $0 % 60 - 45) }
        XCTAssertLessThan(Stopwatch.times { _ = plan(tasks, events, .week) }, 30, "Hoy son unas 6 veces")
    }

    // MARK: Lo que se dice

    func testItSaysItInAFewWords() {
        let some = [task("Llamar al banco"), task("Escribir el informe")]
        XCTAssertEqual(plan(some).offer(calendar), "Te armé el día")
        XCTAssertEqual(plan(some, now: 15).offer(calendar), "Te armé la tarde")
        XCTAssertEqual(plan(some, now: 19.5).offer(calendar), "Te armé la noche")
        XCTAssertEqual(plan([task("Llamar al banco", 1), task("Escribir el informe", 1)], [], .tomorrow, now: 20).offer(calendar), "Te armé el día de mañana")
        XCTAssertEqual(plan(some).tally, "2 cosas · 1 h 15 min")
        XCTAssertEqual(plan(some).headline(calendar), "Así puede quedar tu día")
        XCTAssertEqual(plan(some).detail(calendar), "Le busqué un rato a 2 cosas: 1 h 15 min en total.")
        XCTAssertEqual(plan(some).message(calendar), "Te armé el día:\n- 09:15 Escribir el informe\n- 10:30 Llamar al banco\n¿Lo dejo así?")
        XCTAssertEqual(plan([]).headline(calendar), "Hoy no hay nada por acomodar")
        XCTAssertEqual(plan([], now: 21.9).headline(calendar), "Por hoy ya está")
        XCTAssertEqual(DayPlan.Scope.usual(at: at(18), calendar: calendar), .today); XCTAssertEqual(DayPlan.Scope.usual(at: at(19), calendar: calendar), .tomorrow)
    }

    // MARK: Aceptarlo entero

    private func makeStore(_ tasks: [FocusTask], _ events: [FocusEvent] = [], now: Double = 9) -> FocusDataStore {
        NovaResponder.testReferenceDate = at(now)
        let store = FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                                        deleteEvent: { _, _ in }, deleteTask: { _, _ in }), restoreAccount: false, schedulesNotifications: false)
        for task in tasks { XCTAssertTrue(store.addTask(task)) }
        for event in events { XCTAssertTrue(store.addEvent(event)) }
        return store
    }

    func testAcceptingSavesEverythingAtOnceAndOneUndoBringsItBack() throws {
        let bank = task("Llamar al banco"), report = task("Escribir el informe", -1), bread = task("Comprar pan"), store = makeStore([bank, report, bread])
        let before = store.tasks, draft = store.dayPlan(.today)
        XCTAssertEqual(draft.added.count, 3)
        let plan = store.dayPlan(.today, choices: [id(bread): DayPlan.Choice(fate: .done)])
        XCTAssertTrue(store.applyDayPlan(plan))

        XCTAssertEqual(Set(store.events.map(\.title)), ["Llamar al banco", "Escribir el informe"])
        for task in [bank, report] {
            let saved = try XCTUnwrap(store.tasks.first { $0.id == task.id }), event = try XCTUnwrap(store.events.first { $0.linkedTaskIds == [task.id] })
            XCTAssertEqual(saved.linkedEventId, event.id)
            XCTAssertEqual(saved.dueDate.map(calendar.startOfDay(for:)), at(0), "La atrasada pasa a hoy")
        }
        XCTAssertEqual(store.tasks.first { $0.id == bread.id }?.done, true)
        XCTAssertFalse(store.dayPlan(.today).isUseful, "Ya no queda nada por acomodar")

        let receipt = try XCTUnwrap(store.pendingChange)
        XCTAssertEqual(receipt.text, "Armé tu día")
        XCTAssertTrue(store.undoChange(receipt))
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.tasks.sorted { $0.id.uuidString < $1.id.uuidString }, before.sorted { $0.id.uuidString < $1.id.uuidString })
        XCTAssertEqual(store.dayPlan(.today).added.count, 3)
        XCTAssertEqual(store.planBook, PlanBook(), "Tampoco queda como decidido")
    }

    func testWhatChangedMeanwhileIsNotTouched() throws {
        let bank = task("Llamar al banco"), report = task("Escribir el informe"), store = makeStore([bank, report]), plan = store.dayPlan(.today)
        XCTAssertTrue(store.toggleTaskWithUndo(bank.id))
        XCTAssertTrue(store.deleteTask(report.id))
        XCTAssertFalse(store.applyDayPlan(plan), "Ya no había nada que guardar")
        XCTAssertTrue(store.events.isEmpty)
    }

    func testTheOfferGoesAwayWhenAnsweredAndWhatIsNotedLaterComesBack() throws {
        let store = makeStore([task("Llamar al banco"), task("Escribir el informe")])
        let offer = try XCTUnwrap(store.offeredDayPlan())
        XCTAssertEqual(offer.added.count, 2)
        XCTAssertTrue(store.settleDayPlan(offer, accepting: false))
        XCTAssertNil(store.offeredDayPlan(), "Ya dijo que no")
        XCTAssertFalse(store.deskProposals(now: at(9)).contains { $0.kind == .scheduleTask }, "Tampoco de a una")
        XCTAssertEqual(store.dayPlan(.today).added.count, 2, "Si lo arma ella, están")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertNotNil(store.offeredDayPlan())

        store.declineDayPlan(offer)
        XCTAssertTrue(store.addTask(task("Comprar pan"))); XCTAssertTrue(store.addTask(task("Pagar la luz")))
        XCTAssertEqual(Set(try XCTUnwrap(store.offeredDayPlan()).added.map(\.title)), ["Comprar pan", "Pagar la luz"])
    }

    func testWhatTheyTookOutTodayStaysOutUntilTheyAdd() {
        let bread = task("Comprar pan"), store = makeStore([task("Llamar al banco"), task("Escribir el informe"), bread])
        XCTAssertTrue(store.applyDayPlan(store.dayPlan(.today, choices: [id(bread): DayPlan.Choice(fate: .out)])))
        XCTAssertEqual(left(store.dayPlan(.today)), ["Comprar pan: removed"])
        XCTAssertEqual(store.dayPlan(.today, choices: [id(bread): DayPlan.Choice(fate: .wanted)]).added.map(\.title), ["Comprar pan"])
        // Es de ese día: mañana vuelve a estar.
        XCTAssertTrue(store.planBook.has("Comprar pan", on: at(9), calendar: calendar)); XCTAssertFalse(store.planBook.has("Comprar pan", on: at(9, 1), calendar: calendar))
    }

    func testOneThingAloneIsNotADay() {
        let store = makeStore([task("Llamar al banco")])
        XCTAssertNil(store.offeredDayPlan())
        XCTAssertTrue(store.deskProposals(now: at(9)).contains { $0.kind == .scheduleTask }, "Basta con una propuesta")
    }

    /// Al anochecer, lo que es para hoy va antes que mañana: a mañana no se pasa lo que todavía cabe.
    func testAtNightWhatIsForTodayComesFirst() throws {
        let store = makeStore([task("Escribir el informe"), task("Preparar la mochila"), task("Pagar la luz", 1), task("Llamar al banco", 1), task("Ordenar la pieza", nil)], now: 19.25)
        let tonight = try XCTUnwrap(store.offeredDayPlan())
        XCTAssertEqual(tonight.scope, .today)
        XCTAssertEqual(Set(tonight.added.map(\.title)), ["Escribir el informe", "Preparar la mochila"], "Sin que lo pida, la noche no se llena con lo que puede esperar")
        XCTAssertEqual(tonight.offer(calendar), "Te armé la noche")
        store.declineDayPlan(tonight)
        let next = try XCTUnwrap(store.offeredDayPlan())
        XCTAssertEqual(next.scope, .tomorrow)
        XCTAssertTrue(Set(next.added.map(\.title)).isSuperset(of: ["Pagar la luz", "Llamar al banco"]))
        XCTAssertTrue(Set(next.added.map(\.title)).isDisjoint(with: ["Escribir el informe", "Preparar la mochila"]))
        // Cuando ya no cabe, sí.
        XCTAssertTrue(try XCTUnwrap(store.offeredDayPlan(now: at(21.25))).added.contains { $0.title == "Escribir el informe" })
    }

    func testWhatTheyDeclinedAloneDoesNotComeBackInsideAPlan() throws {
        let store = makeStore([task("Llamar al banco")])
        let alone = try XCTUnwrap(store.deskProposals(now: at(9)).first { $0.kind == .scheduleTask })
        XCTAssertTrue(store.decide(alone, accepting: false, now: at(9)))
        XCTAssertTrue(store.addTask(task("Comprar pan"))); XCTAssertTrue(store.addTask(task("Pagar la luz")))
        XCTAssertEqual(Set(try XCTUnwrap(store.offeredDayPlan()).added.map(\.title)), ["Comprar pan", "Pagar la luz"])
        XCTAssertEqual(store.dayPlan(.today).added.count, 3, "Si lo arma ella, está")
    }

    /// Lo que dijo que no dos días de la semana espera a la otra; lo que vence, no.
    func testWhatTheyDeclinedTwiceWaits() throws {
        let store = makeStore([task("Ordenar la pieza", nil), task("Leer", nil), task("Pagar la luz", 2)])
        for offset in 0...1 {
            NovaResponder.testReferenceDate = at(9, offset)
            let offer = try XCTUnwrap(store.offeredDayPlan(now: at(9, offset)))
            XCTAssertTrue(Set(offer.added.map(\.title)).isSuperset(of: ["Ordenar la pieza", "Leer"]))
            store.declineDayPlan(offer)
        }
        XCTAssertTrue(store.addTask(task("Llamar al banco", 2)))
        NovaResponder.testReferenceDate = at(9, 2)
        XCTAssertEqual(Set(try XCTUnwrap(store.offeredDayPlan(now: at(9, 2))).added.map(\.title)), ["Pagar la luz", "Llamar al banco"])
        XCTAssertEqual(store.dayPlan(.today, now: at(9, 2)).added.count, 4, "Si lo arma ella, está todo")
    }

    // MARK: En la conversación

    func testItIsWrittenOnceAndAnsweredWithAYes() throws {
        let bank = task("Llamar al banco"), report = task("Escribir el informe"), store = makeStore([bank, report])
        store.refreshHilanteInitiatives(now: at(9))
        let offer = try XCTUnwrap(store.pendingHilanteInitiative)
        XCTAssertEqual(offer.kind, .dayPlan)
        XCTAssertEqual(store.novaMessages.last?.content, "Te armé el día:\n- 09:15 Escribir el informe\n- 10:30 Llamar al banco\n¿Lo dejo así?")
        XCTAssertFalse(store.hilanteInitiatives.contains { $0.kind == .scheduleTask }, "Ni una más por separado")

        // Entretanto llegó algo a esa hora: se corre.
        XCTAssertTrue(store.addEvent(event("Reunión de equipo", 9.5, 10.5, .reunion)))
        XCTAssertTrue(store.acceptHilanteInitiative(offer.id, now: at(9.05)))
        let saved = try XCTUnwrap(store.events.first { $0.linkedTaskIds == [report.id] })
        XCTAssertGreaterThanOrEqual(saved.startTime, at(10.5))
        XCTAssertGreaterThan(try XCTUnwrap(store.events.first { $0.linkedTaskIds == [bank.id] }).startTime, at(9.25))
        XCTAssertFalse(store.events.contains { one in store.events.contains { $0.id != one.id && $0.startTime < one.endTime! && one.startTime < $0.endTime! } }, "Nada se cruza")
        XCTAssertNil(store.offeredDayPlan(now: at(9.1)))
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.events.map(\.title), ["Reunión de equipo"])
    }

    /// «¿Lo dejo así?» «Déjalo así»: aquí es un sí. A un aviso o a pasar algo a mañana, sigue siendo un no.
    func testLeaveItLikeThatIsAYes() {
        let offer = HilanteInitiative.Proposal.arrange(blocks: [], considered: [])
        for text in ["Déjalo así", "sí", "así está bien", "déjalo", "Me gusta"] { XCTAssertEqual(HilanteInitiativePlanner.decision(in: text, to: offer), true, text) }
        for text in ["no", "ahora no", "mejor no", "cancela"] { XCTAssertEqual(HilanteInitiativePlanner.decision(in: text, to: offer), false, text) }
        XCTAssertEqual(HilanteInitiativePlanner.decision(in: "Déjalo así", to: .moveTasks(taskIDs: [], to: at(0))), false)
        XCTAssertNil(HilanteInitiativePlanner.decision(in: "déjalo así pero sin el banco", to: offer), "Eso lo lee el asistente")
    }

    func testAskingForItNeedsNoAssistant() {
        let asks: [(String, DayPlan.Scope?)] = [
            ("organízame el día", nil), ("¿Me organizas el día?", nil), ("Ordéname el día, porfa", nil), ("ayúdame a organizar mi día", nil), ("¿me puedes organizar el día?", nil), ("quiero que me organices el día", nil),
            ("Hola Focus, ármame el día", nil), ("hazme un plan del día", nil), ("ordena mis tareas", nil), ("organiza mis pendientes", nil), ("organiza mi día de hoy", .today), ("organízame la tarde", .today),
            ("hazme un plan para hoy", .today), ("organízame mañana", .tomorrow), ("ármame el día de mañana", .tomorrow), ("hazme un plan para mañana", .tomorrow), ("organiza mi semana", .week), ("¿me ordenas la semana?", .week),
            ("vamos a planificar esta semana", .week),
        ]
        for (text, scope) in asks {
            let ask = DayAsk(text)
            XCTAssertNotNil(ask, text); XCTAssertEqual(ask?.scope, scope, text)
        }
        // Con algo más adentro, o si es otra cosa, lo lee el asistente.
        for text in ["reorganiza mi día", "organízame el día, tengo que estudiar y comprar pan", "organízame el día pero deja libre la tarde", "organiza la mañana", "organízame el lunes", "organiza mi próxima semana",
                     "no organices mi día", "¿cómo organizo mi día?", "recuérdame organizar mi día", "organizar el cumpleaños mañana", "ordenar la pieza hoy", "programa una reunión mañana", "acomoda lo que me queda",
                     "organiza mi día a las 5", "¿qué tengo hoy?", "hola", "mañana", "ordena todo", "quiero organizar mi día con mi mamá"] { XCTAssertNil(DayAsk(text), text) }
    }

    /// Sin cuenta y sin internet: se abre la hoja y nada se guarda todavía. Sin nada que acomodar, conversa el asistente.
    func testAskingForItWhileTalkingOpensTheSheet() {
        let store = makeStore([task("Llamar al banco"), task("Escribir el informe")])
        store.sendNovaMessage("Organízame el día")
        XCTAssertEqual(store.dayPlanAsked?.scope, .today)
        XCTAssertEqual(store.novaMessages.suffix(2).map(\.content), ["Organízame el día", "Te muestro cómo puede quedar tu día. Lo dejas así con un toque."])
        XCTAssertTrue(store.events.isEmpty); XCTAssertFalse(store.isNovaTyping); XCTAssertNil(store.homeReply, "Arriba no queda un aviso repetido")
        store.dayPlanAsked = nil
        store.sendNovaMessage("ármame mañana")
        XCTAssertNil(store.dayPlanAsked, "Mañana no hay nada por acomodar")
        XCTAssertNotNil(store.novaAccountGateText, "Eso sigue al asistente, que pide la cuenta")
    }

    func testAnsweringItSomewhereElseAnswersItInTheConversation() throws {
        let store = makeStore([task("Llamar al banco"), task("Escribir el informe")])
        store.refreshHilanteInitiatives(now: at(9))
        XCTAssertNotNil(store.pendingHilanteInitiative)
        XCTAssertTrue(store.applyDayPlan(try XCTUnwrap(store.offeredDayPlan())))
        XCTAssertNil(store.pendingHilanteInitiative)
    }
}

// MARK: - Medir sin depender del Mac

/// Las pruebas de velocidad corren aquí y en un Mac prestado que puede ir diez veces más lento: con un tope en segundos, el mismo código pasa en uno y falla en el otro.
/// Por eso se compara con un trabajo fijo, medido ahí mismo.
enum Stopwatch {
    /// Cuántas veces ese trabajo fijo toma esto, en su mejor intento.
    static func times(_ work: () throws -> Void) rethrows -> Double { try best(work) / best(fixedWork) }

    private static func best(_ work: () throws -> Void) rethrows -> TimeInterval {
        var best = TimeInterval.infinity
        for _ in 0..<3 {
            let start = ProcessInfo.processInfo.systemUptime
            try work()
            best = min(best, ProcessInfo.processInfo.systemUptime - start)
        }
        return best
    }

    /// Fechas y textos, como lo que hace la app.
    private static func fixedWork() {
        let calendar = Calendar.current, start = Date(timeIntervalSinceReferenceDate: 0)
        var seen: [String: Int] = [:]
        for index in 0..<4_000 {
            let day = calendar.date(byAdding: .day, value: index % 400, to: start) ?? start
            seen["Reunión \(calendar.component(.weekday, from: day)) \(index % 90)".folding(options: .diacriticInsensitive, locale: nil), default: 0] += 1
        }
        precondition(!seen.isEmpty)
    }
}
