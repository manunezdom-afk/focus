import ActivityKit
import SwiftUI
import WidgetKit

/// Lo de ahora en la pantalla de bloqueo y en la Dynamic Island. El reloj y la barra avanzan solos,
/// sin que Focus esté abierto.
struct DayActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DayActivityAttributes.self) { context in
            DayActivityCard(state: context.state, isStale: context.isStale)
                .widgetURL(WidgetBridge.Link.today.url)
        } dynamicIsland: { context in
            let event = context.state.now, phase = DayActivityPlan.phase(of: event, at: .now, isStale: context.isStale)
            return DynamicIsland {
                // El título va debajo de la cámara: a los lados no cabe entero junto al reloj.
                DynamicIslandExpandedRegion(.leading) {
                    DayActivityIcon(event: event, size: 36).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    DayActivityCount(event: event, phase: phase)
                        .frame(maxWidth: 104, minHeight: 36, alignment: .trailing).padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(event.title).font(.headline).lineLimit(1)
                            Text(DayActivityText.when(event, phase)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                        DayActivityFooter(state: context.state, phase: phase)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Las esquinas de la isla son redondas: sin margen se comen la primera letra.
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                }
            } compactLeading: {
                DayActivityIcon(event: event, size: nil)
            } compactTrailing: {
                // Ahí no caben palabras: los números son siempre lo que falta para empezar, y ya empezada avanza un anillo.
                if phase == .ongoing, let end = event.end, end > event.start {
                    ProgressView(timerInterval: event.start...end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .progressViewStyle(.circular)
                        .tint(WidgetPalette(.fullColor).color(of: event))
                        .frame(width: 20, height: 20)
                        .accessibilityLabel(DayActivityText.counting(event, phase) ?? "")
                } else {
                    DayActivityClock(event: event, phase: phase).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 46)
                }
            } minimal: {
                DayActivityIcon(event: event, size: nil)
            }
            .widgetURL(WidgetBridge.Link.today.url)
            .keylineTint(WidgetPalette.blue)
        }
    }
}

struct DayActivityCard: View {
    let state: DayActivityAttributes.ContentState
    let isStale: Bool
    var date = Date.now

    var body: some View {
        let phase = DayActivityPlan.phase(of: state.now, at: date, isStale: isStale)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                DayActivityIcon(event: state.now, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.now.title).font(.headline).lineLimit(2)
                    Text(DayActivityText.when(state.now, phase)).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if DayActivityText.counting(state.now, phase) != nil {
                    DayActivityCount(event: state.now, phase: phase).frame(maxWidth: 104, alignment: .trailing)
                }
            }
            DayActivityFooter(state: state, phase: phase)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
    }
}

/// La barra de lo que va y lo que sigue.
private struct DayActivityFooter: View {
    let state: DayActivityAttributes.ContentState
    let phase: DayActivityPlan.Phase

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if phase == .ongoing, let end = state.now.end, end > state.now.start {
                ProgressView(timerInterval: state.now.start...end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(WidgetPalette(.fullColor).color(of: state.now))
                    .accessibilityHidden(true)
            }
            if phase == .upcoming, let before = state.before {
                line("Antes: ", before)
            } else if let next = state.next {
                line("Sigue: ", next)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Si el nombre no cabe, se corta el nombre: la hora se lee siempre.
    private func line(_ word: String, _ event: WidgetSnapshot.Event) -> some View {
        HStack(spacing: 0) {
            (Text(word).foregroundColor(.secondary) + Text(event.title)).lineLimit(1)
            Text(" · \(DayActivityText.clock(event.start))").foregroundStyle(.secondary).lineLimit(1).fixedSize()
        }
        .font(.footnote)
    }
}

/// El reloj, y debajo hasta cuándo cuenta.
private struct DayActivityCount: View {
    let event: WidgetSnapshot.Event
    let phase: DayActivityPlan.Phase

    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            DayActivityClock(event: event, phase: phase).font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
            if let counting = DayActivityText.counting(event, phase) {
                Text(counting).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}

/// Lo que falta para empezar o para terminar.
private struct DayActivityClock: View {
    let event: WidgetSnapshot.Event
    let phase: DayActivityPlan.Phase

    var body: some View {
        switch phase {
        case .upcoming where event.start > .now:
            Text(timerInterval: Date.now...event.start, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing)
        case .ongoing:
            if let end = event.end, end > .now {
                Text(timerInterval: Date.now...end, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing)
            } else {
                Text("Ahora")
            }
        case .upcoming: Text("Ahora")
        case .finished: Image(systemName: "checkmark").accessibilityLabel("Terminó")
        }
    }
}

private struct DayActivityIcon: View {
    let event: WidgetSnapshot.Event
    /// `nil`: suelto, como lo pide la isla cuando está cerrada.
    let size: CGFloat?

    var body: some View {
        let tint = WidgetPalette(.fullColor).color(of: event)
        let symbol = Image(systemName: ActivityArt.of(event.title, kind: event.kind).symbol).foregroundStyle(tint)
        Group {
            if let size {
                symbol.font(.system(size: size * 0.46, weight: .medium)).frame(width: size, height: size).background(tint.opacity(0.18), in: Circle())
            } else {
                symbol
            }
        }.accessibilityHidden(true)
    }
}
