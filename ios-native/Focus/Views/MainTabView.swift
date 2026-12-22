import SwiftUI

enum MainTab: Hashable, CaseIterable {
    case miDia, tareas, calendario, nova, ajustes
    static let visibleTabs: [MainTab] = [.miDia, .tareas, .calendario, .nova]
    var title: String {
        switch self {
        case .miDia: return "Hoy"
        case .tareas: return "Pendientes"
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
        guard let link = WidgetBridge.Link(url: url) else { return }
        pending = link
    }
}

@MainActor
final class NavigationCoordinator: ObservableObject {
    /// La barra de pestañas la asigna en cada toque, también en la que ya está abierta.
    @Published var selectedTab: MainTab = .miDia {
        didSet { if selectedTab == .nova { novaOpenings += 1 } }
    }
    /// Alguien pidió anotar algo desde fuera (el «+» de un widget): Hoy pone
    /// el cursor en el campo de captura y apaga esta marca.
    @Published var pendingCaptureFocus = false
    @Published var novaSegment: NovaSegment = .chat
    @Published var pendingNovaPrompt: String?
    @Published var pendingAdviceTaskID: UUID?
    @Published var pendingCalendarDate: Date?
    @Published var showSettings = false
    /// Sube cada vez que se abre la conversación, aunque ya estuviera a la vista.
    @Published private(set) var novaOpenings = 0

    func openNova(prompt: String? = nil, segment: NovaSegment? = nil) {
        if let prompt, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pendingNovaPrompt = prompt
        }
        novaSegment = .chat
        selectedTab = .nova
    }

    func openCalendar(on date: Date) {
        pendingCalendarDate = Calendar.current.startOfDay(for: date)
        selectedTab = .calendario
    }

    func openAdvice(_ tap: LocalNotificationService.AdviceTap, tasks: [FocusTask], now: Date = Date()) {
        showSettings = false
        pendingAdviceTaskID = nil
        if tap.expiresAt > now, tap.destination == .tasks, let id = tap.taskID,
           tasks.contains(where: { $0.id == id && !$0.done }) {
            pendingAdviceTaskID = id
            selectedTab = .tareas
        } else {
            selectedTab = .miDia
        }
    }

    /// Toque en el aviso de un pendiente por vencer: lo deja a la vista en
    /// Pendientes, o abre la lista si ya se hizo o se borró.
    func openTask(_ id: UUID, tasks: [FocusTask]) {
        showSettings = false
        pendingAdviceTaskID = tasks.contains(where: { $0.id == id && !$0.done }) ? id : nil
        selectedTab = .tareas
    }

    func openSettings() { showSettings = true }

    func open(_ link: WidgetBridge.Link) {
        showSettings = false
        switch link {
        case .today: selectedTab = .miDia
        case .tasks: selectedTab = .tareas
        case .agenda: selectedTab = .calendario
        case .capture:
            selectedTab = .miDia
            pendingCaptureFocus = true
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject private var store: FocusDataStore
    @StateObject private var nav = NavigationCoordinator()
    @StateObject private var toast = ToastManager()
    @ObservedObject private var notificationService = LocalNotificationService.shared
    @ObservedObject private var deepLinks = DeepLinkInbox.shared

    var body: some View {
        VStack(spacing: 0) {
            if store.notificationPermissionDenied {
                HStack(spacing: 12) {
                    Image(systemName: "bell.slash").foregroundStyle(Theme.Colors.warning)
                        .accessibilityHidden(true)
                    Text("No recibirás avisos en este iPhone.").font(.subheadline)
                    Spacer(minLength: 0)
                    Button("Revisar") { nav.openSettings() }
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
                .padding(.horizontal, 20).padding(.vertical, 4)
                .background(Theme.Colors.surface)
                .accessibilityIdentifier("notifications.denied")
            }
            TabView(selection: $nav.selectedTab) {
                MiDiaView()
                    .tabItem { Label("Hoy", systemImage: "sun.max") }
                    .tag(MainTab.miDia)
                    .accessibilityIdentifier("tab.hoy")
                TareasView()
                    .tabItem { Label("Pendientes", systemImage: "checklist") }
                    .tag(MainTab.tareas)
                    .accessibilityIdentifier("tab.pendientes")
                CalendarioView()
                    .tabItem { Label("Agenda", systemImage: "calendar") }
                    .tag(MainTab.calendario)
                    .accessibilityIdentifier("tab.agenda")
                NovaView()
                    .tabItem { Label { Text(AssistantBrand.displayName) } icon: { Image("OrbitalMark") } }
                    .badge(store.unreadDayNote == nil ? 0 : 1)
                    .tag(MainTab.nova)
                    .accessibilityIdentifier("tab.nova")
            }
        }
        .tint(Theme.Colors.focusAccent)
        #if DEBUG
        .onAppear { if AccountLab.requested { nav.openNova() } }
        #endif
        .environmentObject(nav)
        .environmentObject(toast)
        .sheet(isPresented: $nav.showSettings) {
            AjustesView()
                .environmentObject(nav)
                .environmentObject(toast)

        }
        .onChange(of: nav.selectedTab) { oldValue, newValue in
            if newValue == .ajustes {
                nav.selectedTab = oldValue == .ajustes ? .miDia : oldValue
                nav.openSettings()
            }
        }
        .onChange(of: notificationService.pendingAdviceTap, initial: true) { _, tap in
            guard let tap else { return }
            notificationService.pendingAdviceTap = nil
            guard tap.owner == FocusLocalStore.scopedStorageKey(for: "advice"), store.settings.proactiveAdviceEnabled == true else { return }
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
            nav.showSettings = false
            nav.openNova()
        }
        .onChange(of: nav.selectedTab) { _, tab in
            if tab == .nova { store.markDayNotesRead() }
        }
        .onChange(of: store.unreadDayNote?.id) { _, id in
            if id != nil, nav.selectedTab == .nova { store.markDayNotesRead() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .focusReminderTapped)) { _ in
            nav.selectedTab = .miDia
        }
        .onChange(of: deepLinks.pending, initial: true) { _, link in
            guard let link else { return }
            deepLinks.pending = nil
            nav.open(link)
        }
        .overlay(alignment: .top) {
            if let current = toast.current {
                ToastBanner(toast: current)
                    .padding(.top, 8)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("feedback.toast")
            }
        }
    }
}
