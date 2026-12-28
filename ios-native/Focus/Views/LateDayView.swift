import SwiftUI

/// «Se me atrasó todo»: cómo puede quedar lo que falta de hoy. Se ajusta tocando y se acepta de una vez.
struct LateDayView: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var pace: LateDay.Pace
    @State private var choices: [UUID: LateDay.Choice] = [:]
    @State private var now = NovaResponder.referenceNow
    @State private var isSettled = false
    @AppStorage(LateDayStart.closedKey) private var closedOn = 0.0

    init(start: LateDayStart) {
        _pace = State(initialValue: start.pace)
        _choices = State(initialValue: Dictionary(uniqueKeysWithValues: start.keeps.map { ($0, .keep) }))
    }

    var body: some View {
        let plan = store.lateDay(pace, choices: choices, now: now)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    heading(plan)
                    if plan.items.isEmpty { promises }
                    section("Hoy", plan.today, of: plan)
                    ForEach(days(plan.later), id: \.self) { day in
                        section(FreeTimeView.dayName(day), plan.later.filter { Calendar.current.isDate($0.slot.start, inSameDayAs: day) }, of: plan)
                    }
                    section("Hoy no alcanza", plan.skipped, of: plan)
                    section("Hecho", plan.finished, of: plan)
                    section("Más temprano", plan.earlier, of: plan, note: "Las doy por hechas. Si te faltó alguna, súmala.")
                }
                // Con poco que mostrar, la hoja sigue ocupando todo el ancho.
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
                .animation(reduceMotion ? nil : .snappy(duration: 0.38), value: plan)
            }
            .modifier(ReadableTitleBar())
            .background { FocusAmbientBackground(intensity: 0.55) }
            .safeAreaInset(edge: .bottom, spacing: 0) { confirm(plan) }
            .navigationTitle("Se me atrasó todo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Cerrar").accessibilityIdentifier("late.close")
                }
            }
        }
        .tint(Theme.Colors.focusAccent)
        .onDisappear { if !isSettled { closedOn = now.timeIntervalSinceReferenceDate } }
        // Con la hoja abierta el tiempo sigue pasando: la propuesta siempre parte de ahora.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                now = NovaResponder.referenceNow
            }
        }
    }

    private func heading(_ plan: LateDay) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TurningText(plan.headline)
                .font(.title2.weight(.semibold)).tracking(-0.4).foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("late.headline")
            TurningText(plan.detail())
                .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                .accessibilityIdentifier("late.detail")
            if plan.hasSomethingToMove { pacePicker.padding(.top, 6) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Con el día vacío no hay nada que ordenar: cuenta qué va a hacer cuando haga falta.
    private var promises: some View {
        VStack(spacing: 0) {
            promise("arrow.down", "Lo tuyo se corre, en el mismo orden.")
            FocusDivider.row()
            promise("person.2", "Lo que tiene su hora no se toca.")
            FocusDivider.row()
            promise("calendar", "Lo que no alcance pasa a otro día.")
        }
        .focusPanel()
    }

    private func promise(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.subheadline).foregroundStyle(Theme.Colors.focusAccent).iconColumn(26).accessibilityHidden(true)
            Text(text).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 14)
    }

    /// El menú va encima de la pastilla, sin dibujar nada: iOS 26 muestra lo que abrió un menú con el tamaño que tenía antes
    /// de elegir, y por un segundo y medio la frase nueva se veía recortada.
    private var pacePicker: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return HStack(spacing: 8) {
            Image(systemName: "clock")
            TurningText(pace.label)
            Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(Theme.Colors.focusAccent)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(minHeight: 44)
        .background(Theme.Colors.focusAccentSoft, in: shape)
        .geometryGroup()
        .accessibilityHidden(true)
        .overlay {
            Menu {
                Section("Retomo") { ForEach(LateDay.Pace.resumes, id: \.self, content: option) }
                Section("Correr todo lo mío") { ForEach(LateDay.Pace.pushes, id: \.self, content: option) }
            } label: { Color.clear.contentShape(shape) }
                .accessibilityLabel(pace.label)
                .accessibilityIdentifier("late.pace")
        }
    }

    @ViewBuilder private func option(_ choice: LateDay.Pace) -> some View {
        Button { choose(choice) } label: {
            if choice == pace { Label(choice.option, systemImage: "checkmark") } else { Text(choice.option) }
        }
    }

    private func choose(_ choice: LateDay.Pace) {
        HapticManager.shared.tick()
        pace = choice
    }

    @ViewBuilder private func section(_ title: String, _ items: [LateDay.Item], of plan: LateDay, note: String? = nil) -> some View {
        if !items.isEmpty {
            // La hora más larga reserva el ancho de todas: los nombres empiezan a la misma altura.
            let widest = items.map(\.slot.start).max { Self.hour($0).count < Self.hour($1).count }
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).focusSectionTitle().accessibilityAddTraits(.isHeader)
                    if let note { Text(note).font(.footnote).foregroundStyle(Theme.Colors.textSecondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        row(item, of: plan, widest: widest)
                            .overlay(alignment: .bottom) { if index < items.count - 1 { FocusDivider.row() } }
                            .transition(Self.makesRoom)
                    }
                }
                .focusPanel()
            }
            .transition(Self.makesRoom)
        }
    }

    /// Lo que cambia de lugar se va de inmediato y llega cuando lo demás ya se corrió: las que suben pasaban sobre su nombre.
    private static var makesRoom: AnyTransition { .asymmetric(insertion: .page(), removal: .givesItsPlace) }

    private func row(_ item: LateDay.Item, of plan: LateDay, widest: Date?) -> some View {
        let huge = dynamicTypeSize.isAccessibilitySize, isMoved = item.slot.start != item.event.startTime
        let layout = huge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return HStack(alignment: .center, spacing: 4) {
            layout {
                ZStack(alignment: .leading) {
                    if let widest, !huge { Text(Self.hour(widest)).hidden().accessibilityHidden(true) }
                    Text(Self.hour(item.slot.start)).contentTransition(.numericText())
                }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(isMoved ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                // Con la letra más grande y un iPhone angosto, «12:45 p. m.» se achica un poco en vez de cortarse.
                .lineLimit(1).minimumScaleFactor(huge ? 0.6 : 1).fixedSize(horizontal: !huge, vertical: false)
                if !huge { ActivityArtView(art: item.event.art, tint: item.event.artColor) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.event.title).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    TurningText(plan.caption(item), hasParts: true).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("late.item.\(item.event.title)")
            choicesMenu(plan.options(item), for: item)
        }
        .padding(.leading, 14).padding(.vertical, 12)
        .padding(.trailing, item.canMove ? 2 : 14)
    }

    @ViewBuilder private func choicesMenu(_ options: [LateDay.Option], for item: LateDay.Item) -> some View {
        if !options.isEmpty {
            Menu {
                ForEach(options) { option in
                    Button(option.title, systemImage: option.symbol) {
                        HapticManager.shared.tick()
                        choices[item.id] = option.choice
                    }
                }
            } label: {
                Image(systemName: "ellipsis").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textSecondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Decidir sobre \(item.event.title)")
            .accessibilityIdentifier("late.options.\(item.event.title)")
        }
    }

    private func confirm(_ plan: LateDay) -> some View {
        Button {
            guard plan.changes > 0 else { return dismiss() }
            if store.applyLateDay(plan) { isSettled = true; dismiss() } else { toast.show(.warning("No pude guardar los cambios. Inténtalo de nuevo.")) }
        } label: { TurningText(plan.changes > 0 ? "Dejar mi día así" : "Listo") }
            .buttonStyle(FocusPrimaryButtonStyle())
            .accessibilityIdentifier("late.apply")
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8)
            .focusBottomFade()
    }

    private func days(_ items: [LateDay.Item]) -> [Date] { Set(items.map { Calendar.current.startOfDay(for: $0.slot.start) }).sorted() }
    private static func hour(_ date: Date) -> String { date.formatted(.dateTime.hour().minute()) }
}
