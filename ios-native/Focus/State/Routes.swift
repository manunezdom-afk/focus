import Foundation

/// «Cómo llegar»: a dónde y con qué app.
extension FocusDataStore {
    /// `nil`: es una videollamada, no dice dónde, o lo que dice no está en un mapa («sala 4»).
    func destination(of event: FocusEvent) -> Destination? {
        guard event.status != .cancelled, event.link?.service == nil, let place = event.placeLabel else { return nil }
        return destination(named: place)
    }

    /// Un lugar suyo («la casa») trae su punto; el resto va con el nombre.
    func destination(named place: String) -> Destination? {
        if let saved = placeBook.place(named: place) { return Destination(saved) }
        return LeaveTime.isOnTheMap(place) ? Destination(place) : nil
    }

    /// Lo que dijo conversando: «mi casa», «el dentista», «la reunión de mañana». Primero sus lugares, después lo de su agenda que dice
    /// dónde es, y al final las palabras, para que las busque el mapa. `nil`: no se sabe a dónde, y es mejor conversarlo.
    func destination(said place: String, now: Date = NovaResponder.referenceNow) -> Destination? {
        if let saved = placeBook.place(named: place) { return Destination(saved) }
        let plain = AboutMe.fold(place), day = #"\b(?:de |del |para |este |esta )?(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|noche|tarde)\b.*$|\bde las? (?:\d|una\b).*$"#
        let bare = plain.replacingOccurrences(of: day, with: "", options: .regularExpression)
        let words = bare.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !["el", "la", "los", "las", "mi", "mis", "tu", "un", "una", "de", "del", "con", "a", "al"].contains($0) }
        let coming = (events + systemEvents).filter { ($0.endTime ?? $0.startTime) > now && $0.startTime < now.addingTimeInterval(8 * 86_400) }.sorted { $0.startTime < $1.startTime }
        if !words.isEmpty, let there = coming.firstFound({ event -> Destination? in
            let title = Set(AboutMe.fold(event.title).split { !$0.isLetter && !$0.isNumber }.map(String.init))
            return words.allSatisfy(title.contains) ? self.destination(of: event) : nil
        }) { return there }
        // Con el día («la reunión de mañana») hablaba de su agenda, y ahí no dice dónde.
        let name = place.replacingOccurrences(of: #"^(?:el|la|los|las) (?=\p{Ll})"#, with: "", options: .regularExpression)
        // «Llévame al supermercado»: sirve el que quede más cerca. «Al dentista» es uno, y no sabe cuál.
        let isAnyNearby = ["supermercado", "super", "banco", "cajero", "mall", "hospital", "cafe"].contains(AboutMe.fold(name))
        guard bare == plain, isAnyNearby || LeaveTime.isOnTheMap(place) else { return nil }
        return Destination(name.prefix(1).uppercased() + name.dropFirst())
    }

    /// «Llama a mi mamá», «llévame al dentista»: lo abre el iPhone, y esto es lo que cuenta en la conversación.
    func takeDoor(_ door: AppDoor) -> String {
        switch door {
        case .reach(let reach):
            doorAsked = door
            guard number(for: reach) != nil else { return "¿Cuál es el número \(reach.of)? Lo eliges una vez y queda guardado en este iPhone." }
            switch usualMeans(for: reach) {
            case .call: return "Te dejo lista la llamada \(reach.to)."
            case .faceTime: return "Te abro FaceTime con \(reach.name)."
            case .whatsApp: return "Te abro WhatsApp con \(reach.name)."
            case .message: return "Te abro un mensaje \(reach.to)."
            }
        case .route(let place, let app):
            let said = place.replacingOccurrences(of: #"^mi "#, with: "tu ", options: [.regularExpression, .caseInsensitive]), there = Reach.joined("a", said)
            guard destination(said: place) != nil else {
                return "Todavía no sé dónde queda \(said). " + (PlaceName.isTheirs(place)
                    ? "Guarda ese lugar en Ajustes › «Tus lugares» y te abro el camino."
                    : "Ponle el lugar en tu agenda, o dime la dirección: «llévame a…».")
            }
            doorAsked = door
            let missing = app.flatMap { OutsideApps.shared.routes.contains($0) ? nil : $0 }.map { "\($0.name) no está en este iPhone. " } ?? ""
            guard let using = (missing.isEmpty ? app : nil) ?? routeApp else { return missing + "¿Con qué app quieres llegar \(there)?" }
            return missing + "Te abro el camino \(there) en \(using.name)."
        case .page(let page):
            doorAsked = door
            return said(opening: page)
        case .wish(let wish): return take(wish)
        }
    }

    /// «Conecta Spotify»: cómo está ahora y qué se hace en la página que se abre.
    private func said(opening page: SettingsPage) -> String {
        switch page {
        case .music:
            return settings.focusMusic.map { "Tu música ya está puesta: \($0.name). Ahí la abres, la cambias o la quitas." }
                ?? "Eliges tu lista una vez y se abre sola cuando te concentras. Te dejo los pasos."
        case .health:
            return settings.usesHealth == true ? "Salud está conectada. Ahí ves lo que leo; a esta conversación no llega."
                : "Salud no está conectada. Ahí la conectas, y si una noche duermes poco te aliviano el día."
        case .school:
            return LinkedCalendars.shared.calendars.isEmpty ? "Se agrega con el enlace de tu calendario. Ahí sale dónde encontrarlo."
                : "Ya tienes \(LinkedCalendars.shared.calendars.map { "«\($0.name)»" }.formatted(.list(type: .and).locale(Locale(identifier: "es")))) en tu agenda. Ahí cambias eso o agregas otro."
        case .routes: return "No hay nada que conectar: tocas el lugar de una actividad y se abre el camino. Ahí eliges con qué app."
        case .reach: return "No hay nada que conectar: en algo como «Llamar a Ana» tocas el teléfono y eliges cómo. Te dejo los pasos."
        case .connections: return "Ahí están las apps con que trabajo, cada una con sus pasos."
        case .style: return "Ahora te hablo con el tono «\(settings.novaPersonality.displayName)». Ahí lo cambias, y ves cómo queda antes de salir."
        case .writing: return toldOfWriting + " Ahí lo cambias."
        default:
            guard let app = page.connector else { return "Te abro «\(page.title)»." }
            let isOn = app == .calendar ? showsPhoneCalendar : ConnectionsStore.shared.isConnected(app)
            return "\(app.name) \(isOn ? "ya está conectado. Ahí ves qué leo, y lo desconectas cuando quieras." : "no está conectado. Ahí lo conectas, con tu permiso: solo leo, no cambio nada.")"
        }
    }

    /// La que eligió, si sigue en este iPhone. `nil`: hay más de una y falta preguntarle. Con Mapas sola no hay nada que elegir.
    var routeApp: RouteApp? {
        let apps = OutsideApps.shared.routes
        guard apps.count > 1 else { return .maps }
        return settings.routeApp.flatMap { apps.contains($0) ? $0 : nil }
    }

    /// Si a esa app le falta el punto, se busca primero. `false`: no apareció, y es mejor decirlo que abrirla vacía.
    func openRoute(to place: Destination, with app: RouteApp, mode: TravelMode?) async -> Bool {
        var place = place
        if app.needsPoint {
            guard let found = await TravelTimes.shared.locate(place, city: aboutMe.home) else { return false }
            place = found
        }
        guard let url = app.url(to: place, mode: mode ?? settings.travelMode ?? .driving) else { return false }
        return await OutsideApps.shared.open(url)
    }
}
