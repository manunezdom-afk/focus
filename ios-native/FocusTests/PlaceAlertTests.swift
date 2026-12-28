import CoreLocation
import UserNotifications
import XCTest
@testable import Focus

/// «Cuando llegue a la casa…»: cómo se nombra el lugar, qué dice el aviso, cuándo se da por dado y cómo se pide.
@MainActor
final class PlaceAlertTests: XCTestCase {
    private var directory: URL!
    private let now = Date()
    private let home = SavedPlace(name: "Casa", latitude: -33.0458, longitude: -71.6197, address: "Avenida Principal 123, Valparaíso")

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Places-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        PlaceFinder.testAccess = .ready
    }

    override func tearDown() async throws {
        PlaceFinder.testAccess = nil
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

    private func id(_ task: FocusTask) -> String { PlannedPlaceAlert.identifierPrefix + task.id.uuidString }

    // MARK: Cómo se dice

    func testHowAPlaceIsNamed() {
        for (said, name) in [("la casa", "Casa"), ("mi pega", "Trabajo"), ("la U", "Universidad"), ("gym", "Gimnasio"), ("el súper", "Supermercado"), ("la oficina.", "Oficina"), ("La Serena", "La Serena"),
                             ("casa de mi mamá", "Casa de mi mamá"), ("Costanera Center", "Costanera Center"), ("el mall", "Mall"), ("", "")] {
            XCTAssertEqual(PlaceName.display(said), name, said)
        }
        for (name, to, from, the) in [("Casa", "a tu casa", "de tu casa", "tu casa"), ("Gimnasio", "al gimnasio", "del gimnasio", "el gimnasio"), ("Farmacia", "a la farmacia", "de la farmacia", "la farmacia"),
                                      ("Casa de mi mamá", "a la casa de tu mamá", "de la casa de tu mamá", "la casa de tu mamá"), ("Costanera Center", "a Costanera Center", "de Costanera Center", "Costanera Center"),
                                      ("Trabajo", "a tu trabajo", "de tu trabajo", "tu trabajo")] {
            XCTAssertEqual([PlaceName.to(name), PlaceName.from(name), PlaceName.the(name)], [to, from, the])
        }
        XCTAssertEqual(Set(["Trabajo", "mi pega", "la oficina"].map(PlaceName.key)).count, 1)
        XCTAssertNotEqual(PlaceName.key("Casa"), PlaceName.key("Casa de mi mamá"))
        XCTAssertTrue(PlaceName.isFoundByName("Farmacia") && !PlaceName.isFoundByName("Casa de mi mamá") && !PlaceName.isFoundByName("Trabajo"))
        XCTAssertEqual(PlaceAlert(taskID: UUID(), place: "Casa").label, "Al llegar a tu casa")
        XCTAssertEqual(PlaceAlert(taskID: UUID(), place: "Trabajo", leaving: true, always: true).label, "Cada vez que salgas de tu trabajo")
    }

    func testWhatTheServerSends() {
        XCTAssertEqual(PlaceAsk("llegar | casa | Sacar la ropa"), PlaceAsk(place: "Casa", title: "Sacar la ropa"))
        XCTAssertEqual(PlaceAsk("siempre salir | trabajo | Marcar la salida"), PlaceAsk(place: "Trabajo", title: "Marcar la salida", leaving: true, always: true))
        XCTAssertEqual(PlaceAsk("llegar | casa de mi mamá | Devolverle el libro")?.label, "Al llegar a la casa de tu mamá")
        for wrong in ["", "llegar", "llegar | casa", "llegar | casa | ", "llegar | | Sacar la ropa", "mañana | casa | Sacar la ropa"] { XCTAssertNil(PlaceAsk(wrong), wrong) }
        XCTAssertTrue(PlaceAsk.isPlace(key: "aviso_lugar") && PlaceAsk.isPlace(key: "Aviso lugar") && !PlaceAsk.isPlace(key: "lugar_ciudad"))
    }

    // MARK: El aviso

    private func planned(_ title: String = "Sacar la ropa", leaving: Bool = false, always: Bool = false, at place: SavedPlace? = nil) -> PlannedPlaceAlert {
        PlannedPlaceAlert(alert: PlaceAlert(taskID: UUID(), place: "Casa", leaving: leaving, always: always, createdAt: now), place: place ?? home, title: title)
    }

    private func request(_ planned: PlannedPlaceAlert) -> UNNotificationRequest {
        FocusAlerts.placeRequest(planned, owner: "guest", style: .focus, name: nil)
    }

    func testWhatItSaysAndWhereItRings() throws {
        let arriving = request(planned())
        XCTAssertEqual([arriving.content.title, arriving.content.body], ["Llegaste a tu casa", "Recuerda que tienes que sacar la ropa."])
        XCTAssertEqual(arriving.content.categoryIdentifier, FocusAlerts.taskCategory, "Se puede marcar «Hecho» desde el aviso")
        let trigger = try XCTUnwrap(arriving.trigger as? UNLocationNotificationTrigger), region = try XCTUnwrap(trigger.region as? CLCircularRegion)
        XCTAssertEqual([region.notifyOnEntry, region.notifyOnExit, trigger.repeats], [true, false, false])
        XCTAssertEqual([region.radius, region.center.latitude, region.center.longitude], [150, home.latitude, home.longitude])

        let leaving = request(planned("Comprar pan", leaving: true, always: true))
        XCTAssertEqual([leaving.content.title, leaving.content.body], ["Saliste de tu casa", "Recuerda que tienes que comprar pan."])
        XCTAssertEqual(leaving.content.categoryIdentifier, FocusAlerts.placeCategory, "Marcar hecha la de cada vez la apagaría para siempre")
        let every = try XCTUnwrap(leaving.trigger as? UNLocationNotificationTrigger)
        XCTAssertEqual([every.region.notifyOnEntry, every.region.notifyOnExit, every.repeats], [false, true, true])
        XCTAssertEqual(request(planned("Llaves")).content.body, "Recuerda: Llaves.")
        XCTAssertTrue(FocusAlerts.isOurs(arriving.identifier))
        XCTAssertFalse(FocusAlerts.categories().first { $0.identifier == FocusAlerts.placeCategory }?.actions.contains { $0.identifier == FocusAlerts.doneAction } ?? true)
    }

    func testPostponedItNoLongerSaysYouJustArrived() throws {
        let plan = planned(), later = try XCTUnwrap(FocusAlerts.snoozedRequest(from: request(plan).content.userInfo, minutes: 60, now: now))
        XCTAssertEqual([later.content.title, later.content.body], ["Te lo recuerdo de nuevo", "Recuerda que tienes que sacar la ropa."])
        var task = FocusTask(id: plan.alert.taskID, title: plan.title)
        XCTAssertTrue(FocusAlerts.snoozeStillValid(later.content.userInfo, owner: "guest", events: [:], tasks: [task.id: task]))
        task.done = true
        XCTAssertFalse(FocusAlerts.snoozeStillValid(later.content.userInfo, owner: "guest", events: [:], tasks: [task.id: task]))
        XCTAssertFalse(FocusAlerts.snoozeStillValid(later.content.userInfo, owner: "otra-cuenta", events: [:], tasks: [:]))
    }

    /// Volver a ponerlo sin que nada cambie haría que el iPhone olvide si ya estaba ahí.
    func testItIsLeftAloneUnlessItChanges() {
        let one = planned()
        XCTAssertTrue(LocalNotificationService.queueChanges(pending: [request(one)], desired: [request(one)]).add.isEmpty)
        var moved = home
        moved.latitude += 0.01
        for other in [PlannedPlaceAlert(alert: one.alert, place: moved, title: one.title), PlannedPlaceAlert(alert: one.alert, place: home, title: "Regar"),
                      PlannedPlaceAlert(alert: PlaceAlert(taskID: one.alert.taskID, place: "Casa", leaving: true, createdAt: now), place: home, title: one.title)] {
            XCTAssertEqual(LocalNotificationService.queueChanges(pending: [request(one)], desired: [request(other)]).add.map(\.identifier), [one.id])
        }
        XCTAssertEqual(LocalNotificationService.queueChanges(pending: [request(one)], desired: []).remove, [one.id])
    }

    // MARK: Una sola vez

    func testItIsGivenOnce() throws {
        var book = PlaceBook()
        let task = FocusTask(title: "Sacar la ropa")
        book.save(home)
        book.set(PlaceAlert(taskID: task.id, place: "Casa", createdAt: now))
        XCTAssertEqual(book.planned(tasks: [task]).map(\.id), [id(task)])
        XCTAssertFalse(try XCTUnwrap(book.alert(of: task.id)).hasFired(waiting: []), "Todavía no lo tiene el iPhone")
        XCTAssertTrue(book.note(before: [], after: [id(task)], now: now))
        XCTAssertNotNil(book.alert(of: task.id)?.queuedAt)
        XCTAssertFalse(book.note(before: [id(task)], after: [id(task)], now: now), "Sigue esperando")
        XCTAssertTrue(book.note(before: [], after: [], now: now.addingTimeInterval(600)), "Ya no está en su lista: avisó")
        XCTAssertEqual(book.alert(of: task.id)?.firedAt, now.addingTimeInterval(600))
        XCTAssertTrue(book.planned(tasks: [task]).isEmpty)
    }

    /// Sin permiso, o con la tarea hecha, lo saca Focus: eso no es haber avisado.
    func testTakingItOutIsNotHavingToldYou() throws {
        var book = PlaceBook()
        let task = FocusTask(title: "Sacar la ropa"), every = FocusTask(title: "Marcar la entrada")
        book.save(home)
        book.set(PlaceAlert(taskID: task.id, place: "Casa", createdAt: now))
        book.set(PlaceAlert(taskID: every.id, place: "Casa", always: true, createdAt: now))
        _ = book.note(before: [], after: [id(task), id(every)], now: now)
        _ = book.note(before: nil, after: [], now: now)
        XCTAssertNil(book.alert(of: task.id)?.firedAt)
        XCTAssertNil(book.alert(of: task.id)?.queuedAt, "Con el permiso de vuelta se pone otra vez")
        _ = book.note(before: [], after: [id(task), id(every)], now: now)
        _ = book.note(before: [id(task), id(every)], after: [id(every)], now: now)
        XCTAssertNil(book.alert(of: task.id)?.firedAt, "Estaba en la lista y la sacó Focus")
        _ = book.note(before: [], after: [], now: now)
        XCTAssertNil(book.alert(of: every.id)?.firedAt, "El de cada vez no se agota")
        // Una copia de seguridad en otro iPhone: ese nunca los tuvo.
        _ = book.note(before: [], after: [id(task)], now: now)
        book.phone = "uno"
        XCTAssertNotNil(book.on("uno").alert(of: task.id)?.queuedAt)
        XCTAssertNil(book.on("otro").alert(of: task.id)?.queuedAt)
        XCTAssertEqual(book.on("otro").phone, "otro")
    }

    func testNoMoreThanTheIPhoneFollows() {
        var book = PlaceBook()
        book.save(home)
        let tasks = (0..<20).map { FocusTask(title: "Cosa \($0)") }
        for (index, task) in tasks.enumerated() { book.set(PlaceAlert(taskID: task.id, place: "Casa", createdAt: now.addingTimeInterval(Double(index)))) }
        XCTAssertEqual(book.planned(tasks: tasks).map(\.title), (5..<20).reversed().map { "Cosa \($0)" }, "Los más nuevos primero")
        var done = tasks
        done[19].done = true
        XCTAssertEqual(book.planned(tasks: done).first?.title, "Cosa 18")
        book.places = []
        XCTAssertTrue(book.planned(tasks: tasks).isEmpty, "Sin saber dónde queda no hay qué vigilar")
    }

    func testMovingAndRenamingAPlace() {
        var book = PlaceBook()
        let task = FocusTask(title: "Marcar la entrada")
        book.save(SavedPlace(name: "Trabajo", latitude: 1, longitude: 1))
        book.set(PlaceAlert(taskID: task.id, place: "Trabajo", createdAt: now))
        let first = book.places[0].id
        book.save(SavedPlace(name: "Oficina", latitude: 2, longitude: 2))
        XCTAssertEqual(book.places.map(\.latitude), [2], "Es el mismo lugar: se mudó")
        XCTAssertEqual(book.places.map(\.id), [first])
        var renamed = book.places[0]
        renamed.name = "Taller de Diego"
        book.save(renamed)
        XCTAssertEqual(book.planned(tasks: [task]).map(\.place.name), ["Taller de Diego"], "Sus avisos lo siguen")
        XCTAssertEqual(book.alerts.map(\.label), ["Al llegar al taller de Diego"])
    }

    // MARK: Con las tareas

    private func add(_ title: String, to store: FocusDataStore, _ draft: PlaceDraft = PlaceDraft(isOn: true, place: "Casa")) throws -> FocusTask {
        let task = FocusTask(title: title)
        XCTAssertTrue(store.addTask(task))
        XCTAssertTrue(store.setPlaceAlert(draft, for: task.id))
        return try XCTUnwrap(store.tasks.first { $0.id == task.id })
    }

    func testItGoesWithItsTask() throws {
        let store = makeStore()
        store.savePlace(home)
        let task = try add("Sacar la ropa", to: store)
        XCTAssertEqual(store.placeNote(task.id)?.text, "Al llegar a tu casa")
        XCTAssertTrue(store.tasksWithoutPlace.isEmpty, "Espera un lugar: no hay que buscarle una hora")
        XCTAssertEqual(store.placeLines(), ["avisos_lugar: Al llegar a tu casa: Sacar la ropa."])
        XCTAssertFalse(store.placeLines().joined().contains("Principal"), "Dónde queda no sale del iPhone")

        store.toggleTaskWithUndo(task.id)
        XCTAssertTrue(store.placeBook.planned(tasks: store.tasks).isEmpty)
        XCTAssertTrue(store.placeLines().isEmpty)
        store.toggleTaskWithUndo(task.id)
        XCTAssertEqual(store.placeBook.planned(tasks: store.tasks).count, 1, "La desmarcó: vuelve a esperar")

        store.deleteTaskWithUndo(task.id)
        XCTAssertTrue(store.placeBook.planned(tasks: store.tasks).isEmpty)
        XCTAssertTrue(store.addTask(task))
        XCTAssertEqual(store.placeBook.planned(tasks: store.tasks).count, 1, "Al recuperarla, su lugar también")
        XCTAssertTrue(store.setPlaceAlert(nil, for: task.id))
        XCTAssertNil(store.placeNote(task.id))
    }

    /// «Cuando llegue a la casa» es hoy, y también lo es el día en que llega. Los demás días espera en Tareas.
    func testItIsInTodayTheDayItIsAskedAndTheDayItHappens() throws {
        let store = makeStore(), calendar = Calendar.current, now = Date()
        let task = try add("Sacar la ropa", to: store), always = try add("Revisar el correo", to: store, PlaceDraft(isOn: true, place: "Casa", always: true))
        XCTAssertEqual(store.placedToday(now: now), [task.id: "Al llegar a tu casa"])
        XCTAssertNil(store.placedToday(now: now)[always.id], "La de cada vez no es de un día")
        let later = try XCTUnwrap(calendar.date(byAdding: .day, value: 3, to: now))
        XCTAssertTrue(store.placedToday(now: later).isEmpty)
        var book = store.placeBook
        let index = try XCTUnwrap(book.alerts.firstIndex { $0.taskID == task.id })
        book.alerts[index].firedAt = later
        XCTAssertTrue(store.savePlaces(book))
        XCTAssertEqual(store.placedToday(now: later), [task.id: "Llegaste a tu casa"], "Justo cuando llega es cuando le sirve")
        XCTAssertTrue(store.placedToday(now: now).isEmpty)
    }

    func testItSaysWhatIsMissing() throws {
        let store = makeStore(), task = try add("Sacar la ropa", to: store)
        XCTAssertEqual(store.placeNote(task.id)?.text, "Al llegar a tu casa · Falta dónde queda")
        store.savePlace(home)
        for (access, text) in [(PlaceAccess.ask, "Falta el permiso de ubicación"), (.denied, "Falta el permiso de ubicación"), (.approximate, "Falta la ubicación exacta")] {
            PlaceFinder.testAccess = access
            XCTAssertEqual(store.placeNote(task.id)?.text, "Al llegar a tu casa · \(text)")
            XCTAssertEqual(store.placeNote(task.id)?.needsHelp, true)
        }
        PlaceFinder.testAccess = .ready
        store.testNotificationsDenied = true
        XCTAssertEqual(store.placeNote(task.id)?.text, "Al llegar a tu casa · Los avisos están apagados")
        store.testNotificationsDenied = false
        XCTAssertEqual(store.placeNote(task.id)?.needsHelp, false)
    }

    func testSavingTheTaskAgainDoesNotStartItOver() throws {
        let store = makeStore()
        store.savePlace(home)
        let task = try add("Sacar la ropa", to: store), before = try XCTUnwrap(store.placeBook.alert(of: task.id))
        XCTAssertTrue(store.setPlaceAlert(PlaceDraft(before), for: task.id, now: now.addingTimeInterval(60)))
        XCTAssertEqual(store.placeBook.alert(of: task.id), before)
        XCTAssertTrue(store.setPlaceAlert(PlaceDraft(isOn: true, place: "la casa", leaving: true), for: task.id, now: now.addingTimeInterval(60)))
        XCTAssertEqual(store.placeNote(task.id)?.text, "Al salir de tu casa")
        XCTAssertEqual(store.placeBook.alerts.count, 1)
    }

    func testRemovingAPlaceAndPuttingItBack() throws {
        let store = makeStore()
        store.savePlace(home)
        let task = try add("Sacar la ropa", to: store), saved = try XCTUnwrap(store.placeBook.places.first)
        XCTAssertEqual(store.removePlace(saved.id), saved)
        XCTAssertEqual(store.placeNote(task.id)?.text, "Al llegar a tu casa · Falta dónde queda")
        XCTAssertTrue(store.savePlace(saved))
        XCTAssertEqual(store.placeNote(task.id)?.needsHelp, false)
    }

    // MARK: De quién son

    func testTheyTravelWithWhoCreatesTheAccount() throws {
        let store = makeStore()
        store.savePlace(home)
        let task = try add("Sacar la ropa", to: store)
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertEqual(store.placeBook.places, [], "Quien entra sin haberlo pedido desde aquí puede ser otra persona")
        XCTAssertTrue(store.placeLines().isEmpty)
        // Trae lo que anotó sin cuenta: la tarea llega con otro identificador y su aviso la sigue.
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        let mine = try XCTUnwrap(store.tasks.first)
        XCTAssertNotEqual(mine.id, task.id)
        XCTAssertEqual(store.placeNote(mine.id)?.text, "Al llegar a tu casa")
        XCTAssertEqual(store.placeBook.places.map(\.address), [home.address])
        XCTAssertTrue(store.setPlaceAlert(nil, for: mine.id))
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        XCTAssertNil(store.placeNote(mine.id), "El que quitó no vuelve al traer lo demás otra vez")
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertEqual(store.placeNote(task.id)?.text, "Al llegar a tu casa", "Lo de antes sigue donde estaba")

        store.holdDraftsForSignIn()
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertEqual(store.placeBook.places.map(\.name), ["Casa"], "Lo pidió desde aquí: no hay que decirle de nuevo dónde vive")
    }

    // MARK: Conversando

    func testAskingForItWhileTalking() async throws {
        PlaceFinder.testAccess = .ask
        var answers = ["llegar | casa | Sacar la ropa", "salir | trabajo | Sacar la ropa", "siempre llegar | casa | Marcar la entrada"], told: [[String]] = []
        let store = makeStore { request in
            told.append(request.userMemories)
            return NovaService.Result(reply: "", actions: [.saveMemory(key: "aviso_lugar", value: answers.removeFirst(), category: "preference")], smartActionsBlocked: false, smartActionsMessage: nil,
                                      confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
        }
        store.syncCredentials = .init(accessToken: "token", userId: UUID())
        NovaAIConsent.grant()
        store.updateSettings { $0.novaMemoryEnabled = false }
        func say(_ text: String) async throws -> String {
            let before = store.novaMessages.count
            store.sendNovaMessage(text)
            for _ in 0..<200 where store.isNovaTyping || store.novaMessages.count < before + 2 { try await Task.sleep(for: .milliseconds(20)) }
            return try XCTUnwrap(store.novaMessages.last).content
        }
        let asked = try await say("cuando llegue a la casa recuérdame sacar la ropa")
        XCTAssertTrue(asked.contains("Anoté «Sacar la ropa». Dime abajo dónde queda tu casa y te aviso al llegar."), asked)
        XCTAssertEqual(store.tasks.map(\.title), ["Sacar la ropa"])
        XCTAssertEqual(store.placeAwaiting?.need, .place("Casa"))
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.allSatisfy { !$0.key.hasPrefix("aviso") }, "No es un recuerdo")

        store.answerPlace(home)
        XCTAssertEqual(store.placeAwaiting?.need, .permission, "Recién ahora se entiende para qué es")
        PlaceFinder.testAccess = .ready
        store.placesMayHaveChanged()
        XCTAssertNil(store.placeAwaiting)
        XCTAssertEqual(store.novaMessages.last?.content, "Listo, te aviso al llegar a tu casa.")

        let changed = try await say("mejor cuando salga del trabajo")
        XCTAssertEqual(store.tasks.count, 1, "Es la misma cosa en otro lugar")
        XCTAssertTrue(changed.contains("Dime abajo dónde queda tu trabajo y te aviso al salir."), changed)
        XCTAssertTrue(told[1].contains("avisos_lugar: Al llegar a tu casa: Sacar la ropa."), "\(told[1])")
        store.declinePlace()
        XCTAssertNil(store.placeAwaiting)
        XCTAssertEqual(store.placeNote(store.tasks[0].id)?.text, "Al salir de tu trabajo · Falta dónde queda")

        let every = try await say("cada vez que llegue a la casa avísame que marque la entrada")
        XCTAssertTrue(every.contains("Te aviso cada vez que llegues a tu casa: «Marcar la entrada»."), every)
        XCTAssertEqual(store.tasks.first { $0.title == "Marcar la entrada" }?.category, .algunDia, "No es de hoy: es de siempre")
    }

    func testWithTheNoticesOffItSaysSo() throws {
        let store = makeStore()
        store.savePlace(home)
        store.testNotificationsDenied = true
        let answer = try XCTUnwrap(store.takePlace(PlaceAsk(place: "Casa", title: "Sacar la ropa")))
        XCTAssertTrue(answer.contains("los avisos de Focus están apagados"), answer)
        XCTAssertNil(store.placeAwaiting, "No hay nada que tocar aquí: se arregla en Ajustes")
    }
}
