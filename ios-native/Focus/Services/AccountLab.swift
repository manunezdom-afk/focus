#if DEBUG
import SwiftUI

/// Pruebas en la cuenta real, desde el iPhone real: escribe en la conversación
/// de verdad, con la agenda de verdad y el servidor de producción, y después
/// deja todo como estaba. Se usa con `scripts/account-lab.sh`; nunca se incluye
/// en App Store.
///
/// `--account-lab=<archivo en Documents/pruebas>` · `--only=C01,C02` ·
/// `--account-lab-plan` (solo dice el plan y los mensajes de hoy) ·
/// `--account-lab-clean` (borra lo que haya dejado una prueba interrumpida) ·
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
    }

    private struct Journal: Codable {
        var snapshot: FocusDataStore.LabSnapshot
        var touched: Set<UUID>
    }

    private var journal: Journal?
    private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("pruebas")
    private var journalURL: URL { folder.appendingPathComponent("diario.json") }

    private func argument(_ name: String) -> String? {
        CommandLine.arguments.first { $0.hasPrefix("--\(name)=") }.map { String($0.dropFirst(name.count + 3)) }
    }

    /// Una línea por dato, para leerla desde el Mac.
    private func out(_ values: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: values, options: [.sortedKeys, .withoutEscapingSlashes]),
              let line = String(data: data, encoding: .utf8) else { return }
        print("LAB " + line); fflush(stdout)
    }

    func run(_ store: FocusDataStore) async {
        UIApplication.shared.isIdleTimerDisabled = true
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard await wait(30, { store.syncCredentials != nil && store.lastSyncAt != nil && store.syncState == .idle }) else {
            out(["error": "sin sesión o sin sincronizar", "sesion": store.syncCredentials != nil, "estado": "\(store.syncState)"]); return finish()
        }
        if let data = try? Data(contentsOf: journalURL), let left = try? JSONDecoder().decode(Journal.self, from: data) {
            journal = left
            store.labUndo(left.snapshot, touched: left.touched)
            out(["limpieza": left.touched.count, "igual": store.labDifferences(left.snapshot)])
        }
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
        let only = argument("only").map { Set($0.split(separator: ",").map(String.init)) }
        let cases = all.filter { only?.contains($0.id) ?? true }
        let snapshot = journal?.snapshot ?? store.labSnapshot()
        journal = Journal(snapshot: snapshot, touched: [])
        save()
        // Cada escritura se anota antes de guardarse: si la prueba se corta, la
        // siguiente sabe qué borrar.
        store.onLocalWrite = { [weak self] id in
            guard let self, self.journal?.touched.insert(id).inserted == true else { return }
            self.save()
        }
        for (index, test) in cases.enumerated() {
            status = "Prueba \(index + 1) de \(cases.count)"
            store.labStartConversation(snapshot)
            var messages = test.di ?? []
            if let voice = test.voz {
                let heard = await VoiceLab.transcribe(voice)
                out(["caso": test.id, "escuchado": heard])
                messages.append(heard)
            }
            for day in test.agenda ?? [] { out(["caso": test.id, "agenda": day, "hay": day < 0 ? store.labTasks() : store.labAgenda(day)]) }
            for (turn, message) in messages.enumerated() { await say(message, turn: turn, in: test, store) }
            store.labUndo(snapshot, touched: journal?.touched ?? [])
            let differences = store.labDifferences(snapshot)
            if !differences.isEmpty { out(["caso": test.id, "diferencias": differences]) }
        }
        store.onLocalWrite = nil
    }

    private func say(_ message: String, turn: Int, in test: Case, _ store: FocusDataStore) async {
        _ = await wait(600) { UIApplication.shared.applicationState == .active }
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
    }

    private func save() {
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
