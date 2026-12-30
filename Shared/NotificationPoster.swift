import Foundation
import UserNotifications
import WidgetKit

/// Helpers usable from the app and extensions: posting the allowance
/// warning and refreshing widget timelines. Local notifications only —
/// no server, nothing leaves the device.
enum NotificationPoster {
    static let allowanceWarningID = "noscroll.allowance80"

    /// Post the "80% of allowance used" warning, at most once per day.
    /// Called from the DeviceActivity monitor when the 80% threshold
    /// event fires. Respects the user's toggle and system permission.
    static func postAllowanceWarningIfNeeded() {
        guard SharedStore.notifyAllowance80 else { return }
        let today = SharedStore.dayKey(for: Date())
        guard SharedStore.lastAllowanceWarningDate != today else { return }
        SharedStore.lastAllowanceWarningDate = today

        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
            else { return }
            let content = UNMutableNotificationContent()
            content.title = "Almost at your limit"
            content.body = "You've used about 80% of today's "
                + "\(SharedStore.effectiveAllowanceMinutes)-minute allowance. "
                + "A good moment to wrap up."
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: allowanceWarningID, content: content, trigger: nil)
            center.add(request)
        }
    }

    /// Cancel today's streak-risk reminder (protection is on today).
    static func cancelStreakRiskForToday() {
        let id = "noscroll.streakRisk.\(SharedStore.dayKey(for: Date()))"
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [id])
    }
}

/// Ask WidgetKit to reload timelines after state changes.
enum WidgetRefresher {
    static func reload() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}
