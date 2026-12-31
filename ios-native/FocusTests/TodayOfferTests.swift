import XCTest
@testable import Focus

/// Hoy muestra primero el día. Lo que Focus ofrece o cuenta por su cuenta va debajo, una cosa a la vez.
@MainActor
final class TodayOfferTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Offer-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        NovaResponder.testReferenceDate = at(10)
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    /// Hoy a esa hora.
    private func at(_ hour: Double) -> Date { calendar.startOfDay(for: Date()).addingTimeInterval(hour * 3600) }

    private func store(_ tasks: [FocusTask] = [], _ events: [FocusEvent] = []) -> FocusDataStore {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        tasks.forEach { XCTAssertTrue(store.addTask($0)) }
        events.forEach { XCTAssertTrue(store.addEvent($0)) }
        return store
    }

    func testOneThingAtATime() {
        func next(_ waiting: Set<TodayOffer>, stepsLead: Bool = false) -> TodayOffer? { TodayOffer.next(stepsLead: stepsLead) { waiting.contains($0) } }
        XCTAssertNil(next([]))
        XCTAssertEqual(next(Set(TodayOffer.allCases)), .lateDay, "Primero lo que sirve ahora o no sirve")
        XCTAssertEqual(next([.idea, .decision, .note]), .note)
        XCTAssertEqual(next([.plan, .mode, .note]), .mode, "Al volver de vacaciones, primero lo que esperó")
        XCTAssertEqual(next([.firstSteps, .decision]), .decision)
        XCTAssertEqual(next([.note, .decision, .firstSteps], stepsLead: true), .firstSteps, "A quien recién empieza no se le van de la vista")
        XCTAssertEqual(next([.clash, .firstSteps], stepsLead: true), .clash)
        XCTAssertEqual(next([.dayNotes, .calendarUse, .idea], stepsLead: true), .calendarUse)
    }

    /// Lo que Focus escribe solo no es una respuesta: no sube en Hoy ni le quita a la persona la que está leyendo.
    func testWhatFocusWritesByItselfIsNotAnAnswer() throws {
        let store = store([FocusTask(title: "Entregar informe", dueDate: at(0))])
        store.novaMessages = [NovaMessage(role: .user, content: "Anota comprar pan"), NovaMessage(role: .nova, content: "Quedó anotado.")]
        let reply = try XCTUnwrap(store.homeReply)
        store.refreshHilanteInitiatives(now: at(10))
        XCTAssertEqual(store.novaMessages.count, 4, "El saludo y la propuesta quedan en la conversación")
        XCTAssertEqual(store.homeReply?.id, reply.id)
        store.dismissHomeReply(reply.id)
        XCTAssertNil(store.homeReply)
    }

    /// Decidir con un botón ya se ve donde se tocó. Quien contesta «dale» espera una respuesta.
    func testAButtonIsNotAnsweredOnTopOfTheDayAndAWrittenYesIs() throws {
        func offered() throws -> (FocusDataStore, HilanteInitiative) {
            FocusLocalStore.useTestingDirectory(directory.appendingPathComponent(UUID().uuidString))
            let store = store([FocusTask(title: "Entregar informe", dueDate: at(0))])
            store.refreshHilanteInitiatives(now: at(10))
            return (store, try XCTUnwrap(store.pendingHilanteInitiative))
        }
        let (tapped, first) = try offered()
        XCTAssertTrue(tapped.decide(first, accepting: true))
        XCTAssertTrue(tapped.novaMessages.last?.content.hasPrefix("Listo. «Entregar informe»") == true, "La conversación lo cuenta")
        XCTAssertNil(tapped.homeReply)
        XCTAssertTrue(tapped.undoChange(try XCTUnwrap(tapped.pendingChange)))
        XCTAssertEqual(tapped.novaMessages.last?.content, "Listo, lo dejé como estaba.")
        XCTAssertNil(tapped.homeReply, "Tampoco al deshacerlo")

        let (wrote, _) = try offered()
        wrote.sendNovaMessage("Dale")
        XCTAssertEqual(wrote.events.map(\.title), ["Entregar informe"])
        let answer = try XCTUnwrap(wrote.homeReply)
        XCTAssertEqual(answer.id, wrote.novaMessages.last?.id)
        // Con la respuesta a la vista, deshacer la cambia por la suya.
        XCTAssertTrue(wrote.undoChange(try XCTUnwrap(wrote.pendingChange)))
        XCTAssertNotEqual(wrote.homeReply?.id, answer.id)
    }

    func testTwoThingsThatCrossAreSaidWhileItIsTrue() throws {
        let yoga = FocusEvent(title: "Clase de yoga", startTime: at(18), endTime: at(19)), dinner = FocusEvent(title: "Cena", startTime: at(18.5), endTime: at(20))
        let work = FocusEvent(title: "Trabajo", startTime: at(11), endTime: at(18.25))
        let store = store([], [yoga, dinner, work])
        let clash = try XCTUnwrap(store.clashToday(), "Dentro de una jornada entera caben otras cosas")
        XCTAssertEqual(clash.detail, "«Clase de yoga» y «Cena», \(NotificationCopy.atClock(at(18.5), timeZone: calendar.timeZone))")
        XCTAssertNil(store.clashToday(now: at(18.1)), "Ya partió")

        var later = dinner
        (later.startTime, later.endTime) = (at(19), at(20))
        XCTAssertTrue(store.updateEvent(later))
        XCTAssertNil(store.clashToday(), "Una detrás de la otra no se cruzan")
        XCTAssertTrue(store.updateEvent(dinner))
        XCTAssertEqual(store.clashToday(), clash)
        store.hideClash(clash)
        XCTAssertNil(store.clashToday(), "Lo que ocultó no vuelve")
        store.refreshHilanteInitiatives(now: at(10))
        store.refreshHilanteInitiatives(now: at(11))
        XCTAssertFalse(store.novaMessages.contains { $0.content.contains("se cruzan") }, "Tampoco en la conversación")
    }
}
