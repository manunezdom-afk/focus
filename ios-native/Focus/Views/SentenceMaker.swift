import SwiftUI

/// Una frase que se completa tocando o hablando: la pregunta de ahora, sus opciones y, si ninguna sirve, sus palabras. Con ella se arman
/// los encargos y lo que Focus le guarda a la persona.
struct SentenceMaker<Ready: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var maker: ErrandMaker
    /// Tocó «Otra persona»: esa pregunta se contesta con sus palabras.
    @Binding var isOwn: Bool
    @ObservedObject var saying: Saying
    @ObservedObject var here: HereAsk
    /// Con qué empiezan sus identificadores.
    var tag = "errand"
    /// Lo último se contesta y se guarda de una vez, sin un paso más para mirarlo.
    var endsHere = false
    /// Lo que se ve cuando ya está todo contestado.
    @ViewBuilder let ready: (ErrandMaker) -> Ready
    @State private var flight: SentenceFlight?
    @State private var chips = ChipPlaces()

    private static var space: String { "sentence" }
    static func change(_ reduceMotion: Bool) -> Animation? { reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86) }
    private var change: Animation? { Self.change(reduceMotion) }

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            SentenceView(maker: maker, hidden: flight?.piece, space: Self.space, tag: tag, onPlace: { flight?.to = $0 }) { piece in
                HapticManager.shared.tick()
                saying.clear()
                withAnimation(change) {
                    isOwn = false
                    maker.open(piece)
                }
            }
            ZStack(alignment: .topLeading) {
                if let question = maker.question {
                    VStack(alignment: .leading, spacing: 18) {
                        ask(question)
                        if endsHere, maker.ends(own: isOwn) { ready(maker).transition(.opacity) }
                    }
                    .turnedPage(question.id, arrives: true, from: 30)
                } else {
                    ready(maker).turnedPage("ready", arrives: true, from: 30)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .coordinateSpace(.named(Self.space))
        .overlay(alignment: .topLeading) { if let flight, let to = flight.to { FlyingAnswer(flight: flight, to: to) { self.flight = nil } } }
    }

    private func ask(_ question: ErrandMaker.Question) -> some View {
        let options = maker.options(of: question), hasOptions = !options.isEmpty
        return VStack(alignment: .leading, spacing: 14) {
            Text(question.text).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("\(tag).ask")
            if let problem = here.problem, question.id == "place" {
                Text(problem).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("\(tag).noplace")
            }
            if question.asksDay {
                DayAnswer(maker: $maker, question: question, tag: tag)
            } else if isOwn || !hasOptions {
                SayField(saying, placeholder: "Dilo o escríbelo aquí", label: question.text, identifier: "\(tag).field", returnKey: .done)
                    .task(id: question.id) { await saying.listenIfAllowed() }
            } else {
                ChipFlow(spacing: 8) {
                    ForEach(options) { choice in
                        AnswerChip(choice: choice, isOn: maker.isChosen(choice, in: question), isBusy: choice.isHere && here.isLooking, id: "\(tag).choice") {
                            guard choice.isHere else { return pick(choice, in: question) }
                            HapticManager.shared.tick()
                            here.find { pick($0, in: question, from: choice) } or: { withAnimation(change) { isOwn = true } }
                        }
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { chips.frames[choice.id] = $0 }
                    }
                    if let own = question.own {
                        QuietChip(title: own, symbol: "mic", id: "\(tag).own") {
                            HapticManager.shared.tick()
                            saying.clear()
                            withAnimation(change) { isOwn = true }
                        }
                    }
                }
            }
        }
    }

    /// `from`: el botón que tocó, si no es el de esa respuesta.
    private func pick(_ choice: ErrandMaker.Choice, in question: ErrandMaker.Question, from button: ErrandMaker.Choice? = nil) {
        guard maker.question?.id == question.id else { return }
        var next = maker
        HapticManager.shared.tick()
        next.take(choice)
        if !reduceMotion, !question.takesMany, !choice.isAny, let from = chips.frames[(button ?? choice).id] {
            flight = SentenceFlight(text: next.pieces.first { $0.id == question.id }?.text ?? choice.said, piece: question.id, from: from)
        }
        withAnimation(change) { maker = next }
    }
}

/// Un día exacto: se gira, y la frase lo va diciendo.
private struct DayAnswer: View {
    @Binding var maker: ErrandMaker
    let question: ErrandMaker.Question
    let tag: String
    @State private var day = NovaResponder.referenceNow

    var body: some View {
        let today = Calendar.current.startOfDay(for: NovaResponder.referenceNow)
        DatePicker(question.text, selection: $day, in: today..., displayedComponents: .date)
            .datePickerStyle(.wheel).labelsHidden()
            // Su alto de siempre deja afuera lo que va a pasar con ese día, que se lee debajo.
            .frame(maxWidth: .infinity).frame(height: 162).clipped()
            .accessibilityIdentifier("\(tag).day")
            .onAppear {
                day = maker.answers[question.id]?.first?.day ?? Expiring.guess(maker.said("what") ?? "", now: today)
                say()
            }
            .onChange(of: day) { _, _ in say() }
    }

    private func say() { maker.take(day: day, said: Expiring.date(day, now: NovaResponder.referenceNow)) }
}

/// Lo de abajo mientras contesta con sus palabras. Va en la barra y no bajo el campo: en un iPhone chico, el teclado lo tapaba.
struct OwnAnswerBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let question: ErrandMaker.Question
    @Binding var isOwn: Bool
    @ObservedObject var saying: Saying
    var tag = "errand"
    /// Hay algo que tocar si no quiere decirlo. `nil`: lo que ofrece la pregunta.
    var hasOptions: Bool?

    var body: some View {
        HStack(spacing: 8) {
            if hasOptions ?? !question.choices.isEmpty {
                QuietChip(title: "Ver opciones", symbol: "chevron.left", id: "\(tag).options") {
                    saying.clear()
                    withAnimation(SentenceMaker<EmptyView>.change(reduceMotion)) { isOwn = false }
                }
            }
            Spacer(minLength: 0)
            ForwardChip(title: "Listo", id: "\(tag).own.done") { saying.send() }.disabled(saying.said.isEmpty).opacity(saying.said.isEmpty ? 0.45 : 1)
        }
    }
}

extension ErrandMaker {
    /// Está contestando una pregunta con sus palabras: el botón grande vuelve cuando termine.
    func isAnswering(own: Bool) -> Bool { question.map { !$0.asksDay && (own || options(of: $0).isEmpty) } ?? false }
    /// Eligió varias y puede elegir más: seguir lo decide ella. Abajo, donde siempre se ve.
    func goesOn(own: Bool, endsHere: Bool = false) -> Bool { isPicking(own) && !(endsHere && ends(own: own)) }
    /// Es la última, y ya se puede guardar así.
    func ends(own: Bool) -> Bool { isPicking(own) && !hasMore && isReady }

    private func isPicking(_ own: Bool) -> Bool {
        guard !own, let question, question.takesMany || question.asksDay else { return false }
        return answers[question.id]?.isEmpty == false
    }
}

/// «Donde estoy ahora»: el iPhone dice la ciudad, y solo su nombre va en lo que se arma.
@MainActor
final class HereAsk: ObservableObject {
    @Published private(set) var isLooking = false
    /// Por qué no lo supo.
    @Published private(set) var problem: String?

    func find(_ use: @escaping (ErrandMaker.Choice) -> Void, or ask: @escaping () -> Void = {}) {
        guard !isLooking else { return }
        (isLooking, problem) = (true, nil)
        Task {
            let answer = await HomeCity.shared.find()
            isLooking = false
            if case .found(let name) = answer { return use(.city(name)) }
            // Lo dice la persona, ahí mismo.
            problem = answer == .denied ? "Este iPhone no me deja ver dónde estás. Dime tú la ciudad." : "No pude saber dónde estás. Dime tú la ciudad."
            ask()
        }
    }
}

/// Una hoja con una sola frase: lo que Focus le guarda a la persona se dice igual que un encargo.
struct SentenceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let action: String
    let tag: String
    @State var maker: ErrandMaker
    /// Con qué se queda, dicho cuando ya está todo.
    var closing = ""
    /// Lo mismo, cuando depende de lo que contestó.
    var closes: ((ErrandMaker) -> String)?
    let onDone: (ErrandMaker) -> Void
    @StateObject private var saying = Saying()
    @StateObject private var here = HereAsk()
    @State private var isOwn = false

    private var change: Animation? { SentenceMaker<EmptyView>.change(reduceMotion) }

    var body: some View {
        NavigationStack {
            ScrollView {
                SentenceMaker(maker: $maker, isOwn: $isOwn, saying: saying, here: here, tag: tag, endsHere: true) { maker in
                    Text(closes?(maker) ?? closing).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("\(tag).ready")
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .background { FocusAmbientBackground() }
            .safeAreaInset(edge: .bottom, spacing: 0) { bar }
            .focusSheetTitle(title)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { saying.close(); dismiss() } } }
        }
        .focusPartialSheet(typeSize.isAccessibilitySize ? [.large] : [.fraction(0.7), .large])
        .onAppear {
            saying.onSend = { said in
                saying.clear()
                withAnimation(change) {
                    maker.take(own: said)
                    isOwn = false
                }
            }
            saying.limit = 200
        }
    }

    private var bar: some View {
        let goesOn = maker.goesOn(own: isOwn, endsHere: true)
        return ZStack {
            if maker.isAnswering(own: isOwn), let question = maker.question {
                OwnAnswerBar(question: question, isOwn: $isOwn, saying: saying, tag: tag, hasOptions: !maker.options(of: question).isEmpty).transition(.opacity)
            } else {
                Button(goesOn ? "Seguir" : action) {
                    if goesOn { withAnimation(change) { maker.next() } } else {
                        HapticManager.shared.success()
                        saying.close()
                        dismiss()
                        onDone(maker)
                    }
                }
                .buttonStyle(FocusPrimaryButtonStyle()).disabled(!goesOn && !maker.isReady)
                .accessibilityIdentifier(goesOn ? "\(tag).next" : "\(tag).done")
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 6)
        .animation(change, value: maker.isReady)
        .focusBottomFade()
    }
}

// MARK: - Botones

/// Una respuesta que se toca.
struct AnswerChip: View {
    let choice: ErrandMaker.Choice
    let isOn: Bool
    /// Está buscando lo que dice: «Donde estoy ahora».
    var isBusy = false
    let id: String
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)
        Button(action: action) {
            HStack(spacing: 8) {
                if isBusy {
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
}

/// Lo que no es una respuesta: decir otra, sumar un detalle, volver a las opciones.
struct QuietChip: View {
    let title: String
    let symbol: String
    let id: String
    let action: () -> Void

    var body: some View {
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
}

private struct ForwardChip: View {
    let title: String
    let id: String
    let action: () -> Void

    var body: some View {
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

// MARK: - La frase

/// La respuesta que va de su botón a la frase.
private struct SentenceFlight: Equatable {
    let text: String, piece: String, from: CGRect
    var to: CGRect?
}

/// La respuesta va de su botón a su lugar en la frase.
private struct FlyingAnswer: View {
    let flight: SentenceFlight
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

/// Dónde está cada opción, para que la elegida salga desde ahí. No dibuja nada al cambiar.
private final class ChipPlaces { var frames: [String: CGRect] = [:] }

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
