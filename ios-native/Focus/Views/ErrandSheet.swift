import SwiftUI

/// Por dónde empezar un encargo. Con un cumpleaños cerca, el regalo ya es para esa persona.
struct ErrandStart: Identifiable {
    let idea: ErrandMaker.Idea
    let title: String
    /// La primera respuesta, si Focus ya la sabe.
    var first: String?
    var id: String { idea.rawValue }

    static func all(for book: BirthdayBook, now: Date) -> [ErrandStart] {
        let near = Birthdays.upcoming(book.people, now: now).first { $0.days <= 30 }?.person
        return ErrandMaker.Idea.allCases.map { idea in
            guard idea == .gift, let near else { return ErrandStart(idea: idea, title: idea.title) }
            return ErrandStart(idea: idea, title: "Un regalo para \(near.who)", first: ErrandMaker.label(of: near))
        }
    }
}

/// Las ideas, una al lado de la otra. Son las mismas en la página vacía y en la hoja que abre «+».
struct ErrandStarts: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dynamicTypeSize) private var typeSize
    var identifier = "errand.start"
    let onPick: (ErrandStart) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("¿Qué te averiguo?").font(.title2.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary).accessibilityAddTraits(.isHeader)
                Text("Toca una idea y la armamos juntos. Busco en internet, reviso cada página y te aviso.").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            let starts = ErrandStart.all(for: store.birthdayBook, now: NovaResponder.referenceNow), across = typeSize.isAccessibilitySize ? 1 : 2
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: across), spacing: 10) {
                ForEach(Array(starts.enumerated()), id: \.element.id) { index, start in
                    let first = index / across * across
                    card(start, beside: starts[first..<min(first + across, starts.count)])
                }
            }
        }
    }

    /// `beside`: las de su renglón. Cada una guarda el alto del nombre más largo: con «Un regalo para Ana» en dos líneas, la de
    /// al lado quedaba más baja y a media altura.
    private func card(_ start: ErrandStart, beside: ArraySlice<ErrandStart>) -> some View {
        Button {
            HapticManager.shared.tick()
            onPick(start)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: start.idea.symbol).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent).frame(height: 22).accessibilityHidden(true)
                ZStack(alignment: .topLeading) {
                    ForEach(beside) { Text($0.title).hidden() }
                    Text(start.title)
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
            .focusPanel()
        }
        .buttonStyle(.focusPress)
        .accessibilityIdentifier("\(identifier).\(start.id)")
    }
}

/// «Dímelo con tus palabras»: la otra puerta, siempre a la vista.
struct SayItButton: View {
    let title: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button {
            HapticManager.shared.tick()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "mic").font(.footnote.weight(.semibold)).accessibilityHidden(true)
                Text(title)
            }
            .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
            .frame(maxWidth: .infinity).focusTapTarget()
        }
        .buttonStyle(.plain).tapsOnly()
        .accessibilityIdentifier(identifier)
    }
}

struct ErrandDraft: Identifiable {
    enum Kind: Equatable { case new, answer(Errand), again(Errand) }
    let id = UUID()
    var kind = Kind.new
    /// Lo que se eligió para empezar. Sin nada, la hoja pregunta qué averiguar.
    var start: ErrandStart?
    /// Prefirió decirlo: la hoja abre escuchando.
    var isSaid = false
    /// Lo que ya está escrito: el pedido de antes, o el que Focus dejó listo.
    var text = ""
}

/// Dónde se arma un encargo, o se contesta el dato que faltaba. Se hace tocando o hablando: abrirla y encontrar el teclado con una
/// frase a medias le quitaba la magia (pedido del dueño, 01-01-2027).
struct ErrandSheet: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let draft: ErrandDraft
    let onSend: (String) -> Void

    private enum Page: Hashable { case starts, maker, words, reply }
    @State private var page: Page
    @State private var trail: [Page] = []
    @State private var maker: ErrandMaker?
    /// Tocó «Otra persona»: esa pregunta se contesta con sus palabras.
    @State private var isOwn = false
    @StateObject private var saying = Saying()
    @StateObject private var here = HereAsk()
    @State private var asksConsent = false
    /// Lo que se iba a mandar cuando Focus pidió permiso para usar la IA.
    @State private var waiting: String?

    init(draft: ErrandDraft, onSend: @escaping (String) -> Void) {
        (self.draft, self.onSend) = (draft, onSend)
        let page: Page
        switch draft.kind {
        case .answer: page = .reply
        case .again: page = .words
        case .new: page = draft.start != nil ? .maker : draft.isSaid || !draft.text.isEmpty ? .words : .starts
        }
        _page = State(initialValue: page)
    }

    private var change: Animation? { reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86) }
    private var known: ErrandMaker.Known { store.errandKnown() }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    content.turnedPage(page, arrives: !trail.isEmpty || maker != nil, from: 36)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .background { FocusAmbientBackground() }
            .safeAreaInset(edge: .bottom, spacing: 0) { bar }
            .focusSheetTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if trail.isEmpty { Button("Cancelar") { saying.close(); dismiss() } } else {
                        Button { goBack() } label: { Image(systemName: "chevron.left") }
                            .accessibilityLabel("Volver").accessibilityIdentifier("errand.back")
                    }
                }
            }
        }
        .focusPartialSheet(typeSize.isAccessibilitySize ? [.large] : [.errand, .large])
        .onAppear(perform: begin)
        .sheet(isPresented: $asksConsent, onDismiss: {
            guard NovaAIConsent.granted, let waiting else { return }
            finish(waiting)
        }) {
            NovaAIConsentSheet(onAccept: { store.grantAIConsent(); asksConsent = false }, onDecline: { asksConsent = false })
        }
    }

    private var title: String {
        switch page {
        case .starts: return "Nuevo encargo"
        case .maker: return maker?.idea?.title ?? draft.start?.idea.title ?? "Nuevo encargo"
        case .reply: return "Falta un dato"
        case .words: if case .again = draft.kind { return "De otra forma" } else { return "Con tus palabras" }
        }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .starts: starts
        case .maker:
            if let maker {
                SentenceMaker(maker: Binding(get: { self.maker ?? maker }, set: { self.maker = $0 }), isOwn: $isOwn, saying: saying, here: here) { ready($0) }
            }
        case .words: words
        case .reply: reply
        }
    }

    private func begin() {
        saying.onSend = { said in deliver(said) }
        saying.limit = Errands.longestDetails - 150
        if maker == nil, let start = draft.start { maker = make(start) }
        if page == .words { saying.text = draft.text }
    }

    private func make(_ start: ErrandStart) -> ErrandMaker {
        var maker = ErrandMaker(start.idea, known: known)
        if let first = start.first { maker.begin(with: first) }
        return maker
    }

    private func go(to next: Page) {
        withAnimation(change) {
            trail.append(page)
            page = next
        }
    }

    private func goBack() {
        saying.clear()
        withAnimation(change) {
            isOwn = false
            page = trail.popLast() ?? .starts
            if page == .starts { maker = nil }
        }
    }

    // MARK: Por dónde empezar

    private var starts: some View {
        ErrandStarts { start in
            maker = make(start)
            go(to: .maker)
        }
    }

    private func heading(_ text: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.title2.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Armarlo tocando

    /// Ya está todo. Lo que se saltó se puede sumar todavía.
    private func ready(_ maker: ErrandMaker) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true)
                Text("Con esto me basta").foregroundStyle(Theme.Colors.textPrimary)
            }
            .font(.headline)
            .accessibilityElement(children: .combine).accessibilityIdentifier("errand.ready")
            Text(maker.idea == .watch ? "Lo reviso cada tanto y te aviso apenas cambie. Tú no tienes que acordarte." : "Lo busco en internet, reviso cada página y te aviso. Tú sigues con lo tuyo.")
                .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ChipFlow(spacing: 8) {
                ForEach(maker.skipped) { question in
                    QuietChip(title: question.blank.prefix(1).uppercased() + question.blank.dropFirst(), symbol: "plus", id: "errand.add.\(question.id)") { withAnimation(change) { self.maker?.open(question.id) } }
                }
                QuietChip(title: "Otro detalle", symbol: "mic", id: "errand.detail") { tellMore(maker) }
            }
        }
    }

    // MARK: Con sus palabras

    private func tellMore(_ maker: ErrandMaker) {
        HapticManager.shared.tick()
        saying.clear()
        saying.text = maker.request + " "
        go(to: .words)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 18) {
            if case .again = draft.kind {
                heading("¿Qué le cambio?", detail: nil)
                ChipFlow(spacing: 8) {
                    ForEach(Self.changes, id: \.label) { item in
                        let isOn = saying.text.contains(item.said)
                        AnswerChip(choice: .init(item.label, symbol: item.symbol), isOn: isOn, id: "errand.change") {
                            HapticManager.shared.tick()
                            saying.close()
                            let text = saying.text.trimmingCharacters(in: .whitespacesAndNewlines)
                            withAnimation(change) {
                                saying.text = isOn ? text.replacingOccurrences(of: " " + item.said, with: "") : text + (text.hasSuffix(".") || text.isEmpty ? " " : ". ") + item.said
                            }
                        }
                    }
                }
            } else { heading("Dímelo como quieras", detail: "Habla, o toca el texto para escribir.") }
            SayField(saying, placeholder: "Búscame, compara, averigua, avísame si…", label: "Tu encargo", identifier: "errand.field")
                .task { await saying.listenIfAllowed() }
            if saying.text.isEmpty { examples.transition(.opacity) } else { limits }
        }
    }

    private static let changes: [(label: String, symbol: String, said: String)] = [
        ("Más barato", "tag", "Que sea más barato."), ("De mejor calidad", "star", "Que sea de mejor calidad."), ("Más cerca", "mappin", "Que quede más cerca."),
        ("Que llegue antes", "shippingbox", "Que llegue antes."), ("Algo distinto", "arrow.triangle.2.circlepath", "Que sea algo distinto de lo que ya me mostraste."),
    ]

    private static let examples = ["Un hotel con piscina para el fin de semana, cerca del mar", "Qué papeles piden para arrendar un departamento", "Avísame cuando salgan las fechas de inscripción"]

    private var examples: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Self.examples, id: \.self) { example in
                Text("«\(example)»").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var limits: some View {
        let count = Errands.tidy(saying.text).count
        if count > Errands.longestDetails {
            Text("Es muy largo: puedo leer hasta \(Errands.longestDetails.formatted(.number.locale(Locale(identifier: "es_CL")))) letras de una vez.").font(.footnote).foregroundStyle(Theme.Colors.danger)
        } else {
            Text("Mientras más detalles, mejor. Busco sin tu nombre ni tus datos.").font(.footnote).foregroundStyle(Theme.Colors.textSecondary).padding(.horizontal, 4)
        }
    }

    // MARK: El dato que faltaba

    @ViewBuilder private var reply: some View {
        if case .answer(let errand) = draft.kind {
            let replies = ErrandMaker.replies(to: errand.summary, known: known)
            VStack(alignment: .leading, spacing: 18) {
                heading(errand.summary, detail: nil).accessibilityElement(children: .combine).accessibilityIdentifier("errand.question")
                if !replies.isEmpty {
                    ChipFlow(spacing: 8) {
                        ForEach(replies) { choice in
                            AnswerChip(choice: choice, isOn: false, isBusy: choice.isHere && here.isLooking, id: "errand.choice") {
                                HapticManager.shared.tick()
                                guard choice.isHere else { return deliver(choice.label) }
                                here.find { deliver($0.label) }
                            }
                        }
                    }
                }
                if let problem = here.problem { Text(problem).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).accessibilityIdentifier("errand.noplace") }
                SayField(saying, placeholder: replies.isEmpty ? "Dilo o escríbelo aquí" : "Otra cosa", label: "Tu respuesta", identifier: "errand.field", returnKey: .send)
                    .task { if replies.isEmpty { await saying.listenIfAllowed() } }
            }
        }
    }

    // MARK: Lo de abajo

    private var isAnswering: Bool { page == .maker && maker?.isAnswering(own: isOwn) == true }
    private var goesOn: Bool { page == .maker && maker?.goesOn(own: isOwn) == true }

    private var canSend: Bool {
        switch page {
        case .starts: return false
        case .maker: return maker?.isReady == true && !isAnswering
        case .reply: return !saying.said.isEmpty && Errands.tidy(saying.text).count <= Errands.longestDetails
        case .words: return (Errands.shortest...Errands.longestDetails).contains(Errands.tidy(saying.text).count)
        }
    }

    private var bar: some View {
        VStack(spacing: 4) {
            if isAnswering, let question = maker?.question { OwnAnswerBar(question: question, isOwn: $isOwn, saying: saying).transition(.opacity) }
            if page != .starts, !isAnswering {
                Button(goesOn ? "Seguir" : draft.kind == .new ? "Encargar" : "Enviar") {
                    if goesOn { withAnimation(change) { maker?.next() } } else { send() }
                }
                .buttonStyle(FocusPrimaryButtonStyle()).disabled(!goesOn && !canSend)
                .accessibilityIdentifier(goesOn ? "errand.next" : "errand.send")
            }
            if page == .starts || page == .maker && !isAnswering {
                SayItButton(title: page == .starts ? "O dímelo con tus palabras" : "Decirlo con mis palabras", identifier: "errand.say") {
                    saying.clear()
                    if let maker, !maker.answers.isEmpty { saying.text = maker.request + " " }
                    go(to: .words)
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 6)
        .animation(change, value: canSend)
        .focusBottomFade()
    }

    private func send() {
        if page == .maker, let maker { deliver(maker.request) } else { saying.send() }
    }

    /// Lo que llega de la frase, de una opción o de lo que dijo. Una respuesta suelta completa la frase; lo demás se manda.
    private func deliver(_ said: String) {
        if isAnswering {
            saying.clear()
            withAnimation(change) {
                maker?.take(own: said)
                isOwn = false
            }
            return
        }
        guard canSend || page == .reply else { return }
        finish(said)
    }

    private func finish(_ text: String) {
        guard NovaAIConsent.granted else {
            waiting = text
            asksConsent = true
            return
        }
        waiting = nil
        HapticManager.shared.success()
        saying.close()
        dismiss()
        onSend(text)
    }
}

// MARK: - Lo que Focus ya sabe

extension FocusDataStore {
    /// Con qué se arma un encargo sin partir de cero. Nada de esto sale del iPhone hasta que la persona lo elige y lo manda.
    func errandKnown(now: Date = NovaResponder.referenceNow) -> ErrandMaker.Known {
        var known = ErrandMaker.Known()
        known.birthdays = Birthdays.upcoming(birthdayBook.people, now: now)
        let have = Set(birthdayBook.people.map { AboutMe.fold($0.name) })
        let memories = settings.novaMemoryEnabled ? NovaMemoryStore.shared.activeMemories : []
        known.names = (handyBook.people + memories.compactMap(\.personName)).filter { !have.contains(AboutMe.fold($0)) }
        known.topics = settings.novaMemoryEnabled ? FollowedTopics.all(memories).map(\.name) : []
        known.things = tasks.filter { !$0.done }.compactMap { ErrandMaker.thing(in: $0.title) }
        known.found = errands.flatMap(\.options).filter { $0.price != nil && $0.title.count <= 40 }.map(\.title)
        known.city = aboutMe.city
        known.isEvening = Calendar.current.component(.hour, from: now) >= 17
        return known
    }
}
