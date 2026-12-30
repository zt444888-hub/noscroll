import Foundation
import UserNotifications

/// Local notification scheduling for the app target.
///
/// Only four kinds, all gentle and infrequent:
/// 1. Allowance 80% warning (posted by the monitor extension).
/// 2. Streak-at-risk, evenings when protection hasn't been on today.
/// 3. Sunday weekly report reminder.
/// 4. Trial day-6 reminder (scheduled by StoreManager).
/// Never an "unlocked" notification — that would lure users back.
@MainActor
enum NotificationManager {
    static let streakRiskPrefix = "noscroll.streakRisk."
    static let weeklyReportPrefix = "noscroll.weeklyReport."

    /// Request permission once, at a sensible moment (onboarding done
    /// or first protection enable). Safe to call repeatedly.
    /// - Parameter onGranted: run on the main actor once permission is
    ///   (or already was) granted, so callers can schedule reminders
    ///   that were waiting on authorization — e.g. the trial reminder
    ///   after a purchase.
    static func requestPermissionIfNeeded(
        onGranted: (@MainActor () -> Void)? = nil) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional:
                if let onGranted {
                    Task { @MainActor in onGranted() }
                }
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if granted {
                        Task { @MainActor in
                            rescheduleAll()
                            onGranted?()
                        }
                    }
                }
            default:
                break
            }
        }
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current()
            .notificationSettings().authorizationStatus
    }

    /// Rebuild the rolling schedule. Call on app refresh and whenever
    /// a notification toggle changes.
    static func rescheduleAll() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let ours = requests.map(\.identifier).filter {
                $0.hasPrefix(streakRiskPrefix) || $0.hasPrefix(weeklyReportPrefix)
            }
            center.removePendingNotificationRequests(withIdentifiers: ours)
            Task { @MainActor in
                let settings = await center.notificationSettings()
                guard settings.authorizationStatus == .authorized
                        || settings.authorizationStatus == .provisional
                else { return }
                if SharedStore.notifyStreakRisk { scheduleStreakRisk() }
                if SharedStore.notifyWeeklyReport { scheduleWeeklyReport() }
            }
        }
    }

    // MARK: - Streak at risk (rolling 7 evenings, 20:00)

    private static func scheduleStreakRisk() {
        let center = UNUserNotificationCenter.current()
        let cal = Calendar.current
        let protected = Set(SharedStore.protectedDays)
        for offset in 0..<7 {
            guard let day = cal.date(byAdding: .day, value: offset, to: Date())
            else { continue }
            // Today is safe if protection already ran today; future
            // days are cancelled by the monitor/app when protection
            // turns on that day.
            if offset == 0, protected.contains(SharedStore.dayKey(for: day)) {
                continue
            }
            guard let fire = cal.date(
                bySettingHour: 20, minute: 0, second: 0, of: day),
                  fire > Date()
            else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Keep your streak alive"
            // No day count here: these are scheduled up to a week
            // ahead, so any number baked in now would be stale (or
            // simply wrong) by the time the reminder fires.
            content.body = "Turn protection on in NoScroll today to "
                + "keep your streak going."
            content.sound = .default
            let components = cal.dateComponents(
                [.year, .month, .day, .hour, .minute], from: fire)
            let request = UNNotificationRequest(
                identifier: streakRiskPrefix + SharedStore.dayKey(for: day),
                content: content,
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: components, repeats: false))
            center.add(request)
        }
    }

    // MARK: - Weekly report (next 4 Sundays, 18:00)

    private static func scheduleWeeklyReport() {
        let center = UNUserNotificationCenter.current()
        let cal = Calendar.current
        var sundays: [Date] = []
        var cursor = Date()
        while sundays.count < 4 {
            guard let next = cal.nextDate(
                after: cursor,
                matching: DateComponents(hour: 18, minute: 0, weekday: 1),
                matchingPolicy: .nextTime)
            else { break }
            sundays.append(next)
            cursor = next
        }
        for sunday in sundays {
            let content = UNMutableNotificationContent()
            content.title = "Your week in NoScroll"
            // Generic on purpose: a body baked in at schedule time
            // would describe the wrong week by the time it fires.
            content.body = "See your blocks, streak and history "
                + "for the week in NoScroll."
            content.sound = .default
            let components = cal.dateComponents(
                [.year, .month, .day, .hour, .minute], from: sunday)
            let request = UNNotificationRequest(
                identifier: weeklyReportPrefix + SharedStore.dayKey(for: sunday),
                content: content,
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: components, repeats: false))
            center.add(request)
        }
    }
}
