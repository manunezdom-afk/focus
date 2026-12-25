import XCTest
@testable import Focus

/// Escuchar el día: qué se cuenta con lo que hay en la agenda, cómo avanza, qué voz habla y cuándo empieza sola.
@MainActor
final class DayVoiceTests: XCTestCase {
    private var directory: URL!
    private var defaults: UserDefaults!
    private let suite = "DayVoiceTests"
    private let calendar = Calendar.current

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Voice-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        NovaResponder.testReferenceDate = at(10)
        SilentSpeaker.pace = 0.001
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        SilentSpeaker.pace = 0.09
        defaults.removePersistentDomain(forName: suite)
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    /// Hoy a esa hora, o dentro de `days` días.
    private func at(_ hour: Double, _ days: Int = 0) -> Date {
        (calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: Date())) ?? Date()).addingTimeInterval(hour * 3600)
    }

    private func makeStore() -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                            deleteEvent: { _, _ in }, deleteTask: { _, _ in }), restoreAccount: false, schedulesNotifications: false)
    }

    private func waitUntil(_ condition: @escaping () -> Bool, line: UInt = #line) async {
        for _ in 0..<400 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(condition(), line: line)
    }

    // MARK: Qué se cuenta

    func testItTellsTheAgendaAndTheProposalToDecide() throws {
        let store = makeStore()
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Dentista", startTime: at(16), endTime: at(17), section: .personal)))
        XCTAssertTrue(store.addTask(FocusTask(title: "Pagar la luz", priority: .alta, dueDate: at(0, -1))))
        let told = store.dayBriefing()
        XCTAssertTrue(told.briefing.text.contains("Partes a las cuatro de la tarde con dentista."), told.briefing.text)
        XCTAssertTrue(told.briefing.text.hasSuffix("te conviene pasarla a hoy."), told.briefing.text)
        let proposal = try XCTUnwrap(told.proposal)
        XCTAssertTrue(store.decide(proposal.initiative, accepting: true))
        XCTAssertTrue(calendar.isDate(try XCTUnwrap(store.tasks.first?.dueDate), inSameDayAs: at(0)))
        XCTAssertNotEqual(store.dayBriefing().proposal?.initiative.id, proposal.initiative.id, "Ya se decidió: al escucharlo otra vez no la repite")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertTrue(calendar.isDate(try XCTUnwrap(store.tasks.first?.dueDate), inSameDayAs: at(0, -1)))
    }

    /// Con el día libre cuenta la misma idea que se ve en Hoy.
    func testAFreeDayEndsWithAnIdea() throws {
        let store = makeStore()
        XCTAssertTrue(store.addTask(FocusTask(title: "Ordenar las fotos", category: .algunDia)))
        let told = store.dayBriefing()
        XCTAssertTrue(told.briefing.text.hasSuffix("Podrías ordenar las fotos de diez y cuarto a once y cuarto de la mañana: ese rato lo tienes libre."), told.briefing.text)
        XCTAssertEqual(told.proposal?.initiative.id, store.quietDayProposals().first?.id)
    }

    func testTwoThingsAtOnceComeBeforeAnyProposal() {
        let store = makeStore()
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Dentista", startTime: at(16), endTime: at(17), section: .personal)))
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Reunión", startTime: at(16.5), endTime: at(17.5), section: .reunion)))
        XCTAssertTrue(store.addTask(FocusTask(title: "Pagar la luz", priority: .alta, dueDate: at(0, -1))))
        let told = store.dayBriefing()
        XCTAssertTrue(told.briefing.text.contains("dentista y reunión se cruzan"), told.briefing.text)
        XCTAssertNil(told.proposal)
    }

    // MARK: Cómo avanza

    func testItGoesLineByLineAndCanBePaused() async {
        let voice = DayVoice(speaker: SilentSpeaker())
        XCTAssertEqual(voice.state, .idle)
        SilentSpeaker.pace = 0.02
        voice.play(["Buenos días, Ana.", "Hoy tienes tres cosas.", "Desde las seis quedas libre."])
        XCTAssertEqual(voice.state, .speaking)
        await waitUntil { voice.line == 1 && voice.spoken > 0 }
        voice.pause()
        XCTAssertEqual(voice.state, .paused)
        try? await Task.sleep(for: .milliseconds(60))
        let stopped = (voice.line, voice.spoken)
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(voice.line, stopped.0)
        XCTAssertEqual(voice.spoken, stopped.1, "En pausa no avanza")
        voice.resume()
        await waitUntil { voice.state == .finished }
        XCTAssertEqual(voice.line, 2)
        XCTAssertEqual(voice.spoken, "Desde las seis quedas libre.".count)
    }

    func testAnotherLineOrClosingLeavesTheOldOneBehind() async {
        let voice = DayVoice(speaker: SilentSpeaker())
        SilentSpeaker.pace = 0.02
        let lines = ["Uno dos tres cuatro cinco seis siete.", "Segunda.", "Tercera."]
        voice.play(lines)
        await waitUntil { voice.spoken > 0 }
        voice.play(lines, from: 2)
        XCTAssertEqual(voice.line, 2)
        await waitUntil { voice.state == .finished }
        XCTAssertEqual(voice.line, 2, "La lectura anterior ya no mueve nada")
        voice.play(lines)
        voice.stop()
        try? await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(voice.state, .idle)
        XCTAssertEqual(voice.spoken, 0)
        voice.play([])
        XCTAssertEqual(voice.state, .idle, "Sin nada que decir no se queda hablando")
    }

    /// La voz de verdad, sin volumen: que empiece, avance, se detenga, siga y termine.
    func testTheRealVoiceGoesThroughTheLinesInSilence() async throws {
        try XCTSkipIf(SpanishVoice.installed().isEmpty, "Este iPhone no tiene voces en español")
        let voice = DayVoice(speaker: PhoneSpeaker(volume: 0))
        let lines = ["Buenos días.", "Hoy tienes dos cosas."]
        voice.play(lines)
        for _ in 0..<800 where voice.spoken == 0 { try? await Task.sleep(for: .milliseconds(10)) }
        try XCTSkipIf(voice.spoken == 0, "Aquí el sistema no llega a hablar")
        voice.pause()
        try? await Task.sleep(for: .milliseconds(700))
        let stopped = (voice.line, voice.spoken)
        try? await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(voice.line, stopped.0)
        XCTAssertEqual(voice.spoken, stopped.1, "En pausa no avanza")
        voice.resume()
        for _ in 0..<1200 where voice.state != .finished { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(voice.state, .finished)
        XCTAssertEqual(voice.line, 1)
        voice.play(lines)
        voice.pause()
        try? await Task.sleep(for: .milliseconds(900))
        XCTAssertEqual(voice.spoken, 0, "En pausa antes de empezar, espera")
        // En pausa, tocar otra línea la cuenta desde ahí.
        voice.play(lines, from: 1)
        for _ in 0..<800 where voice.spoken == 0 { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertGreaterThan(voice.spoken, 0)
        XCTAssertEqual(voice.line, 1)
        voice.stop()
    }

    // MARK: Con qué voz

    func testTheMostNaturalVoiceNearby() {
        func voice(_ name: String, _ language: String, _ quality: Int = 1, id: String? = nil) -> SpanishVoice { SpanishVoice(id: id ?? "\(language).\(name)", name: name, language: language, quality: quality) }
        let paulina = voice("Paulina", "es-MX"), better = voice("Paulina (mejorada)", "es-MX", 2), monica = voice("Mónica", "es-ES", 2), francisca = voice("Francisca", "es-CL")
        let robot = voice("Eddy", "es-MX", id: "com.apple.eloquence.es-MX.Eddy"), english = voice("Samantha", "en-US", 3)
        let all = [robot, english, paulina, monica, francisca, better]
        XCTAssertEqual(SpanishVoice.ranked(all, region: "CL").map(\.name), ["Paulina (mejorada)", "Francisca", "Paulina", "Mónica"])
        XCTAssertEqual(SpanishVoice.best(all, chosen: nil, region: "ES")?.name, "Mónica")
        XCTAssertEqual(SpanishVoice.best(all, chosen: francisca.id, region: "ES")?.name, "Francisca", "Manda la que eligió")
        XCTAssertEqual(SpanishVoice.best(all, chosen: "ya.no.esta", region: "CL")?.name, "Paulina (mejorada)", "Si la borró del iPhone, la mejor que queda")
        XCTAssertEqual(better.label, "Paulina (mejorada) · México")
        XCTAssertEqual(francisca.label, "Francisca · Chile")
    }

    // MARK: Al despertar

    func testItStartsOnlyForWhoAskedAndOnlyOnce() {
        let store = makeStore()
        func add(_ title: String, _ start: Date, alarm: Bool = true) {
            XCTAssertTrue(store.addEvent(FocusEvent(title: title, startTime: start, section: .personal, isReminder: true, reminderOffsets: [0], alarm: alarm)))
        }
        add("Despertar", at(9.75))
        XCTAssertFalse(store.shouldTellMorning(defaults: defaults), "Nadie lo recibe sin pedirlo")
        store.updateSettings { $0.tellsMorning = true }
        XCTAssertTrue(store.shouldTellMorning(defaults: defaults))
        XCTAssertFalse(store.shouldTellMorning(now: at(9.5), defaults: defaults), "Todavía no suena")
        XCTAssertFalse(store.shouldTellMorning(now: at(10.9), defaults: defaults), "Ya pasó más de una hora")
        store.markMorningTold(defaults: defaults)
        XCTAssertFalse(store.shouldTellMorning(defaults: defaults))
        XCTAssertFalse(store.shouldTellMorning(now: at(9.8, 1), defaults: defaults), "Mañana no tiene despertador")
        add("Despertar", at(7, 1))
        XCTAssertTrue(store.shouldTellMorning(now: at(7.2, 1), defaults: defaults))
    }

    func testAnotherAlarmDoesNotStartIt() {
        let store = makeStore()
        store.updateSettings { $0.tellsMorning = true }
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Tomar la pastilla", startTime: at(9.9), section: .personal, isReminder: true, reminderOffsets: [0], alarm: true)))
        XCTAssertFalse(store.shouldTellMorning(defaults: defaults))
    }

    func testTheMorningSummaryOffersToListen() throws {
        let summary = FocusAlerts.categories().first { $0.identifier == FocusAlerts.summaryCategory }
        let listen = try XCTUnwrap(summary?.actions.first)
        XCTAssertEqual(listen.title, "Escuchar mi día")
        XCTAssertTrue(listen.options.contains(.foreground), "Focus tiene que abrirse para contarlo")
    }
}
