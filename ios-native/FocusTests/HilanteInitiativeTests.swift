import XCTest
@testable import Focus

@MainActor
final class HilanteInitiativeTests: XCTestCase {
    private var directory: URL!

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func block(_ title: String, _ start: Date, _ end: Date) -> FocusEvent {
        FocusEvent(title: title, startTime: start, endTime: end)
    }

    private func plan(_ tasks: [FocusTask], _ events: [FocusEvent], at now: Date, canRemind: Bool = false) -> [HilanteInitiative] {
        HilanteInitiativePlanner.candidates(tasks: tasks, events: events, now: now, calendar: calendar, canRemind: canRemind)
    }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("HilanteInitiative-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Planificador

    func testProposesFirstFreeWindowForTaskDueToday() throws {
        let task = FocusTask(title: "Entregar informe", dueDate: date(10), dueTime: date(10, 18))
        let busy = block("Clase", date(10, 10), date(10, 11))
        let proposal = try XCTUnwrap(plan([task], [busy], at: date(10, 10)).first { $0.kind == .scheduleTask })

        // De la clase hay que volver.
        XCTAssertEqual(proposal.proposal, .scheduleTask(taskID: task.id, start: date(10, 11, 15), end: date(10, 11, 45)))
        XCTAssertEqual(proposal.actionLabel, "Agendar a las 11:15")
        XCTAssertEqual(proposal.message,
                       "Tienes libre de 11:15 a 11:45. ¿Agendo «Entregar informe» en ese espacio? Vence hoy a las 18:00.")
        XCTAssertEqual(proposal.status, .pending)
    }

    func testDoesNotProposeScheduledDoneOrImpossibleTasks() {
        let slot = block("Bloque", date(10, 13), date(10, 14))
        let linked = FocusTask(title: "Ya agendada", dueDate: date(10), linkedEventId: slot.id)
        let done = FocusTask(title: "Hecha", done: true, dueDate: date(10))
        let child = FocusTask(title: "Subtarea", dueDate: date(10), parentTaskId: UUID())
        let other = FocusTask(title: "Otro día", dueDate: date(12))
        XCTAssertNil(plan([linked, done, child, other], [slot], at: date(10, 12)).first { $0.kind == .scheduleTask })

        // Sin espacio antes del plazo no hay propuesta, aunque quede día libre después.
        let urgent = FocusTask(title: "Antes de las 13", dueDate: date(10), dueTime: date(10, 13))
        let full = block("Reunión larga", date(10, 12), date(10, 13))
        XCTAssertNil(plan([urgent], [full], at: date(10, 12)).first { $0.kind == .scheduleTask })
        // Tarde, sin margen antes del cierre de las 21:00.
        XCTAssertNil(plan([FocusTask(title: "Tarde", dueDate: date(10))], [], at: date(10, 20, 40))
            .first { $0.kind == .scheduleTask })
    }

    func testMorningBriefSummarizesTheDay() throws {
        let tasks = [FocusTask(title: "Pagar cuenta", dueDate: date(10)), FocusTask(title: "Atrasada", dueDate: date(8))]
        let events = [block("Clase", date(10, 9), date(10, 10)), block("Dentista", date(10, 16), date(10, 17))]
        let brief = try XCTUnwrap(plan(tasks, events, at: date(10, 8, 30)).first)

        XCTAssertEqual(brief.kind, .morningBrief)
        XCTAssertEqual(brief.status, .delivered)
        XCTAssertNil(brief.proposal)
        XCTAssertEqual(brief.message,
                       "Buenos días. Hoy tienes 2 compromisos y 1 tarea. Lo próximo es «Clase» a las 09:00. Hay 1 tarea atrasada.")
        XCTAssertTrue(plan([], [], at: date(10, 8, 30)).isEmpty, "Un día vacío no merece un mensaje")
    }

    func testGreetingFitsTheTimeOfDay() throws {
        let tasks = [FocusTask(title: "Pagar cuenta", dueDate: date(10)), FocusTask(title: "Atrasada", dueDate: date(8))]
        let events = [block("Clase", date(10, 9), date(10, 10)), block("Dentista", date(10, 16), date(10, 17)),
                      block("Fútbol", date(10, 21), date(10, 22)),
                      block("Buscar a mi hermano", date(11, 8), date(11, 9)), block("Clase", date(11, 10), date(11, 11))]

        let afternoon = try XCTUnwrap(plan(tasks, events, at: date(10, 13)).first)
        XCTAssertEqual(afternoon.id, "brief-2026-03-10", "Un solo saludo por día, a la hora que sea")
        XCTAssertEqual(afternoon.message,
                       "Buenas tardes. Hoy te quedan 2 compromisos y 1 tarea. Lo próximo es «Dentista» a las 16:00. Hay 1 tarea atrasada.")
        XCTAssertEqual(plan([], [block("Dentista", date(10, 16), date(10, 17))], at: date(10, 13)).first?.message,
                       "Buenas tardes. Hoy te queda 1 compromiso. Lo próximo es «Dentista» a las 16:00.")
        XCTAssertNil(plan([], [block("Clase", date(10, 9), date(10, 10))], at: date(10, 13)).first,
                     "Si ya no queda nada hoy, no hay saludo de tarde")

        let night = try XCTUnwrap(plan([], events, at: date(10, 20)).first)
        XCTAssertEqual(night.kind, .morningBrief)
        XCTAssertEqual(night.message,
                       "Buenas noches. Hoy todavía tienes «Fútbol» a las 21:00. Mañana tienes 2 compromisos. El primero es «Buscar a mi hermano» a las 08:00.")
        XCTAssertEqual(plan([], [block("Buscar a mi hermano", date(11, 8), date(11, 9))], at: date(10, 22)).first?.message,
                       "Buenas noches. Mañana tienes «Buscar a mi hermano» a las 08:00.")
        XCTAssertTrue(plan([], events, at: date(10, 3)).filter { $0.kind == .morningBrief }.isEmpty, "De madrugada no escribe")
    }

    func testProposesAReminderForAnActivityWithoutOne() throws {
        let football = block("Jugar fútbol", date(10, 20), date(10, 21))
        var warned = block("Dentista", date(10, 18), date(10, 19))
        warned.reminderOffsets = [10]
        let soon = block("Salir", date(10, 15, 30), date(10, 16))
        let tomorrow = block("Buscar a mi hermano", date(11, 8), date(11, 9))
        let events = [soon, warned, football, tomorrow]

        let proposals = plan([], events, at: date(10, 15), canRemind: true).filter { $0.kind == .eventReminder }
        XCTAssertEqual(proposals.count, 1, "Solo la actividad de hoy sin aviso y con margen")
        let proposal = try XCTUnwrap(proposals.first)
        XCTAssertEqual(proposal.proposal, .remind(eventID: football.id, minutes: 30))
        XCTAssertEqual(proposal.message, "«Jugar fútbol» es hoy a las 20:00. ¿Te aviso 30 minutos antes?")
        XCTAssertEqual(proposal.actionLabel, "Avisarme 30 min antes")
        XCTAssertTrue(plan([], events, at: date(10, 15)).filter { $0.kind == .eventReminder }.isEmpty,
                      "Con los avisos apagados no se propone ninguno")

        XCTAssertTrue(HilanteInitiativePlanner.isStillValid(proposal, tasks: [], events: events, now: date(10, 19), calendar: calendar))
        XCTAssertFalse(HilanteInitiativePlanner.isStillValid(proposal, tasks: [], events: events, now: date(10, 19, 40), calendar: calendar),
                       "El momento del aviso ya pasó")
        var already = football
        already.reminderOffsets = [5]
        XCTAssertFalse(HilanteInitiativePlanner.isStillValid(proposal, tasks: [], events: [already], now: date(10, 16), calendar: calendar))
    }

    /// Regar las plantas se hace donde uno esté: que avise media hora antes no ayuda. Y para un vuelo, media hora es tarde.
    func testOnlyOffersAnAlertThatHelps() throws {
        func offers(_ title: String, now: Date? = nil, lead: Int = 30, standard: [Int] = [10, 0], declined: Set<String> = []) -> [HilanteInitiative] {
            HilanteInitiativePlanner.candidates(tasks: [], events: [block(title, date(10, 20), date(10, 21))], now: now ?? date(10, 9), calendar: calendar, canRemind: true,
                                                lead: lead, standardAlerts: standard, declinedReminders: declined).filter { $0.kind == .eventReminder }
        }
        for title in ["Regar las plantas", "Pagar la luz", "Llamar a mi abuela", "Sacar la basura", "Enviar el informe", "Tomar agua", "Almuerzo", "Dormir"] {
            XCTAssertTrue(offers(title).isEmpty, title)
        }
        for title in ["Jugar fútbol", "Dentista", "Buscar a Leo", "Reunión con Paula", "Clase de yoga", "Cena con Ana", "Algo mío"] {
            XCTAssertEqual(offers(title).map(\.actionLabel), ["Avisarme 30 min antes"], title)
        }
        let flight = try XCTUnwrap(offers("Vuelo a La Serena").first)
        XCTAssertEqual(flight.message, "«Vuelo a La Serena» es hoy a las 20:00. ¿Te aviso 3 horas antes?")
        XCTAssertEqual(flight.actionLabel, "Avisarme 3 h antes")
        XCTAssertTrue(offers("Vuelo a La Serena", now: date(10, 17)).isEmpty, "Ese aviso ya sonaría")
        XCTAssertEqual(offers("Bus a Valparaíso").map(\.actionLabel), ["Avisarme 1 h antes"])

        XCTAssertTrue(offers("Dentista", lead: 10).isEmpty, "Todo lo suyo ya avisa 10 minutos antes")
        XCTAssertEqual(offers("Dentista", lead: 10, standard: [0]).count, 1)
        XCTAssertEqual(offers("Dentista", lead: 10, standard: []).count, 1)
        XCTAssertTrue(offers("Jugar Fútbol", declined: ["jugar futbol"]).isEmpty, "Ya dijo que no")

        // Una que quedó esperando desde antes también se va.
        let plants = block("Regar las plantas", date(10, 20), date(10, 21))
        let old = HilanteInitiative(id: "remind-x", kind: .eventReminder, message: "«Regar las plantas» es hoy a las 20:00. ¿Te aviso 30 minutos antes?",
                                    proposal: .remind(eventID: plants.id, minutes: 30), actionLabel: nil, createdAt: date(10, 9), status: .pending)
        XCTAssertFalse(HilanteInitiativePlanner.isStillValid(old, tasks: [], events: [plants], now: date(10, 10), calendar: calendar))
    }

    /// Lo que se repite se pregunta una vez y para todas, y no todos los días.
    func testWhatRepeatsIsNotSaidEveryDay() throws {
        func said(_ day: Int, lately: Set<String> = [], comesBack: Bool = true) -> [HilanteInitiative] {
            let first = block("Clase de yoga", date(day, 18), date(day, 19)), second = block("Clase de inglés", date(day, 19), date(day, 20))
            return HilanteInitiativePlanner.candidates(tasks: [], events: [first, second], now: date(day, 9), calendar: calendar, canRemind: true,
                                                       repeating: comesBack ? [first.id, second.id] : [], saidLately: lately)
                .filter { [.eventReminder, .tightAgenda].contains($0.kind) }
        }
        let offer = try XCTUnwrap(said(10).first { $0.kind == .eventReminder })
        XCTAssertEqual(offer.message, "«Clase de yoga» es hoy a las 18:00 y se repite. ¿Te aviso siempre 30 minutos antes?")
        XCTAssertEqual(offer.actionLabel, "Avisarme siempre")
        guard case .remindAlways(_, 30) = offer.proposal else { return XCTFail("\(String(describing: offer.proposal))") }
        XCTAssertEqual(Set(said(10).map(\.kind)), [.eventReminder, .tightAgenda])
        let lately = Set(said(10).map(\.subject))
        XCTAssertEqual(said(11, lately: lately), [], "Mañana es lo mismo")
        XCTAssertEqual(said(11, lately: lately, comesBack: false).map(\.kind), [.tightAgenda], "La última vez tampoco se pregunta otra vez")
        XCTAssertEqual(Set(said(18).map(\.id)).intersection(said(10).map(\.id)), [], "Pasada una semana, vale decirlo de nuevo")
    }

    func testEveningWrapAndOverdueMoveTasksToTheRightDay() throws {
        let today = [FocusTask(title: "Uno", dueDate: date(10)), FocusTask(title: "Dos", dueDate: date(10)),
                     FocusTask(title: "Tres", dueDate: date(10))]
        let late = FocusTask(title: "Atrasada", dueDate: date(7))

        let evening = plan(today + [late], [], at: date(10, 19, 30))
        let wrap = try XCTUnwrap(evening.first { $0.kind == .eveningWrap })
        guard case .moveTasks(let wrapped, let tomorrow)? = wrap.proposal else { return XCTFail("Falta la propuesta") }
        XCTAssertEqual(Set(wrapped), Set(today.map(\.id)))
        XCTAssertEqual(tomorrow, date(11))
        XCTAssertEqual(wrap.actionLabel, "Pasar a mañana")
        XCTAssertTrue(wrap.message.hasPrefix("Quedaron 3 tareas de hoy: "))
        XCTAssertTrue(wrap.message.hasSuffix(" y 1 más. ¿Las paso a mañana?"))
        XCTAssertNil(evening.first { $0.kind == .moveOverdue }, "De noche no se trae trabajo atrasado a hoy")

        let afternoon = try XCTUnwrap(plan([late], [], at: date(10, 15)).first { $0.kind == .moveOverdue })
        XCTAssertEqual(afternoon.proposal, .moveTasks(taskIDs: [late.id], to: date(10)))
        XCTAssertEqual(afternoon.message, "Tienes 1 tarea atrasada: «Atrasada». ¿La paso a hoy?")
    }

    func testTightAgendaIsANoteWithoutAction() throws {
        let events = [block("Clase", date(10, 15), date(10, 16)), block("Entrenamiento", date(10, 16, 5), date(10, 17))]
        let note = try XCTUnwrap(plan([], events, at: date(10, 14)).first { $0.kind == .tightAgenda })
        XCTAssertNil(note.proposal)
        XCTAssertEqual(note.message,
                       "«Clase» termina a las 16:00 y «Entrenamiento» empieza a las 16:05. Si necesitas margen, puedes mover uno en Agenda.")
        XCTAssertNil(plan([], events, at: date(10, 15, 30)).first { $0.kind == .tightAgenda }, "Ya empezó el primero")
    }

    /// Fechas sueltas que vienen de otra parte (la web, otro iPhone): antes de que se acaben, se ofrece seguir siempre.
    func testAnEndingDailySeriesIsOfferedAgain() throws {
        let pills = (1...14).map { FocusEvent(title: "Pastilla", startTime: date($0, 8), isReminder: true, reminderOffsets: [0], alarm: true) }
        func ending(_ events: [FocusEvent], _ day: Int) -> [DailySeries] { DailySeries.ending(in: events, now: date(day, 9), calendar: calendar) }
        XCTAssertTrue(ending(pills, 10).isEmpty, "Todavía queda")
        XCTAssertTrue(ending(pills, 16).isEmpty, "Ya pasó")
        for (day, when) in [(11, "terminan el sábado"), (13, "terminan mañana"), (14, "terminan hoy"), (15, "terminaron ayer")] {
            let series = ending(pills, day)
            XCTAssertEqual(series.map(\.last.id), [pills[13].id])
            let offer = try XCTUnwrap(HilanteInitiativePlanner.candidates(tasks: [], events: [], now: date(day, 9), calendar: calendar, endingSeries: series)
                .first { $0.kind == .series })
            XCTAssertEqual(offer.message, "Tus avisos de «Pastilla» de las 08:00 \(when). ¿Sigo todos los días, hasta que me digas que pare?")
            XCTAssertEqual(offer.actionLabel, "Seguir siempre")
            XCTAssertTrue(HilanteInitiativePlanner.isStillValid(offer, tasks: [], events: [], now: date(day, 10), calendar: calendar, endingSeries: series))
            XCTAssertFalse(HilanteInitiativePlanner.isStillValid(offer, tasks: [], events: [], now: date(day, 10), calendar: calendar))
        }
        // Una que se borró no la corta, y lo que no es de todos los días no es una serie.
        XCTAssertEqual(ending(pills.filter { $0.id != pills[5].id }, 13).count, 1)
        XCTAssertTrue(ending((1...14).filter { $0 % 2 == 0 }.map { FocusEvent(title: "Correr", startTime: date($0, 8)) }, 13).isEmpty)

        // De lunes a viernes sigue de lunes a viernes. El 13 de marzo de 2026 es viernes.
        let weekdays = [2, 3, 4, 5, 6, 9, 10, 11, 12, 13].map { FocusEvent(title: "Clases", startTime: date($0, 8), endTime: date($0, 9)) }
        let classes = try XCTUnwrap(ending(weekdays, 12).first)
        XCTAssertTrue(classes.weekdaysOnly)
        XCTAssertTrue(try XCTUnwrap(HilanteInitiativePlanner.candidates(tasks: [], events: [], now: date(12, 9), calendar: calendar, endingSeries: [classes])
            .first { $0.kind == .series }).message.hasSuffix("¿Sigo de lunes a viernes, hasta que me digas que pare?"))
    }

    func testAcceptingKeepsItGoingAndDecliningIsNotAskedAgain() throws {
        func open(_ name: String) -> FocusDataStore {
            FocusLocalStore.useTestingDirectory(directory.appendingPathComponent(name))
            let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
            for offset in -11...2 { store.addEvent(FocusEvent(title: "Pastilla", startTime: local(8, dayOffset: offset), isReminder: true, reminderOffsets: [0])) }
            store.refreshHilanteInitiatives(now: local(10))
            return store
        }
        let accepts = open("si")
        let offer = try XCTUnwrap(accepts.pendingHilanteInitiative)
        XCTAssertEqual(offer.kind, .series)
        XCTAssertTrue(accepts.acceptHilanteInitiative(offer.id, now: local(10, 1)))
        XCTAssertEqual(accepts.events.count, 14 + 33, "Desde hoy, 35 días por delante")
        XCTAssertNil(try XCTUnwrap(accepts.repeatRules?.first).until)
        XCTAssertEqual(accepts.novaMessages.last?.content, "Listo. «Pastilla» de las 08:00 sigue todos los días, hasta que me digas que pare.")
        accepts.refreshHilanteInitiatives(now: local(12))
        XCTAssertNil(accepts.pendingHilanteInitiative, "Ya no está por acabarse")

        let declines = open("no")
        declines.dismissHilanteInitiative(try XCTUnwrap(declines.pendingHilanteInitiative).id, now: local(10, 1))
        declines.refreshHilanteInitiatives(now: local(10, dayOffset: 1))
        XCTAssertNotEqual(declines.pendingHilanteInitiative?.kind, .series, "Dijo que no: no se insiste al otro día")
        XCTAssertEqual(declines.events.count, 14)
    }

    func testShortRepliesAreRecognizedAndLongerTextIsNot() {
        for text in ["Sí", "si", "Dale", "ok", "Hazlo", "¡Perfecto!", "sí, por favor", "Avísame"] {
            XCTAssertEqual(HilanteInitiativePlanner.decision(in: text), true, text)
        }
        for text in ["No", "ahora no", "Mejor no.", "después"] {
            XCTAssertEqual(HilanteInitiativePlanner.decision(in: text), false, text)
        }
        for text in ["sí, pero a las 18:00", "no tengo clases mañana", "agenda dentista a las 5", ""] {
            XCTAssertNil(HilanteInitiativePlanner.decision(in: text), text)
        }
    }

    // MARK: - Datos de Focus

    /// Día fijo en la zona del simulador: el almacén agrupa la agenda con `Calendar.current`.
    private func local(_ hour: Int, _ minute: Int = 0, dayOffset: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 10 + dayOffset, hour: hour, minute: minute))!
    }

    func testHilanteWritesFirstAndAcceptingSchedulesTheTask() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        let task = FocusTask(title: "Entregar informe", dueDate: local(0))
        XCTAssertTrue(store.addTask(task))
        let now = local(10)

        store.refreshHilanteInitiatives(now: now)
        let pending = try XCTUnwrap(store.pendingHilanteInitiative)
        XCTAssertEqual(pending.kind, .scheduleTask)
        XCTAssertEqual(store.novaMessages.map(\.role), [.nova, .nova])
        XCTAssertEqual(store.novaMessages.first?.content, "Buenos días. Hoy tienes 1 tarea.")
        XCTAssertEqual(store.novaMessages.last?.content,
                       "Tienes libre de 10:15 a 10:45. ¿Agendo «Entregar informe» en ese espacio? Vence hoy.")
        XCTAssertEqual(store.novaMessages.last?.id, pending.messageID)

        store.refreshHilanteInitiatives(now: now.addingTimeInterval(60))
        XCTAssertEqual(store.novaMessages.count, 2, "No repite lo que ya escribió")

        XCTAssertTrue(store.acceptHilanteInitiative(pending.id, now: now.addingTimeInterval(120)))
        let event = try XCTUnwrap(store.events.first { $0.linkedTaskIds == [task.id] })
        XCTAssertEqual(event.title, "Entregar informe")
        XCTAssertEqual(event.startTime, local(10, 15))
        XCTAssertEqual(event.endTime, local(10, 45))
        XCTAssertEqual(store.tasks.first { $0.id == task.id }?.linkedEventId, event.id)
        XCTAssertNil(store.pendingHilanteInitiative)
        XCTAssertEqual(store.novaMessages.last?.content, "Listo. «Entregar informe» quedó hoy de 10:15 a 10:45.")
        XCTAssertFalse(store.acceptHilanteInitiative(pending.id, now: now), "Una propuesta se aplica una sola vez")

        FocusLocalStore.flush()
        let relaunched = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertEqual(relaunched.hilanteInitiatives.first { $0.id == pending.id }?.status, .accepted)
        relaunched.refreshHilanteInitiatives(now: now.addingTimeInterval(3 * 3600))
        XCTAssertNil(relaunched.pendingHilanteInitiative, "El pendiente ya tiene su espacio en la agenda")
    }

    func testShortReplyResolvesTheProposalOnDevice() throws {
        let now = local(15)
        NovaResponder.testReferenceDate = now
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        let late = FocusTask(title: "Renovar carnet", dueDate: local(0, dayOffset: -2))
        XCTAssertTrue(store.addTask(late))
        store.refreshHilanteInitiatives(now: now)
        XCTAssertEqual(store.pendingHilanteInitiative?.kind, .moveOverdue)

        store.sendNovaMessage("Dale")
        XCTAssertFalse(store.isNovaTyping, "No hace falta ningún servicio para aceptar")
        XCTAssertNil(store.pendingHilanteInitiative)
        XCTAssertEqual(store.tasks.first?.dueDate, local(0))
        XCTAssertEqual(store.novaMessages.suffix(2).map(\.content), ["Dale", "Listo. Pasé 1 tarea a hoy."])
    }

    func testShortReplyToAnotherQuestionIsNotTakenByTheProposal() throws {
        let now = local(15)
        NovaResponder.testReferenceDate = now
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertTrue(store.addTask(FocusTask(title: "Renovar carnet", dueDate: local(0, dayOffset: -2))))
        store.refreshHilanteInitiatives(now: now)
        let pending = try XCTUnwrap(store.pendingHilanteInitiative)
        XCTAssertTrue(store.answersInitiative(pending))

        // La conversación siguió con otra pregunta: el «sí» siguiente es para esa.
        store.novaMessages.append(NovaMessage(role: .user, content: "Acuérdame llevar las zapatillas", timestamp: now))
        store.novaMessages.append(NovaMessage(role: .nova, content: "¿Quieres que te avise a las 19:45?", timestamp: now))
        XCTAssertFalse(store.answersInitiative(pending))
        XCTAssertEqual(store.pendingHilanteInitiative?.id, pending.id, "La propuesta sigue disponible en su tarjeta")
    }

    func testHilanteDoesNotWriteOverAQuestionThatAwaitsAnAnswer() throws {
        let now = local(15)
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertTrue(store.addTask(FocusTask(title: "Renovar carnet", dueDate: local(0, dayOffset: -2))))
        store.novaMessages.append(NovaMessage(role: .nova, content: "¿A qué hora más o menos?", timestamp: now))

        store.refreshHilanteInitiatives(now: now.addingTimeInterval(60))
        XCTAssertNil(store.pendingHilanteInitiative)
        XCTAssertEqual(store.novaMessages.count, 1, "La pregunta sigue siendo lo último de la conversación")

        store.refreshHilanteInitiatives(now: now.addingTimeInterval(16 * 60))
        XCTAssertEqual(store.pendingHilanteInitiative?.kind, .moveOverdue)
    }

    /// Quien entrena todas las semanas ese día, la noche anterior.
    private func storeBeforeTraining(with task: FocusTask? = nil, now: Date) -> FocusDataStore {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        for week in 1...3 {
            let start = local(20, dayOffset: 1 - 7 * week)
            XCTAssertTrue(store.addEvent(FocusEvent(title: "Entrenar", startTime: start, endTime: start.addingTimeInterval(3600), section: .entrenamiento, status: .done)))
        }
        if let task { XCTAssertTrue(store.addTask(task)) }
        store.refreshHilanteInitiatives(now: now)
        return store
    }

    /// Hoy es hoy: lo que se propone para mañana se decide en la pestaña Focus.
    func testAProposalForAnotherDayIsNotShownInHoy() throws {
        let now = local(19, 30), store = storeBeforeTraining(now: now), pending = try XCTUnwrap(store.pendingHilanteInitiative)
        XCTAssertEqual(pending.actionLabel, "Agendar mañana a las 20:00")
        XCTAssertNil(store.initiativeForToday(now: now))
        XCTAssertTrue(store.quietDayProposals(now: now).isEmpty)
        XCTAssertTrue(store.deskProposals(now: now).contains { $0.id == pending.id })
    }

    /// Con algo de hoy y algo de mañana por proponer, va primero lo de hoy.
    func testWhatIsForTodayIsProposedFirst() throws {
        let now = local(19, 30), store = storeBeforeTraining(with: FocusTask(title: "Entregar informe", dueDate: local(0)), now: now)
        let found = try XCTUnwrap(store.initiativeForToday(now: now))
        XCTAssertTrue(found.message.contains("Entregar informe"), found.message)
        XCTAssertEqual(found.id, store.pendingHilanteInitiative?.id)
    }

    func testWhichProposalsAreAboutToday() {
        let last = FocusEvent(title: "Pastilla", startTime: local(9)), coming = FocusEvent(title: "Pastilla", startTime: local(9, dayOffset: 2))
        func isAboutToday(_ proposal: HilanteInitiative.Proposal?) -> Bool {
            HilanteInitiative(id: "x", kind: .habit, message: "", proposal: proposal, actionLabel: nil, createdAt: local(9), status: .pending).isAbout(local(10), events: [last, coming])
        }
        func habit(_ start: Date) -> HilanteInitiative.Proposal { .addHabit(title: "Entrenar", start: start, end: nil, section: .entrenamiento, isReminder: false, reminderOffsets: []) }
        XCTAssertTrue(isAboutToday(habit(local(20))))
        XCTAssertFalse(isAboutToday(habit(local(20, dayOffset: 1))))
        XCTAssertTrue(isAboutToday(.scheduleTask(taskID: UUID(), start: local(20), end: local(21))))
        XCTAssertFalse(isAboutToday(.scheduleTask(taskID: UUID(), start: local(8, dayOffset: 1), end: local(9, dayOffset: 1))))
        XCTAssertTrue(isAboutToday(.moveTasks(taskIDs: [UUID()], to: local(0, dayOffset: 1))), "Es lo que quedó de hoy")
        XCTAssertTrue(isAboutToday(.extendSeries(lastID: last.id)))
        XCTAssertFalse(isAboutToday(.extendSeries(lastID: coming.id)))
        XCTAssertTrue(isAboutToday(nil))
    }

    func testDismissSpacingAndSettingKeepHilanteQuiet() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertTrue(store.addTask(FocusTask(title: "Primero", priority: .alta, dueDate: local(0))))
        let now = local(14)

        store.refreshHilanteInitiatives(now: now)
        let first = try XCTUnwrap(store.pendingHilanteInitiative)
        XCTAssertTrue(first.message.contains("«Primero»"))
        store.dismissHilanteInitiative(first.id, now: now)
        XCTAssertNil(store.pendingHilanteInitiative)
        let written = store.novaMessages.count
        XCTAssertTrue(store.addTask(FocusTask(title: "Segundo", priority: .baja, dueDate: local(0))))

        store.refreshHilanteInitiatives(now: now.addingTimeInterval(10 * 60))
        XCTAssertEqual(store.novaMessages.count, written, "Tras un «ahora no» espera antes de volver a escribir")

        store.refreshHilanteInitiatives(now: now.addingTimeInterval(31 * 60))
        let second = try XCTUnwrap(store.pendingHilanteInitiative)
        XCTAssertTrue(second.message.contains("«Segundo»"), "No insiste con lo que ya se descartó hoy")

        store.updateSettings { $0.hilanteInitiativeEnabled = false }
        XCTAssertNil(store.pendingHilanteInitiative)
        store.refreshHilanteInitiatives(now: now.addingTimeInterval(3 * 3600))
        XCTAssertEqual(store.novaMessages.count, written + 1, "Con el ajuste apagado no escribe")
    }

    func testAcceptingAReminderSetsItOnTheActivity() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.updateSettings { $0.notificationsEnabled = true; $0.remindersEnabled = true }
        let football = FocusEvent(title: "Jugar fútbol", startTime: local(20), endTime: local(21), section: .entrenamiento)
        XCTAssertTrue(store.addEvent(football))
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Buscar a mi hermano", startTime: local(8, dayOffset: 1),
                                                endTime: local(9, dayOffset: 1), section: .personal)))

        store.refreshHilanteInitiatives(now: local(15))
        XCTAssertEqual(store.novaMessages.first?.content,
                       "Buenas tardes. Hoy te queda 1 compromiso. Lo próximo es «Jugar fútbol» a las 20:00.")
        let pending = try XCTUnwrap(store.pendingHilanteInitiative)
        XCTAssertEqual(pending.kind, .eventReminder)

        XCTAssertTrue(store.acceptHilanteInitiative(pending.id, now: local(15, 1)))
        XCTAssertEqual(store.events.first { $0.id == football.id }?.reminderOffsets, [30, 0], "También avisa a la hora")
        XCTAssertEqual(store.novaMessages.last?.content, "Listo. Te aviso a las 19:30, 30 minutos antes de «Jugar fútbol».")
        XCTAssertNil(store.pendingHilanteInitiative)

        store.refreshHilanteInitiatives(now: local(16))
        XCTAssertNil(store.pendingHilanteInitiative, "La actividad ya tiene su aviso")

        let quiet = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        quiet.updateSettings { $0.remindersEnabled = false }
        quiet.refreshHilanteInitiatives(now: local(16, 30))
        XCTAssertNil(quiet.pendingHilanteInitiative, "Sin avisos activos no se proponen")
    }

    /// Con las notificaciones bloqueadas proponía avisar y contestaba «Listo. Te aviso…».
    func testWithoutPermissionAReminderIsNeitherPromisedNorProposed() throws {
        for accepts in [true, false] {
            FocusLocalStore.clearAll()
            let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
            store.updateSettings { $0.notificationsEnabled = true; $0.remindersEnabled = true }
            XCTAssertTrue(store.addEvent(FocusEvent(title: "Jugar fútbol", startTime: local(20), endTime: local(21), section: .entrenamiento)))
            store.refreshHilanteInitiatives(now: local(15))
            let pending = try XCTUnwrap(store.pendingHilanteInitiative)
            XCTAssertEqual(pending.kind, .eventReminder)
            store.testNotificationsDenied = true
            if accepts {
                XCTAssertTrue(store.acceptHilanteInitiative(pending.id, now: local(15, 1)))
                XCTAssertEqual(store.novaMessages.last?.content, "No podré avisarte: Focus no tiene permiso de notificaciones en este iPhone.")
                XCTAssertEqual(store.novaMessages.last?.actionLabels, [])
            } else {
                store.refreshHilanteInitiatives(now: local(15, 5))
                XCTAssertNil(store.pendingHilanteInitiative, "Ya no se puede cumplir")
            }
        }
    }

    func testPendingProposalExpiresWhenItsWindowPasses() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertTrue(store.addTask(FocusTask(title: "Llamar al banco", dueDate: local(0))))
        store.refreshHilanteInitiatives(now: local(14))
        let pending = try XCTUnwrap(store.pendingHilanteInitiative)

        store.refreshHilanteInitiatives(now: local(14, 20))
        XCTAssertNil(store.pendingHilanteInitiative)
        XCTAssertEqual(store.hilanteInitiatives.first { $0.id == pending.id }?.status, .expired)
        XCTAssertFalse(store.acceptHilanteInitiative(pending.id, now: local(14, 21)))
        XCTAssertTrue(store.events.isEmpty)
    }
}
