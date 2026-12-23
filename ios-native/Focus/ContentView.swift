import SwiftUI

private struct FocusSignInActionKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var focusSignIn: () -> Void {
        get { self[FocusSignInActionKey.self] }
        set { self[FocusSignInActionKey.self] = newValue }
    }
}

struct ContentView: View {
    @EnvironmentObject private var auth: AuthStore
    @AppStorage("focus.v1.hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showSignIn = false

    private var hasPendingCode: Bool {
        if case .codeSent = auth.state { return true }
        return false
    }

    var body: some View {
        Group {
            #if DEBUG
            if CommandLine.arguments.contains(where: { $0.hasPrefix("--widget-preview") }) {
                WidgetGalleryView()
            } else {
                content
            }
            #else
            content
            #endif
        }
        .environment(\.focusSignIn) {
            auth.willSignIn()
            showSignIn = true
            if auth.endedSession == nil { auth.exitDemo() } else { auth.signInAgain() }
        }
        .background(Theme.Colors.background.ignoresSafeArea())
    }

    private var content: some View {
        Group {
            if case .loading = auth.state {
                BootView()
            } else if auth.isAuthenticatedOrDemo {
                MainTabView()
                    .onAppear {
                        hasSeenOnboarding = true
                        showSignIn = false
                    }
            } else if showSignIn || hasPendingCode {
                LoginView(onBack: {
                    showSignIn = false
                    auth.returnToEndedSession()
                })
                // «Cambiar correo» en un código recuperado al abrir vuelve al campo, no a la bienvenida.
                .onAppear { showSignIn = true }
            } else {
                OnboardingView(onSignIn: { showSignIn = true })
            }
        }
    }
}
