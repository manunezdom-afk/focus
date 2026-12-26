import XCTest
import UserNotifications
@testable import Focus

@MainActor
final class ProactiveAdviceTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/New_York")!
        return value
    }

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func block(_ day: Int, _ start: Int, _ end: Int) -> FocusEvent {
        FocusEvent(title: "Título privado", startTime: date(day, start), endTime: date(day, end))
    }

    func testOnlyRelevantRootTasksAndSufficientTimeRemainEligible() throws {
        let calendarEntry = block(7, 9, 11)
        let tasks = [
            FocusTask(title: "Caducó", dueDate: date(7), dueTime: date(7, 10)),
            FocusTask(title: "Sin plazo"),
            FocusTask(title: "Otro día", dueDate: date(11)),
            FocusTask(title: "Hija", dueDate: date(7), parentTaskId: UUID()),
            FocusTask(title: "Ya agendada", dueDate: date(7), linkedEventId: calendarEntry.id),
            FocusTask(title: "Completada", done: true, dueDate: date(7)),
            FocusTask(title: "Plazo real privado", dueDate: date(7), dueTime: date(6, 11, 30)),
            FocusTask(title: "Más tarde", dueDate: date(7))
        ]
        let advice = try XCTUnwrap(ProactiveAdvice.plan(events: [calendarEntry], tasks: tasks,
                                                        now: date(7, 8), calendar: calendar).first)
        XCTAssertEqual(advice.taskID, tasks[6].id)
        XCTAssertEqual(advice.fireDate, date(7, 11))
        XCTAssertEqual(advice.expiresAt, date(7, 11, 25))
        XCTAssertEqual(advice.kind, .taskWindow)
        XCTAssertEqual(advice.destination, .tasks)
        XCTAssertEqual(advice.body, "Buen momento para avanzar con «Plazo real privado». Es para hoy.")
    }

    func testTightAgendaGivesDestinationTimeAndExpiresBeforeFirstEvent() throws {
        let events = [block(7, 11, 12), block(7, 10, 11)]
        let advice = try XCTUnwrap(ProactiveAdvice.plan(events: events, tasks: [], now: date(7, 8), calendar: calendar).first)
        XCTAssertEqual(advice.fireDate, date(7, 9, 15))
        XCTAssertEqual(advice.expiresAt, date(7, 10))
        XCTAssertEqual(advice.destination, .today)
        XCTAssertEqual(advice.kind, .tightAgenda)
        XCTAssertEqual(advice.title, "Dos cosas casi seguidas")
        func at(_ hour: Int) -> String { NotificationCopy.atClock(date(7, hour), timeZone: calendar.timeZone) }
        XCTAssertEqual(advice.body, "«Título privado» termina \(at(11)) y «Título privado» empieza \(at(11)). ¿Alcanzas a llegar?")
        let clash = [block(7, 11, 14), FocusEvent(title: "Buscar a mi hermano", startTime: date(7, 13))]
        let crossed = try XCTUnwrap(ProactiveAdvice.plan(events: clash, tasks: [], now: date(7, 8), calendar: calendar).first)
        XCTAssertEqual(crossed.title, "Se te cruzan dos cosas")
        XCTAssertEqual(crossed.body, "«Título privado» termina \(at(14)) y «Buscar a tu hermano» empieza \(at(13)). ¿Mueves una?")
        XCTAssertNil(advice.taskID)
        XCTAssertTrue(ProactiveAdvice.plan(events: events, tasks: [], now: date(7, 10), calendar: calendar).isEmpty)
        var cancelled = events
        cancelled[0].status = .cancelled
        XCTAssertTrue(ProactiveAdvice.plan(events: cancelled, tasks: [], now: date(7, 8), calendar: calendar).isEmpty)
    }

    /// Toda actividad avisa 10 minutos antes: el consejo no llega pegado a ese aviso.
    func testAdviceKeepsItsDistanceFromTheUsualAlerts() {
        let task = FocusTask(title: "Terminar el informe", dueDate: date(7))
        func plan(_ events: [FocusEvent]) -> ProactiveAdvice? {
            ProactiveAdvice.plan(events: events, tasks: [task], now: date(7, 8), calendar: calendar, standard: [10, 0]).first
        }
        XCTAssertEqual(plan([])?.fireDate, date(7, 9))
        XCTAssertEqual(plan([])?.body, "Buen momento para terminar el informe. Es para hoy.")
        let soon = FocusEvent(title: "Dentista", startTime: date(7, 9, 35), endTime: date(7, 10))
        XCTAssertEqual(plan([soon])?.fireDate, date(7, 13))
        let two = [block(7, 11, 12), block(7, 10, 11)]
        XCTAssertEqual(ProactiveAdvice.plan(events: two, tasks: [], now: date(7, 8), calendar: calendar, standard: [10, 0]).first?.fireDate, date(7, 9, 15))
        // Cerca del resumen de la mañana o de un mensaje de Focus, espera al rato siguiente.
        XCTAssertEqual(ProactiveAdvice.plan(events: [], tasks: [task], now: date(7, 8), calendar: calendar,
                                            others: [date(7, 8, 30), date(7, 13, 30)]).first?.fireDate, date(7, 17))
        XCTAssertEqual(ProactiveAdvice.plan(events: [], tasks: [task], now: date(7, 7), calendar: calendar,
                                            others: [date(7, 8)]).first?.fireDate, date(7, 9))
    }

    func testNoAdviceDuringBusyTimeAroundReminderOrInQuietHours() {
        let task = FocusTask(title: "Corta", dueDate: date(7), dueTime: date(7, 10))
        let morning = date(7, 8)
        for interference in [
            FocusEvent(title: "Bloque anterior", startTime: date(6, 22), endTime: date(7, 10)),
            FocusEvent(title: "Evento dentro del hueco", startTime: date(7, 9, 15)),
            FocusEvent(title: "Recordatorio anterior", startTime: date(7, 8, 40), isReminder: true),
            // On March 8 the clock moves forward: 24 hours before 10:00 is March 7 at 09:00.
            FocusEvent(title: "Aviso al día anterior", startTime: date(8, 10), reminderOffsets: [1440])
        ] {
            XCTAssertTrue(ProactiveAdvice.plan(events: [interference], tasks: [task], now: morning, calendar: calendar).isEmpty,
                          interference.title)
        }
        let early = [block(7, 8, 9), block(7, 9, 10)]
        let late = [block(7, 21, 22), block(7, 22, 23)]
        XCTAssertTrue(ProactiveAdvice.plan(events: early, tasks: [], now: date(6, 20), calendar: calendar).isEmpty)
        XCTAssertTrue(ProactiveAdvice.plan(events: late, tasks: [], now: morning, calendar: calendar).isEmpty)
    }

    func testUsesLocalDaysThroughDSTAndStopsAfterTomorrow() {
        let tasks = [7, 8, 9].map { FocusTask(title: "Pendiente", dueDate: date($0)) }
        let plan = ProactiveAdvice.plan(events: [], tasks: tasks, now: date(7, 8), calendar: calendar)
        XCTAssertEqual(plan.map(\.fireDate), [date(7, 9), date(8, 9)])
        XCTAssertEqual(plan.map(\.id), ["focus-advice-2026-03-07", "focus-advice-2026-03-08"])
        XCTAssertEqual(date(8, 9).timeIntervalSince(date(7, 9)), 23 * 3600)
    }

    func testPreferencesSelectBeforeRankingAndReplanningKeepsImminentAdvice() throws {
        let events = [block(7, 10, 11), block(7, 11, 12)]
        let task = FocusTask(title: "Pendiente privado", dueDate: date(7))
        let now = date(7, 8)
        func plan(_ kinds: Set<ProactiveAdvice.Kind>, at instant: Date) -> [ProactiveAdvice] {
            ProactiveAdvice.plan(events: events, tasks: [task], now: instant, calendar: calendar, kinds: kinds)
        }
        let both = plan([.tightAgenda, .taskWindow], at: now)
        XCTAssertEqual(both.count, 1)
        XCTAssertEqual(both.first?.kind, .taskWindow)
        XCTAssertEqual(plan([.tightAgenda], at: now).first?.kind, .tightAgenda)
        XCTAssertEqual(plan([.taskWindow], at: date(7, 9).addingTimeInterval(-2)), both)
        XCTAssertTrue(plan([], at: now).isEmpty)
        var completed = task
        completed.done = true
        XCTAssertTrue(ProactiveAdvice.plan(events: events, tasks: [completed], now: now,
                                           calendar: calendar, kinds: [.taskWindow]).isEmpty)
    }

    func testEmptyUndatedOrPastInputsDoNotGenerateNotifications() {
        let task = FocusTask(title: "Sin fecha", priority: .alta)
        XCTAssertTrue(ProactiveAdvice.plan(events: [block(6, 10, 11)], tasks: [task],
                                           now: date(7, 8), calendar: calendar).isEmpty)
        XCTAssertTrue(ProactiveAdvice.plan(events: [], tasks: [], now: date(7, 8), calendar: calendar).isEmpty)
    }

    func testPreparationNeedsSelectedInterestAndARealMatchingCommitment() throws {
        let sections: [EventSection] = [.estudio, .entrenamiento, .descanso, .personal, .foco]
        var messages = Set<String>()
        for section in sections {
            let event = FocusEvent(title: "Nombre privado", startTime: date(7, 11),
                                   section: section, location: "Lugar privado")
            XCTAssertTrue(ProactiveAdvice.plan(events: [event], tasks: [], now: date(7, 8),
                                                calendar: calendar).isEmpty)
            let advice = try XCTUnwrap(ProactiveAdvice.plan(events: [event], tasks: [], now: date(7, 8),
                                                            calendar: calendar, interest: section).first)
            XCTAssertEqual(advice.kind, .interest)
            XCTAssertEqual(advice.destination, .today)
            XCTAssertEqual(advice.fireDate, date(7, 10, 15))
            XCTAssertEqual(advice.expiresAt, event.startTime)
            XCTAssertEqual(advice.title, "Se acerca «Nombre privado»")
            XCTAssertFalse((advice.title + advice.body).contains("Lugar"))
            messages.insert(advice.body)
        }
        XCTAssertEqual(messages.count, sections.count)
        for section in [EventSection.reunion, .reminder] {
            let event = FocusEvent(title: "Otro", startTime: date(7, 11), section: section)
            XCTAssertTrue(ProactiveAdvice.plan(events: [event], tasks: [], now: date(7, 8), calendar: calendar,
                                                kinds: [.interest], interest: section).isEmpty)
        }
        XCTAssertTrue(ProactiveAdvice.plan(events: [], tasks: [], now: date(7, 8), calendar: calendar,
                                            interest: .estudio).isEmpty)
    }

    func testPreparationHonorsAlarmsAvailabilityAndChoice() {
        let event = FocusEvent(title: "Estudiar", startTime: date(7, 11), section: .estudio)
        func plan(_ events: [FocusEvent], _ kinds: Set<ProactiveAdvice.Kind> = [.interest]) -> [ProactiveAdvice] {
            ProactiveAdvice.plan(events: events, tasks: [], now: date(7, 8), calendar: calendar,
                                 kinds: kinds, interest: .estudio)
        }
        var ownAlarm = event
        ownAlarm.reminderOffsets = [120] // An existing alarm outside the quiet margin still counts.
        var quietHours = event
        quietHours.startTime = date(7, 9)
        var external = event
        external.source = .apple
        var unrelated = event
        unrelated.section = .entrenamiento
        var cancelled = event
        cancelled.status = .cancelled
        var reminder = event
        reminder.isReminder = true
        for excluded in [ownAlarm, quietHours, external, unrelated, cancelled, reminder] {
            XCTAssertTrue(plan([excluded]).isEmpty)
        }
        XCTAssertTrue(plan([event], [.taskWindow, .tightAgenda]).isEmpty)
        let overlapping = FocusEvent(title: "Otro compromiso", startTime: date(7, 10, 50), endTime: date(7, 11))
        let otherAlarm = FocusEvent(title: "Otro aviso", startTime: date(7, 10, 15), isReminder: true)
        XCTAssertTrue(plan([event, overlapping]).isEmpty)
        XCTAssertTrue(plan([event, otherAlarm]).isEmpty)
    }

    func testInterestYieldsToTaskWindowsAndTightAgendaWhenEnabled() {
        let interest = FocusEvent(title: "Clase", startTime: date(7, 10), endTime: date(7, 11), section: .estudio)
        let other = block(7, 11, 12)
        let task = FocusTask(title: "Pendiente", dueDate: date(7))
        func plan(_ kinds: Set<ProactiveAdvice.Kind>) -> [ProactiveAdvice.Kind] {
            ProactiveAdvice.plan(events: [other, interest], tasks: [task], now: date(7, 8), calendar: calendar,
                                 kinds: kinds, interest: .estudio).map(\.kind)
        }
        XCTAssertEqual(plan([.interest]), [.interest])
        XCTAssertEqual(plan([.taskWindow, .interest]), [.taskWindow])
        XCTAssertEqual(plan([.tightAgenda, .interest]), [.tightAgenda])
        XCTAssertEqual(plan([.taskWindow, .tightAgenda, .interest]), [.taskWindow])
    }
}

@MainActor
final class AdviceQueuePolicyTests: XCTestCase {
    func testTappingAdviceOpensTheRightTaskUntilCompletionOrExpiry() {
        let nav = NavigationCoordinator()
        var task = FocusTask(title: "Una tarea de prueba")
        let now = Date()
        let route = LocalNotificationService.AdviceTap(destination: .tasks, taskID: task.id,
                                                      expiresAt: now.addingTimeInterval(60), owner: "test")
        nav.openAdvice(route, tasks: [task], now: now)
        XCTAssertEqual(nav.selectedTab, .tareas)
        XCTAssertEqual(nav.pendingAdviceTaskID, task.id)
        nav.openAdvice(route, tasks: [task], now: route.expiresAt)
        XCTAssertEqual(nav.selectedTab, .miDia)
        XCTAssertNil(nav.pendingAdviceTaskID)
        task.done = true
        nav.openAdvice(route, tasks: [task], now: now)
        XCTAssertEqual(nav.selectedTab, .miDia)
        XCTAssertNil(nav.pendingAdviceTaskID)
        nav.openAdvice(.init(destination: .desk, taskID: nil, expiresAt: route.expiresAt, owner: "test"), tasks: [], now: now)
        XCTAssertEqual(nav.selectedTab, .nova)
        XCTAssertFalse(nav.conversing)
    }

    /// Vienen encendidos: el toque abre lo anunciado también si nadie movió el interruptor.
    func testATappedTipIsAcceptedUnlessAdviceIsOff() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Tip-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        defer { FocusLocalStore.flush(); try? FileManager.default.removeItem(at: directory) }
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        let tap = LocalNotificationService.AdviceTap(destination: .tasks, taskID: UUID(), expiresAt: Date().addingTimeInterval(600),
                                                     owner: FocusLocalStore.scopedStorageKey(for: "advice"))
        XCTAssertNil(store.settings.proactiveAdviceEnabled)
        XCTAssertTrue(store.accepts(tap))
        store.settings.proactiveAdviceEnabled = true
        XCTAssertTrue(store.accepts(tap))
        store.settings.proactiveAdviceEnabled = false
        XCTAssertFalse(store.accepts(tap))
        store.settings.proactiveAdviceEnabled = nil
        XCTAssertFalse(store.accepts(.init(destination: .tasks, taskID: tap.taskID, expiresAt: tap.expiresAt, owner: "otra cuenta")))
    }

    /// Tres clases por semana durante doce semanas llenan los 64 lugares del iPhone:
    /// el consejo de hoy no puede quedar fuera por el aviso de una clase de marzo.
    func testAFullAgendaStillLeavesRoomForTheTip() {
        let now = Date()
        let classes = (1...40).map { day in
            FocusEvent(title: "Clase \(day)", startTime: now.addingTimeInterval(Double(day) * 86_400), section: .estudio)
        }
        let tip = ProactiveAdvice(id: ProactiveAdvice.identifierPrefix + "2026-01-01", fireDate: now.addingTimeInterval(3_600),
                                  expiresAt: now.addingTimeInterval(5_100), title: "Tienes un rato libre", body: "Buen momento para estudiar.",
                                  destination: .tasks, kind: .taskWindow)
        let plan = LocalNotificationService.QueuePlan(events: classes, advice: [tip])
        func share(_ available: Int) -> LocalNotificationService.Share {
            LocalNotificationService.share(plan, events: classes, tasks: [], bookings: [:], available: available, now: now)
        }
        let full = share(64)
        XCTAssertEqual(full.tips, [tip])
        XCTAssertEqual(full.alerts.count, 63, "Los avisos usan todo lo demás")
        XCTAssertEqual(full.alerts.map(\.fireDate), full.alerts.map(\.fireDate).sorted())
        XCTAssertLessThan(full.alerts.last!.fireDate, now.addingTimeInterval(33 * 86_400), "Queda fuera el más lejano, no uno de esta semana")
        XCTAssertTrue(share(0).tips.isEmpty)
        XCTAssertTrue(share(0).alerts.isEmpty)
        XCTAssertEqual(share(1).tips.count + share(1).alerts.count, 1)
    }

    func testAConsumedDayAndExplicitCapacityTakePrecedence() {
        let now = Date()
        let candidate = ProactiveAdvice(id: "one-day", fireDate: now.addingTimeInterval(60), expiresAt: now.addingTimeInterval(600),
                                        title: "Consejo", body: "Revisa Hoy", destination: .today, kind: .tightAgenda)
        XCTAssertTrue(LocalNotificationService.availableAdvice([candidate], bookings: [:], now: now, capacity: 0).isEmpty)
        XCTAssertTrue(LocalNotificationService.availableAdvice([candidate], bookings: ["one-day": now], now: now, capacity: 2).isEmpty)
        XCTAssertEqual(LocalNotificationService.availableAdvice([candidate, candidate], bookings: [:], now: now, capacity: 2), [candidate])
    }

    func testLegacyReminderStaysQueuedWhenOnlyAdviceChanges() {
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 12), repeats: false)
        let eventID = UUID()
        let prefix = LocalNotificationService.identifier(for: eventID)
        let content = UNMutableNotificationContent()
        content.title = "Aviso solicitado"
        content.userInfo = ["eventId": eventID.uuidString]
        let old = UNNotificationRequest(identifier: prefix + "-revision-0", content: content, trigger: trigger)
        let duplicate = UNNotificationRequest(identifier: prefix + "-revision-1", content: content, trigger: trigger)
        let replacement = UNNotificationRequest(identifier: prefix + "-timestamp", content: content, trigger: trigger)
        let next = LocalNotificationService.queueChanges(pending: [old, duplicate], desired: [replacement])
        XCTAssertEqual(next.remove, [duplicate.identifier])
        XCTAssertTrue(next.add.isEmpty)
        content.title = "Aviso editado"
        let edited = UNNotificationRequest(identifier: replacement.identifier, content: content, trigger: trigger)
        let changed = LocalNotificationService.queueChanges(pending: [old], desired: [edited])
        XCTAssertEqual(changed.remove, [old.identifier])
        XCTAssertEqual(changed.add.map(\.identifier), [edited.identifier])
    }

    /// Los consejos vienen encendidos; quien los apagó los sigue teniendo apagados.
    func testAdviceComesOnAndStaysOffForWhoeverTurnedItOff() throws {
        var settings = AppSettings.defaults
        settings.remindersEnabled = false
        let json = try JSONEncoder().encode(settings)
        let copy = try JSONDecoder().decode(AppSettings.self, from: json)
        XCTAssertNil(copy.proactiveAdviceEnabled)
        XCTAssertTrue(copy.proactiveAdviceOn)
        XCTAssertNil(copy.adviceInterest)
        XCTAssertFalse(copy.remindersEnabled)
        settings.proactiveAdviceEnabled = false
        XCTAssertFalse(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).proactiveAdviceOn)
    }

    /// Con Focus abierto, consejos, mensajes y avisos se ven y suenan como con la app cerrada.
    func testEveryAlertShowsWhileFocusIsOpen() {
        for prefix in [ProactiveAdvice.identifierPrefix, DayNote.identifierPrefix, FocusAlerts.eventReminderPrefix, TaskAlert.identifierPrefix, FocusAlerts.snoozePrefix] {
            XCTAssertEqual(LocalNotificationService.presentation(for: prefix + "x"), [.banner, .sound, .list], prefix)
        }
        XCTAssertEqual(LocalNotificationService.presentation(for: MorningSummary.identifierPrefix + "x"), [.banner, .list])
        let tip = ProactiveAdvice(id: ProactiveAdvice.identifierPrefix + "x", fireDate: Date(), expiresAt: Date(), title: "Consejo", body: "Hoy",
                                  destination: .today, kind: .taskWindow)
        let content = LocalNotificationService.adviceRequest(tip, owner: "cuenta").content
        XCTAssertNotNil(content.sound)
        XCTAssertEqual(content.interruptionLevel, .active)
    }

    /// El que llega con Focus abierto no se borra al segundo; los de antes sí se retiran.
    func testAnAlertThatJustArrivedIsNotRemoved() {
        let now = Date(), note = DayNote.identifierPrefix + "a", tip = ProactiveAdvice.identifierPrefix + "b", summary = MorningSummary.identifierPrefix + "c"
        XCTAssertEqual(LocalNotificationService.stale([(note, now.addingTimeInterval(-2)), (tip, now.addingTimeInterval(-600))], now: now), [])
        XCTAssertEqual(LocalNotificationService.stale([(note, now.addingTimeInterval(-3700)), (summary, now.addingTimeInterval(-9000)),
                                                       (FocusAlerts.eventReminderPrefix + "d", now.addingTimeInterval(-9000))], now: now), [note, summary])
    }
}

#if targetEnvironment(simulator)
/// Run after the UI opt-in scenario on the same QA simulator. Uses the real
/// system queue with a synthetic task for tomorrow, then cancels the request.
@MainActor
final class AdviceNotificationCenterTests: XCTestCase {
    /// Focus también ordena sus avisos al abrirse: quien llega segundo deja su lista y
    /// vuelve antes de que esté puesta. Se espera a que la cola quede como se pidió.
    private func queue(until ready: ([UNNotificationRequest]) -> Bool) async throws -> [UNNotificationRequest] {
        var queued: [UNNotificationRequest] = []
        for _ in 0..<60 {
            queued = await UNUserNotificationCenter.current().pendingNotificationRequests()
            if ready(queued) { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        return queued
    }

    /// Solo corre en el simulador: lo que quede en la cola es de otra prueba.
    private func emptyQueue() async throws {
        try await Task.sleep(nanoseconds: 2_000_000_000)
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        _ = try await queue(until: \.isEmpty)
    }

    func testSchedulesRetainsAndCancelsAnActualPendingAdvice() async throws {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        try XCTSkipUnless([.authorized, .provisional, .ephemeral].contains(status),
                          "Run the advice UI permission test on this simulator first.")
        try await emptyQueue()

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AdviceQueue-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        let owner = FocusLocalStore.scopedStorageKey(for: "advice")
        let now = Date()
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: now))
        let task = FocusTask(title: "Tarea sintética de QA", dueDate: tomorrow)
        let tip = try XCTUnwrap(ProactiveAdvice.plan(events: [], tasks: [task], now: now).first)
        let service = LocalNotificationService.shared
        var createdIDs: [String] = []
        defer {
            center.removePendingNotificationRequests(withIdentifiers: createdIDs)
            try? FileManager.default.removeItem(at: directory)
        }
        await service.synchronizeReminders(for: [], advice: [tip])
        var queued = try await queue { $0.contains { $0.identifier == tip.id } }
        createdIDs = queued.filter { $0.content.userInfo["dayID"] as? String == tip.id }.map(\.identifier)
        XCTAssertEqual(createdIDs.count, 1)
        let request = try XCTUnwrap(queued.first(where: { createdIDs.contains($0.identifier) }))
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.nextTriggerDate(), tip.fireDate)
        XCTAssertEqual(request.content.userInfo["owner"] as? String, owner)
        XCTAssertEqual(request.content.userInfo["task"] as? String, task.id.uuidString)
        XCTAssertNotNil(request.content.sound)
        XCTAssertTrue(request.content.body.contains(task.title))

        await service.synchronizeReminders(for: [], advice: [tip])
        queued = await center.pendingNotificationRequests()
        XCTAssertEqual(queued.map(\.identifier), createdIDs)
        await service.synchronizeReminders(for: [], advice: [])
        queued = try await queue(until: \.isEmpty)
        XCTAssertTrue(queued.isEmpty)
    }
    func testSystemDeliversOneTipAndKeepsTheRequestedReminder() async throws {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        try XCTSkipUnless([.authorized, .provisional, .ephemeral].contains(status), "Requires the simulator permission flow.")
        try await emptyQueue()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AdviceDelivery-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        let service = LocalNotificationService.shared
        let now = Date()
        let fire = Date(timeIntervalSince1970: ceil(now.timeIntervalSince1970) + 5)
        let id = ProactiveAdvice.identifierPrefix + UUID().uuidString
        let tip = ProactiveAdvice(id: id, fireDate: fire, expiresAt: fire.addingTimeInterval(300),
                                  title: "Tienes un rato libre", body: "Buen momento para terminar el informe. Es para hoy.", destination: .today, kind: .tightAgenda)
        let event = FocusEvent(title: "Recordatorio de prueba", startTime: now.addingTimeInterval(3600), isReminder: true)
        let eventPrefix = LocalNotificationService.identifier(for: event.id)
        var ownIDs = [id]
        defer {
            center.removePendingNotificationRequests(withIdentifiers: ownIDs)
            center.removeDeliveredNotifications(withIdentifiers: ownIDs)
            try? FileManager.default.removeItem(at: directory)
        }
        await service.synchronizeReminders(for: [event], advice: [tip])
        let queued = try await queue { $0.contains { $0.identifier.hasPrefix(eventPrefix) } }
        let reminder = try XCTUnwrap(queued.first { $0.identifier.hasPrefix(eventPrefix) })
        ownIDs.append(reminder.identifier)
        var observed: UNNotification?
        for _ in 0..<20 {
            observed = await center.deliveredNotifications().first { $0.request.identifier == id }
            if observed != nil { break }
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        XCTAssertEqual(try XCTUnwrap(observed).request.content.interruptionLevel, .active)
        // Al mostrarlo con la app abierta, Focus vuelve a ordenar los suyos: eso va primero.
        try await Task.sleep(nanoseconds: 2_500_000_000)
        let later = ProactiveAdvice(id: id, fireDate: fire.addingTimeInterval(1800), expiresAt: fire.addingTimeInterval(2400),
                                    title: tip.title, body: tip.body, destination: .today, kind: .tightAgenda)
        await service.synchronizeReminders(for: [event], advice: [later])
        _ = try await queue { !$0.isEmpty }
        try await Task.sleep(nanoseconds: 1_000_000_000) // Si un segundo consejo fuera a colarse, ya estaría.
        let after = await center.pendingNotificationRequests()
        XCTAssertEqual(after.map(\.identifier), [reminder.identifier])
        await service.synchronizeReminders(for: [])
    }

}
#endif
