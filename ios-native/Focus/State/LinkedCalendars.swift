import Foundation
import SwiftUI

/// Los calendarios que la persona agregó con un enlace. Los lee este iPhone, directo: el enlace no pasa por Focus en la nube ni
/// por la IA. Lo que traen se guarda aquí, para que la agenda y los avisos lo tengan sin internet.
@MainActor
final class LinkedCalendars: ObservableObject {
    static let shared = LinkedCalendars()

    enum Problem: Error, Equatable {
        case notLink
        /// Abre una página, o no es un calendario.
        case notCalendar(LinkedCalendar.Kind)
        /// El servicio ya no lo reconoce.
        case gone
        case offline, unavailable, tooBig, notSaved
        case already(String)
        case tooMany

        var text: String {
            switch self {
            case .notLink: return "Ahí no hay un enlace. Cópialo entero, desde «https» o «webcal» hasta el final."
            case .notCalendar(.google): return "Ese enlace es para ver el calendario. El que sirve en Google se llama «Dirección secreta en formato iCal»."
            case .notCalendar: return "Ese enlace abre una página y no un calendario. El que sirve casi siempre termina en «.ics»."
            case .gone: return "Ese enlace ya no sirve. Copia uno nuevo desde tu calendario y agrégalo otra vez."
            case .offline: return "No hay conexión a internet. Inténtalo de nuevo cuando vuelva."
            case .unavailable: return "El calendario no respondió. Espera un momento e inténtalo de nuevo."
            case .tooBig: return "Ese calendario es demasiado grande para leerlo aquí."
            case .notSaved: return "No se pudo guardar en este iPhone. Revisa el espacio disponible e inténtalo de nuevo."
            case .already(let name): return "Ese calendario ya está: es «\(name)»."
            case .tooMany: return "Ya tienes \(LinkedCalendars.maximum). Quita uno para agregar otro."
            }
        }
    }

    /// Lo que respondió el servicio. `body` vacío: no cambió desde la última vez.
    struct Answer { var body: Data?; var tag: String?; var modified: String? }
    typealias Transport = (URLRequest) async throws -> (Data, HTTPURLResponse)

    static let maximum = 6
    static let freshFor: TimeInterval = 3_600
    static let maximumBytes = 8 * 1_048_576

    @Published private(set) var calendars: [LinkedCalendar] = []
    @Published private(set) var reading: Set<UUID> = []
    /// Por qué no se pudo leer la última vez. Se borra al leer bien.
    @Published private(set) var problems: [UUID: Problem] = [:]
    @Published private(set) var isAdding = false
    private(set) var shelves: [UUID: LinkedCalendar.Shelf] = [:]
    var onChange: (() -> Void)?

    private let vault: ConnectorVault
    private let transport: Transport
    private let clock: () -> Date
    private var owner = ""
    private var readings: [UUID: Task<Void, Never>] = [:]

    init(vault: ConnectorVault = .keychain, transport: @escaping Transport = LinkedCalendars.live, clock: @escaping () -> Date = Date.init) {
        self.vault = vault
        #if DEBUG
        self.transport = Self.isPreview ? Self.previewAnswer : transport
        #else
        self.transport = transport
        #endif
        self.clock = clock
    }

    var events: [FocusEvent] { calendars.flatMap { shelves[$0.id]?.events ?? [] } }
    var wholeDays: [FocusEvent] { calendars.flatMap { shelves[$0.id]?.wholeDays ?? [] } }
    /// Lo mismo, visto en el calendario del iPhone.
    func isTwin(_ event: FocusEvent) -> Bool { shelves.values.contains { $0.twins.contains(LinkedCalendar.twin(event.title, event.startTime)) } }

    // MARK: - Lo guardado

    func reloadForCurrentAccount() {
        let current = FocusLocalStore.scopedStorageKey(for: "connections")
        guard current != owner else { return }
        owner = current
        readings.values.forEach { $0.cancel() }
        (readings, reading, problems, isAdding) = ([:], [], [:], false)
        calendars = FocusLocalStore.load([LinkedCalendar].self, forKey: .linkedCalendars) ?? []
        let saved = calendars.isEmpty ? [:] : FocusLocalStore.load([String: LinkedCalendar.Shelf].self, forKey: .linkedEvents) ?? [:]
        shelves = Dictionary(uniqueKeysWithValues: saved.compactMap { id, shelf in UUID(uuidString: id).map { ($0, shelf) } }.filter { pair in calendars.contains { $0.id == pair.0 } })
        // El Llavero sobrevive a borrar la app: un enlace sin su calendario ya no le sirve a nadie.
        if calendars.isEmpty, UIApplication.shared.isProtectedDataAvailable { vault.delete(key) }
    }

    private var key: String { "\(owner).links" }
    private var addresses: [String: URL] { vault.read(key).flatMap { try? JSONDecoder().decode([String: URL].self, from: $0) } ?? [:] }
    private func keep(_ addresses: [String: URL]) -> Bool {
        guard !addresses.isEmpty else { vault.delete(key); return true }
        return (try? JSONEncoder().encode(addresses)).map { vault.write(key, $0) } ?? false
    }

    @discardableResult
    private func save(_ next: [LinkedCalendar]) -> Bool {
        guard FocusLocalStore.saveSync(next, forKey: .linkedCalendars) else { return false }
        calendars = next
        return true
    }

    private func saveShelves() {
        FocusLocalStore.save(Dictionary(uniqueKeysWithValues: shelves.map { ($0.key.uuidString, $0.value) }), forKey: .linkedEvents)
    }

    // MARK: - Agregar y quitar

    /// Lo lee antes de guardarlo: así se sabe que sirve, y qué trajo.
    @discardableResult
    func add(_ address: CalendarAddress) async throws -> LinkedCalendar {
        guard !isAdding else { throw Problem.unavailable }
        let known = addresses
        if let id = known.first(where: { $0.value == address.url })?.key, let same = calendars.first(where: { $0.id.uuidString == id }) { throw Problem.already(same.name) }
        guard calendars.count < Self.maximum else { throw Problem.tooMany }
        let started = owner
        isAdding = true
        defer { if owner == started { isAdding = false } }
        let answer = try await fetch(address.url, kind: address.kind)
        let now = clock()
        guard let page = await Self.page(answer.body ?? Data(), now: now) else { throw Problem.notCalendar(address.kind) }
        guard owner == started else { throw Problem.unavailable }
        var calendar = LinkedCalendar(id: UUID(), name: name(for: address, page: page), kind: address.kind, host: address.host,
                                      colorHex: LinkedCalendar.colors.first { color in !calendars.contains { $0.colorHex == color } } ?? LinkedCalendar.colors[0], addedAt: now)
        (calendar.lastRead, calendar.tag, calendar.modified) = (now, answer.tag, answer.modified)
        let shelf = calendar.shelf(page, owner: owner, now: now)
        calendar.count = Self.ahead(shelf, now: now)
        guard keep(addresses.merging([calendar.id.uuidString: address.url]) { $1 }) else { throw Problem.notSaved }
        guard save(calendars + [calendar]) else {
            _ = keep(known)
            throw Problem.notSaved
        }
        shelves[calendar.id] = shelf
        saveShelves()
        onChange?()
        return calendar
    }

    private func name(for address: CalendarAddress, page: ICalendar.Page) -> String {
        let taken = Set(calendars.map(\.name)), own = page.name.map { String($0.prefix(60)) }
        let options = [address.kind.name, own, address.host].compactMap { $0 }
        return options.first { !taken.contains($0) } ?? "\(options[0]) \(calendars.count + 1)"
    }

    func remove(_ id: UUID) {
        readings[id]?.cancel()
        (readings[id], problems[id], shelves[id]) = (nil, nil, nil)
        reading.remove(id)
        var left = addresses
        left[id.uuidString] = nil
        _ = keep(left)
        let next = calendars.filter { $0.id != id }
        // Aunque no se pueda escribir el archivo, sin el enlace ya no hay nada que leer.
        if !save(next) { calendars = next }
        saveShelves()
        onChange?()
    }

    /// Cerrar sesión, borrar los datos o eliminar la cuenta también los quita.
    func removeAll() {
        readings.values.forEach { $0.cancel() }
        (readings, reading, problems, shelves, calendars) = ([:], [], [:], [:], [])
        vault.delete(key)
        FocusLocalStore.clear(.linkedCalendars)
        FocusLocalStore.clear(.linkedEvents)
    }

    @discardableResult
    func rename(_ id: UUID, to name: String) -> Bool {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !name.isEmpty else { return false }
        return change(id) { $0.name = name }
    }

    /// `false`: lo que trae se ve, pero no avisa.
    @discardableResult
    func setAlerts(_ on: Bool, for id: UUID) -> Bool { change(id) { $0.isSilent = on ? nil : true } }

    /// El nombre y los avisos van en cada actividad: se arman de nuevo con lo que ya se leyó, y se baja otra vez.
    private func change(_ id: UUID, _ edit: (inout LinkedCalendar) -> Void) -> Bool {
        guard let index = calendars.firstIndex(where: { $0.id == id }) else { return false }
        var next = calendars
        edit(&next[index])
        guard next != calendars else { return true }
        guard save(next) else { return false }
        if var shelf = shelves[id] {
            let calendar = next[index]
            func redone(_ event: FocusEvent, isAllDay: Bool) -> FocusEvent {
                var event = event
                event.externalCalendarId = "\(id.uuidString)|\(calendar.name)"
                return calendar.alerting(event, isAllDay: isAllDay)
            }
            (shelf.events, shelf.wholeDays) = (shelf.events.map { redone($0, isAllDay: false) }, shelf.wholeDays.map { redone($0, isAllDay: true) })
            shelves[id] = shelf
            saveShelves()
        }
        onChange?()
        return true
    }

    // MARK: - Leer

    func refresh(force: Bool = false) {
        let now = clock()
        for calendar in calendars where force || problems[calendar.id] != nil || calendar.lastRead.map({ abs(now.timeIntervalSince($0)) > Self.freshFor }) ?? true { read(calendar.id) }
    }

    @discardableResult
    func read(_ id: UUID) -> Task<Void, Never> {
        if let running = readings[id] { return running }
        let started = owner
        reading.insert(id)
        let task = Task { [weak self] in
            guard let self, let calendar = self.calendars.first(where: { $0.id == id }) else { return }
            var problem: Problem?, found: (page: ICalendar.Page, answer: Answer)?, isSame = false
            do {
                guard let url = self.addresses[id.uuidString] else { throw Problem.gone }
                // Un día nuevo mueve la ventana: lo que antes quedaba fuera ya puede entrar, y hay que leerlo entero.
                let isToday = calendar.lastRead.map { Calendar.current.isDate($0, inSameDayAs: self.clock()) } ?? false
                let answer = try await self.fetch(url, kind: calendar.kind, tag: isToday ? calendar.tag : nil, modified: isToday ? calendar.modified : nil)
                if let body = answer.body {
                    guard let page = await Self.page(body, now: self.clock()) else { throw Problem.notCalendar(calendar.kind) }
                    found = (page, answer)
                } else { isSame = true }
            } catch { problem = error as? Problem ?? .unavailable }
            guard !Task.isCancelled, self.owner == started else { return }
            self.readings[id] = nil
            self.reading.remove(id)
            guard let index = self.calendars.firstIndex(where: { $0.id == id }) else { return }
            // Un corte no borra lo último que se leyó.
            self.problems[id] = problem
            guard found != nil || isSame else { return }
            var next = self.calendars
            next[index].lastRead = self.clock()
            if let found {
                (next[index].tag, next[index].modified) = (found.answer.tag, found.answer.modified)
                let shelf = next[index].shelf(found.page, owner: self.owner, now: self.clock())
                next[index].count = Self.ahead(shelf, now: self.clock())
                let changed = shelf != self.shelves[id]
                self.save(next)
                guard changed else { return }
                self.shelves[id] = shelf
                self.saveShelves()
                self.onChange?()
            } else { self.save(next) }
        }
        readings[id] = task
        return task
    }

    static func ahead(_ shelf: LinkedCalendar.Shelf, now: Date) -> Int {
        shelf.events.filter { $0.startTime > now }.count + shelf.wholeDays.filter { ($0.endTime ?? $0.startTime) > now }.count
    }

    /// Lo próximo que trae ese calendario.
    func next(of id: UUID, now: Date) -> [FocusEvent] { shelves[id]?.events.filter { $0.startTime > now } ?? [] }

    /// «Agregué «Canvas» a tu agenda: trae 4 cosas por venir. Lo primero es «Control 3», el lunes a las 14:00.»
    func told(_ calendar: LinkedCalendar) -> String {
        let now = clock(), next = next(of: calendar.id, now: now).first
        guard calendar.count > 0 else { return "Agregué «\(calendar.name)» a tu agenda. Todavía no trae nada por venir: lo que pongan ahí aparecerá solo." }
        let first = next.map { event in
            " " + NotificationCopy.closed("\(calendar.count == 1 ? "Es" : "Lo primero es") «\(StudyPlan.name(of: event))», \(FocusStarterPlanner.dayName(event.startTime, now: now, calendar: .current)) \(NotificationCopy.atClock(event.startTime))")
        }
        return "Agregué «\(calendar.name)» a tu agenda: trae \(calendar.count == 1 ? "1 cosa" : "\(calendar.count) cosas") por venir.\(first ?? "") Lo que cambie allá cambia aquí solo."
    }

    /// Leer uno grande toma un segundo: fuera de la pantalla.
    private static func page(_ data: Data, now: Date) async -> ICalendar.Page? {
        let window = LinkedCalendar.window(now: now, calendar: .current)
        return await Task.detached(priority: .userInitiated) { ICalendar.read(data, from: window.from, to: window.to) }.value
    }

    private func fetch(_ url: URL, kind: LinkedCalendar.Kind, tag: String? = nil, modified: String? = nil) async throws -> Answer {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        request.setValue("text/calendar, */*;q=0.5", forHTTPHeaderField: "Accept")
        if let tag { request.setValue(tag, forHTTPHeaderField: "If-None-Match") }
        if let modified { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
        let data: Data, response: HTTPURLResponse
        do { (data, response) = try await transport(request) } catch let problem as Problem { throw problem } catch let error as URLError {
            throw [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) ? Problem.offline : .unavailable
        } catch { throw Problem.unavailable }
        switch response.statusCode {
        case 304: return Answer()
        case 200..<300: break
        case 400, 401, 403, 404, 410: throw Problem.gone
        default: throw Problem.unavailable
        }
        guard data.count <= Self.maximumBytes else { throw Problem.tooBig }
        return Answer(body: data, tag: response.value(forHTTPHeaderField: "ETag"), modified: response.value(forHTTPHeaderField: "Last-Modified"))
    }

    /// Primero a un archivo: uno enorme no llega a la memoria. Sin galletas ni caché, que el enlace es secreto.
    nonisolated static func live(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (file, response) = try await session.download(for: request)
        defer { try? FileManager.default.removeItem(at: file) }
        guard let response = response as? HTTPURLResponse else { throw Problem.unavailable }
        let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        guard size <= maximumBytes else { throw Problem.tooBig }
        return (try Data(contentsOf: file), response)
    }

    // MARK: - Al entrar con una cuenta

    /// Los que agregó sin cuenta y su enlace: se van con ella.
    func takeForNewAccount() -> [(LinkedCalendar, URL)] {
        let known = addresses
        let found = calendars.compactMap { calendar in known[calendar.id.uuidString].map { (calendar, $0) } }
        if !found.isEmpty { removeAll() }
        return found
    }

    func receive(_ guests: [(LinkedCalendar, URL)]) {
        let known = Set(addresses.values), fresh = guests.filter { !known.contains($0.1) }.prefix(max(Self.maximum - calendars.count, 0))
        guard !fresh.isEmpty, keep(addresses.merging(fresh.map { ($0.0.id.uuidString, $0.1) }) { $1 }) else { return }
        // Los ids de lo que trajo llevan la cuenta: se leen de nuevo.
        guard save(calendars + fresh.map { guest in
            var calendar = guest.0
            (calendar.lastRead, calendar.tag, calendar.modified) = (nil, nil, nil)
            return calendar
        }) else { return }
        refresh()
    }

    #if DEBUG
    // MARK: - QA

    /// `--ui-testing --links-preview`: cualquier enlace trae un calendario inventado. Con «pagina» en la dirección, una página web.
    static let isPreview = CommandLine.arguments.contains("--ui-testing") && CommandLine.arguments.contains("--links-preview")

    nonisolated static func previewAnswer(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try? await Task.sleep(nanoseconds: 400_000_000)
        let url = request.url ?? URL(fileURLWithPath: "/"), path = url.absoluteString
        guard !path.contains("sinconexion") else { throw URLError(.notConnectedToInternet) }
        let response = HTTPURLResponse(url: url, statusCode: path.contains("vencido") ? 404 : 200, httpVersion: nil, headerFields: [:])!
        return (Data((path.contains("pagina") ? "<!DOCTYPE html><html></html>" : previewCalendar()).utf8), response)
    }

    nonisolated static func previewCalendar(now: Date = Date(), calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now), stamp = DateFormatter()
        (stamp.locale, stamp.timeZone, stamp.dateFormat) = (Locale(identifier: "en_US_POSIX"), calendar.timeZone, "yyyyMMdd'T'HHmmss")
        func at(_ day: Int, _ hour: Double) -> String { stamp.string(from: calendar.date(byAdding: .day, value: day, to: today)!.addingTimeInterval(hour * 3_600)) }
        func item(_ uid: String, _ title: String, _ day: Int, _ hour: Double, length: Double? = nil, place: String? = nil) -> String {
            ["BEGIN:VEVENT", "UID:\(uid)", "SUMMARY:\(title)", "DTSTART:\(at(day, hour))", "DTEND:\(at(day, hour + (length ?? 0)))", place.map { "LOCATION:\($0)" }, "END:VEVENT"]
                .compactMap { $0 }.joined(separator: "\r\n")
        }
        return (["BEGIN:VCALENDAR", "VERSION:2.0", "X-WR-CALNAME:Calendario de prueba (Canvas)",
                 item("event-calendar-event-1", "Ayudantía [Química]", 0, 16, length: 1.5, place: "Sala B12"), item("event-assignment-2", "Ensayo 2 [Historia]", 1, 23.99),
                 item("event-assignment-3", "Control 3 [Química]", 3, 14), item("event-assignment-4", "Informe de laboratorio [Química]", 6, 18),
                 item("event-assignment-5", "Certamen 1 [Historia]", 9, 10), "END:VCALENDAR"]).joined(separator: "\r\n")
    }
    #endif
}
