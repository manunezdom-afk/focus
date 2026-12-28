import XCTest
@testable import Focus

/// Lo que estrena la build 74: el tono, el ritmo, las fotos, los pedidos desde Siri y las
/// respuestas que se escriben solas.
@MainActor
final class AssistantUpgradeTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        value.locale = Locale(identifier: "es_ES")
        return value
    }

    /// Marzo de 2026: el 10 es martes.
    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    // MARK: Tono y ritmo

    func testAToneThisVersionDoesNotKnowKeepsTheOtherSettings() throws {
        var settings = AppSettings.defaults
        settings.novaPersonality = .exigente
        settings.novaMemoryEnabled = false
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: data).novaPersonality, .exigente)
        let future = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"exigente\"", with: "\"poeta\"")
        let read = try JSONDecoder().decode(AppSettings.self, from: Data(future.utf8))
        XCTAssertEqual(read.novaPersonality, .focus)
        XCTAssertFalse(read.novaMemoryEnabled)
    }

    func testEveryToneIsExplainedWithItsOwnExample() {
        XCTAssertEqual(Set(NovaPersonality.allCases.map(\.example)).count, NovaPersonality.allCases.count)
        XCTAssertEqual(Set(NovaPersonality.allCases.map(\.displayName)).count, 4)
        XCTAssertFalse(NovaPersonality.allCases.contains { $0.displayName.isEmpty || $0.description.isEmpty })
    }

    func testAnAdviceCountsAsOneOfTheMessagesOfThatDay() {
        XCTAssertTrue(ProactiveAdvice.fits(date(10, 15), beside: [], limit: 1, calendar: calendar))
        XCTAssertFalse(ProactiveAdvice.fits(date(10, 15), beside: [date(10, 9)], limit: 1, calendar: calendar))
        XCTAssertTrue(ProactiveAdvice.fits(date(11, 15), beside: [date(10, 9)], limit: 1, calendar: calendar))
        XCTAssertTrue(ProactiveAdvice.fits(date(10, 15), beside: [date(10, 9)], limit: 2, calendar: calendar))
    }

    // MARK: Palabra por palabra

    func testAReplyIsWrittenWordByWordWithoutChangingIt() {
        let whole = HilanteText.inline("Hoy tienes **fútbol** a las 21:00.")
        XCTAssertEqual(HilanteText.wordCount("Hoy tienes **fútbol** a las 21:00."), 6)
        XCTAssertEqual(String(HilanteText.revealed(whole, words: 3).characters), "Hoy tienes fútbol ")
        XCTAssertEqual(String(HilanteText.revealed(whole, words: 0).characters), "")
        XCTAssertEqual(HilanteText.revealed(whole, words: 6), whole)
        XCTAssertEqual(String(HilanteText.revealed(whole, words: 2, holdsPlace: true).characters), "Hoy tienes fútbol a las 21:00.")
    }

    func testALongReplyDoesNotTakeLonger() {
        XCTAssertEqual(LiveReplyPace.step(words: 8), 1)
        for words in [20, 60, 150, 400] {
            let beats = (Double(words) / Double(LiveReplyPace.step(words: words))).rounded(.up)
            XCTAssertLessThanOrEqual(beats * 0.042, 2.3, "\(words) palabras")
        }
        let now = Date()
        XCTAssertTrue(LiveReplyPace.isArriving(NovaMessage(role: .nova, content: "Listo", timestamp: now), now: now))
        XCTAssertFalse(LiveReplyPace.isArriving(NovaMessage(role: .nova, content: "Listo", timestamp: now.addingTimeInterval(-60)), now: now))
        XCTAssertFalse(LiveReplyPace.isArriving(NovaMessage(role: .user, content: "Hola", timestamp: now), now: now))
    }

    // MARK: Fotos

    private func piece(_ text: String, _ x: CGFloat, _ y: CGFloat, width: CGFloat = 0.14, height: CGFloat = 0.03) -> PhotoReader.Piece {
        .init(text: text, box: CGRect(x: x, y: y, width: width, height: height))
    }

    func testWhatAPhotoSaysTravelsWithItsMark() throws {
        let message = PhotoNote.message(text: "Sábado 9\n16:00", note: "  es en mi casa ")
        XCTAssertEqual(message, "es en mi casa\n\nTexto de la foto:\nSábado 9\n16:00")
        let read = try XCTUnwrap(PhotoNote.parse(message))
        XCTAssertEqual(read.note, "es en mi casa")
        XCTAssertEqual(read.text, "Sábado 9\n16:00")
        XCTAssertEqual(try XCTUnwrap(PhotoNote.parse(PhotoNote.message(text: "Hola"))).note, "")
        XCTAssertNil(PhotoNote.parse("Mándame la foto"))
        let long = Array(repeating: "Matemática | 11/03 | 08:30", count: 400).joined(separator: "\n")
        let short = PhotoNote.shortened(long)
        XCTAssertLessThanOrEqual(PhotoNote.message(text: short, note: String(repeating: "a", count: 400)).utf16.count, NovaService.maximumMessageLength)
        XCTAssertTrue(short.hasSuffix("08:30"), "Se corta entre renglones")
    }

    func testAPhotoIsReadInOrder() {
        let text = PhotoReader.compose([
            piece("08:30", 0.7, 0.301), piece("Prueba de lenguaje", 0.1, 0.1), piece("Matemática", 0.1, 0.3), piece("11/03", 0.4, 0.305), piece("  ", 0.1, 0.5)])
        XCTAssertEqual(text, "Prueba de lenguaje\nMatemática | 11/03 | 08:30")
        XCTAssertEqual(PhotoReader.compose([piece("Lunes", 0.1, 0.1), piece("08:30 Cálculo", 0.4, 0.1)]), "lunes: 08:30 Cálculo")
        XCTAssertEqual(PhotoReader.compose([]), "")
    }

    /// Con los días arriba, leída fila por fila no se sabría qué clase es de qué día.
    func testATimetableIsWrittenDayByDay() {
        let text = PhotoReader.compose([
            piece("Horario 2027", 0.3, 0.02),
            piece("LUNES", 0.2, 0.1), piece("Mié.", 0.5, 0.1), piece("Viernes", 0.8, 0.1),
            piece("08:30", 0.02, 0.2, width: 0.08), piece("10:00", 0.02, 0.235, width: 0.08),
            piece("Cálculo I", 0.2, 0.2), piece("Sala 204", 0.2, 0.235), piece("Física", 0.8, 0.205),
            piece("14:00", 0.02, 0.4, width: 0.08), piece("Programación", 0.5, 0.4),
            piece("16:10 Taller", 0.8, 0.41)])
        XCTAssertEqual(text, """
        Horario 2027
        lunes: 08:30 - 10:00 Cálculo I Sala 204
        miércoles: 14:00 Programación
        viernes: 08:30 - 10:00 Física
        viernes: 16:10 Taller
        """)
        XCTAssertEqual(PhotoReader.weekday("SÁB"), "sábado")
        XCTAssertNil(PhotoReader.weekday("Martina"))
        XCTAssertNil(PhotoReader.weekday("Lunes 9 de marzo"))
        XCTAssertNil(PhotoReader.weekday("Do"))
    }

    func testAPictureIsReadInThePhone() async throws {
        let image = try XCTUnwrap(PhotoReader.image(from: try XCTUnwrap(PhotoReader.sample())))
        let text = try await PhotoReader.read(image)
        XCTAssertTrue(text.contains("Sofía"), text)
        XCTAssertTrue(text.contains("16:00"), text)
        XCTAssertNil(PhotoReader.image(from: Data("no es una foto".utf8)))
    }

    // MARK: Pedidos desde fuera

    func testAnAskFromSiriIsAnsweredOnceAndNotTooLate() async throws {
        let inbox = FocusAskInbox()
        inbox.receive(.say("Mañana tengo dentista a las 10"), at: date(10, 9))
        XCTAssertEqual(inbox.take(now: date(10, 9, 1)), .say("Mañana tengo dentista a las 10"))
        XCTAssertNil(inbox.take(now: date(10, 9, 1)))
        inbox.receive(.listen, at: date(10, 9))
        XCTAssertNil(inbox.take(now: date(10, 9, 30)), "Esperó demasiado: ya no viene al caso")
        XCTAssertNil(inbox.pending)

        _ = try await TellFocusIntent(message: "  Comprar pan ").perform()
        XCTAssertEqual(FocusAskInbox.shared.take(), .say("Comprar pan"))
        _ = try await TellFocusIntent(message: "  ").perform()
        XCTAssertEqual(FocusAskInbox.shared.take(), .listen)
        _ = try await TalkToFocusIntent().perform()
        XCTAssertEqual(FocusAskInbox.shared.take(), .listen)
    }

    func testAnAskClearsTheWay() {
        let nav = NavigationCoordinator()
        nav.showSettings = true
        nav.answer(.say("Hola"))
        XCTAssertFalse(nav.showSettings)
        XCTAssertEqual(nav.selectedTab, .nova)
        XCTAssertEqual(nav.pendingRequest, "Hola")
        nav.answer(.listen)
        XCTAssertEqual(nav.selectedTab, .miDia)
        XCTAssertTrue(nav.pendingDictation)
    }

    private func event(_ title: String, _ start: Date, _ end: Date? = nil) -> WidgetSnapshot.Event {
        .init(id: UUID(), title: title, start: start, end: end, kind: "evento", pointInTime: end == nil, tint: nil)
    }

    private func spoken(_ events: [WidgetSnapshot.Event], tasks: [String] = [], at now: Date) -> String {
        let tasks = tasks.map { WidgetSnapshot.Task(id: UUID(), title: $0, due: nil, dueAt: nil, priority: 1, today: true, linkedEvent: nil) }
        return SpokenDay.text(WidgetSnapshot(owner: "a", generatedAt: now, events: events, tasks: tasks, name: nil), now: now, calendar: calendar)
    }

    func testTheDayIsToldOutLoud() {
        XCTAssertEqual(SpokenDay.text(nil, now: date(10)), "Abre Focus una vez para que pueda leer tu día.")
        XCTAssertEqual(spoken([], at: date(10, 9)), "No te queda nada para hoy.")
        XCTAssertEqual(spoken([event("Dentista", date(10, 13), date(10, 14))], at: date(10, 9)), "Hoy te queda Dentista a las 13:00.")
        XCTAssertEqual(spoken([event("Reunión", date(10, 9), date(10, 11)), event("Fútbol", date(10, 21), date(10, 22)), event("Ingeniería", date(10, 21, 30), date(10, 23))],
                              tasks: ["Comprar pan"], at: date(10, 10)),
                       "Ahora tienes Reunión, hasta las 11:00. Después te quedan Fútbol a las 21:00 e Ingeniería a las 21:30. Además, tienes una tarea: Comprar pan.")
        XCTAssertEqual(spoken([event("Clases", date(11, 1, 15), date(11, 2))], tasks: ["Leer", "Hielo"], at: date(10, 22)),
                       "No te queda nada en la agenda, pero tienes 2 tareas: Hielo y Leer. Mañana partes con Clases a la 1:15.")
        var twelve = calendar
        twelve.locale = Locale(identifier: "es_CL")
        let late = WidgetSnapshot(owner: "a", generatedAt: date(10, 9), events: [event("Fútbol", date(10, 21), date(10, 22))], tasks: [], name: nil)
        XCTAssertFalse(SpokenDay.text(late, now: date(10, 9), calendar: twelve).hasSuffix(".."), "«p. m.» ya trae su punto")
        let many = (10...17).map { event("Bloque \($0)", date(10, $0), date(10, $0, 30)) }
        XCTAssertTrue(spoken(many, at: date(10, 9)).hasSuffix("Bloque 14 a las 14:00 y 3 más."), spoken(many, at: date(10, 9)))
    }

    // MARK: Novedades

    func testTheNewsMentionTheConnectionsOnlyToWhoMissedThem() {
        XCTAssertTrue(WhatsNew.includesConnections(seen: 0))
        XCTAssertFalse(WhatsNew.includesConnections(seen: 63))
        XCTAssertTrue(WhatsNew.isPending(seen: 63))
        XCTAssertFalse(WhatsNewView.pages(seen: 63).contains { if case .connect = $0 { true } else { false } })
        XCTAssertEqual(WhatsNewView.pages(seen: 0, connectors: [.todoist]).last, .connect([.todoist]), "Van al final")
    }

    /// Cada actualización cuenta lo suyo (pedido del dueño, 24-12-2026): sin su entrada, esta build no sale.
    func testEveryBuildTellsWhatChanged() {
        XCTAssertEqual(String(WhatsNew.current), Bundle.main.infoDictionary?["CFBundleVersion"] as? String, "Falta la entrada de esta build en WhatsNew.releases")
        XCTAssertEqual(WhatsNew.releases.map(\.build), WhatsNew.releases.map(\.build).sorted(by: >))
        let features = WhatsNew.releases.flatMap(\.features)
        XCTAssertEqual(Set(features).count, features.count, "Cada novedad se cuenta una vez")
        XCTAssertTrue(WhatsNew.releases.allSatisfy { !$0.features.isEmpty || $0.note != nil })
        // Las notas se juntan en una página: seis de tres frases eran un muro de texto.
        for release in WhatsNew.releases { XCTAssertLessThanOrEqual(release.note?.count ?? 0, 130, "La nota de la \(release.build) es muy larga") }
        // Todas tienen su ejemplo, y dice qué tocar.
        XCTAssertTrue(features.allSatisfy { !$0.hint.isEmpty && !$0.symbol.isEmpty && $0.title.count <= 40 })
    }

    /// Quien se saltó versiones ve todo lo que se perdió, cada cosa en su página (pedido del dueño, 25-12-2026).
    func testWhoSkippedUpdatesSeesEverythingTheyMissed() {
        func missed(_ build: Int) -> [WhatsNew.Feature] { WhatsNew.releases.filter { $0.build > build }.flatMap(\.features) }
        XCTAssertEqual(missed(77).suffix(8), [.modes, .errands, .desk, .birthdays, .topics, .opinions, .research, .bar])
        XCTAssertFalse(missed(78).contains(.bar))
        for build in [0, 63, 74, 76, 77, 78, 82, 88, 93] {
            let shown = missed(build), pages = WhatsNewView.pages(seen: build)
            XCTAssertEqual(WhatsNew.features(since: build), shown, "\(build)")
            XCTAssertEqual(Array(pages.prefix(shown.count)), shown.map(WhatsNewView.Page.feature), "Ninguna se queda sin su página: \(build)")
            let notes = WhatsNew.releases.filter { $0.build > build && !$0.isAside }.compactMap(\.note)
            XCTAssertEqual(WhatsNew.notes(since: build), notes, "\(build)")
            XCTAssertEqual(Array(pages.dropFirst(shown.count)), notes.isEmpty ? [] : [.more(Array(notes.prefix(3)), others: notes.count > 3)], "Lo que se corrigió va junto, al final, y solo lo último: \(build)")
        }
        // La 76 es la que tienen los que prueban: guardó las novedades de la 63.
        XCTAssertEqual(WhatsNew.features(since: 63), WhatsNew.features)
        XCTAssertGreaterThanOrEqual(WhatsNew.features(since: 76).count, 14)
        XCTAssertTrue(WhatsNew.features(since: WhatsNew.current).isEmpty)
        XCTAssertFalse(WhatsNew.isPending(seen: WhatsNew.current))
        XCTAssertTrue(WhatsNewView.pages(seen: WhatsNew.current).isEmpty)
    }

    /// La nota que habla de las novedades mismas sale solo si no hay nada más que contar.
    func testAnUpdateAlwaysHasSomethingToShow() throws {
        let aside = try XCTUnwrap(WhatsNew.releases.first(where: \.isAside))
        XCTAssertFalse(WhatsNew.notes(since: 88).contains(try XCTUnwrap(aside.note)))
        for release in WhatsNew.releases { XCTAssertFalse(WhatsNewView.pages(seen: release.build - 1).isEmpty, "\(release.build)") }
    }
}
