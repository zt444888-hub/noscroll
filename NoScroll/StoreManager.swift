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
    /// Product IDs whose introductory offer this Apple ID is actually
    /// eligible for. Trial copy must only be shown for these — a user
    /// who already used the trial must never be promised another one.
    @Published private(set) var introOfferEligibleIDs: Set<String> = []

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

    /// "7-day free trial" style text, but only when the product really
    /// has a free-trial introductory offer AND this user is eligible
    /// for it. Nil otherwise — callers must not mention a trial.
    func trialText(for product: Product) -> String? {
        guard introOfferEligibleIDs.contains(product.id),
              let offer = product.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial else { return nil }
        let period = offer.period
        let unit: String
        switch period.unit {
        case .day: unit = "day"
        case .week: unit = "week"
        case .month: unit = "month"
        case .year: unit = "year"
        @unknown default: unit = "day"
        }
        return "\(period.value)-\(unit) free trial"
    }

    func loadProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await Product.products(for: Self.allIDs)
            products = loaded.sorted { lhs, rhs in
                (Self.allIDs.firstIndex(of: lhs.id) ?? 0)
                    < (Self.allIDs.firstIndex(of: rhs.id) ?? 0)
            }
            if products.isEmpty {
                errorMessage = "Prices are unavailable right now. "
                    + "Check your connection and try again."
            } else {
                errorMessage = nil
            }
            await updateIntroOfferEligibility()
        } catch {
            errorMessage = "Could not load prices. Check your connection and try again."
        }
    }

    private func updateIntroOfferEligibility() async {
        var eligible: Set<String> = []
        for product in products {
            if let subscription = product.subscription,
               subscription.introductoryOffer != nil,
               await subscription.isEligibleForIntroOffer {
                eligible.insert(product.id)
            }
        }
        introOfferEligibleIDs = eligible
    }

    func purchase(_ product: Product) async {
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    await refreshEntitlements()
                    if isPro {
                        errorMessage = nil
                        if transaction.productID == Self.yearlyID {
                            // Ask now (not at launch) so we can remind
                            // the user before the trial converts. If
                            // permission is granted in the prompt,
                            // schedule the reminder right after —
                            // refreshEntitlements above ran before the
                            // grant and could not schedule it.
                            NotificationManager.requestPermissionIfNeeded {
                                Task { await self.refreshEntitlements() }
                            }
                        }
                    } else {
                        errorMessage = "Your purchase went through but "
                            + "Pro isn't active yet. Tap Restore "
                            + "purchases, or restart NoScroll."
                    }
                case .unverified:
                    errorMessage = "This purchase couldn't be verified "
                        + "with the App Store, so Pro was not "
                        + "activated. If you were charged, tap Restore "
                        + "purchases; otherwise try again."
                }
            case .userCancelled:
                errorMessage = nil
            case .pending:
                errorMessage = "Your purchase is pending approval "
                    + "(for example Ask to Buy). Pro will activate "
                    + "automatically once it's approved — no need to "
                    + "buy again."
            @unknown default:
                errorMessage = "Purchase didn't complete. Please try again."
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
            errorMessage = isPro
                ? nil
                : "No previous NoScroll Pro purchase was found for "
                    + "this Apple ID."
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
        WidgetRefresher.reload()
        await updateIntroOfferEligibility()
        await updateTrialReminder(for: yearlyTransaction)
    }

    /// Whether the yearly subscription will auto-renew, from StoreKit's
    /// renewal info. Nil when it can't be determined.
    private func yearlyWillAutoRenew() async -> Bool? {
        guard let subscription = yearly?.subscription,
              let statuses = try? await subscription.status else {
            return nil
        }
        for status in statuses {
            if case .verified(let renewalInfo) = status.renewalInfo {
                return renewalInfo.willAutoRenew
            }
        }
        return nil
    }

    /// Transparent trial reminder: if the yearly plan is in its 7-day
    /// free trial (expiry within ~8 days of purchase), schedule a local
    /// notification on day 6, before any charge. No reminder otherwise.
    /// Every guard failure clears any previously scheduled reminder, so
    /// a stale one can never fire after the trial situation changed.
    private func updateTrialReminder(for transaction: Transaction?) async {
        let center = UNUserNotificationCenter.current()
        let identifier = "noscroll.trialReminder"
        guard SharedStore.notifyTrialReminder,
              let transaction,
              let expiration = transaction.expirationDate,
              expiration.timeIntervalSince(transaction.purchaseDate) < 8 * 24 * 3600
        else {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            return
        }
        let fireDate = transaction.purchaseDate.addingTimeInterval(6 * 24 * 3600)
        guard fireDate > Date() else {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            return
        }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional else {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            return
        }

        // Price from StoreKit (displayPrice, localized) — never a
        // hard-coded dollar amount. If products haven't loaded, say
        // so generically instead of inventing a price.
        let priceText = yearly?.displayPrice
        let willAutoRenew = await yearlyWillAutoRenew()
        let content = UNMutableNotificationContent()
        content.title = "Your NoScroll trial ends tomorrow"
        if willAutoRenew == false {
            content.body = "You've already cancelled, so you won't be "
                + "charged. Pro stays active until the trial ends."
        } else if let priceText {
            content.body = "After the trial, Pro renews at "
                + "\(priceText)/year. Keep it, or cancel anytime in "
                + "iOS Settings > Apple ID > Subscriptions — no charge "
                + "if you cancel before it ends."
        } else {
            content.body = "After the trial, Pro renews at the yearly "
                + "price shown in NoScroll. Keep it, or cancel anytime "
                + "in iOS Settings > Apple ID > Subscriptions — no "
                + "charge if you cancel before it ends."
        }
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
