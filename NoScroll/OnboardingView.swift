import FamilyControls
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var store: StoreManager
    var onFinish: () -> Void

    @State private var page = 0
    @State private var showPicker = false
    @State private var draftSelection = FamilyActivitySelection()
    @State private var allowance = 30
    @State private var showPaywall = false

    var body: some View {
        VStack(spacing: 24) {
            TabView(selection: $page) {
                onboardingPage(
                    icon: "iphone.gen3.radiowaves.left.and.right",
                    title: "Your feed is stealing\nyour day.",
                    subtitle: "The average person loses hours to short videos and games. NoScroll gives them back."
                ).tag(0)
                onboardingPage(
                    icon: "shield.fill",
                    title: "Block the scroll.\nKeep everything else.",
                    subtitle: "Only short-video apps, games and apps you choose get blocked. Chat, payments and work always stay open."
                ).tag(1)
                setupPage.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            if page < 2 {
                Button("Continue") {
                    withAnimation { page += 1 }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Theme.accent)
            }
        }
        .padding()
        .background(Theme.background.ignoresSafeArea())
        .familyActivityPicker(isPresented: $showPicker, selection: $draftSelection)
        .sheet(isPresented: $showPaywall, onDismiss: onFinish) {
            PaywallView()
        }
    }

    private func onboardingPage(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 72))
                .foregroundStyle(Theme.accent)
            Text(title)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Spacer()
        }
    }

    private var setupPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Set up in 30 seconds")
                    .font(.title.bold())

                VStack(alignment: .leading, spacing: 10) {
                    Text("1. Allow Screen Time access")
                        .font(.headline)
                    Text("NoScroll uses Apple's Screen Time to block apps you choose. Everything stays on your device.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if appState.isAuthorized {
                        Label("Access granted", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Allow access") {
                            Task { await appState.requestAuthorization() }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                    }
                }
                .cardStyle()

                VStack(alignment: .leading, spacing: 10) {
                    Text("2. Choose apps to block")
                        .font(.headline)
                    Text("Pick your short-video and game apps — or any app that eats your time.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button(draftSelection.applicationTokens.isEmpty
                           ? "Choose apps" : "\(draftSelection.applicationTokens.count) apps selected") {
                        showPicker = true
                    }
                    .buttonStyle(.bordered)
                    .disabled(!appState.isAuthorized)
                }
                .cardStyle()

                VStack(alignment: .leading, spacing: 10) {
                    Text("3. Daily allowance")
                        .font(.headline)
                    Text("After \(allowance) minutes a day, those apps get blocked until tomorrow.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Picker("Allowance", selection: $allowance) {
                        ForEach([15, 30, 45, 60], id: \.self) { minutes in
                            Text("\(minutes) min").tag(minutes)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .cardStyle()

                Button("Start focusing") {
                    appState.saveSelection(draftSelection, isPro: store.isPro)
                    appState.setAllowance(allowance)
                    appState.setBlockingEnabled(true)
                    showPaywall = true
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Theme.accent)
                .frame(maxWidth: .infinity)
                .disabled(!appState.isAuthorized
                          || draftSelection.applicationTokens.isEmpty
                            && draftSelection.categoryTokens.isEmpty)
            }
            .padding(.vertical)
        }
    }
}
