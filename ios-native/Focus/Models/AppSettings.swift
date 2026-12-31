import Foundation

enum AppearancePreference: String, Codable, CaseIterable, Identifiable {
    case system
    case dark
    case light

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "Como el iPhone"
        case .dark: return "Oscuro"
        case .light: return "Claro"
        }
    }
}

enum NovaPersonality: String, Codable, CaseIterable, Identifiable {
    case focus
    case cercana
    case exigente
    case estrategica

    var id: String { rawValue }

    /// Un tono que esta versión no conoce no puede borrar el resto de los ajustes.
    init(from decoder: Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .focus
    }

    var displayName: String {
        switch self {
        case .focus: return "Directo"
        case .cercana: return "Cercano"
        case .exigente: return "Exigente"
        case .estrategica: return "Estratégico"
        }
    }

    var description: String {
        switch self {
        case .focus: return "Breve y al grano."
        case .cercana: return "Cálido, como alguien que te conoce."
        case .exigente: return "Firme. No te deja postergar."
        case .estrategica: return "Te dice por qué y qué va primero."
        }
    }

    /// Lo mismo, dicho en cada tono: así se elige oyendo y no por el nombre.
    var example: String {
        switch self {
        case .focus: return "Quedó pendiente estudiar. Hoy tienes libre a las 18:00."
        case .cercana: return "Uf, fue un día largo. ¿Y si estudias un ratito hoy a las 18:00?"
        case .exigente: return "Van dos días sin estudiar. Hoy a las 18:00, sin excusas. ¿Lo agendo?"
        case .estrategica: return "Estudia hoy a las 18:00: mañana tienes la tarde llena."
        }
    }
}

/// Cuánto escribe Focus sin que se lo pidan. Los recordatorios y las alarmas van aparte.
enum AssistantPace: Int, CaseIterable, Identifiable {
    case quiet, one, two, three

    var id: Int { rawValue }
    var label: String {
        switch self {
        case .quiet: return "Solo cuando le hablo"
        case .one: return "Hasta un mensaje al día"
        case .two: return "Hasta dos al día"
        case .three: return "Hasta tres al día"
        }
    }

    /// Lo mismo, contado desde afuera: lo que se lee en Ajustes sin entrar.
    var summary: String {
        switch self {
        case .quiet: return "Solo cuando le hablas"
        case .one: return "Hasta un mensaje al día"
        case .two: return "Hasta dos mensajes al día"
        case .three: return "Hasta tres mensajes al día"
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
        case .all: return "Todo"
        case .taskWindow: return "Ratos libres"
        case .tightAgenda: return "Días muy llenos"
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
    /// Avisos sobre su propio día, calculados en el iPhone. nil: encendidos; si la
    /// persona los apaga, queda en false.
    var proactiveAdviceEnabled: Bool?
    var proactiveAdviceOn: Bool { proactiveAdviceEnabled != false }
    var adviceTopic: AdviceTopic?
    /// Hilante escribe primero y deja propuestas. Opcional para conservar las
    /// preferencias guardadas por versiones anteriores; nil equivale a activado.
    var hilanteInitiativeEnabled: Bool?

    var adviceKinds: Set<ProactiveAdvice.Kind> { (adviceTopic ?? .all).kinds }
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

    /// Resumen de la mañana: un aviso al día con lo que ese día trae. nil: encendido,
    /// solo los días en que hay algo; si la persona lo apaga, queda en false.
    var morningSummaryEnabled: Bool?
    /// Hora del resumen, en minutos desde la medianoche. nil: media hora antes de lo
    /// primero que suele tener, o las 8:00.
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

    var morningSummaryOn: Bool { morningSummaryEnabled != false }

    /// Mirar en Salud cuánto durmió y si entrenó. nil: no.
    var usesHealth: Bool?

    /// Avisar a qué hora salir para llegar a tiempo. nil: todavía no se le ofreció; usa la
    /// ubicación, así que nunca se enciende solo.
    var leaveAlertsEnabled: Bool?
    var leaveAlertsOn: Bool { leaveAlertsEnabled == true }
    /// nil: en auto.
    var travelMode: TravelMode?
    /// Con qué app abre el camino a un lugar. nil: se le pregunta la primera vez.
    var routeApp: RouteApp?
    /// Lo que escucha para concentrarse. nil: nada.
    var focusMusic: FocusMusic?
    /// Lo de ahora en la pantalla de bloqueo y en la Dynamic Island. nil: encendido.
    var liveActivityEnabled: Bool?
    var liveActivityOn: Bool { liveActivityEnabled != false }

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
