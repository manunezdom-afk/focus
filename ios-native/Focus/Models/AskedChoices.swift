import Foundation

/// Una pregunta que trae sus respuestas («¿De quién agendo los turnos: Ana, Leo o Pía?») se contesta con un toque.
enum AskedChoices {
    /// Más que eso no se elige de una mirada, y una respuesta larga es otra frase.
    private static let most = 8, longest = 34

    /// Las respuestas que nombra lo último que pregunta el mensaje, en su orden. Vacío: hay que contestar con palabras.
    static func read(_ text: String) -> [String] {
        var said = text.suffix(400).replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard said.hasSuffix("?"), let start = said.lastIndex(of: "¿") else { return [] }
        said = String(said[said.index(after: start)...].dropLast())
        // Lo que va entre «» es un nombre, aunque adentro diga «pan o leche».
        var names: [String] = []
        while let quoted = said.range(of: "«[^«»]+»", options: .regularExpression) {
            names.append(String(said[quoted].dropFirst().dropLast()))
            said.replaceSubrange(quoted, with: "\u{1}\(names.count - 1)\u{1}")
        }
        // En «a las 10:30» los dos puntos van pegados: no abren una lista.
        guard let colon = said.range(of: ": ", options: .backwards) else { return [] }
        let list = said[colon.upperBound...].replacingOccurrences(of: #",?\s+[ou]\s+"#, with: ", ", options: .regularExpression)
        guard said[colon.upperBound...].range(of: #"\s[ou]\s"#, options: .regularExpression) != nil else { return [] }
        let all = list.components(separatedBy: ", ").map { part in
            names.enumerated().reduce(part) { $0.replacingOccurrences(of: "\u{1}\($1.offset)\u{1}", with: $1.element) }.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard (2...most).contains(all.count), all.allSatisfy({ !$0.isEmpty && $0.count <= longest }) else { return [] }
        var seen = Set<String>()
        // «Otro día» pide que lo escriba: tocarlo no contesta nada.
        return all.filter { !AboutMe.fold($0).hasPrefix("otr") && seen.insert(AboutMe.fold($0)).inserted }.map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }
}
