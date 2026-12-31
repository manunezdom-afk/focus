import Foundation
import SwiftUI

/// Las otras apps que la persona conectó: con qué cuenta, cuándo se leyeron y qué trajeron. Cada
/// cuenta de Focus tiene las suyas. Lo leído vive en memoria; las llaves, en el Llavero.
@MainActor
final class ConnectionsStore: ObservableObject {
    static let shared = ConnectionsStore()

    struct Record: Codable, Equatable {
        /// Con qué cuenta de la otra app se conectó, para reconocerla.
        var account: String?
        var connectedAt: Date
        var lastRead: Date?
        /// El permiso venció o lo quitaron desde la otra app.
        var needsReconnect: Bool?
        /// En Google dejó ver sus eventos, pero no la lista de calendarios: se lee solo el principal.
        var onlyMain: Bool?
    }

    @Published private(set) var records: [Connector: Record] = [:]
    @Published private(set) var items: [Connector: [ConnectedItem]] = [:]
    @Published private(set) var connecting: Connector?
    @Published private(set) var reading: Set<Connector> = []
    /// Por qué no se pudo leer la última vez. Se borra al leer bien.
    @Published private(set) var problems: [Connector: ConnectorError] = [:]
    /// Lo que viene en Google Calendar. Se guarda en este iPhone, y nunca en la nube: sin eso, al abrir
    /// la app o sin internet la agenda, los widgets y los avisos perderían esos eventos.
    @Published private(set) var googleEvents: [FocusEvent] = []
    var onGoogleEvents: (() -> Void)?

    private let vault: ConnectorVault
    private let transport: ConnectorTransport
    private let readReminders: () async throws -> [ConnectedItem]
    private let askReminders: () async -> Bool
    private let openWindow: (URL, String) async throws -> URL
    private let clock: () -> Date

    /// Cambia con la cuenta: lo que se pidió para una no puede quedar en otra.
    private var owner = ""
    private var readings: [Connector: Task<Void, Never>] = [:]
    private var renewals: [Connector: Task<String, Error>] = [:]
    /// Los años anteriores de Google Calendar: solo en memoria y por un rato.
    private var googlePast: (since: Date, readAt: Date, events: [PastEvent])?
    private var googlePastReading: Task<[PastEvent], Error>?

    init(vault: ConnectorVault = .keychain, transport: @escaping ConnectorTransport = ConnectorOAuth.live,
         readReminders: (() async throws -> [ConnectedItem])? = nil, askReminders: (() async -> Bool)? = nil,
         openWindow: ((URL, String) async throws -> URL)? = nil, clock: @escaping () -> Date = Date.init) {
        self.vault = vault
        self.transport = transport
        self.readReminders = readReminders ?? { try await SystemRemindersService.shared.pending() }
        self.askReminders = askReminders ?? { await SystemRemindersService.shared.requestAccess() }
        let window = ConnectorWindow()
        self.openWindow = openWindow ?? { try await window.open($0, scheme: $1) }
        self.clock = clock
    }

    // MARK: - Estado

    func isConnected(_ connector: Connector) -> Bool { records[connector] != nil }
    func needsReconnect(_ connector: Connector) -> Bool { records[connector]?.needsReconnect == true }
    private func isReady(_ connector: Connector) -> Bool { isConnected(connector) && !needsReconnect(connector) }

    /// Abre las conexiones de la cuenta activa. Se llama al arrancar y en cada cambio de cuenta.
    func reloadForCurrentAccount() {
        let current = FocusLocalStore.scopedStorageKey(for: "connections")
        guard current != owner else { return }
        owner = current
        readings.values.forEach { $0.cancel() }
        readings = [:]
        renewals = [:]
        reading = []
        items = [:]
        problems = [:]
        connecting = nil
        forgetGooglePast()
        let saved = FocusLocalStore.load([String: Record].self, forKey: .connections) ?? [:]
        records = Dictionary(uniqueKeysWithValues: saved.compactMap { name, record in Connector(rawValue: name).map { ($0, record) } })
            .filter { Connector.available.contains($0.key) }
        // Sin avisar: quien cambia de cuenta arma la agenda al terminar, y antes tendría cosas de la anterior.
        googleEvents = isConnected(.google) ? FocusLocalStore.load([FocusEvent].self, forKey: .googleEvents) ?? [] : []
        // El Llavero sobrevive a borrar la app: una llave sin conexión ya no sirve a nadie.
        for connector in Connector.allCases where records[connector] == nil && UIApplication.shared.isProtectedDataAvailable { vault.delete(key(connector)) }
    }

    @discardableResult
    private func save(_ next: [Connector: Record]) -> Bool {
        guard FocusLocalStore.saveSync(Dictionary(uniqueKeysWithValues: next.map { ($0.key.rawValue, $0.value) }), forKey: .connections) else { return false }
        records = next
        return true
    }

    private func key(_ connector: Connector) -> String { "\(owner).\(connector.rawValue)" }

    private func tokens(_ connector: Connector) -> ConnectorTokens? {
        vault.read(key(connector)).flatMap { try? JSONDecoder().decode(ConnectorTokens.self, from: $0) }
    }

    private func keep(_ tokens: ConnectorTokens, for connector: Connector) -> Bool {
        (try? JSONEncoder().encode(tokens)).map { vault.write(key(connector), $0) } ?? false
    }

    // MARK: - Conectar y desconectar

    func connect(_ connector: Connector) async throws {
        guard connecting == nil else { return }
        let started = owner
        connecting = connector
        defer { if owner == started, connecting == connector { connecting = nil } }
        #if DEBUG
        if Self.isPreview { return try await connectPreview(connector) }
        #endif
        var record = Record(connectedAt: clock())
        if connector == .reminders {
            guard await askReminders() else { throw ConnectorError.denied }
        } else {
            guard let auth = ConnectorAuth.of(connector) else { throw ConnectorError.unavailable }
            let attempt = ConnectorAttempt(auth)
            let code = try attempt.code(from: try await openWindow(attempt.url, auth.callbackScheme))
            let grant = try await ConnectorOAuth.exchange(code, attempt: attempt, now: clock(), transport: transport)
            guard owner == started else { return await ConnectorOAuth.revoke(grant.tokens, auth: auth, transport: transport) }
            if connector == .google, let scopes = grant.scopes {
                guard scopes.contains(GoogleCalendarReader.eventsScope) else {
                    await ConnectorOAuth.revoke(grant.tokens, auth: auth, transport: transport)
                    throw ConnectorError.incomplete
                }
                if !scopes.contains(GoogleCalendarReader.listScope) { record.onlyMain = true }
            }
            guard keep(grant.tokens, for: connector) else {
                await ConnectorOAuth.revoke(grant.tokens, auth: auth, transport: transport)
                throw ConnectorError.notSaved
            }
            record.account = grant.account
        }
        guard owner == started else { return }
        var next = records
        next[connector] = record
        guard save(next) else {
            vault.delete(key(connector))
            throw ConnectorError.notSaved
        }
        // Ya está conectada: lo que falta no puede impedir conectar otra.
        connecting = nil
        // Puede ser otra cuenta de Google: lo de la anterior no se mezcla.
        if connector == .google { forgetGoogle() }
        await nameAccount(connector)
        // Mientras tanto pudo desconectarla, o conectar otra cuenta.
        guard owner == started, records[connector]?.connectedAt == record.connectedAt else { return }
        await read(connector).value
    }

    /// Mostrar la cuenta ayuda a reconocerla, pero no saberla no impide usar la conexión.
    private func nameAccount(_ connector: Connector) async {
        let started = owner
        guard connector == .todoist || connector == .gmail, let auth = ConnectorAuth.of(connector),
              let token = try? await token(connector, auth: auth) else { return }
        let account = connector == .todoist ? try? await ConnectorReaders.todoistAccount(token: token, transport: transport)
            : try? await ConnectorReaders.gmailAccount(token: token, transport: transport)
        guard owner == started, let account, var record = records[connector] else { return }
        record.account = account
        var next = records
        next[connector] = record
        save(next)
    }

    func disconnect(_ connector: Connector) {
        let kept = tokens(connector)
        vault.delete(key(connector))
        readings[connector]?.cancel()
        readings[connector] = nil
        renewals[connector] = nil
        reading.remove(connector)
        items[connector] = nil
        problems[connector] = nil
        if connector == .google { forgetGoogle() }
        var next = records
        next[connector] = nil
        // Aunque no se pueda escribir el archivo, sin la llave ya no hay conexión.
        if !save(next) { records = next }
        guard let kept, let auth = ConnectorAuth.of(connector) else { return }
        let transport = transport
        Task {
            let time = BackgroundTime("Desconectar")
            await ConnectorOAuth.revoke(kept, auth: auth, transport: transport)
            time.end()
        }
    }

    /// Cerrar sesión, borrar los datos o eliminar la cuenta también cierra el acceso a las otras apps.
    func disconnectAll() { Array(records.keys).forEach(disconnect) }

    // MARK: - Leer

    static let freshFor: TimeInterval = 5 * 60

    /// Lee lo que ya no está al día. Notion se consulta solo cuando preguntan por algo.
    func refresh(force: Bool = false) {
        for connector in records.keys where isReady(connector) && connector != .notion && (force || isStale(connector)) { read(connector) }
    }

    private func isStale(_ connector: Connector) -> Bool {
        guard items[connector] != nil, let last = records[connector]?.lastRead else { return true }
        // Los recordatorios están en este iPhone: leerlos no cuesta nada.
        return clock().timeIntervalSince(last) > (connector == .reminders ? 5 : Self.freshFor)
    }

    /// Lo que se leyó hace un momento: con algo más viejo no se propone nada, porque pudo cambiar allá.
    func justRead(now: Date) -> [ConnectedItem] {
        Connector.allCases.filter { connector in
            isReady(connector) && !reading.contains(connector)
                && (records[connector]?.lastRead).map { abs(now.timeIntervalSince($0)) < Self.freshFor } ?? false
        }.flatMap { items[$0] ?? [] }.sorted { ($0.date ?? .distantFuture, $0.id) < ($1.date ?? .distantFuture, $1.id) }
    }

    /// Lo que vence en otras apps está por leerse: quien va a proponer algo espera a saberlo. Si ya falló,
    /// no se espera; se intenta de nuevo al volver a la app.
    func isCatchingUp() -> Bool {
        let late = [Connector.reminders, .todoist].filter { isReady($0) && problems[$0] == nil && (reading.contains($0) || isStale($0)) }
        late.forEach { read($0) }
        return !late.isEmpty
    }

    /// Si algo que se propuso sumar sigue por hacer allá, a la misma hora. Lo que todavía no se leyó no se da por hecho.
    func isStillPending(_ id: String, on day: Date, at time: Date?, calendar: Calendar) -> Bool {
        guard let connector = Connector.allCases.first(where: { id.hasPrefix($0.rawValue + "-") }), isReady(connector) else { return false }
        guard let found = items[connector] else { return true }
        return found.contains { item in
            guard item.id == id, let due = item.date else { return false }
            return item.hasTime ? due == time : time == nil && calendar.isDate(due, inSameDayAs: day)
        }
    }

    @discardableResult
    func read(_ connector: Connector) -> Task<Void, Never> {
        if let running = readings[connector] { return running }
        let started = owner
        reading.insert(connector)
        let task = Task { [weak self] in
            guard let self else { return }
            var found: [ConnectedItem]?, agenda: GoogleCalendarReader.Agenda?, problem: ConnectorError?
            do {
                if connector == .google { (agenda, found) = (try await self.fetchGoogle(), []) } else { found = try await self.fetch(connector) }
            } catch { problem = error as? ConnectorError ?? .unavailable }
            // Quien canceló esta lectura ya limpió su estado, y puede haber otra en curso.
            guard !Task.isCancelled, self.owner == started else { return }
            self.readings[connector] = nil
            self.reading.remove(connector)
            guard var record = self.records[connector] else { return }
            self.problems[connector] = problem
            if let agenda {
                let kept = self.googleEvents.filter { agenda.missing.contains($0.externalCalendarId ?? "") }
                self.showGoogle((agenda.events + kept).sorted { ($0.startTime, $0.title) < ($1.startTime, $1.title) }, keeping: true)
                record.account = agenda.account ?? record.account
            }
            if let found {
                self.items[connector] = found
                record.lastRead = self.clock()
                record.needsReconnect = nil
            } else if problem == .expired || problem == .denied {
                self.items[connector] = nil
                record.needsReconnect = true
            } else {
                // Un corte no borra lo último que se leyó.
                return
            }
            var next = self.records
            next[connector] = record
            self.save(next)
        }
        readings[connector] = task
        return task
    }

    private func fetch(_ connector: Connector) async throws -> [ConnectedItem] {
        #if DEBUG
        if Self.isPreview { return Self.previewItems(connector, now: clock()) }
        #endif
        let transport = transport
        switch connector {
        case .calendar, .google: return []
        case .reminders: return try await readReminders()
        case .todoist: return try await withToken(connector) { try await ConnectorReaders.todoist(token: $0, transport: transport) }
        case .gmail: return try await withToken(connector) { try await ConnectorReaders.gmail(token: $0, transport: transport) }
        // Comprobar la llave basta: las páginas se buscan cuando hay una pregunta.
        case .notion: return try await withToken(connector) { _ in [] }
        }
    }

    // MARK: - Google Calendar

    /// De ayer a 45 días más, igual que el calendario del iPhone.
    private func fetchGoogle() async throws -> GoogleCalendarReader.Agenda {
        #if DEBUG
        if Self.isPreview { return Self.previewGoogle(now: clock()) }
        #endif
        let calendar = Calendar.current, today = calendar.startOfDay(for: clock())
        let from = calendar.date(byAdding: .day, value: -1, to: today) ?? today, to = calendar.date(byAdding: .day, value: 45, to: today) ?? today
        let transport = transport, owner = owner, onlyMain = records[.google]?.onlyMain == true
        return try await withToken(.google) {
            try await GoogleCalendarReader.agenda(from: from, to: to, owner: owner, token: $0, onlyMain: onlyMain, transport: transport)
        }
    }

    private func showGoogle(_ events: [FocusEvent], keeping: Bool = false) {
        guard events != googleEvents else { return }
        googleEvents = events
        if keeping { FocusLocalStore.save(events, forKey: .googleEvents) }
        onGoogleEvents?()
    }

    private func forgetGooglePast() {
        googlePastReading?.cancel()
        googlePastReading = nil
        googlePast = nil
    }

    private func forgetGoogle() {
        forgetGooglePast()
        FocusLocalStore.clear(.googleEvents)
        showGoogle([])
    }

    /// Lo que ya pasó, desde `since`. `nil` si no se alcanzó a leer: la pregunta siguiente aprovecha lo que
    /// siga en curso.
    func googlePast(since: Date, patience: TimeInterval = 6) async -> [PastEvent]? {
        guard isReady(.google) else { return nil }
        let now = clock(), started = owner
        #if DEBUG
        if Self.isPreview { return Self.previewPast(now: now) }
        #endif
        if let kept = googlePast, kept.since <= since, now.timeIntervalSince(kept.readAt) < 600 { return kept.events }
        let transport = transport, onlyMain = records[.google]?.onlyMain == true
        let reading = googlePastReading ?? Task { [weak self] in
            guard let self else { throw ConnectorError.canceled }
            return try await self.withToken(.google) {
                try await GoogleCalendarReader.past(since: since, until: now, token: $0, onlyMain: onlyMain, transport: transport)
            }
        }
        googlePastReading = reading
        let done = Task { [weak self] in
            do {
                let events = try await reading.value
                guard let self, self.owner == started, self.isConnected(.google), !reading.isCancelled else { return }
                self.googlePast = (since, now, events)
            } catch ConnectorError.expired {
                guard let self, self.owner == started, !reading.isCancelled else { return }
                self.markExpired(.google)
            } catch {}
            guard let self, self.owner == started, self.googlePastReading == reading else { return }
            self.googlePastReading = nil
        }
        await Self.wait(for: done, until: Date().addingTimeInterval(patience))
        guard owner == started, let kept = googlePast, kept.readAt == now || now.timeIntervalSince(kept.readAt) < 600 else { return nil }
        return kept.events
    }

    /// Usa la llave y, si el servicio la rechaza, la renueva una vez.
    private func withToken<T>(_ connector: Connector, _ work: (String) async throws -> T) async throws -> T {
        guard let auth = ConnectorAuth.of(connector) else { throw ConnectorError.unavailable }
        let first = try await token(connector, auth: auth)
        do { return try await work(first) } catch ConnectorError.expired {
            return try await work(try await token(connector, auth: auth, rejected: first))
        }
    }

    /// Cada renovación cambia la llave y la anterior deja de valer: dos a la vez dejarían a la persona sin
    /// conexión. Por eso hay una sola en curso, y no se corta aunque quien la pidió ya no espere.
    private func token(_ connector: Connector, auth: ConnectorAuth, rejected: String? = nil) async throws -> String {
        if let running = renewals[connector] { return try await running.value }
        guard let kept = tokens(connector) else { throw ConnectorError.expired }
        if kept.access != rejected, (kept.expiresAt ?? .distantFuture) > clock().addingTimeInterval(60) { return kept.access }
        let started = owner, transport = transport, now = clock()
        let task = Task { [weak self] () throws -> String in
            let time = BackgroundTime("Renovar conexión")
            defer { time.end() }
            let fresh = try await ConnectorOAuth.renew(kept, auth: auth, now: now, transport: transport)
            guard let self, self.owner == started, self.records[connector] != nil else {
                await ConnectorOAuth.revoke(fresh, auth: auth, transport: transport)
                throw ConnectorError.canceled
            }
            guard self.keep(fresh, for: connector) else { throw ConnectorError.notSaved }
            return fresh.access
        }
        renewals[connector] = task
        defer { if owner == started { renewals[connector] = nil } }
        return try await task.value
    }

    // MARK: - Para el asistente

    /// Lo que acompaña a un mensaje. Espera poco: sin respuesta a tiempo, dice qué no se pudo leer.
    /// `allDay`: lo que dura todo el día en su calendario. Lo que tiene hora ya va con los eventos.
    func context(for message: String, previous: String? = nil, calendarShared: Bool = false, allDay: [ConnectedItem] = [],
                 patience: TimeInterval = 4, calendar: Calendar = .current) async -> ConnectedContext {
        var context = ConnectedContext(available: Connector.available.map(\.rawValue))
        let connected = Connector.allCases.filter(isConnected)
        let question = ConnectedQuestion(message, previous: previous)
        guard !connected.isEmpty else {
            if calendarShared || !allDay.isEmpty {
                context.sources = [Connector.calendar.rawValue]
                context.items = ConnectedContext.describe(ConnectedContext.pick(allDay, for: question, now: clock(), calendar: calendar), calendar: calendar)
            }
            return context
        }
        let started = owner
        let deadline = Date().addingTimeInterval(patience)
        for connector in connected where isReady(connector) && connector != .notion && isStale(connector) { read(connector) }
        for connector in connected where items[connector] == nil || question.couldUse(connector) {
            if let running = readings[connector] { await Self.wait(for: running, until: deadline) }
        }
        var pages: [ConnectedItem]?
        if isReady(.notion), question.mentions.contains(.notion) { pages = await searchNotion(question, patience: patience + 4) }
        guard owner == started else { return ConnectedContext(available: context.available) }

        var pool = allDay
        for connector in connected where isConnected(connector) {
            if connector == .notion {
                if !needsReconnect(.notion), question.mentions.contains(.notion), pages == nil { context.unavailable.append(connector.rawValue) }
            } else if connector == .google {
                // Sus eventos ya van con los de la agenda.
                if items[connector] == nil, googleEvents.isEmpty, !needsReconnect(connector) { context.unavailable.append(connector.rawValue) }
            } else if let found = items[connector] {
                context.counts[connector.rawValue] = found.count
                pool += found
            } else if !needsReconnect(connector) {
                context.unavailable.append(connector.rawValue)
            }
            if needsReconnect(connector) { context.expired.append(connector.rawValue) }
            context.sources.append(connector.rawValue)
        }
        if calendarShared || !allDay.isEmpty { context.sources.insert(Connector.calendar.rawValue, at: 0) }
        // Lo que Notion encontró ya responde a la pregunta: va primero y entero.
        let picked = Array(((pages ?? []) + ConnectedContext.pick(pool, for: question, now: clock(), calendar: calendar)).prefix(ConnectedContext.maximumItems))
        context.items = ConnectedContext.describe(picked, calendar: calendar)
        return context
    }

    private func searchNotion(_ question: ConnectedQuestion, patience: TimeInterval) async -> [ConnectedItem]? {
        #if DEBUG
        if Self.isPreview { return Self.previewItems(.notion, now: clock()) }
        #endif
        let transport = transport
        let search = Task { [weak self] () -> [ConnectedItem]? in
            guard let self else { return nil }
            do { return try await self.withToken(.notion) { try await ConnectorReaders.searchNotion(question, token: $0, transport: transport) } } catch ConnectorError.expired {
                self.markExpired(.notion)
                return nil
            } catch { return nil }
        }
        var found: [ConnectedItem]?
        let done = Task { found = await search.value }
        await Self.wait(for: done, until: Date().addingTimeInterval(patience))
        if found == nil { search.cancel() }
        return found
    }

    private func markExpired(_ connector: Connector) {
        guard var record = records[connector] else { return }
        record.needsReconnect = true
        var next = records
        next[connector] = record
        save(next)
    }

    /// Espera a que termine, pero no más allá de `deadline`. Lo que sigue en curso termina por su cuenta.
    private static func wait(for task: Task<Void, Never>, until deadline: Date) async {
        let left = deadline.timeIntervalSinceNow
        guard left > 0 else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var resumed = false
            let resume = { @MainActor in
                guard !resumed else { return }
                resumed = true
                continuation.resume()
            }
            Task { @MainActor in await task.value; resume() }
            Task { @MainActor in try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)); resume() }
        }
    }

    #if DEBUG
    // MARK: - QA

    /// `--ui-testing --connections-preview`: las pantallas con datos inventados, sin permisos ni internet.
    /// Con `--google-preview`, además, Google Calendar, aunque esta versión todavía no lo ofrezca.
    static let isPreview = CommandLine.arguments.contains("--ui-testing") && CommandLine.arguments.contains("--connections-preview")

    private func connectPreview(_ connector: Connector) async throws {
        try? await Task.sleep(nanoseconds: 300_000_000)
        var next = records
        next[connector] = Record(account: connector == .reminders ? nil : connector == .notion ? "Espacio de prueba" : "persona@ejemplo.com", connectedAt: clock())
        save(next)
        await read(connector).value
    }

    static func previewItems(_ connector: Connector, now: Date) -> [ConnectedItem] {
        let today = Calendar.current.startOfDay(for: now)
        func item(_ title: String, _ day: Int, _ hour: Int? = nil, from: String? = nil) -> ConnectedItem {
            let date = Calendar.current.date(byAdding: .day, value: day, to: today)!.addingTimeInterval(Double(hour ?? 0) * 3_600)
            return ConnectedItem(id: "\(connector.rawValue)-\(title)", source: connector, title: title, from: from, date: date, hasTime: hour != nil)
        }
        switch connector {
        case .calendar, .google: return []
        case .reminders: return [item("Pagar la luz", 0, from: "Casa"), item("Renovar el pasaporte", 3, 12, from: "Trámites"), item("Comprar pilas", 5, from: "Casa")]
        case .todoist: return [item("Entregar el informe", 1, 18), item("Preparar la reunión", 2)]
        case .notion: return [item("Ideas para el viaje", -3)]
        case .gmail: return [item("Tu reserva está confirmada", 0, 9, from: "Aerolínea")]
        }
    }

    static func previewGoogle(now: Date) -> GoogleCalendarReader.Agenda {
        let today = Calendar.current.startOfDay(for: now)
        func event(_ title: String, _ day: Int, _ from: Double, _ hours: Double, color: String, url: String? = nil) -> FocusEvent {
            let start = Calendar.current.date(byAdding: .day, value: day, to: today)!.addingTimeInterval(from * 3_600)
            var event = FocusEvent(id: SystemCalendarService.stableUUID("google-preview|" + title), title: title, startTime: start,
                                   endTime: start.addingTimeInterval(hours * 3_600), section: .personal, source: .google,
                                   externalCalendarId: "persona@ejemplo.com", externalEventId: "google|" + title, url: url)
            event.externalCalendarColorHex = color
            return event
        }
        var soon = event("Llamada con Bruno", 0, 0, 0.5, color: "42D692")
        soon.startTime = Date(timeIntervalSince1970: ((now.timeIntervalSince1970 + 1_500) / 900).rounded(.up) * 900)
        soon.endTime = soon.startTime.addingTimeInterval(1_800)
        return .init(account: "persona@ejemplo.com", events: [
            soon,
            event("Clase de Teorías", 1, 10, 1.5, color: "9A9CFF"), event("Almuerzo con Bruno", 1, 13.5, 1, color: "42D692"),
            event("Reunión del curso", 2, 16, 1, color: "9A9CFF", url: "https://meet.google.com/abc-defg-hij")
        ])
    }

    static func previewPast(now: Date) -> [PastEvent] {
        [("Dentista", -48, 10), ("Dentista", -310, 9), ("Gimnasio", -3, 19), ("Gimnasio", -5, 19), ("Gimnasio", -10, 19), ("Almuerzo con Bruno", -1, 13), ("Cine con Pilar", -21, 21)].map { title, day, hour in
            PastEvent(title: title, start: Calendar.current.date(byAdding: .day, value: day, to: Calendar.current.startOfDay(for: now))!.addingTimeInterval(Double(hour) * 3_600), source: .google)
        }
    }
    #endif
}
