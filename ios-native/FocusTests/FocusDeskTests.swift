import XCTest
@testable import Focus

/// La portada de la pestaña Focus: cómo se cuenta cada propuesta, qué se ve de lo que averiguó y de cada
/// cosa que lleva, y que decidir ahí se pueda deshacer.
@MainActor
final class FocusDeskTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("FocusDesk-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    /// Marzo de 2026: el 10 es martes.
    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func proposal(_ proposal: HilanteInitiative.Proposal, _ kind: HilanteInitiative.Kind, message: String = "", action: String? = nil) -> HilanteInitiative {
        HilanteInitiative(id: UUID().uuidString, kind: kind, message: message, proposal: proposal, actionLabel: action, createdAt: at(9), status: .pending)
    }

    private func decision(_ initiative: HilanteInitiative, tasks: [FocusTask] = [], events: [FocusEvent] = [], goals: [Goals.Progress] = [], now: Date? = nil) -> FocusDesk.Decision? {
        FocusDesk.decision(initiative, tasks: tasks, events: events, goals: goals, now: now ?? at(10), calendar: calendar)
    }

    /// La hora sale con el reloj del iPhone donde corren las pruebas: de 12 o de 24.
    private func clock(_ hour: Int) -> String { NotificationCopy.atClock(at(hour), timeZone: calendar.timeZone) }
    private func hours(_ from: Int, _ to: Int) -> String { NotificationCopy.fromTo(at(from), at(to), timeZone: calendar.timeZone) }

    // MARK: Cómo se cuenta cada propuesta

    func testEachProposalSaysWhatWhenAndWhy() throws {
        let study = FocusTask(title: "Estudiar", dueDate: at(0), dueTime: at(18)), pay = FocusTask(title: "Pagar la luz", dueDate: at(0, day: 9))
        let bread = FocusTask(title: "Comprar pan", dueDate: at(0, day: 8)), water = FocusTask(title: "Regar", dueDate: at(0, day: 7))
        let schedule = try XCTUnwrap(decision(proposal(.scheduleTask(taskID: study.id, start: at(15), end: at(16)), .scheduleTask), tasks: [study]))
        XCTAssertEqual(schedule.title, "Estudiar")
        XCTAssertEqual(schedule.when, "Hoy, \(hours(15, 16))")
        XCTAssertEqual(schedule.why, "Vence hoy \(clock(18)) y ese rato lo tienes libre.")
        XCTAssertEqual(schedule.slot, DateInterval(start: at(15), end: at(16)))
        XCTAssertEqual(schedule.brief, "Agendar «Estudiar» \(clock(15))", "En una línea completa «Focus te propone»")
        XCTAssertNil(decision(proposal(.scheduleTask(taskID: UUID(), start: at(15), end: at(16)), .scheduleTask)), "Sin la tarea no hay nada que decidir")

        let habit = try XCTUnwrap(decision(proposal(.addHabit(title: "Entrenar", start: at(20), end: nil, section: .entrenamiento, isReminder: false, reminderOffsets: []), .habit)))
        XCTAssertEqual([habit.when, habit.why], ["Hoy \(clock(20))", "Los martes lo haces a esta hora."])

        let late = try XCTUnwrap(decision(proposal(.moveTasks(taskIDs: [pay.id], to: at(0)), .moveOverdue), tasks: [pay]))
        XCTAssertEqual([late.title, late.why, late.action, late.brief], ["Pagar la luz", "Quedó atrasada.", "Pasar a hoy", "Pasar «Pagar la luz» a hoy"])
        XCTAssertNil(late.slot, "Mover de día no tiene otra hora")
        let several = try XCTUnwrap(decision(proposal(.moveTasks(taskIDs: [pay.id, bread.id, water.id], to: at(0, day: 11)), .eveningWrap), tasks: [pay, bread, water]))
        XCTAssertEqual([several.title, several.why, several.action, several.brief], ["3 tareas de hoy sin hacer", "Pagar la luz, Comprar pan y 1 más", "Pasar a mañana", "Pasar 3 tareas a mañana"])

        let match = FocusEvent(title: "Fútbol", startTime: at(21), endTime: at(22))
        let remind = try XCTUnwrap(decision(proposal(.remind(eventID: match.id, minutes: 30), .eventReminder), events: [match]))
        XCTAssertEqual([remind.title, remind.when, remind.action, remind.brief], ["Fútbol", "Hoy \(clock(21))", "Avisarme 30 min antes", "Avisarte 30 min antes de «Fútbol»"])
        let whys = [[10, 0], [0], []].map { standard in
            FocusDesk.decision(proposal(.remind(eventID: match.id, minutes: 30), .eventReminder), tasks: [], events: [match], goals: [], standardAlerts: standard, now: at(10), calendar: calendar)?.why
        }
        XCTAssertEqual(whys, ["Por ahora te aviso 10 minutos antes.", "Por ahora te aviso a la hora.", "Todavía no tiene aviso."])
        let always = try XCTUnwrap(decision(proposal(.remindAlways(eventID: match.id, minutes: 60), .eventReminder), events: [match]))
        XCTAssertEqual([always.when, always.why, always.action, always.brief], ["Hoy \(clock(21))", "Se repite: te avisaría siempre 1 hora antes.", "Avisarme siempre", "Avisarte siempre 1 h antes de «Fútbol»"])

        let pill = FocusEvent(title: "Pastilla", startTime: at(8, day: 12), isReminder: true)
        let series = try XCTUnwrap(decision(proposal(.extendSeries(lastID: pill.id), .series, action: "Agregar 2 semanas"), events: [pill]))
        XCTAssertEqual([series.title, series.when, series.action, series.brief], ["Pastilla", "Termina el jueves", "Agregar 2 semanas", "Seguir con «Pastilla» todos los días"])

        let elsewhere = try XCTUnwrap(decision(proposal(.addConnected(title: "Pagar el gas", day: at(0), time: nil), .connected,
                                                        message: "En tus Recordatorios tienes «Pagar el gas» para hoy y no está en Focus. ¿Lo sumo a tus tareas?")))
        XCTAssertEqual([elsewhere.when, elsewhere.why, elsewhere.brief], ["Para hoy", "Lo tienes en tus Recordatorios y no en Focus.", "Sumar «Pagar el gas» a tus tareas"])
    }

    /// En Hoy el motivo no nombra otro día; en la pestaña Focus, sí.
    func testInHoyTheReasonDoesNotNameAnotherDay() throws {
        func whys(_ initiative: HilanteInitiative, _ tasks: [FocusTask] = []) -> [String?] {
            [true, false].map { FocusDesk.decision(initiative, tasks: tasks, events: [], goals: [], onlyToday: $0, now: at(10), calendar: calendar)?.why }
        }
        func whys(due: Date?, at time: Date? = nil) -> [String?] {
            let task = FocusTask(title: "Renovar el pasaporte", category: .algunDia, dueDate: due, dueTime: time)
            return whys(proposal(.scheduleTask(taskID: task.id, start: at(15), end: at(16)), .scheduleTask), [task])
        }
        XCTAssertEqual(whys(due: at(0, day: 13)), ["Puedes adelantarla: ese rato lo tienes libre.", "Es para el viernes y ese rato lo tienes libre."])
        XCTAssertEqual(whys(due: at(0), at: at(18)), Array(repeating: "Vence hoy \(clock(18)) y ese rato lo tienes libre.", count: 2))
        XCTAssertEqual(whys(due: nil), Array(repeating: "No tiene fecha y ese rato lo tienes libre.", count: 2))
        let study = proposal(.addHabit(title: "Estudiar historia", start: at(16), end: at(17), section: .estudio, isReminder: false, reminderOffsets: []), .study,
                             message: "Tienes «Prueba de historia» el viernes. Hoy tienes libre de 16:00 a 17:00. ¿Te agendo «Estudiar historia»?")
        XCTAssertEqual(whys(study), ["Se acerca «Prueba de historia».", "Tienes «Prueba de historia» el viernes."])
    }

    func testAGoalSaysHowTheWeekIsGoing() throws {
        let goal = try XCTUnwrap(Goals.all(in: AboutMe([NovaMemory(category: .projectContext, key: "metas_ejercicio", value: "Quieres hacer ejercicio seguido")]), book: GoalBook()).first)
        let done = FocusEvent(title: "Ejercicio", startTime: at(8, day: 9), endTime: at(9, day: 9), section: .entrenamiento, status: .done)
        let ahead = FocusEvent(title: "Ejercicio", startTime: at(8, day: 13), endTime: at(9, day: 13), section: .entrenamiento)
        let progress = Goals.Progress(goal: goal, done: [done], skipped: [], planned: [ahead])
        let found = try XCTUnwrap(decision(proposal(.addHabit(title: goal.block, start: at(18, day: 11), end: at(19, day: 11), section: .entrenamiento, isReminder: false, reminderOffsets: []), .goal),
                                           goals: [progress]))
        XCTAssertEqual(found.when, "Mañana, \(hours(18, 19))")
        XCTAssertEqual(found.brief, "Agendar «Ejercicio» mañana \(clock(18))")
        XCTAssertEqual(found.why, "Esta semana llevas 1 de 3 y tienes 1 en la agenda.")
        XCTAssertEqual(FocusDesk.withoutQuestion("Esta semana llevas 1 de 3. ¿Agendo «Ejercicio»?"), "Esta semana llevas 1 de 3.")
    }

    func testOtherTimesAreFreeAndCloseToTheSameHour() {
        let slot = DateInterval(start: at(17), end: at(18))
        func day(_ number: Int, _ gaps: [(Int, Int)], kept: Bool = false) -> FreeTime.Day {
            FreeTime.Day(date: at(0, day: number), gaps: gaps.map { FreeTime.Gap(start: at($0.0, day: number), end: at($0.1, day: number)) }, isKeptFree: kept, isWide: false)
        }
        let options = FocusDesk.otherTimes(slot, days: [day(10, [(15, 22)]), day(11, [(9, 10), (19, 21)]), day(12, [(8, 22)], kept: true), day(13, [(10, 12)]), day(14, [])], calendar: calendar)
        XCTAssertEqual(options.map(\.start), [at(18), at(19, day: 11), at(11, day: 13)], "Hoy ofrece otra hora, no la misma; lo que quiere dejar libre no se toca")
        XCTAssertTrue(options.allSatisfy { $0.duration == 3600 })
        XCTAssertEqual(FocusDesk.otherTimes(slot, days: (10...16).map { day($0, [(8, 22)]) }, calendar: calendar).count, 4)
    }

    // MARK: Te averigüé

    private func note(_ text: String = "Tu equipo juega el sábado a las 18:00.", at date: Date, source: WebSource? = nil, status: DayNote.Status = .read) -> DayNote {
        DayNote(id: UUID(), at: date, text: text, kind: "tema", status: status, source: source)
    }

    private func page(_ date: String? = nil, _ time: String? = nil) -> WebSource { WebSource(title: "Federación", url: "https://example.com/fecha", date: date, time: time) }

    func testWhatItFoundStaysUntilItHappens() {
        let match = note(at: at(9, day: 6), source: page("2026-03-14", "18:00")), over = note(at: at(9), source: page("2026-03-10", "09:30"))
        let undated = note(at: at(9, day: 8), source: page()), old = note(at: at(9, day: 6), source: page())
        let today = note("¿Cómo te fue?", at: at(8)), yesterday = note("Una idea", at: at(20, day: 9)), later = note(at: at(18), status: .scheduled)
        let all = [match, over, undated, old, today, yesterday, later]
        XCTAssertEqual(FocusDesk.notes(all, opinions: [], now: at(10), calendar: calendar).map(\.id), [today.id, undated.id, match.id])
        let bad = NoteOpinion(id: match.id, text: match.text, kind: match.kind, at: match.at, saidAt: at(9), liked: false, reason: nil)
        XCTAssertFalse(FocusDesk.notes(all, opinions: [bad], now: at(10), calendar: calendar).contains(match), "«Menos así» lo saca")
        XCTAssertEqual(FocusDesk.notesTitle([match]), "Te averigüé")
        XCTAssertEqual(FocusDesk.notesTitle([match, today]), "Te escribí")
    }

    func testOnlyWhatHasADateAndIsNotOnTheAgendaCanBeScheduled() {
        let match = note(at: at(9), source: page("2026-03-14", "18:00"))
        func can(_ note: DayNote, _ events: [FocusEvent] = []) -> Bool { FocusDesk.canSchedule(note, events: events, now: at(10), calendar: calendar) }
        XCTAssertTrue(can(match))
        XCTAssertFalse(can(match, [FocusEvent(title: "Partido", startTime: at(18, day: 14))]), "Ya está")
        XCTAssertTrue(can(match, [FocusEvent(title: "Cena", startTime: at(21, day: 14))]))
        XCTAssertFalse(can(note(at: at(9), source: page())))
        XCTAssertFalse(can(note(at: at(9), source: page("2026-03-09"))))
        let festival = note("El festival de jazz es el sábado.", at: at(9), source: page("2026-03-14"))
        XCTAssertTrue(can(festival, [FocusEvent(title: "Dentista", startTime: at(9, day: 14))]))
        XCTAssertFalse(can(festival, [FocusEvent(title: "Festival de jazz", startTime: at(9, day: 14))]))
        XCTAssertEqual(FocusDesk.scheduleRequest(festival), "Agenda esto que me averiguaste: «El festival de jazz es el sábado.»")
        // Se manda y se guarda en 24 horas. Se ve con el reloj del iPhone, y lo que escribe la persona no cambia.
        let asked = FocusDesk.scheduleRequest(note("El partido es a las 18:00.", at: at(9)))
        XCTAssertEqual(asked, "Agenda esto que me averiguaste: «El partido es a las 18:00.»")
        XCTAssertEqual(FocusDesk.shown(asked, locale: Locale(identifier: "es_ES")), asked)
        let twelve = FocusDesk.shown(asked, locale: Locale(identifier: "en_US"))
        XCTAssertTrue(twelve.hasPrefix("Agenda esto que me averiguaste: «El partido es a las 6:00"), twelve)
        XCTAssertTrue(twelve.hasSuffix("»"), twelve)
        XCTAssertEqual(FocusDesk.shown("fútbol a las 18:00", locale: Locale(identifier: "en_US")), "fútbol a las 18:00")
    }

    /// Una app anterior guardó la página sin fecha, y el servidor puede no mandarla.
    func testASourceWithoutADateStillOpens() throws {
        let old = try JSONDecoder().decode(WebSource.self, from: Data(#"{"title":"Federación","url":"https://example.com/a"}"#.utf8))
        XCTAssertNotNil(old.link)
        XCTAssertNil(old.expires(calendar))
        XCTAssertEqual(page("2026-03-14", "18:00").moment(calendar), at(18, day: 14))
        XCTAssertEqual(page("2026-03-14").expires(calendar), at(0, day: 15))
        XCTAssertNil(page("mañana").day(calendar))
    }

    // MARK: Lo que lleva

    private func doors(_ errands: [Errand] = [], canAsk: Bool = true, notes: [DayNote] = [], birthdays: [Birthday] = [], shown: Set<UUID> = [],
                       goals: [Goals.Progress] = [], topics: [String] = [], topicsPaused: Bool = false, help: String? = nil) -> [String] {
        FocusDesk.doors(errands: errands, canAsk: canAsk, notes: notes, birthdays: Birthdays.upcoming(birthdays, now: at(10), calendar: calendar), shown: shown,
                        goals: goals, topics: topics, topicsPaused: topicsPaused, help: help, calendar: calendar).map { "\($0.title): \($0.detail)" }
    }

    /// Una línea por cada cosa, siempre con el mismo nombre: cómo va o, si no hay nada, para qué sirve.
    func testEachDoorSaysHowItIsGoing() throws {
        let invitations = ["Cumpleaños: Te aviso antes, con ideas para el regalo.", "Metas: Te propongo ratos y llevo la cuenta.", "Temas: Sigo a tu equipo o artista y te cuento."]
        XCTAssertEqual(doors(), ["Encargos: Lo busco en internet y te aviso."] + invitations)
        XCTAssertEqual(doors(canAsk: false), invitations, "Sin cuenta no se puede encargar nada")
        XCTAssertEqual(doors(notes: [note(at: at(9), source: page())])[1].components(separatedBy: ":")[0], "Te averigüé")
        XCTAssertEqual(doors(canAsk: false, help: "Compras, el auto y más."), ["Ayudas: Compras, el auto y más."] + invitations)
        // Con más de cuatro, cada una cabe en un renglón.
        let short = ["Encargos: Lo busco y te aviso.", "Ayudas: Compras, el auto y más.", "Cumpleaños: Te aviso con tiempo.", "Metas: Te busco los ratos.", "Temas: Te cuento qué pasa."]
        XCTAssertEqual(doors(help: "Compras, el auto y más."), short)
        XCTAssertEqual(doors(notes: [note(at: at(9), source: page())], help: "Compras, el auto y más.").filter { !$0.hasPrefix("Te averigüé") }, short)

        let ana = Birthday(name: "Ana", month: 3, day: 16, year: 1997, relation: "hermana"), leo = Birthday(name: "Leo", month: 9, day: 2)
        XCTAssertEqual(doors(birthdays: [leo, ana])[1], "Cumpleaños: Ana, en 6 días")
        XCTAssertEqual(doors(birthdays: [leo])[1], "Cumpleaños: Leo, el 2 de septiembre", "Aunque falte mucho, se ve que está anotado")
        // Con su tarjeta más arriba no se repite: queda el que sigue, o cuántos hay.
        XCTAssertEqual(doors(birthdays: [leo, ana], shown: [ana.id])[1], "Cumpleaños: Leo, el 2 de septiembre")
        XCTAssertEqual(doors(birthdays: [ana], shown: [ana.id])[1], "Cumpleaños: Uno anotado")

        let goal = try XCTUnwrap(Goals.all(in: AboutMe([NovaMemory(category: .projectContext, key: "metas_ejercicio", value: "Quieres hacer ejercicio seguido")]), book: GoalBook()).first)
        let done = FocusEvent(title: "Ejercicio", startTime: at(8, day: 9), endTime: at(9, day: 9), section: .entrenamiento, status: .done)
        XCTAssertEqual(doors(goals: [Goals.Progress(goal: goal, done: [done], skipped: [], planned: [])])[2], "Metas: Ejercicio 1 de 3")
        XCTAssertEqual(doors(topics: ["Astronomía", "Tenis", "Ajedrez"])[3], "Temas: Astronomía, Tenis y 1 más")
        XCTAssertEqual(doors(topics: ["Tenis"], topicsPaused: true)[3], "Temas: En pausa")
    }

    /// Los encargos cuentan primero lo que espera a la persona y después lo que va en camino.
    func testTheErrandsDoorSaysWhatIsWaiting() {
        func errand(_ title: String, _ outcome: Errand.Outcome? = nil, searching: Bool = false, closed: Bool = false) -> Errand {
            Errand(request: title, title: title, createdAt: at(9), attempt: searching ? .init(id: UUID(), kind: .find, since: at(9)) : nil, outcome: outcome, closed: closed,
                   watch: closed ? .init(text: "18:00") : nil)
        }
        let gift = errand("Un regalo", .found), trip = errand("Un pasaje", .found), gym = errand("Un gimnasio", searching: true), match = errand("El partido", .found, closed: true)
        func first(_ errands: [Errand]) -> FocusDesk.Door? {
            FocusDesk.doors(errands: errands, canAsk: true, notes: [], birthdays: [], goals: [], topics: [], topicsPaused: false, calendar: calendar).first
        }
        var news = gift
        news.seen = false
        XCTAssertEqual(first([gym, gift])?.detail, "Listo: Un regalo")
        XCTAssertEqual([first([gym, news])?.calls, first([gym, gift])?.calls], [true, false], "El punto se apaga al verlo")
        XCTAssertEqual(first([gift, trip])?.detail, "2 listos")
        XCTAssertEqual(first([gift, errand("Un hotel", .question)])?.detail, "Me falta un dato: Un hotel")
        XCTAssertEqual(first([errand("Un hotel", .question)])?.calls, true, "Hasta que conteste")
        XCTAssertEqual(first([gym])?.detail, "Buscando: Un gimnasio")
        XCTAssertEqual([first([gym])?.isWorking, first([gym])?.calls], [true, false])
        XCTAssertEqual(first([errand("Un unicornio", .nothing)])?.detail, "Novedades: Un unicornio")
        XCTAssertEqual(first([match])?.detail, "Atento a: El partido")
        XCTAssertEqual(FocusDesk.doors(errands: [match], canAsk: false, notes: [], birthdays: [], goals: [], topics: [], topicsPaused: false).first?.page, .errands, "Con la sesión cerrada, lo suyo sigue ahí")
    }

    func testTheHeadingSumsItUp() {
        func heading(_ cards: Int = 0, _ notes: [DayNote] = [], follows: Bool = true) -> [String?] {
            let text = FocusDesk.summary(cards: cards, notes: notes, follows: follows)
            return [text.title, text.detail]
        }
        XCTAssertEqual(heading(2, [note(at: at(9), source: page())]), ["Esto tengo para ti", nil], "Lo que hay que decidir está justo debajo")
        XCTAssertEqual(heading(0, [note(at: at(9), source: page())]), ["Esto tengo para ti", "Algo que te averigüé"])
        XCTAssertEqual(heading()[0], "Todo al día")
        XCTAssertEqual(heading(follows: false)[0], "Trabajo para ti")
    }

    // MARK: Decidir y deshacer

    private func desk() -> (store: FocusDataStore, task: FocusTask) {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false), task = FocusTask(title: "Entregar informe", dueDate: at(0))
        store.addTask(task)
        return (store, task)
    }

    func testLookingAtTheDeskWritesNothingAndAcceptingCanBeUndone() throws {
        let (store, task) = desk(), before = try XCTUnwrap(store.tasks.first)
        let offer = try XCTUnwrap(store.deskProposals(now: at(10)).first { $0.kind == .scheduleTask })
        XCTAssertTrue(store.novaMessages.isEmpty, "Mirar no escribe en la conversación")
        XCTAssertTrue(store.hilanteInitiatives.isEmpty)

        XCTAssertTrue(store.decide(offer, accepting: true, now: at(10, 1)))
        let event = try XCTUnwrap(store.events.first)
        XCTAssertEqual(store.tasks.first?.linkedEventId, event.id)
        XCTAssertFalse(store.deskProposals(now: at(10, 2)).contains { $0.id == offer.id })
        XCTAssertTrue(store.novaMessages.last?.content.hasPrefix("Listo. «Entregar informe» quedó hoy de") == true)

        let receipt = try XCTUnwrap(store.pendingChange)
        XCTAssertEqual(receipt.text, "Agendé «Entregar informe»")
        XCTAssertTrue(store.undoChange(receipt))
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.tasks.first { $0.id == task.id }, before)
        XCTAssertTrue(store.deskProposals(now: at(10, 2)).contains { $0.id == offer.id }, "Vuelve a estar por decidir")
    }

    func testAnotherTimeIsTheOneThePersonChose() throws {
        let (store, _) = desk()
        store.addEvent(FocusEvent(title: "Clase", startTime: at(9, day: 12), endTime: at(12, day: 12)))
        let offer = try XCTUnwrap(store.deskProposals(now: at(10)).first { $0.kind == .scheduleTask })
        XCTAssertTrue(store.decide(offer, accepting: true, at: DateInterval(start: at(11, day: 12), end: at(11, 45, day: 12)), now: at(10, 1)), "La hora la eligió ella, aunque a esa hora tenga clase")
        let event = try XCTUnwrap(store.events.first { $0.title == "Entregar informe" })
        XCTAssertEqual([event.startTime, event.endTime], [at(11, day: 12), at(11, 45, day: 12)])
        XCTAssertEqual(store.novaMessages.last?.content, "Listo. «Entregar informe» quedó el jueves de 11:00 a 11:45.")

        let other = desk().store, again = try XCTUnwrap(other.deskProposals(now: at(10)).first { $0.kind == .scheduleTask })
        XCTAssertFalse(other.decide(again, accepting: true, at: DateInterval(start: at(9), end: at(9, 30)), now: at(10, 1)), "Una hora que ya pasó no se agenda")
    }

    func testDismissingAndMovingCanBeUndone() throws {
        let (store, _) = desk()
        let late = FocusTask(title: "Comprar pan", dueDate: at(0, day: 9))
        store.addTask(late)
        let move = try XCTUnwrap(store.deskProposals(now: at(10)).first { $0.kind == .moveOverdue })
        XCTAssertTrue(store.decide(move, accepting: false, now: at(10)))
        XCTAssertFalse(store.deskProposals(now: at(10, 1)).contains { $0.id == move.id })
        XCTAssertEqual(store.pendingChange?.text, "Propuesta descartada")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertTrue(store.deskProposals(now: at(10, 1)).contains { $0.id == move.id })

        XCTAssertTrue(store.decide(move, accepting: true, now: at(10, 2)))
        XCTAssertEqual(store.tasks.first { $0.id == late.id }?.dueDate, at(0))
        XCTAssertEqual(store.pendingChange?.text, "Pasé «Comprar pan» a hoy")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.tasks.first { $0.id == late.id }?.dueDate, at(0, day: 9))
    }

    func testAReminderFromTheDeskCanBeUndone() throws {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.updateSettings { $0.notificationsEnabled = true; $0.remindersEnabled = true }
        let match = FocusEvent(title: "Jugar fútbol", startTime: at(20), endTime: at(21))
        store.addEvent(match)
        let offer = try XCTUnwrap(store.deskProposals(now: at(15)).first { $0.kind == .eventReminder })
        XCTAssertTrue(store.decide(offer, accepting: true, now: at(15, 1)))
        XCTAssertEqual(store.events.first?.reminderOffsets, [30, 0])
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertNil(store.events.first?.reminderOffsets)
    }

    // MARK: Entre la portada y la conversación

    func testTheTabOpensOnTheDeskAndComesBackToTheConversation() {
        let nav = NavigationCoordinator()
        nav.selectedTab = .nova
        XCTAssertFalse(nav.conversing, "Abre en lo que tiene para la persona")
        nav.conversing = true
        nav.selectedTab = .calendario
        nav.selectedTab = .nova
        XCTAssertTrue(nav.conversing, "Fue a mirar su agenda y volvió: sigue donde estaba")
        nav.selectedTab = .nova
        XCTAssertFalse(nav.conversing, "Tocar la pestaña abierta vuelve al principio")
        nav.selectedTab = .miDia
        nav.openNova()
        XCTAssertTrue(nav.conversing, "«Ver la conversación» y los avisos llegan directo a ella")
    }

    /// Quien vuelve a Agenda la encuentra en hoy (pedido del dueño, 30-12-2026), salvo que la lleven a un día.
    func testLeavingAgendaSendsItBackToToday() async throws {
        for tab in [MainTab.miDia, .tareas, .nova] {
            let nav = NavigationCoordinator()
            nav.selectedTab = .calendario
            XCTAssertNil(nav.agendaReturn, "Llegar no la mueve")
            nav.selectedTab = tab
            XCTAssertNil(nav.agendaReturn, "Mientras se va, no se la ve saltar")
            for _ in 0..<100 where nav.agendaReturn == nil { try await Task.sleep(for: .milliseconds(50)) }
            XCTAssertEqual(nav.agendaReturn, .left)
        }
        // Quien vuelve antes también la encuentra en hoy, y no se le mueve cuando ya la está mirando.
        let quick = NavigationCoordinator()
        quick.selectedTab = .calendario
        quick.selectedTab = .miDia
        quick.selectedTab = .calendario
        XCTAssertEqual(quick.agendaReturn, .left)
        quick.agendaReturn = nil
        try await Task.sleep(for: .milliseconds(800))
        XCTAssertNil(quick.agendaReturn)
        let nav = NavigationCoordinator()
        nav.selectedTab = .calendario
        nav.selectedTab = .calendario
        XCTAssertEqual(nav.agendaReturn, .tapped, "Tocar la pestaña abierta también vuelve a hoy")
        nav.agendaReturn = nil
        nav.selectedTab = .ajustes
        XCTAssertNil(nav.agendaReturn, "Los Ajustes se abren encima: no se fue")
        // Desde otra pestaña, o estando ahí, un aviso lleva a su día.
        for tab in [MainTab.miDia, .calendario] {
            nav.selectedTab = tab
            nav.openCalendar(on: Date().addingTimeInterval(3 * 86_400))
            XCTAssertNil(nav.agendaReturn)
            XCTAssertEqual(nav.pendingCalendarDate, Calendar.current.startOfDay(for: Date().addingTimeInterval(3 * 86_400)))
        }
    }
}
