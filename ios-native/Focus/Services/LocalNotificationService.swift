import Foundation
import UserNotifications
import Combine

extension Notification.Name {
    /// Disparado cuando el usuario toca una notificación local de Focus
    /// (recordatorio puntual o aviso de evento). `userInfo["eventId"]`
    /// contiene el UUID del evento como String. La UI escucha esto para
    /// saltar a la tab Mi Día.
    static let focusNotificationDelivered = Notification.Name("focus.notification.delivered")
    static let focusReminderTapped = Notification.Name("focus.reminder.tapped")
}

/// Local notification queue for explicit event reminders and optional Hilante
/// suggestions. Both work from the device's snapshot, including while offline.
@MainActor
final class LocalNotificationService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {

    static let shared = LocalNotificationService()
    private struct QueueSnapshot {
        let revision = UUID()
        let owner: String
        let events: [FocusEvent]
        let advice: [ProactiveAdvice]
    }
    private var latest: QueueSnapshot?
    private var syncing = false
    private var revision = UUID()

    struct AdviceTap: Equatable {
        let destination: ProactiveAdvice.Destination
        let taskID: UUID?
        let expiresAt: Date
        let owner: String
    }
    @Published var pendingAdviceTap: AdviceTap?


    private override init() {
        super.init()
        // Registramos self como delegate ANTES de que llegue ninguna
        // notificación. Sin delegate, iOS suprime el banner cuando la app
        // está en foreground — el usuario crearía un recordatorio, lo
        // dejaría arriba y la notif nunca se vería.
        //
        // El delegate se accede vía singleton: al primer touch de
        // `LocalNotificationService.shared` (boot bootstrap, Ajustes,
        // addEvent), iOS recibe el binding.
        UNUserNotificationCenter.current().delegate = self
    }

    // MARK: - Identifier convention

    /// Prefijo para identificar notificaciones de recordatorios de eventos.
    /// Permite cancelarlas en grupo si fuera necesario y distinguirlas de
    /// futuras notificaciones (resumen diario, etc.) que usen otros prefijos.
    private static let eventReminderPrefix = "focus-reminder-event-"

    static func identifier(for eventId: UUID) -> String {
        eventReminderPrefix + eventId.uuidString
    }

    // MARK: - Authorization

    /// Pide permiso al usuario (alert/badge/sound). Si ya está autorizado,
    /// devuelve `.authorized` inmediato sin mostrar prompt.
    ///
    /// `provisional: false` — pedimos permiso explícito porque queremos
    /// que la notificación realmente alerte al usuario (no entrega
    /// silenciosa). Si el usuario rechaza, `currentStatus()` devolverá
    /// `.denied` y el caller mostrará un mensaje.
    @discardableResult
    func requestAuthorization() async -> UNAuthorizationStatus {
        let center = UNUserNotificationCenter.current()
        let current = await center.notificationSettings().authorizationStatus
        // Si ya hay decisión, respetamos. iOS no muestra prompt dos veces.
        if current != .notDetermined {
            return current
        }
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
            if granted {
                // Recién concedido → aprovechar para pedir el device token
                // de APNs (push remotas). Sin esto, el token solo se pedía
                // en el próximo relanzamiento de la app.
                await PushRegistrationService.shared.registerIfAuthorized()
            }
            return granted ? .authorized : .denied
        } catch {
            // El request falló por una razón rara (raro). Tratamos como denied.
            return .denied
        }
    }

    /// Estado actual del permiso. No bloquea ni dispara prompt.
    func currentStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    // MARK: - Scheduling

    private func reminderRequest(for event: FocusEvent, at fireDate: Date) -> UNNotificationRequest {
        let title = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayTitle = title.isEmpty ? "Focus" : title
        let content = UNMutableNotificationContent()
        let offset = Int(round(event.startTime.timeIntervalSince(fireDate) / 60))
        let note = event.reminderOffsets?.firstIndex(of: offset).flatMap { event.reminderNote(at: $0) }
        let when = subtitle(forFireDate: fireDate, eventStart: event.startTime)
        if let note, !note.isEmpty {
            content.title = note
            content.subtitle = "\(displayTitle) — \(when)"
        } else {
            content.title = displayTitle
            content.subtitle = when
        }
        content.body = event.location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        content.sound = .default
        content.userInfo = ["eventId": event.id.uuidString]
        let id = Self.identifier(for: event.id) + "-" + String(Int(fireDate.timeIntervalSince1970))
        return UNNotificationRequest(identifier: id, content: content, trigger: Self.trigger(at: fireDate))
    }

    private static func trigger(at date: Date) -> UNCalendarNotificationTrigger {
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second, .timeZone], from: date)
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }

    struct PlannedReminder: Equatable {
        let eventID: UUID
        let fireDate: Date
    }

    /// iOS keeps a finite pending queue. Select the nearest reminders globally,
    /// rather than allowing a distant recurrence to occupy all available slots.
    static func plannedWindow(events: [FocusEvent], now: Date, capacity: Int = 64) -> [PlannedReminder] {
        let candidates = events.filter { $0.status != .done && $0.status != .cancelled }
            .flatMap { event in
                plannedFireDates(for: event, now: now).map { PlannedReminder(eventID: event.id, fireDate: $0) }
            }
            .sorted {
                if $0.fireDate != $1.fireDate { return $0.fireDate < $1.fireDate }
                return $0.eventID.uuidString < $1.eventID.uuidString
            }
        return Array(candidates.prefix(max(0, min(64, capacity))))
    }

    /// One writer owns the device queue. If another edit arrives during an
    /// await, drain the newest account snapshot before this writer exits.
    func synchronizeReminders(for events: [FocusEvent], advice: [ProactiveAdvice] = []) async {
        let snapshot = QueueSnapshot(owner: FocusLocalStore.scopedStorageKey(for: "advice"), events: events, advice: advice)
        revision = snapshot.revision
        latest = snapshot
        guard !syncing else { return }
        syncing = true
        defer { syncing = false }
        while let next = latest {
            latest = nil
            await reconcile(next)
        }
    }

    private func current(_ snapshot: QueueSnapshot) -> Bool {
        snapshot.revision == revision && snapshot.owner == FocusLocalStore.scopedStorageKey(for: "advice")
    }

    private func reconcile(_ snapshot: QueueSnapshot) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        guard current(snapshot) else { return }
        let ours = pending.filter {
            $0.identifier.hasPrefix(Self.eventReminderPrefix) || $0.identifier.hasPrefix(ProactiveAdvice.identifierPrefix)
        }
        let now = Date()
        let available = max(0, 64 - (pending.count - ours.count))
        let window = Self.plannedWindow(events: snapshot.events, now: now, capacity: available)
        let byID = Dictionary(snapshot.events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var desired = window.compactMap { slot in
            byID[slot.eventID].map { reminderRequest(for: $0, at: slot.fireDate) }
        }
        // Persist scheduled times per account. Clearing a delivered notification
        // while Focus is closed must not release that day's allowance again.
        let bookings = FocusLocalStore.load([String: Date].self, forKey: .adviceBookings) ?? [:]
        let tips = Self.availableAdvice(snapshot.advice, bookings: bookings, now: now, capacity: available - desired.count)
        var reserved = bookings.filter { $0.value <= now && now.timeIntervalSince($0.value) < 2 * 86_400 }
        for tip in tips { reserved[tip.id] = tip.fireDate }
        if bookings == reserved || FocusLocalStore.saveSync(reserved, forKey: .adviceBookings) {
            desired.append(contentsOf: tips.map { Self.adviceRequest($0, owner: snapshot.owner) })
        }

        let changes = Self.queueChanges(pending: ours, desired: desired)
        if !changes.remove.isEmpty { center.removePendingNotificationRequests(withIdentifiers: changes.remove) }
        // Manual reminders are first. A task edit never removes an unchanged
        // imminent reminder, including a request with the older identifier format.
        for request in changes.add {
            guard current(snapshot) else { return }
            guard let trigger = request.trigger as? UNCalendarNotificationTrigger, trigger.nextTriggerDate() != nil else { continue }
            do { try await center.add(request) }
            catch {
                if current(snapshot), request.identifier.hasPrefix(ProactiveAdvice.identifierPrefix) {
                    reserved.removeValue(forKey: request.identifier)
                    FocusLocalStore.saveSync(reserved, forKey: .adviceBookings)
                }
                debugLog("[LocalNotificationService] scheduling failed")
            }
        }
        let delivered = await center.deliveredNotifications()
        guard current(snapshot) else { return }
        // Once Focus is open the user sees the latest agenda. Remove old lock-screen tips.
        let old = delivered.map { $0.request.identifier }.filter { $0.hasPrefix(ProactiveAdvice.identifierPrefix) }
        if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }
    }

    static func queueChanges(pending: [UNNotificationRequest], desired: [UNNotificationRequest])
        -> (remove: [String], add: [UNNotificationRequest]) {
        var remaining = pending
        var add: [UNNotificationRequest] = []
        for wanted in desired {
            if let index = remaining.firstIndex(where: { existing in
                // Previous builds used a revision suffix per reminder. Compare
                // the payload and delivery time to retain a matching old request.
                let sameEvent = wanted.identifier.hasPrefix(eventReminderPrefix) && existing.identifier.hasPrefix(eventReminderPrefix)
                guard wanted.identifier == existing.identifier || sameEvent else { return false }
                return existing.content.title == wanted.content.title && existing.content.body == wanted.content.body &&
                    existing.content.subtitle == wanted.content.subtitle &&
                    (existing.content.userInfo as NSDictionary).isEqual(wanted.content.userInfo as NSDictionary) &&
                    (existing.trigger as? UNCalendarNotificationTrigger)?.dateComponents == (wanted.trigger as? UNCalendarNotificationTrigger)?.dateComponents
            }) {
                remaining.remove(at: index)
            } else {
                add.append(wanted)
            }
        }
        return (remaining.map(\.identifier), add)
    }

    static func availableAdvice(_ tips: [ProactiveAdvice], bookings: [String: Date], now: Date,
                                capacity: Int) -> [ProactiveAdvice] {
        var seen = Set<String>()
        return Array(tips.sorted { $0.fireDate < $1.fireDate }.filter { tip in
            tip.fireDate > now && tip.expiresAt > tip.fireDate &&
                bookings[tip.id].map { $0 > now } != false && seen.insert(tip.id).inserted
        }.prefix(max(0, capacity)))
    }

    static func adviceRequest(_ tip: ProactiveAdvice, owner: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = tip.title
        content.body = tip.body
        content.interruptionLevel = .passive
        content.threadIdentifier = "focus-hilante-advice"
        var info: [String: Any] = ["dayID": tip.id, "owner": owner, "destination": tip.destination.rawValue,
                                   "fire": tip.fireDate.timeIntervalSince1970, "expiry": tip.expiresAt.timeIntervalSince1970]
        if let task = tip.taskID { info["task"] = task.uuidString }
        content.userInfo = info
        return UNNotificationRequest(identifier: tip.id, content: content, trigger: trigger(at: tip.fireDate))
    }

    /// Calcula las fechas reales en las que se van a disparar las notifs
    /// del evento. Aplica los offsets pidiendo `startTime - offset minutos`.
    /// Filtra las que quedaron en el pasado (ej. usuario crea evento para
    /// dentro de 3 min con offset de 10 min → la notif ya pasó, no la
    /// programamos pero sí seguimos con el resto).
    /// Pure planning boundary: tests can verify delivery dates without asking
    /// for permission or enqueuing a system notification.
    static func plannedFireDates(for event: FocusEvent, now: Date) -> [Date] {
        guard event.startTime > now else { return [] }
        let offsets = event.reminderOffsets ?? []
        if offsets.isEmpty { return event.isReminder == true ? [event.startTime] : [] }
        return Set(offsets.filter { $0 >= 0 })
            .map { event.startTime.addingTimeInterval(-Double($0) * 60) }
            .filter { $0 > now }
            .sorted()
    }

    /// Genera el subtitle según la relación entre el fireDate y el startTime
    /// del evento. Si la diferencia es ≥ 1 min, decimos "En N min".
    /// Si es 0 (o casi), decimos "Empieza a las HH:MM".
    private func subtitle(forFireDate fireDate: Date, eventStart: Date) -> String {
        let deltaMinutes = Int(round(eventStart.timeIntervalSince(fireDate) / 60))
        if deltaMinutes >= 1 {
            if deltaMinutes >= 60 && deltaMinutes % 60 == 0 {
                let h = deltaMinutes / 60
                return h == 1 ? "En 1 hora" : "En \(h) horas"
            }
            return deltaMinutes == 1 ? "En 1 min" : "En \(deltaMinutes) min"
        }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "es_CL")
        fmt.dateFormat = "HH:mm"
        return "Empieza a las \(fmt.string(from: eventStart))"
    }

    // MARK: - Debug

    /// Devuelve count de notificaciones pendientes propias. Solo para
    /// debugging interno o sección Ajustes "estado". No expone contenido.
    func pendingReminderCount() async -> Int {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        return pending.filter { $0.identifier.hasPrefix(Self.eventReminderPrefix) }.count
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Llamado por iOS cuando una notif está por entregarse y la app está
    /// en FOREGROUND. Sin esto, iOS suprime el banner — el usuario nunca
    /// vería la notificación si justo tiene la app abierta.
    ///
    /// Configuración V1: mostramos `banner` (alerta arriba), `sound`
    /// (default) y agregamos a la `list` del Notification Center. No
    /// usamos `badge` para no llenar el icon de la app con un número
    /// que el usuario no podría limpiar fácilmente.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let isAdvice = notification.request.identifier.hasPrefix(ProactiveAdvice.identifierPrefix)
        completionHandler(isAdvice ? [.list] : [.banner, .sound, .list])
        // Let a foreground tip remain in Notification Center until the next edit
        // or activation. Explicit reminders should refill the finite queue.
        if !isAdvice {
            Task { @MainActor in
                NotificationCenter.default.post(name: .focusNotificationDelivered, object: nil)
            }
        }
    }

    /// Llamado por iOS cuando el usuario interactúa con la notificación
    /// (tap o swipe-to-open). Posteamos un `Notification.Name` interno
    /// para que `MainTabView` salte a Mi Día — ahí están los eventos del
    /// día y es la pantalla natural para confirmar que vio el aviso.
    ///
    /// Privacy: solo pasamos el `eventId` por userInfo, sin contenido
    /// del recordatorio. El listener decide qué hacer.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // Solo respondemos al action default (tap del banner). Dismiss
        // y otras acciones del system no deberían navegar.
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else {
            completionHandler()
            return
        }
        let info = response.notification.request.content.userInfo
        if response.notification.request.identifier.hasPrefix(ProactiveAdvice.identifierPrefix) {
            if let value = info["destination"] as? String, let destination = ProactiveAdvice.Destination(rawValue: value),
               let expiry = info["expiry"] as? Double, let owner = info["owner"] as? String {
                let tap = AdviceTap(destination: destination, taskID: (info["task"] as? String).flatMap(UUID.init(uuidString:)),
                                    expiresAt: Date(timeIntervalSince1970: expiry), owner: owner)
                Task { @MainActor in self.pendingAdviceTap = tap }
            }
            completionHandler()
            return
        }
        let eventIdString = response.notification.request.content.userInfo["eventId"] as? String
        // Transfer only a Sendable identifier; construct the Foundation payload
        // on the main queue where the UI consumes it.
        DispatchQueue.main.async {
            var payload: [AnyHashable: Any] = [:]
            if let eventIdString { payload["eventId"] = eventIdString }
            NotificationCenter.default.post(
                name: .focusReminderTapped,
                object: nil,
                userInfo: payload
            )
        }
        completionHandler()
    }
}
