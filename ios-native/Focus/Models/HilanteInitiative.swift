import Foundation

/// Algo que Hilante escribe por iniciativa propia, con una propuesta concreta
/// opcional. Se calcula con las tareas y la agenda guardadas en este iPhone:
/// no llama a ningún servicio de IA ni envía datos fuera del dispositivo.
struct HilanteInitiative: Identifiable, Codable, Hashable {
    /// `morningBrief` es el saludo del día, a la hora en que se abra Focus.
    /// `habit` propone algo que la persona suele hacer ese día de la semana.
    /// `series` ofrece seguir con algo de todos los días que está por acabarse.
    /// `goal` propone un rato para algo que la persona quiere lograr y `goalRecap` cuenta el domingo cómo fue.
    /// `connected` trae algo que vence hoy en otra app conectada y no está en Focus.
    /// `study` propone un rato para estudiar una prueba que viene.
    /// `rest` ofrece un día más liviano después de dormir poco.
    /// `dayPlan` trae el día armado entero.
    enum Kind: String, Codable { case morningBrief, scheduleTask, eveningWrap, moveOverdue, tightAgenda, eventReminder, habit, series, connected, goal, goalRecap, study, rest, dayPlan }

    /// `delivered` es un mensaje sin decisión pendiente. Los demás estados
    /// describen el ciclo de una propuesta.
    enum Status: String, Codable { case pending, accepted, dismissed, expired, delivered }

    enum Proposal: Codable, Hashable {
        case scheduleTask(taskID: UUID, start: Date, end: Date)
        case moveTasks(taskIDs: [UUID], to: Date)
        case remind(eventID: UUID, minutes: Int)
        /// El mismo aviso en esta y en todas las que vienen iguales.
        case remindAlways(eventID: UUID, minutes: Int)
        /// Poner en la agenda algo que la persona repite cada semana.
        case addHabit(title: String, start: Date, end: Date?, section: EventSection, isReminder: Bool, reminderOffsets: [Int])
        /// Dos semanas más de una serie; `lastID` es su última fecha.
        case extendSeries(lastID: UUID)
        /// Sumar a las tareas algo que la persona tiene en otra app. Allá no cambia nada.
        case addConnected(title: String, day: Date, time: Date?)
        /// Dejar el día armado, con cada cosa a su hora. `considered`: los nombres de todo lo que se miró al armarlo.
        case arrange(blocks: [PlannedBlock], considered: Set<String>)
    }

    /// La propuesta que ya estaba en la pantalla, con las palabras de ahora.
    var reworded: HilanteInitiative {
        guard kind == .goal else { return self }
        var copy = self
        copy.message = Goals.reworded(message)
        if case .addHabit(let title, let start, let end, let section, let isReminder, let offsets) = proposal {
            copy.proposal = .addHabit(title: Goals.reworded(title), start: start, end: end, section: section, isReminder: isReminder, reminderOffsets: offsets)
        }
        return copy
    }

    /// Es sobre hoy, y entonces va en Hoy. Lo de otro día se decide en la pestaña Focus. Pasar a mañana lo que quedó
    /// de hoy es de hoy, y una serie que se acaba lo es desde su último día.
    func isAbout(_ today: Date, events: [FocusEvent], calendar: Calendar = .current) -> Bool {
        switch proposal {
        case .scheduleTask(_, let start, _), .addHabit(_, let start, _, _, _, _): return calendar.isDate(start, inSameDayAs: today)
        case .addConnected(_, let day, _): return calendar.isDate(day, inSameDayAs: today)
        case .arrange(let blocks, _): return blocks.allSatisfy { calendar.isDate($0.start, inSameDayAs: today) }
        case .extendSeries(let last):
            return events.first { $0.id == last }.map { $0.startTime < today || calendar.isDate($0.startTime, inSameDayAs: today) } ?? false
        case .moveTasks, .remind, .remindAlways, nil: return true
        }
    }

    /// De qué se trata, sin el día en que se dijo: así termina su identificador.
    var subject: String { String(id.dropLast("-2026-12-26".count)) }

    /// El nombre de algo que la persona no quiso que le avisaran antes.
    var declinedReminder: String? {
        guard status == .dismissed, kind == .eventReminder, let name = message.range(of: "«.+»", options: .regularExpression) else { return nil }
        return PersonalHabits.normalized(String(message[name]))
    }

    /// Estable para el mismo motivo y el mismo día: evita repetir un mensaje
    /// que ya se escribió, se aceptó o se descartó.
    let id: String
    let kind: Kind
    var message: String
    var proposal: Proposal?
    var actionLabel: String?
    let createdAt: Date
    var status: Status
    /// Mensaje de la conversación que lleva este texto.
    var messageID: UUID?
    var resolvedAt: Date?
}

enum HilanteInitiativePlanner {
    static let proposalSpacing: TimeInterval = 30 * 60
    static let dailyProposalLimit = 4
    static let connectedPrefix = "connected-"
    static let retention: TimeInterval = 14 * 24 * 60 * 60
    private static let openingMinute = 8 * 60
    private static let closingMinute = 21 * 60
    private static let eveningHour = 19
    /// Minutos de anticipación del aviso que se propone para una actividad.
    static let reminderLead = 30

    /// Candidatos en orden de preferencia. Quien los guarda decide cuántos
    /// escribe; esta función es pura y no depende del reloj del sistema.
    /// `events` trae hoy y mañana. `canRemind` indica si los avisos están
    /// activos: sin ellos no tiene sentido proponer uno. `name` es cómo quiere
    /// la persona que Focus la llame; el saludo funciona igual sin nombre.
    /// `habits` es lo que la persona repite cada semana y `lead`, los minutos
    /// de anticipación con que suele pedir sus avisos. `standardAlerts` es
    /// cuándo avisa todo lo suyo, `repeating` lo de hoy que vuelve a venir igual,
    /// `saidLately` de qué ya se habló en estos siete días y `declinedReminders`,
    /// lo que no quiso que le avisaran antes.
    static func candidates(
        tasks: [FocusTask], events: [FocusEvent], now: Date, calendar: Calendar = .current, canRemind: Bool = false,
        name: String? = nil, habits: [PersonalHabits.Weekly] = [], lead: Int = reminderLead,
        endingSeries: [DailySeries] = [], about: AboutMe = AboutMe([]), connected: [ConnectedItem] = [],
        goal: Goals.Step? = nil, goalRecap: String? = nil, study: StudyPlan.Step? = nil, rest: RestedDay? = nil,
        standardAlerts: [Int] = EventAlertStyle.beforeAndStart.offsets, repeating: Set<UUID> = [], saidLately: Set<String> = [],
        declinedReminders: Set<String> = []
    ) -> [HilanteInitiative] {
        let today = calendar.startOfDay(for: now), hours = about.hours(from: openingMinute, to: closingMinute)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let dayAfter = calendar.date(byAdding: .day, value: 2, to: today),
              let closing = calendar.date(bySettingHour: hours.close / 60, minute: hours.close % 60, second: 0, of: today)
        else { return [] }
        let day = dayKey(today, calendar)
        let hour = calendar.component(.hour, from: now)
        let agenda = activeAgenda(events, from: today, to: tomorrow)
        let commitments = agenda.filter { $0.isReminder != true }
        let roots = tasks.filter { !$0.done && $0.parentTaskId == nil }
        let dueToday = roots.filter { $0.dueDate.map { calendar.isDate($0, inSameDayAs: now) } == true }
        let overdue = roots.filter { $0.isLate(now, calendar: calendar) }
            .sorted { ($0.dueDate ?? today, $0.id.uuidString) < ($1.dueDate ?? today, $1.id.uuidString) }
        func make(_ id: String, _ kind: HilanteInitiative.Kind, _ message: String,
                  proposal: HilanteInitiative.Proposal? = nil, action: String? = nil) -> HilanteInitiative {
            HilanteInitiative(id: id, kind: kind, message: message, proposal: proposal, actionLabel: action,
                              createdAt: now, status: proposal == nil ? .delivered : .pending)
        }
        var result: [HilanteInitiative] = []

        if let goalRecap { result.append(make(Goals.recapID(now: now, calendar: calendar), .goalRecap, goalRecap)) }

        let ahead = commitments.filter { $0.startTime >= now }
        let nextDay = activeAgenda(events, from: tomorrow, to: dayAfter).filter { $0.isReminder != true && $0.startTime >= tomorrow }
        if let text = brief(hour: hour, greeting: PersonalGreeting.text(name: name, at: now, calendar: calendar) + ".",
                            commitments: commitments.filter { $0.startTime >= today }, ahead: ahead, tomorrow: nextDay,
                            dueToday: dueToday.count, overdue: overdue.count, calendar: calendar) {
            result.append(make("brief-\(day)", .morningBrief, text))
        }

        // Va primero: si nadie la responde, los avisos de todos los días se acaban sin que se note.
        for series in endingSeries {
            let subject = series.last.isReminder == true ? "Tus avisos de" : "Tu serie de"
            let days = calendar.days(from: today, to: series.last.startTime)
            let verb = series.last.isReminder == true ? ("terminaron", "terminan") : ("terminó", "termina")
            let when = days < 0 ? "\(verb.0) ayer" : days == 0 ? "\(verb.1) hoy" : days == 1 ? "\(verb.1) mañana"
                : "\(verb.1) el \(weekdays[calendar.component(.weekday, from: series.last.startTime) - 1])"
            result.append(make(
                "series-\(series.last.id.uuidString)-\(day)", .series,
                "\(subject) «\(series.last.title)» de las \(clock(series.last.startTime, calendar)) \(when). ¿Sigo \(series.weekdaysOnly ? "de lunes a viernes" : "todos los días"), hasta que me digas que pare?",
                proposal: .extendSeries(lastID: series.last.id), action: "Seguir siempre"
            ))
        }

        // Durmió poco: lo que puede esperar no se le agenda hoy, se le ofrece pasarlo a mañana.
        let lighter = rest.flatMap { LighterDay.proposal($0, tasks: tasks, now: now, calendar: calendar) }
        if let lighter { result.append(lighter) }

        // Lo mismo no se ofrece dos veces: si ya anotó estudiar para esa prueba, se le agenda su tarea; y si hoy
        // ya tiene un rato para eso, la tarea no se agenda otra vez.
        let todays = events.filter { $0.status != .cancelled && calendar.isDate($0.startTime, inSameDayAs: now) }
        let unplanned = dueToday.filter { task in
            let isSame = StudyPlan.sameStudy(as: task.title)
            // Un viaje o algo de todo el día no se hace en un rato libre.
            return task.lastDay(calendar: calendar) == nil && !todays.contains { isSame($0.title) }
        }
        let isNoted = study.map { dueToday.map(\.title).contains(where: StudyPlan.sameStudy(as: $0.block.title)) } == true
        if let study, !isNoted {
            let start = study.block.slot.start, at = clock(start, calendar)
            result.append(make(
                StudyPlan.proposalID(study.block, calendar: calendar), .study, StudyPlan.message(study.block, exam: study.exam, now: now, calendar: calendar),
                proposal: .addHabit(title: study.block.title, start: start, end: study.block.slot.end, section: .estudio, isReminder: false, reminderOffsets: []),
                action: calendar.isDate(start, inSameDayAs: now) ? "Agendar a las \(at)" : "Agendar mañana a las \(at)"
            ))
        }

        // Lo que la persona suele hacer ese día de la semana y no está en su
        // agenda: hoy, si todavía falta para la hora; en la noche, lo de mañana.
        var habitDays = [(day: today, word: "hoy")]
        if hour >= eveningHour { habitDays.append((tomorrow, "mañana")) }
        var proposedHabits = 0
        for (target, word) in habitDays {
            let weekday = calendar.component(.weekday, from: target)
            for habit in habits where habit.weekday == weekday && proposedHabits < 2 {
                let key = PersonalHabits.normalized(habit.title)
                guard let start = calendar.date(bySettingHour: habit.startMinutes / 60, minute: habit.startMinutes % 60,
                                                second: 0, of: target),
                      start.timeIntervalSince(now) >= 20 * 60,
                      !events.contains(where: {
                          calendar.isDate($0.startTime, inSameDayAs: target) && PersonalHabits.normalized($0.title) == key
                      }) else { continue }
                let at = clock(start, calendar)
                let end = habit.durationMinutes.map { start.addingTimeInterval(TimeInterval($0 * 60)) }
                // La de la víspera lleva otro identificador: si nadie la respondió,
                // el mismo día se puede volver a proponer; si la descartaron, no.
                result.append(make(
                    "\(habit.id)-\(dayKey(target, calendar))" + (word == "hoy" ? "" : eveSuffix), .habit,
                    "\(PersonalHabits.weekdayPlural(habit.weekday)) \(SpokenTitle(habit.title).usual) a las \(at) y \(word) no está en tu agenda. ¿Lo agendo?",
                    proposal: .addHabit(title: habit.title, start: start, end: end, section: habit.section,
                                        isReminder: habit.isReminder, reminderOffsets: habit.reminderOffsets),
                    action: word == "hoy" ? "Agendar a las \(at)" : "Agendar mañana a las \(at)"
                ))
                proposedHabits += 1
            }
        }

        // Lo que vence hoy en otra app y no está aquí. Se propone una vez: el identificador es el de esa cosa.
        for item in connected where item.isTask {
            guard let due = item.date, calendar.isDate(due, inSameDayAs: now), !item.hasTime || due > now,
                  !isInFocus(item.title, tasks: tasks, events: events) else { continue }
            let place = item.source == .reminders ? "En tus Recordatorios" : "En \(item.source.name)"
            result.append(make(
                connectedPrefix + item.id, .connected,
                "\(place) tienes «\(item.title)» para hoy\(item.hasTime ? " a las \(clock(due, calendar))" : "") y no está en Focus. ¿Lo sumo a tus tareas?",
                proposal: .addConnected(title: item.title, day: today, time: item.hasTime ? due : nil), action: "Sumar a mis tareas"
            ))
        }

        // Un candidato por pendiente: si se descarta uno, el siguiente puede proponerse más tarde. Cada uno con el rato que tendría
        // en el día armado: lo que toma de verdad, a una hora en que se puede y sin que dos pidan la misma.
        let waiting = lighter == nil ? [] : Set(LighterDay.canWait(tasks, on: now, calendar: calendar).map(\.id))
        for slot in scheduleSlots(dueToday: about.keepsFree(today, calendar: calendar) ? [] : unplanned.filter { !waiting.contains($0.id) },
                                  events: events, about: about, now: now, closing: closing, calendar: calendar) {
            let from = clock(slot.start, calendar), to = clock(slot.end, calendar)
            let deadline = slot.task.dueTime.flatMap { time -> String? in
                guard let due = moment(of: time, on: today, calendar), due > now else { return nil }
                return " Vence hoy a las \(clock(due, calendar))."
            } ?? " Vence hoy."
            result.append(make(
                "schedule-\(slot.task.id.uuidString)-\(day)", .scheduleTask,
                "Tienes libre de \(from) a \(to). ¿Agendo «\(slot.task.title)» en ese espacio?\(deadline)",
                proposal: .scheduleTask(taskID: slot.task.id, start: slot.start, end: slot.end),
                action: "Agendar a las \(from)"
            ))
        }

        // Si mañana lo quiere dejar libre, no se le llena con lo de hoy; y al revés con lo atrasado.
        let undone = dueToday.filter { $0.lastDay(calendar: calendar) == nil }
        if hour >= eveningHour, !undone.isEmpty, !about.keepsFree(tomorrow, calendar: calendar) {
            let ordered = undone.sorted { $0.id.uuidString < $1.id.uuidString }
            let lead = ordered.count == 1 ? "Quedó 1 tarea de hoy" : "Quedaron \(ordered.count) tareas de hoy"
            let ask = ordered.count == 1 ? "¿La paso a mañana?" : "¿Las paso a mañana?"
            result.append(make(
                "wrap-\(day)", .eveningWrap, "\(lead): \(titles(ordered)). \(ask)",
                proposal: .moveTasks(taskIDs: ordered.map(\.id), to: tomorrow), action: "Pasar a mañana"
            ))
        }

        if hour < eveningHour, !overdue.isEmpty, !about.keepsFree(today, calendar: calendar) {
            let lead = overdue.count == 1 ? "Tienes 1 tarea atrasada" : "Tienes \(overdue.count) tareas atrasadas"
            let ask = overdue.count == 1 ? "¿La paso a hoy?" : "¿Las paso a hoy?"
            result.append(make(
                "overdue-\(day)", .moveOverdue, "\(lead): \(titles(overdue)). \(ask)",
                proposal: .moveTasks(taskIDs: overdue.map(\.id), to: today), action: "Pasar a hoy"
            ))
        }

        if let goal {
            let at = clock(goal.slot.start, calendar), isToday = calendar.isDate(goal.slot.start, inSameDayAs: now)
            result.append(make(
                Goals.proposalID(goal, now: now, calendar: calendar), .goal, Goals.message(goal, now: now, calendar: calendar),
                proposal: .addHabit(title: goal.progress.goal.block, start: goal.slot.start, end: goal.slot.end,
                                    section: goal.progress.goal.section, isReminder: false, reminderOffsets: []),
                action: isToday ? "Agendar a las \(at)" : "Agendar mañana a las \(at)"
            ))
        }

        if canRemind {
            result += ahead.compactMap { event -> HilanteInitiative? in
                let minutes = AlertTheme(title: event.title, section: event.section).lead(usual: lead)
                // Lo mismo a la misma hora se pregunta una vez, no todos los días.
                let subject = "remind-\(DailySeries.key(event, calendar: calendar))"
                // Con margen: proponer un aviso que sonaría en minutos no ayuda.
                guard helpsToAlert(event, minutes: minutes, standard: standardAlerts), event.startTime.timeIntervalSince(now) >= TimeInterval((minutes + 15) * 60),
                      !saidLately.contains(subject), !declinedReminders.contains(PersonalHabits.normalized(event.title)) else { return nil }
                let what = whatAndWhen(event, calendar)
                guard repeating.contains(event.id) else {
                    return make("\(subject)-\(day)", .eventReminder, "\(what). ¿Te aviso \(span(minutes)) antes?",
                                proposal: .remind(eventID: event.id, minutes: minutes), action: "Avisarme \(shortSpan(minutes)) antes")
                }
                return make("\(subject)-\(day)", .eventReminder, "\(what) y se repite. ¿Te aviso siempre \(span(minutes)) antes?",
                            proposal: .remindAlways(eventID: event.id, minutes: minutes), action: "Avisarme siempre")
            }.prefix(3)
        }

        if let clash = clash(in: events, now: now, repeating: repeating, calendar: calendar), !saidLately.contains(clash.subject) {
            let hour = clock(clash.second.startTime, calendar)
            result.append(make(clash.id(on: today, calendar), .tightAgenda, clash.isCrossed
                ? "«\(clash.first.title)» y «\(clash.second.title)» se cruzan a las \(hour). Puedes ajustar uno en Agenda."
                : "«\(clash.first.title)» termina a las \(clock(clash.first.endTime ?? clash.second.startTime, calendar)) y «\(clash.second.title)» empieza a las \(hour). Si necesitas margen, puedes mover uno en Agenda."))
        }
        return result
    }

    /// Dos cosas seguidas de hoy que se cruzan o quedan sin margen.
    struct Clash {
        let subject: String
        let first: FocusEvent, second: FocusEvent
        var isCrossed: Bool { first.endTime.map { second.startTime < $0 } ?? false }

        func id(on day: Date, _ calendar: Calendar) -> String { "\(subject)-\(dayKey(day, calendar))" }
    }

    /// Las primeras que todavía no parten.
    static func clash(in events: [FocusEvent], now: Date, repeating: Set<UUID> = [], onlyCrossed: Bool = false, calendar: Calendar = .current) -> Clash? {
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
        let blocks = activeAgenda(events, from: today, to: tomorrow).filter {
            guard $0.isReminder != true, !$0.displayAsPointInTime, let end = $0.endTime else { return false }
            // Dentro de una jornada entera, como el trabajo, caben otras cosas.
            return end > $0.startTime && end.timeIntervalSince($0.startTime) < 5 * 3600
        }
        for (first, second) in zip(blocks, blocks.dropFirst()) {
            guard let end = first.endTime, first.startTime > now, calendar.isDate(first.startTime, inSameDayAs: now),
                  second.startTime.timeIntervalSince(end) <= 10 * 60 else { continue }
            // Si las dos vuelven a venir igual, no se dice todos los días.
            let pair = [first, second], comesBack = pair.allSatisfy { repeating.contains($0.id) }
            let clash = Clash(subject: "tight-" + pair.map { comesBack ? DailySeries.key($0, calendar: calendar) : $0.id.uuidString }.joined(separator: "-"), first: first, second: second)
            if clash.isCrossed || !onlyCrossed { return clash }
        }
        return nil
    }

    private static func whatAndWhen(_ event: FocusEvent, _ calendar: Calendar) -> String { "«\(event.title)» es hoy a las \(clock(event.startTime, calendar))" }

    /// Un aviso antes de los de siempre le sirve: nadie eligió los suyos, no avisa ya con ese tiempo y hay que llegar o prepararse.
    private static func helpsToAlert(_ event: FocusEvent, minutes: Int, standard: [Int]) -> Bool {
        event.effectiveSource == .local && event.reminderOffsets == nil && event.alarm != true && !standard.contains { $0 >= minutes }
            && !AlertTheme(title: event.title, section: event.section).isOnTheSpot
    }

    /// Una propuesta pendiente deja de mostrarse cuando lo que la motivó cambió.
    static func isStillValid(
        _ initiative: HilanteInitiative, tasks: [FocusTask], events: [FocusEvent], now: Date, calendar: Calendar = .current,
        endingSeries: [DailySeries] = [], standardAlerts: [Int] = EventAlertStyle.beforeAndStart.offsets
    ) -> Bool {
        guard initiative.status == .pending, let proposal = initiative.proposal,
              calendar.isDate(initiative.createdAt, inSameDayAs: now) else { return false }
        switch proposal {
        case .scheduleTask(let taskID, let start, let end):
            guard start > now, let task = tasks.first(where: { $0.id == taskID }), !task.done else { return false }
            let today = calendar.startOfDay(for: now)
            let agenda = activeAgenda(events, from: today, to: calendar.date(byAdding: .day, value: 1, to: today) ?? end)
            guard task.linkedEventId.map(Set(agenda.map(\.id)).contains) != true else { return false }
            return !agenda.contains { $0.linkedTaskIds.contains(taskID) || occupies($0, from: start, to: end) }
        case .moveTasks(let taskIDs, let day):
            return tasks.contains { task in
                taskIDs.contains(task.id) && !task.done
                    && task.dueDate.map { !calendar.isDate($0, inSameDayAs: day) } == true
            }
        case .remind(let eventID, let minutes), .remindAlways(let eventID, let minutes):
            guard let event = events.first(where: { $0.id == eventID }),
                  event.status != .done, event.status != .cancelled else { return false }
            // Si cambió de hora o de nombre, la pregunta ya no dice la verdad: se hace otra.
            return initiative.message.hasPrefix(whatAndWhen(event, calendar)) && helpsToAlert(event, minutes: minutes, standard: standardAlerts)
                && event.startTime.timeIntervalSince(now) > TimeInterval(minutes * 60)
        case .addHabit(let title, let start, let end, _, _, _):
            // Un rato libre deja de servir si algo lo ocupó; una costumbre es a esa hora igual.
            if [.goal, .study].contains(initiative.kind), let end, events.contains(where: { occupies($0, from: start, to: end) }) { return false }
            // `events` trae también el día siguiente: la costumbre puede ser de mañana.
            let key = PersonalHabits.normalized(title)
            return start > now && !events.contains {
                calendar.isDate($0.startTime, inSameDayAs: start) && PersonalHabits.normalized($0.title) == key
            }
        case .extendSeries(let lastID):
            return endingSeries.contains { $0.last.id == lastID }
        case .addConnected(let title, _, let time):
            return time.map { $0 > now } ?? true && !isInFocus(title, tasks: tasks, events: events)
        case .arrange(let blocks, _):
            // Aunque ya haya pasado la hora de alguna: al decir que sí, esa busca otra. Deja de valer cuando no queda ninguna por hacer.
            let scheduled = Set(events.filter { $0.status != .cancelled }.flatMap(\.linkedTaskIds))
            return blocks.contains { block in
                guard let id = block.task else { return !events.contains { calendar.isDate($0.startTime, inSameDayAs: block.start) && PersonalHabits.normalized($0.title) == PersonalHabits.normalized(block.title) } }
                return !scheduled.contains(id) && tasks.contains { $0.id == id && !$0.done }
            }
        }
    }

    private static func isInFocus(_ title: String, tasks: [FocusTask], events: [FocusEvent]) -> Bool {
        let key = PersonalHabits.normalized(title)
        return tasks.contains { PersonalHabits.normalized($0.title) == key } || events.contains { PersonalHabits.normalized($0.title) == key }
    }

    private static let weekdays = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]

    /// Series que la persona ya dijo que no quiere seguir: no se insiste al otro día.
    static func declinedSeries(_ initiatives: [HilanteInitiative]) -> Set<UUID> {
        Set(initiatives.compactMap {
            guard $0.status == .dismissed, case .extendSeries(let id) = $0.proposal else { return nil }
            return id
        })
    }

    /// Marca de la propuesta de una costumbre hecha la noche anterior.
    static let eveSuffix = "-eve"

    /// Costumbres de hoy que la persona ya descartó anoche: no se insiste.
    static func declinedTheNightBefore(_ initiatives: [HilanteInitiative]) -> Set<String> {
        Set(initiatives.filter { $0.status == .dismissed && $0.kind == .habit && $0.id.hasSuffix(eveSuffix) }
            .map { String($0.id.dropLast(eveSuffix.count)) })
    }

    /// «30 minutos», «1 hora», «2 horas».
    static func span(_ minutes: Int) -> String {
        if minutes >= 60, minutes % 60 == 0 { return minutes == 60 ? "1 hora" : "\(minutes / 60) horas" }
        return minutes == 1 ? "1 minuto" : "\(minutes) minutos"
    }

    /// «30 min», «1 h»: para el botón.
    static func shortSpan(_ minutes: Int) -> String {
        minutes >= 60 && minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes) min"
    }

    /// La anticipación de la persona sirve para un aviso del mismo día solo
    /// si es razonable; si no, la de siempre.
    static func lead(usual: Int?) -> Int {
        guard let usual, (5...120).contains(usual) else { return reminderLead }
        return usual
    }

    /// Respuesta corta a una propuesta: `true` acepta, `false` la descarta y
    /// `nil` significa que el texto es otra cosa y sigue su camino normal.
    static func decision(in text: String, to proposal: HilanteInitiative.Proposal? = nil) -> Bool? {
        let normalized = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
        if ["si", "si por favor", "si gracias", "dale", "ok", "okay", "vale", "bueno", "claro", "perfecto", "de acuerdo",
            "hazlo", "agendalo", "agendala", "pasalos", "pasalo", "avisame", "si avisame", "adelante", "listo", "ya"]
            .contains(normalized) { return true }
        // «¿Lo dejo así?» «Déjalo así» es un sí. A «¿lo paso a mañana?», es un no.
        if case .arrange = proposal, ["dejalo", "dejalo asi", "dejalo asi no mas", "si dejalo asi", "asi esta bien", "asi", "si asi", "me gusta", "esta bien", "esta bien asi", "quedo bien"].contains(normalized) { return true }
        if ["no", "no gracias", "ahora no", "mejor no", "despues", "mas tarde", "dejalo", "dejalo asi", "descartalo",
            "cancela", "cancelalo"].contains(normalized) { return false }
        return nil
    }

    // MARK: - Detalles

    /// El saludo del día. Se escribe una vez, la primera vez que Focus se abre
    /// con algo que contar: en la mañana el día completo, en la tarde lo que
    /// queda y en la noche lo que viene mañana.
    private static func brief(hour: Int, greeting: String, commitments: [FocusEvent], ahead: [FocusEvent],
                              tomorrow: [FocusEvent], dueToday: Int, overdue: Int, calendar: Calendar) -> String? {
        func named(_ event: FocusEvent) -> String { "«\(event.title)» a las \(clock(event.startTime, calendar))" }
        let tasksText = dueToday == 0 ? nil : count(dueToday, "tarea", "tareas")
        var lines: [String]
        switch hour {
        case 5..<12:
            guard !(commitments.isEmpty && dueToday == 0 && overdue == 0) else { return nil }
            lines = [greeting]
            let eventsText = commitments.isEmpty ? nil : count(commitments.count, "compromiso", "compromisos")
            switch (eventsText, tasksText) {
            case let (agendaCount?, taskCount?): lines.append("Hoy tienes \(agendaCount) y \(taskCount).")
            case let (agendaCount?, nil): lines.append("Hoy tienes \(agendaCount).")
            case let (nil, taskCount?): lines.append("Hoy tienes \(taskCount).")
            default: lines.append("Hoy no tienes compromisos en la agenda.")
            }
            if let next = ahead.first { lines.append("Lo próximo es \(named(next)).") }
        case 12..<eveningHour:
            let remaining = ahead.count + dueToday
            guard remaining > 0 || overdue > 0 else { return nil }
            lines = [greeting]
            if remaining > 0 {
                let parts = [ahead.isEmpty ? nil : count(ahead.count, "compromiso", "compromisos"), tasksText].compactMap { $0 }
                lines.append("Hoy te \(remaining == 1 ? "queda" : "quedan") \(parts.joined(separator: " y ")).")
            }
            if let next = ahead.first { lines.append("Lo próximo es \(named(next)).") }
        case eveningHour...:
            // Los pendientes de hoy ya tienen su propia propuesta de cierre.
            guard !ahead.isEmpty || !tomorrow.isEmpty else { return nil }
            lines = [greeting]
            if let next = ahead.first {
                lines.append(ahead.count == 1 ? "Hoy todavía tienes \(named(next))."
                             : "Hoy todavía tienes \(ahead.count) compromisos. Lo próximo es \(named(next)).")
            }
            if let first = tomorrow.first {
                lines.append(tomorrow.count == 1 ? "Mañana tienes \(named(first))."
                             : "Mañana tienes \(tomorrow.count) compromisos. El primero es \(named(first)).")
            }
            return lines.joined(separator: " ")
        default:
            return nil
        }
        if overdue > 0 { lines.append(overdue == 1 ? "Hay 1 tarea atrasada." : "Hay \(overdue) tareas atrasadas.") }
        return lines.joined(separator: " ")
    }

    private static func scheduleSlots(
        dueToday: [FocusTask], events: [FocusEvent], about: AboutMe, now: Date, closing: Date, calendar: Calendar
    ) -> [(task: FocusTask, start: Date, end: Date)] {
        guard !dueToday.isEmpty else { return [] }
        let today = calendar.startOfDay(for: now), plan = DayPlanner(.today, from: DayPlan.Sources(events: events, tasks: dueToday, about: about), now: now, calendar: calendar).plan()
        let order = dueToday.map { task -> (task: FocusTask, deadline: Date) in
            // Un plazo que ya pasó no impide avanzar el pendiente antes del cierre del día.
            (task, task.dueTime.flatMap { moment(of: $0, on: today, calendar) }.flatMap { $0 > now ? $0 : nil } ?? closing)
        }.sorted {
            if $0.deadline != $1.deadline { return $0.deadline < $1.deadline }
            if $0.task.priority != $1.task.priority { return rank($0.task.priority) < rank($1.task.priority) }
            return $0.task.id.uuidString < $1.task.id.uuidString
        }
        return order.compactMap { item in
            plan.added.first { $0.task?.id == item.task.id && $0.slot.end <= closing }.map { (item.task, $0.slot.start, $0.slot.end) }
        }.prefix(5).map { $0 }
    }

    private static func activeAgenda(_ events: [FocusEvent], from day: Date, to nextDay: Date) -> [FocusEvent] {
        events.filter {
            $0.status != .done && $0.status != .cancelled
                && $0.startTime < nextDay && max($0.startTime, $0.endTime ?? $0.startTime) >= day
        }.sorted {
            if $0.startTime != $1.startTime { return $0.startTime < $1.startTime }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    private static func occupies(_ event: FocusEvent, from start: Date, to end: Date) -> Bool {
        if event.isReminder != true, let until = event.endTime, until > event.startTime {
            return event.startTime < end && until > start
        }
        return event.startTime >= start && event.startTime < end
    }

    private static func moment(of time: Date, on day: Date, _ calendar: Calendar) -> Date? {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        guard let hour = parts.hour, let minute = parts.minute else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    static func clock(_ date: Date, _ calendar: Calendar) -> String {
        String(format: "%02d:%02d", calendar.component(.hour, from: date), calendar.component(.minute, from: date))
    }

    private static func dayKey(_ day: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func count(_ value: Int, _ singular: String, _ plural: String) -> String {
        value == 1 ? "1 \(singular)" : "\(value) \(plural)"
    }

    private static func titles(_ tasks: [FocusTask]) -> String {
        let named = tasks.prefix(2).map { "«\($0.title)»" }
        let rest = tasks.count - named.count
        if rest > 0 { return named.joined(separator: ", ") + " y \(rest) más" }
        return named.joined(separator: " y ")
    }

    private static func rank(_ priority: TaskPriority) -> Int {
        switch priority {
        case .alta: return 0
        case .media: return 1
        case .baja: return 2
        }
    }
}
