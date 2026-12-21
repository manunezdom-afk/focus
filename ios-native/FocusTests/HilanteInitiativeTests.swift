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

    private func plan(_ tasks: [FocusTask], _ events: [FocusEvent], at now: Date) -> [HilanteInitiative] {
        HilanteInitiativePlanner.candidates(tasks: tasks, events: events, now: now, calendar: calendar)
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

        XCTAssertEqual(proposal.proposal, .scheduleTask(taskID: task.id, start: date(10, 11), end: date(10, 11, 30)))
        XCTAssertEqual(proposal.actionLabel, "Agendar a las 11:00")
        XCTAssertEqual(proposal.message,
                       "Tienes libre de 11:00 a 11:30. ¿Agendo «Entregar informe» en ese espacio? Vence hoy a las 18:00.")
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
                       "Buenos días. Hoy tienes 2 compromisos y 1 pendiente. Lo próximo es «Clase» a las 09:00. Hay 1 pendiente atrasado.")
        XCTAssertNil(plan(tasks, events, at: date(10, 13)).first { $0.kind == .morningBrief })
        XCTAssertTrue(plan([], [], at: date(10, 8, 30)).isEmpty, "Un día vacío no merece un mensaje")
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
        XCTAssertTrue(wrap.message.hasPrefix("Quedaron 3 pendientes de hoy: "))
        XCTAssertTrue(wrap.message.hasSuffix(" y 1 más. ¿Los paso a mañana?"))
        XCTAssertNil(evening.first { $0.kind == .moveOverdue }, "De noche no se trae trabajo atrasado a hoy")

        let afternoon = try XCTUnwrap(plan([late], [], at: date(10, 15)).first { $0.kind == .moveOverdue })
        XCTAssertEqual(afternoon.proposal, .moveTasks(taskIDs: [late.id], to: date(10)))
        XCTAssertEqual(afternoon.message, "Tienes 1 pendiente atrasado: «Atrasada». ¿Lo paso a hoy?")
    }

    func testTightAgendaIsANoteWithoutAction() throws {
        let events = [block("Clase", date(10, 15), date(10, 16)), block("Entrenamiento", date(10, 16, 5), date(10, 17))]
        let note = try XCTUnwrap(plan([], events, at: date(10, 14)).first { $0.kind == .tightAgenda })
        XCTAssertNil(note.proposal)
        XCTAssertEqual(note.message,
                       "«Clase» termina a las 16:00 y «Entrenamiento» empieza a las 16:05. Si necesitas margen, puedes mover uno en Agenda.")
        XCTAssertNil(plan([], events, at: date(10, 15, 30)).first { $0.kind == .tightAgenda }, "Ya empezó el primero")
    }

    func testShortRepliesAreRecognizedAndLongerTextIsNot() {
        for text in ["Sí", "si", "Dale", "ok", "Hazlo", "¡Perfecto!", "sí, por favor"] {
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
        XCTAssertEqual(store.novaMessages.first?.content, "Buenos días. Hoy tienes 1 pendiente.")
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
        XCTAssertEqual(store.novaMessages.suffix(2).map(\.content), ["Dale", "Listo. Pasé 1 pendiente a hoy."])
    }

    func testDismissSpacingAndSettingKeepHilanteQuiet() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertTrue(store.addTask(FocusTask(title: "Primero", priority: .alta, dueDate: local(0))))
        XCTAssertTrue(store.addTask(FocusTask(title: "Segundo", priority: .baja, dueDate: local(0))))
        let now = local(14)

        store.refreshHilanteInitiatives(now: now)
        let first = try XCTUnwrap(store.pendingHilanteInitiative)
        XCTAssertTrue(first.message.contains("«Primero»"))
        store.dismissHilanteInitiative(first.id, now: now)
        XCTAssertNil(store.pendingHilanteInitiative)
        let written = store.novaMessages.count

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
