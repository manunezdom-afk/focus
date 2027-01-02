import XCTest
@testable import Focus

/// «Ayudas»: dónde dejó algo, el auto, las compras, lo que le deben y el rato que tiene. Todo se resuelve en el iPhone.
final class HandyPhraseTests: XCTestCase {
    func testWhereSomethingIs() {
        for (text, what, place) in [
            ("Dejé las llaves en el bolso", "las llaves", "en el bolso"), ("guardé el pasaporte en el cajón de la pieza", "el pasaporte", "en el cajón de la pieza"),
            ("puse mis lentes sobre el refrigerador", "tus lentes", "sobre el refrigerador"), ("escondí los regalos detrás del sofá", "los regalos", "detrás del sofá"),
            ("ayer guardé la boleta dentro del libro azul", "la boleta", "dentro del libro azul"), ("Focus, dejé en el cajón las llaves", "las llaves", "en el cajón"),
        ] { XCTAssertEqual(HandyAsk(text), .left(what, place, isSure: true), text) }
        XCTAssertEqual(HandyAsk("El pasaporte está en el cajón"), .left("El pasaporte", "en el cajón", isSure: false), "Solo vale si ya se sabía de él")
        for (text, what) in [("¿Dónde dejé las llaves?", "las llaves"), ("no encuentro mis lentes", "mis lentes"), ("donde está el pasaporte", "el pasaporte")] {
            XCTAssertEqual(HandyAsk(text), .find(what), text)
        }
    }

    func testTheCar() {
        for (text, note) in [("Estacioné aquí", nil), ("acabo de estacionar", nil), ("guarda dónde estacioné", nil), ("dejé la bici aquí", nil), ("me estacioné en el piso menos 2", "Piso −2"),
                             ("estacioné en el -3", "Piso −3"), ("la camioneta quedó en el subterráneo 3", "Piso −3"), ("estacioné E14", "E14"), ("Estacioné frente al banco", "Frente al banco")] as [(String, String?)] {
            XCTAssertEqual(HandyAsk(text), .parked(note, isHere: true), text)
        }
        XCTAssertEqual(HandyAsk("dejé el auto en el taller"), .parked("En el taller", isHere: false), "Puede decirlo desde la casa: no es donde está ahora")
        for text in ["¿Dónde estacioné?", "¿dónde dejé el auto?", "no encuentro mi auto"] { XCTAssertEqual(HandyAsk(text), .whereCar, text) }
        for text in ["llévame al auto", "quiero volver al auto"] { XCTAssertEqual(HandyAsk(text), .toCar, text) }
        XCTAssertEqual(HandyAsk("ya encontré el auto"), .foundCar)
    }

    func testShopping() {
        for (text, said) in [("agrega leche, pan y tomates a las compras", "leche, pan y tomates"), ("anota 2 kilos de tomates en la lista del súper", "2 kilos de tomates"),
                             ("agrega a la lista de compras pan y queso", "pan y queso"), ("se acabó el café", "el café"), ("falta papel higiénico", "papel higiénico"), ("pon leche en la lista", "leche")] {
            XCTAssertEqual(HandyAsk(text), .buy(said), text)
        }
        for text in ["qué tengo que comprar", "muéstrame la lista de compras", "estoy en el supermercado"] { XCTAssertEqual(HandyAsk(text), .list, text) }
        XCTAssertEqual(HandyAsk("terminé las compras"), .doneShopping)
        XCTAssertEqual(HandyAsk("saca el pan de la lista"), .unlist("el pan"))
        XCTAssertEqual(HandyAsk("ya compré la leche"), .bought("la leche"))
        XCTAssertEqual(HandyAsk("vacía la lista de compras"), .clearList)
    }

    func testLoans() {
        for (text, who, what, isMine) in [
            ("Ana me debe 10.000", "Ana", "10.000", false), ("le presté a Ana un libro", "Ana", "un libro", false), ("le presté 5 mil a Ana", "Ana", "5 mil", false), ("le presté mi chaqueta a Pía", "Pía", "mi chaqueta", false),
            ("mi hermana me debe un libro", "tu hermana", "un libro", false), ("le debo 5 mil a Diego", "Diego", "5 mil", true), ("Nico me prestó su cargador", "Nico", "su cargador", true),
        ] { XCTAssertEqual(HandyAsk(text), .owed(who: who, what: what, isMine: isMine), text) }
        XCTAssertEqual(HandyAsk("¿quién me debe?"), .owing(who: nil, isMine: false))
        XCTAssertEqual(HandyAsk("¿cuánto me debe Ana?"), .owing(who: "Ana", isMine: false))
        XCTAssertEqual(HandyAsk("¿qué le debo a Diego?"), .owing(who: "Diego", isMine: true))
        XCTAssertEqual(HandyAsk("Ana me pagó"), .paid(who: "Ana", what: "plata", isMine: false), "Pagar es plata")
        XCTAssertEqual(HandyAsk("Ana me devolvió el libro"), .paid(who: "Ana", what: "el libro", isMine: false))
        XCTAssertEqual(HandyAsk("Ana ya me devolvió"), .paid(who: "Ana", what: nil, isMine: false))
    }

    func testAWhile() {
        for (text, minutes) in [("tengo 20 minutos", 20), ("tengo media hora libre", 30), ("Tengo 20 minutos, ¿qué hago?", 20), ("¿qué alcanzo a hacer en 20 minutos?", 20), ("tengo hora y media libre", 90), ("tengo un rato", nil)] as [(String, Int?)] {
            XCTAssertEqual(HandyAsk(text), .spare(minutes), text)
        }
    }

    /// Lo que se parece y no es: lo conversa el asistente, como siempre.
    func testEverythingElseIsConversation() {
        for text in [
            "dejé de fumar en enero", "dejé a los niños en el colegio", "puse la reunión en la tarde", "metí la pata en la reunión", "dejé el celular en silencio", "puse la alarma en las 7",
            "metí un gol en la final", "puse atención en clases", "dejé mi trabajo en el banco", "dejé un mensaje en el buzón", "el auto está sucio", "el auto está en pana", "dejé el auto cargando",
            "estacionar el auto en el taller a las 5", "dejé el auto en el taller a las 5", "estacioné rápido", "el auto está en buen estado", "tengo una hora libre mañana", "pon música en la fiesta",
            "me falta estudiar historia", "falta una semana", "faltan 20 minutos", "se acabó la reunión", "mañana compro pan", "comprar pan", "¿dónde es la reunión?", "Ana me debe llamar", "Ana me debe una explicación",
            "tengo dentista a las 5", "dejé las llaves en el bolso y agenda yoga a las 8\nmañana",
        ] {
            let found = HandyAsk(text)
            if case .find? = found { continue }
            XCTAssertNil(found, "\(text) → \(String(describing: found))")
        }
    }

    func testAListIsSplitAsItIsSaid() {
        func read(_ text: String) -> [String] { ShoppingWords.items(in: text).map { item in item.name + (item.amount.map { " · \($0)" } ?? "") } }
        XCTAssertEqual(read("leche, pan y dos kilos de tomates"), ["Leche", "Pan", "Tomates · 2 kilos"])
        XCTAssertEqual(read("leche pan queso"), ["Leche", "Pan", "Queso"], "Dictado no trae comas")
        XCTAssertEqual(read("una docena de huevos, tres yogures y medio kilo de queso"), ["Huevos · una docena", "Yogures · 3", "Queso · medio kilo"])
        XCTAssertEqual(read("pan de molde y jugo de naranja"), ["Pan de molde", "Jugo de naranja"])
        XCTAssertEqual([Aisle(of: "Tomates"), Aisle(of: "Leche"), Aisle(of: "Pan integral"), Aisle(of: "Detergente"), Aisle(of: "Helado")], [.produce, .dairy, .bakery, .cleaning, .frozen])
    }

    func testMoneyAsItIsWrittenThere() {
        XCTAssertEqual(Handy.money("diez lucas", region: "CL"), "$10.000")
        XCTAssertEqual(Handy.money("5 mil", region: "CL"), "$5.000")
        XCTAssertNil(Handy.money("un libro", region: "CL"))
        XCTAssertEqual(Handy.owed("5000 por el almuerzo", region: "CL"), "$5.000 por el almuerzo")
        let now = Date()
        XCTAssertEqual(Handy.reminder(for: .init(who: "Ana Soto", what: "$5.000 por el almuerzo", at: now), now: now), "Hola, Ana, ¿cómo estás? Te escribo por los $5.000 del almuerzo. ¿Me los transfieres cuando puedas? ¡Gracias!")
        XCTAssertEqual(Handy.reminder(for: .init(who: "Ana", what: "tu chaqueta", at: now), now: now), "Hola, Ana, ¿cómo estás? Te escribo por la chaqueta que te presté. ¿Cuándo me la puedes devolver? ¡Gracias!")
    }
}

/// El cuaderno y lo que contesta conversando. Nada de esto llama a la IA: sin sesión ni permiso, igual responde.
@MainActor
final class HandyTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("HandyTests-\(UUID().uuidString)", isDirectory: true)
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

    private func say(_ text: String, to store: FocusDataStore, line: UInt = #line) -> String {
        let count = store.novaMessages.count
        store.sendNovaMessage(text)
        XCTAssertEqual(store.novaMessages.count, count + 2, "«\(text)» se contesta al instante", line: line)
        XCTAssertFalse(store.isNovaTyping, line: line)
        return store.novaMessages.last?.content ?? ""
    }

    private func undo(_ store: FocusDataStore, line: UInt = #line) {
        guard let change = store.pendingChange else { return XCTFail("Falta «Deshacer»", line: line) }
        XCTAssertTrue(store.undoChange(change), line: line)
    }

    func testAskingWhereItWasLeft() {
        let store = makeStore()
        XCTAssertEqual(say("Dejé las llaves en el bolso", to: store), "Anotado: las llaves están en el bolso. Cuando no las encuentres, pregúntame.")
        XCTAssertEqual(say("¿Dónde están mis llaves?", to: store), "Las llaves están en el bolso. Me lo dijiste recién.")
        XCTAssertEqual(say("las llaves están en la cocina", to: store), "Anotado: las llaves están en la cocina.", "Cambiaron de lugar")
        XCTAssertEqual(store.handyBook.things.map(\.place), ["en la cocina"])
        XCTAssertEqual(store.pendingChange?.text, "Anoté dónde están")
        undo(store)
        XCTAssertEqual(store.handyBook.things.map(\.place), ["en el bolso"], "Se deshace como todo")
        XCTAssertNil(store.takeHandy("¿Dónde está Ana?"), "De eso no sabe: lo conversa el asistente")
        XCTAssertNil(store.takeHandy("mi mamá está en el hospital"))
        FocusLocalStore.flush()
        XCTAssertEqual(makeStore().handyBook.things.map(\.name), ["Las llaves"], "Sigue ahí al volver a abrir")
    }

    func testTheCarIsKeptAndForgotten() {
        let store = makeStore()
        XCTAssertEqual(say("¿dónde estacioné?", to: store), "No me dijiste dónde quedó. La próxima vez dime «estacioné aquí» y después te llevo.")
        XCTAssertEqual(say("dejé el auto en el taller", to: store), "Anotado: tu auto está en el taller.")
        XCTAssertEqual(say("¿dónde está el auto?", to: store), "Me dijiste que está en el taller. Fue recién.")
        XCTAssertNil(store.doorAsked)
        _ = say("estacioné en el piso menos 2", to: store)
        XCTAssertEqual(store.doorAsked, .help(.park("Piso −2")), "La página guarda el punto al abrirse")
        store.doorAsked = nil
        store.changeHandy { $0.car = .init(latitude: -33.04, longitude: -71.62, address: "Av. Brasil 2100", note: "Piso −2", at: NovaResponder.referenceNow) }
        XCTAssertEqual(say("llévame al auto", to: store), "Lo dejaste recién: Av. Brasil 2100, Piso −2. Te abro el camino a pie.")
        XCTAssertEqual(store.doorAsked, .help(.toCar))
        XCTAssertEqual(say("ya encontré el auto", to: store), "Listo, ya no lo guardo.")
        XCTAssertNil(store.handyBook.car)
    }

    func testShoppingFromStartToEnd() {
        let store = makeStore()
        XCTAssertEqual(say("agrega leche, pan y dos kilos de tomates a las compras", to: store), "Agregué leche, pan y tomates a tus compras.")
        XCTAssertEqual(store.handyBook.aisles.map(\.aisle), [.produce, .bakery, .dairy], "Por pasillo, y lo frío al final")
        XCTAssertEqual(store.handyBook.aisles.first?.items.first?.amount, "2 kilos")
        XCTAssertEqual(say("agrega pan a las compras", to: store), "Pan ya estaba en tu lista.")
        XCTAssertEqual(say("ya compré el pan", to: store), "Listo. Te faltan 2 cosas.")
        XCTAssertNil(store.takeHandy("ya compré entradas para el concierto"), "Eso no estaba en la lista")
        XCTAssertEqual(say("saca los tomates de la lista", to: store), "Listo, tomates ya no están en tu lista.")
        XCTAssertEqual(say("terminé las compras", to: store), "Listo. Te quedó una cosa: leche.")
        XCTAssertEqual(store.handyBook.bought, ["Pan": 1])
        _ = say("agrega pan a las compras", to: store)
        _ = say("terminé las compras", to: store)
        XCTAssertTrue(store.handyBook.items.isEmpty, "Sin nada marcado, compró todo")
        XCTAssertEqual(store.handyBook.usual(), ["Pan"], "Lo que lleva seguido se ofrece")
        undo(store)
        XCTAssertEqual(store.handyBook.items.count, 2)
    }

    func testWhatTheyOwe() {
        let store = makeStore()
        XCTAssertNil(store.takeHandy("¿quién me debe?"), "Sin nada anotado, puede habérselo contado antes al asistente")
        XCTAssertEqual(say("le presté un libro a Ana", to: store), "Anotado: Ana te debe un libro. Cuando quieras pedírselo, te dejo el mensaje listo.")
        _ = say("le presté una chaqueta a Ana", to: store)
        XCTAssertEqual(say("le debo un cargador a Diego", to: store), "Anotado: le debes un cargador a Diego.")
        XCTAssertEqual(say("¿qué me debe Ana?", to: store), "Ana te debe una chaqueta (recién) y un libro (recién).")
        XCTAssertEqual(say("Ana me devolvió el libro", to: store), "Listo. Ana todavía te debe una chaqueta.")
        XCTAssertNil(store.takeHandy("Pía me devolvió el libro"), "De Pía no hay nada anotado")
        XCTAssertEqual(say("¿a quién le debo?", to: store), "Le debes un cargador (recién) a Diego.")
        XCTAssertEqual(store.doorAsked, .help(.page(.loans)))
        XCTAssertEqual(say("le devolví el cargador a Diego", to: store), "Listo: ya no le debes nada a Diego.")
        undo(store)
        XCTAssertEqual(store.handyBook.loans.count, 2)
    }

    /// Con dos cosas de la misma persona y sin decir cuál, no se adivina.
    func testWhichOneIsAsked() {
        let store = makeStore()
        store.changeHandy { $0.loans = [.init(who: "Ana", what: "un libro", at: Date()), .init(who: "Ana", what: "$5.000", at: Date())] }
        XCTAssertEqual(say("Ana ya me devolvió", to: store), "Te debe un libro y $5.000. Marca cuál ya está.")
        XCTAssertEqual(store.handyBook.loans.count, 2)
        XCTAssertEqual(say("Ana me pagó", to: store), "Listo. Ana todavía te debe un libro.", "Pagar es plata")
    }

    func testSomeoneWhoLeavesTakesTheirLoans() {
        let store = makeStore()
        store.changeHandy { book in
            book.loans = [.init(who: "Pía", what: "un libro", at: Date()), .init(who: "Ana", what: "$5.000", at: Date())]
            book.keep(.init(name: "La chaqueta", place: "donde Pía", at: Date()))
        }
        store.savePhone("+56 2 2345 6789", for: "Pía")
        XCTAssertEqual(say("borra a Pía de todo", to: store), "Listo. Olvidé su teléfono, lo que se deben y dónde quedó «La chaqueta».")
        XCTAssertEqual(store.handyBook.loans.map(\.who), ["Ana"])
        XCTAssertTrue(store.handyBook.things.isEmpty && store.phoneBook.entries.isEmpty)
        undo(store)
        XCTAssertEqual(store.handyBook.loans.count, 2, "Solo estaba en este iPhone: se fue sin tarjeta, y se puede deshacer")
        XCTAssertEqual(store.handyBook.things.map(\.name), ["La chaqueta"])
        XCTAssertEqual(store.phoneBook.entries.map(\.name), ["Pía"])
    }

    func testWhatFitsInAWhile() {
        let store = makeStore(), calendar = Calendar.current
        let now = calendar.date(bySettingHour: 16, minute: 0, second: 0, of: NovaResponder.referenceNow)!
        let water = FocusTask(title: "Regar las plantas"), due = FocusTask(title: "Comprar pan", dueDate: now), big = FocusTask(title: "Hacer el informe"), done = FocusTask(title: "Ordenar la mesa", done: true)
        for task in [water, due, big, done] { XCTAssertTrue(store.addTask(task)) }
        let all = store.spareTasks(600, now: now).map(\.task.title)
        XCTAssertEqual(all.first, "Comprar pan", "Lo que vence hoy, primero")
        XCTAssertFalse(all.contains("Ordenar la mesa"))
        let short = store.spareTasks(water.usualMinutes, now: now)
        XCTAssertTrue(short.allSatisfy { $0.minutes <= water.usualMinutes })
        XCTAssertTrue(store.spareTasks(1, now: now).isEmpty)
        XCTAssertNil(store.spareTime(now: now).minutes, "Sin nada más en el día, no hay apuro")
        let start = now.addingTimeInterval(25 * 60)
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Dentista", startTime: start, endTime: start.addingTimeInterval(1800), section: .personal)))
        XCTAssertEqual(store.spareTime(now: now).minutes, 25)
        XCTAssertEqual(store.spareTime(now: now).next?.title, "Dentista")
    }

    /// Lo que una versión no conoce no puede borrar el resto.
    func testABookFromAnotherVersionOpens() throws {
        let old = #"{"loans":[{"id":"6F2B7E0A-0A52-4C4C-9E6E-3A6A1E1B2C3D","who":"Ana","what":"un libro","isMine":false,"at":"2027-01-01T12:00:00Z"}],"otra":[1]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let book = try decoder.decode(HandyBook.self, from: Data(old.utf8))
        XCTAssertEqual(book.loans.map(\.who), ["Ana"])
        XCTAssertTrue(book.things.isEmpty && book.car == nil && book.items.isEmpty)
    }

    /// Cada ayuda lleva a su página, tanto desde la portada como desde su ejemplo.
    func testEveryHelpHasItsPage() {
        for page in Handy.Page.allCases {
            XCTAssertEqual(FocusDesk.Page(page).help, page)
            XCTAssertEqual(WhatsNew.Feature(rawValue: page.rawValue)?.help, page)
            XCTAssertEqual(WhatsNew.Feature(rawValue: page.rawValue)?.place, .help)
        }
        XCTAssertTrue(makeStore().helpSummary().hasSuffix("."))
    }
}
