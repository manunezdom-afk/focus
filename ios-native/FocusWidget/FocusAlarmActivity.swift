import Foundation
import UserNotifications

/// Las repeticiones de una alarma que ya empezó a sonar.
enum AlarmRings {
    /// La hora de la alarma que repite cada aviso.
    static let key = "ring"

    static func started(_ info: [AnyHashable: Any], by now: Date) -> Bool {
        (info[key] as? Double).map { $0 <= now.timeIntervalSince1970 } ?? false
    }

    /// Quita las que faltan y las que ya llegaron. Otra alarma de la misma actividad, más tarde, sigue puesta.
    static func silence(_ event: String, now: Date = Date(), then done: @escaping () -> Void = {}) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { waiting in
            center.removePendingNotificationRequests(withIdentifiers: waiting.filter {
                $0.content.userInfo["eventId"] as? String == event && started($0.content.userInfo, by: now)
            }.map(\.identifier))
            center.getDeliveredNotifications { shown in
                center.removeDeliveredNotifications(withIdentifiers: shown.map(\.request).filter {
                    $0.content.userInfo["eventId"] as? String == event && $0.content.userInfo["alarm"] as? Bool == true
                }.map(\.identifier))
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

    init() {}
    init(alarm: UUID, event: UUID) { self.alarm = alarm.uuidString; self.event = event.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarm) { try? AlarmManager.shared.stop(id: id) }
        await withCheckedContinuation { done in AlarmRings.silence(event) { done.resume() } }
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

    init() {}
    init(alarm: UUID, event: UUID) { self.alarm = alarm.uuidString; self.event = event.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarm), let ringing = try? AlarmManager.shared.alarms.first(where: { $0.id == id }), ringing.state == .alerting {
            try? AlarmManager.shared.countdown(id: id)
        }
        await withCheckedContinuation { done in AlarmRings.silence(event) { done.resume() } }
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
