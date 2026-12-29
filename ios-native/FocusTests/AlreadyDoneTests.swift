import XCTest
@testable import Focus

/// «Ya saqué la basura»: lo que está en la agenda se da por hecho, junto con su tarea si la tiene, y se puede volver atrás.
@MainActor
final class AlreadyDoneTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("AlreadyDoneTests-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    private func store() -> FocusDataStore {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.settings.novaMemoryEnabled = false
        return store
    }

    private func tell(_ store: FocusDataStore, _ text: String, _ actions: BackendAction...) {
        store.receiveNovaResult(NovaService.Result(reply: "", actions: actions, smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
            shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString), userText: text)
    }

    private func status(_ event: FocusEvent, in store: FocusDataStore) -> EventStatus? { store.events.first { $0.id == event.id }?.status }

    func testTellingItMarksTheActivityAndItCanGoBack() throws {
        let store = store(), soon = Date().addingTimeInterval(3_600)
        let trash = FocusEvent(title: "Sacar la basura", startTime: soon, isReminder: true), dinner = FocusEvent(title: "Cena con Ana", startTime: soon.addingTimeInterval(3_600))
        store.addEvent(trash); store.addEvent(dinner)
        tell(store, "ya saqué la basura", .completeEvent(id: trash.id.uuidString, done: true))
        XCTAssertEqual([status(trash, in: store), status(dinner, in: store)], [.done, .scheduled])
        XCTAssertEqual(store.novaMessages.last?.content, "Completé «Sacar la basura».")
        let receipt = try XCTUnwrap(store.pendingChange)
        XCTAssertEqual(receipt.text, "Completé «Sacar la basura»")
        XCTAssertTrue(store.undoChange(receipt))
        XCTAssertEqual(status(trash, in: store), .scheduled)
        // «Al final no la saqué»: vuelve a la agenda.
        tell(store, "listo, la saqué", .completeEvent(id: trash.id.uuidString, done: true))
        tell(store, "no, al final no la saqué", .completeEvent(id: trash.id.uuidString, done: false))
        XCTAssertEqual(status(trash, in: store), .scheduled)
        XCTAssertTrue(store.novaMessages.last?.content.hasPrefix("«Sacar la basura» vuelve a estar pendiente.") == true, store.novaMessages.last?.content ?? "")
        // Algo que ya no está no se inventa.
        tell(store, "ya lavé el auto", .completeEvent(id: UUID().uuidString, done: true))
        XCTAssertEqual(store.events.filter { $0.status == .done }.count, 0)
    }

    /// De algo que se repite se marca esa vez, y las anteriores que quedaron sin marcar.
    func testOnlyThatDayOfSomethingThatRepeats() throws {
        let store = store(), calendar = Calendar.current
        let start = try XCTUnwrap(calendar.date(bySettingHour: 21, minute: 0, second: 0, of: calendar.startOfDay(for: Date()).addingTimeInterval(86_400)))
        guard case .started = store.startSeries(.days(1), like: FocusEvent(title: "Tomar la pastilla", startTime: start, isReminder: true)) else { return XCTFail("No empezó a repetirse") }
        let pills = store.events.sorted { $0.startTime < $1.startTime }
        tell(store, "ya me tomé la pastilla", .completeEvent(id: pills[0].id.uuidString, done: true))
        XCTAssertEqual(store.events.filter { $0.status == .done }.map(\.id), [pills[0].id])
        XCTAssertNotNil(store.repeatRule(of: pills[1]), "Sigue repitiéndose")
    }

    /// Un aviso con el mismo nombre que la tarea es esa tarea: se hacen, y se reabren, juntas.
    func testTheTaskAndItsActivityAreTheSameThing() throws {
        let store = store()
        store.addTask(FocusTask(title: "Llamar al banco"))
        let tomorrow = NovaTimeFormatter.formatISODate(from: Date().addingTimeInterval(86_400))
        tell(store, "recuérdame llamar al banco mañana a las 5", .addEvent(BackendEventCreate(title: "Llamar al banco", timeString: "17:00", endTimeString: nil,
            dateString: tomorrow, section: nil, icon: "alarm", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil)))
        let task = try XCTUnwrap(store.tasks.first), alert = try XCTUnwrap(store.events.first)
        XCTAssertEqual(alert.isReminder, true)
        XCTAssertEqual(task.linkedEventId, alert.id); XCTAssertEqual(alert.linkedTaskIds, [task.id])
        XCTAssertEqual(task.dueDate.map(NovaTimeFormatter.formatISODate), tomorrow, "Queda para el día del aviso")
        func both(_ done: Bool, _ why: String) {
            XCTAssertEqual(store.tasks.first?.done, done, why); XCTAssertEqual(status(alert, in: store), done ? .done : .scheduled, why)
        }
        // Desde el círculo de la tarea.
        XCTAssertTrue(store.toggleTaskWithUndo(task.id)); both(true, "El aviso ya no hace falta")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange))); both(false, "Vuelven las dos")
        // Desde la agenda.
        XCTAssertTrue(store.completeEvent(alert)); both(true, "La tarea también")
        XCTAssertTrue(store.reopenEvent(alert)); both(false, "Se reabren juntas")
        // Conversando: es una sola cosa, aunque lleguen las dos.
        tell(store, "ya llamé al banco", .completeTask(id: task.id.uuidString, done: true), .completeEvent(id: alert.id.uuidString, done: true))
        both(true, "Conversando")
        XCTAssertEqual(store.novaMessages.last?.content, "Completé «Llamar al banco».")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange))); both(false, "Y se deshace entero")
        XCTAssertTrue(store.completeEvent(alert)); both(true, "Otra vez")
        tell(store, "al final no llamé", .completeTask(id: task.id.uuidString, done: false), .completeEvent(id: alert.id.uuidString, done: false))
        both(false, "Se reabren conversando")
        XCTAssertEqual(store.novaMessages.last?.content.components(separatedBy: "vuelve a estar pendiente").count, 2, store.novaMessages.last?.content ?? "")
        // «No alcancé, déjalo para pasado mañana»: vuelven las dos, y las dos cambian de día.
        XCTAssertTrue(store.completeEvent(alert)); both(true, "Y otra")
        let later = NovaTimeFormatter.formatISODate(from: Date().addingTimeInterval(2 * 86_400))
        tell(store, "no alcancé, déjalo para pasado mañana", .editEvent(id: alert.id.uuidString, updates: BackendEventUpdates(title: nil, timeString: nil, endTimeString: nil, dateString: later, location: nil, reminderOffsets: nil, reminderNotes: nil)))
        both(false, "Con otro día vuelve a estar pendiente")
        XCTAssertEqual(store.tasks.first?.dueDate.map(NovaTimeFormatter.formatISODate), later)
    }

    /// Un aviso antes de la fecha de la tarea solo la adelanta: completarlo no la da por hecha.
    func testAnEarlyAlertLeavesTheTaskPending() throws {
        let store = store(), calendar = Calendar.current, today = calendar.startOfDay(for: Date())
        func day(_ days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: today)! }
        let later = FocusTask(title: "Entregar el informe", dueDate: day(4)), evening = FocusTask(title: "Mandar las fotos", dueDate: day(1), dueTime: calendar.date(bySettingHour: 18, minute: 0, second: 0, of: day(1)))
        let late = FocusTask(title: "Pagar la luz", dueDate: day(-1))
        for task in [later, evening, late] { XCTAssertTrue(store.addTask(task)) }
        for (title, away) in [("Entregar el informe", 2), ("Mandar las fotos", 1), ("Pagar la luz", 1)] {
            tell(store, "recuérdame eso a las 3 de la tarde", .addEvent(BackendEventCreate(title: title, timeString: "15:00", endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: day(away)),
                section: nil, icon: "alarm", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil)))
            let alert = try XCTUnwrap(store.events.first { $0.title == title }, title)
            XCTAssertEqual(alert.isReminder, true, title)
            XCTAssertTrue(store.completeEvent(alert), title)
        }
        XCTAssertEqual([later, evening, late].map { task in store.tasks.first { $0.id == task.id }?.done }, [false, false, true], "Solo la que ya había vencido es esa misma cosa")
        XCTAssertEqual(store.tasks.first { $0.id == later.id }?.dueDate, day(4))
        XCTAssertNil(store.tasks.first { $0.id == evening.id }?.linkedEventId, "Sigue avisando a su hora")
    }

    /// «El lunes 15» podía ser de cualquier mes.
    func testTheDayIsSaidWithItsMonthWhenItIsFar() throws {
        func day(_ text: String) throws -> Date { try XCTUnwrap(NovaTimeFormatter.parseISODate(text)) }
        for (date, words) in [("2026-12-28", "hoy"), ("2026-12-29", "mañana"), ("2026-12-31", "el jueves 31"), ("2027-01-03", "el domingo 3"), ("2027-01-04", "el lunes 4 de enero"),
                              ("2026-12-22", "el martes 22"), ("2026-12-21", "el lunes 21 de diciembre"), ("2027-12-27", "el lunes 27 de diciembre de 2027")] {
            XCTAssertEqual(DateFormatters.dayWords(try day(date), today: try day("2026-12-28").addingTimeInterval(17 * 3600)), words, date)
        }
        let store = store(), far = Date().addingTimeInterval(12 * 86_400)
        store.addEvent(FocusEvent(title: "Dentista", startTime: Date().addingTimeInterval(86_400)))
        let moved = BackendEventUpdates(title: nil, timeString: nil, endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: far), location: nil, reminderOffsets: nil, reminderNotes: nil)
        tell(store, "pasa el dentista", .editEvent(id: try XCTUnwrap(store.events.first).id.uuidString, updates: moved))
        let said = try XCTUnwrap(store.novaMessages.last?.content)
        XCTAssertTrue(said.hasPrefix("Actualicé «Dentista»: \(DateFormatters.dayWords(far)) a las "), said)
        XCTAssertTrue(DateFormatters.dayWords(far).contains(" de "), said)
    }

    /// Una tarea que cambia de día decía solo «Actualicé»: «¿para cuándo quedó?» no tenía de dónde salir.
    func testATaskThatMovesSaysItsNewDay() throws {
        let store = store()
        store.addTask(FocusTask(title: "Pagar el arriendo"))
        let id = try XCTUnwrap(store.tasks.first).id.uuidString, tomorrow = NovaTimeFormatter.formatISODate(from: Date().addingTimeInterval(86_400))
        tell(store, "para mañana", .editTask(id: id, updates: BackendTaskUpdates(date: tomorrow)))
        XCTAssertEqual(store.novaMessages.last?.content, "Actualicé «Pagar el arriendo»: mañana (antes, sin fecha).")
        tell(store, "a las 6 de la tarde", .editTask(id: id, updates: BackendTaskUpdates(time: "18:00")))
        XCTAssertEqual(store.novaMessages.last?.content, "Actualicé «Pagar el arriendo»: mañana a las 18:00 (antes, mañana).")
        tell(store, "cámbiale el nombre", .editTask(id: id, updates: BackendTaskUpdates(label: "Pagar el arriendo y la luz")))
        XCTAssertEqual(store.novaMessages.last?.content, "Actualicé «Pagar el arriendo y la luz».")
    }

    /// «Desde el 5, solo los lunes»: el recibo decía los días de antes.
    func testAChangeFromADateOnSaysTheNewDays() throws {
        let store = store(), calendar = Calendar.current, today = calendar.startOfDay(for: Date())
        let first = try XCTUnwrap((1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.first { [3, 5].contains(calendar.component(.weekday, from: $0)) })
        let start = try XCTUnwrap(calendar.date(bySettingHour: 19, minute: 0, second: 0, of: first))
        guard case .started = store.startSeries(.weekdays([3, 5], weeks: 1), like: FocusEvent(title: "Clase de pintura", startTime: start)) else { return XCTFail("No empezó a repetirse") }
        let before = store.events.sorted { $0.startTime < $1.startTime }, target = before[2]
        let from = BackendEventUpdates(title: nil, timeString: nil, endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: target.startTime), location: nil, reminderOffsets: nil, reminderNotes: nil)
        tell(store, "desde ahí solo los lunes", .editSeries(id: target.id.uuidString, updates: from,
            change: BackendSeriesChange(recurrence: BackendRecurrence(pattern: "weekly", weekday: 1, count: nil, startDate: nil, weekdays: [1]))))
        let said = try XCTUnwrap(store.novaMessages.last?.content)
        XCTAssertTrue(said.contains("los lunes a las 19:00"), said)
        XCTAssertFalse(said.contains("martes"), said)
        XCTAssertEqual(store.events.filter { $0.startTime < target.startTime }.map(\.id).count, 2, "Las de antes siguen")
    }

    func testTheTerminalIsNotAnEnding() {
        for text in ["cambia la hora de salir al terminal a las 6:20", "nos vemos en los terminales a las 5"] { XCTAssertFalse(NovaActionNormalizer.userMentionedExplicitEndTime(in: text), text) }
        for text in ["la clase termina a las 5", "terminamos a las 11", "salgo a las 6"] { XCTAssertTrue(NovaActionNormalizer.userMentionedExplicitEndTime(in: text), text) }
    }
}
