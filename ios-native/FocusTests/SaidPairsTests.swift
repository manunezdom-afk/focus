import XCTest
@testable import Focus

/// «Entre una y dos», que el dictado del iPhone escribe «entre 1:02». `tests/dictated-pairs.test.js` lee estas mismas tablas y
/// comprueba que el servidor haga lo mismo: si cambia una regla, cambian los dos.
final class SaidPairsTests: XCTestCase {
    // tabla: se separa
    private let joined = [
        ("Ver a Ana entre 1:02", "Ver a Ana entre 1 y 2"),
        ("Llamar a Ana entre 10:11", "Llamar a Ana entre 10 y 11"),
        ("Reunión entre 9:10 de la mañana", "Reunión entre 9 y 10 de la mañana"),
        ("Visita de Pía entre las 7:08", "Visita de Pía entre las 7 y las 8"),
        ("entre la 1:02 ver a Ana", "entre la 1 y las 2 ver a Ana"),
        ("Entre 4:05 paso a buscar a Leo", "Entre 4 y 5 paso a buscar a Leo"),
        ("Almuerzo entre 12:02", "Almuerzo entre 12 y 2"),
        ("Entre 14:16 horas llega el técnico", "Entre 14 y 16 horas llega el técnico"),
        ("Llámame entre 1:02 y después entre 5:06", "Llámame entre 1 y 2 y después entre 5 y 6"),
        ("Mañana entre 11:12 dentista y entre las 5:06 natación", "Mañana entre 11 y 12 dentista y entre las 5 y las 6 natación"),
        ("entre 4:05 y una reunión a las 8", "entre 4 y 5 y una reunión a las 8"),
        ("Entre 4:05, a las 8 dentista", "Entre 4 y 5, a las 8 dentista"),
        ("entre 9:10 a las 12 almuerzo", "entre 9 y 10 a las 12 almuerzo"),
        ("Somos entre 5:07 personas", "Somos entre 5 y 7 personas"),
        ("Me demoro entre 20:30 minutos", "Me demoro entre 20 y 30 minutos"),
        ("Me demoro entre 2:03 horas", "Me demoro entre 2 y 3 horas"),
        ("Estudiar las páginas 10:11", "Estudiar las páginas 10 y 11"),
        ("Leer los capítulos 5:06", "Leer los capítulos 5 y 6"),
        ("Los días 15:30 de cada mes pagar la luz", "Los días 15 y 30 de cada mes pagar la luz"),
        ("Llego como a las 78", "Llego como a las 7 u 8"),
        ("Cómo a las 10 11 paso a buscar a Leo", "Cómo a las 10 u 11 paso a buscar a Leo"),
        ("tipo 3 4 voy al banco", "tipo 3 o 4 voy al banco"),
        ("entre las 5 y 6 de la tarde", "entre las 5 y las 6 de la tarde"),
        ("entre las nueve y diez", "entre las nueve y las diez"),
        ("entre las 5:30 y 6", "entre las 5:30 y las 6"),
        ("Ver a Ana entre la una, y las dos", "Ver a Ana entre la una y las dos"),
        ("ver a Ana entre 1, y 2", "ver a Ana entre 1 y 2"),
        ("desde las 3, hasta las 4", "desde las 3 hasta las 4"),
        ("entre 10:15, y las 11", "entre 10:15 y las 11"),
    ]
    // tabla: queda igual
    private let whole = [
        "Dentista entre la 1:30 y las dos", "Ensayo entre cuatro y 5:30", "Cena entre 8:30 y 9:30", "entre 10:15 y 11",
        "entre las 10:15 y las 11", "entre 12:10 y una de la tarde", "entre 8:12 y 8:40 pasa el bus", "entre 8:12-8:40",
        "entre 10:20 a 11", "entre 10:15 y mediodía", "entre las 5 y 20 y las 6", "entre las 5 y 20 para las 6",
        "entre la una y las dos", "Avísame a las 8:09", "A las 5:10 tengo dentista", "el bus sale a las 10:11", "reunión 10:11",
        "Entre el 10 y 11 de enero viajo", "todos los días 7:08 sale el tren", "páginas 10:11 de la mañana", "a las 45 semanas",
        "a las 12", "a las 10 11", "entre 10:30", "entre semana", "la reunión de las 5, a las 7 cena",
        "entre 4 y 5, y una reunión a las 8", "Comprar pan",
    ]
    // fin de las tablas

    func testTwoNumbersThatWereSaidStayTwoNumbers() {
        for (written, said) in joined {
            XCTAssertEqual(SaidPairs.apart(written), said)
            XCTAssertEqual(SaidPairs.apart(said), said, "Dos veces da lo mismo")
        }
    }

    func testAnHourWithItsMinutesIsLeftAlone() {
        for text in whole + [""] { XCTAssertEqual(SaidPairs.apart(text), text) }
    }

    /// Mientras se habla, el campo muestra lo que se dijo y no la hora que escribe el iPhone.
    func testTheFieldShowsWhatWasSaid() {
        var text = VoiceTranscript()
        for heard in ["Ver", "Ver a Ana", "Ver a Ana entre", "Ver a Ana entre una y", "Ver a Ana entre una y dos"] { text.receive(heard, closes: false) }
        XCTAssertEqual(text.text, "Ver a Ana entre una y dos")
        text.receive("Ver a Ana entre 1:02", closes: true)
        XCTAssertEqual(text.text, "Ver a Ana entre 1 y 2")
        text.receive("Y mañana dentista entre 9:10", closes: true)
        XCTAssertEqual(text.text, "Ver a Ana entre 1 y 2, y mañana dentista entre 9 y 10")
        XCTAssertEqual(text.closedText, text.text)
    }

    /// «Entre diez y cuarto… y las once»: tras la pausa llega el otro límite, así que «10:15» espera hasta que se envía.
    func testAQuarterPastWaitsForWhatComesAfterThePause() {
        var text = VoiceTranscript()
        text.receive("Llamar entre 10:15", closes: true)
        XCTAssertEqual(text.text, "Llamar entre 10:15")
        text.receive("Y las 11", closes: true)
        XCTAssertEqual(SaidPairs.apart(text.text), "Llamar entre 10:15 y las 11")
        XCTAssertEqual(SaidPairs.apart("Llamar entre 10:15"), "Llamar entre 10 y 15", "Si no dijo más, son dos horas")
    }

    /// El término también se dijo: la app lo conserva aunque el servidor no lo marque.
    func testTheEndIsKeptToo() {
        for (written, _) in joined.prefix(8) { XCTAssertTrue(NovaActionNormalizer.userMentionedExplicitEndTime(in: SaidPairs.apart(written)), written) }
    }

    /// Cuatro páginas pegadas en el campo no hacen esperar al tocar «Enviar».
    func testAVeryLongMessageIsQuick() {
        let page = Array(repeating: "comprar pan entre 1:02 y llamar a Ana a las 8:09", count: 240).joined(separator: ". "), started = ProcessInfo.processInfo.systemUptime
        XCTAssertTrue(SaidPairs.apart(page).hasPrefix("comprar pan entre 1 y 2 y llamar"))
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - started, 0.5)
    }
}
