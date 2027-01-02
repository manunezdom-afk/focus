import Foundation

// Focus Plus: la suscripción para conversar más y pedir más encargos. Ver `docs/focus-2/PLUS.md`.

/// Cómo está la cuenta, tal como lo cuenta el servidor (`api/me/plan.js`). Cuánto trae cada plan viene de allá: aquí no se repite
/// ningún número, así lo que se promete es siempre lo que se aplica.
struct PlusPlan: Equatable, Sendable {
    struct Amount: Decodable, Equatable, Sendable { let messages: Int, errands: Int }
    /// Por qué lo tiene: lo compró, ya usaba Focus antes de que existiera, o se lo dieron.
    enum Source: String, Sendable { case store = "app_store", founder, gift }

    /// Si se le puede ofrecer a esta cuenta.
    let onSale: Bool
    let isActive: Bool
    var source: Source?
    /// Hasta cuándo está pagado.
    var until: Date?
    let free: Amount
    let paid: Amount
}

extension PlusPlan: Decodable {
    private enum Key: String, CodingKey { case onSale, isActive, source, until, free, paid }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        onSale = try box.decode(Bool.self, forKey: .onSale)
        isActive = try box.decode(Bool.self, forKey: .isActive)
        free = try box.decode(Amount.self, forKey: .free)
        paid = try box.decode(Amount.self, forKey: .paid)
        // Uno que esta versión no conoce no puede botar lo demás.
        source = (try? box.decode(String.self, forKey: .source)).flatMap(Source.init)
        until = (try? box.decode(String.self, forKey: .until)).flatMap(Self.moment)
    }

    /// Con milésimas, como las escribe JavaScript, o sin ellas.
    private static func moment(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) ?? (try? Date(text, strategy: .iso8601))
    }
}

/// Lo que contesta el servidor al preguntarle o al mandarle una compra.
struct PlusAnswer: Decodable, Equatable, Sendable {
    enum Purchase: String, Sendable {
        /// Quedó en esta cuenta.
        case saved
        /// Ya se sabía algo más nuevo de esa compra, o la cuenta ya tenía más que eso.
        case older, kept
        /// La tiene otra cuenta de Focus.
        case elsewhere = "other_account"
        /// Ya venció o se devolvió.
        case over
        case noAccount = "no_account"
    }

    let plan: PlusPlan
    /// Qué pasó con la compra que se mandó.
    let purchase: Purchase?

    private enum Key: String, CodingKey { case plus, purchase }

    init(plan: PlusPlan, purchase: Purchase? = nil) { (self.plan, self.purchase) = (plan, purchase) }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        plan = try box.decode(PlusPlan.self, forKey: .plus)
        purchase = (try? box.decode(String.self, forKey: .purchase)).flatMap(Purchase.init)
    }
}

/// Una forma de pagarlo, con el precio que dice el App Store en la moneda de la persona.
struct PlusOffer: Identifiable, Equatable, Sendable {
    enum Period: String, CaseIterable, Sendable {
        case year, month
        /// Los mismos de App Store Connect y de `api/_lib/appStore.js`. Apple no deja cambiarlos ni usarlos de nuevo.
        var productID: String { "me.usefocus.app.plus.\(self == .year ? "yearly" : "monthly")" }
        var name: String { self == .year ? "Por año" : "Por mes" }
        fileprivate var each: String { self == .year ? "al año" : "al mes" }
    }

    let period: Period
    /// «$34.990».
    let price: String
    /// Lo que sale al mes, en la que se paga por año.
    var perMonth: String?
    /// Cuánto menos que pagar mes a mes, de 0 a 100.
    var saving: Int?
    /// Días gratis, si a esta persona todavía le tocan.
    var freeDays: Int?
    var id: Period { period }

    /// Debajo de la opción.
    var detail: String? {
        let parts = [perMonth.map { "\($0) al mes" }, saving.map { "\($0)\u{00A0}% menos" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// El botón dice lo que pasa al tocarlo.
    var action: String { freeDays.map { "Probar \($0) días gratis" } ?? "Suscribirme por \(price)" }

    /// Lo que se cobra, cada cuánto y cómo se deja. Se lee antes de comprar.
    var terms: String {
        let cost = "\(price) \(period.each)"
        return (freeDays.map { "Los primeros \($0) días son gratis y después son \(cost)." } ?? "Son \(cost).")
            + " Lo cobra Apple y se renueva solo. Para dejarlo, cancela en tu cuenta de Apple al menos un día antes."
    }

    /// Cuánto menos sale al año que pagar doce meses. Hacia abajo: nunca se promete de más.
    static func saving(year: Decimal, month: Decimal) -> Int? {
        let whole = month * 12
        guard year > 0, whole > year else { return nil }
        // Por `Double`: el entero de un decimal con muchas cifras sale mal.
        let percent = Int(NSDecimalNumber(decimal: (whole - year) / whole * 100).doubleValue)
        return percent >= 5 ? percent : nil
    }
}

/// Lo que se cuenta de una suscripción que ya se tiene.
struct PlusRenewal: Equatable, Sendable {
    /// La persona no la canceló.
    let renews: Bool
    /// Lo que se cobrará.
    var price: String?
    /// Está en los días gratis.
    var isTrial = false
}

extension PlusPlan {
    /// Cómo lo tiene y hasta cuándo, en una frase.
    func standing(_ renewal: PlusRenewal?, calendar: Calendar = .current) -> String {
        switch source {
        case .founder: return "Lo tienes sin pagar, por usar Focus desde el principio."
        case .gift, nil: return "Lo tienes sin pagar."
        case .store:
            guard let until else { return "Tu suscripción está activa." }
            let day = until.formatted(Date.FormatStyle(locale: Locale(identifier: "es"), calendar: calendar, timeZone: calendar.timeZone).day().month(.wide))
            guard let renewal else { return "Está pagado hasta el \(day)." }
            guard renewal.renews else { return "Lo tienes hasta el \(day). Después no se renueva ni se cobra." }
            let cost = renewal.price.map { " por \($0)" } ?? ""
            return renewal.isTrial ? "Estás en tus días gratis. El \(day) empieza a pagarse\(cost)." : "Se renueva el \(day)\(cost)."
        }
    }

    /// La fila de Ajustes.
    func summary(_ renewal: PlusRenewal?) -> String { onSale ? "\(paid.messages) mensajes al día y \(paid.errands) encargos al mes" : standing(renewal) }
}
