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
    @Published var activeSceneID: String = SharedStore.activeSceneID
    @Published var pendingRelaxations: [SharedStore.PendingRelaxation] =
        SharedStore.pendingRelaxations
    @Published var showPaywall = false
    @Published var showFreeLimitAlert = false
    /// Message shown when a relaxation was queued instead of applied.
    @Published var relaxationNotice: String?

    var isAuthorized: Bool { authorizationStatus == .approved }
    /// Authorization was granted during onboarding but later revoked in
    /// iOS Settings — blocking silently stops working until re-granted.
    var authorizationRevoked: Bool {
        SharedStore.onboardingDone && authorizationStatus != .approved
    }
    var freeAppLimit: Int { 3 }

    func refresh() {
        // Delayed relaxations whose wait has passed take effect now.
        if SharedStore.applyDueRelaxations(), SharedStore.blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        selection = SharedStore.selection
        blockingEnabled = SharedStore.blockingEnabled
        manualBlock = SharedStore.manualBlock
        allowanceMinutes = SharedStore.allowanceMinutes
        blockWindowEnabled = SharedStore.blockWindowEnabled
        activeSceneID = SharedStore.activeSceneID
        pendingRelaxations = SharedStore.pendingRelaxations
        SharedStore.performDailyResetIfNeeded()
        if blockingEnabled {
            SharedStore.recordProtectionDay()
            // Picks up weekday/weekend allowance changes when they occur.
            ActivityScheduler.restartMonitoringIfNeeded()
        } else {
            ShieldController.clearAntiBypass()
        }
        NotificationManager.rescheduleAll()
        WidgetRefresher.reload()
    }

    func requestAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            // Status is re-read below; UI guides the user to Settings.
        }
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        if isAuthorized, blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
    }

    // MARK: - Selection (shrinking the list is a delayed relaxation)

    /// Persist a new selection, enforcing the free-plan limit of 3 apps.
    /// Removing apps from the block list while protection is on is queued
    /// with a delay; adding apps applies immediately.
    func saveSelection(_ newSelection: FamilyActivitySelection, isPro: Bool) {
        var toSave = newSelection
        if !isPro, newSelection.applicationTokens.count > freeAppLimit {
            toSave.applicationTokens = Set(newSelection.applicationTokens.prefix(freeAppLimit))
            showFreeLimitAlert = true
        }
        let oldCount = selection.applicationTokens.count
            + selection.categoryTokens.count
        let newCount = toSave.applicationTokens.count
            + toSave.categoryTokens.count
        if blockingEnabled, SharedStore.onboardingDone, newCount < oldCount {
            let data = try? JSONEncoder().encode(toSave)
            SharedStore.scheduleRelaxation(
                kind: "selection",
                summary: "Block fewer apps (\(oldCount) → \(newCount))",
                selectionData: data)
            pendingRelaxations = SharedStore.pendingRelaxations
            relaxationNotice = "Removing apps takes effect in "
                + "\(SharedStore.relaxationDelayText). Your current list "
                + "stays active until then. You can cancel this in Rules."
            return
        }
        selection = toSave
        SharedStore.selection = toSave
        SharedStore.syncActiveSceneFromLegacy()
        SharedStore.logChange("Blocked apps updated (\(newCount) selected)")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
    }

    // MARK: - Protection on/off (turning off is a delayed relaxation)

    func setBlockingEnabled(_ enabled: Bool) {
        if !enabled, blockingEnabled, SharedStore.onboardingDone {
            SharedStore.scheduleRelaxation(
                kind: "blockingOff", summary: "Turn protection off")
            pendingRelaxations = SharedStore.pendingRelaxations
            relaxationNotice = "Protection stays on for "
                + "\(SharedStore.relaxationDelayText), then turns off. "
                + "You can cancel this in Rules."
            return
        }
        blockingEnabled = enabled
        SharedStore.blockingEnabled = enabled
        SharedStore.logChange(enabled ? "Protection on" : "Protection off")
        if enabled {
            SharedStore.recordProtectionDay()
            // First protection enable is a sensible moment to ask
            // for notification permission (streak/allowance alerts).
            if SharedStore.onboardingDone {
                NotificationManager.requestPermissionIfNeeded()
            }
            NotificationManager.rescheduleAll()
            ActivityScheduler.restartMonitoring()
        } else {
            ActivityScheduler.stopAllMonitoring()
            ShieldController.removeShield()
            ShieldController.clearAntiBypass()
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

    // MARK: - Allowance (raising it is a delayed relaxation)

    func setAllowance(_ minutes: Int) {
        if blockingEnabled, SharedStore.onboardingDone,
           minutes > SharedStore.allowanceMinutes {
            SharedStore.scheduleRelaxation(
                kind: "allowance",
                summary: "Daily allowance \(SharedStore.allowanceMinutes) → \(minutes) min",
                allowance: minutes)
            pendingRelaxations = SharedStore.pendingRelaxations
            relaxationNotice = "A bigger allowance takes effect in "
                + "\(SharedStore.relaxationDelayText). Today's limit "
                + "doesn't change. You can cancel this in Rules."
            return
        }
        allowanceMinutes = minutes
        SharedStore.allowanceMinutes = minutes
        // A fresh allowance for today when the user tightens the rule.
        SharedStore.allowanceExhaustedToday = false
        SharedStore.syncActiveSceneFromLegacy()
        SharedStore.logChange("Daily allowance set to \(minutes) min")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
    }

    /// Pro weekend allowance; raising it is also delayed.
    func setWeekendAllowance(_ minutes: Int) {
        if blockingEnabled, SharedStore.onboardingDone,
           minutes > SharedStore.weekendAllowanceMinutes {
            SharedStore.scheduleRelaxation(
                kind: "weekendAllowance",
                summary: "Weekend allowance \(SharedStore.weekendAllowanceMinutes) → \(minutes) min",
                allowance: minutes)
            pendingRelaxations = SharedStore.pendingRelaxations
            relaxationNotice = "A bigger weekend allowance takes effect in "
                + "\(SharedStore.relaxationDelayText). You can cancel "
                + "this in Rules."
            return
        }
        SharedStore.weekendAllowanceMinutes = minutes
        SharedStore.logChange("Weekend allowance set to \(minutes) min")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
    }

    // MARK: - Block window (turning it off is a delayed relaxation)

    func setBlockWindowEnabled(_ enabled: Bool) {
        if !enabled, blockWindowEnabled, blockingEnabled,
           SharedStore.onboardingDone {
            SharedStore.scheduleRelaxation(
                kind: "windowOff", summary: "Turn block window off")
            pendingRelaxations = SharedStore.pendingRelaxations
            relaxationNotice = "The block window stays on for "
                + "\(SharedStore.relaxationDelayText), then turns off. "
                + "You can cancel this in Rules."
            return
        }
        blockWindowEnabled = enabled
        SharedStore.blockWindowEnabled = enabled
        SharedStore.syncActiveSceneFromLegacy()
        SharedStore.logChange(enabled ? "Block window on" : "Block window off")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
    }

    func applyWindowTimes(startMinutes: Int, endMinutes: Int) {
        SharedStore.blockWindowStartMinutes = startMinutes
        SharedStore.blockWindowEndMinutes = endMinutes
        SharedStore.syncActiveSceneFromLegacy()
        SharedStore.logChange("Block window hours updated")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
    }

    // MARK: - Scenes

    func switchScene(to id: String) {
        SharedStore.switchScene(to: id)
        activeSceneID = id
        selection = SharedStore.selection
        allowanceMinutes = SharedStore.allowanceMinutes
        blockWindowEnabled = SharedStore.blockWindowEnabled
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
    }

    /// Leaving strict mode is a relaxation: delayed like the rest,
    /// otherwise strict mode could be switched off on impulse.
    func setUnlockMethod(_ method: UnlockMethod) {
        if blockingEnabled, SharedStore.onboardingDone,
           SharedStore.unlockMethod == .strict, method != .strict {
            SharedStore.scheduleRelaxation(
                kind: "unlockMethod",
                summary: "Leave strict mode (unlock: \(method.title))",
                textValue: method.rawValue)
            pendingRelaxations = SharedStore.pendingRelaxations
            relaxationNotice = "Leaving strict mode takes effect in "
                + "\(SharedStore.relaxationDelayText). Until then, no "
                + "emergency pass and apps can't be deleted. You can "
                + "cancel this in Rules."
            return
        }
        SharedStore.unlockMethod = method
        SharedStore.logChange("Unlock task: \(method.title)")
        ShieldController.syncAntiBypass()
    }

    /// Raising the daily pass limit is also delayed.
    func setEmergencyDailyLimit(_ limit: Int) {
        if blockingEnabled, SharedStore.onboardingDone,
           limit > SharedStore.emergencyDailyLimitCustom {
            SharedStore.scheduleRelaxation(
                kind: "emergencyLimit",
                summary: "Emergency passes \(SharedStore.emergencyDailyLimitCustom) → \(limit) per day",
                allowance: limit)
            pendingRelaxations = SharedStore.pendingRelaxations
            relaxationNotice = "More passes take effect in "
                + "\(SharedStore.relaxationDelayText). You can cancel "
                + "this in Rules."
            return
        }
        SharedStore.emergencyDailyLimitCustom = limit
        SharedStore.logChange("Emergency passes set to \(limit)/day")
    }

    func cancelRelaxation(id: String) {
        SharedStore.cancelRelaxation(id: id)
        pendingRelaxations = SharedStore.pendingRelaxations
    }

    func grantEmergencyPass() {
        guard SharedStore.unlockMethod != .strict,
              SharedStore.emergencyRemainingToday > 0 else { return }
        SharedStore.pendingUnlockRequestedAt = nil
        SharedStore.consumeEmergencyPass()
        SharedStore.logChange("Emergency pass used")
        ActivityScheduler.startEmergencyPass()
    }
}
