import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appState: AppState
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
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .onAppear { appState.refresh() }
        .sheet(isPresented: $appState.showPaywall) {
            PaywallView()
        }
        .alert("Free plan limit", isPresented: $appState.showFreeLimitAlert) {
            Button("See Pro") { appState.showPaywall = true }
            Button("OK", role: .cancel) {}
        } message: {
            Text("The free plan blocks up to 3 apps. We kept the first 3. Upgrade to Pro for unlimited apps.")
        }
    }
}
