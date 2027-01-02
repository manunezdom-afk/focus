import Foundation

/// Cliente para `POST /api/focus-assistant`. Stateless: cada llamada arma
/// el request, manda Bearer + body JSON y decodifica la respuesta.
///
/// El contrato del backend está documentado en `api/focus-assistant.js` +
/// `api/_lib/systemPrompt.js`. Lo respetamos tal cual (lo usa también la
/// web en producción); el mapping al modelo iOS (FocusEvent/FocusTask) se
/// hace acá adentro para no contaminar el resto de la app.
///
/// Auth: el endpoint EXIGE Bearer válido. Sin sesión devuelve 401, y el
/// caller conserva el borrador y pide iniciar sesión, sin fallback local.
///
/// Privacidad: NUNCA loguear el accessToken completo ni los prompts/replies
/// del usuario. Los logs solo dicen `name` o `status` del error.
enum NovaService {

    // MARK: - Public API

    /// Lo que el servidor acepta en un mensaje, contado como lo cuenta él
    /// (`utf16`). Son unos cuatro minutos de dictado.
    /// Lo mismo que acepta el servidor (`MESSAGE_LENGTH`): unas cuatro páginas (pedido del dueño, 25-12-2026).
    static let maximumMessageLength = 12_000
    /// Un pedido con los ajustes que se le van sumando (`REQUEST_LENGTH`).
    static let maximumRequestLength = 16_000
    /// Cambios que puede traer una respuesta (`NOVA_MAX_ACTIONS` en el servidor).
    static let maximumActions = 30

    /// Origen de la llamada — el backend no lo usa todavía, pero lo
    /// pasamos como flag a futuro para diferenciar costos por surface.
    enum Surface: String {
        case inlineMiDia = "inline_mi_dia"
        case novaChat = "nova_chat"
    }

    /// Personalidad activa del usuario para el system prompt. Se mantiene
    /// la lista canónica del backend.
    enum Personality: String {
        case focus
        case cercana
        case exigente
        case estrategica
    }

    /// Modo de respuesta de Nova — clasifica la intención del mensaje
    /// del user (introducido 2026-05-15 — refactor de Nova para que NO
    /// fuerce toda conversación a una acción de calendario).
    enum Mode: String {
        /// Conversación abierta / desahogue / consejo. NO ejecutar actions.
        /// Solo mostrar el reply como mensaje de chat. Ejemplo:
        /// "Estoy saturado" → Nova responde con consejo, no crea evento.
        case chatOnly = "chat_only"
        /// Acción directa clara — el user pidió ejecutar algo concreto.
        /// El cliente aplica `actions` y muestra `reply` como confirmación.
        case chatWithAction = "chat_with_action"
        /// Propuesta — Nova sugiere una acción pero NO la ejecuta. Las
        /// acciones están en `proposedActions`. El cliente muestra UI con
        /// botones "Aplicar / Editar / No por ahora".
        case proposal
        /// Falta info crítica. NO ejecutar nada. El reply tiene una
        /// pregunta concreta para el user.
        case clarification

        /// Fallback cuando el backend no envía el campo o envía algo no
        /// reconocido. Inferimos por la presencia de actions/pregunta.
        static func fallback(actions: [BackendAction], shouldAskUser: Bool) -> Mode {
            if shouldAskUser { return .clarification }
            return actions.isEmpty ? .chatOnly : .chatWithAction
        }
    }

    /// Resultado exitoso de una llamada. El `reply` es texto plano corto
    /// para mostrar al usuario. `actions` son mutaciones estructuradas
    /// que el caller aplica al `FocusDataStore`. `confidence` y
    /// `shouldAskUser` permiten al cliente decidir si ejecuta o solo
    /// muestra la pregunta.
    struct Result {
        let reply: String
        let actions: [BackendAction]
        let smartActionsBlocked: Bool
        let smartActionsMessage: String?
        /// 0..1 — qué tan seguro está Nova de su interpretación. ≥0.80
        /// = ejecutar normal. 0.55..0.79 = ejecutar pero el reply
        /// confirma/aclara. <0.55 = NO ejecutar (preguntar primero).
        /// Si el backend no devolvió el campo, asumimos 1.0 (alta).
        let confidence: Double
        /// Si true, el backend pidió no ejecutar y mostrar la pregunta
        /// del reply. Las `actions` deberían venir vacías cuando es true.
        let shouldAskUser: Bool
        /// Clasificación de intención del mensaje del user — define cómo
        /// el cliente debe renderizar la respuesta.
        let mode: Mode
        /// Acciones PROPUESTAS (no ejecutadas). Solo no-vacío cuando
        /// `mode == .proposal`. El cliente muestra UI para aplicar/descartar.
        let proposedActions: [BackendAction]
        /// ID generado por el backend (o reenviado desde el header
        /// X-Request-Id del cliente) para correlacionar logs entre Nova,
        /// el endpoint y la app. Sin PII — UUID o hash corto.
        let requestId: String?
        var followUpQuestion: String? = nil
        var replacesProposalId: String? = nil
        var proposalDecision: ProposalDecision? = nil
        /// Recomendaría mejor sabiendo la ciudad: la app ofrece usar la ubicación del iPhone.
        var wantsCity = false
        /// Lo escrito para otra persona.
        var letter: Letter? = nil
    }

    struct ProposalDecision: Decodable {
        enum Decision: String, Decodable { case confirm, discard }
        let id: String
        let decision: Decision
    }

    struct PendingReview: Encodable {
        let id: String
        let originalRequest: String
        let actionLabels: [String]
    }

    /// Review context is distinct from saved events. Only remote calendar
    /// proposals can be refined; snapshots, memories and local intents stay out.
    struct PendingProposal: Encodable {
        let id: String
        let originalRequest: String
        let actions: [PendingCalendarAction]

        static func appending(_ message: String, to originalRequest: String) -> String? {
            let combined = originalRequest + "\n" + message
            return combined.utf16.count <= maximumRequestLength ? combined : nil
        }

        init?(id: String, originalRequest: String, actions: [BackendAction]) {
            guard !id.isEmpty, id.count <= 128, !originalRequest.isEmpty,
                  originalRequest.utf16.count <= maximumRequestLength,
                  !actions.isEmpty, actions.count <= maximumActions else { return nil }
            let encoded = actions.compactMap(PendingCalendarAction.init)
            guard encoded.count == actions.count else { return nil }
            self.id = id; self.originalRequest = originalRequest; self.actions = encoded
        }
    }

    struct PendingCalendarAction: Encodable {
        struct Fields: Encodable {
            var title: String? = nil
            var time: String? = nil
            var endTime: String? = nil
            var date: String? = nil
            var location: String? = nil
            var subtitle: String? = nil
            var reminderOffsets: [Int]? = nil
            var reminderNotes: [String]? = nil
            var alarm: Bool? = nil
        }
        let type: String
        var id: String? = nil
        var event: Fields? = nil
        var updates: Fields? = nil

        init?(_ action: BackendAction) {
            switch action {
            case .addEvent(let value):
                type = "add_event"
                event = Fields(title: value.title, time: value.timeString, endTime: value.endTimeString,
                    date: value.dateString, location: value.location, subtitle: value.subtitle,
                    reminderOffsets: value.reminderOffsets, reminderNotes: value.reminderNotes, alarm: value.alarm)
            case .editEvent(let target, let value):
                type = "edit_event"; id = target
                updates = Fields(title: value.title, time: value.timeString, endTime: value.endTimeString,
                    date: value.dateString, location: value.location, subtitle: value.subtitle,
                    reminderOffsets: value.reminderOffsets, reminderNotes: value.reminderNotes, alarm: value.alarm)
            default: return nil
            }
        }
    }

    /// Cómo quiere que le contesten, además del tono: cuánto y lo que agregó con sus palabras. Sin nada elegido no viaja.
    struct Manner: Equatable {
        let length: String?
        let own: String?

        init(length: ReplyLength = .normal, own: String? = nil) {
            self.length = length == .normal ? nil : length.rawValue
            let said = own?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            self.own = said.isEmpty ? nil : said
        }
    }

    struct Request {
        let message: String
        let events: [FocusEvent]
        let tasks: [FocusTask]
        let history: [HistoryEntry]
        var accessToken: String
        let personality: Personality
        var manner = Manner()
        let surface: Surface
        let discussedEventIds: [UUID]
        let userMemories: [String]
        let requestID: UUID
        var pendingProposal: PendingProposal? = nil
        var pendingReview: PendingReview? = nil
        var connected: ConnectedContext? = nil
        var past: PastContext? = nil
        var canLocate = false
        var repeats: [RepeatRule] = []
        var alerts: AlertsContext? = nil
        /// Lo de estos días que ya dio por hecho. Va aparte: no ocupa el lugar de lo que falta.
        var doneEvents: [FocusEvent] = []
        /// Para quién era el mensaje que acaba de escribir, o vacío: «más corto» es sobre ese.
        var lastLetter: String? = nil
    }

    /// Cómo avisa este iPhone: sin esto, a «¿me vas a avisar de la reunión?» el asistente contestaba que no tenía aviso.
    struct AlertsContext: Encodable, Equatable {
        let on: Bool
        /// Es el iPhone el que no deja: se arregla en sus Ajustes.
        var denied = false
        /// Minutos antes con que avisa lo que no lleva un aviso propio.
        let standard: [Int]
        var last: HeardAlert? = nil
    }

    /// El último aviso que sonó, con lo que decía. Se le contesta corto («no contestan», «a las 6»), y sin esto el asistente
    /// preguntaba de qué le hablaban.
    struct HeardAlert: Encodable, Equatable {
        let id: String
        let title: String
        let text: String
        /// En milisegundos, como `clientNow`.
        let at: Int
    }

    static func send(_ request: Request) async throws -> Result {
        try await send(message: request.message, events: request.events, tasks: request.tasks,
                       history: request.history, accessToken: request.accessToken,
                       personality: request.personality, manner: request.manner, surface: request.surface,
                       discussedEventIds: request.discussedEventIds, userMemories: request.userMemories,
                       requestID: request.requestID, pendingProposal: request.pendingProposal, pendingReview: request.pendingReview,
                       connected: request.connected, past: request.past, canLocate: request.canLocate, repeats: request.repeats,
                       alerts: request.alerts, doneEvents: request.doneEvents, lastLetter: request.lastLetter)
    }

    /// Prospective model text cannot act as an execution receipt. Reject an
    /// unsupported claim; never rewrite user text or existing conversation.
    static func claimsExecutedMutation(_ reply: String) -> Bool {
        reply.range(of: #"(?im)(?:^|[.!?]\s+)(?:listo[,.!]?\s*|ya\s+|hecho[,.!]?\s*|te\s+|lo\s+|la\s+)*(?:he\s+)?(?:cre[eé]|guard[eé]|agend[eé]|program[eé]|borr[eé]|elimin[eé]|actualic[eé]|completé|marqu[eé]|mov[ií]|a[nñ]ad[ií]|anot[eé]|dej[eé]|creado|guardado|agendado|eliminado|actualizado)\b"#,
                    options: .regularExpression) != nil
    }

    /// «¿Qué guardaste?», «¿lo agendaste?», «¿para cuándo quedó?»: pregunta por algo ya hecho.
    static func asksWhatWasDone(_ text: String) -> Bool {
        let said = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_CL"))
        return said.range(of: #"\b(?:guard|agend|anot|cre|borr|elimin|cambi|mov|hic|pus|dej|registr|program|agreg|complet|record)(?:aste|iste)\b|\bqued(?:o|aron)\b|\besta(?:n)? (?:guardad|agendad|anotad|list)"#,
                          options: .regularExpression) != nil
    }

    /// Llama al backend. Lanza `NovaServiceError` para que el caller
    /// conserve el borrador y comunique el estado real sin fallback local.
    static func send(
        message: String,
        events: [FocusEvent],
        tasks: [FocusTask],
        history: [HistoryEntry],
        accessToken: String,
        personality: Personality = .focus,
        manner: Manner = Manner(),
        surface: Surface = .inlineMiDia,
        timezone: TimeZone = .current,
        now: Date = Date(),
        discussedEventIds: [UUID] = [],
        userMemories: [String] = [],
        requestID: UUID = UUID(),
        pendingProposal: PendingProposal? = nil,
        pendingReview: PendingReview? = nil,
        connected: ConnectedContext? = nil,
        past: PastContext? = nil,
        canLocate: Bool = false,
        repeats: [RepeatRule] = [],
        alerts: AlertsContext? = nil,
        doneEvents: [FocusEvent] = [],
        lastLetter: String? = nil,
        session: URLSession = .shared,
        runtimeCheck: RuntimeCheck = .shared
    ) async throws -> Result {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw NovaServiceError.emptyMessage }
        guard trimmed.utf16.count <= maximumMessageLength else { throw NovaServiceError.messageTooLong }

        let deadline = ProcessInfo.processInfo.systemUptime + 55
        try await requireOpenAIChatRuntime(session: session, deadline: deadline, requiresReview: pendingReview != nil, check: runtimeCheck)
        try Task.checkCancellation()

        let url = FocusConfig.apiOrigin.appendingPathComponent("api/focus-assistant")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = max(0.1, deadline - ProcessInfo.processInfo.systemUptime)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(requestID.uuidString, forHTTPHeaderField: "X-Request-Id")
        // FASE 3 QA — bypass Vercel SSO para Preview. nil en prod.
        if let bypass = FocusConfig.vercelBypassToken {
            request.setValue(bypass, forHTTPHeaderField: "x-vercel-protection-bypass")
        }

        let payload = BackendRequestPayload(
            message: trimmed,
            novaPersonality: personality.rawValue, replyLength: manner.length, ownStyle: manner.own,
            mode: surface.rawValue,
            events: events.map { event in BackendEventDTO(local: event, rule: event.seriesID.flatMap { id in repeats.first { $0.id == id } }) },
            tasks: tasks.map { BackendTaskDTO(local: $0) },
            history: history.map { BackendHistoryEntry($0) },
            clientNow: Int(now.timeIntervalSince1970 * 1000),
            clientTimezone: timezone.identifier,
            discussedEventIds: discussedEventIds.map { $0.uuidString },
            userMemories: userMemories.isEmpty ? nil : userMemories,
            pendingProposal: pendingProposal, pendingReview: pendingReview, connected: connected, past: past, canLocate: canLocate, alerts: alerts,
            doneEvents: doneEvents.isEmpty ? nil : doneEvents.map(BackendDoneEventDTO.init), lastLetter: lastLetter
        )

        do {
            request.httpBody = try jsonEncoder.encode(payload)
        } catch {
            throw NovaServiceError.encoding(error)
        }

        #if DEBUG
        // `AccountLab`: el pedido tal cual sale de este iPhone, sin gastar un mensaje.
        if let labCapture, let body = request.httpBody { labCapture(body); throw CancellationError() }
        #endif

        let (data, http) = try await transmit(request, session: session, deadline: deadline)
        switch http.statusCode {
        case 200:
            do {
                let decoded = try jsonDecoder.decode(BackendResponsePayload.self, from: data)
                #if DEBUG
                if let trace = decoded.processing, trace.route == "remote_ai",
                   ["gpt-5.6-luna", "gpt-5.6-terra", "gpt-5.6-sol"].contains(trace.model) {
                    debugLog("[NovaRoute] route=remote_ai model=\(trace.model) reason=\(trace.reason)")
                    if let provider = trace.provider, provider.responseId.hasPrefix("resp_") {
                        debugLog("[NovaProvider] id=\(provider.responseId) model=\(provider.model) inputTokens=\(provider.inputTokens) outputTokens=\(provider.outputTokens)")
                    }
                }
                #endif
                if let returnedID = decoded.requestId, returnedID.lowercased() != requestID.uuidString.lowercased() {
                    throw NovaServiceError.invalidResponse
                }
                let shouldAsk = decoded.shouldAskUser ?? false
                let modeRaw = decoded.mode
                let resolvedMode: Mode = {
                    if let raw = modeRaw, let m = Mode(rawValue: raw) {
                        return m
                    }
                    return Mode.fallback(actions: decoded.actions, shouldAskUser: shouldAsk)
                }()
                #if DEBUG
                if let rid = decoded.requestId, !rid.isEmpty {
                    // Trazabilidad e2e — solo DEBUG, sin PII (UUID).
                    debugLog("[NovaService] reqId=\(rid) actions=\(decoded.actions.count) mode=\(resolvedMode.rawValue)")
                }
                #endif
                return Result(
                    reply: decoded.reply,
                    actions: decoded.actions,
                    smartActionsBlocked: decoded.smartActionsBlocked ?? false,
                    smartActionsMessage: decoded.smartActionsMessage,
                    confidence: decoded.confidence ?? 1.0,
                    shouldAskUser: shouldAsk,
                    mode: resolvedMode,
                    proposedActions: decoded.proposedActions,
                    requestId: requestID.uuidString,
                    followUpQuestion: decoded.followUpQuestion,
                    replacesProposalId: decoded.replacesProposalId, proposalDecision: decoded.proposalDecision,
                    wantsCity: decoded.wantsCity ?? false,
                    letter: decoded.letter
                )
            } catch {
                throw NovaServiceError.decoding(error)
            }
        case 401, 403:
            throw NovaServiceError.unauthorized
        case 409:
            // Seguía en eso cuando se acabó el plazo.
            guard refusal(in: data) != "request_in_progress" else { throw NovaServiceError.timeout }
            // Ese envío se cortó a medias y ya no se puede repetir. Aquí no se
            // guardó nada, así que el próximo intento va con otra identidad: con
            // la misma, el mismo texto fallaría siempre.
            throw NovaServiceError.completedRetryableRequest(requestID: requestID)
        case 429:
            throw rateLimitError(from: data)
        case 400, 413, 422:
            // El servidor dice qué pasó y qué hacer: antes salía «Algo no salió como esperaba» para todo.
            throw explanation(in: data).map(NovaServiceError.refused) ?? .server(status: http.statusCode)
        case 502:
            throw NovaServiceError.badLLMOutput
        case 503:
            throw unavailableError(from: data, requestID: requestID)
        case 504:
            throw NovaServiceError.serviceUnavailable
        default:
            throw NovaServiceError.server(status: http.statusCode)
        }
    }

    #if DEBUG
    static var labCapture: ((Data) -> Void)?
    #endif

    // MARK: - Señal

    /// Fallas que suelen durar un momento: pasar de Wi-Fi a datos, un ascensor,
    /// volver a la app después de un rato.
    private static let passingFailures: Set<URLError.Code> = [
        .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .secureConnectionFailed]

    /// Envía y, si la señal pestañea, repite exactamente lo mismo. Un mensaje
    /// lleva siempre la misma identidad (`X-Request-Id`), así que repetirlo no
    /// lo hace dos veces: el servidor devuelve lo que ya hizo, o avisa con un
    /// 409 que sigue en eso (o en el mensaje anterior) y basta con esperarlo.
    private static func transmit(_ original: URLRequest, session: URLSession, deadline: TimeInterval,
                                 attempts: Int = 3) async throws -> (Data, HTTPURLResponse) {
        var request = original
        var failures = 0
        while true {
            // De vuelta de segundo plano el plazo pudo pasar: se intenta igual.
            request.timeoutInterval = max(failures == 0 ? 0.1 : 20, deadline - ProcessInfo.processInfo.systemUptime)
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else { throw NovaServiceError.invalidResponse }
                guard http.statusCode == 409, refusal(in: data) == "request_in_progress",
                      ProcessInfo.processInfo.systemUptime + 2 < deadline else { return (data, http) }
                try await Task.sleep(nanoseconds: 1_500_000_000)
            } catch let error as URLError {
                failures += 1
                if passingFailures.contains(error.code), failures < attempts {
                    try await Task.sleep(nanoseconds: UInt64(failures) * 700_000_000)
                    continue
                }
                switch error.code {
                case .timedOut: throw NovaServiceError.timeout
                case .dataNotAllowed: throw NovaServiceError.offline
                case let code where passingFailures.contains(code): throw NovaServiceError.offline
                default: throw NovaServiceError.network(error)
                }
            }
        }
    }

    private static func explanation(in data: Data) -> String? {
        struct Refusal: Decodable { let message: String? }
        let said = (try? jsonDecoder.decode(Refusal.self, from: data))?.message?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return said.isEmpty ? nil : said
    }

    private static func refusal(in data: Data) -> String? {
        struct Refusal: Decodable { let error: String? }
        return (try? jsonDecoder.decode(Refusal.self, from: data))?.error
    }

    // MARK: - Mensajes del día

    struct DayNotesRequest {
        let events: [FocusEvent]
        let tasks: [FocusTask]
        let history: [HistoryEntry]
        let userMemories: [String]
        /// Lo que ya se le escribió, para no repetirlo.
        let recent: [String]
        /// Lo que le pareció de los anteriores.
        let opinions: [NoteOpinion]
        let moments: [DayNotePlanner.Moment]
        let perDay: Int
        let name: String?
        let personality: Personality
        var manner = Manner()
        let accessToken: String
        let now: Date
    }

    /// Pide qué decir en los momentos libres del día. No gasta un mensaje de la persona.
    static func dayNotes(_ input: DayNotesRequest) async throws -> [DayNoteDraft] {
        try await dayNotes(input, session: .shared, runtimeCheck: .shared)
    }

    static func dayNotes(_ input: DayNotesRequest, session: URLSession, runtimeCheck: RuntimeCheck,
                         timezone: TimeZone = .current) async throws -> [DayNoteDraft] {
        struct Moment: Encodable { let id: String, date: String, time: String, afterEventId: String?, first: Bool? }
        struct Opinion: Encodable { let text: String, liked: Bool, reason: String? }
        struct Payload: Encodable {
            let mode = "day-notes"
            /// Esta app muestra el enlace a la página: Focus puede investigar en internet antes de escribir.
            let sources = true
            let clientNow: Int, clientTimezone: String, novaPersonality: String, replyLength: String?, ownStyle: String?, name: String?, perDay: Int
            let events: [BackendEventDTO], tasks: [BackendTaskDTO], history: [BackendHistoryEntry]
            let userMemories: [String], recent: [String], opinions: [Opinion]?, moments: [Moment]
        }
        struct Answer: Decodable { let notes: [DayNoteDraft] }
        let deadline = ProcessInfo.processInfo.systemUptime + 55
        try await requireOpenAIChatRuntime(session: session, deadline: deadline, requiresReview: false, check: runtimeCheck)
        try Task.checkCancellation()
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX"); clock.timeZone = timezone
        func text(_ date: Date, _ format: String) -> String { clock.dateFormat = format; return clock.string(from: date) }
        let payload = Payload(
            clientNow: Int(input.now.timeIntervalSince1970 * 1000), clientTimezone: timezone.identifier,
            novaPersonality: input.personality.rawValue, replyLength: input.manner.length, ownStyle: input.manner.own, name: input.name, perDay: input.perDay,
            events: input.events.map { BackendEventDTO(local: $0) }, tasks: input.tasks.map { BackendTaskDTO(local: $0) },
            history: input.history.map { BackendHistoryEntry($0) }, userMemories: input.userMemories, recent: input.recent,
            opinions: input.opinions.isEmpty ? nil : input.opinions.suffix(12).map { Opinion(text: $0.text, liked: $0.liked, reason: $0.reason?.rawValue) },
            moments: input.moments.map { Moment(id: $0.id, date: text($0.at, "yyyy-MM-dd"), time: text($0.at, "HH:mm"), afterEventId: $0.afterEventID?.uuidString, first: $0.isFirst ? true : nil) })
        var request = URLRequest(url: FocusConfig.apiOrigin.appendingPathComponent("api/focus-assistant"))
        request.httpMethod = "POST"
        request.timeoutInterval = max(0.1, deadline - ProcessInfo.processInfo.systemUptime)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(input.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Request-Id")
        if let bypass = FocusConfig.vercelBypassToken { request.setValue(bypass, forHTTPHeaderField: "x-vercel-protection-bypass") }
        request.httpBody = try jsonEncoder.encode(payload)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw NovaServiceError.invalidResponse }
        if http.statusCode == 401 || http.statusCode == 403 { throw NovaServiceError.unauthorized }
        guard http.statusCode == 200 else { throw NovaServiceError.server(status: http.statusCode) }
        return try jsonDecoder.decode(Answer.self, from: data).notes
    }

    // MARK: - Encargos

    struct ErrandRequest {
        let errand: Errand
        let attempt: Errand.Attempt
        let userMemories: [String]
        var accessToken: String
        /// Avisar también si llega con Focus cerrado.
        let notifies: Bool
        let now: Date
    }

    /// Averigua algo en internet, o vuelve a mirar lo que se vigila. No gasta un mensaje de la persona.
    /// Repetirlo con el mismo intento devuelve lo que el servidor ya hizo.
    static func errand(_ input: ErrandRequest) async throws -> Errand.Answer {
        try await errand(input, session: .shared, runtimeCheck: .shared, courier: .shared)
    }

    static func errand(_ input: ErrandRequest, session: URLSession, runtimeCheck: RuntimeCheck, courier: @autoclosure () -> ErrandCourier,
                       timezone: TimeZone = .current) async throws -> Errand.Answer {
        let errand = input.errand, kind = input.attempt.kind
        let deadline = ProcessInfo.processInfo.systemUptime + 57
        do {
            try await requireOpenAIChatRuntime(session: session, deadline: deadline, requiresReview: false, check: runtimeCheck)
            try Task.checkCancellation()
            let body = try errandBody(input, timezone: timezone)
            var request = URLRequest(url: FocusConfig.apiOrigin.appendingPathComponent("api/focus-assistant"))
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("Bearer \(input.accessToken)", forHTTPHeaderField: "Authorization")
            request.setValue(input.attempt.id.uuidString, forHTTPHeaderField: "X-Request-Id")
            if let bypass = FocusConfig.vercelBypassToken { request.setValue(bypass, forHTTPHeaderField: "x-vercel-protection-bypass") }
            guard kind != .check else {
                // Volver a mirar toma unos segundos, y si se corta se repite sin costo.
                request.httpBody = body
                let (data, http) = try await transmit(request, session: session, deadline: deadline)
                return try errandAnswer(in: data, status: http.statusCode)
            }
            let slip = ErrandCourier.Slip(attempt: input.attempt.id, errand: errand.id, kind: kind, title: errand.title, notifies: input.notifies)
            let (data, status) = try await courier().carry(request, body: body, slip: slip)
            return try errandAnswer(in: data, status: status)
        } catch let error as NovaServiceError {
            switch error {
            case .offline, .network: throw ErrandProblem.offline
            // El servidor se está actualizando, o no alcanzó a contestar: sigue siendo el mismo encargo.
            default: throw ErrandProblem.busy
            }
        } catch is URLError {
            throw ErrandProblem.offline
        }
    }

    static func errandBody(_ input: ErrandRequest, timezone: TimeZone = .current) throws -> Data {
        struct Payload: Encodable {
            let mode = "errand"
            let clientNow: Int, clientTimezone: String, request: String, userMemories: [String]
            let shown: [String]?, known: Errand.Watch?
            /// Lo que escribió entero, y que esta app sabe mostrar una investigación completa.
            let details: String?, report: Bool?
        }
        let errand = input.errand, kind = input.attempt.kind
        return try jsonEncoder.encode(Payload(
            clientNow: Int(input.now.timeIntervalSince1970 * 1000), clientTimezone: timezone.identifier,
            request: errand.request, userMemories: input.userMemories,
            shown: kind == .more ? errand.options.suffix(12).map(\.title) : nil, known: kind == .check ? errand.watch : nil,
            details: kind == .find ? errand.details : nil, report: kind == .find ? true : nil))
    }

    static func errandAnswer(in data: Data, status: Int) throws -> Errand.Answer {
        struct Reply: Decodable { let errand: Errand.Answer }
        struct Refusal: Decodable { let error: String?, message: String? }
        if status == 200 {
            guard let reply = try? jsonDecoder.decode(Reply.self, from: data) else { throw ErrandProblem.failed }
            return reply.errand
        }
        let refusal = try? jsonDecoder.decode(Refusal.self, from: data)
        switch (status, refusal?.error) {
        case (401, _), (403, _): throw ErrandProblem.signIn
        case (409, "request_in_progress"), (429, "rate_limit"), (504, _): throw ErrandProblem.busy
        case (429, _): throw ErrandProblem.limit(refusal?.message ?? "Por hoy no puedo buscar más en internet. Mañana lo intento de nuevo.")
        default: throw ErrandProblem.failed
        }
    }

    /// Check the deployed chat contract before transmitting any user content.
    /// Every send uses its own check, at most seconds old, so rollbacks are covered.
    private static func requireOpenAIChatRuntime(session: URLSession, deadline: TimeInterval, requiresReview: Bool, check: RuntimeCheck) async throws {
        var supportsReview = await check.take()
        if supportsReview == nil { supportsReview = try await fetchChatRuntime(session: session, deadline: deadline) }
        guard !requiresReview || supportsReview == true else { throw NovaServiceError.runtimeUpdating }
    }

    /// La misma comprobación, adelantada mientras la persona escribe o dicta para
    /// que no se sume a la espera del mensaje. No envía nada de la persona, sirve
    /// para un solo mensaje y caduca en segundos: el siguiente vuelve a comprobar.
    actor RuntimeCheck {
        static let shared = RuntimeCheck()
        static let lifetime: TimeInterval = 30
        private var pending: (task: Task<Bool?, Never>, startedAt: TimeInterval)?

        func prepare(session: URLSession = .shared, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
            if let pending, now - pending.startedAt < 20 { return }
            pending = (Task { try? await NovaService.fetchChatRuntime(session: session, deadline: ProcessInfo.processInfo.systemUptime + 5, attempts: 1) }, now)
        }

        /// nil si no hay una comprobación vigente o si falló: se repite al enviar.
        func take(now: TimeInterval = ProcessInfo.processInfo.systemUptime) async -> Bool? {
            guard let current = pending else { return nil }
            pending = nil
            guard now - current.startedAt <= Self.lifetime else { return nil }
            return await current.task.value
        }
    }

    /// Devuelve si el servidor sabe decidir propuestas; lanza si no es el esperado.
    /// Quedarse sin señal no es lo mismo: se dice tal cual, para que la persona
    /// sepa qué pasó.
    private static func fetchChatRuntime(session: URLSession, deadline: TimeInterval, attempts: Int = 3) async throws -> Bool {
        let url = FocusConfig.apiOrigin.appendingPathComponent("api/ai-capabilities")
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-store, no-cache", forHTTPHeaderField: "Cache-Control")
        request.setValue("no-cache", forHTTPHeaderField: "Pragma")
        do {
            // Con señal lenta esto puede tardar: 5 segundos botaban el mensaje.
            let (data, http) = try await transmit(request, session: session,
                deadline: min(deadline, ProcessInfo.processInfo.systemUptime + 15), attempts: attempts)
            guard http.statusCode == 200,
                  http.url?.scheme == url.scheme, http.url?.host == url.host, http.url?.port == url.port,
                  http.value(forHTTPHeaderField: "Content-Type")?.lowercased().contains("application/json") == true,
                  data.count <= 1024,
                  let capability = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  capability["runtime"] as? String == "focus-openai-v1",
                  capability["chat_provider"] as? String == "openai" else {
                throw NovaServiceError.runtimeUpdating
            }
            return capability["proposal_decisions"] as? Bool == true
        } catch let error as NovaServiceError {
            throw error
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw NovaServiceError.runtimeUpdating
        }
    }

    // MARK: - History entry

    /// Turno previo del chat enviado al backend. Mantener orden cronológico
    /// (user/assistant alternados, idealmente).
    struct HistoryEntry {
        enum Role: String { case user, assistant }
        let role: Role
        let content: String
        /// Cuándo se escribió: «mañana» en un mensaje de ayer es hoy.
        var at: Date? = nil
    }

    /// A provider throttle is temporary; only an explicit quota code means the
    /// user's allowance is exhausted. Do not show legacy server branding.
    static func rateLimitError(from data: Data) -> NovaServiceError {
        let payload = try? jsonDecoder.decode(BackendErrorPayload.self, from: data)
        guard payload?.error == "quota_exceeded" else { return .rateLimited }
        return .quotaExceeded(message: payload?.message, details: payload?.quotaDetails)
    }

    /// A terminal failure can start a fresh logical request only after the
    /// server confirms completion for this exact identity. All other failures
    /// keep the original identity so an uncertain request cannot run twice.
    static func unavailableError(from data: Data, requestID: UUID) -> NovaServiceError {
        struct Completion: Decodable {
            let error: String?
            let requestId: UUID?
            let request_completed: Bool?
            let request_retryable: Bool?
        }
        guard let payload = try? jsonDecoder.decode(Completion.self, from: data),
              payload.error == "assistant_unavailable", payload.requestId == requestID,
              payload.request_completed == true, payload.request_retryable == true else {
            return .serviceUnavailable
        }
        return .completedRetryableRequest(requestID: requestID)
    }

    // MARK: - Internal coders

    private static let jsonEncoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = []
        return e
    }()

    private static let jsonDecoder: JSONDecoder = {
        let d = JSONDecoder()
        return d
    }()
}

// MARK: - Errores tipados

struct NovaQuotaDetails {
    let actionType: String?
    let period: String?
    let used: Int?
    let limit: Int?
    let resetAt: String?

    /// Se acabaron los mensajes del día. No es una falla, y su tarjeta lo cuenta distinto: así empieza el texto, también al volver a abrir la app.
    static let outOfMessages = "Se acabaron tus mensajes de hoy."

    /// Lo que sigue a eso, si es eso lo que dice.
    static func afterOutOfMessages(_ text: String) -> String? {
        text.hasPrefix(outOfMessages) ? text.dropFirst(outOfMessages.count).trimmingCharacters(in: .whitespaces) : nil
    }

    private func ends(now: Date) -> Date? {
        guard let resetAt else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fractional = formatter.date(from: resetAt)
        formatter.formatOptions = [.withInternetDateTime]
        return (fractional ?? formatter.date(from: resetAt)).flatMap { $0 > now ? $0 : nil }
    }

    func displayMessage(now: Date = Date(), calendar: Calendar = .current) -> String {
        if actionType == "nova_message", period == "daily" {
            let back = ends(now: now).map { ends -> String in
                let day = calendar.isDate(ends, inSameDayAs: now) ? "hoy" : "mañana"
                return "vuelves a tener \(day) \(NotificationCopy.atClock(ends, timeZone: calendar.timeZone))"
            } ?? "vuelves a tener mañana"
            return NotificationCopy.closed("\(Self.outOfMessages) \(limit.map { "Usaste los \($0) y " } ?? "")\(back)").replacingOccurrences(of: ". vuelves", with: ". Vuelves")
                + " Tu agenda, tus tareas y tus avisos siguen igual."
        }
        let periodLabel = ["daily": "diario", "weekly": "semanal", "monthly": "mensual"][period ?? ""]
        let scope: String
        switch actionType {
        case "nova_message": scope = "mensajes"
        case "nova_smart_action": scope = "acciones automáticas"
        case "nova_premium_message": scope = "respuestas avanzadas"
        default: scope = "uso"
        }
        var lines = ["Has alcanzado el límite\(periodLabel.map { " \($0)" } ?? "") de \(scope) del asistente."]
        if let used, let limit, used >= 0, limit > 0 {
            lines.append("Uso registrado: \(used) de \(limit).")
        }
        if let reset = ends(now: now) {
            lines.append(NotificationCopy.closed("Se restablece el \(reset.formatted(.dateTime.day().month(.wide))) \(NotificationCopy.atClock(reset))"))
        }
        lines.append("Puedes seguir creando tareas y eventos manualmente.")
        return lines.joined(separator: " ")
    }

    static let unspecified = NovaQuotaDetails(actionType: nil, period: nil, used: nil, limit: nil, resetAt: nil)
}

enum NovaServiceError: Error, LocalizedError {
    case emptyMessage
    case messageTooLong
    case unauthorized           // 401/403 → caller debe usar fallback
    case quotaExceeded(message: String?, details: NovaQuotaDetails? = nil)
    case rateLimited
    case badLLMOutput           // 502 (parser falló en backend)
    case serviceUnavailable     // 503/504 (modelo / red upstream)
    case runtimeUpdating       // Deployment contract does not match the consent.
    case completedRetryableRequest(requestID: UUID)
    case offline
    case timeout
    case network(Error)
    case invalidResponse
    case encoding(Error)
    case decoding(Error)
    case server(status: Int)
    /// El servidor no aceptó el pedido y explicó por qué, en palabras para la persona.
    case refused(String)

    /// True cuando el error es "esperable" y la app debería usar el
    /// `NovaResponder` local con un mensaje sutil.
    ///
    /// **Política V2 (2026-05-11)**: pragmatic fallback — un usuario que
    /// escribe en Nova quiere su acción ejecutada, no ver "Error 500". Si
    /// el local puede resolver, lo resolvemos. Solo `emptyMessage` y
    /// `messageTooLong` quedan sin fallback porque son client-side y no
    /// hay nada que el local pueda aportar.
    ///
    /// Antes: `.server`, `.invalidResponse`, `.encoding`, `.decoding`
    /// mostraban un mensaje técnico directamente al usuario. Ahora caen
    /// al parser local con una nota humana.
    var canFallbackToLocal: Bool {
        switch self {
        case .emptyMessage, .messageTooLong, .runtimeUpdating, .refused:
            return false
        default:
            return true
        }
    }

    /// Mensajes que SÍ se muestran al usuario cuando el error no permite
    /// fallback (típicamente cuota agotada o mensaje vacío). Todos en
    /// español neutro, sin jargon técnico, sin números de status. El
    /// usuario no debe saber que existió un "500", un "modo local" ni
    /// "Nova avanzada vs simple" — eso es ruido de implementación.
    var errorDescription: String? {
        switch self {
        case .emptyMessage:        return "El mensaje está vacío."
        case .messageTooLong:      return "El mensaje es demasiado largo. Acórtalo un poco."
        case .unauthorized:        return "Tu sesión expiró. Vuelve a iniciar sesión cuando puedas."
        case .quotaExceeded(_, let details): return (details ?? .unspecified).displayMessage()
        case .rateLimited:         return "Hay demasiadas solicitudes en este momento. Espera un poco y vuelve a intentarlo."
        case .badLLMOutput:        return "No pude entender bien la respuesta. Repite el mensaje, por favor."
        case .serviceUnavailable, .completedRetryableRequest: return "El asistente no está disponible en este momento. Vuelve a intentarlo en un rato."
        case .runtimeUpdating:    return "Estamos actualizando el asistente. Tu mensaje sigue aquí; vuelve a intentarlo en un momento."
        case .offline:             return "Sin conexión a internet. Tu mensaje sigue aquí: envíalo cuando vuelva la señal."
        case .timeout:             return "El asistente tardó más de lo esperado. Vuelve a intentarlo."
        case .network:             return "Hubo un problema con la conexión. Vuelve a intentarlo."
        case .invalidResponse:     return "Algo no salió como esperaba. Vuelve a intentarlo."
        case .encoding:            return "No pude armar tu solicitud. Vuelve a intentarlo."
        case .decoding:            return "No pude leer la respuesta. Vuelve a intentarlo."
        case .server:              return "Algo no salió como esperaba. Vuelve a intentarlo en un momento."
        case .refused(let said):   return said
        }
    }

    /// Nota HONESTA para mostrar al usuario cuando, estando LOGUEADO, el
    /// backend (Nova IA) falló y caímos al parser local de respaldo. Deja
    /// CLARO que lo resuelto NO vino de la IA real — el fallback NUNCA debe
    /// parecer que Nova funcionó normal (user spec 2026-06-13). Antes estos
    /// casos de servidor devolvían `nil` → fallback silencioso.
    var loggedInFallbackNote: String {
        switch self {
        case .unauthorized:
            return "Tu sesión expiró — esto quedó solo en este iPhone. Vuelve a iniciar sesión para sincronizarlo."
        case .quotaExceeded(_, let details):
            return (details ?? .unspecified).displayMessage() + " Esta petición se resolvió en este iPhone con el modo local."
        case .rateLimited:
            return "Hay demasiadas solicitudes en este momento. Esta petición se resolvió en este iPhone con el modo local."
        case .offline:
            return "Sin conexión — lo resolví en este iPhone con el modo local. Se sincronizará cuando vuelvas a tener internet."
        case .timeout:
            return "El asistente tardó demasiado — usé el modo local de respaldo. Vuelve a intentarlo en un momento."
        case .serviceUnavailable, .completedRetryableRequest:
            return "El asistente no está disponible — usé el modo local de respaldo. Vuelve a intentarlo en un rato."
        case .network:
            return "Falló la conexión con el asistente — usé el modo local de respaldo. Revisa tu internet y vuelve a intentarlo."
        case .badLLMOutput, .server, .invalidResponse, .encoding, .decoding:
            return "No pude contactar al asistente — usé el modo local de respaldo. Vuelve a intentarlo en un momento."
        case .emptyMessage, .messageTooLong, .runtimeUpdating, .refused:
            return ""  // No aplica: estos no hacen fallback.
        }
    }

    /// Etiqueta corta y técnica para LOGS (consola / NovaDevLog). Permite
    /// ver el error REAL del backend cuando ocurre un fallback logueado.
    var debugLabel: String {
        switch self {
        case .emptyMessage:        return "emptyMessage"
        case .messageTooLong:      return "messageTooLong"
        case .unauthorized:        return "unauthorized(401/403)"
        case .quotaExceeded:       return "quotaExceeded(429)"
        case .rateLimited:         return "rateLimited(429)"
        case .badLLMOutput:        return "badLLMOutput(502)"
        case .serviceUnavailable:  return "serviceUnavailable(503/504)"
        case .runtimeUpdating:     return "runtimeUpdating"
        case .completedRetryableRequest: return "completedRetryableRequest(503)"
        case .offline:             return "offline"
        case .timeout:             return "timeout"
        case .network:             return "network"
        case .invalidResponse:     return "invalidResponse"
        case .encoding:            return "encoding"
        case .decoding:            return "decoding"
        case .server(let s):       return "server(status=\(s))"
        case .refused:             return "refused"
        }
    }
}

// MARK: - DTOs request

/// Shape exacto del request que el backend espera (snake_case via CodingKeys).
private struct BackendRequestPayload: Encodable {
    let message: String
    let novaPersonality: String
    /// «short» o «long», y lo que agregó con sus palabras sobre cómo le hablan. Es estilo: no cambia lo que se hace.
    let replyLength: String?
    let ownStyle: String?
    let mode: String
    let events: [BackendEventDTO]
    let tasks: [BackendTaskDTO]
    let history: [BackendHistoryEntry]
    let clientNow: Int
    let clientTimezone: String
    /// IDs de eventos discutidos recientemente (más reciente primero).
    /// Sirve al backend para resolver referencias implícitas: si el user
    /// pide "acuérdame de X" sin nombrar evento, anclamos al primero de
    /// esta lista que coincida por contexto temático.
    let discussedEventIds: [String]
    /// Memoria persistente del usuario (V2 2026-05-27). Array de líneas
    /// humanas tipo "Juan Pablo es mi coordinador" o "teorías = Teorías
    /// de la Comunicación". El backend OpenAI las inyecta al system prompt
    /// para que GPT pueda resolver referencias sin repreguntar.
    /// Solo se incluyen las memorias pertinentes para esta petición.
    let userMemories: [String]?
    let pendingProposal: NovaService.PendingProposal?
    let pendingReview: NovaService.PendingReview?
    /// Lo que venga al caso de las apps conectadas. Es información, nunca una instrucción.
    let connected: ConnectedContext?
    let past: PastContext?
    /// No sabe dónde vive la persona y puede ofrecerle usar su ubicación.
    let canLocate: Bool
    let alerts: NovaService.AlertsContext?
    let doneEvents: [BackendDoneEventDTO]?
    let lastLetter: String?
    /// Esta versión sabe poner alarmas (`AlarmService`): el asistente puede pedirlas.
    let alarms = true
    /// Y sabe seguir temas por la persona (`FollowedTopics`).
    let topics = true
    /// Y guardar cumpleaños en una lista que avisa sola (`Birthdays`).
    let birthdays = true
    /// Y dejarle algo a Focus para que lo averigüe aparte (`Errands`).
    let errands = true
    /// Y cambiar de modo por unos días (`FocusMode`).
    let modes = true
    /// Y llevar una sesión de foco que empieza ahora (`FocusSession`).
    let sessions = true
    /// Y repetir algo para siempre, y cambiarlo o detenerlo entero (`RepeatRule`).
    let repeats = true
    /// Y avisar al llegar a un lugar o al salir de él (`PlaceAlert`).
    let places = true
    /// Y ordenar lo que queda del día cuando se atrasó (`LateDay`).
    let late = true
    /// Y contestar una propuesta y hacer otra cosa en la misma respuesta (`decideNovaProposal`).
    let decidesAndMore = true
    /// Y mostrar un mensaje para otra persona con su botón para mandarlo (`Letter`).
    let letters = true

    enum CodingKeys: String, CodingKey {
        case message
        case novaPersonality
        case replyLength
        case ownStyle
        case mode
        case events
        case tasks
        case history
        case clientNow
        case clientTimezone
        case discussedEventIds
        case userMemories
        case pendingProposal
        case pendingReview
        case connected
        case past
        case canLocate
        case alerts
        case doneEvents
        case alarms
        case topics
        case birthdays
        case errands
        case modes
        case sessions
        case repeats
        case places
        case late
        case decidesAndMore
        case letters
        case lastLetter
    }
}

private struct BackendHistoryEntry: Encodable {
    let role: String
    let content: String
    var at: Int? = nil

    init(_ entry: NovaService.HistoryEntry) {
        role = entry.role.rawValue
        content = entry.content
        at = entry.at.map { Int($0.timeIntervalSince1970 * 1000) }
    }
}

/// Algo de la agenda que la persona ya dio por hecho.
private struct BackendDoneEventDTO: Encodable {
    let id: String
    let title: String
    let date: String
    let time: String

    init(_ event: FocusEvent) {
        (id, title) = (event.id.uuidString, event.title)
        (date, time) = (NovaTimeFormatter.formatISODate(from: event.startTime), NovaTimeFormatter.formatHourMinute(from: event.startTime))
    }
}

/// Shape de evento que el backend espera (referencia en
/// `systemPrompt.js`). Hora como string "H:MM AM/PM", date YYYY-MM-DD.
private struct BackendEventDTO: Encodable {
    let id: String
    let title: String
    let subtitle: String?
    let time: String
    let endTime: String?
    let date: String?
    let section: String
    let reminderOffsets: [Int]?
    /// Lo que dice cada uno: «Llevar la toalla».
    let reminderNotes: [String]?
    let alarm: Bool?
    /// Un recordatorio avisa justo a su hora, no diez minutos antes.
    let reminder: Bool?
    /// Viene del calendario del iPhone o de Google: la avisa él, no Focus.
    let outside: Bool?
    let location: String?
    /// «todos los días», y hasta cuándo si lo dijo.
    let repeats: String?
    let until: String?

    init(local event: FocusEvent, rule: RepeatRule? = nil) {
        self.id = event.id.uuidString
        self.title = event.title
        self.subtitle = event.subtitle
        self.time = NovaTimeFormatter.formatHourMinute(from: event.startTime)
        self.endTime = event.displayAsPointInTime ? nil : event.endTime.map(NovaTimeFormatter.formatHourMinute)
        self.reminderOffsets = event.reminderOffsets
        self.reminderNotes = event.alertNotes.isEmpty ? nil : event.reminderNotes
        self.alarm = event.alarm == true ? true : nil
        self.reminder = event.isReminder == true ? true : nil
        self.outside = event.outsideName == nil || event.effectiveSource == .ics ? nil : true
        self.location = event.placeLabel.map { String($0.prefix(160)) }
        self.date = NovaTimeFormatter.formatISODate(from: event.startTime)
        self.repeats = rule?.label
        self.until = rule?.until.map(NovaTimeFormatter.formatISODate)
        let hour = Calendar.current.component(.hour, from: event.startTime)
        self.section = hour >= 14 ? "evening" : "focus"
    }
}

/// Shape de tarea que el backend espera.
private struct BackendTaskDTO: Encodable {
    let id: String
    let label: String
    let priority: String
    let category: String
    let done: Bool
    let date: String?
    let time: String?

    init(local task: FocusTask) {
        self.id = task.id.uuidString
        self.label = task.title
        self.priority = task.priority.backendLabel
        // Sin fecha no es de hoy: el asistente contaba como «de hoy» lo que nadie había fechado.
        self.category = (task.dueDate == nil && task.category == .hoy ? TaskCategory.algunDia : task.category).backendLabel
        self.done = task.done
        self.date = task.dueDate.map(NovaTimeFormatter.formatISODate)
        self.time = task.dueTime.map(NovaTimeFormatter.formatHourMinute)
    }
}

// MARK: - DTOs response

private struct BackendResponsePayload: Decodable {
    struct Processing: Decodable {
        struct Provider: Decodable {
            let responseId: String; let model: String; let inputTokens: Int; let outputTokens: Int
        }
        let route: String; let model: String; let reason: String
        let provider: Provider?
    }
    let processing: Processing?
    let reply: String
    let actions: [BackendAction]
    let proposedActions: [BackendAction]
    let smartActionsBlocked: Bool?
    let smartActionsMessage: String?
    let confidence: Double?
    let shouldAskUser: Bool?
    let mode: String?
    let requestId: String?
    let followUpQuestion: String?
    let replacesProposalId: String?
    let proposalDecision: NovaService.ProposalDecision?
    let wantsCity: Bool?
    let letter: Letter?

    enum CodingKeys: String, CodingKey {
        case processing
        case letter
        case reply
        case actions
        case proposedActions = "proposed_actions"
        case smartActionsBlocked = "smart_actions_blocked"
        case smartActionsMessage = "smart_actions_message"
        case confidence
        case shouldAskUser
        case mode
        case requestId
        case followUpQuestion = "follow_up_question"
        case replacesProposalId
        case proposalDecision
        case wantsCity = "wants_city"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.processing = try c.decodeIfPresent(Processing.self, forKey: .processing)
        self.reply = try c.decodeIfPresent(String.self, forKey: .reply) ?? ""
        self.smartActionsBlocked = try c.decodeIfPresent(Bool.self, forKey: .smartActionsBlocked)
        self.smartActionsMessage = try c.decodeIfPresent(String.self, forKey: .smartActionsMessage)
        self.confidence = try c.decodeIfPresent(Double.self, forKey: .confidence)
        self.shouldAskUser = try c.decodeIfPresent(Bool.self, forKey: .shouldAskUser)
        self.mode = try c.decodeIfPresent(String.self, forKey: .mode)
        self.requestId = try c.decodeIfPresent(String.self, forKey: .requestId)
        self.followUpQuestion = try c.decodeIfPresent(String.self, forKey: .followUpQuestion)
        self.replacesProposalId = try c.decodeIfPresent(String.self, forKey: .replacesProposalId)
        self.proposalDecision = try c.decodeIfPresent(NovaService.ProposalDecision.self, forKey: .proposalDecision)
        self.wantsCity = try? c.decodeIfPresent(Bool.self, forKey: .wantsCity)
        self.letter = try? c.decodeIfPresent(Letter.self, forKey: .letter)
        // Decodificar actions de forma resiliente: si un item falla por type
        // desconocido o shape inesperado, lo saltamos en vez de tumbar todo.
        if let raw = try? c.decode([RawAction].self, forKey: .actions) {
            self.actions = raw.compactMap { $0.decoded }
        } else {
            self.actions = []
        }
        // Mismo decoder resiliente para proposed_actions.
        if let raw = try? c.decode([RawAction].self, forKey: .proposedActions) {
            self.proposedActions = raw.compactMap { $0.decoded }
        } else {
            self.proposedActions = []
        }
    }
}

private struct BackendErrorPayload: Decodable {
    let error: String?
    let message: String?
    let quotaDetails: NovaQuotaDetails

    enum CodingKeys: String, CodingKey {
        case error, message, period, used, limit
        case actionType = "action_type"
        case resetAt = "reset_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        error = try? container.decode(String.self, forKey: .error)
        message = try? container.decode(String.self, forKey: .message)
        quotaDetails = NovaQuotaDetails(
            actionType: try? container.decode(String.self, forKey: .actionType),
            period: try? container.decode(String.self, forKey: .period),
            used: try? container.decode(Int.self, forKey: .used),
            limit: try? container.decode(Int.self, forKey: .limit),
            resetAt: try? container.decode(String.self, forKey: .resetAt)
        )
    }
}

// MARK: - Actions (heterogéneas)

/// Acciones que el backend puede devolver. Mantiene los mismos cases que
/// la lista canónica del system prompt. Si llega un tipo desconocido, lo
/// envolvemos en `.unsupported` para loggear pero no crashear.
enum BackendAction {
    /// Crear evento — `endTime` null cuando no hay término.
    case addEvent(BackendEventCreate)
    /// Crear evento recurrente — cliente expande N instancias.
    case addRecurringEvent(BackendEventCreate, BackendRecurrence)
    /// Editar campos de un evento existente. `id` puede ser UUID del local.
    case editEvent(id: String, updates: BackendEventUpdates)
    /// Borrar evento.
    case deleteEvent(id: String)
    /// El mismo cambio en todas las que vienen de algo que se repite; también cada cuánto y hasta cuándo.
    case editSeries(id: String, updates: BackendEventUpdates, change: BackendSeriesChange)
    /// Que no se repita más.
    case deleteSeries(id: String, weekdays: [Int]? = nil)
    /// Crear tarea.
    case addTask(BackendTaskCreate)
    /// Toggle de tarea (marca/desmarca como hecha).
    case toggleTask(id: String)
    case completeTask(id: String, done: Bool)
    /// «Ya saqué la basura», cuando eso está en la agenda y no en las tareas.
    case completeEvent(id: String, done: Bool)
    case editTask(id: String, updates: BackendTaskUpdates)
    /// Borrar tarea.
    case deleteTask(id: String)
    /// Memoria sobre el usuario — V1 (legacy): no se persiste, solo se loguea.
    case remember
    /// V2 (2026-05-27): el LLM (OpenAI w/ reasoning) detectó que el user
    /// está enseñando algo personal. Persistimos en NovaMemoryStore.
    case saveMemory(key: String, value: String, category: String)
    /// V2: el user pidió olvidar. `key == "__all__"` → clear total.
    case forgetMemory(key: String)
    /// Type desconocido — guardamos el name para diagnóstico.
    case unsupported(typeName: String)
}

extension BackendAction {
    /// El evento o la tarea que cambia, si ya estaba.
    var target: UUID? {
        switch self {
        case .editEvent(let id, _), .deleteEvent(let id), .editSeries(let id, _, _), .deleteSeries(let id, _), .completeEvent(let id, _),
             .editTask(let id, _), .deleteTask(let id), .completeTask(let id, _), .toggleTask(let id): return UUID(uuidString: id)
        case .addEvent, .addRecurringEvent, .addTask, .remember, .saveMemory, .forgetMemory, .unsupported: return nil
        }
    }
}

/// Datos para crear un evento (matchea `event` del backend).
struct BackendEventCreate {
    let title: String
    let timeString: String?      // "9:00 AM", "20:00", etc.
    let endTimeString: String?   // null si recordatorio
    let dateString: String?      // "YYYY-MM-DD"; null = hoy
    let section: String?         // "focus" / "evening"
    let icon: String?            // fitness_center | groups | …
    let reminderOffsets: [Int]?
    let reminderNotes: [String]?  // texto custom por offset (paralelo)
    let location: String?
    let notes: String?
    /// Subtítulo/contexto que el backend (Claude) manda para mostrar debajo
    /// del título en la tarjeta. SIN default a propósito: dos constructores
    /// lo omitían en silencio (validator.sanitized y expandRecurringEvent) y
    /// el subtitle por-evento del backend se perdía — el compilador ahora
    /// obliga a propagarlo en toda copia del payload.
    let subtitle: String?
    /// Que suene como alarma, no como un aviso más.
    var alarm: Bool? = nil
    /// El término lo dijo la persona, o Focus al ofrecerlo: el servidor ya lo comprobó.
    var endSaid: Bool? = nil
}

/// Recurrencia (matchea shape backend). Sin una cantidad ni un último día, sigue siempre.
struct BackendRecurrence {
    let pattern: String          // "daily" | "weekdays" | "weekly" | "days" | "monthly"
    let weekday: Int?            // 0=domingo
    let count: Int?
    let startDate: String?       // "YYYY-MM-DD"
    /// Varios días de la semana: «los martes y jueves».
    var weekdays: [Int]? = nil
    /// Cada cuántos días («days») o semanas («weekly»).
    var interval: Int? = nil
    /// El número del mes: «el 31 de cada mes».
    var monthDay: Int? = nil
    /// «El primer lunes de cada mes»: cuál de los `weekday` del mes; -1 es el último.
    var nth: Int? = nil
    /// El último día, si lo dijo.
    var until: String? = nil

    /// Cada cuánto, como lo guarda Focus. `nil` si no se entiende.
    func every(from first: Date, calendar: Calendar = .current) -> RepeatRule.Every? {
        let step = interval ?? 1
        guard (1...90).contains(step) else { return nil }
        switch pattern.lowercased() {
        case "daily": return .everyDay
        case "weekdays": return .workdays
        case "days": return step == 7 ? .weekdays([calendar.component(.weekday, from: first)], weeks: 1) : .days(step)
        case "monthly":
            if let nth {
                let day = weekday ?? calendar.component(.weekday, from: first) - 1
                return (0...6).contains(day) && (nth == -1 || (1...4).contains(nth)) ? .monthWeekday(day + 1, nth: nth) : nil
            }
            let day = monthDay ?? calendar.component(.day, from: first)
            return (1...31).contains(day) ? .month(day: day, every: step) : nil
        case "weekly":
            let days = Set(weekdays ?? [weekday ?? calendar.component(.weekday, from: first) - 1])
            guard !days.isEmpty, days.allSatisfy((0...6).contains) else { return nil }
            return days.count == 7 && step == 1 ? .everyDay : .weekdays(days.map { $0 + 1 }.sorted(), weeks: step)
        default: return nil
        }
    }

    /// La regla que resulta, para contarla o para saber su último día.
    func rule(from day: Date, calendar: Calendar = .current) -> RepeatRule? {
        guard let every = every(from: day, calendar: calendar), let first = every.first(from: day, calendar: calendar) else { return nil }
        var rule = RepeatRule(id: UUID(), every: every, model: FocusEvent(title: "", startTime: RepeatRule.moment(day, on: first, calendar: calendar) ?? day), until: nil, filled: first)
        if let until { rule.until = NovaTimeFormatter.parseISODate(until) }
        else if let count {
            // Una cantidad de veces es lo mismo que un último día.
            guard count > 0, let far = calendar.date(byAdding: .day, value: 1600, to: first) else { return nil }
            rule.until = rule.days(from: first, through: far, calendar: calendar).prefix(count).last
        }
        return rule
    }
}

/// Lo que cambia de algo que ya se repite, además de su hora o su nombre.
struct BackendSeriesChange {
    var recurrence: BackendRecurrence? = nil
    /// Solo esos días de la semana (0 = domingo): «los martes a las 8».
    var weekdays: [Int]? = nil
    var until: String? = nil
    /// Que siga siempre, aunque antes tuviera un último día.
    var forever = false

    var isEmpty: Bool { recurrence == nil && until == nil && !forever }
}

/// Campos parciales para editar un evento.
struct BackendEventUpdates {
    let title: String?
    let timeString: String?
    let endTimeString: String?
    let dateString: String?
    let location: String?
    let reminderOffsets: [Int]?
    let reminderNotes: [String]?
    /// Subtítulo nuevo. nil = no tocar; string vacío "" = quitar el actual.
    var subtitle: String? = nil
    /// Ponerle o quitarle la alarma. nil = no tocar.
    var alarm: Bool? = nil

    var isEmpty: Bool {
        title == nil && dateString == nil && timeString == nil && endTimeString == nil && location == nil && reminderOffsets == nil && subtitle == nil && alarm == nil
    }
}

/// Datos para crear una tarea.
struct BackendTaskCreate {
    let label: String
    let priority: String?        // "Alta" | "Media" | "Baja"
    let category: String?        // "hoy" | "semana" | "algún día"
    let linkedEventId: String?
    let parentTaskId: String?
    var dateString: String? = nil
    /// Solo al devolver una borrada que tenía hora: «6:00 PM».
    var time: String? = nil
}

/// Explicit null date/time removes that field; omitted fields remain unchanged.
struct BackendTaskUpdates: Decodable {
    var label: String? = nil
    var date: String? = nil
    var time: String? = nil
    var priority: String? = nil
    var done: Bool? = nil
    var clearsDate = false
    var clearsTime = false

    init(label: String? = nil, date: String? = nil, time: String? = nil,
         priority: String? = nil, done: Bool? = nil, clearsDate: Bool = false, clearsTime: Bool = false) {
        self.label = label; self.date = date; self.time = time
        self.priority = priority; self.done = done
        self.clearsDate = clearsDate; self.clearsTime = clearsTime
    }

    private enum CodingKeys: String, CodingKey { case label, date, time, priority, done }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.decodeIfPresent(String.self, forKey: .label)
        date = try c.decodeIfPresent(String.self, forKey: .date)
        time = try c.decodeIfPresent(String.self, forKey: .time)
        priority = try c.decodeIfPresent(String.self, forKey: .priority)
        done = try c.decodeIfPresent(Bool.self, forKey: .done)
        clearsDate = try c.contains(.date) && c.decodeNil(forKey: .date)
        clearsTime = try c.contains(.time) && c.decodeNil(forKey: .time)
    }
}

// MARK: - Action decoding

/// Decodificador resiliente: lee `type` primero y dispatch al case que
/// corresponda. Si el shape interno está incompleto, devuelve `.unsupported`
/// en vez de fallar.
private struct RawAction: Decodable {
    let decoded: BackendAction?

    private enum DispatchKeys: String, CodingKey {
        case type
        case event
        case task
        case id
        case updates
        case recurrence
        case memory
        case done
        case scope
        case until
        case forever
        case weekdays
    }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: DispatchKeys.self) else {
            self.decoded = .unsupported(typeName: "invalid")
            return
        }
        let rawType = (try? c.decode(String.self, forKey: .type)) ?? ""

        switch rawType {
        case "add_event":
            if let ev = try? c.decode(EventCreateDecoded.self, forKey: .event) {
                self.decoded = .addEvent(ev.toModel())
            } else {
                self.decoded = .unsupported(typeName: rawType)
            }
        case "add_recurring_event":
            let ev = try? c.decode(EventCreateDecoded.self, forKey: .event)
            let rec = try? c.decode(RecurrenceDecoded.self, forKey: .recurrence)
            if let ev, let rec {
                self.decoded = .addRecurringEvent(ev.toModel(), rec.toModel())
            } else {
                self.decoded = .unsupported(typeName: rawType)
            }
        case "edit_event", "update_event":
            let id = (try? c.decode(String.self, forKey: .id)) ?? ""
            let upd = (try? c.decode(EventUpdatesDecoded.self, forKey: .updates))
                ?? EventUpdatesDecoded()
            if id.isEmpty {
                self.decoded = .unsupported(typeName: rawType)
            } else if (try? c.decode(String.self, forKey: .scope)) == "series" {
                self.decoded = .editSeries(id: id, updates: upd.toModel(), change: BackendSeriesChange(
                    recurrence: (try? c.decode(RecurrenceDecoded.self, forKey: .recurrence))?.toModel(),
                    weekdays: try? c.decode([Int].self, forKey: .weekdays),
                    until: try? c.decode(String.self, forKey: .until), forever: (try? c.decode(Bool.self, forKey: .forever)) ?? false))
            } else {
                self.decoded = .editEvent(id: id, updates: upd.toModel())
            }
        case "delete_event":
            if let id = try? c.decode(String.self, forKey: .id), !id.isEmpty {
                self.decoded = (try? c.decode(String.self, forKey: .scope)) == "series"
                    ? .deleteSeries(id: id, weekdays: try? c.decode([Int].self, forKey: .weekdays)) : .deleteEvent(id: id)
            } else {
                self.decoded = .unsupported(typeName: rawType)
            }
        case "add_task":
            if let t = try? c.decode(TaskCreateDecoded.self, forKey: .task) {
                self.decoded = .addTask(t.toModel())
            } else {
                self.decoded = .unsupported(typeName: rawType)
            }
        case "complete_task", "complete_event":
            if let id = try? c.decode(String.self, forKey: .id), !id.isEmpty,
               let done = try? c.decode(Bool.self, forKey: .done) {
                self.decoded = rawType == "complete_event" ? .completeEvent(id: id, done: done) : .completeTask(id: id, done: done)
            } else { self.decoded = .unsupported(typeName: rawType) }
        case "edit_task":
            if let id = try? c.decode(String.self, forKey: .id), !id.isEmpty,
               let updates = try? c.decode(BackendTaskUpdates.self, forKey: .updates) {
                self.decoded = .editTask(id: id, updates: updates)
            } else { self.decoded = .unsupported(typeName: rawType) }
        case "toggle_task":
            if let id = try? c.decode(String.self, forKey: .id), !id.isEmpty {
                self.decoded = .toggleTask(id: id)
            } else {
                self.decoded = .unsupported(typeName: rawType)
            }
        case "delete_task":
            if let id = try? c.decode(String.self, forKey: .id), !id.isEmpty {
                self.decoded = .deleteTask(id: id)
            } else {
                self.decoded = .unsupported(typeName: rawType)
            }
        case "remember":
            self.decoded = .remember
        case "save_memory":
            let mem = try? c.decode(MemoryDecoded.self, forKey: .memory)
            if let mem, !mem.key.isEmpty, let value = mem.value, !value.isEmpty {
                self.decoded = .saveMemory(
                    key: mem.key,
                    value: value,
                    category: mem.category ?? "preference"
                )
            } else {
                self.decoded = .unsupported(typeName: rawType)
            }
        case "forget_memory":
            let mem = try? c.decode(MemoryDecoded.self, forKey: .memory)
            if let mem, !mem.key.isEmpty {
                self.decoded = .forgetMemory(key: mem.key)
            } else {
                self.decoded = .unsupported(typeName: rawType)
            }
        default:
            self.decoded = .unsupported(typeName: rawType)
        }
    }

    /// Shape de memoria en action JSON: `{key, value, category}`.
    private struct MemoryDecoded: Decodable {
        let key: String
        /// Lo que hay que olvidar puede venir solo con su clave: exigir el texto botaba la orden («todavía no puedo hacerlo»).
        let value: String?
        let category: String?
    }

    // MARK: - Subdecoders

    private struct EventCreateDecoded: Decodable {
        let title: String?
        let subtitle: String?
        let time: String?
        let endTime: String?
        let date: String?
        let section: String?
        let icon: String?
        let reminderOffsets: [Int]?
        let reminderNotes: [String]?
        let location: String?
        let notes: String?
        let alarm: Bool?
        let endSaid: Bool?

        enum CodingKeys: String, CodingKey {
            case title, subtitle, time, endTime, date, section, icon
            case reminderOffsets
            case reminderNotes
            case location, notes, alarm, endSaid
        }

        func toModel() -> BackendEventCreate {
            BackendEventCreate(
                title: title ?? "",
                timeString: time,
                endTimeString: endTime,
                dateString: date,
                section: section,
                icon: icon,
                reminderOffsets: reminderOffsets,
                reminderNotes: reminderNotes,
                location: location,
                notes: notes,
                subtitle: subtitle,
                alarm: alarm,
                endSaid: endSaid
            )
        }
    }

    private struct EventUpdatesDecoded: Decodable {
        let title: String?
        let time: String?
        let endTime: String?
        let date: String?
        let location: String?
        let reminderOffsets: [Int]?
        let reminderNotes: [String]?
        let subtitle: String?
        let alarm: Bool?

        init() {
            title = nil; time = nil; endTime = nil; date = nil
            location = nil; reminderOffsets = nil; reminderNotes = nil
            subtitle = nil; alarm = nil
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.title = try c.decodeIfPresent(String.self, forKey: .title)
            self.time = try c.decodeIfPresent(String.self, forKey: .time)
            self.endTime = try c.decodeIfPresent(String.self, forKey: .endTime)
            self.date = try c.decodeIfPresent(String.self, forKey: .date)
            self.location = try c.decodeIfPresent(String.self, forKey: .location)
            self.reminderOffsets = try c.decodeIfPresent([Int].self, forKey: .reminderOffsets)
            self.reminderNotes = try c.decodeIfPresent([String].self, forKey: .reminderNotes)
            self.subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle)
            self.alarm = try c.decodeIfPresent(Bool.self, forKey: .alarm)
        }

        enum CodingKeys: String, CodingKey {
            case title, time, endTime, date, location, reminderOffsets, reminderNotes, subtitle, alarm
        }

        func toModel() -> BackendEventUpdates {
            BackendEventUpdates(
                title: title,
                timeString: time,
                endTimeString: endTime,
                dateString: date,
                location: location,
                reminderOffsets: reminderOffsets,
                reminderNotes: reminderNotes,
                subtitle: subtitle,
                alarm: alarm
            )
        }
    }

    private struct TaskCreateDecoded: Decodable {
        let label: String?
        let priority: String?
        let category: String?
        let linkedEventId: String?
        let parentTaskId: String?
        let date: String?
        let time: String?

        func toModel() -> BackendTaskCreate {
            BackendTaskCreate(
                label: label ?? "",
                priority: priority,
                category: category,
                linkedEventId: linkedEventId,
                parentTaskId: parentTaskId,
                dateString: date,
                time: time
            )
        }
    }

    private struct RecurrenceDecoded: Decodable {
        let pattern: String?
        let weekday: Int?
        let count: Int?
        let startDate: String?
        let weekdays: [Int]?
        let interval: Int?
        let monthDay: Int?
        let nth: Int?
        let until: String?

        func toModel() -> BackendRecurrence {
            BackendRecurrence(
                pattern: pattern ?? "daily",
                weekday: weekday,
                count: count,
                startDate: startDate,
                weekdays: weekdays,
                interval: interval,
                monthDay: monthDay,
                nth: nth,
                until: until
            )
        }
    }
}

// MARK: - Parsers de hora/fecha

/// Conversión bidireccional entre Date y los strings que usa el backend.
/// "9:00 AM" / "3:30 PM" / "20:00" → hora del día. "YYYY-MM-DD" → fecha.
enum NovaTimeFormatter {

    /// Fecha + hora del backend → Date local.
    /// - Si solo viene `time` (sin `date`), asume HOY (la fecha por defecto es razonable
    ///   para el flujo "voy al gym a las 6" sin fecha).
    /// - Si solo viene `date` (sin `time`), retorna **nil** — esto es CRÍTICO:
    ///   antes asignaba 9:00 AM por default, lo que generaba el bug
    ///   "Nova inventa hora cuando user no la dijo". Ahora devolver nil
    ///   fuerza al call site a tratar el evento como needsClarification
    ///   y preguntar al usuario.
    /// - Si ambos null, retorna nil.
    static func calendar(timezone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = timezone
        return calendar
    }

    /// A civil time must exist exactly once. A DST gap must never move an
    /// appointment silently, and a repeated hour needs an explicit offset.
    static func civilDate(on day: Date, hour: Int, minute: Int, calendar: Calendar) -> Date? {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = hour
        components.minute = minute
        components.second = 0
        let beforeDay = calendar.startOfDay(for: day).addingTimeInterval(-1)
        guard let first = calendar.nextDate(after: beforeDay, matching: components,
                    matchingPolicy: .strict, repeatedTimePolicy: .first, direction: .forward),
              let last = calendar.nextDate(after: beforeDay, matching: components,
                    matchingPolicy: .strict, repeatedTimePolicy: .last, direction: .forward),
              first == last,
              calendar.dateComponents([.year, .month, .day, .hour, .minute], from: first)
                == calendar.dateComponents([.year, .month, .day, .hour, .minute], from: calendar.date(from: components) ?? .distantPast)
        else { return nil }
        return first
    }

    static func resolveDate(dateString: String?, timeString: String?,
                            now: Date = Date(), timezone: TimeZone = .current) -> Date? {
        let cal = calendar(timezone: timezone)
        let baseDay: Date
        if let dateString {
            guard let parsed = parseISODate(dateString, timezone: timezone) else { return nil }
            baseDay = parsed
        } else {
            baseDay = cal.startOfDay(for: now)
        }
        guard let (hour, minute) = parseHourMinute(timeString) else { return nil }
        return civilDate(on: baseDay, hour: hour, minute: minute, calendar: cal)
    }

    /// Cuándo termina, contado desde que empieza: de 22:00 a 4:00 es al otro día. `nil` si es la misma hora o no se entiende.
    static func resolveEnd(timeString: String?, after start: Date, timezone: TimeZone = .current) -> Date? {
        let cal = calendar(timezone: timezone), day = cal.startOfDay(for: start)
        guard let (hour, minute) = parseHourMinute(timeString), let next = cal.date(byAdding: .day, value: 1, to: day) else { return nil }
        let same = civilDate(on: day, hour: hour, minute: minute, calendar: cal)
        if let same, same >= start { return same == start ? nil : same }
        return civilDate(on: next, hour: hour, minute: minute, calendar: cal)
    }

    /// "20:00" / "8:00 PM" / "8 PM" / "8am" → (hour, minute).
    static func parseHourMinute(_ raw: String?) -> (Int, Int)? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let lower = raw.lowercased()

        // 24h "HH:MM" puro.
        if let m = lower.range(of: #"^(\d{1,2}):(\d{2})$"#, options: .regularExpression) {
            let parts = String(lower[m]).split(separator: ":")
            if parts.count == 2,
               let h = Int(parts[0]), h < 24,
               let mn = Int(parts[1]), mn < 60 {
                return (h, mn)
            }
        }

        // "HH AM/PM" / "HH:MM AM/PM" / "HHam" / "HH PM".
        let amPmPattern = #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)$"#
        if let regex = try? NSRegularExpression(pattern: amPmPattern, options: [.caseInsensitive]) {
            let ns = lower as NSString
            if let match = regex.firstMatch(in: lower, range: NSRange(location: 0, length: ns.length)),
               match.numberOfRanges >= 4 {
                let h = Int(ns.substring(with: match.range(at: 1))) ?? 0
                guard h >= 1 && h <= 12 else { return nil }
                let mn: Int = {
                    let r = match.range(at: 2)
                    if r.location == NSNotFound { return 0 }
                    return Int(ns.substring(with: r)) ?? 0
                }()
                let suffix = ns.substring(with: match.range(at: 3)).lowercased()
                let isPM = suffix.hasPrefix("p")
                var hour24 = h
                if h == 12 {
                    hour24 = isPM ? 12 : 0
                } else if isPM {
                    hour24 = h + 12
                }
                if hour24 < 24, mn < 60 { return (hour24, mn) }
            }
        }

        // 24h "HH" puro (poco común desde backend, pero por las dudas).
        if let n = Int(lower), n >= 0, n < 24 {
            return (n, 0)
        }

        return nil
    }

    /// "YYYY-MM-DD" → Date (medianoche local).
    static func parseISODate(_ raw: String?, timezone: TimeZone = .current) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              raw.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return nil }
        let parts = raw.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2]) else { return nil }
        var comps = DateComponents()
        comps.year = y
        comps.month = m
        comps.day = d
        let calendar = calendar(timezone: timezone)
        guard let date = calendar.date(from: comps) else { return nil }
        let roundTrip = calendar.dateComponents([.year, .month, .day], from: date)
        guard roundTrip.year == y, roundTrip.month == m, roundTrip.day == d else { return nil }
        return date
    }

    /// Date → "h:mm AM/PM" en es-CL (formato que devuelve Anthropic en sus
    /// ejemplos). Usado para serializar eventos al backend.
    static func formatHourMinute(from date: Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "h:mm a"
        return fmt.string(from: date).uppercased()
    }

    /// Date → "YYYY-MM-DD" en zona local.
    static func formatISODate(from date: Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }
}

// MARK: - Mapping helpers

extension TaskPriority {
    /// Etiqueta que el backend espera para la prioridad. Mismo wording que
    /// usa el system prompt ("Alta" / "Media" / "Baja").
    fileprivate var backendLabel: String {
        switch self {
        case .alta:  return "Alta"
        case .media: return "Media"
        case .baja:  return "Baja"
        }
    }

    /// Decodifica el `priority` que devuelve el backend. Es flexible: acepta
    /// "Alta"/"alta", "high", etc. Cae a `.media` si no entiende.
    static func fromBackendLabel(_ raw: String?) -> TaskPriority {
        guard let raw = raw?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return .media }
        switch raw {
        case "alta", "high":     return .alta
        case "baja", "low":      return .baja
        default:                 return .media
        }
    }
}

extension TaskCategory {
    fileprivate var backendLabel: String {
        switch self {
        case .hoy:      return "hoy"
        case .semana:   return "semana"
        case .algunDia: return "algún día"
        }
    }

    static func fromBackendLabel(_ raw: String?) -> TaskCategory {
        guard let raw = raw?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return .hoy }
        if raw.contains("semana") { return .semana }
        if raw.contains("algún") || raw.contains("algun") { return .algunDia }
        return .hoy
    }
}

/// Mapeo `icon` del backend → `EventSection` iOS. Conservador: cae a
/// `.personal` para casos no mapeados; `isReminder=true` lo override
/// arriba.
extension EventSection {
    static func fromBackendIcon(_ icon: String?) -> EventSection {
        let key = (icon ?? "").lowercased()
        // Familia deporte/entrenamiento: el modelo usa variantes
        // (directions_run, sports_tennis, sports_soccer, pool, etc.).
        // Todas → .entrenamiento. Antes solo "fitness_center" matcheaba y el
        // resto caía en .personal (categoría incorrecta). Bug 2026-06-13.
        if key.hasPrefix("sports_") { return .entrenamiento }
        switch key {
        case "fitness_center", "directions_run", "directions_bike",
             "directions_walk", "pool", "hiking", "sports":
                                   return .entrenamiento
        case "groups":             return .reunion
        case "menu_book":          return .estudio
        case "work":               return .foco
        case "alarm":              return .reminder
        case "local_hospital",
             "shopping_cart",
             "cake",
             "flight",
             "account_balance":    return .personal
        case "restaurant":         return .personal
        case "event":              return .reunion
        default:                   return .personal
        }
    }
}
