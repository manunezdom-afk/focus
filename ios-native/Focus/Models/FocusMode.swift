import Foundation

/// Unos días distintos: vacaciones, semana de pruebas o con calma. Cambia cuánto escribe Focus, a qué hora
/// y sobre qué, y termina solo. Se guarda en este iPhone; a la IA solo le llega la frase de `line`.
struct FocusMode: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case vacation, exams, calm

        var id: String { rawValue }

        var name: String {
            switch self {
            case .vacation: return "Vacaciones"
            case .exams: return "Semana de pruebas"
            case .calm: return "Con calma"
            }
        }

        var symbol: String {
            switch self {
            case .vacation: return "beach.umbrella"
            case .exams: return "book"
            case .calm: return "leaf"
            }
        }

        /// Para elegir entre los tres.
        var summary: String {
            switch self {
            case .vacation: return "Sin tareas ni metas hasta que vuelvas"
            case .exams: return "Primero los ratos para estudiar"
            case .calm: return "Solo tus recordatorios y alarmas"
            }
        }

        /// Cómo lo nombra la conversación.
        var key: String {
            switch self {
            case .vacation: return "modo_vacaciones"
            case .exams: return "modo_pruebas"
            case .calm: return "modo_calma"
            }
        }

        /// «modo_vacaciones», y también «modo vacaciones» o «modo_semana_de_pruebas».
        init?(key: String) {
            let text = AboutMe.fold(key).replacingOccurrences(of: "_", with: " ")
            guard text.hasPrefix("modo") else { return nil }
            if text.contains("vacacion") { self = .vacation }
            else if text.contains("prueba") || text.contains("examen") || text.contains("estudi") { self = .exams }
            else if text.contains("calma") || text.contains("tranquil") || text.contains("descans") { self = .calm }
            else { return nil }
        }
    }

    let kind: Kind
    /// Primer y último día, incluidos: «2027-01-10». De viaje, en otro huso horario, siguen siendo esos días.
    let from: String
    let until: String

    init(kind: Kind, from: String, until: String) {
        (self.kind, self.from, self.until) = (kind, min(from, until), max(from, until))
    }

    init(kind: Kind, from: Date, until: Date, calendar: Calendar = .current) {
        self.init(kind: kind, from: Self.day(from, calendar), until: Self.day(until, calendar))
    }

    // MARK: Cuándo

    static func day(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func date(_ day: String, _ calendar: Calendar) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])).map(calendar.startOfDay)
    }

    func covers(_ date: Date, calendar: Calendar = .current) -> Bool { (from...until).contains(Self.day(date, calendar)) }
    func isOver(at now: Date, calendar: Calendar = .current) -> Bool { Self.day(now, calendar) > until }

    /// «hasta el 10 de enero», «hasta mañana», «desde el viernes».
    func spanLabel(now: Date, calendar: Calendar = .current) -> String {
        let starts = Self.day(now, calendar) < from
        guard let day = Self.date(starts ? from : until, calendar) else { return "" }
        return "\(starts ? "desde" : "hasta") \(FocusStarterPlanner.dayName(day, now: now, calendar: calendar))"
    }

    /// «Vacaciones · hasta el 10 de enero».
    func label(now: Date, calendar: Calendar = .current) -> String { "\(kind.name) · \(spanLabel(now: now, calendar: calendar))" }

    // MARK: Qué cambia

    /// Cuántos mensajes del día, como máximo.
    func notesLimit(_ usual: Int) -> Int { kind == .calm ? 0 : min(usual, 1) }

    /// Entre qué horas escribe, en minutos: de vacaciones nadie madruga, y en pruebas sirve antes de sentarse a estudiar.
    func hours(_ usual: (open: Int, close: Int)) -> (open: Int, close: Int) {
        switch kind {
        case .vacation: return (max(usual.open, 11 * 60), usual.close)
        case .exams: return (max(usual.open, 14 * 60), usual.close)
        case .calm: return usual
        }
    }

    /// El resumen de la mañana.
    func summaryMinutes(_ usual: Int) -> Int { kind == .vacation ? max(usual, 10 * 60) : usual }

    /// Las tareas esperan a la vuelta. Las que tienen aviso puesto suenan igual: eso lo pidió la persona.
    var hidesTasks: Bool { kind == .vacation }

    /// Los temas que sigue son para disfrutar; en pruebas distraen.
    var followsTopics: Bool { kind == .vacation }

    var advice: Set<ProactiveAdvice.Kind> {
        switch kind {
        case .vacation: return [.tightAgenda]
        case .exams: return [.tightAgenda, .taskWindow]
        case .calm: return []
        }
    }

    /// Lo que no se propone ni se cuenta mientras dure.
    func silences(_ initiative: HilanteInitiative.Kind) -> Bool {
        switch kind {
        case .vacation: return [.scheduleTask, .eveningWrap, .moveOverdue, .habit, .connected, .goal, .goalRecap, .study, .dayPlan].contains(initiative)
        case .exams: return [.habit, .connected, .goal, .goalRecap].contains(initiative)
        case .calm: return true
        }
    }

    /// Lo que sabe la IA. El servidor corta cada línea a los 200 caracteres.
    func line(now: Date, calendar: Calendar = .current) -> String {
        let span = (Self.day(now, calendar) < from ? "del \(from) al " : "hasta el ") + until
        switch kind {
        case .vacation: return "\(kind.key): Está de vacaciones \(span). No le hables de tareas, estudio, trabajo ni metas si no lo pide; sí de disfrutar lo que tiene planeado."
        case .exams: return "\(kind.key): Está en semana de pruebas \(span). Lo primero es estudiar para las pruebas de su agenda; no le propongas otros temas si no los pide."
        case .calm: return "\(kind.key): Pidió unos días con calma \(span). Haz lo que pida, en pocas palabras y sin proponerle nada más."
        }
    }

    // MARK: Pedirlo conversando

    static func isMode(key: String) -> Bool { AboutMe.fold(key).range(of: #"^modo[_ ]"#, options: .regularExpression) != nil }

    /// Lo que guardó la conversación: «hasta 2027-01-10», «desde 2027-01-02 hasta 2027-01-10» o solo «desde…». Sin
    /// fecha usa la que propondría la hoja; una que ya pasó, o de aquí a meses, no se entiende. `current` es el que
    /// está puesto: si solo cambió el último día, el primero sigue igual.
    init?(key: String, value: String, events: [FocusEvent], current: FocusMode? = nil, now: Date, calendar: Calendar = .current) {
        guard let kind = Kind(key: key) else { return nil }
        let today = Self.day(now, calendar)
        func said(_ word: String) -> String? {
            value.range(of: #"\b\#(word) \d{4}-\d{2}-\d{2}"#, options: .regularExpression).map { String(value[$0].suffix(10)) }
        }
        func fits(_ day: String) -> Bool {
            guard day >= today, let date = Self.date(day, calendar) else { return false }
            return calendar.days(from: now, to: date) <= Self.longest
        }
        let from = said("desde"), until = said("hasta")
        guard [from, until].compactMap({ $0 }).allSatisfy(fits) else { return nil }
        guard let until else {
            // «Mañana salgo de vacaciones»: lo que duren las de su agenda, o una semana.
            guard let from, let first = Self.date(from, calendar) else {
                self = Self.suggested(kind, events: events, now: now, calendar: calendar)
                return
            }
            let trip = kind == .vacation ? Self.trip(in: events, now: first, calendar: calendar) : nil
            self.init(kind: kind, from: first, until: trip?.end ?? calendar.date(byAdding: .day, value: 6, to: first) ?? first, calendar: calendar)
            return
        }
        let kept = current.flatMap { $0.kind == kind && $0.from > today && $0.from <= until ? $0.from : nil }
        self.init(kind: kind, from: from ?? kept ?? today, until: until)
    }

    static let longest = 92

    // MARK: Lo que se ofrece

    /// El que aparece elegido al abrir la hoja: hasta la última prueba, o lo que duran las vacaciones de su agenda.
    static func suggested(_ kind: Kind, events: [FocusEvent], now: Date, calendar: Calendar = .current) -> FocusMode {
        func after(_ days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: now) ?? now }
        switch kind {
        case .vacation:
            if let trip = trip(in: events, now: now, calendar: calendar) { return FocusMode(kind: kind, from: max(trip.start, now), until: trip.end, calendar: calendar) }
            return FocusMode(kind: kind, from: now, until: after(6), calendar: calendar)
        case .exams:
            return FocusMode(kind: kind, from: now, until: StudyPlan.exams(in: events, now: now, days: 10, calendar: calendar).last?.startTime ?? after(6), calendar: calendar)
        case .calm:
            return FocusMode(kind: kind, from: now, until: after(2), calendar: calendar)
        }
    }

    /// Hasta cuándo, con un toque: lo que dura un viaje o las pruebas que ya están en la agenda, y los plazos de siempre.
    struct Length: Equatable, Identifiable {
        let name: String
        let from: String
        let until: String
        var id: String { name }
    }

    static func lengths(_ kind: Kind, events: [FocusEvent], now: Date, calendar: Calendar = .current) -> [Length] {
        let today = calendar.startOfDay(for: now), weekday = calendar.component(.weekday, from: today)
        func length(_ name: String, from first: Int = 0, _ days: Int) -> Length {
            func day(_ offset: Int) -> String { Self.day(calendar.date(byAdding: .day, value: offset, to: today) ?? today, calendar) }
            return Length(name: name, from: day(first), until: day(days))
        }
        // Del sábado al domingo; si ya es sábado o domingo, desde hoy.
        let weekend = length("El fin de semana", from: weekday == 1 ? 0 : 7 - weekday, weekday == 1 ? 0 : 8 - weekday)
        /// Un sábado, «Hasta mañana» y «El fin de semana» son lo mismo: queda el primero.
        func different(_ all: [Length?]) -> [Length] {
            all.compactMap { $0 }.reduce(into: []) { kept, one in if !kept.contains(where: { ($0.from, $0.until) == (one.from, one.until) }) { kept.append(one) } }
        }
        switch kind {
        case .vacation:
            let trip = trip(in: events, now: now, calendar: calendar).map { Length(name: "Lo que dura tu viaje", from: day(max($0.start, now), calendar), until: day($0.end, calendar)) }
            return different([trip, weekend, length("Una semana", 6), length("Dos semanas", 13), length("Un mes", 29)])
        case .exams:
            let last = StudyPlan.exams(in: events, now: now, days: 10, calendar: calendar).last.map { Length(name: "Hasta tu última prueba", from: day(now, calendar), until: day($0.startTime, calendar)) }
            return different([last, length("Una semana", 6), length("Dos semanas", 13)])
        case .calm:
            return different([length("Solo hoy", 0), length("Hasta mañana", 1), weekend, length("Una semana", 6)])
        }
    }

    /// Cuántos días son, contando el primero y el último.
    func days(calendar: Calendar = .current) -> Int {
        guard let first = Self.date(from, calendar), let last = Self.date(until, calendar) else { return 1 }
        return calendar.days(from: first, to: last) + 1
    }

    /// «Vacaciones» de dos días o más, o un viaje de tres, que empieza pronto o ya empezó.
    static func trip(in events: [FocusEvent], now: Date, calendar: Calendar = .current) -> DateInterval? {
        let soon = calendar.date(byAdding: .day, value: 4, to: calendar.startOfDay(for: now)) ?? now
        return events.filter { $0.status != .done && $0.status != .cancelled && $0.isReminder != true }
            .sorted { $0.startTime < $1.startTime }
            .compactMap { event -> DateInterval? in
                // Lo que dura todo el día termina a la medianoche del siguiente.
                guard let end = event.knownEnd?.addingTimeInterval(-60), end > now, event.startTime < soon else { return nil }
                let days = calendar.days(from: event.startTime, to: end) + 1
                let title = AboutMe.fold(event.title)
                let rests = title.range(of: #"\bvacaciones\b"#, options: .regularExpression) != nil && days >= 2
                let travels = title.range(of: #"\b(?:viaje|viajar|playa|campamento|camping|crucero|luna de miel)\b"#, options: .regularExpression) != nil && days >= 3
                guard rests || travels, days <= longest else { return nil }
                return DateInterval(start: event.startTime, end: end)
            }.first
    }

    /// Los despertadores de esos días: los de la mañana que solo son para levantarse. Una alarma para un remedio no.
    static func wakeUps(in events: [FocusEvent], mode: FocusMode, now: Date, calendar: Calendar = .current) -> [FocusEvent] {
        events.filter { event in
            guard event.effectiveSource == .local, event.alarm == true, event.status != .done, event.status != .cancelled, event.startTime > now,
                  mode.covers(event.startTime, calendar: calendar), calendar.component(.hour, from: event.startTime) < 12 else { return false }
            let title = AboutMe.fold(event.title)
            return SpokenTitle(event.title).wakesUp
                || title.range(of: #"^(?:alarma|despertador|despertar\w*|levantar\w*)(?:$| temprano| a las )"#, options: .regularExpression) != nil
        }
    }
}

/// Lo que este iPhone recuerda de los modos de una cuenta.
struct ModeBook: Codable, Equatable {
    /// El último que se puso. Pasado su último día ya no cuenta, sin que haya que borrarlo.
    var mode: FocusMode?
    /// El que la persona terminó antes.
    var ended: FocusMode?
    /// Lo que ofreció y no quiso, con el día en que lo dijo.
    var declined: [String: Date]?

    static let declinedFor: TimeInterval = 12 * 86_400

    /// El que está puesto, o el que empieza en unos días.
    func current(at now: Date, calendar: Calendar = .current) -> FocusMode? { mode.flatMap { $0.isOver(at: now, calendar: calendar) ? nil : $0 } }

    /// El que terminó, solo o porque ella quiso.
    func finished(at now: Date, calendar: Calendar = .current) -> FocusMode? { current(at: now, calendar: calendar) == nil ? mode ?? ended : nil }

    /// Lo que Focus ve venir y vale la pena ofrecer, una sola cosa a la vez.
    struct Offer: Equatable {
        let id: String
        let mode: FocusMode
        let title: String
        let detail: String
        let action: String
        /// Es por lo que pasa hoy, y no por lo que viene: solo eso se ofrece en Hoy.
        var isForToday = false
    }

    func offer(events: [FocusEvent], now: Date, calendar: Calendar = .current) -> Offer? {
        guard current(at: now, calendar: calendar) == nil else { return nil }
        func isWanted(_ kind: FocusMode.Kind) -> Bool { declined?[kind.rawValue].map { now.timeIntervalSince($0) >= Self.declinedFor } ?? true }
        let exams = StudyPlan.exams(in: events, now: now, days: 7, calendar: calendar)
        if exams.count >= 2, isWanted(.exams) {
            return Offer(id: FocusMode.Kind.exams.rawValue, mode: .suggested(.exams, events: events, now: now, calendar: calendar),
                         title: "Tienes \(exams.count) pruebas en los próximos días", detail: "¿Busco los ratos para estudiar cada una?", action: "Ver el plan")
        }
        if let trip = FocusMode.trip(in: events, now: now, calendar: calendar), isWanted(.vacation) {
            let starts = calendar.startOfDay(for: trip.start) > now
            return Offer(id: FocusMode.Kind.vacation.rawValue, mode: .suggested(.vacation, events: events, now: now, calendar: calendar),
                         title: starts ? "Se vienen tus vacaciones" : "Estás de vacaciones",
                         detail: "¿Dejo las tareas y las metas para la vuelta?", action: "Ver qué cambia", isForToday: !starts)
        }
        return nil
    }

    /// Volvió, y hay tareas esperando. Sirve los primeros días.
    func waiting(_ tasks: [FocusTask], now: Date, calendar: Calendar = .current) -> Int {
        guard let ended = finished(at: now, calendar: calendar), ended.kind == .vacation, let last = FocusMode.date(ended.until, calendar),
              (1...4).contains(calendar.days(from: last, to: now)) else { return 0 }
        return tasks.filter { task in
            guard !task.done, task.parentTaskId == nil else { return false }
            return task.isForToday(now, calendar: calendar)
        }.count
    }
}

/// Las pruebas que vienen y los ratos para estudiarlas. Se calcula en el iPhone, sin IA.
enum StudyPlan {
    /// Un rato para una prueba.
    struct Block: Identifiable, Equatable {
        let examID: UUID
        let title: String
        let slot: DateInterval
        var id: String { "\(examID.uuidString)-\(Int(slot.start.timeIntervalSince1970))" }
    }

    /// El rato que Focus propone ahora, y para qué prueba es.
    struct Step: Equatable {
        let block: Block
        let exam: FocusEvent
    }

    static let minutes = 60
    /// Más de dos en un día no se cumplen.
    static let perDay = 2

    /// Cómo se llama una prueba. «Control», «examen» y «presentación» también son de la salud o del trabajo.
    private static let tests = #"\b(?:pruebas?|examen|examenes|certamen|certamenes|solemnes?|parcial|parciales|control|controles|quiz|test|interrogacion|interrogaciones|paes|psu|simce)\b"#
    private static let talks = #"\b(?:disertacion|exposicion|presentacion|defensa)\b"#
    /// Con estas no hay duda.
    private static let sure = #"\b(?:certamen|certamenes|solemnes?|interrogacion|interrogaciones|paes|psu|simce|quiz|disertacion)\b"#
    private static let subjects = #"\b(?:historia|matematicas?|mate|lenguaje|literatura|castellano|ingles|frances|aleman|portugues|idiomas?|fisica|quimica|biologia|ciencias?|geografia|filosofia|civica|religion|musica|artes?|tecnologia|calculo|algebra|geometria|trigonometria|estadistica|probabilidad(?:es)?|programacion|informatica|computacion|contabilidad|economia|finanzas|administracion|marketing|derecho|anatomia|fisiologia|histologia|patologia|farmacologia|microbiologia|bioquimica|psicologia|sociologia|antropologia|pedagogia|termodinamica|mecanica|electronica|circuitos|lectura|libro|unidad|modulo|capitulo|semestre|grado|titulo|tesis|admision|final|global|semestral|recuperativ[oa]|coeficiente|oral|escrit[oa])\b|\b(?:control|prueba|examen|test) (?:n[°º]? ?)?\d"#
    /// Médico, de vestuario, de sonido, de manejar o del trabajo; y lo que ya es estudiar para ella.
    private static let other = #"\b(?:medic[oa]s?|doctora?|dental|dentista|clinica|hospital|sangre|orina|vista|embarazo|prenatal|covid|pcr|esfuerzo|alergias?|glicemia|hemograma|mamografia|ecografia|radiografia|resonancia|preventivo|presion|diabetes|peso|nino sano|vacunas?|vestido|traje|terno|sonido|maquillaje|peinado|manejo|conducir|calidad|gestion|personal|remoto|drive|estudi\w*|repas\w*|prepar\w*|inscrib\w*|inscripcion|retirar|corregir|revisar|entrega|notas)\b"#

    /// `isStudy`: la actividad está en la categoría de estudio.
    static func isExam(_ title: String, isStudy: Bool = false) -> Bool {
        let text = AboutMe.fold(title)
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        return !has(other) && (has(tests) || has(talks)) && (has(sure) || isStudy || has(subjects))
    }

    static func exams(in events: [FocusEvent], now: Date, days: Int, calendar: Calendar = .current) -> [FocusEvent] {
        guard let limit = calendar.date(byAdding: .day, value: days + 1, to: calendar.startOfDay(for: now)) else { return [] }
        return events.filter {
            $0.status != .done && $0.status != .cancelled && $0.startTime > now && $0.startTime < limit && $0.isReminder != true && isExam($0.title, isStudy: $0.section == .estudio)
        }.sorted { $0.startTime < $1.startTime }
    }

    /// Las pruebas, y lo que hay que entregar: a las dos se llega con un rato antes.
    static func due(in events: [FocusEvent], now: Date, days: Int, calendar: Calendar = .current) -> [FocusEvent] {
        guard let limit = calendar.date(byAdding: .day, value: days + 1, to: calendar.startOfDay(for: now)) else { return [] }
        let deliveries = events.filter { $0.isDelivery && $0.status == .scheduled && $0.startTime > now && $0.startTime < limit }
        return (exams(in: events, now: now, days: days, calendar: calendar) + deliveries).sorted { $0.startTime < $1.startTime }
    }

    /// «Prueba de historia» → «Estudiar historia»; «Examen» → «Estudiar para el examen»; «Disertación de historia» →
    /// «Preparar la disertación de historia»; «Entregar Ensayo 2» → «Avanzar en Ensayo 2».
    static func title(for exam: String) -> String {
        if let work = handedIn(exam) { return "Avanzar en \(work)" }
        let clean = exam.replacingOccurrences(of: #"\s+(?:con|en|a las?|sala|\()\b.*$|\s*\(.*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,;:")))
        let words = clean.split(separator: " ").map(String.init)
        guard let first = words.first else { return "Estudiar" }
        let lower = first.prefix(1).lowercased() + first.dropFirst(), rest = words.dropFirst().joined(separator: " ")
        let whole = ([lower] + (rest.isEmpty ? [] : [rest])).joined(separator: " ")
        let folded = AboutMe.fold(first)
        if folded.range(of: "^\(talks)$", options: .regularExpression) != nil { return "Preparar la \(whole)" }
        guard folded.range(of: "^\(tests)$", options: .regularExpression) != nil else { return "Estudiar para «\(clean)»" }
        if let subject = subject(of: clean) { return "Estudiar \(subject)" }
        if ["paes", "psu"].contains(folded) { return "Estudiar para la \(clean)" }
        let article = ["prueba", "solemne", "interrogacion"].contains(folded) ? "la"
            : ["pruebas", "solemnes", "interrogaciones"].contains(folded) ? "las"
            : folded.hasSuffix("s") && !["simce"].contains(folded) ? "los" : "el"
        return "Estudiar para \(article) \(whole)"
    }

    /// Con su ramo: dos pueden tener un «Control 3» la misma semana. Solo lo que llegó de la universidad lo trae aparte.
    static func name(of exam: FocusEvent) -> String {
        guard exam.effectiveSource == .ics, let course = exam.subtitle, !course.isEmpty, !AboutMe.fold(exam.title).contains(AboutMe.fold(course)) else { return exam.title }
        return "\(exam.title) de \(course)"
    }

    /// «Entregar Ensayo 2» → «Ensayo 2».
    static func handedIn(_ title: String) -> String? {
        let words = title.split(separator: " ", maxSplits: 1)
        return words.count == 2 && words[0].lowercased() == "entregar" ? String(words[1]) : nil
    }

    /// «Control 2 de física» → «física»; «Examen final de cálculo» → «cálculo»; «Prueba matemáticas» → «matemáticas».
    static func subject(of exam: String) -> String? {
        let pattern = #"^\S+(?:\s+(?:final|global|parcial|coeficiente|semestral|n[°º]?|\d+|recuperativ[oa]))*\s+(?:de(?:l| la| los| las)?\s+)?(.{3,40})$"#
        guard let match = exam.range(of: pattern, options: [.regularExpression, .caseInsensitive]), match == exam.startIndex..<exam.endIndex,
              let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let found = expression.firstMatch(in: exam, range: NSRange(exam.startIndex..., in: exam)), let range = Range(found.range(at: 1), in: exam) else { return nil }
        let subject = String(exam[range]).trimmingCharacters(in: .whitespaces)
        guard subject.first?.isLetter == true, AboutMe.fold(subject).range(of: #"^(?:final|global|parcial|coeficiente|semestral|recuperativ[oa])\b"#, options: .regularExpression) == nil else { return nil }
        return subject
    }

    private static let studying = #"\b(?:estudi\w*|repas\w*|prepar\w*|ensayo|ensayar|ejercitar)\b"#

    /// Reconoce lo mismo dicho de otra manera: «Estudiar para la prueba de historia» y «Estudiar historia».
    static func sameStudy(as title: String) -> (String) -> Bool {
        func topic(_ title: String) -> Set<String> {
            let text = AboutMe.fold(title)
            guard text.range(of: studying, options: .regularExpression) != nil else { return [] }
            let bare = text.replacingOccurrences(of: #"\#(studying)|\#(tests)|\#(talks)|\bpara\b"#, with: " ", options: .regularExpression)
            return Set(bare.split { !$0.isLetter && !$0.isNumber }.filter { $0.count >= 4 }.map(String.init))
        }
        let name = PersonalHabits.normalized(title), about = topic(title)
        // «Avanzar en Ensayo 2» es ese trabajo y no otro ensayo: se compara con su nombre entero.
        let work = name.hasPrefix("avanzar en ") ? String(name.dropFirst("avanzar en ".count)) : nil
        return { other in
            let said = PersonalHabits.normalized(other)
            if let work { return isAbout(work, said) }
            return said == name || !about.isEmpty && !about.isDisjoint(with: topic(other))
        }
    }

    /// Los dos sin tildes ni signos: «ensayo 2» está en «terminar el ensayo 2», y no en «ensayo 20».
    private static func isAbout(_ work: String, _ title: String) -> Bool { !work.isEmpty && " \(title) ".contains(" \(work) ") }

    /// Lo que ya tiene en su agenda para estudiar esa prueba, hecho o por hacer.
    static func blocks(for exam: FocusEvent, in events: [FocusEvent], calendar: Calendar = .current) -> [FocusEvent] {
        let named = name(of: exam), own = PersonalHabits.normalized(title(for: named))
        // De una entrega, con o sin su ramo: «Terminar el ensayo 2».
        let work = exam.isDelivery ? handedIn(exam.title).map(PersonalHabits.normalized) : nil
        let words = subject(of: named).map { Set(AboutMe.fold($0).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).filter { $0.count >= 4 }) } ?? []
        let since = exam.startTime.addingTimeInterval(-14 * 86_400)
        return events.filter { event in
            guard event.id != exam.id, event.status != .cancelled, event.startTime >= since, event.startTime < exam.startTime else { return false }
            let title = AboutMe.fold(event.title)
            let said = PersonalHabits.normalized(event.title)
            if said == own { return true }
            if exam.isDelivery { return event.isReminder != true && work.map { isAbout($0, said) } == true }
            return title.range(of: studying, options: .regularExpression) != nil
                && !words.isDisjoint(with: title.split(whereSeparator: { !$0.isLetter && !$0.isNumber }))
        }
    }

    /// Un rato si es mañana, dos si es en dos días, tres si falta más.
    static func wanted(_ days: Int) -> Int { min(max(days, 1), 3) }

    /// Los ratos que faltan, repartidos: el último, el día antes; el primero, lo antes posible. Uno por prueba al
    /// día, dos en total, nunca en un día que quiere libre.
    static func plan(for exams: [FocusEvent], events: [FocusEvent], days: [FreeTime.Day], best: ClosedRange<Int>?, now: Date,
                     calendar: Calendar = .current) -> [Block] {
        // El rato libre en el que ya está también sirve, desde dentro de tres cuartos de hora.
        let soonest = FreeTime.roundedUp(now.addingTimeInterval(45 * 60), calendar)
        var free = days.map { day in
            var day = day
            day.gaps = day.gaps.compactMap { gap in
                let start = max(gap.start, soonest)
                return gap.end.timeIntervalSince(start) >= TimeInterval(FreeTime.shortest * 60) ? FreeTime.Gap(start: start, end: gap.end) : nil
            }
            return day
        }
        var load: [Date: Int] = [:], result: [Block] = []
        for exam in exams {
            for block in blocks(for: exam, in: events, calendar: calendar) where block.startTime >= calendar.startOfDay(for: now) { load[calendar.startOfDay(for: block.startTime), default: 0] += 1 }
        }
        for exam in exams {
            let done = blocks(for: exam, in: events, calendar: calendar), taken = Set(done.map { calendar.startOfDay(for: $0.startTime) })
            let examDay = calendar.startOfDay(for: exam.startTime)
            let ahead = calendar.days(from: now, to: examDay)
            // La del mismo día solo cuenta si queda un rato antes.
            let usable = free.indices.filter { free[$0].date < examDay || ahead == 0 && free[$0].date == examDay }
            // Una entrega parte con un rato: cuánto falta lo sabe la persona.
            var missing = (exam.isDelivery ? 1 : wanted(ahead)) - done.count
            guard missing > 0, !usable.isEmpty else { continue }
            var order: [Int] = []
            func add(_ index: Int) { if !order.contains(index) { order.append(index) } }
            for step in 0..<missing { add(usable[missing == 1 ? usable.count - 1 : Int((Double(usable.count - 1) * Double(step) / Double(missing - 1)).rounded())]) }
            usable.reversed().forEach(add)
            for index in order where missing > 0 {
                let day = free[index]
                guard !day.isKeptFree, !taken.contains(day.date), load[day.date, default: 0] < perDay else { continue }
                var gaps = day.gaps
                if day.date == examDay { gaps = gaps.compactMap { gap in
                    let end = min(gap.end, exam.startTime.addingTimeInterval(-30 * 60))
                    return end > gap.start ? FreeTime.Gap(start: gap.start, end: end) : nil
                } }
                let only = FreeTime.Day(date: day.date, gaps: gaps, isKeptFree: false, isWide: day.isWide)
                guard let slot = [minutes, 45].firstFound({ Goals.slot(of: $0, in: [only], best: best, now: now, calendar: calendar) }) else { continue }
                result.append(Block(examID: exam.id, title: title(for: name(of: exam)), slot: slot))
                load[day.date, default: 0] += 1
                free[index].gaps = day.gaps.flatMap { without(slot, in: $0) }
                missing -= 1
            }
        }
        return result.sorted { $0.slot.start < $1.slot.start }
    }

    /// Lo que queda de un rato libre al poner algo en él, con un cuarto de hora para respirar.
    private static func without(_ slot: DateInterval, in gap: FreeTime.Gap) -> [FreeTime.Gap] {
        guard slot.start < gap.end, slot.end > gap.start else { return [gap] }
        let rest: TimeInterval = 15 * 60
        return [(gap.start, slot.start.addingTimeInterval(-rest)), (slot.end.addingTimeInterval(rest), gap.end)]
            .filter { $0.1.timeIntervalSince($0.0) >= TimeInterval(FreeTime.shortest * 60) }.map { FreeTime.Gap(start: $0.0, end: $0.1) }
    }

    // MARK: Proponerlo

    static let proposalPrefix = "study-"

    static func proposalID(_ block: Block, calendar: Calendar) -> String { "\(proposalPrefix)\(block.examID.uuidString)|\(FocusMode.day(block.slot.start, calendar))" }

    /// «Tienes «Prueba de historia» el viernes. Hoy a las 17:00 tienes libre: ¿agendo 1 h de «Estudiar historia»?»
    static func message(_ block: Block, exam: FocusEvent, now: Date, calendar: Calendar = .current) -> String {
        let day = FocusStarterPlanner.dayName(block.slot.start, now: now, calendar: calendar)
        let when = FocusStarterPlanner.dayName(exam.startTime, now: now, calendar: calendar)
        return (exam.isDelivery ? "Tienes que entregar «\(handedIn(name(of: exam)) ?? name(of: exam))» \(when). " : "Tienes \(SpokenTitle(name(of: exam)).cited) \(when). ")
            + "\(day.prefix(1).uppercased() + day.dropFirst()) a las \(HilanteInitiativePlanner.clock(block.slot.start, calendar)) tienes libre: "
            + "¿agendo \(FreeTime.length(Int(block.slot.duration / 60))) de «\(block.title)»?"
    }
}
