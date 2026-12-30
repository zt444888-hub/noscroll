import DeviceActivity
import Foundation

/// Receives DeviceActivity callbacks: daily allowance reached, block window
/// start/end, emergency pass expiry and the midnight reset.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        switch activity {
        case .dailyAllowance:
            // New day: date-scoped flags expire on their own; clear stale ones.
            SharedStore.performDailyResetIfNeeded()
            // Delayed rule relaxations whose wait has passed take effect.
            SharedStore.applyDueRelaxations()
            if SharedStore.blockingEnabled {
                SharedStore.recordProtectionDay()
                NotificationPoster.cancelStreakRiskForToday()
            }
            // Restart monitoring if the signature changed — this is
            // what makes a midnight relaxation and the weekday/weekend
            // allowance switch take effect without opening the app.
            // If nothing changed it just refreshes the shield. It does
            // not stop the emergencyPass activity.
            ActivityScheduler.restartMonitoringIfNeeded()
            WidgetRefresher.reload()
        case .blockWindow:
            // Go through refresh(): the window starting does not mean
            // the shield should go up unconditionally (an emergency
            // pass may be active, protection may be off, ...).
            ShieldController.refresh()
            if SharedStore.shouldShieldNow {
                SharedStore.recordBlock()
            }
            WidgetRefresher.reload()
        default:
            break
        }
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        switch activity {
        case .blockWindow:
            ShieldController.refresh()
        case .emergencyPass:
            endEmergencyPassIfCurrent()
            ShieldController.refresh()
        case .dailyAllowance:
            ShieldController.refresh()
        default:
            break
        }
        WidgetRefresher.reload()
    }

    /// Clear emergency state only if this interval end belongs to the
    /// current pass. A previous pass's interval can end after a new
    /// pass has already been granted (e.g. the first pass ended early
    /// via the usage threshold); clearing unconditionally would kill
    /// the new pass. The callback carries no identity, so validate
    /// against the recorded window end: the current pass must still
    /// point at that window end, and that end must actually be due.
    private func endEmergencyPassIfCurrent() {
        let now = Date()
        guard let windowEnd = SharedStore.emergencyWindowEnd else {
            // No recorded window (legacy state): only clear an already
            // expired pass, never an active one.
            if let until = SharedStore.emergencyUntil, until <= now {
                SharedStore.emergencyUntil = nil
            }
            return
        }
        let until = SharedStore.emergencyUntil
        let isCurrentWindow = until == nil
            || abs((until ?? windowEnd).timeIntervalSince(windowEnd)) < 1
        // Slack for callback timing; a newer pass ends well after this.
        let windowIsDue = now >= windowEnd.addingTimeInterval(-90)
        guard isCurrentWindow, windowIsDue else { return }
        SharedStore.emergencyUntil = nil
        SharedStore.emergencyWindowEnd = nil
    }

    override func eventDidReachThreshold(
        _ event: DeviceActivityEvent.Name,
        activity: DeviceActivityName
    ) {
        super.eventDidReachThreshold(event, activity: activity)
        switch event {
        case .allowanceWarning:
            if SharedStore.blockingEnabled {
                NotificationPoster.postAllowanceWarningIfNeeded()
            }
        case .allowanceReached:
            if SharedStore.blockingEnabled {
                SharedStore.allowanceExhaustedToday = true
                // refresh() keeps the shield down during an emergency
                // pass; record a block only if we actually shield.
                ShieldController.refresh()
                if SharedStore.shouldShieldNow {
                    SharedStore.recordBlock()
                }
            }
        case .emergencyUsed:
            // 5 minutes of emergency use are up. Keep
            // emergencyWindowEnd so the later intervalDidEnd can
            // still be validated as belonging to this pass.
            if SharedStore.emergencyUntil != nil {
                SharedStore.emergencyUntil = nil
            }
            ShieldController.refresh()
        default:
            break
        }
        WidgetRefresher.reload()
    }
}
