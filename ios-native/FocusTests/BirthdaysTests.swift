import Contacts
import XCTest
@testable import Focus

/// Los cumpleaños que la persona anota: cuándo es el próximo, qué avisa Focus y qué le llega al asistente.
@MainActor
final class BirthdaysTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        return value
    }

    /// Marzo de 2026: el 10 es martes.
    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, month: Int = 3, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func person(_ day: Int, _ month: Int = 3, year: Int? = nil, relation: String? = nil, likes: String? = nil) -> Birthday {
        person("Ana", day, month, year: year, relation: relation, likes: likes)
    }

    private func person(_ name: String, _ day: Int, _ month: Int = 3, year: Int? = nil, relation: String? = nil, likes: String? = nil, settled: Date? = nil) -> Birthday {
        Birthday(name: name, month: month, day: day, year: year, relation: relation, likes: likes, settled: settled)
    }

    private func next(_ person: Birthday, at now: Date) -> Birthdays.Next { Birthdays.next(person, now: now, calendar: calendar)! }

    func testTheNextBirthdayAndTheAge() {
        let now = date(10, 15)
        XCTAssertEqual(next(person(10, year: 1998), at: now).days, 0, "Hoy cuenta hasta que termine el día")
        XCTAssertEqual(next(person(10, year: 1998), at: now).turning, 28)
        XCTAssertEqual(next(person(14, year: 1998), at: now).days, 4)
        let past = next(person(9, year: 1998), at: now)
        XCTAssertEqual(past.date, date(9, year: 2027))
        XCTAssertEqual(past.turning, 29)
        XCTAssertNil(next(person(14), at: now).turning)
        XCTAssertEqual(next(person(29, 2), at: now).date, date(28, month: 2, year: 2027), "En un año sin 29 se celebra el 28")
        XCTAssertEqual(next(person(29, 2), at: date(1, year: 2027)).date, date(29, month: 2, year: 2028))
        XCTAssertNil(Birthdays.next(person(31, 2), now: now, calendar: calendar))
        XCTAssertEqual(Birthdays.upcoming([person("Eva", 9), person("Leo", 12), person("Ana", 12)], now: now, calendar: calendar).map(\.person.name), ["Ana", "Leo", "Eva"])
    }

    func testHowItIsSaid() {
        let now = date(10, 9)
        func said(_ day: Int, _ month: Int = 3) -> String { Birthdays.when(next(person(day, month), at: now), calendar: calendar) }
        XCTAssertEqual([said(10), said(11), said(14), said(17), said(5, 5)], ["hoy", "mañana", "el sábado", "el martes 17", "el 5 de mayo"])
        let ana = next(person(14, year: 1997, relation: "hermana", likes: "el café"), at: now)
        XCTAssertEqual(Birthdays.headline(ana, calendar: calendar), "El sábado cumple años Ana")
        XCTAssertEqual(Birthdays.detail(ana), "Cumple 29 · Tu hermana · Le gusta: el café")
        XCTAssertEqual(Birthdays.question(ana, calendar: calendar), "Dame tres ideas de regalo para Ana, mi hermana. Cumple 29 el sábado. Le gusta: el café.")
        let mom = next(person("Mamá", 10, relation: "mamá"), at: now)
        XCTAssertEqual(Birthdays.headline(mom, calendar: calendar), "Hoy cumple años tu mamá")
        XCTAssertNil(Birthdays.detail(mom))
        XCTAssertEqual(Birthdays.question(mom, calendar: calendar), "Ayúdame a escribirle un saludo de cumpleaños a mi mamá. Está de cumpleaños hoy.")
    }

    func testTheAlertsComeWithTimeForTheGiftAndOnTheDay() {
        let now = date(1, 12)
        var book = BirthdayBook(people: [person(20, year: 1997, likes: "el café"), person("Leo", 3)])
        func alerts(at moment: Date? = nil) -> [BirthdayAlert] { Birthdays.alerts(book, now: moment ?? now, calendar: calendar) }
        XCTAssertEqual(alerts().map(\.fireDate), [date(3, 9), date(13, 10, 30), date(20, 9)], "El de Leo ya está encima: solo queda el del día")
        XCTAssertEqual(alerts()[1].title, "El viernes 20 cumple años Ana")
        XCTAssertEqual(alerts()[1].body, "Falta una semana. Le gusta: el café. ¿Vemos qué regalarle?")
        XCTAssertEqual(alerts()[2].title, "Hoy cumple años Ana")
        XCTAssertTrue(Birthdays.greetings.contains { alerts()[2].body == "Cumple 29. " + $0 }, alerts()[2].body)
        XCTAssertEqual(alerts()[2].body, alerts()[2].body, "El mismo cada vez que se arma la cola")
        XCTAssertEqual(Set(alerts().map(\.id)).count, 3)
        XCTAssertTrue(alerts().allSatisfy { FocusAlerts.isOurs($0.id) })
        XCTAssertEqual(Birthdays.alerts(book, now: now, opening: 11 * 60, calendar: calendar).map(\.fireDate), [date(3, 11), date(13, 11), date(20, 11)], "A quien se levanta tarde no se le despierta")

        // Con el regalo listo, falta el saludo.
        book.people[0].settled = date(12)
        XCTAssertEqual(alerts().map(\.fireDate), [date(3, 9), date(20, 9)])
        book.people[0].settled = nil
        book.lead = 0
        XCTAssertEqual(alerts().map(\.fireDate), [date(3, 9), date(20, 9)])
        book.lead = 3
        XCTAssertEqual(alerts().first { $0.fireDate == date(17, 10, 30) }?.title, "El viernes cumple años Ana")
        XCTAssertEqual(alerts(at: date(20, 10)).first?.fireDate, date(28, 10, 30, month: 2, year: 2027), "Pasado el día, el del año siguiente")
        book.lead = -1
        XCTAssertEqual(alerts(), [])
    }

    func testEachOneWaitsUntilItIsSettled() {
        var book = BirthdayBook(people: [person(17), person("Leo", 18), person("Eva", 10)])
        func due(_ now: Date) -> [String] { Birthdays.due(book, now: now, calendar: calendar).map(\.person.name) }
        XCTAssertEqual(due(date(10, 12)), ["Eva", "Ana"])
        book.people[0].settled = date(11, 12)
        XCTAssertEqual(due(date(12)), ["Leo"])
        XCTAssertEqual(due(date(17, 8)), ["Ana", "Leo"], "Ese día vuelve, para el saludo")
        book.people[0].settled = date(17, 8, 30)
        XCTAssertEqual(due(date(17, 9)), ["Leo"])
        XCTAssertEqual(Birthdays.due(book, now: date(12, year: 2027), calendar: calendar).map(\.person.name), ["Ana", "Leo"], "Lo de este año no cuenta para el otro")
        book.lead = -1
        XCTAssertEqual(due(date(18, 9)), ["Leo"], "Sin avisos, ese día igual se ve")
    }

    func testTheAssistantOnlyHearsAboutWhoMatters() {
        let now = date(1), book = BirthdayBook(people: [person(20, year: 1997, relation: "hermana", likes: "el café"), person("Mamá", 5, 5, relation: "mamá"), person("Diego Soto", 3, 4, likes: "ayudarlo con su diabetes")])
        func context(_ text: String) -> [String] { Birthdays.context(for: text, in: book, now: now, calendar: calendar) }
        XCTAssertEqual(context("¿qué le regalo a mi hermana?"), ["cumple_ana: Ana, tu hermana, cumple años el 20 de marzo (cumple 29). Le gusta: el café."])
        XCTAssertEqual(context("¿cuándo cumple mi mamá?"), ["cumple_mama: Tu mamá cumple años el 5 de mayo."])
        XCTAssertEqual(context("agenda reunión con diego mañana"), ["cumple_diego_soto: Diego Soto cumple años el 3 de abril."], "Lo delicado que anotó no sale del iPhone")
        XCTAssertEqual(context("¿quién cumple años pronto?").count, 3)
        XCTAssertEqual(context("agenda reunión mañana a las 5"), [])
        XCTAssertEqual(context("semana de anatomía"), [], "Por palabra completa")
        XCTAssertEqual(Birthdays.forNotes(book, now: date(10), calendar: calendar).count, 1)
        XCTAssertEqual(Birthdays.forNotes(book, now: date(13), calendar: calendar), [], "Ese día ya lo avisa la app")
        XCTAssertEqual(Birthdays.people(for: "cumple_ana", in: book).map(\.name), ["Ana"])
    }

    func testReadingWhatTheAssistantUnderstood() {
        func read(_ text: String) -> [String?]? {
            Birthdays.read(text).map { [$0.name, "\($0.day)/\($0.month)", $0.year.map(String.init), $0.relation] }
        }
        XCTAssertEqual(read("Ana cumple años el 12 de enero"), ["Ana", "12/1", nil, nil])
        XCTAssertEqual(read("Ana María, tu hermana, cumple años el 1 de setiembre de 1998."), ["Ana María", "1/9", "1998", "hermana"])
        XCTAssertEqual(read("Tu mamá cumple años el 5 de marzo de 1960"), ["Mamá", "5/3", "1960", "mamá"])
        XCTAssertEqual(read("Tu abuela cumple años el 5 de marzo"), ["Abuela", "5/3", nil, "abuela"])
        for text in ["Ana es tu hermana", "Ana cumple años el 31 de febrero", "Ana cumple años pronto", "Prefieres entrenar el 5 de marzo"] { XCTAssertNil(read(text), text) }
    }

    func testTheSamePersonIsNotKeptTwice() {
        var book = BirthdayBook()
        Birthdays.add(person(12, year: 1998, relation: "hermana", likes: "el café"), to: &book)
        Birthdays.add(person("ana", 13), to: &book)
        XCTAssertEqual(book.people.count, 1)
        XCTAssertEqual([book.people[0].day, book.people[0].year], [13, 1998], "Se corrige el día y lo demás se conserva")
        XCTAssertEqual(book.people[0].likes, "el café")
        Birthdays.add(person("Ana Soto", 13), to: &book)
        XCTAssertEqual(book.people.count, 1, "El mismo día y el mismo nombre: es ella")
        Birthdays.add(person("Ana", 2, 7, relation: "amiga"), to: &book)
        XCTAssertEqual(book.people.count, 2, "Otra Ana")
        Birthdays.add(person("Juan Soto", 4), to: &book)
        Birthdays.add(person("Juan Rojas", 4), to: &book)
        XCTAssertEqual(book.people.count, 4, "Dos amigos del mismo día")
        var edited = book.people[0]
        edited.year = nil
        edited.likes = nil
        Birthdays.add(edited, to: &book)
        XCTAssertNil(book.people[0].year, "Lo que ella borra a mano queda borrado")
        XCTAssertNil(book.people[0].likes)
        for index in 0..<Birthdays.limit { Birthdays.add(person("Persona \(index)", 1), to: &book) }
        XCTAssertEqual(book.people.count, Birthdays.limit)
        XCTAssertNil(Birthdays.add(person("Una más", 1), to: &book))
    }

    func testFromAContact() {
        func contact(_ given: String, _ family: String = "", _ birthday: DateComponents?) -> Birthday? {
            let contact = CNMutableContact()
            contact.givenName = given
            contact.familyName = family
            contact.birthday = birthday
            return Birthdays.from(contact)
        }
        let ana = contact("Ana", "Soto", DateComponents(year: 1998, month: 1, day: 12))
        XCTAssertEqual([ana?.name, ana?.relation], ["Ana Soto", nil])
        XCTAssertEqual([ana?.day, ana?.month, ana?.year], [12, 1, 1998])
        XCTAssertNil(contact("Leo", "", DateComponents(year: 1604, month: 1, day: 12))?.year, "Sin año, iOS lo trae como 1604")
        XCTAssertEqual(contact("Mamá", "", DateComponents(month: 5, day: 5))?.who, "tu mamá")
        XCTAssertNil(contact("Ana", "", nil))
        XCTAssertNil(contact("", "", DateComponents(month: 5, day: 5)))
    }

    /// Casi ningún contacto tiene su cumpleaños guardado: igual se puede elegir, y se pregunta la fecha.
    func testAContactWithoutItsDateIsStillSomeone() {
        let contact = CNMutableContact()
        contact.givenName = "Ana"; contact.familyName = "Soto"
        XCTAssertNil(Birthdays.from(contact))
        let ana = Birthdays.undated(contact)
        XCTAssertEqual([ana?.name], ["Ana Soto"]); XCTAssertEqual([ana?.month, ana?.day], [0, 0])
        contact.givenName = "Mamá"; contact.familyName = ""
        XCTAssertEqual(Birthdays.undated(contact)?.relation, "mamá")
        XCTAssertNil(Birthdays.undated(CNMutableContact()), "Una empresa o un número sin nombre")
    }

    /// Al buscar en todos los contactos se ofrecen los que faltan: ni los que ya están ni el que está dos veces.
    func testOnlyTheOnesThatAreMissingAreOffered() {
        let book = BirthdayBook(people: [person("Ana Soto", 12, 1), person("Mamá", 5, relation: "mamá")])
        let found = [person("Ana Soto", 12, 1), person("Ana", 12, 1), person("Mamá", 6, relation: "mamá"), person("Leo", 20, 6), person("Leo", 20, 6), person("Diego", 1, 9)]
        XCTAssertEqual(Birthdays.fresh(found, for: book).map(\.name), ["Leo", "Diego"], "Lo que ella anotó manda sobre el contacto")
    }

    func testTheyHaveTheirPlaceAmongTheAlerts() {
        let now = date(1, 12)
        let people = (1...9).map { person("Persona \($0)", 10 + $0) }
        let events = (1...70).map { FocusEvent(title: "Clase \($0)", startTime: date(2, 9).addingTimeInterval(Double($0) * 7_200), endTime: date(2, 10).addingTimeInterval(Double($0) * 7_200)) }
        let plan = LocalNotificationService.QueuePlan(events: events, birthdays: Birthdays.alerts(BirthdayBook(people: people), now: now, calendar: calendar))
        let share = LocalNotificationService.share(plan, events: events, tasks: [], bookings: [:], available: 64, now: now)
        XCTAssertEqual(share.birthdays.count, Birthdays.scheduled)
        XCTAssertEqual(share.birthdays.count + share.alerts.count, 64, "El resto sigue siendo para la agenda")
        let request = FocusAlerts.birthdayRequest(share.birthdays[0], owner: "qa")
        XCTAssertEqual(request.content.title, share.birthdays[0].title)
        XCTAssertTrue(LocalNotificationService.stale([(request.identifier, now.addingTimeInterval(-7_200))], now: now) == [request.identifier])
    }
}
