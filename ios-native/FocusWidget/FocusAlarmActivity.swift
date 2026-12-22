#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

// Este archivo se compila en la app y en la extensión de widgets: las dos
// tienen que hablar de la misma alarma.

/// No lleva datos propios: el título ya va en la alarma.
@available(iOS 26.0, *)
struct FocusAlarmMetadata: AlarmMetadata {}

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
