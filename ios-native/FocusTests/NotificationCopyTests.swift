import XCTest
import UserNotifications
@testable import Focus

/// Los avisos personalizados: qué dicen según el tipo de actividad, el estilo
/// elegido y cuánto falta; qué hacen sus botones; cuándo avisa un pendiente y
/// qué cuenta el resumen de la mañana. Todo es cálculo local: ni red, ni
/// modelo, ni permisos, ni la cola real de avisos del simulador.
@MainActor
final class NotificationCopyTests: XCTestCase {
    private var directory: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var calendar: Calendar!
    private var zone: TimeZone!
    private var day: Date!
    /// 24 horas, para comparar textos completos.
    private let spain = Locale(identifier: "es_ES")
    /// 12 horas, como muchos iPhone de la región.
    private let chile = Locale(identifier: "es_CL")

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Alerts-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        suiteName = "focus.tests.alerts." + UUID().uuidString
        defaults = UserDefaults(suiteName: suiteName)
        zone = TimeZone(identifier: "America/Santiago")!
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = zone
        gregorian.locale = spain
        calendar = gregorian
        // Lunes 21 de diciembre de 2026.
        day = gregorian.date(from: DateComponents(year: 2026, month: 12, day: 21))!
    }

    override func tearDown() async throws {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func at(_ hour: Int, _ minute: Int = 0, dayOffset: Int = 0) -> Date {
        let base = calendar.date(byAdding: .day, value: dayOffset, to: day)!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base)!
    }

    private func alert(_ section: EventSection = .reunion, reminder: Bool = false, minutes: Int = 10, start: Date? = nil,
                       title: String = "Reunión con Ana", note: String? = nil, location: String? = nil,
                       style: NovaPersonality = .focus, name: String? = nil, locale: Locale? = nil) -> NotificationCopy.Text {
        let begin = start ?? at(15)
        return NotificationCopy.event(title: title, section: section, isReminder: reminder,
                                      fireDate: begin.addingTimeInterval(-Double(minutes) * 60), start: begin, note: note,
                                      location: location, style: style, name: name, calendar: calendar,
                                      locale: locale ?? spain)
    }

    // MARK: - El título, dicho en una frase

    func testTheAlertSpeaksInAFullSentenceInsteadOfShowingTheBareTitle() {
        // El ejemplo del dueño: no «Ir a buscar a tu hermano», sino una frase.
        let now = alert(.personal, reminder: true, minutes: 0, title: "Ir a buscar a tu hermano")
        XCTAssertEqual(now.title, "Ya es hora")
        XCTAssertEqual(now.subtitle, "")
        XCTAssertEqual(now.body, "Recuerda que tienes que ir a buscar a tu hermano. Avisa que ya vas en camino.")

        let before = alert(.personal, reminder: true, minutes: 10, title: "Ir a buscar a tu hermano")
        XCTAssertEqual(before.title, "En 10 minutos")
        XCTAssertEqual(before.body, "Recuerda que a las 15:00 tienes que ir a buscar a tu hermano. Avisa a qué hora pasas.")

        // Lo que la persona escribió sobre sí misma pasa a segunda persona.
        XCTAssertEqual(alert(.personal, reminder: true, minutes: 0, title: "Buscar a mi hermano").body,
                       "Recuerda que tienes que buscar a tu hermano. Avisa que ya vas en camino.")
        XCTAssertEqual(alert(.personal, reminder: true, minutes: 0, title: "Ir a buscar a tu hermano", style: .cercana,
                             name: "Martín").body,
                       "Martín, recuerda que tienes que ir a buscar a tu hermano. Verte llegar alegra a cualquiera.")
        XCTAssertEqual(alert(.personal, reminder: true, minutes: 0, title: "Ir a buscar a tu hermano", style: .estrategica).body,
                       "Recuerda que tienes que ir a buscar a tu hermano. Llegar a tiempo también es parte del plan.")
    }

    /// A quien duerme no se le recuerda que tiene que despertar: se le dice la hora.
    func testWakingUpIsSaidAsItWouldBeSaidToSomeoneAsleep() {
        let now = alert(.personal, reminder: true, minutes: 0, start: at(7, 10), title: "Despertarme")
        XCTAssertEqual(now.title, "Es hora de despertarte")
        XCTAssertEqual(now.body, "Son las 7:10.")
        let one = alert(.descanso, minutes: 0, start: at(13), title: "Levantarme de la siesta", style: .cercana, name: "Martín", locale: chile)
        XCTAssertEqual(one.title, "Es hora de levantarte de la siesta")
        XCTAssertTrue(one.body.hasPrefix("Martín, es la 1:00"), one.body)
        XCTAssertFalse(one.body.contains(".."), one.body)
        // Pospuesta, dice la hora que es y no la que era.
        XCTAssertEqual(alert(.personal, reminder: true, minutes: -9, start: at(7), title: "Despertar", style: .estrategica).body, "Son las 7:09.")
        // Antes de la hora se dice como todo lo demás, y levantar pesas no es despertar.
        XCTAssertEqual(alert(.personal, reminder: true, minutes: 10, start: at(7), title: "Despertarme").body, "Recuerda que a las 7:00 tienes que despertarte.")
        XCTAssertEqual(alert(.entrenamiento, minutes: 0, title: "Levantar pesas").title, "Empieza ahora")
    }

    /// A las 3:30, «Empieza ahora» se leía como que ya empezaba la reunión de las 4.
    func testArrivingDoesNotSayThatSomethingStarts() {
        for title in ["Llegar a la reunión de ventas", "Estar en el aeropuerto", "Salir al dentista"] {
            XCTAssertEqual(alert(.reunion, minutes: 0, title: title).title, "Ya es hora", title)
            let late = alert(.reunion, minutes: -10, title: title)
            XCTAssertEqual(late.title, "Sigue pendiente", title)
            XCTAssertTrue(late.body.contains("Era a las 15:00"), late.body)
        }
        XCTAssertEqual(alert(.reunion, minutes: 0, title: "Reunión de ventas").title, "Empieza ahora")
        // Todavía falta para entrar: le sirve repasar, no anotar los acuerdos.
        func closes(_ title: String, with lines: [String]) -> Bool { let body = alert(.reunion, minutes: 0, title: title).body; return lines.contains { body.hasSuffix($0) } }
        XCTAssertTrue(closes("Llegar a la reunión de ventas", with: AlertTheme.meeting.bank.before))
        XCTAssertTrue(closes("Reunión de ventas", with: AlertTheme.meeting.bank.now))
        XCTAssertTrue(closes("Salir a buscar a Leo", with: AlertTheme.pickup.bank.now), "Eso empieza al salir")
        XCTAssertTrue(alert(.reunion, minutes: 10, title: "Llegar a la reunión de ventas").body.hasPrefix("Recuerda que a las 15:00 tienes que llegar a la reunión de ventas."))
    }

    func testTitlesBecomeSomethingThatCanBeSaid() {
        let expected: [(String, String)] = [
            ("Ir a buscar a tu hermano", "tienes que ir a buscar a tu hermano"),
            ("Llamar al banco.", "tienes que llamar al banco"),
            ("  Pagar   la luz  ", "tienes que pagar la luz"),
            ("Estudiar para mi examen", "tienes que estudiar para tu examen"),
            ("Ducharme", "tienes que ducharte"),
            ("Irme a casa", "tienes que irte a casa"),
            ("Cortarme el pelo", "tienes que cortarte el pelo"),
            ("Reunirse con el equipo", "tienes que reunirte con el equipo"),
            ("Reír", "tienes que reír"),
            ("Ver película con Sofi", "tienes que ver película con Sofi"),
            ("Ir", "tienes que ir"),
            // El verbo de la persona no siempre va primero.
            ("Ir a cortarme el pelo", "tienes que ir a cortarte el pelo"),
            ("Levantarme y ducharme", "tienes que levantarte y ducharte"),
            ("Ir a ducharme, vestirme y salir", "tienes que ir a ducharte, vestirte y salir"),
            ("Comprar lo que me falta", "tienes que comprar lo que te falta"),
            ("Cita para cortarme el pelo", "tienes cita para cortarte el pelo"),
            ("Esperar a que confirme Jaime", "tienes que esperar a que confirme Jaime"),
            ("Terminar el informe y perfume de Jaime", "tienes que terminar el informe y perfume de Jaime"),
            ("Tomar la pastilla al acostarme", "tienes que tomar la pastilla al acostarte"),
            ("Lavarme los dientes al levantarme", "tienes que lavarte los dientes al levantarte"),
            ("Salir a correr y luego ducharme", "tienes que salir a correr y luego ducharte"),
            ("Intentar dormirme temprano", "tienes que intentar dormirte temprano"),
            ("Pedir que me lo mande", "tienes que pedir que te lo mande"),
            ("Llamar a Guilherme", "tienes que llamar a Guilherme"),
            ("Charla de Desarme", "tienes charla de Desarme"),
            // Con el verbo en primera persona, cambiar solo el «me» diría «avisar que te atraso».
            ("Avisar que me atraso", "tienes «Avisar que me atraso»"),
            ("Confirmar a qué hora me voy", "tienes «Confirmar a qué hora me voy»"),
            ("Preguntar si me lo llevo", "tienes «Preguntar si me lo llevo»"),
            // Un pronombre pegado al verbo, una orden en «tú» o una vuelta antes de decirlo.
            ("Llamarla mañana", "tienes que llamarla mañana"),
            ("Comprarle regalo a mi mamá", "tienes que comprarle regalo a tu mamá"),
            ("Verlo con Ana", "tienes que verlo con Ana"),
            ("Llama a mamá", "tienes que llamar a mamá"),
            ("Paga la luz", "tienes que pagar la luz"),
            ("Toma agua", "tienes que tomar agua"),
            ("Bebe agua", "tienes que beber agua"),
            ("Duerme temprano", "tienes que dormir temprano"),
            ("Busca a tu hermano", "tienes que buscar a tu hermano"),
            ("Pasa a buscar a mi hermano", "tienes que pasar a buscar a tu hermano"),
            ("Practica piano", "tienes que practicar piano"),
            ("Compra el pan", "tienes que comprar el pan"),
            ("Entrega el informe", "tienes que entregar el informe"),
            ("Visita a la abuela", "tienes que visitar a la abuela"),
            ("Tengo que pagar la luz", "tienes que pagar la luz"),
            ("Debo llamar a mi jefe", "tienes que llamar a tu jefe"),
            ("Recordar llevar paraguas", "tienes que llevar paraguas"),
            ("Recordar a Juan la reunión", "tienes que recordar a Juan la reunión"),
            ("Recordatorio: pagar la luz", "tienes que pagar la luz"),
            ("No olvidar llamar a Ana", "tienes que llamar a Ana"),
            ("Tengo dentista", "tienes dentista"),
            ("Recordatorio dentista", "tienes dentista"),
            ("Entrega de informe", "tienes entrega de informe"),
            ("Práctica de piano", "tienes práctica de piano"),
            ("Visita médica", "tienes visita médica"),
            ("Firma de contrato", "tienes firma de contrato"),
            ("Reunión con Ana", "tienes reunión con Ana"),
            ("Dentista", "tienes dentista"),
            ("FÚTBOL con los chicos", "tienes fútbol con los chicos"),
            ("Clase de yoga", "tienes clase de yoga"),
            ("Charla con Pedro", "tienes charla con Pedro"),
            ("Taller de cerámica", "tienes taller de cerámica"),
            ("Webinar de ventas", "tienes webinar de ventas"),
            ("Cumpleaños de mi mamá", "tienes cumpleaños de tu mamá"),
            ("Mi cita con el doctor", "tienes tu cita con el doctor"),
            ("La clase de inglés", "tienes la clase de inglés"),
            // Ante la duda se cita tal cual: nombres propios, órdenes, frases y lo que no es un verbo.
            ("Javier cumpleaños", "tienes «Javier cumpleaños»"),
            ("Carla dentista", "tienes «Carla dentista»"),
            ("Uber al aeropuerto", "tienes «Uber al aeropuerto»"),
            ("Súper", "tienes «Súper»"),
            ("Bar con amigos", "tienes «Bar con amigos»"),
            ("Poder notarial", "tienes «Poder notarial»"),
            ("Parte médico", "tienes «Parte médico»"),
            ("Arte con niños", "tienes «Arte con niños»"),
            ("Inerte", "tienes «Inerte»"),
            ("Confirme asistencia", "tienes «Confirme asistencia»"),
            ("Compra pan", "tienes «Compra pan»"),
            ("Compra semanal", "tienes «Compra semanal»"),
            ("Toma de muestras", "tienes «Toma de muestras»"),
            ("Carlos cumpleaños", "tienes «Carlos cumpleaños»"),
            ("Charles llega de viaje", "tienes «Charles llega de viaje»"),
            ("Bebé control sano", "tienes «Bebé control sano»"),
            ("No olvidar llaves", "tienes «No olvidar llaves»"),
            ("Voy al dentista", "tienes «Voy al dentista»"),
            ("Base de datos", "tienes «Base de datos»"),
            ("Familiar: cena", "tienes «Familiar: cena»"),
            ("🎂 Cumple de Ana", "tienes «🎂 Cumple de Ana»"),
            ("   ", "tienes un aviso de Focus"),
        ]
        for (title, phrase) in expected {
            XCTAssertEqual(SpokenTitle(title).obligation, phrase, title)
        }
        XCTAssertEqual(SpokenTitle("Informe trimestral").named, "«Informe trimestral»")
        XCTAssertEqual(SpokenTitle("Reunión con mi jefa").named, "«Reunión con tu jefa»")
        XCTAssertEqual(SpokenTitle("").named, "una tarea")
    }

    // MARK: - Texto de una actividad

    func testMomentsFollowHowMuchIsLeft() {
        XCTAssertEqual(NotificationCopy.moment(minutesBefore: 120), .far)
        XCTAssertEqual(NotificationCopy.moment(minutesBefore: 31), .far)
        XCTAssertEqual(NotificationCopy.moment(minutesBefore: 30), .near)
        XCTAssertEqual(NotificationCopy.moment(minutesBefore: 6), .near)
        XCTAssertEqual(NotificationCopy.moment(minutesBefore: 5), .imminent)
        XCTAssertEqual(NotificationCopy.moment(minutesBefore: 1), .imminent)
        XCTAssertEqual(NotificationCopy.moment(minutesBefore: 0), .start)
        XCTAssertEqual(NotificationCopy.moment(minutesBefore: -10), .late)
        XCTAssertEqual(NotificationCopy.minutes(from: at(14, 50), to: at(15)), 10)
        XCTAssertEqual(NotificationCopy.minutes(from: at(15, 10), to: at(15)), -10)
    }

    func testAnEventAlertSaysWhenWhatWhereAndALineOfItsOwn() {
        let text = alert(location: "  Sala 3 ")
        XCTAssertEqual(text.title, "En 10 minutos")
        XCTAssertEqual(text.subtitle, "")
        XCTAssertEqual(text.body, "Recuerda que a las 15:00 tienes reunión con Ana. Ten a mano lo que vas a mostrar.\nLugar: Sala 3")
        XCTAssertEqual(alert().body, "Recuerda que a las 15:00 tienes reunión con Ana. Ten a mano lo que vas a mostrar.",
                       "Sin lugar no queda una línea vacía")
        XCTAssertEqual(alert(.foco, minutes: 5, title: "  ").body,
                       "Recuerda que a las 15:00 tienes un aviso de Focus. Si algo cambió, dímelo y lo muevo.")
    }

    func testTheSameActivityReadsDifferentlyInEachStyle() {
        let lead = "Recuerda que a las 15:00 tienes reunión con Ana. "
        XCTAssertEqual(alert(style: .focus).body, lead + "Ten a mano lo que vas a mostrar.")
        XCTAssertEqual(alert(style: .cercana).body, lead + "Te va a ir bien.")
        XCTAssertEqual(alert(style: .estrategica).body, lead + "Entra con el punto decisivo ya pensado.")
        XCTAssertEqual(alert(minutes: 0, style: .focus).body, "Recuerda que tienes reunión con Ana. Al salir, dime lo que quedó pendiente y lo anoto.")
        XCTAssertEqual(alert(.entrenamiento, title: "Entrenar piernas", style: .focus).body,
                       "Recuerda que a las 15:00 tienes que entrenar piernas. Deja lista tu música.")
        XCTAssertEqual(alert(.descanso, minutes: 0, title: "Pausa", style: .cercana).body,
                       "Recuerda que tienes pausa. Suelta todo un rato.")
        // Un recordatorio puntual habla como recordatorio, sea cual sea su categoría.
        XCTAssertEqual(alert(.reunion, reminder: true, minutes: 0, title: "Llamar al banco", style: .cercana).body,
                       "Recuerda que tienes que llamar al banco. Unos minutos y queda conversado.")
        XCTAssertEqual(alert(.reunion, reminder: true, minutes: 0, title: "Algo", style: .cercana).body, "Recuerda que tienes «Algo». Que no se te pase.")
    }

    func testEveryKindStyleAndMomentSpeaksInNeutralSpanish() {
        let forbidden = ["vos", "tenés", "sos", "querés", "podés", "movelas", "dormí", "disfrutá", "hacelo", "fijate",
                         "mirá", "andá", "hilante", "nova"]
        var seen = Set<String>()
        for section in EventSection.allCases {
            for minutes in [10, 0, -10] {
                var bodies: [String] = []
                for style in NovaPersonality.allCases {
                    // Un título que no dice de qué se trata: habla el tipo de actividad.
                    let text = alert(section, minutes: minutes, title: "Algo", style: style)
                    XCTAssertFalse(text.title.isEmpty, "\(section) \(style) \(minutes)")
                    XCTAssertFalse(text.title.contains("Algo"), "El título del aviso ya no es el de la actividad")
                    XCTAssertTrue(text.body.hasPrefix("Recuerda que "), text.body)
                    XCTAssertTrue(text.body.hasSuffix("."), text.body)
                    let words = text.body.lowercased().components(separatedBy: CharacterSet.letters.inverted)
                    XCTAssertTrue(forbidden.allSatisfy { !words.contains($0) }, text.body)
                    bodies.append(text.body)
                }
                XCTAssertEqual(Set(bodies).count, bodies.count, "Cada estilo dice algo distinto: \(bodies)")
                seen.formUnion(bodies)
            }
        }
        XCTAssertGreaterThanOrEqual(seen.count, 55, "El texto cambia con el tipo de actividad y con el momento")
    }

    func testTheNameAppearsOnlyInTheCloseStyle() {
        XCTAssertEqual(alert(.foco, minutes: 0, title: "Bloque de foco", style: .cercana, name: " Martín ").body,
                       "Martín, recuerda que tienes bloque de foco. Este rato es para ti.")
        XCTAssertEqual(alert(.foco, minutes: 0, title: "Bloque de foco", style: .cercana).body,
                       "Recuerda que tienes bloque de foco. Este rato es para ti.")
        XCTAssertEqual(alert(.foco, minutes: 0, title: "Bloque de foco", style: .cercana, name: "  ").body,
                       "Recuerda que tienes bloque de foco. Este rato es para ti.")
        XCTAssertFalse(alert(.foco, minutes: 0, style: .focus, name: "Martín").body.contains("Martín"))
        XCTAssertFalse(alert(.foco, minutes: 0, style: .estrategica, name: "Martín").body.contains("Martín"))
        XCTAssertFalse(alert(.reunion, style: .cercana, name: "Martín").title.contains("Martín"))
    }

    func testANoteWrittenByThePersonGoesAsItIs() {
        let text = alert(note: " Llevar el contrato ", location: "Sala 3", style: .cercana)
        XCTAssertEqual(text.title, "En 10 minutos")
        XCTAssertEqual(text.body, "Recuerda que a las 15:00 tienes reunión con Ana.\nTu nota: Llevar el contrato\nLugar: Sala 3")
        XCTAssertEqual(alert(note: "Llevar el contrato").body,
                       "Recuerda que a las 15:00 tienes reunión con Ana.\nTu nota: Llevar el contrato")
        XCTAssertEqual(alert(note: "   ").body, alert().body, "Una nota vacía no cuenta")
    }

    func testTheAlertReadsRightBeforeAtAndAfterTheHour() {
        XCTAssertEqual(alert(minutes: 45).title, "En 45 minutos")
        XCTAssertEqual(alert(minutes: 0).title, "Empieza ahora")
        XCTAssertEqual(alert(reminder: true, minutes: 0).title, "Ya es hora")
        let late = alert(minutes: -10)
        XCTAssertEqual(late.title, "Ya empezó")
        XCTAssertEqual(late.body, "Recuerda que tienes reunión con Ana. Empezó a las 15:00. Avisa que vas en camino.")
        let missed = alert(reminder: true, minutes: -10, title: "Llamar al banco")
        XCTAssertEqual(missed.title, "Sigue pendiente")
        XCTAssertEqual(missed.body, "Recuerda que tienes que llamar al banco. Era a las 15:00. Si ya lo hiciste, márcalo como listo.")

        func when(_ date: Date, from fire: Date, locale: Locale? = nil) -> String {
            NotificationCopy.dayAndClock(date, from: fire, calendar: calendar, locale: locale ?? spain)
        }
        XCTAssertEqual(when(at(15), from: at(14, 50)), "a las 15:00")
        XCTAssertEqual(when(at(13), from: at(12)), "a las 13:00")
        XCTAssertEqual(when(at(1), from: at(0, 30)), "a la 1:00")
        // Con reloj de 12 horas la una es «a la 1».
        XCTAssertTrue(when(at(13), from: at(12), locale: chile).hasPrefix("a la 1:00"), when(at(13), from: at(12), locale: chile))
        XCTAssertTrue(when(at(15), from: at(12), locale: chile).hasPrefix("a las 3:00"), when(at(15), from: at(12), locale: chile))
        // Un aviso que suena otro día dice cuál.
        XCTAssertEqual(when(at(9, dayOffset: 1), from: at(9)), "mañana a las 9:00")
        XCTAssertEqual(when(at(0, 10, dayOffset: 1), from: at(23, 40)), "mañana a las 0:10")
        XCTAssertEqual(when(at(9, dayOffset: 4), from: at(9)), "el viernes a las 9:00")
        XCTAssertEqual(when(at(9, dayOffset: 10), from: at(9)), "el 31 de diciembre a las 9:00")
        XCTAssertEqual(alert(minutes: 1_440, start: at(9, dayOffset: 1)).body,
                       "Recuerda que mañana a las 9:00 tienes reunión con Ana. Ten a mano lo que vas a mostrar.")

        XCTAssertEqual(NotificationCopy.lead(1), "En 1 minuto")
        XCTAssertEqual(NotificationCopy.lead(10), "En 10 minutos")
        XCTAssertEqual(NotificationCopy.lead(60), "En 1 hora")
        XCTAssertEqual(NotificationCopy.lead(90), "En 1 h 30 min")
        XCTAssertEqual(NotificationCopy.lead(120), "En 2 horas")
        XCTAssertEqual(NotificationCopy.lead(1_440), "En 1 día")
        XCTAssertEqual(NotificationCopy.lead(2_880), "En 2 días")
    }

    // MARK: - Pendientes con hora

    func testATaskAlertSaysWhatIsDueAndWhenInTheChosenStyle() {
        func text(_ minutes: Int, _ style: NovaPersonality, title: String = "Enviar informe",
                  name: String? = nil) -> NotificationCopy.Text {
            NotificationCopy.task(title: title, fireDate: at(17).addingTimeInterval(-Double(minutes) * 60), dueAt: at(17),
                                  style: style, name: name, calendar: calendar, locale: spain)
        }
        XCTAssertEqual(text(30, .focus), .init(title: "Vence en 30 minutos", subtitle: "",
                                               body: "Recuerda que tienes que enviar informe antes de las 17:00. Revisa el adjunto antes de enviar."))
        XCTAssertEqual(text(30, .cercana, name: "Ana").body,
                       "Ana, recuerda que tienes que enviar informe antes de las 17:00. Todavía estás a tiempo.")
        XCTAssertEqual(text(30, .cercana).body, "Recuerda que tienes que enviar informe antes de las 17:00. Todavía estás a tiempo.")
        XCTAssertEqual(text(10, .estrategica).body,
                       "Recuerda que tienes que enviar informe antes de las 17:00. Si no alcanzas, muévelo ahora y no después.")
        XCTAssertEqual(text(0, .focus), .init(title: "Vence ahora", subtitle: "",
                                              body: "Recuerda que tienes que enviar informe. Se cumple el plazo. Revisa el adjunto antes de enviar."))
        XCTAssertEqual(text(-10, .estrategica), .init(
            title: "Ya venció", subtitle: "",
            body: "Recuerda que tienes que enviar informe. El plazo venció a las 17:00. Decide: terminarlo ya o darle una nueva fecha."))
        // Un pendiente que no empieza con un verbo se nombra tal cual.
        XCTAssertEqual(text(30, .focus, title: "Informe trimestral").body, "Recuerda que «Informe trimestral» vence a las 17:00. Si te falta un dato, pídemelo y lo busco.")
        XCTAssertEqual(text(0, .focus, title: "Informe trimestral").body, "Recuerda que «Informe trimestral» vence ahora. Si te falta un dato, pídemelo y lo busco.")
        XCTAssertEqual(text(-10, .focus, title: "Informe trimestral").body, "Recuerda que «Informe trimestral» venció a las 17:00.")
        XCTAssertEqual(text(30, .focus, title: " ").body, "Recuerda que una tarea vence a las 17:00.")
        XCTAssertEqual(NotificationCopy.task(title: "Pagar la luz", fireDate: at(23, 40), dueAt: at(0, 10, dayOffset: 1),
                                             style: .focus, calendar: calendar, locale: spain).body,
                       "Recuerda que tienes que pagar la luz antes de mañana a las 0:10. Guarda el comprobante.")
    }

    func testAnHourThatEndsInAPeriodDoesNotGetASecondOne() {
        // Con reloj de 12 horas la hora termina en «p. m.»: la frase no lleva otro punto.
        let due = NotificationCopy.task(title: "Pagar la luz", fireDate: at(12, 30), dueAt: at(13), style: .focus,
                                        calendar: calendar, locale: chile).body
        XCTAssertTrue(due.hasPrefix("Recuerda que tienes que pagar la luz antes de la 1:00"), due)
        let lateTask = NotificationCopy.task(title: "Pagar la luz", fireDate: at(13, 10), dueAt: at(13), style: .cercana,
                                             calendar: calendar, locale: chile).body
        let lateEvent = alert(minutes: -10, locale: chile).body
        let missed = alert(reminder: true, minutes: -10, title: "Llamar al banco", locale: chile).body
        var day = NotificationCopy.DayOverview()
        day.commitments = 1
        day.firstTitle = "Reunión con Ana"
        day.firstStart = at(15)
        let summary = NotificationCopy.summary(day, at: at(8), name: nil, style: .cercana, calendar: calendar, locale: chile).body
        for text in [due, lateTask, lateEvent, missed, summary] {
            XCTAssertTrue(text.hasSuffix("."), text)
            XCTAssertFalse(text.contains(".."), text)
        }
        XCTAssertTrue(lateTask.hasSuffix(" Si no alcanzaste, dale otra fecha sin culpa."), lateTask)
        XCTAssertTrue(lateEvent.hasSuffix(" Avisa que vas en camino."), lateEvent)
        XCTAssertTrue(AlertTheme.closings(ofDay: .cercana, isEmpty: false).contains { summary.hasSuffix(" " + $0) }, summary)
    }

    func testOnlyOpenTasksWithDateAndTimeAheadGetOneAlert() {
        let now = at(12)
        func task(_ title: String, _ due: Date?, time: Date? = nil, done: Bool = false, parent: UUID? = nil,
                  linked: UUID? = nil) -> FocusTask {
            FocusTask(title: title, done: done, dueDate: due, dueTime: time, linkedEventId: linked, parentTaskId: parent)
        }
        let active = FocusEvent(title: "Bloque", startTime: at(16), endTime: at(17))
        let finished = FocusEvent(title: "Bloque hecho", startTime: at(9), endTime: at(10), status: .done)
        let far = task("Con margen", day, time: at(17))
        let soon = task("Queda poco", day, time: at(12, 20))
        let now5 = task("Ya casi", day, time: at(12, 5))
        let tomorrow = task("Mañana", at(0, dayOffset: 1), time: at(9))
        let covered = FocusTask(title: "Agendado", dueDate: day, dueTime: at(18))
        var block = FocusEvent(title: "Lo agendado", startTime: at(15), endTime: at(16))
        block.linkedTaskIds = [covered.id]
        let tasks = [
            far, soon, now5, tomorrow, covered,
            task("Sin hora", day), task("Sin fecha", nil, time: at(17)), task("Hecho", day, time: at(17), done: true),
            task("Subtarea", day, time: at(17), parent: UUID()), task("Vencido", day, time: at(11)),
            task("En la agenda", day, time: at(17), linked: active.id),
        ]
        let freed = task("Su bloque ya terminó", day, time: at(19), linked: finished.id)

        let plan = TaskAlert.plan(tasks: tasks + [freed], events: [active, finished, block], now: now, calendar: calendar)

        XCTAssertEqual(plan.map(\.taskID), [now5.id, soon.id, far.id, freed.id, tomorrow.id])
        XCTAssertEqual(plan.map(\.fireDate), [at(12, 5), at(12, 10), at(16, 30), at(18, 30), at(8, 30, dayOffset: 1)])
        XCTAssertEqual(plan.first?.dueAt, at(12, 5))
        XCTAssertEqual(TaskAlert.dueMoment(of: tomorrow, calendar: calendar), at(9, dayOffset: 1),
                       "La hora se toma del reloj y el día de la fecha")
    }

    // MARK: - Lo que el aviso lleva consigo y sus botones

    func testThePayloadSurvivesTheTripThroughTheSystem() throws {
        let payload = AlertPayload(kind: .event, id: UUID(), owner: "yo", title: "Reunión con Ana", moment: at(15),
                                   section: .reunion, isReminder: false, style: .cercana, name: "Martín",
                                   note: nil, location: "Sala 3")
        let copy = try XCTUnwrap(AlertPayload(userInfo: payload.userInfo))
        XCTAssertEqual(copy, payload)
        XCTAssertEqual(payload.userInfo["eventId"] as? String, payload.id.uuidString, "La clave que ya usaba el toque en un aviso")
        XCTAssertNil(payload.userInfo["taskId"])
        XCTAssertEqual(copy.text(firingAt: at(14, 50), calendar: calendar, locale: spain),
                       alert(location: "Sala 3", style: .cercana, name: "Martín"))

        let due = AlertPayload(kind: .task, id: UUID(), owner: "yo", title: "Enviar informe", moment: at(17))
        XCTAssertEqual(AlertPayload(userInfo: due.userInfo), due)
        XCTAssertEqual(due.text(firingAt: at(16, 30), calendar: calendar, locale: spain),
                       .init(title: "Vence en 30 minutos", subtitle: "",
                             body: "Recuerda que tienes que enviar informe antes de las 17:00. Revisa el adjunto antes de enviar."))
        // Un aviso de un build anterior (solo `eventId`) o un consejo no traen nada que rehacer.
        XCTAssertNil(AlertPayload(userInfo: ["eventId": UUID().uuidString]))
        XCTAssertNil(AlertPayload(userInfo: ["dayID": "focus-advice-2026-12-21"]))
    }

    func testEachAlertGetsTheButtonsThatMakeSenseForIt() {
        let categories = Dictionary(FocusAlerts.categories().map { ($0.identifier, $0.actions.map(\.title)) },
                                    uniquingKeysWith: { first, _ in first })
        XCTAssertEqual(categories[FocusAlerts.eventCategory], ["Posponer 10 min"])
        XCTAssertEqual(categories[FocusAlerts.reminderCategory], ["Listo", "Posponer 10 min", "Posponer 1 hora"])
        XCTAssertEqual(categories[FocusAlerts.taskCategory], ["Hecho", "Posponer 10 min", "Posponer 1 hora"])
        XCTAssertEqual(categories[FocusAlerts.alarmCategory], ["Detener", "Posponer 10 min"])
        XCTAssertEqual(categories[FocusAlerts.noteCategory], ["Más así", "Menos así"])
        XCTAssertEqual(categories[FocusAlerts.offerCategory], ["Sí, hazlo", "Más así", "Menos así"])
        XCTAssertEqual(FocusAlerts.snoozeMinutes(for: FocusAlerts.snoozeAction), 10)
        XCTAssertEqual(FocusAlerts.snoozeMinutes(for: FocusAlerts.snoozeLongAction), 60)
        XCTAssertNil(FocusAlerts.snoozeMinutes(for: FocusAlerts.doneAction))
        XCTAssertNil(FocusAlerts.snoozeMinutes(for: UNNotificationDefaultActionIdentifier))
        for action in FocusAlerts.categories().flatMap(\.actions) {
            XCTAssertEqual(action.options.contains(.foreground), [FocusAlerts.yesAction, FocusAlerts.routeAction, FocusAlerts.reachAction].contains(action.identifier),
                           "Abren Focus solo el «sí» a lo que ofrece, donde se lee la respuesta, y los que pasan de largo a otra app")
        }
    }

    func testRequestsCarryTextCategoryAndExactTime() throws {
        let start = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 / 60).rounded(.down) * 60 + 7_200)
        let fire = start.addingTimeInterval(-600)
        var meeting = FocusEvent(title: "Reunión con Ana", startTime: start, endTime: start.addingTimeInterval(3_600),
                                 section: .reunion, location: "Sala 3", reminderOffsets: [10, 0],
                                 reminderNotes: ["Llevar el contrato", ""])
        let noted = FocusAlerts.eventRequest(for: meeting, at: fire, owner: "yo", style: .focus, name: nil)
        XCTAssertEqual(noted.content.title, "En 10 minutos")
        XCTAssertEqual(noted.content.subtitle, "")
        XCTAssertTrue(noted.content.body.hasPrefix("Recuerda que "), noted.content.body)
        XCTAssertTrue(noted.content.body.hasSuffix(" tienes reunión con Ana.\nTu nota: Llevar el contrato\nLugar: Sala 3"),
                      noted.content.body)
        XCTAssertEqual(noted.content.categoryIdentifier, FocusAlerts.eventCategory)
        XCTAssertTrue(noted.identifier.hasPrefix(LocalNotificationService.identifier(for: meeting.id)))
        XCTAssertEqual((noted.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate(), fire)
        XCTAssertNotNil(noted.content.sound)

        let onTime = FocusAlerts.eventRequest(for: meeting, at: start, owner: "yo", style: .focus, name: nil)
        XCTAssertEqual(onTime.content.title, "Empieza ahora")
        XCTAssertEqual(onTime.content.body, "Recuerda que tienes reunión con Ana. Al salir, dime lo que quedó pendiente y lo anoto.\nLugar: Sala 3")
        XCTAssertNotEqual(onTime.identifier, noted.identifier)

        meeting.isReminder = true
        let reminder = FocusAlerts.eventRequest(for: meeting, at: start, owner: "yo", style: .cercana, name: "Martín")
        XCTAssertEqual(reminder.content.categoryIdentifier, FocusAlerts.reminderCategory)
        XCTAssertEqual(try XCTUnwrap(AlertPayload(userInfo: reminder.content.userInfo)).name, "Martín")

        let task = FocusTask(title: "Enviar informe", dueDate: start, dueTime: start)
        let due = FocusAlerts.taskRequest(for: task, alert: TaskAlert(taskID: task.id, fireDate: fire, dueAt: start),
                                          owner: "yo", style: .focus, name: nil)
        XCTAssertEqual(due.identifier, TaskAlert.identifierPrefix + task.id.uuidString)
        XCTAssertEqual(due.content.categoryIdentifier, FocusAlerts.taskCategory)
        XCTAssertEqual(due.content.title, "Vence en 10 minutos")
        XCTAssertTrue(due.content.body.hasPrefix("Recuerda que tienes que enviar informe "), due.content.body)
        XCTAssertEqual(due.content.userInfo["taskId"] as? String, task.id.uuidString)
        XCTAssertNil(due.content.userInfo["eventId"], "Un toque en este aviso no se confunde con el de una actividad")
        for request in [noted, onTime, reminder, due] { XCTAssertTrue(FocusAlerts.isOurs(request.identifier)) }
        XCTAssertFalse(FocusAlerts.isOurs("otra-app-123"))
    }

    /// En los iPhone que no dejan poner alarmas llegaba un aviso corto que no despertaba a nadie.
    @MainActor
    func testAnAlarmThatIsANotificationKeepsRinging() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func alarm(_ title: String, in minutes: Double, _ offsets: [Int] = [0]) -> FocusEvent {
            FocusEvent(title: title, startTime: now.addingTimeInterval(minutes * 60), reminderOffsets: offsets, alarm: true)
        }
        let wake = alarm("Despertar", in: 5), pill = alarm("Pastilla", in: 60), flight = alarm("Vuelo", in: 300, [60, 0])
        let class_ = FocusEvent(title: "Clase", startTime: now.addingTimeInterval(1_200))
        let events = [wake, pill, flight, class_]
        func share(placed: Set<UUID> = [], available: Int = 64) -> LocalNotificationService.Share {
            var plan = LocalNotificationService.QueuePlan(events: events)
            plan.alarms = placed
            return LocalNotificationService.share(plan, events: events.filter { !placed.contains($0.id) }, tasks: [], bookings: [:],
                                                  available: available, now: now)
        }
        func waits(_ share: LocalNotificationService.Share, _ event: FocusEvent) -> [Double] {
            share.rings.filter { $0.eventID == event.id }.map { $0.fireDate.timeIntervalSince($0.alarm) }
        }
        let alone = share()
        XCTAssertEqual(waits(alone, wake), [30, 60, 90, 120, 150, 180, 210])
        XCTAssertEqual(waits(alone, pill).count, 7)
        XCTAssertEqual(waits(alone, flight).count, 7, "Solo las tres alarmas más próximas")
        XCTAssertTrue(waits(alone, class_).isEmpty, "Un aviso normal no se repite")
        XCTAssertEqual(alone.alerts.filter { $0.id == wake.id }.map(\.fireDate), [wake.startTime])
        // La que pone el iPhone solo lleva un respaldo, un minuto después.
        XCTAssertEqual(waits(share(placed: [wake.id]), wake), [60, 90, 120])
        XCTAssertTrue(share(placed: [wake.id]).alerts.allSatisfy { $0.id != wake.id })
        // Con poco lugar no se come los demás avisos, y nunca se repite algo que no va a sonar primero.
        let tight = share(available: 6)
        XCTAssertEqual(tight.rings.count + tight.alerts.count, 6)
        XCTAssertTrue(share(available: 0).rings.isEmpty)

        let first = FocusAlerts.eventRequest(for: wake, at: wake.startTime, owner: "yo", style: .focus, name: nil)
        XCTAssertEqual(first.content.categoryIdentifier, FocusAlerts.alarmCategory)
        XCTAssertNotEqual(first.content.sound, .default)
        XCTAssertNotNil(Bundle.main.url(forResource: "alarma", withExtension: "caf"), "Sin el archivo suena el aviso corto de siempre")
        XCTAssertTrue(first.content.body.hasSuffix("Toca este aviso para que deje de sonar."), first.content.body)
        XCTAssertFalse(AlarmRings.started(first.content.userInfo, by: .distantFuture))
        let rings = alone.rings.filter { $0.eventID == wake.id }
            .map { FocusAlerts.ringRequest($0, for: wake, owner: "yo", style: .focus, name: nil) }
        XCTAssertEqual(Set((rings + [first]).map(\.identifier)).count, 8)
        for ring in rings {
            XCTAssertTrue(FocusAlerts.isOurs(ring.identifier))
            XCTAssertEqual(ring.content.title, first.content.title)
            XCTAssertEqual(ring.content.body, first.content.body)
            // Al detenerla se quitan las que faltan, no las de otra alarma que todavía no empieza.
            XCTAssertTrue(AlarmRings.started(ring.content.userInfo, by: wake.startTime.addingTimeInterval(1)))
            XCTAssertFalse(AlarmRings.started(ring.content.userInfo, by: now))
        }

        // Pospuesta, vuelve a sonar igual de largo.
        let later = FocusAlerts.snoozedRequests(from: first.content.userInfo, minutes: 10, now: now)
        XCTAssertEqual(later.compactMap { ($0.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval },
                       (0..<8).map { 600 + Double($0) * 30 })
        XCTAssertTrue(later.allSatisfy { $0.content.categoryIdentifier == FocusAlerts.alarmCategory })
        let normal = FocusAlerts.eventRequest(for: class_, at: class_.startTime, owner: "yo", style: .focus, name: nil)
        XCTAssertEqual(FocusAlerts.snoozedRequests(from: normal.content.userInfo, minutes: 10, now: now).count, 1)
        XCTAssertEqual(normal.content.sound, .default)
    }

    func testPostponingRebuildsTheAlertForItsNewTime() throws {
        let start = Date().addingTimeInterval(7_200)
        let meeting = FocusEvent(title: "Reunión con Ana", startTime: start, endTime: start.addingTimeInterval(3_600),
                                 section: .reunion, reminderOffsets: [10])
        let original = FocusAlerts.eventRequest(for: meeting, at: start.addingTimeInterval(-600), owner: "yo",
                                                style: .focus, name: nil)

        // Sonó 10 minutos antes y se pospone 10: volverá a sonar a la hora de empezar.
        let again = try XCTUnwrap(FocusAlerts.snoozedRequest(from: original.content.userInfo, minutes: 10,
                                                             now: start.addingTimeInterval(-600)))
        XCTAssertEqual(again.identifier, FocusAlerts.snoozePrefix + meeting.id.uuidString)
        XCTAssertEqual((again.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval, 600)
        XCTAssertEqual((again.trigger as? UNTimeIntervalNotificationTrigger)?.repeats, false)
        XCTAssertEqual(again.content.title, "Empieza ahora")
        let pool = AlertTheme.meeting.closings(.start, style: .focus)
        XCTAssertTrue(pool.contains { again.content.body.hasSuffix(" que tienes reunión con Ana. " + $0) }, again.content.body)
        XCTAssertEqual(again.content.categoryIdentifier, FocusAlerts.eventCategory, "Se puede volver a posponer")
        XCTAssertEqual(AlertPayload(userInfo: again.content.userInfo), AlertPayload(userInfo: original.content.userInfo))

        // Una hora después ya empezó: el texto lo dice.
        let late = try XCTUnwrap(FocusAlerts.snoozedRequest(from: original.content.userInfo, minutes: 60,
                                                            now: start.addingTimeInterval(-600)))
        XCTAssertEqual(late.content.title, "Ya empezó")
        XCTAssertTrue(late.content.body.contains(" que tienes reunión con Ana. Empezó a la"), late.content.body)
        XCTAssertEqual(late.identifier, again.identifier, "Un solo aviso pospuesto por actividad")

        let advice = UNMutableNotificationContent()
        advice.userInfo = ["dayID": "focus-advice-2026-12-21"]
        XCTAssertNil(FocusAlerts.snoozedRequest(from: advice.userInfo, minutes: 10, now: Date()))
        XCTAssertNil(FocusAlerts.snoozedRequest(from: original.content.userInfo, minutes: 0, now: Date()))
    }

    func testAPostponedAlertLastsOnlyWhileItStillApplies() {
        var meeting = FocusEvent(title: "Reunión", startTime: at(15), endTime: at(16))
        var task = FocusTask(title: "Enviar informe", dueDate: day, dueTime: at(17))
        let eventInfo = AlertPayload(kind: .event, id: meeting.id, owner: "yo", title: meeting.title, moment: at(15)).userInfo
        let taskInfo = AlertPayload(kind: .task, id: task.id, owner: "yo", title: task.title, moment: at(17)).userInfo
        func valid(_ info: [String: Any], owner: String = "yo") -> Bool {
            FocusAlerts.snoozeStillValid(info, owner: owner, events: [meeting.id: meeting], tasks: [task.id: task],
                                         calendar: calendar)
        }
        XCTAssertTrue(valid(eventInfo))
        XCTAssertTrue(valid(taskInfo))
        XCTAssertFalse(valid(eventInfo, owner: "otra cuenta"))
        XCTAssertFalse(valid(["eventId": meeting.id.uuidString]))
        XCTAssertFalse(FocusAlerts.snoozeStillValid(eventInfo, owner: "yo", events: [:], tasks: [:]), "Se borró o los avisos se apagaron")

        meeting.status = .done
        task.done = true
        XCTAssertFalse(valid(eventInfo))
        XCTAssertFalse(valid(taskInfo))
        meeting.status = .scheduled
        meeting.startTime = at(16)
        task.done = false
        task.dueTime = at(18)
        XCTAssertFalse(valid(eventInfo), "Si cambió de hora, el aviso viejo ya no sirve")
        XCTAssertFalse(valid(taskInfo))
    }

    func testEventsAndTasksShareTheQueueNearestFirst() {
        let first = UUID(), second = UUID(), third = UUID()
        let reminders = [LocalNotificationService.PlannedReminder(eventID: first, fireDate: at(13)),
                         LocalNotificationService.PlannedReminder(eventID: third, fireDate: at(18))]
        let due = TaskAlert(taskID: second, fireDate: at(16, 30), dueAt: at(17))

        let all = FocusAlerts.plannedAlerts(reminders: reminders, tasks: [due], capacity: 10)
        XCTAssertEqual(all.map(\.id), [first, second, third])
        XCTAssertEqual(all.map(\.fireDate), [at(13), at(16, 30), at(18)])
        XCTAssertEqual(FocusAlerts.plannedAlerts(reminders: reminders, tasks: [due], capacity: 2).map(\.id), [first, second])
        XCTAssertTrue(FocusAlerts.plannedAlerts(reminders: reminders, tasks: [due], capacity: -3).isEmpty)
    }

    func testAChangeOfButtonsReplacesTheQueuedAlert() {
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 12), repeats: false)
        let id = LocalNotificationService.identifier(for: UUID()) + "-1"
        let old = UNMutableNotificationContent()
        old.title = "Llamar al banco"
        let new = UNMutableNotificationContent()
        new.title = "Llamar al banco"
        new.categoryIdentifier = FocusAlerts.reminderCategory
        let changes = LocalNotificationService.queueChanges(
            pending: [UNNotificationRequest(identifier: id, content: old, trigger: trigger)],
            desired: [UNNotificationRequest(identifier: id, content: new, trigger: trigger)])
        XCTAssertEqual(changes.remove, [id])
        XCTAssertEqual(changes.add.map(\.identifier), [id])
    }

    // MARK: - «Listo» y «Hecho» sin abrir Focus

    func testAMarkFromAnAlertIsKeptOnceAndHidesTheReminderInTheWidget() {
        let reminder = WidgetSnapshot.Event(id: UUID(), title: "Llamar al banco", start: at(15), end: nil,
                                            kind: "reminder", pointInTime: true, tint: nil)
        let meeting = WidgetSnapshot.Event(id: UUID(), title: "Reunión", start: at(16), end: at(17),
                                           kind: "reunion", pointInTime: false, tint: nil)
        let task = WidgetSnapshot.Task(id: UUID(), title: "Enviar informe", due: day, dueAt: at(17), priority: 1,
                                       today: false, linkedEvent: nil)
        let snapshot = WidgetSnapshot(owner: "yo", generatedAt: day, events: [reminder, meeting], tasks: [task], name: nil)

        WidgetBridge.mark(id: reminder.id, owner: "yo", isEvent: true, now: at(14, 55), in: defaults)
        WidgetBridge.mark(id: reminder.id, owner: "yo", isEvent: true, now: at(14, 56), in: defaults)
        WidgetBridge.mark(id: task.id, owner: "yo", isEvent: false, now: at(14, 57), in: defaults)
        let queue = WidgetBridge.loadCompletions(from: defaults)
        XCTAssertEqual(queue.map(\.taskID), [reminder.id, task.id], "Repetir «Listo» no duplica ni desmarca")
        XCTAssertEqual(queue.map(\.isEvent), [true, false])

        XCTAssertEqual(WidgetPlanner.agenda(snapshot, completions: queue, now: at(14, 58), calendar: calendar).map(\.title),
                       ["Reunión"])
        XCTAssertEqual(WidgetPlanner.agenda(snapshot, now: at(14, 58), calendar: calendar).count, 2)
        XCTAssertEqual(FocusWidgetEntry(snapshot: snapshot, completions: queue, date: at(14, 58), calendar: calendar)
            .agenda.map(\.title), ["Reunión"])
        // El pendiente marcado desde su aviso se comporta como el marcado en el widget.
        XCTAssertEqual(WidgetPlanner.tasks(snapshot, completions: queue, now: at(14, 57, dayOffset: 0).addingTimeInterval(3),
                                           calendar: calendar).map(\.done), [true])
        XCTAssertTrue(WidgetPlanner.tasks(snapshot, completions: queue, now: at(15), calendar: calendar).isEmpty)
        // La marca de una actividad no toca a un pendiente con el mismo identificador, ni al revés.
        let mixed = [WidgetCompletion(taskID: task.id, owner: "yo", at: at(14), kind: WidgetCompletion.eventKind)]
        XCTAssertEqual(WidgetPlanner.tasks(snapshot, completions: mixed, now: at(15), calendar: calendar).count, 1)
        // El círculo del widget solo alterna la marca de un pendiente.
        WidgetBridge.toggleCompletion(taskID: reminder.id, owner: "yo", now: at(15), in: defaults)
        XCTAssertEqual(WidgetBridge.loadCompletions(from: defaults).count, 3)
    }

    func testMarksSavedByTheWidgetOfThePreviousBuildStillRead() throws {
        let id = UUID()
        let old = try JSONSerialization.data(withJSONObject: [[
            "taskID": id.uuidString, "owner": "yo", "at": at(12).timeIntervalSinceReferenceDate,
        ]])
        let decoded = try JSONDecoder().decode([WidgetCompletion].self, from: old)
        XCTAssertEqual(decoded, [WidgetCompletion(taskID: id, owner: "yo", at: at(12))])
        XCTAssertEqual(decoded.first?.isEvent, false)
    }

    func testTheAppFinishesTheReminderMarkedFromItsAlert() {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        let soon = Date().addingTimeInterval(3_600)
        let reminder = FocusEvent(title: "Llamar al banco", startTime: soon, section: .reminder, isReminder: true)
        let meeting = FocusEvent(title: "Reunión", startTime: soon, endTime: soon.addingTimeInterval(3_600))
        let task = FocusTask(title: "Enviar informe", dueDate: soon, dueTime: soon)
        XCTAssertTrue(store.addEvent(reminder))
        XCTAssertTrue(store.addEvent(meeting))
        XCTAssertTrue(store.addTask(task))
        let markedAt = Date().addingTimeInterval(-120)
        WidgetBridge.mark(id: reminder.id, owner: store.widgetOwner, isEvent: true, now: markedAt, in: defaults)
        // Una reunión no se da por hecha desde un aviso: su marca se descarta.
        WidgetBridge.mark(id: meeting.id, owner: store.widgetOwner, isEvent: true, now: markedAt, in: defaults)
        WidgetBridge.mark(id: task.id, owner: store.widgetOwner, isEvent: false, now: markedAt, in: defaults)

        XCTAssertEqual(store.applyWidgetCompletions(queue: defaults), 2)

        XCTAssertEqual(store.events.first { $0.id == reminder.id }?.status, .done)
        XCTAssertEqual(store.events.first { $0.id == meeting.id }?.status, .scheduled)
        XCTAssertEqual(store.tasks.first { $0.id == task.id }?.done, true)
        XCTAssertEqual(store.tasks.first { $0.id == task.id }?.doneAt, markedAt)
        XCTAssertTrue(WidgetBridge.loadCompletions(from: defaults).isEmpty)
        XCTAssertEqual(store.applyWidgetCompletions(queue: defaults), 0)

        // Un toque sin querer en el aviso se deshace al abrir la app.
        XCTAssertEqual(store.pendingChange?.text, "Completaste 2 cosas")
        XCTAssertTrue(store.pendingChange.map { store.undoChange($0) } ?? false)
        XCTAssertEqual(store.events.first { $0.id == reminder.id }?.status, .scheduled)
        XCTAssertEqual(store.tasks.first { $0.id == task.id }?.done, false)
        // Lo marcado hace horas ya no se ofrece.
        WidgetBridge.mark(id: reminder.id, owner: store.widgetOwner, isEvent: true, now: Date().addingTimeInterval(-7_200), in: defaults)
        XCTAssertEqual(store.applyWidgetCompletions(queue: defaults), 1)
        XCTAssertFalse(store.canUndo)
    }

    /// «Buscar a mi hermano» no es un recordatorio, pero su aviso trae el botón: al tocarlo decía «Hecho» y en Focus seguía pendiente.
    func testTheButtonOfAnActivityFinishesItToo() {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false), now = Date()
        let errand = FocusEvent(title: "Buscar a mi hermano", startTime: now)
        XCTAssertNotNil(AlertCard.state(errand).done)
        XCTAssertTrue(store.addEvent(errand))
        WidgetBridge.mark(id: errand.id, owner: store.widgetOwner, isEvent: true, now: now, in: defaults)
        XCTAssertEqual(store.applyWidgetCompletions(queue: defaults), 1)
        XCTAssertEqual(store.events.first?.status, .done)
        XCTAssertEqual(store.pendingChange?.text, "Completaste «Buscar a mi hermano»")
        XCTAssertTrue(store.pendingChange.map { store.undoChange($0) } ?? false)
        XCTAssertEqual(store.events.first?.status, .scheduled)
    }

    /// «Listo» en el aviso de hoy cierra también el de ayer: aparecía en rojo, como si no se hubiera marcado.
    func testDoneOnARepeatedReminderClosesTheOnesBefore() {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        let pills = [-2, -1, 0].map { FocusEvent(title: "Pastilla", startTime: Date().addingTimeInterval(Double($0) * 86_400 - 60), isReminder: true) }
        for pill in pills { store.addEvent(pill) }
        WidgetBridge.mark(id: pills[2].id, owner: store.widgetOwner, isEvent: true, now: Date(), in: defaults)
        XCTAssertEqual(store.applyWidgetCompletions(queue: defaults), 1)
        XCTAssertTrue(store.events.allSatisfy { $0.status == .done })
    }

    /// El toque lleva a esa actividad: la de mañana y el aviso de ayer están en Agenda, no en Hoy.
    func testATapOnAnActivityAlertGoesToItsDay() {
        let now = Date(), nav = NavigationCoordinator()
        let today = FocusEvent(title: "Clase", startTime: now), tomorrow = FocusEvent(title: "Dentista", startTime: now.addingTimeInterval(86_400))
        let unmarked = FocusEvent(title: "Pastilla", startTime: now.addingTimeInterval(-86_400), isReminder: true)
        for (id, tab, day) in [(tomorrow.id, MainTab.calendario, Calendar.current.startOfDay(for: tomorrow.startTime)),
                               (unmarked.id, .calendario, Calendar.current.startOfDay(for: unmarked.startTime)),
                               (today.id, .miDia, nil), (UUID(), .miDia, nil)] as [(UUID, MainTab, Date?)] {
            nav.showSettings = true
            nav.pendingCalendarDate = nil
            nav.selectedTab = .nova
            nav.openEvent(id, events: [today, tomorrow, unmarked], now: now)
            XCTAssertEqual(nav.selectedTab, tab)
            XCTAssertEqual(nav.pendingCalendarDate, day)
            XCTAssertFalse(nav.showSettings)
        }
    }

    /// El de ese día abre Hoy; el que avisa antes, la pestaña Focus, donde está para preparar el regalo.
    func testATapOnABirthdayAlertGoesWhereItIsShown() {
        let nav = NavigationCoordinator()
        func due(_ days: Int) -> Birthdays.Next { .init(person: Birthday(name: "Ana", month: 3, day: 10), date: Date(), days: days, turning: nil) }
        for (birthdays, tab) in [([due(7)], MainTab.nova), ([due(0)], .miDia), ([due(0), due(3)], .miDia), ([], .miDia)] {
            nav.showSettings = true
            nav.conversing = true
            nav.openBirthdays(birthdays)
            XCTAssertEqual(nav.selectedTab, tab)
            XCTAssertFalse(nav.showSettings)
            if tab == .nova { XCTAssertFalse(nav.conversing) }
        }
    }

    /// Quien solo mira los avisos se entera de que los de todos los días se acaban.
    func testTheLastAlertOfASeriesSaysSo() {
        let event = FocusEvent(title: "Tomar la pastilla", startTime: at(8, dayOffset: 1), isReminder: true, reminderOffsets: [10, 0])
        func body(_ minutes: Double, ends: Bool) -> String {
            FocusAlerts.eventRequest(for: event, at: event.startTime.addingTimeInterval(-minutes * 60), owner: "yo", style: .focus, name: nil,
                                     endsSeries: ends).content.body
        }
        XCTAssertEqual(body(0, ends: true), body(0, ends: false) + "\nEs el último de esta serie: abre Focus si quieres seguir.")
        XCTAssertEqual(body(10, ends: true), body(10, ends: false), "Lo dice el que suena a la hora")
        // A quien ya dijo que no, Focus no le ofrece nada al abrir.
        let refused = FocusAlerts.eventRequest(for: event, at: event.startTime, owner: "yo", style: .focus, name: nil, endsSeries: true, offersMore: false)
        XCTAssertEqual(refused.content.body, body(0, ends: false) + "\nEs el último de esta serie.")
    }

    func testATapOnATaskAlertOpensThatTask() {
        let nav = NavigationCoordinator()
        var task = FocusTask(title: "Enviar informe")
        nav.showSettings = true
        nav.openTask(task.id, tasks: [task])
        XCTAssertEqual(nav.selectedTab, .tareas)
        XCTAssertEqual(nav.pendingAdviceTaskID, task.id)
        XCTAssertFalse(nav.showSettings)
        task.done = true
        nav.openTask(task.id, tasks: [task])
        XCTAssertEqual(nav.selectedTab, .tareas)
        XCTAssertNil(nav.pendingAdviceTaskID, "Si ya está hecho, basta con mostrar la lista")
    }

    // MARK: - Resumen de la mañana

    private func sampleDay() -> (events: [FocusEvent], tasks: [FocusTask]) {
        let lesson = FocusEvent(title: "Clase", startTime: at(9), endTime: at(10), section: .estudio)
        let meeting = FocusEvent(title: "Reunión con Ana", startTime: at(15), endTime: at(16))
        let call = FocusEvent(title: "Llamar al banco", startTime: at(12), section: .reminder, isReminder: true)
        let cancelled = FocusEvent(title: "Cancelada", startTime: at(11), endTime: at(12), status: .cancelled)
        let early = FocusEvent(title: "Madrugada", startTime: at(6), endTime: at(7))
        let tomorrow = FocusEvent(title: "Dentista", startTime: at(10, dayOffset: 1), endTime: at(11, dayOffset: 1),
                                  section: .personal)
        let report = FocusTask(title: "Enviar informe", dueDate: day)
        let late = FocusTask(title: "Renovar licencia", dueDate: at(0, dayOffset: -2))
        let done = FocusTask(title: "Hecho", done: true, dueDate: day)
        let child = FocusTask(title: "Subtarea", dueDate: day, parentTaskId: report.id)
        var scheduled = FocusTask(title: "Agendado", dueDate: day)
        scheduled.linkedEventId = meeting.id
        return ([meeting, lesson, call, cancelled, early, tomorrow], [report, late, done, child, scheduled])
    }

    /// «No contestan»: el asistente recibe el último aviso que sonó, y solo si es de esta cuenta y de hace poco.
    func testTheAssistantKnowsWhichAlertThePersonIsAnswering() throws {
        let call = FocusEvent(title: "Llamar al banco", startTime: at(17), isReminder: true)
        let class_ = FocusEvent(title: "Clase de inglés", startTime: at(16))
        func heard(_ event: FocusEvent, owner: String = "yo", closing: String? = nil) throws -> (alert: NovaService.HeardAlert, owner: String) {
            let content = FocusAlerts.eventRequest(for: event, at: event.startTime, owner: owner, style: .cercana, name: nil, closing: closing).content
            return try XCTUnwrap(LocalNotificationService.heard(content.userInfo, saying: content.body, at: event.startTime))
        }
        let both = try [heard(class_), heard(call, closing: "Si no contestan, dime y te lo recuerdo más tarde.")]
        let last = try XCTUnwrap(LocalNotificationService.latest(both, owner: "yo", now: at(17, 4)))
        XCTAssertEqual(last.id, call.id.uuidString)
        XCTAssertEqual(last.title, "Llamar al banco")
        XCTAssertEqual(last.text, "Recuerda que tienes que llamar al banco. Si no contestan, dime y te lo recuerdo más tarde.")
        XCTAssertEqual(last.at, Int(at(17).timeIntervalSince1970 * 1_000))
        // Antes de que suene, el último es el anterior; dos horas después, ninguno; y nunca el de otra cuenta.
        XCTAssertEqual(LocalNotificationService.latest(both, owner: "yo", now: at(16, 30))?.title, "Clase de inglés")
        XCTAssertNil(LocalNotificationService.latest(both, owner: "yo", now: at(19, 1)))
        XCTAssertNil(LocalNotificationService.latest(both, owner: "otra", now: at(17, 4)))
        // El resumen de la mañana o un mensaje de Focus no son de ninguna actividad.
        XCTAssertNil(LocalNotificationService.heard(["note": UUID().uuidString, "owner": "yo"], saying: "Hola", at: at(17)))
    }

    func testTheSummaryTellsWhatTheDayBrings() {
        let data = sampleDay()
        let overview = MorningSummary.overview(events: data.events, tasks: data.tasks, from: at(8), day: day,
                                               nextDay: at(0, dayOffset: 1), calendar: calendar)
        XCTAssertEqual(overview.commitments, 2, "Lo cancelado y lo que ya terminó no cuentan")
        XCTAssertEqual(overview.reminders, 1)
        XCTAssertEqual(overview.tasks, 1, "Ni lo hecho, ni las subtareas, ni lo que ya está en la agenda")
        XCTAssertEqual(overview.overdue, 1)
        XCTAssertEqual(overview.firstTitle, "Clase")
        XCTAssertEqual(overview.firstStart, at(9))

        let text = NotificationCopy.summary(overview, at: at(8), name: "Martín", style: .focus, calendar: calendar, locale: spain)
        XCTAssertEqual(text.title, "Buenos días, Martín")
        XCTAssertTrue(text.subtitle.hasPrefix("Lunes"), text.subtitle)
        XCTAssertTrue(text.subtitle.contains("21") && text.subtitle.contains("diciembre"), text.subtitle)
        XCTAssertEqual(text.body, "Hoy tienes 2 compromisos, 1 recordatorio y 1 tarea. Lo primero es «Clase» a las 9:00. "
                       + "Tienes 1 tarea atrasada.")
        XCTAssertEqual(NotificationCopy.summary(overview, at: at(8), name: nil, style: .focus, calendar: calendar,
                                                locale: spain).title, "Buenos días")
    }

    func testTheSummaryClosesInTheChosenStyleAndHandlesAFreeDay() {
        var busy = NotificationCopy.DayOverview()
        busy.commitments = 1
        busy.firstTitle = "Clase"
        busy.firstStart = at(13)
        func body(_ day: NotificationCopy.DayOverview, _ style: NovaPersonality, locale: Locale? = nil) -> String {
            NotificationCopy.summary(day, at: at(8), name: nil, style: style, calendar: calendar, locale: locale ?? spain).body
        }
        XCTAssertEqual(body(busy, .focus), "Hoy tienes 1 compromiso. Lo primero es «Clase» a las 13:00.")
        func closing(_ style: NovaPersonality, isEmpty: Bool, after start: String, in text: String) {
            XCTAssertTrue(AlertTheme.closings(ofDay: style, isEmpty: isEmpty).contains { text == start + " " + $0 }, text)
        }
        closing(.cercana, isEmpty: false, after: "Hoy tienes 1 compromiso. Lo primero es «Clase» a las 13:00.", in: body(busy, .cercana))
        closing(.estrategica, isEmpty: false, after: "Hoy tienes 1 compromiso. Lo primero es «Clase» a las 13:00.", in: body(busy, .estrategica))
        XCTAssertTrue(body(busy, .focus, locale: chile).contains("«Clase» a la 1:00"), body(busy, .focus, locale: chile))

        var free = NotificationCopy.DayOverview()
        XCTAssertEqual(body(free, .focus), "Hoy no tienes nada en la agenda.")
        closing(.cercana, isEmpty: true, after: "Hoy no tienes nada en la agenda.", in: body(free, .cercana))
        closing(.estrategica, isEmpty: true, after: "Hoy no tienes nada en la agenda.", in: body(free, .estrategica))
        // Cada mañana cierra distinto, hasta que pasaron todas.
        let week = (0..<7).map { NotificationCopy.summary(free, at: at(8, dayOffset: $0), name: nil, style: .cercana, calendar: calendar, locale: spain).body }
        XCTAssertEqual(Set(week).count, 7, "\(week)")
        free.overdue = 2
        XCTAssertEqual(body(free, .focus), "Hoy no tienes nada en la agenda. Tienes 2 tareas atrasadas.")
        var tasksOnly = NotificationCopy.DayOverview()
        tasksOnly.tasks = 3
        XCTAssertEqual(body(tasksOnly, .focus), "Hoy tienes 3 tareas.")
    }

    func testSummariesAreQueuedForTheNextMorningsOnly() {
        let data = sampleDay()
        func plan(now: Date, minutes: Int = 8 * 60) -> [MorningSummary] {
            MorningSummary.plan(events: data.events, tasks: data.tasks, minutes: minutes, name: "Martín", style: .focus,
                                now: now, calendar: calendar, locale: spain)
        }
        let early = plan(now: at(7))
        XCTAssertEqual(early.map(\.id), ["focus-summary-2026-12-21", "focus-summary-2026-12-22", "focus-summary-2026-12-23"])
        XCTAssertEqual(early.map(\.fireDate), [at(8), at(8, dayOffset: 1), at(8, dayOffset: 2)])
        XCTAssertTrue(early[0].text.body.hasPrefix("Hoy tienes 2 compromisos, 1 recordatorio y 1 tarea."), early[0].text.body)
        // Mañana: solo el dentista, y lo de hoy que siga sin hacer ya cuenta como atrasado.
        XCTAssertEqual(early[1].text.body, "Hoy tienes 1 compromiso. Lo primero es «Dentista» a las 10:00. "
                       + "Tienes 3 tareas atrasadas.")
        XCTAssertTrue(early[1].text.subtitle.hasPrefix("Martes"), early[1].text.subtitle)
        XCTAssertTrue(early[2].text.body.hasPrefix("Hoy no tienes nada en la agenda."), early[2].text.body)
        // A quien no lo pidió no se le avisa de un día vacío.
        XCTAssertEqual(MorningSummary.plan(events: data.events, tasks: data.tasks, minutes: 8 * 60, name: nil, style: .focus, now: at(7),
                                           calendar: calendar, locale: spain, skippingEmptyDays: true).map(\.id),
                       ["focus-summary-2026-12-21", "focus-summary-2026-12-22"])

        let afterwards = plan(now: at(8))
        XCTAssertEqual(afterwards.map(\.fireDate), [at(8, dayOffset: 1), at(8, dayOffset: 2), at(8, dayOffset: 3)],
                       "La de hoy ya pasó: quedan las tres siguientes")
        // A las 9:30 la clase ya empezó: sigue contando, pero lo primero es lo que viene.
        let late = plan(now: at(7), minutes: 9 * 60 + 30)
        XCTAssertEqual(late.first?.fireDate, at(9, 30))
        XCTAssertTrue(late[0].text.body.contains("Lo primero es «Llamar al banco» a las 12:00."), late[0].text.body)
        // Fuera del rango de la mañana se ajusta al más cercano.
        XCTAssertEqual(plan(now: at(1), minutes: 2 * 60).first?.fireDate, at(5))
        XCTAssertEqual(plan(now: at(1), minutes: 20 * 60).first?.fireDate, at(11, 59))
    }

    func testTheSummaryRequestIsSilentAndRecognisable() {
        let summary = MorningSummary(id: MorningSummary.identifierPrefix + "2026-12-21", fireDate: Date().addingTimeInterval(3_600),
                                     text: .init(title: "Buenos días, Martín", subtitle: "Lunes, 21 de diciembre",
                                                 body: "Hoy tienes 1 compromiso."))
        let request = FocusAlerts.summaryRequest(summary, owner: "yo")
        XCTAssertEqual(request.identifier, summary.id)
        XCTAssertEqual(request.content.title, "Buenos días, Martín")
        XCTAssertEqual(request.content.subtitle, "Lunes, 21 de diciembre")
        XCTAssertEqual(request.content.body, "Hoy tienes 1 compromiso.")
        XCTAssertEqual(request.content.interruptionLevel, .passive)
        XCTAssertNil(request.content.sound)
        XCTAssertTrue(request.content.categoryIdentifier.isEmpty, "Sin botones: no hay nada que posponer")
        XCTAssertTrue(FocusAlerts.isOurs(request.identifier))
        XCTAssertNil(AlertPayload(userInfo: request.content.userInfo))
    }

    func testTheSummaryComesOnItsOwnUntilThePersonTurnsItOff() throws {
        XCTAssertTrue(AppSettings.defaults.morningSummaryOn)
        var settings = AppSettings.defaults
        settings.morningSummaryEnabled = true
        settings.morningSummaryMinutes = 7 * 60 + 15
        let copy = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertTrue(copy.morningSummaryOn)
        XCTAssertEqual(copy.morningSummaryMinutes, 7 * 60 + 15)
        settings.morningSummaryEnabled = false
        XCTAssertFalse(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).morningSummaryOn)

        // Los ajustes guardados antes de que existiera el resumen siguen leyéndose.
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(AppSettings.defaults)) as? [String: Any])
        legacy.removeValue(forKey: "morningSummaryEnabled")
        legacy.removeValue(forKey: "morningSummaryMinutes")
        let old = try JSONDecoder().decode(AppSettings.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertTrue(old.morningSummaryOn)

        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertTrue(store.updateSettings { $0.morningSummaryMinutes = 6 * 60 + 30 })
        XCTAssertEqual(store.morningSummaryTime, 6 * 60 + 30)
        XCTAssertTrue(store.updateSettings { $0.morningSummaryMinutes = 23 * 60 })
        XCTAssertEqual(store.morningSummaryTime, 11 * 60 + 59)
    }

    // MARK: - De una hora a otra

    /// Los espacios que pone iOS alrededor de la raya y de «p. m.» cambian con el país y la versión.
    private func plain(_ text: String) -> String { text.components(separatedBy: .whitespaces).joined() }

    func testARangeSaysOnlyTheHours() {
        func range(_ start: Date, _ end: Date, _ locale: Locale) -> String { plain(NotificationCopy.range(start, end, locale: locale, timeZone: zone)) }
        XCTAssertEqual(range(at(15), at(16), spain), "15:00–16:00")
        XCTAssertEqual(range(at(15), at(16), chile), "3:00–4:00p.m.")
        XCTAssertEqual(range(at(10, 15), at(22), chile), "10:15a.m.–10:00p.m.")
        // Una fiesta que cruza la medianoche decía «26-12-2026, 11:00 p.m. a el 27-12-2026, 1:00 a.m.».
        XCTAssertEqual(range(at(23), at(1, dayOffset: 1), chile), "11:00p.m.–1:00a.m.")
        XCTAssertEqual(range(at(20), at(0, dayOffset: 1), spain), "20:00–0:00")
        // Un viaje de varios días sí dice cuándo termina.
        XCTAssertTrue(range(at(10), at(18, dayOffset: 3), spain).hasPrefix("10:00–24dic"), range(at(10), at(18, dayOffset: 3), spain))
        XCTAssertTrue(range(at(10), at(18, dayOffset: 3), spain).hasSuffix("18:00"))
    }

    func testARangeInsideASentence() {
        func said(_ start: Date, _ end: Date, _ locale: Locale) -> String {
            NotificationCopy.fromTo(start, end, locale: locale, timeZone: zone).components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
                // iOS 17 escribe «p. m.» y iOS 26 «p.m.».
                .replacingOccurrences(of: ". m.", with: ".m.")
        }
        XCTAssertEqual(said(at(15), at(16), spain), "de 15:00 a 16:00")
        XCTAssertEqual(said(at(15), at(16), chile), "de 3:00 a 4:00 p.m.")
        XCTAssertEqual(said(at(11, 30), at(12, 30), chile), "de 11:30 a.m. a 12:30 p.m.")
        XCTAssertEqual(said(at(23), at(1, dayOffset: 1), chile), "de 11:00 p.m. a 1:00 a.m.")
        let party = FocusEvent(title: "Fiesta", startTime: at(23), endTime: at(1, dayOffset: 1))
        XCTAssertFalse(party.timeRangeLabel.contains("2026"), party.timeRangeLabel)
    }

    // MARK: - Focus escribe primero, por el nombre

    func testTheGreetingOfTheDayUsesTheName() {
        let events = [FocusEvent(title: "Clase", startTime: at(9), endTime: at(10), section: .estudio)]
        func brief(_ name: String?, at now: Date) -> String? {
            HilanteInitiativePlanner.candidates(tasks: [], events: events, now: now, calendar: calendar, name: name)
                .first { $0.kind == .morningBrief }?.message
        }
        XCTAssertEqual(brief("Martín", at: at(8)), "Buenos días, Martín. Hoy tienes 1 compromiso. Lo próximo es «Clase» a las 09:00.")
        XCTAssertEqual(brief(nil, at: at(8)), "Buenos días. Hoy tienes 1 compromiso. Lo próximo es «Clase» a las 09:00.")
        XCTAssertEqual(brief("  ", at: at(8)), "Buenos días. Hoy tienes 1 compromiso. Lo próximo es «Clase» a las 09:00.")
        let evening = [FocusEvent(title: "Cena", startTime: at(21), endTime: at(22), section: .personal)]
        XCTAssertEqual(HilanteInitiativePlanner.candidates(tasks: [], events: evening, now: at(20), calendar: calendar, name: "Ana")
            .first { $0.kind == .morningBrief }?.message, "Buenas noches, Ana. Hoy todavía tienes «Cena» a las 21:00.")
    }
}
