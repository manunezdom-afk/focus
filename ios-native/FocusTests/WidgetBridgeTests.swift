import SwiftUI
import WidgetKit
import XCTest
@testable import Focus

/// Lo que los widgets muestran en cada momento y lo que la app les deja ver.
/// Todo es cálculo local: ni red, ni modelo, ni permisos.
@MainActor
final class WidgetBridgeTests: XCTestCase {
    private var directory: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var calendar: Calendar!
    private var day: Date!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Widget-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        suiteName = "focus.tests.widget." + UUID().uuidString
        defaults = UserDefaults(suiteName: suiteName)
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(identifier: "America/Santiago")!
        calendar = gregorian
        day = gregorian.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    }

    override func tearDown() async throws {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func at(_ hour: Int, _ minute: Int = 0, dayOffset: Int = 0) -> Date {
        let base = calendar.date(byAdding: .day, value: dayOffset, to: day)!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base)!
    }

    private func event(_ title: String, _ start: Date, _ end: Date? = nil, kind: String = "reunion",
                       pointInTime: Bool = false) -> WidgetSnapshot.Event {
        .init(id: UUID(), title: title, start: start, end: end, kind: kind, pointInTime: pointInTime, tint: nil)
    }

    private func task(_ title: String, due: Date? = nil, dueAt: Date? = nil, priority: Int = 1, today: Bool = false,
                      linked: UUID? = nil) -> WidgetSnapshot.Task {
        .init(id: UUID(), title: title, due: due, dueAt: dueAt, priority: priority, today: today, linkedEvent: linked)
    }

    private func snapshot(events: [WidgetSnapshot.Event] = [], tasks: [WidgetSnapshot.Task] = [],
                          owner: String = "yo") -> WidgetSnapshot {
        WidgetSnapshot(owner: owner, generatedAt: day, events: events, tasks: tasks, name: nil)
    }

    // MARK: - Agenda

    func testAgendaShowsOnlyWhatIsLeftOfToday() {
        let ended = event("Desayuno", at(8), at(9))
        let running = event("Reunión", at(11, 30), at(12, 30))
        let later = event("Entrenar", at(19), at(20))
        let tomorrow = event("Clase", at(9, dayOffset: 1), at(10, dayOffset: 1))
        let data = snapshot(events: [tomorrow, later, ended, running])

        XCTAssertEqual(WidgetPlanner.agenda(data, now: at(12), calendar: calendar).map(\.title), ["Reunión", "Entrenar"])
        XCTAssertEqual(WidgetPlanner.firstTomorrow(data, now: at(12), calendar: calendar)?.title, "Clase")
    }

    func testAMomentWithoutEndStaysBrieflyAndThenLeaves() {
        let reminder = event("Buscar a mi hermano", at(16, 30), kind: "personal", pointInTime: true)
        let data = snapshot(events: [reminder])

        XCTAssertEqual(WidgetPlanner.agenda(data, now: at(16, 40), calendar: calendar).count, 1)
        XCTAssertTrue(WidgetPlanner.agenda(data, now: at(16, 46), calendar: calendar).isEmpty)
    }

    func testAfterMidnightTheWidgetMovesToTheNextDayOnItsOwn() {
        let today = event("Cena", at(21), at(22))
        let tomorrow = event("Clase", at(9, dayOffset: 1), at(10, dayOffset: 1))
        let data = snapshot(events: [today, tomorrow])
        let pastMidnight = at(0, 5, dayOffset: 1)

        XCTAssertEqual(WidgetPlanner.agenda(data, now: pastMidnight, calendar: calendar).map(\.title), ["Clase"])
        XCTAssertNil(WidgetPlanner.firstTomorrow(data, now: pastMidnight, calendar: calendar))
    }

    func testAnActivityThatCrossesMidnightStaysVisibleUntilItEnds() {
        let party = event("Fiesta", at(22), at(2, dayOffset: 1))
        let data = snapshot(events: [party])

        XCTAssertEqual(WidgetPlanner.agenda(data, now: at(1, dayOffset: 1), calendar: calendar).map(\.title), ["Fiesta"])
        XCTAssertTrue(WidgetPlanner.agenda(data, now: at(2, 1, dayOffset: 1), calendar: calendar).isEmpty)
    }

    // MARK: - Pendientes

    func testTasksFollowTheSameOrderAsLoImportante() {
        let now = at(12)
        let data = snapshot(tasks: [
            task("Para la semana"),
            task("Mañana", due: at(0, dayOffset: 1)),
            task("Al llegar a la casa", today: true),
            task("Prioridad alta", priority: 0),
            task("Hoy sin hora", due: day),
            task("Hoy a las 18", due: day, dueAt: at(18)),
            task("Hoy a las 10", due: day, dueAt: at(10)),
            task("De ayer", due: at(0, dayOffset: -1)),
        ])

        let rows = WidgetPlanner.tasks(data, completions: [], now: now, calendar: calendar)

        XCTAssertEqual(rows.map(\.task.title),
                       ["De ayer", "Hoy a las 10", "Hoy a las 18", "Hoy sin hora", "Prioridad alta", "Al llegar a la casa"])
        XCTAssertEqual(rows.map(\.status), [
            .overdue, .overdueSince(at(10)), .today(at(18)), .today(nil), .important, .chosen,
        ])
        XCTAssertEqual(rows.map(\.isOverdue), [true, true, false, false, false, false])
        // Lo que se dejó para «cuando llegue» es del día en que se pidió: si no se abre Focus, mañana ya no está.
        XCTAssertFalse(WidgetPlanner.tasks(data, completions: [], now: at(9, dayOffset: 1), calendar: calendar).contains { $0.task.title == "Al llegar a la casa" })
    }

    func testATaskAlreadyOnTheAgendaIsNotRepeated() {
        let block = event("Escribir informe", at(15), at(16), kind: "foco")
        let data = snapshot(events: [block], tasks: [task("Escribir informe", due: day, linked: block.id), task("Otra", due: day)])

        XCTAssertEqual(WidgetPlanner.tasks(data, completions: [], now: at(12), calendar: calendar).map(\.task.title), ["Otra"])
        // Cuando el bloque termina, el pendiente vuelve a la lista.
        XCTAssertEqual(WidgetPlanner.tasks(data, completions: [], now: at(17), calendar: calendar).count, 2)
    }

    func testAMarkedTaskStaysCrossedOutBrieflyAndThenDisappears() {
        let item = task("Llamar al banco", due: day)
        let other = task("Comprar pan", due: day)
        let data = snapshot(tasks: [item, other])
        let now = at(12)
        let fresh = [WidgetCompletion(taskID: item.id, owner: "yo", at: now.addingTimeInterval(-2))]
        let old = [WidgetCompletion(taskID: item.id, owner: "yo", at: now.addingTimeInterval(-WidgetBridge.undoWindow))]
        let foreign = [WidgetCompletion(taskID: item.id, owner: "otra cuenta", at: now.addingTimeInterval(-2))]

        let marked = WidgetPlanner.tasks(data, completions: fresh, now: now, calendar: calendar)
        XCTAssertEqual(marked.first { $0.id == item.id }?.done, true)
        XCTAssertEqual(marked.count, 2)

        XCTAssertEqual(WidgetPlanner.tasks(data, completions: old, now: now, calendar: calendar).map(\.task.title), ["Comprar pan"])
        // La marca de otra cuenta no oculta nada de esta.
        let untouched = WidgetPlanner.tasks(data, completions: foreign, now: now, calendar: calendar)
        XCTAssertEqual(untouched.count, 2)
        XCTAssertFalse(untouched.contains { $0.done })
    }

    // MARK: - La cola de pendientes marcados

    func testTheCircleMarksAndASecondTapUnmarks() {
        let id = UUID()
        WidgetBridge.toggleCompletion(taskID: id, owner: "yo", now: at(12), in: defaults)
        XCTAssertEqual(WidgetBridge.loadCompletions(from: defaults), [WidgetCompletion(taskID: id, owner: "yo", at: at(12))])

        WidgetBridge.toggleCompletion(taskID: id, owner: "yo", now: at(12, 1), in: defaults)
        XCTAssertTrue(WidgetBridge.loadCompletions(from: defaults).isEmpty)
        XCTAssertNil(defaults.data(forKey: WidgetBridge.completionsKey))
    }

    func testResolveAppliesOnlyThisAccountsPendingTasks() {
        let pending = UUID(), gone = UUID(), foreign = UUID()
        let now = at(12)
        let queue = [
            WidgetCompletion(taskID: pending, owner: "yo", at: now.addingTimeInterval(-60)),
            WidgetCompletion(taskID: pending, owner: "yo", at: now.addingTimeInterval(-30)),
            WidgetCompletion(taskID: gone, owner: "yo", at: now.addingTimeInterval(-60)),
            WidgetCompletion(taskID: foreign, owner: "otra", at: now.addingTimeInterval(-3_600)),
            WidgetCompletion(taskID: foreign, owner: "otra", at: now.addingTimeInterval(-WidgetBridge.completionLifetime - 1)),
        ]

        let plan = WidgetBridge.resolve(queue, owner: "yo", pendingTaskIDs: [pending], now: now)

        XCTAssertEqual(plan.apply.map(\.taskID), [pending])
        XCTAssertEqual(plan.apply.first?.at, now.addingTimeInterval(-60))
        XCTAssertEqual(plan.keep, [queue[3]])
    }

    func testTheAppCompletesWhatWasMarkedInTheWidget() {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        let mine = FocusTask(title: "Enviar informe", dueDate: Date())
        let untouched = FocusTask(title: "Comprar pan", dueDate: Date())
        XCTAssertTrue(store.addTask(mine))
        XCTAssertTrue(store.addTask(untouched))
        let markedAt = Date().addingTimeInterval(-600)
        WidgetBridge.saveCompletions([
            WidgetCompletion(taskID: mine.id, owner: store.widgetOwner, at: markedAt),
            WidgetCompletion(taskID: UUID(), owner: store.widgetOwner, at: markedAt),
            WidgetCompletion(taskID: untouched.id, owner: "otra cuenta", at: markedAt),
        ], to: defaults)

        XCTAssertEqual(store.applyWidgetCompletions(queue: defaults), 1)

        let done = store.tasks.first { $0.id == mine.id }
        XCTAssertEqual(done?.done, true)
        XCTAssertEqual(done?.doneAt, markedAt)
        XCTAssertEqual(store.tasks.first { $0.id == untouched.id }?.done, false)
        // Solo queda esperando la marca de la otra cuenta.
        XCTAssertEqual(WidgetBridge.loadCompletions(from: defaults).map(\.owner), ["otra cuenta"])
        // Repetirlo no cambia nada.
        XCTAssertEqual(store.applyWidgetCompletions(queue: defaults), 0)
    }

    // MARK: - Cuánto falta

    func testRelativeLabels() {
        let start = at(15)
        func label(_ minutes: Double) -> String {
            WidgetPlanner.relativeLabel(to: start, now: start.addingTimeInterval(-minutes * 60))
        }

        XCTAssertEqual(label(0), "Ahora")
        XCTAssertEqual(label(0.4), "Ahora")
        XCTAssertEqual(label(1), "en 1 min")
        XCTAssertEqual(label(7), "en 7 min")
        XCTAssertEqual(label(9.7), "en 10 min")
        XCTAssertEqual(label(27), "en 25 min")
        XCTAssertEqual(label(28), "en 30 min")
        XCTAssertEqual(label(58), "en 1 h")
        XCTAssertEqual(label(65), "en 1 h")
        XCTAssertEqual(label(70), "en 1 h 15 min")
        XCTAssertEqual(label(100), "en 1 h 45 min")
        XCTAssertEqual(label(175), "en 3 h")
        XCTAssertEqual(label(200), "en 3 h")
        XCTAssertEqual(label(250), "en 4 h")
        XCTAssertEqual(label(-30), "Ahora")
    }

    func testTheLabelNeverChangesBetweenTwoTimelineEntries() {
        let data = snapshot(events: [event("Reunión", at(20), at(21))])
        let now = at(7, 13)
        let dates = WidgetPlanner.entryDates(data, completions: [], now: now, calendar: calendar, limit: 500)

        XCTAssertEqual(dates.first, now)
        for (current, next) in zip(dates, dates.dropFirst()) where current < at(20) {
            let before = next.addingTimeInterval(-1)
            XCTAssertEqual(WidgetPlanner.relativeLabel(to: at(20), now: current),
                           WidgetPlanner.relativeLabel(to: at(20), now: before),
                           "El texto cambió entre \(current) y \(next) sin una entrada propia")
        }
    }

    func testEntriesCoverStartsEndsDeadlinesUndoAndTheNextDay() {
        let meeting = event("Reunión", at(15), at(16))
        let item = task("Enviar informe", due: day, dueAt: at(18))
        let now = at(12)
        let mark = WidgetCompletion(taskID: item.id, owner: "yo", at: now.addingTimeInterval(-3))
        let data = snapshot(events: [meeting], tasks: [item])

        let dates = Set(WidgetPlanner.entryDates(data, completions: [mark], now: now, calendar: calendar, limit: 500))

        XCTAssertTrue(dates.contains(now))
        XCTAssertTrue(dates.contains(at(15)))
        XCTAssertTrue(dates.contains(at(16)))
        XCTAssertTrue(dates.contains(at(18).addingTimeInterval(1)))
        XCTAssertTrue(dates.contains(mark.at.addingTimeInterval(WidgetBridge.undoWindow)))
        XCTAssertTrue(dates.contains(at(0, dayOffset: 1)))
        XCTAssertTrue(dates.contains(at(6, dayOffset: 1)))
        XCTAssertFalse(dates.contains { $0 < now || $0 > at(6, dayOffset: 1) })
    }

    func testEntriesRespectTheLimitAndStayInOrder() {
        let busy = (0..<12).map { event("Bloque \($0)", at(8 + $0), at(8 + $0, 50)) }
        let dates = WidgetPlanner.entryDates(snapshot(events: busy), completions: [], now: at(7), calendar: calendar, limit: 40)

        XCTAssertEqual(dates.count, 40)
        XCTAssertEqual(dates, dates.sorted())
        XCTAssertEqual(dates.first, at(7))
    }

    // MARK: - Lo que la app deja ver

    func testSavingTheSameContentDoesNotAskTheWidgetToReload() {
        defaults.set(Data("[]".utf8), forKey: WidgetBridge.legacySnapshotKey)
        var data = snapshot(events: [event("Reunión", at(15), at(16))])

        XCTAssertTrue(WidgetBridge.save(data, to: defaults))
        XCTAssertNil(defaults.data(forKey: WidgetBridge.legacySnapshotKey))
        data.generatedAt = at(13)
        XCTAssertFalse(WidgetBridge.save(data, to: defaults))
        data.name = "Martín"
        XCTAssertTrue(WidgetBridge.save(data, to: defaults))
        XCTAssertEqual(WidgetBridge.loadSnapshot(from: defaults)?.name, "Martín")
    }

    func testTheFeedCarriesOnlyWhatTheWidgetNeeds() {
        let now = at(12)
        let kept = FocusEvent(title: "Reunión", notes: "privado", startTime: at(15), endTime: at(16), section: .reunion,
                              location: "Oficina")
        var done = FocusEvent(title: "Hecho", startTime: at(17), endTime: at(18))
        done.status = .done
        var cancelled = FocusEvent(title: "Cancelado", startTime: at(17), endTime: at(18))
        cancelled.status = .cancelled
        let yesterday = FocusEvent(title: "Ayer", startTime: at(10, dayOffset: -1), endTime: at(11, dayOffset: -1))
        let farAway = FocusEvent(title: "En diez días", startTime: at(10, dayOffset: 10), endTime: at(11, dayOffset: 10))
        var reminder = FocusEvent(title: "Tomar remedio", startTime: at(20), section: .reminder)
        reminder.isReminder = true
        var fromCalendar = FocusEvent(title: "Dentista", startTime: at(18), endTime: at(19), section: .personal, source: .apple)
        fromCalendar.externalCalendarColorHex = "FF3B30"
        var duplicate = FocusEvent(title: "Reunión", startTime: at(15), endTime: at(16), section: .reunion, source: .apple)
        duplicate.externalCalendarColorHex = "34C759"

        let subtaskParent = FocusTask(title: "Proyecto", dueDate: day), placed = FocusTask(title: "Sacar la ropa", category: .algunDia)
        let tasks = [
            subtaskParent,
            FocusTask(title: "Subtarea", dueDate: day, parentTaskId: subtaskParent.id),
            FocusTask(title: "Ya hecha", done: true, dueDate: day),
            FocusTask(title: "Algún día", category: .algunDia),
            FocusTask(title: "Sin fecha", category: .hoy),
            placed,
            FocusTask(title: "Importante", priority: .alta, category: .algunDia),
            FocusTask(title: "Con hora", dueDate: day, dueTime: at(18, 30, dayOffset: -3)),
            FocusTask(title: "Muy lejos", dueDate: at(0, dayOffset: 20)),
        ]

        let feed = WidgetFeed.snapshot(events: [kept, done, cancelled, yesterday, farAway, reminder],
                                       systemEvents: [fromCalendar, duplicate], tasks: tasks, placed: [placed.id], owner: "yo",
                                       name: "  Martín  ", now: now, calendar: calendar)

        XCTAssertEqual(feed.events.map(\.title), ["Reunión", "Dentista", "Tomar remedio"])
        XCTAssertEqual(feed.events.map(\.kind), ["reunion", "personal", "reminder"])
        XCTAssertEqual(feed.events.map(\.pointInTime), [false, false, true])
        XCTAssertEqual(feed.events.map(\.tint), [nil, "FF3B30", nil])
        XCTAssertEqual(Set(feed.tasks.map(\.title)), ["Proyecto", "Importante", "Con hora", "Sacar la ropa"])
        XCTAssertEqual(feed.tasks.filter(\.today).map(\.title), ["Sacar la ropa"], "Lo que nadie fechó no llega a los widgets")
        // La hora del pendiente siempre cae en su día de vencimiento.
        XCTAssertEqual(feed.tasks.first { $0.title == "Con hora" }?.dueAt, at(18, 30))
        XCTAssertEqual(feed.tasks.first { $0.title == "Importante" }?.priority, 0)
        XCTAssertEqual(feed.name, "Martín")
        XCTAssertEqual(feed.owner, "yo")

        // Ni notas ni lugares viajan al widget.
        let encoded = String(data: try! JSONEncoder().encode(feed), encoding: .utf8)!
        XCTAssertFalse(encoded.contains("privado"))
        XCTAssertFalse(encoded.contains("Oficina"))
    }

    func testWidgetColorsAndIconsCoverEveryKindOfActivity() {
        for section in EventSection.allCases {
            XCTAssertEqual(WidgetPalette.symbol(section.rawValue), section.symbol, "Ícono distinto para \(section.rawValue)")
        }
    }

    func testTheBigClockNeverPadsTheHourAndKeepsItsSuffixApart() {
        let zone = calendar.timeZone
        for id in ["es_CL", "es_MX", "es_US", "es_419", "en_US"] {
            let parts = WidgetFormat.timeParts(at(15, 30), locale: Locale(identifier: id), timeZone: zone)
            XCTAssertEqual(parts.clock, "3:30", id)
            XCTAssertEqual(parts.suffix?.lowercased().filter(\.isLetter), "pm", id)
            XCTAssertEqual(WidgetFormat.clock(at(9, 5), locale: Locale(identifier: id), timeZone: zone), "9:05", id)
        }
        // Con reloj de 24 horas no hay nada que separar.
        let spain = WidgetFormat.timeParts(at(15, 30), locale: Locale(identifier: "es_ES"), timeZone: zone)
        XCTAssertEqual(spain.clock, "15:30")
        XCTAssertNil(spain.suffix)
    }

    func testRowsAreSharedBetweenAgendaAndTasks() {
        XCTAssertTrue(WidgetLayout.split(events: 5, tasks: 0, slots: 3, preferredTasks: 1) == (3, 0))
        XCTAssertTrue(WidgetLayout.split(events: 5, tasks: 4, slots: 3, preferredTasks: 1) == (2, 1))
        XCTAssertTrue(WidgetLayout.split(events: 1, tasks: 4, slots: 3, preferredTasks: 1) == (1, 2))
        XCTAssertTrue(WidgetLayout.split(events: 0, tasks: 4, slots: 3, preferredTasks: 1) == (0, 3))
        XCTAssertTrue(WidgetLayout.split(events: 6, tasks: 6, slots: 7, preferredTasks: 3) == (4, 3))
        XCTAssertTrue(WidgetLayout.split(events: 0, tasks: 0, slots: 7, preferredTasks: 3) == (0, 0))
    }

    // MARK: - Enlaces y saludo

    /// Los tamaños que publica Apple, sin el margen de 16 puntos: del iPhone SE al
    /// Pro Max. Si el contenido no cabe, iOS lo corta arriba y abajo.
    func testEveryWidgetFitsOnEveryIPhone() {
        let sizes: [(phone: String, small: CGFloat, wide: CGFloat, tall: CGFloat)] = [
            ("SE", 148, 321, 324), ("mini", 155, 329, 345), ("393", 158, 338, 354), ("Plus", 169, 360, 379), ("Pro Max", 170, 364, 382),
        ]
        let entry = FocusWidgetEntry.sample()
        func height(_ view: some View, _ size: CGSize) -> CGFloat {
            UIHostingController(rootView: view.frame(width: size.width - 32)).sizeThatFits(in: CGSize(width: size.width - 32, height: size.height - 32)).height
        }
        for size in sizes {
            let small = CGSize(width: size.small, height: size.small), medium = CGSize(width: size.wide, height: size.small)
            let large = CGSize(width: size.wide, height: size.tall)
            XCTAssertLessThanOrEqual(height(FocusTodayWidgetView(entry: entry, family: .systemSmall), small), small.height - 32 + 0.5, "Hoy pequeño, \(size.phone)")
            XCTAssertLessThanOrEqual(height(FocusTasksWidgetView(entry: entry, family: .systemSmall), small), small.height - 32 + 0.5, "Pendientes pequeño, \(size.phone)")
            XCTAssertLessThanOrEqual(height(FocusTodayWidgetView(entry: entry, family: .systemMedium), medium), medium.height - 32 + 0.5, "Hoy mediano, \(size.phone)")
            XCTAssertLessThanOrEqual(height(FocusTasksWidgetView(entry: entry, family: .systemMedium), medium), medium.height - 32 + 0.5, "Pendientes mediano, \(size.phone)")
            XCTAssertLessThanOrEqual(height(FocusTodayWidgetView(entry: entry, family: .systemLarge), large), large.height - 32 + 0.5, "Hoy grande, \(size.phone)")
        }
    }

    func testWidgetLinksRoundTripAndRejectAnythingElse() {
        for link in WidgetBridge.Link.allCases {
            XCTAssertEqual(WidgetBridge.Link(url: link.url), link)
        }
        XCTAssertNil(WidgetBridge.Link(url: URL(string: "https://usefocus.me/widget/today")!))
        XCTAssertNil(WidgetBridge.Link(url: URL(string: "focus://otra/today")!))
        XCTAssertNil(WidgetBridge.Link(url: URL(string: "focus://widget/borrar-todo")!))
    }

    func testGreetingFollowsTheTimeOfDayAndTheName() {
        XCTAssertEqual(PersonalGreeting.text(name: "Martín", at: at(8), calendar: calendar), "Buenos días, Martín")
        XCTAssertEqual(PersonalGreeting.text(name: nil, at: at(12), calendar: calendar), "Buenas tardes")
        XCTAssertEqual(PersonalGreeting.text(name: "  ", at: at(18, 59), calendar: calendar), "Buenas tardes")
        XCTAssertEqual(PersonalGreeting.text(name: "Ana", at: at(19), calendar: calendar), "Buenas noches, Ana")
        XCTAssertEqual(PersonalGreeting.text(name: "Ana", at: at(4, 59), calendar: calendar), "Buenas noches, Ana")
        XCTAssertEqual(PersonalGreeting.text(name: "Ana", at: at(5), calendar: calendar), "Buenos días, Ana")
    }

    func testTheNameComesFromWhatThePersonWroteOrFromTheAccount() {
        // Sin haber dicho nada: el nombre de pila de la cuenta.
        XCTAssertEqual(PersonalGreeting.resolve(preferred: nil, account: "martin nuñez"), "Martin")
        XCTAssertEqual(PersonalGreeting.resolve(preferred: nil, account: "María José Pérez"), "María")
        // Un correo nunca es un nombre.
        XCTAssertNil(PersonalGreeting.resolve(preferred: nil, account: "alguien@example.com"))
        XCTAssertNil(PersonalGreeting.resolve(preferred: nil, account: nil))
        // Lo que la persona escribió se respeta tal cual, sin espacios de más.
        XCTAssertEqual(PersonalGreeting.resolve(preferred: "  María   José ", account: "Otra Persona"), "María José")
        // Vacío es una decisión: que no se use ningún nombre.
        XCTAssertNil(PersonalGreeting.resolve(preferred: "", account: "Martín Núñez"))
        XCTAssertEqual(PersonalGreeting.preferred(String(repeating: "a", count: 80))?.count, 30)
    }

    func testThePreferredNameSurvivesInSettingsAndReachesTheGreeting() {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.accountFullName = "Martín Núñez"
        XCTAssertEqual(store.personName, "Martín")

        XCTAssertTrue(store.updateSettings { $0.preferredName = "Tincho" })
        XCTAssertEqual(store.personName, "Tincho")
        XCTAssertEqual(FocusLocalStore.load(AppSettings.self, forKey: .settings)?.preferredName, "Tincho")

        XCTAssertTrue(store.updateSettings { $0.preferredName = "" })
        XCTAssertNil(store.personName)
    }

    func testSettingsSavedBeforeTheNameExistedStillLoad() throws {
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(AppSettings.defaults)) as? [String: Any])
        legacy.removeValue(forKey: "preferredName")
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONSerialization.data(withJSONObject: legacy))

        XCTAssertNil(decoded.preferredName)
        XCTAssertEqual(decoded.novaPersonality, AppSettings.defaults.novaPersonality)
    }
}
