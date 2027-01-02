import Foundation
import ImageIO
import UIKit
import Vision

/// El texto de una foto, dentro de un mensaje. La foto no sale del iPhone ni se guarda: a la IA
/// va solo lo que se leyó en ella, después de esta marca (la misma que busca el servidor).
enum PhotoNote {
    static let mark = "Texto de la foto:"
    /// Un mes de turnos de doce personas. Deja espacio para lo que la persona agregue, dentro del máximo de un mensaje.
    static let limit = 7_000

    static func message(text: String, note: String = "") -> String {
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return (note.isEmpty ? "" : "\(note)\n\n") + "\(mark)\n\(text)"
    }

    /// Lo que escribió la persona y lo que decía la foto. `nil`: es un mensaje cualquiera.
    static func parse(_ message: String) -> (note: String, text: String)? {
        guard let range = message.range(of: mark) else { return nil }
        func trimmed(_ part: Substring) -> String { part.trimmingCharacters(in: .whitespacesAndNewlines) }
        return (trimmed(message[..<range.lowerBound]), trimmed(message[range.upperBound...]))
    }

    static func shortened(_ text: String) -> String {
        guard text.utf16.count > limit else { return text }
        var kept = "", used = 0
        for line in text.components(separatedBy: "\n") {
            used += line.utf16.count + 1
            guard used <= limit else { break }
            kept += (kept.isEmpty ? "" : "\n") + line
        }
        return kept
    }
}

/// Lee en el iPhone lo que dice una foto.
enum PhotoReader {
    /// Un trozo de texto y dónde está, de 0 a 1, con el origen arriba a la izquierda.
    struct Piece: Equatable {
        var text: String
        var box: CGRect
    }

    enum Failure: Error { case unreadable }

    /// Más grande no se lee mejor y ocupa mucha memoria.
    private static let maxPixels = 3_000

    /// Derecha y de un tamaño razonable, sin cargar entera la foto original.
    static func image(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels] as CFDictionary)
    }

    static func read(_ image: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["es-ES", "en-US"]
            #if targetEnvironment(simulator)
            // El simulador no tiene el chip que usa el modelo grande.
            request.usesCPUOnly = true
            #endif
            try VNImageRequestHandler(cgImage: image).perform([request])
            let pieces = (request.results ?? []).compactMap { found -> Piece? in
                guard let text = found.topCandidates(1).first?.string else { return nil }
                let box = found.boundingBox
                return Piece(text: text, box: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
            }
            return PhotoNote.shortened(compose(straightened(pieces, in: CGSize(width: image.width, height: image.height))))
        }.value
    }

    // MARK: Enderezar

    /// Una foto a mano sale torcida, y a los dos grados cada fila de una tabla ya se mezcla con la de al lado. Vision dice bien dónde está cada palabra, pero no su
    /// inclinación: se busca con cuál quedan en fila, y después en columna. También si la hoja se aleja hacia un lado. En píxeles, sin volver a leer la foto.
    static func straightened(_ pieces: [Piece], in size: CGSize) -> [Piece] {
        let heights = pieces.map { $0.box.height * size.height }.sorted()
        guard pieces.count >= 6, size.width > 0, size.height > 0, let usual = heights.dropFirst(heights.count / 2).first, usual > 0 else { return pieces }
        // Desde el centro de la foto, y todo medido con su ancho.
        let middles = pieces.map { CGPoint(x: $0.box.midX - 0.5, y: ($0.box.midY - 0.5) * size.height / size.width) }, near = usual / size.width
        let down = lean(middles.map { ($0.y, $0.x) }, around: 0, by: 0.1, near: near * 0.5)
        let level = middles.map { $0.y - (down.same + down.more * $0.y) * $0.x }
        // Las columnas van derechas por el borde izquierdo o por el centro: manda lo que quede más en orden.
        let sides = [middles.map(\.x), zip(middles, pieces).map { $0.x - $1.box.width / 2 }].map { across in
            lean(zip(across, level).map { ($0, $1) }, around: -down.same, by: 0.06, near: near * 0.6)
        }
        guard let side = sides.max(by: { $0.order < $1.order }) else { return pieces }
        return pieces.indices.map { index in
            let box = pieces[index].box, x = middles[index].x - (side.same + side.more * middles[index].x) * level[index] + 0.5, y = level[index] * size.width / size.height + 0.5
            return Piece(text: pieces[index].text, box: CGRect(x: x - box.width / 2, y: y - box.height / 2, width: box.width, height: box.height))
        }
    }

    /// Cuánto se corre cada palabra por cada paso al otro lado: lo mismo en toda la foto (`same`) y lo que cambia de una punta a la otra (`more`).
    private static func lean(_ spots: [(place: CGFloat, across: CGFloat)], around: CGFloat, by reach: CGFloat, near: CGFloat) -> (same: CGFloat, more: CGFloat, order: CGFloat) {
        func order(_ same: CGFloat, _ more: CGFloat) -> CGFloat {
            let places = spots.map { $0.place - (same + more * $0.place) * $0.across }.sorted()
            var total: CGFloat = 0
            for index in places.indices {
                for next in places.indices[(index + 1)...] {
                    let gap = places[next] - places[index]
                    guard gap < near else { break }
                    total += 1 - gap / near
                }
            }
            // Si da lo mismo, derecha.
            return total * (1 - abs(same - around) * 0.3 - abs(more) * 0.3)
        }
        var best = (same: around, more: CGFloat(0), order: order(around, 0)), step = reach / 20, wide = 20, deep = 6
        for _ in 0..<4 {
            let from = best
            for i in -wide...wide {
                for j in -deep...deep {
                    let same = from.same + CGFloat(i) * step, more = from.more + CGFloat(j) * step * 6, found = order(same, more)
                    if found > best.order + 0.0001 { best = (same, more, found) }
                }
            }
            (step, wide, deep) = (step / 4, 5, 5)
        }
        return best
    }

    // MARK: Ordenar lo leído

    private static let days = ["lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo"]
    private static let names = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]
    private static let months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]

    private static func words(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// Un día y su fecha, si eso es todo lo que dice: «LUNES», «Lun. 8», «8 mié», «Jueves 11/2» o «Jueves 11 de febrero».
    static func day(_ text: String) -> (name: String, date: String)? {
        guard !hasClock(text) else { return nil }
        var name: String?, number: Int?, month: Int?
        for word in words(text) {
            if let value = Int(word) {
                if number == nil, (1...31).contains(value) { number = value }
                else if number != nil, month == nil, (1...12).contains(value) { month = value }
                else if value < 2_020 || value > 2_100 { return nil }
            } else if name == nil, word.count >= 3, let index = days.firstIndex(where: { $0 == word || (word.count <= 4 && $0.hasPrefix(word)) }) {
                name = names[index]
            } else if number != nil, month == nil, word.count >= 3, let index = months.firstIndex(where: { $0.hasPrefix(word) }) {
                month = index + 1
            } else if word != "de", word != "del" { return nil }
        }
        return name.map { ($0, [number, month].compactMap { $0.map(String.init) }.joined(separator: "/")) }
    }

    /// Los trozos que están a la misma altura, de izquierda a derecha.
    static func rows(_ pieces: [Piece]) -> [[Piece]] {
        var rows: [[Piece]] = []
        for piece in pieces.sorted(by: { $0.box.midY < $1.box.midY }) {
            if let first = rows.last?.first, abs(first.box.midY - piece.box.midY) < min(first.box.height, piece.box.height) * 0.6 {
                rows[rows.count - 1].append(piece)
            } else { rows.append([piece]) }
        }
        return rows.map { $0.sorted { $0.box.minX < $1.box.minX } }
    }

    /// El texto en el orden en que se lee. Una tabla con los días arriba se escribe día por día: leída fila por fila, la IA no sabría qué clase
    /// es de qué día, ni de quién es cada turno.
    static func compose(_ pieces: [Piece]) -> String {
        let rows = rows(pieces.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty })
        // Dos semanas en la misma hoja son dos tablas, cada una con sus días.
        let heads = rows.indices.compactMap { index in header(rows[index]).map { (index, $0) } }
        guard let top = heads.first?.0 else { return rows.map(line).joined(separator: "\n") }
        let ends = heads.dropFirst().map(\.0) + [rows.count]
        return (rows[..<top].map(line) + zip(heads, ends).flatMap { head, end in table(head.1, below: Array(rows[(head.0 + 1)..<end])) }).joined(separator: "\n")
    }

    /// Una fila. Si parte con el día («Lunes 8 | 08:30 | Ana»), queda como «lunes 8: 08:30 | Ana».
    private static func line(_ row: [Piece]) -> String {
        func said(_ count: Int) -> String? {
            guard row.count > count, let day = day(row.prefix(count).map(\.text).joined(separator: " ")), count == 1 || !day.date.isEmpty else { return nil }
            return Column(day: day.name, date: day.date, x: 0).label + ": " + row.dropFirst(count).map(\.text).joined(separator: " | ")
        }
        // El día y su número van a veces en dos casillas.
        return (row.count > 2 && day(row[0].text)?.date.isEmpty != false ? said(2) : nil) ?? said(1) ?? row.map(\.text).joined(separator: " | ")
    }

    // MARK: Una tabla con los días arriba

    private struct Column {
        let day: String
        var date: String
        let x: CGFloat
        var label: String { date.isEmpty ? day : "\(day) \(date)" }
    }

    /// Lo que encabeza una tabla: sus días y, aparte, las columnas que no son de un día («Total», «Firma»).
    private struct Header {
        var columns: [Column]
        let others: [CGFloat]
    }

    private static func header(_ row: [Piece]) -> Header? {
        let row = row.flatMap(headings)
        guard let columns = columns(row), let first = columns.first else { return nil }
        return Header(columns: columns, others: row.map(\.box.midX).filter { x in x > first.x && !columns.contains { $0.x == x } })
    }

    /// «Lunes | Martes…», «Lun 1 | Mar 2…» o «L | M | M | J…»: qué día encabeza cada columna y dónde está.
    private static func columns(_ row: [Piece]) -> [Column]? {
        let named = row.compactMap { piece in day(piece.text).map { Column(day: $0.name, date: $0.date, x: piece.box.midX) } }
        if Set(named.map(\.day)).count >= 3 { return named }
        // Las iniciales solo se entienden juntas y en orden. Si una no se leyó, el hueco que deja dice cuál era.
        let short = row.compactMap { piece -> (text: String, x: CGFloat)? in
            let words = words(piece.text)
            return words.count == 1 && words[0].count <= 2 && Int(words[0]) == nil ? (words[0], piece.box.midX) : nil
        }
        guard short.count >= 5, row.count - short.count <= 3, let gap = zip(short.dropFirst(), short).map({ $0.x - $1.x }).min(), gap > 0 else { return nil }
        let steps = short.map { Int((($0.x - short[0].x) / gap).rounded()) }
        guard steps.last ?? 7 <= 6, let first = (0..<7).first(where: { first in
            zip(short, steps).allSatisfy { days[(first + $1) % 7].hasPrefix($0.text) || $0.text == "x" && (first + $1) % 7 == 2 }
        }) else { return nil }
        return zip(short, steps).map { Column(day: names[(first + $1) % 7], date: "", x: $0.x) }
    }

    /// Un día que no se alcanzó a leer en el encabezado deja su hueco entre dos: sin él, sus turnos caían en el día de al lado.
    private static func filled(_ head: Header, below rows: [[Piece]]) -> [Column] {
        let columns = head.columns
        func step(_ from: Column, _ to: Column) -> Int { ((names.firstIndex(of: to.day) ?? 0) - (names.firstIndex(of: from.day) ?? 0) + 7) % 7 }
        func next(_ column: Column, x: CGFloat) -> Column {
            // «1/2» sigue en «2/2». El último día de un mes no se sabe cuál es sin el año: queda sin fecha.
            let date = column.date.split(separator: "/").map(String.init), number = date.first.flatMap(Int.init).map { $0 + 1 }
            return Column(day: names[((names.firstIndex(of: column.day) ?? 0) + 1) % 7], date: number.map { $0 > 28 ? "" : ([String($0)] + date.dropFirst()).joined(separator: "/") } ?? "", x: x)
        }
        let pairs = zip(columns, columns.dropFirst())
        guard let pitch = pairs.filter({ step($0, $1) == 1 }).map({ $1.x - $0.x }).min(), pitch > 0 else { return columns }
        var all = Array(columns.prefix(1))
        for (from, to) in pairs {
            let missing = step(from, to) - 1, each = (to.x - from.x) / CGFloat(missing + 1)
            if missing > 0, abs(each - pitch) < pitch * 0.3 { for _ in 0..<missing { all.append(next(all[all.count - 1], x: all[all.count - 1].x + each)) } }
            all.append(to)
        }
        // El último, si debajo hay algo donde iría.
        if let last = all.last, all.count < 7, step(last, all[0]) != 1, head.others.allSatisfy({ $0 < last.x }),
           rows.filter({ $0.contains { abs($0.box.midX - last.x - pitch) < pitch * 0.35 } }).count >= 2 { all.append(next(last, x: last.x + pitch)) }
        return all
    }

    /// Cada palabra y dónde está, según las letras que lleva el trozo: Vision inventa el espacio entre dos. «9:00 a 15:00» es una sola.
    private static func wordsIn(_ piece: Piece) -> [Piece] {
        let total = CGFloat(max(piece.text.count, 1))
        return piece.text.matches(of: /\d{1,2}(?:[:.]\d{2})?\s*(?:[-–—]|a)\s*\d{1,2}(?:[:.]\d{2})?(?!\S)|\S+/).map { word in
            let start = CGFloat(piece.text.distance(from: piece.text.startIndex, to: word.range.lowerBound)) / total
            return Piece(text: String(word.output), box: CGRect(x: piece.box.minX + piece.box.width * start, y: piece.box.minY,
                                                                width: piece.box.width * CGFloat(word.output.count) / total, height: piece.box.height))
        }
    }

    private static func joined(_ words: [Piece]) -> Piece {
        Piece(text: words.map(\.text).joined(separator: " "), box: words.dropFirst().reduce(words[0].box) { $0.union($1.box) })
    }

    /// «Lun 4 Mar 5 Mié 6» leído de una vez son tres encabezados, y «L M M J» son cuatro.
    private static func headings(_ piece: Piece) -> [Piece] {
        let words = wordsIn(piece)
        guard words.count > 1, day(piece.text) == nil else { return [piece] }
        if words.count > 2, words.allSatisfy({ $0.text.count <= 2 && $0.text.allSatisfy(\.isLetter) }) { return words }
        let groups = words.reduce(into: [[Piece]]()) { groups, word in
            if groups.isEmpty || day(word.text) != nil { groups.append([word]) } else { groups[groups.count - 1].append(word) }
        }.map(joined)
        return groups.count > 1 && groups.allSatisfy { day($0.text) != nil } ? groups : [piece]
    }

    /// Dos casillas muy juntas se leen como una («15:00-21:00 Libre»), y a veces el nombre con la primera: cada una vuelve a su columna.
    private static func apart(_ piece: Piece, _ columns: [Column], width: CGFloat, left: CGFloat) -> [Piece] {
        let words = wordsIn(piece), takesTheName = piece.box.minX < left && piece.box.maxX > left + width * 0.5
        guard words.count > 1, piece.box.width > width || takesTheName else { return [piece] }
        func isOff(_ word: Piece) -> Bool { word.text.range(of: #"^(?:libre\w?|descanso|franco|feriado|off|[-–—])$"#, options: [.regularExpression, .caseInsensitive]) != nil }
        func hasHours(_ word: Piece) -> Bool { word.text.range(of: #"^\d{1,2}(?:[:.]\d{2})?\s*(?:[-–—]|a)\s*\d"#, options: .regularExpression) != nil }
        let name = takesTheName ? Array(words.prefix { $0.box.midX < left && !hasHours($0) }) : [], inside = Array(words.dropFirst(name.count))
        guard let first = inside.first(where: { !isOff($0) }) ?? inside.first else { return [piece] }
        // Una casilla termina con su hora («Tienda 9-15») o parte con ella («9-15 Tienda»). Sin horas, cada palabra es la suya.
        let leads = hasHours(first), timed = inside.contains(where: hasHours)
        // «Los cambios se avisan a Inés» y «M: 08:00-14:00 T: 14:00-20:00» van bajo la tabla y no son de nadie.
        if takesTheName, name.isEmpty || name.contains(where: { $0.text.contains(":") }) || !timed && !inside.contains(where: isOff) && !inside.allSatisfy({ $0.text.count <= 2 }) { return [piece] }
        var cells: [[Piece]] = [], isClosed = true
        for word in inside {
            if isClosed || isOff(word) || leads && hasHours(word) { cells.append([word]) } else { cells[cells.count - 1].append(word) }
            isClosed = isOff(word) || !timed || !leads && hasHours(word)
        }
        // Las que se leyeron juntas son vecinas: van una por columna, desde la que mejor calza.
        let parts = cells.map(joined)
        guard parts.count <= columns.count, parts.count > 1 || !name.isEmpty else { return [piece] }
        func miss(_ start: Int) -> CGFloat { parts.enumerated().map { abs($1.box.midX - columns[start + $0].x) }.reduce(0, +) }
        let start = (0...(columns.count - parts.count)).min { miss($0) < miss($1) } ?? 0
        // Sueltas y sin hora, dos palabras pueden ser de la misma casilla: se quedan donde están.
        let fits = timed || miss(start) < CGFloat(parts.count) * width * 0.35
        return (name.isEmpty ? [] : [joined(name)]) + parts.enumerated().map { index, part in
            fits ? Piece(text: part.text, box: CGRect(x: columns[start + index].x - part.box.width / 2, y: part.box.minY, width: part.box.width, height: part.box.height)) : part
        }
    }

    private static func table(_ head: Header, below read: [[Piece]]) -> [String] {
        var columns = filled(head, below: read)
        let width = zip(columns.dropFirst(), columns).map { $0.x - $1.x }.min() ?? 0.2
        let left = (columns.first?.x ?? 0) - width / 2
        func place(_ piece: Piece) -> Int { columns.indices.min { abs(columns[$0].x - piece.box.midX) < abs(columns[$1].x - piece.box.midX) } ?? 0 }
        // «Total» y lo que lleva debajo no es de ningún día.
        func isOther(_ piece: Piece) -> Bool { piece.box.midX >= left && head.others.contains { abs($0 - piece.box.midX) < abs(columns[place(piece)].x - piece.box.midX) } }
        let read = read.map { $0.filter { !isOther($0) || $0.box.width > width } }.filter { !$0.isEmpty }
        var rows = read.map { $0.flatMap { apart($0, columns, width: width, left: left) } }

        // Los números del mes: uno por columna bajo los días, o uno por casilla en un calendario.
        var weeks: [Week] = []
        for row in rows {
            let numbers = row.compactMap { piece -> (column: Int, value: Int, box: CGRect)? in
                guard piece.box.midX >= left, let number = number(piece.text)?.value else { return nil }
                return (place(piece), number, piece.box)
            }
            guard let first = Dictionary(grouping: numbers, by: { $0.value - $0.column }).max(by: { $0.value.count < $1.value.count }), first.value.count >= 3 || first.value.count * 2 > row.count,
                  weeks.last.map({ first.key > $0.first && (first.key - $0.first) % 7 == 0 }) ?? true else { continue }
            weeks.append(Week(first: first.key, count: first.value.count, top: first.value.map(\.box.minY).min() ?? 0, bottom: first.value.map(\.box.maxY).max() ?? 0))
        }
        let labels = labels(rows, left: left), people = labels.filter { !hasClock($0.text) && $0.text.contains(where: \.isLetter) }
        let isByPerson = people.count >= 2 && people.count * 2 > labels.count
        if weeks.contains(where: { $0.count >= 3 }) {
            if weeks.count > 1, !isByPerson { return month(columns, weeks: weeks, below: rows.flatMap { $0 }, left: left, place: place) }
            if columns.allSatisfy({ $0.date.isEmpty }), let first = weeks.first {
                func isNumber(_ piece: Piece) -> Bool { weeks.contains { piece.box.midY >= $0.top && piece.box.midY <= $0.bottom } && piece.box.midX >= left && number(piece.text)?.rest.isEmpty == true }
                rows = rows.map { $0.filter { !isNumber($0) } }.filter { !$0.isEmpty }
                func dated(_ week: Week) -> [Column] {
                    columns.indices.map { index in
                        var column = columns[index]
                        if (1...31).contains(week.first + index) { column.date = String(week.first + index) }
                        return column
                    }
                }
                // Las mismas personas bajo cada fila de números: una tabla por semana.
                if weeks.count > 1 {
                    return weeks.indices.flatMap { index -> [String] in
                        let end = weeks.indices.contains(index + 1) ? weeks[index + 1].top : .infinity
                        let own = rows.filter { row in (row.first?.box.midY).map { ($0 > weeks[index].top || index == 0) && $0 < end } ?? false }
                        let people = people.filter { ($0.box.midY > weeks[index].top || index == 0) && $0.box.midY < end }
                        return people.isEmpty ? own.map(note) : roster(dated(weeks[index]), people: people, rows: own, left: left, place: place)
                    }
                }
                columns = dated(first)
            }
        }
        return isByPerson ? roster(columns, people: people, rows: rows, left: left, place: place) : timetable(columns, below: read.flatMap { $0 }, left: left, place: place)
    }

    /// Lo primero de cada fila, si va a la izquierda de los días. «Pía» y «Soto», uno bajo el otro en la misma casilla, son una sola persona.
    private static func labels(_ rows: [[Piece]], left: CGFloat) -> [Piece] {
        let cells = rows.flatMap { $0 }.filter { $0.box.midX >= left }
        func hasItsRow(_ piece: Piece) -> Bool { cells.contains { abs($0.box.midY - piece.box.midY) < piece.box.height * 0.35 } }
        return rows.compactMap(\.first).filter { $0.box.midX < left }.reduce(into: [Piece]()) { labels, piece in
            if let last = labels.last, piece.box.minY - last.box.maxY < piece.box.height * 0.6, !hasClock(last.text), !hasClock(piece.text), !hasItsRow(piece),
               abs(last.box.minX - piece.box.minX) < 0.04 || abs(last.box.midX - piece.box.midX) < 0.04 { labels[labels.count - 1] = joined([last, piece]) } else { labels.append(piece) }
        }
    }

    /// Una fila de números de un calendario: el que va bajo la primera columna, aunque ahí no haya ninguno.
    private struct Week {
        let first: Int, count: Int
        let top: CGFloat, bottom: CGFloat
    }

    /// «12», o «12 Ana»: el número de la casilla y lo que va después.
    private static func number(_ text: String) -> (value: Int, rest: String)? {
        let text = text.trimmingCharacters(in: .whitespaces), digits = text.prefix { $0.isNumber }
        guard (1...2).contains(digits.count), let value = Int(digits), (1...31).contains(value) else { return nil }
        let rest = text.dropFirst(digits.count)
        guard rest.isEmpty || rest.first == " " && rest.dropFirst().first?.isLetter == true else { return nil }
        return (value, rest.trimmingCharacters(in: .whitespaces))
    }

    /// Un calendario del mes: «lunes 1: Ana 9-15 | Leo 15-21», en el orden de las fechas.
    private static func month(_ columns: [Column], weeks: [Week], below: [Piece], left: CGFloat, place: (Piece) -> Int) -> [String] {
        // El número va casi siempre arriba en su casilla. Si antes de los primeros ya hay algo escrito, va abajo.
        let isBelow = below.contains { $0.box.midX >= left && $0.box.maxY < weeks[0].top && number($0.text) == nil }
        var cells: [Int: [String]] = [:], notes: [Piece] = []
        // Lo que va más allá de la última semana es una nota, no parte del último día.
        let pitch = zip(weeks.dropFirst(), weeks).map { $0.top - $1.top }.min() ?? 1, end = (weeks.last?.top ?? 1) + (isBelow ? pitch * 0.2 : pitch * 0.98)
        for piece in below.sorted(by: { ($0.box.midY, $0.box.minX) < ($1.box.midY, $1.box.minX) }) {
            let week = isBelow ? weeks.first { $0.bottom >= piece.box.midY } : weeks.last { $0.top <= piece.box.midY }
            guard let week, piece.box.midX >= left, piece.box.midY < end else { notes.append(piece); continue }
            let column = place(piece), date = week.first + column, own = number(piece.text)
            let text = own?.value == date ? own?.rest ?? "" : piece.text
            guard text.contains(where: { $0.isLetter || $0.isNumber }) else { continue }
            if (1...31).contains(date) { cells[date, default: []].append(text) } else if own == nil { notes.append(piece) }
        }
        return rows(notes).map(note) + cells.keys.sorted().map { date in
            let column = ((date - weeks[0].first) % 7 + 7) % 7
            return "\(columns.indices.contains(column) ? columns[column].day : "") \(date): \(cells[date]!.joined(separator: " | "))"
        }
    }

    /// Lo que va fuera de la tabla: con « | » parecería el nombre de sus columnas.
    private static func note(_ row: [Piece]) -> String { row.map(\.text).joined(separator: " ") }

    /// Los nombres a la izquierda: «lunes 1: Ana: 09:00-15:00 | Leo: Libre», una línea por día.
    private static func roster(_ columns: [Column], people: [Piece], rows: [[Piece]], left: CGFloat, place: (Piece) -> Int) -> [String] {
        let pitch = zip(people.dropFirst(), people).map { $0.box.midY - $1.box.midY }.min() ?? 0.1, end = (people.last?.box.midY ?? 1) + pitch * 0.7
        func person(_ piece: Piece) -> Int? {
            people.indices.min { abs(people[$0].box.midY - piece.box.midY) < abs(people[$1].box.midY - piece.box.midY) }.flatMap { abs(people[$0].box.midY - piece.box.midY) <= pitch * 0.7 ? $0 : nil }
        }
        var cells: [[String]] = Array(repeating: [], count: people.count * columns.count), before: [String] = [], after: [String] = []
        for row in rows {
            var loose: [Piece] = []
            for piece in row where !people.contains(where: { $0.box.contains(CGPoint(x: piece.box.midX, y: piece.box.midY)) && $0.text.contains(piece.text) }) {
                guard let index = person(piece) else { loose.append(piece); continue }
                if piece.box.midX >= left { cells[index * columns.count + place(piece)].append(piece.text) } else { before.append("\(people[index].text): \(piece.text)") }
            }
            guard let first = loose.first else { continue }
            // Lo que va bajo la tabla puede ser el título de la que sigue: queda después.
            if first.box.midY > end { after.append(note(loose)) } else { before.append(note(loose)) }
        }
        // Si casi todas dicen algo, la vacía es una que no se alcanzó a leer: se dice, y no se pierde en silencio.
        let isFull = cells.filter(\.isEmpty).count * 5 <= cells.count
        return before + columns.indices.compactMap { column in
            let said = people.indices.compactMap { person -> String? in
                let cell = cells[person * columns.count + column]
                return cell.isEmpty && !isFull ? nil : "\(people[person].text): \(cell.isEmpty ? "?" : cell.joined(separator: " "))"
            }
            return said.isEmpty ? nil : "\(columns[column].label): \(said.joined(separator: " | "))"
        } + after
    }

    private static func timetable(_ columns: [Column], below: [Piece], left: CGFloat, place: (Piece) -> Int) -> [String] {
        // La columna de la izquierda dice la hora. Inicio y término suelen ir uno sobre el otro.
        var hours: [(text: String, top: CGFloat, bottom: CGFloat)] = []
        for piece in below.filter({ $0.box.midX < left }).sorted(by: { $0.box.minY < $1.box.minY }) {
            if let last = hours.last, piece.box.minY - last.bottom < piece.box.height * 0.8, hasClock(last.text), !last.text.contains(" - "), hasClock(piece.text) {
                hours[hours.count - 1] = ("\(last.text) - \(piece.text)", last.top, piece.box.maxY)
            } else { hours.append((piece.text, piece.box.minY, piece.box.maxY)) }
        }
        var lines: [String] = []
        for index in columns.indices {
            var blocks: [(hour: Int, text: String)] = []
            for piece in below.filter({ $0.box.midX >= left }).sorted(by: { $0.box.minY < $1.box.minY }) where place(piece) == index {
                let hour = hours.lastIndex { $0.top <= piece.box.midY + piece.box.height * 0.25 } ?? -1
                if let last = blocks.last, last.hour == hour { blocks[blocks.count - 1].text += " " + piece.text }
                else { blocks.append((hour, piece.text)) }
            }
            for block in blocks {
                let hour = block.hour >= 0 && !hasClock(block.text) ? hours[block.hour].text + " " : ""
                lines.append("\(columns[index].label): \(hour)\(block.text)")
            }
        }
        return lines
    }

    private static func hasClock(_ text: String) -> Bool {
        text.range(of: #"\b\d{1,2}[:.]\d{2}\b"#, options: .regularExpression) != nil
    }

    #if DEBUG
    /// `--photo-preview`: una invitación dibujada, para recorrer todo sin cámara ni fotos. `=turnos`: la tabla de tres personas. `=empty`: nada escrito.
    static func sample() -> Data? {
        let arguments = CommandLine.arguments, isRoster = arguments.contains("--photo-preview=turnos"), size = CGSize(width: isRoster ? 1200 : 900, height: 700)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            func write(_ text: String, _ x: CGFloat, _ y: CGFloat, _ font: CGFloat) {
                (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: font, weight: .medium), .foregroundColor: UIColor.black])
            }
            guard isRoster else {
                let lines = arguments.contains("--photo-preview=empty") ? [] : ["Cumpleaños de Sofía", "Sábado 9 de enero", "16:00 a 19:00", "Parque Central"]
                return lines.enumerated().forEach { write($1, 70, 90 + CGFloat($0) * 130, 66) }
            }
            write("Turnos de la tienda", 380, 40, 46)
            let days = ["Lun", "Mar", "Mié", "Jue"].enumerated().map { "\($1) \(Calendar.current.component(.day, from: sampleDay($0)))" }
            for (row, cells) in ([["Nombre"] + days, ["Ana", "9:00-15:00", "Libre", "15:00-21:00", "9:00-15:00"], ["Leo", "15:00-21:00", "9:00-15:00", "Libre", "15:00-21:00"],
                                  ["Pía", "Libre", "15:00-21:00", "9:00-15:00", "Libre"]]).enumerated() {
                for (column, cell) in cells.enumerated() { write(cell, 50 + CGFloat(column) * 230 - (column > 0 ? 50 : 0), 160 + CGFloat(row) * 120, 34) }
            }
        }.jpegData(compressionQuality: 0.9)
    }

    /// El lunes que viene y los días que le siguen: con una fecha fija el ejemplo se vence.
    static func sampleDay(_ index: Int) -> Date {
        let calendar = Calendar.current, monday = calendar.nextDate(after: NovaResponder.referenceNow, matching: DateComponents(hour: 0, weekday: 2), matchingPolicy: .nextTime) ?? NovaResponder.referenceNow
        return calendar.date(byAdding: .day, value: index, to: monday) ?? monday
    }
    #endif
}
