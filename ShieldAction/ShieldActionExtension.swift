import Foundation
import ManagedSettings

/// Handles shield button taps.
/// Primary: close the blocked app. Secondary: record an unlock request
/// and close the blocked app — the shield cannot run the unlock task
/// (countdown, breathing, push-ups), so the user opens NoScroll and
/// completes the task there to earn the 5-minute emergency pass.
class ShieldActionExtension: ShieldActionDelegate {

    private func handle(
        action: ShieldAction,
        completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
        switch action {
        case .primaryButtonPressed:
            SharedStore.recordBlock()
            SharedStore.coolingStartedAt = nil
            WidgetRefresher.reload()
            completionHandler(.close)

        case .secondaryButtonPressed:
            guard SharedStore.unlockMethod != .strict,
                  SharedStore.emergencyRemainingToday > 0 else {
                completionHandler(.none)
                return
            }
            SharedStore.pendingUnlockRequestedAt = Date()
            // Close the blocked app; Home shows "Start unlock task".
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
