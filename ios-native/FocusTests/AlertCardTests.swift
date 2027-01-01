import CoreLocation
import UserNotifications
import XCTest
@testable import Focus

/// Los avisos con el color de la persona: qué dicen, qué botón traen y qué dibujo llevan los que muestra el iPhone.
@MainActor
final class AlertCardTests: XCTestCase {
    private let calendar = Calendar.current
    private var day: Date { calendar.date(from: DateComponents(year: 2027, month: 3, day: 10))! }
    private func at(_ hour: Int, _ minute: Int = 0) -> Date { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)! }

    // MARK: El botón

    func testTheButtonSpeaksLikeWhoDidIt() {
        for (title, word) in [
            ("Regar las plantas", "Ya las regué"), ("Pagar la luz", "Ya la pagué"), ("Comprar pan", "Ya compré"), ("Llamar a Ana", "Ya llamé"),
            ("Sacar la basura", "Ya la saqué"), ("Leer el informe", "Ya lo leí"), ("Hacer la cama", "Ya la hice"), ("Ordenar tu pieza", "Ya la ordené"),
            ("Comprarlo", "Ya lo compré"), ("Ducharte", "Ya me duché"), ("Ir al banco", "Ya fui"), ("Vitamina", "Ya la tomé"),
        ] { XCTAssertEqual(DoneWord.of(title), word, title) }
    }

    /// Mejor «Listo» que una frase mal dicha o que no cabe.
    func testWhatCannotBeSaidWellSaysListo() {
        for title in ["Buscar a Leo", "Dentista", "Concierto", "Cortarte el pelo", "Reorganizar las estanterías", "🎁"] {
            XCTAssertEqual(DoneWord.of(title), DoneWord.plain, title)
        }
        XCTAssertTrue(["Regar las plantas", "Coordinar los horarios", "Desempacar las maletas", "Ordenar tus apuntes"].allSatisfy { DoneWord.of($0).count <= DoneWord.longest })
    }

    // MARK: Qué trae la tarjeta

    private func event(_ title: String, end: Date? = nil, reminder: Bool = false) -> FocusEvent {
        var event = FocusEvent(title: title, startTime: at(20), endTime: end, section: .personal)
        event.isReminder = reminder
        return event
    }

    /// Lo que pasa solo cuenta cuánto queda. Lo que hace la persona se marca.
    func testOnlyWhatThePersonDoesHasAButton() {
        XCTAssertNil(AlertCard.state(event("Dentista", end: at(21))).done)
        XCTAssertNil(AlertCard.state(event("Clase de historia", end: at(21))).done)
        XCTAssertEqual(AlertCard.state(event("Regar las plantas", reminder: true)).done, "Ya las regué")
        let due = AlertCard.state(FocusTask(title: "Pagar la luz"), dueAt: at(18))
        XCTAssertEqual(due.done, "Ya la pagué")
        XCTAssertEqual(due.isTask, true)
        XCTAssertNil(due.now.end)
    }

    // MARK: Los que dibuja el iPhone

    private func payload(_ title: String, _ moment: Date, end: Date? = nil, kind: AlertPayload.Kind = .event, section: EventSection = .personal, isReminder: Bool = false) -> AlertPayload {
        AlertPayload(kind: kind, id: UUID(), owner: "qa", title: title, moment: moment, end: end, section: section, isReminder: isReminder)
    }

    /// Con Focus abierto, un aviso del iPhone se ve como la tarjeta: con su botón, si es algo que hace la persona, y hasta qué hora dura.
    func testWithFocusOpenItSaysTheSameAsTheCard() throws {
        let errand = event("Buscar a mi hermano"), lesson = event("Clase de historia", end: at(21)), plants = event("Regar las plantas", reminder: true)
        for event in [errand, lesson, plants] {
            let request = FocusAlerts.eventRequest(for: event, at: event.startTime, owner: "qa", style: .focus, name: nil)
            let shown = try XCTUnwrap(LocalNotificationService.card(for: request.content.userInfo, deliveredAt: event.startTime))
            let card = AlertCard.state(event)
            XCTAssertEqual(shown.state.done, card.done, event.title)
            XCTAssertEqual(shown.state.now.start, card.now.start, event.title)
            XCTAssertEqual(shown.state.now.end, card.now.end, event.title)
        }
        XCTAssertEqual(AlertCard.state(errand).done, "Listo")
        // El que dibuja el iPhone también se puede marcar. Si queda en otra parte, ahí hace más falta cómo llegar.
        func category(_ event: FocusEvent) -> String { FocusAlerts.eventRequest(for: event, at: event.startTime, owner: "qa", style: .focus, name: nil).content.categoryIdentifier }
        XCTAssertEqual([category(errand), category(lesson), category(plants)], [FocusAlerts.reminderCategory, FocusAlerts.eventCategory, FocusAlerts.reminderCategory])
        var far = errand
        far.location = "Clínica del Parque"
        XCTAssertEqual(category(far), FocusAlerts.awayCategory)
        // Lo del calendario del iPhone se marca allá.
        var theirs = errand
        theirs.source = .apple
        XCTAssertNil(AlertCard.state(theirs).done)
    }

    /// El que se repite todos los días lleva los datos del día en que se puso: también la hora en que termina pasa a ser la de hoy.
    func testADailyOneEndsToday() throws {
        var info = payload("Yoga", at(19), end: at(20)).userInfo
        (info[SeriesDay.key], info[SeriesDay.leadKey]) = (UUID().uuidString, 0)
        let later = at(19).addingTimeInterval(5 * 86_400), today = try XCTUnwrap(AlertPayload(userInfo: SeriesDay.current(info, deliveredAt: later)))
        XCTAssertEqual(today.moment, later)
        XCTAssertEqual(today.end, later.addingTimeInterval(3600))
    }

    func testAnAlertCarriesItsDrawingInTheChosenColour() throws {
        let hour = DayActivityText.clock(at(20))
        let before = AlertPicture.look(for: payload("Dentista", at(20)), firingAt: at(19, 50), palette: .rose)
        XCTAssertEqual([before.symbol, before.detail, before.hour, before.palette.rawValue], [ActivityArt.dentist.symbol, "Hoy", hour, "rose"])
        XCTAssertEqual(AlertPicture.look(for: payload("Dentista", at(20)), firingAt: at(20)).detail, "Ahora")
        // De un día para otro se dice el día. «En 10 min» no: se puede leer mucho después.
        XCTAssertEqual(AlertPicture.look(for: payload("Vuelo", at(1).addingTimeInterval(86_400)), firingAt: at(23)).detail, "Mañana")
        XCTAssertEqual(AlertPicture.look(for: payload("Pagar la luz", at(18), kind: .task), firingAt: at(17, 30)).detail, "Vence hoy")
        XCTAssertEqual(AlertPicture.look(for: payload("Pagar la luz", at(18), kind: .task), firingAt: at(18)).detail, "Vence ahora")

        for palette in FocusPalette.allCases {
            var look = before
            look.palette = palette
            XCTAssertEqual(AlertPicture.Look(stored: look.stored), look)
            XCTAssertEqual(AlertPicture.image(look)?.size, AlertPicture.size)
        }
        XCTAssertNil(AlertPicture.Look(stored: "morado\nstar\nHoy\n8"), "Un color que ya no existe no dibuja nada")
    }

    /// Con otro color se vuelven a poner los que esperan; con el mismo, no se toca ninguno.
    func testChangingTheColourRefreshesWhatIsWaiting() throws {
        let content = FocusAlerts.content(for: payload("Dentista", at(20)), firingAt: at(19, 50))
        let stored = try XCTUnwrap(content.userInfo[AlertPicture.key] as? String)
        XCTAssertEqual(AlertPicture.Look(stored: stored)?.symbol, ActivityArt.dentist.symbol)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false)
        let request = UNNotificationRequest(identifier: "a", content: content, trigger: trigger)
        let drawn = AlertPicture.adding(to: request)
        XCTAssertEqual(drawn.content.attachments.count, 1)
        XCTAssertEqual(drawn.content.title, request.content.title)
        XCTAssertEqual(drawn.content.body, request.content.body)
        // Pedirlo dos veces no pone dos dibujos.
        XCTAssertEqual(AlertPicture.adding(to: drawn).content.attachments.count, 1)
        // Un aviso sin dibujo (un mensaje de Focus) queda como está.
        XCTAssertTrue(AlertPicture.adding(to: UNNotificationRequest(identifier: "b", content: UNMutableNotificationContent(), trigger: trigger)).content.attachments.isEmpty)
    }

    /// Primero queda puesto, y después llegan la tarjeta y el dibujo: quien anota algo y cierra Focus enseguida recibe el aviso igual.
    func testAnAlertIsSetBeforeAnythingElse() throws {
        let soon = Date().addingTimeInterval(3 * 3600)
        func request(_ title: String = "Dentista", at date: Date, colour: FocusPalette = .rose) -> UNNotificationRequest {
            let content = FocusAlerts.content(for: payload(title, soon), firingAt: date)
            AlertPicture.mark(content, AlertPicture.look(for: payload(title, soon), firingAt: date, palette: colour))
            return UNNotificationRequest(identifier: "a", content: content, trigger: FocusAlerts.trigger(at: date))
        }
        func missing(_ wanted: UNNotificationRequest, _ pending: [UNNotificationRequest]) -> Bool { !LocalNotificationService.missing([wanted], among: pending).isEmpty }
        func changes(_ wanted: UNNotificationRequest, _ pending: [UNNotificationRequest]) -> Bool { !LocalNotificationService.queueChanges(pending: pending, desired: [wanted]).add.isEmpty }

        let wanted = request(at: soon), bare = AlertPicture.bare(wanted)
        XCTAssertTrue(missing(wanted, []))
        XCTAssertNil(bare.content.userInfo[AlertPicture.key])
        XCTAssertEqual([bare.identifier, bare.content.title, bare.content.body, bare.content.categoryIdentifier],
                       [wanted.identifier, wanted.content.title, wanted.content.body, wanted.content.categoryIdentifier])
        XCTAssertEqual((bare.trigger as? UNCalendarNotificationTrigger)?.dateComponents, (wanted.trigger as? UNCalendarNotificationTrigger)?.dateComponents)
        // Ya avisaría. Falta dibujarlo, también si Focus se cerró antes de alcanzar a hacerlo.
        XCTAssertFalse(missing(wanted, [bare]))
        XCTAssertTrue(changes(wanted, [bare]))
        XCTAssertFalse(missing(wanted, [wanted]))
        XCTAssertFalse(changes(wanted, [wanted]))
        // Otro color puede esperar; otra hora u otro nombre, no.
        XCTAssertFalse(missing(request(at: soon, colour: .sea), [wanted]))
        XCTAssertTrue(changes(request(at: soon, colour: .sea), [wanted]))
        XCTAssertTrue(missing(request(at: soon.addingTimeInterval(600)), [wanted]))
        XCTAssertTrue(missing(request("Ensayo", at: soon), [wanted]))
        // Detrás de su tarjeta ya está puesto; detrás de la de otra hora, no.
        let backup = try XCTUnwrap(AlertCard.backup(of: wanted, for: soon))
        XCTAssertFalse(missing(wanted, [backup]))
        XCTAssertTrue(missing(request(at: soon.addingTimeInterval(600)), [backup]))
        // El que ya pasó no se pone.
        XCTAssertFalse(missing(request(at: Date().addingTimeInterval(-60)), []))
        // El de llegar a un lugar se pone una sola vez, con su dibujo.
        let region = CLCircularRegion(center: .init(latitude: -33, longitude: -71), radius: 150, identifier: "b")
        let place = UNNotificationRequest(identifier: "b", content: wanted.content, trigger: UNLocationNotificationTrigger(region: region, repeats: false))
        XCTAssertTrue(missing(place, [wanted]))
        XCTAssertFalse(missing(place, [AlertPicture.adding(to: place)]))
        XCTAssertFalse(changes(place, [AlertPicture.adding(to: place)]))
        // Lo que se borró se va enseguida; lo que cambió de hora, no: el nuevo lo reemplaza.
        let moved = LocalNotificationService.queueChanges(pending: [wanted, place], desired: [request(at: soon.addingTimeInterval(600))])
        XCTAssertEqual(LocalNotificationService.gone(moved), ["b"])
    }

    /// Lo que se acaba de guardar se pone en ese instante; lo que se movió, se marcó o se borró deja de avisar a su hora de antes.
    func testWhatWasJustSavedIsSetAtOnce() throws {
        let now = Date(), soon = now.addingTimeInterval(2 * 3600)
        func event(_ title: String, _ date: Date) -> FocusEvent { FocusEvent(title: title, startTime: date, reminderOffsets: [0]) }
        func plan(_ events: [FocusEvent], _ tasks: [FocusTask] = []) -> LocalNotificationService.QueuePlan { .init(events: events, tasks: tasks) }
        func changes(_ old: LocalNotificationService.QueuePlan, _ new: LocalNotificationService.QueuePlan) -> (remove: [String], add: [UNNotificationRequest]) {
            LocalNotificationService.justChanged(new, since: old, owner: "ana", now: now)
        }
        let dentist = event("Dentista", soon), rest = event("Ensayo", soon.addingTimeInterval(3600))

        let saved = changes(plan([rest]), plan([rest, dentist]))
        XCTAssertEqual(saved.add.map(\.identifier), [FocusAlerts.eventID(dentist, at: soon)], "Solo lo nuevo")
        XCTAssertTrue(saved.remove.isEmpty)
        XCTAssertEqual((saved.add.first?.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()?.timeIntervalSince(soon) ?? 9, 0, accuracy: 1)
        XCTAssertNil(saved.add.first?.content.userInfo[AlertPicture.key], "El dibujo llega después")
        XCTAssertEqual(saved.add.first?.content.userInfo["owner"] as? String, "ana")

        var moved = dentist
        moved.startTime = soon.addingTimeInterval(1800)
        let later = changes(plan([rest, dentist]), plan([rest, moved]))
        XCTAssertEqual(later.add.map(\.identifier), [FocusAlerts.eventID(moved, at: moved.startTime)])
        XCTAssertEqual(later.remove, [FocusAlerts.eventID(dentist, at: soon)], "A la hora de antes ya no avisa")
        // Otro nombre se cambia en el mismo aviso. Lo que no se oye en el aviso no toca nada.
        var renamed = dentist
        renamed.title = "Control del dentista"
        XCTAssertEqual(changes(plan([dentist]), plan([renamed])).add.map(\.identifier), [FocusAlerts.eventID(dentist, at: soon)])
        XCTAssertTrue(changes(plan([dentist]), plan([renamed])).remove.isEmpty)
        for edit in [{ $0.lastSyncedAt = now }, { $0.featured = true }] as [(inout FocusEvent) -> Void] {
            var other = dentist
            edit(&other)
            XCTAssertTrue(changes(plan([dentist]), plan([other])).add.isEmpty)
            XCTAssertTrue(changes(plan([dentist]), plan([other])).remove.isEmpty)
        }
        var done = dentist
        done.status = .done
        XCTAssertEqual(changes(plan([dentist]), plan([done])).remove, [FocusAlerts.eventID(dentist, at: soon)])
        XCTAssertEqual(changes(plan([dentist, rest]), plan([rest])).remove, [FocusAlerts.eventID(dentist, at: soon)])
        XCTAssertTrue(changes(plan([dentist, rest]), plan([rest])).add.isEmpty)

        // Una tarea con hora, igual.
        var bill = FocusTask(title: "Enviar el informe", dueDate: soon, dueTime: soon)
        XCTAssertEqual(changes(plan([]), plan([], [bill])).add.map(\.identifier), [FocusAlerts.taskID(bill)])
        let open = bill
        bill.done = true
        XCTAssertEqual(changes(plan([], [open]), plan([], [bill])).remove, [FocusAlerts.taskID(bill)])
        // De muchas cosas nuevas, las más próximas: del resto se encarga la cola.
        let many = (1...40).map { event("Yoga", now.addingTimeInterval(Double($0) * 86_400)) }
        XCTAssertEqual(changes(plan([]), plan(many.reversed())).add.map(\.identifier), many.prefix(8).map { FocusAlerts.eventID($0, at: $0.startTime) })
    }

    // MARK: Cuáles llegan como tarjeta

    private func card(_ thing: UUID, _ request: String, at date: Date, start: Date) -> AlertCard {
        AlertCard(request: request, fireDate: date, state: .init(now: .init(id: thing, title: request, start: start, end: nil, kind: "personal", pointInTime: true)), title: request, body: "")
    }

    /// El iPhone deja pocas: van las más próximas, y de cada cosa todos sus avisos o ninguno.
    func testTheNextOnesFit() {
        let now = at(9), one = UUID(), two = UUID(), three = UUID(), four = UUID()
        let cards = [
            card(three, "c-hora", at: at(15), start: at(15)), card(one, "a-antes", at: at(10), start: at(10, 10)), card(two, "b-antes", at: at(12), start: at(12, 10)),
            card(one, "a-hora", at: at(10, 10), start: at(10, 10)), card(three, "c-antes", at: at(14, 50), start: at(15)), card(two, "b-hora", at: at(12, 10), start: at(12, 10)),
            card(four, "d-hora", at: at(18), start: at(18)), card(UUID(), "ya pasó", at: at(8), start: at(8)),
            card(UUID(), "lejos", at: now.addingTimeInterval(72 * 3600), start: now.addingTimeInterval(72 * 3600)),
        ]
        // Con cinco lugares, la tercera no entra entera: el lugar que sobra es para la que sigue.
        XCTAssertEqual(AlertCard.fitting(cards, room: 5, now: now).map(\.request), ["a-antes", "a-hora", "b-antes", "b-hora", "d-hora"])
        XCTAssertEqual(AlertCard.fitting(cards, room: 2, now: now).map(\.request), ["a-antes", "a-hora"])
        XCTAssertTrue(AlertCard.fitting(cards, room: 0, now: now).isEmpty)
        XCTAssertTrue(AlertCard.fitting(cards, room: -1, now: now).isEmpty)
    }

    private func share(_ events: [FocusEvent], tasks: [FocusTask] = [], repeats: [RepeatRule] = [], now: Date) -> LocalNotificationService.Share {
        var plan = LocalNotificationService.QueuePlan(events: events, tasks: tasks)
        plan.repeats = repeats
        return LocalNotificationService.share(plan, events: events, tasks: tasks, bookings: [:], available: 64, now: now)
    }

    private func requests(_ share: LocalNotificationService.Share, _ events: [FocusEvent], _ tasks: [FocusTask] = []) -> [UNNotificationRequest] {
        share.alerts.compactMap { alert in
            switch alert {
            case .event(let id, let date): return events.first { $0.id == id }.map { FocusAlerts.eventRequest(for: $0, at: date, owner: "qa", style: .focus, name: nil) }
            case .task(let due): return tasks.first { $0.id == due.taskID }.map { FocusAlerts.taskRequest(for: $0, alert: due, owner: "qa", style: .focus, name: nil) }
            }
        } + share.repeating.map { FocusAlerts.repeatingRequest($0, owner: "qa", style: .focus, name: nil) }
    }

    /// Una actividad, un recordatorio y una tarea llegan como tarjeta, con lo que diría su aviso. Una alarma no: se detiene desde el suyo.
    func testWhatHasAnHourArrivesAsACard() throws {
        let now = at(9), meeting = FocusEvent(title: "Dentista", startTime: at(11), endTime: at(12), section: .personal)
        var plants = FocusEvent(title: "Regar las plantas", startTime: at(20), endTime: nil, section: .personal)
        plants.isReminder = true
        var alarm = FocusEvent(title: "Despertar", startTime: at(21), endTime: nil, section: .personal)
        alarm.alarm = true
        var light = FocusTask(title: "Pagar la luz")
        (light.dueDate, light.dueTime) = (day, at(18))
        let events = [meeting, plants, alarm], share = share(events, tasks: [light], now: now), queue = requests(share, events, [light])
        let cards = LocalNotificationService.cards(share, among: queue, events: Dictionary(uniqueKeysWithValues: events.map { ($0.id, $0) }), tasks: [light.id: light])
        XCTAssertEqual(Set(cards.map(\.state.now.title)), ["Dentista", "Regar las plantas", "Pagar la luz"])
        let meetingCards = cards.filter { $0.state.now.id == meeting.id }.sorted { $0.fireDate < $1.fireDate }
        XCTAssertEqual(meetingCards.map(\.fireDate), [at(10, 50), at(11)])
        XCTAssertEqual(meetingCards.first?.state.now.end, at(12))
        XCTAssertNil(meetingCards.first?.state.done)
        let due = try XCTUnwrap(cards.first { $0.state.now.id == light.id })
        XCTAssertEqual(due.fireDate, at(17, 30))
        XCTAssertEqual(due.state.now.start, at(18))
        XCTAssertEqual(due.state.done, "Ya la pagué")
        // Lo que leen el reloj y VoiceOver es lo mismo que diría el aviso.
        for card in cards {
            let request = try XCTUnwrap(queue.first { $0.identifier == card.request })
            XCTAssertEqual([card.title, card.body], [request.content.title, request.content.body])
        }
    }

    /// Lo que el iPhone repite solo también llega como tarjeta la próxima vez, con la actividad de ese día.
    func testWhatRepeatsForEverArrivesAsACardToo() throws {
        let now = at(9), first = FocusEvent(title: "Regar las plantas", startTime: at(20), endTime: nil, section: .personal, isReminder: true)
        let rule = RepeatRule(id: UUID(), every: .days(1), model: first, filled: calendar.date(byAdding: .day, value: 10, to: day)!)
        let events = (0...10).compactMap { rule.occurrence(on: calendar.date(byAdding: .day, value: $0, to: day)!) }
        let share = share(events, repeats: [rule], now: now), queue = requests(share, events)
        XCTAssertFalse(share.repeating.isEmpty)
        let cards = LocalNotificationService.cards(share, among: queue, events: Dictionary(uniqueKeysWithValues: events.map { ($0.id, $0) }), tasks: [:])
        XCTAssertEqual(Set(cards.map(\.state.now.id)), [events[0].id])
        XCTAssertEqual(cards.map(\.fireDate).max(), at(20))
        XCTAssertEqual(cards.first?.state.now.start, at(20))

        // El respaldo lo corre un minuto y medio, todos los días, y vuelve a su hora cuando la tarjeta llega.
        let card = try XCTUnwrap(cards.first { $0.fireDate == at(20) }), request = try XCTUnwrap(queue.first { $0.identifier == card.request })
        let backup = try XCTUnwrap(AlertCard.backup(of: request, for: card.fireDate)), moved = try XCTUnwrap(backup.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(backup.identifier, request.identifier)
        XCTAssertTrue(moved.repeats)
        XCTAssertEqual([moved.dateComponents.hour, moved.dateComponents.minute, moved.dateComponents.second], [20, 1, 30])
        // Aunque suene ese, sigue siendo lo de hoy.
        XCTAssertEqual(SeriesDay.current(backup.content.userInfo, deliveredAt: at(20, 1).addingTimeInterval(30))["eventId"] as? String, events[0].id.uuidString)
        let again = try XCTUnwrap(AlertBackup.restored(backup)), usual = try XCTUnwrap(again.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual([usual.dateComponents.hour, usual.dateComponents.minute, usual.dateComponents.second], [20, 0, 0])
        XCTAssertNil(again.content.userInfo[AlertBackup.key])
        XCTAssertEqual(again.content.userInfo as NSDictionary, request.content.userInfo as NSDictionary)
        XCTAssertNil(AlertBackup.restored(request), "El que no respalda a ninguna se deja como está")
    }

    // MARK: Ningún aviso se pierde

    func testTheUsualAlertWaitsBehindTheCard() throws {
        let event = FocusEvent(title: "Dentista", startTime: at(20), endTime: at(21), section: .personal)
        let request = FocusAlerts.eventRequest(for: event, at: at(20), owner: "qa", style: .focus, name: nil)
        let backup = try XCTUnwrap(AlertCard.backup(of: request, for: at(20)))
        XCTAssertEqual(backup.identifier, request.identifier, "Con el mismo nombre reemplaza al de la hora: no suenan los dos")
        XCTAssertEqual([backup.content.title, backup.content.body], [request.content.title, request.content.body])
        XCTAssertEqual(calendar.date(from: try XCTUnwrap(backup.trigger as? UNCalendarNotificationTrigger).dateComponents), at(20).addingTimeInterval(AlertBackup.delay))
        XCTAssertNil(AlertBackup.restored(backup), "El de una sola vez se quita")
        // Antes de su hora no le falta nada; justo después, si la tarjeta no llegó, no se toca; pasado su turno, ya sonó.
        XCTAssertNil(AlertCard.missed(backup, now: at(19, 59)))
        XCTAssertEqual(AlertCard.missed(backup, now: at(20, 1)), at(20))
        XCTAssertNil(AlertCard.missed(backup, now: at(20, 2)))
        XCTAssertNil(AlertCard.missed(request, now: at(20, 1)))
    }

    /// Cerca de la medianoche, un minuto y medio después sería otro día: esa llega como siempre.
    func testARepeatedAlertNeverChangesDay() {
        var late = DateComponents()
        (late.hour, late.minute, late.second, late.weekday) = (23, 59, 0, 2)
        XCTAssertNil(AlertBackup.moved(late, by: AlertBackup.delay))
        (late.hour, late.minute) = (23, 58)
        XCTAssertEqual(AlertBackup.moved(late, by: AlertBackup.delay)?.weekday, 2)
        XCTAssertEqual(AlertBackup.moved(late, by: AlertBackup.delay)?.second, 30)
        XCTAssertNil(AlertBackup.moved(DateComponents(hour: 0, minute: 1), by: -AlertBackup.delay))
    }

    /// iOS no dice cuándo dejó una tarjeta en blanco. Lo sabe la extensión, que es quien las dibuja.
    func testOnlyACardThatWasDrawnCounts() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "dibujadas-\(UUID().uuidString)"))
        XCTAssertFalse(DrawnCards.has("a", build: "141", in: defaults))
        DrawnCards.add("a", build: "141", in: defaults)
        DrawnCards.add("a", build: "141", in: defaults)
        XCTAssertTrue(DrawnCards.has("a", build: "141", in: defaults))
        XCTAssertFalse(DrawnCards.has("b", build: "141", in: defaults))
        XCTAssertFalse(DrawnCards.has("a", build: "142", in: defaults), "Recién actualizada, tiene que dibujarla de nuevo")
        DrawnCards.add("b|respaldo retirado", build: "141", in: defaults)
        XCTAssertFalse(DrawnCards.has("b", build: "141", in: defaults), "Lo que se anota al lado no la da por dibujada")
        for number in 0..<60 { DrawnCards.add("otra \(number)", build: "141", in: defaults) }
        XCTAssertFalse(DrawnCards.has("a", build: "141", in: defaults), "Solo importan las últimas")
        XCTAssertTrue(DrawnCards.has("otra 59", build: "141", in: defaults))
        XCTAssertEqual(defaults.stringArray(forKey: "focus.cards.drawn")?.count, 40)
        XCTAssertFalse(DrawnCards.has("a", build: "141", in: nil))

        // Llegan muchas al mismo segundo, cada una con sus dos anotaciones: ninguna borra a otra.
        for round in 0..<20 {
            DispatchQueue.concurrentPerform(iterations: 40) { DrawnCards.add("\(round)-\($0)", build: "141", in: defaults) }
            XCTAssertEqual((0..<40).filter { !DrawnCards.has("\(round)-\($0)", build: "141", in: defaults) }, [], "Una marca perdida haría avisar dos veces")
        }

        // Aparece mientras la espera, o no aparece nunca.
        let id = "prueba-\(UUID().uuidString)"
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            DrawnCards.add(id)
        }
        let isDrawn = await DrawnCards.waits(for: id, seconds: 20)
        XCTAssertTrue(isDrawn)
        let isLost = await DrawnCards.waits(for: "nunca", seconds: 0.4)
        XCTAssertFalse(isLost)
        let isUseless = await DrawnCards.waits(for: "nunca", seconds: 600) { false }
        XCTAssertFalse(isUseless, "Sin Focus a la vista no hay nada que esperar")
    }

    /// Si la tarjeta quedó en blanco, su aviso llega en el momento, y los que esperaban detrás de otra vuelven a su hora.
    func testABlankCardGivesItsAlertBack() throws {
        let event = FocusEvent(title: "Dentista", startTime: at(20), endTime: at(21), section: .personal)
        let request = FocusAlerts.eventRequest(for: event, at: at(20), owner: "qa", style: .focus, name: nil)
        let backup = try XCTUnwrap(AlertCard.backup(of: request, for: at(20)))
        let now = try XCTUnwrap(AlertCard.atOnce(backup))
        XCTAssertNil(now.trigger, "Sin esperar más")
        XCTAssertEqual(now.identifier, request.identifier, "Reemplaza al que esperaba: no suenan los dos")
        XCTAssertEqual([now.content.title, now.content.body, now.content.categoryIdentifier], [request.content.title, request.content.body, request.content.categoryIdentifier])
        XCTAssertEqual(now.content.userInfo as NSDictionary, request.content.userInfo as NSDictionary, "Con su dibujo y sus botones")
        XCTAssertNil(AlertCard.atOnce(request), "Ese no esperaba detrás de ninguna")

        let usual = try XCTUnwrap(AlertCard.usual(backup, now: at(19)))
        XCTAssertEqual(usual.identifier, request.identifier)
        XCTAssertEqual(calendar.date(from: try XCTUnwrap(usual.trigger as? UNCalendarNotificationTrigger).dateComponents), at(20))
        XCTAssertEqual(usual.content.userInfo as NSDictionary, request.content.userInfo as NSDictionary)
        XCTAssertNil(AlertCard.usual(backup, now: at(20, 1)), "Esa hora ya pasó: está por sonar")
        XCTAssertNil(AlertCard.usual(request, now: at(19)))
    }

    /// El de hoy llega aparte, y el que se repite solo sigue para mañana.
    func testABlankCardOfSomethingDailyKeepsTheOtherDays() throws {
        let model = FocusEvent(title: "Yoga", startTime: at(20), endTime: nil, section: .personal, isReminder: true, reminderOffsets: [0])
        let rule = RepeatRule(id: UUID(), every: .everyDay, model: model, until: nil, filled: day)
        let beat = DateComponents(hour: 20, minute: 0, second: 0)
        let request = FocusAlerts.repeatingRequest(.init(rule: rule, lead: 0, beat: beat, next: at(20)), owner: "qa", style: .focus, name: nil)
        let backup = try XCTUnwrap(AlertCard.backup(of: request, for: at(20)))
        let now = try XCTUnwrap(AlertCard.atOnce(backup))
        XCTAssertNil(now.trigger)
        XCTAssertNotEqual(now.identifier, request.identifier, "Con el mismo nombre se llevaría los demás días")
        XCTAssertTrue(FocusAlerts.isOurs(now.identifier))
        XCTAssertEqual(now.content.userInfo["eventId"] as? String, SeriesDay.id(of: rule.id, on: day).uuidString, "El botón marca el de hoy")
        let usual = try XCTUnwrap(AlertCard.usual(backup, now: at(19))?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertTrue(usual.repeats)
        XCTAssertEqual([usual.dateComponents.hour, usual.dateComponents.minute, usual.dateComponents.second], [20, 0, 0])
    }

    /// Mientras no las dibuje, los avisos llegan como siempre. Otra build, u otro día, empieza de nuevo.
    func testAfterABlankCardTheUsualAlertsComeBack() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "en-blanco-\(UUID().uuidString)"))
        XCTAssertTrue(CardCheck.allows(in: defaults), "Sin motivo para dudar, llegan como tarjeta")
        CardCheck.failed("una", in: defaults)
        XCTAssertFalse(CardCheck.allows(in: defaults))
        CardCheck.passed(in: defaults)
        XCTAssertTrue(CardCheck.allows(in: defaults))
        CardCheck.failed("otra", now: at(8), in: defaults)
        XCTAssertFalse(CardCheck.allows(now: at(23), in: defaults))
        XCTAssertTrue(CardCheck.allows(now: at(8).addingTimeInterval(86_500), in: defaults), "Al otro día se prueba de nuevo")
        defaults.set(["90|Version 26.0": Date().timeIntervalSince1970], forKey: "focus.v2.cardsBlank")
        XCTAssertTrue(CardCheck.allows(in: defaults), "Lo que pasó con otra build no cuenta")
        XCTAssertEqual(CardCheck.blank(in: defaults).map { $0.split(separator: "|").dropLast().last }, ["una", "otra"], "Aunque vuelvan, queda anotado cuáles fueron")
    }

    func testACardIsCountedOnceAndCanBeAnswered() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "tarjetas-\(UUID().uuidString)"))
        let state = AlertCard.state(FocusEvent(title: "Regar las plantas", startTime: at(20), endTime: nil, section: .personal, isReminder: true))
        let alert = DayActivityAttributes.Alert(request: "a", at: at(20), text: "Recuerda que tienes que regar las plantas.")
        XCTAssertTrue(AlertLog.add(state, alert, owner: "qa", card: "1", now: at(20), in: defaults))
        XCTAssertFalse(AlertLog.add(state, alert, owner: "qa", card: "1", now: at(20, 1), in: defaults))
        XCTAssertTrue(AlertLog.knows("1", in: defaults))
        XCTAssertFalse(AlertLog.knows("2", in: defaults))
        XCTAssertTrue(AlertLog.has("a", at: at(20), in: defaults))
        XCTAssertFalse(AlertLog.has("a", at: at(20).addingTimeInterval(86_400), in: defaults), "La de mañana todavía no llega")
        XCTAssertFalse(AlertLog.has("b", at: at(20), in: defaults))
        // «Ya lo hice», escrito un rato después, sabe de qué se habla.
        let heard = LocalNotificationService.latest(AlertLog.heard(in: defaults), owner: "qa", now: at(20, 20))
        XCTAssertEqual(heard?.id, state.now.id.uuidString)
        XCTAssertEqual(heard?.text, alert.text)
        XCTAssertNil(LocalNotificationService.latest(AlertLog.heard(in: defaults), owner: "otra", now: at(20, 20)))
        // El de prueba no es nada de su agenda.
        XCTAssertTrue(AlertLog.add(state, alert, owner: AlertCards.sampleOwner, card: "2", now: at(20), in: defaults))
        XCTAssertEqual(AlertLog.heard(in: defaults).count, 1)
        for number in 0..<40 { AlertLog.add(state, alert, owner: "qa", card: "más \(number)", now: at(21), in: defaults) }
        XCTAssertEqual(AlertLog.all(in: defaults).count, 20)
    }

    // MARK: En la isla y en la pantalla de bloqueo

    /// La isla es un lugar para lo que está corriendo: lo demás la deja libre y espera abajo, con su botón.
    func testOnlyWhatIsCountingStaysInTheIsland() {
        func state(_ start: Date, end: Date? = nil) -> AlertCard.State { .init(now: .init(id: UUID(), title: "x", start: start, end: end, kind: "personal", pointInTime: end == nil)) }
        XCTAssertTrue(AlertCard.keepsCounting(state(at(20)), next: at(20), now: at(19, 50)), "«En 10 min» sigue ahí hasta que llegue la de la hora")
        XCTAssertFalse(AlertCard.keepsCounting(state(at(20)), next: nil, now: at(20)))
        XCTAssertFalse(AlertCard.keepsCounting(state(at(20)), next: nil, now: at(19, 50)))
        XCTAssertTrue(AlertCard.keepsCounting(state(at(20), end: at(21)), next: nil, now: at(20)), "Cuánto queda del dentista")
        XCTAssertFalse(AlertCard.keepsCounting(state(at(20), end: at(21)), next: at(20), now: at(12)), "Ocho horas antes no hay nada que contar")
        XCTAssertTrue(AlertCard.isOver(state(at(20), end: at(21)).now, now: at(21)))
        XCTAssertFalse(AlertCard.isOver(state(at(20)).now, now: at(23)))
        XCTAssertTrue(AlertCard.isOver(state(at(18)).now, now: at(22)))
    }

    /// La que espera en la pantalla de bloqueo se puede leer horas después: no dice «ahora».
    func testWhatWaitsSaysOnlyWhatStaysTrue() {
        var state = AlertCard.state(FocusEvent(title: "Regar las plantas", startTime: at(18), endTime: nil, section: .personal, isReminder: true))
        state.isStill = true
        let hour = DayActivityText.clock(at(18)), late = DayActivityText.clock(at(21))
        XCTAssertEqual(DayActivityText.when(state, .ongoing, at: at(18)), "Hoy, \(hour)")
        var due = AlertCard.state(FocusTask(title: "Pagar la luz"), dueAt: at(18))
        due.isStill = true
        XCTAssertEqual(DayActivityText.when(due, .upcoming, at: at(17, 30)), "Vence hoy, \(hour)")
        // Cuatro horas después ya sería mañana.
        state.now = .init(id: state.now.id, title: state.now.title, start: at(21), end: nil, kind: state.now.kind, pointInTime: true)
        XCTAssertEqual(DayActivityText.when(state, .ongoing, at: at(21)), "A las \(late)")
        // El aviso del día antes dice cuál, y lo sigue diciendo pasada la medianoche.
        let next = calendar.date(byAdding: .day, value: 1, to: at(10))!
        var tomorrow = AlertCard.state(FocusEvent(title: "Dentista", startTime: next, endTime: next.addingTimeInterval(3600), section: .personal))
        tomorrow.isStill = true
        XCTAssertEqual(DayActivityText.when(tomorrow, .upcoming, at: at(10)), "Mañana, \(DayActivityText.clock(next))")
        XCTAssertEqual(DayActivityText.when(tomorrow, .upcoming, at: at(22)), "El jueves, \(DayActivityText.clock(next))")
    }

    /// Lo que la persona eligió en los Ajustes del iPhone manda: la tarjeta se lee con el teléfono bloqueado.
    func testThePhoneSettingsDecideIfACardIsWelcome() {
        XCTAssertTrue(AlertCard.isWelcome(previews: .whenAuthenticated, lockScreen: .enabled), "Como viene el iPhone de fábrica")
        XCTAssertTrue(AlertCard.isWelcome(previews: .always, lockScreen: .notSupported))
        XCTAssertFalse(AlertCard.isWelcome(previews: .never, lockScreen: .enabled), "Nunca dicen de qué son")
        XCTAssertFalse(AlertCard.isWelcome(previews: .always, lockScreen: .disabled), "No los quiere en la pantalla de bloqueo")
    }

    /// «Recuérdame en 5 minutos» trae segundos con decimales, y al guardar la agenda se pierden. Al arrancar de nuevo es la misma.
    func testSavingTheAgendaDoesNotMakeItAnotherCard() throws {
        let exact = at(18).addingTimeInterval(0.64)
        let event = FocusEvent(title: "Regar las plantas", startTime: exact, endTime: exact.addingTimeInterval(1800), section: .personal, isReminder: true)
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        (encoder.dateEncodingStrategy, decoder.dateDecodingStrategy) = (.iso8601, .iso8601)
        let saved = try decoder.decode(FocusEvent.self, from: encoder.encode(event))
        XCTAssertNotEqual(AlertCard.state(event), AlertCard.state(saved), "Los decimales no se guardan")
        XCTAssertTrue(AlertCard.isSame(AlertCard.state(event), AlertCard.state(saved)))
        for change in [{ $0.title = "Regar el limonero" }, { $0.startTime = exact.addingTimeInterval(60) }, { $0.endTime = nil }] as [(inout FocusEvent) -> Void] {
            var other = event
            change(&other)
            XCTAssertFalse(AlertCard.isSame(AlertCard.state(event), AlertCard.state(other)))
        }
        var marked = AlertCard.state(event)
        marked.isMarked = true
        XCTAssertFalse(AlertCard.isSame(AlertCard.state(event), marked))
    }

    /// En una tarjeta angosta no se corta nada: se dice más corto solo si no se pierde nada.
    func testWhatDoesNotFitIsSaidShorterOnlyIfNothingIsLost() {
        XCTAssertEqual(["Ahora · 8:00", "Vence ahora · 6:00"].map(AlertCardDetail.short), ["Ahora", "Vence ahora"])
        XCTAssertEqual(["Hoy, 20:00", "Ahora · hasta las 16:00", "Hoy, 11:00 · llegar a las 10:45"].compactMap(AlertCardDetail.short), [], "Ahí la segunda parte dice algo más")
    }

    /// En un iPhone angosto el nombre pasa a dos renglones parejos antes de que el botón lo corte.
    func testALongNameIsSplitInTwoEvenLines() {
        func halves(_ title: String) -> [String]? { AlertCardDetail.halves(title) }
        XCTAssertEqual(halves("Regar las plantas"), ["Regar las", "plantas"])
        XCTAssertEqual(halves("Llevar los libros a la biblioteca"), ["Llevar los libros", "a la biblioteca"])
        XCTAssertNil(halves("Dentista"))
    }

    /// «Ahora · 9:05»: la mañana y la tarde ya se saben. Con la hora de 24 tampoco cambia nada.
    func testNowDoesNotNeedMorningOrAfternoon() {
        for date in [at(9, 5), at(22, 4)] {
            XCTAssertTrue(DayActivityText.clock(date).hasPrefix(DayActivityText.hands(date)))
            XCTAssertTrue(DayActivityText.hands(date).allSatisfy { $0.isNumber || $0 == ":" })
        }
        let plants = AlertCard.state(FocusEvent(title: "Regar las plantas", startTime: at(18), endTime: nil, section: .personal, isReminder: true))
        XCTAssertEqual(DayActivityText.when(plants, .ongoing, at: at(18)), "Ahora · " + DayActivityText.hands(at(18)))
    }

    /// Hasta una hora antes se cuenta; con más, a la derecha va la hora: un «En 2 h» que nadie vuelve a dibujar dejaría de ser cierto.
    func testWithMoreThanAnHourLeftTheHourIsWhatCounts() {
        let hour = DayActivityText.clock(at(18))
        var dentist = AlertCard.state(FocusEvent(title: "Dentista", startTime: at(18), endTime: at(19), section: .personal))
        XCTAssertNil(DayActivityText.besideHour(dentist, .upcoming, at: at(17)))
        XCTAssertEqual(DayActivityText.detail(dentist, .upcoming, at: at(17)), "Hoy, \(hour)")
        XCTAssertEqual(DayActivityText.besideHour(dentist, .upcoming, at: at(16)), hour)
        XCTAssertEqual(DayActivityText.detail(dentist, .upcoming, at: at(16)), "Hoy")
        // Ya quieta, también cerca de la medianoche.
        dentist.isStill = true
        XCTAssertEqual(DayActivityText.besideHour(dentist, .upcoming, at: at(17, 50)), hour)
        XCTAssertEqual(DayActivityText.detail(dentist, .upcoming, at: at(17, 50)), "Hoy")
        dentist.now = .init(id: dentist.now.id, title: dentist.now.title, start: at(23), end: nil, kind: dentist.now.kind, pointInTime: true)
        XCTAssertEqual(DayActivityText.detail(dentist, .upcoming, at: at(21)), "El miércoles")
        // Con botón a la derecha, la hora se queda en la línea.
        var plants = AlertCard.state(FocusEvent(title: "Regar las plantas", startTime: at(18), endTime: nil, section: .personal, isReminder: true))
        XCTAssertEqual(DayActivityText.besideHour(plants, .upcoming, at: at(10)), hour)
        plants.isStill = true
        XCTAssertEqual(DayActivityText.besideHour(plants, .upcoming, at: at(10)), hour, "Quieta se va antes de que llegue la hora")
        XCTAssertNil(DayActivityText.besideHour(plants, .upcoming, at: at(17)))
        XCTAssertEqual(DayActivityText.detail(plants, .upcoming, at: at(17)), "Hoy, \(hour)")
        let light = AlertCard.state(FocusTask(title: "Pagar la luz"), dueAt: at(18))
        XCTAssertNil(DayActivityText.besideHour(light, .upcoming, at: at(10)))
        XCTAssertEqual(DayActivityText.detail(light, .upcoming, at: at(10)), "Vence hoy, \(hour)")
    }

    func testTouchingACardOpensThatThing() throws {
        for isTask in [true, false] {
            let link = AlertLink(id: UUID(), owner: "focus.v2.cuenta qa@example.com&x=1", isTask: isTask)
            XCTAssertEqual(AlertLink(link.url), link)
        }
        XCTAssertNil(AlertLink(WidgetBridge.Link.today.url))
        XCTAssertNil(AlertLink(try XCTUnwrap(URL(string: "focus://alert/nada?owner=qa"))))
        XCTAssertNil(WidgetBridge.Link(url: AlertLink(id: UUID(), owner: "qa", isTask: false).url))
    }

    /// Lo que queda en otra parte lleva «Ir» desde tres horas antes y hasta que empieza. Tocarlo vuelve a Focus con el pedido del camino.
    func testWhatIsElsewhereOffersTheWay() throws {
        func going(_ place: String?, _ now: Date, _ phase: DayActivityPlan.Phase = .upcoming, marked: Bool = false) -> Bool {
            var event = event("Dentista", end: at(21))
            event.location = place
            var state = AlertCard.state(event)
            state.isMarked = marked ? true : nil
            return DayActivityText.canGo(state, phase, at: now)
        }
        // También «la oficina»: no está en ningún mapa, pero la persona elige una vez dónde queda.
        for place in ["Clínica del Parque", "Av. Principal 123", "la oficina"] { XCTAssertTrue(going(place, at(19, 50)) && going(place, at(17)), place) }
        for place in [nil, "Zoom", "Videollamada"] { XCTAssertFalse(going(place, at(19, 50)), place ?? "—") }
        XCTAssertFalse(going("Clínica del Parque", at(9)))
        XCTAssertFalse(going("Clínica del Parque", at(20, 10), .ongoing))
        XCTAssertFalse(going("Clínica del Parque", at(19, 50), marked: true))
        let link = AlertLink(id: UUID(), owner: "qa", isRoute: true)
        XCTAssertEqual(AlertLink(link.url), link)
        XCTAssertEqual(AlertLink(AlertLink(id: link.id, owner: "qa").url)?.isRoute, false)
        // Con Focus abierto, el aviso ofrece lo mismo.
        var far = event("Dentista", end: at(21))
        far.location = "Clínica del Parque"
        let request = FocusAlerts.eventRequest(for: far, at: at(20), owner: "qa", style: .focus, name: nil)
        XCTAssertEqual(LocalNotificationService.card(for: request.content.userInfo, deliveredAt: at(20))?.state.isAway, true)
    }

    /// Con Focus abierto se ve la misma tarjeta. Una alarma y un aviso por lugar, no: traen lo suyo.
    func testWithFocusOpenTheSameCardShows() throws {
        let info = payload("Dentista", at(20)).userInfo
        let card = try XCTUnwrap(LocalNotificationService.card(for: info, deliveredAt: at(20)))
        XCTAssertEqual(card.state.now.title, "Dentista")
        XCTAssertEqual(card.owner, "qa")
        XCTAssertEqual(LocalNotificationService.card(for: payload("Pagar la luz", at(18), kind: .task).userInfo, deliveredAt: at(18))?.state.done, "Ya la pagué")
        var alarm = payload("Despertar", at(7))
        alarm.isAlarm = true
        XCTAssertNil(LocalNotificationService.card(for: alarm.userInfo, deliveredAt: at(7)))
        var place = payload("Comprar pan", at(7), kind: .task)
        place.arrival = "Llegaste a tu casa"
        XCTAssertNil(LocalNotificationService.card(for: place.userInfo, deliveredAt: at(7)))
        XCTAssertNil(LocalNotificationService.card(for: ["note": UUID().uuidString, "owner": "qa"], deliveredAt: at(7)))
    }

    /// Las que puso una build anterior no traen lo nuevo: se leen igual.
    func testOldCardsStillRead() throws {
        let old = #"{"owner":"qa"}"#, attributes = try JSONDecoder().decode(DayActivityAttributes.self, from: Data(old.utf8))
        XCTAssertNil(attributes.alert)
    }
}
