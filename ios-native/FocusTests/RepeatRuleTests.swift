import UserNotifications
import XCTest
@testable import Focus

/// «Todos los días» sigue hasta que la persona diga que pare: qué fechas le tocan, cómo se detiene, se cambia y avisa.
@MainActor
final class RepeatRuleTests: XCTestCase {
    private var directory: URL!
    private let calendar = Calendar.current
    /// En Chile el reloj cambia a medianoche: hay un día que empieza a la 1 y otro que dura 25 horas.
    private let santiago: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        return calendar
    }()

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Repeats-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        NovaAIConsent.revoke()
        FocusLocalStore.flush()
        FocusLocalStore.clearAll()
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Las fechas

    /// «2026-12-25 08:00», en Santiago.
    private func date(_ text: String) -> Date {
        let parts = text.split { "- :".contains($0) }.compactMap { Int($0) }
        return santiago.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: parts.count > 3 ? parts[3] : 0, minute: parts.count > 4 ? parts[4] : 0))!
    }

    private func rule(_ every: RepeatRule.Every, _ first: String, until: String? = nil) -> RepeatRule {
        RepeatRule(id: UUID(), every: every, model: FocusEvent(title: "Regar", startTime: date(first)), until: until.map(date), filled: date(first))
    }

    private func days(_ rule: RepeatRule, _ from: String, _ through: String) -> [String] {
        rule.days(from: date(from), through: date(through), calendar: santiago).map {
            let parts = santiago.dateComponents([.month, .day], from: $0)
            return "\(parts.day ?? 0)/\(parts.month ?? 0)"
        }
    }

    func testEachKindFallsOnItsDays() {
        // El 25 de diciembre de 2026 es viernes.
        XCTAssertEqual(days(rule(.everyDay, "2026-12-25 08:00"), "2026-12-20", "2026-12-28"), ["25/12", "26/12", "27/12", "28/12"], "Nada antes de la primera")
        XCTAssertEqual(days(rule(.everyDay, "2026-12-25 08:00", until: "2026-12-27"), "2026-12-25", "2027-01-10"), ["25/12", "26/12", "27/12"])
        XCTAssertEqual(days(rule(.days(2), "2026-12-25 08:00"), "2026-12-26", "2026-12-31"), ["27/12", "29/12", "31/12"], "Día por medio, contando desde la primera")
        XCTAssertEqual(days(rule(.workdays, "2026-12-25 08:00"), "2026-12-25", "2026-12-30"), ["25/12", "28/12", "29/12", "30/12"])
        XCTAssertEqual(days(rule(.weekdays([3, 5], weeks: 2), "2026-12-22 08:00"), "2026-12-22", "2027-01-20"), ["22/12", "24/12", "5/1", "7/1", "19/1"])
        XCTAssertEqual(days(rule(.month(day: 31, every: 1), "2027-01-31 08:00"), "2027-01-01", "2027-05-01"), ["31/1", "28/2", "31/3", "30/4"], "En un mes corto, el último")
        XCTAssertEqual(days(rule(.month(day: 15, every: 6), "2027-01-15 08:00"), "2027-01-01", "2028-02-01"), ["15/1", "15/7", "15/1"])
        XCTAssertEqual(days(rule(.month(day: 29, every: 12), "2028-02-29 08:00"), "2028-01-01", "2032-03-01"), ["29/2", "28/2", "28/2", "28/2", "29/2"])
        XCTAssertEqual(days(rule(.monthWeekday(2, nth: 1), "2027-01-04 08:00"), "2027-01-01", "2027-04-30"), ["4/1", "1/2", "1/3", "5/4"])
        XCTAssertEqual(days(rule(.monthWeekday(6, nth: -1), "2026-12-25 08:00"), "2026-12-01", "2027-03-31"), ["25/12", "29/1", "26/2", "26/3"])
    }

    func testItStartsOnTheFirstDayThatFits() {
        func first(_ every: RepeatRule.Every, _ from: String) -> Date? { every.first(from: date(from), calendar: santiago) }
        XCTAssertEqual(first(.everyDay, "2026-12-25 19:00"), date("2026-12-25"))
        XCTAssertEqual(first(.weekdays([3], weeks: 1), "2026-12-25"), date("2026-12-29"))
        XCTAssertEqual(first(.month(day: 31, every: 1), "2027-02-05"), date("2027-02-28"))
        XCTAssertEqual(first(.monthWeekday(2, nth: 1), "2026-12-25"), date("2027-01-04"))
        XCTAssertEqual(first(.monthWeekday(1, nth: -1), "2026-12-28"), date("2027-01-31"))
    }

    /// El 5 de septiembre de 2027 empieza a la 1, y el 3 de abril tiene 25 horas.
    func testTheClockChangeNeitherSkipsNorRepeatsADay() throws {
        for (from, through) in [("2027-09-01", "2027-09-10"), ("2027-04-01", "2027-04-10")] {
            let water = rule(.everyDay, "2026-12-25 08:00"), dates = water.days(from: date(from), through: date(through), calendar: santiago)
            XCTAssertEqual(dates.count, 10, from)
            XCTAssertTrue(dates.allSatisfy { santiago.startOfDay(for: $0) == $0 }, "Cada uno es el comienzo de su día")
            let events = dates.compactMap { water.occurrence(on: $0, calendar: santiago) }
            XCTAssertTrue(events.allSatisfy { santiago.component(.hour, from: $0.startTime) == 8 }, "Siempre a las 8")
            XCTAssertEqual(Set(events.map(\.id)).count, 10)
            XCTAssertEqual(days(rule(.weekdays([1], weeks: 1), "2027-03-28 00:30"), from, through).count, 1, "Un solo domingo")
        }
        // A las 0:30 de ese día no hay hora: suena apenas empieza, ese mismo día.
        let night = rule(.everyDay, "2026-12-25 00:30")
        let odd = try XCTUnwrap(night.occurrence(on: date("2027-09-05 12:00"), calendar: santiago))
        XCTAssertTrue(santiago.isDate(odd.startTime, inSameDayAs: date("2027-09-05 12:00")), "\(odd.startTime)")
    }

    func testItIsSaidInWords() {
        func label(_ every: RepeatRule.Every) -> String { rule(every, "2026-12-25 08:00").label }
        XCTAssertEqual(label(.everyDay), "todos los días")
        XCTAssertEqual(label(.days(2)), "día por medio")
        XCTAssertEqual(label(.days(3)), "cada 3 días")
        XCTAssertEqual(label(.days(14)), "cada 2 semanas")
        XCTAssertEqual(label(.workdays), "de lunes a viernes")
        XCTAssertEqual(label(.weekdays([3], weeks: 1)), "todos los martes")
        XCTAssertEqual(label(.weekdays([1], weeks: 1)), "todos los domingos")
        XCTAssertEqual(label(.weekdays([5, 3], weeks: 1)), "los martes y jueves")
        XCTAssertEqual(label(.weekdays([1, 7], weeks: 1)), "los sábados y domingos")
        XCTAssertEqual(label(.weekdays([2, 4, 6], weeks: 1)), "los lunes, miércoles y viernes")
        XCTAssertEqual(label(.weekdays([3], weeks: 2)), "los martes, semana por medio")
        XCTAssertEqual(label(.month(day: 15, every: 1)), "el 15 de cada mes")
        XCTAssertEqual(label(.month(day: 31, every: 1)), "el último día de cada mes")
        XCTAssertEqual(label(.month(day: 3, every: 6)), "cada 6 meses")
        XCTAssertEqual(label(.month(day: 3, every: 12)), "todos los años")
        XCTAssertEqual(label(.monthWeekday(2, nth: 1)), "el primer lunes de cada mes")
        XCTAssertEqual(label(.monthWeekday(6, nth: -1)), "el último viernes de cada mes")
        XCTAssertEqual(label(.monthWeekday(1, nth: 3)), "el tercer domingo de cada mes")
        var some = rule(.everyDay, "2026-12-25 08:00")
        XCTAssertEqual(some.end, "hasta que me digas que pare")
        some.until = calendar.date(from: DateComponents(year: 2027, month: 1, day: 10))
        XCTAssertEqual(some.fullLabel, "todos los días, hasta el 10 de enero")
    }

    func testDaysAreAddedTakenAndMoved() {
        XCTAssertEqual(RepeatRule.Every.weekdays([3], weeks: 1).joined(with: .weekdays([5], weeks: 1)), .weekdays([3, 5], weeks: 1))
        XCTAssertEqual(RepeatRule.Every.workdays.joined(with: .weekdays([1, 7], weeks: 1)), .everyDay)
        XCTAssertNil(RepeatRule.Every.days(2).joined(with: .weekdays([5], weeks: 1)), "No caben en una")
        XCTAssertEqual(RepeatRule.Every.everyDay.without([1, 7]), .workdays)
        XCTAssertNil(RepeatRule.Every.weekdays([3], weeks: 1).without([3]))
        XCTAssertEqual(RepeatRule.Every.workdays.only([3, 7]), .weekdays([3], weeks: 1))
        XCTAssertNil(RepeatRule.Every.workdays.only([7]))
        // Del martes 22 al jueves 24.
        XCTAssertEqual(RepeatRule.Every.weekdays([3, 6], weeks: 1).moved(from: date("2026-12-22 08:00"), to: date("2026-12-24 08:00"), calendar: santiago), .weekdays([5, 6], weeks: 1))
        XCTAssertEqual(RepeatRule.Every.month(day: 22, every: 1).moved(from: date("2026-12-22 08:00"), to: date("2026-12-24 08:00"), calendar: santiago), .month(day: 24, every: 1))
        XCTAssertEqual(RepeatRule.Every.everyDay.moved(from: date("2026-12-22 08:00"), to: date("2026-12-24 08:00"), calendar: santiago), .everyDay)
    }

    /// Sin internet nadie más lo lee.
    func testTheLastDayIsReadWithoutInternet() {
        func last(_ text: String) -> Date? { RepeatRule.lastDay(in: text, from: date("2026-12-25 08:00"), calendar: santiago) }
        XCTAssertEqual(last("todos los días a las 8 hasta el viernes"), date("2027-01-01"))
        XCTAssertEqual(last("todos los días hasta el 10 de enero"), date("2027-01-10"))
        XCTAssertEqual(last("todos los días hasta el 15"), date("2027-01-15"))
        XCTAssertEqual(last("todos los días por 5 días"), date("2026-12-29"))
        XCTAssertEqual(last("todos los días durante dos semanas"), date("2027-01-07"))
        XCTAssertEqual(last("todos los días por un mes"), date("2027-01-24"))
        XCTAssertEqual(last("todos los días hasta fin de mes"), date("2026-12-31"))
        XCTAssertEqual(last("todos los días hasta fines de marzo"), date("2027-03-31"))
        XCTAssertEqual(last("de 4 hasta las 6, todos los días hasta marzo"), date("2027-03-31"))
        XCTAssertNil(last("todos los días de 4 hasta las 6"), "Eso es a qué hora termina")
        XCTAssertNil(last("todos los días hasta que te diga"))
        XCTAssertNil(last("todos los días"))
    }

    // MARK: En la agenda

    /// Hoy a esa hora, o dentro de `days` días.
    private func at(_ hour: Int, _ minute: Int = 0, _ days: Int = 0) -> Date {
        let day = calendar.startOfDay(for: calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: Date())) ?? Date())
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    private func makeStore() -> FocusDataStore {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.events = []
        store.tasks = []
        store.novaMessages = []
        NovaAIConsent.grant()
        return store
    }

    private struct DidNotStart: Error {}

    private func started(_ every: RepeatRule.Every, _ model: FocusEvent, in store: FocusDataStore, until: Date? = nil, now: Date = Date()) throws -> RepeatRule {
        guard case .started(let rule, _, _) = store.startSeries(every, like: model, until: until, now: now) else { throw DidNotStart() }
        return rule
    }

    private func pill(_ day: Int = 1, hour: Int = 8, alarm: Bool? = nil) -> FocusEvent {
        FocusEvent(title: "Pastilla", startTime: at(hour, 0, day), isReminder: true, reminderOffsets: [0], alarm: alarm)
    }

    /// Las que vienen después de esa, cada una con su hora.
    private func hours(_ store: FocusDataStore, after date: Date = Date()) -> [Int] {
        store.events.filter { $0.startTime > date }.map { calendar.component(.hour, from: $0.startTime) }
    }

    /// El reclamo del dueño: «lo hace hasta 14 veces, no para siempre».
    func testEveryDayNeverEnds() throws {
        let store = makeStore()
        let rule = try started(.everyDay, pill(), in: store)
        XCTAssertNil(rule.until)
        XCTAssertEqual(store.events.count, 36, "Más de un mes puesto desde el primer momento")
        XCTAssertTrue(store.events.allSatisfy { $0.seriesID == rule.id && $0.isReminder == true && $0.reminderOffsets == [0] })
        // Dos años abriendo Focus una vez por semana: nunca falta un día ni hay uno dos veces.
        for week in 1...104 {
            store.fillSeries(now: at(9, 0, week * 7))
            let days = store.events.map { calendar.startOfDay(for: $0.startTime) }
            XCTAssertEqual(Set(days).count, days.count, "Semana \(week)")
            XCTAssertTrue(Set(days).isSuperset(of: (1...20).map { calendar.startOfDay(for: at(8, 0, week * 7 + $0)) }), "Semana \(week)")
        }
        // Y después de tres meses sin abrirla, sigue desde ese día.
        store.fillSeries(now: at(9, 0, 104 * 7 + 90))
        XCTAssertNotNil(store.events.first { calendar.isDate($0.startTime, inSameDayAs: at(8, 0, 104 * 7 + 100)) })
        XCTAssertEqual(store.repeatRules?.count, 1)
    }

    /// La regla se guarda en el iPhone con la agenda.
    func testItIsStillThereAfterClosingFocus() throws {
        let rule = try started(.everyDay, pill(), in: makeStore())
        FocusLocalStore.flush()
        let again = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertEqual(again.repeatRules?.map(\.id), [rule.id])
        XCTAssertEqual(again.events.count, 36)
        XCTAssertEqual(again.repeatRule(of: try XCTUnwrap(again.events.last))?.label, "todos los días")
    }

    /// Las catorce de antes, sin regla, siguen solas apenas se abre la versión nueva.
    func testTheFourteenFromBeforeKeepGoing() throws {
        func agenda() -> [FocusEvent] { (-3...10).map { pill($0) } }
        let store = makeStore(), old = agenda()
        store.events = old
        store.fillSeries()
        let rule = try XCTUnwrap(store.repeatRules?.first)
        XCTAssertEqual(store.repeatRules?.count, 1)
        XCTAssertEqual(rule.every, .everyDay)
        XCTAssertNil(rule.until)
        XCTAssertTrue(Set(store.events.map(\.id)).isSuperset(of: old.map(\.id)), "Las que ya estaban siguen siendo las mismas")
        XCTAssertTrue(store.events.filter { $0.startTime >= calendar.startOfDay(for: Date()) }.allSatisfy { $0.seriesID == rule.id })
        let count = store.events.count
        XCTAssertEqual(count, 3 + 36)
        store.fillSeries()
        XCTAssertEqual(store.events.count, count)
        XCTAssertTrue(DailySeries.ending(in: store.events, now: at(9, 0, 8)).isEmpty, "Ya no pregunta si sigo")

        // Otro iPhone con la misma cuenta pone las mismas, no otras.
        FocusLocalStore.useTestingDirectory(directory.appendingPathComponent("otro"))
        let other = makeStore()
        other.events = old
        other.fillSeries()
        XCTAssertEqual(Set(other.events.map(\.id)), Set(store.events.map(\.id)))

        // Nueve seguidas no son «todos los días», y lo que dijo que no quería seguir tampoco.
        FocusLocalStore.useTestingDirectory(directory.appendingPathComponent("pocas"))
        let few = makeStore()
        few.events = (0...8).map { pill($0) }
        few.fillSeries()
        XCTAssertEqual(few.repeatRules, [])
        XCTAssertEqual(few.events.count, 9)
    }

    /// Un tratamiento o algo que ya tenía un final no se vuelve eterno por actualizar Focus: se ofrece seguir.
    func testWhatWasMeantToEndStillEnds() {
        func two(_ title: String, _ hours: [Int]) -> [FocusEvent] {
            (0..<14).flatMap { day in hours.map { FocusEvent(title: title, startTime: at($0, 0, day), isReminder: true, reminderOffsets: [0]) } }
        }
        let treatment = makeStore()
        treatment.events = two("Antibiótico", [6, 14, 22])
        treatment.fillSeries()
        XCTAssertEqual(treatment.repeatRules, [])
        XCTAssertEqual(treatment.events.count, 14 * 3)

        FocusLocalStore.useTestingDirectory(directory.appendingPathComponent("dicho"))
        let said = makeStore()
        said.novaMessages = [NovaMessage(role: .user, content: "todos los días por 10 días a las 8 tomar el jarabe", timestamp: at(7, 0, -1)), NovaMessage(role: .nova, content: "Listo.")]
        said.events = two("Tomar el jarabe", [8]) + two("Regar", [20])
        said.fillSeries()
        XCTAssertEqual(said.repeatRules?.map(\.model.title), ["Regar"], "Lo demás sigue siempre")
    }

    func testTwelveTuesdaysBecomeEveryTuesday() throws {
        let store = makeStore()
        store.events = (0..<8).map { FocusEvent(title: "Inglés", startTime: at(18, 0, 1 + $0 * 7), endTime: at(19, 0, 1 + $0 * 7)) }
        store.fillSeries()
        let rule = try XCTUnwrap(store.repeatRules?.first)
        XCTAssertEqual(rule.every, .weekdays([calendar.component(.weekday, from: at(18, 0, 1))], weeks: 1))
        XCTAssertGreaterThan(store.events.count, 11)
        XCTAssertTrue(store.events.allSatisfy { $0.endTime?.timeIntervalSince($0.startTime) == 3_600 })
    }

    /// Sin nada en la agenda puede que todavía esté llegando de la cuenta: no se da por revisada.
    func testAnEmptyAgendaIsLookedAtAgain() {
        let store = makeStore()
        store.fillSeries()
        XCTAssertNil(store.repeatRules)
        store.events = (0...13).map { pill($0) }
        store.fillSeries()
        XCTAssertEqual(store.repeatRules?.count, 1)
    }

    // MARK: Avisar antes

    private func storeThatReminds() -> FocusDataStore {
        let store = makeStore()
        store.updateSettings { $0.notificationsEnabled = true; $0.remindersEnabled = true }
        return store
    }

    private func reminderOffers(_ store: FocusDataStore, _ now: Date) -> [HilanteInitiative] {
        store.deskProposals(now: now).filter { $0.kind == .eventReminder }
    }

    private func yoga(_ days: Int = 0, hour: Int = 19) -> FocusEvent {
        FocusEvent(title: "Clase de yoga", startTime: at(hour, 0, days), endTime: at(hour + 1, 0, days))
    }

    /// «¿Te aviso 30 minutos antes?» salía todos los días por lo mismo. Ahora se responde una vez y vale para todas.
    func testAnEarlierAlertIsAskedOnceForAll() throws {
        let store = storeThatReminds()
        _ = try started(.everyDay, yoga(), in: store, now: at(8))
        // A ese día la persona le eligió otro aviso.
        var own = try XCTUnwrap(store.events.first { calendar.isDate($0.startTime, inSameDayAs: at(12, 0, 3)) })
        own.reminderOffsets = [5]
        XCTAssertTrue(store.updateEvent(own))
        store.refreshHilanteInitiatives(now: at(9))
        let offer = try XCTUnwrap(store.pendingHilanteInitiative)
        XCTAssertEqual(offer.message, "«Clase de yoga» es hoy a las 19:00 y se repite. ¿Te aviso siempre 30 minutos antes?")

        XCTAssertTrue(store.acceptHilanteInitiative(offer.id, now: at(9, 1)))
        XCTAssertEqual(store.novaMessages.last?.content, "Listo. Te aviso a las 18:30, 30 minutos antes de «Clase de yoga», y lo mismo cada vez que se repita.")
        XCTAssertEqual(store.repeatRules?.map(\.model.reminderOffsets), [[30, 0]], "También las que todavía no están puestas")
        XCTAssertEqual(Set(store.events.filter { $0.id != own.id }.map(\.reminderOffsets)), [[30, 0]])
        XCTAssertGreaterThan(store.events.count, 30)
        XCTAssertEqual(store.events.first { $0.id == own.id }?.reminderOffsets, [5], "Lo que eligió a mano queda")
        XCTAssertTrue(reminderOffers(store, at(9, 0, 1)).isEmpty, "Mañana no lo pregunta otra vez")

        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.repeatRules?.map(\.model.reminderOffsets), [nil])
        XCTAssertEqual(Set(store.events.filter { $0.id != own.id }.map(\.reminderOffsets)), [nil])
        XCTAssertEqual(store.pendingHilanteInitiative?.id, offer.id, "Queda otra vez por decidir")
    }

    func testANoIsRememberedWhileItGoesOn() throws {
        let store = storeThatReminds()
        _ = try started(.everyDay, yoga(), in: store, now: at(8))
        store.refreshHilanteInitiatives(now: at(9))
        store.dismissHilanteInitiative(try XCTUnwrap(store.pendingHilanteInitiative).id, now: at(9, 1))
        for day in [1, 8, 20, 33] {
            store.refreshHilanteInitiatives(now: at(9, 0, day))
            XCTAssertTrue(reminderOffers(store, at(9, 1, day)).isEmpty, "A los \(day) días")
        }
    }

    /// Sin respuesta lo ofrece otra vez, y no antes de una semana.
    func testWithoutAnAnswerItIsOfferedOnceAWeek() throws {
        let store = storeThatReminds()
        _ = try started(.everyDay, yoga(), in: store, now: at(8))
        store.refreshHilanteInitiatives(now: at(9))
        XCTAssertEqual(store.pendingHilanteInitiative?.kind, .eventReminder)
        let again = (1...8).filter { day in
            let asked = store.novaMessages.count
            store.refreshHilanteInitiatives(now: at(9, 0, day))
            return store.novaMessages.count > asked && store.pendingHilanteInitiative?.kind == .eventReminder
        }
        XCTAssertEqual(again.count, 1, "\(again)")
        XCTAssertTrue(again.allSatisfy { $0 >= 7 }, "\(again)")
    }

    /// Puestas una por una, con el mismo nombre y a la misma hora: también son lo mismo.
    func testTheSameAlertGoesToTheOnesSetOneByOne() throws {
        let store = storeThatReminds()
        for day in 0..<5 { XCTAssertTrue(store.addEvent(yoga(day))) }
        let early = yoga(2, hour: 8)
        XCTAssertTrue(store.addEvent(early))
        let offer = try XCTUnwrap(reminderOffers(store, at(9)).first)
        XCTAssertEqual(offer.actionLabel, "Avisarme siempre")
        XCTAssertTrue(store.decide(offer, accepting: true, now: at(9)))
        XCTAssertEqual(store.events.filter { $0.id != early.id }.map(\.reminderOffsets), Array(repeating: [30, 0], count: 5))
        XCTAssertNil(store.events.first { $0.id == early.id }?.reminderOffsets, "A otra hora es otra cosa")
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.events.compactMap(\.reminderOffsets), [])
    }

    /// La pregunta estaba puesta y la clase cambió de hora: decirle que sí corría toda la serie.
    func testMovingItChangesTheQuestion() throws {
        let store = storeThatReminds()
        _ = try started(.everyDay, yoga(), in: store, now: at(8))
        store.refreshHilanteInitiatives(now: at(9))
        let old = try XCTUnwrap(store.pendingHilanteInitiative)
        var today = try XCTUnwrap(store.events.first { calendar.isDate($0.startTime, inSameDayAs: at(12)) })
        (today.startTime, today.endTime) = (at(17), at(18))
        XCTAssertTrue(store.updateEvent(today))
        XCTAssertFalse(store.acceptHilanteInitiative(old.id, now: at(9, 1)))
        XCTAssertEqual(store.events.compactMap(\.reminderOffsets), [])
        XCTAssertEqual(reminderOffers(store, at(9, 1)).map(\.message), ["«Clase de yoga» es hoy a las 17:00. ¿Te aviso 30 minutos antes?"])
    }

    /// Hoy la clase es a otra hora: el aviso de hoy no mueve las demás.
    func testADayMovedByHandGetsOnlyItsOwnAlert() throws {
        let store = storeThatReminds()
        _ = try started(.everyDay, yoga(), in: store, now: at(8))
        var today = try XCTUnwrap(store.events.first { calendar.isDate($0.startTime, inSameDayAs: at(12)) })
        (today.startTime, today.endTime) = (at(17), at(18))
        XCTAssertTrue(store.updateEvent(today))
        let offer = try XCTUnwrap(reminderOffers(store, at(9)).first)
        XCTAssertEqual(offer.message, "«Clase de yoga» es hoy a las 17:00. ¿Te aviso 30 minutos antes?")
        XCTAssertTrue(store.decide(offer, accepting: true, now: at(9)))
        XCTAssertEqual(store.events.first { $0.id == today.id }?.reminderOffsets, [30, 0])
        XCTAssertEqual(Set(store.events.filter { $0.id != today.id }.map { calendar.component(.hour, from: $0.startTime) }), [19])
        XCTAssertEqual(store.events.filter { $0.id != today.id }.compactMap(\.reminderOffsets), [])
    }

    func testStoppingKeepsWhatWasDoneAndCanBeUndone() throws {
        let store = makeStore()
        _ = try started(.everyDay, pill(0, hour: 0), in: store)
        var first = store.events[0]
        first.status = .done
        XCTAssertTrue(store.updateEvent(first))
        XCTAssertTrue(store.stopSeriesWithUndo(from: store.events[3]))
        XCTAssertEqual(store.events.map { calendar.dateComponents([.day], from: at(0), to: $0.startTime).day }, [0, 1, 2], "Desde ese día no hay más")
        XCTAssertEqual(store.repeatRules?.first?.until, calendar.startOfDay(for: at(0, 0, 2)))
        store.fillSeries(now: at(9, 0, 1))
        XCTAssertEqual(store.events.count, 3, "No vuelve sola")
        store.fillSeries(now: at(9, 0, 5))
        XCTAssertEqual(store.repeatRules, [], "Terminada, la regla se olvida")

        FocusLocalStore.useTestingDirectory(directory.appendingPathComponent("otra"))
        let other = makeStore()
        _ = try started(.everyDay, pill(), in: other)
        let before = other.events
        XCTAssertTrue(other.stopSeriesWithUndo(from: before[0]))
        XCTAssertTrue(other.events.isEmpty)
        XCTAssertEqual(other.repeatRules, [])
        XCTAssertTrue(other.undoChange(try XCTUnwrap(other.pendingChange)))
        XCTAssertEqual(other.events, before)
        XCTAssertEqual(other.repeatRules?.count, 1)
    }

    func testChangingTheHourChangesTheOnesThatFollow() throws {
        let store = makeStore()
        _ = try started(.everyDay, pill(), in: store)
        // Una se movió a mano, otra se borró y otra ya se hizo.
        var moved = store.events[2]
        moved.startTime = at(11, 0, 3)
        XCTAssertTrue(store.updateEvent(moved))
        XCTAssertTrue(store.deleteEvent(store.events[4].id))
        var next = try XCTUnwrap(store.events.first)
        next.startTime = at(9, 0, 1)
        XCTAssertTrue(store.updateSeriesWithUndo(next))
        XCTAssertEqual(store.events.count, 35, "La borrada no vuelve")
        XCTAssertNil(store.events.first { calendar.isDate($0.startTime, inSameDayAs: at(8, 0, 5)) })
        XCTAssertEqual(store.events.first { $0.id == moved.id }?.startTime, moved.startTime, "La que se movió a mano queda como está")
        XCTAssertEqual(hours(store).filter { $0 == 9 }.count, 34)
        XCTAssertEqual(store.repeatRules?.count, 1)
        // Las que se pongan después salen con la hora nueva.
        store.fillSeries(now: at(12, 0, 30))
        XCTAssertEqual(store.events.last.map { calendar.component(.hour, from: $0.startTime) }, 9)

        FocusLocalStore.useTestingDirectory(directory.appendingPathComponent("otra"))
        let again = makeStore()
        _ = try started(.everyDay, pill(), in: again)
        let saved = again.events
        var other = saved[5]
        other.startTime = at(20, 0, 6)
        XCTAssertTrue(again.updateSeriesWithUndo(other))
        XCTAssertEqual(again.repeatRules?.count, 2, "Las cinco de antes siguen a las 8 y terminan ahí")
        XCTAssertEqual(hours(again), Array(repeating: 8, count: 5) + Array(repeating: 20, count: again.events.count - 5))
        XCTAssertTrue(again.undoChange(try XCTUnwrap(again.pendingChange)))
        XCTAssertEqual(again.events, saved)
        XCTAssertEqual(again.repeatRules?.count, 1)
    }

    func testMovingItToAnotherDayMovesTheOnesThatFollow() throws {
        let store = makeStore(), weekday = calendar.component(.weekday, from: at(18, 0, 2))
        _ = try started(.weekdays([weekday], weeks: 1), FocusEvent(title: "Inglés", startTime: at(18, 0, 2)), in: store)
        let count = store.events.count
        var next = store.events[0]
        next.startTime = at(18, 0, 3)
        XCTAssertTrue(store.updateSeriesWithUndo(next))
        XCTAssertEqual(Set(store.events.map { calendar.component(.weekday, from: $0.startTime) }), [weekday % 7 + 1])
        XCTAssertEqual(store.events.count, count)
        XCTAssertEqual(store.repeatRules?.first?.every, .weekdays([weekday % 7 + 1], weeks: 1))
    }

    /// «Los martes a las 8», de algo de lunes a viernes a las 9.
    func testOnlySomeOfItsDays() throws {
        let store = makeStore()
        _ = try started(.workdays, FocusEvent(title: "Clases", startTime: at(9, 0, 1), endTime: at(10, 0, 1)), in: store)
        let days = store.events.map { calendar.startOfDay(for: $0.startTime) }
        func weekday(_ event: FocusEvent) -> Int { calendar.component(.weekday, from: event.startTime) }
        var tuesday = try XCTUnwrap(store.events.first { weekday($0) == 3 })
        let length = tuesday.endTime?.timeIntervalSince(tuesday.startTime)
        tuesday.startTime = tuesday.startTime.addingTimeInterval(-3_600)
        tuesday.endTime = tuesday.endTime?.addingTimeInterval(-3_600)
        let change = try XCTUnwrap(store.updateSeries(tuesday, on: [3]))
        let after = store.events.map { calendar.startOfDay(for: $0.startTime) }
        XCTAssertEqual(Set(after).count, after.count, "Nunca dos el mismo día")
        XCTAssertTrue(Set(after).isSuperset(of: days), "Las mismas fechas de antes")
        XCTAssertTrue(store.events.allSatisfy { calendar.component(.hour, from: $0.startTime) == (weekday($0) == 3 ? 8 : 9) })
        XCTAssertTrue(store.events.allSatisfy { $0.endTime?.timeIntervalSince($0.startTime) == length })
        XCTAssertEqual(Set((store.repeatRules ?? []).map(\.label)), ["los lunes, miércoles, jueves y viernes", "todos los martes"])
        XCTAssertFalse(change.before.isEmpty)
        // «Los martes ya no».
        let tuesdays = try XCTUnwrap(store.events.first { weekday($0) == 3 })
        XCTAssertNotNil(store.stopSeries(from: tuesdays, on: [3]))
        XCTAssertFalse(store.events.contains { weekday($0) == 3 })
        XCTAssertEqual(store.repeatRules?.filter { !$0.isOver(now: Date()) }.map(\.label), ["los lunes, miércoles, jueves y viernes"])
        // Y de esa, los viernes tampoco.
        XCTAssertNotNil(store.stopSeries(from: try XCTUnwrap(store.events.first), on: [6]))
        XCTAssertFalse(store.events.contains { weekday($0) == 6 })
        XCTAssertEqual(store.repeatRules?.last?.label, "los lunes, miércoles y jueves")
    }

    func testAskingAgainAddsDaysInsteadOfAnotherSeries() throws {
        let store = makeStore(), day = calendar.component(.weekday, from: at(18, 0, 1)), next = day % 7 + 1
        let english = FocusEvent(title: "Inglés", startTime: at(18, 0, 1))
        _ = try started(.weekdays([day], weeks: 1), english, in: store)
        guard case .already = store.startSeries(.weekdays([day], weeks: 1), like: english) else { return XCTFail("Ya se repetía así") }
        _ = try started(.weekdays([next], weeks: 1), FocusEvent(title: "Inglés", startTime: at(18, 0, 2)), in: store)
        XCTAssertEqual(store.repeatRules?.count, 1)
        XCTAssertEqual(store.repeatRules?.first?.every, .weekdays([day, next].sorted(), weeks: 1))
        XCTAssertEqual(Set(store.events.map { calendar.component(.weekday, from: $0.startTime) }), [day, next])
        XCTAssertEqual(Set(store.events.map(\.startTime)).count, store.events.count)
    }

    func testWithALastDayItEndsThere() throws {
        let store = makeStore()
        let rule = try started(.everyDay, pill(), in: store, until: at(0, 0, 5))
        XCTAssertEqual(store.events.count, 5)
        XCTAssertEqual(rule.fullLabel, "todos los días, hasta \(RepeatRule.dayName(at(0, 0, 5)))")
        store.fillSeries(now: at(9, 0, 3))
        XCTAssertEqual(store.events.count, 5)
        // «Que siga siempre».
        XCTAssertNotNil(store.updateSeries(store.events[0], until: .some(nil)))
        XCTAssertEqual(store.events.count, 36)
        XCTAssertNil(store.repeatRules?.first?.until)
    }

    /// Algo que estaba una sola vez: «que sea todos los días».
    func testSomethingThatWasOnceStartsRepeating() throws {
        let store = makeStore(), once = pill()
        XCTAssertTrue(store.addEvent(once))
        let change = try XCTUnwrap(store.repeatEvent(once, .everyDay))
        XCTAssertEqual(store.events.count, 36)
        XCTAssertEqual(store.events.first?.id, once.id, "La primera es la que ya estaba")
        store.keepUndo("Se repite", series: change)
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertEqual(store.events, [once])
        XCTAssertEqual(store.repeatRules ?? [], [])
    }

    /// Se borró entera desde la web: aquí no vuelve.
    func testWhatWasDeletedElsewhereDoesNotComeBack() throws {
        let store = makeStore()
        _ = try started(.everyDay, pill(), in: store)
        store.events = []
        store.fillSeries(now: at(9, 0, 20))
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual(store.repeatRules, [])
    }

    // MARK: Por el chat

    private func answer(_ actions: [BackendAction], mode: NovaService.Mode = .chatWithAction, proposed: [BackendAction] = []) -> NovaService.Result {
        NovaService.Result(reply: "Listo.", actions: actions, smartActionsBlocked: false, smartActionsMessage: nil, confidence: 0.95,
                           shouldAskUser: false, mode: mode, proposedActions: proposed, requestId: UUID().uuidString)
    }

    private func water(_ day: Int = 1) -> BackendEventCreate {
        BackendEventCreate(title: "Regar las plantas", timeString: "8:00 AM", endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: at(8, 0, day)),
                           section: nil, icon: "alarm", reminderOffsets: [0], reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
    }

    private func updates(time: String? = nil, title: String? = nil) -> BackendEventUpdates {
        BackendEventUpdates(title: title, timeString: time, endTimeString: nil, dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil)
    }

    func testTheAssistantStartsChangesAndStopsIt() throws {
        let store = makeStore()
        func said() -> String { store.novaMessages.last?.content ?? "" }
        store.receiveNovaResult(answer([.addRecurringEvent(water(), BackendRecurrence(pattern: "daily", weekday: nil, count: nil, startDate: nil))]),
                                userText: "recuérdame regar las plantas todos los días a las 8")
        XCTAssertEqual(store.events.count, 36)
        XCTAssertTrue(said().contains("todos los días"), said())
        XCTAssertTrue(said().contains("hasta que me digas que pare"), said())

        // «El riego mejor a las 9».
        store.receiveNovaResult(answer([.editSeries(id: store.events[0].id.uuidString, updates: updates(time: "9:00 AM"), change: .init())]), userText: "el riego mejor a las 9")
        XCTAssertEqual(Set(hours(store)), [9])
        XCTAssertEqual(store.events.count, 36)
        XCTAssertTrue(said().contains("09:00"), said())
        XCTAssertTrue(store.canUndo)

        // «Hasta tal día», y después «que siga siempre».
        store.receiveNovaResult(answer([.editSeries(id: store.events[0].id.uuidString, updates: updates(), change: .init(until: NovaTimeFormatter.formatISODate(from: at(8, 0, 4))))]),
                                userText: "solo hasta ese día")
        XCTAssertEqual(store.events.count, 4)
        store.receiveNovaResult(answer([.editSeries(id: store.events[0].id.uuidString, updates: updates(), change: .init(forever: true))]), userText: "mejor que siga siempre")
        XCTAssertEqual(store.events.count, 36)

        // «Los domingos no».
        store.receiveNovaResult(answer([.deleteSeries(id: store.events[0].id.uuidString, weekdays: [0])]), userText: "los domingos no")
        store.confirmNovaProposal()
        XCTAssertFalse(store.events.contains { calendar.component(.weekday, from: $0.startTime) == 1 })
        XCTAssertTrue(said().contains("queda los lunes, martes, miércoles, jueves, viernes y sábados"), said())

        // «Ya no me recuerdes regar».
        store.receiveNovaResult(answer([.deleteSeries(id: store.events[0].id.uuidString)]), userText: "ya no me recuerdes regar")
        XCTAssertFalse(store.events.isEmpty, "Borrar pide confirmar")
        store.confirmNovaProposal()
        XCTAssertTrue(store.events.isEmpty)
        XCTAssertEqual((store.repeatRules ?? []).filter { !$0.isOver(now: Date()) }, [])
        XCTAssertTrue(said().contains("ya no se repite"), said())
        XCTAssertTrue(store.undoChange(try XCTUnwrap(store.pendingChange)))
        XCTAssertGreaterThan(store.events.count, 25, "Deshacer las trae de vuelta")
        XCTAssertEqual(store.repeatRules?.count, 1)
    }

    /// «Ya no me la recuerdes»: decía «queda los martes, hasta el lunes», aunque hasta ese día ya no viniera ninguna.
    func testStoppingSaysItIsOver() throws {
        // Una vez por semana, y falta para la próxima. Y todos los días, con la de hoy ya pasada.
        let weekday = calendar.component(.weekday, from: at(9, 0, 3))
        for (every, model) in [(RepeatRule.Every.weekdays([weekday], weeks: 1), yoga(3, hour: 9)), (.everyDay, yoga(hour: 0))] {
            let store = makeStore()
            let rule = try started(every, model, in: store, now: at(0).addingTimeInterval(-60))
            let next = try XCTUnwrap(store.events.first { $0.startTime > Date() })
            store.receiveNovaResult(answer([.deleteSeries(id: next.id.uuidString)]), userText: "ya no me recuerdes la clase")
            store.confirmNovaProposal()
            let said = store.novaMessages.last?.content ?? ""
            XCTAssertTrue(said.contains("«Clase de yoga» ya no se repite"), "\(rule.label): \(said)")
            XCTAssertFalse(store.events.contains { $0.startTime > Date() })
        }
    }

    /// «Devuélvelas», aunque ya se haya ido el «Deshacer»: vuelve la misma, con lo que se había cambiado a mano en una de sus fechas.
    func testAWholeSeriesComesBackAsItWas() throws {
        let store = makeStore(), pill = yoga(1, hour: 9)
        _ = try started(.everyDay, pill, in: store, now: at(0).addingTimeInterval(-60))
        // La próxima, movida solo ese día: el recibo dice la hora de siempre.
        var special = store.events[0]
        special.notes = "Llevar la manta"; special.startTime = at(11, 30, 1); special.endTime = nil
        XCTAssertTrue(store.updateEvent(special))
        let was = store.events, rules = store.repeatRules
        func say(_ action: BackendAction, _ text: String) { store.receiveNovaResult(answer([action]), userText: text); if store.novaPendingProposal != nil { store.confirmNovaProposal() } }
        func again(_ every: String = "daily", _ time: String = "9:00 AM", weekday: Int? = nil) -> BackendAction {
            .addRecurringEvent(BackendEventCreate(title: "Clase de yoga", timeString: time, endTimeString: nil, dateString: NovaTimeFormatter.formatISODate(from: was[0].startTime), section: nil, icon: nil,
                                                  reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil),
                               BackendRecurrence(pattern: every, weekday: weekday, count: nil, startDate: NovaTimeFormatter.formatISODate(from: was[0].startTime)))
        }
        say(.deleteSeries(id: was[0].id.uuidString), "ya no me recuerdes la clase")
        XCTAssertTrue(store.events.isEmpty)
        let said = store.novaMessages.last?.content ?? ""
        XCTAssertTrue(said.contains("ya no se repite: borré las que venían (todos los días "), said)
        XCTAssertTrue(said.contains("09:00"), said)
        XCTAssertTrue(said.contains(", desde \(DateFormatters.dayWords(was[0].startTime)))"), said)
        // Otra cosa entre medio, que no se pierde.
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Cena", startTime: at(21, 0, 2), section: .personal)))
        say(again(), "no, devuélvelas")
        XCTAssertEqual(store.events.filter { $0.title != "Cena" }, was)
        XCTAssertEqual(store.events.count, was.count + 1)
        XCTAssertEqual(store.repeatRules, rules)
        // Otra hora ya no es la misma: empieza una nueva, sin lo de la anterior.
        say(.deleteSeries(id: was[0].id.uuidString), "bórrala de nuevo")
        say(again("daily", "8:00 PM"), "agéndala a las 8 de la noche")
        XCTAssertEqual(Set(store.events.filter { $0.title != "Cena" }.map { calendar.component(.hour, from: $0.startTime) }), [20])
        XCTAssertFalse(store.events.contains { $0.notes == "Llevar la manta" })
    }

    func testTheAssistantMakesSomethingRepeat() {
        let store = makeStore(), once = pill()
        XCTAssertTrue(store.addEvent(once))
        let daily = BackendRecurrence(pattern: "daily", weekday: nil, count: nil, startDate: nil)
        store.receiveNovaResult(answer([.editSeries(id: once.id.uuidString, updates: updates(), change: .init(recurrence: daily))]), userText: "la pastilla que sea todos los días")
        XCTAssertEqual(store.events.count, 36)
        XCTAssertEqual(store.events.first?.id, once.id)
        XCTAssertTrue(store.novaMessages.last?.content.contains("«Pastilla» queda todos los días a las 08:00, hasta que me digas que pare.") == true, store.novaMessages.last?.content ?? "")
    }

    /// Antes de aceptar se lee cada cuánto y hasta cuándo.
    func testAProposalSaysHowOftenAndUntilWhen() throws {
        let store = makeStore()
        let daily = BackendAction.addRecurringEvent(water(), BackendRecurrence(pattern: "daily", weekday: nil, count: nil, startDate: nil))
        let line = try XCTUnwrap(store.proposalLines(for: [daily]).first)
        XCTAssertEqual(line.detail, "Todos los días")
        store.receiveNovaResult(answer([daily]), userText: "regar todos los días a las 8")
        let id = store.events[0].id.uuidString
        let all = try XCTUnwrap(store.proposalLines(for: [.deleteSeries(id: id)]).first), some = try XCTUnwrap(store.proposalLines(for: [.deleteSeries(id: id, weekdays: [2])]).first)
        XCTAssertEqual(all.detail, "No se repite más")
        XCTAssertEqual(some.detail, "Se quitan las de los martes")
        let later = try XCTUnwrap(store.proposalLines(for: [.editSeries(id: id, updates: updates(time: "9:30 AM"), change: .init())]).first)
        XCTAssertEqual(later.detail, "Todos los días · Antes: \(NotificationCopy.atClock(store.events[0].startTime))")
    }

    // MARK: Avisos y alarmas

    private func plan(_ store: FocusDataStore) -> LocalNotificationService.QueuePlan {
        var plan = LocalNotificationService.QueuePlan(events: store.events)
        plan.repeats = store.repeatRules ?? []
        return plan
    }

    private func share(_ store: FocusDataStore, now: Date) -> LocalNotificationService.Share {
        LocalNotificationService.share(plan(store), events: store.events, tasks: [], bookings: [:], available: 64, now: now)
    }

    /// El iPhone la repite solo: sigue avisando aunque nadie abra Focus en un año.
    func testTheIPhoneRepeatsTheAlertByItself() throws {
        let store = makeStore(), now = at(12)
        _ = try started(.everyDay, pill(), in: store, now: now)
        let shared = share(store, now: now)
        XCTAssertEqual(shared.repeating.count, 1)
        XCTAssertTrue(shared.alerts.isEmpty, "Ninguna de a una")
        let request = FocusAlerts.repeatingRequest(try XCTUnwrap(shared.repeating.first), owner: "yo", style: .focus, name: nil)
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertTrue(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.hour, 8)
        XCTAssertNil(trigger.dateComponents.day)
        let usual = FocusAlerts.eventRequest(for: store.events[0], at: store.events[0].startTime, owner: "yo", style: .focus, name: nil)
        XCTAssertEqual([request.content.title, request.content.body], [usual.content.title, usual.content.body], "Se lee igual que siempre")
        // Al tocarlo o marcarlo se sabe de qué día es, también si lleva semanas puesto.
        for day in [1, 9, 30] {
            let info = SeriesDay.current(request.content.userInfo, deliveredAt: at(8, 0, day))
            XCTAssertEqual(AlertPayload(userInfo: info)?.id, store.events.first { calendar.isDate($0.startTime, inSameDayAs: at(8, 0, day)) }?.id, "Día \(day)")
            XCTAssertEqual(AlertPayload(userInfo: info)?.moment, at(8, 0, day))
        }
        // Con un día borrado no puede saltárselo: van de a uno hasta que pase.
        XCTAssertTrue(store.deleteEvent(store.events[2].id))
        let alone = share(store, now: now)
        XCTAssertTrue(alone.repeating.isEmpty)
        XCTAssertEqual(alone.alerts.count, 35)
        XCTAssertEqual(share(store, now: at(12, 0, 3)).repeating.count, 1, "Pasado ese día, otra vez solo")
    }

    func testEachWeekdayIsItsOwnAlertAndTheRestKeepTheirPlace() throws {
        let store = makeStore(), now = at(12)
        var class_ = FocusEvent(title: "Clases", startTime: at(0, 10, 1), endTime: at(1, 0, 1), reminderOffsets: [20])
        class_.section = .estudio
        let rule = try started(.weekdays([2, 4], weeks: 1), class_, in: store, now: now)
        XCTAssertEqual(rule.beats(lead: 20)?.map(\.weekday), [1, 3], "20 minutos antes de las 0:10 es el día anterior")
        XCTAssertEqual(rule.beats(lead: 20)?.first?.hour, 23)
        XCTAssertEqual(share(store, now: now).repeating.count, 2)
        XCTAssertNil(self.rule(.days(2), "2026-12-25 08:00").beats(lead: 0), "El iPhone no sabe repetir «día por medio»")
        XCTAssertNil(self.rule(.weekdays([2], weeks: 2), "2026-12-28 08:00").beats(lead: 0))
        XCTAssertNil(self.rule(.month(day: 31, every: 1), "2026-12-31 08:00").beats(lead: 0))
        XCTAssertEqual(self.rule(.month(day: 15, every: 1), "2026-12-15 08:00").beats(lead: 0, calendar: santiago)?.first?.day, 15)
        // Lo demás sigue teniendo su lugar.
        store.addEvent(FocusEvent(title: "Dentista", startTime: at(15, 0, 1)))
        XCTAssertFalse(share(store, now: now).alerts.isEmpty)
    }

    /// «Despiértame todos los días a las 7»: una sola alarma, no una por día.
    func testAnAlarmThatRepeatsIsOnlyOne() throws {
        let store = makeStore(), now = at(12)
        _ = try started(.everyDay, pill(hour: 7, alarm: true), in: store, now: now)
        let alarms = AlarmService.planned(store.events, repeats: store.repeatRules ?? [], now: now)
        XCTAssertEqual(alarms.count, 1)
        XCTAssertEqual(alarms.first?.weekdays, Array(1...7))
        XCTAssertEqual(alarms.first?.date, at(7, 0, 1))
        XCTAssertEqual(alarms.first?.eventID, SeriesDay.id(of: try XCTUnwrap(store.repeatRules?.first).id, on: at(7, 0, 1)))
        XCTAssertTrue(store.deleteEvent(store.events[1].id))
        XCTAssertGreaterThan(AlarmService.planned(store.events, repeats: store.repeatRules ?? [], now: now).count, 1, "Con un día borrado van por separado")
        XCTAssertFalse(AlarmService.planned(store.events, repeats: store.repeatRules ?? [], now: now).contains { $0.date == at(7, 0, 2) }, "Ese día no suena")
    }
}
