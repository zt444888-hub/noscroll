import Foundation
import StoreKit
import UserNotifications

/// StoreKit 2 manager for NoScroll Pro.
/// Product IDs must match App Store Connect:
/// - com.leon.noscroll.pro.yearly  (auto-renewable, 7-day free trial)
/// - com.leon.noscroll.pro.monthly (auto-renewable)
/// - com.leon.noscroll.pro.lifetime (non-consumable)
@MainActor
final class StoreManager: ObservableObject {
    static let yearlyID = "com.leon.noscroll.pro.yearly"
    static let monthlyID = "com.leon.noscroll.pro.monthly"
    static let lifetimeID = "com.leon.noscroll.pro.lifetime"
    static let allIDs = [yearlyID, monthlyID, lifetimeID]

    @Published private(set) var products: [Product] = []
    @Published private(set) var isPro: Bool = SharedStore.isPro
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                    await self?.refreshEntitlements()
                }
            }
        }
        Task {
            await loadProducts()
            await refreshEntitlements()
        }
    }

    deinit { updatesTask?.cancel() }

    var yearly: Product? { products.first { $0.id == Self.yearlyID } }
    var monthly: Product? { products.first { $0.id == Self.monthlyID } }
    var lifetime: Product? { products.first { $0.id == Self.lifetimeID } }

    func loadProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await Product.products(for: Self.allIDs)
            products = loaded.sorted { lhs, rhs in
                (Self.allIDs.firstIndex(of: lhs.id) ?? 0)
                    < (Self.allIDs.firstIndex(of: rhs.id) ?? 0)
            }
        } catch {
            errorMessage = "Could not load prices. Check your connection and try again."
        }
    }

    func purchase(_ product: Product) async {
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    if transaction.productID == Self.yearlyID {
                        // Ask now (not at launch) so we can remind the
                        // user before the trial converts.
                        _ = try? await UNUserNotificationCenter.current()
                            .requestAuthorization(options: [.alert, .sound])
                    }
                    await refreshEntitlements()
                }
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = "Purchase failed. Please try again."
        }
    }

    func restorePurchases() async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
        } catch {
            errorMessage = "Restore failed. Please try again."
        }
    }

    func refreshEntitlements() async {
        var entitled = false
        var yearlyTransaction: Transaction?
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               Self.allIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                entitled = true
                if transaction.productID == Self.yearlyID {
                    yearlyTransaction = transaction
                }
            }
        }
        isPro = entitled
        SharedStore.isPro = entitled
        await updateTrialReminder(for: yearlyTransaction)
    }

    /// Transparent trial reminder: if the yearly plan is in its 7-day
    /// free trial (expiry within ~8 days of purchase), schedule a local
    /// notification on day 6, before any charge. No reminder otherwise.
    private func updateTrialReminder(for transaction: Transaction?) async {
        let center = UNUserNotificationCenter.current()
        let identifier = "noscroll.trialReminder"
        guard let transaction,
              let expiration = transaction.expirationDate,
              expiration.timeIntervalSince(transaction.purchaseDate) < 8 * 24 * 3600
        else {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            return
        }
        let fireDate = transaction.purchaseDate.addingTimeInterval(6 * 24 * 3600)
        guard fireDate > Date() else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional else { return }

        let content = UNMutableNotificationContent()
        content.title = "Your NoScroll trial ends tomorrow"
        content.body = "After the trial, Pro renews at $29.99/year. "
            + "Keep it, or cancel anytime in iOS Settings > Apple ID > "
            + "Subscriptions — no charge if you cancel before it ends."
        content.sound = .default
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: components, repeats: false)
        let request = UNNotificationRequest(
            identifier: identifier, content: content, trigger: trigger)
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        try? await center.add(request)
    }
}
