import Foundation
import EventKit
import CryptoKit
import UIKit

/// Lector del calendario del sistema (EventKit). **READ-ONLY por diseño**:
/// Focus muestra los eventos del iPhone (iCloud, Google, Outlook — cualquier
/// cuenta configurada en Ajustes de iOS) dentro de Mi Día y Calendario y nunca
/// escribe en ellos. Si la persona cambia uno en Focus, pasa a ser un evento de
/// Focus (`FocusDataStore.updateEvent`) y el original deja de mostrarse aquí.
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
    /// `FocusEvent` con `source: .apple`. Excluye:
    /// - all-day (el timeline de Focus es horario; un all-day como bloque
    ///   00:00–24:00 taparía el día entero),
    /// - calendarios de cumpleaños (ruido que iOS ya muestra a su manera).
    ///
    /// `owner`: la cuenta abierta. Un evento que se cambia en Focus conserva su
    /// id, y en la nube ese id no puede repetirse entre dos cuentas.
    func events(from start: Date, to end: Date, owner: UUID?) -> [FocusEvent] {
        guard isAuthorized else { return [] }
        let predicate = eventStore.predicateForEvents(
            withStart: start, end: end, calendars: nil
        )
        // La misma actividad puede venir de dos calendarios (dos cuentas, o
        // una copia suscrita): se muestra una sola vez.
        var seen = Set<String>()
        return eventStore.events(matching: predicate)
            .filter { !$0.isAllDay && $0.calendar?.type != .birthday }
            .compactMap { Self.mapToFocusEvent($0, owner: owner) }
            .filter { seen.insert($0.calendarDuplicateKey).inserted }
    }

    /// Lo que ya pasó, para «¿cuándo fue la última vez que…?». Incluye lo que dura todo el día. Se lee
    /// aparte: varios años de calendario toman un momento y la app no se puede detener.
    func pastEvents(from start: Date, to end: Date) async -> [PastEvent] {
        guard isAuthorized else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let store = EKEventStore()
            return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).compactMap { event in
                let title = (event.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty, let begins = event.startDate, begins < end, event.calendar?.type != .birthday else { return nil }
                return PastEvent(title: title, detail: event.location, start: begins, hasTime: !event.isAllDay, source: .calendar)
            }
        }.value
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
