import FamilyControls
import SwiftUI

/// Onboarding: hook → 3 questions → personalized projection →
/// how blocking works (incl. the DM clarification + privacy) →
/// setup (authorize, pick apps, allowance) → first rule armed →
/// experience-the-shield explainer → skippable paywall.
struct OnboardingView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var store: StoreManager
    var onFinish: () -> Void

    @State private var page = 0
    @State private var showPicker = false
    @State private var draftSelection = FamilyActivitySelection()
    @State private var allowance = 30
    @State private var showPaywall = false

    @State private var dailyMinutes = SharedStore.quizDailyMinutes
    @State private var target = SharedStore.quizTarget
    @State private var goal = SharedStore.quizGoal

    private let lastPage = 7

    var body: some View {
        VStack(spacing: 24) {
            TabView(selection: $page) {
                onboardingPage(
                    icon: "iphone.gen3.radiowaves.left.and.right",
                    title: "Your feed is stealing\nyour day.",
                    subtitle: "Short videos and games are designed to keep "
                        + "you scrolling. NoScroll puts you back in charge."
                ).tag(0)

                quizPage(
                    title: "How much time do you\nlose each day?",
                    subtitle: "Be honest — nobody sees this but you. "
                        + "It never leaves your iPhone.",
                    options: [(60, "About 1 hour"), (120, "About 2 hours"),
                              (180, "About 3 hours"), (300, "5+ hours")],
                    selected: dailyMinutes
                ) { value in
                    dailyMinutes = value
                    SharedStore.quizDailyMinutes = value
                }.tag(1)

                quizPage(
                    title: "What do you most\nwant to cut back?",
                    subtitle: "We'll aim your first rule at it.",
                    options: [("Short videos", "Short videos"),
                              ("Games", "Games"),
                              ("Social feeds", "Social feeds"),
                              ("A bit of everything", "A bit of everything")],
                    selected: target
                ) { value in
                    target = value
                    SharedStore.quizTarget = value
                }.tag(2)

                quizPage(
                    title: "What would you do\nwith the time back?",
                    subtitle: "Your goal, your rules.",
                    options: [("Focus better", "Focus better"),
                              ("Sleep earlier", "Sleep earlier"),
                              ("Study / work", "Study or work"),
                              ("Be present", "Be present with people")],
                    selected: goal
                ) { value in
                    goal = value
                    SharedStore.quizGoal = value
                }.tag(3)

                projectionPage.tag(4)
                howItWorksPage.tag(5)
                setupPage.tag(6)
                armedPage.tag(7)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            if page < 6 {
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

    // MARK: - Pages

    private func onboardingPage(icon: String, title: String,
                                subtitle: String) -> some View {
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

    private func quizPage<Value: Equatable>(
        title: String, subtitle: String,
        options: [(Value, String)], selected: Value,
        onSelect: @escaping (Value) -> Void
    ) -> some View {
        VStack(spacing: 20) {
            Spacer()
            Text(title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(spacing: 12) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                    Button {
                        onSelect(option.0)
                    } label: {
                        HStack {
                            Text(option.1)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: selected == option.0
                                  ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected == option.0
                                                 ? Theme.accent : .gray)
                        }
                        .padding(16)
                        .background(Theme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 16,
                                                    style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16,
                                             style: .continuous)
                                .stroke(selected == option.0
                                        ? Theme.accent : .clear,
                                        lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
        }
        .padding(.horizontal)
    }

    /// Personalized projection from the quiz answers.
    private var projectionPage: some View {
        let savedPerDay = max(0, dailyMinutes - allowance)
        let hoursPerYear = savedPerDay * 365 / 60
        let daysPerYear = hoursPerYear / 24
        return VStack(spacing: 20) {
            Spacer()
            Image(systemName: "hourglass")
                .font(.system(size: 64))
                .foregroundStyle(Theme.accent)
            Text("That's about \(hoursPerYear) hours\na year.")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text("Roughly \(daysPerYear) full days spent on "
                 + "\(target.lowercased()). Cap it at \(allowance) minutes "
                 + "a day and most of that time comes back — for "
                 + "\(goal.lowercased()).")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Text("Estimate based on your answers. Your actual results "
                 + "are tracked in History.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private var howItWorksPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("How NoScroll works")
                    .font(.title.bold())

                explainerRow(
                    icon: "shield.fill",
                    title: "Only the apps you choose",
                    text: "Short-video apps, games, or any app you pick. "
                        + "Chat, payments and work apps you don't pick "
                        + "always stay open.")
                explainerRow(
                    icon: "exclamationmark.bubble.fill",
                    title: "A blocked app is fully blocked",
                    text: "When an app is shielded, the whole app won't "
                        + "open — including its built-in messages/DMs. "
                        + "Keep your separate chat apps unblocked and "
                        + "you'll never miss a conversation.")
                explainerRow(
                    icon: "lock.shield.fill",
                    title: "Private by design",
                    text: "Everything runs on your iPhone. No account, "
                        + "no tracking, no analytics — NoScroll collects "
                        + "no data at all.")
                explainerRow(
                    icon: "timer",
                    title: "Rules you can't undo on impulse",
                    text: "Tightening a rule is instant. Loosening one "
                        + "(more time, fewer apps, protection off) takes "
                        + "effect after a delay, so a weak moment can't "
                        + "undo your decision.")
            }
            .padding(.vertical)
        }
    }

    private func explainerRow(icon: String, title: String,
                              text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Theme.accent)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    private var setupPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Set up in 30 seconds")
                    .font(.title.bold())

                VStack(alignment: .leading, spacing: 10) {
                    Text("1. Allow Screen Time access")
                        .font(.headline)
                    Text("NoScroll uses Apple's Screen Time to block apps "
                         + "you choose. Everything stays on your device — "
                         + "no data is collected or shared.")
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
                    Text("Pick your short-video and game apps — or any app "
                         + "that eats your time. Remember: a blocked app "
                         + "won't open at all, including its DMs. Leave "
                         + "your chat apps out.")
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

                Button("Arm my first rule") {
                    // Auto-arm: save the rule and turn protection on now.
                    appState.saveSelection(draftSelection, isPro: store.isPro)
                    appState.setAllowance(allowance)
                    appState.setBlockingEnabled(true)
                    SharedStore.syncActiveSceneFromLegacy()
                    withAnimation { page = lastPage }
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

    private var armedPage: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "shield.fill")
                .font(.system(size: 72))
                .foregroundStyle(Theme.accent)
            Text("Your first rule is armed.")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text("Try it: open one of your blocked apps after your "
                 + "\(allowance)-minute allowance, or tap \"Block right "
                 + "now\" on the home screen, and you'll meet the shield "
                 + "instead of the feed. Your chat apps keep working "
                 + "as normal.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            VStack(spacing: 12) {
                Button("See NoScroll Pro") {
                    showPaywall = true
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Theme.accent)
                .frame(maxWidth: .infinity)

                Button("Start free") {
                    onFinish()
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal)
            Spacer()
        }
    }
}
