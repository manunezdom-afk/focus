import SwiftUI

/// La lista del súper, por pasillo y con lo frío al final. Se dicta entera de una vez, y se tacha con el carro en la mano.
struct ShoppingPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var saying = Saying()

    private static let short = 7
    private static let starters = ["Leche", "Pan", "Huevos", "Fruta", "Tomates", "Arroz", "Pollo", "Café", "Papel higiénico"]
    private var change: Animation? { reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88) }

    var body: some View {
        let book = store.handyBook, taken = book.items.filter(\.isTaken), usual = book.usual()
        HelpFrame(title: Handy.Page.shopping.title) {
            if book.items.isEmpty {
                HelpIntro(title: "¿Qué falta?", detail: "Dímelo todo junto y lo ordeno por pasillo, con lo frío al final.", said: "Agrega leche, pan y dos kilos de tomates a las compras", feature: .shopping)
            }
            // Una lista corta cabe en una tarjeta, con su pasillo debajo de cada cosa; una larga se lee por grupos.
            let aisles = book.aisles, left = aisles.flatMap(\.items)
            if left.count <= Self.short { if !left.isEmpty { card(left, tellsAisle: true) } } else {
                ForEach(aisles, id: \.aisle) { group in aisle(group.aisle, group.items) }
            }
            if book.items.isEmpty || !usual.isEmpty {
                suggestions(usual.isEmpty ? "Para empezar" : "Lo de siempre", usual.isEmpty ? Self.starters : usual)
            }
            if !taken.isEmpty { cart(taken, isAll: book.aisles.isEmpty) }
        } bar: {
            SayField(saying, placeholder: "Agrega: leche, pan…", label: "Qué falta comprar", identifier: "shopping.field", returnKey: .next, staysOpen: true)
        }
        .toolbar {
            if !book.items.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ShareLink(item: Self.text(book)) { Label("Compartir la lista", systemImage: "square.and.arrow.up") }
                        Button("Vaciar la lista", systemImage: "trash", role: .destructive) { store.changeHandy("Vacié tu lista de compras") { $0.items = [] } }
                    } label: { Image(systemName: "ellipsis") }
                        .accessibilityLabel("Opciones de la lista").accessibilityIdentifier("shopping.more")
                }
            }
        }
        .onAppear {
            saying.limit = 600
            // Con «siguiente» se sigue anotando: «leche», «pan», «huevos», sin volver a abrir el teclado.
            saying.onSend = { said in
                saying.empty()
                add(said)
            }
        }
    }

    private func add(_ said: String) {
        let items = ShoppingWords.items(in: HandyAsk(said).flatMap { if case .buy(let only) = $0 { return only } else { return nil } } ?? said)
        guard !items.isEmpty else { return }
        HapticManager.shared.success()
        withAnimation(change) { _ = store.changeHandy(items.count > 1 ? "Agregué \(items.count) cosas" : nil) { $0.add(items, at: NovaResponder.referenceNow) } }
    }

    private func aisle(_ aisle: Aisle, _ items: [HandyBook.Item]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(aisle.name).focusSectionTitle().accessibilityAddTraits(.isHeader)
            card(items)
        }
        .transition(reduceMotion ? .opacity : .page(from: .scale(scale: 0.97)))
    }

    private func card(_ items: [HandyBook.Item], tellsAisle: Bool = false) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                if item.id != items.first?.id { FocusDivider.row(52) }
                row(item, tellsAisle: tellsAisle)
            }
        }
        .focusPanel()
    }

    private func row(_ item: HandyBook.Item, tellsAisle: Bool) -> some View {
        Button { take(item, !item.isTaken) } label: {
            HStack(spacing: 12) {
                ChoiceMark(isOn: item.isTaken)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name).font(.body).foregroundStyle(item.isTaken ? Theme.Colors.textSecondary : Theme.Colors.textPrimary).strikethrough(item.isTaken)
                    if tellsAisle { Text(item.aisle.name).font(.caption).foregroundStyle(Theme.Colors.textSecondary) }
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                if let amount = item.amount { Text(amount).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14).padding(.vertical, 9).frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { Button("Quitar de la lista", systemImage: "trash", role: .destructive) { store.changeHandy("Saqué \(Handy.list([item.name]))") { book in book.items.removeAll { $0.id == item.id } } } }
        .accessibilityLabel([item.name, item.amount].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(item.isTaken ? .isSelected : [])
        .accessibilityHint(item.isTaken ? "Lo devuelve a la lista" : "Lo pone en el carro")
        .accessibilityIdentifier(item.isTaken ? "shopping.taken" : "shopping.item")
    }

    private func take(_ item: HandyBook.Item, _ isTaken: Bool) {
        isTaken ? HapticManager.shared.success() : HapticManager.shared.tick()
        withAnimation(change) { _ = store.changeHandy { book in if let index = book.items.firstIndex(where: { $0.id == item.id }) { book.items[index].isTaken = isTaken } } }
    }

    /// Lo que ya está en el carro, y terminar. Aparece recién cuando hay algo que cerrar.
    private func cart(_ items: [HandyBook.Item], isAll: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("En el carro").focusSectionTitle().accessibilityAddTraits(.isHeader)
            card(items)
            Button {
                HapticManager.shared.success()
                withAnimation(change) { store.finishShopping() }
            } label: {
                Text(isAll ? "Listo, tengo todo" : "Terminé la compra").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent).focusTapTarget()
            }
            .buttonStyle(.plain).frame(maxWidth: .infinity)
            .accessibilityIdentifier("shopping.done")
        }
        .transition(.opacity)
    }

    private func suggestions(_ title: String, _ names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).focusSectionTitle().accessibilityAddTraits(.isHeader)
            ChipFlow(spacing: 8) {
                ForEach(names, id: \.self) { name in
                    QuietChip(title: name, symbol: "plus", id: "shopping.suggest") {
                        HapticManager.shared.tick()
                        withAnimation(change) { _ = store.changeHandy { $0.add([(name, nil)], at: NovaResponder.referenceNow) } }
                    }
                }
            }
        }
        .transition(.opacity)
    }

    /// Para mandársela a quien va al súper.
    static func text(_ book: HandyBook) -> String {
        "Compras\n" + book.aisles.map { group in "\n\(group.aisle.name)\n" + group.items.map { item in "• \(item.name)\(item.amount.map { " (\($0))" } ?? "")" }.joined(separator: "\n") }.joined(separator: "\n")
    }
}
