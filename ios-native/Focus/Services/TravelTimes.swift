import CoreLocation
import MapKit

/// Cuánto se demora en llegar, según Apple Maps. Se pregunta con la app abierta: la posición y el
/// lugar van a Apple para calcularlo, y Focus solo guarda en el iPhone los minutos que contestó.
@MainActor
final class TravelTimes {
    static let shared = TravelTimes()

    /// Volver a abrir la app un rato después repite la pregunta: el tráfico cambia.
    static let freshFor: TimeInterval = 10 * 60
    private var places: [String: MKMapItem] = [:]
    private var located: [String: PlaceFinder.Found] = [:]

    private init() {}

    /// Los viajes de lo que viene. Los que siguen frescos se conservan; el que no se pudo calcular
    /// ahora se queda con lo último que se supo, si todavía es para esa hora y ese lugar.
    /// `points`: los lugares que la persona ya eligió. El tiempo es hasta ahí, no hasta otro con el mismo nombre.
    func trips(for events: [FocusEvent], among agenda: [FocusEvent], mode: TravelMode, known: [Trip], points: [String: Destination] = [:], now: Date) async -> [Trip] {
        #if DEBUG
        if let minutes = Self.preview {
            return events.map { Trip(eventID: $0.id, start: $0.startTime, place: $0.placeLabel ?? "", found: $0.placeLabel ?? "", seconds: TimeInterval(minutes * 60), mode: mode, checkedAt: now) }
        }
        #endif
        guard !events.isEmpty else { return [] }
        var here: CLLocation?, asked = false, result: [Trip] = []
        for event in events {
            let before = known.first { $0.fits(event) }
            let from = LeaveTime.previousPlace(to: event, among: agenda)
            if let before, before.from == from, now.timeIntervalSince(before.checkedAt) < Self.freshFor, before.mode == mode || mode == .transit {
                result.append(before)
                continue
            }
            if !asked { here = await HomeCity.shared.whereabouts(); asked = true }
            guard let here else {
                if let before { result.append(before) }
                continue
            }
            if let trip = await trip(to: event, from: from, near: here, mode: mode, points: points, now: now) { result.append(trip) } else if let before { result.append(before) }
        }
        return result
    }

    private func trip(to event: FocusEvent, from origin: String?, near here: CLLocation, mode: TravelMode, points: [String: Destination], now: Date) async -> Trip? {
        func item(_ place: String) async -> MKMapItem? {
            guard let known = points[place], let latitude = known.latitude, let longitude = known.longitude else { return await find(place, near: here) }
            let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude)))
            item.name = place
            return item
        }
        guard let place = event.placeLabel, let destination = await item(place) else { return nil }
        var start = MKMapItem(placemark: MKPlacemark(coordinate: here.coordinate)), from: String?
        if let origin, let item = await item(origin) { start = item; from = origin }
        // Sin transporte público en la zona, Apple no contesta: se da el tiempo en auto, y se dice.
        for way in mode == .transit ? [TravelMode.transit, .driving] : [mode] {
            guard let seconds = await seconds(from: start, to: destination, mode: way, arriving: event.startTime), seconds <= LeaveTime.longest else { continue }
            return Trip(eventID: event.id, start: event.startTime, place: place, found: destination.name ?? place, seconds: seconds, mode: way, checkedAt: now, from: from)
        }
        return nil
    }

    private func seconds(from start: MKMapItem, to end: MKMapItem, mode: TravelMode, arriving: Date) async -> TimeInterval? {
        let request = MKDirections.Request()
        request.source = start
        request.destination = end
        request.transportType = switch mode { case .driving: .automobile; case .transit: .transit; case .walking: .walking }
        request.arrivalDate = arriving
        return try? await MKDirections(request: request).calculateETA().expectedTravelTime
    }

    /// El lugar en el mapa, cerca de donde está. Si lo que aparece no se parece a lo que se buscó,
    /// es mejor no decir nada que mandar a la persona a otra parte.
    private func find(_ place: String, near here: CLLocation) async -> MKMapItem? {
        if let found = places[place] { return found }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = place
        request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 60_000, longitudinalMeters: 60_000)
        guard let items = try? await MKLocalSearch(request: request).start().mapItems else { return nil }
        let found = items.first { item in
            let mark = item.placemark
            return LeaveTime.matches(place, found: [item.name, mark.thoroughfare, mark.subThoroughfare, mark.locality, mark.subLocality, mark.title])
        }
        if let found { places[place] = found }
        return found
    }

    /// Dónde queda, para las apps que parten a navegar con el punto. No pide la ubicación.
    func locate(_ place: Destination, city: String?) async -> PlaceGuess {
        let said = place.address ?? place.name
        if let found = located[said] { return .sure(found) }
        // Con el permiso ya dado, la primera vez el iPhone todavía no dice dónde está: sin eso, «Jumbo» sería cualquiera del país.
        let nearest = LeaveTime.nearest(said), here = await HomeCity.shared.near(isNow: nearest != nil)
        switch await PlaceFinder.look(for: LeaveTime.searched(said), city: city, limit: 25) {
        case .results(let found):
            let guess = PlaceGuess(found, for: said, here: here)
            // «La farmacia más cercana»: ya dijo cuál. Mañana puede ser otra, así que no se guarda.
            if nearest != nil, let here, case .unsure(let some) = guess, let first = some.first, first.distance(from: here) <= PlaceGuess.far { return .sure(first) }
            if case .sure(let one) = guess, nearest == nil { located[said] = one }
            return guess
        case .offline: return .offline
        default: return .nothing
        }
    }

    #if DEBUG
    /// QA (`--ui-testing --travel-preview=25`): sin permiso, GPS ni internet. 0 es que no se pudo calcular.
    static var preview: Int? {
        let args = CommandLine.arguments, flag = "--travel-preview="
        guard args.contains("--ui-testing"), let value = args.first(where: { $0.hasPrefix(flag) })?.dropFirst(flag.count) else { return nil }
        return Int(value)
    }
    #endif
}
