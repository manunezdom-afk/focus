import Foundation

/// Lo que se le dice a Focus para la segunda tanda de ayudas: «divide 48 lucas entre 4 con propina», «busca una hora para juntarme con Ana»,
/// «cuando vea a Ana, recuérdame devolverle el libro», «para natación siempre llevo toalla y lentes», «mi pasaporte vence el 12 de marzo».
/// Como las demás: lo resuelve el iPhone, sin IA, y solo si el mensaje entero es eso.
enum PlanAsk: Equatable {
    /// `nil`: pidió dividir una cuenta sin decir cuánto.
    case split(Split?)
    case meet(who: String, plan: String, when: Meetup.When)
    case mention(who: String, what: String)
    case mentions(who: String)
    case kit(what: String, things: [String])
    case carry(String)
    /// `isMonth`: dijo solo el mes, y el día es el primero.
    case expires(what: String, day: Date, isMonth: Bool)
    /// Sin nombre, todo lo que vence.
    case whenExpires(String?)
    case renewed(String)

    init?(_ message: String, now: Date = Date(), region: String = "CL", calendar: Calendar = .current) {
        let text = AppDoor.bare(message).replacingOccurrences(of: #"[¿?¡!;]+"#, with: "", options: .regularExpression).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,:"))
        guard text.count <= 200, !text.contains("\n"), let said = PlainText(text) else { return nil }
        guard let found = Self.bill(said, region) ?? Self.mention(said) ?? Self.kit(said) ?? Self.meeting(said) ?? Self.expiry(said, now, calendar) else { return nil }
        self = found
    }

    // MARK: La cuenta

    private static let sum = #"((?:us)?\$? ?\d(?:[\d.,]*\d)?(?: ?(?:mil|lucas?|palos?|millon(?:es)?))?(?: (?:de )?(?:pesos|dolares|euros|soles))?)"#
    private static let count = #"(\d{1,2}|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)(?: (?:personas|amig[oa]s|cabezas))?"#
    private static let tip = #"(?:,? ?(?:(?:y|mas|con|incluyendo) )+(?:la |el |un |una )?(?:(\d{1,2}) ?(?:%|por ciento)(?: (?:de|mas de) propina)?|(propina)(?: (?:de|del) (\d{1,2}) ?(?:%|por ciento))?))?"#
    private static let what = "(?:(?:la |una |esta )?(?:cuenta|boleta|factura)|el total|todo)"
    private static let was = "(?:nos )?(?:salio|es|fue|son|dio|quedo|fueron|costo|salieron)(?: en)?(?: de)?"

    private static func bill(_ said: PlainText, _ region: String) -> PlanAsk? {
        if said.says("(?:me ayudas a |ayudame a |quiero |hay que |puedes |necesito )?(?:divide|divideme|dividir|dividamos|reparte|repartir|separa|separar|partir) (?:la |una |esta )?(?:cuenta|boleta)(?: (?:de|en) (?:el |la )?(?:restaurante|comida|cena|almuerzo))?(?: (?:entre|con) .{2,40})?"),
           !said.says(".*\\d.*") { return .split(nil) }
        if let parts = said.parts("(?:me ayudas a |ayudame a |quiero |hay que |puedes |necesito )?(?:divide|divideme|dividir|dividamos|reparte|repartir|separa|separar|partir) (?:la |una |esta )?(?:cuenta|boleta) (?:entre|en|para) \(count)\(tip)"),
           let people = number(parts[0]), (2...Split.most).contains(people) {
            return .split(Split(people: people, tip: percent([parts[1], parts[2], parts[3]])))
        }
        let ask = "(?:cuanto (?:es|son|seria|sale|toca|nos toca|paga cada uno|pagamos|hay que pagar|debe pagar cada uno)(?: (?:cada uno|por persona|por cabeza|a cada uno))?(?: si)? )?"
        // Dónde quedó cada cosa: la suma, cuántos son y la propina, que puede ir antes o después.
        let shapes: [(String, sum: Int, count: Int, tips: [Int])] = [
            ("(?:me ayudas a |ayudame a |quiero |hay que |puedes |necesito )?(?:divide|divideme|dividir|dividamos|reparte|repartir|separa|separar|partir)(?: \(what))?(?: de| que es| que son| que salio| que fue| que es de)? \(sum)\(tip) (?:entre|en|para) (?:los |las |nosotros )?\(count)\(tip)", 0, 4, [1, 2, 3, 5, 6, 7]),
            ("\(ask)(?:\(what) )?\(was) \(sum)\(tip)(?:,? y|,)? (?:somos|entre|eramos|fuimos|para) \(count)\(tip)", 0, 4, [1, 2, 3, 5, 6, 7]),
            ("\(ask)somos \(count)(?:,? y|,)? \(what) \(was) \(sum)\(tip)", 1, 0, [2, 3, 4]),
            ("\(ask)\(sum)\(tip) (?:entre|dividido(?: en| por| entre)?) \(count)\(tip)", 0, 4, [1, 2, 3, 5, 6, 7]),
        ]
        for shape in shapes {
            guard let parts = said.parts(shape.0) else { continue }
            guard let sum = Handy.sum(parts[shape.sum], region: region), sum.value > 0, let people = number(parts[shape.count]), (2...Split.most).contains(people) else { return nil }
            let own = Locale(identifier: "es_\(region)").currency?.identifier
            return .split(Split(total: sum.value, people: people, tip: percent(shape.tips.map { parts[$0] }), code: sum.code == own ? nil : sum.code))
        }
        return nil
    }

    /// «Con el 15 %», o «con propina» a secas: el 10.
    private static func percent(_ said: [String]) -> Int { min(said.compactMap { Int($0) }.first ?? (said.contains { AboutMe.fold($0) == "propina" } ? 10 : 0), 50) }

    private static func number(_ said: String) -> Int? {
        Int(said) ?? ["dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7, "ocho": 8, "nueve": 9, "diez": 10, "once": 11, "doce": 12][AboutMe.fold(said)]
    }

    // MARK: Cuando vea a alguien

    private static let sees = "(?:(?:vea|veo|visite|me encuentre|me tope)(?: con)? (?:a )?|(?:me (?:vea|junte|junto|reuna|encuentre|tope)|este|estoy|hable|hablo|almuerce|cene|salga) con )(?:al )?"
    private static let when = "(?:cuando|la proxima vez que|la siguiente vez que|apenas|en cuanto|el dia que)"
    private static let remind = "(?:(?:recuerdame|recuerda|acuerdame|acuerdate|avisame|hazme acordar|no olvidar|no olvidarme|que no se me olvide|no me dejes olvidar|tengo que|debo|hay que|quiero|anota|anotame)(?: de| que)?)"
    /// «Devolverle el libro», «preguntarle por el viaje», «el libro».
    private static let chore = #"(?:(?:\S+r(?:le|les|lo|la|los|las|me|se|selo|sela|selos|selas)?|pregunt\S+|lo de|la|el|los|las|sobre|que)\b.*)"#

    private static func mention(_ said: PlainText) -> PlanAsk? {
        if let parts = said.parts("(?:\(remind) )?\(when) \(sees)(.+?),? \(remind),? (\(chore))") { return mention(parts[0], parts[1]) }
        // Sin decir «recuérdame», solo si lo que sigue es algo que hacer: «Cuando vea a Ana, devolverle el libro».
        if let parts = said.parts(#"\#(when) \#(sees)(.+?), (\S+r(?:le|les|lo|la|los|las|selo|sela)\b.*)"#) { return mention(parts[0], parts[1]) }
        // «Recuérdame devolverle el libro a Ana cuando la vea».
        if let parts = said.parts("\(remind) (\(chore)) a (.+?),? \(when) (?:la|lo|le) (?:vea|veo|visite)") { return mention(parts[1], parts[0]) }
        if let parts = said.parts("\(remind) (\(chore)),? \(when) \(sees)(.+)") { return mention(parts[1], parts[0]) }
        if let parts = said.parts("(?:y )?que (?:cosas )?(?:tengo que|debo|hay que|tenia que|queria|quiero|me falta) (?:decir|decirle|preguntar|preguntarle|contar|contarle|pedir|pedirle|hablar|entregar|entregarle|devolver|devolverle)(?: a| con) (.+?)(?: cuando .+)?")
            ?? said.parts("(?:y )?que (?:cosas )?(?:tengo|tenia|hay) (?:pendientes?|anotad[oa]s?) (?:con|para) (.+)") { return HandyAsk.isSomeone(parts[0]) ? .mentions(who: HandyAsk.named(parts[0])) : nil }
        return nil
    }

    private static func mention(_ who: String, _ what: String) -> PlanAsk? {
        let text = AboutMe.fold(what), who = who.trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
        // «Que me llame», «que ella pague»: eso se conversa.
        guard HandyAsk.isSomeone(who), what.count <= 120, !text.hasPrefix("que "), text.range(of: #"\ba las? \d"#, options: .regularExpression) == nil else { return nil }
        return .mention(who: HandyAsk.named(who), what: Handy.title(Handy.yours(what)))
    }

    // MARK: Qué llevar

    private static let going = "(?:(?:siempre que|cada vez que|cuando|siempre) (?:(?:vaya|voy|tenga|tengo|haya|salga|salgo)(?: a| al| de)?|me toque|sea)|para(?: ir)?(?: a| al)?)"
    private static let often = "(?:siempre que|cada vez que|cuando) (?:(?:vaya|voy|tenga|tengo|haya|salga|salgo)(?: a| al| de)?|me toque)"
    private static let article = "(?:(?:el|la|los|las|mi|mis) )?"

    private static func kit(_ said: PlainText) -> PlanAsk? {
        let carries = "(?:llevo|tengo que llevar|hay que llevar|debo llevar|necesito llevar|llevar)"
        if let parts = said.parts("(?:siempre )?\(going) \(article)(.+?),? \(remind)(?: siempre)? (?:llevar|lleve|llevarme)(?: siempre)? (.+)") { return kit(parts[0], parts[1]) }
        if let parts = said.parts("\(going) \(article)(.+?),? (?:siempre \(carries)|\(carries) siempre) (.+)") { return kit(parts[0], parts[1]) }
        // Sin decir «siempre», solo lo que suena a costumbre: «para el cumpleaños llevo la torta» es una vez.
        if let parts = said.parts("(?:\(often)|para ir(?: a| al)?) \(article)(.+?),? \(carries) (.+)") { return kit(parts[0], parts[1]) }
        if let parts = said.parts("\(remind)(?: siempre)? (?:llevar|lleve|llevarme)(?: siempre)? (.+?),? (?:siempre que|cada vez que|cuando) (?:vaya|voy|tenga|tengo|haya|salga|salgo)(?: a| al| de)? \(article)(.+)") { return kit(parts[1], parts[0]) }
        if let parts = said.parts("(?:y )?que (?:cosas )?(?:tengo que llevar|hay que llevar|debo llevar|llevo|necesito llevar) (?:a|al|para|cuando voy a)(?: ir a)? \(article)(.+)") { return .carry(parts[0]) }
        return nil
    }

    private static func kit(_ what: String, _ said: String) -> PlanAsk? {
        let plain = AboutMe.fold(what), things = Self.things(in: said)
        // «Para mañana», «para el viernes»: eso es una vez, y va con la agenda. «Cuando llueva»: no se sabe.
        guard plain.split(separator: " ").count <= 5, !HandyAsk.isTime(plain), plain.range(of: #"\b(?:hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|llueva|semana|mes|ano)\b|\d"#, options: .regularExpression) == nil,
              !things.isEmpty, things.count <= 12, things.allSatisfy({ $0.count <= 50 }) else { return nil }
        // «Llevar a los niños», «llevar el auto al taller»: no es algo que se eche al bolso.
        guard !things.contains(where: { AboutMe.fold($0).range(of: #"^(?:a|al) |\b(?:auto|perro|gato|ninos?|ninas?|hijos?|hijas?)\b|\ba las? \d"#, options: .regularExpression) != nil }) else { return nil }
        return .kit(what: Handy.title(what), things: things)
    }

    /// «Toalla, los lentes y el gorro» → cada una como la dijo.
    static func things(in said: String) -> [String] {
        said.replacingOccurrences(of: #"\s+(?:y|e|más|mas)\s+"#, with: ",", options: [.regularExpression, .caseInsensitive]).split(separator: ",")
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .")) }.filter { !$0.isEmpty }
            .map { Handy.yours($0.prefix(1).lowercased() + $0.dropFirst()) }
    }

    // MARK: Juntarse

    private static let doing = #"(juntarme|juntarnos|juntar|reunir|reunirme|reunirnos|reunion|verme|vernos|ver|tomar (?:un |una |el )?\S+|tomarme (?:un |una )?\S+|(?:un |una )?(?:cafe|almuerzo|cena|reunion|llamada|videollamada)|almorzar|cenar|comer|desayunar|hablar(?: por telefono)?|conversar|salir|trabajar|ir (?:al|a la|a) \S+(?: \S+)?)"#
    private static let span = #"(?: (esta semana|(?:la )?(?:proxima|otra|siguiente) semana|la semana que viene|(?:este|el|el proximo) (?:fin de semana|finde)|pronto|estos dias|uno de estos dias))?"#

    private static func meeting(_ said: PlainText) -> PlanAsk? {
        let spot = "(?:(?:una|un|unas|unos|algun|alguna|tres|varias|buena|buen) )*(?:horas?|horarios?|espacios?|ratos?|ratitos?|huecos?|momentos?|dias?|fechas?)(?: libres?)?(?: en mi agenda)?"
        let looks = "(?:busca|buscame|buscar|encuentra|encuentrame|dame|propon|proponme|ve|mira|necesito|quiero|hay|tengo|sugiereme|sugiere)"
        if let parts = said.parts("(?:me )?\(looks) \(spot)\(span) (?:para|donde pueda|en que pueda|y) (?:poder )?\(doing)(?: con| a| al) (.+?)\(span)") { return meet(parts[2], parts[1], parts[0] + parts[3]) }
        if let parts = said.parts("(?:cuando|que dia|que dias|a que hora|en que momento) (?:me |nos )?(?:puedo|podria|podemos|podriamos|conviene|alcanzo a)\(span) \(doing)(?: con| a| al) (.+?)\(span)") { return meet(parts[2], parts[1], parts[0] + parts[3]) }
        if let parts = said.parts("(?:quiero|quisiera|me gustaria|necesito|hay que|tengo que) (juntarme|reunirme|tomar(?:me)? un cafe|tomarnos un cafe) con (.+?)\(span)") { return meet(parts[1], parts[0], parts[2]) }
        return nil
    }

    private static func meet(_ who: String, _ plan: String, _ span: String) -> PlanAsk? {
        let when = AboutMe.fold(span), text = AboutMe.fold(who)
        // «Con Ana mañana», «con Ana a las 5»: ya dijo cuándo, y eso se agenda.
        guard HandyAsk.isSomeone(who), text.range(of: #"\b(?:hoy|manana|pasado|lunes|martes|miercoles|jueves|viernes|sabado|domingo|a las?|en la|por la)\b|\d"#, options: .regularExpression) == nil else { return nil }
        let time: Meetup.When = when.contains("fin") ? .weekend : when.contains("proxima") || when.contains("otra") || when.contains("siguiente") || when.contains("viene") ? .nextWeek : when.contains("esta semana") ? .week : .soon
        let known = Meetup.plan(plan), name = known.name == Handy.title(plan) ? Handy.title(plan) : known.name
        return .meet(who: HandyAsk.named(who), plan: name, when: time)
    }

    // MARK: Lo que vence

    private static let ends = "(?:se )?(?:me )?(?:vence|vencen|caduca|caducan|expira|expiran|vencera|venceran|caducara)"

    private static func expiry(_ said: PlainText, _ now: Date, _ calendar: Calendar) -> PlanAsk? {
        func read(_ what: String, _ day: String) -> PlanAsk? {
            // Una tarea o una cuenta que vence es un plazo, y eso va en las tareas.
            guard Expiring.kind(what) != .other, what.count <= 60, let day = SaidDay.read(day, now: now, calendar: calendar) else { return nil }
            return .expires(what: Handy.title(Handy.yours(what)), day: day.date, isMonth: day.isMonth)
        }
        let lead = "(?:(?:anota|anotame|recuerda|recuerdame|guarda|ojo|acuerdate|avisame)(?: de)?(?: que)?[ ,:]+)?"
        for pattern in ["\(lead)((?:mi|mis|el|la|los|las|un|una) .+?) \(ends)(?: el dia)? (.+)", "\(lead)\(ends) ((?:mi|mis|el|la|los|las) .+?) ((?:el|en|a|hoy|manana|pasado|este|dentro) ?.*)",
                        "\(lead)((?:mi|el|la|los|las) .+?) (?:es valid[oa]|son valid[oa]s|vale|dura|duran|sirve|sirven|llega|termina) hasta (.+)"] {
            guard let parts = said.parts(pattern) else { continue }
            if let found = read(parts[0], parts[1]) { return found }
        }
        if said.says("(?:dime |y )?que (?:cosas )?(?:se )?(?:me )?(?:vence|vencen|caduca|caducan)(?: (?:pronto|este mes|luego|este ano|ahora))?") { return .whenExpires(nil) }
        if let parts = said.parts("(?:dime |y )?(?:cuando|que dia|en que fecha) \(ends) (.+)") { return .whenExpires(parts[0]) }
        if let parts = said.parts("(?:ya )?(?:renove|actualice|cambie|saque(?: de nuevo)?) ((?:mi|el|la|los|las) .+)") { return Expiring.kind(parts[0]) == .other ? nil : .renewed(parts[0]) }
        return nil
    }
}
