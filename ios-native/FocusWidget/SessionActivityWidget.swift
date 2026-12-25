import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// La sesión de foco en la pantalla de bloqueo y en la Dynamic Island: cuánto queda, en qué parte va y los botones para
/// detenerla o terminarla. El reloj y las barras avanzan solos; el iPhone solo la vuelve a dibujar una vez, al terminar.
struct SessionActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            SessionActivityCard(state: context.state, isStale: context.isStale)
                .widgetURL(WidgetBridge.Link.session.url)
        } dynamicIsland: { context in
            let session = context.state.session, isOver = context.isStale || session.isOver(at: .now)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    SessionIcon(session: session, isOver: isOver, size: 36).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    SessionClock(session: session, isOver: isOver)
                        .font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: 104, minHeight: 36, alignment: .trailing).padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(isOver ? SessionText.finished(session) : session.title).font(.headline).lineLimit(1)
                            Text(SessionText.when(session, isOver: isOver)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                        SessionFooter(session: session, isOver: isOver)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                }
            } compactLeading: {
                SessionIcon(session: session, isOver: isOver, size: nil)
            } compactTrailing: {
                SessionClock(session: session, isOver: isOver).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 50)
            } minimal: {
                SessionIcon(session: session, isOver: isOver, size: nil)
            }
            .widgetURL(WidgetBridge.Link.session.url)
            .keylineTint(WidgetPalette.blue)
        }
    }
}

enum SessionText {
    static func finished(_ session: FocusSession) -> String { "Terminaste: \(FocusSession.say(session.endedAt == nil ? session.minutes : max(session.worked, 1)))" }

    static func when(_ session: FocusSession, isOver: Bool) -> String {
        if isOver { return [session.title == FocusSession.untitled ? nil : session.title, session.progress].compactMap { $0 }.first ?? "Quedó en tu agenda" }
        return session.isPaused ? "Detenida" : "Termina a \(FocusSession.at(session.end(at: .now)))"
    }

    /// Vale durante toda la sesión: esta línea no se vuelve a dibujar cuando llega cada descanso.
    static func rests(_ session: FocusSession) -> String? {
        let breaks = session.stretches(at: .now).filter(\.isBreak)
        guard !session.isPaused, let first = breaks.first else { return nil }
        guard breaks.count > 1 else { return "Descanso de \(FocusSession.clock(first.start)) a \(FocusSession.clock(first.end))" }
        return "Descansos: " + breaks.prefix(3).map { FocusSession.clock($0.start) }.joined(separator: ", ") + (breaks.count > 3 ? "…" : "")
    }
}

struct SessionActivityCard: View {
    let state: SessionActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        let session = state.session, isOver = isStale || session.isOver(at: .now)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SessionIcon(session: session, isOver: isOver, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isOver ? SessionText.finished(session) : session.title).font(.headline).lineLimit(1)
                    Text(SessionText.when(session, isOver: isOver)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !isOver {
                    SessionClock(session: session, isOver: false).font(.title.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: 118, alignment: .trailing)
                }
            }
            .accessibilityElement(children: .combine)
            SessionFooter(session: session, isOver: isOver)
        }
        .padding(16)
    }
}

/// Las partes de la sesión, los descansos y los botones.
private struct SessionFooter: View {
    let session: FocusSession
    let isOver: Bool

    var body: some View {
        if isOver {
            HStack(spacing: 10) {
                Text(session.title == FocusSession.untitled ? "Buen trabajo." : session.progress ?? "Quedó en tu agenda.").font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                Spacer(minLength: 8)
                button("Listo", "checkmark", .close, isMain: true)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                SessionBars(session: session)
                HStack(spacing: 10) {
                    Text(SessionText.rests(session) ?? (session.isPaused ? "Sigue cuando quieras" : " ")).font(.footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    button("Terminar", "stop.fill", .finish)
                    if session.isPaused { button("Seguir", "play.fill", .resume, isMain: true) } else { button("Pausar", "pause.fill", .pause, isMain: true) }
                }
            }
        }
    }

    private func button(_ title: String, _ symbol: String, _ step: SessionStep, isMain: Bool = false) -> some View {
        let tint = isMain ? WidgetPalette.blue : Color.secondary
        return Button(intent: SessionStepIntent(step, of: session)) {
            Image(systemName: symbol).font(.footnote.weight(.semibold)).foregroundStyle(tint)
                .frame(width: 48, height: 34)
                .background(tint.opacity(0.18), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// Una barra por parte, tan ancha como dura. Avanzan solas, cada una a su hora.
private struct SessionBars: View {
    let session: FocusSession
    private static let gap: CGFloat = 4

    var body: some View {
        let stretches = session.stretches(at: .now), fractions = session.fractions(at: .now), palette = WidgetPalette(.fullColor)
        GeometryReader { area in
            let unit = (area.size.width - Self.gap * CGFloat(stretches.count - 1)) / CGFloat(max(session.minutes, 1))
            HStack(spacing: Self.gap) {
                ForEach(stretches.indices, id: \.self) { index in
                    Group {
                        if session.isPaused {
                            ProgressView(value: fractions[index])
                        } else {
                            ProgressView(timerInterval: stretches[index].start...stretches[index].end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        }
                    }
                    .tint(stretches[index].isBreak ? palette.lavender : palette.accent)
                    .frame(width: max(unit * CGFloat(session.parts[index].minutes), 4))
                }
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

/// Lo que queda. Detenida, no se mueve.
private struct SessionClock: View {
    let session: FocusSession
    let isOver: Bool

    var body: some View {
        if isOver {
            Image(systemName: "checkmark").accessibilityLabel("Terminó")
        } else if session.isPaused {
            Text(FocusSession.countdown(session.remaining(at: .now))).monospacedDigit().foregroundStyle(.secondary)
        } else {
            Text(timerInterval: Date.now...max(session.end(at: .now), .now), countsDown: true).monospacedDigit().multilineTextAlignment(.trailing)
        }
    }
}

private struct SessionIcon: View {
    let session: FocusSession
    let isOver: Bool
    /// `nil`: suelto, como lo pide la isla cuando está cerrada.
    let size: CGFloat?

    var body: some View {
        let art = ActivityArt.of(session.title, kind: session.kind)
        let tint = art.hue.map { WidgetPalette.adaptive($0.light, $0.dark) } ?? WidgetPalette(.fullColor).kind(session.kind)
        let symbol = Image(systemName: isOver ? "checkmark" : session.isPaused ? "pause.fill" : session.title == FocusSession.untitled ? "timer" : art.symbol).foregroundStyle(tint)
        Group {
            if let size {
                symbol.font(.system(size: size * 0.46, weight: .medium)).frame(width: size, height: size).background(tint.opacity(0.18), in: Circle())
            } else {
                symbol
            }
        }.accessibilityHidden(true)
    }
}
