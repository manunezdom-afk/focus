import Foundation

/// Cómo se habla con alguien, y con qué app.
enum ReachMeans: String, CaseIterable, Identifiable {
    case call, faceTime, whatsApp, message

    var id: String { rawValue }
    var name: String {
        switch self {
        case .call: return "Llamar"
        case .faceTime: return "FaceTime"
        case .whatsApp: return "WhatsApp"
        case .message: return "Mensaje"
        }
    }
    var symbol: String {
        switch self {
        case .call: return "phone"
        case .faceTime: return "video"
        case .whatsApp, .message: return "message"
        }
    }
}

/// Una llamada o un mensaje por abrir. `text`: lo que Focus deja escrito; lo manda la persona.
struct ReachAsk: Equatable, Identifiable {
    var who: String?
    var number: String?
    var means: ReachMeans
    var text: String?

    var id: String { "\(means.rawValue)|\(who ?? "")|\(number ?? "")|\(text ?? "")" }
}

extension FocusTask {
    /// «Llamar al dentista»: a quién, si esta tarea es eso.
    var reach: Reach? { done ? nil : Reach.of(title) }
}

extension FocusEvent {
    var reach: Reach? {
        guard status != .cancelled else { return nil }
        return Reach.of(title, notes: subtitle)
    }
}

/// «Llamar», «WhatsApp»: a quién y a qué número.
extension FocusDataStore {
    /// Con lo que se abre al tocar: a quien hay que llamar se le llama, y a quien hay que escribirle, por WhatsApp si lo tiene.
    func usualMeans(for reach: Reach) -> ReachMeans {
        switch reach.way {
        case .call: return .call
        case .video: return .faceTime
        case .write: return writingMeans
        }
    }

    var writingMeans: ReachMeans { OutsideApps.shared.has("whatsapp") ? .whatsApp : .message }

    /// Las que hay en este iPhone, con la de siempre primero.
    func means(for reach: Reach) -> [ReachMeans] {
        let usual = usualMeans(for: reach)
        return [usual] + ReachMeans.allCases.filter { $0 != usual && ($0 != .whatsApp || OutsideApps.shared.has("whatsapp")) }
    }

    /// El que venía escrito, o el que ya eligió para esa persona.
    func number(for reach: Reach) -> String? { reach.number ?? phoneBook.entry(for: reach.who)?.number }
    func number(for who: String?) -> String? { who.flatMap { phoneBook.entry(for: $0)?.number } }

    /// «Reunión con Ana»: Ana, si su número ya se sabe. Un solo nombre: con dos no se adivina a cuál.
    func known(in title: String) -> String? {
        let words = Set(AboutMe.fold(title).split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let named = phoneBook.entries.filter { entry in Reach.key(entry.name).split(separator: " ").allSatisfy { words.contains(String($0)) } }
        return named.count == 1 ? named[0].name : nil
    }

    @discardableResult
    func savePhone(_ number: String, for who: String, contact: String? = nil) -> Bool {
        var book = phoneBook
        book.save(number, for: who, contact: contact)
        return savePhones(book)
    }

    func forgetPhone(of who: String) {
        var book = phoneBook
        book.remove(who)
        savePhones(book)
    }

    /// Los eligió sin cuenta y acaba de entrar: siguen con ella.
    func receivePhones(_ guest: PhoneBook) {
        guard !guest.entries.isEmpty else { return }
        var book = phoneBook
        for entry in guest.entries.reversed() where book.entry(for: entry.name) == nil { book.save(entry.number, for: entry.name, contact: entry.contact, now: entry.savedAt) }
        savePhones(book)
    }

    enum ReachResult: Equatable {
        case opened
        /// Falta saber a qué número.
        case needsNumber
        /// WhatsApp lo pide con el código del país, y no viene.
        case needsCountry
        /// El iPhone no lo pudo abrir.
        case failed
    }

    /// Abre la llamada o la conversación. Lo escrito queda sin mandar.
    func open(_ ask: ReachAsk) async -> ReachResult {
        let number = ask.number ?? number(for: ask.who)
        let url: URL?
        switch ask.means {
        case .call:
            guard let number else { return .needsNumber }
            url = ReachLink.call(number)
        case .faceTime:
            guard let number else { return .needsNumber }
            url = ReachLink.faceTime(number)
        case .message:
            guard number != nil || ask.text != nil else { return .needsNumber }
            url = ReachLink.message(number, text: ask.text)
        case .whatsApp:
            guard let number else {
                // Con algo escrito, la conversación se elige en WhatsApp.
                guard ask.text != nil else { return .needsNumber }
                url = ReachLink.whatsApp(nil, text: ask.text)
                break
            }
            guard let whole = PhoneNumber.international(number) else {
                guard ask.text != nil else { return .needsCountry }
                url = ReachLink.whatsApp(nil, text: ask.text)
                break
            }
            url = ReachLink.whatsApp(whole, text: ask.text)
        }
        guard let url else { return .needsNumber }
        return await OutsideApps.shared.open(url) ? .opened : .failed
    }
}
