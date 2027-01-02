import Foundation

/// «Cómo llegar»: a dónde y con qué app.
extension FocusDataStore {
    /// `nil`: es una videollamada, no dice dónde, o lo que dice no está en un mapa («sala 4»).
    func destination(of event: FocusEvent) -> Destination? {
        guard event.status != .cancelled, event.link?.service == nil, let place = event.placeLabel else { return nil }
        return destination(named: place)
    }

    /// Un lugar suyo («la casa») o que ya eligió trae su punto; el resto va con el nombre. «La oficina», si todavía no se sabe dónde
    /// queda, se pregunta al tocarla.
    func destination(named place: String) -> Destination? {
        known(place) ?? (LeaveTime.isOnTheMap(place) || LeaveTime.isSomewhere(place) ? Destination(place) : nil)
    }

    private func known(_ place: String) -> Destination? {
        if let saved = placeBook.place(named: place) { return Destination(saved) }
        return placeBook.point(of: place).map { Destination(place, address: $0.address, latitude: $0.latitude, longitude: $0.longitude) }
    }

    /// «Llévame a otro Jumbo»: el que ya sabía no era.
    static func another(_ place: String) -> String? {
        place.range(of: #"^(?:el |la )?otr[oa] (?=\S)"#, options: [.regularExpression, .caseInsensitive]).map { String(place[$0.upperBound...]) }
    }

    /// Lo que se entendió de un «llévame a…».
    enum Way: Equatable {
        case to(Destination)
        /// Es de su agenda, y ahí no dice dónde.
        case unsaid(FocusEvent)
    }

    /// Lo que dijo conversando: «mi casa», «el dentista», «la reunión de mañana». Primero sus lugares, después lo de su agenda, y al final
    /// las palabras, para que las busque el mapa.
    func way(said place: String, now: Date = NovaResponder.referenceNow) -> Way {
        if let known = known(place) { return .to(known) }
        // «Un banco» es «Banco»: cualquiera sirve.
        let place = place.replacingOccurrences(of: #"^(?:un|una|alg[uú]n|alguna) (?=\S)"#, with: "", options: [.regularExpression, .caseInsensitive])
        let plain = AboutMe.fold(place), day = #"\b(?:de |del |para |este |esta )?(?:hoy|manana|lunes|martes|miercoles|jueves|viernes|sabado|domingo|noche|tarde)\b.*$|\bde las? (?:\d|una\b).*$"#
        let bare = plain.replacingOccurrences(of: day, with: "", options: .regularExpression)
        let words = bare.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !["el", "la", "los", "las", "mi", "mis", "tu", "un", "una", "de", "del", "con", "a", "al"].contains($0) }
        let coming = (events + systemEvents).filter { $0.status != .cancelled && ($0.endTime ?? $0.startTime) > now && $0.startTime < now.addingTimeInterval(8 * 86_400) }.sorted { $0.startTime < $1.startTime }
        let mine = words.isEmpty ? [] : coming.filter { event in
            let title = Set(AboutMe.fold(event.title).split { !$0.isLetter && !$0.isNumber }.map(String.init))
            return words.allSatisfy(title.contains)
        }
        if let there = mine.firstFound({ self.destination(of: $0) }) { return .to(there) }
        // Con el día («la reunión de mañana»), o por lo que es («el concierto»), hablaba de su agenda. «El Jumbo» es un lugar aunque diga «Comprar en el Jumbo».
        // «El aeropuerto» es «Aeropuerto». «La serena», escrito así, puede ser La Serena: queda con su artículo.
        let rest = place.replacingOccurrences(of: #"^(?:el|la|los|las) (?=\p{Ll})"#, with: "", options: .regularExpression), first = rest.split(separator: " ").first.map(String.init) ?? ""
        let name = PlaceName.isCommon(first) || LeaveTime.common.contains(AboutMe.fold(first)) || LeaveTime.isAnyNearby(place) ? rest : place
        if let event = mine.first(where: { $0.link?.service == nil }), bare != plain || !LeaveTime.isOnTheMap(place) || words.first.map(Self.gatherings.contains) == true { return .unsaid(event) }
        return .to(Destination(LeaveTime.isOnTheMap(place) || LeaveTime.isAnyNearby(name) ? name.prefix(1).uppercased() + name.dropFirst() : place))
    }

    /// Lo que se hace, y no dónde: con estas palabras nadie nombra un lugar.
    private static let gatherings = Set("""
    reunion junta clase clases cumpleanos cumple concierto cita ensayo cena almuerzo comida desayuno asado fiesta matrimonio boda entrenamiento partido examen prueba charla \
    control curso taller seminario ceremonia graduacion entrevista paseo carrete sesion actividad evento funcion obra once
    """.split(whereSeparator: \.isWhitespace).map(String.init))

    /// «Abre Waze»: lo que viene ahora y queda en otra parte, desde tres horas antes hasta media hora después de empezar.
    func nextStop(now: Date = NovaResponder.referenceNow) -> (event: FocusEvent, place: Destination)? {
        (events + systemEvents).filter { $0.status == .scheduled && $0.startTime > now.addingTimeInterval(-1800) && $0.startTime < now.addingTimeInterval(3 * 3600) }
            .sorted { $0.startTime < $1.startTime }.firstFound { event in destination(of: event).map { (event, $0) } }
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
        case .route(let place, let app, let mode):
            let said = place.replacingOccurrences(of: #"^mi "#, with: "tu ", options: [.regularExpression, .caseInsensitive]), there = Reach.joined("a", said)
            doorAsked = door
            let missing = missing(app), using = self.app(missing.isEmpty ? app : nil, for: mode)
            if Self.another(place) != nil { return missing + "¿A cuál vas? Elígelo y \(using.map { "te abro \($0.name)" } ?? "te abro el camino")." }
            switch way(said: place) {
            case .unsaid(let event): return missing + "En tu agenda no dice dónde es «\(event.title)». Elige el lugar y \(using.map { "te abro \($0.name)" } ?? "te abro el camino")."
            // Solo la persona sabe dónde queda: se pregunta ahí mismo, una vez.
            case .to(let place) where place.point == nil && !LeaveTime.isOnTheMap(place.name) && !LeaveTime.isAnyNearby(place.name):
                return missing + "¿Dónde queda \(said)? Lo eliges una vez, y la próxima voy directo."
            case .to:
                guard let using else { return missing + "¿Con qué app quieres llegar \(there)?" }
                return missing + "Te abro el camino \(there) en \(using.name)."
            }
        case .next(let app):
            doorAsked = door
            let missing = missing(app), using = missing.isEmpty ? app ?? routeApp : routeApp
            if let next = nextStop() {
                let what = "«\(next.event.title)» es \(NotificationCopy.atClock(next.event.startTime))."
                return missing + (using.map { "Te abro \($0.name) con el camino a \(next.place.name): \(what)" } ?? "¿Con qué app quieres llegar a \(next.place.name)? \(what)")
            }
            guard app != nil else { return "¿A dónde vas? Elige el lugar y \(using.map { "te abro \($0.name)" } ?? "te abro el camino")." }
            return missing + "Te abro \((using ?? .maps).name)."
        case .page(let page):
            doorAsked = door
            return said(opening: page)
        case .wish(let wish): return take(wish)
        case .help: return ""
        }
    }

    /// Con la que dijo o la de siempre, si sirve para eso: Waze no lleva a pie ni en metro.
    func app(_ said: RouteApp?, for mode: TravelMode?) -> RouteApp? {
        guard said == nil, let mode, mode != .driving, routeApp == .waze else { return said ?? routeApp }
        return OutsideApps.shared.routes.contains(.google) ? .google : .maps
    }

    private func missing(_ app: RouteApp?) -> String {
        app.flatMap { OutsideApps.shared.routes.contains($0) ? nil : $0 }.map { "\($0.name) no está en este iPhone. " } ?? ""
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
        case .routes: return "No hay nada que conectar: tocas el lugar de una actividad y te abro el camino\(routeApp.map { " en \($0.name)" } ?? ""). Ahí lo pruebas y eliges con qué app."
        case .reach: return "No hay nada que conectar: en algo como «Llamar a Ana» tocas el teléfono y eliges cómo. Te dejo los pasos."
        case .connections: return "Ahí están las apps con que trabajo, cada una con sus pasos."
        case .style: return "Ahora te hablo con el tono «\(settings.novaPersonality.displayName)». Ahí lo cambias, y ves cómo queda antes de salir."
        case .writing: return toldOfWriting + " Ahí lo cambias."
        case .plus: return "Ahí ves qué trae Focus Plus, cuánto cuesta y cómo cancelarlo."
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

    enum RouteResult: Equatable {
        case opened
        /// Falta saber cuál es, o dónde queda: se le pregunta. Con lo que encontró el mapa, para elegir.
        case which([PlaceFinder.Found])
        case failed
    }

    /// Busca primero el punto, si esa app parte a navegar con él. Si no está claro cuál es, no abre nada: lo pregunta.
    func openRoute(to place: Destination, with app: RouteApp, mode: TravelMode?) async -> RouteResult {
        var place = place
        if place.point == nil {
            if app == .waze, placeBook.inWaze?.contains(PlaceName.key(place.name)) == true, let own = RouteApp.wazeOwn(place.name) { return await OutsideApps.shared.open(own) ? .opened : .failed }
            // «Casa de Ana», «el dentista»: lo que encontrara el mapa serían los de otros.
            guard LeaveTime.isOnTheMap(place.name) || LeaveTime.isAnyNearby(place.name) else { return .which([]) }
            // «La farmacia más cercana» la encuentra Focus también para Mapas, que buscaría un lugar con ese nombre.
            let isNearest = LeaveTime.nearest(place.name) != nil
            if app.needsPoint || isNearest {
                switch await TravelTimes.shared.locate(place, city: aboutMe.home) {
                case .sure(let found): place = Destination(isNearest ? found.name : place.name, address: found.address, latitude: found.latitude, longitude: found.longitude)
                case .unsure(let found): return .which(found)
                case .nothing: return .which([])
                // Sin internet, o Apple Maps no contesta: esa app lo busca con las palabras, si sabe.
                case .offline: break
                }
            }
        }
        guard let url = app.url(to: place, mode: mode ?? settings.travelMode ?? .driving) else { return .failed }
        return await OutsideApps.shared.open(url) ? .opened : .failed
    }

    /// Eligió cuál es, y la próxima vez va directo. Lo suyo («la oficina», «casa de Ana») queda en «Tus lugares», donde se cambia; lo demás,
    /// solo con su punto. «La farmacia» es la que quede más cerca cada vez, así que no se guarda.
    @discardableResult
    func remember(_ found: PlaceFinder.Found, as place: Destination) -> Destination {
        let there = Destination(place.name, address: found.address ?? found.name, latitude: found.latitude, longitude: found.longitude)
        guard !LeaveTime.isAnyNearby(place.name) else { return there }
        if LeaveTime.isOnTheMap(place.name), placeBook.place(named: place.name) == nil {
            var book = placeBook
            // «El Jumbo» queda como se llama: «Jumbo».
            book.remember(KnownPoint(name: PlaceGuess.isSameName(found.name, place.name) ? found.name : place.name, address: there.address, latitude: found.latitude, longitude: found.longitude))
            savePlaces(book)
        } else { savePlace(SavedPlace(name: PlaceName.display(place.name), latitude: found.latitude, longitude: found.longitude, address: there.address)) }
        // «Sal a las 3:05» era hasta el otro.
        forgetTrips(to: place.name)
        return there
    }

    /// La actividad no decía dónde es: queda anotado en ella. La de otro calendario no se cambia por esto.
    func note(_ found: PlaceFinder.Found, on event: FocusEvent) -> Destination {
        if event.effectiveSource == .local, var now = events.first(where: { $0.id == event.id }) {
            now.location = found.label
            updateEvent(now)
            keep(found)
        }
        return Destination(found.label, address: found.address, latitude: found.latitude, longitude: found.longitude)
    }

    /// El lugar escrito entero, como queda en la actividad, ya trae su punto.
    func keep(_ found: PlaceFinder.Found) {
        var book = placeBook
        book.remember(KnownPoint(name: found.label, address: found.address, latitude: found.latitude, longitude: found.longitude))
        savePlaces(book)
    }

    func forgetPoint(_ place: String) {
        var book = placeBook
        book.forget(place)
        savePlaces(book)
    }

    /// «Usar la casa que tengo en Waze»: desde ahora parte hacia ella sin preguntar.
    func useWazeOwn(_ place: Destination) {
        var book = placeBook
        book.inWaze = Array(Set((book.inWaze ?? []) + [PlaceName.key(place.name)])).sorted()
        savePlaces(book)
    }
}
