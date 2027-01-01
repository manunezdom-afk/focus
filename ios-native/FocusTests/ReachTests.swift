import XCTest
@testable import Focus

/// «Llamar al dentista», «Escribirle a Ana»: a quién, y con qué se abre.
@MainActor
final class ReachTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("ReachTests-\(UUID().uuidString)", isDirectory: true)
        FocusLocalStore.useTestingDirectory(directory)
        OutsideApps.preview = ["waze", "comgooglemaps", "whatsapp"]
    }

    override func tearDown() async throws {
        OutsideApps.preview = nil
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore() -> FocusDataStore {
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in },
                                            deleteEvent: { _, _ in }, deleteTask: { _, _ in }), restoreAccount: false, schedulesNotifications: false)
    }
    private func show(_ reach: Reach?) -> String { reach.map { "\($0.way.rawValue) \($0.who)" + ($0.number.map { " #\($0)" } ?? "") } ?? "nada" }

    // MARK: A quién

    func testATaskSaysWhoToCallOrWrite() {
        for (title, who) in [
            ("Llamar a Ana", "call Ana"), ("Llamar al dentista", "call el dentista"), ("Llamar a mi mamá", "call mi mamá"), ("Llamarle a la Paula", "call la Paula"), ("Llamada con Diego", "call Diego"),
            ("Llamar al banco por la tarjeta", "call el banco"), ("Llamar a la mamá de Diego", "call la mamá de Diego"), ("Llamar dentista", "call dentista"), ("Llamar a Ana para lo del viaje", "call Ana"),
            ("Tengo que llamar a Ana", "call Ana"), ("Volver a llamar al gásfiter", "call el gásfiter"), ("Devolver la llamada a Pía", "call Pía"), ("Llamar a Juan Pérez mañana a las 5", "call Juan Pérez"),
            ("Llamar a Ana y a Diego", "call Ana"), ("Videollamada con Ana", "video Ana"), ("Hacer una videollamada con la abuela", "video la abuela"), ("FaceTime con Leo", "video Leo"),
            ("Escribirle a Diego", "write Diego"), ("Responder a Diego", "write Diego"), ("Avisarle a Paula que no voy", "write Paula"), ("Mandar un mensaje a Ana", "write Ana"), ("Mandarle un WhatsApp a mi hermano", "write mi hermano"),
            ("Escribir por WhatsApp a Ana", "write Ana"), ("Contestarle a Tomás", "write Tomás"), ("Felicitar a Valentina", "write Valentina"), ("Decirle a Nico que traiga el libro", "write Nico"),
            ("Llamar al 600 123 4567", "call 600 123 4567 #600 123 4567"), ("Llamar al dentista 22 345 6789", "call el dentista #22 345 6789"), ("Llamar al 131", "call 131 #131"), ("Llamar a Ana +56 9 1234 5678", "call Ana #+56 9 1234 5678"),
            ("Recordar llamar a la doctora Soto", "call la doctora Soto"), ("Llamar a la consulta para cambiar la hora", "call la consulta"), ("Llamar al taller del auto", "call el taller del auto"), ("Llamar mañana al dentista", "call el dentista"), ("Llamar mañana a la abuela", "call la abuela"), ("Llamar hoy a Ana", "call Ana"), ("Avisar hoy a Ana", "write Ana"), ("Avisarle hoy a la Pía", "write la Pía"), ("Llamar urgente a Ana", "call Ana"),
            ("Llamar a Don Pedro", "call Don Pedro"), ("Mandar mensaje de cumpleaños a Diego", "write Diego"), ("Llamar a la Isapre", "call la Isapre"),
        ] { XCTAssertEqual(show(Reach.of(title)), who, title) }
    }

    func testWhatIsNotAboutSomeoneStaysAsItWas() {
        for title in ["Escribir el informe", "Escribir a mano el resumen", "Responder la encuesta", "Responder a la encuesta", "Responder correos", "Responder el correo a Diego", "Llamar para pedir hora", "Llamar mañana", "Llamar a la una", "Llamar a las 5",
                      "Llamar", "Avisar en el trabajo", "Avisar a todos", "Escribir al grupo", "Mandar el informe a Ana", "Enviar la solicitud", "Reunión con Ana", "Hablar con Ana", "Comprar pan", "Preparar la llamada", "Enviarle el contrato a Diego",
                      "Escribir", "Mensaje importante", "Llamar a reunión", "Clase de escritura", "Llama la atención", "Llamado a concurso", "Contar los días", "Saludar", "Facetime", "Dejar el auto en el taller", "Avisar", "La llamada", "Llamar mañana a la una", "Llamar hoy a las 5", "Avisar mañana a las 8", "Mandarle fotos a la abuela"] {
            XCTAssertNil(Reach.of(title), title)
        }
    }

    func testThePersonIsNamedAsFocusWouldSay() {
        XCTAssertEqual(Reach.of("Llamar a mi mamá")?.name, "tu mamá")
        XCTAssertEqual(Reach.of("Llamar al dentista")?.to, "al dentista")
        XCTAssertEqual(Reach.of("Llamar al dentista")?.of, "del dentista")
        XCTAssertEqual(Reach.of("Llamar a la abuela")?.of, "de la abuela")
        for who in ["mi mamá", "la mamá", "Mamá", "tu mama"] { XCTAssertEqual(Reach.key(who), "mama") }
    }

    // MARK: Números

    func testWhatsAppGetsTheNumberWithItsCountry() {
        for (raw, region, whole) in [
            ("+56 9 1234 5678", "CL", "56912345678"), ("9 1234 5678", "CL", "56912345678"), ("09 1234 5678", "CL", "56912345678"), ("56912345678", "CL", "56912345678"), ("22 345 6789", "CL", "56223456789"), ("1234 5678", "CL", nil),
            ("0056 9 1234 5678", "AR", "56912345678"), ("11 2345 6789", "AR", "5491123456789"), ("+54 9 11 2345 6789", "CL", "5491123456789"), ("55 1234 5678", "MX", "525512345678"), ("612 345 678", "ES", "34612345678"), ("099 123 456", "UY", "59899123456"), ("612345678", "ZZ", nil),("600 123 4567", "CL", nil)
        ] as [(String, String, String?)] { XCTAssertEqual(PhoneNumber.international(raw, region: region), whole, "\(raw) en \(region)") }
    }

    func testANumberInTheNotesIsFound() {
        XCTAssertEqual(PhoneNumber.found(in: "Tel: 22-345-6789, preguntar por Marta"), "22-345-6789")
        for text in ["el 31-12-2026 a las 5", "a las 10 30", "Consulta 45, piso 3"] { XCTAssertNil(PhoneNumber.found(in: text), text) }
    }

    func testTheLinksCarryWhatWasWritten() {
        XCTAssertEqual(ReachLink.call("+56 9 1234 5678")?.absoluteString, "tel:+56912345678")
        XCTAssertEqual(ReachLink.whatsApp("56912345678", text: "Voy atrasado, llego 10:25")?.absoluteString, "https://wa.me/56912345678?text=Voy%20atrasado%2C%20llego%2010%3A25")
        XCTAssertEqual(ReachLink.whatsApp(nil, text: "¡Hola & chao!")?.absoluteString, "https://wa.me/?text=%C2%A1Hola%20%26%20chao%21")
        XCTAssertNil(ReachLink.whatsApp(nil), "Sin nada que mandar ni a quién, no abre nada")
        XCTAssertEqual(ReachLink.message("9 1234 5678", text: "Ya voy")?.absoluteString, "sms:912345678&body=Ya%20voy")
        XCTAssertEqual(ReachLink.message(nil, text: "Ya voy")?.absoluteString, "sms:&body=Ya%20voy")
    }

    // MARK: Los números elegidos

    func testTheNumberIsAskedOnceAndStaysOnThisPhone() async {
        let store = makeStore(), mum = Reach.of("Llamar a mi mamá")!
        XCTAssertNil(store.number(for: mum))
        let asks = await store.open(ReachAsk(who: mum.who, means: .call))
        XCTAssertEqual(asks, .needsNumber)
        XCTAssertTrue(store.savePhone("9 1234 5678", for: mum.who, contact: "Marta"))
        XCTAssertEqual(store.number(for: Reach.of("Escribirle a la mamá")!), "9 1234 5678", "Es la misma persona")
        XCTAssertEqual(makeStore().number(for: mum), "9 1234 5678", "Sigue al volver a abrir")
        store.forgetPhone(of: "Mamá")
        XCTAssertNil(store.number(for: mum))
    }

    func testWhatIsOpenedFirst() {
        let store = makeStore()
        XCTAssertEqual(store.means(for: Reach.of("Llamar a Ana")!).first, .call)
        XCTAssertEqual(store.means(for: Reach.of("Escribirle a Ana")!).first, .whatsApp)
        XCTAssertEqual(store.means(for: Reach.of("Videollamada con Ana")!).first, .faceTime)
        XCTAssertEqual(Set(store.means(for: Reach.of("Llamar a Ana")!)), Set(ReachMeans.allCases))
        OutsideApps.preview = []
        XCTAssertEqual(store.means(for: Reach.of("Escribirle a Ana")!).first, .message)
        XCTAssertFalse(store.means(for: Reach.of("Llamar a Ana")!).contains(.whatsApp), "No está en este iPhone")
    }

    func testSomeoneKnownIsFoundInAnActivity() {
        let store = makeStore()
        store.savePhone("9 1234 5678", for: "Ana")
        XCTAssertEqual(store.known(in: "Almuerzo con Ana"), "Ana")
        XCTAssertNil(store.known(in: "Mañana ordenar"))
        store.savePhone("9 8765 4321", for: "Diego")
        XCTAssertNil(store.known(in: "Almuerzo con Ana y Diego"), "Son dos: no se adivina")
    }

    // MARK: Pedirlo conversando

    private func told(_ door: AppDoor?) -> String {
        switch door {
        case nil: return "nada"
        case .reach(let reach)?: return show(reach)
        case .route(let place, let app, let mode)?: return "ir \(place)" + (app.map { " [\($0)]" } ?? "") + (mode.map { " (\($0))" } ?? "")
        case .next(let app)?: return "lo que sigue" + (app.map { " [\($0)]" } ?? "")
        case .page(let page)?: return page.rawValue
        case .wish(let wish)?: return "\(wish)"
        case .help(let help)?: return "\(help)"
        }
    }

    /// «Conecta Spotify» lleva a su página. Con algo más, o si pregunta por la otra app, se conversa.
    func testAskingForAnAppOpensItsPage() {
        for (text, page) in [
            ("Conecta Spotify", "music"), ("conecta mi Spotify a Focus", "music"), ("¿Cómo conecto Spotify?", "music"), ("¿cómo uso lo de Spotify?", "music"), ("Oye Focus, ¿te conectas con Spotify?", "music"),
            ("¿Cómo pongo mi música?", "music"), ("pon mi música", "music"), ("Pon Spotify por favor", "music"), ("abre mi lista de Spotify", "music"), ("pon música para estudiar", "music"), ("No entiendo lo de la música", "music"),
            ("activa Apple Music", "music"), ("conecta mi cuenta de Spotify", "music"), ("¿dónde está lo de Spotify?", "music"), ("Quiero conectar YouTube Music", "music"), ("conectar con Spotify", "music"), ("configura la música", "music"),
            ("pon música a las 8", "nada"), ("pon música de los 80", "nada"), ("pon una alarma con música", "nada"), ("clase de música", "nada"), ("Música", "nada"), ("conecta Spotify mañana", "nada"), ("recuérdame conectar Spotify", "nada"),
            ("cancelar Spotify", "nada"), ("pagar Spotify", "nada"), ("¿cuánto cuesta Spotify?", "nada"), ("Ensayo de música", "nada"), ("pon rock en Spotify", "nada"),
            ("Conecta Salud", "health"), ("¿cómo uso lo de Salud?", "health"), ("conecta la app Salud", "health"), ("activa lo de sueño y ejercicio", "health"), ("¿Cuánto dormí?", "health"), ("¿cuánto dormí anoche?", "health"), ("cómo dormí", "health"),
            ("¿Para qué sirve lo de Salud?", "health"), ("conecta mi reloj", "health"), ("conéctate con mi Apple Watch", "health"), ("desconecta Salud", "health"), ("¿Cuántas horas he dormido esta semana?", "health"),
            ("dormí mal", "nada"), ("dormí 5 horas", "nada"), ("¿cómo dormir mejor?", "nada"), ("¿dónde está mi reloj?", "nada"), ("Hora en salud", "nada"), ("control de salud", "nada"), ("¿cuánto dormí el lunes?", "nada"), ("configura el reloj", "nada"),
            ("Conecta mi calendario", "calendar"), ("sincroniza mi calendario del iPhone", "calendar"), ("¿cómo conecto Outlook?", "calendar"), ("conecta Google Calendar", "calendar"), ("conecta mi cuenta de Google", "calendar"), ("conecta mi cuenta de Notion", "notion"), ("conecta mis recordatorios", "reminders"), ("conecta Todoist", "todoist"),
            ("¿te conectas con Notion?", "notion"), ("vincula Notion con Focus", "notion"), ("¿te puedes conectar con Canvas?", "school"), ("¿cómo uso lo de Moodle?", "school"), ("¿cómo uso Waze en Focus?", "routes"), ("¿cómo uso lo de Waze?", "routes"),
            ("conecta WhatsApp", "reach"), ("¿con lo de WhatsApp qué hago?", "nada"), ("conecta otras apps", "connections"), ("¿cómo conecto mis apps?", "connections"),
            ("Conecta Gmail", "nada"), ("¿cómo funciona Notion?", "nada"), ("¿cómo uso Uber?", "nada"), ("abre Waze", "lo que sigue [waze]"), ("busca en Google", "nada"), ("abre Google", "nada"), ("crear cuenta de Google", "nada"), ("conecta la impresora", "nada"), ("activa los recordatorios", "nada"), ("activa mi calendario", "nada"),
            ("¿qué es Canvas?", "nada"), ("entrega en Canvas", "nada"), ("revisar Canvas", "nada"), ("¿dónde está mi calendario?", "nada"), ("conéctame con Ana", "nada"), ("Conectar el módem", "nada"),
        ] { XCTAssertEqual(told(AppDoor(text)), page, text) }
    }

    func testFocusSaysHowThatAppIsNow() {
        let store = makeStore()
        XCTAssertEqual(store.takeDoor(.page(.music)), "Eliges tu lista una vez y se abre sola cuando te concentras. Te dejo los pasos.")
        XCTAssertEqual(store.doorAsked, .page(.music))
        store.updateSettings { $0.focusMusic = FocusMusic("https://open.spotify.com/playlist/37i9dQZF1DX") }
        XCTAssertEqual(store.takeDoor(.page(.music)), "Tu música ya está puesta: Lista de Spotify. Ahí la abres, la cambias o la quitas.")
        XCTAssertEqual(store.takeDoor(.page(.health)), "Salud no está conectada. Ahí la conectas, y si una noche duermes poco te aliviano el día.")
        store.updateSettings { $0.usesHealth = true }
        XCTAssertEqual(store.takeDoor(.page(.health)), "Salud está conectada. Ahí ves lo que leo; a esta conversación no llega.")
        XCTAssertEqual(store.takeDoor(.page(.notion)), "Notion no está conectado. Ahí lo conectas, con tu permiso: solo leo, no cambio nada.")
        XCTAssertEqual(store.takeDoor(.page(.calendar)), "Tu calendario no está conectado. Ahí lo conectas, con tu permiso: solo leo, no cambio nada.")
        for page in SettingsPage.allCases { XCTAssertFalse(store.takeDoor(.page(page)).isEmpty, page.rawValue) }
    }

    func testOnlyAPlainOrderOpensAnotherApp() {
        for (text, door) in [
            ("Llama a mi mamá", "call mi mamá"), ("Oye Focus, llama a Ana por favor", "call Ana"), ("¿Puedes llamar al dentista?", "call el dentista"), ("Llama al banco ahora", "call el banco"), ("márcale a Diego", "call Diego"),
            ("Haz una videollamada con la abuela", "video la abuela"), ("Llama por FaceTime a Leo", "video Leo"), ("Escríbele a Ana", "write Ana"), ("Mándale un WhatsApp a Diego", "write Diego"), ("abre el WhatsApp de Paula", "write Paula"),
            ("Llama al 600 123 4567", "call 600 123 4567 #600 123 4567"), ("Llámala", "nada"), ("Llamar a Ana", "nada"), ("Llama a Ana mañana", "nada"), ("Llama a Ana a las 5", "nada"), ("Llámame a las 5", "nada"), ("Escríbele a Diego que llego tarde", "nada"),
            ("Recuérdame llamar a Ana", "nada"), ("Tengo que llamar a Ana", "nada"), ("Llama la atención el color", "nada"), ("Escribe un poema", "nada"), ("Mándale un mensaje a Ana diciendo que no voy", "nada"), ("Quiero llamar a mi hermano", "call mi hermano"),
            ("Necesito llamar a Ana mañana", "nada"), ("Hablar con Ana", "nada"), ("Llama a Ana y a Diego", "nada"), ("Escríbele a mi jefe un correo", "nada"),
            ("Llévame al dentista", "ir el dentista"), ("¿Cómo llego a la clínica?", "ir la clínica"), ("Cómo llego a la casa de Ana", "ir la casa de Ana"), ("abre Waze para ir a la oficina", "ir la oficina [waze]"), ("Pídeme un Uber a la casa", "ir la casa [uber]"),
            ("pide un uber para el aeropuerto", "ir el aeropuerto [uber]"), ("Llévame a Valdivia en Waze", "ir Valdivia [waze]"), ("¿Cómo llego a Plaza Ñuñoa con Google Maps?", "ir Plaza Ñuñoa [google]"), ("¿Cómo llego a fin de mes?", "nada"), ("¿Cómo llego a tiempo?", "nada"),
            ("¿Cómo llego a un acuerdo con Diego?", "nada"), ("¿cómo llegar a ser médico?", "nada"), ("pide un uber para las 8", "nada"), ("Ruta al aeropuerto", "ir el aeropuerto"), ("Camino a la reunión", "ir la reunión"), ("Llévame a la casa a las 8", "nada"),
            ("Abre Google Maps", "lo que sigue [google]"), ("Llévame el paraguas", "nada"), ("¿cómo llego a la reunión de mañana?", "ir la reunión de mañana"), ("Necesito un Uber para ir al teatro", "ir el teatro [uber]"), ("Uber a la casa", "nada"), ("llama un uber a la casa", "ir la casa [uber]"),
            ("¿Cómo se llega al Museo Artequín?", "ir el Museo Artequín"), ("¿cómo llego a la meta?", "nada"), ("Llévame a dormir temprano", "nada"), ("abre mapas para ir al hospital", "ir el hospital [maps]"),
        ] { XCTAssertEqual(told(AppDoor(text)), door, text) }
    }

    func testFocusSaysWhatItOpens() {
        let store = makeStore()
        XCTAssertEqual(store.takeDoor(AppDoor("Llama a mi mamá")!), "¿Cuál es el número de tu mamá? Lo eliges una vez y queda guardado en este iPhone.")
        XCTAssertEqual(store.doorAsked, AppDoor("Llama a mi mamá"))
        store.savePhone("9 1234 5678", for: "mi mamá")
        XCTAssertEqual(store.takeDoor(AppDoor("Llama a mi mamá")!), "Te dejo lista la llamada a tu mamá.")
        XCTAssertEqual(store.takeDoor(AppDoor("abre Waze para ir al supermercado")!), "Te abro el camino al supermercado en Waze.")
        XCTAssertEqual(store.takeDoor(AppDoor("Pídeme un Uber al aeropuerto")!), "Uber no está en este iPhone. ¿Con qué app quieres llegar al aeropuerto?")
        store.doorAsked = nil
        // Lo que solo sabe la persona se le pregunta ahí mismo. Antes la mandaba a guardarlo en otra parte.
        XCTAssertEqual(store.takeDoor(AppDoor("Llévame a mi casa")!), "¿Dónde queda tu casa? Lo eliges una vez, y la próxima voy directo.")
        XCTAssertEqual(store.doorAsked, .route("mi casa", nil))
        XCTAssertEqual(store.takeDoor(AppDoor("Llévame al dentista")!), "¿Dónde queda el dentista? Lo eliges una vez, y la próxima voy directo.")
        XCTAssertEqual(store.takeDoor(AppDoor("Llévame a otro Jumbo")!), "¿A cuál vas? Elígelo y te abro el camino.")
    }

    func testAPlaceIsReadFromTheAgendaFirst() {
        let store = makeStore(), start = NovaResponder.referenceNow.addingTimeInterval(3 * 3600)
        store.addEvent(FocusEvent(title: "Dentista", startTime: start, endTime: start.addingTimeInterval(3600), section: .personal, location: "Clínica del Parque"))
        XCTAssertEqual(store.way(said: "el dentista"), .to(Destination("Clínica del Parque")))
        XCTAssertEqual(store.way(said: "el aeropuerto"), .to(Destination("Aeropuerto")))
        XCTAssertEqual(store.way(said: "la oficina de Diego"), .to(Destination("la oficina de Diego")), "Se pregunta dónde queda")
        // Está en su agenda y ahí no dice dónde: se pregunta, y queda anotado en ella.
        let meeting = FocusEvent(title: "Reunión de curso", startTime: start.addingTimeInterval(7200), endTime: nil, section: .personal)
        store.addEvent(meeting)
        guard case .unsaid(let event) = store.way(said: "la reunión de curso") else { return XCTFail("\(store.way(said: "la reunión de curso"))") }
        XCTAssertEqual(event.id, meeting.id)
        XCTAssertEqual(store.takeDoor(AppDoor("Llévame a la reunión de curso")!), "En tu agenda no dice dónde es «Reunión de curso». Elige el lugar y te abro el camino.")
        let there = store.note(.init(name: "Sede Norte", address: "Calle Larga 45, La Serena", latitude: -29.9, longitude: -71.2), on: event)
        XCTAssertEqual(there.name, "Sede Norte, Calle Larga 45, La Serena")
        XCTAssertEqual(store.events.first { $0.id == meeting.id }?.location, "Sede Norte, Calle Larga 45, La Serena")
        guard case .to(let known) = store.way(said: "la reunión de curso") else { return XCTFail() }
        XCTAssertEqual(known.point, "-29.900000,-71.200000", "La próxima vez va directo")
    }

    // MARK: Lo que se deja escrito

    func testTheGreetingUsesTheNameSheIsCalledBy() {
        func greeting(_ name: String, _ relation: String? = nil) -> String { Birthday(name: name, month: 1, day: 12, relation: relation).greeting }
        XCTAssertTrue(greeting("Ana Pérez").hasPrefix("¡Feliz cumpleaños, Ana!"))
        XCTAssertTrue(greeting("Mamá", "mamá").hasPrefix("¡Feliz cumpleaños, mamá!"))
        XCTAssertTrue(greeting("Don Pedro").hasPrefix("¡Feliz cumpleaños, Don Pedro!"))
    }

    func testRunningLateSaysWhenItArrives() {
        let calendar = Calendar.current, start = calendar.date(from: DateComponents(year: 2027, month: 1, day: 12, hour: 10))!
        let trip = Trip(eventID: UUID(), start: start, place: "Clínica del Parque", found: "Clínica del Parque", seconds: 25 * 60, mode: .driving, checkedAt: start)
        XCTAssertNil(LeaveTime.lateNote(trip, now: start.addingTimeInterval(-3600)), "Todavía alcanza")
        XCTAssertNil(LeaveTime.lateNote(trip, now: start.addingTimeInterval(-26 * 60)), "Llega justo a tiempo")
        let note = LeaveTime.lateNote(trip, now: start.addingTimeInterval(-3 * 60))
        XCTAssertEqual(note, "Voy con un poco de retraso: llego como a las \(calendar.date(bySettingHour: 10, minute: 25, second: 0, of: start)!.formatted(.dateTime.hour().minute())).")
    }

    func testAWrittenMessageStaysUntilItIsSent() throws {
        let letter = Letter(to: "mi mamá", text: "Hola, mamá. Voy un poco atrasado.")
        let message = NovaMessage(role: .nova, content: letter.text, letter: letter)
        XCTAssertEqual(letter.title, "Mensaje para tu mamá")
        XCTAssertFalse(message.isBrief)
        XCTAssertEqual(message.said, "Te escribí este mensaje para mi mamá: «Hola, mamá. Voy un poco atrasado.»")
        XCTAssertEqual(try JSONDecoder().decode(NovaMessage.self, from: JSONEncoder().encode(message)).letter, letter)
        // Los mensajes de antes no la traen.
        let old = NovaMessage(role: .nova, content: "Hola")
        XCTAssertNil(try JSONDecoder().decode(NovaMessage.self, from: JSONEncoder().encode(old)).letter)
    }

    // MARK: El aviso

    func testTheAlertOfACallBringsItsButton() {
        let start = NovaResponder.referenceNow.addingTimeInterval(7200)
        func category(_ title: String, isReminder: Bool = false) -> String {
            FocusAlerts.eventRequest(for: FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(1800), section: .personal, isReminder: isReminder),
                                     at: start.addingTimeInterval(-600), owner: "local", style: .focus, name: nil).content.categoryIdentifier
        }
        let known = Dictionary(uniqueKeysWithValues: FocusAlerts.categories().map { ($0.identifier, $0.actions.map(\.title)) })
        XCTAssertEqual(known[category("Llamar al dentista")], ["Llamar", "Posponer 10 min"])
        XCTAssertEqual(known[category("Llamar al dentista", isReminder: true)], ["Llamar", "Listo", "Posponer 10 min"])
        XCTAssertEqual(known[category("Escribirle a Ana")], ["Escribir", "Posponer 10 min"])
        XCTAssertEqual(known[category("Reunión con Ana")], ["Posponer 10 min"])
    }
}
