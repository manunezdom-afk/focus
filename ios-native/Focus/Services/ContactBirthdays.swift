import Contacts
import Foundation

/// Los cumpleaños que ya están en los contactos del iPhone. Elegir a alguien no necesita permiso; buscar en todos, sí, y lo da la
/// persona (pedido del dueño, 31-12-2026). Se lee solo el nombre y la fecha, aquí mismo: de quien no se agrega no queda nada.
enum ContactBirthdays {
    enum Access: String {
        /// Todavía no se le pregunta: lo hace el iPhone, una sola vez.
        case unasked
        case all
        /// Desde iOS 18 se puede compartir solo algunos.
        case some
        case denied
    }

    struct Found: Identifiable, Equatable {
        let id = UUID()
        let people: [Birthday]
        /// Cuántos contactos se revisaron.
        let seen: Int
    }

    static var access: Access {
        #if DEBUG
        if let preview { return preview }
        #endif
        let status = CNContactStore.authorizationStatus(for: .contacts)
        if #available(iOS 18, *), status == .limited { return .some }
        switch status {
        case .authorized: return .all
        case .notDetermined: return .unasked
        default: return .denied
        }
    }

    /// Muestra la pregunta del iPhone. Después se cambia en sus Ajustes.
    static func ask() async -> Access {
        #if DEBUG
        if preview != nil { return .all }
        #endif
        _ = try? await CNContactStore().requestAccess(for: .contacts)
        return access
    }

    /// `nil` si el iPhone no dejó leerlos.
    static func search() async -> Found? {
        #if DEBUG
        if preview != nil { return previewed }
        #endif
        return await Task.detached(priority: .userInitiated) {
            let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNicknameKey, CNContactBirthdayKey] as [CNKeyDescriptor]
            var people: [Birthday] = [], seen = 0
            do {
                try CNContactStore().enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { contact, _ in
                    seen += 1
                    if let person = Birthdays.from(contact) { people.append(person) }
                }
            } catch { return nil }
            return Found(people: people, seen: seen)
        }.value
    }

    #if DEBUG
    /// `--ui-testing --contacts-preview=unasked|all|some|denied`: el permiso, sin preguntar nada. `none`: dado, y nadie tiene fecha.
    private static let asked = CommandLine.arguments.contains("--ui-testing")
        ? CommandLine.arguments.first { $0.hasPrefix("--contacts-preview=") }.map { String($0.dropFirst("--contacts-preview=".count)) } : nil
    private static let preview = asked.map { Access(rawValue: $0) ?? .all }

    private static var previewed: Found {
        guard asked != "none" else { return Found(people: [], seen: 214) }
        let people = [("Marta Ríos", 14, 2, 1961), ("Diego Paz", 3, 5, nil), ("Paula Vera", 21, 8, 1990), ("Tomás Lagos", 30, 11, nil)]
        return Found(people: people.map { Birthday(name: $0.0, month: $0.2, day: $0.1, year: $0.3) }, seen: 214)
    }
    #endif
}
