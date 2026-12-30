import FamilyControls
import SwiftUI
import UIKit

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
    @State private var armError: String?

    @State private var dailyMinutes = SharedStore.quizDailyMinutes
    @State private var target = SharedStore.quizTarget
    @State private var goal = SharedStore.quizGoal

    private let lastPage = 7

    var body: some View {
        VStack(spacing: 24) {
            // Conditional rendering, not a swipeable TabView: pages
            // cannot be skipped by swiping, so setup (authorization +
            // a non-empty block list) cannot be bypassed on the way
            // to the "armed" page. Scrolling inside a page still works.
            Group {
                switch page {
                case 0:
                    onboardingPage(
                        icon: "iphone.gen3.radiowaves.left.and.right",
                        title: "Your feed is stealing\nyour day.",
                        subtitle: "Short videos and games are designed to "
                            + "keep you scrolling. NoScroll puts you "
                            + "back in charge.")
                case 1:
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
                    }
                case 2:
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
                    }
                case 3:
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
                    }
                case 4:
                    projectionPage
                case 5:
                    howItWorksPage
                case 6:
                    setupPage
                default:
                    armedPage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 8) {
                ForEach(0...lastPage, id: \.self) { index in
                    Circle()
                        .fill(index == page ? Theme.accent : Color.gray.opacity(0.4))
                        .frame(width: 8, height: 8)
                }
            }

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
        .onAppear { appState.refresh() }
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

    /// Personalized projection from the quiz answers. "Spent" (at the
    /// current daily rate) and "saved" (after capping at the allowance)
    /// are different numbers and are labelled as such; days are derived
    /// from the same hours figure so the two always agree.
    private var projectionPage: some View {
        let spentHoursPerYear =
            Int((Double(dailyMinutes) * 365 / 60).rounded())
        let spentDaysPerYear =
            Int((Double(spentHoursPerYear) / 24).rounded())
        let savedPerDay = max(0, dailyMinutes - allowance)
        let savedHoursPerYear =
            Int((Double(savedPerDay) * 365 / 60).rounded())
        let savedDaysPerYear =
            Int((Double(savedHoursPerYear) / 24).rounded())
        return VStack(spacing: 20) {
            Spacer()
            Image(systemName: "hourglass")
                .font(.system(size: 64))
                .foregroundStyle(Theme.accent)
            if savedPerDay > 0 {
                Text("You could get back about\n\(savedHoursPerYear) hours a year.")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                Text("At about \(dailyMinutes) minutes a day, that's "
                     + "roughly \(spentHoursPerYear) hours "
                     + "(\(spentDaysPerYear) full days) a year spent on "
                     + "\(target.lowercased()). Cap it at \(allowance) "
                     + "minutes a day and you'd save about "
                     + "\(savedHoursPerYear) hours "
                     + "(\(savedDaysPerYear) full days) of that — for "
                     + "\(goal.lowercased()). You'll pick your allowance "
                     + "in setup; a different cap changes the saving.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            } else {
                Text("That's already within\na \(allowance)-minute cap.")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                Text("At about \(dailyMinutes) minutes a day you're "
                     + "spending roughly \(spentHoursPerYear) hours "
                     + "(\(spentDaysPerYear) full days) a year on "
                     + "\(target.lowercased()). A daily cap keeps it "
                     + "from creeping up — time for \(goal.lowercased()).")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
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
                    } else if appState.authorizationStatus == .denied {
                        // iOS won't show the prompt again after a denial;
                        // the only way back is iOS Settings.
                        Text("Screen Time access was denied, so NoScroll "
                             + "can't block anything yet. Allow it in "
                             + "iOS Settings > Screen Time > NoScroll, "
                             + "then come back here — this page updates "
                             + "automatically.")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                        Link("Open iOS Settings",
                             destination: URL(string: UIApplication.openSettingsURLString)!)
                            .font(.subheadline.bold())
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
                    Button(selectionSummary) {
                        showPicker = true
                    }
                    .buttonStyle(.bordered)
                    .disabled(!appState.isAuthorized)
                    if !appState.isAuthorized {
                        Text("Allow Screen Time access above first, "
                             + "then choose what to block.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if freePlanWouldTrim {
                        Text(store.isPro
                             ? ""
                             : "Free plan blocks up to 3 individual apps. "
                                + "Categories and websites are Pro "
                                + "features and will be removed when you "
                                + "arm this rule"
                                + (draftSelection.applicationTokens.isEmpty
                                   ? " — pick at least one individual app, "
                                     + "or upgrade to Pro, to continue."
                                   : "."))
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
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

                if let armError {
                    Text(armError)
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }

                Button("Arm my first rule") {
                    // Auto-arm: save the rule and turn protection on
                    // now, then verify it really armed before showing
                    // the confirmation page.
                    appState.saveSelection(draftSelection, isPro: store.isPro)
                    appState.setAllowance(allowance)
                    appState.setBlockingEnabled(true)
                    SharedStore.syncActiveSceneFromLegacy()
                    if appState.isAuthorized, appState.hasSelection,
                       appState.blockingEnabled {
                        armError = nil
                        withAnimation { page = lastPage }
                    } else {
                        armError = appState.blockingNotice
                            ?? "Protection couldn't be turned on. Check "
                                + "Screen Time access and your app "
                                + "selection, then try again."
                        appState.blockingNotice = nil
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Theme.accent)
                .frame(maxWidth: .infinity)
                .disabled(!canArm)
            }
            .padding(.vertical)
        }
    }

    /// Accurate selection summary, including categories and websites
    /// (picking only a category must not read as "0 apps selected").
    private var selectionSummary: String {
        var parts: [String] = []
        let apps = draftSelection.applicationTokens.count
        let categories = draftSelection.categoryTokens.count
        let websites = draftSelection.webDomainTokens.count
        if apps > 0 { parts.append("\(apps) app\(apps == 1 ? "" : "s")") }
        if categories > 0 {
            parts.append("\(categories) categor\(categories == 1 ? "y" : "ies")")
        }
        if websites > 0 {
            parts.append("\(websites) website\(websites == 1 ? "" : "s")")
        }
        return parts.isEmpty ? "Choose apps"
            : parts.joined(separator: " · ") + " selected"
    }

    /// The free plan would trim this draft (categories/websites, or
    /// more than 3 apps) when the rule is armed.
    private var freePlanWouldTrim: Bool {
        !store.isPro && !appState.isWithinFreeLimit(draftSelection)
    }

    /// Arming requires authorization and a list that is still
    /// non-empty after any free-plan trimming.
    private var canArm: Bool {
        guard appState.isAuthorized else { return false }
        if store.isPro {
            return AppState.selectionIsNonEmpty(draftSelection)
        }
        return !draftSelection.applicationTokens.isEmpty
    }

    private var armedPage: some View {
        // Defense in depth: never claim a rule is armed when access
        // is missing or the block list is empty.
        if !appState.isAuthorized || !appState.hasSelection
            || !appState.blockingEnabled {
            return AnyView(notArmedPage)
        }
        return AnyView(armedContent)
    }

    private var notArmedPage: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "shield.slash")
                .font(.system(size: 72))
                .foregroundStyle(.orange)
            Text("Not armed yet.")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text(!appState.isAuthorized
                 ? "Screen Time access is off, so NoScroll can't block "
                    + "apps yet. Allow it in setup (or iOS Settings > "
                    + "Screen Time), then arm your first rule."
                 : "Your block list is empty, so there's nothing to "
                    + "protect yet. Go back to setup and choose at "
                    + "least one app.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("Back to setup") {
                withAnimation { page = 6 }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(Theme.accent)
            Spacer()
        }
    }

    private var armedContent: some View {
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
