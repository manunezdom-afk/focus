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

    /// Lo que contestaría a «Hoy no alcancé a hacer el informe», en este tono y con ese largo: es lo que se ve al elegir.
    func reply(_ length: ReplyLength) -> String {
        switch (self, length) {
        case (.focus, .short): return "Queda para mañana a las 9:00. ¿Lo agendo?"
        case (.focus, .normal): return "Mañana tienes libre de 9:00 a 10:30. ¿Lo agendo ahí?"
        case (.focus, .long): return "Mañana tienes libre de 9:00 a 10:30, antes de la reunión. En la tarde solo quedan ratos cortos, así que ese es el mejor momento. ¿Lo agendo ahí?"
        case (.cercana, .short): return "No pasa nada. ¿Lo dejo para mañana a las 9:00?"
        case (.cercana, .normal): return "No pasa nada, fue un día largo. Mañana tienes libre de 9:00 a 10:30. ¿Te lo dejo ahí?"
        case (.cercana, .long): return "No pasa nada: hoy tuviste tres cosas seguidas y no quedó espacio. Mañana tienes libre de 9:00 a 10:30, antes de la reunión, y así llegas sin ese pendiente encima. ¿Te lo dejo ahí?"
        case (.exigente, .short): return "Mañana a las 9:00, sin excusas. ¿Lo agendo?"
        case (.exigente, .normal): return "Van dos días. Mañana de 9:00 a 10:30 lo terminas. ¿Lo agendo?"
        case (.exigente, .long): return "Van dos días que lo corres. Mañana tienes libre de 9:00 a 10:30: parte por eso, antes de abrir el correo, y llegas a la reunión con el informe listo. En la tarde ya no hay un hueco así. ¿Lo agendo?"
        case (.estrategica, .short): return "Mañana a las 9:00: va primero. ¿Lo agendo?"
        case (.estrategica, .normal): return "Va primero: la reunión depende de eso. Mañana tienes libre de 9:00 a 10:30. ¿Lo agendo ahí?"
        case (.estrategica, .long): return "De lo que te queda, es lo que más pesa: la reunión depende de eso y los correos pueden esperar. Mañana tienes libre de 9:00 a 10:30; en la tarde solo quedan ratos cortos. ¿Lo agendo ahí y dejo los correos para después?"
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

/// Cuánto se extiende al contestar.
enum ReplyLength: String, Codable, CaseIterable, Identifiable {
    case short, normal, long

    var id: String { rawValue }

    /// Uno que esta versión no conoce no puede borrar el resto de los ajustes.
    init(from decoder: Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .normal
    }

    var label: String {
        switch self {
        case .short: return "Breve"
        case .normal: return "Normal"
        case .long: return "Con detalle"
        }
    }
}

/// Lo que la persona agregó con sus palabras sobre cómo le hablan. Las ideas se tocan para sumarlas o quitarlas.
enum OwnStyle {
    /// Lo mismo que lee el servidor (`OWN_STYLE_LIMIT`).
    static let limit = 120
    static let noEmoji = "Sin emojis", someEmoji = "Con un emoji a veces", formal = "Trátame de usted", informal = "Trátame de tú"
    static let ideas = ["Con humor", "Sin signos de exclamación", "Primero lo importante", someEmoji]
    private static let opposites = [[noEmoji, someEmoji], [formal, informal]]

    static func has(_ idea: String, in text: String) -> Bool { text.range(of: idea, options: [.caseInsensitive, .diacriticInsensitive]) != nil }

    /// La suma, y quita la que decía lo contrario. Nada, si ya no cabe.
    static func adding(_ idea: String, to text: String) -> String? {
        let other = opposites.first { $0.contains(idea) }?.first { $0 != idea }
        let before = other.map { has($0, in: text) ? toggling($0, in: text) : text } ?? text
        guard !has(idea, in: before) else { return before }
        let after = toggling(idea, in: before)
        return has(idea, in: after) ? after : nil
    }

    /// La suma al final, o la quita con la coma que la separaba. Si ya no cabe, queda como estaba.
    static func toggling(_ idea: String, in text: String) -> String {
        guard has(idea, in: text) else {
            let before = clean(text), added = before.isEmpty ? idea : before + ", " + idea.prefix(1).lowercased() + idea.dropFirst()
            return added.count <= limit ? added : text
        }
        let left = text.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .map { $0.replacingOccurrences(of: idea, with: "", options: [.caseInsensitive, .diacriticInsensitive]).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: ", ")
        return left.prefix(1).uppercased() + left.dropFirst()
    }

    static func clean(_ text: String) -> String {
        String(text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ","))).prefix(limit))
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
    /// Cuánto se extiende al contestar. nil: normal.
    var replyLength: ReplyLength?
    var replies: ReplyLength { replyLength ?? .normal }
    /// Cómo más quiere que le hablen, con sus palabras: «sin signos de exclamación». nil o vacío: nada más.
    var ownStyle: String?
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
    /// Entre qué horas puede escribirle. nil: según su ritmo, todos los días igual.
    var writingHours: WritingHours?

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
