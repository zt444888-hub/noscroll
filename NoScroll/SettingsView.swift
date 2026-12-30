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

                Section("Privacy") {
                    Label("Data Not Collected", systemImage: "lock.shield.fill")
                        .foregroundStyle(.green)
                    Text("NoScroll runs entirely on your iPhone. No "
                         + "account, no tracking, no analytics, no ads — "
                         + "your rules, history and answers never leave "
                         + "this device.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("How blocking works") {
                    Text("A blocked app won't open at all — including "
                         + "its built-in messages/DMs. Separate chat apps "
                         + "you don't block keep working as normal.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Loosening a rule (more time, fewer apps, "
                         + "protection off) takes effect after a delay "
                         + "(\(SharedStore.relaxationDelayText)); "
                         + "tightening is instant.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !SharedStore.changeLog.isEmpty {
                    Section("Recent rule changes") {
                        ForEach(Array(SharedStore.changeLog.suffix(10).reversed()),
                                id: \.self) { entry in
                            Text(entry)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Settings")
            .alert("Scheduled change",
                   isPresented: Binding(
                    get: { appState.relaxationNotice != nil },
                    set: { if !$0 { appState.relaxationNotice = nil } }
                   )) {
                Button("Got it", role: .cancel) {
                    appState.relaxationNotice = nil
                }
            } message: {
                Text(appState.relaxationNotice ?? "")
            }
        }
    }
}
