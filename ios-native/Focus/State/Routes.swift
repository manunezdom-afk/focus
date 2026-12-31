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
