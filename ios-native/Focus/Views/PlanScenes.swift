import SwiftUI

// Los ejemplos de la segunda tanda de ayudas (build 145). Como los demás: llegan solos, responden al tocarlos y no guardan nada.

// MARK: - Tus turnos, desde una foto

/// La foto de una tabla de turnos: Focus la endereza, la lee y deja solo los de quien se toca.
struct ShiftsScene: View {
    private struct Person {
        let name: String
        /// De lunes a viernes, como sale en el papel. Vacío: libre.
        let shifts: [String]
        var count: Int { shifts.filter { !$0.isEmpty }.count }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var isStraight = false
    /// Por dónde va la lectura, de 0 a 1.
    @State private var read: CGFloat = 0
    @State private var chosen: Int?

    private static let days = ["L", "M", "M", "J", "V"]
    private static let people = [
        Person(name: "Ana", shifts: ["9–15", "", "15–21", "9–15", ""]),
        Person(name: "Leo", shifts: ["15–21", "9–15", "", "15–21", "9–15"]),
        Person(name: "Pía", shifts: ["", "15–21", "9–15", "", "15–21"]),
    ]

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 5) {
                HStack(spacing: 5) {
                    Color.clear.frame(width: 38, height: 1)
                    ForEach(Self.days.indices, id: \.self) { index in
                        Text(Self.days[index]).font(.caption2.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary).frame(maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)
                ForEach(Self.people.indices, id: \.self) { row($0) }
            }
            .padding(14)
            .background(Theme.Colors.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .focusHighlight()
            .overlay { if !reduceMotion { light } }
            .overlay { PhotoCorners().stroke(Theme.Colors.focusAccent, style: .init(lineWidth: 2.5, lineCap: .round)).padding(-7).opacity(chosen == nil ? 0.9 : 0).accessibilityHidden(true) }
            .rotationEffect(.degrees(isStraight || reduceMotion ? 0 : -3))
            .arrives(isHere, reduceMotion: reduceMotion)
            HStack(spacing: 10) {
                FocusOrbits(size: 22).accessibilityHidden(true)
                Turning(told) {
                    Text(told).font(.subheadline).foregroundStyle(chosen == nil ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(height: 42)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(told)
            .accessibilityIdentifier("scene.shifts.told")
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 320)
        .task(id: isActive) {
            guard isActive else { return }
            isHere = true
            guard chosen == nil else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 0.9))
            guard !Task.isCancelled, chosen == nil else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8)) { isStraight = true }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.1)) { read = 1 }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.15))
            guard !Task.isCancelled, chosen == nil else { return }
            pick(0)
        }
    }

    private var told: String {
        guard let chosen else { return "Leo la foto en tu iPhone…" }
        let person = Self.people[chosen]
        return "Encontré \(person.count) turnos de \(person.name). Los revisas y quedan en tu agenda."
    }

    /// La luz que recorre la foto mientras la lee.
    private var light: some View {
        GeometryReader { space in
            LinearGradient(colors: [.clear, Theme.Colors.focusAccent.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 54)
                .offset(y: read * (space.size.height + 54) - 54)
                .opacity(read > 0 && read < 1 ? 1 : 0)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func pick(_ index: Int) { withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.78)) { chosen = index } }

    private func row(_ index: Int) -> some View {
        let person = Self.people[index], isOn = chosen == index
        return Button {
            onTouch()
            pick(index)
        } label: {
            HStack(spacing: 5) {
                Text(person.name).font(.footnote.weight(isOn ? .bold : .semibold)).foregroundStyle(isOn ? Theme.Colors.focusAccent : Theme.Colors.textPrimary)
                    .frame(width: 38, alignment: .leading)
                ForEach(person.shifts.indices, id: \.self) { day in
                    let shift = person.shifts[day], isTheirs = isOn && !shift.isEmpty
                    Text(shift.isEmpty ? "–" : shift).font(.caption.weight(isTheirs ? .semibold : .regular)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(isTheirs ? .white : shift.isEmpty ? Theme.Colors.textTertiary : Theme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.Colors.actionGradient).opacity(isTheirs ? 1 : 0).scaleEffect(isTheirs || reduceMotion ? 1 : 0.7) }
                }
            }
            .opacity(chosen == nil || isOn ? 1 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Los turnos de \(person.name)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("scene.shifts")
    }
}

/// Las cuatro esquinas con que la cámara encuadra una hoja.
private struct PhotoCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let arm: CGFloat = 20, curve: CGFloat = 12
        var path = Path()
        for (x, y) in [(rect.minX, rect.minY), (rect.maxX, rect.minY), (rect.maxX, rect.maxY), (rect.minX, rect.maxY)] {
            let side: CGFloat = x == rect.minX ? 1 : -1, down: CGFloat = y == rect.minY ? 1 : -1
            path.move(to: CGPoint(x: x, y: y + down * arm))
            path.addLine(to: CGPoint(x: x, y: y + down * curve))
            path.addQuadCurve(to: CGPoint(x: x + side * curve, y: y), control: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + side * arm, y: y))
        }
        return path
    }
}

// MARK: - Dividir la cuenta

/// La cuenta arriba, quienes la pagan en fila, y lo de cada uno. Llega alguien más y le toca menos a cada uno.
struct SplitScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var bill = Split(total: Self.total, people: 2)
    @State private var turn = 0

    private static let region = ErrandMaker.Known().region
    private static let total = Handy.sum(ErrandMaker.amounts([4], region: region, isLimit: false)[0].said, region: region)?.value ?? 40

    var body: some View {
        let each = Handy.price(bill.each(region: Self.region), region: Self.region)
        VStack(spacing: 14) {
            VStack(spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("La cuenta").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    Spacer(minLength: 8)
                    Text(Handy.price(bill.total, region: Self.region)).font(.headline).monospacedDigit().foregroundStyle(Theme.Colors.textPrimary)
                }
                HStack(spacing: 12) {
                    ForEach(0..<bill.people, id: \.self) { index in
                        Image(systemName: "person.fill").font(.headline).foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Theme.Colors.actionGradient, in: Circle())
                            .transition(.scale(scale: reduceMotion ? 1 : 0.3).combined(with: .opacity))
                            .id(index)
                    }
                }
                .frame(height: 48)
                VStack(spacing: 1) {
                    Text("Cada uno pone").font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                    Text(each).font(.title.weight(.semibold)).monospacedDigit().contentTransition(reduceMotion ? .identity : .numericText(value: bill.each(region: Self.region)))
                        .foregroundStyle(Theme.Colors.focusAccent).lineLimit(1).minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Cada uno pone \(each)")
                .accessibilityIdentifier("scene.split.each")
            }
            .padding(16)
            .background(Theme.Colors.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .focusHighlight()
            .arrives(isHere, reduceMotion: reduceMotion)
            HStack(spacing: 8) {
                ForEach([2, 3, 4], id: \.self) { count in
                    SceneChoice(name: "Entre \(count)", isOn: bill.people == count) { touch { $0.people = count } }.accessibilityIdentifier("scene.split")
                }
                SceneChoice(name: "+ 10 %", isOn: bill.tip > 0) { touch { $0.tip = $0.tip > 0 ? 0 : 10 } }
                    .accessibilityLabel("Con 10 por ciento de propina").accessibilityIdentifier("scene.split.tip")
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 320)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            guard turn == 0, bill.people == 2 else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.6))
            guard !Task.isCancelled else { return }
            change { $0.people = 4 }
        }
    }

    private func touch(_ edit: (inout Split) -> Void) {
        onTouch()
        turn += 1
        change(edit)
    }

    private func change(_ edit: (inout Split) -> Void) { withAnimation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.78)) { edit(&bill) } }
}

// MARK: - ¿Cuándo nos vemos?

/// Tres días con lo que ya tiene y el rato que le queda. Se toca el que Ana elige, y queda agendado.
struct MeetScene: View {
    private struct Day {
        let name: String, short: String, hour: Int
        /// Lo ocupado, de 0 a 1 en el día, y dónde cabe el café.
        let busy: [ClosedRange<Double>], free: ClosedRange<Double>
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var isFound = false
    @State private var chosen: Int?
    @State private var turn = 0

    private static let days = [
        Day(name: "el jueves", short: "Jue", hour: 18, busy: [0.02...0.34, 0.42...0.6], free: 0.68...0.88),
        Day(name: "el viernes", short: "Vie", hour: 17, busy: [0.02...0.22, 0.3...0.5, 0.82...0.98], free: 0.57...0.77),
        Day(name: "el sábado", short: "Sáb", hour: 11, busy: [0.48...0.9], free: 0.18...0.38),
    ]

    var body: some View {
        VStack(spacing: 14) {
            SaidBubble(text: isHere ? "Un café con Ana, ¿cuándo?" : nil)
            HStack(spacing: 10) { ForEach(Self.days.indices, id: \.self) { day($0) } }
            HStack(spacing: 10) {
                FocusOrbits(size: 22).accessibilityHidden(true)
                Turning(told) {
                    Text(told).font(.subheadline).foregroundStyle(chosen == nil ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(height: 42)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(told)
            .accessibilityIdentifier("scene.meet.told")
            .arrives(isHere, 2, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 320)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            guard !isFound else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.3))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.74)) { isFound = true }
        }
    }

    private var told: String { chosen.map { NotificationCopy.closed("Agendado: Café con Ana, \(Self.days[$0].name) \(exampleHour(Self.days[$0].hour))") } ?? "Puedes estos tres días. ¿Cuál eligió Ana?" }

    /// A las seis de la tarde, escrito como en este iPhone.
    private func exampleHour(_ hour: Int) -> String { NotificationCopy.atClock(Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()) }

    private func day(_ index: Int) -> some View {
        let day = Self.days[index], isOn = chosen == index, shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button {
            onTouch()
            turn += 1
            HapticManager.shared.tick()
            withAnimation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.76)) { isFound = true; chosen = isOn ? nil : index }
        } label: {
            VStack(spacing: 8) {
                Text(day.short).font(.caption.weight(.semibold)).foregroundStyle(isOn ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                GeometryReader { space in
                    let height = space.size.height
                    ForEach(day.busy, id: \.self) { busy in
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.Colors.textTertiary.opacity(0.22))
                            .frame(height: height * (busy.upperBound - busy.lowerBound)).offset(y: height * busy.lowerBound)
                    }
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.Colors.actionGradient).opacity(isOn ? 1 : 0)
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.Colors.focusAccent.opacity(isOn ? 0 : 0.14))
                        RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.Colors.focusAccent.opacity(isOn ? 0 : 0.6), lineWidth: 1.2)
                        Image(systemName: isOn ? "checkmark" : "cup.and.saucer").font(.caption.weight(.semibold)).foregroundStyle(isOn ? .white : Theme.Colors.focusAccent)
                    }
                    .frame(height: height * (day.free.upperBound - day.free.lowerBound)).offset(y: height * day.free.lowerBound)
                    .scaleEffect(isFound || reduceMotion ? 1 : 0.6).opacity(isFound ? 1 : 0)
                }
                .frame(height: 118)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(Theme.Colors.surface.opacity(0.7), in: shape)
            .overlay { shape.strokeBorder(Theme.Colors.focusAccent.opacity(isOn ? 0.45 : 0), lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.focusPress)
        .accessibilityLabel("\(Handy.title(day.name)) \(exampleHour(day.hour))")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("scene.meet")
        .arrives(isHere, index, reduceMotion: reduceMotion)
    }
}

// MARK: - Cuando vea a…

/// Lo que se anota para Ana aparece en el aviso del café con ella, con la misma tarjeta que llega al iPhone.
struct MentionsScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var noted: [Int] = []
    @State private var turn = 0

    private static let ideas = [(short: "El libro", what: "devolverle el libro"), (short: "El viaje", what: "preguntarle por el viaje"), (short: "Las gracias", what: "darle las gracias")]
    private static let hour = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()

    var body: some View {
        let note = noted.isEmpty ? nil : "Con Ana: \(Handy.and(noted.map { Self.ideas[$0].what }))"
        VStack(spacing: 16) {
            AlertCardView(title: "Café con Ana", detail: "Hoy, " + DayActivityText.clock(Self.hour), symbol: "cup.and.saucer", note: note) {
                Text("En 30 min").font(.headline).modifier(AlertCardTint()).monospacedDigit().lineLimit(1)
            }
            .modifier(AlertCardSurface())
            .frame(minHeight: 122, alignment: .top)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Aviso: Café con Ana, en 30 minutos. \(note ?? "")")
            .accessibilityIdentifier("scene.mentions.card")
            .arrives(isHere, reduceMotion: reduceMotion)
            VStack(spacing: 10) {
                Text("Cuando veas a Ana").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                HStack(spacing: 8) {
                    ForEach(Self.ideas.indices, id: \.self) { index in
                        SceneChoice(name: Self.ideas[index].short, isOn: noted.contains(index)) {
                            onTouch()
                            turn += 1
                            toggle(index)
                        }
                        .accessibilityLabel(Handy.title(Self.ideas[index].what))
                        .accessibilityIdentifier("scene.mentions")
                    }
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 330)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            guard turn == 0, noted.isEmpty else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.6))
            guard !Task.isCancelled else { return }
            toggle(0)
        }
    }

    /// En la tarjeta caben dos renglones: con una tercera, sale la primera.
    private func toggle(_ index: Int) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.84)) {
            if let place = noted.firstIndex(of: index) { noted.remove(at: place) } else { noted = Array((noted + [index]).suffix(2)) }
        }
    }
}

// MARK: - Qué llevar

/// Se elige a qué va, y lo que lleva se marca de a uno.
struct KitsScene: View {
    private struct Kit { let name: String, symbol: String, hour: Int, things: [String] }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var kit = 0
    @State private var packed = 0
    @State private var turn = 0

    private static let kits = [
        Kit(name: "Natación", symbol: "drop", hour: 18, things: ["Toalla", "Lentes", "Gorro"]),
        Kit(name: "Clases", symbol: "book", hour: 9, things: ["Computador", "Cargador", "Cuaderno"]),
        Kit(name: "Viaje", symbol: "airplane", hour: 7, things: ["Carnet", "Audífonos", "Chaqueta"]),
    ]

    var body: some View {
        let shown = Self.kits[kit], told = "Lleva \(Handy.and(shown.things.map { $0.lowercased() }))"
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: packed == shown.things.count ? "bag.fill" : "bag").font(.title2).foregroundStyle(Theme.Colors.focusAccent).frame(width: 32)
                        .scaleEffect(packed == shown.things.count && !reduceMotion ? 1.12 : 1)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        TurningText(shown.name).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                        TurningText("Hoy, \(NotificationCopy.clock(Calendar.current.date(bySettingHour: shown.hour, minute: 0, second: 0, of: Date()) ?? Date()))").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(shown.things.indices, id: \.self) { index in
                        let isIn = index < packed
                        HStack(spacing: 10) {
                            Image(systemName: isIn ? "checkmark.circle.fill" : "circle").font(.title3.weight(.light))
                                .foregroundStyle(isIn ? Theme.Colors.focusAccent : Theme.Colors.textTertiary)
                                .scaleEffect(isIn || reduceMotion ? 1 : 0.86)
                            TurningText(shown.things[index]).font(.subheadline.weight(.medium)).foregroundStyle(isIn ? Theme.Colors.textPrimary : Theme.Colors.textSecondary).lineLimit(1)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Colors.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .focusHighlight()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(shown.name). \(told)")
            .accessibilityIdentifier("scene.kits.card")
            .arrives(isHere, reduceMotion: reduceMotion)
            HStack(spacing: 8) {
                ForEach(Self.kits.indices, id: \.self) { index in
                    SceneChoice(name: Self.kits[index].name, isOn: kit == index) {
                        onTouch()
                        withAnimation(reduceMotion ? nil : .answer) { kit = index; packed = 0 }
                        turn += 1
                    }
                    .accessibilityIdentifier("scene.kits")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 310)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            let isFirst = !isHere
            isHere = true
            for count in 1...Self.kits[kit].things.count where count > packed {
                try? await Task.sleep(for: .seconds(reduceMotion ? 0 : count == 1 ? (isFirst ? 1.3 : 0.5) : 0.42))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.62)) { packed = count }
            }
        }
    }
}

// MARK: - Lo que vence

/// De hoy al día en que vence, y el aviso en su lugar: dos meses antes o solo uno, según lo que sea.
struct ExpiriesScene: View {
    private struct Thing {
        let name: String, what: String, days: Int
        /// Dónde cae el aviso entre hoy y ese día: a la vista, no a escala.
        let bell: Double
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isActive: Bool
    let onTouch: () -> Void
    @State private var isHere = false
    @State private var thing = 0
    @State private var isSet = false
    @State private var turn = 0

    private static let things = [
        Thing(name: "Pasaporte", what: "El pasaporte", days: 110, bell: 0.42), Thing(name: "Un cupón", what: "El cupón", days: 20, bell: 0.7), Thing(name: "La leche", what: "La leche", days: 4, bell: 0.82),
    ]

    var body: some View {
        let shown = Self.things[thing], now = Date(), day = Calendar.current.date(byAdding: .day, value: shown.days, to: now) ?? now
        let alert = Calendar.current.date(byAdding: .day, value: -Expiring.lead(shown.what), to: day) ?? now, when = ExpiriesPage.day(alert, now: now)
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    TurningText(shown.what).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    TurningText("Vence \(ExpiriesPage.day(day, now: now))").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                line(isSet ? shown.bell : 0)
                HStack(spacing: 8) {
                    Image(systemName: "bell.badge").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    TurningText("Te aviso \(when)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                }
                .opacity(isSet ? 1 : 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Colors.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .focusHighlight()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(shown.what) vence \(ExpiriesPage.day(day, now: now)). Te aviso \(when)")
            .accessibilityIdentifier("scene.expiries.card")
            .arrives(isHere, reduceMotion: reduceMotion)
            HStack(spacing: 8) {
                ForEach(Self.things.indices, id: \.self) { index in
                    SceneChoice(name: Self.things[index].name, isOn: thing == index) {
                        onTouch()
                        turn += 1
                        withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.8)) { thing = index; isSet = true }
                    }
                    .accessibilityIdentifier("scene.expiries")
                }
            }
            .arrives(isHere, 1, reduceMotion: reduceMotion)
        }
        .frame(maxWidth: 310)
        .task(id: isActive ? turn : -1) {
            guard isActive else { return }
            isHere = true
            guard !isSet else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.3))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.8)) { isSet = true }
        }
    }

    private func line(_ bell: Double) -> some View {
        VStack(spacing: 8) {
            GeometryReader { space in
                let width = space.size.width - 30
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.Colors.border.opacity(0.55)).frame(height: 4).padding(.horizontal, 15)
                    Capsule().fill(Theme.Colors.actionGradient).frame(width: max(4, width * bell), height: 4).offset(x: 15)
                    Circle().fill(Theme.Colors.textTertiary).frame(width: 10, height: 10).offset(x: width + 10)
                    Image(systemName: "bell.fill").font(.caption.weight(.bold)).foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Theme.Colors.actionFill, in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: 2))
                        .shadow(color: .black.opacity(0.16), radius: 4, y: 2)
                        .offset(x: width * bell)
                }
                .frame(height: 30)
            }
            .frame(height: 30)
            HStack {
                Text("Hoy")
                Spacer(minLength: 0)
                Text("Vence")
            }
            .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
        }
    }
}
