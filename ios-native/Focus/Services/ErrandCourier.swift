import Foundation
import UserNotifications

/// Lleva un encargo al servidor con el envío en segundo plano del iPhone. Buscar toma hasta un minuto, más de lo
/// que iOS deja trabajar a una app que se cierra: así sigue igual, y avisa al llegar aunque Focus ya no esté.
final class ErrandCourier: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    /// Lo que hace falta para contarlo si nadie lo está esperando.
    struct Slip: Codable {
        let attempt: UUID
        let errand: UUID
        let kind: Errand.Attempt.Kind
        let title: String
        let notifies: Bool
        /// El archivo con lo que se envió.
        var body: String?
    }

    private struct Trip {
        let ticket: UUID
        let continuation: CheckedContinuation<(Data, Int), Error>
        var task: URLSessionTask?
    }

    static let identifier = "me.usefocus.app.errands"
    /// El momento que iOS le da a Focus, cerrado, para volver a mirar lo que vigila. También está en `Info.plist`.
    static let lookIdentifier = "me.usefocus.app.errands.look"
    static let shared = ErrandCourier(configuration: .background(withIdentifier: identifier))

    private let lock = NSLock()
    private var session: URLSession!
    private var trips: [UUID: Trip] = [:]
    private var abandoned: Set<UUID> = []
    private var delivered: Set<UUID> = []
    private var bodies: [Int: Data] = [:]
    private var whenAwake: (() -> Void)?
    /// Se arma el aviso aquí mismo: la app pudo despertar solo para esto.
    private let announce: (Errand) -> Void

    init(configuration: URLSessionConfiguration, announce: @escaping (Errand) -> Void = { UNUserNotificationCenter.current().add(FocusAlerts.errandRequest($0)) }) {
        self.announce = announce
        super.init()
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        // Una investigación grande toma hasta 80 segundos. Pasada casi una hora, el permiso con que se envió ya venció.
        configuration.timeoutIntervalForRequest = 110
        configuration.timeoutIntervalForResource = 50 * 60
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }

    // MARK: Ir y volver

    /// Si ese intento ya iba en camino desde antes de cerrar Focus, lo espera en vez de mandarlo otra vez.
    func carry(_ request: URLRequest, body: Data, slip: Slip) async throws -> (Data, Int) {
        let ticket = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let (left, previous): (Bool, Trip?) = lock.withLock {
                    guard abandoned.remove(ticket) == nil else { return (true, nil) }
                    return (false, trips.updateValue(Trip(ticket: ticket, continuation: continuation), forKey: slip.attempt))
                }
                previous?.continuation.resume(throwing: CancellationError())
                previous?.task?.cancel()
                guard !left else { return continuation.resume(throwing: CancellationError()) }
                session.getAllTasks { [self] tasks in
                    let mine = tasks.filter { Self.slip(of: $0)?.attempt == slip.attempt && $0.state == .running }
                    // Uno que salió con Focus cerrado puede quedar esperando horas: se manda de nuevo.
                    let going = mine.first { $0.countOfBytesSent > 0 }
                    for task in mine where task.taskIdentifier != going?.taskIdentifier { task.cancel() }
                    start(request, body: body, slip: slip, ticket: ticket, going: going)
                }
            }
        } onCancel: {
            let trip: Trip? = lock.withLock {
                guard trips[slip.attempt]?.ticket == ticket else { abandoned.insert(ticket); return nil }
                return trips.removeValue(forKey: slip.attempt)
            }
            trip?.task?.cancel()
            trip?.continuation.resume(throwing: CancellationError())
        }
    }

    private func start(_ request: URLRequest, body: Data, slip: Slip, ticket: UUID, going: URLSessionTask?) {
        var failed: (Trip, Error)?
        lock.lock()
        if trips[slip.attempt]?.ticket == ticket {
            if let going { trips[slip.attempt]?.task = going } else {
                do {
                    // El envío en segundo plano sale de un archivo: iOS lo lee aunque Focus ya no esté.
                    var slip = slip
                    let name = "\(ticket.uuidString).body", file = Self.folder.appendingPathComponent(name)
                    slip.body = name
                    try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
                    try body.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    let task = session.uploadTask(with: request, fromFile: file)
                    task.taskDescription = String(decoding: try JSONEncoder().encode(slip), as: UTF8.self)
                    trips[slip.attempt]?.task = task
                    task.resume()
                } catch { failed = trips.removeValue(forKey: slip.attempt).map { ($0, error) } }
            }
        }
        lock.unlock()
        if let (trip, error) = failed { trip.continuation.resume(throwing: error) }
    }

    private static func slip(of task: URLSessionTask) -> Slip? {
        task.taskDescription.flatMap { try? JSONDecoder().decode(Slip.self, from: Data($0.utf8)) }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.withLock { bodies[dataTask.taskIdentifier, default: Data()].append(data) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let slip = Self.slip(of: task) else { return }
        if let sent = slip.body { try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(sent)) }
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0, arrived = error == nil && status == 200
        let (body, trip, isNews): (Data, Trip?, Bool) = lock.withLock {
            let body = bodies.removeValue(forKey: task.taskIdentifier) ?? Data()
            let trip = trips[slip.attempt], isMine = trip?.task?.taskIdentifier == task.taskIdentifier
            // Lo que trae la respuesta sirve venga del envío que venga. Lo demás, solo del que se está esperando.
            guard arrived || isMine else { return (body, nil, false) }
            trips[slip.attempt] = nil
            return (body, trip, arrived && delivered.insert(slip.attempt).inserted)
        }
        if let trip {
            if trip.task?.taskIdentifier != task.taskIdentifier { trip.task?.cancel() }
            if let error { trip.continuation.resume(throwing: error) } else { trip.continuation.resume(returning: (body, status)) }
        } else if isNews {
            leaveMail(body, slip)
        }
    }

    // MARK: Con Focus cerrado

    /// iOS despertó a Focus porque terminó un envío. `done` le avisa que puede volver a dormir.
    func wake(then done: @escaping () -> Void) { lock.withLock { whenAwake = done } }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let done = lock.withLock { let done = whenAwake; whenAwake = nil; return done }
        // Quien lo esperaba lo guarda y avisa en ese momento.
        if let done { DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: done) }
    }

    private static var folder: URL { FocusLocalStore.sideFolder("errands") }

    private func leaveMail(_ body: Data, _ slip: Slip) {
        guard let answer = try? NovaService.errandAnswer(in: body, status: 200) else { return }
        let box = Self.folder.appendingPathComponent("\(slip.attempt.uuidString).json")
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        try? body.write(to: box, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        guard slip.notifies else { return }
        let now = Date()
        var list = [Errand(id: slip.errand, request: slip.title, title: slip.title, createdAt: now, attempt: .init(id: slip.attempt, kind: slip.kind, since: now))]
        if let errand = Errands.receive(answer, for: slip.errand, attempt: slip.attempt, in: &list, now: now), !errand.seen { announce(errand) }
    }

    /// Lo que llegó de ese intento mientras Focus estaba cerrado.
    static func mail(for attempt: UUID) -> Errand.Answer? {
        guard let body = try? Data(contentsOf: folder.appendingPathComponent("\(attempt.uuidString).json")) else { return nil }
        return try? NovaService.errandAnswer(in: body, status: 200)
    }

    /// Lo enviado y lo recibido se borran del iPhone cuando ya no hacen falta.
    static func tidy(keeping attempts: Set<UUID> = [], now: Date = Date()) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files {
            let age = now.timeIntervalSince((try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
            // El cuerpo de un envío dura lo que dura el envío; el correo de otra cuenta espera a que vuelva a entrar.
            let isMail = file.pathExtension == "json", attempt = UUID(uuidString: file.deletingPathExtension().lastPathComponent)
            if isMail ? attempt.map(attempts.contains) != true && age > Errands.retention : age > 3600 { try? FileManager.default.removeItem(at: file) }
        }
    }

    static func discardMail(for attempt: UUID) {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("\(attempt.uuidString).json"))
    }
}
