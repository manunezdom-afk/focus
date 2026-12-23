import XCTest
import SwiftUI
@testable import Focus

final class HilantePresentationTests: XCTestCase {
    func testReportMailIncludesReplyAndGoesToSupport() throws {
        let url = HilanteReport.mailURL(for: "Respuesta con **formato** & símbolos")
        XCTAssertEqual(url.scheme, "mailto")
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.path, HilanteReport.supportEmail)
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(items["subject"], "Reporte de respuesta de Focus")
        XCTAssertTrue(items["body"]?.contains("Respuesta con **formato** & símbolos") == true)
        // Respuestas largas no producen URLs que Mail rechace.
        let long = HilanteReport.mailURL(for: String(repeating: "a", count: 10_000))
        XCTAssertLessThan(long.absoluteString.count, 3_000)
    }

    @MainActor private final class Field: ObservableObject {
        @Published var text = ""
        @Published var focused = false
        @Published var height: CGFloat = 44
        @Published var placeholder = "Escribe"
    }
    private struct FieldHost: View {
        @ObservedObject var field: Field
        var body: some View {
            HilanteTextInput(text: field.text, focused: field.focused,
                             onTextChange: { field.text = $0 }, onFocusChange: { field.focused = $0 },
                             height: $field.height, placeholder: field.placeholder, identifier: "field.test")
                .frame(height: field.height)
        }
    }
    /// El teclado de iOS corrige la última palabra justo cuando se cierra.
    @MainActor private final class CorrectsWhenClosing: NSObject, UITextViewDelegate {
        let coordinator: HilanteTextInput.Coordinator
        init(_ coordinator: HilanteTextInput.Coordinator) { self.coordinator = coordinator }
        func textViewDidBeginEditing(_ textView: UITextView) { coordinator.textViewDidBeginEditing(textView) }
        func textViewDidChange(_ textView: UITextView) { coordinator.textViewDidChange(textView) }
        func textViewDidEndEditing(_ textView: UITextView) {
            textView.text = "mañana fútbol"
            coordinator.textViewDidChange(textView)
            coordinator.textViewDidEndEditing(textView)
        }
    }

    /// Enviar vacía el campo y esconde el teclado en el mismo paso. Esconderlo mientras
    /// SwiftUI dibujaba la pantalla dejaba la app congelada en iOS 26.
    @MainActor func testDrawingNeverMovesTheKeyboardAndASentTextDoesNotComeBack() async throws {
        let field = Field()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: FieldHost(field: field))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func find(_ view: UIView) -> HilanteTextInput.ComposerTextView? {
            view as? HilanteTextInput.ComposerTextView ?? view.subviews.lazy.compactMap(find).first
        }
        func wait(_ what: String, _ ready: () -> Bool) async {
            for _ in 0..<100 where !ready() { try? await Task.sleep(for: .milliseconds(50)) }
            XCTAssertTrue(ready(), what)
        }
        await wait("Aparece el campo") { find(host.view) != nil }
        let input = try XCTUnwrap(find(host.view))
        let keyboard = CorrectsWhenClosing(try XCTUnwrap(input.delegate as? HilanteTextInput.Coordinator))
        input.delegate = keyboard

        field.focused = true
        await wait("Se puede escribir") { input.isFirstResponder }
        input.insertText("mañana futbol")
        await wait("Llega lo escrito") { field.text == "mañana futbol" }

        field.text = ""; field.focused = false; field.placeholder = "Enviado"
        host.view.setNeedsLayout(); host.view.layoutIfNeeded()
        XCTAssertEqual(input.placeholderLabel.text, "Enviado", "Ya se dibujó")
        XCTAssertTrue(input.isFirstResponder, "Dibujar no toca el teclado")
        await wait("Después se esconde") { !input.isFirstResponder }
        await wait("Y el campo queda vacío") { input.text.isEmpty }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(field.text, "", "La corrección tardía no devuelve lo enviado")
        XCTAssertEqual(input.text, "")

        // Sin enviar, esa corrección sí es lo que la persona quería escribir.
        field.focused = true
        await wait("Se puede volver a escribir") { input.isFirstResponder }
        input.insertText("mañana futbol")
        await wait("Llega lo escrito otra vez") { field.text == "mañana futbol" }
        field.focused = false
        await wait("Queda corregido") { field.text == "mañana fútbol" && input.text == "mañana fútbol" }
    }

    func testReplyLifetimeAndConfirmedReceipt() {
        let now = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        var reply = NovaMessage(role: .nova, content: "**Paso siguiente**", timestamp: now)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now), .fresh)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now.addingTimeInterval(90)), .compact)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now.addingTimeInterval(600)), .hidden)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now, contextChanged: true), .hidden)
        reply.actionLabels = ["Tarea guardada"]
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now.addingTimeInterval(89)), .fresh)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: now.addingTimeInterval(90)), .hidden)
    }

    func testMidnightAndFutureTimestampDoNotResurfaceOldAdvice() {
        let midnight = Calendar.current.startOfDay(for: Date())
        let reply = NovaMessage(role: .nova, content: "Hoy", timestamp: midnight.addingTimeInterval(-30))
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: midnight), .hidden)
        XCTAssertEqual(HomeReplyPhase.resolve(reply, now: reply.timestamp.addingTimeInterval(-1)), .hidden)
        XCTAssertEqual(reply.content, "Hoy") // Presentation does not rewrite history.
    }

    func testMarkdownHierarchyListsAndEmphasis() {
        let blocks = HilanteText.blocks("## Plan\n\n**Empieza aquí**\n- Uno\n2. Dos\nSalto\nfinal")
        XCTAssertEqual(blocks.count, 6)
        XCTAssertTrue(blocks[0].heading)
        XCTAssertEqual(blocks[2].marker, "•")
        XCTAssertEqual(blocks[3].marker, "2.")
        let attributed = HilanteText.inline(blocks[1].text)
        XCTAssertEqual(String(attributed.characters), "Empieza aquí")
        XCTAssertTrue(attributed.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
    }

    func testListeningBreathAudioAndProcessingHaveDistinctGeometry() {
        let quiet = HilanteMarkMotion(phase: .listening, energy: 0, quiet: true, time: 1, animated: true)
        let speech = HilanteMarkMotion(phase: .listening, energy: 0.8, quiet: false, time: 1, animated: true)
        let processing = HilanteMarkMotion(phase: .processing, energy: 0.8, quiet: false, time: 1, animated: true)
        XCTAssertEqual(quiet.energy, 0)
        XCTAssertGreaterThan(speech.expansion, quiet.expansion)
        XCTAssertEqual(speech.weave, 0)
        XCTAssertNotEqual(processing.weave, 0)
        XCTAssertEqual(processing.energy, 0, "Processing never claims microphone energy")
        let stillA = HilanteMarkMotion(phase: .listening, energy: 0.8, quiet: false, time: 1, animated: false)
        let stillB = HilanteMarkMotion(phase: .listening, energy: 0.8, quiet: false, time: 4, animated: false)
        XCTAssertEqual(stillA.expansion, stillB.expansion)
        XCTAssertEqual(stillA.energy, 0)
        XCTAssertEqual(stillA.weave, 0)
    }

    func testVoicePresenceFollowsMeasuredLevelAndNeverInventsIt() {
        let clock = HilanteVoiceClock()
        var time: TimeInterval = 100
        func run(_ seconds: Double, mode: HilanteVoicePresence.Mode, level: Double, quiet: Bool = false) -> HilanteVoiceFrame {
            var frame = HilanteVoiceFrame.still
            for _ in 0..<Int(seconds * 60) {
                time += 1.0 / 60
                frame = clock.advance(to: time, mode: mode, level: level, quiet: quiet)
            }
            return frame
        }

        let silence = run(3, mode: .listening, level: 0)
        XCTAssertEqual(silence.energy, 0, "El silencio no crea energía")
        XCTAssertTrue(silence.rippleLevels.allSatisfy { $0 == 0 }, "El silencio no emite anillos")
        XCTAssertGreaterThan(silence.flow, 0, "En silencio la marca sigue viva")

        let speech = run(3, mode: .listening, level: 0.8)
        XCTAssertEqual(speech.energy, 0.8, accuracy: 0.02)
        XCTAssertGreaterThan(speech.trail, 0.5)
        XCTAssertTrue(speech.rippleLevels.contains { $0 > 0.5 }, "La voz emite anillos con su nivel")

        let processing = run(3, mode: .processing, level: 0.8)
        XCTAssertEqual(processing.energy, 0, accuracy: 0.001, "Al preparar el texto no se muestra energía de micrófono")
        XCTAssertGreaterThan(processing.spin, speech.spin)
        XCTAssertTrue(processing.rippleLevels.allSatisfy { $0 < 0.01 })
    }

    func testVoicePresenceSurvivesInvalidLevelsAndLongPauses() {
        let clock = HilanteVoiceClock()
        _ = clock.advance(to: 10, mode: .listening, level: .nan, quiet: false)
        let invalid = clock.advance(to: 10.016, mode: .listening, level: .infinity, quiet: false)
        XCTAssertEqual(invalid.energy, 0)
        let before = clock.advance(to: 10.032, mode: .listening, level: 0.5, quiet: false)
        // Volver del fondo tras un minuto no debe saltar la animación.
        let after = clock.advance(to: 70, mode: .listening, level: 0.5, quiet: false)
        XCTAssertLessThan(after.flow - before.flow, 0.5)
        XCTAssertLessThanOrEqual(after.energy, 0.5)
    }

    func testVoiceContourKeepsTheOrbitalShape() {
        // Un pétalo es más alto que ancho y simétrico; sin voz no se deforma.
        let tip = HilanteVoiceRenderer.contourRadius(theta: .pi / 2, halfWidth: 0.44, halfHeight: 0.72, exponent: 1.6)
        let flank = HilanteVoiceRenderer.contourRadius(theta: 0, halfWidth: 0.44, halfHeight: 0.72, exponent: 1.6)
        let oppositeTip = HilanteVoiceRenderer.contourRadius(theta: 3 * .pi / 2, halfWidth: 0.44, halfHeight: 0.72, exponent: 1.6)
        XCTAssertEqual(tip, 0.72, accuracy: 0.0001)
        XCTAssertEqual(flank, 0.44, accuracy: 0.0001)
        XCTAssertEqual(tip, oppositeTip, accuracy: 0.0001)
    }
}


@MainActor
final class ScheduledCommitmentTests: XCTestCase {
    private var directory: URL!
    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Commitment-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        NovaResponder.testReferenceDate = Calendar.current.startOfDay(for: Date()).addingTimeInterval(10 * 3600)
    }
    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.testRejectSynchronousWrite = nil
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }
    private func store() -> FocusDataStore {
        FocusDataStore(restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            XCTFail("This persistence fixture must not perform network calls")
            throw URLError(.notConnectedToInternet)
        })
    }
    func testValidatedCommitmentsPersistAndKeepActionTitles() throws {
        let cases = [("tengo que salir a las 3:20", "Salir", 15, 20, 0),
                     ("a las 5 tengo que irme", "Salir", 17, 0, 0),
                     ("mañana tengo que estar en la U a las 10", "Estar en la U", 10, 0, 1),
                     ("a las 7 paso a buscar a Juan", "Pasar a buscar a Juan", 19, 0, 0)]
        let subject = store()
        var responses: [NovaService.Result] = []
        for (message, title, hour, minute, dayOffset) in cases {
            XCTAssertEqual(NovaLocalRoutingPolicy.decide(message).reason, "openai_required")
            let day = Calendar.current.date(byAdding: .day, value: dayOffset, to: NovaResponder.referenceNow)!
            let action = BackendAction.addEvent(BackendEventCreate(title: title, timeString: String(format: "%02d:%02d", hour, minute),
                endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: day), section: nil, icon: "event",
                reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
            let result = NovaService.Result(reply: "Preparado.", actions: [action], smartActionsBlocked: false, smartActionsMessage: nil,
                confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
            responses.append(result)
            subject.receiveNovaResult(result, userText: message)
            let event = try XCTUnwrap(subject.events.first { $0.title == title && Calendar.current.component(.hour, from: $0.startTime) == hour })
            XCTAssertEqual(event.title, title)
            XCTAssertEqual(Calendar.current.component(.hour, from: event.startTime), hour)
            XCTAssertEqual(Calendar.current.component(.minute, from: event.startTime), minute)
            let expected = Calendar.current.date(byAdding: .day, value: dayOffset, to: NovaResponder.referenceNow)!
            XCTAssertTrue(Calendar.current.isDate(event.startTime, inSameDayAs: expected))
            XCTAssertTrue(subject.novaMessages.last?.content.contains(title) == true)
            XCTAssertTrue(subject.novaMessages.last?.actionLabels.contains(FocusDataStore.savedEventLabel(event)) == true)
            XCTAssertTrue(FocusDataStore.savedEventLabel(event).contains(String(format: "%02d:%02d", hour, minute)))
            XCTAssertFalse(FocusDataStore.savedEventLabel(event).contains("Aviso"))
            XCTAssertNil(subject.novaErrorMessage)
        }
        FocusLocalStore.flush()
        let reloaded = store()
        XCTAssertEqual(reloaded.events.count, 4)
        XCTAssertEqual(Set(reloaded.events.map(\.title)), Set(cases.map { $0.1 }))
        subject.receiveNovaResult(responses[0], userText: cases[0].0)
        XCTAssertEqual(subject.events.count, 4)
    }
    func testQuestionsHypothesesAndReferencesDoNotAuthorizeMutation() {
        let subject = store()
        for message in ["¿tengo que salir a las 3:20?", "si tengo que salir a las 3:20 te aviso",
                        "quizás a las 5 tengo que irme", "mañana podría estar en la U a las 10",
                        "a las 7 paso a buscar a Juan o a Pedro", "tengo que ir ahí a las 5",
                        "no tengo que salir a las 3:20"] {
            XCTAssertFalse(NovaLocalRoutingPolicy.decide(message).permitsLocalMutation, message)
            subject.sendNovaMessage(message)
            XCTAssertTrue(subject.events.isEmpty, message)
            XCTAssertTrue(subject.tasks.isEmpty, message)
        }
    }
    func testCommitmentDoesNotClaimSuccessWhenPersistenceFails() {
        let subject = store()
        FocusLocalStore.testRejectSynchronousWrite = { $0 == .syncSnapshot }
        simulatedCapture(subject, title: "Salir", hour: 15)
        XCTAssertTrue(subject.events.isEmpty)
        XCTAssertFalse(subject.novaMessages.last?.content.contains("Te dejé") == true)
    }
}

@MainActor
private func simulatedCapture(_ subject: FocusDataStore, title: String, hour: Int) {
    let action = BackendAction.addEvent(BackendEventCreate(title: title, timeString: String(format: "%02d:00", hour),
        endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: NovaResponder.referenceNow), section: nil,
        icon: "event", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil))
    let result = NovaService.Result(reply: "Preparado.", actions: [action], smartActionsBlocked: false, smartActionsMessage: nil,
        confidence: 1, shouldAskUser: false, mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
    subject.receiveNovaResult(result, userText: "\(title) hoy a las \(hour):00")
}

@MainActor
final class HomeReplyPersistenceTests: XCTestCase {
    private var directory: URL!
    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("HomeReply-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        NovaResponder.testReferenceDate = Calendar.current.startOfDay(for: Date()).addingTimeInterval(10 * 3600)
    }
    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.testRejectSynchronousWrite = nil
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }
    private func store() -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] },
            upsertEvent: { _, _ in }, upsertTask: { _, _ in }, deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
            restoreAccount: false, schedulesNotifications: false, novaTransport: { _ in
            XCTFail("Home presentation must never call AI")
            throw URLError(.notConnectedToInternet)
        })
    }
    func testDismissalKeepsEventTasksHistoryAndOutboxAcrossRelaunch() throws {
        let subject = store()
        _ = subject.addTask(FocusTask(title: "Tarea que se conserva"))
        simulatedCapture(subject, title: "Salir", hour: 17)
        let reply = try XCTUnwrap(subject.homeReply)
        let events = subject.events, tasks = subject.tasks, history = subject.novaMessages
        let outbox = subject.pendingSyncCount
        XCTAssertTrue(subject.dismissHomeReply(reply.id))
        XCTAssertNil(subject.homeReply)
        subject.refreshHomeReply()
        XCTAssertNil(subject.homeReply)
        let restored = store()
        XCTAssertNil(restored.homeReply)
        XCTAssertEqual(restored.homeReplyState?.hiddenReason, .dismissed)
        XCTAssertEqual(restored.events.map(\.id), events.map(\.id))
        XCTAssertEqual(restored.tasks.map(\.id), tasks.map(\.id))
        XCTAssertEqual(restored.novaMessages.map(\.id), history.map(\.id))
        XCTAssertEqual(restored.pendingSyncCount, outbox)
        XCTAssertEqual(Calendar.current.component(.hour, from: try XCTUnwrap(restored.events.first).startTime), 17)
        simulatedCapture(restored, title: "Buscar a Juan", hour: 19)
        XCTAssertNotNil(restored.homeReply)
        XCTAssertNotEqual(restored.homeReply?.id, reply.id)
        XCTAssertFalse(restored.dismissHomeReply(reply.id))
        XCTAssertNotNil(restored.homeReply)
    }
    func testNewReplySurvivesReconstructionAndSemanticNoOpSync() throws {
        let subject = store()
        simulatedCapture(subject, title: "Salir", hour: 17)
        let id = try XCTUnwrap(subject.homeReply?.id)
        subject.events[0].lastSyncedAt = Date()
        XCTAssertEqual(subject.homeReply?.id, id)
        XCTAssertEqual(store().homeReply?.id, id)
    }
    func testContextInvalidationCannotResurrectEvenWhenContextIsRestored() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Tu día")
        let original = subject.tasks
        subject.tasks.append(FocusTask(title: "Cambio real"))
        XCTAssertNil(subject.homeReply)
        subject.tasks = original
        XCTAssertNil(subject.homeReply)
        XCTAssertEqual(store().homeReplyState?.hiddenReason, .contextChanged)
    }
    func testExpiryIsTerminalEvenIfClockMovesBackAndHistoryRemains() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Tu día")
        let reply = try XCTUnwrap(subject.homeReply)
        subject.refreshHomeReply(now: reply.timestamp.addingTimeInterval(91))
        XCTAssertEqual(subject.homeReplyPhase, .compact)
        subject.refreshHomeReply(now: reply.timestamp.addingTimeInterval(601))
        XCTAssertNil(subject.homeReply)
        subject.refreshHomeReply(now: reply.timestamp.addingTimeInterval(30))
        XCTAssertNil(subject.homeReply)
        XCTAssertNil(store().homeReply)
        XCTAssertEqual(subject.novaMessages.last?.id, reply.id)
    }
    func testFailedDismissalDoesNotPretendItWasSaved() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Tu día")
        let id = try XCTUnwrap(subject.homeReply?.id)
        FocusLocalStore.testRejectSynchronousWrite = { $0 == .homeReply }
        XCTAssertFalse(subject.dismissHomeReply(id))
        XCTAssertEqual(subject.homeReply?.id, id)
    }
    func testHistoryRemovalAndAccountSwitchCannotPublishOldReplies() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Tu día")
        let id = try XCTUnwrap(subject.homeReply?.id)
        subject.novaMessages.append(NovaMessage(role: .user, content: "Otro mensaje"))
        subject.novaMessages.removeLast()
        XCTAssertNil(subject.homeReply)
        XCTAssertEqual(subject.homeReplyState?.messageID, id)
        subject.applyAuthChange(accessToken: "synthetic", userId: UUID())
        XCTAssertNil(subject.homeReply)
        XCTAssertNil(subject.homeReplyState)
        subject.applyAuthChange(accessToken: nil, userId: nil)
        XCTAssertNil(subject.homeReply)
        XCTAssertEqual(subject.homeReplyState?.messageID, id)
    }
    func testLegacyHistoryIsNeverPromotedOnLaunch() {
        FocusLocalStore.saveSync([NovaMessage(role: .nova, content: "Antigua")], forKey: .novaMessages)
        let subject = store()
        XCTAssertEqual(subject.novaMessages.count, 1)
        XCTAssertNil(subject.homeReply)
    }

    func testReadingKeepsReplyUntilLeavingAndCannotUndoDismissal() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Hola", assistantReply: "Texto para leer")
        let reply = try XCTUnwrap(subject.homeReply)
        subject.setHomeReplyReading(reply.id, reading: true)
        subject.refreshHomeReply(now: reply.timestamp.addingTimeInterval(601))
        XCTAssertEqual(subject.homeReply?.id, reply.id)
        XCTAssertTrue(subject.dismissHomeReply(reply.id))
        subject.setHomeReplyReading(reply.id, reading: false)
        subject.setHomeReplyReading(reply.id, reading: true)
        XCTAssertNil(subject.homeReply)
        XCTAssertNil(store().homeReply)
    }

    func testReadingHoldDoesNotCrossResponseOrAccountIdentity() throws {
        let subject = store()
        subject.recordInlineNovaTurn(userText: "Uno", assistantReply: "Primero")
        let first = try XCTUnwrap(subject.homeReply)
        subject.setHomeReplyReading(first.id, reading: true)
        subject.recordInlineNovaTurn(userText: "Dos", assistantReply: "Segundo")
        let second = try XCTUnwrap(subject.homeReply)
        subject.setHomeReplyReading(first.id, reading: false)
        subject.refreshHomeReply(now: second.timestamp.addingTimeInterval(601))
        XCTAssertNil(subject.homeReply)
        subject.applyAuthChange(accessToken: "synthetic", userId: UUID())
        subject.setHomeReplyReading(first.id, reading: true)
        XCTAssertNil(subject.homeReply)
    }

    func testCancellingVisibleProcessingReturnsDraftWithoutCreatingActions() {
        let subject = store()
        subject.novaMessages = [NovaMessage(role: .user, content: "Borrador QA")]
        subject.isNovaTyping = true
        subject.cancelNovaRequest(preservingProposal: true, preservingInput: true)
        XCTAssertEqual(subject.novaLastFailedInput, "Borrador QA")
        XCTAssertFalse(subject.isNovaTyping)
        XCTAssertTrue(subject.events.isEmpty)
        XCTAssertTrue(subject.tasks.isEmpty)
        subject.cancelNovaRequest()
        XCTAssertNil(subject.novaLastFailedInput)
    }

    func testCompletedTaskUsesExecutorReceiptWithoutTrustingModelText() throws {
        let subject = store()
        let task = FocusTask(title: "QA lectura")
        XCTAssertTrue(subject.addTask(task))
        let result = NovaService.Result(reply: "Texto del modelo que no es un comprobante", actions: [.completeTask(id: task.id.uuidString, done: true)],
            smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
            mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
        subject.receiveNovaResult(result, userText: "Completa la tarea QA lectura")
        XCTAssertTrue(subject.tasks.first?.done == true)
        let reply = try XCTUnwrap(subject.homeReply)
        XCTAssertFalse(reply.actionLabels.isEmpty)
        XCTAssertFalse(reply.actionLabels.contains(result.reply))
    }

    func testMixedCompletionAndDuplicateDoesNotPromoteDuplicateAsSaved() throws {
        let subject = store()
        let task = FocusTask(title: "QA lectura")
        let existing = FocusTask(title: "QA pan")
        XCTAssertTrue(subject.addTask(task))
        XCTAssertTrue(subject.addTask(existing))
        let duplicate = BackendTaskCreate(label: existing.title, priority: nil, category: nil,
                                         linkedEventId: nil, parentTaskId: nil)
        let result = NovaService.Result(reply: "Todo guardado", actions: [
            .completeTask(id: task.id.uuidString, done: true), .addTask(duplicate)
        ], smartActionsBlocked: false, smartActionsMessage: nil, confidence: 1, shouldAskUser: false,
           mode: .chatWithAction, proposedActions: [], requestId: UUID().uuidString)
        subject.receiveNovaResult(result, userText: "Completa QA lectura y agrega QA pan")
        XCTAssertTrue(subject.tasks.first(where: { $0.id == task.id })?.done == true)
        XCTAssertEqual(subject.tasks.filter { $0.title == existing.title }.count, 1)
        let reply = try XCTUnwrap(subject.homeReply)
        XCTAssertEqual(reply.actionLabels, ["Completé «QA lectura»."])
        XCTAssertEqual(reply.receiptNotes, "Ya tenías «QA pan» en tus pendientes.")
    }
}
