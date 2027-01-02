import SwiftUI
import XCTest
@testable import Focus

/// La segunda tanda de «Ayudas»: dividir la cuenta, juntarse con alguien, qué decirle, qué llevar y lo que vence. Las frases que se
/// entienden, y las que se le parecen y son del asistente.
final class PlanPhraseTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        return calendar
    }()
    /// Viernes 8 de enero de 2027, a las 10.
    private var now: Date { calendar.date(from: DateComponents(year: 2027, month: 1, day: 8, hour: 10))! }
    private func ask(_ text: String) -> PlanAsk? { PlanAsk(text, now: now, region: "CL", calendar: calendar) }

    func testTheBill() {
        for (text, total, people, tip) in [
            ("divide 48.000 entre 4 con 10 % de propina", 48_000, 4, 10), ("la cuenta salió 48 lucas y somos 4", 48_000, 4, 0), ("48 lucas entre 4", 48_000, 4, 0), ("divide 48 mil entre 4 con propina", 48_000, 4, 10),
            ("somos 5 y la cuenta fue de 62.500 con propina", 62_500, 5, 10), ("divide 36.000 entre tres", 36_000, 3, 0), ("reparte 30 mil entre 5 amigos", 30_000, 5, 0),
            ("divide la cuenta entre 3", 0, 3, 0),
        ] as [(String, Double, Int, Int)] { XCTAssertEqual(ask(text), .split(Split(total: total, people: people, tip: tip)), text) }
        XCTAssertEqual(ask("120 dólares entre 4 con el 15%"), .split(Split(total: 120, people: 4, tip: 15, code: "USD")))
        XCTAssertEqual(ask("divide la cuenta"), .split(nil))
    }

    func testWhatEachOnePays() {
        let bill = Split(total: 48_000, people: 4, tip: 10)
        XCTAssertEqual(bill.told(region: "CL"), "$13.200 cada uno, con el 10 % de propina")
        XCTAssertEqual(Handy.price(bill.whole, region: "CL"), "$52.800", "Sin centavos que nadie escribió")
        XCTAssertEqual(bill.message(region: "CL"), "La cuenta fue $48.000. Con el 10 % de propina, son $13.200 cada uno.")
        XCTAssertEqual(Split(total: 10_000, people: 3).each(region: "CL"), 3_340, "Hacia arriba, y a la decena: no hay monedas de a uno")
        XCTAssertEqual(Split(total: 10, people: 4).each(region: "US"), 2.5)
        XCTAssertEqual(Split(total: 100, people: 3).each(region: "US"), 33.34, accuracy: 0.001)
        XCTAssertEqual(Handy.price(Split(people: 4).each(region: "CL"), region: "CL"), "$0", "Antes de escribir nada no es «$-0»")
    }

    func testMeeting() {
        for (text, who, plan, when) in [
            ("busca una hora para juntarme con Ana esta semana", "Ana", "Vernos", .week), ("¿cuándo puedo ver a Ana?", "Ana", "Vernos", .soon), ("busca un espacio para tomar un café con Diego", "Diego", "Tomar un café", .soon),
            ("encuentra un rato para almorzar con mi hermana la próxima semana", "tu hermana", "Almorzar", .nextWeek), ("¿cuándo me puedo juntar con mis amigos este fin de semana?", "tus amigos", "Vernos", .weekend),
            ("buscame un hueco para ir al cine con Ana", "Ana", "Ir al cine", .soon), ("propón tres horas para una reunión con Marta", "Marta", "Reunirnos", .soon),
        ] as [(String, String, String, Meetup.When)] { XCTAssertEqual(ask(text), .meet(who: who, plan: plan, when: when), text) }
    }

    func testWhatToTellThem() {
        for (text, who, what) in [
            ("cuando vea a Ana recuérdame devolverle el libro", "Ana", "Devolverle el libro"), ("la próxima vez que vea a Ana, recuérdame preguntarle por el viaje", "Ana", "Preguntarle por el viaje"),
            ("recuérdame devolverle el libro a Ana cuando la vea", "Ana", "Devolverle el libro"), ("cuando vea a mi mamá, tengo que contarle lo de la casa", "tu mamá", "Contarle lo de la casa"),
        ] { XCTAssertEqual(ask(text), .mention(who: who, what: what), text) }
        XCTAssertEqual(ask("¿qué tengo que decirle a Ana?"), .mentions(who: "Ana"))
        XCTAssertEqual(ask("¿qué tengo pendiente con Ana?"), .mentions(who: "Ana"))
    }

    func testWhatToTake() {
        for (text, what, things) in [
            ("para natación siempre llevo toalla y lentes", "Natación", ["toalla", "lentes"]), ("recuérdame llevar la toalla cuando vaya a natación", "Natación", ["la toalla"]),
            ("siempre que vaya a la playa, llevar bloqueador, toalla y agua", "Playa", ["bloqueador", "toalla", "agua"]), ("cada vez que tenga yoga llevo el mat y agua", "Yoga", ["el mat", "agua"]),
        ] { XCTAssertEqual(ask(text), .kit(what: what, things: things), text) }
        XCTAssertEqual(ask("¿qué tengo que llevar a natación?"), .carry("natación"))
    }

    func testWhatExpires() {
        for (text, what, year, month, day, isMonth) in [
            ("mi pasaporte vence el 12 de marzo", "Tu pasaporte", 2027, 3, 12, false), ("mi pasaporte vence el 12 de marzo de 2028", "Tu pasaporte", 2028, 3, 12, false), ("el yogur vence mañana", "El yogur", 2027, 1, 9, false),
            ("mi licencia de conducir vence en junio", "Tu licencia de conducir", 2027, 6, 1, true), ("la garantía del refrigerador dura hasta el 3 de mayo", "La garantía del refrigerador", 2027, 5, 3, false),
            ("el cupón de descuento vence el viernes", "El cupón de descuento", 2027, 1, 15, false), ("la gift card vence a fin de mes", "La gift card", 2027, 1, 31, false),
        ] as [(String, String, Int, Int, Int, Bool)] {
            XCTAssertEqual(ask(text), .expires(what: what, day: calendar.date(from: DateComponents(year: year, month: month, day: day))!, isMonth: isMonth), text)
        }
        XCTAssertEqual(ask("¿cuándo vence mi pasaporte?"), .whenExpires("mi pasaporte"))
        XCTAssertEqual(ask("¿qué vence pronto?"), .whenExpires(nil))
        XCTAssertEqual(ask("ya renové el pasaporte"), .renewed("el pasaporte"))
    }

    /// Se parecen, y son otra cosa: las lee el asistente, o son de la agenda.
    func testWhatIsNotAHelp() {
        for text in [
            "llama a Ana", "reunión con Ana mañana a las 5", "quiero juntarme con Ana mañana", "juntarme con Ana a las 5", "busca una hora para el dentista", "necesito una hora con el doctor", "¿cuándo puedo ir al dentista?",
            "recuérdame llevar la toalla mañana", "llevar a los niños al colegio", "cuando llegue a casa recuérdame sacar la basura", "cuando vea el partido avísame", "para mañana llevo el informe",
            "el arriendo vence el 5", "la tarea de química vence el viernes", "la cuenta de la luz vence el 15", "divide la tarea en partes", "divide el trabajo en 3 partes", "reunión de 3 a 4", "¿cuánto es 48 por 4?", "48 dividido en 4",
            "¿qué tengo que hacer hoy?", "¿qué tengo que comprar?", "¿cuándo me conviene estudiar?", "busca un rato para estudiar", "¿qué llevo?", "para el cumpleaños llevo la torta", "ya cambié la hora", "cambié de opinión",
            "la prueba es hasta el viernes", "somos 4 en la casa", "en la cena somos 6", "quiero comer con Ana a las 9", "cuando vea a Ana que me llame", "organízame el día", "¿Cómo estás?", "", "   ",
        ] { XCTAssertNil(ask(text), text) }
    }

    /// Una por día, a la mejor hora que quede, y nunca un feriado ni un día que la persona guarda para sí.
    func testTheHoursOffered() {
        let plan = Meetup.plan("Tomar un café"), today = calendar.startOfDay(for: now)
        func day(_ offset: Int, _ from: Double, _ to: Double, kept: Bool = false) -> FreeTime.Day {
            let date = calendar.date(byAdding: .day, value: offset, to: today)!
            return .init(date: date, gaps: [.init(start: date.addingTimeInterval(from * 3600), end: date.addingTimeInterval(to * 3600), task: nil, slot: nil)], isKeptFree: kept, isWide: true)
        }
        let days = [day(0, 10, 11), day(1, 9, 21), day(2, 9, 21, kept: true), day(3, 17, 22), day(4, 9, 13)]
        func told(_ when: Meetup.When, skipping: Set<Date> = []) -> [String] {
            Meetup.slots(days, for: plan, when: when, now: now, calendar: calendar, skipping: skipping).map { "\(Meetup.weekday($0, calendar: calendar)) \(calendar.component(.hour, from: $0))" }
        }
        XCTAssertEqual(told(.soon), ["sábado 11", "lunes 18", "martes 12"], "Hoy ya no alcanza, el domingo es suyo, y el martes solo queda la mañana")
        XCTAssertTrue(told(.weekend).allSatisfy { $0.hasPrefix("sábado") })
        let first = Set(Meetup.slots(days, for: plan, when: .soon, now: now, calendar: calendar))
        XCTAssertTrue(first.isDisjoint(with: Meetup.slots(days, for: plan, when: .soon, now: now, calendar: calendar, skipping: first)), "«Otras horas» no repite")
        XCTAssertTrue(Meetup.slots([day(0, 10, 11)], for: plan, when: .soon, now: now, calendar: calendar).isEmpty)
    }

    func testTheMessageWithTheHours() {
        let slots = [9, 11].map { calendar.date(from: DateComponents(year: 2027, month: 1, day: $0, hour: 18))! }
        let one = Meetup.message(to: "Ana", plan: "Tomar un café", slots: slots, calendar: calendar)
        XCTAssertTrue(one.hasPrefix("Hola, Ana. ¿Te animas a tomar un café? Puedo el sábado 9 a las ") && one.hasSuffix(" ¿Cuál te acomoda?"), one)
        XCTAssertTrue(one.contains(" o el lunes 11 a las "), one)
        XCTAssertFalse(one.contains(".."), "«6:00 p. m.» ya trae su punto")
        XCTAssertTrue(Meetup.message(to: "Tu hermana", plan: "Vernos", slots: slots, calendar: calendar).hasPrefix("Hola, tu hermana") == false, "A una hermana nadie la saluda así")
        XCTAssertEqual(Meetup.title("Tomar un café", with: "Ana"), "Café con Ana")
        XCTAssertEqual(Meetup.title("Vernos", with: "Tu hermana"), "Ver a tu hermana")
        XCTAssertEqual(Meetup.or(["siete", "ocho"]), "siete u ocho")
    }

    func testHowLongBefore() {
        func told(_ what: String, _ month: Int, _ day: Int, year: Int = 2027) -> String? {
            Expiring.alert(for: what, day: calendar.date(from: DateComponents(year: year, month: month, day: day))!, now: now, calendar: calendar).map {
                let parts = calendar.dateComponents([.month, .day, .hour], from: $0)
                return "\(parts.day!)/\(parts.month!) \(parts.hour!)"
            }
        }
        XCTAssertEqual(told("El pasaporte", 6, 30), "1/5 10", "Dos meses: sin ese tiempo no alcanza a renovarlo")
        XCTAssertEqual(told("El cupón", 1, 30), "25/1 10")
        XCTAssertEqual(told("La leche", 1, 12), "11/1 10")
        XCTAssertEqual(told("El pasaporte", 1, 20), "9/1 10", "Ya no quedan dos meses: mañana mismo")
        XCTAssertEqual(told("La leche", 1, 9), "8/1 11", "Vence mañana: hoy, dentro de una hora")
        XCTAssertNil(told("El pasaporte", 1, 2), "Ya venció: no hay qué avisar")
        XCTAssertEqual(Expiring.done("El pasaporte").title, "Ya lo renové")
        XCTAssertEqual(Expiring.done("La licencia").title, "Ya la renové")
        XCTAssertFalse(Expiring.done("Un cupón").again, "Un cupón usado no vuelve a vencer")
    }

    func testWhoAnActivityNames() {
        for (title, people) in [
            ("Café con Ana", ["Ana"]), ("Ver a Diego y Pía", ["Diego", "Pía"]), ("Cena con mi mamá", ["mi mamá"]), ("Almuerzo con Ana, Leo y Marta", ["Ana", "Leo", "Marta"]),
            ("Ir a Valparaíso", []), ("Reunión con el equipo", []), ("Dentista", []), ("Café con leche", []),
        ] { XCTAssertEqual(Handy.people(in: title), people, title) }
        XCTAssertEqual(Packing.subject(of: "Clase de natación con Pía"), "Natación")
        XCTAssertEqual(Packing.subject(of: "Yoga en el parque"), "Yoga")
        for title in ["Almuerzo con Ana", "Dentista", "Comprar toalla de playa"] { XCTAssertNil(Packing.subject(of: title), title) }
        XCTAssertEqual(Handy.mine("Tu mamá"), "Mi mamá")
        XCTAssertEqual(ErrandMaker.person("Mi mamá").said, "mi mamá")
        XCTAssertEqual(ErrandMaker.person("Ana").said, "Ana")
    }
}

/// Lo que queda guardado, agendado y dicho en los avisos.
@MainActor
final class PlanStoreTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("PlanTests-\(UUID().uuidString)", isDirectory: true)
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
        FocusDataStore(syncTransport: .init(fetchEvents: { _, _ in [] }, fetchTasks: { _, _ in [] }, upsertEvent: { _, _ in }, upsertTask: { _, _ in }, deleteEvent: { _, _ in }, deleteTask: { _, _ in }),
                       restoreAccount: false, schedulesNotifications: false)
    }

    private func say(_ text: String, to store: FocusDataStore, line: UInt = #line) -> String {
        let count = store.novaMessages.count
        store.sendNovaMessage(text)
        XCTAssertEqual(store.novaMessages.count, count + 2, "«\(text)» se contesta al instante", line: line)
        XCTAssertFalse(store.isNovaTyping, line: line)
        return store.novaMessages.last?.content ?? ""
    }

    private func undo(_ store: FocusDataStore, line: UInt = #line) {
        guard let change = store.pendingChange else { return XCTFail("No hay qué deshacer", line: line) }
        XCTAssertTrue(store.undoChange(change), line: line)
    }

    private func tomorrow(_ hour: Int, _ days: Int = 1) -> Date {
        let calendar = Calendar.current
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: calendar.date(byAdding: .day, value: days, to: NovaResponder.referenceNow)!)!
    }

    private func activity(_ title: String, _ hour: Int, _ days: Int = 1) -> FocusEvent {
        FocusEvent(title: title, startTime: tomorrow(hour, days), endTime: tomorrow(hour, days).addingTimeInterval(3600), section: .personal)
    }

    /// Lo que lleva se dice en la actividad que es, y en su aviso; en las demás, no.
    func testWhatToTakeTravelsWithItsActivity() throws {
        let store = makeStore(), swim = activity("Clase de natación", 19), other = activity("Dentista", 9)
        XCTAssertTrue(store.addEvent(swim) && store.addEvent(other))
        XCTAssertTrue(say("para natación siempre llevo toalla y lentes", to: store).hasPrefix("Anotado: para natación llevas toalla y lentes. Te lo digo una hora antes. La próxima es mañana a las "))
        XCTAssertEqual(store.companions(of: swim).map(\.text), ["Lleva toalla y lentes"])
        XCTAssertTrue(store.companions(of: other).isEmpty)
        let handed = store.companioned([swim, other])
        XCTAssertEqual(handed.map(\.toTake), ["Lleva toalla y lentes", nil])
        XCTAssertTrue(store.events.allSatisfy { $0.toTake == nil && $0.reminderOffsets == nil }, "La agenda no cambia: solo el aviso")
        // Diez minutos antes ya se salió: también una hora antes, y al llegar ya no se dice.
        XCTAssertEqual(handed.map { $0.alertOffsets(standard: [10, 0]) }, [[60, 10, 0], [10, 0]])
        XCTAssertEqual([60, 10, 0].map { FocusAlerts.extra(of: handed[0], at: swim.startTime.addingTimeInterval(Double(-$0) * 60)) }, ["Lleva toalla y lentes", "Lleva toalla y lentes", nil])
        XCTAssertEqual(say("¿qué tengo que llevar a natación?", to: store), "Para natación llevas toalla y lentes.")
        _ = say("para natación siempre llevo gorro", to: store)
        XCTAssertEqual(store.handyBook.kits.map(\.things.count), [3], "Se suma a lo que ya estaba")
        undo(store)
        XCTAssertEqual(store.handyBook.kits.first?.things, ["toalla", "lentes"])
        XCTAssertNil(store.takeHandy("¿qué llevo a la playa?"), "De eso no hay nada anotado: lo conversa el asistente")
    }

    func testWhatToTellThemTravelsWithTheirMeeting() {
        let store = makeStore(), coffee = activity("Café con Ana", 18), call = activity("Almuerzo con Diego", 13)
        XCTAssertTrue(store.addEvent(coffee) && store.addEvent(call))
        XCTAssertTrue(say("cuando vea a Ana recuérdame devolverle el libro", to: store).hasPrefix("Anotado. Te lo recuerdo en el aviso de «Café con Ana», mañana a las "))
        XCTAssertEqual(store.companions(of: coffee).map(\.text), ["Con Ana: devolverle el libro"])
        XCTAssertTrue(store.companions(of: call).isEmpty)
        XCTAssertEqual(say("¿qué tengo pendiente con Ana?", to: store), "Con Ana tienes pendiente devolverle el libro.")
        XCTAssertEqual(say("cuando vea a Pía, recuérdame preguntarle por el viaje", to: store), "Anotado. Cuando agendes algo con Pía, te lo recuerdo en ese aviso.")
        XCTAssertEqual(store.peopleAhead().map(\.label), ["Diego", "Ana"], "A quién verá, en orden")
        XCTAssertNil(store.takeHandy("¿qué tengo pendiente con Leo?"))
        undo(store)
        XCTAssertEqual(store.handyBook.mentioned, ["Ana"])
    }

    /// Lo agregado se lee en el cuerpo del aviso, en la tarjeta y al deslizar hacia abajo; lo que la persona escribió va primero.
    func testTheAlertSaysIt() throws {
        var event = activity("Café con Ana", 18)
        (event.extra, event.toTake) = ("Con Ana: devolverle el libro", nil)
        event.reminderOffsets = [10]
        event.reminderNotes = ["llevar la bufanda"]
        let date = event.startTime.addingTimeInterval(-600), body = FocusAlerts.eventRequest(for: event, at: date, owner: "test-only", style: .focus, name: nil).content.body
        XCTAssertTrue(body.contains("Con Ana: devolverle el libro."), body)
        XCTAssertTrue(body.contains("Tu nota: llevar la bufanda"), body)
        XCTAssertLessThan(try XCTUnwrap(body.range(of: "Tu nota")).lowerBound, try XCTUnwrap(body.range(of: "Con Ana: ")).lowerBound)
        XCTAssertEqual(AlertCard.state(event, at: date).note, "Llevar la bufanda\nCon Ana: devolverle el libro")
        event.toTake = "Lleva el paraguas"
        XCTAssertEqual(AlertCard.state(event, at: date).note, "Llevar la bufanda. Lleva el paraguas. Con Ana: devolverle el libro", "Con tres, seguidas: caben en dos renglones")
        XCTAssertEqual(AlertCard.state(event, at: event.startTime).note, "Con Ana: devolverle el libro", "Al llegar ya no sirve saber qué llevar")
        XCTAssertNil(AlertCard.state(activity("Dentista", 9), at: date).note)
    }

    /// Los avisos que eligió la persona mandan: con uno que da tiempo no se agrega otro, y «Sin aviso» sigue sin aviso.
    func testTheAlertToPackRespectsWhatWasChosen() {
        let store = makeStore()
        store.changeHandy { book in
            book.pack("Natación", ["Toalla"], at: Date())
            book.mentions = [.init(who: "Ana", what: "Darle las gracias", at: Date())]
        }
        func offsets(_ title: String, _ chosen: [Int]?, _ change: (inout FocusEvent) -> Void = { _ in }) -> [Int]? {
            var event = activity(title, 18)
            event.reminderOffsets = chosen
            change(&event)
            return store.companioned([event])[0].reminderOffsets
        }
        XCTAssertEqual(offsets("Natación", nil), [60, 10, 0])
        XCTAssertEqual(offsets("Natación", [120]), [120])
        XCTAssertEqual(offsets("Natación", [5]), [60, 5])
        XCTAssertEqual(offsets("Natación", []), [], "Sin aviso es sin aviso")
        XCTAssertEqual(offsets("Natación", [0]) { $0.alarm = true }, [0], "Una alarma no se multiplica")
        XCTAssertNil(offsets("Café con Ana", nil), "Para lo que hay que decirle, los de siempre")
        XCTAssertNil(offsets("Dentista", nil))
        // La nota de cada aviso sigue en el suyo.
        var event = activity("Natación", 18)
        (event.reminderOffsets, event.reminderNotes) = ([10], ["pagar el mes"])
        XCTAssertEqual(store.companioned([event])[0].reminderNotes, ["", "pagar el mes"])
    }

    /// Lo del calendario del iPhone ya lo avisa el Calendario: Focus agrega solo qué llevar y qué decirle a quien va a ver.
    func testWhatIsInThePhonesCalendarIsCoveredToo() {
        let store = makeStore()
        func outside(_ title: String, _ hours: Double) -> FocusEvent {
            FocusEvent(title: title, startTime: Date().addingTimeInterval(hours * 3600), endTime: Date().addingTimeInterval((hours + 1) * 3600), section: .personal, source: .apple)
        }
        store.receiveSystemEventsForTesting([outside("Natación", 5), outside("Café con Ana", 8), outside("Natación con Ana", 30), outside("Dentista", 9)])
        XCTAssertEqual(store.companionsElsewhere, [])
        store.changeHandy { book in
            book.pack("Natación", ["Toalla"], at: Date())
            book.mentions = [.init(who: "Ana", what: "Darle las gracias", at: Date())]
        }
        XCTAssertEqual(store.companionsElsewhere.map(\.title), ["Natación", "Café con Ana", "Natación con Ana"])
        XCTAssertEqual(store.companionsElsewhere.map(\.reminderOffsets), [[60], [10], [60, 10]])
        XCTAssertTrue(store.packingPromise("natación").hasPrefix("Te lo digo una hora antes. La próxima es "))
        // Con los avisos apagados no manda ninguno, y lo que también está en Focus se avisa una sola vez.
        store.settings.remindersEnabled = false
        XCTAssertEqual(store.companionsElsewhere, [])
        store.settings.remindersEnabled = true
        store.addEvent(FocusEvent(title: "Natación", startTime: store.systemEvents[0].startTime, endTime: store.systemEvents[0].endTime, section: .personal))
        XCTAssertEqual(store.companionsElsewhere.map(\.title), ["Café con Ana", "Natación con Ana"])
    }

    /// «Buscar a Ana» es verla; «Llamar a Ana» o «Regalo para Ana», no. Y quien va a buscar a alguien no es quien nada.
    func testWhenTheyReallySeeEachOther() {
        var book = HandyBook()
        book.pack("Natación", ["Toalla"], at: Date())
        book.mentions = [.init(who: "Ana", what: "Darle las gracias", at: Date())]
        func told(_ title: String, _ isReminder: Bool = false) -> [String] { book.companions(to: title, isReminder: isReminder).map(\.symbol) }
        for title in ["Café con Ana", "Ver a Ana", "Buscar a Ana", "Ir a buscar a Ana al aeropuerto", "Almuerzo Ana y Leo"] { XCTAssertEqual(told(title), ["quote.bubble"], title) }
        for title in ["Llamar a Ana", "Regalo para Ana", "Pagar natación", "Comprar toalla de natación", "Dentista"] { XCTAssertEqual(told(title), [], title) }
        XCTAssertEqual(told("Ver a Ana", true), ["quote.bubble"], "Un recordatorio también puede ser verla")
        XCTAssertEqual(told("Foto para Ana", true), [])
        XCTAssertEqual(told("Ir a buscar a mi hermana a natación"), [])
        XCTAssertEqual(told("Natación con Ana"), ["bag", "quote.bubble"])
    }

    func testAMeetingFromTheFirstWordToTheAgenda() throws {
        let store = makeStore()
        let reply = say("busca una hora para un café con Ana", to: store)
        XCTAssertTrue(reply.hasPrefix("Puedes el ") && reply.hasSuffix("Te dejé el mensaje listo para mandárselo."), reply)
        XCTAssertEqual(store.doorAsked, .help(.page(.meet)))
        let meeting = try XCTUnwrap(store.handyBook.meetings.first)
        XCTAssertEqual(meeting.who, "Ana")
        XCTAssertFalse(meeting.slots.isEmpty)
        XCTAssertTrue(meeting.slots.allSatisfy { $0 > NovaResponder.referenceNow })
        XCTAssertTrue(store.moreSlots(for: meeting))
        let others = try XCTUnwrap(store.handyBook.meetings.first)
        XCTAssertTrue(Set(others.slots).isDisjoint(with: meeting.slots), "Otras horas son otras")
        let slot = others.slots[0]
        XCTAssertNil(store.clash(at: slot, plan: others.plan))
        XCTAssertTrue(store.addEvent(FocusEvent(title: "Dentista", startTime: slot, endTime: slot.addingTimeInterval(1800), section: .personal)))
        XCTAssertEqual(store.clash(at: slot, plan: others.plan)?.title, "Dentista", "Se ocupó después de proponerla")
        XCTAssertTrue(store.agree(others, on: others.slots.last!))
        XCTAssertTrue(store.handyBook.meetings.isEmpty)
        XCTAssertTrue(store.events.contains { $0.title == "Café con Ana" })
        undo(store)
        XCTAssertEqual(store.handyBook.meetings.count, 1, "Deshacerlo devuelve la espera")
        XCTAssertFalse(store.events.contains { $0.title == "Café con Ana" }, "y saca la actividad")
    }

    func testAnExpiryKeepsItsReminder() throws {
        let store = makeStore(), calendar = Calendar.current, now = NovaResponder.referenceNow
        let day = calendar.date(byAdding: .day, value: 200, to: now)!
        let kept = try XCTUnwrap(store.keepExpiry("mi pasaporte", day: day))
        XCTAssertEqual(kept.expiry.what, "Tu pasaporte")
        let event = try XCTUnwrap(store.reminder(of: kept.expiry))
        XCTAssertEqual(event.title, "Renovar tu pasaporte")
        XCTAssertEqual(event.isReminder, true)
        XCTAssertEqual(event.startTime.timeIntervalSince1970, try XCTUnwrap(kept.alert).timeIntervalSince1970, accuracy: 1)
        XCTAssertEqual(calendar.days(from: event.startTime, to: day), 60)
        // Con otra fecha, el de antes se va.
        let later = calendar.date(byAdding: .day, value: 400, to: now)!
        XCTAssertNotNil(store.keepExpiry("el pasaporte", day: later))
        XCTAssertEqual(store.handyBook.expiries.count, 1)
        XCTAssertEqual(store.events.filter { $0.title.hasPrefix("Renovar") }.count, 1)
        undo(store)
        XCTAssertEqual(store.handyBook.expiries.map(\.what), ["Tu pasaporte"])
        XCTAssertEqual(store.events.filter { $0.title.hasPrefix("Renovar") }.map(\.title), ["Renovar tu pasaporte"])
        XCTAssertTrue(say("ya renové el pasaporte", to: store).hasPrefix("Bien, ya no te aviso de ese."))
        XCTAssertTrue(store.handyBook.expiries.isEmpty)
        XCTAssertFalse(store.events.contains { $0.title.hasPrefix("Renovar") && $0.status == .scheduled })
        XCTAssertNil(store.takeHandy("¿cuándo vence mi licencia?"), "De eso no sabe")
    }

    func testTheBillIsAnsweredWithItsPage() {
        let store = makeStore()
        XCTAssertEqual(say("divide la cuenta", to: store), "Dime cuánto fue, y te digo cuánto pone cada uno.")
        XCTAssertEqual(store.doorAsked, .help(.split(nil)))
        XCTAssertEqual(HelpStart(door: .split(nil)).page, .split)
        let reply = say("divide 48.000 entre 4", to: store)
        XCTAssertTrue(reply.hasPrefix("Son ") && reply.hasSuffix(" cada uno."), reply)
    }

    /// Quien se va se lleva lo que tenían pendiente, y se puede deshacer.
    func testSomeoneWhoLeavesTakesTheirs() {
        let store = makeStore()
        store.changeHandy { book in
            book.mentions = [.init(who: "Pía", what: "Devolverle el libro", at: Date()), .init(who: "Ana", what: "Darle las gracias", at: Date())]
            book.meetings = [.init(who: "Pía", plan: "Tomar un café", slots: [tomorrow(18)], at: Date())]
        }
        let reply = say("borra a Pía de todo", to: store)
        XCTAssertTrue(reply.contains("lo que tenías que decirle") && reply.contains("las horas que le propusiste"), reply)
        XCTAssertEqual(store.handyBook.mentioned, ["Ana"])
        XCTAssertTrue(store.handyBook.meetings.isEmpty)
        undo(store)
        XCTAssertEqual(store.handyBook.mentions.count, 2)
        XCTAssertEqual(store.handyBook.meetings.count, 1)
    }

    /// Lo de una versión que no conocía estas ayudas se abre igual, y lo que esta agrega es opcional.
    func testABookFromBeforeOpens() throws {
        let old = #"{"things":[{"id":"6F2B7E0A-0A52-4C4C-9E6E-3A6A1E1B2C3D","name":"Las llaves","place":"en el bolso","at":"2027-01-01T12:00:00Z"}]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let book = try decoder.decode(HandyBook.self, from: Data(old.utf8))
        XCTAssertEqual(book.things.map(\.name), ["Las llaves"])
        XCTAssertTrue(book.kits.isEmpty && book.mentions.isEmpty && book.meetings.isEmpty && book.expiries.isEmpty)
    }

    /// En un iPhone SE, siete décimos de la pantalla dejaban detrás del botón la línea que dice cuándo avisa.
    func testTheSheetIsTallEnoughOnASmallPhone() {
        XCTAssertEqual(PresentationDetent.enough(0.7, of: 627), 540, "iPhone SE")
        XCTAssertEqual(PresentationDetent.enough(0.7, of: 783), 548.1, accuracy: 0.1, "En los demás queda como estaba")
        XCTAssertEqual(PresentationDetent.enough(0.76, of: 783), 595.1, accuracy: 0.1)
        XCTAssertEqual(PresentationDetent.enough(0.7, of: 400), 400, "Nunca más que la pantalla")
    }
}
