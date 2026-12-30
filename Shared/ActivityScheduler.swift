import Foundation
import CryptoKit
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

    private enum Key {
        static let signature = "monitorSignature"
        static let failedSignature = "monitorFailedSignature"
        static let failedAt = "monitorFailedAt"
        static let lastError = "monitorLastError"
    }

    private static var lastSignature: String {
        get { SharedStore.defaults.string(forKey: Key.signature) ?? "" }
        set { SharedStore.defaults.set(newValue, forKey: Key.signature) }
    }

    /// Stable hash of the encoded selection. FamilyActivitySelection holds
    /// Sets, whose JSON encoding order is not guaranteed, so the JSON is
    /// canonicalised (sorted keys / sorted arrays) before hashing —
    /// otherwise the signature would churn between launches and monitoring
    /// would restart (resetting usage counting) for no reason.
    private static var selectionHash: String {
        let selection = SharedStore.selection
        let fallback = "apps:\(selection.applicationTokens.count)"
            + ",cats:\(selection.categoryTokens.count)"
            + ",web:\(selection.webDomainTokens.count)"
        guard let data = try? JSONEncoder().encode(selection),
              let object = try? JSONSerialization.jsonObject(with: data)
        else { return fallback }
        let canonical = canonicalJSONString(object)
        let digest = SHA256.hash(data: Data(canonical.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func canonicalJSONString(_ object: Any) -> String {
        switch object {
        case let dict as [String: Any]:
            let body = dict.keys.sorted().map { key in
                "\"\(key)\":\(canonicalJSONString(dict[key] ?? NSNull()))"
            }.joined(separator: ",")
            return "{\(body)}"
        case let array as [Any]:
            // Sort elements so Set encoding order does not matter.
            let body = array.map { canonicalJSONString($0) }.sorted()
                .joined(separator: ",")
            return "[\(body)]"
        case let string as String:
            return "\"\(string)\""
        case let number as NSNumber:
            return number.stringValue
        case is NSNull:
            return "null"
        default:
            return "\"\(object)\""
        }
    }

    private static var currentSignature: String {
        [
            String(SharedStore.blockingEnabled),
            String(SharedStore.effectiveAllowanceMinutes),
            String(SharedStore.blockWindowEnabled),
            String(SharedStore.blockWindowStartMinutes),
            String(SharedStore.blockWindowEndMinutes),
            String(SharedStore.activeSceneID),
            selectionHash
        ].joined(separator: "|")
    }

    /// Restart only when rule parameters changed (e.g. weekday/weekend
    /// allowance rollover). Restarting resets DeviceActivity usage
    /// counting, so avoid it on every app open.
    static func restartMonitoringIfNeeded() {
        let signature = currentSignature
        guard signature != lastSignature else {
            ShieldController.refresh()
            return
        }
        // Throttle retries of a signature that just failed to start.
        // Without this, restarting the daily activity from inside its own
        // intervalDidStart callback could loop if one of the activities
        // keeps failing. A direct restartMonitoring() call bypasses this.
        if SharedStore.defaults.string(forKey: Key.failedSignature) == signature,
           let failedAt = SharedStore.defaults.object(forKey: Key.failedAt) as? Date,
           Date().timeIntervalSince(failedAt) < 120 {
            ShieldController.refresh()
            return
        }
        restartMonitoring()
    }

    /// (Re)start rule monitoring based on current settings.
    ///
    /// Deliberately does NOT stop the emergencyPass activity: restarting
    /// the rules (scene switch, allowance change, midnight rollover) must
    /// not kill an emergency pass that is currently in progress. Only an
    /// explicit stopAllMonitoring() stops everything.
    ///
    /// The signature is written only after monitoring actually started;
    /// on failure it is cleared (and the error recorded) so the next
    /// restartMonitoringIfNeeded() retries instead of believing the new
    /// rules are being monitored when they are not.
    static func restartMonitoring() {
        let signature = currentSignature
        center.stopMonitoring([.dailyAllowance, .blockWindow])
        guard SharedStore.blockingEnabled, SharedStore.hasSelection else {
            // Nothing to monitor is a successful state, not a failure:
            // record the signature so we do not restart on every open.
            // Adding a selection later changes the hash and re-triggers.
            lastSignature = signature
            clearFailureRecord()
            ShieldController.removeShield()
            if !SharedStore.blockingEnabled { ShieldController.clearAntiBypass() }
            return
        }
        var errors: [String] = []
        if let error = startDailyAllowance() { errors.append(error) }
        if SharedStore.blockWindowEnabled, let error = startBlockWindow() {
            errors.append(error)
        }
        if errors.isEmpty {
            lastSignature = signature
            clearFailureRecord()
        } else {
            lastSignature = ""
            let message = errors.joined(separator: "; ")
            SharedStore.defaults.set(signature, forKey: Key.failedSignature)
            SharedStore.defaults.set(Date(), forKey: Key.failedAt)
            SharedStore.defaults.set(message, forKey: Key.lastError)
            SharedStore.logChange("Monitoring failed to start: \(message)")
        }
        ShieldController.refresh()
    }

    private static func clearFailureRecord() {
        SharedStore.defaults.removeObject(forKey: Key.failedSignature)
        SharedStore.defaults.removeObject(forKey: Key.failedAt)
        SharedStore.defaults.removeObject(forKey: Key.lastError)
    }

    /// Stop everything, including any emergency pass. Used when
    /// protection is turned off entirely — not for rule restarts.
    static func stopAllMonitoring() {
        center.stopMonitoring([.dailyAllowance, .blockWindow, .emergencyPass])
    }

    /// Build a threshold event. `includesPastActivity` (iOS 17.4+) makes
    /// the system count usage from earlier in the schedule interval, so
    /// restarting monitoring mid-day does not hand back a fresh allowance.
    /// On iOS 17.0–17.3 the parameter does not exist and a restart does
    /// reset counting; the signature check above minimises restarts there.
    private static func makeEvent(
        selection: FamilyActivitySelection,
        thresholdMinutes: Int,
        includesPastActivity: Bool
    ) -> DeviceActivityEvent {
        let threshold = DateComponents(
            hour: thresholdMinutes / 60, minute: thresholdMinutes % 60)
        if #available(iOS 17.4, *) {
            return DeviceActivityEvent(
                applications: selection.applicationTokens,
                categories: selection.categoryTokens,
                webDomains: selection.webDomainTokens,
                threshold: threshold,
                includesPastActivity: includesPastActivity
            )
        }
        return DeviceActivityEvent(
            applications: selection.applicationTokens,
            categories: selection.categoryTokens,
            webDomains: selection.webDomainTokens,
            threshold: threshold
        )
    }

    /// Returns an error description, or nil on success.
    private static func startDailyAllowance() -> String? {
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: 0, minute: 0),
            intervalEnd: DateComponents(hour: 23, minute: 59),
            repeats: true
        )
        let allowance = SharedStore.effectiveAllowanceMinutes
        // Zero allowance: no threshold events at all. The shield is
        // applied directly by SharedStore.shouldShieldNow, and the daily
        // activity still runs so intervalDidStart fires at midnight for
        // the daily reset / relaxation / weekend-allowance rollover.
        // (A 1-minute threshold would wrongly grant a minute of use.)
        guard allowance > 0 else {
            do {
                try center.startMonitoring(.dailyAllowance, during: schedule)
                return nil
            } catch {
                return "dailyAllowance: \(error.localizedDescription)"
            }
        }
        let selection = SharedStore.selection
        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [
            .allowanceReached: makeEvent(
                selection: selection, thresholdMinutes: allowance,
                includesPastActivity: true)
        ]
        // 80% warning threshold for the gentle heads-up notification.
        // Skipped when it would coincide with the limit itself.
        let warningMinutes = Int(Double(allowance) * 0.8)
        if warningMinutes >= 1, warningMinutes < allowance {
            events[.allowanceWarning] = makeEvent(
                selection: selection, thresholdMinutes: warningMinutes,
                includesPastActivity: true)
        }
        do {
            try center.startMonitoring(
                .dailyAllowance, during: schedule, events: events)
            return nil
        } catch {
            return "dailyAllowance: \(error.localizedDescription)"
        }
    }

    /// Returns an error description, or nil on success.
    private static func startBlockWindow() -> String? {
        let start = SharedStore.blockWindowStartMinutes
        let end = SharedStore.blockWindowEndMinutes
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: start / 60, minute: start % 60),
            intervalEnd: DateComponents(hour: end / 60, minute: end % 60),
            repeats: true
        )
        do {
            try center.startMonitoring(.blockWindow, during: schedule)
            return nil
        } catch {
            return "blockWindow: \(error.localizedDescription)"
        }
    }

    /// Grant a 5-minute emergency pass (15-minute monitoring window).
    ///
    /// Guards mirror SharedStore.consumeEmergencyPass(): strict mode,
    /// exhausted daily passes, protection off or an empty selection all
    /// refuse. This does NOT consume a pass — callers should start the
    /// pass first and consume only on success, so a failed start does
    /// not burn one of today's passes.
    @discardableResult
    static func startEmergencyPass() -> Bool {
        guard SharedStore.unlockMethod != .strict,
              SharedStore.emergencyRemainingToday > 0,
              SharedStore.blockingEnabled,
              SharedStore.hasSelection,
              !SharedStore.emergencyActive
        else { return false }

        let now = Date()
        // Backdate the start by a minute: a schedule whose start is
        // "now" can be rejected / measured short by the time it is
        // registered, and DeviceActivity requires a >= 15-minute
        // interval. Window is therefore 16 minutes; the pass itself
        // still expires 15 minutes from now (or after 5 minutes of use).
        let windowStart = now.addingTimeInterval(-60)
        let windowEnd = now.addingTimeInterval(15 * 60)
        let cal = Calendar.current
        // Full year/month/day components so a pass started before
        // midnight still ends on the correct side of it.
        let schedule = DeviceActivitySchedule(
            intervalStart: cal.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: windowStart),
            intervalEnd: cal.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: windowEnd),
            repeats: false
        )
        // Usage before the pass must not count towards the 5 minutes.
        let event = makeEvent(
            selection: SharedStore.selection, thresholdMinutes: 5,
            includesPastActivity: false)
        // Replace any leftover registration from a previous pass. Its
        // intervalDidEnd may still arrive; the monitor validates it
        // against emergencyWindowEnd before clearing state.
        center.stopMonitoring([.emergencyPass])
        do {
            try center.startMonitoring(
                .emergencyPass, during: schedule,
                events: [.emergencyUsed: event])
        } catch {
            // Roll back: no pass was granted, shield goes back to
            // whatever the rules say.
            SharedStore.emergencyUntil = nil
            SharedStore.emergencyWindowEnd = nil
            SharedStore.logChange(
                "Emergency pass failed to start: \(error.localizedDescription)")
            ShieldController.refresh()
            return false
        }
        SharedStore.emergencyUntil = windowEnd
        SharedStore.emergencyWindowEnd = windowEnd
        ShieldController.removeShield()
        return true
    }

    static func endEmergencyPass() {
        SharedStore.emergencyUntil = nil
        SharedStore.emergencyWindowEnd = nil
        center.stopMonitoring([.emergencyPass])
        ShieldController.refresh()
    }
}
