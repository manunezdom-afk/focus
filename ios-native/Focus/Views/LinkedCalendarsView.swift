import SwiftUI
import UniformTypeIdentifiers

/// Ajustes › Conexiones › «Canvas, Moodle y otros»: calendarios que se agregan pegando su enlace. Sus pruebas y entregas quedan en
/// la agenda y Focus las avisa.
struct LinkedCalendarsView: View {
    @ObservedObject private var links = LinkedCalendars.shared
    @State private var text = ""
    @State private var problem: LinkedCalendars.Problem?
    @State private var guide: LinkGuide = .canvas
    @State private var opened: UUID?
    @FocusState private var isWriting: Bool

    var body: some View {
        FocusList {
            if links.calendars.isEmpty { intro } else { known }
            if links.calendars.count < LinkedCalendars.maximum { adding }
            steps
            promise
        }
        .navigationTitle("Canvas, Moodle y otros")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { LinkedCalendarView(id: $0) }
        .onAppear { links.refresh() }
    }

    private var intro: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                IconBadge(symbol: "graduationcap", tint: Theme.Colors.focusAccent, size: 52).accessibilityHidden(true)
                Text("Tus pruebas y entregas, solas en tu agenda").font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text("Pega el enlace de tu calendario una vez. Focus lo lee, te avisa con tiempo y se pone al día cuando algo cambia.")
                    .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 6)
        }
    }

    private var known: some View {
        Section("Tus calendarios") {
            ForEach(links.calendars) { calendar in
                Button { opened = calendar.id } label: {
                    HStack(spacing: 14) {
                        Circle().fill(FocusEvent.color(ofCalendar: calendar.colorHex) ?? Theme.Colors.focusAccent).frame(width: 10, height: 10).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(calendar.name).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                            Text(status(calendar)).font(.footnote).foregroundStyle(links.problems[calendar.id] == nil ? Theme.Colors.textSecondary : Theme.Colors.warning)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        RowArrow()
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("links.row.\(calendar.name)")
            }
        }
    }

    private func status(_ calendar: LinkedCalendar) -> String {
        if links.problems[calendar.id] != nil { return links.problems[calendar.id] == .gone ? "El enlace ya no sirve" : "No se pudo leer" }
        if links.reading.contains(calendar.id), calendar.lastRead == nil { return "Leyendo…" }
        return calendar.count == 0 ? "Nada por venir" : "\(calendar.count) por venir"
    }

    private var adding: some View {
        Section {
            HStack(spacing: 10) {
                TextField("Enlace del calendario", text: $text)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($isWriting)
                    .onSubmit(add)
                    .disabled(links.isAdding)
                    .accessibilityIdentifier("links.field")
                if text.isEmpty {
                    PasteLinkButton { pasted in
                        text = pasted ?? ""
                        if pasted == nil { problem = .notLink } else { add() }
                    }
                } else if !links.isAdding {
                    Button { (text, problem) = ("", nil) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.Colors.textTertiary).frame(width: 32, height: 44) }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Borrar el enlace")
                }
            }
            .frame(minHeight: 44)
            if links.isAdding {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Leyendo tu calendario…").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                }
                .accessibilityElement(children: .combine)
            } else if !text.isEmpty {
                Button("Agregar a mi agenda", action: add)
                    .buttonStyle(FocusPrimaryButtonStyle())
                    .padding(.vertical, 6)
                    .listRowSeparator(.hidden)
                    .accessibilityIdentifier("links.add")
            }
            if let problem, !links.isAdding {
                Label(problem.text, systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .listRowSeparator(.hidden)
                    .accessibilityIdentifier("links.problem")
            }
        } header: {
            Text(links.calendars.isEmpty ? "Tu enlace" : "Agregar otro")
        } footer: {
            Text("También puedes pegárselo a Focus en la conversación.")
        }
    }

    private var steps: some View {
        Section {
            ChoiceRow("Está en", LinkGuide.allCases, selection: $guide) { $0.name }.accessibilityIdentifier("links.guide")
            ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(index + 1)").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.Colors.focusAccent)
                    Text(step).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Dónde encontrarlo")
        } footer: {
            if let note = guide.note { Text(note) }
        }
    }

    private var promise: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Label("Focus solo lo lee: no crea, cambia ni borra nada ahí.", systemImage: "eye")
                Label("El enlace queda en el Llavero de este iPhone. No pasa por Focus en la nube ni por el asistente.", systemImage: "lock")
                Label("Cuando le escribes al asistente, los nombres y las horas van con tu mensaje a OpenAI, como el resto de tu agenda.", systemImage: "arrow.up.forward")
            }
            .font(.subheadline)
            .foregroundStyle(Theme.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
        }
    }

    private func add() {
        isWriting = false
        guard !links.isAdding else { return }
        guard let address = CalendarAddress(text) else { return problem = .notLink }
        problem = nil
        Task {
            do {
                let calendar = try await links.add(address)
                text = ""
                HapticManager.shared.success()
                // Lo que trajo se ve al tiro, y ahí mismo se le cambia el nombre.
                opened = calendar.id
            } catch {
                problem = error as? LinkedCalendars.Problem ?? .unavailable
                HapticManager.shared.warning()
            }
        }
    }
}

/// Uno de esos calendarios: qué trae, si avisa, cómo se llama y cómo quitarlo.
struct LinkedCalendarView: View {
    let id: UUID

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var links = LinkedCalendars.shared
    @State private var name = ""
    @State private var asksToRemove = false
    @FocusState private var isNaming: Bool

    var body: some View {
        let calendar = links.calendars.first { $0.id == id }
        FocusList {
            if let calendar {
                ahead(calendar)
                Section {
                    Toggle("Avisarme", isOn: Binding(get: { calendar.isSilent != true }, set: { links.setAlerts($0, for: id) })).accessibilityIdentifier("link.alerts")
                } footer: {
                    Text(calendar.isSilent == true ? "Lo verás en tu agenda, sin avisos." : calendar.kind.isSchool
                         ? "Una entrega, el día antes \(evening) y otra vez ese día. Una prueba, el día antes y una hora antes."
                         : "Como cualquier actividad tuya: un rato antes y a la hora.")
                }
                Section {
                    TextField("Nombre", text: $name)
                        .submitLabel(.done)
                        .focused($isNaming)
                        .onSubmit(rename)
                        .accessibilityIdentifier("link.name")
                } header: { Text("Cómo se llama") } footer: { Text("Viene de \(calendar.host).") }
                Section {
                    Button("Quitar de Focus", role: .destructive) { asksToRemove = true }.accessibilityIdentifier("link.remove")
                }
            }
        }
        .navigationTitle(calendar?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .alert("¿Quitar «\(calendar?.name ?? "")»?", isPresented: $asksToRemove) {
            Button("Quitar", role: .destructive) {
                links.remove(id)
                HapticManager.shared.tick()
                dismiss()
            }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Lo que trajo deja de verse en Focus. Allá no se borra nada.") }
        .onAppear { name = calendar?.name ?? "" }
        .onChange(of: isNaming) { _, isNaming in if !isNaming { rename() } }
        .onDisappear(perform: rename)
    }

    private func ahead(_ calendar: LinkedCalendar) -> some View {
        let now = Date(), next = links.next(of: id, now: now)
        return Section {
            if next.isEmpty { Text("Todavía no trae nada con hora. Lo que pongan ahí aparecerá solo.").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary) }
            ForEach(next.prefix(5)) { event in
                HStack(spacing: 14) {
                    Image(systemName: event.isDelivery ? "tray.and.arrow.up" : ActivityArt.of(event.title, kind: event.section.rawValue).symbol)
                        .font(.body.weight(.light)).foregroundStyle(event.accentColor).frame(width: 26).accessibilityHidden(true)
                        .leavesRoomForWords(from: .accessibility3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title).foregroundStyle(Theme.Colors.textPrimary)
                        Text([when(event.startTime, now), event.subtitle].compactMap { $0 }.joined(separator: " · ")).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            if links.problems[id] != nil, !links.reading.contains(id) {
                Label((links.problems[id] == .gone ? LinkedCalendars.Problem.gone.text : "No se pudo leer de nuevo. Se ve lo último que Focus alcanzó a leer."), systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(Theme.Colors.warning).fixedSize(horizontal: false, vertical: true)
            }
            Button(links.reading.contains(id) ? "Leyendo…" : "Leer ahora") { links.read(id) }
                .disabled(links.reading.contains(id))
                .accessibilityIdentifier("link.read")
        } header: {
            Text(next.count > 5 ? "Lo próximo, de \(next.count)" : "Lo próximo")
        } footer: {
            if let read = calendar.lastRead { Text(NotificationCopy.closed("Leído \(FocusStarterPlanner.dayName(read, now: now, calendar: .current)) \(NotificationCopy.atClock(read))") + " Se lee solo al abrir Focus.") }
        }
    }

    /// «A las 18:00», como dé la hora el iPhone.
    private var evening: String { NotificationCopy.atClock(Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()) }

    /// «Mañana a las 14:00», «El 9 de enero a las 10:00».
    private func when(_ date: Date, _ now: Date) -> String {
        let day = FocusStarterPlanner.dayName(date, now: now, calendar: .current)
        return "\(day.prefix(1).uppercased() + day.dropFirst()) \(NotificationCopy.atClock(date))"
    }

    private func rename() {
        guard let calendar = links.calendars.first(where: { $0.id == id }), name != calendar.name else { return }
        if !links.rename(id, to: name) { name = calendar.name }
    }
}

/// «Pegar» del iPhone: toma el enlace copiado sin preguntar por el permiso, porque es la persona quien lo toca.
struct PasteLinkButton: View {
    /// `nil`: lo copiado no trae texto.
    let use: (String?) -> Void

    var body: some View {
        PasteButton(supportedContentTypes: [.url, .plainText]) { providers in
            Task { @MainActor in use(await Self.text(in: providers)) }
        }
        .buttonBorderShape(.capsule)
        .labelStyle(.titleOnly)
        // El iPhone escribe siempre en blanco: con el acento claro del modo oscuro no se leía bien.
        .tint(Theme.Colors.actionFill)
    }

    @MainActor
    private static func text(in providers: [NSItemProvider]) async -> String? {
        for provider in providers {
            for kind in [NSURL.self, NSString.self] as [NSItemProviderReading.Type] where provider.canLoadObject(ofClass: kind) {
                let found: String? = await withCheckedContinuation { continuation in
                    _ = provider.loadObject(ofClass: kind) { value, _ in continuation.resume(returning: (value as? NSURL)?.absoluteString ?? value as? String) }
                }
                if let found, !found.isEmpty { return found }
            }
        }
        return nil
    }
}

/// Dónde da su enlace cada servicio. Los botones cambian de nombre según el idioma y la universidad: se dice también dónde están.
enum LinkGuide: CaseIterable, Hashable {
    case canvas, moodle, blackboard, google, outlook

    var name: String {
        switch self {
        case .canvas: return "Canvas"
        case .moodle: return "Moodle"
        case .blackboard: return "Blackboard"
        case .google: return "Google"
        case .outlook: return "Outlook"
        }
    }

    var steps: [String] {
        switch self {
        case .canvas: return ["Abre Canvas en el navegador y entra en «Calendario».", "Al final de la columna de la derecha, toca el enlace del calendario («Calendar Feed»).", "Copia la dirección que aparece y pégala aquí."]
        case .moodle: return ["Abre Moodle en el navegador y entra en «Calendario».", "Al final de la página, toca el botón para exportarlo («Export calendar»).",
                              "Elige todos los eventos y el periodo más largo, y pide la dirección («Get calendar URL»).", "Cópiala y pégala aquí."]
        case .blackboard: return ["Abre Blackboard en el navegador y entra en «Calendario».", "Toca la rueda de arriba a la derecha y después «Compartir calendario».", "Copia la dirección y pégala aquí."]
        case .google: return ["Abre Google Calendar en un computador y entra en «Configuración».", "Elige tu calendario en la columna de la izquierda y baja hasta «Integrar el calendario».",
                              "Copia la «Dirección secreta en formato iCal» y pégala aquí."]
        case .outlook: return ["Abre Outlook en el navegador y entra en Configuración → Calendario → «Calendarios compartidos».", "En «Publicar un calendario», elige el tuyo y que se vean todos los detalles.",
                               "Copia el enlace ICS y pégalo aquí."]
        }
    }

    var note: String? {
        switch self {
        case .canvas, .moodle, .blackboard: return "Quien tenga ese enlace puede ver tu calendario: no lo compartas."
        case .google, .outlook: return "Si es del trabajo o de la universidad, puede que no te dejen sacarlo. En ese caso, conecta «Tu calendario» en Conexiones."
        }
    }
}
