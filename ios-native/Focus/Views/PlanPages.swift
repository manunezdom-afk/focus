import SwiftUI

// Las páginas de la segunda tanda de ayudas (build 145). Con el marco, la frase que se toca y las reglas de la primera: `HelpsView.swift`.

/// Una frase por completar, en su hoja.
private struct Draft: Identifiable {
    let id = UUID()
    let maker: ErrandMaker
}

/// Por dónde partir cuando no hay nada: un toque, y falta una sola respuesta.
private struct Starters: View {
    let title: String
    let choices: [ErrandMaker.Choice]
    let symbol: String
    let id: String
    let start: (ErrandMaker.Choice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).focusSectionTitle().accessibilityAddTraits(.isHeader)
            ChipFlow(spacing: 8) {
                ForEach(choices) { choice in
                    QuietChip(title: choice.label, symbol: choice.symbol ?? symbol, id: id) {
                        HapticManager.shared.tick()
                        start(choice)
                    }
                }
            }
        }
        .transition(.opacity)
    }
}

/// Un botón chico dentro de una tarjeta.
private struct Pill: View {
    let title: String
    let symbol: String
    let id: String
    let action: () -> Void

    var body: some View {
        Button {
            HapticManager.shared.tick()
            action()
        } label: { Label(title, systemImage: symbol).labelStyle(WholeLabel(isClose: true)).deskPill() }
            .buttonStyle(.plain)
            .accessibilityIdentifier(id)
    }
}

// MARK: - Dividir la cuenta

/// Cuánto fue, entre cuántos y la propina. Lo de cada uno está siempre a la vista, y cambia con cada toque.
struct SplitPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    var door: HelpDoor?
    @State private var bill = Split()
    /// Lo que va tecleando: «48000», «25,5».
    @State private var typed = ""
    /// El teclado de números está a la vista.
    @State private var isTyping = true
    @State private var draft: Draft?
    @ScaledMetric(relativeTo: .largeTitle) private var size = 44

    private var region: String { ErrandMaker.Known().region }
    private var change: Animation? { reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88) }

    var body: some View {
        let each = Handy.price(bill.each(region: region), region: region, code: bill.code)
        HelpFrame(title: Handy.Page.split.title) {
            // En un iPhone chico, con los números a la vista no queda alto para el resultado: va al lado de la cuenta.
            if isShort { HStack(alignment: .top, spacing: 12) { total; result(each) } } else { total }
            if isTyping, typeSize.isAccessibilitySize { keypad }
            VStack(alignment: .leading, spacing: 12) {
                people
                FocusDivider()
                tips
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .focusPanel()
            if !isShort, !staysBelow { result(each) }
        } bar: {
            if isTyping, !typeSize.isAccessibilitySize { keypad.transition(.opacity) }
            if staysBelow { result(each) }
            if bill.total > 0 {
                EvenButtons {
                    Button("Pagué yo") { draft = Draft(maker: Self.maker(each: each, known: store.errandKnown())) }
                        .buttonStyle(FocusPrimaryButtonStyle()).accessibilityHint("Anota quién te debe su parte").accessibilityIdentifier("split.paid")
                    ShareLink(item: bill.message(region: region)) {
                        Text("Compartir").font(.headline).foregroundStyle(Theme.Colors.textPrimary).padding(.vertical, 7).focusQuietPill(wide: true)
                    }
                    .buttonStyle(.focusPress).accessibilityHint("Manda cuánto le toca a cada uno").accessibilityIdentifier("split.share")
                }
                .transition(.opacity)
            }
        }
        .onAppear {
            guard case .split(let said?) = door, bill == Split() else { return }
            bill = said
            typed = said.total > 0 ? Self.digits(said.total) : ""
            // Ya dijo cuánto fue: lo que importa es lo de cada uno.
            isTyping = said.total == 0
        }
        .sheet(item: $draft) { draft in
            SentenceSheet(title: "¿Quién te debe?", action: "Anotar", tag: "split", maker: draft.maker, closing: "Queda en «Lo que te deben», \(each) cada uno, con el mensaje listo para pedirlo.") { maker in
                let names = (maker.answers["who"] ?? []).flatMap { Handy.names($0.said) }, now = NovaResponder.referenceNow
                store.changeHandy("Anoté lo que te deben") { book in
                    for name in names.reversed() { book.loans.insert(.init(who: Handy.title(Handy.yours(name)), what: "\(each) por la cuenta", isMine: false, at: now), at: 0) }
                }
            }
        }
    }

    private var isShort: Bool { UIScreen.main.bounds.height < 740 && !typeSize.isAccessibilitySize }
    /// Con la letra grande los números llenan la página: el resultado se queda abajo, sobre los botones.
    private var staysBelow: Bool { typeSize.isAccessibilitySize && bill.total > 0 }

    private func result(_ each: String) -> some View {
        let name = Text("Cada uno pone").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
        let price = Text(each).font(isShort || staysBelow ? .title.weight(.semibold) : .system(size: size, weight: .semibold)).monospacedDigit().contentTransition(reduceMotion ? .identity : .numericText())
            .foregroundStyle(bill.total > 0 ? Theme.Colors.focusAccent : Theme.Colors.textTertiary).lineLimit(1).minimumScaleFactor(0.5)
        return Group {
            if staysBelow { BesideOrAbove { name; price } } else {
                VStack(alignment: .leading, spacing: 2) {
                    name
                    price
                    if bill.tip > 0, bill.total > 0, !isShort {
                        Text("Con la propina son \(Handy.price(bill.whole, region: region, code: bill.code)) en total.").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: isShort || staysBelow ? .infinity : nil, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("split.each")
    }

    // MARK: Cuánto fue

    private var total: some View {
        Button { withAnimation(change) { isTyping.toggle() } } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("¿Cuánto fue?").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(shown).font(.title.weight(.semibold)).monospacedDigit().contentTransition(reduceMotion ? .identity : .numericText())
                        .foregroundStyle(bill.total > 0 ? Theme.Colors.textPrimary : Theme.Colors.textTertiary).lineLimit(1).minimumScaleFactor(0.6)
                    if !isTyping { Image(systemName: "pencil").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4).contentShape(Rectangle())
        }
        .buttonStyle(.focusPress)
        .accessibilityLabel("Cuánto fue").accessibilityValue(shown).accessibilityHint(isTyping ? "Esconde los números" : "Muestra los números para cambiarlo")
        .accessibilityIdentifier("split.total")
    }

    /// Con los centavos que va escribiendo, no antes.
    private var shown: String {
        let code = bill.code ?? Locale(identifier: "es_\(region)").currency?.identifier ?? "USD", cents = typed.split(separator: ",", omittingEmptySubsequences: false).dropFirst().first?.count ?? 0
        return bill.total.formatted(.currency(code: code).precision(.fractionLength(cents)).locale(Locale(identifier: "es_\(region)"))).replacingOccurrences(of: "\u{a0}", with: " ")
    }

    private static func digits(_ value: Double) -> String { value == value.rounded() ? String(Int(value)) : String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",") }

    private var keypad: some View {
        let last = bill.hasCents(region: region) ? "," : "000"
        return Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [last, "0", "<"]], id: \.self) { row in
                GridRow { ForEach(row, id: \.self) { key($0) } }
            }
        }
    }

    private func key(_ key: String) -> some View {
        Button { press(key) } label: {
            Group { if key == "<" { Image(systemName: "delete.left").font(.title3) } else { Text(key).font(.title3.weight(.medium)).monospacedDigit() } }
                .foregroundStyle(Theme.Colors.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(Theme.Colors.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.focusPress)
        .accessibilityLabel(key == "<" ? "Borrar el último" : key == "000" ? "Tres ceros" : key == "," ? "Coma" : key)
        .accessibilityIdentifier("split.key.\(key == "<" ? "back" : key)")
    }

    private func press(_ key: String) {
        HapticManager.shared.tick()
        var next = typed
        switch key {
        case "<": next = String(next.dropLast())
        case ",": if !next.contains(",") { next += next.isEmpty ? "0," : "," }
        default:
            // Una cuenta de millones cabe; nueve cifras son un dedo que se quedó pegado. Y dos centavos bastan.
            guard next.filter(\.isNumber).count + key.count <= 9, next.split(separator: ",").count < 2 || (next.split(separator: ",").last?.count ?? 0) < 2 else { return }
            next = next.isEmpty && Int(key) == 0 ? "" : next + key
        }
        typed = next
        withAnimation(change) { bill.total = Double(next.replacingOccurrences(of: ",", with: ".")) ?? 0 }
    }

    // MARK: Entre cuántos, y la propina

    private var people: some View {
        HStack(spacing: 4) {
            Text("Entre").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
            step("minus", by: -1, "Una persona menos", "split.less")
            Text("\(bill.people)").font(.title2.weight(.semibold)).monospacedDigit().contentTransition(reduceMotion ? .identity : .numericText(value: Double(bill.people)))
                .foregroundStyle(Theme.Colors.textPrimary).frame(minWidth: 38)
                .accessibilityLabel("\(bill.people) personas")
                .accessibilityIdentifier("split.people")
            step("plus", by: 1, "Una persona más", "split.more")
        }
    }

    private func step(_ symbol: String, by change: Int, _ name: String, _ id: String) -> some View {
        let next = bill.people + change, isOpen = (2...Split.most).contains(next)
        return Button {
            HapticManager.shared.tick()
            withAnimation(self.change) { bill.people = next }
        } label: {
            Image(systemName: symbol).font(.headline).foregroundStyle(Theme.Colors.focusAccent).frame(width: 36, height: 36)
                .background(Theme.Colors.focusAccentSoft, in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.focusPress).disabled(!isOpen).opacity(isOpen ? 1 : 0.4)
        .accessibilityLabel(name).accessibilityIdentifier(id)
    }

    private var tips: some View {
        let options = (Split.tips + [bill.tip]).reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }.sorted()
        return VStack(alignment: .leading, spacing: 8) {
            Text("Propina").font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { tip in
                    SceneChoice(name: tip == 0 ? "Sin" : "\(tip) %", isOn: bill.tip == tip) {
                        HapticManager.shared.tick()
                        withAnimation(change) { bill.tip = tip }
                    }
                    .accessibilityLabel(tip == 0 ? "Sin propina" : "\(tip) por ciento de propina")
                    .accessibilityIdentifier("split.tip")
                }
            }
        }
    }

    static func maker(each: String, known: ErrandMaker.Known) -> ErrandMaker {
        ErrandMaker("Me deben \(each)", [.init(id: "who", text: "¿Quiénes?", blank: "quiénes", mark: ":", choices: known.people, takesMany: true, isNeeded: true, own: "Otra persona", takesName: true)])
    }
}

// MARK: - ¿Cuándo nos vemos?

struct MeetPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft: Draft?
    /// Por qué no pudo proponer nada.
    @State private var problem: String?

    private static let whens: [(when: Meetup.When, name: String)] = [(.soon, "Estos días"), (.week, "Esta semana"), (.weekend, "El fin de semana"), (.nextWeek, "La próxima semana")]

    var body: some View {
        let meetings = store.handyBook.meetings, now = NovaResponder.referenceNow
        HelpFrame(title: Handy.Page.meet.title) {
            if meetings.isEmpty {
                HelpIntro(title: "Sin veinte mensajes", detail: "Busco tres horas en que puedes y te dejo el mensaje escrito. Cuando te contesten, tocas la que eligieron y queda en tu agenda.",
                          said: "Busca una hora para un café con Ana", feature: .meet)
            }
            if let problem { Text(problem).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("meet.problem") }
            if meetings.isEmpty { Starters(title: "¿Qué quieren hacer?", choices: Self.plans, symbol: "sparkles", id: "meet.start") { open(Self.maker(known: store.errandKnown()), with: $0) } }
            ForEach(meetings) { card($0, now: now) }
        } bar: {
            Button("Buscar una hora") { open(Self.maker(known: store.errandKnown())) }.buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("meet.add")
        }
        .sheet(item: $draft) { draft in
            SentenceSheet(title: "¿Cuándo nos vemos?", action: "Listo", tag: "meet", maker: draft.maker, closes: { offer($0) }) { maker in
                guard let who = maker.said("who"), let plan = maker.said("what") else { return }
                if store.propose(who, plan: plan, when: Self.when(maker)) == nil { problem = "No te queda un rato libre para eso en esos días. Prueba con otra semana." }
            }
        }
    }

    private func open(_ maker: ErrandMaker, with plan: ErrandMaker.Choice? = nil) {
        var maker = maker
        if let plan { maker.take(plan) }
        problem = nil
        draft = Draft(maker: maker)
    }

    /// Las horas, antes de guardarlas.
    private func offer(_ maker: ErrandMaker) -> String {
        guard let plan = maker.said("what") else { return "" }
        let asked = Self.when(maker)
        guard let (when, slots) = store.meetingTimes(plan, when: asked) else { return "No te queda un rato libre para eso en esos días. Toca cuándo, y elige otra semana." }
        return (when == asked ? "" : "\(asked == .week ? "Esta semana" : "Estos días") ya no te queda un rato para eso. ") + NotificationCopy.closed("Puedes \(Meetup.or(slots.map { Meetup.told($0) }))") + " Te dejo el mensaje escrito para que se lo mandes."
    }

    private func card(_ meeting: HandyBook.Meeting, now: Date) -> some View {
        let slots = meeting.slots.filter { $0 > now }, title = Meetup.title(meeting.plan, with: meeting.who)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    Text(slots.isEmpty ? "Esas horas ya pasaron." : slots.count == 1 ? "Si le acomoda, tócala y la agendo." : "Toca la que elija y la agendo.").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("meet.card")
                Menu {
                    Button("Ya no nos vamos a ver", systemImage: "trash", role: .destructive) { store.changeHandy("Quité \(Handy.lower(title))") { book in book.meetings.removeAll { $0.id == meeting.id } } }
                } label: { MoreMark() }
                    .padding(.trailing, -12).padding(.top, -10)
                    .accessibilityLabel("Opciones de \(title)")
                    .accessibilityIdentifier("meet.more")
            }
            if !slots.isEmpty {
                // Una al lado de la otra, como los días de un calendario; con letra grande, una bajo la otra.
                let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                row { ForEach(slots, id: \.self) { slot in self.slot(slot, of: meeting) } }
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(slots, id: \.self) { slot in
                    if let clash = store.clash(at: slot, plan: meeting.plan) {
                        Text("\(Handy.title(Meetup.told(slot))) ahora tienes «\(clash.title)».").font(.footnote).foregroundStyle(Theme.Colors.warning).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            ChipFlow(spacing: 8) {
                if !slots.isEmpty {
                    Pill(title: "Enviar a \(Handy.inside(meeting.who))", symbol: store.writingMeans.symbol, id: "meet.send") {
                        ReachDesk.shared.ask = ReachAsk(who: meeting.who, means: store.writingMeans, text: Meetup.message(to: meeting.who, plan: meeting.plan, slots: slots))
                    }
                }
                Pill(title: "Otras horas", symbol: "arrow.clockwise", id: "meet.others") {
                    problem = store.moreSlots(for: meeting) ? nil : "No encontré otro rato libre para eso en las próximas dos semanas."
                }
            }
        }
        .padding(16)
        .focusPanel()
        .transition(.opacity)
    }

    /// «Jue 7», y su hora.
    private func slot(_ slot: Date, of meeting: HandyBook.Meeting) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            HapticManager.shared.success()
            store.agree(meeting, on: slot)
        } label: {
            VStack(spacing: 2) {
                Text("\(Handy.title(String(Meetup.weekday(slot).prefix(3)))) \(Calendar.current.component(.day, from: slot))").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                Text(NotificationCopy.clock(slot)).font(.footnote.monospacedDigit()).foregroundStyle(Theme.Colors.focusAccent)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.vertical, 11).padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.Colors.surface, in: shape)
            .overlay(shape.strokeBorder(Theme.Colors.focusAccent.opacity(0.35), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(TilePress())
        .accessibilityLabel("Agendar \(Meetup.told(slot))")
        .accessibilityIdentifier("meet.slot")
    }

    private static func when(_ maker: ErrandMaker) -> Meetup.When { maker.answers["when"]?.first.flatMap { chosen in whens.first { $0.name == chosen.label }?.when } ?? .soon }

    private static let plans: [ErrandMaker.Choice] = [
        .init("Tomar un café", symbol: "cup.and.saucer"), .init("Almorzar", symbol: "fork.knife"), .init("Cenar", symbol: "moon.stars"), .init("Reunirnos", "reunirme", symbol: "person.2"),
        .init("Hablar por teléfono", symbol: "phone"), .init("Ir al cine", symbol: "ticket"),
    ]

    static func maker(known: ErrandMaker.Known) -> ErrandMaker {
        ErrandMaker("Quiero", [
            .init(id: "what", text: "¿Qué quieren hacer?", blank: "qué", choices: plans, isNeeded: true, own: "Otra cosa"),
            .init(id: "who", text: "¿Con quién?", blank: "quién", lead: "con", choices: known.people, isNeeded: true, own: "Otra persona", takesName: true),
            .init(id: "when", text: "¿Para cuándo?", blank: "cuándo", choices: whens.map { .init($0.name) }, isNeeded: true),
        ])
    }
}

// MARK: - Cuando vea a…

struct MentionsPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @State private var draft: Draft?

    var body: some View {
        let people = store.handyBook.mentioned, now = NovaResponder.referenceNow
        HelpFrame(title: Handy.Page.mentions.title) {
            if people.isEmpty {
                HelpIntro(title: "Lo que siempre se olvida", detail: "Anota qué quieres decirle, pedirle o devolverle a alguien. Te lo recuerdo justo antes de verse.", said: "Cuando vea a Ana, recuérdame devolverle el libro", feature: .mentions)
                let next = store.peopleAhead(now: now), known = store.errandKnown(), who = next.isEmpty ? known.people : next
                if !who.isEmpty {
                    Starters(title: next.isEmpty ? "¿A quién ves seguido?" : "A quién verás pronto", choices: who, symbol: "person", id: "mentions.start") { open(with: $0) }
                }
            }
            ForEach(people, id: \.self) { person($0, now: now) }
        } bar: {
            Button("Anotar algo") { open() }.buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("mentions.add")
        }
        .sheet(item: $draft) { draft in
            SentenceSheet(title: "¿Qué no se te puede olvidar?", action: "Anotar", tag: "mention", maker: draft.maker, closes: { when($0) }) { maker in
                guard let who = maker.said("who"), let what = maker.said("of") else { return }
                let name = Handy.title(Handy.yours(who))
                store.changeHandy("Anoté qué tienes con \(Handy.inside(name))") { $0.mentions.insert(.init(who: name, what: Handy.title(Handy.yours(what)), at: NovaResponder.referenceNow), at: 0) }
            }
        }
    }

    private func open(with who: ErrandMaker.Choice? = nil) {
        var maker = Self.maker(known: store.errandKnown(), ahead: store.peopleAhead(), loans: store.handyBook.loans)
        if let who { maker.take(who) }
        draft = Draft(maker: maker)
    }

    /// Cuándo se lo va a recordar.
    private func when(_ maker: ErrandMaker) -> String {
        guard let who = maker.said("who") else { return "" }
        let name = Handy.title(Handy.yours(who))
        return store.meeting(with: name).map { NotificationCopy.closed("Te lo recuerdo en el aviso de «\($0.title)», \(store.moment(of: $0))") } ?? "Cuando agendes algo con \(Handy.inside(name)), te lo recuerdo en ese aviso."
    }

    private func person(_ who: String, now: Date) -> some View {
        let all = store.handyBook.mentions.filter { Handy.isSame($0.who, who) }, next = store.meeting(with: who, now: now)
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(who).focusSectionTitle().accessibilityAddTraits(.isHeader)
                Text(next.map { "«\($0.title)», \(store.moment(of: $0, now: now))" } ?? "Todavía no tienes nada agendado con \(Handy.inside(who)).").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("mentions.next")
            }
            VStack(spacing: 0) {
                ForEach(all) { mention in
                    if mention.id != all.first?.id { FocusDivider.row(54) }
                    HStack(spacing: 2) {
                        Button {
                            HapticManager.shared.success()
                            store.changeHandy("Listo: \(Handy.lower(mention.what))") { book in book.mentions.removeAll { $0.id == mention.id } }
                        } label: {
                            Image(systemName: "circle").font(.title2.weight(.light)).foregroundStyle(Theme.Colors.textSecondary).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.focusPress)
                        .accessibilityLabel("Listo: \(mention.what)")
                        .accessibilityIdentifier("mentions.done")
                        Text(mention.what).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("mentions.row")
                    }
                    .padding(.leading, 6).padding(.trailing, 16).padding(.vertical, 4)
                }
            }
            .focusPanel()
        }
        .transition(.opacity)
    }

    /// Lo que se ofrece depende de la persona: lo que le debe, o lo que le debe a ella, va primero.
    static func maker(known: ErrandMaker.Known, ahead: [ErrandMaker.Choice], loans: [HandyBook.Loan]) -> ErrandMaker {
        let people = (ahead + known.people).reduce(into: [ErrandMaker.Choice]()) { all, person in if !all.contains(where: { Handy.isSame($0.label, person.label) }) { all.append(person) } }.prefix(6)
        let usual: [ErrandMaker.Choice] = [.init("Preguntarle cómo le fue", symbol: "questionmark.bubble"), .init("Darle las gracias", symbol: "hands.clap"), .init("Contarle la noticia", symbol: "megaphone")]
        let kinds = Dictionary(people.map { person in
            (person.label, loans.filter { Handy.isSame($0.who, person.label) }.prefix(3).map { loan in
                ErrandMaker.Choice("\(loan.isMine ? "Devolverle" : "Pedirle") \(Handy.isMoney(loan.what.components(separatedBy: " por ").first ?? "") ? loan.what : Handy.theirs(loan.what))", symbol: "arrow.left.arrow.right", note: loan.isMine ? "Se lo debes" : "Te lo debe")
            } + usual)
        }) { first, _ in first }
        return ErrandMaker("Cuando vea a", [
            .init(id: "who", text: "¿A quién?", blank: "quién", choices: Array(people), isNeeded: true, own: "Otra persona", takesName: true),
            .init(id: "of", text: "¿Qué no se te puede olvidar?", blank: "qué", mark: ",", choices: usual, isNeeded: true, own: "Otra cosa"),
        ], kinds: kinds)
    }
}

// MARK: - Qué llevar

struct KitsPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @State private var draft: Draft?

    var body: some View {
        let kits = store.handyBook.kits, now = NovaResponder.referenceNow
        HelpFrame(title: Handy.Page.kits.title) {
            if kits.isEmpty {
                HelpIntro(title: "Sal con todo", detail: "Dime una vez qué llevas a cada cosa. Te lo digo una hora antes, con tiempo para juntarlo, y también lo ves en tu agenda.", said: "Para natación siempre llevo toalla y lentes", feature: .kits)
            } else {
                VStack(spacing: 0) {
                    ForEach(kits) { kit in
                        if kit.id != kits.first?.id { FocusDivider.row(16) }
                        row(kit, now: now)
                    }
                }
                .focusPanel()
            }
            if kits.count < 3 {
                let next = store.whatIsAhead(now: now)
                Starters(title: !kits.isEmpty ? "¿Algo más?" : next.isEmpty ? "¿Para qué?" : "Lo que viene en tu agenda", choices: next.isEmpty ? Self.usual(beside: kits) : next, symbol: "bag", id: "kits.start") { open($0) }
            }
        } bar: {
            Button("Anotar qué llevo") { open() }.buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("kits.add")
        }
        .sheet(item: $draft) { draft in
            SentenceSheet(title: "¿Qué llevas?", action: "Guardar", tag: "kit", maker: draft.maker, closes: { when($0) }) { maker in
                guard let what = maker.said("what"), let things = maker.answers["of"] else { return }
                let name = Handy.title(Handy.yours(what))
                store.changeHandy("Anoté qué llevas a \(Handy.lower(name))") { book in
                    // La frase muestra todo lo que lleva: queda así, también sin lo que sacó.
                    book.kits.removeAll { Handy.isSame($0.what, name) }
                    book.pack(name, things.flatMap { Handy.names($0.said) }.map(Handy.yours), at: NovaResponder.referenceNow)
                }
            }
        }
    }

    private func open(_ what: ErrandMaker.Choice? = nil) {
        var maker = Self.maker(kits: store.handyBook.kits, ahead: store.whatIsAhead())
        if let what {
            maker.take(what)
            // Lo que ya llevaba queda puesto: se saca tocándolo.
            for thing in store.handyBook.kits.first(where: { Handy.isSame($0.what, what.label) })?.things ?? [] { maker.take(Self.thing(thing)) }
        }
        draft = Draft(maker: maker)
    }

    private func when(_ maker: ErrandMaker) -> String {
        guard let what = maker.said("what") else { return "" }
        return store.packingPromise(what)
    }

    private func row(_ kit: HandyBook.Kit, now: Date) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(kit.what).font(.subheadline.weight(.semibold))
                Text(Handy.title(Handy.and(kit.things.map(Handy.lower)))).font(.subheadline)
                Text(store.coming(kit.what, now: now).map { "La próxima es \(store.moment(of: $0, now: now))" } ?? "Te lo digo cuando lo tengas en tu agenda").font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
            .foregroundStyle(Theme.Colors.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("kits.row")
            Menu {
                Button("Cambiar qué llevo", systemImage: "pencil") { open(.init(kit.what, Handy.lower(kit.what))) }
                Button("Quitar", systemImage: "trash", role: .destructive) { store.changeHandy("Quité qué llevas a \(Handy.lower(kit.what))") { book in book.kits.removeAll { $0.id == kit.id } } }
            } label: { MoreMark() }
                .accessibilityLabel("Opciones de \(Handy.lower(kit.what))")
                .accessibilityIdentifier("kits.more")
        }
        .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 10)
    }

    private static func usual(beside kits: [HandyBook.Kit]) -> [ErrandMaker.Choice] { Packing.usual.filter { name in !kits.contains { Handy.isSame($0.what, name) } }.map { .init($0) } }
    private static func thing(_ name: String) -> ErrandMaker.Choice { .init(Handy.title(name), Handy.lower(name)) }

    static func maker(kits: [HandyBook.Kit], ahead: [ErrandMaker.Choice]) -> ErrandMaker {
        let what = Array((ahead + usual(beside: kits)).reduce(into: [ErrandMaker.Choice]()) { all, one in if !all.contains(where: { Handy.isSame($0.label, one.label) }) { all.append(one) } }.prefix(7))
        /// Lo suyo primero, y después lo que suele ir con eso.
        func things(_ name: String) -> [ErrandMaker.Choice] {
            let own = kits.first { Handy.isSame($0.what, name) }?.things ?? []
            return (own + Packing.suggestions(for: name).filter { thing in !own.contains { Handy.isSame($0, thing) } }).map(thing)
        }
        return ErrandMaker("Para", [
            .init(id: "what", text: "¿Para qué?", blank: "qué", choices: what, isNeeded: true, own: "Otra cosa"),
            .init(id: "of", text: "¿Qué llevas?", blank: "qué cosas", lead: "llevo", choices: Packing.suggestions(for: "").map(thing), takesMany: true, isNeeded: true, own: "Otra cosa"),
        ], kinds: Dictionary((what.map(\.label) + kits.map(\.what)).map { ($0, things($0)) }) { first, _ in first })
    }
}

// MARK: - Lo que vence

struct ExpiriesPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Draft?
    @State private var sent = false
    /// Qué papeles pide: lo busca un encargo.
    @State private var errand: ErrandDraft?
    /// Lo que no se pudo guardar.
    @State private var problem: String?

    var body: some View {
        let all = store.handyBook.expiries.sorted { $0.day < $1.day }, now = NovaResponder.referenceNow
        HelpFrame(title: Handy.Page.expiries.title) {
            if all.isEmpty {
                HelpIntro(title: "Que no te pille vencido", detail: "Dime cuándo vence y te aviso con el tiempo que hace falta: el pasaporte, dos meses antes; un cupón, cinco días.", said: "Mi pasaporte vence en marzo", feature: .expiries)
            }
            if let problem { Text(problem).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary).fixedSize(horizontal: false, vertical: true) }
            ForEach(all) { card($0, now: now) }
            if all.count < 3 {
                let start = Self.usual.filter { choice in !all.contains { Handy.isSame($0.what, choice.label) } }
                Starters(title: all.isEmpty ? "Lo que más se vence" : "¿Algo más?", choices: start, symbol: "calendar", id: "expiries.start") { open($0) }
            }
        } bar: {
            Button("Anotar algo que vence") { open() }.buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("expiries.add")
        }
        .sheet(item: $draft) { draft in
            SentenceSheet(title: "¿Cuándo vence?", action: "Avísame", tag: "expiry", maker: draft.maker, closes: { when($0) }) { maker in
                guard let what = maker.said("what"), let day = maker.answers["day"]?.first?.day else { return }
                problem = store.keepExpiry(what, day: day) == nil ? "No me queda espacio en este iPhone para anotarlo." : nil
            }
        }
        .sheet(item: $errand, onDismiss: {
            guard sent else { return }
            sent = false
            dismiss()
            nav.openErrands()
        }) { draft in
            ErrandSheet(draft: draft) { text in
                if store.takeErrand(text) == nil { toast.show(.warning("No pude anotar el encargo. Inténtalo otra vez.")) } else { sent = true }
            }
        }
    }

    private func open(_ what: ErrandMaker.Choice? = nil) {
        var maker = Self.maker()
        if let what { maker.take(what) }
        draft = Draft(maker: maker)
    }

    private func when(_ maker: ErrandMaker) -> String {
        guard let what = maker.said("what"), let day = maker.answers["day"]?.first?.day else { return "" }
        let now = NovaResponder.referenceNow
        guard let alert = Expiring.alert(for: what, day: day, now: now, calendar: .current) else { return "" }
        return NotificationCopy.closed("Te aviso \(Self.day(alert, now: now)) \(NotificationCopy.atClock(alert))") + " Queda en tu agenda."
    }

    /// «mañana», «el jueves» o «el 11 de enero».
    static func day(_ date: Date, now: Date) -> String {
        let calendar = Calendar.current, days = calendar.days(from: now, to: date)
        return (0...6).contains(days) ? FocusStarterPlanner.dayName(date, now: now, calendar: calendar) : Expiring.date(date, now: now)
    }

    private func card(_ expiry: HandyBook.Expiry, now: Date) -> some View {
        let left = Expiring.left(expiry.day, now: now), isOver = expiry.day < Calendar.current.startOfDay(for: now), days = Calendar.current.days(from: now, to: expiry.day)
        let done = Expiring.done(expiry.what), alert = store.reminder(of: expiry)?.startTime, papers = store.canAskFocus ? Self.paperwork(expiry.what) : nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(expiry.what).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    Text("\(Handy.isMany(expiry.what) ? "Vencen" : isOver ? "Venció" : "Vence") \(Expiring.date(expiry.day, isMonth: expiry.isMonth == true, now: now))").font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                    Text([isOver || days < 2 ? Handy.title(left.replacingOccurrences(of: "venció ", with: "").replacingOccurrences(of: "vence ", with: "")) : Handy.title(left),
                          alert.map { $0 > now ? "te aviso \(Self.day($0, now: now))" : nil } ?? nil].compactMap { $0 }.joined(separator: ", "))
                        .font(.caption).foregroundStyle(days < 8 ? Theme.Colors.warning : Theme.Colors.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("expiries.row")
                Menu {
                    Button("Cambiar la fecha", systemImage: "calendar") { renew(expiry) }
                    Button("Quitar", systemImage: "trash", role: .destructive) { store.dropExpiry(expiry) }
                } label: { MoreMark() }
                    .padding(.trailing, -12).padding(.top, -10)
                    .accessibilityLabel("Opciones de \(Handy.inside(expiry.what))")
                    .accessibilityIdentifier("expiries.more")
            }
            ChipFlow(spacing: 8) {
                Pill(title: done.title, symbol: "checkmark", id: "expiries.done") { if done.again { renew(expiry) } else { store.dropExpiry(expiry) } }
                if let papers {
                    Pill(title: "Qué me piden", symbol: "doc.text.magnifyingglass", id: "expiries.papers") {
                        guard Errands.hasRoom(store.errands) else { return toast.show(.warning("Ya tienes \(Errands.limit) encargos. Quita uno para dejarme otro.")) }
                        errand = ErrandDraft(start: ErrandStart(idea: .paperwork, title: "Un trámite", first: papers))
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 9)
        .focusPanel()
        .transition(.opacity)
    }

    /// Lo mismo, con otra fecha.
    private func renew(_ expiry: HandyBook.Expiry) { open(.init(expiry.what, Handy.inside(expiry.what))) }

    /// El trámite que lo renueva, si Focus sabe buscarlo.
    private static func paperwork(_ what: String) -> String? {
        let text = AboutMe.fold(what)
        if text.contains("pasaporte") { return "Renovar el pasaporte" }
        if text.contains("licencia"), !text.contains("medica") { return "Renovar la licencia" }
        if ["carnet", "cedula", "dni", "identificacion"].contains(where: text.contains) { return "Renovar mi identificación" }
        return nil
    }

    private static let usual: [ErrandMaker.Choice] = [
        .init("El pasaporte", symbol: "person.text.rectangle"), .init("El carnet", symbol: "person.crop.rectangle"), .init("La licencia", symbol: "car"), .init("El seguro del auto", symbol: "shield"),
        .init("Un cupón", "el cupón", symbol: "ticket"), .init("Una garantía", "la garantía", symbol: "checkmark.seal"), .init("La leche", symbol: "refrigerator"),
    ]

    static func maker() -> ErrandMaker {
        ErrandMaker("Avísame de", [
            .init(id: "what", text: "¿Qué vence?", blank: "qué", choices: usual, isNeeded: true, own: "Otra cosa"),
            .init(id: "day", text: "¿Qué día vence?", blank: "qué día", mark: ":", lead: "vence", choices: [], isNeeded: true, asksDay: true),
        ])
    }
}
