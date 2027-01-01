import MapKit
import SwiftUI

/// «Volver al auto»: un toque al bajarse y otro para volver. El punto queda en este iPhone.
struct CarPage: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var door: HelpDoor?
    @State private var isLooking = false
    /// Por qué no se pudo guardar el punto.
    @State private var problem: PlaceAccess?
    @State private var couldNotSee = false
    /// Cuántos metros hay hasta allá, si el iPhone ya puede ver dónde está.
    @State private var meters: Double?
    /// Está diciendo una seña que no está en la lista.
    @State private var isNoting = false
    @StateObject private var saying = Saying()
    @State private var hasStarted = false

    private static let marks = ["Piso −1", "Piso −2", "Piso −3", "Piso 1", "Piso 2"]
    private var change: Animation? { reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88) }

    var body: some View {
        let car = store.handyBook.car
        HelpFrame(title: Handy.Page.car.title) {
            if let car { parked(car) } else {
                HelpIntro(title: "Que no se te pierda", detail: "Al bajarte, tócalo una vez y guardo el punto exacto en este iPhone. Para volver, te abro el camino a pie.", said: "Estacioné en el piso menos 2", feature: .car)
            }
            if let text = trouble { Text(text).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("car.problem") }
            if problem == .denied || problem == .approximate {
                Button(problem == .denied ? "Permitir la ubicación en Ajustes" : "Activar «Ubicación exacta» en Ajustes") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(.subheadline.weight(.semibold)).accessibilityIdentifier("car.settings")
            }
        } bar: {
            if car?.hasPoint == true {
                Button("Llévame al auto") { go() }.buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("car.go")
            } else {
                Button { park(note: nil) } label: {
                    HStack(spacing: 10) {
                        if isLooking { ProgressView().tint(.white) }
                        Text(isLooking ? "Viendo dónde estás…" : "Estacioné aquí")
                    }
                }
                .buttonStyle(FocusPrimaryButtonStyle()).disabled(isLooking).accessibilityIdentifier("car.park")
            }
        }
        .task {
            guard !hasStarted else { return }
            hasStarted = true
            saying.limit = 60
            saying.onSend = { said in
                saying.clear()
                note(Handy.title(said))
                withAnimation(change) { isNoting = false }
            }
            switch door {
            case .park(let note): park(note: note)
            case .toCar: go()
            default: break
            }
            await measure()
        }
        // Pudo darle el permiso en los Ajustes del iPhone.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            if problem != nil, HomeCity.shared.access == .ready { (problem, couldNotSee) = (nil, false) }
            Task { await measure() }
        }
    }

    private var trouble: String? {
        switch problem {
        case .denied: return "No tengo permiso para ver dónde estás, así que no pude guardar el punto."
        case .approximate: return "Tengo solo tu ubicación aproximada, y con ella el auto podría quedar a varias cuadras."
        default: return couldNotSee ? "No pude ver bien dónde estás. En un subterráneo cuesta: prueba al salir, o deja anotado el piso." : nil
        }
    }

    // MARK: Ya quedó

    private func parked(_ car: HandyBook.Car) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                if let latitude = car.latitude, let longitude = car.longitude { map(CLLocationCoordinate2D(latitude: latitude, longitude: longitude)) }
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(car.address ?? (car.hasPoint ? "Donde lo dejaste" : Handy.title(Handy.at(car.note ?? "ahí")))).font(.body.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        Text(detail(car)).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("car.place")
                }
                .padding(16)
            }
            .focusPanel()
            .clipShape(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
            if car.hasPoint { marks(car) }
            Button { store.changeHandy("Olvidé dónde estaba el auto") { $0.car = nil } } label: {
                Text(car.hasPoint ? "Ya llegué al auto" : "Olvidarlo").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent).focusTapTarget()
            }
            .buttonStyle(.plain).frame(maxWidth: .infinity)
            .accessibilityIdentifier("car.found")
        }
    }

    private func map(_ point: CLLocationCoordinate2D) -> some View {
        Map(initialPosition: .region(MKCoordinateRegion(center: point, latitudinalMeters: 420, longitudinalMeters: 420)), interactionModes: [.pan, .zoom]) {
            Marker("Tu auto", systemImage: "car.fill", coordinate: point).tint(Theme.Colors.focusAccent)
            UserAnnotation()
        }
        // Otro punto es otro mapa: la cámara se pone una sola vez.
        .id("\(point.latitude),\(point.longitude)")
        .frame(height: 230)
        .accessibilityLabel("Mapa con tu auto")
        .accessibilityIdentifier("car.map")
    }

    /// Lo que el mapa no sabe: el piso o el número del lugar.
    private func marks(_ car: HandyBook.Car) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("¿Alguna seña?").focusSectionTitle().accessibilityAddTraits(.isHeader)
            if isNoting {
                SayField(saying, placeholder: "E14, frente al ascensor…", label: "Una seña para encontrarlo", identifier: "car.note.field", returnKey: .done).task { await saying.listenIfAllowed() }
            } else {
                ChipFlow(spacing: 8) {
                    let own = car.note.flatMap { Self.marks.contains($0) ? nil : $0 }
                    ForEach((own.map { [$0] } ?? []) + Self.marks, id: \.self) { mark in
                        AnswerChip(choice: .init(mark), isOn: car.note == mark, id: "car.mark") {
                            HapticManager.shared.tick()
                            note(car.note == mark ? nil : mark)
                        }
                    }
                    QuietChip(title: "Otra", symbol: "mic", id: "car.mark.own") {
                        HapticManager.shared.tick()
                        withAnimation(change) { isNoting = true }
                    }
                }
            }
        }
    }

    private func detail(_ car: HandyBook.Car) -> String {
        let far = meters.map { $0 < 30 ? "A un paso de aquí" : $0 < 950 ? "A unos \(Int(($0 / 10).rounded()) * 10) m de aquí" : "A \((($0 / 100).rounded() / 10).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "es")))) km de aquí" }
        let when = Handy.title(Handy.ago(car.at, now: NovaResponder.referenceNow))
        return [when, car.hasPoint ? far : nil].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Guardar y volver

    private func note(_ text: String?) { store.changeHandy { $0.car?.note = text } }

    private func park(note: String?) {
        guard !isLooking else { return }
        HapticManager.shared.tick()
        (isLooking, problem, couldNotSee) = (true, nil, false)
        Task {
            let spot = await HomeCity.shared.spot()
            withAnimation(change) {
                isLooking = false
                guard let spot else {
                    let access = HomeCity.shared.access
                    problem = access == .denied || access == .approximate ? access : nil
                    couldNotSee = problem == nil
                    // Sin el punto, lo que dijo igual sirve.
                    if let note { store.changeHandy { $0.car = .init(note: note, at: NovaResponder.referenceNow) } }
                    return
                }
                store.changeHandy("Guardé dónde quedó el auto") { $0.car = .init(latitude: spot.latitude, longitude: spot.longitude, address: spot.address, note: note, at: NovaResponder.referenceNow) }
                meters = nil
                HapticManager.shared.success()
            }
        }
    }

    private func go() {
        guard let car = store.handyBook.car, car.hasPoint else { return }
        RouteDesk.shared.ask = RouteAsk(place: Destination("Tu auto", address: car.address, latitude: car.latitude, longitude: car.longitude), mode: .walking)
    }

    /// Sin pedir nada: solo si el iPhone ya puede ver dónde está.
    private func measure() async {
        guard let car = store.handyBook.car, let latitude = car.latitude, let longitude = car.longitude, NovaResponder.referenceNow.timeIntervalSince(car.at) > 240,
              let here = await HomeCity.shared.near(isNow: true) else { return }
        withAnimation(change) { meters = here.distance(from: CLLocation(latitude: latitude, longitude: longitude)) }
    }
}
