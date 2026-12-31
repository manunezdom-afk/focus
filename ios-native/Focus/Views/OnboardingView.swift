import SwiftUI

/// Bienvenida de Focus. Son pocas pantallas, se pueden saltar y muestran el
/// producto funcionando en lugar de describirlo:
///
/// 1. Cómo se llama la persona.
/// 2. Dices lo que tienes en mente y Focus lo ordena (ejemplo animado).
/// 3. Dónde queda cada cosa (las cuatro pestañas).
/// 4. Focus también escribe primero (una propuesta que se responde de un toque).
/// 5. Traer el calendario del iPhone, y si el asistente también lo usa.
/// 6. En qué ciudad vive, con el permiso de ubicación del iPhone y sin escribirla.
/// 7. Cómo empezar: con cuenta, que enciende la conversación, o sin ella.
///
/// Los ejemplos están marcados como tales y nunca se guardan. El nombre, el
/// calendario y la ciudad acompañan a la cuenta que se abra después. El resto de los
/// permisos del iPhone se pide en contexto, desde Hoy.
struct OnboardingView: View {
    enum Mode { case firstRun, replay }
    enum Page: Int, CaseIterable, Hashable { case name, capture, places, initiative, calendar, city, start }
    private enum CalendarStep { case ask, connected, denied }
    private enum CityStep: Hashable { case ask, found(String), denied, unavailable }

    @EnvironmentObject private var auth: AuthStore
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.openURL) private var openURL
    @AppStorage("focus.v1.hasSeenOnboarding") private var hasSeenOnboarding = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 34
    @State private var page: Page
    /// La página en la que ya se detuvo. El teclado y los botones cambian el alto de la
    /// pantalla: si eso pasaba con el dedo todavía puesto, un mismo gesto saltaba dos páginas.
    @State private var settled: Page
    @State private var name = ""
    @FocusState private var nameFocused: Bool
    @State private var calendarStep = CalendarStep.ask
    @State private var connectingCalendar = false
    @State private var cityStep = CityStep.ask
    @State private var searchingCity = false
    /// La página donde el iPhone acaba de contestar: ahí lo nuevo llega después de irse la pregunta.
    @State private var answeredOn: Page?
    @State private var isLeavingName = false

    private let mode: Mode
    /// Solo a quien llega por primera vez se le pregunta su nombre y su calendario.
    private let asks: Bool
    private let onSignIn: () -> Void
    private let onClose: () -> Void

    /// Primera entrada. Quien ya vio la bienvenida y vuelve sin sesión llega
    /// directo a elegir cómo empezar.
    init(onSignIn: @escaping () -> Void) {
        mode = .firstRun
        self.onSignIn = onSignIn
        onClose = {}
        asks = !UserDefaults.standard.bool(forKey: "focus.v1.hasSeenOnboarding")
        _page = State(initialValue: asks ? .name : .start)
        _settled = State(initialValue: asks ? .name : .start)
    }

    /// «Cómo funciona Focus», desde Ajustes: las mismas pantallas sin la
    /// elección de cuenta.
    init(replayOnClose onClose: @escaping () -> Void) {
        mode = .replay
        asks = false
        onSignIn = {}
        self.onClose = onClose
        _page = State(initialValue: .capture)
        _settled = State(initialValue: .capture)
    }

    private var pages: [Page] {
        asks ? Page.allCases : [.capture, .places, .initiative] + (mode == .replay ? [] : [.start])
    }

    var body: some View {
        GeometryReader { _ in
            // Sin contar el teclado: al cerrarse, la pantalla recién llegada cambiaba de tamaños.
            let compact = UIScreen.main.bounds.height < 700
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    topBar
                    TabView(selection: $page) {
                        ForEach(pages, id: \.self) { item in
                            VStack(spacing: 0) {
                                ScrollViewReader { reader in
                                    ScrollView {
                                        content(for: item, compact: compact)
                                            .frame(maxWidth: 520, alignment: .leading)
                                            .frame(maxWidth: .infinity)
                                            .padding(.horizontal, 24)
                                            .padding(.top, compact ? 6 : 18)
                                            .padding(.bottom, 20)
                                    }
                                    .scrollBounceBehavior(.basedOnSize)
                                    // Con la letra muy grande, en un iPhone chico, el teclado dejaba el campo debajo de los botones.
                                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in
                                        guard item == .name, nameFocused else { return }
                                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { reader.scrollTo(Page.name, anchor: .bottom) }
                                    }
                                }
                                // Cada página guarda el lugar de sus botones y todas miden lo mismo: si el alto cambia a mitad
                                // del deslizamiento, iOS lo corta y la página nueva aparece de golpe.
                                bottomBar(on: item).hidden().accessibilityHidden(true)
                            }
                            .tag(item)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
                bottomBar(on: settled)
            }
        }
        .background(FocusAmbientBackground())
        .onAppear {
            if mode == .firstRun { FocusTelemetry.record(.onboardingStarted) }
            guard asks else { return }
            name = PersonalGreeting.preferred(store.settings.preferredName) ?? ""
            if !store.systemEvents.isEmpty { calendarStep = .connected }
            if let city = store.aboutMe.home { cityStep = .found(city) }
        }
        .onChange(of: page) { _, _ in
            // Con el dedo puesto, iOS deja en espera el modo normal hasta que la página se detiene.
            RunLoop.main.perform(inModes: [.default]) {
                MainActor.assumeIsolated {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { settled = page }
                }
            }
        }
        .onChange(of: settled) { previous, current in
            if current != .name { nameFocused = false }
            // También se avanza deslizando: lo escrito vale igual, y lo que borró deja de valer.
            if previous == .name {
                afterSliding {
                    let given = PersonalGreeting.preferred(name)
                    if given != PersonalGreeting.preferred(store.settings.preferredName) { store.answerWelcome { $0.preferredName = given } }
                }
            }
            // Al volver a esa página, su respuesta ya está: no llega otra vez.
            if answeredOn != nil { afterSliding { answeredOn = nil } }
        }
    }

    // MARK: - Barra superior e inferior

    private var topBar: some View {
        HStack(spacing: 10) {
            FocusMark(size: 34)
            Text("Focus")
                .font(.title3.weight(.medium))
                .foregroundStyle(Theme.Colors.textPrimary)
            Spacer(minLength: 12)
            if mode == .replay {
                Button(action: onClose) { CloseMark() }.buttonStyle(.plain)
                    // El círculo termina donde terminan las tarjetas.
                    .padding(.trailing, -6)
                    .accessibilityLabel("Cerrar")
                    .accessibilityIdentifier("onboarding.close")
            } else {
                ZStack {
                    // Siempre ocupa su lugar: con la letra muy grande, al irse cambiaba el alto de la página.
                    Text("Saltar").focusTapTarget().hidden()
                    if ![.name, .calendar, .city, .start].contains(settled) {
                        Button { go(to: asks ? .calendar : .start) } label: { Text("Saltar").focusTapTarget() }
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .accessibilityHint("Pasa por alto la explicación")
                            .accessibilityIdentifier("onboarding.skip")
                            .transition(.opacity)
                    }
                }
                .font(.subheadline.weight(.medium))
            }
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .frame(minHeight: 56)
    }

    /// Lo que se puede contestar en una página.
    private struct Answer {
        let title: String, id: String
        var isReady = true
        let action: () -> Void
    }

    private func answers(on item: Page) -> (main: Answer, other: Answer?) {
        switch item {
        case .name:
            return (Answer(title: "Continuar", id: "onboarding.name.save", isReady: PersonalGreeting.preferred(name) != nil, action: saveName),
                    Answer(title: "Prefiero no decirlo", id: "onboarding.name.skip") {
                        name = ""
                        leaveName { store.answerWelcome { $0.preferredName = "" } }
                    })
        case .calendar: return calendarAnswers
        case .city: return cityAnswers
        case .start:
            return (Answer(title: "Crear cuenta o iniciar sesión", id: "onboarding.signIn") { finish(signingIn: true) },
                    Answer(title: "Empezar sin cuenta", id: "onboarding.start") { finish(signingIn: false) })
        default:
            let isLast = item == pages.last
            return (Answer(title: isLast ? "Entendido" : "Continuar", id: isLast ? "onboarding.done" : "onboarding.next") {
                if isLast { finishReplay() } else { advance() }
            }, nil)
        }
    }

    /// Los botones son siempre los mismos: al avanzar quedan en su lugar y solo cambian sus palabras. Cuando cada página
    /// traía los suyos, las letras de los dos se cruzaban.
    private func bottomBar(on item: Page) -> some View {
        let answers = answers(on: item), isName = item == .name
        return VStack(spacing: 14) {
            if pages.count > 1 { pageDots }
            VStack(spacing: isName ? 4 : 10) {
                Button(action: answers.main.action) { TurningText(answers.main.title) }
                    .buttonStyle(FocusPrimaryButtonStyle())
                    .disabled(!answers.main.isReady)
                    .accessibilityIdentifier(answers.main.id)
                    // Al subir para hacerle lugar al otro, pasa por delante de él.
                    .zIndex(1)
                if let other = answers.other {
                    Button(action: other.action) {
                        if isName {
                            Text(other.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary).focusTapTarget()
                        } else {
                            TurningText(other.title)
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(other.id)
                    // Se va de inmediato: el de arriba baja a su lugar.
                    .transition(.asymmetric(insertion: .page(), removal: .givesItsPlace))
                }
            }
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var pageDots: some View {
        HStack(spacing: 6) {
            ForEach(pages, id: \.self) { item in
                Capsule()
                    .fill(item == page ? Theme.Colors.focusAccent : Theme.Colors.border)
                    .frame(width: item == page ? 22 : 7, height: 7)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: page)
        // Sin esto suben y bajan a su propio ritmo, y los botones los tapan al moverse.
        .geometryGroup()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Paso \((pages.firstIndex(of: page) ?? 0) + 1) de \(pages.count)")
    }

    // MARK: - Su nombre

    private var nameField: some View {
        TextField("Tu nombre", text: $name)
            .font(.title2.weight(.medium))
            .textContentType(.givenName)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .submitLabel(.continue)
            .focused($nameFocused)
            .onSubmit(saveName)
            .padding(.horizontal, 18)
            .frame(minHeight: 60)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Theme.Colors.focusAccent.opacity(nameFocused ? 0.6 : 0.2), lineWidth: 1))
            .accessibilityLabel("Tu nombre")
            .accessibilityIdentifier("onboarding.name.field")
            .id(Page.name)
            .task {
                // Con la letra muy grande el teclado taparía la pregunta: primero se lee entera.
                guard !dynamicTypeSize.isAccessibilitySize else { return }
                // Después de que la pantalla termina de aparecer.
                try? await Task.sleep(for: .milliseconds(500))
                if page == .name, name.isEmpty, !isLeavingName { nameFocused = true }
            }
    }

    private func saveName() {
        // Lo escrito se guarda al pasar de página.
        if PersonalGreeting.preferred(name) != nil { leaveName() }
    }

    /// Primero baja el teclado y después pasa la página: mientras baja cambia el alto, y eso corta el deslizamiento.
    private func leaveName(answering answer: @escaping () -> Void = {}) {
        guard !isLeavingName else { return }
        guard nameFocused else {
            advance()
            return afterSliding(answer)
        }
        isLeavingName = true
        nameFocused = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            // Entremedio pudo pasar la página con el dedo.
            if settled == .name { advance() }
            afterSliding {
                isLeavingName = false
                answer()
            }
        }
    }

    // MARK: - Su calendario

    private var upcoming: [FocusEvent] {
        store.systemEvents.filter { ($0.endTime ?? $0.startTime) > Date() }.sorted { $0.startTime < $1.startTime }
    }

    @ViewBuilder private var calendarContent: some View {
        switch calendarStep {
        case .ask:
            heading("Trae tu calendario a Focus.",
                    "Tus reuniones y clases del iPhone aparecen junto a lo demás, sin volver a escribirlas.")
            VStack(alignment: .leading, spacing: 14) {
                fact("calendar", "Ves todo tu día en un solo lugar.")
                fact("video", "Entras a tus videollamadas con un toque.")
                fact("checkmark.shield", "Tu Calendario del iPhone no se modifica.")
            }
        case .connected:
            let events = upcoming
            heading(events.isEmpty ? "Listo. Tu calendario está conectado."
                        : events.count == 1 ? "Listo. Traje 1 evento." : "Listo. Traje \(events.count) eventos.",
                    events.isEmpty ? "Cuando agregues algo en tu iPhone, lo verás también en Focus." : "Esto es lo primero que viene.")
            if !events.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(events.prefix(3)) { event in
                        HStack(alignment: .top, spacing: 12) {
                            RoundedRectangle(cornerRadius: 2).fill(event.accentColor).frame(width: 3)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.title).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.Colors.textPrimary)
                                Text(event.startTime.formatted(.dateTime.weekday(.wide).day().hour().minute()))
                                    .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .accessibilityElement(children: .combine)
                    }
                }
                .focusSurface(radius: 20, padding: 8)
                .accessibilityIdentifier("onboarding.calendar.events")
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(CalendarUseQuestion.title)
                    .font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                Text(CalendarUseQuestion.detail)
                    .font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                Text(CalendarUseQuestion.footnote)
                    .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .denied:
            heading("Falta el permiso.",
                    "Para traer tus eventos, permite a Focus el acceso a Calendarios en los Ajustes del iPhone. También puedes hacerlo después, desde Hoy.")
        }
    }

    private var calendarAnswers: (main: Answer, other: Answer?) {
        switch calendarStep {
        case .ask:
            return (Answer(title: "Traer mi calendario", id: "onboarding.calendar.connect", isReady: !connectingCalendar, action: connectCalendar),
                    Answer(title: "Ahora no", id: "onboarding.calendar.skip") { go(to: .city) })
        case .connected:
            return (Answer(title: "Sí, que lo use", id: "onboarding.calendar.allow") { answerCalendarUse(true) },
                    Answer(title: "Solo mostrarlo", id: "onboarding.calendar.deny") { answerCalendarUse(false) })
        case .denied:
            return (Answer(title: "Abrir Ajustes del iPhone", id: "onboarding.calendar.settings", action: openSystemSettings),
                    Answer(title: "Seguir sin calendario", id: "onboarding.calendar.skip") { go(to: .city) })
        }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private func connectCalendar() {
        guard !connectingCalendar else { return }
        connectingCalendar = true
        Task { @MainActor in
            let connected = await store.connectSystemCalendar()
            if connected { store.answerWelcome { $0.showSystemCalendar = true } }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                answeredOn = .calendar
                calendarStep = connected ? .connected : .denied
            }
            connectingCalendar = false
        }
    }

    private func answerCalendarUse(_ allowed: Bool) {
        go(to: .city)
        afterSliding { store.answerWelcome { $0.assistantUsesCalendar = allowed } }
    }

    // MARK: - Su ciudad

    @ViewBuilder private var cityContent: some View {
        switch cityStep {
        case .ask:
            heading("Recomendaciones cerca de ti.",
                    "Si sabe en qué ciudad vives, Focus te propone lugares a los que sí puedes ir y tiene en cuenta los feriados de tu país.")
            VStack(alignment: .leading, spacing: 14) {
                fact("location", "El iPhone te pide permiso y Focus encuentra tu ciudad. No tienes que escribirla.")
                fact("checkmark.shield", "Guarda el nombre de la ciudad, no tu ubicación exacta.")
                fact("hand.tap", "La busca una sola vez, cuando tocas el botón.")
            }
        case .found(let city):
            heading("Vives en \(city.prefix { $0 != "," }).", "Focus la tendrá en cuenta cuando le pidas ideas. Puedes cambiarla en Ajustes › Lo que sabe de ti.")
        case .denied:
            heading("Falta el permiso.",
                    "Para encontrar tu ciudad, permite a Focus usar tu ubicación en los Ajustes del iPhone. También puedes decírsela después.")
        case .unavailable:
            heading("No encontré tu ciudad.", "Puede ser la señal. Prueba otra vez o díselo a Focus más adelante.")
        }
    }

    private var cityAnswers: (main: Answer, other: Answer?) {
        switch cityStep {
        case .ask, .unavailable:
            return (Answer(title: searchingCity ? "Buscando tu ciudad…" : cityStep == .ask ? "Usar mi ubicación" : "Probar otra vez",
                           id: "onboarding.city.use", isReady: !searchingCity, action: findCity),
                    Answer(title: "Ahora no", id: "onboarding.city.skip") { go(to: .start) })
        case .found:
            return (Answer(title: "Continuar", id: "onboarding.city.keep") { go(to: .start) },
                    // Puede estar de viaje.
                    Answer(title: "No vivo aquí", id: "onboarding.city.wrong") {
                        go(to: .start)
                        afterSliding {
                            try? NovaMemoryStore.shared.answer(.lugar, options: [], own: "")
                            cityStep = .ask
                        }
                    })
        case .denied:
            return (Answer(title: "Abrir Ajustes del iPhone", id: "onboarding.city.settings") {
                        cityStep = .ask
                        openSystemSettings()
                    },
                    Answer(title: "Seguir sin ubicación", id: "onboarding.city.skip") { go(to: .start) })
        }
    }

    private func findCity() {
        guard !searchingCity else { return }
        searchingCity = true
        Task { @MainActor in
            let answer = await HomeCity.shared.find()
            searchingCity = false
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                answeredOn = .city
                switch answer {
                case .found(let city):
                    let saved = (try? NovaMemoryStore.shared.answer(.lugar, options: [], own: city)) != nil
                    cityStep = saved ? .found(city) : .unavailable
                case .denied: cityStep = .denied
                case .unavailable: cityStep = .unavailable
                }
            }
        }
    }

    // MARK: - Navegación

    private func go(to target: Page) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { page = target; settled = target }
    }

    private func advance() {
        // Desde la página que muestra el botón: a mitad de una deslizada se saltaba una.
        guard let index = pages.firstIndex(of: settled), index + 1 < pages.count else { return }
        go(to: pages[index + 1])
    }

    /// Un cambio a mitad del deslizamiento lo corta, y la página nueva aparece de golpe: lo contestado se guarda después.
    private func afterSliding(_ work: @escaping () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            work()
        }
    }

    private func finish(signingIn: Bool) {
        FocusTelemetry.record(.onboardingCompleted)
        // La lista de primeros pasos acompaña solo a quien llega por primera vez.
        if !hasSeenOnboarding { FirstStepsStorage.activate() }
        hasSeenOnboarding = true
        if signingIn { onSignIn() } else { auth.enterDemo() }
    }

    private func finishReplay() {
        // Repetir la bienvenida vuelve a mostrar los pasos que falten.
        FirstStepsStorage.activate()
        onClose()
    }

    // MARK: - Pantallas

    @ViewBuilder private func content(for item: Page, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 18 : 24) {
            switch item {
            case .name:
                heading("Hola. ¿Cómo te llamas?",
                        "Así te saludará Focus en la app, en los widgets y en los avisos.", singleLine: true)
                nameField
            case .calendar:
                VStack(alignment: .leading, spacing: compact ? 18 : 24) { calendarContent }
                    .turnedPage(calendarStep, arrives: answeredOn == .calendar)
            case .city:
                VStack(alignment: .leading, spacing: compact ? 18 : 24) { cityContent }
                    .turnedPage(cityStep, arrives: answeredOn == .city)
            case .capture:
                heading("Di lo que tienes en mente.",
                        "Escríbelo o díctalo como te salga. Focus lo convierte en actividades y tareas.", singleLine: compact)
                OnboardingCaptureDemo(compact: compact)
            case .places:
                heading("Cada cosa en su lugar.",
                        "Lo que guardas se ordena solo. Siempre sabes dónde mirar.")
                places
            case .initiative:
                heading("Focus también te escribe.",
                        "Cuando ve un espacio libre o una actividad sin aviso, te lo propone. Tú decides con un toque.")
                OnboardingProposalDemo()
                VStack(alignment: .leading, spacing: 12) {
                    fact("checkmark.shield", "Nada cambia sin que lo confirmes.")
                    fact("bell", "Los avisos que aceptas llegan como notificación del iPhone.")
                    fact("slider.horizontal.3", "Puedes apagarlas cuando quieras en Ajustes › Cuándo te escribe.")
                }
            case .start:
                heading("¿Cómo quieres empezar?", "Puedes cambiar de opinión cuando quieras.", singleLine: true)
                startOptions
            }
        }
    }

    /// `singleLine`: el título se ajusta a una línea (salvo con letra muy
    /// grande), para dejar sitio a las dos opciones sin desplazarse o, en un
    /// iPhone SE, para que el teclado no corte el campo del nombre.
    private func heading(_ title: String, _ subtitle: String, singleLine: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: titleSize, weight: .medium))
                .tracking(-0.6)
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(singleLine && !dynamicTypeSize.isAccessibilitySize ? 1 : nil)
                .minimumScaleFactor(singleLine ? 0.6 : 1)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func fact(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.Colors.focusAccent)
                .iconColumn()
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var places: some View {
        VStack(alignment: .leading, spacing: 0) {
            place("Hoy", "Lo que viene ahora y lo importante. Aquí anotas algo rápido.") {
                Image(systemName: "sun.max")
            }
            FocusDivider.row(56)
            place("Tareas", "Lo que tienes que hacer, con fecha o sin ella.") {
                Image(systemName: "checklist")
            }
            FocusDivider.row(56)
            place("Agenda", "Tu semana. Cada tipo de actividad lleva su color.") {
                Image(systemName: "calendar")
            } extra: {
                HStack(spacing: 14) {
                    ForEach([EventSection.entrenamiento, .estudio, .personal, .descanso]) { section in
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 2).fill(section.color).frame(width: 3, height: 14)
                            Image(systemName: section.symbol)
                                .font(.caption2)
                                .foregroundStyle(section.color)
                        }
                    }
                }
                .padding(.top, 4)
                .accessibilityHidden(true)
            }
            FocusDivider.row(56)
            place("Focus", "Para planear y decidir: te arma el día o la semana y tú lo apruebas.") {
                Image("OrbitalMark").renderingMode(.template)
            }
        }
        .focusSurface(radius: 24, padding: 8)
    }

    private func place<Icon: View>(_ title: String, _ detail: String, @ViewBuilder icon: () -> Icon) -> some View {
        place(title, detail, icon: icon, extra: { EmptyView() })
    }

    private func place<Icon: View, Extra: View>(_ title: String, _ detail: String,
                                                @ViewBuilder icon: () -> Icon,
                                                @ViewBuilder extra: () -> Extra) -> some View {
        HStack(alignment: .top, spacing: 12) {
            icon()
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.Colors.focusAccent)
                .frame(width: 36, height: 36)
                .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                extra()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private var startOptions: some View {
        VStack(alignment: .leading, spacing: 12) {
            option(recommended: true, title: "Con tu cuenta",
                   points: ["Focus entiende lo que escribes o dictas.",
                            "Conversas con Focus sobre tu agenda.",
                            "Tu agenda te sigue a otros dispositivos."],
                   note: "Gratis. Entras con un código que llega a tu correo, sin contraseña.") {
                FocusOrbits(size: 26)
            }
            option(recommended: false, title: "Sin cuenta, en este iPhone",
                   points: ["Creas tareas y eventos a mano.",
                            "Recibes propuestas y avisos igual."],
                   note: "La conversación con Focus se enciende al crear tu cuenta. Lo que guardes aquí lo puedes añadir después.") {
                Image(systemName: "iphone")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            if hasSeenOnboarding {
                Button { go(to: .capture) } label: { Text("Ver cómo funciona Focus").focusTapTarget() }
                    .font(.subheadline.weight(.medium))
                    .accessibilityIdentifier("onboarding.tour")
            }
        }
    }

    private func option<Icon: View>(recommended: Bool, title: String, points: [String], note: String,
                                    @ViewBuilder icon: () -> Icon) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                icon()
                    .frame(width: 32, height: 32)
                    .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if recommended {
                    Text("Recomendado")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.Colors.focusAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.Colors.focusAccentSoft, in: Capsule())
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(points, id: \.self) { point in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(recommended ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                            .accessibilityHidden(true)
                        Text(point)
                            .font(.subheadline)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text(note)
                .font(.footnote)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous)
            .strokeBorder(recommended ? Theme.Colors.focusAccent.opacity(0.45) : Theme.Colors.border.opacity(0.65),
                          lineWidth: recommended ? 1.5 : 0.5))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Ejemplo: de una frase a la agenda

/// Hora de ejemplo con el formato del iPhone (12 o 24 horas).
func exampleClock(_ hour: Int, _ minute: Int = 0) -> String {
    let date = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    return date.formatted(.dateTime.hour().minute())
}

/// Una frase se escribe sola y aparece lo que Focus guardaría. Es un guion
/// fijo: no interpreta texto del usuario ni guarda nada.
private struct OnboardingCaptureDemo: View {
    struct Outcome: Identifiable, Equatable {
        let id: Int
        /// nil: un pendiente sin hora.
        let time: String?
        let section: EventSection?
        let title: String
        let detail: String
    }

    struct Example: Identifiable, Equatable {
        let id: Int
        let chip: String
        let phrase: String
        let outcomes: [Outcome]
    }

    private enum Stage { case typing, sorting, done }

    /// En un iPhone chico, que también se alcancen a ver los otros ejemplos.
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selected = 0
    @State private var typed = 0
    @State private var stage: Stage = .typing
    @State private var revealed = 0
    @State private var run = 0

    private let examples: [Example] = [
        Example(id: 0, chip: "Un partido",
                phrase: "Mañana juego fútbol a las 8 de la noche y antes tengo que comprar canilleras",
                outcomes: [
                    Outcome(id: 0, time: exampleClock(20), section: .entrenamiento, title: "Fútbol", detail: "Mañana"),
                    Outcome(id: 1, time: nil, section: nil, title: "Comprar canilleras", detail: "Mañana, antes del fútbol"),
                ]),
        Example(id: 1, chip: "Una entrega",
                phrase: "El viernes entrego el informe de economía",
                outcomes: [
                    Outcome(id: 0, time: nil, section: nil, title: "Entregar el informe de economía", detail: "Vence el viernes"),
                ]),
        Example(id: 2, chip: "Un aviso",
                phrase: "Acuérdame buscar a mi hermano a las 5 de la tarde",
                outcomes: [
                    Outcome(id: 0, time: exampleClock(17), section: .reminder, title: "Buscar a mi hermano",
                            detail: "Hoy. El iPhone te avisa a esa hora"),
                ]),
    ]

    private var example: Example { examples[selected] }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 14) {
            VStack(alignment: .leading, spacing: compact ? 10 : 14) {
                Text("EJEMPLO")
                    .font(.caption.weight(.semibold))
                    .tracking(1.2)
                    .foregroundStyle(Theme.Colors.focusAccent)
                // Los otros ejemplos, invisibles, reservan el alto del mayor:
                // al cambiar de ejemplo nada se mueve bajo el dedo.
                ZStack(alignment: .topLeading) {
                    ForEach(examples) { item in
                        demo(item, typed: item.phrase.count, stage: .done, revealed: item.outcomes.count).hidden()
                    }
                    demo(example, typed: typed, stage: stage, revealed: revealed)
                }
            }
            .focusSurface(radius: 24, padding: compact ? 14 : 18)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenExample)

            VStack(alignment: .leading, spacing: 8) {
                Text("Prueba con otro:")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
                let chips = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                chips {
                    ForEach(examples) { item in
                        Button {
                            selected = item.id
                            run += 1
                        } label: {
                            Text(item.chip)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(item.id == selected ? Theme.Colors.focusAccent : Theme.Colors.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .padding(.horizontal, 12)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(item.id == selected ? Theme.Colors.focusAccentSoft : Theme.Colors.surface.opacity(0.8),
                                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(item.id == selected ? Theme.Colors.focusAccent.opacity(0.4) : Theme.Colors.border.opacity(0.6),
                                                  lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Ejemplo: \(item.chip)")
                        .accessibilityAddTraits(item.id == selected ? .isSelected : [])
                        .accessibilityIdentifier("onboarding.example.\(item.id)")
                    }
                }
            }
        }
        .task(id: run) { await play() }
    }

    private func demo(_ item: Example, typed: Int, stage: Stage, revealed: Int) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            field(item, typed: typed, stage: stage)
            HStack(spacing: 8) {
                FocusOrbits(size: 20)
                TurningText(stage == .done ? "Focus lo dejó así:" : "Focus lo está ordenando…")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .opacity(stage == .typing ? 0 : 1)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(item.outcomes.enumerated()), id: \.element.id) { index, outcome in
                    row(outcome)
                        .opacity(index < revealed ? 1 : 0)
                        .offset(y: index < revealed ? 0 : 8)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// El texto completo reserva el alto, para que nada salte mientras se escribe.
    private func field(_ item: Example, typed: Int, stage: Stage) -> some View {
        let writing = stage == .typing && typed < item.phrase.count
        return HStack(alignment: .bottom, spacing: 8) {
            Text(item.phrase)
                .hidden()
                .overlay(alignment: .topLeading) {
                    Text(String(item.phrase.prefix(typed)))
                        .foregroundStyle(Theme.Colors.textPrimary)
                }
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "arrow.up")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(writing ? Theme.Colors.textSecondary : Color.white)
                .frame(width: 32, height: 32)
                .background(writing ? Theme.Colors.surface : Theme.Colors.actionFill, in: Circle())
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 10)
        .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func row(_ outcome: Outcome) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if let time = outcome.time {
                    Text(time)
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Image(systemName: "circle")
                        .font(.body)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .frame(width: 62, alignment: .leading)
            RoundedRectangle(cornerRadius: 2)
                .fill(outcome.section?.color ?? Theme.Colors.border)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if let section = outcome.section {
                        Image(systemName: section.symbol)
                            .font(.caption)
                            .foregroundStyle(section.color)
                    }
                    Text(outcome.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(outcome.time == nil ? "Tarea · \(outcome.detail)" : outcome.detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var spokenExample: String {
        let saved = example.outcomes.map { outcome in
            [outcome.title, outcome.time, outcome.detail].compactMap { $0 }.joined(separator: ", ")
        }.joined(separator: "; ")
        return "Ejemplo. Escribes: \(example.phrase). Focus guarda: \(saved)."
    }

    @MainActor
    private func play() async {
        let current = example
        guard !reduceMotion else {
            typed = current.phrase.count
            stage = .done
            revealed = current.outcomes.count
            return
        }
        typed = 0
        stage = .typing
        revealed = 0
        try? await Task.sleep(for: .milliseconds(450))
        for count in 1...current.phrase.count {
            guard !Task.isCancelled else { return }
            typed = count
            try? await Task.sleep(for: .milliseconds(26))
        }
        try? await Task.sleep(for: .milliseconds(380))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.2)) { stage = .sorting }
        try? await Task.sleep(for: .milliseconds(750))
        for count in 1...current.outcomes.count {
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                stage = .done
                revealed = count
            }
            try? await Task.sleep(for: .milliseconds(300))
        }
    }
}

// MARK: - Ejemplo: una propuesta de Focus

/// La misma tarjeta que aparece en Hoy cuando Focus toma la iniciativa, con
/// una propuesta de muestra que se puede aceptar o dejar pasar.
private struct OnboardingProposalDemo: View {
    private enum Answer { case accepted, dismissed }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var answer: Answer?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("EJEMPLO")
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(Theme.Colors.novaAccent)
            HStack(spacing: 8) {
                FocusOrbits(size: 24).accessibilityHidden(true)
                Text("Focus te propone")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.Colors.novaAccent)
            }
            // Mismas palabras y formato de hora que una propuesta real.
            Text("«Fútbol» es hoy a las 20:00. ¿Te aviso 30 minutos antes?".ownClock)
                .font(.subheadline)
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            // Botones y respuesta comparten el mismo espacio: al responder, la
            // tarjeta no cambia de alto.
            ZStack(alignment: .topLeading) {
                buttons.hidden()
                result(.accepted).hidden()
                Turning(answer) { if let answer { result(answer) } else { buttons } }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous)
            .strokeBorder(Theme.Colors.novaAccent.opacity(0.28), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button("Avisarme 30 min antes") { set(.accepted) }
                .buttonStyle(FocusPrimaryButtonStyle())
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
                .minimumScaleFactor(0.8)
                .accessibilityIdentifier("onboarding.proposal.accept")
            Button { set(.dismissed) } label: { Text("Ahora no").focusQuietPill(wide: dynamicTypeSize.isAccessibilitySize) }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.Colors.textSecondary)
                .accessibilityIdentifier("onboarding.proposal.dismiss")
        }
    }

    private func result(_ answer: Answer) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(answer == .accepted
                  ? "Listo. Te aviso a las 19:30, 30 minutos antes de «Fútbol».".ownClock
                  : "De acuerdo, lo dejo como está.",
                  systemImage: answer == .accepted ? "bell.badge" : "checkmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(answer == .accepted ? Theme.Colors.success : Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("onboarding.proposal.result")
            Button { set(nil) } label: { Text("Repetir el ejemplo").focusTapTarget() }
                .font(.footnote.weight(.medium))
                .accessibilityIdentifier("onboarding.proposal.reset")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func set(_ value: Answer?) {
        answer = value
        if value == .accepted { HapticManager.shared.success() }
    }
}
