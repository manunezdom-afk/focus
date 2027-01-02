import SwiftUI

enum MainTab: Hashable, CaseIterable {
    case miDia, tareas, calendario, nova, ajustes
    static let visibleTabs: [MainTab] = [.miDia, .tareas, .calendario, .nova]
    var title: String {
        switch self {
        case .miDia: return "Hoy"
        case .tareas: return "Tareas"
        case .calendario: return "Agenda"
        case .nova: return AssistantBrand.displayName
        case .ajustes: return "Ajustes"
        }
    }
    var symbol: String {
        switch self {
        case .miDia: return "sun.max"
        case .tareas: return "checklist"
        case .calendario: return "calendar"
        case .nova: return "circle.circle"
        case .ajustes: return "gearshape"
        }
    }
    var selectedSymbol: String { symbol }
}

// Retained for links from existing contextual actions.
enum NovaSegment: Hashable { case bandeja, acciones, chat }

/// Lo que hay que abrir porque alguien tocó un widget. Vive fuera de las
/// vistas porque el toque puede llegar antes de que exista la pantalla principal.
@MainActor
final class DeepLinkInbox: ObservableObject {
    static let shared = DeepLinkInbox()
    @Published var pending: WidgetBridge.Link?

    func receive(_ url: URL) {
        // Tocar una tarjeta de Focus es tocar ese aviso.
        if let alert = AlertLink(url) {
            let alerts = LocalNotificationService.shared
            if alert.isTask { alerts.pendingTaskTap = .init(taskID: alert.id, owner: alert.owner) } else { alerts.pendingEventTap = .init(eventID: alert.id, owner: alert.owner, wantsRoute: alert.isRoute) }
            return
        }
        guard let link = WidgetBridge.Link(url: url) else { return }
        pending = link
    }
}

@MainActor
final class NavigationCoordinator: ObservableObject {
    /// La barra de pestañas la asigna en cada toque, también en la que ya está abierta.
    @Published var selectedTab: MainTab = .miDia {
        didSet {
            if selectedTab == .nova {
                // Tocar la pestaña que ya está abierta vuelve al principio, como en cualquier app. Al
                // volver de otra se sigue donde estaba, salvo que haya pasado un buen rato.
                if oldValue == .nova || leftFocusAt.map({ Date().timeIntervalSince($0) > Self.conversationStaysOpen }) == true { (conversing, deskPath) = (false, []) }
                novaOpenings += 1
            } else if oldValue == .nova { leftFocusAt = Date() }
            if [.miDia, .tareas, .calendario].contains(selectedTab) { barTab = selectedTab }
            if oldValue == .calendario {
                // Los Ajustes se abren encima: no es haberse ido.
                if selectedTab == .calendario { agendaReturn = .tapped } else if selectedTab != .ajustes { leaveAgenda() }
            } else if selectedTab == .calendario { settleAgenda() }
        }
    }
    /// El texto de la barra que comparten Hoy, Tareas y Agenda. Va aparte: con cada letra
    /// se redibujarían todas las pestañas.
    let bar = CaptureBar()
    /// La última de esas tres que se vio: su barra es la que cuida el texto.
    private(set) var barTab: MainTab = .miDia
    /// Alguien pidió anotar algo desde fuera (el «+» de un widget): Hoy pone
    /// el cursor en el campo de captura y apaga esta marca.
    @Published var pendingCaptureFocus = false
    /// Alguien pidió hablar desde fuera (Siri, el botón de acción): Hoy empieza a escuchar.
    @Published var pendingDictation = false
    /// Alguien pidió agendar desde una foto: Hoy pregunta cuál.
    @Published var pendingPhoto = false
    /// Un pedido que ya viene completo: la conversación lo envía.
    @Published var pendingRequest: String?
    @Published var novaSegment: NovaSegment = .chat
    @Published var pendingNovaPrompt: String?
    @Published var pendingAdviceTaskID: UUID?
    @Published var pendingCalendarDate: Date?
    /// Agenda tiene que volver a hoy: la persona se fue a otra pestaña, o tocó la de Agenda estando ahí. Al volver se
    /// encontraba con el día que había mirado antes (pedido del dueño, 30-12-2026).
    @Published var agendaReturn: AgendaReturn?
    enum AgendaReturn { case left, tapped }
    /// Se fue de Agenda hace un instante: la pestaña todavía se ve.
    private var leavingAgenda: Task<Void, Never>?
    @Published var showSettings = false
    /// La parte de Ajustes con que se abre; nada: la primera página.
    private(set) var settingsPage: SettingsPage?
    /// Las novedades de una actualización.
    @Published var showNews = false
    /// Las de siempre, para quien recién llega.
    private(set) var isTouring = false
    /// La hoja de los modos, y el que aparece elegido.
    @Published var modeSheet: ModeSheet?
    /// La hoja de la sesión de foco: para empezar una, o la que está corriendo.
    @Published var sessionDraft: SessionDraft?
    /// La hoja «Se me atrasó todo».
    @Published var lateDay: LateDayStart?
    /// La hoja «Armar mi día».
    @Published var dayPlan: DayPlanStart?
    /// Focus Plus, abierto donde se acabaron los mensajes o los encargos.
    @Published var showPlus = false
    /// Entró por un aviso, un widget o un enlace, o ya está escribiendo: no se le interrumpe.
    private(set) var cameForSomething = false
    /// Sube cada vez que se abre la pestaña Focus, aunque ya estuviera a la vista.
    @Published private(set) var novaOpenings = 0
    /// En la pestaña Focus: se ve la conversación. Si no, lo que Focus tiene para la persona.
    @Published var conversing = false
    /// La ayuda que pidió conversando, encima de lo que estaba viendo.
    @Published var help: HelpStart?
    /// Lo abierto desde la portada de la pestaña Focus: encargos, lo que averiguó, cumpleaños, metas o temas.
    @Published var deskPath: [FocusDesk.Page] = []
    private var leftFocusAt: Date?
    private static let conversationStaysOpen: TimeInterval = 15 * 60

    func startedSomething() { cameForSomething = true }

    /// Lo que la persona tocó fuera de la app manda sobre lo que estuviera abierto encima.
    func clearTheWay() {
        cameForSomething = true
        showSettings = false
        showNews = false
        modeSheet = nil
        sessionDraft = nil
        lateDay = nil
        dayPlan = nil
        help = nil
        showPlus = false
    }

    /// Todo lo que hace Focus, con sus ejemplos.
    func openTour() {
        isTouring = true
        showNews = true
    }

    func openNews() {
        isTouring = false
        showNews = true
    }

    /// «Se me atrasó todo», desde Hoy o desde las novedades.
    func openLateDay(fromOutside: Bool = false) {
        guard lateDay == nil else { return }
        guard fromOutside else { return lateDay = LateDayStart() }
        overWhateverIsOpen { [weak self] in if self?.lateDay == nil { self?.lateDay = LateDayStart() } }
    }

    /// «Armar mi día». `isOffer`: viene de una tarjeta que ya lo mostraba.
    func openDayPlan(_ scope: DayPlan.Scope? = nil, isOffer: Bool = false, fromOutside: Bool = false) {
        let start = DayPlanStart(scope: scope ?? .usual(at: NovaResponder.referenceNow), isOffer: isOffer)
        guard dayPlan == nil else { return }
        guard fromOutside else { return dayPlan = start }
        overWhateverIsOpen { [weak self] in if self?.dayPlan == nil { self?.dayPlan = start } }
    }

    /// En la barra de Hoy, que es donde queda la cámara.
    func openPhoto() { overWhateverIsOpen { [weak self] in self?.pendingPhoto = true } }

    /// Una hoja pedida desde fuera cierra lo que hubiera encima, y espera: no se abre mientras otra se está cerrando.
    private func overWhateverIsOpen(_ open: @escaping () -> Void) {
        let isCovered = showSettings || showNews || modeSheet != nil || sessionDraft != nil || lateDay != nil || dayPlan != nil || help != nil
        clearTheWay()
        selectedTab = .miDia
        guard isCovered else { return open() }
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            open()
        }
    }

    /// La sesión que está corriendo o, si no hay, la hoja para empezar una. Pedida desde fuera, cierra lo que hubiera
    /// encima: una hoja no se abre mientras otra se está cerrando.
    func openSession(_ draft: SessionDraft = SessionDraft(), fromOutside: Bool = false) {
        guard sessionDraft == nil else { return }
        guard fromOutside else { return sessionDraft = draft }
        overWhateverIsOpen { [weak self] in if self?.sessionDraft == nil { self?.sessionDraft = draft } }
    }

    func openNova(prompt: String? = nil, segment: NovaSegment? = nil) {
        if let prompt, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pendingNovaPrompt = prompt
        }
        novaSegment = .chat
        selectedTab = .nova
        conversing = true
    }

    /// «Probar», desde las novedades, lo que vive en la pestaña Focus.
    func openDesk() {
        clearTheWay()
        selectedTab = .nova
        conversing = false
    }

    func openErrands() {
        openDesk()
        deskPath = [.errands]
    }

    /// Una de las ayudas, en su lugar de la pestaña Focus. Sin decir cuál, todas.
    func openHelp(_ page: Handy.Page? = nil) {
        openDesk()
        deskPath = [.help] + (page.map { [FocusDesk.Page($0)] } ?? [])
    }

    /// Vuelve a hoy cuando la pestaña terminó de irse: hacerlo al tocar la otra dejaba ver el salto.
    private func leaveAgenda() {
        leavingAgenda?.cancel()
        leavingAgenda = Task { [weak self] in
            guard (try? await Task.sleep(for: .milliseconds(450))) != nil else { return }
            self?.settleAgenda()
        }
    }

    /// Ya no se ve, o la persona volvió antes de que terminara de irse.
    private func settleAgenda() {
        guard let leaving = leavingAgenda else { return }
        leaving.cancel()
        leavingAgenda = nil
        agendaReturn = .left
    }

    func openCalendar(on date: Date) {
        selectedTab = .calendario
        // Va a un día: eso manda sobre volver a hoy.
        agendaReturn = nil
        pendingCalendarDate = Calendar.current.startOfDay(for: date)
    }

    func openAdvice(_ tap: LocalNotificationService.AdviceTap, tasks: [FocusTask], now: Date = Date()) {
        clearTheWay()
        pendingAdviceTaskID = nil
        if tap.expiresAt > now, tap.destination == .tasks, let id = tap.taskID,
           tasks.contains(where: { $0.id == id && !$0.done }) {
            pendingAdviceTaskID = id
            selectedTab = .tareas
        } else if tap.destination == .desk {
            openDesk()
        } else {
            selectedTab = .miDia
        }
    }

    /// Toque en el aviso de un pendiente por vencer: lo deja a la vista en
    /// Pendientes, o abre la lista si ya se hizo o se borró.
    func openTask(_ id: UUID, tasks: [FocusTask]) {
        clearTheWay()
        pendingAdviceTaskID = tasks.contains(where: { $0.id == id && !$0.done }) ? id : nil
        selectedTab = .tareas
    }

    /// Toque en el aviso de una actividad: la de otro día se ve en Agenda. La de hoy y la que ya no existe, en Hoy.
    func openEvent(_ id: UUID?, events: [FocusEvent], now: Date = Date()) {
        clearTheWay()
        guard let event = id.flatMap(events.named), !Calendar.current.isDate(event.startTime, inSameDayAs: now) else { return selectedTab = .miDia }
        openCalendar(on: event.startTime)
    }

    /// Toque en el aviso de un cumpleaños: ese día se saluda en Hoy; antes, el regalo se prepara en la pestaña Focus.
    func openBirthdays(_ due: [Birthdays.Next]) {
        guard !due.isEmpty, due.allSatisfy({ $0.days > 0 }) else { return openEvent(nil, events: []) }
        openDesk()
    }

    /// Ajustes o, si hace falta arreglar algo, justo la parte donde se arregla. Pedido desde las novedades, primero se
    /// cierran: una hoja no se abre mientras otra se está cerrando.
    func openSettings(_ page: SettingsPage? = nil, fromOutside: Bool = false) {
        settingsPage = page
        guard fromOutside else { return showSettings = true }
        clearTheWay()
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            showSettings = true
        }
    }
    func openModes(_ start: FocusMode? = nil) { modeSheet = ModeSheet(start: start) }

    /// Lo deja escrito en la barra de Hoy, para que la persona lo termine.
    func write(_ text: String) {
        clearTheWay()
        selectedTab = .miDia
        bar.text = text
        pendingCaptureFocus = true
    }

    func answer(_ ask: FocusAsk) {
        clearTheWay()
        switch ask {
        case .say(let text):
            pendingRequest = text
            openNova()
        case .listen:
            selectedTab = .miDia
            pendingDictation = true
        case .session: openSession(fromOutside: true)
        }
    }

    func open(_ link: WidgetBridge.Link) {
        clearTheWay()
        switch link {
        case .today: selectedTab = .miDia
        case .tasks: selectedTab = .tareas
        case .agenda: selectedTab = .calendario
        case .capture:
            selectedTab = .miDia
            pendingCaptureFocus = true
        case .session: openSession(fromOutside: true)
        }
    }
}

/// Con VoiceOver, enviar algo quedaba en silencio: la tarjeta cambia, pero nadie la lee.
private struct AssistantAnnouncements: ViewModifier {
    @EnvironmentObject private var store: FocusDataStore

    func body(content: Content) -> some View {
        content
            .onChange(of: store.isNovaTyping) { _, typing in
                guard !typing else { return announce("Preparando tu respuesta") }
                if let error = store.novaErrorMessage { return announce(error) }
                if store.novaPendingProposal != nil { return announce("Hay una propuesta por revisar") }
                if let last = store.novaMessages.last, last.role == .nova { announce(last.content.ownClock) }
            }
            .onChange(of: store.novaAccountGateText) { _, text in
                if text != nil { announce("Para que Focus lo organice, entra con tu cuenta") }
            }
    }

    private func announce(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}

/// Atiende lo que se pidió con Siri, el botón de acción o el Centro de control. Espera a que
/// Focus esté a la vista y a que la cuenta esté lista: al abrirse recién, todavía no lo está.
private struct OutsideAsks: ViewModifier {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var auth: AuthStore
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var inbox = FocusAskInbox.shared
    /// Se pasa a mano: este modificador va por fuera de donde MainTabView lo reparte.
    let nav: NavigationCoordinator

    private var isReady: Bool { scenePhase == .active && (auth.openSession == nil || store.syncCredentials != nil) }

    func body(content: Content) -> some View {
        content
            .onChange(of: inbox.pending, initial: true) { _, _ in deliver() }
            .onChange(of: isReady) { _, _ in deliver() }
    }

    private func deliver() {
        guard inbox.pending != nil, isReady, let ask = inbox.take() else { return }
        nav.answer(ask)
    }
}

struct MainTabView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var store: FocusDataStore
    @StateObject private var nav = NavigationCoordinator()
    @StateObject private var toast = ToastManager()
    @ObservedObject private var notificationService = LocalNotificationService.shared
    @ObservedObject private var deepLinks = DeepLinkInbox.shared
    /// Al elegir otro color se dibuja de nuevo la barra de pestañas; cada pestaña se ocupa de lo suyo.
    @ObservedObject private var look = FocusLook.shared
    @ObservedObject private var sessions = FocusSessionCenter.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var newsSeen = 0
    /// El camino que pidió desde un aviso.

    private var deskSight: FocusDataStore.DeskSight {
        guard nav.selectedTab == .nova, scenePhase == .active, !nav.showSettings, !nav.showNews else { return .away }
        if nav.conversing { return .chat }
        switch nav.deskPath.last {
        case .errands: return .errands
        case .findings: return .findings
        default: return .desk
        }
    }

    /// Lo nuevo de la actualización, una sola vez y sin interrumpir a quien venía a otra cosa.
    private func offerNews() async {
        guard WhatsNew.isPending() else { return }
        try? await Task.sleep(nanoseconds: 900_000_000)
        guard !Task.isCancelled, !nav.cameForSomething, !nav.showSettings, nav.selectedTab == .miDia else { return }
        newsSeen = WhatsNew.seen()
        WhatsNew.markSeen()
        nav.openNews()
    }

    var body: some View {
        VStack(spacing: 0) {
            if store.notificationPermissionDenied {
                HStack(spacing: 12) {
                    Image(systemName: "bell.slash").foregroundStyle(Theme.Colors.warning)
                        .accessibilityHidden(true)
                    Text("Focus no puede enviarte notificaciones.").font(.subheadline)
                    Spacer(minLength: 0)
                    Button { nav.openSettings(.alerts) } label: { Text("Revisar").focusTapTarget(minWidth: 44) }
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.horizontal, 20).padding(.vertical, 4)
                .background(Theme.Colors.surface)
                .accessibilityIdentifier("notifications.denied")
            } else if store.alarmPermissionDenied {
                HStack(spacing: 12) {
                    Image(systemName: "alarm").foregroundStyle(Theme.Colors.warning)
                        .accessibilityHidden(true)
                    Text("Tu alarma puede no sonar: falta el permiso de alarmas.").font(.subheadline)
                    Spacer(minLength: 0)
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: { Text("Permitir").focusTapTarget(minWidth: 44) }
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.horizontal, 20).padding(.vertical, 4)
                .background(Theme.Colors.surface)
                .accessibilityIdentifier("alarms.denied")
            }
            TabView(selection: $nav.selectedTab) {
                MiDiaView()
                    .tabItem { Label("Hoy", systemImage: "sun.max") }
                    .tag(MainTab.miDia)
                    .accessibilityIdentifier("tab.hoy")
                TareasView()
                    .tabItem { Label("Tareas", systemImage: "checklist") }
                    .tag(MainTab.tareas)
                    .accessibilityIdentifier("tab.tareas")
                CalendarioView()
                    .tabItem { Label("Agenda", systemImage: "calendar") }
                    .tag(MainTab.calendario)
                    .accessibilityIdentifier("tab.agenda")
                NovaView()
                    .tabItem { Label { Text(AssistantBrand.displayName) } icon: { Image("OrbitalMark") } }
                    .badge((store.newDayNote == nil ? 0 : 1) + store.unseenErrands)
                    .tag(MainTab.nova)
                    .accessibilityIdentifier("tab.nova")
            }
        }
        .tint(Theme.Colors.focusAccent)
        #if DEBUG
        .onAppear {
            if AccountLab.requested { nav.openNova() }
            // `--settings-preview=alerts`: abre esa parte de Ajustes; sin nada, la primera página.
            if let flag = CommandLine.arguments.first(where: { $0.hasPrefix("--settings-preview") }) {
                nav.openSettings(flag.split(separator: "=").last.flatMap { SettingsPage(rawValue: String($0)) })
            }
        }
        #endif
        .environmentObject(nav)
        .environmentObject(nav.bar)
        .environmentObject(toast)
        .sheet(isPresented: $nav.showSettings) {
            AjustesView(start: nav.settingsPage)
                .environmentObject(nav)
                .environmentObject(toast)
        }
        .sheet(isPresented: $nav.showPlus) { PlusSheet() }
        .sheet(isPresented: $nav.showNews) {
            Group {
                if nav.isTouring {
                    WhatsNewView(name: store.personName, again: WhatsNew.features)
                } else {
                    // El calendario ya se podía conectar antes: a quien lo tiene no se le anuncia.
                    WhatsNewView(name: store.personName, seen: newsSeen, connectors: WhatsNew.includesConnections(seen: newsSeen) ? Connector.available.filter { $0 != .calendar || !store.showsPhoneCalendar } : [])
                }
            }
            .environmentObject(nav)
            .environmentObject(toast)
        }
        .sheet(item: $nav.modeSheet) { sheet in
            NavigationStack {
                ModeView(start: sheet.start, onTell: nav.write)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { CloseButton("mode.close") { nav.modeSheet = nil } } }
            }
            .environmentObject(nav)
        }
        .sheet(item: $nav.sessionDraft) { SessionSheet(draft: $0) }
        .sheet(item: $nav.lateDay) { LateDayView(start: $0).environmentObject(toast) }
        .sheet(item: $nav.help) { HelpSheet(start: $0).environmentObject(toast).environmentObject(nav) }
        .sheet(item: $nav.dayPlan) { DayPlanView(start: $0).environmentObject(toast) }
        // Lo pidió conversando: primero se lee la respuesta.
        .onChange(of: store.lateDayAsked) { _, asked in
            guard let asked else { return }
            store.lateDayAsked = nil
            nav.lateDay = asked
        }
        .onChange(of: store.dayPlanAsked) { _, asked in
            guard let asked else { return }
            store.dayPlanAsked = nil
            nav.dayPlan = asked
        }
        // Terminó a su hora, o la cambió desde la pantalla de bloqueo.
        .onChange(of: sessions.session) { _, _ in store.settleSession() }
        .onChange(of: notificationService.pendingSessionTap, initial: true) { _, session in
            guard session != nil else { return }
            notificationService.pendingSessionTap = nil
            store.settleSession()
            if store.focusSession != nil { nav.openSession(fromOutside: true) } else { nav.clearTheWay(); nav.selectedTab = .miDia }
        }
        .task { await offerNews() }
        .onChange(of: nav.selectedTab) { oldValue, newValue in
            if newValue == .ajustes {
                nav.selectedTab = oldValue == .ajustes ? .miDia : oldValue
                nav.openSettings()
            }
        }
        .onChange(of: notificationService.pendingAdviceTap, initial: true) { _, tap in
            guard let tap else { return }
            notificationService.pendingAdviceTap = nil
            guard store.accepts(tap) else { return }
            nav.openAdvice(tap, tasks: store.tasks)
            FocusTelemetry.record(.adviceOpened)
        }
        .onChange(of: notificationService.pendingTaskTap, initial: true) { _, tap in
            guard let tap else { return }
            notificationService.pendingTaskTap = nil
            guard tap.owner == store.widgetOwner else { return }
            nav.openTask(tap.taskID, tasks: store.tasks)
        }
        .onChange(of: notificationService.pendingNoteTap, initial: true) { _, tap in
            guard let tap else { return }
            notificationService.pendingNoteTap = nil
            guard tap.owner == FocusLocalStore.scopedStorageKey(for: "advice") else { return }
            store.openDayNote(tap.noteID)
            nav.clearTheWay()
            nav.openNova()
            // Si ya hablaron de otra cosa, solo se abre. Con Focus cerrado el toque llega antes que la cuenta: el «sí» espera ahí
            // hasta que pueda salir.
            if tap.accepts, store.awaitsAYes(tap.noteID) { FocusAskInbox.shared.receive(.say(DayNote.yes)) }
        }
        .onChange(of: notificationService.pendingErrandTap, initial: true) { _, errand in
            guard errand != nil else { return }
            notificationService.pendingErrandTap = nil
            nav.openErrands()
        }
        .onChange(of: deskSight, initial: true) { _, sight in store.deskSight = sight }
        .onChange(of: nav.selectedTab) { _, tab in
            guard tab == .nova else { return }
            // Focus está respondiendo, o algo falló: eso es lo que viene a ver.
            if store.isNovaTyping || store.novaErrorMessage != nil || store.novaAccountGateText != nil { nav.conversing = true }
        }
        .onChange(of: notificationService.pendingEventTap, initial: true) { _, tap in
            guard let tap else { return }
            notificationService.pendingEventTap = nil
            let isMine = tap.owner == store.widgetOwner
            guard !tap.isBirthday else { return nav.openBirthdays(isMine ? store.birthdaysDue() : []) }
            nav.openEvent(tap.eventID, events: isMine ? store.events + store.systemEvents : [])
            // «Cómo llegar» desde el aviso: Focus queda en ese día y se abre el camino. Si ya no tiene lugar, queda en el día.
            if tap.wantsRoute, isMine, let event = tap.eventID.flatMap({ (store.events + store.systemEvents).named($0) }), let place = store.destination(of: event) {
                RouteDesk.shared.ask = RouteAsk(place: place, mode: store.trip(to: event)?.mode)
            }
        }
        .opensRoutes()
        .opensReach()
        // «Llamar» o «Escribir» desde el aviso.
        .onChange(of: notificationService.pendingReach, initial: true) { _, tap in
            guard let tap else { return }
            notificationService.pendingReach = nil
            if tap.owner == store.widgetOwner, let who = Reach.of(tap.title) { store.doorAsked = .reach(who) }
        }
        // Lo pidió conversando. Con la app cerrada (Siri) espera a que se abra: recién ahí el iPhone deja abrir otra.
        .onChange(of: scenePhase == .active ? store.doorAsked : nil, initial: true) { _, door in
            guard let door else { return }
            store.doorAsked = nil
            switch door {
            case .reach(let who): ReachDesk.shared.ask = ReachAsk(who: who.who, number: who.number, means: store.usualMeans(for: who))
            case .route(let place, let app, let mode):
                let app = store.app(app.flatMap { OutsideApps.shared.routes.contains($0) ? $0 : nil }, for: mode)
                let another = FocusDataStore.another(place)
                switch store.way(said: another ?? place) {
                case .to(let there): RouteDesk.shared.ask = RouteAsk(place: there, mode: mode, app: app, isWrong: another != nil)
                case .unsaid(let event): RouteDesk.shared.ask = RouteAsk(place: Destination(event.title), mode: mode, app: app, event: event)
                }
            case .next(let app):
                let using = app.flatMap { OutsideApps.shared.routes.contains($0) ? $0 : nil } ?? store.routeApp
                if let next = store.nextStop() { RouteDesk.shared.ask = RouteAsk(place: next.place, app: using) }
                else if app == nil { RouteDesk.shared.ask = RouteAsk(place: Destination(""), app: using) }
                else if let front = (using ?? .maps).front { Task { await OutsideApps.shared.open(front) } }
            case .page(let page): nav.openSettings(page)
            // Ya quedó cambiado al decirlo: no hay nada que abrir.
            case .wish: break
            case .help(let help): nav.help = HelpStart(door: help)
            }
        }
        .modifier(AssistantAnnouncements())
        .modifier(OutsideAsks(nav: nav))
        .onChange(of: deepLinks.pending, initial: true) { _, link in
            guard let link else { return }
            deepLinks.pending = nil
            nav.open(link)
        }
        .overlay(alignment: .top) {
            ZStack(alignment: .top) {
                if let current = toast.current {
                    ToastBanner(toast: current, isLeaving: toast.isLeaving)
                        .padding(.top, 8)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("feedback.toast")
                        .id(current.id)
                        .transition(.page(from: reduceMotion ? .identity : .offset(y: -10)))
                }
            }
            .animation(.easeOut(duration: 0.24), value: toast.current?.id)
        }
    }
}
