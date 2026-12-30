import Foundation
import UserNotifications
import WidgetKit

/// Helpers usable from the app and extensions: posting the allowance
/// warning and refreshing widget timelines. Local notifications only —
/// no server, nothing leaves the device.
enum NotificationPoster {
    static let allowanceWarningID = "noscroll.allowance80"
    static let unlockTaskID = "noscroll.unlockTask"

    /// Post the "80% of allowance used" warning, at most once per day.
    /// Called from the DeviceActivity monitor when the 80% threshold
    /// event fires.
    ///
    /// The request is added directly without checking authorization
    /// first: the system silently drops it if permission was never
    /// granted, and an async settings check inside a short-lived
    /// extension risks the process being suspended before the add.
    /// The dedupe date is written after the add, not before, so a
    /// failure to enqueue does not suppress the warning all day.
    static func postAllowanceWarningIfNeeded() {
        guard SharedStore.notifyAllowance80 else { return }
        let today = SharedStore.dayKey(for: Date())
        guard !SharedStore.dayKeyMatches(
            SharedStore.lastAllowanceWarningDate, Date()) else { return }

        let content = UNMutableNotificationContent()
        content.title = "Almost at your limit"
        content.body = "You've used about 80% of today's "
            + "\(SharedStore.effectiveAllowanceMinutes)-minute allowance. "
            + "A good moment to wrap up."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: allowanceWarningID, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
        SharedStore.lastAllowanceWarningDate = today
    }

    /// Guide the user back into NoScroll to complete the unlock task.
    /// Posted by the shield action extension, which cannot open the app
    /// itself; tapping the notification does. Reuses one identifier so
    /// repeated shield taps replace rather than stack notifications.
    static func postUnlockTaskReminder() {
        let method = SharedStore.unlockMethod
        let content = UNMutableNotificationContent()
        content.title = "Finish your unlock task"
        switch method {
        case .strict:
            content.body = "Strict mode is on — no emergency pass. "
                + "Open NoScroll to check your rules."
        case .wait:
            content.body = "Open NoScroll and wait "
                + "\(SharedStore.coolingSeconds)s to earn a 5-minute "
                + "emergency pass."
        case .breathe:
            content.body = "Open NoScroll and breathe "
                + "\(SharedStore.breathingCount)x to earn a 5-minute "
                + "emergency pass."
        case .pushups:
            content.body = "Open NoScroll and do "
                + "\(SharedStore.pushupCount) push-ups to earn a "
                + "5-minute emergency pass."
        }
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: unlockTaskID, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    /// Cancel today's streak-risk reminder (protection is on today).
    static func cancelStreakRiskForToday() {
        let today = Date()
        let c = Calendar.current.dateComponents(
            [.year, .month, .day], from: today)
        // Also cancel the legacy unpadded identifier, in case the
        // reminder was scheduled by an older build.
        let legacy = "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [
                "noscroll.streakRisk.\(SharedStore.dayKey(for: today))",
                "noscroll.streakRisk.\(legacy)"
            ])
    }
}

/// Ask WidgetKit to reload timelines after state changes.
enum WidgetRefresher {
    static func reload() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}
