import Contacts
import ContactsUI
import SwiftUI

/// «Cumpleaños»: de quién no quiere olvidarse. Focus avisa antes, con tiempo para el regalo, y ese día.
struct BirthdaysView: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var clock = DayClock.shared
    @Environment(\.openURL) private var openURL
    @State private var editing: Birthday?
    @State private var choosing = false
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
        .sheet(item: $editing) { person in
            BirthdayEditor(person: person, isNew: !store.birthdayBook.people.contains { $0.id == person.id }, onSave: save, onRemove: remove)
        }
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
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                            .accessibilityHidden(true)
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
            Button { editing = Birthday(name: "", month: 0, day: 0) } label: { Label("Agregar a mano", systemImage: "plus") }
                .accessibilityIdentifier("birthdays.add")
            if let notice {
                Text(notice).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("birthdays.notice")
            }
        } footer: {
            Text("También puedes decirme «mi hermana cumple el 12 de enero». De tus contactos solo veo los que elijas, y los cumpleaños se guardan en este iPhone. Al asistente le llega el de quien estés hablando.")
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

    private func add(_ contacts: [CNContact]) {
        let found = contacts.compactMap(Birthdays.from), saved = found.compactMap { store.saveBirthday($0) }
        guard !contacts.isEmpty else { return }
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
    let onSave: (Birthday) -> Void
    let onRemove: (Birthday) -> Void
    @State private var person: Birthday
    @State private var likes: String
    @FocusState private var naming: Bool
    @Environment(\.dismiss) private var dismiss

    init(person: Birthday, isNew: Bool, onSave: @escaping (Birthday) -> Void, onRemove: @escaping (Birthday) -> Void) {
        self.isNew = isNew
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
            .focusSheetTitle(isNew ? "Agregar" : "Cumpleaños")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                        .disabled(name.isEmpty || !Birthdays.isValid(month: person.month, day: person.day))
                        .accessibilityIdentifier("birthday.save")
                }
            }
        }
        .onAppear { if isNew { naming = true } }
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

/// Cuando ya toca pensar en el regalo, en la pestaña Focus; el día mismo, en Hoy.
struct BirthdayCard: View {
    let next: Birthdays.Next
    /// «desk» o «today».
    let surface: String
    let onAsk: () -> Void
    let onDone: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "gift").font(.title3).foregroundStyle(Theme.Colors.focusAccent).iconColumn(28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(Birthdays.headline(next)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityIdentifier("\(surface).birthday")
                if let detail = Birthdays.detail(next) {
                    Text(detail).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                }
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 18))
                layout {
                    Button(action: onAsk) { Text(next.days == 0 ? "Escribirle un saludo" : "Ideas de regalo").focusTapTarget() }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("\(surface).birthday.ask")
                    Button(action: onDone) { Text("Listo").focusTapTarget() }
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityHint("Quita este recordatorio")
                        .accessibilityIdentifier("\(surface).birthday.done")
                }
                .buttonStyle(.borderless)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
    }
}

/// El selector del iPhone: entrega solo los contactos elegidos, sin pedir permiso para ver los demás.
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
        picker.predicateForEnablingContact = NSPredicate(format: "birthday != nil")
        picker.displayedPropertyKeys = [CNContactBirthdayKey]
        host.present(picker, animated: true)
    }

    final class Coordinator: NSObject, CNContactPickerDelegate {
        var parent: ContactBirthdayPicker
        init(_ parent: ContactBirthdayPicker) { self.parent = parent }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
            parent.isPresented = false
            parent.onPick(contacts)
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { parent.isPresented = false }
    }
}
