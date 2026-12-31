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

    private init() {}

    /// Los viajes de lo que viene. Los que siguen frescos se conservan; el que no se pudo calcular
    /// ahora se queda con lo último que se supo, si todavía es para esa hora y ese lugar.
    func trips(for events: [FocusEvent], among agenda: [FocusEvent], mode: TravelMode, known: [Trip], now: Date) async -> [Trip] {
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
            if let trip = await trip(to: event, from: from, near: here, mode: mode, now: now) { result.append(trip) } else if let before { result.append(before) }
        }
        return result
    }

    private func trip(to event: FocusEvent, from origin: String?, near here: CLLocation, mode: TravelMode, now: Date) async -> Trip? {
        guard let place = event.placeLabel, let destination = await find(place, near: here) else { return nil }
        var start = MKMapItem(placemark: MKPlacemark(coordinate: here.coordinate)), from: String?
        if let origin, let item = await find(origin, near: here) { start = item; from = origin }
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
    private func find(_ place: String, near here: CLLocation?, city: String? = nil) async -> MKMapItem? {
        if let found = places[place] { return found }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = place
        if let here { request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 60_000, longitudinalMeters: 60_000) }
        // Sin saber dónde está, la ciudad en que vive evita el mismo nombre en otro país.
        else if let city { request.naturalLanguageQuery = "\(place), \(city)" }
        guard let items = try? await MKLocalSearch(request: request).start().mapItems else { return nil }
        let found = items.first { item in
            let mark = item.placemark
            return LeaveTime.matches(place, found: [item.name, mark.thoroughfare, mark.subThoroughfare, mark.locality, mark.subLocality, mark.title])
        }
        if let found { places[place] = found }
        return found
    }

    /// Dónde queda, para las apps que no buscan por el nombre. No pide la ubicación. `nil`: no aparece, o lo que aparece no se parece.
    func locate(_ place: Destination, city: String?) async -> Destination? {
        guard place.point == nil else { return place }
        #if DEBUG
        if OutsideApps.preview != nil { return place.name.contains("Perdid") ? nil : Destination(place.name, latitude: -33.0458, longitude: -71.6197) }
        #endif
        guard let found = await find(place.address ?? place.name, near: await HomeCity.shared.whereabouts(), city: city) else { return nil }
        let point = found.placemark.coordinate
        return Destination(place.name, address: found.placemark.title, latitude: point.latitude, longitude: point.longitude)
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
