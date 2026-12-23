#if DEBUG
import AVFoundation
import Combine
import Speech
import SwiftUI

/// Comprueba el dictado en un iPhone real con grabaciones en lugar del
/// micrófono. El simulador no tiene modelo de voz, así que esta es la única
/// prueba con el reconocedor de verdad. No abre la cuenta ni los datos de la
/// app. Se usa con `scripts/voice-lab.sh`; nunca se incluye en App Store.
///
/// `--voice-lab=<archivo en Documents/voz>` · `--speed=3` · `--tail=2` ·
/// `--fail-at=20` (interrumpe el reconocedor a los 20 s de audio).
enum VoiceLab {
    static var requested: Bool { CommandLine.arguments.contains { $0.hasPrefix("--voice-lab=") } }

    private static func argument(_ name: String) -> String? {
        CommandLine.arguments.first { $0.hasPrefix("--\(name)=") }.map { String($0.dropFirst(name.count + 3)) }
    }
    private static func number(_ name: String, _ fallback: Double) -> Double { argument(name).flatMap(Double.init) ?? fallback }

    private static let started = ProcessInfo.processInfo.systemUptime
    static func out(_ line: String) {
        print(String(format: "%7.2f ", ProcessInfo.processInfo.systemUptime - started) + line); fflush(stdout)
    }

    /// Entrega la grabación al ritmo de una voz y después silencio.
    private final class Recording: @unchecked Sendable {
        private let lock = NSLock()
        private var stopped = false
        private var isStopped: Bool { lock.withLock { stopped } }
        func stop() { lock.withLock { stopped = true } }

        func play(_ file: AVAudioFile, speed: Double, tail: Double, onBuffer: @escaping (AVAudioPCMBuffer) -> Void,
                  onSecond: @escaping (Double) -> Void, onEnd: @escaping () -> Void) {
            let format = file.processingFormat, chunk = AVAudioFrameCount(format.sampleRate * 0.023)
            DispatchQueue.global(qos: .userInitiated).async {
                let began = ProcessInfo.processInfo.systemUptime
                var sent = 0.0
                func pace(_ buffer: AVAudioPCMBuffer) {
                    onBuffer(buffer)
                    sent += Double(buffer.frameLength) / format.sampleRate
                    onSecond(sent)
                    let wait = began + sent / speed - ProcessInfo.processInfo.systemUptime
                    if wait > 0 { Thread.sleep(forTimeInterval: wait) }
                }
                while !self.isStopped, file.framePosition < file.length {
                    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk),
                          (try? file.read(into: buffer, frameCount: chunk)) != nil, buffer.frameLength > 0 else { break }
                    pace(buffer)
                }
                let end = sent + tail
                while !self.isStopped, sent < end {
                    guard let quiet = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { break }
                    quiet.frameLength = chunk
                    pace(quiet)
                }
                onEnd()
            }
        }
    }

    /// El reconocedor de verdad, anotando sus errores.
    private final class Overheard: VoiceListener {
        private let listener: VoiceListener, log: (String) -> Void
        init(_ listener: VoiceListener, log: @escaping (String) -> Void) { self.listener = listener; self.log = log }
        func append(_ buffer: AVAudioPCMBuffer) { listener.append(buffer) }
        func end() { listener.end() }
        func cancel() { listener.cancel() }
        @MainActor func start(_ update: @escaping @MainActor (NovaLiveService.RecognitionUpdate) -> Void) {
            listener.start { [log] result in
                if let error = result.error { log("ERROR \(error.domain) \(error.code)") }
                update(result)
            }
        }
    }

    private static var keep: [Any] = []

    @MainActor static func run() async {
        guard let name = argument("voice-lab") else { exit(4) }
        out("RESULTADO \(await transcribe(name, speed: number("speed", 1), tail: number("tail", 2), failAt: number("fail-at", 0), log: out))")
        exit(0)
    }

    /// El texto que el reconocedor de este iPhone escribe con una grabación,
    /// con el mismo servicio de dictado que usa la app.
    @MainActor static func transcribe(_ name: String, speed: Double = 1, tail: Double = 2, failAt: Double = 0,
                                      log: @escaping (String) -> Void = { _ in }) async -> String {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("voz")
        guard let file = try? AVAudioFile(forReading: folder.appendingPathComponent(name)) else { return "SIN ARCHIVO" }
        log("\(name) · \(Int(Double(file.length) / file.processingFormat.sampleRate)) s · ×\(speed) · iOS \(UIDevice.current.systemVersion)")

        let recording = Recording(), system = NovaLiveService.Recognition.system
        var running: VoiceListener?
        var failed = failAt == 0
        var service: NovaLiveService?
        var reported = 0.0
        let lab = NovaLiveService(microphone: .init(open: { feed, onLevel in
            recording.play(file, speed: speed, tail: tail, onBuffer: {
                feed.append($0); onLevel(NovaLiveService.bufferLevel($0))
            }, onSecond: { second in
                if second - reported >= 15 {
                    reported = second
                    DispatchQueue.main.async {
                        log("audio \(Int(second)) s · \(service?.transcript.split(separator: " ").count ?? 0) palabras · \(UIApplication.shared.applicationState == .active ? "en pantalla" : "FUERA DE PANTALLA")")
                    }
                }
                guard second >= failAt else { return }
                DispatchQueue.main.async {
                    guard !failed else { return }
                    failed = true; log("--- se corta el reconocedor ---"); running?.cancel()
                }
            }, onEnd: { DispatchQueue.main.async { log("--- Listo ---"); service?.stop() } })
            return .success(AVAudioEngine())
        }, close: { _, feed in recording.stop(); feed?.end() }),
        recognition: .init(unavailable: system.unavailable, listener: {
            let next = Overheard(system.listener(), log: log)
            running = next
            return next
        }))
        service = lab
        var longest = 0
        keep = [lab, lab.$transcript.dropFirst().sink { text in
            if text.count < longest - 25 { log("SE BORRÓ: \(longest) → \(text.count)") }
            longest = max(longest, text.count)
        }, lab.$state.sink { log("estado=\($0)") }, lab.$notice.sink { if let notice = $0 { log("aviso=\(notice)") } }]
        await lab.beginDictation()
        var idle = 0
        while idle < 4 {
            try? await Task.sleep(nanoseconds: 250_000_000)
            idle = lab.state == .listening || lab.state == .processing ? 0 : idle + 1
        }
        let text = lab.transcript
        keep = []
        return text
    }
}

/// Reemplaza a la app completa mientras dura la prueba.
struct VoiceLabApp: App {
    var body: some Scene { WindowGroup { VoiceLabScreen() } }
}

private struct VoiceLabScreen: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "waveform").font(.system(size: 54)).foregroundStyle(.tint)
            Text("Prueba del dictado").font(.title2.weight(.semibold))
            Text("Usa grabaciones, no tu micrófono. Se abre y se cierra sola varias veces.\n\nNo la cierres ni bloquees el teléfono.")
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center).padding(32)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
            VoiceLab.out("CERRADA DESDE EL TELÉFONO")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            VoiceLab.out("TELÉFONO BLOQUEADO U OTRA APP DELANTE")
        }
        .task { UIApplication.shared.isIdleTimerDisabled = true; await VoiceLab.run() }
    }
}
#endif
