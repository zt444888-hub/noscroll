import StoreKit
import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var store: StoreManager
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID = StoreManager.yearlyID

    // Outcome-focused copy: sell the result, not the underlying API.
    private let features = [
        "Work, Study and Night scenes — a rule for every part of your day",
        "Block unlimited apps, not just 3",
        "Weekend allowance: looser Saturdays, stricter Mondays",
        "Full history — see every day you've stayed in control",
        "Up to 5 emergency passes a day (you set the limit)",
        "Your choice of unlock task: wait, breathe, push-ups or strict"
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
                        if let product = store.products.first(where: { $0.id == selectedID }) {
                            Task {
                                await store.purchase(product)
                                if store.isPro { dismiss() }
                            }
                        }
                    } label: {
                        Text(selectedID == StoreManager.yearlyID
                             ? "Start 7-day free trial" : "Upgrade to Pro")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(Theme.accent)
                    .disabled(store.products.isEmpty || store.isLoading)

                    Label("Private by design: everything stays on your "
                          + "iPhone. No account, no tracking, no data "
                          + "collected.",
                          systemImage: "lock.shield.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text("Yearly plan: 7-day free trial, then $29.99/year. Monthly plan: $5.99/month. Lifetime: $79.99 once. Subscriptions renew automatically until cancelled in iOS Settings > Apple ID > Subscriptions, at least 24 hours before the period ends. Prices may vary by region; the price shown on the plan is the price you pay.")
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
        switch product.id {
        case StoreManager.yearlyID:
            return "7-day free trial, then billed yearly"
        case StoreManager.monthlyID:
            return "Billed monthly, cancel anytime"
        case StoreManager.lifetimeID:
            return "One payment, yours forever"
        default:
            return product.description
        }
    }
}
