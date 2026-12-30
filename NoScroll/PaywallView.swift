import StoreKit
import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var store: StoreManager
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID = StoreManager.yearlyID

    // Outcome-focused copy: sell the result, not the underlying API.
    // Every item here is actually gated behind Pro. Unlock tasks
    // (wait / breathe / push-ups / strict) are free for everyone, so
    // they are deliberately not listed as a Pro benefit.
    private let features = [
        "Work, Study and Night scenes — a rule for every part of your day",
        "Block unlimited apps, not just 3",
        "Block whole categories and websites, not just single apps",
        "Weekend allowance: looser Saturdays, stricter Mondays",
        "Extended history — up to 400 days, not just the last 7",
        "Up to 5 emergency passes a day (you set the limit)"
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "shield.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(Theme.accent)
                        Text("NoScroll Pro")
                            .font(.largeTitle.bold())
                        Text("Take your time back, for less than a coffee a month.")
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(features, id: \.self) { feature in
                            Label(feature, systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.primary)
                        }
                    }
                    .cardStyle()

                    if store.products.isEmpty {
                        VStack(spacing: 12) {
                            if store.isLoading {
                                ProgressView()
                            }
                            Text(store.errorMessage
                                 ?? "Prices are loading. If this persists, check your connection.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Button("Retry") {
                                Task { await store.loadProducts() }
                            }
                            .buttonStyle(.bordered)
                        }
                        .frame(maxWidth: .infinity)
                        .cardStyle()
                    } else {
                        ForEach(store.products, id: \.id) { product in
                            planRow(product)
                        }
                    }

                    Button {
                        if let product = selectedProduct {
                            Task {
                                await store.purchase(product)
                                if store.isPro { dismiss() }
                            }
                        }
                    } label: {
                        Text(purchaseButtonTitle)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(Theme.accent)
                    .disabled(selectedProduct == nil || store.isLoading)

                    Label("Private by design: everything stays on your "
                          + "iPhone. No account, no tracking, no data "
                          + "collected.",
                          systemImage: "lock.shield.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(priceFooterText)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack {
                        Button("Restore purchases") {
                            Task {
                                await store.restorePurchases()
                                if store.isPro { dismiss() }
                            }
                        }
                        Spacer()
                        Link("Privacy",
                             destination: URL(string: "https://example.com/noscroll/privacy")!)
                        Link("Terms",
                             destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    }
                    .font(.subheadline)
                }
                .padding()
            }
            .background(Theme.background.ignoresSafeArea())
            .onAppear { correctSelectedID() }
            .onChange(of: store.products.map(\.id)) { _, _ in
                correctSelectedID()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not now") { dismiss() }
                }
            }
            .alert("Something went wrong",
                   isPresented: Binding(
                    get: { store.errorMessage != nil && !store.products.isEmpty },
                    set: { if !$0 { store.errorMessage = nil } }
                   )) {
                Button("OK", role: .cancel) { store.errorMessage = nil }
            } message: {
                Text(store.errorMessage ?? "")
            }
        }
    }

    private var selectedProduct: Product? {
        store.products.first { $0.id == selectedID }
    }

    /// If the default (yearly) product didn't load, select a product
    /// that actually exists instead of leaving a dead selection.
    private func correctSelectedID() {
        guard !store.products.isEmpty,
              selectedProduct == nil else { return }
        selectedID = store.yearly?.id ?? store.products[0].id
    }

    private var purchaseButtonTitle: String {
        if let product = selectedProduct,
           let trial = store.trialText(for: product) {
            return "Start \(trial)"
        }
        return "Upgrade to Pro"
    }

    /// Footer built from StoreKit display prices and real trial
    /// eligibility — never hard-coded amounts or a trial promise for
    /// users who are not eligible.
    private var priceFooterText: String {
        var parts: [String] = []
        if let yearly = store.yearly {
            if let trial = store.trialText(for: yearly) {
                parts.append("Yearly plan: \(trial), then "
                             + "\(yearly.displayPrice)/year.")
            } else {
                parts.append("Yearly plan: \(yearly.displayPrice)/year.")
            }
        }
        if let monthly = store.monthly {
            if let trial = store.trialText(for: monthly) {
                parts.append("Monthly plan: \(trial), then "
                             + "\(monthly.displayPrice)/month.")
            } else {
                parts.append("Monthly plan: \(monthly.displayPrice)/month.")
            }
        }
        if let lifetime = store.lifetime {
            parts.append("Lifetime: \(lifetime.displayPrice) once.")
        }
        if parts.isEmpty {
            parts.append("Prices are shown on each plan above before "
                         + "you buy.")
        }
        parts.append("Subscriptions renew automatically until cancelled "
                     + "in iOS Settings > Apple ID > Subscriptions, at "
                     + "least 24 hours before the period ends. Prices "
                     + "may vary by region; the price shown on the plan "
                     + "is the price you pay.")
        return parts.joined(separator: " ")
    }

    private func planRow(_ product: Product) -> some View {
        let isSelected = selectedID == product.id
        return Button {
            selectedID = product.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(planTitle(product))
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(planSubtitle(product))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(product.displayPrice)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Image(systemName: isSelected
                      ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Theme.accent : .gray)
            }
            .padding(16)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(isSelected ? Theme.accent : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    private func planTitle(_ product: Product) -> String {
        switch product.id {
        case StoreManager.yearlyID: return "Yearly"
        case StoreManager.monthlyID: return "Monthly"
        case StoreManager.lifetimeID: return "Lifetime"
        default: return product.displayName
        }
    }

    private func planSubtitle(_ product: Product) -> String {
        let trial = store.trialText(for: product)
        switch product.id {
        case StoreManager.yearlyID:
            return trial.map { "\($0), then billed yearly" }
                ?? "Billed yearly, cancel anytime"
        case StoreManager.monthlyID:
            return trial.map { "\($0), then billed monthly" }
                ?? "Billed monthly, cancel anytime"
        case StoreManager.lifetimeID:
            return "One payment, yours forever"
        default:
            return product.description
        }
    }
}
