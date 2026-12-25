import Foundation

/// Lo que dicen los avisos de Focus. No muestran el título pelado de la
/// actividad: le hablan a la persona con una frase completa («Recuerda que
/// tienes que ir a buscar a tu hermano.»). El texto depende de qué es, de
/// cuánto falta y del estilo elegido para el asistente (Ajustes → Asistente).
/// Funciones puras: todo se arma en el iPhone, sin IA.
enum NotificationCopy {
    /// «Llegaste a tu casa» · «Recuerda que tienes que sacar la ropa.»
    static func place(title: String, headline: String) -> Text {
        let body = switch SpokenTitle(title) {
        case .action(let text): "Recuerda que tienes que \(text)."
        case .thing(let text): "Recuerda: \(text)."
        case .quoted(let text): text.isEmpty ? "Tienes algo que hacer aquí." : "Recuerda: \(text)."
        }
        return Text(title: headline, subtitle: "", body: body)
    }

    struct Text: Equatable {
        var title: String
        var subtitle: String
        var body: String
    }

    /// El aviso respecto de la hora de la actividad o del vencimiento.
    enum Moment: Equatable {
        /// Falta más de media hora.
        case far
        /// Faltan entre 6 y 30 minutos.
        case near
        /// Faltan 5 minutos o menos.
        case imminent
        /// Es la hora.
        case start
        /// La hora ya pasó: un aviso que se pospuso.
        case late
    }

    static func moment(minutesBefore: Int) -> Moment {
        switch minutesBefore {
        case ..<0: return .late
        case 0: return .start
        case 1...5: return .imminent
        case 6...30: return .near
        default: return .far
        }
    }

    /// Minutos enteros entre el aviso y la hora de la que avisa.
    static func minutes(from fireDate: Date, to moment: Date) -> Int {
        Int((moment.timeIntervalSince(fireDate) / 60).rounded())
    }

    // MARK: Actividades de la agenda

    /// El aviso de una actividad, dicho como lo diría una persona: arriba,
    /// cuánto falta; debajo, una frase completa («Recuerda que tienes que ir a
    /// buscar a tu hermano.») y, si viene al caso, una línea propia del tipo
    /// de actividad. Una nota que la persona escribió para ese aviso va tal
    /// cual, en lugar de esa línea.
    static func event(title: String, section: EventSection, isReminder: Bool, fireDate: Date, start: Date,
                      note: String? = nil, location: String? = nil, style: NovaPersonality, name: String? = nil,
                      calendar: Calendar = .current, locale: Locale = .current) -> Text {
        let minutesBefore = minutes(from: fireDate, to: start)
        let state = moment(minutesBefore: minutesBefore)
        let spoken = SpokenTitle(title)
        let person = style == .cercana ? PersonalGreeting.preferred(name) : nil
        let at = dayAndClock(start, from: fireDate, calendar: calendar, locale: locale)

        let headline: String
        var sentence: String
        switch state {
        case .far, .near, .imminent:
            headline = lead(minutesBefore)
            sentence = remember("\(at) \(spoken.obligation)", name: person)
        case .start where spoken.wakesUp, .late where spoken.wakesUp:
            // A quien duerme no se le recuerda que tiene que despertar: «Es hora de despertarte».
            headline = "Es hora de \(spoken.pursuit)"
            let clock = atClock(fireDate, locale: locale, timeZone: calendar.timeZone).dropFirst(2)
            let time = (clock.hasPrefix("las") ? "son " : "es ") + clock
            sentence = closed(person.map { "\($0), \(time)" } ?? time.prefix(1).uppercased() + time.dropFirst())
        case .start:
            // Nunca «Ahora» a secas: el sistema ya lo pone como hora del aviso.
            headline = isReminder ? "Ya es hora" : "Empieza ahora"
            sentence = remember(spoken.obligation, name: person)
        case .late:
            headline = isReminder ? "Sigue pendiente" : "Ya empezó"
            sentence = remember(spoken.obligation, name: person) + " " + closed(isReminder ? "Era \(at)" : "Empezó \(at)")
        }
        let go = [.start, .late].contains(state)
        var lines: [String] = []
        if let note = clean(note) {
            lines = [sentence, "Tu nota: \(note)"]
        } else {
            if !(go && spoken.wakesUp), let tip = eventTip(isReminder ? .reminder : section, go: go, style: style) { sentence += " " + tip }
            lines = [sentence]
        }
        if let place = clean(location) { lines.append("Lugar: \(place)") }
        return Text(title: headline, subtitle: "", body: lines.joined(separator: "\n"))
    }

    /// «Recuerda que …» o, con nombre, «Martín, recuerda que …».
    private static func remember(_ what: String, name: String?) -> String {
        closed((name.map { "\($0), recuerda que " } ?? "Recuerda que ") + what)
    }

    /// Cierra la frase con un punto, salvo que ya termine en uno: con reloj
    /// de 12 horas la hora acaba en «p. m.» y no lleva otro.
    private static func closed(_ text: String) -> String {
        text.hasSuffix(".") ? text : text + "."
    }

    /// «En 10 minutos», «En 1 hora», «En 1 h 30 min», «En 2 días».
    static func lead(_ minutes: Int) -> String {
        if minutes < 60 { return minutes == 1 ? "En 1 minuto" : "En \(minutes) minutos" }
        if minutes % 1_440 == 0 {
            let days = minutes / 1_440
            return days == 1 ? "En 1 día" : "En \(days) días"
        }
        let hours = minutes / 60, rest = minutes % 60
        if rest == 0 { return hours == 1 ? "En 1 hora" : "En \(hours) horas" }
        return "En \(hours) h \(rest) min"
    }

    /// «a las 15:00»; si el aviso suena otro día, «mañana a las 9:00» o «el
    /// viernes a las 9:00».
    static func dayAndClock(_ date: Date, from fireDate: Date, calendar: Calendar = .current,
                            locale: Locale = .current) -> String {
        let time = atClock(date, locale: locale, timeZone: calendar.timeZone)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: fireDate),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case ...0: return time
        case 1: return "mañana \(time)"
        case 2...6:
            var style = Date.FormatStyle.dateTime.weekday(.wide)
            style.locale = locale
            style.timeZone = calendar.timeZone
            style.calendar = calendar
            return "el \(date.formatted(style).lowercased()) \(time)"
        default:
            var style = Date.FormatStyle.dateTime.day().month(.wide)
            style.locale = locale
            style.timeZone = calendar.timeZone
            style.calendar = calendar
            return "el \(date.formatted(style)) \(time)"
        }
    }

    /// Una línea corta por tipo de actividad y por estilo, después de la
    /// frase principal. `go`: ya es la hora. Sin adjetivos con género: Focus
    /// no sabe cómo tratar a cada persona. `nil`: ese estilo no agrega nada.
    private static func eventTip(_ section: EventSection, go: Bool, style: NovaPersonality) -> String? {
        switch (section, style, go) {
        case (.foco, .focus, false): return "Deja a mano lo que vas a necesitar."
        case (.foco, .focus, true): return "Silencia lo demás."
        case (.foco, .cercana, false): return "Ve cerrando lo que tengas abierto."
        case (.foco, .cercana, true): return "Este rato es para ti."
        case (.foco, .estrategica, false): return "Define qué quieres tener terminado al salir."
        case (.foco, .estrategica, true): return "Una sola meta para este bloque: empieza por lo más difícil."
        case (.foco, .exigente, false): return "Decide ahora qué vas a terminar."
        case (.foco, .exigente, true): return "Empieza ya. Lo demás espera."

        case (.reunion, .focus, false): return "Repasa lo clave antes de entrar."
        case (.reunion, .focus, true): return "Entra con lo clave en mente."
        case (.reunion, .cercana, false): return "Una pasada rápida a lo importante y llegas con calma."
        case (.reunion, .cercana, true): return "Te va a ir bien."
        case (.reunion, .estrategica, false): return "Entra con el punto decisivo ya pensado."
        case (.reunion, .estrategica, true): return "Abre con lo que necesitas resolver."
        case (.reunion, .exigente, false): return "No entres sin saber qué quieres lograr."
        case (.reunion, .exigente, true): return "Entra con todo listo."

        case (.personal, .focus, false): return "Calcula el tiempo para llegar."
        case (.personal, .focus, true): return nil
        case (.personal, .cercana, false): return "Ve soltando lo demás con calma."
        case (.personal, .cercana, true): return "Ve con calma."
        case (.personal, .estrategica, false): return "Cierra lo que tengas a medias y sal con margen."
        case (.personal, .estrategica, true): return "Llegar a tiempo también es parte del plan."
        case (.personal, .exigente, false): return "Sal a tiempo. No lo dejes para el último minuto."
        case (.personal, .exigente, true): return "Es ahora."

        case (.estudio, .focus, false): return "Ten a mano tus apuntes."
        case (.estudio, .focus, true): return "Sin distracciones."
        case (.estudio, .cercana, false): return "Prepara tus cosas con calma."
        case (.estudio, .cercana, true): return "Paso a paso."
        case (.estudio, .estrategica, false): return "Elige el tema que más te rinde hoy."
        case (.estudio, .estrategica, true): return "Empieza por lo que más pesa."
        case (.estudio, .exigente, false): return "Apuntes listos y teléfono lejos."
        case (.estudio, .exigente, true): return "Nada de cinco minutos más. A estudiar."

        case (.descanso, .focus, false): return "Ve cerrando lo que estás haciendo."
        case (.descanso, .focus, true): return "Te toca parar."
        case (.descanso, .cercana, false): return "Te lo ganaste."
        case (.descanso, .cercana, true): return "Suelta todo un rato y respira."
        case (.descanso, .estrategica, false): return "Cierra el punto en que estás para descansar de verdad."
        case (.descanso, .estrategica, true): return "Descansar ahora te rinde después."
        case (.descanso, .exigente, false): return "Descansar también se cumple."
        case (.descanso, .exigente, true): return "Suelta el trabajo. Va en serio."

        case (.entrenamiento, .focus, false): return "Ropa y agua a mano."
        case (.entrenamiento, .focus, true): return "A moverte."
        case (.entrenamiento, .cercana, false): return "Ve preparando tus cosas: te va a hacer bien."
        case (.entrenamiento, .cercana, true): return "Hoy también cuenta."
        case (.entrenamiento, .estrategica, false): return "Hidrátate y deja el equipo a mano."
        case (.entrenamiento, .estrategica, true): return "La constancia suma más que la intensidad."
        case (.entrenamiento, .exigente, false): return "Ropa lista. Hoy no se falta."
        case (.entrenamiento, .exigente, true): return "Sin excusas. A entrenar."

        case (.reminder, .focus, _): return nil
        case (.reminder, .cercana, false): return "Te aviso con tiempo."
        case (.reminder, .cercana, true): return "Que no se te pase."
        case (.reminder, .estrategica, false): return "Prepara lo necesario para resolverlo de una vez."
        case (.reminder, .estrategica, true): return "Hazlo ahora y sácalo de tu lista."
        case (.reminder, .exigente, false): return "No lo dejes pasar."
        case (.reminder, .exigente, true): return "Hazlo ahora, no después."
        }
    }

    // MARK: Pendientes con hora

    /// El aviso de un pendiente que está por vencer.
    static func task(title: String, fireDate: Date, dueAt: Date, style: NovaPersonality, name: String? = nil,
                     calendar: Calendar = .current, locale: Locale = .current) -> Text {
        let minutesBefore = minutes(from: fireDate, to: dueAt)
        let state = moment(minutesBefore: minutesBefore)
        let spoken = SpokenTitle(title)
        let person = style == .cercana ? PersonalGreeting.preferred(name) : nil
        let at = dayAndClock(dueAt, from: fireDate, calendar: calendar, locale: locale)
        // «a las 17:00» → «antes de las 17:00»; «mañana a las 0:10» → «antes de mañana a las 0:10».
        let before: String
        if at.hasPrefix("a la") {
            before = "antes de " + at.dropFirst(2)
        } else if at.hasPrefix("el ") {
            before = "antes del " + at.dropFirst(3)
        } else {
            before = "antes de " + at
        }

        let headline: String
        var sentence: String
        switch (state, spoken) {
        case (.far, .action), (.near, .action), (.imminent, .action):
            sentence = remember("\(spoken.obligation) \(before)", name: person)
        case (.far, _), (.near, _), (.imminent, _):
            sentence = remember("\(spoken.named) vence \(at)", name: person)
        case (.start, .action):
            sentence = remember(spoken.obligation, name: person) + " Se cumple el plazo."
        case (.start, _):
            sentence = remember("\(spoken.named) vence ahora", name: person)
        case (.late, .action):
            sentence = remember(spoken.obligation, name: person) + " " + closed("El plazo venció \(at)")
        case (.late, _):
            sentence = remember("\(spoken.named) venció \(at)", name: person)
        }
        switch state {
        case .far, .near, .imminent:
            let wait = lead(minutesBefore)
            headline = "Vence " + wait.prefix(1).lowercased() + wait.dropFirst()
        case .start: headline = "Vence ahora"
        case .late: headline = "Ya venció"
        }
        let tip: String?
        switch (style, [.start, .late].contains(state)) {
        case (.focus, _): tip = nil
        case (.cercana, false): tip = "Todavía estás a tiempo."
        case (.cercana, true): tip = "Si no alcanzaste, dale otra fecha sin culpa."
        case (.estrategica, false): tip = "Si no alcanzas, muévelo ahora y no después."
        case (.estrategica, true): tip = "Decide: terminarlo ya o darle una nueva fecha."
        case (.exigente, false): tip = "Empieza ya: todavía llegas."
        case (.exigente, true): tip = "Termínalo hoy o ponle fecha ahora mismo."
        }
        if let tip { sentence += " " + tip }
        return Text(title: headline, subtitle: "", body: sentence)
    }

    // MARK: Resumen de la mañana

    /// Lo que un día trae, visto a la hora del resumen.
    struct DayOverview: Equatable {
        /// Actividades con horario que todavía no terminan.
        var commitments = 0
        /// Recordatorios puntuales que faltan.
        var reminders = 0
        /// Pendientes que vencen ese día.
        var tasks = 0
        /// Pendientes que vencían antes y siguen sin hacer.
        var overdue = 0
        /// Lo primero que viene, si hay algo con hora.
        var firstTitle: String?
        var firstStart: Date?

        var isEmpty: Bool { commitments == 0 && reminders == 0 && tasks == 0 }
    }

    /// «Buenos días, Martín» · «Lunes, 21 de diciembre» · «Hoy tienes 3
    /// compromisos y 2 pendientes. Lo primero es «…» a las 10:00.»
    static func summary(_ day: DayOverview, at date: Date, name: String?, style: NovaPersonality,
                        calendar: Calendar = .current, locale: Locale = .current) -> Text {
        var dateStyle = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
        dateStyle.locale = locale
        dateStyle.timeZone = calendar.timeZone
        dateStyle.calendar = calendar
        let dateLine = date.formatted(dateStyle)

        var lines: [String] = []
        let parts = [count(day.commitments, "compromiso", "compromisos"),
                     count(day.reminders, "recordatorio", "recordatorios"),
                     count(day.tasks, "tarea", "tareas")].compactMap { $0 }
        lines.append(parts.isEmpty ? "Hoy no tienes nada en la agenda." : "Hoy tienes \(list(parts)).")
        if let title = clean(day.firstTitle), let start = day.firstStart {
            lines.append(closed("Lo primero es «\(title)» \(atClock(start, locale: locale, timeZone: calendar.timeZone))"))
        }
        if day.overdue > 0 {
            lines.append(day.overdue == 1 ? "Tienes 1 tarea atrasada." : "Tienes \(day.overdue) tareas atrasadas.")
        }
        switch (style, day.isEmpty) {
        case (.focus, _): break
        case (.cercana, false): lines.append("Que tengas un buen día.")
        case (.cercana, true): lines.append("Un día para ir a tu ritmo.")
        case (.estrategica, false): lines.append("Elige lo que no puede quedar para mañana.")
        case (.estrategica, true): lines.append("Buen día para adelantar lo que venías postergando.")
        case (.exigente, false): lines.append("Parte por lo que menos ganas te da.")
        case (.exigente, true): lines.append("Día libre no es día perdido: elige una cosa y termínala.")
        }
        return Text(title: PersonalGreeting.text(name: name, at: date, calendar: calendar),
                    subtitle: dateLine.prefix(1).uppercased() + dateLine.dropFirst(),
                    body: lines.joined(separator: " "))
    }

    // MARK: Detalles

    /// La hora como la muestra el iPhone de la persona (12 o 24 horas).
    static func clock(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.locale = locale
        style.timeZone = timeZone
        return date.formatted(style)
    }

    /// «a las 15:00», «a la 1:00 p. m.».
    static func atClock(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let time = clock(date, locale: locale, timeZone: timeZone)
        let hour = time.prefix { $0.isNumber }
        return (hour == "1" || hour == "01" ? "a la " : "a las ") + time
    }

    private static func clean(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    private static func count(_ value: Int, _ singular: String, _ plural: String) -> String? {
        value <= 0 ? nil : (value == 1 ? "1 \(singular)" : "\(value) \(plural)")
    }

    /// «a», «a y b», «a, b y c».
    private static func list(_ parts: [String]) -> String {
        guard parts.count > 1, let last = parts.last else { return parts.first ?? "" }
        return parts.dropLast().joined(separator: ", ") + " y " + last
    }
}

/// El título de una actividad o de un pendiente, listo para decirse dentro de
/// una frase. Sin IA: reglas simples y, ante la duda, se cita tal cual, que
/// siempre queda bien.
enum SpokenTitle: Equatable {
    /// Empieza con un verbo en infinitivo: «ir a buscar a tu hermano».
    case action(String)
    /// Empieza con un sustantivo habitual de una agenda o con un artículo:
    /// «reunión con Ana», «la clase de inglés».
    case thing(String)
    /// Cualquier otra cosa, tal como se escribió.
    case quoted(String)

    init(_ raw: String) {
        var title = raw.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
        while let last = title.last, ".…;,:".contains(last) { title.removeLast() }
        self = Self.unwrapped(title) ?? Self.classify(title)
    }

    /// «Tengo que pagar la luz», «Recordar llevar paraguas», «No olvidar
    /// llamar a Ana»: lo que importa es lo que viene después.
    private static func unwrapped(_ title: String) -> SpokenTitle? {
        let lower = title.lowercased()
        guard lower.count == title.count else { return nil }
        for (lead, acceptsThing) in leads where lower.hasPrefix(lead) {
            let inner = classify(String(title.dropFirst(lead.count)))
            switch inner {
            case .action: return inner
            case .thing: if acceptsThing { return inner }
            case .quoted: break
            }
        }
        return nil
    }

    private static func classify(_ title: String) -> SpokenTitle {
        guard !title.isEmpty else { return .quoted("") }
        let words = title.split(separator: " ").map(String.init)
        let first = words[0]
        let rest = words.dropFirst().map(spoken)
        func joined(_ head: String) -> String { ([head] + rest).joined(separator: " ") }
        guard first.allSatisfy(\.isLetter), !speaksOfOneself(words) else { return .quoted(title) }
        let lower = first.lowercased()
        let plain = lower.folding(options: .diacriticInsensitive, locale: Locale(identifier: "es"))
        if let verb = infinitive(lower, plain: plain) { return .action(joined(verb)) }
        if let verb = command(lower, next: words.dropFirst().first?.lowercased()) { return .action(joined(verb)) }
        if let article = articles[plain] { return .thing(joined(article)) }
        if nouns.contains(plain) { return .thing(joined(lower)) }
        return .quoted(title)
    }

    /// «tienes que ir a buscar a tu hermano», «tienes reunión con Ana»,
    /// «tienes «Charla TED»».
    var obligation: String {
        switch self {
        case .action(let text): return "tienes que \(text)"
        case .thing(let text): return "tienes \(text)"
        case .quoted(let text): return text.isEmpty ? "tienes un aviso de Focus" : "tienes «\(text)»"
        }
    }

    /// Dicho como costumbre: «sueles entrenar piernas», «sueles tener reunión
    /// de equipo», «sueles tener «Fútbol 5»».
    var usual: String {
        switch self {
        case .action(let text): return "sueles \(text)"
        case .thing(let text): return "sueles tener \(text)"
        case .quoted(let text): return text.isEmpty ? "sueles tener algo" : "sueles tener «\(text)»"
        }
    }

    /// El título como nombre de algo: «Enviar informe» → «tu tarea de
    /// enviar informe»; lo demás, citado.
    var named: String {
        switch self {
        case .action(let text): return "tu tarea de \(text)"
        case .thing(let text): return "«\(text.prefix(1).uppercased() + text.dropFirst())»"
        case .quoted(let text): return text.isEmpty ? "una tarea" : "«\(text)»"
        }
    }

    /// El título entre comillas, hablándole a la persona: «Ir a buscar a tu hermano».
    var cited: String {
        switch self {
        case .action(let text), .thing(let text): return "«\(text.prefix(1).uppercased() + text.dropFirst())»"
        case .quoted(let text): return text.isEmpty ? "algo" : "«\(text)»"
        }
    }

    /// «Despertarme», «Levantarme temprano».
    var wakesUp: Bool {
        guard case .action(let text) = self else { return false }
        return ["despertar", "levantarte"].contains(where: text.hasPrefix)
    }

    /// Lo que se puede hacer con un pendiente: «terminar el informe», «avanzar con «Informe»».
    var pursuit: String {
        if case .action(let text) = self { return text }
        return "avanzar con \(self == .quoted("") ? "una tarea" : cited)"
    }

    /// El infinitivo en minúsculas y hablándole a la persona («ducharme» →
    /// «ducharte»; «llamarla» queda igual), o `nil` si la palabra no es
    /// claramente un infinitivo.
    private static func infinitive(_ lower: String, plain: String) -> String? {
        guard !notVerbs.contains(plain), !nouns.contains(plain) else { return nil }
        func looksInfinitive(_ word: String) -> Bool {
            guard word.count >= 2, ["ar", "er", "ir", "ír"].contains(where: word.hasSuffix) else { return false }
            // Un infinitivo solo lleva tilde en «-ír» (reír, oír): «súper» o «líder» no lo son.
            return !word.dropLast(2).contains(where: { "áéíóú".contains($0) })
        }
        if looksInfinitive(lower) { return lower }
        for (ending, spoken) in pronouns where lower.count > ending.count && lower.hasSuffix(ending) {
            let base = String(lower.dropLast(ending.count))
            // «Carla» o «Carlos» no son «car» más un pronombre: la base tiene que ser un verbo de verdad.
            guard looksInfinitive(base), base.count >= 4 || ["ir", "dar", "ver"].contains(base),
                  !notVerbs.contains(String(plain.dropLast(ending.count))) else { continue }
            return base + spoken
        }
        return nil
    }

    /// Una orden en «tú» («Llama a mamá», «Paga la luz») dicha en infinitivo.
    private static func command(_ lower: String, next: String?) -> String? {
        // «Toma de muestras», «Entrega de informe»: ahí es un sustantivo.
        if let next, ["de", "del"].contains(next) { return nil }
        if let verb = commands[lower] { return verb }
        // Estas también son sustantivos («Compra semanal», «Visita médica»):
        // solo cuentan como orden si lo que sigue es su objeto.
        if let verb = nounLikeCommands[lower], let next, objectStarters.contains(next) { return verb }
        return nil
    }

    /// El verbo de la persona también puede venir después: «Ir a cortarme el
    /// pelo», «Levantarme y ducharme». «Informe» o «confirme» quedan igual.
    private static func spoken(_ word: String) -> String {
        let bare = word.hasSuffix(",") ? String(word.dropLast()) : word
        // Con mayúscula es un nombre: «Llamar a Guilherme».
        if bare.hasSuffix("me"), bare.first?.isLowercase == true,
           let verb = infinitive(bare, plain: bare) { return verb + word.dropFirst(bare.count) }
        return secondPerson(word)
    }

    /// «Avisar que me atraso»: cambiar solo el «me» diría «avisar que te atraso».
    private static func speaksOfOneself(_ words: [String]) -> Bool {
        for (index, word) in words.enumerated() where word.lowercased() == "me" {
            let next = words[(index + 1)...].first { !["lo", "la", "los", "las"].contains($0.lowercased()) }?.lowercased() ?? ""
            if ["o", "oy", "é", "í"].contains(where: next.hasSuffix) { return true }
        }
        return false
    }

    /// En la frase habla Focus: lo que la persona escribió sobre sí misma
    /// («mi hermano») pasa a segunda persona («tu hermano»).
    static func secondPerson(_ word: String) -> String {
        switch word {
        case "mi": return "tu"
        case "mis": return "tus"
        case "mí": return "ti"
        case "me": return "te"
        case "conmigo": return "contigo"
        default: return word
        }
    }

    /// Pronombres pegados al infinitivo y cómo quedan cuando habla Focus.
    private static let pronouns = [("me", "te"), ("te", "te"), ("se", "te"), ("nos", "nos"), ("los", "los"),
                                   ("las", "las"), ("les", "les"), ("lo", "lo"), ("la", "la"), ("le", "le")]

    /// Con qué empieza un título que en realidad nombra otra cosa, y si lo
    /// que sigue puede ser un sustantivo («Tengo dentista»).
    private static let leads: [(String, Bool)] = [
        ("tengo que ", false), ("tienes que ", false), ("hay que ", false), ("debo ", false), ("debes ", false),
        ("recordar ", false), ("recuerda ", false), ("recordarme ", false), ("acordarme de ", false),
        ("acuérdate de ", false), ("no olvidar ", false), ("no olvides ", false), ("recordatorio: ", true),
        ("recordatorio de ", true), ("recordatorio ", true), ("tengo ", true), ("tienes ", true),
    ]

    /// Órdenes en «tú» que no se confunden con un sustantivo. Con sus tildes.
    private static let commands: [String: String] = [
        "llama": "llamar", "paga": "pagar", "saca": "sacar", "lleva": "llevar", "toma": "tomar", "bebe": "beber",
        "come": "comer", "lava": "lavar", "riega": "regar", "bota": "botar", "devuelve": "devolver",
        "renueva": "renovar", "imprime": "imprimir", "descansa": "descansar", "medita": "meditar",
        "respira": "respirar", "estira": "estirar", "lee": "leer", "escribe": "escribir", "responde": "responder",
        "contesta": "contestar", "confirma": "confirmar", "cancela": "cancelar", "prepara": "preparar",
        "termina": "terminar", "estudia": "estudiar", "revisa": "revisar", "envía": "enviar", "envia": "enviar",
        "manda": "mandar", "pide": "pedir", "haz": "hacer", "pon": "poner", "busca": "buscar", "recoge": "recoger",
        "retira": "retirar", "avisa": "avisar", "trae": "traer", "deja": "dejar", "pasa": "pasar",
        "camina": "caminar", "arregla": "arreglar", "coordina": "coordinar", "cotiza": "cotizar",
        "transfiere": "transferir", "deposita": "depositar", "inscribe": "inscribir", "postula": "postular",
        "felicita": "felicitar", "saluda": "saludar", "acompaña": "acompañar", "cuida": "cuidar", "pasea": "pasear",
        "alimenta": "alimentar", "practica": "practicar", "trabaja": "trabajar", "duerme": "dormir",
        "entrena": "entrenar", "ordena": "ordenar", "guarda": "guardar", "apaga": "apagar", "enciende": "encender",
        "cierra": "cerrar", "abre": "abrir", "sube": "subir", "actualiza": "actualizar", "instala": "instalar",
        "respalda": "respaldar", "agrega": "agregar", "anota": "anotar", "cambia": "cambiar", "vende": "vender",
    ]

    /// Órdenes que también son sustantivos.
    private static let nounLikeCommands: [String: String] = [
        "compra": "comprar", "visita": "visitar", "consulta": "consultar", "entrega": "entregar",
        "reserva": "reservar", "firma": "firmar", "agenda": "agendar", "cocina": "cocinar", "limpia": "limpiar",
        "ayuda": "ayudar", "completa": "completar", "llena": "llenar", "cobra": "cobrar", "carga": "cargar",
        "descarga": "descargar", "pregunta": "preguntar", "junta": "juntar", "corta": "cortar", "pinta": "pintar",
        "plancha": "planchar", "marca": "marcar",
    ]

    /// Con qué empieza el objeto de una orden: «la luz», «a mamá», «tu pieza».
    private static let objectStarters: Set<String> = [
        "a", "al", "el", "la", "los", "las", "un", "una", "unos", "unas", "mi", "mis", "tu", "tus", "su", "sus",
        "lo", "le", "les", "algo", "todo", "toda", "todos", "todas", "este", "esta", "ese", "esa", "estos", "estas",
        "esos", "esas",
    ]

    private static let articles = ["el": "el", "la": "la", "los": "los", "las": "las", "un": "un", "una": "una",
                                   "unos": "unos", "unas": "unas", "mi": "tu", "mis": "tus", "tu": "tu", "tus": "tus"]

    /// Con qué suele empezar una actividad de la agenda. Comparadas sin tildes.
    private static let nouns: Set<String> = [
        "reunion", "reuniones", "clase", "clases", "cita", "almuerzo", "cena", "desayuno", "once", "cafe", "brunch",
        "entrenamiento", "entreno", "gimnasio", "gym", "futbol", "partido", "examen", "examenes", "prueba", "control",
        "presentacion", "exposicion", "dentista", "medico", "doctor", "doctora", "pediatra", "psicologo",
        "psicologa", "terapia", "kinesiologo", "kinesiologa", "nutricionista", "oculista", "veterinario", "peluqueria",
        "barberia", "cumpleanos", "fiesta", "asado", "comida", "llamada", "videollamada", "turno", "trabajo", "estudio",
        "viaje", "vuelo", "paseo", "sesion", "taller", "curso", "charla", "junta", "visita", "compras", "pago",
        "tramite", "tramites", "ensayo", "misa", "siesta", "descanso", "pausa", "yoga", "pilates", "natacion",
        "trote", "caminata", "lectura", "tarea", "tareas", "proyecto", "entrevista", "hora", "seminario", "conferencia",
        "webinar", "capacitacion", "evaluacion", "tutoria", "ayudantia", "laboratorio", "catedra", "recital", "concierto",
        "cine", "teatro", "pelicula", "boda", "matrimonio", "bautizo", "graduacion", "aniversario", "funeral", "mudanza",
        "limpieza", "aseo", "revision", "mantencion", "mantenimiento", "reparacion", "inspeccion", "auditoria", "crossfit",
        "boxeo", "baile", "danza", "zumba", "spinning", "bicicleta", "tenis", "padel", "basquetbol", "voleibol", "golf",
        "rugby", "hockey", "karate", "judo", "escalada", "surf", "trekking", "masaje", "manicure", "vacuna", "ecografia",
        "radiografia", "operacion", "cirugia", "chequeo", "consulta", "guardia", "bloque", "foco", "tiempo", "rato",
        "salida", "regreso", "vuelta", "ida", "retiro", "despedida", "bienvenida", "celebracion", "ceremonia",
        "almuerzos", "feria", "tesis", "certamen", "interrogacion", "disertacion", "ensayos", "partidos", "pruebas",
        "entrega", "reserva", "practica", "firma", "charlas", "citas", "visitas", "llamadas",
    ]

    /// Palabras que terminan como un infinitivo y no lo son: sustantivos,
    /// nombres propios y formas conjugadas. Comparadas sin tildes.
    private static let notVerbs: Set<String> = [
        // -ar
        "bar", "hogar", "lugar", "altar", "celular", "escolar", "preescolar", "familiar", "militar", "particular",
        "popular", "similar", "titular", "auxiliar", "mar", "par", "pilar", "collar", "dolar", "azucar", "radar",
        "hangar", "bazar", "solar", "lunar", "polar", "nuclear", "pulgar", "telar", "manjar", "glaciar", "paladar",
        "nectar", "webinar", "seminar", "calendar", "avatar", "caviar", "jaguar", "ejemplar", "bienestar", "malestar",
        "pesar", "azar", "star", "car", "oscar", "omar", "edgar", "gaspar", "baltasar", "cesar", "tamar", "itamar",
        "guiomar", "azahar",
        // -er
        "taller", "alquiler", "mujer", "ayer", "chofer", "placer", "poder", "deber", "amanecer", "atardecer",
        "anochecer", "primer", "tercer", "cualquier", "super", "lider", "poker", "master", "cancer", "caracter",
        "soccer", "tender", "voucher", "uber", "dealer", "trailer", "poster", "router", "server", "charter", "scooter",
        "sweater", "sueter", "bunker", "flyer", "freezer", "mixer", "manager", "partner", "banner", "dinner", "after",
        "kinder", "prekinder", "hamster", "mister", "brother", "sister", "summer", "winter", "computer", "player",
        "gamer", "streamer", "influencer", "freelancer", "developer", "designer", "trainer", "barber", "burger", "beer",
        "center", "premier", "atelier", "dossier", "javier", "xavier", "oliver", "roger", "walter", "peter",
        "alexander", "christopher", "jennifer", "esther", "ester", "jasper", "alfiler", "mercader", "cuartel",
        // -ir
        "elixir", "emir", "tapir", "souvenir", "porvenir", "devenir", "samir", "vladimir", "amir", "jair", "yair",
        "nair", "zahir", "yahir", "nahir", "casimir",
        // terminan en -me, -te o -se sin ser un verbo con pronombre
        "duerme", "firme", "confirme", "reconfirme", "afirme", "reafirme", "rearme", "epiderme",
        "guilherme", "enferme", "gendarme", "desarme", "alarme", "arme", "parte",
        "aparte", "arte", "marte", "suerte", "muerte", "fuerte", "comparte", "reparte", "convierte", "divierte",
        "advierte", "invierte", "vierte", "despierte", "acierte", "alerte", "descarte", "encarte", "estandarte",
        "baluarte", "contraparte", "duarte", "ugarte", "iriarte", "olarte", "charles", "inerte", "inerme",
        // más nombres propios y palabras de otros idiomas que aparecen en una agenda
        "baltazar", "ambar", "amber", "olivier", "didier", "wagner", "werner", "gunther", "luther", "heather",
        "ginger", "parker", "hunter", "tyler", "spencer", "homer", "dagmar", "waldemar", "nadir", "yadir", "jamir",
        "ademir", "itziar", "ander", "asier", "iker", "xabier", "altair", "blair", "air", "hair", "chair", "pair",
        "fair", "water", "paper", "letter", "number", "father", "mother", "daughter", "order", "folder", "reminder",
        "timer", "tracker", "planner", "printer", "scanner", "tester", "starter", "customer", "newsletter", "hacker",
        "runner", "cover", "over", "under", "never", "career", "volunteer", "engineer", "cheer", "peer", "per",
        "her", "far", "war", "jar", "zar", "regular", "singular", "circular", "muscular", "cardiovascular",
        "espectacular", "estelar", "peculiar", "billar", "pulmonar", "lumbar", "bipolar", "curricular",
        "extracurricular", "vehicular", "ocular", "capilar", "bulevar", "calamar", "canciller", "bachiller",
        "anteayer", "somier", "boxer", "laser", "hiper", "kefir", "faquir", "menhir",
    ]
}

/// Lo que un aviso lleva consigo para que sus botones funcionen sin abrir
/// Focus: «Posponer» lo vuelve a armar con el texto que corresponde a la nueva
/// hora, y «Listo» o «Hecho» sabe qué marcar. Va en el `userInfo` del aviso.
struct AlertPayload: Equatable {
    enum Kind: String { case event, task }

    var kind: Kind
    var id: UUID
    /// Cuenta dueña del aviso, con la misma clave que usan los widgets.
    var owner: String
    var title: String
    /// Inicio de la actividad, o vencimiento del pendiente.
    var moment: Date
    var section: EventSection = .personal
    var isReminder = false
    var style: NovaPersonality = .focus
    var name: String?
    var note: String?
    var location: String?
    /// La pidió como alarma y este iPhone la avisa con notificaciones: suenan largo y se repiten.
    var isAlarm = false
    /// «Llegaste a tu casa»: avisa por el lugar y no por la hora.
    var arrival: String?

    /// Solo valores que el sistema sabe guardar junto al aviso.
    var userInfo: [String: Any] {
        var info: [String: Any] = [
            "alert": kind.rawValue, "owner": owner, "title": title, "moment": moment.timeIntervalSince1970,
            "section": section.rawValue, "reminder": isReminder, "style": style.rawValue,
        ]
        // `eventId` es la clave que ya usaban los avisos de actividades.
        info[kind == .event ? "eventId" : "taskId"] = id.uuidString
        if let name { info["name"] = name }
        if let note { info["note"] = note }
        if let location { info["location"] = location }
        if isAlarm { info["alarm"] = true }
        if let arrival { info["arrival"] = arrival }
        return info
    }

    init(kind: Kind, id: UUID, owner: String, title: String, moment: Date, section: EventSection = .personal,
         isReminder: Bool = false, style: NovaPersonality = .focus, name: String? = nil, note: String? = nil,
         location: String? = nil, isAlarm: Bool = false, arrival: String? = nil) {
        self.kind = kind
        self.id = id
        self.owner = owner
        self.title = title
        self.moment = moment
        self.section = section
        self.isReminder = isReminder
        self.style = style
        self.name = name
        self.note = note
        self.location = location
        self.isAlarm = isAlarm
        self.arrival = arrival
    }

    init?(userInfo info: [AnyHashable: Any]) {
        guard let raw = info["alert"] as? String, let kind = Kind(rawValue: raw),
              let id = (info[kind == .event ? "eventId" : "taskId"] as? String).flatMap(UUID.init(uuidString:)),
              let owner = info["owner"] as? String, let title = info["title"] as? String,
              let moment = info["moment"] as? Double else { return nil }
        self.init(
            kind: kind, id: id, owner: owner, title: title, moment: Date(timeIntervalSince1970: moment),
            section: (info["section"] as? String).flatMap(EventSection.init(rawValue:)) ?? .personal,
            isReminder: info["reminder"] as? Bool ?? false,
            style: (info["style"] as? String).flatMap(NovaPersonality.init(rawValue:)) ?? .focus,
            name: info["name"] as? String, note: info["note"] as? String, location: info["location"] as? String,
            isAlarm: info["alarm"] as? Bool ?? false, arrival: info["arrival"] as? String
        )
    }

    /// El texto que corresponde si el aviso suena en `fireDate`.
    func text(firingAt fireDate: Date, calendar: Calendar = .current, locale: Locale = .current) -> NotificationCopy.Text {
        if let arrival { return NotificationCopy.place(title: title, headline: arrival) }
        switch kind {
        case .event:
            return NotificationCopy.event(title: title, section: section, isReminder: isReminder, fireDate: fireDate,
                                          start: moment, note: note, location: location, style: style, name: name,
                                          calendar: calendar, locale: locale)
        case .task:
            return NotificationCopy.task(title: title, fireDate: fireDate, dueAt: moment, style: style, name: name,
                                         calendar: calendar, locale: locale)
        }
    }
}

/// El aviso de un pendiente con hora: uno solo, media hora antes de que
/// venza (o lo más cerca que todavía se pueda).
struct TaskAlert: Equatable {
    static let identifierPrefix = "focus-task-"
    /// Minutos de anticipación, del preferido al último recurso.
    static let leads = [30, 10, 0]

    let taskID: UUID
    let fireDate: Date
    let dueAt: Date

    /// Fecha y hora exactas en que vence, si el pendiente tiene las dos.
    static func dueMoment(of task: FocusTask, calendar: Calendar = .current) -> Date? {
        guard let day = task.dueDate, let time = task.dueTime else { return nil }
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        guard let hour = parts.hour, let minute = parts.minute else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    /// Pendientes sin hacer con fecha y hora por delante. Si una actividad
    /// vigente de la agenda ya lo representa, avisa ella y no el pendiente.
    static func plan(tasks: [FocusTask], events: [FocusEvent], now: Date, calendar: Calendar = .current) -> [TaskAlert] {
        let active = events.filter { $0.status != .done && $0.status != .cancelled }
        let scheduled = Set(active.flatMap(\.linkedTaskIds))
        let activeIDs = Set(active.map(\.id))
        return tasks.compactMap { task -> TaskAlert? in
            guard !task.done, task.parentTaskId == nil, !scheduled.contains(task.id),
                  task.linkedEventId.map(activeIDs.contains) != true,
                  let due = dueMoment(of: task, calendar: calendar), due > now else { return nil }
            let fire = leads.lazy.map { due.addingTimeInterval(-Double($0) * 60) }.first { $0 > now } ?? due
            return TaskAlert(taskID: task.id, fireDate: fire, dueAt: due)
        }.sorted {
            if $0.fireDate != $1.fireDate { return $0.fireDate < $1.fireDate }
            return $0.taskID.uuidString < $1.taskID.uuidString
        }
    }
}

/// El resumen de la mañana: un aviso al día, a la hora que la persona elige,
/// con lo que ese día trae. Se programa para los próximos días con lo que
/// Focus sabe hoy y se rehace cada vez que algo cambia.
struct MorningSummary: Equatable, Identifiable {
    static let identifierPrefix = "focus-summary-"
    /// 8:00, en minutos desde la medianoche.
    static let defaultMinutes = 8 * 60
    /// Horas entre las que se puede pedir: de 5:00 a 11:59.
    static let allowedMinutes = (5 * 60)...(11 * 60 + 59)
    /// Mañanas que quedan programadas. Si Focus no se abre en ese tiempo,
    /// el resumen se detiene en vez de repetir datos viejos.
    static let daysAhead = 3

    let id: String
    let fireDate: Date
    let text: NotificationCopy.Text

    static func clamp(_ minutes: Int) -> Int {
        min(max(minutes, allowedMinutes.lowerBound), allowedMinutes.upperBound)
    }

    /// `events` trae las actividades de Focus y las del calendario del iPhone
    /// que la app muestra, sin repetidas. A quien no lo pidió no se le avisa de un día vacío.
    static func plan(events: [FocusEvent], tasks: [FocusTask], minutes: Int, name: String?, style: NovaPersonality,
                     now: Date, calendar: Calendar = .current, days: Int = daysAhead,
                     locale: Locale = .current, skippingEmptyDays: Bool = false, mode: FocusMode? = nil) -> [MorningSummary] {
        let today = calendar.startOfDay(for: now)
        var result: [MorningSummary] = []
        for offset in 0...max(days, 1) where result.count < days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            // De vacaciones llega más tarde, sin tareas y solo si hay algo; con calma, no llega.
            let mode = mode.flatMap { $0.covers(day, calendar: calendar) ? $0 : nil }
            if mode?.kind == .calm { continue }
            let time = clamp(mode?.summaryMinutes(minutes) ?? minutes)
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day),
                  let fire = calendar.date(bySettingHour: time / 60, minute: time % 60, second: 0, of: day),
                  fire > now else { continue }
            let overview = overview(events: events, tasks: mode?.hidesTasks == true ? [] : tasks, from: fire, day: day, nextDay: nextDay, calendar: calendar)
            if (skippingEmptyDays || mode?.hidesTasks == true) && overview.isEmpty { continue }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            let id = identifierPrefix + String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
            result.append(MorningSummary(id: id, fireDate: fire, text: NotificationCopy.summary(
                overview, at: fire, name: name, style: style, calendar: calendar, locale: locale)))
        }
        return result
    }

    /// Lo que queda del día `day` a partir de `moment`.
    static func overview(events: [FocusEvent], tasks: [FocusTask], from moment: Date, day: Date, nextDay: Date,
                         calendar: Calendar = .current) -> NotificationCopy.DayOverview {
        let agenda = events.filter { event in
            guard event.status != .done, event.status != .cancelled, event.startTime < nextDay else { return false }
            if event.isReminder == true { return event.startTime >= moment }
            return max(event.startTime, event.endTime ?? event.startTime) > moment
        }.sorted {
            if $0.startTime != $1.startTime { return $0.startTime < $1.startTime }
            return $0.id.uuidString < $1.id.uuidString
        }
        let shown = Set(agenda.map(\.id))
        let scheduled = Set(agenda.flatMap(\.linkedTaskIds))
        let roots = tasks.filter { !$0.done && $0.parentTaskId == nil }
        var overview = NotificationCopy.DayOverview()
        overview.commitments = agenda.filter { $0.isReminder != true }.count
        overview.reminders = agenda.count - overview.commitments
        // Un pendiente que ya está en la agenda de ese día se cuenta una vez.
        overview.tasks = roots.filter { task in
            guard let due = task.dueDate, due >= day, due < nextDay else { return false }
            return !scheduled.contains(task.id) && task.linkedEventId.map(shown.contains) != true
        }.count
        overview.overdue = roots.filter { $0.dueDate.map { $0 < day } == true }.count
        if let first = agenda.first(where: { $0.startTime >= moment }) {
            overview.firstTitle = first.title
            overview.firstStart = first.startTime
        }
        return overview
    }
}
