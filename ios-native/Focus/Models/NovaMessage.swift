import Foundation

enum NovaRole: String, Codable, Hashable {
    case user
    case nova
}

/// Un mensaje para otra persona, ya escrito: queda a un toque de mandarse.
struct Letter: Codable, Hashable {
    /// «Paula», «mi mamá». `nil`: no dijo para quién.
    var to: String?
    let text: String

    /// «Mensaje para tu mamá».
    var title: String {
        guard let to, !to.isEmpty else { return "Mensaje listo" }
        return "Mensaje para \(Reach(way: .write, who: to).name)"
    }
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
    /// Lo que escribió para otra persona.
    var letter: Letter?

    init(
        id: UUID = UUID(),
        role: NovaRole,
        content: String,
        timestamp: Date = Date(),
        actionLabels: [String] = [],
        failed: Bool? = nil,
        source: WebSource? = nil,
        done: String? = nil,
        mustBeRead: Bool? = nil,
        letter: Letter? = nil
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
        self.letter = letter
    }
}

extension NovaMessage {
    /// Como lo lee el asistente: lo que escribió para otra persona no es algo que le dijo a esta.
    var said: String {
        guard let letter else { return content }
        return "Te escribí este mensaje\(letter.to.map { " para \($0)" } ?? ""): «\(letter.text)»"
    }

    /// Lo que acompaña al recibo. Cada elemento ya se ve en la lista de guardados.
    var textBesideReceipt: String {
        guard !actionLabels.isEmpty else { return content }
        return content.components(separatedBy: "\n").filter { !$0.hasPrefix("• ") }.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Se lee de una mirada y se va solo: lo que quedó guardado, o una respuesta corta (pedidos del dueño, 30 y 31-12-2026). Se queda lo
    /// que espera una respuesta, lo que sigue en la conversación y lo que hay que leer sí o sí.
    var isBrief: Bool {
        // Un mensaje para otra persona se queda hasta que lo mande.
        guard role == .nova, failed != true, mustBeRead != true, letter == nil else { return false }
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
