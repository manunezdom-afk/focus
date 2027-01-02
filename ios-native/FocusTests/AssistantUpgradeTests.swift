import XCTest
@testable import Focus

/// Lo que estrena la build 74: el tono, el ritmo, las fotos, los pedidos desde Siri y las
/// respuestas que se escriben solas.
@MainActor
final class AssistantUpgradeTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Santiago")!
        value.locale = Locale(identifier: "es_ES")
        return value
    }

    /// Marzo de 2026: el 10 es martes.
    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    // MARK: Tono y ritmo

    func testAToneThisVersionDoesNotKnowKeepsTheOtherSettings() throws {
        var settings = AppSettings.defaults
        settings.novaPersonality = .exigente
        settings.novaMemoryEnabled = false
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: data).novaPersonality, .exigente)
        let future = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"exigente\"", with: "\"poeta\"")
        let read = try JSONDecoder().decode(AppSettings.self, from: Data(future.utf8))
        XCTAssertEqual(read.novaPersonality, .focus)
        XCTAssertFalse(read.novaMemoryEnabled)
    }

    func testEveryToneIsExplainedWithItsOwnExample() {
        XCTAssertEqual(Set(NovaPersonality.allCases.map(\.example)).count, NovaPersonality.allCases.count)
        XCTAssertEqual(Set(NovaPersonality.allCases.map(\.displayName)).count, 4)
        XCTAssertFalse(NovaPersonality.allCases.contains { $0.displayName.isEmpty || $0.description.isEmpty })
    }

    func testAnAdviceCountsAsOneOfTheMessagesOfThatDay() {
        XCTAssertTrue(ProactiveAdvice.fits(date(10, 15), beside: [], limit: 1, calendar: calendar))
        XCTAssertFalse(ProactiveAdvice.fits(date(10, 15), beside: [date(10, 9)], limit: 1, calendar: calendar))
        XCTAssertTrue(ProactiveAdvice.fits(date(11, 15), beside: [date(10, 9)], limit: 1, calendar: calendar))
        XCTAssertTrue(ProactiveAdvice.fits(date(10, 15), beside: [date(10, 9)], limit: 2, calendar: calendar))
    }

    // MARK: Palabra por palabra

    func testAReplyIsWrittenWordByWordWithoutChangingIt() {
        let whole = HilanteText.inline("Hoy tienes **fútbol** a las 21:00.")
        XCTAssertEqual(HilanteText.wordCount("Hoy tienes **fútbol** a las 21:00."), 6)
        XCTAssertEqual(String(HilanteText.revealed(whole, words: 3).characters), "Hoy tienes fútbol ")
        XCTAssertEqual(String(HilanteText.revealed(whole, words: 0).characters), "")
        XCTAssertEqual(HilanteText.revealed(whole, words: 6), whole)
        XCTAssertEqual(String(HilanteText.revealed(whole, words: 2, holdsPlace: true).characters), "Hoy tienes fútbol a las 21:00.")
    }

    func testALongReplyDoesNotTakeLonger() {
        XCTAssertEqual(LiveReplyPace.step(words: 8), 1)
        for words in [20, 60, 150, 400] {
            let beats = (Double(words) / Double(LiveReplyPace.step(words: words))).rounded(.up)
            XCTAssertLessThanOrEqual(beats * 0.042, 2.3, "\(words) palabras")
        }
        let now = Date()
        XCTAssertTrue(LiveReplyPace.isArriving(NovaMessage(role: .nova, content: "Listo", timestamp: now), now: now))
        XCTAssertFalse(LiveReplyPace.isArriving(NovaMessage(role: .nova, content: "Listo", timestamp: now.addingTimeInterval(-60)), now: now))
        XCTAssertFalse(LiveReplyPace.isArriving(NovaMessage(role: .user, content: "Hola", timestamp: now), now: now))
    }

    // MARK: Fotos

    private func piece(_ text: String, _ x: CGFloat, _ y: CGFloat, width: CGFloat = 0.14, height: CGFloat = 0.03) -> PhotoReader.Piece {
        .init(text: text, box: CGRect(x: x, y: y, width: width, height: height))
    }

    func testWhatAPhotoSaysTravelsWithItsMark() throws {
        let message = PhotoNote.message(text: "Sábado 9\n16:00", note: "  es en mi casa ")
        XCTAssertEqual(message, "es en mi casa\n\nTexto de la foto:\nSábado 9\n16:00")
        let read = try XCTUnwrap(PhotoNote.parse(message))
        XCTAssertEqual(read.note, "es en mi casa")
        XCTAssertEqual(read.text, "Sábado 9\n16:00")
        XCTAssertEqual(try XCTUnwrap(PhotoNote.parse(PhotoNote.message(text: "Hola"))).note, "")
        XCTAssertNil(PhotoNote.parse("Mándame la foto"))
        let long = Array(repeating: "Matemática | 11/03 | 08:30", count: 400).joined(separator: "\n")
        let short = PhotoNote.shortened(long)
        XCTAssertLessThanOrEqual(PhotoNote.message(text: short, note: String(repeating: "a", count: 400)).utf16.count, NovaService.maximumMessageLength)
        XCTAssertTrue(short.hasSuffix("08:30"), "Se corta entre renglones")
    }

    func testAPhotoIsReadInOrder() {
        let text = PhotoReader.compose([
            piece("08:30", 0.7, 0.301), piece("Prueba de lenguaje", 0.1, 0.1), piece("Matemática", 0.1, 0.3), piece("11/03", 0.4, 0.305), piece("  ", 0.1, 0.5)])
        XCTAssertEqual(text, "Prueba de lenguaje\nMatemática | 11/03 | 08:30")
        XCTAssertEqual(PhotoReader.compose([piece("Lunes", 0.1, 0.1), piece("08:30 Cálculo", 0.4, 0.1)]), "lunes: 08:30 Cálculo")
        XCTAssertEqual(PhotoReader.compose([]), "")
    }

    /// Con los días arriba, leída fila por fila no se sabría qué clase es de qué día.
    func testATimetableIsWrittenDayByDay() {
        let text = PhotoReader.compose([
            piece("Horario 2027", 0.3, 0.02),
            piece("LUNES", 0.2, 0.1), piece("Mié.", 0.5, 0.1), piece("Viernes", 0.8, 0.1),
            piece("08:30", 0.02, 0.2, width: 0.08), piece("10:00", 0.02, 0.235, width: 0.08),
            piece("Cálculo I", 0.2, 0.2), piece("Sala 204", 0.2, 0.235), piece("Física", 0.8, 0.205),
            piece("14:00", 0.02, 0.4, width: 0.08), piece("Programación", 0.5, 0.4),
            piece("16:10 Taller", 0.8, 0.41)])
        XCTAssertEqual(text, """
        Horario 2027
        lunes: 08:30 - 10:00 Cálculo I Sala 204
        miércoles: 14:00 Programación
        viernes: 08:30 - 10:00 Física
        viernes: 16:10 Taller
        """)
    }

    /// Un día con su fecha es lo que manda en una tabla de turnos: sin el número, un turno de una vez se repetía cada semana.
    func testADayIsReadWithItsDate() {
        func day(_ text: String) -> String? { PhotoReader.day(text).map { $0.date.isEmpty ? $0.name : "\($0.name) \($0.date)" } }
        for (text, expected) in [("SÁB", "sábado"), ("Lun. 8", "lunes 8"), ("8 mié", "miércoles 8"), ("Jueves 11/2", "jueves 11/2"), ("Martes 09-02-2027", "martes 9/2"),
                                 ("Lunes 9 de marzo", "lunes 9/3"), ("viernes 5 feb", "viernes 5/2")] { XCTAssertEqual(day(text), expected, text) }
        for text in ["Martina", "Do", "Lunes 10:30", "Miércoles 10:10", "Lunes con Ana", "8", "Viernes 45"] { XCTAssertNil(day(text), text) }
        XCTAssertEqual(PhotoReader.compose([piece("Lunes 8", 0.02, 0.1), piece("Ana", 0.3, 0.1), piece("Leo", 0.6, 0.1)]), "lunes 8: Ana | Leo")
        XCTAssertEqual(PhotoReader.compose([piece("Martes", 0.02, 0.1), piece("9", 0.2, 0.1), piece("Ana", 0.4, 0.1)]), "martes 9: Ana", "El número, en su propia casilla")
        XCTAssertEqual(PhotoReader.compose([piece("10/02", 0.02, 0.1), piece("Miércoles", 0.2, 0.1), piece("Ana", 0.4, 0.1)]), "miércoles 10/2: Ana")
    }

    /// Una tabla con sus casillas en orden; «\\n» es otro renglón dentro de la misma.
    private func grid(_ rows: [[String]], top: CGFloat = 0.1, pitch: CGFloat = 0.09) -> [PhotoReader.Piece] {
        rows.enumerated().flatMap { row, cells in
            cells.enumerated().flatMap { column, cell in
                cell.split(separator: "\n").enumerated().map { line, text in
                    piece(String(text), 0.02 + CGFloat(column) * 0.12, top + CGFloat(row) * pitch + CGFloat(line) * 0.035, width: 0.08)
                }
            }
        }
    }

    /// «¿De quién agendo los turnos: Ana, Leo o Pía?» se contesta con un toque, y una pregunta cualquiera sigue pidiendo palabras.
    func testAQuestionThatNamesItsAnswersIsAnsweredWithATap() {
        for (text, expected) in [
            ("¿De quién agendo los turnos: Ana, Leo o Pía Soto?", ["Ana", "Leo", "Pía Soto"]), ("Leí la tabla. ¿Cuál eres tú en la tabla: Ana u Olga?", ["Ana", "Olga"]),
            ("¿Cuándo prefieres: mañana a las 10:30 o el viernes en la tarde?", ["Mañana a las 10:30", "El viernes en la tarde"]),
            ("¿**Cuál muevo: «Comprar pan o leche» o «Yoga»?**", ["Comprar pan o leche", "Yoga"]), ("¿Para quién: Ana, Leo, o alguien más?", ["Ana", "Leo", "Alguien más"]),
            // Cuando la tabla no trae fechas, el servidor pregunta la semana con estas palabras.
            ("La foto no dice de qué semana es. ¿En qué semana agendo los turnos de Ana: esta, la próxima o todas?", ["Esta", "La próxima", "Todas"]),
            ("La foto trae 2 semanas y no dice sus fechas. ¿Desde cuándo agendo los turnos de Ana: el lunes 1, el lunes 8 o el lunes 15 de febrero?", ["El lunes 1", "El lunes 8", "El lunes 15 de febrero"]),
            ("¿Qué día te sirve: lunes, martes u otro día?", ["Lunes", "Martes"]), ("¿Cuál borro: Ana, ana o Leo?", ["Ana", "Leo"]),
        ] { XCTAssertEqual(AskedChoices.read(text), expected, text) }
        for text in ["¿De quién agendo los turnos? Dime el nombre tal como sale en la tabla.", "¿Es a las 10:30 o a las 11:00?", "¿Lo dejo así?", "Encontré esto: pan, leche o huevos.", "",
                     "¿Te ayudo con algo: ordenar la semana que viene con todas tus pruebas o dejar todo como está?", "¿Cuál: a, b, c, d, e, f, g, h o i?"] {
            XCTAssertEqual(AskedChoices.read(text), [], text)
        }
    }

    /// La falla del 01-01-2027: con los nombres a la izquierda se perdía de quién era cada turno, y el número del día.
    func testARosterKeepsWhoseEachShiftIs() {
        XCTAssertEqual(PhotoReader.compose([piece("Turnos febrero 2027", 0.3, 0.02)] + grid([
            ["Nombre", "Lun 1", "Mar 2", "Mié 3", "Jue 4"], ["Ana", "09:00-15:00", "Libre", "Tienda\n15:00-21:00", "Libre"], ["Leo", "Libre", "09:00-15:00", "Libre", "15:00-21:00"]])), """
        Turnos febrero 2027
        lunes 1: Ana: 09:00-15:00 | Leo: Libre
        martes 2: Ana: Libre | Leo: 09:00-15:00
        miércoles 3: Ana: Tienda 15:00-21:00 | Leo: Libre
        jueves 4: Ana: Libre | Leo: 15:00-21:00
        """)
        // Los días en dos filas, la explicación abajo y una letra que no se alcanzó a leer: se dice que falta.
        XCTAssertEqual(PhotoReader.compose(grid([
            ["", "L", "M", "M", "J", "V", "S", "D"], ["", "8", "9", "10", "11", "12", "13", "14"], ["Ana", "M", "T", "L", "M", "T", "M", "L"], ["Leo", "T", "", "M", "T", "M", "L", "M"]])
            + [piece("M: 08:00-14:00 T: 14:00-20:00", 0.02, 0.6, width: 0.5)]), """
        lunes 8: Ana: M | Leo: T
        martes 9: Ana: T | Leo: ?
        miércoles 10: Ana: L | Leo: M
        jueves 11: Ana: M | Leo: T
        viernes 12: Ana: T | Leo: M
        sábado 13: Ana: M | Leo: L
        domingo 14: Ana: L | Leo: M
        M: 08:00-14:00 T: 14:00-20:00
        """)
        // Con varias casillas vacías, vacío es libre: no se pregunta por ellas.
        XCTAssertEqual(PhotoReader.compose(grid([["", "Lunes", "Martes", "Miércoles"], ["Ana", "9-15", "", ""], ["Leo", "", "9-15", "9-15"]])), """
        lunes: Ana: 9-15
        martes: Leo: 9-15
        miércoles: Leo: 9-15
        """)
    }

    /// La tabla de la tienda, con dos renglones en una casilla y una explicación abajo.
    private var roster: [PhotoReader.Piece] {
        [piece("Turnos febrero 2027", 0.3, 0.03, width: 0.3)] + grid([["Nombre", "Lun 1", "Mar 2", "Mié 3", "Jue 4", "Vie 5", "Sáb 6", "Dom 7"], ["Ana", "9-15", "Libre", "15-21", "9-15", "Libre", "10-14", "Libre"],
            ["Leo", "15-21", "9-15", "Libre", "Tienda\n15-21", "9-15", "Libre", "10-14"], ["Pía", "Libre", "15-21", "9-15", "Libre", "15-21", "Libre", "Libre"]])
            + [piece("Los cambios se avisan a Inés.", 0.02, 0.62, width: 0.4)]
    }

    /// Dos semanas en la misma hoja: cada una queda con sus fechas, también si las personas se repiten.
    func testTwoWeeksOnOneSheetKeepTheirDates() {
        let days = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes"], first = [["Ana", "9-15", "Libre", "9-15", "9-15", "Libre"], ["Leo", "15-21", "9-15", "Libre", "15-21", "9-15"]]
        let second = [["Ana", "Libre", "15-21", "15-21", "Libre", "15-21"], ["Leo", "9-15", "Libre", "9-15", "9-15", "Libre"]]
        func lines(_ table: [[String]], _ from: Int?) -> String {
            days.enumerated().map { index, day in "\(day.lowercased())\(from.map { " \($0 + index)" } ?? ""): Ana: \(table[0][index + 1]) | Leo: \(table[1][index + 1])" }.joined(separator: "\n")
        }
        func lower(_ pieces: [PhotoReader.Piece]) -> [PhotoReader.Piece] { pieces.map { .init(text: $0.text, box: $0.box.offsetBy(dx: 0, dy: 0.45)) } }
        // Cada tabla con su título, y una nota al final.
        let titled = [piece("Semana del 1 al 5", 0.02, 0.04, width: 0.3)] + grid([["Nombre"] + days] + first) + lower([piece("Semana del 8 al 12", 0.02, 0.04, width: 0.3)] + grid([["Nombre"] + days] + second)) + [piece("Cambios con Inés", 0.02, 0.9, width: 0.3)]
        XCTAssertEqual(PhotoReader.compose(titled), "Semana del 1 al 5\n\(lines(first, nil))\nSemana del 8 al 12\n\(lines(second, nil))\nCambios con Inés")
        // Los días una sola vez, y las mismas personas bajo cada fila de números.
        func numbers(_ from: Int) -> [String] { [""] + (0..<5).map { String(from + $0) } }
        XCTAssertEqual(PhotoReader.compose(grid([["Nombre"] + days, numbers(1)] + first + [numbers(8)] + second)), "\(lines(first, 1))\n\(lines(second, 8))")
    }

    /// «Total» no es un día, el cargo va con su nombre, y nombre y apellido en dos renglones son una persona.
    func testWhatIsNotAShiftStaysOut() {
        XCTAssertEqual(PhotoReader.compose(grid([["Nombre", "Cargo", "Lun", "Mar", "Mié", "Total"], ["Ana", "Caja", "9-15", "Libre", "9-15", "12 hrs"], ["Leo", "Bodega", "Libre", "9-15", "Libre", "6 hrs"]])), """
        Ana: Caja
        Leo: Bodega
        lunes: Ana: 9-15 | Leo: Libre
        martes: Ana: Libre | Leo: 9-15
        miércoles: Ana: 9-15 | Leo: Libre
        """)
        let head = [piece("Lunes", 0.25, 0.1), piece("Martes", 0.5, 0.1), piece("Miércoles", 0.75, 0.1)]
        let names = [piece("Ana", 0.02, 0.2), piece("Pérez", 0.02, 0.235), piece("Leo", 0.02, 0.32), piece("Rojas", 0.02, 0.355)]
        let cells = ["9-15", "Libre", "9-15"].enumerated().map { piece($1, 0.25 * CGFloat($0 + 1), 0.217) } + ["Libre", "9-15", "Libre"].enumerated().map { piece($1, 0.25 * CGFloat($0 + 1), 0.337) }
        XCTAssertEqual(PhotoReader.compose(head + names + cells), """
        lunes: Ana Pérez: 9-15 | Leo Rojas: Libre
        martes: Ana Pérez: Libre | Leo Rojas: 9-15
        miércoles: Ana Pérez: 9-15 | Leo Rojas: Libre
        """)
    }

    /// A mano nadie toma una foto derecha: con dos grados las filas ya se mezclaban, y con uno se perdía el lunes.
    func testATiltedPhotoReadsTheSame() {
        let size = CGSize(width: 1200, height: 900), straight = PhotoReader.compose(roster)
        XCTAssertTrue(straight.contains("jueves 4: Ana: 9-15 | Leo: Tienda 15-21 | Pía: Libre"), straight)
        for (degrees, far) in [(0.0, 0.0), (1, 0), (-2, 0), (3, 0), (-4, 0), (1.5, 0.1), (-2, 0.08)] {
            let angle = degrees * .pi / 180
            let tilted = roster.map { piece -> PhotoReader.Piece in
                // Como si la hoja se alejara hacia arriba, y después girada sobre su centro.
                let x = (piece.box.midX - 0.5) * size.width, y = (piece.box.midY - 0.5) * size.height, scale = 1 + far * (y / size.height)
                let (wide, tall) = (x * scale, y * scale), (turned, lowered) = (wide * cos(angle) - tall * sin(angle), wide * sin(angle) + tall * cos(angle))
                return PhotoReader.Piece(text: piece.text, box: CGRect(x: turned / size.width + 0.5 - piece.box.width / 2, y: lowered / size.height + 0.5 - piece.box.height / 2, width: piece.box.width, height: piece.box.height))
            }
            XCTAssertEqual(PhotoReader.compose(PhotoReader.straightened(tilted, in: size)), straight, "\(degrees)° y \(far)")
        }
        // Una invitación, con un renglón debajo de otro, queda como está.
        let invitation = ["Cumpleaños de Sofía", "Sábado 9", "16:00", "En el parque", "Trae torta", "¡Te espero!"].enumerated().map { piece($1, 0.2, 0.1 + CGFloat($0) * 0.12, width: 0.3) }
        XCTAssertEqual(PhotoReader.compose(PhotoReader.straightened(invitation, in: size)), PhotoReader.compose(invitation))
    }

    /// Cuando las casillas están muy juntas, el iPhone las lee como una sola: cada una vuelve a su día, y el nombre, a su fila.
    func testCellsReadTogetherGoBackToTheirDay() {
        let expected = """
        lunes 1: Ana: 9:00-15:00 | Leo: 15:00-21:00 | Pía Soto: Libre
        martes 2: Ana: Libre | Leo: 9:00-15:00 | Pía Soto: Tienda 15-21
        miércoles 3: Ana: 15:00-21:00 | Leo: Libre | Pía Soto: Bodega 9-15
        """
        func table(_ head: [PhotoReader.Piece], _ ana: [PhotoReader.Piece], _ leo: [PhotoReader.Piece], _ pia: [PhotoReader.Piece]) -> String { PhotoReader.compose(head + ana + leo + pia) }
        let head = [piece("Lun 1", 0.25, 0.1), piece("Mar 2", 0.5, 0.1), piece("Mié 3", 0.75, 0.1)]
        XCTAssertEqual(table(head, [piece("Ana", 0.02, 0.2), piece("9:00-15:00 Libre", 0.22, 0.2, width: 0.33), piece("15:00-21:00", 0.72, 0.2, width: 0.2)],
                             [piece("Leo", 0.02, 0.3), piece("15:00-21:00 9:00-15:00 Libre", 0.22, 0.3, width: 0.6)],
                             [piece("Pía Soto", 0.02, 0.4, width: 0.12), piece("Libre Tienda 15-21 Bodega 9-15", 0.25, 0.4, width: 0.68)]), expected)
        // El encabezado de una vez, y el nombre pegado a su primera casilla.
        XCTAssertEqual(table([piece("Lun 1 Mar 2 Mié 3", 0.25, 0.1, width: 0.6)], [piece("Ana 9:00-15:00", 0.02, 0.2, width: 0.42), piece("Libre", 0.5, 0.2), piece("15:00-21:00", 0.72, 0.2, width: 0.2)],
                             [piece("Leo", 0.02, 0.3), piece("15:00-21:00", 0.22, 0.3, width: 0.2), piece("9:00 - 15:00 Libre", 0.47, 0.3, width: 0.38)],
                             [piece("Pía Soto", 0.02, 0.4, width: 0.12), piece("Libre", 0.25, 0.4), piece("Tienda 15-21", 0.45, 0.4, width: 0.18), piece("Bodega 9-15", 0.7, 0.4, width: 0.2)])
            .replacingOccurrences(of: "9:00 - 15:00", with: "9:00-15:00"), expected)
    }

    /// Un día que no se leyó en el encabezado deja su hueco: sin él, esos turnos caían en el día de al lado.
    func testADayThatWasNotReadIsKnownByItsGap() {
        let whole = PhotoReader.compose(roster)
        for missing in ["Mié 3", "Dom 7"] { XCTAssertEqual(PhotoReader.compose(roster.filter { $0.text != missing }), whole, missing) }
        let initials = grid([["", "L", "M", "M", "J", "V", "S", "D"], ["", "8", "9", "10", "11", "12", "13", "14"], ["Ana", "9-15", "15-21", "Libre", "9-15", "15-21", "Libre", "Libre"],
                             ["Leo", "15-21", "9-15", "9-15", "Libre", "9-15", "10-14", "Libre"]])
        let read = PhotoReader.compose(initials)
        XCTAssertTrue(read.hasPrefix("lunes 8: Ana: 9-15 | Leo: 15-21\nmartes 9: Ana: 15-21 | Leo: 9-15\n"), read)
        XCTAssertEqual(PhotoReader.compose(initials.filter { $0.text != "J" }), read)
        XCTAssertEqual(PhotoReader.compose(initials.filter { $0.text != "D" }), read)
        // Un taller de lunes, miércoles y viernes no tiene huecos.
        XCTAssertEqual(PhotoReader.compose(grid([["Hora", "Lunes", "Miércoles", "Viernes"], ["08:30", "Cálculo", "Física", "Química"]])), "lunes: 08:30 Cálculo\nmiércoles: 08:30 Física\nviernes: 08:30 Química")
    }

    /// Un mes en la pared: cada casilla con su número, aunque uno no se alcance a leer.
    func testAMonthOnTheWallIsWrittenByDate() {
        XCTAssertEqual(PhotoReader.compose([piece("SEPTIEMBRE 2027", 0.3, 0.02)] + grid([
            ["LUN", "MAR", "MIÉ", "JUE", "VIE", "SÁB", "DOM"], ["", "", "1\nAna 9-15", "2\nLeo 9-15", "3\nAna 9-15", "4", "5"],
            ["6\nLeo 9-15", "7\nAna 9-15", "Leo 9-15", "9\nAna 9-15\nLeo 15-21", "10 Leo", "11", "12"]], pitch: 0.2)), """
        SEPTIEMBRE 2027
        miércoles 1: Ana 9-15
        jueves 2: Leo 9-15
        viernes 3: Ana 9-15
        lunes 6: Leo 9-15
        martes 7: Ana 9-15
        miércoles 8: Leo 9-15
        jueves 9: Ana 9-15 | Leo 15-21
        viernes 10: Leo
        """)
    }

    func testAPictureIsReadInThePhone() async throws {
        let image = try XCTUnwrap(PhotoReader.image(from: try XCTUnwrap(PhotoReader.sample())))
        let text = try await PhotoReader.read(image)
        XCTAssertTrue(text.contains("Sofía"), text)
        XCTAssertTrue(text.contains("16:00"), text)
        XCTAssertNil(PhotoReader.image(from: Data("no es una foto".utf8)))
    }

    // MARK: Pedidos desde fuera

    func testAnAskFromSiriIsAnsweredOnceAndNotTooLate() async throws {
        let inbox = FocusAskInbox()
        inbox.receive(.say("Mañana tengo dentista a las 10"), at: date(10, 9))
        XCTAssertEqual(inbox.take(now: date(10, 9, 1)), .say("Mañana tengo dentista a las 10"))
        XCTAssertNil(inbox.take(now: date(10, 9, 1)))
        inbox.receive(.listen, at: date(10, 9))
        XCTAssertNil(inbox.take(now: date(10, 9, 30)), "Esperó demasiado: ya no viene al caso")
        XCTAssertNil(inbox.pending)

        _ = try await TellFocusIntent(message: "  Comprar pan ").perform()
        XCTAssertEqual(FocusAskInbox.shared.take(), .say("Comprar pan"))
        _ = try await TellFocusIntent(message: "  ").perform()
        XCTAssertEqual(FocusAskInbox.shared.take(), .listen)
        _ = try await TalkToFocusIntent().perform()
        XCTAssertEqual(FocusAskInbox.shared.take(), .listen)
    }

    func testAnAskClearsTheWay() {
        let nav = NavigationCoordinator()
        nav.showSettings = true
        nav.answer(.say("Hola"))
        XCTAssertFalse(nav.showSettings)
        XCTAssertEqual(nav.selectedTab, .nova)
        XCTAssertEqual(nav.pendingRequest, "Hola")
        nav.answer(.listen)
        XCTAssertEqual(nav.selectedTab, .miDia)
        XCTAssertTrue(nav.pendingDictation)
    }

    private func event(_ title: String, _ start: Date, _ end: Date? = nil) -> WidgetSnapshot.Event {
        .init(id: UUID(), title: title, start: start, end: end, kind: "evento", pointInTime: end == nil, tint: nil)
    }

    private func spoken(_ events: [WidgetSnapshot.Event], tasks: [String] = [], at now: Date) -> String {
        let tasks = tasks.map { WidgetSnapshot.Task(id: UUID(), title: $0, due: nil, dueAt: nil, priority: 1, today: true, linkedEvent: nil) }
        return SpokenDay.text(WidgetSnapshot(owner: "a", generatedAt: now, events: events, tasks: tasks, name: nil), now: now, calendar: calendar)
    }

    func testTheDayIsToldOutLoud() {
        XCTAssertEqual(SpokenDay.text(nil, now: date(10)), "Abre Focus una vez para que pueda leer tu día.")
        XCTAssertEqual(spoken([], at: date(10, 9)), "No te queda nada para hoy.")
        XCTAssertEqual(spoken([event("Dentista", date(10, 13), date(10, 14))], at: date(10, 9)), "Hoy te queda Dentista a las 13:00.")
        XCTAssertEqual(spoken([event("Reunión", date(10, 9), date(10, 11)), event("Fútbol", date(10, 21), date(10, 22)), event("Ingeniería", date(10, 21, 30), date(10, 23))],
                              tasks: ["Comprar pan"], at: date(10, 10)),
                       "Ahora tienes Reunión, hasta las 11:00. Después te quedan Fútbol a las 21:00 e Ingeniería a las 21:30. Además, tienes una tarea: Comprar pan.")
        XCTAssertEqual(spoken([event("Clases", date(11, 1, 15), date(11, 2))], tasks: ["Leer", "Hielo"], at: date(10, 22)),
                       "No te queda nada en la agenda, pero tienes 2 tareas: Hielo y Leer. Mañana partes con Clases a la 1:15.")
        var twelve = calendar
        twelve.locale = Locale(identifier: "es_CL")
        let late = WidgetSnapshot(owner: "a", generatedAt: date(10, 9), events: [event("Fútbol", date(10, 21), date(10, 22))], tasks: [], name: nil)
        XCTAssertFalse(SpokenDay.text(late, now: date(10, 9), calendar: twelve).hasSuffix(".."), "«p. m.» ya trae su punto")
        let many = (10...17).map { event("Bloque \($0)", date(10, $0), date(10, $0, 30)) }
        XCTAssertTrue(spoken(many, at: date(10, 9)).hasSuffix("Bloque 14 a las 14:00 y 3 más."), spoken(many, at: date(10, 9)))
    }

    // MARK: Novedades

    func testTheNewsMentionTheConnectionsOnlyToWhoMissedThem() {
        XCTAssertTrue(WhatsNew.includesConnections(seen: 0))
        XCTAssertFalse(WhatsNew.includesConnections(seen: 63))
        XCTAssertTrue(WhatsNew.isPending(seen: 63))
        XCTAssertFalse(WhatsNewView.pages(seen: 63).contains { if case .connect = $0 { true } else { false } })
        XCTAssertEqual(WhatsNewView.pages(seen: 0, connectors: [.todoist]).last, .connect([.todoist]), "Van al final")
    }

    /// Cada actualización cuenta lo suyo (pedido del dueño, 24-12-2026): sin su entrada, esta build no sale.
    func testEveryBuildTellsWhatChanged() {
        XCTAssertEqual(String(WhatsNew.current), Bundle.main.infoDictionary?["CFBundleVersion"] as? String, "Falta la entrada de esta build en WhatsNew.releases")
        XCTAssertEqual(WhatsNew.releases.map(\.build), WhatsNew.releases.map(\.build).sorted(by: >))
        let features = WhatsNew.releases.flatMap(\.features)
        XCTAssertEqual(Set(features).count, features.count, "Cada novedad se cuenta una vez")
        XCTAssertTrue(WhatsNew.releases.allSatisfy { !$0.features.isEmpty || $0.note != nil })
        // Las notas se juntan en una página: seis de tres frases eran un muro de texto.
        for release in WhatsNew.releases { XCTAssertLessThanOrEqual(release.note?.count ?? 0, 130, "La nota de la \(release.build) es muy larga") }
        // Todas tienen su ejemplo, y dice qué tocar.
        XCTAssertTrue(features.allSatisfy { !$0.hint.isEmpty && !$0.symbol.isEmpty && $0.title.count <= 40 })
    }

    /// Quien se saltó versiones ve todo lo que se perdió, cada cosa en su página (pedido del dueño, 25-12-2026).
    func testWhoSkippedUpdatesSeesEverythingTheyMissed() {
        func missed(_ build: Int) -> [WhatsNew.Feature] { WhatsNew.releases.filter { $0.build > build }.flatMap(\.features) }
        XCTAssertEqual(missed(77).suffix(8), [.modes, .errands, .desk, .birthdays, .topics, .opinions, .research, .bar])
        XCTAssertFalse(missed(78).contains(.bar))
        for build in [0, 63, 74, 76, 77, 78, 82, 88, 93] {
            let shown = missed(build), pages = WhatsNewView.pages(seen: build)
            XCTAssertEqual(WhatsNew.features(since: build), shown, "\(build)")
            XCTAssertEqual(Array(pages.prefix(shown.count)), shown.map(WhatsNewView.Page.feature), "Ninguna se queda sin su página: \(build)")
            let notes = WhatsNew.releases.filter { $0.build > build && !$0.isAside }.compactMap(\.note)
            XCTAssertEqual(WhatsNew.notes(since: build), notes, "\(build)")
            XCTAssertEqual(Array(pages.dropFirst(shown.count)), notes.isEmpty ? [] : [.more(Array(notes.prefix(3)), others: notes.count > 3)], "Lo que se corrigió va junto, al final, y solo lo último: \(build)")
        }
        // La 76 es la que tienen los que prueban: guardó las novedades de la 63.
        XCTAssertEqual(WhatsNew.features(since: 63), WhatsNew.features)
        XCTAssertGreaterThanOrEqual(WhatsNew.features(since: 76).count, 14)
        XCTAssertTrue(WhatsNew.features(since: WhatsNew.current).isEmpty)
        XCTAssertFalse(WhatsNew.isPending(seen: WhatsNew.current))
        XCTAssertTrue(WhatsNewView.pages(seen: WhatsNew.current).isEmpty)
    }

    /// La nota que habla de las novedades mismas sale solo si no hay nada más que contar.
    func testAnUpdateAlwaysHasSomethingToShow() throws {
        let aside = try XCTUnwrap(WhatsNew.releases.first(where: \.isAside))
        XCTAssertFalse(WhatsNew.notes(since: 88).contains(try XCTUnwrap(aside.note)))
        for release in WhatsNew.releases { XCTAssertFalse(WhatsNewView.pages(seen: release.build - 1).isEmpty, "\(release.build)") }
    }
}
