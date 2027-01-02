import Combine
import XCTest
import AVFoundation
import Speech
import SwiftUI
@testable import Focus

@MainActor
final class NovaExecutionTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("NovaExecutionTests-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        NovaResponder.testTimeZone = nil
        NovaMemoryStore.shared.reloadForCurrentAccount()
        NovaMemoryStore.shared.clearAll()
    }

    override func tearDown() async throws {
        NovaAIConsent.revoke()
        NovaResponder.testReferenceDate = nil
        NovaResponder.testTimeZone = nil
        FocusLocalStore.testRejectSynchronousWrite = nil
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    private func store() -> FocusDataStore {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.events = []
        store.tasks = []
        store.novaMessages = []
        store.settings.notificationsEnabled = false
        store.settings.novaMemoryEnabled = false
        return store
    }

    func testExplicitFootballResponsePersistsInHomeAgendaAndReplaysOnce() throws {
        let now = ISO8601DateFormatter().date(from: "2027-09-10T18:00:00Z")!
        NovaResponder.testReferenceDate = now
        NovaResponder.testTimeZone = TimeZone(identifier: "America/Santiago")!
        let store = store()
        let message = "Te tengo que ir a jugar al fútbol a las nueve P.M."
        XCTAssertEqual(NovaLocalRoutingPolicy.decide(message).route, .remoteAI)
        let event = BackendEventCreate(title: "Fútbol", timeString: "21:00", endTimeString: nil,
            dateString: "2027-09-10", section: nil, icon: "event", reminderOffsets: nil,
            reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        let result = response([.addEvent(event)], reply: "Preparé el evento.", requestID: UUID().uuidString)
        store.receiveNovaResult(result, userText: message)
        XCTAssertNil(store.novaPendingProposal)
        let saved = try XCTUnwrap(store.events.first)
        XCTAssertEqual(saved.title, "Fútbol")
        XCTAssertEqual(Calendar.current.component(.hour, from: saved.startTime), 21)
        XCTAssertTrue(store.novaMessages.last?.content.contains("Fútbol") == true)
        XCTAssertNotNil(store.homeReply)
        FocusLocalStore.flush()
        let restored = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        restored.receiveNovaResult(result, userText: message)
        XCTAssertEqual(restored.events.map(\.id), [saved.id])
        XCTAssertEqual(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot)?.events.map(\.id), [saved.id])
    }

    func testTaskTimeEditAndContinuationKeepIdentityContentAndDateAfterRestart() throws {
        let store = store()
        let date = NovaTimeFormatter.parseISODate("2027-09-10")!
        let task = FocusTask(title: "Comprar regalo Agustina", notes: "Conservar este detalle", priority: .alta, dueDate: date)
        XCTAssertTrue(store.addTask(task))
        for (time, message) in [("17:00", "El en la tarea comprar regalo Agustina pónmela a las cinco"), ("18:00", "mejor a las seis")] {
            let result = response([.editTask(id: task.id.uuidString, updates: BackendTaskUpdates(time: time))], reply: "Preparé el cambio.", requestID: UUID().uuidString)
            store.receiveNovaResult(result, userText: message)
            XCTAssertEqual(store.tasks.count, 1)
            XCTAssertEqual(store.tasks[0].id, task.id)
            XCTAssertEqual(store.tasks[0].dueDate, date)
            XCTAssertEqual(store.tasks[0].notes, task.notes)
            XCTAssertEqual(store.tasks[0].priority, task.priority)
            XCTAssertEqual(store.novaContext.lastTaskId, task.id)
            store.receiveNovaResult(result, userText: message)
            XCTAssertEqual(store.tasks.count, 1)
        }
        FocusLocalStore.flush()
        let restored = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertEqual(restored.tasks[0].id, task.id)
        XCTAssertEqual(Calendar.current.component(.hour, from: try XCTUnwrap(restored.tasks[0].dueTime)), 18)
        XCTAssertTrue(restored.events.isEmpty)
    }

    func testReminderCaptureUsesSemanticRouteAndKeepsTheValidatedEveningTime() throws {
        let message = "tengo que ir a un bar con la agustina a las 10 acuérdame"
        XCTAssertEqual(NovaLocalRoutingPolicy.decide(message).route, .remoteAI)
        let store = store()
        let event = BackendEventCreate(title: "Ir a un bar con Agustina", timeString: "22:00", endTimeString: nil,
            dateString: "2027-09-10", section: nil, icon: "event", reminderOffsets: nil,
            reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        store.receiveNovaResult(response([.addEvent(event)], reply: "Preparé el evento."), userText: message)
        let saved = try XCTUnwrap(store.events.first)
        XCTAssertEqual(saved.title, "Ir a un bar con Agustina")
        XCTAssertEqual(Calendar.current.component(.hour, from: saved.startTime), 22)
        XCTAssertNil(saved.reminderOffsets) // Existing notification-at-start policy; no invented advance.
    }

    private func event(_ title: String = "Dentista") -> BackendAction {
        .addEvent(BackendEventCreate(title: title, timeString: "11:00 AM", endTimeString: nil,
            dateString: "2027-09-10", section: nil, icon: "event",
            reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
    }

    private func response(_ actions: [BackendAction], mode: NovaService.Mode = .chatWithAction,
                          confidence: Double = 0.95, ask: Bool = false,
                          proposed: [BackendAction] = [], reply: String = "Listo, agendé todo.",
                          blocked: Bool = false, blockedMessage: String? = nil, requestID: String = "test") -> NovaService.Result {
        NovaService.Result(reply: reply, actions: actions,
            smartActionsBlocked: blocked, smartActionsMessage: blockedMessage, confidence: confidence,
            shouldAskUser: ask, mode: mode, proposedActions: proposed, requestId: requestID)
    }

    func testSimpleFirstUseRequiresConsentAndNeverExecutesLocally() {
        var remoteCalls = 0
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            remoteCalls += 1
            return NovaService.Result(reply: "No debe llamarse.", actions: [], smartActionsBlocked: false,
                smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .chatOnly,
                proposedActions: [], requestId: "unexpected")
        })
        store.events = []
        store.tasks = []
        store.novaMessages = []
        store.settings.novaMemoryEnabled = false
        let account = UUID()
        FocusLocalStore.activateAccount(account)
        store.syncCredentials = .init(accessToken: "test-only", userId: account)
        NovaAIConsent.revoke()
        defer {
            NovaAIConsent.revoke()
            FocusLocalStore.activateAccount(nil)
        }

        store.sendNovaMessage("comprar pan")
        XCTAssertEqual(store.novaConsentPendingText, "comprar pan")
        XCTAssertEqual(remoteCalls, 0)
        XCTAssertTrue(store.tasks.isEmpty)
    }

    func testMemoryForgetAllAfterStoreRestartRequiresReviewAndPersistsEmptyMemory() async throws {
        let original = fixtureStore([response([.saveMemory(key: "Cata", value: "mi polola", category: "personAlias")])])
        original.settings.novaMemoryEnabled = true
        await sendFixture(original, "Cata es mi polola")
        if original.novaPendingProposal != nil { original.confirmNovaProposal() }
        XCTAssertEqual(NovaMemoryStore.shared.activeMemories.count, 1)
        FocusLocalStore.flush()
        NovaMemoryStore.shared.reloadForCurrentAccount()
        let restored = fixtureStore([response([], mode: .chatOnly, reply: "Cata es tu polola."), response([], mode: .proposal, proposed: [.forgetMemory(key: "__all__")])])
        restored.settings.novaMemoryEnabled = true
        await sendFixture(restored, "Qué sabes de mí")
        XCTAssertTrue(restored.novaMessages.last?.content.contains("Cata") == true)
        await sendFixture(restored, "Olvida todo")
        XCTAssertNotNil(restored.novaPendingProposal)
        XCTAssertEqual(NovaMemoryStore.shared.activeMemories.count, 1)
        restored.confirmNovaProposal()
        XCTAssertNil(restored.novaErrorMessage)
        XCTAssertTrue(NovaMemoryStore.shared.lastPersistenceSucceeded)
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.isEmpty)
        NovaMemoryStore.shared.reloadForCurrentAccount()
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.isEmpty)
    }

    func testExistingConversationKeepsLegacyRoleAndOriginalWordsAfterRebranding() throws {
        let fixture = """
        [
          {"id":"A2C19942-707C-4BD8-9754-6C61F18E9530","role":"user","content":"Mi proyecto se llama Nova","timestamp":"2026-09-07T10:00:00Z","actionLabels":[]},
          {"id":"B2C19942-707C-4BD8-9754-6C61F18E9530","role":"nova","content":"Guardé tu proyecto Nova.","timestamp":"2026-09-07T10:01:00Z","actionLabels":["Proyecto Nova"]}
        ]
        """
        let guest = directory.appendingPathComponent("guest", isDirectory: true)
        try FileManager.default.createDirectory(at: guest, withIntermediateDirectories: true)
        try Data(fixture.utf8).write(to: guest.appendingPathComponent("focus.v1.novaMessages.json"))
        let restored = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertEqual(restored.novaMessages.map(\.role), [.user, .nova])
        XCTAssertEqual(restored.novaMessages.map(\.content), ["Mi proyecto se llama Nova", "Guardé tu proyecto Nova."])
        XCTAssertEqual(restored.novaMessages.last?.actionLabels, ["Proyecto Nova"])
    }

    func testAssistantBrandDoesNotRewriteUserEntitiesInRepliesOrSavedActions() {
        let store = store()
        let answer = response([], mode: .chatOnly, reply: "El proyecto Nova sigue pendiente.")
        store.receiveNovaResult(answer, userText: "¿Cómo va mi proyecto Nova?")
        XCTAssertEqual(store.novaMessages.last?.content, answer.reply)
        store.receiveNovaResult(response([event("Revisar proyecto Nova")]), userText: "Revisar proyecto Nova mañana a las 11")
        XCTAssertEqual(store.events.first?.title, "Revisar proyecto Nova")
        XCTAssertTrue(store.novaMessages.last?.actionLabels.contains(where: { $0.contains("Nova") }) == true)
    }

    func testLegacyQuotaMessageDoesNotRestoreOldBrandOrExecuteActions() {
        let store = store()
        let limited = response([event()], blocked: true, blockedMessage: "Llegaste al límite de Nova.")
        store.receiveNovaResult(limited, userText: "dentista mañana a las 11")
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertTrue(store.novaErrorMessage?.contains(AssistantBrand.displayName) == true)
        XCTAssertFalse(store.novaErrorMessage?.contains("Nova") == true)
        XCTAssertEqual(store.novaLastFailedInput, "dentista mañana a las 11")
        let error = NovaServiceError.quotaExceeded(message: "Llegaste al límite de Nova.")
        XCTAssertFalse(error.localizedDescription.contains("Nova"))
    }

    func testHTTP429KeepsQuotaMetadataButDoesNotCallThrottlingAnExhaustedAllowance() {
        let quota = Data(#"{"error":"quota_exceeded","message":"Límite de Nova","action_type":"nova_message","period":"monthly","used":40,"limit":40,"reset_at":"2027-10-01T00:00:00Z"}"#.utf8)
        guard case .quotaExceeded(_, let details) = NovaService.rateLimitError(from: quota) else {
            return XCTFail("Expected an explicit quota")
        }
        XCTAssertEqual(details?.period, "monthly")
        XCTAssertEqual(details?.actionType, "nova_message")
        XCTAssertEqual(details?.resetAt, "2027-10-01T00:00:00Z")
        XCTAssertTrue(details?.displayMessage(now: .distantPast).contains("mensual") == true)
        XCTAssertTrue(details?.displayMessage(now: .distantPast).contains("40 de 40") == true)
        for body in [#"{"error":"rate_limit"}"#, #"{"error":"upstream_rate_limit"}"#, "unavailable"] {
            guard case .rateLimited = NovaService.rateLimitError(from: Data(body.utf8)) else {
                return XCTFail("Throttling must not report an exhausted allowance")
            }
        }
    }

    func testNonExecutableModesNeverMutateEvenIfProviderReturnsActions() {
        for result in [response([event()], mode: .chatOnly), response([event()], mode: .clarification),
                       response([event()], confidence: 0.1), response([event()], ask: true)] {
            let store = store()
            store.receiveNovaResult(result, userText: "dentista mañana a las 11")
            XCTAssertTrue(store.events.isEmpty)
            XCTAssertTrue(store.tasks.isEmpty)
        }
    }

    func testProposalAppliesOnceOnlyAfterConfirmation() {
        let store = store()
        store.receiveNovaResult(response([], mode: .proposal, proposed: [event()]), userText: "dentista a las 11")
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertNotNil(store.novaPendingProposal)
        store.confirmNovaProposal()
        XCTAssertEqual(store.events.count, 1)
        store.confirmNovaProposal()
        XCTAssertEqual(store.events.count, 1)
    }

    /// «Planea mi semana» agenda pendientes que ya existen: el bloque y el
    /// pendiente son lo mismo, en Hoy, en Pendientes y al moverlo de día.
    func testAPlannedBlockBelongsToItsPendingTaskAndMovesWithIt() throws {
        let store = store()
        func day(_ value: String) -> Date { NovaTimeFormatter.parseISODate(value)! }
        func block(_ title: String, _ date: String, icon: String = "event") -> BackendAction {
            .addEvent(BackendEventCreate(title: title, timeString: "15:00", endTimeString: icon == "event" ? "16:00" : nil, dateString: date,
                section: nil, icon: icon, reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
        }
        let gift = FocusTask(title: "Comprar un regalo"), report = FocusTask(title: "Informe de química", dueDate: day("2027-09-17"))
        let bank = FocusTask(title: "Llamar al banco")
        for task in [gift, report, bank] { XCTAssertTrue(store.addTask(task)) }
        store.receiveNovaResult(response([], mode: .proposal, proposed: [block("comprar un regalo", "2027-09-14"), block("Informe de química", "2027-09-15")]),
                                userText: "Ayúdame a planear mi semana")
        XCTAssertTrue(store.tasks.allSatisfy { $0.linkedEventId == nil }, "Nada cambia antes de aplicar")
        store.confirmNovaProposal()
        func task(_ original: FocusTask) throws -> FocusTask { try XCTUnwrap(store.tasks.first { $0.id == original.id }) }
        let event = try XCTUnwrap(store.events.first { $0.linkedTaskIds == [gift.id] })
        XCTAssertEqual(try task(gift).linkedEventId, event.id)
        XCTAssertEqual(try task(gift).dueDate, day("2027-09-14"), "Sin fecha, queda para el día de su bloque")
        XCTAssertNotNil(try task(report).linkedEventId)
        XCTAssertEqual(try task(report).dueDate, day("2027-09-17"), "La fecha de entrega no se toca")
        XCTAssertEqual(store.tasks.count, 3)

        let move = BackendEventUpdates(title: nil, timeString: nil, endTimeString: nil, dateString: "2027-09-16", location: nil, reminderOffsets: nil, reminderNotes: nil)
        store.receiveNovaResult(response([.editEvent(id: event.id.uuidString, updates: move)], requestID: "move"), userText: "mueve lo del regalo al jueves 16")
        XCTAssertEqual(try task(gift).dueDate, day("2027-09-16"), "Se mueve de día con su bloque")
        // Un aviso también es su pendiente: al completar uno se completa el otro.
        store.receiveNovaResult(response([block("Llamar al banco", "2027-09-14", icon: "alarm")], requestID: "bank"), userText: "recuérdame llamar al banco el martes a las 3")
        XCTAssertEqual(try task(bank).linkedEventId, store.events.first { $0.title == "Llamar al banco" }?.id)
        XCTAssertEqual(try task(bank).dueDate, day("2027-09-14"))
        FocusLocalStore.flush()
        XCTAssertEqual(FocusDataStore(restoreAccount: false, schedulesNotifications: false).tasks.first { $0.id == gift.id }?.dueDate, day("2027-09-16"))
    }

    func testAProposalReadsLikeTheAgendaDayByDay() throws {
        let store = store()
        func day(_ value: String) -> Date { NovaTimeFormatter.parseISODate(value)! }
        let now = day("2027-09-14").addingTimeInterval(9 * 3600)
        NovaResponder.testReferenceDate = now
        defer { NovaResponder.testReferenceDate = nil }
        func block(_ title: String, _ date: String, _ from: String, _ to: String? = nil) -> BackendEventCreate {
            BackendEventCreate(title: title, timeString: from, endTimeString: to, dateString: date, section: nil, icon: "event",
                reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        }
        let gift = FocusTask(title: "Comprar un regalo"), report = FocusTask(title: "Informe de química", dueDate: day("2027-09-17"))
        let bank = FocusTask(title: "Llamar al banco")
        for task in [gift, report, bank] { XCTAssertTrue(store.addTask(task)) }
        let meeting = FocusEvent(title: "Reunión de equipo", startTime: day("2027-09-14").addingTimeInterval(15 * 3600),
                                 endTime: day("2027-09-14").addingTimeInterval(16 * 3600), section: .reunion)
        XCTAssertTrue(store.addEvent(meeting))
        let lines = store.proposalLines(for: [
            .addTask(BackendTaskCreate(label: "Comprar pan", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil, dateString: "2027-09-15")),
            .addEvent(block("Comprar un regalo", "2027-09-15", "4:00 PM", "5:30 PM")),
            .addEvent(block("Fútbol", "2027-09-15", "9:00 AM")),
            .editTask(id: report.id.uuidString, updates: BackendTaskUpdates(date: "2027-09-16")),
            .editEvent(id: meeting.id.uuidString, updates: BackendEventUpdates(title: nil, timeString: "16:30", endTimeString: nil, dateString: nil,
                location: nil, reminderOffsets: nil, reminderNotes: nil)),
            .deleteTask(id: bank.id.uuidString),
            .addRecurringEvent(block("Clases de guitarra", "2027-09-21", "18:00"), BackendRecurrence(pattern: "weekly", weekday: 2, count: nil, startDate: "2027-09-21"))
        ])
        let days = ProposalDay.group(lines)
        XCTAssertEqual(days.map { $0.heading(among: days, now: now) }, ["Hoy", "Mañana", "Jueves 16 de septiembre", "Martes 21 de septiembre", "Sin fecha"])
        XCTAssertNil(days.last.flatMap { $0.heading(among: [$0], now: now) }, "Si nada tiene fecha, no hace falta decirlo")
        XCTAssertEqual(days.map { $0.lines.map(\.title) }, [["Reunión de equipo"], ["Fútbol", "Comprar un regalo", "Comprar pan"], ["Informe de química"], ["Clases de guitarra"], ["Llamar al banco"]])
        // Con el reloj de este iPhone, que puede ser de 12 o de 24 horas.
        func at(_ hour: Double) -> Date { day("2027-09-14").addingTimeInterval(hour * 3600) }
        XCTAssertEqual(days.map { $0.lines.map(\.hours) }, [[NotificationCopy.clock(at(16.5))], [NotificationCopy.clock(at(9)), NotificationCopy.range(at(16), at(17.5)), nil],
            [nil], [NotificationCopy.clock(at(18))], [nil]])
        XCTAssertEqual(days.map { $0.lines.map(\.detail) }, [["Antes: hoy \(NotificationCopy.atClock(at(15)))"], [nil, "De tus tareas", "Tarea nueva"],
            ["Antes: viernes 17 de septiembre"], ["Todos los martes"], ["Se elimina de tus tareas"]])
        XCTAssertEqual(days[1].lines[0].section, .entrenamiento)
    }

    /// Un plan que quedó por revisar en la noche: en la mañana, su «mañana» ya es hoy.
    func testAPlanLeftOvernightSaysTheDayItIs() throws {
        let store = store(), today = NovaTimeFormatter.parseISODate("2027-09-15")!, at = today.addingTimeInterval(15 * 3600)
        NovaResponder.testReferenceDate = today.addingTimeInterval(-2 * 3600)
        let meeting = FocusEvent(title: "Reunión de equipo", startTime: at, endTime: at.addingTimeInterval(3600), section: .reunion)
        XCTAssertTrue(store.addEvent(meeting))
        store.receiveNovaResult(response([], mode: .proposal, proposed: [.editEvent(id: meeting.id.uuidString, updates: BackendEventUpdates(title: nil,
            timeString: "16:30", endTimeString: nil, dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil))]), userText: "Muéveme la reunión")
        func line() -> ProposalLine? { store.novaPendingProposal?.lines.first }
        XCTAssertEqual(line()?.detail, "Antes: mañana \(NotificationCopy.atClock(at))")

        NovaResponder.testReferenceDate = today.addingTimeInterval(8 * 3600)
        store.refreshProposalDays()
        XCTAssertEqual(line()?.detail, "Antes: hoy \(NotificationCopy.atClock(at))")
        XCTAssertEqual(store.events.first?.startTime, at, "Leerlo de nuevo no cambia nada")
        store.confirmNovaProposal()
        XCTAssertNil(store.novaPendingProposal)
        XCTAssertEqual(store.events.first?.startTime, today.addingTimeInterval(16.5 * 3600), "Se aplica igual que anoche")

        // Lo que mientras tanto se borró en la web se sigue nombrando igual.
        let bank = FocusTask(title: "Llamar al banco", dueDate: today)
        XCTAssertTrue(store.addTask(bank))
        store.receiveNovaResult(response([.deleteTask(id: bank.id.uuidString)], requestID: "bank"), userText: "Borra lo del banco")
        store.tasks = []
        store.refreshProposalDays()
        XCTAssertEqual(line()?.title, "Llamar al banco")
    }

    func testDestructiveResponseNeedsConfirmationAndUsesActualItemLabel() {
        let store = store()
        store.receiveNovaResult(response([event()]), userText: "dentista a las 11")
        let id = try! XCTUnwrap(store.events.first?.id)
        store.receiveNovaResult(response([.deleteEvent(id: id.uuidString)]), userText: "borra dentista")
        XCTAssertEqual(store.events.count, 1)
        XCTAssertTrue(store.novaPendingProposal?.actionLabels.first?.contains("Dentista") == true)
        store.confirmNovaProposal()
        XCTAssertTrue(store.events.isEmpty)
    }

    func testOneImpossibleActionNeverLosesTheRestAndIsReported() throws {
        let store = store()
        let id = UUID().uuidString
        let impossible = BackendAction.addEvent(BackendEventCreate(title: "Control médico", timeString: "25:99", endTimeString: nil,
            dateString: "2027-09-10", section: nil, icon: "event", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
        let actions = [event(), impossible, event("Gimnasio"), .unsupported(typeName: "invalid")]
        store.receiveNovaResult(response(actions, requestID: id), userText: "dentista a las 11, control médico, gimnasio y otra cosa")
        XCTAssertEqual(Set(store.events.map(\.title)), ["Dentista", "Gimnasio"])
        XCTAssertNil(store.novaErrorMessage)
        let reply = try XCTUnwrap(store.novaMessages.last)
        XCTAssertEqual(reply.actionLabels.count, 2)
        XCTAssertTrue(reply.content.contains("«Control médico» quedó fuera: no me quedó clara la hora"), reply.content)
        XCTAssertTrue(reply.receiptNotes?.contains("Control médico") == true)
        XCTAssertFalse(reply.textBesideReceipt.contains("• "), "La lista ya se ve en el recibo")
        // El mismo encargo recibido otra vez no repite ni confunde ninguna parte.
        store.receiveNovaResult(response(actions, requestID: id), userText: "dentista a las 11, control médico, gimnasio y otra cosa")
        XCTAssertEqual(store.events.count, 2)
    }

    func testNothingUsableAsksForWhatWasMissing() {
        let store = store()
        store.receiveNovaResult(response([.unsupported(typeName: "invalid")]), userText: "haz otra cosa")
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertNotNil(store.novaErrorMessage)
        XCTAssertFalse(store.novaMessages.last?.content.contains("agendé todo") == true)
    }

    func testALongListIsSavedWholeAndEveryItemIsNamed() throws {
        let store = store()
        var actions: [BackendAction] = (0..<14).map { index in
            .addEvent(BackendEventCreate(title: "Evento \(index)", timeString: String(format: "%02d:30", 7 + index), endTimeString: nil,
                dateString: "2027-09-\(10 + index % 3)", section: nil, icon: "event", reminderOffsets: index == 0 ? [20] : nil,
                reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
        }
        actions += (0..<6).map { .addTask(BackendTaskCreate(label: "Tarea \($0)", priority: nil, category: nil, linkedEventId: nil,
            parentTaskId: nil, dateString: $0 == 0 ? "2027-09-12" : nil)) }
        store.receiveNovaResult(response(actions, requestID: UUID().uuidString), userText: "muchas cosas")
        XCTAssertEqual(store.events.count, 14)
        XCTAssertEqual(store.tasks.count, 6)
        let reply = try XCTUnwrap(store.novaMessages.last)
        XCTAssertEqual(reply.actionLabels.count, 20)
        XCTAssertTrue(reply.content.hasPrefix("Listo. Te dejé 14 eventos y 6 tareas."), reply.content)
        for title in store.events.map(\.title) + store.tasks.map(\.title) {
            XCTAssertTrue(reply.content.contains("• \(title)"), title)
            XCTAssertTrue(reply.actionLabels.contains { $0.hasPrefix(title) }, title)
        }
        XCTAssertTrue(reply.actionLabels[0].hasSuffix("07:30 · aviso 20 min antes"), reply.actionLabels[0])
        XCTAssertEqual(reply.textBesideReceipt, "Listo. Te dejé 14 eventos y 6 tareas.")
    }

    func testMixedChangesAreAllInTheReceipt() throws {
        let store = store()
        store.receiveNovaResult(response([event()]), userText: "dentista a las 11")
        let dentist = try XCTUnwrap(store.events.first)
        let task = FocusTask(title: "Comprar pan")
        XCTAssertTrue(store.addTask(task))
        let updates = BackendEventUpdates(title: nil, timeString: "12:00", endTimeString: nil, dateString: nil,
            location: nil, reminderOffsets: nil, reminderNotes: nil)
        store.receiveNovaResult(response([.editEvent(id: dentist.id.uuidString, updates: updates),
            .completeTask(id: task.id.uuidString, done: true), event("Gimnasio")], requestID: UUID().uuidString),
            userText: "dentista a las 12, ya compré el pan y gimnasio a las 11")
        let reply = try XCTUnwrap(store.novaMessages.last)
        XCTAssertEqual(reply.actionLabels.count, 3)
        XCTAssertTrue(reply.content.hasPrefix("Listo. Hice 3 cambios."), reply.content)
        for part in ["Actualicé «Dentista»", "Completé «Comprar pan»", "Gimnasio"] { XCTAssertTrue(reply.content.contains(part), part) }
    }

    func testRangeSaidInWordsKeepsItsEnd() throws {
        for (text, kept) in [("mañana de nueve a once estudio cálculo", true), ("entro a las 9 y salgo a las 11", true),
                             ("estudiar desde las 9 hasta las 11", true), ("estudiar a las 9 por dos horas", true),
                             ("estudiar mañana a las 9", false)] {
            let store = store()
            let study = BackendAction.addEvent(BackendEventCreate(title: "Estudiar cálculo", timeString: "9:00 AM", endTimeString: "11:00 AM",
                dateString: "2027-09-10", section: nil, icon: "menu_book", reminderOffsets: nil, reminderNotes: nil,
                location: nil, notes: nil, subtitle: nil))
            store.receiveNovaResult(response([study], requestID: UUID().uuidString), userText: text)
            let saved = try XCTUnwrap(store.events.first, text)
            XCTAssertEqual(saved.inferredDuration, !kept, text)
            XCTAssertEqual(saved.endTime?.timeIntervalSince(saved.startTime) == 7200, kept, text)
            XCTAssertEqual(store.novaMessages.last?.actionLabels.first?.hasSuffix("09:00–11:00"), kept, text)
        }
    }

    func testASeriesIsOneLineAndTheAppNeverInventsOne() throws {
        let store = store()
        let gym = BackendEventCreate(title: "Gimnasio", timeString: "7:00 AM", endTimeString: nil, dateString: "2027-09-13",
            section: nil, icon: "event", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        store.receiveNovaResult(response([.addRecurringEvent(gym, BackendRecurrence(pattern: "weekly", weekday: 1, count: 10, startDate: "2027-09-13")),
                                          event()], requestID: UUID().uuidString), userText: "todos los lunes gimnasio a las 7 y dentista el viernes a las 11")
        XCTAssertEqual(store.events.count, 11)
        let labels = try XCTUnwrap(store.novaMessages.last?.actionLabels)
        XCTAssertEqual(labels.count, 2)
        // Con una cantidad se dice el último día; diez lunes desde el 13 de septiembre llegan al 15 de noviembre.
        XCTAssertEqual(labels[0], "Gimnasio · todos los lunes, 07:00 · hasta el 15 de noviembre")
        // Un evento suelto sigue siendo uno aunque el mensaje hable de una rutina.
        let other = self.store()
        other.receiveNovaResult(response([event()], requestID: UUID().uuidString), userText: "todos los días tengo clases menos el viernes, que voy al dentista a las 11")
        XCTAssertEqual(other.events.count, 1)
    }

    func testDoubtfulWordsDoNotTurnAClearRequestIntoAProposal() {
        for text in ["creo que mañana tengo dentista a las 11", "tengo mucho que hacer: dentista a las 11", "¿podrías anotar dentista a las 11?"] {
            let store = store()
            store.receiveNovaResult(response([event()], requestID: UUID().uuidString), userText: text)
            XCTAssertEqual(store.events.count, 1, text)
            XCTAssertNil(store.novaPendingProposal, text)
        }
    }

    func testOnlyTheReminderIsAReminder() throws {
        let store = store()
        let alarm = BackendAction.addEvent(BackendEventCreate(title: "Llamar a mamá", timeString: "5:00 PM", endTimeString: nil,
            dateString: "2027-09-10", section: nil, icon: "alarm", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
        store.receiveNovaResult(response([alarm, event()], requestID: UUID().uuidString), userText: "recuérdame llamar a mamá a las 5 y tengo dentista a las 11")
        XCTAssertEqual(store.events.first { $0.title == "Llamar a mamá" }?.isReminder, true)
        XCTAssertNotEqual(try XCTUnwrap(store.events.first { $0.title == "Dentista" }).isReminder, true)
    }

    func testTaskDeadlineSurvivesAndRepeatingSameTaskDoesNotDuplicate() {
        let store = store()
        let task = BackendTaskCreate(label: "Comprar pan", priority: nil, category: "semana",
            linkedEventId: nil, parentTaskId: nil, dateString: "2027-09-10")
        store.receiveNovaResult(response([.addTask(task)]), userText: "comprar pan antes del viernes")
        store.receiveNovaResult(response([.addTask(task)]), userText: "comprar pan antes del viernes")
        XCTAssertEqual(store.tasks.count, 1)
        XCTAssertEqual(store.tasks.first?.dueDate, NovaTimeFormatter.parseISODate("2027-09-10"))
        XCTAssertNil(store.tasks.first?.dueTime)
    }

    func testStaleReferencePreventsPartialBatch() {
        let store = store()
        store.receiveNovaResult(response([event(), .editEvent(id: UUID().uuidString,
            updates: BackendEventUpdates(title: "Cambio", timeString: nil, endTimeString: nil,
                dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil))]),
            userText: "dentista a las 11 y cambia la reunión")
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertNotNil(store.novaErrorMessage)
    }

    func testLocationReminderNeverCreatesArbitraryTime() async {
        let store = fixtureStore([question("¿Cuando llegues a qué lugar?")])
        await sendFixture(store, "recuérdame pagar cuando llegue")
        XCTAssertTrue(store.tasks.isEmpty); XCTAssertTrue(store.events.isEmpty)
        XCTAssertTrue(store.novaMessages.last?.content.contains("lugar") == true)
    }

    func testBusyRejectsRepeatedSendAndCancelClearsProposal() {
        let store = store()
        store.isNovaTyping = true
        store.sendNovaMessage("comprar pan")
        XCTAssertTrue(store.novaMessages.isEmpty)
        store.cancelNovaRequest()
        XCTAssertFalse(store.isNovaTyping)
        store.receiveNovaResult(response([], mode: .proposal, proposed: [event()]), userText: "dentista a las 11")
        store.cancelNovaRequest()
        store.confirmNovaProposal()
        XCTAssertTrue(store.events.isEmpty)
    }

    func testRemoteTaskForTomorrowKeepsDateWithoutTime() async {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        let task = BackendTaskCreate(label: "Estudiar economía", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil,
            dateString: NovaTimeFormatter.formatISODate(from: tomorrow))
        let store = fixtureStore([response([.addTask(task)])])
        await sendFixture(store, "mañana tengo que estudiar economía")
        XCTAssertEqual(store.tasks.count, 1); XCTAssertTrue(store.events.isEmpty)
        XCTAssertTrue(store.tasks.first?.dueDate.map(Calendar.current.isDateInTomorrow) == true)
        XCTAssertNil(store.tasks.first?.dueTime)
    }

    func testRemoteDeadlineBeforeFriday() async {
        let task = BackendTaskCreate(label: "Entregar informe", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil, dateString: "2027-09-10")
        let store = fixtureStore([response([.addTask(task)])])
        await sendFixture(store, "tengo que entregar el informe antes del viernes")
        XCTAssertEqual(store.tasks.count, 1)
        XCTAssertEqual(store.tasks.first?.dueDate.map { Calendar.current.component(.weekday, from: $0) }, 6)
        XCTAssertNil(store.tasks.first?.dueTime)
    }

    func testMultipleGoalsAndReminderOffsetsRequireRemoteInterpretation() {
        for message in ["mañana dentista a las 11 y comprar pan", "mañana dentista a las 11, avísame 30 minutos antes"] {
            let store = store()
            store.sendNovaMessage(message)
            XCTAssertTrue(store.events.isEmpty)
            XCTAssertTrue(store.tasks.isEmpty)
            // Sin cuenta nada se interpreta en el iPhone: se ofrece crearla.
            XCTAssertEqual(store.novaAccountGateText, message)
            XCTAssertNil(store.novaErrorMessage)
            XCTAssertFalse(NovaLocalRoutingPolicy.decide(message).permitsLocalMutation)
        }
    }

    func testRemoteTimeClarificationCompletesOriginalEvent() async {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        let store = fixtureStore([question("¿A qué hora tienes dentista mañana?"), response([fixtureEvent(day: tomorrow, hour: 11)])])
        await sendFixture(store, "mañana tengo dentista")
        XCTAssertTrue(store.events.isEmpty)
        await sendFixture(store, "a las 11 de la mañana")
        XCTAssertEqual(store.events.count, 1)
        XCTAssertEqual(store.events.first?.title, "Dentista")
        XCTAssertEqual(store.events.first.map { Calendar.current.component(.hour, from: $0.startTime) }, 11)
        XCTAssertTrue(store.events.first.map { Calendar.current.isDateInTomorrow($0.startTime) } == true)
    }

    func testRemoteLocationLimitationCanBeResolvedWithTime() async {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        let store = fixtureStore([question("¿A qué hora quieres que te avise?"), response([fixtureEvent("Pagar", day: tomorrow, hour: 19)])])
        await sendFixture(store, "recuérdame pagar cuando llegue a casa")
        await sendFixture(store, "mañana a las 7 de la tarde")
        XCTAssertEqual(store.events.count, 1)
        XCTAssertEqual(store.events.first?.title, "Pagar")
    }

    func testLocalOrganizingAndEmotionalMessagesDoNotCreateItems() {
        let store = store()
        for message in ["ordena mis pendientes", "estoy saturado", "quizás mañana vaya al gimnasio"] {
            store.sendNovaMessage(message)
            XCTAssertTrue(store.events.isEmpty, message)
            XCTAssertTrue(store.tasks.isEmpty, message)
        }
    }

    func testRepeatedTaskResponseDoesNotDuplicate() {
        let store = store()
        let task = BackendTaskCreate(label: "Comprar pan", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil)
        let result = response([.addTask(task)], requestID: UUID().uuidString)
        store.receiveNovaResult(result, userText: "comprar pan")
        store.receiveNovaResult(result, userText: "comprar pan")
        XCTAssertEqual(store.tasks.count, 1)
    }

    func testDisabledMemoryDoesNotLearnFromCapture() {
        let store = store()
        let previous = NovaMemoryStore.shared.activeMemories
        store.sendNovaMessage("Juan es mi jefe")
        XCTAssertEqual(NovaMemoryStore.shared.activeMemories, previous)
    }

    func testVerifiedActionRetainsQuestionForAnotherInstruction() {
        let store = store()
        var result = response([event()])
        result.followUpQuestion = "¿A qué hora quieres ir al gimnasio?"
        store.receiveNovaResult(result, userText: "dentista a las 11 y luego gimnasio")
        XCTAssertEqual(store.events.count, 1)
        XCTAssertEqual(store.novaMessages.last?.content, result.followUpQuestion)
    }

    func testInvalidCalendarDatesAndTimesAreRejected() {
        XCTAssertNil(NovaTimeFormatter.parseISODate("2026-02-30"))
        XCTAssertNil(NovaTimeFormatter.parseISODate("2026-13-10"))
        XCTAssertNotNil(NovaTimeFormatter.parseISODate("2028-02-29"))
        XCTAssertNil(NovaTimeFormatter.parseHourMinute("0 PM"))
        XCTAssertNil(NovaTimeFormatter.parseHourMinute("13 AM"))
        XCTAssertEqual(NovaTimeFormatter.parseHourMinute("12 AM")?.0, 0)
    }
}

/// Permission continuations and recognition callbacks are synthetic; these tests never start audio.
@MainActor
final class NovaDictationLifecycleTests: XCTestCase {
    private func service(
        status: @escaping () async -> NovaLiveService.AuthorizationCombined = { .notDetermined },
        speech: @escaping () async -> Bool = { false },
        microphone: @escaping () async -> Bool = { false }
    ) -> NovaLiveService {
        NovaLiveService(permissions: .init(currentStatus: status, requestSpeech: speech,
                                          requestMicrophone: microphone))
    }

    /// A microphone whose start-up the test resolves by hand. No audio hardware is touched.
    private final class ManualMicrophone {
        typealias Opened = Result<AVAudioEngine, NovaLiveService.Microphone.Failure>
        var opening: CheckedContinuation<Opened, Never>?
        var closed = 0
        let requested: XCTestExpectation

        init(_ requested: XCTestExpectation) { self.requested = requested }

        var microphone: NovaLiveService.Microphone {
            .init(open: { _, _ in
                await withCheckedContinuation { self.opening = $0; self.requested.fulfill() }
            }, close: { _, _ in self.closed += 1 })
        }
    }

    private func opening(_ manual: ManualMicrophone) -> NovaLiveService {
        NovaLiveService(permissions: .init(currentStatus: { .authorized }, requestSpeech: { true },
                                          requestMicrophone: { true }), microphone: manual.microphone)
    }

    private final class ManualListener: VoiceListener {
        var update: (@MainActor (NovaLiveService.RecognitionUpdate) -> Void)?
        var started: () -> Void = {}
        func append(_ buffer: AVAudioPCMBuffer) {}
        func end() {}
        func cancel() {}
        @MainActor func start(_ update: @escaping @MainActor (NovaLiveService.RecognitionUpdate) -> Void) {
            self.update = update
            started()
        }
    }

    func testMicrophoneOpensOffTheMainThreadAndThenListens() async {
        let manual = ManualMicrophone(expectation(description: "microphone opening"))
        let service = opening(manual)
        service.lastSyllable = 0
        let generation = service.sessionGeneration
        let task = Task { await service.openMicrophone(for: generation, listener: ManualListener()) }
        await fulfillment(of: [manual.requested], timeout: 1)
        // The main actor is free here: the screen keeps moving while the hardware starts.
        XCTAssertEqual(service.state, .requestingPermissions)
        XCTAssertFalse(service.isAskingPermission, "Opening the microphone is not a permission request")
        manual.opening?.resume(returning: .success(AVAudioEngine()))
        await task.value
        XCTAssertEqual(service.state, .listening)
        XCTAssertEqual(manual.closed, 0)
        service.stop()
        XCTAssertEqual(service.state, .processing)
        XCTAssertEqual(manual.closed, 1, "Done releases the microphone at once")
        service.cancel()
        XCTAssertEqual(manual.closed, 1, "A microphone is closed exactly once")
    }

    /// El dedo llega antes de que termine la última sílaba: cerrar en ese instante la corta.
    func testTheLastSyllableIsStillHeardAfterStopping() async {
        let voice = ReplayedVoice()
        voice.service.lastSyllable = 0.3
        await voice.service.beginDictation()
        voice.say("Llamar a mi herma")
        voice.service.stop()
        XCTAssertEqual(voice.service.state, .processing)
        XCTAssertEqual(voice.closed, 0)
        voice.say("Llamar a mi hermano")
        for _ in 0..<30 where voice.closed == 0 { try? await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertEqual(voice.closed, 1)
        voice.say("Llamar a mi hermano", final: true)
        XCTAssertEqual(voice.service.state, .idle)
        XCTAssertEqual(voice.service.transcript, "Llamar a mi hermano")
        XCTAssertEqual(voice.closed, 1, "Se cierra una sola vez")
    }

    func testCancellingInThatInstantClosesTheMicrophoneOnce() async {
        let voice = ReplayedVoice()
        await voice.service.beginDictation()
        voice.service.stop()
        voice.service.cancel()
        XCTAssertEqual(voice.closed, 1)
        try? await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(voice.closed, 1)
        XCTAssertEqual(voice.service.state, .idle)
    }

    func testCancellingWhileMicrophoneOpensNeverLeavesItOpen() async {
        let manual = ManualMicrophone(expectation(description: "microphone opening"))
        let service = opening(manual)
        let generation = service.sessionGeneration, listener = ManualListener()
        listener.started = { XCTFail("A cancelled dictation must not start recognition") }
        let task = Task { await service.openMicrophone(for: generation, listener: listener) }
        await fulfillment(of: [manual.requested], timeout: 1)
        service.cancel()
        manual.opening?.resume(returning: .success(AVAudioEngine()))
        await task.value
        XCTAssertEqual(manual.closed, 1)
        XCTAssertEqual(service.state, .idle)
    }

    func testACancelledTaskClosesALateMicrophone() async {
        let manual = ManualMicrophone(expectation(description: "microphone opening"))
        let service = opening(manual)
        let generation = service.sessionGeneration
        let task = Task { await service.openMicrophone(for: generation, listener: ManualListener()) }
        await fulfillment(of: [manual.requested], timeout: 1)
        task.cancel()
        manual.opening?.resume(returning: .success(AVAudioEngine()))
        await task.value
        XCTAssertEqual(manual.closed, 1)
        XCTAssertEqual(service.state, .idle)
    }

    func testMicrophoneThatCannotOpenReportsItAndStaysClosed() async {
        let manual = ManualMicrophone(expectation(description: "microphone opening"))
        let service = opening(manual)
        let generation = service.sessionGeneration
        let task = Task { await service.openMicrophone(for: generation, listener: ManualListener()) }
        await fulfillment(of: [manual.requested], timeout: 1)
        manual.opening?.resume(returning: .failure(.session))
        await task.value
        XCTAssertEqual(service.state, .error("No pude activar el micrófono. Intenta otra vez."))
        XCTAssertEqual(manual.closed, 0)
    }

    func testCancelDuringSpeechPermissionDoesNotRequestMicrophone() async {
        let requested = expectation(description: "speech permission suspended")
        var continuation: CheckedContinuation<Bool, Never>?
        var microphoneRequests = 0
        let service = service(speech: {
            await withCheckedContinuation { continuation = $0; requested.fulfill() }
        }, microphone: { microphoneRequests += 1; return true })
        let task = Task { await service.requestAuthorization() }
        await fulfillment(of: [requested], timeout: 1)
        service.cancel()
        continuation?.resume(returning: true)
        let granted = await task.value
        XCTAssertFalse(granted)
        XCTAssertEqual(microphoneRequests, 0)
        XCTAssertEqual(service.state, .idle)
    }

    func testCancelDuringMicrophonePermissionCannotResumeSession() async {
        let requested = expectation(description: "microphone permission suspended")
        var continuation: CheckedContinuation<Bool, Never>?
        let service = service(speech: { true }, microphone: {
            await withCheckedContinuation { continuation = $0; requested.fulfill() }
        })
        let task = Task { await service.requestAuthorization() }
        await fulfillment(of: [requested], timeout: 1)
        service.cancel()
        continuation?.resume(returning: true)
        let granted = await task.value
        XCTAssertFalse(granted)
        XCTAssertEqual(service.state, .idle)
    }

    func testTaskCancellationDuringPermissionStopsBeforeMicrophone() async {
        let requested = expectation(description: "speech permission suspended")
        var continuation: CheckedContinuation<Bool, Never>?
        var microphoneRequests = 0
        let service = service(speech: {
            await withCheckedContinuation { continuation = $0; requested.fulfill() }
        }, microphone: { microphoneRequests += 1; return true })
        let task = Task { await service.requestAuthorization() }
        await fulfillment(of: [requested], timeout: 1)
        task.cancel()
        continuation?.resume(returning: true)
        let granted = await task.value
        XCTAssertFalse(granted)
        XCTAssertEqual(microphoneRequests, 0)
        XCTAssertEqual(service.state, .idle)
    }

    func testCancelledStartCannotActivateAudioAfterAuthorizationLookup() async {
        let requested = expectation(description: "authorization lookup suspended")
        var continuation: CheckedContinuation<NovaLiveService.AuthorizationCombined, Never>?
        let service = service(status: {
            await withCheckedContinuation { continuation = $0; requested.fulfill() }
        })
        let task = Task { await service.start() }
        await fulfillment(of: [requested], timeout: 1)
        service.cancel()
        continuation?.resume(returning: .authorized)
        await task.value
        XCTAssertEqual(service.state, .idle)
        XCTAssertTrue(service.transcript.isEmpty)
    }

    func testACancelledDictationCannotAskPermissionsAfterAuthorizationLookup() async {
        let requested = expectation(description: "authorization lookup suspended")
        var continuation: CheckedContinuation<NovaLiveService.AuthorizationCombined, Never>?
        var speechRequests = 0
        let service = service(status: {
            await withCheckedContinuation { continuation = $0; requested.fulfill() }
        }, speech: { speechRequests += 1; return true })
        let task = Task { await service.beginDictation() }
        await fulfillment(of: [requested], timeout: 1)
        service.cancel()
        continuation?.resume(returning: .notDetermined)
        await task.value
        XCTAssertEqual(speechRequests, 0)
        XCTAssertEqual(service.state, .idle)
    }

    func testDictationCancelledDuringSpeechDialogNeverContinuesToMicrophone() async {
        let requested = expectation(description: "speech permission suspended")
        var continuation: CheckedContinuation<Bool, Never>?
        var microphoneRequests = 0
        let service = service(speech: {
            await withCheckedContinuation { continuation = $0; requested.fulfill() }
        }, microphone: { microphoneRequests += 1; return true })
        let task = Task { await service.beginDictation() }
        await fulfillment(of: [requested], timeout: 1)
        service.cancel()
        continuation?.resume(returning: true)
        await task.value
        XCTAssertEqual(microphoneRequests, 0)
        XCTAssertEqual(service.state, .idle)
    }

    func testSupersededPermissionResultDoesNotOverwriteNewDenial() async {
        let requested = expectation(description: "first speech permission suspended")
        var continuation: CheckedContinuation<Bool, Never>?
        var speechRequests = 0
        let service = service(speech: {
            speechRequests += 1
            if speechRequests == 1 {
                return await withCheckedContinuation { continuation = $0; requested.fulfill() }
            }
            return false
        })
        let first = Task { await service.requestAuthorization() }
        await fulfillment(of: [requested], timeout: 1)
        let secondGranted = await service.requestAuthorization()
        XCTAssertFalse(secondGranted)
        XCTAssertEqual(service.state, .denied)
        continuation?.resume(returning: true)
        let firstGranted = await first.value
        XCTAssertFalse(firstGranted)
        XCTAssertEqual(service.state, .denied)
    }

    /// Entrega a mano los resultados del reconocedor, con el micrófono siempre abierto.
    @MainActor private final class ReplayedVoice {
        private var listeners: [ManualListener] = []
        var updates: [(NovaLiveService.RecognitionUpdate) -> Void] { listeners.compactMap(\.update) }
        private(set) var closed = 0
        lazy var service = NovaLiveService(
            permissions: .init(currentStatus: { .authorized }, requestSpeech: { true }, requestMicrophone: { true }),
            microphone: .init(open: { _, _ in .success(AVAudioEngine()) }, close: { [weak self] _, _ in self?.closed += 1 }),
            recognition: .init(unavailable: { nil }, listener: { [weak self] in
                let next = ManualListener()
                self?.listeners.append(next)
                return next
            }))

        func say(_ text: String?, closes: Bool = false, final: Bool = false, error: Int? = nil) {
            updates.last?(.init(text: text, closesPhrase: closes, isFinal: final, error: error.map { NSError(domain: "voice-test", code: $0) }))
        }
        func waitForRun(_ count: Int) async {
            for _ in 0..<60 where updates.count < count { try? await Task.sleep(nanoseconds: 50_000_000) }
        }
    }

    /// Los audífonos solo importan mientras graba: al terminar, el micrófono ya se cerró a propósito.
    func testHeadphonesOnlyMatterWhileRecording() async {
        let unplugged = AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
        let voice = ReplayedVoice()
        voice.service.lastSyllable = 0
        await voice.service.beginDictation()
        voice.say("Llamar a mi")
        voice.service.stop()
        voice.service.handleRouteChange(reason: unplugged)
        voice.say("Llamar a mi hermano a las 9", final: true)
        XCTAssertEqual(voice.service.transcript, "Llamar a mi hermano a las 9")
        XCTAssertNil(voice.service.notice)
        // El motor de esta prueba nunca graba: igual que uno que se detuvo.
        await voice.service.beginDictation()
        voice.say("Comprar")
        voice.service.handleRouteChange(reason: unplugged)
        XCTAssertEqual(voice.service.state, .processing)
        voice.say("Comprar pan", final: true)
        XCTAssertEqual(voice.service.transcript, "Comprar pan")
        XCTAssertEqual(voice.service.notice, "El iPhone cambió de micrófono. Tu texto sigue aquí; toca el micrófono para seguir.")
        // Mientras se abre todavía no hay nada que cortar.
        let manual = ManualMicrophone(expectation(description: "microphone opening"))
        let service = opening(manual)
        let task = Task { await service.openMicrophone(for: service.sessionGeneration, listener: ManualListener()) }
        await fulfillment(of: [manual.requested], timeout: 1)
        service.handleRouteChange(reason: unplugged)
        XCTAssertEqual(service.state, .requestingPermissions, "Sigue abriendo")
        manual.opening?.resume(returning: .success(AVAudioEngine()))
        await task.value
        XCTAssertNotEqual(service.state, .listening, "Si quedó sin grabar, no hace como que escucha")
        service.cancel()
    }

    /// El iPhone transcribe uno a la vez: empezar en el otro campo no deja al primero esperando.
    func testStartingInTheOtherFieldFinishesTheFirst() async {
        let first = ReplayedVoice(), second = ReplayedVoice()
        await first.service.beginDictation()
        first.say("Comprar pan")
        first.service.stop()
        XCTAssertEqual(first.service.state, .processing)
        await second.service.beginDictation()
        XCTAssertEqual(first.service.state, .idle)
        XCTAssertEqual(first.service.transcript, "Comprar pan")
        XCTAssertEqual(second.service.state, .listening)
        second.service.cancel()
    }

    /// Cada vez que deja de escuchar sin que la persona lo pida, dice por qué.
    func testStoppingOnItsOwnAlwaysSaysWhy() {
        func stopped(saying words: String?, by stop: (NovaLiveService) -> Void) -> String? {
            let service = NovaLiveService()
            service.beginListening(at: 100)
            let generation = service.sessionGeneration
            if let words { service.receiveRecognitionUpdate(text: words, isFinal: false, error: nil, generation: generation) }
            stop(service)
            XCTAssertEqual(service.state, .processing)
            service.receiveRecognitionUpdate(text: words ?? "", isFinal: true, error: nil, generation: generation)
            XCTAssertEqual(service.state, .idle)
            XCTAssertEqual(service.transcript, words ?? "")
            return service.notice
        }
        // Hablando sin parar: a los 5 minutos se cierra, y antes lo hacía en silencio.
        func fiveMinutes(_ service: NovaLiveService) {
            service.receiveSound(.init(decibels: [-25]), generation: service.sessionGeneration, uptime: 400.9)
            service.checkSilence(at: 401)
        }
        XCTAssertEqual(stopped(saying: "Comprar pan", by: fiveMinutes),
                       "Dejé de escuchar a los 5 minutos. Tu texto sigue aquí; toca el micrófono para seguir.")
        XCTAssertNil(stopped(saying: "Comprar pan") { $0.stop() }, "Si la persona terminó, no hay nada que explicar")
        XCTAssertNotNil(stopped(saying: nil) { $0.stop() })
        XCTAssertNil(stopped(saying: nil) { $0.pauseForInterruption(.leftScreen) })
        for reason in [NovaLiveService.Interruption.audioSession, .routeChanged, .mediaServicesReset] {
            let heard = stopped(saying: "Comprar pan") { $0.pauseForInterruption(reason) }
            let empty = stopped(saying: nil) { $0.pauseForInterruption(reason) }
            XCTAssertEqual(heard?.hasSuffix("Tu texto sigue aquí; toca el micrófono para seguir."), true, heard ?? "nada")
            XCTAssertEqual(empty?.hasSuffix("Toca el micrófono para volver a dictar."), true, empty ?? "nada")
        }
        // El reconocedor terminó solo, con error o sin él.
        for error in [nil, NSError(domain: "kAFAssistantErrorDomain", code: 1101)] {
            let service = NovaLiveService()
            service.beginListening(at: 100)
            service.receiveRecognitionUpdate(text: "Comprar pan", isFinal: error == nil, error: error, generation: service.sessionGeneration)
            XCTAssertEqual(service.state, .idle)
            XCTAssertEqual(service.notice, "El dictado se detuvo. Tu texto sigue aquí; toca el micrófono para seguir.")
        }
    }

    func testPausesNeverEraseWhatWasSaid() async {
        let voice = ReplayedVoice()
        await voice.service.beginDictation()
        XCTAssertEqual(voice.service.state, .listening)
        voice.say("Mañana"); voice.say("Mañana tengo clases a las 8"); voice.say("Mañana tengo clases a las 8", closes: true)
        voice.say("A las 3"); voice.say("A las 3 dentista"); voice.say("A las 3 dentista", closes: true)
        voice.say("Y tengo que ir al"); voice.say("Y tengo que ir al", closes: true)
        voice.say("Banco"); voice.say("Banco", closes: true)
        XCTAssertEqual(voice.service.transcript, "Mañana tengo clases a las 8, a las 3 dentista, y tengo que ir al banco")
        voice.service.stop()
        // El último resultado de Apple puede llegar vacío.
        voice.say("", final: true)
        XCTAssertEqual(voice.service.state, .idle)
        XCTAssertEqual(voice.service.transcript, "Mañana tengo clases a las 8, a las 3 dentista, y tengo que ir al banco")
        XCTAssertEqual(voice.closed, 1)
    }

    /// Lo que el iPhone todavía puede corregir se ve en gris; lo que ya no cambia, firme.
    func testWordsSettleWhenTheirPhraseEndsOrTheyStopChanging() async {
        let voice = ReplayedVoice()
        await voice.service.beginDictation()
        func settled() -> String { (voice.service.transcript as NSString).substring(to: voice.service.settled) }
        voice.say("Mañana a las 3")
        XCTAssertEqual(settled(), "")
        voice.say("Mañana a las 3 dentista", closes: true)
        XCTAssertEqual(settled(), "Mañana a las 3 dentista", "Una frase terminada ya no cambia")
        voice.say("Comprar pan")
        XCTAssertEqual(settled(), "Mañana a las 3 dentista,", "Lo que se está diciendo sigue en duda")
        voice.service.checkSilence(at: ProcessInfo.processInfo.systemUptime + 1.1)
        XCTAssertEqual(settled(), "Mañana a las 3 dentista, comprar pan", "Un segundo igual también la afirma")
        voice.say("Comprar pan y")
        XCTAssertEqual(settled(), "Mañana a las 3 dentista, comprar pan", "Lo firme no vuelve a estar en duda")
        voice.service.stop()
        voice.say("Comprar pan y leche", final: true)
        XCTAssertEqual(settled(), "Mañana a las 3 dentista, comprar pan y leche")
    }

    /// El iPhone transcribe con atraso: con el micrófono cerrado, la última frase
    /// sigue llegando de a poco y no se corta a la mitad.
    func testTheLastSentenceIsWaitedForWhileItKeepsArriving() async {
        let voice = ReplayedVoice()
        // Seis veces lo que hay entre una frase y otra: con el Mac ocupado, medio segundo puede ser uno y medio.
        voice.service.quietBeforeFinishing = 3
        await voice.service.beginDictation()
        voice.say("El sábado cumpleaños a las 9")
        voice.service.stop()
        for more in [" de la noche", " de la noche y el domingo", " de la noche y el domingo salir a correr", " de la noche y el domingo salir a correr a las 10"] {
            try? await Task.sleep(nanoseconds: 500_000_000)
            XCTAssertEqual(voice.service.state, .processing)
            voice.say("El sábado cumpleaños a las 9" + more)
        }
        for _ in 0..<100 where voice.service.state == .processing { try? await Task.sleep(nanoseconds: 100_000_000) }
        XCTAssertEqual(voice.service.state, .idle, "Sin el resultado final termina solo")
        XCTAssertEqual(voice.service.transcript, "El sábado cumpleaños a las 9 de la noche y el domingo salir a correr a las 10")
    }

    func testARecognizerThatStopsOnItsOwnKeepsListeningWithTheSameText() async {
        let voice = ReplayedVoice()
        await voice.service.beginDictation()
        voice.say("Comprar pan"); voice.say(nil, error: 1101)
        await voice.waitForRun(2)
        XCTAssertEqual(voice.updates.count, 2)
        XCTAssertEqual(voice.service.state, .listening)
        // Un aviso atrasado del reconocimiento anterior no cuenta.
        voice.updates[0](.init(text: "Otra cosa", isFinal: true))
        voice.say("Llamar a mamá"); voice.say("Llamar a mamá", final: true)
        await voice.waitForRun(3)
        XCTAssertEqual(voice.service.transcript, "Comprar pan, llamar a mamá")
        // Tres intentos seguidos sin una palabra: se detiene, avisa y conserva el texto.
        for run in 3...5 {
            await voice.waitForRun(run)
            voice.say(nil, error: 1101)
        }
        XCTAssertEqual(voice.service.state, .idle)
        XCTAssertNotNil(voice.service.notice)
        XCTAssertEqual(voice.service.transcript, "Comprar pan, llamar a mamá")
        XCTAssertEqual(voice.closed, 1)
    }

    /// Lo que se arregla en los ajustes del iPhone se dice así, sin culpar al audio
    /// ni hacer repetir a la persona.
    func testAProblemWithTheIPhoneDictationSaysWhereToFixIt() async {
        for code in [102, 201] {
            let voice = ReplayedVoice()
            await voice.service.beginDictation()
            voice.updates.last?(.init(text: nil, error: NSError(domain: "kLSRErrorDomain", code: code)))
            guard case .error(let text) = voice.service.state else { return XCTFail("\(voice.service.state)") }
            XCTAssertTrue(text.contains("Ajustes > General > Teclado"), text)
            XCTAssertEqual(voice.updates.count, 1, "Volver a intentar no lo arregla")
        }
        // Este a veces es pasajero: se reintenta antes de decirlo.
        let voice = ReplayedVoice()
        await voice.service.beginDictation()
        for run in 1...4 {
            await voice.waitForRun(run)
            voice.updates.last?(.init(text: nil, error: NSError(domain: "kAFAssistantErrorDomain", code: 1101)))
        }
        guard case .error(let text) = voice.service.state else { return XCTFail("\(voice.service.state)") }
        XCTAssertEqual(voice.updates.count, 4)
        XCTAssertTrue(text.contains("Ajustes > General > Teclado"), text)
    }

    /// Quien descarga el español en Ajustes y vuelve no tiene que cerrar Focus.
    func testSpanishDownloadedMeanwhileIsFoundOnTheNextTry() {
        var downloaded: Set<String> = []
        let spanish = ["es_CL", "es_MX", "es_US", "es_ES"]
        func choose(_ current: String?) -> String? {
            NovaLiveService.choose(keeping: current, hasModel: { downloaded.contains($0) }, from: spanish)
        }
        let first = choose(nil)
        XCTAssertEqual(first, "es_CL", "Sin ninguno descargado queda el de Chile")
        downloaded = ["es_ES"]
        XCTAssertEqual(choose(first), "es_ES")
        downloaded = ["es_MX", "es_ES"]
        XCTAssertEqual(choose("es_ES"), "es_ES", "El que ya sirve no se cambia")
        XCTAssertNil(NovaLiveService.choose(keeping: String?.none, hasModel: { _ in true }, from: [String]()))
    }

    /// El simulador no tiene modelos de voz: es el caso de quien nunca activó Dictado.
    func testWithoutTheSpanishModelItExplainsTheDownload() async throws {
        let service = NovaLiveService(
            permissions: .init(currentStatus: { .authorized }, requestSpeech: { true }, requestMicrophone: { true }),
            microphone: .init(open: { _, _ in .success(AVAudioEngine()) }, close: { _, _ in }))
        await service.beginDictation()
        defer { service.cancel() }
        guard case .error(let text) = service.state else { throw XCTSkip("Este equipo sí tiene el español para dictar") }
        XCTAssertEqual(text, NovaLiveService.missingSpanish)
        XCTAssertFalse(text.contains("no está disponible en este iPhone"))
    }

    func testPhrasesJoinAsOneTextForTheAssistant() {
        for (left, right, expected) in [
            ("Tengo que ir al dentista", "Mañana a las 9", "Tengo que ir al dentista, mañana a las 9"),
            ("Tengo que ir al", "Dentista", "Tengo que ir al dentista"), ("Pagar el", "IVA", "Pagar el IVA"),
            ("Cena con", "Juan Pérez", "Cena con Juan Pérez"), ("Listo.", "Mañana voy", "Listo. Mañana voy"),
            ("Comprar pan,", "Leche", "Comprar pan, leche"), ("", "Hola", "Hola"), ("Hola", "", "Hola"),
            ("Reunión", "Con Pedro", "Reunión, con Pedro"), ("Cena", "El Loco Andrés", "Cena, el Loco Andrés")] {
            XCTAssertEqual(VoiceTranscript.join(left, right), expected)
        }
    }

    /// Mientras se dice «salmón», el iPhone alcanza a entender «sal».
    func testAWordThatGrowsDoesNotEraseThePreviousPhrase() {
        var text = VoiceTranscript()
        text.receive("Comprar sal", closes: true)
        text.receive("Comprar sal", closes: false)
        XCTAssertEqual(text.text, "Comprar sal")
        text.receive("Comprar salmón", closes: false)
        XCTAssertEqual(text.text, "Comprar sal, comprar salmón")
        text.receive("Comprar salmón", closes: true)
        XCTAssertEqual(text.text, "Comprar sal, comprar salmón")
        XCTAssertEqual(text.closedText, text.text)
        var again = VoiceTranscript()
        again.receive("A las 3", closes: true)
        again.receive("A las 3 dentista", closes: false)
        XCTAssertEqual(again.closedText, "")
        again.receive("A las 3 dentista", closes: true)
        XCTAssertEqual(again.text, "A las 3 dentista", "Lo que llega ampliado queda una vez")
    }

    /// Un teléfono o un precio se escribe primero con letras y después en cifras: queda una vez.
    func testNumbersRewrittenInFiguresAreWrittenOnce() {
        for (spoken, figures) in [("Nueve ocho siete seis cinco", "98765"), ("9 8 7 6 5", "98765"),
                                  ("Treinta y cinco mil pesos", "$35.000"), ("Ciento veinte mil pesos", "$120.000"),
                                  ("Dos millones de pesos", "$2.000.000"), ("Un millón de pesos", "$1.000.000"),
                                  ("Veintiún mil pesos justos", "$21.000 justos"),
                                  ("Doscientas cincuenta mil personas", "250.000 personas"),
                                  ("Más cinco seis nueve ocho", "+56 98"),
                                  ("El número es nueve ocho siete seis cinco", "El número es 98765")] {
            var text = VoiceTranscript()
            text.receive("Anota esto", closes: true)
            text.receive(spoken, closes: false)
            text.receive(figures, closes: true)
            XCTAssertEqual(text.phrases, ["Anota esto", figures], spoken)
        }
        // Una frase nueva que empieza con un número no borra la anterior, aunque falte el aviso de cierre.
        for (before, next) in [("Una reunión con Pedro mañana", "9 de la noche"), ("Llamar a mi hermano hoy", "3 cosas más"),
                               ("Más tarde llamar al banco", "15 minutos antes")] {
            var text = VoiceTranscript()
            text.receive(before, closes: false)
            text.receive(String(next.prefix(1)), closes: false)
            text.receive(next, closes: true)
            XCTAssertEqual(text.phrases, [before, next])
        }
    }

    /// «Veintidós… veintidós»: una cifra que vuelve después de una pausa es parte del número.
    func testAPhoneNumberKeepsTheFiguresThatRepeat() {
        var text = VoiceTranscript(), now = 0.0
        func say(_ phrase: String) {
            now += 1
            text.receive(phrase, closes: false, at: now)
            text.receive(phrase, closes: true, at: now + 0.2)
        }
        for phrase in ["Su número es", "22", "22", "45", "67"] { say(phrase) }
        XCTAssertEqual(text.phrases, ["Su número es", "22", "22", "45", "67"])
        // Lo que el iPhone entrega otra vez apenas cierra, o al final, sigue quedando una vez.
        text.receive("67", closes: false, at: now + 0.3)
        text.receive("67", closes: true, at: now + 0.4)
        text.receive("67", closes: true, isFinal: true, at: now + 3)
        XCTAssertEqual(text.phrases, ["Su número es", "22", "22", "45", "67"])

        // Corregirse no es repetir, y un reconocedor que acumula tampoco.
        var fixed = VoiceTranscript()
        for (index, phrase) in ["Comprar", "leche", "leche condensada"].enumerated() {
            fixed.receive(phrase, closes: false, at: Double(index) * 2)
            fixed.receive(phrase, closes: true, at: Double(index) * 2 + 0.2)
        }
        XCTAssertEqual(fixed.phrases, ["Comprar", "leche condensada"])
        var grows = VoiceTranscript()
        grows.receive("22", closes: true, at: 1)
        grows.receive("22", closes: false, at: 3)
        grows.receive("22 45", closes: true, at: 4)
        XCTAssertEqual(grows.text, "22 45")
    }

    /// Porcentajes, decimales y correos también se dicen con palabras y llegan en cifras.
    func testPercentagesDecimalsAndEmailsAreWrittenOnce() {
        for (spoken, written) in [("Cien por ciento seguro", "100% seguro"), ("Tres coma cinco por ciento", "3,5%"),
                                  ("Dos punto uno millones", "2,1 millones"), ("Ana arroba correo punto com", "ana@correo.com")] {
            var text = VoiceTranscript()
            text.receive("Anota esto", closes: true)
            text.receive(spoken, closes: false)
            text.receive(written, closes: true)
            XCTAssertEqual(text.phrases, ["Anota esto", written], spoken)
        }
        // El tramo que sigue puede partir solo con un signo: la app se cerraba.
        for sign in ["@", ".", ","] {
            var text = VoiceTranscript()
            text.receive("Mi correo es Ana Pérez", closes: false)
            text.receive(sign, closes: false)
            text.receive("ana@correo.com", closes: true)
            XCTAssertTrue(text.text.contains("ana@correo.com"), sign)
        }
        var text = VoiceTranscript()
        text.receive("Una por una revisar las cajas de la bodega", closes: false)
        text.receive("9 de la noche", closes: true)
        XCTAssertEqual(text.phrases, ["Una por una revisar las cajas de la bodega", "9 de la noche"])
    }

    /// Cuatro minutos hablando: cada palabra nueva cuesta lo mismo que la primera.
    func testAVeryLongDictationStaysFast() {
        var text = VoiceTranscript()
        for count in 1...75 { text.receive("cosa número \(count) que tengo que hacer mañana", closes: true) }
        let started = ProcessInfo.processInfo.systemUptime
        for count in 1...40 {
            text.receive("comprar pan y leche \(count)", closes: false)
            XCTAssertTrue(text.text.hasPrefix(text.closedText))
        }
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - started, 2)
    }

    func testAVeryLongDictationKeepsEveryPhraseOnce() {
        var text = VoiceTranscript()
        let phrases = (1...40).map { "cosa número \($0) que tengo que hacer esta semana" }
        for phrase in phrases {
            let words = phrase.split(separator: " ")
            for count in 1...words.count { text.receive(words.prefix(count).joined(separator: " "), closes: false) }
            text.receive(phrase, closes: true)
            text.receive("", closes: false)
        }
        XCTAssertEqual(text.text, phrases.joined(separator: ", "))
    }

    func testOldRecognitionFinalAndErrorCannotContaminateNewTranscript() {
        let service = service()
        let oldGeneration = service.sessionGeneration
        service.cancel()
        service.state = .listening
        let currentGeneration = service.sessionGeneration
        service.receiveRecognitionUpdate(text: "Texto nuevo", isFinal: false, error: nil,
                                         generation: currentGeneration)
        service.receiveRecognitionUpdate(text: "Texto viejo", isFinal: true,
            error: NSError(domain: "speech-test", code: 1), generation: oldGeneration)
        XCTAssertEqual(service.transcript, "Texto nuevo")
        XCTAssertEqual(service.state, .listening)
        service.receiveRecognitionUpdate(text: "Texto final", isFinal: true, error: nil,
                                         generation: currentGeneration)
        XCTAssertEqual(service.transcript, "Texto final")
        XCTAssertEqual(service.state, .idle)
        service.receiveRecognitionUpdate(text: "Callback posterior", isFinal: false, error: nil,
                                         generation: currentGeneration)
        XCTAssertEqual(service.transcript, "Texto final")
    }
}

extension NovaExecutionTests {
    private var noNetwork: FocusSyncTransport {
        FocusSyncTransport(fetchEvents: { _, _ in throw SupabaseSyncError.network("test offline") },
            fetchTasks: { _, _ in throw SupabaseSyncError.network("test offline") },
            upsertEvent: { _, _ in throw SupabaseSyncError.network("test offline") },
            upsertTask: { _, _ in throw SupabaseSyncError.network("test offline") },
            deleteEvent: { _, _ in throw SupabaseSyncError.network("test offline") },
            deleteTask: { _, _ in throw SupabaseSyncError.network("test offline") })
    }

    func testOnlyWhatWasReallyNamedCountsAsDiscussed() {
        let store = store()
        func add(_ title: String, _ days: Double) -> UUID {
            let event = FocusEvent(title: title, startTime: Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) + days * 86_400))
            XCTAssertTrue(store.addEvent(event)); return event.id
        }
        let old = add("Después tengo que ir al taller", -60), dentist = add("Dentista", 1)
        let gym = (1...8).map { add("Gimnasio", Double($0 * 7)) }
        store.detectAndPromoteMentions(in: "Mañana tengo peluquería a las 4 y después una reunión")
        XCTAssertEqual(store.novaContext.freshDiscussedEvents.map(\.eventId), [], "«tengo» y «después» están en cualquier frase")
        store.detectAndPromoteMentions(in: "¿a qué hora es el DENTISTA?")
        XCTAssertEqual(store.novaContext.freshDiscussedEvents.map(\.eventId), [dentist])
        store.detectAndPromoteMentions(in: "¿cuándo fui al taller?")
        XCTAssertEqual(store.novaContext.topicEvent?.eventId, old)
        store.detectAndPromoteMentions(in: "mueve el gimnasio a las 7")
        XCTAssertEqual(store.novaContext.freshDiscussedEvents.map(\.eventId), Array(gym.prefix(5)), "Primero la próxima vez, no la de dentro de dos meses")
    }

    func testMovingEventPreservesItsDurationAndSurvivesRestart() throws {
        let store = store()
        let start = try XCTUnwrap(NovaTimeFormatter.resolveDate(dateString: "2027-09-10", timeString: "10:00"))
        let appointment = FocusEvent(title: "Dentista", startTime: start, endTime: start.addingTimeInterval(3600), inferredDuration: false)
        XCTAssertTrue(store.addEvent(appointment))
        let updates = BackendEventUpdates(title: nil, timeString: "12:00", endTimeString: nil,
            dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil)
        store.receiveNovaResult(response([.editEvent(id: appointment.id.uuidString, updates: updates)]), userText: "mueve dentista a las 12")
        let saved = try XCTUnwrap(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot)?.events.first)
        XCTAssertEqual(Calendar.current.component(.hour, from: saved.startTime), 12)
        XCTAssertEqual(saved.endTime?.timeIntervalSince(saved.startTime), 3600)
        XCTAssertEqual(store.events.first, saved)
    }

    func testInvalidEventEditRejectsWholeBatchBeforeFirstWrite() throws {
        let store = store()
        let appointment = FocusEvent(title: "Existente", startTime: Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) + 7200))
        XCTAssertTrue(store.addEvent(appointment))
        let updates = BackendEventUpdates(title: nil, timeString: "12:00", endTimeString: nil,
            dateString: "2027-02-30", location: nil, reminderOffsets: nil, reminderNotes: nil)
        store.receiveNovaResult(response([event("Otro"), .editEvent(id: appointment.id.uuidString, updates: updates)]), userText: "crea otro y mueve existente")
        XCTAssertEqual(store.events, [appointment])
        XCTAssertEqual(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot)?.events, [appointment])
        XCTAssertNotNil(store.novaErrorMessage)
    }

    func testReviewedDeletionNeverResolvesAReplacement() throws {
        let store = store()
        let first = FocusEvent(title: "Gym", startTime: Date().addingTimeInterval(7200))
        XCTAssertTrue(store.addEvent(first))
        store.receiveNovaResult(response([], mode: .proposal, proposed: [.deleteEvent(id: first.id.uuidString)]), userText: "borra gym")
        XCTAssertNotNil(store.novaPendingProposal)
        XCTAssertTrue(store.deleteEvent(first.id))
        let replacement = FocusEvent(title: "Gym", startTime: first.startTime.addingTimeInterval(86400))
        XCTAssertTrue(store.addEvent(replacement))
        store.confirmNovaProposal()
        XCTAssertEqual(store.events, [replacement])
        XCTAssertNotNil(store.novaErrorMessage)
    }

    func testRemoteDeletionRequiresReviewAgainIfEventChanges() {
        let store = store()
        var appointment = FocusEvent(title: "Dentista", startTime: Date().addingTimeInterval(7200))
        store.addEvent(appointment)
        store.receiveNovaResult(response([.deleteEvent(id: appointment.id.uuidString)]), userText: "borra dentista")
        appointment.title = "Dentista confirmado"
        store.updateEvent(appointment)
        store.confirmNovaProposal()
        XCTAssertEqual(store.events, [appointment])
        XCTAssertTrue(store.novaErrorMessage?.contains("cambiaron") == true)
    }

    func testChatWithoutActionsCannotClaimItSavedATask() {
        let store = store()
        store.receiveNovaResult(response([], mode: .chatOnly, reply: "Listo, creé la tarea."), userText: "comprar pan")
        XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertNotNil(store.novaErrorMessage)
        XCTAssertFalse(store.novaMessages.contains { $0.content == "Listo, creé la tarea." })
        XCTAssertFalse(NovaService.claimsExecutedMutation("Podemos pensar juntos cómo organizarlo."))
        XCTAssertFalse(NovaService.claimsExecutedMutation("El proyecto Nova sigue pendiente."))
        XCTAssertFalse(NovaService.claimsExecutedMutation("Aquí van. Complete: I ___ (go) to school."), "Un ejercicio de inglés no dice que hizo algo")
        XCTAssertTrue(NovaService.claimsExecutedMutation("Listo, completé la tarea."))
    }

    func testLegacyToggleReplayIsSkippedAfterRestartUsingAtomicReceipt() throws {
        let store = store()
        let task = FocusTask(title: "Comprar pan")
        XCTAssertTrue(store.addTask(task))
        let id = UUID().uuidString
        let result = NovaService.Result(reply: "Preparé el cambio", actions: [.toggleTask(id: task.id.uuidString)],
            smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
            mode: .chatWithAction, proposedActions: [], requestId: id)
        store.receiveNovaResult(result, userText: "completa comprar pan")
        XCTAssertEqual(store.tasks.first?.done, true)
        let persisted = try XCTUnwrap(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot))
        XCTAssertTrue(persisted.novaAppliedActionIDs?.contains(id.lowercased() + ":0") == true)
        let restarted = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        restarted.receiveNovaResult(result, userText: "completa comprar pan")
        XCTAssertEqual(restarted.tasks.first?.done, true)
        XCTAssertEqual(restarted.tasks.count, 1)
    }

    func testExplicitTaskCompletionIsIdempotentAndEditingCanRemoveItsDate() throws {
        let store = store()
        let task = FocusTask(title: "Informe", dueDate: Date(), dueTime: Date())
        XCTAssertTrue(store.addTask(task))
        for _ in 0..<2 {
            store.receiveNovaResult(response([.completeTask(id: task.id.uuidString, done: true)]), userText: "completa informe")
        }
        XCTAssertEqual(store.tasks.first?.done, true)
        store.receiveNovaResult(response([.editTask(id: task.id.uuidString,
            updates: BackendTaskUpdates(label: "Informe final", clearsDate: true))]), userText: "informe final sin fecha")
        XCTAssertEqual(store.tasks.first?.title, "Informe final")
        XCTAssertNil(store.tasks.first?.dueDate)
        XCTAssertNil(store.tasks.first?.dueTime)
        let saved = FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot)?.tasks.first
        XCTAssertEqual(saved?.title, "Informe final")
        XCTAssertEqual(saved?.done, true)
        XCTAssertNil(saved?.dueDate)
    }

    func testDiskFailureCannotAcknowledgeAnActionOrItsReceipt() throws {
        let store = store()
        let task = FocusTask(title: "Informe")
        XCTAssertTrue(store.addTask(task))
        FocusLocalStore.flush()
        let guest = directory.appendingPathComponent("guest")
        try FileManager.default.removeItem(at: guest)
        try Data("blocked directory".utf8).write(to: guest)
        let result = NovaService.Result(reply: "Completado", actions: [.completeTask(id: task.id.uuidString, done: true)],
            smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
            mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
        store.receiveNovaResult(result, userText: "completa informe")
        XCTAssertEqual(store.tasks.first?.done, false)
        XCTAssertNotNil(store.localSaveError)
        XCTAssertNotNil(store.novaErrorMessage)
        XCTAssertFalse(store.novaMessages.last?.content.contains("Completé") == true)
    }

    func testLogicalRequestIdentitySurvivesRestartAndIsScopedToAccountAndText() throws {
        let store = store()
        let first = try XCTUnwrap(store.prepareNovaRequestID(for: "Compra pan"))
        let restarted = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertEqual(restarted.prepareNovaRequestID(for: "Compra pan"), first)
        XCTAssertNotEqual(restarted.prepareNovaRequestID(for: "Compra leche"), first)
        FocusLocalStore.activateAccount(UUID())
        XCTAssertNotEqual(restarted.prepareNovaRequestID(for: "Compra pan"), first)
        FocusLocalStore.activateAccount(nil)
    }

    func testTimeoutRetryReusesIdentityAndPersistsOnlyVerifiedActions() async throws {
        var requests: [NovaService.Request] = []
        let failed = expectation(description: "timeout returned")
        let retried = expectation(description: "retry returned")
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            requests.append(request)
            if requests.count == 1 { failed.fulfill(); throw NovaServiceError.timeout }
            retried.fulfill()
            return NovaService.Result(reply: "Preparé la tarea", actions: [.addTask(BackendTaskCreate(label: "Pan", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil))], smartActionsBlocked: false,
                smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .chatWithAction,
                proposedActions: [], requestId: request.requestID.uuidString)
        })
        store.settings.novaMemoryEnabled = false
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("añade comprar pan")
        await fulfillment(of: [failed], timeout: 3)
        for _ in 0..<20 where store.isNovaTyping { await Task.yield() }
        XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertNotNil(store.novaLastFailedInput)
        store.retryNovaMessage()
        await fulfillment(of: [retried], timeout: 3)
        for _ in 0..<20 where store.isNovaTyping { await Task.yield() }
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests.first?.requestID, requests.last?.requestID)
        XCTAssertEqual(store.tasks.count, 1)
        XCTAssertEqual(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot)?.tasks, store.tasks)
    }

    @MainActor private final class Draft: ObservableObject { @Published var text = ""; var shown = false }
    private struct Composer: View {
        @ObservedObject var draft: Draft
        var body: some View {
            NovaCaptureField(text: $draft.text, identifier: "retry.test", placeholder: "", onSend: {}).onAppear { draft.shown = true }
        }
    }

    /// Si falla, el texto vuelve al campo. «Reintentar» lo manda desde la tarjeta: el
    /// campo se vacía, o la flecha lo enviaría otra vez y quedaría repetido.
    func testRetryingEmptiesTheFieldThatKeptTheText() async throws {
        var attempts = 0
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            attempts += 1
            if attempts < 3 { throw NovaServiceError.timeout }
            return NovaService.Result(reply: "Listo", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
                                      shouldAskUser: false, mode: .chatOnly, proposedActions: [], requestId: request.requestID.uuidString)
        })
        store.settings.novaMemoryEnabled = false
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        let draft = Draft()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Composer(draft: draft).environmentObject(store))
        window.isHidden = false
        defer { window.isHidden = true }
        func wait(_ what: String, _ ready: () -> Bool) async {
            for _ in 0..<100 where !ready() { try? await Task.sleep(nanoseconds: 50_000_000) }
            XCTAssertTrue(ready(), what)
        }
        // Nadie escribe en un campo que todavía no se ve.
        await wait("Aparece el campo") { draft.shown }
        store.sendNovaMessage("dentista mañana a las 4")
        await wait("Al fallar vuelve al campo") { !store.isNovaTyping && draft.text == "dentista mañana a las 4" }
        store.retryNovaMessage()
        await wait("Si falla otra vez, sigue ahí") { !store.isNovaTyping && attempts == 2 && draft.text == "dentista mañana a las 4" }
        store.retryNovaMessage()
        await wait("Al salir bien, se vacía") { !store.isNovaTyping && attempts == 3 && draft.text.isEmpty }
        XCTAssertNil(store.novaLastFailedInput)
        XCTAssertEqual(store.novaMessages.filter { $0.role == .user }.count, 1, "Un solo mensaje en la conversación")
    }

    /// Abrir la app después de una hora y enviar: el permiso venció, el mensaje sale igual.
    func testAnExpiredPermissionIsRenewedAndTheMessageGoesThrough() async throws {
        for renewed in ["nuevo", nil] {
            var requests: [NovaService.Request] = []
            let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
                requests.append(request)
                guard request.accessToken == "nuevo" else { throw NovaServiceError.unauthorized }
                return NovaService.Result(reply: "Lo anoto.", actions: [.addTask(BackendTaskCreate(label: "Pan", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil))],
                    smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .chatWithAction,
                    proposedActions: [], requestId: request.requestID.uuidString)
            })
            store.settings.novaMemoryEnabled = false
            store.syncCredentials = .init(accessToken: "vencido", userId: UUID())
            store.renewAccessToken = { rejected in XCTAssertEqual(rejected, "vencido"); return renewed }
            NovaAIConsent.grant()
            defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
            let before = store.tasks.count
            store.sendNovaMessage("añade comprar pan")
            for _ in 0..<200 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertEqual(Set(requests.map(\.requestID)).count, 1)
            if renewed != nil {
                XCTAssertEqual(requests.map(\.accessToken), ["vencido", "nuevo"])
                XCTAssertEqual(store.tasks.count, before + 1)
                XCTAssertNil(store.novaErrorMessage)
            } else {
                // La sesión sigue abierta: no se le pide que la inicie otra vez.
                XCTAssertEqual(store.novaLastFailedInput, "añade comprar pan")
                XCTAssertFalse(store.novaErrorMessage?.contains("sesión") == true)
            }
        }
    }

    /// La sesión se cerró en la web: se ofrece entrar otra vez, con lo escrito a salvo. No
    /// se culpa a la conexión ni queda un mensaje sin respuesta en la conversación.
    func testAMessageWithTheSessionEndedAsksToSignInAgainAndKeepsTheText() async throws {
        var sent = 0
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            sent += 1
            throw NovaServiceError.unauthorized
        })
        store.settings.novaMemoryEnabled = false
        store.syncCredentials = .init(accessToken: "vencido", userId: UUID())
        store.renewAccessToken = { [weak store] _ in store?.sessionChanged(ended: true); return nil }
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        let before = store.novaMessages.count
        store.sendNovaMessage("añade comprar pan")
        for _ in 0..<200 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(store.novaAccountGateText, "añade comprar pan")
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(store.novaMessages.count, before)

        // Desde ahí ni siquiera se intenta: ya se sabe qué falta. (Lo mismo dos veces en
        // menos de 0,8 s es un doble toque y se ignora.)
        store.dismissAccountGate()
        try await Task.sleep(for: .milliseconds(900))
        store.sendNovaMessage("añade comprar pan")
        XCTAssertFalse(store.isNovaTyping)
        XCTAssertEqual(store.novaAccountGateText, "añade comprar pan")
        XCTAssertEqual(sent, 1)

        store.holdAccountGateDraftForSignIn()
        store.sessionChanged(ended: false)
        XCTAssertNil(store.novaAccountGateText, "Ya entró")
        XCTAssertEqual(store.carriedDraft, "añade comprar pan", "Y lo escrito lo espera en el campo")
    }

    /// Algo dictado mientras Focus responde espera su turno y sale solo. Si lo
    /// anterior falló o se canceló, queda en su campo: nada sale sin querer.
    func testAMessageSentWhileFocusAnswersWaitsAndGoesOutAfterwards() async throws {
        var messages: [String] = []
        var release: CheckedContinuation<Void, Never>?
        var fails = false
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            messages.append(request.message)
            if messages.count % 2 == 1 { await withCheckedContinuation { release = $0 } }
            if fails { throw NovaServiceError.timeout }
            return NovaService.Result(reply: "Te leo.", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
                shouldAskUser: false, mode: .chatOnly, proposedActions: [], requestId: request.requestID.uuidString)
        })
        store.settings.novaMemoryEnabled = false
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        func until(_ ready: () -> Bool) async throws {
            for _ in 0..<300 where !ready() { try await Task.sleep(for: .milliseconds(10)) }
        }

        // Entre una respuesta y el mensaje que sigue hay un instante sin nada en curso: tocar Focus justo ahí abría la portada.
        var isOpen: [Bool] = []
        let pauses = store.$isNovaTyping.removeDuplicates().dropFirst().filter { !$0 }.sink { _ in Task { @MainActor in isOpen.append(store.isTalkOpen) } }
        store.sendNovaMessage("primero")
        try await until { release != nil }
        store.sendNovaMessageWhenFree(" segundo ")
        XCTAssertEqual(store.novaWaitingText, "segundo")
        XCTAssertEqual(messages, ["primero"])
        release?.resume(); release = nil
        try await until { messages.count == 2 && !store.isNovaTyping && isOpen.count == 2 }
        XCTAssertEqual(isOpen, [true, false], "Sigue en la conversación hasta que no quede nada por contestar")
        pauses.cancel()
        XCTAssertEqual(messages, ["primero", "segundo"])
        XCTAssertNil(store.novaWaitingText)
        XCTAssertEqual(store.novaWaitingTextSent, "segundo")
        XCTAssertEqual(store.novaMessages.filter { $0.role == .user }.map(\.content), ["primero", "segundo"])

        fails = true
        store.sendNovaMessage("tercero")
        try await until { release != nil }
        store.sendNovaMessageWhenFree("cuarto")
        release?.resume(); release = nil
        try await until { !store.isNovaTyping && store.novaWaitingText == nil }
        XCTAssertEqual(messages.last, "tercero")
        XCTAssertNil(store.novaWaitingTextSent)
        XCTAssertEqual(store.novaLastFailedInput, "tercero")

        store.sendNovaMessageWhenFree("sin nada en curso sale de inmediato")
        XCTAssertTrue(store.isNovaTyping)
        XCTAssertNil(store.novaWaitingText)
        try await until { !store.isNovaTyping }
        XCTAssertEqual(messages.last, "sin nada en curso sale de inmediato")

        store.sendNovaMessage("quinto")
        try await until { release != nil }
        store.sendNovaMessageWhenFree("sexto")
        store.cancelNovaRequest(preservingProposal: true, preservingInput: true)
        XCTAssertNil(store.novaWaitingText)
        release?.resume(); release = nil
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(messages.last, "quinto")
        XCTAssertNil(store.novaWaitingTextSent)
    }

    /// iOS cerró la app con la respuesta en camino: al volver, el mensaje está
    /// ahí, y reintentar es el mismo envío.
    func testAMessageInterruptedByClosingTheAppCanBeRetried() async throws {
        var requests: [NovaService.Request] = []
        let started = expectation(description: "request started")
        let closing = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            requests.append(request); started.fulfill()
            try await Task.sleep(for: .seconds(60))
            throw NovaServiceError.timeout
        })
        closing.settings.novaMemoryEnabled = false
        closing.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { closing.syncCredentials = nil; NovaAIConsent.revoke() }
        let text = "mañana a las 10 dentista y después comprar pan"
        closing.sendNovaMessage(text)
        await fulfillment(of: [started], timeout: 3)

        let reopened = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            requests.append(request)
            return NovaService.Result(reply: "Lo anoto.", actions: [.addTask(BackendTaskCreate(label: "Comprar pan", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil))],
                smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .chatWithAction,
                proposedActions: [], requestId: request.requestID.uuidString)
        })
        reopened.settings.novaMemoryEnabled = false
        reopened.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        defer { reopened.syncCredentials = nil; reopened.cancelNovaRequest(); closing.cancelNovaRequest() }
        XCTAssertEqual(reopened.novaLastFailedInput, text)
        XCTAssertNotNil(reopened.novaErrorMessage)
        reopened.retryNovaMessage()
        for _ in 0..<300 where reopened.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNil(reopened.novaErrorMessage)
        XCTAssertEqual(reopened.tasks.map(\.title), ["Comprar pan"])
        XCTAssertEqual(Set(requests.map(\.requestID)).count, 1)
        XCTAssertEqual(reopened.novaMessages.filter { $0.role == .user && $0.content == text }.count, 1)
        XCTAssertFalse(requests.last?.history.contains { $0.content == text } == true)

        // Contestado: abrir otra vez no vuelve a ofrecerlo.
        let calm = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false)
        XCTAssertNil(calm.novaLastFailedInput)
    }

    /// iOS cerró la app con una propuesta sin aplicar: la conversación decía que se podía aplicar y no había botón.
    func testAProposalLostByClosingTheAppIsOfferedAgain() async throws {
        let add = BackendAction.addTask(BackendTaskCreate(label: "Comprar pan", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil))
        var requests: [NovaService.Request] = []
        func open() -> FocusDataStore {
            let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
                requests.append(request)
                return NovaService.Result(reply: "Te propongo esto.", actions: [], smartActionsBlocked: false, smartActionsMessage: nil,
                    confidence: 1, shouldAskUser: false, mode: .proposal, proposedActions: [add], requestId: request.requestID.uuidString)
            })
            store.settings.novaMemoryEnabled = false
            store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
            return store
        }
        func settle(_ store: FocusDataStore) async throws {
            for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        }
        NovaAIConsent.grant()
        defer { NovaAIConsent.revoke() }
        let text = "quizás comprar pan"
        let first = open()
        first.sendNovaMessage(text)
        try await settle(first)
        XCTAssertNotNil(first.novaPendingProposal)

        let second = open()
        XCTAssertNil(second.novaPendingProposal)
        XCTAssertEqual(second.novaLastFailedInput, text)
        XCTAssertTrue(second.novaErrorMessage?.hasPrefix("Lo que te propuse") == true)
        second.retryNovaMessage()
        try await settle(second)
        XCTAssertNotNil(second.novaPendingProposal, "Reintentar la trae otra vez")
        XCTAssertEqual(Set(requests.map(\.requestID)).count, 1)
        XCTAssertEqual(second.novaMessages.filter { $0.role == .user }.count, 1)
        second.cancelNovaProposal()

        let third = open()
        XCTAssertNil(third.novaErrorMessage, "Descartada, no vuelve")
        XCTAssertNil(third.novaLastFailedInput)
        for store in [first, second, third] { store.syncCredentials = nil; store.cancelNovaRequest() }
    }

    /// Con la propuesta abierta preguntó algo, o la ajustó: al volver, la respuesta sigue ahí y se
    /// rehace el pedido completo.
    func testALostProposalDoesNotReplaceOtherAnswers() async throws {
        var results: [(NovaService.Request) -> NovaService.Result] = []
        func open() -> FocusDataStore {
            let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { results.removeFirst()($0) })
            store.settings.novaMemoryEnabled = false
            store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
            return store
        }
        func say(_ text: String, _ store: FocusDataStore) async throws {
            store.sendNovaMessage(text)
            for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        }
        func proposes(_ title: String) -> (NovaService.Request) -> NovaService.Result {
            { [self] request in
                var result = response([], mode: .proposal, proposed: [event(title)], requestID: request.requestID.uuidString)
                result.replacesProposalId = request.pendingProposal?.id
                return result
            }
        }
        NovaAIConsent.grant()
        defer { NovaAIConsent.revoke() }
        results = [proposes("Gimnasio"), { [self] in response([], mode: .chatOnly, reply: "Porque a esa hora estás libre.", requestID: $0.requestID.uuidString) }]
        let asked = open()
        try await say("organiza mi día", asked)
        try await say("¿por qué pusiste el gimnasio a las 7?", asked)
        XCTAssertNotNil(asked.novaPendingProposal)
        let again = open()
        XCTAssertEqual(again.novaMessages.last?.content, "Porque a esa hora estás libre.")
        XCTAssertTrue(again.novaMessages.contains { $0.content == "Lo que te propuse no se alcanzó a aplicar y ya no está." })
        XCTAssertNil(again.novaErrorMessage)
        again.cancelNovaRequest()

        results = [proposes("Estudiar"), proposes("Estudiar")]
        let adjusted = open()
        try await say("organiza mi tarde con estudio", adjusted)
        try await say("ponlo más tarde", adjusted)
        XCTAssertNotNil(adjusted.novaPendingProposal)
        let back = open()
        XCTAssertEqual(back.novaLastFailedInput, "organiza mi tarde con estudio\nponlo más tarde")
        // Si se vuelve a cerrar sin tocar nada, sigue completa. Descartada, no vuelve.
        let twice = open()
        XCTAssertEqual(twice.novaLastFailedInput, "organiza mi tarde con estudio\nponlo más tarde")
        twice.discardFailedMessage()
        let calm = open()
        XCTAssertNil(calm.novaLastFailedInput)
        XCTAssertNil(calm.novaErrorMessage)
        for store in [asked, again, adjusted, back, twice, calm] { store.syncCredentials = nil; store.cancelNovaRequest() }
    }

    /// Falló y la persona cerró la app: el texto sigue en su campo, y mandarlo con la
    /// flecha es reintentarlo. Antes se perdía, o quedaba dos veces en la conversación.
    func testAFailedMessageComesBackToItsFieldAndSendingItAgainIsARetry() async throws {
        enum Network { case fails, hangs, works }
        var network = Network.fails, requests: [NovaService.Request] = []
        func open() -> FocusDataStore {
            let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
                requests.append(request)
                if network == .hangs { try await Task.sleep(for: .seconds(60)) }
                if network != .works { throw NovaServiceError.timeout }
                return NovaService.Result(reply: "Listo.", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
                    shouldAskUser: false, mode: .chatOnly, proposedActions: [], requestId: request.requestID.uuidString)
            })
            store.settings.novaMemoryEnabled = false
            store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
            return store
        }
        func settle(_ store: FocusDataStore) async throws {
            for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        }
        func said(_ store: FocusDataStore) -> [String] { store.novaMessages.filter { $0.role == .user }.map(\.content) }
        NovaAIConsent.grant()
        defer { NovaAIConsent.revoke() }
        let text = "dentista mañana a las 4"

        let first = open()
        first.sendNovaMessage(text)
        try await settle(first)
        XCTAssertEqual(first.novaLastFailedInput, text)
        first.keepDraft(text, in: "capture") // Lo que hace el campo al recibirlo de vuelta.
        first.syncCredentials = nil

        let second = open()
        XCTAssertEqual(second.unsentDraft(in: "capture"), text, "Vuelve a su campo")
        XCTAssertNil(second.novaErrorMessage, "Sin repetir el aviso")
        second.sendNovaMessage(text)
        try await settle(second)
        XCTAssertEqual(said(second), [text])
        XCTAssertEqual(second.novaMessages.count, 2, "El mensaje y un solo aviso")

        // Cerrar la app en medio del reintento tampoco lo pierde.
        network = .hangs
        second.sendNovaMessage(text)
        XCTAssertEqual(second.novaRetriedText, text, "El otro campo también se vacía")
        for _ in 0..<300 where requests.count < 3 { try await Task.sleep(for: .milliseconds(10)) }
        let third = open()
        XCTAssertEqual(third.novaLastFailedInput, text)
        XCTAssertNotNil(third.novaErrorMessage)

        network = .works
        third.sendNovaMessage(text)
        try await settle(third)
        XCTAssertEqual(third.novaMessages.map(\.content), [text, "Listo."])
        XCTAssertNil(third.unsentDraft(in: "capture"), "Ya tuvo respuesta")
        XCTAssertEqual(Set(requests.map(\.requestID)).count, 1, "Siempre fue el mismo envío")
        // Contestado, decir lo mismo otra vez es un mensaje nuevo.
        try await Task.sleep(for: .milliseconds(900)) // Antes de eso es un doble toque.
        third.sendNovaMessage(text)
        try await settle(third)
        XCTAssertEqual(said(third), [text, text])
        for store in [first, second, third] { store.syncCredentials = nil; store.cancelNovaRequest() }
    }

    /// Cancelar devuelve el texto al campo; mandarlo de nuevo no lo repite.
    func testACancelledMessageSentAgainAppearsOnce() async throws {
        var calls = 0
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            calls += 1
            if calls == 1 { try await Task.sleep(for: .seconds(60)) }
            return NovaService.Result(reply: "Listo.", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
                shouldAskUser: false, mode: .chatOnly, proposedActions: [], requestId: request.requestID.uuidString)
        })
        store.settings.novaMemoryEnabled = false
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("comprar pan")
        for _ in 0..<300 where calls == 0 { try await Task.sleep(for: .milliseconds(10)) }
        store.cancelNovaRequest(preservingProposal: true, preservingInput: true)
        XCTAssertEqual(store.novaLastFailedInput, "comprar pan")
        store.sendNovaMessage("comprar pan")
        for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(store.novaMessages.map(\.content), ["comprar pan", "Listo."])
    }

    /// Lo que Focus escribe por su cuenta después de un fallo no contesta el mensaje: antes
    /// quedaba dos veces en la conversación y al cerrar la app se perdía.
    func testWhatFocusWritesAfterAFailureIsNotItsAnswer() async throws {
        enum Network { case fails, hangs, works }
        var network = Network.fails
        func open() -> FocusDataStore {
            let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
                if network == .hangs { try await Task.sleep(for: .seconds(60)) }
                if network != .works { throw NovaServiceError.timeout }
                return NovaService.Result(reply: "Listo.", actions: [], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
                    shouldAskUser: false, mode: .chatOnly, proposedActions: [], requestId: request.requestID.uuidString)
            })
            store.settings.novaMemoryEnabled = false
            store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
            return store
        }
        func settle(_ store: FocusDataStore) async throws {
            for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        }
        NovaAIConsent.grant()
        defer { NovaAIConsent.revoke() }
        let text = "recuérdame pagar la luz a las 8", greeting = "Buenas tardes. Hoy te queda 1 compromiso."

        let first = open()
        first.sendNovaMessage(text)
        try await settle(first)
        first.novaMessages.append(NovaMessage(role: .nova, content: greeting))
        XCTAssertTrue(FocusLocalStore.saveSync(first.novaMessages, forKey: .novaMessages))
        first.syncCredentials = nil

        // Falló con el iPhone bloqueado: nadie lo vio y no quedó en ningún campo.
        let second = open()
        XCTAssertEqual(second.novaLastFailedInput, text)
        XCTAssertEqual(second.novaErrorMessage, first.novaMessages[1].content)
        network = .works
        second.retryNovaMessage()
        try await settle(second)
        XCTAssertEqual(second.novaMessages.map(\.content), [greeting, text, "Listo."])

        // Descartado: ni la tarjeta ni el texto vuelven, tampoco al abrir otra vez.
        network = .fails
        second.sendNovaMessage("comprar pan")
        try await settle(second)
        for field in FocusDataStore.messageFields { second.keepDraft("comprar pan", in: field) }
        second.discardFailedMessage()
        XCTAssertNil(second.novaErrorMessage)
        XCTAssertEqual(second.novaRetriedText, "comprar pan", "Su campo se vacía")
        FocusLocalStore.flush()
        second.syncCredentials = nil
        let third = open()
        XCTAssertNil(third.novaErrorMessage)
        for field in FocusDataStore.messageFields { XCTAssertNil(third.unsentDraft(in: field), field) }

        // Cancelado: la pantalla prometió conservarlo, y vale también después de cerrar.
        network = .hangs
        third.sendNovaMessage("llamar al banco")
        third.cancelNovaRequest(preservingProposal: true, preservingInput: true)
        for field in FocusDataStore.messageFields { third.keepDraft("llamar al banco", in: field) }
        FocusLocalStore.flush()
        third.syncCredentials = nil
        let fourth = open()
        XCTAssertEqual(fourth.unsentDraft(in: "capture"), "llamar al banco")
        // Enviado desde Hoy, no puede reaparecer más tarde en el campo de la conversación.
        network = .works
        fourth.sendNovaMessage("llamar al banco")
        try await settle(fourth)
        fourth.novaMessages += (0..<12).map { NovaMessage(role: .user, content: "Mensaje \($0)") }
        for field in FocusDataStore.messageFields { XCTAssertNil(fourth.unsentDraft(in: field), field) }
        for store in [first, second, third, fourth] { store.syncCredentials = nil; store.cancelNovaRequest() }
    }

    /// Un cambio que la app no puede aplicar llegaba igual en cada «Reintentar»: el servidor
    /// devolvía la respuesta que ya había guardado para ese envío.
    func testRetryingWhatCouldNotBeAppliedAsksAgain() async throws {
        var ids: [UUID] = []
        var works = false
        let meeting = FocusEvent(title: "Reunión", startTime: Date().addingTimeInterval(86_400), endTime: Date().addingTimeInterval(90_000))
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { [self] request in
            ids.append(request.requestID)
            var result = response([.editEvent(id: works ? meeting.id.uuidString : UUID().uuidString, updates: BackendEventUpdates(
                title: "Reunión de equipo", timeString: nil, endTimeString: nil, dateString: nil, location: nil,
                reminderOffsets: nil, reminderNotes: nil, alarm: nil))], requestID: request.requestID.uuidString)
            result.replacesProposalId = nil
            return result
        })
        store.settings.novaMemoryEnabled = false
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.events = [meeting]
        store.sendNovaMessage("la reunión se llama reunión de equipo")
        for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNotNil(store.novaErrorMessage)
        works = true
        store.retryNovaMessage()
        for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(store.events.first?.title, "Reunión de equipo")
        XCTAssertEqual(Set(ids).count, 2)
    }

    /// Una hora que ya pasó no va a sonar, y el recibo no puede callarlo.
    func testAReminderInThePastSaysItWillNotAlert() {
        let store = store()
        store.settings.notificationsEnabled = true
        store.receiveNovaResult(response([soon("Apagar el horno", in: -5, offsets: [0])], requestID: UUID().uuidString), userText: "recuérdame apagar el horno")
        guard store.events.first?.isReminder == true || store.events.first?.alarm == true else { return }
        XCTAssertEqual(store.novaMessages.last?.receiptNotes, "Esa hora ya pasó: no te avisaré.")
    }

    /// El servidor guarda la respuesta con las horas de entonces: «en 10 minutos», reintentado
    /// un cuarto de hora después, quedaba en una hora que ya había pasado.
    func testARetryMuchLaterAsksAgain() throws {
        let store = store(), text = "recuérdame en 10 minutos apagar el horno"
        let id = try XCTUnwrap(store.prepareNovaRequestID(for: text))
        XCTAssertEqual(store.prepareNovaRequestID(for: text, now: Date().addingTimeInterval(120)), id, "Un corte breve es el mismo envío")
        XCTAssertNotEqual(store.prepareNovaRequestID(for: text, now: Date().addingTimeInterval(900)), id)
    }

    /// «Ponlo más tarde», y otra vez «ponlo más tarde»: son dos cambios, no el mismo envío.
    func testRepeatingAChangeOverAProposalIsANewRequest() async throws {
        var ids: [UUID] = []
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { [self] request in
            ids.append(request.requestID)
            var result = response([], mode: .proposal, proposed: [event("Estudiar")], requestID: request.requestID.uuidString)
            result.replacesProposalId = request.pendingProposal?.id
            return result
        })
        store.settings.novaMemoryEnabled = false
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.receiveNovaResult(response([], mode: .proposal, proposed: [event("Estudiar")]), userText: "Organízame la tarde")
        for _ in 0..<2 {
            store.sendNovaMessage("ponlo más tarde")
            for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertNil(store.novaErrorMessage)
            XCTAssertNotNil(store.novaPendingProposal)
            try await Task.sleep(for: .milliseconds(900)) // Antes de eso es un doble toque.
        }
        XCTAssertEqual(Set(ids).count, 2)
    }

    /// Una parte se guardó y el resto no: lo guardado queda escrito aunque se reintente.
    func testWhatWasSavedStaysWrittenWhenTheRestIsRetried() async throws {
        let actions: [BackendAction] = ["Pan", "Leche"].map {
            .addTask(BackendTaskCreate(label: $0, priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil))
        }
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            NovaService.Result(reply: "Lo anoto.", actions: actions, smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1,
                shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: request.requestID.uuidString)
        })
        store.settings.novaMemoryEnabled = false
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        var writes = 0
        FocusLocalStore.testRejectSynchronousWrite = { key in
            guard key == .syncSnapshot else { return false }
            writes += 1
            return writes > 1
        }
        defer { FocusLocalStore.testRejectSynchronousWrite = nil; store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("compra pan y leche")
        for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(store.tasks.map(\.title), ["Pan"])
        let half = try XCTUnwrap(store.novaMessages.last?.content)
        XCTAssertTrue(half.contains("Pan"), half)
        XCTAssertNotNil(store.novaErrorMessage)
        let sent = store.prepareNovaRequestID(for: "compra pan y leche")
        XCTAssertEqual(store.prepareNovaRequestID(for: "compra pan y leche", now: Date().addingTimeInterval(3_600)), sent,
                       "Con una parte guardada sigue siendo el mismo envío, para no repetirla")

        FocusLocalStore.testRejectSynchronousWrite = nil
        store.retryNovaMessage()
        for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(Set(store.tasks.map(\.title)), ["Pan", "Leche"])
        XCTAssertTrue(store.novaMessages.contains { $0.content == half }, "Lo que contó sigue ahí")
    }

    /// Lo dictado sin enviar vuelve a su campo si iOS cierra la app; lo que ya
    /// salió, lo descartado y lo de otra cuenta, no.
    func testAnUnsentDraftSurvivesClosingTheAppAndNeverReturnsOnceSent() {
        func reopen() -> FocusDataStore { FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false) }
        let text = "Mañana dentista a las 10 y el jueves partido"
        store().keepDraft("  \(text) ", in: "capture"); FocusLocalStore.flush()
        let back = reopen()
        XCTAssertEqual(back.unsentDraft(in: "capture"), text)
        XCTAssertNil(back.unsentDraft(in: "nova"), "Cada campo tiene lo suyo")
        back.novaMessages = [NovaMessage(role: .user, content: text), NovaMessage(role: .nova, content: "Listo.")]
        XCTAssertNil(back.unsentDraft(in: "capture"), "Ya se envió")
        back.novaMessages = [NovaMessage(role: .user, content: text)]
        XCTAssertEqual(back.unsentDraft(in: "capture"), text, "Lo canceló: no tuvo respuesta")
        back.novaMessages = []
        back.applyAuthChange(accessToken: "test-only", userId: UUID())
        XCTAssertNil(back.unsentDraft(in: "capture"), "Es de otra cuenta")
        back.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertEqual(back.unsentDraft(in: "capture"), text)
        back.keepDraft("", in: "capture"); FocusLocalStore.flush()
        XCTAssertNil(reopen().unsentDraft(in: "capture"), "Lo descartó")
    }

    /// Crear algo, cambiarlo y borrarlo enseguida, con la nube llegando en
    /// medio de cada paso, como pasa con una cuenta de verdad.
    func testCloudRoundTripNeverRejectsAChangeAskedRightAway() async throws {
        let account = UUID()
        var eventRows: [UUID: RemoteFocusEvent] = [:], taskRows: [UUID: RemoteFocusTask] = [:]
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        encoder.dateEncodingStrategy = .iso8601; decoder.dateDecodingStrategy = .iso8601
        let cloud = FocusSyncTransport(
            fetchEvents: { _, _ in Array(eventRows.values) }, fetchTasks: { _, _ in Array(taskRows.values) },
            upsertEvent: { row, _ in eventRows[row.id] = try decoder.decode(RemoteFocusEvent.self, from: encoder.encode(row)) },
            upsertTask: { row, _ in taskRows[row.id] = try decoder.decode(RemoteFocusTask.self, from: encoder.encode(row)) },
            deleteEvent: { id, _ in eventRows[id] = nil }, deleteTask: { id, _ in taskRows[id] = nil })
        var answer: ((NovaService.Request) -> NovaService.Result)!
        weak var current: FocusDataStore?
        let store = FocusDataStore(syncTransport: cloud, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            await current?.fetchRemoteAndMerge()
            return answer(request)
        })
        current = store
        store.applyAuthChange(accessToken: "test-only", userId: account)
        store.settings.novaMemoryEnabled = false
        NovaAIConsent.grant()
        defer { store.cancelNovaRequest(); store.applyAuthChange(accessToken: nil, userId: nil); NovaAIConsent.revoke() }
        func say(_ text: String, mode: NovaService.Mode = .chatWithAction, _ action: @escaping () -> BackendAction) async throws {
            answer = { NovaService.Result(reply: "Preparé el cambio.", actions: mode == .proposal ? [] : [action()], smartActionsBlocked: false,
                smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: mode,
                proposedActions: mode == .proposal ? [action()] : [], requestId: $0.requestID.uuidString) }
            store.sendNovaMessage(text)
            for _ in 0..<300 where store.isNovaTyping { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertNil(store.novaErrorMessage, text)
        }
        let soon = Date().addingTimeInterval(3 * 3600 + 0.4)
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Peluquería", startTime: soon, endTime: soon.addingTimeInterval(3600), inferredDuration: false)))
        XCTAssertTrue(store.addTask(FocusTask(title: "Comprar pan", dueTime: soon)))
        let event = try XCTUnwrap(store.events.first), task = try XCTUnwrap(store.tasks.first)

        try await say("ya compré el pan") { .completeTask(id: task.id.uuidString, done: true) }
        // La nube sí cambió detalles: la comparación exacta habría fallado aquí.
        XCTAssertNotEqual(store.events.first, event)
        XCTAssertEqual(store.tasks.first?.done, true)

        XCTAssertTrue(store.updateEvent(event))
        try await say("mejor llámala Peluquería con Ana") {
            .editEvent(id: event.id.uuidString, updates: BackendEventUpdates(title: "Peluquería con Ana", timeString: nil, endTimeString: nil,
                dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil))
        }
        XCTAssertEqual(store.events.first?.title, "Peluquería con Ana")

        try await say("al final no voy, bórrala", mode: .proposal) { .deleteEvent(id: event.id.uuidString) }
        XCTAssertNotNil(store.novaPendingProposal)
        await store.fetchRemoteAndMerge()
        store.confirmNovaProposal()
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertTrue(store.events.isEmpty)
    }

    func testCancelledLateResponseCannotWriteIntoAnotherGeneration() async throws {
        let started = expectation(description: "request started")
        var resume: CheckedContinuation<NovaService.Result, Never>?
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            await withCheckedContinuation { continuation in resume = continuation; started.fulfill() }
        })
        store.settings.novaMemoryEnabled = false
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("añade comprar pan")
        await fulfillment(of: [started], timeout: 3)
        store.cancelNovaRequest()
        let before = store.novaMessages
        resume?.resume(returning: response([event()]))
        for _ in 0..<20 { await Task.yield() }
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.novaMessages, before)
    }

    func testMorningPeriodAndLaterWeekdayDoNotBecomeTomorrow() throws {
        let timezone = try XCTUnwrap(TimeZone(identifier: "America/Santiago"))
        let now = try XCTUnwrap(NovaTimeFormatter.resolveDate(dateString: "2027-09-07", timeString: "06:00", timezone: timezone))
        NovaResponder.testReferenceDate = now
        NovaResponder.testTimeZone = timezone
        defer { NovaResponder.testReferenceDate = nil; NovaResponder.testTimeZone = nil }
        let calendar = NovaTimeFormatter.calendar(timezone: timezone)
        for (text, day) in [("dentista esta mañana a las 10", 7), ("dentista el lunes en la mañana a las 9", 13)] {
            guard case .createEvent(_, let date, _, _, _, _, _, _, _) = NovaResponder.parse(text), let date else {
                return XCTFail("Expected a dated event: \(text)")
            }
            XCTAssertEqual(calendar.component(.day, from: date), day, text)
        }
    }

    func testInvalidDatesAndDSTGapOrFoldRequireClarification() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        XCTAssertNil(NovaTimeFormatter.resolveDate(dateString: "2027-03-14", timeString: "02:30", timezone: zone))
        XCTAssertNil(NovaTimeFormatter.resolveDate(dateString: "2027-11-07", timeString: "01:30", timezone: zone))
        XCTAssertNotNil(NovaTimeFormatter.resolveDate(dateString: "2027-03-14", timeString: "03:30", timezone: zone))
        XCTAssertNil(NovaTimeFormatter.resolveDate(dateString: "2027-02-30", timeString: "09:00", timezone: zone))
        NovaResponder.testTimeZone = zone
        defer { NovaResponder.testTimeZone = nil }
        for phrase in ["dentista el 31 de febrero a las 10", "dentista 2027-02-30 a las 10", "dentista mañana a las 10:99", "dentista 2027-03-14 a las 02:30 am"] {
            guard case .clarify = NovaResponder.parse(phrase) else { return XCTFail("Must clarify: \(phrase)") }
        }
    }

    func testAbsoluteDateAndSequentialDateInheritance() throws {
        let calendar = NovaTimeFormatter.calendar()
        NovaResponder.testReferenceDate = calendar.date(from: DateComponents(year: 2027, month: 9, day: 7, hour: 6))
        defer { NovaResponder.testReferenceDate = nil }
        let intents = NovaResponder.parseAll("hoy dentista a las 10 y luego gimnasio a las 11 y luego mañana estudiar a las 15")
        XCTAssertEqual(intents.count, 3)
        let days = intents.compactMap { intent -> Int? in
            guard case .createEvent(_, let date, _, _, _, _, _, _, _) = intent, let date else { return nil }
            return calendar.component(.day, from: date)
        }
        XCTAssertEqual(days, [7, 7, 8])
        guard case .createEvent(_, let date, _, _, _, _, _, _, _) = NovaResponder.parse("dentista el 18 de septiembre de 2027 a las 10"), let date else { return XCTFail("Expected absolute date") }
        XCTAssertEqual(calendar.component(.day, from: date), 18)
        XCTAssertEqual(calendar.component(.month, from: date), 9)
    }

    func testSensitiveCasualDisclosureCannotCreateMemoryLocallyOrRemotely() {
        let store = store()
        store.settings.novaMemoryEnabled = true
        NovaMemoryStore.shared.reloadForCurrentAccount()
        NovaMemoryStore.shared.clearAll()
        store.sendNovaMessage("Ana es mi psicóloga")
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.isEmpty)
        XCTAssertTrue(store.tasks.isEmpty)
        store.receiveNovaResult(response([.saveMemory(key: "Ana", value: "mi psicóloga", category: "person_alias")]), userText: "Ana es mi psicóloga")
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.isEmpty)
        XCTAssertNil(NovaMemoryStore.shared.tryLearnFromUserText("prefiero que mi contraseña sea secreta"))
    }

    func testMemoriesGoRelatedFirstAndSensitiveOnesNeverLeave() {
        let memory = NovaMemoryStore.shared
        memory.reloadForCurrentAccount()
        memory.clearAll()
        memory.upsert(NovaMemory(category: .personAlias, key: "ana", value: "Ana (psicóloga)"))
        memory.upsert(NovaMemory(category: .projectContext, key: "informe", value: "El informe trimestral se entrega a dirección"))
        memory.upsert(NovaMemory(category: .courseAlias, key: "historia", value: "Historia contemporánea"))
        let context = memory.contextForRequest("preparar informe trimestral")
        XCTAssertEqual(context.count, 2)
        XCTAssertTrue(context.first?.contains("informe") == true)
        XCTAssertTrue(context.last?.contains("Historia") == true)
        XCTAssertFalse(context.joined().contains("psicóloga"))
    }

    /// La conversación del dueño (22-12): el gusto se guarda, el consejo sigue y
    /// «¿qué guardaste?» se puede contestar.
    func testSavingAPreferenceKeepsTheConversationGoing() {
        let store = store()
        store.settings.novaMemoryEnabled = true
        NovaMemoryStore.shared.reloadForCurrentAccount()
        NovaMemoryStore.shared.clearAll()
        let advice = "Entonces mejor el jueves a las 09:00 en el Sportlife. ¿Te lo agendo?"
        var saved = response([.saveMemory(key: "gimnasio", value: "Prefieres ir al Sportlife en la mañana", category: "preference")])
        saved.followUpQuestion = advice
        store.receiveNovaResult(saved, userText: "me gusta ir en la mañana al sportlife")
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(store.novaMessages.suffix(2).map(\.content), ["Recordaré esto: «Prefieres ir al Sportlife en la mañana».", advice])

        let recap = "Guardé que prefieres ir al Sportlife en la mañana."
        store.receiveNovaResult(response([], mode: .chatOnly, reply: recap), userText: "que guardaste ?")
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(store.novaMessages.last?.content, recap)
        // Sin que la persona lo pregunte, anunciar un cambio que no viene sigue siendo un error.
        store.receiveNovaResult(response([], mode: .chatOnly, reply: recap), userText: "me gusta ir en la mañana")
        XCTAssertNotNil(store.novaErrorMessage)
    }

    /// «Búscame un regalo»: queda como encargo y no como algo que recordar. Conversando también se sigue o se cancela.
    func testLeavingAnErrandInTheConversation() throws {
        let store = store()
        store.settings.novaMemoryEnabled = false
        func errand(_ key: String, _ value: String) -> BackendAction { .saveMemory(key: key, value: value, category: "preference") }
        store.receiveNovaResult(response([errand("encargo_regalo_ana", "Un regalo para tu hermana Ana, hasta $20.000, le gusta el café")]),
                                userText: "búscame un regalo para mi hermana ana, le gusta el café, hasta 20 mil")
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(store.errands.map(\.title), ["Un regalo para tu hermana Ana, hasta $20.000"])
        XCTAssertEqual(store.novaMessages.last?.content, "Me encargo: Un regalo para tu hermana Ana, hasta $20.000. Sigue con lo tuyo y te aviso cuando lo tenga.")
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.allSatisfy { !$0.key.hasPrefix("encargo") })

        // Cancelarlo no pide confirmar nada: se puede deshacer.
        let key = try XCTUnwrap(Errands.lines(store.errands, now: Date()).first?.split(separator: ":").first.map(String.init))
        store.receiveNovaResult(response([.forgetMemory(key: key)]), userText: "ya no busques el regalo")
        XCTAssertNil(store.novaPendingProposal)
        XCTAssertTrue(store.errands.isEmpty)
        XCTAssertEqual(store.novaMessages.last?.content, "Cancelé «Un regalo para tu hermana Ana, hasta $20.000».")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.errands.count, 1)

        // Lo que faltaba sigue el mismo encargo, con el pedido completo.
        store.previewErrands([Errand(request: "Búscame un gimnasio con piscina", title: "Un gimnasio con piscina", createdAt: Date(), outcome: .question, summary: "¿En qué comuna lo buscas?")])
        store.receiveNovaResult(response([errand("encargo_un_gimnasio_con_piscina", "Un gimnasio con piscina en Ñuñoa")]), userText: "en ñuñoa")
        XCTAssertEqual(store.errands.map(\.request), ["Un gimnasio con piscina en Ñuñoa"])
        XCTAssertEqual(store.errands.map(\.title), ["Un gimnasio con piscina"])
        XCTAssertEqual(store.errands.first?.phase, .searching)
        // Y si le agrega algo cuando ya va en camino, también es el mismo.
        store.receiveNovaResult(response([errand("encargo_un_gimnasio_con_piscina", "Un gimnasio con piscina en Ñuñoa, abierto los domingos")]), userText: "que abra los domingos")
        XCTAssertEqual(store.errands.map(\.request), ["Un gimnasio con piscina en Ñuñoa, abierto los domingos"])
        XCTAssertEqual(store.novaMessages.last?.content, "Me encargo: Un gimnasio con piscina en Ñuñoa, abierto los domingos. Sigue con lo tuyo y te aviso cuando lo tenga.")
        XCTAssertNil(store.errands.first?.details)
    }

    /// Contó mucho para un solo encargo: el asistente lo resume, pero lo que dijo también viaja.
    func testALongRequestInTheConversationTravelsWhole() {
        let store = store()
        func errand(_ key: String, _ value: String) -> BackendAction { .saveMemory(key: key, value: value, category: "preference") }
        let story = "Quiero que investigues dónde nos conviene mudarnos. " + String(repeating: "No tenemos auto y trabajo cerca de la estación. ", count: 12) + "Que acepten perros."
        store.receiveNovaResult(response([errand("encargo_mudanza", "Dónde les conviene mudarse, sin auto y cerca de la estación")]), userText: story)
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(store.errands.map(\.request), ["Dónde les conviene mudarse, sin auto y cerca de la estación"])
        XCTAssertEqual(store.errands.first?.details, story)
        // Le agrega algo: sigue siendo el mismo, con lo de antes.
        store.receiveNovaResult(response([errand(Errands.key(store.errands[0]), "Dónde les conviene mudarse, con tres piezas")]), userText: "que tenga tres piezas")
        XCTAssertEqual(store.errands.count, 1, "\(store.errands.map(Errands.key))")
        XCTAssertEqual(store.errands.first?.details, story + "\nque tenga tres piezas")
        // El mismo encargo, con otra historia larga: se suma. Un «gracias» no lo empieza de nuevo.
        let more = "Me faltó contarte algo. " + String(repeating: "Mi hermana vive en el barrio norte y nos ayuda con los niños. ", count: 5)
        store.receiveNovaResult(response([errand(Errands.key(store.errands[0]), store.errands[0].request)]), userText: more)
        XCTAssertEqual(store.errands.map(\.details), [story + "\nque tenga tres piezas\n" + more.trimmingCharacters(in: .whitespaces)])
        let trip = store.errands.first?.attempt?.id
        store.receiveNovaResult(response([errand(Errands.key(store.errands[0]), store.errands[0].request)]), userText: "gracias")
        XCTAssertEqual(store.errands.map { $0.attempt?.id }, [trip])

        // Dos encargos en un mismo mensaje: cada uno con lo suyo, sin mezclarlos.
        store.previewErrands([])
        store.receiveNovaResult(response([errand("encargo_regalo", "Un regalo para Ana"), errand("encargo_hotel", "Un hotel en La Serena")]), userText: story)
        XCTAssertEqual(store.errands.map(\.details), [nil, nil])
    }

    func testAskingFocusToFollowATopicAndToStop() {
        let store = store()
        store.settings.novaMemoryEnabled = true
        store.settings.dayNotesEnabled = true
        NovaMemoryStore.shared.reloadForCurrentAccount()
        NovaMemoryStore.shared.clearAll()
        func follow(_ key: String, _ name: String) -> BackendAction { .saveMemory(key: key, value: "Tema que sigues: \(name)", category: "preference") }
        store.receiveNovaResult(response([follow("tema_colo_colo", "Colo-Colo (equipo)")]), userText: "sigue a colo colo")
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(store.novaMessages.last?.content, "Desde ahora sigo este tema por ti: Colo-Colo. Te escribo cuando venga o pase algo.")
        store.receiveNovaResult(response([follow("tema_bad_bunny", "Bad Bunny (artista)"), follow("tema_lakers", "Los Angeles Lakers (equipo)")]), userText: "sigue a bad bunny y a los lakers")
        XCTAssertEqual(store.novaMessages.last?.content, "Desde ahora sigo estos temas por ti: Bad Bunny, Los Angeles Lakers. Te escribo cuando venga o pase algo.")
        XCTAssertEqual(store.followedTopics.map(\.name), ["Colo-Colo", "Bad Bunny", "Los Angeles Lakers"])

        // Dejar de seguir no pide confirmar nada; olvidar algo de su vida, sí.
        store.receiveNovaResult(response([.forgetMemory(key: "tema_colo_colo")]), userText: "ya no quiero seguir a colo colo")
        XCTAssertNil(store.novaPendingProposal)
        XCTAssertEqual(store.novaMessages.last?.content, "Dejé de seguir esto: Colo-Colo.")
        XCTAssertEqual(store.followedTopics.count, 2)
        store.receiveNovaResult(response([.forgetMemory(key: "gente_ana")]), userText: "olvida a Ana")
        XCTAssertNotNil(store.novaPendingProposal)
        store.cancelNovaProposal()

        // Con cinco, el sexto no se guarda y se dice.
        for name in ["Inter", "NBA", "Coldplay"] { store.receiveNovaResult(response([follow("tema_\(name.lowercased())", name)]), userText: "sigue a \(name)") }
        XCTAssertEqual(store.followedTopics.count, 5)
        store.receiveNovaResult(response([follow("tema_silo", "Silo (serie)")]), userText: "avísame cuando salga Silo")
        XCTAssertEqual(store.followedTopics.count, 5)
        XCTAssertEqual(store.novaMessages.last?.content.contains("Ya sigo 5 temas por ti"), true, store.novaMessages.last?.content ?? "")
        // Al cambiar uno por otro, primero se deja el viejo.
        store.receiveNovaResult(response([.forgetMemory(key: "tema_nba"), follow("tema_silo", "Silo (serie)")]), userText: "la NBA")
        XCTAssertEqual(store.followedTopics.map(\.name), ["Bad Bunny", "Los Angeles Lakers", "Inter", "Coldplay", "Silo"])
        store.settings.dayNotesEnabled = false
        store.receiveNovaResult(response([follow("tema_coldplay", "Coldplay (artista)")]), userText: "sigue a coldplay")
        XCTAssertEqual(store.novaMessages.last?.content.contains("Ajustes"), true)
    }

    func testBirthdaysToldInTheChatGoToTheirOwnList() {
        let store = store()
        store.settings.novaMemoryEnabled = false
        NovaResponder.testReferenceDate = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 10))
        defer { NovaResponder.testReferenceDate = nil }
        func told(_ key: String, _ value: String) -> BackendAction { .saveMemory(key: key, value: value, category: "preference") }
        let day = Calendar.current.dateComponents([.day, .month], from: Date().addingTimeInterval(40 * 86_400))
        let later = "\(day.day!) de \(Birthdays.monthName(day.month!))"
        store.receiveNovaResult(response([told("cumple_ana", "Ana, tu hermana, cumple años el \(later) de 1997")]), userText: "mi hermana ana cumple el \(later)")
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(store.novaMessages.last?.content, "Anoté el cumpleaños de Ana: \(later). Te aviso 1 semana antes.")
        XCTAssertEqual(store.birthdayBook.people.map(\.relation), ["hermana"], "Va a su lista aunque la memoria esté apagada")
        XCTAssertEqual(FocusLocalStore.load(BirthdayBook.self, forKey: .birthdays)?.people.count, 1)
        store.receiveNovaResult(response([told("cumple_diego", "Diego cumple años el 3 de mayo"), told("cumple_papa", "Tu papá cumple años el 20 de julio")]), userText: "diego el 3 de mayo y mi papá el 20 de julio")
        XCTAssertEqual(store.novaMessages.last?.content.hasPrefix("Anoté 2 cumpleaños: Diego, 3 de mayo; tu papá, 20 de julio."), true, store.novaMessages.last?.content ?? "")

        // Quitarlo se confirma, y después se puede deshacer.
        store.receiveNovaResult(response([.forgetMemory(key: "cumple_ana")]), userText: "borra el cumpleaños de ana")
        XCTAssertNotNil(store.novaPendingProposal)
        // Con la marca de lo que se va al lado, el verbo sobra.
        let line = store.proposalLines(for: [.forgetMemory(key: "cumple_ana")]).first
        XCTAssertEqual([line?.title, line?.detail], ["Cumpleaños de Ana", "Sale de tus cumpleaños"])
        XCTAssertEqual(line?.kind, .removal)
        store.confirmNovaProposal()
        XCTAssertEqual(store.birthdayBook.people.map(\.name), ["Diego", "Papá"])
        XCTAssertEqual(store.pendingChange?.text, "Quité el cumpleaños de Ana")
        XCTAssertTrue(store.undoChange(store.pendingChange!))
        XCTAssertEqual(store.birthdayBook.people.map(\.name), ["Diego", "Papá", "Ana"])

        // «Listo» en Hoy se deshace igual.
        let next = Birthdays.next(store.birthdayBook.people[0], now: NovaResponder.referenceNow)!
        store.settleBirthday(next)
        XCTAssertNotNil(store.birthdayBook.people[0].settled)
        XCTAssertTrue(store.undoChange(store.pendingChange!))
        XCTAssertNil(store.birthdayBook.people[0].settled)
    }

    func testAMemoryThatMustNotBeSavedDoesNotCutTheConversation() {
        let store = store()
        store.settings.novaMemoryEnabled = true
        NovaMemoryStore.shared.reloadForCurrentAccount()
        NovaMemoryStore.shared.clearAll()
        var sensitive = response([.saveMemory(key: "salud", value: "Tienes ansiedad", category: "preference")])
        sensitive.followUpQuestion = "Lamento que lo estés pasando mal. Hoy deja solo lo urgente."
        store.receiveNovaResult(sensitive, userText: "ando con ansiedad por la u")
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.isEmpty)
        XCTAssertEqual(store.novaMessages.last?.content, "Lamento que lo estés pasando mal. Hoy deja solo lo urgente.")
    }

    func testMemoryWriteFailureDoesNotClaimItLearnedOrLosePreviousMemory() throws {
        let store = store()
        store.settings.novaMemoryEnabled = true
        let memory = NovaMemoryStore.shared
        memory.reloadForCurrentAccount()
        memory.clearAll()
        memory.upsert(NovaMemory(category: .courseAlias, key: "historia", value: "Historia contemporánea"))
        FocusLocalStore.flush()
        let guest = directory.appendingPathComponent("guest")
        try FileManager.default.removeItem(at: guest)
        try Data("blocked".utf8).write(to: guest)
        store.sendNovaMessage("Juan es mi coordinador")
        // Sin cuenta el mensaje no se envía ni se aprende nada en el iPhone.
        XCTAssertEqual(store.novaAccountGateText, "Juan es mi coordinador")
        XCTAssertEqual(memory.activeMemories.map(\.key), ["historia"])
        XCTAssertFalse(store.novaMessages.last?.content.contains("ya sé") == true)
    }

    func testLegacyParserBatteryReportsFailuresAsXCTestAssertions() {
        let report = NovaActionNormalizerTests.runAll()
        XCTAssertEqual(report, "✓ ALL TESTS PASSED", report)
    }
}


extension NovaExecutionTests {
    func testPendingDentistAcceptsExactMorningReplyFromUI() async {
        let calendar = NovaTimeFormatter.calendar(), day = Calendar.current.startOfDay(for: Date())
        NovaResponder.testReferenceDate = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: day)
        let store = fixtureStore([question("¿A qué hora tienes dentista?"), response([fixtureEvent(day: day, hour: 11)])])
        await sendFixture(store, "Ponme dentista")
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.novaMessages.last?.content, "¿A qué hora tienes dentista?")
        await sendFixture(store, "A las 11 de la mañana")
        XCTAssertEqual(store.events.count, 1)
        XCTAssertEqual(store.events.first?.title, "Dentista")
        XCTAssertEqual(store.events.first.map { calendar.component(.hour, from: $0.startTime) }, 11)
        XCTAssertEqual(store.events.first.map { calendar.startOfDay(for: $0.startTime) }, day)
    }

    func testPastMorningReplyAsksForDayAndHonorsEachExplicitChoice() async throws {
        let calendar = NovaTimeFormatter.calendar(), day = Calendar.current.startOfDay(for: Date())
        NovaResponder.testReferenceDate = calendar.date(bySettingHour: 14, minute: 0, second: 0, of: day)
        for (reply, offset) in [("hoy", 0), ("mañana", 1)] {
            let selectedDay = calendar.date(byAdding: .day, value: offset, to: day)!
            let selected = fixtureEvent(day: selectedDay, hour: 11)
            let result = offset == 0 ? response([], mode: .proposal, proposed: [selected]) : response([selected])
            let store = fixtureStore([question("¿A qué hora tienes dentista?"), question("Las 11 ya pasaron. ¿Para qué día?"), question("¿Para qué día?"), result])
            store.events = []
            await sendFixture(store, "Ponme dentista")
            await sendFixture(store, "A las 11 de la mañana")
            XCTAssertTrue(store.events.isEmpty)
            XCTAssertTrue(store.novaMessages.last?.content.contains("Para qué día") == true)
            await sendFixture(store, "sí")
            XCTAssertTrue(store.events.isEmpty)
            await sendFixture(store, reply)
            if offset == 0 { XCTAssertNotNil(store.novaPendingProposal); store.confirmNovaProposal() }
            let saved = try XCTUnwrap(store.events.first)
            XCTAssertEqual(store.events.count, 1)
            XCTAssertEqual(saved.title, "Dentista")
            XCTAssertEqual(calendar.component(.hour, from: saved.startTime), 11)
            XCTAssertEqual(calendar.startOfDay(for: saved.startTime), selectedDay)
        }
    }

    func testPastNineAMClarificationKeepsNineAsAnExplicitTime() async throws {
        let calendar = NovaTimeFormatter.calendar(), day = Calendar.current.startOfDay(for: Date())
        NovaResponder.testReferenceDate = calendar.date(bySettingHour: 14, minute: 0, second: 0, of: day)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: day)!
        let store = fixtureStore([question("¿A qué hora?"), question("Las 9 ya pasaron. ¿Para qué día?"), response([fixtureEvent(day: tomorrow, hour: 9)])])
        await sendFixture(store, "Ponme dentista")
        await sendFixture(store, "A las 9 de la mañana")
        XCTAssertTrue(store.events.isEmpty)
        await sendFixture(store, "mañana")
        let saved = try XCTUnwrap(store.events.first)
        XCTAssertEqual(calendar.component(.hour, from: saved.startTime), 9)
        XCTAssertEqual(calendar.startOfDay(for: saved.startTime), tomorrow)
    }

    func testRemoteExplicitPastDateIsNeverShiftedDuringPersistence() throws {
        let store = store()
        let payload = BackendEventCreate(title: "Dentista", timeString: "11:00 AM", endTimeString: "12:00 PM",
            dateString: "2001-09-10", section: nil, icon: "event", reminderOffsets: nil,
            reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        let outcome = store.applyBackendActions([.addEvent(payload)], userText: "dentista de 11 am a 12 pm")
        XCTAssertTrue(outcome.didMutate)
        let saved = try XCTUnwrap(store.events.first)
        XCTAssertEqual(saved.startTime, NovaTimeFormatter.resolveDate(dateString: "2001-09-10", timeString: "11:00 AM"))
        XCTAssertEqual(saved.endTime, NovaTimeFormatter.resolveDate(dateString: "2001-09-10", timeString: "12:00 PM"))
    }

    func testTerminal503ReleasesOnlyTheMatchingCompletedRequestForExplicitRetry() async throws {
        for variant in ["completed", "no_flags", "wrong_id", "incomplete", "no_retry"] {
            var requests: [NovaService.Request] = []
            let failed = expectation(description: variant + " failed")
            let retried = expectation(description: variant + " retried")
            let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
                requests.append(request)
                if requests.count == 1 {
                    var body: [String: Any] = ["error": "assistant_unavailable", "requestId": request.requestID.uuidString]
                    if variant != "no_flags" {
                        body["request_completed"] = variant != "incomplete"
                        body["request_retryable"] = variant != "no_retry"
                    }
                    if variant == "wrong_id" { body["requestId"] = UUID().uuidString }
                    let error = NovaService.unavailableError(from: try JSONSerialization.data(withJSONObject: body), requestID: request.requestID)
                    failed.fulfill()
                    throw error
                }
                retried.fulfill()
                return NovaService.Result(reply: "Podemos seguir", actions: [], smartActionsBlocked: false,
                    smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .chatOnly,
                    proposedActions: [], requestId: request.requestID.uuidString)
            })
            store.settings.novaMemoryEnabled = false
            store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
            NovaAIConsent.grant()
            defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
            store.sendNovaMessage("añade comprar pan")
            await fulfillment(of: [failed], timeout: 3)
            for _ in 0..<20 where store.isNovaTyping { await Task.yield() }
            XCTAssertEqual(requests.count, 1, "No automatic paid retry")
            XCTAssertTrue(store.tasks.isEmpty)
            XCTAssertNotNil(store.novaLastFailedInput)
            store.retryNovaMessage()
            await fulfillment(of: [retried], timeout: 3)
            for _ in 0..<20 where store.isNovaTyping { await Task.yield() }
            XCTAssertEqual(requests.count, 2)
            if variant == "completed" { XCTAssertNotEqual(requests.first?.requestID, requests.last?.requestID) }
            else { XCTAssertEqual(requests.first?.requestID, requests.last?.requestID, variant) }
        }
    }

    func testMorningFollowUpPreservesThePreviouslyRequestedDay() async {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        let store = fixtureStore([question("¿A qué hora?"), response([fixtureEvent(day: tomorrow, hour: 11)])])
        await sendFixture(store, "mañana tengo dentista")
        await sendFixture(store, "a las 11 de la mañana")
        XCTAssertTrue(store.events.first.map { Calendar.current.isDateInTomorrow($0.startTime) } == true)
    }

    func testSecretsAreNeverLearnedEvenIfUserExplicitlyAsks() {
        let memory = NovaMemoryStore.shared
        for secret in ["PIN", "CVV", "token", "clave privada", "contraseña"] {
            XCTAssertFalse(NovaMemoryPrivacy.canRemember(secret + " 1234", userText: "recuerda que mi " + secret + " es 1234"), secret)
            let validation = NovaActionValidator.validate(actions: [.saveMemory(key: secret, value: "1234", category: "preference")], userText: "mi " + secret + " es 1234")
            XCTAssertTrue(validation.shouldAsk, secret)
            memory.upsert(NovaMemory(category: .preference, key: secret, value: "1234"))
            XCTAssertTrue(memory.contextForRequest(secret).isEmpty, secret)
        }
    }

    func testNonFiniteConfidenceCannotShowAnExecutionClaim() {
        let store = store()
        store.receiveNovaResult(response([], confidence: .nan, reply: "Listo, guardé tu tarea."), userText: "compra pan")
        XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertNotNil(store.novaErrorMessage)
        XCTAssertFalse(store.novaMessages.last?.content == "Listo, guardé tu tarea.")
    }

    func testTimelessEventAndReceiptUseASingleWriteAndReplayDoesNotDuplicate() throws {
        let store = store()
        let payload = BackendEventCreate(title: "Pan", timeString: nil, endTimeString: nil, dateString: "2027-09-10",
            section: nil, icon: nil, reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        var writes = 0
        FocusLocalStore.testRejectSynchronousWrite = { key in
            guard key == .syncSnapshot else { return false }
            writes += 1
            return writes > 1
        }
        defer { FocusLocalStore.testRejectSynchronousWrite = nil }
        let receipt = UUID().uuidString.lowercased() + ":0"
        let outcome = store.applyBackendActions([.addEvent(payload)], userText: "compra pan", actionIDs: [receipt])
        XCTAssertTrue(outcome.didMutate)
        XCTAssertEqual(writes, 1)
        XCTAssertTrue(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot)?.novaAppliedActionIDs?.contains(receipt) == true)
        let replay = store.applyBackendActions([.addEvent(payload)], userText: "compra pan", actionIDs: [receipt])
        XCTAssertFalse(replay.didMutate)
        XCTAssertEqual(store.tasks.count, 1)
        XCTAssertEqual(writes, 1)
    }

    func testRecurringSeriesAndReceiptCommitAtomicallyInOneWrite() throws {
        let store = store()
        guard case .addEvent(let payload) = event("Estudiar") else { return XCTFail() }
        let action = BackendAction.addRecurringEvent(payload, BackendRecurrence(pattern: "daily", weekday: nil, count: 3, startDate: "2027-09-10"))
        var writes = 0
        FocusLocalStore.testRejectSynchronousWrite = { key in
            guard key == .syncSnapshot else { return false }
            writes += 1
            return writes > 1
        }
        defer { FocusLocalStore.testRejectSynchronousWrite = nil }
        let receipt = UUID().uuidString.lowercased() + ":0"
        let outcome = store.applyBackendActions([action], userText: "estudiar todos los días a las 11", actionIDs: [receipt])
        XCTAssertTrue(outcome.didMutate)
        XCTAssertEqual(store.events.count, 3)
        XCTAssertEqual(writes, 1)
        let saved = try XCTUnwrap(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot))
        XCTAssertEqual(saved.events.count, 3)
        // This fixture is a guest: persist locally without scheduling uploads
        // against a nonexistent account. Account outbox behavior has its own suite.
        XCTAssertTrue(saved.outbox.mutations.isEmpty)
        XCTAssertTrue(saved.novaAppliedActionIDs?.contains(receipt) == true)
    }

    func testFailedRecurringCommitLeavesNoPartialSeriesOrReceipt() {
        let store = store()
        guard case .addEvent(let payload) = event("Estudiar") else { return XCTFail() }
        let action = BackendAction.addRecurringEvent(payload, BackendRecurrence(pattern: "daily", weekday: nil, count: 3, startDate: "2027-09-10"))
        FocusLocalStore.testRejectSynchronousWrite = { $0 == .syncSnapshot }
        defer { FocusLocalStore.testRejectSynchronousWrite = nil }
        let outcome = store.applyBackendActions([action], userText: "estudiar todos los días a las 11", actionIDs: [UUID().uuidString + ":0"])
        XCTAssertFalse(outcome.didMutate)
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.pendingSyncCount, 0)
        XCTAssertTrue(outcome.ignored.contains("persistence_failed"))
        XCTAssertNil(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot))
    }

    func testAnotherRemoteGoalAndCompletedChatInvalidateOldRetryIdentity() async throws {
        let store = fixtureStore([response([], mode: .chatOnly, reply: "Podemos continuar.")])
        let first = try XCTUnwrap(store.prepareNovaRequestID(for: "plan anterior"))
        await sendFixture(store, "comprar leche")
        XCTAssertNotEqual(store.prepareNovaRequestID(for: "plan anterior"), first)
        let chat = try XCTUnwrap(store.prepareNovaRequestID(for: "hola"))
        store.receiveNovaResult(response([], mode: .chatOnly, reply: "Hola, ¿en qué te ayudo?"), userText: "hola")
        XCTAssertNotEqual(store.prepareNovaRequestID(for: "hola"), chat)
    }

    func testManualEditWhileWaitingCannotBeOverwrittenByLatePlan() async throws {
        let started = expectation(description: "request started")
        var continuation: CheckedContinuation<NovaService.Result, Never>?
        var receivedID: UUID?
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            receivedID = request.requestID
            return await withCheckedContinuation { continuation = $0; started.fulfill() }
        })
        store.settings.novaMemoryEnabled = false
        var appointment = FocusEvent(title: "Dentista", startTime: Date().addingTimeInterval(7200))
        XCTAssertTrue(store.addEvent(appointment))
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        // An open request reaches the remote transport; the delayed result targets this event.
        store.sendNovaMessage("actualiza el título de Dentista")
        await fulfillment(of: [started], timeout: 3)
        appointment.title = "Dentista confirmado manualmente"
        XCTAssertTrue(store.updateEvent(appointment))
        let updates = BackendEventUpdates(title: "Dentista anterior", timeString: nil, endTimeString: nil,
            dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil)
        continuation?.resume(returning: NovaService.Result(reply: "Preparé el cambio", actions: [.editEvent(id: appointment.id.uuidString, updates: updates)],
            smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
            mode: .chatWithAction, proposedActions: [], requestId: receivedID?.uuidString))
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(store.events.first?.title, "Dentista confirmado manualmente")
        XCTAssertTrue(store.novaErrorMessage?.contains("cambiaron") == true)
    }

    func testOldOrUnavailableChatRuntimeNeverReceivesPrivateMessage() async throws {
        let invalid: [NovaCapabilityURLProtocol.Fixture] = [
            .init(status: 404, contentType: "text/html", body: "<html>Previous deployment</html>"),
            .init(contentType: "text/html", body: "<html>Sign in</html>"),
            .init(body: #"{"runtime":"previous","chat_provider":"anthropic"}"#),
            .init(body: #"{"runtime":"focus-openai-v1"}"#),
            .init(body: "not json")
        ]
        for fixture in invalid {
            NovaCapabilityURLProtocol.configure(fixture)
            let session = capabilitySession()
            defer { session.invalidateAndCancel() }
            do {
                _ = try await NovaService.send(message: "Mensaje privado de prueba", events: [], tasks: [], history: [],
                    accessToken: "synthetic-only", session: session)
                XCTFail("The chat must not reach an incompatible deployment")
            } catch let error as NovaServiceError {
                guard case .runtimeUpdating = error else { return XCTFail("Unexpected error: \(error)") }
                XCTAssertFalse(error.canFallbackToLocal)
                XCTAssertTrue(error.errorDescription?.contains("Estamos actualizando el asistente") == true)
            }
            let calls = NovaCapabilityURLProtocol.requests
            XCTAssertEqual(calls.count, 1)
            XCTAssertEqual(calls.first?.url?.path, "/api/ai-capabilities")
            XCTAssertEqual(calls.first?.httpMethod, "GET")
            XCTAssertNil(calls.first?.value(forHTTPHeaderField: "Authorization"))
            XCTAssertNil(calls.first?.httpBody)
            XCTAssertNil(calls.first?.httpBodyStream)
            XCTAssertEqual(calls.first?.cachePolicy, .reloadIgnoringLocalAndRemoteCacheData)
            XCTAssertEqual(calls.first?.httpShouldHandleCookies, false)
        }
    }

    /// Pasar de Wi-Fi a datos justo al enviar: sale solo, y es el mismo envío.
    func testABlinkingSignalResendsTheSameMessageWithoutHelp() async throws {
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        NovaCapabilityURLProtocol.configure(.init(), chatScript: [.fails(.networkConnectionLost), .fails(.notConnectedToInternet)])
        let result = try await NovaService.send(message: "mañana dentista a las 4:30", events: [], tasks: [], history: [],
            accessToken: "synthetic-only", session: session, runtimeCheck: .init())
        XCTAssertEqual(result.reply, "Podemos continuar.")
        let sent = NovaCapabilityURLProtocol.requests.filter { $0.httpMethod == "POST" }
        XCTAssertEqual(sent.count, 3)
        XCTAssertEqual(Set(sent.map { $0.value(forHTTPHeaderField: "X-Request-Id") }).count, 1)
        XCTAssertEqual(Set(sent.map(\.httpBody)).count, 1)
    }

    /// La falla de «borra a … de todo» (01-01-2027): el servidor manda qué olvidar con su clave, y la app botaba la orden porque le faltaba el texto.
    func testWhatToForgetIsReadWithOnlyItsKey() async throws {
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        let actions = #"[{"type":"forget_memory","memory":{"key":"gente_pia"}},{"type":"forget_memory","memory":{"key":"gente_ana","value":"Ana es tu prima"}},{"type":"save_memory","memory":{"key":"gente_leo"}}]"#
        NovaCapabilityURLProtocol.configure(.init(), chatBody: "{\"reply\":\"Revisa.\",\"mode\":\"proposal\",\"actions\":[],\"proposed_actions\":\(actions)}")
        let read = try await NovaService.send(message: "olvida a Pía y a Ana", events: [], tasks: [], history: [], accessToken: "synthetic-only", session: session, runtimeCheck: .init()).proposedActions
        XCTAssertEqual(read.count, 3)
        guard case .forgetMemory("gente_pia") = read[0], case .forgetMemory("gente_ana") = read[1], case .unsupported = read[2] else { return XCTFail("\(read)") }
    }

    /// Los turnos de una foto, tal como los manda el servidor: se revisan todos juntos, se cambian con la propuesta en pantalla, se guardan y se deshacen.
    func testTheShiftsOfAPhotoAreReviewedSavedAndUndone() async throws {
        let store = store()
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!
        let days = (0..<18).map { Calendar.current.date(byAdding: .day, value: $0, to: tomorrow)! }
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX"); stamp.dateFormat = "yyyy-MM-dd"
        func answer(_ kept: [Int], said: String, replaces: String? = nil) -> String {
            let shifts = kept.enumerated().map { place, day in
                let hours = day.isMultiple(of: 2) ? (#""9:00 AM""#, #""3:00 PM""#) : (#""1:00 PM""#, #""9:00 PM""#)
                return """
                {"type":"add_event","event":{"title":"\(day < 12 ? "Tienda" : "Bodega")","date":"\(stamp.string(from: days[day]))","time":\(hours.0),"endTime":\(hours.1),"section":"evening","icon":"event"},"actionId":"r:\(place)"}
                """
            }.joined(separator: ",")
            return """
            {"reply":"Revisa estos cambios antes de aplicarlos.","actions":[],"proposed_actions":[\(shifts)],"mode":"proposal","shouldAskUser":false,"confidence":0.9,"smart_actions_blocked":false,"smart_actions_message":null,"follow_up_question":"\(said)","execution_pending":true,"validation":{"ok":true,"issues":[]},"_dropped":[]\(replaces.map { ",\"replacesProposalId\":\"\($0)\"" } ?? "")}
            """
        }
        let photo = PhotoNote.message(text: "Turnos\nlunes: 09:00-15:00 | Ana | Leo", note: "las cosas de Ana, agrégalas")
        NovaCapabilityURLProtocol.configure(.init(), chatBody: answer(Array(0..<18), said: "Encontré 18 turnos de Ana."))
        let result = try await NovaService.send(message: photo, events: [], tasks: [], history: [], accessToken: "synthetic-only", session: session, runtimeCheck: .init())
        XCTAssertEqual(result.proposedActions.count, 18)
        store.receiveNovaResult(result, userText: photo)
        let first = try XCTUnwrap(store.novaPendingProposal)
        XCTAssertEqual(first.actionLabels.count, 18)
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertTrue(store.novaMessages.contains { $0.content.contains("Encontré 18 turnos de Ana.") })

        // «Quita los de la bodega», con los turnos en pantalla.
        NovaCapabilityURLProtocol.configure(.init(), chatBody: answer(Array(0..<12), said: "Quedan 12 turnos.", replaces: first.id.uuidString))
        let fewer = try await NovaService.send(message: "quita los de la bodega", events: [], tasks: [], history: [], accessToken: "synthetic-only", session: session, runtimeCheck: .init())
        store.receiveNovaResult(fewer, userText: "quita los de la bodega")
        XCTAssertEqual(store.novaPendingProposal?.actionLabels.count, 12)
        XCTAssertNotEqual(store.novaPendingProposal?.id, first.id)

        store.confirmNovaProposal()
        XCTAssertNil(store.novaErrorMessage)
        let saved = store.events.sorted { $0.startTime < $1.startTime }
        XCTAssertEqual(saved.map(\.startTime).map { Calendar.current.startOfDay(for: $0) }, Array(days.prefix(12)))
        XCTAssertEqual(Set(saved.map(\.title)), ["Tienda"])
        XCTAssertEqual(saved.map { Calendar.current.component(.hour, from: $0.startTime) }, (0..<12).map { $0.isMultiple(of: 2) ? 9 : 13 })
        XCTAssertEqual(saved.compactMap(\.endTime).map { Calendar.current.component(.hour, from: $0) }, (0..<12).map { $0.isMultiple(of: 2) ? 15 : 21 })
        XCTAssertTrue(saved.allSatisfy { $0.seriesID == nil })
        let receipt = try XCTUnwrap(store.pendingChange)
        XCTAssertEqual(receipt.text, "Agendé 12 actividades")
        XCTAssertTrue(store.undoChange(receipt))
        XCTAssertTrue(store.events.isEmpty)

        // Una o dos se borran tocándolas: no dejan una barra en pantalla.
        NovaCapabilityURLProtocol.configure(.init(), chatBody: answer([0, 1], said: "Encontré 2 turnos de Ana."))
        store.receiveNovaResult(try await NovaService.send(message: photo, events: [], tasks: [], history: [], accessToken: "synthetic-only", session: session, runtimeCheck: .init()), userText: photo)
        store.confirmNovaProposal()
        XCTAssertEqual(store.events.count, 2)
        XCTAssertNil(store.pendingChange)
    }

    /// El servidor sabe qué se repite, y la app entiende lo que contesta sobre una serie entera.
    func testWhatRepeatsTravelsBothWays() async throws {
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        let rule = RepeatRule(id: UUID(), every: .weekdays([3, 5], weeks: 1), model: FocusEvent(title: "Inglés", startTime: Date()),
                              until: NovaTimeFormatter.parseISODate("2027-03-31"), filled: Date())
        let english = FocusEvent(title: "Inglés", startTime: Date().addingTimeInterval(86_400), seriesID: rule.id)
        let once = FocusEvent(title: "Dentista", startTime: Date().addingTimeInterval(90_000))
        let outside = FocusEvent(title: "Reunión de equipo", startTime: Date().addingTimeInterval(95_000), source: .apple)
        let pill = FocusEvent(title: "Tomar la vitamina", startTime: Date().addingTimeInterval(97_000), isReminder: true)
        let actions = """
        [{"type":"add_recurring_event","event":{"title":"Regar","time":"8:00 AM","date":"2027-01-04"},"recurrence":{"pattern":"monthly","weekday":1,"nth":1,"startDate":"2027-01-04"}},
         {"type":"add_recurring_event","event":{"title":"Correr","time":"7:00 AM","date":"2027-01-05"},"recurrence":{"pattern":"weekly","weekdays":[2,4],"interval":2,"until":"2027-02-28"}},
         {"type":"edit_event","id":"\(english.id.uuidString)","scope":"series","updates":{"time":"9:00 AM"},"weekdays":[2]},
         {"type":"edit_event","id":"\(english.id.uuidString)","scope":"series","updates":{},"forever":true},
         {"type":"edit_event","id":"\(once.id.uuidString)","scope":"series","updates":{},"recurrence":{"pattern":"daily"}},
         {"type":"edit_event","id":"\(english.id.uuidString)","updates":{"time":"9:00 AM"}},
         {"type":"delete_event","id":"\(english.id.uuidString)","scope":"series","weekdays":[4]},
         {"type":"delete_event","id":"\(english.id.uuidString)","scope":"series"},
         {"type":"delete_event","id":"\(english.id.uuidString)"}]
        """
        NovaCapabilityURLProtocol.configure(.init(), chatBody: "{\"reply\":\"Listo.\",\"mode\":\"chat_with_action\",\"actions\":\(actions),\"proposed_actions\":[]}")
        let result = try await NovaService.send(message: "los martes a las 9", events: [english, once, outside, pill], tasks: [], history: [],
            accessToken: "synthetic-only", repeats: [rule],
            alerts: .init(on: true, standard: [10, 0], last: .init(id: once.id.uuidString, title: once.title, text: "Si no contestan, dime.", at: 1_800_000_000_000)), session: session, runtimeCheck: .init())
        let body = try XCTUnwrap(NovaCapabilityURLProtocol.requests.last { $0.httpMethod == "POST" }?.httpBody)
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(sent["repeats"] as? Bool, true)
        XCTAssertEqual(sent["decidesAndMore"] as? Bool, true)
        let events = try XCTUnwrap(sent["events"] as? [[String: Any]])
        XCTAssertEqual(events.map { $0["repeats"] as? String }, ["los martes y jueves", nil, nil, nil])
        XCTAssertEqual(events.map { $0["until"] as? String }, ["2027-03-31", nil, nil, nil])
        // Con esto el asistente sabe a qué horas avisa cada cosa, y cuál no la avisa Focus.
        let alerts = try XCTUnwrap(sent["alerts"] as? [String: Any])
        XCTAssertEqual(alerts["on"] as? Bool, true)
        XCTAssertEqual(alerts["denied"] as? Bool, false)
        XCTAssertEqual(alerts["standard"] as? [Int], [10, 0])
        // Y a qué aviso le está contestando, si acaba de sonar uno.
        let last = try XCTUnwrap(alerts["last"] as? [String: Any])
        XCTAssertEqual(last["id"] as? String, once.id.uuidString)
        XCTAssertEqual(last["text"] as? String, "Si no contestan, dime.")
        XCTAssertEqual(last["at"] as? Int, 1_800_000_000_000)
        XCTAssertEqual(events.map { $0["outside"] as? Bool }, [nil, nil, true, nil])
        XCTAssertEqual(events.map { $0["reminder"] as? Bool }, [nil, nil, nil, true])

        XCTAssertEqual(result.actions.count, 9)
        let first = try XCTUnwrap(NovaTimeFormatter.parseISODate("2027-01-04"))
        guard case .addRecurringEvent(_, let monthly) = result.actions[0], case .addRecurringEvent(_, let weekly) = result.actions[1],
              case .editSeries(_, let time, let some) = result.actions[2], case .editSeries(_, _, let always) = result.actions[3],
              case .editSeries(_, _, let starts) = result.actions[4], case .editEvent = result.actions[5],
              case .deleteSeries(_, let days) = result.actions[6], case .deleteSeries(_, nil) = result.actions[7],
              case .deleteEvent = result.actions[8] else { return XCTFail("\(result.actions)") }
        XCTAssertEqual(monthly.rule(from: first)?.fullLabel, "el primer lunes de cada mes")
        XCTAssertEqual(weekly.rule(from: first)?.fullLabel, "los martes y jueves, semana por medio, hasta el 28 de febrero")
        XCTAssertEqual(time.timeString, "9:00 AM")
        XCTAssertEqual(some.weekdays, [2])
        XCTAssertTrue(always.forever)
        XCTAssertEqual(starts.recurrence?.every(from: first), .everyDay)
        XCTAssertEqual(days, [4])
    }

    func testAMessageTheServerIsStillWorkingOnIsAwaited() async throws {
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        NovaCapabilityURLProtocol.configure(.init(), chatScript: [.answers(409, #"{"error":"request_in_progress","message":"Hay una solicitud en curso.","actions":[]}"#)])
        let result = try await NovaService.send(message: "Hola", events: [], tasks: [], history: [],
            accessToken: "synthetic-only", session: session, runtimeCheck: .init())
        XCTAssertEqual(result.reply, "Podemos continuar.")
        XCTAssertEqual(Set(NovaCapabilityURLProtocol.requests.compactMap { $0.value(forHTTPHeaderField: "X-Request-Id") }).count, 1)
    }

    /// Lo que el servidor no acepta trae el motivo: se dice eso. Sin motivo, lo de siempre.
    func testWhatIsNotAcceptedSaysWhy() async throws {
        for (status, body, expected) in [(400, #"{"error":"message_too_long","message":"Divídelo en dos."}"#, "Divídelo en dos."),
                                         (413, "Request Entity Too Large", "Algo no salió como esperaba. Vuelve a intentarlo en un momento."),
                                         (400, #"{"error":"invalid_request"}"#, "Algo no salió como esperaba. Vuelve a intentarlo en un momento.")] {
            let session = capabilitySession()
            defer { session.invalidateAndCancel() }
            NovaCapabilityURLProtocol.configure(.init(), chatScript: [.answers(status, body)])
            do {
                _ = try await NovaService.send(message: "Hola", events: [], tasks: [], history: [], accessToken: "synthetic-only", session: session, runtimeCheck: .init())
                XCTFail("\(status) no es una respuesta")
            } catch let error as NovaServiceError {
                XCTAssertEqual(error.localizedDescription, expected)
            }
        }
    }

    /// Con la misma identidad, el mismo texto fallaría durante un día entero.
    func testASendCutInHalfReleasesItsIdentity() async throws {
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        NovaCapabilityURLProtocol.configure(.init(), chatScript: [.answers(409, #"{"error":"request_conflict","actions":[]}"#)])
        let id = UUID()
        do {
            _ = try await NovaService.send(message: "Hola", events: [], tasks: [], history: [],
                accessToken: "synthetic-only", requestID: id, session: session, runtimeCheck: .init())
            XCTFail("A conflict is not an answer")
        } catch let error as NovaServiceError {
            guard case .completedRetryableRequest(let released) = error else { return XCTFail("Unexpected error: \(error)") }
            XCTAssertEqual(released, id)
        }
    }

    func testWithoutSignalItSaysSoAndNothingPrivateLeaves() async throws {
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        NovaCapabilityURLProtocol.configure(.init(networkFailure: true))
        do {
            _ = try await NovaService.send(message: "Mensaje privado", events: [], tasks: [], history: [],
                accessToken: "synthetic-only", session: session, runtimeCheck: .init())
            XCTFail("Nothing can be sent without a connection")
        } catch let error as NovaServiceError {
            guard case .offline = error else { return XCTFail("Unexpected error: \(error)") }
            XCTAssertTrue(error.errorDescription?.hasPrefix("Sin conexión") == true)
        }
        let calls = NovaCapabilityURLProtocol.requests
        XCTAssertEqual(calls.map(\.httpMethod), ["GET", "GET", "GET"])
        XCTAssertTrue(calls.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == nil && $0.httpBody == nil })
    }

    func testDayNotesSendMomentsWithTheirOwnDateAndReadTheServerAnswer() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NovaCapabilityURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        NovaCapabilityURLProtocol.configure(.init(), chatBody: #"{"requestId":"x","notes":[{"moment":"m1","kind":"idea","text":"¿Te lo agendo?","eventId":null}],"actions":[],"proposed_actions":[]}"#)
        let zone = TimeZone(identifier: "America/Santiago")!
        let now = Date(timeIntervalSince1970: 1_798_026_000) // 2026-12-23 08:40 en Santiago
        let event = FocusEvent(title: "Entrevista", startTime: now.addingTimeInterval(3600), endTime: now.addingTimeInterval(7200))
        let notes = try await NovaService.dayNotes(.init(
            events: [event], tasks: [FocusTask(title: "Portafolio")],
            history: [.init(role: .user, content: "mañana tengo entrevista", at: now.addingTimeInterval(-50_000))],
            userMemories: ["estudios: publicidad"], recent: ["¿Cómo va todo?"],
            opinions: [NoteOpinion(id: UUID(), text: "¿Cómo va todo?", kind: "conocer", at: now, saidAt: now, liked: false, reason: .known)],
            moments: [.init(id: "m1", at: now.addingTimeInterval(8100), afterEventID: event.id)], perDay: 2, name: "Ana",
            personality: .cercana, accessToken: "token", now: now), session: session, runtimeCheck: .init(), timezone: zone)
        XCTAssertEqual(notes, [DayNoteDraft(moment: "m1", kind: "idea", text: "¿Te lo agendo?", eventId: nil)])

        let calls = NovaCapabilityURLProtocol.requests
        XCTAssertEqual(calls.map { $0.url?.path }, ["/api/ai-capabilities", "/api/focus-assistant"])
        let body = try XCTUnwrap(calls.last?.httpBody)
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(sent["mode"] as? String, "day-notes")
        XCTAssertEqual(sent["clientNow"] as? Int, 1_798_026_000_000)
        XCTAssertNil(sent["message"])
        let opinion = try XCTUnwrap((sent["opinions"] as? [[String: Any]])?.first)
        XCTAssertEqual([opinion["text"] as? String, opinion["reason"] as? String], ["¿Cómo va todo?", "known"])
        XCTAssertEqual(opinion["liked"] as? Bool, false)
        let moment = try XCTUnwrap((sent["moments"] as? [[String: Any]])?.first)
        XCTAssertEqual(moment["afterEventId"] as? String, event.id.uuidString)
        XCTAssertEqual(moment["time"] as? String, "10:55")
        XCTAssertEqual((sent["history"] as? [[String: Any]])?.first?["at"] as? Int, 1_797_976_000_000)
        #if DEBUG
        // Permite pasar esta misma petición por la validación del servidor.
        if let path = ProcessInfo.processInfo.environment["FOCUS_DAY_NOTES_DUMP"] { try body.write(to: URL(fileURLWithPath: path)) }
        #endif
    }

    func testMatchingRuntimeAllowsChatButRollbackIsCheckedAgain() async throws {
        NovaCapabilityURLProtocol.configure(.init())
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        let result = try await NovaService.send(message: "Hola", events: [], tasks: [], history: [],
            accessToken: "synthetic-only", session: session)
        XCTAssertEqual(result.reply, "Podemos continuar.")
        let calls = NovaCapabilityURLProtocol.requests
        XCTAssertEqual(calls.map { $0.httpMethod }, ["GET", "POST"])
        XCTAssertEqual(calls.last?.url?.path, "/api/focus-assistant")
        XCTAssertEqual(calls.last?.value(forHTTPHeaderField: "Authorization"), "Bearer synthetic-only")
        XCTAssertLessThanOrEqual(try XCTUnwrap(calls.last?.timeoutInterval), 55)
        NovaCapabilityURLProtocol.configure(.init(body: #"{"runtime":"previous","chat_provider":"deepseek"}"#))
        do {
            _ = try await NovaService.send(message: "Segundo mensaje privado", events: [], tasks: [], history: [],
                accessToken: "synthetic-only", session: session)
            XCTFail("A cached match must not authorize a rolled back deployment")
        } catch let error as NovaServiceError {
            guard case .runtimeUpdating = error else { return XCTFail("Unexpected error: \(error)") }
        }
        XCTAssertEqual(NovaCapabilityURLProtocol.requests.map { $0.httpMethod }, ["GET"])
    }

    func testRuntimeCheckedWhileTypingServesOneMessageOnly() async throws {
        NovaCapabilityURLProtocol.configure(.init())
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        let check = NovaService.RuntimeCheck()
        await check.prepare(session: session)
        await check.prepare(session: session)
        _ = try await NovaService.send(message: "Hola", events: [], tasks: [], history: [],
            accessToken: "synthetic-only", session: session, runtimeCheck: check)
        XCTAssertEqual(NovaCapabilityURLProtocol.requests.map { $0.httpMethod }, ["GET", "POST"])
        XCTAssertNil(NovaCapabilityURLProtocol.requests.first?.value(forHTTPHeaderField: "Authorization"))
        // El siguiente mensaje no hereda esa comprobación.
        NovaCapabilityURLProtocol.configure(.init(body: #"{"runtime":"previous","chat_provider":"deepseek"}"#))
        do {
            _ = try await NovaService.send(message: "Segundo mensaje privado", events: [], tasks: [], history: [],
                accessToken: "synthetic-only", session: session, runtimeCheck: check)
            XCTFail("A used check must not authorize another message")
        } catch let error as NovaServiceError {
            guard case .runtimeUpdating = error else { return XCTFail("Unexpected error: \(error)") }
        }
        XCTAssertEqual(NovaCapabilityURLProtocol.requests.map { $0.httpMethod }, ["GET"])
    }

    func testExpiredOrFailedRuntimeCheckIsRepeatedBeforeSending() async throws {
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        let check = NovaService.RuntimeCheck()
        NovaCapabilityURLProtocol.configure(.init(networkFailure: true))
        await check.prepare(session: session)
        do {
            _ = try await NovaService.send(message: "Mensaje privado", events: [], tasks: [], history: [],
                accessToken: "synthetic-only", session: session, runtimeCheck: check)
            XCTFail("A failed check must not authorize a message")
        } catch let error as NovaServiceError {
            guard case .offline = error else { return XCTFail("Unexpected error: \(error)") }
        }
        XCTAssertEqual(Set(NovaCapabilityURLProtocol.requests.map { $0.httpMethod }), ["GET"])

        NovaCapabilityURLProtocol.configure(.init())
        let now = ProcessInfo.processInfo.systemUptime
        await check.prepare(session: session, now: now - NovaService.RuntimeCheck.lifetime - 1)
        let expired = await check.take(now: now)
        XCTAssertNil(expired)
        // Espera a que esa consulta termine para no mezclarla con otra prueba.
        for _ in 0..<60 where NovaCapabilityURLProtocol.requests.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(NovaCapabilityURLProtocol.requests.count, 1)
    }

    func testAutomaticCaptureDoesNotTrustAnUnrequestedDuration() throws {
        let store = store()
        let payload = BackendEventCreate(title: "Dentista", timeString: "11:00", endTimeString: "12:00",
            dateString: "2027-09-10", section: nil, icon: "event", reminderOffsets: nil,
            reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        store.receiveNovaResult(response([.addEvent(payload)]), userText: "Dentista el 10 de septiembre de 2027 a las 11")
        let saved = try XCTUnwrap(store.events.first)
        XCTAssertEqual(try XCTUnwrap(saved.endTime).timeIntervalSince(saved.startTime), 5 * 60)
        XCTAssertEqual(saved.inferredDuration, true)
    }

    func testServerPlanningProposalPreservesDurationAndWaitsForApproval() async throws {
        let store = store()
        let footballStart = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2027, month: 9, day: 10, hour: 20)))
        let football = FocusEvent(title: "Fútbol", startTime: footballStart, endTime: footballStart.addingTimeInterval(3600))
        XCTAssertTrue(store.addEvent(football))
        NovaCapabilityURLProtocol.configure(.init(), chatBody: #"{"reply":"Preparé una propuesta.","mode":"proposal","actions":[],"confidence":1,"proposed_actions":[{"type":"add_event","event":{"title":"Focus","date":"2027-09-10","time":"09:00","endTime":"12:00"}},{"type":"add_event","event":{"title":"Gym","date":"2027-09-10","time":"13:00","endTime":"14:00"}}]}"#)
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        let message = "Organiza el 10 de septiembre de 2027 con 3 horas de Focus, 1 hora de Gym y deja mi fútbol a las 20 fijo"
        let result = try await NovaService.send(message: message, events: store.events, tasks: [], history: [],
            accessToken: "synthetic-only", session: session)
        XCTAssertEqual(result.mode, .proposal)
        store.receiveNovaResult(result, userText: message)
        XCTAssertEqual(store.events, [football])
        XCTAssertNotNil(store.novaPendingProposal)
        XCTAssertTrue(store.novaPendingProposal?.actionLabels.contains(where: { $0.contains("09:00–12:00") }) == true)
        XCTAssertTrue(store.novaPendingProposal?.actionLabels.contains(where: { $0.contains("13:00–14:00") }) == true)
        store.confirmNovaProposal()
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(store.events.count, 3)
        XCTAssertEqual(store.events.first { $0.id == football.id }, football)
        let focus = try XCTUnwrap(store.events.first { $0.title == "Focus" })
        let gym = try XCTUnwrap(store.events.first { $0.title == "Gym" })
        XCTAssertEqual(try XCTUnwrap(focus.endTime).timeIntervalSince(focus.startTime), 3 * 3600)
        XCTAssertEqual(try XCTUnwrap(gym.endTime).timeIntervalSince(gym.startTime), 3600)
        store.confirmNovaProposal()
        XCTAssertEqual(store.events.count, 3)
    }

    func testReviewedRecurringProposalShowsItsRangeAndCountBeforeSaving() throws {
        let store = store()
        let payload = BackendEventCreate(title: "Estudiar", timeString: "10:00", endTimeString: "12:00",
            dateString: "2027-09-10", section: nil, icon: "event", reminderOffsets: nil,
            reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        let recurring = BackendAction.addRecurringEvent(payload, BackendRecurrence(pattern: "daily", weekday: nil, count: 2, startDate: "2027-09-10"))
        store.receiveNovaResult(response([], mode: .proposal, proposed: [recurring]), userText: "Organiza dos sesiones de estudio")
        let label = try XCTUnwrap(store.novaPendingProposal?.actionLabels.first)
        XCTAssertTrue(label.contains("10:00–12:00"))
        XCTAssertTrue(label.contains("todos los días"), label)
        XCTAssertTrue(label.contains("hasta el 11 de septiembre"), label)
        XCTAssertTrue(store.events.isEmpty)
        store.confirmNovaProposal()
        XCTAssertEqual(store.events.count, 2)
        XCTAssertTrue(store.events.allSatisfy { $0.endTime?.timeIntervalSince($0.startTime) == 2 * 3600 })
    }

    func testReviewedSingleEventDoesNotExpandIntoAnUnreviewedSeries() throws {
        let store = store()
        store.receiveNovaResult(response([], mode: .proposal, proposed: [event()]), userText: "Dentista todos los viernes a las 11")
        XCTAssertEqual(store.novaPendingProposal?.actionLabels.count, 1)
        store.confirmNovaProposal()
        XCTAssertEqual(store.events.count, 1)
    }

    func testPendingCalendarContextIsSeparateAndDecodesReplacementIdentity() async throws {
        let id = UUID().uuidString
        let pending = try XCTUnwrap(NovaService.PendingProposal(id: id, originalRequest: "Organízame la tarde", actions: [event("Estudiar")]))
        XCTAssertNil(NovaService.PendingProposal(id: id, originalRequest: "Organízame", actions: [.deleteEvent(id: UUID().uuidString)]))
        NovaCapabilityURLProtocol.configure(.init(), chatBody: "{\"reply\":\"Preparé el ajuste.\",\"mode\":\"proposal\",\"actions\":[],\"proposed_actions\":[],\"replacesProposalId\":\"\(id)\"}")
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        let result = try await NovaService.send(message: "No quiero estudiar después de las 20", events: [], tasks: [], history: [],
            accessToken: "synthetic-only", pendingProposal: pending, session: session)
        XCTAssertEqual(result.replacesProposalId, id)
        let request = try XCTUnwrap(NovaCapabilityURLProtocol.requests.last)
        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertTrue((json["events"] as? [Any])?.isEmpty == true)
        let context = try XCTUnwrap(json["pendingProposal"] as? [String: Any])
        XCTAssertEqual(Set(context.keys), ["id", "originalRequest", "actions"])
        XCTAssertEqual(context["id"] as? String, id)
        XCTAssertEqual(context["originalRequest"] as? String, "Organízame la tarde")
        let actions = try XCTUnwrap(context["actions"] as? [[String: Any]])
        XCTAssertEqual(actions.first?["type"] as? String, "add_event")
        XCTAssertNil(actions.first?["reviewedEvent"])
        XCTAssertNil(actions.first?["actionId"])
    }

    /// Lo ya hecho viaja aparte, sin ocupar el lugar de lo que falta, y «ya la saqué» llega como una acción que se entiende.
    func testWhatIsAlreadyDoneTravelsApartAndComesBackAsAnAction() async throws {
        let trash = FocusEvent(title: "Sacar la basura", startTime: Date(timeIntervalSince1970: 1_798_026_000), status: .done, isReminder: true)
        NovaCapabilityURLProtocol.configure(.init(), chatBody: "{\"reply\":\"\",\"mode\":\"chat_with_action\",\"actions\":[{\"type\":\"complete_event\",\"id\":\"\(trash.id.uuidString)\",\"done\":false,\"actionId\":\"a1\"}],\"proposed_actions\":[]}")
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        let result = try await NovaService.send(message: "no, al final no la saqué", events: [], tasks: [], history: [],
            accessToken: "synthetic-only", doneEvents: [trash], session: session)
        guard case .completeEvent(let id, let done)? = result.actions.first else { return XCTFail("\(result.actions)") }
        XCTAssertEqual(id, trash.id.uuidString); XCTAssertFalse(done)
        func body() throws -> [String: Any] {
            try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(NovaCapabilityURLProtocol.requests.last?.httpBody)) as? [String: Any])
        }
        let sent = try body()
        XCTAssertEqual((sent["events"] as? [Any])?.count, 0)
        let told = try XCTUnwrap((sent["doneEvents"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(told.keys), ["id", "title", "date", "time"]); XCTAssertEqual(told["title"] as? String, "Sacar la basura")
        _ = try await NovaService.send(message: "Hola", events: [], tasks: [], history: [], accessToken: "synthetic-only", session: session)
        XCTAssertNil(try body()["doneEvents"], "Sin nada hecho, ni se menciona")
    }

    func testRefinementRetainsPendingPlanUntilVerifiedReplacementAndApproval() async throws {
        let started = expectation(description: "refinement started")
        var continuation: CheckedContinuation<NovaService.Result, Never>?
        var sent: NovaService.Request?
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            sent = request
            return await withCheckedContinuation { continuation = $0; started.fulfill() }
        })
        store.settings.novaMemoryEnabled = false
        store.receiveNovaResult(response([], mode: .proposal, proposed: [event("Estudiar")]), userText: "Organízame la tarde")
        let original = try XCTUnwrap(store.novaPendingProposal?.id)
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("No quiero estudiar después de las 20")
        await fulfillment(of: [started], timeout: 3)
        XCTAssertEqual(store.novaPendingProposal?.id, original)
        XCTAssertEqual(sent?.pendingProposal?.id, original.uuidString)
        XCTAssertEqual(sent?.pendingProposal?.originalRequest, "Organízame la tarde")
        XCTAssertTrue(sent?.events.isEmpty == true)
        let payload = BackendEventCreate(title: "Estudiar", timeString: "18:00", endTimeString: "20:00",
            dateString: "2027-09-10", section: nil, icon: "event", reminderOffsets: nil,
            reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        let replacement = NovaService.Result(reply: "Preparé el ajuste.", actions: [], smartActionsBlocked: false,
            smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .proposal,
            proposedActions: [.addEvent(payload)], requestId: sent?.requestID.uuidString,
            replacesProposalId: original.uuidString)
        continuation?.resume(returning: replacement)
        for _ in 0..<30 { await Task.yield() }
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertNotEqual(store.novaPendingProposal?.id, original)
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertTrue(store.novaPendingProposal?.actionLabels.first?.contains("18:00–20:00") == true)
        store.confirmNovaProposal()
        let saved = try XCTUnwrap(store.events.first)
        XCTAssertEqual(try XCTUnwrap(saved.endTime).timeIntervalSince(saved.startTime), 2 * 3600)
        store.confirmNovaProposal()
        XCTAssertEqual(store.events.count, 1)
    }

    func testOfflineClarificationAndUnknownReplacementKeepPendingPlan() async throws {
        let failed = expectation(description: "refinement failed")
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            failed.fulfill()
            throw NovaServiceError.offline
        })
        store.settings.novaMemoryEnabled = false
        store.receiveNovaResult(response([], mode: .proposal, proposed: [event("Estudiar")]), userText: "Organízame la tarde")
        let original = try XCTUnwrap(store.novaPendingProposal?.id)
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("No quiero estudiar después de las 20")
        await fulfillment(of: [failed], timeout: 3)
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(store.novaPendingProposal?.id, original)
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertTrue(store.tasks.isEmpty)
        store.receiveNovaResult(response([], mode: .clarification, reply: "¿Cuánto tiempo quieres estudiar?"), userText: "Ajusta el plan")
        XCTAssertEqual(store.novaPendingProposal?.id, original)
        var stale = response([], mode: .proposal, proposed: [event("Otro plan")])
        stale.replacesProposalId = UUID().uuidString
        store.receiveNovaResult(stale, userText: "Ajusta el plan")
        XCTAssertEqual(store.novaPendingProposal?.id, original)
        store.cancelNovaRequest(preservingProposal: true)
        XCTAssertEqual(store.novaPendingProposal?.id, original)
        XCTAssertTrue(store.events.isEmpty)
    }

    func testTwoRefinementsCarryAcceptedConstraintsOnceAndKeepThemOutOfSavedEvents() async throws {
        let called = expectation(description: "third turn carries both accepted refinements")
        var sent: NovaService.Request?
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            sent = request; called.fulfill()
            return NovaService.Result(reply: "La propuesta sigue pendiente.", actions: [], smartActionsBlocked: false,
                smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .chatOnly,
                proposedActions: [], requestId: request.requestID.uuidString)
        })
        store.settings.novaMemoryEnabled = false
        let goal = "Organiza mi tarde con estudio y Gym"
        let cutoff = "No quiero estudiar después de las 20"
        let gym = "Mueve Gym a las 17"
        store.receiveNovaResult(response([], mode: .proposal, proposed: [event("Estudiar")]), userText: goal)
        let firstID = try XCTUnwrap(store.novaPendingProposal?.id)
        var first = response([], mode: .proposal, proposed: [event("Estudiar")])
        first.replacesProposalId = firstID.uuidString
        store.receiveNovaResult(first, userText: cutoff)
        let secondID = try XCTUnwrap(store.novaPendingProposal?.id)
        // The server can replay a completed result; it must not append twice.
        store.receiveNovaResult(first, userText: cutoff)
        XCTAssertEqual(store.novaPendingProposal?.id, secondID)
        store.receiveNovaResult(response([], mode: .clarification, reply: "¿A qué hora quieres Gym?"), userText: "Una aclaración no aceptada")
        var second = response([], mode: .proposal, proposed: [event("Estudiar")])
        second.replacesProposalId = secondID.uuidString
        store.receiveNovaResult(second, userText: gym)
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("Muéstrame la propuesta")
        await fulfillment(of: [called], timeout: 3)
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(sent?.pendingProposal?.originalRequest, goal + "\n" + cutoff + "\n" + gym)
        XCTAssertTrue(sent?.events.isEmpty == true)
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertNotNil(store.novaPendingProposal)
    }

    func testPendingConstraintCapStillCallsModelAndChecksReplacementWithoutDiscardingPlan() async throws {
        var calls = 0
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            calls += 1
            throw NovaServiceError.offline
        })
        store.settings.novaMemoryEnabled = false
        let limit = NovaService.maximumRequestLength
        let goal = "Organiza " + String(repeating: "😀", count: limit / 2 - 10)
        XCTAssertLessThan(goal.utf16.count, limit)
        store.receiveNovaResult(response([], mode: .proposal, proposed: [event("Estudiar")]), userText: goal)
        let id = try XCTUnwrap(store.novaPendingProposal?.id)
        store.syncCredentials = .init(accessToken: "test-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("No quiero estudiar después de las 20")
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(store.novaPendingProposal?.id, id)
        XCTAssertNotNil(store.novaErrorMessage)
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertNil(NovaService.PendingProposal(id: id.uuidString, originalRequest: String(repeating: "😀", count: limit / 2 + 1), actions: [event()]))
        XCTAssertEqual(NovaService.PendingProposal.appending("x", to: String(repeating: "a", count: limit - 2))?.utf16.count, limit)
        XCTAssertNil(NovaService.PendingProposal.appending("😀", to: String(repeating: "a", count: limit - 2)))
        // A direct/late response is checked too, even if preflight was skipped.
        var late = response([], mode: .proposal, proposed: [event("Otro")])
        late.replacesProposalId = id.uuidString
        store.receiveNovaResult(late, userText: "No quiero estudiar después de las 20")
        XCTAssertEqual(store.novaPendingProposal?.id, id)
    }

    private func capabilitySession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NovaCapabilityURLProtocol.self]
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }

}


/// Synthetic HTTP only: every request, including an unexpected POST, is intercepted.
private final class NovaCapabilityURLProtocol: URLProtocol, @unchecked Sendable {
    struct Fixture {
        var status = 200
        var contentType = "application/json"
        var body = #"{"runtime":"focus-openai-v1","chat_provider":"openai"}"#
        var networkFailure = false
    }
    /// Lo que pasa con cada mensaje, en orden; después, la respuesta normal.
    enum Step { case fails(URLError.Code), answers(Int, String) }
    private static let lock = NSLock()
    private static var fixture = Fixture()
    private static var chatBody = ""
    private static var chatScript: [Step] = []
    private static var recorded: [URLRequest] = []

    static func configure(_ value: Fixture, chatBody: String = #"{"reply":"Podemos continuar.","mode":"chat_only","actions":[],"proposed_actions":[]}"#,
                          chatScript: [Step] = []) {
        lock.lock(); defer { lock.unlock() }
        fixture = value
        self.chatBody = chatBody
        self.chatScript = chatScript
        recorded = []
    }
    static var requests: [URLRequest] {
        lock.lock(); defer { lock.unlock() }
        return recorded
    }
    private static func next(_ request: URLRequest) -> Step {
        lock.lock(); defer { lock.unlock() }
        var captured = request
        if captured.httpBody == nil, let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(contentsOf: buffer.prefix(count))
            }
            captured.httpBody = data
        }
        recorded.append(captured)
        guard request.url?.path == "/api/ai-capabilities" else {
            return chatScript.isEmpty ? .answers(200, chatBody) : chatScript.removeFirst()
        }
        return fixture.networkFailure ? .fails(.notConnectedToInternet) : .answers(fixture.status, fixture.body)
    }
    private static var capabilityType: String {
        lock.lock(); defer { lock.unlock() }
        return fixture.contentType
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let status: Int, body: String
        switch Self.next(request) {
        case .fails(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
            return
        case .answers(let code, let text): (status, body) = (code, text)
        }
        let type = request.url?.path == "/api/ai-capabilities" ? Self.capabilityType : "application/json"
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}


@MainActor
final class FocusExperienceRefinementTests: XCTestCase {
    private var directory: URL!
    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("FocusExperience-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }
    override func tearDown() async throws {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }
    func testColloquialVariantsCannotBeCapturedByLocalParserEvenWithPendingContext() {
        let variants = ["salgo a la casa de un amigo en 20", "en 20 minutos me voy donde un amigo",
            "en un rato tengo que ir donde el mati", "tipo 8 voy a la casa de la fran",
            "mañana después de almuerzo voy donde un amigo", "a las 9 salgo pa donde la vale",
            "en media hora me voy a fútbol", "en 15 tengo que salir al dentista"]
        for message in variants {
            XCTAssertFalse(NovaLocalRoutingPolicy.decide(message).permitsLocalMutation, message)
            XCTAssertFalse(NovaLocalRoutingPolicy.decide(message, hasPendingClarification: true).permitsLocalMutation, message)
        }
        XCTAssertFalse(NovaLocalRoutingPolicy.decide("gym mañana 18:00").permitsLocalMutation)
        XCTAssertFalse(NovaLocalRoutingPolicy.decide("quizás gym mañana 18:00").permitsLocalMutation)
        let store = FocusDataStore()
        store.sendNovaMessage(variants[0])
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.novaAccountGateText, variants[0], "Sin cuenta no hay atajo local: se ofrece crearla")
    }
    func testSemanticPresentationPreservesProperNamesAndDoesNotInventDescription() {
        let result = NovaActionNormalizer.semanticPresentation(title: " Ir a casa de Fran ", subtitle: nil)
        XCTAssertEqual(result.title, "Ir a casa de Fran"); XCTAssertNil(result.subtitle)
        XCTAssertNil(NovaActionNormalizer.semanticPresentation(title: "Dentista", subtitle: " dentista ").subtitle)
        XCTAssertEqual(NovaActionNormalizer.semanticPresentation(title: "Fútbol", subtitle: "Llevar la camiseta").subtitle, "Llevar la camiseta")
        XCTAssertEqual(NovaActionNormalizer.semanticPresentation(title: "Como agua para chocolate", subtitle: nil).title, "Como agua para chocolate")
    }
    func testSwipeDeletionUndoAndRelaunchHaveOneDurableIdentity() throws {
        let store = FocusDataStore()
        let event = FocusEvent(title: "Fútbol QA", startTime: Date().addingTimeInterval(7200), section: .entrenamiento)
        XCTAssertTrue(store.addEvent(event))
        let receipt = try XCTUnwrap(store.deleteEventWithUndo(event.id))
        XCTAssertNil(store.deleteEventWithUndo(event.id))
        XCTAssertFalse(FocusDataStore().events.contains { $0.id == event.id })
        XCTAssertTrue(store.undoEventDeletion(receipt)); XCTAssertFalse(store.undoEventDeletion(receipt))
        XCTAssertEqual(FocusDataStore().events.filter { $0.id == event.id }.count, 1)
        let snapshot = try XCTUnwrap(FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot))
        XCTAssertTrue(snapshot.outbox.mutations.isEmpty, "Guest writes persist locally without a cloud owner")
    }
    /// «Eliminé «Natación» del jueves 31 a las 17:00.»: dice cuál fue, y «devuélvela» tiene de dónde salir.
    func testTheReceiptOfWhatWasDeletedSaysWhenItWas() throws {
        let calendar = Calendar.current
        func at(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) throws -> Date { try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))) }
        let today = try at(29, 9)
        var swim = FocusEvent(title: "Natación", startTime: try at(31, 17))
        XCTAssertEqual(FocusDataStore.removalReceipt(swim, today: today), "Eliminé «Natación» del jueves 31 a las 17:00.")
        swim.startTime = try at(30, 17); swim.endTime = try at(30, 18, 30); swim.inferredDuration = false
        XCTAssertEqual(FocusDataStore.removalReceipt(swim, today: today), "Eliminé «Natación» de mañana de 17:00 a 18:30.")
        swim.startTime = try at(29, 20); swim.endTime = nil
        XCTAssertEqual(FocusDataStore.removalReceipt(swim, today: today), "Eliminé «Natación» de hoy a las 20:00.")
        swim.alarm = true
        XCTAssertEqual(FocusDataStore.removalReceipt(swim, today: today), "Eliminé «Natación» de hoy a las 20:00, con su alarma.")
        var task = FocusTask(title: "Comprar flores")
        XCTAssertEqual(FocusDataStore.removalReceipt(task, today: today), "Eliminé la tarea «Comprar flores».")
        task.dueDate = try at(31)
        XCTAssertEqual(FocusDataStore.removalReceipt(task, today: today), "Eliminé la tarea «Comprar flores» del jueves 31.")
        task.dueTime = try at(31, 18)
        XCTAssertEqual(FocusDataStore.removalReceipt(task, today: today), "Eliminé la tarea «Comprar flores» del jueves 31 a las 18:00.")
        // En la conversación queda escrito así.
        let store = FocusDataStore(), pottery = FocusEvent(title: "Cerámica", startTime: try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date()))).addingTimeInterval(17 * 3_600))
        store.addEvent(pottery)
        XCTAssertEqual(store.applyBackendActions([.deleteEvent(id: pottery.id.uuidString)], userText: "borra la cerámica").summary, FocusDataStore.removalReceipt(pottery))
    }
    /// «Devuélvela»: el servidor manda el nombre, el día y la hora del recibo, y vuelve lo que era, con todo lo suyo.
    func testWhatWasDeletedComesBackAsItWas() throws {
        let store = FocusDataStore(), calendar = Calendar.current
        let day = try XCTUnwrap(calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: Date()))), iso = NovaTimeFormatter.formatISODate(from: day)
        func hour(_ hour: Int) throws -> Date { try XCTUnwrap(calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)) }
        func coming(_ title: String, _ time: String, alerts: [Int]? = nil, alarm: Bool? = nil) -> BackendAction {
            .addEvent(BackendEventCreate(title: title, timeString: time, endTimeString: nil, dateString: iso, section: nil, icon: nil, reminderOffsets: alerts, reminderNotes: nil,
                                         location: nil, notes: nil, subtitle: nil, alarm: alarm))
        }
        func task(_ title: String, _ time: String? = nil) -> BackendAction {
            .addTask(BackendTaskCreate(label: title, priority: "Media", category: "semana", linkedEventId: nil, parentTaskId: nil, dateString: iso, time: time))
        }
        let swim = FocusEvent(title: "Natación", notes: "Llevar la gorra", startTime: try hour(17), endTime: try hour(18), section: .personal, location: "Piscina", inferredDuration: false,
                              reminderOffsets: [60, 0], alarm: true)
        let flowers = FocusTask(title: "Comprar flores", notes: "Blancas", priority: .alta, dueDate: day, dueTime: try hour(18))
        XCTAssertTrue(store.addEvent(swim)); XCTAssertTrue(store.addTask(flowers))
        func erase() {
            let gone = store.applyBackendActions([.deleteEvent(id: swim.id.uuidString), .deleteTask(id: flowers.id.uuidString)], userText: "borra las dos cosas")
            XCTAssertTrue(gone.didMutate); XCTAssertTrue(store.events.isEmpty); XCTAssertTrue(store.tasks.isEmpty)
        }
        erase()
        XCTAssertTrue(store.applyBackendActions([coming("Natación", "5:00 PM", alerts: [0], alarm: true), task("Comprar flores", "6:00 PM")], userText: "no, devuélvelas").didMutate)
        XCTAssertEqual(store.events, [swim]); XCTAssertEqual(store.tasks, [flowers])
        // Otra vez, y con otro aviso: el que pidió.
        erase()
        _ = store.applyBackendActions([coming("Natación", "5:00 PM", alerts: [30])], userText: "devuélvela y avísame media hora antes")
        XCTAssertEqual(store.events.map(\.notes), ["Llevar la gorra"]); XCTAssertEqual(store.events.first?.reminderOffsets, [30, 0])
        // Una nueva a otra hora no se lleva nada de la borrada.
        XCTAssertTrue(store.deleteEvent(swim.id))
        _ = store.applyBackendActions([coming("Natación", "8:00 PM")], userText: "agenda natación a las 8 de la noche")
        XCTAssertEqual(store.events.map(\.notes), [nil]); XCTAssertNotEqual(store.events.first?.id, swim.id)
        // Con la app recién abierta ya no se acuerda: la tarea vuelve al menos con su hora.
        let fresh = FocusDataStore()
        _ = fresh.applyBackendActions([task("Comprar velas", "6:00 PM")], userText: "devuélvela")
        XCTAssertEqual(fresh.tasks.first { $0.title == "Comprar velas" }?.dueAt(), try hour(18))
    }
    /// Una tarea se guarda con el nombre que el asistente mostró: «Llamar a Ana para pedir la receta» quedaba en «Llamar a Ana para».
    func testATaskKeepsItsWholeName() throws {
        for name in ["Llamar a Ana para pedir la receta", "Ir al supermercado a comprar pan", "Terminar de preparar la presentación", "Llevar el auto a revisar los frenos", "Informe de química: hacer la introducción",
                     "Imprimir y firmar el contrato", "Leer: Cómo hacer pan en casa", "Mandar el informe a Ana antes de Navidad", "Ordenar la pieza para estar tranquilo", "Buscar a la abuela", "Pagar la luz de la mañana",
                     "Ver el capítulo 10:30 de la serie", "Leer «Hoy no es mañana»", "Comprar 2 kilos de pan", "Avisar a Diego que hay que entregar el informe", "Ver el partido del domingo", "Leer el diario de hoy"] {
            XCTAssertEqual(NovaActionNormalizer.keptTitle(name), name); XCTAssertEqual(NovaActionNormalizer.keptTitle(name, hasDay: true), name)
        }
        for (written, kept) in [("tengo que estudiar historia", "Estudiar historia"), ("Hay que llamar al banco", "Llamar al banco"), ("Recordatorio: comprar pan", "Comprar pan"), ("Comprar pan mañana", "Comprar pan"),
                                ("Comprar pan para mañana.", "Comprar pan"), ("Entregar el informe el viernes 15 de enero", "Entregar el informe"), ("Regar las plantas este sábado", "Regar las plantas"), ("Llamar a Leo pasado mañana", "Llamar a Leo"),
                                ("  Pagar   la luz ", "Pagar la luz"), ("", "")] {
            XCTAssertEqual(NovaActionNormalizer.keptTitle(written, hasDay: true), kept)
        }
        XCTAssertEqual(NovaActionNormalizer.keptTitle("Preparar lo de mañana"), "Preparar lo de mañana"); XCTAssertEqual(NovaActionNormalizer.keptTitle("Decidir qué hacer mañana"), "Decidir qué hacer mañana", "Sin día, no hay nada repetido que sacar")
        let store = FocusDataStore()
        let saved = store.applyBackendActions([.addTask(BackendTaskCreate(label: "Llamar a Ana para pedir la receta", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil))], userText: "tengo que llamar a Ana para pedir la receta")
        XCTAssertEqual(store.tasks.map(\.title), ["Llamar a Ana para pedir la receta"]); XCTAssertTrue(saved.summary?.contains("«Llamar a Ana para pedir la receta»") == true, saved.summary ?? "")
        // Una actividad que llegó sin hora queda como tarea, también con su nombre entero.
        _ = store.applyBackendActions([.addEvent(BackendEventCreate(title: "Pasar a la imprenta a retirar los afiches", timeString: nil, endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: Date()), section: nil, icon: nil,
                                                                    reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))], userText: "hoy paso a la imprenta a retirar los afiches")
        XCTAssertTrue(store.tasks.contains { $0.title == "Pasar a la imprenta a retirar los afiches" }, store.tasks.map(\.title).joined(separator: " | "))
    }
    /// «Llevar la toalla» sigue en su aviso aunque se cambien los avisos, y se suma lo que diga otro.
    func testWhatAnAlertRemindsStaysWithIt() throws {
        let store = FocusDataStore(), calendar = Calendar.current
        let start = try XCTUnwrap(calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: Date()))).addingTimeInterval(19 * 3_600)
        func yoga(_ offsets: [Int]?, _ notes: [String]?) -> FocusEvent { FocusEvent(title: "Yoga", startTime: start, section: .entrenamiento, reminderOffsets: offsets, reminderNotes: notes) }
        // Lo que se lee en Hoy y en Agenda.
        XCTAssertEqual(yoga([30, 0], ["Llevar la toalla", ""]).alertNotes, ["Llevar la toalla"])
        XCTAssertEqual(yoga([60, 30, 0], ["Llevar agua", " Llevar la toalla ", "Llevar agua"]).alertNotes, ["Llevar agua", "Llevar la toalla"])
        for silent in [yoga(nil, nil), yoga([30, 0], nil), yoga([30, 0], ["", " "]), yoga([], ["Llevar la toalla"]), yoga(nil, ["Llevar la toalla"])] { XCTAssertEqual(silent.alertNotes, []) }
        // Con otros avisos.
        let bring = yoga([30, 0], ["Llevar la toalla", ""])
        XCTAssertEqual(bring.alertNotes(in: [60, 0]), ["Llevar la toalla", ""], "Ese aviso ya no está: lo dice el de más antes")
        XCTAssertEqual(bring.alertNotes(in: [60, 30, 0]), ["", "Llevar la toalla", ""], "Sigue a la media hora")
        XCTAssertEqual(bring.alertNotes(in: [0]), ["Llevar la toalla"])
        XCTAssertNil(bring.alertNotes(in: [])); XCTAssertNil(yoga([30, 0], nil).alertNotes(in: [60, 0]))
        XCTAssertEqual(yoga([60, 30], ["Llevar agua", "Llevar la toalla"]).alertNotes(in: [30, 0]), ["Llevar la toalla. Llevar agua", ""])
        // Escrito en la ficha.
        XCTAssertEqual(bring.alertNotes(saying: " Llevar la toalla y agua "), ["Llevar la toalla y agua", ""]); XCTAssertNil(bring.alertNotes(saying: "  "))
        XCTAssertNil(yoga([30, 0], nil).alertNotes(saying: "Llevar agua"))
        // Lo que manda el asistente.
        func change(_ offsets: [Int], _ notes: [String]? = nil) -> FocusEvent? {
            _ = store.applyBackendActions([.editEvent(id: bring.id.uuidString, updates: BackendEventUpdates(title: nil, timeString: nil, endTimeString: nil, dateString: nil, location: nil,
                                                                                                           reminderOffsets: offsets, reminderNotes: notes))], userText: "avísame antes")
            return store.events.first
        }
        XCTAssertTrue(store.addEvent(bring))
        XCTAssertEqual(change([60])?.reminderOffsets, [60, 0]); XCTAssertEqual(store.events.first?.reminderNotes, ["Llevar la toalla", ""])
        XCTAssertEqual(change([60, 30, 0], ["Llevar la toalla", "Llevar agua", ""])?.alertNotes, ["Llevar la toalla", "Llevar agua"])
        XCTAssertEqual(change([])?.alertNotes, []); XCTAssertNil(store.events.first?.reminderNotes)
    }
    /// Lo que borra o completa el asistente se deshace de una vez, igual que hecho a mano.
    func testWhatTheAssistantDeletedOrCompletedComesBack() throws {
        let store = FocusDataStore()
        let dentist = FocusEvent(title: "Dentista", startTime: Date().addingTimeInterval(7_200)), gym = FocusEvent(title: "Gimnasio", startTime: Date().addingTimeInterval(10_800))
        let bread = FocusTask(title: "Comprar pan"), rent = FocusTask(title: "Pagar el arriendo")
        [dentist, gym].forEach { store.addEvent($0) }; [bread, rent].forEach { store.addTask($0) }
        _ = store.applyBackendActions([.deleteEvent(id: dentist.id.uuidString), .deleteEvent(id: gym.id.uuidString), .deleteTask(id: bread.id.uuidString),
                                    .completeTask(id: rent.id.uuidString, done: true)], userText: "borra todo eso y completa el arriendo")
        XCTAssertTrue(store.events.isEmpty); XCTAssertEqual(store.tasks.map(\.done), [true])
        let receipt = try XCTUnwrap(store.pendingChange)
        XCTAssertEqual(receipt.text, "Eliminé y completé 4 cosas")
        XCTAssertTrue(store.undoChange(receipt))
        XCTAssertEqual(store.events, [dentist, gym])
        XCTAssertEqual(Set(store.tasks.map(\.title)), ["Comprar pan", "Pagar el arriendo"]); XCTAssertFalse(store.tasks.contains(where: \.done))
        XCTAssertEqual(store.novaMessages.last?.content, "Listo, lo dejé como estaba.")
        XCTAssertEqual(FocusDataStore().events.map(\.id), [dentist.id, gym.id], "Queda guardado")
        XCTAssertEqual(FocusDataStore.undoText(deleted: ["Dentista"], completed: []), "Eliminé «Dentista»")
        XCTAssertEqual(FocusDataStore.undoText(deleted: [], completed: ["A", "B"]), "Completé 2 cosas")
        // Crear algo no ofrece deshacer.
        _ = store.applyBackendActions([.addTask(BackendTaskCreate(label: "Regar", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil, dateString: nil))], userText: "regar")
        XCTAssertFalse(store.canUndo)
    }
    func testExternalCalendarCannotBeDeletedThroughLocalMutation() {
        let store = FocusDataStore()
        let event = FocusEvent(title: "Calendario externo QA", startTime: Date(), source: .apple)
        XCTAssertTrue(store.addEvent(event))
        XCTAssertFalse(store.deleteEvent(event.id)); XCTAssertNil(store.deleteEventWithUndo(event.id))
        XCTAssertTrue(store.events.contains { $0.id == event.id })
    }
    func testCalendarColorMetadataSurvivesSerializationAndInvalidColorFallsBack() throws {
        var event = FocusEvent(title: "Agenda QA", startTime: Date(), section: .estudio, source: .apple)
        event.externalCalendarColorHex = "D58A38"
        let restored = try JSONDecoder().decode(FocusEvent.self, from: JSONEncoder().encode(event))
        XCTAssertEqual(restored.externalCalendarColorHex, event.externalCalendarColorHex)
        XCTAssertEqual(restored.section, .estudio)
        event.externalCalendarColorHex = "invalid"
        XCTAssertEqual(event.accentColor, event.section.color)
    }
    func testRealAmplitudeHistoryAndInterruptionKeepWordsWithoutRestartingMic() {
        let service = NovaLiveService()
        let uptime = ProcessInfo.processInfo.systemUptime
        service.beginListening(at: uptime)
        let generation = service.sessionGeneration
        service.receiveRecognitionUpdate(text: "En veinte minutos", isFinal: false, error: nil, generation: generation)
        service.receiveSound(.init(decibels: [-70, -40, -40, -40, -40]), generation: generation, uptime: uptime + 0.1)
        XCTAssertGreaterThan(service.meter.level(at: uptime + 0.15), 0.5)
        service.pauseForInterruption(.audioSession)
        XCTAssertEqual(service.transcript, "En veinte minutos"); XCTAssertEqual(service.state, .processing)
        service.receiveSound(.init(decibels: [-40]), generation: generation, uptime: uptime + 0.2)
        XCTAssertEqual(service.meter.level(at: uptime + 0.2), 0, "Ya no escucha")
        service.receiveRecognitionUpdate(text: "En veinte minutos salgo", isFinal: true, error: nil, generation: generation)
        XCTAssertEqual(service.transcript, "En veinte minutos salgo"); XCTAssertEqual(service.state, .idle)
        service.receiveRecognitionUpdate(text: "Tardío", isFinal: true, error: nil, generation: generation)
        XCTAssertEqual(service.transcript, "En veinte minutos salgo")
        service.cancel(); XCTAssertTrue(service.transcript.isEmpty)
        XCTAssertEqual(service.meter.level(at: uptime + 0.2), 0)
    }
    func testSilenceAndBackgroundCannotLeaveRecordingActive() {
        let service = NovaLiveService()
        service.beginListening(at: 100)
        service.checkSilence(at: 101)
        XCTAssertTrue(service.isPausedForSilence)
        service.checkSilence(at: 109)
        XCTAssertEqual(service.state, .listening, "Pensar un momento antes de hablar no cierra el micrófono")
        service.checkSilence(at: 111)
        XCTAssertEqual(service.state, .processing)
        service.cancel()
        service.beginListening(at: 200)
        service.pauseForInterruption(.background)
        XCTAssertEqual(service.state, .processing, "Deja de escuchar en el acto")
        service.receiveRecognitionUpdate(text: "", isFinal: true, error: nil, generation: service.sessionGeneration)
        XCTAssertEqual(service.state, .idle)
        XCTAssertNil(service.notice, "Sin una palabra dicha no hay nada que contar")
        service.beginListening(at: 300)
        service.receiveRecognitionUpdate(text: "Comprar pan", isFinal: false, error: nil, generation: service.sessionGeneration)
        service.pauseForInterruption(.background)
        service.receiveRecognitionUpdate(text: "Comprar pan y leche", isFinal: true, error: nil, generation: service.sessionGeneration)
        XCTAssertEqual(service.transcript, "Comprar pan y leche")
        XCTAssertEqual(service.notice, "El dictado se detuvo al salir. Tu texto sigue aquí.")
        service.cancel()
    }
}

@MainActor
final class NovaRelativeCaptureTests: XCTestCase {
    func testSpokenRelativeRequestsStayOnSemanticRoute() {
        for message in ["Hoy día como dos horas más tengo que salir a jugar fútbol", "en dos horas tengo fútbol",
                        "como en dos horas salgo a jugar", "dos horas más y tengo que salir", "en una hora más me voy",
                        "como media hora más tengo que salir", "tipo en 20 minutos me voy",
                        "hoy más rato como a las 5 salgo", "mañana como a las 8 tengo fútbol"] {
            XCTAssertEqual(NovaLocalRoutingPolicy.decide(message).route, .remoteAI, message)
        }
    }

    func testValidatedRelativeEventKeepsItsTimeThroughPersistenceAndReplay() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("RelativeCapture-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        defer { FocusLocalStore.flush(); FocusLocalStore.clearAll(); try? FileManager.default.removeItem(at: directory) }
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.events = []; store.tasks = []; store.novaMessages = []
        let message = "Hoy día como dos horas más tengo que salir a jugar fútbol"
        let event = BackendEventCreate(title: "Jugar fútbol", timeString: "12:13 PM", endTimeString: nil,
            dateString: "2026-09-10", section: "evening", icon: "event", reminderOffsets: nil,
            reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        let validation = NovaActionValidator.validate(actions: [.addEvent(event)], userText: message)
        XCTAssertFalse(validation.shouldAsk)
        let id = UUID().uuidString + ":0"
        let first = store.applyBackendActions(validation.safeActions, userText: message, actionIDs: [id])
        XCTAssertTrue(first.didMutate)
        let saved = try XCTUnwrap(store.events.first)
        XCTAssertEqual(Calendar.current.component(.hour, from: saved.startTime), 12)
        XCTAssertEqual(Calendar.current.component(.minute, from: saved.startTime), 13)
        FocusLocalStore.flush()
        let restored = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertEqual(restored.events.map(\.id), [saved.id])
        XCTAssertEqual(restored.events.first?.startTime, saved.startTime)
        _ = restored.applyBackendActions(validation.safeActions, userText: message, actionIDs: [id])
        XCTAssertEqual(restored.events.count, 1)
    }
}

extension NovaExecutionTests {
    func testEveryNewConversationIncludingMemoryAndShortAnswersUsesRemoteTransport() async {
        var requests: [NovaService.Request] = []
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            requests.append(request)
            return NovaService.Result(reply: "Respuesta simulada.", actions: [], smartActionsBlocked: false,
                smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .chatOnly,
                proposedActions: [], requestId: request.requestID.uuidString)
        })
        store.events = []; store.tasks = []; store.novaMessages = []
        store.settings.novaMemoryEnabled = true
        store.syncCredentials = .init(accessToken: "synthetic-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        let messages = ["comprar pan", "gym mañana 18:00", "Te tengo que ir a jugar al fútbol a las nueve P.M.",
            "tengo que ir a un bar con la agustina a las 10 acuérdame", "El en la tarea comprar regalo Agustina pónmela a las cinco",
            "hoy día como dos horas más tengo que salir a jugar fútbol", "sí", "de la noche", "mejor a las seis",
            "Cata es mi polola", "Qué sabes de mí", "Olvida todo", "no", "cuando llegue a casa avísame"]
        for message in messages {
            store.sendNovaMessage(message)
            XCTAssertTrue(store.isNovaTyping, message)
            for _ in 0..<200 where store.isNovaTyping { await Task.yield() }
            XCTAssertFalse(store.isNovaTyping, message)
        }
        XCTAssertEqual(requests.map(\.message), messages)
        XCTAssertTrue(requests.dropFirst().allSatisfy { !$0.history.isEmpty })
        XCTAssertTrue(store.events.isEmpty); XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertTrue(NovaMemoryStore.shared.activeMemories.isEmpty)
    }

    func testModelApprovedProposalUsesOriginalIdentityAndCannotDuplicateOnAnotherYes() async throws {
        var requests: [NovaService.Request] = []
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            requests.append(request)
            var result = NovaService.Result(reply: "Respuesta simulada.", actions: [], smartActionsBlocked: false,
                smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .chatOnly,
                proposedActions: [], requestId: request.requestID.uuidString)
            if let pending = request.pendingReview { result.proposalDecision = .init(id: pending.id, decision: .confirm) }
            return result
        })
        store.events = []; store.tasks = []; store.novaMessages = []
        store.receiveNovaResult(response([], mode: .proposal, proposed: [event("Fútbol")], requestID: UUID().uuidString), userText: "Organiza fútbol mañana a las 11")
        let original = try XCTUnwrap(store.novaPendingProposal)
        store.syncCredentials = .init(accessToken: "synthetic-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("sí")
        XCTAssertTrue(store.events.isEmpty)
        for _ in 0..<200 where store.isNovaTyping { await Task.yield() }
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests[0].pendingReview?.id, original.id.uuidString)
        XCTAssertEqual(requests[0].pendingReview?.actionLabels, original.actionLabels)
        XCTAssertNil(store.novaPendingProposal)
        let saved = try XCTUnwrap(store.events.first)
        XCTAssertEqual(store.events.count, 1)
        store.sendNovaMessage("confirmo")
        for _ in 0..<200 where store.isNovaTyping { await Task.yield() }
        XCTAssertEqual(requests.count, 2)
        XCTAssertNil(requests[1].pendingReview)
        XCTAssertEqual(store.events.map(\.id), [saved.id])
        FocusLocalStore.flush()
        XCTAssertEqual(FocusDataStore(restoreAccount: false, schedulesNotifications: false).events.map(\.id), [saved.id])
    }

    /// «Aplícala y anota comprar leche», «no, gracias. ¿Qué tengo mañana?»: contesta la propuesta y hace lo demás.
    func testAnsweringAProposalAndAskingForMoreDoesBoth() async throws {
        let milk = BackendAction.addTask(BackendTaskCreate(label: "Comprar leche", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil))
        /// `open`: cuántas cosas quedaron por revisar al terminar el turno. Al salir de la cuenta se borran.
        var open: Int?
        func talk(_ decision: NovaService.ProposalDecision.Decision, _ rest: NovaService.Result) async throws -> (FocusDataStore, [NovaMessage]) {
            let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
                var result = rest
                result.proposalDecision = .init(id: try XCTUnwrap(request.pendingReview?.id), decision: decision)
                return result
            })
            store.events = []; store.tasks = []; store.novaMessages = []
            store.receiveNovaResult(response([], mode: .proposal, proposed: [event("Ensayo")], requestID: UUID().uuidString), userText: "Organiza un ensayo mañana a las 11")
            store.syncCredentials = .init(accessToken: "synthetic-only", userId: UUID())
            NovaAIConsent.grant()
            defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
            store.sendNovaMessage("contesta la propuesta y pide algo más")
            for _ in 0..<200 where store.isNovaTyping { await Task.yield() }
            open = store.novaPendingProposal?.actionLabels.count
            let sent = try XCTUnwrap(store.novaMessages.lastIndex { $0.role == .user })
            return (store, Array(store.novaMessages[(sent + 1)...]))
        }
        let id = { UUID().uuidString }
        // Las dos cosas quedan, y se cuentan en un solo recibo.
        let (both, told) = try await talk(.confirm, response([milk], requestID: id()))
        XCTAssertEqual(both.events.map(\.title), ["Ensayo"]); XCTAssertEqual(both.tasks.map(\.title), ["Comprar leche"])
        XCTAssertNil(open); XCTAssertNil(both.novaErrorMessage)
        XCTAssertEqual(told.count, 1); XCTAssertEqual(told.first?.actionLabels.count, 2)
        XCTAssertTrue(told.first?.content.hasPrefix("Listo.") == true && told.first?.content.contains("• Ensayo") == true && told.first?.content.contains("• Comprar leche") == true, told.first?.content ?? "")
        XCTAssertEqual(both.homeReply?.id, told.first?.id, "También se ve en la barra")
        // Lo rechazado no vuelve.
        let (left, leftTold) = try await talk(.discard, response([milk], requestID: id()))
        XCTAssertTrue(left.events.isEmpty); XCTAssertEqual(left.tasks.map(\.title), ["Comprar leche"]); XCTAssertNil(open)
        XCTAssertEqual(leftTold.map(\.content), ["De acuerdo. No apliqué la propuesta.", "Tarea «Comprar leche» agregada."])
        // Falta un dato de lo nuevo, o solo preguntó algo: primero el recibo de lo aplicado y después la respuesta.
        for rest in [response([], mode: .clarification, ask: true, reply: "¿A qué hora es «Dentista»?", requestID: id()),
                     response([], mode: .chatOnly, reply: "Mañana tienes el ensayo a las 11:00.", requestID: id())] {
            let (asked, answers) = try await talk(.confirm, rest)
            XCTAssertEqual(asked.events.map(\.title), ["Ensayo"]); XCTAssertEqual(answers.count, 2)
            XCTAssertTrue(answers.first?.content.hasPrefix("Listo, «Ensayo»") == true, answers.first?.content ?? ""); XCTAssertEqual(answers.last?.content, rest.reply)
        }
        // Lo nuevo también puede pedir revisión.
        let (again, shown) = try await talk(.confirm, response([], mode: .proposal, proposed: [event("Dentista")], requestID: id()))
        XCTAssertEqual(again.events.map(\.title), ["Ensayo"]); XCTAssertEqual(open, 1)
        XCTAssertTrue(shown.first?.content.hasPrefix("Listo, «Ensayo»") == true && shown.last?.content.contains("Preparé una propuesta") == true)
        // Si lo nuevo ya existía, se dice, y lo aplicado se cuenta igual.
        let (twice, repeated) = try await talk(.confirm, response([event("Ensayo")], requestID: id()))
        XCTAssertEqual(twice.events.count, 1); XCTAssertEqual(repeated.count, 2)
        XCTAssertTrue(repeated.first?.content.hasPrefix("Listo, «Ensayo»") == true && repeated.last?.content.contains("no lo repetí") == true, repeated.map(\.content).joined(separator: " | "))
    }

    func testModelCannotConfirmAReplacedProposal() async throws {
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            // Ni la propuesta, que ya no es esa, ni lo que venía con ella.
            var result = NovaService.Result(reply: "Listo.", actions: [.addTask(BackendTaskCreate(label: "Comprar leche", priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil))], smartActionsBlocked: false, smartActionsMessage: nil,
                confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: request.requestID.uuidString)
            result.proposalDecision = .init(id: UUID().uuidString, decision: .confirm)
            return result
        })
        store.events = []; store.tasks = []
        store.receiveNovaResult(response([], mode: .proposal, proposed: [event()]), userText: "Organiza dentista mañana a las 11")
        let pending = try XCTUnwrap(store.novaPendingProposal?.id)
        store.syncCredentials = .init(accessToken: "synthetic-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("sí")
        for _ in 0..<200 where store.isNovaTyping { await Task.yield() }
        XCTAssertEqual(store.novaPendingProposal?.id, pending)
        XCTAssertTrue(store.events.isEmpty); XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertEqual(store.novaLastFailedInput, "sí")
    }

    func testSimpleRequestTransportFailureKeepsDraftAndNeverFallsBack() async {
        var calls = 0
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            calls += 1; throw URLError(.notConnectedToInternet)
        })
        store.events = []; store.tasks = []
        store.syncCredentials = .init(accessToken: "synthetic-only", userId: UUID())
        NovaAIConsent.grant()
        defer { store.syncCredentials = nil; store.cancelNovaRequest(); NovaAIConsent.revoke() }
        store.sendNovaMessage("comprar pan")
        for _ in 0..<200 where store.isNovaTyping { await Task.yield() }
        XCTAssertEqual(calls, 1); XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertEqual(store.novaLastFailedInput, "comprar pan")
        XCTAssertNotNil(store.novaErrorMessage)
    }

    func testOldBackendCannotReceiveAReviewDecisionMessage() async throws {
        NovaCapabilityURLProtocol.configure(.init())
        let session = capabilitySession()
        defer { session.invalidateAndCancel() }
        do {
            _ = try await NovaService.send(message: "sí", events: [], tasks: [], history: [], accessToken: "synthetic-only",
                pendingReview: .init(id: "proposal-1", originalRequest: "Borra la tarea", actionLabels: ["Eliminar tarea"]), session: session)
            XCTFail("The old backend cannot interpret a bound review decision")
        } catch let error as NovaServiceError {
            guard case .runtimeUpdating = error else { return XCTFail("Wrong error") }
        }
        XCTAssertEqual(NovaCapabilityURLProtocol.requests.map { $0.httpMethod }, ["GET"])
    }
}

extension NovaExecutionTests {
    // Predetermined model responses: these test client execution, not model quality.
    private func fixtureStore(_ replies: [NovaService.Result]) -> FocusDataStore {
        var pending = replies
        let subject = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            guard !pending.isEmpty else { XCTFail("Unexpected additional provider call"); throw NovaServiceError.offline }
            let next = pending.removeFirst()
            return NovaService.Result(reply: next.reply, actions: next.actions, smartActionsBlocked: next.smartActionsBlocked,
                smartActionsMessage: next.smartActionsMessage, confidence: next.confidence, shouldAskUser: next.shouldAskUser,
                mode: next.mode, proposedActions: next.proposedActions, requestId: request.requestID.uuidString)
        })
        subject.settings.novaMemoryEnabled = false
        subject.syncCredentials = .init(accessToken: "synthetic-only", userId: UUID())
        NovaAIConsent.grant()
        return subject
    }
    private func sendFixture(_ subject: FocusDataStore, _ message: String) async {
        subject.sendNovaMessage(message)
        for _ in 0..<200 where subject.isNovaTyping { await Task.yield() }
        XCTAssertFalse(subject.isNovaTyping)
    }
    private func fixtureEvent(_ title: String = "Dentista", day: Date, hour: Int) -> BackendAction {
        .addEvent(BackendEventCreate(title: title, timeString: String(format: "%02d:00", hour), endTimeString: nil,
            dateString: NovaTimeFormatter.formatISODate(from: day), section: nil, icon: "event", reminderOffsets: nil,
            reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
    }
    private func question(_ text: String) -> NovaService.Result {
        response([], mode: .clarification, ask: true, reply: text)
    }

    // MARK: - Avisos y alarmas

    /// Una actividad que empieza dentro de `minutes`, como la manda el servidor.
    private func soon(_ title: String, in minutes: Double, icon: String = "event", offsets: [Int]? = nil, alarm: Bool? = nil) -> BackendAction {
        let start = Date().addingTimeInterval(minutes * 60 + 5)
        return .addEvent(BackendEventCreate(title: title, timeString: DateFormatters.hourMinute.string(from: start), endTimeString: nil,
            dateString: NovaTimeFormatter.formatISODate(from: start), section: nil, icon: icon, reminderOffsets: offsets,
            reminderNotes: nil, location: nil, notes: nil, subtitle: nil, alarm: alarm))
    }

    func testTheReceiptSaysWhenItWillAlert() throws {
        let cases: [(BackendAction, String, [Int]?)] = [
            (soon("Buscar a mi hermano", in: 60), "Te aviso 10 minutos antes y a la hora.", nil),
            (soon("Buscar a mi hermano", in: 5), "Te aviso a esa hora.", nil),
            // «Avísame 10 minutos antes» de algo que empieza en 5 no se queda callado.
            (soon("Buscar a mi hermano", in: 5, offsets: [10]), "Te aviso a esa hora.", [10, 0]),
            (soon("Sacar la comida del horno", in: 60, icon: "alarm"), "Te aviso a esa hora.", nil),
            (soon("Dentista", in: 300, offsets: [120]), "Te aviso 2 horas antes y a la hora.", [120, 0]),
            (soon("Dentista", in: 60, offsets: []), "No te avisaré.", []),
        ]
        for (action, sentence, offsets) in cases {
            let store = store()
            store.settings.notificationsEnabled = true
            store.receiveNovaResult(response([action], requestID: UUID().uuidString), userText: "tengo que ir a buscar a mi hermano")
            XCTAssertEqual(store.novaMessages.last?.receiptNotes, sentence)
            XCTAssertEqual(store.events.first?.reminderOffsets, offsets, sentence)
        }
        let store = store()
        store.settings.notificationsEnabled = true
        store.settings.eventAlertStyle = .onRequest
        store.receiveNovaResult(response([soon("Dentista", in: 60)], requestID: UUID().uuidString), userText: "dentista en una hora")
        XCTAssertNil(store.novaMessages.last?.receiptNotes, "Eligió avisos solo si los pide")
    }

    func testAskingToBeWokenUpSetsAnAlarmAndSaysWhatWillReallyHappen() throws {
        defer { AlarmService.testAccess = nil }
        let expected: [(AlarmService.Access, String)] = [
            (.authorized, "Suena como alarma, aunque el iPhone esté en silencio."),
            (.denied, "Te llegará una notificación. Para que suene como alarma, permite las alarmas de Focus en Ajustes del iPhone."),
            (.unavailable, "Te llegará una notificación que se repite unos 4 minutos, pero no suena con el iPhone en silencio ni en No molestar. Pon también la alarma en el Reloj; desde iOS 26 la pone Focus."),
        ]
        for (access, sentence) in expected {
            AlarmService.testAccess = access
            let store = store()
            store.settings.notificationsEnabled = true
            store.receiveNovaResult(response([soon("Despertar", in: 600, icon: "alarm", offsets: [0], alarm: true)], requestID: UUID().uuidString),
                                    userText: "despiértame a las 9")
            let saved = try XCTUnwrap(store.events.first)
            XCTAssertEqual(saved.alarm, true)
            XCTAssertEqual(saved.isReminder, true)
            XCTAssertEqual(saved.reminderOffsets, [0])
            XCTAssertEqual(store.novaMessages.last?.receiptNotes, sentence)
            XCTAssertEqual(AlarmService.planned(store.events, now: Date()).map(\.eventID), [saved.id])
            // Si la alarma no puede sonar, la notificación sí llega.
            XCTAssertEqual(LocalNotificationService.plannedFireDates(for: saved, now: Date()), [saved.startTime])
        }
    }

    /// Hay iPhone donde el permiso de alarmas sigue «sin decidir» después de aceptarlo: ahí la primera
    /// alarma no se ponía y Focus seguía prometiendo que iba a sonar.
    func testTheAnswerToTheAlarmQuestionCountsWhenTheIPhoneStillSaysUndecided() {
        XCTAssertEqual(AlarmService.settled(.notDetermined, answered: .authorized), .authorized)
        XCTAssertEqual(AlarmService.settled(.notDetermined, answered: .denied), .denied, "No la pondrá: queda la notificación, y se dice")
        XCTAssertEqual(AlarmService.settled(.notDetermined, answered: nil), .notDetermined, "Todavía no se le pregunta")
        XCTAssertEqual(AlarmService.settled(.denied, answered: .authorized), .denied, "Lo quitó después en Ajustes")
        XCTAssertEqual(AlarmService.settled(.authorized, answered: .denied), .authorized, "Lo dio después en Ajustes")
    }

    /// Con los avisos apagados y sin saber si el iPhone pondrá la alarma, tiene que quedar la notificación.
    func testTheFirstAlarmAlsoAsksForNotifications() async throws {
        AlarmService.testAccess = .notDetermined
        LocalNotificationService.testStatus = .notDetermined
        defer { AlarmService.testAccess = nil; LocalNotificationService.testStatus = nil }
        LocalNotificationService.testRequests = 0
        func settle() async throws { try await Task.sleep(for: .milliseconds(400)) }
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false)
        store.events = []
        store.updateSettings { $0.remindersEnabled = false; $0.dayNotesEnabled = false; $0.proactiveAdviceEnabled = nil; $0.morningSummaryEnabled = nil }
        try await settle()
        XCTAssertEqual(LocalNotificationService.testRequests, 0, "Nada que avisar: no se molesta a nadie")
        store.addEvent(FocusEvent(title: "Despertar", startTime: Date().addingTimeInterval(36_000), reminderOffsets: [0], alarm: true))
        try await settle()
        XCTAssertGreaterThan(LocalNotificationService.testRequests, 0)
        // Con la alarma ya permitida, no hace falta.
        store.events = []
        store.bootstrapLocalNotifications()
        try await settle()
        AlarmService.testAccess = .authorized
        LocalNotificationService.testRequests = 0
        store.addEvent(FocusEvent(title: "Despertar", startTime: Date().addingTimeInterval(36_000), reminderOffsets: [0], alarm: true))
        try await settle()
        XCTAssertEqual(LocalNotificationService.testRequests, 0)
        store.events = []
        store.bootstrapLocalNotifications()
        try await settle()
    }

    /// Con los avisos apagados, «despiértame» igual avisa: es un pedido aparte. En un
    /// iPhone sin alarmas decía que llegaría una notificación que nadie programaba.
    func testAnAlarmAlertsEvenWithTheOtherAlertsOff() throws {
        AlarmService.testAccess = .unavailable
        defer { AlarmService.testAccess = nil }
        let store = store()
        store.settings.remindersEnabled = false
        store.receiveNovaResult(response([soon("Dentista", in: 300)], requestID: UUID().uuidString), userText: "dentista en 5 horas")
        XCTAssertTrue(store.alertingEvents.isEmpty, "Los demás siguen apagados")
        store.receiveNovaResult(response([soon("Despertar", in: 600, icon: "alarm", offsets: [0], alarm: true)], requestID: UUID().uuidString),
                                userText: "despiértame a las 9")
        XCTAssertEqual(store.alertingEvents.map(\.title), ["Despertar"])
        XCTAssertEqual(LocalNotificationService.plannedWindow(events: store.alertingEvents, now: Date()).count, 1)
        XCTAssertTrue(try XCTUnwrap(store.novaMessages.last?.receiptNotes).hasPrefix(AlarmService.onlyNotifies))
        store.settings.remindersEnabled = true
        XCTAssertEqual(store.alertingEvents.count, 2)
    }

    /// El aviso de lo guardado dice qué hizo Focus (pedido del dueño, 30-12-2026).
    func testTheNoticeSaysWhatFocusDid() throws {
        AlarmService.testAccess = .authorized
        defer { AlarmService.testAccess = nil }
        let store = store()
        store.settings.novaMemoryEnabled = true
        defer { NovaMemoryStore.shared.clearAll() }
        func task(_ title: String) -> BackendAction { .addTask(BackendTaskCreate(label: title, priority: nil, category: nil, linkedEventId: nil, parentTaskId: nil)) }
        func said(_ actions: [BackendAction], line: UInt = #line) -> String? {
            store.receiveNovaResult(response(actions, requestID: UUID().uuidString), userText: "hazlo")
            // Quitar algo se confirma antes.
            if store.novaPendingProposal != nil { store.confirmNovaProposal() }
            XCTAssertTrue(store.novaMessages.last?.isBrief == true, store.novaMessages.last?.content ?? "", line: line)
            return store.novaMessages.last?.savedTitle
        }
        func id(_ title: String) throws -> String {
            try XCTUnwrap(store.events.first { $0.title == title }?.id ?? store.tasks.first { $0.title == title }?.id, title).uuidString
        }
        XCTAssertEqual(said([soon("Dentista", in: 300)]), "Focus te lo agendó")
        XCTAssertEqual(said([soon("Yoga", in: 400), soon("Cena", in: 500)]), "Focus te agendó 2 cosas")
        XCTAssertEqual(said([task("Comprar pan")]), "Focus te lo anotó")
        XCTAssertEqual(said([task("Regar"), task("Barrer"), task("Lavar")]), "Focus te anotó 3 tareas")
        XCTAssertEqual(said([soon("Ensayo", in: 600), task("Llevar las partituras")]), "Focus te guardó 2 cosas")
        XCTAssertEqual(said([soon("Tomar agua", in: 200, icon: "alarm")]), "Focus te lo va a recordar")
        XCTAssertEqual(said([soon("Despertar", in: 700, icon: "alarm", offsets: [0], alarm: true)]), "Focus te puso la alarma")
        XCTAssertEqual(said([.saveMemory(key: "bebida", value: "Prefiere el té", category: "preference")]), "Focus lo va a recordar")
        XCTAssertEqual(said([.editEvent(id: try id("Dentista"), updates: BackendEventUpdates(title: "Dentista de Leo", timeString: nil, endTimeString: nil, dateString: nil,
            location: nil, reminderOffsets: nil, reminderNotes: nil))]), "Focus te lo cambió")
        XCTAssertEqual(said([.completeTask(id: try id("Comprar pan"), done: true)]), "Focus lo marcó como hecho")
        XCTAssertEqual(said([.deleteEvent(id: try id("Cena"))]), "Focus te lo quitó")
        XCTAssertEqual(said([.deleteEvent(id: try id("Yoga")), task("Llamar a Ana")]), "Focus hizo 2 cambios")
        // Un recibo de antes de esta build no trae qué hizo.
        XCTAssertEqual(NovaMessage(role: .nova, content: "", actionLabels: ["Yoga"]).savedTitle, "Guardado en Focus")
    }

    /// Se va solo si no trae nada más que leer: lo que quedó fuera o lo que no va a sonar se queda en la pantalla.
    func testWhatHasToBeReadStaysOnScreen() throws {
        AlarmService.testAccess = .authorized
        defer { AlarmService.testAccess = nil }
        let store = store()
        func answer(_ actions: [BackendAction]) throws -> NovaMessage {
            store.receiveNovaResult(response(actions, requestID: UUID().uuidString), userText: "hazlo")
            return try XCTUnwrap(store.novaMessages.last)
        }
        let saved = try answer([soon("Dentista", in: 300)])
        XCTAssertEqual(saved.receiptNotes, "Te aviso 10 minutos antes y a la hora.")
        XCTAssertTrue(store.isPassing(saved))
        // Lo segundo ya estaba: se guardó una sola y se dice cuál no.
        let partly = try answer([soon("Yoga", in: 400), soon("Dentista", in: 300)])
        XCTAssertEqual(partly.actionLabels.count, 1)
        XCTAssertTrue(partly.receiptNotes?.contains("no lo repetí") == true, partly.content)
        XCTAssertFalse(store.isPassing(partly))
        // Una respuesta corta también se va, y con unos segundos más que lo guardado. Lo que pregunta algo, no cabe entero o falló, se queda.
        func reply(_ text: String, failed: Bool? = nil) throws -> NovaMessage {
            store.appendNovaReply(text, failed: failed)
            return try XCTUnwrap(store.novaMessages.last)
        }
        let short = try reply("En el aviso de las 8:08 te recuerdo «Llevar las toallas».")
        XCTAssertTrue(store.isPassing(short))
        XCTAssertEqual([saved.secondsOnScreen, short.secondsOnScreen], [3, 4])
        XCTAssertTrue(store.isPassing(try reply("Anoté «¿Llamar a Ana?» para mañana.")), "La pregunta es de la persona, no de Focus")
        let longer = try reply("El dentista es a las 10. Después tienes libre hasta la clase de inglés, que hoy empieza a las 18:00 y dura una hora.")
        XCTAssertTrue(store.isPassing(longer))
        XCTAssertGreaterThan(longer.secondsOnScreen, 5); XCTAssertLessThan(longer.secondsOnScreen, 7.5)
        for text in ["¿A qué hora te lo recuerdo?", "Hoy tienes libre la tarde. ¿Te agendo la compra a las 17:00?", String(repeating: "Primero lo más corto. ", count: 9),
                     "Tu día:\n- Dentista\n- Clase de inglés\n- Yoga"] {
            XCTAssertFalse(store.isPassing(try reply(text)), text)
        }
        XCTAssertFalse(store.isPassing(try reply("No pude responder.", failed: true)))

        // Sin permiso de notificaciones, lo que pidió que le recordaran se queda y no promete nada en el título. Lo demás ya lo
        // cuenta la barra de arriba cada vez.
        AlarmService.testAccess = .denied
        store.testNotificationsDenied = true
        let meeting = try answer([soon("Reunión", in: 800)])
        XCTAssertEqual(meeting.savedTitle, "Focus te lo agendó")
        XCTAssertTrue(store.isPassing(meeting))
        for action in [soon("Sacar la ropa", in: 100, icon: "alarm"), soon("Despertar", in: 900, icon: "alarm", offsets: [0], alarm: true), soon("Clase", in: 950, offsets: [30, 0])] {
            let unheard = try answer([action])
            XCTAssertEqual(unheard.savedTitle, "Focus te lo agendó")
            XCTAssertFalse(store.isPassing(unheard), unheard.content)
        }
    }

    /// El aviso deja la pantalla y no vuelve; lo que dijo sigue en la conversación.
    func testTheNoticeGoesAwayAndStaysInTheConversation() throws {
        let store = store()
        store.receiveNovaResult(response([soon("Dentista", in: 300)], requestID: UUID().uuidString), userText: "dentista en 5 horas")
        let notice = try XCTUnwrap(store.homeReply)
        store.setHomeReplyReading(notice.id, reading: true)
        store.retireNotice(UUID())
        XCTAssertEqual(store.homeReply?.id, notice.id, "Otro aviso que se va no se lleva este")
        store.retireNotice(notice.id)
        XCTAssertNil(store.homeReply)
        store.refreshHomeReply()
        XCTAssertNil(store.homeReply)
        XCTAssertEqual(store.novaMessages.last?.id, notice.id)
        XCTAssertEqual(store.events.map(\.title), ["Dentista"])
    }

    /// Sin permiso de notificaciones no llega nada, y Focus no puede prometerlo.
    func testWithoutPermissionToNotifyFocusDoesNotPromiseAnAlert() {
        defer { AlarmService.testAccess = nil }
        let cannot = "No podré avisarte: Focus no tiene permiso de notificaciones en este iPhone."
        for (access, sentence) in [(AlarmService.Access.unavailable, cannot), (.denied, cannot),
                                   (.authorized, "Suena como alarma, aunque el iPhone esté en silencio.")] {
            AlarmService.testAccess = access
            let store = store()
            store.testNotificationsDenied = true
            store.receiveNovaResult(response([soon("Despertar", in: 600, icon: "alarm", offsets: [0], alarm: true)], requestID: UUID().uuidString),
                                    userText: "despiértame a las 9")
            XCTAssertEqual(store.novaMessages.last?.receiptNotes, sentence)
            store.receiveNovaResult(response([soon("Dentista", in: 300)], requestID: UUID().uuidString), userText: "dentista en 5 horas")
            XCTAssertEqual(store.novaMessages.last?.receiptNotes, cannot)
        }
    }

    /// Con los avisos apagados y sin permiso, cambiar cualquier ajuste borraba la
    /// advertencia, y la alarma volvía a prometer una notificación que no llega.
    func testTheWarningAboutPermissionStaysWhenAnotherSettingChanges() async throws {
        AlarmService.testAccess = .unavailable
        LocalNotificationService.testStatus = .denied
        defer { AlarmService.testAccess = nil; LocalNotificationService.testStatus = nil }
        let store = FocusDataStore(restoreAccount: false)
        func settle() async throws { try await Task.sleep(for: .milliseconds(400)) }
        store.updateSettings { $0.remindersEnabled = false; $0.dayNotesEnabled = false; $0.proactiveAdviceEnabled = nil; $0.morningSummaryEnabled = nil }
        store.events = []
        store.bootstrapLocalNotifications()
        try await settle()
        XCTAssertFalse(store.notificationPermissionDenied, "Nada que avisar: no se molesta a nadie")
        XCTAssertTrue(store.notificationsDenied)
        store.addEvent(FocusEvent(title: "Despertar", startTime: Date().addingTimeInterval(36_000), reminderOffsets: [0], alarm: true))
        try await settle()
        XCTAssertTrue(store.notificationPermissionDenied)
        store.updateSettings { $0.appearance = $0.appearance == .dark ? .light : .dark }
        try await settle()
        XCTAssertTrue(store.notificationPermissionDenied)
        XCTAssertTrue(store.notificationsDenied)
        LocalNotificationService.testStatus = .authorized
        store.bootstrapLocalNotifications()
        try await settle()
        XCTAssertFalse(store.notificationPermissionDenied)
        XCTAssertFalse(store.notificationsDenied)
        store.events = []
        store.bootstrapLocalNotifications()
        try await settle()
    }

    /// La pregunta del iPhone llega después de que Focus dijo «Te aviso…». Con «No permitir»,
    /// esa frase deja de ser cierta y se corrige donde está.
    func testTheAlarmNoteOnlyTalksAboutWhatIsStillAhead() {
        AlarmService.testAccess = .denied
        defer { AlarmService.testAccess = nil }
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false)
        let now = Date()
        func alarm(_ seconds: TimeInterval) -> FocusEvent {
            FocusEvent(title: "Despertar", startTime: now.addingTimeInterval(seconds), reminderOffsets: [0], alarm: true)
        }
        XCTAssertEqual(store.alarmNote(for: alarm(600), now: now), "Sin permiso de alarmas: te llegará una notificación")
        XCTAssertNil(store.alarmNote(for: alarm(-600), now: now), "Esa hora ya pasó")
        XCTAssertNil(store.alarmNote(for: FocusEvent(title: "Dentista", startTime: now.addingTimeInterval(600)), now: now), "No es una alarma")
    }

    /// «No permitir» en la pregunta de las alarmas: lo que ya había prometido se corrige ahí mismo.
    func testDenyingAlarmsCorrectsWhatWasPromised() async throws {
        AlarmService.testAccess = .notDetermined
        LocalNotificationService.testStatus = .authorized
        defer {
            AlarmService.testAccess = nil; LocalNotificationService.testStatus = nil
            UserDefaults.standard.removeObject(forKey: "focus.v2.notificationsDenied")
        }
        func settle() async throws { try await Task.sleep(for: .milliseconds(400)) }
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false)
        store.events = []; store.novaMessages = []
        store.updateSettings { $0.notificationsEnabled = true; $0.remindersEnabled = true }
        store.receiveNovaResult(response([soon("Despertar", in: 600, icon: "alarm", offsets: [0], alarm: true)], requestID: UUID().uuidString),
                                userText: "despiértame a las 9")
        try await settle()
        XCTAssertEqual(store.novaMessages.last?.receiptNotes, "Suena como alarma, aunque el iPhone esté en silencio.")
        AlarmService.testAccess = .denied
        store.bootstrapLocalNotifications()
        try await settle()
        XCTAssertEqual(store.novaMessages.last?.receiptNotes, "Te llegará una notificación. Para que suene como alarma, permite las alarmas de Focus en Ajustes del iPhone.")
        XCTAssertEqual(store.novaMessages.count, 1, "No escribe otro mensaje para decir lo mismo")
        XCTAssertEqual(store.novaMessages.last?.savedTitle, "Focus te lo agendó", "El título tampoco promete la alarma")
        XCTAssertEqual(store.novaMessages.last?.isBrief, false, "Hay que alcanzar a leerlo")
        store.events = []
        store.bootstrapLocalNotifications()
        try await settle()
    }

    /// Lo que ya sonó, o lo que dijo de otra actividad, sigue siendo cierto: negar las alarmas
    /// no lo reescribe, y siempre se explica qué va a pasar con la alarma.
    func testDenyingAlarmsLeavesOtherPromisesAlone() async throws {
        LocalNotificationService.testStatus = .authorized
        defer {
            AlarmService.testAccess = nil; LocalNotificationService.testStatus = nil
            UserDefaults.standard.removeObject(forKey: "focus.v2.notificationsDenied")
        }
        func settle() async throws { try await Task.sleep(for: .milliseconds(400)) }
        for (action, said, left) in [(soon("Sacar la ropa", in: 5, icon: "alarm"), "Te aviso a esa hora.", -60.0),
                                     (soon("Tomar la pastilla", in: 5, icon: "alarm", offsets: [0], alarm: true), "Suena como alarma, aunque el iPhone esté en silencio.", -60.0),
                                     (soon("Buscar a mi hermano", in: 60), "Te aviso 10 minutos antes y a la hora.", 300.0)] {
            AlarmService.testAccess = .notDetermined
            let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false)
            store.events = []; store.novaMessages = []
            store.updateSettings { $0.notificationsEnabled = true; $0.remindersEnabled = true }
            store.receiveNovaResult(response([action], requestID: UUID().uuidString), userText: "tengo que ir a buscar a mi hermano")
            XCTAssertEqual(store.novaMessages.last?.receiptNotes, said)
            // Pasa el rato, y después pone una alarma a mano.
            store.events[0].startTime = Date().addingTimeInterval(left)
            XCTAssertTrue(store.addEvent(FocusEvent(title: "Despertar", startTime: Date().addingTimeInterval(36_000), reminderOffsets: [0], alarm: true)))
            try await settle()
            AlarmService.testAccess = .denied
            store.bootstrapLocalNotifications()
            try await settle()
            XCTAssertEqual(store.novaMessages.first?.receiptNotes, said, "Lo que dijo de otra actividad no se toca")
            XCTAssertEqual(store.novaMessages.last?.content.hasPrefix("Sin ese permiso no puede sonar como alarma"), true)
            store.events = []
            store.bootstrapLocalNotifications()
            try await settle()
        }
    }

    func testDenyingNotificationsCorrectsWhatWasPromised() async throws {
        AlarmService.testAccess = .unavailable
        LocalNotificationService.testStatus = .authorized
        defer {
            AlarmService.testAccess = nil; LocalNotificationService.testStatus = nil
            UserDefaults.standard.removeObject(forKey: "focus.v2.notificationsDenied")
        }
        func settle() async throws { try await Task.sleep(for: .milliseconds(400)) }
        let store = FocusDataStore(syncTransport: noNetwork, restoreAccount: false)
        store.events = []; store.novaMessages = []
        store.updateSettings { $0.notificationsEnabled = true; $0.remindersEnabled = true }
        store.receiveNovaResult(response([soon("Dentista", in: 300, offsets: [30, 0])], requestID: UUID().uuidString), userText: "dentista en 5 horas")
        try await settle()
        XCTAssertEqual(store.novaMessages.last?.receiptNotes, "Te aviso 30 minutos antes y a la hora.")
        XCTAssertEqual(store.novaMessages.last?.actionLabels.first?.contains("aviso"), true)
        LocalNotificationService.testStatus = .denied
        store.bootstrapLocalNotifications()
        try await settle()
        XCTAssertEqual(store.novaMessages.last?.receiptNotes, "No podré avisarte: Focus no tiene permiso de notificaciones en este iPhone.")
        XCTAssertEqual(store.novaMessages.last?.actionLabels.first?.contains("aviso"), false)
        XCTAssertEqual(store.novaMessages.count, 1, "No escribe otro mensaje")
        // Al abrir la app otra vez ya lo sabe, sin esperar a que el iPhone conteste.
        let reopened = FocusDataStore(syncTransport: noNetwork, restoreAccount: false)
        XCTAssertTrue(reopened.notificationsDenied)
        LocalNotificationService.testStatus = .authorized
        store.bootstrapLocalNotifications()
        try await settle()
        XCTAssertEqual(store.novaMessages.last?.receiptNotes, "Te aviso 30 minutos antes y a la hora.", "Lo permitió: vuelve a ser cierto")
        store.events = []
        store.bootstrapLocalNotifications()
        try await settle()
    }

    /// Un plan por revisar no puede decir «Con alarma» si el iPhone no la va a poner.
    func testAProposalOnlySaysAlarmWhenItWillRing() throws {
        defer { AlarmService.testAccess = nil }
        let store = store()
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Despertar", startTime: Date().addingTimeInterval(36_000))))
        let id = try XCTUnwrap(store.events.first?.id).uuidString
        for (access, denied, word) in [(AlarmService.Access.unavailable, false, "Con aviso"), (.denied, false, "Con aviso"),
                                       (.unavailable, true, "Sin permiso para avisarte"), (.denied, true, "Sin permiso para avisarte"),
                                       (.notDetermined, true, "Con alarma"), (.authorized, true, "Con alarma")] {
            AlarmService.testAccess = access
            store.testNotificationsDenied = denied
            let updates = BackendEventUpdates(title: nil, timeString: nil, endTimeString: nil, dateString: nil, location: nil,
                                              reminderOffsets: nil, reminderNotes: nil, alarm: true)
            let lines = store.proposalLines(for: [soon("Despertar", in: 600, icon: "alarm", offsets: [0], alarm: true),
                                                  .editEvent(id: id, updates: updates)])
            XCTAssertEqual(lines.count, 2)
            for line in lines { XCTAssertTrue(line.detail?.contains(word) == true, "\(access): \(line.detail ?? "nada")") }
        }
    }

    func testAnAlarmCanBeAddedMovedAndRemoved() throws {
        AlarmService.testAccess = .authorized
        defer { AlarmService.testAccess = nil }
        let store = store()
        store.settings.notificationsEnabled = true
        // Mañana a las 10: media hora después sigue siendo el mismo día, corra a la hora que corra.
        let calendar = Calendar.current
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: DateComponents(day: 1, hour: 10), to: calendar.startOfDay(for: Date())))
        store.receiveNovaResult(response([soon("Dentista", in: tomorrow.timeIntervalSinceNow / 60)], requestID: UUID().uuidString), userText: "dentista mañana a las 10")
        let id = try XCTUnwrap(store.events.first?.id)
        func change(_ text: String, time: String? = nil, offsets: [Int]? = nil, alarm: Bool? = nil) -> String? {
            let updates = BackendEventUpdates(title: nil, timeString: time, endTimeString: nil, dateString: nil, location: nil,
                                              reminderOffsets: offsets, reminderNotes: nil, alarm: alarm)
            store.receiveNovaResult(response([.editEvent(id: id.uuidString, updates: updates)], requestID: UUID().uuidString), userText: text)
            return store.novaMessages.last?.receiptNotes
        }
        XCTAssertEqual(change("ponle una alarma al dentista", offsets: [0], alarm: true), "Suena como alarma, aunque el iPhone esté en silencio.")
        XCTAssertEqual(store.events.first?.alarm, true)
        let later = DateFormatters.hourMinute.string(from: try XCTUnwrap(store.events.first).startTime.addingTimeInterval(1_800))
        XCTAssertEqual(change("mueve el dentista media hora", time: later), "Suena como alarma, aunque el iPhone esté en silencio.")
        XCTAssertEqual(store.events.first?.alarm, true, "Cambiar la hora no le quita la alarma")
        XCTAssertEqual(change("quítale la alarma al dentista", offsets: [0], alarm: false), "Te aviso a esa hora.")
        XCTAssertNil(store.events.first?.alarm)
        XCTAssertEqual(change("no me avises del dentista", offsets: [], alarm: false), "No te avisaré.")
        XCTAssertTrue(AlarmService.planned(store.events, now: Date()).isEmpty)
        XCTAssertTrue(LocalNotificationService.plannedFireDates(for: try XCTUnwrap(store.events.first), now: Date()).isEmpty)
    }

    func testIPhoneCalendarReachesTheAssistantOnlyWithPermissionAndChangesStayInFocus() async throws {
        let day = Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400)
        let meeting = FocusEvent(title: "Reunión de equipo", notes: "Privado", startTime: day.addingTimeInterval(11 * 3_600),
                                 endTime: day.addingTimeInterval(12.5 * 3_600), location: "https://us06web.zoom.us/j/811?pwd=x.1",
                                 source: .apple, externalEventId: "calendario|1")
        let dentist = FocusEvent(title: "Dentista", startTime: day.addingTimeInterval(18 * 3_600), source: .apple, externalEventId: "calendario|2")
        var sent: [[String]] = []
        var reply = question("¿Cuál?")
        let subject = FocusDataStore(syncTransport: noNetwork, restoreAccount: false, schedulesNotifications: false, novaTransport: { request in
            sent.append(request.events.map(\.title))
            return reply
        })
        subject.settings.novaMemoryEnabled = false
        subject.syncCredentials = .init(accessToken: "synthetic-only", userId: UUID())
        NovaAIConsent.grant()
        subject.receiveSystemEventsForTesting([meeting, dentist])

        XCTAssertTrue(subject.asksAboutCalendarUse)
        await sendFixture(subject, "mueve la reunión de equipo a las 4:30")
        XCTAssertEqual(sent, [[]], "Sin permiso no sale ningún evento del iPhone")
        XCTAssertTrue(subject.updateSettings { $0.assistantUsesCalendar = false })
        XCTAssertFalse(subject.asksAboutCalendarUse, "Se pregunta una sola vez")
        await sendFixture(subject, "¿y ahora la ves?")
        XCTAssertEqual(sent.last, [])

        XCTAssertTrue(subject.updateSettings { $0.assistantUsesCalendar = true })
        reply = response([.editEvent(id: meeting.id.uuidString, updates: BackendEventUpdates(title: nil, timeString: "16:30",
                            endTimeString: nil, dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil))],
                         reply: "Listo.", requestID: UUID().uuidString)
        await sendFixture(subject, "mueve la reunión de equipo a las 16:30")
        XCTAssertEqual(sent.last, ["Reunión de equipo", "Dentista"])
        let own = try XCTUnwrap(subject.events.first)
        XCTAssertEqual(own.startTime, day.addingTimeInterval(16.5 * 3_600))
        XCTAssertEqual(own.endTime, day.addingTimeInterval(18 * 3_600), "Conserva cuánto dura")
        XCTAssertEqual(own.effectiveSource, .local)
        XCTAssertEqual(own.link?.title, "Unirse a Zoom")
        XCTAssertEqual(subject.systemEvents.map(\.title), ["Dentista"])
        XCTAssertEqual(subject.novaMessages.last?.content.contains("en el Calendario del iPhone sigue como estaba"), true)

        reply = response([], mode: .proposal, proposed: [.deleteEvent(id: dentist.id.uuidString)], reply: "¿La elimino?", requestID: UUID().uuidString)
        await sendFixture(subject, "borra el dentista")
        XCTAssertEqual(subject.systemEvents.count, 1, "Borrar siempre se confirma")
        subject.confirmNovaProposal()
        XCTAssertTrue(subject.systemEvents.isEmpty)
        XCTAssertEqual(subject.events.map(\.id), [own.id])
    }
}

/// «Borra a Ana de todo», y lo que la app tiene que poder leer para olvidar algo.
@MainActor
final class LeavesAllTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("LeavesAllTests-\(UUID().uuidString)", isDirectory: true)
        FocusLocalStore.useTestingDirectory(directory)
        NovaMemoryStore.shared.clearAll()
    }

    override func tearDown() async throws {
        NovaMemoryStore.shared.clearAll()
        NovaAIConsent.revoke()
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore() -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                            deleteEvent: { _, _ in }, deleteTask: { _, _ in }), restoreAccount: false, schedulesNotifications: false)
    }
    private func event(_ title: String, _ days: Int, subtitle: String? = nil) -> FocusEvent {
        let start = Calendar.current.startOfDay(for: NovaResponder.referenceNow).addingTimeInterval(Double(days) * 86_400 + 13 * 3600)
        return FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(3600), section: .personal, subtitle: subtitle)
    }

    func testWhoLeaves() {
        for text in ["borra a pía de todo", "Elimina a Pía de todos lados por favor", "borra todo lo de Pía", "bórrame todo lo que tenga que ver con Pía", "borra a Pía de todo, ya no es mi amiga", "saca a mi Pía de todas partes",
                     "elimina todo lo relacionado con Pía", "quiero borrar a pia por completo"] {
            XCTAssertEqual(LeavesAll(text)?.whom, ["pia"], text)
        }
        XCTAssertEqual(LeavesAll("borra a Pía y a Leo de todo")?.whom, ["pia", "leo"])
        XCTAssertEqual(LeavesAll("olvida todo lo que sabes de Pía")?.memoryOnly, true)
        XCTAssertEqual(LeavesAll("borra a Pía de todo")?.memoryOnly, false)
        for text in ["borra todo lo de mañana", "borra todo lo del lunes", "borra a ella de todo", "bórrala de todo", "borra a Pía", "borra todo", "quita las alarmas de todo", "olvida que Pía es mi amiga",
                     "borra a Pía de todo y agenda yoga a las 8", "borra a Pía de todo, y agéndame yoga mañana", "olvida todo lo que sabes de mí", "borra el almuerzo con Pía"] {
            XCTAssertNil(LeavesAll(text), text)
        }
        let pia = LeavesAll("borra a Pía de todo")
        XCTAssertEqual(["Cena con Pía y Ana", "Cena con Ana, Pía y Leo", "Juego con Leo, Pía e Inés", "Cena con Pía"].map { pia?.without($0) }, ["Cena con Ana", "Cena con Ana y Leo", "Juego con Leo e Inés", nil])
    }

    /// Lo que pidió: que salga de la agenda, de las tareas y de lo que Focus sabe. Se ve antes, y nada más se toca.
    func testSomeoneLeavesEverything() throws {
        let store = makeStore(), lunch = event("Almuerzo con Pía", 2), dinner = event("Cena con Ana y Pía", 3), dentist = event("Dentista", 2), before = event("Cine con Pía", -20), walk = event("Caminata", 4, subtitle: "Con Pía")
        for one in [lunch, dinner, dentist, before, walk] { XCTAssertTrue(store.addEvent(one)) }
        let gift = FocusTask(title: "Comprar regalo de Pía"), bread = FocusTask(title: "Comprar pan"), call = FocusTask(title: "Llamar a Leo y Pía")
        for one in [gift, bread, call] { XCTAssertTrue(store.addTask(one)) }
        _ = NovaMemoryStore.shared.upsert(NovaMemory(category: .personAlias, key: "gente_pia", value: "Pía es tu amiga"))
        _ = NovaMemoryStore.shared.upsert(NovaMemory(category: .preference, key: "rutina_yoga", value: "Haces yoga los lunes"))
        XCTAssertNotNil(store.saveBirthday(Birthday(name: "Pía", month: 1, day: 12, relation: "amiga")))
        XCTAssertTrue(store.savePhone("600 123 456", for: "Pía"))

        store.sendNovaMessage("borra a pía de todo")
        let proposal = try XCTUnwrap(store.novaPendingProposal, store.novaErrorMessage ?? "sin propuesta")
        XCTAssertEqual(Set(proposal.lines.map(\.title)), ["Almuerzo con Pía", "Cena con Ana", "Cine con Pía", "Caminata", "Comprar regalo de Pía", "Llamar a Leo", "Pía es tu amiga", "Cumpleaños de Pía"])
        XCTAssertEqual(store.events.count, 5, "Nada se borra sin confirmarlo")
        XCTAssertTrue(store.novaMessages.last?.content.contains("su teléfono") == true, store.novaMessages.last?.content ?? "")

        store.confirmNovaProposal()
        XCTAssertNil(store.novaErrorMessage)
        XCTAssertEqual(Set(store.events.map(\.title)), ["Cena con Ana", "Dentista"])
        XCTAssertEqual(Set(store.tasks.map(\.title)), ["Comprar pan", "Llamar a Leo"])
        XCTAssertEqual(NovaMemoryStore.shared.activeMemories.filter { !$0.isOnlyAName }.map(\.value), ["Haces yoga los lunes"])
        XCTAssertFalse(NovaMemoryStore.shared.activeMemories.contains { $0.value.contains("Pía") }, "Tampoco queda el nombre que leyó en un título")
        XCTAssertTrue(store.birthdayBook.people.isEmpty)
        XCTAssertNil(store.number(for: "Pía"))
    }

    func testByWhatSheIsToYou() throws {
        let store = makeStore()
        XCTAssertTrue(store.addEvent(event("Buscar a Tomás", 1)))
        _ = NovaMemoryStore.shared.upsert(NovaMemory(category: .personAlias, key: "gente_tomas", value: "Tomás es tu hermano"))
        store.sendNovaMessage("borra a mi hermano de todo")
        XCTAssertEqual(Set(try XCTUnwrap(store.novaPendingProposal).lines.map(\.title)), ["Buscar a Tomás", "Tomás es tu hermano"])
        store.cancelNovaProposal()
        // De quien no hay nada, se dice. «El trabajo» no es alguien: eso lo entiende el asistente.
        store.sendNovaMessage("borra a Nico de todo")
        XCTAssertNil(store.novaPendingProposal)
        XCTAssertTrue(store.novaMessages.last?.content.hasPrefix("No encontré nada con ese nombre") == true, store.novaMessages.last?.content ?? "")
        XCTAssertNil(store.takeLeaving("borra todo lo del trabajo"))
    }

}
