import Foundation

/// Lo que se repite: empezarlo, tener puestos los días que vienen, detenerlo y cambiarlo.
extension FocusDataStore {
    /// Hasta dónde se pone por adelantado cuando la persona mira meses que vienen en la Agenda.
    static let seriesHorizon = 366

    /// Cómo se repite esta actividad, si se repite.
    func repeatRule(of event: FocusEvent) -> RepeatRule? {
        event.seriesID.flatMap { id in repeatRules?.first { $0.id == id } }
    }

    // MARK: Empezar

    enum SeriesStart {
        /// Empezó, o ahora sigue más allá. Con las fechas que puso y lo que hace falta para deshacerlo.
        case started(RepeatRule, added: [FocusEvent], change: SeriesChange)
        /// Ya se repetía así.
        case already(RepeatRule)
        case failed
    }

    /// Empieza a repetirse. Si ya se repetía a esa hora, sigue la misma: hasta cuándo o qué días se le suman.
    func startSeries(_ every: RepeatRule.Every, like model: FocusEvent, until: Date? = nil, now: Date = Date()) -> SeriesStart {
        let calendar = Calendar.current
        // Lo que ya venía repitiéndose tiene su regla antes de empezar otra.
        if repeatRules == nil { fillSeries(now: now) }
        guard let day = every.first(from: model.startTime, calendar: calendar), let start = RepeatRule.moment(model.startTime, on: day, calendar: calendar) else { return .failed }
        var model = model
        model.endTime = model.endTime.map { start.addingTimeInterval($0.timeIntervalSince(model.startTime)) }
        model.startTime = start
        model.status = .scheduled
        model.linkedTaskIds = []
        var rule = RepeatRule(id: UUID(), every: every, model: model, until: until, filled: calendar.date(byAdding: .day, value: -1, to: day) ?? day)
        var rules = repeatRules ?? []
        if let index = rules.firstIndex(where: { $0.key == rule.key && !$0.isOver(now: now, calendar: calendar) }), let joined = rules[index].every.joined(with: every) {
            let known = rules[index]
            // El que no termina gana: «sigue todos los días» no lo acorta.
            let last = known.until == nil || until == nil ? nil : max(known.until!, until!)
            guard joined != known.every || last != known.until else { return .already(known) }
            rule = known
            rule.every = joined
            rule.until = last
            // Con días nuevos se mira otra vez desde hoy; lo que ya está no va dos veces.
            if joined != known.every { rule.filled = min(known.filled, calendar.date(byAdding: .day, value: -1, to: max(day, calendar.startOfDay(for: now))) ?? known.filled) }
            rules.remove(at: index)
        }
        let (filled, added, linked) = fill(rule, through: reach(of: rule, now: now, calendar: calendar), in: events, now: now, calendar: calendar)
        guard !added.isEmpty || !linked.isEmpty || rules.count < (repeatRules ?? []).count, let change = changeSeries(rules + [filled], adding: added, replacing: linked) else { return .failed }
        return .started(filled, added: added, change: change)
    }

    /// Unas fechas sueltas que se acaban pasan a repetirse sin término: lo que venía de otro iPhone.
    func continueSeries(_ series: DailySeries, now: Date = Date()) -> SeriesChange? {
        let calendar = Calendar.current, key = DailySeries.key(series.last, calendar: calendar)
        guard let (rule, own) = LooseSeries.rules(in: events, except: [], now: now, calendar: calendar).first(where: { $0.rule.key == key }) else { return nil }
        let linked = events.filter { own.contains($0.id) }.map { event -> FocusEvent in
            var event = event
            event.seriesID = rule.id
            return event
        }
        let agenda = events.map { event in linked.first { $0.id == event.id } ?? event }
        let (filled, added, more) = fill(rule, through: reach(of: rule, now: now, calendar: calendar), in: agenda, now: now, calendar: calendar)
        return changeSeries((repeatRules ?? []) + [filled], adding: added, replacing: linked + more.filter { event in !linked.contains { $0.id == event.id } })
    }

    // MARK: Desde la hoja de una actividad

    enum EventSave: Equatable {
        /// Solo esta.
        case alone
        /// Esta y las que siguen, cada tanto y hasta ese día. Sin nada, esta queda y es la última.
        case series(RepeatRule.Every?, until: Date?)
    }

    func save(_ event: FocusEvent, isNew: Bool, _ how: EventSave) -> Bool {
        guard case .series(let every, let until) = how else { return isNew ? addEvent(event) : updateEvent(event) }
        guard let every else { return endSeries(with: event) }
        if repeatRule(of: event) != nil { return updateSeriesWithUndo(event, every: every, until: .some(until)) }
        var change: SeriesChange?
        if isNew {
            switch startSeries(every, like: event, until: until) {
            case .started(_, _, let done): change = done
            case .already: return true
            case .failed: return false
            }
        } else { change = repeatEvent(event, every, until: until) }
        guard let change else { return false }
        let key = DailySeries.key(event)
        keepUndo("«\(event.title)» queda \((repeatRules ?? []).last { $0.key == key }?.fullLabel ?? every.label)", series: change)
        HapticManager.shared.tick()
        return true
    }

    /// Esta queda, y no se repite más.
    private func endSeries(with event: FocusEvent, now: Date = Date()) -> Bool {
        let calendar = Calendar.current
        guard let rule = repeatRule(of: event), let old = events.first(where: { $0.id == event.id }) else { return updateEvent(event) }
        let day = calendar.startOfDay(for: min(old.startTime, event.startTime))
        var ended = rule, last = event
        ended.until = calendar.date(byAdding: .day, value: -1, to: day)
        last.seriesID = nil
        let rules = (repeatRules ?? []).compactMap { $0.id != rule.id ? $0 : ended.isOver(now: now, calendar: calendar) ? nil : ended }
        let gone = events.filter { $0.id != event.id && $0.seriesID == rule.id && $0.startTime >= day && $0.status != .done }
        guard let change = changeSeries(rules, replacing: [last], removing: Set(gone.map(\.id))) else { return false }
        keepUndo("«\(event.title)» ya no se repite", series: change)
        HapticManager.shared.tick()
        return true
    }

    // MARK: Tenerlo al día

    /// Pone los días que faltan. Corre al abrir Focus: nada de lo que se repite se acaba solo.
    func fillSeries(through day: Date? = nil, now: Date = Date()) {
        // Con la agenda vacía todavía no se sabe qué se repetía: puede estar llegando de la cuenta.
        guard repeatRules != nil || !events.isEmpty else { return }
        let calendar = Calendar.current, today = calendar.startOfDay(for: now)
        var rules: [RepeatRule], linked: [UUID: FocusEvent] = [:]
        if let known = repeatRules { rules = known } else {
            // La primera vez: lo que ya se repetía sigue, en vez de acabarse a las dos semanas.
            rules = []
            for (rule, own) in LooseSeries.rules(in: events, except: unwantedSeries, now: now, calendar: calendar) where !saidItEnds(rule) {
                rules.append(rule)
                for event in events where own.contains(event.id) {
                    var event = event
                    event.seriesID = rule.id
                    linked[event.id] = event
                }
            }
        }
        var agenda = linked.isEmpty ? events : events.map { linked[$0.id] ?? $0 }, added: [FocusEvent] = []
        let far = day.map { min(calendar.startOfDay(for: $0), calendar.date(byAdding: .day, value: Self.seriesHorizon, to: today) ?? $0) }
        rules = rules.compactMap { rule in
            if rule.isOver(now: now, calendar: calendar) { return nil }
            if wasStoppedElsewhere(rule, in: agenda, today: today, calendar: calendar) { return nil }
            let usual = reach(of: rule, now: now, calendar: calendar), goal = max(usual, far ?? usual)
            // De a varios días, para no escribir en la nube cada mañana.
            guard rule.filled < (calendar.date(byAdding: .day, value: -min(14, rule.reach / 5), to: usual) ?? usual) || rule.filled < goal && far != nil else { return rule }
            let (filled, new, changed) = fill(rule, through: goal, in: agenda, now: now, calendar: calendar)
            for event in changed { linked[event.id] = event }
            added += new
            if !changed.isEmpty { agenda = agenda.map { linked[$0.id] ?? $0 } }
            agenda += new
            return filled
        }
        guard rules != repeatRules || !added.isEmpty || !linked.isEmpty else { return }
        changeSeries(rules, adding: added, replacing: Array(linked.values))
    }

    /// «Por 10 días», «hasta el viernes»: al pedirlo ya dijo cuándo termina.
    private func saidItEnds(_ rule: RepeatRule) -> Bool {
        let words = PersonalHabits.normalized(rule.model.title).split(separator: " ").filter { $0.count > 3 }
        return novaMessages.contains { message in
            guard message.role == .user, RepeatRule.lastDay(in: message.content, from: message.timestamp) != nil else { return false }
            let said = PersonalHabits.normalized(message.content)
            return words.contains { said.contains($0) }
        }
    }

    private func reach(of rule: RepeatRule, now: Date, calendar: Calendar) -> Date {
        let from = max(calendar.startOfDay(for: now), calendar.startOfDay(for: rule.model.startTime))
        return calendar.date(byAdding: .day, value: rule.reach, to: from) ?? from
    }

    /// Los días que faltan hasta ese, sin los que ya pasaron. Lo mismo a la misma hora no va dos veces: pasa a ser de la serie.
    private func fill(_ rule: RepeatRule, through goal: Date, in agenda: [FocusEvent], now: Date, calendar: Calendar) -> (RepeatRule, added: [FocusEvent], linked: [FocusEvent]) {
        var rule = rule, added: [FocusEvent] = [], linked: [FocusEvent] = []
        guard goal > rule.filled, let next = calendar.date(byAdding: .day, value: 1, to: rule.filled) else { return (rule, [], []) }
        let from = max(next, calendar.startOfDay(for: now)), key = rule.key
        let known = Set(agenda.map(\.id)), alike = agenda.filter { $0.effectiveSource == .local && $0.status != .cancelled && $0.startTime >= from && DailySeries.key($0, calendar: calendar) == key }
        for day in rule.days(from: from, through: goal, calendar: calendar) {
            guard let event = rule.occurrence(on: day, calendar: calendar) else { continue }
            if var same = alike.first(where: { calendar.isDate($0.startTime, inSameDayAs: day) }) {
                if same.seriesID != rule.id { same.seriesID = rule.id; linked.append(same) }
            } else if !known.contains(event.id) { added.append(event) }
        }
        rule.filled = calendar.startOfDay(for: goal)
        return (rule, added, linked)
    }

    /// Se borró entero desde otro iPhone o desde la web: aquí tampoco sigue.
    private func wasStoppedElsewhere(_ rule: RepeatRule, in agenda: [FocusEvent], today: Date, calendar: Calendar) -> Bool {
        rule.days(from: today, through: rule.filled, calendar: calendar).count > 2 && !agenda.contains { $0.seriesID == rule.id && $0.startTime >= today }
    }

    // MARK: Detener

    /// Las que se van al detenerla desde ese día: lo que ya se hizo o ya pasó se queda.
    func following(_ event: FocusEvent, calendar: Calendar = .current) -> [FocusEvent] {
        guard let id = event.seriesID else { return [event] }
        let day = calendar.startOfDay(for: event.startTime)
        return events.filter { $0.id == event.id || $0.seriesID == id && $0.startTime >= day && $0.status != .done }
    }

    /// «Este y los que siguen»: no se repite más desde ese día. Con `days` (1 = domingo), solo esos días de la semana.
    func stopSeries(from event: FocusEvent, on days: [Int]? = nil, now: Date = Date()) -> SeriesChange? {
        let calendar = Calendar.current
        guard let rule = repeatRule(of: event), let before = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: event.startTime)) else { return nil }
        if let days = days.map(Set.init), let rest = rule.every.without(days) {
            var kept = rule
            kept.every = rest
            let gone = following(event, calendar: calendar).filter { days.contains(calendar.component(.weekday, from: $0.startTime)) }
            return gone.isEmpty && kept == rule ? nil : changeSeries((repeatRules ?? []).map { $0.id == rule.id ? kept : $0 }, removing: Set(gone.map(\.id)))
        }
        var ended = rule
        ended.until = before
        let rules = (repeatRules ?? []).compactMap { $0.id != rule.id ? $0 : ended.isOver(now: now, calendar: calendar) ? nil : ended }
        return changeSeries(rules, removing: Set(following(event, calendar: calendar).map(\.id)))
    }

    @discardableResult
    func stopSeriesWithUndo(from event: FocusEvent) -> Bool {
        guard let change = stopSeries(from: event) else { return false }
        keepUndo("«\(event.title)» ya no se repite", series: change)
        return true
    }

    // MARK: Cambiar

    /// Lo mismo, en esta y en las que siguen. Un día que se borró no vuelve, y uno que se cambió a mano queda como está.
    /// Con `days` (1 = domingo), solo esos días de la semana: «los martes a las 8», de algo de lunes a viernes.
    func updateSeries(_ event: FocusEvent, every: RepeatRule.Every? = nil, until: Date?? = nil, on days: [Int]? = nil, now: Date = Date()) -> SeriesChange? {
        let calendar = Calendar.current
        guard let rule = repeatRule(of: event), let old = events.first(where: { $0.id == event.id }) else { return nil }
        let from = calendar.startOfDay(for: min(old.startTime, event.startTime))
        // Esos días parten una serie suya; los demás siguen igual.
        let apart = days.map(Set.init).flatMap { days in rule.every.without(days).flatMap { rest in rule.every.only(days).map { (days: days, rest: rest, own: $0) } } }
        var next = rule
        next.every = every ?? (apart?.own ?? rule.every).moved(from: old.startTime, to: event.startTime, calendar: calendar)
        if let until { next.until = until }
        guard let day = next.every.first(from: event.startTime, calendar: calendar), let start = RepeatRule.moment(event.startTime, on: day, calendar: calendar) else { return nil }
        var model = event
        model.startTime = start
        model.endTime = event.endTime.map { start.addingTimeInterval($0.timeIntervalSince(event.startTime)) }
        model.status = .scheduled
        model.linkedTaskIds = []
        model.seriesID = nil
        // Solo cambia hasta cuándo: es la misma desde su primer día.
        let isSame = next.every == rule.every && rule.occurrence(on: event.startTime, calendar: calendar).map { event.taking($0) == event } == true
        // Si antes quedan fechas por venir, esas siguen como estaban y desde aquí parte otra.
        let earlier = !isSame && events.contains { $0.seriesID == rule.id && $0.startTime >= calendar.startOfDay(for: now) && $0.startTime < from && $0.status == .scheduled }
        var rules = (repeatRules ?? []).filter { $0.id != rule.id }
        if apart != nil || earlier {
            var first = rule
            if let apart { first.every = apart.rest } else { first.until = calendar.date(byAdding: .day, value: -1, to: from) }
            rules.append(first)
            next = RepeatRule(id: UUID(), every: next.every, model: model, until: next.until, filled: rule.filled)
        } else if !isSame { next.model = model }

        let ahead = events.filter { $0.seriesID == rule.id && $0.startTime >= from && apart?.days.contains(calendar.component(.weekday, from: $0.startTime)) != false }
        // Lo hecho y lo que se cambió a mano no se toca. La que se está editando, sí.
        func isKept(_ other: FocusEvent) -> Bool {
            guard other.id != event.id else { return false }
            return other.status == .done || rule.occurrence(on: other.startTime, calendar: calendar).map { !other.reads(like: $0) } ?? true
        }
        let kept = ahead.filter(isKept), open = ahead.filter { !isKept($0) }
        let byID = Dictionary(open.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let byDay = Dictionary(open.map { (calendar.startOfDay(for: $0.startTime), $0) }, uniquingKeysWith: { first, _ in first })
        let taken = Set(kept.map { calendar.startOfDay(for: $0.startTime) })
        let goal = max(rule.filled, reach(of: next, now: now, calendar: calendar))
        var replacing: [FocusEvent] = [], adding: [FocusEvent] = [], used = Set<UUID>()
        for day in next.days(from: from, through: goal, calendar: calendar) where !taken.contains(day) {
            guard let wanted = next.occurrence(on: day, calendar: calendar) else { continue }
            // La editada se queda con su lugar aunque haya cambiado de día.
            let same = calendar.isDate(day, inSameDayAs: event.startTime) ? byID[event.id] : byDay[day].flatMap { $0.id == event.id ? nil : $0 }
            if let same {
                used.insert(same.id)
                var changed = same.taking(wanted)
                if same.id == event.id { changed.status = event.status }
                replacing.append(changed)
            } else if day >= calendar.startOfDay(for: now), !(day <= rule.filled && rule.falls(on: day, calendar: calendar)) { adding.append(wanted) }
        }
        next.filled = goal
        let removing = Set(open.map(\.id)).subtracting(used)
        return changeSeries(rules + [next], adding: adding, replacing: replacing, removing: removing)
    }

    @discardableResult
    func updateSeriesWithUndo(_ event: FocusEvent, every: RepeatRule.Every? = nil, until: Date?? = nil) -> Bool {
        guard let change = updateSeries(event, every: every, until: until) else { return false }
        keepUndo("Cambiaste «\(event.title)» de aquí en adelante", series: change)
        HapticManager.shared.tick()
        return true
    }

    // MARK: El mismo aviso siempre

    /// Las que vienen iguales después de esta: de la misma serie o, si está puesta varias veces, con el mismo nombre y a la misma hora.
    private func sameLater(as event: FocusEvent, calendar: Calendar) -> [FocusEvent] {
        let time = calendar.dateComponents([.hour, .minute], from: event.startTime)
        return events.filter {
            $0.startTime > event.startTime && $0.status == .scheduled && $0.seriesID == event.seriesID && $0.title == event.title && $0.effectiveSource == .local
                && calendar.dateComponents([.hour, .minute], from: $0.startTime) == time
        }
    }

    /// Vuelve a venir igual. Lo que se cambió a mano por un día es solo de ese día.
    func comesBack(_ event: FocusEvent, calendar: Calendar = .current) -> Bool {
        if let rule = repeatRule(of: event), rule.occurrence(on: event.startTime, calendar: calendar).map({ event.reads(like: $0) }) != true { return false }
        return !sameLater(as: event, calendar: calendar).isEmpty
    }

    /// Avisa así en esta y en todas las que vienen iguales. Un día al que la persona le eligió otros avisos queda como está.
    func alertAlways(_ id: UUID, offsets: [Int], now: Date = Date(), calendar: Calendar = .current) -> SeriesChange? {
        if repeatRules == nil { fillSeries(now: now) }
        guard let event = events.first(where: { $0.id == id }) else { return nil }
        func warned(_ event: FocusEvent) -> FocusEvent {
            var event = event
            event.reminderOffsets = offsets
            event.reminderNotes = nil
            return event
        }
        if repeatRule(of: event) != nil { return updateSeries(warned(event), now: now) }
        let later = sameLater(as: event, calendar: calendar).filter { $0.reminderOffsets == nil && $0.alarm != true }
        return changeSeries(repeatRules ?? [], replacing: ([event] + later).map(warned))
    }

    /// Algo que estaba una sola vez empieza a repetirse desde ese día.
    @discardableResult
    func repeatEvent(_ event: FocusEvent, _ every: RepeatRule.Every, until: Date? = nil, now: Date = Date()) -> SeriesChange? {
        guard let saved = events.first(where: { $0.id == event.id }) else { return nil }
        let edited = SeriesChange(rules: repeatRules ?? [], before: [saved])
        guard saved == event || updateEvent(event) else { return nil }
        switch startSeries(every, like: event, until: until, now: now) {
        case .started(_, _, let change): return edited.followed(by: change)
        case .already: return edited
        case .failed: return nil
        }
    }
}

extension RepeatRule {
    /// No le queda ningún día: ya pasó el último, se detuvo antes de empezar o, de aquí a ese día, no cae otra.
    func isOver(now: Date, calendar: Calendar = .current) -> Bool {
        until.map { days(from: now, through: $0, calendar: calendar).isEmpty } ?? false
    }

    /// Todavía viene otra. La de hoy, si ya pasó, no cuenta.
    func comesAgain(after now: Date, calendar: Calendar = .current) -> Bool {
        guard let until else { return true }
        return days(from: now, through: until, calendar: calendar).contains { Self.moment(model.startTime, on: $0, calendar: calendar).map { $0 > now } ?? false }
    }
}

extension RepeatRule.Every {
    /// Correr una fecha a otro día corre el día de la semana: los martes pasan a ser los miércoles.
    func moved(from old: Date, to new: Date, calendar: Calendar = .current) -> Self {
        guard !calendar.isDate(old, inSameDayAs: new) else { return self }
        switch self {
        case .days: return self
        case .weekdays(let list, let weeks):
            let was = calendar.component(.weekday, from: old), now = calendar.component(.weekday, from: new)
            return .weekdays(Set(list.map { $0 == was ? now : $0 }).sorted(), weeks: weeks)
        case .month(_, let months): return .month(day: calendar.component(.day, from: new), every: months)
        case .monthWeekday(_, let nth): return .monthWeekday(calendar.component(.weekday, from: new), nth: nth < 0 ? nth : min(4, (calendar.component(.day, from: new) - 1) / 7 + 1))
        }
    }
}

extension FocusEvent {
    /// El mismo lugar en la agenda, con lo que ahora dice la serie.
    func taking(_ wanted: FocusEvent) -> FocusEvent {
        var event = self
        event.title = wanted.title
        event.notes = wanted.notes
        event.startTime = wanted.startTime
        event.endTime = wanted.endTime
        event.section = wanted.section
        event.location = wanted.location
        event.url = wanted.url
        event.isReminder = wanted.isReminder
        event.inferredDuration = wanted.inferredDuration
        event.reminderOffsets = wanted.reminderOffsets
        event.reminderNotes = wanted.reminderNotes
        event.subtitle = wanted.subtitle
        event.alarm = wanted.alarm
        event.seriesID = wanted.seriesID
        return event
    }

    /// Los identificadores con que la puede nombrar un aviso: el suyo y, si se repite, el de ese día de la serie.
    var alertIDs: [UUID] { [id] + (seriesID.map { [SeriesDay.id(of: $0, on: startTime)] } ?? []) }
}

extension Array where Element == FocusEvent {
    /// La actividad que nombra un aviso.
    func named(_ id: UUID) -> FocusEvent? { first { $0.id == id } ?? first { $0.seriesID != nil && $0.alertIDs.contains(id) } }
}
