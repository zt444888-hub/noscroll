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
        static let scenes = "scenes"
        static let activeSceneID = "activeSceneID"
        static let useWeekendAllowance = "useWeekendAllowance"
        static let weekendAllowanceMinutes = "weekendAllowanceMinutes"
        static let bestStreak = "bestStreak"
        static let protectedDays = "protectedDays"
        static let changeLog = "changeLog"
        static let pendingRelaxations = "pendingRelaxations"
        static let quizDailyMinutes = "quizDailyMinutes"
        static let quizTarget = "quizTarget"
        static let quizGoal = "quizGoal"
        static let notifyAllowance80 = "notifyAllowance80"
        static let notifyStreakRisk = "notifyStreakRisk"
        static let notifyWeeklyReport = "notifyWeeklyReport"
        static let notifyTrialReminder = "notifyTrialReminder"
        static let lastAllowanceWarningDate = "lastAllowanceWarningDate"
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

    /// Pro: different allowance on weekends. Falls back to the weekday
    /// allowance when off or on the free plan.
    static var useWeekendAllowance: Bool {
        get { defaults.bool(forKey: Key.useWeekendAllowance) }
        set { defaults.set(newValue, forKey: Key.useWeekendAllowance) }
    }

    static var weekendAllowanceMinutes: Int {
        get {
            let v = defaults.integer(forKey: Key.weekendAllowanceMinutes)
            return v == 0 ? 60 : v
        }
        set { defaults.set(newValue, forKey: Key.weekendAllowanceMinutes) }
    }

    static var isWeekendToday: Bool {
        let weekday = Calendar.current.component(.weekday, from: Date())
        return weekday == 1 || weekday == 7
    }

    /// The allowance that applies today (weekend-aware for Pro).
    static var effectiveAllowanceMinutes: Int {
        if isPro, useWeekendAllowance, isWeekendToday {
            return weekendAllowanceMinutes
        }
        return allowanceMinutes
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

    /// Best streak ever reached; never resets when a streak breaks.
    static var bestStreak: Int {
        get { max(defaults.integer(forKey: Key.bestStreak), streakCount) }
        set { defaults.set(newValue, forKey: Key.bestStreak) }
    }

    /// Day keys on which protection was on (for history).
    static var protectedDays: [String] {
        get { defaults.stringArray(forKey: Key.protectedDays) ?? [] }
        set { defaults.set(Array(newValue.suffix(400)), forKey: Key.protectedDays) }
    }

    /// Call when protection is on; counts consecutive days with protection.
    static func recordProtectionDay() {
        let today = dayKey(for: Date())
        if !protectedDays.contains(today) {
            protectedDays = protectedDays + [today]
        }
        let last = defaults.string(forKey: Key.streakLastDate)
        guard last != today else { return }
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())
            .map { dayKey(for: $0) }
        streakCount = (last == yesterday) ? streakCount + 1 : 1
        if streakCount > bestStreak { bestStreak = streakCount }
        defaults.set(today, forKey: Key.streakLastDate)
    }

    /// One row of history: a calendar day, blocks that day, protected or not.
    struct DayHistory: Identifiable {
        var id: String { dayKey }
        let dayKey: String
        let date: Date
        let blocks: Int
        let wasProtected: Bool
    }

    static func date(forDayKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(
            from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Most recent `days` calendar days, newest first (includes today).
    static func recentHistory(days: Int) -> [DayHistory] {
        let cal = Calendar.current
        let protected = Set(protectedDays)
        return (0..<max(1, days)).compactMap { offset in
            guard let date = cal.date(byAdding: .day, value: -offset, to: Date())
            else { return nil }
            let key = dayKey(for: date)
            return DayHistory(dayKey: key, date: date,
                              blocks: blockedByDay[key] ?? 0,
                              wasProtected: protected.contains(key))
        }
    }

    /// Every day we have any record for, newest first (Pro full history).
    static func fullHistory() -> [DayHistory] {
        let protected = Set(protectedDays)
        let keys = Set(blockedByDay.keys).union(protected)
        return keys.compactMap { key in
            guard let date = date(forDayKey: key) else { return nil }
            return DayHistory(dayKey: key, date: date,
                              blocks: blockedByDay[key] ?? 0,
                              wasProtected: protected.contains(key))
        }
        .sorted { $0.date > $1.date }
    }

    /// Daily reset of counters that are scoped to a calendar day.
    /// Date-scoped keys already self-expire; this clears stale flags.
    static func performDailyResetIfNeeded() {
        if let until = emergencyUntil, until <= Date() { emergencyUntil = nil }
        coolingStartedAt = nil
    }

    // MARK: - Rule scenes (Pro: multiple; free: one)

    /// A named rule set. The active scene is mirrored into the plain keys
    /// above (selection / allowance / window) so extensions and the
    /// scheduler keep reading a single source of truth.
    struct RuleScene: Codable, Identifiable, Equatable {
        var id: String
        var name: String
        var selectionData: Data?
        var allowanceMinutes: Int
        var windowEnabled: Bool
        var windowStartMinutes: Int
        var windowEndMinutes: Int
    }

    static var defaultScenes: [RuleScene] {
        [
            RuleScene(id: "work", name: "Work", selectionData: nil,
                      allowanceMinutes: 30, windowEnabled: true,
                      windowStartMinutes: 9 * 60, windowEndMinutes: 18 * 60),
            RuleScene(id: "study", name: "Study", selectionData: nil,
                      allowanceMinutes: 15, windowEnabled: false,
                      windowStartMinutes: 19 * 60, windowEndMinutes: 22 * 60),
            RuleScene(id: "night", name: "Night", selectionData: nil,
                      allowanceMinutes: 0, windowEnabled: true,
                      windowStartMinutes: 22 * 60, windowEndMinutes: 7 * 60)
        ]
    }

    static var scenes: [RuleScene] {
        get {
            guard let data = defaults.data(forKey: Key.scenes),
                  let decoded = try? JSONDecoder().decode([RuleScene].self, from: data),
                  !decoded.isEmpty
            else { return defaultScenes }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Key.scenes)
            }
        }
    }

    static var activeSceneID: String {
        get { defaults.string(forKey: Key.activeSceneID) ?? "work" }
        set { defaults.set(newValue, forKey: Key.activeSceneID) }
    }

    static var activeScene: RuleScene {
        scenes.first { $0.id == activeSceneID } ?? scenes[0]
    }

    /// Write the live keys back into the active scene record.
    static func syncActiveSceneFromLegacy() {
        var all = scenes
        guard let idx = all.firstIndex(where: { $0.id == activeSceneID })
        else { return }
        all[idx].selectionData = try? JSONEncoder().encode(selection)
        all[idx].allowanceMinutes = allowanceMinutes
        all[idx].windowEnabled = blockWindowEnabled
        all[idx].windowStartMinutes = blockWindowStartMinutes
        all[idx].windowEndMinutes = blockWindowEndMinutes
        scenes = all
    }

    /// Switch the active scene, loading its rule into the live keys.
    /// A scene with no selection yet keeps the current selection so the
    /// user is never left unprotected by accident.
    static func switchScene(to id: String) {
        syncActiveSceneFromLegacy()
        guard let scene = scenes.first(where: { $0.id == id }) else { return }
        activeSceneID = id
        if let data = scene.selectionData,
           let decoded = try? JSONDecoder().decode(
               FamilyActivitySelection.self, from: data),
           !decoded.applicationTokens.isEmpty || !decoded.categoryTokens.isEmpty {
            selection = decoded
        }
        allowanceMinutes = max(5, scene.allowanceMinutes)
        blockWindowEnabled = scene.windowEnabled
        blockWindowStartMinutes = scene.windowStartMinutes
        blockWindowEndMinutes = scene.windowEndMinutes
        allowanceExhaustedToday = false
        logChange("Switched scene to \(scene.name)")
    }

    // MARK: - Anti-bypass: delayed relaxation

    /// Relaxing a rule (bigger allowance, fewer blocked apps, turning
    /// protection or the block window off) does not apply immediately.
    /// It is queued and takes effect after a delay — longer in strict
    /// mode — so a moment of weakness cannot undo the rule. Tightening
    /// a rule always applies instantly. Pending changes can be cancelled.
    struct PendingRelaxation: Codable, Identifiable, Equatable {
        var id: String
        var kind: String          // allowance | weekendAllowance | selection | blockingOff | windowOff
        var summary: String
        var effectiveAt: Date
        var allowance: Int?
        var selectionData: Data?
        var textValue: String?
    }

    static var relaxationDelay: TimeInterval {
        unlockMethod == .strict ? 12 * 3600 : 3600
    }

    static var relaxationDelayText: String {
        unlockMethod == .strict ? "12 hours (strict mode)" : "1 hour"
    }

    static var pendingRelaxations: [PendingRelaxation] {
        get {
            guard let data = defaults.data(forKey: Key.pendingRelaxations),
                  let decoded = try? JSONDecoder().decode(
                      [PendingRelaxation].self, from: data)
            else { return [] }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Key.pendingRelaxations)
            }
        }
    }

    @discardableResult
    static func scheduleRelaxation(kind: String, summary: String,
                                   allowance: Int? = nil,
                                   selectionData: Data? = nil,
                                   textValue: String? = nil) -> PendingRelaxation {
        let pending = PendingRelaxation(
            id: UUID().uuidString, kind: kind, summary: summary,
            effectiveAt: Date().addingTimeInterval(relaxationDelay),
            allowance: allowance, selectionData: selectionData,
            textValue: textValue)
        // One pending change per kind; the newest request wins.
        pendingRelaxations = pendingRelaxations.filter { $0.kind != kind } + [pending]
        logChange("Scheduled (\(relaxationDelayText)): \(summary)")
        return pending
    }

    static func cancelRelaxation(id: String) {
        if let item = pendingRelaxations.first(where: { $0.id == id }) {
            logChange("Cancelled scheduled change: \(item.summary)")
        }
        pendingRelaxations = pendingRelaxations.filter { $0.id != id }
    }

    /// Apply any pending relaxations whose delay has passed.
    /// Returns true if anything changed (caller should restart monitoring).
    @discardableResult
    static func applyDueRelaxations() -> Bool {
        let now = Date()
        let due = pendingRelaxations.filter { $0.effectiveAt <= now }
        guard !due.isEmpty else { return false }
        for item in due {
            switch item.kind {
            case "allowance":
                if let minutes = item.allowance {
                    allowanceMinutes = minutes
                    allowanceExhaustedToday = false
                }
            case "weekendAllowance":
                if let minutes = item.allowance {
                    weekendAllowanceMinutes = minutes
                    allowanceExhaustedToday = false
                }
            case "selection":
                if let data = item.selectionData,
                   let decoded = try? JSONDecoder().decode(
                       FamilyActivitySelection.self, from: data) {
                    selection = decoded
                }
            case "blockingOff":
                blockingEnabled = false
                manualBlock = false
            case "windowOff":
                blockWindowEnabled = false
            case "unlockMethod":
                if let raw = item.textValue,
                   let method = UnlockMethod(rawValue: raw) {
                    unlockMethod = method
                }
            case "emergencyLimit":
                if let limit = item.allowance {
                    emergencyDailyLimitCustom = limit
                }
            default:
                break
            }
            logChange("Applied scheduled change: \(item.summary)")
        }
        pendingRelaxations = pendingRelaxations.filter { $0.effectiveAt > now }
        syncActiveSceneFromLegacy()
        return true
    }

    // MARK: - Rule change log

    static var changeLog: [String] {
        get { defaults.stringArray(forKey: Key.changeLog) ?? [] }
        set { defaults.set(Array(newValue.suffix(50)), forKey: Key.changeLog) }
    }

    static func logChange(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, HH:mm"
        changeLog = changeLog + ["\(formatter.string(from: Date())) — \(message)"]
    }

    // MARK: - Notification preferences (local only, default on)

    private static func notifyPref(_ key: String) -> Bool {
        defaults.object(forKey: key) == nil ? true : defaults.bool(forKey: key)
    }

    static var notifyAllowance80: Bool {
        get { notifyPref(Key.notifyAllowance80) }
        set { defaults.set(newValue, forKey: Key.notifyAllowance80) }
    }

    static var notifyStreakRisk: Bool {
        get { notifyPref(Key.notifyStreakRisk) }
        set { defaults.set(newValue, forKey: Key.notifyStreakRisk) }
    }

    static var notifyWeeklyReport: Bool {
        get { notifyPref(Key.notifyWeeklyReport) }
        set { defaults.set(newValue, forKey: Key.notifyWeeklyReport) }
    }

    static var notifyTrialReminder: Bool {
        get { notifyPref(Key.notifyTrialReminder) }
        set { defaults.set(newValue, forKey: Key.notifyTrialReminder) }
    }

    /// Day key of the last 80%-allowance warning (dedupe, once a day).
    static var lastAllowanceWarningDate: String? {
        get { defaults.string(forKey: Key.lastAllowanceWarningDate) }
        set { defaults.set(newValue, forKey: Key.lastAllowanceWarningDate) }
    }

    // MARK: - Onboarding quiz answers

    static var quizDailyMinutes: Int {
        get {
            let v = defaults.integer(forKey: Key.quizDailyMinutes)
            return v == 0 ? 180 : v
        }
        set { defaults.set(newValue, forKey: Key.quizDailyMinutes) }
    }

    static var quizTarget: String {
        get { defaults.string(forKey: Key.quizTarget) ?? "Short videos" }
        set { defaults.set(newValue, forKey: Key.quizTarget) }
    }

    static var quizGoal: String {
        get { defaults.string(forKey: Key.quizGoal) ?? "Focus better" }
        set { defaults.set(newValue, forKey: Key.quizGoal) }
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
