import Foundation

/// Lightweight read-only snapshot for the widget. Reads the App Group
/// defaults directly (no FamilyControls) so the widget extension needs
/// only the App Group entitlement.
///
/// Apple does not expose real-time usage, so this never fabricates a
/// precise "minutes left" — only the allowance and its status.
struct WidgetData {
    var streak: Int
    var bestStreak: Int
    var blockedToday: Int
    var allowanceMinutes: Int
    var blockingEnabled: Bool
    var allowanceExhausted: Bool
    var manualBlock: Bool
    var inBlockWindow: Bool
    var emergencyActive: Bool

    var statusText: String {
        if !blockingEnabled { return "Protection off" }
        if emergencyActive { return "Emergency pass" }
        if manualBlock || inBlockWindow { return "Blocking now" }
        if allowanceExhausted { return "Allowance used up" }
        return "Within allowance"
    }

    /// Ring fill reflects status, not invented usage:
    /// exhausted/blocking = full, within allowance = partial track,
    /// protection off = empty.
    var ringFraction: Double {
        // Same priority as statusText: emergency pass wins over
        // exhausted/blocking, so the ring is not full during a pass.
        if !blockingEnabled { return 0 }
        if emergencyActive { return 0.5 }
        if allowanceExhausted || manualBlock || inBlockWindow { return 1 }
        return 0.25
    }

    static func load(now: Date = Date()) -> WidgetData {
        let defaults = UserDefaults(suiteName: "group.com.leon.noscroll")
            ?? .standard
        let cal = Calendar.current
        let c = cal.dateComponents([.year, .month, .day], from: now)
        // Zero-padded yyyy-MM-dd, matching SharedStore.dayKey; the
        // legacy unpadded key is still honoured when reading.
        let todayKey = String(format: "%04d-%02d-%02d",
                              c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let legacyTodayKey = "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
        func isToday(_ stored: String?) -> Bool {
            stored == todayKey || stored == legacyTodayKey
        }

        let blockedByDay =
            (defaults.dictionary(forKey: "blockedByDay") as? [String: Int]) ?? [:]
        let rawStreak = defaults.integer(forKey: "streakCount")
        let best = max(defaults.integer(forKey: "bestStreak"), rawStreak)
        // Effective streak, mirroring SharedStore.effectiveStreakCount:
        // 0 when the last protected day is neither today nor yesterday.
        var streak = 0
        if let lastKey = defaults.string(forKey: "streakLastDate") {
            let parts = lastKey.split(separator: "-").compactMap { Int($0) }
            if parts.count == 3,
               let last = cal.date(from: DateComponents(
                   year: parts[0], month: parts[1], day: parts[2])) {
                let days = cal.dateComponents(
                    [.day], from: cal.startOfDay(for: last),
                    to: cal.startOfDay(for: now)).day ?? Int.max
                streak = days <= 1 ? rawStreak : 0
            }
        }

        // Effective allowance (weekend-aware for Pro), mirroring
        // SharedStore: unset means the default, an explicit 0 is a
        // real zero allowance.
        var allowance = defaults.object(forKey: "allowanceMinutes") == nil
            ? 30
            : min(600, max(0, defaults.integer(forKey: "allowanceMinutes")))
        let weekday = cal.component(.weekday, from: now)
        if defaults.bool(forKey: "isPro"),
           defaults.bool(forKey: "useWeekendAllowance"),
           weekday == 1 || weekday == 7 {
            allowance = defaults.object(forKey: "weekendAllowanceMinutes") == nil
                ? 60
                : min(600, max(0,
                    defaults.integer(forKey: "weekendAllowanceMinutes")))
        }

        let manualBlock = defaults.bool(forKey: "manualBlock")
            && isToday(defaults.string(forKey: "manualBlockDate"))

        var inWindow = false
        if defaults.bool(forKey: "blockWindowEnabled") {
            let start = defaults.object(forKey: "blockWindowStart") == nil
                ? 9 * 60 : defaults.integer(forKey: "blockWindowStart")
            let end = defaults.object(forKey: "blockWindowEnd") == nil
                ? 18 * 60 : defaults.integer(forKey: "blockWindowEnd")
            let parts = cal.dateComponents([.hour, .minute], from: now)
            let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            inWindow = start <= end
                ? (minutes >= start && minutes < end)
                : (minutes >= start || minutes < end)
        }

        let emergencyUntil = defaults.object(forKey: "emergencyUntil") as? Date

        return WidgetData(
            streak: streak,
            bestStreak: best,
            blockedToday: (blockedByDay[todayKey] ?? 0)
                + (todayKey == legacyTodayKey
                    ? 0 : blockedByDay[legacyTodayKey] ?? 0),
            allowanceMinutes: allowance,
            blockingEnabled: defaults.bool(forKey: "blockingEnabled"),
            // A zero allowance counts as exhausted for display: the
            // shield is up all day (see SharedStore.shouldShieldNow).
            allowanceExhausted:
                isToday(defaults.string(forKey: "allowanceExhaustedDate"))
                || allowance == 0,
            manualBlock: manualBlock,
            inBlockWindow: inWindow,
            emergencyActive: (emergencyUntil ?? .distantPast) > now
        )
    }

    static let placeholder = WidgetData(
        streak: 7, bestStreak: 12, blockedToday: 3, allowanceMinutes: 30,
        blockingEnabled: true, allowanceExhausted: false, manualBlock: false,
        inBlockWindow: false, emergencyActive: false)
}
