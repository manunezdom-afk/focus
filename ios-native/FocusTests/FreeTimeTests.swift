import XCTest
@testable import Focus

/// «Libre» en Agenda: cuándo hay tiempo y qué cabe, según su agenda y lo que Focus sabe de ella.
@MainActor
final class FreeTimeTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    /// Marzo de 2026: el 10 es martes y el 15, domingo.
    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func about(_ facts: [(String, String)]) -> AboutMe {
        AboutMe(facts.map { NovaMemory(category: .schedulingRule, key: $0.0, value: $0.1) })
    }

    private func days(_ events: [FocusEvent] = [], _ tasks: [FocusTask] = [], _ facts: [(String, String)] = [], now: Date? = nil) -> [FreeTime.Day] {
        FreeTime.days(events: events, tasks: tasks, about: about(facts), now: now ?? date(10, 9, 50), calendar: calendar)
    }

    func testItShowsTheFreeTimeBetweenThings() {
        let events = [
            FocusEvent(title: "Clase", startTime: date(10, 11), endTime: date(10, 13)),
            FocusEvent(title: "Reunión", startTime: date(10, 12), endTime: date(10, 14)),
            // Un recordatorio no ocupa el rato; algo sin término conocido, una hora.
            FocusEvent(title: "Pastilla", startTime: date(10, 15), isReminder: true),
            FocusEvent(title: "Dentista", startTime: date(10, 16), endTime: date(10, 16, 5), inferredDuration: true),
            FocusEvent(title: "Cancelada", startTime: date(10, 18), endTime: date(10, 20), status: .cancelled),
            FocusEvent(title: "Toda la tarde", startTime: date(11, 8), endTime: date(11, 21, 45))
        ]
        let found = days(events)
        XCTAssertEqual(found.count, 7)
        XCTAssertEqual(found[0].gaps.map(\.start), [date(10, 10), date(10, 14), date(10, 17)])
        XCTAssertEqual(found[0].gaps.map(\.end), [date(10, 11), date(10, 16), date(10, 22)])
        XCTAssertFalse(found[0].isWide)
        XCTAssertTrue(found[1].gaps.isEmpty, "Un cuarto de hora no alcanza para nada")
        XCTAssertTrue(found[2].isWide)
        XCTAssertEqual(found[2].minutes, 14 * 60)
        XCTAssertTrue(days(now: date(10, 21, 50))[0].gaps.isEmpty, "Hoy ya no queda")
        // «Nada agendado» es de verdad nada: ni un recordatorio, ni algo muy tarde.
        let quiet = days([FocusEvent(title: "Pastilla", startTime: date(11, 15), isReminder: true),
                          FocusEvent(title: "Vuelo", startTime: date(12, 22, 30), endTime: date(13, 2))])
        XCTAssertEqual(quiet.prefix(5).map(\.isWide), [true, false, false, false, true])
    }

    func testItKnowsThePersonsDay() {
        let found = days([], [], [("ritmo_despertar", "Te levantas a las 07:00"), ("ritmo_dormir", "Te duermes a las 22:00"),
                                  ("horario_propio", "Clases lunes y miércoles de 10 a 13"), ("libre_domingos", "Prefieres dejar libres los domingos"),
                                  ("libre_almuerzo", "Prefieres dejar libre la hora de almuerzo")])
        XCTAssertEqual(found[1].gaps.map(\.start), [date(11, 8), date(11, 14, 30)])
        XCTAssertEqual(found[1].gaps.map(\.end), [date(11, 10), date(11, 21)])
        XCTAssertEqual(found.filter(\.isKeptFree).map(\.date), [date(15)])
    }

    func testBusyAndFreeHoursAreReadAsPeopleSayThem() {
        func busy(_ text: String) -> [String] { AboutMe.busyBlocks(AboutMe.fold(text)).map { "\($0.days.sorted()) \($0.from)-\($0.to)" } }
        XCTAssertEqual(busy("Tienes ocupado de lunes a viernes, todo el día"), ["[2, 3, 4, 5, 6] 540-1080"])
        XCTAssertEqual(busy("Tienes ocupadas las mañanas de lunes a viernes"), ["[2, 3, 4, 5, 6] 480-780"])
        XCTAssertEqual(busy("Trabajas de martes a sábado de 9:30 a 18:00"), ["[3, 4, 5, 6, 7] 570-1080"])
        XCTAssertEqual(busy("Lunes de 10 a 1 y viernes de 3 a 5"), ["[2] 600-780", "[6] 900-1020"])
        XCTAssertEqual(busy("Trabajas de 06:00 a 14:00 los sábados"), ["[7] 360-840"])
        XCTAssertEqual(busy("Tus horas ocupadas cambian cada semana"), [])
        XCTAssertEqual(busy("Trabajas por turnos"), [], "Sin días ni horas no se supone nada")
        for said in ["Trabajas de lunes a viernes de 8 am a 5 pm", "De lunes a viernes, 8:00 a 17:00", "Lunes a viernes entre las 8 y las 17",
                     "De lunes a viernes de 8 de la mañana a 5 de la tarde", "De 8 a 5 de la tarde de lunes a viernes", "Días de semana 8 a.m. - 5 p.m."] {
            XCTAssertEqual(busy(said), ["[2, 3, 4, 5, 6] 480-1020"], said)
        }
        XCTAssertEqual(busy("Clases martes y jueves de 8 a 10 de la noche"), ["[3, 5] 1200-1320"])
        XCTAssertEqual(busy("Entrenas de lunes a viernes de 6 a 7 de la mañana"), ["[2, 3, 4, 5, 6] 360-420"])
        XCTAssertEqual(busy("De 9 a 13 y de 15 a 18, de lunes a viernes"), ["[2, 3, 4, 5, 6] 540-780", "[2, 3, 4, 5, 6] 900-1080"])
        XCTAssertEqual(busy("Los sábados tienes turno de 22 a 6"), ["[7] 1320-1439", "[1] 0-360"])
        XCTAssertEqual(busy("Clases lunes de 9 y media a 11 y los viernes en la tarde"), ["[2] 570-660", "[6] 840-1140"])
        XCTAssertEqual(busy("Los lunes tienes de 2 a 3 clases"), [])

        func kept(_ text: String) -> [String] { AboutMe.keptBlocks(AboutMe.fold(text)).map { "\($0.days.count) \($0.from)-\($0.to)" } }
        XCTAssertEqual(kept("Prefieres dejar libres las noches"), ["7 1200-1439"])
        XCTAssertEqual(kept("Los jueves en la noche"), ["1 1200-1439"])
        XCTAssertEqual(kept("Los fines de semana en la mañana"), ["2 480-780"])
        XCTAssertEqual(kept("Después de las 7"), ["7 1140-1439"])
        XCTAssertEqual(kept("Prefieres dejar libres los domingos"), [], "Es el día entero")
        XCTAssertEqual(kept("No necesitas dejar libre ningún momento fijo"), [])
        XCTAssertEqual(kept("Los domingos y las noches"), ["7 1200-1439"])
        XCTAssertEqual(kept("Sábados y domingos en la mañana"), ["2 480-780"])
        XCTAssertEqual(kept("Los sábados de 10 a 13"), ["1 600-780"])
        XCTAssertEqual(kept("Después de las 8 de la noche"), ["7 1200-1439"])
        func whole(_ text: String) -> [Int] { AboutMe.keptDays(AboutMe.fold(text)).sorted() }
        XCTAssertEqual(whole("Los domingos y las noches"), [1])
        XCTAssertEqual(whole("Prefieres dejar libres las noches y los domingos"), [1])
        XCTAssertEqual(whole("Los sábados de 10 a 13"), [])
        XCTAssertEqual(whole("Sábados y domingos en la mañana"), [])
        XCTAssertEqual(whole("Los fines de semana"), [1, 7])
    }

    func testEachTaskGoesWhereItFits() throws {
        let urgent = FocusTask(title: "Informe", priority: .alta, dueDate: date(11), dueTime: date(11, 12))
        let overdue = FocusTask(title: "Pagar la luz", dueDate: date(8)), whenever = FocusTask(title: "Ordenar fotos")
        let done = FocusTask(title: "Lista", done: true, dueDate: date(10))
        let placed = FocusTask(title: "Ya agendada", dueDate: date(10))
        let events = [FocusEvent(title: "Clase", startTime: date(10, 11), endTime: date(10, 13)),
                      FocusEvent(title: "Ya agendada", startTime: date(10, 14), endTime: date(10, 15), linkedTaskIds: [placed.id])]
        let found = days(events, [whenever, urgent, done, placed, overdue], [("energia_manana", "Rindes mejor en la mañana")])
        let slots = found.flatMap(\.gaps).compactMap { gap in gap.task.map { ($0.title, gap.slot!) } }
        XCTAssertEqual(slots.map(\.0), ["Pagar la luz", "Ordenar fotos", "Informe"])
        XCTAssertEqual(slots[0].1, DateInterval(start: date(10, 10), end: date(10, 10, 15)), "Pagar una cuenta no toma una hora")
        // Lo importante, mañana en la mañana: antes de su plazo y cuando rinde mejor.
        XCTAssertEqual(slots[2].1, DateInterval(start: date(11, 8), end: date(11, 9)))
        XCTAssertTrue(found.allSatisfy { day in day.gaps.allSatisfy { gap in gap.slot.map { $0.start >= gap.start && $0.end <= gap.end } ?? true } })

        XCTAssertNil(days([], [FocusTask(title: "Tarde", dueDate: date(10), dueTime: date(10, 10, 15))]).flatMap(\.gaps).first { $0.task != nil }, "Después de su plazo no sirve")
        // Se agendó ayer y no se hizo, o su hora ya pasó: también buscan su rato.
        let missed = FocusEvent(title: "Estudiar", startTime: date(9, 10), endTime: date(9, 11), linkedTaskIds: [whenever.id])
        XCTAssertEqual(days([missed], [whenever]).flatMap(\.gaps).compactMap(\.task?.title), ["Ordenar fotos"])
        let lateToday = FocusTask(title: "Enviar informe", priority: .alta, dueDate: date(10), dueTime: date(10, 9))
        XCTAssertEqual(days([], [whenever, lateToday])[0].gaps.first?.task?.title, "Enviar informe")
        let sunday = days([], [whenever], [("libre_domingos", "Prefieres dejar libres los domingos")], now: date(15, 9))
        XCTAssertNil(sunday[0].gaps.first { $0.task != nil })
        XCTAssertNotNil(sunday[1].gaps.first { $0.task != nil })
    }

    func testSchedulingJoinsTheTaskAndItsEvent() throws {
        FocusLocalStore.useTestingDirectory(FileManager.default.temporaryDirectory.appendingPathComponent("Libre-" + UUID().uuidString))
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false), task = FocusTask(title: "Informe")
        store.addTask(task)
        let start = Date().addingTimeInterval(86_400)
        XCTAssertNotNil(store.schedule(task.id, from: start, to: start.addingTimeInterval(3600)))
        XCTAssertEqual(store.events.map(\.linkedTaskIds), [[task.id]])
        XCTAssertEqual(store.tasks.first?.linkedEventId, store.events.first?.id)
        XCTAssertEqual(store.tasks.first?.dueDate, Calendar.current.startOfDay(for: start), "Deja de estar en «Algún día»")
        XCTAssertNil(store.freeDays(about: AboutMe([])).flatMap(\.gaps).first { $0.task != nil }, "Ya tiene su rato")
        XCTAssertNil(store.schedule(UUID(), from: start, to: start.addingTimeInterval(3600)))
    }

    /// Lo que promete «Desde ahora, Focus»: ni propuestas ni avisos encima de eso.
    func testProposalsAndTipsRespectBusyHoursAndFreeDays() {
        let task = FocusTask(title: "Lavar el auto", dueDate: date(10)), late = FocusTask(title: "Pagar la luz", dueDate: date(14))
        func found(_ facts: [(String, String)], _ tasks: [FocusTask], _ now: Date) -> [HilanteInitiative] {
            HilanteInitiativePlanner.candidates(tasks: tasks, events: [], now: now, calendar: calendar, about: about(facts))
        }
        let work = [("horario_completo", "Tienes ocupado de lunes a viernes, todo el día")], sundays = [("libre_domingos", "Prefieres dejar libres los domingos")]
        guard case .scheduleTask(_, let start, _)? = found(work, [task], date(10, 10)).first(where: { $0.kind == .scheduleTask })?.proposal else { return XCTFail("Falta la propuesta") }
        XCTAssertEqual(start, date(10, 18, 15), "Con un respiro después de lo ocupado")
        XCTAssertNotNil(found([], [late], date(15, 10)).first { $0.kind == .moveOverdue })
        XCTAssertNil(found(sundays, [late], date(15, 10)).first { $0.kind == .moveOverdue })
        XCTAssertNotNil(found([], [late], date(14, 21)).first { $0.kind == .eveningWrap })
        XCTAssertNil(found(sundays, [late], date(14, 21)).first { $0.kind == .eveningWrap }, "Mañana es domingo")

        func tips(_ facts: [(String, String)]) -> [Int] {
            ProactiveAdvice.plan(events: [], tasks: [task], now: date(10, 7), calendar: calendar, kinds: [.taskWindow], about: about(facts))
                .map { calendar.component(.hour, from: $0.fireDate) }
        }
        XCTAssertEqual(tips([]), [9])
        XCTAssertEqual(tips([("horario_mananas", "Tienes ocupadas las mañanas de lunes a viernes")]), [13])
        XCTAssertEqual(tips([("libre_martes", "Prefieres dejar libres los martes")]), [])

        XCTAssertEqual(about(work).effects, ["Cuida tus horas ocupadas."])
        XCTAssertEqual(about([("horario_flexible", "Manejas tu propio tiempo")]).effects, [])
        XCTAssertEqual(about([("libre_noches", "Prefieres dejar libres las noches")]).effects, ["Respeta lo que quieres dejar libre."])
        XCTAssertEqual(about([("libre_nada", "No necesitas dejar libre ningún momento fijo")]).effects, [])
    }
}
