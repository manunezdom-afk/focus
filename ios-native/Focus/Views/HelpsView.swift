import SwiftUI

/// «Ayudas»: lo que Focus le lleva a la persona en el día a día, cada una con cómo va (pedido del dueño, 01-01-2027: «muchas más opciones
/// originales y muy útiles»). Se abren desde la pestaña Focus o diciéndolo: «dejé las llaves en el bolso».
struct HelpsPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var clock = DayClock.shared
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HelpFrame(title: "Ayudas") {
            VStack(alignment: .leading, spacing: 6) {
                Text("¿Con qué te ayudo?").font(.title2.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary).accessibilityAddTraits(.isHeader)
                Text("Toca una, o dímelo en cualquier parte de Focus: «dejé las llaves en el bolso».").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            ForEach(Handy.Page.groups, id: \.title) { group in
                VStack(alignment: .leading, spacing: 10) {
                    Text(group.title).focusSectionTitle().accessibilityAddTraits(.isHeader)
                    tiles(group.pages)
                }
            }
        } bar: {}
    }

    /// De a dos y del mismo alto.
    private func tiles(_ pages: [Handy.Page]) -> some View {
        let wide = typeSize.isAccessibilitySize ? 1 : 2
        return VStack(spacing: 10) {
            ForEach(Array(stride(from: 0, to: pages.count, by: wide)), id: \.self) { start in
                HStack(spacing: 10) {
                    ForEach(pages[start..<min(start + wide, pages.count)]) { page in
                        NavigationLink(value: FocusDesk.Page(page)) { tile(page) }
                            .buttonStyle(TilePress())
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("help.\(page.rawValue)")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func tile(_ page: Handy.Page) -> some View {
        let state = store.helpState(page)
        return VStack(alignment: .leading, spacing: 10) {
            Image(systemName: page.symbol).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent).frame(height: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(page.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                // Cómo va, en el color de Focus; mientras no hay nada, para qué sirve.
                Text(state ?? page.use).font(.footnote).foregroundStyle(state == nil ? Theme.Colors.textSecondary : Theme.Colors.focusAccent)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 84, alignment: .top)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusPanel()
    }
}

/// Como `.focusPress`, sin fijar su alto: en una fila, las dos miden lo mismo.
struct TilePress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.75), value: configuration.isPressed)
            .tapsOnly()
    }
}

extension FocusDataStore {
    /// Cómo va cada una, en pocas palabras. `nil`: todavía no hay nada.
    func helpState(_ page: Handy.Page, now: Date = NovaResponder.referenceNow) -> String? {
        switch page {
        case .things:
            guard let first = handyBook.things.first else { return nil }
            return handyBook.things.count == 1 ? first.name : "\(first.name) y \(handyBook.things.count - 1) más"
        case .car:
            return handyBook.car.map { car in [Handy.title(Handy.ago(car.at, now: now)), car.note.map { $0.prefix(1).lowercased() + $0.dropFirst() }].compactMap { $0 }.joined(separator: ", ") }
        case .shopping:
            let left = handyBook.items.filter { !$0.isTaken }.count
            return left == 0 ? nil : left == 1 ? "Falta una cosa" : "Faltan \(left) cosas"
        case .loans:
            // Lo que le deben, primero: «Ana te debe $10.000», «Te deben Ana y Diego».
            func who(_ loans: [HandyBook.Loan]) -> [String] { loans.reduce(into: [String]()) { names, loan in if !names.contains(loan.who) { names.append(loan.who) } } }
            let theirs = handyBook.loans.filter { !$0.isMine }, people = who(theirs)
            if theirs.count == 1 { return "\(people[0]) te debe \(Handy.inside(theirs[0].what))" }
            if people.count == 1 { return "\(people[0]) te debe \(theirs.count) cosas" }
            if !people.isEmpty { return people.count > 2 ? "Te deben \(people.count) personas" : "Te deben \(Handy.and(people.map(Handy.inside)))" }
            let mine = who(handyBook.loans)
            return mine.isEmpty ? nil : mine.count > 2 ? "Les debes a \(mine.count) personas" : "Le\(mine.count == 1 ? "" : "s") debes a \(Handy.and(mine.map(Handy.inside)))"
        case .spare:
            return spareTime(now: now).next.map { "Libre hasta las \(NotificationCopy.clock($0.startTime))" }
        case .split: return nil
        case .meet:
            let waiting = handyBook.meetings.filter { $0.slots.contains { $0 > now } }
            return waiting.isEmpty ? nil : waiting.count == 1 ? "Esperas a \(Handy.inside(waiting[0].who))" : "Esperas \(waiting.count) respuestas"
        case .mentions:
            let all = handyBook.mentions
            guard let first = all.first else { return nil }
            return all.count == 1 ? "\(first.who): \(Handy.lower(first.what))" : handyBook.mentioned.count == 1 ? "\(all.count) cosas con \(Handy.inside(first.who))" : "\(all.count) cosas con \(handyBook.mentioned.count) personas"
        case .kits:
            guard let first = handyBook.kits.first else { return nil }
            return handyBook.kits.count == 1 ? "\(first.what): \(Handy.and(first.things.map(Handy.lower)))" : "\(first.what) y \(handyBook.kits.count - 1) más"
        case .expiries:
            let today = Calendar.current.startOfDay(for: now)
            guard let next = handyBook.expiries.sorted(by: { $0.day < $1.day }).first(where: { $0.day >= today }) ?? handyBook.expiries.last else { return nil }
            return "\(next.what), \(Expiring.left(next.day, now: now))"
        }
    }

    /// La línea de la portada: lo que más conviene tener a mano ahora.
    func helpSummary(now: Date = NovaResponder.referenceNow) -> String {
        if let car = handyBook.car, car.hasPoint, now.timeIntervalSince(car.at) < 12 * 3600 { return "Tu auto: \(Handy.ago(car.at, now: now))\(car.note.map { ", \($0.prefix(1).lowercased() + $0.dropFirst())" } ?? "")" }
        let left = handyBook.items.filter { !$0.isTaken }.count
        if left > 0 { return left == 1 ? "Te falta comprar una cosa" : "Te faltan \(left) cosas por comprar" }
        // Lo que vence esta semana no espera a que la persona abra la página.
        if let soon = handyBook.expiries.sorted(by: { $0.day < $1.day }).first(where: { (0...7).contains(Calendar.current.days(from: now, to: $0.day)) }) { return "\(soon.what), \(Expiring.left(soon.day, now: now))" }
        if let loan = handyBook.loans.first(where: { !$0.isMine }) { return "\(loan.who) te debe \(loan.what)" }
        return "Compras, el auto y más."
    }
}

extension FocusDesk.Page {
    /// Cada ayuda tiene su página.
    init(_ help: Handy.Page) { self = Self(rawValue: help.rawValue) ?? .help }
    var help: Handy.Page? { Handy.Page(rawValue: rawValue) }
}

/// Lo que pidió conversando, encima de lo que estaba viendo: al cerrarlo sigue ahí.
struct HelpStart: Identifiable {
    let id = UUID()
    let door: HelpDoor
    var page: Handy.Page {
        switch door {
        case .page(let page): return page
        case .park, .toCar: return .car
        case .spare: return .spare
        case .split: return .split
        }
    }
}

/// Llena la pantalla sin pedir altura: así ya se abre una hoja, y en iOS 17 pedirla congelaba Focus (ver `focusPartialSheet`).
struct HelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    let start: HelpStart

    var body: some View {
        NavigationStack {
            HelpPage(page: start.page, door: start.door, isSheet: true)
                .navigationDestination(for: FocusDesk.Page.self) { page in if let help = page.help { HelpPage(page: help) } }
                .toolbar { ToolbarItem(placement: .topBarLeading) { CloseButton("help.close") { dismiss() } } }
        }
        .opensRoutes()
        .opensReach()
    }
}

/// La página de cada una. `door`: lo que tiene que hacer apenas se abre.
struct HelpPage: View {
    let page: Handy.Page
    var door: HelpDoor?
    var isSheet = false

    var body: some View {
        switch page {
        case .things: ThingsPage()
        case .car: CarPage(door: door)
        case .shopping: ShoppingPage()
        case .loans: LoansPage()
        case .spare: SparePage(door: door, isSheet: isSheet)
        case .split: SplitPage(door: door)
        case .meet: MeetPage()
        case .mentions: MentionsPage()
        case .kits: KitsPage()
        case .expiries: ExpiriesPage()
        }
    }
}

/// El marco de cada ayuda: lo suyo arriba y, siempre a la vista, el botón o el campo con que se agrega.
struct HelpFrame<Content: View, Bar: View>: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    @ViewBuilder let content: Content
    @ViewBuilder let bar: Bar

    private var change: Animation? { reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(change, value: store.handyBook)
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .modifier(ReadableTitleBar())
        .background { FocusAmbientBackground() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Sin botones ni nada que deshacer no queda ni el fondo: se veía un cuadro de su margen sobre las pestañas.
            let isEmpty = Bar.self == EmptyView.self && !store.canUndo
            VStack(spacing: 8) {
                if store.canUndo { LastChangeBanner(surface: "help").transition(.page()) }
                bar
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.vertical, isEmpty ? 0 : 8)
            .animation(change, value: store.canUndo)
            .focusBottomFade(isShown: !isEmpty)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Lo primero que se ve cuando todavía no hay nada: para qué sirve, cómo decirlo y el mismo ejemplo que se toca de las novedades.
struct HelpIntro: View {
    let title: String
    let detail: String
    /// «Dejé el pasaporte en el cajón».
    let said: String
    let feature: WhatsNew.Feature
    @State private var showsExample = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title2.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary).accessibilityAddTraits(.isHeader)
            Text(detail).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "quote.opening").font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true)
                Text(said).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
            }
            .padding(.top, 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("También puedes decirme: \(said)")
            Button {
                HapticManager.shared.tick()
                showsExample = true
            } label: { Label("Ver un ejemplo", systemImage: "play.circle").labelStyle(WholeLabel(isClose: true)).deskPill() }
                .buttonStyle(.plain)
                .accessibilityIdentifier("help.example")
        }
        .fixedSize(horizontal: false, vertical: true)
        .transition(.opacity)
        .example(feature, isShown: $showsExample)
    }
}

// MARK: - ¿Dónde lo dejé?

struct ThingsPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @State private var draft: Draft?

    private struct Draft: Identifiable {
        let id = UUID()
        let maker: ErrandMaker
    }

    var body: some View {
        let things = store.handyBook.things
        HelpFrame(title: Handy.Page.things.title) {
            if things.isEmpty {
                HelpIntro(title: "Guárdalo y olvídate", detail: "Dime dónde dejas lo que no usas todos los días. Cuando no lo encuentres, pregúntame.", said: "Dejé el pasaporte en el cajón de la pieza", feature: .things)
            } else {
                VStack(spacing: 0) {
                    ForEach(things) { thing in
                        if thing.id != things.first?.id { FocusDivider.row(16) }
                        row(thing)
                    }
                }
                .focusPanel()
            }
            if things.count < 3 { starters(things) }
        } bar: {
            Button("Guardar dónde dejé algo") { draft = Draft(maker: Self.maker(known: store.handyBook.things)) }
                .buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("things.add")
        }
        .sheet(item: $draft) { draft in
            SentenceSheet(title: "¿Dónde lo dejaste?", action: "Guardar", tag: "thing", maker: draft.maker, closing: "Cuando no lo encuentres, pregúntame dónde está.") { maker in
                guard let what = maker.said("what"), let place = maker.said("place") else { return }
                store.changeHandy("Anoté dónde \(Handy.isMany(what) ? "están" : "está")") { $0.keep(.init(name: Handy.title(Handy.yours(what)), place: Handy.yours(place), at: NovaResponder.referenceNow)) }
            }
        }
    }

    /// Con poco anotado, lo que más se pierde queda a un toque: solo falta decir dónde.
    private func starters(_ things: [HandyBook.Thing]) -> some View {
        let maker = Self.maker(known: things), have = Set(things.map { AboutMe.fold($0.name) })
        return VStack(alignment: .leading, spacing: 10) {
            Text(things.isEmpty ? "Lo que más se pierde" : "¿Algo más?").focusSectionTitle().accessibilityAddTraits(.isHeader)
            ChipFlow(spacing: 8) {
                ForEach((maker.question?.choices ?? []).filter { !have.contains(AboutMe.fold($0.label)) }) { choice in
                    QuietChip(title: choice.label, symbol: choice.symbol ?? "plus", id: "things.start") {
                        HapticManager.shared.tick()
                        var started = maker
                        started.take(choice)
                        draft = Draft(maker: started)
                    }
                }
            }
        }
        .transition(.opacity)
    }

    private func row(_ thing: HandyBook.Thing) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(thing.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text(Handy.title(thing.place)).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                Text(Handy.title(Handy.ago(thing.at, now: NovaResponder.referenceNow))).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("things.row")
            Menu {
                Button("Cambió de lugar", systemImage: "arrow.right") {
                    var maker = Self.maker(known: store.handyBook.things)
                    maker.begin(with: thing.name)
                    draft = Draft(maker: maker)
                }
                Button("Quitar", systemImage: "trash", role: .destructive) { store.changeHandy("Quité \(Handy.inside(thing.name))") { book in book.things.removeAll { $0.id == thing.id } } }
            } label: { MoreMark() }
                .accessibilityLabel("Opciones de \(Handy.inside(thing.name))")
                .accessibilityIdentifier("things.more")
        }
        .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 10)
    }

    /// Los lugares que ya usó van primero: la mayoría de las cosas termina en los mismos tres cajones.
    static func maker(known: [HandyBook.Thing]) -> ErrandMaker {
        let used = known.reduce(into: [String]()) { places, thing in
            if thing.place.count <= 34, !places.contains(where: { AboutMe.fold($0) == AboutMe.fold(thing.place) }) { places.append(thing.place) }
        }.prefix(3)
        let usual = ["en el cajón del velador", "en el clóset", "en la mochila", "en el escritorio", "en la cocina", "en el auto"].filter { place in !used.contains { AboutMe.fold($0) == AboutMe.fold(place) } }
        func choice(_ place: String, symbol: String? = nil) -> ErrandMaker.Choice { .init(Handy.title(place.hasPrefix("en ") ? String(place.dropFirst(3)) : place), place, symbol: symbol) }
        return ErrandMaker("Dejé", [
            .init(id: "what", text: "¿Qué dejaste?", blank: "qué",
                  choices: [.init("Las llaves", "las llaves", symbol: "key"), .init("El pasaporte", "el pasaporte", symbol: "person.text.rectangle"), .init("Un documento", "un documento", symbol: "doc.text"),
                            .init("Los lentes", "los lentes", symbol: "eyeglasses"), .init("El cargador", "el cargador", symbol: "bolt"), .init("Un regalo", "un regalo", symbol: "gift")],
                  isNeeded: true, own: "Otra cosa"),
            .init(id: "place", text: "¿Dónde quedó?", blank: "dónde", choices: used.map { choice($0, symbol: "clock.arrow.circlepath") } + usual.prefix(7 - used.count).map { choice($0) },
                  isNeeded: true, own: "Otro lugar", ownLead: .place),
        ])
    }
}

// MARK: - Lo que te deben

struct LoansPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @State private var draft: Draft?

    private struct Draft: Identifiable {
        let isMine: Bool
        let maker: ErrandMaker
        var id: Bool { isMine }
    }

    var body: some View {
        let theirs = store.handyBook.loans.filter { !$0.isMine }, mine = store.handyBook.loans.filter(\.isMine)
        HelpFrame(title: Handy.Page.loans.title) {
            if theirs.isEmpty, mine.isEmpty {
                HelpIntro(title: "Que no se te olvide", detail: "Anoto lo que prestas y lo que te prestan. Y cuando quieras pedirlo de vuelta, te dejo el mensaje escrito.", said: "Le presté 5 mil a Ana", feature: .loans)
            }
            if theirs.isEmpty, mine.isEmpty { starters }
            if !theirs.isEmpty { group("Te deben", theirs) }
            if !mine.isEmpty { group("Debes", mine) }
        } bar: {
            EvenButtons {
                Button("Le presté") { draft = Draft(isMine: false, maker: Self.maker(isMine: false, known: store.errandKnown())) }
                    .buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("loans.lent")
                Button { draft = Draft(isMine: true, maker: Self.maker(isMine: true, known: store.errandKnown())) } label: {
                    // El margen que le falta para medir lo mismo que el otro con la letra grande.
                    Text("Le debo").font(.headline).foregroundStyle(Theme.Colors.textPrimary).padding(.vertical, 7).focusQuietPill(wide: true)
                }
                .buttonStyle(.focusPress).accessibilityIdentifier("loans.owe")
            }
        }
        .sheet(item: $draft) { draft in
            SentenceSheet(title: draft.isMine ? "¿Qué debes?" : "¿Qué prestaste?", action: "Anotar", tag: "loan", maker: draft.maker,
                          closing: draft.isMine ? "Lo dejo anotado hasta que me digas que ya está." : "Cuando quieras pedirlo de vuelta, te dejo el mensaje escrito.") { maker in
                guard let who = maker.said("who"), let what = maker.said("what") else { return }
                store.changeHandy("Anoté lo que \(draft.isMine ? "debes" : "te deben")") {
                    $0.loans.insert(.init(who: Handy.title(Handy.yours(who)), what: Handy.owed(what, region: store.errandKnown().region), isMine: draft.isMine, at: NovaResponder.referenceNow), at: 0)
                }
            }
        }
    }

    /// Sin nada anotado, lo que más se presta queda a un toque: solo falta decir a quién.
    private var starters: some View {
        let maker = Self.maker(isMine: false, known: store.errandKnown()), what = maker.questions.first { $0.id == "what" }?.choices ?? []
        return VStack(alignment: .leading, spacing: 10) {
            Text("Lo que más se presta").focusSectionTitle().accessibilityAddTraits(.isHeader)
            ChipFlow(spacing: 8) {
                ForEach(what.filter { $0.symbol != nil } + what.filter { $0.symbol == nil }.prefix(2)) { choice in
                    QuietChip(title: choice.label, symbol: choice.symbol ?? "banknote", id: "loans.start") {
                        HapticManager.shared.tick()
                        var started = maker
                        started.begin("what", with: choice)
                        draft = Draft(isMine: false, maker: started)
                    }
                }
            }
        }
        .transition(.opacity)
    }

    private func group(_ title: String, _ loans: [HandyBook.Loan]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).focusSectionTitle().accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(loans) { loan in
                    if loan.id != loans.first?.id { FocusDivider.row(16) }
                    row(loan)
                }
            }
            .focusPanel()
        }
        .transition(.opacity)
    }

    private func row(_ loan: HandyBook.Loan) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            BesideOrAbove {
                Text(loan.who)
                Text(Handy.title(loan.what)).monospacedDigit()
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
            Text(Handy.title(Handy.ago(loan.at, now: NovaResponder.referenceNow))).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            ChipFlow(spacing: 8) {
                if !loan.isMine {
                    Button { ReachDesk.shared.ask = ReachAsk(who: loan.who, means: store.writingMeans, text: Handy.reminder(for: loan, now: NovaResponder.referenceNow)) } label: {
                        Label("Recordárselo", systemImage: store.writingMeans.symbol).labelStyle(WholeLabel(isClose: true)).deskPill()
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Te dejo el mensaje escrito. Lo mandas tú")
                    .accessibilityIdentifier("loans.remind")
                }
                Button {
                    HapticManager.shared.success()
                    store.settle(loan)
                } label: { Label(loan.isMine ? "Ya se lo devolví" : "Ya está", systemImage: "checkmark").labelStyle(WholeLabel(isClose: true)).deskPill() }
                    .buttonStyle(.plain)
                    .accessibilityLabel(loan.isMine ? "Ya se lo devolví a \(Handy.inside(loan.who))" : "\(loan.who) ya me lo devolvió")
                    .accessibilityIdentifier("loans.done")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("loans.row")
    }

    static func maker(isMine: Bool, known: ErrandMaker.Known) -> ErrandMaker {
        ErrandMaker(isMine ? "Le debo a" : "Le presté a", [
            .init(id: "who", text: isMine ? "¿A quién?" : "¿A quién le prestaste?", blank: "quién", choices: known.people, isNeeded: true, own: "Otra persona", takesName: true),
            .init(id: "what", text: isMine ? "¿Qué le debes?" : "¿Qué le prestaste?", blank: "qué",
                  choices: ErrandMaker.amounts([1, 2, 4, 10], region: known.region, isLimit: false) + [.init("Un libro", "un libro", symbol: "book"), .init("Ropa", "ropa", symbol: "tshirt"),
                            .init("Un cargador", "un cargador", symbol: "bolt"), .init("Herramientas", "unas herramientas", symbol: "hammer")], isNeeded: true, own: "Otra cosa"),
        ])
    }
}

// MARK: - Tengo un rato

struct SparePage: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @ObservedObject private var clock = DayClock.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    var door: HelpDoor?
    var isSheet = false
    /// Cuánto eligió. `nil`: lo que falta para lo próximo.
    @State private var chosen: Int?

    /// De lo más corto a todo lo que tiene, y lo que haya dicho. Más de lo que falta para lo próximo no se ofrece.
    private func lengths(_ all: Int?) -> [Int] {
        var options = [10, 20, 30, 60].filter { $0 < all ?? .max } + (all.map { [$0] } ?? [])
        options = Array(options.suffix(4))
        if case .spare(let said?) = door, !options.contains(said) { options.append(said) }
        return options.sorted()
    }

    var body: some View {
        let now = NovaResponder.referenceNow, spare = store.spareTime(now: now), minutes = chosen ?? spare.minutes ?? 30
        let fits = store.spareTasks(minutes, now: now), longer = fits.isEmpty ? store.spareTasks(minutes, now: now, limit: 3, isPart: true) : []
        HelpFrame(title: Handy.Page.spare.title) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("¿Cuánto tienes?").font(.title2.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary).accessibilityAddTraits(.isHeader)
                    Text(spare.next.map { "Hasta «\($0.title)», a las \(NotificationCopy.clock($0.startTime)), \(spare.minutes == 60 ? "te queda" : "te quedan") \(FreeTime.length(spare.minutes ?? 0))." } ?? "No tienes nada más en la agenda de hoy.")
                        .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                ChipFlow(spacing: 8) {
                    ForEach(lengths(spare.minutes), id: \.self) { length($0, isOn: minutes == $0, name: $0 == spare.minutes && $0 != 60 ? "Todo ese rato" : nil) }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(!fits.isEmpty ? "Alcanzas a hacer" : longer.isEmpty ? "Para ese rato" : "Puedes avanzar").focusSectionTitle().accessibilityAddTraits(.isHeader)
                if !longer.isEmpty {
                    Text("Ninguna tarea cabe entera, pero un rato ayuda.").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("spare.part")
                }
                VStack(spacing: 0) {
                    ForEach(fits + longer, id: \.task.id) { item in
                        if item.task.id != (fits + longer).first?.task.id { FocusDivider.row(16) }
                        row(item.task, takes: item.minutes, session: min(item.minutes, minutes))
                    }
                    if fits.isEmpty, longer.isEmpty {
                        Text(store.tasks.contains { !$0.done } ? "Lo que te queda por hacer necesita otra hora del día." : "No tienes tareas pendientes. Ese rato es tuyo.").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(16)
                            .accessibilityIdentifier("spare.nothing")
                    }
                }
                .focusPanel()
            }
            .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88), value: minutes)
        } bar: {}
        .onAppear { if chosen == nil, case .spare(let said?) = door { chosen = said } }
    }

    private func length(_ minutes: Int, isOn: Bool, name: String? = nil) -> some View {
        AnswerChip(choice: .init(name ?? (minutes == 60 ? "1 hora" : "\(minutes) min")), isOn: isOn, id: "spare.length") {
            HapticManager.shared.tick()
            chosen = minutes
        }
    }

    /// `takes`: lo que suele tomar. `session`: lo que va a durar ahora.
    private func row(_ task: FocusTask, takes: Int, session: Int) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text("\(takes < 60 ? "Unos " : "")\(FreeTime.length(takes))\(task.dueDate.map { ", para \(FocusStarterPlanner.dayName($0, now: clock.today, calendar: .current))" } ?? "")")
                    .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { start(task, session) } label: {
                Group {
                    if let reach = task.reach { Label(reach.way == .call ? "Llamar" : "Escribir", systemImage: store.usualMeans(for: reach).symbol).labelStyle(WholeLabel(isClose: true)) } else { Text(session < takes ? "Avanzar" : "Empezar") }
                }
                .deskPill()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.reach == nil ? "\(session < takes ? "Avanzar en" : "Empezar") \(task.title)" : task.title)
            .accessibilityIdentifier("spare.start")
        }
        .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 9)
        .accessibilityElement(children: .contain)
    }

    /// Llamar es llamar. Lo demás parte con su sesión, del largo que suele tomar.
    private func start(_ task: FocusTask, _ minutes: Int) {
        HapticManager.shared.tick()
        if let reach = task.reach { return ReachDesk.shared.ask = ReachAsk(who: reach.who, number: reach.number, means: store.usualMeans(for: reach)) }
        let draft = SessionDraft(title: task.title, source: .task(task.id), minutes: minutes)
        guard isSheet else { return nav.openSession(draft) }
        nav.openSession(draft, fromOutside: true)
    }

}
