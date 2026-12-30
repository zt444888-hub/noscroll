import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showCooling = false
    @State private var refreshTick = 0
    /// Minute tick so time-based status (block window, emergency
    /// pass expiry, manual block at midnight) stays current while
    /// the home screen is open.
    private let minuteTimer = Timer.publish(every: 60, on: .main,
                                            in: .common).autoconnect()

    private var statusText: String {
        _ = refreshTick
        // Unauthorized beats everything: no other status is true
        // while blocking cannot run.
        if !appState.isAuthorized {
            return "Screen Time access is off — blocking isn't working"
        }
        if appState.blockingEnabled, !appState.hasSelection {
            return "Nothing selected to block — pick apps in Rules"
        }
        if !appState.blockingEnabled { return "Protection is off" }
        if SharedStore.emergencyActive { return "Emergency pass active" }
        if SharedStore.manualBlock { return "Blocked right now" }
        if SharedStore.allowanceExhaustedToday { return "Allowance used up — blocked until tomorrow" }
        if SharedStore.isInBlockWindowNow { return "Inside your block window" }
        return "\(SharedStore.activeScene.name) scene · allowance \(SharedStore.effectiveAllowanceMinutes) min today"
    }

    var body: some View {
        let _ = refreshTick
        return NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    bigSwitch
                    Text(statusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if SharedStore.hasPendingUnlockRequest,
                       SharedStore.shouldShieldNow,
                       SharedStore.unlockMethod != .strict,
                       SharedStore.emergencyRemainingToday > 0 {
                        VStack(spacing: 10) {
                            Label("You asked to unlock from the shield screen.",
                                  systemImage: "lock.open.fill")
                                .font(.subheadline)
                            Button("Start unlock task") { showCooling = true }
                                .buttonStyle(.borderedProminent)
                                .tint(Theme.accent)
                        }
                        .cardStyle()
                    }

                    HStack(spacing: 12) {
                        statCard(title: "Blocks today",
                                 value: "\(SharedStore.blockedToday)",
                                 icon: "hand.raised.fill")
                        statCard(title: "Streak",
                                 value: "\(SharedStore.effectiveStreakCount) days",
                                 icon: "flame.fill")
                    }

                    if !appState.pendingRelaxations.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Scheduled change pending",
                                  systemImage: "clock.fill")
                                .font(.subheadline.bold())
                            ForEach(appState.pendingRelaxations) { item in
                                Text("\(item.summary) — takes effect "
                                     + "\(item.effectiveAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text("Manage or cancel in Rules.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .cardStyle()
                    }

                    historyCard

                    // Always available: "Block right now" also turns
                    // protection on (with the same authorization /
                    // empty-list validation) when it was off.
                    VStack(spacing: 12) {
                            Button(appState.manualBlock
                                   ? "Stop manual block"
                                   : "Block right now") {
                                appState.setManualBlock(!appState.manualBlock)
                                refreshTick += 1
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)

                            if appState.manualBlock,
                               SharedStore.allowanceExhaustedToday
                                || SharedStore.isInBlockWindowNow {
                                Text("Stopping the manual block won't "
                                     + "unblock apps while your allowance "
                                     + "is used up or the block window "
                                     + "is active.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            if SharedStore.shouldShieldNow {
                                if SharedStore.unlockMethod == .strict {
                                    Label("Strict mode: no emergency pass. Blocked until the allowance resets or the block window ends.",
                                          systemImage: "lock.fill")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Button(emergencyButtonTitle) {
                                        showCooling = true
                                    }
                                    .buttonStyle(.bordered)
                                    .disabled(SharedStore.emergencyRemainingToday == 0)
                                    .frame(maxWidth: .infinity)
                                }
                            }
                    }
                    .cardStyle()

                    if !appState.isAuthorized {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(appState.authorizationRevoked
                                 ? "Screen Time access was turned off"
                                 : "Screen Time access is off")
                                .font(.headline)
                            Text(appState.authorizationRevoked
                                 ? "Blocking has stopped because Screen Time "
                                   + "access was revoked. Re-allow it to "
                                   + "resume protection — your rules and "
                                   + "history are saved."
                                 : "NoScroll needs Apple's Screen Time "
                                   + "permission to block apps.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if appState.authorizationStatus != .denied {
                                Button("Re-allow access") {
                                    Task { await appState.requestAuthorization() }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Theme.accent)
                            } else {
                                Text("iOS won't ask again after a "
                                     + "denial — allow Screen Time access "
                                     + "for NoScroll in iOS Settings, then "
                                     + "come back here.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Link("Open iOS Settings",
                                 destination: URL(string: UIApplication.openSettingsURLString)!)
                                .font(.subheadline)
                        }
                        .cardStyle()
                    }
                }
                .padding()
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("NoScroll")
            .onAppear {
                appState.refresh()
                refreshTick += 1
            }
            .onReceive(minuteTimer) { _ in
                refreshTick += 1
                // A delayed change coming due while the app is open
                // applies without waiting for the next foregrounding.
                if appState.pendingRelaxations.contains(
                    where: { $0.effectiveAt <= Date() }) {
                    appState.refresh()
                }
            }
            .sheet(isPresented: $showCooling) {
                UnlockTaskView {
                    appState.grantEmergencyPass()
                    refreshTick += 1
                }
                .presentationDetents([.medium])
            }
        }
    }

    /// Last 7 days at a glance + best streak; full history for Pro.
    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Last 7 days")
                    .font(.headline)
                Spacer()
                Label("Best streak \(SharedStore.bestStreak) days",
                      systemImage: "trophy.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ForEach(Array(SharedStore.recentHistory(days: 7).reversed())) { day in
                    VStack(spacing: 4) {
                        Image(systemName: day.wasProtected
                              ? "shield.fill" : "shield.slash")
                            .foregroundStyle(day.wasProtected
                                             ? Theme.accent : .gray)
                        Text(day.date.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("\(day.blocks)")
                            .font(.caption2.bold())
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            NavigationLink {
                HistoryView()
            } label: {
                Text("See history")
                    .font(.subheadline)
            }
        }
        .cardStyle()
    }

    private var emergencyButtonTitle: String {
        let left = SharedStore.emergencyRemainingToday
        switch SharedStore.unlockMethod {
        case .wait:
            return "Emergency pass · wait \(SharedStore.coolingSeconds)s (\(left) left)"
        case .breathe:
            return "Emergency pass · breathe \(SharedStore.breathingCount)x (\(left) left)"
        case .pushups:
            return "Emergency pass · \(SharedStore.pushupCount) push-ups (\(left) left)"
        case .strict:
            return "Strict mode"
        }
    }

    private var bigSwitch: some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                appState.setBlockingEnabled(!appState.blockingEnabled)
                refreshTick += 1
            }
        } label: {
            ZStack {
                Circle()
                    .fill(appState.blockingEnabled ? Theme.accent : Theme.card)
                    .frame(width: 200, height: 200)
                    .shadow(color: appState.blockingEnabled
                            ? Theme.accent.opacity(0.5) : .clear,
                            radius: 24)
                VStack(spacing: 8) {
                    Image(systemName: appState.blockingEnabled
                            && appState.canProtect
                          ? "shield.fill" : "shield.slash")
                        .font(.system(size: 56))
                    Text(bigSwitchLabel)
                        .font(.headline)
                }
                .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
    }

    private var bigSwitchLabel: String {
        if !appState.blockingEnabled { return "Tap to protect" }
        return appState.canProtect ? "Protected" : "Action needed"
    }

    private func statCard(title: String, value: String, icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(Theme.accent)
            Text(value)
                .font(.headline)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
