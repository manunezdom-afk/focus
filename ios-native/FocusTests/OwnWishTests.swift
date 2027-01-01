import XCTest
@testable import Focus

/// Cómo y cuándo le hablan: las horas que eligió, el largo, lo que agregó con sus palabras, y pedirlo escribiendo.
@MainActor
final class OwnWishTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("OwnWish-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() {
        NovaResponder.testReferenceDate = nil
        NovaAIConsent.revoke()
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore() -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in }, deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
                       restoreAccount: false, schedulesNotifications: false)
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    /// Marzo de 2026: el 10 es martes y el 14, sábado.
    private func at(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date { calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))! }

    // MARK: Pedirlo escribiendo

    private func told(_ text: String) -> String {
        guard case .wish(let wish)? = AppDoor(text) else { return "nada" }
        func clock(_ minutes: Int?) -> String { minutes.map(WritingHours.clock) ?? "–" }
        switch wish {
        case .length(let length): return length.rawValue
        case .tone(let tone): return tone.rawValue
        case .style(let idea): return idea
        case .hours(let from, let until): return "\(clock(from)) a \(clock(until))"
        case .weekend(let weekend): return "fin de semana: \(weekend.rawValue)"
        case .pace(let pace): return "\(pace)"
        }
    }

    func testWhenToWriteIsUnderstood() {
        for (text, wish) in [
            ("No me escribas después de las 9", "– a 21:00"), ("no me escribas después de las 9 de la noche", "– a 21:00"), ("Oye Focus, no me escribas después de las 20:30 por favor", "– a 20:30"), ("no me escribas después de las ocho y media", "– a 20:30"),
            ("no me escribas a partir de las 7 de la tarde", "– a 19:00"), ("No me escribas más allá de las 6", "– a 18:00"), ("no quiero que me escribas después de las 9 pm", "– a 21:00"), ("¿Podrías no escribirme después de las 9?", "– a 21:00"),
            ("no me escribas después de las 11 de la mañana", "– a 11:00"), ("No me escribas antes de las 10", "10:00 a –"), ("no me escribas antes de las 9:30", "9:30 a –"), ("no me mandes mensajes antes de las 12", "12:00 a –"),
            ("no me escribas antes de las 9 ni después de las 8", "9:00 a 20:00"), ("Escríbeme solo entre las 9 y las 6", "9:00 a 18:00"), ("escríbeme de las 8 a las 20", "8:00 a 20:00"), ("solo escríbeme entre las 10 de la mañana y las 2 de la tarde", "10:00 a 14:00"),
            ("No me escribas en la noche", "– a 20:00"), ("no me escribas tan tarde", "– a 20:00"), ("No me escribas en las mañanas", "12:00 a –"),
            ("No me escribas los fines de semana", "fin de semana: never"), ("no me hables el fin de semana", "fin de semana: never"), ("no me escribas sábado ni domingo", "fin de semana: never"), ("escríbeme también los fines de semana", "fin de semana: same"),
            ("No me escribas más", "quiet"), ("deja de escribirme", "quiet"), ("Escríbeme solo si te hablo", "quiet"), ("no me escribas", "quiet"), ("escríbeme una vez al día", "one"), ("Escríbeme máximo dos veces al día", "two"),
            // Otra cosa: un aviso, un encargo, algo de una vez, o una hora que no se puede elegir.
            ("no me escribas después de las 3 de la mañana", "nada"), ("no me escribas después del almuerzo", "nada"), ("no me avises después de las 9", "nada"), ("no me escribas mañana", "nada"), ("escríbeme a las 9", "nada"), ("no me escribas los lunes", "nada"),
            ("recuérdame no escribirle a Ana después de las 9", "nada"), ("escríbeme un poema", "nada"), ("escríbeme una lista de compras", "nada"), ("No escribir después de las 9", "nada"), ("no me escribas después de las 9 mañana", "nada"), ("no me escribas después de las 9 de mañana", "nada"), ("Cena después de las 9", "nada"),
        ] { XCTAssertEqual(told(text), wish, text) }
    }

    func testHowToTalkIsUnderstood() {
        for (text, wish) in [
            ("Respóndeme más corto", "short"), ("Sé más breve", "short"), ("quiero respuestas más cortas", "short"), ("no escribas tanto", "short"), ("escribes demasiado", "short"), ("¿Puedes responderme más corto?", "short"), ("Desde ahora contéstame más breve", "short"),
            ("quiero respuestas más largas", "long"), ("respóndeme siempre con detalle", "long"), ("respóndeme como antes", "normal"),
            ("Sé más directo", "focus"), ("¿Puedes ser más directo?", "focus"), ("háblame más cercano", "cercana"), ("sé más amable conmigo", "cercana"), ("Sé más exigente", "exigente"), ("ponte más estricto", "exigente"), ("quiero que seas más estratégico", "estrategica"), ("cambia tu tono a exigente", "exigente"),
            ("Sin emojis", "Sin emojis"), ("no uses emojis", "Sin emojis"), ("deja de usar emojis por favor", "Sin emojis"), ("No me pongas tantos signos de exclamación", "Sin signos de exclamación"), ("usa emojis", "Con un emoji a veces"),
            ("háblame con más humor", "Con humor"), ("sé más divertido", "Con humor"), ("trátame de usted", "Trátame de usted"), ("tutéame", "Trátame de tú"),
            // De una sola respuesta, o de otra cosa.
            ("Explícame eso con más detalle", "nada"), ("más corto", "nada"), ("escríbelo más corto", "nada"), ("hazlo más exigente", "nada"), ("la reunión fue más corta", "nada"), ("respóndeme", "nada"), ("sé que mañana tengo dentista", "nada"), ("se canceló la reunión", "nada"),
            ("se directo al aeropuerto", "nada"), ("háblame de Valparaíso", "nada"), ("habla con Ana", "nada"), ("quiero ser más amable con Ana", "nada"), ("Ser más amable", "nada"), ("No me escribas tanto", "nada"), ("ponte en mi lugar", "nada"), ("comprar tarjetas sin emojis", "nada"), ("Ser más directo en la reunión", "nada"),
        ] { XCTAssertEqual(told(text), wish, text) }
        for (text, page) in [("cambia tu tono", SettingsPage.style), ("¿Cómo cambio cómo me hablas?", .style), ("cambia cuándo me escribes", .writing), ("¿a qué hora me escribes?", .writing), ("me escribes mucho", .writing), ("No me escribas tanto", .writing)] {
            XCTAssertEqual(AppDoor(text), .page(page), text)
        }
    }

    func testSayingItChangesIt() {
        let store = makeStore()
        store.updateSettings { $0.dayNotesEnabled = true; $0.proactiveAdviceEnabled = true }
        XCTAssertEqual(store.takeDoor(AppDoor("No me escribas después de las 8")!), "Listo. Te escribo hasta tres veces al día, entre las 10:00 y las 20:00. Tus recordatorios y alarmas llegan igual, a su hora.")
        XCTAssertEqual(store.settings.writingHours, WritingHours(until: 20 * 60))
        XCTAssertEqual(store.takeDoor(AppDoor("no me escribas los fines de semana")!), "Listo: sábado y domingo no te escribo. Tus recordatorios y alarmas llegan igual, a su hora.")
        XCTAssertEqual(store.settings.writingHours, WritingHours(until: 20 * 60, weekend: .never), "Lo que ya había elegido sigue")
        // Le escribía desde las 10: «después de las 10 de la mañana» no dejaba ningún rato.
        XCTAssertEqual(store.takeDoor(AppDoor("no me escribas después de las 10 de la mañana")!),
                       "Listo. Te escribo hasta tres veces al día, entre las 7:00 y las 10:00. Sábado y domingo no te escribo. Tus recordatorios y alarmas llegan igual, a su hora.")
        XCTAssertNil(store.doorAsked, "No abre nada: ya quedó")

        XCTAssertEqual(store.takeDoor(AppDoor("Respóndeme más corto")!), "Listo: desde ahora te contesto más breve.")
        XCTAssertEqual(store.settings.replies, .short)
        XCTAssertEqual(store.takeDoor(AppDoor("sé más breve")!), "Ya te contesto breve. Si quieres otra cosa, dímelo con tus palabras.")
        XCTAssertEqual(store.takeDoor(AppDoor("respóndeme normal")!), "Listo: te contesto como antes.")
        XCTAssertNil(store.settings.replyLength)
        XCTAssertEqual(store.takeDoor(AppDoor("Sé más exigente")!), "Listo: desde ahora te hablo con el tono «Exigente».")
        XCTAssertEqual(store.settings.novaPersonality, .exigente)

        XCTAssertEqual(store.takeDoor(AppDoor("sin emojis")!), "Listo: «Sin emojis». Lo tengo en cuenta en lo que te contesto y te escribo.")
        XCTAssertEqual(store.takeDoor(AppDoor("no uses emojis")!), "Ya lo tengo en cuenta: «Sin emojis».")
        _ = store.takeDoor(AppDoor("sé más divertido")!)
        XCTAssertEqual(store.settings.ownStyle, "Sin emojis, con humor")
        _ = store.takeDoor(AppDoor("usa emojis")!)
        XCTAssertEqual(store.settings.ownStyle, "Con humor, con un emoji a veces", "Lo contrario se reemplaza")
        store.updateSettings { $0.ownStyle = String(repeating: "a", count: OwnStyle.limit) }
        XCTAssertEqual(store.takeDoor(AppDoor("trátame de usted")!), "Ya tengo varias indicaciones tuyas y no cabe otra. Quita una ahí y agrega esta.")
        XCTAssertEqual(store.doorAsked, .page(.style))
    }

    func testAskingToStopAndToStartAgain() async throws {
        let store = makeStore()
        store.updateSettings { $0.dayNotesEnabled = true; $0.proactiveAdviceEnabled = true }
        XCTAssertEqual(store.takeDoor(AppDoor("No me escribas más")!), "De acuerdo: no te escribo si no me hablas. Tus recordatorios y alarmas llegan igual, a su hora.")
        for _ in 0..<100 where store.assistantPace != .quiet { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(store.assistantPace, .quiet)
        XCTAssertEqual(store.takeDoor(AppDoor("no me escribas después de las 8")!), "Ahora no te escribo si no me hablas. Si lo enciendes otra vez, respeto esa hora.")
        // Sin su permiso para usar la IA no se enciende solo.
        XCTAssertEqual(store.takeDoor(AppDoor("escríbeme dos veces al día")!), "Elige ahí cuánto te escribo.")
        XCTAssertEqual(store.doorAsked, .page(.writing))
        XCTAssertEqual(store.assistantPace, .quiet)
    }

    // MARK: Las horas

    func testTheHoursOfEachDay() {
        func span(_ hours: WritingHours, _ day: Int, usual: WritingHours.Span = WritingHours.usual) -> [Int]? { hours.span(on: at(day, 12), usual: usual, calendar: calendar).map { [$0.open / 60, $0.close / 60] } }
        XCTAssertEqual(span(WritingHours(), 10), [10, 21])
        XCTAssertEqual(span(WritingHours(from: 8 * 60, until: 12 * 60), 10), [8, 12])
        XCTAssertEqual(span(WritingHours(weekend: .later), 14), [11, 21])
        XCTAssertEqual(span(WritingHours(from: 15 * 60, weekend: .later), 14), [15, 21], "Ya empezaba más tarde")
        XCTAssertNil(span(WritingHours(weekend: .never), 14))
        XCTAssertEqual(span(WritingHours(weekend: .never), 10), [10, 21])
        XCTAssertNil(span(WritingHours(until: 11 * 60, weekend: .later), 15), "No queda ningún rato")
        XCTAssertEqual(span(WritingHours(until: 20 * 60), 10, usual: (7 * 60, 22 * 60)), [7, 20], "La que no eligió sigue su ritmo")
    }

    func testThereIsAlwaysAnHourBetweenBothEnds() {
        XCTAssertEqual(WritingHours.starts(before: 21 * 60), Array(6...20).map { $0 * 60 })
        XCTAssertEqual(WritingHours.ends(after: 20 * 60 + 30), [22 * 60, 23 * 60])
        var hours = WritingHours()
        hours.set(from: nil, until: 8 * 60)
        XCTAssertEqual([hours.from, hours.until], [6 * 60, 8 * 60], "No hay nada antes de las 6")
        hours.set(from: 22 * 60 + 30, until: nil)
        XCTAssertEqual([hours.from, hours.until], [22 * 60 + 30, 23 * 60])
        hours.set(from: 10 * 60, until: 21 * 60)
        XCTAssertTrue(hours.isUsual, "Lo de siempre no se guarda")
    }

    func testWhatItSaysAboutTheHours() {
        XCTAssertEqual(WritingHours().told(.three), "Te escribe hasta tres veces al día, entre las 10:00 y las 21:00.")
        XCTAssertEqual(WritingHours(from: 9 * 60 + 30).said(.one), "Te escribo una vez al día, a lo más, entre las 9:30 y las 21:00.")
        XCTAssertEqual(WritingHours().told(.quiet), "No te escribe si no le hablas.")
        XCTAssertNil(WritingHours().toldOfWeekend())
        XCTAssertEqual(WritingHours(weekend: .later).toldOfWeekend(), "Sábado y domingo, desde las 11:00.")
        XCTAssertNil(WritingHours(from: 12 * 60, weekend: .later).toldOfWeekend(), "Ya empieza después")
        XCTAssertEqual(WritingHours(weekend: .never).toldOfWeekend(), "Sábado y domingo no te escribe.")
    }

    /// Un valor que esta versión no conoce no borra el resto de los ajustes.
    func testSettingsFromAnotherVersionStillOpen() throws {
        var settings = AppSettings.defaults
        (settings.writingHours, settings.replyLength, settings.ownStyle) = (WritingHours(from: 480, weekend: .never), .long, "Con humor")
        let saved = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: saved), settings)
        let other = String(decoding: saved, as: UTF8.self).replacingOccurrences(of: "\"never\"", with: "\"lunes\"").replacingOccurrences(of: "\"long\"", with: "\"enorme\"")
        let read = try JSONDecoder().decode(AppSettings.self, from: Data(other.utf8))
        XCTAssertEqual(read.writingHours, WritingHours(from: 480, weekend: .same))
        XCTAssertEqual(read.replies, .normal)
        XCTAssertEqual(read.ownStyle, "Con humor")
    }

    // MARK: Lo que se escribe, a esas horas

    func testTheMomentsStayInsideTheHours() {
        func windows(_ open: Int, _ close: Int) -> [[Int]] { DayNotePlanner.windows(within: (open * 60, close * 60)).map { [$0.from, $0.to] } }
        XCTAssertEqual(windows(10, 21), DayNotePlanner.windows.map { [$0.from, $0.to] }, "Las de siempre no cambian")
        XCTAssertEqual(windows(7, 10).count, 2)
        XCTAssertEqual(windows(7, 8).count, 1)
        for (open, close) in [(6, 7), (7, 10), (8, 12), (15, 20), (19, 23), (6, 23), (12, 18)] {
            let found = windows(open, close)
            XCTAssertFalse(found.isEmpty, "\(open) a \(close)")
            XCTAssertTrue(found.allSatisfy { $0[0] >= open * 60 && $0[1] <= close * 60 && $0[0] < $0[1] }, "\(open) a \(close): \(found)")
            XCTAssertTrue(zip(found, found.dropFirst()).allSatisfy { $0[1] <= $1[0] }, "\(open) a \(close): \(found)")
        }
        let notes = [DayNote(id: UUID(), at: at(8, 12), text: "¿Cómo va el informe?", kind: "seguimiento", status: .read)]
        func hours(_ own: WritingHours, now: Date) -> [String] {
            DayNotePlanner.moments(events: [], notes: notes, now: now, perDay: 3, calendar: calendar, own: { own.span(on: $0, calendar: self.calendar) })
                .map { "\(calendar.component(.day, from: $0.at)) \(calendar.component(.hour, from: $0.at))" }
        }
        XCTAssertTrue(hours(WritingHours(from: 7 * 60, until: 10 * 60), now: at(10, 6)).allSatisfy { ["10 7", "10 8", "10 9", "10 10", "11 7", "11 8", "11 9", "11 10"].contains($0) })
        XCTAssertFalse(hours(WritingHours(from: 7 * 60, until: 10 * 60), now: at(10, 6)).isEmpty)
        XCTAssertEqual(Set(hours(WritingHours(weekend: .never), now: at(13, 9)).map { $0.prefix(2) }), ["13"], "El sábado no quiere mensajes")
        XCTAssertEqual(hours(WritingHours(weekend: .never), now: at(14, 9)), [], "Ni el sábado ni el domingo")
    }

    /// Lo que ya estaba escrito para las 20:30 no puede llegar si acaba de decir «no después de las 8».
    func testWhatWasWrittenForAnotherHourDoesNotArrive() {
        let calendar = Calendar.current, now = calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 12))!
        NovaResponder.testReferenceDate = now
        func note(_ hour: Int) -> DayNote { DayNote(id: UUID(), at: calendar.date(bySettingHour: hour, minute: 30, second: 0, of: now)!, text: "Nota de las \(hour)", kind: "seguimiento", status: .scheduled) }
        var book = DayNoteBook()
        book.notes = [note(16), note(20)]
        FocusLocalStore.save(book, forKey: .dayNotes)
        let store = makeStore()
        store.updateSettings { $0.dayNotesEnabled = true }
        XCTAssertEqual(store.dayNotes.notes.count, 2)
        store.updateSettings { $0.writingHours = WritingHours(until: 20 * 60) }
        XCTAssertEqual(store.dayNotes.notes.map(\.text), ["Nota de las 16"])
    }

    // MARK: Con sus palabras

    func testIdeasAreAddedAndTakenOut() {
        XCTAssertEqual(OwnStyle.toggling("Con humor", in: ""), "Con humor")
        XCTAssertEqual(OwnStyle.toggling("Primero lo importante", in: "Con humor"), "Con humor, primero lo importante")
        XCTAssertEqual(OwnStyle.toggling("Con humor", in: "Con humor, primero lo importante"), "Primero lo importante")
        XCTAssertEqual(OwnStyle.toggling("Con humor", in: "Cuéntame datos, con humor"), "Cuéntame datos")
        let full = String(repeating: "a", count: OwnStyle.limit - 3)
        XCTAssertEqual(OwnStyle.toggling("Con humor", in: full), full, "Ya no cabe")
        XCTAssertNil(OwnStyle.adding("Con humor", to: full))
        XCTAssertEqual(OwnStyle.adding("Trátame de usted", to: "Trátame de tú, sin emojis"), "Sin emojis, trátame de usted")
        XCTAssertEqual(OwnStyle.clean("  Con humor, \n"), "Con humor")
    }

    func testEveryToneHasItsAnswerAndShortIsShorter() {
        for tone in NovaPersonality.allCases {
            XCTAssertLessThan(tone.reply(.short).count, tone.reply(.normal).count, tone.rawValue)
            XCTAssertLessThan(tone.reply(.normal).count, tone.reply(.long).count, tone.rawValue)
        }
    }

    func testWhatIsUsualDoesNotTravel() {
        XCTAssertEqual(NovaService.Manner(length: .normal, own: "  "), NovaService.Manner())
        let manner = NovaService.Manner(length: .short, own: " Con humor ")
        XCTAssertEqual([manner.length, manner.own], ["short", "Con humor"])
    }
}
