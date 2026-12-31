import Foundation

/// La hoja donde se arma el día, con lo que se mira al abrirla.
struct DayPlanStart: Identifiable, Equatable {
    let id = UUID()
    var scope: DayPlan.Scope
    /// Viene de una tarjeta que ya lo mostraba: se abre con lo mismo, y lo que esa dejó fuera queda abajo para sumarlo.
    var isOffer = false
}

/// Una cosa de un plan ofrecido en la conversación. Al decir que sí se arma de nuevo con esas horas: lo que ya pasó, o se cruzó con
/// algo que llegó después, busca otra.
struct PlannedBlock: Codable, Hashable {
    /// El de su lugar en el plan (`DayPlan.Item.id`).
    let item: String
    let title: String
    let start: Date
    let end: Date
    /// La tarea que se haría ahí.
    var task: UUID?
}

/// Lo que la persona ya decidió de sus planes. Cada día es «2026-12-31» y cada nombre va como lo deja `PersonalHabits.normalized`.
struct PlanBook: Codable, Equatable {
    /// Lo que iba en un plan que aceptó o descartó: ese día no se le ofrece otra vez. Lo que anote después, sí.
    private(set) var seen: [String: Set<String>] = [:]
    /// Lo que sacó con «Hoy no»: tampoco vuelve cuando ella misma arma el día, aunque queda a mano para sumarlo.
    private(set) var out: [String: Set<String>] = [:]
    /// Lo que iba en los planes que descartó estos siete días, por el día en que lo dijo.
    private(set) var refused: [String: Set<String>] = [:]

    /// Lo que ya dijo que no en dos días distintos: no se le ofrece otra vez en la semana.
    var tiring: Set<String> { Set(Dictionary(grouping: refused.values.flatMap { $0 }, by: { $0 }).filter { $0.value.count > 1 }.keys) }

    /// `considered`: lo que se había mirado cuando se le ofreció. Sin eso, lo de este plan.
    mutating func settle(_ plan: DayPlan, considered: Set<String>? = nil, isDeclined: Bool = false, calendar: Calendar = .current) {
        let today = FocusMode.day(plan.now, calendar)
        (seen, out) = (seen.filter { $0.key >= today }, out.filter { $0.key >= today })
        let week = FocusMode.day(calendar.date(byAdding: .day, value: -6, to: plan.now) ?? plan.now, calendar)
        refused = refused.filter { $0.key >= week }
        if isDeclined { refused[today, default: []].formUnion(plan.added.map { PersonalHabits.normalized($0.title) }) }
        func names(_ reasons: [DayPlan.Aside.Reason]) -> Set<String> { Set(plan.aside.filter { reasons.contains($0.reason) }.map { PersonalHabits.normalized($0.title) }) }
        // Lo que no cupo, o espera que ella diga la hora, sigue sin resolver: se le puede ofrecer de otra forma.
        let removed = names([.removed]), open = isDeclined ? [] : names([.noRoom, .needsHour])
        for day in plan.days {
            let key = FocusMode.day(day.date, calendar), added = Set(day.added.map { PersonalHabits.normalized($0.title) })
            // De una semana, cada día se queda con lo suyo: lo que no se puso se puede ofrecer cuando llegue.
            seen[key, default: []].formUnion(plan.scope == .week ? added.union(removed) : (considered ?? plan.names).subtracting(open).union(added))
            if !isDeclined { out[key] = (out[key] ?? []).union(removed).subtracting(added) }
        }
    }

    func has(_ title: String, on day: Date, calendar: Calendar) -> Bool { seen[FocusMode.day(day, calendar)]?.contains(PersonalHabits.normalized(title)) == true }
}

/// «Organízame el día», «¿me ordenas la semana?», «ármame un plan para mañana, porfa»: un mensaje que pide eso y nada más. Lo contesta el
/// iPhone, sin IA y sin cuenta. Con una condición o algo más adentro («…pero deja libre la tarde») lo lee el asistente, como siempre.
struct DayAsk: Equatable {
    /// `nil`: no dijo de cuándo.
    let scope: DayPlan.Scope?

    init?(_ message: String) {
        // Lo que se dice por cortesía no cambia el pedido.
        let courtesy: Set<String> = ["hola", "holi", "oye", "focus", "porfa", "porfas", "porfavor", "porfis", "plis", "please", "gracias", "ahora", "ya", "bien", "mejor", "bueno", "dale", "ok", "entonces", "si", "rapido", "tu"]
        let words = AboutMe.fold(message).replacingOccurrences(of: "por favor", with: " ").components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && !courtesy.contains($0) }
        guard (2...12).contains(words.count) else { return nil }
        let text = words.joined(separator: " ")
        func says(_ pattern: String) -> Bool { text.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil }

        let plea = "(?:(?:(?:me |nos )?(?:puedes|podrias|podras)(?: ayudar a)?|(?:me |nos )?(?:ayudas|ayudarias) a|ayuda(?:me|nos) a|(?:necesito |quiero )?ayuda para|(?:quiero|necesito|quisiera)(?: que)?|vamos a) )?"
        let arrange = plea + "(?:me |nos )?(?:orden|organi[zc]|arm|planifi(?:c|qu)|plane|program|acomod|estructur|prepar)(?:a|as|ame|anos|ar|arme|arnos|es|emos) "
        let plan = plea + "(?:me |nos )?(?:haz|hazme|haces|hagas|hacer|hacerme|arma|armame|armas|armes|armar|armarme|prepara|preparame|dame|crea|creame|propon|proponme|quiero|necesito) (?:el |un |mi )?(?:plan|horario) (?:para |de |pa )?"
        let things = "(?:(?:mis|las|todas mis) (?:tareas|cosas) |(?:mis|los|todos mis) pendientes )", whole = "(?:el|mi|este|todo el|todo mi|del?) dia", week = "(?:la|mi|esta|toda la|toda mi) semana"
        let tomorrow = "manana|\(whole) (?:de |para )?manana|lo de manana|\(things)(?:de|para) manana"
        let today = "hoy|\(whole) (?:de |para )?hoy|lo de hoy|\(things)(?:de|para) hoy|(?:la|mi|esta) tarde(?: de hoy)?"
        if says("(?:\(arrange)|\(plan))(?:\(tomorrow))") { scope = .tomorrow }
        else if says("(?:\(arrange)|\(plan))(?:\(today))") { scope = .today }
        else if says("(?:\(arrange)|\(plan))(?:\(week)|\(things)(?:de|para) (?:la|esta) semana)") { scope = .week }
        else if says("(?:\(arrange)|\(plan))\(whole)") || says("\(arrange)(?:mis|las|todas mis) tareas|\(arrange)(?:mis|los|todos mis) pendientes") { scope = nil }
        else { return nil }
    }
}

extension DayPlan.Scope {
    /// El que contiene esos ratos.
    static func covering(_ blocks: [PlannedBlock], now: Date, calendar: Calendar = .current) -> DayPlan.Scope {
        let days = calendar.days(from: now, to: blocks.map(\.start).max() ?? now)
        return days <= 0 ? .today : days == 1 ? .tomorrow : .week
    }
}

extension HilanteInitiative {
    /// Ya va en el día armado: ofrecerlo aparte sería preguntar lo mismo dos veces.
    func isPart(of plan: DayPlan) -> Bool {
        let tasks = plan.added.compactMap { $0.task?.id }
        switch proposal {
        case .scheduleTask(let id, _, _): return tasks.contains(id)
        case .moveTasks(let ids, _): return ids.contains(where: tasks.contains)
        // Primero el día; lo que sigue se decide después.
        case .addHabit: return [.habit, .goal, .study].contains(kind)
        case .arrange: return true
        case .remind, .remindAlways, .extendSeries, .addConnected, nil: return false
        }
    }
}

extension FocusDataStore {
    /// Cómo puede quedar ese día, con todo puesto. `isAsked`: lo pidió la persona, y entonces va todo aunque haya dormido poco o ya
    /// se le hubiera ofrecido.
    func dayPlan(_ scope: DayPlan.Scope, choices: [String: DayPlan.Choice] = [:], keeping: [String: Date] = [:], isAsked: Bool = true,
                 now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> DayPlan {
        var known = DayPlan.Sources()
        known.events = agendaWithWorkouts(calendar)
        known.tasks = tasksWithoutPlace
        known.wholeDays = allDayEvents
        known.about = aboutMe
        known.goals = Goals.all(in: known.about, book: goalBook)
        known.goalBook = goalBook
        if settings.habitProposalsOn { known.habits = learnedHabits(now: now, calendar: calendar) }
        known.modes = modeBook
        if settings.leaveAlertsOn {
            for trip in trips where known.events.contains(where: { $0.id == trip.eventID && trip.fits($0) }) { known.leaving[trip.eventID] = trip.leaveAt }
        }
        known.isLight = !isAsked && LighterDay.isOn(rest, answers: hilanteInitiatives, now: now)
        known.settled = isAsked ? planBook.out : planBook.seen
        known.isOffer = !isAsked
        // Lo que ya descartó suelto no vuelve adentro de un plan que nadie pidió.
        if !isAsked {
            for one in hilanteInitiatives.filter({ $0.status == .dismissed }).flatMap(subjects) { known.settled[FocusMode.day(one.day, calendar), default: []].insert(PersonalHabits.normalized(one.title)) }
            // Y a lo que dijo que no dos días de esta semana no se le insiste, salvo que venza.
            for day in [now, calendar.date(byAdding: .day, value: 1, to: now) ?? now] {
                let due = Set(known.tasks.filter { task in !task.done && task.dueDate.map { calendar.isDate($0, inSameDayAs: day) } == true }.map { PersonalHabits.normalized($0.title) })
                known.settled[FocusMode.day(day, calendar), default: []].formUnion(planBook.tiring.subtracting(due))
            }
        }
        return DayPlanner(scope, from: known, choices: choices, keeping: keeping, now: now, calendar: calendar).plan()
    }

    /// El que Focus ofrece sin que se lo pidan: el de hoy y, al anochecer, con lo de hoy resuelto, el de mañana. Con una sola cosa
    /// por acomodar basta una propuesta suelta.
    func offeredDayPlan(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> DayPlan? {
        guard hilanteInitiativeEnabled, novaPendingProposal == nil, mode(on: now, calendar: calendar)?.silences(.dayPlan) != true else { return nil }
        let scopes: [DayPlan.Scope] = DayPlanner.isEvening(now, calendar) ? [.today, .tomorrow] : [.today]
        return scopes.lazy.compactMap { scope -> DayPlan? in
            guard let day = scope == .today ? now : calendar.date(byAdding: .day, value: 1, to: now), self.mode(on: day, calendar: calendar)?.silences(.dayPlan) != true,
                  !self.aboutMe.keepsFree(day, calendar: calendar) else { return nil }
            let plan = self.dayPlan(scope, isAsked: false, now: now, calendar: calendar)
            return plan.added.count >= DayPlan.worthIt ? plan : nil
        }.first
    }

    /// La respuesta a su tarjeta. `false` si ya no había nada que guardar.
    func settleDayPlan(_ plan: DayPlan, accepting: Bool) -> Bool {
        guard !accepting else { return applyDayPlan(plan) }
        declineDayPlan(plan)
        return true
    }

    /// Lo mismo que se ofreció, con lo que cambió desde entonces.
    func revised(_ blocks: [PlannedBlock], now: Date, calendar: Calendar) -> DayPlan {
        let wanted = Dictionary(blocks.map { ($0.item, DayPlan.Choice(fate: .wanted)) }, uniquingKeysWith: { first, _ in first })
        let starts = Dictionary(blocks.map { ($0.item, $0.start) }, uniquingKeysWith: { first, _ in first })
        return dayPlan(.covering(blocks, now: now, calendar: calendar), choices: wanted, keeping: starts, now: now, calendar: calendar).only(Set(wanted.keys))
    }

    /// Ya dijo que no, al descartar el plan que lo traía.
    func isSettled(_ initiative: HilanteInitiative, calendar: Calendar) -> Bool {
        let subjects = subjects(of: initiative)
        return !subjects.isEmpty && subjects.allSatisfy { planBook.has($0.title, on: $0.day, calendar: calendar) }
    }

    /// Qué pondría en la agenda, y qué día.
    private func subjects(of initiative: HilanteInitiative) -> [(title: String, day: Date)] {
        switch initiative.proposal {
        case .scheduleTask(let id, let start, _): return tasks.filter { $0.id == id }.map { ($0.title, start) }
        case .moveTasks(let ids, let day): return tasks.filter { ids.contains($0.id) }.map { ($0.title, day) }
        case .addHabit(let title, let start, _, _, _, _): return [(title, start)]
        case .arrange, .remind, .remindAlways, .extendSeries, .addConnected, nil: return []
        }
    }

    /// Lo pidió conversando: se abre la hoja con el día ya armado, y dice qué va a ver. `nil` si no hay nada por acomodar.
    func takeDayPlan(_ ask: DayAsk, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> String? {
        let scope = ask.scope ?? .usual(at: now, calendar: calendar)
        guard dayPlan(scope, now: now, calendar: calendar).isUseful else { return nil }
        dayPlanAsked = DayPlanStart(scope: scope)
        let what: String
        switch scope {
        case .today: what = "tu día"
        case .tomorrow: what = "mañana"
        case .week: what = "tu semana"
        }
        return "Te muestro cómo puede quedar \(what). Lo dejas así con un toque."
    }

    /// La hoja que contesta una de las ideas de la barra, si hay algo por acomodar. Si no, se conversa.
    func planScope(for starter: FocusStarter, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> DayPlan.Scope? {
        let scope: DayPlan.Scope
        switch starter.id {
        case "day": scope = .today
        case "tomorrow": scope = .tomorrow
        case "week", "tidy": scope = .week
        default: return nil
        }
        return dayPlan(scope, now: now, calendar: calendar).isUseful ? scope : nil
    }
}
