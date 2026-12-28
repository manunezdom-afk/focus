import SwiftUI

/// «Encargos», desde la pestaña Focus: lo que la persona dejó para averiguar, lo que ya está y lo que Focus vigila.
struct ErrandsPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var toast: ToastManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
    /// Lo que no se resuelve buscando sigue conversando.
    let onAsk: (String) -> Void
    @State private var draft: ErrandDraft?
    @State private var booking: Booking?
    /// La investigación que está leyendo entera.
    @State private var reading: Errand?
    /// La tarjeta que la persona abrió. Sin elegir, la primera que está lista.
    @State private var opened: UUID?
    /// Las que muestran todas sus opciones.
    @State private var whole: Set<UUID> = []

    private static let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    /// Las opciones que se ven sin pedir más.
    private static let glance = 4

    private struct Booking: Identifiable {
        let errand: Errand
        let option: Errand.Option
        var id: String { option.source.url }
    }

    private var now: Date { NovaResponder.referenceNow }
    private var stacked: Bool { dynamicTypeSize.isAccessibilitySize }
    private var change: Animation? { reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88) }

    var body: some View {
        let cards = Errands.cards(store.errands), watched = Errands.watched(store.errands)
        let open = opened ?? cards.first { $0.phase == .ready }?.id
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Lo que se va lo hace primero: si se desvanece de a poco, lo de abajo sube por encima de sus letras.
                if cards.isEmpty && watched.isEmpty { invitation.transition(.page()) }
                ForEach(cards) { errand in
                    card(errand, isOpen: errand.id == open)
                        .transition(reduceMotion ? .opacity : .page(from: .scale(scale: 0.96)))
                }
                if !watched.isEmpty { attentive(watched) }
            }
            .animation(change, value: store.errands)
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 28)
        }
        .modifier(ReadableTitleBar())
        .background { FocusAmbientBackground() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ZStack {
                if store.canUndo { LastChangeBanner(surface: "errands").padding(.horizontal, 20).padding(.vertical, 8).transition(.page()) }
            }
            .animation(change, value: store.canUndo)
        }
        .navigationTitle("Encargos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { write(ErrandDraft()) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Nuevo encargo")
                    .accessibilityIdentifier("errand.new")
            }
        }
        .sheet(item: $draft) { draft in ErrandSheet(draft: draft) { send($0, from: draft) } }
        .sheet(item: $booking) { booking in bookingSheet(booking) }
        .sheet(item: $reading) { errand in if let report = errand.report { ResearchView(errand: errand, report: report) } }
    }

    // MARK: Pedirlo

    private var invitation: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Encárgame algo").font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                Text("Lo busco en internet, reviso cada página y te aviso. Tú sigues con lo tuyo.")
                    .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            ChipFlow(spacing: 8) {
                ForEach(ErrandIdea.all(for: store.birthdayBook, now: now)) { idea in
                    Button { write(ErrandDraft(text: idea.start)) } label: {
                        Label(idea.title, systemImage: idea.symbol)
                            .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 44)
                            .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("errand.idea.\(idea.id)")
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("errand.invitation")
    }

    private func write(_ next: ErrandDraft) {
        guard next.kind != .new || Errands.hasRoom(store.errands) else {
            return toast.show(.warning("Ya tienes \(Errands.limit) encargos. Quita uno para dejarme otro."))
        }
        draft = next
    }

    private func send(_ text: String, from draft: ErrandDraft) {
        withAnimation(change) {
            switch draft.kind {
            case .new:
                if store.takeErrand(text) == nil { toast.show(.warning("No pude anotar el encargo. Inténtalo otra vez.")) }
            case .answer(let errand): store.answerErrand(errand.id, with: text)
            case .again(let errand): store.repeatErrand(errand.id, as: text)
            }
        }
    }

    // MARK: Cada uno

    @ViewBuilder private func card(_ errand: Errand, isOpen: Bool) -> some View {
        if errand.phase == .ready, !isOpen { closedCard(errand).transition(.page()) } else {
            // De buscar a encontrar, la tarjeta queda en su lugar y solo lo de adentro deja paso a lo nuevo.
            frame(errand, calls: errand.phase == .ready || errand.phase == .question) { inside(errand).transition(.page()) }
                .transition(.page())
        }
    }

    @ViewBuilder private func inside(_ errand: Errand) -> some View {
        switch errand.phase {
        case .ready: ready(errand)
        case .searching: searching(errand)
        case .question:
            text(errand.summary)
            Button("Responder") { write(ErrandDraft(kind: .answer(errand))) }
                .buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("errand.answer")
        case .nothing:
            text(errand.summary.isEmpty ? "Busqué y no encontré algo que sirva." : errand.summary)
            if let problem = errand.problem { note(problem, "exclamationmark.circle") }
            pill("Pedirlo de otra forma", "errand.again") { write(ErrandDraft(kind: .again(errand), text: errand.details ?? errand.request)) }
        case .cannot:
            text("Esto no lo puedo resolver buscando en internet, pero podemos verlo conversando.")
            pill("Hablarlo con \(AssistantBrand.displayName)", "errand.talk") {
                store.closeErrand(errand.id)
                onAsk(errand.details ?? errand.request)
            }
        case .failed:
            text(errand.problem ?? "No pude terminarlo.")
            pill("Reintentar", "errand.retry") { withAnimation(change) { store.repeatErrand(errand.id) } }
        case .waiting, .watching: text(errand.problem ?? "Lo retomo mañana.")
        }
    }

    /// El título, su ✕ y lo que corresponda debajo.
    private func frame<Content: View>(_ errand: Errand, calls: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: Errands.symbol(errand)).font(.body).foregroundStyle(Theme.Colors.focusAccent)
                    .iconColumn().padding(.top, 1).accessibilityHidden(true)
                Text(errand.title).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("errand.title")
                close(errand)
            }
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Colors.surface, in: Self.shape)
        // Siempre está, aunque no se vea: al aparecer recién con la respuesta, tenía otro tamaño que la tarjeta que crece.
        .overlay { Self.shape.strokeBorder(Theme.Colors.actionGradient.opacity(0.6), lineWidth: 1.2).opacity(calls ? 1 : 0) }
        .contextMenu {
            Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                openURL(HilanteReport.mailURL(for: WebLinks.spelledOut(in: Errands.message(errand, now: now))))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("errand.card")
    }

    private func close(_ errand: Errand) -> some View {
        let label = errand.phase == .searching ? "Cancelar el encargo" : errand.watch != nil ? "Listo, sigue atento" : "Quitar"
        return Button { withAnimation(change) { _ = store.closeErrand(errand.id) } } label: {
            Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.textSecondary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, -12).padding(.trailing, -14).padding(.bottom, -14)
        .accessibilityLabel(label)
        .accessibilityIdentifier("errand.close")
    }

    private func text(_ text: String) -> some View {
        Text(text.ownClock).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("errand.text")
    }

    private func note(_ text: String, _ symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).imageScale(.small).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
        .accessibilityElement(children: .combine)
    }

    private func pill(_ title: String, _ identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).deskPill() }
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)
    }

    private func searching(_ errand: Errand) -> some View {
        let waits = store.sessionEnded ? "Entra otra vez a tu cuenta y sigo con esto."
            : store.errandsOffline ? "Sin conexión. Sigo apenas vuelva." : nil
        return VStack(alignment: .leading, spacing: 12) {
            text(waits ?? (Errands.isBig(errand) ? "Es una investigación grande: busco por partes, reviso cada página y te escribo la respuesta completa. Puede tomar un minuto."
                : "Busco en internet y reviso cada página. Suele tomar menos de un minuto."))
            if waits == nil { ErrandWorkingBar() }
        }
    }

    // MARK: Listo

    private func closedCard(_ errand: Errand) -> some View {
        Button { withAnimation(change) { opened = errand.id } } label: {
            HStack(spacing: 14) {
                Image(systemName: Errands.symbol(errand)).font(.body).foregroundStyle(Theme.Colors.focusAccent)
                    .iconColumn().accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(errand.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    Text(errand.summary.ownClock).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).lineLimit(stacked ? nil : 1)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .focusPanel()
            .contentShape(Self.shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Muestra lo que encontré")
        .accessibilityIdentifier("errand.open")
    }

    private func ready(_ errand: Errand) -> some View {
        let shown = whole.contains(errand.id) ? errand.options : Array(errand.options.prefix(Self.glance))
        return VStack(alignment: .leading, spacing: 14) {
            if !errand.summary.isEmpty { text(errand.summary) }
            VStack(spacing: 0) {
                if let report = errand.report {
                    FocusDivider()
                    wholeReport(errand, report)
                }
                ForEach(shown, id: \.source.url) { option in
                    FocusDivider()
                    row(option)
                }
                if shown.count < errand.options.count {
                    FocusDivider()
                    Button { withAnimation(change) { _ = whole.insert(errand.id) } } label: {
                        Text("Ver \(errand.options.count - shown.count) más").font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.Colors.focusAccent).frame(maxWidth: .infinity).focusTapTarget()
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("errand.all")
                }
            }
            if errand.watch != nil { note("Lo sigo mirando y te aviso si cambia.", "eye") }
            if let problem = errand.problem { note(problem, "info.circle") }
            if errand.isLookingForMore {
                VStack(alignment: .leading, spacing: 10) {
                    note("Busco más opciones", "magnifyingglass")
                    ErrandWorkingBar()
                }
            }
            if !errand.options.isEmpty { actions(errand) }
        }
    }

    /// La respuesta completa no cabe en la tarjeta: de qué trata, y se abre entera.
    private func wholeReport(_ errand: Errand, _ report: Errand.Report) -> some View {
        Button { reading = errand } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Leer la investigación completa").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    Text(Errands.contents(report)).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).lineLimit(stacked ? nil : 2)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary).accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("errand.report")
    }

    /// Cada opción abre la página que Focus revisó.
    @ViewBuilder private func row(_ option: Errand.Option) -> some View {
        if let link = option.source.link {
            Link(destination: link) {
                let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                layout {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(option.title.ownClock).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        if let when = Errands.when(option, now: now) {
                            Text(when).font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                        }
                        if !option.detail.isEmpty { Text(option.detail.ownClock).font(.footnote).foregroundStyle(Theme.Colors.textSecondary) }
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(option.source.title)
                            Image(systemName: "arrow.up.right").imageScale(.small)
                        }
                        .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.novaAccent)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let price = option.price { priceTag(price, unsure: option.unsure == true) }
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .combine)
            .accessibilityHint("Abre la página en el navegador")
            .accessibilityIdentifier("errand.option")
        }
    }

    private func priceTag(_ price: String, unsure: Bool) -> some View {
        VStack(alignment: stacked ? .leading : .trailing, spacing: 2) {
            Text(price).font(.subheadline.weight(.bold)).foregroundStyle(Theme.Colors.textPrimary)
            if unsure { Text("Confírmalo ahí").font(.caption2).foregroundStyle(Theme.Colors.textSecondary) }
        }
        .multilineTextAlignment(stacked ? .leading : .trailing)
        .frame(maxWidth: stacked ? .infinity : 116, alignment: stacked ? .leading : .trailing)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Agendarlo

    /// Lo que ya puso en la agenda desde este encargo.
    private func booked(_ errand: Errand) -> FocusEvent? {
        let pages = Set(errand.options.compactMap { $0.source.link?.absoluteString })
        return store.events.filter { $0.url.map(pages.contains) == true && $0.startTime > now && $0.status != .cancelled }.min { $0.startTime < $1.startTime }
    }

    @ViewBuilder private func actions(_ errand: Errand) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 8))
        let event = booked(errand)
        if let event { note("En tu agenda: \(FocusDesk.span(event.startTime, nil, now: now, calendar: .current).lowercasedFirst)", "calendar") }
        layout {
            if event == nil { schedule(errand) }
            if errand.canHaveMore, !errand.isLookingForMore {
                Button { withAnimation(change) { store.moreForErrand(errand.id) } } label: { Text("Más opciones").focusQuietPill(wide: stacked || event != nil) }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityIdentifier("errand.more")
            }
        }
    }

    @ViewBuilder private func schedule(_ errand: Errand) -> some View {
        let label = Errands.scheduleLabel(errand, now: now)
        if errand.options.count == 1 {
            Button { book(errand.options[0], of: errand) } label: { oneLine(label) }
                .buttonStyle(FocusPrimaryButtonStyle())
                .accessibilityIdentifier("errand.schedule")
        } else {
            Menu {
                Section("¿Cuál?") {
                    ForEach(errand.options, id: \.source.url) { option in
                        Button([option.title, option.price].compactMap { $0 }.joined(separator: ", ")) { book(option, of: errand) }
                    }
                }
            } label: { oneLine(label) }
                .menuStyle(.button)
                .buttonStyle(FocusPrimaryButtonStyle())
                .accessibilityIdentifier("errand.schedule")
        }
    }

    /// Con «Más opciones» al lado cabe justo: se achica un poco antes de partirse en dos.
    private func oneLine(_ label: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(label).lineLimit(1)
            Text(label).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(label)
        }
        .padding(.horizontal, -10)
    }

    private func book(_ option: Errand.Option, of errand: Errand) {
        guard let moment = Errands.moment(option, now: now) else { return booking = Booking(errand: errand, option: option) }
        put(option, of: errand, at: moment)
    }

    private func put(_ option: Errand.Option, of errand: Errand, at slot: DateInterval) {
        if !store.scheduleErrand(option, of: errand, at: slot) { toast.show(.warning("No pude agendarlo. Inténtalo otra vez.")) }
    }

    private func bookingSheet(_ booking: Booking) -> some View {
        let days = FreeTime.days(events: store.events + store.systemEvents, tasks: [], about: store.aboutMe, now: now, calendar: .current)
        let options = Errands.slots(booking.option, days: days, now: now)
        let event = Errands.event(booking.option, of: booking.errand, at: DateInterval(start: now, duration: 0), now: now)
        return SlotSheet(title: event.title, heading: "¿Cuándo?", start: options.first?.start ?? now.addingTimeInterval(3600),
                         duration: options.first?.duration ?? 1800, options: options) { slot in
            self.booking = nil
            put(booking.option, of: booking.errand, at: slot)
        }
    }

    // MARK: Atento

    private func attentive(_ errands: [Errand]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                ForEach(errands) { errand in
                    if errand.id != errands.first?.id { FocusDivider.row(54) }
                    watchRow(errand)
                }
            }
            .focusPanel()
            Text("Lo miro una vez al día. Si pasas días sin abrir Focus, el iPhone puede demorarlo.")
                .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
        }
    }

    private func watchRow(_ errand: Errand) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "eye").font(.body).foregroundStyle(Theme.Colors.focusAccent)
                .iconColumn().accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(errand.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                Text(Errands.lookedAt(errand, now: now)).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("errand.watch")
            Menu {
                if let link = errand.options.first?.source.link { Link(destination: link) { Label("Abrir la página", systemImage: "arrow.up.right") } }
                Button("Dejar de vigilar", systemImage: "eye.slash", role: .destructive) { withAnimation(change) { _ = store.closeErrand(errand.id) } }
            } label: {
                Image(systemName: "ellipsis").font(.body).foregroundStyle(Theme.Colors.textSecondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Opciones de \(errand.title)")
            .accessibilityIdentifier("errand.watch.options")
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 8)
    }
}

/// Por dónde empezar: abre la hoja con la frase ya comenzada.
struct ErrandIdea: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let start: String

    /// Con un cumpleaños cerca, el regalo es para esa persona.
    static func all(for book: BirthdayBook, now: Date) -> [ErrandIdea] {
        let near = Birthdays.upcoming(book.people, now: now).first { $0.days <= 30 }?.person.name
        return [
            ErrandIdea(id: "gift", title: near.map { "Un regalo para \($0)" } ?? "Un regalo", symbol: "gift",
                       start: near.map { "Búscame un regalo para \($0), hasta $" } ?? "Búscame un regalo para "),
            ErrandIdea(id: "prices", title: "Comparar precios", symbol: "tag", start: "Compara precios de "),
            ErrandIdea(id: "paperwork", title: "Un trámite", symbol: "doc.text", start: "Averigua qué necesito para "),
            ErrandIdea(id: "watch", title: "Avísame si cambia", symbol: "eye", start: "Avísame si cambia "),
        ]
    }
}

struct ErrandDraft: Identifiable {
    enum Kind: Equatable { case new, answer(Errand), again(Errand) }
    let id = UUID()
    var kind = Kind.new
    var text = ""
    /// Lo que Focus dejó escrito ya dice todo: se puede mandar así.
    var isComplete = false
}

/// Dónde se escribe un encargo, o el dato que faltaba.
struct ErrandSheet: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dismiss) private var dismiss
    let draft: ErrandDraft
    let onSend: (String) -> Void
    @State private var text: String
    @State private var asksConsent = false
    @FocusState private var writing: Bool

    init(draft: ErrandDraft, onSend: @escaping (String) -> Void) {
        self.draft = draft
        self.onSend = onSend
        _text = State(initialValue: draft.text)
    }

    private var said: String { Errands.tidy(text) }

    private var canSend: Bool {
        if case .answer = draft.kind { return !said.isEmpty && said.count <= Errands.longestDetails }
        // La frase que Focus dejó empezada todavía no dice nada.
        return (Errands.shortest...Errands.longestDetails).contains(said.count) && (draft.isComplete || draft.text.isEmpty || said != Errands.tidy(draft.text) || draft.kind != .new)
    }

    private var title: String {
        switch draft.kind {
        case .new: return "Nuevo encargo"
        case .answer: return "Falta un dato"
        case .again: return "De otra forma"
        }
    }

    private var hint: String {
        if case .answer = draft.kind { return "Tu respuesta" }
        return "Búscame, compara, averigua, avísame si…"
    }

    var body: some View {
        NavigationStack {
            FocusForm {
                if case .answer(let errand) = draft.kind {
                    SheetHeading(text: errand.summary).accessibilityIdentifier("errand.question")
                }
                Section {
                    TextField(hint, text: $text, axis: .vertical)
                        .lineLimit(3...10)
                        .focused($writing)
                        .accessibilityIdentifier("errand.field")
                } footer: { footer }
            }
            .focusSheetTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(draft.kind == .new ? "Encargar" : "Enviar") { send() }.disabled(!canSend)
                        .accessibilityIdentifier("errand.send")
                }
            }
        }
        .focusPartialSheet([.medium, .large])
        .onAppear { writing = true }
        .sheet(isPresented: $asksConsent, onDismiss: { if NovaAIConsent.granted { send() } }) {
            NovaAIConsentSheet(onAccept: { store.grantAIConsent(); asksConsent = false }, onDecline: { asksConsent = false })
        }
    }

    @ViewBuilder private var footer: some View {
        if said.count > Errands.longestDetails { Text("Es muy largo: puedo leer hasta \(Errands.longestDetails.formatted(.number.locale(Locale(identifier: "es_CL")))) letras de una vez.") }
        else if case .answer = draft.kind { EmptyView() }
        else { Text("Mientras más detalles, mejor: para quién es, cuánto quieres gastar, en qué comuna. Busco sin tu nombre ni tus datos.") }
    }

    private func send() {
        guard canSend else { return }
        guard NovaAIConsent.granted else { writing = false; asksConsent = true; return }
        dismiss()
        onSend(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// Focus está buscando. Sin porcentaje: nadie sabe cuánto falta.
private struct ErrandWorkingBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FlowingLight(isStill: reduceMotion)
            .frame(height: 4)
            .background(Theme.Colors.focusAccentSoft)
            .clipShape(Capsule())
            .accessibilityHidden(true)
    }
}

/// Luces que cruzan la barra sin parar ni saltar: cuando sale una, ya viene entrando la otra. Las mueve el iPhone y no la
/// pantalla de Focus, así que van parejas aunque Focus esté ocupado con otra cosa.
struct FlowingLight: UIViewRepresentable {
    var isStill = false

    func makeUIView(context: Context) -> Track { Track() }
    func updateUIView(_ track: Track, context: Context) { track.isStill = isStill }

    final class Track: UIView {
        /// Cada cuánto pasa una luz, y a cuántos anchos de barra viene la siguiente.
        static let turn: CFTimeInterval = 1.5
        static let distance: CGFloat = 1.2
        let lights = CAGradientLayer()
        private var laidOut = CGSize.zero
        var isStill = false { didSet { if isStill != oldValue { rebuild() } } }

        override init(frame: CGRect) {
            super.init(frame: frame)
            (clipsToBounds, isUserInteractionEnabled) = (true, false)
            (lights.startPoint, lights.endPoint) = (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
            layer.addSublayer(lights)
            registerForTraitChanges(FocusPalette.traits) { (track: Track, _: UITraitCollection) in track.paint() }
        }

        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.size != laidOut { rebuild() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { rebuild() }
        }

        private func rebuild() {
            guard bounds.width > 0 else { return }
            laidOut = bounds.size
            let step = bounds.width * Self.distance
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            lights.removeAllAnimations()
            lights.frame = isStill ? bounds : CGRect(x: -step, y: 0, width: step * 2, height: bounds.height)
            paint()
            if !isStill {
                let flow = CABasicAnimation(keyPath: "transform.translation.x")
                (flow.fromValue, flow.toValue, flow.duration, flow.repeatCount) = (0, step, Self.turn, .infinity)
                // La fase sale del reloj: si la tarjeta se dibuja otra vez, la luz sigue por donde iba.
                flow.timeOffset = CACurrentMediaTime().truncatingRemainder(dividingBy: Self.turn)
                // Que siga ahí al volver a Focus.
                flow.isRemovedOnCompletion = false
                lights.add(flow, forKey: "flow")
            }
            CATransaction.commit()
        }

        private func paint() {
            func tone(_ color: Color, _ alpha: CGFloat) -> CGColor { UIColor(color).resolvedColor(with: traitCollection).withAlphaComponent(alpha).cgColor }
            let tail = Theme.Colors.focusAccent, head = Theme.Colors.novaAccent
            guard !isStill else { return (lights.colors, lights.locations) = ([tone(tail, 0.5), tone(head, 0.5)], nil) }
            let light = [tone(tail, 0), tone(tail, 1), tone(head, 1), tone(head, 0)]
            (lights.colors, lights.locations) = (light + light, [0, 0.16, 0.25, 0.3, 0.5, 0.66, 0.75, 0.8])
        }
    }
}

/// De qué se trata una hoja con lista. Con el margen de las filas: más al borde, la esquina redonda del bloque le cortaba
/// la primera letra del último renglón.
private struct SheetHeading: View {
    let text: String

    var body: some View {
        Section {
            Text(text).font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .listRowBackground(Color.clear)
        }
        .listSectionSpacing(.compact)
    }
}

/// Los próximos ratos libres, o el día y la hora que elija la persona.
struct SlotSheet: View {
    let title: String
    let heading: String
    let duration: TimeInterval
    let options: [DateInterval]
    let onPick: (DateInterval) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Date

    init(title: String, heading: String, start: Date, duration: TimeInterval, options: [DateInterval], onPick: @escaping (DateInterval) -> Void) {
        self.title = title
        self.heading = heading
        self.duration = duration
        self.options = options
        self.onPick = onPick
        _chosen = State(initialValue: start)
    }

    var body: some View {
        NavigationStack {
            FocusForm {
                SheetHeading(text: title)
                if !options.isEmpty {
                    Section("Ratos libres") {
                        ForEach(options, id: \.start) { slot in
                            Button { onPick(slot) } label: {
                                HStack {
                                    Text(FocusDesk.span(slot.start, duration > 0 ? slot.end : nil, now: NovaResponder.referenceNow, calendar: .current))
                                        .foregroundStyle(Theme.Colors.textPrimary)
                                    Spacer(minLength: 8)
                                    Text("Agendar").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("desk.slot")
                        }
                    }
                }
                Section("Otro momento") {
                    DateRow("Día y hora") {
                        DatePicker("Día y hora", selection: $chosen, in: NovaResponder.referenceNow..., displayedComponents: [.date, .hourAndMinute])
                            .accessibilityIdentifier("desk.picker")
                    }
                    Button("Agendar a esa hora") { onPick(DateInterval(start: chosen, duration: duration)) }
                        .disabled(chosen <= NovaResponder.referenceNow)
                        .accessibilityIdentifier("desk.pick")
                }
            }
            .navigationTitle(heading)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
        .focusPartialSheet([.fraction(0.7), .large])
    }
}

private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
