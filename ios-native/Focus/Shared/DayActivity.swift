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
        /// El botón que aparece cuando llega la hora: «Ya las regué». Nada, si es algo que ocurre solo: una clase, una reunión.
        var done: String?
        /// Una tarea que vence, no algo que empieza.
        var isTask: Bool?
        /// Ya se marcó: se lee un momento y la tarjeta se va.
        var isMarked: Bool?
        /// Queda en otra parte: trae «Ir», que abre el camino.
        var isAway: Bool?
        /// Dejó libre la isla y espera en la pantalla de bloqueo. El iPhone ya no la vuelve a dibujar: solo dice lo que no envejece.
        var isStill: Bool?
        /// Lo que la persona pidió recordar en ese aviso, qué llevar o qué decirle a quien va a ver.
        var note: String?
    }
    /// El aviso al que reemplaza: llega a su hora, con sonido.
    struct Alert: Codable, Hashable {
        /// El identificador del aviso del iPhone que llegaría en su lugar.
        let request: String
        let at: Date
        /// Lo que dice, para cuando la persona le conteste.
        let text: String
    }
    var owner: String
    /// Nada, si solo acompaña en silencio a lo de ahora.
    var alert: Alert?
}

/// Tocar la tarjeta abre en Focus eso mismo. Su «Ir» abre el camino.
struct AlertLink: Equatable {
    let id: UUID
    let owner: String
    let isTask: Bool
    let isRoute: Bool

    init(id: UUID, owner: String, isTask: Bool = false, isRoute: Bool = false) { (self.id, self.owner, self.isTask, self.isRoute) = (id, owner, isTask, isRoute) }

    init?(_ url: URL) {
        guard url.scheme == "focus", url.host == "alert", let id = UUID(uuidString: url.lastPathComponent),
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems, let owner = items.first(where: { $0.name == "owner" })?.value else { return nil }
        self.init(id: id, owner: owner, isTask: items.contains { $0.name == "task" }, isRoute: items.contains { $0.name == "route" })
    }

    var url: URL {
        var parts = URLComponents()
        (parts.scheme, parts.host, parts.path) = ("focus", "alert", "/\(id.uuidString)")
        parts.queryItems = [URLQueryItem(name: "owner", value: owner)] + (isTask ? [URLQueryItem(name: "task", value: "1")] : []) + (isRoute ? [URLQueryItem(name: "route", value: "1")] : [])
        return parts.url ?? WidgetBridge.Link.today.url
    }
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

    /// Lo que no tiene término dice «Ahora» durante una hora. Es también cuándo se vuelve a dibujar.
    static let fresh: TimeInterval = 3600

    enum Phase: Equatable { case upcoming, ongoing, finished }

    static func phase(of event: WidgetSnapshot.Event, at date: Date, isStale: Bool = false) -> Phase {
        if date < event.start, !isStale { return .upcoming }
        // Se redibuja justo al terminar: ese segundo ya cuenta como terminado.
        guard let end = event.end else { return .ongoing }
        return date.addingTimeInterval(1) >= end ? .finished : .ongoing
    }

    static func staleDate(_ state: DayActivityAttributes.ContentState, now: Date) -> Date {
        now < state.now.start ? state.now.start : state.now.end ?? state.now.start.addingTimeInterval(fresh)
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

/// Lo que dice la tarjeta debajo del nombre, y lo que va a la derecha.
enum DayActivityText {
    typealias State = DayActivityAttributes.ContentState

    /// Cuánto espera en la pantalla de bloqueo, desde su hora, algo que no se ha marcado. El iPhone no deja más.
    static let rest: TimeInterval = 4 * 3600

    static func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    /// Sin «p. m.», para lo que es ahora: ya se sabe, y en una tarjeta angosta no cabía.
    static func hands(_ date: Date) -> String {
        let hour = clock(date), digits = hour.prefix { $0.isNumber || $0 == ":" }
        return digits.isEmpty ? hour : String(digits)
    }

    /// «las 11:00», «la 1:00 p. m.».
    private static func the(_ date: Date, isNow: Bool = false) -> String {
        let hour = isNow ? hands(date) : clock(date)
        return (hour.hasPrefix("1:") || hour.hasPrefix("01:") ? "la " : "las ") + hour
    }

    /// «Hoy», «Mañana», «El viernes».
    static func day(_ date: Date, from now: Date, _ calendar: Calendar) -> String {
        switch calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0 {
        case ...0: return "Hoy"
        case 1: return "Mañana"
        default: return weekday(date, calendar)
        }
    }

    /// La que espera en la pantalla de bloqueo se lee horas después: «Hoy» o «Mañana», solo si para entonces sigue siendo cierto.
    private static func lasts(_ now: Date, _ calendar: Calendar) -> Bool { calendar.isDate(now, inSameDayAs: now.addingTimeInterval(rest)) }

    private static func lasting(_ date: Date, from now: Date, _ calendar: Calendar) -> String {
        if lasts(now, calendar) { return "\(day(date, from: now, calendar)), \(clock(date))" }
        return calendar.isDate(date, inSameDayAs: now) ? "A \(the(date))" : "\(weekday(date, calendar)), \(clock(date))"
    }

    /// La hora, a la derecha y en su color, cuando no hay nada que contar ni que marcar todavía: falta más de una hora, o la tarjeta ya
    /// quedó quieta. «En 2 h» dejaría de ser cierto si nadie vuelve a dibujarla.
    static func besideHour(_ state: State, _ phase: DayActivityPlan.Phase, at now: Date) -> String? {
        guard state.isMarked != true, state.isTask != true else { return nil }
        // Quieta dura unas horas: el botón va solo si en ese rato llega su hora. «Ya llamé», el día antes, no calza.
        let left = state.now.start.timeIntervalSince(now)
        let isAlone = state.isStill == true ? state.done == nil || left > rest : phase == .upcoming && left > DayActivityPlan.ahead + 60
        return isAlone ? clock(state.now.start) : nil
    }

    /// Lleva «Ir»: todavía no empieza, y falta poco. El día antes no es hora de partir.
    static func canGo(_ state: State, _ phase: DayActivityPlan.Phase, at now: Date) -> Bool {
        state.isAway == true && state.isMarked != true && phase == .upcoming && state.now.start.timeIntervalSince(now) <= 3 * 3600
    }

    /// Qué llevar o qué recordar. Marcada o terminada, ya no hace falta.
    static func note(_ state: State, _ phase: DayActivityPlan.Phase) -> String? { state.isMarked == true || phase == .finished ? nil : state.note }

    /// Lo que se lee bajo el nombre. Sin la hora, si ya está a la derecha.
    static func detail(_ state: State, _ phase: DayActivityPlan.Phase, at now: Date, calendar: Calendar = .current) -> String {
        guard besideHour(state, phase, at: now) != nil else { return when(state, phase, at: now, calendar: calendar) }
        let start = state.now.start, day = state.isStill != true || lasts(now, calendar) ? day(start, from: now, calendar) : weekday(start, calendar)
        return state.before.map { "\(day) · \(DayMoment($0)?.isLeaving == true ? "salir" : "llegar") a \(the($0.start))" } ?? day
    }

    private static func weekday(_ date: Date, _ calendar: Calendar) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.wide)
        (style.calendar, style.timeZone) = (calendar, calendar.timeZone)
        return "El " + date.formatted(style).lowercased()
    }

    /// «En 9 min», «En 2 h», «En 1 h 20 min».
    static func left(until start: Date, from now: Date) -> String {
        "En " + span(until: start, from: now)
    }

    /// «9 min», «2 h», «1 h 20 min».
    static func span(until date: Date, from now: Date) -> String {
        let minutes = max(1, Int((date.timeIntervalSince(now) / 60).rounded(.up)))
        guard minutes >= 60 else { return "\(minutes) min" }
        return "\(minutes / 60) h" + (minutes % 60 == 0 ? "" : " \(minutes % 60) min")
    }

    /// «Hoy, 20:00» · «Ahora · 20:00» · «Ahora · hasta las 16:00» · «Terminó a las 16:00». Lo que hay que cumplir antes se lee al
    /// lado: «Hoy, 11:00 · llegar a las 10:45».
    static func when(_ state: State, _ phase: DayActivityPlan.Phase, at now: Date, calendar: Calendar = .current) -> String {
        let event = state.now, hour = clock(event.start)
        let isDue = state.isTask == true
        if state.isStill == true {
            let when = lasting(event.start, from: now, calendar)
            return isDue ? "Vence \(when.prefix(1).lowercased() + when.dropFirst())" : when
        }
        switch phase {
        case .upcoming:
            let when = "\(day(event.start, from: now, calendar)), \(hour)"
            if isDue { return "Vence \(when.prefix(1).lowercased() + when.dropFirst())" }
            return state.before.map { "\(when) · \(DayMoment($0)?.isLeaving == true ? "salir" : "llegar") a \(the($0.start))" } ?? when
        case .ongoing:
            // Se quedó esperando que la marquen: una hora después ya no es «ahora».
            if event.end == nil, now.timeIntervalSince(event.start) >= DayActivityPlan.fresh - 1 { return "\(isDue ? "Vencía" : "Era") a \(the(event.start))" }
            if isDue { return "Vence ahora · \(hands(event.start))" }
            return event.end.map { "Ahora · hasta \(the($0, isNow: true))" } ?? "Ahora · \(hands(event.start))"
        case .finished: return event.end.map { "Terminó a \(the($0))" } ?? "Terminó"
        }
    }
}
