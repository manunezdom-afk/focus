import Foundation

/// Cómo durmió y cuánto se movió, según Salud. Se calcula en este iPhone y no sale de él: ni a nuestros
/// servidores ni al asistente. Por eso nada de esto se escribe en la conversación, que sí se le manda: se dice
/// en la pestaña Focus, en el momento.
struct RestedDay: Equatable {
    /// Horas dormidas anoche. `nil` si Salud no tiene nada de anoche.
    var slept: Double?
    /// Lo que duerme en una noche común, con las dos últimas semanas. `nil` si hay menos de cuatro.
    var usual: Double?
    /// Los entrenamientos de las dos últimas semanas.
    var workouts: [RecordedWorkout] = []

    /// Menos de cinco horas es poco para cualquiera; menos de seis y media, si además es bastante menos de lo suyo.
    var isShort: Bool {
        guard let slept else { return false }
        if slept < 5 { return true }
        return slept < 6.5 && (usual.map { slept <= $0 - 1.25 } ?? false)
    }

    /// «Dormiste casi cinco horas.», si fue poco.
    var reason: String? { isShort ? slept.map { "Dormiste \(Self.said($0))." } : nil }

    /// «cinco horas y media», de a cuartos de hora: más exacto que eso no lo sabe ni el reloj.
    static func said(_ hours: Double) -> String {
        let quarters = Int((hours * 4).rounded()), whole = quarters / 4
        let name = whole == 1 ? "una hora" : "\(RestedDay.words(whole)) horas"
        switch quarters % 4 {
        case 1: return "\(name) y cuarto"
        case 2: return "\(name) y media"
        case 3: return "casi \(whole + 1 == 1 ? "una hora" : "\(RestedDay.words(whole + 1)) horas")"
        default: return name
        }
    }

    private static let speller: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.numberStyle = .spellOut
        return formatter
    }()

    static func words(_ number: Int) -> String { speller.string(from: NSNumber(value: number)) ?? "\(number)" }

    /// Cuenta las horas dormidas de cada noche. El reloj y el iPhone anotan lo mismo a la vez: lo que se
    /// superpone vale una sola vez. Una noche va de las 18:00 a las 18:00; una siesta de la tarde no es la noche.
    static func nights(_ asleep: [DateInterval], calendar: Calendar) -> [Date: Double] {
        var nights: [Date: Double] = [:]
        for span in merged(asleep) {
            // La noche se llama como el día en que se despierta.
            guard let evening = calendar.date(byAdding: .hour, value: 6, to: span.end) else { continue }
            nights[calendar.startOfDay(for: evening), default: 0] += span.duration / 3600
        }
        return nights
    }

    static func merged(_ spans: [DateInterval]) -> [DateInterval] {
        spans.sorted { $0.start < $1.start }.reduce(into: []) { merged, span in
            guard let last = merged.last, span.start <= last.end else { return merged.append(span) }
            merged[merged.count - 1] = DateInterval(start: last.start, end: max(last.end, span.end))
        }
    }

    static func make(asleep: [DateInterval], workouts: [RecordedWorkout], now: Date, calendar: Calendar) -> RestedDay {
        let today = calendar.startOfDay(for: now), nights = nights(asleep, calendar: calendar)
        // Una noche de menos de dos horas es un registro a medias: el reloj sin batería, por ejemplo.
        let past = nights.filter { $0.key < today && $0.value >= 2 }.values.sorted()
        return RestedDay(slept: nights[today].flatMap { $0 >= 2 ? $0 : nil }, usual: past.count >= 4 ? past[past.count / 2] : nil, workouts: workouts)
    }

    /// «Anoche dormiste siete horas y cuarto; lo tuyo son siete horas y media.»
    var night: String { slept.map { "Anoche dormiste \(Self.said($0))" + (usual.map { "; lo tuyo son \(Self.said($0))" } ?? "") + "." } ?? "Salud no tiene nada de anoche." }

    /// «Esta semana entrenaste dos días.»
    func training(now: Date, calendar: Calendar = .current) -> String {
        let week = Goals.week(of: now, calendar)
        let days = Set(workouts.filter { $0.span.duration >= RecordedWorkout.shortest && week.contains($0.span.start) }.map { calendar.startOfDay(for: $0.span.start) }).count
        return days == 0 ? "Esta semana no hay entrenamientos." : "Esta semana entrenaste \(days == 1 ? "un día" : "\(RestedDay.words(days)) días")."
    }
}

/// Un día más liviano después de dormir poco: qué puede esperar a mañana.
enum LighterDay {
    static func id(_ now: Date) -> String { "rest-" + NovaTimeFormatter.formatISODate(from: now) }

    /// Durmió poco y no ha dicho que no a un día más liviano: a ese día solo se le pone lo importante. Si no, al aceptarlo o al
    /// deshacer su respuesta, se le ofrecía el día entero.
    static func isOn(_ rest: RestedDay?, answers: [HilanteInitiative], now: Date) -> Bool {
        rest?.isShort == true && !answers.contains { $0.id == id(now) && $0.status == .dismissed }
    }

    /// Lo de hoy que no es urgente ni tiene hora. Decide la persona; lo de la agenda no se toca.
    static func canWait(_ tasks: [FocusTask], on day: Date, calendar: Calendar) -> [FocusTask] {
        tasks.filter { task in
            guard !task.done, task.parentTaskId == nil, task.linkedEventId == nil, task.dueTime == nil, task.priority != .alta, let due = task.dueDate,
                  task.lastDay(calendar: calendar) == nil else { return false }
            return calendar.isDate(due, inSameDayAs: day)
        }
    }

    static func proposal(_ rest: RestedDay, tasks: [FocusTask], now: Date, calendar: Calendar) -> HilanteInitiative? {
        guard rest.isShort, (5..<15).contains(calendar.component(.hour, from: now)),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return nil }
        let waiting = canWait(tasks, on: now, calendar: calendar)
        guard let first = waiting.first else { return nil }
        let isOne = waiting.count == 1
        let what = isOne ? "\(SpokenTitle(first.title).cited) puede" : "Hay \(RestedDay.words(waiting.count)) tareas que pueden"
        // Sin decir cuánto durmió: esto queda en la conversación.
        return HilanteInitiative(id: id(now), kind: .rest,
                                 message: "\(what) esperar a mañana. ¿\(isOne ? "La" : "Las") paso para que hoy sea más liviano?",
                                 proposal: .moveTasks(taskIDs: waiting.map(\.id), to: tomorrow), actionLabel: "Pasar a mañana", createdAt: now, status: .pending)
    }
}

/// Un entrenamiento que anotó el reloj u otra app en Salud.
struct RecordedWorkout: Equatable {
    /// El de Salud: siempre es el mismo, así que desmarcarlo en «Tus metas» dura.
    let id: UUID
    let name: String
    let span: DateInterval

    /// Más corto que esto no es un entrenamiento: subir una escalera también queda anotado.
    static let shortest: TimeInterval = 15 * 60

    /// Los que no están ya en la agenda, para contarlos en las metas. No se guardan ni se ven en Hoy.
    static func missing(_ workouts: [RecordedWorkout], from agenda: [FocusEvent], calendar: Calendar) -> [FocusEvent] {
        var days = Set(agenda.filter { $0.section == .entrenamiento && $0.isReminder != true && $0.status != .cancelled }.map { calendar.startOfDay(for: $0.startTime) })
        return workouts.filter { $0.span.duration >= shortest }.sorted { $0.span.start < $1.span.start }.compactMap { workout in
            guard days.insert(calendar.startOfDay(for: workout.span.start)).inserted else { return nil }
            return FocusEvent(id: workout.id, title: workout.name, startTime: workout.span.start, endTime: workout.span.end, section: .entrenamiento, status: .done)
        }
    }
}
