import Foundation
import UserNotifications

/// Cada vez de algo que se repite es otra actividad. Su identificador sale de la serie y de la fecha: así un
/// aviso que el iPhone repite solo sabe cuál es la de hoy, aunque Focus lleve semanas sin abrirse.
enum SeriesDay {
    /// Lo que lleva el aviso de algo que se repite: de qué serie es. Si además el iPhone lo repite solo, cuántos
    /// minutos antes suena.
    static let key = "series", leadKey = "lead"

    static func id(of series: UUID, on day: Date, calendar: Calendar = .current) -> UUID {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        let number = UInt32(truncatingIfNeeded: (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0))
        // Los últimos bytes ya distinguen las alarmas de una misma actividad (ver `AlarmService.alarmID`).
        var bytes = series.uuid
        bytes.0 ^= UInt8(truncatingIfNeeded: number >> 24)
        bytes.1 ^= UInt8(truncatingIfNeeded: number >> 16)
        bytes.2 ^= UInt8(truncatingIfNeeded: number >> 8)
        bytes.3 ^= UInt8(truncatingIfNeeded: number)
        return UUID(uuid: bytes)
    }

    /// Los datos del aviso son los del día en que se puso. Aquí pasan a ser los del día en que sonó.
    static func current(_ info: [AnyHashable: Any], deliveredAt date: Date, calendar: Calendar = .current) -> [AnyHashable: Any] {
        guard let lead = info[leadKey] as? Int, let series = (info[key] as? String).flatMap(UUID.init(uuidString:)), let moment = info["moment"] as? Double else { return info }
        let day = date.addingTimeInterval(Double(lead) * 60)
        let time = calendar.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: moment))
        var today = info
        today["eventId"] = id(of: series, on: day, calendar: calendar).uuidString
        if let start = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day) {
            today["moment"] = start.timeIntervalSince1970
            if let end = info["end"] as? Double { today["end"] = end - moment + start.timeIntervalSince1970 }
        }
        today[leadKey] = nil
        return today
    }
}

/// Las repeticiones de una alarma que ya empezó a sonar.
enum AlarmRings {
    /// La hora de la alarma que repite cada aviso.
    static let key = "ring"

    static func started(_ info: [AnyHashable: Any], by now: Date) -> Bool {
        (info[key] as? Double).map { $0 <= now.timeIntervalSince1970 } ?? false
    }

    /// Quita las que faltan y las que ya llegaron. Otra alarma de la misma actividad, más tarde, sigue puesta; y si
    /// se repite, las de los días que vienen también.
    static func silence(_ event: String, of series: String? = nil, now: Date = Date(), then done: @escaping () -> Void = {}) {
        func isMine(_ info: [AnyHashable: Any]) -> Bool {
            info["eventId"] as? String == event || series != nil && info[SeriesDay.key] as? String == series
        }
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { waiting in
            center.removePendingNotificationRequests(withIdentifiers: waiting.filter {
                isMine($0.content.userInfo) && started($0.content.userInfo, by: now)
            }.map(\.identifier))
            center.getDeliveredNotifications { shown in
                center.removeDeliveredNotifications(withIdentifiers: shown.filter {
                    isMine($0.request.content.userInfo) && $0.request.content.userInfo["alarm"] as? Bool == true
                }.map(\.request.identifier))
                done()
            }
        }
    }
}

#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import WidgetKit

// Este archivo se compila en la app y en la extensión de widgets: las dos
// tienen que hablar de la misma alarma.

/// No lleva datos propios: el título ya va en la alarma.
@available(iOS 26.0, *)
struct FocusAlarmMetadata: AlarmMetadata {}

/// «Detener» en la alarma del iPhone: el respaldo de Focus ya no hace falta.
@available(iOS 26.0, *)
struct StopFocusAlarmIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Detener la alarma"
    static var isDiscoverable = false
    @Parameter(title: "Alarma") var alarm: String
    @Parameter(title: "Actividad") var event: String
    @Parameter(title: "Serie") var series: String?

    init() {}
    init(alarm: UUID, event: UUID, series: UUID? = nil) {
        self.alarm = alarm.uuidString
        self.event = event.uuidString
        self.series = series?.uuidString
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarm) { try? AlarmManager.shared.stop(id: id) }
        await withCheckedContinuation { done in AlarmRings.silence(event, of: series) { done.resume() } }
        return .result()
    }
}

/// «Posponer»: vuelve a sonar en unos minutos, así que el respaldo de ahora se quita.
@available(iOS 26.0, *)
struct SnoozeFocusAlarmIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Posponer la alarma"
    static var isDiscoverable = false
    @Parameter(title: "Alarma") var alarm: String
    @Parameter(title: "Actividad") var event: String
    @Parameter(title: "Serie") var series: String?

    init() {}
    init(alarm: UUID, event: UUID, series: UUID? = nil) {
        self.alarm = alarm.uuidString
        self.event = event.uuidString
        self.series = series?.uuidString
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarm), let ringing = try? AlarmManager.shared.alarms.first(where: { $0.id == id }), ringing.state == .alerting {
            try? AlarmManager.shared.countdown(id: id)
        }
        await withCheckedContinuation { done in AlarmRings.silence(event, of: series) { done.resume() } }
        return .result()
    }
}

/// Una alarma pospuesta, en la pantalla de bloqueo y en la Dynamic Island. El
/// iPhone pide esta vista para dejar posponer; mientras suena, la pantalla es
/// la del sistema, igual que la del reloj.
@available(iOS 26.0, *)
struct FocusAlarmActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<FocusAlarmMetadata>.self) { context in
            HStack(spacing: 14) {
                Image(systemName: "alarm.fill")
                    .font(.title2)
                    .foregroundStyle(context.attributes.tintColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.presentation.alert.title)
                        .font(.headline)
                        .lineLimit(2)
                    Text("Pospuesta: vuelve a sonar en")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                AlarmCountdown(state: context.state)
                    .font(.title.monospacedDigit())
                    .frame(maxWidth: 96, alignment: .trailing)
            }
            .padding(16)
            .accessibilityElement(children: .combine)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "alarm.fill")
                        .font(.title2)
                        .foregroundStyle(context.attributes.tintColor)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.presentation.alert.title)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    AlarmCountdown(state: context.state)
                        .font(.title3.monospacedDigit())
                        .frame(maxWidth: 72, alignment: .trailing)
                }
            } compactLeading: {
                Image(systemName: "alarm.fill").foregroundStyle(context.attributes.tintColor)
            } compactTrailing: {
                AlarmCountdown(state: context.state)
                    .monospacedDigit()
                    .frame(maxWidth: 48)
            } minimal: {
                Image(systemName: "alarm.fill").foregroundStyle(context.attributes.tintColor)
            }
        }
    }
}

/// Cuánto falta para que vuelva a sonar.
@available(iOS 26.0, *)
private struct AlarmCountdown: View {
    let state: AlarmPresentationState

    var body: some View {
        if case .countdown(let countdown) = state.mode {
            Text(timerInterval: Date.now...max(Date.now, countdown.fireDate), countsDown: true)
                .multilineTextAlignment(.trailing)
        }
    }
}
#endif
