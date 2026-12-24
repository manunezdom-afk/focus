import SwiftUI

/// Lo que se está escribiendo en la barra. Hoy, Tareas y Agenda muestran la misma barra: al
/// cambiar de pestaña, el texto sigue ahí.
@MainActor
final class CaptureBar: ObservableObject {
    @Published var text = ""
    /// Desde qué pestaña se pidió lo último: ahí mismo se responde.
    @Published var askedFrom: MainTab?
}

/// La barra para escribir o hablar en Tareas y Agenda, con la respuesta encima: se pide sin
/// dejar de ver la lista o el día (pedido del dueño, 24-12-2026). En Hoy la respuesta va arriba.
struct CaptureDock: View {
    @EnvironmentObject private var store: FocusDataStore
    @EnvironmentObject private var nav: NavigationCoordinator
    @EnvironmentObject private var toast: ToastManager
    @EnvironmentObject private var bar: CaptureBar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tab: MainTab
    /// «tasks» o «agenda».
    let surface: String
    /// El alto de la pantalla que hay detrás: una respuesta larga no la tapa entera.
    let height: CGFloat
    var isCovered = false
    var onFocusChange: (Bool) -> Void = { _ in }
    var onSend: () -> Void = {}
    @State private var writing = false
    @State private var answerHeight: CGFloat = 0

    private var showsAnswer: Bool {
        bar.askedFrom == tab && (needsAttention || store.homeReply != nil)
    }

    /// Lo que se cierra respondiendo, no con la equis.
    private var needsAttention: Bool {
        store.isNovaTyping || store.novaPendingProposal != nil || store.novaErrorMessage != nil || store.novaAccountGateText != nil
    }

    var body: some View {
        VStack(spacing: 8) {
            if showsAnswer { answer.transition(.opacity) }
            if store.canUndo { LastChangeBanner(surface: surface) }
            NovaCaptureField(text: $bar.text, identifier: "capture", placeholder: "Anota o dicta algo",
                             restoresCarriedDraft: true,
                             onFocusChange: { writing = $0; onFocusChange($0); if $0 { nav.startedSomething() } },
                             onDictationChange: { if $0 { nav.startedSomething() } },
                             isCovered: nav.showSettings || nav.showNews || isCovered,
                             isInCharge: nav.barTab == tab) {
                bar.askedFrom = tab
                onSend()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background {
            Theme.Colors.background.opacity(0.97)
                .ignoresSafeArea(edges: .bottom)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: showsAnswer)
    }

    private var answer: some View {
        ScrollView {
            NovaFeedbackView(showLatestReply: true, tab: tab)
                .overlay(alignment: .topTrailing) {
                    if !needsAttention, let reply = store.homeReply { closeButton(reply.id) }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { answerHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(answerHeight, writing ? 140 : max(200, height * 0.5)))
    }

    private func closeButton(_ id: UUID) -> some View {
        Button {
            if !store.dismissHomeReply(id) { toast.show(.warning("No pude ocultar la tarjeta. Inténtalo de nuevo.")) }
        } label: {
            Image(systemName: "xmark").font(.caption.weight(.semibold))
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(width: 44, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Cerrar")
        .accessibilityIdentifier("capture.answer.close")
    }
}
