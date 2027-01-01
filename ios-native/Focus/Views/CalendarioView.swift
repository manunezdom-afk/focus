import SwiftUI

struct CalendarioView: View {
    @ObservedObject private var look = FocusLook.shared
    @ObservedObject private var clock = DayClock.shared
    /// Semana y Mes muestran lo ocupado; Libre, cuándo hay tiempo y qué cabe. No hay un modo
    /// «Día»: repetía lo de Hoy y lo del día elegido en Semana (pedido del dueño, 23-12-2026).
    enum ViewMode: String, CaseIterable, Identifiable {
        case week, month, free
        var id: String { rawValue }
        var label: String {
            switch self {
            case .week: return "Semana"
            case .month: return "Mes"
            case .free: return "Libre"
            }
        }
    }

    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @EnvironmentObject private var nav: NavigationCoordinator
    @State private var selectedDate: Date = DayClock.shared.today
    /// Qué día era hoy la última vez que se miró.
    @State private var seenToday = DayClock.shared.today
    @State private var viewMode: ViewMode = .week
    @State private var creating: NewEvent?
    @State private var editingEvent: FocusEvent? = nil
    /// Lo que se repite pregunta antes de borrarse: ¿ese día, o también los que siguen?
    @State private var deletingSeries: FocusEvent?
    @State private var isAsking = false
    @State private var height: CGFloat = 600
    /// La agenda al enviar algo desde la barra: con lo que cambie se sabe qué día mostrar.
    @State private var agendaBefore: [UUID: Date]?
    /// Cuántas veces tocó «Agenda» estando ahí: la tira de días y el mes también vuelven, aunque el día elegido ya fuera hoy.
    @State private var returns = 0
    /// Cuántas veces se fue a otra pestaña.
    @State private var visit = 0
    /// El mes que se está mirando en «Mes».
    @State private var shownMonth = DayClock.shared.today

    private struct NewEvent: Identifiable {
        let id = UUID()
        let date: Date
        /// El rato libre que tocó.
        var slot: DateInterval?
    }

    private var displayEvents: [FocusEvent] {
        store.eventsFor(date: selectedDate).filter { $0.status != .cancelled }
    }

    private func eventsCount(for date: Date) -> Int {
        store.eventsFor(date: date).filter { $0.status != .cancelled }.count + store.allDay(on: date).count
    }

    private static let day = "agenda.day"
    private static let top = "agenda.top"
    @Namespace private var week
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ZStack {
                FocusAmbientBackground(intensity: 0.5)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                        if let error = store.localSaveError {
                            Label(error, systemImage: "exclamationmark.circle")
                                .foregroundStyle(Theme.Colors.danger)
                                .padding(.horizontal, Theme.Spacing.xl)
                                .accessibilityIdentifier("agenda.saveError")
                        }
                        FocusPageIntro(title: "Agenda", subtitle: viewMode == .free ? "Tu tiempo libre" : viewMode == .month ? monthTally : monthYearLabel)
                            .id(Self.top)
                            .padding(.horizontal, Theme.Spacing.xl)

                        modePicker
                            .padding(.horizontal, Theme.Spacing.xl)

                        Group {
                            switch viewMode {
                            case .week:
                                weekMode
                            case .month:
                                monthMode
                            case .free:
                                FreeTimeView(onPick: { creating = NewEvent(date: $0.start, slot: $0) }, onCover: { isAsking = $0 })
                                    .padding(.horizontal, Theme.Spacing.xl)
                            }
                        }
                        .transition(.page())

                        Spacer(minLength: Theme.Spacing.bottomBarSafety)
                    }
                }
                // Al irse, la lista se arma de nuevo: desde arriba, con la tira y el mes en hoy. Subirla con `scrollTo` no
                // bastaba en iOS 17: si antes de volver cambiaba el día, seguía a media lista (`startsNewDays`).
                .id(visit)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CaptureDock(tab: .calendario, surface: "agenda", height: height,
                            isCovered: creating != nil || editingEvent != nil || isAsking,
                            onFocusChange: { if $0 { showDay(proxy) } },
                            onSend: { agendaBefore = startTimes })
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .onChange(of: store.homeReply?.id) { _, id in if id != nil { followAnswer() } }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { creating = NewEvent(date: viewMode == .free ? Date() : selectedDate) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Nuevo evento")
                    .accessibilityIdentifier("event.new")
                }
            }
            .sheet(item: $creating) { new in
                NuevoEventoSheet(initialDate: new.date, slot: new.slot) { save($0, isNew: true, $1) }
                .focusPartialSheet([.medium, .large])
            }
            .sheet(item: $editingEvent) { event in
                NuevoEventoSheet(editing: event, rule: store.repeatRule(of: event)) { save($0, isNew: false, $1) }
                .focusPartialSheet([.medium, .large])
            }
            // El día que pidió desde Hoy o al tocar un aviso, también si ya estaba en Agenda:
            // en Semana si está en la tira; si no, en Mes.
            .onChange(of: nav.pendingCalendarDate, initial: true) { _, pending in
                guard let pending else { return }
                let day = Calendar.current.startOfDay(for: pending)
                withAnimation(.easeInOut(duration: 0.22)) {
                    selectedDate = day
                    viewMode = dayOffsets.contains(daysAway(day)) ? .week : .month
                }
                // Llegó por un aviso, en la mañana: ese día manda sobre partir en hoy.
                seenToday = clock.today
                nav.pendingCalendarDate = nil
            }
            // Quien vuelve a Agenda la encuentra en hoy. Se arregla cuando ya no se ve, así que al volver está puesta.
            .onChange(of: nav.agendaReturn, initial: true) { _, way in
                guard let way else { return }
                nav.agendaReturn = nil
                seenToday = clock.today
                switch way {
                case .left:
                    selectedDate = clock.today
                    visit += 1
                case .tapped:
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                        selectedDate = clock.today
                        returns += 1
                        proxy.scrollTo(Self.top, anchor: .bottom)
                    }
                }
            }
            // Con Focus en pausa desde ayer, la agenda seguía en el día de ayer.
            .onChange(of: clock.today) { _, today in
                guard seenToday != today else { return }
                selectedDate = clock.day(showing: selectedDate, whenTodayWas: seenToday)
                seenToday = today
            }
            .startsNewDays(at: Self.top, in: proxy)
            }
            .redrawn(for: look)
        }
    }

    private func save(_ event: FocusEvent, isNew: Bool, _ how: FocusDataStore.EventSave) -> Bool {
        let undo = store.pendingChange?.id
        guard store.save(event, isNew: isNew, how) else { return false }
        // Con «Deshacer» a la vista ya se lee qué pasó.
        if store.pendingChange?.id == undo { toast.success(isNew ? "Evento creado" : "Evento actualizado") }
        var day = event.startTime
        // «De lunes a viernes», creado un sábado, parte el lunes.
        if case .series(let every?, _) = how { day = every.first(from: day) ?? day }
        selectedDate = Calendar.current.startOfDay(for: day)
        return true
    }

    private func delete(_ event: FocusEvent) {
        guard store.repeatRule(of: event) == nil else { return deletingSeries = event }
        if store.deleteEventWithUndo(event.id) == nil { toast.show(.warning("No pude guardar el borrado. Inténtalo de nuevo.")) }
    }

    private var startTimes: [UUID: Date] {
        Dictionary(store.events.filter { $0.status != .cancelled }.map { ($0.id, $0.startTime) }, uniquingKeysWith: { first, _ in first })
    }

    /// Lo que se pidió desde aquí quedó en otro día: la agenda va a ese día, igual que al crearlo a mano.
    private func followAnswer() {
        guard let before = agendaBefore, nav.bar.askedFrom == .calendario, nav.selectedTab == .calendario else { return }
        let now = startTimes
        agendaBefore = now
        guard let start = now.filter({ before[$0.key] != $0.value }).map(\.value).min() else { return }
        let day = Calendar.current.startOfDay(for: start)
        guard day != selectedDate else { return }
        withAnimation(.easeInOut(duration: 0.22)) {
            selectedDate = day
            if viewMode == .week, !dayOffsets.contains(daysAway(day)) { viewMode = .month }
        }
    }

    /// Con el teclado abierto queda poco espacio: se ve el día elegido, no el título.
    private func showDay(_ proxy: ScrollViewProxy) {
        guard viewMode != .free else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeInOut(duration: 0.22)) { proxy.scrollTo(Self.day, anchor: .top) }
        }
    }

    // MARK: - Mode picker

    private var modePicker: some View {
        Picker("Vista de agenda", selection: $viewMode) {
            ForEach(ViewMode.allCases) { Text($0.label).tag($0) }
        }
        .pickerStyle(.segmented)
        .frame(minHeight: 44)
        .accessibilityIdentifier("agenda.mode")
    }

    // MARK: - Modes

    /// Modo "Semana": selector de 14 días + detalle del día seleccionado.
    private var weekMode: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            weekSelector
            dateDetailHeader
                .padding(.horizontal, Theme.Spacing.xl)
            dayContent
                .padding(.horizontal, Theme.Spacing.xl)
        }
    }

    /// Modo "Mes": grilla mensual con puntos en días con eventos.
    private var monthMode: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            MonthGridView(
                today: clock.today,
                anchorDate: selectedDate,
                returns: returns,
                eventsCount: { eventsCount(for: $0) },
                isSelected: { Calendar.current.isDate($0, inSameDayAs: selectedDate) },
                onTapDay: { date in
                    HapticManager.shared.tick()
                    selectedDate = Calendar.current.startOfDay(for: date)
                },
                // Lo que se repite está puesto un mes adelante; al mirar más lejos, también.
                onShowMonth: { month in
                    shownMonth = month
                    if let next = Calendar.current.date(byAdding: .month, value: 1, to: month) { store.fillSeries(through: next) }
                }
            )
            .padding(.horizontal, Theme.Spacing.xl)

            // Resumen del día seleccionado debajo de la grilla.
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                dateDetailHeader
                dayContent
            }
            .padding(.horizontal, Theme.Spacing.xl)
        }
    }

    // MARK: - Header

    private var monthYearLabel: String {
        DateFormatters.capitalizeFirst(DateFormatters.monthYear.string(from: selectedDate))
    }

    /// En «Mes» su nombre ya está en la grilla: arriba va cuánto tiene.
    private var monthTally: String {
        guard let month = Calendar.current.dateInterval(of: .month, for: shownMonth) else { return monthYearLabel }
        let timed = store.agendaWithSystemEvents.filter { $0.status != .cancelled && $0.startTime >= month.start && $0.startTime < month.end }
        let whole = store.allDayEvents.filter { $0.startTime < month.end && ($0.endTime ?? $0.startTime) > month.start }
        let tally = Self.tally(timed.count + whole.count)
        // Con letra muy grande ocupaba dos líneas y, en un iPhone chico, la grilla quedaba fuera de la pantalla.
        return typeSize.isAccessibilitySize ? tally : "\(tally) en \(DateFormatters.month.string(from: month.start))"
    }

    // MARK: - Day detail

    private var dateDetailHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            TurningText(dayName).focusSectionTitle()
                .accessibilityAddTraits(.isHeader)
            TurningText(dayMetadataLabel)
                .font(Theme.Typography.subhead)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .id(Self.day)
    }

    private var dayName: String {
        if daysAway(selectedDate) == 0 { return "Hoy" }
        if daysAway(selectedDate) == 1 { return "Mañana" }
        return DateFormatters.capitalizeFirst(DateFormatters.weekdayDay.string(from: selectedDate))
    }

    /// «1 evento», «3 eventos». También se lee en voz alta en cada día.
    static func tally(_ count: Int) -> String { count == 0 ? "Sin eventos" : count == 1 ? "1 evento" : "\(count) eventos" }

    /// Cantidad y duración total de los eventos del día.
    private var dayMetadataLabel: String {
        let events = displayEvents, whole = store.allDay(on: selectedDate).count
        if events.isEmpty { return whole == 0 ? Self.tally(0) : whole == 1 ? "1 evento, todo el día" : "\(whole) eventos, todo el día" }
        let eventStr = Self.tally(events.count)

        let totalMins = events.reduce(0) { acc, e in
            guard let end = e.endTime else { return acc }
            return acc + Int(end.timeIntervalSince(e.startTime) / 60)
        }
        guard totalMins > 0 else { return eventStr }

        return "\(eventStr) · \(FreeTime.length(totalMins)) en agenda"
    }

    /// Lo del día que estaba se va antes de que llegue lo del nuevo: con los dos a la vez se cruzaban nombres y horas.
    /// Entre dos días libres no cambia nada.
    private var dayContent: some View {
        let events = displayEvents, whole = store.allDay(on: selectedDate)
        return Turning(events.isEmpty && whole.isEmpty ? nil : Calendar.current.startOfDay(for: selectedDate)) {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            ForEach(whole) { wholeDay($0).transition(.asymmetric(insertion: .page(), removal: .givesItsPlace)) }
            if events.isEmpty {
                EmptyStateView(
                    symbol: "calendar",
                    title: whole.isEmpty ? "Día libre" : "Nada con hora",
                    actionLabel: "Nuevo evento",
                    action: { creating = NewEvent(date: selectedDate) }
                )
                // Con algo de todo el día arriba, el botón igual queda a la vista.
                .frame(minHeight: whole.isEmpty ? 240 : nil)
            } else {
                // Una sola tarjeta, con una línea entre lo uno y lo otro, como en Hoy y en Tareas. Lo que se borra deja su lugar
                // y lo demás sube; lo que vuelve espera a que se lo hagan.
                VStack(spacing: 0) {
                    ForEach(events) { event in
                        VStack(spacing: 0) {
                            if event.id != events.first?.id { FocusDivider.row(typeSize.isAccessibilitySize ? 18 : CalendarEventCard.name) }
                            row(event)
                        }
                        .transition(.asymmetric(insertion: .page(), removal: .givesItsPlace))
                    }
                }
                .focusPanel()
                .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: events.map(\.id))
            }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: whole.map(\.id))
        }
    }

    /// Lo que dura todo el día, en una línea. Se puede sacar de Focus, como cualquier evento del calendario.
    private func wholeDay(_ event: FocusEvent) -> some View {
        HStack(spacing: 0) {
            AllDayLine(events: [event]).frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                Button("Eliminar de Focus", systemImage: "trash", role: .destructive) { delete(event) }
            } label: {
                MoreMark()
            }
            .accessibilityLabel("Opciones de \(event.title)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("agenda.allDay")
    }

    private func mark(_ event: FocusEvent, done: Bool) {
        let saved = withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { done ? store.completeEvent(event) : store.reopenEvent(event) }
        if !saved { toast.show(.warning("No pude guardar el cambio. Inténtalo de nuevo.")) }
    }

    private func row(_ event: FocusEvent) -> some View {
        let way = store.destination(of: event)
        // Los del calendario del iPhone se abren, cambian y
        // eliminan aquí mismo; en el Calendario siguen intactos.
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button { editingEvent = event } label: { CalendarEventCard(event: event, placeFollows: way != nil).contentShape(Rectangle()) }
                    .buttonStyle(.focusPress)
                    .accessibilityIdentifier("event.edit.\(event.id.uuidString)")

                Menu {
                    Button("Editar", systemImage: "pencil") { editingEvent = event }
                    if event.effectiveSource == .local || event.isDelivery {
                        if event.status == .done { Button("Volver a pendiente", systemImage: "arrow.uturn.backward") { mark(event, done: false) } }
                        else { Button("Completar", systemImage: "checkmark.circle") { mark(event, done: true) } }
                    }
                    Button(event.outsideName != nil ? "Eliminar de Focus" : "Eliminar",
                           systemImage: "trash", role: .destructive) { delete(event) }
                } label: {
                    MoreMark()
                }
                .accessibilityLabel("Opciones de \(event.title)")
                .accessibilityIdentifier("event.options.\(event.id.uuidString)")
            }
            .padding(.trailing, 4)
            if let way {
                PlaceLine(event: event, place: way)
                    .padding(.leading, typeSize.isAccessibilitySize ? 18 : CalendarEventCard.name).padding(.trailing, 14).padding(.bottom, 14)
            }
            if let link = event.link {
                EventLinkButton(link: link)
                    .padding(.leading, typeSize.isAccessibilitySize ? 14 : CalendarEventCard.name).padding(.trailing, 14).padding(.bottom, 14)
            }
        }
        .asksWhichToDelete($deletingSeries, of: event)
    }

    // MARK: - Week selector

    private var weekSelector: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(dayOffsets, id: \.self) { offset in
                        let cal = Calendar.current
                        let date = cal.date(byAdding: .day, value: offset, to: clock.today) ?? clock.today
                        DayPill(
                            date: date,
                            isToday: offset == 0,
                            isSelected: cal.isDate(date, inSameDayAs: selectedDate),
                            eventsCount: eventsCount(for: date),
                            space: week
                        ) {
                            withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.84)) {
                                selectedDate = cal.startOfDay(for: date)
                            }
                            HapticManager.shared.tick()
                        }
                        .id(offset)
                    }
                }
                .padding(.vertical, 2)
            }
            // De borde a borde: los días que siguen se desvanecen en vez de cortarse. Del que quedó atrás no asoma su número.
            .contentMargins(.horizontal, Theme.Spacing.xl, for: .scrollContent)
            .scrollClipDisabled()
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Theme.Spacing.xl)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: Theme.Spacing.xl)
                }
                // Más alto que la tira: la sombra del día elegido no se corta.
                .padding(.vertical, -16)
            }
            .onAppear {
                let away = daysAway(selectedDate), isElsewhere = away != 0 && dayOffsets.contains(away)
                proxy.scrollTo(isElsewhere ? away : 0, anchor: isElsewhere ? .center : .leading)
            }
            // También si vuelve a hoy: con la tira en otra semana, «Hoy» quedaba sin su día a la vista.
            .onChange(of: selectedDate) { _, day in
                let away = daysAway(day)
                guard dayOffsets.contains(away) else { return }
                withAnimation(.easeInOut(duration: 0.22)) { proxy.scrollTo(away) }
            }
            .onChange(of: returns) { proxy.scrollTo(0, anchor: .leading) }
        }
    }

    private func daysAway(_ day: Date) -> Int { Calendar.current.days(from: clock.today, to: day) }

    private var dayOffsets: [Int] {
        Array(-2...11)
    }

}

// MARK: - Day pill

struct DayPill: View {
    let date: Date
    let isToday: Bool
    let isSelected: Bool
    let eventsCount: Int
    /// El fondo del elegido es uno solo: se desliza de un día a otro.
    let space: Namespace.ID
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var width = 52.0
    @ScaledMetric(relativeTo: .body) private var height = 76.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Button(action: action) {
            VStack(spacing: 5) {
                Text(DateFormatters.weekdayShort.string(from: date))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isSelected ? .white : Theme.Colors.textSecondary)
                Text("\(Calendar.current.component(.day, from: date))")
                    .font(.title3.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(isSelected ? .white : isToday ? Theme.Colors.focusAccent : Theme.Colors.textPrimary)
                DayLoad(count: eventsCount, tint: isSelected ? .white : Theme.Colors.focusAccent)
            }
            .frame(width: width, height: height)
            .background {
                if isSelected {
                    shape.fill(Theme.Colors.actionGradient)
                        .shadow(color: Theme.Colors.actionFill.opacity(0.24), radius: 8, y: 3)
                        .matchedGeometryEffect(id: "day", in: space)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.focusPress)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(CalendarioView.tally(eventsCount))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("agenda.day.\(Int(Calendar.current.startOfDay(for: date).timeIntervalSince1970))")
    }
}

/// Un punto por actividad, hasta tres: de un vistazo se ve qué día está cargado.
private struct DayLoad: View {
    let count: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(1, min(count, 3)), id: \.self) { _ in
                Circle().fill(count > 0 ? tint : .clear).frame(width: 4, height: 4)
            }
        }
    }
}

// MARK: - Event card

private struct CalendarEventCard: View {
    /// Dónde empieza el nombre: a la misma distancia del borde que en Hoy y en Tareas.
    static let name: CGFloat = 60
    let event: FocusEvent
    /// El lugar va debajo de la tarjeta, con su propio toque.
    var placeFollows = false
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Con letra muy grande el dibujo va arriba: al lado partía las palabras.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Self.name - 42))
    }

    private var isDone: Bool { event.status == .done }

    private var time: some View {
        Text(event.timeRangeLabel).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.Colors.textSecondary)
    }

    @ViewBuilder private var length: some View {
        let rule = store.repeatRule(of: event)
        if event.durationLabel != nil || rule != nil {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let duration = event.durationLabel { Text(duration).font(.caption).foregroundStyle(Theme.Colors.textSecondary) }
                RepeatMark(rule: rule)
            }
        }
    }

    var body: some View {
        layout {
            ActivityArtView(art: event.art, tint: event.artColor, size: 24)
                .opacity(isDone ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 4) {
                // Si no caben lado a lado, cuánto dura va debajo: la hora se partía, y con letra muy grande el punto de «a. m.» caía solo.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) { time.fixedSize(); length.fixedSize() }
                    VStack(alignment: .leading, spacing: 2) { time.fixedSize(horizontal: false, vertical: true); length }
                }
                Text(event.title)
                    .font(.body.weight(.medium))
                    .strikethrough(event.status == .done)
                if let subtitle = event.subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                }
                if !placeFollows, let place = event.shownPlace { ActivityNote(place, "mappin") }
                if event.awaitsReply == true { ActivityNote("Invitación sin responder", "envelope") }
                if event.status == .done { ActivityNote("Completado", "checkmark.circle") }
                AlertNotes(event: event)
                if let note = store.alarmNote(for: event) {
                    Text(note).font(.caption).foregroundStyle(Theme.Colors.warning)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Theme.Colors.textPrimary)
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 18).padding(.top, dynamicTypeSize.isAccessibilitySize ? 16 : 12)
        .padding(.bottom, placeFollows ? 5 : dynamicTypeSize.isAccessibilitySize ? 16 : 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Abre el evento para verlo o editarlo")
    }
}

// MARK: - Sheet de nuevo evento (reusable desde Nova/Mi Día)

struct NuevoEventoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject private var store: FocusDataStore
    private let original: FocusEvent?
    /// Cómo se repetía al abrirla.
    private let savedRepeats: RepeatChoice
    let onSave: (FocusEvent, FocusDataStore.EventSave) -> Bool
    @State private var title: String
    @State private var location: String
    @State private var suggested: UUID?
    @State private var notes: String
    @State private var startTime: Date
    @State private var endTime: Date
    @State private var hasEndTime: Bool
    @State private var section: EventSection
    /// En un evento nuevo el tipo sigue al título («Fútbol» → Entrenamiento)
    /// hasta que la persona elige uno a mano.
    @State private var sectionChosen = false
    /// nil: la persona no ha tocado el aviso.
    @State private var reminder: Int?
    @State private var alarm: Bool
    /// Lo que recuerda su aviso: «Llevar la toalla».
    @State private var alertText: String
    @State private var completed: Bool
    @State private var repeats: RepeatChoice
    @State private var isAskingWhich = false
    @State private var saveError: String?
    @State private var saved = false
    @FocusState private var titleFocused: Bool

    init(initialDate: Date, slot: DateInterval? = nil, onSave: @escaping (FocusEvent, FocusDataStore.EventSave) -> Bool) {
        self.init(original: nil, rule: nil, initialDate: initialDate, slot: slot, onSave: onSave)
    }

    init(editing event: FocusEvent, rule: RepeatRule?, onSave: @escaping (FocusEvent, FocusDataStore.EventSave) -> Bool) {
        self.init(original: event, rule: rule, initialDate: event.startTime, onSave: onSave)
    }

    private init(original: FocusEvent?, rule: RepeatRule?, initialDate: Date, slot: DateInterval? = nil,
                 onSave: @escaping (FocusEvent, FocusDataStore.EventSave) -> Bool) {
        self.original = original
        self.onSave = onSave
        savedRepeats = RepeatChoice(rule, on: initialDate)
        let calendar = Calendar.current
        let now = Date()
        let defaultStart: Date
        if calendar.isDateInToday(initialDate) {
            defaultStart = Date(timeIntervalSince1970: ceil(now.timeIntervalSince1970 / 900) * 900)
        } else {
            defaultStart = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: initialDate) ?? initialDate
        }
        let start = original?.startTime ?? slot?.start ?? defaultStart
        _title = State(initialValue: original?.title ?? "")
        _location = State(initialValue: original?.location ?? "")
        _notes = State(initialValue: original?.notes ?? "")
        _startTime = State(initialValue: start)
        _endTime = State(initialValue: original?.endTime ?? slot?.end ?? start.addingTimeInterval(3600))
        _hasEndTime = State(initialValue: original.map { $0.endTime != nil && !$0.displayAsPointInTime } ?? true)
        _section = State(initialValue: original?.section ?? .personal)
        _alarm = State(initialValue: original?.alarm == true)
        _alertText = State(initialValue: original?.alertNotes.first ?? "")
        _completed = State(initialValue: original?.status == .done)
        _repeats = State(initialValue: savedRepeats)
    }

    var body: some View {
        NavigationStack {
            FocusForm {
                if let saveError {
                    Section {
                        Label(saveError, systemImage: "exclamationmark.circle")
                            .foregroundStyle(Theme.Colors.danger)
                            .accessibilityIdentifier("event.saveError")
                    }
                }
                if let link = original?.link {
                    Section {
                        EventLinkButton(link: link)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }
                Section("Qué tienes planeado") {
                    HStack(spacing: 12) {
                        TextField(dynamicTypeSize.isAccessibilitySize ? "Título" : "Título del evento", text: $title, axis: .vertical)
                            .lineLimit(1...5)
                            .titleField($title, focused: $titleFocused)
                            .accessibilityIdentifier("event.title")
                        // Cambia mientras se escribe.
                        let art = ActivityArt.of(title, kind: section.rawValue)
                        ActivityArtView(art: art, tint: art.color(or: section.color), size: 24)
                    }
                    // Completado por error no había cómo volver atrás, y ya no avisaba.
                    if original?.status == .done {
                        Toggle("Completado", isOn: $completed)
                            .accessibilityIdentifier("event.completed")
                    }
                }

                Section {
                    DateRow("Inicio", longest: "Término") {
                        DatePicker("Inicio", selection: $startTime, displayedComponents: [.date, .hourAndMinute])
                            .accessibilityIdentifier("event.start")
                    }
                    // La duración se conserva: pasar una cena a las 18:00 no puede
                    // dejar el término a las 10:00 y «Guardar» apagado.
                    .onChange(of: startTime) { before, now in
                        endTime = Self.end(endTime, whenStartMovesFrom: before, to: now)
                    }
                    Toggle("Hora de término", isOn: $hasEndTime)
                        .accessibilityIdentifier("event.hasEndTime")
                    if hasEndTime {
                        DateRow("Término") {
                            DatePicker("Término", selection: $endTime, displayedComponents: [.date, .hourAndMinute])
                                .accessibilityIdentifier("event.end")
                        }
                        if endTime <= startTime {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("El término debe ser después del inicio.")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.Colors.danger)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("event.dateError")
                                // De 10 de la noche a 4 de la mañana: hay que cambiarle también el día, y no se nota.
                                if let next = Self.nextDay(endTime, after: startTime) {
                                    Button { withAnimation(Theme.Motion.easeInOutStandard) { endTime = next } } label: {
                                        Text("Que termine \(DateFormatters.dayWords(next))").font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                                            .fixedSize(horizontal: false, vertical: true).focusTapTarget()
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityIdentifier("event.endNextDay")
                                }
                            }
                        }
                    }
                } header: {
                    Text("Cuándo")
                } footer: {
                    if let name = original?.outsideName {
                        Text("Viene de \(name). Lo que cambies queda en Focus; allá no se modifica.".replacingOccurrences(of: "de el ", with: "del "))
                            .accessibilityIdentifier("event.fromIPhone")
                    }
                }

                // Lo de otro calendario se repite allá.
                if original?.outsideName == nil { RepeatSection(choice: $repeats, day: startTime) }

                Section {
                    ChoiceRow("Aviso", reminderChoices, selection: reminderBinding, label: reminderLabel)
                        .accessibilityIdentifier("event.reminder")
                    if original?.alertNotes.count == 1, reminderSelection != Self.noAlert, !alarm {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: "text.bubble").font(.footnote).foregroundStyle(Theme.Colors.textSecondary).accessibilityHidden(true)
                            TextField("Qué recordar en el aviso", text: $alertText, axis: .vertical)
                                .lineLimit(1...3)
                                .accessibilityLabel("Qué recordar en el aviso")
                                .accessibilityIdentifier("event.alertText")
                        }
                    }
                    if reminderSelection != Self.noAlert {
                        Toggle("Que suene como alarma", isOn: alarmBinding)
                            .accessibilityIdentifier("event.alarm")
                    }
                } footer: {
                    if let alertFootnote { Text(alertFootnote).accessibilityIdentifier("event.alertNote") }
                }

                Section("Detalles") {
                    ChoiceRow("Tipo", EventSection.allCases, selection: Binding(get: { section }, set: { section = $0; sectionChosen = true })) { $0.displayName }
                    .accessibilityIdentifier("event.section")
                    .onChange(of: title) { _, value in
                        guard original == nil, !sectionChosen else { return }
                        section = NovaResponder.guessSection(for: value) ?? .personal
                    }
                    PlaceField(text: $location, last: $suggested)
                    if let original, original.location == location, let place = store.destination(of: original) {
                        RouteButton(place: place) {
                            Label(store.routeWords, systemImage: RouteApp.symbol).foregroundStyle(Theme.Colors.focusAccent)
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("event.location.route")
                    }
                    TextField("Notas (opcional)", text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                        .accessibilityIdentifier("event.notes")
                }
            }
            .showsSuggestions(upTo: suggested)
            .scrollDismissesKeyboard(.immediately)
            .focusSheetTitle(original == nil ? "Nuevo evento" : "Editar evento")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .accessibilityIdentifier("event.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                        .disabled(!canSave)
                        .accessibilityIdentifier("event.save")
                }
            }
        }
        // Un gesto hacia abajo cerraba la hoja y borraba lo escrito. «Cancelar» sigue cerrando.
        .interactiveDismissDisabled(hasChanges)
        .opensRoutes()
        .alert("«\(original?.title ?? "")» se repite. ¿Qué cambio?", isPresented: $isAskingWhich) {
            Button("Solo este día") { finish(.alone) }.accessibilityIdentifier("event.save.one")
            Button("Este y los que siguen") { finish(following) }.accessibilityIdentifier("event.save.following")
            Button("Cancelar", role: .cancel) {}
        }
    }

    private var hasChanges: Bool {
        guard let original else {
            return [title, notes, location].contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
        return draft != original || reminder != nil || alarm != (original.alarm == true) || repeats != savedRepeats
            || alertText != (original.alertNotes.first ?? "")
    }

    /// Si el término estaba antes del inicio, la persona lo puso primero: ya dijo a qué
    /// hora acaba y no hay una duración que conservar.
    static func end(_ end: Date, whenStartMovesFrom before: Date, to now: Date) -> Date {
        end > before ? end.addingTimeInterval(now.timeIntervalSince(before)) : end
    }

    /// Las 4:00 del mismo día en que empieza a las 22:00: son las del siguiente.
    static func nextDay(_ end: Date, after start: Date, calendar: Calendar = .current) -> Date? {
        guard end < start, calendar.isDate(end, inSameDayAs: start) else { return nil }
        return calendar.date(byAdding: .day, value: 1, to: end)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (!hasEndTime || endTime > startTime)
    }

    // MARK: Aviso

    private static let noAlert = -1
    /// Avisos que no están en la lista («20 minutos antes»): se conservan.
    private static let ownAlerts = -2
    /// Un evento del iPhone que Focus solo muestra: el aviso lo da el Calendario.
    private static let calendarAlert = -3
    private static let leads = [5, 10, 15, 30, 60, 1440]

    /// Lo que muestra la lista sin que la persona haya tocado nada: lo guardado
    /// o, si nadie eligió, el aviso de siempre.
    private var savedReminder: Int {
        if staysInIPhoneCalendar { return Self.calendarAlert }
        let offsets = original?.alertOffsets(standard: store.settings.eventAlerts.offsets) ?? store.settings.eventAlerts.offsets
        if offsets.isEmpty { return Self.noAlert }
        if offsets == [0] { return 0 }
        return offsets.count == 2 && offsets[1] == 0 && Self.leads.contains(offsets[0]) ? offsets[0] : Self.ownAlerts
    }

    private var reminderSelection: Int { reminder ?? savedReminder }

    /// Mientras no se cambie nada más, el evento sigue siendo del otro calendario y Focus no lo
    /// avisa. Decir «10 minutos antes» era prometer un aviso que no llegaba.
    private var staysInIPhoneCalendar: Bool {
        // Lo que llegó con un enlace no está en otra app: lo avisa Focus.
        original?.outsideName != nil && original?.effectiveSource != .ics && !alarm && draft == original
    }

    private var reminderChoices: [Int] {
        (staysInIPhoneCalendar ? [Self.calendarAlert] : []) + [Self.noAlert, 0] + Self.leads
            + (savedReminder == Self.ownAlerts && (original?.alertLabel ?? original?.dueAlertLabel()) != nil ? [Self.ownAlerts] : [])
    }

    private func reminderLabel(_ choice: Int) -> String {
        switch choice {
        case Self.calendarAlert: return "El de tu calendario"
        case Self.noAlert: return "Sin aviso"
        case Self.ownAlerts: return original?.alertLabel ?? original?.dueAlertLabel() ?? ""
        case 0: return "A la hora"
        default: return "\(FocusEvent.leadLabel(choice)) antes y a la hora"
        }
    }

    private var reminderBinding: Binding<Int> {
        Binding(get: { reminderSelection }, set: { value in
            reminder = value == Self.calendarAlert ? nil : value
            if value == Self.noAlert { alarm = false }
        })
    }

    /// Lo que va a pasar de verdad en este iPhone.
    private var alertFootnote: String? {
        let access = AlarmService.shared.access
        if alarm, access == .authorized || access == .notDetermined {
            return "Suena aunque el iPhone esté en silencio, como la alarma del reloj."
        }
        guard alarm || reminderSelection != Self.noAlert else { return nil }
        if reminderSelection == Self.calendarAlert {
            let app = original?.effectiveSource == .google ? "la app Google Calendar, si la tienes" : "el Calendario de tu iPhone, si le pusiste una alerta"
            return "Focus no avisa este evento: lo hace \(app). Si eliges otro aviso, te avisa Focus."
        }
        if !alarm, !store.settings.remindersEnabled { return "No te avisará: los avisos están apagados en Ajustes de Focus." }
        if store.notificationsDenied { return "Focus no tiene permiso de notificaciones en este iPhone." }
        guard alarm else { return nil }
        return access == .denied
            ? "Te llegará una notificación. Para que suene como alarma, permite las alarmas de Focus en Ajustes del iPhone."
            : AlarmService.onlyNotifies + " Desde iOS 26, Focus puede poner una alarma de verdad."
    }

    /// Una alarma suena a la hora, no también 10 minutos antes, salvo que la
    /// persona lo elija después.
    private var alarmBinding: Binding<Bool> {
        Binding(get: { alarm }, set: { value in
            alarm = value
            if value, reminder == nil, original?.reminderOffsets == nil { reminder = 0 }
        })
    }

    /// El evento con lo escrito en la ficha, salvo el aviso y la alarma. Lo que nadie
    /// cambió queda idéntico, también con los espacios que traiga del Calendario.
    private var draft: FocusEvent {
        func clean(_ text: String?) -> String? {
            let value = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
        var event = original ?? FocusEvent(title: clean(title) ?? "", startTime: startTime, section: .personal)
        if clean(title) != clean(original?.title) { event.title = clean(title) ?? "" }
        if clean(notes) != clean(original?.notes) { event.notes = clean(notes) }
        if clean(location) != clean(original?.location) { event.location = clean(location) }
        event.startTime = startTime
        event.section = section
        if original?.status == .done, !completed { event.status = .scheduled }
        let originalHasEnd = original.map { $0.endTime != nil && !$0.displayAsPointInTime } ?? true
        if original == nil || hasEndTime != originalHasEnd || startTime != original?.startTime || (hasEndTime && endTime != original?.endTime) {
            event.endTime = hasEndTime ? endTime : nil
            event.inferredDuration = hasEndTime ? false : true
        }
        return event
    }

    /// Todo lo de la ficha, con el aviso y la alarma.
    private var edited: FocusEvent {
        var event = draft
        // Preserve every untouched field, including completion, links,
        // custom reminder notes, subtitle and external calendar metadata.
        event.reminderNotes = event.alertNotes(saying: alertText)
        if let reminder, reminder != savedReminder {
            let offsets = reminder == Self.noAlert ? [] : reminder == 0 ? [0] : [reminder, 0]
            // Lo que había que recordar pasa al aviso nuevo.
            event.reminderNotes = event.alertNotes(in: offsets)
            event.reminderOffsets = offsets
            if reminder == Self.noAlert { event.isReminder = false }
        }
        if alarm != (original?.alarm == true) { event.alarm = alarm ? true : nil }
        return event
    }

    private var following: FocusDataStore.EventSave {
        .series(repeats.every(from: startTime, was: original?.startTime), until: repeats.until.map { max($0, startTime) })
    }

    /// Un cambio en algo que se repite: ¿solo este día, o también los que siguen? Correr de día algo de todos los
    /// días, o volver a dejarlo pendiente, es siempre de ese día.
    private var asksWhich: Bool {
        guard let original, savedRepeats.kind != .never else { return false }
        var same = edited
        same.status = original.status
        let moved = same.startTime.timeIntervalSince(original.startTime)
        if savedRepeats.kind == .daily, RepeatRule.moment(startTime, on: original.startTime) == original.startTime {
            same.startTime = original.startTime
            same.endTime = same.endTime?.addingTimeInterval(-moved)
        }
        return same != original
    }

    private func save() {
        // Un segundo toque no guarda otra vez: solo cierra.
        guard !saved else { return dismiss() }
        guard canSave else { return }
        if repeats != savedRepeats { finish(following) } else if asksWhich { isAskingWhich = true } else { finish(.alone) }
    }

    private func finish(_ how: FocusDataStore.EventSave) {
        if onSave(edited, how) {
            saved = true
            dismiss()
        } else {
            saveError = "No pudimos guardar el evento. Revisa el espacio disponible e inténtalo de nuevo."
        }
    }
}

// MARK: - Month grid

/// Grilla mensual simple. 7 columnas (L-D), 5-6 filas. Cada celda muestra
/// el día y un punto cobalto si hay eventos. Tap cambia `selectedDate`.
private struct MonthGridView: View {
    let today: Date
    let anchorDate: Date
    /// Cambia cuando toca «Agenda» estando ahí: deja de mirar otro mes.
    let returns: Int
    let eventsCount: (Date) -> Int
    let isSelected: (Date) -> Bool
    let onTapDay: (Date) -> Void
    let onShowMonth: (Date) -> Void

    @State private var monthOffset: Int = 0

    private var calendar: Calendar { Calendar.current }

    private var displayedMonth: Date {
        calendar.date(byAdding: .month, value: monthOffset, to: anchorDate) ?? anchorDate
    }

    private var monthYearLabel: String {
        DateFormatters.capitalizeFirst(DateFormatters.monthYear.string(from: displayedMonth))
    }

    /// Días que se muestran en la grilla: incluye días vacíos al inicio para
    /// alinear el primer día del mes con el día de la semana correspondiente
    /// (L=2 en es_ES). Devuelve nil para celdas vacías.
    private var gridDays: [Date?] {
        let comps = calendar.dateComponents([.year, .month], from: displayedMonth)
        guard let firstOfMonth = calendar.date(from: comps) else { return [] }
        let range = calendar.range(of: .day, in: .month, for: firstOfMonth) ?? 1..<2
        let daysInMonth = range.count

        // Día de la semana del primer día (1 = domingo en Calendar gregoriano,
        // pero queremos lunes-domingo). Ajustamos al estilo es-ES.
        let firstWeekday = calendar.component(.weekday, from: firstOfMonth)
        // weekday: 1=Dom, 2=Lun, 3=Mar, 4=Mié, 5=Jue, 6=Vie, 7=Sáb
        // Queremos columna 0=Lun, 1=Mar, ..., 6=Dom.
        let leadingEmpty = (firstWeekday + 5) % 7   // domingo → 6, lunes → 0

        var days: [Date?] = Array(repeating: nil, count: leadingEmpty)
        for d in 1...daysInMonth {
            if let date = calendar.date(byAdding: .day, value: d - 1, to: firstOfMonth) {
                days.append(date)
            }
        }
        // Completar hasta múltiplo de 7 para que la grilla quede pareja.
        while days.count % 7 != 0 { days.append(nil) }
        return days
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack {
                Text(monthYearLabel)
                    .font(Theme.Typography.bodyBold)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityIdentifier("agenda.monthTitle")
                Spacer()
                Button {
                    HapticManager.shared.tick()
                    monthOffset -= 1
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.focusPress)
                .accessibilityLabel("Mes anterior")
                .accessibilityIdentifier("agenda.previousMonth")
                Button {
                    HapticManager.shared.tick()
                    monthOffset += 1
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.focusPress)
                .accessibilityLabel("Mes siguiente")
                .accessibilityIdentifier("agenda.nextMonth")
            }

            .padding(.leading, 4)

            // Son siete columnas: con letra más grande los números se tocaban y el día elegido se partía en dos.
            Group {
                // Encabezado de días de la semana (L M M J V S D).
                HStack(spacing: 0) {
                    ForEach(Array(["L", "M", "M", "J", "V", "S", "D"].enumerated()), id: \.offset) { _, letter in
                        Text(letter)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.textTertiary)
                            .frame(maxWidth: .infinity)
                    }
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7),
                    spacing: 4
                ) {
                    ForEach(Array(gridDays.enumerated()), id: \.offset) { _, day in
                        monthCell(for: day)
                    }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
        .padding(14)
        .focusPanel()
        // El día también cambia desde fuera: al guardar un evento de otro mes.
        .onChange(of: anchorDate) { monthOffset = 0 }
        .onChange(of: returns) { monthOffset = 0 }
        .onChange(of: displayedMonth, initial: true) { _, month in onShowMonth(month) }
    }

    @ViewBuilder
    private func monthCell(for day: Date?) -> some View {
        if let day = day {
            let count = eventsCount(day)
            let selected = isSelected(day)
            let isToday = calendar.isDate(day, inSameDayAs: today)
            Button {
                // El mes que se ve pasa a ser el del día tocado: sin esto se sumaba dos veces.
                monthOffset = 0
                onTapDay(day)
            } label: {
                VStack(spacing: 2) {
                    Text("\(calendar.component(.day, from: day))")
                        .font(.subheadline.weight(selected || isToday ? .semibold : .regular))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(selected ? .white : (isToday ? Theme.Colors.focusAccent : Theme.Colors.textPrimary))
                    DayLoad(count: count, tint: selected ? .white : Theme.Colors.focusAccent)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .background { if selected { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.Colors.actionGradient) } }
                .contentShape(Rectangle())
            }
            .buttonStyle(.focusPress)
            .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            .accessibilityValue(CalendarioView.tally(count))
            .accessibilityAddTraits(selected ? .isSelected : [])
        } else {
            Color.clear.frame(minHeight: 44)
        }
    }
}


/// Lo último que se borró o se completó, a mano o conversando, se puede deshacer desde
/// cualquier pestaña.
struct LastChangeBanner: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    /// «today», «tasks», «agenda» o «nova».
    let surface: String

    var body: some View {
        if let last { UndoBanner(text: last.text, identifier: "\(surface).\(last.isDeletion ? "undoDelete" : "undo")") { check(last.undo()) } }
    }

    /// Un solo aviso para todo: con uno por cada caso, al pasar de uno a otro se cruzaban sus letras.
    private var last: (text: String, isDeletion: Bool, undo: () -> Bool)? {
        if let receipt = store.pendingEventDeletion {
            return (receipt.event.effectiveSource == .local ? "Evento eliminado" : "Eliminado de Focus", true, { store.undoEventDeletion(receipt) })
        }
        if let receipt = store.pendingTaskDeletion { return ("Tarea eliminada", true, { store.undoTaskDeletion(receipt) }) }
        if let receipt = store.pendingChange { return (receipt.text, false, { store.undoChange(receipt) }) }
        return nil
    }

    private func check(_ undone: Bool) {
        if !undone { toast.show(.warning(store.localSaveError ?? "Ya no se puede deshacer este cambio.")) }
    }
}
