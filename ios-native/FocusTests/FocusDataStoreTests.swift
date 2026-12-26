import XCTest
@testable import Focus

@MainActor
final class FocusDataStoreTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("FocusDataTests-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    func testOutboxAcknowledgesOnlyUploadedRevision() throws {
        let id = UUID()
        var outbox = FocusSyncOutbox()
        outbox.enqueue(.event, id: id, operation: .upsert)
        let uploaded = try XCTUnwrap(outbox.mutations.first)
        outbox.enqueue(.event, id: id, operation: .delete)
        outbox.acknowledge(uploaded)
        XCTAssertEqual(outbox.mutations.count, 1)
        XCTAssertEqual(outbox.mutations.first?.operation, .delete)
        let decoded = try JSONDecoder().decode(FocusSyncOutbox.self, from: JSONEncoder().encode(outbox))
        XCTAssertEqual(decoded, outbox)
    }

    func testScopedStorageAndClearCannotReplayQueuedWrites() {
        let accountA = UUID(), accountB = UUID()
        FocusLocalStore.activateAccount(accountA)
        FocusLocalStore.save(["Private A"], forKey: .novaMessages)
        FocusLocalStore.clearAll()
        XCTAssertNil(FocusLocalStore.load([String].self, forKey: .novaMessages))
        FocusLocalStore.save(["Private A"], forKey: .novaMessages)
        FocusLocalStore.activateAccount(accountB)
        XCTAssertNil(FocusLocalStore.load([String].self, forKey: .novaMessages))
        FocusLocalStore.saveSync(["Private B"], forKey: .novaMessages)
        FocusLocalStore.activateAccount(accountA)
        XCTAssertEqual(FocusLocalStore.load([String].self, forKey: .novaMessages), ["Private A"])
        FocusLocalStore.activateAccount(nil)
        XCTAssertNil(FocusLocalStore.load([String].self, forKey: .novaMessages))
    }

    func testOfflineCreationSurvivesRestartAndUploadsOnRetry() async throws {
        let fake = SyncFake()
        fake.offline = true
        let account = UUID()
        let store = makeStore(fake)
        store.applyAuthChange(accessToken: "test-only", userId: account)
        let event = FocusEvent(title: "Offline appointment", startTime: Date().addingTimeInterval(7200))
        store.addEvent(event)
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.pendingSyncCount, 1)
        XCTAssertEqual(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot)?.events.first?.id, event.id)
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertTrue(store.events.isEmpty)

        let restarted = makeStore(fake)
        fake.offline = false
        restarted.applyAuthChange(accessToken: "test-only", userId: account)
        XCTAssertEqual(restarted.events.first?.id, event.id)
        await restarted.fetchRemoteAndMerge()
        XCTAssertEqual(restarted.pendingSyncCount, 0)
        XCTAssertEqual(fake.events.first?.id, event.id)
        restarted.applyAuthChange(accessToken: nil, userId: nil)
    }

    // MARK: - Lo escrito sin enviar

    /// Escribir sin cuenta, tocar crearla y que iOS cierre la app al buscar el código: el texto espera
    /// en la cuenta que se abre, y en ninguna otra.
    func testWhatWasWrittenWithoutAnAccountWaitsInTheNewOneOnly() {
        let fake = SyncFake(), store = makeStore(fake), mine = UUID()
        defer { UserDefaults.standard.removeObject(forKey: FocusDataStore.signInDraftsKey) }
        store.noteText("Comprar pan y leche", in: "capture")
        store.holdDraftsForSignIn()

        let reopened = makeStore(fake)
        XCTAssertEqual(reopened.unsentDraft(in: "capture"), "Comprar pan y leche")
        reopened.applyAuthChange(accessToken: "test-only", userId: mine)
        XCTAssertEqual(reopened.unsentDraft(in: "capture"), "Comprar pan y leche")
        reopened.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertNil(reopened.unsentDraft(in: "capture"), "Ya no es de quien usa el iPhone sin cuenta")
        reopened.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertNil(reopened.unsentDraft(in: "capture"), "Ni de otra cuenta")

        // Pedirlo hace dos horas no cuenta: puede ser otra persona.
        reopened.applyAuthChange(accessToken: nil, userId: nil)
        reopened.noteText("Llamar a Ana", in: "capture")
        reopened.holdDraftsForSignIn(now: Date().addingTimeInterval(-7_200))
        reopened.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertNil(reopened.unsentDraft(in: "capture"))
        reopened.applyAuthChange(accessToken: nil, userId: nil)
    }

    /// Contestó «Que me conozcas mejor» sin cuenta y la acaba de abrir: lo que Focus sabe sigue con ella.
    func testAnswersGoWithTheAccountThePersonJustOpened() throws {
        let store = makeStore(SyncFake()), memory = NovaMemoryStore.shared
        defer { UserDefaults.standard.removeObject(forKey: FocusDataStore.signInDraftsKey); memory.clearAll() }
        memory.reloadForCurrentAccount()
        memory.clearAll()
        try memory.answer(.gustos, options: ["leer"], own: "")
        store.holdDraftsForSignIn()
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertEqual(memory.activeMemories.map(\.value), ["Te gusta leer"])
        XCTAssertEqual(store.aboutMe.answered, 1)
        memory.clearAll()
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertTrue(memory.activeMemories.isEmpty, "No quedan para quien use el iPhone sin cuenta")

        // Quien contestó hace dos horas puede ser otra persona.
        try memory.answer(.gustos, options: ["cocinar"], own: "")
        store.holdDraftsForSignIn(now: Date().addingTimeInterval(-7_200))
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertTrue(memory.activeMemories.isEmpty)
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    /// La sesión se cerró en otro aparato: «Entra otra vez» reemplaza las pantallas y no puede borrar lo escrito.
    func testWhatWasWrittenSurvivesSigningInAgain() {
        let store = makeStore(SyncFake()), mine = UUID()
        store.applyAuthChange(accessToken: "test-only", userId: mine)
        store.noteText("Llamar al banco", in: "nova")
        store.holdDraftsForSignIn()
        store.applyAuthChange(accessToken: "test-again", userId: mine)
        XCTAssertEqual(store.unsentDraft(in: "nova"), "Llamar al banco")
        XCTAssertNil(store.unsentDraft(in: "capture"))
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    /// El código llega por correo: si iOS cierra Focus mientras se busca, al volver hay dónde escribirlo.
    func testTheCodeScreenComesBackForHalfAnHour() {
        let now = Date()
        defer { AuthStore.rememberCode(sentTo: nil) }
        AuthStore.rememberCode(sentTo: "ana@example.com", at: now)
        XCTAssertEqual(AuthStore.emailAwaitingCode(now: now.addingTimeInterval(300)), "ana@example.com")
        XCTAssertNil(AuthStore.emailAwaitingCode(now: now.addingTimeInterval(31 * 60)))
        AuthStore.rememberCode(sentTo: nil)
        XCTAssertNil(AuthStore.emailAwaitingCode(now: now))
    }

    // MARK: - Completar, recuperar y borrar

    /// «Sin aviso» elegido en el build 54 volvía a avisar desde el 55.
    func testNoAlertChosenInAnOlderBuildStaysOff() {
        let store = makeStore(SyncFake()), start = Date().addingTimeInterval(7_200)
        store.addEvent(FocusEvent(title: "Clase", startTime: start, isReminder: false))
        store.addEvent(FocusEvent(title: "Dentista", startTime: start.addingTimeInterval(60)))
        FocusLocalStore.flush()
        let reopened = makeStore(SyncFake())
        XCTAssertEqual(reopened.events.map(\.reminderOffsets), [[], nil])
        XCTAssertEqual(reopened.events.first?.alertLabel, "Sin aviso")
    }

    func testANewHourBringsBackSomethingCompleted() throws {
        let store = makeStore(SyncFake())
        var call = FocusEvent(title: "Llamar a mamá", startTime: Date().addingTimeInterval(-3_600), status: .done, isReminder: true)
        store.addEvent(call)
        call.notes = "Preguntar por el viaje"
        XCTAssertTrue(store.updateEvent(call))
        XCTAssertEqual(store.events.first?.status, .done, "Cambiar una nota no lo revive")
        call.startTime = Date().addingTimeInterval(86_400)
        XCTAssertTrue(store.updateEvent(call))
        XCTAssertEqual(store.events.first?.status, .scheduled, "Ponerle otra hora es querer que avise")
    }

    func testCompletingARepeatedReminderAlsoClosesTheOnesBefore() throws {
        let store = makeStore(SyncFake()), calendar = Calendar.current
        let noon = try XCTUnwrap(calendar.date(bySettingHour: 12, minute: 0, second: 0, of: Date()))
        let pills = [-3, -2, -1, 1].map {
            FocusEvent(title: "Pastilla", startTime: calendar.date(byAdding: .day, value: $0, to: noon)!, isReminder: true)
        }
        let other = FocusEvent(title: "Regar las plantas", startTime: pills[0].startTime, isReminder: true)
        for event in pills + [other] { store.addEvent(event) }
        XCTAssertTrue(store.completeReminder(pills[2]))
        XCTAssertEqual(Set(store.events.filter { $0.status == .done }.map(\.id)), Set(pills.prefix(3).map(\.id)))
    }

    /// Completar también se deshace: vuelven a quedar pendientes ese y los que cerró con él.
    func testACompletedReminderCanGoBack() async throws {
        let fake = SyncFake(), account = UUID(), store = makeStore(fake), calendar = Calendar.current
        store.applyAuthChange(accessToken: "test-only", userId: account)
        let noon = try XCTUnwrap(calendar.date(bySettingHour: 12, minute: 0, second: 0, of: Date()))
        let pills = [-2, -1].map { FocusEvent(title: "Pastilla", startTime: calendar.date(byAdding: .day, value: $0, to: noon)!, isReminder: true) }
        for pill in pills { store.addEvent(pill) }
        XCTAssertTrue(store.completeReminder(pills[1]))
        let receipt = try XCTUnwrap(store.pendingChange)
        XCTAssertEqual(receipt.text, "Completaste «Pastilla»")
        XCTAssertTrue(store.undoChange(receipt))
        XCTAssertEqual(store.events.map(\.status), [.scheduled, .scheduled])
        XCTAssertFalse(store.canUndo)
        XCTAssertFalse(store.undoChange(receipt), "Una sola vez")
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.events.map(\.status), [.scheduled, .scheduled], "La nube también lo sabe")
        XCTAssertEqual(store.pendingSyncCount, 0)
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    func testACompletedTaskCanGoBackAndOnlyTheLastChangeIsOffered() throws {
        let store = makeStore(SyncFake())
        let bread = FocusTask(title: "Comprar pan"), call = FocusTask(title: "Llamar"), event = FocusEvent(title: "Dentista", startTime: Date().addingTimeInterval(7_200))
        store.addTask(bread); store.addTask(call); store.addEvent(event)
        XCTAssertTrue(store.toggleTaskWithUndo(bread.id))
        let first = try XCTUnwrap(store.pendingChange)
        // Lo que cambió después en la tarea se respeta.
        var renamed = try XCTUnwrap(store.tasks.first { $0.id == bread.id }); renamed.title = "Comprar pan integral"
        store.updateTask(renamed)
        XCTAssertTrue(store.undoChange(first))
        let back = try XCTUnwrap(store.tasks.first { $0.id == bread.id })
        XCTAssertFalse(back.done); XCTAssertNil(back.doneAt); XCTAssertEqual(back.title, "Comprar pan integral")
        // Un solo «Deshacer» a la vez: el de lo último.
        XCTAssertTrue(store.toggleTaskWithUndo(call.id))
        let second = try XCTUnwrap(store.pendingChange)
        let deletion = try XCTUnwrap(store.deleteEventWithUndo(event.id))
        XCTAssertNil(store.pendingChange); XCTAssertFalse(store.undoChange(second))
        XCTAssertTrue(store.undoEventDeletion(deletion))
        // Volver a marcarla pendiente a mano no deja nada que deshacer.
        XCTAssertTrue(store.toggleTaskWithUndo(call.id))
        XCTAssertFalse(store.canUndo)
    }

    /// Terminó el tratamiento y borró lo que quedaba: no se le ofrece agregarlo otra vez.
    func testASeriesThePersonEndedIsNotOfferedAgain() throws {
        let store = makeStore(SyncFake()), calendar = Calendar.current
        let noon = try XCTUnwrap(calendar.date(bySettingHour: 12, minute: 0, second: 0, of: Date()))
        let pills = (-16...3).map { FocusEvent(title: "Antibiótico", startTime: calendar.date(byAdding: .day, value: $0, to: noon)!, isReminder: true) }
        for pill in pills { store.addEvent(pill) }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: noon)!
        for pill in pills where pill.startTime >= tomorrow { XCTAssertTrue(store.deleteEvent(pill.id)) }
        store.refreshHilanteInitiatives()
        XCTAssertFalse(store.hilanteInitiatives.contains { $0.kind == .series }, store.hilanteInitiatives.map(\.message).joined(separator: "\n"))
    }

    /// Recién instalada, la app no sabe qué se completó: lo de días anteriores no vuelve en rojo, y lo que viene avisa.
    func testAFreshInstallDoesNotBringBackOldReminders() async throws {
        let fake = SyncFake(), account = UUID(), now = Date()
        let old = FocusEvent(title: "Pagar la luz", startTime: now.addingTimeInterval(-3 * 86_400), isReminder: true)
        let next = FocusEvent(title: "Dentista", startTime: now.addingTimeInterval(86_400), isReminder: true)
        let meeting = FocusEvent(title: "Reunión", startTime: now.addingTimeInterval(-3 * 86_400), endTime: now.addingTimeInterval(-3 * 86_400 + 60))
        fake.events = [old, next, meeting].map { RemoteFocusEvent(local: $0, userId: account) }
        let store = makeStore(fake)
        store.applyAuthChange(accessToken: "test-only", userId: account)
        await store.fetchRemoteAndMerge()
        func status(_ event: FocusEvent) -> EventStatus? { store.events.first { $0.id == event.id }?.status }
        XCTAssertEqual(status(old), .done)
        XCTAssertEqual(status(next), .scheduled)
        XCTAssertEqual(status(meeting), .scheduled)
        // Uno que este iPhone ya tenía sin marcar sigue sin marcar.
        let mine = FocusEvent(title: "Llamar", startTime: now.addingTimeInterval(-2 * 86_400), isReminder: true)
        store.addEvent(mine)
        await store.fetchRemoteAndMerge()
        // Después de esa primera vez, uno que no conocía se creó en otro aparato: sigue sin hacer.
        let elsewhere = FocusEvent(title: "Pagar el arriendo", startTime: now.addingTimeInterval(-86_400), isReminder: true)
        fake.events.append(RemoteFocusEvent(local: elsewhere, userId: account))
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(status(mine), .scheduled)
        XCTAssertEqual(status(elsewhere), .scheduled)
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    func testADeletedTaskComesBackToItsPlace() async throws {
        let fake = SyncFake(), account = UUID(), store = makeStore(fake)
        store.applyAuthChange(accessToken: "test-only", userId: account)
        let tasks = ["Uno", "Dos", "Tres"].map { FocusTask(title: $0) }
        tasks.reversed().forEach { XCTAssertTrue(store.addTask($0)) }
        let receipt = try XCTUnwrap(store.deleteTaskWithUndo(tasks[1].id))
        XCTAssertEqual(store.tasks.map(\.title), ["Uno", "Tres"])
        XCTAssertTrue(store.undoTaskDeletion(receipt))
        XCTAssertEqual(store.tasks, tasks)
        XCTAssertNil(store.pendingTaskDeletion)
        XCTAssertFalse(store.undoTaskDeletion(receipt), "Una sola vez")
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(Set(store.tasks.map(\.id)), Set(tasks.map(\.id)))
        XCTAssertEqual(store.pendingSyncCount, 0)

        let last = try XCTUnwrap(store.deleteTaskWithUndo(tasks[0].id))
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertFalse(store.undoTaskDeletion(last), "Al cambiar de cuenta ya no se puede")
        XCTAssertTrue(store.tasks.isEmpty)
    }

    func testEditDuringUploadIsSentAfterEarlierRevision() async throws {
        let fake = SyncFake()
        let store = makeStore(fake)
        let account = UUID()
        store.applyAuthChange(accessToken: "test-only", userId: account)
        await store.fetchRemoteAndMerge()
        let started = expectation(description: "first upload started")
        var resume: CheckedContinuation<Void, Never>?
        fake.beforeEventUpload = {
            fake.beforeEventUpload = nil
            await withCheckedContinuation { continuation in
                resume = continuation
                started.fulfill()
            }
        }
        var event = FocusEvent(title: "Original", startTime: Date().addingTimeInterval(7200))
        store.addEvent(event)
        await fulfillment(of: [started], timeout: 3)
        event.title = "Latest edit"
        store.updateEvent(event)
        resume?.resume()
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(fake.uploadedTitles, ["Original", "Latest edit"])
        XCTAssertEqual(store.events.first?.title, "Latest edit")
        XCTAssertEqual(store.pendingSyncCount, 0)
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    func testResponseFromPreviousAccountCannotRepopulateNewAccount() async throws {
        let fake = SyncFake()
        let accountA = UUID(), accountB = UUID()
        let privateEvent = RemoteFocusEvent(local: FocusEvent(title: "Private A", startTime: Date()), userId: accountA)
        fake.events = [privateEvent]
        let started = expectation(description: "account A fetch suspended")
        var resume: CheckedContinuation<Void, Never>?
        fake.beforeEventFetch = { userID in
            guard userID == accountA.uuidString else { return }
            await withCheckedContinuation { continuation in
                resume = continuation
                started.fulfill()
            }
        }
        let store = makeStore(fake)
        store.applyAuthChange(accessToken: "test-A", userId: accountA)
        await fulfillment(of: [started], timeout: 3)
        let oldGeneration = store.accountGeneration
        store.applyAuthChange(accessToken: "test-B", userId: accountB)
        XCTAssertNotEqual(store.accountGeneration, oldGeneration)
        await store.fetchRemoteAndMerge()
        resume?.resume()
        for _ in 0..<8 { await Task.yield() }
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.syncCredentials?.userId, accountB)
        XCTAssertTrue(fake.uploadedTitles.isEmpty)
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    func testRemoteTombstoneRemovesLocalRecord() async {
        let fake = SyncFake()
        let store = makeStore(fake)
        let account = UUID()
        var row = RemoteFocusEvent(local: FocusEvent(title: "Removed elsewhere", startTime: Date()), userId: account)
        fake.events = [row]
        store.applyAuthChange(accessToken: "test-only", userId: account)
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.events.count, 1)
        row.deletedAt = Date()
        fake.events = [row]
        await store.fetchRemoteAndMerge()
        XCTAssertTrue(store.events.isEmpty)
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    func testNullableEditsEncodeNullAndServerTimestampsStayOmitted() throws {
        let row = RemoteFocusEvent(local: FocusEvent(title: "Cleared notes", startTime: Date()), userId: UUID())
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(row)) as? [String: Any])
        XCTAssertTrue(json["notes"] is NSNull)
        XCTAssertTrue(json["end_time"] is NSNull)
        XCTAssertTrue(json["reminder_offsets"] is NSNull)
        XCTAssertNil(json["created_at"])
        XCTAssertNil(json["updated_at"])
    }

    func testTaskDateRoundTripPreservesCivilDateAcrossTimezones() throws {
        let previous = NSTimeZone.default
        defer { NSTimeZone.default = previous }
        for zone in ["America/Santiago", "Pacific/Auckland"] {
            NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: zone))
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 9, day: 7, hour: 9, minute: 45)))
            let task = FocusTask(title: "Civil deadline", dueDate: date, dueTime: date)
            let row = RemoteFocusTask(local: task, userId: UUID())
            XCTAssertEqual(row.dueDate, "2026-09-07")
            XCTAssertEqual(row.dueTime, "09:45:00")
            let restored = row.toLocal()
            XCTAssertTrue(calendar.isDate(try XCTUnwrap(restored.dueDate), inSameDayAs: date))
            XCTAssertEqual(calendar.component(.hour, from: try XCTUnwrap(restored.dueTime)), 9)
            XCTAssertEqual(calendar.component(.minute, from: try XCTUnwrap(restored.dueTime)), 45)
        }
    }

    func testFailedDiskWriteRollsBackMutationAndOutbox() throws {
        let blockedRoot = directory.appendingPathComponent("not-a-directory")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("occupied".utf8).write(to: blockedRoot)
        FocusLocalStore.useTestingDirectory(blockedRoot)
        let store = makeStore(SyncFake())
        let event = FocusEvent(title: "Must not claim success", startTime: Date())
        XCTAssertFalse(store.addEvent(event))
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.pendingSyncCount, 0)
        XCTAssertNotNil(store.localSaveError)
    }

    func testGuestDataRequiresExplicitImportAndSourceRemainsIntact() async {
        let fake = SyncFake()
        let store = makeStore(fake)
        let event = FocusEvent(title: "Local before login", startTime: Date())
        XCTAssertTrue(store.addEvent(event))
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        await store.fetchRemoteAndMerge()
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.guestRecoveryCount, 1)
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.events.map(\.title), [event.title])
        XCTAssertNotEqual(store.events.first?.id, event.id)
        XCTAssertEqual(store.guestRecoveryCount, 0)
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        XCTAssertEqual(store.events.count, 1)
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertEqual(store.events.map(\.id), [event.id])
    }

    /// Al crear la cuenta, Hoy quedaba vacío y lo anotado antes parecía borrado.
    func testWhatWasSavedWithoutAnAccountIsOfferedAndComesBackOnlyIfThereIsMore() async {
        let store = makeStore(SyncFake())
        let account = UUID()
        func enter() async { store.applyAuthChange(accessToken: "test-only", userId: account); await store.fetchRemoteAndMerge() }
        func leave() { store.applyAuthChange(accessToken: nil, userId: nil) }
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Despertar", startTime: Date().addingTimeInterval(3_600), reminderOffsets: [0], alarm: true)))
        XCTAssertEqual(store.guestOffer, 0, "Sin cuenta no hay nada que llevar")
        store.applyAuthChange(accessToken: "test-only", userId: account)
        XCTAssertEqual(store.guestOffer, 0, "Primero hay que saber qué tiene la cuenta")
        await store.fetchRemoteAndMerge()
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.guestOffer, 1)
        store.declineGuestOffer()
        XCTAssertEqual(store.guestOffer, 0)
        XCTAssertEqual(store.guestRecoveryCount, 1, "Sigue en Ajustes")

        leave(); await enter()
        XCTAssertEqual(store.guestOffer, 0, "Ya contestó")
        leave()
        XCTAssertTrue(store.addTask(FocusTask(title: "Comprar pan")))
        await enter()
        XCTAssertEqual(store.guestOffer, 2, "Hay algo más que antes")
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        XCTAssertEqual(store.guestOffer, 0)
        XCTAssertEqual(store.events.map(\.alarm), [true], "La alarma también se lleva")
        XCTAssertEqual(store.tasks.map(\.title), ["Comprar pan"])

        // Lo que ya se llevó no vuelve aunque lo borre; lo que anote después, sí.
        store.deleteEvent(store.events[0].id)
        leave()
        XCTAssertTrue(store.addTask(FocusTask(title: "Llamar al banco")))
        await enter()
        XCTAssertEqual(store.guestOffer, 1)
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        XCTAssertEqual(Set(store.tasks.map(\.title)), ["Comprar pan", "Llamar al banco"])
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        XCTAssertEqual(store.tasks.count, 2)
    }

    /// Quien creyó que se había borrado lo volvió a escribir: añadirlo no puede repetirlo.
    func testWhatWasWrittenAgainWithTheAccountIsNotDuplicated() async throws {
        let store = makeStore(SyncFake())
        let account = UUID(), at = Date().addingTimeInterval(7_200), old = Date().addingTimeInterval(-5 * 86_400)
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Dentista", startTime: at)))
        let dentist = try XCTUnwrap(store.events.first?.id)
        XCTAssertTrue(store.addTask(FocusTask(title: "Comprar pan")))
        let bread = try XCTUnwrap(store.tasks.first?.id)
        XCTAssertTrue(store.addTask(FocusTask(title: "Llevar la receta", linkedEventId: dentist, parentTaskId: bread)))
        store.applyAuthChange(accessToken: "test-only", userId: account)
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.guestOffer, 3)
        XCTAssertTrue(store.addEvent(FocusEvent(title: " dentista ", startTime: at)))
        XCTAssertTrue(store.addTask(FocusTask(title: "comprar pan")))
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.guestOffer, 1, "Lo que ya está en la cuenta no se cuenta")
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        XCTAssertEqual(store.events.count, 1)
        XCTAssertEqual(store.tasks.count, 2)
        let recipe = try XCTUnwrap(store.tasks.first { $0.title == "Llevar la receta" })
        XCTAssertEqual(recipe.linkedEventId, store.events.first?.id, "Sigue unida al evento de la cuenta")
        XCTAssertEqual(recipe.parentTaskId, store.tasks.first { $0.title == "comprar pan" }?.id)
        // Borrarlo después no lo trae de vuelta.
        store.deleteEvent(store.events[0].id)
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.guestRecoveryCount, 0)

        // Si todo ya pasó, no se pregunta nada: queda en Ajustes.
        let other = makeStore(SyncFake())
        other.applyAuthChange(accessToken: nil, userId: nil)
        other.clearAllLocalData()
        XCTAssertTrue(other.addEvent(FocusEvent(title: "Ya pasó", startTime: old)))
        other.applyAuthChange(accessToken: "test-only", userId: UUID())
        await other.fetchRemoteAndMerge()
        XCTAssertEqual(other.guestOffer, 0)
        XCTAssertEqual(other.guestRecoveryCount, 1)
    }

    /// Lo reescrito con la cuenta queda unido a su copia: moverlo o completarlo después
    /// no puede hacer que Focus lo ofrezca otra vez y lo duplique.
    func testWhatWasWrittenAgainIsNotOfferedAfterItChanges() async throws {
        let store = makeStore(SyncFake())
        let at = Date().addingTimeInterval(7_200)
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Dentista", startTime: at)))
        XCTAssertTrue(store.addTask(FocusTask(title: "Comprar pan")))
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.guestOffer, 2)
        store.declineGuestOffer()
        XCTAssertTrue(store.addEvent(FocusEvent(title: "dentista", startTime: at.addingTimeInterval(300))))
        XCTAssertTrue(store.addTask(FocusTask(title: "Comprar pan")))
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.guestRecoveryCount, 0)

        var moved = try XCTUnwrap(store.events.first); moved.startTime = at.addingTimeInterval(86_400)
        XCTAssertTrue(store.updateEvent(moved))
        var bought = try XCTUnwrap(store.tasks.first); bought.done = true
        XCTAssertTrue(store.updateTask(bought))
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.guestRecoveryCount, 0, "Ajustes tampoco las cuenta")
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        XCTAssertEqual([store.events.count, store.tasks.count], [1, 1])
    }

    /// «Ahora no» vale para lo que se ofreció, no para una cantidad.
    func testDecliningRemembersWhatWasOfferedAndNotHowMany() async throws {
        let store = makeStore(SyncFake())
        let account = UUID()
        func enter() async { store.applyAuthChange(accessToken: "test-only", userId: account); await store.fetchRemoteAndMerge() }
        func leave() { store.applyAuthChange(accessToken: nil, userId: nil) }
        for title in ["Pan", "Leche", "Queso"] { XCTAssertTrue(store.addTask(FocusTask(title: title))) }
        await enter()
        XCTAssertEqual(store.guestOffer, 3)
        store.declineGuestOffer()
        leave()
        for task in store.tasks { store.deleteTask(task.id) }
        for title in ["Llamar al banco", "Pagar la luz"] { XCTAssertTrue(store.addTask(FocusTask(title: title))) }
        await enter()
        XCTAssertEqual(store.guestOffer, 2, "Son otras cosas, aunque sean menos")
    }

    /// Lo que una cuenta ya se llevó no se le ofrece a otra persona en el mismo iPhone.
    func testWhatAnAccountTookIsNotOfferedToTheNextOne() async throws {
        let store = makeStore(SyncFake())
        func enter(_ account: UUID) async { store.applyAuthChange(accessToken: "test-only", userId: account); await store.fetchRemoteAndMerge() }
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Dentista", startTime: Date().addingTimeInterval(7_200))))
        await enter(UUID())
        XCTAssertEqual(store.guestOffer, 1)
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount(onlyOffered: true))

        let other = UUID()
        await enter(other)
        XCTAssertEqual(store.guestOffer, 0)
        XCTAssertEqual(store.guestRecoveryCount, 1, "En Ajustes sigue estando")
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertTrue(store.addTask(FocusTask(title: "Comprar pan")))
        await enter(other)
        XCTAssertEqual(store.guestOffer, 1)
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount(onlyOffered: true))
        XCTAssertEqual(store.tasks.map(\.title), ["Comprar pan"])
        XCTAssertTrue(store.events.isEmpty, "Hoy añade solo lo que ofreció")
    }

    /// Un recordatorio que nadie marcó sigue vigente aunque su hora haya pasado.
    func testAnOverdueReminderIsStillWorthOffering() async {
        let store = makeStore(SyncFake())
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Pagar la luz", startTime: Date().addingTimeInterval(-2 * 86_400), isReminder: true)))
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.guestOffer, 1)
    }

    /// Crear la cuenta volvía a encender los avisos que la persona había apagado.
    func testWhatWasChosenWithoutAnAccountIsKeptWhenCreatingIt() {
        UserDefaults.standard.removeObject(forKey: "focus.v2.welcomeAnswers")
        let store = makeStore(SyncFake()), account = UUID()
        store.updateSettings {
            $0.appearance = .dark; $0.remindersEnabled = false; $0.eventAlertStyle = .start; $0.morningSummaryMinutes = 420
            $0.showSystemCalendar = true; $0.proactiveAdviceEnabled = false
            $0.preferredName = "Vale"; $0.assistantUsesCalendar = true; $0.dayNotesEnabled = true
        }
        store.applyAuthChange(accessToken: "uno", userId: account)
        XCTAssertEqual(store.settings.appearance, .dark)
        XCTAssertFalse(store.settings.remindersEnabled)
        XCTAssertEqual(store.settings.eventAlertStyle, .start)
        XCTAssertEqual(store.settings.morningSummaryMinutes, 420)
        XCTAssertEqual(store.settings.showSystemCalendar, true)
        XCTAssertEqual(store.settings.proactiveAdviceEnabled, false)
        XCTAssertNil(store.settings.preferredName, "El nombre tiene su propia pregunta")
        XCTAssertNil(store.settings.assistantUsesCalendar, "Lo que lee la IA se pregunta otra vez")
        XCTAssertNil(store.settings.dayNotesEnabled)

        // De vuelta en la cuenta manda lo suyo, y otra cuenta parte de cero.
        store.updateSettings { $0.remindersEnabled = true }
        store.applyAuthChange(accessToken: nil, userId: nil)
        store.updateSettings { $0.appearance = .light }
        store.applyAuthChange(accessToken: "uno", userId: account)
        XCTAssertEqual(store.settings.appearance, .dark)
        XCTAssertTrue(store.settings.remindersEnabled)
        store.applyAuthChange(accessToken: "dos", userId: UUID())
        XCTAssertEqual(store.settings.appearance, .system)
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    func testReminderPlanFiltersPastNegativeAndDuplicateOffsets() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let start = now.addingTimeInterval(600)
        let event = FocusEvent(title: "Planned alert", startTime: start, reminderOffsets: [30, 5, 0, 5, -1])
        XCTAssertEqual(LocalNotificationService.plannedFireDates(for: event, now: now), [start.addingTimeInterval(-300), start])
        let reminder = FocusEvent(title: "At start", startTime: start, isReminder: true)
        XCTAssertEqual(LocalNotificationService.plannedFireDates(for: reminder, now: now), [start])
        XCTAssertTrue(LocalNotificationService.plannedFireDates(for: reminder, now: start).isEmpty)
    }

    /// «Tengo que ir a buscar a mi hermano en 5 minutos» no dice «avísame», y
    /// aun así tiene que avisar.
    func testEveryTimedActivityAlertsUnlessToldNotTo() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func alerts(in minutes: Double, _ offsets: [Int]? = nil, _ style: EventAlertStyle = .beforeAndStart) -> [Int] {
            let event = FocusEvent(title: "Buscar a mi hermano", startTime: now.addingTimeInterval(minutes * 60), reminderOffsets: offsets)
            return LocalNotificationService.plannedFireDates(for: event, now: now, standard: style.offsets)
                .map { Int(event.startTime.timeIntervalSince($0) / 60) }
        }
        XCTAssertEqual(alerts(in: 60), [10, 0])
        XCTAssertEqual(alerts(in: 5), [0], "En 5 minutos ya no alcanza el de 10 antes, pero sí el de la hora")
        XCTAssertEqual(alerts(in: 60, nil, .start), [0])
        XCTAssertEqual(alerts(in: 60, nil, .onRequest), [])
        XCTAssertEqual(alerts(in: 60, [30, 0], .onRequest), [30, 0], "Lo que se pidió avisa siempre")
        XCTAssertEqual(alerts(in: 60, []), [], "«Sin aviso» es sin aviso")
        XCTAssertEqual(AppSettings.defaults.eventAlerts, .beforeAndStart)
    }

    func testAlarmsAreTheNearestOnesAndKeepTheirIdentity() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func alarm(_ title: String, in minutes: Double, _ offsets: [Int]? = [0], status: EventStatus = .scheduled) -> FocusEvent {
            FocusEvent(title: title, startTime: now.addingTimeInterval(minutes * 60), status: status, reminderOffsets: offsets, alarm: true)
        }
        let wake = alarm("Despertar", in: 480), flight = alarm("Vuelo", in: 240, [60, 0])
        let events = [wake, flight, alarm("Hecha", in: 30, status: .done), alarm("Pasada", in: -5),
                      FocusEvent(title: "Dentista", startTime: now.addingTimeInterval(3_600))]
        let planned = AlarmService.planned(events, now: now)
        XCTAssertEqual(planned.map(\.title), ["Vuelo", "Vuelo", "Despertar"])
        XCTAssertEqual(planned.map(\.date), [flight.startTime.addingTimeInterval(-3_600), flight.startTime, wake.startTime])
        XCTAssertEqual(Set(planned.map(\.id)).count, 3, "Cada alarma se puede cambiar por separado")
        XCTAssertEqual(planned.last?.id, wake.id)
        XCTAssertEqual(AlarmService.planned(events, now: now).map(\.id), planned.map(\.id), "El mismo pedido es siempre la misma alarma")
        XCTAssertEqual(AlarmService.planned((1...40).map { alarm("Número \($0)", in: Double($0)) }, now: now).last?.title,
                       "Número \(AlarmService.capacity)")
        // Una alarma no avisa además con una notificación, salvo que no haya podido ponerse.
        XCTAssertEqual(LocalNotificationService.plannedFireDates(for: wake, now: now), [wake.startTime])
    }

    /// Pospuesta y después cambiada de hora: seguía contando los minutos de la
    /// posposición y a la hora nueva no sonaba.
    func testASnoozedAlarmMovedToAnotherHourIsPlacedAgain() {
        func stays(waiting: Bool, wanted: String?, placed: String? = "9:00", current: Bool = true) -> Bool {
            AlarmService.stays(waiting: waiting, wanted: wanted, placed: placed, current: current)
        }
        XCTAssertTrue(stays(waiting: true, wanted: "9:00"))
        XCTAssertFalse(stays(waiting: true, wanted: "10:00"), "Cambió de hora")
        XCTAssertFalse(stays(waiting: true, wanted: nil), "Ya no la quiere")
        XCTAssertFalse(stays(waiting: true, wanted: "9:00", placed: nil), "No se sabe con qué hora se puso")
        XCTAssertTrue(stays(waiting: false, wanted: nil), "Suena o está pospuesta: la para la persona")
        XCTAssertTrue(stays(waiting: false, wanted: "9:00"), "Empezó a sonar justo mientras se revisaba")
        XCTAssertFalse(stays(waiting: false, wanted: "10:00"), "Pospuesta y cambiada: vale la hora nueva")
        XCTAssertFalse(stays(waiting: false, wanted: nil, current: false), "La actividad ya no existe")
    }

    /// Lo mismo con las alarmas de verdad del iPhone. Suena un instante: solo con
    /// `FOCUS_REAL_ALERTS=1` y el permiso dado.
    func testMovingARingingAlarmPlacesItAtTheNewHour() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FOCUS_REAL_ALERTS"] == "1", "Solo con las alarmas de verdad")
        try XCTSkipUnless(AlarmService.shared.access == .authorized, "Falta el permiso de alarmas")
        var event = FocusEvent(title: "Despertar QA", startTime: Date().addingTimeInterval(20), reminderOffsets: [0], alarm: true)
        let placed = await AlarmService.shared.synchronize([event])
        XCTAssertEqual(placed, [event.id])
        func state() -> [String: String]? { AlarmService.shared.labAlarms.first { $0["id"] == event.id.uuidString } }
        for _ in 0..<160 where state()?["estado"] != "alerting" {
            // Focus, que hospeda la prueba, quita al abrirse las alarmas que no están en su agenda.
            if state() == nil, event.startTime > Date() { _ = await AlarmService.shared.synchronize([event]) }
            try await Task.sleep(for: .milliseconds(250))
        }
        XCTAssertEqual(state()?["estado"], "alerting")
        AlarmService.shared.labSnooze(event.id)
        for _ in 0..<20 where state()?["estado"] != "countdown" { try await Task.sleep(for: .milliseconds(250)) }
        XCTAssertEqual(state()?["estado"], "countdown", "Pospuesta")
        event.startTime = Date().addingTimeInterval(3_600)
        _ = await AlarmService.shared.synchronize([event])
        XCTAssertEqual(state()?["estado"], "scheduled")
        let clock = ISO8601DateFormatter()
        let hour = try XCTUnwrap(state()?["hora"].flatMap(clock.date(from:)))
        XCTAssertEqual(hour.timeIntervalSince(event.startTime), 0, accuracy: 1)
        _ = await AlarmService.shared.synchronize([])
        XCTAssertNil(state())
    }

    func testSettingsWriteFailurePreservesPreviousPreference() throws {
        let blockedRoot = directory.appendingPathComponent("not-a-directory")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("occupied".utf8).write(to: blockedRoot)
        let store = makeStore(SyncFake())
        FocusLocalStore.useTestingDirectory(blockedRoot)
        XCTAssertFalse(store.updateSettings { $0.remindersEnabled = false })
        XCTAssertTrue(store.settings.remindersEnabled)
        XCTAssertNotNil(store.localSaveError)
    }

    func testRecoveryUsesDistinctOwnerIDsAndRemapsRelations() async throws {
        let fake = SyncFake()
        fake.enforceGlobalOwners = true
        let store = makeStore(fake)
        let parent = FocusTask(title: "Parent")
        let eventID = UUID()
        let task = FocusTask(title: "Linked", linkedEventId: eventID, parentTaskId: parent.id)
        let event = FocusEvent(id: eventID, title: "Guest source", startTime: Date(), linkedTaskIds: [task.id])
        XCTAssertTrue(store.addEvent(event))
        XCTAssertTrue(store.addTask(parent))
        XCTAssertTrue(store.addTask(task))
        let accountA = UUID(), accountB = UUID()
        store.applyAuthChange(accessToken: "test-A", userId: accountA)
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        await store.fetchRemoteAndMerge()
        let copiedA = try XCTUnwrap(store.events.first)
        let copiedTaskA = try XCTUnwrap(store.tasks.first { $0.title == "Linked" })
        let copiedParentA = try XCTUnwrap(store.tasks.first { $0.title == "Parent" })
        XCTAssertNotEqual(copiedA.id, event.id)
        XCTAssertEqual(copiedA.linkedTaskIds, [copiedTaskA.id])
        XCTAssertEqual(copiedTaskA.linkedEventId, copiedA.id)
        XCTAssertEqual(copiedTaskA.parentTaskId, copiedParentA.id)
        XCTAssertEqual(store.pendingSyncCount, 0)
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        XCTAssertEqual(store.events.first?.id, copiedA.id)
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertEqual(store.events.first?.id, event.id)
        store.applyAuthChange(accessToken: "test-B", userId: accountB)
        XCTAssertTrue(store.importGuestDataIntoCurrentAccount())
        await store.fetchRemoteAndMerge()
        let copiedB = try XCTUnwrap(store.events.first)
        XCTAssertNotEqual(copiedB.id, copiedA.id)
        XCTAssertEqual(store.pendingSyncCount, 0)
        XCTAssertEqual(Set(fake.events.map(\.userId)), Set([accountA, accountB]))
        store.applyAuthChange(accessToken: "test-A", userId: accountA)
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.events.first?.id, copiedA.id)
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    func testReminderWindowSelectsNearest64AcrossAllEvents() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let events = (1...80).reversed().map { offset in
            FocusEvent(title: "Alert \(offset)", startTime: now.addingTimeInterval(Double(offset) * 60), isReminder: true)
        }
        let window = LocalNotificationService.plannedWindow(events: events, now: now)
        XCTAssertEqual(window.count, 64)
        XCTAssertEqual(window.first?.fireDate, now.addingTimeInterval(60))
        XCTAssertEqual(window.last?.fireDate, now.addingTimeInterval(64 * 60))
        let reduced = LocalNotificationService.plannedWindow(events: events, now: now, capacity: 60)
        XCTAssertEqual(reduced.count, 60)
        let replenished = LocalNotificationService.plannedWindow(events: events, now: now.addingTimeInterval(60))
        XCTAssertEqual(replenished.first?.fireDate, now.addingTimeInterval(120))
        XCTAssertEqual(replenished.last?.fireDate, now.addingTimeInterval(65 * 60))
    }

    func testTransientRefreshFailureDoesNotRequireLogin() {
        XCTAssertFalse(AuthStore.requiresLogin(after: AuthError.network("offline")))
        XCTAssertFalse(AuthStore.requiresLogin(after: AuthError.unknown("HTTP 503")))
        XCTAssertTrue(AuthStore.requiresLogin(after: AuthError.otpExpired))
        // Lo que contesta Supabase cuando la sesión se cerró desde la web: antes se
        // tomaba por un corte y la app le echaba la culpa a la conexión para siempre.
        func verdict(_ status: Int, _ body: String) -> Bool {
            AuthStore.requiresLogin(after: AuthService.refreshError(status: status, data: Data(body.utf8)))
        }
        for (status, body) in [
            (400, #"{"code":400,"error_code":"refresh_token_not_found","msg":"Invalid Refresh Token: Refresh Token Not Found"}"#),
            (400, #"{"code":400,"error_code":"validation_failed","msg":"Refresh token is not valid"}"#),
            (400, #"{"error":"invalid_grant","error_description":"Invalid Refresh Token: Already Used"}"#),
            (403, #"{"code":403,"error_code":"user_banned","msg":"User is banned"}"#),
            (401, #"{"code":"session_not_found","msg":"Session not found"}"#)
        ] { XCTAssertTrue(verdict(status, body), body) }
        for (status, body) in [
            (400, ""), (400, "<html>Bad Request</html>"), (401, #"{"message":"Invalid API key"}"#), (403, "<html>Inicia sesión en el wifi</html>"),
            (429, #"{"code":429,"error_code":"over_request_rate_limit","msg":"Request rate limit reached"}"#),
            (500, #"{"code":500,"error_code":"unexpected_failure","msg":"invalid connection"}"#), (408, ""), (502, "Bad gateway"), (503, "")
        ] { XCTAssertFalse(verdict(status, body), "\(status) \(body)") }
    }

    /// La sesión se cerró desde la web: la cuenta sigue abierta en el iPhone, con su día y
    /// sus avisos, también mientras se pide el código. Antes aparecía la bienvenida.
    func testAnEndedSessionKeepsTheAccountOpenUntilSigningInAgain() {
        let auth = AuthStore()
        // La que pudo dejar guardada otra prueba en este simulador.
        auth.signOut()
        let session = SupabaseSession(accessToken: "A", refreshToken: "r", expiresAt: .distantPast,
                                      userId: UUID().uuidString, email: "qa@example.com", fullName: "")
        auth.state = .loggedIn(session)
        auth.refreshFailed(AuthError.network("offline"), for: session)
        XCTAssertNil(auth.endedSession, "Un corte no cierra nada")
        auth.refreshFailed(AuthError.otpExpired, for: session)
        XCTAssertEqual(auth.endedSession, session)
        XCTAssertEqual(auth.state, .loggedIn(session), "Su día sigue a la vista")

        auth.signInAgain()
        XCTAssertEqual(auth.state, .loggedOut, "Abre el inicio de sesión")
        XCTAssertEqual(auth.openSession, session, "Sin soltar la cuenta")
        auth.state = .codeSent(email: session.email)
        XCTAssertEqual(auth.openSession, session)
        auth.changeEmail()
        XCTAssertEqual(auth.openSession, session)
        auth.returnToEndedSession()
        XCTAssertEqual(auth.state, .loggedIn(session), "«Ahora no» vuelve a su día")
        XCTAssertNotNil(auth.endedSession, "Y lo sigue pidiendo")

        auth.signOut()
        XCTAssertNil(auth.openSession)
        XCTAssertNil(auth.endedSession)
    }

    func testWhatWasSavedWithTheSessionEndedUploadsAfterSigningInAgain() async throws {
        let fake = SyncFake(), account = UUID()
        let store = makeStore(fake)
        store.applyAuthChange(accessToken: "viejo", userId: account)
        await store.fetchRemoteAndMerge()
        let generation = store.accountGeneration
        fake.offline = true
        store.sessionChanged(ended: true)
        store.addEvent(FocusEvent(title: "Dentista QA", startTime: Date().addingTimeInterval(7_200)))
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.pendingSyncCount, 1)

        fake.offline = false
        store.sessionChanged(ended: false)
        store.applyAuthChange(accessToken: "nuevo", userId: account)
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.pendingSyncCount, 0)
        XCTAssertEqual(fake.uploadedTitles, ["Dentista QA"])
        XCTAssertEqual(store.accountGeneration, generation, "Nunca se soltó la cuenta")
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    func testIPhoneCalendarEventIsRemovedFromFocusWithoutTouchingFocusEvents() {
        let store = makeStore(SyncFake())
        let start = Date().addingTimeInterval(3600)
        let dentist = FocusEvent(title: "Dentista", startTime: start,
                                 endTime: start.addingTimeInterval(1800), source: .apple)
        let lesson = FocusEvent(title: "Clase", startTime: start.addingTimeInterval(7200), source: .apple)
        store.receiveSystemEventsForTesting([dentist, lesson])
        XCTAssertEqual(store.eventsFor(date: start).map(\.id).contains(dentist.id), true)

        let receipt = store.deleteEventWithUndo(dentist.id)
        XCTAssertNotNil(receipt, "Un evento del iPhone se elimina de Focus sin depender del Calendario")
        XCTAssertEqual(store.systemEvents.map(\.id), [lesson.id])
        XCTAssertFalse(store.eventsFor(date: start).contains { $0.id == dentist.id })
        XCTAssertTrue(store.events.isEmpty, "Nunca se convierte en un evento de Focus ni entra al sync")

        // El Calendario lo sigue entregando; Focus no lo vuelve a mostrar,
        // tampoco si llega con otro identificador.
        let twin = FocusEvent(title: "Dentista", startTime: start,
                              endTime: start.addingTimeInterval(1800), source: .apple)
        store.receiveSystemEventsForTesting([dentist, twin, lesson])
        XCTAssertEqual(store.systemEvents.map(\.id), [lesson.id])
    }

    func testRemovedIPhoneEventStaysRemovedAfterRelaunchAndCanBeUndone() throws {
        let store = makeStore(SyncFake())
        let start = Date().addingTimeInterval(3600)
        let dentist = FocusEvent(title: "Dentista", startTime: start, source: .apple)
        store.receiveSystemEventsForTesting([dentist])
        let receipt = try XCTUnwrap(store.deleteEventWithUndo(dentist.id))
        FocusLocalStore.flush()

        let relaunched = makeStore(SyncFake())
        relaunched.receiveSystemEventsForTesting([dentist])
        XCTAssertTrue(relaunched.systemEvents.isEmpty, "Lo eliminado no vuelve al abrir la app")

        XCTAssertTrue(store.undoEventDeletion(receipt))
        XCTAssertEqual(store.systemEvents.map(\.id), [dentist.id])
        FocusLocalStore.flush()
        let afterUndo = makeStore(SyncFake())
        afterUndo.receiveSystemEventsForTesting([dentist])
        XCTAssertEqual(afterUndo.systemEvents.map(\.id), [dentist.id])
    }

    func testAgendaUndoIsSingleUseForLocalAndIPhoneEvents() throws {
        let store = makeStore(SyncFake())
        let local = FocusEvent(title: "Clase", startTime: Date())
        let external = FocusEvent(title: "Viaje", startTime: Date(), source: .apple)
        XCTAssertTrue(store.addEvent(local))
        store.receiveSystemEventsForTesting([external])
        let localReceipt = try XCTUnwrap(store.deleteEventWithUndo(local.id))
        XCTAssertEqual(store.pendingEventDeletion?.id, localReceipt.id)
        XCTAssertTrue(store.undoEventDeletion(localReceipt))
        XCTAssertFalse(store.undoEventDeletion(localReceipt))

        let first = try XCTUnwrap(store.deleteEventWithUndo(external.id))
        XCTAssertTrue(store.undoEventDeletion(first))
        XCTAssertFalse(store.undoEventDeletion(first))
        XCTAssertNil(store.pendingEventDeletion)
        // Repetir una acción anterior no puede deshacer un borrado distinto.
        let second = try XCTUnwrap(store.deleteEventWithUndo(external.id))
        XCTAssertFalse(store.undoEventDeletion(first))
        XCTAssertTrue(store.systemEvents.isEmpty)
        XCTAssertTrue(store.undoEventDeletion(second))
        XCTAssertEqual(store.systemEvents.map(\.id), [external.id])
        XCTAssertEqual(store.events.map(\.id), [local.id])
        let snapshot = try XCTUnwrap(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot))
        XCTAssertEqual(snapshot.events.map(\.id), [local.id])
        XCTAssertTrue(snapshot.outbox.mutations.isEmpty)
    }

    func testFailedIPhoneCalendarWritePreservesVisibilityAndAllowsRetry() throws {
        let store = makeStore(SyncFake())
        let event = FocusEvent(title: "Clase", startTime: Date(), source: .apple)
        store.receiveSystemEventsForTesting([event])
        defer { FocusLocalStore.testRejectSynchronousWrite = nil }
        FocusLocalStore.testRejectSynchronousWrite = { $0 == .hiddenSystemEvents }
        XCTAssertNil(store.deleteEventWithUndo(event.id))
        XCTAssertNil(store.pendingEventDeletion)
        XCTAssertNotNil(store.localSaveError)
        XCTAssertEqual(store.systemEvents.map(\.id), [event.id])

        FocusLocalStore.testRejectSynchronousWrite = nil
        let receipt = try XCTUnwrap(store.deleteEventWithUndo(event.id))
        XCTAssertNil(store.localSaveError)
        FocusLocalStore.testRejectSynchronousWrite = { $0 == .hiddenSystemEvents }
        XCTAssertFalse(store.undoEventDeletion(receipt))
        XCTAssertNotNil(store.localSaveError)
        XCTAssertEqual(store.pendingEventDeletion?.id, receipt.id)
        store.refreshSystemEvents()
        XCTAssertTrue(store.systemEvents.isEmpty)
        XCTAssertEqual(FocusLocalStore.load([FocusDataStore.HiddenSystemEvent].self, forKey: .hiddenSystemEvents)?.first?.id, event.id)
        FocusLocalStore.testRejectSynchronousWrite = nil
        XCTAssertTrue(store.undoEventDeletion(receipt))
        XCTAssertNil(store.localSaveError)
        XCTAssertEqual(store.systemEvents.map(\.id), [event.id])
        XCTAssertTrue(store.events.isEmpty)
    }

    func testExternalUndoNeverRecreatesAnEventRemovedInCalendar() throws {
        let store = makeStore(SyncFake())
        let event = FocusEvent(title: "Viaje", startTime: Date(), source: .apple)
        store.receiveSystemEventsForTesting([event])
        let receipt = try XCTUnwrap(store.deleteEventWithUndo(event.id))
        store.receiveSystemEventsForTesting([])
        XCTAssertTrue(store.undoEventDeletion(receipt))
        XCTAssertTrue(store.systemEvents.isEmpty)
        XCTAssertTrue(store.events.isEmpty)
        store.receiveSystemEventsForTesting([event])
        XCTAssertEqual(store.systemEvents.map(\.id), [event.id])
    }

    func testChangingAnIPhoneEventMakesItOneOfFocusWithoutShowingItTwice() throws {
        let store = makeStore(SyncFake())
        let start = Date().addingTimeInterval(3600)
        let meeting = FocusEvent(title: "Reunión", notes: "Llevar informe", startTime: start, endTime: start.addingTimeInterval(1800),
                                 location: "Sala 4", source: .apple, externalEventId: "calendario|1")
        store.receiveSystemEventsForTesting([meeting])
        XCTAssertTrue(store.updateEvent(meeting))
        XCTAssertTrue(store.events.isEmpty, "Abrirla y guardar sin cambios no la copia")

        var moved = meeting
        moved.startTime = start.addingTimeInterval(7200)
        moved.endTime = start.addingTimeInterval(9000)
        XCTAssertTrue(store.updateEvent(moved))
        let own = try XCTUnwrap(store.events.first)
        XCTAssertEqual(own.id, meeting.id)
        XCTAssertEqual(own.startTime, moved.startTime)
        XCTAssertEqual(own.effectiveSource, .local)
        XCTAssertEqual(own.notes, "Llevar informe")
        store.receiveSystemEventsForTesting([meeting])
        XCTAssertTrue(store.systemEvents.isEmpty, "El Calendario la sigue entregando a la hora de antes")

        // Al reinstalar se pierde lo ocultado, pero la copia de Focus vuelve de la nube.
        FocusLocalStore.flush()
        FocusLocalStore.clear(.hiddenSystemEvents)
        FocusLocalStore.flush()
        let reinstalled = makeStore(SyncFake())
        reinstalled.receiveSystemEventsForTesting([meeting])
        XCTAssertEqual(reinstalled.events.map(\.id), [meeting.id])
        XCTAssertTrue(reinstalled.systemEvents.isEmpty)
    }

    func testDeletingAChangedIPhoneEventNeverBringsTheOldOneBack() throws {
        let store = makeStore(SyncFake())
        let start = Date().addingTimeInterval(3600)
        let meeting = FocusEvent(title: "Reunión", startTime: start, source: .apple, externalEventId: "calendario|1")
        store.receiveSystemEventsForTesting([meeting])
        var renamed = meeting
        renamed.title = "Reunión con el equipo"
        XCTAssertTrue(store.updateEvent(renamed))
        let receipt = try XCTUnwrap(store.deleteEventWithUndo(meeting.id))
        store.receiveSystemEventsForTesting([meeting])
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertTrue(store.systemEvents.isEmpty)
        XCTAssertTrue(store.undoEventDeletion(receipt))
        XCTAssertEqual(store.events.map(\.title), ["Reunión con el equipo"])
    }

    func testAnIPhoneEventThatCannotBeSavedStaysAsItWas() {
        let store = makeStore(SyncFake())
        let meeting = FocusEvent(title: "Reunión", startTime: Date().addingTimeInterval(3600), source: .apple, externalEventId: "calendario|1")
        store.receiveSystemEventsForTesting([meeting])
        var renamed = meeting
        renamed.title = "Otra"
        defer { FocusLocalStore.testRejectSynchronousWrite = nil }
        for key in [FocusLocalStore.Key.hiddenSystemEvents, .syncSnapshot] {
            FocusLocalStore.testRejectSynchronousWrite = { $0 == key }
            XCTAssertFalse(store.updateEvent(renamed))
            XCTAssertNotNil(store.localSaveError)
            XCTAssertTrue(store.events.isEmpty)
            XCTAssertEqual(store.systemEvents.map(\.title), ["Reunión"])
        }
    }

    func testWelcomeAnswersFollowTheFirstAccountOnly() {
        UserDefaults.standard.removeObject(forKey: "focus.v2.welcomeAnswers")
        let store = makeStore(SyncFake())
        store.answerWelcome { $0.preferredName = "Vale"; $0.showSystemCalendar = true }
        store.answerWelcome { $0.assistantUsesCalendar = false }
        store.applyAuthChange(accessToken: "uno", userId: UUID())
        XCTAssertEqual(store.settings.preferredName, "Vale")
        XCTAssertEqual(store.settings.showSystemCalendar, true)
        XCTAssertEqual(store.settings.assistantUsesCalendar, false)
        store.applyAuthChange(accessToken: "dos", userId: UUID())
        XCTAssertNil(store.settings.preferredName, "Otra cuenta en este iPhone contesta por sí misma")
        XCTAssertNil(store.settings.assistantUsesCalendar)
        store.applyAuthChange(accessToken: nil, userId: nil)
    }

    func testTheVideoCallIsFoundWhereverTheInvitationPutsIt() {
        func event(_ place: String? = nil, notes: String? = nil, source: EventSource = .apple) -> FocusEvent {
            FocusEvent(title: "Reunión", notes: notes, startTime: Date(), location: place, source: source)
        }
        let zoom = event("https://us06web.zoom.us/j/81100000000?pwd=aBcDeF-gHi.1")
        XCTAssertEqual(zoom.link?.title, "Unirse a Zoom")
        XCTAssertEqual(zoom.link?.url.absoluteString, "https://us06web.zoom.us/j/81100000000?pwd=aBcDeF-gHi.1")
        XCTAssertNil(zoom.placeLabel, "El link no se lee como lugar")
        XCTAssertEqual(event("zoom.us/j/811").link?.url.absoluteString, "https://zoom.us/j/811")
        XCTAssertNil(event("https://support.zoom.us/hc/es").link?.service, "Un link de ayuda no es la reunión")

        let invitation = """
        ________________
        Reunión de Microsoft Teams
        ¿Necesita ayuda? <https://aka.ms/JoinTeamsMeeting?omkt=es-ES>
        Opciones: https://teams.microsoft.com/meetingOptions/?organizerId=1
        Unirse: https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc%40thread.v2/0?context=%7b%7d
        """
        let teams = event("Reunión de Microsoft Teams", notes: invitation)
        XCTAssertEqual(teams.link?.title, "Unirse a Teams")
        XCTAssertEqual(teams.link?.url.path.contains("meetup-join"), true)
        XCTAssertNil(teams.placeLabel, "Lo dice el botón")
        XCTAssertEqual(event("Reunión de Microsoft Teams; Sala 4B", notes: invitation).placeLabel, "Sala 4B")
        XCTAssertEqual(event("Reunión de Microsoft Teams").placeLabel, "Reunión de Microsoft Teams", "Sin link, se lee el lugar")
        XCTAssertEqual(event(notes: "Ayuda: https://support.google.com/a\nhttps://meet.google.com/abc-defg-hij").link?.title, "Unirse a Meet")
        let wrapped = "https://nam02.safelinks.protection.outlook.com/?url=https%3A%2F%2Fteams.microsoft.com%2Fl%2Fmeetup-join%2F19&data=05"
        XCTAssertEqual(event(notes: wrapped).link?.url.host, "teams.microsoft.com")

        XCTAssertNil(event("Av. Providencia 123, Santiago").link)
        XCTAssertEqual(event("Av. Providencia 123, Santiago").placeLabel, "Av. Providencia 123, Santiago")
        XCTAssertNil(event(notes: "Revisar acta.md", source: .local).link)
        XCTAssertNil(event(notes: "Firma: https://ejemplo.cl").link, "De una invitación ajena solo sirve la videollamada")
        XCTAssertEqual(event(notes: "Leer https://ejemplo.cl/guia", source: .local).link?.title, "Abrir link")
    }

    func testUndoIsInvalidAfterAccountSwitch() throws {
        let store = makeStore(SyncFake())
        let event = FocusEvent(title: "Clase", startTime: Date())
        XCTAssertTrue(store.addEvent(event))
        let receipt = try XCTUnwrap(store.deleteEventWithUndo(event.id))
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertNil(store.pendingEventDeletion)
        XCTAssertFalse(store.undoEventDeletion(receipt))
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.pendingSyncCount, 0)
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertFalse(store.undoEventDeletion(receipt))
    }

    /// La base manda la hora con fracciones de segundo. En iOS 17 el lector de Swift no
    /// las entiende: toda la agenda dejaba de llegar y Hoy decía que el servidor no respondía.
    func testServerDatesAreReadTheSameOnEveryIOS() throws {
        let whole = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-22T23:47:33+00:00"))
        for (text, extra) in [("2026-12-22T23:47:33.123456+00:00", 0.123456), ("2026-12-22T23:47:33.5+00:00", 0.5),
                              ("2026-12-22T20:47:33.123-03:00", 0.123), ("2026-12-22T23:47:33+00:00", 0), ("2026-12-22T23:47:33Z", 0)] {
            let date = try XCTUnwrap(SupabaseSyncService.serverDate(text), text)
            XCTAssertEqual(date.timeIntervalSince(whole), extra, accuracy: 0.0005, text)
        }
        XCTAssertNil(SupabaseSyncService.serverDate("mañana"))
        XCTAssertNil(SupabaseSyncService.serverDate(""))
    }

    /// Filas tal como las entrega el servidor, con `created_at` y `updated_at` en microsegundos.
    func testServerRowsAreReadAndOneBadRowDoesNotHideTheOthers() throws {
        func event(_ id: String, _ start: String) -> String {
            #"{"id":"\#(id)","user_id":"11111111-1111-4111-8111-111111111111","title":"Dentista","start_time":"\#(start)","end_time":null,"is_reminder":false,"inferred_duration":false,"section":"salud","source":"local","created_at":"2026-12-22T23:47:33.123456+00:00","updated_at":"2026-12-22T23:47:34.9+00:00","deleted_at":null,"subtitle":null,"reminder_offsets":[10,0]}"#
        }
        let good = event("22222222-2222-4222-8222-222222222222", "2026-12-23T19:00:00+00:00")
        let bad = event("33333333-3333-4333-8333-333333333333", "ayer")
        let page = try SupabaseSyncService.rows(RemoteFocusEvent.self, in: Data("[\(good),\(bad)]".utf8))
        XCTAssertEqual(page.rows.map(\.title), ["Dentista"])
        XCTAssertEqual(page.count, 2)
        XCTAssertNotNil(page.rows.first?.createdAt)
        XCTAssertEqual(page.rows.first?.toLocal()?.startTime, ISO8601DateFormatter().date(from: "2026-12-23T19:00:00Z"))
        let task = #"[{"id":"44444444-4444-4444-8444-444444444444","user_id":"11111111-1111-4111-8111-111111111111","title":"Pagar la luz","is_completed":true,"done_at":"2026-12-22T23:47:33.7+00:00","due_date":"2026-12-24","due_time":null,"subtasks":[],"created_at":"2026-12-22T23:47:33.123456+00:00","updated_at":"2026-12-22T23:47:33.123456+00:00","deleted_at":null}]"#
        XCTAssertNotNil(try SupabaseSyncService.rows(RemoteFocusTask.self, in: Data(task.utf8)).rows.first?.doneAt)
        // Si no se entiende ninguna fila, se avisa: no se finge que la cuenta está vacía.
        XCTAssertThrowsError(try SupabaseSyncService.rows(RemoteFocusEvent.self, in: Data("[\(bad)]".utf8)))
        XCTAssertEqual(try SupabaseSyncService.rows(RemoteFocusEvent.self, in: Data("[]".utf8)).count, 0)
    }

    /// Un cambio que el servidor no acepta se queda esperando; los demás suben y lo nuevo llega.
    func testARefusedChangeDoesNotStopTheOthers() async {
        let fake = SyncFake(), store = makeStore(fake), user = UUID(), start = Date().addingTimeInterval(3600)
        store.applyAuthChange(accessToken: "token", userId: user)
        await store.fetchRemoteAndMerge()
        fake.refusedTitles = ["Rechazado"]
        fake.events = [RemoteFocusEvent(local: FocusEvent(title: "De otro iPhone", startTime: start), userId: user)]
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Rechazado", startTime: start)))
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Cena", startTime: start)))
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.syncState, .idle)
        XCTAssertTrue(fake.uploadedTitles.contains("Cena"))
        XCTAssertEqual(Set(store.events.map(\.title)), ["Rechazado", "Cena", "De otro iPhone"])
        XCTAssertEqual(store.pendingSyncCount, 1)
        // Cuando el servidor ya lo acepta, sube solo en la vuelta siguiente.
        fake.refusedTitles = []
        await store.fetchRemoteAndMerge()
        XCTAssertEqual(store.pendingSyncCount, 0)
        XCTAssertTrue(fake.uploadedTitles.contains("Rechazado"))
    }

    /// Lo que está en el iPhone es su día: una conexión mala no lo tapa con un error.
    func testABadConnectionDoesNotReplaceTheDayThatIsAlreadyHere() async {
        let fake = SyncFake(), store = makeStore(fake)
        fake.offline = true
        store.applyAuthChange(accessToken: "token", userId: UUID())
        await store.fetchRemoteAndMerge()
        XCTAssertFalse(store.hasAccountDay)
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Dentista", startTime: Date().addingTimeInterval(90_000))))
        XCTAssertTrue(store.hasAccountDay)
        guard case .error(let message) = store.syncState else { return XCTFail("debía fallar") }
        XCTAssertFalse(message.contains("servidor"))
        // Una cuenta vacía que alguna vez se leyó completa también es su día.
        let other = makeStore(fake)
        fake.offline = false
        other.applyAuthChange(accessToken: "token", userId: UUID())
        await other.fetchRemoteAndMerge()
        other.lastSyncAt = nil
        XCTAssertTrue(other.events.isEmpty && other.tasks.isEmpty)
        XCTAssertTrue(other.hasAccountDay)
    }

    #if DEBUG
    /// Una prueba en la cuenta real que se cortó: al abrir Focus otra vez se va lo
    /// suyo y queda todo lo que la persona hizo antes y después.
    func testAnInterruptedLabRunOnlyRemovesWhatItWrote() throws {
        let store = makeStore(SyncFake()), start = Date()
        func say(_ text: String, _ reply: String) {
            store.novaMessages += [NovaMessage(role: .user, content: text), NovaMessage(role: .nova, content: reply)]
        }
        let mine = FocusEvent(title: "Clases", startTime: start.addingTimeInterval(3600))
        let deletedLater = FocusEvent(title: "Trabajar", startTime: start.addingTimeInterval(7200))
        [mine, deletedLater].forEach { XCTAssertTrue(store.addEvent($0)) }
        say("tengo clases", "Listo.")
        let known = NovaMemory(category: .preference, key: "cafe", value: "Toma café", updatedAt: start)
        XCTAssertTrue(FocusLocalStore.saveSync([known], forKey: .novaMemories))
        let snapshot = store.labSnapshot(), before = store.novaMessages

        var touched = Set<UUID>()
        store.onLocalWrite = { touched.insert($0) }
        let test = FocusEvent(title: "Sacar la ropa", startTime: start.addingTimeInterval(180))
        XCTAssertTrue(store.addEvent(test))
        store.onLocalWrite = nil
        XCTAssertEqual(touched, [test.id])
        say("sacar la ropa en 3 minutos", "Listo, te aviso.")
        let learned = NovaMemory(category: .preference, key: "ropa", value: "Lava los martes", updatedAt: start.addingTimeInterval(1))

        // Lo que la persona hizo después de que se cortó.
        let later = FocusEvent(title: "Cena", startTime: start.addingTimeInterval(9000))
        XCTAssertTrue(store.addEvent(later))
        XCTAssertTrue(store.deleteEvent(deletedLater.id))
        say("tengo una cena", "Listo, Cena.")
        let newer = NovaMemory(category: .preference, key: "cena", value: "Cena tarde", updatedAt: start.addingTimeInterval(60))
        XCTAssertTrue(FocusLocalStore.saveSync([known, learned, newer], forKey: .novaMemories))
        let after = store.novaMessages.suffix(2)

        store.labUndo(snapshot, touched: touched, said: ["sacar la ropa en 3 minutos"], until: start.addingTimeInterval(30))
        XCTAssertEqual(store.events.map(\.title), ["Clases", "Cena"])
        XCTAssertEqual(store.novaMessages, before + after)
        XCTAssertEqual(FocusLocalStore.load([NovaMemory].self, forKey: .novaMemories)?.map(\.key), ["cafe", "cena"])
    }
    #endif

    private func makeStore(_ fake: SyncFake) -> FocusDataStore {
        FocusDataStore(syncTransport: fake.transport, restoreAccount: false, schedulesNotifications: false)
    }
}

@MainActor
private final class SyncFake {
    var events: [RemoteFocusEvent] = []
    var tasks: [RemoteFocusTask] = []
    var offline = false
    var refusedTitles: Set<String> = []
    var enforceGlobalOwners = false
    var uploadedTitles: [String] = []
    var beforeEventUpload: (() async -> Void)?
    var beforeEventFetch: ((String) async -> Void)?

    var transport: FocusSyncTransport {
        FocusSyncTransport(
            fetchEvents: { [self] _, userID in
                if offline { throw SupabaseSyncError.network("offline") }
                await beforeEventFetch?(userID)
                return events.filter { $0.userId.uuidString == userID }
            },
            fetchTasks: { [self] _, userID in
                if offline { throw SupabaseSyncError.network("offline") }
                return tasks.filter { $0.userId.uuidString == userID }
            },
            upsertEvent: { [self] row, _ in
                if offline { throw SupabaseSyncError.network("offline") }
                if refusedTitles.contains(row.title) { throw SupabaseSyncError.server(400, "") }
                if enforceGlobalOwners, let existing = events.first(where: { $0.id == row.id }), existing.userId != row.userId {
                    throw SupabaseSyncError.rlsRejected
                }
                uploadedTitles.append(row.title)
                await beforeEventUpload?()
                events.removeAll { $0.id == row.id }
                events.append(row)
            },
            upsertTask: { [self] row, _ in
                if offline { throw SupabaseSyncError.network("offline") }
                if enforceGlobalOwners, let existing = tasks.first(where: { $0.id == row.id }), existing.userId != row.userId {
                    throw SupabaseSyncError.rlsRejected
                }
                tasks.removeAll { $0.id == row.id }
                tasks.append(row)
            },
            deleteEvent: { [self] id, _ in
                if offline { throw SupabaseSyncError.network("offline") }
                events.removeAll { $0.id == id }
            },
            deleteTask: { [self] id, _ in
                if offline { throw SupabaseSyncError.network("offline") }
                tasks.removeAll { $0.id == id }
            }
        )
    }
}
