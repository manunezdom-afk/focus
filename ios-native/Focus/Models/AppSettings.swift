import Foundation

enum AppearancePreference: String, Codable, CaseIterable, Identifiable {
    case system
    case dark
    case light

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "Sistema"
        case .dark: return "Oscuro"
        case .light: return "Claro"
        }
    }
}

enum NovaPersonality: String, Codable, CaseIterable, Identifiable {
    case focus
    case cercana
    case estrategica

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .focus: return "Focus"
        case .cercana: return "Cercana"
        case .estrategica: return "Estratégica"
        }
    }

    var description: String {
        switch self {
        case .focus: return "Directa y breve. Sin rodeos."
        case .cercana: return "Cálida y amable. Te acompaña."
        case .estrategica: return "Analítica. Te muestra el panorama."
        }
    }
}

enum PlanName: String, Codable, CaseIterable {
    case free
    case earlyAccess
    case pro

    var displayName: String {
        switch self {
        case .free: return "Free"
        case .earlyAccess: return "Early Access"
        case .pro: return "Pro"
        }
    }
}

enum AdviceTopic: String, Codable, CaseIterable {
    case all, taskWindow, tightAgenda

    var label: String {
        switch self {
        case .all: return "Ambos"
        case .taskWindow: return "Huecos para avanzar"
        case .tightAgenda: return "Compromisos seguidos"
        }
    }

    var kinds: Set<ProactiveAdvice.Kind> {
        switch self {
        case .all: return [.taskWindow, .tightAgenda]
        case .taskWindow: return [.taskWindow]
        case .tightAgenda: return [.tightAgenda]
        }
    }
}

/// Cuándo avisa una actividad a la que no se le eligió un aviso propio.
enum EventAlertStyle: String, Codable, CaseIterable, Identifiable {
    case beforeAndStart, start, onRequest

    var id: String { rawValue }
    /// Minutos antes del inicio.
    var offsets: [Int] {
        switch self {
        case .beforeAndStart: return [10, 0]
        case .start: return [0]
        case .onRequest: return []
        }
    }
    var label: String {
        switch self {
        case .beforeAndStart: return "10 minutos antes y a la hora"
        case .start: return "A la hora"
        case .onRequest: return "Solo si lo pido"
        }
    }
}

struct AppSettings: Codable, Hashable {
    var notificationsEnabled: Bool
    var dailySummaryEnabled: Bool
    var smartSuggestionsEnabled: Bool
    var remindersEnabled: Bool
    /// Consejos sobre su propio día, calculados en el iPhone. nil: encendidos; si la
    /// persona los apaga, queda en false.
    var proactiveAdviceEnabled: Bool?
    var proactiveAdviceOn: Bool { proactiveAdviceEnabled != false }
    var adviceTopic: AdviceTopic?
    var adviceInterest: EventSection?
    /// Hilante escribe primero y deja propuestas. Opcional para conservar las
    /// preferencias guardadas por versiones anteriores; nil equivale a activado.
    var hilanteInitiativeEnabled: Bool?

    var adviceKinds: Set<ProactiveAdvice.Kind> {
        let topics = (adviceTopic ?? .all).kinds
        return adviceInterest == nil ? topics : topics.union([.interest])
    }
    var appearance: AppearancePreference
    var novaPersonality: NovaPersonality
    var novaMemoryEnabled: Bool
    var novaVoiceEnabled: Bool
    var plan: PlanName
    var demoMode: Bool
    /// Mostrar eventos del calendario del iPhone (EventKit, read-only)
    /// dentro de Mi Día y Calendario. Optional a propósito: el JSON
    /// persistido antes de esta versión no tiene la key y un Bool no
    /// opcional haría fallar el decode completo → reset de settings.
    /// nil → false (ver `systemCalendarOn`).
    var showSystemCalendar: Bool?

    /// Lectura segura del flag del calendario del sistema.
    var systemCalendarOn: Bool { showSystemCalendar ?? false }

    /// nil: 10 minutos antes y a la hora.
    var eventAlertStyle: EventAlertStyle?
    var eventAlerts: EventAlertStyle { eventAlertStyle ?? .beforeAndStart }

    /// El asistente también conoce los eventos del iPhone. nil: todavía no se
    /// le ha preguntado; se envían a la IA, así que nunca se enciende solo.
    var assistantUsesCalendar: Bool?

    /// Cómo quiere la persona que Focus la llame. nil: todavía no lo dijo y
    /// se usa el nombre de pila de su cuenta; vacío: prefiere que no se use
    /// ningún nombre. Opcional para que los ajustes guardados sigan leyéndose.
    var preferredName: String?

    /// Resumen de la mañana: un aviso al día con lo que ese día trae.
    /// Opcional (nil: apagado) para que los ajustes guardados sigan leyéndose.
    var morningSummaryEnabled: Bool?
    /// Hora del resumen, en minutos desde la medianoche. nil: las 8:00.
    var morningSummaryMinutes: Int?

    /// Proponer lo que la persona suele hacer cada semana cuando falta en su
    /// agenda. Opcional (nil: encendido) para que los ajustes guardados sigan
    /// leyéndose.
    var habitProposalsEnabled: Bool?
    var habitProposalsOn: Bool { habitProposalsEnabled ?? true }

    /// Focus escribe durante el día con IA. Se enciende al dar el permiso de IA, que
    /// lo dice. nil: lo dio cuando la hoja prometía que venía apagado, y se le pregunta.
    var dayNotesEnabled: Bool?
    /// Cuántos mensajes al día, como máximo. nil: tres.
    var dayNotesPerDay: Int?
    var dayNotesLimit: Int { min(max(dayNotesPerDay ?? 3, DayNotePlanner.perDayRange.lowerBound), DayNotePlanner.perDayRange.upperBound) }

    var morningSummaryOn: Bool { morningSummaryEnabled == true }
    var morningSummaryTime: Int { MorningSummary.clamp(morningSummaryMinutes ?? MorningSummary.defaultMinutes) }

    static let defaults = AppSettings(
        notificationsEnabled: true,
        dailySummaryEnabled: true,
        smartSuggestionsEnabled: true,
        remindersEnabled: true,
        appearance: .system,
        novaPersonality: .focus,
        novaMemoryEnabled: true,
        novaVoiceEnabled: false,
        plan: .earlyAccess,
        demoMode: true
    )
}
