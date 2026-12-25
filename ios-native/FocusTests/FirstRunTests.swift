import XCTest
@testable import Focus

/// Primera entrada a Focus: la lista de primeros pasos y la salida para quien
/// escribe sin cuenta. Nada de esto llama a un modelo ni pide permisos.
@MainActor
final class FirstRunTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("FirstRun-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore() -> FocusDataStore {
        FocusDataStore(restoreAccount: false, schedulesNotifications: false)
    }

    // MARK: - Lista de primeros pasos

    func testGuestSeesFourStepsAndStartsWithTheCapture() {
        let steps = FirstSteps(hasSavedSomething: false, calendarConnected: false, remindersReady: false, hasAccount: false)

        XCTAssertEqual(steps.steps, [.capture, .calendar, .reminders, .account])
        XCTAssertEqual(steps.completedCount, 0)
        XCTAssertEqual(steps.next, .capture)
        XCTAssertFalse(steps.isComplete)
    }

    func testAccountIsNotAStepForSomeoneWhoAlreadyHasOne() {
        let steps = FirstSteps(hasSavedSomething: false, calendarConnected: false, remindersReady: false, hasAccount: true)

        XCTAssertEqual(steps.steps, [.capture, .calendar, .reminders])
        XCTAssertFalse(steps.steps.contains(.account))
    }

    func testStepsAreCheckedFromRealStateInAnyOrder() {
        // Dio los permisos antes de guardar algo: lo primero sigue pendiente.
        let steps = FirstSteps(hasSavedSomething: false, calendarConnected: true, remindersReady: true, hasAccount: true)
        XCTAssertEqual(steps.completedCount, 2)
        XCTAssertEqual(steps.next, .capture)
        XCTAssertTrue(steps.isDone(.calendar))
        XCTAssertTrue(steps.isDone(.reminders))
        XCTAssertFalse(steps.isDone(.capture))

        let afterSaving = FirstSteps(hasSavedSomething: true, calendarConnected: false, remindersReady: true, hasAccount: true)
        XCTAssertEqual(afterSaving.next, .calendar)
        XCTAssertFalse(afterSaving.isComplete)
    }

    func testListCompletesWithAccountAndNeverWithoutIt() {
        let withAccount = FirstSteps(hasSavedSomething: true, calendarConnected: true, remindersReady: true, hasAccount: true)
        XCTAssertTrue(withAccount.isComplete)
        XCTAssertNil(withAccount.next)
        XCTAssertEqual(withAccount.completedCount, 3)

        // Sin cuenta siempre queda un paso: es lo que enciende la conversación.
        let guest = FirstSteps(hasSavedSomething: true, calendarConnected: true, remindersReady: true, hasAccount: false)
        XCTAssertFalse(guest.isComplete)
        XCTAssertEqual(guest.next, .account)
        XCTAssertEqual(guest.completedCount, 3)
        XCTAssertFalse(guest.isDone(.account))
    }

    func testNameIsAStepOnlyWhenFocusCannotNameThePersonYet() {
        let unknown = FirstSteps(hasSavedSomething: true, calendarConnected: false, remindersReady: false, hasAccount: true,
                                 asksName: true, nameAnswered: false)
        XCTAssertEqual(unknown.steps, [.capture, .name, .calendar, .reminders], "Después de guardar lo primero")
        XCTAssertEqual(unknown.next, .name)
        XCTAssertFalse(unknown.isDone(.name))

        // Un nombre o «prefiero que no» tachan el paso; no desaparece de la lista.
        let answered = FirstSteps(hasSavedSomething: true, calendarConnected: false, remindersReady: false, hasAccount: true,
                                  asksName: true, nameAnswered: true)
        XCTAssertEqual(answered.steps.count, 4)
        XCTAssertTrue(answered.isDone(.name))
        XCTAssertEqual(answered.next, .calendar)
        XCTAssertEqual(answered.completedCount, 2)

        // Si la cuenta ya trae un nombre, no se pregunta.
        let named = FirstSteps(hasSavedSomething: true, calendarConnected: false, remindersReady: false, hasAccount: true,
                               asksName: false, nameAnswered: true)
        XCTAssertFalse(named.steps.contains(.name))
        XCTAssertEqual(named.completedCount, 1)

        let guest = FirstSteps(hasSavedSomething: false, calendarConnected: false, remindersReady: false, hasAccount: false,
                               asksName: true, nameAnswered: false)
        XCTAssertEqual(guest.steps, [.capture, .name, .calendar, .reminders, .account])
        XCTAssertEqual(guest.next, .capture)
    }

    /// Conocerla va después del nombre, se cumple con tres temas y no se ofrece con la memoria apagada.
    func testAnsweringAFewQuestionsIsAStep() {
        func steps(_ topics: Int?) -> FirstSteps {
            FirstSteps(hasSavedSomething: true, calendarConnected: true, remindersReady: true, hasAccount: true,
                       asksName: true, nameAnswered: true, topicsAnswered: topics)
        }
        XCTAssertEqual(steps(0).steps.prefix(3), [.capture, .name, .know])
        XCTAssertFalse(steps(2).isComplete)
        XCTAssertTrue(steps(3).isComplete)
        XCTAssertFalse(steps(nil).steps.contains(.know))
        XCTAssertTrue(steps(nil).isComplete)
    }

    /// Quien recién llega no vio pasar las novedades: las tiene ahí, antes de crear la cuenta.
    func testSeeingEverythingFocusDoesIsAStep() {
        func steps(_ seen: Bool?, account: Bool = true) -> FirstSteps {
            FirstSteps(hasSavedSomething: true, calendarConnected: true, remindersReady: true, hasAccount: account, tourSeen: seen)
        }
        XCTAssertEqual(steps(false).steps, [.capture, .calendar, .reminders, .tour])
        XCTAssertEqual(steps(false).next, .tour)
        XCTAssertFalse(steps(false).isComplete)
        XCTAssertTrue(steps(true).isComplete)
        XCTAssertEqual(steps(true, account: false).steps.suffix(2), [.tour, .account])
        XCTAssertFalse(steps(nil).steps.contains(.tour))
    }

    func testActivatingShowsTheListAgainEvenIfItWasHidden() throws {
        let suite = "FirstRunTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: FirstStepsStorage.hiddenKey)

        FirstStepsStorage.activate(in: defaults)

        XCTAssertTrue(defaults.bool(forKey: FirstStepsStorage.activeKey))
        XCTAssertFalse(defaults.bool(forKey: FirstStepsStorage.hiddenKey))
    }

    func testExamplesAreCompleteSentencesInNeutralSpanish() {
        XCTAssertEqual(FocusExamples.prompts.count, 3)
        for prompt in FocusExamples.prompts {
            XCTAssertFalse(prompt.isEmpty)
            XCTAssertNil(prompt.range(of: #"\b(vos|tenés|sos|querés|podés|acordate|avisame)\b"#,
                                      options: [.regularExpression, .caseInsensitive]), prompt)
        }
    }

    // MARK: - Escribir sin cuenta

    func testSendingWithoutAccountOffersAWayOutInsteadOfAnError() {
        let store = makeStore()
        XCTAssertNil(store.syncCredentials)

        store.sendNovaMessage("  Mañana tengo fútbol a las 8  ")

        XCTAssertEqual(store.novaAccountGateText, "Mañana tengo fútbol a las 8")
        XCTAssertNil(store.novaErrorMessage, "No es un error: no hay nada que reintentar")
        XCTAssertEqual(store.novaLastFailedInput, "Mañana tengo fútbol a las 8", "El borrador se conserva en el campo")
        XCTAssertFalse(store.isNovaTyping)
        XCTAssertTrue(store.novaMessages.isEmpty, "Lo que no se envió no queda en el historial")
        XCTAssertTrue(store.tasks.isEmpty, "Nada se interpreta ni se guarda en el iPhone por su cuenta")
        XCTAssertTrue(store.events.isEmpty)
    }

    func testGateTextCanBeSavedAsItIsAsATask() throws {
        let store = makeStore()
        store.sendNovaMessage("Comprar canilleras")

        XCTAssertTrue(store.saveAccountGateTextAsTask())

        let task = try XCTUnwrap(store.tasks.first)
        XCTAssertEqual(store.tasks.count, 1)
        XCTAssertEqual(task.title, "Comprar canilleras")
        XCTAssertNil(task.notes)
        XCTAssertNil(task.dueDate, "Se guarda tal cual: sin fecha ni hora inventadas")
        XCTAssertNil(task.dueTime)
        XCTAssertEqual(task.category, .algunDia, "Como una tarea creada a mano sin fecha")
        XCTAssertFalse(task.done)
        XCTAssertNil(store.novaAccountGateText)
        XCTAssertNil(store.novaLastFailedInput, "El borrador ya tiene su lugar y se limpia")
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertFalse(store.saveAccountGateTextAsTask(), "Sin texto pendiente no hay nada que guardar")
        XCTAssertEqual(store.tasks.count, 1)
    }

    func testLongGateTextKeepsEverythingInTheNotes() throws {
        let store = makeStore()
        let long = "Mañana tengo que ir al banco temprano, después pasar a buscar a mi hermano al colegio, "
            + "comprar las cosas para el asado del sábado y llamar al dentista para cambiar la hora de la próxima semana"
        XCTAssertGreaterThan(long.count, 140)
        store.sendNovaMessage(long)

        XCTAssertTrue(store.saveAccountGateTextAsTask())

        let task = try XCTUnwrap(store.tasks.first)
        XCTAssertEqual(task.title, String(long.prefix(140)).trimmingCharacters(in: .whitespaces) + "…")
        XCTAssertEqual(task.notes, long)
    }

    func testMultilineGateTextBecomesASingleLineTitle() throws {
        let store = makeStore()
        store.sendNovaMessage("Comprar pan\nLlamar a Sofía")

        XCTAssertTrue(store.saveAccountGateTextAsTask())

        XCTAssertEqual(store.tasks.first?.title, "Comprar pan Llamar a Sofía")
    }

    /// «Listo» en el título de una tarea o un evento cierra el teclado sin dejar un
    /// renglón invisible, también si iOS corrige la última palabra al tocarlo.
    func testDoneInATitleClosesTheKeyboardWithoutAddingALine() {
        XCTAssertNil(TitleText.settle("Comprar pan", previous: "Comprar pa"))
        for (value, previous, text, done) in [
            ("Comprar pan\n", "Comprar pan", "Comprar pan", true),
            ("Comprar\n pan", "Comprar pan", "Comprar pan", true),
            ("Comprar pan\n", "Comprar oan", "Comprar pan", true),
            ("\n", "", "", true),
            // iOS también corrige quitando una letra de más.
            ("Dentista\n", "Dentistaa", "Dentista", true),
            ("Comprar pan\n y leche", "Comprar pann y leche", "Comprar pan y leche", true),
            ("Comprar pan\n", "Comprar pan integral", "Comprar pan integral", true),
            // Con «Ana», «con » o todo seleccionado, el salto se llevaba lo seleccionado.
            ("Reunión con \n", "Reunión con Ana", "Reunión con Ana", true),
            ("Reunión \nAna", "Reunión con Ana", "Reunión con Ana", true),
            ("\n", "Reunión con Ana", "Reunión con Ana", true),
            ("Comprar pan\ny leche", "", "Comprar pan y leche", false),
            ("Comprar pan\r\n\r\ny leche\n", "", "Comprar pan y leche", false)
        ] {
            let title = TitleText.settle(value, previous: previous)
            XCTAssertEqual(title?.text, text, value)
            XCTAssertEqual(title?.done, done, value)
        }
    }

    /// Poner primero el término y después el inicio corría el término y apagaba «Guardar».
    func testMovingTheStartKeepsTheLengthOnlyWhenThereWasOne() {
        let day = Calendar.current.startOfDay(for: Date())
        func at(_ hour: Double) -> Date { day.addingTimeInterval(hour * 3_600) }
        XCTAssertEqual(NuevoEventoSheet.end(at(10), whenStartMovesFrom: at(9), to: at(18)), at(19))
        XCTAssertEqual(NuevoEventoSheet.end(at(8), whenStartMovesFrom: at(9), to: at(7)), at(8), "Eligió de 7 a 8")
        XCTAssertEqual(NuevoEventoSheet.end(at(9), whenStartMovesFrom: at(9), to: at(8)), at(9))
    }

    func testTheHintInSettingsSaysWhatReallyAlerts() {
        var settings = AppSettings.defaults
        XCTAssertTrue(AlertSettings.alertsHint(for: settings, denied: false).hasPrefix("Toda actividad con hora te avisa;"))
        XCTAssertTrue(AlertSettings.alertsHint(for: settings, denied: true).hasPrefix("Cuando permitas las notificaciones,"))
        settings.remindersEnabled = false
        XCTAssertTrue(AlertSettings.alertsHint(for: settings, denied: false).contains("solo te avisa lo que pidas como alarma"))
    }

    func testClosingTheGateKeepsTheDraft() {
        let store = makeStore()
        store.sendNovaMessage("Estudiar economía")

        store.dismissAccountGate()

        XCTAssertNil(store.novaAccountGateText)
        XCTAssertEqual(store.novaLastFailedInput, "Estudiar economía")
        XCTAssertTrue(store.tasks.isEmpty)
    }

    func testSendingAgainReplacesTheGateText() {
        let store = makeStore()
        store.sendNovaMessage("Primera idea")
        store.sendNovaMessage("Segunda idea")

        XCTAssertEqual(store.novaAccountGateText, "Segunda idea")
        XCTAssertTrue(store.novaMessages.isEmpty)
    }

    // MARK: - El borrador acompaña a quien crea su cuenta

    func testDraftTravelsFromGuestToTheNewAccountOnlyWhenAsked() {
        let store = makeStore()
        store.sendNovaMessage("Mañana tengo fútbol a las 8")
        XCTAssertNil(store.carriedDraft, "Sin tocar «Crear cuenta» nada cruza a otra cuenta")

        store.holdAccountGateDraftForSignIn()
        XCTAssertEqual(store.carriedDraft, "Mañana tengo fútbol a las 8")

        // Inicia sesión: cambia la partición local, la tarjeta se cierra y el
        // borrador sigue disponible para el campo de Hoy.
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        defer { store.applyAuthChange(accessToken: nil, userId: nil) }
        XCTAssertNil(store.novaAccountGateText)
        XCTAssertNil(store.novaLastFailedInput)
        XCTAssertEqual(store.carriedDraft, "Mañana tengo fútbol a las 8")
    }

    func testBirthdaysTravelWithWhoCreatesTheAccount() {
        let store = makeStore()
        XCTAssertNotNil(store.saveBirthday(Birthday(name: "Ana", month: 1, day: 12, relation: "hermana")))
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertTrue(store.birthdayBook.people.isEmpty, "Quien entra sin haberlo pedido desde aquí puede ser otra persona")
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertEqual(store.birthdayBook.people.map(\.name), ["Ana"])

        store.holdDraftsForSignIn()
        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertEqual(store.birthdayBook.people.map(\.name), ["Ana"])
        store.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertTrue(store.birthdayBook.people.isEmpty, "Se fueron con su cuenta")
    }

    func testCarriedDraftDoesNotReachASecondAccount() {
        let store = makeStore()
        store.sendNovaMessage("Idea privada")
        store.holdAccountGateDraftForSignIn()

        store.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertEqual(store.carriedDraft, "Idea privada")
        store.applyAuthChange(accessToken: nil, userId: nil)

        XCTAssertNil(store.carriedDraft, "Sobrevive solo al cambio hacia la cuenta que se estaba creando")
    }

    func testCarriedDraftIsForgottenOnceEditedOrSent() {
        let store = makeStore()
        store.sendNovaMessage("Idea")
        store.holdAccountGateDraftForSignIn()
        store.forgetCarriedDraft()
        XCTAssertNil(store.carriedDraft)

        store.sendNovaMessage("Idea nueva")
        store.holdAccountGateDraftForSignIn()
        XCTAssertEqual(store.carriedDraft, "Idea nueva")
        store.sendNovaMessage("Otra cosa")
        XCTAssertNil(store.carriedDraft, "Un envío nuevo deja atrás el borrador anterior")
    }

    func testReturningWithoutAccountKeepsTheDraftAvailable() {
        let store = makeStore()
        store.sendNovaMessage("Idea")
        store.holdAccountGateDraftForSignIn()

        // Sale a iniciar sesión y vuelve sin cuenta: no hay cambio de partición.
        store.applyAuthChange(accessToken: nil, userId: nil)

        XCTAssertEqual(store.carriedDraft, "Idea")
    }
}
