import XCTest
@testable import Focus

/// La IA escribe las horas en 24, y así quedan guardadas. Al mostrarlas van con el reloj del iPhone.
final class OwnClockTests: XCTestCase {
    private let chile = Locale(identifier: "es_CL@hours=h12"), spain = Locale(identifier: "es_ES")

    /// iOS cambia de una versión a otra los espacios de «p. m.».
    private func plain(_ text: String) -> String {
        text.components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
            .replacingOccurrences(of: "p.m.", with: "p. m.").replacingOccurrences(of: "a.m.", with: "a. m.")
            .replacingOccurrences(of: " – ", with: "–")
    }

    private func check(_ cases: [(String, String)], _ show: (String, Locale) -> String, file: StaticString = #filePath, line: UInt = #line) {
        for (written, seen) in cases {
            XCTAssertEqual(plain(show(written, chile)), plain(seen), file: file, line: line)
            XCTAssertEqual(show(written, spain), written, "Con 24 horas no cambia nada", file: file, line: line)
        }
    }

    func testAnHourInASentence() {
        check([
            ("Te aviso a las 18:00.", "Te aviso a las 6:00 p. m."),
            ("El partido es a las 13:30, en la cancha.", "El partido es a la 1:30 p. m., en la cancha."),
            ("Las 13:00 es buena hora.", "La 1:00 p. m. es buena hora."),
            ("Despiertas a las 07:15 y termina a las 0:30.", "Despiertas a las 7:15 a. m. y termina a las 12:30 a. m."),
            ("¿Te sirve a las 18:00?", "¿Te sirve a las 6:00 p. m.?"),
            ("Juega el sábado a las **18:00**.", "Juega el sábado a las **6:00 p. m.**"),
            ("Es a las 18:30 horas.", "Es a las 6:30 p. m."),
            ("Es a las 18:30 hrs. y dura poco.", "Es a las 6:30 p. m. y dura poco."),
            ("Toma la pastilla a las 08:00, 14:00 y 20:00.", "Toma la pastilla a las 8:00 a. m., 2:00 p. m. y 8:00 p. m."),
            ("- 09:00 Desayuno\n- 13:00 Almuerzo\n- 20:30: Cena", "- 9:00 a. m. Desayuno\n- 1:00 p. m. Almuerzo\n- 8:30 p. m.: Cena"),
            // En una lista en 24 horas, «10:15» también lo está: se leen todas igual.
            ("- 08:30 Pagar la luz\n- 10:15 Escribir el informe", "- 8:30 a. m. Pagar la luz\n- 10:15 a. m. Escribir el informe"),
            ("1. **martes** 10:15 Informe\n2. **jueves** 16:00 Dentista", "1. **martes** 10:15 a. m. Informe\n2. **jueves** 4:00 p. m. Dentista"),
            ("Sal a las 17:20: hay 25 min en auto.", "Sal a las 5:20 p. m.: hay 25 min en auto."),
            ("Es a las 21:00 de la noche, no a las 09:00 de la mañana.", "Es a las 9:00 de la noche, no a las 9:00 de la mañana."),
            ("• Dentista — jueves 31 09:30\n• Fútbol — hoy 21:00", "• Dentista — jueves 31 9:30 a. m.\n• Fútbol — hoy 9:00 p. m.")
        ], { OwnClock.show($0, locale: $1) })
        // Lo que propone Focus lo escribió la app, siempre en 24 horas: ahí «10:00» no deja duda.
        check([
            ("«Dentista» es mañana a las 10:00. ¿Te aviso antes?", "«Dentista» es mañana a las 10:00 a. m. ¿Te aviso antes?"),
            ("Agendar mañana a las 10:00", "Agendar mañana a las 10:00 a. m.")
        ], { OwnClock.show($0, certain: true, locale: $1) })
    }

    func testFromOneHourToAnother() {
        check([
            ("Quedó hoy de 18:00 a 19:30.", "Quedó hoy de 6:00 a 7:30 p. m."),
            ("Tienes libre de 9:00 a 13:00.", "Tienes libre de 9:00 a. m. a 1:00 p. m."),
            ("Entre las 10:00 y las 13:00 estás libre.", "Entre las 10:00 a. m. y la 1:00 p. m. estás libre."),
            ("Fiesta de 22:00 a 02:00.", "Fiesta de 10:00 p. m. a 2:00 a. m."),
            ("• Clase — hoy 15:00–16:30", "• Clase — hoy 3:00–4:30 p. m."),
            ("Libre: 15:00–16:00 y 18:00–19:00.", "Libre: 3:00–4:00 p. m. y 6:00–7:00 p. m.")
        ], { OwnClock.show($0, locale: $1) })
    }

    /// Lo que no es una hora, lo que ya dice «p. m.», lo que la persona escribió y lo que puede ser de la tarde.
    func testWhatItLeavesAlone() {
        let same = ["Moví la reunión a las 4:30.", "Almuerzo a las 12:00.", "Libre de 10:00 a 12:00.", "Es a las 6:00 p. m. en la plaza.", "Es a las 6:30 PM.",
                    "Corriste 5 km en 22:45.", "Ritmo medio: 05:30", "- Tiempo total: 22:45", "Dura 1:30 h.", "Faltan 2:30 horas de estudio.",
                    "Lee Juan 3:16 y Mateo 18:20.", "Reunión 1:1 con Ana", "- 10:15 Informe\n- 11:00 Dentista", "Abre a las 24:00", "Moví «Vuelo 14:30» y «Cena a las 21:00» para mañana.",
                    "Mira https://example.com/a/18:00?x=1", "El marcador va 21:18."]
        check(same.map { ($0, $0) }, { OwnClock.show($0, locale: $1) })
    }

    /// Un recibo lo arma Focus: ahí todas las horas son seguras. El nombre se lee como lo puso la persona.
    func testAReceipt() {
        check([
            ("QA · Fútbol · 26 dic, 21:00", "QA · Fútbol · 26 dic, 9:00 p. m."),
            ("Vuelo a las 14:30 · 26 dic, 14:30", "Vuelo a las 14:30 · 26 dic, 2:30 p. m."),
            ("Dentista · 2 ene, 10:00–11:30", "Dentista · 2 ene, 10:00–11:30 a. m."),
            ("Ir al banco · aviso 9:50", "Ir al banco · aviso 9:50 a. m."),
            ("Pastilla · todos los días, 08:00 · sin término", "Pastilla · todos los días, 8:00 a. m. · sin término"),
            ("Recordaré esto: «Le gusta cenar a las 21:00».", "Recordaré esto: «Le gusta cenar a las 21:00».")
        ], { OwnClock.label($0, locale: $1) })
    }

    /// El plan por aprobar dice las horas igual que la agenda, y lo que oye VoiceOver no lleva guion.
    func testTheProposedPlanUsesTheSameClock() {
        let start = Calendar.current.date(bySettingHour: 16, minute: 0, second: 0, of: Date()) ?? Date(), end = start.addingTimeInterval(90 * 60)
        let line = ProposalLine(id: 0, kind: .event, start: start, end: end, title: "Estudiar"), point = ProposalLine(id: 1, kind: .event, start: start, title: "Fútbol")
        XCTAssertEqual(line.hours, NotificationCopy.range(start, end))
        XCTAssertEqual(line.spokenHours, NotificationCopy.fromTo(start, end))
        XCTAssertEqual(point.hours, NotificationCopy.clock(start))
        XCTAssertEqual(ProposalLine.before(start, now: start), "Antes: hoy \(NotificationCopy.atClock(start))")
        XCTAssertNil(ProposalLine(id: 2, kind: .task, title: "Comprar pan").hours)
    }
}
