import Foundation
import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Builds the shield screen shown when a blocked app is opened.
/// Gentle, rotating copy; shows the streak and remaining emergency passes.
class ShieldConfigurationExtension: ShieldConfigurationDataSource {

    private let headlines = [
        "You asked me to stop you here.",
        "Future you says thanks.",
        "Not now. You have better plans.",
        "This is your sign to look up.",
        "Five more minutes of scrolling,\nor five minutes of your life back?",
        "Your streak is worth more than this feed."
    ]

    private func makeConfiguration() -> ShieldConfiguration {
        let dayIndex = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
        let headline = headlines[dayIndex % headlines.count]
        // Display value: 0 if the streak was abandoned days ago.
        let streak = SharedStore.effectiveStreakCount
        let remaining = SharedStore.emergencyRemainingToday

        var subtitle = streak > 0
            ? "Day \(streak) of staying in control."
            : "Stay in control. You've got this."
        if SharedStore.unlockMethod == .strict {
            subtitle = "Strict mode is on — no emergency pass. " + subtitle
        } else if SharedStore.allowanceExhaustedToday {
            subtitle = "Today's allowance is used up. " + subtitle
        }

        // The shield cannot run the unlock task itself; the button sends
        // the user to NoScroll to complete it (see ShieldActionExtension).
        let method = SharedStore.unlockMethod
        let secondaryLabel: ShieldConfiguration.Label? =
            (remaining > 0 && method != .strict)
            ? ShieldConfiguration.Label(
                text: "\(method.shieldButtonText) (\(remaining) left today)",
                color: .systemGray)
            : nil

        return ShieldConfiguration(
            backgroundBlurStyle: .systemMaterialDark,
            backgroundColor: UIColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 1),
            icon: UIImage(systemName: "hand.raised.fill"),
            title: ShieldConfiguration.Label(text: headline, color: .white),
            subtitle: ShieldConfiguration.Label(text: subtitle, color: .systemGray2),
            primaryButtonLabel: ShieldConfiguration.Label(
                text: "OK, back to focus", color: .white),
            primaryButtonBackgroundColor: UIColor(
                red: 0.35, green: 0.55, blue: 1.0, alpha: 1),
            secondaryButtonLabel: secondaryLabel
        )
    }

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(
        shielding application: Application,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(
        shielding webDomain: WebDomain,
        in category: ActivityCategory
    ) -> ShieldConfiguration {
        makeConfiguration()
    }
}
