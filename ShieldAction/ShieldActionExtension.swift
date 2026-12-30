import Foundation
import ManagedSettings

/// Handles shield button taps.
/// Primary: close the blocked app. Secondary: record an unlock request,
/// post a notification guiding the user back into NoScroll, and close
/// the blocked app — the shield cannot run the unlock task (countdown,
/// breathing, push-ups) or open NoScroll itself, so the notification
/// is the way back in to complete the task and earn the 5-minute
/// emergency pass.
class ShieldActionExtension: ShieldActionDelegate {

    private func handle(
        action: ShieldAction,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        switch action {
        case .primaryButtonPressed:
            SharedStore.recordBlock()
            WidgetRefresher.reload()
            completionHandler(.close)

        case .secondaryButtonPressed:
            guard SharedStore.unlockMethod != .strict,
                  SharedStore.emergencyRemainingToday > 0 else {
                completionHandler(.none)
                return
            }
            SharedStore.pendingUnlockRequestedAt = Date()
            // Enqueue the guide-back notification before completing:
            // once the completion handler runs this extension may be
            // suspended, and a notification added afterwards could be
            // lost. Home also shows "Start unlock task" on open.
            NotificationPoster.postUnlockTaskReminder()
            WidgetRefresher.reload()
            completionHandler(.close)

        @unknown default:
            completionHandler(.none)
        }
    }

    override func handle(
        action: ShieldAction,
        for application: ApplicationToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        handle(action: action, completionHandler: completionHandler)
    }

    override func handle(
        action: ShieldAction,
        for category: ActivityCategoryToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        handle(action: action, completionHandler: completionHandler)
    }

    override func handle(
        action: ShieldAction,
        for webDomain: WebDomainToken,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        handle(action: action, completionHandler: completionHandler)
    }
}
