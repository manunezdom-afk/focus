import Foundation
import ImageIO
import UIKit
import Vision

/// El texto de una foto, dentro de un mensaje. La foto no sale del iPhone ni se guarda: a la IA
/// va solo lo que se leyó en ella, después de esta marca (la misma que busca el servidor).
enum PhotoNote {
    static let mark = "Texto de la foto:"
    /// Deja espacio para lo que la persona agregue, dentro del máximo de un mensaje.
    static let limit = 3_400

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
            return PhotoNote.shortened(compose(pieces))
        }.value
    }

    // MARK: Ordenar lo leído

    private static let days = ["lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo"]
    private static let names = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]

    /// «LUNES», «Lun.» o «Mié»: el nombre del día, si eso es todo lo que dice.
    static func weekday(_ text: String) -> String? {
        let plain = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
            .trimmingCharacters(in: CharacterSet.letters.inverted)
        guard plain.count >= 3 else { return nil }
        return days.firstIndex { $0 == plain || (plain.count <= 4 && $0.hasPrefix(plain)) }.map { names[$0] }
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

    /// El texto en el orden en que se lee. Una tabla con los días arriba se escribe día por día:
    /// leída fila por fila, la IA no sabría qué clase es de qué día.
    static func compose(_ pieces: [Piece]) -> String {
        let rows = rows(pieces.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty })
        guard let top = rows.firstIndex(where: { Set($0.compactMap { weekday($0.text) }).count >= 3 }) else {
            return rows.map(line).joined(separator: "\n")
        }
        return (rows[..<top].map(line) + timetable(days: rows[top], below: rows[(top + 1)...].flatMap { $0 })).joined(separator: "\n")
    }

    /// Una fila. Si parte con el día («Lunes | 08:30 Cálculo»), queda como «lunes: 08:30 Cálculo».
    private static func line(_ row: [Piece]) -> String {
        if row.count > 1, let day = weekday(row[0].text) { return "\(day): " + row.dropFirst().map(\.text).joined(separator: " | ") }
        return row.map(\.text).joined(separator: " | ")
    }

    private static func timetable(days header: [Piece], below: [Piece]) -> [String] {
        let columns = header.compactMap { piece in weekday(piece.text).map { (day: $0, x: piece.box.midX) } }
        let width = zip(columns.dropFirst(), columns).map { $0.x - $1.x }.min() ?? 0.2
        let left = (columns.first?.x ?? 0) - width / 2
        // La columna de la izquierda dice la hora. Inicio y término suelen ir uno sobre el otro.
        var hours: [(text: String, top: CGFloat, bottom: CGFloat)] = []
        for piece in below.filter({ $0.box.midX < left }).sorted(by: { $0.box.minY < $1.box.minY }) {
            if let last = hours.last, piece.box.minY - last.bottom < piece.box.height * 0.8, hasClock(last.text), !last.text.contains(" - "), hasClock(piece.text) {
                hours[hours.count - 1] = ("\(last.text) - \(piece.text)", last.top, piece.box.maxY)
            } else { hours.append((piece.text, piece.box.minY, piece.box.maxY)) }
        }
        var lines: [String] = []
        for column in columns {
            var blocks: [(hour: Int, text: String)] = []
            for piece in below.filter({ $0.box.midX >= left }).sorted(by: { $0.box.minY < $1.box.minY })
            where columns.min(by: { abs($0.x - piece.box.midX) < abs($1.x - piece.box.midX) })?.day == column.day {
                let hour = hours.lastIndex { $0.top <= piece.box.midY + piece.box.height * 0.25 } ?? -1
                if let last = blocks.last, last.hour == hour { blocks[blocks.count - 1].text += " " + piece.text }
                else { blocks.append((hour, piece.text)) }
            }
            for block in blocks {
                let hour = block.hour >= 0 && !hasClock(block.text) ? hours[block.hour].text + " " : ""
                lines.append("\(column.day): \(hour)\(block.text)")
            }
        }
        return lines
    }

    private static func hasClock(_ text: String) -> Bool {
        text.range(of: #"\b\d{1,2}[:.]\d{2}\b"#, options: .regularExpression) != nil
    }

    #if DEBUG
    /// `--photo-preview`: una invitación dibujada, para recorrer todo sin cámara ni fotos.
    static func sample() -> Data? {
        let size = CGSize(width: 900, height: 700)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let lines = CommandLine.arguments.contains("--photo-preview=empty") ? [] : ["Cumpleaños de Sofía", "Sábado 9 de enero", "16:00 a 19:00", "Parque Central"]
            for (index, text) in lines.enumerated() {
                (text as NSString).draw(at: CGPoint(x: 70, y: 90 + CGFloat(index) * 130),
                                        withAttributes: [.font: UIFont.systemFont(ofSize: 66, weight: .medium), .foregroundColor: UIColor.black])
            }
        }.jpegData(compressionQuality: 0.9)
    }
    #endif
}
