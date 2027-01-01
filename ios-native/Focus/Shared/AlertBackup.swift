import Foundation
import UserNotifications

// Este archivo se compila en la app y en la extensión de widgets.

/// El aviso del iPhone que espera detrás de una tarjeta, para un poco después de su hora. Ninguno puede perderse: lo retira la tarjeta al
/// dibujarse, así que si el iPhone no la dibuja, o la deja en blanco, suena ese.
enum AlertBackup {
    static let delay: TimeInterval = 90
    /// A qué hora llega la tarjeta que respalda.
    static let key = "card"

    static func date(of request: UNNotificationRequest) -> Date? { (request.content.userInfo[key] as? Double).map(Date.init(timeIntervalSince1970:)) }

    /// El que se repite vuelve a su hora: el de hoy ya llegó como tarjeta.
    static func restored(_ request: UNNotificationRequest) -> UNNotificationRequest? {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent, let trigger = request.trigger as? UNCalendarNotificationTrigger, trigger.repeats,
              content.userInfo.removeValue(forKey: key) != nil, let beat = moved(trigger.dateComponents, by: -delay) else { return nil }
        // El archivo del dibujo era del que se quita.
        content.attachments = []
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: beat, repeats: true))
    }

    /// Solo dentro del mismo día: pasada la medianoche serían otro día de la semana y otro día del mes.
    static func moved(_ beat: DateComponents, by seconds: TimeInterval) -> DateComponents? {
        guard let hour = beat.hour, let minute = beat.minute else { return nil }
        let total = hour * 3600 + minute * 60 + (beat.second ?? 0) + Int(seconds)
        guard (0..<86_400).contains(total) else { return nil }
        var result = beat
        (result.hour, result.minute, result.second) = (total / 3600, total / 60 % 60, total % 60)
        return result
    }

    /// Su tarjeta ya se ve. El que se repite solo queda para mañana. `false`: no estaba esperando.
    @discardableResult
    static func withdraw(_ id: String, of date: Date) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard let request = await center.pendingNotificationRequests().first(where: { $0.identifier == id }),
              let at = self.date(of: request), abs(at.timeIntervalSince(date)) < 1 else { return false }
        if let again = restored(request) { AlertPicture.put([again]) } else { center.removePendingNotificationRequests(withIdentifiers: [id]) }
        return true
    }
}

/// Las tarjetas que el iPhone de verdad dibujó. iOS no dice cuándo deja una en blanco, y pasa: después de actualizar una app, algunos
/// iPhone no encuentran con qué dibujarlas hasta que se reinician. Por eso las anota la extensión, que es la que las dibuja, y nadie
/// más: la app solo lee, porque dos procesos que escriben la misma lista se borran lo del otro. Junto a cada una queda si ella misma
/// retiró el respaldo: es lo que se mira cuando un aviso llegó dos veces.
enum DrawnCards {
    private static let key = "focus.cards.drawn"
    /// Pueden llegar varias al mismo segundo: perder una marca haría creer que quedó en blanco.
    private static let turn = NSLock()
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "" }

    /// La extensión terminó de dibujarla. Después y no antes: si se cayera al hacerlo, no quedaría anotada.
    static func drew(_ id: String, alert: DayActivityAttributes.Alert?) {
        DispatchQueue.main.async {
            add(id)
            // Si la dibuja antes de su hora, todavía no llegó.
            guard let alert, alert.at.timeIntervalSinceNow < 5 else { return }
            Task { @MainActor in if await AlertBackup.withdraw(alert.request, of: alert.at) { add(id + "|respaldo retirado") } }
        }
    }

    static func add(_ id: String, build: String = build, in defaults: UserDefaults? = WidgetBridge.defaults) {
        turn.lock()
        defer { turn.unlock() }
        let known = defaults?.stringArray(forKey: key) ?? [], new = "\(build)|\(id)"
        // Una build nueva la dibuja otra vez: lo que pudo la anterior no cuenta.
        if !known.contains(new) { defaults?.set(Array((known + [new]).suffix(40)), forKey: key) }
    }

    static func has(_ id: String, build: String = build, in defaults: UserDefaults? = WidgetBridge.defaults) -> Bool {
        defaults?.stringArray(forKey: key)?.contains("\(build)|\(id)") == true
    }

    /// Espera a que aparezca dibujada. `while`: hasta cuándo tiene sentido esperar.
    @MainActor
    static func waits(for id: String, seconds: TimeInterval, while stands: () -> Bool = { true }) async -> Bool {
        let limit = Date().addingTimeInterval(seconds)
        while !has(id) {
            guard Date() < limit, stands() else { return false }
            try? await Task.sleep(for: .milliseconds(150))
        }
        return true
    }
}
