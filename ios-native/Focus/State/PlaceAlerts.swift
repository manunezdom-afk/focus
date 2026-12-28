import CoreLocation
import UIKit

/// Lo que falta para que un aviso por lugar llegue de verdad, debajo de la respuesta de Focus.
struct PlaceOffer: Equatable {
    enum State: Equatable { case asking, searching, unavailable }
    let taskID: UUID
    var state = State.asking
}

/// «Cuando llegue a la casa…»: la tarea vive en Tareas y su lugar, solo en este iPhone.
extension FocusDataStore {
    enum PlaceNeed: Equatable {
        /// No se sabe dónde queda.
        case place(String)
        case permission
        /// Dio solo la ubicación aproximada: con esa el iPhone no nota que llegó.
        case exact
        case notifications
    }

    /// `nil`: está listo para avisar.
    func placeNeed(for alert: PlaceAlert) -> PlaceNeed? {
        guard placeBook.place(named: alert.place) != nil else { return .place(alert.place) }
        switch HomeCity.shared.access {
        case .ready: return notificationsDenied ? .notifications : nil
        case .approximate: return .exact
        case .ask, .denied: return .permission
        }
    }

    /// Lo que se lee debajo de la tarea: «Al llegar a tu casa».
    func placeNote(_ taskID: UUID) -> (text: String, isWaiting: Bool, needsHelp: Bool)? {
        guard let alert = placeBook.alert(of: taskID) else { return nil }
        guard alert.firedAt == nil else { return ("Te avisé \(alert.leaving ? "al salir \(PlaceName.from(alert.place))" : "al llegar \(PlaceName.to(alert.place))")", false, false) }
        switch placeNeed(for: alert) {
        case nil: return (alert.label, true, false)
        case .place: return ("\(alert.label) · Falta dónde queda", true, true)
        case .permission: return ("\(alert.label) · Falta el permiso de ubicación", true, true)
        case .exact: return ("\(alert.label) · Falta la ubicación exacta", true, true)
        case .notifications: return ("\(alert.label) · Los avisos están apagados", true, true)
        }
    }

    /// Las que esperan un lugar y son de hoy: las que se pidieron hoy («cuando llegue a la casa») y las que acaban de avisar, porque
    /// llegó. Otro día, si no pasó, siguen en Tareas. Con lo que dice cada una en Hoy.
    func placedToday(now: Date = Date(), calendar: Calendar = .current) -> [UUID: String] {
        let mine = placeBook.alerts.filter { !$0.always && calendar.isDate($0.firedAt ?? $0.createdAt, inSameDayAs: now) }
        return Dictionary(mine.map { ($0.taskID, $0.firedAt == nil ? $0.label : $0.headline) }, uniquingKeysWith: { first, _ in first })
    }

    /// Pone, cambia o quita (`nil`) el lugar en que avisa una tarea.
    @discardableResult
    func setPlaceAlert(_ draft: PlaceDraft?, for taskID: UUID, now: Date = Date()) -> Bool {
        var book = placeBook
        if let draft {
            let next = PlaceAlert(taskID: taskID, place: book.place(named: draft.place)?.name ?? draft.place, leaving: draft.leaving, always: draft.always, createdAt: now)
            // Guardar la tarea sin tocar su lugar no lo deja como nuevo: ya pudo haber avisado.
            if let before = book.alert(of: taskID), before.firedAt == nil, PlaceDraft(before) == PlaceDraft(next) { return true }
            book.set(next)
        } else { book.remove(taskID) }
        return savePlaces(book)
    }

    /// Guarda dónde queda un lugar. Los avisos que lo esperaban empiezan a contar.
    @discardableResult
    func savePlace(_ place: SavedPlace) -> Bool {
        var book = placeBook
        book.save(place)
        return savePlaces(book)
    }

    /// Los avisos de ese lugar quedan esperando a que se diga otra vez dónde queda.
    @discardableResult
    func removePlace(_ id: UUID) -> SavedPlace? {
        guard let place = placeBook.places.first(where: { $0.id == id }) else { return nil }
        var book = placeBook
        book.places.removeAll { $0.id == id }
        return savePlaces(book) ? place : nil
    }

    static func storedPlaces() -> PlaceBook {
        (FocusLocalStore.load(PlaceBook.self, forKey: .places) ?? PlaceBook()).on(UIDevice.current.identifierForVendor?.uuidString)
    }

    /// Al entrar con su cuenta: dónde queda su casa no hay que decirlo de nuevo.
    func receivePlaces(_ places: [SavedPlace]) {
        var book = placeBook
        for place in places where book.place(named: place.name) == nil { book.save(place) }
        savePlaces(book)
    }

    /// Las tareas que anotó sin cuenta llegan a ella con el lugar en que avisan. `moved`: el identificador que tenían y el nuevo.
    func carryPlaceAlerts(tasks moved: [UUID: UUID]) {
        guard !moved.isEmpty, let guest = FocusLocalStore.guestCopy(PlaceBook.self, forKey: .places) else { return }
        var book = placeBook
        for alert in guest.alerts where alert.firedAt == nil {
            guard let task = moved[alert.taskID], book.alert(of: task) == nil else { continue }
            book.set(PlaceAlert(taskID: task, place: alert.place, leaving: alert.leaving, always: alert.always, createdAt: alert.createdAt))
            if let place = guest.place(named: alert.place), book.place(named: alert.place) == nil { book.save(place) }
        }
        savePlaces(book)
    }

    // MARK: Conversando

    /// Lo anota en Tareas con su lugar y dice cómo quedó. `nil`: no se pudo guardar.
    func takePlace(_ ask: PlaceAsk, now: Date = Date()) -> String? {
        let title = Self.sessionTitle(ask.title), same = PersonalHabits.normalized(title)
        // «Mejor cuando llegue al trabajo»: es la misma cosa en otro lugar, no otra.
        let known = tasks.first { !$0.done && $0.parentTaskId == nil && PersonalHabits.normalized($0.title) == same }
        let task = known ?? FocusTask(title: title, category: .algunDia)
        guard known != nil || addTask(task) else { return nil }
        guard setPlaceAlert(PlaceDraft(isOn: true, place: ask.place, leaving: ask.leaving, always: ask.always), for: task.id, now: now),
              let alert = placeBook.alert(of: task.id) else { return nil }
        let when = alert.label.prefix(1).lowercased() + alert.label.dropFirst()
        guard let need = placeNeed(for: alert) else {
            placeOffer = nil
            return "Te aviso \(when): «\(task.title)»."
        }
        // Lo que falta se resuelve con un toque, justo debajo de esta respuesta.
        if need != .notifications { placeOffer = PlaceOffer(taskID: task.id) }
        switch need {
        case .place(let name): return "Anoté «\(task.title)». Dime abajo dónde queda \(PlaceName.the(name)) y te aviso \(alert.moment)."
        case .permission: return "Anoté «\(task.title)». Para avisarte \(when) me falta tu permiso de ubicación."
        case .exact: return "Anoté «\(task.title)». Para avisarte \(when) necesito la ubicación exacta, y ahora tengo solo la aproximada."
        case .notifications: return "Anoté «\(task.title)», pero los avisos de Focus están apagados en este iPhone: actívalos en Ajustes para que te avise \(when)."
        }
    }

    /// El aviso que espera algo de la persona, si sigue en pie.
    var placeAwaiting: (alert: PlaceAlert, need: PlaceNeed)? {
        guard let placeOffer, let alert = placeBook.alert(of: placeOffer.taskID), alert.firedAt == nil,
              tasks.contains(where: { $0.id == alert.taskID && !$0.done }), let need = placeNeed(for: alert), need != .notifications else { return nil }
        return (alert, need)
    }

    /// «Estoy ahí ahora»: guarda el punto en que está. Muestra el permiso de Apple si todavía no se contesta.
    func usePlaceHere() {
        guard let awaiting = placeAwaiting, case .place(let name) = awaiting.need, placeOffer?.state != .searching else { return }
        placeOffer?.state = .searching
        let generation = accountGeneration
        Task { [weak self] in
            let spot = await HomeCity.shared.spot()
            guard let self, self.accountGeneration == generation, self.placeOffer?.taskID == awaiting.alert.taskID else { return }
            guard let spot else {
                self.placeOffer?.state = .unavailable
                return
            }
            self.answerPlace(SavedPlace(name: name, latitude: spot.coordinate.latitude, longitude: spot.coordinate.longitude, address: spot.address))
        }
    }

    /// Eligió dónde queda. Falta el permiso: recién ahora se entiende para qué es.
    func answerPlace(_ place: SavedPlace) {
        guard savePlace(place) else { return }
        placeOffer?.state = .asking
        askPlacePermission()
    }

    func askPlacePermission() {
        guard placeOffer != nil else { return }
        let generation = accountGeneration
        Task { [weak self] in
            _ = await HomeCity.shared.allow()
            guard let self, self.accountGeneration == generation else { return }
            self.placesMayHaveChanged()
        }
    }

    /// Contestó el permiso o volvió de Ajustes: si ya está todo, el aviso queda puesto y Focus lo dice.
    func placesMayHaveChanged() {
        rearmPlaces()
        guard let offer = placeOffer, let alert = placeBook.alert(of: offer.taskID), alert.firedAt == nil,
              tasks.contains(where: { $0.id == alert.taskID && !$0.done }) else {
            placeOffer = nil
            return
        }
        guard placeNeed(for: alert) == nil else { return }
        placeOffer = nil
        appendNovaReply("Listo, te aviso \(alert.label.prefix(1).lowercased() + alert.label.dropFirst()).")
    }

    func declinePlace() { placeOffer = nil }

    /// Lo que el asistente sabe: qué espera en qué lugar. Sin direcciones.
    func placeLines() -> [String] { placeBook.lines(tasks: tasks) }

    /// Las que esperan un lugar no necesitan que les busquen una hora.
    var tasksWithoutPlace: [FocusTask] {
        let waiting = Set(placeBook.alerts.filter { $0.firedAt == nil }.map(\.taskID))
        return waiting.isEmpty ? tasks : tasks.filter { !waiting.contains($0.id) }
    }
}

/// Lo que se elige en la hoja de una tarea.
struct PlaceDraft: Equatable {
    var isOn = false
    var place = PlaceName.usual[0]
    var leaving = false
    var always = false

    init(isOn: Bool = false, place: String = PlaceName.usual[0], leaving: Bool = false, always: Bool = false) {
        (self.isOn, self.place, self.leaving, self.always) = (isOn, place, leaving, always)
    }

    /// El que ya avisó se muestra apagado: encenderlo lo pone de nuevo.
    init(_ alert: PlaceAlert?) {
        guard let alert else { self.init(); return }
        self.init(isOn: alert.firedAt == nil, place: alert.place, leaving: alert.leaving, always: alert.always)
    }
}
