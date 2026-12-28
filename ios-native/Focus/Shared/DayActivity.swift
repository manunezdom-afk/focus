import ActivityKit
import Foundation

// Este archivo se compila en la app y en la extensión de widgets.

/// Lo que se está haciendo ahora, en la pantalla de bloqueo y en la Dynamic Island: cuánto queda y qué sigue.
struct DayActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var now: WidgetSnapshot.Event
        var next: WidgetSnapshot.Event?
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

    /// Lo de ahora (o lo que empieza dentro de una hora) y lo primero que viene después de eso,
    /// para dejarlo programado. `events` viene sin recordatorios ni lo que ya se hizo. `quietUntil`: hasta esa hora la pantalla
    /// de bloqueo es de una sesión de foco.
    static func states(_ events: [WidgetSnapshot.Event], quietUntil: Date? = nil, now: Date) -> (live: DayActivityAttributes.ContentState?, later: DayActivityAttributes.ContentState?) {
        let agenda = events.filter { until($0) > now && until($0).timeIntervalSince($0.start) <= longest }
            .sorted { ($0.start, $0.id.uuidString) < ($1.start, $1.id.uuidString) }
        func state(_ event: WidgetSnapshot.Event) -> DayActivityAttributes.ContentState {
            .init(now: event, next: agenda.first { $0.id != event.id && $0.start >= max(event.start, now) && $0.start.timeIntervalSince(until(event)) < 12 * 3600 && $0.start > event.start })
        }
        if let quietUntil, quietUntil > now {
            return (nil, agenda.first { $0.start >= quietUntil && $0.start.timeIntervalSince(now) < 24 * 3600 }.map(state))
        }
        let started = agenda.last { $0.start <= now }
        // Lo que empieza dentro de otra cosa más larga (una reunión en la mañana de trabajo) toma su lugar media hora antes.
        let soon = agenda.first { $0.start > now }.flatMap { next in
            next.start.timeIntervalSince(now) <= (started == nil ? ahead : lead) && started.map({ next.start < until($0) }) != false ? next : nil
        }
        let live = soon ?? started
        let later = agenda.first { $0.start > max(now, live?.start ?? now) && $0.start.timeIntervalSince(now) < 24 * 3600 }
        return (live.map(state), later.map(state))
    }

    /// Cuándo aparece sola la que queda programada: media hora antes, sin ponerse encima de lo que termina justo antes ni de una sesión de foco.
    static func appears(_ later: DayActivityAttributes.ContentState, after live: DayActivityAttributes.ContentState?, quietUntil: Date? = nil) -> Date {
        let start = later.now.start
        return [live?.now.start, live.map { until($0.now) }, quietUntil].compactMap { $0 }.filter { $0 <= start }.reduce(start.addingTimeInterval(-lead), max)
    }

    /// Sin término conocido se cuenta una hora, igual que en Hoy.
    static func until(_ event: WidgetSnapshot.Event) -> Date { event.end ?? event.start.addingTimeInterval(3600) }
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
        case .upcoming: return "para empezar"
        case .ongoing: return event.end.map { "hasta \(the($0))" }
        case .finished: return nil
        }
    }
}
