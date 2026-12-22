#if DEBUG
import SwiftUI
import UserNotifications

/// Pruebas en la cuenta real, desde el iPhone real: escribe en la conversación
/// de verdad, con la agenda de verdad y el servidor de producción, y después
/// deja todo como estaba. Se usa con `scripts/account-lab.sh`; nunca se incluye
/// en App Store.
///
/// `--account-lab=<archivo en Documents/pruebas>` · `--only=C01,C02` ·
/// `--account-lab-plan` (solo dice el plan y los mensajes de hoy) ·
/// `--account-lab-capture` (guarda en `pedidos` lo que se enviaría, sin gastar mensajes) ·
/// `--account-lab-clean` (borra lo que haya dejado una prueba interrumpida; también
/// se borra solo la próxima vez que se abre Focus) ·
/// `--account-lab-forget=<texto>` (saca del chat ese mensaje de prueba y su aviso de límite) ·
/// `--account-lab-avisos` (dice qué avisos y alarmas tiene puestos el iPhone, sin textos) ·
/// `--ritmo=6` (segundos entre un mensaje y el siguiente, como una persona) ·
/// `--hold=600` (deja la pantalla encendida al terminar).
@MainActor
final class AccountLab: ObservableObject {
    static let shared = AccountLab()
    static var requested: Bool { CommandLine.arguments.contains { $0.hasPrefix("--account-lab") } }

    @Published private(set) var status = "Preparando"

    struct Case: Decodable {
        let id: String
        /// Lo que se escribe, en orden, en la misma conversación.
        var di: [String]?
        /// Una grabación: el reconocedor del iPhone la escucha y su texto se envía.
        var voz: String?
        /// Pulsa «Aplicar» si llega una propuesta.
        var confirma: Bool?
        /// Imprime la agenda de esos días para comprobar una respuesta.
        var agenda: [Int]?
        /// Segundos que espera a que llegue de verdad el aviso de lo que se pidió.
        var espera: Int?
    }

    private struct Journal: Codable {
        var snapshot: FocusDataStore.LabSnapshot
        /// Lo que escribió la prueba en curso y lo que dijo.
        var touched: Set<UUID>
        var said: [String]?
        var until: Date?
    }

    private var journal: Journal?
    private var lastSent = Date.distantPast
    private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("pruebas")
    private var journalURL: URL { folder.appendingPathComponent("diario.json") }
    /// Los resultados también quedan aquí: la conexión con el Mac se puede cortar.
    private var resultsURL: URL { folder.appendingPathComponent("salida.txt") }
    private var captures: Bool { CommandLine.arguments.contains("--account-lab-capture") }

    private func argument(_ name: String) -> String? {
        CommandLine.arguments.first { $0.hasPrefix("--\(name)=") }.map { String($0.dropFirst(name.count + 3)) }
    }

    /// Una línea por dato, para leerla desde el Mac.
    private func out(_ values: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: values, options: [.sortedKeys, .withoutEscapingSlashes]),
              let line = String(data: data, encoding: .utf8) else { return }
        print("LAB " + line); fflush(stdout)
        guard let file = try? FileHandle(forWritingTo: resultsURL) else { return }
        defer { try? file.close() }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: Data(("LAB " + line + "\n").utf8))
    }

    func run(_ store: FocusDataStore) async {
        UIApplication.shared.isIdleTimerDisabled = true
        try? FileManager.default.createDirectory(at: folder.appendingPathComponent("pedidos"), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: resultsURL.path, contents: nil)
        guard await wait(30, { store.syncCredentials != nil && store.lastSyncAt != nil && store.syncState == .idle }) else {
            out(["error": "sin sesión o sin sincronizar", "sesion": store.syncCredentials != nil, "estado": "\(store.syncState)"]); return finish()
        }
        await tidy(store)
        if CommandLine.arguments.contains("--account-lab-avisos") { await reportAlerts(store) }
        if let text = argument("account-lab-forget") { out(["olvidados": store.labForget(text), "quedan": store.novaMessages.count]) }
        await reportPlan(store)
        if let name = argument("account-lab") { await runCases(name, store) }
        // La nube queda igual que el iPhone antes de cerrar.
        await store.fetchRemoteAndMerge()
        let synced = await wait(90) { store.pendingSyncCount == 0 && store.syncState == .idle }
        var closing: [String: Any] = ["fin": true, "sincronizado": synced]
        if let journal { closing["diferencias"] = store.labDifferences(journal.snapshot) }
        out(closing)
        if synced, let journal, store.labDifferences(journal.snapshot).isEmpty { try? FileManager.default.removeItem(at: journalURL) }
        finish()
    }

    /// Una prueba que se cortó no deja nada: se borra al abrir Focus otra vez, sin
    /// tocar lo que la persona haya hecho desde entonces.
    func tidy(_ store: FocusDataStore) async {
        guard let data = try? Data(contentsOf: journalURL), let left = try? JSONDecoder().decode(Journal.self, from: data),
              await wait(30, { store.syncCredentials != nil && store.lastSyncAt != nil && store.syncState == .idle && !store.isNovaTyping && store.novaPendingProposal == nil }) else { return }
        // Un diario antiguo no dice qué escribió: son los textos de sus casos.
        let cases = (try? Data(contentsOf: folder.appendingPathComponent("casos.json"))).flatMap { try? JSONDecoder().decode([Case].self, from: $0) } ?? []
        let saved = (try? FileManager.default.attributesOfItem(atPath: journalURL.path))?[.modificationDate] as? Date
        store.labUndo(left.snapshot, touched: left.touched, said: left.said ?? cases.flatMap { $0.di ?? [] }, until: left.until ?? saved ?? .distantPast)
        out(["limpieza": left.touched.count, "distinto": store.labDifferences(left.snapshot)])
        try? FileManager.default.removeItem(at: journalURL)
    }

    private func finish() {
        status = "Listo. Ya puedes usar el iPhone."
        let hold = argument("hold").flatMap(Double.init) ?? 0
        Task { try? await Task.sleep(nanoseconds: UInt64(hold * 1_000_000_000)); exit(0) }
    }

    private func wait(_ seconds: Double, _ ready: () -> Bool) async -> Bool {
        let limit = Date().addingTimeInterval(seconds)
        while !ready() {
            guard Date() < limit else { return false }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return true
    }

    private func runCases(_ name: String, _ store: FocusDataStore) async {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)),
              let all = try? JSONDecoder().decode([Case].self, from: data) else { return out(["error": "no pude leer \(name)"]) }
        // Si la persona está conversando, la prueba se mezclaría con lo suyo.
        let last = store.novaMessages.last { $0.role == .user }?.timestamp ?? .distantPast
        guard store.novaPendingProposal == nil, Date().timeIntervalSince(last) > 300 else {
            return out(["error": "la persona está conversando con Focus: escribió hace menos de 5 minutos o tiene una propuesta sin responder"])
        }
        let only = argument("only").map { Set($0.split(separator: ",").map(String.init)) }
        let cases = all.filter { only?.contains($0.id) ?? true }
        let snapshot = store.labSnapshot()
        journal = Journal(snapshot: snapshot, touched: [], said: [])
        save()
        // Cada escritura se anota antes de guardarse: si la prueba se corta, la
        // siguiente sabe qué borrar.
        store.onLocalWrite = { [weak self] id in
            guard let self, self.journal?.touched.insert(id).inserted == true else { return }
            self.save()
        }
        for (index, test) in cases.enumerated() {
            status = "Prueba \(index + 1) de \(cases.count)"
            var messages = test.di ?? []
            if let voice = test.voz {
                let heard = await VoiceLab.transcribe(voice, speed: 3)
                out(["caso": test.id, "escuchado": heard])
                messages.append(heard)
            }
            if captures, let first = messages.first { await capture(first, test.id, store); continue }
            for day in test.agenda ?? [] { out(["caso": test.id, "agenda": day, "hay": day < 0 ? store.labTasks() : store.labAgenda(day)]) }
            for (turn, message) in messages.enumerated() { await say(message, turn: turn, in: test, store) }
            if let seconds = test.espera { await waitForAlerts(seconds, test.id) }
            store.labUndo(snapshot, touched: journal?.touched ?? [], said: journal?.said ?? [])
            // Ya no hay nada de este caso: si se corta después, no queda nada que deshacer.
            journal = Journal(snapshot: snapshot, touched: [], said: [])
            save()
            let differences = store.labDifferences(snapshot)
            if !differences.isEmpty { out(["caso": test.id, "diferencias": differences]) }
        }
        store.onLocalWrite = nil
    }

    private func capture(_ message: String, _ id: String, _ store: FocusDataStore) async {
        let file = folder.appendingPathComponent("pedidos/\(id).json")
        NovaService.labCapture = { try? $0.write(to: file, options: .atomic) }
        defer { NovaService.labCapture = nil }
        store.sendNovaMessage(message)
        _ = await wait(60) { !store.isNovaTyping }
        out(["caso": id, "guardado": FileManager.default.fileExists(atPath: file.path)])
    }

    private func say(_ message: String, turn: Int, in test: Case, _ store: FocusDataStore) async {
        _ = await wait(600) { UIApplication.shared.applicationState == .active }
        let pace = argument("ritmo").flatMap(Double.init) ?? 6
        _ = await wait(pace) { Date().timeIntervalSince(self.lastSent) >= pace }
        lastSent = Date()
        journal?.said?.append(message.trimmingCharacters(in: .whitespacesAndNewlines))
        save()
        let before = store.labState(), count = store.novaMessages.count, began = Date()
        store.sendNovaMessage(message)
        // Aquí el Mac puede poner otra app delante, para probar que salir no corta la respuesta.
        out(["enviado": test.id])
        let answered = await wait(120) { !store.isNovaTyping }
        var line: [String: Any] = ["caso": test.id, "turno": turn, "dijo": message, "contesto": answered,
                                   "en_pantalla": UIApplication.shared.applicationState == .active,
                                   "segundos": (Date().timeIntervalSince(began) * 10).rounded() / 10]
        if let proposal = store.novaPendingProposal {
            line["propuesta"] = proposal.actionLabels
            line["antes_de_aplicar"] = store.labChanges(since: before)
            // Nunca se confirma algo que toque lo que ya era de la persona.
            let mine = store.labProposalTargets().subtracting(journal?.touched ?? [])
            if !mine.isEmpty { line["toca_lo_suyo"] = mine.count }
            else if test.confirma == true { store.confirmNovaProposal() }
        }
        let replies = store.novaMessages.dropFirst(count).filter { $0.role == .nova }
        line["respuestas"] = replies.map(\.content)
        line["recibo"] = replies.flatMap(\.actionLabels)
        line["cambios"] = store.labChanges(since: before)
        if let error = store.novaErrorMessage { line["error"] = error }
        out(line)
        save()
    }

    /// Lo que el iPhone tiene puesto para lo recién creado y, llegada la hora, lo
    /// que entregó: es la lista del propio iPhone, no lo que Focus cree.
    private func waitForAlerts(_ seconds: Int, _ id: String) async {
        let center = UNUserNotificationCenter.current(), mine = journal?.touched ?? []
        func about(_ request: UNNotificationRequest) -> Bool {
            (request.content.userInfo["eventId"] as? String).flatMap(UUID.init(uuidString:)).map(mine.contains) == true
        }
        let clock = DateFormatter()
        clock.dateFormat = "HH:mm:ss"
        // Las notificaciones y las alarmas se ponen justo después de guardar.
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        let waiting = await center.pendingNotificationRequests().filter(about)
        out(["caso": id, "permiso_alarmas": "\(AlarmService.shared.access)", "alarmas": AlarmService.shared.labAlarms,
             "avisos_puestos": waiting.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.sorted().map(clock.string)])
        let limit = Date().addingTimeInterval(Double(seconds))
        var arrived = Set<String>()
        while Date() < limit, arrived.count < waiting.count {
            for notice in await center.deliveredNotifications() where about(notice.request) && arrived.insert(notice.request.identifier).inserted {
                let content = notice.request.content
                out(["caso": id, "llego_a_las": clock.string(from: notice.date), "vista_a_las": clock.string(from: Date()),
                     "aviso": [content.title, content.subtitle, content.body].filter { !$0.isEmpty },
                     "en_pantalla": UIApplication.shared.applicationState == .active])
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        out(["caso": id, "avisos_que_llegaron": arrived.count, "avisos_esperados": waiting.count, "alarmas": AlarmService.shared.labAlarms])
    }

    /// Los permisos y la cola de avisos de la persona, sin decir de qué son.
    private func reportAlerts(_ store: FocusDataStore) async {
        let center = UNUserNotificationCenter.current(), settings = await center.notificationSettings()
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        let clock = DateFormatter()
        clock.dateFormat = "dd HH:mm"
        let dates = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(FocusAlerts.eventReminderPrefix) }
            .compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.sorted()
        out(["permiso_avisos": settings.authorizationStatus.rawValue, "tiras": settings.alertSetting.rawValue, "sonido": settings.soundSetting.rawValue,
             "centro": settings.notificationCenterSetting.rawValue, "bloqueo": settings.lockScreenSetting.rawValue,
             "resumen_programado": settings.scheduledDeliverySetting.rawValue, "avisos_encendidos": store.settings.remindersEnabled,
             "cuando": store.settings.eventAlerts.rawValue, "proximas_actividades": store.events.filter { $0.startTime > Date() }.count,
             "avisos_puestos": dates.prefix(20).map(clock.string), "total": dates.count,
             "permiso_alarmas": "\(AlarmService.shared.access)", "alarmas": AlarmService.shared.labAlarms])
    }

    private func save() {
        journal?.until = Date()
        guard let journal, let data = try? JSONEncoder().encode(journal) else { return }
        try? data.write(to: journalURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// El plan y los mensajes de hoy, para no dejar a la persona sin cupo.
    private func reportPlan(_ store: FocusDataStore) async {
        guard let token = store.syncCredentials?.accessToken else { return }
        var request = URLRequest(url: FocusConfig.apiOrigin.appendingPathComponent("api/me/plan"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return out(["plan": "no pude leerlo"]) }
        out(["plan": body["plan"] ?? "?", "sin_limite": body["betaUnlimited"] ?? "?", "uso": body["usage"] ?? [:]])
    }
}

/// Avisa que hay una prueba en marcha y que al final no queda nada.
struct AccountLabBanner: View {
    @ObservedObject private var lab = AccountLab.shared
    var body: some View {
        if AccountLab.requested {
            Text("\(lab.status) · Focus está probando en tu cuenta. No toques el iPhone: al final borro todo lo que cree.")
                .font(.caption.weight(.medium)).multilineTextAlignment(.center)
                .padding(10).frame(maxWidth: .infinity).background(.thinMaterial)
        }
    }
}
#endif
