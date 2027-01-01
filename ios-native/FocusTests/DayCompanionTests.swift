import XCTest
@testable import Focus

/// Lo que estrena la build 75: a qué hora salir, lo de ahora en la pantalla de bloqueo y las metas.
@MainActor
final class DayCompanionTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        value.locale = Locale(identifier: "es_ES")
        return value
    }

    /// Marzo de 2026: el 9 es lunes y el 15, domingo.
    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func event(_ title: String, _ start: Date, minutes: Int? = 60, section: EventSection = .personal, place: String? = nil,
                       reminder: Bool = false, status: EventStatus? = nil) -> FocusEvent {
        var value = FocusEvent(title: title, startTime: start, endTime: start.addingTimeInterval(TimeInterval((minutes ?? 5) * 60)), section: section,
                               location: place, isReminder: reminder ? true : nil, inferredDuration: minutes == nil ? true : nil)
        if let status { value.status = status }
        return value
    }

    private func trip(_ event: FocusEvent, minutes: Int, mode: TravelMode = .driving) -> Trip {
        Trip(eventID: event.id, start: event.startTime, place: event.placeLabel ?? "", found: event.placeLabel ?? "", seconds: TimeInterval(minutes * 60), mode: mode, checkedAt: event.startTime)
    }

    // MARK: Hora de salir

    func testOnlyRealPlacesNeedATrip() {
        for place in ["Costanera Center", "Clínica Santa María", "Clínica del Parque", "Avenida Providencia 1234", "Estadio Nacional", "Campus San Joaquín, sala B12", "5ta Avenida 100"] {
            XCTAssertTrue(LeaveTime.isOnTheMap(place), place)
        }
        for place in ["casa", "la oficina", "Casa de Tomás", "sala 4", "gimnasio", "en mi casa", "la cancha del colegio", "Zoom", "Sala B12", "Aula 204", "Lab C4", "Edificio C, piso 3", "Aula virtual", "Por confirmar"] {
            XCTAssertFalse(LeaveTime.isOnTheMap(place), place)
        }
    }

    func testTheTripIsForWhatComesNext() {
        let now = date(10, 10)
        let dentist = event("Dentista", date(10, 15, 30), place: "Clínica Santa María")
        let call = event("Reunión", date(10, 12), place: "https://zoom.us/j/123")
        let later = event("Cena", date(12, 21), place: "Mestizo Vitacura")
        let past = event("Desayuno", date(10, 8), place: "Café Literario")
        let done = event("Médico", date(10, 11), place: "Clínica Alemana", status: .done)
        XCTAssertEqual(LeaveTime.upcoming([later, call, dentist, past, done], now: now).map(\.title), ["Dentista"])
        let many = (0..<5).map { event("Vuelta \($0)", date(10, 12 + 2 * $0), place: "Parque Araucano") }
        XCTAssertEqual(LeaveTime.upcoming(many, now: now).count, LeaveTime.limit)
    }

    /// Hay que salir una sola vez: para llegar.
    func testNoSecondTripToAPlaceWhereYouAlreadyAre() {
        let place = "Clínica Santa María", now = date(10, 10)
        let arrive = event("Llegar al control", date(10, 15, 30), minutes: nil, place: place), checkup = event("Control", date(10, 16), place: place)
        XCTAssertEqual(LeaveTime.upcoming([checkup, arrive], now: now).map(\.title), ["Llegar al control"])
        XCTAssertEqual(LeaveTime.upcoming([event("Examen", date(10, 15), place: place), checkup], now: now).map(\.title), ["Examen"], "Uno detrás del otro")
        XCTAssertEqual(LeaveTime.upcoming([event("Examen", date(10, 11), place: place), checkup], now: now).count, 2, "Entre medio volvió")
        // «Salir al control» ya es la hora de salir: el viaje es el del control.
        let leave = event("Salir al control", date(10, 15, 15), minutes: nil, place: place)
        XCTAssertEqual(LeaveTime.upcoming([checkup, leave], now: now).map(\.title), ["Control"])
        XCTAssertEqual(LeaveTime.upcoming([event("Salir a comer con Ana", date(10, 20), minutes: nil, place: "Mestizo Vitacura")], now: now).count, 1, "Comer afuera sí tiene viaje")
    }

    func testTheAlertToLeaveSaysWhatYouHaveToDo() {
        let arrive = event("Llegar al control", date(10, 15, 30), minutes: nil, place: "Clínica Santa María")
        let body = LeaveTime.body(arrive, trip(arrive, minutes: 25), calendar: calendar)
        XCTAssertTrue(body.hasPrefix("Tienes que llegar al control a las "), body)
        XCTAssertTrue(body.contains("Son 25 min en auto hasta Clínica Santa María"), body)
        let dentist = event("Dentista", date(10, 16), place: "Clínica Santa María")
        XCTAssertTrue(LeaveTime.body(dentist, trip(dentist, minutes: 25), calendar: calendar).contains(" empieza a las "))
    }

    func testItLeavesFromThePreviousActivityWhenThatEndsJustBefore() {
        let dentist = event("Dentista", date(10, 15, 30), place: "Clínica Santa María")
        let lunch = event("Almuerzo", date(10, 14), place: "Costanera Center")
        let breakfast = event("Desayuno", date(10, 9), place: "Café Literario")
        XCTAssertEqual(LeaveTime.previousPlace(to: dentist, among: [breakfast, lunch, dentist]), "Costanera Center")
        XCTAssertNil(LeaveTime.previousPlace(to: dentist, among: [breakfast, dentist]), "Seis horas antes ya no está ahí")
        XCTAssertNil(LeaveTime.previousPlace(to: dentist, among: [event("Clase", date(10, 14), place: "Zoom"), dentist]))
    }

    func testAPlaceThatDoesNotMatchIsNotUsed() {
        XCTAssertTrue(LeaveTime.matches("Clínica Santa María", found: ["Clínica Santa Maria", "Avenida Santa María"]))
        XCTAssertTrue(LeaveTime.matches("Avenida Providencia 1234", found: [nil, "Av. Providencia", "Santiago"]))
        XCTAssertFalse(LeaveTime.matches("Mestizo Vitacura", found: ["Farmacia Cruz Verde", "Apoquindo"]))
    }

    func testTheHourToLeaveLeavesSomeMargin() {
        let dentist = event("Dentista", date(10, 15, 30), place: "Clínica Santa María"), ride = trip(dentist, minutes: 25)
        XCTAssertEqual(ride.leaveAt, date(10, 14, 55))
        XCTAssertEqual(LeaveTime.line(ride, now: date(10, 10), locale: Locale(identifier: "es_ES"), calendar: calendar), "Sal a las 14:55 · 25 min en auto")
        XCTAssertEqual(LeaveTime.line(ride, now: date(10, 15), calendar: calendar), "Sal ahora · 25 min en auto")
        XCTAssertTrue(ride.fits(dentist))
        var moved = dentist
        moved.startTime = date(10, 17)
        XCTAssertFalse(ride.fits(moved), "Con otra hora, el viaje se calcula otra vez")
        moved = dentist
        moved.location = "Clínica Alemana"
        XCTAssertFalse(ride.fits(moved))
    }

    func testTheAlertSaysWhereAndHowLong() throws {
        let dentist = event("Dentista", date(10, 15, 30), place: "Clínica Santa María")
        let alert = try XCTUnwrap(LeaveTime.alerts([trip(dentist, minutes: 25)], events: [dentist], now: date(10, 10)).first)
        XCTAssertEqual(alert.fireDate, date(10, 14, 55))
        XCTAssertTrue(alert.body.contains("25 min en auto hasta Clínica Santa María"), alert.body)
        XCTAssertTrue(FocusAlerts.isOurs(alert.id))
        XCTAssertFalse(alert.body.contains(".."), "«p. m.» ya trae su punto: \(alert.body)")
        XCTAssertTrue(LeaveTime.alerts([trip(dentist, minutes: 25)], events: [dentist], now: date(10, 15)).isEmpty, "La hora ya pasó")
        XCTAssertTrue(LeaveTime.alerts([trip(dentist, minutes: 3)], events: [dentist], now: date(10, 10)).isEmpty, "Está al lado")
        XCTAssertTrue(LeaveTime.alerts([trip(dentist, minutes: 25)], events: [], now: date(10, 10)).isEmpty, "La actividad se borró")
        let request = FocusAlerts.leaveRequest(alert, owner: "qa")
        XCTAssertEqual(request.content.userInfo["eventId"] as? String, dentist.id.uuidString)
        XCTAssertEqual(request.content.userInfo["owner"] as? String, "qa")
    }

    func testTheAlertToLeaveKeepsItsPlaceInTheQueue() {
        let events = (0..<80).map { event("Cosa \($0)", date(11, 8).addingTimeInterval(TimeInterval($0 * 3600))) }
        let dentist = event("Dentista", date(10, 15, 30), place: "Clínica Santa María")
        var plan = LocalNotificationService.QueuePlan(events: events)
        plan.departures = LeaveTime.alerts([trip(dentist, minutes: 25)], events: [dentist], now: date(10, 10))
        let share = LocalNotificationService.share(plan, events: events, tasks: [], bookings: [:], available: 64, now: date(10, 10))
        XCTAssertEqual(share.departures.count, 1)
        XCTAssertEqual(share.departures.count + share.alerts.count, 64)
    }

    func testAWayToTravelThisVersionDoesNotKnowKeepsTheOtherSettings() throws {
        var settings = AppSettings.defaults
        XCTAssertFalse(settings.leaveAlertsOn, "Usa la ubicación: nunca se enciende solo")
        XCTAssertTrue(settings.liveActivityOn)
        settings.travelMode = .walking
        settings.leaveAlertsEnabled = true
        let data = String(decoding: try JSONEncoder().encode(settings), as: UTF8.self)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data(data.utf8)).travelMode, .walking)
        let future = try JSONDecoder().decode(AppSettings.self, from: Data(data.replacingOccurrences(of: "\"walking\"", with: "\"bici\"").utf8))
        XCTAssertEqual(future.travelMode, .driving)
        XCTAssertTrue(future.leaveAlertsOn)
    }

    func testAPlaceAlreadyInTheTitleIsNotRepeated() {
        XCTAssertNil(event("Cena en Costanera Center", date(10, 20), place: "Costanera Center").shownPlace)
        XCTAssertEqual(event("Cena", date(10, 20), place: "Costanera Center").shownPlace, "Costanera Center")
    }

    // MARK: Pantalla de bloqueo

    private func shown(_ events: [FocusEvent], _ now: Date) -> (live: String?, next: String?, later: String?) {
        let states = DayActivityPlan.states(WidgetFeed.activity(events), now: now)
        return (states.live?.now.title, states.live?.next?.title, states.later?.now.title)
    }

    func testTheLockScreenShowsWhatIsHappeningAndWhatFollows() {
        let day = [event("Clase", date(10, 10), minutes: 90, section: .estudio), event("Almuerzo", date(10, 13)), event("Llamar al banco", date(10, 12), reminder: true),
                   event("Entrenar", date(10, 19), section: .entrenamiento)]
        var now = shown(day, date(10, 10, 30))
        XCTAssertEqual([now.live, now.next, now.later], ["Clase", "Almuerzo", "Almuerzo"])
        now = shown(day, date(10, 9, 30))
        XCTAssertEqual([now.live, now.next, now.later], ["Clase", "Almuerzo", "Almuerzo"], "Desde una hora antes")
        now = shown(day, date(10, 8))
        XCTAssertEqual([now.live, now.next, now.later], [nil, nil, "Clase"], "Falta mucho: queda programada")
        now = shown(day, date(10, 21))
        XCTAssertEqual([now.live, now.next, now.later], [nil, nil, nil])
    }

    /// Contaba lo que quedaba para el final, y lo que sirve antes es cuánto falta para empezar.
    func testItAppearsHalfAnHourBeforeToCountDownToTheStart() throws {
        let lesson = event("Clase de pintura", date(10, 17), minutes: 90, section: .estudio)
        func plan(_ events: [FocusEvent], _ now: Date, quiet: Date? = nil) throws -> (state: DayActivityAttributes.ContentState, appears: Date) {
            let states = DayActivityPlan.states(WidgetFeed.activity(events), quietUntil: quiet, now: now), later = try XCTUnwrap(states.later)
            return (later, DayActivityPlan.appears(later, after: states.live, quietUntil: quiet))
        }
        let alone = try plan([lesson], date(10, 14))
        XCTAssertEqual(alone.appears, date(10, 16, 30))
        XCTAssertEqual(DayActivityPlan.phase(of: alone.state.now, at: alone.appears), .upcoming)
        XCTAssertEqual(DayActivityPlan.staleDate(alone.state, now: alone.appears), date(10, 17), "Al empezar se redibuja sola")
        XCTAssertEqual(DayActivityText.when(alone.state, .upcoming, at: alone.appears), "Hoy, " + DayActivityText.clock(date(10, 17)))

        // Lo que termina justo antes se queda hasta que termina.
        XCTAssertEqual(try plan([event("Trabajo", date(10, 15), minutes: 105), lesson], date(10, 15, 30)).appears, date(10, 16, 45))
        XCTAssertEqual(try plan([event("Trabajo", date(10, 15), minutes: 120), lesson], date(10, 15, 30)).appears, date(10, 17), "Una detrás de la otra: al empezar")
        // Si ya va a estar en otra cosa más larga, media hora antes igual.
        XCTAssertEqual(try plan([event("Trabajo", date(10, 15), minutes: 300), lesson], date(10, 15, 30)).appears, date(10, 16, 30))
        // Una sesión de foco manda mientras dura.
        XCTAssertEqual(try plan([lesson], date(10, 16), quiet: date(10, 16, 50)).appears, date(10, 16, 50))
        XCTAssertEqual(try plan([lesson], date(10, 16), quiet: date(10, 16, 15)).appears, date(10, 16, 30))
    }

    /// Con «Llegar a la reunión» a las 3:30, lo que quiere saber es cuánto falta para la reunión de las 4.
    func testArrivingBeforeBelongsToWhatFollows() throws {
        let arrive = event("Llegar a la reunión de ventas", date(10, 15, 30), minutes: nil), meeting = event("Reunión de ventas", date(10, 16), minutes: 120, section: .reunion)
        let dinner = event("Cena", date(10, 20))
        func plan(_ events: [FocusEvent], _ now: Date) -> (live: DayActivityAttributes.ContentState?, later: DayActivityAttributes.ContentState?) { DayActivityPlan.states(WidgetFeed.activity(events), now: now) }
        let day = [arrive, meeting, dinner], later = try XCTUnwrap(plan(day, date(10, 9)).later)
        XCTAssertEqual([later.now.title, later.before?.title, later.next?.title], ["Reunión de ventas", "Llegar a la reunión de ventas", "Cena"])
        XCTAssertEqual(DayActivityPlan.appears(later, after: nil), date(10, 15), "Media hora antes de tener que estar")
        XCTAssertEqual(DayActivityPlan.staleDate(later, now: date(10, 15)), date(10, 16), "Cambia sola al empezar la reunión")
        // Con Focus abierto: desde una hora antes de llegar, y sin repetir la llegada cuando ya pasó.
        XCTAssertEqual([plan(day, date(10, 14, 45)).live?.now.title, plan(day, date(10, 14, 45)).live?.before?.title], ["Reunión de ventas", "Llegar a la reunión de ventas"])
        XCTAssertEqual([plan(day, date(10, 15, 40)).live?.now.title, plan(day, date(10, 15, 40)).live?.before?.title], ["Reunión de ventas", nil])
        // En medio del trabajo, lo que sigue es la llegada.
        let work = event("Trabajo", date(10, 9), minutes: 420, section: .foco), working = plan([work] + day, date(10, 12))
        XCTAssertEqual([working.live?.now.title, working.live?.next?.title], ["Trabajo", "Llegar a la reunión de ventas"])
        XCTAssertEqual(plan([work] + day, date(10, 15)).live?.now.title, "Reunión de ventas", "Hay que irse antes de que termine")
        XCTAssertEqual(DayActivityPlan.appears(try XCTUnwrap(working.later), after: working.live), date(10, 15), "Con Focus cerrado, a la misma hora")
        XCTAssertEqual(DayActivityPlan.appears(try XCTUnwrap(working.later), after: working.live, quietUntil: date(10, 15, 45)), date(10, 15, 45), "Una sesión de foco manda")
        // Si termina justo a la hora de llegar, espera a que termine.
        let short = plan([event("Trabajo", date(10, 9), minutes: 390)] + day, date(10, 12))
        XCTAssertEqual(DayActivityPlan.appears(try XCTUnwrap(short.later), after: short.live), date(10, 15, 30))
        // El aeropuerto es del vuelo, y la cuenta sigue después de llegar.
        let airport = event("Estar en el aeropuerto", date(10, 17), minutes: nil), flight = event("Vuelo a La Serena", date(10, 19), minutes: nil)
        XCTAssertEqual(try XCTUnwrap(plan([airport, flight], date(10, 9)).later).before?.title, "Estar en el aeropuerto")
        XCTAssertEqual(plan([airport, flight], date(10, 17, 10)).live?.now.title, "Vuelo a La Serena")
        // Con otras palabras, si falta poco. Con el mismo nombre, también horas antes.
        for (first, second, hour, gap) in [("Salir a la clínica", "Dentista", 15, 30), ("Llegar al colegio", "Clase de historia", 8, 15), ("Estar lista", "Cena con Ana", 19, 60),
                                           ("Salir de la casa", "Entrevista", 9, 45), ("Llegar al concierto", "Concierto de Leo", 19, 120), ("Llegar al dentista", "Ir al dentista", 10, 90)] {
            let start = date(10, hour), both = [event(first, start, minutes: nil), event(second, start.addingTimeInterval(TimeInterval(gap * 60)))]
            XCTAssertEqual([plan(both, date(10, 6)).later?.now.title, plan(both, date(10, 6)).later?.before?.title], [second, first])
        }
    }

    /// Salir a correr o llegar a la casa no es de lo que viene después: tiene su propia tarjeta, con sus palabras.
    func testAMomentOfItsOwnKeepsItsCard() throws {
        for title in ["Llegar a la casa", "Salir a correr", "Salir a buscar a Leo", "Salir con Diego"] {
            let own = event(title, date(10, 18), minutes: nil), dinner = event("Cena con Ana", date(10, 18, 45))
            let state = try XCTUnwrap(DayActivityPlan.states(WidgetFeed.activity([own, dinner]), now: date(10, 9)).later)
            XCTAssertEqual([state.now.title, state.next?.title, state.before?.title], [title, "Cena con Ana", nil])
            XCTAssertEqual(DayActivityText.when(state, .upcoming, at: date(10, 9)), "Hoy, " + DayActivityText.clock(date(10, 18)), title)
        }
        // Ni la llegada al trabajo es de una reunión de más tarde, ni la salida al aeropuerto es del vuelo de la noche.
        for (first, second, gap) in [("Llegar a la oficina", "Reunión en la oficina", 150), ("Salir al aeropuerto", "Vuelo a La Serena", 150)] {
            let both = [event(first, date(10, 9), minutes: nil), event(second, date(10, 9).addingTimeInterval(TimeInterval(gap * 60)))]
            XCTAssertEqual(DayActivityPlan.states(WidgetFeed.activity(both), now: date(10, 6)).later?.now.title, first)
        }
        // Con término conocido, o con otro nombre, es una actividad como cualquiera.
        XCTAssertNil(DayMoment(WidgetFeed.activity([event("Salir con Ana", date(10, 18), minutes: 90)])[0]))
        XCTAssertNil(DayMoment(WidgetFeed.activity([event("Estar con mi abuela", date(10, 18), minutes: nil)])[0]))
        XCTAssertEqual(DayMoment(WidgetFeed.activity([event("Estar lista", date(10, 18), minutes: nil)])[0])?.purpose, "para estar lista")
    }

    /// Lo que puso una build anterior en la pantalla de bloqueo se sigue leyendo.
    func testAnOlderCardIsStillRead() throws {
        let state = DayActivityAttributes.ContentState(now: WidgetFeed.activity([event("Clase", date(10, 10))])[0])
        var stored = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        stored["before"] = nil
        XCTAssertEqual(try JSONDecoder().decode(DayActivityAttributes.ContentState.self, from: JSONSerialization.data(withJSONObject: stored)), state)
    }

    /// Una clase en medio de la tarde de trabajo: media hora antes, lo que importa es la clase.
    func testWhatStartsWithinSomethingLongerTakesItsPlace() {
        let day = [event("Trabajo", date(10, 15), minutes: 300, section: .foco), event("Clase", date(10, 17), minutes: 90, section: .estudio)]
        XCTAssertEqual(shown(day, date(10, 16)).live, "Trabajo")
        XCTAssertEqual(shown(day, date(10, 16, 30)).live, "Clase")
        XCTAssertEqual(shown(day, date(10, 17, 30)).live, "Clase")
        // Si lo de ahora termina antes, sigue hasta el final: lo próximo se lee en «Sigue».
        let apart = [event("Trabajo", date(10, 15), minutes: 100), event("Clase", date(10, 17), minutes: 90)]
        XCTAssertEqual([shown(apart, date(10, 16, 35)).live, shown(apart, date(10, 16, 35)).next, shown(apart, date(10, 16, 45)).live], ["Trabajo", "Clase", "Clase"])
    }

    /// Cada hora lleva su palabra: no se confunde lo que falta para empezar con lo que queda.
    func testEachHourSaysWhatItIs() {
        let one = Calendar.current.date(bySettingHour: 13, minute: 0, second: 0, of: Date())!, noon = one.addingTimeInterval(-45 * 60)
        let lunch = WidgetSnapshot.Event(id: UUID(), title: "Almuerzo", start: noon, end: one, kind: "personal", pointInTime: false)
        let end = DayActivityText.clock(one), theEnd = (end.hasPrefix("1:") ? "la " : "las ") + end, start = DayActivityText.clock(noon)
        func says(_ event: WidgetSnapshot.Event, _ phase: DayActivityPlan.Phase, before days: Int = 0, _ change: (inout DayActivityAttributes.ContentState) -> Void = { _ in }) -> String {
            var state = DayActivityAttributes.ContentState(now: event)
            change(&state)
            return DayActivityText.when(state, phase, at: Calendar.current.date(byAdding: .day, value: -days, to: noon.addingTimeInterval(-600))!)
        }
        XCTAssertEqual([says(lunch, .upcoming), says(lunch, .ongoing), says(lunch, .finished)], ["Hoy, \(start)", "Ahora · hasta " + (end.hasPrefix("1:") ? "la " : "las ") + DayActivityText.hands(one), "Terminó a \(theEnd)"])
        XCTAssertEqual(says(lunch, .upcoming, before: 1), "Mañana, \(start)")
        XCTAssertEqual(says(lunch, .upcoming, before: 3), "El \(noon.formatted(.dateTime.weekday(.wide)).lowercased()), \(start)")
        XCTAssertEqual(says(lunch, .ongoing) { $0.isMarked = true }, says(lunch, .ongoing), "Lo dice el botón: la línea no salta")
        let open = WidgetSnapshot.Event(id: UUID(), title: "Buscar a mi hermano", start: noon, end: nil, kind: "personal", pointInTime: false)
        XCTAssertEqual(says(open, .ongoing), "Ahora · \(DayActivityText.hands(noon))", "Sin término conocido no hay hasta cuándo")
        // Una hora después ya no es «ahora»: sigue ahí por si falta marcarla.
        let late = noon.addingTimeInterval(DayActivityPlan.fresh), theStart = (start.hasPrefix("1:") ? "la " : "las ") + start
        XCTAssertEqual(DayActivityText.when(.init(now: open), .ongoing, at: late), "Era a \(theStart)")
        XCTAssertEqual(DayActivityText.when(.init(now: open, isTask: true), .ongoing, at: late), "Vencía a \(theStart)")
        // Una tarea no empieza: vence.
        XCTAssertEqual([says(open, .upcoming) { $0.isTask = true }, says(open, .ongoing) { $0.isTask = true }], ["Vence hoy, \(start)", "Vence ahora · \(DayActivityText.hands(noon))"])
        // Lo que hay que cumplir antes se lee al lado.
        let arrive = WidgetSnapshot.Event(id: UUID(), title: "Llegar al almuerzo", start: noon.addingTimeInterval(-900), end: nil, kind: "personal", pointInTime: false)
        let leave = WidgetSnapshot.Event(id: UUID(), title: "Salir de la casa", start: noon.addingTimeInterval(-900), end: nil, kind: "personal", pointInTime: false)
        let earlier = DayActivityText.clock(arrive.start)
        XCTAssertEqual([says(lunch, .upcoming) { $0.before = arrive }, says(lunch, .upcoming) { $0.before = leave }],
                       ["Hoy, \(start) · llegar a las \(earlier)", "Hoy, \(start) · salir a las \(earlier)"])
    }

    func testWhatIsDoneOrTooLongDoesNotGoToTheLockScreen() {
        XCTAssertNil(shown([event("Clase", date(10, 10), status: .done)], date(10, 10, 10)).live)
        XCTAssertNil(shown([event("Viaje", date(10, 8), minutes: 900)], date(10, 10)).live)
    }

    func testTheLockScreenChangesByItselfWhenItStarts() throws {
        let state = try XCTUnwrap(DayActivityPlan.states(WidgetFeed.activity([event("Clase", date(10, 10), minutes: 90)]), now: date(10, 9, 30)).live)
        XCTAssertEqual(DayActivityPlan.staleDate(state, now: date(10, 9, 30)), date(10, 10))
        XCTAssertEqual(DayActivityPlan.phase(of: state.now, at: date(10, 9, 30)), .upcoming)
        // iOS la redibuja a esa hora, a veces una fracción de segundo antes.
        XCTAssertEqual(DayActivityPlan.phase(of: state.now, at: date(10, 10).addingTimeInterval(-0.2), isStale: true), .ongoing)
        XCTAssertEqual(DayActivityPlan.staleDate(state, now: date(10, 10, 5)), date(10, 11, 30))
        XCTAssertEqual(DayActivityPlan.phase(of: state.now, at: date(10, 11, 30).addingTimeInterval(-0.2), isStale: true), .finished)
        let open = try XCTUnwrap(DayActivityPlan.states(WidgetFeed.activity([event("Buscar a mi hermano", date(10, 10), minutes: nil)]), now: date(10, 10, 5)).live)
        XCTAssertNil(open.now.end, "Sin término conocido no se inventa una cuenta atrás")
        XCTAssertEqual(DayActivityPlan.phase(of: open.now, at: date(10, 10, 5)), .ongoing)
    }

    // MARK: Metas

    private func about(_ goals: [String], own: String? = nil) -> AboutMe {
        let options = AboutTopic.metas.options.filter { goals.contains($0.id) }
        var memories = options.map { NovaMemory(category: .projectContext, key: "metas_" + $0.id, value: $0.value) }
        if let own { memories.append(NovaMemory(category: .projectContext, key: "metas_propio", value: own)) }
        return AboutMe(memories)
    }

    func testEveryGoalHasAConcreteBlock() {
        for option in AboutTopic.metas.options {
            let goals = Goals.all(in: about([option.id]), book: GoalBook())
            XCTAssertEqual(goals.map(\.id), [option.id])
            XCTAssertFalse(goals[0].block.isEmpty)
        }
        let own = Goals.all(in: about([], own: "titularme en marzo"), book: GoalBook())
        XCTAssertEqual(own.map(\.block), ["Avanzar: titularme en marzo"])
        XCTAssertEqual(own.map(\.phrase), ["Tu meta: «titularme en marzo»"])
        XCTAssertEqual(own.map(\.section), [.estudio])
        XCTAssertTrue(Goals.all(in: AboutMe([]), book: GoalBook()).isEmpty)
    }

    func testTheWeekCountsWhatHappenedAndWhatIsPlanned() throws {
        let goals = Goals.all(in: about(["ejercicio"]), book: GoalBook())
        let football = event("Fútbol", date(9, 20), section: .entrenamiento), gym = event("Ejercicio", date(10, 19), section: .entrenamiento)
        let later = event("Ejercicio", date(12, 19), section: .entrenamiento), lastWeek = event("Ejercicio", date(7, 19), section: .entrenamiento)
        var book = GoalBook()
        var week = try XCTUnwrap(Goals.progress(goals, events: [football, gym, later, lastWeek], book: book, now: date(11, 10), calendar: calendar).first)
        XCTAssertEqual([week.done.count, week.planned.count, week.missing], [2, 1, 0])
        book.skipped[gym.id] = date(11)
        week = try XCTUnwrap(Goals.progress(goals, events: [football, gym, later, lastWeek], book: book, now: date(11, 10), calendar: calendar).first)
        XCTAssertEqual([week.done.count, week.skipped.count, week.planned.count, week.missing], [1, 1, 1, 1])
        book.targets["ejercicio"] = 5
        XCTAssertEqual(Goals.all(in: about(["ejercicio"]), book: book).first?.perWeek, 5)
    }

    private func step(_ goals: [String], events: [FocusEvent] = [], initiatives: [HilanteInitiative] = [], now: Date) -> Goals.Step? {
        let about = about(goals), progress = Goals.progress(Goals.all(in: about, book: GoalBook()), events: events, book: GoalBook(), now: now, calendar: calendar)
        let days = FreeTime.days(events: events, tasks: [], about: about, now: now, calendar: calendar)
        return Goals.step(progress, days: days, best: about.bestPart?.hours, initiatives: initiatives, now: now, calendar: calendar)
    }

    func testItProposesARealGapForTheGoalThatIsBehind() throws {
        let busy = event("Turno", date(10, 9), minutes: 9 * 60 + 30)
        let studied = [event("Estudiar", date(9, 18), section: .estudio), event("Estudiar", date(9, 20), section: .estudio)]
        let found = try XCTUnwrap(step(["ejercicio", "estudios"], events: studied + [busy], now: date(10, 12)))
        XCTAssertEqual(found.progress.goal.id, "ejercicio")
        XCTAssertEqual(found.slot, DateInterval(start: date(10, 18, 30), duration: 45 * 60), "Después del turno, no encima")
        XCTAssertEqual(Goals.message(found, now: date(10, 12), calendar: calendar),
                       "Quieres hacer ejercicio seguido. Esta semana todavía no tienes un rato para eso. Hoy a las 18:30 tienes libre: ¿agendo 45 min de «Ejercicio»?")
    }

    /// «¿Qué es eso de mi gente?» (24-12-2026): se dice familia y amigos, también en lo que ya estaba guardado.
    func testTimeWithFamilyIsSaidClearlyAndNotAtBreakfast() throws {
        let old = AboutMe([NovaMemory(category: .projectContext, key: "metas_familia", value: Goals.reworded("Quieres tener más tiempo para tu gente")),
                           NovaMemory(category: .schedulingRule, key: "energia", value: "Rindes mejor en la mañana")])
        let goal = try XCTUnwrap(Goals.all(in: old, book: GoalBook()).first)
        XCTAssertEqual(goal.id, "familia")
        XCTAssertEqual(goal.block, "Tiempo con mi familia y amigos")
        let days = FreeTime.days(events: [], tasks: [], about: old, now: date(10, 7), calendar: calendar)
        let progress = Goals.progress([goal], events: [], book: GoalBook(), now: date(10, 7), calendar: calendar)
        let found = try XCTUnwrap(Goals.step(progress, days: days, best: (8 * 60)...(12 * 60), initiatives: [], now: date(10, 7), calendar: calendar))
        XCTAssertEqual(found.slot.start, date(10, 17), "En la tarde, aunque rinda mejor en la mañana")
        // El rato que agendó con el nombre de antes sigue contando.
        let before = event("Tiempo con mi gente", date(9, 18), minutes: 90)
        XCTAssertEqual(Goals.progress([goal], events: [before], book: GoalBook(), now: date(10, 7), calendar: calendar).first?.done.count, 1)
        let card = HilanteInitiative(id: "goal-familia|2026-12-24", kind: .goal, message: "Quieres tener más tiempo para tu gente. ¿agendo 1 h 30 min de «Tiempo con mi gente»?",
                                     proposal: .addHabit(title: "Tiempo con mi gente", start: date(11, 8), end: nil, section: .personal, isReminder: false, reminderOffsets: []),
                                     actionLabel: nil, createdAt: date(10, 7), status: .pending).reworded
        XCTAssertEqual(card.message, "Quieres pasar más tiempo con tu familia y tus amigos. ¿agendo 1 h 30 min de «Tiempo con mi familia y amigos»?")
        guard case .addHabit(let title, _, _, _, _, _) = card.proposal else { return XCTFail() }
        XCTAssertEqual(title, "Tiempo con mi familia y amigos")
    }

    func testAGoalAlreadyDoneTodayWaitsForTomorrow() throws {
        let gym = event("Ejercicio", date(10, 8), section: .entrenamiento)
        let found = try XCTUnwrap(step(["ejercicio"], events: [gym], now: date(10, 12)))
        XCTAssertTrue(calendar.isDate(found.slot.start, inSameDayAs: date(11)))
        // En «Tus metas» tampoco se ofrecen dos seguidas: con hoy y mañana puestos, sigue el jueves.
        let planned = [gym, event("Ejercicio", date(11, 17), section: .entrenamiento)], about = about(["ejercicio"])
        let item = try XCTUnwrap(Goals.progress(Goals.all(in: about, book: GoalBook()), events: planned, book: GoalBook(), now: date(10, 12), calendar: calendar).first)
        let days = FreeTime.days(events: planned, tasks: [], about: about, now: date(10, 12), calendar: calendar)
        let next = try XCTUnwrap(Goals.slot(for: item, in: days, best: nil, now: date(10, 12), calendar: calendar))
        XCTAssertTrue(calendar.isDate(next.start, inSameDayAs: date(12)))
    }

    func testItDoesNotInsist() {
        func proposal(_ day: Int, _ status: HilanteInitiative.Status) -> HilanteInitiative {
            HilanteInitiative(id: "goal-ejercicio|2026-03-\(day)", kind: .goal, message: "", proposal: nil, actionLabel: nil, createdAt: date(day, 10), status: status)
        }
        XCTAssertNil(step(["ejercicio"], initiatives: [proposal(12, .expired)], now: date(12, 12)), "Una al día")
        XCTAssertNotNil(step(["ejercicio"], initiatives: [proposal(10, .dismissed)], now: date(12, 12)))
        XCTAssertNil(step(["ejercicio"], initiatives: [proposal(10, .dismissed), proposal(11, .dismissed)], now: date(12, 12)), "Dos «no» en la semana")
        XCTAssertNotNil(step(["ejercicio"], initiatives: [proposal(10, .dismissed), proposal(11, .dismissed)], now: date(16, 12)), "Otra semana")
        XCTAssertNil(step([], now: date(12, 12)))
    }

    func testTheProposalStopsBeingValidWhenTheGapIsTaken() throws {
        let now = date(10, 12), found = try XCTUnwrap(step(["ejercicio"], now: now))
        let initiative = try XCTUnwrap(HilanteInitiativePlanner.candidates(tasks: [], events: [], now: now, calendar: calendar, goal: found).first { $0.kind == .goal })
        XCTAssertTrue(HilanteInitiativePlanner.isStillValid(initiative, tasks: [], events: [], now: now, calendar: calendar))
        XCTAssertFalse(HilanteInitiativePlanner.isStillValid(initiative, tasks: [], events: [event("Cena", found.slot.start)], now: now, calendar: calendar))
    }

    func testOnSundayItTellsHowTheWeekWent() throws {
        let goals = Goals.all(in: about(["ejercicio"]), book: GoalBook())
        let gym = [9, 11].map { event("Ejercicio", date($0, 19), section: .entrenamiento) }
        func progress(_ now: Date) -> [Goals.Progress] { Goals.progress(goals, events: gym, book: GoalBook(), now: now, calendar: calendar) }
        XCTAssertNil(Goals.recap(progress(date(14, 18)), now: date(14, 18), calendar: calendar), "Es sábado")
        XCTAssertNil(Goals.recap(progress(date(15, 12)), now: date(15, 12), calendar: calendar))
        let text = try XCTUnwrap(Goals.recap(progress(date(15, 18)), now: date(15, 18), calendar: calendar))
        XCTAssertTrue(text.contains("Ejercicio, 2 de 3."), text)
        let tip = try XCTUnwrap(Goals.sundayTip(goals, events: gym, book: GoalBook(), now: date(10, 9), calendar: calendar))
        XCTAssertEqual(tip.fireDate, date(15, 19))
        XCTAssertEqual(tip.body, "Ejercicio, 2 de 3.")
        XCTAssertEqual(tip.destination, .desk, "Cómo va la semana se ve en la pestaña Focus")
        XCTAssertNil(Goals.sundayTip(goals, events: gym, book: GoalBook(), now: date(15, 20), calendar: calendar))
        XCTAssertNil(Goals.sundayTip([], events: gym, book: GoalBook(), now: date(10, 9), calendar: calendar))
    }
}
