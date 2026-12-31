import Foundation

/// Lo que escribe el dictado del iPhone cuando se dicen dos números seguidos: «entre una y dos» queda «entre 1:02», «entre diez
/// y once» queda «entre 10:11» y «las páginas dos y tres», «las páginas 2:03». Se leía como una hora con sus minutos, y Focus
/// anotaba a las 13:02. Aquí vuelven a ser dos números: en el campo se ve lo que la persona dijo, y eso es lo que se manda.
///
/// Espejo de `asSaid` (`api/_lib/dictated.js`): si cambia uno, cambia el otro. `tests/dictated-pairs.test.js` compara los dos
/// con la tabla de `SaidPairsTests`.
enum SaidPairs {
    /// `isTalking`: la frase todavía puede seguir. «Entre 10:15», y tras una pausa «y las 11», son las diez y cuarto.
    static func apart(_ text: String, isTalking: Bool = false) -> String {
        guard text.contains(where: \.isNumber) || text.range(of: "entre", options: .caseInsensitive) != nil else { return text }
        var said = replace(paused, in: text) { found, rest in
            // «Entre 4 y 5, y una reunión a las 8»: ahí empieza otra cosa.
            alsoSomething.finds(rest) ? nil : found[1]
        }
        said = replace(between, in: said) { found, rest in
            let first = Int(found[3]) ?? 0, second = Int(found[4]) ?? 0
            let isCount = counted.finds(rest) && !(first > 12 && hours.finds(rest))
            if !isCount {
                // «Entre 10:30» solo no son dos horas, y con el otro límite detrás, «10:15» son las diez y cuarto.
                if second == 0 || second > 24 || second == first || first > 24 { return nil }
                if (second % 5 == 0 ? limit : exactLimit).finds(rest) { return nil }
                if isTalking, second % 5 == 0, second != first + 1, rest.allSatisfy(\.isWhitespace) { return nil }
            }
            return "\(found[1])\(found[2])\(first) y \(found[2].lowercased().hasPrefix("la") && !isCount ? "las " : "")\(second)"
        }
        said = replace(listed, in: said) { found, rest in
            let first = Int(found[2]) ?? 0, second = Int(found[3]) ?? 0
            return second > first && !limit.finds(rest) && !partOfDay.finds(rest) ? "\(found[1])\(first) y \(second)" : nil
        }
        said = replace(oneArticle, in: said) { found, rest in
            let next = opensWithHour.first(rest), after = String(rest.dropFirst(next.count))
            // «Entre las 5 y 20 y las 6» son las 5:20, y «entre las 5 y 10 para las 6», otra hora.
            if limit.finds(after) || counted.finds(after) || minutesTo.finds(after) || (Int(next) ?? 0) > 24 { return nil }
            return "\(found[1])\(found[2])\(found[3])las "
        }
        said = replace(glued, in: said) { found, rest in
            counted.finds(rest) ? nil : found[1] + either(found[2].prefix(1), found[2].suffix(1))
        }
        return replace(loose, in: said) { found, rest in
            let first = Int(found[2]) ?? 0, second = Int(found[3]) ?? 0
            return second == first % 12 + 1 && first <= 12 && !counted.finds(rest) ? found[1] + either(found[2], found[3]) : nil
        }
    }

    /// «7 u 8», «10 u 11», «3 o 4».
    private static func either(_ one: some StringProtocol, _ other: some StringProtocol) -> String {
        "\(one) \(["8", "11"].contains(String(other)) ? "u" : "o") \(other)"
    }

    /// Cambia lo que `change` devuelva; con `nil` queda como estaba. `rest` es lo que sigue.
    private static func replace(_ pattern: Pattern, in text: String, _ change: (_ found: [String], _ rest: String) -> String?) -> String {
        let whole = text as NSString
        var result = "", end = 0
        for match in pattern.regex.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
            let found = (0..<match.numberOfRanges).map { match.range(at: $0) }.map { $0.location == NSNotFound ? "" : whole.substring(with: $0) }
            let next = match.range.location + match.range.length
            result += whole.substring(with: NSRange(location: end, length: match.range.location - end))
            result += change(found, whole.substring(from: next)) ?? found[0]
            end = next
        }
        return end == 0 ? text : result + whole.substring(from: end)
    }

    // MARK: Cómo se reconoce

    private struct Pattern {
        let regex: NSRegularExpression
        init(_ text: String) {
            do { regex = try NSRegularExpression(pattern: text, options: .caseInsensitive) } catch { preconditionFailure("\(error)") }
        }
        func finds(_ text: String) -> Bool { regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil }
        func first(_ text: String) -> String {
            regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)).map { (text as NSString).substring(with: $0.range) } ?? ""
        }
    }

    private static let names = "una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce"
    private static let hour = #"(?:\d{1,2}(?::[0-5]\d)?|(?:\#(names))(?![\p{L}\d]))(?:\s+y\s+(?:media|cuarto)(?!\p{L}))?"#
    private static let start = #"(?<![\p{L}\d])"#
    private static let joins = #"(?:,?\s*(?:y|hasta)\s+(?:(?:las?|el)\s+)?|\s*(?:e|a|al|o|u)\s+|\s*[-–—]\s*)"#

    /// «Entre 5:07 personas», «entre 20:30 minutos»: se está contando algo, así que valen todos los números. Siempre son varios:
    /// «paso a buscar a Leo» no cuenta pasos.
    private static let counted = Pattern(#"^\s*(?:%|(?:minutos|minutitos|mins?|segundos|horas|horitas|hrs|d[ií]as|semanas|meses|a[nñ]os|veces|personas|invitad[oa]s|ni[nñ][oa]s|alumn[oa]s|mil|lucas|pesos|kilos|kg|gramos|litros|metros|mts?|cent[ií]metros|km|kil[oó]metros|cuadras|pasos|vueltas|p[aá]ginas|hojas|cosas|unidades|porciones|tazas|cucharadas|puntos|repeticiones|series)(?![\p{L}\d]))"#)
    private static let hours = Pattern(#"^\s*(?:horas?|hrs?)(?!\p{L})"#)
    /// Lo que sigue es el otro límite («entre 10:15 y las 11», «entre 8:12-8:40»): ahí sí es una hora con sus minutos.
    private static let limit = Pattern("^" + joins + #"(?:\d|una(?=\s*(?:$|[,.;:!?)]|(?:de|del|en|con|para|y)\s))|(?:\#(names.replacingOccurrences(of: "una|uno|", with: "")))(?![\p{L}\d])|medio ?d[ií]a|medianoche)"#)
    private static let exactLimit = Pattern("^" + joins + #"\d{1,2}:[0-5]\d"#)
    private static let between = Pattern(start + #"(entre\s+)(las?\s+|los\s+)?(\d{1,2}):([0-5]\d)(?![\d:])"#)
    private static let listed = Pattern(start + #"(?<!todos\s)(los\s+d[ií]as\s+|(?:cap[ií]tulos|p[aá]ginas|p[aá]gs?\.?|hojas|ejercicios|preguntas|gu[ií]as|unidades|temas|m[oó]dulos|partes|lecciones|l[aá]minas|actividades|problemas|art[ií]culos|episodios|vers[ií]culos|n[uú]meros)\s+)(\d{1,2}):([0-5]\d)(?![\d:])"#)
    private static let partOfDay = Pattern(#"^\s*(?:[ap]\.?\s?m\b|hrs?\b|de la (?:ma[nñ]ana|tarde|noche))"#)
    /// «Entre las 5 y 6»: son dos horas. Escrito así se leía como las 5:06.
    private static let oneArticle = Pattern(start + #"(entre\s+)(las?)(\s+\#(hour)\s+y\s+)(?=\#(hour))"#)
    private static let opensWithHour = Pattern("^" + hour)
    private static let minutesTo = Pattern(#"^\s*(?:minutos?\s+)?(?:para|pa)\s+las?\s"#)
    /// «Como a las siete, ocho» queda «como a las 78», y «tipo diez, once», «tipo 10 11»: es más o menos a una de esas dos.
    private static let glued = Pattern(start + #"((?:a|para|de|sobre|hasta|desde)\s+las\s+|tipo\s+(?:las\s+)?)(34|45|56|67|78|89)(?![\d:.,])"#)
    private static let loose = Pattern(start + #"((?:tipo|c[oó]mo|m[aá]s o menos|eso de|cerca de|alrededor de|sobre)\s+(?:a\s+)?(?:las?\s+)?)(\d{1,2}) (\d{1,2})(?![\d:.,])"#)
    /// «Entre la una… y las dos», «desde las tres… hasta las cuatro»: la pausa deja una coma en medio.
    private static let paused = Pattern(start + #"(entre\s+(?:las?\s+)?\#(hour)(?=,\s+y\s)|desde\s+(?:las?\s+)?\#(hour)(?=,\s+hasta\s)),(?=\s+(?:y|hasta)\s+(?:las?\s+)?\#(hour))"#)
    private static let alsoSomething = Pattern(#"^\s+y\s+un[ao]\s+(?!(?:de|en|con|para|y)\s)\p{L}"#)
}
