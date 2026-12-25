import ActivityKit
import AppIntents
import Foundation

// Este archivo se compila en la app y en la extensión de widgets.

/// Un rato para concentrarse, con sus descansos. Todo sale de las horas guardadas: el tiempo sigue igual con
/// Focus cerrado o el iPhone bloqueado.
struct FocusSession: Codable, Hashable, Identifiable {
    /// Un tramo: concentrarse o descansar.
    struct Part: Codable, Hashable {
        var minutes: Int
        var isBreak = false
    }

    /// Un tramo con sus horas, si la sesión no se vuelve a detener.
    struct Stretch: Hashable {
        let start: Date
        let end: Date
        let isBreak: Bool
    }

    /// Cuando no dice en qué: no hace falta para empezar.
    static let untitled = "Sesión de foco"
    static let lengths = 5...240
    static let usual = 45
    static let rest = 5
    /// Desde aquí lleva descansos. Algo más corto se hace de una vez.
    static let restsFrom = 45
    /// Menos que esto no alcanza a contar: no queda en la agenda.
    static let least: TimeInterval = 5 * 60
    /// Si nadie la retoma en este tiempo, terminó cuando la detuvo.
    static let forgotten: TimeInterval = 2 * 3600

    var id = UUID()
    /// La cuenta que la empezó.
    var owner: String
    var title: String
    /// Tipo de actividad (`EventSection.rawValue`): decide su dibujo y su color.
    var kind: String
    var startedAt: Date
    var parts: [Part]
    /// Cuántos segundos estuvo detenida, sin contar la vez de ahora.
    var stopped: TimeInterval = 0
    var pausedAt: Date?
    var endedAt: Date?
    /// Ya vio que terminó: falta que la agenda quede como fue, y se olvida.
    var isClosed = false
    /// La actividad de la agenda que reserva este rato, y si la puso la sesión.
    var eventID: UUID?
    var ownsEvent = false
    var taskID: UUID?
    /// Cómo queda su meta con esta sesión: «Llevas 2 de 3 esta semana.»
    var progress: String?

    // MARK: Cómo se reparte

    /// Tramos de 20 a 30 minutos con un descanso entre uno y otro. Los descansos van adentro: si pide 45
    /// minutos, termina en 45.
    static func split(_ minutes: Int, rests: Bool) -> [Part] {
        let total = min(max(minutes, lengths.lowerBound), lengths.upperBound)
        guard rests, total >= restsFrom else { return [Part(minutes: total)] }
        let count = Int((Double(total + rest) / 35).rounded(.up)), work = total - rest * (count - 1)
        return (0..<count).flatMap { index -> [Part] in
            let part = Part(minutes: work / count + (index < work % count ? 1 : 0))
            return index == 0 ? [part] : [Part(minutes: rest, isBreak: true), part]
        }
    }

    var minutes: Int { parts.reduce(0) { $0 + $1.minutes } }
    var length: TimeInterval { TimeInterval(minutes * 60) }
    var rests: Int { parts.filter(\.isBreak).count }

    // MARK: Cómo va

    /// Cuándo habría empezado si nunca se hubiera detenido.
    private var origin: Date { startedAt.addingTimeInterval(stopped) }
    private var plannedEnd: Date { origin.addingTimeInterval(length) }

    var isPaused: Bool { pausedAt != nil && endedAt == nil }

    func isOver(at now: Date) -> Bool { endedAt != nil || pausedAt == nil && now >= plannedEnd }

    func elapsed(at now: Date) -> TimeInterval {
        min(max((endedAt ?? pausedAt ?? now).timeIntervalSince(origin), 0), length)
    }

    func remaining(at now: Date) -> TimeInterval { length - elapsed(at: now) }

    /// A qué hora termina; detenida, si siguiera ahora mismo.
    func end(at now: Date) -> Date { endedAt ?? (isPaused ? now.addingTimeInterval(remaining(at: now)) : plannedEnd) }

    func stretches(at now: Date) -> [Stretch] {
        var start = isPaused ? now.addingTimeInterval(-elapsed(at: now)) : origin
        return parts.map { part in
            defer { start.addTimeInterval(TimeInterval(part.minutes * 60)) }
            return Stretch(start: start, end: start.addingTimeInterval(TimeInterval(part.minutes * 60)), isBreak: part.isBreak)
        }
    }

    /// El tramo en el que va.
    func stretch(at now: Date) -> Stretch? { isOver(at: now) ? nil : stretches(at: now).first { now < $0.end } }

    /// Cuánto lleva de cada tramo, de 0 a 1.
    func fractions(at now: Date) -> [Double] {
        var left = elapsed(at: now)
        return parts.map { part in
            let length = TimeInterval(part.minutes * 60), done = min(max(left, 0), length)
            left -= length
            return length > 0 ? done / length : 1
        }
    }

    /// Las horas en que algo cambia de aquí en adelante. Detenida, ninguna.
    func changes(after now: Date) -> [Date] {
        guard !isPaused, !isOver(at: now) else { return [] }
        return stretches(at: now).map(\.end).filter { $0 > now }
    }

    // MARK: Lo que se le hace

    mutating func pause(at now: Date) {
        guard pausedAt == nil, !isOver(at: now) else { return }
        pausedAt = now
    }

    mutating func resume(at now: Date) {
        guard let paused = pausedAt, endedAt == nil else { return }
        stopped += max(now.timeIntervalSince(paused), 0)
        pausedAt = nil
    }

    /// Terminó sola, la terminó antes, o la dejó detenida y no volvió.
    mutating func finish(at now: Date) {
        guard endedAt == nil else { return }
        endedAt = pausedAt ?? min(now, plannedEnd)
    }

    /// Sigue desde donde quedó, como si no la hubiera terminado.
    mutating func reopen(at now: Date) {
        guard let ended = endedAt else { return }
        stopped += max(now.timeIntervalSince(ended), 0)
        (endedAt, pausedAt) = (nil, nil)
    }

    /// Un rato más, sin otro descanso.
    mutating func extend(by more: Int) {
        guard more > 0, let last = parts.indices.last else { return }
        let room = Self.lengths.upperBound - minutes
        guard room > 0 else { return }
        if parts[last].isBreak { parts.append(Part(minutes: min(more, room))) } else { parts[last].minutes += min(more, room) }
    }

    // MARK: Cómo se dice

    /// «45 minutos», «1 hora», «1 hora y 30 minutos».
    static func say(_ minutes: Int) -> String {
        func count(_ value: Int, _ unit: String) -> String { "\(value) \(unit)\(value == 1 ? "" : "s")" }
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return count(rest, "minuto") }
        return count(hours, "hora") + (rest == 0 ? "" : " y " + count(rest, "minuto"))
    }

    /// Lo que queda, como en un reloj: «24:31», «1:04:31».
    static func countdown(_ left: TimeInterval) -> String {
        let seconds = Int(max(left, 0).rounded(.up)), hours = seconds / 3600
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, seconds / 60 % 60, seconds % 60) : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    static func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    /// «las 17:45», «la 1:15».
    static func at(_ date: Date) -> String {
        let text = clock(date), hour = text.prefix(while: \.isNumber)
        return (hour == "1" || hour == "01" ? "la " : "las ") + text
    }

    /// Cierra la frase. Con reloj de 12 horas la hora ya acaba en punto: «a las 5:15 a. m.».
    static func closed(_ text: String) -> String { text.hasSuffix(".") ? text : text + "." }

    /// Los minutos que de verdad estuvo, para contarlos al final.
    var worked: Int { Int((elapsed(at: endedAt ?? startedAt) / 60).rounded()) }

    /// «Descanso de 5 minutos a las 17:20», «3 descansos de 5 minutos». Vacío si va de una vez.
    func restsLine(at now: Date) -> String? {
        let breaks = stretches(at: now).filter(\.isBreak)
        guard let first = breaks.first else { return nil }
        return breaks.count == 1 ? "un descanso de \(Self.rest) minutos a \(Self.at(first.start))" : "\(breaks.count) descansos de \(Self.rest) minutos"
    }

    // MARK: Los avisos

    struct Alert: Equatable {
        let at: Date
        let title: String
        let body: String
    }

    /// Uno al empezar cada descanso, otro al volver y el del final.
    func alerts(after now: Date) -> [Alert] {
        guard !isPaused, !isOver(at: now) else { return [] }
        let all = stretches(at: now)
        var alerts: [Alert] = []
        for (index, stretch) in all.enumerated() {
            if stretch.isBreak, stretch.start > now {
                let done = parts.prefix(index).reduce(0) { $0 + $1.minutes }
                alerts.append(Alert(at: stretch.start, title: "Descanso de \(Self.rest) minutos", body: Self.closed("Llevas \(done) de \(minutes) minutos. Seguimos a \(Self.at(stretch.end))")))
            }
            if stretch.isBreak, stretch.end > now {
                let left = parts.dropFirst(index + 1).reduce(0) { $0 + $1.minutes }
                alerts.append(Alert(at: stretch.end, title: "Se acabó el descanso", body: "\(title == Self.untitled ? "" : "Seguimos con «\(title)». ")Te \([1, 60].contains(left) ? "queda" : "quedan") \(Self.say(left))."))
            }
        }
        if let end = all.last?.end, end > now {
            alerts.append(Alert(at: end, title: "Terminaste: \(Self.say(minutes))", body: [title == Self.untitled ? nil : "\(title).", progress ?? "Quedó en tu agenda de hoy."].compactMap { $0 }.joined(separator: " ")))
        }
        return alerts
    }
}

/// Lo que se le puede hacer a una sesión que ya empezó.
enum SessionStep: String {
    case pause, resume, finish, close
}

/// Los botones de la sesión en la pantalla de bloqueo. Focus los atiende sin abrirse.
struct SessionStepIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Cambiar la sesión de foco"
    static var isDiscoverable = false
    @Parameter(title: "Acción") var step: String
    @Parameter(title: "Sesión") var session: String

    init() {}
    init(_ step: SessionStep, of session: FocusSession) { self.step = step.rawValue; self.session = session.id.uuidString }

    func perform() async throws -> some IntentResult {
        #if !FOCUS_WIDGET_EXTENSION
        if let step = SessionStep(rawValue: step), let id = UUID(uuidString: session) { await FocusSessionCenter.shared.take(step, of: id) }
        #endif
        return .result()
    }
}

/// La sesión en la pantalla de bloqueo y en la Dynamic Island.
struct SessionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var session: FocusSession
        /// Lo que viene después en la agenda.
        var next: WidgetSnapshot.Event?
    }
    var owner: String
}
