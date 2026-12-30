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
    static func requestPermissionIfNeeded() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                if granted {
                    Task { @MainActor in rescheduleAll() }
                }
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
            content.body = SharedStore.streakCount > 0
                ? "Your \(SharedStore.streakCount)-day streak is on the "
                    + "line. Turn protection on in NoScroll to keep it going."
                : "Turn protection on in NoScroll to start a streak today."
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
        for (index, sunday) in sundays.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = "Your week in NoScroll"
            if index == 0 {
                let week = SharedStore.recentHistory(days: 7)
                let blocks = week.reduce(0) { $0 + $1.blocks }
                let protectedDays = week.filter(\.wasProtected).count
                content.body = "This week: \(blocks) blocks, protection on "
                    + "\(protectedDays) of 7 days, "
                    + "\(SharedStore.streakCount)-day streak. "
                    + "Open NoScroll to see the full picture."
            } else {
                content.body = "See your blocks, streak and history "
                    + "for the week in NoScroll."
            }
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
