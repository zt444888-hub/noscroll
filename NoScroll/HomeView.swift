import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showCooling = false
    @State private var refreshTick = 0

    private var statusText: String {
        _ = refreshTick
        if !appState.blockingEnabled { return "Protection is off" }
        if SharedStore.emergencyActive { return "Emergency pass active" }
        if SharedStore.manualBlock { return "Blocked right now" }
        if SharedStore.allowanceExhaustedToday { return "Allowance used up — blocked until tomorrow" }
        if SharedStore.isInBlockWindowNow { return "Inside your block window" }
        return "Allowance: \(SharedStore.allowanceMinutes) min today"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    bigSwitch
                    Text(statusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if SharedStore.hasPendingUnlockRequest,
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
                                 value: "\(SharedStore.streakCount) days",
                                 icon: "flame.fill")
                    }

                    if appState.blockingEnabled {
                        VStack(spacing: 12) {
                            Button(appState.manualBlock ? "Stop blocking now" : "Block right now") {
                                appState.setManualBlock(!appState.manualBlock)
                                refreshTick += 1
                            }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)

                            if SharedStore.shouldShieldNow || SharedStore.allowanceExhaustedToday {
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
                    }

                    if !appState.isAuthorized {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Screen Time access is off")
                                .font(.headline)
                            Text("NoScroll needs Apple's Screen Time permission to block apps.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Button("Allow access") {
                                Task { await appState.requestAuthorization() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Theme.accent)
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
            .sheet(isPresented: $showCooling) {
                UnlockTaskView {
                    appState.grantEmergencyPass()
                    refreshTick += 1
                }
                .presentationDetents([.medium])
            }
        }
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
                          ? "shield.fill" : "shield.slash")
                        .font(.system(size: 56))
                    Text(appState.blockingEnabled ? "Protected" : "Tap to protect")
                        .font(.headline)
                }
                .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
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
