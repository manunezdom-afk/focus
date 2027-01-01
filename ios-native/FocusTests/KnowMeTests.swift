import XCTest
@testable import Focus

/// Lo que Focus sabe de la persona: cómo lo ordena, cómo lo guarda y qué cambia con eso.
@MainActor
final class KnowMeTests: XCTestCase {
    private var directory: URL!
    private var memory: NovaMemoryStore { .shared }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    /// Marzo de 2026: el 10 es martes y el 15, domingo.
    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func fact(_ key: String, _ value: String, _ category: NovaMemoryCategory = .preference, source: String = "llm_openai", at: Date = Date()) -> NovaMemory {
        NovaMemory(category: category, key: key, value: value, source: source, createdAt: at, updatedAt: at)
    }

    // MARK: - Su ciudad, con el permiso de ubicación

    func testTheCityIsNamedTheWayPeopleSayIt() {
        func name(_ city: String?, _ province: String?, _ region: String?, _ country: String? = "Chile", _ code: String? = "CL") -> String? {
            HomeCity.name(city: city, province: province, region: region, country: country, code: code)
        }
        // Tal como lo entrega Apple.
        XCTAssertEqual(name("Viña del Mar", "Gran Valparaíso", "Región de Valparaíso"), "Viña del Mar, Chile")
        XCTAssertEqual(name("Providencia", "Santiago de Chile", "Región Metropolitana de Santiago"), "Santiago, Chile")
        XCTAssertEqual(name("Colina", "Chacabuco", "Región Metropolitana de Santiago"), "Colina, Chile")
        XCTAssertEqual(name("Cuauhtémoc", "Ciudad de México", "CDMX", "México", "MX"), "Ciudad de México, México")
        // La ubicación aproximada cayó en el mar: «Vivo en Región de Valparaíso» no lo dice nadie.
        XCTAssertNil(name(nil, nil, "Región de Valparaíso"))
        XCTAssertNil(name(nil, "Conurbación La Serena-Coquimbo", "Región de Coquimbo"))
        XCTAssertEqual(name("Santiago", nil, "Región Metropolitana"), "Santiago, Chile")
        XCTAssertEqual(name("Puente Alto", "Provincia de Cordillera", "Región Metropolitana de Santiago"), "Santiago, Chile")
        XCTAssertEqual(name("Melipilla", "Melipilla", "Región Metropolitana de Santiago"), "Melipilla, Chile")
        XCTAssertEqual(name(" ", "Llanquihue", "Los Lagos"), "Llanquihue, Chile", "En el campo no hay ciudad: vale la provincia")
        XCTAssertEqual(name("Madrid", "Madrid", "Comunidad de Madrid", "España", "ES"), "Madrid, España")
        XCTAssertNil(name(nil, "", nil))
    }

    /// La ciudad escrita a mano, sin mayúsculas, sale bien en «Algo para hacer hoy en La Serena».
    func testACityWrittenInLowercaseIsNamedProperly() throws {
        for (typed, named) in [("la serena", "La Serena"), ("viña del mar", "Viña del Mar"), ("san pedro de la paz", "San Pedro de la Paz"), ("ñuñoa", "Ñuñoa"),
                               ("La Serena", "La Serena"), ("Villa de Leyva", "Villa de Leyva"), ("CDMX", "CDMX")] {
            try memory.answer(.lugar, options: [], own: typed)
            XCTAssertEqual(AboutMe(memory.activeMemories).city, named)
        }
    }

    func testTheFoundCityIsKeptOnceAndUsed() throws {
        try memory.answer(.lugar, options: [], own: "Valdivia, Chile")
        XCTAssertEqual(AboutMe(memory.activeMemories).home, "Valdivia, Chile")
        XCTAssertEqual(AboutMe(memory.activeMemories).city, "Valdivia")
        try memory.answer(.lugar, options: [], own: "Viña del Mar, Chile")
        XCTAssertEqual(memory.activeMemories.filter { AboutTopic.of($0) == .lugar }.map(\.value), ["Vives en Viña del Mar, Chile"])
        // «No vivo aquí», en la bienvenida.
        try memory.answer(.lugar, options: [], own: "")
        XCTAssertNil(AboutMe(memory.activeMemories).city)
    }

    func testTheLocationIsOfferedOnlyWhenItHelps() throws {
        UserDefaults.standard.removeObject(forKey: FocusDataStore.cityDeclinedKey)
        defer { UserDefaults.standard.removeObject(forKey: FocusDataStore.cityDeclinedKey) }
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.settings.novaMemoryEnabled = true
        func reply(wantsCity: Bool) {
            store.receiveNovaResult(NovaService.Result(reply: "Te recomiendo ir a Viña del Mar el jueves. ¿Te lo agendo?", actions: [], smartActionsBlocked: false,
                smartActionsMessage: nil, confidence: 1, shouldAskUser: false, mode: .chatOnly, proposedActions: [], requestId: UUID().uuidString,
                wantsCity: wantsCity), userText: "quiero ir a la playa")
        }
        XCTAssertTrue(store.canLocateCity)
        reply(wantsCity: false)
        XCTAssertNil(store.cityOffer)
        reply(wantsCity: true)
        XCTAssertEqual(store.cityOffer, .offered)
        // Dijo «Ahora no»: no se le insiste.
        store.declineCity()
        XCTAssertNil(store.cityOffer)
        reply(wantsCity: true)
        XCTAssertNil(store.cityOffer)
        UserDefaults.standard.removeObject(forKey: FocusDataStore.cityDeclinedKey)
        // Si ya se sabe, tampoco.
        try memory.answer(.lugar, options: [], own: "Valdivia, Chile")
        XCTAssertFalse(store.canLocateCity)
        reply(wantsCity: true)
        XCTAssertNil(store.cityOffer)
    }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("KnowMe-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        memory.reloadForCurrentAccount()
        memory.clearAll()
    }

    override func tearDown() async throws {
        memory.clearAll()
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Los temas

    func testWhatItKnowsIsSortedByTopic() {
        let about = AboutMe([
            fact("ocupacion", "Eres enfermera y trabajas por turnos", .academicContext),
            fact("gente_tomas", "Tomás es tu hermano", .personAlias),
            fact("gusto_jazz", "Te encanta el jazz"),
            // Guardado antes de que hubiera temas.
            fact("mejor hora", "Prefieres estudiar en la mañana", .schedulingRule),
            fact("perro", "Tu perro se llama Max")
        ])
        XCTAssertEqual(about.known[.ocupacion]?.count, 1)
        XCTAssertEqual(about.known[.gente]?.count, 1)
        XCTAssertEqual(about.known[.gustos]?.count, 1)
        XCTAssertEqual(about.known[.energia]?.count, 1)
        XCTAssertEqual(about.others.map(\.value), ["Tu perro se llama Max"])
        // «Trabajas por turnos» ya contesta las horas ocupadas.
        XCTAssertEqual(about.missing, [.lugar, .metas, .ritmo, .cuesta, .libre])
        XCTAssertEqual(about.answered, 5)
        XCTAssertTrue(AboutMe([]).isEmpty)
        XCTAssertEqual(AboutMe([]).missing, AboutTopic.allCases)
    }

    func testEveryOptionAnswersItsOwnTopicAndSpeaksToThePerson() {
        for topic in AboutTopic.allCases {
            XCTAssertEqual(Set(topic.options.map(\.id)).count, topic.options.count)
            for option in topic.options {
                let key = NovaMemoryStore.answerKey(topic, option.id)
                XCTAssertEqual(AboutTopic.named(in: key), topic, key)
                XCTAssertFalse(option.value.range(of: #"\b(?:mi|mis|me|vos|tenés|querés)\b"#, options: [.regularExpression, .caseInsensitive]) != nil, option.value)
                XCTAssertFalse(NovaMemoryPrivacy.isSensitive(option.value), option.value)
            }
        }
    }

    /// Lo que ya se le habla en segunda persona se cuenta de corrido; lo que escribió con sus palabras se lee abajo, tal cual.
    func testItTellsWhatItKnowsInAFewLines() {
        XCTAssertNil(AboutMe([]).portrait)
        XCTAssertEqual(AboutMe([
            fact("gustos_leer", "Te gusta leer"), fact("lugar_ciudad", "Vives en Valdivia"), fact("ocupacion_estudio", "Estudias"), fact("ocupacion_trabajo", "Trabajas"),
            fact("gente_fran", "Fran es tu hermana", .personAlias), fact("gustos_cocinar", "Te gusta cocinar"), fact("gustos_viajar", "Te gusta viajar"),
        ]).portrait, "Estudias y trabajas. Vives en Valdivia. Fran es tu hermana. Te gusta leer, cocinar y viajar.")
        XCTAssertEqual(AboutMe([fact("gente_fran", "Fran es tu hermana", .personAlias), fact("gente_leo", "Leo es tu hermano", .personAlias)]).portrait, "Fran es tu hermana y Leo es tu hermano.")
        XCTAssertNil(AboutMe([fact("ocupacion", "Clases de 10 a 13", .academicContext), fact("gustos", "Tengo un perro")]).portrait, "Sus propias palabras no se reescriben")
        // Lo que se guarda solo en el iPhone no va en el resumen de arriba.
        let delicate = fact("gustos", "Te gusta ir a terapia los lunes")
        XCTAssertEqual(NovaMemoryPrivacy.isSensitive(key: delicate.key, value: delicate.value), true)
        XCTAssertNil(AboutMe([delicate]).portrait)
    }

    func testWhatItLearntThisWeekSaysWhen() {
        let now = Date()
        func told(_ daysAgo: Int, source: String = "llm_openai") -> String? {
            AboutMe.learnt(fact("gustos_leer", "Te gusta leer", source: source, at: Calendar.current.date(byAdding: .day, value: -daysAgo, to: now)!), now: now)
        }
        XCTAssertEqual([told(0), told(1)], ["Lo anotó hoy", "Lo anotó ayer"])
        XCTAssertEqual(told(3)?.hasPrefix("Lo anotó el "), true)
        XCTAssertNil(told(8))
        XCTAssertNil(told(0, source: NovaMemory.answerSource), "Lo que la persona contestó ya sabe que lo dijo")
    }

    func testANameFromTheAgendaIsNotSomeoneItKnows() throws {
        memory.upsert(fact("ana", "Ana", .personAlias, source: "inferred_event"))
        var about = AboutMe(memory.activeMemories)
        XCTAssertEqual(about.strangers.map(\.value), ["Ana"])
        XCTAssertTrue(about.missing.contains(.gente))
        XCTAssertTrue(memory.contextForRequest("hola").isEmpty, "Un nombre suelto no le dice nada a la IA")

        try memory.answerPerson("Ana", relation: .jefa)
        about = AboutMe(memory.activeMemories)
        XCTAssertEqual(about.known[.gente]?.map(\.value), ["Ana es tu jefa"])
        XCTAssertTrue(about.strangers.isEmpty)
        XCTAssertEqual(about.effects, ["Sabe quién es Ana."])
        XCTAssertEqual(memory.contextForRequest("hola"), ["gente_ana: Ana es tu jefa"])
    }

    // MARK: - Contestar

    func testAnswersAreKeptCorrectedAndForgotten() throws {
        try memory.answer(.gustos, options: ["leer", "musica"], own: "  la   fotografía ")
        XCTAssertEqual(memory.chosen(.gustos).options, ["leer", "musica"])
        XCTAssertEqual(memory.chosen(.gustos).own, "La fotografía")
        // Desmarcar una la olvida, y repetir no la duplica.
        try memory.answer(.gustos, options: ["leer"], own: "")
        XCTAssertEqual(memory.activeMemories.map(\.value), ["Te gusta leer"])

        let saved = try XCTUnwrap(memory.activeMemories.first)
        try memory.correct(saved.id, to: "te gusta leer novelas")
        XCTAssertEqual(memory.activeMemories.map(\.value), ["Te gusta leer novelas"])
        try memory.addFact("mi perro se llama Max")
        XCTAssertEqual(AboutMe(memory.activeMemories).others.map(\.value), ["Mi perro se llama Max"])
        // Sigue ahí al volver a abrir la app.
        memory.reloadForCurrentAccount()
        XCTAssertEqual(memory.activeMemories.count, 2)
    }

    func testItKnowsWhereThePersonLives() throws {
        // Lo guardó la IA en una conversación, con otra clave.
        memory.upsert(fact("ubicacion", "Vives en Santiago, Chile"))
        XCTAssertEqual(memory.chosen(.lugar).own, "Santiago, Chile")
        XCTAssertEqual(AboutMe(memory.activeMemories).city, "Santiago")
        // Se muda: queda un solo lugar, y así viaja a la IA.
        try memory.answer(.lugar, options: [], own: "  vivo en viña  del Mar ")
        XCTAssertEqual(memory.activeMemories.map(\.value), ["Vives en Viña del Mar"])
        XCTAssertEqual(memory.contextForRequest("quiero ir a la playa"), ["lugar_ciudad: Vives en Viña del Mar"])
        XCTAssertEqual(AboutMe(memory.activeMemories).effects, ["Te recomienda lugares cerca de Viña del Mar."])
        try memory.answer(.lugar, options: [], own: "Entre Lagos")
        XCTAssertEqual(memory.activeMemories.map(\.value), ["Vives en Entre Lagos"], "«Entre» no es «en»")
        try memory.answer(.lugar, options: [], own: "")
        XCTAssertTrue(memory.activeMemories.isEmpty)
        // Con quién o en qué vive no es dónde.
        XCTAssertTrue(AboutMe([fact("casa", "Vives en una casa con patio"), fact("papas", "Vives con tus papás")]).missing.contains(.lugar))
    }

    func testSecretsAreRefusedAndDelicateThingsStayOnThePhone() throws {
        XCTAssertThrowsError(try memory.addFact("mi contraseña es girasol"))
        XCTAssertTrue(memory.activeMemories.isEmpty)
        try memory.addFact("voy a terapia los jueves")
        try memory.answer(.gustos, options: ["leer"], own: "")
        XCTAssertEqual(memory.activeMemories.count, 2)
        XCTAssertEqual(memory.contextForRequest("terapia"), ["gustos_leer: Te gusta leer"])
    }

    // MARK: - Su día

    func testItUnderstandsWhenThePersonWakesAndSleeps() {
        func about(_ text: String...) -> AboutMe { AboutMe(text.enumerated().map { fact("ritmo_\($0.offset)", $0.element, .schedulingRule) }) }
        XCTAssertEqual(about("Te levantas a las 06:00 y entras a trabajar a las 08:00").wakesAt, 360)
        XCTAssertEqual(about("Sueles levantarte alrededor de las 07:30").wakesAt, 450)
        XCTAssertEqual(about("Normalmente te acuestas a las 00:00").sleepsAt, 0)
        XCTAssertEqual(about("Te duermes a las 23:30").sleepsAt, 1410)
        XCTAssertNil(about("Los fines de semana te levantas a las 11:00").wakesAt)
        XCTAssertNil(about("Te levantas temprano").wakesAt)
        // La hora es de lo otro.
        XCTAssertNil(about("Te levantas temprano y te acuestas a las 11").wakesAt)
        XCTAssertEqual(about("Te levantas temprano y te acuestas a las 11").sleepsAt, 1380)
        XCTAssertEqual(about("Te duermes a las 12").sleepsAt, 0)
        XCTAssertEqual(about("Te duermes a las 11:00").sleepsAt, 660, "Trabaja de noche")
        XCTAssertNil(about("Te levantas temprano porque entras a trabajar a las 8").wakesAt)

        XCTAssertTrue(about().hours(from: 480, to: 1260) == (480, 1260), "Sin saberlo, lo de siempre")
        XCTAssertTrue(about("Te levantas a las 06:00", "Te duermes a las 22:00").hours(from: 480, to: 1260) == (420, 1260))
        XCTAssertTrue(about("Te levantas a las 10:30", "Te duermes a las 02:00").hours(from: 480, to: 1260) == (690, 1320))
        // Quien duerme de día no cabe en un solo tramo.
        XCTAssertTrue(about("Te levantas a las 17:00", "Te duermes a las 09:00").hours(from: 480, to: 1260) == (480, 1260))
    }

    func testANewHourReplacesTheOldOne() throws {
        try memory.answerRhythm(wake: 450, sleep: 1410, own: "")
        let later = memory.upsert(fact("ritmo_levantarse", "Te levantas a las 08:00", .schedulingRule))
        memory.forgetOlderHours(than: later)
        XCTAssertEqual(Set(memory.activeMemories.map(\.value)), ["Te levantas a las 08:00", "Te duermes a las 23:30"])

        // Lo que además dice otra cosa no se pierde, y manda lo último.
        memory.upsert(fact("ritmo_dia", "Te levantas a las 06:00 y entras a trabajar a las 08:00", .schedulingRule, at: Date().addingTimeInterval(-86_400)))
        try memory.answerRhythm(wake: 480, sleep: 0, own: "")
        XCTAssertTrue(memory.activeMemories.contains { $0.key == "ritmo_dia" })
        XCTAssertEqual(AboutMe(memory.activeMemories).wakesAt, 480)
        XCTAssertEqual(AboutMe(memory.activeMemories).sleepsAt, 0)
    }

    func testProposalsRespectTheDayAndWhatIsLeftFree() throws {
        func proposal(_ about: AboutMe, day: Int, hour: Int) -> HilanteInitiative? {
            HilanteInitiativePlanner.candidates(tasks: [FocusTask(title: "Lavar el auto", dueDate: date(day))], events: [], now: date(day, hour), calendar: calendar, about: about)
                .first { $0.kind == .scheduleTask }
        }
        let late = AboutMe([fact("ritmo_despertar", "Te levantas a las 10:30", .schedulingRule)])
        guard case .scheduleTask(_, let start, _)? = proposal(late, day: 10, hour: 7)?.proposal else { return XCTFail("Falta la propuesta") }
        XCTAssertEqual(start, date(10, 11, 30))
        guard case .scheduleTask(_, let usual, _)? = proposal(AboutMe([]), day: 10, hour: 7)?.proposal else { return XCTFail("Falta la propuesta") }
        XCTAssertEqual(usual, date(10, 9), "A las 8 todavía no hay dónde")

        let sundays = AboutMe([fact("libre_domingos", "Prefieres dejar libres los domingos", .schedulingRule)])
        XCTAssertNil(proposal(sundays, day: 15, hour: 9), "El domingo se cuida")
        XCTAssertNotNil(proposal(sundays, day: 10, hour: 9))
        XCTAssertTrue(AboutMe([fact("libre_finde", "Prefieres dejar libres los fines de semana", .schedulingRule)]).keepsFree(date(14), calendar: calendar))
        XCTAssertFalse(AboutMe([fact("libre_propio", "Los domingos en la noche", .schedulingRule)]).keepsFree(date(15), calendar: calendar), "No es el día completo")
    }

    func testMessagesDuringTheDayRespectSleep() {
        let hours = AboutMe([fact("ritmo_despertar", "Te levantas a las 11:30", .schedulingRule)]).hours(from: 0, to: 24 * 60)
        let usual = DayNotePlanner.moments(events: [], notes: [], now: date(10, 7), perDay: 3, calendar: calendar)
        let found = DayNotePlanner.moments(events: [], notes: [], now: date(10, 7), perDay: 3, calendar: calendar, hours: hours)
        XCTAssertTrue(usual.contains { calendar.component(.hour, from: $0.at) < 12 })
        XCTAssertFalse(found.isEmpty)
        XCTAssertTrue(found.allSatisfy { calendar.component(.hour, from: $0.at) >= 12 }, "\(found.map(\.at))")
    }

    // MARK: - Lo que encontró la revisión del build 62

    /// «Quieres levantarte a las 6» no es la hora a la que se levanta: borraba la verdadera.
    func testAGoalIsNotTheRealHour() throws {
        try memory.answerRhythm(wake: 510, sleep: 1410, own: "")
        for (key, value) in [("metas_levantarse", "Quieres levantarte a las 06:00"), ("cuesta_dormir", "Te cuesta dormirte a las 23:00")] {
            memory.forgetOlderHours(than: memory.upsert(fact(key, value)))
        }
        let about = AboutMe(memory.activeMemories)
        XCTAssertEqual(about.wakesAt, 510)
        XCTAssertEqual(about.sleepsAt, 1410)
        XCTAssertTrue(AboutMe([fact("cuesta_levantarse", "Te cuesta levantarte temprano")]).missing.contains(.ritmo))
    }

    /// Un gusto no contesta otra pregunta, y dos cosas parecidas no se pisan.
    func testOneAnswerDoesNotHideOrReplaceAnother() throws {
        try memory.answer(.gustos, options: ["amigos", "aire"], own: "")
        XCTAssertEqual(AboutMe(memory.activeMemories).answered, 1)

        try memory.addFact("Mi hija Sofía tiene clases de ballet los lunes")
        try memory.addFact("Mi hija Sofía tiene clases de ballet los viernes a las 5")
        try memory.addFact("Mi hija Sofía tiene clases de ballet los lunes")
        XCTAssertEqual(AboutMe(memory.activeMemories).others.count, 2)

        try memory.answerPerson("Juan", relation: .papa)
        try memory.answerPerson("Juan", relation: .hermano)
        try memory.answerPerson("Juan", relation: nil)
        try memory.answerPerson("Juan", relation: .papa)
        XCTAssertEqual(Set((AboutMe(memory.activeMemories).known[.gente] ?? []).map(\.value)), ["Juan es tu papá", "Juan es tu hermano"])
    }

    /// Lo que corrigió a mano se queda al volver a contestar.
    func testAnsweringAgainKeepsWhatWasCorrected() throws {
        try memory.answer(.gustos, options: ["deporte", "leer"], own: "")
        let sport = try XCTUnwrap(memory.activeMemories.first { $0.value == "Te gusta hacer deporte" })
        try memory.correct(sport.id, to: "Te gusta jugar fútbol los jueves")
        let (options, own) = memory.chosen(.gustos)
        XCTAssertEqual(options, ["leer"])
        try memory.answer(.gustos, options: options.union(["cocinar"]), own: own)
        XCTAssertEqual(Set(memory.activeMemories.map(\.value)), ["Te gusta jugar fútbol los jueves", "Te gusta leer", "Te gusta cocinar"])

        try memory.answer(.energia, options: ["manana"], own: "")
        let best = try XCTUnwrap(memory.activeMemories.first { $0.key == "energia_manana" })
        try memory.correct(best.id, to: "Rindes mejor en la noche")
        XCTAssertEqual(memory.chosen(.energia).options, ["noche"])
    }

    /// Lo que contó conversando aparece al cambiar la respuesta, y la nueva reemplaza a la anterior.
    func testChangingAnAnswerReplacesWhatWasToldInTheConversation() throws {
        memory.upsert(fact("energia", "Rindes mejor en la mañana", .schedulingRule))
        XCTAssertEqual(memory.chosen(.energia).options, ["manana"])
        try memory.answer(.energia, options: ["noche"], own: "")
        XCTAssertEqual(memory.activeMemories.map(\.value), ["Rindes mejor en la noche"])
        XCTAssertEqual(AboutMe(memory.activeMemories).effects, ["Pone lo más difícil en la noche."])

        // «Eres enfermera» no se pierde al marcar «Trabajo»: sale escrito y se queda.
        memory.upsert(fact("ocupacion", "Eres enfermera", .academicContext))
        let (options, own) = memory.chosen(.ocupacion)
        XCTAssertEqual(options, [])
        XCTAssertEqual(own, "Eres enfermera")
        try memory.answer(.ocupacion, options: ["trabajo"], own: own)
        XCTAssertEqual(Set((AboutMe(memory.activeMemories).known[.ocupacion] ?? []).map(\.value)), ["Eres enfermera", "Trabajas"])
    }

    func testNamesReadInTheAgendaAreNotTakenAsPeopleItKnows() throws {
        memory.passivelyLearnFromEvent(title: "Fiesta de fin de año")
        XCTAssertTrue(memory.activeMemories.isEmpty)
        try memory.answerPerson("Fran", relation: .hermana)
        memory.passivelyLearnFromEvent(title: "Almuerzo con Ana")
        memory.passivelyLearnFromEvent(title: "Cumpleaños de Urrutia")
        XCTAssertEqual(Set(AboutMe(memory.activeMemories).strangers.map(\.value)), ["Ana", "Urrutia"])
        // Dijo quién es, o que no es nadie: el próximo evento no lo cambia.
        let urrutia = try XCTUnwrap(memory.activeMemories.first { $0.value == "Urrutia" })
        try memory.correct(urrutia.id, to: "Urrutia es tu amigo del colegio")
        memory.deactivate(id: try XCTUnwrap(memory.activeMemories.first { $0.value == "Ana" }).id)
        memory.passivelyLearnFromEvent(title: "Almuerzo con Urrutia")
        memory.passivelyLearnFromEvent(title: "Almuerzo con Ana")
        let about = AboutMe(memory.activeMemories)
        XCTAssertTrue(about.strangers.isEmpty, "\(about.strangers.map(\.value))")
        XCTAssertEqual(about.known[.gente]?.count, 2)
    }

    func testWhatIsDelicateIsRecognized() {
        for text in ["Soy diabético", "Tengo asma", "Tengo epilepsia", "Tomo pastillas para dormir", "Gano 900 mil pesos al mes", "Debo 3 millones al banco", "Me pagan 1.200.000",
                     "Gano 900k al mes", "Gano 900mil", "Ganas 2.5M", "Te pagan 1500usd", "Debo 3M"] {
            XCTAssertTrue(NovaMemoryPrivacy.isSensitive(key: "otro_x", value: text), text)
        }
        for text in ["Mi clave del banco es 4821", "Mi tarjeta es 4111 1111 1111 1111"] {
            XCTAssertThrowsError(try memory.addFact(text), text)
        }
        for text in ["Estudias psicología", "Trabajas en salud", "Eres profesora de religión", "Debo estudiar 2 horas"] {
            XCTAssertFalse(NovaMemoryPrivacy.isSensitive(key: "ocupacion_x", value: text), text)
        }
        XCTAssertTrue(NovaMemoryPrivacy.isSensitive(key: "ocupacion_x", value: "Eres enfermera y ganas 900 mil"))
        XCTAssertTrue(NovaMemoryPrivacy.isSensitive(key: "gustos_x", value: "Vas al psicólogo"))
        XCTAssertFalse(NovaMemoryPrivacy.isSensitive(key: "gustos_x", value: "Tienes ganas de viajar"))
        XCTAssertTrue(NovaMemoryPrivacy.canRemember("La clave es dormir bien", userText: ""))
    }

    /// «Olvida que Tomás es mi hermano» llega con la clave, que no está en lo que se lee.
    func testForgettingFindsTheMemoryByItsKey() throws {
        try memory.answerPerson("Tomás", relation: .hermano)
        memory.upsert(fact("juan pablo", "Juan Pablo (coordinador)", .personAlias))
        XCTAssertEqual(memory.matching("gente_tomas").map(\.value), ["Tomás es tu hermano"])
        XCTAssertEqual(memory.matching("tomás es tu hermano").count, 1)
        XCTAssertEqual(memory.matching("juan_pablo").count, 1)
        try memory.answerPerson("Mariana", relation: .amiga)
        try memory.answerPerson("Ana", relation: .amiga)
        XCTAssertEqual(memory.matching("ana es tu amiga").map(\.value), ["Ana es tu amiga"])
        try memory.answer(.ocupacion, options: ["trabajo"], own: "Trabajas por turnos")
        XCTAssertEqual(memory.matching("trabajas").map(\.value), ["Trabajas"])
        // La misma clave en otra categoría es el mismo dato, corregido.
        memory.upsert(fact("juan_pablo", "Juan Pablo es tu jefe", .preference))
        XCTAssertEqual(memory.activeMemories.filter { $0.value.contains("Juan Pablo") }.map(\.value), ["Juan Pablo es tu jefe"])
    }

    /// «Los lunes me levanto a las 5» no es la hora de todos los días, y las dos horas juntas se reemplazan juntas.
    func testTheHourOfOneDayIsNotTheUsualOne() throws {
        try memory.answerRhythm(wake: 480, sleep: 1410, own: "")
        memory.forgetOlderHours(than: memory.upsert(fact("ritmo_lunes", "Los lunes te levantas a las 05:00", .schedulingRule)))
        XCTAssertEqual(AboutMe(memory.activeMemories).wakesAt, 480)
        try memory.answerRhythm(wake: 480, sleep: 1410, own: "")
        XCTAssertTrue(memory.activeMemories.contains { $0.key == "ritmo_lunes" })
        XCTAssertEqual(AboutMe([fact("ritmo_x", "De lunes a viernes te levantas a las 07:00", .schedulingRule)]).wakesAt, 420)

        memory.upsert(fact("ritmo", "Te levantas a las 06:00 y te duermes a las 22:00", .schedulingRule))
        try memory.answerRhythm(wake: 540, sleep: 60, own: "")
        XCTAssertEqual(Set(memory.activeMemories.map(\.value)), ["Te levantas a las 09:00", "Te duermes a las 01:00", "Los lunes te levantas a las 05:00"])
    }

    /// Lo que no cabe se dice, y lo que no se muestra no se borra.
    func testLongAnswersAreNeverCutInSilence() throws {
        try memory.answer(.horario, options: [], own: "Clases lunes y miércoles de 10 a 13, martes y jueves de 15 a 18, y trabajo los viernes de 9 a 14 en la cafetería")
        memory.upsert(fact("horario_coro", "Tienes ensayo de coro los miércoles de 19:00 a 21:00", .schedulingRule))
        memory.upsert(fact("horario_voley", "Tienes entrenamiento de vóleibol los martes de 20:00 a 22:00", .schedulingRule))
        let (options, own) = memory.chosen(.horario)
        XCTAssertLessThanOrEqual(own.count, 180)
        try memory.answer(.horario, options: options, own: own)
        let said = memory.activeMemories.map(\.value).joined(separator: " | ")
        for piece in ["cafetería", "coro los miércoles de 19:00 a 21:00", "vóleibol los martes de 20:00 a 22:00"] { XCTAssertTrue(said.contains(piece), said) }
        XCTAssertThrowsError(try memory.addFact(String(repeating: "muy largo ", count: 20))) {
            XCTAssertTrue(NovaMemoryStore.AnswerProblem.message($0).contains("largo"))
        }
    }

    /// «Trabajas de garzón» dice en qué trabaja, no a qué hora.
    func testAJobIsNotASchedule() {
        XCTAssertTrue(AboutMe([fact("ocupacion_garzon", "Trabajas de garzón los fines de semana", .academicContext)]).missing.contains(.horario))
        XCTAssertFalse(AboutMe([fact("ocupacion_x", "Trabajas de 9 a 18", .academicContext)]).missing.contains(.horario))
    }

    /// Corregir solo una tilde no la borra.
    func testCorrectingAnAccentKeepsTheMemory() throws {
        try memory.answer(.gustos, options: ["musica"], own: "")
        try memory.correct(try XCTUnwrap(memory.activeMemories.first).id, to: "Te gusta escuchar Música")
        XCTAssertEqual(memory.activeMemories.map(\.value), ["Te gusta escuchar Música"])
    }

    /// «¿Quién es Ana?»: volver atrás y cambiar la respuesta no la convierte en dos personas.
    func testChangingWhoSomeoneIsReplacesTheAnswer() throws {
        memory.upsert(fact("ana", "Ana", .personAlias, source: "inferred_event"))
        XCTAssertNil(memory.person("Ana"))
        try memory.answerPerson("Ana", relation: .amiga, detail: "del colegio")
        let known = try XCTUnwrap(memory.person("Ana"))
        XCTAssertEqual(known.relation, .amiga)
        XCTAssertEqual(known.detail, "del colegio")
        try memory.answerPerson("Ana", relation: .jefa, corrects: true)
        XCTAssertEqual(memory.activeMemories.map(\.value), ["Ana es tu jefa"])
        // «No es una persona»: tampoco vuelve con el próximo evento.
        memory.deactivate(id: try XCTUnwrap(memory.person("Ana")).memory.id)
        memory.passivelyLearnFromEvent(title: "Almuerzo con Ana")
        XCTAssertTrue(memory.activeMemories.isEmpty)
    }
}
