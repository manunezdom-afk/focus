import XCTest
@testable import Focus

/// Los encargos: cómo se piden, qué se hace con cada respuesta, qué se cuenta y qué queda si algo falla.
@MainActor
final class ErrandsTests: XCTestCase {
    private var directory: URL!
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Errands-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    /// Marzo de 2026: el 10 es martes.
    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func page(_ name: String, date: String? = nil, time: String? = nil) -> WebSource {
        WebSource(title: "Tienda \(name)", url: "https://example.com/\(name)", date: date, time: time)
    }

    private func option(_ name: String, price: String? = "$10.000", date: String? = nil, time: String? = nil, unsure: Bool? = nil) -> Errand.Option {
        Errand.Option(title: name, detail: "Detalle de \(name)", price: price, unsure: unsure, source: page(name, date: date, time: time))
    }

    private func found(_ options: [Errand.Option], watch: Errand.Watch? = nil) -> Errand.Answer {
        Errand.Answer(outcome: "found", title: "Un regalo para Ana", summary: "Tres ideas.", options: options, watch: watch)
    }

    @discardableResult
    private func receive(_ answer: Errand.Answer, in list: inout [Errand], at now: Date) -> Errand? {
        Errands.receive(answer, for: list[0].id, attempt: list[0].attempt!.id, in: &list, now: now, calendar: calendar)
    }

    // MARK: Pedirlo

    func testTheTitleIsWhatWasAsked() {
        func title(_ text: String) -> String { Errands.shortTitle(text) }
        XCTAssertEqual(title("búscame un regalo para Ana, hasta $20.000. Le gusta el café"), "Un regalo para Ana, hasta $20.000")
        XCTAssertEqual(title("Oye, necesito que me averigües los requisitos del pasaporte"), "Los requisitos del pasaporte")
        XCTAssertEqual(title("¿Cuánto cuesta un pasaje a Pucón? Voy en enero"), "¿Cuánto cuesta un pasaje a Pucón?")
        XCTAssertEqual(title("Avísame si cambia la hora del partido"), "Avísame si cambia la hora del partido")
        XCTAssertEqual(title("Buscas un gimnasio con piscina en Ñuñoa, cerca del metro."), "Un gimnasio con piscina en Ñuñoa, cerca del metro")
        XCTAssertEqual(title("Un regalo para tu hermana Ana, hasta $20.000, le gusta el café"), "Un regalo para tu hermana Ana, hasta $20.000")
        let long = title("compara " + Array(repeating: "zapatillas", count: 12).joined(separator: " "))
        XCTAssertTrue(long.hasSuffix("…") && long.count <= 61, long)
    }

    func testTheSameErrandIsNotTakenTwiceAndThereIsALimit() throws {
        var list: [Errand] = []
        let first = try XCTUnwrap(Errands.add("  Búscame   un regalo ", to: &list, now: at(10)))
        XCTAssertEqual([first.request, first.title], ["Búscame un regalo", "Un regalo"])
        XCTAssertEqual(first.phase, .searching)
        XCTAssertEqual(Errands.add("buscame un regalo", to: &list, now: at(11))?.id, first.id)
        XCTAssertNil(Errands.add("a", to: &list, now: at(10)))
        XCTAssertNil(Errands.add(String(repeating: "largo ", count: 2_100), to: &list, now: at(10)), "Más de lo que se puede leer de una vez")
        for number in 1..<Errands.limit { XCTAssertNotNil(Errands.add("Compara precios de \(number)", to: &list, now: at(10))) }
        XCTAssertNil(Errands.add("Uno más de los que caben", to: &list, now: at(10)))
        list[3].closed = true
        XCTAssertNotNil(Errands.add("Uno más de los que caben", to: &list, now: at(10)), "Lo que solo se vigila no ocupa la portada")
    }

    func testTheMissingDetailKeepsTheErrand() throws {
        var list: [Errand] = []
        Errands.add("Búscame un gimnasio con piscina", to: &list, now: at(10))
        receive(.init(outcome: "question", title: "Un gimnasio con piscina", summary: "¿En qué comuna lo buscas?"), in: &list, at: at(10, 1))
        XCTAssertEqual(list[0].phase, .question)
        XCTAssertFalse(list[0].seen)
        let before = list[0]
        Errands.answer(before.id, with: "En el centro", in: &list, now: at(10, 5))
        XCTAssertEqual(list[0].request, "Búscame un gimnasio con piscina. ¿En qué comuna lo buscas? En el centro")
        XCTAssertEqual([list[0].title, "\(list[0].phase)"], ["Un gimnasio con piscina", "searching"])
        XCTAssertEqual(list[0].id, before.id)
        XCTAssertNotNil(list[0].attempt)
        // Pedirlo de otra forma sí le cambia el nombre.
        receive(.init(outcome: "nothing", title: "Un gimnasio con piscina", summary: "No hay."), in: &list, at: at(10, 6))
        Errands.restart(before.id, with: "Búscame un gimnasio con sauna", in: &list, now: at(10, 7))
        XCTAssertEqual(list[0].title, "Un gimnasio con sauna")
    }

    /// Un pedido largo viaja entero: en corto para nombrarlo y, aparte, todo lo que escribió.
    func testALongErrandLosesNothing() throws {
        let story = "Averigua dónde nos conviene mudarnos en marzo.\nSomos cuatro. " + String(repeating: "Trabajo cerca de la estación y no tenemos auto. ", count: 30) + "Que acepten perros."
        var list: [Errand] = []
        let errand = try XCTUnwrap(Errands.add(story, to: &list, now: at(10)))
        XCTAssertEqual(errand.title, "Dónde nos conviene mudarnos en marzo")
        XCTAssertTrue((250...Errands.longest).contains(errand.request.count), "\(errand.request.count)")
        XCTAssertTrue(errand.request.hasSuffix("no tenemos auto"), "Se corta entre frases: \(errand.request.suffix(40))")
        XCTAssertEqual(errand.details, story)
        XCTAssertTrue(Errands.isBig(errand))
        XCTAssertEqual(Errands.add(story, to: &list, now: at(11))?.id, errand.id, "Pedido dos veces, es el mismo")
        XCTAssertNotEqual(Errands.add(story + " Y busca también un colegio.", to: &list, now: at(11))?.id, errand.id, "Empieza igual y pide otra cosa")
        list.removeLast()

        // Lo que contesta después no se pierde por venir al final.
        receive(.init(outcome: "question", title: "Dónde mudarnos", summary: "¿Hasta cuánto quieres pagar al mes?"), in: &list, at: at(10, 1))
        Errands.answer(errand.id, with: "Hasta $700.000", in: &list, now: at(10, 5))
        XCTAssertTrue(list[0].request.hasSuffix("¿Hasta cuánto quieres pagar al mes? Hasta $700.000"), list[0].request)
        XCTAssertLessThanOrEqual(list[0].request.count, Errands.longest)
        XCTAssertEqual(list[0].details, story + "\n¿Hasta cuánto quieres pagar al mes? Hasta $700.000")
        XCTAssertEqual(list[0].title, "Dónde mudarnos")

        // Otra vez lo mismo va con todo; pedido de otra forma y en corto, ya no.
        Errands.restart(errand.id, in: &list, now: at(10, 6))
        XCTAssertEqual(list[0].details?.hasPrefix(story), true)
        Errands.restart(errand.id, with: "Búscame un departamento", in: &list, now: at(10, 7))
        XCTAssertNil(list[0].details)

        var short: [Errand] = []
        XCTAssertNil(try XCTUnwrap(Errands.add("Búscame un regalo", to: &short, now: at(10))).details)
        XCTAssertFalse(Errands.isBig(short[0]))
    }

    /// Al servidor va lo que escribió entero; al buscar más o al volver a mirar, solo lo que hace falta.
    func testWhatTravelsToTheServer() throws {
        func sent(_ errand: Errand, _ kind: Errand.Attempt.Kind) throws -> [String: Any] {
            let body = try NovaService.errandBody(.init(errand: errand, attempt: .init(id: UUID(), kind: kind, since: at(10)), userMemories: ["Vives en Valparaíso"], accessToken: "test-only", notifies: false, now: at(10)))
            return try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        }
        var errand = Errand(request: "Dónde mudarnos", title: "Dónde mudarnos", createdAt: at(10))
        errand.details = "Somos cuatro y tenemos un perro."
        errand.options = [option("a")]
        let first = try sent(errand, .find)
        XCTAssertEqual([first["mode"] as? String, first["request"] as? String, first["details"] as? String], ["errand", "Dónde mudarnos", "Somos cuatro y tenemos un perro."])
        XCTAssertEqual(first["report"] as? Bool, true)
        XCTAssertNil(first["shown"])
        let more = try sent(errand, .more)
        XCTAssertEqual(more["shown"] as? [String], ["a"])
        XCTAssertTrue(more["details"] == nil && more["report"] == nil)
        errand.details = nil
        XCTAssertNil(try sent(errand, .find)["details"])
    }

    // MARK: Lo que trae

    /// Una investigación grande: vale por sí sola, se cuenta entera en la conversación y se puede mandar a alguien.
    func testAResearchIsKeptToldAndShared() throws {
        let report = Errand.Report(sections: [.init(title: "Cuánto cuesta", text: "- Entre $560.000 y $700.000."), .init(title: "Qué haría ahora", text: "Visitar dos.")],
                                   sources: [page("guia"), WebSource(title: "Sin candado", url: "http://example.com")])
        var list: [Errand] = []
        Errands.add("Averigua dónde nos conviene mudarnos", to: &list, now: at(10))
        receive(.init(outcome: "found", title: "Dónde mudarnos", summary: "Conviene cerca del metro.", report: report), in: &list, at: at(10, 1))
        XCTAssertEqual(list[0].phase, .ready, "Sin opciones sueltas también está lista")
        XCTAssertFalse(list[0].canHaveMore)
        XCTAssertEqual(Errands.contents(report), "Cuánto cuesta · Qué haría ahora")
        XCTAssertEqual(Errands.alert(list[0]).body, "Conviene cerca del metro.", "El aviso es corto")
        XCTAssertEqual(Errands.message(list[0], now: at(10, 1), calendar: calendar), """
        Ya está tu encargo «Dónde mudarnos». Conviene cerca del metro.

        ## Cuánto cuesta
        - Entre $560.000 y $700.000.

        ## Qué haría ahora
        Visitar dos.
        """)
        list[0].options = [option("a", unsure: true)]
        XCTAssertTrue(Errands.message(list[0], now: at(10, 1), calendar: calendar).hasSuffix("## Opciones\n- [a](https://example.com/a): $10.000 (por confirmar) · Detalle de a"))
        XCTAssertFalse(WebLinks.spelledOut(in: Errands.message(list[0], now: at(10, 1), calendar: calendar)).contains("## "), "Copiado, sin marcas")
        XCTAssertEqual(Errands.written(list[0]), """
        Dónde mudarnos

        Conviene cerca del metro.

        CUÁNTO CUESTA
        - Entre $560.000 y $700.000.

        QUÉ HARÍA AHORA
        Visitar dos.

        OPCIONES
        - a, $10.000 (por confirmar): https://example.com/a

        DE DÓNDE SALIÓ
        - Tienda guia: https://example.com/guia
        """)
        XCTAssertEqual(try JSONDecoder().decode(Errand.self, from: JSONEncoder().encode(list[0])), list[0])
        // Pedirlo de nuevo empieza de cero; una respuesta sin partes no es una investigación.
        Errands.restart(list[0].id, in: &list, now: at(10, 2))
        XCTAssertNil(list[0].report)
        receive(.init(outcome: "found", title: "Dónde mudarnos", report: .init(sections: [])), in: &list, at: at(10, 3))
        XCTAssertEqual(list[0].phase, .nothing)
    }

    func testOnlyWhatCanBeOpenedIsShown() throws {
        var list: [Errand] = []
        Errands.add("Búscame un regalo para Ana", to: &list, now: at(10))
        let bad = Errand.Option(title: "Sin página", detail: "", source: WebSource(title: "Nada", url: "http://example.com"))
        let news = try XCTUnwrap(receive(found([option("cafetera"), bad]), in: &list, at: at(10, 1)))
        XCTAssertEqual(news.options.map(\.title), ["cafetera"])
        XCTAssertEqual(list[0].phase, .ready)
        XCTAssertNil(list[0].attempt)
        XCTAssertFalse(list[0].canHaveMore, "Con una sola respuesta no hay más que pedir")

        var other: [Errand] = []
        Errands.add("Búscame otra cosa", to: &other, now: at(10))
        receive(found([bad]), in: &other, at: at(10, 1))
        XCTAssertEqual(other[0].phase, .nothing)
    }

    func testAnswersFromAnotherTripAreIgnored() {
        var list: [Errand] = []
        Errands.add("Búscame un regalo para Ana", to: &list, now: at(10))
        XCTAssertNil(Errands.receive(found([option("a")]), for: list[0].id, attempt: UUID(), in: &list, now: at(10), calendar: calendar))
        XCTAssertEqual(list[0].phase, .searching)
    }

    func testMoreOptionsGoFirstAndNeverRepeat() throws {
        var list: [Errand] = []
        Errands.add("Búscame un regalo para Ana", to: &list, now: at(10))
        receive(found([option("a"), option("b")]), in: &list, at: at(10, 1))
        XCTAssertTrue(list[0].canHaveMore)
        list[0].seen = true
        Errands.lookForMore(list[0].id, in: &list, now: at(10, 2))
        XCTAssertTrue(list[0].isLookingForMore)
        XCTAssertEqual(list[0].phase, .ready, "Lo que ya trajo sigue a la vista")
        receive(found([option("b"), option("c")]), in: &list, at: at(10, 3))
        XCTAssertEqual(list[0].options.map(\.title), ["c", "a", "b"])
        XCTAssertFalse(list[0].seen)

        Errands.lookForMore(list[0].id, in: &list, now: at(10, 4))
        XCTAssertNil(receive(found([option("a")]), in: &list, at: at(10, 5)))
        XCTAssertEqual(list[0].problem, "No encontré más que sirvan para esto.")
        XCTAssertEqual(list[0].options.count, 3)
    }

    // MARK: Lo que vigila

    func testWatchingLastsUntilItHappens() throws {
        var list: [Errand] = []
        Errands.add("Avísame si cambia la hora del partido", to: &list, now: at(10))
        let watch = Errand.Watch(text: "El partido es a las 18:00", url: "https://example.com/partido")
        receive(found([option("partido", price: nil, date: "2026-03-14", time: "18:00")], watch: watch), in: &list, at: at(10, 1))
        XCTAssertEqual(list[0].watch, watch)
        XCTAssertEqual(calendar.component(.day, from: try XCTUnwrap(list[0].watchUntil)), 14)
        list[0].closed = true
        XCTAssertEqual(Errands.cards(list).count, 0)
        XCTAssertEqual(Errands.watched(list).count, 1)

        Errands.refresh(&list, now: at(20))
        XCTAssertNil(list[0].attempt, "Con la página a mano se mira una vez al día")
        Errands.refresh(&list, now: at(9, day: 11))
        XCTAssertEqual(list[0].attempt?.kind, .check)
        XCTAssertEqual(Errands.lookedAt(list[0], now: at(9, day: 11), calendar: calendar), "Lo estoy revisando ahora")
        XCTAssertNil(receive(.init(outcome: "same", watch: watch), in: &list, at: at(9, 1, day: 11)))
        let looked = NotificationCopy.atClock(at(9, 1, day: 11), timeZone: calendar.timeZone)
        XCTAssertEqual(Errands.lookedAt(list[0], now: at(12, day: 11), calendar: calendar), "Sin cambios. Lo revisé hoy " + looked)
        XCTAssertEqual(Errands.lookedAt(list[0], now: at(1, day: 12), calendar: calendar), "Sin cambios. Lo revisé ayer " + looked)

        Errands.refresh(&list, now: at(9, day: 12))
        XCTAssertNil(receive(.init(outcome: "unclear"), in: &list, at: at(9, day: 12)))
        XCTAssertTrue(Errands.lookedAt(list[0], now: at(9, day: 12), calendar: calendar).hasPrefix("No lo pude comprobar"), "Sin saberlo no se dice que sigue igual")

        Errands.refresh(&list, now: at(9, day: 13))
        let news = try XCTUnwrap(receive(.init(outcome: "changed", summary: "Ahora es a las 20:00.", watch: .init(text: "El partido es a las 20:00", url: watch.url),
                                                source: page("partido", date: "2026-03-14", time: "20:00")), in: &list, at: at(9, 2, day: 13)))
        XCTAssertEqual(news.changed, true)
        XCTAssertEqual(Errands.cards(list).count, 1, "Un cambio vuelve a la portada")
        XCTAssertEqual(Errands.alert(news).title, "Cambió: Un regalo para Ana")
        XCTAssertEqual(list[0].watch?.text, "El partido es a las 20:00")

        list[0].closed = true
        Errands.refresh(&list, now: at(10, day: 16))
        XCTAssertTrue(list.isEmpty, "Ya se jugó: no queda nada que mirar")
    }

    func testOnlyTwoThingsAreWatchedAtOnce() {
        var list: [Errand] = []
        let watch = Errand.Watch(text: "Cuesta $10.000")
        for number in 1...3 {
            Errands.add("Avísame si baja el precio \(number)", to: &list, now: at(10, number))
            let id = list[number - 1].id
            _ = Errands.receive(found([option("a\(number)")], watch: watch), for: id, attempt: list[number - 1].attempt!.id, in: &list, now: at(11), calendar: calendar)
        }
        XCTAssertEqual(list.filter { $0.watch != nil }.count, 2)
        XCTAssertTrue(list[2].problem?.hasPrefix("Ya vigilo 2 cosas") == true)
    }

    func testWhatDoesNotExistYetIsWatchedQuietly() {
        var list: [Errand] = []
        Errands.add("Avísame cuando salgan las entradas", to: &list, now: at(10))
        receive(.init(outcome: "nothing", title: "Las entradas", summary: "Aún no hay fecha.", watch: .init(text: "No hay fecha")), in: &list, at: at(10, 1))
        XCTAssertTrue(list[0].closed && list[0].seen)
        XCTAssertTrue(Errands.lookedAt(list[0], now: at(11), calendar: calendar).hasPrefix("Todavía nada. Lo revisé hoy"))
        XCTAssertTrue(Errands.message(list[0], now: at(11), calendar: calendar).hasSuffix("Lo sigo mirando y te aviso cuando aparezca."))
    }

    // MARK: Si algo falla

    func testWithoutRoomTodayItContinuesTomorrow() {
        var list: [Errand] = []
        Errands.add("Búscame un regalo para Ana", to: &list, now: at(18))
        Errands.fail(.limit("Hoy ya hice 4 encargos tuyos. Mañana puedo hacer más."), for: list[0].id, attempt: list[0].attempt!.id, in: &list, now: at(18, 1), calendar: calendar)
        XCTAssertEqual(list[0].phase, .waiting)
        XCTAssertNil(Errands.next(list))
        let waiting = list[0].attempt?.id
        Errands.refresh(&list, now: at(23, 59))
        XCTAssertEqual(list[0].attempt?.id, waiting)
        Errands.refresh(&list, now: at(0, 5, day: 11))
        XCTAssertEqual(list[0].phase, .searching)
        XCTAssertNotEqual(list[0].attempt?.id, waiting, "Con la misma identidad volvería el mismo «no»")
        XCTAssertNotNil(Errands.next(list))
    }

    func testItTriesAgainOnceAndThenSaysSo() {
        var list: [Errand] = []
        Errands.add("Búscame un regalo para Ana", to: &list, now: at(10))
        let first = list[0].attempt!.id
        Errands.fail(.offline, for: list[0].id, attempt: first, in: &list, now: at(10), calendar: calendar)
        XCTAssertEqual(list[0].attempt?.id, first, "Sin señal es el mismo intento: el servidor pudo haberlo hecho")
        Errands.fail(.failed, for: list[0].id, attempt: first, in: &list, now: at(10), calendar: calendar)
        XCTAssertNotEqual(list[0].attempt?.id, first)
        XCTAssertEqual(list[0].phase, .searching)
        Errands.fail(.failed, for: list[0].id, attempt: list[0].attempt!.id, in: &list, now: at(10), calendar: calendar)
        XCTAssertEqual(list[0].phase, .failed)
        XCTAssertEqual(list[0].problem, "No pude terminarlo. Puedo intentarlo otra vez.")
        // Lo que no se resolvió en dos semanas deja de ocupar lugar.
        Errands.refresh(&list, now: at(10, day: 25))
        XCTAssertTrue(list.isEmpty)
    }

    func testAfterADayTheServerNoLongerRemembersThatTrip() {
        var list: [Errand] = []
        Errands.add("Búscame un regalo para Ana", to: &list, now: at(10))
        let first = list[0].attempt!.id
        Errands.refresh(&list, now: at(20))
        XCTAssertEqual(list[0].attempt?.id, first)
        Errands.refresh(&list, now: at(10, day: 11))
        XCTAssertNotEqual(list[0].attempt?.id, first)
    }

    func testNewErrandsGoBeforeLookingAgain() {
        var list: [Errand] = []
        Errands.add("Avísame si cambia la hora", to: &list, now: at(8))
        list[0].attempt = .init(id: UUID(), kind: .check, since: at(8))
        Errands.add("Búscame un regalo para Ana", to: &list, now: at(9))
        XCTAssertEqual(Errands.next(list)?.id, list[1].id)
    }

    // MARK: Contarlo

    func testTheMessageCarriesThePagesAndTheAssistantOnlyTheNames() throws {
        var list: [Errand] = []
        Errands.add("Búscame un regalo para Ana", to: &list, now: at(10))
        let cup = Errand.Option(title: "Taza [azul]", detail: "Con tapa", price: "$9.990", unsure: true, source: page("taza_(azul)"))
        receive(found([cup, option("Partido", price: nil, date: "2026-03-14", time: "18:00")]), in: &list, at: at(10, 1))
        let said = Errands.message(list[0], now: at(10, 1), calendar: calendar), six = NotificationCopy.atClock(at(18, day: 14), timeZone: calendar.timeZone)
        XCTAssertEqual(said, """
        Ya está tu encargo «Un regalo para Ana». Tres ideas.

        - [Taza azul](https://example.com/taza_%28azul%29): $9.990 (por confirmar) · Con tapa
        - [Partido](https://example.com/Partido): El sábado \(six) · Detalle de Partido
        """)
        XCTAssertFalse(WebLinks.removed(from: said).contains("https"))
        XCTAssertTrue(WebLinks.removed(from: said).contains("- Partido: El sábado"))
        XCTAssertTrue(WebLinks.spelledOut(in: said).contains("Partido (https://example.com/Partido)"))
        XCTAssertEqual(WebLinks.removed(from: "Hola [sin enlace]"), "Hola [sin enlace]")
    }

    func testTheAlertSaysWhatWasFound() {
        var list: [Errand] = []
        Errands.add("Búscame un regalo para Ana", to: &list, now: at(10))
        receive(found([option("a"), option("b")]), in: &list, at: at(10, 1))
        XCTAssertEqual([Errands.alert(list[0]).title, Errands.alert(list[0]).body], ["Un regalo para Ana", "Tres ideas."])
        list[0].outcome = .question
        list[0].summary = "¿Para qué edad?"
        XCTAssertEqual(Errands.alert(list[0]).body, "Me falta un dato para seguir: ¿Para qué edad?")
        XCTAssertNil(Errands.alertTime(list[0], now: at(3), hours: (540, 1320), calendar: calendar), "Lo que pidió recién llega cuando está")
        list[0].changed = true
        XCTAssertEqual(Errands.alertTime(list[0], now: at(3), hours: (540, 1320), calendar: calendar), at(9), "Un cambio visto de madrugada espera")
        XCTAssertEqual(Errands.alertTime(list[0], now: at(23), hours: (540, 1320), calendar: calendar), at(9, day: 11))
        XCTAssertNil(Errands.alertTime(list[0], now: at(15), hours: (540, 1320), calendar: calendar))
    }

    func testWhatIsPromisedInTheConversation() {
        XCTAssertEqual(Errands.promise(["Un regalo para Ana"], canAlert: true), "Me encargo: Un regalo para Ana. Sigue con lo tuyo y te aviso cuando lo tenga.")
        XCTAssertEqual(Errands.promise(["¿Cuánto cuesta un pasaje?"], canAlert: false), "Me encargo: ¿Cuánto cuesta un pasaje? Sigue con lo tuyo y lo dejo en la pestaña Focus.")
        XCTAssertEqual(Errands.promise(["Uno", "Dos"], canAlert: true), "Me encargo de esto:\n• Uno\n• Dos\nSigue con lo tuyo y te aviso cuando los tenga.")
    }

    func testTheAssistantKnowsHowEachOneIsGoing() throws {
        var list: [Errand] = []
        Errands.add("Búscame un regalo para Ana, hasta $20.000", to: &list, now: at(10))
        let line = try XCTUnwrap(Errands.lines(list, now: at(10), calendar: calendar).first)
        XCTAssertEqual(line, "encargo_un_regalo_para_ana_hasta_20_000: Un regalo para Ana, hasta $20.000. Lo estoy buscando.")
        XCTAssertEqual(Errands.named("encargo_un_regalo_para_ana_hasta_20_000", in: list)?.id, list[0].id)
        XCTAssertTrue(Errands.isErrand(key: "Encargo regalo") && !Errands.isErrand(key: "gustos_encargo"))
    }

    func testEachOneHasItsOwnDrawing() {
        func symbol(_ request: String) -> String { Errands.symbol(Errand(request: request, title: request, createdAt: at(10))) }
        XCTAssertEqual(["Un regalo para Ana", "Hoteles baratos en La Serena", "La hora del partido", "Requisitos del pasaporte", "Un gimnasio con piscina",
                        "Compara precios de audífonos", "Quién inventó el teléfono"].map(symbol),
                       ["gift", "airplane", "ticket", "doc.text", "mappin.and.ellipse", "tag", "magnifyingglass"])
    }

    // MARK: Agendarlo

    func testAFixedDateGoesStraightToTheAgenda() throws {
        let errand = Errand(request: "x", title: "El partido", createdAt: at(10), options: [option("Partido", price: nil, date: "2026-03-14", time: "18:00")])
        XCTAssertEqual(Errands.scheduleLabel(errand, now: at(10), calendar: calendar), "Agendar")
        let slot = try XCTUnwrap(Errands.moment(errand.options[0], now: at(10), calendar: calendar))
        XCTAssertEqual(slot, DateInterval(start: at(18, day: 14), duration: 3600))
        let event = Errands.event(errand.options[0], of: errand, at: slot, now: at(10), calendar: calendar)
        XCTAssertEqual([event.title, event.url], ["Partido", "https://example.com/Partido"])
        XCTAssertNil(Errands.moment(errand.options[0], now: at(19, day: 14), calendar: calendar), "Ya pasó")
        XCTAssertNil(Errands.when(errand.options[0], now: at(10, day: 16), calendar: calendar))
    }

    func testABuyGoesToAFreeSlotOnDaysThatAreNotKeptFree() throws {
        let gift = option("Taza", price: "$9.990", unsure: true)
        let errand = Errand(request: "x", title: "Un regalo", createdAt: at(10), options: [gift, option("Libro")])
        XCTAssertEqual(Errands.scheduleLabel(errand, now: at(10), calendar: calendar), "Agendar la compra")
        let days = [
            FreeTime.Day(date: at(0, day: 10), gaps: [.init(start: at(17), end: at(17, 20)), .init(start: at(20), end: at(22))], isKeptFree: false, isWide: false),
            FreeTime.Day(date: at(0, day: 11), gaps: [.init(start: at(8, day: 11), end: at(12, day: 11))], isKeptFree: false, isWide: true),
            FreeTime.Day(date: at(0, day: 12), gaps: [.init(start: at(8, day: 12), end: at(9, 30, day: 12))], isKeptFree: false, isWide: false),
            FreeTime.Day(date: at(0, day: 14), gaps: [.init(start: at(9, day: 14), end: at(21, day: 14))], isKeptFree: true, isWide: true),
        ]
        let slots = Errands.slots(gift, days: days, now: at(16), calendar: calendar)
        XCTAssertEqual(slots.map(\.start), [at(20), at(10, day: 11), at(9, day: 12)])
        XCTAssertEqual(slots.first?.duration, 1800)
        let event = Errands.event(gift, of: errand, at: slots[0], now: at(16), calendar: calendar)
        XCTAssertEqual(event.title, "Comprar taza")
        XCTAssertEqual(["Cafetera italiana de tres tazas", "Audífonos JBL Tune 510", "Samsung Galaxy Buds", "PlayStation 5"].map(Errands.buying),
                       ["Comprar cafetera italiana de tres tazas", "Comprar audífonos JBL Tune 510", "Comprar Samsung Galaxy Buds", "Comprar PlayStation 5"])
        XCTAssertEqual(event.notes, "Precio: $9.990 (por confirmar)\nEncargo: Un regalo")
        // Un arriendo o una investigación también traen precio, y no se compran en un rato libre.
        let flat = option("Departamento de tres piezas", price: "$620.000 al mes")
        var big = Errand(request: "Qué necesito para mudarnos", title: "Mudarnos", createdAt: at(10), options: [flat])
        big.report = .init(sections: [.init(title: "Dónde buscar", text: "Cerca del metro."), .init(title: "Cuánto cuesta", text: "Depende.")])
        for errand in [big] + ["Hoteles baratos en La Serena", "Un depto en arriendo cerca del metro", "¿Dónde puedo arrendar por el verano?"].map({
            Errand(request: $0, title: "Dónde quedarse", createdAt: at(10), options: [flat])
        }) {
            XCTAssertEqual(Errands.scheduleLabel(errand, now: at(10), calendar: calendar), "Agendar un rato")
            XCTAssertEqual(Errands.event(flat, of: errand, at: slots[0], now: at(16), calendar: calendar).title, "Departamento de tres piezas")
        }
        // Con su propio día, solo ese, aunque lo guarde libre.
        let fair = option("Feria", price: nil, date: "2026-03-14")
        XCTAssertEqual(Errands.slots(fair, days: days, now: at(16), calendar: calendar).map(\.start), [at(10, day: 14)])
    }

    func testTheDeskCountsThem() {
        var ready = Errand(request: "x", title: "Un regalo", createdAt: at(10), outcome: .found), going = Errand(request: "y", title: "Otro", createdAt: at(10))
        ready.options = [option("a")]
        going.attempt = .init(id: UUID(), kind: .find, since: at(10))
        func title(_ errands: [Errand], cards: Int = 0) -> String? { FocusDesk.summary(cards: cards, errands: errands, notes: [], follows: false).detail }
        XCTAssertEqual(title([ready]), "Un encargo listo")
        XCTAssertNil(title([ready, going], cards: 2), "Lo que hay que decidir está justo debajo")
        XCTAssertEqual(title([going]), "Busco lo que me pediste. Puedes seguir con lo tuyo.")
        var question = going
        (question.attempt, question.outcome) = (nil, .question)
        XCTAssertEqual(title([question]), "Novedades de tu encargo")
        ready.closed = true
        XCTAssertNotEqual(title([ready]), "Un encargo listo")
        let note = DayNote(id: UUID(), at: at(9), text: "Hola", kind: "idea", status: .unread)
        XCTAssertEqual(FocusDesk.summary(cards: 0, errands: [question], notes: [note], follows: false).detail, "Novedades de tu encargo y un mensaje")
    }

    // MARK: Guardarlos

    func testOldAndNewListsCanBeRead() throws {
        // Un resultado que esta versión no conozca no borra los demás.
        let stored = """
        [{"id":"\(UUID().uuidString)","request":"Un regalo","title":"Un regalo","createdAt":0,"summary":"","options":[],"seen":true,"closed":false,"outcome":"partial"}]
        """
        let read = try JSONDecoder().decode([Errand].self, from: Data(stored.utf8))
        XCTAssertEqual(read.first?.outcome, .nothing)
        var full = read[0]
        full.options = [option("a", date: "2026-03-14")]
        full.watch = .init(text: "x", search: "y", url: "https://example.com")
        XCTAssertEqual(try JSONDecoder().decode(Errand.self, from: JSONEncoder().encode(full)), full)
    }

    // MARK: En la app

    private func makeStore(_ answers: @escaping (NovaService.ErrandRequest) async throws -> Errand.Answer) -> FocusDataStore {
        let transport = FocusSyncTransport(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                           deleteEvent: { _, _ in }, deleteTask: { _, _ in })
        return FocusDataStore(syncTransport: transport, restoreAccount: false, schedulesNotifications: false, errandTransport: answers)
    }

    /// El permiso para usar la IA es de cada cuenta: se da al entrar y se quita al salir.
    private func signIn(_ store: FocusDataStore, token: String = "test-only", as account: UUID = UUID()) {
        store.applyAuthChange(accessToken: token, userId: account)
        NovaAIConsent.grant()
        addTeardownBlock { @MainActor in
            NovaAIConsent.revoke()
            store.applyAuthChange(accessToken: nil, userId: nil)
        }
    }

    private func until(_ what: String, _ condition: @escaping () -> Bool) async {
        for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(condition(), what)
    }

    /// Le agrega un dato al que ya va en camino: lo que traiga el pedido anterior ya no sirve.
    func testAddingSomethingToAnErrandOnItsWay() async throws {
        var asked: [String] = []
        let store = makeStore { [self] request in
            asked.append(request.errand.request)
            if asked.count == 1 { try await Task.sleep(for: .seconds(30)) }
            return found([option("hotel")])
        }
        signIn(store)
        let errand = try XCTUnwrap(store.takeErrand("Hoteles en La Serena"))
        await until("Empieza") { asked.count == 1 }
        store.repeatErrand(errand.id, as: "Hoteles en La Serena del 10 al 14 de febrero")
        await until("Sigue con lo nuevo") { store.errands.first?.phase == .ready }
        XCTAssertEqual(asked, ["Hoteles en La Serena", "Hoteles en La Serena del 10 al 14 de febrero"])
        XCTAssertEqual(store.errands.count, 1)
    }

    /// Contestar en la tarjeta también contesta en la conversación: si no, ahí seguía la pregunta y lo que trajo no se contaba.
    func testAnsweringOnTheCardAlsoAnswersInTheConversation() async throws {
        let store = makeStore { [self] request in
            guard request.errand.request.contains("centro") else {
                return Errand.Answer(outcome: "question", title: "Un gimnasio", summary: "¿En qué comuna lo buscas?")
            }
            return found([option("sede")])
        }
        signIn(store)
        let errand = try XCTUnwrap(store.takeErrand("Búscame un gimnasio"))
        await until("Pregunta") { store.novaMessages.last?.content.hasSuffix("¿En qué comuna lo buscas?") == true }
        store.answerErrand(errand.id, with: "En el centro ")
        await until("Lo cuenta") { store.novaMessages.last?.content.hasPrefix("Ya está tu encargo") == true }
        XCTAssertEqual(store.novaMessages.suffix(3).map(\.role), [.nova, .user, .nova])
        XCTAssertEqual(store.novaMessages.dropLast().last?.content, "En el centro")
    }

    func testAnErrandIsDoneToldAndCanBeUndone() async throws {
        var asked: [NovaService.ErrandRequest] = []
        let store = makeStore { [self] request in
            asked.append(request)
            return found([option("cafetera"), option("molinillo")])
        }
        signIn(store)
        let errand = try XCTUnwrap(store.takeErrand("Búscame un regalo para Ana"))
        XCTAssertEqual(store.errands.first?.phase, .searching)
        await until("Llega solo") { store.errands.first?.phase == .ready }
        XCTAssertEqual(asked.count, 1)
        XCTAssertEqual(asked[0].accessToken, "test-only")
        XCTAssertEqual(store.unseenErrands, 1)
        let message = try XCTUnwrap(store.novaMessages.last)
        XCTAssertTrue(store.isErrand(message.id))
        XCTAssertTrue(message.content.contains("[cafetera](https://example.com/cafetera)"))
        store.deskSight = .desk
        XCTAssertEqual(store.unseenErrands, 1, "La portada solo dice que llegó")
        store.deskSight = .errands
        XCTAssertEqual(store.unseenErrands, 0)

        XCTAssertTrue(store.scheduleErrand(store.errands[0].options[0], of: store.errands[0], at: DateInterval(start: Date().addingTimeInterval(86_400), duration: 1800)))
        XCTAssertEqual(store.events.map(\.title), ["Comprar cafetera"])
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertTrue(store.events.isEmpty)

        store.closeErrand(errand.id)
        XCTAssertTrue(store.errands.isEmpty)
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.errands.first?.options.count, 2)
    }

    func testWithoutSignalItWaitsAndInsists() async throws {
        let pauses = FocusDataStore.errandPauses
        FocusDataStore.errandPauses = [0.01]
        defer { FocusDataStore.errandPauses = pauses }
        var tries: [UUID] = []
        let store = makeStore { [self] request in
            tries.append(request.attempt.id)
            if tries.count < 3 { throw tries.count == 1 ? ErrandProblem.offline : .busy }
            return found([option("a"), option("b")])
        }
        signIn(store)
        store.takeErrand("Búscame un regalo para Ana")
        await until("Insiste hasta traerlo") { store.errands.first?.phase == .ready }
        XCTAssertEqual(tries.count, 3)
        XCTAssertEqual(Set(tries).count, 1, "Siempre el mismo intento, para que el servidor no lo haga dos veces")
        XCTAssertFalse(store.errandsOffline)
    }

    func testAnExpiredPermissionIsRenewedOnce() async throws {
        var tokens: [String] = []
        let store = makeStore { [self] request in
            tokens.append(request.accessToken)
            if request.accessToken == "vencido" { throw ErrandProblem.signIn }
            return found([option("a"), option("b")])
        }
        store.renewAccessToken = { _ in "nuevo" }
        signIn(store, token: "vencido")
        store.takeErrand("Búscame un regalo para Ana")
        await until("Sigue con el permiso nuevo") { store.errands.first?.phase == .ready }
        XCTAssertEqual(tokens, ["vencido", "nuevo"])
    }

    func testEachAccountKeepsItsOwn() async throws {
        let store = makeStore { _ in try await Task.sleep(for: .seconds(60)); throw ErrandProblem.offline }
        let ana = UUID(), leo = UUID()
        signIn(store, as: leo)
        signIn(store, as: ana)
        store.takeErrand("Búscame un regalo para Ana")
        signIn(store, as: leo)
        XCTAssertTrue(store.errands.isEmpty)
        signIn(store, as: ana)
        XCTAssertEqual(store.errands.map(\.title), ["Un regalo para Ana"])
    }

    /// Cancelar mientras busca: lo que llegue después no revive nada.
    func testClosingWhileItIsSearching() async throws {
        let store = makeStore { [self] _ in
            try? await Task.sleep(for: .milliseconds(120))
            return found([option("a"), option("b")])
        }
        signIn(store)
        let errand = try XCTUnwrap(store.takeErrand("Búscame un regalo para Ana"))
        XCTAssertEqual(store.closeErrand(errand.id), "Cancelé «Un regalo para Ana».")
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(store.errands.isEmpty)
        XCTAssertTrue(store.novaMessages.isEmpty)
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        await until("Deshacer lo retoma") { store.errands.first?.phase == .ready }
    }

    /// La barra mientras busca: la mueve el iPhone, siempre a la misma velocidad, y una vuelta termina justo donde empieza la otra.
    func testTheWorkingBarFlowsWithoutStoppingOrJumping() throws {
        let track = FlowingLight.Track(frame: CGRect(x: 0, y: 0, width: 300, height: 4))
        track.layoutIfNeeded()
        let flow = try XCTUnwrap(track.lights.animation(forKey: "flow") as? CABasicAnimation)
        XCTAssertEqual(flow.repeatCount, .infinity)
        XCTAssertNil(flow.timingFunction, "Sin frenar en las puntas")
        XCTAssertFalse(flow.isRemovedOnCompletion, "Sigue al volver a Focus")
        let width = track.lights.bounds.width, stops = try XCTUnwrap(track.lights.locations).map(\.doubleValue)
        XCTAssertEqual(try XCTUnwrap(flow.toValue as? Double), width / 2, accuracy: 0.01)
        XCTAssertEqual(track.lights.frame.minX, -width / 2, accuracy: 0.01)
        for index in 0..<4 { XCTAssertEqual(stops[index] + 0.5, stops[index + 4], accuracy: 0.0001, "Las dos luces son iguales") }
        XCTAssertLessThan((stops[4] - stops[3]) * width, track.bounds.width, "Nunca queda la barra vacía")
        track.isStill = true
        XCTAssertNil(track.lights.animation(forKey: "flow"), "Con «Reducir movimiento» se queda quieta")
        XCTAssertEqual(track.lights.frame, track.bounds)
    }
}
