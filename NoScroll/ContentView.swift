import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @State private var onboardingDone = SharedStore.onboardingDone

    var body: some View {
        Group {
            if onboardingDone {
                TabView {
                    HomeView()
                        .tabItem { Label("Focus", systemImage: "shield.fill") }
                    RulesView()
                        .tabItem { Label("Rules", systemImage: "slider.horizontal.3") }
                    SettingsView()
                        .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                }
                .tint(Theme.accent)
            } else {
                OnboardingView {
                    SharedStore.onboardingDone = true
                    onboardingDone = true
                    // Ask for notification permission now that the
                    // first rule is armed (not at cold launch).
                    NotificationManager.requestPermissionIfNeeded()
                    NotificationManager.rescheduleAll()
                    appState.refresh()
                    WidgetRefresher.reload()
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .onAppear { appState.refresh() }
        .onChange(of: scenePhase) { _, phase in
            // Returning to the foreground (e.g. after granting Screen
            // Time access in iOS Settings, or after a delayed change
            // came due) must re-read authorization and apply anything
            // that is due.
            if phase == .active {
                appState.refresh()
            }
        }
        .sheet(isPresented: $appState.showPaywall) {
            PaywallView()
        }
        // Single alert host for the whole app: free-plan truncation,
        // "protection can't turn on" and scheduled-relaxation notices
        // all present here, so tabs never stack competing alerts.
        .alert(alertTitle, isPresented: alertPresented) {
            if appState.showFreeLimitAlert {
                Button("See Pro") {
                    dismissAlert()
                    appState.showPaywall = true
                }
                Button("OK", role: .cancel) { dismissAlert() }
            } else {
                Button("Got it", role: .cancel) { dismissAlert() }
            }
        } message: {
            Text(alertMessage)
        }
    }

    private var alertPresented: Binding<Bool> {
        Binding(
            get: {
                appState.showFreeLimitAlert
                    || appState.blockingNotice != nil
                    || appState.relaxationNotice != nil
            },
            set: { if !$0 { dismissAlert() } }
        )
    }

    private var alertTitle: String {
        if appState.showFreeLimitAlert { return "Free plan limit" }
        if appState.blockingNotice != nil { return "Protection not turned on" }
        return "Scheduled change"
    }

    private var alertMessage: String {
        if appState.showFreeLimitAlert { return appState.freeLimitMessage }
        if let notice = appState.blockingNotice { return notice }
        return appState.relaxationNotice ?? ""
    }

    private func dismissAlert() {
        appState.showFreeLimitAlert = false
        appState.blockingNotice = nil
        appState.relaxationNotice = nil
    }
}
