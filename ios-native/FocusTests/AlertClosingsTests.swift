import XCTest
import UserNotifications
@testable import Focus

/// Con qué termina cada aviso: que venga al caso, que haya muchas y que no se repitan. Todo es cálculo local.
@MainActor
final class AlertClosingsTests: XCTestCase {
    private let moments: [NotificationCopy.Moment] = [.far, .near, .imminent, .start, .late]
    private let start = Date(timeIntervalSince1970: 1_798_300_800)

    private func lines(_ style: NovaPersonality) -> Set<String> {
        Set(AlertTheme.allCases.flatMap { theme in moments.flatMap { theme.closings($0, style: style) } })
    }

    private func theme(_ title: String, _ section: EventSection = .personal, reminder: Bool = false) -> AlertTheme {
        AlertTheme(title: title, section: section, isReminder: reminder)
    }

    /// El dueño pidió al menos 100, según lo que haya que hacer.
    func testEveryStyleHasManyMoreThanAHundred() {
        for style in NovaPersonality.allCases { XCTAssertGreaterThanOrEqual(lines(style).count, 200, "\(style)") }
        XCTAssertGreaterThanOrEqual(lines(.cercana).count, 400)
        XCTAssertFalse(NovaPersonality.allCases.contains { lines($0).contains("Ve con calma.") })
        // Lo que no se entiende por el título también tiene de dónde elegir.
        for moment in [NotificationCopy.Moment.near, .start] { XCTAssertGreaterThanOrEqual(AlertTheme.personal.closings(moment, style: .cercana).count, 8) }
    }

    func testEveryLineIsShortNeutralAndEndsLikeASentence() {
        let words = ["vos", "tenés", "sos", "querés", "podés", "movelas", "dormí", "disfrutá", "hacelo", "fijate", "mirá", "andá", "decime", "ponete", "hilante", "nova",
                     // Focus no sabe cómo tratar a cada persona.
                     "tranquila", "preparada", "atento", "bienvenido", "bienvenida", "cansado", "cansada", "listos y listas"]
        let days = NovaPersonality.allCases.flatMap { AlertTheme.closings(ofDay: $0, isEmpty: true) + AlertTheme.closings(ofDay: $0, isEmpty: false) }
        let tasks = NovaPersonality.allCases.flatMap { style in moments.flatMap { AlertTheme.closings(due: "Algo", $0, style: style) } }
        for line in NovaPersonality.allCases.reduce(into: Set(days + tasks), { $0.formUnion(lines($1)) }) {
            XCTAssertTrue(line.hasSuffix(".") && !line.hasSuffix(".."), line)
            XCTAssertLessThanOrEqual(line.count, 66, line)
            XCTAssertEqual(line.first?.isUppercase, true, line)
            let said = Set(line.lowercased().components(separatedBy: CharacterSet.letters.inverted))
            XCTAssertTrue(said.isDisjoint(with: words), line)
        }
    }

    /// «Habla en la cancha: ayuda a todos», «Calienta unos minutos»: a quien lo hace le parece obvio (pedido del dueño, 28-12-2026).
    func testNoAlertExplainsHowToDoTheActivity() {
        let teaches = ["calienta", "estira", "hidrát", "toma agua", "come algo", "liviano", "postura", "en la cancha", "de a poco y", "en voz alta", "escucha primero", "habla más", "apuntes y",
                       "temporizador", "pausa corta", "repite lo", "sin mirar los apuntes", "di primero", "ejercicios", "suelta los hombros", "borrador", "más difícil", "destraba", "te rinde hoy",
                       "con responsables", "pregunta pensada", "por escrito", "a la vez", "pon música y se", "vez en cuando hace bien", "siempre ayuda", "rinde el doble", "respira"]
        let said = NovaPersonality.allCases.flatMap { lines($0) + AlertTheme.closings(ofDay: $0, isEmpty: true) + AlertTheme.closings(ofDay: $0, isEmpty: false) }
        for line in Set(said) { XCTAssertFalse(teaches.contains { line.lowercased().contains($0) }, line) }
        // Lo que ofrece es algo que Focus hace: se le contesta y queda hecho.
        XCTAssertEqual(AlertTheme.match.closings(.start, style: .focus), ["Avisa si vas con unos minutos de retraso.", "Cuando termine, cuéntame cómo salió."])
    }

    func testTheTitleSaysWhatItIsAbout() {
        let expected: [(String, AlertTheme)] = [
            ("Ir a la casa de tu tía", .visit), ("Ir a buscar a mi hermano", .pickup), ("Dejar a los niños en el colegio", .dropOff), ("Almuerzo con Ana", .mealOut),
            ("Cumpleaños de Diego", .birthday), ("Mi cumpleaños", .myBirthday), ("Llamar a mi mamá", .lovedCall), ("Llamar al banco", .call), ("Escribirle a Tomás", .message),
            ("Reunión con Ana", .meeting), ("Entrevista de trabajo", .interview), ("Enviar informe", .send), ("Renovar la licencia", .paperwork),
            ("Estudiar matemáticas", .study), ("Hacer la tarea de inglés", .study), ("Trabajo de historia", .study), ("Trabajo de 9 a 18", .shift),
            ("Hacer el curso de inglés", .lesson), ("Dar clases de inglés", .present), ("Hacer una presentación", .present), ("Prueba de historia", .exam), ("Clase de inglés", .language), ("Leer un rato", .reading),
            ("Partido de fútbol", .match), ("Gimnasio", .gym), ("Salir a correr", .run), ("Dentista", .dentist), ("Llevar al perro al veterinario", .vet),
            ("Tomar la pastilla", .medicine), ("Tomar agua", .water), ("Ir al supermercado", .shopping), ("Pagar la luz", .pay), ("Sacar la basura", .trash),
            ("Lavar la ropa", .laundry), ("Lavar los platos", .chore), ("Llevar el auto al taller", .car), ("Vuelo a La Serena", .flight), ("Hacer la maleta", .luggage),
            ("Cine", .show), ("Dormir", .sleep), ("Despertarme", .wake), ("Funeral", .farewell)
        ]
        for (title, theme) in expected { XCTAssertEqual(self.theme(title), theme, title) }
        // Si el título no alcanza, decide el tipo de actividad; y un recordatorio habla como recordatorio.
        XCTAssertEqual(theme("Algo", .foco), .focus)
        XCTAssertEqual(theme("Algo", .entrenamiento), .gym)
        XCTAssertEqual(theme("Algo", .reunion, reminder: true), .reminder)
        XCTAssertEqual(theme("Algo"), .personal)
    }

    /// Un aviso puede sonar un día antes: ahí no se dice «Toma agua, respira y entra».
    func testWhatOnlyMakesSenseMinutesBeforeWaits() {
        let before = Set(AlertTheme.allCases.flatMap { [$0.bank.before, $0.bank.beforeWarm, $0.family.firm(go: false), $0.family.planned(go: false)].flatMap { $0 } })
        XCTAssertTrue(AlertTheme.onlyMinutesBefore.isSubset(of: before), "\(AlertTheme.onlyMinutesBefore.subtracting(before))")
        for style in NovaPersonality.allCases {
            for theme in AlertTheme.allCases {
                let far = theme.closings(.far, style: style)
                XCTAssertTrue(AlertTheme.onlyMinutesBefore.isDisjoint(with: far), "\(theme): \(far)")
                XCTAssertFalse(far.contains { $0.lowercased().contains("hoy") || $0.contains("Ya casi") }, "\(theme): \(far)")
            }
        }
        XCTAssertGreaterThanOrEqual(AlertTheme.rest.closings(.far, style: .cercana).count, 2)
    }

    /// Una dosis no se apura ni se junta con otra cosa, se hable como se hable. Y a quien va a una despedida no se le exige nada.
    func testMedicineAndFarewellsAreSpokenOfWithCare() {
        let pushy = Set(AlertTheme.Family.errand.firm(go: false) + AlertTheme.Family.errand.firm(go: true) + AlertTheme.Family.errand.planned(go: false) + AlertTheme.Family.errand.planned(go: true))
        for theme in [AlertTheme.medicine, .farewell, .faith, .baby] {
            for style in NovaPersonality.allCases {
                for moment in moments { XCTAssertTrue(pushy.isDisjoint(with: theme.closings(moment, style: style)), "\(theme) \(style)") }
            }
        }
        XCTAssertTrue(AlertTheme.medicine.closings(.late, style: .exigente).contains { $0.contains("no dobles la dosis") })
        XCTAssertTrue(AlertTheme.farewell.closings(.late, style: .cercana).isEmpty)
        XCTAssertTrue(NotificationCopy.eventClosings(title: "Despertarme", section: .personal, isReminder: true, fireDate: start, start: start, style: .cercana).isEmpty)
    }

    // MARK: - Que no se repitan

    /// Una semana de una agenda normal, dos avisos por actividad.
    private func week(_ titles: [String], style: NovaPersonality = .cercana) -> [ClosingBook.Waiting] {
        (0..<7).flatMap { day in
            titles.enumerated().flatMap { index, title -> [ClosingBook.Waiting] in
                let begin = start.addingTimeInterval(Double(day * 24 + index * 2) * 3_600)
                return [10, 0].map { lead in
                    let fire = begin.addingTimeInterval(-Double(lead) * 60)
                    return .init(alert: "\(title)-\(day)-\(lead)", at: fire, lines: NotificationCopy.eventClosings(
                        title: title, section: .personal, isReminder: false, fireDate: fire, start: begin, style: style))
                }
            }
        }
    }

    func testALineComesBackOnlyAfterTheOthersThatFit() {
        var book = ClosingBook()
        let alerts = week(["Ir a la casa de tu tía"]).filter { $0.alert.hasSuffix("-0") }
        let given = book.hand(to: alerts, now: start.addingTimeInterval(-3_600))
        XCTAssertEqual(given.count, 7)
        XCTAssertEqual(Set(given.values).count, 7, "Siete días seguidos, siete frases: \(given)")
        // La semana siguiente parte por las que faltaban.
        let later = alerts.map { ClosingBook.Waiting(alert: $0.alert + "b", at: $0.at.addingTimeInterval(7 * 86_400), lines: $0.lines) }
        let next = book.hand(to: later, now: start.addingTimeInterval(7 * 86_400 - 3_600))
        let fresh = Set(alerts[0].lines).subtracting(given.values)
        XCTAssertFalse(fresh.isEmpty)
        XCTAssertTrue(fresh.isSubset(of: next.values), "Primero las que no salieron")
    }

    func testAnAlertKeepsItsLineWhileItWaits() throws {
        var book = ClosingBook()
        let now = start.addingTimeInterval(-3_600), alerts = week(["Reunión con Ana", "Gimnasio", "Pagar la luz"])
        let first = book.hand(to: alerts, now: now), saved = book
        XCTAssertEqual(book.hand(to: alerts, now: now), first)
        XCTAssertEqual(book, saved, "Sin cambios no se vuelve a guardar")
        // Llega algo nuevo en el medio: lo que ya tenía frase la conserva.
        let more = book.hand(to: alerts + week(["Llamar a mi mamá"]), now: now)
        for alert in alerts { XCTAssertEqual(more[alert.alert], first[alert.alert]) }
        // Y también después de guardarse y volver a abrir Focus.
        let copy = try JSONDecoder().decode(ClosingBook.self, from: JSONEncoder().encode(book))
        XCTAssertEqual(copy, book)
        // Si el título cambió y la frase ya no viene al caso, toma otra.
        let moved = ClosingBook.Waiting(alert: alerts[0].alert, at: alerts[0].at, lines: AlertTheme.dentist.closings(.near, style: .cercana))
        XCTAssertTrue(moved.lines.contains(try XCTUnwrap(book.hand(to: [moved], now: now)[moved.alert])))
    }

    func testTheBookForgetsWhatIsOldAndWhatWasCancelled() {
        var book = ClosingBook()
        for day in 0..<200 {
            let at = start.addingTimeInterval(Double(day) * 86_400)
            _ = book.hand(to: [.init(alert: "a\(day)", at: at, lines: AlertTheme.gym.closings(.start, style: .cercana)),
                               .init(alert: "b\(day)", at: at.addingTimeInterval(60), lines: AlertTheme.meal.closings(.start, style: .cercana))], now: at.addingTimeInterval(-60))
        }
        XCTAssertLessThanOrEqual(book.given.count, ClosingBook.remembered + 2)
        let before = book.given.count
        _ = book.hand(to: [], now: start.addingTimeInterval(199 * 86_400 - 60))
        XCTAssertEqual(book.given.count, before - 2, "Lo que se borró antes de sonar deja libre su frase")
    }

    func testAPostponedAlertPicksOneThatFitsAndNotAlwaysTheSame() {
        let lines = AlertTheme.reminder.closings(.late, style: .cercana), id = UUID()
        XCTAssertNil(ClosingBook.pick([], for: id, at: start))
        XCTAssertEqual(ClosingBook.pick(lines, for: id, at: start), ClosingBook.pick(lines, for: id, at: start))
        let picked = Set((0..<40).compactMap { ClosingBook.pick(lines, for: id, at: start.addingTimeInterval(Double($0) * 600)) })
        XCTAssertGreaterThan(picked.count, 2)
    }

    // MARK: - En el aviso

    /// El ejemplo del dueño: «Martín, recuerda que tienes que ir a la casa de tu tía. Ve con calma.»
    func testTheAlertUsesTheLineItWasGiven() {
        func body(_ closing: String?, style: NovaPersonality = .cercana, note: String? = nil) -> String {
            NotificationCopy.event(title: "Ir a la casa de tu tía", section: .personal, isReminder: false, fireDate: start, start: start, note: note,
                                   style: style, name: "Martín", closing: closing).body
        }
        XCTAssertEqual(body(nil), "Martín, recuerda que tienes que ir a la casa de tu tía. Seguro te reciben con cariño.")
        let openings = Set(AlertTheme.visit.closings(.start, style: .cercana).map { line -> String in
            let text = body(line)
            XCTAssertTrue(text.hasSuffix(" que tienes que ir a la casa de tu tía. " + line), text)
            return text.components(separatedBy: "tienes")[0]
        })
        XCTAssertGreaterThan(openings.count, 1, "No todos empiezan con las mismas palabras")
        XCTAssertTrue(openings.allSatisfy { ["Martín, recuerda que ", "Martín, no olvides que ", "Martín, acuérdate de que "].contains($0) }, "\(openings)")
        // Una que no viene al caso no se dice, y la nota de la persona va en su lugar.
        XCTAssertTrue(body("Ten el enlace abierto.").hasSuffix(" tía. Seguro te reciben con cariño."))
        XCTAssertFalse(body("Llega con un abrazo grande.", note: "Llevar pan").contains("abrazo"))
    }

    func testTheQueueGivesEachAlertItsOwnLine() throws {
        let now = start.addingTimeInterval(-7_200)
        let events = (0..<5).map { day -> FocusEvent in
            let begin = start.addingTimeInterval(Double(day) * 86_400)
            return FocusEvent(title: "Ir a la casa de mi tía", startTime: begin, endTime: begin.addingTimeInterval(3_600), section: .personal, reminderOffsets: [10, 0])
        }
        let task = FocusTask(title: "Enviar informe", dueDate: start, dueTime: start.addingTimeInterval(5_400))
        let plan = LocalNotificationService.QueuePlan(events: events, tasks: [task], style: .cercana)
        let share = LocalNotificationService.share(plan, events: events, tasks: [task], bookings: [:], available: 64, now: now)
        let byID = Dictionary(uniqueKeysWithValues: events.map { ($0.id, $0) })
        let waiting = FocusAlerts.waiting(share, events: byID, tasks: [task.id: task], style: .cercana)
        XCTAssertEqual(waiting.count, 11, "Dos por actividad y el de la tarea")
        var book = ClosingBook()
        let given = book.hand(to: waiting, now: now)
        XCTAssertEqual(Set(given.values).count, 11, "\(given)")
        let bodies = events.map { event in
            FocusAlerts.eventRequest(for: event, at: event.startTime, owner: "yo", style: .cercana, name: "Martín",
                                     closing: given[FocusAlerts.closingKey(event.id, at: event.startTime)]).content.body
        }
        XCTAssertEqual(Set(bodies).count, 5, "\(bodies)")
    }
}
