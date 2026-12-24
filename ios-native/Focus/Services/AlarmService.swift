import Foundation
import SwiftUI
#if canImport(AlarmKit)
import AlarmKit
#endif

/// Las alarmas que la persona le pide a Focus («despiértame a las 9»). Suenan
/// como las del reloj: también con el iPhone en silencio o en un modo de
/// concentración. Apple lo permite a las apps desde iOS 26; antes de eso, o sin
/// permiso, la actividad avisa con una notificación.
@MainActor
final class AlarmService {
    static let shared = AlarmService()

    enum Access: Equatable { case unavailable, notDetermined, denied, authorized }

    struct Planned: Equatable {
        let id: UUID
        let eventID: UUID
        let date: Date
        let title: String
    }

    /// Las más próximas. El iPhone guarda una cantidad limitada; la lista se
    /// completa cada vez que se abre Focus, y las demás avisan mientras tanto
    /// con una notificación.
    static let capacity = 24
    /// Lo mismo que pospone el reloj del iPhone.
    static let snooze: TimeInterval = 9 * 60
    /// Título y hora de cada alarma puesta: el sistema no los devuelve.
    private static let recordsKey = "focus.v2.alarms"

    private var last: Task<Set<UUID>, Never>?
    /// Lo que el iPhone respondió al pedirle el permiso. Hay iPhone donde `authorizationState` sigue
    /// «sin decidir» después de aceptar: Focus creía que faltaba el permiso, no ponía la alarma y
    /// seguía prometiendo que iba a sonar.
    private var answered: Access?

    #if DEBUG
    /// `--alarm-access=authorized|denied|notDetermined`: las pruebas de pantalla no dependen del permiso
    /// que tenga cada simulador.
    static var testAccess: Access? = {
        let arguments = CommandLine.arguments
        guard arguments.contains("--ui-testing") else { return nil }
        if arguments.contains("--alarm-access=authorized") { return .authorized }
        if arguments.contains("--alarm-access=notDetermined") { return .notDetermined }
        return arguments.contains("--alarm-access=denied") ? .denied : nil
    }()
    #endif

    /// Desde iOS 26 una app puede poner alarmas.
    nonisolated static var exists: Bool {
        if #available(iOS 26.0, *) { return true } else { return false }
    }
    /// Antes, esto es lo que pasa.
    static let onlyNotifies = "Te llegará una notificación que se repite unos 4 minutos, pero no suena con el iPhone en silencio ni en No molestar."

    var access: Access {
        #if DEBUG
        if let access = Self.testAccess { return access }
        #endif
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return Self.settled(Self.access(AlarmManager.shared.authorizationState), answered: answered)
        }
        #endif
        return .unavailable
    }

    /// Lo que dice el iPhone ahora; si sigue sin decidir, lo que contestó al preguntarle.
    static func settled(_ state: Access, answered: Access?) -> Access {
        state == .notDetermined ? answered ?? state : state
    }

    #if canImport(AlarmKit)
    @available(iOS 26.0, *)
    private static func access(_ state: AlarmManager.AuthorizationState) -> Access {
        switch state {
        case .authorized: return .authorized
        case .denied: return .denied
        default: return .notDetermined
        }
    }
    #endif

    #if DEBUG
    /// Las alarmas que el iPhone tiene puestas de verdad, para las pruebas.
    var labAlarms: [[String: String]] {
        #if canImport(AlarmKit)
        guard #available(iOS 26.0, *) else { return [] }
        let clock = ISO8601DateFormatter()
        clock.timeZone = .current
        return ((try? AlarmManager.shared.alarms) ?? []).map { alarm in
            var line = ["id": alarm.id.uuidString, "estado": "\(alarm.state)"]
            if case .fixed(let date) = alarm.schedule { line["hora"] = clock.string(from: date) }
            return line
        }
        #else
        return []
        #endif
    }

    /// El botón «Posponer» de una alarma que está sonando.
    func labSnooze(_ id: UUID) {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { try? AlarmManager.shared.countdown(id: id) }
        #endif
    }
    #endif

    // MARK: - Qué alarmas van

    static func planned(_ events: [FocusEvent], now: Date, capacity: Int = capacity) -> [Planned] {
        Array(all(events).filter { $0.date > now }.sorted {
            $0.date != $1.date ? $0.date < $1.date : $0.id.uuidString < $1.id.uuidString
        }.prefix(capacity))
    }

    /// Las de actividades vigentes, también las que ya sonaron.
    private static func all(_ events: [FocusEvent]) -> [Planned] {
        events.filter { $0.alarm == true && $0.status != .done && $0.status != .cancelled }.flatMap { event in
            event.alertOffsets(standard: []).map { lead in
                Planned(id: alarmID(event.id, lead: lead), eventID: event.id,
                        date: event.startTime.addingTimeInterval(-Double(lead) * 60), title: event.title)
            }
        }
    }

    /// Una actividad puede tener una alarma a la hora y otra antes: cada una
    /// con su identificador, siempre el mismo.
    static func alarmID(_ event: UUID, lead: Int) -> UUID {
        var bytes = event.uuid
        bytes.12 ^= UInt8(truncatingIfNeeded: lead >> 24)
        bytes.13 ^= UInt8(truncatingIfNeeded: lead >> 16)
        bytes.14 ^= UInt8(truncatingIfNeeded: lead >> 8)
        bytes.15 ^= UInt8(truncatingIfNeeded: lead)
        return UUID(uuid: bytes)
    }

    /// Si una alarma ya puesta se deja como está. Las que esperan su hora, mientras no
    /// cambien. Una que suena o está pospuesta sigue hasta que la persona la detenga,
    /// salvo que ya le haya puesto otra hora: esa es la que tiene que sonar.
    static func stays(waiting: Bool, wanted: String?, placed: String?, current: Bool) -> Bool {
        wanted != nil && wanted == placed || !waiting && current && wanted == nil
    }

    // MARK: - Ponerlas en el iPhone

    /// Deja puestas las alarmas de `events` y ninguna otra. Devuelve las
    /// actividades cuyas alarmas quedaron puestas; el resto avisa con una
    /// notificación. Si llegan dos cambios seguidos, se aplican en orden.
    func synchronize(_ events: [FocusEvent]) async -> Set<UUID> {
        let previous = last
        let task = Task { @MainActor () -> Set<UUID> in
            _ = await previous?.value
            return await self.apply(events, now: Date())
        }
        last = task
        return await task.value
    }

    private func apply(_ events: [FocusEvent], now: Date) async -> Set<UUID> {
        #if canImport(AlarmKit)
        guard #available(iOS 26.0, *) else { return [] }
        #if DEBUG
        // Una prueba que finge el permiso no le pregunta al iPhone de verdad: esa pregunta quedaba
        // sin responder y dejaba las alarmas negadas para lo que viniera después.
        if Self.testAccess != nil { return [] }
        #endif
        let manager = AlarmManager.shared
        // Las del último minuto cuentan como puestas: una que empieza a sonar justo ahora
        // parecía cambiada de hora, y ponerla de nuevo la callaba.
        let planned = Self.planned(events, now: now.addingTimeInterval(-60))
        var records = UserDefaults.standard.dictionary(forKey: Self.recordsKey) as? [String: String] ?? [:]
        let set = (try? manager.alarms) ?? []
        guard !planned.isEmpty || !set.isEmpty else { return [] }

        // El número final cambia cuando cambia cómo se pone una alarma: las de antes se ponen de nuevo.
        func record(_ alarm: Planned) -> String { "\(Int(alarm.date.timeIntervalSince1970))|\(alarm.title)|2" }
        let wanted = Dictionary(planned.map { ($0.id, record($0)) }, uniquingKeysWith: { first, _ in first })
        let current = Set(Self.all(events).map(\.id))
        var active = Set<UUID>()
        for alarm in set {
            let stays = Self.stays(waiting: alarm.state == .scheduled, wanted: wanted[alarm.id],
                                   placed: records[alarm.id.uuidString], current: current.contains(alarm.id))
            if stays { active.insert(alarm.id) } else { try? manager.cancel(id: alarm.id) }
        }

        var ready = Set<UUID>(), failed = Set<UUID>()
        if !planned.isEmpty, manager.authorizationState == .notDetermined {
            // Ya respondida, el iPhone contesta sin preguntar de nuevo. Si no contesta o falla, no hay
            // permiso: queda la notificación, y Focus lo dice.
            let state = try? await manager.requestAuthorization()
            answered = state.map(Self.access) == .authorized ? .authorized : .denied
        }
        if access == .authorized {
            for alarm in planned where alarm.date > now || active.contains(alarm.id) {
                if !active.contains(alarm.id) {
                    do { _ = try await manager.schedule(id: alarm.id, configuration: Self.configuration(for: alarm)) }
                    catch {
                        debugLog("[AlarmService] scheduling failed")
                        failed.insert(alarm.eventID)
                        continue
                    }
                }
                records[alarm.id.uuidString] = record(alarm)
                ready.insert(alarm.eventID)
            }
        }
        UserDefaults.standard.set(records.filter { key, _ in wanted.keys.contains { $0.uuidString == key } }, forKey: Self.recordsKey)
        return ready.subtracting(failed)
        #else
        return []
        #endif
    }

    #if canImport(AlarmKit)
    @available(iOS 26.0, *)
    private static func configuration(for alarm: Planned) -> AlarmManager.AlarmConfiguration<FocusAlarmMetadata> {
        let title = LocalizedStringResource(stringLiteral: alarm.title)
        let snoozeButton = AlarmButton(text: "Posponer", textColor: .white, systemImageName: "zzz")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title, secondaryButton: snoozeButton, secondaryButtonBehavior: .countdown)
        } else {
            alert = AlarmPresentation.Alert(
                title: title, stopButton: AlarmButton(text: "Detener", textColor: .white, systemImageName: "stop.fill"),
                secondaryButton: snoozeButton, secondaryButtonBehavior: .countdown)
        }
        return AlarmManager.AlarmConfiguration(
            countdownDuration: Alarm.CountdownDuration(preAlert: nil, postAlert: snooze),
            schedule: .fixed(alarm.date),
            attributes: AlarmAttributes(
                presentation: AlarmPresentation(alert: alert, countdown: AlarmPresentation.Countdown(title: title)),
                metadata: FocusAlarmMetadata(),
                // El azul de la marca, en un color fijo que se puede guardar.
                tintColor: Color(red: 0.62, green: 0.69, blue: 1)),
            // Al detenerla o posponerla se quita el respaldo de Focus.
            stopIntent: StopFocusAlarmIntent(alarm: alarm.id, event: alarm.eventID),
            secondaryIntent: SnoozeFocusAlarmIntent(alarm: alarm.id, event: alarm.eventID))
    }
    #endif
}
