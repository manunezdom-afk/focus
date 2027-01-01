import XCTest
@testable import Focus

/// Los calendarios que se agregan pegando su enlace: qué se lee, qué queda en la agenda, cuándo avisa y que el enlace no salga del iPhone.
@MainActor
final class LinkedCalendarsTests: XCTestCase {
    private var directory: URL!
    private var vault: [String: Data] = [:]
    private var requests: [URLRequest] = []
    private var status = 200, body = "", headers: [String: String] = [:]
    private var failure: Error?
    private var now = Date()
    private let calendar = Calendar.current
    private let secret = "user_abc123", link = "https://canvas.example.edu/feeds/calendars/user_abc123.ics"

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Enlaces-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        // Un martes cualquiera a las 10.
        now = at(2027, 1, 12, 10)
    }

    override func tearDown() async throws {
        NovaAIConsent.revoke()
        FocusLocalStore.activateAccount(nil)
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// En la hora del iPhone, sin zona: así la prueba da lo mismo en cualquier Mac.
    private func stamp(_ date: Date) -> String {
        let format = DateFormatter()
        (format.locale, format.timeZone, format.dateFormat) = (Locale(identifier: "en_US_POSIX"), calendar.timeZone, "yyyyMMdd'T'HHmmss")
        return format.string(from: date)
    }

    private func page(_ items: [String], name: String = "Calendario de Ana (Canvas)") -> String {
        (["BEGIN:VCALENDAR", "VERSION:2.0", "X-WR-CALNAME:\(name)"] + items + ["END:VCALENDAR"]).joined(separator: "\r\n")
    }

    private func item(_ uid: String, _ title: String, _ start: Date, _ end: Date? = nil, more: [String] = []) -> String {
        (["BEGIN:VEVENT", "UID:\(uid)", "SUMMARY:\(title)", "DTSTART:\(stamp(start))", "DTEND:\(stamp(end ?? start))"] + more + ["END:VEVENT"]).joined(separator: "\r\n")
    }

    /// Una entrega del jueves, un control del viernes y una clase del lunes.
    private var semester: String {
        page([["BEGIN:VEVENT", "UID:event-assignment-1", "SUMMARY:Ensayo 2 [Historia]", "DTSTART;VALUE=DATE;VALUE=DATE:20270114", "URL:https://canvas.example.edu/courses/1/assignments/9", "END:VEVENT"].joined(separator: "\r\n"),
              item("event-assignment-2", "Control 3 [Química]", at(2027, 1, 15, 14)),
              item("event-calendar-event-3", "Ayudantía [Química]", at(2027, 1, 18, 10), at(2027, 1, 18, 11, 30), more: ["LOCATION:Sala B12"])])
    }

    private func make() -> LinkedCalendars {
        let links = LinkedCalendars(
            vault: ConnectorVault(read: { self.vault[$0] }, write: { self.vault[$0] = $1; return true }, delete: { self.vault[$0] = nil }),
            transport: { request in
                try await MainActor.run {
                    self.requests.append(request)
                    if let failure = self.failure { throw failure }
                    return (Data(self.body.utf8), HTTPURLResponse(url: request.url!, statusCode: self.status, httpVersion: nil, headerFields: self.headers)!)
                }
            }, clock: { self.now })
        links.reloadForCurrentAccount()
        return links
    }

    private func makeStore(_ links: LinkedCalendars) -> FocusDataStore {
        let store = FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                                        deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
                                   restoreAccount: false, schedulesNotifications: false)
        store.links = links
        store.refreshSystemEvents()
        return store
    }

    private func address(_ text: String) throws -> CalendarAddress { try XCTUnwrap(CalendarAddress(text), text) }

    // MARK: - La dirección

    func testItReadsTheLinkHoweverItWasPasted() throws {
        XCTAssertEqual(try address("webcal://canvas.example.edu/feeds/calendars/user_abc123.ics").url.absoluteString, link)
        XCTAssertEqual(try address("  «\(link)».  ").url.absoluteString, link)
        XCTAssertEqual(try address("https://canvas.example.edu/feeds/\ncalendars/user_abc123.ics").url.absoluteString, link, "Un correo lo parte en dos renglones")
        XCTAssertEqual(try address("canvas.example.edu/feeds/calendars/user_abc123.ics").kind, .canvas)
        let moodle = try address("https://moodle.example.edu/calendar/export_execute.php?userid=5&authtoken=abc&preset_what=all&preset_time=weeknow")
        XCTAssertEqual(moodle.kind, .moodle)
        XCTAssertTrue(moodle.url.absoluteString.contains("preset_time=recentupcoming"), "Con «Esta semana», lo que viene no llegaría nunca")
        let outlook = try address("https://outlook.office365.com/owa/calendar/abc@example.edu/def/calendar.html")
        XCTAssertEqual(outlook.kind, .outlook)
        XCTAssertTrue(outlook.url.path.hasSuffix("/calendar.ics"))
        XCTAssertEqual(try address("https://calendar.google.com/calendar/ical/ana/private-1/basic.ics").kind, .google)
        XCTAssertTrue(try address("https://calendar.google.com/calendar/u/0/r").isPage)
        for text in ["", "hola", "mi calendario", "canvas", "https://", "file:///etc/hosts"] { XCTAssertNil(CalendarAddress(text), text) }
    }

    func testOnlyACalendarIsTakenFromAMessage() throws {
        let said = "Este es mi calendario: \(link) gracias"
        let found = try XCTUnwrap(CalendarAddress.found(in: said))
        XCTAssertEqual(found.url.absoluteString, link)
        XCTAssertEqual(found.hidden(in: said), "Este es mi calendario: (enlace de canvas.example.edu) gracias")
        XCTAssertNil(CalendarAddress.found(in: "Mira esto https://example.com/nota y dime qué opinas"))
        XCTAssertNil(CalendarAddress.found(in: "Reunión mañana a las 10 en https://meet.google.com/abc-defg-hij"))
        XCTAssertNil(CalendarAddress.found(in: "agrega dentista mañana a las 10"))
    }

    // MARK: - Lo que trae

    func testTestsAndDeliveriesReachTheAgendaWithTheirCourse() async throws {
        body = semester
        let links = make(), added = try await links.add(address(link))
        XCTAssertEqual(added.name, "Canvas")
        XCTAssertEqual(added.count, 3)
        XCTAssertEqual(links.events.map(\.title), ["Entregar Ensayo 2", "Control 3", "Ayudantía"])
        XCTAssertEqual(links.events.map(\.subtitle), ["Historia", "Química", "Química"])
        XCTAssertEqual(links.events.map(\.isDelivery), [true, false, false], "Un control tiene su hora: no se entrega")
        XCTAssertEqual(links.events.first?.startTime, at(2027, 1, 14, 23, 59), "Canvas manda como día entero lo que vence a las 23:59")
        XCTAssertEqual(links.events.last?.endTime, at(2027, 1, 18, 11, 30))
        XCTAssertEqual(links.events.last?.location, "Sala B12")
        XCTAssertTrue(links.events.allSatisfy { $0.section == .estudio && $0.effectiveSource == .ics && $0.outsideName == "Canvas" })
        XCTAssertEqual(Set(links.events.map(\.id)).count, 3)
        // Leerlo de nuevo da los mismos: lo que la persona cambió o borró sigue siendo ese.
        let again = make()
        XCTAssertEqual(again.events, links.events, "Queda en el iPhone")
        XCTAssertEqual(StudyPlan.name(of: links.events[1]), "Control 3 de Química")
    }

    func testMoodleSaysItWithASentence() {
        func read(_ text: String, _ category: String? = nil, _ kind: LinkedCalendar.Kind = .moodle) -> SchoolTitle { SchoolTitle(text, category: category, kind: kind) }
        XCTAssertEqual(read("Vencimiento de Tarea 4", "Física").title, "Tarea 4")
        XCTAssertEqual(read("Vencimiento de Tarea 4", "Física").course, "Física")
        XCTAssertEqual(read("Tarea 4 está en fecha de entrega").toHandIn, "Entregar Tarea 4")
        XCTAssertEqual(read("Entrega del informe").toHandIn, "Entrega del informe", "Si ya lo dice, queda igual")
        XCTAssertEqual(read("Cuestionario 1 cierra").toHandIn, "Cuestionario 1 cierra")
        XCTAssertEqual(read("Reunión [Sala 4]", nil, .google), read("Reunión [Sala 4]", nil, .other), "Fuera de la universidad no se toca")
        XCTAssertEqual(read("Reunión [Sala 4]", nil, .google).title, "Reunión [Sala 4]")
    }

    func testAnotherCalendarIsLikeAnyActivity() async throws {
        body = page([item("a", "Turno de tarde", at(2027, 1, 13, 14), at(2027, 1, 13, 22)), item("b", "Control de gastos", at(2027, 1, 14, 9), at(2027, 1, 14, 10))], name: "Turnos")
        let links = make(), added = try await links.add(address("webcal://turnos.example.com/ana.ics"))
        XCTAssertEqual(added.name, "Turnos", "Se llama como dice el calendario")
        XCTAssertEqual(links.events.map(\.title), ["Turno de tarde", "Control de gastos"])
        XCTAssertTrue(links.events.allSatisfy { $0.reminderOffsets == nil && !$0.isDelivery && $0.section == .personal }, "Avisa como cualquier actividad")
    }

    func testWhatRepeatsEveryWeekComesTwoMonthsAhead() async throws {
        body = page([item("yoga", "Yoga", at(2027, 1, 13, 19), at(2027, 1, 13, 20), more: ["RRULE:FREQ=WEEKLY"]), item("viaje", "Viaje", at(2027, 6, 1, 9), at(2027, 6, 1, 10))])
        let links = make()
        try await links.add(address("https://calendar.google.com/calendar/ical/ana/private-1/basic.ics"))
        let yoga = links.events.filter { $0.title == "Yoga" }
        XCTAssertEqual(yoga.count, 9)
        XCTAssertEqual(yoga.first?.startTime, at(2027, 1, 13, 19))
        XCTAssertTrue(links.events.contains { $0.title == "Viaje" }, "Lo de una sola vez, hasta seis meses")
    }

    // MARK: - Cuándo avisa

    func testADeliveryIsToldTheDayBeforeAndThatDay() {
        func leads(_ due: Date, isTest: Bool = false) -> [Int] { LinkedCalendar.leads(to: due, isTest: isTest) }
        XCTAssertEqual(leads(at(2027, 1, 14, 23, 59)), [29 * 60 + 59, 5 * 60 + 59], "El miércoles y el jueves a las 18:00")
        XCTAssertEqual(leads(at(2027, 1, 14, 14)), [20 * 60, 5 * 60], "Y ese día a las 9:00")
        XCTAssertEqual(leads(at(2027, 1, 14, 9)), [15 * 60], "Temprano, basta con la tarde anterior")
        XCTAssertEqual(leads(at(2027, 1, 14, 14), isTest: true), [20 * 60, 60], "Una prueba, una hora antes")
    }

    func testItCanStayQuiet() async throws {
        body = semester
        let links = make(), id = try await links.add(address(link)).id
        XCTAssertEqual(links.events.map { $0.reminderOffsets ?? [-1] }, [[1799, 359], [1200, 60], [-1]], "La clase avisa como cualquier actividad")
        XCTAssertNotNil(links.events.first?.dueAlertLabel())
        XCTAssertTrue(links.setAlerts(false, for: id))
        XCTAssertTrue(links.events.allSatisfy { $0.reminderOffsets == [] })
        XCTAssertTrue(links.setAlerts(true, for: id))
        XCTAssertEqual(links.events.first?.reminderOffsets, [1799, 359])
        XCTAssertTrue(links.rename(id, to: " Universidad "))
        XCTAssertEqual(links.events.first?.outsideName, "Universidad")
        XCTAssertFalse(links.rename(id, to: "  "))
        XCTAssertEqual(make().calendars.map(\.name), ["Universidad"])
    }

    // MARK: - Agregar, leer de nuevo y quitar

    func testTheLinkStaysOnlyInTheKeychain() async throws {
        body = semester
        let links = make()
        try await links.add(address(link))
        FocusLocalStore.flush()
        XCTAssertEqual(vault.count, 1)
        let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }.filter { !$0.hasDirectoryPath } ?? []
        XCTAssertFalse(files.isEmpty)
        for file in files { XCTAssertFalse(String(decoding: try Data(contentsOf: file), as: UTF8.self).contains(secret), file.lastPathComponent) }
        XCTAssertFalse(UserDefaults.standard.dictionaryRepresentation().description.contains(secret))
    }

    func testEachProblemSaysWhatToDo() async throws {
        let links = make()
        func problem(_ text: String) async -> LinkedCalendars.Problem? {
            do { try await links.add(address(text)); return nil } catch { return error as? LinkedCalendars.Problem }
        }
        body = "<!DOCTYPE html><html><body>Inicia sesión</body></html>"
        var found = await problem("https://calendar.google.com/calendar/u/0/r")
        XCTAssertEqual(found, .notCalendar(.google))
        status = 404
        found = await problem(link)
        XCTAssertEqual(found, .gone)
        status = 503
        found = await problem(link)
        XCTAssertEqual(found, .unavailable)
        (status, failure) = (200, URLError(.notConnectedToInternet))
        found = await problem(link)
        XCTAssertEqual(found, .offline)
        XCTAssertTrue(links.calendars.isEmpty)
        XCTAssertTrue(vault.isEmpty, "Lo que no sirvió no deja su enlace guardado")
        (failure, body) = (nil, semester)
        found = await problem(link)
        XCTAssertNil(found)
        found = await problem("webcal://canvas.example.edu/feeds/calendars/user_abc123.ics")
        XCTAssertEqual(found, .already("Canvas"))
        for index in 2...LinkedCalendars.maximum { found = await problem("https://canvas.example.edu/feeds/calendars/otro\(index).ics"); XCTAssertNil(found) }
        XCTAssertEqual(Set(links.calendars.map(\.name)).count, LinkedCalendars.maximum, "Dos con el mismo nombre no se distinguen")
        XCTAssertEqual(Set(links.calendars.map(\.colorHex)).count, LinkedCalendars.maximum)
        found = await problem("https://canvas.example.edu/feeds/calendars/uno-mas.ics")
        XCTAssertEqual(found, .tooMany)
    }

    func testItReadsAgainWithoutLosingWhatItHad() async throws {
        (body, headers) = (semester, ["ETag": "\"v1\""])
        let links = make(), id = try await links.add(address(link)).id
        links.refresh()
        XCTAssertEqual(requests.count, 1, "Recién leído no se baja otra vez")
        now = now.addingTimeInterval(2 * 3_600)
        (status, body) = (304, "")
        links.refresh()
        await links.read(id).value
        XCTAssertEqual(requests.last?.value(forHTTPHeaderField: "If-None-Match"), "\"v1\"")
        XCTAssertEqual(links.events.count, 3, "No cambió")
        XCTAssertEqual(links.calendars.first?.lastRead, now)

        failure = URLError(.timedOut)
        await links.read(id).value
        XCTAssertEqual(links.problems[id], .unavailable)
        XCTAssertEqual(links.events.count, 3, "Un corte no borra nada")

        (failure, status, now) = (nil, 200, at(2027, 1, 13, 8))
        body = page([item("event-assignment-2", "Control 3 [Química]", at(2027, 1, 19, 14))])
        await links.read(id).value
        XCTAssertNil(requests.last?.value(forHTTPHeaderField: "If-None-Match"), "Un día nuevo se lee entero")
        XCTAssertEqual(links.events.map(\.startTime), [at(2027, 1, 19, 14)], "Lo que movieron allá se mueve aquí")
        XCTAssertNil(links.problems[id])

        status = 410
        await links.read(id).value
        XCTAssertEqual(links.problems[id], .gone)
        links.remove(id)
        XCTAssertTrue(links.calendars.isEmpty && links.events.isEmpty && vault.isEmpty)
        XCTAssertTrue(make().calendars.isEmpty)
    }

    /// Sin cuenta primero, y después con ella: los calendarios se van con la persona.
    func testTheyFollowThePersonIntoTheirAccount() async throws {
        body = semester
        let links = make()
        try await links.add(address(link))
        let guests = links.takeForNewAccount()
        XCTAssertEqual(guests.count, 1)
        XCTAssertTrue(links.calendars.isEmpty && vault.isEmpty)
        FocusLocalStore.activateAccount(UUID())
        links.reloadForCurrentAccount()
        links.receive(guests)
        let id = try XCTUnwrap(links.calendars.first?.id)
        await links.read(id).value
        XCTAssertEqual(links.events.count, 3)
        XCTAssertEqual(vault.keys.filter { $0.contains("account-") }.count, 1)
        // Otra cuenta en el mismo iPhone no los ve.
        FocusLocalStore.activateAccount(UUID())
        links.reloadForCurrentAccount()
        XCTAssertTrue(links.calendars.isEmpty && links.events.isEmpty)
    }

    // MARK: - En la agenda

    /// Con la hora de verdad: la agenda parte hoy.
    private func realStore() async throws -> (FocusDataStore, LinkedCalendars) {
        now = Date()
        body = LinkedCalendars.previewCalendar(now: now, calendar: calendar)
        let links = make(), store = makeStore(links)
        try await links.add(address(link))
        return (store, links)
    }

    func testFocusShowsThemAndAlertsThem() async throws {
        let (store, links) = try await realStore()
        XCTAssertEqual(store.agendaWithSystemEvents.filter { $0.effectiveSource == .ics }.count, 5)
        XCTAssertTrue(store.events.isEmpty, "Siguen siendo de su calendario: a la cuenta no va nada")
        XCTAssertEqual(store.alertingEvents.count, 5, "No están en otra app: los avisa Focus")
        store.updateSettings { $0.remindersEnabled = false }
        XCTAssertTrue(store.alertingEvents.isEmpty)
        links.removeAll()
        store.refreshSystemEvents()
        XCTAssertTrue(store.agendaWithSystemEvents.isEmpty)
    }

    func testADeliveryCanBeDoneAndUndone() async throws {
        let (store, _) = try await realStore()
        let essay = try XCTUnwrap(store.agendaWithSystemEvents.first { $0.title == "Entregar Ensayo 2" })
        let test = try XCTUnwrap(store.agendaWithSystemEvents.first { $0.title == "Control 3" })
        XCTAssertFalse(store.completeEvent(test), "Un control no se marca hecho")
        XCTAssertTrue(store.completeEvent(essay))
        XCTAssertEqual(store.agendaWithSystemEvents.filter { $0.title == "Entregar Ensayo 2" }.map(\.status), [.done])
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        let back = store.agendaWithSystemEvents.filter { $0.title == "Entregar Ensayo 2" }
        XCTAssertEqual(back.map(\.status), [.scheduled])
        XCTAssertEqual(back.first?.effectiveSource, .ics, "Vuelve la de allá, que se sigue poniendo al día")
        XCTAssertTrue(store.events.isEmpty)
    }

    /// El botón de su aviso la marca, como en Hoy. Lo demás que llega con un enlace no lo trae: un control pasa solo.
    func testADeliveryIsDoneFromItsAlert() async throws {
        let (store, _) = try await realStore()
        let name = "marca-\(UUID().uuidString)", marks = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { marks.removePersistentDomain(forName: name) }
        let essay = try XCTUnwrap(store.agendaWithSystemEvents.first { $0.title == "Entregar Ensayo 2" })
        for event in store.agendaWithSystemEvents { XCTAssertEqual(AlertCard.state(event).done != nil, event.isDelivery, event.title) }
        WidgetBridge.mark(id: essay.id, owner: store.widgetOwner, isEvent: true, now: now, in: marks)
        XCTAssertEqual(store.applyWidgetCompletions(now: now, queue: marks), 1)
        XCTAssertEqual(store.agendaWithSystemEvents.filter { $0.title == essay.title }.map(\.status), [.done])
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.agendaWithSystemEvents.filter { $0.title == essay.title }.map(\.effectiveSource), [.ics])
        XCTAssertTrue(store.events.isEmpty)
    }

    /// «Ya entregué el ensayo»: igual que al marcarlo, y «Deshacer» trae de vuelta el de allá.
    func testTellingFocusItIsDone() async throws {
        now = Date()
        body = LinkedCalendars.previewCalendar(now: now, calendar: calendar)
        let links = make()
        try await links.add(address(link))
        let essay = try XCTUnwrap(links.events.first { $0.isDelivery })
        let store = FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                                        deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
                                   restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            NovaService.Result(reply: "", actions: [.completeEvent(id: essay.id.uuidString, done: true)], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
                               shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
        })
        store.links = links
        store.refreshSystemEvents()
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        defer { store.syncCredentials = nil }
        NovaAIConsent.grant()
        store.sendNovaMessage("ya entregué el ensayo de historia")
        for _ in 0..<200 where store.isNovaTyping || store.pendingChange == nil { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(store.agendaWithSystemEvents.filter { $0.title == essay.title }.map(\.status), [.done])
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.agendaWithSystemEvents.filter { $0.title == essay.title }.map(\.effectiveSource), [.ics])
        XCTAssertTrue(store.events.isEmpty)
    }

    func testTheSameInTheIPhonesCalendarIsShownOnce() async throws {
        let (store, links) = try await realStore()
        let test = try XCTUnwrap(links.events.first { $0.title == "Control 3" })
        // En el iPhone se ve con el nombre que le da Canvas.
        let twin = FocusEvent(title: "Control 3 [Química]", startTime: test.startTime, section: .personal, source: .apple, externalEventId: "x")
        let other = FocusEvent(title: "Dentista", startTime: test.startTime, section: .personal, source: .apple, externalEventId: "y")
        store.receiveSystemEventsForTesting([twin, other])
        XCTAssertEqual(store.agendaWithSystemEvents.filter { $0.startTime == test.startTime }.map(\.title).sorted(), ["Control 3", "Dentista"])
    }

    /// Pegado en la conversación: se agrega solo, y ni el historial ni la IA ven el enlace.
    func testPastingItInTheConversationKeepsItSecret() async throws {
        body = LinkedCalendars.previewCalendar(now: Date(), calendar: calendar)
        now = Date()
        var asked = 0
        let links = make()
        let store = FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                                        deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
                                   restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in asked += 1; throw URLError(.cancelled) })
        store.links = links
        store.sendNovaMessage("Este es mi calendario: \(link)")
        for _ in 0..<200 where store.isNovaTyping || links.calendars.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(links.calendars.count, 1)
        XCTAssertEqual(asked, 0, "No pasa por el asistente")
        XCTAssertFalse(store.novaMessages.contains { $0.content.contains(secret) })
        XCTAssertTrue(store.novaMessages.contains { $0.role == .user && $0.content == "Este es mi calendario: (enlace de canvas.example.edu)" })
        let reply = try XCTUnwrap(store.novaMessages.last { $0.role != .user }?.content)
        XCTAssertTrue(reply.hasPrefix("Agregué «Canvas» a tu agenda: trae "), reply)
    }

    // MARK: - Los ratos para prepararse

    func testADeliveryGetsOneSpellAndTheTestItsOwn() async throws {
        body = semester
        let links = make()
        try await links.add(address(link))
        let agenda = links.events
        let due = StudyPlan.due(in: agenda, now: now, days: 7, calendar: calendar)
        XCTAssertEqual(due.map(\.title), ["Entregar Ensayo 2", "Control 3"])
        XCTAssertEqual(StudyPlan.exams(in: agenda, now: now, days: 7, calendar: calendar).map(\.title), ["Control 3"])
        XCTAssertEqual(StudyPlan.title(for: StudyPlan.name(of: due[0])), "Avanzar en Ensayo 2 de Historia")
        XCTAssertEqual(StudyPlan.title(for: StudyPlan.name(of: due[1])), "Estudiar Química")
        func own(_ title: String) -> FocusEvent { FocusEvent(title: title, startTime: at(2027, 1, 13, 18), endTime: at(2027, 1, 13, 19), section: .estudio) }
        XCTAssertEqual(StudyPlan.blocks(for: due[0], in: agenda + [own("Terminar el ensayo 2")], calendar: calendar).count, 1, "Ya tiene su rato")
        XCTAssertTrue(StudyPlan.blocks(for: due[0], in: agenda + [own("Ensayo 20 de coro")], calendar: calendar).isEmpty, "Es otra cosa")
        XCTAssertTrue(StudyPlan.sameStudy(as: "Avanzar en Ensayo 2 de Historia")("Avanzar en ensayo 2 de historia"))
        XCTAssertFalse(StudyPlan.sameStudy(as: "Avanzar en Ensayo 2 de Historia")("Avanzar en Ensayo 3 de Historia"))
    }

    // MARK: - La música de la sesión

    func testMusicLinksSayWhatTheyAre() throws {
        func music(_ text: String) throws -> FocusMusic { try XCTUnwrap(FocusMusic(text), text) }
        let list = try music("Escucha esto: https://open.spotify.com/playlist/37i9dQZF1DX?si=abc123&pt=1.")
        XCTAssertEqual(list.url.absoluteString, "https://open.spotify.com/playlist/37i9dQZF1DX?pt=1", "Sin decir quién lo compartió")
        XCTAssertEqual(list.name, "Lista de Spotify")
        XCTAssertTrue(list.opensAtStart)
        XCTAssertEqual(try music("spotify:album:4aawyAB9").url.absoluteString, "https://open.spotify.com/album/4aawyAB9")
        XCTAssertEqual(try music("https://open.spotify.com/intl-es/album/4aawyAB9").name, "Álbum de Spotify")
        XCTAssertEqual(try music("https://music.apple.com/cl/playlist/para-leer/pl.u-1").name, "Lista de Apple Music")
        XCTAssertEqual(try music("https://music.youtube.com/playlist?list=PL1&si=x").url.absoluteString, "https://music.youtube.com/playlist?list=PL1")
        XCTAssertEqual(try music("https://music.youtube.com/playlist?list=PL1").name, "Lista de YouTube Music")
        XCTAssertEqual(try music("http://youtu.be/abc").service, "YouTube")
        XCTAssertEqual(try music("http://youtu.be/abc").url.scheme, "https")
        for text in ["", "mi lista de música", "https://example.com/playlist/1", "https://open.spotify.com", "https://notspotify.com/playlist/1", link] { XCTAssertNil(FocusMusic(text), text) }
        let saved = try JSONDecoder().decode(FocusMusic.self, from: JSONEncoder().encode(list))
        XCTAssertEqual(saved, list)
        // Los pasos parten por la que tiene en su iPhone.
        XCTAssertEqual(MusicApp.usual { $0 == "youtubemusic" }, .youtube)
        XCTAssertEqual(MusicApp.usual { _ in true }, .spotify)
        XCTAssertEqual(MusicApp.usual { _ in false }, .apple, "La de Apple está en todos")
        for app in MusicApp.allCases {
            XCTAssertNotNil(app.link)
            XCTAssertEqual(app.steps.count, 3)
            XCTAssertTrue(app.steps[0].contains(app.name))
        }
        // Lo guardado antes de esta versión se lee igual.
        XCTAssertNil(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(AppSettings.defaults)).focusMusic)
    }
}
