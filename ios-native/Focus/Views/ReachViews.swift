import ContactsUI
import SwiftUI

/// A quién llamar o escribirle, pedido desde cualquier parte de la app. Lo atiende la pantalla principal: una hoja que sale de
/// una fila se cierra si la fila se va, y toma el aspecto de su lista.
@MainActor
final class ReachDesk: ObservableObject {
    static let shared = ReachDesk()
    @Published var ask: ReachAsk?
    @Published var question: PhoneQuestion?
}

/// Abre una llamada o un mensaje. La primera vez con alguien pregunta su número, y lo recuerda en este iPhone.
private struct ReachOpener: ViewModifier {
    @ObservedObject private var desk = ReachDesk.shared
    @EnvironmentObject private var store: FocusDataStore
    @State private var failed: ReachAsk?

    func body(content: Content) -> some View {
        content
            .onChange(of: desk.ask, initial: true) { _, next in
                guard let next else { return }
                desk.ask = nil
                open(next)
            }
            .sheet(item: $desk.question) { question in
                PhoneSheet(question: question) { number, contact in
                    if let who = question.ask.who { store.savePhone(number, for: who, contact: contact) }
                    guard !question.isChange else { return }
                    var next = question.ask
                    next.number = number
                    // El iPhone no abre otra app mientras la hoja se está cerrando.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(450))
                        open(next)
                    }
                }
            }
            .alert("No pude abrir \(failed?.means.name ?? "esa app")", isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } }), presenting: failed) { ask in
                if ask.who != nil { Button("Cambiar el número") { desk.question = PhoneQuestion(ask: ask) } }
                Button("Cerrar", role: .cancel) {}
            } message: { _ in Text("Revisa el número, o hazlo desde esa app.") }
    }

    private func open(_ ask: ReachAsk) {
        Task { @MainActor in
            switch await store.open(ask) {
            case .opened: break
            case .needsNumber: desk.question = PhoneQuestion(ask: ask)
            case .needsCountry: desk.question = PhoneQuestion(ask: ask, needsCountry: true)
            case .failed: failed = ask
            }
        }
    }
}

struct PhoneQuestion: Identifiable {
    let ask: ReachAsk
    /// WhatsApp no sabe de qué país es ese número.
    var needsCountry = false
    /// Solo cambia el guardado: no llama.
    var isChange = false
    var id: String { ask.id + (needsCountry ? "+" : "") }
}

extension View {
    /// Va una sola vez, en la pantalla principal: atiende lo que se pide en `ReachDesk`.
    func opensReach() -> some View { modifier(ReachOpener()) }
}

/// Las formas de hablar con alguien: un toque abre la de siempre; si lo deja apretado, salen todas.
private struct ReachMenu<Label: View>: View {
    let reach: Reach
    @ViewBuilder let label: (ReachMeans) -> Label
    @EnvironmentObject private var store: FocusDataStore

    var body: some View {
        let means = store.means(for: reach), first = means[0]
        Menu {
            ForEach(means) { way in Button(way.name, systemImage: way.symbol) { open(way) } }
            if reach.number == nil, store.phoneBook.entry(for: reach.who) != nil {
                Divider()
                Button("Cambiar el número", systemImage: "pencil") { ReachDesk.shared.question = PhoneQuestion(ask: ReachAsk(who: reach.who, means: first), isChange: true) }
                Button("Olvidar el número", systemImage: "trash", role: .destructive) { store.forgetPhone(of: reach.who) }
            }
        } label: { label(first) } primaryAction: { open(first) }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuOrder(.fixed)
            .accessibilityLabel(Self.spoken(first, reach))
            .accessibilityHint(store.number(for: reach) == nil ? "Pregunta el número la primera vez" : "")
            .accessibilityIdentifier("reach.\(first.rawValue)")
    }

    private func open(_ means: ReachMeans) {
        HapticManager.shared.tap()
        ReachDesk.shared.ask = ReachAsk(who: reach.who, number: reach.number, means: means)
    }

    static func spoken(_ means: ReachMeans, _ reach: Reach) -> String {
        switch means {
        case .call: return "Llamar a \(reach.name)"
        case .faceTime: return "FaceTime con \(reach.name)"
        case .whatsApp: return "WhatsApp a \(reach.name)"
        case .message: return "Mensaje a \(reach.name)"
        }
    }
}

/// En la fila de una tarea, en el lugar de su dibujo: «Llamar al dentista» se puede hacer ahí mismo.
struct ReachButton: View {
    let reach: Reach
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 32

    var body: some View {
        ReachMenu(reach: reach) { means in
            Image(systemName: means.symbol)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.Colors.focusAccent)
                .frame(width: min(side, 46), height: min(side, 46))
                .background(Theme.Colors.focusAccentSoft, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
    }
}

/// Lo mismo bajo el nombre de una actividad, con su palabra.
struct ReachLine: View {
    let reach: Reach

    var body: some View {
        ReachMenu(reach: reach) { means in
            Label(Self.words(means), systemImage: means.symbol).labelStyle(WholeLabel(keepsIcon: true, isClose: true))
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                .focusTapTarget()
        }
    }

    static func words(_ means: ReachMeans) -> String {
        switch means {
        case .call: return "Llamar"
        case .faceTime: return "Abrir FaceTime"
        case .whatsApp: return "Abrir WhatsApp"
        case .message: return "Escribir un mensaje"
        }
    }
}

/// Lo que Focus escribió para otra persona: se lee, y a un toque queda en WhatsApp o en Mensajes. Lo manda la persona.
struct LetterCard<Words: View>: View {
    let letter: Letter
    /// El texto, que en la conversación va apareciendo.
    @ViewBuilder let words: Words
    @State private var copied = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(letter.title).font(.footnote.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                words
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LetterActions(letter: letter, copied: $copied)
        }
        .sensoryFeedback(.success, trigger: copied)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("letter")
    }
}

private struct LetterActions: View {
    let letter: Letter
    @Binding var copied: Int
    @EnvironmentObject private var store: FocusDataStore

    var body: some View {
        // Con letra grande bajan de renglón en vez de apretarse.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { send; share; copy }
            VStack(alignment: .leading, spacing: 8) { send; HStack(spacing: 8) { share; copy } }
        }
    }

    private var send: some View {
        let means = store.writingMeans
        return Button { ReachDesk.shared.ask = ReachAsk(who: letter.to, means: means, text: letter.text) } label: {
            Label(means == .whatsApp ? "WhatsApp" : "Mensajes", systemImage: means.symbol).labelStyle(WholeLabel(isClose: true)).deskPill()
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility4)
        .accessibilityLabel(means == .whatsApp ? "Abrir en WhatsApp" : "Abrir en Mensajes")
        .accessibilityHint("Queda escrito. Lo mandas tú")
        .accessibilityIdentifier("letter.send")
    }
    private var share: some View {
        ShareLink(item: letter.text) { icon("square.and.arrow.up") }
            .buttonStyle(.plain).accessibilityLabel("Compartir el mensaje").accessibilityIdentifier("letter.share")
    }
    private var copy: some View {
        Button {
            UIPasteboard.general.string = letter.text
            copied += 1
        } label: { icon(copied > 0 ? "checkmark" : "doc.on.doc") }
            .buttonStyle(.plain).accessibilityLabel(copied > 0 ? "Copiado" : "Copiar el mensaje").accessibilityIdentifier("letter.copy")
    }
    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }
}

/// A qué número. Se elige de los contactos, sin darle a Focus permiso para verlos, o se escribe.
struct PhoneSheet: View {
    let question: PhoneQuestion
    let onNumber: (_ number: String, _ contact: String?) -> Void
    @State private var text = ""
    @State private var isPicking = false
    @FocusState private var typing: Bool
    @Environment(\.dismiss) private var dismiss

    private var who: String { question.ask.who.map { Reach(way: .call, who: $0).name } ?? "" }
    private var isReady: Bool { PhoneNumber.dialed(text).filter(\.isNumber).count >= 3 }

    var body: some View {
        NavigationStack {
            FocusForm {
                Section {
                    Button { isPicking = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.circle").iconColumn(22).accessibilityHidden(true)
                            Text("Elegir en mis contactos")
                            Spacer(minLength: 8)
                            RowArrow()
                        }
                        .foregroundStyle(Theme.Colors.focusAccent)
                        .focusTapTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("phone.contacts")
                } footer: { Text("Focus recibe solo el que elijas.") }
                Section {
                    TextField(question.needsCountry ? "+56 9 1234 5678" : "O escribe el número", text: $text)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        .focused($typing)
                        .accessibilityIdentifier("phone.number")
                } footer: {
                    Text(question.needsCountry ? "Con el signo + y el código del país, para que WhatsApp encuentre a esa persona." : "Queda guardado solo en este iPhone, para la próxima vez.")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .focusSheetTitle(who.isEmpty ? "¿A qué número?" : "El número de \(who)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() }.accessibilityIdentifier("phone.cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button(question.isChange ? "Guardar" : question.ask.means.name) { finish(text, nil) }
                        .disabled(!isReady)
                        .accessibilityIdentifier("phone.save")
                }
            }
        }
        .focusPartialSheet([.medium, .large])
        .background(ContactPhonePicker(isPresented: $isPicking) { number, name in finish(number, name) }.allowsHitTesting(false).accessibilityHidden(true))
        .onAppear { if question.needsCountry { typing = true } }
    }

    private func finish(_ number: String, _ contact: String?) {
        dismiss()
        onNumber(number.trimmingCharacters(in: .whitespaces), contact)
    }
}

/// El selector del iPhone: entrega solo el número elegido, sin pedir permiso para ver los contactos.
private struct ContactPhonePicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onPick: (_ number: String, _ name: String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, host.presentedViewController == nil, host.view.window != nil else { return }
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        // Con un solo número, elegir a la persona basta. Con varios, se elige cuál.
        picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
        picker.predicateForSelectionOfProperty = NSPredicate(format: "key == 'phoneNumbers'")
        context.coordinator.host = host
        host.present(picker, animated: true)
    }

    final class Coordinator: NSObject, CNContactPickerDelegate {
        var parent: ContactPhonePicker
        weak var host: UIViewController?
        init(_ parent: ContactPhonePicker) { self.parent = parent }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            pick(contact.phoneNumbers.first?.value, of: contact)
        }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            pick(contactProperty.value as? CNPhoneNumber, of: contactProperty.contact)
        }
        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { parent.isPresented = false }

        private func pick(_ number: CNPhoneNumber?, of contact: CNContact) {
            parent.isPresented = false
            guard let number = number?.stringValue else { return }
            let name = CNContactFormatter.string(from: contact, style: .fullName)
            // La hoja se cierra cuando esta ya se cerró: antes, el iPhone lo ignora.
            Task { @MainActor in
                for _ in 1...40 where host?.presentedViewController != nil { try? await Task.sleep(for: .milliseconds(50)) }
                parent.onPick(number, name)
            }
        }
    }
}
