import Foundation

/// Lo que se le puede pedir a Focus con un toque desde su pestaña. Es lo que la
/// distingue de Hoy: en Hoy se anota; aquí se planea y se decide con la agenda
/// y los pendientes que ya están guardados.
struct FocusStarter: Identifiable, Equatable {
    let id: String
    let title: String
    /// El dato por el que se propone: «Es el viernes a las 10:00», «5 sin fecha».
    let reason: String
    let symbol: String
    /// Lo que se le envía a Focus.
    let request: String
}

enum FocusStarterPlanner {
    static let limit = 4

    /// `unknown`: cuántos temas de la persona le faltan a Focus; `nil` si la memoria está apagada.
    /// `isFree`: ya se le dijo que hoy no tiene nada en la agenda.
    /// `onlyToday`: van en Hoy, que no habla de otros días. Mañana y la semana se planean en la pestaña Focus.
    static func starters(tasks: [FocusTask], events: [FocusEvent], unknown: Int?, now: Date,
                         calendar: Calendar = .current, limit: Int = Self.limit, isFree: Bool = false, onlyToday: Bool = false) -> [FocusStarter] {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }
        func at(_ date: Date) -> String { NotificationCopy.atClock(date, timeZone: calendar.timeZone) }
        let agenda = events.filter { $0.status != .done && $0.status != .cancelled && $0.isReminder != true && ($0.endTime ?? $0.startTime) >= now }
            .sorted { $0.startTime < $1.startTime }
        let planned = Set(agenda.map(\.id)), taken = Set(agenda.flatMap(\.linkedTaskIds))
        let pending = tasks.filter {
            !$0.done && $0.parentTaskId == nil && !taken.contains($0.id) && $0.linkedEventId.map(planned.contains) != true
        }
        let weekday = calendar.component(.weekday, from: now), hour = calendar.component(.hour, from: now)

        guard !agenda.isEmpty || !pending.isEmpty else {
            return Array([
                !onlyToday ? tellWeek : hour < 18 ? tellDay : nil, know(unknown),
                FocusStarter(id: "help", title: "¿En qué me ayudas?", reason: "Planes, avisos, tareas y encargos.",
                             symbol: "questionmark.circle", request: "¿En qué me puedes ayudar?")
            ].compactMap { $0 }.prefix(limit))
        }

        var found: [FocusStarter] = []

        let soon = agenda.filter { $0.startTime > now.addingTimeInterval(2 * 3600) && $0.startTime < day(onlyToday ? 1 : 8) }
        if let event = soon.first(where: { needsPreparation($0.title) && !isPrepared($0, in: agenda) }) {
            let when = dayName(event.startTime, now: now, calendar: calendar)
            found.append(FocusStarter(
                id: "prepare", title: "Preparar \(named(event.title))", reason: NotificationCopy.closed("Es \(when) \(at(event.startTime))"),
                symbol: "book", request: "Ayúdame a preparar «\(event.title)» \(of(when)): ármame un plan con mis horas libres."))
        }

        // Sin pendientes anotados no se habla de ellos: Focus pregunta qué hay que hacer y lo reparte.
        let bare = pending.isEmpty
        let week = bare ? tellWeek : FocusStarter(
            id: "week", title: "Planear mi semana", reason: amounts(agenda.filter { $0.startTime < day(7) }.count, pending.count),
            symbol: "calendar", request: "Ayúdame a planear mi semana: reparte mis tareas entre los días, según lo que ya tengo agendado.")
        // Domingo por la tarde o lunes por la mañana: la semana va antes que el día.
        let weekFirst = (weekday == 1 && hour >= 12) || (weekday == 2 && hour < 12)
        if weekFirst, !onlyToday { found.append(week) }

        switch hour {
        case 0..<12:
            let next = agenda.first { calendar.isDate($0.startTime, inSameDayAs: now) && $0.startTime > now }
            found.append(FocusStarter(
                id: "day", title: "Planear mi día",
                reason: next.map { NotificationCopy.closed("Lo próximo: \(short($0.title)), \(at($0.startTime))") } ?? (isFree ? tellDay.reason : "No tienes nada más agendado hoy."),
                symbol: "sun.max", request: "Ayúdame a planear mi día: \(bare ? findTimes : "qué hago primero y a qué hora hago mis tareas.")"))
        case 12..<18:
            let current = agenda.first { $0.startTime <= now && ($0.endTime ?? $0.startTime) > now }
            let next = agenda.first { calendar.isDate($0.startTime, inSameDayAs: now) && $0.startTime > now }
            found.append(FocusStarter(
                id: "now", title: "¿Qué hago ahora?",
                reason: current.map { "Estás en \(short($0.title))." } ?? next.map { NotificationCopy.closed("Tienes libre hasta \(at($0.startTime).dropFirst(2))") } ?? (isFree ? "Según lo que tienes pendiente y la hora." : "No tienes nada más agendado hoy."),
                symbol: "location.north", request: "¿Qué me conviene hacer ahora?"))
        case _ where onlyToday:
            let left = pending.filter { ($0.dueDate ?? .distantFuture) < day(1) && ($0.lastDay(calendar: calendar) == nil || $0.isLate(now, calendar: calendar)) }.count
            if left > 0 {
                found.append(FocusStarter(
                    id: "close", title: "Cerrar mi día", reason: left == 1 ? "Te queda una tarea." : "Te quedan \(left) tareas.",
                    symbol: "moon", request: "Ayúdame a cerrar el día: qué alcanzo a hacer hoy todavía y qué hago con lo que me queda pendiente."))
            }
        default:
            let first = agenda.first { calendar.isDate($0.startTime, inSameDayAs: day(1)) }
            found.append(FocusStarter(
                id: "tomorrow", title: "Preparar mañana",
                reason: first.map { "Empiezas \(at($0.startTime)) con \(short($0.title))." } ?? "Aún no tienes nada agendado.",
                symbol: "sunrise", request: "Ayúdame a preparar mañana: \(bare ? findTimes : "qué tengo, qué dejo listo hoy y cuándo hago mis tareas.")"))
        }

        let late = pending.filter { $0.isLate(now, calendar: calendar) }.count, undated = pending.filter { $0.dueDate == nil }.count
        if late + undated >= 2 {
            let parts = [late > 0 ? "\(late) \(late == 1 ? "atrasada" : "atrasadas")" : nil, undated > 0 ? "\(undated) sin fecha" : nil]
            found.append(FocusStarter(
                id: "tidy", title: "Ordenar mis tareas", reason: "Tienes \(parts.compactMap { $0 }.joined(separator: " y ")).",
                symbol: "checklist", request: "Ordena mis tareas: dime cuál va primero y propón un día para cada una."))
        }

        // El pendiente con fecha más cercana que aún no tiene un rato en la agenda.
        if !onlyToday, let task = pending.filter({ $0.dueDate.map { $0 >= day(1) && $0 < day(8) } == true && $0.lastDay(calendar: calendar) == nil }).min(by: { $0.dueDate! < $1.dueDate! }) {
            let when = dayName(task.dueDate!, now: now, calendar: calendar)
            found.append(FocusStarter(
                id: "slot", title: "Buscar un rato para \(short(task.title, starting: true))", reason: "Es para \(when).",
                symbol: "clock", request: "¿Cuándo me conviene hacer «\(task.title)»? Proponme un horario libre antes \(of(when))."))
        }

        if !weekFirst, !onlyToday { found.append(week) }
        // Sabiendo poco, conocerla va entre lo primero: todo lo demás mejora con eso.
        if let know = know(unknown) { found.insert(know, at: unknown! > AboutMe.topicCount / 2 ? min(1, found.count) : found.count) }
        return Array(found.prefix(limit))
    }

    private static let findTimes = "pregúntame qué tengo que hacer y busca a qué hora me conviene cada cosa."

    /// Para quien todavía no anota pendientes: se los cuenta a Focus y vuelven como plan.
    private static let tellDay = FocusStarter(
        id: "day", title: "Planear mi día", reason: "Dime qué quieres hacer y te busco la hora.",
        symbol: "sun.max", request: "Ayúdame a planear mi día: \(findTimes)")
    private static let tellWeek = FocusStarter(
        id: "week", title: "Planear mi semana", reason: "Dile qué tienes que hacer y te lo reparte.",
        symbol: "calendar", request: "Ayúdame a planear mi semana: pregúntame qué tengo que hacer y repártelo entre los días.")

    static let knowID = "know"

    /// No envía nada: abre las preguntas (`KnowMeView`). `request` es para quien prefiere conversarlo.
    static func know(_ unknown: Int?) -> FocusStarter? {
        guard let unknown, unknown >= 3 else { return nil }
        let total = AboutMe.topicCount
        return FocusStarter(
            id: knowID, title: "Que me conozcas mejor",
            reason: unknown == total ? "Preguntas cortas, y lo que te propongo calza contigo." : "Ya sé \(total - unknown) de \(total) cosas de ti. Sigue con el resto.",
            symbol: "person.crop.circle", request: "Quiero que me conozcas mejor. Hazme una pregunta corta a la vez.")
    }

    // MARK: - Lecturas

    /// Lo que suele pedir trabajo antes: una prueba, una entrevista, un viaje.
    static func needsPreparation(_ title: String) -> Bool {
        let text = NovaResponder.normalizeForFuzzy(title)
        guard text.range(of: #"\b(medico|dental|dentista|repasar|estudiar|preparar)\b"#, options: .regularExpression) == nil else { return false }
        return text.range(of: #"\b(pruebas?|examen|examenes|certamen|solemne|parcial|control|disertacion|presentacion|exposicion|entrevista|defensa|audicion|viaje|viajar|mudanza|cumpleanos|matrimonio)\b"#,
                          options: .regularExpression) != nil
    }

    /// «la prueba de historia», «el cumpleaños de Tomás». Lo que no empieza así va entre comillas.
    private static func named(_ title: String) -> String {
        let word = NovaResponder.normalizeForFuzzy(title).split(separator: " ").first.map(String.init) ?? "", article: String
        switch word {
        case "examen", "certamen", "parcial", "control", "viaje", "cumpleanos", "matrimonio": article = "el"
        case "prueba", "solemne", "disertacion", "presentacion", "exposicion", "entrevista", "defensa", "audicion", "mudanza": article = "la"
        case "examenes": article = "los"
        case "pruebas": article = "las"
        default: return "«\(short(title))»"
        }
        return "\(article) \(short(title, starting: true))"
    }

    /// Ya hay algo agendado antes para prepararlo («Estudiar para la prueba de historia»).
    private static func isPrepared(_ event: FocusEvent, in agenda: [FocusEvent]) -> Bool {
        let words = Set(NovaResponder.normalizeForFuzzy(event.title).split(separator: " ").filter { $0.count >= 5 })
        return agenda.contains { other in
            guard other.id != event.id, other.startTime < event.startTime else { return false }
            let title = NovaResponder.normalizeForFuzzy(other.title)
            return title.range(of: #"\b(prepar|estudi|repas|ensay)"#, options: .regularExpression) != nil
                && !words.isDisjoint(with: title.split(separator: " "))
        }
    }

    private static func amounts(_ activities: Int, _ tasks: Int) -> String {
        let parts = [activities > 0 ? "\(activities) \(activities == 1 ? "actividad" : "actividades")" : nil,
                     tasks > 0 ? "\(tasks) \(tasks == 1 ? "tarea" : "tareas")" : nil].compactMap { $0 }
        return parts.isEmpty ? "Reparte lo que tienes que hacer." : "Tienes \(parts.joined(separator: " y "))."
    }

    /// «hoy», «mañana», «el viernes» o «el 3 de enero».
    static func dayName(_ date: Date, now: Date, calendar: Calendar) -> String {
        let days = calendar.days(from: now, to: date)
        if days == 0 { return "hoy" }
        if days == 1 { return "mañana" }
        if (2...6).contains(days) { return "el \(weekday(date, calendar: calendar))" }
        let months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
        return "el \(calendar.component(.day, from: date)) de \(months[calendar.component(.month, from: date) - 1])"
    }

    /// «viernes».
    static func weekday(_ date: Date, calendar: Calendar) -> String {
        ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"][calendar.component(.weekday, from: date) - 1]
    }

    /// «de mañana», «del viernes».
    private static func of(_ when: String) -> String { when.hasPrefix("el ") ? "d\(when)" : "de \(when)" }

    /// Un título largo se corta en una palabra entera.
    private static func short(_ title: String, starting lowercased: Bool = false, max: Int = 28) -> String {
        var text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count > max {
            let cut = text.prefix(max), end = cut.lastIndex(of: " ") ?? cut.endIndex
            text = cut[..<end].trimmingCharacters(in: .whitespaces) + "…"
        }
        guard lowercased, let first = text.first, text.dropFirst().first?.isUppercase != true else { return text }
        return first.lowercased() + text.dropFirst()
    }
}
