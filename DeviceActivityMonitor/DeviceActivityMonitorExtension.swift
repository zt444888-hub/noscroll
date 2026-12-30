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
            ShieldController.refresh()
            WidgetRefresher.reload()
        case .blockWindow:
            if SharedStore.blockingEnabled {
                ShieldController.applyShield()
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
            SharedStore.emergencyUntil = nil
            ShieldController.refresh()
        case .dailyAllowance:
            ShieldController.refresh()
        default:
            break
        }
        WidgetRefresher.reload()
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
                if !SharedStore.emergencyActive {
                    ShieldController.applyShield()
                    SharedStore.recordBlock()
                }
            }
        case .emergencyUsed:
            // 5 minutes of emergency use are up.
            SharedStore.emergencyUntil = nil
            ShieldController.refresh()
        default:
            break
        }
        WidgetRefresher.reload()
    }
}
