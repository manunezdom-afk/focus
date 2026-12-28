import XCTest
@testable import Focus

/// «Se me atrasó todo»: qué se corre, qué se queda, qué pasa a otro día, cómo se acepta y cómo se pide.
@MainActor
final class LateDayTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current
    /// Un martes cualquiera.
    private lazy var day = calendar.startOfDay(for: calendar.date(from: DateComponents(year: 2027, month: 1, day: 12)) ?? Date())

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Late-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        NovaAIConsent.revoke()
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore(chat: @escaping (NovaService.Request) async throws -> NovaService.Result = { _ in throw URLError(.notConnectedToInternet) }) -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                            deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
                       restoreAccount: false, schedulesNotifications: false, novaTransport: chat)
    }

    private func at(_ hour: Double, _ days: Int = 0) -> Date {
        let date = calendar.date(byAdding: .day, value: days, to: day) ?? day
        return calendar.date(bySettingHour: Int(hour), minute: Int((hour * 60).rounded()) % 60, second: 0, of: date) ?? date
    }

    private func event(_ title: String, _ from: Double, _ to: Double, _ section: EventSection = .personal, days: Int = 0) -> FocusEvent {
        FocusEvent(title: title, startTime: at(from, days), endTime: at(to, days), section: section)
    }

    private lazy var study = event("Estudiar historia", 8.5, 10, .estudio)
    private lazy var meeting = event("Reunión de equipo", 11, 12, .reunion)
    private lazy var gym = event("Gimnasio", 12, 13, .entrenamiento)
    private lazy var report = event("Escribir el informe", 16, 18, .foco)
    private lazy var reading = event("Leer", 21, 22)
    private var sample: [FocusEvent] { [study, meeting, gym, report, reading] }

    private func plan(_ events: [FocusEvent]? = nil, _ pace: LateDay.Pace = .now, _ choices: [UUID: LateDay.Choice] = [:], facts: [(String, String)] = [],
                      doing: (id: UUID?, until: Date)? = nil, now: Double = 10) -> LateDay {
        LateDay.plan(events: events ?? sample, about: AboutMe(facts.map { NovaMemory(category: .schedulingRule, key: $0.0, value: $0.1) }), pace: pace, choices: choices,
                     doing: doing, now: at(now), calendar: calendar)
    }

    /// «Estudiar historia 12:00», en el orden en que queda; con el día si no es hoy.
    private func lines(_ items: [LateDay.Item]) -> [String] {
        items.map { item in
            let parts = calendar.dateComponents([.hour, .minute], from: item.slot.start), days = calendar.dateComponents([.day], from: day, to: item.slot.start).day ?? 0
            return "\(item.event.title) \(String(format: "%d:%02d", parts.hour ?? 0, parts.minute ?? 0))\(days > 0 ? " +\(days)" : "")"
        }
    }

    // MARK: Ordenar

    func testTheirOwnThingsSlideInOrderAroundWhatHasItsHour() {
        let plan = plan()
        XCTAssertEqual(lines(plan.today), ["Reunión de equipo 11:00", "Estudiar historia 12:00", "Gimnasio 13:30", "Escribir el informe 16:00", "Leer 21:00"])
        XCTAssertEqual(plan.moved.map(\.title), ["Estudiar historia", "Gimnasio"], "Se corre solo lo necesario")
        XCTAssertEqual(plan.moved.map { $0.lastsUntil.timeIntervalSince($0.startTime) }, [5400, 3600], "Duran lo mismo")
        XCTAssertEqual(plan.headline, "Así puede quedar tu día")
        XCTAssertEqual(plan.detail(calendar: calendar), "Muevo 2 más tarde. Lo que tiene su hora sigue igual.")
        func plain(_ text: String) -> String { text.replacingOccurrences(of: "\u{00A0}", with: " ") }
        XCTAssertEqual(plan.today.map { plain(plan.caption($0)) },
                       ["A su hora · 1 h", "Antes a las \(FocusSession.clock(at(8.5))) · 1 h 30 min", "Antes a las \(FocusSession.clock(at(12))) · 1 h", "Sigue igual · 2 h", "Sigue igual · 1 h"].map(plain))
    }

    func testMovingEverythingLaterSendsTheLastOneToAnotherDay() {
        let plan = plan(nil, .push(by: 60))
        XCTAssertEqual(lines(plan.today), ["Reunión de equipo 11:00", "Estudiar historia 12:00", "Gimnasio 13:30", "Escribir el informe 17:00"])
        XCTAssertEqual(lines(plan.later), ["Leer 21:00 +1"], "No se acuesta más tarde por esto")
        XCTAssertEqual(plan.detail(calendar: calendar), "Muevo 3 más tarde y 1 pasa a mañana. Lo que tiene su hora sigue igual.")
        XCTAssertEqual(LateDay.Pace.push(by: 60).label, "Todo 1 h más tarde")
        XCTAssertEqual(LateDay.Pace.resume(after: 30).label, "Retomo en 30 min")
    }

    func testTheHourTheyComeBack() {
        XCTAssertEqual(lines(plan([study, gym], .resume(after: 30)).today), ["Estudiar historia 10:30", "Gimnasio 12:00"])
        XCTAssertEqual(lines(plan([study], now: 10.05).today), ["Estudiar historia 10:05"], "A las 10:03 nadie parte a las 10:03")
    }

    func testAFocusSessionComesFirst() {
        XCTAssertEqual(lines(plan([study, gym], doing: (nil, at(10.7))).today), ["Estudiar historia 10:45", "Gimnasio 12:15"])
        XCTAssertEqual(lines(plan([study, gym], doing: (study.id, at(10.7))).today), ["Gimnasio 12:00"], "Lo que está haciendo no se corre")
    }

    func testBusyHoursAreRespected() {
        let work = [("trabajo", "Trabajas de lunes a viernes de 9:00 a 18:00")]
        XCTAssertEqual(lines(plan([event("Trotar", 7, 8, .entrenamiento)], facts: work).today), ["Trotar 18:00"], "En el trabajo no va a salir a trotar")
        XCTAssertEqual(lines(plan([event("Escribir el informe", 9, 11, .foco)], facts: work).today), ["Escribir el informe 10:00"], "Eso ya era parte de su trabajo")
    }

    func testWhatRepeatsIsSkippedInsteadOfDoubled() {
        let tomorrow = event("Leer", 21, 22, days: 1)
        let late = plan([reading, tomorrow], .push(by: 60), now: 20)
        XCTAssertEqual(late.skipped.map(\.event.title), ["Leer"])
        XCTAssertEqual(late.dropped.map(\.id), [reading.id], "Hoy no va, y mañana ya está")
        XCTAssertEqual(late.skipped.map { late.caption($0) }, ["Mañana te toca otra vez"])
        let over = plan([reading, tomorrow], now: 21.75)
        XCTAssertTrue(over.dropped.isEmpty, "Su hora ya partió: queda donde está")
        XCTAssertEqual(over.changes, 0)
        XCTAssertEqual(over.headline, "Hoy ya no alcanza")
        // Mañana está lleno, y el día en que cabe ya le toca otra vez.
        let full = plan([reading, event("Feria", 8, 22, .reunion, days: 1), event("Leer", 9, 10, days: 2)], .push(by: 60), now: 20)
        XCTAssertEqual(full.dropped.map(\.id), [reading.id])
        XCTAssertEqual(full.skipped.map { full.caption($0) }, ["El jueves 14 te toca otra vez"])
    }

    func testWhatIsOldIsLeftUnlessTheySayOtherwise() {
        let old = event("Estudiar historia", 8, 9, .estudio)
        let plan = plan([old, gym], now: 12.5)
        XCTAssertEqual(plan.earlier.map(\.event.title), ["Estudiar historia"])
        XCTAssertEqual(plan.caption(plan.earlier[0]), "Era a las \(FocusSession.clock(at(8)))")
        XCTAssertEqual(plan.options(plan.earlier[0]).map(\.title), ["Me faltó", "Ya la hice"])
        XCTAssertEqual(lines(self.plan([old, gym], .now, [old.id: .move], now: 12.5).today), ["Estudiar historia 12:30", "Gimnasio 13:30"])
    }

    func testEachOneCanBeDecided() {
        XCTAssertEqual(lines(plan(nil, .now, [gym.id: .keep]).today), ["Reunión de equipo 11:00", "Gimnasio 12:00", "Estudiar historia 13:00", "Escribir el informe 16:00", "Leer 21:00"])
        let done = plan(nil, .now, [study.id: .done])
        XCTAssertEqual(done.completed.map(\.status), [.done])
        XCTAssertEqual(lines(done.today), ["Reunión de equipo 11:00", "Gimnasio 12:00", "Escribir el informe 16:00", "Leer 21:00"], "Lo demás ya no tiene que correrse")
        XCTAssertEqual(done.detail(calendar: calendar), "1 ya está hecha. Lo que tiene su hora sigue igual.")
        XCTAssertEqual(lines(plan(nil, .now, [study.id: .later]).later), ["Estudiar historia 8:30 +1"], "Lo más cerca posible de su hora")
        let left = plan(nil, .now, [study.id: .keep])
        XCTAssertEqual(left.earlier.map(\.event.title), ["Estudiar historia"])
        XCTAssertEqual(left.headline, "Vas bien: alcanzas todo")
        XCTAssertEqual(lines(plan(nil, .now, [meeting.id: .move]).today).prefix(3), ["Estudiar historia 10:00", "Reunión de equipo 11:30", "Gimnasio 12:30"], "También lo que tiene su hora, si lo pide")
    }

    func testWhatIsNotTheirsToMove() {
        var outside = event("Clase de inglés", 10, 11), alarm = event("Despertar", 10.5, 10.5), note = event("Llamar al banco", 10.5, 10.5)
        outside.source = .apple
        alarm.alarm = true
        note.isReminder = true
        let plan = plan([outside, alarm, note, study])
        XCTAssertEqual(lines(plan.today), ["Clase de inglés 10:00", "Estudiar historia 11:00"], "Un recordatorio y una alarma no ocupan un rato")
        XCTAssertTrue(plan.options(plan.today[0]).isEmpty, "Lo del calendario se cambia en el calendario")
        XCTAssertEqual(plan.options(plan.today[1]).map(\.title), ["No moverla", "Pasarla a otro día", "Ya la hice"])
    }

    func testWhatHasItsHour() {
        for title in ["Almuerzo con Ana", "Almuerzo de trabajo", "Estudiar con Ana", "Clase de cálculo", "Hora al dentista", "Partido de fútbol", "Vuelo a Lima", "Cumpleaños de Tomás",
                      "Prueba de historia", "Buscar a mi hermano", "Cine", "Trabajo", "Colegio", "Turno de noche"] {
            XCTAssertTrue(LateDay.hasItsHour(event(title, 17, 18)), title)
        }
        for title in ["Estudiar para la prueba", "Preparar la reunión", "Practicar guitarra", "Gimnasio", "Leer", "Ordenar la pieza", "Escribir el informe", "Lavar el auto", "Trotar", "Correr con música",
                      "Almuerzo", "Siesta", "Llamar a mi mamá", "Trabajar en el informe"] {
            XCTAssertFalse(LateDay.hasItsHour(event(title, 17, 18)), title)
        }
        XCTAssertTrue(LateDay.hasItsHour(event("Bodega", 9, 18, .foco)), "Una jornada entera no se corre")
        XCTAssertTrue(LateDay.hasItsHour(event("Presupuesto", 17, 18, .reunion)))
        // Una llegada se corre con lo suyo, no sola.
        func open(_ title: String) -> FocusEvent { var value = event(title, 17, 18); value.inferredDuration = true; return value }
        XCTAssertTrue(LateDay.hasItsHour(open("Llegar al taller de Leo")))
        XCTAssertFalse(LateDay.hasItsHour(open("Salir a correr")))
    }

    func testWhenItIsOffered() {
        XCTAssertTrue(LateDay.looksLate(events: sample, now: at(10), calendar: calendar), "Estudiar partía a las 8:30")
        XCTAssertFalse(LateDay.looksLate(events: [meeting, gym], now: at(10), calendar: calendar), "Todavía nada se atrasa")
        XCTAssertFalse(LateDay.looksLate(events: [study, meeting], now: at(10), calendar: calendar), "No viene nada más que pueda correrse")
        XCTAssertTrue(LateDay.isUseful(events: [study], now: at(10), calendar: calendar) && LateDay.isUseful(events: [meeting, gym], now: at(10), calendar: calendar), "Pero está en el botón +")
        XCTAssertFalse(LateDay.isUseful(events: [meeting], now: at(10), calendar: calendar))
        XCTAssertFalse(LateDay.isUseful(events: sample, now: at(12, 3), calendar: calendar))
    }

    func testWithNothingToMoveItSaysSo() {
        XCTAssertEqual(plan([]).headline, "Hoy no te queda nada más")
        XCTAssertEqual(plan([]).detail(calendar: calendar), "Cuando algo se te atrase, dímelo y te muestro cómo puede quedar el resto del día.")
        XCTAssertEqual(plan([meeting]).headline, "No hay nada que correr")
        XCTAssertEqual(plan([gym]).headline, "Vas bien: alcanzas todo")
        XCTAssertEqual(plan([gym]).detail(calendar: calendar), "Nada se te cruza. Si vas a tardar más, cambia desde cuándo retomas.")
    }

    // MARK: Aceptarlo

    func testAcceptingItIsOneUndo() throws {
        let store = makeStore()
        for event in sample { XCTAssertTrue(store.addEvent(event)) }
        let task = FocusTask(title: "Estudiar historia", priority: .alta, dueDate: day)
        XCTAssertTrue(store.addTask(task))
        var linked = try XCTUnwrap(store.events.first { $0.title == "Estudiar historia" })
        linked.linkedTaskIds = [task.id]
        XCTAssertTrue(store.updateEvent(linked))
        var mine = try XCTUnwrap(store.tasks.first)
        mine.linkedEventId = linked.id
        mine.dueDate = day
        XCTAssertTrue(store.updateTask(mine))
        let before = store.events.map { "\($0.title) \($0.startTime) \($0.status)" }

        let plan = store.lateDay(.now, choices: [linked.id: .later, gym.id: .done], now: at(10))
        XCTAssertEqual(lines(plan.later), ["Estudiar historia 8:30 +1"])
        XCTAssertTrue(store.applyLateDay(plan))
        let moved = try XCTUnwrap(store.events.first { $0.id == linked.id })
        XCTAssertEqual(moved.startTime, at(8.5, 1))
        XCTAssertEqual(moved.linkedTaskIds, [task.id])
        XCTAssertEqual(store.events.first { $0.id == gym.id }?.status, .done)
        XCTAssertEqual(store.tasks.first?.dueDate, calendar.startOfDay(for: at(8.5, 1)), "La tarea se va de día con su rato")
        let receipt = try XCTUnwrap(store.pendingChange)
        XCTAssertEqual(receipt.text, "Ordené tu día")

        XCTAssertTrue(store.undoChange(receipt))
        XCTAssertEqual(store.events.map { "\($0.title) \($0.startTime) \($0.status)" }, before)
        XCTAssertEqual(store.tasks.first?.dueDate, day)
        XCTAssertNil(store.pendingChange)
    }

    func testSkippingTodayKeepsTheRest() throws {
        let store = makeStore()
        guard case .started = store.startSeries(.everyDay, like: reading, now: at(9)) else { return XCTFail("No empezó a repetirse") }
        let today = try XCTUnwrap(store.events.first { calendar.isDate($0.startTime, inSameDayAs: day) }), count = store.events.count
        let plan = store.lateDay(.push(by: 90), now: at(20.5))
        XCTAssertEqual(plan.dropped.map(\.id), [today.id])
        XCTAssertTrue(store.applyLateDay(plan))
        XCTAssertEqual(store.events.count, count - 1)
        XCTAssertEqual(store.repeatRules?.count, 1, "Sigue repitiéndose")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.events.count, count)
    }

    func testWhatChangedMeanwhileIsNotOverwritten() throws {
        let store = makeStore()
        for event in [study, gym] { XCTAssertTrue(store.addEvent(event)) }
        let plan = store.lateDay(.now, now: at(10))
        var renamed = try XCTUnwrap(store.events.first { $0.id == study.id })
        renamed.title = "Estudiar biología"
        XCTAssertTrue(store.updateEvent(renamed))
        XCTAssertTrue(store.applyLateDay(plan))
        let saved = try XCTUnwrap(store.events.first { $0.id == study.id })
        XCTAssertEqual(saved.title, "Estudiar biología")
        XCTAssertEqual(saved.startTime, at(10))
        XCTAssertFalse(store.applyLateDay(LateDay.plan(events: [meeting], about: AboutMe([]), now: at(10))), "Sin cambios no hay nada que deshacer")
    }

    // MARK: Conversando

    func testWhatTheServerSends() {
        XCTAssertEqual(LateAsk.pace("ahora"), .now)
        XCTAssertEqual(LateAsk.pace("en 30"), .resume(after: 30))
        XCTAssertEqual(LateAsk.pace("+40"), .push(by: 40))
        XCTAssertEqual(LateAsk.pace("+9000"), .now)
        XCTAssertTrue(LateAsk.isLate(key: "dia_atrasado") && LateAsk.isLate(key: "Día atrasado"))
        XCTAssertFalse(LateAsk.isLate(key: "dia_favorito"))
    }

    func testAskingForItWhileTalking() async throws {
        var answers: [[BackendAction]] = []
        let store = makeStore { _ in
            NovaService.Result(reply: "", actions: answers.removeFirst(), smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
                               mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
        }
        store.syncCredentials = .init(accessToken: "token", userId: UUID())
        NovaAIConsent.grant()
        NovaResponder.testReferenceDate = at(10)
        func say(_ text: String, _ actions: [BackendAction]) async throws -> String {
            answers = [actions]
            let before = store.novaMessages.count
            store.sendNovaMessage(text)
            for _ in 0..<200 where store.isNovaTyping || store.novaMessages.count < before + 2 { try await Task.sleep(for: .milliseconds(20)) }
            return try XCTUnwrap(store.novaMessages.last).content
        }
        func late(_ value: String) -> BackendAction { .saveMemory(key: "dia_atrasado", value: value, category: "preference") }

        let empty = try await say("se me atrasó todo", [late("ahora")])
        XCTAssertEqual(empty, "Hoy no te queda nada en la agenda.")
        XCTAssertNil(store.lateDayAsked)
        XCTAssertTrue(store.addEvent(meeting))
        // Con otras palabras: lo mismo dos veces en menos de un segundo es un doble toque, y no se manda.
        let fixed = try await say("voy atrasado con todo", [late("ahora")])
        XCTAssertEqual(fixed, "Lo que te queda hoy tiene su hora: no moví nada.")
        XCTAssertNil(store.lateDayAsked)

        for event in [study, gym] { XCTAssertTrue(store.addEvent(event)) }
        let before = store.events.map(\.startTime)
        let shown = try await say("me desocupo en media hora, reordena lo que queda", [late("en 30")])
        XCTAssertEqual(shown, "Te muestro cómo puede quedar tu día. Lo dejas así con un toque.")
        XCTAssertEqual(store.lateDayAsked?.pace, .resume(after: 30))
        XCTAssertEqual(store.events.map(\.startTime), before, "Nada cambia hasta que lo acepta")
        XCTAssertNil(store.pendingChange)
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.allSatisfy { !$0.key.hasPrefix("dia_atrasado") }, "No es un recuerdo")

        store.lateDayAsked = nil
        let updates = BackendEventUpdates(title: nil, timeString: "20:00", endTimeString: nil, dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil)
        _ = try await say("se me atrasó todo, el gimnasio a las 8 de la noche", [late("ahora"), .editEvent(id: gym.id.uuidString, updates: updates)])
        XCTAssertEqual(store.lateDayAsked?.keeps, [gym.id], "Esa hora la eligió ella")
    }
}
