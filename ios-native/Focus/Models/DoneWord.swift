import Foundation

/// Lo que dice el botón de un aviso cuando llega la hora, con las palabras de quien lo hizo: «Ya las regué», «Ya la pagué»,
/// «Ya llamé». Si no se sabe decir bien, «Listo», que siempre calza.
enum DoneWord {
    static let plain = "Listo"
    /// Lo que cabe en el botón sin achicar la letra.
    static let longest = 16

    static func of(_ title: String) -> String {
        if case .action(let text) = SpokenTitle(title) {
            var words = text.split(separator: " ").map(String.init)
            return fitting(told(words.removeFirst(), words))
        }
        // «Vitamina», «Remedio de noche»: no dice el verbo, pero solo se puede tomar.
        if AlertTheme(title: title, section: .reminder, isReminder: true) == .medicine {
            let first = title.split(separator: " ").first.map { AboutMe.fold(String($0)) } ?? ""
            return "Ya \(pronoun(ending: first)) tomé"
        }
        return plain
    }

    private static func fitting(_ text: String?) -> String { text.flatMap { $0.count <= longest ? $0 : nil } ?? plain }

    private static func told(_ verb: String, _ rest: [String]) -> String? {
        // «Llamarla», «comprarlo»: el pronombre ya viene pegado.
        for suffix in ["los", "las", "lo", "la"] where verb.hasSuffix(suffix) {
            if let done = past(String(verb.dropLast(suffix.count))) { return "Ya \(suffix) \(done)" }
        }
        // «Ducharte»: lo hace consigo. «Cortarte el pelo» ya necesita dos.
        if verb.hasSuffix("te"), let done = past(String(verb.dropLast(2))) { return rest.isEmpty ? "Ya me \(done)" : nil }
        guard let done = past(verb) else { return nil }
        guard let first = rest.first.map(AboutMe.fold), !["ir", "llamar", "escribir", "avisar"].contains(verb) else { return "Ya \(done)" }
        switch first {
        case "el", "un": return "Ya lo \(done)"
        case "la", "una": return "Ya la \(done)"
        case "los", "unos": return "Ya los \(done)"
        case "las", "unas": return "Ya las \(done)"
        // «Ordenar tu pieza»: se sabe por cómo termina lo que sigue.
        case "tu", "tus": return rest.count > 1 ? "Ya \(pronoun(ending: AboutMe.fold(rest[1]))) \(done)" : nil
        // «Buscar a Leo» no dice si es él o ella.
        case "a", "al": return nil
        default: return "Ya \(done)"
        }
    }

    private static func pronoun(ending word: String) -> String {
        word.hasSuffix("as") ? "las" : word.hasSuffix("s") ? "los" : word.hasSuffix("a") ? "la" : "lo"
    }

    /// «Regar» → «regué», «leer» → «leí». Nada, si no es un infinitivo.
    private static func past(_ verb: String) -> String? {
        let plain = AboutMe.fold(verb)
        if let odd = irregular[plain] { return odd }
        // «Mantener», «componer», «producir» siguen a su verbo.
        for (ending, told) in [("tener", "tuve"), ("poner", "puse"), ("traer", "traje"), ("ducir", "duje"), ("venir", "vine"), ("hacer", "hice")]
            where plain.hasSuffix(ending) { return String(verb.dropLast(ending.count)) + told }
        guard plain.count > 3 else { return nil }
        let stem = String(verb.dropLast(2))
        if plain.hasSuffix("ar") {
            for (ending, told) in [("gu", "gü"), ("c", "qu"), ("g", "gu"), ("z", "c")] where stem.hasSuffix(ending) { return String(stem.dropLast(ending.count)) + told + "é" }
            return stem + "é"
        }
        return plain.hasSuffix("er") || plain.hasSuffix("ir") ? stem + "í" : nil
    }

    private static let irregular = ["ir": "fui", "dar": "di", "ver": "vi", "estar": "estuve", "andar": "anduve", "decir": "dije", "poder": "pude",
                                    "querer": "quise", "saber": "supe", "caber": "cupe", "ser": "fui"]
}
