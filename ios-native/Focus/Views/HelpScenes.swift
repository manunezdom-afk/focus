import SwiftUI

// Los ejemplos de «Ayudas» (build 144). Como los demás: llegan solos, responden al tocarlos y no guardan nada.

// MARK: - ¿Dónde lo dejé?

/// Se pregunta por algo, y sale de donde quedó.
struct ThingsScene: View {
    private struct Thing {
        let name: String, asked: String, symbol: String, place: Int, told: String
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var asked: Int?
    @State private var turn = 0

    private static let places = [(name: "Cajón", symbol: "archivebox"), (name: "Mochila", symbol: "backpack"), (name: "Clóset", symbol: "cabinet")]
    private static let things = [
        Thing(name: "Pasaporte", asked: "el pasaporte", symbol: "person.text.rectangle", place: 0, told: "Está en el cajón. Me lo dijiste hace 3 meses."),
        Thing(name: "Llaves", asked: "las llaves", symbol: "key", place: 1, told: "Están en la mochila. Me lo dijiste ayer."),
        Thing(name: "Cargador", asked: "el cargador", symbol: "bolt", place: 2, told: "Está en el clóset. Me lo dijiste hace 5 días."),
    ]

    var body: some View {
        let thing = asked.map { Self.things[$0] }
        VStack(spacing: 14) {
            SaidBubble(text: thing.map { "¿Dónde dejé \($0.asked)?" })
            HStack(spacing: 10) {
                ForEach(Self.places.indices, id: \.self) { place($0, thing) }
            }
            .padding(.top, 12)
            .accessibilityHidden(true)
            HStack(spacing: 10) {
                FocusOrbits(size: 22).accessibilityHidden(true)
                Turning(thing?.told ?? "") {
                    Text(thing?.told ?? "Pregúntame por cualquiera.").font(.subheadline).foregroundStyle(thing == nil ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(height: 42)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(thing?.told ?? "Pregúntame por cualquiera.")
            .accessibilityIdentifier("scene.things.answer")
            .arrives(isHere, 1, reduceMotion: reduceMotion)
            HStack(spacing: 8) {
                ForEach(Self.things.indices, id: \.self) { index in
                    SceneChoice(name: Self.things[index].name, isOn: asked == index) {
                        onTouch()
                        turn += 1
                        ask(index)
                    }
                    .accessibilityIdentifier("scene.things")
                }
            }
            .arrives(isHere, 2, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 320)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            guard turn == 0, asked == nil else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.5))
            guard !Task.isCancelled else { return }
            ask(0)
        }
    }

    private func ask(_ index: Int) { withAnimation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.74)) { asked = index } }

    private func place(_ index: Int, _ thing: Thing?) -> some View {
        let isOn = thing?.place == index, shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 7) {
            Image(systemName: Self.places[index].symbol).font(.title3).foregroundStyle(isOn ? Theme.Colors.focusAccent : Theme.Colors.textSecondary).frame(height: 24)
            Text(Self.places[index].name).font(.caption.weight(.medium)).foregroundStyle(isOn ? Theme.Colors.textPrimary : Theme.Colors.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, minHeight: 84)
        .background(isOn ? Theme.Colors.focusAccent.opacity(0.12) : Theme.Colors.surface.opacity(0.7), in: shape)
        .overlay { shape.strokeBorder(Theme.Colors.focusAccent.opacity(isOn ? 0.45 : 0), lineWidth: 1) }
        .overlay(alignment: .top) {
            // Sale del lugar: crece desde adentro hasta asomarse arriba.
            ForEach(Self.things.indices, id: \.self) { item in
                if Self.things[item].place == index {
                    Image(systemName: Self.things[item].symbol).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Theme.Colors.actionFill, in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: 2))
                        .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
                        .scaleEffect(isOn || reduceMotion ? 1 : 0.35)
                        .opacity(isOn ? 1 : 0)
                        .offset(y: isOn || reduceMotion ? -19 : 20)
                }
            }
        }
        .arrives(isHere, index, reduceMotion: reduceMotion)
    }
}

// MARK: - Volver al auto

/// El auto queda donde quedó, la persona se aleja, y el camino la trae de vuelta.
struct CarScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var isParked = false
    /// Dónde va la persona: 0 es lejos y 1 es en el auto.
    @State private var way: CGFloat = 1
    /// Cuánto del camino está dibujado.
    @State private var line: CGFloat = 0
    @State private var isBack = false
    @State private var turn = 0

    private static let stops: [(CGFloat, CGFloat)] = [(0.9, 0.87), (0.352, 0.898), (0.311, 0.416), (0.62, 0.39)]

    var body: some View {
        VStack(spacing: 0) {
            map.frame(height: 158).clipped()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Mapa con tu auto")
                .accessibilityValue(isBack ? "Ya llegaste" : line > 0 ? "El camino de vuelta" : "Te alejaste")
                .accessibilityIdentifier("scene.car.map")
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Tu auto").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    TurningText(isBack ? "Ahí está" : "Piso −2, hace 3 horas").font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                }
                Spacer(minLength: 8)
                Button {
                    onTouch()
                    turn += 1
                } label: {
                    Text("Llévame").font(.footnote.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(minHeight: 36).background(Theme.Colors.actionGradient, in: Capsule())
                        .padding(.vertical, 4).contentShape(Rectangle())
                }
                .buttonStyle(.focusPress)
                .accessibilityIdentifier("scene.car")
            }
            .lineLimit(1)
            .padding(.horizontal, 16).frame(minHeight: 62)
            .overlay(alignment: .top) { Rectangle().fill(Theme.Colors.border.opacity(0.7)).frame(height: 0.5) }
        }
        .background(Theme.Colors.surface.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .focusHighlight()
        .arrives(isHere, reduceMotion: reduceMotion)
        .frame(maxWidth: 300)
        .task(id: isActive ? turn : -1) { await go() }
    }

    private var map: some View {
        GeometryReader { frame in
            ZStack {
                MapStreets().stroke(Theme.Colors.textTertiary.opacity(0.24), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                MapRoute(stops: Self.stops).trim(from: min(way, line), to: line)
                    .stroke(Theme.Colors.focusAccent.opacity(0.75), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: [0.5, 8]))
                Image(systemName: "car.fill").font(.footnote.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Theme.Colors.actionFill, in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
                    .shadow(color: .black.opacity(0.2), radius: 5, y: 2)
                    .scaleEffect(isBack ? 1.14 : 1)
                    .scaleEffect(isParked || reduceMotion ? 1 : 0.2)
                    .opacity(isParked ? 1 : 0)
                    .position(MapRoute.point(at: 1, of: Self.stops, in: frame.size))
                Circle().fill(Theme.Colors.focusAccent).overlay(Circle().strokeBorder(.white, lineWidth: 3)).frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
                    // Arriba del auto no se ve: se bajó recién, o ya llegó.
                    .opacity(way > 0.97 ? 0 : 1)
                    .modifier(AlongTheRoute(way: way, stops: Self.stops, size: frame.size))
            }
        }
    }

    private func go() async {
        guard isActive else { return }
        let isFirst = !isHere
        isHere = true
        guard !reduceMotion else {
            (isParked, way, line, isBack) = (true, 0, 1, false)
            return
        }
        func wait(_ seconds: Double) async -> Bool {
            try? await Task.sleep(for: .seconds(seconds))
            return !Task.isCancelled
        }
        if isFirst {
            guard await wait(0.5) else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.6)) { isParked = true }
            guard await wait(0.7) else { return }
        }
        // Se aleja primero: así se ve de dónde vuelve.
        if way > 0.02 {
            withAnimation(.easeOut(duration: 0.2)) { (line, isBack) = (0, false) }
            withAnimation(.easeInOut(duration: isFirst ? 1.5 : 0.8)) { way = 0 }
            guard await wait(isFirst ? 2.2 : 0.95) else { return }
        }
        withAnimation(.easeInOut(duration: 0.7)) { line = 1 }
        guard await wait(0.85) else { return }
        withAnimation(.easeInOut(duration: 1.6)) { way = 1 }
        guard await wait(1.55) else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.5)) { isBack = true }
    }
}

// MARK: - Compras

/// Lo que se dicta de corrido queda ordenado por pasillo. Lo separa y lo ordena lo mismo que arma la lista de verdad.
struct ShoppingScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var isSorted = false
    @State private var taken: Set<String> = []
    @State private var turn = 0

    private static let said = "Leche, pan y dos kilos de tomates"
    private static let items: [HandyBook.Item] = {
        var book = HandyBook()
        book.add(ShoppingWords.items(in: said), at: Date())
        return book.aisles.flatMap(\.items)
    }()

    var body: some View {
        let left = Self.items.count - taken.count
        VStack(spacing: 14) {
            SaidBubble(text: isHere ? Self.said : nil)
            VStack(spacing: 0) {
                ForEach(Array(Self.items.enumerated()), id: \.element.name) { index, item in
                    if index > 0 { FocusDivider.row(50) }
                    row(item, index)
                }
            }
            .background(Theme.Colors.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .focusHighlight()
            .opacity(isSorted ? 1 : 0)
            TurningText(left == 0 ? "Listo, tienes todo" : left == 1 ? "Te falta una cosa" : "Te faltan \(left) cosas")
                .font(.footnote.weight(.medium)).foregroundStyle(left == 0 ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                .opacity(isSorted ? 1 : 0)
                .accessibilityIdentifier("scene.shopping.left")
        }
        .frame(maxWidth: 320)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            guard !isSorted || turn == 0 else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.1))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { isSorted = true }
            guard turn == 0, taken.isEmpty, !reduceMotion else { return }
            try? await Task.sleep(for: .seconds(1.9))
            guard !Task.isCancelled, let first = Self.items.first else { return }
            withAnimation(.answer) { _ = taken.insert(first.name) }
        }
    }

    private func row(_ item: HandyBook.Item, _ index: Int) -> some View {
        let isTaken = taken.contains(item.name)
        return Button {
            onTouch()
            turn += 1
            withAnimation(reduceMotion ? nil : .answer) { if isTaken { taken.remove(item.name) } else { taken.insert(item.name) } }
        } label: {
            HStack(spacing: 12) {
                ChoiceMark(isOn: isTaken)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name).font(.subheadline.weight(.semibold)).foregroundStyle(isTaken ? Theme.Colors.textSecondary : Theme.Colors.textPrimary).strikethrough(isTaken)
                    Text(item.aisle.name).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                }
                Spacer(minLength: 8)
                if let amount = item.amount { Text(amount).font(.footnote).foregroundStyle(Theme.Colors.textSecondary) }
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 14).frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.focusPress)
        .accessibilityAddTraits(isTaken ? .isSelected : [])
        .accessibilityIdentifier("scene.shopping")
        .arrives(isSorted, index, reduceMotion: reduceMotion)
    }
}

// MARK: - Lo que te deben

/// Quién, qué y desde cuándo. El mensaje es el de verdad: amable, y listo para mandarlo.
struct LoansScene: View {
    private enum Step { case owes, asked, settled }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var step = Step.owes
    @State private var turn = 0

    private static let loan = HandyBook.Loan(who: "Ana", what: ErrandMaker.amounts([1], region: ErrandMaker.Known().region, isLimit: false)[0].said, isMine: false, at: Date().addingTimeInterval(-9 * 86_400))

    var body: some View {
        let loan = Self.loan, text = Handy.reminder(for: loan, now: Date())
        VStack(spacing: 14) {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Theme.Colors.focusAccent.opacity(0.14))
                        Turning(step == .settled) {
                            if step == .settled { Image(systemName: "checkmark").font(.subheadline.weight(.bold)) } else { Text(loan.who.prefix(1)).font(.headline) }
                        }
                        .foregroundStyle(Theme.Colors.focusAccent)
                    }
                    .frame(width: 42, height: 42)
                    VStack(alignment: .leading, spacing: 1) {
                        TurningText(step == .settled ? "\(loan.who) ya no te debe nada" : "\(loan.who) te debe \(loan.what)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        TurningText(step == .settled ? "Te lo devolvió hoy" : Handy.title(Handy.ago(loan.at, now: Date()))).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(step == .settled ? "\(loan.who) ya no te debe nada" : "\(loan.who) te debe \(loan.what)")
                .accessibilityIdentifier("scene.loans.state")
                HStack(spacing: 8) {
                    choice("Recordárselo", .asked)
                    choice("Ya está", .settled)
                }
            }
            .padding(14)
            .background(Theme.Colors.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            ZStack(alignment: .topTrailing) {
                if step == .asked {
                    Text(text).font(.subheadline).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 15).padding(.vertical, 11)
                        .background(Theme.Colors.actionGradient, in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20, style: .continuous))
                        .padding(.leading, 28)
                        .transition(.page(from: reduceMotion ? .identity : .offset(y: 16)))
                        .accessibilityIdentifier("scene.loans.message")
                }
            }
            // El mensaje entero cabe aquí: la tarjeta no se mueve cuando llega.
            .frame(maxWidth: .infinity, minHeight: 104, maxHeight: 104, alignment: .topTrailing)
        }
        .frame(maxWidth: 320)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            guard turn == 0, step == .owes else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.7))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .answer) { step = .asked }
        }
    }

    private func choice(_ name: String, _ next: Step) -> some View {
        SceneChoice(name: name, isOn: step == next) {
            onTouch()
            turn += 1
            withAnimation(reduceMotion ? nil : .answer) { step = step == next ? .owes : next }
        }
        .accessibilityIdentifier("scene.loans")
    }
}

// MARK: - Tengo un rato

/// Cada tarea con lo que toma, a la misma escala que el rato. Lo que se pasa de la línea no alcanza.
struct SpareScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var minutes = 45
    @State private var turn = 0

    private static let lengths = [10, 20, 45]
    private static let tasks = [(name: "Pagar la luz", minutes: 5), (name: "Llamar al banco", minutes: 15), (name: "Ordenar el escritorio", minutes: 30)]

    var body: some View {
        let count = Self.tasks.filter { $0.minutes <= minutes }.count
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                ForEach(Self.lengths, id: \.self) { length in
                    SceneChoice(name: "\(length) min", isOn: minutes == length) {
                        onTouch()
                        turn += 1
                        choose(length)
                    }
                    .accessibilityIdentifier("scene.spare")
                }
            }
            .arrives(isHere, reduceMotion: reduceMotion)
            VStack(alignment: .leading, spacing: 12) {
                TurningText(count == Self.tasks.count ? "Te caben las 3" : count == 1 ? "Te cabe una" : "Te caben \(count)")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    .accessibilityIdentifier("scene.spare.count")
                VStack(spacing: 14) { ForEach(Self.tasks, id: \.name) { bar($0.name, $0.minutes) } }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Colors.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .focusHighlight()
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 320)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            guard turn == 0, minutes == 45 else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.6))
            guard !Task.isCancelled else { return }
            choose(20)
        }
    }

    private func choose(_ length: Int) { withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.82)) { minutes = length } }

    private func bar(_ name: String, _ length: Int) -> some View {
        let fits = length <= minutes
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(name).font(.subheadline.weight(.medium)).foregroundStyle(fits ? Theme.Colors.textPrimary : Theme.Colors.textTertiary)
                Spacer(minLength: 0)
                Text("\(length) min").font(.caption.monospacedDigit()).foregroundStyle(fits ? Theme.Colors.textSecondary : Theme.Colors.textTertiary)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            GeometryReader { frame in
                Capsule().fill(fits ? AnyShapeStyle(Theme.Colors.actionGradient) : AnyShapeStyle(Theme.Colors.textTertiary.opacity(0.3)))
                    .frame(width: frame.size.width * CGFloat(length) / 45)
                // Hasta dónde llega el rato.
                Capsule().fill(Theme.Colors.focusAccent.opacity(minutes == 45 ? 0 : 0.7)).frame(width: 2, height: 17)
                    .offset(x: frame.size.width * CGFloat(minutes) / 45 - 1, y: -5)
            }
            .frame(height: 7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(length) minutos\(fits ? "" : ", no alcanza")")
    }
}
