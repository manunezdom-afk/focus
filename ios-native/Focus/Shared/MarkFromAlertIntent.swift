import ActivityKit
import AppIntents
import Foundation

// Este archivo se compila en la app y en la extensión de widgets: la tarjeta dibuja el botón y la app lo atiende.

/// «Ya las regué», en la tarjeta de un aviso. Lo marca sin abrir Focus; la tarjeta lo dice un momento y se va.
struct MarkFromAlertIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Marcar como hecho"
    static let isDiscoverable: Bool = false
    @Parameter(title: "Qué") var id: String
    @Parameter(title: "Cuenta") var owner: String
    @Parameter(title: "Es una tarea") var isTask: Bool

    init() {}
    init(id: UUID, owner: String, isTask: Bool) {
        (self.id, self.owner, self.isTask) = (id.uuidString, owner, isTask)
    }

    func perform() async throws -> some IntentResult {
        #if !FOCUS_WIDGET_EXTENSION
        if let id = UUID(uuidString: id) { await AlertCards.mark(id, owner: owner, isTask: isTask) }
        #endif
        return .result()
    }
}
