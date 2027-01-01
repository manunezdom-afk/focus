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
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 10) {
                ForEach(ErrandStart.all(for: store.birthdayBook, now: NovaResponder.referenceNow)) { start in
                    Button {
                        HapticManager.shared.tick()
                        onPick(start)
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: start.idea.symbol).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent).frame(height: 22).accessibilityHidden(true)
                            Text(start.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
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
        }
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
    @State private var flight: Flight?
    @StateObject private var saying = Saying()
    @State private var asksConsent = false
    /// Lo que se iba a mandar cuando Focus pidió permiso para usar la IA.
    @State private var waiting: String?
    @State private var chips = ChipPlaces()
    /// Le está preguntando al iPhone en qué ciudad está.
    @State private var isLocating = false
    /// Por qué no lo supo.
    @State private var placeProblem: String?

    /// La respuesta que va de su botón a la frase.
    fileprivate struct Flight: Equatable {
        let text: String, piece: String, from: CGRect
        var to: CGRect?
    }

    private static let space = "errand"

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
                .coordinateSpace(.named(Self.space))
                .overlay(alignment: .topLeading) { if let flight, let to = flight.to { FlyingAnswer(flight: flight, to: to) { land() } } }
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
        .focusPartialSheet(typeSize.isAccessibilitySize ? [.large] : [.fraction(0.76), .large])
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
        case .maker: return maker?.idea.title ?? draft.start?.idea.title ?? "Nuevo encargo"
        case .reply: return "Falta un dato"
        case .words: if case .again = draft.kind { return "De otra forma" } else { return "Con tus palabras" }
        }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .starts: starts
        case .maker: if let maker { making(maker) }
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

    private func making(_ maker: ErrandMaker) -> some View {
        VStack(alignment: .leading, spacing: 30) {
            SentenceView(maker: maker, hidden: flight?.piece, space: Self.space, onPlace: { flight?.to = $0 }) { piece in
                HapticManager.shared.tick()
                saying.clear()
                withAnimation(change) {
                    isOwn = false
                    self.maker?.open(piece)
                }
            }
            ZStack(alignment: .topLeading) {
                if let question = maker.question {
                    ask(question, in: maker).turnedPage(question.id, arrives: true, from: 30)
                } else {
                    ready(maker).turnedPage("ready", arrives: true, from: 30)
                }
            }
        }
    }

    private func ask(_ question: ErrandMaker.Question, in maker: ErrandMaker) -> some View {
        let hasOptions = !question.choices.isEmpty
        return VStack(alignment: .leading, spacing: 14) {
            Text(question.text).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("errand.ask")
            if let placeProblem, question.id == "place" {
                Text(placeProblem).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("errand.noplace")
            }
            if isOwn || !hasOptions {
                SayField(saying, placeholder: "Dilo o escríbelo aquí", label: question.text, identifier: "errand.field")
                    .task(id: question.id) { await saying.listenIfAllowed() }
                HStack(spacing: 8) {
                    if hasOptions {
                        quiet("Ver opciones", symbol: "chevron.left", id: "errand.options") {
                            saying.clear()
                            withAnimation(change) { isOwn = false }
                        }
                    }
                    Spacer(minLength: 0)
                    forward("Listo", id: "errand.own.done") { saying.send() }.disabled(saying.said.isEmpty).opacity(saying.said.isEmpty ? 0.45 : 1)
                }
            } else {
                ChipFlow(spacing: 8) {
                    ForEach(question.choices) { choice in
                        chip(choice, isOn: maker.isChosen(choice, in: question), id: "errand.choice") {
                            if choice.isHere { locate { pick($0, in: question, from: choice) } } else { pick(choice, in: question) }
                        }
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { chips.frames[choice.id] = $0 }
                    }
                    if let own = question.own {
                        quiet(own, symbol: "mic", id: "errand.own") {
                            HapticManager.shared.tick()
                            saying.clear()
                            withAnimation(change) { isOwn = true }
                        }
                    }
                }
            }
        }
    }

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
                    quiet(question.blank.prefix(1).uppercased() + question.blank.dropFirst(), symbol: "plus", id: "errand.add.\(question.id)") { withAnimation(change) { self.maker?.open(question.id) } }
                }
                quiet("Otro detalle", symbol: "mic", id: "errand.detail") { tellMore(maker) }
            }
        }
    }

    /// `from`: el botón que tocó, si no es el de esa respuesta.
    private func pick(_ choice: ErrandMaker.Choice, in question: ErrandMaker.Question, from button: ErrandMaker.Choice? = nil) {
        guard var next = maker, next.question?.id == question.id else { return }
        HapticManager.shared.tick()
        next.take(choice)
        if !reduceMotion, !question.takesMany, !choice.isAny, let from = chips.frames[(button ?? choice).id] { flight = Flight(text: choice.said, piece: question.id, from: from) }
        withAnimation(change) { maker = next }
    }

    private func land() { flight = nil }

    /// «Donde estoy ahora»: el iPhone dice la ciudad, y solo su nombre va en el encargo.
    private func locate(_ use: @escaping (ErrandMaker.Choice) -> Void) {
        guard !isLocating else { return }
        HapticManager.shared.tick()
        (isLocating, placeProblem) = (true, nil)
        Task {
            let answer = await HomeCity.shared.find()
            isLocating = false
            if case .found(let name) = answer { return use(.city(name)) }
            // Lo dice la persona, ahí mismo.
            withAnimation(change) {
                placeProblem = answer == .denied ? "Este iPhone no me deja ver dónde estás. Dime tú la ciudad." : "No pude saber dónde estás. Dime tú la ciudad."
                if page == .maker { isOwn = true }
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
                        chip(.init(item.label, symbol: item.symbol), isOn: isOn, id: "errand.change") {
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
                            chip(choice, isOn: false, id: "errand.choice") {
                                if choice.isHere { return locate { deliver($0.label) } }
                                HapticManager.shared.tick()
                                deliver(choice.label)
                            }
                        }
                    }
                }
                if let placeProblem { Text(placeProblem).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).accessibilityIdentifier("errand.noplace") }
                SayField(saying, placeholder: replies.isEmpty ? "Dilo o escríbelo aquí" : "Otra cosa", label: "Tu respuesta", identifier: "errand.field")
                    .task { if replies.isEmpty { await saying.listenIfAllowed() } }
            }
        }
    }

    // MARK: Lo de abajo

    /// Está contestando una pregunta con sus palabras: el botón grande vuelve cuando termine.
    private var isAnswering: Bool { page == .maker && (isOwn || maker?.question?.choices.isEmpty == true) }

    /// Eligió varias y puede elegir más: seguir lo decide ella. Abajo, donde siempre se ve.
    private var goesOn: Bool {
        guard page == .maker, !isOwn, let question = maker?.question, question.takesMany else { return false }
        return maker?.answers[question.id]?.isEmpty == false
    }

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

    // MARK: Botones

    private func chip(_ choice: ErrandMaker.Choice, isOn: Bool, id: String, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)
        return Button(action: action) {
            HStack(spacing: 8) {
                if choice.isHere, isLocating {
                    ProgressView().controlSize(.small).frame(minWidth: 18).accessibilityHidden(true)
                } else if isOn || choice.symbol != nil {
                    Image(systemName: isOn ? "checkmark" : choice.symbol ?? "").font(.footnote.weight(.semibold))
                        .foregroundStyle(isOn ? Color.white : Theme.Colors.focusAccent).frame(minWidth: 18).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(choice.label).font(.subheadline.weight(.medium)).foregroundStyle(isOn ? Color.white : Theme.Colors.textPrimary)
                    if let note = choice.note { Text(note).font(.caption).foregroundStyle(isOn ? Color.white.opacity(0.9) : Theme.Colors.textSecondary) }
                }
                .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 15).padding(.vertical, 8)
            .frame(minHeight: 46)
            .background(isOn ? Theme.Colors.actionFill : Theme.Colors.surface, in: shape)
            .overlay(shape.strokeBorder(isOn ? .clear : Theme.Colors.border, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.focusPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([choice.label, choice.note].compactMap { $0 }.joined(separator: ". "))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(id)
    }

    private func quiet(_ title: String, symbol: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.footnote.weight(.semibold)).accessibilityHidden(true)
                Text(title).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
            }
            .foregroundStyle(Theme.Colors.focusAccent)
            .padding(.horizontal, 15).padding(.vertical, 8).frame(minHeight: 46)
            .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
        }
        .buttonStyle(.focusPress)
        .accessibilityIdentifier(id)
    }

    private func forward(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button {
            HapticManager.shared.tick()
            action()
        } label: {
            HStack(spacing: 7) {
                Text(title).font(.subheadline.weight(.semibold))
                Image(systemName: "arrow.right").font(.footnote.weight(.bold)).accessibilityHidden(true)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 18).padding(.vertical, 8).frame(minHeight: 46)
            .background(Theme.Colors.actionFill, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        }
        .buttonStyle(.focusPress)
        .accessibilityIdentifier(id)
    }
}

/// Dónde está cada opción, para que la elegida salga desde ahí. No dibuja nada al cambiar.
private final class ChipPlaces { var frames: [String: CGRect] = [:] }

/// La respuesta va de su botón a su lugar en la frase.
private struct FlyingAnswer: View {
    let flight: ErrandSheet.Flight
    let to: CGRect
    let onLanded: () -> Void
    @State private var isThere = false

    var body: some View {
        Text(flight.text).font(.title2.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
            .lineLimit(1).fixedSize()
            .scaleEffect(isThere ? 1 : 0.7)
            .position(x: isThere ? to.midX : flight.from.midX, y: isThere ? to.midY : flight.from.midY)
            .allowsHitTesting(false).accessibilityHidden(true)
            .onAppear {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) { isThere = true } completion: { onLanded() }
            }
    }
}

// MARK: - La frase

/// La frase que se completa sola: crece un renglón con cada pregunta, y cada respuesta se toca para cambiarla.
struct SentenceView: View {
    let maker: ErrandMaker
    /// La respuesta que todavía viene en camino.
    var hidden: String?
    var space = ""
    /// Con qué empiezan sus identificadores.
    var tag = "errand"
    var font = Font.title2
    var onPlace: (CGRect) -> Void = { _ in }
    let onOpen: (String) -> Void
    @ScaledMetric(relativeTo: .title2) private var gap: CGFloat = 6
    @ScaledMetric(relativeTo: .title2) private var lead: CGFloat = 7

    var body: some View {
        let lines = maker.lines
        VStack(alignment: .leading, spacing: lead) {
            ForEach(lines, id: \.[0].line) { line in
                SentenceFlow(gap: gap, lead: lead) {
                    ForEach(line) { piece in
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            // El mismo hueco crece al llenarse: con dos vistas se veían los dos bordes a la vez.
                            if piece.kind == .word { Text(piece.text + piece.tail) } else {
                                slot(piece)
                                // La coma se apoya en la esquina del recuadro: después de él se veía suelta.
                                if !piece.tail.isEmpty { Text(piece.tail).padding(.leading, piece.kind == .answer ? -3 : 0).accessibilityHidden(true) }
                            }
                        }
                        // La frase se lee entera, desde su primera palabra; lo demás son sus botones.
                        .accessibilityHidden(piece.kind == .word && piece.id != lines.first?.first?.id)
                        .accessibilityLabel(piece.id == lines.first?.first?.id ? Text(maker.reading) : Text(piece.text))
                        .accessibilityIdentifier(piece.id == lines.first?.first?.id ? "\(tag).sentence" : "\(tag).piece.\(piece.question ?? piece.id)")
                    }
                }
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)).animation(.easeOut(duration: 0.28).delay(0.12)), removal: .opacity.animation(.easeOut(duration: 0.12))))
            }
        }
        .font(font.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
        .accessibilityElement(children: .contain)
    }

    private func slot(_ piece: ErrandMaker.Piece) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous), isAnswer = piece.kind == .answer, isComing = hidden == piece.question
        return Button { if let question = piece.question { onOpen(question) } } label: {
            Text(piece.text)
                .foregroundStyle(isAnswer ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                .multilineTextAlignment(.leading)
                .opacity(isComing ? 0.001 : 1)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(isAnswer ? Theme.Colors.focusAccentSoft : Theme.Colors.surfaceHigh, in: shape)
                .overlay { shape.strokeBorder(Theme.Colors.focusAccent.opacity(isAnswer ? 0 : 0.7), lineWidth: 1) }
                .contentShape(shape)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { if isComing { onPlace($0) } }
        }
        .buttonStyle(.focusPress)
        .accessibilityHint(isAnswer ? "Toca para cambiarlo" : "Toca para contestarlo")
    }
}

/// Palabras y huecos en renglones, centrados entre sí.
private struct SentenceFlow: Layout {
    var gap: CGFloat
    var lead: CGFloat

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [(items: [(index: Int, size: CGSize)], height: CGFloat)] {
        var rows: [(items: [(index: Int, size: CGSize)], height: CGFloat)] = [], used = CGFloat.zero
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
            if rows.isEmpty || used + gap + size.width > width + 0.5 {
                rows.append(([(index, size)], size.height))
                used = size.width
            } else {
                rows[rows.count - 1].items.append((index, size))
                rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
                used += gap + size.width
            }
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320, rows = rows(width, subviews)
        return CGSize(width: width, height: rows.reduce(0) { $0 + $1.height } + lead * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(proposal.measuredWidth(in: bounds), subviews) {
            var x = bounds.minX
            for item in row.items {
                subviews[item.index].place(at: CGPoint(x: x, y: y + row.height / 2), anchor: .leading, proposal: ProposedViewSize(width: min(item.size.width, bounds.width), height: item.size.height))
                x += item.size.width + gap
            }
            y += row.height + lead
        }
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
        known.names = memories.compactMap(\.personName).filter { !have.contains(AboutMe.fold($0)) }
        known.topics = settings.novaMemoryEnabled ? FollowedTopics.all(memories).map(\.name) : []
        known.things = tasks.filter { !$0.done }.compactMap { ErrandMaker.thing(in: $0.title) }
        known.found = errands.flatMap(\.options).filter { $0.price != nil && $0.title.count <= 40 }.map(\.title)
        known.city = aboutMe.city
        known.isEvening = Calendar.current.component(.hour, from: now) >= 17
        return known
    }
}
