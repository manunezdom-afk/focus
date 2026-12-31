import Foundation

/// Arma un `DayPlan`. Primero va lo que ya tiene su hora; después lo que es para ese día, lo atrasado, las pruebas y, si queda
/// lugar, lo demás. Cada una toma el rato que menos incomoda (`cost`) y lo reserva: dos cosas nunca piden la misma hora.
struct DayPlanner {
    let scope: DayPlan.Scope
    let sources: DayPlan.Sources
    let choices: [String: DayPlan.Choice]
    /// Dónde estaba cada una en el plan que la persona está mirando.
    let keeping: [String: Date]
    let now: Date
    let calendar: Calendar

    private let today: Date
    /// Los días que se arman, contados desde hoy.
    private let range: Range<Int>
    private let isEvening: Bool
    /// Las tareas breves con hora ya tienen la suya: se ven en el día, y ahí no va otra cosa.
    private let timed: [FocusEvent]
    /// Cuánto le tomó cada cosa en los últimos meses, por su nombre. Se cuenta una vez: con la agenda llena, hacerlo por cada tarea se notaba.
    private let took: [String: [Int]]

    static let evening = 19
    static func isEvening(_ now: Date, _ calendar: Calendar) -> Bool { calendar.component(.hour, from: now) >= evening }

    init(_ scope: DayPlan.Scope, from sources: DayPlan.Sources, choices: [String: DayPlan.Choice] = [:], keeping: [String: Date] = [:],
         now: Date, calendar: Calendar = .current) {
        (self.scope, self.sources, self.choices, self.keeping, self.now, self.calendar) = (scope, sources, choices, keeping, now, calendar)
        today = calendar.startOfDay(for: now)
        isEvening = Self.isEvening(now, calendar)
        switch scope {
        case .today: range = 0..<1
        case .tomorrow: range = 1..<2
        case .week: range = isEvening ? 1..<8 : 0..<7
        }
        let since = now.addingTimeInterval(-120 * 86_400)
        took = Dictionary(grouping: sources.events.filter { $0.startTime > since && $0.startTime < now && $0.status != .cancelled && $0.isReminder != true && $0.knownEnd != nil }) { PersonalHabits.normalized($0.title) }
            .mapValues { events in
                events.compactMap { event in event.knownEnd.map { Int($0.timeIntervalSince(event.startTime) / 60) } }.filter { (10...240).contains($0) }.sorted()
            }
        let taken = Set(sources.events.filter { $0.status != .cancelled }.flatMap(\.linkedTaskIds)), last = calendar.date(byAdding: .day, value: range.upperBound, to: today) ?? today
        timed = sources.tasks.compactMap { task in
            guard !task.done, task.parentTaskId == nil, !taken.contains(task.id), task.lastDay(calendar: calendar) == nil, let due = task.dueDate, let time = task.dueTime,
                  due >= calendar.startOfDay(for: now), due < last else { return nil }
            let parts = calendar.dateComponents([.hour, .minute], from: time), theme = AlertTheme(task: task.title), fit = theme.fit(for: task.title)
            guard let at = calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: due), at > now else { return nil }
            let minutes = Self.said(in: task.title) ?? fit?.minutes ?? 60
            // Lo más largo, o lo que hay que entregar, con hora tiene un plazo: se hace antes.
            guard fit == nil || minutes <= Self.brief && ![.handIn, .send].contains(theme) else { return nil }
            return FocusEvent(id: task.id, title: task.title, startTime: at, endTime: at.addingTimeInterval(TimeInterval(minutes * 60)), section: .foco)
        }
    }

    /// Hasta aquí, una tarea con hora se hace a esa hora; si toma más, o es una entrega, la hora es su plazo.
    private static let brief = 30

    private var isWeek: Bool { range.count > 1 }
    private func day(_ index: Int) -> Date { calendar.date(byAdding: .day, value: index, to: today) ?? today }
    private func index(_ date: Date) -> Int { calendar.days(from: today, to: date) }
    private func name(_ index: Int) -> String { FocusStarterPlanner.dayName(day(index), now: now, calendar: calendar) }
    private func moment(_ time: Date, on index: Int) -> Date? {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: day(index))
    }

    // MARK: - Armarlo

    /// Algo que busca su rato.
    private struct Want {
        let id: String
        let source: DayPlan.Item.Source
        let title: String
        let section: EventSection
        let fit: AlertTheme.Fit
        var minutes: Int
        /// Lo que va primero, primero.
        let rank: Int
        let why: String
        /// En qué días puede ir, contados desde hoy.
        var days: Set<Int>
        /// Es para uno de esos días: va aunque ya haya bastante.
        var isDue = false
        /// Si no cabe, se dice.
        var isOwed = false
        /// Depende de otra persona o de un lugar: Focus no le inventa la hora.
        var needsHour = false
        /// Lo que toma está dicho: no se acorta para que quepa.
        var isExact = false
        /// Tiene su hora: una costumbre, o la que eligió la persona.
        var start: Date?
        var isChosen = false
        /// La persona le cambió algo: se queda donde está y lo demás se corre.
        var isTouched = false
        /// Termina antes de esa hora.
        var deadline: Date?
        var priority = 1, order = 0

        var task: UUID? { if case .task(let task) = source { return task.id } else { return nil } }
        var goal: String? { if case .goal(let id) = source { return id } else { return nil } }
    }

    func plan() -> DayPlan {
        var aside: [DayPlan.Aside] = [], wants: [Want] = []
        let found = found()
        func leave(_ want: Want, _ reason: DayPlan.Aside.Reason) {
            aside.append(DayPlan.Aside(id: want.id, task: want.task, title: want.title, section: want.section, reason: reason, minutes: want.minutes))
        }
        for var want in found {
            let choice = choices[want.id] ?? DayPlan.Choice()
            if choice.fate == .out { leave(want, .removed); continue }
            if choice.fate == .done { leave(want, .done); continue }
            if choice.fate == nil, choice.start == nil {
                want.days.subtract(want.days.filter { sources.settled[FocusMode.day(day($0), calendar)]?.contains(PersonalHabits.normalized(want.title)) == true })
                if want.days.isEmpty { leave(want, .removed); continue }
            }
            if let minutes = choice.minutes { (want.minutes, want.isExact) = (minutes, true) }
            if let start = choice.start, start > now { (want.start, want.isChosen) = (start, true) }
            if want.needsHour, !want.isChosen { leave(want, .needsHour); continue }
            // La pidió: va aunque el día ya tenga bastante, y si no cabe se dice.
            if choice != DayPlan.Choice() { (want.isTouched, want.isDue, want.isOwed) = (true, true, true) }
            wants.append(want)
        }
        let indexes = Set(range).union(wants.compactMap { $0.isChosen ? $0.start.map(index) : nil })
        var grounds = Dictionary(uniqueKeysWithValues: indexes.map { ($0, ground($0)) })
        let outings = Set(grounds.values.filter { $0.walls.contains(where: \.isOut) }.map(\.index))
        for want in wants.sorted(by: { goesFirst($0, $1, outings) }) {
            if let slot = slot(for: want, in: grounds) { grounds[index(slot.start)]?.placed.append(Ground.Placed(want: want, slot: slot)) }
            else if want.isOwed { leave(want, .noRoom) }
        }
        let shown = grounds.values.filter { range.contains($0.index) || !$0.placed.isEmpty }.sorted { $0.index < $1.index }
        return DayPlan(scope: scope, now: now, days: shown.map(finished), aside: aside, names: Set(found.map { PersonalHabits.normalized($0.title) }), isOnVacation: shown.allSatisfy(\.isClosed),
                       isOver: scope == .today && grounds[0]?.starts.isEmpty != false)
    }

    /// Lo que ya tiene su hora va antes: lo demás se acomoda alrededor. Entre iguales eligen primero lo que pide cabeza y lo que queda de paso, que no
    /// da lo mismo cuándo; y después lo más largo, que cuesta más que quepa.
    private func goesFirst(_ one: Want, _ other: Want, _ outings: Set<Int>) -> Bool {
        if one.isChosen != other.isChosen { return one.isChosen }
        if one.isTouched != other.isTouched { return one.isTouched }
        if (one.start != nil) != (other.start != nil) { return one.start != nil }
        if one.rank != other.rank { return one.rank < other.rank }
        let (due, otherDue) = (one.isDue ? one.days.max() ?? 0 : .max, other.isDue ? other.days.max() ?? 0 : .max)
        if due != otherDue { return due < otherDue }
        let (ends, otherEnds) = (one.deadline ?? .distantFuture, other.deadline ?? .distantFuture)
        if ends != otherEnds { return ends < otherEnds }
        if one.priority != other.priority { return one.priority < other.priority }
        func isPicky(_ want: Want) -> Bool { want.fit.needsFocus || want.fit.group == .out && !want.days.isDisjoint(with: outings) }
        if isPicky(one) != isPicky(other) { return isPicky(one) }
        if one.minutes != other.minutes { return one.minutes > other.minutes }
        return one.order < other.order
    }

    private func slot(for want: Want, in grounds: [Int: Ground]) -> DateInterval? {
        let length = TimeInterval(want.minutes * 60)
        if let start = want.start {
            let slot = DateInterval(start: start, duration: length)
            // La que eligió la persona va donde dijo, aunque se cruce con algo. Una costumbre, solo si a esa hora puede.
            guard !want.isChosen else { return slot }
            return grounds[index(start)].flatMap { $0.accepts(want) && $0.isFree(slot, for: want, airy: false) ? slot : nil }
        }
        if let start = keeping[want.id], start > now, let ground = grounds[index(start)], range.contains(ground.index), ground.accepts(want) {
            let slot = DateInterval(start: start, duration: length)
            if slot.end <= min(ground.closing, want.deadline ?? .distantFuture), ground.isFree(slot, for: want, airy: false) { return slot }
        }
        // Lo que es para ese día puede ir más apretado, más corto o a una hora rara antes que quedar fuera; lo demás, no.
        let shorter = want.isOwed && !want.isExact ? DayPlan.lengths.filter { $0 < want.minutes && $0 * 2 >= want.minutes }.reversed() : []
        // A quien rinde más de noche, lo que pide cabeza también le puede ir de noche.
        let own = want.fit.needsFocus ? sources.about.bestPart?.hours : nil
        let hours = min(want.fit.hours.lowerBound, own?.lowerBound ?? .max)...max(want.fit.hours.upperBound, own?.upperBound ?? 0)
        for minutes in [want.minutes] + shorter {
            if let slot = best(for: want, minutes, in: grounds, between: hours, airy: true) { return slot }
            if want.isDue, let slot = best(for: want, minutes, in: grounds, between: hours, airy: false) { return slot }
        }
        guard want.isDue, want.fit.isFlexible else { return nil }
        return best(for: want, want.minutes, in: grounds, between: 0...24 * 60, airy: false)
    }

    private func best(for want: Want, _ minutes: Int, in grounds: [Int: Ground], between hours: ClosedRange<Int>, airy: Bool) -> DateInterval? {
        var winner: (cost: Double, slot: DateInterval)?
        for index in want.days.sorted() {
            guard let ground = grounds[index], ground.accepts(want) else { continue }
            // Tres veces por semana no son tres días seguidos, si se puede elegir.
            let isNext = want.goal.map { goal in [index - 1, index + 1].contains { grounds[$0]?.advances(goal) == true } } ?? false
            for (start, minute) in ground.starts where minute >= hours.lowerBound && minute + minutes <= hours.upperBound {
                let slot = DateInterval(start: start, duration: TimeInterval(minutes * 60))
                guard slot.end <= min(ground.closing, want.deadline ?? .distantFuture), want.isDue || !ground.isLunch(slot) && slot.end <= ground.party ?? .distantFuture,
                      ground.isFree(slot, for: want, airy: airy) else { continue }
                let cost = cost(of: want, minute, minutes, slot, on: ground) + (isNext ? 90 : 0)
                if winner.map({ cost < $0.cost }) ?? true { winner = (cost, slot) }
            }
        }
        return winner?.slot
    }

    /// En minutos de incomodidad: el menor gana y, a igual costo, lo más temprano.
    private func cost(of want: Want, _ minute: Int, _ minutes: Int, _ slot: DateInterval, on ground: Ground) -> Double {
        var cost = 0.0
        // A la hora en que conviene. Lo que pide cabeza, cuando la persona dijo que rinde más; eso pesa más que lo que se supone.
        let own = want.fit.needsFocus ? sources.about.bestPart?.hours : nil
        if let good = own ?? want.fit.best {
            cost += Double(max(0, good.lowerBound - minute) + max(0, minute + minutes - good.upperBound)) * (own == nil ? 0.4 : 1)
        }
        // Lo de hoy no se deja para el final.
        let wait = Double(minute - (ground.starts.first?.minute ?? minute)) * (want.isDue ? 0.25 : 0.1)
        cost += wait
        if ground.isLunch(slot) { cost += 240 }
        cost += Double(max(0, ground.opening - minute))
        // Un pedazo de rato que después no le sirve a nada.
        let slots = ground.walls.map(\.slot) + ground.placed.map(\.slot), scrap: Range<TimeInterval> = 16 * 60..<30 * 60
        if let last = slots.map(\.end).filter({ $0 <= slot.start }).max(), scrap.contains(slot.start.timeIntervalSince(last)) { cost += 10 }
        if let next = slots.map(\.start).filter({ $0 >= slot.end }).min(), scrap.contains(next.timeIntervalSince(slot.end)) { cost += 10 }
        // Los trámites, de una vez; y lo de afuera, aprovechando que ya anda afuera: salir una sola vez vale la espera.
        if let group = want.fit.group, ground.placed.contains(where: { $0.want.fit.group == group && slot.isNear($0.slot, within: 15 * 60) }) { cost -= 45 }
        if want.fit.group == .out {
            if ground.outing(before: slot) != nil { cost -= 45 + wait } else if ground.walls.contains(where: { $0.isOut && slot.isNear($0.slot, within: 45 * 60) }) { cost -= 45 }
        }
        // Entre varios días: lo que vence va antes de su último día, y ninguno carga con todo.
        if isWeek, let first = want.days.min(), let last = want.days.max(), first < last {
            cost += Double(ground.busy) * 0.2 + ground.placed.reduce(0) { $0 + Double($1.want.minutes) }
            cost += Double(ground.index - first) * (want.isDue ? 15 : want.isOwed ? 45 : 5)
            if want.isDue, ground.index == last { cost += 45 }
            if ground.isFeast { cost += 300 }
        }
        return cost
    }

    // MARK: - Los días

    /// Un día mientras se arma.
    private struct Ground {
        struct Wall {
            let slot: DateInterval
            let title: String
            /// El aire que pide: para llegar a un lugar hace falta más.
            let before: TimeInterval, after: TimeInterval
            let isOut: Bool
        }
        struct Placed {
            let want: Want
            let slot: DateInterval
        }
        let index: Int
        let date: Date
        /// Cada cuarto de hora en que algo puede partir, con sus minutos desde la medianoche.
        let starts: [(at: Date, minute: Int)]
        let closing: Date
        let walls: [Wall]
        let lunch: DateInterval?
        /// Fin de semana o feriado.
        let isOff: Bool
        /// Antes de esto no se parte nada, si se puede elegir: un sábado nadie empieza a las ocho.
        let opening: Int
        /// Año Nuevo o Navidad: lo que se puede hacer otro día va otro día.
        let isFeast: Bool
        /// La noche antes de esos dos es de fiesta: desde aquí va solo lo que es para hoy.
        let party: Date?
        /// De vacaciones.
        let isClosed: Bool
        /// Lo quiere libre, con calma o durmió poco: solo lo que es para ese día.
        let isQuiet: Bool
        /// En semana de pruebas no van metas ni costumbres.
        let skipsExtras: Bool
        /// Los minutos que ya tiene ocupados, y los que todavía se le pueden sumar.
        let busy: Int, room: Int
        /// Cuántas cosas nuevas, como mucho.
        let limit: Int
        /// Las metas que ese día ya avanza.
        let advanced: Set<String>
        var placed: [Placed] = []

        /// Entre dos cosas nuevas. Los trámites desde el teléfono van seguidos; entre una tienda y otra hay que llegar.
        static let breath: TimeInterval = 10 * 60
        /// Con esto ocupado, en minutos, o menos, el día es liviano.
        static let light = 4 * 60

        func isLunch(_ slot: DateInterval) -> Bool { lunch.map { slot.start < $0.end && $0.start < slot.end } ?? false }

        func isFree(_ slot: DateInterval, for want: Want, airy: Bool) -> Bool {
            walls.allSatisfy { wall in
                slot.end.addingTimeInterval(airy ? wall.before : 0) <= wall.slot.start || slot.start >= wall.slot.end.addingTimeInterval(airy ? wall.after : 0)
            } && placed.allSatisfy { other in
                let rest = airy && !(want.fit.group == .desk && other.want.fit.group == .desk) ? Self.breath : 0
                return slot.end.addingTimeInterval(rest) <= other.slot.start || slot.start >= other.slot.end.addingTimeInterval(rest)
            }
        }

        func accepts(_ want: Want) -> Bool {
            guard want.days.contains(index), !isClosed else { return false }
            // Una sesión al día, o dos si viene liviano; cada una de otra meta, y no de una que ese día ya avanza.
            if let goal = want.goal { guard !skipsExtras, !advances(goal), placed.filter({ $0.want.goal != nil }).count < (busy <= Self.light ? 2 : 1) else { return false } }
            if case .habit = want.source, skipsExtras { return false }
            if want.isDue { return true }
            return !isQuiet && placed.count < limit && placed.reduce(0, { $0 + $1.want.minutes }) + want.minutes <= room && (want.fit.onWeekends || !isOff)
        }

        /// Ese día ya tiene un rato para esa meta.
        func advances(_ goal: String) -> Bool { advanced.contains(goal) || placed.contains { $0.want.goal == goal } }

        /// De dónde viene, si a esa hora recién terminó algo afuera.
        func outing(before slot: DateInterval) -> Wall? {
            walls.last { $0.isOut && $0.slot.end <= slot.start && slot.start.timeIntervalSince($0.slot.end) <= 45 * 60 }
        }
    }

    /// Un recordatorio, una alarma para levantarse o un remedio no ocupan un rato.
    private static func occupies(_ event: FocusEvent) -> Bool {
        event.status != .done && event.status != .cancelled && event.isReminder != true && !(event.alarm == true && event.knownEnd == nil)
            && ![.wake, .medicine, .water].contains(event.art)
    }

    /// Lo que ya tiene ese día, desde ahora.
    private func agenda(on index: Int) -> [FocusEvent] {
        let from = max(day(index), now), next = day(index + 1)
        return sources.events.filter { $0.startTime < next && $0.lastsUntil > from && Self.occupies($0) } + timed.filter { $0.startTime < next && $0.startTime > from }
    }

    private func ground(_ index: Int) -> Ground {
        let date = day(index), next = day(index + 1), hours = sources.about.hours(from: 8 * 60, to: 22 * 60), soonest = now.addingTimeInterval(10 * 60)
        func at(_ minute: Int) -> Date { calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: date) ?? date }
        let own = agenda(on: index), closing = at(hours.close), noon = at(13 * 60)
        let walls = own.map { event -> Ground.Wall in
            let isOut = AlertTheme(title: event.title, section: event.section).isAway || AlertTheme(task: event.title) == .lesson || event.location?.isEmpty == false && event.link == nil
            let travel = sources.leaving[event.id].map { event.startTime.timeIntervalSince($0) + 5 * 60 }
            return Ground.Wall(slot: DateInterval(start: event.startTime, end: max(event.lastsUntil, event.startTime)), title: event.title,
                               before: travel ?? (isOut ? 30 * 60 : 10 * 60), after: isOut ? 15 * 60 : 10 * 60, isOut: isOut)
        } + sources.about.busy(from: date, to: next, calendar: calendar).map {
            Ground.Wall(slot: DateInterval(start: $0.startTime, end: max($0.lastsUntil, $0.startTime)), title: "", before: 0, after: 10 * 60, isOut: false)
        }
        let starts = stride(from: hours.open, to: hours.close, by: 15).map { (at: at($0), minute: $0) }.filter { $0.at >= soonest }
        let left = max(0, closing.timeIntervalSince(starts.first?.at ?? closing))
        let taken = RestedDay.merged(walls.map(\.slot)).reduce(0.0) { $0 + max(0, min($1.end, closing).timeIntervalSince(max($1.start, starts.first?.at ?? closing))) }
        let mode = sources.modes.mode.flatMap { $0.covers(date, calendar: calendar) ? $0 : nil }, isLight = index == 0 && sources.isLight
        let isFeast = DayOff.isFeast(date, calendar), isOff = calendar.isDateInWeekend(date) || DayOff.isHoliday(date, wholeDays: sources.wholeDays, calendar)
        // Dos quintos de lo que le queda libre, como mucho: el resto es suyo.
        let room = min(isWeek ? 120 : 240, max(60, Int((left - taken) / 150)))
        return Ground(index: index, date: date, starts: starts, closing: closing, walls: walls.sorted { $0.slot.end < $1.slot.end },
                      // Si ya tiene anotado el almuerzo, ese es.
                      lunch: own.contains { $0.art == .meal && (12..<16).contains(calendar.component(.hour, from: $0.startTime)) } ? nil : DateInterval(start: noon, duration: 3600),
                      isOff: isOff, opening: isOff ? DayOff.opening(date, calendar) : 0, isFeast: isFeast, party: DayOff.isFeast(next, calendar) ? at(19 * 60) : nil, isClosed: mode?.hidesTasks == true,
                      isQuiet: sources.about.keepsFree(date, calendar: calendar) || mode?.kind == .calm || isLight || isFeast && sources.isOffer,
                      skipsExtras: mode?.silences(.goal) == true || isLight, busy: Int(taken / 60), room: room, limit: isWeek ? 4 : 5, advanced: advanced(on: index))
    }

    private func advanced(on index: Int) -> Set<String> {
        let own = sources.events.filter { $0.status != .cancelled && $0.isReminder != true && calendar.isDate($0.startTime, inSameDayAs: day(index)) }
        return Set(sources.goals.filter { goal in
            own.contains { PersonalHabits.normalized($0.title) == PersonalHabits.normalized(goal.block) || goal.countsSection && $0.section == goal.section }
        }.map(\.id))
    }

    /// El día terminado: lo que ya estaba y lo nuevo, en orden, y por qué va cada cosa.
    private func finished(_ ground: Ground) -> DayPlan.Day {
        let best = sources.about.bestPart?.hours
        let added = ground.placed.map { placed -> DayPlan.Day.Row in
            let want = placed.want, parts = calendar.dateComponents([.hour, .minute], from: placed.slot.start)
            let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0), minutes = Int(placed.slot.duration / 60)
            var why = want.why
            if want.fit.group == .out, let outing = ground.outing(before: placed.slot), !outing.title.isEmpty { why = "De paso, después de \(SpokenTitle(outing.title).cited)" }
            else if want.fit.needsFocus, let best, best.contains(minute), best.contains(minute + minutes) { why += why.isEmpty ? "En tu mejor rato" : " · en tu mejor rato" }
            return .added(DayPlan.Item(id: want.id, source: want.source, title: want.title, slot: placed.slot, section: want.section, why: why))
        }
        return DayPlan.Day(date: ground.date, rows: (agenda(on: ground.index).map(DayPlan.Day.Row.fixed) + added).sorted {
            ($0.slot.start, $0.slot.end, $0.id) < ($1.slot.start, $1.slot.end, $1.id)
        })
    }

    // MARK: - Lo que falta acomodar

    private func found() -> [Want] {
        let tasks = tasks(), study = study(besides: tasks), habits = habits()
        // A última hora, sin que lo pidan, no se le llena la noche: va lo que es para hoy.
        if sources.isOffer, isEvening, scope == .today { return (tasks + study).filter(\.isDue) + habits }
        return tasks + study + habits + goals(besides: tasks + study + habits)
    }

    /// Lo de hoy todavía cabe esta noche, a una hora en que se hace y antes de la de cerrar el día.
    private func fitsTonight(_ want: Want) -> Bool {
        var tonight = want
        (tonight.days, tonight.isDue) = ([0], true)
        let last = min(want.fit.hours.upperBound, sources.about.hours(from: 8 * 60, to: 21 * 60).close)
        return last > want.fit.hours.lowerBound && best(for: tonight, want.minutes, in: [0: ground(0)], between: want.fit.hours.lowerBound...last, airy: true) != nil
    }

    private func tasks() -> [Want] {
        let (first, last) = (range.lowerBound, range.upperBound - 1), live = sources.events.filter { $0.status != .done && $0.status != .cancelled && $0.lastsUntil > now }
        let ids = Set(live.map(\.id)), scheduled = Set(live.flatMap(\.linkedTaskIds))
        // Los nombres de lo que ya tiene en esos días: lo mismo no se agenda dos veces, tampoco si ya pasó hoy.
        let dated = sources.events.filter { $0.status != .cancelled && $0.startTime >= today && index($0.startTime) <= last }.map { (index: index($0.startTime), title: $0.title, name: PersonalHabits.normalized($0.title)) }
        let hasHour = Set(timed.map(\.id)), waits = sources.isLight && first == 0 ? Set(LighterDay.canWait(sources.tasks, on: now, calendar: calendar).map(\.id)) : []
        var found: [Want] = [], undated = 0
        for (order, task) in sources.tasks.enumerated() {
            // Un viaje o algo de todo el día no se hace en un rato libre.
            guard !task.done, task.parentTaskId == nil, !scheduled.contains(task.id), !hasHour.contains(task.id), !waits.contains(task.id),
                  task.linkedEventId.map(ids.contains) != true, task.lastDay(calendar: calendar) == nil else { continue }
            var days = Set(range), rank: Int, why: String, isDue = false, isOwed = false, deadline: Date?
            switch task.dueDate.map(index) {
            case nil where task.category == .algunDia: continue
            case nil: (rank, why) = task.priority == .alta ? (3, "Prioridad alta") : (7, "Estaba sin fecha")
            case let due? where due < first:
                // Lo de hoy se hace hoy: a mañana pasa cuando el día ya se acaba.
                guard first == 0 || isEvening else { continue }
                (rank, isOwed) = (1, true)
                why = due == 0 ? "Quedó de hoy" : due == -1 ? "Quedó de ayer" : due > -7 ? "Quedó del \(FocusStarterPlanner.weekday(day(due), calendar: calendar))" : "Atrasada"
            case let due? where due <= last:
                (rank, isDue, isOwed, days) = (0, true, true, Set(first...due))
                // Es para el día que se está armando: decirlo en cada una no agrega nada.
                why = isWeek ? "Vence \(name(due))" : ""
                if let time = task.dueTime.flatMap({ moment($0, on: due) }), time > now {
                    deadline = time
                    why = "Vence \(name(due)) a \(FocusSession.at(time))"
                }
            case let due? where due <= last + 2 && !isWeek: (rank, why) = (4, "Vence \(name(due))")
            default: continue
            }
            if rank == 7, undated >= (isWeek ? 5 : 2) { continue }
            // Lo que depende de otros solo se nombra si es para esos días o quedó atrasado.
            let theme = AlertTheme(task: task.title), usual = theme.fit(for: task.title)
            guard !theme.isNoErrand, usual != nil || isOwed else { continue }
            let fit = usual ?? AlertTheme.Fit(minutes: 60, hours: 8 * 60...22 * 60), exact = Self.said(in: task.title), length = exact ?? minutes(for: task, fit)
            let key = PersonalHabits.normalized(task.title), isSame = [.study, .practice, .prepare, .review].contains(theme) ? StudyPlan.sameStudy(as: task.title) : nil
            let known = dated.filter { $0.name == key || isSame?($0.title) == true }.map(\.index)
            guard !known.contains(where: { $0 > 0 && range.contains($0) }) else { continue }
            days.subtract(known)
            guard !days.isEmpty else { continue }
            if rank == 7 { undated += 1 }
            let want = Want(id: "task-" + task.id.uuidString, source: .task(task), title: task.title, section: .foco, fit: fit, minutes: length, rank: rank, why: why, days: days, isDue: isDue, isOwed: isOwed,
                            needsHour: usual == nil, isExact: exact != nil, deadline: deadline, priority: task.priority == .alta ? 0 : task.priority == .media ? 1 : 2, order: order)
            if sources.isOffer, first > 0, usual != nil, task.dueDate.map(index) == 0, fitsTonight(want) { continue }
            found.append(want)
        }
        return found
    }

    private func study(besides tasks: [Want]) -> [Want] {
        let span = max(range.upperBound, 7), exams = StudyPlan.due(in: sources.events, now: now, days: span - 1, calendar: calendar)
        guard !exams.isEmpty else { return [] }
        let isExamWeek = sources.modes.current(at: now, calendar: calendar)?.kind == .exams
        // Sin la semana de pruebas puesta no se insiste en la que ya tiene un rato.
        let open = isExamWeek ? exams : exams.filter { StudyPlan.blocks(for: $0, in: sources.events, calendar: calendar).isEmpty }
        let free = FreeTime.days(events: sources.events, tasks: [], about: sources.about, now: now, calendar: calendar, count: span)
        var count: [String: Int] = [:]
        return StudyPlan.plan(for: open, events: sources.events, days: free, best: sources.about.bestPart?.hours, now: now, calendar: calendar).compactMap { block in
            let day = index(block.slot.start), isSame = StudyPlan.sameStudy(as: block.title), id = "study-\(block.examID.uuidString)-\(FocusMode.day(block.slot.start, calendar))"
            count[id, default: 0] += 1
            guard range.contains(day), let exam = open.first(where: { $0.id == block.examID }), !tasks.contains(where: { isSame($0.title) && $0.days.contains(day) }) else { return nil }
            let ahead = index(exam.startTime)
            return Want(id: "\(id)-\(count[id] ?? 1)", source: .study(exam: block.examID), title: block.title, section: .estudio,
                        fit: AlertTheme.Fit(minutes: StudyPlan.minutes, hours: 8 * 60...21 * 60, best: 17 * 60...21 * 60, needsFocus: true), minutes: Int(block.slot.duration / 60),
                        rank: ahead - day <= 1 ? 0 : 2, why: exam.isDelivery ? "Se entrega \(name(ahead))" : "\(SpokenTitle(StudyPlan.name(of: exam)).cited) es \(name(ahead))", days: [day], isDue: ahead - day <= 1,
                        deadline: ahead == day ? exam.startTime.addingTimeInterval(-30 * 60) : nil)
        }
    }

    /// Lo que repite cada semana y esta vez no está en su agenda, a su hora de siempre.
    private func habits() -> [Want] {
        range.flatMap { index -> [Want] in
            let date = day(index), weekday = calendar.component(.weekday, from: date), usual = sources.habits.filter { $0.weekday == weekday && !$0.isReminder }
            guard !usual.isEmpty else { return [] }
            let own = Set(sources.events.filter { calendar.isDate($0.startTime, inSameDayAs: date) }.map { PersonalHabits.normalized($0.title) })
            return usual.compactMap { habit in
                guard !own.contains(PersonalHabits.normalized(habit.title)), let minutes = habit.durationMinutes,
                      let start = calendar.date(bySettingHour: habit.startMinutes / 60, minute: habit.startMinutes % 60, second: 0, of: date), start.timeIntervalSince(now) >= 20 * 60 else { return nil }
                let plural = PersonalHabits.weekdayPlural(weekday)
                return Want(id: "\(habit.id)-\(FocusMode.day(date, calendar))", source: .habit(alerts: habit.reminderOffsets), title: habit.title, section: habit.section,
                            fit: AlertTheme.Fit(minutes: minutes, hours: 0...24 * 60), minutes: minutes, rank: 5, why: "Como todos \(plural.prefix(1).lowercased() + plural.dropFirst())", days: [index], start: start)
            }
        }
    }

    /// Los ratos que le faltan a cada meta. Cada semana, de lunes a domingo, lleva su cuenta.
    private func goals(besides wants: [Want]) -> [Want] {
        guard !sources.goals.isEmpty else { return [] }
        return Dictionary(grouping: range, by: { Goals.week(of: day($0), calendar).start }).values.flatMap { week -> [Want] in
            guard let from = week.min() else { return [] }
            return Goals.progress(sources.goals, events: sources.events, book: sources.goalBook, now: max(now, day(from)), calendar: calendar).filter { $0.missing > 0 }.flatMap { item -> [Want] in
                let goal = item.goal
                // Lo que ya anotó, o suele hacer, también la avanza.
                let own = wants.filter { want in
                    goal.countsSection && !want.days.isDisjoint(with: week) && (want.section == goal.section || AlertTheme(task: want.title).counted == goal.section)
                }.count
                // De la semana que sigue, si se ve solo en parte, la parte que le toca.
                let share = from == range.lowerBound ? goal.perWeek : Int((Double(goal.perWeek * week.count) / 7).rounded())
                let missing = share - item.done.count - item.planned.count - own
                guard missing > 0 else { return [] }
                let why = item.done.isEmpty ? "Tu meta: \(goal.perWeek) por semana" : "Tu meta: llevas \(item.done.count) de \(goal.perWeek)"
                return (1...min(missing, isWeek ? week.count : 1)).map { turn in
                    Want(id: "goal-\(goal.id)-\(FocusMode.day(day(from), calendar))-\(turn)", source: .goal(goal.id), title: goal.block, section: goal.section, fit: goal.fit, minutes: goal.minutes,
                         rank: 5 + turn, why: why, days: Set(week), order: Int(100 * Double(item.done.count + item.planned.count) / Double(max(goal.perWeek, 1))))
                }
            }
        }
    }

    // MARK: - Cuánto toma

    /// Lo que le tomó las otras veces, sus pasos o, si no, lo que suele tomar algo así.
    private func minutes(for task: FocusTask, _ fit: AlertTheme.Fit) -> Int {
        if let past = took[PersonalHabits.normalized(task.title)], !past.isEmpty { return max(15, Int((Double(past[past.count / 2]) / 15).rounded()) * 15) }
        let steps = task.subtasks.filter { !$0.isCompleted }.count + sources.tasks.filter { $0.parentTaskId == task.id && !$0.done }.count
        return max(fit.minutes, min(steps * 15, 120))
    }

    /// Al dictar, «dos horas» y «veinte minutos» suelen quedar con letras.
    private static let spelled = [("treinta y cinco", 35), ("cuarenta y cinco", 45), ("cincuenta y cinco", 55), ("diez", 10), ("quince", 15), ("veinte", 20), ("veinticinco", 25),
                                  ("treinta", 30), ("cuarenta", 40), ("cincuenta", 50), ("sesenta", 60), ("noventa", 90), ("una", 1), ("dos", 2), ("tres", 3), ("cuatro", 4), ("cinco", 5)]

    /// «Leer 20 minutos», «Repasar dos horas», «Caminar media hora». `nil` si no lo dice.
    static func said(in title: String) -> Int? {
        var text = AboutMe.fold(title)
        guard text.contains("hora") || text.contains("minuto") || text.contains(where: \.isNumber) else { return nil }
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        // «Pedir una hora con el dentista» es sacar una cita, no lo que toma.
        if has(#"\b(?:pedir|pide|tomar|toma|sacar|saca|agendar|reservar|reserva|solicitar|conseguir|buscar|cambiar|confirmar|anular|cancelar|ver) (?:una|1) hora\b"#) { return nil }
        for (word, value) in Self.spelled where text.contains(word) {
            text = text.replacingOccurrences(of: #"\b(?<!nta y )\#(word) (?=horas?\b|minutos?\b)"#, with: "\(value) ", options: .regularExpression)
        }
        func number(_ pattern: String) -> Int? {
            guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(match.range(at: 1), in: text) else { return nil }
            return Int(text[range])
        }
        if has(#"\bhora y media\b"#) { return 90 }
        // «Tres cuartos de hora» dictado queda «3/4 de hora».
        if has(#"\b(?:media|1/2) hora\b"#) { return 30 }
        if has(#"\b(?:tres cuartos|3/4) de hora\b"#) { return 45 }
        if has(#"\b(?:cuarto|1/4) de hora\b"#) { return 15 }
        // «A las 3 hrs» es una hora del día, y «cada 4 horas», cada cuánto.
        let hours = number(#"(?<!las )(?<!la )(?<!cada )(?<!en )\b([1-4]) ?(?:h|hr|hrs|horas?)\b"#), rest = number(#"(?<!cada )(?<!en )\b(\d{1,3}) ?(?:min|mins|minutos?)\b"#)
        guard hours != nil || rest != nil else { return nil }
        let total = (hours ?? 0) * 60 + (rest ?? 0) + (has(#"\bhoras y media\b"#) ? 30 : has(#"\bhoras? y cuarto\b"#) ? 15 : 0)
        return total <= 240 ? max(total, 10) : nil
    }
}

private extension DateInterval {
    /// Uno detrás del otro, con ese tiempo entre medio como mucho.
    func isNear(_ other: DateInterval, within room: TimeInterval) -> Bool { max(start.timeIntervalSince(other.end), other.start.timeIntervalSince(end)) <= room }
}
