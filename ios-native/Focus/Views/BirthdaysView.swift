import Contacts
import ContactsUI
import SwiftUI

/// «Cumpleaños»: de quién no quiere olvidarse. Focus avisa antes, con tiempo para el regalo, y ese día.
struct BirthdaysView: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var clock = DayClock.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var editing: Birthday?
    @State private var choosing = false
    /// A quienes eligió y les falta la fecha: se pregunta de a uno.
    @State private var undated: [Birthday] = []
    @State private var access = ContactBirthdays.access
    @State private var isSearching = false
    @State private var found: ContactBirthdays.Found?
    @State private var notice: String?
    /// Lo último que quitó, para deshacerlo ahí mismo.
    @State private var removed: Birthday?

    var body: some View {
        let coming = Birthdays.upcoming(store.birthdayBook.people, now: clock.today)
        FocusList {
            if coming.isEmpty, removed == nil { intro } else { people(coming) }
            adding
            if !coming.isEmpty { alerts }
        }
        .background(ContactBirthdayPicker(isPresented: $choosing, onPick: add))
        .navigationTitle("Cumpleaños")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing, onDismiss: askNext) { person in
            BirthdayEditor(person: person, isNew: !store.birthdayBook.people.contains { $0.id == person.id }, isLast: undated.isEmpty, onSave: save, onRemove: remove)
        }
        .sheet(item: $found) { found in
            FoundBirthdaysView(people: Birthdays.upcoming(found.people, now: clock.today), room: Birthdays.limit - store.birthdayBook.people.count, onAdd: keep)
        }
        // Pudo cambiar el permiso en los Ajustes del iPhone.
        .onChange(of: scenePhase) { access = ContactBirthdays.access }
    }

    private var intro: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("¿De quién no quieres olvidarte?").font(.headline)
                Text("Te aviso antes, con tiempo para el regalo, y ese día, para que no se te pase el saludo.")
                    .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
        }
    }

    private func people(_ coming: [Birthdays.Next]) -> some View {
        Section {
            ForEach(coming, id: \.person.id) { next in
                Button { editing = next.person } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(next.person.name).foregroundStyle(Theme.Colors.textPrimary)
                            Text(detail(next)).font(.footnote)
                                .foregroundStyle(next.days == 0 ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        RowArrow()
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Abre para cambiarlo o quitarlo")
                .accessibilityIdentifier("birthdays.row.\(next.person.name)")
                .swipeActions {
                    Button("Quitar", role: .destructive) { remove(next.person) }.tint(.red)
                }
            }
            if let removed {
                HStack {
                    Text("Quité el de \(removed.name).").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    Spacer(minLength: 8)
                    Button("Deshacer") {
                        store.restoreBirthday(removed)
                        self.removed = nil
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("birthdays.undo")
                }
                .frame(minHeight: 44)
            }
        } header: { Text("Los que vienen") }
    }

    private var adding: some View {
        Section {
            Button { choosing = true } label: { Label("Elegir de tus contactos", systemImage: "person.crop.circle") }
                .accessibilityIdentifier("birthdays.contacts")
            Button(action: searchContacts) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(access == .all ? "Traer los de tus contactos" : access == .some ? "Dar acceso a todos tus contactos" : "Dar acceso a tus contactos")
                        Text(accessHint).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "person.2") }
            }
            .disabled(isSearching)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("birthdays.access")
            Button { editing = Birthday(name: "", month: 0, day: 0) } label: { Label("Agregar a mano", systemImage: "plus") }
                .accessibilityIdentifier("birthdays.add")
            if let notice {
                Text(notice).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("birthdays.notice")
            }
        } footer: {
            Text("También puedes decirme «mi hermana cumple el 12 de enero». Los cumpleaños se guardan en este iPhone, y al asistente le llega el de quien estés hablando.")
        }
    }

    private var accessHint: String {
        switch access {
        case .unasked: return "Traigo los cumpleaños que ya tienen guardados."
        case .all: return "Los que ya tienen su fecha guardada."
        case .some: return "Por ahora veo solo los que compartiste. Te llevo a los permisos del iPhone."
        case .denied: return "Te llevo a los permisos del iPhone."
        }
    }

    private var alerts: some View {
        Section {
            ChoiceRow("Te aviso", Birthdays.leads, selection: Binding(get: { store.birthdayBook.leadDays }, set: { store.setBirthdayLead($0) }),
                      label: Birthdays.leadLabel)
                .accessibilityIdentifier("birthdays.lead")
            if store.notificationsDenied, store.birthdayBook.leadDays >= 0 {
                Button("Permitir avisos en Ajustes del iPhone") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        } footer: {
            if store.birthdayBook.leadDays > 0 { Text("Y otra vez ese día, en la mañana.") }
        }
    }

    /// «El sábado 9 · Cumple 29 · Tu hermana».
    private func detail(_ next: Birthdays.Next) -> String {
        let when = Birthdays.when(next), relation = next.person.relation.map { "Tu \($0)" }
        return [when.prefix(1).uppercased() + when.dropFirst(), next.turning.map { "Cumple \($0)" },
                next.person.who == next.person.name ? relation : nil].compactMap { $0 }.joined(separator: " · ")
    }

    private func save(_ person: Birthday) {
        removed = nil
        notice = store.saveBirthday(person) == nil ? "Guardo hasta \(Birthdays.limit) cumpleaños. Quita uno para agregar otro." : nil
        HapticManager.shared.success()
    }

    private func remove(_ person: Birthday) {
        HapticManager.shared.tick()
        withAnimation(.easeOut(duration: 0.2)) { removed = store.removeBirthday(person.id) }
    }

    /// La primera vez pregunta el iPhone. Si dijo que no, o compartió solo algunos, eso se cambia en los Ajustes del iPhone.
    private func searchContacts() {
        guard access == .unasked || access == .all else {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            return
        }
        isSearching = true
        Task {
            if access == .unasked { access = await ContactBirthdays.ask() }
            if access != .denied { tell(await ContactBirthdays.search()) }
            isSearching = false
        }
    }

    private func tell(_ result: ContactBirthdays.Found?) {
        guard let result else { return announce("El iPhone no me dejó leer tus contactos. Inténtalo otra vez.") }
        let fresh = Birthdays.fresh(result.people, for: store.birthdayBook)
        if !fresh.isEmpty { (notice, found) = (nil, ContactBirthdays.Found(people: fresh, seen: result.seen)) }
        else if !result.people.isEmpty { announce("Ya tienes todos los que están en tus contactos.") }
        else if result.seen == 0 { announce("No encontré contactos en este iPhone.") }
        else {
            let whose = result.seen == 1 ? "un contacto y no" : access == .some ? "los \(result.seen) contactos que compartiste y ninguno" : "tus \(result.seen) contactos y ninguno"
            announce("Revisé \(whose) tiene guardado su cumpleaños. Elige a alguien y ponle la fecha.")
        }
    }

    private func announce(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { notice = text }
        AccessibilityNotification.Announcement(text).post()
    }

    /// Los que tienen su fecha quedan de una vez; de los demás se pregunta.
    private func add(_ contacts: [CNContact]) {
        let missing = contacts.filter { Birthdays.from($0) == nil }.compactMap(Birthdays.undated)
        undated = missing.filter { person in !store.birthdayBook.people.contains { AboutMe.fold($0.name) == AboutMe.fold(person.name) } }
        if undated.count < missing.count { announce("Ya tenías el de \(missing.first { !undated.contains($0) }?.name ?? "esa persona").") }
        keep(contacts.compactMap(Birthdays.from))
        askNext()
    }

    private func askNext() {
        if !undated.isEmpty { editing = undated.removeFirst() }
    }

    private func keep(_ found: [Birthday]) {
        guard !found.isEmpty else { return }
        let saved = found.compactMap { store.saveBirthday($0) }
        removed = nil
        if saved.count < found.count { notice = "Guardo hasta \(Birthdays.limit) cumpleaños: algunos no cupieron." }
        else { notice = saved.count == 1 ? "Agregué el de \(saved[0].name)." : "Agregué \(saved.count) cumpleaños." }
        if let notice { AccessibilityNotification.Announcement(notice).post() }
        HapticManager.shared.success()
    }
}

/// Agregar o corregir uno, con las tres ruedas de siempre para la fecha.
private struct BirthdayEditor: View {
    let isNew: Bool
    /// Detrás no espera nadie más de los que eligió.
    let isLast: Bool
    /// Viene de los contactos: se sabe quién es y falta la fecha.
    private let isUndated: Bool
    let onSave: (Birthday) -> Void
    let onRemove: (Birthday) -> Void
    @State private var person: Birthday
    @State private var likes: String
    @FocusState private var naming: Bool
    @Environment(\.dismiss) private var dismiss

    init(person: Birthday, isNew: Bool, isLast: Bool, onSave: @escaping (Birthday) -> Void, onRemove: @escaping (Birthday) -> Void) {
        self.isNew = isNew
        self.isLast = isLast
        isUndated = person.month == 0 && !person.name.isEmpty
        self.onSave = onSave
        self.onRemove = onRemove
        var start = person
        // Uno nuevo parte en hoy: las ruedas no pueden quedar en blanco.
        if start.month == 0 {
            let today = Calendar.current.dateComponents([.month, .day], from: NovaResponder.referenceNow)
            start.month = today.month ?? 1
            start.day = today.day ?? 1
        }
        _person = State(initialValue: start)
        _likes = State(initialValue: person.likes ?? "")
    }

    private var name: String { person.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            FocusForm {
                Section {
                    TextField("Nombre", text: $person.name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .focused($naming)
                        .submitLabel(.done)
                        .accessibilityIdentifier("birthday.name")
                }
                Section {
                    // El mes se queda con lo que sobra: con tres columnas iguales, «septiembre» y «noviembre» se cortaban.
                    HStack(spacing: 0) {
                        wheel("Día", $person.day, width: 64) { ForEach(1...31, id: \.self) { Text("\($0)").tag($0) } }
                        wheel("Mes", $person.month) { ForEach(1...12, id: \.self) { Text(Birthdays.monthName($0)).tag($0) } }
                        wheel("Año", $person.year, width: 100) {
                            Text("Sin año").tag(Int?.none)
                            ForEach((1920...thisYear).reversed(), id: \.self) { Text(String($0)).tag(Int?.some($0)) }
                        }
                    }
                    .frame(height: 150)
                    if !Birthdays.isValid(month: person.month, day: person.day) {
                        Text("\(Birthdays.monthName(person.month).capitalized) no tiene \(person.day) días.")
                            .font(.footnote).foregroundStyle(Theme.Colors.danger)
                    }
                } footer: { Text("Con el año te digo cuántos cumple.") }
                Section("Qué es para ti") {
                    ChipFlow(spacing: 8) {
                        ForEach(Relation.allCases) { relation in
                            let chosen = person.relation == relation.rawValue
                            Button {
                                HapticManager.shared.tick()
                                naming = false
                                person.relation = chosen ? nil : relation.rawValue
                            } label: {
                                Text(relation.label).font(.footnote.weight(.medium))
                                    .foregroundStyle(chosen ? Color.white : Theme.Colors.textPrimary)
                                    .padding(.horizontal, 13).frame(minHeight: 36)
                                    .background(chosen ? Theme.Colors.actionFill : Theme.Colors.background, in: Capsule())
                                    .focusTapTarget()
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(chosen ? .isSelected : [])
                            .accessibilityIdentifier("birthday.relation.\(relation.rawValue)")
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    TextField("El café, las plantas, el fútbol…", text: $likes)
                        .accessibilityLabel("Qué le gusta")
                        .accessibilityIdentifier("birthday.likes")
                } header: { Text("Qué le gusta") } footer: { Text("Es opcional. Me sirve para proponerte un regalo.") }
                if !isNew {
                    Section {
                        Button("Quitar este cumpleaños", role: .destructive) {
                            dismiss()
                            onRemove(person)
                        }
                        .accessibilityIdentifier("birthday.remove")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .focusSheetTitle(isUndated ? "¿Cuándo cumple?" : isNew ? "Agregar" : "Cumpleaños")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isLast ? "Cancelar" : "Saltar") { dismiss() }.accessibilityIdentifier("birthday.cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                        .disabled(name.isEmpty || !Birthdays.isValid(month: person.month, day: person.day))
                        .accessibilityIdentifier("birthday.save")
                }
            }
        }
        .onAppear { if isNew, !isUndated { naming = true } }
    }

    private var thisYear: Int { Calendar.current.component(.year, from: NovaResponder.referenceNow) }

    private func wheel<Value: Hashable>(_ title: String, _ value: Binding<Value>, width: CGFloat? = nil, @ViewBuilder options: () -> some View) -> some View {
        Picker(title, selection: value, content: options)
            .pickerStyle(.wheel)
            .frame(width: width)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .clipped()
            .accessibilityIdentifier("birthday.\(AboutMe.fold(title))")
    }

    private func save() {
        var saved = person
        saved.name = String(NovaMemoryStore.tidy(name).prefix(60))
        let liked = likes.trimmingCharacters(in: CharacterSet(charactersIn: " .\n"))
        saved.likes = liked.isEmpty ? nil : String(liked.prefix(Birthdays.longestLikes))
        dismiss()
        onSave(saved)
    }
}

/// Los que se encontraron en los contactos. Van todos: con un toque se quita a quien no importe.
private struct FoundBirthdaysView: View {
    let people: [Birthdays.Next]
    /// Cuántos caben todavía.
    let room: Int
    let onAdd: ([Birthday]) -> Void
    @State private var out: Set<UUID>
    @Environment(\.dismiss) private var dismiss

    init(people: [Birthdays.Next], room: Int, onAdd: @escaping ([Birthday]) -> Void) {
        (self.people, self.room, self.onAdd) = (people, room, onAdd)
        _out = State(initialValue: Set(people.dropFirst(max(room, 0)).map(\.person.id)))
    }

    private var chosen: [Birthday] { people.map(\.person).filter { !out.contains($0.id) } }

    var body: some View {
        NavigationStack {
            FocusList {
                Section {
                    ForEach(people, id: \.person.id) { next in
                        let isOn = !out.contains(next.person.id)
                        Button {
                            HapticManager.shared.tick()
                            if isOn { out.insert(next.person.id) } else { out.remove(next.person.id) }
                        } label: {
                            HStack(spacing: 12) {
                                ChoiceMark(isOn: isOn)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(next.person.name).foregroundStyle(Theme.Colors.textPrimary)
                                    Text("El \(next.person.day) de \(Birthdays.monthName(next.person.month))").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                                }
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                        .accessibilityIdentifier("birthdays.found.\(next.person.name)")
                    }
                } header: {
                    Text("Quita a quien no quieras")
                } footer: {
                    if chosen.count > room { Text("Guardo hasta \(Birthdays.limit) cumpleaños: quita \(chosen.count - room) para agregar los demás.") }
                }
            }
            .focusSheetTitle(people.count == 1 ? "Encontré uno" : "Encontré \(people.count)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(chosen.isEmpty ? "Agregar" : "Agregar \(chosen.count)") {
                        onAdd(chosen)
                        dismiss()
                    }
                    .disabled(chosen.isEmpty || chosen.count > room)
                    .accessibilityIdentifier("birthdays.found.add")
                }
            }
        }
    }
}

/// Cuando ya toca pensar en el regalo, en la pestaña Focus; el día mismo, en Hoy.
struct BirthdayCard: View {
    let next: Birthdays.Next
    /// «desk» o «today».
    let surface: String
    var fold: Fold?
    var isFramed = true
    let onAsk: () -> Void
    let onDone: () -> Void
    @EnvironmentObject private var store: FocusDataStore
    @State private var greeting = false

    var body: some View {
        OfferPanel(title: Birthdays.headline(next), detail: fold?.isOpen == false ? nil : Birthdays.detail(next), identifier: "\(surface).birthday", fold: fold, isFramed: isFramed) {
            Image(systemName: "gift")
        } content: {
            OfferColumn {
                OfferActions(main: next.days == 0 ? .init(title: "Saludar", identifier: "\(surface).birthday.greet") { greeting = true }
                                : .init(title: "Ideas de regalo", identifier: "\(surface).birthday.ask", act: onAsk),
                             other: .init(title: "Listo", identifier: "\(surface).birthday.done", hint: "Quita este recordatorio", act: onDone))
            }
        }
        .confirmationDialog("Saludar a \(next.person.who)", isPresented: $greeting, titleVisibility: .visible) {
            ForEach(ReachMeans.allCases.filter { $0 != .faceTime && ($0 != .whatsApp || store.writingMeans == .whatsApp) }.sorted { $0 != .call && $1 == .call }) { means in
                Button(means.name) { ReachDesk.shared.ask = ReachAsk(who: next.person.name, means: means, text: means == .call ? nil : next.person.greeting) }
            }
            Button("Que Focus me dé ideas", action: onAsk)
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Te dejo el saludo escrito. Lo cambias si quieres y lo mandas tú.") }
    }
}

/// El selector del iPhone: entrega solo los contactos elegidos, sin pedir permiso para ver los demás. Se puede elegir a cualquiera: con los
/// que no tienen su cumpleaños guardado en gris parecía que faltaba un permiso, y casi ningún contacto lo tiene (dueño, 31-12-2026).
private struct ContactBirthdayPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onPick: ([CNContact]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, host.presentedViewController == nil, host.view.window != nil else { return }
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactBirthdayKey]
        context.coordinator.host = host
        host.present(picker, animated: true)
    }

    final class Coordinator: NSObject, CNContactPickerDelegate {
        var parent: ContactBirthdayPicker
        weak var host: UIViewController?
        init(_ parent: ContactBirthdayPicker) { self.parent = parent }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
            parent.isPresented = false
            // La hoja que pregunta la fecha se abre cuando esta ya se cerró: antes, el iPhone la ignora.
            Task { @MainActor in
                for _ in 1...40 where host?.presentedViewController != nil { try? await Task.sleep(for: .milliseconds(50)) }
                parent.onPick(contacts)
            }
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { parent.isPresented = false }
    }
}
