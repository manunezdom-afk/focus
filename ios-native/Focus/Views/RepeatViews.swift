import SwiftUI

/// Cada cuánto se repite una actividad, tal como se elige en su hoja.
struct RepeatChoice: Equatable {
    enum Kind: Hashable { case never, daily, workdays, weekly, monthly, own }

    var kind = Kind.never
    /// El último día, si tiene.
    var until: Date?
    /// Lo que no está en la lista («día por medio», «los martes y jueves») se conserva.
    private(set) var own: RepeatRule.Every?

    init(_ rule: RepeatRule? = nil, on day: Date = Date()) {
        guard let rule else { return }
        until = rule.until
        kind = [.daily, .workdays, .weekly, .monthly].first { Self.every($0, from: day) == rule.every } ?? .own
        if kind == .own { own = rule.every }
    }

    var kinds: [Kind] { [.never, .daily, .workdays, .weekly, .monthly] + (own == nil ? [] : [.own]) }

    /// Lo que resulta. Si la actividad se corre de día, el suyo se corre con ella.
    func every(from day: Date, was old: Date? = nil) -> RepeatRule.Every? {
        guard kind == .own else { return Self.every(kind, from: day) }
        return own.map { every in old.map { every.moved(from: $0, to: day) } ?? every }
    }

    func title(_ kind: Kind, from day: Date) -> String {
        guard let label = (kind == .own ? own : Self.every(kind, from: day))?.label else { return "Nunca" }
        return label.prefix(1).uppercased() + label.dropFirst()
    }

    private static func every(_ kind: Kind, from day: Date) -> RepeatRule.Every? {
        switch kind {
        case .never, .own: return nil
        case .daily: return .everyDay
        case .workdays: return .workdays
        case .weekly: return .weekdays([Calendar.current.component(.weekday, from: day)], weeks: 1)
        case .monthly: return .month(day: Calendar.current.component(.day, from: day), every: 1)
        }
    }
}

/// «Repetir», en la hoja de una actividad.
struct RepeatSection: View {
    @Binding var choice: RepeatChoice
    /// El día de la actividad: «todos los martes» cambia con él.
    let day: Date

    var body: some View {
        Section {
            Picker("Repetir", selection: $choice.kind) {
                ForEach(choice.kinds, id: \.self) { Text(choice.title($0, from: day)).tag($0) }
            }
            .readablePicker()
            .accessibilityIdentifier("event.repeat")
            if choice.kind != .never {
                Toggle("Tiene un último día", isOn: hasLastDay)
                    .accessibilityIdentifier("event.repeat.ends")
                if choice.until != nil {
                    DateRow("Último día") {
                        DatePicker("Último día", selection: lastDay, in: Calendar.current.startOfDay(for: day)..., displayedComponents: .date)
                            .accessibilityIdentifier("event.repeat.until")
                    }
                }
            }
        } footer: {
            if choice.kind != .never, choice.until == nil {
                Text("Sigue hasta que la detengas.").accessibilityIdentifier("event.repeat.note")
            }
        }
    }

    private var hasLastDay: Binding<Bool> {
        Binding(get: { choice.until != nil }, set: { choice.until = $0 ? Calendar.current.date(byAdding: .month, value: 1, to: day) ?? day : nil })
    }

    private var lastDay: Binding<Date> { Binding(get: { choice.until ?? day }, set: { choice.until = $0 }) }
}

/// Que algo se repite, junto a su hora.
struct RepeatMark: View {
    let rule: RepeatRule?

    var body: some View {
        if let rule {
            Image(systemName: "repeat").font(.caption2.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                .accessibilityLabel("Se repite \(rule.fullLabel)")
        }
    }
}

extension View {
    /// Borrar algo que se repite: solo ese día, o ese y los que siguen.
    func asksWhichToDelete(_ deleting: Binding<FocusEvent?>, of event: FocusEvent) -> some View { modifier(SeriesRemoval(deleting: deleting, event: event)) }
}

private struct SeriesRemoval: ViewModifier {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @Binding var deleting: FocusEvent?
    let event: FocusEvent

    private var isAsking: Binding<Bool> { Binding(get: { deleting?.id == event.id }, set: { if !$0 { deleting = nil } }) }

    func body(content: Content) -> some View {
        content.confirmationDialog("«\(event.title)» se repite \(store.repeatRule(of: event)?.fullLabel ?? "")", isPresented: isAsking, titleVisibility: .visible) {
            Button("Eliminar solo este día", role: .destructive) { check(store.deleteEventWithUndo(event.id) != nil) }
                .accessibilityIdentifier("series.delete.one")
            Button("Eliminar este y los que siguen", role: .destructive) { check(store.stopSeriesWithUndo(from: event)) }
                .accessibilityIdentifier("series.delete.following")
            Button("Cancelar", role: .cancel) {}
        }
    }

    private func check(_ done: Bool) {
        if !done { toast.show(.warning("No pude guardar el borrado. Inténtalo de nuevo.")) }
    }
}
