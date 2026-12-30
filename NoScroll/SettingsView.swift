import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var store: StoreManager

    var body: some View {
        NavigationStack {
            List {
                Section("NoScroll Pro") {
                    if store.isPro {
                        Label("Pro is active", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Upgrade to Pro") {
                            appState.showPaywall = true
                        }
                    }
                    Button("Restore purchases") {
                        Task { await store.restorePurchases() }
                    }
                }

                Section("Protection") {
                    Toggle("Protection", isOn: Binding(
                        get: { appState.blockingEnabled },
                        set: { appState.setBlockingEnabled($0) }
                    ))
                    LabeledContent("Screen Time access",
                                   value: appState.isAuthorized ? "Granted" : "Not granted")
                    if !appState.isAuthorized {
                        Button("Request access") {
                            Task { await appState.requestAuthorization() }
                        }
                    }
                }

                Section("About") {
                    Link("Privacy Policy",
                         destination: URL(string: "https://example.com/noscroll/privacy")!)
                    Link("Terms of Use",
                         destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    Link("Contact support",
                         destination: URL(string: "mailto:zt444888@gmail.com")!)
                    LabeledContent("Version", value: "1.0")
                }

                Section {
                    Text("NoScroll runs entirely on your device. No account, no tracking, no data leaves your iPhone.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Settings")
        }
    }
}
