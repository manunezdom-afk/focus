import SwiftUI
import Combine
import Foundation
import WidgetKit
import CryptoKit
import BackgroundTasks
import UserNotifications

/// Quick action que el usuario puede tocar en la pestaña Acciones de Nova.
/// Cubre el ciclo del día (planificar / agregar / revisar / cerrar) más el
/// flujo de calendario externo (importar / exportar — V1 informativo).
enum NovaQuickAction: String, CaseIterable, Identifiable {
    case organizar
    case crearTarea
    case crearEvento
    case revisarPendientes
    case prepararManana
    case cerrarDia
    case importarCalendario
    case exportarCalendario

    var id: String { rawValue }

    var label: String {
        switch self {
        case .organizar:          return "Organizar mi día"
        case .crearTarea:         return "Crear tarea"
        case .crearEvento:        return "Crear evento"
        case .revisarPendientes:  return "Revisar tareas"
        case .prepararManana:     return "Preparar mañana"
        case .cerrarDia:          return "Cerrar el día"
        case .importarCalendario: return "Importar calendario"
        case .exportarCalendario: return "Exportar calendario"
        }
    }

    var subtitle: String {
        switch self {
        case .organizar:          return "Acomodo bloques de hoy con tus prioridades."
        case .crearTarea:         return "Anoto una tarea con prioridad y categoría."
        case .crearEvento:        return "Agendo un bloque o reunión en tu día."
        case .revisarPendientes:  return "Repaso lo que quedó sin horario o decisión."
        case .prepararManana:     return "Reviso lo que viene y dejo el día armado."
        case .cerrarDia:          return "Reviso lo hecho y limpio lo que no resolviste."
        case .importarCalendario: return "Traer eventos de Google, Apple o un .ics."
        case .exportarCalendario: return "Sacar tu agenda como .ics o a otro calendario."
        }
    }

    var symbol: String {
        switch self {
        case .organizar:          return "sparkles"
        case .crearTarea:         return "checkmark.circle"
        case .crearEvento:        return "calendar.badge.plus"
        case .revisarPendientes:  return "tray.full"
        case .prepararManana:     return "moon.stars"
        case .cerrarDia:          return "checkmark.seal"
        case .importarCalendario: return "square.and.arrow.down"
        case .exportarCalendario: return "square.and.arrow.up"
        }
    }

    var userText: String { label }

    var novaReply: String {
        switch self {
        case .organizar:
            return "Cuéntame qué quieres priorizar y revisamos tu día juntos."
        case .crearTarea:
            return "Dime qué tarea quieres crear y la agendo con prioridad y categoría. Ej: \"Entregar TP de Programación el viernes\"."
        case .crearEvento:
            return "Cuéntame qué evento, qué día y a qué hora. Puedes decirme \"acuérdame 10 minutos antes\" si quieres aviso."
        case .revisarPendientes:
            return "Cuéntame qué tareas te están pesando hoy y las priorizamos."
        case .prepararManana:
            return "Cuéntame qué quieres dejar listo para mañana y armamos un plan corto."
        case .cerrarDia:
            return "Cuéntame cómo te fue hoy y revisamos qué dejar listo para mañana."
        case .importarCalendario:
            return "Puedo ayudarte a traer tus eventos desde Google Calendar, Apple Calendar o un archivo .ics. Cuando conectemos la integración, revisaré conflictos, tareas sin horario y bloques disponibles."
        case .exportarCalendario:
            return "Cuando conectemos la exportación, vas a poder mandar tu agenda como .ics o sincronizarla a Google/Apple Calendar. Por ahora solo guardamos local en tu iPhone."
        }
    }
}

// MARK: - Nova intents (estructurados, mock-friendly)

/// Hint de recurrencia detectada en el texto del usuario. Por ahora la app NO
/// soporta recurrencia nativa — solo se usa para que Nova responda con honestidad
/// ("la recurrencia queda para próxima versión") en vez de prometer y fallar.
enum RecurrenceHint: Hashable {
    case daily
    case weekly
    case weeklyOn(label: String)            // "los lunes", "los miércoles"
    case biweeklyOn(label: String)          // "lunes de por medio" / "cada 2 viernes"
    case everyNDays(n: Int)                 // "día por medio" → 2, "cada 3 días" → 3
    case weekdays                           // "de lunes a viernes" / "días hábiles"
    case multiWeekday(weekdays: [Int], label: String)  // "miércoles y viernes" → [4, 6]
    case monthly
    case unspecified                        // "recurrente" sin frecuencia explícita

    var label: String {
        switch self {
        case .daily:                          return "todos los días"
        case .weekly:                         return "cada semana"
        case .weeklyOn(let label):            return "todos \(label)"
        case .biweeklyOn(let label):          return label
        case .everyNDays(let n):              return n == 2 ? "día por medio" : "cada \(n) días"
        case .weekdays:                       return "de lunes a viernes"
        case .multiWeekday(_, let label):     return label
        case .monthly:                        return "cada mes"
        case .unspecified:                    return "recurrente"
        }
    }

    /// Lo mismo, como lo guarda Focus.
    func every(from first: Date, calendar: Calendar = .current) -> RepeatRule.Every {
        let day = calendar.component(.weekday, from: first)
        switch self {
        case .daily: return .everyDay
        case .weekly, .weeklyOn, .unspecified: return .weekdays([day], weeks: 1)
        case .biweeklyOn: return .weekdays([day], weeks: 2)
        case .everyNDays(let n): return .days(max(1, min(n, 90)))
        case .weekdays: return .workdays
        case .multiWeekday(let list, _): return .weekdays(Set(list).sorted(), weeks: 1)
        case .monthly: return .month(day: calendar.component(.day, from: first), every: 1)
        }
    }
}

/// Lo que Nova entendió del mensaje del usuario. La interpretación es local
/// (sin IA real); cuando se conecte el backend, este enum se mantiene y solo
/// cambia el parser.
enum NovaIntent: Hashable {
    /// Crear tarea con título, opcional fecha límite, opcional recurrencia,
    /// opcional flag "acuérdame".
    case createTask(title: String, dueDate: Date?, recurrence: RecurrenceHint?, wantsReminder: Bool)
    /// Crear evento. `when` es opcional — si no lo extrajimos, Nova pide
    /// aclaración. `section` también opcional con default `.reunion`.
    /// `endTime` es no-nil solo cuando el usuario dio hora-fin explícita
    /// ("de 3 a 4", "hasta las 4", "por 1h"). Si es nil, el evento se
    /// muestra como punto en el tiempo.
    /// `recurrence` no-nil → caller expande N instancias locales (weekly →
    /// 8 semanas, daily → 14 días, monthly → 3 meses). Hint del parser para
    /// frases tipo "todos los lunes a las 5 clase de lenguaje".
    case createEvent(
        title: String,
        when: Date?,
        endTime: Date?,
        location: String?,
        section: EventSection?,
        wantsReminder: Bool,
        recurrence: RecurrenceHint? = nil,
        // Offset/nota de aviso PRE-EXTRAÍDOS del SEGMENTO de este evento
        // (no del userText completo). Clave para multi-evento: "gym a las 7
        // acuérdame 30 antes y reunión a las 9 acuérdame 1 hora antes" debe
        // dar 30 al gym y 60 a la reunión. `parseAll` los inyecta por
        // segmento; nil → el caller extrae del userText (single-intent).
        reminderOffset: Int? = nil,
        reminderNote: String? = nil
    )
    /// Corregir el último ítem creado (evento o tarea). Resuelto desde
    /// `NovaContext.lastEventId` / `lastTaskId`.
    case correctLastEvent(modifier: EventCorrection)
    /// Convertir el último evento en tarea (mismo título, sin hora).
    case convertLastToTask
    /// Borrar el último ítem creado (evento o tarea).
    case deleteLastItem
    /// Borrar un evento existente identificado por título aproximado. Ej:
    /// "borra lo de estudiar comunicación" / "elimina fútbol". El caller
    /// (`applyLocalNovaIntent`) resuelve el evento usando
    /// `findEventByApproxTitle`.
    case deleteEventByActivity(activity: String)
    /// Cambiar la hora de un evento existente por título aproximado. Ej:
    /// "mueve fútbol a las 5" / "cambia clase de arte a las 11".
    case rescheduleEventByActivity(activity: String, hour: Int, minute: Int)
    /// Agregar / cambiar la alerta de un evento existente sin crear uno nuevo.
    /// Ej: "ponle recordatorio media hora antes al fútbol" /
    /// "el recordatorio del fútbol es 30 min antes" /
    /// "agrégale aviso 1 hora antes a la reunión".
    /// `applyLocalNovaIntent` resuelve el evento con `findEventByApproxTitle`
    /// y actualiza `reminderOffsets` reemplazando cualquier alerta previa.
    case attachReminderToEvent(activity: String, offsetMinutes: Int, note: String?)
    /// Propuesta de plan de acción desde texto largo. El usuario pegó una
    /// lista de varias responsabilidades (ej. "Acciones tuyas: 1. Hablar
    /// con... 2. Revisar... 3. Enviar..."). Nova NO ejecuta — guarda la
    /// propuesta en `pendingActionPlan` y devuelve un resumen humano. El
    /// siguiente turno con "sí, agrégalo" / "dale" dispara
    /// `.confirmActionPlan` que crea las tareas reales.
    case proposeActionPlan(actions: [ProposedTaskAction])
    /// Usuario aceptó la propuesta del turno anterior (almacenada en
    /// `pendingActionPlan`). Crea N tareas con notas + subtasks + prioridad.
    case confirmActionPlan
    /// Anotar una corrección sobre una tarea existente. Ej: "la planilla
    /// no era para profesores, era para Juan". El handler busca la tarea
    /// con `subject` (fuzzy match) y agrega/actualiza la nota con la
    /// corrección. Sin modificar el título visible (que ya está OK).
    case annotateTaskCorrection(subject: String, correctionNote: String)
    /// Anotar una dependencia entre dos cosas: "antes de mandar el correo
    /// necesito la planilla". El handler busca ambas tareas (fuzzy) y
    /// agrega una nota explicando el orden. No reordena automáticamente.
    case annotateDependency(prerequisite: String, dependent: String)
    /// Organizar el día → genera sugerencias en la Bandeja.
    case organizeDay
    /// Revisar tareas pendientes → resumen inline.
    case reviewPending
    /// Vista general del día: eventos del timeline + tareas pendientes.
    /// Se activa con "¿qué tengo hoy?" / "¿qué sigue?".
    case reviewToday
    /// Pregunta sobre cómo borrar ejemplos demo.
    case askAboutDemo
    /// Saludo / acuse simple. La respuesta es variada (no siempre la misma).
    case smallTalk(reply: String)
    /// Texto no entendible — pedimos una aclaración con razón específica.
    case clarify(reason: ClarifyReason)

    enum ClarifyReason: Hashable {
        case taskNeedsTitle
        case eventNeedsTitle
        case eventNeedsTime(title: String, partialDate: Date)
        case eventNeedsDateTime(title: String)
        case noContext                  // "agéndalo" sin contexto previo
        case unclear
    }
}

/// Modificador para `correctLastEvent`. Soporta cambios sin re-crear el ítem.
enum EventCorrection: Hashable {
    case shiftDays(offset: Int)            // "no, mañana" → +1; "no, ayer" → -1
    case setTime(hour: Int, minute: Int)   // "cámbialo a las 18"
    case setLocation(String)               // "en sala H013"
    case setTitle(String)                  // "era con Pedro" → cambia título
}

// MARK: - Contexto de sesión de Nova (memoria corta)

/// Evento que estuvo en discusión recientemente. Forma parte de
/// `NovaContext.discussedEvents` para resolver referencias implícitas.
///
/// Ejemplo de uso (user spec 2026-05-15):
///   Turno 1: "tengo partido el sábado tipo 3" → discussedEvents = [Partido].
///   Turno 2: "acuérdame 20 min antes de echar las zapatillas a la mochila"
///     → Sin match exacto del activity contra eventos. Pero discussedEvents[0]
///       es Partido (recién hablamos de eso) → anclar reminder a Partido
///       con note "Echar las zapatillas a la mochila". NO preguntar
///       "¿a qué evento?" — es obvio dado el contexto.
struct DiscussedEvent: Equatable, Hashable {
    let eventId: UUID
    let title: String
    /// Cuándo fue la última vez que el user habló de este evento (creó,
    /// editó o lo mencionó por título/fuzzy match).
    let mentionedAt: Date

    /// Tiempo de vida del topic focus: 30 minutos sin mención. Después
    /// asumimos que el user cambió de tema y limpiamos.
    var isFresh: Bool {
        Date().timeIntervalSince(mentionedAt) < 30 * 60
    }
}

/// Propuesta de tarea generada al extraer un plan de acción desde texto
/// largo. NO se aplica directamente — se muestra al usuario como
/// resumen y se aplica solo si confirma con "sí, agrégalo".
///
/// Diseño: el título es el visible en la lista de tareas y debe ser
/// DISCRETO (sin exponer detalles médicos sensibles). Las notas guardan
/// el detalle original. Las subtasks expanden pasos concretos.
struct ProposedTaskAction: Equatable, Hashable {
    var title: String
    var notes: String?
    var priority: TaskPriority
    var category: TaskCategory
    var subtasks: [String]
}

/// Memoria local de la última interacción con Nova. Permite resolver
/// referencias tipo "agéndalo como tarea recurrente" — "lo" remite al título
/// más reciente. NO se persiste en disco: vive solo en RAM durante la sesión.
struct NovaContext: Equatable {
    var lastInputText: String?
    var lastTitle: String?
    var lastDate: Date?
    var lastLocation: String?
    var lastSection: EventSection?
    var lastIntentKind: Kind?
    var lastEventId: UUID?
    var lastTaskId: UUID?
    /// Aclaración pendiente cuando Nova preguntó algo y la acción NO se llegó
    /// a ejecutar. El siguiente turno corto (ej. "a las 20", "en 20 minutos",
    /// "sí", "mañana") puede usarlo para completar la acción sin que el
    /// usuario tenga que repetir título/contexto. Auto-expira a los 10 min.
    var pendingClarification: PendingClarification?
    /// Eventos discutidos recientemente, ordenados por recencia (más
    /// reciente primero). Max 5 entradas. Permite que reminders y
    /// referencias ambiguas se resuelvan al evento "en foco" sin
    /// preguntarle al user a qué evento se refiere.
    ///
    /// Se promueven (movidos al frente) cuando el user CREA, EDITA o
    /// MENCIONA un evento (por título fuzzy match). Auto-expira por
    /// item después de 30 min sin actividad.
    var discussedEvents: [DiscussedEvent] = []
    /// Plan de acción propuesto pero NO confirmado. Lo guardamos cuando
    /// Nova detecta texto largo con varias acciones y le pregunta al
    /// usuario si quiere convertirlas en tareas. Una respuesta afirmativa
    /// corta ("sí, agrégalo", "dale", "agrégalas") en el siguiente turno
    /// lo ejecuta. Expira por contexto (10 min) o cuando el usuario cambia
    /// claramente de tema.
    var pendingActionPlan: [ProposedTaskAction]?
    var updatedAt: Date = Date()

    enum Kind: Hashable {
        case task
        case event
    }

    var isFresh: Bool {
        // Contexto válido por 10 minutos. Después se trata como "sin contexto".
        Date().timeIntervalSince(updatedAt) < 600
    }

    /// Helper: pending solo es "vivo" si existe, no expiró y el contexto
    /// general es fresco. Lo usamos para decidir si resolver follow-ups.
    var pendingIsActive: Bool {
        guard let p = pendingClarification else { return false }
        return Date() < p.expiresAt && isFresh
    }

    /// Eventos discutidos NO expirados, ordenados por recencia.
    var freshDiscussedEvents: [DiscussedEvent] {
        discussedEvents.filter { $0.isFresh }
    }

    /// El evento más recientemente discutido (si está vivo). Punto de
    /// entrada principal para resolución implícita de reminders.
    var topicEvent: DiscussedEvent? {
        freshDiscussedEvents.first
    }
}

/// Aclaración pendiente: Nova preguntó algo y la acción no se ejecutó.
/// Persiste durante 10 minutos para que el usuario pueda responder corto
/// y completar la acción.
///
/// Ejemplo:
///   Usuario: "tengo parcial el jueves"
///   Nova:    "¿A qué hora?"  → save PendingClarification(kind=.event,
///            proposedTitle="Parcial", proposedDate=jueves,
///            missingFields=[.time])
///   Usuario: "a las 3"      → parse detecta pending, completa con time=15:00.
struct PendingClarification: Equatable {
    /// Mensaje original que originó la aclaración.
    var originalInput: String
    /// Tipo de acción que Nova quería crear (en su mejor interpretación).
    var kind: Kind
    /// Título limpio listo para usar (si Nova ya lo había extraído).
    var proposedTitle: String?
    /// Fecha tentativa (puede ser solo el día si falta la hora).
    var proposedDate: Date?
    /// Sección detectada por keywords del texto original.
    var proposedSection: EventSection?
    /// Ubicación si Nova la había extraído.
    var proposedLocation: String?
    /// `true` cuando el usuario dijo "acuérdame/recuérdame": la acción
    /// completada debe ser un recordatorio puntual, no un evento con rango.
    var wantsReminder: Bool
    /// Lista de campos que faltan completar para ejecutar la acción.
    var missingFields: Set<MissingField>
    /// La pregunta exacta que Nova hizo. Útil para debugging y UI.
    var questionAsked: String?
    /// Surface que originó la aclaración (inline Mi Día o chat).
    var source: Source
    /// Cuándo se creó.
    var createdAt: Date
    /// Auto-expiración: 10 minutos después de createdAt.
    var expiresAt: Date

    enum Kind: String, Hashable {
        case event
        case task
        case reminder
        /// Indeterminado: pedimos al usuario que aclare entre evento o tarea.
        case ambiguous
    }

    enum MissingField: String, Hashable {
        case title
        case date
        case time
        case duration
        case targetItem
        case actionType
    }

    enum Source: String, Hashable {
        case inlineMiDia
        case novaChat
    }

    init(
        originalInput: String,
        kind: Kind,
        proposedTitle: String? = nil,
        proposedDate: Date? = nil,
        proposedSection: EventSection? = nil,
        proposedLocation: String? = nil,
        wantsReminder: Bool = false,
        missingFields: Set<MissingField> = [],
        questionAsked: String? = nil,
        source: Source = .inlineMiDia,
        createdAt: Date = Date(),
        expiresAt: Date? = nil
    ) {
        self.originalInput = originalInput
        self.kind = kind
        self.proposedTitle = proposedTitle
        self.proposedDate = proposedDate
        self.proposedSection = proposedSection
        self.proposedLocation = proposedLocation
        self.wantsReminder = wantsReminder
        self.missingFields = missingFields
        self.questionAsked = questionAsked
        self.source = source
        self.createdAt = createdAt
        self.expiresAt = expiresAt ?? createdAt.addingTimeInterval(600)
    }
}

/// Responde a texto libre. Tiene 2 caras:
/// - `parse(_:context:)` → `NovaIntent` estructurado (para Mi Día inline).
/// - `reply(to:)` → string variado para el chat completo.
///
/// Reglas de parsing en español natural (sin IA real):
/// - **Verbos de tarea** (explícitos): "tengo que", "recordarme", "recuérdame",
///   "comprar", "llamar", "responder", "estudiar X" (sin contexto de hora),
///   "preparar", "revisar", "crea tarea", "anota".
/// - **Verbos de evento**: "agenda", "agéndame", "agéndalo", "salir a",
///   "ir a", "buscar a", "juntarme con", "reunión con", "tengo clase",
///   "tengo prueba", "tengo parcial", "clase de", "tengo evento".
/// - **Tiempo**: "hoy" / "mañana" / "pasado mañana" / día de la semana /
///   "esta tarde" / "esta noche".
/// - **Hora**: "a las HH(:MM)", "HH:MM" suelto, **"tipo N"** (colloquial,
///   default PM 13–18h para N=1–6, etc.), "HHam/pm".
/// - **Lugar**: " en <X>" al final del texto.
/// - **Sección**: heurística por palabras (parcial → estudio, buscar →
///   personal, reunión → reunión, gym → descanso, etc.).
/// - **Recurrencia**: "todos los X", "cada semana", "diario" → `RecurrenceHint`.
/// - **Contexto**: si el texto arranca con "agéndalo"/"y X"/etc. y hay un
///   `NovaContext` reciente, completamos campos faltantes (título, fecha) con
///   los del último intent.
enum NovaResponder {

    // MARK: - Reloj de referencia (test seam)

    #if DEBUG
    /// Reloj inyectable SOLO para tests. nil = usa `Date()` real. La
    /// resolución AM/PM de horas ambiguas (1..12 sin am/pm) mira la hora
    /// ACTUAL (night-context ≥19h, future-first "hoy"), así que correr las
    /// suites en la tarde flipaba horas a PM y las volvía flaky. Fijar este
    /// reloj a una hora de mañana las hace deterministas. Resetear tras usar.
    nonisolated(unsafe) static var testReferenceDate: Date?
    /// QA: como si Focus siguiera abierto desde ayer, hasta que se sale y se vuelve.
    nonisolated(unsafe) static var testDelay: TimeInterval = CommandLine.arguments.contains("--since-yesterday") ? -86_400 : 0
    nonisolated(unsafe) static var testTimeZone: TimeZone?
    #endif

    /// Hora "ahora" para toda resolución de fecha/hora del parser. En
    /// producción es `Date()`; en tests DEBUG puede fijarse vía
    /// `testReferenceDate` para eliminar la dependencia del reloj del
    /// simulador. Producción RELEASE nunca ve el override.
    static var referenceNow: Date {
        #if DEBUG
        return (testReferenceDate ?? Date()).addingTimeInterval(testDelay)
        #else
        return Date()
        #endif
    }

    static var referenceCalendar: Calendar {
        #if DEBUG
        return NovaTimeFormatter.calendar(timezone: testTimeZone ?? .current)
        #else
        return NovaTimeFormatter.calendar()
        #endif
    }

    // MARK: Public API

    /// Detecta si una frase parece tener MÚLTIPLES acciones que el parser
    /// local NO puede separar con confianza.
    ///
    /// El parser local maneja bien:
    ///   - conectores explícitos ("y luego", "luego", "después")
    ///   - " y " cuando AMBOS lados tienen una hora numérica
    ///
    /// Pero falla con:
    ///   - números en palabras ("en una hora", "en dos horas")
    ///   - cláusulas separadas por comas en vez de conectores
    ///   - referencias temporales borrosas ("más o menos a las 12")
    ///   - 3+ acciones encadenadas en una sola oración
    ///
    /// Para esos casos preferimos forzar el backend (IA fuerte). Si el
    /// backend está caído, mostramos pregunta humana — NO ejecutamos el
    /// parser local, que acabaría creando UN evento con título sucio y
    /// hora arbitraria (caso reportado por el usuario el 2026-05-12:
    /// "en una hora más voy a jugar fútbol, en dos horas más tengo que
    /// volver y más o menos a las 12 me tengo que acostar" terminaba como
    /// "Voy a ir a jugar fútbol — 12:00").
    ///
    /// Heurística amplia: prefiere falsos positivos (mandar al backend de
    /// más) sobre falsos negativos (crear basura).
    static func isLikelyMultiAction(_ text: String) -> Bool {
        let lower = text.lowercased()

        // 0) Defensa: si el texto matchea el patrón "evento + reminder
        //    absoluto" ("tengo clase a las 1:30 acuérdame a las 12:50",
        //    "ducharme a las 10 acuérdame a las 9:50"), NO es complejo —
        //    es UN evento con UN aviso. El caller ya lo atajará localmente
        //    vía `tryReminderAbsoluteFlow`, pero esta defensa garantiza
        //    que NUNCA se marque como multi-acción aunque tenga dos horas.
        if extractReminderAbsoluteIntent(from: text) != nil { return false }

        // 1) Conectores fuertes ya son señal clara de múltiples acciones.
        let strongHints = [
            " y luego ", " y después ", " y despues ",
            " luego ", " después de eso ", " despues de eso ",
            " después ", " despues ",
            " también ", " tambien ",
            " además ", " ademas ",
            " más tarde ", " mas tarde ",
            // Evento + recordatorio en la misma frase (beta-12, caso real).
            // Espejo del backend `detectComplexInput` — sin esto el cliente
            // no marca como multi y el fallback local arma un solo evento.
            " y recuérdame ", " y recuerdame ", " y recordame ",
            " y acuérdame ", " y acuerdame ", " y acordame ",
            " y avísame ", " y avisame ",
            " y que no se me olvide ", " y que no se olvide ",
            " y no te olvides ", " y no olvides ", " y no me dejes olvidar ",
            " y ponme ", " y ponle "
        ]
        for hint in strongHints where lower.contains(hint) { return true }

        // 1b) Coexistencia evento + recordatorio SIN conector "y". Espejo de
        //     la regla 1b del backend. Si la frase tiene un verbo de evento
        //     ("tengo", "voy a", "agéndame", "ponme") Y un trigger de
        //     recordatorio en posiciones separadas (≥12 chars de distancia
        //     entre uno y otro), son dos cláusulas distintas. La distancia
        //     12 es proxy de "no es la misma cláusula": "recuérdame llamar
        //     a mamá" tiene trigger al inicio y nada de evento → no matchea
        //     porque eventVerbRe no encuentra "tengo/voy a".
        let reminderPattern = #"\b(recu[eé]rdame|acu[eé]rdame|acordame|av[ií]same|recordame)\b"#
        let eventVerbPattern = #"\b(tengo|tenemos|agenda|agendame|ag[eé]ndame|agendarme|ponme|ponle|crea|cr[eé]ame|me\s+toca|tengo\s+que|voy\s+a)\b"#
        if let rRe = try? NSRegularExpression(pattern: reminderPattern, options: [.caseInsensitive]),
           let eRe = try? NSRegularExpression(pattern: eventVerbPattern, options: [.caseInsensitive]) {
            let fullRange = NSRange(location: 0, length: (lower as NSString).length)
            if let rMatch = rRe.firstMatch(in: lower, options: [], range: fullRange),
               let eMatch = eRe.firstMatch(in: lower, options: [], range: fullRange) {
                let distance = abs(rMatch.range.location - eMatch.range.location)
                if distance > 12 { return true }
            }
        }

        // 2) Contar marcadores temporales. ≥2 hits → casi seguro multi.
        // Soporta números EN PALABRAS (una/dos/tres) que el hour pattern
        // del parser local no maneja en `applySmartYSplit`.
        let timePatterns: [String] = [
            // "en N min/horas" — N en palabra o dígito
            #"\ben\s+(una|un|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|media|\d{1,3})\s*(min|minutos?|h|hs|hrs?|horas?)\b"#,
            // "a la(s) N" / "a la N" — dígito
            #"\ba la(s)?\s+\d{1,2}(:\d{2})?\b"#,
            // "a la(s) N" — palabra
            #"\ba la(s)?\s+(una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)\b"#,
            // "tipo N" / "tipo las N"
            #"\btipo\s+(la(s)?\s+)?\d{1,2}(:\d{2})?\b"#,
            // HH:MM standalone
            #"(?<!\d)\d{1,2}:\d{2}(?!\d)"#
        ]
        var timeHits = 0
        let ns = lower as NSString
        let range = NSRange(location: 0, length: ns.length)
        for pattern in timePatterns {
            guard let re = try? NSRegularExpression(
                pattern: pattern, options: [.caseInsensitive]
            ) else { continue }
            timeHits += re.numberOfMatches(in: lower, options: [], range: range)
            if timeHits >= 2 { return true }
        }

        // 3) Comas con verbo+tiempo en cada cláusula. Heurística simple:
        // 1+ coma + al menos 1 marcador temporal + texto largo.
        if text.count >= 70, text.contains(","), timeHits >= 1 {
            return true
        }

        // 4) Texto muy largo + alguna conjunción → probable múltiple.
        if text.count >= 120 && (lower.contains(" y ") || lower.contains(",")) {
            return true
        }

        return false
    }

    // MARK: - Reminder attach (asociar aviso a evento existente)

    /// Resultado de detectar la intención "agregame un aviso N minutos antes
    /// de [evento existente]". `activity` es el texto crudo después de
    /// "antes de" — luego se busca un evento por título aproximado.
    struct ReminderAttachIntent {
        let offsetMinutes: Int
        let activity: String
    }

    /// Detecta el patrón "acuérdame/recuérdame/avísame N min antes de X".
    /// Devuelve `(offset, activity)` si matchea, nil en caso contrario.
    ///
    /// Esto NO crea un evento — solo extrae la intención. El caller decide
    /// si encuentra el evento existente (entonces hace edit) o pide
    /// confirmación al usuario.
    static func extractReminderAttachIntent(from text: String) -> ReminderAttachIntent? {
        let lower = text.lowercased()
        // 1. Trigger de recordatorio — incluimos también las formas
        //    "ponle/ponme/agrégale/agregale + recordatorio" porque son
        //    expresiones equivalentes que el usuario usa naturalmente.
        //    Sin esto "Ponle recordatorio media hora antes al fútbol"
        //    no matcheaba el flujo de attach-reminder y caía a parser
        //    genérico (que creaba evento nuevo o pedía aclaración).
        let hasTrigger = matchesAny(lower, [
            "acuérdame", "acuerdame", "acordame",
            "recuérdame", "recuerdame", "recordame",
            "avísame", "avisame",
            "ponle recordatorio", "ponme recordatorio",
            "agrégale recordatorio", "agregale recordatorio",
            "agrégame recordatorio", "agregame recordatorio",
            "ponle aviso", "ponme aviso", "agrégale aviso", "agregale aviso",
        ])
        guard hasTrigger else { return nil }

        // 2. Cantidad de minutos/horas antes
        guard let offset = NovaActionNormalizer.extractReminderOffset(from: lower),
              offset > 0 else { return nil }

        // 3. Extraer "antes de X" — captura todo después de "antes de" hasta
        // el final del segmento (puntuación o fin).
        // Soporta "antes de", "antes del", "antes de la/el/los/las".
        // Pattern acepta "antes de(l) X" Y "antes al X" — el "al" es
        // contracción coloquial común ("antes al fútbol"). NO permitimos
        // "antes a X" suelto: eso colisiona con "antes a las 5" donde
        // "a las 5" sería capturado erróneamente. Solo "antes de" /
        // "antes del" / "antes al" son válidos.
        let activityPattern = #"\bantes (?:de(?:l)?|al)\s+(?:(?:la|el|los|las|mi|tu|su)\s+)?(.+?)\s*(?:$|[.,;!?]|\bpor favor\b)"#
        guard let regex = try? NSRegularExpression(
            pattern: activityPattern,
            options: [.caseInsensitive]
        ) else { return nil }
        let ns = lower as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: lower, options: [], range: range),
              match.numberOfRanges >= 2,
              match.range(at: 1).location != NSNotFound else { return nil }
        let activity = ns.substring(with: match.range(at: 1))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !activity.isEmpty else { return nil }
        return ReminderAttachIntent(offsetMinutes: offset, activity: activity)
    }

    /// Detecta un recordatorio relativo "N min/h antes" SIN evento nombrado
    /// ni hora absoluta — el follow-up natural tras crear un evento
    /// ("psicóloga mañana a las 4" → "acuérdame 25 min antes"). Devuelve solo
    /// el offset; el caller lo ancla al evento en foco (`topicEvent`).
    ///
    /// Devuelve nil si:
    ///  - no hay trigger de recordatorio + offset válido, o
    ///  - hay un "antes de X" explícito → eso lo maneja
    ///    `extractReminderAttachIntent` (que además extrae la nota).
    /// El guard contra `extractReminderAttachIntent` lo hace robusto al orden
    /// de llamada y fácil de testear en aislamiento.
    static func extractBareReminderOffset(from text: String) -> Int? {
        let lower = text.lowercased()
        let hasTrigger = matchesAny(lower, [
            "acuérdame", "acuerdame", "acordame",
            "recuérdame", "recuerdame", "recordame",
            "avísame", "avisame",
            "ponle recordatorio", "ponme recordatorio",
            "agrégale recordatorio", "agregale recordatorio",
            "agrégame recordatorio", "agregame recordatorio",
            "ponle aviso", "ponme aviso", "agrégale aviso", "agregale aviso",
        ])
        guard hasTrigger else { return nil }
        guard let offset = NovaActionNormalizer.extractReminderOffset(from: lower),
              offset > 0 else { return nil }
        // Si hay un "antes de X", lo maneja extractReminderAttachIntent.
        if extractReminderAttachIntent(from: text) != nil { return nil }
        return offset
    }

    /// Patrón "[evento] a las X, acuérdame a las Y" — el usuario describe
    /// UN bloque con su hora Y un aviso absoluto. Diferente de
    /// `extractReminderAttachIntent` que captura "N min antes de X".
    enum ReminderAbsoluteIntent {
        /// Frase del estilo "tengo clase a las 1:30 acuérdame a las 12:50".
        /// El caller crea un nuevo evento con `reminderOffsets` calculado.
        case newBlock(
            rawTitle: String,
            eventHour: Int, eventMinute: Int,
            reminderHour: Int, reminderMinute: Int
        )
        /// Frase del estilo "acuérdame a las 9:50 de ducharme" — solo hay
        /// trigger + tiempo absoluto + actividad. El caller hace fuzzy
        /// match contra eventos existentes.
        case attachByAbsolute(
            activity: String,
            reminderHour: Int, reminderMinute: Int
        )
    }

    /// Detecta los patrones de "reminder absoluto":
    /// A. "[evento] a las X(:M)[, y]? [trigger] a las Y(:M)" → newBlock
    /// B. "[trigger] a las Y(:M) (de|del|para) [evento]" → attachByAbsolute
    ///
    /// Devuelve nil si no es ninguno de los dos patrones. Importante: si
    /// la frase tiene MÁS de dos horas distintas o conectores fuertes de
    /// múltiples acciones ("luego", "después de eso"), no consideramos
    /// que sea un reminder-absoluto (más seguro caer al flujo normal).
    static func extractReminderAbsoluteIntent(from text: String) -> ReminderAbsoluteIntent? {
        let lower = text.lowercased()
        // 1. Debe haber un trigger explícito de recordatorio.
        let triggers = [
            "acuérdame", "acuerdame", "acordame",
            "recuérdame", "recuerdame", "recordame",
            "avísame", "avisame"
        ]
        var foundTrigger: String? = nil
        for t in triggers {
            if lower.range(of: t) != nil { foundTrigger = t; break }
        }
        guard let trigger = foundTrigger else { return nil }

        // GUARD (bug real 2026-06-13): si el usuario dio un offset RELATIVO
        // ("30 min antes", "una hora antes", "media hora antes"), el aviso NO
        // es absoluto — lo maneja el flujo normal (relativo y, en multi-evento,
        // por-segmento). Sin esto, "gym a las 7 acuérdame 30 min antes y
        // reunión a las 9 acuérdame una hora antes" se malinterpretaba como
        // UN evento@7 con aviso absoluto@9 (= ~10-11 h antes) y se perdía la
        // reunión. extractReminderOffset detecta el patrón relativo.
        if NovaActionNormalizer.extractReminderOffset(from: text) != nil { return nil }

        // GUARD: dos triggers de recordatorio (uno por evento) ⇒ multi-evento,
        // no un evento+aviso absoluto. Dejar al flujo multi-intent.
        let triggerHits = triggers.reduce(0) { acc, t in
            acc + (lower.components(separatedBy: t).count - 1)
        }
        if triggerHits >= 2 { return nil }

        // 2. Encontrar TODAS las menciones de hora en formato "a la(s) H(:M)".
        //    Solo dígitos por simplicidad — palabras se pueden agregar después
        //    si los testers lo piden.
        let hourPattern = #"\ba la?s?\s+(\d{1,2})(?::(\d{2}))?\b"#
        guard let regex = try? NSRegularExpression(pattern: hourPattern, options: [.caseInsensitive]) else {
            return nil
        }
        let ns = lower as NSString
        let allRange = NSRange(location: 0, length: ns.length)
        let matches = regex.matches(in: lower, options: [], range: allRange)
        guard !matches.isEmpty else { return nil }

        // Conectores fuertes que sugieren múltiples ACCIONES (no
        // evento+reminder). Si aparece uno, devolvemos nil y dejamos
        // que el flujo normal de multi-intent maneje.
        let strongMultiHints = [
            " y luego ", " luego ", " después de eso ", " despues de eso ",
            " también ", " además "
        ]
        for h in strongMultiHints where lower.contains(h) { return nil }

        // 3. Helper: parsea un match de hora a (h, m, locStart).
        //    locStart es la posición UTF16 del inicio del match en `lower`.
        func parse(_ m: NSTextCheckingResult) -> (h: Int, m: Int, locStart: Int, range: NSRange)? {
            guard m.numberOfRanges >= 2, m.range(at: 1).location != NSNotFound else {
                return nil
            }
            let hStr = ns.substring(with: m.range(at: 1))
            guard let h = Int(hStr) else { return nil }
            var mm = 0
            if m.numberOfRanges >= 3, m.range(at: 2).location != NSNotFound {
                let mStr = ns.substring(with: m.range(at: 2))
                mm = Int(mStr) ?? 0
            }
            guard h <= 23, mm <= 59 else { return nil }
            return (h, mm, m.range.location, m.range)
        }

        // Posición UTF16 del trigger en `lower` (consistente con NSRange).
        let triggerNSLoc = (lower as NSString).range(of: trigger).location
        guard triggerNSLoc != NSNotFound else { return nil }

        let parsedTimes = matches.compactMap(parse)
        guard !parsedTimes.isEmpty else { return nil }

        // 4. Separar tiempos ANTES del trigger (candidatos a event) y
        //    DESPUÉS (candidatos a reminder). En el patrón típico:
        //    "[evento] a las X TRIGGER a las Y" → X antes, Y después.
        //    Para "TRIGGER a las Y de [evento]" → solo Y después.
        let timesBefore = parsedTimes.filter { $0.locStart < triggerNSLoc }
        let timesAfter  = parsedTimes.filter { $0.locStart >= triggerNSLoc }

        // 5. Reminder = primer tiempo DESPUÉS del trigger.
        guard let reminder = timesAfter.first else { return nil }
        // Demasiados tiempos después → ambiguo, abort.
        if timesAfter.count > 1 { return nil }

        // 6. Si hay tiempo antes → Caso A (nuevo evento). Si no → Caso B
        //    (attach a existing buscando "de X" después del reminder).
        if let eventTime = timesBefore.last {
            // Demasiados tiempos antes → ambiguo (3+ acciones), abort.
            if timesBefore.count > 1 { return nil }

            // Título = texto desde inicio hasta el match de event.
            let titleEnd = eventTime.range.location
            var rawTitle = ns.substring(with: NSRange(location: 0, length: titleEnd))
            // Limpiar fillers iniciales típicos: "tengo", "hay", "tengo que".
            let stripPrefixes = [
                "tengo que ", "tengo ", "necesito ", "hay ",
                "agenda ", "agéndame ", "agendame ",
                "ponme ", "crea ",
            ]
            var changed = true
            while changed {
                changed = false
                for p in stripPrefixes
                    where rawTitle.lowercased().hasPrefix(p) {
                    rawTitle = String(rawTitle.dropFirst(p.count))
                    changed = true
                    break
                }
                rawTitle = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            rawTitle = rawTitle
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: ",;:."))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawTitle.isEmpty else { return nil }
            return .newBlock(
                rawTitle: rawTitle,
                eventHour: eventTime.h, eventMinute: eventTime.m,
                reminderHour: reminder.h, reminderMinute: reminder.m
            )
        }

        // Caso B — solo hay una hora (la del reminder). Buscar "de/del/para X"
        // después de la hora reminder para extraer la activity.
        let activityPattern = #"\b(?:de|del|para)\s+(?:(?:la|el|los|las|mi|tu|su)\s+)?(.+?)\s*(?:$|[.,;!?])"#
        guard let aRegex = try? NSRegularExpression(
            pattern: activityPattern, options: [.caseInsensitive]
        ) else { return nil }
        // Buscar después del reminder match (que ya está después del trigger).
        let searchStart = reminder.range.location + reminder.range.length
        let searchRange = NSRange(location: searchStart, length: ns.length - searchStart)
        guard searchRange.length > 0,
              let aMatch = aRegex.firstMatch(in: lower, options: [], range: searchRange),
              aMatch.numberOfRanges >= 2,
              aMatch.range(at: 1).location != NSNotFound else {
            return nil
        }
        let activity = ns.substring(with: aMatch.range(at: 1))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !activity.isEmpty else { return nil }
        return .attachByAbsolute(
            activity: activity,
            reminderHour: reminder.h, reminderMinute: reminder.m
        )
    }

    /// Decide en qué bracket AM/PM cae el `rawReminderHour` (1..12) dado
    /// el evento ya resuelto a 24h. Razonamiento: el reminder DEBE quedar
    /// antes del evento Y a una distancia razonable (típicamente 0..4 h).
    ///
    /// Caso típico que esto resuelve: "clase a las 1:30 acuérdame a las
    /// 12:50". El evento queda 13:30 (PM via colloquial). El reminder
    /// crudo "12:50" sin contexto sería 0:50 AM por la regla "forceAM 12
    /// → 0", lo cual da un offset de ~12.7 h (sin sentido). Con el
    /// scoring, comparamos AM y PM bracket y elegimos el que produce un
    /// offset positivo razonable.
    ///
    /// - Parameter rawReminderHour: hora cruda 0..12 del reminder.
    /// - Parameter rawReminderMin: minutos crudos del reminder.
    /// - Parameter eventHour24: hora del evento ya resuelta a 24h.
    /// - Parameter eventMin: minutos del evento.
    /// - Returns: hora 24h del reminder que produce el mejor offset.
    ///   Si reminder es >12 (ya en 24h literal), retorna eso tal cual.
    static func resolveAbsoluteReminderHour(
        rawReminderHour: Int,
        rawReminderMin: Int,
        eventHour24: Int,
        eventMin: Int
    ) -> Int {
        // 24h literal — no hay ambigüedad.
        if rawReminderHour > 12 { return rawReminderHour }
        // 0 ya es explícito (0..0 medianoche). Solo aplicamos scoring
        // para 1..12.
        if rawReminderHour == 0 { return 0 }

        // Caso 12 es especial: AM = 0 (medianoche), PM = 12 (mediodía).
        let amCandidate = rawReminderHour == 12 ? 0 : rawReminderHour
        let pmCandidate = rawReminderHour == 12 ? 12 : rawReminderHour + 12

        let eventMinutes = eventHour24 * 60 + eventMin
        let amMinutes = amCandidate * 60 + rawReminderMin
        let pmMinutes = pmCandidate * 60 + rawReminderMin

        let amOffset = eventMinutes - amMinutes
        let pmOffset = eventMinutes - pmMinutes

        // Scoring: el mejor offset es:
        //   - Positivo (reminder antes del evento).
        //   - Pequeño (≤ 4 h ≈ 240 min) — típico aviso anticipado.
        //
        // Reglas:
        //   - offset negativo (reminder después del evento) → penalización grande.
        //   - offset > 4 h → penalización media (el usuario podría querer
        //     un aviso muy anticipado, pero es atípico).
        //   - offset ≤ 4 h → score = offset (cuanto menor, mejor).
        func score(_ offset: Int) -> Int {
            if offset <= 0 { return 1_000_000 + abs(offset) }
            if offset > 240 { return 100_000 + offset }
            return offset
        }

        return score(amOffset) <= score(pmOffset) ? amCandidate : pmCandidate
    }

    /// Busca un evento cuyo título coincida aproximadamente con `activity`.
    /// Estrategia: normaliza ambos (sin acentos, lowercase, sin puntuación),
    /// prueba match exacto → substring en cualquier dirección → token
    /// overlap (≥1 palabra significativa de ≥3 chars).
    ///
    /// Si hay múltiples candidatos, prefiere score más alto; en empate,
    /// prefiere el más cercano FUTURO (un evento ya pasado matchea peor que
    /// uno por venir). Pensado para "acuérdame N min antes de ducharme"
    /// donde el usuario habla del próximo evento del día.
    static func findEventByApproxTitle(
        _ activity: String,
        in events: [FocusEvent]
    ) -> FocusEvent? {
        let normTarget = normalizeForFuzzy(activity)
        guard !normTarget.isEmpty else { return nil }
        let targetTokens = Set(normTarget.split(separator: " ")
                                  .map(String.init)
                                  .filter { $0.count >= 3 })

        let candidates: [(score: Int, event: FocusEvent)] = events.compactMap { event in
            let normTitle = normalizeForFuzzy(event.title)
            guard !normTitle.isEmpty else { return nil }
            // Match exacto
            if normTitle == normTarget { return (100, event) }
            // Substring (target dentro de title) — "ducha" matchea "ducha matutina"
            if normTitle.contains(normTarget) { return (80, event) }
            // Substring (title dentro de target) — "ducharme" matchea con activity "ducharme rápido"
            if normTarget.contains(normTitle) { return (75, event) }
            // Token overlap — al menos una palabra de 3+ chars compartida
            let titleTokens = Set(normTitle.split(separator: " ")
                                     .map(String.init)
                                     .filter { $0.count >= 3 })
            let intersect = targetTokens.intersection(titleTokens).count
            if intersect >= 1 {
                return (50 + intersect * 10, event)
            }
            return nil
        }

        guard !candidates.isEmpty else { return nil }
        let now = Date()
        let sorted = candidates.sorted { a, b in
            if a.score != b.score { return a.score > b.score }
            let aFuture = a.event.startTime > now
            let bFuture = b.event.startTime > now
            if aFuture != bFuture { return aFuture }
            return abs(a.event.startTime.timeIntervalSinceNow)
                < abs(b.event.startTime.timeIntervalSinceNow)
        }
        return sorted.first?.event
    }

    /// Busca un evento que matchee por **referencia temporal** dentro
    /// del texto. Útil para "el evento de las 3" / "lo de las 7" /
    /// "la reunión de las 5". Cuando el user nombra una hora sin
    /// nombrar el evento, intentamos resolver al evento que arranca
    /// en ese horario.
    ///
    /// Estrategia:
    /// 1. Extrae horas mencionadas en el texto vía `extractHourMinute`.
    /// 2. Busca eventos cuya `startTime` esté dentro de ±15 min de la
    ///    hora extraída.
    /// 3. Si hay 1 match → devuelve. Si hay 0 o ≥2 → nil (el caller
    ///    pide aclaración).
    ///
    /// Pensado para ser usado por `tryAttachReminderToExistingEvent`
    /// como segundo intento cuando el title-matching falla.
    static func findEventByTimeReference(
        _ text: String,
        in events: [FocusEvent]
    ) -> FocusEvent? {
        // Normalizamos variantes coloquiales antes de extraer la hora:
        //   "de las X" / "el evento de las X" → "a las X" (el extractor
        //   espera "a las X" como anchor). Permite frases tipo "el
        //   evento de las 3", "lo de las 7", "la reunión de las 5".
        var lower = text.lowercased()
        lower = lower.replacingOccurrences(
            of: #"\bde\s+(la|las)\s+(\d{1,2})\b"#,
            with: "a las $2",
            options: .regularExpression
        )
        // Reusamos el extractor del parser (NovaResponder.extractHourMinute
        // está expuesto al mismo módulo).
        guard let (hour, minute) = NovaResponder.extractHourMinute(from: lower) else {
            return nil
        }
        let cal = Calendar.current
        let now = Date()
        let candidates = events.filter { ev in
            let evH = cal.component(.hour, from: ev.startTime)
            let evM = cal.component(.minute, from: ev.startTime)
            let evMinutes = evH * 60 + evM
            let targetMinutes = hour * 60 + minute
            return abs(evMinutes - targetMinutes) <= 15
        }
        // Si hay varios, prefiere el más FUTURO (no estamos hablando
        // de un evento que ya pasó si hay opción).
        guard !candidates.isEmpty else { return nil }
        if candidates.count == 1 { return candidates.first }
        let sorted = candidates.sorted { a, b in
            let aFuture = a.startTime > now
            let bFuture = b.startTime > now
            if aFuture != bFuture { return aFuture }
            return abs(a.startTime.timeIntervalSinceNow)
                < abs(b.startTime.timeIntervalSinceNow)
        }
        return sorted.first
    }

    /// Normaliza un string para fuzzy match: sin acentos, lowercase, sin
    /// puntuación, colapsa espacios.
    static func normalizeForFuzzy(_ text: String) -> String {
        let folded = text.folding(
            options: .diacriticInsensitive,
            locale: Locale(identifier: "es")
        ).lowercased()
        let allowed = CharacterSet.letters.union(.decimalDigits).union(.whitespaces)
        let scrubbed = folded.unicodeScalars
            .map { allowed.contains($0) ? Character($0) : " " }
        return String(scrubbed)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Parser multi-intent: separa frases compuestas por conectores
    /// fuertes ("y luego", "luego", "después", "también", "además") y
    /// parsea cada segmento como un intent independiente.
    ///
    /// Conservador: NO splittea por " y " solo — es demasiado ambiguo
    /// ("café y té"). Solo conectores que en español neutro siempre
    /// indican una nueva acción.
    ///
    /// Si el texto NO tiene conectores, devuelve `[parse(text)]` para
    /// compatibilidad con callers que esperan un solo intent.
    ///
    /// Heurística clave: si el primer segmento tiene un marcador temporal
    /// global ("mañana", "hoy", "el lunes") y un segmento posterior NO,
    /// le prepende ese marcador antes de parsear. Así:
    ///   "mañana despertarme a las 7:10 y luego tipo 8 salir de mi casa"
    /// segmento 1: "mañana despertarme a las 7:10" → Despertarme mañana 07:10
    /// segmento 2: "mañana tipo 8 salir de mi casa" → Salir de mi casa mañana 08:00
    /// Inyecta en un intent `.createEvent` el offset/nota de recordatorio
    /// extraído de SU PROPIO segmento. Sin esto, cada evento de un mensaje
    /// multi-evento heredaba el PRIMER offset del texto completo ("gym 30 antes
    /// y reunión 1 hora antes" → ambos 30). `groupOffset` es el aviso GRUPAL
    /// ("...antes de cada uno/ambos") que se aplica a los eventos sin offset
    /// propio. No-op para intents no-createEvent.
    private static func injectSegmentReminder(_ intent: NovaIntent, segment: String, groupOffset: Int? = nil) -> NovaIntent {
        guard case .createEvent(let t, let w, let e, let l, let s, let wr, let rec, _, _) = intent else {
            return intent
        }
        let rem = NovaActionNormalizer.extractReminderOffsetAndNote(from: segment)
        return .createEvent(
            title: t, when: w, endTime: e, location: l, section: s,
            wantsReminder: wr, recurrence: rec,
            reminderOffset: rem?.offsetMinutes ?? groupOffset, reminderNote: rem?.note
        )
    }

    /// Detecta un recordatorio GRUPAL ("...acuérdame 30 min antes de cada
    /// uno / de ambos / de los dos / de cada clase") y devuelve (offset,
    /// textoSinLaClausula). El offset se aplica a TODOS los eventos del
    /// mensaje; la cláusula se remueve para que no contamine el último evento
    /// ni se pierda su segmento. nil si no hay directiva grupal.
    private static func extractAndStripGroupReminder(_ text: String) -> (offset: Int, cleaned: String)? {
        let lower = text.lowercased()
        // Debe mencionar un destinatario grupal explícito.
        let groupTargets = ["de cada uno", "de cada una", "de ambos", "de ambas",
                            "de los dos", "de las dos",
                            "de cada clase", "de cada evento", "de cada reunión",
                            "de cada reunion", "de cada partido", "de cada sesión",
                            "de cada sesion", "para ambos", "para ambas",
                            "para cada uno", "para los dos"]
        guard groupTargets.contains(where: { lower.contains($0) }) else { return nil }
        guard let off = NovaActionNormalizer.extractReminderOffset(from: text) else { return nil }
        // Remover la cláusula completa: "(y)? (acuérdame/avísame/recuérdame)?
        // N (min|hora)s antes (de|para) <grupo>" — y la coma previa si quedó.
        let unit = "(?:min|minutos?|h|hs|hrs?|horas?)"
        let num = "(?:\\d{1,3}|un|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|quince|veinte|treinta|media|medio)"
        let verb = "(?:ac[uú]erdame|acuerdame|recu[eé]rdame|recuerdame|av[ií]same|avisame)"
        let target = "(?:de|para)\\s+(?:cada\\s+\\w+|ambos|ambas|los\\s+dos|las\\s+dos)"
        let clause = "\\s*,?\\s*(?:y\\s+)?(?:\(verb)\\s+)?\(num)\\s+\(unit)\\s+antes\\s+\(target)\\b"
        var cleaned = text
        if let regex = try? NSRegularExpression(pattern: clause, options: [.caseInsensitive]) {
            let ns = cleaned as NSString
            cleaned = regex.stringByReplacingMatches(
                in: cleaned, range: NSRange(location: 0, length: ns.length), withTemplate: ""
            ).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (off, cleaned)
    }

    static func parseAll(_ text: String, context: NovaContext = NovaContext()) -> [NovaIntent] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // Recordatorio GRUPAL ("...acuérdame 30 min antes de cada uno/ambos/
        // los dos"): lo extraemos del texto COMPLETO y removemos su cláusula
        // ANTES de segmentar — así no contamina ni descarta el último evento.
        // El offset se aplica a todos los eventos sin offset propio.
        var groupOffset: Int? = nil
        var workingText = trimmed
        if let g = extractAndStripGroupReminder(trimmed) {
            groupOffset = g.offset
            workingText = g.cleaned
        }

        var segments = splitOnStrongConnectors(workingText)

        // Detección de reminder compartido LEGACY (último segmento ES la
        // directiva): "...y recuérdame N min antes de cada clase". Solo aplica
        // si extractAndStripGroupReminder no lo cubrió ya.
        var sharedReminderSuffix: String? = nil
        if groupOffset == nil, let last = segments.last,
           let suffix = extractGroupReminderSuffix(from: last) {
            sharedReminderSuffix = suffix
            segments = Array(segments.dropLast())
        }
        guard segments.count > 1 else {
            // Si solo queda 1 segmento + shared reminder, appendamos y parseamos.
            if let suffix = sharedReminderSuffix, let only = segments.first {
                let seg = "\(only) \(suffix)"
                return [injectSegmentReminder(parse(seg, context: context), segment: seg, groupOffset: groupOffset)]
            }
            let only = segments.first ?? workingText
            return [injectSegmentReminder(parse(only, context: context), segment: only, groupOffset: groupOffset)]
        }

        var inheritedDayMarker: String? = nil
        let fullLower = (segments.first ?? "").lowercased()
        // Marcador de recurrencia global ("todos los lunes" / "todos los días"
        // / "de lunes a viernes"). Si el primer segmento lo tiene y los demás
        // no, lo herendan. Sin esto, "todos los lunes a las 5 lenguaje, a las
        // 6 arte" creaba lenguaje recurrente pero arte como evento único.
        let inheritedRecurrenceMarker: String? = {
            let candidates = [
                "todos los lunes", "todos los martes",
                "todos los miércoles", "todos los miercoles",
                "todos los jueves", "todos los viernes",
                "todos los sábados", "todos los sabados",
                "todos los domingos",
                "todos los días", "todos los dias",
                "de lunes a viernes",
                "día por medio", "dia por medio",
                "lunes de por medio", "martes de por medio",
                "miércoles de por medio", "miercoles de por medio",
                "jueves de por medio", "viernes de por medio"
            ]
            for c in candidates where fullLower.contains(c) {
                return c
            }
            return nil
        }()

        var intents: [NovaIntent] = []
        for (i, seg) in segments.enumerated() {
            var workingSeg = seg
            if let ownDay = dayMarker(in: seg.lowercased()) { inheritedDayMarker = ownDay }
            // Si el segmento 2+ no tiene su propio marcador de día pero
            // el texto global sí, lo prependemos. Sin esto, "tipo 8" en
            // el segmento 2 perdería el "mañana" del segmento 1.
            if i > 0, let day = inheritedDayMarker {
                let segLower = workingSeg.lowercased()
                let hasOwnDay = dayMarker(in: segLower) != nil
                if !hasOwnDay {
                    workingSeg = "\(day) \(workingSeg)"
                }
            }
            // Heredar marcador de recurrencia si el segmento no trae el suyo.
            if i > 0, let rec = inheritedRecurrenceMarker {
                let segLower = workingSeg.lowercased()
                let alreadyHasRec = segLower.contains("todos los") || segLower.contains("cada ")
                    || segLower.contains("de por medio") || segLower.contains("día por medio")
                    || segLower.contains("dia por medio")
                if !alreadyHasRec {
                    workingSeg = "\(rec) \(workingSeg)"
                }
            }
            // Reordenamiento estructural: "a las X [verbo]" → "[verbo] a las X".
            // Patrón típico tras splitear por "luego/después": "a las 3 ducharme"
            // queda con la hora al principio y el parser no extrae bien el
            // título. Si invertimos el orden, "ducharme a las 3" matchea los
            // patrones de event/chore triggers normalmente.
            workingSeg = reorderTimeFirstSegment(workingSeg)
            // Si hay reminder compartido, lo appendamos antes de parsear.
            if let suffix = sharedReminderSuffix {
                workingSeg = "\(workingSeg) \(suffix)"
            }
            // Inyectamos el offset/nota de recordatorio de ESTE segmento para
            // que cada evento del lote use su propio aviso (no el primero).
            // groupOffset cubre los eventos sin offset propio en avisos grupales.
            intents.append(injectSegmentReminder(parse(workingSeg, context: context), segment: workingSeg, groupOffset: groupOffset))
        }
        return intents
    }

    /// Si el segmento es una directiva de reminder COMPARTIDA (aplica al
    /// grupo entero), devuelve un suffix que se appendará a cada segmento
    /// previo. Ejemplos:
    ///   "y recuérdame 15 min antes de cada clase" → "acuérdame 15 min antes"
    ///   "y avísame 30 minutos antes" → "avísame 30 minutos antes"
    /// Si no es una directiva grupal (típico reminder single-event), devuelve nil.
    private static func extractGroupReminderSuffix(from segment: String) -> String? {
        let lower = segment.lowercased()
        // Solo aplica si menciona "cada/los/las" — indica que el reminder es para varios eventos.
        let isGroupDirective = lower.contains("cada clase") || lower.contains("cada evento")
            || lower.contains("cada reunión") || lower.contains("cada reunion")
            || lower.contains("cada uno") || lower.contains("cada una")
            || lower.contains("cada bloque") || lower.contains("cada sesión") || lower.contains("cada sesion")
            || lower.contains("cada partido") || lower.contains("cada entrenamiento")
        guard isGroupDirective else { return nil }
        // Extraer el N + unidad. Reutilizamos extractReminderOffset que ya
        // hace todo el trabajo en NovaActionNormalizer.
        guard let mins = NovaActionNormalizer.extractReminderOffset(from: segment) else { return nil }
        // Reconstruir un suffix simple y canónico para los segmentos previos.
        if mins % 60 == 0 && mins >= 60 {
            return "acuérdame \(mins / 60) horas antes"
        }
        return "acuérdame \(mins) min antes"
    }

    /// Si el segmento comienza con "a la(s) HH(:MM)" seguido de un verbo
    /// (presumiblemente la acción), reordena moviendo la hora al final.
    /// Ej: "a las 3 ducharme" → "ducharme a las 3". Sin cambios si la
    /// estructura no matchea — la mayoría de frases bien formadas
    /// ("ducharme a las 3", "agenda dentista mañana 10") pasan tal cual.
    private static func reorderTimeFirstSegment(_ seg: String) -> String {
        let trimmed = seg.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^(a la?s?\s+\d{1,2}(?::\d{2})?)\s+(\S.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(
                in: trimmed,
                range: NSRange(location: 0, length: (trimmed as NSString).length)
              ),
              match.numberOfRanges >= 3,
              match.range(at: 1).location != NSNotFound,
              match.range(at: 2).location != NSNotFound
        else { return seg }
        let ns = trimmed as NSString
        let timePart = ns.substring(with: match.range(at: 1))
        let restPart = ns.substring(with: match.range(at: 2))
        // Heurística: el "resto" debe parecer un verbo / acción (no otra
        // hora ni filler). Aceptamos si empieza con letra y tiene ≥ 3 chars.
        guard let firstChar = restPart.first,
              firstChar.isLetter,
              restPart.count >= 3
        else { return seg }
        return "\(restPart) \(timePart)"
    }

    /// Conectores fuertes que indican una nueva acción dentro de la misma
    /// frase. Ordenados por longitud descendente — los más largos primero
    /// para que "y luego" gane sobre "luego" cuando coexisten.
    private static let strongConnectors: [String] = [
        " y luego ",
        " y después ",
        " y despues ",
        " y además ",
        " y ademas ",
        " y también ",
        " y tambien ",
        " luego ",
        " después de eso ",
        " despues de eso ",
        " después ",   // OJO: "después de" se mantiene como conector → split antes del "de"
        " despues ",
        " además ",
        " ademas ",
        " también ",
        " tambien "
    ]

    /// Splittea el texto en segmentos por conectores fuertes. Cada conector
    /// se reemplaza por un marker único y luego se separa por ese marker.
    ///
    /// **Bonus: split por " y " SOLO si ambos lados tienen su propia hora**.
    /// Esto cubre el caso "seguir trabajo a las 1 y comer a las 7" → 2 intents
    /// SIN romper casos sin hora propia tipo "comprar pan y leche" o
    /// "reunión con Juan y Pedro a las 5" (donde " y " forma parte del título).
    ///
    /// Heurística: para cada `" y "` ocurrencia, miramos si HAY un patrón de
    /// hora ANTES del " y " (en lo que sería el segmento izquierdo) Y
    /// DESPUÉS del " y " (en el segmento derecho). Si ambos tienen hora,
    /// es split seguro. Si solo uno o ninguno, NO split.
    ///
    /// Devuelve segmentos no vacíos, trimeados.
    private static func splitOnStrongConnectors(_ text: String) -> [String] {
        let marker = "‖SEG‖"
        var working = text
        // Primera pasada: conectores explícitos siempre splittean.
        for connector in strongConnectors {
            working = working.replacingOccurrences(
                of: connector,
                with: marker,
                options: [.caseInsensitive]
            )
        }
        // Pasada 1b: trigger de recordatorio mid-sentence preserva el trigger.
        // "tengo clase a las 5 acuérdame de salir" → ["tengo clase a las 5",
        // "acuérdame de salir"]. Distinto a `strongConnectors` que CONSUME el
        // conector — acá lo CONSERVAMOS para que el segmento 2 mantenga el
        // trigger y se interprete como reminder.
        working = applyReminderTriggerSplit(working, marker: marker)
        // Pasada 2: " y " con heurística de hora-en-ambos-lados.
        working = applySmartYSplit(working, marker: marker)
        // Pasada 2b: comas entre eventos con hora ("gym a las 7, desayuno a
        // las 8 y reunión a las 10") — separa la lista en eventos.
        working = applySmartCommaSplit(working, marker: marker)
        // Pasada 2c: " y <verbo-tarea>" tras un evento con hora ("reunión a
        // las 3 y comprar pan") — separa el evento de la tarea.
        working = applyEventTaskYSplit(working, marker: marker)
        return working
            .components(separatedBy: marker)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Split en comas cuando AMBOS lados tienen su propia hora (lista de
    /// eventos). No toca listas sin horas ("pan, leche, huevos") ni cláusulas
    /// trailing sin hora ("reunión a las 3, importante").
    private static func applySmartCommaSplit(_ text: String, marker: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: ",\\s+") else { return text }
        let hourRegex = try? NSRegularExpression(pattern: hourMarkerPattern, options: [.caseInsensitive])
        let lower = text.lowercased()
        let lowerNS = lower as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
        guard !matches.isEmpty else { return text }
        var result = text
        func hasHour(_ s: String) -> Bool {
            hourRegex?.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
        }
        for match in matches.reversed() {
            let left = lowerNS.substring(to: match.range.location)
            let right = lowerNS.substring(from: match.range.location + match.range.length)
            if hasHour(left) && hasHour(right) {
                result = (result as NSString).replacingCharacters(in: match.range, with: marker)
            }
        }
        return result
    }

    /// Split " y <verbo-tarea>" cuando el lado izquierdo tiene hora (un
    /// evento) y el derecho empieza con un verbo de tarea SIN hora propia.
    /// Separa "reunión a las 3 y comprar pan" → evento + tarea. NO rompe
    /// "comprar pan y leche" (izq sin hora) ni "Juan y Pedro a las 5".
    private static func applyEventTaskYSplit(_ text: String, marker: String) -> String {
        let taskVerbs = "comprar|llamar|pagar|mandar|enviar|recoger|sacar|devolver|imprimir|firmar|reservar|responder|contestar|cancelar|cotizar|depositar|retirar|avisarle|escribirle"
        guard let regex = try? NSRegularExpression(
            pattern: "\\s+y\\s+(?=(?:\(taskVerbs))\\b)", options: [.caseInsensitive]
        ) else { return text }
        let hourRegex = try? NSRegularExpression(pattern: hourMarkerPattern, options: [.caseInsensitive])
        let lower = text.lowercased()
        let lowerNS = lower as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
        guard !matches.isEmpty else { return text }
        var result = text
        func hasHour(_ s: String) -> Bool {
            hourRegex?.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
        }
        for match in matches.reversed() {
            let left = lowerNS.substring(to: match.range.location)
            let right = lowerNS.substring(from: match.range.location + match.range.length)
            // Izquierda con hora (evento), derecha SIN hora (tarea pura).
            if hasHour(left) && !hasHour(right) {
                result = (result as NSString).replacingCharacters(in: match.range, with: marker)
            }
        }
        return result
    }

    /// Splittea cuando aparece un trigger de recordatorio mid-sentence,
    /// **preservando** el trigger en el segmento siguiente. Cubre el caso
    /// del usuario (Caso A del spec):
    ///   "tengo clases tipo 5:30 acuérdame de salir en 10 min"
    /// debe partirse a:
    ///   - "tengo clases tipo 5:30" (evento clase)
    ///   - "acuérdame de salir en 10 min" (reminder salir +10m)
    ///
    /// Solo activa cuando el trigger aparece DESPUÉS del primer caracter
    /// (no al inicio) y va seguido de una acción reconocible — para no
    /// romper frases simples tipo "acuérdame llamar a mamá".
    private static func applyReminderTriggerSplit(_ text: String, marker: String) -> String {
        let triggers = [
            "acuérdame", "acuerdame", "acordame",
            "acuérdate", "acuerdate",
            "recuérdame", "recuerdame", "recordame",
            "avísame", "avisame",
        ]
        var result = text
        // Para cada trigger, busca su PRIMERA ocurrencia que no esté al
        // inicio. Si está precedida por al menos N caracteres de "contenido"
        // (no solo whitespace/markers), inserta marker antes del trigger.
        // Procesamos en orden de longitud descendente para evitar matches
        // parciales (recuérdame vs recordame).
        let sortedTriggers = triggers.sorted { $0.count > $1.count }
        for trigger in sortedTriggers {
            let lower = result.lowercased()
            let triggerPattern = "\\b" + NSRegularExpression.escapedPattern(for: trigger) + "\\b"
            guard let regex = try? NSRegularExpression(pattern: triggerPattern, options: [.caseInsensitive]) else {
                continue
            }
            let ns = lower as NSString
            let range = NSRange(location: 0, length: ns.length)
            guard let match = regex.firstMatch(in: lower, options: [], range: range) else { continue }
            // Si el trigger empieza dentro de los primeros 4 chars del texto
            // (después de trim), no es mid-sentence — es el inicio de la
            // intención. NO splitear.
            let leftBeforeTrigger = ns.substring(
                with: NSRange(location: 0, length: match.range.location)
            ).trimmingCharacters(in: .whitespacesAndNewlines)
            if leftBeforeTrigger.count < 8 { continue }
            // El segmento izquierdo debe tener al menos UN marcador de
            // hora — si no, probablemente es una sola frase larga.
            let hourRegex = try? NSRegularExpression(pattern: hourMarkerPattern, options: [.caseInsensitive])
            let hasHourLeft = hourRegex?.firstMatch(
                in: leftBeforeTrigger,
                range: NSRange(location: 0, length: (leftBeforeTrigger as NSString).length)
            ) != nil
            // Si la izquierda no tiene hora, es probable que el trigger sea
            // parte de la intención principal — NO splitear.
            if !hasHourLeft { continue }
            // Excepción crítica: NO splitear cuando el trigger introduce un
            // OFFSET DE AVISO ("acuérdame 40 minutos antes", "recuérdame
            // media hora antes", "acuérdame a las 12:50") — esos son
            // modificadores del mismo bloque, no acciones separadas.
            //   - "X a las 6:30 acuérdame 40 minutos antes" → 1 evento + offset
            //   - "X a las 6:30 acuérdame de salir en 10 min" → 2 acciones
            let rightAfterTrigger = ns.substring(
                from: match.range.location + match.range.length
            )
            let rightLower = rightAfterTrigger.trimmingCharacters(in: .whitespacesAndNewlines)
            // Excepción: el trigger AL FINAL ("buscar a la Agustina tipo 3
            // acuérdate") es solo una confirmación tonal, no una acción
            // nueva. Sin contenido sustantivo después no hay segmento 2.
            // Threshold conservador: <6 chars de "right" → NO splitear.
            if rightLower.count < 6 { continue }
            // Patrones que indican "modificador de offset", no acción nueva:
            //   - "N min/hora antes [de X]"
            //   - "palabra-numérica min/hora antes [de X]"
            //   - "a las HH(:MM)" (reminder absoluto)
            let offsetPatterns: [String] = [
                #"^\s*\d{1,3}\s+(min|minutos?|h|hs|hrs?|horas?)\s+antes\b"#,
                #"^\s*(un|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|quince|veinte|treinta|media|medio)\s+(min|minutos?|h|hs|hrs?|horas?)\s+antes\b"#,
                #"^\s*a la?s?\s+\d{1,2}(:\d{2})?\b"#,
            ]
            var looksLikeOffset = false
            for pattern in offsetPatterns {
                if rightLower.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
                    looksLikeOffset = true
                    break
                }
            }
            if looksLikeOffset { continue }
            // Excepción adicional (user spec 2026-05-27): si el trigger va
            // seguido de "de <verbo-de-detalle>" (llevar/comprar/traer/etc.)
            // o de "no olvidar X", entonces es un DETALLE del evento previo,
            // NO una acción separada. Caso central:
            //   "futbol a las 5 acordarme de llevar la pelota"
            //     → seg1 evento Fútbol + subtítulo "Llevar la pelota"
            //   debe quedar como UN solo ítem, no dos.
            //
            // El extractor `NovaActionNormalizer.extractEventDetail` re-captura
            // ese mismo span desde el `userText` original para usarlo como
            // subtitle del evento principal.
            let detailVerbAlt = "llevar(?:me)?|comprar(?:me)?|traer(?:me)?|preparar(?:me)?|hablar|imprimir|estudiar|revisar(?:me)?|pedir(?:me)?|arreglar(?:me)?|mandar(?:me)?|hacer|firmar|entregar(?:me)?|enviar(?:me)?|sacar(?:me)?|cargar|recoger|terminar|finalizar"
            let detailFollowupPatterns: [String] = [
                "^\\s*de\\s+(?:\(detailVerbAlt))\\s+",
                "^\\s*(?:no\\s+olvidar(?:me)?)\\s+",
                "^\\s*por\\s+el\\s+tema\\b",
            ]
            var looksLikeDetail = false
            for pattern in detailFollowupPatterns {
                if rightLower.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
                    looksLikeDetail = true
                    break
                }
            }
            if looksLikeDetail { continue }
            // Inserta marker justo antes del trigger.
            let resultNs = result as NSString
            result = resultNs.replacingCharacters(
                in: NSRange(location: match.range.location, length: 0),
                with: marker + " "
            )
            // Solo splitamos por el PRIMER trigger encontrado; bajar a uno
            // solo split mantiene baja la complejidad para beta. Si hay
            // 3 acciones encadenadas con triggers, el backend las maneja.
            break
        }
        return result
    }

    /// Patrón regex que detecta una **hora** en español. Cubre:
    ///   - "a las 7", "a las 13:30"
    ///   - "a la 1" (singular)
    ///   - "tipo 5", "tipo las 8"
    ///   - "07:00", "13:45"
    ///   - "en 5 minutos", "en 1 hora"
    /// Excluye cosas como "1 manzana" o "2 personas" — requiere preposición
    /// o ":" o "minutos/horas" cerca.
    private static let hourMarkerPattern: String = {
        let core = #"(a la(s)?\s+\d{1,2}(:\d{2})?(\s*(am|pm|hrs?|hs))?)"#
        let bare = #"(\b\d{1,2}:\d{2}\b)"#
        let tipo = #"(\btipo\s+(la(s)?\s+)?\d{1,2}(:\d{2})?\b)"#
        let relative = #"(\ben\s+\d{1,3}\s*(min|minutos?|h|hs|hrs?|horas?)\b)"#
        // Horas en PALABRAS — "a las tres", "a la una", "tipo cuatro". El
        // smart " y " split necesita reconocerlas para que
        // "estudiar a las cinco y llamar a las ocho" splittee correctamente.
        let words = #"(\b(?:a la?s?|tipo (?:las? )?|como a la?s?|a eso de la?s?)\s+(una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)\b)"#
        return "(\(core)|\(bare)|\(tipo)|\(relative)|\(words))"
    }()

    /// Palabras de minuto que pueden seguir a "[hora-palabra] y" para formar
    /// expresiones como "a las tres y media", "cinco y cuarto", "siete y
    /// treinta". Cuando el smart " y " split encuentra una " y " seguida por
    /// alguna de estas palabras, NO debe splittear — la " y " forma parte
    /// de la expresión de tiempo, no es un conector entre acciones.
    private static let minuteFollowupWords = "(?:media|cuarto|diez|quince|veinte|veinticinco|treinta)"

    /// Split por " y " inteligente. Pasa por TODAS las ocurrencias de
    /// `\b y \b` del texto y, para cada una, evalúa si ambos lados tienen
    /// su propia hora. Si sí → reemplaza por el marker. Si no → respeta
    /// el "y" como parte del título.
    ///
    /// Ejemplos:
    /// - "seguir trabajo a las 1 y comer a las 7" → SPLIT (hora en ambos)
    /// - "comprar pan y leche" → NO SPLIT (sin horas)
    /// - "reunión con Juan y Pedro a las 5" → NO SPLIT (solo derecha tiene hora)
    /// - "despertarme a las 7 y salir a las 8" → SPLIT
    private static func applySmartYSplit(_ text: String, marker: String) -> String {
        let lower = text.lowercased()
        // Buscar TODAS las ocurrencias de " y " (con espacios). EXCLUYE las
        // que son parte de expresión de hora ("tres y media", "cinco y cuarto",
        // "siete y veinte") usando negative lookahead — ese " y " no separa
        // acciones, es parte del time fragment.
        let yConnectorPattern = "\\s+y\\s+(?!\(minuteFollowupWords)\\b)"
        guard let regex = try? NSRegularExpression(
            pattern: yConnectorPattern, options: [.caseInsensitive]
        ) else { return text }

        let ns = text as NSString
        let lowerNS = lower as NSString
        let range = NSRange(location: 0, length: ns.length)
        let matches = regex.matches(in: text, options: [], range: range)

        guard !matches.isEmpty else { return text }

        // Para cada match, decidir si separa. Procesamos en REVERSO para
        // que los offsets no se invaliden al reemplazar.
        var result = text
        let hourRegex = try? NSRegularExpression(
            pattern: hourMarkerPattern, options: [.caseInsensitive]
        )
        for match in matches.reversed() {
            let leftSegment = lowerNS.substring(with: NSRange(
                location: 0, length: match.range.location
            ))
            let rightSegment = lowerNS.substring(with: NSRange(
                location: match.range.location + match.range.length,
                length: lowerNS.length - (match.range.location + match.range.length)
            ))
            let leftHasHour = hourRegex?.firstMatch(
                in: leftSegment,
                range: NSRange(location: 0, length: (leftSegment as NSString).length)
            ) != nil
            let rightHasHour = hourRegex?.firstMatch(
                in: rightSegment,
                range: NSRange(location: 0, length: (rightSegment as NSString).length)
            ) != nil
            if leftHasHour && rightHasHour {
                // Split seguro.
                result = (result as NSString).replacingCharacters(
                    in: match.range, with: marker
                )
            }
        }
        return result
    }

    /// Parser principal. `context` permite resolver referencias como
    /// "agéndalo X" o "y X" en base al último intent.
    static func parse(_ text: String, context: NovaContext = NovaContext()) -> NovaIntent {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if invalidTemporalInput(lower) { return .clarify(reason: .unclear) }

        // ──────────────────────────────────────────────────────────────
        // -2. Confirmación de plan de acción pendiente. Si el turno
        //     anterior generó una propuesta y el usuario contesta
        //     afirmativamente corto ("sí, agrégalo", "dale", "agrégalas",
        //     "ok", "perfecto"), creamos las tareas. Se chequea ANTES de
        //     todo lo demás para que respuestas cortas no caigan al
        //     flujo de createTask con título "sí".
        // ──────────────────────────────────────────────────────────────
        if let plan = context.pendingActionPlan, !plan.isEmpty, context.isFresh {
            if matchesAffirmativeConfirmation(lower) {
                return .confirmActionPlan
            }
            // Distribución temporal del plan ("organízamelo para hoy y mañana",
            // "para hoy", "para mañana"). Es una confirmación + directiva de
            // distribución; el handler de `.confirmActionPlan` mira userText
            // para decidir cómo repartir.
            let distributionTriggers = [
                "organízamelo", "organizamelo", "organízalo", "organizalo",
                "ordéname", "ordename", "repártelo", "repartelo", "reparte",
                "agrégalas para", "agregalas para",
                "para hoy y mañana", "para hoy y manana",
                "para mañana", "para manana",
                "para hoy",
                "ponlas para", "déjalas para", "dejalas para",
                "distribúyelas", "distribuyelas"
            ]
            if matchesAny(lower, distributionTriggers) {
                return .confirmActionPlan
            }
            if matchesAny(lower, ["no", "cancela", "déjalo", "dejalo", "olvídalo", "olvidalo"]),
               lower.count <= 30 {
                // Cancela la propuesta; devolvemos smalltalk neutro.
                return .smallTalk(reply: "Listo, lo dejo así. Si más tarde quieres retomar la lista, pégamela de nuevo y la organizamos.")
            }
        }

        // ──────────────────────────────────────────────────────────────
        // -1.5. Detector de PLAN DE ACCIÓN: texto largo con múltiples
        //       acciones independientes (3+ líneas con verbos imperativos
        //       o frases separadas claramente). Nova NO ejecuta — propone.
        //       Antes este input caía al createEvent / createTask y se
        //       mezclaba como un único bloque gigante o se ignoraba.
        // ──────────────────────────────────────────────────────────────
        if let actions = detectActionPlan(text: trimmed), actions.count >= 3 {
            return .proposeActionPlan(actions: actions)
        }
        let baseWantsReminder = matches(lower, [
            "acuérdame", "acuerdame", "acordame",
            "acuérdate", "acuerdate",
            "acuérdalo", "acuerdalo",
            "acordarme",
            "recuérdame", "recuerdame", "recordame", "recordarme",
            "no olvides", "no te olvides",
            "que no se me olvide", "que me acuerde",
            // Agregados 2026-05-26 (caso 46 del 50-test): "pon alarma"
            // / "ponme alarma" / "alarma para" → recordatorio puntual,
            // no evento horario.
            "pon una alarma", "pon alarma", "ponme alarma", "ponme una alarma",
            "alarma para", "alarma a las"
        ])
        // Obligación con hora puntual ("tengo que X a las N", "necesito X
        // a las N", "debo X a las N") → recordatorio, **salvo** cuando el
        // verbo siguiente es de actividad/movimiento claro ("ir", "asistir",
        // "llegar", "estar"). "tengo que ir al doctor a las 5" es un
        // evento real, no un recordatorio puntual. Cubre caso 26 del 50-test.
        let activityObligationPattern = #"\b(?:tengo que|necesito|debo)\s+(?:ir|asistir|llegar|estar|salir|venir|volver|pasar)\b"#
        let hasActivityObligation = lower.range(
            of: activityObligationPattern,
            options: [.regularExpression]
        ) != nil
        let isObligationWithTime = hasTimeMarker(lower)
            && matchesAny(lower, ["tengo que ", "necesito ", "debo "])
            && !hasActivityObligation
        // Verbos puntuales (despertar/levantar/amanecer) — implican momento,
        // no duración. Centralizado en NovaActionNormalizer.
        let isPunctualVerb = NovaActionNormalizer.impliesPunctualReminder(in: lower)
        let wantsReminder = baseWantsReminder || isObligationWithTime || isPunctualVerb

        // ──────────────────────────────────────────────────────────────
        // -1. Memoria corta: si Nova preguntó algo (pendingClarification
        //     activo), tratamos la respuesta como follow-up para completar
        //     la acción original.
        //
        //     Cubre casos:
        //       "tengo parcial el jueves" → "¿A qué hora?" → "a las 3"
        //       "recuérdame llamar a Juan" → "¿Cuándo?" → "mañana a las 5"
        //       "agenda reunión con Pedro" → "¿Día y hora?" → "mañana 17:00"
        //       "buscar agustina en 20" → "¿20:00 o +20 min?" → "+20 min"
        //
        //     Si el follow-up resuelve la acción, devolvemos el intent
        //     completo. Si no resuelve (texto largo, nueva acción), caemos
        //     al flujo normal.
        // ──────────────────────────────────────────────────────────────
        if context.pendingIsActive,
           let pending = context.pendingClarification,
           let resolved = resolvePendingFollowUp(
               trimmed: trimmed,
               lower: lower,
               wantsReminder: wantsReminder,
               pending: pending
           ) {
            return resolved
        }

        // ──────────────────────────────────────────────────────────────
        // -0.5. Corrección semántica sobre TAREA: "la planilla no era
        //       para profesores, era para Juan". Detección PREVIA a la
        //       sección 0 (correctLastEvent) porque ahí "no era ..., era
        //       ..." caía como deleteLastItem por isCorrectionStart.
        // ──────────────────────────────────────────────────────────────
        if let taskCorrection = detectTaskCorrection(text: trimmed, lower: lower) {
            return taskCorrection
        }

        // ──────────────────────────────────────────────────────────────
        // -0.4. Dependencia entre tareas: "antes de mandar el correo
        //       necesito la planilla". También antes de sección 0 porque
        //       "antes de" puede aparentar corrección.
        // ──────────────────────────────────────────────────────────────
        if let dependency = detectDependency(text: trimmed, lower: lower) {
            return dependency
        }

        // ──────────────────────────────────────────────────────────────
        // 0. Correcciones al último intent: "no, mañana", "ponlo como tarea",
        //    "cámbialo a las 18", "en sala H013". Requieren contexto fresco.
        //    **Excepción**: queries tipo "no tengo nada hoy" o
        //    "qué tengo / muéstrame" caen como reviewToday (sección 3a),
        //    no como corrección — el "no" inicial no es negación de la
        //    propuesta previa. Cubre caso 41 del 50-test.
        // ──────────────────────────────────────────────────────────────
        let looksLikeQuery = matches(lower, [
            "qué tengo", "que tengo", "no tengo nada",
            "muéstrame", "muestrame", "qué hay", "que hay",
            "ver mi día", "ver mi dia"
        ])
        if isCorrectionStart(lower), context.isFresh, !looksLikeQuery {
            // "bórralo" / "elimínalo" / "no, bórralo".
            if matches(lower, ["bórralo", "borralo", "elimínalo", "eliminalo", "borrar", "elimina eso"]) {
                return .deleteLastItem
            }
            // "ponlo como tarea" / "pásalo a tarea" → convertir.
            if matches(lower, ["como tarea", "ponlo como tarea", "pásalo a tarea", "pasalo a tarea", "convierte en tarea"]) {
                return .convertLastToTask
            }
            // "era con Pedro" / "no era Juan, era Pedro" / "era X" → cambia título.
            // Buscamos "era " + texto restante (limpiamos posibles "no era X,").
            if let newTitle = extractTitleAfterEra(lower: lower, original: trimmed) {
                return .correctLastEvent(modifier: .setTitle(newTitle))
            }
            // "no, mañana" / "no mañana" / "mejor mañana" / "ponlo mañana".
            if (lower.contains("mañana") || lower.contains("manana"))
                && !lower.contains("pasado mañana") && !lower.contains("pasado manana") {
                return .correctLastEvent(modifier: .shiftDays(offset: 1))
            }
            // "no, hoy" / "mejor hoy" (cuando contexto está en otro día).
            if lower.contains("hoy") {
                // Compute offset: cuántos días entre lastDate y hoy.
                if let lastDate = context.lastDate {
                    let offset = Calendar.current.days(from: lastDate, to: Date())
                    if offset != 0 {
                        return .correctLastEvent(modifier: .shiftDays(offset: offset))
                    }
                }
            }
            // "cámbialo a las 18" / "ponlo a las 18".
            if let (h, m) = extractHourMinute(from: lower) {
                return .correctLastEvent(modifier: .setTime(hour: h, minute: m))
            }
            // "en sala H013" como corrección sola.
            if let loc = extractLocation(from: trimmed) {
                return .correctLastEvent(modifier: .setLocation(loc))
            }
            // "no" sin más → clarify.
            return .clarify(reason: .noContext)
        }

        // ──────────────────────────────────────────────────────────────
        // 1. Referencias al contexto: "agéndalo", "agéndalo como tarea X",
        //    "agéndame eso", "ponlo como tarea", "y como tarea recurrente".
        //    Solo válidas si hay contexto fresco con un título.
        // ──────────────────────────────────────────────────────────────
        if isContextReference(lower), context.isFresh, let lastTitle = context.lastTitle {
            // ¿El usuario quiere CAMBIAR el tipo (a tarea) o solo confirmar?
            if matchesAny(lower, ["tarea", "como tarea", "pendiente", "anótalo"]) {
                let recurrence = detectRecurrence(lower)
                return .createTask(
                    title: lastTitle,
                    dueDate: context.lastDate,
                    recurrence: recurrence,
                    wantsReminder: wantsReminder
                )
            }
            // Si menciona "evento" o no menciona tipo → tratar como evento.
            let when = extractDateTime(from: lower) ?? context.lastDate
            let location = extractLocation(from: trimmed) ?? context.lastLocation
            let section = context.lastSection ?? detectSection(in: lower)
            if when == nil {
                return .clarify(reason: .eventNeedsDateTime(title: lastTitle))
            }
            let explicitEnd = when.flatMap { extractExplicitEndTime(from: lower, startTime: $0) }
            return .createEvent(
                title: lastTitle,
                when: when,
                endTime: explicitEnd,
                location: location,
                section: section,
                wantsReminder: wantsReminder
            )
        }

        // Explicit commitments share the normal execution/persistence boundary.
        // Context continuations above retain precedence; never strip the action verb.
        if let title = NovaLocalRoutingPolicy.scheduledCommitmentTitle(trimmed) {
            guard let when = extractDateTime(from: lower) else {
                return .clarify(reason: .eventNeedsDateTime(title: title))
            }
            return .createEvent(title: title, when: when, endTime: nil,
                                location: nil, section: guessSection(for: title), wantsReminder: false)
        }

        // ──────────────────────────────────────────────────────────────
        // 2. Borrar ejemplos / demo — siempre redirige a Ajustes.
        // ──────────────────────────────────────────────────────────────
        if matches(lower, [
            "borra ejemplo", "borrar ejemplo", "quita ejemplo", "quitar ejemplo",
            "limpia ejemplo", "limpiar ejemplo",
            "borra demo", "quita demo", "limpia demo",
            "borra los ejemplo", "quita los ejemplo",
            "borrar datos demo", "borrar datos local"
        ]) {
            return .askAboutDemo
        }

        // ──────────────────────────────────────────────────────────────
        // 2-bis. Reagendar evento existente por título: "mueve fútbol a
        //        las 5", "cambia clase de arte a las 11". Detección early
        //        para que NO caiga al createEvent y termine duplicando.
        // ──────────────────────────────────────────────────────────────
        if let reschedule = detectRescheduleByActivity(text: trimmed, lower: lower) {
            return reschedule
        }

        // ──────────────────────────────────────────────────────────────
        // 2-quater. Atribuir reminder a evento existente: "ponle
        //           recordatorio media hora antes al fútbol", "el
        //           recordatorio del fútbol es media hora antes".
        //           Sin esto, "ponle recordatorio ... al fútbol" caía a
        //           createEvent y duplicaba ("Ponle recordatorio").
        //           Detección antes que el flujo de createEvent.
        // ──────────────────────────────────────────────────────────────
        if let attach = detectAttachReminderToEvent(text: trimmed, lower: lower) {
            return attach
        }

        // 2-quintus / 2-sextus se MOVIERON a sección -0.5 / -0.4 para
        // ganarle a sección 0 (correctLastEvent), que con "no era / era"
        // disparaba un deleteLastItem incorrecto.

        // ──────────────────────────────────────────────────────────────
        // 2-ter. Borrar evento existente por título: "borra lo de
        //        estudiar comunicación", "elimina fútbol". Antes esto
        //        caía al createTask y creaba una tarea con ese título.
        // ──────────────────────────────────────────────────────────────
        if let deletion = detectDeleteByActivity(text: trimmed, lower: lower) {
            return deletion
        }

        // ──────────────────────────────────────────────────────────────
        // 3a. Vista general del día (eventos + tareas).
        // ──────────────────────────────────────────────────────────────
        if matches(lower, [
            "qué tengo hoy", "que tengo hoy",
            "qué hay hoy", "que hay hoy",
            "qué tengo agendado", "que tengo agendado",
            "qué sigue", "que sigue", "qué hago ahora", "que hago ahora",
            "qué más tengo", "que mas tengo",
            // Agregados 2026-05-26 (casos 22, 41 del 50-test):
            "qué tengo mañana", "que tengo mañana", "que tengo manana",
            "qué hay mañana", "que hay mañana",
            "no tengo nada hoy", "no tengo nada mañana",
            "muéstrame mis pendientes", "muestrame mis pendientes",
            "muéstrame mi día", "muestrame mi dia", "muéstrame el día",
            "ver mi día", "ver mi dia",
            "qué tengo en el día", "que tengo en el dia"
        ]) {
            return .reviewToday
        }

        // ──────────────────────────────────────────────────────────────
        // 3b. Revisar solo tareas pendientes.
        // ──────────────────────────────────────────────────────────────
        if matches(lower, [
            "revisa pendientes", "revisar pendientes",
            "qué tengo pendiente", "que tengo pendiente",
            "qué me queda pendiente", "que me queda pendiente",
            "qué me falta", "que me falta",
            "qué pendientes tengo", "que pendientes tengo",
            "qué cosas tengo pendiente", "que cosas tengo pendiente",
            "qué cosas tengo pendientes", "que cosas tengo pendientes",
            "qué tengo que hacer", "que tengo que hacer"
        ]) {
            return .reviewPending
        }

        // ──────────────────────────────────────────────────────────────
        // 4. Organizar el día.
        // ──────────────────────────────────────────────────────────────
        if matches(lower, [
            "organiza mi día", "organiza mi dia",
            "organiza el día", "organiza el dia",
            "organízame", "organizame",
            "planifica mi día", "planifica mi dia",
            "ordena mi día", "ordena mi dia",
            "ordéname el día", "ordename el dia",
            "ordéname la tarde", "ordename la tarde",
            "ordéname la mañana", "ordename la manana",
            "arma mi día", "arma mi dia",
            "ármame el día", "armame el dia",
            "acomoda mi día", "acomoda mi dia",
            // Agregados 2026-05-26 (caso 24 del 50-test):
            "organizar mi día", "organizar mi dia",
            "organizar el día", "organizar el dia",
            "ayúdame a organizar", "ayudame a organizar",
            "ordenar mi día", "ordenar mi dia"
        ]) {
            return .organizeDay
        }

        // ──────────────────────────────────────────────────────────────
        // 4.5. Chat emocional / pedido de ayuda. Si el texto expresa
        //      estado interior (estrés, cansancio, abrumo) o pide ayuda
        //      genérica, respondemos como chat humano antes de caer al
        //      flujo de createTask. Sin este chequeo, "me siento cansado
        //      pero tengo que avanzar" caía como tarea "Avanzar igual".
        // ──────────────────────────────────────────────────────────────
        if let emotional = detectEmotionalChat(lower) {
            return .smallTalk(reply: emotional)
        }

        // ──────────────────────────────────────────────────────────────
        // 5. Tarea explícita: "tengo que X", "recordarme/recuérdame X",
        //    "anota tarea X", "crea tarea X", verbos de quehacer
        //    ("comprar X", "llamar X", "responder X", "preparar X",
        //    "revisar X") cuando NO hay hora explícita.
        // ──────────────────────────────────────────────────────────────
        if let title = extractAfter(trimmed, triggers: [
            "crea tarea", "crea una tarea",
            "nueva tarea", "agrega tarea", "agregar tarea",
            "anota tarea", "anota:", "tarea:"
        ], allowedTrailingPunct: ":.") {
            if title.isEmpty { return .clarify(reason: .taskNeedsTitle) }
            let when = extractDateTime(from: lower)
            let recurrence = detectRecurrence(lower)
            return .createTask(
                title: cleanTaskTitle(title, when: when),
                dueDate: when,
                recurrence: recurrence,
                wantsReminder: wantsReminder
            )
        }

        // "tengo que X" / "recordarme X" / "recuérdame X" / "avísame X" → tarea
        let taskActionTriggers = [
            "tengo que ", "recordarme ", "recuérdame ", "recuerdame ",
            "no olvides ", "no olvidar ",
            "avísame ", "avisame ", "avísame que ", "avisame que "
        ]
        if let title = extractAfter(trimmed, triggers: taskActionTriggers) {
            if title.isEmpty { return .clarify(reason: .taskNeedsTitle) }
            // Si después del trigger hay hora explícita ("recuérdame buscar a
            // la Agustina tipo 20"), es un RECORDATORIO PUNTUAL (evento con
            // isReminder=true), no una tarea sin hora. Caer al flujo de
            // evento más abajo — sección 6 lo capturará por el verbo
            // ("buscar a ") y sección 8 por la hora libre. wantsReminder ya
            // está seteado por matching ("recuérdame").
            if !hasTimeMarker(lower) {
                let when = extractDateTime(from: lower)
                let recurrence = detectRecurrence(lower)
                return .createTask(
                    title: cleanTaskTitle(title, when: when),
                    dueDate: when,
                    recurrence: recurrence,
                    wantsReminder: wantsReminder
                )
            }
            // hasTimeMarker: continúa al flujo de evento abajo.
        }

        // ──────────────────────────────────────────────────────────────
        // 5.5. Rango horario explícito sin verbo trigger.
        //      "reunión de 5 a 7", "entreno de 6 a 8", "psiquiatra el
        //      jueves de 12 a 1". El patrón "de N a M" es señal suficiente
        //      de evento aunque el sustantivo no esté en eventTriggers.
        //      Detección early para no caer a clarify cuando hay un
        //      rango horario explícito claro. (Casos 6, 8, 10 del 50-test.)
        // ──────────────────────────────────────────────────────────────
        let hasNumericRange = lower.range(
            of: #"\bde\s+(?:la?s?\s+)?\d{1,2}(?::\d{2})?\s+a\s+(?:la?s?\s+)?\d{1,2}(?::\d{2})?\b"#,
            options: .regularExpression
        ) != nil
        if hasNumericRange, let when = extractDateTime(from: lower) {
            // Título: strippeamos el rango "de N a M" y la palabra de día.
            var titleRaw = stripDateTimeMarkers(stripLocationMarker(trimmed))
            // Quitar el "de N a M" residual (el strip anterior puede no
            // cubrir todas las variantes — ej. "de 5 a 7" sin "a las").
            let rangePattern = #"\bde\s+(?:la?s?\s+)?\d{1,2}(?::\d{2})?\s+a\s+(?:la?s?\s+)?\d{1,2}(?::\d{2})?\b"#
            titleRaw = titleRaw.replacingOccurrences(
                of: rangePattern, with: " ",
                options: [.regularExpression, .caseInsensitive]
            )
            titleRaw = stripFillers(titleRaw)
            let title = cleanupTitle(titleRaw)
            if !title.isEmpty {
                let location = extractLocation(from: trimmed)
                let section = detectSection(in: lower)
                let recurrence = detectRecurrence(lower)
                let explicitEnd = extractExplicitEndTime(from: lower, startTime: when)
                return .createEvent(
                    title: title, when: when, endTime: explicitEnd,
                    location: location, section: section,
                    wantsReminder: wantsReminder, recurrence: recurrence
                )
            }
        }

        // ──────────────────────────────────────────────────────────────
        // 6. Evento — verbos amplios para capturar lenguaje natural
        //    incluyendo informal ("salir a", "buscar a", "ir a").
        // ──────────────────────────────────────────────────────────────
        let eventTriggers = [
            "agenda", "agéndame", "agendame", "agendar",
            "agéndalo", "agendalo", "agéndala", "agendala",
            "ponme ", "ponme un ", "ponme una ", "ponme el ", "ponme la ",
            "crea evento", "crea un evento", "nuevo evento", "agrega evento",
            "reunión con", "reunion con",
            "tengo reunión", "tengo reunion",
            "tengo clase", "clase de", "clase con",
            "tengo prueba", "tengo parcial", "tengo examen", "tengo final",
            "tengo entrega",
            "tengo evento", "tengo cita", "tengo turno",
            "tengo médico", "tengo medico", "tengo doctor",
            "tengo dentista", "tengo terapia", "tengo kinesiólogo", "tengo kinesiologo",
            "tengo psicólogo", "tengo psicologo", "tengo psiquiatra",
            "salir a ", "salir con ", "salgo con ",
            "ir a ", "voy a ", "vamos a ",
            // Agregados 2026-05-26 (caso 29 del 50-test): "ir al X" / "voy
            // al X" — la contracción "al" no matcheaba "a " trigger.
            "ir al ", "voy al ", "vamos al ",
            "buscar a ", "ir a buscar ",
            "juntarme con ", "juntarnos con ", "junta con ", "me junto con ",
            "almuerzo con ", "cena con ", "desayuno con ", "café con "
        ]
        if matchesAny(lower, eventTriggers) {
            var title = extractEventTitle(trimmed, triggers: eventTriggers)
            let when = extractDateTime(from: lower)
            let location = extractLocation(from: trimmed)
            let section = detectSection(in: lower)
            let recurrence = detectRecurrence(lower)
            // Recovery: los triggers "tengo dentista/doctor/..." INCLUYEN el
            // sustantivo médico, así que extractEventTitle lo consume y deja el
            // título vacío. Sin esto, "tengo dentista el viernes a las 4 y
            // después comprar remedios" perdía el dentista (caía a clarify
            // vacío). Recuperamos el sustantivo del trigger.
            if title.isEmpty {
                let medicalNouns = ["dentista", "doctor", "médico", "medico",
                    "terapia", "cita", "turno", "kinesiólogo", "kinesiologo",
                    "psicólogo", "psicologo", "psiquiatra"]
                if let noun = medicalNouns.first(where: {
                    lower.range(of: "\\btengo \($0)\\b",
                                options: [.regularExpression, .caseInsensitive]) != nil
                }) {
                    title = noun.prefix(1).uppercased() + noun.dropFirst()
                }
            }
            if title.isEmpty {
                return .clarify(reason: .eventNeedsTitle)
            }
            // Distinguir trigger ACTIVO (usuario quiere AGENDAR un evento
            // ahora — debe preguntar hora si falta) vs PASIVO (usuario
            // describe una obligación pasiva — task con dueDate basta).
            // - Activos: "agenda", "agéndame", "ponme", "crea evento",
            //   "nuevo evento", "agrega evento". El usuario invoca a Nova
            //   a CREAR algo. Si falta hora, Nova debe preguntar →
            //   clarify(.eventNeedsTime/.eventNeedsDateTime) → guarda
            //   pending → user responde "a las 8" → completa el evento.
            // - Pasivos: "tengo X", "X con persona". El usuario menciona.
            //   Sin hora se trata como task (no requiere pregunta).
            let activeTriggers = [
                "agenda", "agéndame", "agendame", "agendar",
                "agéndalo", "agendalo", "agéndala", "agendala",
                "ponme", "crea evento", "crea un evento",
                "nuevo evento", "agrega evento"
            ]
            // Citas profesionales que típicamente requieren hora específica:
            // si el usuario las menciona sin hora, mejor preguntar que
            // crear task ambiguo. Cubre casos B "tengo dentista" del prompt.
            let medicalCueTriggers = [
                "tengo médico", "tengo medico", "tengo doctor",
                "tengo dentista", "tengo terapia",
                "tengo cita", "tengo turno",
                "tengo kinesiólogo", "tengo kinesiologo",
                "tengo psicólogo", "tengo psicologo", "tengo psiquiatra"
            ]
            let isActiveTrigger = matchesAny(lower, activeTriggers)
            let isMedicalCue = matchesAny(lower, medicalCueTriggers)
            let needsExactTime = isActiveTrigger || isMedicalCue

            if let partial = when {
                let hasExactTime = hasExactTimeMarker(lower)
                if !hasExactTime {
                    if needsExactTime {
                        // Appointment or explicit scheduling without a time → preguntar hora explícita.
                        // Caller persiste PendingClarification para que el
                        // siguiente turno "a las 8" complete el evento.
                        // Solo activos ("agenda reunión mañana") activan
                        // esto — médicos con día ya proveen contexto OK.
                        return .clarify(reason: .eventNeedsTime(
                            title: title, partialDate: partial
                        ))
                    }
                    // Pasivo o médico + día sin hora → task del día (sin
                    // freezar). "tengo dentista mañana" → task mañana es
                    // razonable, el usuario completará con hora después.
                    return .createTask(
                        title: cleanTaskTitle(title, when: partial),
                        dueDate: partial, recurrence: recurrence,
                        wantsReminder: wantsReminder
                    )
                }
                let explicitEnd = extractExplicitEndTime(from: lower, startTime: partial)
                return .createEvent(
                    title: title,
                    when: partial,
                    endTime: explicitEnd,
                    location: location,
                    section: section,
                    wantsReminder: wantsReminder,
                    recurrence: recurrence
                )
            }
            // Sin fecha tampoco.
            if needsExactTime {
                // "agenda reunión" / "tengo dentista" sin nada → preguntar día+hora.
                return .clarify(reason: .eventNeedsDateTime(title: title))
            }
            return .createTask(
                title: cleanTaskTitle(title, when: nil),
                dueDate: nil, recurrence: recurrence,
                wantsReminder: wantsReminder
            )
        }

        // ──────────────────────────────────────────────────────────────
        // 7. Quehaceres con verbo + complemento, sin "tengo que" explícito.
        //    Ej: "comprar materiales mañana", "llamar al dentista".
        //    Si hay hora → evento; si solo día o nada → tarea.
        // ──────────────────────────────────────────────────────────────
        let choreVerbs = [
            "comprar ", "llamar ", "responder ", "estudiar ",
            "preparar ", "revisar ", "leer ", "escribir ",
            "mandar ", "enviar ", "pagar ", "ordenar ", "limpiar ",
            // Agregados 2026-05-26 (50-case validation: 13, 15, 20):
            "hacer ", "avisar ", "avisarle ", "subir ",
            "terminar ", "entregar ", "buscar ", "armar ",
            "mandarle ", "enviarle ", "decirle ", "contarle "
            // NOTA (2026-05-27): "bajar " removido — extractAfter usa
            // búsqueda de substring (no word-bounded), por lo que "bajar "
            // matchea dentro de "trabajar en …" → seccion 7 toma el verbo
            // incorrecto y descarta "trabajar" del título. "Bajar" como
            // chore es raro; los pocos casos los maneja la sección 8.
        ]
        // Pre-check (user spec 2026-05-27): si el chore verb está al FINAL
        // como detalle de un evento previo ("cumpleaños de Urrutia a las 8
        // comprar regalo"), NO lo usemos como verbo principal — el
        // `extractEventDetail` ya lo capturará como subtítulo y queremos
        // que la sección 8 (evento puntual con hora) extraiga el título
        // verdadero ("Cumpleaños Urrutia"). Sin este guard, la sección 7
        // se quedaba con "Comprar regalo" como evento y perdía el evento real.
        //
        // Salvaguarda: SOLO skip cuando hay HORA EXACTA. Sin hora exacta
        // (solo franja "en la tarde"), el chore verb ES el evento principal
        // (la franja no construye un evento horario). Caso #28 legacy:
        // "hoy en la tarde estudiar para la prueba" → task estudiar, NO
        // clarify por falta de título.
        let shouldSkipChoreVerbs: Bool = {
            guard NovaActionNormalizer.extractEventDetail(from: trimmed).detail != nil else {
                return false
            }
            guard hasExactTimeMarker(lower) else { return false }
            let lowerForChore = trimmed.lowercased()
            for verb in choreVerbs {
                if let rng = lowerForChore.range(of: verb) {
                    let prefixCount = lowerForChore[..<rng.lowerBound]
                        .components(separatedBy: .whitespaces)
                        .filter { !$0.isEmpty }
                        .count
                    // ≥2 palabras antes del chore verb = es detalle, no
                    // verbo principal. "comprar pan" (0 palabras antes) →
                    // chore verb principal. "supermercado a las 7 comprar
                    // leche" (4 palabras antes) → detalle.
                    if prefixCount >= 2 { return true }
                }
            }
            return false
        }()
        if !shouldSkipChoreVerbs, let title = extractAfter(trimmed, triggers: choreVerbs) {
            if title.isEmpty { return .clarify(reason: .taskNeedsTitle) }
            let when = extractDateTime(from: lower)
            // Usar hora **exacta** (no franja). "hoy en la tarde estudiar"
            // tiene franja pero no hora — debe ser tarea, no evento 9am
            // inventado. Cubre caso 28 del 50-test.
            let hasExplicitTime = hasExactTimeMarker(lower)
            // Reconstruir el título incluyendo el verbo de chore (ej. "Comprar materiales").
            let verbUsed = firstMatchingTrigger(in: trimmed, triggers: choreVerbs) ?? ""
            let fullTitle = cleanTaskTitle(
                verbUsed.trimmingCharacters(in: .whitespacesAndNewlines) + " " + title,
                when: when
            )
            if hasExplicitTime, let date = when {
                let location = extractLocation(from: trimmed)
                let explicitEnd = extractExplicitEndTime(from: lower, startTime: date)
                let recurrence = detectRecurrence(lower)
                return .createEvent(
                    title: fullTitle,
                    when: date,
                    endTime: explicitEnd,
                    location: location,
                    section: .personal,
                    wantsReminder: wantsReminder,
                    recurrence: recurrence
                )
            }
            let recurrence = detectRecurrence(lower)
            return .createTask(title: fullTitle, dueDate: when, recurrence: recurrence, wantsReminder: wantsReminder)
        }

        // ──────────────────────────────────────────────────────────────
        // 7.5. Sustantivos comunes que SON la actividad sin verbo.
        //      "fútbol hoy", "gimnasio mañana", "carrete el viernes",
        //      "almuerzo con mi papá mañana". Si hay día pero NO hora →
        //      tarea con dueDate. Si hay hora exacta → evento. Cubre
        //      casos 11, 30, 50 del 50-test.
        // ──────────────────────────────────────────────────────────────
        let nounActivities = [
            "fútbol", "futbol", "tenis", "básquetbol", "basquetbol", "baloncesto",
            "natación", "natacion", "yoga", "pilates", "gym", "gimnasio",
            "entreno", "entrenamiento", "trote",
            "carrete", "fiesta", "previa", "junta",
            "almuerzo", "cena", "desayuno", "once", "merienda",
            "clases", "clase"
        ]
        let nounPattern = nounActivities.joined(separator: "|")
        let nounRegex = "\\b(\(nounPattern))\\b"
        if lower.range(of: nounRegex, options: [.regularExpression]) != nil {
            let when = extractDateTime(from: lower)
            // Hora exacta solamente: "carrete el viernes en la noche" tiene
            // franja pero no hora → task del día, no evento 9am inventado.
            let hasExplicitTime = hasExactTimeMarker(lower)
            // Encontrar el sustantivo concreto para usarlo de título.
            let foundNoun: String? = nounActivities.first(where: { noun in
                lower.range(of: "\\b\(noun)\\b", options: [.regularExpression]) != nil
            })
            let nounTitle = foundNoun.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Actividad"
            // Título COMPLETO (cabeza + calificador): "gym pierna" → "Gym
            // pierna" para que el subtítulo NO se pierda (downstream lo separa
            // con splitTitleSubtitle → Gym + Pierna). Si la limpieza deja solo
            // la cabeza ("gym a las 6"), cae al nounTitle. No tocamos el path
            // de tarea (sin hora) para no alterar "fútbol hoy".
            let fullTitle = NovaActionNormalizer.cleanTitle(trimmed)
            let eventTitle = fullTitle.lowercased().hasPrefix(foundNoun ?? "∅") ? fullTitle : nounTitle
            if hasExplicitTime, let date = when {
                // Hora explícita → evento puntual.
                let location = extractLocation(from: trimmed)
                let section = detectSection(in: lower)
                let explicitEnd = extractExplicitEndTime(from: lower, startTime: date)
                return .createEvent(
                    title: eventTitle, when: date, endTime: explicitEnd,
                    location: location, section: section,
                    wantsReminder: wantsReminder, recurrence: nil
                )
            }
            // Sin hora exacta (o sin marcador) → tarea con dueDate del día.
            // "fútbol hoy" / "gimnasio mañana" / "almuerzo con mi papá mañana".
            let dueDate = when
            return .createTask(
                title: nounTitle, dueDate: dueDate,
                recurrence: nil, wantsReminder: wantsReminder
            )
        }

        // ──────────────────────────────────────────────────────────────
        // 8. Solo hora/fecha sin verbo, en frases cortas → asumir evento.
        //    Ej: "mañana 12 con Juan" → evento "Con Juan" mañana 12:00.
        //
        //    Si Nova preguntó algo antes (clarify) y guardó `pendingTitle`,
        //    completamos la acción con ese título — esto resuelve el flujo:
        //      "ir a buscar agustina en 20"
        //      → "¿20:00 o en 20 min?"
        //      → "a las 20" → crea «Buscar a Agustina» hoy 20:00.
        // ──────────────────────────────────────────────────────────────
        if let when = extractDateTime(from: lower), hasTimeMarker(lower) {
            // Limpieza completa del título: además de stripDateTime y
            // stripLocation, también quitamos triggers de recordatorio
            // ("acuérdame", "recuérdame", "no olvides") y fillers
            // ("porfa", "agéndame") para que "acuérdame probar
            // notificación en 1 minuto" devuelva título "Probar notificación"
            // y no "Acuérdame probar notificación".
            var titleRaw = stripDateTimeMarkers(stripLocationMarker(trimmed))
            titleRaw = stripReminderTriggers(titleRaw)
            titleRaw = stripFillers(titleRaw)
            let title = cleanupTitle(titleRaw)
            let location = extractLocation(from: trimmed)
            let section = detectSection(in: lower)
            let recurrence = detectRecurrence(lower)
            if title.isEmpty {
                if context.pendingIsActive, let pending = context.pendingClarification,
                   let proposedTitle = pending.proposedTitle, !proposedTitle.isEmpty {
                    let explicitEnd = extractExplicitEndTime(from: lower, startTime: when)
                    return .createEvent(
                        title: proposedTitle,
                        when: when,
                        endTime: explicitEnd,
                        location: location ?? pending.proposedLocation ?? context.lastLocation,
                        section: section ?? pending.proposedSection ?? context.lastSection,
                        wantsReminder: wantsReminder || pending.wantsReminder,
                        recurrence: recurrence
                    )
                }
                return .clarify(reason: .eventNeedsTitle)
            }
            let explicitEnd = extractExplicitEndTime(from: lower, startTime: when)
            return .createEvent(
                title: title,
                when: when,
                endTime: explicitEnd,
                location: location,
                section: section,
                wantsReminder: wantsReminder,
                recurrence: recurrence
            )
        }

        // ──────────────────────────────────────────────────────────────
        // 9. Small talk.
        // ──────────────────────────────────────────────────────────────
        if matches(lower, ["hola", "buenas", "buen día", "buen dia", "qué tal", "que tal"]) {
            return .smallTalk(reply: randomGreeting())
        }
        if matches(lower, [
            "gracias", "perfecto", "dale", "ok ", "listo",
            "genial", "buenísimo", "buenisimo"
        ]) || lower == "ok" {
            return .smallTalk(reply: randomAcknowledgment())
        }

        // 10. Sin pistas → clarify. Chat emocional ya se chequeó en
        //     sección 4.5 — no lo repetimos acá.
        return .clarify(reason: .unclear)
    }

    /// Si el texto incluye un selector de tema ("de la universidad",
    /// "del trabajo", "de la casa", etc.), devuelve la lista de keywords
    /// fuzzy + label humana. Usado por reviewPending para filtrar tareas.
    /// Conservador: solo 3 temas comunes con vocabulario rico — universidad,
    /// trabajo, personal/familia. Si no matchea ninguno, devuelve nil.
    static func topicKeywords(in lower: String) -> (label: String, keywords: [String])? {
        let universityTriggers = [
            "de la universidad", "de la u", "de la facultad", "de la facu",
            "del colegio", "de la escuela", "de los ramos", "del ramo",
            "de mis clases", "de las clases", "del curso", "de los cursos",
            "del semestre", "de mis profesores", "de los profesores"
        ]
        let workTriggers = [
            "del trabajo", "de la pega", "de la oficina", "del laburo",
            "de mi equipo", "del proyecto"
        ]
        let personalTriggers = [
            "de la casa", "del hogar", "de la familia", "de mis hijos",
            "personales", "de lo personal", "para mí", "para mi"
        ]
        if universityTriggers.contains(where: { lower.contains($0) }) {
            return ("universidad", [
                "universidad", "facultad", "facu", "ramo", "ramos",
                "clase", "clases", "asignatura", "profesor", "profesores",
                "canvas", "asistencia", "notas", "nota", "planilla",
                "certificado", "examen", "parcial", "entrega", "tp",
                "trabajo grupal", "trabajos grupales", "estudiar",
                "comunicación", "lenguaje", "arte", "matemáticas",
                "cálculo", "calculo", "química", "quimica", "física",
                "fisica", "biología", "biologia", "juan"  // del caso real
            ])
        }
        if workTriggers.contains(where: { lower.contains($0) }) {
            return ("trabajo", [
                "trabajo", "oficina", "pega", "laburo", "jefe", "jefa",
                "equipo", "proyecto", "reunión", "reunion", "meeting",
                "cliente", "deadline", "entrega", "stand-up", "standup",
                "review", "presentación", "presentacion"
            ])
        }
        if personalTriggers.contains(where: { lower.contains($0) }) {
            return ("lo personal", [
                "casa", "familia", "hijos", "pareja", "amigo", "amiga",
                "hermano", "hermana", "padre", "madre", "papá", "papa",
                "mamá", "mama", "personal", "salud", "doctor", "médico",
                "medico", "cita", "compra", "compras", "regalo"
            ])
        }
        return nil
    }

    /// Detecta estado emocional o pedido de ayuda general en lenguaje
    /// natural. Devuelve un reply empático si matchea, nil si no.
    /// Mantener conservador: solo palabras claras de estado interior.
    private static func detectEmotionalChat(_ lower: String) -> String? {
        let burnoutMarkers = [
            "colapsado", "colapsada", "agotado", "agotada",
            "abrumado", "abrumada", "estresado", "estresada",
            "saturado", "saturada", "quemado", "quemada",
            "no doy más", "no doy mas", "no puedo más", "no puedo mas",
            "estoy mal", "estoy peor"
        ]
        let tiredMarkers = [
            "cansado", "cansada", "exhausto", "exhausta",
            "sin energía", "sin energia", "sin pilas",
            "muerto de sueño", "muerto de sueno"
        ]
        let stuckMarkers = [
            "no sé qué hacer", "no se que hacer",
            "no sé por dónde", "no se por donde",
            "no sé qué priorizar", "no se que priorizar",
            "ayúdame a", "ayudame a",
            "qué debería hacer", "que deberia hacer"
        ]
        let containsAny: ([String]) -> Bool = { triggers in
            triggers.contains { lower.contains($0) }
        }
        if containsAny(burnoutMarkers) {
            return Self.pick([
                "Te escucho. Cuéntame qué tienes encima hoy y vemos qué se puede mover. Si quieres, partimos por 2 prioridades concretas.",
                "Vamos por partes. Dime las 2-3 cosas más urgentes y empezamos por una sola. Lo demás puede esperar.",
                "Tranquilo, lo vemos juntos. ¿Qué te pesa más ahora mismo: las clases, una entrega, algo pendiente con alguien?"
            ])
        }
        if containsAny(tiredMarkers) {
            return Self.pick([
                "Entiendo. Si vas a avanzar igual, mejor con un bloque corto y realista. Dime una sola cosa para hoy y la dejamos lista.",
                "Te entiendo. ¿Qué necesitas mover sí o sí hoy? Lo demás lo posponemos sin culpa.",
                "Si estás cansado, mejor poco y bien. ¿Hay una sola tarea que sí o sí tiene que pasar hoy?"
            ])
        }
        if containsAny(stuckMarkers) {
            return Self.pick([
                "Cuéntame qué tienes pendiente y lo ordenamos por urgencia. Puedo proponerte un plan.",
                "Dime 2 o 3 cosas que tienes encima y empezamos por la más importante.",
                "Cuéntame lo que tienes y vemos qué hacer primero."
            ])
        }
        return nil
    }

    /// String libre para el chat. Reusa `parse` para entender el mensaje y
    /// elige una respuesta variada en base al intent. Distinto del flujo
    /// inline: acá no ejecutamos acciones, solo respondemos textualmente.
    static func reply(to text: String, context: NovaContext = NovaContext()) -> String {
        let intent = parse(text, context: context)
        switch intent {
        case .createTask(let title, let dueDate, let recurrence, let wantsReminder):
            let recBit = recurrence.map { " (\($0.label) — la recurrencia queda preparada para más adelante)" } ?? ""
            let dueBit = dueDate.map { " para el \(DateFormatters.weekdayDay.string(from: $0).lowercased())" } ?? ""
            // Si el usuario dijo "acuérdame" + tarea, le explicamos por qué no habrá
            // notif: las tareas no envían aviso. Mensaje honesto, no promesa futura.
            let remBit = wantsReminder ? " Como tarea no envía aviso al iPhone — si quieres que te avise, mejor agéndalo como evento con hora." : ""
            return Self.pick([
                "Anoto «\(title)»\(dueBit) como tarea\(recBit).\(remBit)",
                "Listo, agrego «\(title)»\(dueBit) a tus tareas\(recBit).\(remBit)",
                "La meto como tarea\(dueBit)\(recBit). Si quieres cambiar la prioridad, dime.\(remBit)"
            ])
        case .createEvent(let title, let when, _, let location, let section, _, _, _, _):
            let timeBit = when.map { "el \(DateFormatters.weekdayDay.string(from: $0).lowercased()) a las \(DateFormatters.hourMinute.string(from: $0))" } ?? "cuando me digas"
            let placeBit = location.map { " en \($0)" } ?? ""
            let sectionBit = section.map { " (\($0.displayName.lowercased()))" } ?? ""
            // Antes el copy decía "Las notificaciones inteligentes están en
            // preparación" — mentira: el evento creado con "acuérdame" SÍ
            // programa notificación local. Mejor decir nada extra acá: el
            // path local que crea el evento (`applyLocalNovaIntent`) confirma
            // explícitamente "con aviso N min antes" cuando hay offset, y la
            // notif igualmente dispara al startTime si no.
            return Self.pick([
                "Agendo «\(title)»\(placeBit) \(timeBit)\(sectionBit).",
                "Listo, evento «\(title)» \(timeBit)\(placeBit)\(sectionBit).",
                "Va «\(title)» \(timeBit)\(placeBit)\(sectionBit). Si quieres cambiar algo, dime."
            ])
        case .correctLastEvent(let modifier):
            switch modifier {
            case .shiftDays(let off) where off == 1:
                return "Perfecto, lo muevo para mañana."
            case .shiftDays:
                return "Listo, cambio el día."
            case .setTime(let h, let m):
                return "Cambio la hora a \(String(format: "%02d:%02d", h, m))."
            case .setLocation(let loc):
                return "Anoto la ubicación: \(loc)."
            case .setTitle(let newTitle):
                return "Actualizo el título a «\(newTitle)»."
            }
        case .convertLastToTask:
            return "Lo paso a tareas."
        case .deleteLastItem:
            return "Listo, lo elimino."
        case .deleteEventByActivity(let activity):
            return "Borro «\(activity)» de tu agenda."
        case .rescheduleEventByActivity(let activity, let hour, let minute):
            return "Muevo «\(activity)» a las \(String(format: "%02d:%02d", hour, minute))."
        case .attachReminderToEvent(let activity, let offsetMinutes, _):
            let offsetLabel = offsetMinutes < 60
                ? "\(offsetMinutes) min antes"
                : (offsetMinutes % 60 == 0 ? "\(offsetMinutes/60) h antes" : "\(offsetMinutes/60) h \(offsetMinutes%60) min antes")
            return "Pongo aviso \(offsetLabel) en «\(activity)»."
        case .proposeActionPlan(let actions):
            return "Tengo \(actions.count) acciones para anotar. Confírmame «sí, agrégalas» y las dejo en tu lista."
        case .confirmActionPlan:
            return "Anoto las tareas que te propuse."
        case .annotateTaskCorrection(let subject, _):
            return "Anoto la corrección sobre «\(subject)»."
        case .annotateDependency(let prerequisite, let dependent):
            return "Anoto que primero hay que «\(prerequisite)» antes de «\(dependent)»."
        case .organizeDay:
            return Self.pick([
                "Cuéntame qué quieres lograr hoy y armamos el día juntos.",
                "Dime tus 2 o 3 prioridades de hoy y las acomodamos.",
                "¿Qué tienes pendiente y qué te urge? Lo ordenamos."
            ])
        case .reviewPending:
            return Self.pick([
                "Tus tareas están en la pestaña Tareas.",
                "Míralas en Tareas. Si quieres que las reorganice, dime «organiza mi día».",
                "Lo tienes todo en Tareas. ¿Las priorizamos por urgencia?"
            ])
        case .reviewToday:
            return Self.pick([
                "Mira Hoy para ver tu agenda completa del día.",
                "Tu día está en Hoy. ¿Quieres que te ayude a organizarlo?",
                "Lo tienes todo en Hoy. ¿Hay algo que quieras mover o priorizar?"
            ])
        case .askAboutDemo:
            return "Los ejemplos solo aparecen mientras no tengas datos tuyos. Apenas crees tu primer evento o tarea, se reemplazan automáticamente. También puedes borrarlos uno por uno."
        case .smallTalk(let reply):
            return reply
        case .clarify(.taskNeedsTitle):
            return "Cuéntame qué tarea quieres anotar. Por ejemplo: «crea tarea estudiar cálculo»."
        case .clarify(.eventNeedsTitle):
            return "¿Qué quieres agendar? Dime el nombre del evento y, si lo tienes, día y hora. Ej: «agenda reunión con Juan mañana a las 12»."
        case .clarify(.eventNeedsTime(let title, let date)):
            let day = DateFormatters.weekdayDay.string(from: date).lowercased()
            return "Tengo «\(title)» para el \(day). ¿A qué hora lo dejo? Si es por la tarde, dime «a las 5 PM» o «a las 17:00»."
        case .clarify(.eventNeedsDateTime(let title)):
            return "Tengo «\(title)» listo para agendar. Dime el día y la hora — por ejemplo «mañana a las 17» o «el lunes a las 9 AM»."
        case .clarify(.noContext):
            return "Cuéntame un poco más — ¿quieres que agende algo nuevo, edite un bloque que ya tienes, o que te ayude a ordenar el día?"
        case .clarify(.unclear):
            return Self.pick([
                "Cuéntame con más detalle qué quieres. Puedo crearte una tarea, agendar un evento, o ayudarte a ordenar el día — dime cuál encaja.",
                "Dime un poco más y lo armo. Por ejemplo: «crea tarea estudiar cálculo», «agenda fútbol mañana a las 5» u «organiza mi día».",
                "Me falta contexto para hacerlo bien. ¿Quieres que lo deje como tarea, como evento con hora, o que te ayude a ordenar el día?"
            ])
        }
    }

    // MARK: - Variations (chat más vivo, menos repetitivo)

    private static func randomGreeting() -> String {
        Self.pick([
            "Hola. ¿Qué necesitas hoy?",
            "Aquí estoy. ¿En qué te ayudo?",
            "Hola. Dime qué hacer y lo armo."
        ])
    }

    private static func randomAcknowledgment() -> String {
        Self.pick([
            "Listo. Si cambias de idea, dime.",
            "Perfecto. Cualquier cosa estoy aquí.",
            "Bien. Lo dejo así."
        ])
    }

    private static func pick(_ options: [String]) -> String {
        options.randomElement() ?? options.first ?? ""
    }

    // MARK: - Heurísticas de parsing

    /// Detecta "borra/elimina/quita X" donde X es el nombre aproximado de un
    /// evento existente. Devuelve nil si el remainder es un pronombre contextual
    /// (manejado en step 0), o si menciona "demo/ejemplo" (manejado en step 2).
    ///
    /// Antes (BUG-USER 2026-05-19): "borra lo de estudiar comunicación" caía al
    /// flujo de createTask y terminaba creando una tarea con ese título — el
    /// opuesto de lo pedido. Ahora se devuelve un intent dedicado que el
    /// `applyLocalNovaIntent` resuelve vía fuzzy-match contra eventos reales.
    static func detectDeleteByActivity(text: String, lower: String) -> NovaIntent? {
        // Patrón: comando borra/elimina/quita/saca + (opcional artículo) + sustantivo
        let pattern = #"^\s*(?:b[oó]rra(?:me|le|lo)?|elimina(?:me|le|lo)?|qu[ií]ta(?:me|le|lo)?|s[aá]ca(?:me|le|lo)?|borrar|eliminar|quitar|sacar)\s+(?:lo\s+de\s+|la\s+|el\s+|los\s+|las\s+)?(.+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 2 else { return nil }
        let remainder = ns.substring(with: match.range(at: 1))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rmLower = remainder.lowercased()
        // Pronombres puros → step 0 ya los maneja como deleteLastItem.
        let pronouns: Set<String> = ["lo", "eso", "esto", "ese", "esa", "aquello", "todo", "esos"]
        if pronouns.contains(rmLower) { return nil }
        // Demo/ejemplo → step 2 ya los maneja.
        if rmLower.contains("ejemplo") || rmLower.contains("demo") { return nil }
        // Limpiar título con el mismo pipeline que usamos para crear.
        let activity = NovaActionNormalizer.cleanTitle(remainder)
        guard !activity.isEmpty else { return nil }
        return .deleteEventByActivity(activity: activity)
    }

    /// Detecta "mueve/cambia/pasa X a las Y" donde X es título aproximado de un
    /// evento existente. Sin esta detección, el flujo caía al createEvent y
    /// duplicaba (BUG-USER 2026-05-19: "mueve fútbol a las 5" → creó "Mueve
    /// fútbol" 17:00 en vez de mover el existente).
    static func detectRescheduleByActivity(text: String, lower: String) -> NovaIntent? {
        let leadingVerbs: [String] = [
            "muévelo", "muevelo", "muévela", "muevela",
            "mueve",
            "cámbialo", "cambialo", "cámbiale", "cambiale",
            "cambia",
            "pasa", "p[aá]sala", "pasala", "p[aá]salo", "pasalo",
            "edita", "ed[ií]tale", "editale",
            "reagenda", "reag[eé]ndame", "reagendame"
        ]
        // Encontrar el verbo de inicio (case-insensitive, word boundary).
        var matchedVerb: String? = nil
        for v in leadingVerbs {
            let vPattern = "^\\s*" + v + "\\b"
            if lower.range(of: vPattern, options: .regularExpression) != nil {
                matchedVerb = v
                break
            }
        }
        guard let verb = matchedVerb else { return nil }
        // Sustraer la parte después del verbo.
        let verbRegex = "^\\s*" + verb + "\\s+"
        guard let verbRange = lower.range(of: verbRegex, options: .regularExpression) else { return nil }
        let afterVerbLower = String(lower[verbRange.upperBound...])
        let afterVerbOriginal = String(text[verbRange.upperBound...])
        // Encontrar el anchor temporal "a las/a la/para las/para la".
        let timeAnchorRegex = #"\b(?:a\s+la?s?|para\s+la?s?|para\s+el)\s+"#
        guard let anchorRange = afterVerbLower.range(of: timeAnchorRegex, options: .regularExpression) else { return nil }
        let activityPart = String(afterVerbOriginal[..<anchorRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !activityPart.isEmpty else { return nil }
        // Extraer la hora del trailing.
        let timePart = String(afterVerbLower[anchorRange.lowerBound...])
        guard let (h, m) = extractHourMinute(from: timePart) else { return nil }
        // Limpiar el título de la actividad.
        let activity = NovaActionNormalizer.cleanTitle(activityPart)
        guard !activity.isEmpty else { return nil }
        return .rescheduleEventByActivity(activity: activity, hour: h, minute: m)
    }

    /// Detecta si el turno responde afirmativamente a una propuesta
    /// pendiente. Conservador: solo respuestas cortas y claras.
    /// "sí, agrégalas como tareas" / "dale" / "perfecto" / "agrégalo" /
    /// "ok, agrégalas" → true. "sí pero" / textos largos → false (caller
    /// debe seguir parseo normal).
    static func matchesAffirmativeConfirmation(_ lower: String) -> Bool {
        let trimmed = lower.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 60 else { return false }
        let triggers: [String] = [
            "sí", "si,", "si.", "sí.", "sí,",
            "sí, agré", "si, agre", "sí, agrega", "si, agrega",
            "sí, dale", "si, dale",
            "agrégalo", "agregalo", "agrégalas", "agregalas",
            "agrégala", "agregala", "agrégame", "agregame",
            "agrégalas como tareas", "agregalas como tareas",
            "agrégalo como tareas", "agregalo como tareas",
            "dale", "dale nomás", "dale nomas",
            "ok,", "ok.", "okey", "okay",
            "listo,", "listo.", "perfecto", "bueno,",
            "hazlo", "hacelo", "hagámoslo", "hagamoslo",
            "confirma", "confirmar"
        ]
        if triggers.contains(where: { trimmed.hasPrefix($0) }) { return true }
        // "sí" solo, o "si" solo.
        if trimmed == "sí" || trimmed == "si" || trimmed == "sii" || trimmed == "ok" || trimmed == "dale" {
            return true
        }
        return false
    }

    /// Detecta si `text` contiene una lista de acciones independientes
    /// (típicamente pegada por el usuario desde un correo/Notion/chat).
    /// Heurística: 3+ líneas no vacías que arrancan con verbo imperativo
    /// O 3+ enunciados separados por saltos / "; " / "1." "2.". Devuelve
    /// las acciones extraídas o nil si no parece plan.
    ///
    /// NO toca títulos sensibles aquí — eso lo hace `proposedTaskFromLine`.
    static func detectActionPlan(text: String) -> [ProposedTaskAction]? {
        // Primer corte: si tiene <30 caracteres O no contiene ningún
        // separador → no es plan.
        guard text.count >= 30 else { return nil }
        let hasMultipleLines = text.contains("\n")
        let hasNumberedList = text.range(of: #"(?m)^\s*\d+[\.\)]\s"#, options: .regularExpression) != nil
        let hasBulletList = text.range(of: #"(?m)^\s*[\u{2022}\-\*]\s"#, options: .regularExpression) != nil
        guard hasMultipleLines || hasNumberedList || hasBulletList else { return nil }

        // Split por líneas; ignorar líneas vacías o headers ("Acciones tuyas:" / "Lista:").
        let rawLines = text.components(separatedBy: CharacterSet.newlines)
        var lines: [String] = []
        for line in rawLines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedLine.isEmpty { continue }
            // Ignorar headers tipo "Acciones tuyas:", "Pendientes:", "Lista:".
            let isHeader = trimmedLine.range(
                of: #"^(?:acciones|pendientes|lista|tareas|to-?do|hacer|notas)\b.*:?\s*$"#,
                options: [.regularExpression, .caseInsensitive]
            ) != nil
            if isHeader { continue }
            // Quitar marcadores de bullet/número del inicio.
            let cleaned = trimmedLine
                .replacingOccurrences(
                    of: #"^\s*(?:\d+[\.\)]|[\u{2022}\-\*])\s*"#,
                    with: "",
                    options: .regularExpression
                )
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if cleaned.count >= 6 {
                lines.append(cleaned)
            }
        }
        guard lines.count >= 3 else { return nil }

        // Verificar que al menos 3 líneas tengan estructura de acción
        // (verbo imperativo / infinitivo al inicio o cerca). Si no, no es
        // un plan — puede ser un párrafo común.
        let actionVerbs: [String] = [
            "hablar", "revisar", "enviar", "escribir", "evaluar", "conversar",
            "preparar", "llamar", "pedir", "mandar", "estudiar", "leer",
            "comprar", "buscar", "agendar", "anotar", "investigar", "armar",
            "ordenar", "limpiar", "completar", "terminar", "responder",
            "decidir", "elegir", "planificar", "planear", "organizar",
            "contactar", "coordinar", "confirmar", "revisarse", "iniciar"
        ]
        let linesWithVerb = lines.filter { line in
            let lowerLine = line.lowercased()
            return actionVerbs.contains { verb in
                lowerLine.hasPrefix(verb) || lowerLine.hasPrefix(verb + "se ")
                    || lowerLine.contains(" " + verb + " ")
            }
        }
        guard linesWithVerb.count >= max(3, lines.count / 2) else { return nil }

        // Convertir cada línea en ProposedTaskAction.
        var actions: [ProposedTaskAction] = []
        for line in lines {
            if let action = proposedTaskFromLine(line) {
                actions.append(action)
            }
            if actions.count >= 12 { break }  // cap defensivo
        }
        return actions.isEmpty ? nil : actions
    }

    /// Convierte una línea de plan en ProposedTaskAction. Hace:
    /// - Extrae verbo + objeto principal como título corto.
    /// - El resto va a notas.
    /// - Detecta referencias sensibles (psiquiatra, terapia, medicamentos)
    ///   y usa título genérico ("Pedir certificado médico") con el detalle
    ///   en notas.
    /// - Asigna prioridad/categoría heurística.
    static func proposedTaskFromLine(_ line: String) -> ProposedTaskAction? {
        let trimmedLine = line.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!? "))
        guard !trimmedLine.isEmpty else { return nil }
        let lower = trimmedLine.lowercased()

        // Detección sensitive — "psiquiatra/psicólogo/medicamentos" en un
        // texto sobre certificado/salud → título genérico discreto.
        let mentionsTherapist = lower.contains("psiquiatra") || lower.contains("psicologo")
            || lower.contains("psicólogo") || lower.contains("psicóloga")
        let mentionsCertificate = lower.contains("certificado") || lower.contains("certificate")
        let mentionsMedication = lower.contains("medicamento") || lower.contains("medicación")
            || lower.contains("medicacion") || lower.contains("tratamiento")

        let title: String
        let notes: String?
        if mentionsTherapist && (mentionsCertificate || mentionsMedication) {
            title = "Pedir certificado médico"
            notes = trimmedLine
        } else {
            // Heurística simple: cortar la línea en la primera coma fuerte,
            // o en " para que" / " con el fin de" / " porque", para que el
            // título quede breve. Si la línea es corta (≤ 70 chars), usar
            // toda la línea como título.
            if trimmedLine.count <= 70 {
                title = capitalizeFirstSpanish(trimmedLine)
                notes = nil
            } else {
                let cutMarkers = [
                    ", para ", " para que ", " con el fin de ", " porque ",
                    ", con copia", ", mencionando", ", incluyendo"
                ]
                var cutIndex: String.Index? = nil
                for marker in cutMarkers {
                    if let r = trimmedLine.range(of: marker) {
                        if cutIndex == nil || r.lowerBound < cutIndex! {
                            cutIndex = r.lowerBound
                        }
                    }
                }
                if let idx = cutIndex {
                    title = capitalizeFirstSpanish(String(trimmedLine[..<idx]))
                    notes = String(trimmedLine[idx...])
                        .trimmingCharacters(in: CharacterSet(charactersIn: " ,."))
                } else {
                    // Cortar en la palabra ≤ 60 chars manteniendo verbo + obj.
                    let words = trimmedLine.split(separator: " ")
                    var built = ""
                    for w in words {
                        if (built.count + w.count + 1) > 60 { break }
                        if !built.isEmpty { built += " " }
                        built += String(w)
                    }
                    title = capitalizeFirstSpanish(built)
                    notes = trimmedLine
                }
            }
        }

        // Prioridad heurística:
        let priority: TaskPriority
        if lower.contains("urgente") || lower.contains("importante") || lower.contains("urgentemente")
            || mentionsCertificate || lower.contains("enviar") || lower.contains("entregar") {
            priority = .alta
        } else if lower.contains("evaluar") || lower.contains("conversar") || lower.contains("decidir") {
            priority = .media
        } else {
            priority = .alta  // default alta para acciones de un plan
        }

        // Categoría heurística. TaskCategory representa urgencia
        // (hoy/semana/algunDia). Para el plan extraction usamos .hoy
        // porque:
        //   1. La beta no tiene una vista dedicada para tareas de "esta
        //      semana", así que .semana las dejaba invisibles.
        //   2. Las tareas de un plan suelen ser cosas en las que el user
        //      quiere trabajar pronto, no archivar.
        //   3. Si el usuario quiere postergar, el comando "qué me queda
        //      pendiente" las muestra y puede moverlas.
        let category: TaskCategory = .hoy

        return ProposedTaskAction(
            title: title,
            notes: notes,
            priority: priority,
            category: category,
            subtasks: []
        )
    }

    /// Capitaliza primera letra respetando acentos.
    private static func capitalizeFirstSpanish(_ s: String) -> String {
        guard let first = s.first else { return s }
        return first.uppercased() + s.dropFirst()
    }

    /// Detecta frases que ATRIBUYEN un reminder a un evento existente sin
    /// crear uno nuevo. Ej:
    ///   - "ponle recordatorio media hora antes al fútbol"
    ///   - "agrégale aviso 30 min antes a la reunión"
    ///   - "el recordatorio del fútbol es media hora antes"
    ///   - "cambia el aviso de la reunión a 1 hora antes"
    ///
    /// Para que matchee, el texto debe:
    /// 1. Tener un verbo de attach (ponle/pon/agrégale/agrega/cambia + recordatorio/aviso/alerta)
    ///    O ser de la forma "el (recordatorio|aviso) (de|del) Y es X antes".
    /// 2. Tener un offset extraíble ("X min antes", "media hora antes").
    /// 3. Tener un activity name después del marcador "al/del/a la/de la".
    ///
    /// Si cualquier paso falla → nil → caller cae al createEvent normal.
    /// El caller resuelve el evento con `findEventByApproxTitle`; si no
    /// encuentra match, devuelve mensaje claro al usuario en vez de crear
    /// un duplicado.
    static func detectAttachReminderToEvent(text: String, lower: String) -> NovaIntent? {
        // Paso 1: identificar verbo de attach + activity.
        // Probamos 3 formas en orden de especificidad.
        let activityRaw: String?
        // Forma A: "el (recordatorio|aviso|alerta) (de|del) <activity> es ..."
        // Captura group 1 = activity hasta " es ".
        let formA = #"el\s+(?:recordatorio|aviso|alerta)\s+(?:de\s+la|de\s+los|de\s+las|de|del)\s+(.+?)\s+es\s+"#
        if let m = firstCaptureGroup(in: lower, pattern: formA, captureGroupIndex: 1) {
            activityRaw = m
        } else {
            // Forma B: "(ponle|pon|agrégale|agregale|agrega|métele|metele|cambia|cámbiale|cambiale)
            //           (el|un)?\s*(recordatorio|aviso|alerta|alarma) ... (al|del|a la|a los|a las|de la|de) <activity>"
            // Captura el activity como TODO lo que viene después de "al/del/a la/de la/de".
            let formB = #"(?:ponle|pon|agr[eé]gale|agregale|agrega|m[eé]tele|metele|p[oó]ngale|pongale|cambia|c[aá]mbiale|cambiale)\s+(?:el\s+|un\s+|una\s+)?(?:recordatorio|aviso|alerta|alarma)\b.*?\b(?:al|del|de\s+la|de\s+los|de\s+las|a\s+la|a\s+los|a\s+las|de)\s+(.+?)\s*$"#
            if let m = firstCaptureGroup(in: lower, pattern: formB, captureGroupIndex: 1) {
                activityRaw = m
            } else {
                activityRaw = nil
            }
        }
        guard let rawActivity = activityRaw, !rawActivity.isEmpty else { return nil }

        // Paso 2: offset numérico.
        guard let offset = NovaActionNormalizer.extractReminderOffset(from: text) else { return nil }

        // Paso 3: limpiar activity. cleanTitle también remueve "X min antes" si
        // el regex de form-B capturó algo como "fútbol 30 min antes" (raro pero
        // posible cuando el orden de la frase invierte).
        let activity = NovaActionNormalizer.cleanTitle(rawActivity)
        guard !activity.isEmpty else { return nil }

        // Paso 4: nota custom (opcional). Solo si el patrón "antes de <X>"
        // está presente — ej. "ponle aviso 30 min antes de salir al fútbol"
        // → note="Salir". Hoy no es común para attach, pero lo soportamos.
        let note: String?
        if let detail = NovaActionNormalizer.extractReminderOffsetAndNote(from: text),
           detail.offsetMinutes == offset {
            note = detail.note
        } else {
            note = nil
        }
        return .attachReminderToEvent(activity: activity, offsetMinutes: offset, note: note)
    }

    /// Detecta "la X no era [old], era [new]" / "el X no era para [old],
    /// era para [new]" / "X no era con [old], era con [new]". Captura el
    /// sujeto X (lo que el user quiere corregir) y la corrección.
    /// Conservador: requiere "no era" + "era" en la misma oración.
    static func detectTaskCorrection(text: String, lower: String) -> NovaIntent? {
        // Patrón flexible. Captura el sujeto (entre "la/el" y "no era"),
        // y la nueva info (después de "era ").
        let patterns: [String] = [
            #"^\s*(?:la|el|los|las)\s+(.+?)\s+no\s+era\s+(?:para|con|de)?\s*(.+?),\s*era\s+(?:para|con|de)?\s*(.+?)\s*$"#,
            #"^\s*(.+?)\s+no\s+era\s+(?:para|con|de)?\s*(.+?),\s*era\s+(?:para|con|de)?\s*(.+?)\s*$"#
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let ns = text as NSString
            guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
                  m.numberOfRanges >= 4 else { continue }
            let subject = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            let oldValue = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            let newValue = ns.substring(with: m.range(at: 3)).trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!?"))
            if subject.isEmpty || oldValue.isEmpty || newValue.isEmpty { continue }
            // Filtrar falsos positivos: sujetos muy genéricos / pronombres.
            let pronouns: Set<String> = ["eso", "esto", "ese", "esa", "aquello"]
            if pronouns.contains(subject.lowercased()) { continue }
            let correctionNote = "Era para \(newValue), no para \(oldValue)."
            return .annotateTaskCorrection(subject: subject, correctionNote: correctionNote)
        }
        return nil
    }

    /// Detecta "antes de [acción] necesito/tengo que [prerrequisito]" o
    /// "primero [prerrequisito], después [acción]". Captura los 2 títulos
    /// para anotar una dependencia informativa.
    static func detectDependency(text: String, lower: String) -> NovaIntent? {
        // Patrón A: "antes de X (necesito|tengo que|debo) Y".
        let patternA = #"^\s*antes\s+de\s+(.+?),?\s+(?:necesito|tengo\s+que|debo|hay\s+que|necesitamos)\s+(.+?)\s*$"#
        if let regex = try? NSRegularExpression(pattern: patternA, options: [.caseInsensitive]) {
            let ns = text as NSString
            if let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
               m.numberOfRanges >= 3 {
                let dependent = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                let prereq = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!?"))
                if !dependent.isEmpty && !prereq.isEmpty {
                    return .annotateDependency(prerequisite: prereq, dependent: dependent)
                }
            }
        }
        // Patrón B: "primero X, después Y" / "primero X antes de Y".
        let patternB = #"^\s*primero\s+(.+?),?\s+(?:despu[eé]s|luego|antes\s+de)\s+(.+?)\s*$"#
        if let regex = try? NSRegularExpression(pattern: patternB, options: [.caseInsensitive]) {
            let ns = text as NSString
            if let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
               m.numberOfRanges >= 3 {
                let prereq = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                let dependent = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!?"))
                if !dependent.isEmpty && !prereq.isEmpty {
                    return .annotateDependency(prerequisite: prereq, dependent: dependent)
                }
            }
        }
        return nil
    }

    /// Helper genérico: corre `pattern` contra `text` (case-insensitive) y
    /// devuelve el capture group N como String trimmed. Usado por los
    /// detectores que comparten lógica similar.
    private static func firstCaptureGroup(in text: String, pattern: String, captureGroupIndex: Int) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > captureGroupIndex,
              match.range(at: captureGroupIndex).location != NSNotFound else { return nil }
        let captured = ns.substring(with: match.range(at: captureGroupIndex))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return captured.isEmpty ? nil : captured
    }

    private static func matches(_ text: String, _ keywords: [String]) -> Bool {
        keywords.contains { text.contains($0) }
    }

    /// Busca un trigger respetando word-boundary al inicio. Sin esto,
    /// `text.contains("ir a ")` matcheaba dentro de "dormir a las" (substring
    /// "ir a " a partir de la "i" de "mir") y disparaba el flujo de evento
    /// con título incorrecto. Las pruebas pre-beta (TEST 17) lo evidenciaron:
    /// "recuérdame dormir a las 11" terminaba como evento "Ir" 11:00.
    ///
    /// Reglas:
    /// - Si el trigger arranca en posición 0 → OK.
    /// - Si el carácter anterior es letra (a-z incluyendo acentos)
    ///   → NO matchea (bordería intra-palabra).
    /// - Si es espacio, puntuación o cualquier otro → OK.
    ///
    /// Triggers que TERMINAN con un espacio (ej. "ir a ") ya garantizan
    /// bordería al final por el espacio explícito.
    private static func firstWordBoundedRange(of trigger: String, in lower: String) -> Range<String.Index>? {
        var searchStart = lower.startIndex
        while let range = lower.range(of: trigger, range: searchStart..<lower.endIndex) {
            if range.lowerBound == lower.startIndex {
                return range
            }
            let prev = lower[lower.index(before: range.lowerBound)]
            if !prev.isLetter {
                return range
            }
            // Avanzar el search start un carácter para evitar bucle infinito y
            // probar el siguiente posible match.
            searchStart = lower.index(after: range.lowerBound)
        }
        return nil
    }

    private static func matchesAny(_ text: String, _ triggers: [String]) -> Bool {
        let lower = text.lowercased()
        return triggers.contains { firstWordBoundedRange(of: $0, in: lower) != nil }
    }

    /// Encuentra el trigger que matchea en `text` respetando word-boundary.
    /// Prioriza:
    /// 1. Posición más temprana en el texto.
    /// 2. Si empatan en posición → trigger MÁS LARGO (más específico).
    /// Eso asegura que "ir a buscar " (12 chars) gane sobre "ir a " (5 chars)
    /// cuando ambos matchean en posición 0.
    private static func firstMatchingTrigger(in text: String, triggers: [String]) -> String? {
        let lower = text.lowercased()
        var best: (trigger: String, position: String.Index, length: Int)?
        for trigger in triggers {
            guard let range = firstWordBoundedRange(of: trigger, in: lower) else { continue }
            let position = range.lowerBound
            let length = trigger.count
            if let current = best {
                if position < current.position {
                    best = (trigger, position, length)
                } else if position == current.position && length > current.length {
                    best = (trigger, position, length)
                }
            } else {
                best = (trigger, position, length)
            }
        }
        return best?.trigger
    }

    /// True si el texto arranca como corrección del último intent
    /// ("no, mañana", "mejor X", "ponlo X", "bórralo", "era X").
    private static func isCorrectionStart(_ lower: String) -> Bool {
        lower == "no" ||
        lower.hasPrefix("no,") || lower.hasPrefix("no ") ||
        lower.hasPrefix("mejor ") ||
        lower.hasPrefix("cámbialo") || lower.hasPrefix("cambialo") ||
        lower.hasPrefix("cámbiale") || lower.hasPrefix("cambiale") ||
        lower.hasPrefix("ponlo ") || lower.hasPrefix("ponla ") ||
        lower.hasPrefix("pásalo ") || lower.hasPrefix("pasalo ") ||
        lower.hasPrefix("muévelo") || lower.hasPrefix("muevelo") ||
        // Borrado del último item
        lower == "bórralo" || lower == "borralo" ||
        lower == "elimínalo" || lower == "eliminalo" ||
        lower == "borrar" || lower.hasPrefix("borrar ") ||
        lower.hasPrefix("elimina ") ||
        // Correcciones de identidad ("era X", "no era Juan, era Pedro")
        lower.hasPrefix("era ") || lower.contains(" era ") ||
        // Cambio de tipo
        lower.hasPrefix("agrégale") || lower.hasPrefix("agregale") ||
        lower.hasPrefix("añádele") || lower.hasPrefix("añadele")
    }

    /// True si el texto arranca con una referencia al ítem mencionado antes
    /// ("agéndalo", "agéndame eso", "ponlo como", "y X").
    private static func isContextReference(_ lower: String) -> Bool {
        let starters = [
            "agéndalo", "agendalo", "agéndala", "agendala",
            "agéndame eso", "agendame eso",
            "ponlo como", "ponla como",
            "déjalo como", "dejalo como",
            "y como tarea", "y como evento",
            "y agéndalo", "y agendalo",
            "y dejalo", "y déjalo"
        ]
        return starters.contains { lower.hasPrefix($0) || lower.contains(" \($0) ") }
    }

    // MARK: - Recurrence

    static func detectRecurrence(_ lower: String) -> RecurrenceHint? {
        // 1) Day-by-day: "día por medio" / "cada 2 días" / "cada N días".
        if matches(lower, ["día por medio", "dia por medio", "cada dos días", "cada dos dias", "cada 2 días", "cada 2 dias"]) {
            return .everyNDays(n: 2)
        }
        if let n = extractEveryNDays(lower), n >= 2 && n <= 30 {
            return .everyNDays(n: n)
        }

        // 2) Weekdays: "de lunes a viernes" / "días hábiles" / "entre semana".
        if matches(lower, [
            "de lunes a viernes", "lunes a viernes",
            "días de semana", "dias de semana",
            "entre semana", "todos los días hábiles", "todos los dias habiles",
            "días hábiles", "dias habiles"
        ]) {
            return .weekdays
        }

        // 3) Biweekly por día: "lunes de por medio" / "cada dos miércoles" / "cada 2 viernes".
        let weekdayLabels: [(String, String)] = [
            ("lunes", "lunes"),
            ("martes", "martes"),
            ("miércoles", "miércoles"), ("miercoles", "miércoles"),
            ("jueves", "jueves"),
            ("viernes", "viernes"),
            ("sábados", "sábados"), ("sabados", "sábados"),
            ("sábado", "sábados"), ("sabado", "sábados"),
            ("domingos", "domingos"), ("domingo", "domingos")
        ]
        for (token, normalized) in weekdayLabels {
            // "lunes de por medio" / "los lunes de por medio".
            if lower.contains("\(token) de por medio") || lower.contains("\(token)s de por medio") {
                return .biweeklyOn(label: "los \(normalized) de por medio")
            }
            // "cada dos lunes" / "cada 2 lunes".
            if lower.contains("cada dos \(token)") || lower.contains("cada 2 \(token)") {
                return .biweeklyOn(label: "cada dos \(normalized)")
            }
        }
        // Bi-weekly genérica ("cada dos semanas" / "cada 2 semanas") sin día.
        if matches(lower, ["cada dos semanas", "cada 2 semanas", "cada quince días", "cada quince dias", "cada 15 días", "cada 15 dias"]) {
            return .biweeklyOn(label: "cada dos semanas")
        }

        // 4) Multi-weekday: "lunes y miércoles" / "miércoles y viernes" /
        //    "lunes, miércoles y viernes" / "todos los miércoles y viernes".
        if let multi = detectMultiWeekday(lower) {
            return multi
        }

        // 5) Plain daily.
        if matches(lower, ["todos los días", "todos los dias", "diariamente", "cada día", "cada dia"]) {
            return .daily
        }

        // 6) Plain weekly.
        if matches(lower, ["cada semana", "semanal", "todas las semanas"]) {
            return .weekly
        }

        // 7) Weekly on a single weekday: "todos los lunes" / "los lunes" + verbo.
        let weekdayMap: [(String, String)] = [
            ("todos los lunes", "los lunes"),
            ("todos los martes", "los martes"),
            ("todos los miércoles", "los miércoles"),
            ("todos los miercoles", "los miércoles"),
            ("todos los jueves", "los jueves"),
            ("todos los viernes", "los viernes"),
            ("todos los sábados", "los sábados"),
            ("todos los sabados", "los sábados"),
            ("todos los domingos", "los domingos")
        ]
        for (trigger, label) in weekdayMap where lower.contains(trigger) {
            return .weeklyOn(label: label)
        }
        if matches(lower, ["cada mes", "mensual", "mensualmente"]) {
            return .monthly
        }
        if matches(lower, ["recurrente"]) {
            return .unspecified
        }
        return nil
    }

    /// "cada N días" donde N es 2-30. Devuelve N o nil si no matchea.
    private static func extractEveryNDays(_ lower: String) -> Int? {
        let pattern = #"\bcada\s+(\d{1,2})\s+d[ií]as\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = lower as NSString
        guard let m = regex.firstMatch(in: lower, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges >= 2 else { return nil }
        return Int(ns.substring(with: m.range(at: 1)))
    }

    /// Detecta múltiples días de la semana mencionados juntos:
    /// "miércoles y viernes", "lunes, miércoles y viernes",
    /// "todos los martes y jueves". Devuelve `.multiWeekday` con los
    /// `Calendar.component(.weekday)` (1=domingo, 2=lunes...) o nil.
    private static func detectMultiWeekday(_ lower: String) -> RecurrenceHint? {
        // Map de tokens a weekday-num + label normalizada.
        let weekdayTokens: [(token: String, num: Int, label: String)] = [
            ("lunes", 2, "lunes"),
            ("martes", 3, "martes"),
            ("miércoles", 4, "miércoles"), ("miercoles", 4, "miércoles"),
            ("jueves", 5, "jueves"),
            ("viernes", 6, "viernes"),
            ("sábados", 7, "sábado"), ("sabados", 7, "sábado"),
            ("sábado", 7, "sábado"), ("sabado", 7, "sábado"),
            ("domingos", 1, "domingo"), ("domingo", 1, "domingo")
        ]
        // Para evitar falsos positivos: solo si la frase contiene "y "
        // entre días, o lista con comas + "y".
        let hasConjunction = lower.contains(" y ")
        let hasComma = lower.contains(",")
        guard hasConjunction || hasComma else { return nil }

        var found: [(Int, String, Range<String.Index>)] = []
        for (token, num, label) in weekdayTokens {
            // Buscar el token rodeado por bordería de palabra. Usamos un
            // regex simple para evitar matches dentro de otras palabras.
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: token) + "\\b"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let ns = lower as NSString
            if let m = regex.firstMatch(in: lower, range: NSRange(location: 0, length: ns.length)) {
                if let r = Range(m.range, in: lower) {
                    // Evitar duplicados: si ya tenemos este weekday num, omitir.
                    if !found.contains(where: { $0.0 == num }) {
                        found.append((num, label, r))
                    }
                }
            }
        }
        guard found.count >= 2 else { return nil }
        // Ordenar por posición en el texto.
        found.sort { $0.2.lowerBound < $1.2.lowerBound }
        let weekdays = found.map { $0.0 }
        let labels = found.map { $0.1 }
        let labelText: String
        if labels.count == 2 {
            labelText = "los \(labels[0]) y \(labels[1])"
        } else {
            let head = labels.dropLast().joined(separator: ", ")
            labelText = "los \(head) y \(labels.last!)"
        }
        return .multiWeekday(weekdays: weekdays, label: labelText)
    }

    // MARK: - Sección por palabra-clave

    /// Wrapper público para que el caller (Mi Día) pueda guessear la sección
    /// del texto original sin acceder a internals. Usado al guardar
    /// `pendingSection` cuando Nova devuelve un clarify.
    static func guessSection(for text: String) -> EventSection? {
        detectSection(in: text.lowercased())
    }

    private static func detectSection(in lower: String) -> EventSection? {
        if matches(lower, [
            "parcial", "examen", "final", "prueba",
            "clase", "estudiar", "estudio", "tp ", "tarea de ",
            "entrega", "presentación", "presentacion", "tesis",
            "universidad", "colegio", "facultad", "liceo"
        ]) {
            return .estudio
        }
        // "reunión/reunion" SOLO match al inicio de palabra para no atrapar
        // frases tangenciales. Antes el match era substring → "comer en la
        // reunión" caía acá. Ahora usamos `matchesAny` con espacio explícito
        // o anclas.
        if matches(lower, [
            "reunión", "reunion", "review", "1:1", "1on1",
            "meet", " call ", "llamada", "stand up", "standup", "stand-up",
            "demo"
        ]) {
            return .reunion
        }
        // Entrenamiento/deporte → sección .entrenamiento (NO descanso). Antes
        // gym/correr/yoga caían en .descanso y la tarjeta mostraba "Descanso"
        // (☕) en vez de "Entrenamiento" — bug reportado 2026-06-13.
        // Ver un partido no es entrenar: eso sigue como plan personal.
        let watching = matches(lower, ["ver el ", "ver la ", "ver un ", "ver una ", "ver a ", "mirar "])
        if !watching, matches(lower, [
            "gym", "gimnasio", "correr", "yoga", "pilates", "running", "trotar", "trote",
            "entrenar", "entreno", "entrenamiento", "spinning", "crossfit",
            "natación", "natacion", "nadar", "pesas", "fútbol", "futbol", "partido",
            "básquet", "basquet", "tenis", "padel", "pádel", "ciclismo", "bici", "boxeo"
        ]) {
            return .entrenamiento
        }
        // El deporte va antes que la compañía: «fútbol con amigos» es
        // entrenamiento, no una actividad personal más.
        if matches(lower, [
            "amigo", "amiga", "amigas", "amigos",
            "familia", "mamá", "papá", "mama", "papa",
            "hermano", "hermana", "hijo", "hija",
            "salir ", "buscar a ", "buscar al ", "buscar la ", "buscar el ",
            "juntarme", "juntarnos", "junta con", "me junto",
            // Comidas — "comer/almorzar/cenar/desayunar/once" siempre son
            // personal salvo que mencionen "reunión" (ya manejado arriba).
            "comer", "comida", "comerme",
            "almuerzo", "almorzar",
            "cena", "cenar",
            "desayuno", "desayunar",
            "tomar once", " once ",
            "café con", "cafe con", "merendar",
            "novia", "novio", "pareja"
        ]) {
            return .personal
        }
        // "Foco" cubre bloques de trabajo profundo. "trabajar/trabajo/
        // trabajando" sin reunión → foco (es un bloque dedicado de trabajo
        // del usuario). Excluye "trabajo de mi papá/mamá" → personal (visita
        // a familia).
        if lower.contains("trabajo de mi ") || lower.contains("trabajo de mama")
            || lower.contains("trabajo de papa") || lower.contains("trabajo de mamá")
            || lower.contains("trabajo de papá") {
            return .personal
        }
        if matches(lower, [
            "foco profundo", "deep work", "concentrar", "concentrarme",
            "trabajar", "trabajando", " trabajo", "pega ", "oficina",
            "responder mail", "revisar mail", "preparar entrega"
        ]) {
            return .foco
        }
        // Descanso real (no deporte): siesta, pausa, descanso.
        if matches(lower, ["siesta", "pausa", "descanso", "descansar", "relajar",
                           "dormir", "dormirme", "acostarme", "acostarse", "a la cama"]) {
            return .descanso
        }
        return nil
    }

    // MARK: - Time markers

    /// Si el texto incluye un rango/duración explícita ("de 3 a 4",
    /// "hasta las 4", "por 1 hora"), devuelve el endTime calculado a partir
    /// del start. `nil` cuando el usuario solo dio hora de inicio.
    private static func extractExplicitEndTime(from lower: String, startTime: Date) -> Date? {
        let cal = Calendar.current
        // Caso 1: "de HH a HH(:MM)" / "de las HH a las HH"
        if let endH = firstCaptureInt(
            lower,
            pattern: #"de (la?s? )?\d{1,2}(:\d{2})? a (la?s? )?(\d{1,2})(:\d{2})?"#,
            group: 4
        ), endH >= 0, endH < 24 {
            let endM = firstCaptureInt(
                lower,
                pattern: #"de (la?s? )?\d{1,2}(:\d{2})? a (la?s? )?\d{1,2}:(\d{2})"#,
                group: 4
            ) ?? 0
            let dayStart = cal.startOfDay(for: startTime)
            let resolvedEndH = adjustAmPm(hour: endH, in: lower)
            return cal.date(bySettingHour: resolvedEndH, minute: endM, second: 0, of: dayStart)
        }
        // Caso 2: "hasta las HH(:MM)"
        if let endH = firstCaptureInt(lower, pattern: #"hasta (la?s? )?(\d{1,2})"#, group: 2),
           endH >= 0, endH < 24 {
            let endM = firstCaptureInt(lower, pattern: #"hasta (la?s? )?\d{1,2}:(\d{2})"#, group: 2) ?? 0
            let dayStart = cal.startOfDay(for: startTime)
            let resolvedEndH = adjustAmPm(hour: endH, in: lower)
            return cal.date(bySettingHour: resolvedEndH, minute: endM, second: 0, of: dayStart)
        }
        // Caso 3: "por N hora(s)/minuto(s)" / "durante N hora(s)"
        if let hours = firstCaptureInt(lower, pattern: #"(?:por|durante) (\d{1,2})\s?(h|horas?|hr|hrs)"#, group: 1) {
            return cal.date(byAdding: .hour, value: hours, to: startTime)
        }
        if let mins = firstCaptureInt(lower, pattern: #"(?:por|durante) (\d{1,3})\s?(min|minutos?)"#, group: 1) {
            return cal.date(byAdding: .minute, value: mins, to: startTime)
        }
        // Caso 4: "por <palabra> hora(s)" — "por dos horas", "por media hora",
        // "por una hora y media". Soporta números escritos en palabras y
        // medias horas explícitas. Indispensable para "clase a las 10 por
        // dos horas" — sin esto el evento se crea como punto en vez de rango.
        let wordToHours: [(pattern: String, hours: Int, minutes: Int)] = [
            ("media", 0, 30),
            ("una", 1, 0), ("un", 1, 0),
            ("dos", 2, 0), ("tres", 3, 0), ("cuatro", 4, 0),
            ("cinco", 5, 0), ("seis", 6, 0), ("siete", 7, 0),
            ("ocho", 8, 0), ("nueve", 9, 0), ("diez", 10, 0)
        ]
        for entry in wordToHours {
            let pattern = "(?:por|durante)\\s+\(entry.pattern)\\s+(?:hora|horas)"
            if lower.range(of: pattern, options: [.regularExpression]) != nil {
                let totalMins = entry.hours * 60 + entry.minutes
                return cal.date(byAdding: .minute, value: totalMins, to: startTime)
            }
        }
        return nil
    }

    /// True si el texto incluye marcador explícito de hora (no solo día).
    private static func hasTimeMarker(_ lower: String) -> Bool {
        if firstCaptureInt(lower, pattern: #"a la?s? (\d{1,2})"#, group: 1) != nil { return true }
        if firstCaptureInt(lower, pattern: #"\b(\d{1,2}):(\d{2})\b"#, group: 1) != nil { return true }
        if firstCaptureInt(lower, pattern: #"\btipo\s+(?:las?\s+)?(\d{1,2})"#, group: 1) != nil { return true }
        if firstCaptureInt(lower, pattern: #"\b(\d{1,2})\s*(am|pm|hs|hrs?)\b"#, group: 1) != nil { return true }
        // Horas en PALABRAS — "a las tres", "a la una", "tipo tres", "como a
        // las cuatro", "a las tres y media", etc. Antes hasTimeMarker
        // ignoraba estas frases y por eso "necesito ir a buscar a mi
        // hermano a las tres" caía a `clarify(¿Cuándo?)`.
        let wordHourPattern = #"\b(?:a la?s?|tipo (?:las? )?|como a la?s?|a eso de la?s?|cerca de la?s?|alrededor de la?s?)\s+"# + hourWordsRegex + #"\b"#
        if lower.range(of: wordHourPattern, options: [.regularExpression, .caseInsensitive]) != nil {
            return true
        }
        // "en N minutos" / "en N min" / "en N h" / "en N hora(s)" / "en N hrs"
        if lower.range(
            of: #"\ben\s+\d{1,3}\s+(min|minutos?|h|hs|hrs?|horas?)\b"#,
            options: .regularExpression
        ) != nil { return true }
        // "en N" suelto (sin unidad) — coloquial. Tratado como minutos por
        // `extractDateTime`. Si está en la frase, hay marcador de tiempo.
        if lower.range(
            of: #"\ben\s+\d{1,3}\b(?!\s*(?:min|hora|hr|hs|h\b))"#,
            options: .regularExpression
        ) != nil { return true }
        if matches(lower, [
            "esta tarde", "esta noche", "esta mañana", "esta manana",
            "al mediodía", "al mediodia", "al atardecer",
            "en la tarde", "en la noche", "en la mañana", "en la manana",
            "después de almuerzo", "despues de almuerzo",
            "después del almuerzo", "despues del almuerzo",
            "después del trabajo", "despues del trabajo",
            "al final del día", "al final del dia",
            "al amanecer"
        ]) {
            return true
        }
        return false
    }

    /// Versión estricta de `hasTimeMarker`: solo true cuando hay **hora
    /// exacta** explícita, NO franja coloquial ("en la tarde", "esta
    /// noche"). Las franjas son señal de día con contexto, pero el usuario
    /// no dijo una hora concreta — convertirlas en evento horario inventa
    /// hora 9am o similar. Mejor crear tarea con dueDate del día.
    ///
    /// Usado por flujos que necesitan distinguir "comprar pan a las 5"
    /// (evento horario) de "comprar pan en la tarde" (tarea del día).
    /// Cubre casos 28, 30 del 50-test.
    private static func hasExactTimeMarker(_ lower: String) -> Bool {
        if firstCaptureInt(lower, pattern: #"a la?s? (\d{1,2})"#, group: 1) != nil { return true }
        if firstCaptureInt(lower, pattern: #"\b(\d{1,2}):(\d{2})\b"#, group: 1) != nil { return true }
        if firstCaptureInt(lower, pattern: #"\btipo\s+(?:las?\s+)?(\d{1,2})"#, group: 1) != nil { return true }
        if firstCaptureInt(lower, pattern: #"\b(\d{1,2})\s*(am|pm|hs|hrs?)\b"#, group: 1) != nil { return true }
        let wordHourPattern = #"\b(?:a la?s?|tipo (?:las? )?|como a la?s?|a eso de la?s?|cerca de la?s?|alrededor de la?s?)\s+"# + hourWordsRegex + #"\b"#
        if lower.range(of: wordHourPattern, options: [.regularExpression, .caseInsensitive]) != nil {
            return true
        }
        if lower.range(
            of: #"\ben\s+\d{1,3}\s+(min|minutos?|h|hs|hrs?|horas?)\b"#,
            options: .regularExpression
        ) != nil { return true }
        // Heurística "DÍA NÚMERO ACTIVIDAD": "mañana 8 gimnasio", "hoy 17 gym".
        // El número solo después de "hoy/mañana/lunes/martes/..." se trata como hora.
        // Cubre caso 33 del 50-test.
        let dayNumPattern = #"\b(?:hoy|mañana|manana|lunes|martes|miércoles|miercoles|jueves|viernes|sábado|sabado|domingo)\s+(\d{1,2})\b(?!\s*(?:min|hora|hr|hs|h\b|:\d))"#
        if lower.range(of: dayNumPattern, options: [.regularExpression, .caseInsensitive]) != nil {
            return true
        }
        return false
    }

    /// True si la fecha es exactamente 9:00 — nuestro default cuando hay día
    /// pero no hora explícita. Lo usamos para detectar "evento sin hora".
    private static func isAtDayDefault(_ date: Date) -> Bool {
        let cal = Calendar.current
        let hour = cal.component(.hour, from: date)
        let minute = cal.component(.minute, from: date)
        return hour == 9 && minute == 0
    }

    // MARK: - Title cleanup

    private static func cleanTaskTitle(_ raw: String, when: Date?) -> String {
        var title = raw
        // Limpieza ampliada: temporal + recordatorio + fillers + ubicación,
        // luego normalizar artículos antes de nombres propios.
        title = stripDateTimeMarkers(title)
        title = stripReminderTriggers(title)
        title = stripFillers(title)
        title = stripLocationMarker(title)
        title = normalizeProperNounsAfterArticles(title)
        // Quitar muletillas pegadas al inicio.
        let stopPrefixes = [
            "que ", "de ", "el ", "la ", "los ", "las ",
            "para ", "a "
        ]
        title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
        var changed = true
        while changed {
            changed = false
            for prefix in stopPrefixes where title.lowercased().hasPrefix(prefix) {
                title = String(title.dropFirst(prefix.count))
                changed = true
            }
            title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return cleanupTitle(title)
    }

    /// Extrae el texto después del PRIMER trigger encontrado (case-insensitive).
    /// Devuelve `nil` si ningún trigger matchea, "" si matchea pero no hay texto
    /// después.
    private static func extractAfter(
        _ text: String,
        triggers: [String],
        allowedTrailingPunct: String = ""
    ) -> String? {
        let lower = text.lowercased()
        var bestIndex: String.Index?
        var bestEnd: String.Index?
        for trigger in triggers {
            if let range = lower.range(of: trigger),
               bestIndex == nil || range.lowerBound < bestIndex! {
                bestIndex = range.lowerBound
                bestEnd = range.upperBound
            }
        }
        guard let end = bestEnd else { return nil }
        var after = String(text[end...]).trimmingCharacters(in: .whitespacesAndNewlines)
        if !allowedTrailingPunct.isEmpty {
            after = after.trimmingCharacters(in: CharacterSet(charactersIn: allowedTrailingPunct))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return after
    }

    /// Triggers cuyo verbo queremos CONSERVAR en el título final (porque tiene
    /// sentido semántico para el usuario): "Buscar a Agustina", "Salir con Juan".
    private static let keptInTitleTriggers: Set<String> = [
        "buscar a ", "ir a buscar ",
        "salir a ", "salir con ", "salgo con ",
        "ir a ", "voy a ", "vamos a ",
        "juntarme con ", "juntarnos con ", "junta con ", "me junto con ",
        "almuerzo con ", "cena con ", "desayuno con ", "café con ",
        "reunión con", "reunion con",
        "clase de", "clase con",
        "pasar a ", "pasar por "
    ]

    /// Triggers tipo "tengo X" donde X es la palabra clave que se vuelve título.
    /// "tengo clase" → "Clase". "tengo médico" → "Médico".
    private static let tengoLikeTriggers: Set<String> = [
        "tengo reunión", "tengo reunion",
        "tengo clase",
        "tengo prueba", "tengo parcial", "tengo examen", "tengo final",
        "tengo entrega",
        "tengo evento", "tengo cita", "tengo turno",
        "tengo médico", "tengo medico", "tengo doctor"
    ]

    private static func extractEventTitle(_ text: String, triggers: [String]) -> String {
        let lower = text.lowercased()
        guard let matchedTrigger = firstMatchingTrigger(in: text, triggers: triggers) else {
            return ""
        }
        let matchedLower = matchedTrigger.lowercased()

        // Caso A: verbo "kept" (mantenemos el verbo en el título reconstruido).
        if keptInTitleTriggers.contains(matchedLower) {
            // "buscar a la agustina tipo 3" → after trigger: "la agustina tipo 3"
            // → limpieza → "Agustina" → reconstruir: "Buscar a Agustina".
            let afterRaw = extractAfter(text, triggers: [matchedTrigger]) ?? ""
            var rest = afterRaw
            rest = stripDateTimeMarkers(rest)
            rest = stripReminderTriggers(rest)
            rest = stripFillers(rest)
            rest = stripLocationMarker(rest)
            rest = normalizeProperNounsAfterArticles(rest)
            rest = stripLeadingArticle(rest)
            rest = rest.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))

            // Normalización de verbo "ir a buscar":
            //   - "ir a buscar a la Agustina" → "Buscar a Agustina" (idiomático;
            //     "la X" es nombre propio en español familiar, decir "ir a"
            //     resulta redundante).
            //   - "ir a buscar a mi hermano" → "Ir a buscar a mi hermano"
            //     (mantenemos el verbo; "Buscar a mi hermano" suena seco).
            //   - "ir a buscar pan" → "Ir a buscar pan" (sin nombre propio,
            //     mantenemos el verbo).
            //
            // Heurística: solo acortamos a "Buscar a" cuando el rest empieza
            // con artículo definido (la/las/el/los/al) — eso señala nombre
            // propio en español familiar.
            let trimmedTriggerLower = matchedLower.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedVerb: String
            // Check based on AFTER-RAW (no después de la limpieza). Si el
            // usuario dijo "a la Agustina", afterRaw conserva "a la" aun cuando
            // normalizeProperNounsAfterArticles ya haya quitado el "la" de
            // `rest`. Eso preserva la lógica de acortamiento solo cuando hubo
            // artículo definido en el original.
            let afterRawHasDefiniteArticle = afterRaw.lowercased().range(
                of: #"^\s*a\s+(la|las|el|los)\s+"#,
                options: .regularExpression
            ) != nil
            let afterRawStartsWithAl = afterRaw.lowercased().hasPrefix("al ")
            if trimmedTriggerLower == "ir a buscar"
                && (afterRawHasDefiniteArticle || afterRawStartsWithAl) {
                normalizedVerb = "Buscar a"
                // Strip leading "a (la/las/el/los) " — caso normal antes de
                // normalizeProperNounsAfterArticles. También strip simplemente
                // "a " — caso post-normalize (la X → X queda como "a X").
                // Sin esto el concat queda "Buscar a a Agustina".
                let leadingPrefixes = ["a la ", "a las ", "a el ", "a los ", "al ", "a "]
                for p in leadingPrefixes where rest.lowercased().hasPrefix(p) {
                    rest = String(rest.dropFirst(p.count))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    break
                }
            } else {
                normalizedVerb = capitalizeFirst(trimmedTriggerLower)
            }

            // Capitalizar primera palabra de `rest` si es minúscula y no es
            // una preposición/artículo — captura "agustina" → "Agustina"
            // cuando no fue normalizado por el artículo previo.
            //
            // PERO si el trigger termina en " a" (ej. "salir a", "ir a") y
            // rest empieza con un verbo en infinitivo (-ar/-er/-ir), NO
            // capitalizamos — es un segundo verbo, no nombre propio.
            //   "salir a jugar fútbol" → "Salir a jugar fútbol" (NO "Jugar")
            //   "ir a comprar pan"     → "Ir a comprar pan"     (NO "Comprar")
            let isInfinitiveAfterTriggerA = trimmedTriggerLower.hasSuffix(" a")
                && (rest.range(of: #"^\w+(?:ar|er|ir)\b"#, options: .regularExpression) != nil)
            if !isInfinitiveAfterTriggerA {
                rest = capitalizeFirstNounIfLower(rest)
            }

            if rest.isEmpty { return normalizedVerb }

            // Edge: si el trigger termina en " a" (ej. "salir a", "ir a") y
            // el `rest` arranca con un número, el "a" del trigger era parte
            // de "a las N" (hora), no preposición de destino. Reparamos:
            //
            //   - "salir a las 8"                 → "Salir"
            //   - "ir a las 7"                    → "Ir"
            //   - "salir a las 6 para la universidad" → "Salir para Universidad"
            //
            // (la limpieza de destino final corre en NovaActionNormalizer.cleanTitle).
            let restStartsWithHour = rest.range(
                of: #"^\d{1,2}(:\d{2})?\b"#,
                options: .regularExpression
            ) != nil
            if restStartsWithHour && trimmedTriggerLower.hasSuffix(" a") {
                let verbOnly = String(trimmedTriggerLower.dropLast(2))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let verbCap = capitalizeFirst(verbOnly)
                // Strip el número (la hora) del comienzo del rest, lo que
                // quede es el destino/contexto real.
                let withoutHour = rest.replacingOccurrences(
                    of: #"^\d{1,2}(:\d{2})?\s*"#,
                    with: "",
                    options: .regularExpression
                ).trimmingCharacters(in: .whitespacesAndNewlines)
                if withoutHour.isEmpty {
                    return verbCap
                }
                return "\(verbCap) \(withoutHour)"
            }

            return "\(normalizedVerb) \(rest)"
        }

        // Caso B: trigger tipo "tengo X" — el título es X + qualifier opcional.
        //
        // "tengo clase" → "Clase". "tengo clase de historia" → "Clase de historia".
        // "tengo reunión con Juan" → "Reunión con Juan". Preservar el qualifier
        // es crítico cuando el usuario tiene varios eventos del mismo tipo
        // (dos clases en el día → necesitamos distinguir lenguaje vs historia).
        if tengoLikeTriggers.contains(matchedLower) {
            let keyword = matchedLower
                .replacingOccurrences(of: "tengo ", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // Buscar texto restante DESPUÉS del trigger en el original.
            // Usamos `lower` para el match-by-substring; `text` (original)
            // para preservar mayúsculas del qualifier.
            let triggerRange = lower.range(of: matchedLower)
            if let triggerRange {
                let afterIdx = triggerRange.upperBound
                let afterText = String(text[afterIdx...])
                let qualifier = extractTengoQualifier(in: afterText)
                if !qualifier.isEmpty {
                    return "\(capitalizeFirst(keyword)) \(qualifier)"
                }
            }
            return capitalizeFirst(keyword)
        }

        // Caso C: trigger es comando ("agenda", "ponme", "crea evento") → strip
        // y limpieza estándar de lo que queda.
        guard var raw = extractAfter(text, triggers: [matchedTrigger], allowedTrailingPunct: ":.") else {
            return ""
        }
        raw = stripDateTimeMarkers(raw)
        raw = stripReminderTriggers(raw)
        raw = stripFillers(raw)
        raw = stripLocationMarker(raw)
        raw = normalizeProperNounsAfterArticles(raw)
        raw = stripLeadingArticle(raw)
        raw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
        return cleanupTitle(raw)
    }

    /// Extrae el qualifier de una frase tipo "tengo X [qualifier]".
    /// Limpia marcadores temporales y devuelve "de Y" o "con Y" si los hay.
    ///
    /// Ejemplos:
    ///   "s a las 5:30 de historia"           → "de historia"
    ///   " con Juan a las 3"                  → "con Juan"
    ///   " a las 8:30"                        → ""
    ///   " de matemáticas el viernes"         → "de matemáticas"
    ///
    /// Excluye explícitamente "de la mañana/tarde/noche" (son hora-period,
    /// no qualifiers semánticos). También excluye "con Juan a las 3"
    /// donde "a las 3" debe strippearse antes para no contaminar el match.
    private static func extractTengoQualifier(in text: String) -> String {
        // Strip temporal markers ANTES de buscar qualifier.
        var clean = text.lowercased()
        let temporalPatterns: [String] = [
            #"\ba la?s? \d{1,2}(:\d{2})?(\s*(am|pm|hrs?))?\b"#,
            #"\b\d{1,2}:\d{2}\b"#,
            #"\btipo (las? )?\d{1,2}(:\d{2})?\b"#,
            #"\bde la (mañana|manana|tarde|noche|madrugada)\b"#,
            #"\b(hoy|mañana|manana|pasado mañana|pasado manana)\b"#,
            #"\bel (lunes|martes|miércoles|miercoles|jueves|viernes|sábado|sabado|domingo)\b"#,
            #"\ben la (mañana|manana|tarde|noche)\b"#,
            #"\bal mediod[ií]a\b"#,
        ]
        for pattern in temporalPatterns {
            clean = clean.replacingOccurrences(of: pattern, with: " ",
                                                options: [.regularExpression, .caseInsensitive])
        }
        // Buscar "de <palabra>" — qualifier de TEMA (clase de X).
        if let regex = try? NSRegularExpression(
            pattern: #"\bde\s+([a-záéíóúñ]+)\b"#,
            options: [.caseInsensitive]
        ) {
            let ns = clean as NSString
            let range = NSRange(location: 0, length: ns.length)
            if let match = regex.firstMatch(in: clean, range: range),
               match.numberOfRanges >= 2 {
                let topic = ns.substring(with: match.range(at: 1))
                // Excluir prepositions/articles que puedan haber colado.
                let blacklist: Set<String> = ["la", "el", "los", "las", "un", "una", "lo"]
                if !blacklist.contains(topic) {
                    return "de \(topic)"
                }
            }
        }
        // Buscar "con <Nombre>" — qualifier de PARTICIPANTE.
        if let regex = try? NSRegularExpression(
            pattern: #"\bcon\s+([a-záéíóúñ]+)\b"#,
            options: [.caseInsensitive]
        ) {
            let ns = clean as NSString
            let range = NSRange(location: 0, length: ns.length)
            if let match = regex.firstMatch(in: clean, range: range),
               match.numberOfRanges >= 2 {
                let person = ns.substring(with: match.range(at: 1))
                let blacklist: Set<String> = ["la", "el", "los", "las", "un", "una"]
                if !blacklist.contains(person) {
                    return "con \(capitalizeFirst(person))"
                }
            }
        }
        return ""
    }

    /// "la agustina" → "Agustina". "el carlos" → "Carlos". Solo si el artículo
    /// va al inicio del texto y la siguiente palabra es una letra simple.
    private static func stripLeadingArticle(_ text: String) -> String {
        let lower = text.lowercased()
        // Solo singular ("la "/"el ") — son típicos de nombres propios
        // coloquiales ("la Cata", "el Juan") que normalizamos a sin
        // artículo. "los"/"las" SE CONSERVAN porque suelen ir con
        // sustantivos comunes plurales ("los cabros", "las tías") que
        // pierden naturalidad si se les quita el artículo.
        for article in ["la ", "el "] {
            if lower.hasPrefix(article) {
                let dropped = String(text.dropFirst(article.count))
                return capitalizeFirst(dropped)
            }
        }
        return text
    }

    /// Capitaliza solo la primera letra de un texto multi-palabra.
    private static func capitalizeFirst(_ s: String) -> String {
        guard let first = s.first else { return s }
        return first.uppercased() + s.dropFirst()
    }

    /// Capitaliza solo la primera letra y normaliza espacios.
    private static func cleanupTitle(_ raw: String) -> String {
        var collapsed = raw
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        // Strip "tengo (que)" como prefijo residual. Aparece tras strippear
        // marcadores temporales: "tengo entrenamiento" → "Entrenamiento".
        // "tengo que avanzar" ya lo captura el flujo de createTask en
        // sección 5 — aquí solo cubrimos restos.
        if let regex = try? NSRegularExpression(pattern: #"^\s*tengo(?:\s+que)?\s+"#, options: [.caseInsensitive]) {
            let ns = collapsed as NSString
            collapsed = regex.stringByReplacingMatches(
                in: collapsed,
                range: NSRange(location: 0, length: ns.length),
                withTemplate: ""
            )
        }
        // Strip conjunciones colgantes al inicio ("y viernes ..." después de
        // strippear "todos los miércoles" deja "y viernes ..."): mejor consumir
        // hasta la siguiente palabra de contenido.
        if let regex = try? NSRegularExpression(pattern: #"^\s*(?:y|o)\s+(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bados?|domingos?)\s*"#, options: [.caseInsensitive]) {
            let ns = collapsed as NSString
            collapsed = regex.stringByReplacingMatches(
                in: collapsed,
                range: NSRange(location: 0, length: ns.length),
                withTemplate: ""
            )
        }
        collapsed = collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = collapsed.first else { return collapsed }
        return first.uppercased() + collapsed.dropFirst()
    }

    /// Capitaliza la primera palabra de `text` SOLO si es un sustantivo (no
    /// preposición ni artículo). Captura "agustina" → "Agustina" cuando no
    /// hubo artículo previo que dispare `normalizeProperNounsAfterArticles`.
    /// Conservador: si la palabra es preposición/artículo conocida, queda
    /// como está (otro paso del pipeline ya la habrá manejado).
    private static func capitalizeFirstNounIfLower(_ text: String) -> String {
        let prepositionsAndArticles: Set<String> = [
            "a", "con", "de", "del", "para", "por", "en", "y", "o",
            "el", "la", "los", "las", "un", "una", "unos", "unas",
            "al",
            // Posesivos — "mi hermano" no debe quedar "Mi hermano". "Mi/Tu/
            // Su" capitalizado se ve raro en mitad de un título.
            "mi", "mis", "tu", "tus", "su", "sus",
            "nuestro", "nuestra", "nuestros", "nuestras",
            "vuestro", "vuestra", "vuestros", "vuestras"
        ]
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
        guard let firstWord = parts.first else { return trimmed }
        let firstStr = String(firstWord)
        if prepositionsAndArticles.contains(firstStr.lowercased()) { return trimmed }
        guard let firstChar = firstStr.first, firstChar.isLowercase else { return trimmed }
        let cap = firstStr.prefix(1).uppercased() + firstStr.dropFirst()
        if parts.count > 1 {
            return cap + " " + String(parts[1])
        }
        return cap
    }

    private static let dateTimeMarkerPatterns: [String] = [
        #"\bhoy\b"#,
        #"\bmañana\b"#,
        #"\bmanana\b"#,
        #"\bpasado mañana\b"#,
        #"\bpasado manana\b"#,
        #"\besta (tarde|noche|mañana|manana)\b"#,
        #"\ben la (tarde|noche|mañana|manana)\b"#,
        #"\bal mediod(í|i)a\b"#,
        #"\bel (lunes|martes|miércoles|miercoles|jueves|viernes|sábado|sabado|domingo)\b"#,
        #"\bdespu(é|e)s de(l)? (almuerzo|almorzar|trabajo)\b"#,
        #"\bal final del d(í|i)a\b"#,
        #"\bal amanecer\b"#,
        // Hora explícita "a las HH(:MM)(am|pm|hrs)" — el orden importa, va antes de "tipo".
        #"\ba la?s? \d{1,2}(:\d{2})?\s*(am|pm|hrs?|de la (mañana|manana|tarde|noche))?\b"#,
        #"\b\d{1,2}:\d{2}\b"#,
        // Hora coloquial: "tipo 3", "tipo las 3", "como a las 3", "a eso de las 3",
        // "cerca de las 3", "alrededor de las 3".
        #"\btipo (las? )?\d{1,2}(:\d{2})?\b"#,
        #"\bcomo a la?s? \d{1,2}(:\d{2})?\b"#,
        #"\b(a eso de|cerca de|alrededor de|por) la?s? \d{1,2}(:\d{2})?\b"#,
        // Hora en PALABRAS — "a las tres", "a la una", "a las tres y media",
        // "a las tres y cuarto", "a las tres treinta", "tipo tres", "como a
        // las tres". Va junto con sus sufijos opcionales ("de la mañana/tarde"
        // y minutos como palabra). El orden importa: ANTES que el patrón
        // genérico de artículos para que "a las tres" no quede como "a Tres".
        #"\b(a la?s?|tipo (las? )?|como a la?s?|a eso de la?s?|cerca de la?s?|alrededor de la?s?)\s+(una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)(\s+y\s+(media|cuarto|diez|quince|veinte|veinticinco|treinta))?(\s+(treinta|quince))?(\s+de la (mañana|manana|tarde|noche))?\b"#,
        // Relativo "en N minutos" / "en N horas" — orden importa: va ANTES
        // que "en N" suelto para que se consuma con la unidad.
        #"\ben\s+\d{1,3}\s+(min|minutos?|h|hs|hrs?|horas?)\b"#,
        // "N hrs" / "N hs" sueltos (24h, ej. "20 hrs").
        #"\b\d{1,2}\s*hrs?\b"#,
        #"\b\d{1,2}\s*hs\b"#,
        // "en N" suelto (sin unidad) — cuando "en" + número aparece pegado
        // a una acción, es un horario o un offset; en cualquier caso, no debe
        // quedar en el título. Se procesa al final para no comerse "en N min".
        #"\ben\s+\d{1,2}\b"#
    ]

    /// Frases que activan recordatorio. Las quitamos del título porque no son
    /// parte de la acción, son metadata ("acuérdame" = "manda notificación").
    /// Patrones para strippear triggers de recordatorio del texto al
    /// extraer título. CONSUMEN el conector opcional "de"/"que" para no
    /// dejar partícula huérfana ("acuérdame de salir" → " salir", no
    /// " de salir").
    private static let reminderTriggerPatterns: [String] = [
        #"\bacu(é|e)rdame( (de|que))?\b"#,
        #"\bacu(é|e)rdate( (de|que))?\b"#,
        #"\bacu(é|e)rdalo( (de|que))?\b"#,
        #"\bacordarme( (de|que))?\b"#,
        #"\bacordame( (de|que))?\b"#,
        #"\brecu(é|e)rdame( (de|que))?\b"#,
        #"\brecuerdame( (de|que))?\b"#,
        #"\brecordame( (de|que))?\b"#,
        #"\brecordarme( (de|que))?\b"#,
        #"\bno (te )?olvides( de)?\b"#,
        #"\bque no se me olvide\b"#,
        #"\bque me acuerde\b"#,
        #"\bav(í|i)same( (de|que))?\b"#
    ]

    /// Fillers que se quitan del título por amabilidad ("porfa", "oye"…).
    /// También verbos de "agenda" que solo añaden ruido al título real.
    /// "Necesito"/"debo" son obligación → no son parte de la acción, se
    /// quitan para que el título quede limpio ("necesito ir a buscar a mi
    /// hermano" → "Ir a buscar a mi hermano").
    private static let fillerPatterns: [String] = [
        #"\bporfa(vor)?\b"#,
        #"\bpor favor\b"#,
        #"\boye\b"#,
        #"\bhey\b"#,
        #"\bdale\b"#,
        #"\bponme\b"#,
        #"\btengo que\b"#,
        #"\bnecesito\b"#,
        #"\bdebo\b"#,
        #"\bagéndame\b"#, #"\bagendame\b"#,
        #"\bagéndalo\b"#, #"\bagendalo\b"#,
        // "antes del viernes" → marcador de deadline, lo quitamos del título
        // (queda como nota futura cuando implementemos deadlines de tarea).
        #"\bantes del? (lunes|martes|miércoles|miercoles|jueves|viernes|sábado|sabado|domingo)\b"#
    ]

    private static func stripDateTimeMarkers(_ text: String) -> String {
        replaceAll(in: text, patterns: dateTimeMarkerPatterns)
    }

    private static func stripReminderTriggers(_ text: String) -> String {
        replaceAll(in: text, patterns: reminderTriggerPatterns)
    }

    private static func stripFillers(_ text: String) -> String {
        replaceAll(in: text, patterns: fillerPatterns)
    }

    private static func replaceAll(in text: String, patterns: [String]) -> String {
        var out = text
        for pattern in patterns {
            out = out.replacingOccurrences(
                of: pattern,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        return out
    }

    /// Quita artículos antes de nombres propios y los capitaliza:
    /// "a la agustina" → "a Agustina"; "con el carlos" → "con Carlos".
    /// Conservador — solo casos donde el artículo precede a palabra
    /// minúscula simple (sin números ni puntuación).
    ///
    /// Preposiciones soportadas: "a", "con", "de", "para". Excluye "por"
    /// porque típicamente introduce CONTEXTO sustantivo común ("por el
    /// tema", "por la mañana", "por el trabajo"), no nombre propio.
    /// Si capitalizamos esos casos rompemos el step 8h que strippea
    /// "por el tema X" como detalle.
    ///
    /// Sustantivos comunes que NO son nombres propios (skip-list) —
    /// evita "a Comer", "a Tema", "con Casa" del contexto coloquial.
    private static let nonProperNounsAfterArticle: Set<String> = [
        "tema", "trabajo", "casa", "oficina", "universidad", "colegio",
        "escuela", "liceo", "facu", "facultad", "gym", "gimnasio",
        "comida", "almuerzo", "cena", "desayuno", "merienda", "once",
        "comer", "almorzar", "cenar", "desayunar",
        "mañana", "manana", "tarde", "noche", "mediodía", "mediodia",
        "proyecto", "ramo", "curso", "clase", "clases", "prueba",
        "tarea", "tareas", "examen", "parcial", "final", "entrega",
        // Sustantivos comunes frecuentes en contexto de eventos — evitan el
        // over-cap "con Equipo" / "de Luz" / "para Fiesta" (común tratado como
        // nombre propio). Los nombres reales el usuario los escribe ya en
        // mayúscula y el regex (solo minúsculas) no los toca, así que ampliar
        // esta lista es seguro.
        "equipo", "luz", "fiesta", "cuenta", "agua", "gas", "internet",
        "super", "mall", "cine", "banco", "farmacia", "supermercado",
        "auto", "perro", "gato", "ropa", "plata", "pega", "jefe", "jefa",
        "sol", "playa", "parque", "calle", "plaza", "hospital", "clínica",
        "clinica", "doctor", "dentista", "torta", "regalo", "pelo", "pieza",
        "pan", "leche", "carne", "fruta", "verdura", "bencina", "estacionamiento"
    ]

    private static func normalizeProperNounsAfterArticles(_ text: String) -> String {
        let pattern = #"\b(a|con|de|para) (la|las|el|los) ([a-záéíóúñ]+)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text
        }
        let ns = text as NSString
        var result = text
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        // Iterar en reversa para no invalidar rangos al reemplazar.
        for match in matches.reversed() {
            guard match.numberOfRanges >= 4 else { continue }
            let prepRange = match.range(at: 1)
            let nounRange = match.range(at: 3)
            let prep = ns.substring(with: prepRange)
            let noun = ns.substring(with: nounRange)
            // Skip si el sustantivo es común (no nombre propio).
            if nonProperNounsAfterArticle.contains(noun.lowercased()) { continue }
            let capitalized = noun.prefix(1).uppercased() + noun.dropFirst()
            let replacement = "\(prep) \(capitalized)"
            result = (result as NSString).replacingCharacters(in: match.range, with: replacement)
        }
        return result
    }

    private static func stripLocationMarker(_ text: String) -> String {
        // " en <X>" hasta fin o coma/punto. Lo quitamos del título — PERO
        // solo cuando X empieza en MINÚSCULA. Si empieza en mayúscula
        // ("Nova", "Google", "Slack"), es típicamente un nombre propio /
        // producto que forma parte del título, no una ubicación física
        // ("trabajar en Nova" debe quedar como título "Trabajar en Nova",
        // no "Trabajar"). User spec 2026-05-27.
        //
        // Lookahead `(?=[a-záéíóúñ])` exige el primer carácter del noun
        // después de "en " en minúsculas. Sin case-insensitive flag para
        // que la lookahead respete la caja real.
        text.replacingOccurrences(
            of: #" en (?=[a-záéíóúñ])[^.,;\n]+"#,
            with: "",
            options: [.regularExpression]
        )
    }

    /// A morning period is not the relative day "tomorrow".
    private static func dayMarker(in text: String) -> String? {
        let stripped = text.replacingOccurrences(of: #"\b(?:esta|en la|por la|de la) ma(?:ñ|n)ana\b"#,
                                                   with: "", options: .regularExpression)
        for pattern in [#"\bpasado ma(?:ñ|n)ana\b"#, #"\bma(?:ñ|n)ana\b"#,
                        #"\bhoy\b"#, #"\b(?:el )?(?:lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo)\b"#,
                        #"\b\d{4}-\d{1,2}-\d{1,2}\b"#, #"\b\d{1,2}/\d{1,2}(?:/\d{4})?\b"#,
                        #"\b\d{1,2} de [a-z]+(?: de \d{4})?\b"#] {
            if let range = stripped.range(of: pattern, options: .regularExpression) { return String(stripped[range]) }
        }
        return nil
    }

    private static func explicitCivilDay(in text: String, calendar: Calendar, now: Date) -> (mentioned: Bool, date: Date?) {
        let patterns = [#"\b(\d{4})-(\d{1,2})-(\d{1,2})\b"#,
                        #"\b(\d{1,2})/(\d{1,2})(?:/(\d{4}))?\b"#,
                        #"\b(\d{1,2}) de (enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre)(?: de (\d{4}))?\b"#]
        let months = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
        for (index, pattern) in patterns.enumerated() {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { continue }
            let ns = text as NSString
            func capture(_ n: Int) -> String? {
                let range = match.range(at: n)
                return range.location == NSNotFound ? nil : ns.substring(with: range)
            }
            let year = index == 0 ? Int(capture(1) ?? "") : (Int(capture(3) ?? "") ?? calendar.component(.year, from: now))
            let month = index == 2 ? months.firstIndex(of: capture(2) ?? "").map { $0 + 1 } : Int(capture(2) ?? "")
            let day = Int(capture(index == 0 ? 3 : 1) ?? "")
            guard let year, let month, let day else { return (true, nil) }
            let iso = String(format: "%04d-%02d-%02d", year, month, day)
            return (true, NovaTimeFormatter.parseISODate(iso, timezone: calendar.timeZone))
        }
        return (false, nil)
    }

    static func invalidTemporalInput(_ text: String) -> Bool {
        let lower = text.lowercased()
        let explicit = explicitCivilDay(in: lower, calendar: referenceCalendar, now: referenceNow)
        if explicit.mentioned && explicit.date == nil { return true }
        if let regex = try? NSRegularExpression(pattern: #"\b(\d{1,2}):(\d{2})\b"#) {
            let ns = lower as NSString
            for match in regex.matches(in: lower, range: NSRange(location: 0, length: ns.length)) {
                let hour = Int(ns.substring(with: match.range(at: 1))) ?? 24
                let minute = Int(ns.substring(with: match.range(at: 2))) ?? 60
                if hour >= 24 || minute >= 60 { return true }
            }
        }
        if lower.range(of: #"\b(?:0|00|1[3-9]|2\d)(?::\d{2})?\s*(?:am|pm)\b"#, options: .regularExpression) != nil { return true }
        // Reject nonexistent or repeated civil hours instead of normalizing them.
        if extractHourMinute(from: lower) != nil && extractDateTime(from: lower) == nil { return true }
        return false
    }

    /// Devuelve fecha+hora si el texto incluye marcador temporal. Si solo hay
    /// hora sin día, asume hoy (o mañana si la hora ya pasó). Si solo hay día
    /// sin hora, asume 9:00 (lo usamos como flag de "necesita hora").
    private static func extractDateTime(from lower: String) -> Date? {
        let cal = referenceCalendar
        let now = referenceNow

        // Offset relativo a "ahora". Tres patrones, en orden:
        //   "en N minutos" / "en N min"  → +N minutos (explícito)
        //   "en N horas"   / "en N h"    → +N horas   (explícito)
        //   "en N"         (sin unidad)  → +N minutos (regla coloquial:
        //     "ir a buscar agustina en 20" / "salgo en 20" / "te llamo en 5"
        //     siempre significa minutos. Si el usuario quería 20:00 dice "a
        //     las 20", "tipo 20", "20 hrs" o "20:00".)
        if let mins = firstCaptureInt(
            lower,
            pattern: #"\ben\s+(\d{1,3})\s+(min|minutos?)\b"#,
            group: 1
        ), mins > 0, mins <= 720 {
            return cal.date(byAdding: .minute, value: mins, to: now)
        }
        if let hours = firstCaptureInt(
            lower,
            pattern: #"\ben\s+(\d{1,2})\s+(h|hs|hrs?|horas?)\b"#,
            group: 1
        ), hours > 0, hours <= 12 {
            return cal.date(byAdding: .hour, value: hours, to: now)
        }
        // "en N" suelto sin unidad. Default a minutos. Aceptamos 1..180
        // (3h) — más allá empieza a sonar a hora del día y dudoso.
        if let mins = firstCaptureInt(
            lower,
            pattern: #"\ben\s+(\d{1,3})\b(?!\s*(?:min|hora|hr|hs|h\b))"#,
            group: 1
        ), mins > 0, mins <= 180 {
            return cal.date(byAdding: .minute, value: mins, to: now)
        }

        let explicit = explicitCivilDay(in: lower, calendar: cal, now: now)
        if explicit.mentioned && explicit.date == nil { return nil }
        var dayBase = explicit.date
        let marker = dayMarker(in: lower) ?? ""
        if dayBase == nil {
            if marker.hasPrefix("pasado ") {
                dayBase = cal.date(byAdding: .day, value: 2, to: now)
            } else if marker == "mañana" || marker == "manana" {
                dayBase = cal.date(byAdding: .day, value: 1, to: now)
            } else if let target = nextWeekday(in: lower, calendar: cal, from: now) {
                dayBase = target
            } else if marker == "hoy" || lower.range(of: #"\b(?:esta|en la|por la|de la) (?:ma[ñn]ana|tarde|noche)\b"#, options: .regularExpression) != nil
                        || defaultHourForTimeframe(in: lower) != nil {
                dayBase = now
            }
        }

        // Hora explícita
        let hm = extractHourMinute(from: lower)

        if dayBase == nil && hm == nil { return nil }

        var base = dayBase ?? now
        if let (h, m) = hm {
            let start = cal.startOfDay(for: base)
            guard let resolved = NovaTimeFormatter.civilDate(on: start, hour: h, minute: m, calendar: cal) else { return nil }
            base = resolved
            // Política Mi Día (user spec 2026-05-27): si NO se dio día
            // explícito, mantenemos HOY aunque la hora ya haya pasado.
            // "dentista a las 9" a las 17:00 → hoy 09:00 (en pasado),
            // no mañana 09:00. La timeline muestra "TERMINADO" para
            // pasados pero el ítem queda en el día correcto. Si el
            // usuario quiere mañana, dice "mañana a las 9".
            //
            // Removido el bump-to-tomorrow cuando gap > 4h — generaba
            // sorpresa para el caso típico de eventos cotidianos
            // (dentista, asado, cumpleaños) tras la hora actual.
            return base
        }
        // Día sin hora explícita: si el usuario nombró una FRANJA HORARIA
        // ("en la tarde", "esta noche", "al mediodía"), usamos esa franja
        // como hora default. Sin esto, "estudiar mañana en la tarde" caía
        // a 09:00 (mañana) — al revés de lo que dijo el usuario.
        if let (h, m) = defaultHourForTimeframe(in: lower) {
            let start = cal.startOfDay(for: base)
            return NovaTimeFormatter.civilDate(on: start, hour: h, minute: m, calendar: cal)
        }
        // Día sin franja → 9:00 (placeholder; el caller debería detectarlo
        // como "necesita hora" vía `isAtDayDefault`).
        let start = cal.startOfDay(for: base)
        return NovaTimeFormatter.civilDate(on: start, hour: 9, minute: 0, calendar: cal)
    }

    /// Default hour para franjas horarias coloquiales cuando el usuario NO
    /// dio una hora numérica. Cubre los marcadores que también se usan en
    /// `extractDateTime` para detectar día. Mapeo:
    ///   - "mañana" / "esta mañana" / "en la mañana" → 09:00
    ///   - "al mediodía" → 12:00
    ///   - "después de almuerzo" → 15:00
    ///   - "tarde" / "esta tarde" / "en la tarde" → 16:00
    ///   - "después del trabajo" → 19:00
    ///   - "noche" / "esta noche" / "en la noche" → 20:00
    ///   - "al final del día" → 21:00
    static func defaultHourForTimeframe(in lower: String) -> (Int, Int)? {
        if lower.contains("al mediod") {
            return (12, 0)  // 12:00
        }
        if lower.contains("al final del d") {
            return (21, 0)
        }
        if lower.contains("después del trabajo") || lower.contains("despues del trabajo") {
            return (19, 0)
        }
        if lower.contains("después de almuerzo") || lower.contains("despues de almuerzo") {
            return (15, 0)
        }
        if lower.contains("esta noche") || lower.contains("en la noche")
            || lower.contains("por la noche") || lower.contains("en la madrugada") {
            return (20, 0)
        }
        if lower.contains("esta tarde") || lower.contains("en la tarde")
            || lower.contains("por la tarde") {
            return (16, 0)
        }
        if lower.contains("esta mañana") || lower.contains("esta manana")
            || lower.contains("en la mañana") || lower.contains("en la manana")
            || lower.contains("por la mañana") || lower.contains("por la manana") {
            return (9, 0)
        }
        return nil
    }

    /// Extrae el nuevo título de frases como "era con Pedro", "era Pedro",
    /// "no era Juan, era Pedro". Devuelve `nil` si no encuentra patrón claro.
    /// Requiere que aparezca la palabra "era" seguida de texto.
    private static func extractTitleAfterEra(lower: String, original: String) -> String? {
        // Patrón: "era con X" o "era X". Tomamos lo que viene después del
        // ÚLTIMO "era" para casos como "no era Juan, era Pedro".
        guard let range = lower.range(of: " era ", options: .backwards)
                ?? lower.range(of: "era ", options: .backwards) else { return nil }
        let afterStart = original.index(original.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: range.upperBound))
        guard afterStart < original.endIndex else { return nil }
        var after = String(original[afterStart...]).trimmingCharacters(in: .whitespacesAndNewlines)
        // Limpiar: si empieza con "con ", quitar para que el título sea solo el nombre.
        let conPrefix = "con "
        if after.lowercased().hasPrefix(conPrefix) {
            after = String(after.dropFirst(conPrefix.count))
        }
        after = after.trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !after.isEmpty else { return nil }
        // Reconstruir "Con Pedro" si había "con" inicialmente.
        if lower.contains("era con ") || lower.contains(" era con ") {
            return "Con " + cleanupTitle(after)
        }
        return cleanupTitle(after)
    }

    /// Verbos que implican acción cercana hoy mismo. Cuando aparecen en el
    /// texto y no hay día explícito, asumimos hoy (no bumpear a mañana).
    private static func isImminentActivity(_ lower: String) -> Bool {
        matches(lower, [
            "ir a ", "voy a ", "vamos a ",
            "salir a ", "salir con ", "salgo ",
            "buscar a ", "ir a buscar ",
            "pasar a ", "pasar por ",
            "juntarme con ", "me junto",
            "acuérdame", "acuerdame", "recuérdame", "recuerdame"
        ])
    }

    private static func nextWeekday(in text: String, calendar: Calendar, from: Date) -> Date? {
        let map: [(String, Int)] = [
            ("domingo", 1),
            ("lunes", 2),
            ("martes", 3),
            ("miércoles", 4), ("miercoles", 4),
            ("jueves", 5),
            ("viernes", 6),
            ("sábado", 7), ("sabado", 7)
        ]
        for (name, weekday) in map {
            if text.contains(name) {
                // Próxima ocurrencia de ese weekday desde "from".
                var comps = DateComponents()
                comps.weekday = weekday
                if let next = calendar.nextDate(
                    after: from,
                    matching: comps,
                    matchingPolicy: .nextTime
                ) {
                    return next
                }
            }
        }
        return nil
    }

    private static func extractHourMinute(from text: String) -> (Int, Int)? {
        // 1) "a las 14:30" / "a la 1:00" (también "a eso de las 14:30").
        //    Cuando la hora está en 1..12 SIN modificador (am/pm, "de la tarde",
        //    etc.) hay que aplicar `adjustAmPm` también — antes "a las 3:30"
        //    se devolvía como (3, 30) literal y caía a 03:30 aunque el contexto
        //    (verbo "trabajar/comer/etc") dijera tarde. Para hours 13..23 el
        //    valor es 24h y se mantiene literal.
        if let h = firstCaptureInt(text, pattern: #"(?:a la?s?|eso de las?|cerca de las?|alrededor de las?) (\d{1,2}):(\d{2})"#, group: 1),
           let m = firstCaptureInt(text, pattern: #"(?:a la?s?|eso de las?|cerca de las?|alrededor de las?) (\d{1,2}):(\d{2})"#, group: 2),
           h < 24, m < 60 {
            let resolvedH = h <= 12 ? adjustAmPm(hour: h, in: text) : h
            return (resolvedH, m)
        }
        // 1b) Horas en PALABRAS — "a las tres", "a la una", "a las siete y media",
        //     "a las tres y cuarto", "a las tres treinta", "tipo tres", "como a
        //     las tres", "a eso de las cuatro". Usuario habla por voz y
        //     transcripción mete los números como palabras → el parser los
        //     ignoraba antes y mandaba a `clarify(¿Cuándo?)`. Soporta también
        //     "y media" (+30), "y cuarto" (+15), "y treinta", "y quince".
        if let (h, m) = extractWordHourMinute(from: text) {
            let resolvedH = h <= 12 ? adjustAmPm(hour: h, in: text) : h
            return (resolvedH, m)
        }
        // 1c) Rango "de N a M" / "de las N a las M" / "entre N y M" — captura
        //     el N INICIAL como start time. El endTime se calcula aparte en
        //     `extractExplicitEndTime`. Sin este caso, "reunión de 5 a 6"
        //     caía a clarify(¿Cuándo?) porque el "5" no tenía prefix "a las".
        if let h = firstCaptureInt(
            text,
            pattern: #"\bde (?:la?s? )?(\d{1,2})(?::\d{2})?\s+(?:a|hasta)\s+(?:la?s? )?\d{1,2}"#,
            group: 1
        ), h < 24 {
            let m = firstCaptureInt(
                text,
                pattern: #"\bde (?:la?s? )?\d{1,2}:(\d{2})\s+(?:a|hasta)"#,
                group: 1
            ) ?? 0
            let resolvedH = h <= 12 ? adjustAmPm(hour: h, in: text) : h
            return (resolvedH, m)
        }
        if let h = firstCaptureInt(
            text,
            pattern: #"\bentre (?:la?s? )?(\d{1,2})(?::\d{2})?\s+y\s+(?:la?s? )?\d{1,2}"#,
            group: 1
        ), h < 24 {
            let m = firstCaptureInt(
                text,
                pattern: #"\bentre (?:la?s? )?\d{1,2}:(\d{2})\s+y"#,
                group: 1
            ) ?? 0
            let resolvedH = h <= 12 ? adjustAmPm(hour: h, in: text) : h
            return (resolvedH, m)
        }
        // 2) "a las 12" / "a la 1" / "a eso de las 3" / "cerca de las 3"
        if let h = firstCaptureInt(text, pattern: #"(?:a la?s?|eso de las?|cerca de las?|alrededor de las?) (\d{1,2})\b"#, group: 1), h < 24 {
            return (adjustAmPm(hour: h, in: text), 0)
        }
        // 2b) "DÍA N actividad" — "mañana 8 gimnasio", "hoy 7 estudiar",
        //     "el lunes 9 reunión". El N pegado al día sin "a las" es
        //     interpretación coloquial chilena de hora. Cubre caso 33
        //     del 50-test. Requiere que NO haya unidad temporal después
        //     (para no chocar con "en 8 min").
        let dayHourPattern = #"\b(?:hoy|mañana|manana|lunes|martes|miércoles|miercoles|jueves|viernes|sábado|sabado|domingo)\s+(\d{1,2})\b(?!\s*(?:min|hora|hr|hs|h\b|:\d|am|pm))"#
        if let h = firstCaptureInt(text, pattern: dayHourPattern, group: 1), h < 24 {
            return (adjustAmPm(hour: h, in: text), 0)
        }
        // 3) "14:30" suelto. Igual que (1): si h <= 12, contexto puede
        //    moverlo a PM. "salir a las 7:00" sin "am" → si el contexto dice
        //    mañana queda 07:00, si dice tarde queda 19:00, sino regla
        //    coloquial 1-7 → PM.
        if let h = firstCaptureInt(text, pattern: #"\b(\d{1,2}):(\d{2})\b"#, group: 1),
           let m = firstCaptureInt(text, pattern: #"\b(\d{1,2}):(\d{2})\b"#, group: 2),
           h < 24, m < 60 {
            let resolvedH = h <= 12 ? adjustAmPm(hour: h, in: text) : h
            return (resolvedH, m)
        }
        // 4) "tipo N" / "tipo las N" — colloquial Chilean.
        //    Default a PM para N=1..11 (uso social diurno), salvo que el
        //    texto diga explícitamente "de la mañana".
        if let n = firstCaptureInt(text, pattern: #"\btipo\s+(?:las?\s+)?(\d{1,2})"#, group: 1),
           n >= 0, n < 24 {
            return (resolveTipoHour(n, in: text), 0)
        }
        // 5) "3pm" / "8am" / "12 pm"
        if let n = firstCaptureInt(text, pattern: #"\b(\d{1,2})\s*(am|pm|a\.m\.|p\.m\.)\b"#, group: 1),
           n >= 0, n <= 12 {
            let isPM = text.range(of: #"\b\d{1,2}\s*(pm|p\.m\.)\b"#, options: .regularExpression) != nil
            if n == 12 {
                return isPM ? (12, 0) : (0, 0)
            }
            return isPM ? (n + 12, 0) : (n, 0)
        }
        // 5b) Notación 24h coloquial: "20 hrs", "20 hs", "20:00 hrs", "8 hrs"
        //     — el número se toma literal (no se aplica adjustAmPm). Solo
        //     0..23 son válidos.
        if let n = firstCaptureInt(text, pattern: #"\b(\d{1,2})\s*hrs?\b"#, group: 1),
           n >= 0, n < 24 {
            return (n, 0)
        }
        if let n = firstCaptureInt(text, pattern: #"\b(\d{1,2})\s*hs\b"#, group: 1),
           n >= 0, n < 24 {
            return (n, 0)
        }
        // 6) "esta tarde" / "esta noche" / "al mediodía"
        if text.contains("esta noche") { return (20, 0) }
        if text.contains("esta tarde") { return (16, 0) }
        if text.contains("al mediodía") || text.contains("al mediodia") { return (12, 0) }
        if text.contains("esta mañana") || text.contains("esta manana") { return (9, 0) }
        // 7) Marcadores naturales coloquiales sin "esta":
        //    "en la tarde", "en la noche", "en la mañana".
        if text.contains("en la noche") { return (20, 0) }
        if text.contains("en la tarde") { return (16, 0) }
        if text.contains("en la mañana") || text.contains("en la manana") { return (9, 0) }
        // 8) Referencias a comidas/momentos: "después de almuerzo" → 15:00
        //    (post-comida típica). "después del trabajo" → 18:00.
        //    "al final del día" → 18:00. "al amanecer" → 7:00.
        if text.contains("después de almuerzo") || text.contains("despues de almuerzo")
            || text.contains("después de almorzar") || text.contains("despues de almorzar")
            || text.contains("después del almuerzo") || text.contains("despues del almuerzo") {
            return (15, 0)
        }
        if text.contains("después del trabajo") || text.contains("despues del trabajo") {
            return (18, 0)
        }
        if text.contains("al final del día") || text.contains("al final del dia") { return (18, 0) }
        if text.contains("al amanecer") { return (7, 0) }
        return nil
    }

    /// Mapa de palabras de hora en español a entero (1..12). El usuario
    /// dicta "a las tres" por voz y la transcripción mete números como
    /// palabras — antes el parser ignoraba estas frases y caía a
    /// `clarify(¿Cuándo?)`. Soporta los 12 numerales + variantes "una/uno".
    private static let hourWords: [String: Int] = [
        "una": 1, "uno": 1,
        "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5,
        "seis": 6, "siete": 7, "ocho": 8, "nueve": 9,
        "diez": 10, "once": 11, "doce": 12
    ]

    /// Regex pattern union de las palabras-hora (1..12). Se usa en varios
    /// lugares: extractHourMinute, hasTimeMarker, stripDateTimeMarkers.
    private static let hourWordsRegex: String =
        "(una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)"

    /// Extrae (hora, minuto) de frases con NÚMERO ESCRITO EN PALABRAS.
    /// Soporta:
    ///   - "a las tres" → (3, 0)
    ///   - "a la una" → (1, 0)
    ///   - "tipo tres" → (3, 0)
    ///   - "como a las tres" → (3, 0)
    ///   - "a eso de las cuatro" → (4, 0)
    ///   - "a las tres y media" → (3, 30)
    ///   - "a las tres y cuarto" → (3, 15)
    ///   - "a las tres treinta" → (3, 30)
    ///   - "a las tres quince" → (3, 15)
    ///   - "a las tres y diez" → (3, 10)  (minutos como palabra cardinal)
    private static func extractWordHourMinute(from text: String) -> (Int, Int)? {
        // Prefijos: "a la(s)", "tipo (las)", "como a las", "a eso de las",
        // "cerca de las", "alrededor de las".
        let prefix = #"(?:a la?s?|tipo (?:las? )?|como a la?s?|a eso de la?s?|cerca de la?s?|alrededor de la?s?)"#

        // Patrón completo: prefijo + hour-word + (opcional " y media/cuarto"
        // | " y diez/quince/veinte/veinticinco/treinta" | " treinta/quince").
        let combined = "\(prefix)\\s+\(hourWordsRegex)" +
            #"(?:\s+y\s+(media|cuarto|diez|quince|veinte|veinticinco|treinta))?"# +
            #"(?:\s+(treinta|quince))?"# +
            #"\b"#

        guard let regex = try? NSRegularExpression(
            pattern: combined,
            options: [.caseInsensitive]
        ) else { return nil }

        let ns = text as NSString
        guard let match = regex.firstMatch(
            in: text,
            range: NSRange(location: 0, length: ns.length)
        ) else { return nil }

        let hourWord = ns.substring(with: match.range(at: 1)).lowercased()
        guard let h = hourWords[hourWord] else { return nil }

        var m = 0
        if match.range(at: 2).location != NSNotFound {
            let minuteWord = ns.substring(with: match.range(at: 2)).lowercased()
            m = minuteWordToInt(minuteWord) ?? 0
        } else if match.range(at: 3).location != NSNotFound {
            let minuteWord = ns.substring(with: match.range(at: 3)).lowercased()
            m = minuteWordToInt(minuteWord) ?? 0
        }
        return (h, m)
    }

    /// Convierte "media"/"cuarto"/cardinales-de-minutos → entero.
    private static func minuteWordToInt(_ word: String) -> Int? {
        switch word {
        case "media": return 30
        case "cuarto": return 15
        case "diez": return 10
        case "quince": return 15
        case "veinte": return 20
        case "veinticinco": return 25
        case "treinta": return 30
        default: return nil
        }
    }

    /// "tipo 3" → 15. "tipo 8 de la mañana" → 8. "tipo 12" → 12.
    private static func resolveTipoHour(_ n: Int, in text: String) -> Int {
        let isMorning = text.contains("de la mañana") || text.contains("de la manana") || text.contains(" am")
        let isAfternoon = text.contains("de la tarde") || text.contains("de la noche") || text.contains(" pm")
        if isMorning { return n == 12 ? 0 : n }
        if isAfternoon, n < 12 { return n + 12 }

        // Verb context override antes de la regla coloquial (igual que adjustAmPm).
        switch detectHourContext(in: text) {
        case .forceAM:
            // Solo horas típicas de mañana (6-12). Para 1-5 con school
            // context (e.g. "tipo 1 en la clase"), la lectura típica es PM
            // de tarde — fall-through a colloquial.
            if n >= 6 && n <= 12 {
                return n == 12 ? 0 : n
            }
            break
        case .forcePM:
            if n == 0 { return 12 }
            if n == 12 { return 12 }
            return n < 12 ? n + 12 : n
        case .neutral:
            break
        }

        if n == 0 { return 12 }
        if n == 12 { return 12 }
        if n >= 13 { return n }  // ya en formato 24h
        // 1..11 sin modificador → asumir PM (uso social común).
        return n + 12
    }

    /// Ajusta hora N=1..12 cuando no hay marcador AM/PM. Regla coloquial
    /// para español chileno/latino, refinada con **contexto de verbo**:
    ///
    /// - Marcador explícito "am"/"de la mañana"/"madrugada" → AM (mantener hora).
    /// - Marcador explícito "pm"/"de la tarde"/"de la noche" → PM (+12).
    /// - **Verbo de mañana** (despertar, levantar, amanecer, desayunar) →
    ///   forzar AM ("despertarme a las 7" = 07:00, no 19:00).
    /// - **Verbo de comida/noche** (cenar, comer, almorzar, once) → forzar PM
    ///   ("cenar a las 8" = 20:00, "comer a las 7" = 19:00).
    /// - **Acción matinal** ("salir/ir/entrar" + universidad/colegio/escuela
    ///   /clase/facultad) → forzar AM ("salir a las 6 para la universidad" = 06:00).
    /// - Sin contexto:
    ///   - 1..7 → PM (uso social/diurno típico).
    ///   - 8..11 → AM (típico horario laboral/escolar de mañana).
    ///   - 12 → 12:00 (mediodía).
    static func adjustAmPm(hour: Int, in text: String) -> Int {
        adjustAmPm(
            hour: hour,
            in: text,
            currentHour: Calendar.current.component(.hour, from: referenceNow)
        )
    }

    /// Overload con `currentHour` explícito — usado por tests para hacer
    /// la regla de noche determinista. Producción siempre llama el wrapper
    /// que toma `Date()` real.
    static func adjustAmPm(hour: Int, in text: String, currentHour: Int) -> Int {
        guard hour <= 12 else { return hour }
        // User spec 2026-05-27: el SUBTÍTULO (parte trailing capturada por
        // `extractEventDetail`) NO debe influir en AM/PM del evento
        // principal. Caso real: "terapia a las 6 hablar de la universidad"
        // — la "universidad" en el detalle fuerza forceAM por la regla
        // school context y resulta en 06:00 cuando el usuario espera
        // 18:00 (terapia es PM context). Strippeamos el detalle antes
        // de pasar a detectHourContext.
        let workingText = NovaActionNormalizer
            .extractEventDetail(from: text)
            .strippedText

        // 1) AM explícito.
        if text.range(of: #"\b\d{1,2}\s*(am|a\.m\.)\b"#, options: .regularExpression) != nil
            || text.contains("de la mañana") || text.contains("de la manana")
            || text.contains("madrugada") {
            return hour == 12 ? 0 : hour
        }

        // 2) PM explícito.
        if text.range(of: #"\b\d{1,2}\s*(pm|p\.m\.)\b"#, options: .regularExpression) != nil
            || text.contains("de la tarde") || text.contains("de la noche") {
            return hour == 12 ? 12 : hour + 12
        }

        // 3) Verb context override antes de la regla coloquial. Usa el
        //    texto SIN el detalle trailing — eso evita que palabras del
        //    subtítulo ("hablar de la universidad" → "universidad" como
        //    school context) fuercen AM cuando el evento principal
        //    ("terapia") implica PM.
        switch detectHourContext(in: workingText) {
        case .forceAM:
            // School/morning override SOLO aplica a horas típicas de mañana
            // (6-12). Para 1-5, la frase "clase a las 1:30" suele ser una
            // clase de TARDE — no debe colapsar a 01:30. En esos casos
            // dejamos pasar a la regla coloquial 1-7 → PM más abajo.
            if hour >= 6 && hour <= 12 {
                // "Clase a las 12" → 12:00 NOON, no 00:00 medianoche.
                // Sólo cuando el usuario dice "12 am" explícito caemos a 0.
                let amHour = (hour == 12) ? 12 : hour
                // ──────────────────────────────────────────────────────
                // FUTURE-FIRST OVERRIDE (Caso F del spec):
                // "hoy tengo clase a las 7" a las 14:00 → 19:00, NO 07:00.
                //
                // Cuando el usuario dice EXPLÍCITAMENTE "hoy" y la versión
                // AM ya pasó, preferimos la PM equivalente si está en el
                // futuro. Sin "hoy" explícito mantenemos AM (default
                // escolar matutino — "clase a las 8" normalmente es 8 AM
                // aunque sean las 14).
                //
                // El threshold del nightContext (≥19h) ya cubre noche;
                // este override cubre la franja 7-18h cuando "hoy" es
                // explícito.
                // ──────────────────────────────────────────────────────
                let lowerText = text.lowercased()
                let saysExplicitToday = lowerText.range(of: #"\bhoy\b"#, options: .regularExpression) != nil
                if saysExplicitToday && hour >= 6 && hour <= 11 && amHour < currentHour {
                    let pmHour = hour + 12
                    if pmHour > currentHour {
                        return pmHour
                    }
                }
                return amHour
            }
            // hour ∈ 1..5 con school context → fall-through a colloquial
            break
        case .forcePM:
            return hour == 12 ? 12 : hour + 12
        case .neutral:
            break
        }

        // 4) NIGHT CONTEXT — si son ≥19h (noche) y el usuario dijo una
        // hora pequeña SIN marcador explícito de día ("mañana", "hoy",
        // weekday), probablemente se refiere a "esta noche / madrugada"
        // y no a la mañana siguiente. El usuario que a las 21:53 dice
        // "a las 11" quiere 23:00, no 11:00 AM de mañana.
        //
        // Reglas:
        //   - "a las 12" → 0 (medianoche próxima)
        //   - "a las N" con N ∈ [1, 11]: si N+12 está en el FUTURO del
        //     mismo día (> currentHour), interpretar como PM hoy.
        //     Si N+12 ya pasó → caer a regla coloquial.
        //
        // Ejemplos a las 21 (currentHour=21):
        //   "a las 11" → 11+12=23 > 21 → 23 ✓
        //   "a las 10" → 10+12=22 > 21 → 22 ✓
        //   "a las 9"  → 9+12=21 > 21 falso → coloquial 9 AM
        //   "a las 12" → 0 (medianoche)
        let lowerForDay = text.lowercased()
        let hasExplicitDayMarker = lowerForDay.contains("mañana")
            || lowerForDay.contains("manana")
            || lowerForDay.contains("hoy")
            || lowerForDay.range(
                of: #"\b(lunes|martes|mi(é|e)rcoles|jueves|viernes|s(á|a)bado|domingo)\b"#,
                options: .regularExpression
            ) != nil
        if !hasExplicitDayMarker, currentHour >= 19 {
            if hour == 12 { return 0 }
            if hour >= 1 && hour <= 11 {
                let pmHour = hour + 12
                if pmHour > currentHour { return pmHour }
            }
        }

        // 5) Sin marcador → regla coloquial chilena/latina.
        if hour >= 1 && hour <= 7 { return hour + 12 }   // 1→13, 3→15, 7→19
        return hour                                        // 8..12 quedan AM
    }

    /// Resultado de inspeccionar el segmento de texto buscando verbos /
    /// contextos que fuercen la hora a AM o PM cuando no hay marcador
    /// explícito ("am"/"pm"/"de la mañana"/"de la tarde").
    private enum HourContext {
        case forceAM
        case forcePM
        case neutral
    }

    /// Detecta verbos y contextos que desambiguan horas 1..12 cuando no hay
    /// marcador AM/PM explícito. Mantener conservador — solo verbos cuyo
    /// significado temporal es claro y no se solapa con otros usos.
    ///
    /// - **AM**: despertar, levantar, amanecer, desayunar.
    /// - **AM por destino**: "salir/ir/entrar" + clase/universidad/colegio/
    ///   escuela/facultad. NO incluye "trabajo/oficina" porque "salir del
    ///   trabajo a las 5" debe leerse como 17:00, no 05:00.
    /// - **PM**: cenar, comer, almorzar, once (la comida chilena, no el
    ///   número).
    private static func detectHourContext(in text: String) -> HourContext {
        let lower = text.lowercased()

        // 1) Verbos AM fuertes (despertar / levantar / amanecer / desayunar).
        let amVerbPattern = #"\b(despertar(me|te|se|nos|los)?|despertame|despertarnos|despierto|despierta|levantar(me|te|se|nos|los)?|levantame|levantarnos|levanto|levanta|amanecer|amanezca|amanezco|desayunar|desayuno|desayunamos)\b"#
        if lower.range(of: amVerbPattern, options: .regularExpression) != nil {
            return .forceAM
        }

        // 2) Acción matinal de desplazamiento + destino educacional, O
        //    SOLO palabra educacional (default morning). Casos:
        //    - "salir a la universidad a las 8" → forceAM
        //    - "ir a clase a las 9" → forceAM
        //    - "clase a las 8" → forceAM (sin verbo, default morning class)
        //
        //    Hacer forceAM con solo hasSchoolWord protege el caso "clase a
        //    las 8" para que la nueva regla de noche (≥19h) NO lo bumpee
        //    a 20:00. En español académico, una clase mencionada sin más
        //    contexto se asume diurna.
        _ = lower.range(  // hasMorningAction se conserva para futuras reglas
            of: #"\b(salir|salgo|sale|ir|voy|vamos|entrar|entro|entra)\b"#,
            options: .regularExpression
        ) != nil
        let hasSchoolWord = lower.range(
            of: #"\b(clase|clases|universidad|colegio|escuela|facultad|liceo|preescolar)\b"#,
            options: .regularExpression
        ) != nil
        if hasSchoolWord {
            return .forceAM
        }

        // 3) Verbos PM fuertes — comidas (almuerzo o cena). En español
        //    latino "comer" se usa tanto para almuerzo como cena → siempre
        //    PM. Excluimos formas como "como" / "come" (tercera/primera
        //    persona indicativo) porque "como" es preposición ambigua.
        let pmVerbPattern = #"\b(cenar|cenando|cenamos|cena|comer|comiendo|comamos|comida|almorzar|almorzando|almorzamos|almuerzo|almuerza|tomar\s+once)\b"#
        if lower.range(of: pmVerbPattern, options: .regularExpression) != nil {
            return .forcePM
        }

        // 4) Verbos / sustantivos PM por contexto vespertino-nocturno:
        //    - dormir/acostarse → noche
        //    - gym/gimnasio/entrenar/entrenamiento → casi siempre tarde
        //    - fútbol/partido/futbol → casi siempre tarde (los matches AM
        //      son raros y el usuario los marcaría con "am" explícito)
        //    - "salida"/"trago"/"copas"/"after"/"bar" → tarde-noche
        //    - Eventos sociales con hora coloquial: cumpleaños/cumple/fiesta/
        //      asado/junta/cena/comida/almuerzo (cuando se nombra como SUSTANTIVO,
        //      no como verbo) → tarde/noche. User spec 2026-05-27.
        //    - Citas: doctor/terapia/médico → tarde por defecto. NO incluye
        //      dentista (típicamente 9 AM) ni psiquiatra (cubierto por
        //      regla coloquial 1-7 → PM cuando aplica).
        //
        //    Mantener la lista corta y solo cubre verbos cuyo significado
        //    temporal en español rioplatense/chileno es claramente vespertino.
        //    Bug fix beta: "recuérdame dormir a las 11" caía como 11:00 AM.
        let pmContextPattern = #"\b(dormir|durmiendo|duermo|duerme|acostar(me|te|se|nos)?|gym|gimnasio|entrenar|entrenando|entrenamiento|f[uú]tbol|futbol|partido|correr|trotar|running|salir\s+a\s+correr|salir\s+a\s+trotar|cumplea[nñ]os|cumple|fiesta|carrete|previa|asado|junta|cena|comida|almuerzo|caf[eé]|doctor|doctora|m[eé]dico|m[eé]dica|terapia|aniversario)\b"#
        if lower.range(of: pmContextPattern, options: .regularExpression) != nil {
            return .forcePM
        }

        return .neutral
    }

    private static func firstCaptureInt(_ text: String, pattern: String, group: Int) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: text, range: range),
              match.numberOfRanges > group else { return nil }
        let r = match.range(at: group)
        guard r.location != NSNotFound else { return nil }
        return Int(ns.substring(with: r))
    }

    // MARK: - Pending clarification resolution

    /// Intenta resolver el siguiente turno usando un pending guardado por
    /// una clarify previa. Devuelve `nil` cuando el follow-up NO parece
    /// estar respondiendo a la pregunta (el caller debe fall-through).
    ///
    /// Heurísticas (en orden):
    /// 1. "no" / "cancela" / "déjalo" → cancelar pending, devolver smalltalk
    ///    suave ("Listo, lo dejo así.").
    /// 2. "sí" / "dale" / "confirma" → ejecutar acción si pending tiene
    ///    título + fecha + hora. Si falta algo, pedir lo que falta.
    /// 3. Solo hora ("a las 3" / "20:00" / "en 20 minutos"):
    ///       - Si pending.proposedDate existe, combinar hora con esa fecha.
    ///       - Si no, usar hoy (extractDateTime default).
    /// 4. Solo día ("mañana", "viernes"):
    ///       - Si pending.proposedTime ya estaba (por extractDateTime), crear.
    ///       - Si no, actualizar pending y volver a preguntar hora.
    /// 5. Día + hora juntos ("mañana a las 5") → crear con ambos.
    /// 6. Si el input claramente es una acción nueva (event trigger,
    ///    "tengo que", saludo), devolvemos nil para que el flujo normal lo
    ///    capture y descarte el pending.
    private static func resolvePendingFollowUp(
        trimmed: String,
        lower: String,
        wantsReminder: Bool,
        pending: PendingClarification
    ) -> NovaIntent? {
        // 6. Detección temprana de "nueva acción" — si el usuario claramente
        //    quiere hacer algo distinto (event trigger explícito, "tengo que",
        //    "crea tarea"), abandonamos el pending y dejamos que el flujo
        //    normal procese.
        if hasNewActionMarkers(lower) {
            return nil
        }

        // 1. Cancelación explícita.
        if isPendingCancel(lower) {
            return .smallTalk(reply: "Listo, lo dejo así.")
        }

        // 2. Confirmación afirmativa.
        if isPendingConfirm(lower) {
            if pending.missingFields.contains(.date) {
                return .smallTalk(reply: pending.questionAsked ?? "¿Para qué día lo quieres?")
            }
            return completePendingAsEvent(
                pending: pending,
                when: pending.proposedDate,
                wantsReminder: wantsReminder
            )
        }

        // 3-5. Extraer fecha/hora del follow-up y combinarla con pending.
        let extracted = extractDateTime(from: lower)
        let dayExplicit = hasExplicitDayMarker(lower)
        let timeExplicit = hasTimeMarker(lower)

        // Si el follow-up no aporta hora ni día y no es confirmación, no
        // hay forma de completar — devolvemos nil para fall-through.
        if !timeExplicit && !dayExplicit && extracted == nil {
            return nil
        }

        // Combinar: el día viene del input si fue explícito; si no, del
        // pending; si tampoco, hoy. La hora viene del input si fue explícita;
        // si no, del pending.proposedDate (sus h:m); si tampoco, default 9:00.
        let cal = Calendar.current
        let resolvedDate: Date? = combineDateAndTime(
            extracted: extracted,
            dayWasExplicit: dayExplicit,
            timeWasExplicit: timeExplicit,
            pendingDate: pending.proposedDate
        )

        guard let when = resolvedDate else {
            return nil
        }

        // Si después de combinar todavía no tenemos hora real (porque el
        // pending tampoco la tenía y el input solo aportó día), devolvemos
        // clarify pidiendo hora.
        if !timeExplicit && !pendingHadTime(pending: pending) {
            // El usuario eligió día; ahora falta hora.
            return .clarify(reason: .eventNeedsTime(title: pending.proposedTitle ?? "Tarea", partialDate: when))
        }

        _ = cal  // silenciar warning si no se usa más abajo
        return completePendingAsEvent(
            pending: pending,
            when: when,
            wantsReminder: wantsReminder
        )
    }

    /// Combina la fecha/hora del input con la del pending según qué fue
    /// explícito. Implementa la regla: input gana sobre pending para los
    /// campos que el input proveyó; pending llena los huecos.
    private static func combineDateAndTime(
        extracted: Date?,
        dayWasExplicit: Bool,
        timeWasExplicit: Bool,
        pendingDate: Date?
    ) -> Date? {
        let cal = referenceCalendar
        // Caso fácil: input trae día+hora explícitos → usar input tal cual.
        if dayWasExplicit && timeWasExplicit, let extracted {
            return extracted
        }
        // Caso fácil 2: input trae solo hora, pending tiene día → tomar
        // día del pending y hora del input.
        if timeWasExplicit, let extracted, let pendingDate {
            let h = cal.component(.hour, from: extracted)
            let m = cal.component(.minute, from: extracted)
            let baseDay = cal.startOfDay(for: pendingDate)
            return NovaTimeFormatter.civilDate(on: baseDay, hour: h, minute: m, calendar: cal)
        }
        // Solo hora, sin pending → usar `extracted` (será hoy + h:m).
        if timeWasExplicit, let extracted {
            return extracted
        }
        // Solo día, pending tiene hora → cambiar el día del pending al nuevo.
        if dayWasExplicit, let extracted, let pendingDate {
            let h = cal.component(.hour, from: pendingDate)
            let m = cal.component(.minute, from: pendingDate)
            let baseDay = cal.startOfDay(for: extracted)
            return NovaTimeFormatter.civilDate(on: baseDay, hour: h, minute: m, calendar: cal)
        }
        // Solo día, sin pending o pending sin hora → devolver día (con 9:00
        // default que viene de extractDateTime). Caller decidirá si pide hora.
        if dayWasExplicit {
            return extracted
        }
        // Ninguno explícito → no hay nada para combinar.
        return extracted
    }

    /// Missing-field metadata distinguishes a requested 09:00 from a default.
    private static func pendingHadTime(pending: PendingClarification) -> Bool {
        pending.proposedDate != nil && !pending.missingFields.contains(.time)
    }

    static func hasExplicitDayMarker(_ lower: String) -> Bool {
        dayMarker(in: lower) != nil
    }

    /// True si el input parece arrancar una nueva acción (no completar el
    /// pending). Detección conservadora: solo descartamos pending si el
    /// usuario claramente empezó algo nuevo.
    private static func hasNewActionMarkers(_ lower: String) -> Bool {
        let eventStarters = [
            "agenda ", "agéndame", "agendame", "agendar ",
            "crea evento", "crea un evento", "nuevo evento",
            "tengo reunión", "tengo reunion", "tengo clase",
            "tengo prueba", "tengo parcial", "tengo examen", "tengo final",
            "tengo entrega", "tengo cita", "tengo turno", "tengo médico",
            "tengo medico", "tengo doctor", "tengo evento",
            "salir a ", "salir con ", "ir a ", "voy a ",
            "buscar a ", "ir a buscar ",
            "reunión con ", "reunion con ",
            "juntarme con ", "almuerzo con ", "cena con ",
            "tengo que ", "crea tarea", "nueva tarea",
            "comprar ", "llamar ", "estudiar ", "leer ", "escribir ",
            "organiza mi día", "organiza el día",
            "qué tengo", "que tengo", "qué sigue", "que sigue"
        ]
        return matchesAny(lower, eventStarters)
    }

    /// Patrones de respuesta afirmativa corta.
    private static func isPendingConfirm(_ lower: String) -> Bool {
        let confirm: Set<String> = [
            "sí", "si", "sí.", "si.", "sí!", "si!",
            "dale", "dale!",
            "confirma", "confírma", "confírmalo", "confirmalo",
            "ok", "okay", "vale", "perfecto", "listo",
            "claro", "claro que sí", "claro que si",
            "así está bien", "asi esta bien", "así es", "asi es"
        ]
        return confirm.contains(lower)
    }

    /// Patrones de cancelación corta.
    private static func isPendingCancel(_ lower: String) -> Bool {
        let cancel: Set<String> = [
            "no", "no,", "no.",
            "cancela", "cancelar", "cancélalo", "cancelalo",
            "déjalo", "dejalo", "déjalo así", "dejalo asi",
            "olvídalo", "olvidalo", "olvídate", "olvidate",
            "no importa", "nada", "mejor no"
        ]
        return cancel.contains(lower)
    }

    /// Construye un `NovaIntent` usando el pending + when final.
    /// - pending.kind == .task → createTask con dueDate=when.
    /// - resto → createEvent (con isReminder según wantsReminder).
    private static func completePendingAsEvent(
        pending: PendingClarification,
        when: Date?,
        wantsReminder: Bool
    ) -> NovaIntent {
        let title = pending.proposedTitle ?? "Recordatorio"
        let combinedReminder = wantsReminder || pending.wantsReminder

        // Tarea explícita: respetar el kind original del pending.
        if pending.kind == .task {
            return .createTask(
                title: title,
                dueDate: when,
                recurrence: nil,
                wantsReminder: combinedReminder
            )
        }

        // Sin fecha resuelta no podemos crear evento — pedir hora.
        guard let when else {
            return .clarify(reason: .eventNeedsTime(title: title, partialDate: Date()))
        }

        return .createEvent(
            title: title,
            when: when,
            endTime: nil,
            location: pending.proposedLocation,
            section: pending.proposedSection,
            wantsReminder: combinedReminder
        )
    }

    private static func extractLocation(from text: String) -> String? {
        // Busca " en <X>" donde X termina en fin/coma/punto/salto-de-línea.
        // Acepta tildes y mayúsculas (case-insensitive).
        guard let range = text.range(
            of: #"(?i)(^|\s)en\s+([^.,;\n]+)"#,
            options: .regularExpression
        ) else { return nil }
        let chunk = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        // Quita el prefijo "en " (puede tener acento por ejemplo "En ")
        let withoutPrefix = chunk
            .replacingOccurrences(of: #"^(?i)en\s+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !withoutPrefix.isEmpty else { return nil }
        // Rechazo de "ubicaciones" que son en realidad expresiones horarias:
        // "en 20" / "en 20 minutos" / "en 2 horas" / "en 20 hrs" — son tiempo,
        // no lugar. Sin este filtro, FocusEvent.location quedaría con "20".
        if withoutPrefix.range(
            of: #"^\d{1,3}(\s+(min|minutos?|h|hs|hrs?|horas?))?$"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil {
            return nil
        }
        return cleanupTitle(withoutPrefix)
    }

}

/// Store central de la app. Carga desde persistencia local con fallback a demo state.
///
/// Persistencia:
/// - `events` / `tasks`: inician vacíos por diseño (la UI muestra ejemplos hasta que el
///   usuario cree el primero). Si hay datos guardados, se cargan.
/// - `suggestions` / `novaMessages`: fallback a DemoDataProvider si no hay datos guardados,
///   para que la app tenga vida desde el primer launch.
/// - `settings`: fallback a `.defaults`.
///
/// Guardado: solo en mutaciones explícitas (helpers `persist*()`). Nunca en computed
/// properties ni en cada body render — evita loops de SwiftUI.
/// Unos segundos más para terminar algo ya empezado cuando la app queda en
/// segundo plano. Sin esto iOS la congela y corta la conexión.
@MainActor
final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(_ name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

@MainActor
final class FocusDataStore: ObservableObject {
    @Published var events: [FocusEvent] {
        didSet {
            refreshHomeReply()
            if calendarCopies.target != nil, events != oldValue { copyToCalendar() }
        }
    }
    /// Lo de Focus en un calendario del iPhone, si la persona eligió uno. Solo en este iPhone (`CalendarCopies.swift`).
    @Published private(set) var calendarCopies = CalendarCopies()
    @Published private(set) var calendarCopyProblem: CalendarCopies.Problem?
    @Published private(set) var isCopyingToCalendar = false
    private var calendarCopyTask: Task<Void, Never>?
    /// Sube con cada elección: lo que se estaba copiando para la anterior ya no cuenta.
    private var calendarChoice = 0
    /// Un cambio suele venir con otros: se espera un momento y se escriben juntos.
    static var calendarCopyPause: TimeInterval = 1
    /// Eventos del calendario del iPhone (EventKit, `source: .apple`).
    /// También los de Google Calendar, si la persona lo conectó (`source: .google`).
    /// Array SEPARADO de `events` a propósito: `SupabaseSyncService` lee
    /// `events` y jamás debe subir a la nube un evento que no es de Focus.
    /// Solo se mergean en la capa de lectura (`eventsFor(date:)`). No se
    /// persisten — se re-fetchean del sistema en cada launch/refresh.
    @Published private(set) var systemEvents: [FocusEvent] = [] { didSet { refreshHomeReply() } }
    /// Lo que dura todo el día en el calendario del iPhone: un feriado, «Retiro de equipo». Va aparte: no tiene hora, así
    /// que no avisa ni ocupa un rato libre.
    @Published private(set) var allDayEvents: [FocusEvent] = []
    /// Eventos del iPhone que el usuario eliminó en Focus. Focus deja de
    /// mostrarlos y de tenerlos en cuenta; el Calendario del iPhone no se
    /// toca. Se guardan por cuenta y nunca pasan por el sync.
    struct HiddenSystemEvent: Codable, Equatable {
        let id: UUID
        /// `calendarDuplicateKey`: reconoce la misma actividad aunque el
        /// sistema le cambie el identificador o llegue por otro calendario.
        let key: String
        /// Fin del evento (o su inicio, si no tiene fin). Cuando queda fuera
        /// de la ventana que se consulta, ya no hace falta recordarlo.
        let endsAt: Date
    }
    private var hiddenSystemEvents: [HiddenSystemEvent] = []
    @Published private(set) var pendingEventDeletion: EventDeletionReceipt?
    @Published private(set) var pendingTaskDeletion: TaskDeletionReceipt?
    @Published private(set) var pendingChange: ChangeReceipt?
    /// Lo que borró el asistente desde que se abrió la app, tal como estaba.
    private var takenOut: (events: [FocusEvent], tasks: [FocusTask], series: [(rule: RepeatRule, change: SeriesChange)]) = ([], [], [])
    /// Pidió conversando que se le ordene el día: la app abre la hoja y lo apaga.
    @Published var lateDayAsked: LateDayStart?
    /// Pidió conversando que le armen el día: igual que con el atrasado.
    @Published var dayPlanAsked: DayPlanStart?
    #if DEBUG
    private var systemEventsFixture: [FocusEvent]?
    private var allDayFixture: [FocusEvent] = []
    /// Pruebas con la cuenta real: avisa de cada escritura local antes de guardarla.
    var onLocalWrite: ((UUID) -> Void)?
    #endif
    @Published var tasks: [FocusTask] { didSet { refreshHomeReply() } }
    @Published var suggestions: [NovaSuggestion]
    /// Lo que Hilante escribió por iniciativa propia, con su estado.
    @Published private(set) var hilanteInitiatives: [HilanteInitiative] = []
    /// Las otras apps que la persona conectó. Las pruebas ponen las suyas.
    var connections = ConnectionsStore.shared { didSet { followGoogle() } }
    var links = LinkedCalendars.shared { didSet { followLinks() } }
    /// Lo que Focus le escribe durante el día: ver «Mensajes del día».
    @Published private(set) var dayNotes = DayNoteBook()
    /// Cuánto se demora en llegar a lo que viene. Se calcula con la app abierta.
    @Published private(set) var trips: [Trip] = []
    /// Cuántas veces por semana quiere cada meta, y lo que dijo que no hizo.
    @Published private(set) var goalBook = GoalBook()
    /// De quién no quiere olvidarse. Solo en este iPhone.
    @Published private(set) var birthdayBook = BirthdayBook()
    /// Vacaciones, semana de pruebas o con calma: el modo puesto y lo que ya se ofreció.
    @Published private(set) var modeBook = ModeBook()
    /// Lo que ya decidió de los días que Focus le armó. Solo en este iPhone.
    @Published private(set) var planBook = PlanBook()
    /// Qué tareas avisan en un lugar y dónde queda cada uno. Solo en este iPhone (`PlaceAlerts.swift`).
    @Published private(set) var placeBook = PlaceBook()
    /// Los números que ya eligió. Se cambian con `savePhone`.
    @Published private(set) var phoneBook = PhoneBook()
    /// Dónde dejó algo, el auto, las compras y lo que le deben. Solo en este iPhone; se cambia con `changeHandy` (`Helps.swift`).
    @Published private(set) var handyBook = HandyBook()
    /// Lo que pidió conversando («llama a Ana», «llévame al dentista») y falta abrir. Lo abre la pantalla principal.
    @Published var doorAsked: AppDoor?
    /// Lo que falta para que el último aviso por lugar llegue, debajo de la respuesta.
    @Published var placeOffer: PlaceOffer?
    /// Lo que la persona le dejó para averiguar en internet. Solo en este iPhone.
    @Published private(set) var errands: [Errand] = []
    /// Falta señal para seguir con ellos: se intenta solo.
    @Published private(set) var errandsOffline = false
    /// Qué se está viendo de la pestaña Focus. La portada solo dice que algo llegó: se da por visto en su página o en la conversación.
    enum DeskSight { case away, desk, errands, findings, chat }
    var deskSight = DeskSight.away {
        didSet {
            if [.errands, .chat].contains(deskSight) { markErrandsSeen() }
            if [.findings, .chat].contains(deskSight) { markDayNotesRead() }
        }
    }
    private var errandTask: Task<Void, Never>?
    /// El intento que va en camino. Sin él, la tarea solo espera para insistir.
    private var errandInHand: UUID?
    private var errandLeftAway = false
    private var errandTries = 0
    private var errandRejectedToken: String?
    /// Cada cuánto se insiste sin señal, o si el servidor está en otra cosa.
    static var errandPauses: [TimeInterval] = [3, 6, 12, 30]
    /// Las pruebas miran qué se avisaría.
    var announceErrand: (Errand, Date?) -> Void = { UNUserNotificationCenter.current().add(FocusAlerts.errandRequest($0, at: $1)) }
    private var tripsTask: Task<Void, Never>?
    private var dayNotesTask: Task<Void, Never>?
    /// Una sesión vencida se renueva al abrir la app: con ella no se insiste.
    private var dayNotesRejectedToken: String?
    /// Cambió sus horas y lo escrito ya no calzaba: se escribe de nuevo sin esperar a mañana.
    private var rewritesNotes = false
    @Published var novaMessages: [NovaMessage] {
        didSet {
            guard !restoringHomeReply else { return }
            let isNew = novaMessages.last.map { last in !oldValue.contains { $0.id == last.id } } ?? false
            // Arriba en Hoy va lo que contesta a la persona. Lo que Focus escribe por su cuenta tiene su lugar debajo del
            // día, y no le quita la respuesta que está leyendo.
            if isNew, let last = novaMessages.last, isUnasked(last) { return }
            // Removing a pending user turn or reloading history cannot republish an old reply.
            if isNew, let reply = novaMessages.last, reply.role == .nova,
               novaErrorMessage == nil, novaPendingProposal == nil,
               // El encargo que llega con la pestaña Focus abierta ya se ve ahí.
               [.away, .chat].contains(deskSight) || !isErrand(reply.id) {
                publishHomeReply(reply)
            } else if novaMessages.last?.id != oldValue.last?.id {
                hideHomeReply(reason: .superseded)
            }
        }
    }
    /// La respuesta a un botón, que solo queda en la conversación: el cambio ya se ve donde se tocó, con «Deshacer».
    private var replyToAButton: UUID?

    private func isUnasked(_ message: NovaMessage) -> Bool {
        message.id == replyToAButton || dayNotes.notes.contains { $0.id == message.id } || hilanteInitiatives.contains { $0.messageID == message.id }
    }

    @Published private(set) var homeReplyState: HomeReplyState?
    @Published private(set) var homeReplyPhase: HomeReplyPhase = .hidden
    private var restoringHomeReply = true
    private var homeReplyDeadlineTask: Task<Void, Never>?
    private var homeReplyBeingRead: UUID?
    /// En qué pestaña: al cambiar, la que se deja no apaga la lectura de la que se abre.
    private var homeReplyReader: MainTab?

    var homeReply: NovaMessage? {
        guard homeReplyPhase != .hidden, let id = homeReplyState?.messageID else { return nil }
        return novaMessages.first { $0.id == id && $0.role == .nova }
    }
    @Published var settings: AppSettings
    /// Nombre completo de la cuenta activa, si quien la creó lo dio. Lo trae
    /// la app cuando cambia la sesión y solo se usa para saludar.
    @Published var accountFullName: String? {
        didSet {
            guard accountFullName != oldValue else { return }
            syncWidgetSnapshot()
            if settings.preferredName == nil { resyncAllLocalNotifications() }
        }
    }
    /// Cómo llama Focus a la persona: lo que escribió en «Sobre ti» o, si no
    /// ha dicho nada, el nombre de pila de su cuenta.
    var personName: String? {
        PersonalGreeting.resolve(preferred: settings.preferredName, account: accountFullName)
    }
    /// Memoria de sesión para Nova. NO persiste a disco — se reinicia con
    /// cada launch. Permite resolver "agéndalo X" o "y X" usando el último
    /// intent procesado.
    @Published var novaContext: NovaContext = NovaContext()
    /// True mientras Nova "tipea" la respuesta. Se usa en el Chat para
    /// mostrar el indicador de 3 puntos.
    @Published var isNovaTyping: Bool = false {
        didSet {
            guard oldValue, !isNovaTyping, novaWaitingText != nil else { return }
            // Después de que la respuesta termine de aplicarse.
            Task { [weak self] in self?.sendWaitingMessage() }
        }
    }
    /// Dictado o escrito mientras Focus aún respondía lo anterior. Sale solo al
    /// terminar, aunque la persona haya cambiado de pestaña.
    @Published private(set) var novaWaitingText: String?
    /// Lo que se viene a ver al tocar la pestaña Focus: está respondiendo o algo falló. Entre una respuesta y el mensaje que
    /// esperaba su turno hay un instante sin nada en curso: tocarla justo ahí abría la portada y no la conversación.
    var isTalkOpen: Bool { isNovaTyping || novaWaitingText != nil || novaErrorMessage != nil || novaAccountGateText != nil }
    /// El último que ya salió, para que su campo se vacíe.
    private(set) var novaWaitingTextSent: String?
    /// Lo que se reintentó y ya salió: deja de ser un borrador y su campo se vacía.
    @Published private(set) var novaRetriedText: String?

    // MARK: - Sync state (Bloque 3 — Supabase events/tasks)

    /// Credenciales para sync. `FocusApp` las inyecta cada vez que cambia
    /// `AuthStore.state`. Cuando es nil → modo demo o logged-out → NO sync.
    /// Cuando hay valor → store dispara fetch + upserts en background.
    struct SyncCredentials: Equatable {
        let accessToken: String
        let userId: UUID
    }
    @Published var syncCredentials: SyncCredentials? = nil
    /// Un permiso nuevo cuando el servidor rechazó el actual; `nil` si no se
    /// pudo. Lo conecta `FocusApp` con la sesión.
    var renewAccessToken: ((_ rejected: String) async -> String?)?
    /// Changes when the data owner changes, including signing out. Async Nova,
    /// sync and notification work must check this before applying results.
    private(set) var accountGeneration = UUID() {
        didSet {
            pendingEventDeletion = nil
            pendingTaskDeletion = nil
            pendingChange = nil
            takenOut = ([], [], [])
            cityOffer = nil
            placeOffer = nil
            askedForAlarms = false
            alertPromise = nil
            #if DEBUG
            systemEventsFixture = nil
            #endif
        }
    }
    private var activeAccountID: UUID?
    private var outbox = FocusSyncOutbox()
    private var recoveryEventIDs: [UUID: UUID] = [:]
    private var recoveryTaskIDs: [UUID: UUID] = [:]
    private var novaAppliedActionIDs: Set<String> = []
    /// Lo que se repite, y cómo (ver `RepeatRule`). `nil`: falta mirar qué series venían de antes de la build 92.
    @Published private(set) var repeatRules: [RepeatRule]?
    private var currentNovaActionID: String?
    private var syncTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    /// Fallos seguidos de sincronización (0 tras un éxito). La vista Hoy lo
    /// usa para no alarmar por un corte de segundos: solo avisa si persiste.
    @Published private(set) var retryAttempt = 0
    private let syncTransport: FocusSyncTransport
    private let schedulesNotifications: Bool
    private var notificationRevision = UUID()
    private let novaTransport: (NovaService.Request) async throws -> NovaService.Result
    private let dayNotesTransport: (NovaService.DayNotesRequest) async throws -> [DayNoteDraft]
    private let errandTransport: (NovaService.ErrandRequest) async throws -> Errand.Answer
    @Published private(set) var pendingSyncCount = 0
    @Published private(set) var localSaveError: String?
    @Published private(set) var notificationPermissionDenied = false
    /// El iPhone tiene negadas las notificaciones de Focus, haya o no algo que avisar.
    /// De esto depende lo que la app promete; de lo anterior, la franja de arriba.
    @Published private(set) var notificationsDenied = false
    #if DEBUG
    /// Para las pruebas que no programan avisos: ahí nadie le pregunta al iPhone.
    var testNotificationsDenied = false { didSet { notificationsDenied = testNotificationsDenied } }
    #endif
    /// Pidió una alarma y el iPhone no la deja sonar: avisa con una notificación.
    @Published private(set) var alarmPermissionDenied = false
    var localPersistenceError: String? { localSaveError }
    @Published private(set) var hasUnassignedLegacyData = FocusLocalStore.hasUnassignedLegacyData

    /// Estado visible para Ajustes → "Sincronización".
    enum SyncState: Equatable {
        case demo                       // Sin sesión → no sync
        case loggedOut                  // Logueado pero credenciales aún no llegan
        case idle                       // Logueado, no hay sync corriendo
        case syncing                    // Hay fetch/upsert activo
        case error(String)              // Última sync falló
    }
    @Published var syncState: SyncState = .demo
    @Published var lastSyncAt: Date? = nil
    /// Títulos de ítems demo descartados por el usuario. **Sí persisten** a
    /// disco — si el usuario hace swipe-borrar a un ejemplo, no debe volver
    /// a aparecer al reabrir la app. Solo aplica cuando `!hasUserData`.
    @Published var dismissedDemoEventTitles: Set<String>
    @Published var dismissedDemoTaskTitles: Set<String>

    /// IDs de items que el usuario borró localmente pero cuya soft-delete
    /// remota puede haber fallado (sin red, error transitorio). Persiste a
    /// disco; en cada `fetchRemoteAndMerge` reintentamos la soft-delete y,
    /// si el remoto todavía devuelve el ítem, lo excluimos del merge así
    /// no "revive" en la UI.
    @Published private(set) var pendingDeleteEventIds: Set<UUID>
    @Published private(set) var pendingDeleteTaskIds: Set<UUID>

    init(syncTransport: FocusSyncTransport = .live, restoreAccount: Bool = true, schedulesNotifications: Bool = true,
         novaTransport: @escaping (NovaService.Request) async throws -> NovaService.Result = NovaService.send,
         dayNotesTransport: @escaping (NovaService.DayNotesRequest) async throws -> [DayNoteDraft] = NovaService.dayNotes,
         errandTransport: @escaping (NovaService.ErrandRequest) async throws -> Errand.Answer = NovaService.errand) {
        self.dayNotesTransport = dayNotesTransport
        self.errandTransport = errandTransport
        self.syncTransport = syncTransport
        self.novaTransport = novaTransport
        #if DEBUG
        // `--real-alerts`: la prueba que espera a que el iPhone entregue el aviso.
        let arguments = CommandLine.arguments
        self.schedulesNotifications = schedulesNotifications && (!arguments.contains("--ui-testing") || arguments.contains("--real-alerts"))
        #else
        self.schedulesNotifications = schedulesNotifications
        #endif
        var shouldRestore = restoreAccount
        #if DEBUG
        if CommandLine.arguments.contains("--ui-testing") {
            shouldRestore = false
            // Device QA must never reset the user's real guest partition.
            let qaRoot = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Focus/UITests", isDirectory: true)
            FocusLocalStore.useTestingDirectory(qaRoot)
            if CommandLine.arguments.contains("--reset-fixture") {
                FocusLocalStore.clearAll()
                // Otra prueba pudo dejar dicho que este iPhone ya leyó la cuenta.
                UserDefaults.standard.removeObject(forKey: FocusLocalStore.scopedStorageKey(for: "hasSynced"))
                UserDefaults.standard.removeObject(forKey: Self.cityDeclinedKey)
                UserDefaults.standard.removeObject(forKey: LateDayStart.closedKey)
                FocusPalette.saved = CommandLine.arguments.first { $0.hasPrefix("--palette=") }
                    .flatMap { FocusPalette(rawValue: String($0.dropFirst("--palette=".count))) } ?? .blue
                // Como quien todavía no permite la IA, aunque otra prueba ya lo haya hecho en este simulador.
                if CommandLine.arguments.contains("--ask-ai-consent") { NovaAIConsent.revoke() }
            }
        }
        #endif
        let accountID = shouldRestore ? KeychainStore.get(.userId).flatMap(UUID.init(uuidString:)) : nil
        self.activeAccountID = accountID
        FocusLocalStore.activateAccount(accountID)
        let snapshot = FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot)
        var loadedEvents = snapshot?.events ?? FocusLocalStore.load([FocusEvent].self, forKey: .events) ?? []
        #if DEBUG
        if CommandLine.arguments.contains("--ui-testing"), CommandLine.arguments.contains("--habit-preview"),
           loadedEvents.isEmpty {
            loadedEvents = Self.habitPreviewEvents(now: Date())
        }
        #endif
        self.events = Self.keepingNoAlert(loadedEvents)
        self.tasks = snapshot?.tasks ?? FocusLocalStore.load([FocusTask].self, forKey: .tasks) ?? []
        self.outbox = snapshot?.outbox ?? FocusSyncOutbox()
        self.recoveryEventIDs = snapshot?.recoveryEventIDs ?? [:]
        self.recoveryTaskIDs = snapshot?.recoveryTaskIDs ?? [:]
        self.novaAppliedActionIDs = snapshot?.novaAppliedActionIDs ?? []
        self.repeatRules = snapshot?.repeats
        self.pendingSyncCount = self.outbox.mutations.count

        // Sugerencias: NO pre-seedeamos demo en el store. Las demos viven
        // solo como fallback dinámico en `displaySuggestions` cuando no hay
        // datos del usuario. Esto evita que queden "stale" referenciando
        // tareas/eventos inexistentes.
        //
        // Migración (one-shot): si el usuario tiene sugerencias persistidas
        // que coinciden por título con el seed demo legacy y siguen en
        // `.pending`, las purgamos. Las creadas por quick actions de Nova
        // (organizar, preparar mañana, etc.) tienen títulos distintos y
        // sobreviven.
        let legacyDemoSeedTitles = Set(DemoDataProvider.shared.suggestions().map(\.title))
        var loadedSuggestions = FocusLocalStore.load([NovaSuggestion].self, forKey: .suggestions) ?? []
        loadedSuggestions.removeAll { sug in
            legacyDemoSeedTitles.contains(sug.title) && sug.status == .pending
        }
        self.suggestions = loadedSuggestions

        // Chat arranca vacío para que aparezca el empty-state estilo Gemini
        // ("¿Qué quieres ordenar?" + chips). El mensaje de bienvenida vive
        // solo en la UI cuando no hay historial.
        self.novaMessages = FocusLocalStore.load([NovaMessage].self, forKey: .novaMessages) ?? []
        self.hilanteInitiatives = (FocusLocalStore.load([HilanteInitiative].self, forKey: .hilanteInitiatives) ?? []).map(\.reworded)
        self.dayNotes = (FocusLocalStore.load(DayNoteBook.self, forKey: .dayNotes) ?? DayNoteBook()).withoutAdvice
        self.trips = FocusLocalStore.load([Trip].self, forKey: .trips) ?? []
        self.goalBook = FocusLocalStore.load(GoalBook.self, forKey: .goals) ?? GoalBook()
        self.birthdayBook = FocusLocalStore.load(BirthdayBook.self, forKey: .birthdays) ?? BirthdayBook()
        self.modeBook = FocusLocalStore.load(ModeBook.self, forKey: .mode) ?? ModeBook()
        self.planBook = FocusLocalStore.load(PlanBook.self, forKey: .plans) ?? PlanBook()
        self.placeBook = Self.storedPlaces()
        self.phoneBook = FocusLocalStore.load(PhoneBook.self, forKey: .phones) ?? PhoneBook()
        self.handyBook = FocusLocalStore.load(HandyBook.self, forKey: .handy) ?? HandyBook()
        self.errands = FocusLocalStore.load([Errand].self, forKey: .errands) ?? []
        self.calendarCopies = FocusLocalStore.load(CalendarCopies.self, forKey: .calendarCopies) ?? CalendarCopies()
        self.settings = FocusLocalStore.load(AppSettings.self, forKey: .settings)
            ?? .defaults

        // Descartes de demo: cargar persistidos para que sobrevivan al cierre
        // de app. Si el usuario borró un ejemplo, no debe volver al reabrir.
        let storedDismissedEvents = FocusLocalStore.load([String].self, forKey: .dismissedDemoEvents) ?? []
        let storedDismissedTasks = FocusLocalStore.load([String].self, forKey: .dismissedDemoTasks) ?? []
        self.dismissedDemoEventTitles = Set(storedDismissedEvents)
        self.dismissedDemoTaskTitles = Set(storedDismissedTasks)

        // Cola persistente de soft-deletes pendientes. Si la app se mata
        // antes de confirmar el delete remoto, lo retomamos en el próximo
        // fetch+merge.
        let pendingEvtIds = FocusLocalStore.load([UUID].self, forKey: .pendingDeleteEvents) ?? []
        let pendingTaskIds = FocusLocalStore.load([UUID].self, forKey: .pendingDeleteTasks) ?? []
        self.pendingDeleteEventIds = Set(snapshot?.outbox.mutations.filter { $0.entity == .event && $0.operation == .delete }.map(\.id) ?? pendingEvtIds)
        self.pendingDeleteTaskIds = Set(snapshot?.outbox.mutations.filter { $0.entity == .task && $0.operation == .delete }.map(\.id) ?? pendingTaskIds)

        // Calendario del iPhone: fetch inicial (no-op si el toggle está off
        // o falta permiso) + re-fetch cuando el calendario del sistema
        // cambie por fuera (editar en la app Calendario, invite entrante…).
        SystemCalendarService.shared.onStoreChanged = { [weak self] in
            self?.refreshSystemEvents()
        }
        NovaMemoryStore.shared.reloadForCurrentAccount()
        connections.reloadForCurrentAccount()
        followGoogle()
        links.reloadForCurrentAccount()
        followLinks()
        refreshGuestOffer()
        // Hasta que el iPhone conteste vale lo último que se supo.
        if self.schedulesNotifications { notificationsDenied = UserDefaults.standard.bool(forKey: Self.notificationsDeniedKey) }
        hiddenSystemEvents = FocusLocalStore.load([HiddenSystemEvent].self, forKey: .hiddenSystemEvents) ?? []
        refreshSystemEvents()
        restoreHomeReply()
        restoreInterruptedMessage()
    }

    // MARK: - Calendario del sistema (EventKit, read-only)

    /// Re-fetchea los eventos del iPhone para la ventana visible
    /// (ayer → +45 días). Barato: query síncrona de EventKit (~ms).
    /// Si el toggle está off o no hay permiso, vacía el array.
    func refreshSystemEvents() {
        #if DEBUG
        if let systemEventsFixture {
            systemEvents = visibleSystemEvents(joined(connections.googleEvents, systemEventsFixture))
            allDayEvents = visibleSystemEvents(links.wholeDays + allDayFixture.filter { !links.isTwin($0) })
            return
        }
        #endif
        let codes = calendarCopies.codes(events), usesPhone = showsPhoneCalendar
        let google = connections.googleEvents.filter { CalendarCopies.code(in: $0.notes).map(codes.contains) != true }
        copyToCalendar()
        guard usesPhone || !google.isEmpty || !links.calendars.isEmpty else {
            allDayEvents = []
            if !systemEvents.isEmpty { showSystemEvents([]) }
            syncWidgetSnapshot()
            return
        }
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        let windowStart = cal.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart
        let windowEnd = cal.date(byAdding: .day, value: 45, to: todayStart) ?? todayStart
        // Lo eliminado que ya quedó atrás de la ventana no puede volver a
        // aparecer: se olvida para que la lista no crezca sin límite.
        let remembered = hiddenSystemEvents.filter { $0.endsAt >= windowStart }
        if remembered.count != hiddenSystemEvents.count {
            hiddenSystemEvents = remembered
            FocusLocalStore.save(remembered, forKey: .hiddenSystemEvents)
        }
        let phone = usesPhone ? SystemCalendarService.shared.events(from: windowStart, to: windowEnd, owner: activeAccountID, hiding: codes) : (timed: [], allDay: [])
        let wholeDays = visibleSystemEvents(links.wholeDays + phone.allDay.filter { !links.isTwin($0) })
        if wholeDays != allDayEvents { allDayEvents = wholeDays }
        let refreshed = visibleSystemEvents(joined(google.filter { $0.startTime >= windowStart && $0.startTime < windowEnd }, phone.timed))
        if refreshed != systemEvents { showSystemEvents(refreshed) }
        syncWidgetSnapshot()
    }

    /// Rearma los avisos si alguno depende de lo que cambió: lo que llegó con un enlace lo avisa Focus.
    private func showSystemEvents(_ next: [FocusEvent]) {
        let alerts = settings.remindersEnabled && (hasCompanions || (systemEvents + next).contains { $0.effectiveSource == .ics })
        systemEvents = next
        if alerts || notificationsFollowAgenda { resyncAllLocalNotifications() }
    }

    private func followGoogle() {
        connections.onGoogleEvents = { [weak self] in self?.refreshSystemEvents() }
    }

    private func followLinks() {
        links.onChange = { [weak self] in self?.refreshSystemEvents() }
    }

    /// El mismo calendario puede estar conectado, agregado con su enlace y también en el iPhone: cada evento sale una vez.
    private func joined(_ google: [FocusEvent], _ phone: [FocusEvent]) -> [FocusEvent] {
        let linked = links.events
        guard !google.isEmpty || !linked.isEmpty else { return phone }
        var known = Set<String>()
        // Dos cursos con la misma entrega a la misma hora son dos: lo que trae un solo calendario no se junta.
        let first = google.filter { !links.isTwin($0) }
        known.formUnion((linked + first).map(\.calendarDuplicateKey))
        return linked + first + phone.filter { !known.contains($0.calendarDuplicateKey) && !links.isTwin($0) }
    }

    /// Lo que Focus muestra del calendario del iPhone y de Google: todo menos lo que la
    /// persona eliminó aquí y lo que cambió, que ya es un evento de Focus.
    private func visibleSystemEvents(_ fetched: [FocusEvent]) -> [FocusEvent] {
        let ids = Set(hiddenSystemEvents.map(\.id)), keys = Set(hiddenSystemEvents.map(\.key))
        let changed = Set(events.compactMap(\.externalEventId))
        return fetched.filter { event in
            !ids.contains(event.id) && !keys.contains(event.calendarDuplicateKey)
                && !(event.externalEventId.map(changed.contains) ?? false)
        }
    }

    /// Lo de ese día que dura todo el día.
    func allDay(on day: Date, calendar: Calendar = .current) -> [FocusEvent] {
        let start = calendar.startOfDay(for: day)
        guard !allDayEvents.isEmpty, let next = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return allDayEvents.filter { $0.startTime < next && ($0.endTime ?? $0.startTime) > start || calendar.isDate($0.startTime, inSameDayAs: start) }
    }

    /// Para el asistente: el resto de su calendario ya va con los eventos, y esto no tiene hora.
    func allDayItems(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> [ConnectedItem] {
        let today = calendar.startOfDay(for: now)
        // El del iPhone, solo si la persona lo permitió. El que agregó con un enlace, siempre: ahí se lo dice antes.
        return allDayEvents.filter { $0.effectiveSource == .ics || settings.assistantUsesCalendar == true }.compactMap { event in
            let last = calendar.startOfDay(for: (event.endTime ?? event.startTime).addingTimeInterval(-1)), first = max(event.startTime, today)
            guard last >= today || calendar.isDate(event.startTime, inSameDayAs: today) else { return nil }
            // Hasta qué día, y no cuántos: al planear la semana, la IA ponía cosas en el segundo.
            let until = last.formatted(Date.FormatStyle(locale: Locale(identifier: "es"), calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).day().month(.wide)).replacingOccurrences(of: ",", with: "")
            // Su fecha va desde hoy: lo que ya venía de antes se dice, para que no cuente que recién empieza.
            let whole = event.startTime < today ? "Ya empezó y dura todo el día" : "Dura todo el día", isLast = calendar.isDate(first, inSameDayAs: last)
            return ConnectedItem(id: event.id.uuidString, source: .calendar, title: event.title,
                                 text: whole + (!isLast ? ", hasta el \(until)" : event.startTime < today ? ", hasta hoy" : ""), date: first)
        }
    }

    /// El calendario del iPhone se ve en Focus.
    var showsPhoneCalendar: Bool { settings.systemCalendarOn && canReadCalendar }
    /// El iPhone le da permiso a Focus.
    var canReadCalendar: Bool { SystemCalendarService.shared.isAuthorized || previewsCalendar }

    /// Pide el permiso si falta y trae los eventos. Devuelve si quedó conectado.
    func connectSystemCalendar() async -> Bool {
        #if DEBUG
        if CommandLine.arguments.contains("--ui-testing"), CommandLine.arguments.contains("--calendar-preview") {
            updateSettings { $0.showSystemCalendar = true }
            previewSystemCalendar()
            previewShelves()
            return true
        }
        #endif
        let service = SystemCalendarService.shared
        let granted = service.isAuthorized ? true : await service.requestAccess()
        updateSettings { $0.showSystemCalendar = granted }
        refreshSystemEvents()
        return granted
    }

    // MARK: Lo de Focus en el calendario

    /// Pone al día lo que está allá. Repetirlo no cuesta: sin cambios no toca el calendario.
    func copyToCalendar(now: Date = Date()) {
        guard calendarCopies.target != nil else { return }
        let before = calendarCopyTask
        before?.cancel()
        guard showsPhoneCalendar else { return }
        let generation = accountGeneration, choice = calendarChoice, time = BackgroundTime("copiar-al-calendario")
        calendarCopyTask = Task { [weak self] in
            defer { time.end() }
            try? await Task.sleep(for: .seconds(Self.calendarCopyPause))
            // El anterior pudo quedar escribiendo. Sin esperarlo no se sabe qué dejó allá, y lo que la persona borrara
            // mientras tanto quedaba copiado para siempre.
            await before?.value
            guard !Task.isCancelled, let self, self.accountGeneration == generation, self.calendarChoice == choice, self.showsPhoneCalendar else { return }
            let copies = self.calendarCopies
            guard copies.target != nil, !copies.plan(self.events, now: now).isEmpty else { return self.calendarCopyProblem = nil }
            self.isCopyingToCalendar = true
            let result = await CalendarCopier.shared.update(copies, with: self.events, now: now)
            // Mientras escribía pudo cambiar la cuenta o el calendario: eso ya se ocupa de lo suyo.
            guard self.accountGeneration == generation, self.calendarChoice == choice else { return }
            self.isCopyingToCalendar = false
            self.keep(result)
        }
    }

    private func keep(_ result: Result<CalendarCopies, CalendarCopies.Problem>) {
        switch result {
        case .success(let copies):
            calendarCopyProblem = nil
            guard copies.written != calendarCopies.written else { return }
            // Solo lo que quedó allá: mientras tanto pudo pedir que diga «Ocupado».
            calendarCopies.written = copies.written
            FocusLocalStore.save(calendarCopies, forKey: .calendarCopies)
        case .failure(let problem): calendarCopyProblem = problem
        }
    }

    /// Elige dónde se copia, o que ya no se copie. `removing`: quita de donde estaba lo que Focus puso.
    func copyEvents(to target: CalendarCopies.Target?, hidesDetails: Bool = false, removing: Bool = false, now: Date = Date()) {
        let before = calendarCopies
        calendarCopyTask?.cancel()
        calendarChoice += 1
        (calendarCopies, calendarCopyProblem, isCopyingToCalendar) = (CalendarCopies(target: target, hidesDetails: hidesDetails), nil, false)
        FocusLocalStore.save(calendarCopies, forKey: .calendarCopies)
        guard removing, before.target != nil else { return copyToCalendar(now: now) }
        let time = BackgroundTime("quitar-del-calendario"), events = events
        Task { [weak self] in
            defer { time.end() }
            _ = await CalendarCopier.shared.remove(before, of: events, now: now)
            self?.copyToCalendar(now: now)
        }
    }

    func hideDetailsInCalendar(_ hides: Bool) {
        guard calendarCopies.hidesDetails != hides else { return }
        calendarCopies.hidesDetails = hides
        FocusLocalStore.save(calendarCopies, forKey: .calendarCopies)
        copyToCalendar()
    }

    /// Los calendarios donde se puede copiar.
    var calendarsToCopyTo: [CalendarCopies.Target] {
        #if DEBUG
        if CalendarCopier.testShelf != nil { return ListShelf.targets }
        #endif
        return SystemCalendarService.shared.writableCalendars()
    }

    #if DEBUG
    /// Las pruebas tienen su calendario: no hace falta el permiso del iPhone.
    private var previewsCalendar: Bool { CalendarCopier.testShelf != nil }
    #else
    private var previewsCalendar: Bool { false }
    #endif

    /// El calendario se ve en Focus y falta saber si el asistente también lo usa.
    var asksAboutCalendarUse: Bool {
        settings.assistantUsesCalendar == nil && systemEvents.contains { $0.effectiveSource == .apple } && (syncCredentials != nil || systemCalendarIsPreview)
    }

    #if DEBUG
    private var systemCalendarIsPreview: Bool { systemEventsFixture != nil }

    /// Los calendarios de mentira donde se puede copiar.
    func previewShelves() {
        let shelves = Dictionary(uniqueKeysWithValues: ListShelf.targets.map { ($0.id, ListShelf()) })
        CalendarCopier.testShelf = { id in
            guard let shelf = shelves[id] else { throw CalendarCopies.Problem.noCalendar }
            return shelf
        }
    }

    /// QA (`--ui-testing --calendar-preview`): el calendario de alguien con
    /// videollamadas, sin permiso ni EventKit.
    func previewSystemCalendar(now: Date = Date()) {
        let day = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400)
        func event(_ title: String, _ from: Double, _ hours: Double, place: String? = nil, notes: String? = nil) -> FocusEvent {
            FocusEvent(title: title, notes: notes, startTime: day.addingTimeInterval(from * 3_600),
                       endTime: day.addingTimeInterval((from + hours) * 3_600), section: .reunion, location: place,
                       source: .apple, externalEventId: title)
        }
        func whole(_ title: String, _ day: Date) -> FocusEvent {
            FocusEvent(title: title, startTime: day, endTime: day.addingTimeInterval(86_399), section: .personal, source: .apple, externalEventId: title)
        }
        receiveSystemEventsForTesting([
            event("Reunión de equipo", 11, 1.5, place: "Reunión de Microsoft Teams",
                  notes: "Unirse: https://teams.microsoft.com/l/meetup-join/19%3ameeting_QA/0"),
            event("Inicio de proyecto", 15, 0.5, place: "https://us06web.zoom.us/j/81100000000?pwd=QA-ejemplo.1"),
            event("Dentista", 18, 1, place: "Av. Providencia 123")
        ], allDay: [whole("Retiro de equipo", day)] + (CommandLine.arguments.contains("--all-day-today") ? [whole("Feriado", day.addingTimeInterval(-86_400))] : []))
    }
    #else
    private var systemCalendarIsPreview: Bool { false }
    #endif

    /// Un borrado o su reversión solo se confirman si el archivo quedó escrito.
    private func commitHiddenSystemEvents(_ next: [HiddenSystemEvent]) -> Bool {
        guard FocusLocalStore.saveSync(next, forKey: .hiddenSystemEvents) else {
            localSaveError = "No pudimos guardar el cambio. Revisa el espacio disponible en tu iPhone e inténtalo de nuevo."
            return false
        }
        localSaveError = nil
        hiddenSystemEvents = next
        return true
    }

    private func hideSystemEvent(_ event: FocusEvent) -> Bool {
        let hidden = HiddenSystemEvent(id: event.id, key: event.calendarDuplicateKey,
                                       endsAt: event.endTime ?? event.startTime)
        guard commitHiddenSystemEvents(hiddenSystemEvents + [hidden]) else { return false }
        allDayEvents = visibleSystemEvents(allDayEvents)
        showSystemEvents(visibleSystemEvents(systemEvents))
        syncWidgetSnapshot()
        return true
    }

    private func restoreSystemEvent(_ event: FocusEvent) -> Bool {
        let next = hiddenSystemEvents.filter { $0.id != event.id }
        guard next.count < hiddenSystemEvents.count, commitHiddenSystemEvents(next) else { return false }
        // Volver a consultar EventKit respeta permisos revocados y cambios del
        // calendario durante los diez segundos que dura Deshacer.
        refreshSystemEvents()
        return true
    }

    #if DEBUG
    /// Solo pruebas: entrega lo que devolvería el calendario del iPhone, sin
    /// pedir permiso ni leer EventKit.
    func receiveSystemEventsForTesting(_ fetched: [FocusEvent], allDay: [FocusEvent] = []) {
        (systemEventsFixture, allDayFixture) = (fetched, allDay)
        refreshSystemEvents()
    }
    #endif

    private func persistPendingDeleteEvents() {
        FocusLocalStore.save(Array(pendingDeleteEventIds), forKey: .pendingDeleteEvents)
    }
    private func persistPendingDeleteTasks() {
        FocusLocalStore.save(Array(pendingDeleteTaskIds), forKey: .pendingDeleteTasks)
    }

    private func persistDismissedDemoEvents() {
        FocusLocalStore.save(Array(dismissedDemoEventTitles), forKey: .dismissedDemoEvents)
    }
    private func persistDismissedDemoTasks() {
        FocusLocalStore.save(Array(dismissedDemoTaskTitles), forKey: .dismissedDemoTasks)
    }

    func dismissDemoEvent(title: String) {
        dismissedDemoEventTitles.insert(title)
        persistDismissedDemoEvents()
    }
    func dismissDemoTask(title: String) {
        dismissedDemoTaskTitles.insert(title)
        persistDismissedDemoTasks()
    }

    // MARK: - Explicit recovery

    private var legacyImportKey: String { FocusLocalStore.scopedStorageKey(for: "legacyImported") }

    var legacyRecoveryCount: Int {
        guard !UserDefaults.standard.bool(forKey: legacyImportKey) else { return 0 }
        let source = FocusLocalStore.legacyRecoverySnapshot()
        return recoverableEvents(source.events).count + recoverableTasks(source.tasks).count
    }

    var guestRecoveryCount: Int {
        guard let source = guestSource else { return 0 }
        return recoverableEvents(source.events).count + recoverableTasks(source.tasks).count
    }

    /// Lo guardado en este iPhone sin cuenta, menos lo que esta ya tiene. No vuelve
    /// aunque la persona lo haya borrado después.
    private var guestSource: FocusSyncSnapshot? {
        guard activeAccountID != nil, var source = FocusLocalStore.guestRecoverySnapshot() else { return nil }
        source.events.removeAll { recoveryEventIDs[$0.id] != nil }
        source.tasks.removeAll { recoveryTaskIDs[$0.id] != nil }
        return source
    }

    /// Cuántas cosas guardadas sin cuenta se ofrecen en Hoy. Sin esa pregunta, crear la
    /// cuenta parecía borrarlo todo: quedaba en Ajustes, donde nadie lo busca.
    @Published private(set) var guestOffer = 0
    /// Lo que la persona dejó para después con «Ahora no».
    private var guestDeclinedKey: String { FocusLocalStore.scopedStorageKey(for: "guestDeclined") }
    /// Lo que alguna cuenta de este iPhone ya se llevó: a otra persona no se le ofrece
    /// como suyo. En Ajustes sigue estando.
    static let guestTakenKey = "focus.v2.guestTaken"

    /// Lo que se ofrece en Hoy.
    private var offeredGuestData: FocusSyncSnapshot? {
        guard var source = guestSource else { return nil }
        let taken = Set(UserDefaults.standard.stringArray(forKey: Self.guestTakenKey) ?? [])
        source.events = recoverableEvents(source.events).filter { !taken.contains($0.id.uuidString) }
        source.tasks = recoverableTasks(source.tasks).filter { !taken.contains($0.id.uuidString) }
        return source
    }

    private func refreshGuestOffer() {
        // Primero hay que saber qué tiene la cuenta.
        guard activeAccountID != nil, UserDefaults.standard.bool(forKey: hasSyncedKey) else { return guestOffer = 0 }
        pairGuestCopies()
        guard let source = offeredGuestData else { return guestOffer = 0 }
        let declined = Set(UserDefaults.standard.stringArray(forKey: guestDeclinedKey) ?? [])
        // Si todo ya pasó no se molesta a nadie: añadirlo no cambiaría nada a la vista.
        let today = Calendar.current.startOfDay(for: Date())
        let current = source.tasks.contains { !$0.done } || source.events.contains {
            $0.status != .done && $0.status != .cancelled && ($0.startTime >= today || $0.isReminder == true)
        }
        let ids = Self.ids(of: source)
        guestOffer = current && ids.contains { !declined.contains($0) } ? ids.count : 0
    }

    private static func ids(of source: FocusSyncSnapshot) -> [String] {
        (source.events.map(\.id) + source.tasks.map(\.id)).map(\.uuidString)
    }

    /// «Ahora no»: siguen en Ajustes, y Hoy solo vuelve a preguntar si después hay algo más.
    func declineGuestOffer() {
        UserDefaults.standard.set(offeredGuestData.map(Self.ids) ?? [], forKey: guestDeclinedKey)
        guestOffer = 0
    }

    /// Lo que la persona volvió a escribir con su cuenta queda unido a su copia: aunque
    /// después lo mueva, lo complete o lo borre, no se le vuelve a ofrecer.
    private func pairGuestCopies() {
        guard let guest = FocusLocalStore.guestRecoverySnapshot() else { return }
        let sameEvent = ownEvents(), sameTask = ownTasks()
        var paired = false
        for event in guest.events where recoveryEventIDs[event.id] == nil {
            guard let own = sameEvent(event) else { continue }
            recoveryEventIDs[event.id] = own
            paired = true
        }
        for task in guest.tasks where recoveryTaskIDs[task.id] == nil {
            guard let own = sameTask(task) else { continue }
            recoveryTaskIDs[task.id] = own
            paired = true
        }
        if paired { persistSyncSnapshot() }
        let mine = guest.events.map(\.id).filter { recoveryEventIDs[$0] != nil } + guest.tasks.map(\.id).filter { recoveryTaskIDs[$0] != nil }
        let known = Set(UserDefaults.standard.stringArray(forKey: Self.guestTakenKey) ?? [])
        let taken = known.union(mine.map(\.uuidString))
        if taken.count > known.count { UserDefaults.standard.set(Array(taken), forKey: Self.guestTakenKey) }
    }

    #if DEBUG
    /// Solo pruebas de interfaz: la pregunta sin abrir una cuenta.
    func previewGuestOffer(_ count: Int) { guestOffer = count }
    #endif

    @discardableResult
    func importLegacyDataIntoCurrentAccount() -> Bool {
        guard !UserDefaults.standard.bool(forKey: legacyImportKey) else { return true }
        guard importRecoveredData(FocusLocalStore.legacyRecoverySnapshot()) else { return false }
        UserDefaults.standard.set(true, forKey: legacyImportKey)
        objectWillChange.send()
        return true
    }

    /// Ajustes lleva todo lo guardado sin cuenta; Hoy, solo lo que ofreció.
    @discardableResult
    func importGuestDataIntoCurrentAccount(onlyOffered: Bool = false) -> Bool {
        guard let source = onlyOffered ? offeredGuestData : guestSource, importRecoveredData(source) else { return false }
        UserDefaults.standard.removeObject(forKey: guestDeclinedKey)
        refreshGuestOffer()
        return true
    }

    /// La misma actividad, escrita otra vez: igual título y a lo más 10 minutos de diferencia.
    private func ownEvents() -> (FocusEvent) -> UUID? {
        let byTitle = Dictionary(grouping: events) { PersonalHabits.normalized($0.title) }
        return { event in
            byTitle[PersonalHabits.normalized(event.title)]?.first { abs($0.startTime.timeIntervalSince(event.startTime)) <= 600 }?.id
        }
    }

    /// Un pendiente por hacer con el mismo título y el mismo día es el mismo pendiente.
    private func ownTasks() -> (FocusTask) -> UUID? {
        func key(_ task: FocusTask) -> String? {
            guard !task.done else { return nil }
            let day = task.dueDate.map { Int(Calendar.current.startOfDay(for: $0).timeIntervalSince1970) }
            return PersonalHabits.normalized(task.title) + "|" + (day.map(String.init) ?? "")
        }
        let byKey = Dictionary(tasks.compactMap { task in key(task).map { ($0, task.id) } }, uniquingKeysWith: { first, _ in first })
        return { task in key(task).flatMap { byKey[$0] } }
    }

    /// Lo que la persona volvió a escribir con su cuenta ya está: no se cuenta ni se repite.
    private func recoverableEvents(_ source: [FocusEvent]) -> [FocusEvent] {
        var seen = Set(events.map(\.id))
        let same = ownEvents()
        return source.filter { event in
            let destination = recoveryEventIDs[event.id] ?? event.id
            guard !event.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !seen.contains(event.id), same(event) == nil else { return false }
            return seen.insert(destination).inserted
        }
    }

    private func recoverableTasks(_ source: [FocusTask]) -> [FocusTask] {
        var seen = Set(tasks.map(\.id))
        let same = ownTasks()
        return source.filter { task in
            let destination = recoveryTaskIDs[task.id] ?? task.id
            guard !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !seen.contains(task.id), same(task) == nil else { return false }
            return seen.insert(destination).inserted
        }
    }

    private func importRecoveredData(_ source: FocusSyncSnapshot) -> Bool {
        let incomingEvents = recoverableEvents(source.events)
        let incomingTasks = recoverableTasks(source.tasks)
        guard commitLocalMutation({
            // Cloud primary keys are global across owners. Recovered records get
            // destination-owned IDs, persisted in the same transaction as data.
            // Repeating an import or recovering another source reuses the mapping.
            let currentEvents = Set(events.map(\.id))
            let currentTasks = Set(tasks.map(\.id))
            // Lo que ya estaba en la cuenta ocupa el lugar de su copia: los enlaces entre
            // tareas y eventos apuntan a él y no se vuelve a ofrecer.
            let sameEvent = ownEvents(), sameTask = ownTasks()
            for event in source.events where recoveryEventIDs[event.id] == nil {
                recoveryEventIDs[event.id] = sameEvent(event)
                    ?? (currentEvents.contains(event.id) || activeAccountID == nil ? event.id : UUID())
            }
            for task in source.tasks where recoveryTaskIDs[task.id] == nil {
                recoveryTaskIDs[task.id] = sameTask(task)
                    ?? (currentTasks.contains(task.id) || activeAccountID == nil ? task.id : UUID())
            }
            for original in incomingEvents {
                let copy = FocusEvent(
                    id: recoveryEventIDs[original.id] ?? original.id,
                    title: original.title, notes: original.notes, startTime: original.startTime,
                    endTime: original.endTime, section: original.section, status: original.status,
                    location: original.location, featured: original.featured,
                    linkedTaskIds: original.linkedTaskIds.map { recoveryTaskIDs[$0] ?? $0 },
                    source: original.source, externalCalendarId: original.externalCalendarId,
                    externalEventId: original.externalEventId, url: original.url,
                    lastSyncedAt: original.lastSyncedAt, isReminder: original.isReminder,
                    inferredDuration: original.inferredDuration, reminderOffsets: original.reminderOffsets,
                    reminderNotes: original.reminderNotes, subtitle: original.subtitle, alarm: original.alarm,
                    seriesID: original.seriesID
                )
                events.append(copy)
                enqueueSync(.event, id: copy.id, operation: .upsert)
            }
            // Lo que se repetía sigue repitiéndose en la cuenta.
            let known = Set((repeatRules ?? []).map(\.key))
            let arriving = (source.repeats ?? []).filter { !known.contains($0.key) }
            if !arriving.isEmpty { repeatRules = (repeatRules ?? []) + arriving }
            for original in incomingTasks {
                let copy = FocusTask(
                    id: recoveryTaskIDs[original.id] ?? original.id, title: original.title,
                    notes: original.notes, done: original.done, doneAt: original.doneAt,
                    priority: original.priority, category: original.category,
                    dueDate: original.dueDate, dueTime: original.dueTime, subtasks: original.subtasks,
                    linkedEventId: original.linkedEventId.map { recoveryEventIDs[$0] ?? $0 },
                    parentTaskId: original.parentTaskId.map { recoveryTaskIDs[$0] ?? $0 }
                )
                tasks.append(copy)
                enqueueSync(.task, id: copy.id, operation: .upsert)
            }
            events.sort { $0.startTime < $1.startTime }
        }) else { return false }
        requestSync()
        carryPlaceAlerts(tasks: recoveryTaskIDs.filter { moved in incomingTasks.contains { $0.id == moved.key } })
        resyncAllLocalNotifications()
        return true
    }

    // MARK: - Nova context (memoria de sesión)

    /// Actualiza el contexto después de procesar un intent. Permite que el
    /// siguiente turno resuelva referencias ("agéndalo como tarea") sin
    /// pedirle al usuario que repita.
    ///
    /// **Topic focus**: si pasamos `eventId`, lo PROMOVEMOS al frente de
    /// `discussedEvents` — eso permite que un reminder pedido en el
    /// siguiente turno se resuelva implícitamente a este evento.
    /// Conservamos los otros items discutidos para que el user pueda
    /// volver a un tema anterior sin perder contexto. Cap en 5 items.
    func updateNovaContext(
        from input: String,
        title: String,
        date: Date? = nil,
        location: String? = nil,
        section: EventSection? = nil,
        kind: NovaContext.Kind,
        eventId: UUID? = nil,
        taskId: UUID? = nil
    ) {
        var newDiscussed = novaContext.discussedEvents.filter { $0.isFresh }
        if let eid = eventId {
            // Remueve duplicados y reinsertala adelante con timestamp nuevo.
            newDiscussed.removeAll { $0.eventId == eid }
            newDiscussed.insert(
                DiscussedEvent(eventId: eid, title: title, mentionedAt: Date()),
                at: 0
            )
            newDiscussed = Array(newDiscussed.prefix(5))
        }
        novaContext = NovaContext(
            lastInputText: input,
            lastTitle: title,
            lastDate: date,
            lastLocation: location,
            lastSection: section,
            lastIntentKind: kind,
            lastEventId: eventId,
            lastTaskId: taskId,
            pendingClarification: nil,
            discussedEvents: newDiscussed,
            updatedAt: Date()
        )
    }

    /// Promueve un evento al frente de `discussedEvents` sin cambiar el
    /// resto del contexto. Útil cuando el user MENCIONA un evento
    /// existente (sin crearlo/editarlo) — eso también lo pone "en foco"
    /// para resolución de futuras referencias ambiguas.
    func promoteDiscussedEvent(eventId: UUID, title: String) {
        var ctx = novaContext
        var newDiscussed = ctx.discussedEvents.filter { $0.isFresh }
        newDiscussed.removeAll { $0.eventId == eventId }
        newDiscussed.insert(
            DiscussedEvent(eventId: eventId, title: title, mentionedAt: Date()),
            at: 0
        )
        ctx.discussedEvents = Array(newDiscussed.prefix(5))
        ctx.updatedAt = Date()
        novaContext = ctx
    }

    /// Detecta menciones de eventos existentes en el texto del user y
    /// promueve cada match al frente de `discussedEvents`. Llamar antes
    /// de procesar el intent — así el parser ya tiene el topic focus
    /// correcto para resolver referencias implícitas en el MISMO turno.
    ///
    /// Cuenta el título entero o una palabra propia de él, completa. Las que
    /// están en cualquier frase no: «Después tengo que ir al taller» viajaba con
    /// cada mensaje que dijera «tengo», y Focus creía que se hablaba de eso.
    func detectAndPromoteMentions(in userText: String, now: Date = Date()) {
        func plain(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_CL")).lowercased() }
        func words(_ text: String) -> [String] { text.split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        let said = plain(userText), saidWords = Set(words(said))
        let mentioned = assistantEvents.filter { event in
            let title = plain(event.title).trimmingCharacters(in: .whitespacesAndNewlines)
            guard title.count >= 4 else { return false }
            return said.contains(title) || words(title).contains { $0.count >= 4 && !Self.everydayWords.contains($0) && saidWords.contains($0) }
        }
        // Queda de primero lo que viene más pronto: de una actividad que se repite,
        // la próxima y no la de dentro de tres meses.
        let gone = mentioned.filter { $0.startTime < now }.sorted { $0.startTime < $1.startTime }
        let coming = mentioned.filter { $0.startTime >= now }.sorted { $0.startTime > $1.startTime }
        for event in gone.suffix(5) + coming.suffix(5) { promoteDiscussedEvent(eventId: event.id, title: event.title) }
    }

    /// Las mismas que descarta el servidor (`common` en `novaAdvice.js`).
    private static let everydayWords: Set<String> = [
        "tengo", "tiene", "tienes", "luego", "para", "seguir", "hacer", "quiero", "puedo", "despues", "antes", "hasta", "desde",
        "manana", "pasado", "tarde", "noche", "semana", "hora", "horas", "minutos", "media", "como", "cuando", "donde", "esta", "este",
        "esto", "algo", "todo", "todos", "sobre", "entre", "porque", "pero", "tambien", "evento", "tarea", "recordatorio", "clase",
        "reunion", "trabajar", "trabajando"
    ]

    /// Guarda una aclaración pendiente. El siguiente turno del usuario
    /// (corto: solo hora, solo día, "sí", "no", etc.) puede usar este
    /// pending para completar la acción sin perder contexto.
    func setPendingClarification(_ pending: PendingClarification) {
        var ctx = novaContext
        ctx.pendingClarification = pending
        ctx.updatedAt = Date()
        novaContext = ctx
    }

    /// Limpia solo el pending sin tocar el resto del contexto.
    func clearPendingClarification() {
        guard novaContext.pendingClarification != nil else { return }
        var ctx = novaContext
        ctx.pendingClarification = nil
        novaContext = ctx
    }

    func clearNovaContext() {
        novaContext = NovaContext()
    }

    // MARK: - Sync coordination (called by FocusApp on auth changes)

    /// La sesión se cerró en otra parte: el día de la cuenta sigue aquí, sin subir ni
    /// bajar nada, hasta que la persona entre otra vez.
    @Published private(set) var sessionEnded = false

    func sessionChanged(ended: Bool) {
        guard sessionEnded != ended else { return }
        sessionEnded = ended
        // Ya entró: lo que iba a escribir vuelve al campo, y la tarjeta que se lo pedía se retira.
        if !ended { novaAccountGateText = nil }
    }

    /// An account switch loads a separate local partition. Guest/legacy data is
    /// never uploaded implicitly to whichever account signs in next.
    func applyAuthChange(accessToken: String?, userId: UUID?) {
        let nextAccount = (accessToken != nil) ? userId : nil
        if nextAccount != activeAccountID {
            accountGeneration = UUID()
            syncTask?.cancel()
            syncTask = nil
            retryTask?.cancel()
            retryTask = nil
            retryAttempt = 0
            cancelNovaRequest()
            novaAccountGateText = nil
            carriedDraftAccountChanges += 1
            if carriedDraftAccountChanges > 1 { carriedDraft = nil }
            let choices = activeAccountID == nil ? settings : nil
            let signedInNow = justAskedToSignIn(for: nextAccount)
            let drafts = signedInNow ? takeGuestDrafts() : [:]
            let answers = signedInNow ? NovaMemoryStore.shared.takeAnswers() : []
            let birthdays = signedInNow ? birthdayBook : BirthdayBook()
            let places = signedInNow ? placeBook.places : []
            let phones = signedInNow ? phoneBook : PhoneBook()
            let handy = signedInNow ? handyBook : HandyBook()
            let calendars = signedInNow ? links.takeForNewAccount() : []
            if !birthdays.people.isEmpty { FocusLocalStore.clear(.birthdays) }
            activeAccountID = nextAccount
            FocusLocalStore.activateAccount(nextAccount)
            connections.reloadForCurrentAccount()
            links.reloadForCurrentAccount()
            loadCurrentAccount(guestChoices: choices)
            for (field, text) in drafts where unsentDraft(in: field) == nil { keepDraft(text, in: field) }
            NovaMemoryStore.shared.reloadForCurrentAccount()
            NovaMemoryStore.shared.receive(answers)
            receiveBirthdays(birthdays)
            receivePlaces(places)
            receivePhones(phones)
            receiveHandy(handy)
            links.receive(calendars)
            leaveSession()
            resyncAllLocalNotifications()
        }
        guard let accessToken, let userId else {
            syncCredentials = nil
            syncState = .demo
            return
        }
        let credentials = SyncCredentials(accessToken: accessToken, userId: userId)
        let changed = syncCredentials != credentials
        syncCredentials = credentials
        if changed {
            retryTask?.cancel()
            retryTask = nil
            syncState = .idle
            requestSync()
            errandRejectedToken = nil
            workOnErrands()
        }
    }

    // MARK: - Bienvenida

    /// Lo que la persona contesta antes de entrar (su nombre, si trae su
    /// calendario) acompaña a la primera cuenta que abra después.
    static let welcomeKey = "focus.v2.welcomeAnswers"

    func answerWelcome(_ mutator: (inout AppSettings) -> Void) {
        guard updateSettings(mutator) else { return }
        UserDefaults.standard.set(true, forKey: Self.welcomeKey)
    }

    private func carryWelcome(from guest: AppSettings) {
        guard activeAccountID != nil, UserDefaults.standard.bool(forKey: Self.welcomeKey) else { return }
        var carried = settings
        carried.preferredName = carried.preferredName ?? guest.preferredName
        carried.showSystemCalendar = carried.showSystemCalendar ?? guest.showSystemCalendar
        carried.assistantUsesCalendar = carried.assistantUsesCalendar ?? guest.assistantUsesCalendar
        guard FocusLocalStore.saveSync(carried, forKey: .settings) else { return }
        settings = carried
        UserDefaults.standard.removeObject(forKey: Self.welcomeKey)
    }

    /// Una cuenta que se abre por primera vez en este iPhone sigue como la persona lo dejó
    /// sin ella: con su tema, y con los avisos que apagó todavía apagados. Su nombre y lo
    /// que puede leer la IA no: el iPhone puede ser de otra persona, y se le pregunta.
    private func carryChoices(from guest: AppSettings) {
        var carried = settings
        carried.appearance = guest.appearance
        carried.novaPersonality = guest.novaPersonality
        carried.replyLength = guest.replyLength
        carried.ownStyle = guest.ownStyle
        carried.writingHours = guest.writingHours
        carried.novaMemoryEnabled = guest.novaMemoryEnabled
        carried.showSystemCalendar = guest.showSystemCalendar
        carried.notificationsEnabled = guest.notificationsEnabled
        carried.remindersEnabled = guest.remindersEnabled
        carried.eventAlertStyle = guest.eventAlertStyle
        carried.morningSummaryEnabled = guest.morningSummaryEnabled
        carried.morningSummaryMinutes = guest.morningSummaryMinutes
        carried.proactiveAdviceEnabled = guest.proactiveAdviceEnabled
        carried.adviceTopic = guest.adviceTopic
        carried.hilanteInitiativeEnabled = guest.hilanteInitiativeEnabled
        carried.habitProposalsEnabled = guest.habitProposalsEnabled
        guard carried != settings, FocusLocalStore.saveSync(carried, forKey: .settings) else { return }
        settings = carried
    }

    /// «Sin aviso» se guardaba así hasta el build 54, y desde el 55 se leía como «nadie eligió».
    private static func keepingNoAlert(_ saved: [FocusEvent]) -> [FocusEvent] {
        saved.map { event in
            guard event.isReminder == false, event.reminderOffsets == nil else { return event }
            var event = event
            event.reminderOffsets = []
            return event
        }
    }

    private func loadCurrentAccount(guestChoices: AppSettings? = nil) {
        let previous = settings
        restoringHomeReply = true
        homeReplyDeadlineTask?.cancel()
        let snapshot = FocusLocalStore.load(FocusSyncSnapshot.self, forKey: .syncSnapshot)
        calendarCopyTask?.cancel()
        // Antes que las actividades: lo de una cuenta no puede llegar al calendario que eligió otra.
        (calendarCopies, calendarCopyProblem, isCopyingToCalendar) = (FocusLocalStore.load(CalendarCopies.self, forKey: .calendarCopies) ?? CalendarCopies(), nil, false)
        events = Self.keepingNoAlert(snapshot?.events ?? [])
        tasks = snapshot?.tasks ?? []
        outbox = snapshot?.outbox ?? FocusSyncOutbox()
        recoveryEventIDs = snapshot?.recoveryEventIDs ?? [:]
        recoveryTaskIDs = snapshot?.recoveryTaskIDs ?? [:]
        novaAppliedActionIDs = snapshot?.novaAppliedActionIDs ?? []
        repeatRules = snapshot?.repeats
        pendingSyncCount = outbox.mutations.count
        pendingDeleteEventIds = Set(outbox.mutations.filter { $0.entity == .event && $0.operation == .delete }.map(\.id))
        pendingDeleteTaskIds = Set(outbox.mutations.filter { $0.entity == .task && $0.operation == .delete }.map(\.id))
        suggestions = FocusLocalStore.load([NovaSuggestion].self, forKey: .suggestions) ?? []
        novaMessages = FocusLocalStore.load([NovaMessage].self, forKey: .novaMessages) ?? []
        unsentDrafts = nil
        fieldTexts = [:]
        hilanteInitiatives = (FocusLocalStore.load([HilanteInitiative].self, forKey: .hilanteInitiatives) ?? []).map(\.reworded)
        dayNotesTask?.cancel()
        dayNotesTask = nil
        dayNotes = (FocusLocalStore.load(DayNoteBook.self, forKey: .dayNotes) ?? DayNoteBook()).withoutAdvice
        tripsTask?.cancel()
        trips = FocusLocalStore.load([Trip].self, forKey: .trips) ?? []
        goalBook = FocusLocalStore.load(GoalBook.self, forKey: .goals) ?? GoalBook()
        birthdayBook = FocusLocalStore.load(BirthdayBook.self, forKey: .birthdays) ?? BirthdayBook()
        modeBook = FocusLocalStore.load(ModeBook.self, forKey: .mode) ?? ModeBook()
        planBook = FocusLocalStore.load(PlanBook.self, forKey: .plans) ?? PlanBook()
        placeBook = Self.storedPlaces()
        phoneBook = FocusLocalStore.load(PhoneBook.self, forKey: .phones) ?? PhoneBook()
        handyBook = FocusLocalStore.load(HandyBook.self, forKey: .handy) ?? HandyBook()
        stopErrandTask()
        withdrawErrandAlerts(errands)
        errands = FocusLocalStore.load([Errand].self, forKey: .errands) ?? []
        let saved = FocusLocalStore.load(AppSettings.self, forKey: .settings)
        settings = saved ?? .defaults
        if saved == nil, let guestChoices { carryChoices(from: guestChoices) }
        carryWelcome(from: previous)
        dismissedDemoEventTitles = Set(FocusLocalStore.load([String].self, forKey: .dismissedDemoEvents) ?? [])
        dismissedDemoTaskTitles = Set(FocusLocalStore.load([String].self, forKey: .dismissedDemoTasks) ?? [])
        novaContext = NovaContext()
        lastSyncAt = nil
        localSaveError = nil
        notificationPermissionDenied = false
        (systemEvents, allDayEvents) = ([], [])
        hiddenSystemEvents = FocusLocalStore.load([HiddenSystemEvent].self, forKey: .hiddenSystemEvents) ?? []
        refreshSystemEvents()
        restoreHomeReply()
        restoreInterruptedMessage()
        refreshGuestOffer()
        syncWidgetSnapshot()
    }

    /// iOS cerró la app antes de que llegara la respuesta: el mensaje no se
    /// pierde, queda listo para reintentar. Va con la misma identidad, así que el
    /// servidor devuelve lo que alcanzó a hacer en vez de repetirlo.
    private func restoreInterruptedMessage(now: Date = Date()) {
        guard !restoreLostOffer(now: now) else { return }
        // Falló con la app en segundo plano, o mientras el campo tenía otra cosa: nadie
        // alcanzó a ver la tarjeta. Si el texto ya volvió a su campo, basta con eso.
        if let sent = unansweredIndex, sent + 1 < novaMessages.count, now.timeIntervalSince(novaMessages[sent + 1].timestamp) < 12 * 3600 {
            let text = novaMessages[sent].content
            guard !Self.messageFields.contains(where: { unsentDraft(in: $0) == text }) else { return }
            novaErrorMessage = novaMessages[sent + 1].content
            novaLastFailedInput = text
            return
        }
        guard let sent = novaMessages.lastIndex(where: { $0.role == .user }),
              now.timeIntervalSince(novaMessages[sent].timestamp) < 12 * 3600,
              let pending = FocusLocalStore.load(PendingNovaRequest.self, forKey: .novaPendingRequest),
              pending.textDigest == Self.digest(of: novaMessages[sent].content) else { return }
        // Lo que Focus escribió después por su cuenta no la contesta; cualquier otra cosa, sí.
        guard novaMessages[(sent + 1)...].allSatisfy({ message in hilanteInitiatives.contains { $0.messageID == message.id } }) else {
            return FocusLocalStore.clear(.novaPendingRequest)
        }
        novaErrorMessage = "La app se cerró antes de que pudiera responderte. Tu mensaje no se perdió."
        novaLastFailedInput = novaMessages[sent].content
    }

    /// El mensaje que anunció una propuesta sin responder. La propuesta vive en memoria: si iOS
    /// cierra la app se pierde, y la conversación seguía diciendo que se podía aplicar.
    private struct NovaOffer: Codable {
        let messageID: UUID
        /// Todo lo que pidió, con sus ajustes: solo con el último («más tarde») no se puede rehacer.
        let request: String
    }

    /// `true` si quedó lista para prepararla otra vez.
    private func restoreLostOffer(now: Date) -> Bool {
        guard let offer = FocusLocalStore.load(NovaOffer.self, forKey: .novaOffer) else { return false }
        guard let index = novaMessages.firstIndex(where: { $0.id == offer.messageID }) else {
            FocusLocalStore.clear(.novaOffer)
            return false
        }
        // Si después siguió conversando, solo se corrige lo que decía la propuesta.
        let isLast = (novaMessages.lastIndex { $0.role == .user } ?? -1) < index && now.timeIntervalSince(novaMessages[index].timestamp) < 12 * 3600
        novaMessages[index].content = "Lo que te propuse no se alcanzó a aplicar y ya no está." + (isLast ? " ¿Lo preparo otra vez?" : "")
        novaMessages[index].failed = isLast ? true : nil
        if isLast {
            // Sigue ofreciéndose, con el pedido completo, hasta que la reintente o la descarte.
            novaErrorMessage = novaMessages[index].content
            novaLastFailedInput = offer.request
        } else { FocusLocalStore.clear(.novaOffer) }
        persistNovaMessages()
        return isLast
    }

    /// Lo último que dijo la persona, si no tuvo respuesta: falló o lo canceló. Lo que
    /// Focus escribe después por su cuenta (su saludo, una propuesta) no la contesta.
    private var unansweredIndex: Int? {
        guard let sent = novaMessages.lastIndex(where: { $0.role == .user }) else { return nil }
        return sent + 1 == novaMessages.count || novaMessages[sent + 1].failed == true ? sent : nil
    }
    private var unansweredMessage: String? { unansweredIndex.map { novaMessages[$0].content } }

    private var homeReplyContext: String {
        HomeReplyState.context(tasks: tasks, events: events + systemEvents)
    }

    private func restoreHomeReply() {
        // Legacy history is deliberately not promoted into Home on launch.
        homeReplyBeingRead = nil
        homeReplyState = FocusLocalStore.load(HomeReplyState.self, forKey: .homeReply)
        restoringHomeReply = false
        refreshHomeReply()
        scheduleHomeReplyDeadline()
    }

    private func publishHomeReply(_ reply: NovaMessage) {
        guard homeReplyState?.messageID != reply.id else { return }
        let state = HomeReplyState(message: reply, context: homeReplyContext)
        guard FocusLocalStore.saveSync(state, forKey: .homeReply) else { return }
        homeReplyState = state
        refreshHomeReply()
        scheduleHomeReplyDeadline()
    }

    /// Called by domain changes, the app lifecycle and one deadline task;
    /// no view-local flags, randomized hashes or polling determine relevance.
    func refreshHomeReply(now: Date = Date()) {
        guard !restoringHomeReply else { return }
        guard let state = homeReplyState else { homeReplyPhase = .hidden; return }
        // A deadline or a background refresh must not remove the text under
        // someone's eyes. Explicit dismissal/new turns still take effect.
        if state.hiddenReason == nil, homeReplyBeingRead == state.messageID,
           novaMessages.contains(where: { $0.id == state.messageID }) { return }
        if state.hiddenReason == nil {
            if state.phase(at: now) == .hidden { hideHomeReply(reason: .expired) }
            else if state.context != homeReplyContext { hideHomeReply(reason: .contextChanged) }
            else if !novaMessages.contains(where: { $0.id == state.messageID }) { hideHomeReply(reason: .superseded) }
        }
        let phase = homeReplyState?.phase(at: now) ?? .hidden
        if homeReplyPhase != phase { homeReplyPhase = phase }
    }

    @discardableResult
    private func hideHomeReply(reason: HomeReplyState.HiddenReason) -> Bool {
        guard !restoringHomeReply, var state = homeReplyState, state.hiddenReason == nil else { return true }
        state.hiddenReason = reason
        let saved = FocusLocalStore.saveSync(state, forKey: .homeReply)
        // A manual dismissal is acknowledged only when its persistence succeeds.
        guard saved || reason != .dismissed else { return false }
        homeReplyDeadlineTask?.cancel()
        homeReplyState = state
        homeReplyPhase = .hidden
        return saved
    }

    /// No trae nada que decidir: está unos segundos y se va. Lo que un encargo encontró se queda: llega cuando la persona ya está en otra cosa.
    func isPassing(_ reply: NovaMessage) -> Bool { reply.isBrief && !isErrand(reply.id) && cityOffer == nil && placeAwaiting == nil }

    /// El aviso ya se leyó: deja la pantalla y queda en la conversación.
    func retireNotice(_ messageID: UUID) {
        guard homeReplyState?.messageID == messageID else { return }
        hideHomeReply(reason: .expired)
    }

    @discardableResult
    func dismissHomeReply(_ messageID: UUID) -> Bool {
        guard homeReplyState?.messageID == messageID else { return false }
        return hideHomeReply(reason: .dismissed)
    }

    /// View visibility is ephemeral; persisted deadlines and terminal dismissal
    /// remain scoped to the original account and reply identity.
    func setHomeReplyReading(_ messageID: UUID, reading: Bool, on tab: MainTab = .miDia) {
        if reading {
            guard homeReplyState?.messageID == messageID, homeReplyPhase != .hidden else { return }
            homeReplyBeingRead = messageID
            homeReplyReader = tab
        } else if homeReplyBeingRead == messageID, homeReplyReader == tab {
            homeReplyBeingRead = nil
            refreshHomeReply()
            scheduleHomeReplyDeadline()
        }
    }

    private func scheduleHomeReplyDeadline() {
        homeReplyDeadlineTask?.cancel()
        guard let state = homeReplyState, state.hiddenReason == nil else { return }
        let generation = accountGeneration
        homeReplyDeadlineTask = Task { [weak self] in
            for deadline in Set([min(state.compactAt, state.expiresAt), state.expiresAt]).sorted() {
                let delay = deadline.timeIntervalSinceNow
                if delay > 0 {
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                }
                guard !Task.isCancelled, let self, self.accountGeneration == generation,
                      self.homeReplyState?.messageID == state.messageID else { return }
                self.refreshHomeReply()
            }
        }
    }

    private func requestSync() {
        guard syncCredentials != nil else { return }
        Task { [weak self] in await self?.fetchRemoteAndMerge() }
    }

    /// A single worker uploads queued changes in order before reading remote
    /// rows. New edits during a request keep their revision and are drained next.
    func fetchRemoteAndMerge() async {
        // Con la sesión cerrada no se insiste: al entrar otra vez sube todo.
        guard syncCredentials != nil, !sessionEnded else { return }
        if let current = syncTask {
            await current.value
            return
        }
        retryTask?.cancel()
        retryTask = nil
        let generation = accountGeneration
        let worker = Task { [weak self] in
            guard let self else { return }
            await self.runSync(generation: generation)
        }
        syncTask = worker
        await worker.value
        guard accountGeneration == generation else { return }
        syncTask = nil
    }

    private func runSync(generation: UUID) async {
        guard let credentials = syncCredentials else { return }
        syncState = .syncing
        // Lo que el servidor no acepta queda guardado para otra vuelta y no frena al resto.
        var refused: [FocusSyncOutbox.Mutation] = []
        do {
            repeat {
                while let mutation = outbox.mutations.first(where: { !refused.contains($0) }) {
                    try Task.checkCancellation()
                    guard accountGeneration == generation else { return }
                    // Capture current data with its queued revision before await.
                    do {
                        switch (mutation.entity, mutation.operation) {
                        case (.event, .upsert):
                            if let event = events.first(where: { $0.id == mutation.id }) {
                                try await syncTransport.upsertEvent(RemoteFocusEvent(local: event, userId: credentials.userId), credentials.accessToken)
                            }
                        case (.task, .upsert):
                            if let task = tasks.first(where: { $0.id == mutation.id }) {
                                try await syncTransport.upsertTask(RemoteFocusTask(local: task, userId: credentials.userId), credentials.accessToken)
                            }
                        case (.event, .delete):
                            try await syncTransport.deleteEvent(mutation.id, credentials.accessToken)
                        case (.task, .delete):
                            try await syncTransport.deleteTask(mutation.id, credentials.accessToken)
                        }
                    } catch let error as SupabaseSyncError where error.refusesThisChange {
                        guard accountGeneration == generation else { return }
                        refused.append(mutation)
                        continue
                    }
                    try Task.checkCancellation()
                    guard accountGeneration == generation else { return }
                    outbox.acknowledge(mutation)
                    refreshPendingDeletes()
                    persistSyncSnapshot()
                }
                async let remoteEvents = syncTransport.fetchEvents(credentials.accessToken, credentials.userId.uuidString)
                async let remoteTasks = syncTransport.fetchTasks(credentials.accessToken, credentials.userId.uuidString)
                let (incomingEvents, incomingTasks) = try await (remoteEvents, remoteTasks)
                try Task.checkCancellation()
                guard accountGeneration == generation else { return }
                mergeRemoteEvents(incomingEvents.filter { $0.userId == credentials.userId })
                mergeRemoteTasks(incomingTasks.filter { $0.userId == credentials.userId })
                // A mutation made while fetching is protected by the outbox and
                // will be uploaded before a subsequent remote reconciliation.
            } while outbox.mutations.contains { !refused.contains($0) }
            guard accountGeneration == generation else { return }
            lastSyncAt = Date()
            UserDefaults.standard.set(true, forKey: hasSyncedKey)
            refreshGuestOffer()
            retryAttempt = 0
            syncState = .idle
            // Un evento del iPhone cambiado en otro dispositivo ya llegó como de Focus.
            if !systemEvents.isEmpty { refreshSystemEvents() }
        } catch is CancellationError {
            // Ownership changed or the user cleared local data.
        } catch {
            guard accountGeneration == generation else { return }
            syncState = .error(Self.syncErrorMessage(for: error))
            scheduleRetry(generation: generation)
        }
    }

    /// Copy honesta según la causa: sin internet en el iPhone no es lo mismo
    /// que una conexión que falla o una respuesta que no sirve, y no se culpa a
    /// un servidor que puede estar bien.
    static func syncErrorMessage(for error: Error) -> String {
        switch error as? SupabaseSyncError {
        case .offline?:
            return "Sin internet. Tus cambios están guardados en este iPhone y se subirán solos al volver la conexión."
        case .rlsRejected?, .notAuthenticated?:
            return "Tu sesión necesita renovarse. Tus cambios están guardados en este iPhone."
        case .network?:
            return "La conexión está fallando. Tus cambios están guardados en este iPhone y se subirán solos."
        default:
            return "Focus no pudo ponerse al día. Tus cambios están guardados en este iPhone y se subirán solos."
        }
    }

    private var hasSyncedKey: String { FocusLocalStore.scopedStorageKey(for: "hasSynced") }
    /// Este iPhone ya tiene algo de la cuenta, o alguna vez la leyó completa: lo que
    /// está guardado aquí es su día, aunque ahora no haya conexión.
    var hasAccountDay: Bool {
        lastSyncAt != nil || !events.isEmpty || !tasks.isEmpty || UserDefaults.standard.bool(forKey: hasSyncedKey)
    }

    #if DEBUG
    /// Solo para pruebas de pantalla: como queda después de fallar varias veces.
    func previewSyncError(_ message: String) {
        retryAttempt = 3
        if syncState != .error(message) { syncState = .error(message) }
    }
    #endif

    private func scheduleRetry(generation: UUID) {
        retryAttempt = min(retryAttempt + 1, 6)
        let seconds = min(60, 1 << retryAttempt)
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000) }
            catch { return }
            guard let self, self.accountGeneration == generation else { return }
            self.retryTask = nil
            await self.fetchRemoteAndMerge()
        }
    }

    private func mergeRemoteEvents(_ remote: [RemoteFocusEvent]) {
        // Después, uno que no se conocía viene de otro aparato: nadie lo ha hecho todavía.
        let firstSync = !UserDefaults.standard.bool(forKey: hasSyncedKey)
        var byId = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { _, newest in newest })
        for row in remote {
            guard !outbox.contains(.event, id: row.id) else { continue }
            if row.deletedAt != nil {
                byId.removeValue(forKey: row.id)
            } else if var event = row.toLocal() {
                // These fields are not represented in the current server schema.
                // Keep them locally until a versioned server migration supports them.
                if let prior = byId[row.id] {
                    event.status = prior.status
                    event.featured = prior.featured
                    event.alarm = prior.alarm
                    event.seriesID = prior.seriesID
                    event.linkedTaskIds = prior.linkedTaskIds
                } else if firstSync, event.isReminder == true, event.startTime < Calendar.current.startOfDay(for: Date()) {
                    // Recién instalada, la app no sabe cuáles se completaron: los de días anteriores volvían todos en rojo.
                    event.status = .done
                }
                byId[row.id] = event
            }
        }
        events = byId.values.sorted { $0.startTime < $1.startTime }
        persistEvents()
        resyncAllLocalNotifications()
        if Self.hilanteInitiativeRunsAutomatically { repairGenericEventSectionsOnce() }
    }

    private func mergeRemoteTasks(_ remote: [RemoteFocusTask]) {
        var byId = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { _, newest in newest })
        for row in remote {
            guard !outbox.contains(.task, id: row.id) else { continue }
            if row.deletedAt != nil {
                byId.removeValue(forKey: row.id)
            } else {
                var task = row.toLocal()
                task.parentTaskId = byId[row.id]?.parentTaskId
                byId[row.id] = task
            }
        }
        tasks = byId.values.sorted { $0.id.uuidString < $1.id.uuidString }
        persistTasks()
        if notificationsFollowTasks { resyncAllLocalNotifications() }
    }

    private func enqueueSync(_ entity: FocusSyncOutbox.Entity, id: UUID, operation: FocusSyncOutbox.Operation) {
        // Account-owned edits remain queued even while a token is being refreshed.
        // Guest edits live in their own partition and never enter a user's cloud.
        #if DEBUG
        onLocalWrite?(id)
        #endif
        if activeAccountID != nil { outbox.enqueue(entity, id: id, operation: operation) }
        refreshPendingDeletes()
    }

    private func refreshPendingDeletes() {
        pendingSyncCount = outbox.mutations.count
        pendingDeleteEventIds = Set(outbox.mutations.filter { $0.entity == .event && $0.operation == .delete }.map(\.id))
        pendingDeleteTaskIds = Set(outbox.mutations.filter { $0.entity == .task && $0.operation == .delete }.map(\.id))
    }

    @discardableResult
    private func persistSyncSnapshot() -> Bool {
        let saved = FocusLocalStore.saveSync(FocusSyncSnapshot(events: events, tasks: tasks, outbox: outbox, recoveryEventIDs: recoveryEventIDs, recoveryTaskIDs: recoveryTaskIDs, novaAppliedActionIDs: novaAppliedActionIDs, repeats: repeatRules), forKey: .syncSnapshot)
        localSaveError = saved ? nil : "No pudimos guardar el cambio. Revisa el espacio disponible en tu iPhone e inténtalo de nuevo."
        if let localSaveError { syncState = .error(localSaveError) }
        return saved
    }

    // MARK: - Historial conversacional (compartido chat ↔ Mi Día)

    /// Registra un turno de la conversación INLINE de Mi Día en el mismo
    /// historial (`novaMessages`) que usa el chat dedicado. Antes el composer
    /// de Mi Día solo LEÍA `novaMessages` (vía `recentNovaHistory()`) pero
    /// nunca escribía → el backend recibía `history: []` para los turnos de
    /// Mi Día y no podía resolver referencias entre turnos ("muévela",
    /// "ponle…", "esa llamada"). Bug de memoria reportado 2026-06-13.
    /// Al unificar el historial, la memoria multi-turno funciona igual en
    /// el chat y en Mi Día, y el contexto es continuo entre ambas superficies.
    func recordInlineNovaTurn(userText: String, assistantReply: String) {
        let u = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty else { return }
        novaMessages.append(NovaMessage(role: .user, content: u))
        let a = assistantReply.trimmingCharacters(in: .whitespacesAndNewlines)
        if !a.isEmpty {
            novaMessages.append(NovaMessage(role: .nova, content: a))
        }
        persistNovaMessages()
    }

    // MARK: - Persistencia (privado)

    @discardableResult
    private func persistEvents() -> Bool {
        let saved = persistSyncSnapshot()
        syncWidgetSnapshot()
        return saved
    }

    // MARK: - Widgets (App Group)

    /// Las pruebas no escriben en los widgets del simulador ni leen su cola.
    static let sharesWithWidgets: Bool = {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil { return false }
        return !CommandLine.arguments.contains("--ui-testing")
    }()

    /// A quién pertenece lo que ven los widgets: la cuenta activa (o el modo
    /// sin cuenta) de este iPhone.
    var widgetOwner: String { FocusLocalStore.scopedStorageKey(for: "widget") }

    /// Deja a la vista de los widgets la agenda de los próximos días y los
    /// pendientes sin hacer (propios y del calendario del iPhone), y les pide
    /// refrescarse solo si algo cambió. Se llama cada vez que se guarda un
    /// cambio y al volver a la app; es barato (pocos KB).
    func syncWidgetSnapshot() {
        followAgenda()
        guard Self.sharesWithWidgets else { return }
        let snapshot = WidgetFeed.snapshot(events: events, systemEvents: systemEvents, tasks: tasks, placed: Set(placedToday().keys),
                                           owner: widgetOwner, name: personName, now: Date())
        if WidgetBridge.save(snapshot, to: WidgetBridge.defaults) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: - Hora de salir y pantalla de bloqueo

    private static let showsLiveActivities = sharesWithWidgets || CommandLine.arguments.contains("--live-preview")

    /// Las dos siguen a la agenda: cada cambio las pone al día.
    private func followAgenda() {
        if Self.showsLiveActivities {
            let session = focusSession.flatMap { $0.endedAt == nil ? $0 : nil }
            DayActivityService.shared.synchronize(
                settings.liveActivityOn && CardCheck.allows() ? WidgetFeed.activity(agendaWithSystemEvents).filter { $0.id != session?.eventID } : [], owner: widgetOwner,
                quietUntil: session.map { $0.isPaused ? .distantFuture : $0.end(at: Date()) })
            retryCards()
        }
        refreshTrips()
    }

    /// El iPhone dejó en blanco una tarjeta y los avisos volvieron a ser los de siempre: se mira si ya las dibuja.
    private func retryCards() {
        guard settings.liveActivityOn, !CardCheck.allows() else { return }
        Task { [weak self] in
            guard await CardCheck.passes() else { return }
            self?.followAgenda()
            self?.resyncAllLocalNotifications()
        }
    }

    /// El viaje a una actividad, si todavía vale para esa hora y ese lugar.
    func trip(to event: FocusEvent) -> Trip? {
        guard settings.leaveAlertsOn else { return nil }
        return trips.first { $0.fits(event) }
    }

    /// Lo primero que viene con un lugar conocido: ahí se ofrece avisar cuándo salir.
    func offersLeaveAlert(for event: FocusEvent, now: Date = Date()) -> Bool {
        settings.leaveAlertsEnabled == nil && !HomeCity.shared.isDenied && LeaveTime.upcoming(agendaWithSystemEvents, now: now).first?.id == event.id
    }

    func declineLeaveAlerts() { updateSettings { $0.leaveAlertsEnabled = false } }

    /// Pide la ubicación y calcula. `false`: no la permitió, así que queda como estaba.
    func enableLeaveAlerts() async -> Bool {
        let generation = accountGeneration
        guard await HomeCity.shared.allow(), accountGeneration == generation, updateSettings({ $0.leaveAlertsEnabled = true }) else { return false }
        await tripsTask?.value
        return true
    }

    /// Pregunta otra vez cuánto se demora en llegar. Espera un momento: guardar un plan son varios cambios seguidos.
    func refreshTrips() {
        tripsTask?.cancel()
        let now = NovaResponder.referenceNow, agenda = agendaWithSystemEvents
        let next = settings.leaveAlertsOn ? LeaveTime.upcoming(agenda, now: now) : []
        guard !next.isEmpty else {
            if !trips.isEmpty { save(trips: []) }
            return
        }
        let generation = accountGeneration, mode = settings.travelMode ?? .driving, known = trips
        let points = Dictionary(agenda.compactMap(\.placeLabel).compactMap { place in destination(named: place).flatMap { $0.point == nil ? nil : (place, $0) } }) { first, _ in first }
        tripsTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            let found = await TravelTimes.shared.trips(for: next, among: agenda, mode: mode, known: known, points: points, now: now)
            guard let self, !Task.isCancelled, self.accountGeneration == generation, self.trips != found else { return }
            self.save(trips: found)
        }
    }

    /// Eligió otro punto para ese lugar: lo que se demoraba era hasta el anterior.
    func forgetTrips(to place: String) {
        guard trips.contains(where: { PlaceName.key($0.place) == PlaceName.key(place) }) else { return }
        save(trips: trips.filter { PlaceName.key($0.place) != PlaceName.key(place) })
        refreshTrips()
    }

    private func save(trips next: [Trip]) {
        trips = next
        FocusLocalStore.save(next, forKey: .trips)
        resyncAllLocalNotifications()
    }

    /// Aplica lo que se marcó fuera de la app mientras Focus estaba cerrado:
    /// pendientes tocados en un widget o con «Hecho» en su aviso, y
    /// recordatorios con «Listo» en el suyo. Quedan con la hora en que se
    /// marcaron y en la cola de sincronización como cualquier otro cambio.
    /// Devuelve cuántos.
    @discardableResult
    func applyWidgetCompletions(now: Date = Date(), queue store: UserDefaults? = nil) -> Int {
        // `store` solo lo pasan las pruebas, que usan una cola propia.
        guard store != nil || Self.sharesWithWidgets || schedulesNotifications else { return 0 }
        let defaults = store ?? WidgetBridge.defaults
        let queue = WidgetBridge.loadCompletions(from: defaults).map { mark in
            // El aviso de algo que se repite la nombra por su día.
            guard mark.isEvent, let event = events.named(mark.taskID), event.id != mark.taskID else { return mark }
            var mark = mark
            mark.taskID = event.id
            return mark
        }
        guard !queue.isEmpty else { return 0 }
        // Se puede dar por hecho lo que lleva su botón en el aviso. Lo que llegó con un enlace no está entre las actividades de Focus.
        let doable = (events + systemEvents.filter(\.isDelivery)).filter { $0.status != .done && $0.status != .cancelled && AlertCard.canBeDone($0) }
        let plan = WidgetBridge.resolve(queue, owner: widgetOwner,
                                        pendingTaskIDs: Set(tasks.filter { !$0.done }.map(\.id)),
                                        activeEventIDs: Set(doable.map(\.id)), now: now)
        // Tal como estaban, por si el toque en el aviso o en el widget fue sin querer.
        var before: (events: [FocusEvent], tasks: [FocusTask]) = ([], [])
        if !plan.apply.isEmpty {
            // Si no se pudo guardar, la cola queda intacta para el próximo intento.
            let marks = plan.apply.filter(\.isEvent).flatMap { mark in events.first { $0.id == mark.taskID }.map { rung(by: $0) } ?? [mark.taskID] }
            let checks = plan.apply.filter { !$0.isEvent }
            guard let done = setDone(true, events: marks, tasks: checks.map(\.taskID), at: Dictionary(checks.map { ($0.taskID, $0.at) }) { first, _ in first }) else { return 0 }
            before = done
            for delivery in doable where delivery.isDelivery && plan.apply.contains(where: { $0.isEvent && $0.taskID == delivery.id }) {
                guard let was = mark(delivery, done: true) else { return 0 }
                before.events += was.events
            }
        }
        if let last = plan.apply.max(by: { $0.at < $1.at }), now.timeIntervalSince(last.at) < 600 {
            let title = before.events.first { $0.id == last.taskID }?.title ?? before.tasks.first { $0.id == last.taskID }?.title
            keepUndo(plan.apply.count == 1 ? "Completaste «\(title ?? "")»" : "Completaste \(plan.apply.count) cosas", events: before.events, tasks: before.tasks, seconds: 30)
        }
        WidgetBridge.saveCompletions(plan.keep, to: defaults)
        // Con la cola al día el widget deja de ocultar por su cuenta lo marcado.
        if store == nil { WidgetCenter.shared.reloadAllTimelines() }
        return plan.apply.count
    }

    /// Da por hecho algo de la agenda y, si es un recordatorio que se repite, los anteriores que quedaron sin marcar: Hoy
    /// muestra uno solo, y al completarlo no puede aparecer el del día previo.
    @discardableResult
    func completeEvent(_ event: FocusEvent, calendar: Calendar = .current) -> Bool {
        let isOwn = events.contains { $0.id == event.id }
        // Algo que entregar llegó de otro calendario, pero hacerlo es de la persona.
        guard isOwn || event.isDelivery, let before = mark(event, done: true, calendar: calendar) else { return false }
        keepUndo("Completaste «\(event.title)»", events: before.events, tasks: before.tasks)
        HapticManager.shared.tick()
        return true
    }

    /// Lo había dado por hecho y no era: vuelve a la agenda, y a avisar si todavía viene.
    @discardableResult
    func reopenEvent(_ event: FocusEvent) -> Bool {
        guard mark(event, done: false) != nil else { return false }
        pendingChange = nil
        HapticManager.shared.tick()
        return true
    }

    /// Devuelve lo que cambió, tal como estaba. `nil`: no se pudo guardar.
    private func mark(_ event: FocusEvent, done: Bool, calendar: Calendar = .current) -> (events: [FocusEvent], tasks: [FocusTask])? {
        guard events.contains(where: { $0.id == event.id }) else {
            // Uno del calendario del iPhone pasa a ser de Focus: allá sigue como estaba.
            var own = event
            own.status = done ? .done : .scheduled
            guard updateEvent(own), var kept = events.first(where: { $0.id == event.id }) else { return nil }
            // Al deshacer vuelve lo de allá, que se sigue poniendo al día, y no su copia.
            if event.effectiveSource == .ics { return ([event], []) }
            kept.status = done ? .scheduled : .done
            return ([kept], [])
        }
        return setDone(done, events: done ? rung(by: event, calendar: calendar) : [event.id])
    }

    private func rung(by event: FocusEvent, calendar: Calendar = .current) -> [UUID] {
        events.filter {
            $0.id == event.id || $0.isReminder == true && $0.status == .scheduled && $0.startTime < event.startTime
                && HomePriorityPlanner.sameSeries($0, event, calendar: calendar)
        }.map(\.id)
    }

    /// Da algo por hecho, o lo vuelve a dejar pendiente, junto con su otra mitad: la tarea y la actividad donde se hace. Al
    /// terminar una, la otra seguía avisando de algo ya hecho. Va en silencio (sin vibración): lo que se marcó fuera de la app ya
    /// tuvo su respuesta allá. Devuelve lo que cambió, tal como estaba; `nil` si no se pudo guardar.
    private func setDone(_ done: Bool, events eventIDs: [UUID] = [], tasks taskIDs: [UUID] = [], at moments: [UUID: Date] = [:]) -> (events: [FocusEvent], tasks: [FocusTask])? {
        let pairs = tasks.compactMap { task in
            task.linkedEventId.flatMap { id in events.first { $0.id == id && $0.linkedTaskIds.contains(task.id) } }.map { (event: $0.id, task: task.id) }
        }
        let theirEvents = Set(eventIDs).union(pairs.filter { taskIDs.contains($0.task) }.map(\.event))
        let theirTasks = Set(taskIDs).union(pairs.filter { eventIDs.contains($0.event) }.map(\.task))
        let marks = events.filter { theirEvents.contains($0.id) && $0.status != .cancelled && ($0.status == .done) != done }
        let checks = tasks.filter { theirTasks.contains($0.id) && $0.done != done }
        guard !marks.isEmpty || !checks.isEmpty else { return ([], []) }
        guard commitLocalMutation({
            for event in marks {
                guard let index = events.firstIndex(where: { $0.id == event.id }) else { continue }
                events[index].status = done ? .done : .scheduled
                enqueueSync(.event, id: event.id, operation: .upsert)
            }
            for task in checks {
                guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { continue }
                tasks[index].done = done
                tasks[index].doneAt = done ? moments[task.id] ?? Date() : nil
                enqueueSync(.task, id: task.id, operation: .upsert)
            }
        }) else { return nil }
        requestSync()
        if done { checks.forEach { _ in FocusTelemetry.record(.taskCompleted) } }
        // Lo hecho deja de avisar, y lo que se reabre vuelve a hacerlo (las tareas ya lo hacen al guardarse el cambio).
        if !marks.isEmpty { resyncAllLocalNotifications() }
        return (marks, checks)
    }

    @discardableResult
    private func persistTasks() -> Bool {
        let saved = persistSyncSnapshot()
        syncWidgetSnapshot()
        return saved
    }
    private func persistSuggestions()  { FocusLocalStore.save(suggestions, forKey: .suggestions) }
    private func persistNovaMessages() { FocusLocalStore.save(novaMessages, forKey: .novaMessages) }
    @discardableResult
    private func persistSettings() -> Bool { FocusLocalStore.saveSync(settings, forKey: .settings) }

    // MARK: - Estado: usuario ya creó algo?

    var hasUserData: Bool {
        !events.isEmpty || !tasks.isEmpty
    }

    var hasUserEvents: Bool {
        !events.isEmpty
    }

    var hasUserTasks: Bool {
        !tasks.isEmpty
    }

    /// True solo cuando el usuario NO está logueado — sin `syncCredentials`,
    /// la app está en modo demo. Los ejemplos del Calendario/Mi Día/Tareas
    /// SOLO deben aparecer en este modo. Un usuario logueado con 0 ítems
    /// debe ver estado vacío real, NO eventos demo falsos.
    var isInDemoMode: Bool {
        syncCredentials == nil
    }

    // MARK: - Eventos

    func eventsFor(date target: Date) -> [FocusEvent] {
        let cal = Calendar.current
        // Merge de lectura: eventos de Focus + calendario del iPhone
        // (read-only). El array `systemEvents` está vacío si el toggle
        // está off, así que el caso común no paga nada.
        // Si una actividad de Focus también está en el calendario del iPhone
        // (mismo título, inicio y fin), se muestra solo la de Focus, que es
        // la que se puede editar.
        // Pasada la medianoche, lo que empezó anoche y sigue también es de hoy.
        let now = NovaResponder.referenceNow, isToday = cal.isDate(target, inSameDayAs: now)
        func belongs(_ event: FocusEvent) -> Bool { cal.isDate(event.startTime, inSameDayAs: target) || isToday && event.isStillOn(at: now, calendar: cal) }
        let focusEvents = events.filter(belongs)
        let focusKeys = Set(focusEvents.map(\.calendarDuplicateKey))
        let iPhoneEvents = systemEvents.filter { belongs($0) && !focusKeys.contains($0.calendarDuplicateKey) }
        return (focusEvents + iPhoneEvents)
            .sorted { $0.startTime < $1.startTime }
    }

    func todayEvents() -> [FocusEvent] {
        eventsFor(date: Date())
    }

    /// Recordatorios puntuales de hoy cuya hora ya pasó y NO fueron
    /// "completados" (eliminar = completar — V1 sin estado done para
    /// eventos). Los usamos para mostrar una sección "Vencidos" en
    /// Mi Día separada del timeline regular.
    func overdueRemindersToday() -> [FocusEvent] {
        let now = Date()
        return todayEvents().filter { event in
            event.isReminder == true && event.startTime < now
        }
    }

    /// Eventos de hoy que NO son recordatorios vencidos — el timeline
    /// "normal" de Mi Día y Calendario.
    func upcomingAndCurrentEventsToday() -> [FocusEvent] {
        let now = Date()
        return todayEvents().filter { event in
            // Recordatorio vencido → fuera del timeline normal.
            if event.isReminder == true, event.startTime < now {
                return false
            }
            return true
        }
    }

    var nextBlock: FocusEvent? {
        let now = Date()
        return upcomingAndCurrentEventsToday().first { event in
            // Para recordatorios usamos solo startTime (no endTime interno
            // de 5min que mentía y los hacía aparecer como "próximo bloque"
            // hasta 5 min después de su hora real).
            if event.isReminder == true {
                return event.startTime >= now
            }
            return (event.endTime ?? event.startTime) >= now
        }
    }

    /// Mutations become visible as successful only after their data and outbox
    /// are atomically on disk. A failed write restores the previous UI state.
    private func commitLocalMutation(_ mutation: () -> Void) -> Bool {
        let previous = FocusSyncSnapshot(events: events, tasks: tasks, outbox: outbox, recoveryEventIDs: recoveryEventIDs, recoveryTaskIDs: recoveryTaskIDs, novaAppliedActionIDs: novaAppliedActionIDs, repeats: repeatRules)
        mutation()
        if let currentNovaActionID { novaAppliedActionIDs.insert(currentNovaActionID) }
        guard persistSyncSnapshot() else {
            events = previous.events
            tasks = previous.tasks
            outbox = previous.outbox
            recoveryEventIDs = previous.recoveryEventIDs ?? [:]
            recoveryTaskIDs = previous.recoveryTaskIDs ?? [:]
            novaAppliedActionIDs = previous.novaAppliedActionIDs ?? []
            repeatRules = previous.repeats
            refreshPendingDeletes()
            HapticManager.shared.warning()
            return false
        }
        syncWidgetSnapshot()
        if previous.tasks != tasks, notificationsFollowTasks { resyncAllLocalNotifications() }
        return true
    }

    @discardableResult
    func addEvent(_ event: FocusEvent) -> Bool {
        guard !events.contains(where: { $0.id == event.id }) else { return false }
        guard commitLocalMutation({
            events.append(event)
            events.sort { $0.startTime < $1.startTime }
            enqueueSync(.event, id: event.id, operation: .upsert)
        }) else { return false }
        FocusTelemetry.recordFirstItem()
        if event.isReminder == true || !(event.reminderOffsets?.isEmpty ?? true) {
            FocusTelemetry.record(.reminderCreated)
        }
        requestSync()
        resyncAllLocalNotifications()
        HapticManager.shared.success()
        if settings.novaMemoryEnabled { NovaMemoryStore.shared.passivelyLearnFromEvent(title: event.title) }
        return true
    }

    @discardableResult
    func deleteEvent(_ id: UUID) -> Bool {
        guard events.contains(where: { $0.id == id && $0.effectiveSource == .local }) else {
            // Uno del calendario del iPhone solo deja de verse en Focus.
            return (systemEvents + allDayEvents).first { $0.id == id }.map(hideSystemEvent) ?? false
        }
        let removed = events.first { $0.id == id }
        guard commitLocalMutation({
            events.removeAll { $0.id == id }
            enqueueSync(.event, id: id, operation: .delete)
        }) else { return false }
        // Borró el final de algo de todos los días: terminó porque quiso, y no se le ofrece seguir.
        if let removed, removed.startTime > Date(),
           let rest = DailySeries.all(in: events).first(where: { DailySeries.key($0.last) == DailySeries.key(removed) }), rest.last.startTime < removed.startTime {
            let ended = (FocusLocalStore.load([UUID].self, forKey: .endedSeries) ?? []).filter { id in events.contains { $0.id == id } }
            FocusLocalStore.save(ended + [rest.last.id], forKey: .endedSeries)
        }
        cleanupStaleSuggestions()
        requestSync()
        resyncAllLocalNotifications()
        return true
    }

    struct EventDeletionReceipt: Identifiable {
        let id = UUID()
        let event: FocusEvent
        let generation: UUID
        let expiresAt: Date
    }

    /// Elimina un evento de Focus, venga de donde venga. Uno propio se borra
    /// (y se sincroniza); uno del calendario del iPhone solo deja de verse
    /// en Focus y sigue intacto en el Calendario.
    @discardableResult
    func deleteEventWithUndo(_ id: UUID) -> EventDeletionReceipt? {
        guard let removed = events.first(where: { $0.id == id && $0.effectiveSource == .local })
            ?? (systemEvents + allDayEvents).first(where: { $0.id == id }), deleteEvent(id) else { return nil }

        // Hoy y Agenda comparten una única acción. Cambiar de pestaña no
        // reinicia el plazo ni permite recuperar un borrado anterior.
        let receipt = EventDeletionReceipt(event: removed, generation: accountGeneration,
                                           expiresAt: Date().addingTimeInterval(PassingNotice.time(10)))
        pendingTaskDeletion = nil
        pendingChange = nil
        pendingEventDeletion = receipt
        let receiptID = receipt.id
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(PassingNotice.time(10)))
            guard let self, self.pendingEventDeletion?.id == receiptID else { return }
            self.pendingEventDeletion = nil
        }
        return receipt
    }

    @discardableResult
    func undoEventDeletion(_ receipt: EventDeletionReceipt) -> Bool {
        guard receipt.generation == accountGeneration, pendingEventDeletion?.id == receipt.id else { return false }
        guard Date() <= receipt.expiresAt else {
            pendingEventDeletion = nil
            return false
        }
        switch receipt.event.effectiveSource {
        case .apple, .google, .ics:
            // Un evento externo nunca debe convertirse en un evento de Focus.
            guard restoreSystemEvent(receipt.event) else { return false }
        case .local:
            // El mismo ID y una revisión nueva reemplazan el borrado en cola.
            guard addEvent(receipt.event) else { return false }
        }
        pendingEventDeletion = nil
        return true
    }

    /// El pendiente que una actividad o un aviso recién puesto viene a resolver: el mismo
    /// título y sin otro rato reservado más adelante.
    private func pendingTask(for event: FocusEvent) -> FocusTask? {
        let title = NovaResponder.normalizeForFuzzy(event.title), now = Date()
        return tasks.first { task in
            // Un aviso del miércoles sobre lo que vence el viernes solo lo adelanta: completarlo no puede cerrar la tarea.
            let comesLater = event.isReminder == true && (task.dueAt() ?? task.dueDate ?? .distantPast) > event.startTime
            // «La excursión es de 9 a 18», y estaba «Excursión, todo el día»: es la misma, ahora con su hora.
            let whole = task.nameOfWholeDay.flatMap { name in task.dueDate.map { Calendar.current.isDate($0, inSameDayAs: event.startTime) } == true ? name : nil }
            return !task.done && !comesLater && task.parentTaskId == nil && NovaResponder.normalizeForFuzzy(whole ?? task.title) == title
                && !events.contains { $0.id == task.linkedEventId && $0.startTime > now && $0.status != .cancelled }
        }
    }

    /// Une el pendiente con su bloque: Hoy no lo muestra dos veces y, si no tenía
    /// fecha, en Pendientes queda para ese día.
    private func give(_ task: FocusTask, itsPlaceIn event: FocusEvent) {
        var task = task
        task.linkedEventId = event.id
        if event.isReminder != true, let name = task.nameOfWholeDay { task.title = name }
        if task.dueDate == nil { task.dueDate = Calendar.current.startOfDay(for: event.startTime) }
        _ = updateTask(task)
    }

    @discardableResult
    func updateEvent(_ event: FocusEvent) -> Bool {
        guard let index = events.firstIndex(where: { $0.id == event.id }) else { return keepInFocus(event) }
        var event = event
        // Ponerle otra hora a algo ya completado es querer hacerlo otra vez: quedaba guardado y nunca avisaba.
        if events[index].status == .done, event.status == .done, event.startTime != events[index].startTime, event.startTime > Date() {
            event.status = .scheduled
        }
        let calendar = Calendar.current, before = calendar.startOfDay(for: events[index].startTime), after = calendar.startOfDay(for: event.startTime)
        let comesBack = events[index].status == .done && event.status == .scheduled
        guard commitLocalMutation({
            events[index] = event
            // Lo que se había hecho en ese bloque también vuelve a estar pendiente.
            if comesBack {
                for id in event.linkedTaskIds {
                    guard let task = tasks.firstIndex(where: { $0.id == id && $0.linkedEventId == event.id && $0.done }) else { continue }
                    tasks[task].done = false
                    tasks[task].doneAt = nil
                    enqueueSync(.task, id: id, operation: .upsert)
                }
            }
            // El pendiente que se hace en ese bloque se mueve de día con él.
            if before != after {
                for id in event.linkedTaskIds {
                    guard let task = tasks.firstIndex(where: { $0.id == id && $0.linkedEventId == event.id && !$0.done }),
                          let due = tasks[task].dueDate, calendar.isDate(due, inSameDayAs: before) else { continue }
                    tasks[task].dueDate = after
                    enqueueSync(.task, id: id, operation: .upsert)
                }
            }
            events.sort { $0.startTime < $1.startTime }
            enqueueSync(.event, id: event.id, operation: .upsert)
        }) else { return false }
        requestSync()
        resyncAllLocalNotifications()
        HapticManager.shared.tick()
        return true
    }

    /// Cambiar aquí un evento del calendario del iPhone lo vuelve de Focus: se
    /// guarda con el cambio y el original deja de verse. El Calendario no se toca.
    private func keepInFocus(_ event: FocusEvent) -> Bool {
        guard let original = systemEvents.first(where: { $0.id == event.id }) else { return false }
        guard event != original else { return true }
        var own = event
        (own.source, own.awaitsReply) = (.local, nil)
        guard hideSystemEvent(original) else { return false }
        guard addEvent(own) else {
            let reason = localSaveError
            _ = restoreSystemEvent(original)
            localSaveError = reason
            return false
        }
        return true
    }

    /// Lo guarda en este iPhone y rearma los avisos. `false`: no cupo.
    @discardableResult
    func savePlaces(_ book: PlaceBook) -> Bool {
        var book = book
        book.prune(tasks: tasks, now: Date())
        guard book != placeBook else { return true }
        guard FocusLocalStore.saveSync(book, forKey: .places) else {
            HapticManager.shared.warning()
            return false
        }
        placeBook = book
        resyncAllLocalNotifications()
        return true
    }

    /// Los números que eligió, solo en este iPhone. `false`: no cupo.
    @discardableResult
    func savePhones(_ book: PhoneBook) -> Bool {
        guard book != phoneBook else { return true }
        guard FocusLocalStore.saveSync(book, forKey: .phones) else {
            HapticManager.shared.warning()
            return false
        }
        phoneBook = book
        return true
    }

    /// `false`: no cupo.
    func saveHandy(_ book: HandyBook) -> Bool {
        guard FocusLocalStore.saveSync(book, forKey: .handy) else {
            HapticManager.shared.warning()
            return false
        }
        // El «Deshacer» de antes volvería a como estaba antes de los dos cambios.
        if pendingChange?.handy != nil { pendingChange = nil }
        let changesAlerts = book.kits != handyBook.kits || book.mentions != handyBook.mentions
        handyBook = book
        // Qué llevar y qué decirle a quien va a ver se leen en los avisos que ya están puestos.
        if changesAlerts { resyncAllLocalNotifications() }
        return true
    }

    /// El permiso de ubicación pudo cambiar mientras Focus estaba cerrado.
    func rearmPlaces() {
        guard !placeBook.alerts.isEmpty else { return }
        objectWillChange.send()
        resyncAllLocalNotifications()
    }

    /// El iPhone tomó unos y otros ya no los tiene: avisaron. No se vuelven a poner.
    private func notePlaces(before: Set<String>?, after: Set<String>, owner: String) {
        guard owner == widgetOwner else { return }
        var book = placeBook
        guard book.note(before: before, after: after, now: Date()) else { return }
        placeBook = book
        FocusLocalStore.save(book, forKey: .places)
    }

    /// One global window protects the nearest 64 alerts across all events and
    /// offsets. Reconciliation replaces stale requests and refills freed slots.
    private func resyncAllLocalNotifications() {
        guard schedulesNotifications else {
            notificationPermissionDenied = false
            notificationsDenied = false
            #if DEBUG
            notificationsDenied = testNotificationsDenied
            #endif
            return
        }
        LocalNotificationService.shared.nameRoute(routeWords)
        let generation = accountGeneration
        let revision = UUID()
        notificationRevision = revision
        // Pedir algo y bloquear el iPhone enseguida no deja el aviso a medio poner.
        let extraTime = BackgroundTime("Avisos de Focus")
        // Lo que se acaba de anotar queda puesto ya: cuando se lee «Te aviso a esa hora», el iPhone ya lo tiene.
        LocalNotificationService.shared.putNow(.init(
            events: companioned(settings.remindersEnabled ? events : events.filter { $0.alarm == true }), standardAlerts: settings.eventAlerts.offsets,
            tasks: settings.remindersEnabled ? tasks : [], style: settings.novaPersonality, name: personName
        ))
        Task { [weak self] in
            defer { extraTime.end() }
            guard let self, self.accountGeneration == generation, self.notificationRevision == revision else { return }
            let own = self.companioned(self.alertingEvents), events = own + self.companionsElsewhere
            let standard = self.settings.eventAlerts.offsets
            let wantsAdvice = self.settings.proactiveAdviceOn
            let wantsSummary = self.settings.morningSummaryOn
            let wantsNotes = self.settings.dayNotesEnabled == true
            let notes = wantsNotes ? self.dayNotes.notes.filter { $0.status == .scheduled && $0.at > Date() && $0.stillApplies(to: self.events) } : []
            // El permiso se pide cuando hay algo que avisar: una actividad con hora o un
            // mensaje de Focus. Los pendientes y consejos esperan a que ya exista. Con
            // los avisos apagados, una alarma que el iPhone ya puede poner no lo necesita. Mientras
            // eso no se sabe, sí: si la pregunta de las alarmas no llega, queda la notificación.
            let ringsAlone = !self.settings.remindersEnabled && AlarmService.shared.access == .authorized
            let leaves = self.settings.leaveAlertsOn && !self.trips.isEmpty
            let hasReminders = leaves || !ringsAlone
                && !LocalNotificationService.plannedWindow(events: events, now: Date(), capacity: 1, standard: standard).isEmpty
            let birthdays = Birthdays.alerts(self.birthdayBook, now: Date(), opening: self.aboutMe.hours(from: 9 * 60, to: 24 * 60).open)
            // Los pidió uno por uno: no dependen de los avisos de la agenda.
            let places = HomeCity.shared.access == .ready ? self.placeBook.planned(tasks: self.tasks) : []
            let service = LocalNotificationService.shared
            service.onPlaces = { [weak self] in self?.notePlaces(before: $0, after: $1, owner: $2) }
            let status = await service.currentStatus()
            guard self.accountGeneration == generation, self.notificationRevision == revision else { return }
            let resolved = status == .notDetermined && (hasReminders || !notes.isEmpty || !birthdays.isEmpty || !places.isEmpty) ? await service.requestAuthorization() : status
            guard self.accountGeneration == generation, self.notificationRevision == revision else { return }
            if self.notificationsDenied != (resolved == .denied) {
                self.notificationsDenied = resolved == .denied
                UserDefaults.standard.set(resolved == .denied, forKey: Self.notificationsDeniedKey)
                self.correctAlertPromise()
                self.refreshHilanteInitiativesIfAutomatic()
            }
            self.notificationPermissionDenied = resolved == .denied
                && (hasReminders || !birthdays.isEmpty || !places.isEmpty || self.settings.proactiveAdviceEnabled == true || self.settings.morningSummaryEnabled == true || wantsNotes)
            let allowed = [.authorized, .provisional, .ephemeral].contains(resolved)
            service.isAllowed = allowed
            let style = self.settings.novaPersonality
            let name = self.personName
            let summaries = allowed && wantsSummary ? MorningSummary.plan(
                events: self.agendaWithSystemEvents, tasks: self.tasks, minutes: self.morningSummaryTime,
                name: name, style: style, now: Date(), skippingEmptyDays: self.settings.morningSummaryEnabled == nil, mode: self.modeBook.mode
            ) : []
            // El aviso sobre su día cuenta como uno de los mensajes que aceptó recibir.
            let messages = self.dayNotes.notes.map(\.at), limit = wantsNotes ? self.settings.dayNotesLimit : .max
            func fits(_ date: Date, beside extra: [Date] = []) -> Bool { ProactiveAdvice.fits(date, beside: messages + extra, limit: limit) }
            // El domingo, cómo le fue con lo que quiere lograr.
            let sunday = allowed && wantsAdvice ? [Goals.sundayTip(
                Goals.all(in: self.aboutMe, book: self.goalBook), events: self.agendaWithWorkouts(.current), book: self.goalBook, now: Date(), own: self.ownHours
            )].compactMap { $0 }.filter { fits($0.fireDate) && self.mode(on: $0.fireDate)?.silences(.goalRecap) != true } : []
            // Los días con un modo puesto llevan solo los avisos que ese modo deja pasar.
            @MainActor func advice(_ kinds: Set<ProactiveAdvice.Kind>) -> [ProactiveAdvice] {
                ProactiveAdvice.plan(
                    events: self.events + self.systemEvents, tasks: self.tasksWithoutPlace, kinds: kinds, standard: standard,
                    others: summaries.map(\.fireDate) + notes.map(\.at) + sunday.map(\.fireDate), about: self.aboutMe, own: self.ownHours
                ).filter { fits($0.fireDate, beside: sunday.map(\.fireDate)) }
            }
            var tips = allowed && wantsAdvice ? advice(self.settings.adviceKinds).filter { self.mode(on: $0.fireDate) == nil } : []
            if allowed, wantsAdvice, let mode = self.modeBook.mode {
                tips += advice(self.settings.adviceKinds.intersection(mode.advice)).filter { mode.covers($0.fireDate) }
            }
            var plan = LocalNotificationService.QueuePlan(
                events: allowed ? events : [], standardAlerts: standard,
                tasks: allowed && self.settings.remindersEnabled ? self.tasks : [],
                advice: tips + sunday, summaries: summaries,
                notes: allowed ? notes : [],
                birthdays: allowed ? birthdays : [],
                places: allowed ? places : [],
                departures: allowed && self.settings.leaveAlertsOn ? LeaveTime.alerts(self.trips, events: self.companioned(self.agendaWithSystemEvents), app: self.routeApp, now: Date()) : [],
                style: style, name: name,
                offeredSeries: self.hilanteInitiativeEnabled ? Set(DailySeries.all(in: own).map(\.last.id)).subtracting(self.unwantedSeries) : [],
                repeats: self.companioned(self.repeatRules ?? []),
                cards: allowed && Self.showsLiveActivities && self.settings.liveActivityOn && CardCheck.allows()
            )
            let hasAlarms = !AlarmService.planned(self.events, now: Date()).isEmpty
            let asksFirst = hasAlarms && AlarmService.shared.access == .notDetermined
            if asksFirst { self.askedForAlarms = true }
            if asksFirst || !hasAlarms {
                // La notificación no espera a las alarmas. Mientras el iPhone pregunta si
                // Focus puede ponerlas, la persona puede irse sin responder.
                await service.synchronize(plan)
                guard self.accountGeneration == generation, self.notificationRevision == revision else { return }
            }
            plan.alarms = await AlarmService.shared.synchronize(self.events, repeats: self.repeatRules ?? [])
            guard self.accountGeneration == generation, self.notificationRevision == revision else { return }
            self.alarmPermissionDenied = hasAlarms && AlarmService.shared.access == .denied
            if self.alarmPermissionDenied, ringsAlone {
                // Queda la notificación, y para eso todavía falta pedir su permiso.
                return self.resyncAllLocalNotifications()
            }
            if self.askedForAlarms, AlarmService.shared.access != .notDetermined {
                self.askedForAlarms = false
                // Si había prometido una alarma y es lo último que se lee, basta con corregirlo ahí.
                if self.alarmPermissionDenied, !self.correctAlertPromise(onlyAlarms: true) {
                    self.appendNovaReply(self.notificationsDenied ? Self.cannotAlert
                        : "Sin ese permiso no puede sonar como alarma: te llegará una notificación. Puedes permitir las alarmas de Focus en Ajustes del iPhone.")
                }
            }
            if hasAlarms || !plan.alarms.isEmpty { await service.synchronize(plan) }
        }
    }

    private static let notificationsDeniedKey = "focus.v2.notificationsDenied"

    /// Lo que Focus acaba de decir al guardar («Te aviso 10 minutos antes…»). El iPhone
    /// pregunta después si puede mandar notificaciones: si la persona dice que no, esa
    /// frase deja de ser cierta y se corrige en el mismo mensaje.
    private var alertPromise: (message: UUID, text: String, events: Set<UUID>)?

    /// `true` si el último mensaje ya cuenta qué va a pasar. `onlyAlarms`: solo si prometía una alarma.
    @discardableResult
    private func correctAlertPromise(onlyAlarms: Bool = false) -> Bool {
        guard let promise = alertPromise, let index = novaMessages.lastIndex(where: { $0.id == promise.message }) else { return false }
        // Lo que ya sonó era cierto: no se corrige.
        let ahead = events.filter { promise.events.contains($0.id) && $0.startTime > Date() }
        guard !onlyAlarms || ahead.contains(where: { $0.alarm == true }), let now = alertSentence(for: ahead) else { return false }
        if now != promise.text {
            novaMessages[index].content = novaMessages[index].content.replacingOccurrences(of: promise.text, with: now)
            if notificationsDenied {
                novaMessages[index].actionLabels = novaMessages[index].actionLabels.map { $0.components(separatedBy: " · aviso ")[0] }
            }
            // «Focus te puso la alarma» o «te lo va a recordar» ya no es cierto, y eso hay que alcanzar a leerlo.
            if !Self.ringsAsHoped(now), novaMessages[index].done != nil {
                if ahead.contains(where: { $0.alarm == true || $0.isReminder == true }), ahead.count == novaMessages[index].actionLabels.count {
                    novaMessages[index].done = Self.doneTitle(ahead.map { .event($0) }, rings: false)
                }
                if worriesAboutAlerts(ahead, now) { novaMessages[index].mustBeRead = true }
            }
            alertPromise = (promise.message, now, promise.events)
            persistNovaMessages()
        }
        return index == novaMessages.count - 1
    }

    /// El iPhone preguntó si Focus puede poner alarmas. Si la persona dice que no, la
    /// conversación cuenta qué va a pasar, aunque la respuesta llegue por otro camino.
    private var askedForAlarms = false

    /// Las actividades que avisan. Una alarma es un pedido aparte: avisa aunque
    /// los demás avisos estén apagados, y si el iPhone no puede ponerla queda la
    /// notificación.
    ///
    /// Lo del calendario del iPhone y de Google lo avisa su app. Lo que llegó con un enlace no está en ninguna otra: lo avisa Focus.
    var alertingEvents: [FocusEvent] {
        guard settings.remindersEnabled else { return events.filter { $0.alarm == true } }
        let linked = systemEvents.filter { $0.effectiveSource == .ics }
        return linked.isEmpty ? events : events + linked
    }

    /// Lo que falta para que la alarma de esta actividad suene de verdad en este iPhone.
    /// `nil` si ya pasó o está hecha: ahí no hay nada que prometer.
    func alarmNote(for event: FocusEvent, now: Date = Date()) -> String? {
        guard !AlarmService.planned([event], now: now).isEmpty else { return nil }
        let access = AlarmService.shared.access
        guard access == .denied || access == .unavailable else { return nil }
        if notificationsDenied { return "Sin permiso para avisarte" }
        return access == .denied ? "Sin permiso de alarmas: te llegará una notificación"
            : "Llega como notificación: no suena en silencio"
    }

    /// Las actividades de Focus y las del calendario del iPhone que la app
    /// muestra, sin repetir las que están en los dos lados.
    var agendaWithSystemEvents: [FocusEvent] {
        let own = Set(events.map(\.calendarDuplicateKey))
        return events + systemEvents.filter { !own.contains($0.calendarDuplicateKey) }
    }

    /// Lo que el asistente conoce y puede cambiar: lo de Focus y, solo si la
    /// persona lo permitió, su calendario del iPhone. Google Calendar se conecta para eso: su pantalla lo
    /// explica antes del botón.
    private var assistantEvents: [FocusEvent] {
        agendaWithSystemEvents.filter { $0.effectiveSource != .apple || settings.assistantUsesCalendar == true }
    }

    /// «¿Cuándo fue la última vez que…?»: busca hacia atrás en Focus y en los calendarios que el asistente
    /// puede usar. `nil` si el mensaje no pregunta por algo que ya pasó.
    private func pastContext(for message: String, before: [String], now: Date = Date()) async -> PastContext? {
        let calendar = Calendar.current
        guard let question = PastQuestion(message, before: before, now: now, calendar: calendar),
              // EventKit entrega cuatro años como máximo.
              let since = calendar.date(byAdding: DateComponents(year: -4, day: 1), to: calendar.startOfDay(for: now)) else { return nil }
        var found = events.filter { $0.status != .cancelled }.map {
            PastEvent(title: $0.title, detail: [$0.subtitle, $0.location].compactMap { $0 }.joined(separator: " "), start: $0.startTime, source: .focus)
        }
        found += tasks.filter(\.done).compactMap { task in task.doneAt.map { PastEvent(title: task.title, start: $0, source: .focus) } }
        var apps: [PastEvent.Source] = [.focus], unavailable: [PastEvent.Source] = []
        let usesPhone = showsPhoneCalendar && settings.assistantUsesCalendar == true
        async let phone = usesPhone ? SystemCalendarService.shared.pastEvents(from: since, to: now, hiding: calendarCopies.codes(events)) : nil
        async let google = connections.googlePast(since: since)
        if let phone = await phone { apps.append(.calendar); found += phone }
        if let google = await google { apps.append(.google); found += google } else if connections.isConnected(.google) { unavailable.append(.google) }
        // Lo que la persona eliminó en Focus tampoco cuenta aquí.
        let hidden = Set(hiddenSystemEvents.map { $0.key.split(separator: "|").dropLast().joined(separator: "|") })
        if !hidden.isEmpty {
            found.removeAll { $0.source != .focus && hidden.contains("\($0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(Int($0.start.timeIntervalSince1970 / 60))") }
        }
        return PastContext(question, in: found, since: since, apps: apps, unavailable: unavailable, now: now, calendar: calendar)
    }

    /// Lo que viaja con cada mensaje: lo que viene, lo que empezó anoche y sigue, lo que se venía conversando y, de madrugada, lo de
    /// anoche que quedó pendiente.
    nonisolated static func agendaToSend(_ events: [FocusEvent], discussed: Set<UUID>, now: Date, calendar: Calendar = .current) -> [FocusEvent] {
        let today = calendar.startOfDay(for: now)
        // Una serie semanal ocupa 12 semanas: va entera, para que «cámbialos a las 9» los cambie todos.
        let horizon = calendar.date(byAdding: .day, value: 45, to: today) ?? today
        let ownHorizon = calendar.date(byAdding: .day, value: 120, to: today) ?? horizon
        let going = events.filter { event in
            guard event.status != .done, event.status != .cancelled else { return false }
            let isOwn = event.effectiveSource == .local
            // «¿Cuándo es mi próxima prueba?»: las del semestre también van.
            if event.startTime >= today, event.startTime <= (isOwn || event.effectiveSource == .ics ? ownHorizon : horizon) { return true }
            return discussed.contains(event.id) || event.isStillOn(at: now, calendar: calendar) || (isOwn && event.isFromLastNight(at: now, calendar: calendar))
        }.sorted { $0.startTime < $1.startTime }
        // Si no caben todos, los del calendario nunca dejan fuera a los de Focus.
        // De algo de todos los días basta con las próximas: el servidor sabe que se repite. La de anoche no ocupa el lugar de una de ellas.
        var turns: [UUID: Int] = [:]
        let soon = today.addingTimeInterval(8 * 86_400), listed = going.filter { event in
            guard event.effectiveSource == .local, let series = event.seriesID, !discussed.contains(event.id), event.startTime >= today else { return event.effectiveSource == .local }
            turns[series, default: 0] += 1
            return turns[series, default: 0] <= 14
        }
        let own = (listed.filter { $0.seriesID == nil || $0.startTime < soon } + listed.filter { $0.seriesID != nil && $0.startTime >= soon }).prefix(80)
        return (own + going.filter { $0.effectiveSource != .local }.prefix(80 - own.count)).sorted { $0.startTime < $1.startTime }
    }

    private func assistantEvent(_ id: UUID?) -> FocusEvent? { assistantEvents.first { $0.id == id } }

    /// Un consejo tocado abre lo que anuncia. Vienen encendidos: vale también
    /// para quien nunca movió su interruptor.
    func accepts(_ tap: LocalNotificationService.AdviceTap) -> Bool {
        tap.owner == FocusLocalStore.scopedStorageKey(for: "advice") && settings.proactiveAdviceOn
    }

    /// Hay avisos cuyo contenido depende de la agenda completa.
    private var notificationsFollowAgenda: Bool {
        settings.proactiveAdviceOn || settings.morningSummaryOn
    }

    /// Hay avisos cuyo contenido depende de los pendientes: los de
    /// vencimiento, los consejos y el resumen de la mañana.
    private var notificationsFollowTasks: Bool {
        settings.remindersEnabled || notificationsFollowAgenda || !placeBook.alerts.isEmpty
    }

    /// Quien nunca eligió la hora del resumen lo recibe media hora antes de lo
    /// primero de su día, según su propia agenda; después la cambia cuando quiera.
    var morningSummaryTime: Int {
        MorningSummary.clamp(settings.morningSummaryMinutes
            ?? PersonalHabits.suggestedSummaryMinutes(events: agendaWithSystemEvents, now: Date()))
    }

    /// Volver a encender el resumen pide el permiso de notificaciones, si faltaba.
    @discardableResult
    func setMorningSummaryEnabled(_ enabled: Bool) async -> Bool {
        if !enabled { return updateSettings { $0.morningSummaryEnabled = false } }
        let owner = accountGeneration
        let status = await LocalNotificationService.shared.requestAuthorization()
        guard owner == accountGeneration else { return false }
        guard [.authorized, .provisional, .ephemeral].contains(status) else {
            _ = updateSettings { $0.morningSummaryEnabled = false }
            return false
        }
        return updateSettings { $0.morningSummaryEnabled = true }
    }

    /// The system prompt for suggestions is shown only after an explicit tap.
    @discardableResult
    func setProactiveAdviceEnabled(_ enabled: Bool) async -> Bool {
        if !enabled { return updateSettings { $0.proactiveAdviceEnabled = false } }
        let owner = accountGeneration
        let status = await LocalNotificationService.shared.requestAuthorization()
        guard owner == accountGeneration else { return false }
        guard [.authorized, .provisional, .ephemeral].contains(status) else {
            _ = updateSettings { $0.proactiveAdviceEnabled = false }
            return false
        }
        return updateSettings { $0.proactiveAdviceEnabled = true }
    }

    /// Llamado por `FocusApp` al arrancar — asegura que recordatorios
    /// futuros tengan sus notificaciones programadas. iOS no garantiza
    /// persistir notificaciones locales tras reinstalar la app, así que
    /// esto cubre el caso. Idempotente: identifiers estables por id.
    func bootstrapLocalNotifications() {
        resyncAllLocalNotifications()
    }

    // MARK: - Tareas

    func tasksIn(_ category: TaskCategory) -> [FocusTask] {
        tasks.filter { $0.category == category }
    }

    var pendingTodayTasks: [FocusTask] {
        let now = Date()
        return tasks.filter { !$0.done && $0.isForToday(now) }
    }

    /// Con un gesto, la tarea pasa a hoy o a mañana. Unos segundos después todavía se puede volver atrás.
    @discardableResult
    func planTask(_ id: UUID, on day: Date, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let before = tasks.first(where: { $0.id == id }), !before.done else { return false }
        var task = before
        task.move(to: day, calendar: calendar)
        guard updateTask(task) else { return false }
        keepUndo("«\(task.title)» quedó para \(calendar.isDate(day, inSameDayAs: now) ? "hoy" : "mañana")", accepted: AcceptedProposal(id: "", tasks: [before]))
        return true
    }

    @discardableResult
    func toggleTask(_ id: UUID) -> Bool { toggled(id) != nil }

    /// Devuelve lo que cambió, tal como estaba.
    private func toggled(_ id: UUID) -> (events: [FocusEvent], tasks: [FocusTask])? {
        guard let task = tasks.first(where: { $0.id == id }), let before = setDone(!task.done, tasks: [id]) else { return nil }
        if task.done { HapticManager.shared.tick() } else { HapticManager.shared.success() }
        return before
    }

    /// El círculo de una tarea en Hoy o en Tareas: completarla deja unos segundos para arrepentirse.
    @discardableResult
    func toggleTaskWithUndo(_ id: UUID) -> Bool {
        guard let task = tasks.first(where: { $0.id == id }), let before = toggled(id) else { return false }
        if task.done { pendingChange = nil } else { keepUndo("Completaste «\(task.title)»", events: before.events, tasks: before.tasks) }
        return true
    }

    var canUndo: Bool { pendingEventDeletion != nil || pendingTaskDeletion != nil || pendingChange != nil }

    /// Algo recién completado o quitado que todavía puede volver a como estaba.
    struct ChangeReceipt: Identifiable {
        let id = UUID()
        let text: String
        /// Tal como estaban antes del cambio.
        let events: [FocusEvent]
        let tasks: [FocusTask]
        let birthday: Birthday?
        let errand: Errand?
        /// Los modos, como estaban antes.
        let modes: ModeBook?
        /// Lo que tenía decidido de sus planes, como estaba antes.
        let plans: PlanBook?
        /// Lo que Focus le lleva, como estaba antes.
        let handy: HandyBook?
        /// Los teléfonos y los lugares, si con alguien se fueron los suyos.
        var phones: PhoneBook?
        var places: PlaceBook?
        /// Lo que se repetía y sus fechas, como estaban antes.
        var series: SeriesChange?
        /// Lo hizo el asistente: al deshacerlo, la conversación también lo dice.
        let fromAssistant: Bool
        let generation: UUID
        let expiresAt: Date
        var accepted: AcceptedProposal?
    }

    /// Lo que cambió al aceptar una propuesta de Focus, para volver atrás.
    struct AcceptedProposal {
        let id: String
        var createdEvents: [UUID] = []
        var createdTasks: [UUID] = []
        /// Tal como estaban antes.
        var events: [FocusEvent] = []
        var tasks: [FocusTask] = []
    }

    /// Hay un solo «Deshacer» a la vez, el de lo último, y se ve en todas las pestañas.
    func keepUndo(_ text: String, events: [FocusEvent] = [], tasks: [FocusTask] = [], birthday: Birthday? = nil, errand: Errand? = nil,
                          modes: ModeBook? = nil, plans: PlanBook? = nil, handy: HandyBook? = nil, phones: PhoneBook? = nil, places: PlaceBook? = nil, series: SeriesChange? = nil,
                          fromAssistant: Bool = false, seconds: TimeInterval = 10, accepted: AcceptedProposal? = nil) {
        // En el chat primero se lee el recibo: dura un poco más.
        let seconds = PassingNotice.time(fromAssistant ? max(seconds, 20) : seconds)
        let receipt = ChangeReceipt(text: text, events: events, tasks: tasks, birthday: birthday, errand: errand, modes: modes, plans: plans, handy: handy, phones: phones, places: places, series: series, fromAssistant: fromAssistant,
                                    generation: accountGeneration, expiresAt: Date().addingTimeInterval(seconds), accepted: accepted)
        pendingEventDeletion = nil
        pendingTaskDeletion = nil
        pendingChange = receipt
        UIAccessibility.post(notification: .announcement, argument: "\(text). Puedes deshacerlo.")
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.pendingChange?.id == receipt.id else { return }
            self.pendingChange = nil
        }
    }

    @discardableResult
    func undoChange(_ receipt: ChangeReceipt) -> Bool {
        guard receipt.generation == accountGeneration, pendingChange?.id == receipt.id else { return false }
        pendingChange = nil
        guard Date() <= receipt.expiresAt else { return false }
        let own = receipt.events.filter { $0.effectiveSource == .local }
        if !own.isEmpty || !receipt.tasks.isEmpty {
            guard commitLocalMutation({
                for event in own {
                    // Si sigue en la agenda solo se había completado: lo demás queda como esté ahora.
                    if let index = events.firstIndex(where: { $0.id == event.id }) { events[index].status = event.status }
                    else { events.append(event) }
                    enqueueSync(.event, id: event.id, operation: .upsert)
                }
                events.sort { $0.startTime < $1.startTime }
                for task in receipt.tasks {
                    if let index = tasks.firstIndex(where: { $0.id == task.id }) {
                        tasks[index].done = task.done
                        tasks[index].doneAt = task.doneAt
                    } else { tasks.insert(task, at: 0) }
                    enqueueSync(.task, id: task.id, operation: .upsert)
                }
            }) else {
                pendingChange = receipt
                return false
            }
            requestSync()
            resyncAllLocalNotifications()
        }
        if let series = receipt.series, !undoSeries(series) {
            pendingChange = receipt
            return false
        }
        if let accepted = receipt.accepted, !undoAccepted(accepted) {
            pendingChange = receipt
            return false
        }
        if let birthday = receipt.birthday { restoreBirthday(birthday) }
        if let modes = receipt.modes { saveModes(modes) }
        if let plans = receipt.plans { savePlans(plans) }
        if let phones = receipt.phones { savePhones(phones) }
        if let places = receipt.places { savePlaces(places) }
        if let handy = receipt.handy, !saveHandy(handy) { return false }
        if let errand = receipt.errand, !restoreErrand(errand) {
            pendingChange = receipt
            return false
        }
        // Los del calendario del iPhone solo se habían dejado de mostrar.
        let hidden = receipt.events.filter { $0.effectiveSource != .local }
        let shown = hidden.filter { event in
            // Al completarla quedó una copia en Focus: vuelve la de allá, que sigue cambiando sola.
            if events.contains(where: { $0.id == event.id && $0.effectiveSource == .local }) { deleteEvent(event.id) }
            return restoreSystemEvent(event)
        }
        // El recibo de arriba dice que ya no está: sin esto, el asistente seguiría creyéndolo.
        // Y si está a la vista, se cambia por este.
        if receipt.fromAssistant { appendNovaReply("Listo, lo dejé como estaba.", isShownInHoy: homeReply != nil) }
        HapticManager.shared.tick()
        return shown.count == hidden.count
    }

    /// Lo que cambió en algo que se repite, para volver atrás de una vez.
    struct SeriesChange {
        let rules: [RepeatRule]
        /// Las que se borraron o cambiaron, tal como estaban, y las que se pusieron.
        var before: [FocusEvent] = []
        var added: [UUID] = []

        /// Dos cambios seguidos se deshacen juntos.
        func followed(by next: SeriesChange) -> SeriesChange {
            let known = Set(added).union(before.map(\.id))
            return SeriesChange(rules: rules, before: before + next.before.filter { !known.contains($0.id) }, added: added + next.added)
        }
    }

    /// Cambia la regla y sus fechas en un solo guardado: nunca queda una sin la otra. `nil` si no se pudo guardar.
    @discardableResult
    func changeSeries(_ rules: [RepeatRule], adding: [FocusEvent] = [], replacing: [FocusEvent] = [], removing: Set<UUID> = []) -> SeriesChange? {
        let changed = Dictionary(replacing.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let change = SeriesChange(rules: repeatRules ?? [], before: events.filter { removing.contains($0.id) || changed[$0.id] != nil }, added: adding.map(\.id))
        guard commitLocalMutation({
            repeatRules = rules
            guard !adding.isEmpty || !changed.isEmpty || !removing.isEmpty else { return }
            events = (events.filter { !removing.contains($0.id) }.map { changed[$0.id] ?? $0 } + adding).sorted { $0.startTime < $1.startTime }
            for id in removing { enqueueSync(.event, id: id, operation: .delete) }
            for event in replacing + adding { enqueueSync(.event, id: event.id, operation: .upsert) }
        }) else { return nil }
        cleanupStaleSuggestions()
        requestSync()
        resyncAllLocalNotifications()
        return change
    }

    private func undoSeries(_ change: SeriesChange) -> Bool {
        let present = Set(events.map(\.id))
        // Lo que se marcó o movió entre medio no importa: se pidió volver a como estaba.
        return changeSeries(change.rules, adding: change.before.filter { !present.contains($0.id) },
                            replacing: change.before.filter { present.contains($0.id) }, removing: Set(change.added)) != nil
    }

    /// Saca lo que se agendó, devuelve lo que se movió y la propuesta queda otra vez por decidir.
    private func undoAccepted(_ accepted: AcceptedProposal) -> Bool {
        guard commitLocalMutation({
            for id in accepted.createdEvents where events.contains(where: { $0.id == id }) {
                events.removeAll { $0.id == id }
                enqueueSync(.event, id: id, operation: .delete)
            }
            for id in accepted.createdTasks where tasks.contains(where: { $0.id == id }) {
                tasks.removeAll { $0.id == id }
                enqueueSync(.task, id: id, operation: .delete)
            }
            for event in accepted.events {
                guard let index = events.firstIndex(where: { $0.id == event.id }) else { continue }
                events[index] = event
                enqueueSync(.event, id: event.id, operation: .upsert)
            }
            for task in accepted.tasks {
                guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { continue }
                tasks[index] = task
                enqueueSync(.task, id: task.id, operation: .upsert)
            }
            events.sort { $0.startTime < $1.startTime }
        }) else { return false }
        if let index = hilanteInitiatives.firstIndex(where: { $0.id == accepted.id }) {
            hilanteInitiatives[index].status = .pending
            hilanteInitiatives[index].resolvedAt = nil
            persistHilanteInitiatives()
        }
        requestSync()
        resyncAllLocalNotifications()
        return true
    }

    /// «Eliminé «Dentista»», «Completé 3 cosas».
    static func undoText(deleted: [String], completed: [String]) -> String {
        let all = deleted + completed
        let verb = completed.isEmpty ? "Eliminé" : deleted.isEmpty ? "Completé" : "Eliminé y completé"
        return all.count == 1 ? "\(verb) «\(all[0])»" : "\(verb) \(all.count) cosas"
    }

    @discardableResult
    func toggleSubtask(taskId: UUID, subtaskId: UUID) -> Bool {
        guard let taskIndex = tasks.firstIndex(where: { $0.id == taskId }),
              let subtaskIndex = tasks[taskIndex].subtasks.firstIndex(where: { $0.id == subtaskId }) else { return false }
        guard commitLocalMutation({
            tasks[taskIndex].subtasks[subtaskIndex].isCompleted.toggle()
            enqueueSync(.task, id: taskId, operation: .upsert)
        }) else { return false }
        requestSync()
        HapticManager.shared.tick()
        return true
    }

    @discardableResult
    func addTask(_ task: FocusTask) -> Bool {
        guard FocusConfig.tasksEnabled, !tasks.contains(where: { $0.id == task.id }) else { return false }
        guard commitLocalMutation({
            tasks.insert(task, at: 0)
            enqueueSync(.task, id: task.id, operation: .upsert)
        }) else { return false }
        FocusTelemetry.recordFirstItem()
        requestSync()
        HapticManager.shared.success()
        return true
    }

    @discardableResult
    func deleteTask(_ id: UUID) -> Bool {
        guard tasks.contains(where: { $0.id == id }) else { return false }
        guard commitLocalMutation({
            tasks.removeAll { $0.id == id }
            enqueueSync(.task, id: id, operation: .delete)
        }) else { return false }
        cleanupStaleSuggestions()
        requestSync()
        HapticManager.shared.tick()
        return true
    }

    struct TaskDeletionReceipt: Identifiable {
        let id = UUID()
        let task: FocusTask
        let index: Int
        let expiresAt: Date
    }

    /// Como con las actividades: diez segundos para arrepentirse.
    @discardableResult
    func deleteTaskWithUndo(_ id: UUID) -> TaskDeletionReceipt? {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return nil }
        let task = tasks[index]
        guard deleteTask(id) else { return nil }
        let receipt = TaskDeletionReceipt(task: task, index: index, expiresAt: Date().addingTimeInterval(PassingNotice.time(10)))
        pendingEventDeletion = nil
        pendingChange = nil
        pendingTaskDeletion = receipt
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(PassingNotice.time(10)))
            guard let self, self.pendingTaskDeletion?.id == receipt.id else { return }
            self.pendingTaskDeletion = nil
        }
        return receipt
    }

    @discardableResult
    func undoTaskDeletion(_ receipt: TaskDeletionReceipt) -> Bool {
        // Al cambiar de cuenta el recibo ya no está.
        guard pendingTaskDeletion?.id == receipt.id, !tasks.contains(where: { $0.id == receipt.task.id }) else { return false }
        pendingTaskDeletion = nil
        guard Date() <= receipt.expiresAt else { return false }
        guard commitLocalMutation({
            tasks.insert(receipt.task, at: min(receipt.index, tasks.count))
            enqueueSync(.task, id: receipt.task.id, operation: .upsert)
        }) else { return false }
        requestSync()
        HapticManager.shared.tick()
        return true
    }

    @discardableResult
    func updateTask(_ task: FocusTask) -> Bool {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return false }
        guard commitLocalMutation({
            tasks[index] = task
            enqueueSync(.task, id: task.id, operation: .upsert)
        }) else { return false }
        requestSync()
        HapticManager.shared.tick()
        return true
    }

    // MARK: - Sugerencias

    /// Sugerencias visibles en la Bandeja:
    /// 1. Filtra del store las que referencian items que ya no existen.
    /// 2. Si quedan, las muestra.
    /// 3. Si NO quedan y el usuario NO tiene datos reales todavía
    ///    (modo demo limpio), cae a las sugerencias de ejemplo dinámicas.
    /// 4. Si NO quedan y el usuario YA creó algo real, vacío total.
    var displaySuggestions: [NovaSuggestion] {
        let valid = suggestions.filter { sug in
            if let id = sug.relatedTaskId, !tasks.contains(where: { $0.id == id }) {
                return false
            }
            if let id = sug.relatedEventId, !events.contains(where: { $0.id == id }) {
                return false
            }
            return true
        }
        if !valid.isEmpty { return valid }
        if hasUserData { return [] }
        // Solo mostrar sugerencias demo en modo demo (no logueado). Una
        // cuenta real sin ítems propios ve vacío real.
        guard isInDemoMode else { return [] }
        return DemoDataProvider.shared.suggestions()
    }

    /// Pendientes que se muestran a la UI (incluye fallback de demo). Es lo
    /// que usan el badge de Nova y el chevron en Mi Día.
    var pendingDisplaySuggestions: [NovaSuggestion] {
        displaySuggestions.filter { $0.status == .pending }
    }

    /// Solo las pendientes REALES del store (sin fallback). Para lógica
    /// interna que no quiere mezclar demo.
    var pendingSuggestions: [NovaSuggestion] {
        suggestions.filter { $0.status == .pending }
    }

    /// Elimina del store cualquier sugerencia que referencia un task/event
    /// que ya no existe. Llamada después de borrar items o resetear demo
    /// para mantener la Bandeja consistente.
    func cleanupStaleSuggestions() {
        let before = suggestions.count
        suggestions.removeAll { sug in
            if let id = sug.relatedTaskId, !tasks.contains(where: { $0.id == id }) {
                return true
            }
            if let id = sug.relatedEventId, !events.contains(where: { $0.id == id }) {
                return true
            }
            return false
        }
        if suggestions.count != before { persistSuggestions() }
    }

    func updateSuggestion(_ id: UUID, status: SuggestionStatus) {
        guard let idx = suggestions.firstIndex(where: { $0.id == id }) else { return }
        suggestions[idx].status = status
        suggestions[idx].resolvedAt = Date()
        persistSuggestions()
        if status == .approved {
            HapticManager.shared.success()
        } else {
            HapticManager.shared.tick()
        }
    }

    /// Agrega una sugerencia nueva a la bandeja (pending). Persiste.
    func addSuggestion(_ suggestion: NovaSuggestion) {
        suggestions.insert(suggestion, at: 0)
        persistSuggestions()
    }

    /// Resultado de aprobar una sugerencia — la UI usa esto para mostrar el
    /// toast correcto ("Evento creado", "Tarea creada", "Sugerencia aprobada").
    enum SuggestionApprovalResult {
        case eventCreated(FocusEvent)
        case taskCreated(FocusTask)
        case acknowledged
    }

    /// Aprueba una sugerencia y, según su tipo, crea la entidad asociada:
    /// - `.schedule` → evento real en la agenda.
    /// - `.task` → tarea en pendientes.
    /// - resto → solo cambia estado a `.approved`.
    /// Retorna el resultado para que la UI muestre feedback adecuado.
    @discardableResult
    func approveSuggestion(_ id: UUID) -> SuggestionApprovalResult {
        guard let idx = suggestions.firstIndex(where: { $0.id == id }) else {
            return .acknowledged
        }
        let sug = suggestions[idx]
        suggestions[idx].status = .approved
        suggestions[idx].resolvedAt = Date()
        persistSuggestions()
        HapticManager.shared.success()

        switch sug.kind {
        case .schedule:
            // Crea un evento en la próxima hora redonda con 1h de duración.
            // Es ad-hoc: cuando Nova real esté conectada, la propuesta vendrá
            // con startTime/endTime sugeridos.
            let cal = Calendar.current
            let now = Date()
            let nextHour = cal.date(
                bySettingHour: cal.component(.hour, from: now) + 1,
                minute: 0,
                second: 0,
                of: now
            ) ?? now
            let endHour = cal.date(byAdding: .hour, value: 1, to: nextHour) ?? nextHour
            let event = FocusEvent(
                title: sug.suggestedAction,
                notes: sug.detail,
                startTime: nextHour,
                endTime: endHour,
                section: .foco
            )
            addEvent(event)
            suggestions[idx].relatedEventId = event.id
            persistSuggestions()
            return .eventCreated(event)

        case .task:
            let task = FocusTask(
                title: sug.suggestedAction,
                notes: sug.detail,
                priority: sug.priority == .high ? .alta : .media,
                category: .hoy,
                dueDate: Calendar.current.startOfDay(for: Date())
            )
            addTask(task)
            suggestions[idx].relatedTaskId = task.id
            persistSuggestions()
            return .taskCreated(task)

        case .rebalance, .break_, .prep:
            return .acknowledged
        }
    }

    // MARK: - Iniciativa de Hilante

    /// Las pruebas deciden cuándo escribe Hilante; la app lo hace al abrirse.
    static let hilanteInitiativeRunsAutomatically: Bool = {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil { return false }
        let arguments = CommandLine.arguments
        return !arguments.contains("--ui-testing") || arguments.contains("--hilante-initiative")
    }()

    /// Activada por defecto: se calcula en el iPhone y no usa IA de pago.
    var hilanteInitiativeEnabled: Bool { settings.hilanteInitiativeEnabled ?? true }

    var pendingHilanteInitiative: HilanteInitiative? {
        guard hilanteInitiativeEnabled else { return nil }
        return hilanteInitiatives.first { $0.status == .pending }
    }

    /// La que se ve en Hoy. Una para otro día se decide en la pestaña Focus o en la conversación. Si ahí espera el día de mañana
    /// armado, en Hoy va lo que quedó de hoy.
    func initiativeForToday(besides plan: DayPlan? = nil, now: Date = NovaResponder.referenceNow) -> HilanteInitiative? {
        guard let pending = pendingHilanteInitiative, !pending.isAbout(now, events: events) else { return pendingHilanteInitiative }
        return pending.kind == .dayPlan ? deskProposals(besides: plan, now: now).first { $0.isAbout(now, events: events) } : nil
    }

    /// Un «sí» responde a la propuesta de Hilante solo si es lo último que quedó
    /// esperando respuesta: después de ella no hay nada que no haya escrito
    /// Hilante por iniciativa propia. Si la conversación siguió con otra
    /// pregunta, el «sí» es para esa pregunta.
    func answersInitiative(_ initiative: HilanteInitiative) -> Bool {
        let own = Set(hilanteInitiatives.compactMap(\.messageID))
        let start = initiative.messageID
            .flatMap { id in novaMessages.lastIndex { $0.id == id } }.map { $0 + 1 } ?? 0
        return novaMessages[start...].allSatisfy { own.contains($0.id) }
    }

    /// Una pregunta de la conversación que todavía espera respuesta. Hilante
    /// no escribe encima de ella para no separar la pregunta de su respuesta.
    private func chatAwaitsAnAnswer(now: Date) -> Bool {
        guard let last = novaMessages.last, last.role == .nova,
              last.content.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("?"),
              now.timeIntervalSince(last.timestamp) < 15 * 60 else { return false }
        return !hilanteInitiatives.contains { $0.messageID == last.id }
    }

    /// `returning`: al volver a Focus, antes de que se dibuje. Solo lo que se ve; pedir mensajes nuevos espera a `active`.
    func refreshHilanteInitiativesIfAutomatic(returning: Bool = false) {
        guard Self.hilanteInitiativeRunsAutomatically else { return }
        repairGenericEventSectionsOnce()
        if !returning { refreshDayNotes() } else if dayNotesOn { writeDueDayNotes(returning: true) }
        refreshHilanteInitiatives()
    }

    // MARK: - Mensajes del día

    var dayNotesOn: Bool { settings.dayNotesEnabled == true }

    /// Se le pregunta una sola vez, a quien ya conversa con Focus.
    var offersDayNotes: Bool {
        #if DEBUG
        if settings.dayNotesEnabled == nil, CommandLine.arguments.contains("--day-note-invite") { return true }
        #endif
        return settings.dayNotesEnabled == nil && syncCredentials != nil && NovaAIConsent.granted
            && novaMessages.contains { $0.role == .user }
    }

    /// El último mensaje que Focus escribió hoy y que todavía no se ha visto. Lo que ya no sirve queda solo en la conversación.
    var unreadDayNote: DayNote? {
        guard dayNotesOn, let note = dayNotes.notes.filter({ $0.status == .unread && !$0.hasLapsed(at: NovaResponder.referenceNow) }).max(by: { $0.at < $1.at }),
              Calendar.current.isDate(note.at, inSameDayAs: NovaResponder.referenceNow),
              novaMessages.contains(where: { $0.id == note.id }) else { return nil }
        return note
    }

    /// El que cuenta la pestaña Focus en su número. Quien ya dijo si le sirve lo leyó, aunque siga en Hoy: con «menos así» sale
    /// de la portada, y el número quedaba llamando a algo que ya no está.
    var newDayNote: DayNote? { unreadDayNote.flatMap { opinion(on: $0.id) == nil ? $0 : nil } }

    /// El que se ve en Hoy: uno sobre otro día espera en la pestaña Focus, que lo cuenta en su número.
    func noteForToday(now: Date = NovaResponder.referenceNow) -> DayNote? { unreadDayNote.flatMap { $0.isAbout(now) ? $0 : nil } }

    /// El permiso de IA incluye los mensajes del día, y la hoja lo dice: quedan
    /// encendidos sin otra pregunta. Quien ya decidió conserva su elección.
    func grantAIConsent() {
        NovaAIConsent.grant()
        if settings.dayNotesEnabled == nil { updateSettings { $0.dayNotesEnabled = true } }
    }

    /// Activarlos pide el permiso de avisos. Sin él, los mensajes igual
    /// aparecen en la conversación y en Hoy al abrir la app.
    @discardableResult
    func setDayNotesEnabled(_ enabled: Bool) async -> Bool {
        guard enabled else { return updateSettings { $0.dayNotesEnabled = false } }
        guard NovaAIConsent.granted else { return false }
        let owner = accountGeneration
        if schedulesNotifications { await LocalNotificationService.shared.requestAuthorization() }
        guard owner == accountGeneration, updateSettings({ $0.dayNotesEnabled = true }) else { return false }
        if Self.hilanteInitiativeRunsAutomatically { refreshDayNotes() }
        return true
    }

    /// Cuánto escribe Focus sin que se lo pidan. Sin mensajes del día queda, a lo más, un aviso diario sobre su agenda.
    var assistantPace: AssistantPace {
        if dayNotesOn { return AssistantPace(rawValue: settings.dayNotesLimit) ?? .three }
        return settings.proactiveAdviceOn || hilanteInitiativeEnabled ? .one : .quiet
    }

    func setAssistantPace(_ pace: AssistantPace) async {
        guard pace != .quiet else {
            guard updateSettings({ $0.dayNotesEnabled = false; $0.hilanteInitiativeEnabled = false }) else { return }
            _ = await setProactiveAdviceEnabled(false)
            return
        }
        guard updateSettings({ $0.dayNotesPerDay = pace.rawValue; $0.hilanteInitiativeEnabled = true }) else { return }
        if !settings.proactiveAdviceOn { _ = await setProactiveAdviceEnabled(true) }
        if !dayNotesOn, syncCredentials != nil, NovaAIConsent.granted { _ = await setDayNotesEnabled(true) }
    }

    func refreshDayNotes(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) {
        guard dayNotesOn else { return }
        writeDueDayNotes(now: now)
        prepareDayNotes(now: now, calendar: calendar)
    }

    /// Pasa a la conversación los mensajes cuya hora ya llegó. Si hay una pregunta
    /// o una propuesta esperando respuesta, espera, salvo que la persona haya
    /// tocado el aviso: entonces quiere contestar a ese mensaje. Al volver (`returning`) todavía no se sabe si tocó uno: se
    /// escribe solo lo que va al final. Descartar uno viejo, o ponerlo entre lo ya dicho, espera a saberlo.
    func writeDueDayNotes(now: Date = NovaResponder.referenceNow, opening opened: UUID? = nil, returning: Bool = false) {
        guard opened != nil || (!isNovaTyping && novaPendingProposal == nil && !chatAwaitsAnAnswer(now: now)) else { return }
        var book = dayNotes, conversation = novaMessages
        for note in dayNotes.notes where note.status == .scheduled && (note.at <= now || note.id == opened) {
            guard let index = book.notes.firstIndex(where: { $0.id == note.id }) else { continue }
            let applies = note.id == opened || (note.stillApplies(to: events) && now.timeIntervalSince(note.at) < 36 * 3600)
            let position = note.id == opened ? conversation.endIndex
                : conversation.firstIndex { $0.timestamp > note.at } ?? conversation.endIndex
            if returning, !applies || position < conversation.endIndex { continue }
            guard applies else {
                book.notes.remove(at: index)
                continue
            }
            book.notes[index].status = .unread
            guard !conversation.contains(where: { $0.id == note.id }) else { continue }
            conversation.insert(NovaMessage(id: note.id, role: .nova, content: note.text, timestamp: note.at, source: note.source), at: position)
        }
        guard book != dayNotes else { return }
        saveDayNotes(book)
        guard conversation.count != novaMessages.count else { return }
        novaMessages = conversation
        persistNovaMessages()
        if [.findings, .chat].contains(deskSight) { markDayNotesRead() }
    }

    /// Toque en el aviso: el mensaje queda al final de la conversación.
    func openDayNote(_ id: UUID) {
        writeDueDayNotes(opening: id)
        markDayNotesRead()
    }

    /// Dos cosas de hoy que se cruzan, mientras siga siendo cierto. Si se repiten igual se dice una vez por semana, y lo que la
    /// persona ocultó no vuelve.
    func clashToday(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> TodayClash? {
        let agenda = eventsFor(date: now)
        guard hilanteInitiativeEnabled, mode(on: now, calendar: calendar)?.silences(.tightAgenda) != true,
              let clash = HilanteInitiativePlanner.clash(in: agenda, now: now, repeating: comingBack(in: agenda, now: now, calendar: calendar), onlyCrossed: true, calendar: calendar)
        else { return nil }
        let id = clash.id(on: now, calendar)
        if let said = hilanteInitiatives.first(where: { $0.id == id }) { if said.status == .dismissed { return nil } }
        else if hilanteInitiatives.contains(where: { $0.subject == clash.subject && now.timeIntervalSince($0.createdAt) < 7 * 86_400 }) { return nil }
        return TodayClash(id: id, detail: "«\(clash.first.title)» y «\(clash.second.title)», \(NotificationCopy.atClock(clash.second.startTime, timeZone: calendar.timeZone))")
    }

    /// Tampoco se dice después en la conversación.
    func hideClash(_ clash: TodayClash, now: Date = NovaResponder.referenceNow) {
        if let index = hilanteInitiatives.firstIndex(where: { $0.id == clash.id }) {
            (hilanteInitiatives[index].status, hilanteInitiatives[index].resolvedAt) = (.dismissed, now)
        } else {
            hilanteInitiatives.insert(HilanteInitiative(id: clash.id, kind: .tightAgenda, message: clash.detail, createdAt: now, status: .dismissed, resolvedAt: now), at: 0)
        }
        persistHilanteInitiatives()
    }

    func markDayNotesRead() {
        var book = dayNotes
        for index in book.notes.indices where book.notes[index].status == .unread { book.notes[index].status = .read }
        if book != dayNotes { saveDayNotes(book) }
    }

    // MARK: «Más así» y «Menos así»

    func opinion(on noteID: UUID) -> NoteOpinion? { dayNotes.opinion(on: noteID) }

    /// Un «sí» contesta a ese mensaje: ofrecía algo y es lo último que se dijo. Si ya hablaron de otra cosa, contestaría a eso.
    func awaitsAYes(_ noteID: UUID) -> Bool {
        !isNovaTyping && novaPendingProposal == nil && novaMessages.last?.id == noteID
            && dayNotes.notes.contains { $0.id == noteID && $0.isAnOffer }
    }

    /// Lo que ofrece se acepta con un toque mientras sirva: ese día, y antes de la hora que nombra.
    func canAccept(_ noteID: UUID, now: Date = NovaResponder.referenceNow) -> Bool {
        guard canAskFocus, awaitsAYes(noteID), let note = dayNotes.notes.first(where: { $0.id == noteID }) else { return false }
        return Calendar.current.isDate(note.at, inSameDayAs: now) && !note.hasLapsed(at: now)
    }

    /// Solo los mensajes que Focus escribió por su cuenta llevan esos botones.
    func isDayNote(_ messageID: UUID) -> Bool { dayNotes.notes.contains { $0.id == messageID } }

    /// Tocar otra vez lo que ya había elegido lo retira. Un «mal momento» quita también lo que
    /// estaba por llegar en esa parte del día.
    func judgeDayNote(_ id: UUID, liked: Bool, reason: NoteOpinion.Reason? = nil, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) {
        guard let note = dayNotes.notes.first(where: { $0.id == id }) else { return }
        var book = dayNotes
        book.judge(note, liked: liked, reason: reason, now: now)
        let quiet = DayNotePlanner.quietParts(book.opinions ?? [], now: now, calendar: calendar)
        book.notes.removeAll { note in
            note.id != id && note.status == .scheduled && note.at > now && quiet.contains(DayNotePlanner.part(of: note.at, calendar: calendar))
        }
        let rescheduled = book.notes.count != dayNotes.notes.count
        saveDayNotes(book)
        if rescheduled { resyncAllLocalNotifications() }
    }

    func forgetOpinions(_ ids: Set<UUID>) {
        var book = dayNotes
        book.opinions = book.opinions?.filter { !ids.contains($0.id) }
        saveDayNotes(book)
    }

    /// «Más así» o «Menos así» en el aviso, quizás con Focus cerrado: esperaban a que la app los aplicara.
    func applyNoteVotes(now: Date = NovaResponder.referenceNow, from defaults: UserDefaults = .standard) {
        let owner = FocusLocalStore.scopedStorageKey(for: "advice")
        let votes = NoteVote.take(owner: owner, from: defaults)
        guard !votes.isEmpty else { return }
        writeDueDayNotes(now: now)
        for vote in votes { judgeDayNote(vote.note, liked: vote.liked, now: vote.at) }
        // Ya lo leyó en el aviso: en Hoy no hace falta mostrárselo otra vez.
        var book = dayNotes
        for index in book.notes.indices where book.notes[index].status == .unread && votes.contains(where: { $0.note == book.notes[index].id }) {
            book.notes[index].status = .read
        }
        if book != dayNotes { saveDayNotes(book) }
    }

    /// Lo que se tocó fuera de la app: círculos de los widgets y botones de los avisos.
    func applyOutsideMarks() {
        // Antes que nada: lo marcado puede ser de un día que todavía no estaba puesto.
        fillSeries()
        applyWidgetCompletions()
        applyNoteVotes()
    }

    /// Los temas que la persona sigue. Con la memoria apagada no se usa ninguno.
    var followedTopics: [FollowedTopics.Topic] {
        settings.novaMemoryEnabled ? FollowedTopics.all(NovaMemoryStore.shared.activeMemories) : []
    }

    private func hasNewTopic(in book: DayNoteBook) -> Bool { followedTopics.contains { book.topicsSeen?[$0.id.uuidString] == nil } }

    /// Al salir de «Temas que sigues»: lo recién agregado se mira ahora, no mañana.
    func lookAtNewTopics() {
        guard Self.hilanteInitiativeRunsAutomatically, hasNewTopic(in: dayNotes) else { return }
        refreshDayNotes()
    }

    private func prepareDayNotes(now: Date, calendar: Calendar) {
        guard dayNotesTask == nil, !isNovaTyping, NovaAIConsent.granted, let credentials = syncCredentials,
              credentials.accessToken != dayNotesRejectedToken,
              dayNotes.mayAsk(now: now, lastUserMessage: [novaMessages.last { $0.role == .user }?.timestamp, dayNotes.opinions?.last?.saidAt]
                .compactMap { $0 }.max(), newTopic: hasNewTopic(in: dayNotes) || rewritesNotes, calendar: calendar) else { return }
        // De vacaciones, en pruebas o con calma escribe menos, a otra hora y sobre eso.
        let mode = mode(on: now, calendar: calendar), perDay = notesLimit(on: now, calendar: calendar)
        guard perDay > 0 else { return }
        let hours = aboutMe.hours(from: 0, to: 24 * 60)
        let moments = DayNotePlanner.moments(events: events + systemEvents, notes: dayNotes.notes, now: now, perDay: perDay, calendar: calendar,
                                             hours: mode?.hours(hours) ?? hours,
                                             quiet: DayNotePlanner.quietParts(dayNotes.opinions ?? [], now: now, calendar: calendar), own: ownHours)
        guard !moments.isEmpty else { return }
        rewritesNotes = false
        let today = calendar.startOfDay(for: now)
        let around = assistantEvents.filter {
            $0.status != .cancelled && $0.startTime >= today.addingTimeInterval(-86_400) && $0.startTime < today.addingTimeInterval(8 * 86_400)
        }.sorted { $0.startTime < $1.startTime }
        let open = tasks.filter { !$0.done }.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        let offered = Set(hilanteInitiatives.filter { $0.kind == .connected }.compactMap(\.messageID))
        // Un tema por vez: el que lleva más tiempo sin mirarse. Los demás no viajan.
        let topic = mode?.followsTopics == false ? nil : FollowedTopics.next(followedTopics, checked: dayNotes.topicsSeen ?? [:])
        let known = settings.novaMemoryEnabled ? NovaMemoryStore.shared.contextForRequest("").filter { !FollowedTopics.isTopic(key: $0) } : []
        let request = NovaService.DayNotesRequest(
            events: Array(around.prefix(40)), tasks: Array(open.prefix(20)),
            // Lo que Focus propuso desde otra app acompaña a la conversación cuando la persona escribe, no a esto.
            history: novaMessages.filter { !offered.contains($0.id) }.suffix(20)
                .map { .init(role: $0.role == .user ? .user : .assistant, content: WebLinks.removed(from: $0.content), at: $0.timestamp) },
            userMemories: modeLines(now: now, calendar: calendar) + (topic.map { [$0.line] } ?? []) + (settings.novaMemoryEnabled ? Birthdays.forNotes(birthdayBook, now: now, calendar: calendar) : []) + known,
            recent: dayNotes.notes.filter { $0.status != .scheduled }.sorted { $0.at < $1.at }.suffix(14).map(\.text),
            opinions: dayNotes.opinions ?? [],
            moments: moments, perDay: perDay, name: personName,
            personality: NovaService.Personality(rawValue: settings.novaPersonality.rawValue) ?? .focus, manner: manner,
            accessToken: credentials.accessToken, now: now)
        let generation = accountGeneration
        // Averiguar algo en internet toma unos 15 segundos: si la persona sale de Focus, que alcance a llegar.
        let time = BackgroundTime("mensajes-del-dia")
        dayNotesTask = Task { [weak self] in
            defer { time.end() }
            guard let self else { return }
            do {
                let drafts = try await self.dayNotesTransport(request)
                guard !Task.isCancelled, self.accountGeneration == generation else { return }
                self.dayNotesTask = nil
                self.receiveDayNotes(drafts, moments: moments, topic: topic?.id, now: now, calendar: calendar)
            } catch {
                guard !Task.isCancelled, self.accountGeneration == generation else { return }
                self.dayNotesTask = nil
                if case NovaServiceError.unauthorized = error {
                    self.dayNotesRejectedToken = credentials.accessToken
                    return
                }
                var book = self.dayNotes
                book.failedAt = Array((book.failedAt + [now]).suffix(8))
                self.saveDayNotes(book)
            }
        }
    }

    /// Reemplaza lo que estaba programado por lo recién escrito, que ya sabe más.
    func receiveDayNotes(_ drafts: [DayNoteDraft], moments: [DayNotePlanner.Moment], topic: UUID? = nil, now: Date = NovaResponder.referenceNow,
                         calendar: Calendar = .current) {
        guard dayNotesOn else { return }
        var book = dayNotes
        let fresh = DayNotePlanner.accept(drafts, moments: moments, events: events, notes: book.notes, now: now,
                                          perDay: notesLimit(on: now, calendar: calendar), calendar: calendar)
        if !fresh.isEmpty { book.notes.removeAll { $0.status == .scheduled && $0.at > now } }
        book.notes = (book.notes + fresh).filter { now.timeIntervalSince($0.at) < DayNotePlanner.retention }
        book.askedAt = Array((book.askedAt + [now]).suffix(8))
        if let topic {
            // Los que dejó de seguir no se acumulan.
            let current = Set(followedTopics.map(\.id.uuidString))
            book.topicsSeen = (book.topicsSeen ?? [:]).filter { current.contains($0.key) }.merging([topic.uuidString: now]) { $1 }
        }
        saveDayNotes(book)
        resyncAllLocalNotifications()
    }

    #if DEBUG
    /// QA (`--ui-testing --day-note-preview`): un mensaje recién llegado, sin red ni IA. Con `=offer`, uno que ofrece algo.
    func previewDayNote(offers: Bool = false) {
        guard dayNotes.notes.isEmpty else { return }
        guard !offers else {
            return previewDeskNote(DayNote(id: UUID(), at: NovaResponder.referenceNow.addingTimeInterval(-60),
                                           text: "Tienes pendiente regar las plantas. Hay un hueco hoy a las 16:30, ¿te lo agendo?", kind: "idea"))
        }
        let note = DayNote(id: UUID(), at: NovaResponder.referenceNow.addingTimeInterval(-60),
                           text: "Hoy las canchas de la costanera abren recién a las 19:00 por mantención. Si tu partido es antes, confirma que la tuya esté disponible.", kind: "hallazgo",
                           source: WebSource(title: "Canchas de la costanera", url: "https://example.com/canchas"))
        previewDeskNote(note)
    }

    func previewDeskNote(_ note: DayNote) {
        NovaAIConsent.grant()
        settings.dayNotesEnabled = true
        dayNotes.notes = [note]
        writeDueDayNotes()
    }
    #endif

    private func saveDayNotes(_ book: DayNoteBook) {
        dayNotes = book
        FocusLocalStore.save(book, forKey: .dayNotes)
    }

    // MARK: - Tipo de actividad

    /// Hasta el build 43, el ícono genérico del servidor guardaba casi toda
    /// actividad como «Reunión» y lo que no se reconocía quedaba en «Personal»,
    /// así que casi todo compartía color. Vuelve a decidir el tipo con el
    /// título: una reunión con nombre de reunión no cambia y «Personal» solo
    /// cambia si el título dice claramente otra cosa (fútbol, dormir, estudiar).
    /// Devuelve cuántas actividades corrigió, o nil si no pudo guardar.
    @discardableResult
    func repairGenericEventSections() -> Int? {
        var repaired: [UUID: EventSection] = [:]
        for event in events where event.effectiveSource == .local && event.isReminder != true {
            let guess = NovaResponder.guessSection(for: event.title)
            switch event.section {
            case .reunion: if guess != .reunion { repaired[event.id] = guess ?? .personal }
            case .personal: if let guess, guess != .personal, guess != .reunion { repaired[event.id] = guess }
            default: break
            }
        }
        guard !repaired.isEmpty else { return 0 }
        guard commitLocalMutation({
            for index in events.indices {
                guard let section = repaired[events[index].id] else { continue }
                events[index].section = section
                enqueueSync(.event, id: events[index].id, operation: .upsert)
            }
        }) else { return nil }
        requestSync()
        return repaired.count
    }

    /// Una sola vez por cuenta, para que una elección manual posterior en
    /// «Tipo» se respete. Espera a que haya actividades que revisar.
    private func repairGenericEventSectionsOnce() {
        let key = FocusLocalStore.scopedStorageKey(for: "eventSectionRepair.v1")
        guard !events.isEmpty, !UserDefaults.standard.bool(forKey: key) else { return }
        if repairGenericEventSections() != nil { UserDefaults.standard.set(true, forKey: key) }
    }

    /// Hilante revisa tareas y agenda y, si ve algo útil, lo escribe en la
    /// conversación. Deja como máximo una propuesta pendiente y no vuelve a
    /// escribir hasta que pasa `proposalSpacing`.
    /// Reserva un rato para una tarea: el bloque y la tarea quedan unidos.
    func schedule(_ taskID: UUID, from start: Date, to end: Date) -> FocusTask? {
        guard var task = tasks.first(where: { $0.id == taskID }), !task.done else { return nil }
        let event = FocusEvent(title: task.title, startTime: start, endTime: end, section: .foco, linkedTaskIds: [taskID])
        guard addEvent(event) else { return nil }
        task.linkedEventId = event.id
        // Sin fecha, o atrasada: ahora es para ese día. Si no, seguía en rojo con su rato ya agendado.
        let day = Calendar.current.startOfDay(for: start)
        if (task.dueDate ?? .distantPast) < day { task.dueDate = day; task.dueTime = nil }
        _ = updateTask(task)
        return task
    }

    // MARK: - El día armado

    /// Deja el día así. Todo vuelve atrás con un solo «Deshacer».
    @discardableResult
    func applyDayPlan(_ plan: DayPlan, calendar: Calendar = .current) -> Bool {
        let before = planBook, offer = offerInChat(of: plan, calendar: calendar)
        guard let change = arrange(plan, answering: offer?.id ?? "", calendar: calendar) else { return false }
        settle(plan, calendar: calendar)
        if let offer { closeOffer(offer.id, as: .accepted, now: plan.now) }
        keepUndo(plan.done(calendar), plans: before, seconds: 20, accepted: change)
        HapticManager.shared.success()
        return true
    }

    /// «Ahora no» al plan entero: ese día no se le ofrece otra vez, tampoco cosa por cosa. Armarlo ella misma sigue igual.
    func declineDayPlan(_ plan: DayPlan, calendar: Calendar = .current) {
        let before = planBook, offer = offerInChat(of: plan, calendar: calendar)
        settle(plan, isDeclined: true, calendar: calendar)
        if let offer { closeOffer(offer.id, as: .dismissed, now: plan.now) }
        keepUndo("Plan descartado", plans: before, accepted: AcceptedProposal(id: offer?.id ?? ""))
        HapticManager.shared.tick()
    }

    /// El mismo plan, si además está ofrecido en la conversación: se contesta en los dos lados a la vez.
    private func offerInChat(of plan: DayPlan, calendar: Calendar) -> HilanteInitiative? {
        let days = Set(plan.days.map { FocusMode.day($0.date, calendar) })
        return hilanteInitiatives.first { offer in
            guard offer.status == .pending, case .arrange(let blocks, _) = offer.proposal else { return false }
            return blocks.contains { days.contains(FocusMode.day($0.start, calendar)) }
        }
    }

    private func closeOffer(_ id: String, as status: HilanteInitiative.Status, now: Date) {
        guard let index = hilanteInitiatives.firstIndex(where: { $0.id == id }) else { return }
        hilanteInitiatives[index].status = status
        hilanteInitiatives[index].resolvedAt = now
        persistHilanteInitiatives()
        if let message = hilanteInitiatives[index].messageID, homeReplyState?.messageID == message { dismissHomeReply(message) }
    }

    /// Guarda el plan de una vez: agenda lo nuevo, une cada tarea con su rato y marca las que ya estaban hechas. `nil` si no quedó
    /// nada por guardar o no se pudo.
    private func arrange(_ plan: DayPlan, answering offer: String, calendar: Calendar) -> AcceptedProposal? {
        var change = AcceptedProposal(id: offer), added: [FocusEvent] = [], changed: [UUID: FocusTask] = [:]
        // Mientras se miraba, alguna pudo completarse o borrarse en otro lado.
        func open(_ id: UUID) -> FocusTask? { changed[id] == nil ? tasks.first { $0.id == id && !$0.done } : nil }
        for item in plan.added {
            let event = item.event
            if let planned = item.task {
                guard var task = open(planned.id) else { continue }
                change.tasks.append(task)
                task.linkedEventId = event.id
                // Sin fecha, o atrasada: ahora es para ese día.
                let day = calendar.startOfDay(for: event.startTime)
                if (task.dueDate ?? .distantPast) < day { (task.dueDate, task.dueTime) = (day, nil) }
                changed[task.id] = task
            }
            added.append(event)
        }
        for id in plan.aside.compactMap({ $0.reason == .done ? $0.task : nil }) {
            guard var task = open(id) else { continue }
            change.tasks.append(task)
            (task.done, task.doneAt) = (true, plan.now)
            changed[id] = task
            FocusTelemetry.record(.taskCompleted)
        }
        guard !added.isEmpty || !changed.isEmpty, commitLocalMutation({
            events = (events + added).sorted { $0.startTime < $1.startTime }
            tasks = tasks.map { changed[$0.id] ?? $0 }
            for event in added { enqueueSync(.event, id: event.id, operation: .upsert) }
            for id in changed.keys { enqueueSync(.task, id: id, operation: .upsert) }
        }) else { return nil }
        if !added.isEmpty { FocusTelemetry.recordFirstItem() }
        requestSync()
        resyncAllLocalNotifications()
        change.createdEvents = added.map(\.id)
        return change
    }

    private func settle(_ plan: DayPlan, considered: Set<String>? = nil, isDeclined: Bool = false, calendar: Calendar) {
        var book = planBook
        book.settle(plan, considered: considered, isDeclined: isDeclined, calendar: calendar)
        savePlans(book)
    }

    private func savePlans(_ book: PlanBook) {
        guard book != planBook else { return }
        planBook = book
        FocusLocalStore.save(book, forKey: .plans)
    }

    /// El plan, como se escribe en la conversación: uno por día. El de la víspera lleva otro identificador, y si nadie lo contestó
    /// se vuelve a ofrecer en la mañana.
    private func planInitiative(_ plan: DayPlan, now: Date, calendar: Calendar) -> HilanteInitiative {
        let day = plan.added.first?.slot.start ?? now, isEve = plan.scope == .tomorrow
        return HilanteInitiative(id: "plan-\(FocusMode.day(day, calendar))\(isEve ? HilanteInitiativePlanner.eveSuffix : "")", kind: .dayPlan, message: plan.message(calendar),
                                 proposal: .arrange(blocks: plan.added.map { PlannedBlock(item: $0.id, title: $0.title, start: $0.slot.start, end: $0.slot.end, task: $0.task?.id) }, considered: plan.names),
                                 actionLabel: isEve ? "Dejar mañana así" : "Dejarlo así", createdAt: now, status: .pending)
    }

    func freeDays(about: AboutMe) -> [FreeTime.Day] {
        FreeTime.days(events: events + systemEvents, tasks: tasks, about: about, now: NovaResponder.referenceNow, calendar: .current)
    }

    // MARK: - Salud

    /// Cómo durmió y cuánto entrenó, si quiso que Focus lo mire. No se guarda ni sale del iPhone.
    var rest: RestedDay? { settings.usesHealth == true ? HealthReader.shared.rest : nil }

    /// Encenderlo pide el permiso de Salud; apagarlo olvida lo leído. `false` si el permiso no se pudo pedir.
    @discardableResult
    func useHealth(_ on: Bool) async -> Bool {
        guard on else {
            updateSettings { $0.usesHealth = nil }
            HealthReader.shared.forget()
            return true
        }
        guard await HealthReader.shared.ask() else { return false }
        updateSettings { $0.usesHealth = true }
        await refreshRest()
        return true
    }

    func refreshRest(now: Date = NovaResponder.referenceNow) async {
        guard settings.usesHealth == true, HealthReader.isAvailable else { return }
        let before = HealthReader.shared.rest
        await HealthReader.shared.refresh(now: now)
        guard HealthReader.shared.rest != before else { return }
        objectWillChange.send()
        refreshHilanteInitiativesIfAutomatic()
    }

    // MARK: - Metas

    func goalProgress(about: AboutMe? = nil, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> [Goals.Progress] {
        Goals.progress(Goals.all(in: about ?? aboutMe, book: goalBook), events: agendaWithWorkouts(calendar), book: goalBook, now: now, calendar: calendar)
    }

    func agendaWithWorkouts(_ calendar: Calendar) -> [FocusEvent] {
        let agenda = agendaWithSystemEvents
        return agenda + RecordedWorkout.missing(rest?.workouts ?? [], from: agenda, calendar: calendar)
    }

    /// Si en la cuenta de esa meta, o de alguna, hay algo que solo está en Salud.
    private func usesHealth(_ progress: [Goals.Progress]) -> Bool {
        let known = Set((rest?.workouts ?? []).map(\.id))
        return progress.contains { item in (item.done + item.skipped).contains { known.contains($0.id) } }
    }

    private func nextGoalStep(about: AboutMe, now: Date, calendar: Calendar) -> Goals.Step? {
        let progress = goalProgress(about: about, now: now, calendar: calendar).filter { !planBook.tiring.contains(PersonalHabits.normalized($0.goal.block)) }
        guard !progress.isEmpty else { return nil }
        let days = FreeTime.days(events: agendaWithSystemEvents, tasks: [], about: about, now: now, calendar: calendar)
        var step = Goals.step(progress, days: days, best: about.bestPart?.hours, initiatives: hilanteInitiatives, now: now, calendar: calendar)
        if let found = step { step?.usesHealth = usesHealth([found.progress]) }
        return step
    }

    /// El próximo rato de la semana donde cabe esta meta.
    func freeSlot(for item: Goals.Progress, about: AboutMe, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> DateInterval? {
        let days = FreeTime.days(events: agendaWithSystemEvents, tasks: [], about: about, now: now, calendar: calendar)
        return Goals.slot(for: item, in: days, best: about.bestPart?.hours, now: now, calendar: calendar)
    }

    @discardableResult
    func schedule(_ goal: Goal, at slot: DateInterval) -> Bool {
        addEvent(FocusEvent(title: goal.block, startTime: slot.start, endTime: slot.end, section: goal.section))
    }

    func setGoalTarget(_ goal: Goal, _ times: Int) {
        updateGoals { $0.targets[goal.id] = min(max(times, Goals.range.lowerBound), Goals.range.upperBound) }
    }

    func markGoalEvent(_ id: UUID, done: Bool, now: Date = Date()) {
        updateGoals { $0.skipped[id] = done ? nil : now }
    }

    private func updateGoals(_ change: (inout GoalBook) -> Void) {
        var next = goalBook
        change(&next)
        next.skipped = next.skipped.filter { Date().timeIntervalSince($0.value) < 30 * 86_400 }
        guard next != goalBook else { return }
        goalBook = next
        FocusLocalStore.save(next, forKey: .goals)
        HapticManager.shared.tick()
        resyncAllLocalNotifications()
    }

    // MARK: - Cumpleaños

    func birthdaysDue(now: Date = NovaResponder.referenceNow) -> [Birthdays.Next] { Birthdays.due(birthdayBook, now: now) }

    /// Anota uno nuevo o corrige el que ya estaba. `nil` si no cabe otro.
    @discardableResult
    func saveBirthday(_ person: Birthday) -> Birthday? {
        var saved: Birthday?
        updateBirthdays { saved = Birthdays.add(person, to: &$0) }
        return saved
    }

    @discardableResult
    func removeBirthday(_ id: UUID) -> Birthday? {
        guard let person = birthdayBook.people.first(where: { $0.id == id }) else { return nil }
        updateBirthdays { $0.people.removeAll { $0.id == id } }
        return person
    }

    /// Para deshacer: la persona vuelve tal como estaba.
    func restoreBirthday(_ person: Birthday) {
        updateBirthdays { book in
            if let index = book.people.firstIndex(where: { $0.id == person.id }) { book.people[index] = person } else { book.people.append(person) }
        }
    }

    func setBirthdayLead(_ days: Int) { updateBirthdays { $0.lead = days } }

    /// «Listo» en Hoy: el regalo ya está visto, o ya la saludó.
    func settleBirthday(_ next: Birthdays.Next, now: Date = NovaResponder.referenceNow) {
        guard let index = birthdayBook.people.firstIndex(where: { $0.id == next.person.id }) else { return }
        let before = birthdayBook.people[index]
        updateBirthdays { $0.people[index].settled = now }
        HapticManager.shared.success()
        keepUndo(next.days == 0 ? "Listo por hoy con \(before.who)" : "Listo el regalo para \(before.who)", birthday: before)
    }

    private func updateBirthdays(_ change: (inout BirthdayBook) -> Void) {
        var next = birthdayBook
        change(&next)
        guard next != birthdayBook else { return }
        birthdayBook = next
        FocusLocalStore.save(next, forKey: .birthdays)
        resyncAllLocalNotifications()
    }

    /// Los anotó sin cuenta y acaba de entrar: siguen con ella.
    private func receiveBirthdays(_ guest: BirthdayBook) {
        guard !guest.people.isEmpty else { return }
        updateBirthdays { book in
            for person in guest.people { Birthdays.add(person, to: &book) }
            book.lead = book.lead ?? guest.lead
        }
    }

    /// Lo que se le responde al anotarlos hablando, sin prometer un aviso que no va a llegar.
    private func birthdaysReceipt(_ people: [Birthday], now: Date = Date()) -> String {
        let alerts = notificationsDenied ? [] : Birthdays.alerts(BirthdayBook(people: people, lead: birthdayBook.lead), now: now)
        let ahead = alerts.contains { $0.id.hasSuffix("-antes") }
        let promise = alerts.isEmpty ? "Ese día lo verás en Hoy." : ahead ? "Te aviso \(Birthdays.leadLabel(birthdayBook.leadDays))." : "Te aviso ese día."
        func day(_ person: Birthday) -> String { "\(person.day) de \(Birthdays.monthName(person.month))" }
        if people.count == 1 { return "Anoté el cumpleaños de \(people[0].who): \(day(people[0])). \(promise)" }
        return "Anoté \(people.count) cumpleaños: \(people.map { "\($0.who), \(day($0))" }.joined(separator: "; ")). \(promise)"
    }

    // MARK: - Modos

    /// El que está puesto, o el que empieza en unos días.
    var mode: FocusMode? { modeBook.current(at: NovaResponder.referenceNow) }

    /// El que vale ese día.
    func mode(on day: Date, calendar: Calendar = .current) -> FocusMode? { modeBook.mode.flatMap { $0.covers(day, calendar: calendar) ? $0 : nil } }

    private func notesLimit(on day: Date, calendar: Calendar) -> Int { mode(on: day, calendar: calendar)?.notesLimit(settings.dayNotesLimit) ?? settings.dayNotesLimit }

    /// Cuánto quiere que se extienda y lo que agregó con sus palabras.
    private var manner: NovaService.Manner { .init(length: settings.replies, own: settings.ownStyle) }

    /// Según su ritmo: lo que vale mientras no elija sus horas.
    var usualWritingSpan: WritingHours.Span { aboutMe.hours(from: WritingHours.usual.open, to: WritingHours.usual.close) }

    /// Entre qué horas puede escribirle ese día sin que se lo pida. Nada si eligió que ese día no.
    func writingSpan(on day: Date, calendar: Calendar = .current) -> WritingHours.Span? {
        guard let span = (settings.writingHours ?? WritingHours()).span(on: day, usual: usualWritingSpan, calendar: calendar) else { return nil }
        guard let mode = mode(on: day, calendar: calendar) else { return span }
        let limited = mode.hours(span)
        return limited.close - limited.open >= 30 ? limited : nil
    }

    /// Solo si las eligió: sin eso, cada cosa conserva sus horas de siempre.
    private var ownHours: ((Date) -> WritingHours.Span?)? {
        settings.writingHours == nil ? nil : { [weak self] day in self?.writingSpan(on: day) }
    }

    /// Lo que ya estaba escrito para una hora que ahora no quiere, no llega. Al volver a abrir Focus se escribe otra vez.
    private func keepNotesInHours(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) {
        var book = dayNotes
        book.notes.removeAll { note in
            guard note.status == .scheduled, note.at > now else { return false }
            guard let span = writingSpan(on: note.at, calendar: calendar) else { return true }
            return !(span.open...span.close).contains(calendar.component(.hour, from: note.at) * 60 + calendar.component(.minute, from: note.at))
        }
        guard book.notes.count != dayNotes.notes.count else { return }
        rewritesNotes = true
        saveDayNotes(book)
    }

    private func modeLines(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> [String] {
        modeBook.current(at: now, calendar: calendar).map { [$0.line(now: now, calendar: calendar)] } ?? []
    }

    /// Lo que Focus ve venir (varias pruebas, unas vacaciones) y vale la pena ofrecer.
    func modeOffer(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> ModeBook.Offer? {
        hilanteInitiativeEnabled ? modeBook.offer(events: events + systemEvents, now: now, calendar: calendar) : nil
    }

    func declineMode(_ offer: ModeBook.Offer, now: Date = NovaResponder.referenceNow) {
        let before = modeBook
        var book = modeBook
        book.declined = (book.declined ?? [:]).merging([offer.id: now]) { $1 }
        saveModes(book)
        keepUndo("No te lo ofrezco por ahora", modes: before)
    }

    /// Cuántas tareas esperaron a que volviera de vacaciones.
    func tasksAfterVacation(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> Int { modeBook.waiting(tasks, now: now, calendar: calendar) }

    /// Ya se puso al día, o no quiere: no se le vuelve a ofrecer.
    func forgetVacation() {
        var book = modeBook
        book.ended = nil
        if mode == nil { book.mode = nil }
        saveModes(book)
    }

    /// Las pruebas que vienen hasta ese día y los ratos que faltan para estudiarlas. `deliveries`: también lo que hay que entregar.
    func studyPlan(until day: Date, deliveries: Bool = false, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> (exams: [FocusEvent], blocks: [StudyPlan.Block]) {
        let agenda = agendaWithSystemEvents, about = aboutMe
        let ahead = max(calendar.days(from: now, to: day), 0)
        let exams = deliveries ? StudyPlan.due(in: agenda, now: now, days: ahead, calendar: calendar) : StudyPlan.exams(in: agenda, now: now, days: ahead, calendar: calendar)
        guard !exams.isEmpty else { return ([], []) }
        let days = FreeTime.days(events: agenda, tasks: [], about: about, now: now, calendar: calendar, count: min(ahead + 1, 15))
        return (exams, StudyPlan.plan(for: exams, events: agenda, days: days, best: about.bestPart?.hours, now: now, calendar: calendar))
    }

    /// El próximo rato para estudiar, si es de hoy o de mañana: más allá todavía puede cambiar todo.
    private func nextStudyStep(about: AboutMe, now: Date, calendar: Calendar) -> StudyPlan.Step? {
        guard let week = calendar.date(byAdding: .day, value: 7, to: now), let soon = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: now)) else { return nil }
        let found = studyPlan(until: week, deliveries: true, now: now, calendar: calendar)
        let declined = Set(hilanteInitiatives.filter { $0.kind == .study && $0.status == .dismissed }.map(\.id))
        // Sin la semana de pruebas puesta no se insiste en la que ya tiene un rato.
        let isExamWeek = mode(on: now, calendar: calendar)?.kind == .exams
        return found.blocks.firstFound { block in
            guard block.slot.start < soon, !declined.contains(StudyPlan.proposalID(block, calendar: calendar)), let exam = found.exams.first(where: { $0.id == block.examID }),
                  isExamWeek || StudyPlan.blocks(for: exam, in: self.agendaWithSystemEvents, calendar: calendar).isEmpty else { return nil }
            return StudyPlan.Step(block: block, exam: exam)
        }
    }

    /// Lo pone, o cambia el que había. Con `study` agenda esos ratos, y si lo pidió quita los despertadores de esos
    /// días: todo se deshace de una vez.
    @discardableResult
    func startMode(_ mode: FocusMode, study: [StudyPlan.Block] = [], droppingWakeUps: Bool = false, fromAssistant: Bool = false,
                   now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> Bool {
        let before = modeBook, isEdit = before.current(at: now, calendar: calendar)?.kind == mode.kind
        let added = study.map { FocusEvent(title: $0.title, startTime: $0.slot.start, endTime: $0.slot.end, section: .estudio) }
        let removed = droppingWakeUps ? FocusMode.wakeUps(in: events, mode: mode, now: now, calendar: calendar) : []
        if !added.isEmpty || !removed.isEmpty {
            guard commitLocalMutation({
                for event in added {
                    events.append(event)
                    enqueueSync(.event, id: event.id, operation: .upsert)
                }
                for event in removed {
                    events.removeAll { $0.id == event.id }
                    enqueueSync(.event, id: event.id, operation: .delete)
                }
                events.sort { $0.startTime < $1.startTime }
            }) else { return false }
            requestSync()
        }
        var book = before
        (book.mode, book.ended) = (mode, nil)
        saveModes(book, now: now, calendar: calendar)
        keepUndo("\(mode.kind.name) \(mode.spanLabel(now: now, calendar: calendar))", events: removed, modes: before, fromAssistant: fromAssistant,
                 accepted: added.isEmpty ? nil : AcceptedProposal(id: "", createdEvents: added.map(\.id)))
        if !isEdit { HapticManager.shared.success() }
        return true
    }

    /// Vuelve todo a como estaba antes de tiempo.
    @discardableResult
    func endMode(fromAssistant: Bool = false, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> FocusMode? {
        let before = modeBook
        guard let mode = before.current(at: now, calendar: calendar) else { return nil }
        let yesterday = FocusMode.day(calendar.date(byAdding: .day, value: -1, to: now) ?? now, calendar)
        var book = before
        // Si alcanzó a empezar, terminó ayer: al volver de vacaciones se le ofrece ordenar lo que esperó.
        (book.mode, book.ended) = (nil, mode.from <= yesterday ? FocusMode(kind: mode.kind, from: mode.from, until: yesterday) : nil)
        // El viaje o las pruebas siguen en su agenda: que no se lo vuelva a ofrecer justo cuando lo terminó.
        book.declined = (book.declined ?? [:]).merging([mode.kind.rawValue: now]) { $1 }
        saveModes(book, now: now, calendar: calendar)
        keepUndo("Terminé «\(mode.kind.name)»", modes: before, fromAssistant: fromAssistant)
        return mode
    }

    /// Guarda el cambio. Lo que ya estaba escrito para esos días y lo que propuso no siempre calza con el modo nuevo.
    private func saveModes(_ book: ModeBook, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) {
        guard book != modeBook else { return }
        let changed = book.mode != modeBook.mode
        modeBook = book
        FocusLocalStore.save(book, forKey: .mode)
        guard changed else { return }
        var notes = dayNotes
        notes.notes.removeAll { $0.status == .scheduled && $0.at > now }
        if notes.notes.count != dayNotes.notes.count { saveDayNotes(notes) }
        if let mode = mode(on: now, calendar: calendar) {
            for index in hilanteInitiatives.indices where hilanteInitiatives[index].status == .pending && mode.silences(hilanteInitiatives[index].kind) {
                hilanteInitiatives[index].status = .expired
                hilanteInitiatives[index].resolvedAt = now
                if let message = hilanteInitiatives[index].messageID, homeReplyState?.messageID == message { dismissHomeReply(message) }
            }
            persistHilanteInitiatives()
        }
        resyncAllLocalNotifications()
    }

    #if DEBUG
    func previewMode(_ mode: FocusMode) { saveModes(ModeBook(mode: mode)) }
    #endif

    /// Lo que la conversación cuenta al ponerlo: hasta cuándo y qué cambia.
    private func modeReceipt(_ mode: FocusMode, now: Date, calendar: Calendar = .current) -> String {
        let until = FocusMode.date(mode.until, calendar).map { "hasta \(FocusStarterPlanner.dayName($0, now: now, calendar: calendar))" } ?? ""
        let starts = mode.from > FocusMode.day(now, calendar) ? " \(mode.spanLabel(now: now, calendar: calendar))" : ""
        switch mode.kind {
        case .vacation:
            return "Vacaciones\(starts) \(until): las tareas y las metas esperan. Tus recordatorios y alarmas llegan igual."
        case .exams:
            let found = studyPlan(until: FocusMode.date(mode.until, calendar) ?? now, now: now, calendar: calendar)
            let next = found.exams.isEmpty ? "Dime qué pruebas tienes y te busco los ratos para estudiar."
                : found.blocks.isEmpty ? "Tus pruebas ya tienen sus ratos en la agenda." : "En la pestaña Focus te propongo los ratos para estudiar."
            return "Semana de pruebas\(starts) \(until): primero estudiar. \(next)"
        case .calm:
            return "Con calma\(starts) \(until): no te escribo ni te propongo nada, salvo que me hables. Tus recordatorios y alarmas llegan igual."
        }
    }

    // MARK: - Encargos

    /// Lo anota y empieza a averiguarlo. `nil` si no cabe otro o no se pudo guardar.
    @discardableResult
    func takeErrand(_ request: String, from message: String? = nil, now: Date = NovaResponder.referenceNow) -> Errand? {
        var taken: Errand?
        guard updateErrands({ taken = Errands.add(request, message: message, to: &$0, now: now) }), let taken else { return nil }
        // «Te aviso» depende del permiso: se pide cuando la persona acaba de dejar algo.
        if schedulesNotifications { Task { await LocalNotificationService.shared.requestAuthorization() } }
        workOnErrands(now: now)
        return taken
    }

    /// El dato que faltaba.
    func answerErrand(_ id: UUID, with text: String, now: Date = NovaResponder.referenceNow) {
        let question = errands.first { $0.id == id }?.messageID, said = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !said.isEmpty, updateErrands({ Errands.answer(id, with: said, in: &$0, now: now) }) else { return }
        // Si la pregunta es lo último de la conversación, ahí también queda contestada: si no, seguiría
        // esperando la respuesta y lo que traiga el encargo no se contaría.
        if let question, novaMessages.last?.id == question {
            novaMessages.append(NovaMessage(role: .user, content: said, timestamp: now))
            persistNovaMessages()
        }
        workOnErrands(now: now)
    }

    /// Lo mismo otra vez, o pedido de otra forma.
    func repeatErrand(_ id: UUID, as text: String? = nil, from message: String? = nil, now: Date = NovaResponder.referenceNow) {
        let before = errands.first { $0.id == id }?.attempt?.id
        guard updateErrands({ Errands.restart(id, with: text, message: message, in: &$0, now: now) }) else { return }
        // Lo que iba en camino con el pedido anterior ya no sirve.
        if before != nil, before == errandInHand { stopErrandTask() }
        workOnErrands(now: now)
    }

    func moreForErrand(_ id: UUID, now: Date = NovaResponder.referenceNow) {
        if updateErrands({ Errands.lookForMore(id, in: &$0, now: now) }) { workOnErrands(now: now) }
    }

    /// Lo saca de la portada. Lo que vigila sigue abajo; lo demás se acaba, también si iba en camino.
    @discardableResult
    func closeErrand(_ id: UUID, fromAssistant: Bool = false) -> String? {
        guard let errand = errands.first(where: { $0.id == id }) else { return nil }
        let keepsWatching = errand.watch != nil && !errand.closed && !fromAssistant
        guard updateErrands({ list in
            guard let index = list.firstIndex(where: { $0.id == id }) else { return }
            guard keepsWatching else { list.remove(at: index); return }
            list[index].closed = true
            list[index].seen = true
        }) else { return nil }
        if !keepsWatching, let attempt = errand.attempt, attempt.id == errandInHand {
            stopErrandTask()
            workOnErrands()
        }
        let done = keepsWatching ? "Sigo atento a" : errand.watch != nil ? "Dejé de vigilar" : errand.attempt?.kind == .find ? "Cancelé" : "Quité"
        keepUndo("\(done) «\(errand.title)»", errand: errand, fromAssistant: fromAssistant)
        return "\(done) «\(errand.title)»."
    }

    private func restoreErrand(_ errand: Errand) -> Bool {
        guard updateErrands({ list in
            if let index = list.firstIndex(where: { $0.id == errand.id }) { list[index] = errand } else { list.append(errand) }
        }) else { return false }
        workOnErrands()
        return true
    }

    /// Una opción a la agenda, con su página para abrirla en ese momento.
    @discardableResult
    func scheduleErrand(_ option: Errand.Option, of errand: Errand, at slot: DateInterval, now: Date = NovaResponder.referenceNow) -> Bool {
        let event = Errands.event(option, of: errand, at: slot, now: now)
        guard addEvent(event) else { return false }
        HapticManager.shared.success()
        keepUndo("Agendé «\(event.title)»", accepted: AcceptedProposal(id: "", createdEvents: [event.id]))
        return true
    }

    func isErrand(_ messageID: UUID) -> Bool { errands.contains { $0.messageID == messageID } }

    /// Lo que llegó y todavía no se ha visto: es el número de la pestaña Focus.
    var unseenErrands: Int { errands.filter { !$0.seen }.count }

    func markErrandsSeen() {
        // En la conversación se ve lo que ya se contó ahí.
        let unseen = errands.filter { !$0.seen && (deskSight != .chat || $0.messageID != nil) }, ids = Set(unseen.map(\.id))
        guard !unseen.isEmpty, updateErrands({ list in for index in list.indices where ids.contains(list[index].id) { list[index].seen = true } }) else { return }
        withdrawErrandAlerts(unseen)
        if let shown = homeReplyState?.messageID, unseen.contains(where: { $0.messageID == shown }) { dismissHomeReply(shown) }
    }

    private func withdrawErrandAlerts(_ errands: [Errand]) {
        guard schedulesNotifications, !errands.isEmpty else { return }
        let ids = errands.map { FocusAlerts.errandPrefix + $0.id.uuidString }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    @discardableResult
    private func updateErrands(_ change: (inout [Errand]) -> Void) -> Bool {
        var next = errands
        change(&next)
        guard next != errands else { return true }
        guard FocusLocalStore.saveSync(next, forKey: .errands) else { return false }
        errands = next
        return true
    }

    private func stopErrandTask() {
        errandTask?.cancel()
        errandTask = nil
        errandInHand = nil
    }

    /// De vuelta en Focus: lo que esperaba señal, o salió con la app cerrada y iOS puede dejar para después, se intenta ya.
    func resumeErrands() {
        if errandInHand == nil || errandLeftAway { stopErrandTask() }
        errandTries = 0
        workOnErrands()
    }

    /// Hace lo que falte, de a uno: el servidor trabaja en un encargo a la vez. Llamarla de más no hace nada.
    func workOnErrands(now: Date = NovaResponder.referenceNow) {
        guard !errands.isEmpty else { return }
        collectErrandMail(now: now)
        updateErrands { Errands.refresh(&$0, now: now) }
        tellErrands(now: now)
        guard errandTask == nil, NovaAIConsent.granted, !sessionEnded, let token = errandToken, token != errandRejectedToken,
              let errand = Errands.next(errands), let attempt = errand.attempt else { return }
        let known = settings.novaMemoryEnabled ? Birthdays.context(for: errand.request, in: birthdayBook, now: now)
            + NovaMemoryStore.shared.contextForRequest(errand.request).filter { !FollowedTopics.isTopic(key: $0) } : []
        let request = NovaService.ErrandRequest(errand: errand, attempt: attempt, userMemories: known, accessToken: token,
                                                notifies: schedulesNotifications, now: now)
        let generation = accountGeneration, time = BackgroundTime("encargo")
        errandInHand = attempt.id
        errandLeftAway = UIApplication.shared.applicationState == .background
        errandTask = Task { [weak self] in
            defer { time.end() }
            guard let self else { return }
            let result: Result<Errand.Answer, Error>
            do { result = .success(try await self.fetchErrand(request)) } catch { result = .failure(error) }
            guard !Task.isCancelled, self.accountGeneration == generation else { return }
            self.errandTask = nil
            self.errandInHand = nil
            self.finishErrand(result, id: errand.id, attempt: attempt.id, token: token)
        }
    }

    /// Con qué cuenta se piden. Las pruebas de pantalla no entran a ninguna.
    private var errandToken: String? {
        #if DEBUG
        if HilantePresentationFixture.worksOnErrands { return "qa" }
        #endif
        return syncCredentials?.accessToken
    }

    /// El permiso dura una hora: si venció, se renueva y el mismo encargo sigue.
    private func fetchErrand(_ request: NovaService.ErrandRequest) async throws -> Errand.Answer {
        #if DEBUG
        if HilantePresentationFixture.worksOnErrands { return try await HilantePresentationFixture.errand(request) }
        #endif
        do { return try await errandTransport(request) } catch ErrandProblem.signIn where renewAccessToken != nil {
            guard let fresh = await renewAccessToken?(request.accessToken) else {
                throw syncCredentials == nil || sessionEnded ? ErrandProblem.signIn : .offline
            }
            var again = request
            again.accessToken = fresh
            return try await errandTransport(again)
        }
    }

    private func finishErrand(_ result: Result<Errand.Answer, Error>, id: UUID, attempt: UUID, token: String, now: Date = NovaResponder.referenceNow) {
        switch result {
        case .success(let answer):
            errandTries = 0
            errandsOffline = false
            guard receiveErrand(answer, for: id, attempt: attempt, now: now) else { return }
        case .failure(let error):
            let problem = error as? ErrandProblem ?? .offline
            errandsOffline = problem == .offline
            switch problem {
            // Espera a que entre otra vez a su cuenta.
            case .signIn: errandRejectedToken = token; return
            case .busy, .offline: waitForErrands(); return
            case .limit, .failed: guard updateErrands({ Errands.fail(problem, for: id, attempt: attempt, in: &$0, now: now) }) else { return }
            }
        }
        workOnErrands()
    }

    private func waitForErrands() {
        let pause = Self.errandPauses[min(errandTries, Self.errandPauses.count - 1)]
        errandTries += 1
        errandTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(pause))
            guard let self, !Task.isCancelled else { return }
            self.errandTask = nil
            self.workOnErrands()
        }
    }

    /// `false` si no se pudo guardar: no se insiste hasta volver a Focus.
    private func receiveErrand(_ answer: Errand.Answer, for id: UUID, attempt: UUID, announced: Bool = false, now: Date) -> Bool {
        var news: Errand?
        guard updateErrands({ news = Errands.receive(answer, for: id, attempt: attempt, in: &$0, now: now) }) else { return false }
        ErrandCourier.discardMail(for: attempt)
        tellErrands(now: now)
        guard let news, !news.seen else { return true }
        if [.errands, .chat].contains(deskSight) { markErrandsSeen() }
        // Con la conversación ocupada en otra cosa todavía no se contó: ahí también avisa. En la portada ya se ve.
        if deskSight == .desk || errands.contains(where: { $0.id == id && $0.seen }) {
            let said = Errands.alert(news)
            UIAccessibility.post(notification: .announcement, argument: "\(said.title). \(said.body)")
        } else if schedulesNotifications, !announced { announceErrand(news, Errands.alertTime(news, now: now, hours: aboutMe.hours(from: 9 * 60, to: 22 * 60))) }
        return true
    }

    /// Lo que llegó con Focus cerrado: el aviso ya salió.
    private func collectErrandMail(now: Date) {
        for errand in errands {
            guard let attempt = errand.attempt, attempt.id != errandInHand, let answer = ErrandCourier.mail(for: attempt.id) else { continue }
            _ = receiveErrand(answer, for: errand.id, attempt: attempt.id, announced: true, now: now)
        }
        ErrandCourier.tidy(keeping: Set(errands.compactMap(\.attempt?.id)))
    }

    /// Lo que trajo queda también en la conversación, con sus páginas, cuando ahí no hay nada esperando respuesta.
    func tellErrands(now: Date = NovaResponder.referenceNow) {
        guard !isNovaTyping, novaPendingProposal == nil, !chatAwaitsAnAnswer(now: now) else { return }
        let news = errands.filter { $0.outcome != nil && $0.messageID == nil }.sorted { ($0.answeredAt ?? now) < ($1.answeredAt ?? now) }
        guard !news.isEmpty else { return }
        let messages = news.map { NovaMessage(role: .nova, content: Errands.message($0, now: now), timestamp: now) }
        guard updateErrands({ list in
            for (errand, message) in zip(news, messages) { if let index = list.firstIndex(where: { $0.id == errand.id }) { list[index].messageID = message.id } }
        }) else { return }
        for message in messages { novaMessages.append(message) }
        persistNovaMessages()
    }

    #if DEBUG
    func previewErrands(_ list: [Errand]) { errands = list }

    /// Como queda al pasar los mensajes del día.
    func previewOutOfMessages(_ input: String, period: String = "daily", now: Date = Date()) {
        let back = Calendar.current.nextDate(after: now, matching: DateComponents(hour: 21, minute: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        failNova(NovaQuotaDetails(actionType: "nova_message", period: period, used: 10, limit: 10, resetAt: back.ISO8601Format()).displayMessage(now: now), input: input)
    }
    #endif

    /// Le pide al iPhone un momento con Focus cerrado: para volver a mirar lo que vigila, y una vez al día para lo que se
    /// repite: poner los días que vienen y que su aviso no diga siempre lo mismo. iOS decide cuándo.
    func scheduleErrandLook(now: Date = Date()) {
        let looks = [Errands.nextLook(errands), (repeatRules ?? []).isEmpty ? nil : now.addingTimeInterval(20 * 3_600)].compactMap { $0 }
        guard schedulesNotifications, let next = looks.min() else { return }
        let request = BGAppRefreshTaskRequest(identifier: ErrandCourier.lookIdentifier)
        request.earliestBeginDate = max(next, now.addingTimeInterval(15 * 60))
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Ese momento: unos 30 segundos.
    func lookAtErrandsAway() async {
        fillSeries()
        if !(repeatRules ?? []).isEmpty { resyncAllLocalNotifications() }
        workOnErrands()
        // Si iOS corta antes, el envío sigue solo y avisa al llegar.
        while errandTask != nil, errandInHand != nil, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(300)) }
        scheduleErrandLook()
    }

    /// Las que no quiso seguir: dijo que no, o borró lo que quedaba.
    var unwantedSeries: Set<UUID> {
        HilanteInitiativePlanner.declinedSeries(hilanteInitiatives).union(FocusLocalStore.load([UUID].self, forKey: .endedSeries) ?? [])
    }

    /// Lo que sabe de la persona. Con la memoria apagada, nada.
    var aboutMe: AboutMe { AboutMe(settings.novaMemoryEnabled ? NovaMemoryStore.shared.activeMemories : []) }

    /// Lo que se propuso sumar desde otra app: si allá ya se hizo, se movió o se desconectó, no se insiste.
    private func isStillPendingElsewhere(_ initiative: HilanteInitiative, calendar: Calendar) -> Bool {
        guard case .addConnected(_, let day, let time) = initiative.proposal else { return true }
        let id = String(initiative.id.dropFirst(HilanteInitiativePlanner.connectedPrefix.count))
        return connections.isStillPending(id, on: day, at: time, calendar: calendar)
    }

    /// Hoy y mañana: el saludo de la noche adelanta lo que viene y una costumbre se puede proponer para el día siguiente.
    private func eventsOfTwoDays(from now: Date, calendar: Calendar) -> [FocusEvent] {
        let agenda = eventsFor(date: now)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: now).map { eventsFor(date: $0) } ?? []
        return agenda + nextDay.filter { day in !agenda.contains { $0.id == day.id } }
    }

    /// Lo que queda de hoy y vuelve a venir igual.
    private func comingBack(in events: [FocusEvent], now: Date, calendar: Calendar) -> Set<UUID> {
        Set(events.filter {
            $0.startTime > now && $0.effectiveSource == .local && $0.isReminder != true && calendar.isDate($0.startTime, inSameDayAs: now) && comesBack($0, calendar: calendar)
        }.map(\.id))
    }

    /// Todo lo que Focus ve para proponer o contar ahora y que todavía no ha dicho.
    private func initiativeCandidates(events twoDays: [FocusEvent], endingSeries: [DailySeries], about: AboutMe, now: Date, calendar: Calendar) -> [HilanteInitiative] {
        let known = Set(hilanteInitiatives.map(\.id)).union(HilanteInitiativePlanner.declinedTheNightBefore(hilanteInitiatives))
        let mode = mode(on: now, calendar: calendar)
        // Ya le dije que durmió poco y decidió: el resto del día se propone como siempre.
        let rest = known.contains(LighterDay.id(now)) ? nil : self.rest
        let week = goalProgress(about: about, now: now, calendar: calendar)
        return HilanteInitiativePlanner.candidates(
            tasks: mode?.hidesTasks == true ? [] : tasksWithoutPlace, events: twoDays, now: now, calendar: calendar, canRemind: canRemind, name: personName,
            habits: settings.habitProposalsOn ? learnedHabits(now: now, calendar: calendar) : [],
            lead: HilanteInitiativePlanner.lead(usual: usualReminderLead(now: now, calendar: calendar)),
            endingSeries: endingSeries, about: about,
            connected: connections.justRead(now: now),
            goal: rest?.isShort == true ? nil : nextGoalStep(about: about, now: now, calendar: calendar),
            goalRecap: Goals.recap(week, usesHealth: usesHealth(week), now: now, calendar: calendar),
            study: nextStudyStep(about: about, now: now, calendar: calendar), rest: rest,
            standardAlerts: settings.eventAlerts.offsets, repeating: comingBack(in: twoDays, now: now, calendar: calendar),
            // Lo que se aceptó no cuenta: si vuelve, vale ofrecerlo.
            saidLately: Set(hilanteInitiatives.filter { $0.status != .accepted && now.timeIntervalSince($0.createdAt) < 7 * 86_400 }.map(\.subject)),
            declinedReminders: Set(hilanteInitiatives.compactMap(\.declinedReminder))
        ).filter { !known.contains($0.id) && mode?.silences($0.kind) != true }
    }

    /// Lo que hay para decidir en la pestaña Focus: lo que ya propuso y lo demás que ve ahora. Mirarlo no
    /// escribe nada en la conversación. Lo que ya va en `plan`, el día armado que se ofrece al lado, no se pregunta aparte.
    func deskProposals(besides plan: DayPlan? = nil, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> [HilanteInitiative] {
        guard hilanteInitiativeEnabled, novaPendingProposal == nil else { return [] }
        let endingSeries = DailySeries.ending(in: events, now: now, calendar: calendar).filter { !unwantedSeries.contains($0.last.id) }
        let found = initiativeCandidates(events: eventsOfTwoDays(from: now, calendar: calendar), endingSeries: endingSeries, about: aboutMe, now: now, calendar: calendar)
        let mode = mode(on: now, calendar: calendar)
        let waiting = hilanteInitiatives.filter { $0.status == .pending && mode?.silences($0.kind) != true }
        let loose = (waiting + found.filter { $0.proposal != nil }).filter { $0.kind != .dayPlan && plan.map($0.isPart) != true && !isSettled($0, calendar: calendar) }
        return Array(loose.prefix(FocusDesk.decisionLimit))
    }

    /// Lo que Hoy ofrece en un día sin agenda: lo primero que haya para decidir o, si no hay nada, una tarea para avanzar.
    func quietDayProposals(besides plan: DayPlan? = nil, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> [HilanteInitiative] {
        let waiting = deskProposals(besides: plan, now: now, calendar: calendar).filter { $0.isAbout(now, events: events, calendar: calendar) }
        guard waiting.isEmpty, hilanteInitiativeEnabled, novaPendingProposal == nil, mode(on: now, calendar: calendar) == nil else { return waiting }
        return [QuietDay.idea(tasks: tasksWithoutPlace, events: agendaWithSystemEvents, about: aboutMe, seen: hilanteInitiatives, now: now, calendar: calendar)]
            .compactMap { $0 }.filter { !isSettled($0, calendar: calendar) }
    }

    /// Acepta o descarta una de esas, también si aún no estaba en la conversación.
    @discardableResult
    func decide(_ initiative: HilanteInitiative, accepting: Bool, at slot: DateInterval? = nil, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> Bool {
        if !hilanteInitiatives.contains(where: { $0.id == initiative.id }) { hilanteInitiatives.insert(initiative, at: 0) }
        if accepting { return acceptHilanteInitiative(initiative.id, at: slot, now: now, calendar: calendar) }
        dismissHilanteInitiative(initiative.id, now: now)
        keepUndo("Propuesta descartada", accepted: AcceptedProposal(id: initiative.id))
        return true
    }

    func refreshHilanteInitiatives(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) {
        guard hilanteInitiativeEnabled, !isNovaTyping, novaPendingProposal == nil else { return }
        let twoDays = eventsOfTwoDays(from: now, calendar: calendar)
        let endingSeries = DailySeries.ending(in: events, now: now, calendar: calendar).filter { !unwantedSeries.contains($0.last.id) }
        let about = aboutMe
        var changed = false
        for index in hilanteInitiatives.indices where hilanteInitiatives[index].status == .pending {
            var possible = true
            if hilanteInitiatives[index].kind == .eventReminder { possible = canRemind }
            if !isStillPendingElsewhere(hilanteInitiatives[index], calendar: calendar) { possible = false }
            if mode(on: now, calendar: calendar)?.silences(hilanteInitiatives[index].kind) == true { possible = false }
            guard !possible || !HilanteInitiativePlanner.isStillValid(
                hilanteInitiatives[index], tasks: tasks, events: twoDays, now: now, calendar: calendar, endingSeries: endingSeries,
                standardAlerts: settings.eventAlerts.offsets
            ) else { continue }
            hilanteInitiatives[index].status = .expired
            hilanteInitiatives[index].resolvedAt = now
            if let messageID = hilanteInitiatives[index].messageID, homeReplyState?.messageID == messageID {
                dismissHomeReply(messageID)
            }
            changed = true
        }
        let kept = hilanteInitiatives.filter { now.timeIntervalSince($0.createdAt) < HilanteInitiativePlanner.retention || isStillDeclined($0, now: now) }
        if kept.count != hilanteInitiatives.count { hilanteInitiatives = kept; changed = true }

        var fresh: [HilanteInitiative] = []
        let lastWritten = hilanteInitiatives.map(\.createdAt).max()
        // Al abrir la app, lo de las otras apps llega un segundo después: escribir antes le quitaba el turno.
        if lastWritten.map({ now.timeIntervalSince($0) >= HilanteInitiativePlanner.proposalSpacing }) ?? true,
           !chatAwaitsAnAnswer(now: now), !connections.isCatchingUp() {
            let candidates = initiativeCandidates(events: twoDays, endingSeries: endingSeries, about: about, now: now, calendar: calendar)
            if let note = candidates.first(where: { $0.proposal == nil }) { fresh.append(note) }
            let proposalsToday = hilanteInitiatives.filter {
                $0.proposal != nil && calendar.isDate($0.createdAt, inSameDayAs: now)
            }.count
            // El día armado va antes que las sueltas, que son partes suyas. Después, la que es de hoy: también se ve en Hoy. Una
            // para mañana dejaría a Hoy sin la suya.
            let plan = offeredDayPlan(now: now, calendar: calendar), whole = plan.map { planInitiative($0, now: now, calendar: calendar) }
            let proposals = [whole].compactMap { $0 }.filter { whole in !hilanteInitiatives.contains { $0.id == whole.id } }
                + candidates.filter { $0.proposal != nil && plan.map($0.isPart) != true && !isSettled($0, calendar: calendar) }
            if !hilanteInitiatives.contains(where: { $0.status == .pending }),
               proposalsToday < HilanteInitiativePlanner.dailyProposalLimit,
               let proposal = proposals.first(where: { $0.isAbout(now, events: events, calendar: calendar) }) ?? proposals.first {
                fresh.append(proposal)
            }
        }
        for var initiative in fresh {
            let message = NovaMessage(role: .nova, content: initiative.message, timestamp: now)
            initiative.messageID = message.id
            hilanteInitiatives.insert(initiative, at: 0)
            novaMessages.append(message)
            changed = true
        }
        guard changed else { return }
        persistHilanteInitiatives()
        if !fresh.isEmpty { persistNovaMessages() }
    }

    #if DEBUG
    /// QA (`--ui-testing --habit-preview`): tres semanas de dos costumbres,
    /// una para más tarde hoy y otra para mañana temprano, de modo que la
    /// propuesta se pueda ver sin esperar tres semanas.
    static func habitPreviewEvents(now: Date, calendar: Calendar = .current) -> [FocusEvent] {
        let today = calendar.startOfDay(for: now)
        let laterHour = min(calendar.component(.hour, from: now) + 2, 23)
        var result: [FocusEvent] = []
        for week in 1...3 {
            guard let sameDay = calendar.date(byAdding: .day, value: -7 * week, to: today),
                  let dayAfter = calendar.date(byAdding: .day, value: 1 - 7 * week, to: today),
                  let training = calendar.date(bySettingHour: laterHour, minute: 0, second: 0, of: sameDay),
                  let walk = calendar.date(bySettingHour: 7, minute: 30, second: 0, of: dayAfter) else { continue }
            // Hechas, para que no aparezcan en Hoy como avisos pendientes.
            result.append(FocusEvent(title: "Entrenar", startTime: training, endTime: training.addingTimeInterval(3600),
                                     section: .entrenamiento, status: .done, reminderOffsets: [60]))
            result.append(FocusEvent(title: "Sacar al perro", startTime: walk, endTime: walk.addingTimeInterval(300),
                                     section: .reminder, status: .done, isReminder: true, reminderOffsets: [0]))
        }
        return result.sorted { $0.startTime < $1.startTime }
    }
    #endif

    /// Lo que la persona repite cada semana, deducido de su propia agenda en
    /// este iPhone. No se guarda aparte ni se envía a ningún lado.
    func learnedHabits(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> [PersonalHabits.Weekly] {
        PersonalHabits.weekly(events: events, now: now, calendar: calendar)
    }

    /// Minutos de anticipación con que suele pedir sus avisos, si se sabe.
    func usualReminderLead(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> Int? {
        PersonalHabits.usualReminderLead(events: events, now: now, calendar: calendar)
    }

    /// Si un aviso puesto ahora va a llegar.
    private var canRemind: Bool { settings.notificationsEnabled && settings.remindersEnabled && !notificationsDenied }

    /// Aplica la propuesta con las mismas operaciones que usa la app a mano. Con `slot`, a la hora que
    /// eligió la persona, aunque a esa hora ya tenga algo. `written`: dijo que sí escribiendo, y espera que le contesten.
    @discardableResult
    func acceptHilanteInitiative(_ id: String, at slot: DateInterval? = nil, written: Bool = false, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> Bool {
        guard let index = hilanteInitiatives.firstIndex(where: { $0.id == id && $0.status == .pending }),
              var proposal = hilanteInitiatives[index].proposal else { return false }
        func finish(_ status: HilanteInitiative.Status, reply: String, labels: [String] = [], done: String? = nil) {
            hilanteInitiatives[index].status = status
            hilanteInitiatives[index].resolvedAt = now
            persistHilanteInitiatives()
            appendNovaReply(reply, actionLabels: labels, isShownInHoy: written, done: done.map { "\(AssistantBrand.displayName) \($0)" })
        }
        func offerUndo(_ text: String, _ change: AcceptedProposal) { keepUndo(text, fromAssistant: true, accepted: change) }
        if let slot {
            switch proposal {
            case .scheduleTask(let taskID, _, _): proposal = .scheduleTask(taskID: taskID, start: slot.start, end: slot.end)
            case .addHabit(let title, _, let end, let section, let isReminder, let offsets):
                proposal = .addHabit(title: title, start: slot.start, end: end == nil ? nil : slot.end, section: section, isReminder: isReminder, reminderOffsets: offsets)
            default: break
            }
            hilanteInitiatives[index].proposal = proposal
        }
        let nextDay = calendar.date(byAdding: .day, value: 1, to: now).map { eventsFor(date: $0) } ?? []
        let applies = slot.map { $0.start > now } ?? (isStillPendingElsewhere(hilanteInitiatives[index], calendar: calendar) && HilanteInitiativePlanner.isStillValid(
            hilanteInitiatives[index], tasks: tasks, events: eventsFor(date: now) + nextDay, now: now, calendar: calendar,
            endingSeries: DailySeries.ending(in: events, now: now, calendar: calendar), standardAlerts: settings.eventAlerts.offsets
        ))
        guard applies else {
            finish(.expired, reply: "Esa propuesta ya no aplica porque algo cambió. Te escribo si veo otra oportunidad.")
            return false
        }
        switch proposal {
        case .scheduleTask(let taskID, let start, let end):
            let before = tasks.filter { $0.id == taskID }
            guard let task = schedule(taskID, from: start, to: end) else { return false }
            let from = HilanteInitiativePlanner.clock(start, calendar), to = HilanteInitiativePlanner.clock(end, calendar)
            let day = FocusStarterPlanner.dayName(start, now: now, calendar: calendar)
            finish(.accepted, reply: "Listo. «\(task.title)» quedó \(day) de \(from) a \(to).", labels: ["\(task.title) · \(day) \(from)"], done: "te lo agendó")
            offerUndo("Agendé «\(task.title)»", AcceptedProposal(id: id, createdEvents: [task.linkedEventId].compactMap { $0 }, tasks: before))
        case .moveTasks(let taskIDs, let day):
            var moved: [String] = [], before: [FocusTask] = []
            for taskID in taskIDs {
                guard let original = tasks.first(where: { $0.id == taskID }), !original.done else { continue }
                var task = original
                task.move(to: day, calendar: calendar)
                if updateTask(task) { moved.append(task.title); before.append(original) }
            }
            guard !moved.isEmpty else { return false }
            let target = calendar.isDate(day, inSameDayAs: now) ? "hoy" : "mañana"
            finish(.accepted,
                   reply: moved.count == 1 ? "Listo. Pasé 1 tarea a \(target)." : "Listo. Pasé \(moved.count) tareas a \(target).",
                   labels: moved.map { "\($0) · \(target)" }, done: moved.count == 1 ? "te la pasó a \(target)" : "te las pasó a \(target)")
            offerUndo(moved.count == 1 ? "Pasé «\(moved[0])» a \(target)" : "Pasé \(moved.count) tareas a \(target)", AcceptedProposal(id: id, tasks: before))
        case .remind(let eventID, let minutes), .remindAlways(let eventID, let minutes):
            guard let original = events.first(where: { $0.id == eventID }) else { return false }
            let offsets = settings.eventAlerts == .onRequest ? [minutes] : [minutes, 0]
            var event = original, always: SeriesChange?
            event.reminderOffsets = offsets
            event.reminderNotes = nil
            if case .remindAlways = proposal {
                always = alertAlways(eventID, offsets: offsets, now: now, calendar: calendar)
                guard always != nil else { return false }
            } else {
                guard updateEvent(event) else { return false }
            }
            let at = HilanteInitiativePlanner.clock(event.startTime.addingTimeInterval(TimeInterval(-minutes * 60)), calendar)
            finish(.accepted,
                   reply: canRemind ? "Listo. Te aviso a las \(at), \(HilanteInitiativePlanner.span(minutes)) antes de «\(event.title)»\(always == nil ? "" : ", y lo mismo cada vez que se repita")."
                       : alertSentence(for: [event], now: now) ?? Self.cannotAlert,
                   labels: canRemind ? ["\(event.title) · aviso \(at)"] : [], done: canRemind ? "te va a avisar" : nil)
            if canRemind { alertPromise = novaMessages.last.map { ($0.id, $0.content, [event.id]) } }
            keepUndo("Aviso puesto para «\(event.title)»", series: always, fromAssistant: true, accepted: AcceptedProposal(id: id, events: always == nil ? [original] : []))
        case .addHabit(let title, let start, let end, let section, let isReminder, let offsets):
            // Sin duración conocida queda como algo puntual, guardado igual que
            // cuando lo crea la conversación: con cinco minutos de relleno.
            let event = FocusEvent(title: title, startTime: start, endTime: end ?? start.addingTimeInterval(5 * 60),
                                   section: section, isReminder: isReminder ? true : nil,
                                   inferredDuration: end == nil && !isReminder ? true : nil,
                                   reminderOffsets: offsets.isEmpty ? nil : offsets)
            guard addEvent(event) else { return false }
            let day = FocusStarterPlanner.dayName(start, now: now, calendar: calendar)
            let at = HilanteInitiativePlanner.clock(start, calendar)
            finish(.accepted, reply: "Listo. «\(title)» quedó \(day) a las \(at).", labels: ["\(title) · \(day) \(at)"], done: "te lo agendó")
            offerUndo("Agendé «\(title)»", AcceptedProposal(id: id, createdEvents: [event.id]))
        case .addConnected(let title, let day, let time):
            let task = FocusTask(title: title, dueDate: calendar.startOfDay(for: day), dueTime: time)
            guard addTask(task) else { return false }
            let when = time.map { "hoy a las \(HilanteInitiativePlanner.clock($0, calendar))" } ?? "hoy"
            finish(.accepted, reply: "Listo. «\(title)» quedó en tus tareas para \(when).", labels: ["\(title) · \(when)"], done: "te lo anotó")
            offerUndo("Sumé «\(title)» a tus tareas", AcceptedProposal(id: id, createdTasks: [task.id]))
        case .arrange(let blocks, let considered):
            let plan = revised(blocks, now: now, calendar: calendar), before = planBook
            guard !plan.added.isEmpty else {
                finish(.expired, reply: "Ya no me caben esas horas: tu día cambió. Si quieres, dime y lo armo de nuevo.")
                return false
            }
            guard let change = arrange(plan, answering: id, calendar: calendar) else { return false }
            settle(plan, considered: considered, calendar: calendar)
            finish(.accepted, reply: planReceipt(plan, offered: blocks, calendar: calendar), labels: plan.added.map { item in
                "\(item.title) · \(FocusStarterPlanner.dayName(item.slot.start, now: now, calendar: calendar)) \(HilanteInitiativePlanner.clock(item.slot.start, calendar))"
            }, done: "te armó \(plan.stretch(calendar))")
            keepUndo(plan.done(calendar), plans: before, fromAssistant: true, accepted: change)
        case .extendSeries(let lastID):
            guard let series = DailySeries.ending(in: events, now: now, calendar: calendar).first(where: { $0.last.id == lastID }),
                  let change = continueSeries(series, now: now) else { return false }
            let last = series.last
            finish(.accepted, reply: "Listo. «\(last.title)» de las \(HilanteInitiativePlanner.clock(last.startTime, calendar)) sigue \(series.weekdaysOnly ? "de lunes a viernes" : "todos los días"), hasta que me digas que pare.", labels: ["\(last.title) · sin término"])
            keepUndo("«\(last.title)» sigue sin término", series: change)
        }
        HapticManager.shared.success()
        return true
    }

    /// Qué quedó y, si algo no quedó como se ofreció, cuál y por qué.
    private func planReceipt(_ plan: DayPlan, offered blocks: [PlannedBlock], calendar: Calendar) -> String {
        let placed = Dictionary(plan.added.map { ($0.id, $0.slot.start) }, uniquingKeysWith: { first, _ in first })
        let moved = blocks.filter { block in placed[block.item].map { $0 != block.start } ?? false }, left = blocks.filter { placed[$0.item] == nil }
        func names(_ list: [PlannedBlock]) -> String { ListFormatter.localizedString(byJoining: list.map { "«\($0.title)»" }) }
        var text = "Listo. \(plan.done(calendar))."
        if !moved.isEmpty { text += " Cambié de hora \(names(moved)): \(moved.count == 1 ? "la suya ya no estaba libre" : "las suyas ya no estaban libres")." }
        if !left.isEmpty { text += " No puse \(names(left)): ya no \(left.count == 1 ? "cabía o ya la habías resuelto" : "cabían o ya las habías resuelto")." }
        return text
    }

    func dismissHilanteInitiative(_ id: String, reply: String? = nil, now: Date = NovaResponder.referenceNow) {
        guard let index = hilanteInitiatives.firstIndex(where: { $0.id == id && $0.status == .pending }) else { return }
        // «No» al plan entero, dicho en la conversación: lo mismo que en su tarjeta.
        if case .arrange(let blocks, let considered) = hilanteInitiatives[index].proposal {
            settle(revised(blocks, now: now, calendar: .current), considered: considered, isDeclined: true, calendar: .current)
        }
        hilanteInitiatives[index].status = .dismissed
        hilanteInitiatives[index].resolvedAt = now
        persistHilanteInitiatives()
        if let messageID = hilanteInitiatives[index].messageID, homeReplyState?.messageID == messageID {
            dismissHomeReply(messageID)
        }
        if let reply { appendNovaReply(reply) }
        HapticManager.shared.tick()
    }

    /// Dijo que no a que le avisen antes de algo que sigue en su agenda: se recuerda mientras siga, para no volver a preguntarlo.
    private func isStillDeclined(_ initiative: HilanteInitiative, now: Date) -> Bool {
        guard let name = initiative.declinedReminder else { return false }
        return events.contains { $0.startTime > now && $0.effectiveSource == .local && PersonalHabits.normalized($0.title) == name }
    }

    private func persistHilanteInitiatives() {
        FocusLocalStore.save(hilanteInitiatives, forKey: .hilanteInitiatives)
    }

    // MARK: - Nova — backend actions

    /// Resultado de aplicar `[BackendAction]` al store. La UI usa esto para
    /// mostrar resúmenes claros ("Evento creado", "Tarea actualizada", etc.)
    /// y para saber a qué pantalla saltar.
    struct NovaApplyOutcome {
        /// True cuando se ejecutó al menos una mutación real (excluye
        /// `remember` que es transparente). Si es false, el caller debe
        /// mostrar solo el `reply` textual del backend.
        var didMutate: Bool = false
        /// Resumen humano de la última mutación, listo para inline response.
        var summary: String? = nil
        /// Detalle multilínea con bullets de TODOS los items creados (cuando
        /// hubo más de uno). Se rinde en `InlineNovaResponse.details`.
        var details: String? = nil
        /// Acciones ignoradas/strippadas — para diagnóstico en logs.
        var ignored: [String] = []
        /// Un cambio ya guardado en este iPhone.
        enum Change {
            case event(FocusEvent)
            case series(first: FocusEvent, rule: RepeatRule)
            case task(FocusTask)
            case memory(String)
            /// Algo que ya existía, y qué se le hizo.
            case other(String, How = .other)
            enum How { case changed, removed, marked, other }
        }
        /// Todo lo guardado en esta tanda, en el orden en que se pidió.
        var changes: [Change] = []
        /// Lo que ya existía y no se repitió, contado en palabras.
        var repeated: [String] = []
        /// Lo que quedó fuera y por qué, contado en palabras.
        var leftOut: [String] = []
        /// Lo que Focus se fue a averiguar, o dejó de hacer, contado en palabras.
        var errands: [String] = []
        /// Lo que cambió de hora o de aviso: el recibo dice cuándo va a avisar.
        var alerting: [FocusEvent] = []
        /// ID del evento creado o editado en esta tanda (si aplica). Para
        /// que el caller pueda saltar a Calendario / abrir detail.
        var primaryEventId: UUID? = nil
        /// ID de la tarea creada o editada en esta tanda (si aplica).
        var primaryTaskId: UUID? = nil
        /// Si la acción primaria fue un recordatorio puntual.
        var primaryIsReminder: Bool = false
        /// Items creados en esta tanda, para componer resumen multi-action
        /// uniforme al final ("Listo. Te dejé 3 bloques para hoy: …").
        var createdEvents: [FocusEvent] = []
        var createdTasks: [FocusTask] = []
    }

    /// Aplica una secuencia de `BackendAction` al store. Cada mutación
    /// pasa por los métodos existentes (`addEvent`, `updateEvent`, ...)
    /// que ya sincronizan con Supabase. Diseñado para correr en main actor
    /// (este store ya es @MainActor).
    ///
    /// Reglas:
    /// - `add_recurring_event` se expande localmente a N `addEvent` (1..count).
    /// - Lo que no se puede guardar queda en `leftOut`, contado en palabras, y
    ///   lo demás se guarda igual.
    /// - Una edición o un borrado sobre algo que ya no existe, o que lo dejaría
    ///   inválido, detiene la tanda antes de la primera escritura.
    func applyBackendActions(
        _ received: [BackendAction],
        userText: String,
        actionIDs receivedIDs: [String] = [],
        reviewedTiming: Bool = false
    ) -> NovaApplyOutcome {
        var outcome = NovaApplyOutcome()
        let validation = NovaActionValidator.validate(actions: received, userText: userText)
        outcome.leftOut = [validation.leftOut ?? validation.suggestedQuestion].compactMap { $0 }
        guard !validation.shouldAsk else {
            outcome.ignored = ["invalid_batch"]
            return outcome
        }
        // Con quién habla se sabe antes de olvidarlo: «mi ex» también es «Pía».
        let leaving = LeavesAll(userText).flatMap(known)
        // Cada acción conserva su identificador aunque otra haya quedado fuera.
        let actions = validation.safeActions
        let actionIDs = receivedIDs.count == received.count ? validation.safeIndices.map { receivedIDs[$0] } : []
        // Validate all references before the first mutation, so a stale proposal
        // cannot leave half an edit/delete batch applied.
        for (index, action) in actions.enumerated() {
            if actionIDs.indices.contains(index), novaAppliedActionIDs.contains(actionIDs[index]) { continue }
            switch action {
            case .editEvent(let raw, _), .deleteEvent(let raw), .editSeries(let raw, _, _), .deleteSeries(let raw, _), .completeEvent(let raw, _):
                guard var event = assistantEvent(parseEventId(raw)) else {
                    outcome.ignored = ["event_not_found"]
                    return outcome
                }
                var isValid = true
                if case .editEvent(_, let updates) = action { isValid = applyUpdates(updates, to: &event) }
                if case .editSeries(_, let updates, let change) = action { isValid = applyUpdates(updates, change, to: &event) }
                guard isValid else {
                    outcome.ignored = ["invalid_event_update"]
                    return outcome
                }
            case .toggleTask(let raw), .deleteTask(let raw), .completeTask(let raw, _), .editTask(let raw, _):
                guard let id = parseEventId(raw), var task = tasks.first(where: { $0.id == id }) else {
                    outcome.ignored = ["task_not_found"]
                    return outcome
                }
                if case .editTask(_, let updates) = action, !applyTaskUpdates(updates, to: &task) {
                    outcome.ignored = ["invalid_task_update"]
                    return outcome
                }
            default: break
            }
        }

        // Cuántas CREACIONES trae el batch. Con 2+ eventos en un mismo
        // mensaje, el detalle trailing extraído del userText completo
        // pertenece a UN solo segmento — sin este flag se filtraba como
        // subtitle/aviso de TODOS los eventos del lote (mismo bug que el
        // path local ya guarda con isMultiIntent).
        let creationCount = actions.reduce(0) { count, action in
            switch action {
            case .addEvent, .addRecurringEvent: return count + 1
            default: return count
            }
        }
        let isMultiEventBatch = creationCount > 1
        // Lo que borra o completa, tal como estaba: se puede deshacer igual que hecho a mano.
        var removed: [FocusEvent] = [], changedTasks: [FocusTask] = [], deletedNames: [String] = [], completedNames: [String] = [], reopenedNames: [String] = []
        var followed: [String] = [], birthdays: [Birthday] = [], taken: [String] = []
        var series: SeriesChange?, changedSeries: [String] = [], endedSeries: [String] = []

        actionLoop: for (index, action) in actions.enumerated() {
            let receipt = actionIDs.indices.contains(index) ? actionIDs[index] : nil
            if let receipt, novaAppliedActionIDs.contains(receipt) {
                outcome.summary = outcome.summary ?? "Esos cambios ya estaban aplicados."
                continue
            }
            // Entity and recurring-series writes commit the receipt in the same
            // atomic snapshot as their complete data and outbox mutations.
            switch action {
            case .addEvent, .addRecurringEvent, .editEvent, .deleteEvent, .editSeries, .deleteSeries, .completeEvent, .addTask, .editTask, .completeTask, .toggleTask, .deleteTask:
                currentNovaActionID = receipt
            default: currentNovaActionID = nil
            }
            defer { currentNovaActionID = nil }
            let ignoredBefore = outcome.ignored.count
            switch action {
            case .addEvent(let payload):
                // Gate: si el usuario NO mencionó hora alguna en su texto
                // ("fútbol hoy", "estudiar mañana", "comprar pan"), no
                // creamos evento horario aunque el backend nos lo pida.
                // El modelo IA suele inventar una hora (típicamente 9 AM
                // o el horario "razonable" del verbo). En el spec del
                // producto, sin hora explícita = tarea/pendiente.
                if payload.timeString == nil || payload.timeString?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
                    if !FocusConfig.tasksEnabled {
                        // SOLO-EVENTOS (fix 2026-08-10): degradar a tarea acá
                        // era mentira — `addTask` es no-op con el flag off y
                        // el summary decía "Tarea agregada" sin que existiera
                        // en ninguna superficie. Dejamos pending para que el
                        // follow-up con hora cree el evento; la respuesta
                        // visible la pone el reply del backend (su prompt
                        // SOLO-EVENTOS ya pide la hora en estos casos).
                        let cleaned = NovaActionNormalizer.cleanTitle(payload.title)
                        if !cleaned.isEmpty {
                            setPendingClarification(PendingClarification(
                                originalInput: userText,
                                kind: .event,
                                proposedTitle: cleaned,
                                proposedDate: NovaTimeFormatter.parseISODate(payload.dateString),
                                proposedSection: NovaResponder.guessSection(for: userText),
                                wantsReminder: false,
                                missingFields: [.time],
                                questionAsked: "¿A qué hora lo agendo?",
                                source: .novaChat
                            ))
                        }
                        outcome.ignored.append("add_event(no_time_tasks_disabled)")
                    } else if let task = makeTaskFromTimelessEventPayload(payload) {
                        if tasks.contains(where: { !$0.done && NovaResponder.normalizeForFuzzy($0.title) == NovaResponder.normalizeForFuzzy(task.title) && $0.dueDate == task.dueDate }) {
                            outcome.repeated.append("Ya tenías «\(task.title)» en tus tareas.")
                            outcome.ignored.append("add_event(duplicate_task)")
                            continue
                        }
                        guard addTask(task) else {
                            outcome.ignored.append("persistence_failed")
                            break actionLoop
                        }
                        outcome.didMutate = true
                        outcome.changes.append(.task(task))
                        outcome.primaryTaskId = task.id
                        outcome.createdTasks.append(task)
                        updateNovaContext(
                            from: userText,
                            title: task.title,
                            date: task.dueDate,
                            kind: .task,
                            taskId: task.id
                        )
                    } else {
                        outcome.ignored.append("add_event(no_time_to_task_invalid)")
                    }
                } else if var event = makeEvent(from: payload, userText: userText, isMultiEventBatch: isMultiEventBatch, reviewedTiming: reviewedTiming) {
                    let back = asItWas(event), task = back == nil ? pendingTask(for: event) : nil
                    if let back { event = back } else { event.linkedTaskIds = task.map { [$0.id] } ?? [] }
                    // Anti-duplicado en el path del backend. El local path
                    // ya tenía esta defensa; ahora la centralizamos también
                    // acá para casos donde el backend genere la acción
                    // (retry, doble tap, sesión recuperada).
                    if NovaActionNormalizer.isLikelyDuplicate(
                        title: event.title,
                        startTime: event.startTime,
                        existingEvents: events
                    ) {
                        outcome.repeated.append("Ya tenías «\(event.title)» \(momentLabel(event.startTime)): no lo repetí.")
                        outcome.ignored.append("add_event(duplicate)")
                    } else {
                        // Uno del calendario del iPhone solo se había dejado de mostrar.
                        guard event.effectiveSource == .local ? addEvent(event) : restoreSystemEvent(event) else {
                            outcome.ignored.append("persistence_failed")
                            break actionLoop
                        }
                        if let task { give(task, itsPlaceIn: event) }
                        outcome.didMutate = true
                        outcome.changes.append(.event(event))
                        outcome.primaryEventId = event.id
                        outcome.primaryIsReminder = event.isReminder == true
                        outcome.createdEvents.append(event)
                        outcome.alerting.append(event)
                        updateNovaContext(
                            from: userText,
                            title: event.title,
                            date: event.startTime,
                            location: event.location,
                            section: event.section,
                            kind: .event,
                            eventId: event.id
                        )
                    }
                } else {
                    outcome.ignored.append("add_event(invalid)")
                    outcome.leftOut.append("«\(payload.title)» quedó fuera: no me quedó clara la hora. Dímelo de nuevo.")
                }

            case .addRecurringEvent(let payload, let recurrence):
                let series = seriesAsItWas(payload, recurrence)
                    ?? startRecurringEvent(payload: payload, recurrence: recurrence, userText: userText, isMultiEventBatch: isMultiEventBatch, reviewedTiming: reviewedTiming)
                if case .failed = series {
                    guard localSaveError == nil else {
                        outcome.ignored.append("persistence_failed")
                        break actionLoop
                    }
                    outcome.ignored.append("invalid_recurrence")
                    outcome.leftOut.append("«\(payload.title)» quedó fuera: no me quedó claro cada cuánto se repite. Dímelo de nuevo.")
                    continue
                }
                if case .started(let rule, let added, _) = series, let first = nextInSeries(rule) ?? added.first {
                    outcome.didMutate = true
                    outcome.changes.append(added.count == 1 && rule.until != nil ? .event(first) : .series(first: first, rule: rule))
                    outcome.primaryEventId = first.id
                    outcome.createdEvents.append(contentsOf: added)
                    outcome.alerting.append(contentsOf: added.isEmpty ? [first] : added)
                    updateNovaContext(
                        from: userText,
                        title: payload.title,
                        date: first.startTime,
                        section: first.section,
                        kind: .event,
                        eventId: first.id
                    )
                } else {
                    outcome.repeated.append("Ya tenías «\(payload.title)» en tu agenda esos días.")
                }

            case .editEvent(let idString, let updates):
                guard var event = assistantEvent(parseEventId(idString)) else {
                    outcome.ignored.append("edit_event(id_not_found)")
                    outcome.leftOut.append("Un cambio quedó fuera: ese evento ya no está en tu agenda.")
                    continue
                }
                let previousStart = event.startTime, outside = event.outsideName
                guard applyUpdates(updates, to: &event) else {
                    outcome.ignored.append("edit_event(invalid_time)")
                    break actionLoop
                }
                guard updateEvent(event) else {
                    outcome.ignored.append("persistence_failed")
                    break actionLoop
                }
                outcome.didMutate = true
                // Con la hora nueva y la anterior en el recibo, «¿para cuándo quedó?»
                // y «déjala como estaba» se entienden en el mensaje siguiente.
                outcome.changes.append(.other(event.startTime == previousStart ? "Actualicé «\(event.title)»."
                    : "Actualicé «\(event.title)»: \(momentLabel(event.startTime)) (antes, \(momentLabel(previousStart))).", .changed))
                if event.startTime != previousStart || updates.reminderOffsets != nil || updates.alarm != nil { outcome.alerting.append(event) }
                let note = outside.map { "El cambio queda en Focus: en \($0) sigue como estaba." }
                if let note, !outcome.leftOut.contains(note) { outcome.leftOut.append(note) }
                outcome.primaryEventId = event.id
                updateNovaContext(
                    from: userText,
                    title: event.title,
                    date: event.startTime,
                    location: event.location,
                    section: event.section,
                    kind: .event,
                    eventId: event.id
                )

            case .editSeries(let idString, let updates, let change):
                guard let found = assistantEvent(parseEventId(idString)) else {
                    outcome.ignored.append("edit_series(id_not_found)")
                    outcome.leftOut.append("Un cambio quedó fuera: eso ya no está en tu agenda.")
                    continue
                }
                guard let rule = repeatRule(of: found) else {
                    // «Que sea todos los días»: lo que estaba una sola vez empieza a repetirse.
                    var event = found
                    guard found.effectiveSource == .local, let every = change.recurrence, applyUpdates(updates, change, to: &event), let rule = every.rule(from: event.startTime) else {
                        outcome.ignored.append("edit_series(no_rule)")
                        outcome.leftOut.append(found.outsideName.map { "«\(found.title)» viene de \($0): ahí se cambia cada cuánto se repite." } ?? "No me quedó claro cada cuánto se repite «\(found.title)». Dímelo de nuevo.")
                        continue
                    }
                    guard let done = repeatEvent(event, rule.every, until: rule.until) else {
                        outcome.ignored.append("persistence_failed")
                        break actionLoop
                    }
                    series = series?.followed(by: done) ?? done
                    outcome.didMutate = true
                    let saved = (repeatRules ?? []).first { $0.key == DailySeries.key(event) } ?? rule, first = nextInSeries(saved) ?? event
                    outcome.changes.append(.other(seriesReceipt(saved, first: first), .changed))
                    changedSeries.append(first.title)
                    outcome.alerting.append(first)
                    outcome.primaryEventId = first.id
                    updateNovaContext(from: userText, title: first.title, date: first.startTime, location: first.location, section: first.section, kind: .event, eventId: first.id)
                    continue
                }
                // «Los martes a las 8»: 0 es domingo para el servidor y 1 para el iPhone.
                let days = change.weekdays.map { $0.map { $0 + 1 } }
                // Desde la próxima: la de hoy, si ya pasó, se queda como fue.
                var event = updates.dateString == nil ? nextInSeries(rule, on: days) ?? found : found
                let previous = event.startTime
                guard applyUpdates(updates, change, to: &event) else {
                    outcome.ignored.append("edit_series(invalid_time)")
                    break actionLoop
                }
                let until: Date?? = change.forever ? .some(nil) : change.until.flatMap { NovaTimeFormatter.parseISODate($0) }.map { .some($0) }
                guard let done = updateSeries(event, every: change.recurrence?.every(from: event.startTime), until: until, on: days) else {
                    outcome.ignored.append("persistence_failed")
                    break actionLoop
                }
                series = series?.followed(by: done) ?? done
                outcome.didMutate = true
                let from = Calendar.current.startOfDay(for: max(Date(), event.startTime))
                let saved = (repeatRules ?? []).first { $0.key == DailySeries.key(event) && $0.until.map { $0 >= from } ?? true } ?? rule
                let first = nextInSeries(saved) ?? event
                outcome.changes.append(.other(seriesReceipt(saved, first: first), .changed))
                changedSeries.append(saved.model.title)
                if first.startTime != previous || updates.reminderOffsets != nil || updates.alarm != nil { outcome.alerting.append(first) }
                outcome.primaryEventId = first.id
                updateNovaContext(from: userText, title: first.title, date: first.startTime, location: first.location, section: first.section, kind: .event, eventId: first.id)

            case .deleteSeries(let idString, let weekdays):
                guard let found = assistantEvent(parseEventId(idString)), let rule = repeatRule(of: found) else {
                    outcome.ignored.append("delete_series(id_not_found)")
                    outcome.leftOut.append("Algo que querías borrar ya no se repetía en tu agenda.")
                    continue
                }
                let days = weekdays.map { $0.map { $0 + 1 } }
                guard let done = stopSeries(from: found.startTime > Date() ? found : nextInSeries(rule, on: days) ?? found, on: days) else {
                    outcome.ignored.append("persistence_failed")
                    break actionLoop
                }
                series = series?.followed(by: done) ?? done
                outcome.didMutate = true
                if let left = (repeatRules ?? []).first(where: { $0.id == rule.id }), left.comesAgain(after: Date()) {
                    outcome.changes.append(.other("Listo. «\(rule.model.title)» queda \(left.fullLabel).", .changed))
                    changedSeries.append(rule.model.title)
                } else {
                    outcome.changes.append(.other(Self.removalReceipt(rule, gone: done.before), .removed))
                    takenOut.series = (takenOut.series + [(rule, done)]).suffix(5)
                    endedSeries.append(rule.model.title)
                    clearNovaContext()
                }

            case .deleteEvent(let idString):
                guard let event = assistantEvent(parseEventId(idString)) else {
                    outcome.ignored.append("delete_event(id_not_found)")
                    outcome.leftOut.append("Un evento que querías borrar ya no estaba en tu agenda.")
                    continue
                }
                let title = event.title
                guard deleteEvent(event.id) else {
                    outcome.ignored.append("persistence_failed")
                    break actionLoop
                }
                outcome.didMutate = true
                outcome.changes.append(.other(Self.removalReceipt(event), .removed))
                removed.append(event)
                takenOut.events = (takenOut.events + [event]).suffix(20)
                deletedNames.append(title)
                let note = event.outsideName.map { "Lo quité de Focus: en \($0) sigue." }
                if let note, !outcome.leftOut.contains(note) { outcome.leftOut.append(note) }
                clearNovaContext()

            case .completeEvent(let idString, let done):
                guard let event = assistantEvent(parseEventId(idString)) else { continue }
                guard let before = mark(event, done: done) else { outcome.ignored.append("persistence_failed"); break actionLoop }
                outcome.didMutate = true
                // Su tarea ya la había nombrado: es la misma cosa.
                if !(done ? completedNames : reopenedNames).contains(event.title) {
                    outcome.changes.append(.other(done ? "Completé «\(event.title)»." : "«\(event.title)» vuelve a estar pendiente.", done ? .marked : .changed))
                }
                if done {
                    removed += before.events
                    changedTasks += before.tasks
                    if !(before.events.isEmpty && before.tasks.isEmpty), !completedNames.contains(event.title) { completedNames.append(event.title) }
                } else {
                    reopenedNames.append(event.title)
                    outcome.alerting.append(event)
                }
                if let note = event.outsideName.map({ "En \($0) sigue como estaba." }), !outcome.leftOut.contains(note) { outcome.leftOut.append(note) }
                outcome.primaryEventId = event.id
                updateNovaContext(from: userText, title: event.title, date: event.startTime, location: event.location, section: event.section, kind: .event, eventId: event.id)

            case .addTask(let payload):
                // SOLO-EVENTOS (fix 2026-08-10): el backend no debería emitir
                // add_task con el prompt actual, pero si llega, no fingimos
                // haberla guardado (`addTask` es no-op con el flag off).
                guard FocusConfig.tasksEnabled else {
                    outcome.ignored.append("add_task(tasks_disabled)")
                    continue
                }
                if let made = makeTask(from: payload) {
                    let task = asItWas(made) ?? made
                    if tasks.contains(where: { !$0.done && NovaResponder.normalizeForFuzzy($0.title) == NovaResponder.normalizeForFuzzy(task.title) && $0.dueDate == task.dueDate }) {
                        outcome.repeated.append("Ya tenías «\(task.title)» en tus tareas.")
                        outcome.ignored.append("add_task(duplicate)")
                        continue
                    }
                    guard addTask(task) else {
                        outcome.ignored.append("persistence_failed")
                        break actionLoop
                    }
                    outcome.didMutate = true
                    outcome.changes.append(.task(task))
                    outcome.primaryTaskId = task.id
                    outcome.createdTasks.append(task)
                    updateNovaContext(
                        from: userText,
                        title: task.title,
                        date: task.dueDate,
                        kind: .task,
                        taskId: task.id
                    )
                } else {
                    outcome.ignored.append("add_task(invalid)")
                    outcome.leftOut.append("«\(payload.label)» quedó fuera: no me quedó claro qué es. Dímelo de nuevo.")
                }

            case .completeTask(let idString, let done):
                guard let id = parseEventId(idString), let task = tasks.first(where: { $0.id == id }) else { continue }
                guard let before = setDone(done, tasks: [id]) else { outcome.ignored.append("persistence_failed"); break actionLoop }
                outcome.didMutate = true
                if !(done ? completedNames : reopenedNames).contains(task.title) {
                    outcome.changes.append(.other(done ? "Completé «\(task.title)»." : "«\(task.title)» vuelve a estar pendiente.", done ? .marked : .changed))
                }
                if done {
                    removed += before.events
                    changedTasks += before.tasks
                    if !task.done, !completedNames.contains(task.title) { completedNames.append(task.title) }
                } else { reopenedNames.append(task.title) }
                outcome.primaryTaskId = id

            case .editTask(let idString, let updates):
                guard let id = parseEventId(idString), let before = tasks.first(where: { $0.id == id }) else { continue }
                var task = before
                guard applyTaskUpdates(updates, to: &task) else { continue }
                guard updateTask(task) else { outcome.ignored.append("persistence_failed"); break actionLoop }
                outcome.didMutate = true
                outcome.changes.append(.other(taskReceipt(task, was: before), .changed))
                outcome.primaryTaskId = id
                updateNovaContext(from: userText, title: task.title, date: task.dueDate, kind: .task, taskId: id)

            case .toggleTask(let idString):
                guard let id = parseEventId(idString),
                      let task = tasks.first(where: { $0.id == id }) else {
                    outcome.ignored.append("toggle_task(id_not_found)")
                    continue
                }
                guard let before = toggled(id) else {
                    outcome.ignored.append("persistence_failed")
                    break actionLoop
                }
                outcome.didMutate = true
                outcome.changes.append(.other(task.done ? "«\(task.title)» vuelve a estar pendiente." : "Completé «\(task.title)».", task.done ? .changed : .marked))
                if !task.done { removed += before.events; changedTasks += before.tasks; completedNames.append(task.title) }
                outcome.primaryTaskId = id

            case .deleteTask(let idString):
                guard let id = parseEventId(idString),
                      let task = tasks.first(where: { $0.id == id }) else {
                    outcome.ignored.append("delete_task(id_not_found)")
                    outcome.leftOut.append("Una tarea que querías borrar ya no estaba en tus tareas.")
                    continue
                }
                let title = task.title
                guard deleteTask(id) else {
                    outcome.ignored.append("persistence_failed")
                    break actionLoop
                }
                outcome.didMutate = true
                outcome.changes.append(.other(Self.removalReceipt(task), .removed))
                changedTasks.append(task)
                takenOut.tasks = (takenOut.tasks + [task]).suffix(20)
                deletedNames.append(title)
                clearNovaContext()

            case .remember:
                // V1: memoria no se persiste local todavía. Se ignora
                // silenciosamente (es transparente para el usuario).
                outcome.ignored.append("remember(skipped_v1)")

            case .saveMemory(let key, let value, let categoryStr):
                // «Mi hermana cumple el 12 de enero»: va a su lista, que avisa sola. No depende de la memoria.
                if let told = Birthdays.read(value) {
                    if let person = saveBirthday(told) { birthdays.append(person) }
                    else { outcome.leftOut.append("Ya tengo \(Birthdays.limit) cumpleaños. Quita uno en Ajustes › Cumpleaños para agregar otro.") }
                    continue
                }
                // «Estoy de vacaciones hasta el 10»: cambia cómo trabaja Focus esos días.
                if FocusMode.isMode(key: key) {
                    let now = NovaResponder.referenceNow
                    if let mode = FocusMode(key: key, value: value, events: events + systemEvents, current: self.mode, now: now), startMode(mode, fromAssistant: true, now: now) {
                        outcome.didMutate = true
                        outcome.changes.append(.other(modeReceipt(mode, now: now)))
                    } else { outcome.leftOut.append("No entendí hasta cuándo. Puedes elegirlo en Hoy, con el botón +.") }
                    break
                }
                // «Voy a estudiar 45 minutos», «pausa», «10 minutos más»: se hace ahora mismo.
                if SessionAsk.isSession(key: key) {
                    if let done = SessionAsk(value).flatMap({ takeSession($0) }) {
                        outcome.didMutate = true
                        outcome.changes.append(.other(done))
                    } else { outcome.leftOut.append("No pude hacer eso con la sesión de foco. Puedes verla en Hoy, con el botón +.") }
                    break
                }
                // «Se me atrasó todo»: nada cambia todavía. Se le muestra cómo puede quedar y decide.
                if LateAsk.isLate(key: key) {
                    outcome.changes.append(.other(takeLateDay(value)))
                    break
                }
                // «Cuando llegue a la casa, recuérdame sacar la ropa»: queda en Tareas y avisa el iPhone al llegar.
                if PlaceAsk.isPlace(key: key) {
                    if let done = PlaceAsk(value).flatMap({ takePlace($0) }) {
                        outcome.didMutate = true
                        outcome.changes.append(.other(done))
                    } else { outcome.leftOut.append("No pude anotar ese aviso. Puedes ponerlo en Tareas, con «Avisarme en un lugar».") }
                    break
                }
                // «Búscame un regalo»: tampoco es algo que recordar. Va a su lista y se trabaja aparte.
                if Errands.isErrand(key: key) {
                    // El asistente lo resume: si escribió mucho para un solo encargo, va también entero, con todas sus condiciones.
                    let isAlone = actions.filter { if case .saveMemory(let other, _, _) = $0 { return Errands.isErrand(key: other) } else { return false } }.count == 1
                    let message = isAlone && PhotoNote.parse(userText) == nil ? userText : nil
                    // Contestó lo que faltaba o le agregó algo («del 10 al 14»): sigue el mismo, con todo.
                    if let asked = Errands.named(key, in: errands),
                       asked.outcome == nil ? !Errands.isSame(asked, value, message: message) : AboutMe.fold(asked.request) != AboutMe.fold(Errands.tidy(value)) {
                        repeatErrand(asked.id, as: value, from: message)
                        taken.append(errands.first { $0.id == asked.id }?.title ?? asked.title)
                    } else if let errand = takeErrand(value, from: message) { taken.append(errand.title) }
                    else {
                        outcome.leftOut.append(Errands.hasRoom(errands) ? "No pude anotar ese encargo en este iPhone. Libera espacio e inténtalo de nuevo."
                            : "Ya tienes \(Errands.limit) encargos en la pestaña Focus. Quita uno para dejarme otro.")
                    }
                    break
                }
                guard settings.novaMemoryEnabled else {
                    outcome.ignored.append("save_memory(disabled)")
                    outcome.leftOut.append("No lo guardé en mi memoria porque la tienes apagada en Ajustes.")
                    continue
                }
                // «Sigue a Colo-Colo»: no es algo que recordar, es un encargo, con su tope.
                if FollowedTopics.isTopic(key: key) {
                    let (name, kind) = FollowedTopics.read(value)
                    do {
                        guard let topic = try NovaMemoryStore.shared.follow(name, kind: kind) else { continue }
                        followed.append(topic.name)
                    } catch {
                        outcome.leftOut.append((error as? FollowedTopics.Problem ?? .notSaved).message)
                    }
                    continue
                }
                // V2 (2026-05-27): el LLM (OpenAI w/ reasoning) detectó
                // memoria personal. Persistimos en NovaMemoryStore.
                let category = NovaMemoryCategory(rawValue: categoryStr) ?? .preference
                let saved = NovaMemoryStore.shared.upsert(NovaMemory(
                    category: category,
                    key: key,
                    value: value,
                    confidence: 0.95,
                    source: "llm_openai"
                ))
                guard NovaMemoryStore.shared.lastPersistenceSucceeded else {
                    outcome.ignored.append("memory_persistence_failed")
                    break actionLoop
                }
                NovaMemoryStore.shared.forgetOlderHours(than: saved)
                outcome.didMutate = true
                outcome.changes.append(.memory(value.trimmingCharacters(in: CharacterSet(charactersIn: ". "))))
                HapticManager.shared.success()
                _ = saved

            case .forgetMemory(let key):
                // V2: el user pidió olvidar algo. "__all__" = clear total.
                if key == "__all__" {
                    NovaMemoryStore.shared.clearAll()
                    guard NovaMemoryStore.shared.lastPersistenceSucceeded else {
                        outcome.ignored.append("memory_persistence_failed")
                        break actionLoop
                    }
                    outcome.didMutate = true
                    outcome.changes.append(.other("Borré todas las memorias."))
                } else if Birthdays.isBirthday(key: key) {
                    let people = Birthdays.people(for: key, in: birthdayBook)
                    if people.count == 1, let person = removeBirthday(people[0].id) {
                        outcome.didMutate = true
                        outcome.changes.append(.other("Quité el cumpleaños de \(person.who).", .removed))
                        keepUndo("Quité el cumpleaños de \(person.who)", birthday: person, fromAssistant: true)
                    } else if people.isEmpty { outcome.repeated.append("No tenía anotado ese cumpleaños.") }
                    else { outcome.leftOut.append("Tengo \(people.count) cumpleaños de \(people[0].name). Quita el que no va en Ajustes › Cumpleaños.") }
                } else if FocusMode.isMode(key: key) {
                    if let ended = endMode(fromAssistant: true) {
                        outcome.didMutate = true
                        outcome.changes.append(.other("Listo, terminé «\(ended.kind.name)». Todo vuelve a como estaba."))
                    } else { outcome.repeated.append("No tenías ningún modo puesto.") }
                } else if Errands.isErrand(key: key) {
                    if let errand = Errands.named(key, in: errands), let done = closeErrand(errand.id, fromAssistant: true) { outcome.errands.append(done) }
                    else { outcome.repeated.append("No tenía ese encargo.") }
                } else {
                    let matches = NovaMemoryStore.shared.matching(key)
                    for m in matches {
                        NovaMemoryStore.shared.deactivate(id: m.id)
                        if !NovaMemoryStore.shared.lastPersistenceSucceeded {
                            outcome.ignored.append("memory_persistence_failed")
                            break actionLoop
                        }
                    }
                    outcome.didMutate = outcome.didMutate || !matches.isEmpty
                    // La clave («gente_tomas») es de uso interno: se nombra lo que se olvidó.
                    if matches.isEmpty { outcome.repeated.append(FollowedTopics.isTopic(key: key) ? "No seguía ese tema." : "No tenía nada guardado sobre eso.") }
                    else if matches.allSatisfy({ FollowedTopics.isTopic(key: $0.key) }) {
                        outcome.changes.append(.other("Dejé de seguir esto: \(matches.map { FollowedTopics.read($0.value).name }.joined(separator: ", "))."))
                    }
                    else { outcome.changes.append(.other("Olvidé esto: \(matches.prefix(3).map { "«\($0.value)»" }.joined(separator: ", ")).")) }
                }

            case .unsupported(let typeName):
                outcome.ignored.append("unsupported(\(typeName))")
            }
            if let receipt, outcome.ignored.count == ignoredBefore, !novaAppliedActionIDs.contains(receipt) {
                novaAppliedActionIDs.insert(receipt)
                if !persistSyncSnapshot() {
                    novaAppliedActionIDs.remove(receipt)
                    outcome.ignored.append("receipt_persistence_failed")
                    break actionLoop
                }
            }
        }

        if !followed.isEmpty {
            outcome.didMutate = true
            outcome.changes.append(.other("Desde ahora sigo \(followed.count == 1 ? "este tema" : "estos temas") por ti: \(followed.joined(separator: ", ")). "
                + (dayNotesOn ? "Te escribo cuando venga o pase algo." : "Para contarte lo que pase, enciende «Durante el día» en Ajustes › Cuándo te escribe.")))
            HapticManager.shared.success()
        }
        if !birthdays.isEmpty {
            outcome.didMutate = true
            outcome.changes.append(.other(birthdaysReceipt(birthdays)))
            HapticManager.shared.success()
        }
        if !taken.isEmpty { outcome.errands.append(Errands.promise(taken, canAlert: !notificationsDenied)) }
        // Con alguien se va lo suyo que solo está en este iPhone, y «Deshacer» lo trae todo de vuelta.
        let here = (handy: handyBook, phones: phoneBook, places: placeBook)
        let told = outcome.didMutate ? leaving.flatMap { forgetTheRest($0) } : nil
        if !removed.isEmpty || !changedTasks.isEmpty || series != nil {
            let text = !changedSeries.isEmpty && removed.isEmpty && changedTasks.isEmpty && endedSeries.isEmpty
                ? changedSeries.count == 1 ? "Cambiaste «\(changedSeries[0])»" : "Cambiaste \(changedSeries.count) cosas que se repiten"
                : Self.undoText(deleted: deletedNames + endedSeries, completed: completedNames)
            keepUndo(text, events: removed, tasks: changedTasks, handy: told == nil ? nil : here.handy, phones: told == nil ? nil : here.phones, places: told == nil ? nil : here.places,
                     series: series, fromAssistant: true)
        } else {
            // Varias de una vez («los turnos de Ana»): si no eran esas, se van todas de un toque.
            let added = outcome.changes.compactMap { change -> UUID? in if case .event(let event) = change { event.id } else { nil } }
            if added.count >= 3 { keepUndo("Agendé \(added.count) actividades", fromAssistant: true, accepted: AcceptedProposal(id: "", createdEvents: added)) }
        }
        // «Se me atrasó todo, el gimnasio a las 8»: esa hora ya la eligió.
        if lateDayAsked != nil { lateDayAsked?.keeps = Set(outcome.alerting.map(\.id)) }
        if let told { outcome.changes.append(.other(told, .removed)) }
        summarize(&outcome)
        return outcome
    }

    private func summarize(_ outcome: inout NovaApplyOutcome) {
        if outcome.changes.count == 1 { outcome.summary = Self.receiptSentence(outcome.changes[0], moment: momentLabel) }
        else if outcome.changes.count > 1 { (outcome.summary, outcome.details) = Self.receiptList(outcome.changes) }
    }

    // MARK: - Recibos

    /// Un solo cambio, en una frase.
    private static func receiptSentence(_ change: NovaApplyOutcome.Change, moment: (Date) -> String) -> String {
        switch change {
        // El servidor reconoce este recibo por cómo empieza («Listo,») y por el nombre.
        case .event(let event): return "Listo, «\(event.title)» quedó \(moment(event.startTime))."
        case .series(let first, let rule):
            return "Listo. Te dejé «\(first.title)» \(rule.label) a las \(DateFormatters.hourMinute.string(from: first.startTime)), \(rule.end)."
        case .task(let task): return "Tarea «\(task.title)» agregada."
        case .memory(let value): return "Recordaré esto: «\(value)»."
        case .other(let text, _): return text
        }
    }

    /// Lo que encabeza el aviso de lo guardado: «Focus te lo agendó» (pedido del dueño, 30-12-2026). `rings`: lo que tenía
    /// que sonar va a sonar. Si no, tampoco se promete aquí.
    private static func doneTitle(_ changes: [NovaApplyOutcome.Change], rings: Bool) -> String {
        let count = changes.count
        let said = changes.map { change -> (one: String, many: String) in
            switch change {
            case .event(let event) where rings && event.alarm == true: return ("te puso la alarma", "te puso \(count) alarmas")
            case .event(let event) where rings && event.isReminder == true: return ("te lo va a recordar", "te va a recordar \(count) cosas")
            case .event, .series: return ("te lo agendó", "te agendó \(count) cosas")
            case .task: return ("te lo anotó", "te anotó \(count) tareas")
            case .memory: return ("lo va a recordar", "va a recordar esto")
            case .other(_, .changed): return ("te lo cambió", "te cambió \(count) cosas")
            case .other(_, .removed): return ("te lo quitó", "te quitó \(count) cosas")
            case .other(_, .marked): return ("lo marcó como hecho", "marcó \(count) cosas como hechas")
            case .other(_, .other): return ("ya lo hizo", "hizo \(count) cambios")
            }
        }
        guard let first = said.first else { return AssistantBrand.displayName }
        let isNew = changes.allSatisfy { if case .other = $0 { return false } else if case .memory = $0 { return false } else { return true } }
        let words = count == 1 ? first.one : said.allSatisfy { $0.many == first.many } ? first.many : isNew ? "te guardó \(count) cosas" : "hizo \(count) cambios"
        return "\(AssistantBrand.displayName) \(words)"
    }

    /// Varios cambios: un encabezado y una línea por cada uno, sin saltarse
    /// ninguno. El asistente también la lee después, así «¿para cuándo quedó?»
    /// tiene respuesta.
    private static func receiptList(_ changes: [NovaApplyOutcome.Change]) -> (String, String) {
        let cal = Calendar.current
        var events = 0, tasks = 0, memories = 0, others = 0
        // El día va una sola vez, arriba, si es el de absolutamente todo.
        var days: [Date?] = []
        for change in changes {
            switch change {
            case .event(let event): events += 1; days.append(event.startTime)
            case .series: events += 1; days.append(nil)
            case .task(let task): tasks += 1; days.append(task.dueDate)
            case .memory: memories += 1
            case .other: others += 1
            }
        }
        let shared = days.first.flatMap { $0 }.flatMap { day in
            days.allSatisfy { $0.map { cal.isDate($0, inSameDayAs: day) } == true } ? day : nil
        }
        let header: String
        if others > 0 || (memories > 0 && events + tasks > 0) {
            header = "Listo. Hice \(changes.count) cambios."
        } else if memories > 0 {
            header = "Listo. Recordaré esto:"
        } else {
            let day = shared.map { " para " + (cal.isDateInToday($0) || cal.isDateInTomorrow($0) ? "" : "el ") + dayName($0) } ?? ""
            let parts = [events > 0 ? "\(events) evento\(events == 1 ? "" : "s")" : nil,
                         tasks > 0 ? "\(tasks) tarea\(tasks == 1 ? "" : "s")" : nil].compactMap { $0 }
            header = "Listo. \(events == 0 ? "Anoté" : "Te dejé") \(parts.joined(separator: " y "))\(day)."
        }
        let showsDay = shared == nil || others + memories > 0
        let lines = changes.map { change -> String in
            switch change {
            case .event(let event):
                let time = eventHours(event)
                return "\(event.title) — \(showsDay ? dayName(event.startTime) + " " : "")\(time)" + (reminderLead(event).map { "  🔔 \($0)" } ?? "")
            case .series(let first, let rule):
                return "\(first.title) — \(rule.label) \(eventHours(first)), \(rule.end)"
            case .task(let task): return task.title + (showsDay ? task.dueDate.map { " — \(dayName($0))" } ?? "" : "")
            case .memory(let value): return value
            case .other(let text, _): return text.hasSuffix(".") ? String(text.dropLast()) : text
            }
        }
        return (header, lines.map { "• " + $0 }.joined(separator: "\n"))
    }

    /// Lo que muestra la lista de guardados. La fecha va escrita para que la
    /// misma línea siga siendo cierta al releer la conversación otro día.
    private static func receiptLabel(_ change: NovaApplyOutcome.Change) -> String {
        switch change {
        case .event(let event): return savedEventLabel(event)
        case .series(let first, let rule): return "\(first.title) · \(rule.label), \(eventHours(first)) · \(rule.end)"
        // Sin fecha no sale en Hoy: se dice, para que nadie la busque ahí.
        case .task(let task): return task.title + " · " + (task.dueDate.map(DateFormatters.shortDayMonth.string(from:)) ?? "sin fecha")
        case .memory(let value): return "Recordaré esto: «\(value)»."
        case .other(let text, _): return text
        }
    }

    private static func dayName(_ date: Date) -> String {
        let words = DateFormatters.dayWords(date)
        return words.hasPrefix("el ") ? String(words.dropFirst(3)) : words
    }

    /// «16:00», o «09:00–11:00» si la persona dijo hasta cuándo.
    private static func eventHours(_ event: FocusEvent) -> String {
        let start = DateFormatters.hourMinute.string(from: event.startTime)
        guard event.inferredDuration == false, event.isReminder != true, let end = event.endTime, end > event.startTime else { return start }
        return start + "–" + DateFormatters.hourMinute.string(from: end)
    }

    /// Antes de iOS 26 lo que llega es una notificación; sin ese permiso, nada.
    private var alarmWord: String {
        if [.authorized, .notDetermined].contains(AlarmService.shared.access) { return "Con alarma" }
        return notificationsDenied ? "Sin permiso para avisarte" : "Con aviso"
    }

    private static let cannotAlert = "No podré avisarte: Focus no tiene permiso de notificaciones en este iPhone."
    private static let ringsAloud = "Suena como alarma, aunque el iPhone esté en silencio."
    /// Todo va a sonar como se espera. Lo demás que dice `alertSentence` hay que alcanzar a leerlo.
    private static func ringsAsHoped(_ sentence: String?) -> Bool {
        sentence.map { $0 == ringsAloud || $0 == "No te avisaré." || $0.hasPrefix("Te aviso ") } ?? true
    }

    /// «Te aviso 10 minutos antes y a la hora.» Dice lo que de verdad va a
    /// sonar, también cuando falta un permiso. `nil` si cada uno avisa distinto.
    private func alertSentence(for saved: [FocusEvent], now: Date = Date()) -> String? {
        let ahead = saved.filter { $0.startTime > now }
        guard !ahead.isEmpty else {
            // Un recordatorio o una alarma existen para sonar: si ya no pueden, se dice.
            return saved.contains { $0.isReminder == true || $0.alarm == true } ? "Esa hora ya pasó: no te avisaré." : nil
        }
        if ahead.contains(where: { $0.alarm == true }) {
            let access = AlarmService.shared.access
            // Sin alarma queda la notificación; sin su permiso no queda nada.
            if notificationsDenied, access == .denied || access == .unavailable { return Self.cannotAlert }
            switch access {
            case .authorized, .notDetermined:
                return ahead.allSatisfy { $0.alarm == true } ? Self.ringsAloud : nil
            case .denied: return "Te llegará una notificación. Para que suene como alarma, permite las alarmas de Focus en Ajustes del iPhone."
            case .unavailable: return AlarmService.onlyNotifies + " Pon también la alarma en el Reloj; desde iOS 26 la pone Focus."
            }
        }
        guard settings.remindersEnabled else {
            // Los apagó a propósito: solo se recuerda si pidió un aviso.
            return ahead.contains { $0.isReminder == true || $0.reminderOffsets?.isEmpty == false }
                ? "No te avisaré: los avisos están apagados en Ajustes de Focus." : nil
        }
        guard !notificationsDenied else { return Self.cannotAlert }
        let leads = ahead.map { event in
            LocalNotificationService.plannedFireDates(for: event, now: now, standard: settings.eventAlerts.offsets)
                .map { Int((event.startTime.timeIntervalSince($0) / 60).rounded()) }
        }
        guard let first = leads.first, leads.allSatisfy({ $0 == first }) else { return nil }
        guard !first.isEmpty else { return settings.eventAlerts == .onRequest ? nil : "No te avisaré." }
        let several = ahead.count > 1
        if first == [0] { return several ? "Te aviso a la hora de cada uno." : "Te aviso a esa hora." }
        let parts = first.map { $0 == 0 ? "a la hora" : FocusEvent.leadLabel($0) + " antes" }
        let when = parts.count == 1 ? parts[0] : parts.dropLast().joined(separator: ", ") + " y " + parts[parts.count - 1]
        return "Te aviso \(several ? "de cada uno " : "")\(when)."
    }

    private static func reminderLead(_ event: FocusEvent) -> String? {
        guard let minutes = event.reminderOffsets?.first, minutes > 0 else { return nil }
        return minutes < 60 ? "\(minutes) min antes"
            : minutes % 60 == 0 ? "\(minutes / 60) h antes" : "\(minutes / 60) h \(minutes % 60) min antes"
    }

    /// «Listo. «Pastilla» queda todos los días a las 22:00, hasta que me digas que pare.»
    private func seriesReceipt(_ rule: RepeatRule, first: FocusEvent) -> String {
        "Listo. «\(first.title)» queda \(rule.label) a las \(DateFormatters.hourMinute.string(from: first.startTime)), \(rule.end)."
    }

    /// «Actualicé «Pagar el arriendo»: el viernes 1 (antes, el jueves 31).» Sin el día nuevo, «¿para cuándo quedó?» y «déjala
    /// como estaba» no tenían de dónde salir.
    private func taskReceipt(_ task: FocusTask, was before: FocusTask) -> String {
        func when(_ task: FocusTask) -> String { task.dueAt().map(momentLabel) ?? task.dueDate.map { DateFormatters.dayWords($0) } ?? "sin fecha" }
        let now = when(task), then = when(before)
        return now == then ? "Actualicé «\(task.title)»." : "Actualicé «\(task.title)»: \(now) (antes, \(then))."
    }

    /// «Eliminé «Natación» del jueves 31 a las 17:00.» Dice cuál fue si hay dos iguales, y «devuélvela» tiene de dónde salir: el
    /// servidor lo lee para ponerla de nuevo (`remadeOf` en `api/_lib/afterSaved.js`).
    static func removalReceipt(_ event: FocusEvent, today: Date = Date()) -> String {
        "Eliminé «\(event.title)» \(ofDay(event.startTime, today: today)) \(atHours(event))\(event.alarm == true ? ", con su alarma" : "")."
    }
    /// ««Yoga» ya no se repite: borré las que venían (todos los lunes a las 19:00, desde el lunes 4).»
    static func removalReceipt(_ rule: RepeatRule, gone: [FocusEvent], today: Date = Date()) -> String {
        // La hora es la de siempre, aunque la próxima se hubiera movido.
        let which = gone.map(\.startTime).min().map { " (\(rule.label) \(atHours(rule.model)), desde \(DateFormatters.dayWords($0, today: today))\(rule.until == nil ? "" : " " + rule.end)\(rule.model.alarm == true ? ", con su alarma" : ""))" }
        return "«\(rule.model.title)» ya no se repite: borré las que venían\(which ?? "")."
    }
    private static func atHours(_ event: FocusEvent) -> String {
        let hours = eventHours(event)
        return hours.contains("–") ? "de " + hours.replacingOccurrences(of: "–", with: " a ") : "a las " + hours
    }
    static func removalReceipt(_ task: FocusTask, today: Date = Date()) -> String {
        let day = (task.dueAt() ?? task.dueDate).map { " " + ofDay($0, today: today) } ?? "", hour = task.dueAt().map { " a las " + DateFormatters.hourMinute.string(from: $0) } ?? ""
        return "Eliminé la tarea «\(task.title)»\(day)\(hour)."
    }
    /// «de hoy», «de mañana», «del jueves 31».
    private static func ofDay(_ date: Date, today: Date) -> String {
        let words = DateFormatters.dayWords(date, today: today)
        return words.hasPrefix("el ") ? "d" + words : "de " + words
    }

    /// «Devuélvela» llega como algo nuevo con el mismo nombre y la misma hora: vuelve lo que se borró, con sus notas, su enlace, sus
    /// avisos y su alarma. Si pidió otro aviso, con ese.
    private func asItWas(_ event: FocusEvent) -> FocusEvent? {
        let name = NovaResponder.normalizeForFuzzy(event.title)
        guard var gone = takenOut.events.last(where: { gone in
            Calendar.current.isDate(gone.startTime, equalTo: event.startTime, toGranularity: .minute) && NovaResponder.normalizeForFuzzy(gone.title) == name
                && !assistantEvents.contains { $0.id == gone.id }
        }) else { return nil }
        if let asked = event.reminderOffsets, !(asked == [0] && gone.alarm == true) { (gone.reminderOffsets, gone.reminderNotes) = (asked, event.reminderNotes) }
        return gone
    }
    private func asItWas(_ task: FocusTask) -> FocusTask? {
        let name = NovaResponder.normalizeForFuzzy(task.title), calendar = Calendar.current
        return takenOut.tasks.last { gone in
            NovaResponder.normalizeForFuzzy(gone.title) == name && gone.dueDate.map(calendar.startOfDay) == task.dueDate.map(calendar.startOfDay) && !tasks.contains { $0.id == gone.id }
        }
    }

    /// Lo mismo con algo que se repetía: vuelven sus fechas, también las que se habían cambiado a mano. Con otros días, otra hora u otro
    /// aviso es una nueva.
    private func seriesAsItWas(_ payload: BackendEventCreate, _ recurrence: BackendRecurrence) -> SeriesStart? {
        let calendar = Calendar.current, name = NovaResponder.normalizeForFuzzy(payload.title)
        func clock(_ date: Date) -> DateComponents { calendar.dateComponents([.hour, .minute], from: date) }
        guard let day = NovaTimeFormatter.resolveDate(dateString: recurrence.startDate ?? payload.dateString, timeString: payload.timeString),
              let asked = recurrence.rule(from: day, calendar: calendar),
              let index = takenOut.series.lastIndex(where: { gone in
                  let model = gone.rule.model
                  return NovaResponder.normalizeForFuzzy(model.title) == name && gone.rule.every == asked.every && clock(model.startTime) == clock(asked.model.startTime)
                      && gone.rule.until.map(calendar.startOfDay) == asked.until.map(calendar.startOfDay)
                      && (payload.reminderOffsets.map { $0 == model.reminderOffsets || $0 == [0] && model.alarm == true } ?? true)
              }) else { return nil }
        let gone = takenOut.series[index], rules = repeatRules ?? [], present = Set(events.map(\.id))
        // Mientras tanto la anotó de nuevo: esa se queda.
        guard !rules.contains(where: { $0.id != gone.rule.id && $0.key == gone.rule.key && $0.comesAgain(after: Date()) }) else { return nil }
        let back = gone.change.before.filter { !present.contains($0.id) }
        guard let done = changeSeries(rules.filter { $0.id != gone.rule.id } + [gone.rule], adding: back) else { return .failed }
        takenOut.series.remove(at: index)
        return .started(gone.rule, added: back, change: done)
    }

    /// La próxima de esa serie que todavía no se hace.
    private func nextInSeries(_ rule: RepeatRule, on days: [Int]? = nil, now: Date = Date()) -> FocusEvent? {
        events.first { $0.seriesID == rule.id && $0.startTime > now && $0.status == .scheduled && days?.contains(Calendar.current.component(.weekday, from: $0.startTime)) != false }
    }

    /// Crea un `FocusEvent` desde el payload del backend. Resuelve fecha/hora,
    /// section, isReminder, inferredDuration. Devuelve nil si no se puede
    /// armar una hora válida.
    private func makeEvent(
        from payload: BackendEventCreate,
        userText: String,
        isMultiEventBatch: Bool = false,
        reviewedTiming: Bool = false
    ) -> FocusEvent? {
        // The validated remote plan already contains semantic presentation.
        // Never re-extract words/details from the utterance after that boundary.
        let rawTitle = payload.title
        let presentation = NovaActionNormalizer.semanticPresentation(title: rawTitle, subtitle: payload.subtitle)
        let cleanedTitle = presentation.title
        NovaRouteTrace.normalized(beforeTitle: rawTitle, afterTitle: cleanedTitle,
            beforeSubtitle: payload.subtitle, afterSubtitle: presentation.subtitle)
        guard !cleanedTitle.isEmpty else { return nil }

        let cal = Calendar.current
        guard let startTime = NovaTimeFormatter.resolveDate(
            dateString: payload.dateString,
            timeString: payload.timeString
        ) else { return nil }

        // Detalle trailing del userText ("fútbol a las 5 acuérdame de llevar
        // la pelota" → "Llevar la pelota"). Se computa UNA vez y se reusa en
        // PASO 2 (supresión de recordatorio) y en la resolución de subtítulo.
        let trailingDetail = NovaActionNormalizer
            .extractEventDetail(from: userText).detail

        // PASO 2: Decidir isReminder via normalizer. Señales POR-PAYLOAD
        // (prefijo "Recordatorio:" del título, icon=alarm del backend) o el
        // trigger al INICIO ("recuérdame …") fuerzan recordatorio. Pero un
        // trigger mid-sentence ("gym a las 7 … acuérdame de llevar las
        // zapatillas al gym") pertenece a UN segmento: si fue consumido como
        // subtítulo (trailingDetail != nil) o el mensaje crea varios eventos
        // (isMultiEventBatch), NO marcamos el evento como recordatorio — antes
        // se "untaba" a TODOS los eventos del lote (mismo guard que el path
        // local en applyLocalNovaIntent; review 2026-06-11).
        let backendIcon = payload.icon ?? ""
        let isReminderHint: Bool = {
            if rawTitle.lowercased().hasPrefix("recordatorio")
                || backendIcon.lowercased() == "alarm" {
                return true
            }
            // Con varios eventos, el servidor ya marcó cuáles son recordatorios:
            // un «recuérdame» al comienzo no los convierte a todos.
            if isMultiEventBatch { return false }
            if NovaActionNormalizer.startsWithReminderTrigger(in: userText) {
                return true
            }
            if trailingDetail != nil {
                return false
            }
            return NovaActionNormalizer.isReminderTrigger(in: userText)
                || NovaActionNormalizer.impliesPunctualReminder(in: userText)
        }()

        // PASO 3: Preserve a time range the user reviewed and confirmed.
        // Automatic captures still require explicit duration in the message.
        // Bug histórico: el modelo IA inventaba `endTimeString` =
        // `startTime + 1h` aunque el usuario solo dijera "dentista a las 4",
        // y la app respetaba ese rango como real, mostrando "16:00–17:00".
        // El gate `userMentionedExplicitEndTime` (parser local) bloquea esa
        // alucinación: si el texto no contiene "de X a Y", "hasta las X",
        // "por N horas" o "durante N min", se ignora el endTime del backend
        // y el evento queda como punto en el tiempo (`inferredDuration=true`).
        // El servidor conoce toda la conversación: si comprobó que alguien lo dijo, vale.
        var explicitEnd: Date? = nil
        if reviewedTiming || payload.endSaid == true || NovaActionNormalizer.userMentionedExplicitEndTime(in: userText) {
            explicitEnd = NovaTimeFormatter.resolveEnd(timeString: payload.endTimeString, after: startTime)
        }

        // The validated plan owns its civil date. Never move an explicit
        // backend date to another day or change AM to PM during persistence.

        // PASO 4: Sección. Si isReminder → .reminder. Si no, primero icon
        // del backend, luego heurística sobre el TÍTULO LIMPIO.
        let section: EventSection
        if isReminderHint {
            section = .reminder
        } else if let iconBased = sectionFromIcon(backendIcon) {
            section = iconBased
        } else {
            // Default a .personal (no .reunion). guessSection puede devolver
            // nil cuando el título no tiene triggers fuertes; en ese caso
            // tratamos el evento como "personal" — es el catch-all menos
            // dañino. La categoría "reunion" antes era el default y eso
            // hacía que "comer a las 4" terminara como reunión en el
            // calendario, lo que confundía al usuario.
            section = NovaResponder.guessSection(for: cleanedTitle) ?? .personal
        }

        // PASO 5: endTime via normalizer. Centralizado para que el visible
        // endTime sea consistente con el local path.
        let endResolution = NovaActionNormalizer.resolveEndTime(
            startTime: startTime,
            providedEndTime: explicitEnd,
            hasExplicitEndTime: explicitEnd != nil,
            isReminder: isReminderHint
        )
        // Para storage interno: si endTime es nil, ponemos start+5min
        // como padding para que el evento ordene bien en el calendario.
        // La UI usa `inferredDuration`/`isReminder` para decidir si
        // mostrar rango o punto.
        let endTime: Date
        let isReminderFlag: Bool?
        let inferredFlag: Bool?
        if let resolved = endResolution.endTime {
            endTime = resolved
            isReminderFlag = nil
            inferredFlag = false
        } else if isReminderHint {
            endTime = cal.date(byAdding: .minute, value: 5, to: startTime) ?? startTime
            isReminderFlag = true
            inferredFlag = nil
        } else {
            endTime = cal.date(byAdding: .minute, value: 5, to: startTime) ?? startTime
            isReminderFlag = nil
            inferredFlag = endResolution.inferredDuration
        }

        // PASO 6: Offsets de aviso + notas custom. Prioridad:
        //   1. Si el backend devolvió `reminderOffsets`/`reminderNotes`,
        //      usamos esos (single source of truth cuando hay IA).
        //   2. Si no, intentamos extraer del userText con el normalizer.
        //      Caso del user spec: "tengo partido tipo 3 acuérdame 20 min
        //      antes de echar las zapatillas a la mochila" extrae offset=20
        //      Y note="Echar las zapatillas a la mochila".
        //   3. Si tampoco, queda nil → los avisos de siempre (`EventAlertStyle`).
        var resolvedOffsets: [Int]?
        let resolvedNotes: [String]?
        if let fromBackend = payload.reminderOffsets {
            resolvedOffsets = fromBackend
            resolvedNotes = payload.reminderNotes
        } else if !isMultiEventBatch, !NovaActionNormalizer.arrivesEarly(userText),
                  let extracted = NovaActionNormalizer.extractReminderOffsetAndNote(from: userText) {
            resolvedOffsets = [extracted.offsetMinutes]
            if let note = extracted.note, !note.isEmpty {
                resolvedNotes = [note]
            } else {
                resolvedNotes = nil
            }
        } else {
            resolvedOffsets = nil
            resolvedNotes = nil
        }
        let alarm = payload.alarm == true
        resolvedOffsets = resolvedOffsets.map { reachableAlerts($0, start: startTime, alarm: alarm) }

        let finalTitle = cleanedTitle
        let finalSubtitle = presentation.subtitle

        return FocusEvent(
            title: finalTitle,
            notes: payload.notes,
            startTime: startTime,
            endTime: endTime,
            section: section,
            location: payload.location,
            isReminder: isReminderFlag,
            inferredDuration: inferredFlag,
            reminderOffsets: resolvedOffsets,
            reminderNotes: resolvedNotes,
            subtitle: finalSubtitle,
            alarm: alarm ? true : nil
        )
    }

    /// Los avisos que pidió y, además, uno a la hora: «recuérdame 10 minutos
    /// antes» de algo que empieza en 5 no puede quedar en silencio. Quien prefiere
    /// solo los avisos que pide, o una alarma, recibe el de la hora si los suyos
    /// ya pasaron.
    private func reachableAlerts(_ offsets: [Int], start: Date, alarm: Bool, now: Date = Date()) -> [Int] {
        guard !offsets.isEmpty, !offsets.contains(0) else { return offsets }
        let arrives = offsets.contains { $0 > 0 && start.addingTimeInterval(-Double($0) * 60) > now }
        return arrives && (alarm || settings.eventAlerts == .onRequest) ? offsets : offsets + [0]
    }

    /// Convierte un `BackendEventCreate` en `FocusTask` cuando el usuario
    /// NO dio hora explícita. Caso "fútbol hoy", "estudiar lenguaje mañana":
    /// el backend pide crear evento horario inventando una hora, pero el
    /// producto prefiere clasificarlo como pendiente del día.
    ///
    /// Mapea:
    ///   - `title` → entero, sin la muletilla ni el día
    ///   - `dateString` → `dueDate` (solo fecha, sin hora; `dueTime = nil`)
    ///   - sin fecha → `dueDate = nil`, `category = .algunDia`
    ///   - hoy → `category = .hoy`; mañana o más → `.semana` (default)
    ///   - prioridad → `.media`
    private func makeTaskFromTimelessEventPayload(_ payload: BackendEventCreate) -> FocusTask? {
        let cleanedTitle = NovaActionNormalizer.keptTitle(payload.title, hasDay: payload.dateString != nil)
        guard !cleanedTitle.isEmpty else { return nil }

        let cal = Calendar.current
        let dueDate: Date? = {
            guard let dateStr = payload.dateString,
                  let parsed = NovaTimeFormatter.parseISODate(dateStr) else { return nil }
            // Forzar al inicio del día — no queremos arrastrar timestamp.
            return cal.startOfDay(for: parsed)
        }()
        let category: TaskCategory = {
            guard let due = dueDate else { return .algunDia }
            if cal.isDateInToday(due) { return .hoy }
            return .semana
        }()
        return FocusTask(
            title: cleanedTitle,
            priority: .media,
            category: category,
            dueDate: dueDate,
            dueTime: nil
        )
    }

    /// Crea un `FocusTask` desde el payload del backend.
    private func makeTask(from payload: BackendTaskCreate) -> FocusTask? {
        let cleanedTitle = NovaActionNormalizer.keptTitle(payload.label, hasDay: payload.dateString != nil)
        guard !cleanedTitle.isEmpty else { return nil }
        let priority = TaskPriority.fromBackendLabel(payload.priority)
        let dueDate = payload.dateString.flatMap { NovaTimeFormatter.parseISODate($0) }.map { Calendar.current.startOfDay(for: $0) }
        let category: TaskCategory = dueDate.map { Calendar.current.isDateInToday($0) ? .hoy : .semana }
            ?? TaskCategory.fromBackendLabel(payload.category)
        let linkedEventId = payload.linkedEventId.flatMap(parseEventId(_:))
        let parentTaskId = payload.parentTaskId.flatMap(parseEventId(_:))
        return FocusTask(
            title: cleanedTitle,
            priority: priority,
            category: category,
            dueDate: dueDate,
            dueTime: payload.time.flatMap { dueDate == nil ? nil : NovaTimeFormatter.resolveDate(dateString: payload.dateString, timeString: $0) },
            linkedEventId: linkedEventId,
            parentTaskId: parentTaskId
        )
    }

    /// Aplica updates parciales a un evento. Solo toca los campos
    /// presentes en `BackendEventUpdates`.
    private func applyTaskUpdates(_ updates: BackendTaskUpdates, to task: inout FocusTask) -> Bool {
        guard updates.label != nil || updates.date != nil || updates.time != nil || updates.priority != nil
            || updates.done != nil || updates.clearsDate || updates.clearsTime else { return false }
        if let label = updates.label {
            let title = label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, title.count <= 160 else { return false }
            task.title = title
        }
        if updates.clearsDate { task.dueDate = nil; task.dueTime = nil }
        if let date = updates.date {
            guard let parsed = NovaTimeFormatter.parseISODate(date) else { return false }
            task.dueDate = parsed
        }
        if updates.clearsTime { task.dueTime = nil }
        if let time = updates.time {
            guard let day = task.dueDate,
                  let parsed = NovaTimeFormatter.resolveDate(dateString: NovaTimeFormatter.formatISODate(from: day), timeString: time) else { return false }
            task.dueTime = parsed
        } else if updates.date != nil, let oldTime = task.dueTime, let day = task.dueDate {
            guard let moved = NovaTimeFormatter.resolveDate(dateString: NovaTimeFormatter.formatISODate(from: day), timeString: NovaTimeFormatter.formatHourMinute(from: oldTime)) else { return false }
            task.dueTime = moved
        }
        if let priority = updates.priority {
            guard ["alta", "media", "baja", "high", "medium", "low"].contains(priority.lowercased()) else { return false }
            task.priority = .fromBackendLabel(priority)
        }
        if let done = updates.done { task.done = done; task.doneAt = done ? (task.doneAt ?? Date()) : nil }
        return true
    }

    /// Lo que se repite puede cambiar solo cada cuánto o hasta cuándo, sin tocar la hora ni el nombre.
    private func applyUpdates(_ updates: BackendEventUpdates, _ change: BackendSeriesChange, to event: inout FocusEvent) -> Bool {
        updates.isEmpty ? !change.isEmpty : applyUpdates(updates, to: &event)
    }

    private func applyUpdates(_ updates: BackendEventUpdates, to event: inout FocusEvent) -> Bool {
        guard !updates.isEmpty else { return false }
        if let title = updates.title, title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        if let newTitle = updates.title?.trimmingCharacters(in: .whitespacesAndNewlines),
           !newTitle.isEmpty {
            event.title = newTitle
        }
        let cal = NovaTimeFormatter.calendar()
        if updates.dateString != nil || updates.timeString != nil || updates.endTimeString != nil {
            let date = updates.dateString ?? NovaTimeFormatter.formatISODate(from: event.startTime)
            let time = updates.timeString ?? NovaTimeFormatter.formatHourMinute(from: event.startTime)
            guard let newStart = NovaTimeFormatter.resolveDate(dateString: date, timeString: time) else { return false }
            let oldStart = event.startTime
            if let end = updates.endTimeString {
                guard let newEnd = NovaTimeFormatter.resolveEnd(timeString: end, after: newStart) else { return false }
                event.endTime = newEnd
                event.inferredDuration = false
            } else if let oldEnd = event.endTime, event.inferredDuration != true {
                let duration = oldEnd.timeIntervalSince(oldStart)
                guard duration > 0 else { return false }
                event.endTime = newStart.addingTimeInterval(duration)
            } else {
                event.endTime = cal.date(byAdding: .minute, value: 5, to: newStart)
            }
            event.startTime = newStart
        }
        if let loc = updates.location?.trimmingCharacters(in: .whitespacesAndNewlines) {
            event.location = loc.isEmpty ? nil : loc
        }
        if let alarm = updates.alarm { event.alarm = alarm ? true : nil }
        if let newOffsets = updates.reminderOffsets {
            let offsets = reachableAlerts(newOffsets, start: event.startTime, alarm: event.alarm == true)
            // Si no trae textos nuevos, los que tenía siguen en su aviso.
            event.reminderNotes = updates.reminderNotes ?? event.alertNotes(in: offsets)
            event.reminderOffsets = offsets
            // «No me avises de eso»: tampoco a la hora.
            if newOffsets.isEmpty { event.isReminder = nil; event.alarm = nil }
        }
        // Subtitle editable: nil = no tocar; "" explícito = quitar el actual
        // ("quítale el subtítulo al gym").
        if let newSubtitle = updates.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines) {
            event.subtitle = newSubtitle.isEmpty ? nil : newSubtitle
        }
        return true
    }

    /// Deja la regla y sus primeras fechas en un solo guardado: una hora que no existe o un disco
    /// lleno no dejan media serie.
    private func startRecurringEvent(
        payload: BackendEventCreate,
        recurrence: BackendRecurrence,
        userText: String,
        isMultiEventBatch: Bool = false,
        reviewedTiming: Bool = false
    ) -> SeriesStart {
        let calendar = Calendar.current
        guard let day = NovaTimeFormatter.resolveDate(dateString: recurrence.startDate ?? payload.dateString, timeString: payload.timeString),
              let rule = recurrence.rule(from: day, calendar: calendar), rule.until.map({ $0 >= calendar.startOfDay(for: rule.model.startTime) }) ?? true,
              // Cada vez es como cualquiera de las que vienen: la primera puede ser hoy, con su aviso ya pasado.
              let usual = calendar.date(byAdding: .day, value: 28, to: rule.model.startTime) else { return .failed }
        let single = BackendEventCreate(title: payload.title, timeString: payload.timeString,
            endTimeString: payload.endTimeString, dateString: NovaTimeFormatter.formatISODate(from: usual),
            section: payload.section, icon: payload.icon, reminderOffsets: payload.reminderOffsets,
            reminderNotes: payload.reminderNotes, location: payload.location, notes: payload.notes, subtitle: payload.subtitle,
            alarm: payload.alarm, endSaid: payload.endSaid)
        guard var model = makeEvent(from: single, userText: userText, isMultiEventBatch: isMultiEventBatch, reviewedTiming: reviewedTiming),
              let start = RepeatRule.moment(model.startTime, on: rule.model.startTime, calendar: calendar) else { return .failed }
        model.endTime = model.endTime.map { start.addingTimeInterval($0.timeIntervalSince(model.startTime)) }
        model.startTime = start
        let result = startSeries(rule.every, like: model, until: rule.until)
        if case .started(_, let added, _) = result { celebrate(added) }
        return result
    }

    private func celebrate(_ added: [FocusEvent]) {
        guard !added.isEmpty else { return }
        FocusTelemetry.recordFirstItem()
        if added.contains(where: { $0.isReminder == true || !($0.reminderOffsets?.isEmpty ?? true) }) {
            FocusTelemetry.record(.reminderCreated)
        }
        HapticManager.shared.success()
        if settings.novaMemoryEnabled {
            for title in Set(added.map(\.title)) { NovaMemoryStore.shared.passivelyLearnFromEvent(title: title) }
        }
    }

    /// The same transaction is used for local and remote recurring creations.
    private func commitPreparedNovaEvents(_ planned: [FocusEvent]) -> [FocusEvent]? {
        var newEvents: [FocusEvent] = []
        for event in planned {
            if !NovaActionNormalizer.isLikelyDuplicate(title: event.title, startTime: event.startTime,
                                                       existingEvents: events + newEvents) {
                newEvents.append(event)
            }
        }
        guard commitLocalMutation({
            events.append(contentsOf: newEvents)
            events.sort { $0.startTime < $1.startTime }
            for event in newEvents { enqueueSync(.event, id: event.id, operation: .upsert) }
        }) else { return nil }
        if !newEvents.isEmpty {
            requestSync()
            resyncAllLocalNotifications()
            celebrate(newEvents)
        }
        return newEvents
    }

    /// Mapeo conservador del `icon` del backend a `EventSection`.
    func sectionFromIcon(_ icon: String) -> EventSection? {
        let key = icon.lowercased()
        // Familia deporte/entrenamiento (directions_run, sports_*, pool…) →
        // .entrenamiento. Bug 2026-06-13: solo "fitness_center" matcheaba.
        if key.hasPrefix("sports_") { return .entrenamiento }
        switch key {
        case "fitness_center", "directions_run", "directions_bike",
             "directions_walk", "pool", "hiking", "sports":
                                        return .entrenamiento
        case "groups":                  return .reunion
        case "menu_book":               return .estudio
        case "work":                    return .foco
        case "alarm":                   return .reminder
        case "local_hospital",
             "shopping_cart", "cake",
             "flight", "account_balance",
             "restaurant":              return .personal
        // «event» es el ícono genérico del servidor: no dice qué tipo de
        // actividad es, así que decide el título. Antes se guardaba como
        // reunión y casi todo salía con el mismo color.
        default:                        return nil
        }
    }

    /// «mañana a las 17:00», «el jueves 24 a las 09:00», «el lunes 11 de enero a las 09:00».
    private func momentLabel(_ date: Date) -> String {
        "\(DateFormatters.dayWords(date)) a las \(DateFormatters.hourMinute.string(from: date))"
    }

    /// Parsea un `id` string del backend a UUID. Si no es UUID válido,
    /// devolvemos nil (el caller registra en `ignored`).
    private func parseEventId(_ raw: String) -> UUID? {
        UUID(uuidString: raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: - Nova

    struct NovaPendingProposal: Identifiable {
        let id = UUID()
        let summary: String
        /// Lo que lee el servidor para entender un ajuste («el sábado no puedo»).
        let actionLabels: [String]
        /// Lo que lee la persona, por día. Vacío cuando bastan las etiquetas.
        var lines: [ProposalLine] = []
        /// Las líneas que la persona sacó: lo demás se aplica igual.
        fileprivate(set) var leftOut: Set<Int> = []
        fileprivate let actions: [BackendAction]
        fileprivate let localIntents: [NovaIntent]
        /// Con el plan a la vista, el título ya dice qué revisar; al eliminar o sin plan hay que explicarlo.
        var needsSummary: Bool { lines.isEmpty || !localIntents.isEmpty }
        fileprivate let userText: String
        fileprivate let generation: UUID
        fileprivate var reviewedEvents: [FocusEvent] = []
        fileprivate var reviewedTasks: [FocusTask] = []
        fileprivate var localDeletionActions: [Int: BackendAction] = [:]
        fileprivate var actionIDs: [String] = []
        fileprivate var reviewedMemories: [NovaMemory]? = nil
        fileprivate var reviewedPlan: [ProposedTaskAction]? = nil

        /// Con varias cosas, cada una se puede sacar sin descartar el resto.
        var canLeaveOut: Bool { localIntents.isEmpty && actions.count > 1 && lines.count == actions.count }
        /// Las que siguen en pie, por su lugar.
        fileprivate var kept: [Int] { actions.indices.filter { !leftOut.contains($0) } }
        fileprivate func keptOnly<Value>(_ values: [Value]) -> [Value] { values.count == actions.count ? kept.map { values[$0] } : values }
    }

    private struct PendingNovaRequest: Codable {
        let id: UUID
        let textDigest: String
        let createdAt: Date
    }
    private static func digest(of text: String) -> String {
        SHA256.hash(data: Data(text.trimmingCharacters(in: .whitespacesAndNewlines).utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private var lastNovaSubmission: (text: String, timestamp: Date)?

    /// Retry identity contains no extra copy of a prompt and is scoped by the
    /// same local partition as the user's conversation and data.
    /// Dura unos minutos: la respuesta que guarda el servidor trae las horas de entonces, y
    /// un «recuérdame en 10 minutos» reintentado más tarde quedaba en una hora que ya pasó.
    /// Si una parte alcanzó a guardarse, sigue siendo el mismo envío para no repetirla.
    func prepareNovaRequestID(for text: String, now: Date = Date()) -> UUID? {
        let digest = Self.digest(of: text)
        if let pending = FocusLocalStore.load(PendingNovaRequest.self, forKey: .novaPendingRequest), pending.textDigest == digest {
            let age = now.timeIntervalSince(pending.createdAt), id = pending.id.uuidString.lowercased()
            if age < 3 * 60 || age < 24 * 3600 && novaAppliedActionIDs.contains(where: { $0.hasPrefix(id) }) { return pending.id }
        }
        let pending = PendingNovaRequest(id: UUID(), textDigest: digest, createdAt: Date())
        guard FocusLocalStore.saveSync(pending, forKey: .novaPendingRequest) else { return nil }
        return pending.id
    }

    @Published private(set) var novaPendingProposal: NovaPendingProposal?
    @Published private(set) var novaErrorMessage: String?
    @Published private(set) var novaLastFailedInput: String?
    @Published private(set) var novaConsentPendingText: String?
    /// Lo que alguien sin cuenta intentó enviar. No es un error que se pueda
    /// reintentar: la tarjeta explica que la conversación necesita cuenta y
    /// ofrece crearla o guardar el texto tal cual como pendiente.
    @Published private(set) var novaAccountGateText: String?
    /// Borrador de quien pasa de «sin cuenta» a iniciar sesión desde esa
    /// tarjeta. Vive solo en memoria; lo recoge el campo de Hoy al volver y se
    /// olvida en cuanto la persona lo edita o lo envía.
    private(set) var carriedDraft: String?
    /// Cambios de cuenta desde que se guardó: sobrevive solo al que lleva de
    /// «sin cuenta» a la cuenta que se está creando.
    private var carriedDraftAccountChanges = 0
    private var novaRequestTask: Task<Void, Never>?
    private var novaRequestID: UUID?

    // MARK: - Su ciudad

    /// En qué va la oferta de usar la ubicación del iPhone, debajo de una recomendación.
    enum CityOffer: Equatable { case offered, searching, denied, unavailable }
    @Published private(set) var cityOffer: CityOffer?
    /// Es del iPhone: quien dijo «Ahora no» no vuelve a verla en el chat.
    static let cityDeclinedKey = "focus.v1.city.declined"

    /// Todavía no sabe dónde vive la persona. El asistente no le pide que lo escriba: para eso está la oferta.
    private var lacksCity: Bool { settings.novaMemoryEnabled && AboutMe(NovaMemoryStore.shared.activeMemories).known[.lugar] == nil }
    /// A quien dijo «Ahora no», o que no en el permiso de Apple, no se le insiste.
    var canLocateCity: Bool {
        lacksCity && !HomeCity.shared.isDenied && !UserDefaults.standard.bool(forKey: Self.cityDeclinedKey)
    }

    /// Muestra el permiso de Apple, guarda la ciudad y sigue la conversación con ella.
    func useMyCity() {
        guard let cityOffer, cityOffer != .searching else { return }
        self.cityOffer = .searching
        let generation = accountGeneration
        Task { [weak self] in
            let answer = await HomeCity.shared.find()
            guard let self, self.accountGeneration == generation else { return }
            guard case .found(let city) = answer, (try? NovaMemoryStore.shared.answer(.lugar, options: [], own: city)) != nil else {
                if self.cityOffer == .searching { self.cityOffer = answer == .denied ? .denied : .unavailable }
                return
            }
            // Mientras buscaba pudo escribir otra cosa: entonces solo queda guardada.
            guard self.cityOffer == .searching, !self.isNovaTyping, self.novaPendingProposal == nil else { return self.cityOffer = nil }
            self.cityOffer = nil
            let message = "Vivo en \(AboutMe(NovaMemoryStore.shared.activeMemories).city ?? city)"
            #if DEBUG
            if HilantePresentationFixture.submitIfNeeded(in: self, text: message) { return }
            #endif
            self.sendNovaMessage(message)
        }
    }

    func declineCity() {
        cityOffer = nil
        UserDefaults.standard.set(true, forKey: Self.cityDeclinedKey)
    }

    /// Va a Ajustes a dar el permiso: al volver, la oferta sigue ahí.
    func reofferCity() { cityOffer = .offered }

    /// Envía ahora o, si Focus está respondiendo, apenas termine.
    func sendNovaMessageWhenFree(_ text: String) {
        let trimmed = SaidPairs.apart(text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard isNovaTyping else { return sendNovaMessage(trimmed) }
        novaWaitingTextSent = nil
        novaWaitingText = trimmed.isEmpty ? nil : trimmed
    }

    /// La persona volvió a editarlo: ahora sale cuando ella lo envíe.
    func holdWaitingMessage() { novaWaitingText = nil }

    private func sendWaitingMessage() {
        guard !isNovaTyping, let text = novaWaitingText else { return }
        // Si lo anterior falló, primero se resuelve eso: este texto sigue en su campo.
        if novaErrorMessage == nil {
            #if DEBUG
            if HilantePresentationFixture.submitIfNeeded(in: self, text: text) {
                novaWaitingTextSent = text
                novaWaitingText = nil
                return
            }
            #endif
            sendNovaMessage(text)
            if novaMessages.last(where: { $0.role == .user })?.content == text { novaWaitingTextSent = text }
        }
        novaWaitingText = nil
    }

    func cancelNovaRequest(preservingProposal: Bool = false, preservingInput: Bool = false) {
        novaWaitingText = nil
        let cancelledInput = preservingInput && isNovaTyping
            ? novaMessages.last(where: { $0.role == .user })?.content : nil
        novaRequestTask?.cancel()
        novaRequestTask = nil
        novaRequestID = nil
        if !preservingProposal { novaPendingProposal = nil; FocusLocalStore.clear(.novaOffer) }
        novaErrorMessage = nil
        novaLastFailedInput = cancelledInput
        novaRetriedText = nil
        novaConsentPendingText = nil
        lastNovaSubmission = nil
        currentNovaActionID = nil
        FocusLocalStore.clear(.novaPendingRequest)
        isNovaTyping = false
    }

    /// «Descartar»: la tarjeta se va, y el texto también de su campo.
    func discardFailedMessage() {
        guard !isNovaTyping, let text = novaLastFailedInput else { return }
        // De una propuesta perdida se guarda el pedido con sus ajustes: no es igual al último mensaje.
        if let sent = unansweredIndex, sent + 1 < novaMessages.count,
           novaMessages[sent].content == text || novaMessages[sent + 1].content == novaErrorMessage {
            novaMessages[sent + 1].failed = nil
            persistNovaMessages()
        }
        FocusLocalStore.clear(.novaOffer)
        forgetDraft(text)
        FocusLocalStore.clear(.novaPendingRequest)
        novaErrorMessage = nil
        novaLastFailedInput = nil
        novaRetriedText = text
    }

    func retryNovaMessage() {
        guard let text = novaLastFailedInput else { return }
        sendNovaMessage(text, retrying: true)
        novaRetriedText = isNovaTyping ? text : nil
    }

    /// Acción manual: guarda el texto pendiente tal cual, sin interpretarlo.
    /// Un texto largo queda entero en las notas y su inicio como título.
    @discardableResult
    func saveAccountGateTextAsTask() -> Bool {
        guard let text = novaAccountGateText, keepAsTask(text) else { return false }
        novaAccountGateText = nil
        novaLastFailedInput = nil
        return true
    }

    /// Tal cual lo escribió. Igual que una tarea creada a mano sin fecha: va a «Algún día».
    private func keepAsTask(_ text: String) -> Bool {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        let title = flat.count > 140 ? String(flat.prefix(140)).trimmingCharacters(in: .whitespaces) + "…" : flat
        return addTask(FocusTask(title: title, notes: flat.count > 140 ? text : nil, category: .algunDia))
    }

    /// Se acabaron los mensajes de hoy: lo que escribió queda anotado en vez de esperar en el campo.
    func saveFailedMessageAsTask() -> Bool {
        guard !isNovaTyping, let text = novaLastFailedInput, let error = novaErrorMessage, keepAsTask(text) else { return false }
        discardFailedMessage()
        // En la conversación queda dónde está lo que pidió, y no solo que no se pudo.
        if let told = novaMessages.lastIndex(where: { $0.role == .nova && $0.content == error }) {
            novaMessages[told].content = NovaQuotaDetails.outOfMessages + " Esto lo dejé en Tareas, tal como lo escribiste."
            persistNovaMessages()
        }
        return true
    }

    /// Recién tiene Focus Plus: lo que había quedado esperando cupo sigue ahora, sin pedírselo otra vez.
    func planImproved() {
        if updateErrands({ Errands.wake(&$0) }) { workOnErrands() }
        if let error = novaErrorMessage, NovaQuotaDetails.afterOutOfMessages(error) != nil { retryNovaMessage() }
    }

    func dismissAccountGate() {
        guard novaAccountGateText != nil else { return }
        novaAccountGateText = nil
    }

    /// Antes de abrir el inicio de sesión desde la tarjeta: lo escrito vuelve
    /// al campo cuando la persona regresa, con cuenta o sin ella.
    func holdAccountGateDraftForSignIn() {
        carriedDraft = novaAccountGateText
        carriedDraftAccountChanges = 0
    }

    func forgetCarriedDraft() {
        carriedDraft = nil
    }

    /// Lo escrito o dictado que aún no se envía, por campo. Si iOS cierra la app,
    /// vuelve a su lugar: hablar un minuto y perderlo no puede pasar.
    private var unsentDrafts: [String: String]?
    /// El campo de Hoy y el de la conversación.
    static let messageFields = ["capture", "nova"]

    func keepDraft(_ text: String, in field: String) {
        var drafts = unsentDrafts ?? FocusLocalStore.load([String: String].self, forKey: .unsentDrafts) ?? [:]
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        defer { unsentDrafts = drafts }
        guard (drafts[field] ?? "") != value else { return }
        drafts[field] = value.isEmpty ? nil : value
        if drafts.isEmpty { FocusLocalStore.clear(.unsentDrafts) } else { FocusLocalStore.save(drafts, forKey: .unsentDrafts) }
    }

    /// Lo que hay ahora en cada campo, para guardarlo si la pantalla se va a ir.
    private var fieldTexts: [String: String] = [:]
    func noteText(_ text: String, in field: String) { fieldTexts[field] = text }

    /// Cuándo se tocó crear la cuenta o entrar, sin cuenta: lo escrito va con la que se abra enseguida.
    static let signInDraftsKey = "focus.v2.signInDrafts"

    /// El inicio de sesión reemplaza las pantallas: lo escrito sin enviar espera en su campo,
    /// también si iOS cierra la app mientras la persona busca el código en su correo.
    func holdDraftsForSignIn(now: Date = Date()) {
        let first = Self.messageFields[0]
        func text(in field: String) -> String { (fieldTexts[field] ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        for field in Self.messageFields where !text(in: field).isEmpty {
            // Lo que se intentó enviar vuelve una vez, al campo de Hoy si está libre.
            if field != first, text(in: first).isEmpty, text(in: field) == carriedDraft { keepDraft("", in: field) }
            else { keepDraft(text(in: field), in: field) }
        }
        if let carriedDraft, text(in: first).isEmpty { keepDraft(carriedDraft, in: first) }
        FocusLocalStore.flush()
        if activeAccountID == nil { UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.signInDraftsKey) }
    }

    /// Solo los de quien acaba de pedir entrar: el iPhone puede ser de otra persona.
    private func justAskedToSignIn(for account: UUID?, now: Date = Date()) -> Bool {
        guard activeAccountID == nil, account != nil else { return false }
        let asked = UserDefaults.standard.double(forKey: Self.signInDraftsKey)
        UserDefaults.standard.removeObject(forKey: Self.signInDraftsKey)
        return (0..<3600).contains(now.timeIntervalSince1970 - asked)
    }

    private func takeGuestDrafts() -> [String: String] {
        let drafts = FocusLocalStore.load([String: String].self, forKey: .unsentDrafts) ?? [:]
        FocusLocalStore.clear(.unsentDrafts)
        return drafts
    }

    private func forgetDraft(_ text: String) {
        let drafts = unsentDrafts ?? FocusLocalStore.load([String: String].self, forKey: .unsentDrafts) ?? [:]
        for (field, draft) in drafts where SaidPairs.apart(draft) == text { keepDraft("", in: field) }
    }

    func unsentDraft(in field: String) -> String? {
        if unsentDrafts == nil { unsentDrafts = FocusLocalStore.load([String: String].self, forKey: .unsentDrafts) ?? [:] }
        guard let draft = unsentDrafts?[field] else { return nil }
        // Lo que ya salió no vuelve al campo; lo que falló o se canceló, sí.
        let said = SaidPairs.apart(draft)
        if !isNovaTyping, said == unansweredMessage { return draft }
        return novaMessages.suffix(10).contains { $0.role == .user && $0.content == said } ? nil : draft
    }

    func resumeNovaMessageAfterConsent() {
        guard NovaAIConsent.granted, let text = novaConsentPendingText else { return }
        novaConsentPendingText = nil
        sendNovaMessage(text, retrying: true, recordTelemetry: false)
    }

    func cancelNovaConsentRequest() {
        novaConsentPendingText = nil
        lastNovaSubmission = nil
    }

    /// Saca una línea de la propuesta, o la vuelve a sumar.
    func toggleProposalLine(_ id: Int) {
        guard !isNovaTyping, let proposal = novaPendingProposal, proposal.canLeaveOut, proposal.actions.indices.contains(id) else { return }
        novaPendingProposal?.leftOut.formSymmetricDifference([id])
    }

    func cancelNovaProposal() {
        guard novaPendingProposal != nil else { return }
        novaPendingProposal = nil
        FocusLocalStore.clear(.novaOffer)
        FocusLocalStore.clear(.novaPendingRequest)
        appendNovaReply("De acuerdo. No apliqué la propuesta.")
    }

    /// «Aplícala y anota comprar leche», «no, gracias. ¿Qué tengo mañana?»: primero la propuesta, y después lo demás como
    /// si lo hubiera dicho aparte. Si las dos cosas quedan guardadas, es un solo recibo.
    private func decideNovaProposal(_ decision: NovaService.ProposalDecision.Decision, then rest: NovaService.Result?, userText: String) {
        switch decision {
        case .confirm: confirmNovaProposal(holdsReceipt: rest != nil)
        case .discard: cancelNovaProposal()
        }
        guard var rest else { return }
        rest.proposalDecision = nil
        receiveNovaResult(rest, userText: userText)
        tellHeldReceipt()
    }

    /// Lo que ya se aplicó de la propuesta y espera a lo demás para contarse junto.
    private var heldReceipt: (outcome: NovaApplyOutcome, userText: String)?

    private func tellHeldReceipt() {
        guard let held = heldReceipt else { return }
        heldReceipt = nil
        tellNovaOutcome(held.outcome, userText: held.userText)
    }

    func confirmNovaProposal(holdsReceipt: Bool = false) {
        guard !isNovaTyping, let proposal = novaPendingProposal else { return }
        // Sacó todo: no queda nada que aplicar.
        guard proposal.actions.isEmpty || !proposal.kept.isEmpty else { return cancelNovaProposal() }
        novaPendingProposal = nil
        FocusLocalStore.clear(.novaOffer)
        guard proposal.generation == accountGeneration else { return }
        let actions = proposal.keptOnly(proposal.actions), targets = Set(actions.compactMap(\.target))
        /// Lo que sacó ya no importa si cambió.
        func matters(_ id: UUID) -> Bool { proposal.leftOut.isEmpty || targets.contains(id) }
        if let memories = proposal.reviewedMemories, memories != NovaMemoryStore.shared.activeMemories {
            failNova("La memoria cambió desde que revisaste la propuesta. Vuelve a pedir el cambio para revisarlo.", input: proposal.userText)
            return
        }
        if let plan = proposal.reviewedPlan { novaContext.pendingActionPlan = plan }
        guard proposal.reviewedEvents.filter({ matters($0.id) }).allSatisfy(isStillTheSame), proposal.reviewedTasks.filter({ matters($0.id) }).allSatisfy(isStillTheSame) else {
            failNova("Los elementos cambiaron desde que revisaste la propuesta. Vuelve a pedir el cambio para confirmar la versión actual.", input: proposal.userText)
            FocusLocalStore.clear(.novaPendingRequest)
            return
        }
        if proposal.localIntents.isEmpty {
            let outcome = applyBackendActions(actions, userText: proposal.userText, actionIDs: proposal.keptOnly(proposal.actionIDs), reviewedTiming: true)
            if holdsReceipt, outcome.didMutate, !outcome.ignored.contains(where: { $0.contains("persistence_failed") }) {
                heldReceipt = (outcome, proposal.userText)
            } else {
                tellNovaOutcome(outcome, userText: proposal.userText)
            }
        } else {
            executeLocalNovaIntents(proposal.localIntents, userText: proposal.userText, confirmed: true,
                                   frozenDeletions: proposal.localDeletionActions)
        }
        if novaErrorMessage == nil { FocusLocalStore.clear(.novaPendingRequest) }
    }

    private func addCalendar(_ address: CalendarAddress, said: String) {
        novaErrorMessage = nil
        novaLastFailedInput = nil
        forgetDraft(said)
        novaMessages.append(NovaMessage(role: .user, content: address.hidden(in: said)))
        persistNovaMessages()
        let requestID = UUID(), generation = accountGeneration
        novaRequestID = requestID
        isNovaTyping = true
        novaRequestTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.novaRequestID == requestID { (self.isNovaTyping, self.novaRequestTask, self.novaRequestID) = (false, nil, nil) }
            }
            let reply: String
            do { reply = self.links.told(try await self.links.add(address)) } catch { reply = (error as? LinkedCalendars.Problem ?? .unavailable).text }
            guard !Task.isCancelled, self.accountGeneration == generation else { return }
            self.appendNovaReply(reply)
        }
    }

    func appendNovaReply(_ reply: String, actionLabels: [String] = [], failed: Bool? = nil, isShownInHoy: Bool = true,
                         done: String? = nil, mustBeRead: Bool = false, letter: Letter? = nil) {
        // Lo demás terminó en una pregunta o en otra propuesta: antes va el recibo de lo que aplicó.
        tellHeldReceipt()
        let message = NovaMessage(role: .nova, content: reply, actionLabels: actionLabels, failed: failed, done: done, mustBeRead: mustBeRead ? true : nil,
                                  letter: letter)
        if !isShownInHoy { replyToAButton = message.id }
        novaMessages.append(message)
        persistNovaMessages()
    }

    /// `savedSome`: una parte sí se guardó. Ese texto es el único que lo cuenta,
    /// así que se queda en la conversación aunque se reintente.
    private func failNova(_ message: String, input: String, savedSome: Bool = false) {
        FocusTelemetry.record(.novaActionFailure)
        novaErrorMessage = message
        novaLastFailedInput = input
        novaRetriedText = nil
        appendNovaReply(message, failed: savedSome ? nil : true)
    }

    /// Sin cuenta, o con la sesión cerrada, no hay nada que reintentar ni que dejar en
    /// el historial: se conserva lo escrito y se ofrecen dos salidas.
    private func askToSignIn(keeping text: String) {
        if novaMessages.last?.role == .user, novaMessages.last?.content == text {
            novaMessages.removeLast()
            persistNovaMessages()
        }
        novaAccountGateText = text
        novaLastFailedInput = text
        novaRetriedText = nil
    }

    /// Both capture surfaces use this single execution boundary. A reply is
    /// a plan until its mode, arguments and account snapshot have been checked.
    func sendNovaMessage(_ text: String) {
        // «Entre una y dos», que el dictado escribe «entre 1:02», sale como se dijo venga de donde venga.
        let trimmed = SaidPairs.apart(text).trimmingCharacters(in: .whitespacesAndNewlines)
        // Mandar otra vez lo que quedó sin respuesta, con la flecha del campo, es
        // reintentarlo: no se repite en la conversación.
        guard !trimmed.isEmpty, !isNovaTyping, trimmed == unansweredMessage else { return sendNovaMessage(trimmed, retrying: false) }
        sendNovaMessage(trimmed, retrying: true)
        novaRetriedText = isNovaTyping ? trimmed : nil
    }

    private func sendNovaMessage(_ text: String, retrying: Bool, recordTelemetry: Bool = true) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isNovaTyping else { return }
        guard trimmed.utf16.count <= NovaService.maximumMessageLength else {
            novaErrorMessage = "El mensaje es demasiado largo. Acórtalo un poco."
            novaLastFailedInput = trimmed
            return
        }
        // Una respuesta corta a una propuesta de Hilante se resuelve en el iPhone.
        if !retrying, novaPendingProposal == nil, let initiative = pendingHilanteInitiative,
           answersInitiative(initiative), let accepts = HilanteInitiativePlanner.decision(in: trimmed, to: initiative.proposal) {
            novaErrorMessage = nil
            novaLastFailedInput = nil
            novaMessages.append(NovaMessage(role: .user, content: trimmed))
            persistNovaMessages()
            if accepts { acceptHilanteInitiative(initiative.id, written: true) }
            else { dismissHilanteInitiative(initiative.id, reply: "De acuerdo, lo dejo como está.") }
            return
        }
        // «Organízame el día», sin más: lo arma el iPhone, al instante y sin gastar un mensaje. Sin nada que acomodar, se conversa.
        if !retrying, novaPendingProposal == nil, let ask = DayAsk(trimmed), let reply = takeDayPlan(ask) {
            novaErrorMessage = nil
            novaLastFailedInput = nil
            forgetDraft(trimmed)
            novaMessages.append(NovaMessage(role: .user, content: trimmed))
            persistNovaMessages()
            appendNovaReply(reply, isShownInHoy: false)
            return
        }
        // «Este es mi calendario: https://…»: el enlace es secreto. Lo lee el iPhone; ni la conversación ni la IA lo ven.
        if let address = CalendarAddress.found(in: trimmed) { return addCalendar(address, said: trimmed) }
        // «Borra a Ana de todo»: dónde está ya lo sabe el iPhone. Lo muestra, y se borra al confirmar.
        if !retrying, novaPendingProposal == nil, let result = takeLeaving(trimmed) {
            novaErrorMessage = nil
            novaLastFailedInput = nil
            forgetDraft(trimmed)
            novaMessages.append(NovaMessage(role: .user, content: trimmed))
            persistNovaMessages()
            receiveNovaResult(result, userText: trimmed)
            return
        }
        // «Dejé las llaves en el bolso», «Ana me debe 10 lucas», «tengo 20 minutos»: lo lleva el iPhone.
        if !retrying, novaPendingProposal == nil, let reply = takeHandy(trimmed) {
            novaErrorMessage = nil
            novaLastFailedInput = nil
            forgetDraft(trimmed)
            novaMessages.append(NovaMessage(role: .user, content: trimmed))
            persistNovaMessages()
            appendNovaReply(reply)
            return
        }
        // «Llama a mi mamá», «llévame al dentista»: es abrir otra app, y nada más.
        // Focus Plus, solo para quien lo puede ver: a los demás les contesta el asistente.
        if !retrying, novaPendingProposal == nil, let door = AppDoor(trimmed), door != .page(.plus) || PlusStore.shared.isShown {
            let reply = takeDoor(door)
            novaErrorMessage = nil
            novaLastFailedInput = nil
            forgetDraft(trimmed)
            novaMessages.append(NovaMessage(role: .user, content: trimmed))
            persistNovaMessages()
            appendNovaReply(reply)
            return
        }
        let pendingProposalContext = novaPendingProposal.flatMap { proposal in
            proposal.localIntents.isEmpty
                ? NovaService.PendingProposal(id: proposal.id.uuidString, originalRequest: proposal.userText, actions: proposal.keptOnly(proposal.actions))
                : nil
        }
        let pendingReviewContext = novaPendingProposal.map {
            NovaService.PendingReview(id: $0.id.uuidString, originalRequest: $0.userText, actionLabels: $0.keptOnly($0.actionLabels))
        }
        if !retrying, let last = lastNovaSubmission, last.text == trimmed,
           Date().timeIntervalSince(last.timestamp) < 0.8 { return }
        lastNovaSubmission = (trimmed, Date())
        if let pending = FocusLocalStore.load(PendingNovaRequest.self, forKey: .novaPendingRequest) {
            // Con una propuesta abierta, decir lo mismo otra vez («ponlo más tarde») es un
            // pedido nuevo: con la misma identidad volvía la respuesta anterior, que falla.
            if pending.textDigest != Self.digest(of: trimmed) || (!retrying && novaPendingProposal != nil) {
                FocusLocalStore.clear(.novaPendingRequest)
            }
        }
        // Reintentar tampoco deja el mensaje dos veces con el error en medio: ese
        // aviso se retira y la respuesta llega debajo de lo que la persona escribió,
        // que pasa a ser de ahora.
        if retrying, let sent = unansweredIndex, novaMessages[sent].content == trimmed {
            var conversation = novaMessages
            if sent + 1 < conversation.count { conversation.remove(at: sent + 1) }
            var message = conversation.remove(at: sent)
            message.timestamp = Date()
            conversation.append(message)
            novaMessages = conversation
            persistNovaMessages()
        }
        novaErrorMessage = nil
        novaLastFailedInput = nil
        novaAccountGateText = nil
        carriedDraft = nil
        if recordTelemetry { FocusTelemetry.record(.novaRequest) }
        // Reintentar tras un corte no repite el mensaje que quedó al final.
        let alreadyShown = retrying && novaMessages.last?.role == .user && novaMessages.last?.content == trimmed
        let history = novaMessages.dropLast(alreadyShown ? 1 : 0).suffix(20).map {
            NovaService.HistoryEntry(role: $0.role == .user ? .user : .assistant, content: WebLinks.removed(from: $0.said), at: $0.timestamp)
        }
        let lastLetter = novaMessages.dropLast(alreadyShown ? 1 : 0).last { $0.role == .nova }?.letter.map { $0.to ?? "" }
        if !alreadyShown {
            novaMessages.append(NovaMessage(role: .user, content: trimmed))
            persistNovaMessages()
        }
        HapticManager.shared.tap()

        // All conversational interpretation, including memory and short follow-ups,
        // belongs to OpenAI. Local code validates the returned plan and persistence.
        NovaRouteTrace.selected(.init(route: .remoteAI, reason: "openai_required"))
        guard syncCredentials != nil, !sessionEnded else { return askToSignIn(keeping: trimmed) }
        guard NovaAIConsent.granted else {
            if novaMessages.last?.role == .user, novaMessages.last?.content == trimmed {
                novaMessages.removeLast()
                persistNovaMessages()
            }
            novaConsentPendingText = trimmed
            novaErrorMessage = nil
            novaLastFailedInput = nil
            return
        }
        detectAndPromoteMentions(in: trimmed)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let discussedIds = novaContext.freshDiscussedEvents.map(\.eventId)
        let generation = accountGeneration
        guard let credentials = syncCredentials else { return }
        guard NovaAIConsent.granted else {
            failNova("Para usar la IA, revisa y acepta cómo se procesan tus mensajes en Ajustes.", input: trimmed)
            return
        }
        guard let requestID = prepareNovaRequestID(for: trimmed) else {
            failNova("No pude guardar la solicitud en este iPhone. Libera espacio e inténtalo de nuevo.", input: trimmed)
            return
        }
        // Ya salió: su borrador no puede reaparecer más tarde en ninguno de los dos campos.
        forgetDraft(trimmed)
        let soon = today.addingTimeInterval(8 * 86_400), sentEvents = Self.agendaToSend(assistantEvents, discussed: Set(discussedIds), now: Date(), calendar: calendar)
        let taskQuery = (trimmed + " " + (novaMessages.suffix(3).map(\.content).joined(separator: " ")))
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_CL"))
        func taskRelevance(_ task: FocusTask) -> Int {
            let words = task.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_CL"))
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).filter { $0.count >= 3 }
            return words.filter { taskQuery.contains($0) }.count
        }
        // Lo recién terminado también va: «no, todavía no lo hago» lo vuelve a abrir.
        let sentTasks = Array(tasks.filter { !$0.done || ($0.doneAt.map { Date().timeIntervalSince($0) < 600 } ?? false) }.sorted {
            let leftScore = taskRelevance($0), rightScore = taskRelevance($1)
            if leftScore != rightScore { return leftScore > rightScore }
            if $0.dueDate != $1.dueDate { return ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
            return $0.id.uuidString < $1.id.uuidString
        }.prefix(50))
        // Lo que ya dio por hecho estos días: «al final no la saqué» lo vuelve a abrir, y «¿qué hice hoy?» lo cuenta.
        let sentDone = Array(events.filter { $0.status == .done && $0.startTime >= today.addingTimeInterval(-86_400) && $0.startTime < soon }
            .sorted { abs($0.startTime.timeIntervalSinceNow) < abs($1.startTime.timeIntervalSinceNow) }.prefix(12))
        isNovaTyping = true
        novaRequestID = requestID
        // Enviar y salir de la app, o bloquear el iPhone, no corta la respuesta.
        let extraTime = BackgroundTime("Respuesta de Focus")
        novaRequestTask = Task { [weak self] in
            defer { extraTime.end() }
            guard let self else { return }
            defer {
                if self.novaRequestID == requestID {
                    self.isNovaTyping = false
                    self.novaRequestTask = nil
                    self.novaRequestID = nil
                    // «Sigue a Colo-Colo»: lo mira ahora, no mañana.
                    self.lookAtNewTopics()
                    // Un encargo que llegó mientras conversaban esperaba su turno para contarlo.
                    self.tellErrands()
                }
            }
            // Lo que venga al caso de las otras apps que la persona conectó, y de lo que ya pasó.
            let said = Array(history.filter { $0.role == .user }.map(\.content).reversed())
            async let earlier = pendingProposalContext == nil && pendingReviewContext == nil ? self.pastContext(for: trimmed, before: said) : nil
            let connected = await connections.context(
                for: trimmed, previous: said.first,
                calendarShared: self.settings.systemCalendarOn && self.settings.assistantUsesCalendar == true, allDay: self.allDayItems())
            let past = await earlier
            // A un aviso que acaba de sonar se le contesta sin nombrarlo.
            let heard = self.schedulesNotifications ? await LocalNotificationService.shared.lastHeard(owner: self.widgetOwner) : nil
            guard !Task.isCancelled, self.accountGeneration == generation, self.novaRequestID == requestID else { return }
            do {
                var request = NovaService.Request(
                    message: trimmed, events: sentEvents,
                    tasks: sentTasks, history: history,
                    accessToken: credentials.accessToken,
                    personality: NovaService.Personality(rawValue: self.settings.novaPersonality.rawValue) ?? .focus, manner: self.manner,
                    surface: .novaChat, discussedEventIds: discussedIds,
                    userMemories: self.sessionLines() + self.placeLines() + self.modeLines() + Errands.lines(self.errands, now: NovaResponder.referenceNow) + (self.settings.novaMemoryEnabled
                        ? Birthdays.context(for: trimmed, in: self.birthdayBook, now: NovaResponder.referenceNow)
                            + NovaMemoryStore.shared.contextForRequest(trimmed) : []), requestID: requestID,
                    pendingProposal: pendingProposalContext, pendingReview: pendingReviewContext, connected: connected, past: past,
                    canLocate: self.lacksCity, repeats: self.repeatRules ?? [],
                    alerts: .init(on: self.settings.remindersEnabled && !self.notificationsDenied, denied: self.settings.remindersEnabled && self.notificationsDenied,
                                  standard: self.settings.eventAlerts.offsets, last: heard),
                    doneEvents: sentDone, lastLetter: lastLetter
                )
                let result: NovaService.Result
                do {
                    result = try await self.novaTransport(request)
                } catch NovaServiceError.unauthorized where self.renewAccessToken != nil {
                    // El permiso dura una hora. Si venció, se renueva y el mismo
                    // mensaje sale igual: la persona no tiene que hacer nada.
                    guard let fresh = await self.renewAccessToken?(request.accessToken) else {
                        throw self.syncCredentials == nil || self.sessionEnded ? NovaServiceError.unauthorized
                            : NovaServiceError.network(URLError(.userAuthenticationRequired))
                    }
                    request.accessToken = fresh
                    result = try await self.novaTransport(request)
                }
                guard !Task.isCancelled, self.accountGeneration == generation,
                      self.novaRequestID == requestID else { return }
                guard self.novaTargetsUnchanged(result, requestID: requestID, sentEvents: sentEvents + sentDone, sentTasks: sentTasks) else {
                    self.failNova("Los elementos cambiaron mientras preparaba la respuesta. Conservé tus cambios; vuelve a pedir la acción para usar la versión actual.", input: trimmed)
                    FocusLocalStore.clear(.novaPendingRequest)
                    return
                }
                if let decision = result.proposalDecision {
                    // «Aplícala y anota comprar leche»: además de contestarla, trae lo demás.
                    let saysMore = !result.actions.isEmpty || !result.proposedActions.isEmpty || !result.reply.isEmpty
                    guard let sent = pendingReviewContext,
                          decision.id.lowercased() == sent.id.lowercased(),
                          self.novaPendingProposal?.id.uuidString.lowercased() == sent.id.lowercased(),
                          !result.smartActionsBlocked, saysMore || (!result.shouldAskUser && result.confidence >= 0.8) else {
                        self.failNova("La propuesta cambió. Revisa la versión actual antes de aplicarla.", input: trimmed)
                        return
                    }
                    self.isNovaTyping = false
                    self.decideNovaProposal(decision.decision, then: saysMore ? result : nil, userText: trimmed)
                } else {
                    self.receiveNovaResult(result, userText: trimmed)
                }
            } catch {
                guard !Task.isCancelled, self.accountGeneration == generation,
                      self.novaRequestID == requestID else { return }
                if let error = error as? NovaServiceError,
                   case .completedRetryableRequest(let completedID) = error, completedID == requestID {
                    // Only a verified terminal response releases this identity.
                    // A fresh paid attempt still requires the user's retry tap.
                    FocusLocalStore.clear(.novaPendingRequest)
                }
                if case NovaServiceError.unauthorized = error, self.sessionEnded { return self.askToSignIn(keeping: trimmed) }
                let message = (error as? NovaServiceError)?.errorDescription
                    ?? "No pude terminar la solicitud. Vuelve a intentarlo."
                self.failNova(message, input: trimmed)
            }
        }
    }

    /// Si algo sigue como lo vio la persona. Lo recién creado sube a la nube y
    /// vuelve con diferencias que nadie ve (fracciones de segundo, «no» por
    /// vacío, el origen): eso no es un cambio y no puede botar un «mejor a las 6»
    /// ni un «bórrala» dichos a los pocos segundos.
    private func isStillTheSame(_ seen: FocusEvent) -> Bool {
        guard let now = assistantEvent(seen.id) else { return false }
        let gap = { (a: Date?, b: Date?) in abs((a ?? .distantPast).timeIntervalSince(b ?? .distantPast)) }
        return now.title == seen.title && gap(now.startTime, seen.startTime) < 1 && gap(now.endTime, seen.endTime) < 1
            && now.status == seen.status && (now.subtitle ?? "") == (seen.subtitle ?? "")
            && (now.location ?? "") == (seen.location ?? "") && (now.notes ?? "") == (seen.notes ?? "")
            && (now.isReminder == true) == (seen.isReminder == true) && (now.reminderOffsets ?? []) == (seen.reminderOffsets ?? [])
    }

    private func isStillTheSame(_ seen: FocusTask) -> Bool {
        guard let now = tasks.first(where: { $0.id == seen.id }) else { return false }
        let clock = { (date: Date?) in date.map { Calendar.current.dateComponents([.hour, .minute], from: $0) } }
        return now.title == seen.title && now.done == seen.done && now.priority == seen.priority && (now.notes ?? "") == (seen.notes ?? "")
            && now.dueDate.map(Calendar.current.startOfDay) == seen.dueDate.map(Calendar.current.startOfDay)
            && clock(now.dueTime) == clock(seen.dueTime) && now.subtasks == seen.subtasks
    }

    private func novaTargetsUnchanged(_ result: NovaService.Result, requestID: UUID,
                                      sentEvents: [FocusEvent], sentTasks: [FocusTask]) -> Bool {
        let actions = result.mode == .proposal ? result.proposedActions : result.actions
        for (index, action) in actions.enumerated() {
            if novaAppliedActionIDs.contains(requestID.uuidString.lowercased() + ":" + String(index)) { continue }
            switch action {
            case .editEvent(let raw, _), .deleteEvent(let raw), .editSeries(let raw, _, _), .deleteSeries(let raw, _), .completeEvent(let raw, _):
                guard let id = UUID(uuidString: raw), let sent = sentEvents.first(where: { $0.id == id }),
                      isStillTheSame(sent) else { return false }
            case .editTask(let raw, _), .completeTask(let raw, _), .toggleTask(let raw), .deleteTask(let raw):
                guard let id = UUID(uuidString: raw), let sent = sentTasks.first(where: { $0.id == id }),
                      isStillTheSame(sent) else { return false }
            default: break
            }
        }
        return true
    }

    func receiveNovaResult(_ result: NovaService.Result, userText: String) {
        cityOffer = result.wantsCity && canLocateCity ? .offered : nil
        placeOffer = nil
        defer {
            // El servidor guarda lo que contestó: si no se pudo aplicar nada, reintentar con la
            // misma identidad trae otra vez la misma respuesta. Con una parte guardada, se conserva.
            let applied = result.requestId.map { id in novaAppliedActionIDs.contains { $0.hasPrefix(id.lowercased()) } } ?? false
            // Una pregunta sobre la propuesta abierta queda contestada, aunque la propuesta siga ahí.
            let answered = novaPendingProposal == nil || [.chatOnly, .clarification].contains(result.mode)
            if novaErrorMessage == nil ? answered : !applied { FocusLocalStore.clear(.novaPendingRequest) }
        }
        let replacedProposal: NovaPendingProposal?
        if let replacedID = result.replacesProposalId {
            guard result.mode == .proposal, let pending = novaPendingProposal,
                  pending.id.uuidString.lowercased() == replacedID.lowercased() else {
                failNova("La propuesta cambió mientras la ajustaba. Conservé la versión actual; vuelve a pedir el cambio.", input: userText)
                return
            }
            replacedProposal = pending
        } else { replacedProposal = nil }
        if result.mode == .proposal, novaPendingProposal != nil, replacedProposal == nil {
            failNova("No pude verificar el ajuste de la propuesta. Conservé la anterior sin aplicar; vuelve a intentarlo.", input: userText)
            return
        }
        if result.smartActionsBlocked {
            failNova("\(AssistantBrand.displayName) no pudo aplicar los cambios en este momento. No se guardó ninguna acción de esta respuesta. Puedes crear o editar tus tareas manualmente.", input: userText)
            return
        }
        // «¿Qué guardaste?» se contesta contando lo ya hecho: no anuncia nada nuevo.
        let recap = result.mode == .chatOnly && result.confidence.isFinite && result.confidence >= 0.55
            && NovaService.asksWhatWasDone(userText)
        if !recap, (result.mode == .chatOnly || result.mode == .clarification || result.shouldAskUser || !result.confidence.isFinite || result.confidence < 0.55),
           NovaService.claimsExecutedMutation(result.reply) {
            failNova("La respuesta anunció cambios sin una acción verificable. No guardé ningún cambio de esa respuesta.", input: userText)
            return
        }
        if result.shouldAskUser || !result.confidence.isFinite || result.confidence < 0.55 || result.mode == .clarification {
            appendNovaReply(!result.actions.isEmpty || result.reply.isEmpty
                ? "Necesito confirmar los detalles antes de guardar. Dime qué quieres crear o cambiar y para cuándo."
                : result.reply)
            return
        }
        if result.mode == .chatOnly {
            guard result.actions.isEmpty else {
                failNova("La respuesta no fue clara. No apliqué cambios; vuelve a intentarlo.", input: userText)
                return
            }
            appendNovaReply(result.reply, letter: result.letter)
            return
        }
        guard novaPendingProposal == nil || result.mode == .proposal else {
            failNova("El ajuste necesita una propuesta para revisar. Conservé la anterior sin aplicar.", input: userText)
            return
        }
        // Lo que el asistente dice además del recibo («entonces mejor el jueves…»).
        let aside = result.followUpQuestion.flatMap { $0.isEmpty || NovaService.claimsExecutedMutation($0) ? nil : $0 }
        // Un recuerdo que no corresponde guardar (sensible, o con la memoria apagada)
        // se omite sin cortar la conversación.
        let received = result.mode == .proposal ? result.proposedActions : result.actions
        let candidates = received.enumerated().filter { _, action in
            guard case .saveMemory(let key, let value, _) = action, aside != nil || received.count > 1 else { return true }
            // Los cumpleaños y los encargos tienen su propia lista: no dependen de la memoria.
            return (settings.novaMemoryEnabled || Birthdays.read(value) != nil || Errands.isErrand(key: key) || FocusMode.isMode(key: key) || SessionAsk.isSession(key: key) || PlaceAsk.isPlace(key: key) || LateAsk.isLate(key: key)) && NovaMemoryPrivacy.canRemember(key: key, value: value, userText: userText)
        }
        if candidates.isEmpty, !received.isEmpty, let aside {
            appendNovaReply(aside)
            return
        }
        let validation = NovaActionValidator.validate(actions: candidates.map(\.element), userText: userText)
        guard !validation.shouldAsk else {
            failNova(validation.suggestedQuestion ?? "No pude preparar esos cambios. ¿Me los dices de otra forma?", input: userText)
            return
        }
        let actions = validation.safeActions
        // El identificador usa la posición original: si algo quedó fuera, un
        // reintento no puede confundir una acción con otra.
        let actionIDs = result.requestId.flatMap(UUID.init(uuidString:)).map { id in
            validation.safeIndices.map { id.uuidString.lowercased() + ":" + String(candidates[$0].offset) }
        } ?? []
        guard !actions.isEmpty else {
            failNova("No pude preparar una acción para esa solicitud. Inténtalo de nuevo con el nombre y la fecha.", input: userText)
            return
        }
        // El servidor decide qué se propone y qué se guarda. Aquí solo se exige
        // revisar lo que borra algo: «creo que…» o «tengo mucho que hacer» no
        // convierten un encargo claro en una duda.
        let requiresReview = result.mode == .proposal || actions.contains(where: NovaActionValidator.isDestructive)
        if requiresReview {
            let proposalRequest: String
            if let replacedProposal {
                guard let combined = NovaService.PendingProposal.appending(userText, to: replacedProposal.userText) else {
                    failNova("La propuesta llegó al límite de ajustes. La conservé sin aplicar; descártala y pide una planificación nueva con todos tus requisitos.", input: userText)
                    return
                }
                proposalRequest = combined
            } else { proposalRequest = userText }
            novaPendingProposal = NovaPendingProposal(
                summary: "Revisa estos cambios antes de aplicarlos.",
                actionLabels: actions.map(novaActionLabel), lines: proposalLines(for: actions), actions: actions,
                localIntents: [], userText: proposalRequest, generation: accountGeneration,
                reviewedEvents: reviewedEvents(for: actions), reviewedTasks: reviewedTasks(for: actions),
                actionIDs: actionIDs,
                reviewedMemories: actions.contains(where: { if case .forgetMemory = $0 { return true }; return false }) ? NovaMemoryStore.shared.activeMemories : nil
            )
            appendNovaReply([aside, "Preparé una propuesta. Revisa los cambios y pulsa Aplicar para confirmarlos.", validation.leftOut]
                .compactMap { $0 }.joined(separator: "\n\n"))
            if let message = novaMessages.last { FocusLocalStore.save(NovaOffer(messageID: message.id, request: proposalRequest), forKey: .novaOffer) }
            return
        }
        executeNovaActions(actions, userText: userText, actionIDs: actionIDs, reviewedTiming: acceptsSaidEnd(userText), leftOut: validation.leftOut)
        if novaErrorMessage == nil { FocusLocalStore.clear(.novaPendingRequest) }
        if novaErrorMessage == nil, let aside { appendNovaReply(aside) }
    }

    /// Cuáles de algo que se repite: todas, o las de unos días de la semana (0 = domingo).
    private func whichOnes(_ weekdays: [Int]?) -> String {
        weekdays.map { "las de \(RepeatRule.Every.names($0.map { $0 + 1 }))" } ?? "todas las que vienen"
    }

    private func novaActionLabel(_ action: BackendAction) -> String {
        switch action {
        case .addEvent(let event), .addRecurringEvent(let event, _):
            let timeRange = [event.timeString, event.endTimeString].compactMap { $0 }.joined(separator: "–")
            let details = [event.dateString, timeRange.isEmpty ? nil : timeRange].compactMap { $0 }.joined(separator: " · ")
            let label = "Crear: \(event.title)" + (details.isEmpty ? "" : " · " + details)
            guard case .addRecurringEvent(_, let recurrence) = action else { return label }
            let start = recurrence.startDate ?? event.dateString
            let rule = NovaTimeFormatter.parseISODate(start).flatMap { recurrence.rule(from: $0) }
            return [label, rule?.fullLabel ?? "se repite", start.map { "desde \($0)" }].compactMap { $0 }.joined(separator: " · ")
        case .addTask(let task): return ["Añadir tarea: \(task.label)", task.dateString].compactMap { $0 }.joined(separator: " · ")
        case .editEvent(let id, let updates):
            let name = assistantEvent(UUID(uuidString: id))?.title ?? "evento"
            let changes = [updates.title, updates.dateString, updates.timeString.map { "inicio \($0)" }, updates.endTimeString.map { "término \($0)" }, updates.subtitle, updates.location].compactMap { $0 }.joined(separator: " · ")
            return "Editar \(name): \(changes)"
        case .deleteEvent(let id):
            guard let event = assistantEvent(UUID(uuidString: id)) else { return "Eliminar evento" }
            return "Eliminar: \(event.title) · \(DateFormatters.shortDayMonth.string(from: event.startTime)) · \(DateFormatters.hourMinute.string(from: event.startTime))"
        case .editSeries(let id, let updates, let change):
            let event = assistantEvent(UUID(uuidString: id))
            let changes = [updates.title, updates.timeString.map { "inicio \($0)" }, updates.endTimeString.map { "término \($0)" }, updates.subtitle, updates.location,
                           event.flatMap { change.recurrence?.rule(from: $0.startTime)?.label }, change.until.map { "hasta \($0)" }, change.forever ? "sin término" : nil].compactMap { $0 }.joined(separator: " · ")
            return "Editar \(event?.title ?? "evento"): \(changes.isEmpty ? "" : changes + " · ")\(whichOnes(change.weekdays))"
        case .deleteSeries(let id, let weekdays):
            guard let event = assistantEvent(UUID(uuidString: id)) else { return "Eliminar: \(whichOnes(weekdays))" }
            return "Eliminar: \(event.title) · \(whichOnes(weekdays)) · \(DateFormatters.hourMinute.string(from: event.startTime))"
        case .deleteTask(let id): return "Eliminar: \(tasks.first { $0.id.uuidString.lowercased() == id.lowercased() }?.title ?? "tarea")"
        case .completeTask(let id, let done):
            let name = tasks.first { $0.id.uuidString.lowercased() == id.lowercased() }?.title ?? "tarea"
            return "\(done ? "Completar" : "Volver a pendiente"): \(name)"
        case .completeEvent(let id, let done):
            return "\(done ? "Completar" : "Volver a pendiente"): \(assistantEvent(UUID(uuidString: id))?.title ?? "evento")"
        case .editTask(let id, let updates):
            let name = tasks.first { $0.id.uuidString.lowercased() == id.lowercased() }?.title ?? "tarea"
            let changes = [updates.label, updates.date, updates.time, updates.priority,
                updates.clearsDate ? "Sin fecha" : nil, updates.clearsTime ? "Sin hora" : nil,
                updates.done.map { $0 ? "Completada" : "Pendiente" }].compactMap { $0 }.joined(separator: " · ")
            return "Editar \(name): \(changes)"
        case .toggleTask: return "Cambiar el estado de la tarea"
        case .saveMemory(_, let value, _) where Birthdays.read(value) != nil: return "Anotar un cumpleaños"
        case .saveMemory(let key, let value, _) where Errands.isErrand(key: key): return "Averiguar: \(Errands.shortTitle(value))"
        case .saveMemory(let key, let value, _) where SessionAsk.isSession(key: key): return SessionAsk(value)?.label ?? "Sesión de foco"
        case .saveMemory(let key, let value, _) where PlaceAsk.isPlace(key: key): return PlaceAsk(value)?.title ?? "Aviso en un lugar"
        case .saveMemory(let key, _, _) where LateAsk.isLate(key: key): return "Ordenar lo que queda del día"
        case .saveMemory(let key, let value, _) where FocusMode.isMode(key: key):
            return FocusMode(key: key, value: value, events: events + systemEvents, current: mode, now: NovaResponder.referenceNow)
                .map { "Cambiar de modo: \($0.label(now: NovaResponder.referenceNow))" } ?? "Cambiar de modo"
        case .forgetMemory(let key) where FocusMode.isMode(key: key): return "Terminar «\(modeBook.mode?.kind.name ?? "el modo")»"
        case .forgetMemory(let key) where Errands.isErrand(key: key): return "Dejar el encargo: \(Errands.named(key, in: errands)?.title ?? "ese")"
        case .saveMemory(let key, let value, _): return FollowedTopics.isTopic(key: key) ? "Seguir: \(FollowedTopics.read(value).name)" : "Guardar una preferencia"
        case .forgetMemory(let key) where Birthdays.isBirthday(key: key):
            return "Quitar el cumpleaños de \(Birthdays.people(for: key, in: birthdayBook).first?.who ?? "esa persona")"
        case .forgetMemory(let key):
            guard let topic = NovaMemoryStore.shared.matching(key).first, FollowedTopics.isTopic(key: topic.key) else { return "Olvidar información guardada" }
            return "Dejar de seguir: \(FollowedTopics.read(topic.value).name)"
        case .remember, .unsupported: return "Acción no disponible"
        }
    }

    /// Los cambios como se leen en la agenda: cada uno en su día y con su hora.
    func proposalLines(for actions: [BackendAction]) -> [ProposalLine] {
        let now = NovaResponder.referenceNow
        func moment(_ day: String?, _ time: String?) -> Date? { NovaTimeFormatter.resolveDate(dateString: day, timeString: time) }
        func task(_ id: String) -> FocusTask? { tasks.first { $0.id.uuidString.lowercased() == id.lowercased() } }
        func detail(_ parts: String?...) -> String? {
            let said = parts.compactMap { $0 }.filter { !$0.isEmpty }
            return said.isEmpty ? nil : said.joined(separator: " · ")
        }
        func created(_ payload: BackendEventCreate, _ recurrence: BackendRecurrence?, at index: Int) -> ProposalLine {
            let day = payload.dateString ?? recurrence?.startDate, start = moment(day, payload.timeString)
            let end = start.flatMap { NovaTimeFormatter.resolveEnd(timeString: payload.endTimeString, after: $0) }
            let isReminder = payload.icon?.lowercased() == "alarm"
            let section = isReminder ? .reminder : sectionFromIcon(payload.icon ?? "") ?? NovaResponder.guessSection(for: payload.title) ?? .personal
            let title = NovaResponder.normalizeForFuzzy(payload.title)
            let isPending = !isReminder && recurrence == nil && tasks.contains { !$0.done && NovaResponder.normalizeForFuzzy($0.title) == title }
            return ProposalLine(id: index, kind: .event, day: start ?? moment(day, "00:00"), start: start, end: end, title: payload.title,
                detail: detail(payload.subtitle, payload.location, recurrence.map { ProposalLine.rhythm($0, from: start ?? moment(day, "00:00") ?? now) },
                               payload.alarm == true ? alarmWord : nil, isPending ? "De tus tareas" : nil), section: section)
        }
        return actions.enumerated().map { index, action in
            switch action {
            case .addEvent(let payload): return created(payload, nil, at: index)
            case .addRecurringEvent(let payload, let recurrence): return created(payload, recurrence, at: index)
            case .addTask(let new):
                return ProposalLine(id: index, kind: .task, day: new.dateString.flatMap { moment($0, "00:00") }, title: new.label, detail: "Tarea nueva")
            case .editEvent(let id, let updates):
                guard let event = assistantEvent(UUID(uuidString: id)) else { break }
                let moves = updates.dateString != nil || updates.timeString != nil
                let day = updates.dateString ?? NovaTimeFormatter.formatISODate(from: event.startTime)
                let start = moves ? moment(day, updates.timeString ?? NovaTimeFormatter.formatHourMinute(from: event.startTime)) ?? event.startTime : event.startTime
                let end = NovaTimeFormatter.resolveEnd(timeString: updates.endTimeString, after: start)
                return ProposalLine(id: index, kind: .change, day: start, start: start, end: end, title: updates.title ?? event.title,
                    detail: detail(updates.title.map { _ in "Antes: «\(event.title)»" },
                                   start != event.startTime ? ProposalLine.before(event.startTime, now: now) : nil,
                                   updates.subtitle, updates.location, updates.alarm.map { $0 ? alarmWord : "Sin alarma" },
                                   updates.alarm == nil && updates.reminderOffsets != nil ? "Cambia su aviso" : nil) ?? "Cambia", section: event.section)
            case .deleteEvent(let id):
                guard let event = assistantEvent(UUID(uuidString: id)) else { break }
                return ProposalLine(id: index, kind: .removal, day: event.startTime, start: event.startTime, title: event.title, detail: "Se elimina", section: event.section)
            case .editSeries(let id, let updates, let change):
                guard let event = assistantEvent(UUID(uuidString: id)), let rule = repeatRule(of: event) ?? change.recurrence?.rule(from: event.startTime) else { break }
                var next = event
                _ = applyUpdates(updates, to: &next)
                var after = rule
                let own = change.weekdays.flatMap { rule.every.only(Set($0.map { $0 + 1 })) } ?? rule.every
                after.every = change.recurrence?.every(from: next.startTime) ?? own.moved(from: event.startTime, to: next.startTime)
                after.until = change.forever ? nil : change.until.flatMap { NovaTimeFormatter.parseISODate($0) } ?? rule.until
                let often = after.fullLabel.prefix(1).uppercased() + after.fullLabel.dropFirst(), was = NotificationCopy.atClock(event.startTime)
                return ProposalLine(id: index, kind: .change, day: next.startTime, start: next.startTime, end: next.knownEnd, title: next.title,
                    detail: detail(often, updates.title.map { _ in "Antes: «\(event.title)»" }, was != NotificationCopy.atClock(next.startTime) ? "Antes: \(was)" : nil,
                                   updates.subtitle, updates.location, updates.alarm.map { $0 ? alarmWord : "Sin alarma" }), section: event.section)
            case .deleteSeries(let id, let weekdays):
                guard let event = assistantEvent(UUID(uuidString: id)) else { break }
                let left = weekdays.flatMap { days in repeatRule(of: event)?.every.without(Set(days.map { $0 + 1 })) }
                return ProposalLine(id: index, kind: .removal, day: event.startTime, start: event.startTime, title: event.title,
                                    detail: left == nil ? "No se repite más" : "Se quitan \(whichOnes(weekdays))", section: event.section)
            case .deleteTask(let id):
                return ProposalLine(id: index, kind: .removal, day: task(id)?.dueDate, title: task(id)?.title ?? "Tarea", detail: "Se elimina de tus tareas")
            case .completeTask(let id, let done):
                return ProposalLine(id: index, kind: .change, day: task(id)?.dueDate, title: task(id)?.title ?? "Tarea", detail: done ? "Queda hecha" : "Vuelve a tus tareas por hacer")
            case .completeEvent(let id, let done):
                guard let event = assistantEvent(UUID(uuidString: id)) else { break }
                return ProposalLine(id: index, kind: .change, day: event.startTime, start: event.startTime, title: event.title,
                                    detail: done ? "Queda completada" : "Vuelve a estar pendiente", section: event.section)
            case .editTask(let id, let updates):
                let old = task(id), day = updates.clearsDate ? nil : updates.date.flatMap { moment($0, "00:00") } ?? old?.dueDate
                let start = updates.time.flatMap { moment(updates.date ?? old?.dueDate.map { NovaTimeFormatter.formatISODate(from: $0) }, $0) }
                let was = updates.date == nil ? nil : old?.dueDate.map { ProposalLine.before($0, hasTime: false, now: now) } ?? "De tus tareas"
                return ProposalLine(id: index, kind: .change, day: day, start: start, title: updates.label ?? old?.title ?? "Tarea",
                    detail: detail(updates.label == nil ? nil : old.map { "Antes: «\($0.title)»" }, was, updates.priority.map { "Prioridad \($0.lowercased())" },
                                   updates.clearsDate ? "Queda sin fecha" : nil, updates.clearsTime ? "Queda sin hora" : nil,
                                   updates.done.map { $0 ? "Queda hecha" : "Vuelve a tus tareas por hacer" }))
            case .saveMemory(let key, let value, _) where !FollowedTopics.isTopic(key: key):
                if FocusMode.isMode(key: key) { return ProposalLine(id: index, kind: .other, title: novaActionLabel(action), detail: "Cambia cuánto te escribo y sobre qué") }
                if Errands.isErrand(key: key) { return ProposalLine(id: index, kind: .other, title: Errands.shortTitle(value), detail: "Focus lo averigua y te avisa") }
                if PlaceAsk.isPlace(key: key) { return ProposalLine(id: index, kind: .other, title: novaActionLabel(action), detail: PlaceAsk(value)?.label) }
                if LateAsk.isLate(key: key) { return ProposalLine(id: index, kind: .other, title: novaActionLabel(action), detail: "Te lo muestro antes de cambiar nada") }
                if SessionAsk.isSession(key: key) { return ProposalLine(id: index, kind: .other, title: novaActionLabel(action), detail: "Con su reloj en la pantalla de bloqueo") }
                let before = NovaMemoryStore.shared.activeMemories.first { $0.key == key && $0.value != value }
                return ProposalLine(id: index, kind: before == nil ? .other : .change, title: value,
                                    detail: Birthdays.read(value) != nil ? "Focus te avisa antes y ese día" : before.map { "Antes: «\($0.value)»" } ?? "Focus lo va a recordar")
            case .forgetMemory(let key):
                if key == "__all__" { return ProposalLine(id: index, kind: .removal, title: "Todo lo que sé de ti", detail: "Después no se puede recuperar") }
                if Birthdays.isBirthday(key: key), let person = Birthdays.people(for: key, in: birthdayBook).first {
                    return ProposalLine(id: index, kind: .removal, title: "Cumpleaños de \(person.who)", detail: "Sale de tus cumpleaños")
                }
                // «Olvidar información guardada» no decía cuál: al aplicar ya era tarde.
                let found = FocusMode.isMode(key: key) || Errands.isErrand(key: key) || Birthdays.isBirthday(key: key) ? [] : NovaMemoryStore.shared.matching(key)
                guard let first = found.first, !FollowedTopics.isTopic(key: first.key) else { break }
                return ProposalLine(id: index, kind: .removal, title: first.value, detail: found.count == 1 ? "Lo olvido" : "Olvido esto y \(found.count == 2 ? "un dato más" : "\(found.count - 1) datos más")")
            case .toggleTask, .saveMemory, .remember, .unsupported: break
            }
            return ProposalLine(id: index, kind: .other, title: novaActionLabel(action))
        }
    }

    /// Un plan que quedó por revisar anoche se lee con los días de hoy: su «hoy» ya es ayer. Lo que mientras tanto se borró
    /// en otra parte se sigue nombrando igual; al aplicar se avisa que cambió.
    func refreshProposalDays() {
        guard let proposal = novaPendingProposal, !proposal.lines.isEmpty else { return }
        let deletions = proposal.localDeletionActions
        let actions = proposal.actions.isEmpty ? deletions.keys.sorted().compactMap { deletions[$0] } : proposal.actions
        let lines = zip(proposal.lines, proposalLines(for: actions)).map { $0.title == $1.title ? $1 : $0 }
        if lines != proposal.lines { novaPendingProposal?.lines = lines }
    }

    private func reviewedEvents(for actions: [BackendAction]) -> [FocusEvent] {
        actions.compactMap { action in
            switch action {
            case .editEvent(let raw, _), .deleteEvent(let raw), .editSeries(let raw, _, _), .deleteSeries(let raw, _), .completeEvent(let raw, _): return assistantEvent(UUID(uuidString: raw))
            default: return nil
            }
        }
    }

    private func reviewedTasks(for actions: [BackendAction]) -> [FocusTask] {
        actions.compactMap { action in
            switch action {
            case .editTask(let raw, _), .completeTask(let raw, _), .toggleTask(let raw), .deleteTask(let raw): return tasks.first { $0.id.uuidString.lowercased() == raw.lowercased() }
            default: return nil
            }
        }
    }

    /// «Hay una charla de 17:00 a 18:30, ¿te la agendo?» → «sí»: el término lo dijo Focus y la persona lo aceptó.
    private func acceptsSaidEnd(_ text: String) -> Bool {
        let yes = #"(?i)^\W*(?:s[ií]p?o?|ya|dale|ok(?:ay|ey)?|vale|claro|buen[oa]|perfect[oa]|genial|excelente|hazlo|(?:ag[eé]nda|an[oó]ta|gu[aá]rda|p[oó]n|d[eé]ja)(?:me)?l[oa]s?|me (?:gusta|sirve|tinca|parece|acomoda)|por ?fa(?:vor)?)\b"#
        guard text.count <= 60, text.range(of: yes, options: .regularExpression) != nil, let offer = novaMessages.last(where: { $0.role == .nova }) else { return false }
        // «Te aviso 30 minutos antes» no dice cuánto dura.
        let said = offer.content.replacingOccurrences(of: #"(?i)\S+\s+(?:min(?:utos?)?|horas?)\s+antes\b"#, with: "", options: .regularExpression)
        return NovaActionNormalizer.userMentionedExplicitEndTime(in: said)
    }

    private func executeNovaActions(_ actions: [BackendAction], userText: String, actionIDs: [String] = [],
                                    reviewedTiming: Bool = false, leftOut: String? = nil) {
        var outcome = applyBackendActions(actions, userText: userText, actionIDs: actionIDs, reviewedTiming: reviewedTiming)
        if outcome.didMutate, let held = heldReceipt {
            heldReceipt = nil
            outcome = joined(held.outcome, outcome)
        }
        tellNovaOutcome(outcome, userText: userText, leftOut: leftOut)
    }

    /// Dos tandas de una misma respuesta, contadas como una.
    private func joined(_ first: NovaApplyOutcome, _ second: NovaApplyOutcome) -> NovaApplyOutcome {
        var all = second
        all.changes = first.changes + second.changes
        all.repeated = first.repeated + second.repeated
        all.leftOut = first.leftOut + second.leftOut
        all.errands = first.errands + second.errands
        all.alerting = first.alerting.filter { event in !second.alerting.contains { $0.id == event.id } } + second.alerting
        all.createdEvents = first.createdEvents + second.createdEvents
        all.createdTasks = first.createdTasks + second.createdTasks
        summarize(&all)
        return all
    }

    private func tellNovaOutcome(_ outcome: NovaApplyOutcome, userText: String, leftOut: String? = nil) {
        let receipt = [outcome.summary, outcome.details].compactMap { $0 }.joined(separator: "\n")
        // Lo repetido y lo que quedó fuera se cuentan siempre: nadie debería
        // descubrir días después que algo no se guardó.
        let promise = alertSentence(for: outcome.alerting)
        let notes = [promise].compactMap { $0 } + outcome.errands + outcome.repeated + [leftOut].compactMap { $0 } + outcome.leftOut
        if outcome.ignored.contains(where: { $0.contains("persistence_failed") }) {
            failNova(outcome.didMutate
                ? receipt + "\nNo pude guardar el resto. Al reintentar, conservaré los cambios ya guardados."
                : "No pude guardar los cambios en este iPhone. Inténtalo de nuevo.", input: userText, savedSome: outcome.didMutate)
        } else if outcome.didMutate {
            FocusTelemetry.record(.novaActionSuccess)
            let rings = Self.ringsAsHoped(promise)
            appendNovaReply(([receipt] + notes).joined(separator: notes.isEmpty ? "" : "\n\n"),
                            actionLabels: outcome.changes.map(Self.receiptLabel),
                            done: Self.doneTitle(outcome.changes, rings: rings),
                            mustBeRead: notes.count > (promise == nil ? 0 : 1) || !rings && worriesAboutAlerts(outcome.alerting, promise))
            alertPromise = promise.flatMap { text in novaMessages.last.map { ($0.id, text, Set(outcome.alerting.map(\.id))) } }
        } else if !outcome.ignored.contains("invalid_batch"), !(receipt.isEmpty && notes.isEmpty) {
            appendNovaReply(([receipt].filter { !$0.isEmpty } + notes).joined(separator: "\n\n"))
        } else {
            failNova(notes.first ?? "No pude aplicar los cambios. Revisa los datos e inténtalo de nuevo.", input: userText)
        }
    }

    /// Lo que no va a sonar se alcanza a leer. Que falta el permiso ya lo dice la barra de arriba: solo se queda si iba a
    /// sonar porque la persona lo pidió.
    private func worriesAboutAlerts(_ events: [FocusEvent], _ sentence: String?) -> Bool {
        sentence != Self.cannotAlert || events.contains { $0.alarm == true || $0.isReminder == true || $0.reminderOffsets?.isEmpty == false }
    }

    /// Derived only from the persisted execution receipt. Keep the date explicit
    /// so the same label remains truthful when read in history on another day.
    static func savedEventLabel(_ event: FocusEvent) -> String {
        "\(event.title) · \(DateFormatters.shortDayMonth.string(from: event.startTime)), \(eventHours(event))"
            + (reminderLead(event).map { " · aviso \($0)" } ?? "")
    }

    private func executeLocalNovaIntents(_ intents: [NovaIntent], userText: String, confirmed: Bool = false,
                                        frozenDeletions: [Int: BackendAction] = [:]) {
        guard !intents.isEmpty else {
            failNova("No pude interpretar la solicitud. Prueba con una tarea o un evento con fecha y hora.", input: userText)
            return
        }
        if intents.count == 1, case .clarify(let reason) = intents[0] {
            if let pending = buildChatPendingClarification(from: reason, userText: userText) {
                setPendingClarification(pending)
            }
            appendNovaReply(NovaResponder.reply(to: userText, context: novaContext))
            return
        }
        let pending = novaContext.pendingIsActive ? novaContext.pendingClarification : nil
        let dayIsExplicit = NovaResponder.hasExplicitDayMarker(userText.lowercased())
            || pending.map { NovaResponder.hasExplicitDayMarker($0.originalInput.lowercased()) } == true
        if !confirmed, !dayIsExplicit,
           let pastIntent = intents.first(where: {
               if case .createEvent(_, let date?, _, _, _, _, let recurrence, _, _) = $0 {
                   return recurrence == nil && date < NovaResponder.referenceNow
               }
               return false
           }) {
            guard intents.count == 1,
                  case .createEvent(let title, let date, _, let location, let section, let wantsReminder, _, _, _) = pastIntent else {
                appendNovaReply("Una de esas horas ya pasó y falta el día. Dime el día de cada evento; todavía no guardé los cambios.")
                return
            }
            let question = "Esa hora ya pasó hoy. ¿Quieres «\(title)» hoy o mañana a esa misma hora?"
            setPendingClarification(PendingClarification(
                originalInput: [pending?.originalInput, userText].compactMap { $0 }.joined(separator: " "),
                kind: wantsReminder ? .reminder : .event, proposedTitle: title, proposedDate: date,
                proposedSection: section, proposedLocation: location, wantsReminder: wantsReminder,
                missingFields: [.date], questionAsked: question, source: .novaChat
            ))
            appendNovaReply(question)
            return
        }
        if !confirmed, NovaActionValidator.isEmotionalOrContextual(userText), intents.contains(where: {
            if case .createEvent = $0 { return true }
            if case .createTask = $0 { return true }
            return false
        }) {
            appendNovaReply("Podemos pensarlo antes de agendar. Si decides hacerlo, dime qué quieres añadir y para cuándo.")
            return
        }
        if intents.count == 1, case .proposeActionPlan(let plan) = intents[0] {
            novaContext.pendingActionPlan = plan
            novaContext.updatedAt = Date()
            novaPendingProposal = NovaPendingProposal(summary: "Revisa estas tareas.",
                actionLabels: plan.map { $0.title }, actions: [], localIntents: [.confirmActionPlan],
                userText: userText, generation: accountGeneration, reviewedPlan: plan)
            appendNovaReply("Preparé tus tareas. Revisa la propuesta antes de añadirlas.")
            return
        }
        var localDeletionActions: [Int: BackendAction] = [:]
        for (index, intent) in intents.enumerated() {
            let deletion: BackendAction?
            switch intent {
            case .deleteLastItem:
                if let id = novaContext.lastEventId { deletion = .deleteEvent(id: id.uuidString) }
                else if let id = novaContext.lastTaskId { deletion = .deleteTask(id: id.uuidString) }
                else { deletion = nil }
            case .deleteEventByActivity(let activity):
                deletion = NovaResponder.findEventByApproxTitle(activity, in: events).map { .deleteEvent(id: $0.id.uuidString) }
            default: deletion = nil
            }
            if let deletion { localDeletionActions[index] = deletion }
        }
        let deletions = localDeletionActions.keys.sorted().compactMap { localDeletionActions[$0] }
        if !confirmed, !deletions.isEmpty {
            novaPendingProposal = NovaPendingProposal(
                summary: "Confirma qué quieres eliminar.", actionLabels: deletions.map(novaActionLabel), lines: proposalLines(for: deletions),
                actions: [], localIntents: intents, userText: userText, generation: accountGeneration,
                reviewedEvents: reviewedEvents(for: deletions), reviewedTasks: reviewedTasks(for: deletions),
                localDeletionActions: localDeletionActions
            )
            appendNovaReply("Revisa los elementos que voy a eliminar y confirma la propuesta.")
            return
        }
        if intents.count > 1, intents.contains(where: { if case .clarify = $0 { return true }; return false }) {
            appendNovaReply("Una parte necesita más información. Dime el día y la hora de cada evento; todavía no guardé los cambios.")
            return
        }
        let eventsBefore = events
        let tasksBefore = tasks
        var replies: [String] = []
        for (index, intent) in intents.enumerated() {
            if let deletion = frozenDeletions[index] {
                let outcome = applyBackendActions([deletion], userText: userText)
                guard outcome.didMutate, let summary = outcome.summary else {
                    failNova("No pude guardar la eliminación. Revisa tus tareas antes de repetirla.", input: userText)
                    return
                }
                replies.append(summary)
                continue
            }
            if let reply = applyLocalNovaIntent(intent, userText: userText, isMultiIntent: intents.count > 1) {
                if reply.hasPrefix("No pude guardar") {
                    failNova(reply, input: userText)
                    return
                }
                replies.append(reply)
            }
        }
        if events != eventsBefore || tasks != tasksBefore { FocusTelemetry.record(.novaActionSuccess) }
        if replies.isEmpty {
            failNova("No pude resolver esa solicitud en este iPhone. Puedes crear la tarea manualmente o volver a intentarlo con conexión.", input: userText)
        } else {
            appendNovaReply(replies.joined(separator: "\n"))
        }
    }

    /// Snapshot atómico de las credenciales — leemos en main actor y
    /// devolvemos un valor inmutable para usar dentro del Task sin
    /// data race.
    @MainActor
    private func syncCredentialsSnapshot() -> SyncCredentials? {
        syncCredentials
    }

    /// Convierte un `NovaServiceError` recuperable en una frase humana
    /// para mostrar al final del mensaje de Nova en el chat.
    /// Analiza el día real del usuario y devuelve un resumen humano. Solo
    /// crea una `NovaSuggestion` cuando hay una recomendación CONCRETA
    /// (gaps largos, eventos back-to-back, día vacío sustancial). Si no
    /// hay nada accionable, devuelve solo texto — preserva la credibilidad
    /// de la Bandeja, que no se llena de sugerencias de relleno.
    fileprivate func summarizeAndSuggest(forDayOrganization userText: String) -> String {
        let cal = Calendar.current
        let now = Date()
        let todayStart = cal.startOfDay(for: now)
        let todayEnd = cal.date(byAdding: .day, value: 1, to: todayStart) ?? now

        let todayEvents = events
            .filter { $0.startTime >= todayStart && $0.startTime < todayEnd }
            .sorted { $0.startTime < $1.startTime }

        let pending = pendingTodayTasks

        // Caso 1: día completamente vacío.
        if todayEvents.isEmpty && pending.isEmpty {
            return "Tu día está despejado. Cuando tengas algo, dímelo y lo agendamos."
        }

        // Caso 2: solo tareas sin hora.
        if todayEvents.isEmpty && !pending.isEmpty {
            let topThree = pending.prefix(3).map { "• \($0.title)" }.joined(separator: "\n")
            return "No tienes eventos hoy. Tienes \(pending.count) tarea\(pending.count == 1 ? "" : "s") pendiente\(pending.count == 1 ? "" : "s"):\n\(topThree)"
        }

        // Detectar bloques back-to-back: dos eventos con < 15 min de gap.
        var backToBackPairs: [(FocusEvent, FocusEvent, Int)] = []
        for i in 1..<todayEvents.count {
            let prev = todayEvents[i - 1]
            let curr = todayEvents[i]
            guard let prevEnd = prev.endTime else { continue }
            let gapMinutes = Int(curr.startTime.timeIntervalSince(prevEnd) / 60)
            if gapMinutes >= 0, gapMinutes < 15 {
                backToBackPairs.append((prev, curr, gapMinutes))
            }
        }

        // Detectar primer hueco grande (≥ 90 min) tras "ahora" y antes de
        // que termine el día — buen candidato para foco profundo.
        var firstBigGap: (start: Date, minutes: Int)? = nil
        var cursor = max(now, todayStart)
        for event in todayEvents where event.startTime > cursor {
            let gapMinutes = Int(event.startTime.timeIntervalSince(cursor) / 60)
            if gapMinutes >= 90 {
                firstBigGap = (cursor, gapMinutes)
                break
            }
            cursor = max(cursor, event.endTime ?? event.startTime)
        }

        // Construir resumen base.
        let firstEventLabel: String? = todayEvents
            .first(where: { $0.startTime > now })
            .map { ev in
                let hh = DateFormatters.hourMinute.string(from: ev.startTime)
                return "\(ev.title) a las \(hh)"
            }
        var summaryLines: [String] = []
        summaryLines.append("Hoy tienes \(todayEvents.count) evento\(todayEvents.count == 1 ? "" : "s")\(pending.isEmpty ? "" : " y \(pending.count) tarea\(pending.count == 1 ? "" : "s")") .")
        if let next = firstEventLabel {
            summaryLines.append("Próximo: \(next).")
        }

        // Decidir si CREAR una sugerencia concreta:
        if let (a, b, gap) = backToBackPairs.first {
            // Sugerir respiro entre los dos eventos pegados.
            let when = DateFormatters.hourMinute.string(from: a.endTime ?? a.startTime)
            addSuggestion(NovaSuggestion(
                title: "Respiro entre eventos",
                detail: "«\(a.title)» y «\(b.title)» están a \(gap) min de distancia. Podemos mover el segundo 15 min o agregar un buffer corto a las \(when).",
                kind: .break_,
                priority: .high,
                suggestedAction: "Mover «\(b.title)» 15 min"
            ))
            summaryLines.append("Dejé una sugerencia en la Bandeja para que respires entre bloques.")
        } else if let gap = firstBigGap, gap.minutes >= 90 {
            // Avisar del hueco libre sin imponer un "bloque de foco" — el
            // usuario decide qué hacer. Mantenemos la detección pero el
            // copy es neutral.
            let when = DateFormatters.hourMinute.string(from: gap.start)
            let hours = gap.minutes / 60
            let mins = gap.minutes % 60
            let durLabel = hours > 0 ? "\(hours)h\(mins > 0 ? " \(mins)m" : "")" : "\(mins) min"
            addSuggestion(NovaSuggestion(
                title: "Tienes un hueco libre",
                detail: "Quedan \(durLabel) sin nada agendado desde las \(when). Si quieres aprovecharlo, dime qué hacer.",
                kind: .schedule,
                priority: .normal,
                suggestedAction: "Usar el hueco de \(when)"
            ))
            summaryLines.append("Dejé un aviso en la Bandeja sobre ese hueco.")
        }
        // Si no detectamos nada accionable, NO creamos sugerencia — solo
        // damos el resumen. Eso preserva la credibilidad de la Bandeja.

        return summaryLines.joined(separator: " ")
    }

    /// True cuando un intent local debe short-circuit el flujo del backend.
    /// Misma lógica que `MiDiaView.shouldShortCircuit` — duplicada acá para
    /// que el chat la pueda usar sin acoplar State a SwiftUI.
    func shouldShortCircuitLocally(_ intent: NovaIntent) -> Bool {
        switch intent {
        case .correctLastEvent, .deleteLastItem, .convertLastToTask:
            return true
        case .organizeDay, .reviewPending, .reviewToday, .askAboutDemo:
            return true
        case .smallTalk:
            return true
        case .deleteEventByActivity, .rescheduleEventByActivity, .attachReminderToEvent:
            // Operaciones sobre eventos existentes (resueltas por
            // fuzzy match local). El backend no tiene visibilidad de
            // los IDs locales, así que estos intents SIEMPRE se
            // resuelven local.
            return true
        case .proposeActionPlan, .confirmActionPlan:
            // Extracción de plan + confirmación: local, conservador.
            // El backend podría hacer mejor parseo, pero hasta tenerlo
            // mejor que el local, el local da una experiencia consistente.
            return true
        case .annotateTaskCorrection, .annotateDependency:
            // Operaciones sobre tareas existentes (resueltas con fuzzy
            // match local). El backend no tiene visibilidad de IDs locales.
            return true
        case .createEvent, .createTask:
            // V2 (2026-05-28) — user spec "que use GPT con razonamiento":
            // La creación de eventos/tareas NUEVOS ahora va al LLM (GPT-5
            // con reasoning). El parser local producía basura tipo
            // "Q jugar counter más o menos" para "tengo q jugar counter a
            // la 1 más o menos". GPT entiende "q"="que", "más o menos"=
            // hora aproximada → título limpio "Jugar Counter".
            //
            // ÚNICA excepción: si hay un pending follow-up activo (Nova
            // preguntó "¿a qué hora?" y el user respondió "a las 5"), el
            // backend GPT NO tiene ese contexto local → resolvemos local.
            return novaContext.pendingIsActive
        default:
            return false
        }
    }

    /// Ejecuta un intent local del parser y devuelve el texto que el chat
    /// debe mostrar. Usado por `sendNovaMessage` cuando short-circuit-ea
    /// el backend (correcciones al último ítem, follow-ups de pending,
    /// comandos meta, confirmaciones cortas).
    ///
    /// Side effects: dispara `addEvent`/`updateEvent`/`deleteEvent`/`addTask`/
    /// `addSuggestion` etc. — todos los métodos que ya sincronizan Supabase.
    /// Devuelve nil si el intent no debería ejecutarse acá (caller fall-through).
    func applyLocalNovaIntent(_ intent: NovaIntent, userText: String, isMultiIntent: Bool = false) -> String? {
        switch intent {
        case .createEvent(let rawTitle, let when, let rawExplicitEnd, let location, let section, let wantsReminder, let recurrence, let segReminderOffset, let segReminderNote):
            guard let rawDate = when else { return nil }
            // Day ambiguity is resolved before execution. Preserve the exact
            // civil date and range the user reviewed or explicitly selected.
            let date = rawDate
            let explicitEnd = rawExplicitEnd
            // PASO 1: Limpiar título via normalizer (mismo pipeline que
            // backend path → consistencia 100%).
            let cleanedTitle = NovaActionNormalizer.cleanTitle(rawTitle)
            guard !cleanedTitle.isEmpty else { return nil }

            // PASO 1.5: resolver subtítulo. Dos fuentes (prioridad arriba):
            //   1. Detalle trailing del userText
            //      ("futbol a las 5 acordarme de llevar la pelota" →
            //       subtitle "Llevar la pelota"). Es la fuente principal
            //       en post-2026-05-27 para no perder contexto humano.
            //   2. Split "Reunión de X" del cleanedTitle
            //      ("Reunión de mindfulness con Cristina" → title
            //       "Reunión", subtitle "Mindfulness con Cristina").
            //
            //   Si ambos existen, el detalle trailing gana porque proviene
            //   directamente del texto del usuario y suele ser más rico.
            let trailingDetail = NovaActionNormalizer
                .extractEventDetail(from: userText).detail
            let (title, eventSubtitle): (String, String?) = {
                if let detail = trailingDetail {
                    // Single-intent: el detalle es de ESTE (único) evento.
                    if !isMultiIntent {
                        return (cleanedTitle, detail)
                    }
                    // Multi-intent: el detalle trailing del userText completo
                    // pertenece a UN solo segmento. Antes se suprimía para
                    // TODOS (sin esto "dentista a las 4 y comprar remedios a
                    // las 5" ponía "comprar remedios" como subtítulo del
                    // dentista). Ahora lo anclamos SOLO al evento que el
                    // detalle nombra explícitamente ("...al dentista" →
                    // "Dentista"); para el resto se sigue suprimiendo. Sin
                    // referencia explícita ("comprar remedios") nadie lo
                    // recibe — el guard original se mantiene (fix 2026-06-12).
                    if NovaActionNormalizer.detailTargetsTitle(detail: detail, title: cleanedTitle) {
                        return (cleanedTitle, detail)
                    }
                }
                if let split = NovaActionNormalizer.splitTitleSubtitle(cleanedTitle) {
                    return (split.title, split.subtitle)
                }
                return (cleanedTitle, nil)
            }()

            // PASO 2: isReminder unificado — del intent (wantsReminder)
            // O detectado en userText (trigger explícito "acuérdame" o
            // verbo puntual implícito tipo "despertarme/levantarme").
            //
            // Detail-aware suppression (user spec 2026-05-27):
            //   - Si el userText EMPIEZA con trigger ("recuérdame …") →
            //     reminder (intención explícita).
            //   - Si NO empieza con trigger pero hay `trailingDetail` →
            //     el trigger mid-sentence fue consumido por la extracción
            //     → NO se marca el evento como reminder (caso "futbol a
            //     las 5 acordarme de llevar la pelota": evento Fútbol +
            //     subtítulo Llevar la pelota, NO recordatorio).
            //   - Si no hay detail → comportamiento clásico (cualquier
            //     trigger o verbo puntual marca reminder).
            let isReminderHint: Bool = {
                if NovaActionNormalizer.startsWithReminderTrigger(in: userText) {
                    return true
                }
                if trailingDetail != nil { return false }
                return wantsReminder
                    || NovaActionNormalizer.isReminderTrigger(in: userText)
                    || NovaActionNormalizer.impliesPunctualReminder(in: userText)
            }()

            // PASO 3: endTime via normalizer (centralizado).
            let endResolution = NovaActionNormalizer.resolveEndTime(
                startTime: date,
                providedEndTime: explicitEnd,
                hasExplicitEndTime: explicitEnd != nil && (explicitEnd ?? date) > date,
                isReminder: isReminderHint
            )

            // Internamente padeamos endTime 5min para ordenamiento;
            // flags decide qué muestra la UI.
            let cal = Calendar.current
            let end: Date
            let isReminderFlag: Bool?
            let inferredFlag: Bool?
            if let resolved = endResolution.endTime {
                end = resolved
                isReminderFlag = nil
                inferredFlag = false
            } else if isReminderHint {
                end = cal.date(byAdding: .minute, value: 5, to: date) ?? date
                isReminderFlag = true
                inferredFlag = nil
            } else {
                end = cal.date(byAdding: .minute, value: 5, to: date) ?? date
                isReminderFlag = nil
                inferredFlag = endResolution.inferredDuration
            }
            // Section default neutral (.personal) en vez de .reunion — antes
            // todo lo que no tenía sección detectada caía como "Reunión"
            // visualmente, lo que era engañoso para "seguir trabajando" o
            // "comer". Si no hay nada en el título que detecte sección,
            // .personal es honesto y neutro.
            let effectiveSection: EventSection = isReminderHint
                ? (section ?? .reminder)
                : (section ?? NovaResponder.guessSection(for: title) ?? .personal)

            // PASO 4: anti-duplicado — si ya hay un evento casi igual,
            // no crear nuevo. Evita basura cuando el usuario repite un
            // comando.
            if NovaActionNormalizer.isLikelyDuplicate(
                title: title,
                startTime: date,
                existingEvents: events
            ) {
                return "Ya tenía «\(title)» agendado a esa hora — no lo duplico."
            }

            // PASO 5: Offsets + notas custom.
            //   "X min antes" → offset.
            //   "X min antes de Y" → offset + note "Y" (acción concreta que
            //   el user quiere recordar; va anclada al evento padre).
            // PRIORIDAD: el offset/nota PRE-EXTRAÍDO del SEGMENTO de este
            // evento (parseAll lo inyecta por-segmento). Solo si no vino
            // (single-intent o caller que no pasó por parseAll) extraemos del
            // userText completo. Esto arregla el bug multi-evento donde el
            // primer offset del texto se aplicaba a TODOS los eventos.
            let extractedOffsets: [Int]?
            let extractedNotes: [String]?
            if let segOffset = segReminderOffset {
                extractedOffsets = [segOffset]
                extractedNotes = (segReminderNote?.isEmpty == false) ? [segReminderNote!] : nil
            } else if !isMultiIntent, let detail = NovaActionNormalizer.extractReminderOffsetAndNote(from: userText) {
                extractedOffsets = [detail.offsetMinutes]
                if let note = detail.note, !note.isEmpty {
                    extractedNotes = [note]
                } else {
                    extractedNotes = nil
                }
            } else {
                extractedOffsets = nil
                extractedNotes = nil
            }

            // PASO 6: si se repite, la regla va poniendo las fechas (`RepeatRule`).
            let one = FocusEvent(title: title, startTime: date, endTime: end, section: effectiveSection,
                location: location, isReminder: isReminderFlag, inferredDuration: inferredFlag,
                reminderOffsets: extractedOffsets, reminderNotes: extractedNotes, subtitle: eventSubtitle)
            let firstEventId: UUID
            var lastDay: Date?
            if let recurrence {
                lastDay = RepeatRule.lastDay(in: userText, from: date, calendar: cal)
                switch startSeries(recurrence.every(from: date, calendar: cal), like: one, until: lastDay) {
                case .failed: return "No pude guardarlo. No añadí ninguna fecha. Inténtalo de nuevo."
                case .already: return "Ya se repetía así en tu agenda."
                case .started(let rule, let added, _):
                    celebrate(added)
                    firstEventId = added.first?.id ?? nextInSeries(rule)?.id ?? one.id
                }
            } else {
                guard let created = commitPreparedNovaEvents([one]) else {
                    return "No pude guardar la serie. No añadí ninguno de esos eventos. Inténtalo de nuevo."
                }
                guard let id = created.first?.id else { return "Ya tenías esas ocurrencias en tu agenda." }
                firstEventId = id
            }
            updateNovaContext(
                from: userText,
                title: title,
                date: date,
                location: location,
                section: effectiveSection,
                kind: .event,
                eventId: firstEventId
            )
            let timeLabel = DateFormatters.hourMinute.string(from: date)
            let dayLabel: String = {
                if cal.isDateInToday(date) { return "hoy" }
                if cal.isDateInTomorrow(date) { return "mañana" }
                return "el \(DateFormatters.weekdayDay.string(from: date).lowercased())"
            }()
            // Texto base de confirmación.
            let recurrenceBit = recurrence.map { " (\($0.label), \(lastDay.map { "hasta \(RepeatRule.dayName($0))" } ?? "hasta que me digas que pare"))" } ?? ""
            // Copy unificado: "bloque" en vez de mezclar "recordatorio" /
            // "evento". El chip 🔔 dentro del bloque comunica el offset.
            if let mins = extractedOffsets?.first {
                let offsetLabel = mins < 60
                    ? "\(mins) min antes"
                    : (mins % 60 == 0 ? "\(mins/60) h antes" : "\(mins/60) h \(mins%60) min antes")
                if let note = extractedNotes?.first, !note.isEmpty {
                    return "Listo. Te dejé «\(title)» \(dayLabel) a las \(timeLabel)\(recurrenceBit) con un aviso guardado \(offsetLabel) para «\(note)»."
                }
                return "Listo. Te dejé «\(title)» \(dayLabel) a las \(timeLabel)\(recurrenceBit) con aviso \(offsetLabel)."
            }
            return "Listo. Te dejé «\(title)» \(dayLabel) a las \(timeLabel)\(recurrenceBit)."

        case .createTask(let rawTitle, let dueDate, _, let wantsReminder):
            // Mismo pipeline de limpieza para tareas.
            let title = NovaActionNormalizer.cleanTitle(rawTitle)
            guard !title.isEmpty else { return nil }
            // SOLO-EVENTOS (fix 2026-08-10): con tasksEnabled=false,
            // `addTask` es no-op — pero este path seguía respondiendo
            // "Anoto «X» como tarea" y el ítem no existía en ninguna
            // superficie (misma familia del bug chat→Mi Día: Nova afirma
            // algo que no quedó guardado). Mismo redirect que Mi Día
            // inline: pedimos la hora y dejamos pending para que el
            // follow-up ("a las 5") lo cree como evento real.
            guard FocusConfig.tasksEnabled else {
                setPendingClarification(PendingClarification(
                    originalInput: userText,
                    kind: wantsReminder ? .reminder : .event,
                    proposedTitle: title,
                    proposedDate: dueDate,
                    proposedSection: NovaResponder.guessSection(for: userText),
                    wantsReminder: wantsReminder,
                    missingFields: [.time],
                    questionAsked: "¿A qué hora lo agendo?",
                    source: .novaChat
                ))
                return "¿A qué hora agendo «\(title)»? Dime la hora y lo dejo como bloque en tu día."
            }
            let category: TaskCategory = {
                guard let dueDate else { return .algunDia }
                let cal = Calendar.current
                if cal.isDateInToday(dueDate) { return .hoy }
                if (1...7).contains(cal.days(from: Date(), to: dueDate)) { return .semana }
                return .algunDia
            }()
            let dateOnly = dueDate.map { Calendar.current.startOfDay(for: $0) }
            if tasks.contains(where: { !$0.done && NovaResponder.normalizeForFuzzy($0.title) == NovaResponder.normalizeForFuzzy(title) && $0.dueDate == dateOnly }) {
                return "Ya tenías «\(title)» en tus tareas."
            }
            let task = FocusTask(title: title, priority: .media, category: category, dueDate: dateOnly)
            guard addTask(task) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
            updateNovaContext(from: userText, title: title, date: dueDate, kind: .task, taskId: task.id)
            let dueBit: String = {
                guard let dueDate else { return "" }
                let cal = Calendar.current
                if cal.isDateInToday(dueDate) { return " para hoy" }
                if cal.isDateInTomorrow(dueDate) { return " para mañana" }
                return " para el " + DateFormatters.weekdayDay.string(from: dueDate).lowercased()
            }()
            let remBit = wantsReminder ? " Dime una hora si quieres recibir un aviso." : ""
            return "Anoto «\(title)»\(dueBit) como tarea.\(remBit)"

        case .correctLastEvent(let modifier):
            guard let eventId = novaContext.lastEventId,
                  var event = events.first(where: { $0.id == eventId }) else {
                return "Para corregir necesito un evento reciente como referencia. Dime el nombre del evento que quieres cambiar (ej. «mueve fútbol a las 6») y lo edito directo."
            }
            let cal = Calendar.current
            switch modifier {
            case .shiftDays(let offset):
                if let newStart = cal.date(byAdding: .day, value: offset, to: event.startTime) {
                    event.startTime = newStart
                }
                if let oldEnd = event.endTime,
                   let newEnd = cal.date(byAdding: .day, value: offset, to: oldEnd) {
                    event.endTime = newEnd
                }
            case .setTime(let h, let m):
                let day = cal.startOfDay(for: event.startTime)
                guard let newStart = NovaTimeFormatter.civilDate(on: day, hour: h, minute: m, calendar: cal) else {
                    return "No pude guardar esa hora: no existe o se repite por el cambio de horario. Elige otra hora."
                }
                do {
                    // Preservar la naturaleza del evento al cambiar la hora.
                    // Antes: `endTime = newStart + 1h` SIEMPRE — convertía un
                    // recordatorio puntual ("dentista a las 4") en bloque de
                    // 1h apenas el usuario dijera "muévelo a las 6". Mismo
                    // fix que aplicamos en MiDiaView.correctLastEvent.
                    let oldStart = event.startTime
                    let wasPointInTime = event.displayAsPointInTime
                    event.startTime = newStart
                    if wasPointInTime {
                        event.endTime = cal.date(byAdding: .minute, value: 5, to: newStart)
                    } else if let oldEnd = event.endTime {
                        let delta = oldEnd.timeIntervalSince(oldStart)
                        event.endTime = newStart.addingTimeInterval(delta)
                    }
                }
            case .setLocation(let loc):
                event.location = loc
            case .setTitle(let newTitle):
                event.title = newTitle
            }
            guard updateEvent(event) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
            updateNovaContext(
                from: userText,
                title: event.title,
                date: event.startTime,
                location: event.location,
                section: event.section,
                kind: .event,
                eventId: event.id
            )
            let timeLabel = DateFormatters.hourMinute.string(from: event.startTime)
            let dayLabel = DateFormatters.weekdayDay.string(from: event.startTime).lowercased()
            return "Listo, moví «\(event.title)» al \(dayLabel) \(timeLabel)."

        case .convertLastToTask:
            let title = novaContext.lastTitle ?? "Nueva tarea"
            let task = FocusTask(title: title, priority: .media, category: .algunDia)
            guard addTask(task) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
            if let eventId = novaContext.lastEventId {
                guard deleteEvent(eventId) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
            }
            updateNovaContext(from: userText, title: title, kind: .task, taskId: task.id)
            return "Lo pasé a Tareas. «\(title)» quedó sin fecha."

        case .deleteLastItem:
            if let eventId = novaContext.lastEventId,
               let event = events.first(where: { $0.id == eventId }) {
                let title = event.title
                guard deleteEvent(eventId) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
                keepUndo(Self.undoText(deleted: [title], completed: []), events: [event], fromAssistant: true)
                clearNovaContext()
                return "Eliminado. «\(title)» se borró del calendario."
            }
            if let taskId = novaContext.lastTaskId,
               let task = tasks.first(where: { $0.id == taskId }) {
                let title = task.title
                guard deleteTask(taskId) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
                keepUndo(Self.undoText(deleted: [title], completed: []), tasks: [task], fromAssistant: true)
                clearNovaContext()
                return "Eliminada. «\(title)» se borró de tus tareas."
            }
            return "Para borrar el último ítem necesito un evento o tarea reciente como referencia. Si quieres borrar algo específico, dime «borra X» y lo encuentro por su nombre."

        case .deleteEventByActivity(let activity):
            // Buscar evento por título aproximado. Si no aparece, devolver
            // mensaje honesto en vez de crear basura.
            if let event = NovaResponder.findEventByApproxTitle(activity, in: events) {
                let title = event.title
                guard deleteEvent(event.id) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
                keepUndo(Self.undoText(deleted: [title], completed: []), events: [event], fromAssistant: true)
                clearNovaContext()
                return "Eliminado. «\(title)» se borró del calendario."
            }
            return "Busqué «\(activity)» y no lo veo en tu agenda. ¿Lo tienes con otro nombre? Si me dices el título exacto lo borro. También puedes revisar el Calendario para ver tus bloques."

        case .attachReminderToEvent(let activity, let offsetMinutes, let note):
            // Atribuir el aviso al evento existente. Si no encuentra match,
            // mensaje claro — NO crear evento nuevo (era el bug que
            // generaba duplicados).
            guard let event = NovaResponder.findEventByApproxTitle(activity, in: events) else {
                let offsetLabel = offsetMinutes < 60 ? "\(offsetMinutes) min antes" : "\(offsetMinutes/60) h antes"
                return "Para ponerle aviso a «\(activity)» primero necesito ese evento en tu agenda. Si me das día y hora lo creo y le pongo el aviso \(offsetLabel) de una. Ej: «agenda \(activity) mañana a las 18 con aviso \(offsetLabel)»."
            }
            // Reemplazar offsets — no acumular. Si el user dice "30 min antes",
            // queremos UNA notif a -30 min, no las viejas + la nueva.
            // Al guardar se vuelven a programar todos, así que no hay duplicados.
            var updated = event
            updated.reminderOffsets = [offsetMinutes]
            if let note, !note.isEmpty {
                updated.reminderNotes = [note]
            } else {
                updated.reminderNotes = nil
            }
            guard updateEvent(updated) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
            updateNovaContext(
                from: userText,
                title: event.title,
                date: event.startTime,
                location: event.location,
                section: event.section,
                kind: .event,
                eventId: event.id
            )
            let offsetLabel = offsetMinutes < 60
                ? "\(offsetMinutes) min antes"
                : (offsetMinutes % 60 == 0 ? "\(offsetMinutes/60) h antes" : "\(offsetMinutes/60) h \(offsetMinutes%60) min antes")
            if let note, !note.isEmpty {
                return "Guardé un aviso \(offsetLabel) de «\(event.title)» para «\(note)»."
            }
            return "Guardé un aviso \(offsetLabel) de «\(event.title)»."

        case .rescheduleEventByActivity(let activity, let hour, let minute):
            // Buscar evento existente; si no aparece NO creamos uno nuevo
            // (era el bug). Devolver mensaje claro al usuario.
            guard let event = NovaResponder.findEventByApproxTitle(activity, in: events) else {
                let timeStr = String(format: "%02d:%02d", hour, minute)
                return "No tengo «\(activity)» en tu agenda como para moverlo. ¿Quieres que lo cree nuevo a las \(timeStr)? Dime «agenda \(activity) hoy a las \(timeStr)» y lo dejo listo."
            }
            // Construir la nueva fecha — mismo día que el evento original.
            let cal = Calendar.current
            let originalStart = event.startTime
            guard let newStart = cal.date(
                bySettingHour: hour, minute: minute, second: 0, of: originalStart
            ) else {
                return "Hubo un detalle con la hora. ¿Puedes decírmela en formato 24h, por ejemplo «a las 17:00»? Así muevo «\(event.title)» sin problema."
            }
            // Si el evento tiene endTime, conservar la duración.
            let newEnd: Date?
            if let oldEnd = event.endTime {
                let duration = oldEnd.timeIntervalSince(originalStart)
                newEnd = newStart.addingTimeInterval(duration)
            } else {
                newEnd = nil
            }
            // Aplicar la edición vía updateEvent (preserva id y sync).
            var updated = event
            updated.startTime = newStart
            if let newEnd = newEnd {
                updated.endTime = newEnd
            }
            guard updateEvent(updated) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
            updateNovaContext(
                from: userText,
                title: event.title,
                date: newStart,
                location: event.location,
                section: event.section,
                kind: .event,
                eventId: event.id
            )
            let timeLabel = DateFormatters.hourMinute.string(from: newStart)
            return "Listo. Moví «\(event.title)» a las \(timeLabel)."

        case .organizeDay:
            // Análisis REAL del día — no inventamos sugerencias genéricas.
            // Si no hay datos suficientes para una recomendación verdadera,
            // contestamos con un resumen y NO ensuciamos la Bandeja.
            return summarizeAndSuggest(forDayOrganization: userText)

        case .reviewPending:
            let allPending = pendingTodayTasks
            // Filtro por tema si el usuario lo indicó ("...de la universidad",
            // "...del trabajo", "...de la casa"). Usamos keywords fuzzy contra
            // el title + notes de cada tarea.
            let topicKeywords = NovaResponder.topicKeywords(in: userText.lowercased())
            let pending: [FocusTask]
            let topicLabel: String?
            if let kw = topicKeywords {
                topicLabel = kw.label
                pending = allPending.filter { task in
                    let haystack = (task.title + " " + (task.notes ?? "")).lowercased()
                    return kw.keywords.contains { haystack.contains($0) }
                }
            } else {
                topicLabel = nil
                pending = allPending
            }
            if pending.isEmpty {
                if let label = topicLabel {
                    return "No tienes tareas de \(label) en tu lista de hoy. ¿Quieres que te muestre todas las que quedan por hacer, o agrego algo nuevo?"
                }
                return "Tu lista de tareas de hoy está limpia. Buen momento para enfocarte en algo importante — dime si quieres que organicemos lo que viene."
            }
            let preview = pending.prefix(5).map { "• \($0.title)" }.joined(separator: "\n")
            let count = pending.count
            let header: String
            if let label = topicLabel {
                header = count == 1
                    ? "Tienes 1 tarea de \(label):"
                    : "Tienes \(count) tareas de \(label):"
            } else {
                header = count == 1
                    ? "Tienes 1 tarea hoy:"
                    : "Tienes \(count) tareas hoy:"
            }
            return "\(header)\n\(preview)"

        case .reviewToday:
            // Eventos visibles para el usuario — incluye demo en modo demo.
            // Sin esto, la primera experiencia del usuario nuevo era:
            // ve 3 eventos en Mi Día (los demos) pero Nova responde
            // "nada agendado" — contradicción confusa que rompe la beta.
            let evts: [FocusEvent]
            if hasUserEvents {
                evts = todayEvents().sorted { $0.startTime < $1.startTime }
            } else if isInDemoMode {
                evts = DemoDataProvider.shared.exampleTodayEvents()
                    .filter { !dismissedDemoEventTitles.contains($0.title) }
                    .sorted { $0.startTime < $1.startTime }
            } else {
                evts = []
            }
            let pending = pendingTodayTasks
            if evts.isEmpty && pending.isEmpty {
                return "Tu día está despejado. Si quieres armar un plan, dime qué tienes en mente y lo agendamos. También puedo crearte una tarea rápida si hay algo pendiente."
            }
            let fmt = DateFormatter()
            fmt.dateFormat = "HH:mm"
            fmt.locale = Locale(identifier: "es")
            var lines: [String] = []
            for e in evts {
                lines.append("• \(fmt.string(from: e.startTime)) — \(e.title)")
            }
            if !pending.isEmpty {
                let label = pending.count == 1 ? "1 tarea pendiente" : "\(pending.count) tareas pendientes"
                lines.append("+ \(label)")
            }
            let header = evts.count == 1 ? "Tienes 1 evento hoy:" : "Tienes \(evts.count) eventos hoy:"
            return "\(header)\n\(lines.joined(separator: "\n"))"

        case .askAboutDemo:
            return "Los ejemplos solo aparecen mientras no tengas datos tuyos. Apenas creas tu primer evento o tarea, se reemplazan automáticamente."

        case .annotateTaskCorrection(let subject, let correctionNote):
            // Fuzzy match contra todas las tareas activas. Si encontramos
            // 1 sola → update notes. Si encontramos varias → mencionamos
            // las opciones para que el usuario elija (no editamos a ciegas).
            let activeTasks = tasks.filter { !$0.done }
            let subjectLower = subject.lowercased()
                .trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!?"))
            let matches = activeTasks.filter { task in
                let haystack = task.title.lowercased() + " " + (task.notes ?? "").lowercased()
                // Match si TODO token del subject aparece en haystack.
                let tokens = subjectLower.split(separator: " ").filter { $0.count >= 3 }
                guard !tokens.isEmpty else {
                    return haystack.contains(subjectLower)
                }
                return tokens.allSatisfy { haystack.contains($0) }
            }
            if matches.isEmpty {
                return "Busqué una tarea sobre «\(subject)» y no la veo en tu lista. ¿Quieres que la cree con esa corrección anotada? Dime «crea tarea \(subject)» y la dejo lista."
            }
            if matches.count > 1 {
                let titles = matches.prefix(3).map { "• \($0.title)" }.joined(separator: "\n")
                return "Tengo varias tareas relacionadas con «\(subject)»:\n\(titles)\n¿En cuál anoto la corrección? Dime el título tal como aparece."
            }
            var task = matches[0]
            let existing = task.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            task.notes = existing.isEmpty
                ? correctionNote
                : "\(existing)\n\(correctionNote)"
            guard updateTask(task) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
            return "Listo, anoté la corrección en «\(task.title)»: \(correctionNote)"

        case .annotateDependency(let prerequisite, let dependent):
            // Buscamos las 2 tareas. Anotamos en la dependiente que
            // "primero hay que X". No reordenamos automáticamente.
            let activeTasks = tasks.filter { !$0.done }
            let prereqMatches = activeTasks.filter { task in
                let h = task.title.lowercased() + " " + (task.notes ?? "").lowercased()
                return prerequisite.lowercased().split(separator: " ")
                    .filter { $0.count >= 3 }
                    .allSatisfy { h.contains($0) }
            }
            let dependentMatches = activeTasks.filter { task in
                let h = task.title.lowercased() + " " + (task.notes ?? "").lowercased()
                return dependent.lowercased().split(separator: " ")
                    .filter { $0.count >= 3 }
                    .allSatisfy { h.contains($0) }
            }
            if let dep = dependentMatches.first {
                var task = dep
                let prereqNote = "Primero: \(prerequisite)."
                let existing = task.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                task.notes = existing.isEmpty ? prereqNote : "\(existing)\n\(prereqNote)"
                guard updateTask(task) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
                let prereqFound = prereqMatches.first != nil
                if prereqFound {
                    return "Anotado. Antes de «\(dep.title)» va «\(prerequisite)»."
                }
                return "Anotado en «\(dep.title)»: primero «\(prerequisite)»."
            }
            return "Para anotar la dependencia necesito tener «\(dependent)» como tarea. Si quieres, dime «crea tarea \(dependent)» y de inmediato le agrego que primero va «\(prerequisite)»."

        case .proposeActionPlan(let actions):
            // Guardar la propuesta para que el siguiente "sí, agrégalo"
            // la ejecute. NO crear nada hasta confirmación explícita —
            // la regla de producto es que textos largos no se ejecutan solos.
            novaContext.pendingActionPlan = actions
            novaContext.updatedAt = Date()
            let bullets = actions.enumerated().map { idx, action in
                "\(idx + 1). \(action.title)"
            }.joined(separator: "\n")
            let count = actions.count
            return "Entendí \(count) acciones. Te las puedo organizar como tareas:\n\(bullets)\n\n¿Las agrego a tu lista? Responde «sí, agrégalas» y las creo."

        case .confirmActionPlan:
            guard let plan = novaContext.pendingActionPlan, !plan.isEmpty else {
                return "No tengo una lista propuesta esperando confirmación. Pégame tus acciones (una por línea) y te las organizo como tareas listas para confirmar."
            }
            // Decidir distribución según userText:
            //   "para hoy y mañana" → primera mitad hoy, segunda mañana
            //   "para mañana" → todas mañana
            //   "para hoy" / "sí, agrégalas" / default → todas hoy
            let lower = userText.lowercased()
            enum PlanDistribution { case allToday, allTomorrow, splitTodayTomorrow }
            let distribution: PlanDistribution
            if lower.contains("para hoy y mañana") || lower.contains("para hoy y manana")
                || lower.contains("entre hoy y mañana") || lower.contains("entre hoy y manana")
                || lower.contains("repart") || lower.contains("distribu") {
                distribution = .splitTodayTomorrow
            } else if (lower.contains("para mañana") || lower.contains("para manana"))
                       && !(lower.contains("para hoy")) {
                distribution = .allTomorrow
            } else {
                distribution = .allToday
            }
            let cal = Calendar.current
            let tomorrowDate = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))
            let splitAt: Int = {
                guard distribution == .splitTodayTomorrow else { return plan.count }
                return Int(ceil(Double(plan.count) / 2.0))
            }()
            var todayTitles: [String] = []
            var tomorrowTitles: [String] = []
            for (idx, action) in plan.enumerated() {
                let subtasksModels = action.subtasks
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .map { FocusSubtask(title: $0) }
                let goesTomorrow: Bool
                switch distribution {
                case .allToday:           goesTomorrow = false
                case .allTomorrow:        goesTomorrow = true
                case .splitTodayTomorrow: goesTomorrow = idx >= splitAt
                }
                let category: TaskCategory = goesTomorrow ? .semana : .hoy
                let dueDate: Date? = goesTomorrow ? tomorrowDate : cal.startOfDay(for: Date())
                let task = FocusTask(
                    title: action.title,
                    notes: action.notes,
                    priority: action.priority,
                    category: category,
                    dueDate: dueDate,
                    subtasks: subtasksModels
                )
                guard addTask(task) else { return "No pude guardar este cambio. Inténtalo de nuevo." }
                if goesTomorrow {
                    tomorrowTitles.append(action.title)
                } else {
                    todayTitles.append(action.title)
                }
            }
            novaContext.pendingActionPlan = nil
            novaContext.updatedAt = Date()
            switch distribution {
            case .allToday:
                return plan.count == 1
                    ? "Listo, creé 1 tarea en tu lista de hoy."
                    : "Listo, creé \(plan.count) tareas en tu lista de hoy. Dime si quieres mover alguna a otra fecha."
            case .allTomorrow:
                return plan.count == 1
                    ? "Listo, dejé 1 tarea para mañana."
                    : "Listo, dejé \(plan.count) tareas para mañana."
            case .splitTodayTomorrow:
                let hoyList = todayTitles.map { "• \($0)" }.joined(separator: "\n")
                let mañList = tomorrowTitles.map { "• \($0)" }.joined(separator: "\n")
                return "Las repartí entre hoy y mañana:\nHoy:\n\(hoyList)\n\nMañana:\n\(mañList)"
            }

        case .smallTalk(let reply):
            return reply

        case .clarify:
            // No short-circuit en clarify — el caller decide si llamar al
            // backend para que pregunte mejor o usar el local responder.
            return nil
        }
    }

    /// Construye un PendingClarification para el chat a partir de un
    /// ClarifyReason del parser local. Espejo de `buildPendingClarification`
    /// de MiDiaView, pero con `source: .novaChat`.
    private func buildChatPendingClarification(
        from reason: NovaIntent.ClarifyReason,
        userText: String
    ) -> PendingClarification? {
        let lower = userText.lowercased()
        let wantsReminder = lower.contains("acu") || lower.contains("recu")
        let section = NovaResponder.guessSection(for: userText)
        switch reason {
        case .eventNeedsTime(let title, let date):
            return PendingClarification(
                originalInput: userText,
                kind: wantsReminder ? .reminder : .event,
                proposedTitle: title,
                proposedDate: date,
                proposedSection: section,
                wantsReminder: wantsReminder,
                missingFields: [.time],
                questionAsked: "¿A qué hora?",
                source: .novaChat
            )
        case .eventNeedsDateTime(let title):
            return PendingClarification(
                originalInput: userText,
                kind: wantsReminder ? .reminder : .event,
                proposedTitle: title,
                proposedDate: nil,
                proposedSection: section,
                wantsReminder: wantsReminder,
                missingFields: [.date, .time],
                questionAsked: "¿Para qué día y hora?",
                source: .novaChat
            )
        case .taskNeedsTitle, .eventNeedsTitle, .noContext, .unclear:
            return nil
        }
    }

    @MainActor
    private func fallbackNoteForChat(error: NovaServiceError) -> String? {
        // Política 2026-06-13 (user spec): el fallback local estando LOGUEADO
        // NUNCA debe ser silencioso. Antes los errores de servidor
        // (timeout/serviceUnavailable/server/...) devolvían nil → parecía que
        // Nova funcionó cuando en realidad cayó al parser local. Ahora SIEMPRE
        // mostramos una nota honesta que deja claro que se usó el respaldo
        // local, no la IA real. El texto vive en NovaServiceError.
        // emptyMessage/messageTooLong no llegan acá (no hacen fallback).
        let note = error.loggedInFallbackNote
        return note.isEmpty ? nil : "(\(note))"
    }

    func runQuickAction(_ action: NovaQuickAction) { sendNovaMessage(action.userText) }

    // MARK: - Memoria (comandos directos de chat)

    /// Genera el texto de confirmación humano cuando Nova ACABA de
    /// aprender una memoria. La idea es que el user sienta "ah, lo
    /// recordó" sin tener que ver acción técnica. Cada categoría usa
    /// formato distinto para que se lea natural.
    func replyForLearnedMemory(_ memory: NovaMemory) -> String {
        switch memory.category {
        case .personAlias:
            // value tiene formato "Nombre (rol)" o "Nombre". Extraemos
            // el rol para frase natural si está disponible.
            if let openParen = memory.value.firstIndex(of: "("),
               let closeParen = memory.value.lastIndex(of: ")") {
                let name = memory.value[..<openParen]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let role = memory.value[memory.value.index(after: openParen)..<closeParen]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if role.lowercased().hasPrefix("mi ") {
                    // "mi coordinador" / "mi hijo" — ya viene con posesivo.
                    return "Listo, guardé que \(name) es \(role.lowercased())."
                } else {
                    // "coordinador" / "polola" — agregamos "tu".
                    return "Listo, guardé que \(name) es tu \(role.lowercased())."
                }
            }
            return "Listo, guardé que \(memory.value) es persona conocida."
        case .courseAlias:
            return "Listo, ya sé que cuando digas «\(memory.key)» te refieres a \(memory.value)."
        case .preference:
            return "Anotado. Lo tomo en cuenta para próximas sugerencias."
        case .schedulingRule:
            return "Listo, voy a respetar esa regla cuando agende cosas."
        case .appBehaviorRule:
            return "Listo, lo aplico de ahora en adelante."
        case .projectContext:
            return "Listo, lo agrego al contexto de tus proyectos."
        case .academicContext:
            return "Listo, lo guardo en tu contexto académico."
        }
    }

    /// Si `trimmed` es un comando directo sobre la memoria de Nova
    /// ("qué sabes de mí", "qué recuerdas", "olvida X", "olvida todo"),
    /// devuelve el reply listo para mostrar. Caller debería abortar el
    /// procesamiento normal y mostrar este texto.
    ///
    /// Devuelve `nil` si NO es un comando de memoria → caller continúa
    /// con parse/backend normal.
    func handleMemoryCommand(trimmed: String) -> String? {
        let lower = trimmed.lowercased()

        // 1) Lectura: "¿qué sabes de mí?" / "qué recuerdas" / "muéstrame tu memoria"
        let readPatterns = [
            "qué sabes de mí", "que sabes de mi", "qué sabes de mi",
            "qué recuerdas", "que recuerdas",
            "muéstrame tu memoria", "muestrame tu memoria",
            "qué tienes guardado", "que tienes guardado",
            "qué tienes en memoria", "que tienes en memoria"
        ]
        if readPatterns.contains(where: { lower.contains($0) }) {
            guard settings.novaMemoryEnabled else { return "La memoria está desactivada. Puedes activarla en Ajustes › Lo que sabe de ti." }
            let memories = NovaMemoryStore.shared.allActiveMemoriesHuman(maxEntries: 20)
            guard !memories.isEmpty else {
                return "Todavía no tengo nada guardado. Cuéntame cosas sobre ti — quiénes son las personas importantes, qué ramos llevas, qué prefieres — y voy memorizando."
            }
            let bullets = memories.map { "• \($0.text)" }.joined(separator: "\n")
            return "Esto es lo que recuerdo de ti:\n\(bullets)\n\nSi algo está mal o ya no aplica, dime «olvida X»."
        }

        // 2) Borrado individual: "olvida X" / "olvídate de X" / "borra de tu memoria X"
        let forgetPatterns: [String] = [
            #"^olvid[aá](?:te de)?\s+(.+)$"#,
            #"^borra de tu memoria\s+(.+)$"#,
            #"^quita de tu memoria\s+(.+)$"#,
            #"^elimina de tu memoria\s+(.+)$"#
        ]
        for pattern in forgetPatterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let ns = trimmed as NSString
            let range = NSRange(location: 0, length: ns.length)
            guard let match = regex.firstMatch(in: trimmed, range: range),
                  match.numberOfRanges >= 2 else { continue }
            let target = ns.substring(with: match.range(at: 1))
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?¿¡ "))
            // Caso especial: "olvida todo" / "todo" → clear all.
            if ["todo", "todas", "toda", "todos"].contains(target.lowercased()) {
                let action = BackendAction.forgetMemory(key: "__all__")
                novaPendingProposal = NovaPendingProposal(summary: "Confirma si quieres borrar tus memorias.",
                    actionLabels: ["Olvidar todas las memorias guardadas"], actions: [action], localIntents: [],
                    userText: trimmed, generation: accountGeneration,
                    reviewedMemories: NovaMemoryStore.shared.activeMemories)
                return "Revisa y confirma si quieres olvidar todas las memorias guardadas."
            }
            // Buscar memorias cuya key o value contenga `target`.
            let lowerTarget = target.lowercased()
            let matches = NovaMemoryStore.shared.allActiveMemoriesHuman(maxEntries: 100)
                .filter { $0.text.lowercased().contains(lowerTarget) }
            guard !matches.isEmpty else {
                return "No tengo nada guardado sobre «\(target)»."
            }
            for m in matches {
                NovaMemoryStore.shared.deactivate(id: m.id)
                if !NovaMemoryStore.shared.lastPersistenceSucceeded { return "No pude guardar el borrado de memoria. Inténtalo de nuevo." }
            }
            let label = matches.count == 1 ? "una memoria" : "\(matches.count) memorias"
            return "Listo, olvidé \(label) relacionada\(matches.count == 1 ? "" : "s") con «\(target)»."
        }

        return nil
    }

    // MARK: - Ajustes

    @discardableResult
    func updateSettings(_ mutator: (inout AppSettings) -> Void) -> Bool {
        let before = settings
        var copy = settings
        mutator(&copy)
        // One canonical reminder preference; the legacy mirror remains encoded
        // for compatibility with previous versions and imported settings.
        copy.notificationsEnabled = copy.remindersEnabled
        guard FocusLocalStore.saveSync(copy, forKey: .settings) else {
            localSaveError = "No pudimos guardar el ajuste. Revisa el espacio disponible en tu iPhone e inténtalo de nuevo."
            HapticManager.shared.warning()
            return false
        }
        localSaveError = nil
        settings = copy
        HapticManager.shared.tick()
        if before.preferredName != settings.preferredName || before.liveActivityEnabled != settings.liveActivityEnabled ||
            before.leaveAlertsEnabled != settings.leaveAlertsEnabled || before.travelMode != settings.travelMode { syncWidgetSnapshot() }
        if before.writingHours != settings.writingHours { keepNotesInHours() }
        if before.remindersEnabled != settings.remindersEnabled ||
            before.proactiveAdviceEnabled != settings.proactiveAdviceEnabled || before.adviceTopic != settings.adviceTopic ||
            // El estilo y el nombre cambian el texto de los avisos ya programados.
            before.novaPersonality != settings.novaPersonality || before.preferredName != settings.preferredName ||
            before.morningSummaryEnabled != settings.morningSummaryEnabled || before.dayNotesEnabled != settings.dayNotesEnabled ||
            before.morningSummaryMinutes != settings.morningSummaryMinutes || before.eventAlertStyle != settings.eventAlertStyle ||
            before.writingHours != settings.writingHours || before.routeApp != settings.routeApp {
            resyncAllLocalNotifications()
        }
        return true
    }

    // MARK: - Reset / borrar datos locales

    /// Vuelve al estado inicial con datos de ejemplo (in-memory + disk).
    /// Equivale a "como cuando instalaste la app por primera vez".
    /// **Importante**: NO pre-seedeamos sugerencias en el store. Las demos
    /// vuelven a aparecer como fallback dinámico vía `displaySuggestions`.
    /// También se limpian los descartes de demo — al restablecer, los
    /// ejemplos vuelven a estar visibles.
    func resetToDemoState() {
        clearAllLocalData()
    }

    /// Clears the active partition only, including memory, widget state and
    /// pending writes. Other accounts and unassigned recovery data stay isolated.
    func clearAllLocalData() {
        restoringHomeReply = true
        homeReplyDeadlineTask?.cancel()
        accountGeneration = UUID()
        syncTask?.cancel()
        syncTask = nil
        retryTask?.cancel()
        retryTask = nil
        cancelNovaRequest()
        connections.disconnectAll()
        links.removeAll()
        FocusLocalStore.clearAll()
        NovaMemoryStore.shared.clearAll()
        // Lo que ya está en el calendario queda ahí: borrar los datos de Focus no borra la agenda de la persona.
        calendarCopyTask?.cancel()
        (calendarCopies, calendarCopyProblem, isCopyingToCalendar) = (CalendarCopies(), nil, false)
        events = []
        tasks = []
        outbox = FocusSyncOutbox()
        recoveryEventIDs = [:]
        recoveryTaskIDs = [:]
        novaAppliedActionIDs = []
        repeatRules = nil
        refreshPendingDeletes()
        suggestions = []
        novaMessages = []
        unsentDrafts = [:]
        fieldTexts = [:]
        hilanteInitiatives = []
        dayNotesTask?.cancel()
        dayNotesTask = nil
        dayNotes = DayNoteBook()
        tripsTask?.cancel()
        trips = []
        goalBook = GoalBook()
        birthdayBook = BirthdayBook()
        modeBook = ModeBook()
        planBook = PlanBook()
        placeBook = PlaceBook()
        phoneBook = PhoneBook()
        handyBook = HandyBook()
        doorAsked = nil
        placeOffer = nil
        stopErrandTask()
        withdrawErrandAlerts(errands)
        for errand in errands { if let attempt = errand.attempt { ErrandCourier.discardMail(for: attempt.id) } }
        errands = []
        homeReplyState = nil
        homeReplyPhase = .hidden
        settings = .defaults
        novaContext = NovaContext()
        (systemEvents, allDayEvents) = ([], [])
        hiddenSystemEvents = []
        restoringHomeReply = false
        dismissedDemoEventTitles = []
        dismissedDemoTaskTitles = []
        lastSyncAt = nil
        notificationPermissionDenied = false
        syncState = syncCredentials == nil ? .demo : .idle
        syncWidgetSnapshot()
        resyncAllLocalNotifications()
        HapticManager.shared.success()
    }

}

/// Memoria persistente de Nova — versión local (UserDefaults) que se
/// usa antes de implementar tabla Supabase. Guarda preferencias, alias
/// y reglas útiles del usuario que mejoran futuras interpretaciones.
///
/// Diseño: tipo enum-categorizado + key/value. Cada `NovaMemory` tiene
/// categoría (preference, person_alias, course_alias, etc.), key (la
/// frase del usuario o el alias), value (la expansión / valor real),
/// timestamps y un flag isActive.
///
/// Persistencia: UserDefaults JSON-encoded array bajo
/// `focus.v1.nova.memories`. Tope ~200 entradas; al pasarlo, se
/// purgan las más antiguas inactivas. Migrable a Supabase en C5/C6
/// con misma forma.
///
/// NO guardar info sensible (salud, ubicación, financiero) salvo que
/// el usuario lo pida explícitamente. Por defecto los handlers que
/// agregan memorias filtran categorías permitidas.
enum NovaMemoryCategory: String, Codable, CaseIterable {
    case preference          // "prefiero pendientes sin hora"
    case personAlias         // "Juan Pablo = mi coordinador"
    case courseAlias         // "teorías = Teorías de la Comunicación"
    case projectContext      // "Focus, Kairos, Spark son mis proyectos"
    case schedulingRule      // "mis clases suelen ser en la mañana"
    case academicContext     // "mi universidad usa ramos"
    case appBehaviorRule     // "no inventes duración de 1 hora"
}

/// Una entrada de memoria persistente.
struct NovaMemory: Codable, Equatable, Identifiable {
    var id: UUID
    var category: NovaMemoryCategory
    /// Clave de búsqueda — keyword o frase que el usuario suele decir
    /// (ej. "teorías", "Juan Pablo", "fútbol"). Lowercased para match.
    var key: String
    /// Valor / expansión asociada (ej. "Teorías de la Comunicación",
    /// "Juan Pablo Barros, coordinador").
    var value: String
    /// 0.0–1.0. Cuándo viene de un alias explícito ("cuando diga X me
    /// refiero a Y") confidence = 1.0. Cuando viene de inferencia
    /// pasiva, < 1.0.
    var confidence: Double
    /// "user_explicit", "inferred", "system_default".
    var source: String
    var createdAt: Date
    var updatedAt: Date
    var lastUsedAt: Date?
    var isActive: Bool

    init(
        id: UUID = UUID(),
        category: NovaMemoryCategory,
        key: String,
        value: String,
        confidence: Double = 1.0,
        source: String = "user_explicit",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        lastUsedAt: Date? = nil,
        isActive: Bool = true
    ) {
        self.id = id
        self.category = category
        self.key = key.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        self.value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        self.confidence = max(0, min(1, confidence))
        self.source = source
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastUsedAt = lastUsedAt
        self.isActive = isActive
    }
}

/// Store local de NovaMemory. Singleton para acceso desde
/// FocusDataStore. Persistencia inmediata en UserDefaults.
final class NovaMemoryStore: ObservableObject {
    static let shared = NovaMemoryStore()

    private var userDefaultsKey: String { FocusLocalStore.scopedStorageKey(for: "focus.v1.nova.memories") }
    private let maxEntries = 200
    private var cache: [NovaMemory] = []
    private var committedCache: [NovaMemory] = []
    private(set) var lastPersistenceSucceeded = true

    private init() {
        loadFromDisk()
    }

    func reloadForCurrentAccount() {
        objectWillChange.send()
        cache = []
        loadFromDisk()
    }

    // MARK: - CRUD básico

    /// Devuelve todas las memorias activas, ordenadas por recencia.
    var activeMemories: [NovaMemory] {
        cache.filter { $0.isActive }
            .sorted { ($0.lastUsedAt ?? $0.updatedAt) > ($1.lastUsedAt ?? $1.updatedAt) }
    }

    /// Inserta o actualiza una memoria por (category, key). Si ya existía
    /// una con la misma clave en la misma categoría, actualiza value +
    /// confidence (toma el mayor) + updatedAt. Devuelve la versión final.
    @discardableResult
    func upsert(_ memory: NovaMemory) -> NovaMemory {
        // La IA cambia a veces la categoría de lo mismo: quedaban los dos datos, contradictorios.
        let key = Self.plainKey(memory.key)
        if let existingIdx = cache.firstIndex(where: { $0.category == memory.category && Self.plainKey($0.key) == key })
            ?? cache.firstIndex(where: { Self.plainKey($0.key) == key }) {
            var existing = cache[existingIdx]
            existing.category = memory.category
            existing.value = memory.value
            existing.confidence = max(existing.confidence, memory.confidence)
            existing.source = memory.source
            existing.updatedAt = Date()
            existing.isActive = true
            cache[existingIdx] = existing
            saveToDisk()
            return existing
        }
        let newMem = memory
        cache.insert(newMem, at: 0)
        purgeIfNeeded()
        saveToDisk()
        return newMem
    }

    /// Lo que la IA pide olvidar: por su clave, por lo que dice completo o por una parte. En palabras
    /// enteras: «Ana es tu amiga» no es «Mariana es tu amiga», ni «Trabajas», «Trabajas por turnos».
    func matching(_ key: String) -> [NovaMemory] {
        let wanted = Self.plainKey(key), all = activeMemories
        guard !wanted.isEmpty else { return [] }
        for found in [all.filter { Self.plainKey($0.key) == wanted }, all.filter { Self.plainKey($0.value) == wanted }] where !found.isEmpty { return found }
        return all.filter { "_\(Self.plainKey($0.value))_".contains("_\(wanted)_") }
    }

    /// «juan pablo» y «juan_pablo» son la misma clave.
    private static func plainKey(_ key: String) -> String {
        AboutMe.fold(key).split { !$0.isLetter && !$0.isNumber }.joined(separator: "_")
    }

    /// Un nombre leído en un título: no pisa lo que la persona contó, ni vuelve si dijo que no es alguien.
    private func noticeName(_ memory: NovaMemory) {
        let key = Self.plainKey(memory.key)
        guard !cache.contains(where: { [key, "gente_" + key].contains(Self.plainKey($0.key)) && (!$0.isActive || !$0.source.hasPrefix("inferred")) }) else { return }
        upsert(memory)
    }

    /// Marca como inactiva (soft-delete). Para hard-delete usar `delete`.
    func deactivate(id: UUID) {
        guard let idx = cache.firstIndex(where: { $0.id == id }) else { return }
        cache[idx].isActive = false
        cache[idx].updatedAt = Date()
        saveToDisk()
    }

    func delete(id: UUID) {
        cache.removeAll { $0.id == id }
        saveToDisk()
    }

    func clearAll() {
        cache.removeAll()
        saveToDisk()
    }

    // MARK: - Búsqueda relevante

    /// Devuelve memorias cuya `key` aparece como substring en el texto
    /// dado (case-insensitive). Ordenadas por confidence × recencia.
    /// Usado para enriquecer el contexto al interpretar un mensaje.
    func relevantMemories(for text: String, limit: Int = 5) -> [NovaMemory] {
        let lower = text.lowercased()
        let matches = activeMemories.filter { mem in
            !mem.key.isEmpty && lower.contains(mem.key)
        }
        return Array(matches.prefix(limit))
    }

    /// Busca el value de una memoria por categoría + key exacta (lower).
    /// Útil para expandir un alias: "teorías" → "Teorías de la Comunicación".
    func valueFor(category: NovaMemoryCategory, key: String) -> String? {
        let normalized = key.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let match = cache.first {
            $0.isActive && $0.category == category && $0.key == normalized
        }
        if let match {
            touchLastUsed(id: match.id)
            return match.value
        }
        return nil
    }

    /// Marca una memoria como recientemente usada (mueve lastUsedAt).
    /// Usado por relevantMemories cuando una memoria informa una
    /// interpretación → la sube en el ranking.
    func touchLastUsed(id: UUID) {
        guard let idx = cache.firstIndex(where: { $0.id == id }) else { return }
        cache[idx].lastUsedAt = Date()
        // Capture and persist under the same account before a transition.
        saveToDisk()
    }

    // MARK: - Persistencia

    private static func reworded(_ memory: NovaMemory) -> NovaMemory {
        var copy = memory
        copy.value = Goals.reworded(memory.value)
        return copy
    }

    private func loadFromDisk() {
        if let saved = FocusLocalStore.load([NovaMemory].self, forKey: .novaMemories) {
            cache = saved.map(Self.reworded)
            committedCache = cache
            lastPersistenceSucceeded = true
            return
        }
        defer { committedCache = cache; lastPersistenceSucceeded = true }
        guard let data = UserDefaults.standard.data(forKey: userDefaultsKey) else {
            cache = []
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            cache = try decoder.decode([NovaMemory].self, from: data).map(Self.reworded)
        } catch {
            debugLog("[NovaMemory] load failed: \(error). Reset cache.")
            cache = []
        }
    }

    private func saveToDisk() {
        objectWillChange.send()
        lastPersistenceSucceeded = FocusLocalStore.saveSync(cache, forKey: .novaMemories)
        if lastPersistenceSucceeded { committedCache = cache }
        else { cache = committedCache }
    }

    private func learn(_ memory: NovaMemory) -> NovaMemory? {
        let saved = upsert(memory)
        return lastPersistenceSucceeded ? saved : nil
    }

    /// Only relevant, bounded, non-sensitive context leaves this device.
    func contextForRequest(_ text: String) -> [String] {
        let stopWords: Set<String> = ["para", "como", "tengo", "quiero", "mañana", "hoy", "esta", "esto", "hacer", "puedes", "recuerda"]
        func tokens(_ value: String) -> Set<String> {
            Set(value.lowercased().folding(options: .diacriticInsensitive, locale: .current)
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { $0.count >= 4 && !stopWords.contains($0) })
        }
        let query = tokens(text)
        var remaining = 2600
        // Lo que sabe de la persona va siempre, primero lo relacionado con el
        // mensaje: «quiero ir al gimnasio» no nombra «Sportlife en la mañana».
        // Lo sensible nunca sale del iPhone.
        // Un nombre leído en la agenda, sin saber quién es, no le dice nada a la IA.
        let allowed = activeMemories.filter { !$0.isOnlyAName && !NovaMemoryPrivacy.isSensitive(key: $0.key, value: $0.value) }
        let related = allowed.filter { !query.intersection(tokens($0.key + " " + $0.value)).isEmpty }
        return (related + allowed.filter { memory in !related.contains { $0.id == memory.id } }).prefix(30).compactMap { memory in
            let line = String((memory.key + ": " + memory.value).prefix(240))
            guard line.count <= remaining else { return nil }
            remaining -= line.count
            return line
        }
    }

    private func purgeIfNeeded() {
        guard cache.count > maxEntries else { return }
        // Borrar inactivas más antiguas primero.
        cache.sort { (a, b) -> Bool in
            if a.isActive != b.isActive { return a.isActive }  // activas primero
            return a.updatedAt > b.updatedAt  // recientes primero
        }
        cache = Array(cache.prefix(maxEntries))
    }
}

// MARK: - Detección de alias en el texto del usuario

extension NovaMemoryStore {
    /// Intenta detectar si el usuario está enseñándole a Nova un alias
    /// con frases tipo:
    ///   "cuando diga teorías me refiero a Teorías de la Comunicación"
    ///   "Juan Pablo es mi coordinador"
    ///   "Urrutia es mi amigo"
    ///   "prefiero que los eventos sin hora queden como pendientes"
    ///
    /// Si detecta un alias claro, lo guarda y devuelve el NovaMemory
    /// creado. Sin coincidencia retorna nil — el caller deja seguir
    /// el flujo normal.
    @discardableResult
    func tryLearnFromUserText(_ text: String) -> NovaMemory? {
        lastPersistenceSucceeded = true
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, NovaMemoryPrivacy.canRemember(trimmed, userText: trimmed) else { return nil }
        let lower = trimmed.lowercased()

        // Patrón 1: "cuando diga X me refiero a Y" / "cuando digo X me refiero a Y"
        let pattern1 = #"cuando dig[oa]\s+(.+?)\s+me refiero a\s+(.+)$"#
        if let regex = try? NSRegularExpression(pattern: pattern1, options: [.caseInsensitive]),
           let match = regex.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..., in: trimmed)
           ),
           match.numberOfRanges >= 3,
           let r1 = Range(match.range(at: 1), in: trimmed),
           let r2 = Range(match.range(at: 2), in: trimmed) {
            let key = String(trimmed[r1])
            let value = String(trimmed[r2])
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?¿¡"))
            // Heurística para clasificar:
            // - si contiene "ramo/clase/curso/teoría/historia/lenguaje" → courseAlias
            // - si parece nombre propio → personAlias
            // - default → preference
            let cat: NovaMemoryCategory = inferCategoryFromValue(value, originalKey: key)
            return learn(NovaMemory(
                category: cat, key: key, value: value,
                confidence: 1.0, source: "user_explicit"
            ))
        }

        // Patrón 2: "X es mi Y" — "Juan Pablo es mi coordinador",
        // "Urrutia es mi amigo", "la agustina es mi polola",
        // "Cristina es mi novia".
        //
        // Tres condiciones para tratarlo como personAlias:
        //   (a) role en personRoles ampliada — cubre familia, pareja,
        //       trabajo, estudios, vecinos, mascotas.
        //   (b) O bien `key` empieza con "la "/"el " (típico chileno
        //       coloquial para nombres propios: "la Cata", "el Juan").
        //   (c) O bien `key` empieza con mayúscula (nombre propio claro).
        //
        // En cualquiera de los tres casos, strippeamos "la "/"el " del key
        // y lo capitalizamos antes de guardar.
        let pattern2 = #"^(.+?)\s+es mi\s+(.+)$"#
        if let regex = try? NSRegularExpression(pattern: pattern2, options: [.caseInsensitive]),
           let match = regex.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..., in: trimmed)
           ),
           match.numberOfRanges >= 3,
           let r1 = Range(match.range(at: 1), in: trimmed),
           let r2 = Range(match.range(at: 2), in: trimmed) {
            let rawKey = String(trimmed[r1])
            let role = String(trimmed[r2])
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?¿¡"))

            // Lista AMPLIADA de roles personales (Spanish + chileno).
            let personRoles: Set<String> = [
                // familia directa
                "papá", "papa", "mamá", "mama", "padre", "madre",
                "hermano", "hermana", "hijo", "hija",
                // familia extendida
                "tío", "tia", "tía", "tio", "primo", "prima",
                "abuelo", "abuela", "sobrino", "sobrina",
                "cuñado", "cuñada", "cunado", "cunada",
                "suegro", "suegra", "ahijado", "ahijada",
                // pareja
                "esposo", "esposa", "marido", "señora",
                "novio", "novia", "pareja",
                "polola", "pololo",  // chileno
                "compañero", "compañera",  // pareja informal
                // amistad
                "amigo", "amiga", "amix", "mejor amigo", "mejor amiga",
                "vecino", "vecina", "compadre", "comadre",
                // trabajo
                "jefe", "jefa", "coordinador", "coordinadora",
                "asesor", "asesora", "mentor", "mentora",
                "colega", "asistente", "secretario", "secretaria",
                "socio", "socia", "supervisor", "supervisora",
                // estudios
                "profesor", "profesora", "profe",
                "maestro", "maestra", "tutor", "tutora",
                // salud
                "doctor", "doctora", "psicólogo", "psicologa",
                "psicóloga", "psicologo", "kinesiólogo", "kinesiologo",
                "psiquiatra", "terapeuta",
                // mascotas
                "perro", "perra", "gato", "gata", "mascota"
            ]
            let roleLower = role.lowercased()
            // Match exacto del rol O substring (cubre "profesor de historia",
            // "mejor amiga del colegio", etc.).
            let isKnownRole = personRoles.contains(roleLower)
                || personRoles.contains { roleLower.hasPrefix($0 + " ") || roleLower.hasPrefix($0 + ",") }
                || personRoles.contains { roleLower.contains(" " + $0 + " ") || roleLower.hasSuffix(" " + $0) }

            // Strip "la "/"el " del key (chileno coloquial: "la Cata" → "Cata").
            let cleanKey: String = {
                var k = rawKey
                if let r = k.range(of: #"^(?:la|el|las|los)\s+"#,
                                    options: [.regularExpression, .caseInsensitive]) {
                    k = String(k[r.upperBound...])
                }
                return k.trimmingCharacters(in: .whitespacesAndNewlines)
            }()

            // Determinar si key parece nombre propio.
            let cleanKeyHadArticle = cleanKey != rawKey
            let keyStartsUpper = cleanKey.first?.isUppercase ?? false
            let looksLikePerson = isKnownRole || cleanKeyHadArticle || keyStartsUpper

            if looksLikePerson && !cleanKey.isEmpty {
                let displayName = cleanKey.prefix(1).uppercased() + cleanKey.dropFirst()
                return learn(NovaMemory(
                    category: .personAlias,
                    key: cleanKey.lowercased(),
                    value: "\(displayName) (\(role))",
                    confidence: 0.9, source: "user_explicit"
                ))
            }
        }

        // Patrón 3: "prefiero ..." → preference
        if lower.hasPrefix("prefiero ") || lower.hasPrefix("me gusta ") {
            return learn(NovaMemory(
                category: .preference, key: trimmed, value: trimmed,
                confidence: 0.8, source: "user_explicit"
            ))
        }

        // Patrón 4 (Phase 3 — 2026-05-27): "X se llama Y" / "Y se llama X"
        // Captura nombres propios. Ej: "mi mamá se llama Susana".
        let pattern4 = #"^(.+?)\s+se llama\s+(.+)$"#
        if let regex = try? NSRegularExpression(pattern: pattern4, options: [.caseInsensitive]),
           let match = regex.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..., in: trimmed)
           ),
           match.numberOfRanges >= 3,
           let r1 = Range(match.range(at: 1), in: trimmed),
           let r2 = Range(match.range(at: 2), in: trimmed) {
            let entity = String(trimmed[r1])
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?¿¡"))
            let name = String(trimmed[r2])
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?¿¡"))
            // Si "entity" empieza con "mi/tu/su" → relación familiar/profesional.
            // Guardamos doble: nombre → entity, entity → nombre (resolución
            // bidireccional sencilla).
            return learn(NovaMemory(
                category: .personAlias,
                key: name.lowercased(),
                value: "\(name) (\(entity))",
                confidence: 0.95, source: "user_explicit"
            ))
        }

        // Patrón 5: "tengo un/una Y llamado/a X" — "tengo un hijo llamado Diego"
        let pattern5 = #"^tengo\s+(?:un|una)\s+(.+?)\s+llamad[oa]\s+(.+)$"#
        if let regex = try? NSRegularExpression(pattern: pattern5, options: [.caseInsensitive]),
           let match = regex.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..., in: trimmed)
           ),
           match.numberOfRanges >= 3,
           let r1 = Range(match.range(at: 1), in: trimmed),
           let r2 = Range(match.range(at: 2), in: trimmed) {
            let role = String(trimmed[r1])
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?¿¡"))
            let name = String(trimmed[r2])
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?¿¡"))
            return learn(NovaMemory(
                category: .personAlias,
                key: name.lowercased(),
                value: "\(name) (mi \(role))",
                confidence: 0.95, source: "user_explicit"
            ))
        }

        // Patrón 6: "mi Y es X" — variant of "X es mi Y" pero invertido.
        // "mi coordinador es Juan Pablo" → personAlias(Juan Pablo, "Juan Pablo (mi coordinador)").
        let pattern6 = #"^mi\s+(.+?)\s+es\s+(.+)$"#
        if let regex = try? NSRegularExpression(pattern: pattern6, options: [.caseInsensitive]),
           let match = regex.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..., in: trimmed)
           ),
           match.numberOfRanges >= 3,
           let r1 = Range(match.range(at: 1), in: trimmed),
           let r2 = Range(match.range(at: 2), in: trimmed) {
            let role = String(trimmed[r1])
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?¿¡"))
            let name = String(trimmed[r2])
                .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?¿¡"))
            // Solo si name parece nombre propio (mayúscula al inicio o
            // varias palabras).
            if let first = name.first, first.isUppercase {
                return learn(NovaMemory(
                    category: .personAlias,
                    key: name.lowercased(),
                    value: "\(name) (mi \(role))",
                    confidence: 0.9, source: "user_explicit"
                ))
            }
        }

        // Patrón 7: "no me gusta X" / "no quiero X" → preference negativa.
        if lower.hasPrefix("no me gusta ") || lower.hasPrefix("no quiero ") || lower.hasPrefix("odio ") {
            return learn(NovaMemory(
                category: .preference,
                key: trimmed.lowercased(),
                value: trimmed,
                confidence: 0.85, source: "user_explicit"
            ))
        }

        return nil
    }

    // MARK: - Inferencia pasiva desde eventos (Phase 3)

    /// Llamado tras crear un evento: si el título contiene "con [Nombre]"
    /// y el nombre se ve como nombre propio, registra alias suave (low
    /// confidence). El usuario puede ratificar después con "X es mi Y".
    ///
    /// Ej: usuario crea "Cumpleaños de Urrutia" → guardamos personAlias
    /// suave para "Urrutia". Próxima vez que diga "Urrutia" Nova tiene
    /// señal de que es una persona conocida.
    func passivelyLearnFromEvent(title: String) {
        guard !NovaMemoryPrivacy.isSensitive(title) else { return }
        let lowerTitle = title.lowercased()
        // Patrón A: "[noun] con [Name]"
        if let regex = try? NSRegularExpression(
            pattern: #"\bcon\s+([A-ZÁÉÍÓÚÑ][a-záéíóúñ]+(?:\s+[A-ZÁÉÍÓÚÑ][a-záéíóúñ]+)?)"#,
            options: []
        ) {
            let ns = title as NSString
            let range = NSRange(location: 0, length: ns.length)
            if let m = regex.firstMatch(in: title, range: range),
               m.numberOfRanges >= 2 {
                let name = ns.substring(with: m.range(at: 1))
                // Skip familia (papá/mamá/etc) — esos no son personas únicas.
                let familyWords: Set<String> = ["papá", "mamá", "papa", "mama",
                    "hermano", "hermana", "hijo", "hija", "padre", "madre",
                    "tío", "tía", "tio", "tia", "primo", "prima", "abuelo",
                    "abuela", "novio", "novia", "esposo", "esposa", "amigo",
                    "amiga", "polola", "pololo", "jefe", "jefa"]
                if !familyWords.contains(name.lowercased()) {
                    noticeName(NovaMemory(
                        category: .personAlias,
                        key: name.lowercased(),
                        value: name,
                        confidence: 0.4, source: "inferred_event"
                    ))
                }
            }
        }
        // Patrón B: "[noun] de [Name]" (cumpleaños de Urrutia, etc).
        // Solo cuando la palabra inicial es un evento social (cumpleaños,
        // cumple, fiesta, asado) — evita falsos positivos en "clase de
        // historia", "prueba de matemáticas", etc.
        let socialEvents = ["cumpleaños", "cumple", "fiesta", "asado", "matrimonio", "boda", "aniversario"]
        let socialRegexPart = socialEvents.joined(separator: "|")
        // El `de\s+(?:la\s+|el\s+)?` opcional: matches "de ", "de la ",
        // "de el "; SIN "la/el" sigue capturando ("cumpleaños de Urrutia"
        // → "Urrutia"; "cumpleaños de la Cata" → "Cata"; "cumpleaños Cata"
        // → "Cata"). Sin el "?" intermedio, "de Urrutia" sin la/el fallaba.
        if let regex = try? NSRegularExpression(
            // El nombre, con mayúscula: «Fiesta de fin de año» no es la fiesta de «fin de».
            pattern: "\\b(?i:\(socialRegexPart))\\s+(?i:de\\s+(?:la\\s+|el\\s+)?)?([A-ZÁÉÍÓÚÑ][a-záéíóúñ]+(?:\\s+[A-ZÁÉÍÓÚÑ][a-záéíóúñ]+)?)",
            options: []
        ) {
            let ns = title as NSString
            let range = NSRange(location: 0, length: ns.length)
            if let m = regex.firstMatch(in: title, range: range),
               m.numberOfRanges >= 2 {
                let name = ns.substring(with: m.range(at: 1))
                let familyWords: Set<String> = ["papá", "mamá", "papa", "mama"]
                if !familyWords.contains(name.lowercased()) {
                    noticeName(NovaMemory(
                        category: .personAlias,
                        key: name.lowercased(),
                        value: name,
                        confidence: 0.45, source: "inferred_social_event"
                    ))
                }
            }
        }
        _ = lowerTitle  // evitar warning unused
    }

    private func inferCategoryFromValue(_ value: String, originalKey: String) -> NovaMemoryCategory {
        let v = value.lowercased()
        let courseHints = ["teoría", "teoria", "historia", "lenguaje", "matemática",
                           "matematica", "literatura", "filosofía", "filosofia",
                           "comunicación", "comunicacion", "ramo", "clase", "curso"]
        if courseHints.contains(where: v.contains) {
            return .courseAlias
        }
        // Si el value parece nombre propio + apellido (2+ palabras capitalizadas)
        // y la key es corto → personAlias.
        let words = value.split(separator: " ")
        let capitalizedCount = words.filter { $0.first?.isUppercase ?? false }.count
        if capitalizedCount >= 2 && originalKey.count <= 20 {
            return .personAlias
        }
        return .preference
    }
}

// MARK: - Memory READ helpers (Phase 1 — wire-up 2026-05-27)

extension NovaMemoryStore {
    /// Sustituye en `text` cada `key` de courseAlias por su `value`.
    /// Solo aplica para courseAlias — los personAlias no se sustituyen
    /// (queremos preservar el nombre propio en el título; el rol se
    /// inyecta como contexto al backend, no se sustituye en el texto).
    ///
    /// Word-boundary case-insensitive. Devuelve el texto modificado.
    /// Si no hay match, devuelve el texto original sin tocar.
    ///
    /// Ejemplo:
    ///   Memoria: courseAlias("teorías" → "Teorías de la Comunicación")
    ///   Input:   "tengo prueba de teorías el viernes"
    ///   Output:  "tengo prueba de Teorías de la Comunicación el viernes"
    func expandAliases(in text: String) -> String {
        let courseAliases = cache.filter { $0.isActive && $0.category == .courseAlias }
        guard !courseAliases.isEmpty else { return text }
        var result = text
        for alias in courseAliases {
            guard !alias.key.isEmpty else { continue }
            let escapedKey = NSRegularExpression.escapedPattern(for: alias.key)
            let pattern = "\\b\(escapedKey)\\b"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let ns = result as NSString
            let range = NSRange(location: 0, length: ns.length)
            let before = result
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: NSRegularExpression.escapedTemplate(for: alias.value))
            if result != before {
                touchLastUsed(id: alias.id)
            }
        }
        return result
    }

    /// Devuelve una sola línea de "contexto" listo para inyectar al backend
    /// como un turno previo del chat. Formato humano:
    ///   "Recuerdo de turnos anteriores: Juan Pablo es tu coordinador;
    ///   teorías = Teorías de la Comunicación; prefieres pendientes sin hora."
    ///
    /// Limita a `limit` memorias (top-N por confidence + recencia) para no
    /// inundar el prompt. Solo memorias relevantes al `text` actual o, si
    /// no hay match específico, las top-N por recencia global.
    ///
    /// Devuelve `nil` si no hay memorias activas — caller no agrega entry.
    func memoryContextLine(for text: String, limit: Int = 8) -> String? {
        let relevant = relevantMemories(for: text, limit: limit)
        let pool = relevant.isEmpty
            ? Array(activeMemories.prefix(limit))
            : relevant
        guard !pool.isEmpty else { return nil }
        let fragments: [String] = pool.compactMap { mem in
            switch mem.category {
            case .personAlias:
                return mem.value
            case .courseAlias:
                return "\(mem.key) = \(mem.value)"
            case .preference, .schedulingRule, .appBehaviorRule:
                return mem.value
            case .projectContext, .academicContext:
                return mem.value
            }
        }
        guard !fragments.isEmpty else { return nil }
        return "Recuerdo de turnos anteriores: \(fragments.joined(separator: "; "))."
    }

    /// Devuelve TODAS las memorias activas como texto humano (sin filtro
    /// por relevancia). Usado por comando "¿qué sabes de mí?" y por la
    /// vista "Mi memoria con Nova" en Ajustes.
    func allActiveMemoriesHuman(maxEntries: Int = 50) -> [(category: NovaMemoryCategory, text: String, id: UUID)] {
        Array(activeMemories.prefix(maxEntries)).map { mem in
            let line: String
            switch mem.category {
            case .personAlias:    line = mem.value
            case .courseAlias:    line = "\(mem.key) → \(mem.value)"
            case .preference:     line = mem.value
            case .schedulingRule: line = mem.value
            case .appBehaviorRule:line = mem.value
            case .projectContext: line = mem.value
            case .academicContext:line = mem.value
            }
            return (mem.category, line, mem.id)
        }
    }
}

#if DEBUG
/// Pruebas con la cuenta real (`AccountLab`): copia lo que la app cambia al
/// conversar y lo devuelve a como estaba.
extension FocusDataStore {
    struct LabSnapshot: Codable {
        var events: [FocusEvent], tasks: [FocusTask], messages: [NovaMessage], memories: [NovaMemory]
        var initiatives: [HilanteInitiative], dayNotes: DayNoteBook
        var errands: [Errand]?
    }

    func labSnapshot() -> LabSnapshot {
        FocusLocalStore.flush()
        return LabSnapshot(events: events, tasks: tasks, messages: novaMessages,
                           memories: FocusLocalStore.load([NovaMemory].self, forKey: .novaMemories) ?? [],
                           initiatives: hilanteInitiatives, dayNotes: dayNotes, errands: errands)
    }

    /// Cada prueba parte de la conversación que la persona tiene de verdad: salen
    /// los mensajes de la prueba con su respuesta y queda todo lo demás.
    private func labStartConversation(_ snapshot: LabSnapshot, said: [String]) {
        novaPendingProposal = nil
        novaContext = NovaContext()
        // Un mensaje de la persona que quedó sin respuesta sigue listo para reintentar.
        if novaLastFailedInput.map(said.contains) ?? true {
            novaErrorMessage = nil
            novaLastFailedInput = nil
            FocusLocalStore.clear(.novaPendingRequest)
        }
        let own = Set(snapshot.messages.map(\.id))
        var testing = false
        novaMessages.removeAll { message in
            if own.contains(message.id) { testing = false } else if message.role == .user { testing = said.contains(message.content) }
            return testing
        }
        persistNovaMessages()
    }

    /// Borra lo creado y repone lo editado. Solo toca lo que la prueba escribió.
    /// `until`: cuándo se cortó, si se limpia después; lo posterior es de la persona.
    func labUndo(_ snapshot: LabSnapshot, touched: Set<UUID>, said: [String], until: Date? = nil) {
        let ownEvents = Dictionary(uniqueKeysWithValues: snapshot.events.map { ($0.id, $0) })
        let ownTasks = Dictionary(uniqueKeysWithValues: snapshot.tasks.map { ($0.id, $0) })
        let watcher = onLocalWrite
        onLocalWrite = nil
        defer { onLocalWrite = watcher }
        _ = commitLocalMutation {
            for id in touched {
                if let original = ownEvents[id] {
                    guard events.first(where: { $0.id == id }) != original else { continue }
                    events.removeAll { $0.id == id }
                    events.append(original)
                    enqueueSync(.event, id: id, operation: .upsert)
                } else if let original = ownTasks[id] {
                    guard tasks.first(where: { $0.id == id }) != original else { continue }
                    let position = snapshot.tasks.firstIndex { $0.id == id } ?? tasks.count
                    tasks.removeAll { $0.id == id }
                    tasks.insert(original, at: min(position, tasks.count))
                    enqueueSync(.task, id: id, operation: .upsert)
                } else if events.contains(where: { $0.id == id }) {
                    events.removeAll { $0.id == id }
                    enqueueSync(.event, id: id, operation: .delete)
                } else if tasks.contains(where: { $0.id == id }) {
                    tasks.removeAll { $0.id == id }
                    enqueueSync(.task, id: id, operation: .delete)
                }
            }
            events.sort { $0.startTime < $1.startTime }
        }
        labStartConversation(snapshot, said: said)
        var memories = snapshot.memories
        if let until {
            let own = Dictionary(uniqueKeysWithValues: memories.map { ($0.id, $0) })
            memories = (FocusLocalStore.load([NovaMemory].self, forKey: .novaMemories) ?? []).compactMap { $0.updatedAt > until ? $0 : own[$0.id] }
            let before = Set(snapshot.initiatives.map(\.id))
            hilanteInitiatives.removeAll { notice in
                guard !before.contains(notice.id) else { return false }
                // La de un aviso se llama por el nombre y la hora de la actividad, no por su identificador.
                if case .remind(let event, _) = notice.proposal { return touched.contains(event) }
                if case .remindAlways(let event, _) = notice.proposal { return touched.contains(event) }
                return touched.contains { notice.id.contains($0.uuidString) }
            }
            persistHilanteInitiatives()
        } else {
            hilanteInitiatives = snapshot.initiatives
            persistHilanteInitiatives()
            dayNotes = snapshot.dayNotes
            FocusLocalStore.save(dayNotes, forKey: .dayNotes)
        }
        _ = FocusLocalStore.saveSync(memories, forKey: .novaMemories)
        NovaMemoryStore.shared.reloadForCurrentAccount()
        requestSync()
        resyncAllLocalNotifications()
    }

    /// Qué quedó distinto de la copia inicial. Vacío: todo está como antes.
    func labDifferences(_ snapshot: LabSnapshot) -> [String] {
        func ids(_ left: Set<UUID>, _ right: Set<UUID>, _ name: String) -> [String] {
            left == right ? [] : ["\(name): sobran \(left.subtracting(right).count), faltan \(right.subtracting(left).count)"]
        }
        func plain(_ event: FocusEvent) -> FocusEvent { var copy = event; copy.lastSyncedAt = nil; return copy }
        var result = ids(Set(events.map(\.id)), Set(snapshot.events.map(\.id)), "eventos")
            + ids(Set(tasks.map(\.id)), Set(snapshot.tasks.map(\.id)), "tareas")
        let original = Dictionary(uniqueKeysWithValues: snapshot.events.map { ($0.id, plain($0)) })
        let changed = events.filter { original[$0.id] != nil && original[$0.id] != plain($0) }.count
        if changed > 0 { result.append("eventos cambiados: \(changed)") }
        let changedTasks = tasks.filter { task in snapshot.tasks.first { $0.id == task.id }.map { $0 != task } ?? false }.count
        if changedTasks > 0 { result.append("tareas cambiadas: \(changedTasks)") }
        if novaMessages != snapshot.messages { result.append("conversación") }
        if (FocusLocalStore.load([NovaMemory].self, forKey: .novaMemories) ?? []) != snapshot.memories { result.append("memoria") }
        return result
    }

    /// Saca del chat un mensaje de prueba junto con el aviso de límite que recibió.
    func labForget(_ text: String) -> Int {
        var messages = novaMessages, index = 0
        while index + 1 < messages.count {
            if messages[index].role == .user, messages[index].content == text,
               messages[index + 1].role == .nova, messages[index + 1].content.hasPrefix("Hay demasiadas solicitudes") {
                messages.removeSubrange(index...index + 1)
            } else { index += 1 }
        }
        let removed = novaMessages.count - messages.count
        if removed > 0 { novaMessages = messages; persistNovaMessages(); FocusLocalStore.flush() }
        return removed
    }

    struct LabState { var events: [UUID: FocusEvent]; var tasks: [UUID: FocusTask]; var memories: [UUID: NovaMemory] }
    func labState() -> LabState {
        LabState(events: Dictionary(uniqueKeysWithValues: events.map { ($0.id, $0) }),
                 tasks: Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) }),
                 memories: Dictionary(uniqueKeysWithValues: NovaMemoryStore.shared.activeMemories.map { ($0.id, $0) }))
    }

    func labChanges(since before: LabState) -> [String] {
        let day = DateFormatter(), hour = DateFormatter()
        day.locale = Locale(identifier: "es_CL"); day.dateFormat = "yyyy-MM-dd EEE"
        hour.locale = Locale(identifier: "en_US_POSIX"); hour.dateFormat = "HH:mm"
        func text(_ event: FocusEvent) -> String {
            let end = event.inferredDuration == false && event.isReminder != true ? event.endTime.map { "-" + hour.string(from: $0) } ?? "" : ""
            return [event.title, day.string(from: event.startTime), hour.string(from: event.startTime) + end,
                    event.isReminder == true ? "recordatorio" : nil, event.alarm == true ? "alarma" : nil,
                    event.reminderOffsets.flatMap { $0.isEmpty ? nil : "avisa " + $0.map(String.init).joined(separator: ",") + " antes" },
                    event.subtitle.map { "detalle: \($0)" }, event.location.map { "lugar: \($0)" }].compactMap { $0 }.joined(separator: " | ")
        }
        func text(_ task: FocusTask) -> String {
            [task.title, task.dueDate.map(day.string) ?? "sin fecha", task.done ? "hecha" : nil].compactMap { $0 }.joined(separator: " | ")
        }
        var lines: [String] = []
        // Una serie se cuenta una vez: primer día y cuántas.
        let created = Dictionary(grouping: events.filter { before.events[$0.id] == nil }) {
            "\($0.title)|\(hour.string(from: $0.startTime))|\(events.count > 0 && $0.isReminder == true)"
        }
        for group in created.values.sorted(by: { $0[0].startTime < $1[0].startTime }) {
            let ordered = group.sorted { $0.startTime < $1.startTime }
            let weekdays = Set(ordered.map { Calendar.current.component(.weekday, from: $0.startTime) }).sorted()
            lines.append("+evento " + text(ordered[0]) + (ordered.count > 1 ? " | x\(ordered.count) hasta \(day.string(from: ordered.last!.startTime)) dias \(weekdays)" : ""))
        }
        lines += tasks.filter { before.tasks[$0.id] == nil }.map { "+tarea " + text($0) }
        lines += events.compactMap { event in before.events[event.id].flatMap { $0 == event ? nil : "~evento " + text($0) + "  ->  " + text(event) } }
        lines += tasks.compactMap { task in before.tasks[task.id].flatMap { $0 == task ? nil : "~tarea " + text($0) + "  ->  " + text(task) } }
        let eventIDs = Set(events.map(\.id)), taskIDs = Set(tasks.map(\.id))
        lines += before.events.values.filter { !eventIDs.contains($0.id) }.map { "-evento " + text($0) }
        lines += before.tasks.values.filter { !taskIDs.contains($0.id) }.map { "-tarea " + text($0) }
        let memories = NovaMemoryStore.shared.activeMemories
        lines += memories.filter { before.memories[$0.id]?.value != $0.value }.map { "+memoria \($0.category.rawValue): \($0.value)" }
        lines += before.memories.values.filter { old in !memories.contains { $0.id == old.id } }.map { "-memoria \($0.value)" }
        return lines
    }

    func labProposalTargets() -> Set<UUID> {
        guard let proposal = novaPendingProposal else { return [] }
        return Set(reviewedEvents(for: proposal.actions).map(\.id) + reviewedTasks(for: proposal.actions).map(\.id))
    }

    /// La agenda de un día (0 hoy, 1 mañana), para comprobar una respuesta.
    func labAgenda(_ offset: Int) -> [String] {
        let day = Calendar.current.date(byAdding: .day, value: offset, to: Date())!
        return events.filter { Calendar.current.isDate($0.startTime, inSameDayAs: day) }
            .map { "\(DateFormatters.hourMinute.string(from: $0.startTime)) \($0.title)" }
    }

    func labTasks() -> [String] { tasks.filter { !$0.done }.map(\.title) }
}
#endif
