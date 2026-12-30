import Foundation
import FamilyControls
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var authorizationStatus: AuthorizationStatus =
        AuthorizationCenter.shared.authorizationStatus
    @Published var selection: FamilyActivitySelection = SharedStore.selection
    @Published var blockingEnabled: Bool = SharedStore.blockingEnabled
    @Published var manualBlock: Bool = SharedStore.manualBlock
    @Published var allowanceMinutes: Int = SharedStore.allowanceMinutes
    @Published var blockWindowEnabled: Bool = SharedStore.blockWindowEnabled
    @Published var showPaywall = false
    @Published var showFreeLimitAlert = false

    var isAuthorized: Bool { authorizationStatus == .approved }
    var freeAppLimit: Int { 3 }

    func refresh() {
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        selection = SharedStore.selection
        blockingEnabled = SharedStore.blockingEnabled
        manualBlock = SharedStore.manualBlock
        allowanceMinutes = SharedStore.allowanceMinutes
        blockWindowEnabled = SharedStore.blockWindowEnabled
        SharedStore.performDailyResetIfNeeded()
        if blockingEnabled {
            SharedStore.recordProtectionDay()
            ShieldController.refresh()
        }
    }

    func requestAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            // Status is re-read below; UI guides the user to Settings.
        }
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
    }

    /// Persist a new selection, enforcing the free-plan limit of 3 apps.
    func saveSelection(_ newSelection: FamilyActivitySelection, isPro: Bool) {
        var toSave = newSelection
        if !isPro, newSelection.applicationTokens.count > freeAppLimit {
            toSave.applicationTokens = Set(newSelection.applicationTokens.prefix(freeAppLimit))
            showFreeLimitAlert = true
        }
        selection = toSave
        SharedStore.selection = toSave
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
    }

    func setBlockingEnabled(_ enabled: Bool) {
        blockingEnabled = enabled
        SharedStore.blockingEnabled = enabled
        if enabled {
            SharedStore.recordProtectionDay()
            ActivityScheduler.restartMonitoring()
        } else {
            ActivityScheduler.stopAllMonitoring()
            ShieldController.removeShield()
        }
    }

    func setManualBlock(_ on: Bool) {
        manualBlock = on
        SharedStore.manualBlock = on
        if on, !blockingEnabled {
            setBlockingEnabled(true)
        }
        ShieldController.refresh()
        if on { SharedStore.recordBlock() }
    }

    func setAllowance(_ minutes: Int) {
        allowanceMinutes = minutes
        SharedStore.allowanceMinutes = minutes
        // A fresh allowance for today when the user changes the rule.
        SharedStore.allowanceExhaustedToday = false
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
    }

    func grantEmergencyPass() {
        guard SharedStore.unlockMethod != .strict,
              SharedStore.emergencyRemainingToday > 0 else { return }
        SharedStore.pendingUnlockRequestedAt = nil
        SharedStore.consumeEmergencyPass()
        ActivityScheduler.startEmergencyPass()
    }
}
