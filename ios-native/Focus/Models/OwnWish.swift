import Foundation

/// Cómo y cuándo quiere que le hablen, dicho con palabras: «No me escribas después de las 9», «Respóndeme más corto», «Sin emojis». Se
/// cambia ahí mismo, sin internet y sin gastar un mensaje. Lo que es de una sola respuesta («explícame eso con más detalle») se conversa.
enum OwnWish: Equatable {
    case length(ReplyLength), tone(NovaPersonality)
    /// Una indicación que se suma a las suyas: «Sin emojis».
    case style(String)
    /// En minutos desde la medianoche; nada, si no lo dijo.
    case hours(from: Int?, until: Int?)
    case weekend(WritingHours.Weekend), pace(AssistantPace)

    init?(_ message: String) {
        let text = Self.plain(message)
        guard let found = Self.when(text) ?? Self.manner(text) else { return nil }
        self = found
    }

    /// «¿Podrías responderme más corto desde ahora?» es lo mismo que «respóndeme más corto».
    private static func plain(_ message: String) -> String {
        var text = AboutMe.fold(message)
        func cut(_ pattern: String, _ other: String = "") { text = text.replacingOccurrences(of: pattern, with: other, options: .regularExpression) }
        let fromNow = "(?:desde|a partir de|de) ahora(?: en adelante)?"
        cut("^\(fromNow),? "); cut(",? \(fromNow)$")
        // «Ser más amable», solo, puede ser un propósito suyo.
        cut("^(?:puedes|podrias|intenta|trata de) ser\\b", "se")
        cut("^(?:puedes|podrias|quiero que|quisiera que|necesito que|me gustaria que|prefiero que|te pido que|intenta|trata de) ")
        for (said, order) in [("responder", "responde"), ("contestar", "contesta"), ("hablar", "habla"), ("escribir", "escribe"), ("tratar", "trata")] { cut("^\(said)me\\b", order + "me") }
        for (said, order) in [("respondas", "responde"), ("contestes", "contesta"), ("hables", "habla"), ("escribas", "escribe"), ("trates", "trata")] { cut("^me \(said)\\b", order + "me") }
        cut("^no escribirme\\b", "no me escribas"); cut("^seas\\b", "se"); cut("^no (?:usar|poner)\\b", "no uses")
        return text
    }

    /// Lo que va entre paréntesis en el patrón, si el mensaje entero es eso.
    private static func parts(_ pattern: String, _ text: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: "^(?:\(pattern))$"), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<max(1, match.numberOfRanges)).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
    }

    private static func says(_ pattern: String, _ text: String) -> Bool { parts(pattern, text) != nil }

    // MARK: Cuándo

    private static let stop = #"(?:ya )?no (?:me |quiero que me |quiero )?(?:escribas|escribes|hables|molestes|interrumpas|(?:mandes |envies )?(?:mensajes|nada))"#
    private static let hour = #"las? (\d{1,2}|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)(?::(\d{2})| y (media))?(?: ((?:de|en) la (?:manana|tarde|noche)|[ap]\.? ?m\.?))?"#

    private static func when(_ text: String) -> OwnWish? {
        let after = "(?:(?:despues|pasadas|mas alla|a partir) de|desde)"
        if let said = parts("\(stop) antes de \(hour) (?:ni|y|o) \(after) \(hour)", text), let from = minutes(said[0..<4], isEnd: false), let until = minutes(said[4..<8], isEnd: true), until > from {
            return .hours(from: from, until: until)
        }
        if let said = parts("\(stop) \(after) \(hour)", text), let until = minutes(said[0..<4], isEnd: true) { return .hours(from: nil, until: until) }
        if let said = parts("\(stop) antes de \(hour)", text), let from = minutes(said[0..<4], isEnd: false) { return .hours(from: from, until: nil) }
        if let said = parts("(?:solo )?(?:escribeme|hablame|puedes escribirme) (?:solo |solamente )?(?:entre|de|desde) \(hour) (?:y|a|hasta) \(hour)", text),
           let from = minutes(said[0..<4], isEnd: false), let until = minutes(said[4..<8], isEnd: true), until > from { return .hours(from: from, until: until) }
        if says("\(stop) (?:tan tarde|(?:de|en la|por la|en las) noches?)", text) { return .hours(from: nil, until: 20 * 60) }
        if says("\(stop) (?:en|por) las? mananas?", text) { return .hours(from: 12 * 60, until: nil) }
        let weekends = #"(?:en |por )?(?:el |los )?(?:fin(?:es)? de semana|findes?|sabados? (?:ni|y|o) (?:los |el )?domingos?)"#
        if says("\(stop) \(weekends)", text) { return .weekend(.never) }
        if says("(?:escribeme|hablame|puedes escribirme) (?:tambien|igual) \(weekends)", text) { return .weekend(.same) }
        if says("\(stop) (?:mas|nunca|nunca mas|si no te (?:hablo|escribo|lo pido)|sin que te (?:hable|escriba|lo pida))|(?:ya )?no me escribas|deja de (?:escribirme|mandarme mensajes)|(?:solo )?(?:escribeme|hablame) (?:solo )?(?:si|cuando) (?:yo )?te (?:hable|escriba|hablo|escribo)", text) {
            return .pace(.quiet)
        }
        if let said = parts("(?:solo )?(?:escribeme|mandame) (?:solo |solamente |maximo |a lo mas |hasta )?(una|dos|tres|un|[123]) (?:vez|veces|mensajes?)(?: (?:al|por|cada) dia)", text) {
            switch said[0] {
            case "una", "un", "1": return .pace(.one)
            case "dos", "2": return .pace(.two)
            default: return .pace(.three)
            }
        }
        return nil
    }

    /// «Después de las 9» es en la noche; «antes de las 9», en la mañana. Lo que queda fuera de las horas que se pueden elegir se conversa.
    private static func minutes(_ said: ArraySlice<String?>, isEnd: Bool) -> Int? {
        let said = Array(said), words = ["una", "dos", "tres", "cuatro", "cinco", "seis", "siete", "ocho", "nueve", "diez", "once", "doce"]
        guard let word = said[0], var hour = Int(word) ?? words.firstIndex(of: word).map({ $0 + 1 }), (0...23).contains(hour) else { return nil }
        let minute = said[2] != nil ? 30 : Int(said[1] ?? "") ?? 0, part = said[3]
        let isMorning = part?.hasSuffix("manana") == true || part?.hasPrefix("a") == true
        let isLate = part?.hasSuffix("tarde") == true || part?.hasSuffix("noche") == true || part?.hasPrefix("p") == true
        if hour < 12, isLate || !isMorning && (isEnd || hour < 5) { hour += 12 }
        let total = hour * 60 + minute
        return minute < 60 && (WritingHours.earliest...WritingHours.latest).contains(total) ? total : nil
    }

    // MARK: Cómo

    private static func manner(_ text: String) -> OwnWish? {
        let tell = #"(?:respondeme|contestame|responde|contesta|hablame|escribeme)"#
        if says(#"(?:\#(tell)|se) (?:siempre )?(?:un poco )?(?:mas )?(?:corto|cortito|breve|resumido|conciso|al grano|directo al grano)|(?:quiero |dame |prefiero )?(?:tus )?respuestas (?:mas )?(?:cortas|cortitas|breves)|no escribas tanto|no (?:me )?escribas (?:tanto texto|tan largo|textos? tan largos?)|(?:escribes|hablas) (?:mucho|demasiado)|ve al grano"#, text) { return .length(.short) }
        if says(#"(?:quiero |dame |prefiero )(?:tus )?respuestas (?:mas )?(?:largas|completas|detalladas|con (?:mas )?detalles?)|\#(tell) siempre con (?:mas )?detalles?"#, text) { return .length(.long) }
        if says(#"\#(tell) (?:normal|como (?:antes|siempre))"#, text) { return .length(.normal) }

        let without = #"(?:(?:ya )?no (?:me )?(?:uses|pongas|mandes|escribas con|hables con)|deja de (?:usar|poner|mandar)(?:me)?|(?:\#(tell) )?sin) (?:tantos |tantas |mas )?"#
        if says(without + "(?:emojis?|emoticon(?:es)?|caritas)", text) { return .style(OwnStyle.noEmoji) }
        if says(without + "(?:signos? de )?exclamacion(?:es)?", text) { return .style("Sin signos de exclamación") }
        if says(#"(?:usa|pon|ponme|\#(tell) con) (?:mas |algunos? |un )?emojis?(?: a veces)?"#, text) { return .style(OwnStyle.someEmoji) }
        if says(#"\#(tell) con (?:mas |un poco de )?humor|(?:se|ponte) (?:mas )?(?:divertid|gracios|chistos)[oa]"#, text) { return .style("Con humor") }
        if says("(?:tratame|hablame|respondeme) de usted", text) { return .style(OwnStyle.formal) }
        if says("(?:tratame|hablame|respondeme) de tu|tuteame", text) { return .style(OwnStyle.informal) }

        let tones: [(words: String, tone: NovaPersonality)] = [
            ("direct[oa]|seri[oa]", .focus), ("cercan[oa]|carinos[oa]|amable|simpatic[oa]|calid[oa]|dulce|tiern[oa]", .cercana),
            ("exigente|dur[oa]|estrict[oa]|sever[oa]|firme", .exigente), ("estrategic[oa]|analitic[oa]", .estrategica),
        ]
        for (words, tone) in tones where says(#"(?:\#(tell)|se|ponte|tratame|habla|quiero que seas|puedes ser) (?:un poco )?(?:mas |(?:de|con) (?:una |un )?(?:forma|manera|modo|tono) (?:mas )?)?(?:\#(words))(?: conmigo)?|(?:cambia|pon|usa) (?:tu |el )?tono (?:a |en )?(?:\#(words))"#, text) {
            return .tone(tone)
        }
        return nil
    }
}
