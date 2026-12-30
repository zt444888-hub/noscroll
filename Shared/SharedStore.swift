import Foundation
import FamilyControls

/// Shared state between the app and its extensions, backed by the App Group
/// UserDefaults suite. Everything is stored on-device only.
enum SharedStore {
    static let appGroupID = "group.com.leon.noscroll"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    private enum Key {
        static let selection = "selection"
        static let onboardingDone = "onboardingDone"
        static let blockingEnabled = "blockingEnabled"
        static let manualBlock = "manualBlock"
        static let manualBlockDate = "manualBlockDate"
        static let allowanceMinutes = "allowanceMinutes"
        static let blockWindowEnabled = "blockWindowEnabled"
        static let blockWindowStart = "blockWindowStart"   // minutes from midnight
        static let blockWindowEnd = "blockWindowEnd"       // minutes from midnight
        static let allowanceExhaustedDate = "allowanceExhaustedDate"
        static let emergencyUsedDate = "emergencyUsedDate"
        static let emergencyUsedCount = "emergencyUsedCount"
        static let emergencyUntil = "emergencyUntil"
        static let coolingStartedAt = "coolingStartedAt"
        static let unlockMethod = "unlockMethod"
        static let coolingSeconds = "coolingSeconds"
        static let breathingCount = "breathingCount"
        static let pushupCount = "pushupCount"
        static let emergencyDailyLimitCustom = "emergencyDailyLimitCustom"
        static let pendingUnlockRequestedAt = "pendingUnlockRequestedAt"
        static let blockedByDay = "blockedByDay"
        static let streakCount = "streakCount"
        static let streakLastDate = "streakLastDate"
        static let isPro = "isPro"
    }

    // MARK: - Selection

    static var selection: FamilyActivitySelection {
        get {
            guard let data = defaults.data(forKey: Key.selection),
                  let decoded = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
            else { return FamilyActivitySelection() }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Key.selection)
            }
        }
    }

    static var selectedAppCount: Int { selection.applicationTokens.count }
    static var hasSelection: Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty
    }

    // MARK: - Settings

    static var onboardingDone: Bool {
        get { defaults.bool(forKey: Key.onboardingDone) }
        set { defaults.set(newValue, forKey: Key.onboardingDone) }
    }

    static var blockingEnabled: Bool {
        get { defaults.bool(forKey: Key.blockingEnabled) }
        set { defaults.set(newValue, forKey: Key.blockingEnabled) }
    }

    /// "Block right now" until switched off or midnight.
    static var manualBlock: Bool {
        get {
            defaults.bool(forKey: Key.manualBlock)
                && defaults.string(forKey: Key.manualBlockDate) == dayKey(for: Date())
        }
        set {
            defaults.set(newValue, forKey: Key.manualBlock)
            defaults.set(dayKey(for: Date()), forKey: Key.manualBlockDate)
        }
    }

    static var allowanceMinutes: Int {
        get {
            let v = defaults.integer(forKey: Key.allowanceMinutes)
            return v == 0 ? 30 : v
        }
        set { defaults.set(newValue, forKey: Key.allowanceMinutes) }
    }

    static var blockWindowEnabled: Bool {
        get { defaults.bool(forKey: Key.blockWindowEnabled) }
        set { defaults.set(newValue, forKey: Key.blockWindowEnabled) }
    }

    static var blockWindowStartMinutes: Int {
        get {
            let v = defaults.integer(forKey: Key.blockWindowStart)
            return defaults.object(forKey: Key.blockWindowStart) == nil ? 9 * 60 : v
        }
        set { defaults.set(newValue, forKey: Key.blockWindowStart) }
    }

    static var blockWindowEndMinutes: Int {
        get {
            let v = defaults.integer(forKey: Key.blockWindowEnd)
            return defaults.object(forKey: Key.blockWindowEnd) == nil ? 18 * 60 : v
        }
        set { defaults.set(newValue, forKey: Key.blockWindowEnd) }
    }

    static var isInBlockWindowNow: Bool {
        guard blockWindowEnabled else { return false }
        let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let minutes = (now.hour ?? 0) * 60 + (now.minute ?? 0)
        let start = blockWindowStartMinutes
        let end = blockWindowEndMinutes
        if start <= end { return minutes >= start && minutes < end }
        return minutes >= start || minutes < end   // overnight window
    }

    // MARK: - Emergency pass unlock task (user-customizable)

    static var unlockMethod: UnlockMethod {
        get { UnlockMethod(rawValue: defaults.string(forKey: Key.unlockMethod) ?? "") ?? .wait }
        set { defaults.set(newValue.rawValue, forKey: Key.unlockMethod) }
    }

    /// Cooling-off seconds for the "wait" unlock task (5-60).
    static var coolingSeconds: Int {
        get {
            let v = defaults.integer(forKey: Key.coolingSeconds)
            return v == 0 ? 10 : min(60, max(5, v))
        }
        set { defaults.set(min(60, max(5, newValue)), forKey: Key.coolingSeconds) }
    }

    /// Breaths for the "breathe" unlock task (1-10).
    static var breathingCount: Int {
        get {
            let v = defaults.integer(forKey: Key.breathingCount)
            return v == 0 ? 3 : min(10, max(1, v))
        }
        set { defaults.set(min(10, max(1, newValue)), forKey: Key.breathingCount) }
    }

    /// Push-ups for the "pushups" unlock task (1-100).
    static var pushupCount: Int {
        get {
            let v = defaults.integer(forKey: Key.pushupCount)
            return v == 0 ? 10 : min(100, max(1, v))
        }
        set { defaults.set(min(100, max(1, newValue)), forKey: Key.pushupCount) }
    }

    /// Pro users can set 1-5 emergency passes per day (default 2).
    /// The free plan is fixed at 1; see emergencyDailyLimit.
    static var emergencyDailyLimitCustom: Int {
        get {
            let v = defaults.integer(forKey: Key.emergencyDailyLimitCustom)
            return v == 0 ? 2 : min(5, max(1, v))
        }
        set { defaults.set(min(5, max(1, newValue)), forKey: Key.emergencyDailyLimitCustom) }
    }

    /// Set when the user taps the unlock button on the shield screen.
    /// The shield cannot run the task itself, so the app picks this up
    /// and offers to start the unlock task on the home screen.
    static var pendingUnlockRequestedAt: Date? {
        get { defaults.object(forKey: Key.pendingUnlockRequestedAt) as? Date }
        set { defaults.set(newValue, forKey: Key.pendingUnlockRequestedAt) }
    }

    static var hasPendingUnlockRequest: Bool {
        guard let at = pendingUnlockRequestedAt else { return false }
        return Date().timeIntervalSince(at) < 30 * 60
    }

    // MARK: - Runtime state

    static var allowanceExhaustedToday: Bool {
        get { defaults.string(forKey: Key.allowanceExhaustedDate) == dayKey(for: Date()) }
        set {
            defaults.set(newValue ? dayKey(for: Date()) : nil,
                         forKey: Key.allowanceExhaustedDate)
        }
    }

    static var emergencyUntil: Date? {
        get { defaults.object(forKey: Key.emergencyUntil) as? Date }
        set { defaults.set(newValue, forKey: Key.emergencyUntil) }
    }

    static var emergencyActive: Bool {
        guard let until = emergencyUntil else { return false }
        return until > Date()
    }

    static var coolingStartedAt: Date? {
        get { defaults.object(forKey: Key.coolingStartedAt) as? Date }
        set { defaults.set(newValue, forKey: Key.coolingStartedAt) }
    }

    static var isPro: Bool {
        get { defaults.bool(forKey: Key.isPro) }
        set { defaults.set(newValue, forKey: Key.isPro) }
    }

    static var emergencyDailyLimit: Int { isPro ? emergencyDailyLimitCustom : 1 }

    static var emergencyUsedToday: Int {
        guard defaults.string(forKey: Key.emergencyUsedDate) == dayKey(for: Date())
        else { return 0 }
        return defaults.integer(forKey: Key.emergencyUsedCount)
    }

    static var emergencyRemainingToday: Int {
        max(0, emergencyDailyLimit - emergencyUsedToday)
    }

    static func consumeEmergencyPass() {
        let today = dayKey(for: Date())
        let used = emergencyUsedToday
        defaults.set(today, forKey: Key.emergencyUsedDate)
        defaults.set(used + 1, forKey: Key.emergencyUsedCount)
    }

    /// Whether selected apps should be shielded right now.
    static var shouldShieldNow: Bool {
        guard blockingEnabled, hasSelection else { return false }
        if emergencyActive { return false }
        return manualBlock || allowanceExhaustedToday || isInBlockWindowNow
    }

    // MARK: - Stats

    static func dayKey(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    static var blockedByDay: [String: Int] {
        get { (defaults.dictionary(forKey: Key.blockedByDay) as? [String: Int]) ?? [:] }
        set { defaults.set(newValue, forKey: Key.blockedByDay) }
    }

    static var blockedToday: Int { blockedByDay[dayKey(for: Date())] ?? 0 }

    static func recordBlock() {
        var dict = blockedByDay
        let key = dayKey(for: Date())
        dict[key, default: 0] += 1
        // Keep only the last 120 days.
        if dict.count > 120 {
            let sorted = dict.keys.sorted()
            for old in sorted.prefix(dict.count - 120) { dict.removeValue(forKey: old) }
        }
        blockedByDay = dict
    }

    static var streakCount: Int {
        get { defaults.integer(forKey: Key.streakCount) }
        set { defaults.set(newValue, forKey: Key.streakCount) }
    }

    /// Call when protection is on; counts consecutive days with protection.
    static func recordProtectionDay() {
        let today = dayKey(for: Date())
        let last = defaults.string(forKey: Key.streakLastDate)
        guard last != today else { return }
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())
            .map { dayKey(for: $0) }
        streakCount = (last == yesterday) ? streakCount + 1 : 1
        defaults.set(today, forKey: Key.streakLastDate)
    }

    /// Daily reset of counters that are scoped to a calendar day.
    /// Date-scoped keys already self-expire; this clears stale flags.
    static func performDailyResetIfNeeded() {
        if let until = emergencyUntil, until <= Date() { emergencyUntil = nil }
        coolingStartedAt = nil
    }
}

/// How the user earns an emergency pass. Chosen by the user in Rules.
enum UnlockMethod: String, CaseIterable, Identifiable {
    case wait       // cooling-off countdown
    case breathe    // guided breathing
    case pushups    // push-ups, counted by tapping (honor system)
    case strict     // no emergency pass at all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wait: return "Wait it out"
        case .breathe: return "Breathe"
        case .pushups: return "Push-ups"
        case .strict: return "Strict — no passes"
        }
    }

    var detail: String {
        switch self {
        case .wait: return "Wait through a cooling-off countdown in NoScroll."
        case .breathe: return "Follow a guided breathing exercise in NoScroll."
        case .pushups: return "Do push-ups and tap to count. Honor system — be honest with yourself."
        case .strict: return "No emergency pass. Blocked apps stay blocked until the allowance resets or the block window ends."
        }
    }

    /// Label for the shield screen's secondary button.
    var shieldButtonText: String {
        switch self {
        case .wait: return "Wait \(SharedStore.coolingSeconds)s in NoScroll to unlock"
        case .breathe: return "Breathe \(SharedStore.breathingCount)x in NoScroll to unlock"
        case .pushups: return "Do \(SharedStore.pushupCount) push-ups in NoScroll to unlock"
        case .strict: return ""
        }
    }
}
