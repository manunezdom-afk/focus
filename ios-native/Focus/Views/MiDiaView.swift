import SwiftUI
import UIKit
import UserNotifications

/// Lo que se ve de una fila de Hoy: ella y el aire que la separa de las otras. Cuando crece, lo nuevo se muestra a medida
/// que la fila se abre; si no, quedaba encima de lo que sigue mientras se corría.
private struct RowWindow: Shape {
    /// Mientras una línea se cierra, su fila ya mide lo que va a medir y la tarjeta todavía baja: sin esto se cortaba de golpe.
    var isFolding = false

    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: -40, dy: isFolding ? -900 : -10)) }
}

/// Hoy responde a una sola pregunta: qué tengo ahora. Primero va el día de la persona; lo que Focus ofrece o cuenta va debajo,
/// una cosa a la vez y en una línea que se abre al tocarla (`TodayOffer`).
struct MiDiaView: View {
    @ObservedObject private var look = FocusLook.shared
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var bar: CaptureBar
    @ObservedObject private var sessions = FocusSessionCenter.shared
    @State private var homeNow = NovaResponder.referenceNow
    @State private var captureFocused = false
    @State private var dictating = false
    @State private var captureFocusRequests = 0
    @State private var dictationRequests = 0
    @State private var photoRequests = 0
    @State private var showNewTask = false
    @State private var showQuestions = false
    @State private var showNewEvent = false
    @State private var editingTask: FocusTask?
    @State private var editingEvent: FocusEvent?
    /// Lo que se repite pregunta antes de borrarse: ¿ese día, o también los que siguen?
    @State private var deletingSeries: FocusEvent?
    /// Lo abierto desde lo que Focus ofrece.
    @State private var quiet = QuietDaySheets.Open()
    /// Lo que hay para ofrecer; nulo hasta la primera vez que se averigua.
    @State private var board: TodayBoard?
    /// Las líneas que la persona abrió o cerró. Al otro día parten de nuevo.
    @State private var folds: [String: Bool] = [:]
    @State private var isFolding = false
    /// Cuántas veces se abrió o cerró una línea.
    @State private var foldTurns = 0
    /// Lo que la persona abrió con un toque, para que se vea entero.
    @State private var openedID: String?
    /// Lo que la persona dice con un toque: sale por la barra, sin tocar lo que tenga escrito.
    @State private var quickSend: String?
    /// El espacio que sobra entre lo último de Hoy y la barra de escribir.
    @State private var spareRoom: CGFloat = 0
    @State private var edges = HomeEdges()
    /// Desde que el teclado empieza a subir hasta que terminó de bajar.
    @State private var keyboardIsAround = false
    /// Lo escrito antes de tocar un ejemplo: el ejemplo lo reemplaza, pero se puede recuperar.
    @State private var replacedDraft: (text: String, example: String)?
    @AppStorage(FirstStepsStorage.activeKey) private var firstStepsActive = false
    @AppStorage(FirstStepsStorage.hiddenKey) private var firstStepsHidden = false
    @AppStorage(FirstStepsStorage.tourKey) private var tourSeen = false
    @AppStorage(LateDayStart.closedKey) private var lateDayClosedOn = 0.0
    /// nil hasta leer el permiso: la lista no aparece con un dato a medias.
    @State private var notificationStatus: UNAuthorizationStatus?

    private var dateLabel: String {
        let value = homeNow.formatted(.dateTime.weekday(.wide).day().month(.wide))
        return value.prefix(1).uppercased() + value.dropFirst()
    }

    /// De vacaciones, las tareas esperan en su pestaña.
    private var mode: FocusMode? { store.mode(on: homeNow) }

    private var priorityPlan: HomePriorityPlan {
        HomePriorityPlanner.makePlan(
            tasks: mode?.hidesTasks == true ? [] : store.tasks,
            events: store.events + store.systemEvents, placed: store.placedToday(now: homeNow),
            suggestions: store.settings.smartSuggestionsEnabled && mode == nil ? store.pendingSuggestions : [], now: homeNow
        )
    }

    /// El rato de una sesión de foco se ve en su tarjeta: no se repite abajo.
    private var dayEvents: [FocusEvent] {
        let session = store.focusSession?.eventID
        return HomePriorityPlanner.agenda(store.eventsFor(date: homeNow), now: homeNow).filter { $0.id != session }
    }

    private static let top = "today.top"

    private var draft: String {
        get { bar.text }
        nonmutating set { bar.text = newValue }
    }

    private func use(example: String) {
        let written = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if written.isEmpty { replacedDraft = nil }
        else if !FocusExamples.prompts.contains(written) { replacedDraft = (draft, example) }
        else { replacedDraft?.example = example }
        // Con el teclado abierto, el campo no muestra un texto que la persona no escribió: se
        // enviaba uno distinto del que se veía.
        UIApplication.closeKeyboard()
        draft = example
    }

    private var agendaLeads: Bool {
        !dayEvents.isEmpty && !priorityPlan.items.contains { $0.tone == .urgent || $0.tone == .now }
            && (priorityPlan.items.isEmpty || dayEvents[0].startTime.timeIntervalSince(homeNow) <= 90 * 60)
    }

    /// Lo que la persona pidió recién: va arriba. Pasado un rato, la respuesta baja al lugar de lo que Focus ofrece.
    private var feedbackNeedsAttention: Bool { waitsForAnswer || (store.homeReply != nil && store.homeReplyPhase == .fresh) }

    private var hasFeedback: Bool { waitsForAnswer || store.homeReply != nil }

    /// La tarjeta de lo que iba a pedir ya ofrece entrar.
    private var asksToSignInAgain: Bool {
        store.sessionEnded && !captureFocused && store.novaAccountGateText == nil && store.localSaveError == nil
    }

    /// Lo que anotó antes de entrar a su cuenta. Va arriba: si no se le dice, parece que se perdió.
    private var offersGuestData: Bool { store.guestOffer > 0 && !feedbackNeedsAttention && !store.sessionEnded }

    private var quietDay: Bool { priorityPlan.items.isEmpty && dayEvents.isEmpty }

    /// Nada en la agenda, y se sabe: ya se leyó la cuenta y no falta un permiso. Se dice primero, y debajo va
    /// lo importante y con qué aprovechar el día.
    private var isFree: Bool { dayEvents.isEmpty && !dayCouldNotLoad && !isUpdatingDay && !calendarNeedsPermission }

    /// Hoy tuvo algo y ya pasó.
    private var agendaIsOver: Bool {
        store.eventsFor(date: homeNow).contains { $0.status != .cancelled }
    }

    private var firstSteps: FirstSteps {
        FirstSteps(
            hasSavedSomething: !store.tasks.isEmpty || !store.events.isEmpty,
            calendarConnected: store.showsPhoneCalendar,
            remindersReady: store.settings.remindersEnabled
                && [.authorized, .provisional, .ephemeral].contains(notificationStatus ?? .notDetermined),
            hasAccount: store.syncCredentials != nil || Self.previewsAccountSteps,
            asksName: PersonalGreeting.firstName(store.accountFullName) == nil,
            nameAnswered: store.settings.preferredName != nil,
            topicsAnswered: store.settings.novaMemoryEnabled ? store.aboutMe.answered : nil,
            tourSeen: tourSeen
        )
    }

    #if DEBUG
    /// Solo presentación en pruebas de interfaz: ver la lista como alguien con cuenta.
    private static let previewsAccountSteps = CommandLine.arguments.contains("--ui-testing")
        && CommandLine.arguments.contains("--first-steps=account")
    #else
    private static let previewsAccountSteps = false
    #endif

    /// Solo para quien terminó la bienvenida en esta versión y no la ocultó.
    private var showsFirstSteps: Bool {
        firstStepsActive && !firstStepsHidden && notificationStatus != nil
    }

    private static let stepsID = TodayOffer.firstSteps.rawValue

    /// En un día sin nada llegan abiertos, y así siguen mientras la persona guarda lo primero.
    private var stepsAreOpen: Bool { folds[Self.stepsID] ?? quietDay }

    /// Sin cuenta, «Crear tarea» y «Crear evento» están en el primer paso: el día vacío no los repite.
    private var firstStepsOfferCreation: Bool { showsFirstSteps && stepsAreOpen && !firstSteps.isDone(.capture) }

    private var calendarNeedsPermission: Bool {
        store.settings.systemCalendarOn && !store.canReadCalendar
    }

    /// En un iPhone que ya tiene cosas de la cuenta no hace falta esperar: lo
    /// guardado es el día. En uno nuevo, un corte de segundos sigue siendo «actualizando».
    private var isUpdatingDay: Bool {
        guard !store.hasAccountDay, !store.sessionEnded else { return false }
        if case .error = store.syncState { return store.retryAttempt < 3 }
        return store.syncState == .syncing || store.syncState == .loggedOut
    }

    /// Con la sesión cerrada ya no se vuelve a intentar: «Actualizando tu día» giraba para siempre.
    private var dayWaitsForSignIn: Bool { store.sessionEnded && !store.hasAccountDay }

    /// Un día vacío no puede afirmarse en un iPhone que nunca leyó la cuenta ni
    /// tiene nada de ella, si ya falló varias veces seguidas.
    private var dayCouldNotLoad: Bool {
        if dayWaitsForSignIn { return true }
        if case .error = store.syncState { return !store.hasAccountDay && store.retryAttempt >= 3 }
        return false
    }

    /// El aviso de Hoy no alarma por un corte de segundos: aparece solo si
    /// hay cambios sin subir y la sincronización ya falló varias veces
    /// seguidas (los reintentos siguen solos). El detalle vive en Ajustes.
    private var showsPendingSyncNotice: Bool {
        if case .error = store.syncState { return store.pendingSyncCount > 0 && store.retryAttempt >= 3 }
        return false
    }

    private var dayStatusTitle: String {
        if dayWaitsForSignIn { return "Tu día está en tu cuenta" }
        if dayCouldNotLoad { return "No se pudo actualizar tu día" }
        return isUpdatingDay ? "Actualizando tu día" : "Falta acceso a tu calendario"
    }

    private var dayStatusDetail: String {
        if dayWaitsForSignIn { return "Al entrar otra vez, aparece aquí." }
        if dayCouldNotLoad, case .error(let message) = store.syncState { return message }
        return isUpdatingDay ? "Tus actividades aparecerán aquí al terminar." : "Revisa el acceso al calendario del iPhone en Ajustes."
    }

    // MARK: Lo que Focus ofrece

    private var today: TodayBoard { board ?? makeBoard() }

    private func makeBoard() -> TodayBoard {
        TodayBoard(store, isFree: isFree, listed: Set(priorityPlan.items.compactMap(\.taskID)), now: homeNow)
    }

    /// Lo único que Focus pone en Hoy sin que se lo pidan, o nada si la persona espera una respuesta o la está leyendo. Los
    /// primeros pasos se quedan: así ve que el que acaba de dar quedó hecho.
    private var offer: TodayOffer? {
        // Todavía no se sabe si le tocan los primeros pasos: no se muestra otra cosa por un instante.
        if firstStepsActive, !firstStepsHidden, notificationStatus == nil { return nil }
        if hasFeedback || offersGuestData { return showsFirstSteps ? .firstSteps : nil }
        let today = today
        return TodayOffer.next(stepsLead: stepsAreOpen) { offer in
            switch offer {
            case .lateDay: return today.looksLate && store.focusSession == nil && !Calendar.current.isDate(Date(timeIntervalSinceReferenceDate: lateDayClosedOn), inSameDayAs: homeNow)
            case .clash: return today.clash != nil
            case .plan: return today.plan != nil
            case .note: return store.noteForToday(now: homeNow) != nil
            case .decision: return today.choice != nil
            case .firstSteps: return showsFirstSteps
            case .mode: return today.mode != nil
            case .calendarUse: return store.asksAboutCalendarUse && !store.sessionEnded
            case .dayNotes: return store.offersDayNotes && !showsFirstSteps && !store.sessionEnded
            case .idea: return priorityPlan.recommendation != nil
            }
        }
    }

    /// Lo que distingue a una de otra del mismo tipo: un mensaje nuevo no hereda que el anterior quedó abierto.
    private func id(of offer: TodayOffer) -> String {
        switch offer {
        case .note: return store.noteForToday(now: homeNow)?.id.uuidString ?? offer.rawValue
        case .decision: return today.choice?.id ?? offer.rawValue
        case .clash: return today.clash?.id ?? offer.rawValue
        case .mode: return today.mode?.id ?? offer.rawValue
        default: return offer.rawValue
        }
    }

    private func fold(_ id: String, isOpen byItself: Bool = false) -> Fold {
        let isOpen = folds[id] ?? byItself
        return Fold(isOpen: isOpen) {
            withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.92)) {
                folds[id] = !isOpen
                // En el mismo cambio: aparte y sin movimiento, la fila saltaba de cerrada a abierta.
                isFolding = true
                foldTurns += 1
                openedID = isOpen ? nil : id
            }
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                isFolding = false
            }
        }
    }

    private func wasOpened(_ offer: TodayOffer?) -> Bool { offer.map { id(of: $0) == openedID } ?? false }

    /// En un día sin nada va abierta: hay lugar. Con cosas en el día, en una línea.
    private func offerRow(_ offer: TodayOffer?) -> some View {
        steadyRow(offer != nil) {
            ZStack(alignment: .topLeading) {
                if offer == .firstSteps {
                    FirstStepsCard(steps: firstSteps, notificationStatus: $notificationStatus, onExample: use, onKnow: { showQuestions = true },
                                   onTour: nav.openTour, onHide: { firstStepsHidden = true }, fold: fold(Self.stepsID, isOpen: quietDay)) {
                        emptyDayActions(fill: Theme.Colors.surfaceHigh)
                    }
                    .transition(.givesItsPlace)
                } else if let offer {
                    let id = id(of: offer), isCard = quietDay && isFree && [.decision, .plan].contains(offer)
                    TodayOfferView(offer: offer, board: today, idea: priorityPlan.recommendation, fold: isCard ? nil : fold(id, isOpen: quietDay && offer == .idea), now: homeNow,
                                   onMove: { quiet.choice = $0 }, onResolve: resolve, onSettle: settle, onSay: { store.markDayNotesRead(); quickSend = $0 })
                        .id(isCard ? id : id + ".line")
                        .transition(.givesItsPlace)
                }
            }
        }
    }

    private func resolve(_ choice: FocusDeskView.Choice, accepting: Bool) { answer { store.decide(choice.initiative, accepting: accepting, now: homeNow) } }

    private func settle(_ plan: DayPlan, accepting: Bool) { answer { store.settleDayPlan(plan, accepting: accepting) } }

    private func answer(_ act: () -> Bool) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88)) {
            if !act() { toast.show(.warning("Eso ya cambió. Te dejo lo que hay ahora.")) }
            board = makeBoard()
        }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { viewport in
            let offer = offer, allDay = store.allDay(on: homeNow)
            ScrollViewReader { proxy in
            List {
                Apart {
                Group {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(PersonalGreeting.text(name: store.personName, at: homeNow))
                            .focusScreenTitle()
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("today.greeting")
                        Text(dateLabel)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .accessibilityIdentifier("today.date")
                        if !allDay.isEmpty {
                            // Se ve como una línea de texto y se toca con holgura.
                            Button { nav.openCalendar(on: homeNow) } label: { AllDayLine(events: allDay, isShort: true).contentShape(Rectangle().inset(by: -10)) }
                                .buttonStyle(.borderless)
                                .accessibilityHint("Abre la agenda de hoy")
                                .accessibilityIdentifier("today.allDay")
                        }
                        if let mode { ModeChip(mode: mode, surface: "today") { nav.openModes(mode) }.padding(.top, 4) }
                        #if DEBUG
                        HilanteQABadge()
                        #endif
                    }
                    .padding(.top, 4)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { edges.top = $0; measure(viewport.size.height) }
                    .id(Self.top)

                    if let session = store.focusSession, !captureFocused { SessionCard(session: session) { nav.openSession() } }
                    if asksToSignInAgain { SessionEndedCard(hasThings: store.hasAccountDay) }
                    else if !quietDay || isFree || hasFeedback || captureFocused { syncNotice }
                    if feedbackNeedsAttention { NovaFeedbackView(showLatestReply: true) }
                    if offersGuestData { GuestDataOffer(count: store.guestOffer) }
                    birthdayCards
                    // El día no se pudo leer todavía.
                    if quietDay && !isFree && !captureFocused && !hasFeedback {
                        quietPresence(height: viewport.size.height, compact: showsFirstSteps || !birthdays.isEmpty)
                    }

                    steadyRow(isFree) { QuietDayHeading(isOver: agendaIsOver, hasPriorities: !priorityPlan.items.isEmpty, isGuided: showsFirstSteps, now: homeNow) }
                    if agendaLeads {
                        nextActivitySection
                    }
                    steadyRow(!priorityPlan.items.isEmpty) { importantSection }
                    if !agendaLeads && !dayEvents.isEmpty { nextActivitySection }
                    offerRow(offer?.changesTheDay == true ? offer : nil)
                        .modifier(StaysInSight(id: "today.offer.day", isOpened: offer?.changesTheDay == true && wasOpened(offer), edges: edges, proxy: proxy))
                    if dayEvents.count > 1 { laterActivitiesSection }
                    // Quien puede pedírselo a Focus no los necesita: lo escribe en la barra o toca «+».
                    steadyRow(isFree && quietDay && !store.canAskFocus && !firstStepsOfferCreation) {
                        EvenButtons { emptyDayActions(fill: Theme.Colors.surface.opacity(0.85)) }
                    }
                    if !feedbackNeedsAttention && hasFeedback { NovaFeedbackView(showLatestReply: true) }
                    offerRow(offer?.changesTheDay == true ? nil : offer)
                        .modifier(StaysInSight(id: "today.offer", isOpened: offer?.changesTheDay == false && wasOpened(offer), edges: edges, proxy: proxy))
                    // La lista solo mueve sus filas de a poco cuando entra o sale una: si no, al abrir o cerrar una línea, lo de
                    // abajo saltaba a su lugar y quedaba encima.
                    Color.clear.frame(height: 1).listRowInsets(EdgeInsets()).accessibilityHidden(true).id("folds.\(foldTurns)")
                    if isFree {
                        Color.clear.frame(height: 1)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { edges.end = $0; measure(viewport.size.height) }
                            // Al ir a otra pestaña esta fila también se va, y al volver no mide otra vez si nada se movió:
                            // por eso se cuenta si está, y lo medido se guarda.
                            .onAppear { edges.ends += 1; measure(viewport.size.height) }
                            .onDisappear { edges.ends = max(0, edges.ends - 1); measure(viewport.size.height) }
                            .listRowInsets(EdgeInsets())
                            .accessibilityHidden(true)
                    }
                }
                // En una lista de iOS, un botón sin estilo propio responde al tocar cualquier
                // parte de su fila (y si hay varios, todos a la vez): tocar la hora de un
                // recordatorio lo completaba y tocar una propuesta la descartaba.
                .buttonStyle(.borderless)
                .labelStyle(WholeLabel(isClose: true))
                // La lista le propone un alto a cada fila, y una tarjeta lo reparte entre lo que tiene adentro: a un nombre
                // largo de «Lo importante» le podía faltar, y perdía su último renglón. Así cada fila mide lo suyo.
                .fixedSize(horizontal: false, vertical: true)
                // Al cambiar de alto, iOS centra lo nuevo en el alto que tenía la fila y después lo acomoda: la espera,
                // más baja que la respuesta anterior, aparecía encima de lo que sigue, y la respuesta, más alta, encima
                // de la fecha. Anclado arriba (`minHeight` 0 también cuando no cabe), aparece en su lugar. Con el ancho, lo mismo que
                // `fillsWidth`: ninguna fila pide un píxel más del que la lista le da.
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                .clipShape(RowWindow(isFolding: isFolding))
                .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                }
            }
            #if DEBUG
            .onAppear {
                HilantePresentationFixture.install(in: store)
                // Solo la hora fija de las pruebas. Con la de verdad, en iOS 18 esto no terminaba nunca:
                // cambiar la hora redibuja la lista, que vuelve a aparecer y la cambia otra vez.
                if NovaResponder.testReferenceDate != nil { homeNow = NovaResponder.referenceNow }
            }
            #endif
            .onReturn { homeNow = NovaResponder.referenceNow }
            .startsNewDays(at: Self.top, in: proxy)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    homeNow = NovaResponder.referenceNow
                    store.refreshHilanteInitiativesIfAutomatic()
                    // Sin retirar: quien acaba de dar el último permiso vuelve
                    // de la alerta del sistema y debe ver la lista completa.
                    Task { await refreshFirstSteps(retiringIfComplete: false) }
                }
            }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
                homeNow = NovaResponder.referenceNow
                if scenePhase == .active { store.refreshHilanteInitiativesIfAutomatic() }
            }
            .task { store.refreshHilanteInitiativesIfAutomatic() }
            .modifier(ConnectedProposals())
            .onChange(of: isCovered) { _, covered in if covered { nav.startedSomething() } else { startWhatWasAsked() } }
            .onChange(of: [nav.pendingDictation, nav.pendingPhoto], initial: true) { _, _ in startWhatWasAsked() }
            .onChange(of: nav.pendingCaptureFocus, initial: true) { _, wanted in
                guard wanted else { return }
                nav.pendingCaptureFocus = false
                captureFocusRequests += 1
            }
            .task(id: firstStepsActive && !firstStepsHidden) { await refreshFirstSteps(retiringIfComplete: true) }
            .modifier(KeepsTodayBoard(board: $board, now: homeNow, isFree: isFree, make: makeBoard))
            .modifier(KeepsFolds(folds: $folds, arrivesOpen: showsFirstSteps && quietDay ? Self.stepsID : nil, day: Calendar.current.startOfDay(for: homeNow)))
            .listStyle(.plain)
            // Cada fila mide lo suyo. Con el alto mínimo de iOS, las que solo miran o miden ocupaban lugar sin mostrar nada.
            .environment(\.defaultMinListRowHeight, 0)
            .scrollContentBackground(.hidden)
            .modifier(DayMotion(events: dayEvents.map(\.id), isQuiet: quietDay, isFree: isFree, hasFeedback: hasFeedback, offer: offer.map(id(of:)), session: store.focusSession?.id))
            .background(alignment: .bottom) {
                if isFree, !keyboardIsAround, spareRoom >= QuietHorizon.least {
                    QuietHorizon(now: homeNow, past: QuietDay.past(store.eventsFor(date: homeNow), now: homeNow))
                        .frame(height: min(spareRoom, QuietHorizon.most)).transition(.page())
                }
            }
            .background { FocusAmbientBackground(intensity: 0.85) }
            .onChange(of: viewport.size.height) { _, height in measure(height) }
            // Lo que llegó mientras miraba otra pestaña pudo alargar la lista.
            .task(id: nav.selectedTab) {
                guard nav.selectedTab == .miDia, (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
                measure(viewport.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Hoy")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(HomeBarBackground())
            .toolbar {
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 8) {
                        FocusMark(size: 28)
                        Text("Focus").font(.headline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    }.accessibilityElement(children: .combine)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { nav.openSettings() } label: { Image(systemName: "gearshape").foregroundStyle(Theme.Colors.textSecondary) }
                        .accessibilityLabel("Ajustes").accessibilityIdentifier("today.settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Nueva tarea", systemImage: "checkmark.circle") { showNewTask = true }
                        Button("Nuevo evento", systemImage: "calendar.badge.plus") { showNewEvent = true }
                        Button(store.focusSession == nil ? "Sesión de foco" : "Ver tu sesión de foco", systemImage: "timer") { nav.openSession() }
                        Button("Armar mi día", systemImage: "calendar.day.timeline.left") { nav.openDayPlan() }
                        if LateDay.isUseful(events: store.events, now: homeNow) { Button("Se me atrasó todo", systemImage: "clock.arrow.circlepath") { nav.openLateDay() } }
                        Divider()
                        Button(store.mode == nil ? "Vacaciones, pruebas o calma" : "Cambiar de modo", systemImage: store.mode?.kind.symbol ?? "beach.umbrella") { nav.openModes(store.mode) }
                    } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Crear").accessibilityIdentifier("today.new")
                }
            }
            // Antes que la barra: si no, también la heredaban las ideas que se deslizan sobre ella.
            .refreshable { await refresh() }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if store.canUndo {
                        LastChangeBanner(surface: "today").transition(.page())
                    } else if !choices.isEmpty {
                        AnswerChoices(choices: choices) { quickSend = $0 }.padding(.horizontal, -20).transition(.page())
                    } else if offersStarters {
                        FocusStartersView(style: .chips, onlyKnow: !store.canAskFocus,
                                          first: store.canAskFocus ? QuietDay.outing(city: store.aboutMe.city, now: homeNow) : nil,
                                          isToday: true, onPick: pick)
                            .padding(.horizontal, -20)
                            .transition(.page())
                    }
                    if let replaced = replacedDraft, draft == replaced.example {
                        UndoBanner(text: "Cambié tu texto por el ejemplo.", action: "Recuperar", identifier: "today.recoverDraft") {
                            UIApplication.closeKeyboard()
                            draft = replaced.text
                            replacedDraft = nil
                        }
                    }
                    NovaCaptureField(text: $bar.text, identifier: "capture", placeholder: "Anota o dicta algo",
                                     restoresCarriedDraft: true, focusRequests: captureFocusRequests, dictationRequests: dictationRequests, photoRequests: photoRequests,
                                     onFocusChange: captureFocusChanged,
                                     onDictationChange: { dictating = $0; if $0 { nav.startedSomething() } }, isCovered: isCovered,
                                     isInCharge: nav.barTab == .miDia, quickSend: $quickSend) {
                        bar.askedFrom = .miDia
                        // La respuesta aparece arriba: con la lista desplazada, enviar parecía no hacer nada.
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) { proxy.scrollTo(Self.top, anchor: .top) }
                    }
                        .id("today.capture")
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: offersStarters)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: choices)
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { edges.bar = $0; measure(viewport.size.height) }
                .focusBottomFade()
            }
            .sheet(isPresented: $showQuestions) { KnowMeView() }
            .modifier(QuietDaySheets(open: $quiet))
            .sheet(isPresented: $showNewTask) {
                NuevaTareaSheet { saveTask($0) }
            }
            .sheet(isPresented: $showNewEvent) {
                NuevoEventoSheet(initialDate: Date()) { saveEvent($0, $1) }
            }
            .sheet(item: $editingTask) { task in
                NuevaTareaSheet(editing: task) { saveTask($0, editing: true) }
            }
            .sheet(item: $editingEvent) { event in
                NuevoEventoSheet(editing: event, rule: store.repeatRule(of: event)) { saveEvent($0, $1, editing: true) }
            }
            }
            }
            .arrivesInPlace()
            .redrawn(for: look)
        }
    }

    /// La rueda se ve un momento aunque no haya nada que traer: si terminaba al instante, en iOS 17 seguía girando escondida.
    private func refresh() async {
        async let pause: Void? = try? Task.sleep(for: .milliseconds(700))
        await store.fetchRemoteAndMerge()
        store.refreshSystemEvents()
        _ = await pause
    }

    private func captureFocusChanged(_ focused: Bool) {
        captureFocused = focused
        if focused {
            keyboardIsAround = true
            nav.startedSomething()
        } else {
            Task {
                // El camino del sol espera a que baje el teclado: antes volvía de inmediato y cruzaba por detrás de la lista.
                try? await Task.sleep(for: .milliseconds(350))
                guard !captureFocused else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { keyboardIsAround = false }
            }
        }
    }

    /// Mide cuánto sobra abajo. Espera a que lleguen todas las medidas: al deslizar, lo primero y lo último de la
    /// lista avisan por separado. Con el teclado abierto no hay nada que medir.
    private func measure(_ height: CGFloat) {
        edges.height = height
        guard !edges.isWaiting else { return }
        edges.isWaiting = true
        DispatchQueue.main.async {
            edges.isWaiting = false
            // En otra pestaña tampoco: el camino queda como estaba y al volver sigue ahí.
            guard !captureFocused, nav.selectedTab == .miDia else { return }
            // Los 10 puntos de aire que cada fila lleva arriba. Si el final de la lista quedó más abajo, no sobra nada.
            let room = edges.ends > 0 ? edges.height - edges.bar - (edges.end - edges.top + 14) : 0
            let rounded = max(0, (room / 4).rounded(.down) * 4)
            guard rounded != spareRoom else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { spareRoom = rounded }
        }
    }

    /// Dictar o agendar desde una foto, pedido desde fuera. Con algo abierto encima espera a que se cierre.
    private func startWhatWasAsked() {
        guard !isCovered else { return }
        if nav.pendingDictation {
            nav.pendingDictation = false
            dictationRequests += 1
        }
        if nav.pendingPhoto {
            nav.pendingPhoto = false
            photoRequests += 1
        }
    }

    private var isCovered: Bool {
        nav.showSettings || nav.showNews || nav.modeSheet != nil || nav.sessionDraft != nil || nav.lateDay != nil || nav.dayPlan != nil || nav.help != nil || showQuestions || showNewTask || showNewEvent || editingTask != nil || editingEvent != nil || quiet.isOpen
    }

    /// Algo de la conversación espera respuesta arriba: una sola decisión a la vez.
    private var waitsForAnswer: Bool {
        store.isNovaTyping || store.novaPendingProposal != nil || store.novaErrorMessage != nil || store.novaAccountGateText != nil
    }

    /// Las respuestas de la pregunta que se está viendo arriba.
    private var choices: [String] { store.homeReply != nil && !captureFocused && !dictating && draft.isEmpty ? store.askedChoices : [] }

    /// Con el día libre y sin otra cosa que ofrecer, lo que se le puede pedir va sobre la barra, y deja su lugar apenas se hace
    /// otra cosa.
    private var offersStarters: Bool {
        isFree && !store.sessionEnded && !captureFocused && !dictating && !hasFeedback && !offersGuestData && draft.isEmpty
            && !(firstStepsActive && !firstStepsHidden) && store.focusSession.map { $0.endedAt == nil } != true && offer == nil
    }

    /// Una fila que sigue ahí aunque no tenga qué mostrar. Lo que pierde su fila, la lista lo desvanece a su ritmo, y lo que
    /// llega a ese lugar aparecía encima: una respuesta, o lo de un día vacío al completar lo último.
    private func steadyRow<Content: View>(_ isFull: Bool, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            if isFull { content().padding(.vertical, 10).transition(.givesItsPlace) }
        }
        // Un punto de alto y todo el ancho también vacía: sin medida, la lista no la dibuja, y al llenarse aparecía de golpe
        // y como una cortina.
        .frame(maxWidth: .infinity, minHeight: 1, alignment: .topLeading)
        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
        .accessibilityHidden(!isFull)
    }

    private func pick(_ starter: FocusStarter) {
        switch starter.id {
        case QuietDay.outingID:
            guard Errands.hasRoom(store.errands) else { return toast.show(.warning("Ya tienes \(Errands.limit) encargos. Quita uno para dejarme otro.")) }
            // Cuándo ya se sabe: falta con quién y cómo.
            quiet.errand = ErrandDraft(start: ErrandStart(idea: .outing, title: starter.title, first: store.errandKnown().isEvening ? "Esta noche" : "Hoy"))
        case FocusStarterPlanner.knowID: showQuestions = true
        default: if let scope = store.planScope(for: starter) { nav.openDayPlan(scope) } else { nav.answer(.say(starter.request)) }
        }
    }

    private func saveTask(_ task: FocusTask, editing: Bool = false) -> Bool {
        let saved = editing ? store.updateTask(task) : store.addTask(task)
        if saved { toast.success(editing ? "Cambios guardados" : "Tarea guardada") }
        return saved
    }

    private func saveEvent(_ event: FocusEvent, _ how: FocusDataStore.EventSave, editing: Bool = false) -> Bool {
        let undo = store.pendingChange?.id, saved = store.save(event, isNew: !editing, how)
        // Con «Deshacer» a la vista ya se lee qué pasó.
        if saved, store.pendingChange?.id == undo { toast.success(editing ? "Cambios guardados" : "Evento guardado") }
        return saved
    }

    private func delete(_ event: FocusEvent) {
        guard store.repeatRule(of: event) == nil else { return deletingSeries = event }
        if store.deleteEventWithUndo(event.id) == nil { toast.show(.warning("No pude guardar el borrado. Inténtalo de nuevo.")) }
    }

    private func complete(_ event: FocusEvent) {
        if !store.completeEvent(event) { toast.show(.warning("No pude guardar el cambio. Inténtalo de nuevo.")) }
    }

    /// Lee el permiso de notificaciones para la lista de primeros pasos. Al
    /// abrir la app (o al activar la lista), una que ya está completa se retira
    /// sola: «Ya tienes lo esencial» solo se ve en la sesión en que se logró.
    @MainActor
    private func refreshFirstSteps(retiringIfComplete: Bool) async {
        guard firstStepsActive, !firstStepsHidden else { return }
        // Recién encendido, el iPhone puede tardar en contestar: la lista no lo espera más de un par de segundos.
        let patience = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled, notificationStatus == nil { notificationStatus = .notDetermined }
        }
        defer { patience.cancel() }
        notificationStatus = await LocalNotificationService.shared.currentStatus()
        if retiringIfComplete, firstSteps.isComplete { firstStepsHidden = true }
    }

    /// Todavía no se sabe qué hay hoy. `compact`: hay algo más que mostrar, y se reduce a lo que falta.
    private func quietPresence(height: CGFloat, compact: Bool = false) -> some View {
        let smallViewport = height < 650
        return VStack(spacing: compact ? 14 : 22) {
            if !compact {
                HilanteLivingMark(phase: .resting, size: dynamicTypeSize.isAccessibilitySize ? 54 : smallViewport ? 82 : 104)
                    .padding(.bottom, 2)
            }
            VStack(spacing: 8) {
                Text(dayStatusTitle)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(dayStatusDetail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if dayWaitsForSignIn {
                // El botón para entrar ya está en la tarjeta de arriba.
            } else if dayCouldNotLoad {
                Button { Task { await store.fetchRemoteAndMerge() } } label: {
                    Label("Reintentar actualización", systemImage: "arrow.clockwise").focusTapTarget()
                }
                .font(.subheadline.weight(.medium))
                .accessibilityIdentifier("today.syncError.retry")
            } else if isUpdatingDay {
                ProgressView().accessibilityLabel("Actualizando actividades")
                    .accessibilityIdentifier("today.loading")
            } else {
                Button { nav.openSettings() } label: {
                    Label("Revisar acceso", systemImage: "calendar.badge.exclamationmark").focusTapTarget()
                }
                .font(.subheadline.weight(.medium))
                .accessibilityIdentifier("today.calendarPermission")
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 6 : dynamicTypeSize.isAccessibilitySize ? 10 : smallViewport ? 18 : 36)
        .frame(minHeight: (compact || dynamicTypeSize.isAccessibilitySize) ? nil : min(360, height * 0.52))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.priority.empty")
    }

    /// Con una línea es una cápsula; con dos, por la letra grande, un rectángulo redondeado.
    private static let actionShape = RoundedRectangle(cornerRadius: 23, style: .continuous)

    @ViewBuilder private func emptyDayActions(fill: Color) -> some View {
        Button { showNewTask = true } label: {
            HStack(spacing: 7) {
                Image(systemName: "checkmark.circle").foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true)
                Text("Crear tarea").fixedSize(horizontal: false, vertical: true)
            }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(fill, in: Self.actionShape)
                .overlay { Self.actionShape.strokeBorder(Theme.Colors.border.opacity(0.7), lineWidth: 0.5) }
        }
        .font(.subheadline.weight(.medium))
        .buttonStyle(.focusPress)
        .accessibilityIdentifier("today.empty.newTask")
        Button { showNewEvent = true } label: {
            HStack(spacing: 7) {
                Image(systemName: "calendar.badge.plus").foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true)
                Text("Crear evento").fixedSize(horizontal: false, vertical: true)
            }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(fill, in: Self.actionShape)
                .overlay { Self.actionShape.strokeBorder(Theme.Colors.border.opacity(0.7), lineWidth: 0.5) }
        }
        .font(.subheadline.weight(.medium))
        .buttonStyle(.focusPress)
        .accessibilityIdentifier("today.empty.newEvent")
    }

    /// Escribir sin que la persona haya preguntado envía sus datos a la IA: se
    /// explica y se pide antes, una sola vez. Después se cambia en Ajustes.
    /// Solo los de hoy: los que vienen se preparan en la pestaña Focus.
    private var birthdays: [Birthdays.Next] { Array(store.birthdaysDue(now: homeNow).filter { $0.days == 0 }.prefix(2)) }

    private var birthdayCards: some View {
        ForEach(birthdays, id: \.person.id) { next in
            BirthdayCard(next: next, surface: "today", fold: fold("birthday-\(next.person.id)")) {
                nav.answer(.say(Birthdays.question(next)))
            } onDone: {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { store.settleBirthday(next, now: homeNow) }
            }
        }
    }

    @ViewBuilder private var nextActivitySection: some View {
        if let next = dayEvents.first {
        let title = TurningText(next.startTime <= homeNow ? "Ahora" : "Lo próximo").focusSectionTitle().accessibilityAddTraits(.isHeader)
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Si no caben lado a lado, el botón va debajo: con la letra más grande de todas se partían las palabras.
                ViewThatFits(in: .horizontal) {
                    HStack { title.fixedSize(); Spacer(minLength: 8); agendaLink.fixedSize() }
                    VStack(alignment: .leading, spacing: 0) { title; agendaLink }.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack { title; Spacer(); agendaLink }
            }
        }
        .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 0, trailing: 20))
        eventRow(next, featured: agendaLeads, isNext: true, countdown: EventCountdown(next, now: homeNow))
            .background { if !agendaLeads { FocusPanel() } }
            .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 10, trailing: 20))
        }
    }

    private var agendaLink: some View {
        Button { nav.openCalendar(on: homeNow) } label: {
            HStack(spacing: 4) {
                Text("Agenda")
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).leavesRoomForWords()
            }
            .font(.subheadline.weight(.medium))
            .focusTapTarget()
        }.accessibilityLabel("Ver agenda")
    }

    @ViewBuilder private var laterActivitiesSection: some View {
        let later = Array(dayEvents.dropFirst())
        // La hora más larga («10:30 p. m.») reserva el ancho de todas: ninguna se
        // corta y los títulos empiezan a la misma altura.
        let widest = later.map(\.startTime).max { Self.hour($0).count < Self.hour($1).count }
        FocusSectionTitle(title: "Después", count: later.count)
        // Una sola tarjeta con una línea entre un evento y otro. Cada uno sigue siendo una fila
        // de la lista: así se borra deslizando.
        ForEach(Array(later.enumerated()), id: \.element.id) { index, event in
            let isLast = index == later.count - 1
            eventRow(event, widestHour: widest)
                .focusPanel(first: index == 0, last: isLast)
                .overlay(alignment: .bottom) { if !isLast { FocusDivider.row() } }
                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
        }
    }

    @ViewBuilder private var syncNotice: some View {
        // Sin fila de «Actualizando…» en un día con actividades: cada vez que
        // se abría la app aparecía y desaparecía, moviendo todo. El gesto de
        // tirar hacia abajo ya muestra su propio indicador.
        if let saveError = store.localSaveError {
            // Esto sí es urgente: el cambio no quedó guardado ni en el iPhone.
            Label(saveError, systemImage: "exclamationmark.circle")
                .font(.footnote)
                .foregroundStyle(Theme.Colors.danger)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("today.saveError")
        } else if showsPendingSyncNotice, case .error(let message) = store.syncState {
            HStack(spacing: 10) {
                Image(systemName: "icloud.slash")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.warning)
                    .accessibilityHidden(true)
                Text(store.pendingSyncCount == 1
                     ? "1 cambio aún sin subir a tu cuenta"
                     : "\(store.pendingSyncCount) cambios aún sin subir a tu cuenta")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHint(message)
                Spacer(minLength: 0)
                Button { Task { await store.fetchRemoteAndMerge() } } label: { Text("Reintentar").focusTapTarget() }
                    .font(.footnote.weight(.semibold))
            }
            .padding(.horizontal, 14)
            .focusPanel()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("today.syncError")
        }
        if calendarNeedsPermission {
            HStack(spacing: 12) {
                Image(systemName: "calendar.badge.exclamationmark")
                    .foregroundStyle(Theme.Colors.warning)
                    .accessibilityHidden(true)
                Text("Falta acceso al calendario del iPhone")
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                Spacer(minLength: 0)
                Button { nav.openSettings(.calendar) } label: { Text("Revisar").focusTapTarget(minWidth: 44) }
                    .font(.caption.weight(.semibold))
            }.accessibilityIdentifier("today.calendarPermission")
        }
    }

    private var importantSection: some View {
        let plan = priorityPlan
        return VStack(alignment: .leading, spacing: 12) {
            Text("Lo importante").focusSectionTitle()
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("today.priority.header")

            VStack(spacing: 0) {
                ForEach(Array(plan.items.enumerated()), id: \.element.id) { index, item in
                    VStack(spacing: 0) {
                        attentionRow(item)
                        if index < plan.items.count - 1 { FocusDivider.row(60) }
                    }
                    // La que se completa se va y las demás suben a su lugar.
                    .transition(.givesItsPlace)
                }
            }
            .padding(.vertical, 4)
            .fillsWidth()
            // Las filas suben dentro de la tarjeta, que ya tiene su nuevo alto: la fila de la lista lo cambia de una
            // vez, y una tarjeta que se achicaba de a poco se veía cortada.
            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: plan.items.map(\.id))
            .focusPanel()
            .clipShape(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
            .transaction(value: plan.items.map(\.id)) { $0.animation = nil }

            if plan.hiddenTaskCount > 0 || plan.hiddenReminderCount > 0 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { whatIsHidden(in: plan).fixedSize() }
                    VStack(alignment: .leading, spacing: 0) { whatIsHidden(in: plan) }.fixedSize(horizontal: false, vertical: true)
                }
                .font(.subheadline.weight(.medium))
            }
        }
    }

    @ViewBuilder private func whatIsHidden(in plan: HomePriorityPlan) -> some View {
        if plan.hiddenTaskCount > 0 {
            Button { nav.selectedTab = .tareas } label: { Text("Ver las demás tareas").focusTapTarget() }
        }
        if plan.hiddenReminderCount > 0 {
            Button { nav.openCalendar(on: homeNow) } label: { Text("Revisar avisos").focusTapTarget() }
        }
    }

    @ViewBuilder private func attentionRow(_ item: HomePriorityPlan.Item) -> some View {
        switch item.content {
        case .task(let task):
            // Lo que espera un lugar dice cuál: «Al llegar a tu casa».
            todayTaskRow(task, reason: store.placeNote(task.id).flatMap { $0.isWaiting ? $0.text : nil } ?? item.reason, tone: item.tone)
        case .reminder(let event):
            reminderRow(event, reason: item.reason ?? "", tone: item.tone)
        }
    }

    private func todayTaskRow(
        _ task: FocusTask,
        reason: String?,
        tone: HomePriorityPlan.Item.Tone
    ) -> some View {
        HStack(spacing: 8) {
            TaskCheck(isDone: false, height: 52) {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { _ = store.toggleTaskWithUndo(task.id) }
            }
                .buttonStyle(.plain).accessibilityLabel("Completar \(task.title)")
                .accessibilityIdentifier("today.complete.\(task.id.uuidString)")
            Button { editingTask = task } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    if let reason { Text(reason).font(.footnote).foregroundStyle(priorityToneColor(tone)) }
                }
                // Con un nombre de dos líneas, el mismo aire hasta la línea que separa.
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("today.priority.task.open.\(task.id.uuidString)")
            if let reach = task.reach { ReachButton(reach: reach) } else { TaskArtView(task: task).padding(.trailing, 4) }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .contextMenu {
            Button("Dejar para mañana", systemImage: "sunrise") {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { _ = store.planTask(task.id, on: DayClock.shared.tomorrow) }
            }.labelStyle(.automatic)
            Button("Editar", systemImage: "pencil") { editingTask = task }.labelStyle(.automatic)
        }
    }

    /// Un aviso que ya sonó: recién, en el color de la persona; después, en rojo hasta que se marca.
    private func reminderRow(_ event: FocusEvent, reason: String, tone: HomePriorityPlan.Item.Tone) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "bell.badge.fill")
                .font(.body.weight(.medium))
                .foregroundStyle(priorityToneColor(tone))
                .frame(width: 44, height: 52)
                .accessibilityHidden(true)
            Button { editingEvent = event } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    PartsText(reason).font(.footnote).foregroundStyle(priorityToneColor(tone))
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if event.effectiveSource == .local {
                Button {
                    complete(event)
                } label: {
                    Image(systemName: "checkmark.circle")
                        .font(.title2.weight(.light))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Completar recordatorio \(event.title)")
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
    }

    private func priorityToneColor(_ tone: HomePriorityPlan.Item.Tone) -> Color {
        switch tone {
        case .urgent: return Theme.Colors.danger
        case .now: return Theme.Colors.focusAccent
        case .today: return Theme.Colors.textSecondary
        case .important: return Theme.Colors.warning
        }
    }

    private static func hour(_ date: Date) -> String { date.formatted(.dateTime.hour().minute()) }

    private func eventRow(_ event: FocusEvent, widestHour: Date? = nil, overdue: Bool = false, featured: Bool = false, isNext: Bool = false,
                          countdown: EventCountdown? = nil) -> some View {
        // En la tarjeta grande y con letra grande, el dibujo acompaña a todo lo demás; en la
        // lista va entre la hora y el nombre.
        let huge = dynamicTypeSize.isAccessibilitySize, inList = !featured && dynamicTypeSize < .xLarge
        let layout = huge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: featured ? .center : .top, spacing: 14))
        let content = VStack(alignment: .leading, spacing: 0) {
            layout {
                if !inList && (!featured || huge) { ActivityArtView(art: event.art, tint: event.artColor, size: 28) }
                eventDetails(event, widestHour: widestHour, overdue: overdue, featured: featured, inList: inList)
                if featured && !huge { ActivityArtView(art: event.art, tint: event.artColor, size: 36) }
            }
            // En la tarjeta grande usa todo el ancho: al lado del dibujo se partía en dos líneas. En la lista con
            // letra grande va debajo del nombre, no del dibujo.
            // Con el aviso, su texto o el lugar encima, queda separada igual que ellos.
            if let countdown {
                EventCountdownView(countdown: countdown).padding(.leading, inList || featured || huge ? 0 : 42)
                    .padding(.top, event.alertLabel == nil && event.placeLabel == nil ? 0 : 5)
            }
            if featured { reminderCheck(event).padding(.leading, -10) }
        }.fixedSize(horizontal: false, vertical: true)
        return ZStack(alignment: .topLeading) {
            // La tarjeta de lo próximo es siempre la misma: la actividad que termina se va antes de que llegue la que sigue.
            if isNext { Turning(event.id) { content } } else { content }
        }
        // En la lista, el mismo alto que las tareas de «Lo importante».
        .padding(.horizontal, featured ? 22 : 12).padding(.vertical, featured ? 22 : isNext ? 12 : 10)
        .fillsWidth()
        // La hora, el dibujo y los bordes abren la actividad, igual que el título.
        .contentShape(Rectangle())
        .onTapGesture { editingEvent = event }
        .background { if featured { Color.clear.focusHighlight() } }
        .accessibilityIdentifier("today.event.\(event.id.uuidString)")
        // En Focus se elimina cualquier evento. Uno del calendario del iPhone
        // solo deja de verse aquí: el Calendario no se toca.
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            // Con el papel de borrar, la fila se va antes de preguntar.
            Button(role: store.repeatRule(of: event) == nil ? .destructive : nil) { delete(event) } label: { Label("Eliminar", systemImage: "trash") }
                .buttonStyle(.automatic).labelStyle(.automatic).tint(.red)
        }
        // Lo que ya hizo sale de Hoy y deja de avisar, sin tener que borrarlo.
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if event.effectiveSource == .local || event.isDelivery {
                Button { complete(event) } label: { Label("Completar", systemImage: "checkmark") }
                    .buttonStyle(.automatic).labelStyle(.automatic).tint(Theme.Colors.actionFill)
            }
        }
        .asksWhichToDelete($deletingSeries, of: event)
    }

    /// Ya empezó y es para concentrarse.
    private func offersSession(_ event: FocusEvent) -> Bool {
        store.focusSession == nil && event.isReminder != true && [.foco, .estudio].contains(event.section) && event.startTime <= homeNow && event.lastsUntil > homeNow
    }

    private func eventDetails(_ event: FocusEvent, widestHour: Date?, overdue: Bool, featured: Bool, inList: Bool) -> some View {
        // Con letra grande, la hora al lado le quitaba el espacio al título y en un
        // iPhone chico partía las palabras: va arriba.
        let layout = inList ? AnyLayout(HStackLayout(alignment: .top, spacing: 14)) : AnyLayout(VStackLayout(alignment: .leading, spacing: featured ? 12 : 2))
        // Si ya dice a qué hora salir, esa línea es la que abre el camino.
        let there = store.destination(of: event), way = featured || store.trip(to: event) != nil && event.startTime > homeNow ? nil : there
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                ZStack(alignment: .leading) {
                    if inList, let widestHour { Text(Self.hour(widestHour)).hidden() }
                    Group { if featured { HourText(event.startTime, half: .title3.weight(.semibold)) } else { Text(Self.hour(event.startTime)) } }
                        .minimumScaleFactor(0.8)
                }
                .font(featured ? .largeTitle.weight(.semibold).monospacedDigit() : .subheadline.weight(.semibold).monospacedDigit())
                .tracking(featured ? -0.8 : 0)
                .foregroundStyle(featured ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: inList, vertical: false)
                if overdue { Text(event.startTime, format: .dateTime.day().month(.abbreviated)).font(.caption).foregroundStyle(Theme.Colors.danger) }
            }.frame(minWidth: inList ? 62 : nil, minHeight: inList ? 44 : nil, alignment: .leading)
            if inList { ActivityArtView(art: event.art, tint: event.artColor).frame(height: 44) }
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Button { editingEvent = event } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(event.title).font(featured ? .title2.weight(.semibold) : .body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                            if let subtitle = event.subtitle, !subtitle.isEmpty {
                                Text(subtitle).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                            }
                            if way == nil, let place = event.shownPlace { ActivityNote(place, "mappin") }
                            if event.awaitsReply == true { ActivityNote("Invitación sin responder", "envelope") }
                            if event.alertLabel != nil { alerts(of: event) }
                        }
                        // El de la fila no alcanza: el lugar y el aviso ya vienen enteros, y al repartir el alto el que cedía era el nombre.
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: way == nil ? 44 : nil, alignment: .leading)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if let way { PlaceLine(event: event, place: way) }
                }
                .frame(minHeight: 44)
                LeaveTimeRow(event: event, now: homeNow)
                if featured, let there { RouteLine(place: there, mode: store.trip(to: event)?.mode) }
                if offersSession(event) {
                    Button { nav.openSession(SessionDraft(title: event.title, source: .event(event.id))) } label: {
                        Label("Empezar sesión de foco", systemImage: "timer").font(.subheadline.weight(.medium)).focusTapTarget()
                    }
                    .accessibilityIdentifier("today.session.offer")
                }
                if let link = event.link { EventLinkButton(link: link) } else if let reach = event.reach { ReachLine(reach: reach) }
            }
            // El círculo mide la mitad de lo que se toca: ese aire, en un iPhone chico, le sirve al título.
            // Con letra grande va debajo del título y parte donde él.
            if !featured { reminderCheck(event).padding(inList ? .horizontal : .leading, inList ? -9 : -10) }
        }
    }

    @ViewBuilder private func reminderCheck(_ event: FocusEvent) -> some View {
        if event.isReminder == true && event.effectiveSource == .local || event.isDelivery {
            Button { complete(event) } label: {
                Image(systemName: "checkmark.circle").font(.title2.weight(.light)).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(event.isDelivery ? "Completar \(event.title)" : "Completar recordatorio \(event.title)")
        }
    }

    @ViewBuilder private func alerts(of event: FocusEvent) -> some View {
        AlertNotes(event: event)
        if event.alarm == true {
            if let note = store.alarmNote(for: event) {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.warning)
            }
        } else if event.reminderOffsets?.isEmpty == true {
            EmptyView()
        } else if !store.settings.remindersEnabled || store.notificationsDenied {
            Text(store.notificationsDenied ? "Sin permiso para avisarte" : "Avisos desactivados")
                .font(.caption)
                .foregroundStyle(Theme.Colors.warning)
        }
    }
}

/// Dónde empieza y termina lo de Hoy, para saber cuánto sobra. Es una clase para que medir no redibuje la pantalla.
private final class HomeEdges {
    var height: CGFloat = 0, bar: CGFloat = 0, top: CGFloat = 0, end: CGFloat = 0
    /// Cuántas veces está puesta la fila del final: al cambiar de color, la nueva llega antes de que se vaya la anterior.
    var ends = 0
    var isWaiting = false
}

/// Desde iOS 26 el sistema difumina lo que pasa bajo la barra. Antes no: con el
/// fondo oculto, el saludo quedaba encima de los botones al deslizar.
private struct HomeBarBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.toolbarBackground(.hidden, for: .navigationBar) } else { content }
    }
}

/// Terminó de leerse otra app, o se conectó o desconectó: puede haber algo para hoy que proponer, o
/// algo propuesto que ya se hizo allá.
/// Los movimientos de la lista cuando cambia lo que hay en el día. Van aparte de la pantalla, igual que `KeepsFolds`: todo junto,
/// al compilador le toma demasiado.
private struct DayMotion: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let events: [UUID]
    let isQuiet: Bool, isFree: Bool, hasFeedback: Bool
    let offer: String?
    let session: UUID?

    func body(content: Content) -> some View {
        content
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: events)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isQuiet)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isFree)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: hasFeedback)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: offer)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: session)
    }
}

/// Las líneas que la persona abrió o cerró parten de nuevo al otro día. `arrivesOpen` llega abierta, una vez.
private struct KeepsFolds: ViewModifier {
    @Binding var folds: [String: Bool]
    let arrivesOpen: String?
    let day: Date

    func body(content: Content) -> some View {
        content
            .onChange(of: arrivesOpen, initial: true) { _, id in if let id, folds[id] == nil { folds[id] = true } }
            .onChange(of: day) { _, _ in folds = [:] }
    }
}

/// Lo que la persona abre en Hoy queda a la vista, también si después crece: en un iPhone chico, o con la letra grande, sus
/// botones quedaban detrás de la barra de escribir. Lo que llega solo no mueve la pantalla.
private struct StaysInSight: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let id: String
    let isOpened: Bool
    let edges: HomeEdges
    let proxy: ScrollViewProxy
    @State private var row = Row()

    /// Lo que mide la fila. Cambiarlo no la redibuja: si se redibujaba justo cuando se le pedía moverse, la lista se lo saltaba.
    private final class Row {
        var frame = CGRect.zero
        /// Ya se mostró abierta: lo que crezca después es lo que la persona acaba de tocar.
        var wasShown = false
        var added: CGFloat = 0
        var moving: Task<Void, Never>?
    }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { new in
                let growth = new.height - row.frame.height
                row.frame = new
                guard isOpened, growth > 1 else { return }
                row.added += growth
                show()
            }
            // La fila puede medirse antes de saber que la abrieron.
            .onChange(of: isOpened) { _, isOpened in
                row.moving?.cancel()
                (row.wasShown, row.added) = (false, 0)
                if isOpened { show() }
            }
            .id(id)
            // Los de `steadyRow` no atraviesan este modificador: sin esto, la fila vacía ocupaba lugar.
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
    }

    private func show() {
        row.moving?.cancel()
        row.moving = Task { @MainActor in
            // Primero termina de abrirse: con las dos cosas a la vez, la lista se saltaba una.
            guard (try? await Task.sleep(for: .milliseconds(380))) != nil else { return }
            let room = edges.height - edges.bar, isTall = row.frame.height >= room, added = row.wasShown ? row.added : .infinity
            (row.wasShown, row.added) = (true, 0)
            // Si es más alta que la pantalla, se lee desde el comienzo. Lo que aparece después, abajo, es lo que se mira;
            // un renglón que se acomoda no la mueve.
            guard !isTall || added > 24 else { return }
            // En un iPhone lento la lista todavía se acomoda y no hace caso: si nada se movió, se le pide otra vez.
            for _ in 0..<3 {
                let before = row.frame.minY
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) {
                    proxy.scrollTo(id, anchor: !isTall ? nil : added < room ? .bottom : .top)
                }
                guard (try? await Task.sleep(for: .milliseconds(450))) != nil, abs(row.frame.minY - before) < 1 else { return }
            }
        }
    }
}

private struct ConnectedProposals: ViewModifier {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var connections = ConnectionsStore.shared

    func body(content: Content) -> some View {
        content
            .onChange(of: connections.records) { _, _ in store.refreshHilanteInitiativesIfAutomatic() }
            .onChange(of: connections.problems) { _, _ in store.refreshHilanteInitiativesIfAutomatic() }
    }
}
