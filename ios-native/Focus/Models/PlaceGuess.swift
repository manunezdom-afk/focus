import CoreLocation
import Foundation

/// Lo que contestó el mapa al buscar un lugar: ¿es uno solo, y es ese? Waze parte a navegar apenas recibe el punto, así que mandar a
/// la persona a otra parte es peor que preguntarle cuál (pedido del dueño, 01-01-2027: que Waze funcione perfecto).
enum PlaceGuess: Equatable {
    case sure(PlaceFinder.Found)
    /// Hay varios con ese nombre, queda lejos o no se parece del todo. Primero los que se llaman igual, del más cercano al más lejano.
    case unsure([PlaceFinder.Found])
    case nothing, offline

    /// Más lejos que esto se confirma una vez: con el mismo nombre puede haber otro cerca que el mapa no conoce.
    static let far: CLLocationDistance = 60_000
    static let limit = 10

    init(_ found: [PlaceFinder.Found], for said: String, here: CLLocation?) {
        let all = Self.apart(found)
        guard !all.isEmpty else { self = .nothing; return }
        let wanted = Wanted(said), fits = all.filter(wanted.fits)
        // «Clínica Santa María» trae también su estacionamiento y su laboratorio: la que se llama igual es la que dijo.
        let same = fits.filter { Self.key($0.name) == Self.key(said) }
        if let one = same.count == 1 ? same.first : fits.count == 1 ? fits.first : nil, here.map({ one.distance(from: $0) <= Self.far }) != false || one.isTown,
           // «La farmacia»: que una sola se llame así no la hace la que quería. «Terminal de Buses 511» es una calle, y ese número no lo dijo nadie.
           all.count == 1 || !LeaveTime.isAnyNearby(said), !wanted.numbers.isEmpty || !one.isNumberedStreet {
            self = .sure(one)
            return
        }
        self = .unsure(Array(Self.ordered(found, for: said, here: here).prefix(Self.limit)))
    }

    /// Para elegir. Una tienda con varios locales: el más cercano primero, que el mapa no siempre los da así. Lo demás, en el orden del
    /// mapa, que pone el aeropuerto antes que sus hoteles.
    static func ordered(_ found: [PlaceFinder.Found], for said: String, here: CLLocation?) -> [PlaceFinder.Found] {
        func nearest(_ found: [PlaceFinder.Found]) -> [PlaceFinder.Found] { here.map { here in found.sorted { $0.distance(from: here) < $1.distance(from: here) } } ?? found }
        func without(_ some: [PlaceFinder.Found], _ others: [PlaceFinder.Found]) -> [PlaceFinder.Found] { some.filter { one in !others.contains { $0.id == one.id } } }
        let all = apart(found)
        // «Supermercado»: ninguno se llama así, y sirve cualquiera. Entre las ferreterías el mapa mezcla una cerrajería: la que lo dice en su
        // nombre va antes, aunque quede un poco más allá.
        guard !LeaveTime.isAnyNearby(said) else {
            let what = Wanted(LeaveTime.nearest(said) ?? said).own
            func cost(_ one: PlaceFinder.Found, _ here: CLLocation) -> Double {
                one.distance(from: here) + (words(one.name).contains { name in what.contains { name.hasPrefix($0) } } ? 0 : 3_000)
            }
            return here.map { here in all.sorted { cost($0, here) < cost($1, here) } } ?? all
        }
        let fits = all.filter(Wanted(said).fits), same = fits.filter { key($0.name) == key(said) }
        return nearest(same) + without(fits, same) + without(all, fits)
    }

    /// Lo que dijo la persona, palabra por palabra.
    private struct Wanted {
        /// Las que distinguen a ese lugar: «Alemana», en «la clínica Alemana».
        let own: [String]
        let numbers: [String]

        init(_ said: String) {
            let words = PlaceGuess.words(said), names = words.filter { $0.count > 2 && $0.contains(where: \.isLetter) && !PlaceGuess.small.contains($0) }
            let special = names.filter { !LeaveTime.common.contains($0) }
            own = special.isEmpty ? names : special
            // El número de una calle. Uno de siete cifras es el código postal que agrega un calendario, y el mapa no siempre lo escribe.
            numbers = words.filter { (2...5).contains($0.count) && $0.allSatisfy(\.isNumber) }
        }

        func fits(_ found: PlaceFinder.Found) -> Bool {
            let name = Set(PlaceGuess.words(found.name)), all = name.union(PlaceGuess.words([found.address, found.text].compactMap { $0 }.joined(separator: " ")))
            let missing = own.filter { !all.contains($0) }.count
            // La dirección completa de una invitación trae la región y el país: que falte una de cada cuatro no la hace otra.
            guard !own.isEmpty, missing == 0 || own.count >= 5 && missing * 4 <= own.count else { return false }
            // «Libertad 1234» sin su número es la mitad de la calle.
            if !numbers.isEmpty { return numbers.contains(where: all.contains) }
            // «Universidad de Valparaíso» no es la «Avenida Universidad» que queda en Valparaíso.
            return own.contains(where: name.contains)
        }
    }

    /// El mapa repite algunos: el mismo nombre a pocos metros es el mismo lugar.
    private static func apart(_ found: [PlaceFinder.Found]) -> [PlaceFinder.Found] {
        found.reduce(into: []) { kept, next in
            if !kept.contains(where: { key($0.name) == key(next.name) && $0.distance(from: CLLocation(latitude: next.latitude, longitude: next.longitude)) < 80 }) { kept.append(next) }
        }
    }

    private static let small: Set<String> = ["del", "los", "las", "una", "con", "por", "para", "nro"]
    /// Como se escriben en una dirección y como las escribe el mapa.
    private static let short = ["av": "avenida", "avda": "avenida", "ave": "avenida", "sta": "santa", "sto": "santo", "gral": "general", "pdte": "presidente",
                                "pje": "pasaje", "psje": "pasaje", "prof": "profesor", "dr": "doctor", "dra": "doctora", "hosp": "hospital", "univ": "universidad"]

    static func words(_ text: String) -> [String] { LeaveTime.words(text).map { short[$0] ?? $0 } }
    /// «El Jumbo» y «Jumbo» son el mismo nombre.
    static func isSameName(_ one: String, _ other: String) -> Bool { key(one) == key(other) }
    private static func key(_ text: String) -> String { words(text).filter { $0.count > 2 && !small.contains($0) || $0.contains(where: \.isNumber) }.joined(separator: " ") }
}

extension PlaceFinder.Found {
    func distance(from here: CLLocation) -> CLLocationDistance { CLLocation(latitude: latitude, longitude: longitude).distance(from: here) }

    /// «Jumbo, Av. Argentina 51, Valparaíso»: como se escribe en una actividad. Solo el nombre podría ser cualquiera de ellos.
    var label: String {
        guard let address, !address.isEmpty, address != name else { return name }
        return address.hasPrefix(name) ? address : "\(name), \(address)"
    }

    /// Una ciudad entera: quien la nombró sabe que queda lejos.
    var isTown: Bool { address == nil || address == name }

    /// «Terminal de Buses 511-512»: el mapa no encontró el lugar sino una calle que se llama parecido, y eligió un número.
    var isNumberedStreet: Bool {
        address?.hasPrefix(name) == true && PlaceGuess.words(name).contains { (2...5).contains($0.count) && $0.allSatisfy(\.isNumber) }
    }

    /// «a 400 m», «a 1,7 km», «a 97 km».
    static func away(_ meters: CLLocationDistance, locale: Locale = .current) -> String {
        if meters < 950 { return "a \(max(50, Int((meters / 50).rounded()) * 50)) m" }
        let kilometers = meters / 1000
        return "a \(kilometers.formatted(.number.precision(.fractionLength(kilometers < 10 ? 0...1 : 0...0)).locale(locale))) km"
    }
}
