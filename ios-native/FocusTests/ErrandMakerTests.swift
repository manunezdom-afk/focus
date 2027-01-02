import XCTest
@testable import Focus

/// Un encargo que se arma tocando: la frase se lee bien con cualquier mezcla de respuestas, y lo que Focus ya sabe no se pregunta.
final class ErrandMakerTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        return calendar
    }()
    /// 2 de enero de 2027.
    private var now: Date { calendar.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 11))! }

    private func known(_ change: (inout ErrandMaker.Known) -> Void = { _ in }) -> ErrandMaker.Known {
        var known = ErrandMaker.Known()
        known.region = "CL"
        known.calendar = calendar
        change(&known)
        return known
    }

    private func choose(_ maker: inout ErrandMaker, _ labels: String..., line: UInt = #line) {
        for label in labels {
            guard let choice = maker.question?.choices.first(where: { $0.label == label }) else {
                return XCTFail("No se ofrece «\(label)» en «\(maker.question?.text ?? "nada")»: \(maker.question?.choices.map(\.label) ?? [])", line: line)
            }
            maker.take(choice)
        }
    }

    func testAGiftIsToldByTapping() {
        var maker = ErrandMaker(.gift, known: known())
        XCTAssertEqual(maker.question?.text, "¿Para quién es?")
        XCTAssertFalse(maker.isReady, "Sin saber para quién no hay qué buscar")
        XCTAssertEqual(maker.pieces.map(\.text), ["Búscame", "un", "regalo", "para", "quién"], "Una cosa a la vez: la frase crece con cada respuesta")
        choose(&maker, "Mi mamá")
        XCTAssertTrue(maker.isReady, "Con eso ya se puede encargar")
        XCTAssertEqual(maker.request, "Búscame un regalo para mi mamá.")
        XCTAssertEqual(maker.lines.map { $0.map(\.text).joined(separator: " ") }, ["Búscame un regalo para mi mamá", "a quien le gusta qué le gusta"])
        choose(&maker, "El café", "Leer", "La música")
        XCTAssertEqual(maker.question?.id, "likes", "Puede elegir varias antes de seguir")
        choose(&maker, "La música")
        XCTAssertEqual(maker.request, "Búscame un regalo para mi mamá, a quien le gusta el café y leer.", "Al tocarla otra vez, sale")
        maker.next()
        XCTAssertEqual(maker.question?.choices.map(\.label), ["Hasta $10.000", "Hasta $20.000", "Hasta $40.000", "Hasta $80.000", "Da lo mismo"])
        choose(&maker, "Hasta $20.000", "Sin apuro")
        XCTAssertNil(maker.question)
        XCTAssertEqual(maker.request, "Búscame un regalo para mi mamá, a quien le gusta el café y leer, hasta $20.000.")
        XCTAssertEqual(maker.pieces.map { $0.text + $0.tail }.joined(separator: " ") + ".", maker.request, "Se manda lo mismo que se lee")
    }

    /// El cumpleaños que viene ya dice para quién, qué le gusta y para cuándo.
    func testWhatFocusKnowsIsNotAsked() {
        let ana = Birthday(name: "Ana", month: 1, day: 14, year: nil, relation: "hermana", likes: "Le gusta el café y las plantas.")
        let mum = Birthday(name: "Mamá", month: 1, day: 20, year: nil, relation: "mamá", likes: nil)
        let far = Birthday(name: "Leo", month: 9, day: 3, year: nil, relation: nil, likes: "Los autos a escala")
        var maker = ErrandMaker(.gift, known: known { $0.birthdays = Birthdays.upcoming([far, mum, ana], now: now, calendar: calendar) })
        XCTAssertEqual(maker.question?.choices.prefix(4).map(\.label), ["Ana", "Mi mamá", "Leo", "Mi papá"], "Quien cumple antes va primero, y «Mi mamá» no se repite")
        XCTAssertEqual(maker.question?.choices.first?.note, "Cumple en 12 días")
        maker.begin(with: "Ana")
        XCTAssertEqual(maker.request, "Búscame un regalo para mi hermana Ana, a quien le gusta el café y las plantas, antes del 14 de enero.")
        XCTAssertEqual(maker.question?.id, "budget", "Solo falta cuánto")
        // Cambia de persona: lo de Ana no queda puesto.
        maker.open("who")
        choose(&maker, "Mi mamá")
        XCTAssertEqual(maker.request, "Búscame un regalo para mi mamá, antes del 20 de enero.")
        XCTAssertEqual(maker.question?.id, "likes")
        maker.open("who")
        choose(&maker, "Leo")
        XCTAssertEqual(maker.request, "Búscame un regalo para Leo, a quien le gustan los autos a escala.", "Su cumpleaños está lejos: la fecha no se pone sola")
        XCTAssertEqual(maker.question?.id, "budget")
    }

    /// Lo que la persona contestó no se pierde al cambiar otra respuesta.
    func testHerOwnAnswersStay() {
        let ana = Birthday(name: "Ana", month: 1, day: 14, year: nil, relation: nil, likes: "el café")
        var maker = ErrandMaker(.gift, known: known { $0.birthdays = Birthdays.upcoming([ana], now: now, calendar: calendar) })
        choose(&maker, "Mi papá", "Cocinar")
        maker.next()
        choose(&maker, "Hasta $40.000")
        maker.open("who")
        choose(&maker, "Ana")
        XCTAssertEqual(maker.request, "Búscame un regalo para Ana, a quien le gusta cocinar, hasta $40.000, antes del 14 de enero.")
        XCTAssertNil(maker.question, "No se vuelve a preguntar lo ya contestado")
    }

    func testEveryIdeaReadsLikeASentence() {
        func told(_ idea: ErrandMaker.Idea, _ steps: [[String]], _ change: (inout ErrandMaker.Known) -> Void = { _ in }, line: UInt = #line) -> String {
            var maker = ErrandMaker(idea, known: known(change))
            for step in steps {
                for label in step { choose(&maker, label, line: line) }
                if maker.question?.takesMany == true, maker.answers[maker.current ?? ""]?.isEmpty == false { maker.next() }
            }
            XCTAssertNil(maker.question, "\(idea): falta \(maker.question?.text ?? "")", line: line)
            XCTAssertEqual(maker.pieces.map { $0.text + $0.tail }.joined(separator: " ") + ".", maker.request, line: line)
            return maker.request
        }
        XCTAssertEqual(told(.prices, [["Audífonos"], ["El precio", "La garantía"], ["Hasta $100.000"]]), "Compara precios de audífonos, fijándote en el precio y la garantía, hasta $100.000.")
        XCTAssertEqual(told(.eat, [["Sushi"], ["Dos"], ["Este fin de semana"]]) { $0.city = "Valparaíso" }, "Busca dónde comer sushi, para dos, este fin de semana, en Valparaíso.")
        XCTAssertEqual(told(.outing, [["Este fin de semana"], ["Con niños"], ["Al aire libre", "Que sea gratis"]]) { $0.city = "La Serena" },
                       "Búscame algo que hacer este fin de semana, con niños, al aire libre y que sea gratis, en La Serena.")
        XCTAssertEqual(told(.trip, [["La playa"], ["En vacaciones"], ["Hasta $500.000"], ["Pasajes", "Dónde alojar"]]), "Búscame un viaje a la playa, en vacaciones, hasta $500.000: pasajes y dónde alojar.")
        XCTAssertEqual(told(.fix, [["Un electricista"], ["Que cobre poco", "Que pueda venir hoy"]]) { $0.city = "Valdivia" }, "Busca un electricista, que cobre poco y que pueda venir hoy, en Valdivia.")
        XCTAssertEqual(told(.paperwork, [["Renovar el pasaporte"], ["Por internet"], ["Qué papeles piden", "Cuánto cuesta", "Cuánto demora"]]),
                       "Averigua qué necesito para renovar el pasaporte, por internet: qué papeles piden, cuánto cuesta y cuánto demora.")
        XCTAssertEqual(told(.watch, [["Baja un precio"], ["Una lavadora"]]) { $0.things = ["Una lavadora"] }, "Avísame si baja el precio de una lavadora.")
        XCTAssertEqual(told(.watch, [["Salen entradas"], ["Festival de Jazz"]]) { $0.topics = ["Festival de Jazz"] }, "Avísame si salen entradas para Festival de Jazz.")
    }

    /// El precio es de una cosa y las entradas, de algo que sigue: no se ofrece lo que no calza.
    func testWhatIsWatchedFitsItsQuestion() {
        let all = known { $0.topics = ["Festival de Jazz"]; $0.things = ["Una lavadora"]; $0.found = ["Cafetera italiana"] }
        var maker = ErrandMaker(.watch, known: all)
        choose(&maker, "Baja un precio")
        XCTAssertEqual(maker.question?.choices.map(\.label), ["Cafetera italiana", "Una lavadora"])
        maker.open("what")
        choose(&maker, "Salen entradas")
        XCTAssertEqual(maker.question?.choices.map(\.label), ["Festival de Jazz"])
        maker.open("what")
        choose(&maker, "Abren inscripciones")
        XCTAssertEqual(maker.question?.choices, [], "Eso solo lo sabe la persona: se dice")
        XCTAssertFalse(maker.isReady)
        maker.take(own: "el taller de cerámica.")
        XCTAssertEqual(maker.request, "Avísame si abren las inscripciones del taller de cerámica.")
    }

    func testHerOwnWordsFitInTheSentence() {
        func own(_ idea: ErrandMaker.Idea, _ text: String, at question: String? = nil) -> String {
            var maker = ErrandMaker(idea, known: known())
            if let question { maker.open(question) }
            maker.take(own: text)
            return maker.request
        }
        XCTAssertEqual(own(.gift, "Pía"), "Búscame un regalo para Pía.")
        XCTAssertEqual(own(.gift, "Inés"), "Búscame un regalo para Inés.", "Un nombre no pierde su mayúscula")
        XCTAssertEqual(own(.gift, "  Mi profesora de piano. "), "Búscame un regalo para mi profesora de piano.")
        XCTAssertEqual(own(.gift, "Navidad", at: "when"), "Búscame un regalo, para Navidad.")
        XCTAssertEqual(own(.gift, "20 de febrero", at: "when"), "Búscame un regalo, para el 20 de febrero.")
        XCTAssertEqual(own(.prices, "Audífonos con cable"), "Compara precios de audífonos con cable.")
        XCTAssertEqual(own(.prices, "MacBook Air"), "Compara precios de MacBook Air.")
        XCTAssertEqual(own(.prices, "El juego nuevo de mesa"), "Compara precios del juego nuevo de mesa.")
        XCTAssertEqual(own(.outing, "14 de febrero"), "Búscame algo que hacer el 14 de febrero.")
        XCTAssertEqual(own(.outing, "El viernes"), "Búscame algo que hacer el viernes.")
        XCTAssertEqual(own(.outing, "Año Nuevo"), "Búscame algo que hacer en Año Nuevo.")
        XCTAssertEqual(own(.trip, "El sur"), "Búscame un viaje al sur.")
        XCTAssertEqual(own(.trip, "Valdivia"), "Búscame un viaje a Valdivia.")
        XCTAssertEqual(own(.paperwork, "Arrendar un departamento"), "Averigua qué necesito para arrendar un departamento.")
        var maker = ErrandMaker(.eat, known: known())
        choose(&maker, "Pizza")
        maker.open("place")
        maker.take(own: "el centro")
        XCTAssertEqual(maker.request, "Busca dónde comer pizza, en el centro.")
        maker.open("place")
        maker.take(own: "Cerca de la estación")
        XCTAssertEqual(maker.request, "Busca dónde comer pizza, cerca de la estación.")
        maker.open("place")
        maker.take(own: "   ")
        XCTAssertEqual(maker.question?.id, "place", "Sin decir nada, sigue esperando")
    }

    /// Comer o salir es en alguna parte: «por internet» no es una respuesta. Y si Focus ya sabe su ciudad, no la pregunta.
    func testThePlaceMakesSense() {
        for idea in [ErrandMaker.Idea.eat, .outing, .fix] {
            var maker = ErrandMaker(idea, known: known())
            maker.open("place")
            XCTAssertEqual(maker.question?.choices, [.here], "\(idea)")
            maker.take(.city("Valdivia, Chile"))
            XCTAssertTrue(maker.request.hasSuffix(", en Valdivia, Chile.") || maker.request.hasSuffix(" en Valdivia, Chile."), maker.request)
            XCTAssertEqual(ErrandMaker(idea, known: known { $0.city = "Valdivia" }).answers["place"]?.map(\.said), ["en Valdivia"], "\(idea)")
        }
        var maker = ErrandMaker(.paperwork, known: known())
        maker.open("place")
        XCTAssertEqual(maker.question?.choices.map(\.label), ["Donde estoy ahora", "Por internet", "Donde sea"])
    }

    func testWhatIsSeenIsWhatIsRead() {
        var maker = ErrandMaker(.trip, known: known())
        XCTAssertEqual(maker.reading, "Búscame un viaje a dónde")
        choose(&maker, "La playa")
        XCTAssertEqual(maker.reading, "Búscame un viaje a la playa, cuándo")
    }

    func testWhatWasSkippedCanBeAddedLater() {
        var maker = ErrandMaker(.prices, known: known())
        choose(&maker, "Una silla", "Todo un poco", "Da lo mismo")
        XCTAssertNil(maker.question)
        XCTAssertEqual(maker.request, "Compara precios de una silla.", "Lo que da lo mismo no se nombra")
        XCTAssertEqual(maker.skipped.map(\.id), ["matters", "budget"])
        maker.open("budget")
        choose(&maker, "Hasta $50.000")
        XCTAssertNil(maker.question, "Y no se vuelve a preguntar lo demás")
        XCTAssertEqual(maker.request, "Compara precios de una silla, hasta $50.000.")
        XCTAssertEqual(maker.skipped.map(\.id), ["matters"])
    }

    /// Un monto redondo en cada país, escrito como ahí se escribe.
    func testAmountsAreWrittenLikeInEachCountry() {
        func first(_ region: String) -> String { ErrandMaker.amounts([1, 2], region: region).map(\.label).joined(separator: " · ") }
        XCTAssertEqual(first("CL"), "Hasta $10.000 · Hasta $20.000")
        XCTAssertEqual(first("CO"), "Hasta $ 50.000 · Hasta $ 100.000")
        XCTAssertTrue(first("PE").contains("50"), first("PE"))
        XCTAssertTrue(first("MX").contains("250") && first("MX").contains("500"), first("MX"))
        XCTAssertTrue(first("ES").contains("25") && first("ES").contains("€"), first("ES"))
        XCTAssertTrue(first("ZZ").contains("25"), first("ZZ"))
    }

    func testWhatIsOnHerListIsOffered() {
        XCTAssertEqual(ErrandMaker.thing(in: "Comprar una lavadora"), "Una lavadora")
        XCTAssertEqual(ErrandMaker.thing(in: "cotizar neumáticos para el viaje"), "Neumáticos")
        XCTAssertEqual(ErrandMaker.thing(in: "Comprarme zapatillas antes del lunes"), "Zapatillas")
        for title in ["Comprar pan", "Comprar leche y huevos", "Comprar cosas", "Llamar a Ana", "Comprar regalo de Pía", "Comprar", "Ir al supermercado"] { XCTAssertNil(ErrandMaker.thing(in: title), title) }
        let maker = ErrandMaker(.prices, known: known { $0.things = ["Una bicicleta", "Neumáticos"] })
        XCTAssertEqual(maker.question?.choices.prefix(3).map(\.label), ["Una bicicleta", "Neumáticos", "Audífonos"])
        XCTAssertEqual(maker.question?.choices.filter { $0.label == "Una bicicleta" }.count, 1, "No se ofrece dos veces")
    }

    /// Lo que Focus pregunta se contesta con un toque cuando se puede. Si solo lo sabe la persona, no se ofrece nada inventado.
    func testTheMissingDetailHasAnswersToTap() {
        func replies(_ question: String, _ change: (inout ErrandMaker.Known) -> Void = { _ in }) -> [String] { ErrandMaker.replies(to: question, known: known(change)).map(\.label) }
        XCTAssertEqual(replies("¿En qué comuna lo busco?") { $0.city = "Valdivia" }, ["En Valdivia", "Donde sea"])
        XCTAssertEqual(replies("¿Lo busco en una tienda de tu ciudad o por internet?") { $0.city = "Valdivia" }, ["En Valdivia", "Por internet", "Donde sea"])
        XCTAssertEqual(replies("¿Cuál es tu presupuesto?").first, "Hasta $10.000")
        XCTAssertEqual(replies("¿Para cuántas personas?"), ["Una", "Dos", "Cuatro", "Más de cuatro"])
        XCTAssertEqual(replies("¿Qué edad tiene?").count, 4)
        XCTAssertEqual(replies("¿Para qué fechas sería?").first, "Hoy")
        XCTAssertTrue(replies("¿Para quién es el regalo?").contains("Mi mamá"))
        XCTAssertEqual(replies("¿Cómo se llama el curso?"), [])
        XCTAssertEqual(replies("¿En qué ciudad lo busco?").first, "Donde estoy ahora", "Sin saber su ciudad, se la pregunta al iPhone")
    }

    /// Donde caben varias respuestas, lo que se dijo con palabras queda a la vista, marcado: se puede sacar, y siempre hay con qué terminar.
    func testWhatWasSaidCanBeTakenBack() throws {
        for known in [[], [ErrandMaker.Choice("Leo")]] {
            var maker = ErrandMaker("Me deben $13.200", [.init(id: "who", text: "¿Quiénes?", blank: "quiénes", mark: ":", choices: known, takesMany: true, isNeeded: true, own: "Otra persona", takesName: true)])
            let question = try XCTUnwrap(maker.question)
            XCTAssertEqual(maker.options(of: question), known)
            XCTAssertFalse(maker.isReady)
            maker.take(own: "Ana y Diego")
            XCTAssertEqual(maker.options(of: question).map(\.label), known.map(\.label) + ["Ana y Diego"])
            XCTAssertEqual(maker.said("who"), "Ana y Diego")
            XCTAssertTrue(maker.isReady)
            maker.take(try XCTUnwrap(maker.options(of: question).last))
            XCTAssertEqual(maker.options(of: question), known)
            XCTAssertFalse(maker.isReady)
        }
        // Donde cabe una sola, lo que dijo ya está en la frase.
        var gift = ErrandMaker(.gift)
        gift.take(own: "mi vecina")
        gift.open("who")
        XCTAssertFalse(gift.options(of: try XCTUnwrap(gift.question)).contains { $0.label == "mi vecina" })
    }

    func testAListIsSaidLikeAPerson() {
        XCTAssertEqual(ErrandMaker.joined(["cine"]), "cine")
        XCTAssertEqual(ErrandMaker.joined(["el café", "la música", "leer"]), "el café, la música y leer")
        XCTAssertEqual(ErrandMaker.joined(["cocinar", "ir a la playa"]), "cocinar e ir a la playa")
        XCTAssertEqual(ErrandMaker.joined(["agua", "hielo"]), "agua y hielo")
    }
}
