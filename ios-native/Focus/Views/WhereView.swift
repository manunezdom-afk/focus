import SwiftUI

/// «¿A cuál vas?»: hay varios con ese nombre, queda lejos, o solo la persona sabe dónde queda. Se elige con un toque y se abre el camino;
/// la próxima vez ya no pregunta.
struct WhereView: View {
    enum Answer: Equatable {
        case place(PlaceFinder.Found)
        /// La casa o el trabajo que ya tiene guardados en Waze.
        case wazeOwn
        /// Que lo busque esa app.
        case words(String)
    }

    let question: WhereQuestion
    let onAnswer: (Answer) -> Void

    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @StateObject private var finder = PlaceFinder()
    @State private var query: String
    /// Ya escribió: lo que había encontrado el mapa deja de servir.
    @State private var hasTyped = false
    @State private var height = PresentationDetent.medium
    @FocusState private var isWriting: Bool

    private var place: Destination { question.ask.place }
    /// Todavía no dijo a dónde: «Ir a un lugar ahora».
    private var isOpen: Bool { place.name.isEmpty }
    /// «La oficina», «casa de Ana»: queda en «Tus lugares».
    private var isTheirs: Bool { !isOpen && question.ask.event == nil && !LeaveTime.isOnTheMap(place.name) && !LeaveTime.isAnyNearby(place.name) }

    init(question: WhereQuestion, onAnswer: @escaping (Answer) -> Void) {
        (self.question, self.onAnswer) = (question, onAnswer)
        // «Casa de Ana» no está en el mapa: aparecerían las de otros.
        let name = question.ask.place.name, isSearched = question.ask.event == nil && (LeaveTime.isOnTheMap(name) || LeaveTime.isAnyNearby(name))
        // «El Jumbo» queda como lo llama el mapa: «Jumbo».
        _query = State(initialValue: isSearched ? question.found.first { PlaceGuess.isSameName($0.name, name) }?.name ?? name : "")
    }

    private var heading: String {
        if isOpen { return "¿A dónde vas?" }
        if let event = question.ask.event { return "¿Dónde es «\(event.title)»?" }
        if isTheirs { return "¿Dónde queda \(PlaceName.the(PlaceName.display(place.name)))?" }
        return question.found.count == 1 ? "¿Es este?" : question.found.isEmpty ? "¿Dónde queda?" : "¿A cuál vas?"
    }

    private var found: [PlaceFinder.Found] {
        if !hasTyped, !question.found.isEmpty { return question.found }
        if case .results(let found) = finder.state { return found }
        return []
    }

    var body: some View {
        NavigationStack {
            FocusList {
                Section {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.Colors.textSecondary).accessibilityHidden(true)
                        TextField("Dirección o nombre del lugar", text: $query)
                            .focused($isWriting)
                            .submitLabel(.search)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("where.query")
                        if finder.state == .searching { ProgressView() }
                    }
                    .frame(minHeight: 44)
                    if question.app == .waze, isTheirs, RouteApp.wazeOwn(place.name) != nil {
                        Button { answer(.wazeOwn) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Usar \(PlaceName.key(place.name) == "casa" ? "tu casa" : "tu trabajo") de Waze").foregroundStyle(Theme.Colors.focusAccent)
                                Text("Si ya lo guardaste allá").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                            }
                            .row()
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("where.waze")
                    }
                }
                places
                if !hasTyped, isOpen { mine }
                if question.app.canSearch, !words.isEmpty, finder.state != .searching {
                    Section {
                        Button { answer(.words(words)) } label: {
                            Text("Buscar «\(words)» en \(question.app.name)").foregroundStyle(Theme.Colors.focusAccent).row()
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("where.app")
                    } footer: { if !found.isEmpty, let kept { Text(kept) } }
                } else if let kept, isTheirs || !found.isEmpty {
                    Section { Text(kept).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).listRowBackground(Color.clear).listRowSeparator(.hidden) }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .background { Theme.Colors.background.ignoresSafeArea() }
            .tint(Theme.Colors.focusAccent)
            .focusSheetTitle(heading)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() }.accessibilityIdentifier("where.cancel") }
            }
        }
        .focusPartialSheet(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .onChange(of: query) { _, text in
            hasTyped = true
            finder.search(text)
        }
        .task {
            finder.city = store.aboutMe.home
            // «No es ahí»: el mapa muestra los demás.
            if question.found.isEmpty, !query.isEmpty { finder.search(query) }
            // Con la lista a la vista no hace falta el teclado.
            if query.isEmpty, !isOpen || usual.isEmpty {
                try? await Task.sleep(for: .milliseconds(450))
                isWriting = true
            }
        }
    }

    private var words: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Qué queda guardado. «La farmacia» es otra cada vez, y a donde va solo ahora no hay nada que recordar.
    private var kept: String? {
        if let event = question.ask.event { return event.effectiveSource == .local ? "Queda anotado en «\(event.title)»." : nil }
        if isOpen || LeaveTime.isAnyNearby(place.name) { return nil }
        return isTheirs ? "Queda en «Tus lugares», solo en este iPhone. La próxima vez voy directo." : "Queda guardado en este iPhone. La próxima vez voy directo."
    }

    @ViewBuilder private var places: some View {
        if !found.isEmpty {
            Section {
                ForEach(Array(found.enumerated()), id: \.element.id) { index, item in
                    Button { answer(.place(item)) } label: { PlaceRow(name: item.name, address: item.address, away: HomeCity.shared.lastKnown.map(item.distance)) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Abre el camino en \(question.app.name)")
                        .accessibilityIdentifier("where.result.\(index)")
                }
            }
        } else if finder.state == .nothing || finder.state == .offline {
            Section {
                Text(finder.state == .nothing ? "No lo encontré en el mapa. Prueba con la calle y el número, o con la ciudad." : "No pude buscar ahora. Revisa tu conexión y prueba otra vez.")
                    .foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("where.nothing")
            }
        }
    }

    /// «Casa», «Trabajo» y los últimos que eligió: a un toque.
    private var usual: [PlaceFinder.Found] {
        let saved = store.placeBook.places.map { PlaceFinder.Found(name: $0.name, address: $0.address, latitude: $0.latitude, longitude: $0.longitude) }
        let chosen = (store.placeBook.known ?? []).reversed().map { PlaceFinder.Found(name: $0.shortName, address: $0.address, latitude: $0.latitude, longitude: $0.longitude) }
        // El mismo lugar puede estar con dos nombres: «Jumbo» y el que quedó escrito en una actividad.
        return Array((saved + chosen).reduce(into: [PlaceFinder.Found]()) { kept, next in
            if !kept.contains(where: { $0.latitude == next.latitude && $0.longitude == next.longitude }) { kept.append(next) }
        }.prefix(saved.count + 5))
    }

    @ViewBuilder private var mine: some View {
        if !usual.isEmpty {
            Section("Tus lugares") {
                ForEach(Array(usual.enumerated()), id: \.offset) { index, place in
                    Button { answer(.place(place)) } label: { PlaceRow(name: place.name, address: place.address, away: nil) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("where.mine.\(index)")
                }
            }
        }
    }

    private func answer(_ answer: Answer) {
        HapticManager.shared.tick()
        isWriting = false
        finder.stop()
        dismiss()
        onAnswer(answer)
    }
}

/// El lugar de una actividad. Mientras se escribe, el mapa propone cuál es: elegirlo deja el camino listo, sin preguntas al salir.
struct PlaceField: View {
    @Binding var text: String
    /// El último de los propuestos: el formulario los sube, que si no quedan detrás del teclado (`showsSuggestions`).
    @Binding var last: UUID?
    @EnvironmentObject private var store: FocusDataStore
    @StateObject private var finder = PlaceFinder()
    @FocusState private var isWriting: Bool
    /// Lo que quedó escrito al elegir: no se vuelve a buscar.
    @State private var chosen: String?

    var body: some View {
        TextField("Ubicación o link (opcional)", text: $text)
            .focused($isWriting)
            .accessibilityIdentifier("event.location")
            .onChange(of: text) { _, now in
                let isLink = now.contains("://") || now.lowercased().hasPrefix("www.")
                finder.city = store.aboutMe.home
                // «La oficina» y «casa de Ana» no están en el mapa: aparecerían las de otros.
                finder.search(isWriting && now != chosen && !isLink && LeaveTime.isOnTheMap(now) ? now : "")
            }
            .onChange(of: finder.state) { _, state in
                if case .results(let found) = state { last = found.prefix(3).last?.id } else { last = nil }
            }
        // Siguen ahí al bajar el formulario, que cierra el teclado.
        if text != chosen, case .results(let found) = finder.state {
            ForEach(Array(found.prefix(3).enumerated()), id: \.element.id) { index, item in
                Button { choose(item) } label: { PlaceRow(name: item.name, address: item.address, away: HomeCity.shared.lastKnown.map(item.distance)) }
                    .buttonStyle(.plain)
                    .accessibilityHint("Lo pone como el lugar")
                    .accessibilityIdentifier("event.location.result.\(index)")
            }
        }
    }

    private func choose(_ item: PlaceFinder.Found) {
        HapticManager.shared.tick()
        chosen = item.label
        text = item.label
        store.keep(item)
        finder.stop()
        isWriting = false
    }
}

/// Un lugar que encontró el mapa: cómo se llama, dónde queda y a cuánto.
struct PlaceRow: View {
    let name: String
    let address: String?
    let away: Double?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).foregroundStyle(Theme.Colors.textPrimary)
                if let address, address != name { Text(address).font(.footnote).foregroundStyle(Theme.Colors.textSecondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let away { Text(PlaceFinder.Found.away(away)).font(.footnote.monospacedDigit()).foregroundStyle(Theme.Colors.textSecondary).fixedSize() }
        }
        .row()
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    func row() -> some View { frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle()) }
}

extension View {
    /// Los lugares propuestos mientras se escribe, a la vista sobre el teclado. Va en el formulario que tiene un `PlaceField`.
    func showsSuggestions(upTo last: UUID?) -> some View { modifier(Suggestions(last: last)) }
}

private struct Suggestions: ViewModifier {
    let last: UUID?

    func body(content: Content) -> some View {
        ScrollViewReader { page in
            content.task(id: last) {
                guard let last else { return }
                // Recién cuando la lista ya los tiene.
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.25)) { page.scrollTo(last, anchor: .bottom) }
            }
        }
    }
}
