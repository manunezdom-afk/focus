import XCTest
import UserNotifications
@testable import Focus

@MainActor
final class DayNotesTests: XCTestCase {
    private var directory: URL!
    private let account = UUID()

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func moments(_ events: [FocusEvent] = [], notes: [DayNote] = [], at now: Date, perDay: Int = 3) -> [DayNotePlanner.Moment] {
        DayNotePlanner.moments(events: events, notes: notes, now: now, perDay: perDay, calendar: calendar)
    }

    private func written(_ at: Date, _ status: DayNote.Status = .read) -> DayNote {
        DayNote(id: UUID(), at: at, text: "¿Cómo va el portafolio?", kind: "seguimiento", status: status)
    }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayNotes-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        NovaAIConsent.revoke()
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Momentos

    func testMomentsCoverTodayAndTomorrowInsideTheDay() {
        let found = moments(notes: [written(date(8, 12))], at: date(10, 8))
        XCTAssertEqual(found.filter { calendar.isDate($0.at, inSameDayAs: date(10)) }.count, 3)
        XCTAssertEqual(found.filter { calendar.isDate($0.at, inSameDayAs: date(11)) }.count, 3)
        XCTAssertTrue(found.allSatisfy { (10...21).contains(calendar.component(.hour, from: $0.at)) })
        XCTAssertEqual(Set(found.map(\.id)).count, found.count)
    }

    func testTheFirstMessageArrivesSoonAfterTurningItOnButNeverAtNight() {
        let first = moments(at: date(10, 13)).first
        XCTAssertEqual(first?.at, date(10, 13, 3))
        XCTAssertEqual(first?.isFirst, true)
        XCTAssertFalse(moments(notes: [written(date(9, 11))], at: date(10, 13)).contains { $0.isFirst })
        XCTAssertTrue(moments(at: date(10, 23)).allSatisfy { calendar.isDate($0.at, inSameDayAs: date(11)) })
    }

    func testMomentsAvoidActivitiesAndRemindersAndFollowWhatHappensOnce() throws {
        let interview = FocusEvent(title: "Entrevista", startTime: date(10, 10), endTime: date(10, 12, 30), reminderOffsets: [30])
        let call = FocusEvent(title: "Llamar", startTime: date(10, 15, 40), section: .reminder, isReminder: true)
        let found = moments([interview, call], notes: [written(date(8, 12))], at: date(10, 8)).filter { calendar.isDate($0.at, inSameDayAs: date(10)) }
        XCTAssertEqual(found.first { $0.afterEventID == interview.id }?.at, date(10, 12, 45))
        for moment in found {
            XCTAssertFalse(moment.at > date(10, 9, 40) && moment.at < date(10, 12, 40))
            XCTAssertGreaterThanOrEqual(abs(moment.at.timeIntervalSince(date(10, 15, 40))), 15 * 60)
        }
        // De llegar a la casa no hay nada que contar; de salir a correr, sí.
        for (title, isTold) in [("Llegar a la casa", false), ("Salir a correr", true)] {
            let own = FocusEvent(title: title, startTime: date(10, 17), endTime: date(10, 17, 5), inferredDuration: true)
            XCTAssertEqual(moments([own], notes: [written(date(8, 12))], at: date(10, 8)).contains { $0.afterEventID == own.id }, isTold, title)
        }
        // Lo que hace todas las semanas no es noticia.
        let gym = [-14, -7, 0].map { FocusEvent(title: "Gimnasio", startTime: date(17 + $0, 11), endTime: date(17 + $0, 12)) }
        XCTAssertTrue(moments(gym, notes: [written(date(8, 12))], at: date(17, 8)).allSatisfy { $0.afterEventID == nil })
    }

    func testTheDailyLimitCountsWhatWasAlreadyWritten() {
        XCTAssertTrue(moments(notes: [written(date(10, 11))], at: date(10, 13), perDay: 1).allSatisfy { calendar.isDate($0.at, inSameDayAs: date(11)) })
    }

    func testAcceptedNotesAreSpacedLimitedAndTiedToTheirActivity() throws {
        let match = FocusEvent(title: "Partido", startTime: date(10, 10), endTime: date(10, 11))
        let slots = [DayNotePlanner.Moment(id: "m1", at: date(10, 10, 45)), .init(id: "m2", at: date(10, 11, 15), afterEventID: match.id),
                     .init(id: "m3", at: date(10, 16)), .init(id: "m4", at: date(10, 20, 30))]
        func draft(_ moment: String, _ kind: String, _ event: UUID? = nil, _ text: String = "¿Cómo estuvo todo por allá?") -> DayNoteDraft {
            DayNoteDraft(moment: moment, kind: kind, text: text, eventId: event?.uuidString)
        }
        func accept(_ drafts: [DayNoteDraft], perDay: Int = 3) -> [DayNote] {
            DayNotePlanner.accept(drafts, moments: slots, events: [match], notes: [], now: date(10, 8), perDay: perDay, calendar: calendar)
        }
        // El de la actividad gana al que caía media hora antes.
        XCTAssertEqual(accept([draft("m1", "idea"), draft("m2", "seguimiento", match.id), draft("m3", "oferta")]).map(\.at), [date(10, 11, 15), date(10, 16)])
        XCTAssertEqual(accept([draft("m2", "seguimiento", match.id), draft("m3", "oferta")], perDay: 1).map(\.eventID), [match.id])
        XCTAssertTrue(accept([draft("m9", "oferta"), draft("m3", "oferta", UUID()), draft("m4", "idea", nil, "Listo, agendé tu partido.")]).isEmpty)

        let note = try XCTUnwrap(accept([draft("m2", "seguimiento", match.id)]).first)
        XCTAssertTrue(note.stillApplies(to: [match]))
        var moved = match; moved.startTime = date(10, 12)
        XCTAssertFalse(note.stillApplies(to: [moved]))
        XCTAssertFalse(note.stillApplies(to: []))
    }

    func testAsksOnceADayAndAgainOnlyIfThePersonToldSomethingNew() {
        var book = DayNoteBook()
        func may(_ now: Date, last: Date? = nil) -> Bool { book.mayAsk(now: now, lastUserMessage: last, calendar: calendar) }
        XCTAssertTrue(may(date(10, 8)))
        book.failedAt = [date(10, 8)]
        XCTAssertFalse(may(date(10, 8, 10))); XCTAssertTrue(may(date(10, 8, 40)))
        book = DayNoteBook(askedAt: [date(10, 8)])
        XCTAssertFalse(may(date(10, 14))); XCTAssertFalse(may(date(10, 9), last: date(10, 8, 30)))
        XCTAssertTrue(may(date(10, 14), last: date(10, 13)))
        book.askedAt.append(date(10, 14))
        XCTAssertFalse(may(date(10, 20), last: date(10, 19))); XCTAssertTrue(may(date(11, 8)))
    }

    // MARK: - En la app

    private func makeStore(_ answer: @escaping (NovaService.DayNotesRequest) async throws -> [DayNoteDraft] = { _ in [] }) -> FocusDataStore {
        let store = FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in }, deleteEvent: { _, _ in }, deleteTask: { _, _ in }), restoreAccount: false, schedulesNotifications: false, dayNotesTransport: answer)
        // El permiso es de la cuenta que la tienda deja activa.
        NovaAIConsent.grant()
        return store
    }

    func testNothingIsSentUntilThePersonAccepts() async {
        var asked = 0
        let store = makeStore { _ in asked += 1; return [] }
        store.syncCredentials = .init(accessToken: "token", userId: account)
        store.refreshDayNotes(now: date(10, 8), calendar: calendar)
        await Task.yield()
        XCTAssertEqual(asked, 0)
        XCTAssertFalse(store.dayNotesOn)
        XCTAssertFalse(store.offersDayNotes)
        store.novaMessages = [NovaMessage(role: .user, content: "Hola")]
        XCTAssertTrue(store.offersDayNotes)
        NovaAIConsent.revoke()
        let enabled = await store.setDayNotesEnabled(true)
        XCTAssertFalse(enabled)
    }

    /// La hoja del permiso de IA lo dice: al aceptar, Focus empieza a escribir.
    func testAcceptingTheAIPermissionTurnsThemOnUnlessThePersonHadTurnedThemOff() {
        NovaAIConsent.revoke()
        let store = makeStore()
        XCTAssertFalse(store.dayNotesOn)
        store.grantAIConsent()
        XCTAssertTrue(NovaAIConsent.granted)
        XCTAssertTrue(store.dayNotesOn)
        XCTAssertFalse(store.offersDayNotes)
        store.updateSettings { $0.dayNotesEnabled = false }
        store.grantAIConsent()
        XCTAssertFalse(store.dayNotesOn)
    }

    /// Lo que averiguó en internet se guarda y se muestra con su página; sin página segura no se cuenta.
    func testWhatFocusFoundKeepsItsSourceAndGoesFirst() throws {
        let slots = [DayNotePlanner.Moment(id: "m1", at: date(10, 10, 45)), .init(id: "m2", at: date(10, 11, 15))]
        func draft(_ moment: String, _ url: String?) -> DayNoteDraft {
            DayNoteDraft(moment: moment, kind: url == nil ? "idea" : "hallazgo", text: "Corre 4 km el martes y 3,2 km el jueves.", eventId: nil,
                         source: url.map { WebSource(title: "Hal Higdon", url: $0) })
        }
        func accept(_ drafts: [DayNoteDraft]) -> [DayNote] {
            DayNotePlanner.accept(drafts, moments: slots, events: [], notes: [], now: date(10, 8), perDay: 1, calendar: calendar)
        }
        let note = try XCTUnwrap(accept([draft("m1", nil), draft("m2", "https://www.halhigdon.com/10k")]).first)
        XCTAssertEqual(note.source?.link?.host, "www.halhigdon.com")
        for unsafe in ["http://sitio.cl/plan", "javascript:alert(1)", "focus://borrar", "https://localhost", ""] {
            XCTAssertTrue(accept([draft("m2", unsafe)]).isEmpty, unsafe)
        }
        let answer = Data(#"{"moment":"m1","kind":"oferta","text":"Hola","eventId":null}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(DayNoteDraft.self, from: answer).source, "Un mensaje sin investigar sigue llegando")

        let store = makeStore()
        store.updateSettings { $0.dayNotesEnabled = true }
        store.receiveDayNotes([draft("m2", "https://www.halhigdon.com/10k")], moments: slots, now: date(10, 8), calendar: calendar)
        store.writeDueDayNotes(now: date(10, 11, 20))
        let message = try XCTUnwrap(store.novaMessages.last)
        XCTAssertEqual(message.source?.title, "Hal Higdon")
        XCTAssertEqual(try JSONDecoder().decode(NovaMessage.self, from: JSONEncoder().encode(message)).source, message.source)
    }

    func testTheDayIsPreparedOnceAndTheMessageEntersTheConversationAtItsTime() async throws {
        var requests: [NovaService.DayNotesRequest] = []
        let store = makeStore { request in
            requests.append(request)
            return [DayNoteDraft(moment: request.moments[1].id, kind: "conocer", text: "¿Qué tema te da curiosidad últimamente?", eventId: nil)]
        }
        store.syncCredentials = .init(accessToken: "token", userId: account)
        store.updateSettings { $0.dayNotesEnabled = true }
        store.novaMessages = [NovaMessage(role: .user, content: "mañana tengo entrevista", timestamp: date(9, 20))]
        store.refreshDayNotes(now: date(10, 8), calendar: calendar)
        store.refreshDayNotes(now: date(10, 8), calendar: calendar)
        for _ in 0..<50 where store.dayNotes.askedAt.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.history.first?.at, date(9, 20))
        let note = try XCTUnwrap(store.dayNotes.notes.first)
        XCTAssertEqual(note.status, .scheduled)

        store.writeDueDayNotes(now: note.at.addingTimeInterval(-60))
        XCTAssertEqual(store.novaMessages.count, 1)
        store.writeDueDayNotes(now: note.at)
        store.writeDueDayNotes(now: note.at.addingTimeInterval(60))
        XCTAssertEqual(store.novaMessages.map(\.id).last, note.id)
        XCTAssertEqual(store.novaMessages.count, 2)
        NovaResponder.testReferenceDate = note.at.addingTimeInterval(60)
        XCTAssertEqual(store.unreadDayNote?.id, note.id)
        XCTAssertEqual(store.noteForToday()?.id, note.id)
        XCTAssertNil(store.homeReply, "Hoy muestra el mensaje una sola vez")
        XCTAssertEqual(store.newDayNote?.id, note.id)
        store.deskSight = .desk
        XCTAssertNotNil(store.unreadDayNote, "En la portada se ve solo el comienzo")
        store.deskSight = .findings
        XCTAssertNil(store.unreadDayNote)
    }

    /// Hoy muestra solo lo de hoy: un mensaje sobre otro día espera en la pestaña Focus.
    func testAMessageAboutAnotherDayIsNotShownInHoy() {
        // El 10 de marzo de 2026 es martes.
        for text in ["¿Cómo te fue en la entrevista?", "Esta mañana tuviste clases temprano. ¿Cómo estuvo?", "Este martes juegas a las 21:00.",
                     "Hoy, 10 de marzo, abren la feria del libro.", "Te queda una mañana entera para leer."] {
            XCTAssertFalse(DayNote.namesAnotherDay(text, today: date(10, 9), calendar: calendar), text)
        }
        for text in ["¿Quién es Ana, con la que almuerzas el jueves?", "Mañana tienes prueba. ¿Repasamos?", "Pasado mañana es feriado.", "La feria abre el 31 de diciembre.",
                     "El concierto es el 10 de abril.", "Este fin de semana hay feria.", "Los sábados entrenas temprano.", "La próxima semana empiezas."] {
            XCTAssertTrue(DayNote.namesAnotherDay(text, today: date(10, 9), calendar: calendar), text)
        }
        func isAboutToday(event: Date? = nil, page: String? = nil) -> Bool {
            DayNote(id: UUID(), at: date(10, 9), text: "Hay entradas a la venta.", kind: "tema", eventStart: event,
                    source: WebSource(title: "Página", url: "https://example.com", date: page)).isAbout(date(10, 9), calendar: calendar)
        }
        XCTAssertTrue(isAboutToday())
        XCTAssertTrue(isAboutToday(event: date(10, 18), page: "2026-03-10"))
        XCTAssertFalse(isAboutToday(event: date(11, 18)))
        XCTAssertFalse(isAboutToday(page: "2026-03-13"))
    }

    func testAMessageWaitsForAnOpenQuestionUnlessItsAlertWasTapped() {
        let store = makeStore()
        store.updateSettings { $0.dayNotesEnabled = true }
        let moment = DayNotePlanner.Moment(id: "m1", at: date(10, 11))
        store.receiveDayNotes([DayNoteDraft(moment: "m1", kind: "oferta", text: "La película análoga crea primero un negativo.", eventId: nil)],
                              moments: [moment], now: date(10, 8), calendar: calendar)
        store.novaMessages = [NovaMessage(role: .nova, content: "¿A qué hora es?", timestamp: date(10, 10, 58))]
        store.writeDueDayNotes(now: date(10, 11, 1))
        XCTAssertEqual(store.novaMessages.count, 1)
        store.openDayNote(store.dayNotes.notes[0].id)
        XCTAssertEqual(store.novaMessages.count, 2)
        XCTAssertEqual(store.dayNotes.notes[0].status, .read)
    }

    /// Los trucos que un build anterior dejó preparados no llegan al actualizar, y el que estaba en Hoy sale.
    func testTheAdviceAnOlderBuildLeftReadyNeverArrives() {
        func note(_ kind: String, _ at: Date, _ status: DayNote.Status) -> DayNote { DayNote(id: UUID(), at: at, text: "Uno de \(kind)", kind: kind, status: status) }
        let old = note("dato", date(9, 11), .read), shown = note("dato", date(10, 11), .unread), cheer = note("animo", date(10, 16), .scheduled)
        let offer = note("oferta", date(11, 11), .scheduled), tip = note("dato", date(11, 16), .scheduled), question = note("conocer", date(10, 12), .unread)
        XCTAssertTrue(FocusLocalStore.saveSync(DayNoteBook(notes: [old, shown, question, cheer, offer, tip]), forKey: .dayNotes))
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertEqual(store.dayNotes.notes.map(\.id), [old.id, shown.id, question.id, offer.id])
        XCTAssertEqual(store.dayNotes.notes.map(\.status), [.read, .read, .unread, .scheduled])
    }

    private func storeWithAMessage(at time: Date) -> FocusDataStore {
        let store = makeStore()
        store.updateSettings { $0.dayNotesEnabled = true }
        store.receiveDayNotes([DayNoteDraft(moment: "m1", kind: "oferta", text: "La feria del libro abre a las 10:00.", eventId: nil)],
                              moments: [.init(id: "m1", at: time)], now: date(10, 8), calendar: calendar)
        return store
    }

    /// Al volver a Focus, el mensaje de la mañana está desde el primer dibujo.
    func testComingBackTheMessageIsAlreadyThere() {
        let store = storeWithAMessage(at: date(10, 11))
        store.writeDueDayNotes(now: date(10, 11, 30), returning: true)
        XCTAssertEqual(store.dayNotes.notes.map(\.status), [.unread])
        XCTAssertEqual(store.novaMessages.map(\.id), store.dayNotes.notes.map(\.id))
    }

    /// Uno de hace dos días ya no se escribe solo. Quien toca justo ese aviso lo quiere leer igual.
    func testComingBackAnOldMessageWaitsForItsAlert() {
        let store = storeWithAMessage(at: date(10, 11))
        store.writeDueDayNotes(now: date(12, 11), returning: true)
        XCTAssertTrue(store.novaMessages.isEmpty)
        store.openDayNote(store.dayNotes.notes[0].id)
        XCTAssertEqual(store.novaMessages.map(\.id), store.dayNotes.notes.map(\.id))
        XCTAssertEqual(store.dayNotes.notes[0].status, .read)
    }

    func testComingBackAMessageIsNotTuckedBetweenOthers() {
        let store = storeWithAMessage(at: date(10, 11))
        store.novaMessages = [NovaMessage(role: .user, content: "Gracias", timestamp: date(10, 11, 5))]
        store.writeDueDayNotes(now: date(10, 11, 30), returning: true)
        XCTAssertEqual(store.novaMessages.count, 1)
        store.openDayNote(store.dayNotes.notes[0].id)
        XCTAssertEqual(store.novaMessages.last?.id, store.dayNotes.notes[0].id, "Al tocar su aviso queda al final")
    }

    func testAMessageAboutAnActivityThatMovedIsNotWritten() throws {
        let store = makeStore()
        store.updateSettings { $0.dayNotesEnabled = true }
        var exam = FocusEvent(title: "Prueba", startTime: date(10, 10), endTime: date(10, 11))
        XCTAssertTrue(store.addEvent(exam))
        store.receiveDayNotes([DayNoteDraft(moment: "m1", kind: "seguimiento", text: "¿Cómo te fue en la prueba?", eventId: exam.id.uuidString)],
                              moments: [.init(id: "m1", at: date(10, 11, 15), afterEventID: exam.id)], now: date(10, 8), calendar: calendar)
        XCTAssertEqual(store.dayNotes.notes.count, 1)
        exam.startTime = date(12, 10); exam.endTime = date(12, 11)
        XCTAssertTrue(store.updateEvent(exam))
        store.writeDueDayNotes(now: date(10, 11, 20))
        XCTAssertTrue(store.novaMessages.isEmpty)
        XCTAssertTrue(store.dayNotes.notes.isEmpty)
    }

    func testAnExpiredSessionIsNotCountedAsAFailure() async throws {
        var asked = 0
        let store = makeStore { _ in asked += 1; throw NovaServiceError.unauthorized }
        store.syncCredentials = .init(accessToken: "vencido", userId: account)
        store.updateSettings { $0.dayNotesEnabled = true }
        for _ in 0..<3 {
            store.refreshDayNotes(now: date(10, 8), calendar: calendar)
            try await Task.sleep(for: .milliseconds(30))
        }
        XCTAssertEqual(asked, 1)
        XCTAssertTrue(store.dayNotes.failedAt.isEmpty)
        store.syncCredentials = .init(accessToken: "nuevo", userId: account)
        store.refreshDayNotes(now: date(10, 8), calendar: calendar)
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(asked, 2)
    }

    // MARK: - «Más así» y «Menos así»

    func testWhatThePersonSaysAboutAMessageTravelsWithTheNextRequest() async throws {
        var requests: [NovaService.DayNotesRequest] = []
        let store = makeStore { requests.append($0); return [] }
        store.syncCredentials = .init(accessToken: "token", userId: account)
        store.updateSettings { $0.dayNotesEnabled = true }
        let note = try arrive(at: date(9, 11), in: store)
        XCTAssertTrue(store.isDayNote(note.id))
        XCTAssertFalse(store.isDayNote(UUID()))
        NovaResponder.testReferenceDate = date(9, 12)
        XCTAssertEqual(store.newDayNote?.id, note.id)
        store.judgeDayNote(note.id, liked: false, reason: .topic, now: date(9, 12), calendar: calendar)
        XCTAssertEqual(store.opinion(on: note.id)?.reason, .topic)
        // Sigue en Hoy hasta que lo oculte, pero el número de la pestaña ya no lo cuenta: lo leyó, y de la portada salió.
        XCTAssertEqual(store.unreadDayNote?.id, note.id)
        XCTAssertNil(store.newDayNote)
        // Cambió de opinión: vale la última, y lo que le gusta no lleva motivo.
        store.judgeDayNote(note.id, liked: true, reason: .topic, now: date(9, 12, 5), calendar: calendar)
        XCTAssertEqual(store.dayNotes.opinions?.count, 1)
        XCTAssertEqual(store.opinion(on: note.id)?.liked, true)
        XCTAssertNil(store.opinion(on: note.id)?.reason)

        store.refreshDayNotes(now: date(10, 8), calendar: calendar)
        for _ in 0..<50 where requests.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(requests.first?.opinions.map(\.text), [note.text])
        FocusLocalStore.flush()
        XCTAssertEqual(FocusLocalStore.load(DayNoteBook.self, forKey: .dayNotes)?.opinions?.first?.liked, true)
        store.forgetOpinions([note.id])
        XCTAssertNil(store.opinion(on: note.id))
    }

    func testOpinionsAreRecentAndOlderBooksStillOpen() throws {
        var book = try JSONDecoder().decode(DayNoteBook.self, from: Data(#"{"notes":[],"askedAt":[],"failedAt":[]}"#.utf8))
        XCTAssertNil(book.opinions)
        for minute in 0..<30 { book.judge(written(date(9, 11, minute)), liked: true, now: date(9, 12, minute)) }
        XCTAssertEqual(book.opinions?.count, NoteOpinion.limit)
        XCTAssertEqual(book.opinions?.last?.at, date(9, 11, 29))
        // Opinar también es contarle algo: ese mismo día puede volver a escribir mejor.
        book.askedAt = [date(9, 8)]
        XCTAssertTrue(book.mayAsk(now: date(9, 13), lastUserMessage: book.opinions?.last?.saidAt, calendar: calendar))
    }

    func testABadMomentLeavesThatPartOfTheDayWithoutMessages() throws {
        func complaint(_ at: Date, _ saidAt: Date) -> NoteOpinion {
            NoteOpinion(id: UUID(), text: "Una idea.", kind: "idea", at: at, saidAt: saidAt, liked: false, reason: .moment)
        }
        let morning = complaint(date(9, 10, 30), date(9, 10, 40))
        func quiet(_ opinions: [NoteOpinion], _ now: Date) -> [DayNotePlanner.Part] { DayNotePlanner.quietParts(opinions, now: now, calendar: calendar) }
        XCTAssertEqual(quiet([morning], date(10, 8)), [.morning])
        let found = DayNotePlanner.moments(events: [], notes: [written(date(8, 12))], now: date(10, 8), perDay: 3, calendar: calendar, quiet: [.morning])
        XCTAssertFalse(found.isEmpty)
        XCTAssertTrue(found.allSatisfy { calendar.component(.hour, from: $0.at) >= 13 })
        XCTAssertEqual(quiet([morning], date(30, 11)), [], "Después de unas semanas vuelve a probar")
        // Con las tres partes marcadas, queda la de la queja más antigua: si no, no volvería a escribir.
        XCTAssertEqual(quiet([morning, complaint(date(9, 16), date(9, 16, 5)), complaint(date(9, 20), date(9, 20, 5))], date(10, 8)), [.afternoon, .evening])

        // Lo que ya estaba por llegar en esa parte del día se quita; lo demás sigue.
        let store = makeStore()
        store.updateSettings { $0.dayNotesEnabled = true }
        let note = try arrive(at: date(9, 11), in: store)
        store.receiveDayNotes([draft("m1", "idea"), draft("m2", "oferta", "Una frase distinta para la tarde de hoy.")],
                              moments: [.init(id: "m1", at: date(10, 11)), .init(id: "m2", at: date(10, 16))], now: date(9, 12), calendar: calendar)
        XCTAssertEqual(store.dayNotes.notes.filter { $0.status == .scheduled }.count, 2)
        store.judgeDayNote(note.id, liked: false, reason: .moment, now: date(9, 12, 5), calendar: calendar)
        XCTAssertEqual(store.dayNotes.notes.filter { $0.status == .scheduled }.map(\.at), [date(10, 16)])
        XCTAssertEqual(NoteOpinionBar.result(try XCTUnwrap(store.opinion(on: note.id)), calendar: calendar),
                       "Anotado. Por unas semanas no te escribo en la mañana.")
    }

    /// Con Focus cerrado no hay dónde guardarla: espera, y al abrir queda aplicada una sola vez.
    func testAnOpinionGivenInTheAlertWaitsUntilFocusOpens() throws {
        let store = makeStore()
        store.updateSettings { $0.dayNotesEnabled = true }
        store.receiveDayNotes([draft("m1", "idea")], moments: [.init(id: "m1", at: date(10, 11))], now: date(10, 8), calendar: calendar)
        let note = try XCTUnwrap(store.dayNotes.notes.first), defaults = try XCTUnwrap(UserDefaults(suiteName: "votes-" + UUID().uuidString))
        NoteVote.add(.init(note: note.id, owner: FocusLocalStore.scopedStorageKey(for: "advice"), liked: true, at: date(10, 11, 1)), to: defaults)
        NoteVote.add(.init(note: note.id, owner: FocusLocalStore.scopedStorageKey(for: "advice"), liked: false, at: date(10, 11, 2)), to: defaults)
        NoteVote.add(.init(note: UUID(), owner: "otra-cuenta", liked: true, at: date(10, 11, 2)), to: defaults)
        store.applyNoteVotes(now: date(10, 12), from: defaults)
        XCTAssertEqual(store.opinion(on: note.id)?.liked, false)
        XCTAssertEqual(store.dayNotes.notes.first?.status, .read, "Ya lo leyó en el aviso")
        XCTAssertEqual(store.novaMessages.map(\.id), [note.id])
        XCTAssertEqual(NoteVote.all(in: defaults).map(\.owner), ["otra-cuenta"])
    }

    // MARK: - Temas que sigue

    private func freshMemory() -> NovaMemoryStore {
        let memory = NovaMemoryStore.shared
        memory.reloadForCurrentAccount()
        memory.clearAll()
        return memory
    }

    func testATopicTravelsWithItsKindAndIsReadBack() {
        XCTAssertEqual(FollowedTopics.value("Inter", .equipo), "Tema que sigues: Inter (equipo)")
        for (value, name, kind) in [("Tema que sigues: Inter (equipo)", "Inter", FollowedTopics.Kind.equipo), ("Tema que sigues: Bad Bunny (artista).", "Bad Bunny", .artista),
                                    ("Tema que sigues: astronomía", "astronomía", .otro), ("Tema que sigues: Inter (Miami)", "Inter (Miami)", .otro)] {
            let read = FollowedTopics.read(value)
            XCTAssertEqual(read.name, name)
            XCTAssertEqual(read.kind, kind)
        }
    }

    func testTopicsHaveALimitAndAreNotRepeated() throws {
        let memory = freshMemory()
        for name in ["Colo-Colo", "Lakers", "Inter", "Boca Juniors"] { XCTAssertEqual(try memory.follow(name, kind: .equipo)?.name, name) }
        // Una universidad con nombre religioso es un equipo; una enfermedad no se sigue nunca.
        XCTAssertEqual(try memory.follow("  Universidad Católica. ", kind: .equipo)?.name, "Universidad Católica")
        XCTAssertEqual(FollowedTopics.all(memory.activeMemories).count, 5)
        XCTAssertEqual(try memory.follow("colo-colo", kind: .equipo)?.name, "Colo-Colo", "Ya lo seguía")
        XCTAssertThrowsError(try memory.follow("Fórmula 1", kind: .torneo)) { XCTAssertEqual($0 as? FollowedTopics.Problem, .tooMany) }
        XCTAssertTrue(memory.contextForRequest("sigue a la católica").contains { $0.contains("Universidad Católica (equipo)") }, "El asistente sabe qué sigue")

        let topic = try XCTUnwrap(FollowedTopics.all(memory.activeMemories).first { $0.name == "Lakers" })
        let gone = try XCTUnwrap(memory.unfollow(topic))
        XCTAssertEqual(FollowedTopics.all(memory.activeMemories).count, 4)
        for (name, kind, problem) in [("mi diabetes", FollowedTopics.Kind.otro, FollowedTopics.Problem.sensitive), ("mi clave es 4821", .equipo, .sensitive),
                                      (String(repeating: "a", count: 61), .otro, .tooLong)] {
            XCTAssertThrowsError(try memory.follow(name, kind: kind), name) { XCTAssertEqual($0 as? FollowedTopics.Problem, problem) }
        }
        XCTAssertNil(try memory.follow("  ", kind: .equipo))
        memory.upsert(gone)
        XCTAssertEqual(FollowedTopics.all(memory.activeMemories).map(\.name), ["Colo-Colo", "Lakers", "Inter", "Boca Juniors", "Universidad Católica"], "Deshacer lo deja en su lugar")
        XCTAssertTrue(AboutMe(memory.activeMemories).others.isEmpty, "No es algo que Focus sepa de la persona")
    }

    func testOnlyOneTopicTravelsAndTheyTakeTurns() async throws {
        let memory = freshMemory()
        var requests: [NovaService.DayNotesRequest] = []
        let store = makeStore { requests.append($0); return [] }
        store.syncCredentials = .init(accessToken: "token", userId: account)
        store.updateSettings { $0.dayNotesEnabled = true; $0.novaMemoryEnabled = true }
        try memory.addFact("Te gusta cocinar")
        _ = try memory.follow("Colo-Colo", kind: .equipo)
        _ = try memory.follow("Bad Bunny", kind: .artista)
        func ask(_ now: Date) async throws -> [String] {
            let before = requests.count
            store.refreshDayNotes(now: now, calendar: calendar)
            for _ in 0..<50 where requests.count == before { try await Task.sleep(for: .milliseconds(10)) }
            for _ in 0..<50 where store.dayNotes.askedAt.last != now { try await Task.sleep(for: .milliseconds(10)) }
            return requests.count == before ? [] : try XCTUnwrap(requests.last).userMemories
        }
        let first = try await ask(date(9, 8))
        XCTAssertEqual(first.filter { $0.contains("Tema que sigues") }, ["tema_colo_colo: Tema que sigues: Colo-Colo (equipo)"])
        XCTAssertTrue(first.contains { $0.contains("cocinar") })
        // El otro nunca se ha mirado: no espera hasta mañana. Después ya no se pide más hoy.
        let second = try await ask(date(9, 8, 10))
        XCTAssertEqual(second.filter { $0.contains("Tema que sigues") }, ["tema_bad_bunny: Tema que sigues: Bad Bunny (artista)"])
        _ = try memory.follow("Lakers", kind: .equipo)
        let third = try await ask(date(9, 8, 20))
        XCTAssertEqual(third, [], "Dos veces al día, no más")
        let tomorrow = try await ask(date(10, 8))
        XCTAssertEqual(tomorrow.filter { $0.contains("Tema que sigues") }, ["tema_lakers: Tema que sigues: Lakers (equipo)"])
        let later = try await ask(date(11, 8))
        XCTAssertEqual(later.filter { $0.contains("Tema que sigues") }, ["tema_colo_colo: Tema que sigues: Colo-Colo (equipo)"], "Vuelve al que lleva más tiempo esperando")
        // Con la memoria apagada no viaja ninguno.
        store.updateSettings { $0.novaMemoryEnabled = false }
        let off = try await ask(date(12, 8))
        XCTAssertEqual(off, [])
        FocusLocalStore.flush()
        XCTAssertEqual(FocusLocalStore.load(DayNoteBook.self, forKey: .dayNotes)?.topicsSeen?.count, 3)
    }

    private func draft(_ moment: String, _ kind: String, _ text: String = "Camina 20 minutos antes de estudiar.") -> DayNoteDraft {
        DayNoteDraft(moment: moment, kind: kind, text: text, eventId: nil)
    }

    /// Un mensaje que ya llegó y está en la conversación.
    private func arrive(at time: Date, in store: FocusDataStore) throws -> DayNote {
        store.receiveDayNotes([DayNoteDraft(moment: "m1", kind: "oferta", text: "Repite lento solo el cambio de acorde.", eventId: nil)],
                              moments: [.init(id: "m1", at: time)], now: time.addingTimeInterval(-3 * 3600), calendar: calendar)
        store.writeDueDayNotes(now: time.addingTimeInterval(60))
        return try XCTUnwrap(store.dayNotes.notes.first { $0.at == time })
    }

    // MARK: - Aceptar lo que ofrece

    func testOnlyAnOfferIsAcceptedWithAYes() {
        func note(_ text: String) -> DayNote { DayNote(id: UUID(), at: date(10, 11), text: text, kind: "idea") }
        for text in ["Tienes libre el martes a las 18:30 para nadar. ¿Te lo agendo?", "Hay un hueco hoy a las 16:30, ¿te lo agendo?",
                     "El miércoles entregas la maqueta. ¿Quieres que te arme aquí una lista de lo que falta?", "¿Te preparo unas preguntas para practicar?",
                     "La feria del libro es el sábado. ¿La agendo?", "Quieres correr 10 km. ¿Te gustaría que busque carreras cerca?"] {
            XCTAssertTrue(note(text).isAnOffer, text)
            XCTAssertEqual(FocusAlerts.noteRequest(note(text), owner: "cuenta").content.categoryIdentifier, FocusAlerts.offerCategory, "También desde el aviso")
        }
        for text in ["¿Cómo te fue en la clase?", "¿En qué ciudad vives? Así puedo proponerte panoramas.", "¿Te gustó la película?", "¿Te quedó algo pendiente?",
                     "¿Qué te gustaría que te prepare?", "¿Te lo agendo hoy o mañana?", "Mañana es feriado.", "¿Quieres contarme cómo estuvo?"] {
            XCTAssertFalse(note(text).isAnOffer, text)
            XCTAssertEqual(FocusAlerts.noteRequest(note(text), owner: "cuenta").content.categoryIdentifier, FocusAlerts.noteCategory)
        }
    }

    /// «¿Te lo agendo hoy a las 16:30?», leído en la noche, ya no sirve: ni en Hoy ni con su botón.
    func testAnOfferLastsUntilTheHourItNames() {
        func lapsed(_ text: String, _ hour: Int, _ minute: Int = 0) -> Bool {
            DayNote(id: UUID(), at: date(10, 11), text: text, kind: "idea").hasLapsed(at: date(10, hour, minute), calendar: calendar)
        }
        XCTAssertFalse(lapsed("Hay un hueco hoy a las 16:30 para leer, ¿te lo agendo?", 16, 29))
        XCTAssertTrue(lapsed("Hay un hueco hoy a las 16:30 para leer, ¿te lo agendo?", 16, 30))
        XCTAssertFalse(lapsed("Hoy la feria abre de 12:00 a 18:00.", 15))
        XCTAssertTrue(lapsed("Hoy la feria abre de 12:00 a 18:00.", 18))
        // Lo que ya había pasado al escribirlo, lo de otro día y lo que no nombra una hora no se vencen.
        for text in ["Tu clase terminó a las 10:30. ¿Cómo te fue?", "Mañana tienes libre a las 18:30. ¿Te lo agendo?", "¿En qué ciudad vives?"] { XCTAssertFalse(lapsed(text, 21), text) }
    }

    func testAYesAnswersTheOfferOnlyWhileItIsTheLastThingSaid() {
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        NovaResponder.testReferenceDate = noon
        let store = makeStore()
        store.syncCredentials = .init(accessToken: "token", userId: account)
        let offer = DayNote(id: UUID(), at: noon.addingTimeInterval(-60), text: "Hay un hueco hoy a las 16:30 para leer, ¿te lo agendo?", kind: "idea")
        store.previewDeskNote(offer)
        XCTAssertEqual(store.novaMessages.map(\.id), [offer.id])
        XCTAssertTrue(store.canAccept(offer.id))
        XCTAssertEqual(store.noteForToday(now: noon)?.id, offer.id)
        // Pasada su hora sale de Hoy y se queda sin botón. A su aviso todavía se le puede contestar: el servidor propone otra hora.
        NovaResponder.testReferenceDate = noon.addingTimeInterval(5 * 3600)
        XCTAssertFalse(store.canAccept(offer.id))
        XCTAssertNil(store.noteForToday(now: NovaResponder.referenceNow))
        XCTAssertNil(store.newDayNote, "Tampoco la cuenta el número de la pestaña")
        XCTAssertTrue(store.awaitsAYes(offer.id))
        NovaResponder.testReferenceDate = noon
        // Si ya hablaron de otra cosa, el «sí» contestaría a eso.
        store.novaMessages.append(NovaMessage(role: .nova, content: "¿A qué hora es la cena?", timestamp: noon))
        XCTAssertFalse(store.awaitsAYes(offer.id))
        store.novaMessages.removeLast()
        // Sin cuenta no hay quien lo haga.
        store.syncCredentials = nil
        XCTAssertFalse(store.canAccept(offer.id))
        XCTAssertTrue(store.awaitsAYes(offer.id), "Con Focus cerrado, el toque en su aviso llega antes que la cuenta")
    }

    func testAcceptingAnOfferKeepsTheEndItSaid() throws {
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        NovaResponder.testReferenceDate = noon
        func accept(_ offer: String, saying yes: String = DayNote.yes) throws -> FocusEvent {
            let store = makeStore()
            store.events = []
            store.novaMessages = [NovaMessage(role: .nova, content: offer, timestamp: noon), NovaMessage(role: .user, content: yes, timestamp: noon)]
            let talk = BackendAction.addEvent(BackendEventCreate(title: "Charla de astronomía", timeString: "17:00", endTimeString: "18:30",
                dateString: NovaTimeFormatter.formatISODate(from: noon), section: nil, icon: "event", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
            store.receiveNovaResult(NovaService.Result(reply: "Preparado.", actions: [talk], smartActionsBlocked: false, smartActionsMessage: nil,
                confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString), userText: yes)
            return try XCTUnwrap(store.events.first)
        }
        for yes in [DayNote.yes, "sí", "dale", "ya, dale", "Bueno", "claro", "agéndala", "ok, gracias"] {
            let agreed = try accept("Hoy hay una charla de 17:00 a 18:30. ¿Te la agendo?", saying: yes)
            XCTAssertNotEqual(agreed.inferredDuration, true, yes)
            XCTAssertEqual(agreed.endTime, agreed.startTime.addingTimeInterval(90 * 60), yes)
        }
        // Si la oferta no decía cuándo termina, el que agregue la IA no vale: queda sin término.
        XCTAssertEqual(try accept("Hoy hay una charla a las 17:00. ¿Te la agendo y te aviso 30 minutos antes?").inferredDuration, true)
        // Y si pidió otra cosa, lo que Focus había dicho antes no cuenta.
        XCTAssertEqual(try accept("Hoy tienes taller de 17:00 a 18:30. ¿Algo más?", saying: "charla de astronomía hoy a las 5").inferredDuration, true)
    }

    func testOnlyTheAlertItselfAndItsYesOpenFocus() {
        let note = DayNote(id: UUID(), at: date(10, 11), text: "Hay un hueco hoy a las 16:30, ¿te lo agendo?", kind: "idea")
        let info = FocusAlerts.noteRequest(note, owner: "cuenta").content.userInfo
        func tap(_ action: String, _ info: [AnyHashable: Any]) -> LocalNotificationService.NoteTap? { .init(action: action, info: info) }
        XCTAssertEqual(tap(UNNotificationDefaultActionIdentifier, info)?.accepts, false)
        XCTAssertEqual(tap(FocusAlerts.yesAction, info)?.accepts, true)
        XCTAssertEqual(tap(FocusAlerts.yesAction, info)?.noteID, note.id)
        XCTAssertEqual(tap(FocusAlerts.yesAction, info)?.owner, "cuenta")
        XCTAssertNil(tap(UNNotificationDismissActionIdentifier, info))
        XCTAssertNil(tap(FocusAlerts.moreLikeThisAction, info))
        XCTAssertNil(tap(UNNotificationDefaultActionIdentifier, ["eventId": UUID().uuidString, "owner": "cuenta"]), "El de una actividad abre la actividad")
    }

    // MARK: - Aviso

    func testTheAlertReadsLikeAMessageAndBelongsToTheQueue() {
        let note = written(date(10, 11), .scheduled)
        let request = FocusAlerts.noteRequest(note, owner: "cuenta")
        XCTAssertTrue(FocusAlerts.isOurs(request.identifier))
        XCTAssertEqual(request.content.body, note.text)
        XCTAssertEqual(request.content.title, "")
        XCTAssertEqual(request.content.userInfo["note"] as? String, note.id.uuidString)
        XCTAssertEqual(request.content.categoryIdentifier, FocusAlerts.noteCategory, "Se puede opinar sin abrir Focus")
    }

    func testOlderSettingsKeepWorkingAndNeverTurnItOnByThemselves() throws {
        let encoded = try JSONEncoder().encode(AppSettings.defaults)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: encoded)
        XCTAssertNil(decoded.dayNotesEnabled)
        XCTAssertEqual(decoded.dayNotesLimit, 3)
    }
}
