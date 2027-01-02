import SwiftUI
import UIKit

/// Con Focus abierto, el iPhone hace sonar el aviso pero no muestra la tarjeta. La dibuja Focus arriba, igual que en la pantalla de
/// bloqueo y encima de cualquier hoja; un momento después se va hacia el lado, como sus otros avisos.
@MainActor
final class AlertBanner: ObservableObject {
    static let shared = AlertBanner()

    struct Item: Identifiable, Equatable {
        let id = UUID()
        var state: DayActivityAttributes.ContentState
        let owner: String
        var isLeaving = false
    }

    /// Dos cosas a la misma hora se leen las dos.
    @Published private(set) var items: [Item] = []
    private var window: UIWindow?
    private var clocks: [UUID: Task<Void, Never>] = [:]

    /// Alcanza para leerlo y tocar el botón.
    static let stays: TimeInterval = PassingNotice.stays ? 600 : 7
    static let most = 3

    func show(_ state: DayActivityAttributes.ContentState, owner: String) {
        guard openWindow() else { return }
        let old = items.filter { $0.state.now.id == state.now.id }.map(\.id)
        items.removeAll { old.contains($0.id) }
        let item = Item(state: state, owner: owner)
        items = (items + [item]).suffix(Self.most)
        let phase = DayActivityPlan.phase(of: state.now, at: Date())
        UIAccessibility.post(notification: .announcement, argument: "\(state.now.title). \(DayActivityText.when(state, phase, at: Date()))")
        // Con VoiceOver hay que alcanzar a llegar hasta el botón.
        leave(item.id, after: UIAccessibility.isVoiceOverRunning ? 20 : Self.stays)
    }

    func mark(_ item: Item) {
        guard let index = items.firstIndex(where: { $0.id == item.id }), items[index].state.isMarked != true else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        items[index].state.isMarked = true
        leave(item.id, after: 1.3)
        Task { await AlertCards.mark(item.state.now.id, owner: item.owner, isTask: item.state.isTask == true) }
    }

    func open(_ item: Item, route: Bool = false) {
        leave(item.id, after: 0)
        guard item.owner != AlertCards.sampleOwner else { return }
        DeepLinkInbox.shared.receive(AlertLink(id: item.state.now.id, owner: item.owner, isTask: item.state.isTask == true, isRoute: route).url)
    }

    func leave(_ id: UUID, after seconds: TimeInterval) {
        clocks[id]?.cancel()
        clocks[id] = Task { [weak self] in
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
            guard !Task.isCancelled, let self, let index = self.items.firstIndex(where: { $0.id == id }) else { return }
            self.items[index].isLeaving = true
            try? await Task.sleep(for: .seconds(SlidesAway.time))
            self.items.removeAll { $0.id == id }
            self.clocks[id] = nil
            if self.items.isEmpty { self.closeWindow() }
        }
    }

    // MARK: Encima de todo

    private func openWindow() -> Bool {
        if window != nil { return true }
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }) else { return false }
        let window = Glass(windowScene: scene)
        window.windowLevel = .statusBar + 1
        window.rootViewController = Stage(rootView: AlertBannerStack(banner: self))
        window.isHidden = false
        self.window = window
        return true
    }

    private func closeWindow() {
        window?.isHidden = true
        window = nil
    }

    /// Lo que no es la tarjeta deja pasar los toques a la app.
    private final class Glass: UIWindow {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            return hit === self || hit === rootViewController?.view ? nil : hit
        }
    }

    private final class Stage: UIViewController {
        private let host: UIHostingController<AlertBannerStack>

        init(rootView: AlertBannerStack) {
            host = UIHostingController(rootView: rootView)
            super.init(nibName: nil, bundle: nil)
        }
        required init?(coder: NSCoder) { nil }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            host.view.backgroundColor = .clear
            // Solo mide lo que miden las tarjetas.
            host.sizingOptions = .intrinsicContentSize
            host.safeAreaRegions = []
            addChild(host)
            host.view.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(host.view)
            NSLayoutConstraint.activate([
                host.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
                host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
                host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            ])
            host.didMove(toParent: self)
        }
    }
}

struct AlertBannerStack: View {
    @ObservedObject var banner: AlertBanner
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            ForEach(banner.items) { item in
                AlertBannerCard(item: item, banner: banner)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .identity))
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.25) : .spring(response: 0.45, dampingFraction: 0.82), value: banner.items.map(\.id))
    }
}

private struct AlertBannerCard: View {
    let item: AlertBanner.Item
    let banner: AlertBanner
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pull: CGFloat = 0
    private let now = Date()

    var body: some View {
        let state = item.state, event = state.now, phase = DayActivityPlan.phase(of: event, at: now)
        AlertCardView(title: event.title, detail: DayActivityText.detail(state, phase, at: now), symbol: ActivityArt.of(event.title, kind: event.kind).symbol, lines: 3,
                      note: DayActivityText.note(state, phase)) {
            if let done = state.done, phase == .ongoing || state.isTask == true {
                Button { banner.mark(item) } label: { AlertCardPill(text: done, isOn: state.isMarked == true) }
                    .buttonStyle(.focusPress)
                    .fixedSize()
                    .allowsHitTesting(state.isMarked != true)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: state.isMarked)
                    .accessibilityIdentifier("alert.banner.done")
            } else if phase == .upcoming {
                VStack(alignment: .trailing, spacing: 7) {
                    Text(DayActivityText.besideHour(state, phase, at: now) ?? DayActivityText.left(until: event.start, from: now)).font(.headline).modifier(AlertCardTint()).lineLimit(1)
                    if DayActivityText.canGo(state, phase, at: now) {
                        Button { banner.open(item, route: true) } label: { AlertCardPill(text: "Ir") }
                            .buttonStyle(.focusPress)
                            .fixedSize()
                            .accessibilityLabel("Cómo llegar")
                            .accessibilityIdentifier("alert.banner.route")
                    }
                }
            }
        }
        .modifier(AlertCardSurface())
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
        .modifier(SlidesAway(isLeaving: item.isLeaving, corner: 26, shadow: .init(opacity: 0.22, radius: 18, y: 8)))
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .offset(y: pull)
        .onTapGesture { banner.open(item) }
        // Hacia arriba se guarda, como los del iPhone.
        .gesture(DragGesture(minimumDistance: 8).onChanged { pull = min(0, $0.translation.height) }.onEnded { value in
            if value.translation.height < -18 || value.predictedEndTranslation.height < -60 { banner.leave(item.id, after: 0) } else { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { pull = 0 } }
        })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("alert.banner")
        .accessibilityAction(.escape) { banner.leave(item.id, after: 0) }
    }
}
