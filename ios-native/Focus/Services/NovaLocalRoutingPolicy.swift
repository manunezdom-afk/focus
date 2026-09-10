import Foundation

/// Conversational policy: every valid new message is interpreted by OpenAI.
/// Legacy grammar helpers below are not a transport or execution fallback.
enum NovaLocalRoutingPolicy {
    enum Route: String { case localParser = "local_parser", remoteAI = "remote_ai" }
    struct Decision {
        let route: Route
        let reason: String
        var permitsLocalMutation: Bool { route == .localParser }
    }

    static func decide(_ message: String, hasPendingClarification: Bool = false) -> Decision {
        Decision(route: .remoteAI, reason: "openai_required")
    }

    /// A single affirmative commitment with a concrete clock time. Keep names and
    /// places in the title; uncertain scope/references stay on the semantic route.
    static func scheduledCommitmentTitle(_ message: String) -> String? {
        let original = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let folded = original.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_CL"))
        let excluded = #"[?¿!¡;\n]|\b(?:si|no|quizas|tal vez|podria|deberia|puede|puedo|cuando|antes|despues|pero|o|y|eso|ahi|alli|entonces|pa|donde|acuerdame|recuerdame|avisame)\b"#
        guard folded.range(of: excluded, options: .regularExpression) == nil else { return nil }
        let clock = #"\ba las?\s+(?:[01]?\d|2[0-3])(?::[0-5]\d)?(?:\s*(?:am|pm|de la mañana|de la manana|de la tarde|de la noche))?\b"#
        guard let expression = try? NSRegularExpression(pattern: clock, options: .caseInsensitive),
              expression.numberOfMatches(in: original, range: NSRange(original.startIndex..., in: original)) == 1 else { return nil }
        var action = original.replacingOccurrences(of: clock, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespaces)
        // Only standalone day markers, never a destination/person embedded in the action.
        action = action.replacingOccurrences(of: #"(?i)^(?:hoy|mañana|manana|pasado mañana|pasado manana)\s+|\s+(?:hoy|mañana|manana|pasado mañana|pasado manana)$"#,
                                             with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        let obligation = #"(?i)^(?:tengo que|debo|necesito)\s+((?:salir|irme|ir|estar|llegar|volver|asistir|pasar|recoger|buscar|llamar|entregar|pagar|comprar)(?:\s+[\p{L} '-]+)?)$"#
        let firstPerson = #"(?i)^(salgo|me voy|voy|llego|vuelvo|paso)(?:\s+([\p{L} '-]+))?$"#
        var title: String
        if let regex = try? NSRegularExpression(pattern: obligation),
           let match = regex.firstMatch(in: action, range: NSRange(action.startIndex..., in: action)),
           let range = Range(match.range(at: 1), in: action) {
            title = String(action[range])
        } else if let regex = try? NSRegularExpression(pattern: firstPerson),
                  let match = regex.firstMatch(in: action, range: NSRange(action.startIndex..., in: action)),
                  let verbRange = Range(match.range(at: 1), in: action) {
            let verb = String(action[verbRange]).lowercased()
            let infinitives = ["salgo": "salir", "me voy": "irme", "voy": "ir", "llego": "llegar", "vuelvo": "volver", "paso": "pasar"]
            title = infinitives[verb] ?? verb
            if let objectRange = Range(match.range(at: 2), in: action) { title += " " + action[objectRange] }
        } else { return nil }
        if title.lowercased() == "irme" { title = "salir" }
        guard title.count <= 90 else { return nil }
        return title.prefix(1).uppercased() + title.dropFirst()
    }

}

/// Debug evidence is structural: never prompts, titles, people or credentials.
/// Synthetic tests retain their explicit before/after fixtures independently.
enum NovaRouteTrace {
    static func selected(_ decision: NovaLocalRoutingPolicy.Decision) {
        #if DEBUG
        print("[NovaRoute] route=\(decision.route.rawValue) reason=\(decision.reason)")
        #endif
    }
    static func normalized(beforeTitle: String, afterTitle: String, beforeSubtitle: String?, afterSubtitle: String?) {
        #if DEBUG
        print("[NovaNormalization] titleChanged=\(beforeTitle != afterTitle) subtitleBefore=\(!(beforeSubtitle?.isEmpty ?? true)) subtitleAfter=\(!(afterSubtitle?.isEmpty ?? true))")
        #endif
    }
}
