import XCTest
@testable import Focus

/// «¿Cuándo fue la última vez que…?»: cuándo se busca hacia atrás y qué se encuentra.
final class PastSearchTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    /// Miércoles 23 de diciembre de 2026, 17:30.
    private var now: Date { at("2026-12-23 17:30") }

    private func at(_ text: String) -> Date {
        let format = DateFormatter()
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm"
        return format.date(from: text)!
    }

    private func question(_ message: String, before: [String] = []) -> PastQuestion? {
        PastQuestion(message, before: before, now: now, calendar: calendar)
    }

    func testQuestionsAboutWhatAlreadyHappenedLookBack() {
        for (message, words) in [
            "cuándo fue la última vez que fui al dentista": ["dentista"], "Cuando fue mi última vez de gym": ["gym"], "hace cuánto que no veo a Pilar": ["pilar"],
            "¿Cuántas veces fui al gimnasio en noviembre?": ["gimnasio"], "cuándo jugué fútbol por última vez": ["futbol"], "¿Cuándo compré la bici?": ["bici"],
            "cuándo viajamos a Valdivia": ["viajamos", "valdivia"], "¿cuál fue mi última reunión con Pedro?": ["reunion", "pedro"], "última vez que corrí": ["corri"],
            "cuantas veces he ido al medico este año": ["medico"], "mi último control, ¿cuándo?": ["control"], "¿cuándo fue la última vez que tomé café con Pilar?": ["cafe", "pilar"],
            "¿qué hice ayer?": [], "¿qué hice hace dos semanas?": [], "dime qué hice el finde pasado": []
        ] as [String: [String]] {
            XCTAssertEqual(question(message)?.words, words, message)
        }
    }

    /// Lo que viene, lo que se pide agendar y lo que se cuenta no necesitan años de calendario.
    func testTheRestDoesNot() {
        for message in ["mañana dentista a las 11", "¿qué tengo mañana?", "agéndame gym el viernes a las 7", "¿a qué hora me desocupo hoy?", "¿cuándo tengo dentista?",
                        "¿qué debería hacer primero?", "ayer dormí mal", "hola", "¿qué guardaste ayer?", "recuérdame llamar a Pilar a última hora", "¿cuándo nos vamos?",
                        "mueve la reunión de las 11 a las 12", "¿a qué hora llegaré si salgo a las 6?", "¿cuántas veces a la semana conviene entrenar?", "¿por qué no me avisaste?",
                        "¿a qué hora saldré mañana?", "gracias", "organiza mi semana", "¿para qué sirve esto?", "¿me puedes ayudar aquí?", "compré entradas para el sábado a las 9"] {
            XCTAssertNil(question(message), message)
        }
    }

    func testAShortFollowUpKeepsAskingAboutThePast() {
        let first = "¿Cuántas veces fui al dentista en noviembre?"
        XCTAssertEqual(question("¿y al oculista?", before: [first])?.words, ["oculista"])
        XCTAssertEqual(question("¿y en octubre?", before: [first])?.words, ["dentista"])
        XCTAssertEqual(question("¿y antes de esa?", before: ["¿y al oculista?", first])?.words, ["oculista"])
        XCTAssertNil(question("¿y mañana?", before: ["¿qué tengo hoy?"]))
        XCTAssertNil(question("y también fútbol a las 8", before: ["agenda gym a las 7"]))
    }

    func testThePeriodItNames() {
        for (message, from, to) in [
            ("¿qué hice ayer?", "2026-12-22 00:00", "2026-12-23 00:00"), ("¿qué hice hoy?", "2026-12-23 00:00", "2026-12-23 17:30"),
            ("¿qué hice el viernes?", "2026-12-18 00:00", "2026-12-19 00:00"), ("¿qué hice la semana pasada?", "2026-12-14 00:00", "2026-12-21 00:00"),
            ("dime qué hice el finde pasado", "2026-12-19 00:00", "2026-12-21 00:00"), ("¿fui a yoga el mes pasado?", "2026-11-01 00:00", "2026-12-01 00:00"),
            ("¿qué tuve en marzo?", "2026-03-01 00:00", "2026-04-01 00:00"), ("¿qué tuve en marzo del año pasado?", "2025-03-01 00:00", "2025-04-01 00:00"),
            ("¿qué hicimos el 2024?", "2024-01-01 00:00", "2025-01-01 00:00"), ("¿qué hice los últimos 10 días?", "2026-12-13 00:00", "2026-12-23 17:30"),
            ("¿qué hice hace dos semanas?", "2026-12-07 00:00", "2026-12-14 00:00")
        ] {
            XCTAssertEqual(question(message)?.range?.start, at(from), message)
            XCTAssertEqual(question(message)?.range?.end, at(to), message)
        }
        XCTAssertNil(question("cuándo fue la última vez que fui al dentista")?.range)
    }

    // MARK: - Qué encuentra

    private func event(_ title: String, _ when: String, _ source: PastEvent.Source = .focus, detail: String? = nil, timed: Bool = true) -> PastEvent {
        PastEvent(title: title, detail: detail, start: at(when), hasTime: timed, source: source)
    }

    private func context(_ message: String, _ events: [PastEvent]) throws -> PastContext {
        PastContext(try XCTUnwrap(question(message)), in: events, since: at("2022-12-24 00:00"), apps: [.focus, .google], now: now, calendar: calendar)
    }

    private var agenda: [PastEvent] {
        [event("Dentista", "2026-09-03 10:30", .google), event("dentista", "2026-09-03 10:30", .calendar), event("Dentista", "2026-02-18 09:00"),
         event("Gimnasio", "2026-12-04 19:00"), event("Reunión con Pedro", "2026-12-09 15:00"), event("Reunión de equipo", "2026-12-21 15:00"),
         event("Almuerzo", "2026-12-22 13:30", detail: "Con Pilar"), event("Café con Pilar", "2026-06-14 18:00"), event("Corte con Nico", "2026-11-13 17:00"),
         event("Feriado", "2026-12-08 00:00", .google, timed: false), event("Dentista", "2026-12-24 10:00")]
    }

    func testTheSameEventInThreeCalendarsCountsOnceAndTheFutureDoesNot() throws {
        let found = try context("¿Cuándo fue la última vez que fui al dentista?", agenda)
        XCTAssertEqual(found.match, .name)
        XCTAssertEqual(found.groups.map(\.total), [2])
        XCTAssertEqual(found.groups.first?.times, ["2026-09-03 10:30", "2026-02-18 09:00"], "De la más nueva a la más vieja, sin la de mañana")
    }

    func testTheWordsOfTheQuestionDecideTheOrder() throws {
        XCTAssertEqual(try context("¿Cuándo fue mi última reunión con Pedro?", agenda).groups.first?.title, "Reunión con Pedro")
        XCTAssertEqual(try context("¿Hace cuánto que no voy al gym?", agenda).groups.first?.title, "Gimnasio")
        XCTAssertEqual(Set(try context("¿Cuándo fue la última vez que vi a Pilar?", agenda).groups.map(\.title)), ["Café con Pilar", "Almuerzo"], "También por lo que dice el lugar o el subtítulo")
    }

    func testWhenNothingMatchesItSaysSo() throws {
        let march = try context("¿Vi a Pilar en marzo?", agenda)
        XCTAssertEqual(march.match, .elsewhere)
        XCTAssertEqual([march.from, march.to], ["2026-03-01", "2026-03-31"])
        let hair = try context("¿Cuándo fui a la peluquería por última vez?", agenda)
        XCTAssertEqual(hair.match, .other)
        XCTAssertTrue(hair.groups.contains { $0.title == "Corte con Nico" }, "Quizás ahí se llama distinto")
        XCTAssertEqual(try context("¿Qué hice el 2023?", agenda).groups, [])
    }

    func testWhatHappenedInAPeriod() throws {
        XCTAssertEqual(try context("¿Qué hice ayer?", agenda).groups.map(\.title), ["Almuerzo"])
        XCTAssertEqual(try context("¿Qué tuve en diciembre?", agenda).groups.first { $0.title == "Feriado" }?.times, ["2026-12-08"], "Lo de todo el día va sin hora")
    }

    /// Años de calendario no pueden trabar la app ni llenar el mensaje.
    func testYearsOfEventsStaySmallAndFast() throws {
        func back(_ seconds: Double) -> Date { now.addingTimeInterval(-seconds) }
        var many: [PastEvent] = []
        for index in 0..<9_000 { many.append(PastEvent(title: "Evento \(index % 700)", start: back(Double(index + 1) * 13_000), source: .google)) }
        for index in 0..<300 { many.append(PastEvent(title: "Gimnasio", start: back(Double(index + 1) * 86_400), source: .google)) }
        let gym = try context("¿Cuántas veces he ido al gimnasio?", many)
        XCTAssertLessThan(try Stopwatch.times { _ = try context("¿Cuántas veces he ido al gimnasio?", many) }, 30, "Hoy son unas 5 veces")
        XCTAssertEqual(gym.groups.first?.total, 300)
        XCTAssertEqual(gym.groups.first?.times.count, 12)
        XCTAssertLessThanOrEqual(try context("¿Cuándo fui a la peluquería?", many).groups.count, PastContext.maximumGroups)
    }

    /// El lugar y las notas sirven para encontrar, pero no salen del iPhone.
    func testOnlyTitlesAndDatesAreSent() throws {
        let found = try context("¿Cuándo fue la última vez que vi a Pilar?", [event("Almuerzo", "2026-12-22 13:30", detail: "Con Pilar en su casa")])
        let sent = String(data: try JSONEncoder().encode(found), encoding: .utf8)!
        XCTAssertTrue(sent.contains("Almuerzo"))
        XCTAssertFalse(sent.contains("casa"))
    }
}
