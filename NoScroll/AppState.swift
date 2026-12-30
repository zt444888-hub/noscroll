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
        AppState.mergedPendingRelaxations()
    @Published var showPaywall = false
    @Published var showFreeLimitAlert = false
    /// Accurate description of what the free-plan truncation removed.
    @Published var freeLimitMessage =
        "The free plan blocks up to 3 individual apps. Categories and "
        + "websites are Pro features."
    /// Message shown when a relaxation was queued instead of applied.
    @Published var relaxationNotice: String?
    /// Message shown when protection cannot be turned on (no Screen Time
    /// access, or nothing selected to block).
    @Published var blockingNotice: String?

    var isAuthorized: Bool { authorizationStatus == .approved }
    /// Authorization was granted during onboarding but later revoked in
    /// iOS Settings — blocking silently stops working until re-granted.
    var authorizationRevoked: Bool {
        SharedStore.onboardingDone && authorizationStatus != .approved
    }
    var freeAppLimit: Int { 3 }

    /// Anything at all selected to block (apps, categories or websites).
    var hasSelection: Bool { Self.selectionIsNonEmpty(SharedStore.selection) }

    /// Protection can actually work right now.
    var canProtect: Bool { isAuthorized && hasSelection }

    static func selectionIsNonEmpty(_ selection: FamilyActivitySelection) -> Bool {
        !selection.applicationTokens.isEmpty
            || !selection.categoryTokens.isEmpty
            || !selection.webDomainTokens.isEmpty
    }

    static func selectionCount(_ selection: FamilyActivitySelection) -> Int {
        selection.applicationTokens.count
            + selection.categoryTokens.count
            + selection.webDomainTokens.count
    }

    /// Free plan: at most 3 individual apps, no categories, no websites.
    /// A category or website selection is over the limit even with
    /// zero individual apps, because one category covers many apps.
    func isWithinFreeLimit(_ selection: FamilyActivitySelection) -> Bool {
        selection.applicationTokens.count <= freeAppLimit
            && selection.categoryTokens.isEmpty
            && selection.webDomainTokens.isEmpty
    }

    func selectionEqualsCurrent(_ other: FamilyActivitySelection) -> Bool {
        let current = SharedStore.selection
        return current.applicationTokens == other.applicationTokens
            && current.categoryTokens == other.categoryTokens
            && current.webDomainTokens == other.webDomainTokens
    }

    // MARK: - Refresh

    func refresh() {
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        // AppState-owned pending relaxations first (SharedStore's
        // applyDueRelaxations does not know their kinds and would drop
        // them), then the SharedStore-owned ones.
        let appliedOwn = applyDueOwnRelaxations()
        let appliedShared = SharedStore.applyDueRelaxations()
        if appliedOwn || appliedShared {
            if SharedStore.blockingEnabled {
                ActivityScheduler.restartMonitoring()
            } else {
                // e.g. a delayed "protection off" came due: stop
                // monitoring and remove the shield even though the
                // blocking switch is now off.
                ActivityScheduler.stopAllMonitoring()
                ShieldController.removeShield()
                ShieldController.clearAntiBypass()
            }
        }
        selection = SharedStore.selection
        blockingEnabled = SharedStore.blockingEnabled
        manualBlock = SharedStore.manualBlock
        allowanceMinutes = SharedStore.allowanceMinutes
        blockWindowEnabled = SharedStore.blockWindowEnabled
        activeSceneID = SharedStore.activeSceneID
        syncPendingRelaxations()
        SharedStore.performDailyResetIfNeeded()
        if blockingEnabled {
            if canProtect {
                // Only count the streak when protection can really run:
                // authorized and something selected.
                SharedStore.recordProtectionDay()
                if SharedStore.effectiveAllowanceMinutes == 0 {
                    SharedStore.allowanceExhaustedToday = true
                }
                // Picks up weekday/weekend allowance changes.
                ActivityScheduler.restartMonitoringIfNeeded()
            } else {
                // Protection is switched on but cannot work (access
                // revoked or empty list). Don't count the day, and
                // don't leave a stale shield behind.
                ShieldController.removeShield()
            }
        } else {
            ActivityScheduler.stopAllMonitoring()
            ShieldController.removeShield()
            ShieldController.clearAntiBypass()
        }
        // Leaving strict mode (e.g. a delayed unlock-method change
        // that just came due) must lift the anti-deletion lock, and
        // entering strict must apply it.
        ShieldController.syncAntiBypass()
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
        if isAuthorized, blockingEnabled, hasSelection {
            SharedStore.recordProtectionDay()
            ActivityScheduler.restartMonitoring()
        }
        WidgetRefresher.reload()
    }

    // MARK: - Selection (shrinking the list is a delayed relaxation)

    /// Persist a new selection, enforcing the free-plan limit.
    /// Free plan truncation policy: categories and websites are removed
    /// entirely (they are Pro features) and only the first 3 individual
    /// apps are kept; the user is told exactly what was removed.
    /// Removing anything from the block list while protection is on is
    /// queued with a delay; adding applies immediately. The shrink
    /// check is a set comparison — swapping one app for another still
    /// unblocks the removed app, so it is a relaxation even when the
    /// total count stays the same.
    func saveSelection(_ newSelection: FamilyActivitySelection, isPro: Bool) {
        var toSave = newSelection
        if !isPro, !isWithinFreeLimit(newSelection) {
            var removed: [String] = []
            if newSelection.applicationTokens.count > freeAppLimit {
                removed.append(
                    "\(newSelection.applicationTokens.count - freeAppLimit) "
                    + "extra app(s) beyond the first \(freeAppLimit)")
                toSave.applicationTokens =
                    Set(newSelection.applicationTokens.prefix(freeAppLimit))
            }
            if !newSelection.categoryTokens.isEmpty {
                removed.append(
                    "\(newSelection.categoryTokens.count) category(ies)")
                toSave.categoryTokens = []
            }
            if !newSelection.webDomainTokens.isEmpty {
                removed.append(
                    "\(newSelection.webDomainTokens.count) website(s)")
                toSave.webDomainTokens = []
            }
            freeLimitMessage =
                "The free plan blocks up to \(freeAppLimit) individual "
                + "apps; categories and websites are Pro features. "
                + "Removed: " + removed.joined(separator: ", ") + "."
            showFreeLimitAlert = true
        }
        // Picker closed with no change: don't save, don't log, and
        // don't restart monitoring (restarting resets usage counting).
        if selectionEqualsCurrent(toSave) {
            WidgetRefresher.reload()
            return
        }
        let old = SharedStore.selection
        let shrinks = !old.applicationTokens.isSubset(of: toSave.applicationTokens)
            || !old.categoryTokens.isSubset(of: toSave.categoryTokens)
            || !old.webDomainTokens.isSubset(of: toSave.webDomainTokens)
        if blockingEnabled, SharedStore.onboardingDone, shrinks {
            let data = try? JSONEncoder().encode(toSave)
            SharedStore.scheduleRelaxation(
                kind: "selection",
                summary: "Block fewer apps/categories/websites "
                    + "(\(Self.selectionCount(old)) → "
                    + "\(Self.selectionCount(toSave)) selected)",
                selectionData: data)
            syncPendingRelaxations()
            relaxationNotice = "Removing apps, categories or websites "
                + "takes effect in \(SharedStore.relaxationDelayText). "
                + "Your current list stays active until then. You can "
                + "cancel this in Rules."
            WidgetRefresher.reload()
            return
        }
        selection = toSave
        SharedStore.selection = toSave
        SharedStore.syncActiveSceneFromLegacy()
        SharedStore.logChange(
            "Blocked apps updated (\(Self.selectionCount(toSave)) selected)")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
        WidgetRefresher.reload()
    }

    // MARK: - Protection on/off (turning off is a delayed relaxation)

    func setBlockingEnabled(_ enabled: Bool) {
        authorizationStatus = AuthorizationCenter.shared.authorizationStatus
        if enabled {
            // Never pretend to protect with no access or an empty list.
            guard isAuthorized else {
                blockingNotice = authorizationStatus == .denied
                    ? "Screen Time access is denied, so NoScroll can't "
                        + "block anything. Allow it in iOS Settings > "
                        + "Screen Time, then turn protection on."
                    : "Allow Screen Time access first — NoScroll can't "
                        + "block apps without it."
                WidgetRefresher.reload()
                return
            }
            guard hasSelection else {
                blockingNotice = "Choose at least one app, category or "
                    + "website to block first — protection with an empty "
                    + "list blocks nothing."
                WidgetRefresher.reload()
                return
            }
        }
        if !enabled, blockingEnabled, SharedStore.onboardingDone {
            SharedStore.scheduleRelaxation(
                kind: "blockingOff", summary: "Turn protection off")
            syncPendingRelaxations()
            relaxationNotice = "Protection stays on for "
                + "\(SharedStore.relaxationDelayText), then turns off. "
                + "You can cancel this in Rules."
            WidgetRefresher.reload()
            return
        }
        blockingEnabled = enabled
        SharedStore.blockingEnabled = enabled
        SharedStore.logChange(enabled ? "Protection on" : "Protection off")
        if enabled {
            SharedStore.recordProtectionDay()
            if SharedStore.effectiveAllowanceMinutes == 0 {
                SharedStore.allowanceExhaustedToday = true
            }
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
        WidgetRefresher.reload()
    }

    func setManualBlock(_ on: Bool) {
        if on, !blockingEnabled {
            setBlockingEnabled(true)
            guard blockingEnabled else {
                // Protection could not be turned on (notice already
                // shown); don't leave a manual block flag behind.
                manualBlock = false
                SharedStore.manualBlock = false
                WidgetRefresher.reload()
                return
            }
        }
        manualBlock = on
        SharedStore.manualBlock = on
        ShieldController.refresh()
        // Manual blocking is the user asking for the shield, not the
        // shield stopping them — it must not inflate "blocks today".
        WidgetRefresher.reload()
    }

    // MARK: - Allowance (raising it is a delayed relaxation)

    func setAllowance(_ minutes: Int) {
        guard minutes != SharedStore.allowanceMinutes else { return }
        if blockingEnabled, SharedStore.onboardingDone,
           minutes > SharedStore.allowanceMinutes {
            SharedStore.scheduleRelaxation(
                kind: "allowance",
                summary: "Daily allowance \(SharedStore.allowanceMinutes) → \(minutes) min",
                allowance: minutes)
            syncPendingRelaxations()
            relaxationNotice = "A bigger allowance takes effect in "
                + "\(SharedStore.relaxationDelayText). Today's limit "
                + "doesn't change. You can cancel this in Rules."
            WidgetRefresher.reload()
            return
        }
        allowanceMinutes = minutes
        SharedStore.allowanceMinutes = minutes
        // Tightening must not hand back time already used up: if
        // today's allowance was exhausted it stays exhausted. A zero
        // allowance means blocked right away.
        if minutes == 0 {
            SharedStore.allowanceExhaustedToday = true
        }
        SharedStore.syncActiveSceneFromLegacy()
        SharedStore.logChange("Daily allowance set to \(minutes) min")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
        WidgetRefresher.reload()
    }

    /// Pro weekend allowance; raising it is also delayed.
    func setWeekendAllowance(_ minutes: Int) {
        guard minutes != SharedStore.weekendAllowanceMinutes else { return }
        if blockingEnabled, SharedStore.onboardingDone,
           minutes > SharedStore.weekendAllowanceMinutes {
            SharedStore.scheduleRelaxation(
                kind: "weekendAllowance",
                summary: "Weekend allowance \(SharedStore.weekendAllowanceMinutes) → \(minutes) min",
                allowance: minutes)
            syncPendingRelaxations()
            relaxationNotice = "A bigger weekend allowance takes effect in "
                + "\(SharedStore.relaxationDelayText). You can cancel "
                + "this in Rules."
            WidgetRefresher.reload()
            return
        }
        SharedStore.weekendAllowanceMinutes = minutes
        SharedStore.logChange("Weekend allowance set to \(minutes) min")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
        WidgetRefresher.reload()
    }

    /// Turning the weekend allowance on (or off) is a relaxation when
    /// it makes the effective allowance bigger on any day — e.g.
    /// switching it on on a Saturday (or the Friday before) with a
    /// larger weekend limit, or switching it off when the weekend
    /// limit was the stricter one.
    func setWeekendAllowanceEnabled(_ enabled: Bool) {
        guard enabled != SharedStore.useWeekendAllowance else { return }
        func weekendEffective(useWeekend: Bool) -> Int {
            (SharedStore.isPro && useWeekend)
                ? SharedStore.weekendAllowanceMinutes
                : SharedStore.allowanceMinutes
        }
        let beforeWeekend = weekendEffective(
            useWeekend: SharedStore.useWeekendAllowance)
        let afterWeekend = weekendEffective(useWeekend: enabled)
        if blockingEnabled, SharedStore.onboardingDone,
           afterWeekend > beforeWeekend {
            scheduleOwnRelaxation(
                kind: "weekendToggle",
                summary: enabled
                    ? "Weekend allowance on (weekends \(beforeWeekend) → \(afterWeekend) min)"
                    : "Weekend allowance off (weekends \(beforeWeekend) → \(afterWeekend) min)",
                textValue: enabled ? "true" : "false",
                notice: "That change makes the weekend allowance "
                    + "bigger, so it takes effect in "
                    + "\(SharedStore.relaxationDelayText). You can "
                    + "cancel this in Rules.")
            return
        }
        SharedStore.useWeekendAllowance = enabled
        SharedStore.logChange(enabled ? "Weekend allowance on"
                                      : "Weekend allowance off")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
        WidgetRefresher.reload()
    }

    // MARK: - Block window (turning it off / shrinking it is delayed)

    func setBlockWindowEnabled(_ enabled: Bool) {
        guard enabled != blockWindowEnabled else { return }
        if !enabled, blockWindowEnabled, blockingEnabled,
           SharedStore.onboardingDone {
            SharedStore.scheduleRelaxation(
                kind: "windowOff", summary: "Turn block window off")
            syncPendingRelaxations()
            relaxationNotice = "The block window stays on for "
                + "\(SharedStore.relaxationDelayText), then turns off. "
                + "You can cancel this in Rules."
            WidgetRefresher.reload()
            return
        }
        blockWindowEnabled = enabled
        SharedStore.blockWindowEnabled = enabled
        SharedStore.syncActiveSceneFromLegacy()
        SharedStore.logChange(enabled ? "Block window on" : "Block window off")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
        WidgetRefresher.reload()
    }

    /// Minutes-of-day covered by a window (handles overnight windows).
    static func windowMinuteSet(start: Int, end: Int) -> Set<Int> {
        guard start != end else { return [] }
        var minutes = Set<Int>()
        var cursor = start
        while cursor != end {
            minutes.insert(cursor)
            cursor = (cursor + 1) % (24 * 60)
        }
        return minutes
    }

    func applyWindowTimes(startMinutes: Int, endMinutes: Int) {
        // Equal start/end is ambiguous (never vs. all day) — Rules
        // blocks it in the UI; refuse here too.
        guard startMinutes != endMinutes else { return }
        guard startMinutes != SharedStore.blockWindowStartMinutes
                || endMinutes != SharedStore.blockWindowEndMinutes
        else { return }   // no change: don't save, don't restart
        // Shrinking or shifting the window while it is active unblocks
        // some minutes that are blocked today: delayed relaxation.
        if blockingEnabled, SharedStore.onboardingDone,
           SharedStore.blockWindowEnabled {
            let oldSet = Self.windowMinuteSet(
                start: SharedStore.blockWindowStartMinutes,
                end: SharedStore.blockWindowEndMinutes)
            let newSet = Self.windowMinuteSet(start: startMinutes,
                                              end: endMinutes)
            if !oldSet.isSubset(of: newSet) {
                scheduleOwnRelaxation(
                    kind: "windowTimes",
                    summary: "Block window hours change",
                    textValue: "\(startMinutes),\(endMinutes)",
                    notice: "Shortening or moving the block window "
                        + "takes effect in "
                        + "\(SharedStore.relaxationDelayText). The "
                        + "current hours stay active until then. You "
                        + "can cancel this in Rules.")
                return
            }
        }
        SharedStore.blockWindowStartMinutes = startMinutes
        SharedStore.blockWindowEndMinutes = endMinutes
        SharedStore.syncActiveSceneFromLegacy()
        SharedStore.logChange("Block window hours updated")
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
        WidgetRefresher.reload()
    }

    // MARK: - Scenes

    /// Switching to a looser scene (bigger allowance, window off or
    /// shorter/shifted, fewer blocked apps/categories/websites) while
    /// protection is on is a delayed relaxation, exactly like loosening
    /// the same rule directly. Tightening scenes apply instantly.
    func switchScene(to id: String) {
        guard id != activeSceneID,
              let target = SharedStore.scenes.first(where: { $0.id == id })
        else { return }
        if blockingEnabled, SharedStore.onboardingDone,
           sceneIsRelaxation(target) {
            scheduleOwnRelaxation(
                kind: "sceneSwitch",
                summary: "Switch to \(target.name) scene",
                textValue: id,
                notice: "The \(target.name) scene is looser than your "
                    + "current rule, so switching takes effect in "
                    + "\(SharedStore.relaxationDelayText). You can "
                    + "cancel this in Rules.")
            return
        }
        applySceneSwitch(to: id, preserveExhausted: true)
    }

    private func sceneIsRelaxation(_ target: SharedStore.RuleScene) -> Bool {
        // Compare against the stricter of the weekday allowance and
        // today's effective (weekend-aware) allowance, so a scene
        // can't loosen today or a future weekday unnoticed.
        let currentAllowance = min(SharedStore.allowanceMinutes,
                                   SharedStore.effectiveAllowanceMinutes)
        if target.allowanceMinutes > currentAllowance {
            return true
        }
        if SharedStore.blockWindowEnabled {
            if !target.windowEnabled { return true }
            let oldSet = Self.windowMinuteSet(
                start: SharedStore.blockWindowStartMinutes,
                end: SharedStore.blockWindowEndMinutes)
            let newSet = Self.windowMinuteSet(
                start: target.windowStartMinutes,
                end: target.windowEndMinutes)
            if !oldSet.isSubset(of: newSet) { return true }
        }
        // A scene with no selection keeps the current list (see
        // SharedStore.switchScene), so only compare a real selection.
        if let data = target.selectionData,
           let decoded = try? JSONDecoder().decode(
               FamilyActivitySelection.self, from: data),
           Self.selectionIsNonEmpty(decoded) {
            let old = SharedStore.selection
            if !old.applicationTokens.isSubset(of: decoded.applicationTokens)
                || !old.categoryTokens.isSubset(of: decoded.categoryTokens)
                || !old.webDomainTokens.isSubset(of: decoded.webDomainTokens) {
                return true
            }
        }
        return false
    }

    private func applySceneSwitch(to id: String, preserveExhausted: Bool) {
        let wasExhausted = SharedStore.allowanceExhaustedToday
        SharedStore.switchScene(to: id)
        // An instant (tightening) switch must not hand back an
        // allowance that was already used up today.
        if preserveExhausted, wasExhausted {
            SharedStore.allowanceExhaustedToday = true
        }
        if SharedStore.allowanceMinutes == 0 {
            SharedStore.allowanceExhaustedToday = true
        }
        enforceFreeLimitOnCurrentSelection()
        activeSceneID = SharedStore.activeSceneID
        selection = SharedStore.selection
        allowanceMinutes = SharedStore.allowanceMinutes
        blockWindowEnabled = SharedStore.blockWindowEnabled
        if blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
        WidgetRefresher.reload()
    }

    /// After a scene switch, a free-plan user must not end up blocking
    /// categories/websites or more than 3 apps via a scene saved while
    /// they were Pro. Same truncation policy as saveSelection.
    private func enforceFreeLimitOnCurrentSelection() {
        guard !SharedStore.isPro else { return }
        var current = SharedStore.selection
        guard !isWithinFreeLimit(current) else { return }
        if current.applicationTokens.count > freeAppLimit {
            current.applicationTokens =
                Set(current.applicationTokens.prefix(freeAppLimit))
        }
        current.categoryTokens = []
        current.webDomainTokens = []
        SharedStore.selection = current
        SharedStore.syncActiveSceneFromLegacy()
        freeLimitMessage =
            "The free plan blocks up to \(freeAppLimit) individual "
            + "apps; categories and websites are Pro features, so "
            + "this scene's list was trimmed to fit."
        showFreeLimitAlert = true
    }

    // MARK: - Unlock task (easier = delayed relaxation)

    /// Rough friction of each unlock method, in seconds of effort.
    /// Used only to decide whether switching methods makes unlocking
    /// easier (delayed) or harder (instant).
    private func unlockFriction(_ method: UnlockMethod) -> Int {
        switch method {
        case .wait: return SharedStore.coolingSeconds
        case .breathe: return SharedStore.breathingCount * 8
        case .pushups: return SharedStore.pushupCount * 3
        case .strict: return Int.max
        }
    }

    /// Leaving strict mode — or switching to any easier unlock task —
    /// is a relaxation: delayed like the rest, otherwise the task
    /// could be swapped for the easiest one on impulse.
    func setUnlockMethod(_ method: UnlockMethod) {
        let current = SharedStore.unlockMethod
        guard method != current else { return }
        if blockingEnabled, SharedStore.onboardingDone,
           unlockFriction(method) < unlockFriction(current) {
            SharedStore.scheduleRelaxation(
                kind: "unlockMethod",
                summary: current == .strict
                    ? "Leave strict mode (unlock: \(method.title))"
                    : "Easier unlock task: \(method.title)",
                textValue: method.rawValue)
            syncPendingRelaxations()
            relaxationNotice = current == .strict
                ? "Leaving strict mode takes effect in "
                    + "\(SharedStore.relaxationDelayText). Until then, "
                    + "no emergency pass and apps can't be deleted. "
                    + "You can cancel this in Rules."
                : "An easier unlock task takes effect in "
                    + "\(SharedStore.relaxationDelayText). You can "
                    + "cancel this in Rules."
            WidgetRefresher.reload()
            return
        }
        SharedStore.unlockMethod = method
        SharedStore.logChange("Unlock task: \(method.title)")
        ShieldController.syncAntiBypass()
        WidgetRefresher.reload()
    }

    /// Lowering an unlock-task parameter makes unlocking easier, so it
    /// is delayed while protection is on; raising it is instant.
    func setCoolingSeconds(_ seconds: Int) {
        setUnlockParameter(kind: "unlockParam.cooling",
                           label: "Cooling-off",
                           current: SharedStore.coolingSeconds,
                           new: seconds, unit: "s") {
            SharedStore.coolingSeconds = $0
        }
    }

    func setBreathingCount(_ count: Int) {
        setUnlockParameter(kind: "unlockParam.breathing",
                           label: "Breaths",
                           current: SharedStore.breathingCount,
                           new: count, unit: "") {
            SharedStore.breathingCount = $0
        }
    }

    func setPushupCount(_ count: Int) {
        setUnlockParameter(kind: "unlockParam.pushups",
                           label: "Push-ups",
                           current: SharedStore.pushupCount,
                           new: count, unit: "") {
            SharedStore.pushupCount = $0
        }
    }

    private func setUnlockParameter(kind: String, label: String,
                                    current: Int, new: Int, unit: String,
                                    apply: (Int) -> Void) {
        guard new != current else { return }
        if blockingEnabled, SharedStore.onboardingDone, new < current {
            scheduleOwnRelaxation(
                kind: kind,
                summary: "\(label) \(current)\(unit) → \(new)\(unit)",
                intValue: new,
                notice: "Making the unlock task easier takes effect in "
                    + "\(SharedStore.relaxationDelayText). You can "
                    + "cancel this in Rules.")
            return
        }
        apply(new)
        SharedStore.logChange("\(label) set to \(new)\(unit)")
        WidgetRefresher.reload()
    }

    /// Raising the daily pass limit is also delayed.
    func setEmergencyDailyLimit(_ limit: Int) {
        guard limit != SharedStore.emergencyDailyLimitCustom else { return }
        if blockingEnabled, SharedStore.onboardingDone,
           limit > SharedStore.emergencyDailyLimitCustom {
            SharedStore.scheduleRelaxation(
                kind: "emergencyLimit",
                summary: "Emergency passes \(SharedStore.emergencyDailyLimitCustom) → \(limit) per day",
                allowance: limit)
            syncPendingRelaxations()
            relaxationNotice = "More passes take effect in "
                + "\(SharedStore.relaxationDelayText). You can cancel "
                + "this in Rules."
            WidgetRefresher.reload()
            return
        }
        SharedStore.emergencyDailyLimitCustom = limit
        SharedStore.logChange("Emergency passes set to \(limit)/day")
        WidgetRefresher.reload()
    }

    func cancelRelaxation(id: String) {
        if Self.ownPendingRelaxations().contains(where: { $0.id == id }) {
            if let item = Self.ownPendingRelaxations()
                .first(where: { $0.id == id }) {
                SharedStore.logChange(
                    "Cancelled scheduled change: \(item.summary)")
            }
            Self.saveOwnPendingRelaxations(
                Self.ownPendingRelaxations().filter { $0.id != id })
        } else {
            SharedStore.cancelRelaxation(id: id)
        }
        syncPendingRelaxations()
        WidgetRefresher.reload()
    }

    // MARK: - Emergency pass

    func grantEmergencyPass() {
        // Only when apps are actually shielded right now — a pass
        // spent while nothing is blocked is a pass wasted.
        guard SharedStore.unlockMethod != .strict,
              SharedStore.emergencyRemainingToday > 0,
              SharedStore.shouldShieldNow else { return }
        // Start first, consume only on success, so a failed start
        // does not burn one of today's passes.
        guard ActivityScheduler.startEmergencyPass() else {
            blockingNotice = "Couldn't start the emergency pass, so "
                + "it wasn't used. Try again in a moment."
            WidgetRefresher.reload()
            return
        }
        SharedStore.pendingUnlockRequestedAt = nil
        SharedStore.consumeEmergencyPass()
        SharedStore.logChange("Emergency pass used")
        WidgetRefresher.reload()
    }

    // MARK: - AppState-owned pending relaxations
    //
    // SharedStore.applyDueRelaxations only knows its own kinds
    // (allowance / weekendAllowance / selection / blockingOff /
    // windowOff / unlockMethod / emergencyLimit) and silently drops
    // unknown kinds — including from the monitor extension, which
    // could run before the app. Newer relaxation kinds (scene switch,
    // window hours, weekend toggle, unlock parameters) therefore live
    // in a separate App Group key owned by AppState, are merged into
    // `pendingRelaxations` for display/cancellation, and are applied
    // by refresh() once due. Trade-off: they take effect on the next
    // app foreground after the delay, not in the background — the
    // safe direction for an anti-bypass delay.

    private struct OwnPendingRelaxation: Codable {
        var id: String
        var kind: String
        var summary: String
        var effectiveAt: Date
        var textValue: String?
        var intValue: Int?
    }

    private static let ownPendingKey = "appStatePendingRelaxationsV1"

    private static func ownPendingRelaxations() -> [OwnPendingRelaxation] {
        guard let data = SharedStore.defaults.data(forKey: ownPendingKey),
              let decoded = try? JSONDecoder().decode(
                  [OwnPendingRelaxation].self, from: data)
        else { return [] }
        return decoded
    }

    private static func saveOwnPendingRelaxations(
        _ items: [OwnPendingRelaxation]) {
        if let data = try? JSONEncoder().encode(items) {
            SharedStore.defaults.set(data, forKey: ownPendingKey)
        }
    }

    private static func mergedPendingRelaxations()
        -> [SharedStore.PendingRelaxation] {
        let own = ownPendingRelaxations().map { item in
            SharedStore.PendingRelaxation(
                id: item.id, kind: item.kind, summary: item.summary,
                effectiveAt: item.effectiveAt, allowance: item.intValue,
                selectionData: nil, textValue: item.textValue,
                baseSceneID: nil)
        }
        return (SharedStore.pendingRelaxations + own)
            .sorted { $0.effectiveAt < $1.effectiveAt }
    }

    private func syncPendingRelaxations() {
        pendingRelaxations = Self.mergedPendingRelaxations()
    }

    private func scheduleOwnRelaxation(kind: String, summary: String,
                                       textValue: String? = nil,
                                       intValue: Int? = nil,
                                       notice: String) {
        let pending = OwnPendingRelaxation(
            id: UUID().uuidString, kind: kind, summary: summary,
            effectiveAt: Date().addingTimeInterval(
                SharedStore.relaxationDelay),
            textValue: textValue, intValue: intValue)
        // One pending change per kind; the newest request wins.
        Self.saveOwnPendingRelaxations(
            Self.ownPendingRelaxations().filter { $0.kind != kind }
            + [pending])
        SharedStore.logChange(
            "Scheduled (\(SharedStore.relaxationDelayText)): \(summary)")
        syncPendingRelaxations()
        relaxationNotice = notice
        WidgetRefresher.reload()
    }

    /// Apply due AppState-owned relaxations. Returns true if anything
    /// changed (caller restarts/stops monitoring accordingly).
    @discardableResult
    private func applyDueOwnRelaxations() -> Bool {
        let now = Date()
        let all = Self.ownPendingRelaxations()
        let due = all.filter { $0.effectiveAt <= now }
            .sorted { $0.effectiveAt < $1.effectiveAt }
        guard !due.isEmpty else { return false }
        for item in due {
            switch item.kind {
            case "sceneSwitch":
                if let id = item.textValue,
                   SharedStore.scenes.contains(where: { $0.id == id }) {
                    // The delay has passed: this is the scheduled
                    // relaxation, so an exhausted allowance may reset
                    // with the new scene.
                    applySceneSwitch(to: id, preserveExhausted: false)
                }
            case "windowTimes":
                let parts = (item.textValue ?? "")
                    .split(separator: ",").compactMap { Int($0) }
                if parts.count == 2, parts[0] != parts[1] {
                    SharedStore.blockWindowStartMinutes = parts[0]
                    SharedStore.blockWindowEndMinutes = parts[1]
                    SharedStore.syncActiveSceneFromLegacy()
                }
            case "weekendToggle":
                if let text = item.textValue {
                    SharedStore.useWeekendAllowance = (text == "true")
                }
            case "unlockParam.cooling":
                if let value = item.intValue {
                    SharedStore.coolingSeconds = value
                }
            case "unlockParam.breathing":
                if let value = item.intValue {
                    SharedStore.breathingCount = value
                }
            case "unlockParam.pushups":
                if let value = item.intValue {
                    SharedStore.pushupCount = value
                }
            default:
                break
            }
            SharedStore.logChange("Applied scheduled change: \(item.summary)")
        }
        Self.saveOwnPendingRelaxations(all.filter { $0.effectiveAt > now })
        return true
    }
}
