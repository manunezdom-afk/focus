import UserNotifications
import XCTest
@testable import Focus

/// La sesión de foco: cómo se reparte, cómo corre, qué avisa y cómo deja la agenda.
@MainActor
final class FocusSessionTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current
    /// Un minuto entero de hoy, para que la agenda calce sin segundos.
    private var start: Date { calendar.startOfDay(for: Date()).addingTimeInterval(15 * 3600) }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Session-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        FocusSessionCenter.shared.forget()
    }

    override func tearDown() async throws {
        FocusSessionCenter.shared.forget()
        NovaAIConsent.revoke()
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    private func after(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }

    private func session(_ minutes: Int = 45, rests: Bool = true, title: String = "Estudiar") -> FocusSession {
        FocusSession(owner: "guest", title: title, kind: "estudio", startedAt: start, parts: FocusSession.split(minutes, rests: rests))
    }

    private func makeStore(chat: @escaping (NovaService.Request) async throws -> NovaService.Result = { _ in throw URLError(.notConnectedToInternet) }) -> FocusDataStore {
        let store = FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                                        deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
                                   restoreAccount: false, schedulesNotifications: false, novaTransport: chat)
        NovaAIConsent.grant()
        return store
    }

    // MARK: Cómo se reparte y cómo corre

    func testItIsSplitWithRestsInside() {
        func plan(_ minutes: Int, _ rests: Bool = true) -> [Int] { FocusSession.split(minutes, rests: rests).map { $0.isBreak ? -$0.minutes : $0.minutes } }
        XCTAssertEqual(plan(25), [25], "Algo corto va de una vez")
        XCTAssertEqual(plan(45), [20, -5, 20])
        XCTAssertEqual(plan(60), [28, -5, 27])
        XCTAssertEqual(plan(90), [27, -5, 27, -5, 26])
        XCTAssertEqual(plan(90, false), [90])
        for minutes in stride(from: 5, through: 240, by: 1) {
            let parts = FocusSession.split(minutes, rests: true)
            XCTAssertEqual(parts.reduce(0) { $0 + $1.minutes }, minutes, "Los descansos van adentro")
            if minutes >= FocusSession.restsFrom { XCTAssertTrue(parts.filter { !$0.isBreak }.allSatisfy { (18...30).contains($0.minutes) }, "\(minutes): \(parts.map(\.minutes))") }
        }
        XCTAssertEqual(plan(600, false), [240])
        XCTAssertEqual(plan(1), [5])
    }

    func testTimeStopsWhilePaused() {
        var session = session()
        XCTAssertEqual(session.remaining(at: after(10)), 35 * 60)
        XCTAssertEqual(session.end(at: after(10)), after(45))
        session.pause(at: after(10))
        XCTAssertTrue(session.isPaused)
        XCTAssertEqual(session.remaining(at: after(30)), 35 * 60, "Detenida, no corre")
        XCTAssertEqual(session.end(at: after(30)), after(65), "Si siguiera ahora")
        XCTAssertTrue(session.changes(after: after(30)).isEmpty)
        XCTAssertFalse(session.isOver(at: after(200)))
        session.resume(at: after(22))
        XCTAssertEqual(session.end(at: after(22)), after(57))
        XCTAssertEqual(session.elapsed(at: after(32)), 20 * 60)
        XCTAssertEqual(session.stretch(at: after(33))?.isBreak, true, "Lleva 21 minutos: descanso")
        XCTAssertEqual(session.fractions(at: after(33.5)), [1, 0.3, 0])
        XCTAssertEqual(session.changes(after: after(33)), [after(37), after(57)])
        XCTAssertTrue(session.isOver(at: after(57)))
    }

    func testItCanBeCutReopenedAndExtended() {
        var session = session()
        session.finish(at: after(12))
        XCTAssertEqual(session.worked, 12)
        XCTAssertEqual(session.end(at: after(100)), after(12))
        session.reopen(at: after(20))
        XCTAssertEqual(session.remaining(at: after(20)), 33 * 60, "Sigue donde quedó")
        session.extend(by: 10)
        XCTAssertEqual(session.minutes, 55)
        XCTAssertEqual(session.parts.map(\.minutes), [20, 5, 30])
        XCTAssertEqual(session.end(at: after(20)), after(63))
        session.finish(at: after(500))
        XCTAssertEqual(session.endedAt, after(63), "Terminó a su hora, aunque se mire después")
        session.extend(by: 600)
        XCTAssertEqual(session.minutes, FocusSession.lengths.upperBound)
        var forgotten = self.session()
        forgotten.pause(at: after(8))
        forgotten.finish(at: after(300))
        XCTAssertEqual(forgotten.endedAt, after(8), "La dejó detenida: terminó ahí")
    }

    // MARK: Cómo se dice y qué avisa

    func testWords() {
        XCTAssertEqual([1, 45, 60, 61, 90, 120].map(FocusSession.say), ["1 minuto", "45 minutos", "1 hora", "1 hora y 1 minuto", "1 hora y 30 minutos", "2 horas"])
        XCTAssertEqual([0, 59, 60, 2700, 3661, 24.2].map { FocusSession.countdown($0) }, ["0:00", "0:59", "1:00", "45:00", "1:01:01", "0:25"])
        XCTAssertEqual(FocusDataStore.sessionTitle("  estudiar\n física "), "Estudiar física")
        XCTAssertEqual(FocusDataStore.sessionTitle(" "), FocusSession.untitled)
        XCTAssertEqual(FocusDataStore.sessionProgress(2, of: 3), "Llevas 2 de 3 esta semana.")
        XCTAssertEqual(FocusDataStore.sessionProgress(3, of: 3), "Cumpliste tu meta de la semana: 3 de 3.")
        XCTAssertEqual(FocusDataStore.sessionProgress(4, of: 3), "Llevas 4 esta semana, y tu meta era 3.")
    }

    func testItTellsEachChange() {
        var session = session()
        session.progress = "Llevas 2 de 3 esta semana."
        let alerts = session.alerts(after: start)
        XCTAssertEqual(alerts.map(\.at), [after(20), after(25), after(45)])
        XCTAssertEqual(alerts.map(\.title), ["Descanso de 5 minutos", "Se acabó el descanso", "Terminaste: 45 minutos"])
        XCTAssertEqual(alerts[0].body, FocusSession.closed("Llevas 20 de 45 minutos. Seguimos a \(FocusSession.at(after(25)))"))
        XCTAssertEqual(alerts[1].body, "Seguimos con «Estudiar». Te quedan 20 minutos.")
        XCTAssertEqual(alerts[2].body, "Estudiar. Llevas 2 de 3 esta semana.")
        XCTAssertEqual(session.alerts(after: after(21)).map(\.title), ["Se acabó el descanso", "Terminaste: 45 minutos"])
        session.pause(at: after(21))
        XCTAssertTrue(session.alerts(after: after(21)).isEmpty, "Detenida no avisa nada")
        XCTAssertEqual(self.session(25, title: FocusSession.untitled).alerts(after: start).map(\.body), ["Quedó en tu agenda de hoy."])
        // Un aviso con el sonido de siempre, que al tocarlo abre la sesión.
        let request = FocusSessionCenter.request(alerts[0], 0, of: session)
        XCTAssertTrue(request.identifier.hasPrefix(FocusAlerts.sessionPrefix))
        XCTAssertEqual(request.content.userInfo["session"] as? String, session.id.uuidString)
    }

    // MARK: Vive fuera de las pantallas

    func testItSurvivesClosingFocus() async throws {
        let name = "session-\(UUID().uuidString)", defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let center = FocusSessionCenter(defaults: defaults, alerts: false, live: false), now = Date()
        var running = FocusSession(owner: "guest", title: "Leer", kind: "foco", startedAt: now, parts: FocusSession.split(25, rests: true))
        center.start(running)
        center.change(.pause, now: now.addingTimeInterval(60))
        XCTAssertEqual(FocusSessionCenter(defaults: defaults, alerts: false, live: false).session?.remaining(at: now), 24 * 60)
        // El botón de una sesión que ya no está no toca la de ahora.
        await center.take(.finish, of: UUID())
        XCTAssertNil(center.session?.endedAt)
        await center.take(.resume, of: running.id)
        XCTAssertEqual(center.session?.isPaused, false)
        // Terminó con Focus cerrado: al abrirlo, ya está terminada.
        running.startedAt = now.addingTimeInterval(-3600)
        center.start(running)
        let reopened = FocusSessionCenter(defaults: defaults, alerts: false, live: false)
        reopened.catchUp(now: now)
        XCTAssertEqual(reopened.session?.endedAt, now.addingTimeInterval(-3600 + 25 * 60))
        // La que quedó detenida y nadie retomó, terminó cuando la detuvo.
        running.pausedAt = now.addingTimeInterval(-3000)
        center.start(running)
        center.catchUp(now: now.addingTimeInterval(-600))
        XCTAssertNil(center.session?.endedAt)
        center.catchUp(now: now.addingTimeInterval(FocusSession.forgotten))
        XCTAssertEqual(center.session?.endedAt, running.pausedAt)
        center.forget()
        XCTAssertNil(FocusSessionCenter(defaults: defaults, alerts: false, live: false).session)
    }

    // MARK: Y la agenda

    func testTheAgendaEndsUpAsItWas() throws {
        let store = makeStore(), began = start.addingTimeInterval(20)
        let session = try XCTUnwrap(store.startSession(SessionDraft(title: "estudiar física"), minutes: 45, rests: true, now: began))
        let event = try XCTUnwrap(store.events.first)
        XCTAssertEqual([event.title, event.section.rawValue], ["Estudiar física", "estudio"])
        XCTAssertEqual([event.startTime, event.endTime], [start, after(45)], "En minutos enteros")
        XCTAssertEqual(event.reminderOffsets, [], "Empieza ahora: no hay nada que recordar")
        XCTAssertEqual([session.eventID, store.focusSession?.id], [event.id, session.id])

        store.sessions.change(.pause, now: after(10))
        store.settleSession(now: after(10))
        XCTAssertEqual(store.events.first?.endTime, after(45), "Detenida, la agenda espera")
        store.sessions.change(.resume, now: after(22))
        store.settleSession(now: after(22))
        XCTAssertEqual(store.events.first?.endTime, after(57), "Termina más tarde")

        store.sessions.change(.finish, now: after(40))
        store.settleSession(now: after(40))
        XCTAssertEqual(store.events.first?.endTime, after(40))
        XCTAssertNotNil(store.focusSession, "Sigue a la vista hasta que toque «Listo»")
        store.sessions.change(.close)
        store.settleSession()
        XCTAssertNil(store.focusSession)
        XCTAssertNil(store.sessions.session)
        XCTAssertEqual(store.events.count, 1, "Lo que hizo queda en su agenda")
    }

    func testACoupleOfMinutesDoNotCount() throws {
        let store = makeStore()
        _ = try XCTUnwrap(store.startSession(SessionDraft(), minutes: 25, rests: true, now: start))
        XCTAssertEqual(store.events.first?.title, FocusSession.untitled)
        store.sessions.change(.finish, now: after(3))
        store.settleSession(now: after(3))
        XCTAssertTrue(store.events.isEmpty)
        // Se arrepintió: vuelve, y termina a la hora que corresponde.
        store.continueSession(now: after(4))
        XCTAssertEqual(store.events.map(\.endTime), [after(26)])
        store.sessions.change(.close, now: after(26))
        store.settleSession(now: after(26))
        XCTAssertEqual(store.events.map(\.endTime), [after(26)])
    }

    func testWhatIsAlreadyInTheAgendaIsNotRepeated() throws {
        let store = makeStore(), event = FocusEvent(title: "Estudiar matemáticas", startTime: after(-10), endTime: after(50), section: .estudio)
        XCTAssertTrue(store.addEvent(event))
        XCTAssertEqual(store.sessionIdeas(now: start).first?.source, .event(event.id), "Lo que toca ahora va primero")
        let session = try XCTUnwrap(store.startSession(SessionDraft(title: event.title, source: .event(event.id)), minutes: 45, rests: true, now: start))
        XCTAssertFalse(session.ownsEvent)
        store.sessions.change(.close, now: after(2))
        store.settleSession(now: after(2))
        XCTAssertEqual(store.events.map { [$0.startTime, $0.endTime] }, [[after(-10), after(50)]], "Esa hora la puso la persona: no se toca")
    }

    func testStartingAnotherEndsTheFirst() throws {
        let store = makeStore(), task = FocusTask(title: "Escribir el informe", dueDate: calendar.startOfDay(for: start))
        XCTAssertTrue(store.addTask(task))
        _ = try XCTUnwrap(store.startSession(SessionDraft(title: "Leer"), minutes: 25, rests: true, now: start))
        let second = try XCTUnwrap(store.startSession(SessionDraft(title: task.title, source: .task(task.id)), minutes: 25, rests: true, now: after(15)))
        XCTAssertEqual(store.events.sorted { $0.startTime < $1.startTime }.map(\.endTime), [after(15), after(40)])
        XCTAssertEqual(second.taskID, task.id)
        XCTAssertEqual(store.events.first { $0.id == second.eventID }?.linkedTaskIds, [task.id])
        XCTAssertFalse(try XCTUnwrap(store.tasks.first).done, "Terminar la sesión no marca la tarea por su cuenta")
    }

    func testAnotherAccountDoesNotSeeIt() throws {
        let store = makeStore()
        var foreign = session()
        foreign.owner = "otra-cuenta"
        FocusSessionCenter.shared.start(foreign)
        XCTAssertNil(store.focusSession)
        XCTAssertTrue(store.sessionLines().isEmpty)
        store.leaveSession()
        XCTAssertNil(FocusSessionCenter.shared.session)
    }

    func testItCountsForTheGoal() throws {
        let store = makeStore(), memory = NovaMemoryStore.shared
        memory.clearAll()
        defer { memory.clearAll() }
        try memory.answer(.metas, options: ["estudios"], own: "")
        let session = try XCTUnwrap(store.startSession(SessionDraft(title: "Estudiar historia"), minutes: 45, rests: true, now: Date()))
        XCTAssertEqual(session.progress, "Llevas 1 de 3 esta semana.")
        XCTAssertEqual(store.sessionGoal(session)?.count, 1)
        XCTAssertTrue(session.alerts(after: Date()).last?.body.hasSuffix("Llevas 1 de 3 esta semana.") == true)
    }

    // MARK: Conversando

    func testAPhraseHasOneFullStop() {
        XCTAssertEqual(FocusSession.closed("Terminas a las 17:45"), "Terminas a las 17:45.")
        XCTAssertEqual(FocusSession.closed("Terminas a las 5:15 a. m."), "Terminas a las 5:15 a. m.")
        for alert in session().alerts(after: start) { XCTAssertFalse((alert.title + alert.body).contains(".."), alert.body) }
    }

    func testWhatTheServerSends() {
        XCTAssertEqual(SessionAsk("45 | Estudiar"), .start(minutes: 45, title: "Estudiar"))
        XCTAssertEqual(SessionAsk("0 | Leer"), .start(minutes: nil, title: "Leer"))
        XCTAssertEqual(SessionAsk("25"), .start(minutes: 25, title: ""))
        XCTAssertEqual([SessionAsk("pausa"), SessionAsk("sigue"), SessionAsk("termina"), SessionAsk("+10")], [.step(.pause), .step(.resume), .step(.finish), .extend(10)])
        for wrong in ["", "Estudiar", "+", "-5 | Leer", "| Leer"] { XCTAssertNil(SessionAsk(wrong), wrong) }
        XCTAssertTrue(SessionAsk.isSession(key: "sesion_foco") && SessionAsk.isSession(key: "Sesión foco") && !SessionAsk.isSession(key: "sesion_psicologo"))
    }

    func testAskingForItWhileTalking() async throws {
        var answers = ["45 | Estudiar", "pausa", "sigue", "+10", "termina"], told: [[String]] = []
        let store = makeStore { request in
            told.append(request.userMemories)
            return NovaService.Result(reply: "", actions: [.saveMemory(key: "sesion_foco", value: answers.removeFirst(), category: "preference")], smartActionsBlocked: false, smartActionsMessage: nil,
                                      confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
        }
        store.syncCredentials = .init(accessToken: "token", userId: UUID())
        NovaAIConsent.grant()
        store.updateSettings { $0.novaMemoryEnabled = false }
        func say(_ text: String) async throws -> String {
            let before = store.novaMessages.count
            store.sendNovaMessage(text)
            for _ in 0..<200 where store.isNovaTyping || store.novaMessages.count < before + 2 { try await Task.sleep(for: .milliseconds(20)) }
            let answer = try XCTUnwrap(store.novaMessages.last).content
            XCTAssertFalse(answer.contains(".."), "«a las 5:15 a. m.» ya trae su punto: \(answer)")
            return answer
        }
        let begun = try await say("Voy a estudiar 45 minutos")
        XCTAssertTrue(begun.contains("Empezaron tus 45 minutos de «Estudiar». Terminas a "), begun)
        XCTAssertTrue(begun.contains("con un descanso de 5 minutos"), begun)
        XCTAssertEqual(store.focusSession?.title, "Estudiar")
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.allSatisfy { !$0.key.hasPrefix("sesion") }, "No es un recuerdo")

        let paused = try await say("pausa")
        XCTAssertTrue(paused.contains("La detuve. Te quedan 45 minutos"), paused)
        XCTAssertTrue(told[1].contains { $0.hasPrefix("sesion_foco: Está en una sesión de foco («Estudiar») de 45 minutos que termina a ") }, "\(told[1])")
        let resumed = try await say("sigue")
        XCTAssertTrue(resumed.contains("Seguimos. Terminas a "), resumed)
        XCTAssertTrue(told[2].contains { $0.hasPrefix("sesion_foco: Tiene detenida") }, "\(told[2])")
        let longer = try await say("dame 10 minutos más")
        XCTAssertTrue(longer.contains("Agregué 10 minutos."), longer)
        XCTAssertEqual(store.focusSession?.minutes, 55)
        let ended = try await say("ya terminé")
        XCTAssertTrue(ended.contains("Fue corta, así que no quedó en tu agenda"), ended)
        XCTAssertTrue(store.events.isEmpty)
    }

    // MARK: La pantalla de bloqueo

    func testTheDayWaitsWhileTheSessionIsThere() {
        func event(_ title: String, _ from: Double, _ to: Double) -> WidgetSnapshot.Event {
            WidgetSnapshot.Event(id: UUID(), title: title, start: after(from), end: after(to), kind: "foco", pointInTime: false)
        }
        let agenda = [event("Trabajar", -30, 90), event("Fútbol", 60, 150), event("Cena", 300, 360)]
        XCTAssertEqual(DayActivityPlan.states(agenda, now: start).live?.now.title, "Trabajar")
        let plan = DayActivityPlan.states(agenda, quietUntil: after(45), now: start)
        XCTAssertNil(plan.live)
        XCTAssertEqual(plan.later?.now.title, "Fútbol", "Lo que empieza cuando termina queda programado")
        XCTAssertNil(DayActivityPlan.states(agenda, quietUntil: .distantFuture, now: start).later, "Detenida no se sabe cuándo termina")
        XCTAssertEqual(DayActivityPlan.states(agenda, quietUntil: after(-5), now: start).live?.now.title, "Trabajar", "Ya terminó")
    }
}
