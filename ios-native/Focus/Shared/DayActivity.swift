import ActivityKit
import Foundation

// Este archivo se compila en la app y en la extensión de widgets.

/// Lo que se está haciendo ahora, en la pantalla de bloqueo y en la Dynamic Island: cuánto queda y qué sigue.
struct DayActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var now: WidgetSnapshot.Event
        var next: WidgetSnapshot.Event?
        /// «Llegar a la reunión», si hay que estar antes de que empiece. Las que puso una build anterior no lo traen.
        var before: WidgetSnapshot.Event?
    }
    var owner: String
}

/// Qué se muestra y cuándo hay que volver a dibujarlo. La vista solo se rehace sola una vez: al
/// llegar `staleDate`. Antes de empezar, esa vez es el comienzo; ya empezada, es el final.
enum DayActivityPlan {
    /// Con la app abierta aparece desde una hora antes.
    static let ahead: TimeInterval = 3600
    /// Sola, media hora antes. Aparecía al empezar, y entonces solo podía contar cuánto quedaba para el final.
    static let lead: TimeInterval = 1800
    /// Lo que dura más que esto (un viaje, un turno de noche) no es algo para mirar cada rato; y el iPhone la quita a las ocho horas.
    static let longest: TimeInterval = 8 * 3600

    enum Phase: Equatable { case upcoming, ongoing, finished }

    static func phase(of event: WidgetSnapshot.Event, at date: Date, isStale: Bool = false) -> Phase {
        if date < event.start, !isStale { return .upcoming }
        // Se redibuja justo al terminar: ese segundo ya cuenta como terminado.
        guard let end = event.end else { return .ongoing }
        return date.addingTimeInterval(1) >= end ? .finished : .ongoing
    }

    static func staleDate(_ state: DayActivityAttributes.ContentState, now: Date) -> Date {
        now < state.now.start ? state.now.start : state.now.end ?? state.now.start.addingTimeInterval(3600)
    }

    /// De qué es una llegada: «Llegar a la reunión», de la reunión; «Estar en el aeropuerto», del vuelo. El reloj cuenta hasta
    /// eso, que es lo que la persona quiere saber, y la llegada se lee debajo. `events` viene en orden.
    static func arrives(_ event: WidgetSnapshot.Event, among events: [WidgetSnapshot.Event]) -> WidgetSnapshot.Event? {
        guard let moment = DayMoment(event), !moment.standsAlone else { return nil }
        func first(within hours: Double, where fits: (WidgetSnapshot.Event) -> Bool = { _ in true }) -> WidgetSnapshot.Event? {
            events.first { $0.start > event.start && $0.start.timeIntervalSince(event.start) <= hours * 3600 && DayMoment($0) == nil && fits($0) }
        }
        // Al concierto o al aeropuerto se llega horas antes. Si hay que salir con tanto tiempo, lo que importa primero es salir.
        let named = moment.goal.flatMap { goal in first(within: moment.isLeaving ? 1 : 3) { DayMoment.subject($0.title) == goal } }
        return named ?? first(within: !moment.isLeaving && ["aeropuerto", "terminal", "estacion", "puerto"].contains(moment.goal) ? 3 : 1)
    }

    /// Lo de ahora (o lo que empieza dentro de una hora) y lo primero que viene después de eso,
    /// para dejarlo programado. `events` viene sin recordatorios ni lo que ya se hizo. `quietUntil`: hasta esa hora la pantalla
    /// de bloqueo es de una sesión de foco.
    static func states(_ events: [WidgetSnapshot.Event], quietUntil: Date? = nil, now: Date) -> (live: DayActivityAttributes.ContentState?, later: DayActivityAttributes.ContentState?) {
        let all = events.filter { until($0) > now && until($0).timeIntervalSince($0.start) <= longest }
            .sorted { ($0.start, $0.id.uuidString) < ($1.start, $1.id.uuidString) }
        var arrivals: [UUID: WidgetSnapshot.Event] = [:]
        let agenda = all.filter { event in
            guard let main = arrives(event, among: all) else { return true }
            // La primera que falta; si ya pasaron todas, la última: la cuenta hasta el vuelo sigue.
            if arrivals[main.id].map({ $0.start <= now }) ?? true { arrivals[main.id] = event }
            return false
        }
        /// Cuándo hay que estar: a la llegada, si la tiene.
        func due(_ event: WidgetSnapshot.Event) -> Date { arrivals[event.id]?.start ?? event.start }
        func state(_ event: WidgetSnapshot.Event) -> DayActivityAttributes.ContentState {
            .init(now: event, next: all.first { $0.id != event.id && $0.start >= max(event.start, now) && $0.start.timeIntervalSince(until(event)) < 12 * 3600 && $0.start > event.start },
                  before: arrivals[event.id].flatMap { $0.start > now ? $0 : nil })
        }
        if let quietUntil, quietUntil > now {
            return (nil, agenda.first { $0.start >= quietUntil && $0.start.timeIntervalSince(now) < 24 * 3600 }.map(state))
        }
        let started = agenda.last { $0.start <= now }
        // Lo que empieza dentro de otra cosa más larga (una reunión en la mañana de trabajo) toma su lugar media hora antes.
        let soon = agenda.first { $0.start > now }.flatMap { next in
            due(next).timeIntervalSince(now) <= (started == nil ? ahead : lead) && started.map({ due(next) < until($0) }) != false ? next : nil
        }
        let live = soon ?? started
        let later = agenda.first { $0.start > max(now, live?.start ?? now) && $0.start.timeIntervalSince(now) < 24 * 3600 }
        return (live.map(state), later.map(state))
    }

    /// Cuándo aparece sola la que queda programada: media hora antes, sin ponerse encima de lo que termina justo antes ni de una sesión de foco.
    static func appears(_ later: DayActivityAttributes.ContentState, after live: DayActivityAttributes.ContentState?, quietUntil: Date? = nil) -> Date {
        let start = later.now.start, due = later.before?.start ?? start
        return [live?.now.start, live.map { until($0.now) }.flatMap { $0 <= due ? $0 : nil }, quietUntil].compactMap { $0 }.filter { $0 <= start }
            .reduce(due.addingTimeInterval(-lead), max)
    }

    /// Sin término conocido se cuenta una hora, igual que en Hoy.
    static func until(_ event: WidgetSnapshot.Event) -> Date { event.end ?? event.start.addingTimeInterval(3600) }
}

/// «Llegar a la reunión», «Estar en el aeropuerto», «Salir de casa»: sin término, es una hora que hay que cumplir, no algo que empieza.
struct DayMoment: Equatable {
    /// «para llegar», «para salir», «para estar lista».
    let purpose: String
    let isLeaving: Bool
    /// La primera palabra que dice adónde o a qué: «reunion», «aeropuerto», «casa».
    let goal: String?
    /// «Salir a correr», «Salir con Ana», «Llegar a la casa»: no es el camino a lo que viene después.
    let standsAlone: Bool
    /// Solo una hora que cumplir. «Salir a correr», en cambio, es algo que se hace.
    var isJustAnHour: Bool { !(isLeaving && standsAlone) }

    init?(_ event: WidgetSnapshot.Event) { self.init(event.title, end: event.end) }

    /// `end`: el término que alguien eligió. Con uno, «Salir con Ana» es una actividad como cualquiera.
    init?(_ title: String, end: Date? = nil) {
        guard end == nil else { return nil }
        let words = Self.words(title), rest = Array(words.dropFirst()), verb = words.first ?? "", second = rest.first ?? ""
        switch verb {
        case "llegar", "presentarse": purpose = "para llegar"
        case "estar" where ["en", "ahi", "alla", "aca"].contains(second): purpose = "para llegar"
        case "estar" where second.hasPrefix("list"): purpose = "para estar \(second)"
        case "salir": purpose = "para salir"
        default: return nil
        }
        isLeaving = verb == "salir"
        goal = rest.first { $0.count > 3 && !["para", "hacia", "desde", "hasta", "antes", "temprano", "listo", "lista", "listos", "listas"].contains($0) }
        let leavesHome = isLeaving && second == "de", isErrand = isLeaving && second == "a" && rest.count > 1 && rest[1].hasSuffix("r")
        standsAlone = second == "con" || isErrand || goal == "casa" && !leavesHome
    }

    static func words(_ title: String) -> [String] {
        title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// De qué se trata: «reunion», en «Reunión en la oficina»; «dentista», en «Ir al dentista».
    static func subject(_ title: String) -> String? { words(title).first { $0.count > 3 } }
}

/// Lo que dice la tarjeta. Cada hora con su palabra: «restantes», a secas, se leía como lo que faltaba para empezar.
enum DayActivityText {
    static func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    /// «las 11:00», «la 1:00 p. m.».
    private static func the(_ date: Date) -> String {
        let hour = clock(date)
        return (hour.hasPrefix("1:") || hour.hasPrefix("01:") ? "la " : "las ") + hour
    }

    static func when(_ event: WidgetSnapshot.Event, _ phase: DayActivityPlan.Phase) -> String {
        if phase != .finished, DayMoment(event) != nil { return "A \(the(event.start))" }
        switch phase {
        case .upcoming: return "Empieza a \(the(event.start))"
        // Una hora mal anotada también se nota aquí.
        case .ongoing: return "Empezó a \(the(event.start))"
        case .finished: return event.end.map { "Terminó a \(the($0))" } ?? "Terminó"
        }
    }

    /// Hasta cuándo cuenta el reloj que va encima.
    static func counting(_ event: WidgetSnapshot.Event, _ phase: DayActivityPlan.Phase) -> String? {
        switch phase {
        case .upcoming: return DayMoment(event)?.purpose ?? "para empezar"
        case .ongoing: return event.end.map { "hasta \(the($0))" }
        case .finished: return nil
        }
    }
}
