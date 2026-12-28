import Foundation
import EventKit
import CryptoKit
import UIKit

/// Lector del calendario del sistema (EventKit). **READ-ONLY por diseño**:
/// Focus muestra los eventos del iPhone (iCloud, Google, Outlook — cualquier
/// cuenta configurada en Ajustes de iOS) dentro de Mi Día y Calendario y nunca
/// escribe en ellos. Si la persona cambia uno en Focus, pasa a ser un evento de
/// Focus (`FocusDataStore.updateEvent`) y el original deja de mostrarse aquí.
/// Lo único que Focus escribe en un calendario son sus propias copias, y lo hace
/// `CalendarCopier`.
///
/// Contrato de seguridad con el sync: `SupabaseSyncService` lee
/// `store.events`; los eventos del sistema viven en `store.systemEvents` —
/// arrays separados a propósito para que el sync jamás pueda subir a la nube
/// un evento que no es de Focus. El merge ocurre solo en la capa de lectura
/// (`eventsFor(date:)`).
@MainActor
final class SystemCalendarService {

    static let shared = SystemCalendarService()

    private let eventStore = EKEventStore()

    /// Callback cuando el calendario del sistema cambia por fuera (el
    /// usuario editó algo en la app Calendario, llegó un invite, etc.).
    /// Lo setea FocusDataStore para re-fetchear.
    var onStoreChanged: (() -> Void)?

    private init() {
        // EKEventStoreChanged dispara con CUALQUIER cambio del calendario
        // del sistema mientras la app está viva.
        NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: eventStore,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.onStoreChanged?() }
        }
    }

    var authorizationStatus: EKAuthorizationStatus {
        EKEventStore.authorizationStatus(for: .event)
    }

    var isAuthorized: Bool {
        authorizationStatus == .fullAccess
    }

    var isDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    /// Pide acceso completo a eventos (iOS 17+). Devuelve true si quedó
    /// autorizado. El texto del prompt sale de
    /// `NSCalendarsFullAccessUsageDescription` en Info.plist.
    func requestAccess() async -> Bool {
        do {
            return try await eventStore.requestFullAccessToEvents()
        } catch {
            debugLog("[SystemCalendar] requestFullAccessToEvents falló: \(error)")
            return false
        }
    }

    /// Eventos del sistema en la ventana [start, end), mapeados a
    /// `FocusEvent` con `source: .apple`. Van aparte los que duran todo el día: el
    /// timeline de Focus es horario, y un bloque 00:00–24:00 lo taparía entero.
    /// No salen los calendarios de cumpleaños (ruido que iOS ya muestra a su
    /// manera), lo cancelado ni las invitaciones que la persona rechazó.
    ///
    /// `owner`: la cuenta abierta. Un evento que se cambia en Focus conserva su
    /// id, y en la nube ese id no puede repetirse entre dos cuentas.
    /// `hiding`: los códigos de lo que Focus copió ahí. Ya se ve como suyo.
    func events(from start: Date, to end: Date, owner: UUID?, hiding copies: Set<String> = []) -> (timed: [FocusEvent], allDay: [FocusEvent]) {
        guard isAuthorized else { return ([], []) }
        let predicate = eventStore.predicateForEvents(
            withStart: start, end: end, calendars: nil
        )
        // La misma actividad puede venir de dos calendarios (dos cuentas, o
        // una copia suscrita): se muestra una sola vez.
        var seen = Set<String>()
        let found = eventStore.events(matching: predicate)
            .filter { $0.calendar?.type != .birthday && !Self.isOff($0) && !Self.isCopy($0, among: copies) }
        func mapped(allDay: Bool) -> [FocusEvent] {
            found.filter { $0.isAllDay == allDay }.compactMap { Self.mapToFocusEvent($0, owner: owner) }.filter { seen.insert($0.calendarDuplicateKey).inserted }
        }
        return (mapped(allDay: false), mapped(allDay: true))
    }

    private static func answer(_ event: EKEvent) -> EKParticipantStatus? {
        event.hasAttendees ? event.attendees?.first(where: \.isCurrentUser)?.participantStatus : nil
    }

    /// Lo cancelaron, o dijo que no iba.
    private static func isOff(_ event: EKEvent) -> Bool { event.status == .canceled || answer(event) == .declined }

    /// Lo que ya pasó, para «¿cuándo fue la última vez que…?». Incluye lo que dura todo el día. Se lee
    /// aparte: varios años de calendario toman un momento y la app no se puede detener.
    func pastEvents(from start: Date, to end: Date, hiding copies: Set<String> = []) async -> [PastEvent] {
        guard isAuthorized else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let store = EKEventStore()
            return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).compactMap { event in
                let title = (event.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty, let begins = event.startDate, begins < end, event.calendar?.type != .birthday, !Self.isCopy(event, among: copies) else { return nil }
                return PastEvent(title: title, detail: event.location, start: begins, hasTime: !event.isAllDay, source: .calendar)
            }
        }.value
    }

    nonisolated private static func isCopy(_ event: EKEvent, among copies: Set<String>) -> Bool {
        !copies.isEmpty && event.hasNotes && CalendarCopies.code(in: event.notes).map(copies.contains) == true
    }

    /// Dónde se puede copiar: los calendarios que dejan agregar eventos. Con más de una cuenta se dice de cuál es cada uno.
    func writableCalendars() -> [CalendarCopies.Target] {
        guard isAuthorized else { return [] }
        let calendars = eventStore.calendars(for: .event).filter { $0.allowsContentModifications && $0.type != .birthday && $0.type != .subscription }
        let hasSeveralAccounts = Set(calendars.compactMap { $0.source?.sourceIdentifier }).count > 1
        return calendars.map { calendar in
            let account = hasSeveralAccounts ? calendar.source?.title ?? "" : ""
            return CalendarCopies.Target(id: calendar.calendarIdentifier, name: [calendar.title, account].filter { !$0.isEmpty }.joined(separator: " · "))
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: - Mapeo

    private static func mapToFocusEvent(_ ek: EKEvent, owner: UUID?) -> FocusEvent? {
        guard let start = ek.startDate else { return nil }
        let title = (ek.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let occurrence = "\(ek.eventIdentifier ?? title)|\(start.timeIntervalSince1970)"
        let notes = ek.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        let place = ek.location?.trimmingCharacters(in: .whitespacesAndNewlines)

        var mapped = FocusEvent(
            // UUID determinístico: mismo evento (misma ocurrencia) → mismo id
            // entre fetches. Sin esto, cada refresh regeneraría ids random y
            // SwiftUI re-animaría todas las filas. Las ocurrencias de un
            // recurrente comparten eventIdentifier → incluimos el start.
            id: stableUUID((owner.map { "\($0)|" } ?? "") + occurrence),
            title: title,
            notes: notes?.isEmpty == false ? String(notes!.prefix(4_000)).trimmingCharacters(in: .whitespacesAndNewlines) : nil,
            startTime: start,
            endTime: ek.endDate,
            // Heurística mínima: con invitados se lee como reunión; el resto
            // neutro. No adivinamos más — el evento no es de Focus.
            section: ek.hasAttendees ? .reunion : .personal,
            status: .scheduled,
            location: place?.isEmpty == false ? place : nil,
            source: .apple,
            externalCalendarId: ek.calendar?.calendarIdentifier,
            externalEventId: occurrence,
            url: ek.url?.absoluteString
        )
        if answer(ek) == .pending { mapped.awaitsReply = true }
        if let color = ek.calendar?.cgColor {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            if UIColor(cgColor: color).getRed(&r, green: &g, blue: &b, alpha: &a), a > 0.1 {
                mapped.externalCalendarColorHex = String(format: "%02X%02X%02X", Int(r*255), Int(g*255), Int(b*255))
            }
        }
        return mapped
    }

    /// SHA256 del seed → primeros 16 bytes como UUID estable.
    nonisolated static func stableUUID(_ seed: String) -> UUID {
        let digest = SHA256.hash(data: Data(seed.utf8))
        let b = Array(digest.prefix(16))
        return UUID(uuid: (
            b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
            b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]
        ))
    }
}

extension FocusEvent {
    /// Identifica la misma actividad vista dos veces: mismo título, inicio y
    /// fin (al minuto). Solo sirve para no mostrar duplicados; no es un id.
    var calendarDuplicateKey: String {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let start = Int(startTime.timeIntervalSince1970 / 60)
        let end = endTime.map { Int($0.timeIntervalSince1970 / 60) } ?? start
        return "\(name)|\(start)|\(end)"
    }
}
