import Foundation

/// Hoy sin nada en la agenda: qué avanzar, qué viene en la semana y qué pedirle a Focus, para que un día
/// libre no sea una pantalla en blanco. Se arma con lo que ya está en este iPhone; no llama a la IA.
enum QuietDay {
    // MARK: Cómo está el día

    /// `isOver`: hoy tuvo algo y ya pasó.
    /// `inSession`: se está concentrando ahora mismo, y lo suyo ya está arriba.
    static func title(isOver: Bool, inSession: Bool = false) -> String {
        if inSession { return "Después no te queda nada hoy" }
        return isOver ? "Ya no te queda nada hoy" : "Hoy tienes la agenda libre"
    }

    /// Solo lo que no se ve ya en la pantalla: un día libre se lee de un vistazo.
    /// `isBlank`: tampoco hay tareas ni nada en la semana.
    static func detail(hasPriorities: Bool, mode: FocusMode.Kind?, isKeptFree: Bool, isBlank: Bool, canAsk: Bool) -> String? {
        if hasPriorities { return nil }
        if mode == .vacation { return "Disfruta. Tus tareas y tus metas esperan." }
        if mode == .calm { return "Con calma: nada te apura." }
        if isKeptFree { return "Me pediste dejarte este día libre." }
        guard canAsk else { return "Anota una idea, una tarea o un evento." }
        return isBlank ? "Cuéntame qué tienes que hacer y lo ordeno contigo." : nil
    }

    // MARK: Qué avanzar

    static let ideaPrefix = "free-"
    /// Más que eso en un día es insistir.
    static let ideaLimit = 3

    /// Una tarea que no es para hoy y que hoy cabe en un rato libre. Lo de hoy y lo atrasado ya está en «Lo importante».
    /// A lo que la persona dijo que no, no se vuelve.
    static func idea(tasks: [FocusTask], events: [FocusEvent], about: AboutMe, seen: [HilanteInitiative], now: Date, calendar: Calendar = .current) -> HilanteInitiative? {
        let ideas = seen.filter { $0.id.hasPrefix(ideaPrefix) }, today = calendar.startOfDay(for: now)
        guard ideas.filter({ $0.createdAt >= today }).count < ideaLimit else { return nil }
        let settled = ideas.filter { $0.status == .dismissed || $0.createdAt >= today }
        let open = tasks.filter { task in
            !task.done && task.parentTaskId == nil && task.dueDate.map { calendar.startOfDay(for: $0) > today } != false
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

    // MARK: Lo que viene

    static let glance = 3

    /// Lo próximo de la semana. Lo de casi todos los días y los despertadores se dejan de lado, salvo que no haya más.
    static func upcoming(_ events: [FocusEvent], now: Date, calendar: Calendar = .current) -> [FocusEvent] {
        let today = calendar.startOfDay(for: now)
        guard let from = calendar.date(byAdding: .day, value: 1, to: today), let to = calendar.date(byAdding: .day, value: 8, to: today) else { return [] }
        let coming = events.filter { $0.status != .done && $0.status != .cancelled && $0.startTime >= from && $0.startTime < to }
            .sorted { ($0.startTime, $0.id.uuidString) < ($1.startTime, $1.id.uuidString) }
        let days = Dictionary(grouping: coming) { PersonalHabits.normalized($0.title) }.mapValues { Set($0.map { calendar.startOfDay(for: $0.startTime) }).count }
        func first(_ isWanted: (FocusEvent) -> Bool) -> [FocusEvent] {
            var named = Set<String>()
            return Array(coming.filter { isWanted($0) && named.insert(PersonalHabits.normalized($0.title)).inserted }.prefix(glance))
        }
        let notable = first { $0.alarm != true && days[PersonalHabits.normalized($0.title), default: 0] < 4 }
        return notable.isEmpty ? first { _ in true } : notable
    }

    /// «Mañana», «Lunes».
    static func day(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let name = FocusStarterPlanner.dayName(date, now: now, calendar: calendar)
        let day = name.hasPrefix("el ") ? String(name.dropFirst(3)) : name
        return day.prefix(1).uppercased() + day.dropFirst()
    }

    /// Si todo es del mismo día, ese día va arriba una sola vez y cada cosa muestra solo su hora.
    static func sharedDay(_ events: [FocusEvent], now: Date, calendar: Calendar = .current) -> String? {
        guard let first = events.first, events.allSatisfy({ calendar.isDate($0.startTime, inSameDayAs: first.startTime) }) else { return nil }
        return day(first.startTime, now: now, calendar: calendar)
    }

    /// «Mañana · 9:00 a. m.», con la hora como la muestra el resto de Hoy.
    static func when(_ event: FocusEvent, now: Date, calendar: Calendar = .current) -> String {
        "\(day(event.startTime, now: now, calendar: calendar)) · \(event.startTime.formatted(.dateTime.hour().minute()))"
    }

    // MARK: El camino del sol

    /// En qué va el día, para dibujarlo: de día el sol y de noche la luna, cada uno de 0 (recién sale) a 1.
    static func sky(at now: Date, calendar: Calendar = .current) -> (isNight: Bool, progress: Double) {
        let hour = Double(calendar.component(.hour, from: now)) + Double(calendar.component(.minute, from: now)) / 60
        let dawn = 6.5, dusk = 20.5
        if hour >= dawn, hour < dusk { return (false, (hour - dawn) / (dusk - dawn)) }
        return (true, (hour >= dusk ? hour - dusk : hour + 24 - dusk) / (24 - dusk + dawn))
    }

    // MARK: Algo distinto

    static let outingID = "outing"

    /// Un encargo para quien tiene el día libre: Focus busca en internet qué hacer cerca. `request` queda
    /// escrito para que la persona lo cambie o lo mande; sin ciudad conocida, falta decirla.
    static func outing(city: String?, now: Date, calendar: Calendar = .current) -> FocusStarter {
        let day = calendar.component(.hour, from: now) < 17 ? "hoy" : "mañana"
        return FocusStarter(id: outingID, title: "Algo para hacer \(day)", reason: "Busco en internet qué hay cerca y te traigo ideas.", symbol: "map",
                            request: "Búscame algo para hacer \(day) en \(city.map { "\($0), con horario y precio" } ?? "")")
    }
}
