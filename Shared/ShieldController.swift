import Foundation
import FamilyControls
import ManagedSettings

/// Applies or removes the shield for the user's selected apps/categories.
/// Used identically by the app, the monitor extension and the shield action
/// extension so state stays consistent.
enum ShieldController {
    private static let store = ManagedSettingsStore()

    static func applyShield() {
        let selection = SharedStore.selection
        store.shield.applications = selection.applicationTokens.isEmpty
            ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty
            ? nil : .specific(selection.categoryTokens, except: [])
        store.shield.webDomains = selection.webDomainTokens.isEmpty
            ? nil : selection.webDomainTokens
        syncAntiBypass()
    }

    static func removeShield() {
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.shield.webDomains = nil
        syncAntiBypass()
    }

    /// Reconcile the shield with the current rules.
    static func refresh() {
        if SharedStore.shouldShieldNow {
            applyShield()
        } else {
            removeShield()
        }
    }

    /// Anti-bypass: in strict mode with protection on, apps cannot be
    /// deleted (denyAppRemoval), so NoScroll itself cannot be removed
    /// in a moment of weakness. Note this is an iOS-wide restriction
    /// while it is active; it lifts when strict mode or protection
    /// is turned off (which itself is delayed — see PendingRelaxation).
    static func syncAntiBypass() {
        let strict = SharedStore.blockingEnabled
            && SharedStore.unlockMethod == .strict
        store.application.denyAppRemoval = strict ? true : nil
    }

    static func clearAntiBypass() {
        store.application.denyAppRemoval = nil
    }
}
