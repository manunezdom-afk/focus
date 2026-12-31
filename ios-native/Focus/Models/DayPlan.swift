import Foundation

/// El día armado entero: lo que ya tiene hora se queda donde está y lo demás (tareas, estudio, costumbres, metas) encuentra la
/// suya. Cada cosa ocupa lo que de verdad toma, a una hora en que tiene sentido y con un respiro antes de la que sigue. Lo arma
/// el iPhone, sin IA ni internet (`DayPlanner`). Nada se agenda hasta que la persona lo acepta, y cada una se puede cambiar,
/// sacar o sumar aparte.
struct DayPlan: Equatable {
    /// Lo que se arma de una vez.
    enum Scope: String, CaseIterable, Identifiable {
        case today, tomorrow, week
        var id: String { rawValue }

        var name: String {
            switch self {
            case .today: return "Hoy"
            case .tomorrow: return "Mañana"
            case .week: return "Semana"
            }
        }

        /// De noche, lo que se arma es mañana.
        static func usual(at now: Date, calendar: Calendar = .current) -> Scope { DayPlanner.isEvening(now, calendar) ? .tomorrow : .today }
    }

    /// Lo que Focus sabe al armarlo.
    struct Sources {
        var events: [FocusEvent] = []
        var tasks: [FocusTask] = []
        /// Lo que dura todo el día en el calendario del iPhone: ahí vienen los feriados.
        var wholeDays: [FocusEvent] = []
        var about = AboutMe([])
        var goals: [Goal] = []
        var goalBook = GoalBook()
        var habits: [PersonalHabits.Weekly] = []
        var modes = ModeBook()
        /// A qué hora hay que salir, si Apple Maps ya lo dijo.
        var leaving: [UUID: Date] = [:]
        /// Durmió poco: hoy va solo lo que no puede esperar.
        var isLight = false
        /// Lo que ese día no va, salvo que la persona lo sume: el día y los nombres, como los deja `PersonalHabits.normalized`.
        var settled: [String: Set<String>] = [:]
        /// Nadie lo pidió. De noche va solo lo que es para hoy, y a mañana no se pasa lo que todavía cabe.
        var isOffer = false
    }

    /// Lo que la persona cambió de una.
    struct Choice: Equatable {
        enum Fate { case wanted, out, done }
        var start: Date?
        var minutes: Int?
        var fate: Fate?
    }

    /// Algo que encontró su hora.
    struct Item: Identifiable, Equatable {
        enum Source: Equatable { case task(FocusTask), study(exam: UUID), habit(alerts: [Int]), goal(String) }
        /// El mismo aunque pase el rato o se arme de nuevo: con él se guarda la propuesta de la conversación.
        let id: String
        let source: Source
        let title: String
        let slot: DateInterval
        let section: EventSection
        /// Por qué va, en pocas palabras: «Quedó de ayer». Vacío si es para ese día.
        let why: String

        var minutes: Int { Int((slot.duration / 60).rounded()) }
        var task: FocusTask? { if case .task(let task) = source { return task } else { return nil } }
        /// «Quedó de ayer · 30 min».
        var caption: String { [why, FreeTime.length(minutes)].filter { !$0.isEmpty }.joined(separator: " · ") }

        /// Como queda en la agenda.
        var event: FocusEvent {
            var alerts: [Int]?
            if case .habit(let usual) = source, !usual.isEmpty { alerts = usual }
            return FocusEvent(title: title, startTime: slot.start, endTime: slot.end, section: section, linkedTaskIds: task.map { [$0.id] } ?? [], reminderOffsets: alerts)
        }
    }

    /// Lo que quedó fuera, y por qué.
    struct Aside: Identifiable, Equatable {
        enum Reason { case removed, done, noRoom, needsHour }
        let id: String
        let task: UUID?
        let title: String
        let section: EventSection
        let reason: Reason
        let minutes: Int
    }

    struct Day: Identifiable, Equatable {
        enum Row: Identifiable, Equatable {
            case fixed(FocusEvent), added(Item)

            var id: String {
                switch self {
                case .fixed(let event): return event.id.uuidString
                case .added(let item): return item.id
                }
            }
            var slot: DateInterval {
                switch self {
                case .fixed(let event): return DateInterval(start: event.startTime, end: max(event.lastsUntil, event.startTime))
                case .added(let item): return item.slot
                }
            }
        }
        let date: Date
        /// En orden: lo que ya estaba y lo nuevo.
        var rows: [Row]
        var id: Date { date }
        var added: [Item] { rows.compactMap { if case .added(let item) = $0 { return item } else { return nil } } }
        var fixed: [FocusEvent] { rows.compactMap { if case .fixed(let event) = $0 { return event } else { return nil } } }
    }

    let scope: Scope
    let now: Date
    var days: [Day]
    var aside: [Aside]
    /// Los nombres de todo lo que se miró, también lo que no cupo.
    let names: Set<String>
    /// Esos días está de vacaciones: no se agrega nada.
    let isOnVacation: Bool
    /// Hoy ya no queda un rato.
    let isOver: Bool

    /// Con menos que esto no hay un día que armar: basta con una propuesta.
    static let worthIt = 2
    static let lengths = [15, 30, 45, 60, 90, 120]

    var added: [Item] { days.flatMap(\.added) }
    /// Lo que cambia al aceptarlo.
    var changes: Int { added.count + aside.filter { $0.reason == .done }.count }
    /// Nada que mostrar ni que decidir.
    var isEmpty: Bool { aside.isEmpty && days.allSatisfy(\.rows.isEmpty) }
    /// Hay algo que acomodar, o que solo espera su hora.
    var isUseful: Bool { !added.isEmpty || undecided > 0 }
    /// Lo que espera que la persona le ponga hora.
    private var undecided: Int { aside.filter { $0.reason == .noRoom || $0.reason == .needsHour }.count }
    /// Dónde quedó cada una, para que al cambiar una las demás no salten de lugar.
    var starts: [String: Date] { Dictionary(added.map { ($0.id, $0.slot.start) }, uniquingKeysWith: { first, _ in first }) }

    /// Solo esas: lo que se dijo que sí en la conversación.
    func only(_ ids: Set<String>) -> DayPlan {
        var plan = self
        for index in plan.days.indices { plan.days[index].rows.removeAll { if case .added(let item) = $0 { return !ids.contains(item.id) } else { return false } } }
        plan.aside.removeAll { !ids.contains($0.id) }
        return plan
    }

    // MARK: - Lo que se dice

    /// «tu día», «tu tarde», «tu noche», «mañana», «tu semana».
    func span(_ calendar: Calendar = .current) -> String {
        switch scope {
        case .tomorrow: return "mañana"
        case .week: return "tu semana"
        case .today:
            let hour = calendar.component(.hour, from: now)
            return hour < 13 ? "tu día" : hour < DayPlanner.evening ? "tu tarde" : "tu noche"
        }
    }

    func headline(_ calendar: Calendar = .current) -> String {
        if isOnVacation { return "Estás de vacaciones" }
        guard added.isEmpty else { return "Así puede quedar \(span(calendar))" }
        if undecided > 0 { return undecided == 1 ? "Queda 1 cosa por decidir" : "Quedan \(undecided) cosas por decidir" }
        if isOver { return "Por hoy ya está" }
        switch scope {
        case .today: return "Hoy no hay nada por acomodar"
        case .tomorrow: return "Mañana no hay nada por acomodar"
        case .week: return "Tu semana ya está armada"
        }
    }

    func detail(_ calendar: Calendar = .current) -> String {
        if isOnVacation { return "Las tareas y las metas esperan a que vuelvas." }
        guard !added.isEmpty else {
            if undecided > 0 { return "Elige tú a qué hora va\(undecided == 1 ? "" : " cada una")." }
            return isOver ? "Puedes dejar armado mañana." : "Lo que anotes sin hora va a encontrar su rato aquí."
        }
        return added.count == 1 ? "Le busqué un rato a una cosa: \(length)." : "Le busqué un rato a \(added.count) cosas: \(length) en total."
    }

    /// «el día», «la tarde», «el día de mañana», «la semana».
    func stretch(_ calendar: Calendar = .current) -> String {
        switch scope {
        case .tomorrow: return "el día de mañana"
        case .week: return "la semana"
        case .today:
            let hour = calendar.component(.hour, from: now)
            return hour < 13 ? "el día" : hour < DayPlanner.evening ? "la tarde" : "la noche"
        }
    }

    /// Cómo lo ofrece, sin que nadie lo haya pedido: «Te armé la tarde».
    func offer(_ calendar: Calendar = .current) -> String { "Te armé \(stretch(calendar))" }

    /// Lo que se acaba de hacer, junto a «Deshacer»: «Armé tu tarde».
    func done(_ calendar: Calendar = .current) -> String { scope == .tomorrow ? "Armé tu día de mañana" : "Armé \(span(calendar))" }

    private var length: String { FreeTime.length(added.reduce(0) { $0 + $1.minutes }) }

    /// «3 cosas · 1 h 45 min».
    var tally: String { "\(added.count == 1 ? "1 cosa" : "\(added.count) cosas") · \(length)" }

    /// Lo mismo en la conversación, que se responde con un «sí»: con la hora de cada una, para saber a qué se dice que sí.
    func message(_ calendar: Calendar = .current) -> String { "\(offer(calendar)):\n\(lines(calendar))\n¿Lo dejo así?" }

    /// Una línea por cosa, con su hora y, si no son de un mismo día, también con el día.
    func lines(_ calendar: Calendar = .current) -> String {
        let isOneDay = Set(added.map { calendar.startOfDay(for: $0.slot.start) }).count <= 1
        return added.map { item in
            let day = isOneDay ? "" : FocusStarterPlanner.dayName(item.slot.start, now: now, calendar: calendar) + " "
            return "- \(day)\(HilanteInitiativePlanner.clock(item.slot.start, calendar)) \(item.title)"
        }.joined(separator: "\n")
    }
}
