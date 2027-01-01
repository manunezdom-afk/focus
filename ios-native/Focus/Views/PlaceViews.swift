import MapKit
import SwiftUI

// MARK: - Debajo de la respuesta

/// «¿Dónde queda tu casa?»: lo que falta para que el aviso llegue, justo debajo de lo que contestó Focus.
struct PlaceOfferCard: View {
    let alert: PlaceAlert
    let need: FocusDataStore.PlaceNeed
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
    @State private var picking = false

    private var state: PlaceOffer.State { store.placeOffer?.state ?? .asking }
    /// Ya lo intentó y sin permiso, o con la ubicación aproximada, no va a resultar: queda buscarlo.
    private var cannotSee: Bool { state == .unavailable && [.denied, .approximate].contains(HomeCity.shared.access) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: "location")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if state == .searching {
                ProgressView().frame(minHeight: 44).accessibilityLabel("Viendo dónde estás")
            } else {
                let layout = dynamicTypeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 16))
                layout {
                    if case .place = need {
                        if !cannotSee { button("Estoy ahí ahora", "place.here") { store.usePlaceHere() } }
                        button("Buscarlo", "place.search") { picking = true }
                    } else if need == .permission, HomeCity.shared.access == .ask {
                        button("Permitir", "place.allow") { store.askPlacePermission() }
                    } else {
                        button("Abrir Ajustes", "place.settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    }
                    Button { store.declinePlace() } label: { Text("Ahora no").focusTapTarget() }
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityIdentifier("place.notNow")
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("place.offer")
        .sheet(isPresented: $picking) {
            PlacePicker(name: alert.place) { place in
                store.answerPlace(place)
                return true
            }
        }
    }

    private func button(_ title: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).focusTapTarget() }
            .font(.subheadline.weight(.semibold))
            .accessibilityIdentifier(id)
    }

    private var title: String {
        if state == .searching { return "Viendo dónde estás…" }
        switch need {
        case .place(let name): return "¿Dónde queda \(PlaceName.the(name))?"
        case .permission: return "Falta tu permiso de ubicación"
        case .exact, .notifications: return "Falta la ubicación exacta"
        }
    }

    private var detail: String {
        if state == .searching { return "Toma unos segundos." }
        switch need {
        case .place where state == .unavailable:
            switch HomeCity.shared.access {
            case .denied: return "No tengo permiso para ver dónde estás. Búscalo por su nombre o su dirección."
            case .approximate: return "Tengo solo tu ubicación aproximada. Búscalo por su nombre o su dirección."
            default: return "No pude ver bien dónde estás. Prueba otra vez, o búscalo por su nombre o su dirección."
            }
        case .place: return "Se guarda solo en este iPhone. Al asistente le llega el nombre, nunca la dirección."
        case .permission: return "Con él, el iPhone nota que llegaste y te avisa, aunque Focus esté cerrado."
        case .exact, .notifications: return "En Ajustes › Ubicación, activa «Ubicación exacta». Con la aproximada, el iPhone no nota que llegaste."
        }
    }
}

/// Debajo del nombre de una tarea: «Al llegar a tu casa».
struct PlaceNoteLabel: View {
    let taskID: UUID
    var font = Font.subheadline
    @EnvironmentObject private var store: FocusDataStore

    var body: some View {
        if let note = store.placeNote(taskID) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: note.needsHelp ? "location.slash" : note.isWaiting ? "location" : "checkmark")
                    .imageScale(.small)
                    .accessibilityHidden(true)
                Text(note.text)
            }
            .font(font)
            .foregroundStyle(note.needsHelp ? Theme.Colors.warning : note.isWaiting ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("place.note")
        }
    }
}

// MARK: - En la hoja de una tarea

/// «Avisarme en un lugar»: al llegar o al salir, dónde, y si es cada vez.
struct PlaceAlertFields: View {
    @Binding var draft: PlaceDraft
    /// Lo abre la hoja: puesto en una sección, iOS abriría un buscador por cada fila.
    let onPick: (PlaceToPick) -> Void
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.openURL) private var openURL
    @State private var access = HomeCity.shared.access

    /// Los suyos primero, después los de siempre.
    private var names: [String] {
        let own = store.placeBook.places.map(\.name)
        let known = Set(own.map(PlaceName.key))
        let usual = PlaceName.usual.filter { !known.contains(PlaceName.key($0)) }
        let all = own + usual
        return all.contains(draft.place) ? all : [draft.place] + all
    }

    var body: some View {
        let known = store.placeBook.place(named: draft.place)
        Section {
            Toggle("Avisarme en un lugar", isOn: $draft.isOn.animation(.easeOut(duration: 0.2)))
                .accessibilityIdentifier("task.place")
                .onChange(of: draft.isOn) { _, isOn in
                    guard isOn else { return }
                    Task {
                        _ = await HomeCity.shared.allow()
                        access = HomeCity.shared.access
                    }
                }
            if draft.isOn {
                Picker("Cuándo", selection: $draft.leaving) {
                    Text("Al llegar").tag(false)
                    Text("Al salir").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("task.place.when")
                ChoiceRow("Lugar", names, selection: $draft.place) { $0 }
                    .accessibilityIdentifier("task.place.name")
                if let known {
                    if let address = known.address {
                        Text(address).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Button { onPick(PlaceToPick(name: draft.place)) } label: { Label("Elegir dónde queda \(PlaceName.the(draft.place))", systemImage: "mappin.and.ellipse") }
                        .accessibilityIdentifier("task.place.locate")
                }
                Button { onPick(PlaceToPick(name: nil)) } label: { Label("Otro lugar", systemImage: "plus") }
                    .accessibilityIdentifier("task.place.other")
                Toggle("Cada vez, no solo la próxima", isOn: $draft.always)
                    .accessibilityIdentifier("task.place.always")
                if access == .denied || access == .approximate {
                    Button(access == .denied ? "Permitir la ubicación en Ajustes" : "Activar «Ubicación exacta» en Ajustes") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .accessibilityIdentifier("task.place.settings")
                }
            }
        } footer: {
            if draft.isOn {
                Text(known == nil ? "Falta decirme dónde queda. Se guarda solo en este iPhone."
                     : "El iPhone nota que \(draft.leaving ? "saliste" : "llegaste") y te avisa, aunque Focus esté cerrado. Puede tardar unos minutos.")
            }
        }
    }
}

/// El lugar que falta ubicar. `nil`: uno nuevo, con el nombre que le ponga.
struct PlaceToPick: Identifiable {
    let id = UUID()
    let name: String?
}

// MARK: - Dónde queda

/// Se busca por su nombre o su dirección, o se toma el punto en que está; en el mapa se corrige moviéndolo.
struct PlacePicker: View {
    /// Ya dicho («Casa»): no se vuelve a preguntar.
    private let name: String?
    private let place: SavedPlace?
    private let onSave: (SavedPlace) -> Bool

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: FocusDataStore
    @StateObject private var finder = PlaceFinder()
    @State private var title: String
    /// El nombre que puso Focus al elegir: si elige otro lugar, cambia con él. El que escribió la persona no se toca.
    @State private var suggested = ""
    @State private var query: String
    @State private var chosen: PlaceFinder.Found?
    /// Ya pasó de buscar al mapa, o al revés: la primera página llega con la hoja y las demás se animan.
    @State private var hasTurned = false
    @State private var camera = MapCameraPosition.automatic
    /// Cuántos metros caben de arriba abajo en el mapa.
    @State private var height: Double = 700
    @State private var isLocating = false
    @State private var notice: String?
    @State private var addressTask: Task<Void, Never>?
    @FocusState private var isWriting: Bool
    @ScaledMetric(relativeTo: .title) private var pin: CGFloat = 34

    init(name: String?, place: SavedPlace? = nil, onSave: @escaping (SavedPlace) -> Bool) {
        (self.name, self.place, self.onSave) = (name, place, onSave)
        _title = State(initialValue: place?.name ?? name ?? "")
        // «Farmacia» se busca sola; «Casa» no: aparecerían las de otros.
        _query = State(initialValue: place == nil && name.map(PlaceName.isFoundByName) == true ? name ?? "" : "")
        if let place {
            _chosen = State(initialValue: PlaceFinder.Found(name: place.name, address: place.address, latitude: place.latitude, longitude: place.longitude))
            _camera = State(initialValue: Self.around(place.coordinate))
        }
    }

    private static func around(_ center: CLLocationCoordinate2D) -> MapCameraPosition {
        .region(MKCoordinateRegion(center: center, latitudinalMeters: 700, longitudinalMeters: 700))
    }

    /// Con «Cancelar» y «Guardar» a los lados, la pregunta entera no cabe.
    private var heading: String {
        guard let name else { return place == nil ? "Nuevo lugar" : "Editar lugar" }
        let known = PlaceName.the(name)
        return chosen == nil ? "¿Dónde queda \(known)?" : known.prefix(1).uppercased() + known.dropFirst()
    }

    private var cleanTitle: String { PlaceName.display(title.trimmingCharacters(in: .whitespacesAndNewlines)) }

    var body: some View {
        NavigationStack {
            ZStack {
                if let chosen { confirm(chosen).turnedPage("mapa", arrives: hasTurned) } else { search.turnedPage("buscar", arrives: hasTurned) }
            }
            // Hasta abajo aunque esté el teclado: al bajarlo se veía un rato el blanco de la hoja.
            .background { Theme.Colors.background.ignoresSafeArea() }
            .tint(Theme.Colors.focusAccent)
            .focusSheetTitle(heading)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.accessibilityIdentifier("place.cancel")
                }
                if chosen != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Guardar", action: save)
                            .disabled(cleanTitle.isEmpty)
                            .accessibilityIdentifier("place.save")
                    }
                }
            }
        }
        .task { if !query.isEmpty { finder.search(query) } }
        .interactiveDismissDisabled(chosen != nil)
    }

    private var search: some View {
        FocusList {
            if name == nil { naming }
            Section {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.Colors.textSecondary).accessibilityHidden(true)
                    TextField("Dirección o nombre del lugar", text: $query)
                        .focused($isWriting)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("place.query")
                    if finder.state == .searching { ProgressView() }
                }
                .frame(minHeight: 44)
                Button(action: useHere) {
                    HStack(spacing: 10) {
                        Label("Estoy ahí ahora", systemImage: "location.fill")
                        Spacer(minLength: 0)
                        if isLocating { ProgressView() }
                    }
                    .frame(minHeight: 44)
                }
                .disabled(isLocating)
                .accessibilityIdentifier("place.current")
                if let notice {
                    Text(notice).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("place.notice")
                }
            }
            // Al escribir, lo que importa es lo que encuentra.
            if query.isEmpty {
                Section {
                    Text("Se guarda solo en este iPhone. Al asistente le llega el nombre, nunca la dirección. Lo que buscas aquí lo responde Apple Maps.")
                        .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            results
        }
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: query) { _, text in finder.search(text) }
    }

    @ViewBuilder private var results: some View {
        switch finder.state {
        case .idle, .searching: EmptyView()
        case .nothing: Section { Text("No encontré eso en el mapa. Prueba con la calle y el número, o con la ciudad.").foregroundStyle(Theme.Colors.textSecondary) }
        case .offline: Section { Text("No pude buscar ahora. Revisa tu conexión y prueba otra vez.").foregroundStyle(Theme.Colors.textSecondary) }
        case .results(let found):
            Section {
                ForEach(Array(found.enumerated()), id: \.element.id) { index, item in
                    Button { choose(item) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).foregroundStyle(Theme.Colors.textPrimary)
                            if let address = item.address, address != item.name { Text(address).font(.footnote).foregroundStyle(Theme.Colors.textSecondary) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("place.result.\(index)")
                }
            }
        }
    }

    private var naming: some View {
        Section("Cómo se llama") {
            TextField("Casa, gimnasio, casa de mi mamá…", text: $title)
                .accessibilityIdentifier("place.name")
        }
    }

    private func confirm(_ spot: PlaceFinder.Found) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                map.frame(height: 320)
                VStack(alignment: .leading, spacing: 4) {
                    Text(spot.address ?? "Punto elegido en el mapa").font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                        .accessibilityIdentifier("place.address")
                    Text("Si el punto no quedó justo, mueve el mapa. El aviso llega al cruzar el círculo.")
                        .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                if name == nil {
                    TextField("Cómo se llama", text: $title)
                        .padding(14)
                        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityIdentifier("place.name")
                }
                Button(action: searchAgain) { Text("Buscar otro").focusTapTarget() }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("place.change")
            }
            .padding(16)
        }
        .modifier(ReadableTitleBar())
    }

    private var map: some View {
        GeometryReader { frame in
            // El círculo y el punto quedan quietos: lo que se mueve es el mapa.
            let circle = 2 * PlannedPlaceAlert.radius / max(height, 1) * frame.size.height
            Map(position: $camera, interactionModes: [.pan, .zoom]) { UserAnnotation() }
                .onMapCameraChange(frequency: .continuous) { context in height = context.region.span.latitudeDelta * 111_320 }
                .onMapCameraChange(frequency: .onEnd) { context in moved(to: context.region.center) }
                .overlay {
                    ZStack {
                        Circle().fill(Theme.Colors.focusAccent.opacity(0.14))
                            .overlay(Circle().strokeBorder(Theme.Colors.focusAccent.opacity(0.55), lineWidth: 1.5))
                            .frame(width: circle, height: circle)
                        Image(systemName: "mappin")
                            .font(.system(size: pin, weight: .semibold))
                            .foregroundStyle(Theme.Colors.focusAccent)
                            .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                            // La punta, no el centro del dibujo, marca el lugar.
                            .offset(y: -pin / 2)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
        .accessibilityLabel("Mapa con el lugar elegido")
        .accessibilityIdentifier("place.map")
    }

    private func searchAgain() {
        // Eligió antes de que llegaran (por ejemplo, «Estoy ahí ahora»): se buscan de nuevo.
        if finder.state == .idle { finder.search(query) }
        hasTurned = true
        withAnimation(.easeOut(duration: 0.2)) { chosen = nil }
    }

    private func choose(_ item: PlaceFinder.Found) {
        isWriting = false
        finder.stop()
        camera = Self.around(item.coordinate)
        if name == nil, cleanTitle.isEmpty || title == suggested { (title, suggested) = (item.name, item.name) }
        HapticManager.shared.tick()
        hasTurned = true
        withAnimation(.easeOut(duration: 0.2)) { chosen = item }
    }

    private func useHere() {
        isWriting = false
        (isLocating, notice) = (true, nil)
        Task {
            let spot = await HomeCity.shared.spot()
            isLocating = false
            if let spot { return choose(spot) }
            switch HomeCity.shared.access {
            case .denied: notice = "No tengo permiso para ver dónde estás. Búscalo aquí arriba, o permítelo en los Ajustes del iPhone, en Ubicación."
            case .approximate: notice = "Tengo solo tu ubicación aproximada. Búscalo aquí arriba, o activa «Ubicación exacta» en los Ajustes del iPhone."
            default: notice = "No pude ver bien dónde estás. Prueba otra vez o búscalo aquí arriba."
            }
        }
    }

    /// Movió el mapa: el lugar es el del centro, y la dirección se vuelve a mirar.
    private func moved(to center: CLLocationCoordinate2D) {
        guard var spot = chosen else { return }
        let shift = CLLocation(latitude: spot.latitude, longitude: spot.longitude).distance(from: CLLocation(latitude: center.latitude, longitude: center.longitude))
        guard shift > 8 else { return }
        (spot.latitude, spot.longitude) = (center.latitude, center.longitude)
        chosen = spot
        addressTask?.cancel()
        addressTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            let address = await HomeCity.shared.address(at: center)
            guard !Task.isCancelled, chosen?.latitude == center.latitude, chosen?.longitude == center.longitude else { return }
            chosen?.address = address
        }
    }

    private func save() {
        guard let chosen, !cleanTitle.isEmpty else { return }
        let new = SavedPlace(id: place?.id ?? UUID(), name: cleanTitle, latitude: chosen.latitude, longitude: chosen.longitude, address: chosen.address)
        guard onSave(new) else { return }
        HapticManager.shared.success()
        dismiss()
    }
}

// MARK: - Ajustes › Tus lugares

/// Los lugares que Focus conoce y lo que espera en cada uno.
struct PlacesView: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.openURL) private var openURL
    @State private var editing: Editing?
    @State private var removed: SavedPlace?
    @State private var access = HomeCity.shared.access

    private struct Editing: Identifiable {
        let id = UUID()
        let place: SavedPlace?
    }

    var body: some View {
        let places = store.placeBook.places
        FocusList {
            if places.isEmpty, removed == nil { intro } else { known(places) }
            if let chosen = store.placeBook.known, !chosen.isEmpty { chosenOnTheWay(chosen) }
            Section {
                Button { editing = Editing(place: nil) } label: { Label("Agregar un lugar", systemImage: "plus") }
                    .accessibilityIdentifier("places.add")
                if !places.isEmpty, access == .denied || access == .approximate {
                    Button(access == .denied ? "Permitir la ubicación en Ajustes" : "Activar «Ubicación exacta» en Ajustes") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .accessibilityIdentifier("places.settings")
                }
            } footer: {
                Text("Se guardan solo en este iPhone. Al asistente le llega el nombre, nunca la dirección.")
            }
        }
        .navigationTitle("Tus lugares")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { access = HomeCity.shared.access }
        .sheet(item: $editing) { item in
            PlacePicker(name: nil, place: item.place) { place in
                removed = nil
                return store.savePlace(place)
            }
        }
    }

    private var intro: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Te aviso al llegar o al salir").font(.headline)
                Text("Dime «cuando llegue a la casa, recuérdame sacar la ropa». Aquí quedan los lugares que me vayas diciendo.")
                    .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
        }
    }

    private func known(_ places: [SavedPlace]) -> some View {
        Section {
            ForEach(places) { place in
                Button { editing = Editing(place: place) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(place.name).foregroundStyle(Theme.Colors.textPrimary)
                            if let address = place.address { Text(address).font(.footnote).foregroundStyle(Theme.Colors.textSecondary) }
                            if let waiting = waiting(at: place) { Text(waiting).font(.footnote).foregroundStyle(Theme.Colors.focusAccent) }
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        RowArrow()
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Abre para cambiarlo")
                .accessibilityIdentifier("places.row.\(place.name)")
                .swipeActions { Button("Quitar", role: .destructive) { remove(place) }.tint(.red) }
            }
            if let removed {
                HStack {
                    Text("Quité \(removed.name).").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    Spacer(minLength: 8)
                    Button("Deshacer") {
                        store.savePlace(removed)
                        self.removed = nil
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("places.undo")
                }
                .frame(minHeight: 44)
            }
        }
    }

    /// «Jumbo»: eran varios y eligió uno. Si lo olvida, la próxima vez pregunta.
    private func chosenOnTheWay(_ chosen: [KnownPoint]) -> some View {
        Section {
            ForEach(chosen.reversed(), id: \.name) { point in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(point.shortName).foregroundStyle(Theme.Colors.textPrimary)
                        if let address = point.address, !point.shortName.contains(address) { Text(address).font(.footnote).foregroundStyle(Theme.Colors.textSecondary) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 8)
                    Button {
                        HapticManager.shared.tick()
                        withAnimation(.easeOut(duration: 0.2)) { store.forgetPoint(point.name) }
                    } label: { Text("Olvidar").font(.subheadline).focusTapTarget() }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Olvidar dónde queda \(point.shortName)")
                        .accessibilityIdentifier("places.forget")
                }
                .frame(minHeight: 44)
            }
        } header: { Text("Los que elegiste para llegar") } footer: { Text("Si olvidas uno, la próxima vez te pregunto cuál es.") }
    }

    /// «Sacar la ropa», «3 avisos esperando».
    private func waiting(at place: SavedPlace) -> String? {
        let open = Set(store.tasks.filter { !$0.done }.map(\.id))
        let alerts = store.placeBook.alerts.filter { $0.firedAt == nil && open.contains($0.taskID) && PlaceName.key($0.place) == PlaceName.key(place.name) }
        guard let first = alerts.first else { return nil }
        guard alerts.count == 1 else { return "\(alerts.count) avisos esperando" }
        return store.tasks.first { $0.id == first.taskID }.map { "\(first.leaving ? "Al salir" : "Al llegar"): \($0.title)" }
    }

    private func remove(_ place: SavedPlace) {
        HapticManager.shared.tick()
        withAnimation(.easeOut(duration: 0.2)) { removed = store.removePlace(place.id) }
    }
}
