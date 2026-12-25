import AVFoundation
import SwiftUI

/// Una voz en español del iPhone.
struct SpanishVoice: Identifiable, Equatable {
    let id: String
    let name: String
    /// «es-MX».
    let language: String
    /// 1: la que trae el iPhone. 2 y 3: mejorada y premium, que la persona descarga.
    let quality: Int

    /// «Paulina · México», «Paulina (mejorada) · México».
    var label: String {
        let country = language.split(separator: "-").last.flatMap { Locale(identifier: "es").localizedString(forRegionCode: String($0)) }
        // iOS ya le pone «(mejorada)» al nombre de algunas.
        let plain = name.replacingOccurrences(of: #"\s*\(.*\)$"#, with: "", options: .regularExpression)
        return plain + (quality > 1 ? " (mejorada)" : "") + (country.map { " · \($0)" } ?? "")
    }

    /// De la que mejor le va a la que menos: que suene natural y con un acento cercano al suyo.
    static func ranked(_ voices: [SpanishVoice], region: String?) -> [SpanishVoice] {
        func score(_ voice: SpanishVoice) -> Int {
            let country = voice.language.split(separator: "-").last.map(String.init) ?? ""
            let isNear = (country == "ES") == (region == "ES")
            return (isNear ? 10 : 0) + voice.quality * 3 + (country == region ? 2 : 0) + (country == "MX" ? 1 : 0)
        }
        return voices.filter { $0.language.hasPrefix("es") && !$0.id.contains("eloquence") && !$0.id.contains("speech.synthesis") }
            .sorted { (score($0), $1.id) > (score($1), $0.id) }
    }

    static func best(_ voices: [SpanishVoice], chosen: String?, region: String?) -> SpanishVoice? {
        voices.first { $0.id == chosen } ?? ranked(voices, region: region).first
    }

    /// Las que tiene este iPhone.
    static func installed(region: String? = Locale.current.region?.identifier) -> [SpanishVoice] {
        ranked(AVSpeechSynthesisVoice.speechVoices().map {
            SpanishVoice(id: $0.identifier, name: $0.name, language: $0.language, quality: $0.quality == .premium ? 3 : $0.quality == .enhanced ? 2 : 1)
        }, region: region)
    }
}

/// Lo que dice las líneas. En las pruebas hay uno que no suena.
@MainActor
protocol DaySpeaker: AnyObject {
    /// La línea que empieza; la línea y cuántos caracteres van; y la que terminó.
    var onStart: ((Int) -> Void)? { get set }
    var onProgress: ((Int, Int) -> Void)? { get set }
    var onFinish: ((Int) -> Void)? { get set }
    /// Algo más importante tomó el sonido, como una llamada.
    var onInterruption: (() -> Void)? { get set }
    /// Empieza de nuevo: lo que estaba diciendo se deja a medias.
    func speak(_ lines: [(index: Int, text: String)], voice: String?)
    func pause()
    func resume()
    func stop()
}

/// Cuenta el día en voz alta, línea por línea. Todo pasa en el iPhone.
@MainActor
final class DayVoice: ObservableObject {
    enum State: Equatable { case idle, speaking, paused, finished }
    @Published private(set) var state = State.idle
    @Published private(set) var line = 0
    /// Cuántos caracteres de la línea ya se dijeron.
    @Published private(set) var spoken = 0

    private let speaker: DaySpeaker
    private var lines: [String] = []

    init(speaker: DaySpeaker? = nil) {
        self.speaker = speaker ?? Self.usual()
        self.speaker.onStart = { [weak self] index in self.map { ($0.line, $0.spoken) = (index, 0) } }
        self.speaker.onProgress = { [weak self] index, count in
            guard let self, index == self.line else { return }
            self.spoken = count
        }
        self.speaker.onFinish = { [weak self] index in
            guard let self, index == self.line else { return }
            self.spoken = self.lines.indices.contains(index) ? self.lines[index].count : 0
            if index == self.lines.count - 1, self.state == .speaking { self.state = .finished }
        }
        self.speaker.onInterruption = { [weak self] in self?.pause() }
    }

    func play(_ lines: [String], from index: Int = 0, voice: String? = nil) {
        guard lines.indices.contains(index) else { return }
        self.lines = lines
        (line, spoken, state) = (index, 0, .speaking)
        speaker.speak(lines.enumerated().dropFirst(index).map { ($0.offset, $0.element) }, voice: voice)
    }

    func pause() {
        guard state == .speaking else { return }
        state = .paused
        speaker.pause()
    }

    func resume() {
        guard state == .paused else { return }
        state = .speaking
        speaker.resume()
    }

    func stop() {
        guard state != .idle else { return }
        state = .idle
        speaker.stop()
    }

    private static func usual() -> DaySpeaker {
        #if DEBUG
        if CommandLine.arguments.contains("--ui-testing") || NSClassFromString("XCTestCase") != nil { return SilentSpeaker() }
        #endif
        return PhoneSpeaker()
    }
}

/// La voz del iPhone. La música baja mientras habla y después vuelve.
@MainActor
final class PhoneSpeaker: NSObject, DaySpeaker {
    var onStart: ((Int) -> Void)?
    var onProgress: ((Int, Int) -> Void)?
    var onFinish: ((Int) -> Void)?
    var onInterruption: (() -> Void)?

    /// Activar el sonido y buscar la voz tarda, a veces medio segundo: va fuera del hilo de la pantalla y en orden.
    private static let audio = DispatchQueue(label: "me.usefocus.voice", qos: .userInitiated)
    private let synthesizer = AVSpeechSynthesizer()
    private let volume: Float
    private var indices: [ObjectIdentifier: Int] = [:]
    private var utterances: [AVSpeechUtterance] = []
    private var interruptions: NSObjectProtocol?
    private var turn = 0
    private var isPaused = false
    /// Lo que quedó listo para decirse mientras estaba en pausa.
    private var held: (() -> Void)?

    init(volume: Float = 1) {
        self.volume = volume
        super.init()
        synthesizer.delegate = self
        interruptions = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            let began = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            guard began else { return }
            MainActor.assumeIsolated { self?.onInterruption?() }
        }
    }

    deinit { interruptions.map(NotificationCenter.default.removeObserver) }

    func speak(_ lines: [(index: Int, text: String)], voice: String?) {
        forget()
        let mine = turn
        Self.audio.async { [weak self] in
            Self.activate()
            let region = Locale.current.region?.identifier
            let chosen = SpanishVoice.best(SpanishVoice.installed(region: region), chosen: voice, region: region)?.id
            Task { @MainActor in self?.begin(lines, voice: chosen, turn: mine) }
        }
    }

    /// Ya con el sonido listo. Si mientras tanto lo cerró o tocó otra línea, el turno es otro.
    private func begin(_ lines: [(index: Int, text: String)], voice: String?, turn mine: Int) {
        guard mine == turn else { return }
        guard !isPaused else {
            held = { [weak self] in self?.begin(lines, voice: voice, turn: mine) }
            return
        }
        let speaking = voice.flatMap { AVSpeechSynthesisVoice(identifier: $0) } ?? AVSpeechSynthesisVoice(language: "es-MX")
        utterances = lines.map { line in
            let utterance = AVSpeechUtterance(string: line.text)
            (utterance.voice, utterance.volume, utterance.postUtteranceDelay) = (speaking, volume, 0.2)
            return utterance
        }
        indices = Dictionary(uniqueKeysWithValues: zip(utterances, lines).map { (ObjectIdentifier($0), $1.index) })
        utterances.forEach(synthesizer.speak)
    }

    func pause() {
        isPaused = true
        synthesizer.pauseSpeaking(at: .word)
    }

    func resume() {
        isPaused = false
        if let held {
            self.held = nil
            return held()
        }
        // Tras una llamada, el sonido hay que pedirlo otra vez.
        let mine = turn
        Self.audio.async { [weak self] in
            Self.activate()
            Task { @MainActor in
                guard let self, mine == self.turn, !self.isPaused else { return }
                self.synthesizer.continueSpeaking()
            }
        }
    }

    func stop() {
        forget()
        Self.release()
    }

    /// Lo que estaba diciendo, o por decir, ya no cuenta.
    private func forget() {
        turn += 1
        (isPaused, held, indices, utterances) = (false, nil, [:], [])
        synthesizer.stopSpeaking(at: .immediate)
    }

    private nonisolated static func activate() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    /// Le devuelve el volumen a la música. Recién callado, el sonido a veces sigue ocupado: lo intenta otra vez.
    private static func release() {
        audio.async {
            let session = AVAudioSession.sharedInstance()
            if (try? session.setActive(false, options: .notifyOthersOnDeactivation)) != nil { return }
            Thread.sleep(forTimeInterval: 0.4)
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    fileprivate func tell(_ utterance: ObjectIdentifier, _ body: (Int) -> Void) {
        guard let index = indices[utterance] else { return }
        body(index)
    }

    fileprivate func finished(_ utterance: ObjectIdentifier) {
        guard let index = indices.removeValue(forKey: utterance) else { return }
        onFinish?(index)
        if indices.isEmpty {
            utterances = []
            Self.release()
        }
    }
}

extension PhoneSpeaker: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.tell(id) { self.onStart?($0) } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance), end = NSMaxRange(range)
        Task { @MainActor in self.tell(id) { self.onProgress?($0, end) } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }
}

#if DEBUG
/// Avanza como si hablara, sin sonar: para las pruebas y las vistas previas.
@MainActor
final class SilentSpeaker: DaySpeaker {
    var onStart: ((Int) -> Void)?
    var onProgress: ((Int, Int) -> Void)?
    var onFinish: ((Int) -> Void)?
    var onInterruption: (() -> Void)?
    /// Lo que tarda cada palabra. `--voice-pace=0.6` da tiempo a tocar la pantalla mientras cuenta.
    static var pace = CommandLine.arguments.first { $0.hasPrefix("--voice-pace=") }.flatMap { Double($0.dropFirst("--voice-pace=".count)) } ?? 0.09
    private(set) var voice: String?
    private var task: Task<Void, Never>?
    private var isPaused = false

    func speak(_ lines: [(index: Int, text: String)], voice: String?) {
        self.voice = voice
        isPaused = false
        task?.cancel()
        task = Task { [weak self] in
            for line in lines {
                guard !Task.isCancelled else { return }
                self?.onStart?(line.index)
                var end = 0
                for word in line.text.split(separator: " ", omittingEmptySubsequences: false) {
                    while self?.isPaused == true, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
                    guard !Task.isCancelled, let self else { return }
                    end += word.count + 1
                    self.onProgress?(line.index, min(end - 1, line.text.count))
                    try? await Task.sleep(for: .seconds(Self.pace))
                }
                guard !Task.isCancelled else { return }
                self?.onFinish?(line.index)
            }
        }
    }

    func pause() { isPaused = true }
    func resume() { isPaused = false }
    func stop() { task?.cancel(); task = nil }
}
#endif
