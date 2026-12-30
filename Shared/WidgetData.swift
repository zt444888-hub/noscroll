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
        if !blockingEnabled { return 0 }
        if allowanceExhausted || manualBlock || inBlockWindow { return 1 }
        if emergencyActive { return 0.5 }
        return 0.25
    }

    static func load(now: Date = Date()) -> WidgetData {
        let defaults = UserDefaults(suiteName: "group.com.leon.noscroll")
            ?? .standard
        let cal = Calendar.current
        let c = cal.dateComponents([.year, .month, .day], from: now)
        let todayKey = "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"

        let blockedByDay =
            (defaults.dictionary(forKey: "blockedByDay") as? [String: Int]) ?? [:]
        let streak = defaults.integer(forKey: "streakCount")
        let best = max(defaults.integer(forKey: "bestStreak"), streak)

        // Effective allowance (weekend-aware for Pro), mirroring SharedStore.
        var allowance = defaults.integer(forKey: "allowanceMinutes")
        if allowance == 0 { allowance = 30 }
        let weekday = cal.component(.weekday, from: now)
        if defaults.bool(forKey: "isPro"),
           defaults.bool(forKey: "useWeekendAllowance"),
           weekday == 1 || weekday == 7 {
            let weekend = defaults.integer(forKey: "weekendAllowanceMinutes")
            allowance = weekend == 0 ? 60 : weekend
        }

        let manualBlock = defaults.bool(forKey: "manualBlock")
            && defaults.string(forKey: "manualBlockDate") == todayKey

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
            blockedToday: blockedByDay[todayKey] ?? 0,
            allowanceMinutes: allowance,
            blockingEnabled: defaults.bool(forKey: "blockingEnabled"),
            allowanceExhausted:
                defaults.string(forKey: "allowanceExhaustedDate") == todayKey,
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
