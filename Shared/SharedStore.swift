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
        static let emergencyWindowEnd = "emergencyWindowEnd"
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
        !selection.applicationTokens.isEmpty
            || !selection.categoryTokens.isEmpty
            || !selection.webDomainTokens.isEmpty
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
                && dayKeyMatches(defaults.string(forKey: Key.manualBlockDate),
                                 Date())
        }
        set {
            defaults.set(newValue, forKey: Key.manualBlock)
            defaults.set(dayKey(for: Date()), forKey: Key.manualBlockDate)
        }
    }

    /// Daily allowance. Unset means the 30-minute default; an explicit
    /// 0 is a real zero allowance (e.g. the Night scene) and must not
    /// fall back to the default. Clamped to 0...600.
    static var allowanceMinutes: Int {
        get {
            guard defaults.object(forKey: Key.allowanceMinutes) != nil
            else { return 30 }
            return min(600, max(0, defaults.integer(forKey: Key.allowanceMinutes)))
        }
        set { defaults.set(min(600, max(0, newValue)),
                           forKey: Key.allowanceMinutes) }
    }

    /// Pro: different allowance on weekends. Falls back to the weekday
    /// allowance when off or on the free plan.
    static var useWeekendAllowance: Bool {
        get { defaults.bool(forKey: Key.useWeekendAllowance) }
        set { defaults.set(newValue, forKey: Key.useWeekendAllowance) }
    }

    static var weekendAllowanceMinutes: Int {
        get {
            guard defaults.object(forKey: Key.weekendAllowanceMinutes) != nil
            else { return 60 }
            return min(600, max(0,
                defaults.integer(forKey: Key.weekendAllowanceMinutes)))
        }
        set { defaults.set(min(600, max(0, newValue)),
                           forKey: Key.weekendAllowanceMinutes) }
    }

    /// Whether today's effective allowance comes from the weekend value.
    static var isWeekendAllowanceInEffect: Bool {
        isPro && useWeekendAllowance && isWeekendToday
    }

    static var isWeekendToday: Bool {
        let weekday = Calendar.current.component(.weekday, from: Date())
        return weekday == 1 || weekday == 7
    }

    /// The allowance that applies today (weekend-aware for Pro).
    static var effectiveAllowanceMinutes: Int {
        if isWeekendAllowanceInEffect {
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
        set {
            defaults.set(newValue.rawValue, forKey: Key.unlockMethod)
            // Entering strict mode must not let an already-queued
            // relaxation land on the short (1-hour) delay: push every
            // pending change out to at least the strict delay. This
            // edits pendingRelaxations directly, so it cannot recurse
            // back into this setter.
            if newValue == .strict {
                let floor = Date().addingTimeInterval(12 * 3600)
                let pending = pendingRelaxations
                if pending.contains(where: { $0.effectiveAt < floor }) {
                    pendingRelaxations = pending.map { item in
                        var item = item
                        item.effectiveAt = max(item.effectiveAt, floor)
                        return item
                    }
                }
            }
        }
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
        let age = Date().timeIntervalSince(at)
        // A future timestamp (clock change / corrupt value) is invalid,
        // not "just requested".
        return age >= 0 && age < 30 * 60
    }

    // MARK: - Runtime state

    static var allowanceExhaustedToday: Bool {
        get { dayKeyMatches(defaults.string(forKey: Key.allowanceExhaustedDate),
                            Date()) }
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

    /// End of the current emergency-pass monitoring window, recorded so
    /// the monitor extension can tell whether an intervalDidEnd belongs
    /// to the current pass or to a previous, already-replaced one.
    static var emergencyWindowEnd: Date? {
        get { defaults.object(forKey: Key.emergencyWindowEnd) as? Date }
        set { defaults.set(newValue, forKey: Key.emergencyWindowEnd) }
    }

    /// Legacy key, no longer written or read by the shared layer or the
    /// extensions. Kept only so older callers still compile; do not use.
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
        guard dayKeyMatches(defaults.string(forKey: Key.emergencyUsedDate),
                            Date())
        else { return 0 }
        return defaults.integer(forKey: Key.emergencyUsedCount)
    }

    static var emergencyRemainingToday: Int {
        max(0, emergencyDailyLimit - emergencyUsedToday)
    }

    /// Consume one of today's emergency passes. Refuses (returns false)
    /// in strict mode, when none are left, when protection is off or
    /// when nothing is selected — mirroring
    /// ActivityScheduler.startEmergencyPass(). Callers should start the
    /// pass first and consume only on success.
    @discardableResult
    static func consumeEmergencyPass() -> Bool {
        guard unlockMethod != .strict,
              emergencyRemainingToday > 0,
              blockingEnabled,
              hasSelection
        else { return false }
        let today = dayKey(for: Date())
        let used = emergencyUsedToday
        defaults.set(today, forKey: Key.emergencyUsedDate)
        defaults.set(used + 1, forKey: Key.emergencyUsedCount)
        return true
    }

    /// Whether selected apps should be shielded right now.
    static var shouldShieldNow: Bool {
        guard blockingEnabled, hasSelection else { return false }
        if emergencyActive { return false }
        // A zero allowance shields immediately; the scheduler registers
        // no threshold event for it (see ActivityScheduler).
        if effectiveAllowanceMinutes == 0 { return true }
        return manualBlock || allowanceExhaustedToday || isInBlockWindowNow
    }

    // MARK: - Stats

    /// Zero-padded yyyy-MM-dd, so keys sort chronologically as strings.
    static func dayKey(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d",
                      c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Canonical (zero-padded) form of a stored day key, accepting the
    /// legacy unpadded format ("2026-12-5") written by older builds.
    static func normalizedDayKey(_ key: String) -> String? {
        guard let date = date(forDayKey: key) else { return nil }
        return dayKey(for: date)
    }

    /// Whether a stored day key (either format) refers to `date`'s day.
    static func dayKeyMatches(_ stored: String?, _ date: Date) -> Bool {
        guard let stored, let normalized = normalizedDayKey(stored)
        else { return false }
        return normalized == dayKey(for: date)
    }

    static var blockedByDay: [String: Int] {
        get { (defaults.dictionary(forKey: Key.blockedByDay) as? [String: Int]) ?? [:] }
        set { defaults.set(newValue, forKey: Key.blockedByDay) }
    }

    static var blockedToday: Int {
        // Sum both key formats in case a legacy entry for today exists.
        blockedByDay.reduce(0) { total, entry in
            dayKeyMatches(entry.key, Date()) ? total + entry.value : total
        }
    }

    static func recordBlock() {
        // Normalise keys (merging legacy unpadded duplicates) so the
        // stored dictionary migrates to yyyy-MM-dd over time.
        var dict: [String: Int] = [:]
        for (key, value) in blockedByDay {
            dict[normalizedDayKey(key) ?? key, default: 0] += value
        }
        dict[dayKey(for: Date()), default: 0] += 1
        // Keep only the last 120 days, ordered by parsed date (string
        // order is wrong for any legacy unpadded keys still around).
        if dict.count > 120 {
            let sorted = dict.keys.sorted {
                (date(forDayKey: $0) ?? .distantPast, $0)
                    < (date(forDayKey: $1) ?? .distantPast, $1)
            }
            for old in sorted.prefix(dict.count - 120) {
                dict.removeValue(forKey: old)
            }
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

    /// Streak as it should be displayed. streakCount only updates when
    /// protection is recorded, so a streak abandoned days ago would
    /// otherwise keep showing its old value: if the last protected day
    /// is neither today nor yesterday, the live streak is 0.
    /// bestStreak is unaffected.
    static var effectiveStreakCount: Int {
        guard let lastKey = defaults.string(forKey: Key.streakLastDate),
              let last = date(forDayKey: lastKey)
        else { return 0 }
        let cal = Calendar.current
        let days = cal.dateComponents(
            [.day], from: cal.startOfDay(for: last),
            to: cal.startOfDay(for: Date())).day ?? Int.max
        // days == 0: recorded today. days == 1: recorded yesterday,
        // still alive until today ends. A future date (clock change)
        // is treated as alive rather than wiping the display.
        return days <= 1 ? streakCount : 0
    }

    /// Day keys on which protection was on (for history).
    static var protectedDays: [String] {
        get { defaults.stringArray(forKey: Key.protectedDays) ?? [] }
        set { defaults.set(Array(newValue.suffix(400)), forKey: Key.protectedDays) }
    }

    /// Call when protection is on; counts consecutive days with protection.
    static func recordProtectionDay() {
        let today = dayKey(for: Date())
        // Normalise stored days so legacy unpadded keys deduplicate
        // against today's padded key instead of double-counting.
        var days = protectedDays.map { normalizedDayKey($0) ?? $0 }
        if !days.contains(today) { days.append(today) }
        protectedDays = days
        let last = defaults.string(forKey: Key.streakLastDate)
        guard !dayKeyMatches(last, Date()) else { return }
        let yesterday = Calendar.current.date(
            byAdding: .day, value: -1, to: Date())
        let continuesStreak = yesterday.map { dayKeyMatches(last, $0) } ?? false
        streakCount = continuesStreak ? streakCount + 1 : 1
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

    /// Parse a day key in either the current zero-padded format
    /// ("2026-12-05") or the legacy unpadded one ("2026-12-5").
    static func date(forDayKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              (1...12).contains(parts[1]), (1...31).contains(parts[2])
        else { return nil }
        let cal = Calendar.current
        guard let date = cal.date(from: DateComponents(
            year: parts[0], month: parts[1], day: parts[2]))
        else { return nil }
        // Calendar rolls invalid dates over (Feb 31 -> Mar 3); reject
        // anything that does not round-trip to the same components.
        let back = cal.dateComponents([.year, .month, .day], from: date)
        guard back.year == parts[0], back.month == parts[1],
              back.day == parts[2]
        else { return nil }
        return date
    }

    /// Most recent `days` calendar days, newest first (includes today).
    static func recentHistory(days: Int) -> [DayHistory] {
        let cal = Calendar.current
        let protected = Set(protectedDays.map { normalizedDayKey($0) ?? $0 })
        var blocks: [String: Int] = [:]
        for (key, value) in blockedByDay {
            blocks[normalizedDayKey(key) ?? key, default: 0] += value
        }
        return (0..<max(1, days)).compactMap { offset in
            guard let date = cal.date(byAdding: .day, value: -offset, to: Date())
            else { return nil }
            let key = dayKey(for: date)
            return DayHistory(dayKey: key, date: date,
                              blocks: blocks[key] ?? 0,
                              wasProtected: protected.contains(key))
        }
    }

    /// Every day we have any record for, newest first (Pro full history).
    static func fullHistory() -> [DayHistory] {
        let protected = Set(protectedDays.map { normalizedDayKey($0) ?? $0 })
        var blocks: [String: Int] = [:]
        for (key, value) in blockedByDay {
            blocks[normalizedDayKey(key) ?? key, default: 0] += value
        }
        let keys = Set(blocks.keys).union(protected)
        return keys.compactMap { key in
            guard let date = date(forDayKey: key) else { return nil }
            return DayHistory(dayKey: key, date: date,
                              blocks: blocks[key] ?? 0,
                              wasProtected: protected.contains(key))
        }
        .sorted { $0.date > $1.date }
    }

    /// Daily reset of counters that are scoped to a calendar day.
    /// Date-scoped keys already self-expire; this clears stale flags.
    static func performDailyResetIfNeeded() {
        if let until = emergencyUntil, until <= Date() { emergencyUntil = nil }
        if let windowEnd = emergencyWindowEnd, windowEnd <= Date() {
            emergencyWindowEnd = nil
        }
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
           !decoded.applicationTokens.isEmpty
               || !decoded.categoryTokens.isEmpty
               || !decoded.webDomainTokens.isEmpty {
            selection = decoded
        }
        // Keep a scene's zero allowance as zero (Night); the setter
        // clamps to 0...600.
        allowanceMinutes = scene.allowanceMinutes
        blockWindowEnabled = scene.windowEnabled
        blockWindowStartMinutes = scene.windowStartMinutes
        blockWindowEndMinutes = scene.windowEndMinutes
        // Deliberately do not clear allowanceExhaustedToday: switching
        // scenes must not hand back today's allowance. With a zero
        // allowance shouldShieldNow shields regardless of the flag,
        // and the flag expires on its own at midnight.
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
        /// Scene that was active when this was scheduled. Allowance /
        /// selection changes are only applied if that scene is still
        /// active; otherwise they would be mirrored into the wrong
        /// scene's record. Optional so older stored JSON still decodes.
        var baseSceneID: String?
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
        // One pending change per kind. Re-requesting the same kind
        // updates what will apply but keeps the original effectiveAt
        // (and id): the wait already served is not restarted.
        let existing = pendingRelaxations.first { $0.kind == kind }
        let pending = PendingRelaxation(
            id: existing?.id ?? UUID().uuidString, kind: kind,
            summary: summary,
            effectiveAt: existing?.effectiveAt
                ?? Date().addingTimeInterval(relaxationDelay),
            allowance: allowance, selectionData: selectionData,
            textValue: textValue, baseSceneID: activeSceneID)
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
        var changed = false
        for item in due {
            // Allowance/selection changes were made against a specific
            // scene. If another scene is active now, applying them
            // would overwrite (and then mirror into) the wrong scene,
            // so skip them. Scene-independent kinds still apply.
            // A nil baseSceneID is a legacy record from before this
            // field existed and applies as before.
            let sceneBound = ["allowance", "weekendAllowance", "selection"]
                .contains(item.kind)
            if sceneBound, let base = item.baseSceneID, base != activeSceneID {
                logChange("Skipped scheduled change (scene changed): "
                          + item.summary)
                continue
            }
            switch item.kind {
            case "allowance":
                if let minutes = item.allowance {
                    allowanceMinutes = minutes
                    // Only today's governing allowance can un-exhaust
                    // today; raising the weekday value on a weekend
                    // (or to zero) must not clear the flag.
                    if minutes > 0, !isWeekendAllowanceInEffect {
                        allowanceExhaustedToday = false
                    }
                    changed = true
                }
            case "weekendAllowance":
                if let minutes = item.allowance {
                    weekendAllowanceMinutes = minutes
                    if minutes > 0, isWeekendAllowanceInEffect {
                        allowanceExhaustedToday = false
                    }
                    changed = true
                }
            case "selection":
                if let data = item.selectionData,
                   let decoded = try? JSONDecoder().decode(
                       FamilyActivitySelection.self, from: data) {
                    selection = decoded
                    changed = true
                }
            case "blockingOff":
                blockingEnabled = false
                manualBlock = false
                changed = true
            case "windowOff":
                blockWindowEnabled = false
                changed = true
            case "unlockMethod":
                if let raw = item.textValue,
                   let method = UnlockMethod(rawValue: raw) {
                    unlockMethod = method
                    changed = true
                }
            case "emergencyLimit":
                if let limit = item.allowance {
                    emergencyDailyLimitCustom = limit
                    changed = true
                }
            default:
                break
            }
            logChange("Applied scheduled change: \(item.summary)")
        }
        pendingRelaxations = pendingRelaxations.filter { $0.effectiveAt > now }
        if changed { syncActiveSceneFromLegacy() }
        return changed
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
