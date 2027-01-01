import UIKit

/// Las otras apps que Focus abre con algo ya puesto: un destino, un mensaje, una llamada. Pregunta al iPhone cuáles están; no lee nada de ellas.
@MainActor
final class OutsideApps: ObservableObject {
    static let shared = OutsideApps()

    /// Lo último que se abrió, en las pruebas: en el simulador no están esas apps.
    @Published private(set) var opened: String?
    private var known: [String: Bool] = [:]

    private init() {
        // Mientras Focus está en pantalla no se instala nada: basta con mirar de nuevo al volver.
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { OutsideApps.shared.known = [:] }
        }
    }

    func has(_ scheme: String) -> Bool {
        #if DEBUG
        if let preview = Self.preview { return preview.contains(scheme) }
        #endif
        if let answer = known[scheme] { return answer }
        let answer = URL(string: "\(scheme)://").map(UIApplication.shared.canOpenURL) ?? false
        known[scheme] = answer
        return answer
    }

    /// Las que sirven para llegar, en el orden en que se ofrecen. Mapas va al final: está en todos los iPhone.
    var routes: [RouteApp] { RouteApp.allCases.filter { $0.scheme.map(has) ?? false } + [.maps] }

    /// `false`: el iPhone no la pudo abrir.
    @discardableResult
    func open(_ url: URL) async -> Bool {
        #if DEBUG
        if Self.preview != nil {
            opened = url.absoluteString
            return true
        }
        #endif
        // Recién abierta desde un aviso, el iPhone todavía no la deja abrir otra.
        for _ in 0..<30 where UIApplication.shared.applicationState != .active { try? await Task.sleep(for: .milliseconds(100)) }
        return await UIApplication.shared.open(url)
    }

    #if DEBUG
    /// QA (`--ui-testing --outside-apps=waze,uber`): como si estuvieran esas, y ninguna otra. No abre nada: queda en `opened`.
    static var preview: Set<String>? = {
        let args = CommandLine.arguments, flag = "--outside-apps="
        guard args.contains("--ui-testing"), let value = args.first(where: { $0.hasPrefix(flag) })?.dropFirst(flag.count) else { return nil }
        return Set(value.split(separator: ",").map(String.init))
    }()
    #endif
}
