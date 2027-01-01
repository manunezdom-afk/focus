import Foundation

/// Última revisión de las `BackendAction` del asistente antes de guardarlas.
///
/// Política vigente desde 2026-12-22 (decisión del dueño: menos reglas que
/// botan lo que la IA entendió bien):
/// - Lo que tiene arreglo se arregla: una hora pegada al título, espacios de
///   más, un título eterno o un término anterior al inicio.
/// - Lo imposible (sin nombre, con un día o una hora que no existen) queda
///   fuera solo eso. Lo demás se guarda y la persona se entera de qué faltó.
/// - Una lista entera nunca se pierde por un detalle de una de sus partes.
enum NovaActionValidator {
    /// Resultado de revisar una tanda de acciones.
    struct Result {
        /// Acciones listas para guardar, ya corregidas.
        let safeActions: [BackendAction]
        /// Posición de cada acción segura en la lista recibida: con ella se
        /// arma el identificador que impide guardarla dos veces.
        let safeIndices: [Int]
        /// Lo que quedó fuera y por qué («no me quedó clara la hora»).
        let rejected: [(action: BackendAction, reason: String)]
        /// No quedó nada que guardar: hay que preguntar.
        let shouldAsk: Bool
        let suggestedQuestion: String?
        /// Qué contarle a la persona cuando lo demás sí se guarda.
        let leftOut: String?
    }

    /// `userText` es lo que escribió la persona: decide si «reunión» es una
    /// categoría real y si pidió recordar algo sensible.
    static func validate(actions: [BackendAction], userText: String) -> Result {
        let lower = userText.lowercased()
        var safe: [BackendAction] = [], indices: [Int] = []
        var rejected: [(BackendAction, String)] = []

        for (index, action) in actions.enumerated() {
            let outcome: Checked
            switch action {
            case .addEvent(let event):
                outcome = checked(event, userTextLower: lower) { .addEvent($0) }
            case .addRecurringEvent(let event, let recurrence):
                outcome = checked(event, userTextLower: lower) { .addRecurringEvent($0, recurrence) }
            case .addTask(let task):
                if let title = tidyTitle(task.label, times: []) {
                    let validDay = task.dateString == nil || NovaTimeFormatter.parseISODate(task.dateString) != nil
                    outcome = validDay ? .safe(.addTask(BackendTaskCreate(
                        label: title, priority: task.priority, category: task.category, linkedEventId: task.linkedEventId,
                        parentTaskId: task.parentTaskId, dateString: task.dateString, time: task.time))) : .rejected(unclearDay)
                } else { outcome = .rejected(unnamed) }
            case .saveMemory(let key, let value, _):
                outcome = NovaMemoryPrivacy.canRemember(key: key, value: value, userText: userText) ? .safe(action)
                    : .rejected("es información sensible y solo la recuerdo si me lo pides directamente")
            case .unsupported:
                outcome = .rejected("todavía no puedo hacerlo")
            case .editEvent, .editSeries, .editTask, .completeTask, .completeEvent, .deleteEvent, .deleteSeries, .toggleTask, .deleteTask, .remember, .forgetMemory:
                // Los cambios sobre algo que ya existe se comprueban contra la
                // agenda al aplicarlos.
                outcome = .safe(action)
            }
            switch outcome {
            case .safe(let tidy): safe.append(tidy); indices.append(index)
            case .rejected(let reason): rejected.append((action, reason))
            }
        }
        return Result(safeActions: safe, safeIndices: indices, rejected: rejected,
                      shouldAsk: safe.isEmpty && !rejected.isEmpty,
                      suggestedQuestion: safe.isEmpty ? question(for: rejected) : nil,
                      leftOut: safe.isEmpty ? nil : note(for: rejected))
    }

    static func isDestructive(_ action: BackendAction) -> Bool {
        switch action {
        // Dejar de seguir un tema no pierde nada: basta con volver a pedirlo.
        case .forgetMemory(let key): return !FollowedTopics.isTopic(key: key) && !Errands.isErrand(key: key) && !FocusMode.isMode(key: key)
        case .deleteEvent, .deleteSeries, .deleteTask: return true
        default: return false
        }
    }

    static func requiresLocationTrigger(_ text: String) -> Bool {
        text.range(of: #"(?i)(cuando|al)\s+(lleg(?:ue|ues|ar)|sal(?:ga|gas|ir))\b|al volver a casa"#,
                   options: .regularExpression) != nil
    }

    // MARK: - Eventos

    private enum Checked { case safe(BackendAction), rejected(String) }
    private static let unnamed = "no me quedó claro qué es"
    private static let unclearDay = "no me quedó claro el día"
    private static let unclearTime = "no me quedó clara la hora"

    private static func checked(_ event: BackendEventCreate, userTextLower lower: String,
                                as action: (BackendEventCreate) -> BackendAction) -> Checked {
        guard let title = tidyTitle(event.title, times: [event.timeString, event.endTimeString]) else { return .rejected(unnamed) }
        if let date = event.dateString, NovaTimeFormatter.parseISODate(date) == nil { return .rejected(unclearDay) }
        var end = event.endTimeString
        if let time = event.timeString, !time.isEmpty {
            guard let start = NovaTimeFormatter.resolveDate(dateString: event.dateString, timeString: time) else { return .rejected(unclearTime) }
            // Un término ilegible o imposible («de 10:00 a 9:00») no vale la pena perder el evento: se guarda con su hora de
            // inicio. De 22:00 a 4:00 sí: termina al otro día.
            if let written = end, NovaTimeFormatter.resolveEnd(timeString: written, after: start)
                .map({ event.endSaid == true || $0.timeIntervalSince(start) <= 16 * 3600 }) != true { end = nil }
        }
        // «Reunión» solo si la persona habló de una: el modelo a veces usa ese
        // ícono para cualquier plan con gente.
        let icon = event.icon?.lowercased() == "groups" && !mentionsReunionTrigger(lower) ? "event" : event.icon
        return .safe(action(BackendEventCreate(
            title: title, timeString: event.timeString, endTimeString: end, dateString: event.dateString,
            section: event.section, icon: icon, reminderOffsets: event.reminderOffsets, reminderNotes: event.reminderNotes,
            location: event.location, notes: event.notes, subtitle: event.subtitle, alarm: event.alarm, endSaid: event.endSaid)))
    }

    // MARK: - Títulos

    private static let maximumTitleLength = 120

    /// El título listo para guardar, o `nil` si no nombra nada («Horas», «5:00»).
    /// `times`: las horas del propio evento. Solo esas se quitan del título
    /// («Comer a las 4» → «Comer»); «Leer Juan 3:16» se queda como está.
    static func tidyTitle(_ raw: String, times: [String?]) -> String? {
        var title = raw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let clocks = times.compactMap { NovaTimeFormatter.parseHourMinute($0) }
        if !clocks.isEmpty {
            title = removing(#"(?i)[\s,;–-]*\b(?:a|desde|para)\s+las?\s+(\d{1,2})(?::(\d{2}))?(?:\s*(?:[ap]\.?\s?m\.?|hrs?|horas?))?(?:\s+de\s+la\s+(?:mañana|tarde|noche|madrugada))?(?![\w:])"#, from: title, matching: clocks)
            title = removing(#"(?i)[\s,;–-]*\b(\d{1,2}):(\d{2})(?:\s*(?:[ap]\.?\s?m\.?|hrs?|horas?))?(?![\w:])"#, from: title, matching: clocks)
        }
        title = title.trimmingCharacters(in: CharacterSet(charactersIn: " ,;–-"))
        guard names(title) else {
            // Quitar la hora no puede dejar al evento sin nombre.
            let whole = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return names(whole) ? whole : nil
        }
        guard title.count > maximumTitleLength else { return title }
        let cut = title.prefix(maximumTitleLength)
        return String(cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut) + "…"
    }

    private static func removing(_ pattern: String, from title: String, matching clocks: [(Int, Int)]) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return title }
        var result = title
        for match in regex.matches(in: title, range: NSRange(title.startIndex..., in: title)).reversed() {
            guard let whole = Range(match.range, in: title), let hourRange = Range(match.range(at: 1), in: title),
                  let hour = Int(title[hourRange]) else { continue }
            let minute = Range(match.range(at: 2), in: title).flatMap { Int(title[$0]) } ?? 0
            guard clocks.contains(where: { $0.0 % 12 == hour % 12 && $0.1 == minute }) else { continue }
            result.replaceSubrange(whole, with: "")
        }
        return result
    }

    /// Restos de una fecha o una hora, o nada: no dicen qué hay que hacer.
    private static func names(_ title: String) -> Bool {
        let bare = title.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .,!?:;…"))
        guard !bare.isEmpty, !["hora", "horas", "hoy", "mañana", "manana", "a las", "ev", "rec"].contains(bare) else { return false }
        return bare.range(of: #"^(?:a\s+las?\s+)?\d{1,2}(?::\d{2})?\s*(?:horas?|min(?:utos?)?|hs?|[ap]\.?\s?m\.?)?$"#, options: .regularExpression) == nil
    }

    // MARK: - Qué contarle a la persona

    private static func name(of action: BackendAction) -> String? {
        switch action {
        case .addEvent(let event), .addRecurringEvent(let event, _):
            return tidyTitle(event.title, times: [event.timeString])
        case .addTask(let task): return tidyTitle(task.label, times: [])
        default: return nil
        }
    }

    private static func question(for rejected: [(action: BackendAction, reason: String)]) -> String? {
        guard let first = rejected.first else { return nil }
        guard rejected.count == 1 else {
            let named = rejected.compactMap { name(of: $0.action) }.map { "«\($0)»" }
            return named.count == rejected.count
                ? "No pude guardar \(named.formatted(.list(type: .and).locale(Locale(identifier: "es")))): me faltó entender el día o la hora. ¿Me los dices de nuevo?"
                : "No pude guardar esos cambios. ¿Me los dices de nuevo con el día y la hora?"
        }
        if case .saveMemory = first.action { return "No lo guardé: \(first.reason)." }
        // Decirlo de otra forma no cambia nada: la app no conoce esa orden.
        if case .unsupported = first.action { return "Eso todavía no lo puedo hacer. No cambié nada." }
        guard let name = name(of: first.action) else { return "No pude guardarlo: \(first.reason). ¿Me lo dices de otra forma?" }
        return "No pude guardar «\(name)»: \(first.reason). ¿Me lo dices de nuevo?"
    }

    private static func note(for rejected: [(action: BackendAction, reason: String)]) -> String? {
        guard !rejected.isEmpty else { return nil }
        return rejected.map { item in
            if case .saveMemory = item.action { return "Una cosa no la guardé en mi memoria: \(item.reason)." }
            if case .unsupported = item.action { return "Una parte quedó fuera: todavía no la puedo hacer." }
            guard let name = name(of: item.action) else { return "Una parte quedó fuera: \(item.reason). Dímela de otra forma." }
            return "«\(name)» quedó fuera: \(item.reason). Dímelo de nuevo."
        }.joined(separator: "\n")
    }

    // MARK: - Helpers

    /// True si el texto del usuario contiene alguna palabra que justifica
    /// categorizar como "reunión".
    static func mentionsReunionTrigger(_ lower: String) -> Bool {
        let triggers = [
            "reunión", "reunion", "junta", "juntada",
            "meet ", "meeting", "call ", " call",
            "llamada", "videollamada",
            "1:1", "1on1", "uno a uno",
            "stand up", "standup", "stand-up", "daily",
            "demo", "review", "retro",
        ]
        for t in triggers where lower.contains(t) { return true }
        return false
    }

    // MARK: - Anti-basura client-side (input emocional / contextual)

    /// True cuando el mensaje del user es claramente CONVERSACIONAL,
    /// EMOCIONAL o CONTEXTUAL — no un comando de acción. Si el backend
    /// (a pesar del system prompt) emite actions para este tipo de input,
    /// el cliente las degrada a proposed_actions o las bloquea.
    ///
    /// Esta es la última red contra el patrón antiguo de Nova ("convierte
    /// TODO en evento"). Sin esta capa, "estoy colapsado" podría generar
    /// un evento "Saturación" si el modelo cae a Haiku y no respeta mode.
    ///
    /// Patrones detectados:
    /// - Estados emocionales: "estoy cansado/colapsado/saturado/agotado".
    /// - Preguntas reflexivas: "qué debería", "no sé si", "cómo me organizo".
    /// - Pensamiento en voz alta: "creo que", "tal vez", "quizás".
    /// - Pedidos genéricos de ayuda: "ayúdame a ordenar", "organizame el día".
    static func isEmotionalOrContextual(_ userText: String) -> Bool {
        let lower = userText.lowercased()
            .folding(options: .diacriticInsensitive, locale: .current)
        let cues: [String] = [
            "estoy colapsado", "estoy saturado", "estoy cansado",
            "estoy agotado", "estoy estresado", "estoy abrumado",
            "no se por donde", "no doy mas", "no llego",
            "no voy a alcanzar", "no se si voy",
            "me siento ", "que deberia", "que hago",
            "como me organizo", "como lo hago", "como hago",
            "ayudame a ordenar", "ayudame a organizar",
            "organizame el dia", "ordename el dia",
            "que priorizo", "mil cosas", "tengo mucho",
            "no se si", "creo que", "tal vez", "quizas",
            "podria", "pienso que", "siento que",
        ]
        for c in cues where lower.contains(c) { return true }
        return false
    }

    /// Resultado de aplicar anti-basura a una respuesta del backend.
    struct AntiBasuraDecision {
        /// Acciones que pasan al store (vacío si todo fue bloqueado).
        let safeActions: [BackendAction]
        /// Acciones que se degradaron a "propuesta" — el cliente debe
        /// mostrarlas como proposal (UI con Apply/Dismiss).
        let demotedToProposal: [BackendAction]
        /// True si hicimos alguna degradación (el caller logguea).
        let didDemote: Bool
        /// Razón legible para logs.
        let reason: String?
    }

    /// Aplica anti-basura a un par (mode, actions) cuando el user input
    /// es claramente emocional/contextual. Reglas:
    ///
    /// 1. Si el user dijo algo emocional Y el backend devolvió
    ///    `chat_with_action` con add_event/add_task → degradamos a
    ///    proposal (cliente muestra "Aplicar / No por ahora", no ejecuta).
    /// 2. Si el user dijo algo emocional Y el backend devolvió mode
    ///    apropiado (`chat_only` o `proposal`) → no tocamos nada.
    /// 3. edit/delete actions sobre eventos existentes NUNCA se degradan
    ///    — esos son correcciones legítimas aunque el wording sea suave
    ///    ("creo que muevo lo de fútbol a las 5" puede tener "creo que"
    ///    al inicio pero la acción es clara). Solo degradamos CREATEs.
    static func applyAntiBasura(
        userText: String,
        mode: String?,
        actions: [BackendAction]
    ) -> AntiBasuraDecision {
        let isEmotional = isEmotionalOrContextual(userText)
        let isExecutableMode = (mode == "chat_with_action") || (mode == nil)
        guard isEmotional && isExecutableMode && !actions.isEmpty else {
            return AntiBasuraDecision(
                safeActions: actions,
                demotedToProposal: [],
                didDemote: false,
                reason: nil
            )
        }
        // Separar creates (degradan a proposal) vs edits/deletes (pasan).
        var safe: [BackendAction] = []
        var demoted: [BackendAction] = []
        for action in actions {
            switch action {
            case .addEvent, .addTask, .addRecurringEvent:
                demoted.append(action)
            case .unsupported:
                demoted.append(action)

            case .editEvent, .editSeries, .editTask, .completeTask, .completeEvent, .deleteEvent, .deleteSeries, .toggleTask, .deleteTask,
                 .remember, .saveMemory, .forgetMemory:
                safe.append(action)
            }
        }
        let didDemote = !demoted.isEmpty
        return AntiBasuraDecision(
            safeActions: safe,
            demotedToProposal: demoted,
            didDemote: didDemote,
            reason: didDemote
                ? "input emocional/contextual + add_event/add_task → demote a propuesta"
                : nil
        )
    }
}

#if DEBUG
/// Tests del validador. Se invocan desde `NovaActionNormalizerTests.runAll`.
enum NovaActionValidatorTests {
    @discardableResult
    static func runAll(into failures: inout [String]) -> Int {
        let countBefore = failures.count

        // 1. Acción limpia pasa.
        let cleanEvent = mockEvent(title: "Ir a buscar a mi hermano", icon: "event")
        let r1 = NovaActionValidator.validate(
            actions: [.addEvent(cleanEvent)],
            userText: "necesito ir a buscar a mi hermano a las tres"
        )
        check(label: "validator: acción limpia pasa",
              actual: r1.safeActions.count, expected: 1, failures: &failures)
        check(label: "validator: clean → shouldAsk false",
              actual: r1.shouldAsk, expected: false, failures: &failures)

        // 2. Un título con dos verbos es de la persona o del modelo: se guarda.
        let chained = mockEvent(title: "Salir a jugar fútbol que llevar la pelota", icon: "event")
        let r2 = NovaActionValidator.validate(
            actions: [.addEvent(chained)],
            userText: "salir a jugar fútbol y llevar la pelota a las 11"
        )
        check(label: "validator: un título largo no bota el evento",
              actual: r2.safeActions.count, expected: 1, failures: &failures)

        // 3. La hora pegada al título se quita, solo si es la del evento.
        for (raw, time, expected) in [("Comer a las 4", "4:00 PM", "Comer"), ("Vuelo 14:30", "2:30 PM", "Vuelo"),
                                      ("Dentista  a las 5 de la tarde", "5:00 PM", "Dentista"),
                                      ("Leer Juan 3:16", "9:00 PM", "Leer Juan 3:16"), ("Reunión 1:1", "1:00 PM", "Reunión 1:1"),
                                      ("Salir a las 8 con Ana", "8:00 PM", "Salir con Ana")] {
            let result = NovaActionValidator.validate(actions: [.addEvent(mockEvent(title: raw, icon: "event", time: time))], userText: raw)
            if case .addEvent(let tidy) = result.safeActions.first {
                check(label: "validator: título «\(raw)»", actual: tidy.title, expected: expected, failures: &failures)
            } else { failures.append("validator: «\(raw)» se perdió") }
        }

        // 4. Categoría reunión sin trigger → sanitize a "event".
        let fakeReunion = mockEvent(title: "Comer con papá", icon: "groups")
        let r4 = NovaActionValidator.validate(
            actions: [.addEvent(fakeReunion)],
            userText: "comer con papá a las 7"
        )
        check(label: "validator: groups sin trigger sanitizado",
              actual: r4.safeActions.count, expected: 1, failures: &failures)
        if case .addEvent(let evt) = r4.safeActions.first {
            check(label: "validator: icon downgraded a 'event'",
                  actual: evt.icon, expected: "event" as String?, failures: &failures)
        }

        // 5. Categoría reunión CON trigger se respeta.
        let realReunion = mockEvent(title: "Reunión con Juan", icon: "groups")
        let r5 = NovaActionValidator.validate(
            actions: [.addEvent(realReunion)],
            userText: "reunión con Juan mañana a las 5"
        )
        if case .addEvent(let evt) = r5.safeActions.first {
            check(label: "validator: groups con 'reunión' se conserva",
                  actual: evt.icon, expected: "groups" as String?, failures: &failures)
        }

        // 5b. sanitized() PRESERVA el subtitle del backend (bug 2026-06-11:
        // el init reconstruido lo omitía y todo add_event perdía su
        // subtitle por-evento — el cliente luego untaba el detalle global
        // del userText en TODOS los eventos del batch).
        let subtitled = mockEvent(
            title: "Comer con papá", icon: "groups", subtitle: "Pierna"
        )
        let r5b = NovaActionValidator.validate(
            actions: [.addEvent(subtitled)],
            userText: "comer con papá a las 7"
        )
        if case .addEvent(let evt) = r5b.safeActions.first {
            check(label: "validator: subtitle sobrevive a sanitized()",
                  actual: evt.subtitle, expected: "Pierna" as String?, failures: &failures)
        } else {
            failures.append("validator: evento con subtitle no pasó validación")
        }

        // 6. Un título eterno se acorta en una palabra; el evento no se pierde.
        let huge = mockEvent(title: String(repeating: "palabra ", count: 40), icon: "event")
        let r6 = NovaActionValidator.validate(actions: [.addEvent(huge)], userText: "x")
        if case .addEvent(let short) = r6.safeActions.first {
            check(label: "validator: título eterno acortado", actual: short.title.count <= 121 && short.title.hasSuffix("palabra…"),
                  expected: true, failures: &failures)
        } else { failures.append("validator: el título largo se perdió") }

        // 7. Tarea pasa con "y" entre objetos.
        let breadAndMilk = BackendTaskCreate(
            label: "Comprar pan y leche", priority: nil, category: nil,
            linkedEventId: nil, parentTaskId: nil
        )
        let r7 = NovaActionValidator.validate(
            actions: [.addTask(breadAndMilk)],
            userText: "comprar pan y leche"
        )
        check(label: "validator: 'pan y leche' tarea pasa",
              actual: r7.safeActions.count, expected: 1, failures: &failures)

        // 8. Una acción imposible queda fuera sola y se cuenta cuál fue.
        let mix: [BackendAction] = [
            .addEvent(mockEvent(title: "Ir a jugar fútbol", icon: "event")),
            .addEvent(mockEvent(title: "Dentista", icon: "event", time: "25:99")),
            .addEvent(mockEvent(title: "Horas", icon: "event")),
            .addTask(breadAndMilk),
        ]
        let r8 = NovaActionValidator.validate(actions: mix, userText: "fútbol, dentista y comprar pan y leche")
        check(label: "validator: lo bueno se guarda", actual: r8.safeActions.count, expected: 2, failures: &failures)
        check(label: "validator: cada acción conserva su posición", actual: r8.safeIndices, expected: [0, 3], failures: &failures)
        check(label: "validator: no pregunta si hay algo que guardar", actual: r8.shouldAsk, expected: false, failures: &failures)
        check(label: "validator: nombra lo que quedó fuera", actual: r8.leftOut?.contains("«Dentista» quedó fuera: no me quedó clara la hora") == true,
              expected: true, failures: &failures)

        // 9. Si no queda nada, pregunta por lo que faltó.
        let r9 = NovaActionValidator.validate(actions: [mix[1]], userText: "dentista")
        check(label: "validator: sin nada que guardar pregunta", actual: r9.shouldAsk, expected: true, failures: &failures)
        check(label: "validator: la pregunta nombra el evento", actual: r9.suggestedQuestion?.contains("«Dentista»") == true,
              expected: true, failures: &failures)

        // 10. Un término anterior al inicio se quita y el evento queda.
        let backwards = BackendEventCreate(title: "Clase", timeString: "10:00 AM", endTimeString: "9:00 AM", dateString: nil,
            section: nil, icon: "event", reminderOffsets: nil, reminderNotes: nil, location: nil, notes: nil, subtitle: nil)
        if case .addEvent(let tidy) = NovaActionValidator.validate(actions: [.addEvent(backwards)], userText: "clase").safeActions.first {
            check(label: "validator: término imposible fuera", actual: tidy.endTimeString, expected: nil, failures: &failures)
        } else { failures.append("validator: el evento con término imposible se perdió") }

        // 11. NO REGRESIÓN — títulos legítimos con verbos ligados a
        //     través de "a", "para", "de", "y", "o" pasan tal cual.
        let legitCases = [
            "Ir a buscar a mi hermano",
            "Salir a comer",
            "Comprar pan y leche",
            "Llamar a mamá",
            "Reunión con Juan",
            "Estudiar para el examen",
            "Salir a jugar fútbol",   // "salir a jugar" — válido
        ]
        for legit in legitCases {
            let evt = mockEvent(title: legit, icon: "event")
            let res = NovaActionValidator.validate(
                actions: [.addEvent(evt)], userText: legit.lowercased()
            )
            check(label: "validator: legit '\(legit)' pasa",
                  actual: res.safeActions.count, expected: 1, failures: &failures)
        }

        return failures.count - countBefore
    }

    // MARK: - Helpers locales del test

    private static func mockEvent(
        title: String, icon: String?, time: String? = "3:00 PM",
        subtitle: String? = nil
    ) -> BackendEventCreate {
        BackendEventCreate(
            title: title,
            timeString: time,
            endTimeString: nil,
            dateString: nil,
            section: nil,
            icon: icon,
            reminderOffsets: nil,
            reminderNotes: nil,
            location: nil,
            notes: nil,
            subtitle: subtitle
        )
    }

    private static func check<T: Equatable>(
        label: String, actual: T, expected: T,
        failures: inout [String]
    ) {
        if actual != expected {
            let msg = "  ✗ \(label) — got \(actual), expected \(expected)"
            print(msg); failures.append(msg)
        }
    }
}
#endif

/// This policy applies to proposed memories, not to the user's messages or
/// tasks. Casual disclosures must not create a durable sensitive profile.
enum NovaMemoryPrivacy {
    private static func has(_ pattern: String, _ text: String) -> Bool {
        AboutMe.fold(text).range(of: pattern, options: .regularExpression) != nil
    }

    /// Igual que en el servidor. Una alergia no está: lo que se puede comer sirve para proponer.
    static func isSensitive(_ text: String) -> Bool {
        has(#"\b(?:salud|diagnostic\w*|enfermedad\w*|cancer|diabet\w*|asma|asmatic\w*|epilep\w*|hipertens\w*|tdah|autis\w*|vih|embaraz\w*|medicaci\w*|medicament\w*|pastillas?|remedios?|insulina|antidepresiv\w*|psicolog\w*|psiquiatr\w*|terapeutas?|terapia|depresi\w*|ansiedad|sexual\w*|orientacion|religio\w*|catolic\w*|musulman\w*|judi[ao]s?|politic\w*|sueldo|salario|deudas?|credito|prestamo|hipoteca|cuenta bancaria|rut|pasaporte|documento de identidad)\b"#, text)
            || tellsAnAmount(text) || isSecret(text)
    }

    /// «Gano 900 mil», «debo 3 millones», «te pagan 2.5M». Las cantidades en palabras se miran una por
    /// una: en iOS 17 la expresión dejaba pasar los millones (visto el 23-12-2026).
    private static func tellsAnAmount(_ text: String) -> Bool {
        if has(#"\b(?:gan[oa]s?|deb[oe]s?|me pagan|te pagan)\b[^.\n]{0,20}\d[\d.]{2,}"#, text) { return true }
        let words = AboutMe.fold(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return words.indices.contains { index in
            guard ["gano", "gana", "ganas", "debo", "debe", "debes", "pagan"].contains(words[index]) else { return false }
            // «900mil» y «3m» van pegados al número.
            return words[(index + 1)...].prefix(6).contains { word in
                let unit = String(word.drop { $0.isNumber })
                return ["mil", "millon", "millones", "lucas", "palos"].contains(unit) || (unit != word && ["k", "m", "mm"].contains(unit))
            }
        }
    }

    /// Una clave o el número de una tarjeta: no se guardan nunca.
    private static func isSecret(_ text: String) -> Bool {
        has(#"\b(?:contrasenas?|password|pin|cvv|token|tarjeta de credito)\b|\bclaves? (?:privada|secreta)\b|\bclaves?\b[^.\n]{0,30}\d{3,}|(?:\d[ -]?){13,19}"#, text)
    }

    /// Lo que estudia o en qué trabaja no es delicado: «Estudias psicología», «trabajas en salud».
    /// Sin esto, Focus preguntaba a qué se dedica y no podía recordar la respuesta.
    static func isSensitive(key: String, value: String) -> Bool {
        // «Universidad Católica (equipo)» es fútbol: elegido para seguirlo, no cuenta nada delicado de ella.
        if FollowedTopics.isTopic(key: key), FollowedTopics.read(value).kind != .otro { return isSecret(value) }
        if FocusMode.isMode(key: key) || SessionAsk.isSession(key: key) || PlaceAsk.isPlace(key: key) || LateAsk.isLate(key: key) { return isSecret(value) }
        // «Búscame un psicólogo en Ñuñoa»: lo pidió ella y se queda en su lista. Una clave no viaja nunca.
        if Errands.isErrand(key: key) { return isSecret(value) }
        guard AboutTopic.named(in: key) == .ocupacion, has(#"^(?:estudias|trabajas|eres)\b"#, value) else { return isSensitive(key + " " + value) }
        return isSensitive(AboutMe.fold(value).replacingOccurrences(of: #"\b(?:salud|psicolog\w*|psiquiatr\w*|terapeutas?|terapia|politic\w*|religio\w*|medicament\w*|credito)\b"#, with: "", options: .regularExpression))
    }

    static func canRemember(_ text: String, userText: String) -> Bool { canRemember(key: "", value: text, userText: userText) }

    static func canRemember(key: String, value: String, userText: String) -> Bool {
        // Authentication/payment secrets never belong in conversational memory.
        if isSecret(key + " " + value) { return false }
        guard isSensitive(key: key, value: value) else { return true }
        return userText.range(of: #"(?i)^\s*(?:quiero que (?:recuerdes|guardes)|recuerda que|guarda (?:en tu memoria|que)|memoriza)\b"#,
                              options: .regularExpression) != nil
    }
}
