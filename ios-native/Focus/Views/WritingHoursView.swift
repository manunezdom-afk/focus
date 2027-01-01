import SwiftUI

/// El día de un vistazo: el tramo en que Focus puede escribirle y los ratos en que suele hacerlo.
struct WritingDay: View {
    let span: WritingHours.Span?
    /// Cuántas veces, a lo más.
    let limit: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Lo que se dibuja: de las 6:00 a la medianoche.
    private static let first = 6 * 60, last = 24 * 60

    private var moments: [Int] {
        guard let span else { return [] }
        return DayNotePlanner.windows(within: span).prefix(limit).map { ($0.from + $0.to) / 2 }
    }

    var body: some View {
        GeometryReader { space in
            let width = space.size.width
            ZStack(alignment: .topLeading) {
                Capsule().fill(Theme.Colors.surfaceHigh).frame(height: 8).offset(y: 9)
                if let span, limit > 0 {
                    Capsule().fill(Theme.Colors.focusAccent.opacity(0.26)).frame(width: max(8, Self.x(span.close, width) - Self.x(span.open, width)), height: 8).offset(x: Self.x(span.open, width), y: 9)
                    ForEach(Array(moments.enumerated()), id: \.offset) { _, minutes in
                        Circle().fill(Theme.Colors.focusAccent).frame(width: 14, height: 14)
                            .overlay(Circle().strokeBorder(Theme.Colors.surface, lineWidth: 2))
                            .offset(x: Self.x(minutes, width) - 7, y: 6)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                    edge(span.open, at: Self.x(span.open, width), in: width)
                    edge(span.close, at: Self.x(span.close, width), in: width)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86), value: [span?.open ?? 0, span?.close ?? 0, limit])
        }
        .frame(height: 46)
        .accessibilityHidden(true)
    }

    private static func x(_ minutes: Int, _ width: CGFloat) -> CGFloat {
        CGFloat(min(max(minutes, first), last) - first) / CGFloat(last - first) * width
    }

    /// La hora, debajo de donde empieza o termina el tramo, sin salirse de la fila.
    private func edge(_ minutes: Int, at x: CGFloat, in width: CGFloat) -> some View {
        Text(OwnClock.show("a las " + WritingHours.clock(minutes), certain: true).replacingOccurrences(of: #"^a las? "#, with: "", options: .regularExpression))
            .font(.caption.monospacedDigit()).foregroundStyle(Theme.Colors.textSecondary)
            .fixedSize()
            .frame(width: 90)
            .offset(x: min(max(x - 45, -45 + 30), width - 45 - 30), y: 26)
    }
}

/// Entre qué horas puede escribirle: desde, hasta y los fines de semana.
struct WritingHoursSection: View {
    @EnvironmentObject private var store: FocusDataStore

    var body: some View {
        let hours = store.settings.writingHours ?? WritingHours(), usual = store.usualWritingSpan
        let open = hours.from ?? usual.open, close = hours.until ?? usual.close
        Section {
            ChoiceRow("Desde", choices(WritingHours.starts(before: close), with: open), selection: Binding(
                get: { open }, set: { value in change { $0.from = value } }
            ), label: told)
            .accessibilityIdentifier("settings.hours.from")
            ChoiceRow("Hasta", choices(WritingHours.ends(after: open), with: close), selection: Binding(
                get: { close }, set: { value in change { $0.until = value } }
            ), label: told)
            .accessibilityIdentifier("settings.hours.until")
            ChoiceRow("Fines de semana", WritingHours.Weekend.allCases, selection: Binding(
                get: { hours.weekend ?? .same }, set: { value in change { $0.weekend = value == .same ? nil : value } }
            )) { OwnClock.show($0.label, certain: true) }
            .accessibilityIdentifier("settings.hours.weekend")
            if !hours.isUsual {
                Button("Volver a lo de siempre") {
                    store.updateSettings { $0.writingHours = nil }
                    HapticManager.shared.tick()
                }
                .accessibilityIdentifier("settings.hours.reset")
            }
        } header: {
            Text("A qué horas")
        } footer: {
            Text((hours.isUsual && usual != WritingHours.usual ? "Sale de la hora en que te levantas y te duermes. " : "") + "Tus recordatorios y tus alarmas llegan siempre a su hora.")
        }
    }

    /// La que está puesta va siempre, aunque no sea en punto.
    private func choices(_ hours: [Int], with chosen: Int) -> [Int] { Set(hours + [chosen]).sorted() }

    private func told(_ minutes: Int) -> String {
        OwnClock.show("a las " + WritingHours.clock(minutes), certain: true).replacingOccurrences(of: #"^a las? "#, with: "", options: .regularExpression)
    }

    private func change(_ edit: (inout WritingHours) -> Void) {
        var hours = store.settings.writingHours ?? WritingHours()
        edit(&hours)
        hours.set(from: hours.from, until: hours.until, usual: store.usualWritingSpan)
        store.updateSettings { $0.writingHours = hours.isUsual ? nil : hours }
    }
}
