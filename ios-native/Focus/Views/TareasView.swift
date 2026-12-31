import SwiftUI

private enum TaskFilter: String, CaseIterable, Identifiable {
    case pending, done
    var id: String { rawValue }
    var label: String { self == .pending ? "Por hacer" : "Completadas" }
}

/// Lo que muestra la lista: cuál es, y si tiene algo.
private struct TaskPage: Hashable { let filter: TaskFilter, isEmpty: Bool }

struct TareasView: View {
    @ObservedObject private var look = FocusLook.shared
    /// Lo que decía «Hoy» y «Mañana» seguía igual al volver al otro día.
    @ObservedObject private var clock = DayClock.shared
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @EnvironmentObject private var nav: NavigationCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var filter: TaskFilter = .pending
    @State private var showCreate = false
    @State private var editingTask: FocusTask?
    @State private var expandedTaskIds: Set<UUID> = []
    @State private var height: CGFloat = 600
    /// La página a la vista. Va un momento detrás de la elegida: la que estaba se va antes de que llegue la otra.
    @State private var shownPage: TaskPage?
    @State private var isTurning = false
    private static let top = "tasks.top"

    private func tasks(in filter: TaskFilter) -> [FocusTask] {
        store.tasks.filter { $0.done == (filter == .done) }.sorted { lhs, rhs in
            if filter == .done { return (lhs.doneAt ?? .distantPast) > (rhs.doneAt ?? .distantPast) }
            let left = deadline(lhs) ?? .distantFuture
            let right = deadline(rhs) ?? .distantFuture
            if left != right { return left < right }
            if lhs.priority != rhs.priority { return lhs.priority == .alta || rhs.priority == .baja }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    /// Cómo está la lista, dicho en una línea.
    private var summary: String {
        let pending = store.tasks.filter { !$0.done }
        if filter == .done {
            let done = store.tasks.count - pending.count
            return done == 0 ? "Lo que termines queda aquí" : done == 1 ? "1 completada" : "\(done) completadas"
        }
        let late = pending.filter { group($0) == 0 }.count, today = pending.filter { group($0) == 1 }.count
        let lateText = late == 0 ? nil : late == 1 ? "1 atrasada" : "\(late) atrasadas"
        if today > 0 { return ["\(today) para hoy", lateText].compactMap { $0 }.joined(separator: " · ") }
        return lateText ?? (pending.isEmpty ? "Todo al día" : "Nada para hoy")
    }

    var body: some View {
        let page = TaskPage(filter: filter, isEmpty: !store.tasks.contains { $0.done == (filter == .done) })
        let shown = shownPage ?? page, items = shown.isEmpty ? [] : tasks(in: shown.filter)
        NavigationStack {
            ScrollViewReader { proxy in
            List {
                // Juntos: la esquina redonda de una sección cortaba la primera letra de la segunda línea.
                Section {
                    FocusPageIntro(title: "Tareas", subtitle: summary)
                        .id(Self.top)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: Theme.Spacing.xl, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    Picker("Mostrar tareas", selection: $filter) {
                        ForEach(TaskFilter.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("tasks.filter")
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                if let error = store.localSaveError {
                    Section {
                        Label(error, systemImage: "exclamationmark.circle")
                            .foregroundStyle(Theme.Colors.danger)
                            .accessibilityIdentifier("tasks.saveError")
                    }
                }

                if shown.isEmpty {
                    EmptyStateView(
                        symbol: "checkmark.circle",
                        title: shown.filter == .done ? "Aún no hay tareas completadas" : "Todo en orden",
                        message: shown.filter == .done ? nil : "Guarda aquí lo que tienes en mente.",
                        actionLabel: shown.filter == .pending ? "Nueva tarea" : nil,
                        action: shown.filter == .pending ? { showCreate = true } : nil
                    )
                    .fadesAway(isTurning)
                    .frame(minHeight: 280)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } else if shown.filter == .done {
                    taskSection("Completadas", items: items)
                } else {
                    taskSection("Atrasadas", items: items.filter { group($0) == 0 })
                    taskSection("Hoy", items: items.filter { group($0) == 1 })
                    taskSection("Próximamente", items: items.filter { group($0) == 2 })
                    taskSection("Sin fecha", items: items.filter { group($0) == 3 })
                    taskSection("Ya pasó", items: items.filter { group($0) == 4 })
                }
            }
            .labelStyle(WholeLabel())
            .listStyle(.insetGrouped)
            .listSectionSpacing(20)
            // El título y el selector, a la misma altura que en Hoy y en Agenda: el alto mínimo de una fila cambia con cada iOS.
            .environment(\.defaultMinListRowHeight, 1)
            .contentMargins(.top, 0, for: .scrollContent)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: summary)
            // Lo que cambió mirando otra pestaña ya está puesto al volver.
            .onAppear { shownPage = page; isTurning = false }
            .task(id: page) { await turn(to: page) }
            .scrollContentBackground(.hidden)
            .background { FocusAmbientBackground(intensity: 0.45) }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showCreate = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Nueva tarea")
                    .accessibilityIdentifier("task.new")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CaptureDock(tab: .tareas, surface: "tasks", height: height, isCovered: showCreate || editingTask != nil,
                            // Lo que se anota aparece en «Por hacer».
                            onSend: { filter = .pending })
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .startsNewDays(at: Self.top, in: proxy)
            .task(id: nav.pendingAdviceTaskID) {
                guard let id = nav.pendingAdviceTaskID else { return }
                nav.pendingAdviceTaskID = nil
                filter = .pending
                if let task = store.tasks.first(where: { $0.id == id && !$0.done }) {
                    editingTask = task
                }
            }
            .sheet(isPresented: $showCreate) {
                NuevaTareaSheet { task in
                    let saved = store.addTask(task)
                    if saved { toast.success("Tarea guardada") }
                    return saved
                }
            }
            .sheet(item: $editingTask) { task in
                NuevaTareaSheet(editing: task) { updated in
                    let saved = store.updateTask(updated)
                    if saved { toast.success("Tarea actualizada") }
                    return saved
                }
            }
            }
            .redrawn(for: look)
        }
    }

    /// De una página a otra por etapas: la lista de iOS desvanece a la vez lo que se va y lo que llega, y sus letras se cruzaban.
    private func turn(to page: TaskPage) async {
        guard let shownPage, shownPage != page else { return withAnimation(.easeOut(duration: 0.12)) { isTurning = false } }
        if !reduceMotion {
            // La última tarea ya se está yendo, al ritmo de la lista.
            let lastOneLeaves = page.isEmpty && page.filter == shownPage.filter
            if !lastOneLeaves { withAnimation(.easeOut(duration: 0.12)) { isTurning = true } }
            guard (try? await Task.sleep(for: .milliseconds(lastOneLeaves ? 300 : 120))) != nil else { return }
            isTurning = true
        }
        self.shownPage = page
        guard !reduceMotion, (try? await Task.sleep(for: .milliseconds(20))) != nil else { return }
        withAnimation(.easeOut(duration: 0.24)) { isTurning = false }
    }

    @ViewBuilder
    private func taskSection(_ title: String, items: [FocusTask]) -> some View {
        if !items.isEmpty {
            Section {
                ForEach(items) { task in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .center, spacing: Theme.Spacing.sm) {
                            TaskCheck(isDone: task.done) {
                                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { _ = store.toggleTaskWithUndo(task.id) }
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(task.done ? "Marcar como pendiente: \(task.title)" : "Completar: \(task.title)")
                            .accessibilityValue(task.done ? "Completada" : "Pendiente")
                            .accessibilityIdentifier("task.complete.\(task.id.uuidString)")

                            Button { editingTask = task } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(task.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(Theme.Colors.textPrimary)
                                        .strikethrough(task.done)
                                    details(task)
                                    if !task.done { PlaceNoteLabel(taskID: task.id, font: .footnote) }
                                }
                                .multilineTextAlignment(.leading)
                                // Antes del alto mínimo: si no, con letra muy grande se cortaba la fecha.
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .accessibilityHint("Editar tarea")
                            .accessibilityIdentifier("task.edit.\(task.id.uuidString)")

                            if let reach = task.reach { ReachButton(reach: reach) } else { TaskArtView(task: task).padding(.trailing, 4) }

                            if task.hasSubtasks {
                                Button {
                                    if expandedTaskIds.contains(task.id) { expandedTaskIds.remove(task.id) }
                                    else { expandedTaskIds.insert(task.id) }
                                } label: {
                                    RowArrow("chevron.down")
                                        .rotationEffect(.degrees(expandedTaskIds.contains(task.id) ? 180 : 0))
                                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: expandedTaskIds.contains(task.id))
                                        .frame(width: 44, height: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Subtareas: \(task.completedSubtaskCount) de \(task.subtasks.count) completadas")
                            }
                        }
                        if expandedTaskIds.contains(task.id) {
                            ForEach(task.subtasks) { subtask in
                                Button {
                                    store.toggleSubtask(taskId: task.id, subtaskId: subtask.id)
                                } label: {
                                    Label(subtask.title, systemImage: subtask.isCompleted ? "checkmark.circle.fill" : "circle")
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                        .strikethrough(subtask.isCompleted)
                                        .multilineTextAlignment(.leading)
                                        .labelStyle(WholeLabel(keepsIcon: true))
                                        .padding(.vertical, 6)
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.borderless)
                                // Con letra muy grande, desde el borde: las palabras necesitan el ancho.
                                .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 8 : 52)
                                .accessibilityValue(subtask.isCompleted ? "Completada" : "Pendiente")
                            }
                        }
                    }
                    .fadesAway(isTurning)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            store.deleteTaskWithUndo(task.id)
                        } label: { Label("Eliminar", systemImage: "trash") }
                        .tint(.red).labelStyle(.automatic)
                        Button { editingTask = task } label: { Label("Editar", systemImage: "pencil") }.labelStyle(.automatic)
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        if !task.done {
                            // El gesto completo hace lo primero: a lo que no es de hoy, pasarlo a hoy.
                            if isForToday(task) {
                                concentrate(on: task).tint(Theme.Colors.actionFill)
                                plan(task, to: clock.tomorrow, Label("Mañana", systemImage: "sunrise")).accessibilityLabel("Dejar para mañana").tint(Color(uiColor: .systemGray))
                            } else {
                                plan(task, to: clock.today, Label("Hoy", systemImage: "sun.max")).accessibilityLabel("Pasar a hoy").tint(Theme.Colors.actionFill)
                                concentrate(on: task).tint(Color(uiColor: .systemGray))
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 8, bottom: 10, trailing: 8))
                    // La misma línea que en Hoy: la del sistema, en iOS 26, es más gruesa.
                    .listRowSeparator(.hidden)
                    .listRowBackground(FocusPanel(first: task.id == items.first?.id, last: task.id == items.last?.id).overlay(alignment: .bottom) {
                        if task.id != items.last?.id { FocusDivider.row(60) }
                    }.fadesAway(isTurning))
                }
            } header: {
                FocusSectionTitle(title: title, count: items.count)
                    .fadesAway(isTurning)
                    .textCase(nil)
                    // Al borde de las tarjetas, igual que en Hoy.
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 10, trailing: 0))
            }
        }
    }

    /// Cuándo y si importa, en una línea. Con la letra grande, una debajo de la otra.
    @ViewBuilder private func details(_ task: FocusTask) -> some View {
        let isUrgent = task.priority == .alta && !task.done
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
        let due = self.due(task)
        if due != nil || isUrgent {
            layout {
                if let due {
                    Text(due).foregroundStyle(group(task) == 0 && !task.done ? Theme.Colors.danger : Theme.Colors.textSecondary)
                }
                // Con el color que lleva en Hoy: el rojo es de lo atrasado.
                if isUrgent { Text("Prioridad alta").foregroundStyle(Theme.Colors.warning) }
            }
            .font(.footnote)
        }
    }

    /// Bajo «Hoy» va solo la hora: el día ya lo dice el título, y se leía en cada una.
    private func due(_ task: FocusTask) -> String? {
        guard !task.done, group(task) == 1, isForToday(task) else { return task.dueLabel(today: clock.today) }
        return task.dueTime?.formatted(date: .omitted, time: .shortened)
    }

    private func deadline(_ task: FocusTask) -> Date? {
        guard let date = task.dueDate else { return nil }
        guard let time = task.dueTime else { return Calendar.current.startOfDay(for: date) }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        return Calendar.current.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: date)
    }

    /// Con fecha de hoy, aunque su hora ya haya pasado.
    private func isForToday(_ task: FocusTask) -> Bool { task.dueDate.map { Calendar.current.isDate($0, inSameDayAs: clock.today) } ?? false }

    private func plan(_ task: FocusTask, to day: Date, _ label: Label<Text, Image>) -> some View {
        Button { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { _ = store.planTask(task.id, on: day) } } label: { label }.labelStyle(.automatic)
    }

    private func concentrate(on task: FocusTask) -> some View {
        Button { nav.openSession(SessionDraft(title: task.title, source: .task(task.id))) } label: { Label("Concentrarme", systemImage: "timer") }.labelStyle(.automatic)
    }

    private func group(_ task: FocusTask) -> Int {
        guard let due = task.dueDate else {
            return task.category == .semana ? 2 : 3
        }
        let calendar = Calendar.current
        // Un viaje dura hasta su último día: mientras tanto es de hoy, y cuando termina no queda atrasado.
        if task.isOver(clock.today) { return 4 }
        if calendar.startOfDay(for: due) < clock.today { return task.isLate(clock.today) ? 0 : 1 }
        if task.dueTime != nil, let dueAt = deadline(task), dueAt < Date() { return 0 }
        if calendar.isDate(due, inSameDayAs: clock.today) { return 1 }
        return 2
    }
}

struct NuevaTareaSheet: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let original: FocusTask?
    let onSave: (FocusTask) -> Bool
    @State private var title: String
    @State private var notes: String
    @State private var priority: TaskPriority
    @State private var hasDueDate: Bool
    @State private var hasDueTime: Bool
    @State private var dueDate: Date
    @State private var dueTime: Date
    @State private var saveError: String?
    @State private var saved = false
    /// Al llegar a un lugar o al salir de él. `nil`: todavía no se mira qué tenía.
    @State private var place: PlaceDraft?
    @State private var picking: PlaceToPick?
    @FocusState private var titleFocused: Bool

    init(onSave: @escaping (FocusTask) -> Bool) {
        self.init(original: nil, onSave: onSave)
    }

    init(editing task: FocusTask, onSave: @escaping (FocusTask) -> Bool) {
        self.init(original: task, onSave: onSave)
    }

    private init(original: FocusTask?, onSave: @escaping (FocusTask) -> Bool) {
        self.original = original
        self.onSave = onSave
        _title = State(initialValue: original?.title ?? "")
        _notes = State(initialValue: original?.notes ?? "")
        _priority = State(initialValue: original?.priority ?? .media)
        _hasDueDate = State(initialValue: original?.dueDate != nil)
        _hasDueTime = State(initialValue: original?.dueTime != nil)
        _dueDate = State(initialValue: original?.dueDate ?? Date())
        _dueTime = State(initialValue: original?.dueTime ?? Date())
    }

    var body: some View {
        NavigationStack {
            FocusForm {
                if let saveError {
                    Section {
                        Label(saveError, systemImage: "exclamationmark.circle")
                            .foregroundStyle(Theme.Colors.danger)
                            .accessibilityIdentifier("task.saveError")
                    }
                }
                Section("Qué necesitas hacer") {
                    HStack(spacing: 12) {
                        TextField(dynamicTypeSize.isAccessibilitySize ? "Título" : "Título de la tarea", text: $title, axis: .vertical)
                            .lineLimit(1...5)
                            .titleField($title, focused: $titleFocused)
                            .accessibilityIdentifier("task.title")
                        if let art = ActivityArt.recognize(title) {
                            ActivityArtView(art: art, tint: art.color(or: Theme.Colors.focusAccent), size: 24)
                        }
                    }
                }
                Section {
                    Toggle("Fecha límite", isOn: $hasDueDate)
                        .accessibilityIdentifier("task.hasDueDate")
                    if hasDueDate {
                        DateRow("Día") {
                            DatePicker("Día", selection: $dueDate, displayedComponents: .date)
                                .accessibilityIdentifier("task.dueDate")
                        }
                        Toggle("Añadir hora", isOn: $hasDueTime)
                            .accessibilityIdentifier("task.hasDueTime")
                        if hasDueTime {
                            DateRow("Hora límite") {
                                DatePicker("Hora límite", selection: $dueTime, displayedComponents: .hourAndMinute)
                                    .accessibilityIdentifier("task.dueTime")
                            }
                        }
                    }
                } footer: {
                    Text("La fecha te ayuda a ver qué necesita atención. Puedes dejarla sin fecha.")
                }
                PlaceAlertFields(draft: Binding(get: { place ?? knownPlace }, set: { place = $0 })) { picking = $0 }
                Section("Detalles") {
                    ChoiceRow("Prioridad", TaskPriority.allCases, selection: $priority) { $0.label }
                        .accessibilityIdentifier("task.priority")
                    TextField("Notas (opcional)", text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                        .accessibilityIdentifier("task.notes")
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .focusSheetTitle(original == nil ? "Nueva tarea" : "Editar tarea")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .accessibilityIdentifier("task.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("task.save")
                }
            }
        }
        .sheet(item: $picking) { picked in
            PlacePicker(name: picked.name) { found in
                guard store.savePlace(found) else { return false }
                var draft = place ?? knownPlace
                draft.place = store.placeBook.place(named: found.name)?.name ?? found.name
                place = draft
                return true
            }
        }
        // Un gesto hacia abajo cerraba la hoja y borraba lo escrito. «Cancelar» sigue cerrando.
        .interactiveDismissDisabled(hasChanges)
    }

    private var knownPlace: PlaceDraft { PlaceDraft(original.flatMap { store.placeBook.alert(of: $0.id) }) }

    private var hasChanges: Bool {
        place.map { $0 != knownPlace } == true || title != (original?.title ?? "") || notes != (original?.notes ?? "") || priority != (original?.priority ?? .media)
            || hasDueDate != (original?.dueDate != nil) || hasDueTime != (original?.dueTime != nil)
            || original?.dueDate.map { $0 != dueDate } == true || original?.dueTime.map { $0 != dueTime } == true
    }

    private func save() {
        // Un segundo toque no guarda otra vez: solo cierra.
        guard !saved else { return dismiss() }
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        var task = original ?? FocusTask(title: cleaned, category: .algunDia)
        task.title = cleaned
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        task.notes = cleanNotes.isEmpty ? nil : cleanNotes
        task.priority = priority
        task.dueDate = hasDueDate ? Calendar.current.startOfDay(for: dueDate) : nil
        if hasDueDate && hasDueTime {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: dueTime)
            task.dueTime = Calendar.current.date(bySettingHour: parts.hour ?? 9, minute: parts.minute ?? 0, second: 0, of: dueDate)
        } else {
            task.dueTime = nil
        }
        if hasDueDate { task.category = Calendar.current.isDateInToday(dueDate) ? .hoy : .semana }
        else if original == nil || original?.dueDate != nil { task.category = .algunDia }
        if onSave(task) {
            if let place, place != knownPlace { store.setPlaceAlert(place.isOn ? place : nil, for: task.id) }
            saved = true
            dismiss()
        } else {
            saveError = "No pudimos guardar la tarea. Revisa el espacio disponible e inténtalo de nuevo."
        }
    }
}
