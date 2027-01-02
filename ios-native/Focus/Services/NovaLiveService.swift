import Foundation
import Speech
import AVFoundation

/// Dictado local: escucha el micrófono y entrega el texto palabra por palabra.
/// `FieldDictation` lo escribe dentro del campo.
///
/// - Solo voz → texto. No hay respuesta hablada.
/// - Español de Chile y, si el iPhone no lo tiene descargado, otro español.
/// - Quien dicta decide cuándo terminar. El reconocedor cierra una frase en
///   cada pausa y puede detenerse solo: el dictado sigue y lo dicho se
///   conserva (`VoiceTranscript`).
///
/// Permisos: el caller llama `requestAuthorization()` antes de `start()`.
/// Si rechaza, `start()` no hace nada y `state` queda en `.denied`.
///
/// Privacidad: exige el modelo de reconocimiento en el dispositivo.
/// Si falta, muestra un error recuperable y permite continuar escribiendo.
/// No envía audio al backend de Focus ni habilita reconocimiento remoto.
@MainActor
final class NovaLiveService: ObservableObject {

    enum State: Equatable {
        case idle
        case requestingPermissions
        case listening
        case processing      // tras stop, esperando finalización del recognizer
        case error(String)
        case denied
    }

    @Published var state: State = .idle { didSet { if state != oldValue { onState?(oldValue, state) } } }
    @Published private(set) var transcript: String = ""
    /// Hasta dónde ese texto ya no va a cambiar, en UTF-16. Lo que sigue son las
    /// últimas palabras, que el iPhone todavía puede corregir.
    @Published private(set) var settled = 0
    /// Avisan en el mismo instante, sin esperar a que se dibuje la pantalla.
    var onState: ((State, State) -> Void)?
    var onHeard: (() -> Void)?
    /// El nivel de la voz va aparte: cambia decenas de veces por segundo, y la
    /// pantalla que escribe el texto no tiene por qué volver a armarse con él.
    let meter = VoiceMeter()
    @Published private(set) var isPausedForSilence = false
    @Published private(set) var notice: String?
    /// True only while the system permission dialogs are on screen. Opening the
    /// microphone with permission already granted is not a request.
    @Published private(set) var isAskingPermission = false

    // MARK: - Internals

    /// Permission operations are injectable so cancellation can be verified without audio hardware.
    struct Permissions {
        var currentStatus: () async -> AuthorizationCombined
        var requestSpeech: () async -> Bool
        var requestMicrophone: () async -> Bool

        static var system: Permissions {
            Permissions(
                currentStatus: {
                    let speech = SFSpeechRecognizer.authorizationStatus()
                    let mic = AVAudioApplication.shared.recordPermission
                    if speech == .authorized && mic == .granted { return .authorized }
                    if speech == .denied || speech == .restricted || mic == .denied { return .denied }
                    return .notDetermined
                },
                requestSpeech: { await NovaLiveService.requestSpeechRecognitionAuthorization() == .authorized },
                requestMicrophone: { await NovaLiveService.requestMicrophonePermission() }
            )
        }
    }

    /// The microphone's blocking calls. Injectable so that the order of
    /// opening and closing can be verified without audio hardware.
    struct Microphone {
        enum Failure: Error { case session, noInput, engine }
        /// Activates recording and starts an engine that delivers to `feed`.
        var open: (_ feed: VoiceAudioFeed,
                   _ onSound: @escaping (VoiceSound) -> Void) async -> Result<AVAudioEngine, Failure>
        /// Stops that engine, ends the feed's audio and releases recording.
        var close: (_ engine: AVAudioEngine, _ feed: VoiceAudioFeed?) -> Void

        static var system: Microphone {
            Microphone(open: { await VoiceAudioHardware.open(feed: $0, onSound: $1) },
                       close: { VoiceAudioHardware.close($0, feed: $1) })
        }
    }

    /// One result, free of Speech types so a real dictation can be replayed in tests.
    struct RecognitionUpdate {
        var text: String?
        /// The recognizer ended this phrase; its next result starts from empty text.
        var closesPhrase = false
        var isFinal = false
        var error: NSError?
    }

    /// The system recognizer. Injectable because the simulator has no speech model.
    struct Recognition {
        /// Why dictation cannot start, in the words the person reads. `nil` when it can.
        var unavailable: @MainActor () async -> String?
        /// A new listener for each run.
        var listener: @MainActor () -> VoiceListener

        @MainActor static var system: Recognition {
            Recognition(unavailable: {
                // Se busca en cada intento: el español pudo terminar de
                // descargarse con Focus abierta.
                let recognizer = await NovaLiveService.makeRecognizer()
                // El consentimiento promete dictado local. No habilitar una subida
                // automática de audio cuando falta el modelo de reconocimiento.
                guard let recognizer, recognizer.supportsOnDeviceRecognition else { return NovaLiveService.missingSpanish }
                return recognizer.isAvailable ? nil : "El dictado no está disponible en este momento. Intenta de nuevo en un rato."
            }, listener: { PhoneListener(NovaLiveService.sharedRecognizer) })
        }
    }

    private let permissions: Permissions
    private let microphone: Microphone
    private let recognition: Recognition
    /// Every teardown invalidates suspended permission requests and queued audio callbacks.
    private(set) var sessionGeneration = UUID()
    /// An engine that is recording. Holding it means the microphone is open.
    private var audioEngine: AVAudioEngine?
    private var audioFeed: VoiceAudioFeed?
    private var listener: VoiceListener?
    /// Identifies the current run: a late result of an earlier one is ignored.
    private var recognitionRun = 0
    /// Runs started in a row without hearing a single new word.
    private var fruitlessRuns = 0
    private var resumeTask: Task<Void, Never>?
    private var spoken = VoiceTranscript()
    private var words = SettledWords()
    private var finishTask: Task<Void, Never>?
    /// Por qué se dejó de escuchar, si la persona no tocó terminar.
    private var interruption: Interruption?
    /// Cambió la salida de audio mientras el micrófono se abría.
    private var routeChangedWhileOpening = false
    /// El iPhone transcribe un dictado a la vez, y cada campo tiene el suyo.
    private static weak var current: NovaLiveService?
    private var audioObservers: [NSObjectProtocol] = []
    private var captureStartedAt: TimeInterval?

    /// El micrófono se cierra solo si nadie habla. Contar muchas cosas lleva
    /// pausas para pensar o para mirar una lista: lo que se dijera con el
    /// micrófono ya cerrado se perdería, así que la espera es larga. Además el
    /// audio tiene que estar bajo un momento (`lowEnergyHoldSeconds`), porque el
    /// texto a veces llega después que la voz.
    var silenceWithoutWords: Double = 10
    var silenceAfterWords: Double = 15
    /// Con el micrófono ya cerrado: sin texto nuevo en este rato no falta nada más.
    var quietBeforeFinishing: Double = 2
    /// Una palabra que lleva este rato igual ya no cambia, aunque su frase siga.
    var quietBeforeSettling = SettledWords.quiet
    /// El dedo suele llegar antes de que termine la última sílaba: el micrófono
    /// sigue abierto este instante, o la última palabra queda cortada.
    var lastSyllable: Double = 0.3
    static let longestFinish: Double = 15
    /// Lo que un campo espera a que termine el dictado del otro.
    static let longestWaitForOther: Double = 3
    private static let lowEnergyHoldSeconds: Double = 0.6
    /// Tope para no dejar un micrófono abierto por olvido.
    static let longestDictation: Double = 300
    /// Con un sonido más fuerte que este, en decibeles, el micrófono no se cierra por
    /// silencio. Es fijo a propósito: el ruido de un café no debe dejarlo abierto.
    private static let speechEnergyThreshold: Float = -52.5

    /// Timer monotónico para detectar silencio. Lo reseteamos cada vez que
    /// llega texto nuevo del reconocedor o el sonido pasa el umbral.
    private var lastSpeechAt: TimeInterval?
    /// Última vez que el sonido estuvo por encima del umbral.
    /// Usado por el VAD para evitar corte mientras hay energía.
    private var lastHighEnergyAt: TimeInterval?
    /// Segundos que sonaron claramente por sobre el ruido del lugar.
    private var voiceSeconds: TimeInterval = 0
    /// Alguien habló en este dictado, se le haya entendido o no.
    var heardVoice: Bool { voiceSeconds >= 0.4 }
    private var silenceCheckTask: Task<Void, Never>?

    /// A recognizer is reusable, and creating one talks to the system speech
    /// service. One is kept so that the first tap does not pay for it.
    private static var sharedRecognizer: SFSpeechRecognizer?

    /// Quien ya puede dictar usa el mismo de siempre. Si falta el modelo se busca otra
    /// vez, fuera del hilo de la pantalla: preguntar por cada español puede tardar.
    private static func makeRecognizer() async -> SFSpeechRecognizer? {
        if let ready = sharedRecognizer, ready.supportsOnDeviceRecognition { return ready }
        let current = sharedRecognizer
        sharedRecognizer = await Task.detached(priority: .userInitiated) { spanishRecognizer(keeping: current) }.value
        return sharedRecognizer
    }

    /// El español de Chile y, si este iPhone no tiene su modelo, el primero
    /// que pueda transcribir sin salir del teléfono.
    private nonisolated static func spanishRecognizer(keeping current: SFSpeechRecognizer? = nil) -> SFSpeechRecognizer? {
        choose(keeping: current, hasModel: \.supportsOnDeviceRecognition,
               from: ["es_CL", "es_MX", "es_US", "es_ES", "es_419", "es_CO"].lazy.compactMap { SFSpeechRecognizer(locale: Locale(identifier: $0)) })
            ?? SFSpeechRecognizer()
    }

    /// El que ya se usa sigue mientras tenga su modelo. Si no lo tiene se vuelve
    /// a buscar: antes quedaba elegido hasta cerrar la app, y quien activaba el
    /// dictado en Ajustes volvía a leer que no podía dictar.
    nonisolated static func choose<R>(keeping current: R?, hasModel: (R) -> Bool, from spanish: some Sequence<R>) -> R? {
        if let current, hasModel(current) { return current }
        return spanish.first(where: hasModel) ?? current ?? spanish.first(where: { _ in true })
    }

    /// Falta una descarga, no un iPhone mejor.
    static let missingSpanish = "Para dictar, activa Dictado en Ajustes > General > Teclado y espera a que se descargue el español. Mientras tanto puedes escribir aquí."

    /// Readies speech recognition before the first tap on the microphone. It
    /// asks for no permission and opens no audio. Preguntarle al servicio de voz
    /// puede tardar, y pasa justo cuando se acaba de abrir la app: fuera del hilo
    /// de la pantalla no estorba al primer toque.
    static func prepare() {
        guard sharedRecognizer == nil else { return }
        Task.detached(priority: .utility) {
            let recognizer = spanishRecognizer()
            await MainActor.run { if sharedRecognizer == nil { sharedRecognizer = recognizer } }
        }
    }

    init(permissions: Permissions = .system, microphone: Microphone = .system,
         recognition: Recognition? = nil) {
        self.permissions = permissions
        self.microphone = microphone
        self.recognition = recognition ?? .system
        observeAudioSession()
    }

    // MARK: - Permission flow

    /// Pide los DOS permisos necesarios en orden: Speech Recognition + Micrófono.
    /// Devuelve `true` solo si ambos quedan autorizados.
    func requestAuthorization() async -> Bool {
        guard !Task.isCancelled else { return false }
        tearDown()
        let granted = await requestAuthorization(for: sessionGeneration)
        if granted { state = .idle }
        return granted
    }

    private func requestAuthorization(for generation: UUID) async -> Bool {
        guard continueSession(generation) else { return false }
        state = .requestingPermissions
        let speechGranted = await permissions.requestSpeech()
        guard continueSession(generation) else { return false }
        guard speechGranted else {
            state = .denied
            return false
        }
        let micGranted = await permissions.requestMicrophone()
        guard continueSession(generation) else { return false }
        guard micGranted else {
            state = .denied
            return false
        }
        return true
    }

    func currentAuthorizationStatus() async -> AuthorizationCombined {
        await permissions.currentStatus()
    }

    /// One lifecycle spans permission lookup, permission dialogs and recording:
    /// a lookup that was cancelled meanwhile must not start a fresh session.
    func beginDictation() async {
        guard !Task.isCancelled else { return }
        tearDown()
        // Lo de la vez anterior ya está escrito en el campo: si algo corta aquí, no se repite.
        forgetWords()
        let generation = sessionGeneration
        state = .requestingPermissions
        let status = await currentAuthorizationStatus()
        guard continueSession(generation) else { return }
        if status == .denied {
            state = .denied
            return
        }
        if status == .notDetermined {
            isAskingPermission = true
            let granted = await requestAuthorization(for: generation)
            if sessionGeneration == generation { isAskingPermission = false }
            guard granted else { return }
        }
        guard continueSession(generation) else { return }
        await startCapture(for: generation)
    }

    enum AuthorizationCombined {
        case authorized
        case denied
        case notDetermined
    }

    private static func requestSpeechRecognitionAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }
    }

    private static func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioApplication.requestRecordPermission { granted in
                cont.resume(returning: granted)
            }
        }
    }

    // MARK: - Listening

    /// Arranca la captura + transcripción. Asume permisos ya autorizados —
    /// si no lo están, devuelve error y deja `state = .denied`.
    func start() async {
        guard !Task.isCancelled else { return }
        tearDown()
        let generation = sessionGeneration
        let auth = await currentAuthorizationStatus()
        guard continueSession(generation) else { return }
        guard auth == .authorized else {
            state = .denied
            return
        }
        await startCapture(for: generation)
    }

    private func startCapture(for generation: UUID) async {
        guard continueSession(generation) else { return }
        // El otro campo todavía espera sus últimas palabras, quizás para enviarlas: el iPhone
        // transcribe un dictado a la vez, así que primero termina ese.
        if let other = Self.current, other !== self {
            other.stop()
            let asked = ProcessInfo.processInfo.systemUptime
            while other.state == .processing, ProcessInfo.processInfo.systemUptime - asked < Self.longestWaitForOther {
                try? await Task.sleep(nanoseconds: 50_000_000)
                guard continueSession(generation) else { return }
            }
            if other.state == .processing { other.finalizeListening() }
        }
        Self.current = self
        forgetWords()
        fruitlessRuns = 0
        notice = nil
        meter.restart()
        lastHighEnergyAt = nil
        voiceSeconds = 0

        let reason = await recognition.unavailable()
        guard continueSession(generation) else { return }
        if let reason {
            state = .error(reason)
            return
        }

        await openMicrophone(for: generation, listener: recognition.listener())
    }

    private func listen(with next: VoiceListener, for generation: UUID) {
        recognitionRun += 1
        let run = recognitionRun
        listener = next
        next.start { [weak self] update in
            guard let self, self.recognitionRun == run else { return }
            self.receiveRecognitionUpdate(text: update.text, closesPhrase: update.closesPhrase,
                isFinal: update.isFinal, error: update.error, generation: generation)
        }
    }

    /// The recognizer stopped by itself (a failure, a limit of its own) while
    /// the person keeps talking. The same microphone goes on with a new run;
    /// audio is kept from this instant even if the run starts a moment later.
    private func resumeRecognition(for generation: UUID) -> Bool {
        guard audioEngine != nil, let audioFeed, fruitlessRuns < 3 else { return false }
        fruitlessRuns += 1
        recognitionRun += 1
        let next = recognition.listener()
        audioFeed.use(next)
        let wait = UInt64(fruitlessRuns - 1) * 400_000_000
        resumeTask?.cancel()
        resumeTask = Task { @MainActor [weak self] in
            if wait > 0 { try? await Task.sleep(nanoseconds: wait) }
            guard !Task.isCancelled, let self, self.sessionGeneration == generation,
                  self.state == .listening || self.state == .processing else { return }
            self.listen(with: next, for: generation)
        }
        return true
    }

    /// Opens the microphone away from the main thread: activating the audio
    /// session and starting the engine block for a noticeable moment. Kept separate
    /// from `startCapture` so the order can be tested without audio hardware.
    func openMicrophone(for generation: UUID, listener next: VoiceListener) async {
        guard continueSession(generation) else { return }
        state = .requestingPermissions
        routeChangedWhileOpening = false
        // Each recording owns its feed: a queued buffer from an old engine
        // must never reach a newer recording's recognition.
        let feed = VoiceAudioFeed(next)
        let opened = await microphone.open(feed) { [weak self] sound in
            // Esta closure NO viene en MainActor: el nivel ya llega calculado
            // y saltamos al main solo para publicar y revisar el silencio.
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == generation,
                      self.state == .listening else { return }
                self.receiveSound(sound, generation: generation)
            }
        }
        // The person may have cancelled, or started over, while the hardware
        // was starting. That microphone must not stay open.
        guard continueSession(generation) else {
            if case .success(let engine) = opened { microphone.close(engine, feed) }
            return
        }
        switch opened {
        case .failure(let failure):
            tearDown()
            switch failure {
            case .session: state = .error("No pude activar el micrófono. Intenta otra vez.")
            case .noInput: state = .error("No hay un micrófono disponible. Revisa la conexión e intenta otra vez.")
            case .engine: state = .error("No pude iniciar la captura de audio.")
            }
        case .success(let engine):
            audioEngine = engine
            audioFeed = feed
            listen(with: next, for: generation)
            beginListening(at: ProcessInfo.processInfo.systemUptime)
            startSilenceWatchdog(generation: generation)
            if routeChangedWhileOpening { pauseIfMicrophoneStopped() }
        }
    }

    /// Termina la grabación. Si hay transcripción acumulada, queda visible
    /// en `transcript` y el caller puede leerla. `state` pasa a
    /// `.processing` brevemente mientras el recognizer cierra, y queda en
    /// `.idle` cuando termina.
    func stop() {
        guard state == .listening else { return }
        state = .processing
        meter.rest()
        if isPausedForSilence { isPausedForSilence = false }
        // El micrófono se cierra enseguida, no cuando termine la transcripción.
        if lastSyllable <= 0 { closeMicrophone() }
        // Las últimas palabras vienen en camino: se cierra con el resultado final.
        // Si no llega, cuando deja de llegar texto. Un plazo fijo cortaba la
        // última frase cuando el iPhone transcribía con atraso.
        let generation = sessionGeneration, stopped = ProcessInfo.processInfo.systemUptime, tail = max(0, lastSyllable)
        finishTask?.cancel()
        finishTask = Task { @MainActor [weak self] in
            if tail > 0 {
                try? await Task.sleep(nanoseconds: UInt64(tail * 1_000_000_000))
                guard !Task.isCancelled, self?.sessionGeneration == generation, self?.state == .processing else { return }
                self?.closeMicrophone()
            }
            while let self, !Task.isCancelled, self.sessionGeneration == generation, self.state == .processing {
                let now = ProcessInfo.processInfo.systemUptime
                let quiet = now - max(stopped, self.lastSpeechAt ?? stopped)
                guard quiet < self.quietBeforeFinishing, now - stopped < Self.longestFinish else { return self.finalizeListening() }
                try? await Task.sleep(nanoseconds: UInt64((self.quietBeforeFinishing - quiet) * 1_000_000_000))
            }
        }
    }

    /// Cancelación inmediata: descarta lo que haya y vuelve a idle. La UI
    /// llama esto cuando el usuario toca "Cancelar" o cuando el contexto
    /// requiere parar todo (cambio de tab, app va a background, logout).
    func cancel() {
        tearDown()
        forgetWords()
        notice = nil
        state = .idle
    }

    private func forgetWords() {
        spoken = VoiceTranscript()
        words = SettledWords()
        transcript = ""
        settled = 0
    }

    enum Interruption {
        case silence, limit
        /// El reconocedor terminó solo.
        case ended
        case background, audioSession, routeChanged, mediaServicesReset
        /// La persona pasó a otra pantalla de Focus.
        case leftScreen
    }

    /// El micrófono se cierra en el acto y no se vuelve a abrir solo. Lo que ya se dijo no se
    /// pierde: las últimas palabras llegan un instante después, igual que al tocar terminar.
    func pauseForInterruption(_ reason: Interruption) {
        switch state {
        case .listening:
            interruption = reason
            stop()
            closeMicrophone()
        case .processing:
            // Terminar ya se había tocado. En otra pantalla de Focus se cierra solo en un instante.
            if reason != .leftScreen { closeMicrophone() }
        case .requestingPermissions:
            tearDown()
            notice = Self.notice(for: reason, heard: false)
            state = .idle
        case .idle, .denied, .error: break
        }
    }

    /// Lo que se le dice a la persona al terminar. `nil`: no hay nada que explicar.
    private static func notice(for reason: Interruption?, heard: Bool) -> String? {
        let next = heard ? "Tu texto sigue aquí; toca el micrófono para seguir." : "Toca el micrófono para volver a dictar."
        switch reason {
        case .background, .leftScreen: return heard ? "El dictado se detuvo al salir. Tu texto sigue aquí." : nil
        case .audioSession: return "El dictado se interrumpió. \(next)"
        case .routeChanged: return "El iPhone cambió de micrófono. \(next)"
        case .mediaServicesReset: return "El audio se reinició. \(next)"
        case .limit: return "Dejé de escuchar a los 5 minutos. \(next)"
        case .silence where heard: return "Dejé de escuchar porque hubo silencio. Tu texto sigue aquí."
        case .ended where heard: return "El dictado se detuvo. \(next)"
        case nil where heard: return nil
        case .silence, .ended, nil: return "No escuché ninguna palabra. Puedes volver a dictar o escribir."
        }
    }

    func handleRouteChange(reason: UInt) {
        guard [AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue,
               AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue,
               AVAudioSession.RouteChangeReason.noSuitableRouteForCategory.rawValue,
               AVAudioSession.RouteChangeReason.routeConfigurationChange.rawValue].contains(reason) else { return }
        pauseIfMicrophoneStopped()
    }

    /// Unos audífonos que se conectan no cambian el micrófono en uso. El
    /// dictado solo se detiene si el motor de audio dejó de grabar. Mientras se
    /// abre todavía no hay motor, y al terminar ya no hace falta.
    private func pauseIfMicrophoneStopped() {
        guard let audioEngine else { routeChangedWhileOpening = true; return }
        if !audioEngine.isRunning { pauseForInterruption(.routeChanged) }
    }

    private func observeAudioSession() {
        let center = NotificationCenter.default
        audioObservers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            let began = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            if began { Task { @MainActor [weak self] in self?.pauseForInterruption(.audioSession) } }
        })
        audioObservers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notification in
            let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
            Task { @MainActor [weak self] in self?.handleRouteChange(reason: reason) }
        })
        audioObservers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] notification in
            let changed = (notification.object as? AVAudioEngine).map(ObjectIdentifier.init)
            Task { @MainActor [weak self] in
                guard let self, let engine = self.audioEngine, ObjectIdentifier(engine) == changed else { return }
                self.pauseIfMicrophoneStopped()
            }
        })
        for name in [AVAudioSession.mediaServicesWereResetNotification, AVAudioSession.mediaServicesWereLostNotification] {
            audioObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.pauseForInterruption(.mediaServicesReset) }
            })
        }
    }

    /// Cleanup defensivo cuando el service se desinstancia (ej. logout
    /// destruye MiDiaView). Sin esto, el audio engine podría quedar
    /// activo en memoria hasta que iOS lo recicle. `tearDown` libera el
    /// inputNode, el audioEngine, el reconocimiento y la audio session.
    deinit {
        // No podemos usar @MainActor desde deinit; las propiedades que
        // tocamos son thread-safe (audioEngine sync) o solo metadata.
        finishTask?.cancel()
        silenceCheckTask?.cancel()
        audioObservers.forEach { NotificationCenter.default.removeObserver($0) }
        resumeTask?.cancel()
        listener?.cancel()
        if let audioEngine { microphone.close(audioEngine, audioFeed) }
    }

    // MARK: - Internals

    private func finalizeListening() {
        tearDown()
        settleEverything()
        notice = Self.notice(for: interruption, heard: !transcript.isEmpty)
        state = .idle
    }

    /// Ya no llegará nada más: lo que se ve es lo definitivo.
    private func settleEverything() {
        let length = transcript.utf16.count
        guard settled != length else { return }
        settled = length
        onHeard?()
    }

    /// Stops capture and ends the listener's audio. With an engine open the
    /// hardware calls run in order off the main thread, so nobody waits for the
    /// microphone to shut down.
    private func closeMicrophone() {
        if let engine = audioEngine {
            microphone.close(engine, audioFeed)
            audioEngine = nil
        } else {
            audioFeed?.end()
        }
    }

    private func tearDown() {
        sessionGeneration = UUID()
        finishTask?.cancel()
        finishTask = nil
        silenceCheckTask?.cancel()
        silenceCheckTask = nil
        isAskingPermission = false
        closeMicrophone()
        audioFeed = nil
        resumeTask?.cancel()
        resumeTask = nil
        recognitionRun += 1
        listener?.cancel()
        listener = nil
        lastSpeechAt = nil
        lastHighEnergyAt = nil
        captureStartedAt = nil
        meter.rest()
        if isPausedForSilence { isPausedForSilence = false }
    }

    private func continueSession(_ generation: UUID) -> Bool {
        guard sessionGeneration == generation else { return false }
        guard !Task.isCancelled else {
            tearDown()
            state = .idle
            return false
        }
        return true
    }

    /// Kept separate from Speech's callback to test stale results without a microphone.
    func receiveRecognitionUpdate(text: String?, closesPhrase: Bool = false, isFinal: Bool,
                                  error: NSError?, generation: UUID) {
        guard sessionGeneration == generation,
              state == .listening || state == .processing else { return }
        if let text {
            let now = ProcessInfo.processInfo.systemUptime
            spoken.receive(text, closes: closesPhrase || isFinal, isFinal: isFinal, at: now)
            let isNew = spoken.text != transcript
            if isNew {
                transcript = spoken.text
                lastSpeechAt = now
                fruitlessRuns = 0
            }
            if settleWords(at: now) || isNew { onHeard?() }
        }
        guard isFinal || error != nil else { return }
        spoken.close()
        guard state == .listening else { finalizeListening(); return }
        // Nobody asked to finish: keep listening. Un ajuste del iPhone no se
        // arregla volviendo a intentar.
        if error.map(Self.needsSettings) != true, resumeRecognition(for: generation) { return }
        if let error, transcript.isEmpty {
            tearDown()
            state = .error(Self.explanation(for: error))
        } else {
            interruption = .ended
            finalizeListening()
        }
    }

    /// `true` si alguna palabra dejó de estar en duda.
    private func settleWords(at uptime: TimeInterval) -> Bool {
        let length = words.length(in: transcript, closed: spoken.closedText.utf16.count, at: uptime, quiet: quietBeforeSettling)
        guard length != settled else { return false }
        settled = length
        return true
    }

    /// 201: the iPhone's own Dictation switch is off, so no app can transcribe.
    /// 102: its Spanish model is missing or does not open.
    private static func needsSettings(_ error: NSError) -> Bool {
        error.domain == "kLSRErrorDomain" && [102, 201].contains(error.code)
    }

    private static func explanation(for error: NSError) -> String {
        if needsSettings(error), error.code == 201 {
            return "Activa Dictado en Ajustes > General > Teclado y vuelve a intentarlo. También puedes escribir."
        }
        // 1101: el servicio de dictado del iPhone no respondió. Hablar más claro no cambia nada.
        if needsSettings(error) || (error.domain == "kAFAssistantErrorDomain" && error.code == 1101) {
            return "El dictado de este iPhone no respondió. Revisa en Ajustes > General > Teclado que Dictado esté activado y el español descargado. También puedes escribir."
        }
        return "No pude entender el audio. Intenta otra vez."
    }

    /// Monotonic lifecycle clocks are testable without recording audio.
    func beginListening(at uptime: TimeInterval) {
        captureStartedAt = uptime
        lastSpeechAt = uptime
        lastHighEnergyAt = nil
        notice = nil
        interruption = nil
        if isPausedForSilence { isPausedForSilence = false }
        state = .listening
    }

    func checkSilence(at uptime: TimeInterval) {
        guard state == .listening, let started = captureStartedAt else { return }
        if settleWords(at: uptime) { onHeard?() }
        let speechIdle = uptime - (lastSpeechAt ?? started)
        let energyIdle = uptime - (lastHighEnergyAt ?? started)
        let paused = energyIdle >= 0.8 && speechIdle >= 0.8
        if paused != isPausedForSilence { isPausedForSilence = paused }
        let quiet = speechIdle >= (transcript.isEmpty ? silenceWithoutWords : silenceAfterWords)
            && energyIdle >= Self.lowEnergyHoldSeconds
        if quiet || uptime - started >= Self.longestDictation {
            interruption = quiet ? .silence : .limit
            stop()
        }
    }

    private func startSilenceWatchdog(generation: UUID) {
        silenceCheckTask?.cancel()
        silenceCheckTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard !Task.isCancelled, let self, self.sessionGeneration == generation,
                      self.state == .listening else { return }
                self.checkSilence(at: ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    // MARK: - Audio level

    func receiveSound(_ sound: VoiceSound, generation: UUID, uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard sessionGeneration == generation, state == .listening else { return }
        voiceSeconds += meter.hear(sound, at: uptime)
        guard sound.average >= Self.speechEnergyThreshold else { return }
        lastHighEnergyAt = uptime
        if isPausedForSilence { isPausedForSilence = false }
    }
}

/// Cuán fuerte sonó un trozo de audio, en decibeles, por tramos cortos.
struct VoiceSound {
    static let step: TimeInterval = 0.02
    var decibels: [Float]
    var step = Self.step

    /// El promedio del trozo entero.
    var average: Float {
        let power = decibels.reduce(0) { $0 + pow(10, $1 / 10) } / Float(max(decibels.count, 1))
        return 10 * log10(max(power, 1e-16))
    }
}

extension VoiceSound {
    /// iOS entrega el audio de a 0,1 s: medido entero, las sílabas y sus pausas se promedian.
    init(_ buffer: AVAudioPCMBuffer) {
        let length = Int(buffer.frameLength), rate = buffer.format.sampleRate
        guard let samples = buffer.floatChannelData?.pointee, length > 0, rate > 0 else { self.init(decibels: []); return }
        let count = max(Int((Double(length) / rate / Self.step).rounded()), 1)
        let decibels = (0..<count).map { part -> Float in
            let from = length * part / count, to = length * (part + 1) / count
            guard to > from else { return -160 }
            var sum: Float = 0, squares: Float = 0
            for index in from..<to { sum += samples[index]; squares += samples[index] * samples[index] }
            // Sin el promedio: un micrófono puede entregar todo corrido, y eso no suena.
            let mean = sum / Float(to - from)
            return 10 * log10(max(squares / Float(to - from) - mean * mean, 1e-16))
        }
        self.init(decibels: decibels, step: Double(length) / rate / Double(count))
    }
}

/// Cuánto se nota la voz sobre el ruido del lugar, de 0 a 1.
///
/// Cada micrófono entrega la voz a su volumen, y el del iPhone, sin realce automático,
/// muy bajo: con un volumen fijo como referencia no se movía nada. Aquí se compara con lo
/// que se oye cuando nadie habla y con lo más fuerte que se ha dicho.
struct VoiceGain {
    /// Hasta aquí sobre el ruido del lugar es el mismo ruido, que nunca es parejo.
    private static let gate: Float = 8
    /// Una voz a esta distancia del ruido ya se ve entera.
    private static let span: Float = 26
    /// Entre lo más fuerte y un punto: con más, todas las sílabas se verían iguales.
    private static let range: Float = 22
    /// Cada cuánto se vuelve a buscar el ruido, en segundos: siempre hay una pausa entre palabras.
    private static let memory: Float = 4
    private static let quietest: Float = -80
    /// Lo más bajo que se oyó en este tramo y en el anterior. Se parte creyendo que el lugar
    /// es tranquilo, para que se vea a quien habla apenas toca; en 1,5 s ya se sabe.
    private var low: Float = .infinity, lowBefore: Float = -65
    private var age = memory - 1.5
    private var top: Float = -160

    mutating func level(of decibels: Float, lasting time: Float) -> Float {
        let sound = decibels.isFinite ? max(decibels, Self.quietest) : Self.quietest
        age += time
        if age > Self.memory { (lowBefore, low, age) = (low, sound, 0) }
        low = min(low, sound)
        let noise = min(low, lowBefore)
        // Un golpe no cuenta como voz, y si se habla más bajo se acostumbra de a poco.
        top = max(top - 3 * time, noise + Self.span)
        if sound > top { top += (sound - top) * (1 - pow(0.001, time)) }
        let bottom = max(noise + Self.gate, top - Self.range)
        return min(max((sound - bottom) / (top - bottom), 0), 1)
    }
}

/// Lo que se oye en cada instante, para quien dibuja cuadro a cuadro.
@MainActor
final class VoiceMeter {
    private var gain = VoiceGain()
    private var levels: [Float] = []
    private var step = VoiceSound.step
    private var since: TimeInterval = 0

    /// Devuelve cuántos segundos de este trozo sonaron claramente a voz.
    @discardableResult
    func hear(_ sound: VoiceSound, at time: TimeInterval) -> TimeInterval {
        guard !sound.decibels.isEmpty else { return 0 }
        levels = sound.decibels.map { gain.level(of: $0, lasting: Float(sound.step)) }
        step = sound.step
        since = time
        return Double(levels.filter { $0 >= 0.35 }.count) * step
    }

    /// El trozo llega entero y se muestra a su ritmo. Si deja de llegar audio, baja.
    func level(at time: TimeInterval) -> Float {
        guard let last = levels.last else { return 0 }
        let index = max(time - since, 0) / step
        return index < Double(levels.count) ? levels[Int(index)] : (index - Double(levels.count)) * step < 0.3 ? last : 0
    }

    func rest() { levels = [] }
    func restart() { rest(); gain = VoiceGain() }
}

/// Quien escucha: recibe el audio del micrófono y entrega texto.
protocol VoiceListener: AnyObject {
    /// Llega desde el hilo del audio, también antes de `start`: nada se pierde.
    func append(_ buffer: AVAudioPCMBuffer)
    /// No habrá más audio. Las últimas palabras vienen en camino.
    func end()
    /// Los resultados llegan en orden y en el hilo de la pantalla.
    @MainActor func start(_ update: @escaping @MainActor (NovaLiveService.RecognitionUpdate) -> Void)
    func cancel()
}

/// El reconocedor de iOS 17 en adelante, siempre dentro del iPhone.
final class PhoneListener: VoiceListener {
    private let recognizer: SFSpeechRecognizer?
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private var task: SFSpeechRecognitionTask?

    init(_ recognizer: SFSpeechRecognizer?) {
        self.recognizer = recognizer
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
    }

    func append(_ buffer: AVAudioPCMBuffer) { request.append(buffer) }
    func end() { request.endAudio() }
    func cancel() { task?.cancel() }

    @MainActor func start(_ update: @escaping @MainActor (NovaLiveService.RecognitionUpdate) -> Void) {
        task = recognizer?.recognitionTask(with: request) { result, error in
            let result = NovaLiveService.RecognitionUpdate(
                text: result?.bestTranscription.formattedString,
                // These details only come with a phrase that has just ended.
                closesPhrase: result?.speechRecognitionMetadata != nil,
                isFinal: result?.isFinal ?? false, error: error as NSError?)
            // Each result builds on the previous one, so order matters.
            DispatchQueue.main.async { MainActor.assumeIsolated { update(result) } }
        }
    }
}

/// Todo lo dictado hasta ahora.
///
/// El reconocedor del iPhone cierra la frase en cada pausa (y cada minuto) y
/// empieza la siguiente con el texto vacío; al terminar puede entregar incluso
/// un resultado sin texto. Aquí se junta todo: ni una pausa, ni un resultado
/// vacío, ni un error borran lo dicho. Una frase solo desaparece cuando la que
/// llega ya la contiene.
struct VoiceTranscript: Equatable {
    private(set) var phrases: [String] = []
    private(set) var live = ""
    /// Las últimas frases que la que se oye ya contiene. Se quitan al cerrarla:
    /// «sal» puede ser todavía el comienzo de «salmón».
    private var repeated = 0
    /// Después de una pausa, este reconocedor ya empezó una frase desde cero: no acumula lo anterior.
    private var startsEmpty = false
    /// La frase que se oye repite cifras a propósito: «veintidós… veintidós».
    private var isSaidAgain = false
    private var closedAt = -TimeInterval.infinity

    var text: String { (phrases.dropLast(repeated) + [live]).reduce("", Self.join) }
    /// Las frases que ya terminaron: el texto siempre empieza con ellas.
    var closedText: String { phrases.dropLast(repeated).reduce("", Self.join) }

    /// `closes`: el reconocedor terminó esta frase; lo siguiente será otra. `isFinal`: no viene otra.
    mutating func receive(_ text: String, closes: Bool, isFinal: Bool = false, at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        // El iPhone escribe «entre una y dos» como «entre 1:02»: en el campo se ve lo que la persona dijo.
        let phrase = SaidPairs.apart(text.trimmingCharacters(in: .whitespacesAndNewlines), isTalking: true)
        if !phrase.isEmpty {
            if Self.startsOver(from: live, to: phrase) { close(at: now) }
            let isFirst = live.isEmpty
            live = phrase
            repeated = repeatedPhrases()
            if isFirst {
                if repeated == 0, !phrases.isEmpty { startsEmpty = true }
                // Lo que el reconocedor entrega otra vez llega apenas cierra o al final. Una cifra que
                // vuelve después de una pausa la dijo la persona: es parte de un teléfono.
                isSaidAgain = repeated > 0 && startsEmpty && !isFinal && now - closedAt >= 0.5
                    && phrases.suffix(repeated).flatMap(Self.words).allSatisfy(Self.isNumber)
            }
            if isSaidAgain { repeated = 0 }
        }
        if closes { close(at: now) }
    }

    mutating func close(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard !live.isEmpty else { return }
        phrases.removeLast(repeated)
        repeated = 0
        phrases.append(live)
        live = ""
        closedAt = now
    }

    /// El mismo tramo puede llegar otra vez, igual o ampliado.
    private func repeatedPhrases() -> Int {
        let words = Self.words(live)
        var earlier: [String] = []
        var repeated = 0
        for (index, phrase) in phrases.enumerated().reversed() {
            earlier = Self.words(phrase) + earlier
            if earlier.count > words.count { break }
            if words.starts(with: earlier) { repeated = phrases.count - index }
        }
        return repeated
    }

    /// Una corrección conserva casi toda la frase; una frase nueva parte con
    /// una o dos palabras. Resguardo por si no llega el aviso de cierre.
    private static func startsOver(from old: String, to new: String) -> Bool {
        let before = words(old), after = words(new)
        // Un tramo que parte con un signo («@», «,») todavía no trae palabras.
        guard before.count >= 4, after.count * 2 <= before.count, let first = after.first else { return false }
        // «El número es nueve ocho siete…» pasa a «El número es 987…», «nueve ocho
        // siete seis» a «9876» y «treinta y cinco mil pesos» a «$35.000». Un correo, igual:
        // «ana arroba gmail punto com» pasa a «ana@gmail.com».
        let figures = after.filter { ($0.contains(where: \.isNumber) || $0.contains("@")) && !before.contains($0) }
        // Un teléfono puede empezar con «más»: «más cinco seis nueve…» pasa a «+56 9…».
        let spoken = Array(before.first == "mas" ? before.dropFirst() : before[...])
        let sameStart = first == before[0]
            || first.contains("@") && first.hasPrefix(before[0])
            || figures.first == first && startsWithNumber(spoken)
        return figures.isEmpty || !sameStart
    }

    /// «treinta y cinco», «nueve ocho», «cien por ciento», «tres coma cinco». «Una por una» no.
    private static func startsWithNumber(_ spoken: [String]) -> Bool {
        guard spoken.count > 2, isNumber(spoken[0]) else { return false }
        return spoken[1] == "y" || isNumber(spoken[1]) || spoken[1] == "por" && spoken[2] == "ciento"
            || ["coma", "punto"].contains(spoken[1]) && isNumber(spoken[2])
    }

    private static func isNumber(_ word: String) -> Bool {
        // Lo que el formateador no lee solo: «ciento», «veintiún», «un millón», «doscientas».
        word.contains(where: \.isNumber) || ["ciento", "veintiun", "millon", "millones"].contains(word)
            || spelled.number(from: word.replacingOccurrences(of: "ientas", with: "ientos")) != nil
    }

    private static let spelled: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "es")
        formatter.numberStyle = .spellOut
        return formatter
    }()

    /// Una pausa se escribe como una coma, nunca como un punto: quien dicta se
    /// detiene a mitad de una idea («…al dentista | mañana a las 9») y un punto
    /// le diría al asistente que son dos cosas distintas.
    static func join(_ left: String, _ right: String) -> String {
        guard !left.isEmpty, !right.isEmpty else { return left + right }
        return left + glue(after: left) + continuing(left, with: right)
    }

    static func glue(after left: String) -> String {
        // Basta con el final: mirar todo lo dictado hacía más lenta cada palabra nueva.
        let open = words(String(left.suffix(40))).last.map(connectors.contains) ?? false
        let marked = left.last.map(".!?…,;:".contains) ?? false
        return open || marked ? " " : ", "
    }

    /// El reconocedor escribe con mayúscula cada comienzo. A mitad de una frase
    /// sobra, salvo en siglas y nombres propios evidentes («IVA», «Juan Pérez»).
    static func continuing(_ left: String, with phrase: String) -> String {
        let last = left.last { $0 == "\n" || !$0.isWhitespace }
        let parts = phrase.split(separator: " ", maxSplits: 2)
        // «Con Pedro» no es un nombre: empieza con una palabra que solo une.
        let isName = parts.count > 1 && parts[1].first?.isUppercase == true && !connectors.contains(parts[0].lowercased())
        guard let last, !".!?…¿¡\n".contains(last), !isName,
              let first = parts.first, first.dropFirst().allSatisfy({ !$0.isUppercase }) else { return phrase }
        return phrase.prefix(1).lowercased() + phrase.dropFirst()
    }

    private static let connectors: Set<String> = [
        "a", "al", "con", "como", "de", "del", "e", "el", "en", "entre", "hasta", "desde", "la", "las", "lo", "los",
        "mi", "mis", "ni", "o", "para", "pero", "por", "porque", "que", "sin", "su", "sus", "tipo", "tu", "u", "un",
        "una", "y",
    ]

    private static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: .punctuationCharacters) }.filter { !$0.isEmpty }
    }
}

/// Hasta dónde se puede dar por escrito lo que se oye. El iPhone corrige las
/// últimas palabras mientras escucha: una palabra queda firme cuando terminó su
/// frase o cuando lleva un momento igual, y ya no vuelve a estar en duda.
struct SettledWords {
    static let quiet: TimeInterval = 1
    private var seen: [(word: Substring, since: TimeInterval)] = []
    private var firm = 0

    /// Largo de lo firme en UTF-16. `closed` es el largo de las frases terminadas.
    mutating func length(in text: String, closed: Int, at now: TimeInterval, quiet: TimeInterval = Self.quiet) -> Int {
        let words = text.split(whereSeparator: \.isWhitespace)
        seen = words.enumerated().map { index, word in
            index < seen.count && seen[index].word == word ? (word, seen[index].since) : (word, now)
        }
        var count = 0, length = 0, end = 0, from = text.startIndex
        for (index, word) in words.enumerated() {
            end += text.utf16.distance(from: from, to: word.endIndex)
            from = word.endIndex
            guard index < firm || end <= closed || now - seen[index].since >= quiet else { break }
            count = index + 1
            length = end
        }
        firm = count
        return length
    }
}

/// Delivers the microphone's audio to whoever is listening, so recognition can
/// start over in the middle of a dictation without closing the microphone. The
/// engine appends from its own thread.
final class VoiceAudioFeed: @unchecked Sendable {
    private let lock = NSLock()
    private var listener: VoiceListener

    init(_ listener: VoiceListener) { self.listener = listener }

    func use(_ next: VoiceListener) { lock.withLock { listener = next } }
    func append(_ buffer: AVAudioPCMBuffer) { lock.withLock { listener }.append(buffer) }
    func end() { lock.withLock { listener }.end() }
}

/// The audio session and engine calls block their thread for tens to hundreds
/// of milliseconds. They run here on one serial queue, so the interface never
/// waits for the microphone and activation and release cannot reorder.
private enum VoiceAudioHardware {
    private static let queue = DispatchQueue(label: "me.usefocus.voice.audio", qos: .userInitiated)
    /// Engines recording right now. Read and written only on `queue`.
    private static var recording = 0

    static func open(feed: VoiceAudioFeed,
                     onSound: @escaping (VoiceSound) -> Void) async -> Result<AVAudioEngine, NovaLiveService.Microphone.Failure> {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: start(feed: feed, onSound: onSound)) }
        }
    }

    static func close(_ engine: AVAudioEngine, feed: VoiceAudioFeed?) {
        queue.async {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            // After the tap is gone no buffer can follow the end of audio.
            feed?.end()
            recording = max(0, recording - 1)
            releaseSessionIfIdle()
        }
    }

    private static func start(feed: VoiceAudioFeed,
                              onSound: @escaping (VoiceSound) -> Void) -> Result<AVAudioEngine, NovaLiveService.Microphone.Failure> {
        // `.measurement` y `.duckOthers` dan buena calidad sin matar otro
        // audio (la música baja, no se corta).
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            releaseSessionIfIdle()
            return .failure(.session)
        }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            releaseSessionIfIdle()
            return .failure(.noInput)
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            feed.append(buffer)
            onSound(VoiceSound(buffer))
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            releaseSessionIfIdle()
            return .failure(.engine)
        }
        recording += 1
        return .success(engine)
    }

    /// Gives the session back once nothing records, so other audio resumes.
    private static func releaseSessionIfIdle() {
        guard recording == 0 else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
