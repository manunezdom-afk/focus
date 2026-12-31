import Foundation

enum NovaRole: String, Codable, Hashable {
    case user
    case nova
}

struct NovaMessage: Identifiable, Codable, Hashable {
    let id: UUID
    var role: NovaRole
    var content: String
    var timestamp: Date
    var actionLabels: [String]
    /// Un aviso de que el mensaje de arriba no se pudo procesar. `nil` en lo demás.
    var failed: Bool?
    /// La página de donde salió lo que Focus cuenta, si lo averiguó en internet.
    var source: WebSource?
    /// Lo que Focus hizo, en una frase: «Focus te lo agendó». Nada si no guardó nada.
    var done: String?
    /// Con lo guardado viene algo que hay que leer: lo que faltó, o un aviso que no va a sonar.
    var mustBeRead: Bool?

    init(
        id: UUID = UUID(),
        role: NovaRole,
        content: String,
        timestamp: Date = Date(),
        actionLabels: [String] = [],
        failed: Bool? = nil,
        source: WebSource? = nil,
        done: String? = nil,
        mustBeRead: Bool? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.actionLabels = actionLabels
        self.failed = failed
        self.source = source
        self.done = done
        self.mustBeRead = mustBeRead
    }
}

extension NovaMessage {
    /// Lo que acompaña al recibo. Cada elemento ya se ve en la lista de guardados.
    var textBesideReceipt: String {
        guard !actionLabels.isEmpty else { return content }
        return content.components(separatedBy: "\n").filter { !$0.hasPrefix("• ") }.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Se lee de una mirada y se va solo: lo que quedó guardado, o una respuesta corta (pedidos del dueño, 30 y 31-12-2026). Se queda lo
    /// que espera una respuesta, lo que sigue en la conversación y lo que hay que leer sí o sí.
    var isBrief: Bool {
        guard role == .nova, failed != true, mustBeRead != true else { return false }
        return !actionLabels.isEmpty || !asksSomething && content.count <= Self.atAGlance && content.split(whereSeparator: \.isNewline).count <= 2
    }

    /// Lo que cabe entero en la tarjeta.
    private static let atAGlance = 150

    /// Pregunta u ofrece algo. Lo que va entre «» lo escribió la persona: «Llamar a Ana?» no es una pregunta de Focus.
    var asksSomething: Bool { content.replacingOccurrences(of: "«[^»]*»", with: "", options: .regularExpression).contains("?") }

    /// Lo guardado, entre dos y tres segundos; una respuesta, unos cuatro, y un poco más si pasa de dos renglones.
    var secondsOnScreen: Double {
        guard actionLabels.isEmpty else { return (actionLabels + [receiptNotes ?? ""]).joined().count > 45 ? 3 : 2.5 }
        return 4 + Double(max(0, content.count - 80)) * 0.045
    }

    /// El encabezado de lo guardado. Los recibos de antes de la build 126 no lo traen.
    var savedTitle: String { done ?? (actionLabels.count == 1 ? "Guardado en Focus" : "Guardados en Focus") }

    /// Lo que ya existía o quedó fuera: va en párrafos aparte, después del recibo.
    var receiptNotes: String? {
        guard !actionLabels.isEmpty else { return nil }
        let notes = content.components(separatedBy: "\n\n").dropFirst().joined(separator: "\n")
        return notes.isEmpty ? nil : notes
    }
}
