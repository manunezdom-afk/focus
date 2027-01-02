import SwiftUI

/// La pestaña Focus: abre en lo que Focus tiene para la persona (`FocusDeskView`) y la conversación
/// está detrás, a un toque. Las dos comparten la barra: lo que se está escribiendo no se pierde al pasar.
/// La conversación abre siempre en lo último que se dijo.
struct NovaView: View {
    @ObservedObject private var look = FocusLook.shared
    @ObservedObject private var clock = DayClock.shared
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft = ""
    @State private var writing = false
    @State private var dictating = false
    @State private var edges = Edges()
    @State private var quickSend: String?
    @State private var shown = Self.page
    @State private var showMemory = false
    @State private var showQuestions = false
    /// La respuesta que llegó mientras miraba la portada: ahí se muestra.
    @State private var arrivedAtDesk: UUID?
    @State private var deskIsQuiet = false

    /// Los mensajes que se dibujan de una vez: así el final siempre está en su lugar.
    private static let page = 30

    /// La tarjeta «No pude terminar» ya dice qué pasó: el mismo texto en un globo, justo encima, se leía dos veces.
    private var days: [ConversationDay] {
        ConversationDay.group(store.novaMessages.suffix(shown).filter { $0.failed != true || $0.content != store.novaErrorMessage })
    }

    /// Mientras Focus trabaja o hay un plan por revisar no se ofrece nada más.
    private var isBusy: Bool {
        store.isNovaTyping || store.novaPendingProposal != nil || store.novaErrorMessage != nil || store.novaAccountGateText != nil
    }

    /// Lo que se agrega al final de la conversación sin ser un mensaje.
    private var extras: [Bool] { [isBusy, store.pendingHilanteInitiative != nil, store.asksAboutCalendarUse, store.sessionEnded, store.cityOffer != nil, store.placeOffer != nil] }

    private var talkedToday: Bool {
        store.novaMessages.last.map { Calendar.current.isDate($0.timestamp, inSameDayAs: clock.today) } ?? false
    }

    private var canAsk: Bool { store.canAskFocus }

    private var turning: Animation? { reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.92) }

    var body: some View {
        NavigationStack(path: $nav.deskPath) {
            ScrollViewReader { proxy in
                ZStack {
                    if nav.conversing {
                        conversation(proxy)
                            .transition(reduceMotion ? .opacity : .page(from: .offset(x: 48)))
                    } else {
                        FocusDeskView(canAsk: canAsk, showsReply: arrivedAtDesk != nil && arrivedAtDesk == store.homeReply?.id,
                                      onAsk: { quickSend = $0 }, onQuiet: { deskIsQuiet = $0 })
                            .transition(reduceMotion ? .opacity : .page(from: .offset(x: -48)))
                    }
                }
                .animation(turning, value: nav.conversing)
                .safeAreaInset(edge: .bottom, spacing: 0) { bar(proxy) }
                // Tocar la pestaña que ya está abierta sube al principio, como en cualquier app.
                .onChange(of: nav.novaOpenings) { _, _ in
                    if !nav.conversing { withAnimation(turning) { proxy.scrollTo(FocusDeskView.top, anchor: .top) } }
                }
                .startsNewDays(at: FocusDeskView.top, in: proxy)
                .onChange(of: nav.deskPath) { _, path in if !path.isEmpty { (showMemory, showQuestions) = (false, false) } }
            }
            .background { FocusAmbientBackground() }
            .navigationTitle(AssistantBrand.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { barItems }
            .redrawn(for: look)
            .navigationDestination(for: FocusDesk.Page.self) { page in
                Group {
                    switch page {
                    case .errands: ErrandsPage(onAsk: leave)
                    case .findings: FindingsPage(canAsk: canAsk, onAsk: leave)
                    case .birthdays: BirthdaysView()
                    case .goals: GoalsView()
                    case .topics: TopicsView()
                    case .help: HelpsPage()
                    default: if let help = page.help { HelpPage(page: help) }
                    }
                }
                .redrawn(for: look)
            }
            .sheet(isPresented: $showMemory) {
                NavigationStack {
                    AboutMeView(onAsk: canAsk ? { showMemory = false; ask($0) } : nil)
                        .toolbar { ToolbarItem(placement: .topBarTrailing) { CloseButton("memory.close") { showMemory = false } } }
                }
            }
            .sheet(isPresented: $showQuestions) { KnowMeView(onAsk: canAsk ? { ask($0) } : nil) }
            .onAppear(perform: consumePrompt)
            .onChange(of: nav.pendingNovaPrompt) { _, _ in consumePrompt() }
            .onChange(of: nav.pendingRequest, initial: true) { _, request in
                guard let request else { return }
                nav.pendingRequest = nil
                showMemory = false
                showQuestions = false
                ask(request)
            }
            .onChange(of: nav.conversing) { _, conversing in
                if conversing { arrivedAtDesk = nil; nav.deskPath = [] }
            }
            .onChange(of: store.isNovaTyping) { was, typing in
                guard was, !typing, !nav.conversing, nav.selectedTab == .nova, let last = store.novaMessages.last, last.role == .nova else { return }
                arrivedAtDesk = last.id
            }
        }
    }

    /// Con un día armado por decidir, lo demás que se puede pedir lo corría hacia arriba y le quitaba la vista.
    private var hasPlanWaiting: Bool { store.pendingHilanteInitiative?.kind == .dayPlan }

    private func conversation(_ proxy: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                #if DEBUG
                HilanteQABadge()
                #endif
                if store.novaMessages.count > shown { earlierButton(proxy) }
                ForEach(days) { day in
                    DaySeparator(day: day.id)
                    ForEach(day.messages) { message in
                        NovaConversationEntry(message: message, isOnScreen: nav.selectedTab == .nova && scenePhase == .active,
                                              canBeJudged: message.role == .nova && store.isDayNote(message.id),
                                              onYes: store.canAccept(message.id) ? { quickSend = DayNote.yes } : nil) {
                            // Sigue a lo que se va escribiendo, salvo que haya subido a leer.
                            if edges.end <= edges.field + 80 { proxy.scrollTo(Self.end, anchor: .bottom) }
                        }
                        .id(message.id)
                    }
                }
                if store.novaMessages.isEmpty { introduction }
                NovaFeedbackView(showLatestReply: false)
                if store.sessionEnded && !store.novaMessages.isEmpty && store.novaAccountGateText == nil { AccountInvitation() }
                else if store.asksAboutCalendarUse && !store.isNovaTyping { CalendarUseQuestion() }
                // Sin conversación de hoy, el día parte con algo que pedir.
                if !talkedToday && !isBusy && canAsk && !hasPlanWaiting {
                    if !store.novaMessages.isEmpty { newDay }
                    FocusStartersView(style: .cards, onPick: pick)
                }
                Color.clear.frame(height: 1).id(Self.end)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { edges.end = $0 }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 20)
        }
        .modifier(ReadableTitleBar())
        .defaultScrollAnchor(store.novaMessages.isEmpty ? .top : .bottom)
        .scrollDismissesKeyboard(.interactively)
        // Al abrirla se ve lo último, también si ya estaba a la vista.
        .onChange(of: nav.novaOpenings, initial: true) { _, _ in
            shown = Self.page
            // Sin nada conversado se empieza por la presentación: en un iPhone chico quedaba cortada.
            if !store.novaMessages.isEmpty || isBusy { showNewest(proxy) }
        }
        .onChange(of: store.novaMessages.last?.id) { _, _ in showNewest(proxy) }
        .onChange(of: store.isNovaTyping) { _, _ in showNewest(proxy) }
        .onChange(of: extras) { _, _ in showNewest(proxy) }
        // Al volver otro día, el saludo del día queda a la vista. Quien subió a leer se queda donde está: eso se mira
        // al salir, porque al volver el saludo nuevo ya corrió el final.
        .onChange(of: scenePhase) { _, phase in if phase == .background { edges.leftAtEnd = edges.isAtEnd } }
        .onChange(of: clock.today) { _, _ in if !clock.changedInHand, edges.leftAtEnd { showNewest(proxy) } }
        .onChange(of: writing) { _, writing in if writing { showNewest(proxy) } }
        .onChange(of: dictating) { _, dictating in if dictating { showNewest(proxy) } }
        // Desde el borde izquierdo se vuelve, como en el resto del iPhone.
        .overlay(alignment: .leading) {
            Color.clear.frame(width: 16).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 12).onEnded { drag in
                    if drag.translation.width > 60, abs(drag.translation.height) < drag.translation.width { nav.conversing = false }
                })
                .accessibilityHidden(true)
        }
        .accessibilityAction(.escape) { nav.conversing = false }
    }

    /// Una sola barra para la portada y la conversación.
    private func bar(_ proxy: ScrollViewProxy) -> some View {
        VStack(spacing: 10) {
            if store.canUndo {
                LastChangeBanner(surface: "nova").padding(.horizontal, 20).transition(.page())
            } else if !writing && !dictating && draft.isEmpty {
                if nav.conversing, !store.askedChoices.isEmpty {
                    AnswerChoices(choices: store.askedChoices) { quickSend = $0 }.transition(.page())
                } else if nav.conversing {
                    if talkedToday && !isBusy && canAsk && !hasPlanWaiting { FocusStartersView(style: .chips, onPick: pick).transition(.page()) }
                } else {
                    // Sin cuenta se ofrece lo que no la necesita: conocerte.
                    FocusStartersView(style: .chips, onlyKnow: !canAsk, hidesStarters: isBusy || (canAsk ? !deskIsQuiet : store.sessionEnded),
                                      onConversation: canAsk || !store.novaMessages.isEmpty ? { nav.conversing = true } : nil, onPick: pick)
                        .transition(.page())
                }
            }
            NovaCaptureField(text: $draft, identifier: "nova", placeholder: nav.conversing ? "Pregunta o pide un plan" : "Pídeme lo que sea",
                             onFocusChange: { writing = $0 }, onDictationChange: { dictating = $0 },
                             isCovered: nav.showSettings || showMemory || showQuestions || !nav.deskPath.isEmpty, quickSend: $quickSend) {
                nav.bar.askedFrom = .nova
                nav.conversing = true
            }
            // Del mismo ancho que en las otras pestañas: al cambiar, la barra se queda quieta.
            .padding(.horizontal, 20)
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
        .focusBottomFade()
        // El campo crece hacia arriba con cada renglón y tapaba lo que se está
        // respondiendo. Quien subió a leer se queda donde está.
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top in
            let wasAtEnd = edges.isAtEnd
            edges.field = top
            if nav.conversing, wasAtEnd, writing || dictating { showNewest(proxy) }
        }
    }

    @ToolbarContentBuilder private var barItems: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if nav.conversing {
                Button { nav.conversing = false } label: {
                    Image(systemName: "chevron.left").foregroundStyle(Theme.Colors.textSecondary)
                }
                .accessibilityLabel("Volver a lo que \(AssistantBrand.displayName) tiene para ti")
                .accessibilityIdentifier("nova.back")
            } else {
                Button { showMemory = true } label: {
                    Image(systemName: "brain.head.profile").foregroundStyle(Theme.Colors.textSecondary)
                }
                .accessibilityLabel("Lo que \(AssistantBrand.displayName) sabe de ti")
                .accessibilityIdentifier("nova.memory")
            }
        }
        ToolbarItem(placement: .principal) {
            Group {
                if nav.conversing {
                    VStack(spacing: 1) {
                        Text(AssistantBrand.displayName).font(.headline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                        // Es letra chica con la conversación pasando por debajo: necesita más contraste que otros grises.
                        Text("Planea, pregunta y decide").font(.caption).foregroundStyle(Theme.Colors.textPrimary.opacity(0.8))
                    }
                } else {
                    HStack(spacing: 7) {
                        FocusOrbits(size: 24)
                        Text(AssistantBrand.displayName).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    }
                }
            }
            // La barra no crece: con letra muy grande las dos líneas se cortarían.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .combine)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { nav.openSettings() } label: {
                Image(systemName: "gearshape").foregroundStyle(Theme.Colors.textSecondary)
            }.accessibilityLabel("Ajustes")
        }
    }

    private func pick(_ starter: FocusStarter) {
        UIApplication.closeKeyboard()
        if starter.id == FocusStarterPlanner.knowID { showQuestions = true }
        else if let scope = store.planScope(for: starter) { nav.openDayPlan(scope) }
        else { quickSend = starter.request }
    }

    /// Las preguntas se cierran y la conversación sigue: el campo no envía nada mientras está tapado.
    private func ask(_ request: String) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            quickSend = request
        }
    }

    /// Desde una de sus páginas: vuelve a la portada y lo manda.
    private func leave(asking request: String) {
        nav.deskPath = []
        ask(request)
    }

    private static let end = "bottom"

    /// Dónde termina la conversación y dónde empieza el campo. Cambian con cada cuadro al
    /// deslizar y nada se dibuja con ellos: por eso no son estado.
    private final class Edges {
        var end = CGFloat.zero, field = CGFloat.infinity
        /// Si se estaba viendo lo último cuando la persona salió de Focus.
        var leftAtEnd = true
        var isAtEnd: Bool { end <= field + 40 }
    }

    private func showNewest(_ proxy: ScrollViewProxy) {
        proxy.scrollTo(Self.end, anchor: .bottom)
        // Lo que recién se agregó todavía no tiene su tamaño: se repite ya medido.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            proxy.scrollTo(Self.end, anchor: .bottom)
        }
    }

    private func earlierButton(_ proxy: ScrollViewProxy) -> some View {
        Button {
            let first = store.novaMessages.suffix(shown).first?.id
            shown += Self.page
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(30))
                if let first { proxy.scrollTo(first, anchor: .top) }
            }
        } label: {
            Text("Ver mensajes anteriores")
                .font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .foregroundStyle(Theme.Colors.focusAccent)
        .accessibilityIdentifier("nova.earlier")
    }

    private var newDay: some View {
        VStack(alignment: .leading, spacing: 16) {
            DaySeparator(day: clock.today)
            Text(store.personName.map { "¿En qué te ayudo, \($0)?" } ?? "¿En qué te ayudo?")
                .font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 12) {
                HilanteLivingMark(phase: .resting, size: 64)
                    .padding(.bottom, 4)
                Text("Planea tu tiempo\nconversando.")
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .font(.title.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("En Hoy anotas algo rápido. Aquí Focus mira tu agenda y tus tareas, te arma un plan y tú decides si se guarda.")
                    .font(.body).foregroundStyle(Theme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Sin cuenta no se puede pedir nada todavía: el lugar de las
            // sugerencias lo ocupa la invitación a crearla.
            if !canAsk && store.novaAccountGateText == nil {
                AccountInvitation()
                // Conocerla no necesita cuenta: lo que conteste sigue con ella cuando entre.
                if !store.sessionEnded { FocusStartersView(style: .cards, onlyKnow: true, onPick: pick) }
            }
        }.padding(.top, 4)
    }

    private func consumePrompt() {
        guard let text = nav.pendingNovaPrompt else { return }
        draft = text
        nav.pendingNovaPrompt = nil
    }
}

extension FocusDataStore {
    /// Sin cuenta, o con la sesión cerrada, no se puede pedir nada: se invita a entrar.
    var canAskFocus: Bool {
        #if DEBUG
        if CommandLine.arguments.contains("--nova-preview-flow") { return true }
        #endif
        return syncCredentials != nil && !sessionEnded
    }

    /// Lo que se puede contestar con un toque a lo último que preguntó Focus hoy. Una cosa a la vez: con algo por aplicar, eso primero.
    var askedChoices: [String] {
        guard canAskFocus, !isNovaTyping, novaWaitingText == nil, novaErrorMessage == nil, novaAccountGateText == nil, novaPendingProposal == nil,
              let last = novaMessages.last, last.role == .nova, last.failed != true, !isErrand(last.id),
              Calendar.current.isDate(last.timestamp, inSameDayAs: NovaResponder.referenceNow) else { return [] }
        return AskedChoices.read(last.content.ownClock)
    }
}

/// Las respuestas de lo que Focus acaba de preguntar, sobre la barra: se toca una y sale.
struct AnswerChoices: View {
    let choices: [String]
    let onPick: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(choices, id: \.self) { choice in
                    Button { onPick(choice) } label: {
                        Text(choice)
                            .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent).lineLimit(1)
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .background(Theme.Colors.focusAccentSoft, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Se lo respondes a Focus")
                    .accessibilityIdentifier("nova.answer")
                }
            }
            .padding(.horizontal, 20)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nova.answers")
    }
}

/// Los mensajes de un mismo día, seguidos.
struct ConversationDay: Identifiable, Equatable {
    let id: Date
    var messages: [NovaMessage]

    static func group(_ messages: some Sequence<NovaMessage>, calendar: Calendar = .current) -> [ConversationDay] {
        messages.reduce(into: []) { days, message in
            let day = calendar.startOfDay(for: message.timestamp)
            // Un reloj que retrocedió no abre dos veces el mismo día.
            if let last = days.last, day <= last.id { days[days.count - 1].messages.append(message) }
            else { days.append(ConversationDay(id: day, messages: [message])) }
        }
    }

    /// «Hoy», «Ayer» o «Lunes 21 de diciembre». El año, solo si queda lejos: en enero, «Jueves 31 de diciembre» se entiende.
    static func title(_ day: Date, now: Date, calendar: Calendar = .current) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "Hoy" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(day, inSameDayAs: yesterday) { return "Ayer" }
        let format = DateFormatter()
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        format.locale = Locale(identifier: "es")
        let isNear = calendar.isDate(day, equalTo: now, toGranularity: .year) || abs(calendar.days(from: now, to: day)) <= 180
        format.dateFormat = isNear ? "EEEE d 'de' MMMM" : "d 'de' MMMM 'de' yyyy"
        let text = format.string(from: day)
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

private struct DaySeparator: View {
    let day: Date
    /// Sin esto, con la conversación abierta desde ayer, lo de ayer seguía bajo «Hoy»: nada de lo que recibe cambia.
    @ObservedObject private var clock = DayClock.shared

    var body: some View {
        Text(ConversationDay.title(day, now: clock.today))
            .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
            .frame(maxWidth: .infinity)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("nova.day")
    }
}

/// Lo que se le puede pedir a Focus ahora, con un toque.
struct FocusStartersView: View {
    enum Style { case cards, chips }
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var memory = NovaMemoryStore.shared
    let style: Style
    var onlyKnow = false
    /// Solo «Conversación», sin nada que pedir.
    var hidesStarters = false
    /// En la portada, el primer botón lleva a la conversación.
    var onConversation: (() -> Void)?
    /// En Hoy, con el día libre: va primero, y las demás son menos.
    var first: FocusStarter?
    /// En Hoy no se ofrece nada de otro día.
    var isToday = false
    var showsSymbols = true
    let onPick: (FocusStarter) -> Void

    private var starters: [FocusStarter] {
        let unknown = store.settings.novaMemoryEnabled ? AboutMe(memory.activeMemories).missing.count : nil
        if onlyKnow { return [FocusStarterPlanner.know(unknown)].compactMap { $0 } }
        return [first].compactMap { $0 } + FocusStarterPlanner.starters(
            tasks: store.tasks, events: store.events + store.systemEvents,
            unknown: unknown,
            now: NovaResponder.referenceNow, limit: first != nil ? 2 : style == .chips ? FocusStarterPlanner.limit : 3, isFree: isToday, onlyToday: isToday)
    }

    var body: some View {
        switch style {
        case _ where onConversation == nil && (hidesStarters || starters.isEmpty): EmptyView()
        case .cards:
            VStack(spacing: 0) {
                ForEach(Array(starters.enumerated()), id: \.element.id) { index, starter in
                    if index > 0 { FocusDivider.row(54) }
                    card(starter)
                }
            }
            .padding(.vertical, 4)
            .focusPanel()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("nova.starters")
        case .chips:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let onConversation {
                        Button(action: onConversation) { chipLabel("Conversación", "bubble.left.and.bubble.right") }
                            .buttonStyle(.plain)
                            .accessibilityHint("Abre lo que has hablado con Focus")
                            .accessibilityIdentifier("desk.conversation")
                    }
                    if !hidesStarters { ForEach(starters) { chip($0) } }
                }
                .padding(.horizontal, 20)
            }
            // Con la letra más grande, «Conversación» no cabía a lo ancho de un iPhone SE.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("nova.starters")
        }
    }

    private func card(_ starter: FocusStarter) -> some View {
        Button { onPick(starter) } label: {
            HStack(spacing: 14) {
                Image(systemName: starter.symbol)
                    .font(.body.weight(.light)).foregroundStyle(Theme.Colors.focusAccent)
                    .iconColumn()
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(starter.title).font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    Text(starter.reason).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("nova.starter.\(starter.id)")
    }

    private func chip(_ starter: FocusStarter) -> some View {
        Button { onPick(starter) } label: { chipLabel(starter.title, starter.symbol) }
            .buttonStyle(.plain)
            .accessibilityHint(starter.reason)
            .accessibilityIdentifier("nova.starter.\(starter.id)")
    }

    private func chipLabel(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: 7) {
            if showsSymbols { Image(systemName: symbol).foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true) }
            Text(title)
        }
            .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
            .lineLimit(1)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(Theme.Colors.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.Colors.border, lineWidth: 0.5))
            .contentShape(Capsule())
            // Con la letra más grande no cabría entero en la pantalla.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

private struct NovaConversationEntry: View {
    let message: NovaMessage
    var isOnScreen = false
    /// Lo escribió Focus por su cuenta: la persona puede decir si le sirve.
    var canBeJudged = false
    /// Ofrece algo y todavía se puede aceptar.
    var onYes: (() -> Void)?
    var onGrow: () -> Void = {}
    @Environment(\.openURL) private var openURL

    var body: some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 28)
                Group {
                    if let photo = PhotoNote.parse(message.content) {
                        PhotoBubble(note: photo.note, text: photo.text)
                    } else {
                        OwnMessageText(content: message.content)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                HilanteLivingMark(phase: message.actionLabels.isEmpty ? .resting : .ready, size: 28)
                VStack(alignment: .leading, spacing: 12) {
                    if !message.actionLabels.isEmpty {
                        NovaSavedActionsView(labels: message.actionLabels)
                    }
                    // Lo que ya dice el recibo no se repite debajo.
                    if let letter = message.letter {
                        LetterCard(letter: letter) {
                            LiveReply(content: letter.text, isArriving: isOnScreen && LiveReplyPace.isArriving(message), onGrow: onGrow) {
                                HilanteText(content: letter.text, words: $0)
                            }
                        }
                    } else if message.actionLabels != [message.content] {
                        let text = message.textBesideReceipt.ownClock
                        LiveReply(content: text, isArriving: isOnScreen && LiveReplyPace.isArriving(message), onGrow: onGrow) {
                            HilanteText(content: text, words: $0)
                        }
                    }
                    if message.source != nil || canBeJudged {
                        VStack(alignment: .leading, spacing: 0) {
                            if let onYes {
                                Button(action: onYes) { Text(DayNote.yes).deskPill() }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("daynote.yes")
                            }
                            if let source = message.source { WebSourceLink(source: source) }
                            if canBeJudged { NoteOpinionBar(noteID: message.id) }
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(AssistantBrand.displayName)
            // Pulsación larga: copiar o reportar la respuesta (guía 1.2).
            .contextMenu {
                Button("Copiar", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = WebLinks.spelledOut(in: message.content).ownClock
                }
                Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                    openURL(HilanteReport.mailURL(for: message.content))
                }
            }
            .accessibilityAction(named: HilanteReport.actionTitle) {
                openURL(HilanteReport.mailURL(for: message.content))
            }
            .accessibilityIdentifier("nova.reply")
        }
    }
}

/// Lo que escribió la persona. Si es muy largo se ve el comienzo, para que la respuesta quede cerca, y el resto a un toque.
private struct OwnMessageText: View {
    private let content: String
    @State private var isWhole = false

    init(content: String) { self.content = FocusDesk.shown(content) }

    private var isLong: Bool { content.utf16.count > 700 || content.utf8.reduce(0) { $1 == 10 ? $0 + 1 : $0 } > 14 }

    var body: some View {
        let isLong = isLong
        VStack(alignment: .leading, spacing: 4) {
            Text(content).font(.body).foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(isLong && !isWhole ? 9 : nil)
                .textSelection(.enabled)
                .accessibilityLabel("Tú: \(content)")
            if isLong {
                // De una vez: animado, el globo crecía o se achicaba vacío y el texto llegaba después.
                Button { isWhole.toggle() } label: {
                    Text(isWhole ? "Ver menos" : "Ver completo").contentTransition(.identity)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                        .focusTapTarget()
                }
                .buttonStyle(.plain)
                .padding(.bottom, -10)
                .accessibilityIdentifier("nova.own.whole")
            }
        }
    }
}

/// Lo que pasa por debajo del título no se mezcla con él. Al principio no hay nada debajo, y en iOS 27
/// la franja se veía igual. Va en todo lo que se desliza bajo una barra: sin él, en iOS 27 el texto se leía entre los botones.
struct ReadableTitleBar: ViewModifier {
    @State private var isOverContent = false

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(isOverContent ? .hard : .soft, for: .top)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { _, isOver in isOverContent = isOver }
        } else { content }
    }
}

/// El plan por aprobar, como se vería en la agenda: por día, con hora y color.
private struct ProposalPlanView: View {
    /// Lo secundario del plan, legible sobre la tarjeta en claro y en oscuro.
    static let quiet = Theme.Colors.textPrimary.opacity(0.9)
    let days: [ProposalDay]
    let today: Date
    /// Las que la persona sacó.
    var leftOut: Set<Int> = []
    /// Con varias, cada una se saca o se vuelve a sumar.
    var onToggle: ((Int) -> Void)?
    /// Las horas van en una columna tan ancha como la más larga: «10:00 p. m.» ocupa el doble que «16:00».
    private var widestHour: String? {
        days.flatMap(\.lines).flatMap { [$0.start, $0.end].compactMap { $0 } }.map { NotificationCopy.clock($0) }.max { $0.count < $1.count }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(days) { day in
                VStack(alignment: .leading, spacing: 12) {
                    if let heading = day.heading(among: days, now: today) {
                        Text(heading)
                            .font(.footnote.weight(.semibold)).foregroundStyle(Self.quiet)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(day.lines) { line in
                        let isIn = !leftOut.contains(line.id)
                        HStack(alignment: .top, spacing: 12) {
                            ProposalLineRow(line: line, widestHour: widestHour).opacity(isIn ? 1 : 0.42)
                            if let onToggle {
                                Button { onToggle(line.id) } label: {
                                    Image(systemName: isIn ? "checkmark.circle.fill" : "circle").font(.body)
                                        .foregroundStyle(isIn ? Theme.Colors.focusAccent : Self.quiet.opacity(0.7))
                                        .contentTransition(.symbolEffect(.replace))
                                        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                                        // Se ve chico y se toca con holgura, sin separar las filas.
                                        .contentShape(Rectangle().inset(by: -12))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(line.title)
                                .accessibilityValue(isIn ? "Va" : "No va")
                                .accessibilityHint(isIn ? "Lo saca de la propuesta" : "Lo suma otra vez")
                                .accessibilityIdentifier("nova.line.\(line.id)")
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ProposalLineRow: View {
    let line: ProposalLine
    let widestHour: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var hourWidth: CGFloat = 46

    private var tint: Color { line.kind == .removal ? Theme.Colors.danger : line.art?.color(or: typeColor) ?? typeColor }
    private var typeColor: Color { line.section?.color ?? Theme.Colors.focusAccent }
    private var symbol: String {
        switch line.kind {
        case .task: return "circle"
        case .change: return "arrow.triangle.2.circlepath"
        case .removal: return "trash"
        case .event, .other: return "arrow.right"
        }
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        layout {
            if dynamicTypeSize.isAccessibilitySize {
                HStack(spacing: 12) {
                    drawing
                    if let hours = line.hours { Text(hours).foregroundStyle(tint) }
                }
            } else {
                ZStack(alignment: .topLeading) {
                    if let widestHour { Text(widestHour).monospacedDigit().fixedSize().hidden() }
                    leading
                }
                .frame(minWidth: hourWidth, alignment: .leading)
                if line.art == nil { Capsule().fill(tint).frame(width: 3) } else { drawing }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(line.title).fontWeight(.medium).foregroundStyle(Theme.Colors.textPrimary)
                    .strikethrough(line.kind == .removal, color: ProposalPlanView.quiet)
                if let detail = line.detail {
                    Text(detail).font(.footnote).foregroundStyle(ProposalPlanView.quiet)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([line.spokenHours, line.title, line.detail].compactMap { $0 }.joined(separator: ", "))
    }

    @ViewBuilder private var drawing: some View {
        if let art = line.art {
            ActivityArtView(art: art, tint: tint, size: 20)
        }
    }

    @ViewBuilder private var leading: some View {
        if let start = line.start {
            VStack(alignment: .leading, spacing: 2) {
                Text(NotificationCopy.clock(start)).foregroundStyle(Theme.Colors.textPrimary)
                if let end = line.end {
                    Text(NotificationCopy.clock(end)).font(.footnote).foregroundStyle(ProposalPlanView.quiet)
                }
            }
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        } else {
            // El color de la actividad lo lleva su dibujo, al lado.
            Image(systemName: symbol).foregroundStyle(line.kind == .removal ? Theme.Colors.danger : Theme.Colors.focusAccent)
        }
    }
}

private struct NovaSavedActionsView: View {
    var labels: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Colors.success).accessibilityHidden(true)
                Text(labels.count == 1 ? "Guardado en Focus" : "Guardados en Focus")
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .font(.caption)
            ForEach(Array(labels.enumerated()), id: \.offset) { _, label in
                HStack(spacing: 10) {
                    // Solo el nombre: el día y la hora que siguen no dicen de qué es.
                    if !label.hasPrefix("Recordaré"), let art = ActivityArt.recognize(label.components(separatedBy: " · ")[0]) {
                        ActivityArtView(art: art, tint: art.color(or: Theme.Colors.focusAccent), size: 20)
                    }
                    Text(OwnClock.label(label)).fontWeight(.medium).foregroundStyle(Theme.Colors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.font(.subheadline)
            }
        }
        .padding(12)
        .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Puerta de captura única: preserva el borrador, pide consentimiento cuando
/// corresponde y usa el mismo ejecutor tanto en Hoy como en Nova.
struct NovaCaptureField: View {
    @EnvironmentObject private var store: FocusDataStore
    @Binding var text: String
    var identifier: String
    var placeholder: String
    /// Solo el campo de Hoy: es donde aterriza quien vuelve de iniciar sesión.
    var restoresCarriedDraft = false
    /// Cada vez que este número cambia, el campo toma el cursor (lo pide el
    /// «+» de un widget).
    var focusRequests = 0
    /// Igual, pero empieza a escuchar.
    var dictationRequests = 0
    /// Igual, pero pide una foto.
    var photoRequests = 0
    var onFocusChange: (Bool) -> Void = { _ in }
    var onDictationChange: (Bool) -> Void = { _ in }
    /// Otra pantalla de Focus tapa el campo: ahí no se dicta.
    var isCovered = false
    /// Hoy, Tareas y Agenda comparten el texto: solo la barra que se ve lo repone y cuida su copia.
    var isInCharge = true
    /// Un pedido de un toque: sale por la misma puerta y no toca el borrador.
    var quickSend: Binding<String?> = .constant(nil)
    var onSend: () -> Void
    @State private var focused = false
    @State private var inputHeight: CGFloat = 40
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var dictation = FieldDictation()
    @State private var draftKeptAt = Date.distantPast
    /// Un mensaje falló mientras se dictaba: vuelve al campo al terminar, si quedó libre.
    @State private var failedMeanwhile = false
    /// Lo último que se envió desde este campo.
    @State private var sentHere: String?
    @State private var showConsent = false
    @State private var consentGeneration: UUID?
    @State private var pendingText: String?
    @State private var photoSource: PhotoSource?

    private let maxLength = NovaService.maximumMessageLength
    private var length: Int { text.utf16.count }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Ya se tocó «Enviar» y espera a que Focus termine de responder.
    private var waiting: Bool { !trimmed.isEmpty && store.novaWaitingText == trimmed }
    private var canSend: Bool { !trimmed.isEmpty && length <= maxLength && !waiting }
    private var composerLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 4))
    }

    // En partes: junta, esta vista no compila en los Mac más lentos.
    var body: some View {
        fieldWithState
            // Una hoja encima no hace desaparecer esta vista: el micrófono seguía escuchando detrás.
            .onChange(of: isCovered) { _, covered in if covered { dictation.leave(.leftScreen) } }
            .onChange(of: store.novaLastFailedInput) { failed, current in
                // Se corrigió y se envió desde el otro campo: aquí quedaba la copia sin corregir, lista para enviarse.
                if current == nil, store.isNovaTyping, trimmed == failed, sentHere != failed { empty() } else { restoreFailedMessage() }
            }
            // Lo que había fallado ya salió, desde la tarjeta o desde el otro campo.
            .onChange(of: store.novaRetriedText) { _, sent in
                guard let sent else { return }
                if trimmed == sent { empty() } else { dictation.forgetOriginal(sent) }
            }
            .onChange(of: store.novaWaitingText) { waited, current in
                if current == nil, let waited, waited == trimmed, waited == store.novaWaitingTextSent { empty() }
            }
            .sheet(isPresented: $showConsent, onDismiss: {
                guard consentGeneration == store.accountGeneration else { return }
                consentGeneration = nil
                store.cancelNovaConsentRequest()
                pendingText = nil
            }) {
                let generation = consentGeneration
                NovaAIConsentSheet {
                    guard let generation, generation == store.accountGeneration,
                          store.novaConsentPendingText != nil else {
                        showConsent = false
                        return
                    }
                    store.grantAIConsent()
                    if trimmed == pendingText { empty() }
                    pendingText = nil
                    showConsent = false
                    store.resumeNovaMessageAfterConsent()
                } onDecline: {
                    guard let generation, generation == store.accountGeneration else { return }
                    store.cancelNovaConsentRequest()
                    pendingText = nil
                    showConsent = false
                }
            }
    }

    private var fieldWithState: some View {
        field
            .readsPhotos($photoSource) { submit($0, keepsDraft: true) }
            .onChange(of: focused) { _, value in
                onFocusChange(value)
                if value { prepareAssistant() }
            }
            .onChange(of: focusRequests) { _, _ in focused = true }
            .onChange(of: dictationRequests) { _, _ in if !dictation.isActive, !waiting { dictate() } }
            .onChange(of: photoRequests) { _, _ in photoSource = .ask }
            .onChange(of: quickSend.wrappedValue) { _, value in
                guard let value else { return }
                quickSend.wrappedValue = nil
                dictation.stop()
                submit(value, keepsDraft: true)
            }
            .onChange(of: dictation.isActive) { _, active in onDictationChange(active) }
            .onChange(of: store.accountGeneration) { _, _ in
                // Lo que se estaba dictando era de la otra cuenta.
                dictation.cancel()
                dictation.dismissMessage()
                focused = false
                text = ""
                pendingText = nil
                consentGeneration = nil
                showConsent = false
                restoreCarriedDraft()
            }
            .onAppear(perform: restoreCarriedDraft)
            .onDisappear { dictation.leave(.leftScreen) }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .background else { return }
                // Primero se cierra el micrófono. Lo que falta por llegar lo guarda `hear`.
                dictation.leave(.background)
                store.keepDraft(text, in: identifier)
                FocusLocalStore.flush()
            }
            .onChange(of: text) { _, value in
                store.noteText(value, in: identifier)
                guard !dictation.isActive else {
                    // Mientras se dicta, la copia se guarda de a poco (`hear`). Lo que puso otra
                    // parte de la pantalla (un ejemplo) manda: se deja de escuchar.
                    if value != dictation.shown.text, text != dictation.shown.text { dictation.typed() }
                    return
                }
                if isInCharge, let kept = store.unsentDraft(in: identifier), kept != value { store.keepDraft("", in: identifier) }
            }
            .onChange(of: store.novaAccountGateText) { previous, current in
                // Al guardarlo como pendiente el texto ya tiene su lugar.
                guard current == nil, store.novaLastFailedInput == nil, let previous else { return }
                if trimmed == previous { empty() } else { dictation.forgetOriginal(previous) }
            }
            .task {
                // Ready speech recognition while the screen is idle, so the first
                // tap on the microphone starts to listen without a pause.
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                NovaLiveService.prepare()
            }
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                if DictationRow.isNeeded(dictation) { DictationRow(dictation).transition(.opacity) }
                composerLayout {
                    input
                    controls
                }
            }
            // La línea de arriba aparece dentro de la tarjeta, nunca por fuera mientras crece.
            .clipped()
            .focusSurface(radius: 26, padding: 8)
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(focused || dictation.isActive ? Theme.Colors.focusAccent.opacity(0.7) : .clear, lineWidth: 1)
            }
            .animation(reduceMotion ? nil : .snappy(duration: 0.26), value: DictationRow.isNeeded(dictation))
            if waiting {
                Text("Lo envío apenas termine de responderte.")
                    .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            } else if length > maxLength {
                Text("Haz tu mensaje un poco más corto: puedo leer hasta \(maxLength.formatted(.number.locale(Locale(identifier: "es_CL")))) letras de una vez.")
                    .font(.caption).foregroundStyle(Theme.Colors.danger)
            } else if length > maxLength - 400 {
                Text("\(length)/\(maxLength)")
                    .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var input: some View {
        HilanteTextInput(text: text, focused: focused,
                         onTextChange: {
                             if waiting { store.holdWaitingMessage() }
                             dictation.dismissMessage()
                             text = $0; store.forgetCarriedDraft(); prepareAssistant()
                         },
                         onFocusChange: { focused = $0 },
                         height: $inputHeight,
                         placeholder: dictation.isActive ? FieldDictation.hint : placeholder,
                         identifier: "\(identifier).input",
                         accessibilityLabel: dictation.isActive ? "Lo que vas dictando" : "Escribe a Focus",
                         dictation: dictation)
            .transaction { $0.animation = nil }
            .frame(height: inputHeight, alignment: .top)
            // Al crecer la tarjeta, el texto se queda en su lugar de la pantalla.
            .geometryGroup()
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
    }

    private var controls: some View {
        HStack(spacing: 4) {
            // Con algo escrito deja su lugar al texto.
            if text.isEmpty, !dictation.isActive {
                PhotoButton(identifier: "\(identifier).photo", source: $photoSource)
            }
            DictationButton(dictation: dictation, identifier: "\(identifier).voice", start: dictate)
                .disabled(waiting || dictation.phase == .finishing)
            if dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Button(action: submit) {
                Image(systemName: "arrow.up").font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(canSend ? Color.white : Theme.Colors.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(canSend ? Theme.Colors.actionFill : Theme.Colors.surfaceHigh, in: Circle())
            }
            .buttonStyle(.plain).disabled(!canSend || dictation.isSending)
            .accessibilityLabel("Enviar a \(AssistantBrand.displayName)").accessibilityIdentifier("\(identifier).send")
        }
    }

    /// Lo que la persona escribió antes de crear su cuenta la espera aquí. Se
    /// lee sin consumirlo: el cambio de cuenta llega justo después de que la
    /// pantalla aparece y limpia el campo, y entonces hay que reponerlo.
    private func restoreCarriedDraft() {
        guard text.isEmpty else { return }
        if let kept = store.unsentDraft(in: identifier) { text = kept }
        else if restoresCarriedDraft, let carried = store.carriedDraft { text = carried }
    }

    /// Con el teclado abierto manda lo que se ve en el campo: para vaciarlo hay que cerrarlo.
    private func empty() {
        // Solo se vacía si nada nuevo se alcanzó a dictar: seguir escuchando lo traería de vuelta.
        dictation.cancel()
        dictation.dismissMessage()
        focused = false
        clear()
    }

    /// El campo y la pantalla se vacían a la vez: si no, lo enviado seguía un instante, cortado, junto a la espera.
    private func clear() {
        dictation.input?.clear()
        text = ""
    }

    /// Lo que no se pudo enviar vuelve al campo, si está libre.
    private func restoreFailedMessage() {
        guard let failed = store.novaLastFailedInput else { return }
        failedMeanwhile = dictation.isActive
        // Lo leído en una foto se reintenta desde su tarjeta: en el campo sería un montón de texto ajeno.
        guard isInCharge, text.isEmpty, !dictation.isActive, PhotoNote.parse(failed) == nil else { return }
        // Con el teclado abierto el texto volvía sin que se viera.
        focused = false
        text = failed
    }

    /// Deja lista la conexión mientras se escribe, para que responder tarde menos.
    private func prepareAssistant() {
        guard store.syncCredentials != nil, !store.sessionEnded, NovaAIConsent.granted else { return }
        Task { await NovaService.RuntimeCheck.shared.prepare() }
    }

    private func dictate() {
        prepareAssistant()
        store.forgetCarriedDraft()
        let account = store.accountGeneration
        // Un poco antes del máximo: así las últimas palabras caben y se puede enviar.
        dictation.start(in: text, limit: maxLength - 150) { event in
            guard account == store.accountGeneration else { return }
            hear(event)
        }
    }

    private func hear(_ event: FieldDictation.Event) {
        switch event {
        case .wrote(let words):
            text = words
            // Por si iOS cierra la app antes de terminar.
            guard Date().timeIntervalSince(draftKeptAt) > 5 else { return }
            draftKeptAt = Date()
            store.keepDraft(words, in: identifier)
        case .ended:
            // Con Focus o su pantalla ocultas la copia se queda: iOS puede cerrar la app, y al entrar
            // con la cuenta la pantalla es otra.
            let isHidden = dictation.hasLeft || UIApplication.shared.applicationState == .background
            store.keepDraft(isHidden ? dictation.shown.text : "", in: identifier)
            if isHidden { FocusLocalStore.flush() }
            if failedMeanwhile { restoreFailedMessage() }
        case .send(let words):
            text = words
            submit(words)
            if text.isEmpty { store.keepDraft("", in: identifier) }
        }
    }

    private func submit() {
        // Aún no alcanza a escuchar: se envía lo que ya estaba escrito.
        if dictation.phase == .opening { dictation.cancel() }
        if dictation.isActive { dictation.send() } else { submit(text) }
    }

    private func submit(_ text: String, keepsDraft: Bool = false) {
        // El micrófono del teclado también junta dos números («entre 1:02»): se manda lo que se dijo.
        let value = SaidPairs.apart(text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf16.count <= maxLength, store.novaWaitingText != value else { return }
        focused = false
        // Lo enviado puede abrir una hoja («organízame el día»), y al cerrarla iOS repone el teclado que encontró abierto.
        if !keepsDraft { dictation.input?.leave() }
        // Y el campo queda igual, por si tiene que esperar o no se puede enviar.
        if !keepsDraft, value != trimmed { self.text = value }
        guard !store.isNovaTyping else { return store.sendNovaMessageWhenFree(value) }
        send(value, keepsDraft: keepsDraft)
    }

    private func send(_ value: String, keepsDraft: Bool) {
        sentHere = value
        dictation.dismissMessage()
        onSend()
        #if DEBUG
        if HilantePresentationFixture.submitIfNeeded(in: store, text: value) {
            if !keepsDraft { clear() }
            return
        }
        #endif
        store.sendNovaMessage(value)
        if store.novaConsentPendingText == value {
            pendingText = value
            consentGeneration = store.accountGeneration
            showConsent = true
        } else if store.novaLastFailedInput != value, !keepsDraft {
            clear()
        }
    }
}

/// Lo que se puede hacer con una respuesta dejándola apretada, o con VoiceOver.
private struct ReplyActions: ViewModifier {
    @Environment(\.openURL) private var openURL
    let reply: NovaMessage
    let onHide: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityAction(named: "Ocultar", onHide)
            .accessibilityAction(named: HilanteReport.actionTitle) { openURL(HilanteReport.mailURL(for: reply.content)) }
            .contextMenu {
                Group {
                    Button("Ocultar", systemImage: "eye.slash", action: onHide)
                    Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                        openURL(HilanteReport.mailURL(for: reply.content))
                    }
                }
                .labelStyle(.automatic)
            }
    }
}

/// Mismo estado de progreso, propuesta y recuperación en ambas superficies.
struct NovaFeedbackView: View {
    @EnvironmentObject private var store: FocusDataStore
    /// Una propuesta o un mensaje de ayer se va solo, y un plan dice «hoy» del día que es.
    @ObservedObject private var clock = DayClock.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager
    @ObservedObject private var plus = PlusStore.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.focusSignIn) private var focusSignIn
    @State private var progressStartedAt = Date()
    var showLatestReply: Bool
    /// En Tareas, Agenda o la portada de Focus: solo la respuesta a lo que se pidió ahí.
    var tab: MainTab?

    /// Lo que Focus propone se decide en la conversación, donde ya está escrito. En Hoy tiene su lugar debajo del día.
    private var initiative: HilanteInitiative? { showLatestReply || tab != nil ? nil : store.pendingHilanteInitiative }

    private var surface: MainTab { tab ?? (showLatestReply ? .miDia : .nova) }

    private var isSurfaceActive: Bool { scenePhase == .active && nav.selectedTab == surface }

    var body: some View {
        // Todas estas tarjetas se reemplazan unas a otras, y en la conversación también las tapa lo que se acaba de enviar.
        VStack(alignment: .leading, spacing: 16) {
            if store.isNovaTyping {
                progress.transition(.givesItsPlace)
            } else if showLatestReply, store.novaPendingProposal == nil, store.novaErrorMessage == nil,
                      let reply = store.homeReply {
                Group {
                    if store.isPassing(reply) {
                        Group { if reply.actionLabels.isEmpty { replyCard(reply) } else { notice(reply) } }
                            .modifier(PassingNotice(seconds: secondsToRead(reply), isInSight: isSurfaceActive && !voiceOver) {
                                withAnimation(reduceMotion ? nil : .smooth(duration: 0.38)) { store.retireNotice(reply.id) }
                            })
                    } else {
                        replyCard(reply)
                    }
                }
                // Lo que se está leyendo no se va por una sincronización ni porque venció.
                .onAppear { store.setHomeReplyReading(reply.id, reading: isSurfaceActive, on: surface) }
                .onDisappear { store.setHomeReplyReading(reply.id, reading: false, on: surface) }
                .onChange(of: isSurfaceActive) { _, active in store.setHomeReplyReading(reply.id, reading: active, on: surface) }
                .id(reply.id)
                .transition(.givesItsPlace)
            }
            if let offer = store.cityOffer, !store.isNovaTyping, store.novaPendingProposal == nil, store.novaErrorMessage == nil,
               !showLatestReply || store.homeReply != nil {
                CityOfferCard(offer: offer).transition(.givesItsPlace)
            }
            if let awaiting = store.placeAwaiting, !store.isNovaTyping, store.novaPendingProposal == nil, store.novaErrorMessage == nil,
               !showLatestReply || store.homeReply != nil {
                PlaceOfferCard(alert: awaiting.alert, need: awaiting.need).transition(.givesItsPlace)
            }
            if let proposal = store.novaPendingProposal {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Propuesta por revisar", systemImage: "square.and.pencil")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    if proposal.needsSummary { HilanteText(content: proposal.summary.ownClock, compact: true) }
                    if proposal.lines.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(proposal.actionLabels.enumerated()), id: \.offset) { _, label in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "arrow.right").foregroundStyle(Theme.Colors.focusAccent)
                                        .accessibilityHidden(true)
                                    Text(HilanteText.inline(OwnClock.show(label, certain: true))).foregroundStyle(Theme.Colors.textPrimary)
                                }.font(.subheadline)
                            }
                        }
                    } else {
                        ProposalPlanView(days: ProposalDay.group(proposal.lines), today: clock.today, leftOut: proposal.leftOut, onToggle: !proposal.canLeaveOut ? nil : { id in
                            HapticManager.shared.tick()
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { store.toggleProposalLine(id) }
                        })
                    }
                    proposalControls(proposal)
                }
                .padding(16)
                // Lisa: el degradado de la pantalla no pasa por detrás de las letras.
                .background(Theme.Colors.surfaceTinted, in: RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous).strokeBorder(Theme.Colors.focusAccent.opacity(0.25), lineWidth: 1))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("nova.proposal")
                .contextMenu {
                    Button(HilanteReport.actionTitle, systemImage: "flag", role: .destructive) {
                        openURL(HilanteReport.mailURL(for: ([proposal.summary] + proposal.actionLabels).joined(separator: "\n")))
                    }
                    .labelStyle(.automatic)
                }
            }
            if !store.isNovaTyping, store.novaPendingProposal == nil, let initiative {
                initiativeCard(initiative)
                    .id(initiative.id)
                    .transition(.givesItsPlace)
            }
            if let error = store.novaErrorMessage {
                if let back = NovaQuotaDetails.afterOutOfMessages(error) { limitCard(back) } else { errorCard(error) }
            }
            if let pending = store.novaAccountGateText { accountGateCard(pending) }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: store.homeReply?.id)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: initiative?.id)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: store.cityOffer)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: store.placeOffer)
        // Esas animaciones son para lo que cambia adentro. El mensaje recién enviado empuja todo esto hacia abajo, y sin
        // esto la espera bajaba deslizándose por encima de él.
        .geometryGroup()
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if showLatestReply, !store.isNovaTyping, store.novaPendingProposal == nil,
               store.novaErrorMessage == nil, let reply = store.homeReply {
                Button { dismissReply(reply.id) } label: { Label("Ocultar", systemImage: "eye.slash") }
                    .buttonStyle(.automatic).labelStyle(.automatic)
                    .tint(Theme.Colors.focusAccent)
                    .accessibilityIdentifier("capture.hide")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func dismissReply(_ id: UUID) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) {
            if store.dismissHomeReply(id) { HapticManager.shared.tick() }
            else { toast.show(.warning("No pude ocultar la tarjeta. Inténtalo de nuevo.")) }
        }
    }

    /// Con las letras más grandes ocupa varios renglones.
    private func secondsToRead(_ reply: NovaMessage) -> Double { reply.secondsOnScreen * (dynamicTypeSize.isAccessibilitySize ? 1.7 : 1) }

    /// Lo que quedó guardado, de una mirada: lo completo está en la conversación, y se abre al tocarlo.
    private func notice(_ reply: NovaMessage) -> some View {
        HStack(alignment: .center, spacing: 12) {
            HilanteLivingMark(phase: .ready, size: 32).leavesRoomForWords()
            VStack(alignment: .leading, spacing: 2) {
                Text(reply.savedTitle)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityIdentifier("capture.done")
                savedLines(reply, font: .subheadline)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .focusPanel()
        .contentShape(Rectangle())
        .onTapGesture { nav.openNova() }
        .modifier(ReplyActions(reply: reply, onHide: { dismissReply(reply.id) }))
        .accessibilityAction(named: "Ver la conversación") { nav.openNova() }
    }

    /// Qué quedó guardado y cuándo va a avisar.
    @ViewBuilder private func savedLines(_ reply: NovaMessage, font: Font) -> some View {
        ForEach(Array(reply.actionLabels.prefix(2).enumerated()), id: \.offset) { index, label in
            Text(OwnClock.label(label))
                .font(font).foregroundStyle(Theme.Colors.textPrimary)
                // Una edición dice la hora nueva y la anterior: se lee entera, también con letra muy grande.
                .lineLimit(dynamicTypeSize >= .xLarge ? nil : 5)
                .accessibilityIdentifier(index == 0 ? "capture.result" : "capture.result.additional")
        }
        if reply.actionLabels.count > 2 {
            Text("Y \(reply.actionLabels.count - 2) más")
                .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
        }
        if let notes = reply.receiptNotes {
            // Dice si va a sonar de verdad: con cuatro líneas, en un iPhone chico se cortaba.
            Text(notes.ownClock).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                .lineLimit(dynamicTypeSize >= .xLarge ? nil : 6)
                .accessibilityIdentifier("capture.result.notes")
        }
    }

    private func replyCard(_ reply: NovaMessage) -> some View {
        HStack(alignment: .top, spacing: 10) {
            // Con las dos letras más grandes, la marca y la flecha dejan el ancho a las palabras: «conversación» se partía.
            HilanteLivingMark(phase: reply.actionLabels.isEmpty ? .resting : .ready, size: 32).leavesRoomForWords()
            VStack(alignment: .leading, spacing: 6) {
                if let letter = reply.letter {
                    LetterCard(letter: letter) {
                        LiveReply(content: letter.text, isArriving: isSurfaceActive && LiveReplyPace.isArriving(reply)) { words in
                            Text(words.map { HilanteText.revealed(AttributedString(letter.text), words: $0, holdsPlace: true) } ?? AttributedString(letter.text))
                                .accessibilityLabel(letter.text)
                        }
                            .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary).lineSpacing(2).lineLimit(8)
                            .accessibilityIdentifier("capture.result")
                    }
                } else if reply.actionLabels.isEmpty {
                    Text(AssistantBrand.displayName)
                        .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                    let excerpt = HilanteText.blocks(reply.content.ownClock).prefix(2)
                        .map { ($0.marker.map { "\($0) " } ?? "") + $0.text }.joined(separator: "\n")
                    LiveReply(content: excerpt, isArriving: isSurfaceActive && LiveReplyPace.isArriving(reply)) { words in
                        Text(words.map { HilanteText.revealed(HilanteText.inline(excerpt), words: $0, holdsPlace: true) } ?? HilanteText.inline(excerpt))
                            .accessibilityLabel(Text(HilanteText.inline(excerpt)))
                    }
                        .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                        .lineSpacing(2).lineLimit(store.homeReplyPhase == .compact ? 3 : 4)
                        .accessibilityIdentifier("capture.result")
                } else {
                    Text(reply.savedTitle)
                        .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityIdentifier("capture.done")
                    savedLines(reply, font: .subheadline.weight(.semibold))
                }
                // Un mensaje corto se lee entero acá, y ya trae sus botones.
                if reply.letter.map({ $0.text.count > 280 }) ?? true {
                    let isErrand = store.isErrand(reply.id)
                    Button { if isErrand { nav.openErrands() } else { nav.openNova() } } label: {
                        HStack(spacing: 4) {
                            Text(isErrand ? "Ver lo que encontré" : "Ver la conversación").multilineTextAlignment(.leading)
                            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).leavesRoomForWords()
                        }.font(.footnote.weight(.medium)).focusTapTarget()
                    }
                    .foregroundStyle(Theme.Colors.focusAccent)
                    .accessibilityIdentifier("capture.history")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // El botón ya trae su propio aire abajo.
        .padding([.top, .horizontal], 16).padding(.bottom, 6)
        .focusPanel()
        .modifier(ReplyActions(reply: reply, onHide: { dismissReply(reply.id) }))
    }

    private var progress: some View {
        // Con letra muy grande, «Cancelar» al lado partía las palabras.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return layout {
            HStack(alignment: .center, spacing: 10) {
                HilanteLivingMark(phase: isSurfaceActive ? .processing : .resting, size: 48)
                if isSurfaceActive {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        progressText(prolonged: context.date.timeIntervalSince(progressStartedAt) >= (sentABigRequest ? 7 : 20))
                    }
                } else {
                    progressText(prolonged: false)
                }
            }
            Button { store.cancelNovaRequest(preservingProposal: true, preservingInput: true) } label: {
                Text("Cancelar").focusTapTarget(minWidth: 60)
            }
            .font(.caption.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.Colors.focusAccentSoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear { progressStartedAt = Date() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nova.progress")
    }

    /// Un dictado largo tarda más: decir que llegó entero evita que parezca perdido.
    private var sentALongMessage: Bool { sentLength > 160 }
    /// Lo más complejo lo piensa un modelo más avanzado, con más tiempo: se dice antes de que parezca pegado.
    private var sentABigRequest: Bool { sentLength > 600 }
    private var sentLength: Int { store.novaMessages.last { $0.role == .user }?.content.count ?? 0 }

    private func progressText(prolonged: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(sentABigRequest ? "Lo leí completo. Lo pienso con calma…" : sentALongMessage ? "Recibí todo. Estoy ordenando cada cosa…" : "Preparando tu respuesta…")
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
            if prolonged {
                Text(sentABigRequest ? "Un pedido así de grande puede tomar hasta un minuto." : "Está tardando un poco. Puedes cancelar y conservar tu mensaje.")
                    .font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Lo que Focus propuso por su cuenta. El texto ya está en el historial: aquí van solo los botones.
    private func initiativeCard(_ initiative: HilanteInitiative) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                HilanteLivingMark(phase: .ready, size: 26).accessibilityHidden(true)
                Text("\(AssistantBrand.displayName) te propone")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.novaAccent)
            }
            if case .arrange(let blocks, _) = initiative.proposal {
                DecisionButtons(action: initiative.actionLabel ?? "Dejarlo así", surface: "hilante.initiative",
                                other: .init(title: "Ajustar", identifier: "hilante.initiative.adjust") { nav.openDayPlan(.covering(blocks, now: NovaResponder.referenceNow), isOffer: true) }) { accepting in
                    if accepting { store.acceptHilanteInitiative(initiative.id) } else { store.dismissHilanteInitiative(initiative.id) }
                }
            } else {
                layout {
                    Button(initiative.actionLabel.map { OwnClock.show($0, certain: true) } ?? "Aceptar") { store.acceptHilanteInitiative(initiative.id) }
                        .buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("hilante.initiative.accept")
                        // En una línea, «Agendar mañana a las 20:00» se cortaba justo en la hora.
                        .lineLimit(dynamicTypeSize >= .xxLarge ? nil : 3).minimumScaleFactor(0.8)
                    // La acción ocupa el ancho; descartar queda compacto a su lado.
                    Button { store.dismissHilanteInitiative(initiative.id) } label: {
                        Text("Ahora no").focusQuietPill(wide: dynamicTypeSize.isAccessibilitySize)
                    }
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityIdentifier("hilante.initiative.dismiss")
                }
            }
        }
        .padding(16)
        .background(Theme.Colors.novaAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous)
            .strokeBorder(Theme.Colors.novaAccent.opacity(0.22), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hilante.initiative")
    }

    private func proposalControls(_ proposal: FocusDataStore.NovaPendingProposal) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        let all = proposal.lines.count, going = all - proposal.leftOut.count
        return layout {
            Button { store.confirmNovaProposal() } label: { TurningText(proposal.leftOut.isEmpty ? "Aplicar" : "Aplicar \(going) de \(all)") }
                .buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("nova.confirm")
                .disabled(store.isNovaTyping || !proposal.leftOut.isEmpty && going == 0)
            Button { store.cancelNovaProposal() } label: {
                Text("Descartar").focusQuietPill(fill: Theme.Colors.surface, wide: true)
            }
            .font(.subheadline.weight(.medium)).foregroundStyle(ProposalPlanView.quiet)
            .accessibilityIdentifier("nova.discard")
        }
    }

    /// Sin cuenta la conversación no puede empezar. En vez de un error, la
    /// tarjeta muestra el mensaje, dice qué falta y deja dos salidas: crear la
    /// cuenta (el texto vuelve al campo) o guardarlo tal cual como pendiente.
    private func accountGateCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 8) {
                HilanteLivingMark(phase: .resting, size: 26).accessibilityHidden(true)
                Text(store.sessionEnded ? "Para que Focus lo organice, entra otra vez" : "Para que Focus lo organice, entra con tu cuenta")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { store.dismissAccountGate() } label: {
                    Image(systemName: "xmark").font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .frame(width: 44, height: 44, alignment: .topTrailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar").accessibilityIdentifier("capture.gate.close")
            }
            Text(text)
                .font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(4)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityIdentifier("capture.gate.text")
            Text(store.sessionEnded ? "Tu sesión se cerró. Tus cosas siguen aquí, con sus avisos. Entras con un código que llega a tu correo."
                 : "Con una cuenta gratis, Focus entiende lo que escribes o dictas y lo convierte en actividades y tareas. Entras con un código que llega a tu correo.")
                .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                Button(store.sessionEnded ? SessionEndedCard.action : "Crear cuenta o iniciar sesión") {
                    store.holdAccountGateDraftForSignIn()
                    focusSignIn()
                }
                .buttonStyle(FocusPrimaryButtonStyle())
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8)
                .accessibilityIdentifier("capture.gate.signIn")
                Button {
                    if store.saveAccountGateTextAsTask() { toast.success("Guardada en Tareas") }
                    else { toast.show(.warning("No pude guardarlo. Inténtalo de nuevo.")) }
                } label: {
                    Text("Guardar tal cual como tarea").focusQuietPill(wide: true, minHeight: 50)
                }
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                .accessibilityIdentifier("capture.gate.saveTask")
            }
        }
        .padding(16)
        .background(Theme.Colors.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous)
            .strokeBorder(Theme.Colors.focusAccent.opacity(0.22), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("capture.gate")
    }

    /// Se acabaron los mensajes de hoy. Nada falló: dice cuándo vuelven y deja anotar lo que iba a pedir, que sigue escrito en su campo.
    private func limitCard(_ back: String) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 24))
        return VStack(alignment: .leading, spacing: 12) {
            Label(String(NovaQuotaDetails.outOfMessages.dropLast()), systemImage: "hourglass")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
            Text(back.ownClock).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
            if plus.isOffered {
                Button { nav.showPlus = true } label: { Text("Ver Focus Plus").focusQuietPill(fill: Theme.Colors.focusAccentSoft, wide: true, minHeight: 48) }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
                    .buttonStyle(.focusPress)
                    .accessibilityIdentifier("nova.plus")
            }
            if let text = store.novaLastFailedInput {
                layout {
                    // Lo leído en una foto sería una tarea ilegible.
                    if PhotoNote.parse(text) == nil {
                        Button {
                            if store.saveFailedMessageAsTask() { toast.success("Guardada en Tareas") }
                            else { toast.show(.warning("No pude guardarlo. Inténtalo de nuevo.")) }
                        } label: { Text("Guardar como tarea").font(.subheadline.weight(.semibold)).focusTapTarget() }
                            .foregroundStyle(Theme.Colors.focusAccent)
                            .accessibilityIdentifier("nova.limit.save")
                    }
                    Button { store.discardFailedMessage() } label: { Text("Descartar").font(.subheadline.weight(.medium)).focusTapTarget() }
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityLabel("Descartar lo que escribiste")
                        .accessibilityIdentifier("nova.error.discard")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nova.limit")
    }

    private func errorCard(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("No pude terminar", systemImage: "exclamationmark.circle")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.danger)
            HStack(alignment: .top, spacing: 10) {
                HilanteText(content: error.ownClock, compact: true)
            }.font(.subheadline)
            if store.novaLastFailedInput != nil {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 24))
                layout {
                    Button { store.retryNovaMessage() } label: {
                        Label("Reintentar", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.semibold)).focusTapTarget()
                    }
                    .foregroundStyle(Theme.Colors.focusAccent)
                    .accessibilityIdentifier("nova.retry")
                    Button { store.discardFailedMessage() } label: {
                        Text("Descartar").font(.subheadline.weight(.medium)).focusTapTarget()
                    }
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityLabel("Descartar el mensaje que falló")
                    .accessibilityIdentifier("nova.error.discard")
                }
            }
        }
        .padding(16)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous).strokeBorder(Theme.Colors.danger.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nova.error")
    }
}

/// De dónde salió lo que Focus averiguó en internet. Abre la página en el navegador.
struct WebSourceLink: View {
    let source: WebSource

    var body: some View {
        if let link = source.link {
            Link(destination: link) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "link").imageScale(.small)
                    // Entero: es lo que dice si vale la pena abrirla.
                    Text(source.title).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "arrow.up.right").imageScale(.small)
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.Colors.novaAccent)
                .focusTapTarget()
            }
            .tapsOnly()
            .accessibilityLabel("Fuente: \(source.title)")
            .accessibilityHint("Abre la página en el navegador")
            .accessibilityIdentifier("daynote.source")
        }
    }
}
