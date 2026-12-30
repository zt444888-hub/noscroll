import Foundation
import DeviceActivity
import FamilyControls

extension DeviceActivityName {
    static let dailyAllowance = DeviceActivityName("noscroll.dailyAllowance")
    static let blockWindow = DeviceActivityName("noscroll.blockWindow")
    static let emergencyPass = DeviceActivityName("noscroll.emergencyPass")
}

extension DeviceActivityEvent.Name {
    static let allowanceReached = DeviceActivityEvent.Name("noscroll.allowanceReached")
    static let allowanceWarning = DeviceActivityEvent.Name("noscroll.allowanceWarning")
    static let emergencyUsed = DeviceActivityEvent.Name("noscroll.emergencyUsed")
}

/// Starts/stops DeviceActivity monitoring for the daily allowance, the
/// optional block window and emergency passes.
///
/// Note: DeviceActivity schedules have a 15-minute minimum interval, so an
/// emergency pass is a 15-minute window with a 5-minute usage threshold:
/// the shield returns after 5 minutes of actual use, or at window end.
enum ActivityScheduler {
    private static let center = DeviceActivityCenter()

    private static var lastSignature: String {
        get { SharedStore.defaults.string(forKey: "monitorSignature") ?? "" }
        set { SharedStore.defaults.set(newValue, forKey: "monitorSignature") }
    }

    private static var currentSignature: String {
        [
            String(SharedStore.blockingEnabled),
            String(SharedStore.effectiveAllowanceMinutes),
            String(SharedStore.blockWindowEnabled),
            String(SharedStore.blockWindowStartMinutes),
            String(SharedStore.blockWindowEndMinutes),
            String(SharedStore.activeSceneID)
        ].joined(separator: "|")
    }

    /// Restart only when rule parameters changed (e.g. weekday/weekend
    /// allowance rollover). Restarting resets DeviceActivity usage
    /// counting, so avoid it on every app open.
    static func restartMonitoringIfNeeded() {
        guard currentSignature != lastSignature else {
            ShieldController.refresh()
            return
        }
        restartMonitoring()
    }

    /// (Re)start all monitoring based on current settings.
    static func restartMonitoring() {
        lastSignature = currentSignature
        stopAllMonitoring()
        guard SharedStore.blockingEnabled, SharedStore.hasSelection else {
            ShieldController.removeShield()
            if !SharedStore.blockingEnabled { ShieldController.clearAntiBypass() }
            return
        }
        startDailyAllowance()
        if SharedStore.blockWindowEnabled { startBlockWindow() }
        ShieldController.refresh()
    }

    static func stopAllMonitoring() {
        center.stopMonitoring([.dailyAllowance, .blockWindow, .emergencyPass])
    }

    private static func startDailyAllowance() {
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: 0, minute: 0),
            intervalEnd: DateComponents(hour: 23, minute: 59),
            repeats: true
        )
        let selection = SharedStore.selection
        let allowance = max(1, SharedStore.effectiveAllowanceMinutes)
        let event = DeviceActivityEvent(
            applications: selection.applicationTokens,
            categories: selection.categoryTokens,
            webDomains: selection.webDomainTokens,
            threshold: DateComponents(minute: allowance)
        )
        // 80% warning threshold for the gentle heads-up notification.
        let warningMinutes = max(1, Int(Double(allowance) * 0.8))
        let warning = DeviceActivityEvent(
            applications: selection.applicationTokens,
            categories: selection.categoryTokens,
            webDomains: selection.webDomainTokens,
            threshold: DateComponents(minute: warningMinutes)
        )
        try? center.startMonitoring(
            .dailyAllowance,
            during: schedule,
            events: [.allowanceReached: event, .allowanceWarning: warning]
        )
    }

    private static func startBlockWindow() {
        let start = SharedStore.blockWindowStartMinutes
        let end = SharedStore.blockWindowEndMinutes
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: start / 60, minute: start % 60),
            intervalEnd: DateComponents(hour: end / 60, minute: end % 60),
            repeats: true
        )
        try? center.startMonitoring(.blockWindow, during: schedule)
    }

    /// Grant a 5-minute emergency pass (15-minute monitoring window).
    static func startEmergencyPass() {
        let now = Date()
        let windowEnd = now.addingTimeInterval(15 * 60)
        SharedStore.emergencyUntil = windowEnd
        SharedStore.coolingStartedAt = nil
        ShieldController.removeShield()

        let cal = Calendar.current
        let schedule = DeviceActivitySchedule(
            intervalStart: cal.dateComponents([.hour, .minute, .second], from: now),
            intervalEnd: cal.dateComponents([.hour, .minute, .second], from: windowEnd),
            repeats: false
        )
        let selection = SharedStore.selection
        let event = DeviceActivityEvent(
            applications: selection.applicationTokens,
            categories: selection.categoryTokens,
            webDomains: selection.webDomainTokens,
            threshold: DateComponents(minute: 5)
        )
        try? center.startMonitoring(
            .emergencyPass,
            during: schedule,
            events: [.emergencyUsed: event]
        )
    }

    static func endEmergencyPass() {
        SharedStore.emergencyUntil = nil
        center.stopMonitoring([.emergencyPass])
        ShieldController.refresh()
    }
}
