import Foundation

/// Hoy sin nada en la agenda: qué avanzar y qué pedirle a Focus, para que un día libre no sea una pantalla en
/// blanco. Solo habla de hoy: los otros días están en Agenda. Se arma con lo que ya está en este iPhone; no llama a la IA.
enum QuietDay {
    // MARK: Cómo está el día

    /// `isOver`: hoy tuvo algo y ya pasó.
    /// `inSession`: se está concentrando ahora mismo, y lo suyo ya está arriba.
    /// `hasPriorities`: debajo hay tareas o avisos de hoy. Lo que se terminó es la agenda, no el día.
    /// `hasAllDay`: hay algo que dura todo el día, como un retiro o un feriado. Ya se lee arriba.
    static func title(isOver: Bool, hasAllDay: Bool = false, inSession: Bool = false, hasPriorities: Bool = false) -> String {
        guard isOver || inSession else { return hasAllDay ? "Hoy no tienes nada con hora" : "Hoy tienes la agenda libre" }
        return (inSession ? "Después" : "Ya") + " no te queda nada " + (hasPriorities ? "en la agenda" : "hoy")
    }

    /// Solo lo que no se ve ya en la pantalla: un día libre se lee de un vistazo.
    /// `isBlank`: tampoco hay tareas. `recap`: lo que ya hizo, si el día terminó.
    static func detail(hasPriorities: Bool, mode: FocusMode.Kind?, isKeptFree: Bool, isBlank: Bool, canAsk: Bool, recap: String? = nil) -> String? {
        if hasPriorities { return nil }
        if mode == .vacation { return "Disfruta. Tus tareas y tus metas esperan." }
        if mode == .calm { return "Con calma: nada te apura." }
        if isKeptFree { return "Me pediste dejarte este día libre." }
        if let recap { return recap }
        guard canAsk else { return "Anota una idea, una tarea o un evento." }
        return isBlank ? "Cuéntame qué tienes que hacer y lo ordeno contigo." : nil
    }

    /// Lo que ya hizo hoy: «Tuviste 3 actividades y completaste 2 tareas.» Una sola cosa no alcanza para un resumen.
    static func recap(events: [FocusEvent], tasks: [FocusTask], now: Date, calendar: Calendar = .current) -> String? {
        let had = past(events, now: now, calendar: calendar).count
        let done = tasks.filter { $0.done && $0.doneAt.map { calendar.isDate($0, inSameDayAs: now) } == true }.count
        guard had + done > 1 else { return nil }
        let parts = [had > 0 ? "tuviste \(had == 1 ? "una actividad" : "\(had) actividades")" : nil,
                     done > 0 ? "completaste \(done == 1 ? "una tarea" : "\(done) tareas")" : nil].compactMap { $0 }.joined(separator: " y ")
        return parts.prefix(1).uppercased() + parts.dropFirst() + "."
    }

    // MARK: Qué avanzar

    static let ideaPrefix = "free-"
    /// Más que eso en un día es insistir.
    static let ideaLimit = 3

    /// Una tarea que no es para hoy y que hoy cabe en un rato libre. Lo de hoy y lo atrasado ya está en «Lo importante».
    /// A lo que la persona dijo que no, no se vuelve.
    static func idea(tasks: [FocusTask], events: [FocusEvent], about: AboutMe, seen: [HilanteInitiative], now: Date, calendar: Calendar = .current) -> HilanteInitiative? {
        let ideas = seen.filter { $0.id.hasPrefix(ideaPrefix) }, today = calendar.startOfDay(for: now)
        guard ideas.filter({ $0.createdAt >= today }).count < ideaLimit, !DayOff.isFeast(now, calendar) else { return nil }
        let settled = ideas.filter { $0.status == .dismissed || $0.createdAt >= today }
        let open = tasks.filter { task in
            !task.done && task.parentTaskId == nil && task.dueDate.map { calendar.startOfDay(for: $0) > today } != false && task.lastDay(calendar: calendar) == nil
                && !settled.contains { $0.id.hasPrefix(ideaPrefix + task.id.uuidString) }
        }
        guard !open.isEmpty,
              let gap = FreeTime.days(events: events, tasks: open, about: about, now: now, calendar: calendar, count: 1).first?.gaps.first(where: { $0.task != nil }),
              let task = gap.task, let slot = gap.slot else { return nil }
        let from = HilanteInitiativePlanner.clock(slot.start, calendar), to = HilanteInitiativePlanner.clock(slot.end, calendar)
        return HilanteInitiative(id: "\(ideaPrefix)\(task.id.uuidString)-\(Int(today.timeIntervalSince1970))", kind: .scheduleTask,
                                 message: "Hoy tienes libre de \(from) a \(to). ¿Avanzamos «\(task.title)»?",
                                 proposal: .scheduleTask(taskID: task.id, start: slot.start, end: slot.end), actionLabel: "Agendar a las \(from)", createdAt: now, status: .pending)
    }

    /// Una tarea que ya se lee en «Lo importante» no vuelve debajo en otra tarjeta: su hora se decide en la pestaña Focus.
    static func repeats(_ initiative: HilanteInitiative, listed: Set<UUID>) -> Bool {
        if case .scheduleTask(let task, _, _) = initiative.proposal { return listed.contains(task) }
        return false
    }

    // MARK: El camino del sol

    /// En qué va el día, para dibujarlo: de día el sol y de noche la luna, cada uno de 0 (recién sale) a 1.
    static func sky(at now: Date, calendar: Calendar = .current) -> (isNight: Bool, progress: Double) {
        let hour = Double(calendar.component(.hour, from: now)) + Double(calendar.component(.minute, from: now)) / 60
        let dawn = 6.5, dusk = 20.5
        if hour >= dawn, hour < dusk { return (false, (hour - dawn) / (dusk - dawn)) }
        return (true, (hour >= dusk ? hour - dusk : hour + 24 - dusk) / (24 - dusk + dawn))
    }

    /// Las horas que se leen bajo ese camino, repartidas parejo.
    static func hours(isNight: Bool, near now: Date, calendar: Calendar = .current) -> [Date] {
        (isNight ? [21, 0, 3, 6] : [8, 12, 16, 20]).compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: now) }
    }

    /// Las actividades de hoy que ya pasaron, a su hora: dejan su marca en el camino.
    static func past(_ events: [FocusEvent], now: Date, calendar: Calendar = .current) -> [Date] {
        events.filter { $0.isReminder != true && $0.alarm != true && $0.status != .cancelled && $0.startTime < now && calendar.isDate($0.startTime, inSameDayAs: now) }.map(\.startTime)
    }

    // MARK: Algo distinto

    static let outingID = "outing"

    /// Un encargo para quien tiene el día libre: Focus busca en internet qué hacer cerca. `request` queda
    /// escrito para que la persona lo cambie o lo mande; sin ciudad conocida, falta decirla. Tarde en la noche ya no
    /// alcanza a salir.
    static func outing(city: String?, now: Date, calendar: Calendar = .current) -> FocusStarter? {
        let hour = calendar.component(.hour, from: now), day = hour < 17 ? "hoy" : "esta noche"
        guard hour < 21 else { return nil }
        return FocusStarter(id: outingID, title: "Algo para hacer \(day)", reason: "Busco en internet qué hay cerca y te traigo ideas.", symbol: "map",
                            request: "Búscame algo para hacer \(day) en \(city.map { "\($0), con horario y precio" } ?? "")")
    }
}
