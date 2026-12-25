import Network
import XCTest
@testable import Focus

/// El envío de un encargo contra un servidor de verdad, en este mismo equipo: llega completo, se puede
/// cancelar, y si nadie lo está esperando queda guardado y avisa.
@MainActor
final class ErrandCourierTests: XCTestCase {
    private var directory: URL!
    private var server: LocalServer!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Courier-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        server = try await LocalServer.start()
    }

    override func tearDown() async throws {
        server.stop()
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    private static let found = """
    {"requestId":"x","errand":{"outcome":"found","title":"Un regalo para Ana","summary":"Dos ideas.","options":[
    {"title":"Taza","detail":"Con tapa","price":"$9.990","source":{"title":"Tienda","url":"https://example.com/taza"}},
    {"title":"Libro","detail":"De cocina","source":{"title":"Librería","url":"https://example.com/libro"}}]}}
    """

    private func slip(_ attempt: UUID = UUID(), kind: Errand.Attempt.Kind = .find, notifies: Bool = true) -> ErrandCourier.Slip {
        .init(attempt: attempt, errand: UUID(), kind: kind, title: "Un regalo para Ana", notifies: notifies)
    }

    private var request: URLRequest {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(server.port)/api/focus-assistant")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    private var leftovers: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: FocusLocalStore.sideFolder("errands").path)) ?? []
    }

    func testItGoesAndComesBackWhole() async throws {
        server.answer = (200, Self.found, 0.1)
        let courier = ErrandCourier(configuration: .ephemeral, announce: { _ in XCTFail("Alguien lo estaba esperando") })
        let (data, status) = try await courier.carry(request, body: Data(#"{"request":"Un regalo"}"#.utf8), slip: slip())
        XCTAssertEqual(status, 200)
        XCTAssertEqual(try NovaService.errandAnswer(in: data, status: status).options?.map(\.title), ["Taza", "Libro"])
        XCTAssertEqual(server.bodies, [#"{"request":"Un regalo"}"#])
        XCTAssertEqual(leftovers, [], "Lo enviado no se queda en el iPhone")
    }

    func testAnErrorAlsoComesBack() async throws {
        server.answer = (429, #"{"error":"errand_limit","message":"Hoy ya hice 4 encargos tuyos. Mañana puedo hacer más."}"#, 0)
        let courier = ErrandCourier(configuration: .ephemeral, announce: { _ in })
        let (data, status) = try await courier.carry(request, body: Data("{}".utf8), slip: slip())
        XCTAssertEqual(status, 429)
        XCTAssertThrowsError(try NovaService.errandAnswer(in: data, status: status)) {
            XCTAssertEqual($0 as? ErrandProblem, .limit("Hoy ya hice 4 encargos tuyos. Mañana puedo hacer más."))
        }
    }

    func testCancellingLeavesNothingBehind() async throws {
        server.answer = (200, Self.found, 1)
        let courier = ErrandCourier(configuration: .ephemeral, announce: { _ in XCTFail("Se canceló") })
        let mine = slip(), request = request
        let trip = Task { try await courier.carry(request, body: Data("{}".utf8), slip: mine) }
        try await Task.sleep(for: .milliseconds(300))
        trip.cancel()
        do { _ = try await trip.value; XCTFail("Tenía que cancelarse") } catch {}
        try await Task.sleep(for: .milliseconds(1_200))
        XCTAssertNil(ErrandCourier.mail(for: mine.attempt))
        // Se borra cuando el iPhone confirma que lo canceló: en un Mac lento, eso tarda.
        for _ in 0..<150 where !leftovers.isEmpty { try await Task.sleep(for: .milliseconds(200)) }
        XCTAssertEqual(leftovers, [])
    }

    /// Focus se cerró mientras buscaba: al volver, iOS le entrega la respuesta sin que nadie la espere.
    func testWhatArrivesWithFocusClosedIsKeptAndAnnounced() async throws {
        server.answer = (200, Self.found, 0)
        let told = expectation(description: "Avisa"), mine = slip()
        let courier = ErrandCourier(configuration: .ephemeral, announce: { errand in
            XCTAssertEqual(errand.id, mine.errand)
            XCTAssertEqual(Errands.alert(errand).body, "Dos ideas.")
            told.fulfill()
        })
        let session = URLSession(configuration: .ephemeral, delegate: courier, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.uploadTask(with: request, from: Data("{}".utf8))
        task.taskDescription = String(decoding: try JSONEncoder().encode(mine), as: UTF8.self)
        task.resume()
        await fulfillment(of: [told], timeout: 10)
        XCTAssertEqual(ErrandCourier.mail(for: mine.attempt)?.options?.count, 2)

        // Mientras el encargo siga abierto no se borra; después, sí.
        ErrandCourier.tidy(keeping: [mine.attempt], now: Date().addingTimeInterval(60 * 86_400))
        XCTAssertNotNil(ErrandCourier.mail(for: mine.attempt))
        ErrandCourier.discardMail(for: mine.attempt)
        XCTAssertNil(ErrandCourier.mail(for: mine.attempt))
    }

    /// Volver a mirar algo que sigue igual no molesta a nadie.
    func testNothingNewIsNotAnnounced() async throws {
        server.answer = (200, #"{"requestId":"x","errand":{"outcome":"same","title":"","summary":"","options":[]}}"#, 0)
        let mine = slip(kind: .check)
        let courier = ErrandCourier(configuration: .ephemeral, announce: { _ in XCTFail("No cambió nada") })
        let session = URLSession(configuration: .ephemeral, delegate: courier, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.uploadTask(with: request, from: Data("{}".utf8))
        task.taskDescription = String(decoding: try JSONEncoder().encode(mine), as: UTF8.self)
        task.resume()
        for _ in 0..<100 where ErrandCourier.mail(for: mine.attempt) == nil { try await Task.sleep(for: .milliseconds(30)) }
        XCTAssertEqual(ErrandCourier.mail(for: mine.attempt)?.outcome, "same")
    }
}

/// Un servidor mínimo: contesta siempre lo mismo, después de la espera que se le pida.
private final class LocalServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "encargos.servidor")
    private var said: [String] = []
    private var current: (status: Int, body: String, after: TimeInterval) = (200, "{}", 0)

    var port: UInt16 { listener.port?.rawValue ?? 0 }
    var bodies: [String] { queue.sync { said } }
    var answer: (Int, String, TimeInterval) {
        get { queue.sync { (current.status, current.body, current.after) } }
        set { queue.sync { current = newValue } }
    }

    private init(_ listener: NWListener) { self.listener = listener }

    static func start() async throws -> LocalServer {
        let parameters = NWParameters.tcp
        parameters.requiredInterfaceType = .loopback
        let server = LocalServer(try NWListener(using: parameters))
        server.listener.newConnectionHandler = { [weak server] in server?.serve($0) }
        try await withCheckedThrowingContinuation { (ready: CheckedContinuation<Void, Error>) in
            var waiting: CheckedContinuation<Void, Error>? = ready
            server.listener.stateUpdateHandler = { state in
                switch state {
                case .ready: waiting?.resume(); waiting = nil
                case .failed(let error): waiting?.resume(throwing: error); waiting = nil
                default: break
                }
            }
            server.listener.start(queue: server.queue)
        }
        return server
    }

    func stop() { listener.cancel() }

    private func serve(_ connection: NWConnection) {
        connection.start(queue: queue)
        read(connection, soFar: Data())
    }

    private func read(_ connection: NWConnection, soFar: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            let all = soFar + (data ?? Data())
            guard let head = all.range(of: Data("\r\n\r\n".utf8)) else {
                if error == nil, !isComplete { read(connection, soFar: all) } else { connection.cancel() }
                return
            }
            let headers = String(decoding: all[..<head.lowerBound], as: UTF8.self).lowercased()
            let length = headers.components(separatedBy: "content-length: ").dropFirst().first.flatMap { Int($0.prefix { $0.isNumber }) } ?? 0
            let body = all[head.upperBound...]
            guard body.count >= length else {
                if error == nil, !isComplete { read(connection, soFar: all) } else { connection.cancel() }
                return
            }
            said.append(String(decoding: body, as: UTF8.self))
            let (status, text, after) = current
            queue.asyncAfter(deadline: .now() + after) {
                let answer = "HTTP/1.1 \(status) OK\r\nContent-Type: application/json\r\nContent-Length: \(text.utf8.count)\r\nConnection: close\r\n\r\n\(text)"
                connection.send(content: Data(answer.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
    }
}
