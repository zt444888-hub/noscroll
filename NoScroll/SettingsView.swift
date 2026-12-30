import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var store: StoreManager
    @State private var notifyAllowance80 = SharedStore.notifyAllowance80
    @State private var notifyStreakRisk = SharedStore.notifyStreakRisk
    @State private var notifyWeeklyReport = SharedStore.notifyWeeklyReport
    @State private var notifyTrialReminder = SharedStore.notifyTrialReminder
    @State private var notificationsDenied = false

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

                Section("Notifications") {
                    Toggle("Allowance 80% warning", isOn: $notifyAllowance80)
                        .onChange(of: notifyAllowance80) { _, value in
                            SharedStore.notifyAllowance80 = value
                            if value { NotificationManager.requestPermissionIfNeeded() }
                        }
                    Toggle("Streak reminder (evenings)", isOn: $notifyStreakRisk)
                        .onChange(of: notifyStreakRisk) { _, value in
                            SharedStore.notifyStreakRisk = value
                            if value { NotificationManager.requestPermissionIfNeeded() }
                            NotificationManager.rescheduleAll()
                        }
                    Toggle("Sunday weekly report", isOn: $notifyWeeklyReport)
                        .onChange(of: notifyWeeklyReport) { _, value in
                            SharedStore.notifyWeeklyReport = value
                            if value { NotificationManager.requestPermissionIfNeeded() }
                            NotificationManager.rescheduleAll()
                        }
                    Toggle("Trial ending reminder", isOn: $notifyTrialReminder)
                        .onChange(of: notifyTrialReminder) { _, value in
                            SharedStore.notifyTrialReminder = value
                            if value { NotificationManager.requestPermissionIfNeeded() }
                            Task { await store.refreshEntitlements() }
                        }
                    if notificationsDenied {
                        Text("Notifications are off for NoScroll in iOS "
                             + "Settings. Turn them on there to receive "
                             + "these reminders.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Link("Open iOS Settings",
                             destination: URL(string: UIApplication.openSettingsURLString)!)
                    }
                    Text("Local reminders only — no server, nothing "
                         + "leaves your iPhone. We never send an "
                         + "\"unlocked\" notification.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
            .task {
                notificationsDenied =
                    await NotificationManager.authorizationStatus() == .denied
            }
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
