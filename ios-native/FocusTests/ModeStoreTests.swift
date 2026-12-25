import XCTest
@testable import Focus

/// Los modos dentro de la app: qué deja de proponer, qué agenda, qué le llega al asistente y cómo se deshace.
@MainActor
final class ModeStoreTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Mode-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        NovaResponder.testReferenceDate = at(10)
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        NovaAIConsent.revoke()
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    /// Hoy a esa hora, o dentro de `days` días.
    private func at(_ hour: Double, _ days: Int = 0) -> Date {
        (calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: Date())) ?? Date()).addingTimeInterval(hour * 3600)
    }

    private func makeStore(notes: @escaping (NovaService.DayNotesRequest) async throws -> [DayNoteDraft] = { _ in [] },
                           chat: @escaping (NovaService.Request) async throws -> NovaService.Result = { _ in throw URLError(.notConnectedToInternet) }) -> FocusDataStore {
        let store = FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                                        deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
                                   restoreAccount: false, schedulesNotifications: false, novaTransport: chat, dayNotesTransport: notes)
        NovaAIConsent.grant()
        return store
    }

    private func mode(_ kind: FocusMode.Kind, _ from: Int = 0, _ until: Int) -> FocusMode { FocusMode(kind: kind, from: at(0, from), until: at(0, until)) }

    private func answer(_ action: BackendAction) -> NovaService.Result {
        NovaService.Result(reply: "", actions: [action], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
                           mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
    }

    func testOnVacationTasksWaitAndTheAgendaStays() throws {
        let store = makeStore()
        XCTAssertTrue(store.addTask(FocusTask(title: "Pagar la luz", priority: .alta, dueDate: at(0, -1))))
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Vuelo a Puerto Montt", startTime: at(16), endTime: at(18), section: .personal)))
        XCTAssertTrue(store.deskProposals().contains { $0.kind == .moveOverdue })
        let late = try XCTUnwrap(store.deskProposals().first { $0.kind == .moveOverdue })
        store.refreshHilanteInitiatives()

        XCTAssertTrue(store.startMode(mode(.vacation, 0, 5)))
        XCTAssertEqual(store.mode?.kind, .vacation)
        XCTAssertFalse(store.deskProposals().contains { [.moveOverdue, .scheduleTask, .goal, .habit].contains($0.kind) })
        XCTAssertFalse(store.hilanteInitiatives.contains { $0.id == late.id && $0.status == .pending })
        XCTAssertEqual(store.tasks.count, 1, "La tarea sigue en su pestaña")

        let ended = try XCTUnwrap(store.endMode())
        XCTAssertEqual(ended.kind, .vacation)
        XCTAssertNil(store.mode)
        XCTAssertNil(store.modeBook.ended, "Empezó hoy: no hubo vacaciones de las que volver")
        XCTAssertNil(store.endMode())
    }

    func testEndingItEarlyDoesNotBringTheOfferBack() throws {
        let store = makeStore()
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Vacaciones en el sur", startTime: at(0), endTime: at(0, 8), section: .personal)))
        XCTAssertTrue(store.startMode(try XCTUnwrap(store.modeOffer()).mode))
        XCTAssertNotNil(store.endMode())
        XCTAssertNil(store.modeOffer(), "El viaje sigue en la agenda, pero ella ya dijo que no")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.mode?.kind, .vacation)
    }

    func testStartingItIsUndoneInOneTap() throws {
        let store = makeStore()
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Despertar", startTime: at(7, 1), section: .personal, isReminder: true, reminderOffsets: [0], alarm: true)))
        let alarm = try XCTUnwrap(store.events.first)
        XCTAssertTrue(store.startMode(mode(.vacation, 0, 3), droppingWakeUps: true))
        XCTAssertTrue(store.events.isEmpty)
        let receipt = try XCTUnwrap(store.pendingChange)
        XCTAssertTrue(receipt.text.hasPrefix("Vacaciones hasta"), receipt.text)
        XCTAssertTrue(store.undoChange(receipt))
        XCTAssertNil(store.mode)
        XCTAssertEqual(store.events.map(\.id), [alarm.id], "Vuelve el mismo despertador")
        XCTAssertEqual(store.events.first?.alarm, true)
    }

    func testAnExamWeekSchedulesTheBlocksThePersonChose() throws {
        let store = makeStore()
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Prueba de historia", startTime: at(8.5, 3), endTime: at(10, 3), section: .estudio)))
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Control 2 de física", startTime: at(10, 4), endTime: at(11, 4), section: .estudio)))
        let offer = try XCTUnwrap(store.modeOffer())
        XCTAssertEqual(offer.mode.kind, .exams)
        let plan = store.studyPlan(until: at(0, 4))
        XCTAssertEqual(plan.exams.map(\.title), ["Prueba de historia", "Control 2 de física"])
        XCTAssertEqual(Set(plan.blocks.map(\.title)), ["Estudiar historia", "Estudiar física"])
        XCTAssertTrue(store.startMode(offer.mode, study: plan.blocks))
        XCTAssertNil(store.modeOffer(), "Ya está puesto")
        XCTAssertEqual(store.events.filter { $0.title.hasPrefix("Estudiar") }.count, plan.blocks.count)
        XCTAssertTrue(store.studyPlan(until: at(0, 4)).blocks.isEmpty, "Lo agendado ya cuenta")
        let receipt = try XCTUnwrap(store.pendingChange)
        XCTAssertTrue(store.undoChange(receipt))
        XCTAssertEqual(store.events.count, 2)
        XCTAssertNil(store.mode)
    }

    func testTheNextBlockIsAProposalWithItsReason() throws {
        let store = makeStore()
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Prueba de historia", startTime: at(8.5, 2), endTime: at(10, 2), section: .estudio)))
        let found = try XCTUnwrap(store.deskProposals().first { $0.kind == .study })
        let decision = try XCTUnwrap(FocusDesk.decision(found, tasks: [], events: store.events, goals: [], now: at(10)))
        XCTAssertEqual(decision.title, "Estudiar historia")
        XCTAssertTrue(decision.why?.hasPrefix("Tienes «Prueba de historia»") == true, decision.why ?? "")
        XCTAssertTrue(store.decide(found, accepting: true))
        XCTAssertEqual(store.events.filter { $0.title == "Estudiar historia" }.map(\.section), [.estudio])
        XCTAssertFalse(store.deskProposals().contains { $0.kind == .study }, "Fuera de la semana de pruebas basta con un rato")
        XCTAssertTrue(store.startMode(mode(.exams, 0, 2)))
        XCTAssertTrue(store.deskProposals().contains { $0.kind == .study }, "En semana de pruebas propone el que falta")
    }

    func testTheConversationStartsItAndEndsIt() throws {
        let store = makeStore()
        store.updateSettings { $0.novaMemoryEnabled = false }
        let until = NovaTimeFormatter.formatISODate(from: at(0, 5))
        store.receiveNovaResult(answer(.saveMemory(key: "modo_vacaciones", value: "hasta \(until)", category: "preference")), userText: "estoy de vacaciones hasta el otro martes")
        XCTAssertEqual(store.mode, FocusMode(kind: .vacation, from: at(0), until: at(0, 5)))
        let said = try XCTUnwrap(store.novaMessages.last?.content)
        XCTAssertTrue(said.contains("las tareas y las metas esperan"), said)
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.allSatisfy { !FocusMode.isMode(key: $0.key) }, "No es algo que recordar")
        XCTAssertNotNil(store.pendingChange)

        store.receiveNovaResult(answer(.forgetMemory(key: "modo_vacaciones")), userText: "ya volví de vacaciones")
        XCTAssertNil(store.mode)
        XCTAssertNil(store.novaPendingProposal, "Terminarlo no borra nada: no hace falta confirmarlo")
        XCTAssertTrue(store.novaMessages.last?.content.contains("Terminé «Vacaciones»") == true || store.novaMessages.last?.content.contains("terminé «Vacaciones»") == true,
                      store.novaMessages.last?.content ?? "")
    }

    func testAnImpossibleDateIsNotGuessed() {
        let store = makeStore()
        store.receiveNovaResult(answer(.saveMemory(key: "modo_vacaciones", value: "hasta 2019-01-10", category: "preference")), userText: "estoy de vacaciones hasta el 10 de enero de 2019")
        XCTAssertNil(store.mode)
        XCTAssertTrue(store.novaMessages.last?.content.contains("No entendí hasta cuándo") == true, store.novaMessages.last?.content ?? "")
    }

    func testTheAssistantKnowsTheModeFirst() async throws {
        var asked: [NovaService.Request] = []
        let store = makeStore(chat: { request in asked.append(request); throw URLError(.notConnectedToInternet) })
        store.syncCredentials = .init(accessToken: "token", userId: UUID())
        NovaAIConsent.grant()
        XCTAssertTrue(store.startMode(mode(.exams, 0, 4)))
        store.sendNovaMessage("qué me recomiendas hacer hoy")
        for _ in 0..<100 where asked.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(asked.first?.userMemories.first?.hasPrefix("modo_pruebas: Está en semana de pruebas hasta el ") == true, asked.first?.userMemories.first ?? "")
        store.cancelNovaRequest()
    }

    func testMessagesOfTheDayFollowTheMode() async throws {
        var asked: [NovaService.DayNotesRequest] = []
        let store = makeStore(notes: { request in asked.append(request); return [] })
        store.syncCredentials = .init(accessToken: "token", userId: UUID())
        NovaAIConsent.grant()
        store.updateSettings { $0.dayNotesEnabled = true; $0.dayNotesPerDay = 3 }
        store.novaMessages = [NovaMessage(role: .user, content: "Hola", timestamp: at(9, -1))]
        XCTAssertTrue(store.startMode(mode(.calm, 0, 2)))
        store.refreshDayNotes(now: at(10), calendar: calendar)
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertTrue(asked.isEmpty, "Con calma no escribe")

        XCTAssertTrue(store.startMode(mode(.vacation, 0, 6)))
        store.refreshDayNotes(now: at(10), calendar: calendar)
        for _ in 0..<100 where asked.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        let request = try XCTUnwrap(asked.first)
        XCTAssertEqual(request.perDay, 1)
        XCTAssertTrue(request.userMemories.first?.hasPrefix("modo_vacaciones: Está de vacaciones") == true, request.userMemories.first ?? "")
        XCTAssertTrue(request.moments.filter { !$0.isFirst }.allSatisfy { calendar.component(.hour, from: $0.at) >= 11 }, "\(request.moments.map(\.at))")
    }

    /// Lo que ya estaba programado hablaba de otra cosa.
    func testWhatWasWrittenForThoseDaysIsDropped() {
        let store = makeStore()
        store.updateSettings { $0.dayNotesEnabled = true }
        let moment = DayNotePlanner.Moment(id: "m1", at: at(17))
        store.receiveDayNotes([DayNoteDraft(moment: "m1", kind: "idea", text: "Adelanta hoy el informe de costos con una lista de tres puntos.", eventId: nil)],
                              moments: [moment], now: at(10), calendar: calendar)
        XCTAssertEqual(store.dayNotes.notes.count, 1)
        XCTAssertTrue(store.startMode(mode(.vacation, 0, 6)))
        XCTAssertTrue(store.dayNotes.notes.isEmpty)
    }

    func testTheMorningSummaryOnThoseDays() {
        let flight = FocusEvent(title: "Vuelo", startTime: at(16, 1), endTime: at(18, 1), section: .personal)
        let task = FocusTask(title: "Pagar la luz", dueDate: at(0, 1))
        func plan(_ mode: FocusMode?, events: [FocusEvent]) -> [Date] {
            MorningSummary.plan(events: events, tasks: [task], minutes: 8 * 60, name: nil, style: .focus, now: at(9), days: 3, mode: mode).map(\.fireDate)
        }
        XCTAssertEqual(plan(nil, events: [flight]), [at(8, 1), at(8, 2), at(8, 3)])
        XCTAssertEqual(plan(mode(.vacation, 0, 2), events: [flight]), [at(10, 1), at(8, 3)], "Solo si hay algo, y más tarde; después vuelve solo")
        XCTAssertEqual(plan(mode(.calm, 0, 2), events: [flight]), [at(8, 3)])
        XCTAssertEqual(plan(mode(.exams, 0, 2), events: [flight]), [at(8, 1), at(8, 2), at(8, 3)])
    }

    func testComingBackOffersToSortWhatWaited() throws {
        let store = makeStore()
        XCTAssertTrue(store.addTask(FocusTask(title: "Pagar la luz", dueDate: at(0, -3))))
        XCTAssertTrue(store.startMode(mode(.vacation, -6, -1)))
        XCTAssertNil(store.mode, "Terminaron ayer")
        XCTAssertEqual(store.tasksAfterVacation(), 1)
        store.forgetVacation()
        XCTAssertEqual(store.tasksAfterVacation(), 0)
        XCTAssertNil(store.modeBook.mode)
    }

    func testWhatItOfferedAndWasDeclinedIsNotOfferedAgain() throws {
        let store = makeStore()
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Vacaciones en el sur", startTime: at(0, 1), endTime: at(0, 8), section: .personal)))
        let offer = try XCTUnwrap(store.modeOffer())
        XCTAssertEqual(offer.mode.kind, .vacation)
        store.declineMode(offer)
        XCTAssertNil(store.modeOffer())
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.modeOffer(), offer)
    }

    func testItIsKeptWithTheAccount() {
        let store = makeStore(), account = UUID()
        store.applyAuthChange(accessToken: "token", userId: account)
        XCTAssertTrue(store.startMode(mode(.vacation, 0, 6)))
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertNil(store.mode)
        store.applyAuthChange(accessToken: "token", userId: account)
        XCTAssertEqual(store.mode?.kind, .vacation)
    }
}
