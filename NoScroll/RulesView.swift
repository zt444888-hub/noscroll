import FamilyControls
import SwiftUI
import UIKit

struct RulesView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var store: StoreManager

    @State private var showPicker = false
    @State private var draftSelection = FamilyActivitySelection()
    @State private var customAllowance = 30
    @State private var useCustom = false
    @State private var windowStart = Date()
    @State private var windowEnd = Date()
    @State private var refreshTick = 0

    var body: some View {
        // Reading refreshTick forces a redraw of sections that read
        // SharedStore directly when a binding bumps the tick.
        let _ = refreshTick
        return NavigationStack {
            List {
                if !appState.pendingRelaxations.isEmpty {
                    pendingSection
                }

                sceneSection
                blockedAppsSection
                allowanceSection
                weekendSection
                windowSection
                emergencySection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Rules")
            .familyActivityPicker(isPresented: $showPicker, selection: $draftSelection)
            .onChange(of: showPicker) { _, isPresented in
                if !isPresented {
                    // No change in the picker: don't save, don't log,
                    // don't restart monitoring (which would reset
                    // usage counting). An unchanged-but-over-the-free-
                    // limit list still goes through saveSelection so
                    // it gets trimmed.
                    let unchanged = appState.selectionEqualsCurrent(draftSelection)
                    if !unchanged || (!store.isPro
                        && !appState.isWithinFreeLimit(draftSelection)) {
                        appState.saveSelection(draftSelection, isPro: store.isPro)
                    }
                    refreshTick += 1
                }
            }
            .onAppear {
                appState.refresh()
                loadWindowDates()
                syncAllowanceState()
                refreshTick += 1
            }
        }
    }

    // MARK: - Sections

    private var pendingSection: some View {
        Section("Scheduled changes") {
            ForEach(appState.pendingRelaxations) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.summary)
                        .font(.subheadline)
                    Text("Takes effect \(item.effectiveAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Cancel this change", role: .destructive) {
                        appState.cancelRelaxation(id: item.id)
                        refreshTick += 1
                    }
                    .font(.caption)
                }
            }
            Text("Loosening a rule is delayed on purpose, so a moment of "
                 + "weakness can't undo it. Tightening applies instantly.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var sceneSection: some View {
        Section("Scene") {
            ForEach(SharedStore.scenes) { scene in
                let isActive = appState.activeSceneID == scene.id
                let locked = !store.isPro && scene.id != SharedStore.scenes.first?.id
                Button {
                    if locked {
                        appState.showPaywall = true
                    } else if !isActive {
                        appState.switchScene(to: scene.id)
                        loadWindowDates()
                        syncAllowanceState()
                        refreshTick += 1
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(scene.name)
                                .foregroundStyle(.primary)
                            Text(sceneSummary(scene))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if locked {
                            Text("PRO")
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Theme.accentSoft)
                                .clipShape(Capsule())
                        } else if isActive {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }
            }
            Text(store.isPro
                 ? "Each scene has its own apps, allowance and block window."
                 : "Free plan includes one scene. Pro adds Study and Night scenes with their own rules.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func sceneSummary(_ scene: SharedStore.RuleScene) -> String {
        let window = scene.windowEnabled
            ? " · blocked \(timeText(scene.windowStartMinutes))–\(timeText(scene.windowEndMinutes))"
            : ""
        return "\(scene.allowanceMinutes) min/day\(window)"
    }

    private func timeText(_ minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    private var blockedAppsSection: some View {
        Section("Blocked apps") {
            Button {
                draftSelection = appState.selection
                showPicker = true
            } label: {
                HStack {
                    Label("Short videos, games & custom apps",
                          systemImage: "apps.iphone")
                    Spacer()
                    Text(selectionCountText)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(!appState.isAuthorized)
            if !appState.isAuthorized {
                Text(appState.authorizationStatus == .denied
                     ? "Screen Time access is denied, so apps can't be "
                        + "chosen or blocked. Allow it in iOS Settings "
                        + "> Screen Time, then come back here."
                     : "Allow Screen Time access first — NoScroll "
                        + "needs it to block apps.")
                    .font(.caption)
                    .foregroundStyle(.orange)
                if appState.authorizationStatus == .denied {
                    Link("Open iOS Settings",
                         destination: URL(string: UIApplication.openSettingsURLString)!)
                        .font(.caption.bold())
                }
            }
            Text("A blocked app won't open at all — including its "
                 + "built-in messages/DMs. Keep separate chat apps "
                 + "unblocked so conversations always get through.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !store.isPro {
                Text("Free plan: up to 3 individual apps. Categories "
                     + "and websites are Pro features.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var selectionCountText: String {
        var parts: [String] = []
        let apps = appState.selection.applicationTokens.count
        let categories = appState.selection.categoryTokens.count
        let websites = appState.selection.webDomainTokens.count
        if apps > 0 { parts.append("\(apps) app\(apps == 1 ? "" : "s")") }
        if categories > 0 {
            parts.append("\(categories) categor\(categories == 1 ? "y" : "ies")")
        }
        if websites > 0 {
            parts.append("\(websites) website\(websites == 1 ? "" : "s")")
        }
        return parts.isEmpty ? "None selected" : parts.joined(separator: " · ")
    }

    private var allowanceSection: some View {
        Section("Daily allowance") {
            Picker("Allowance", selection: allowanceBinding) {
                Text("0 minutes (block right away)").tag(0)
                ForEach([15, 30, 45, 60], id: \.self) { minutes in
                    Text("\(minutes) minutes").tag(minutes)
                }
                Text("Custom").tag(-1)
            }
            if useCustom {
                Stepper("Custom: \(customAllowance) minutes",
                        value: $customAllowance, in: 0...480, step: 5)
                Button("Apply custom allowance") {
                    appState.setAllowance(customAllowance)
                    refreshTick += 1
                }
                .disabled(customAllowance == appState.allowanceMinutes)
            }
            Text("After the allowance, blocked apps stay shielded until "
                 + "tomorrow. Raising the allowance takes effect after "
                 + "a delay (\(SharedStore.relaxationDelayText)).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var weekendSection: some View {
        Section("Weekend allowance") {
            if store.isPro {
                Toggle("Different limit on weekends",
                       isOn: weekendEnabledBinding)
                // Always editable, even while off, so a stricter
                // weekend limit can be set before turning it on
                // (turning it on with a larger limit is delayed).
                Stepper("Weekend: \(SharedStore.weekendAllowanceMinutes) minutes",
                        value: weekendAllowanceBinding,
                        in: 0...480, step: 5)
                Text("Applies Saturday and Sunday when on. Raising it, "
                     + "or turning it on with a larger limit than "
                     + "weekdays, is delayed like other relaxations.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                proRow(title: "Weekend allowance",
                       subtitle: "Pro lets weekends run on a different limit.")
            }
        }
    }

    private var windowSection: some View {
        Section("Block window") {
            Toggle("Block during set hours", isOn: windowEnabledBinding)
            if appState.blockWindowEnabled {
                DatePicker("From", selection: $windowStart,
                           displayedComponents: .hourAndMinute)
                DatePicker("Until", selection: $windowEnd,
                           displayedComponents: .hourAndMinute)
                if windowStartMinutes == windowEndMinutes {
                    Text("Start and end can't be the same time — that "
                         + "would be ambiguous. Pick an end time after "
                         + "the start (or earlier, for an overnight "
                         + "window).")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else if windowEndMinutes < windowStartMinutes {
                    Text("Overnight window: blocked from "
                         + "\(timeText(windowStartMinutes)) until "
                         + "\(timeText(windowEndMinutes)) the next "
                         + "morning.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("Shortening or moving the window while protection "
                     + "is on takes effect after a delay "
                     + "(\(SharedStore.relaxationDelayText)).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Apply window") { applyWindow() }
                    .disabled(windowStartMinutes == windowEndMinutes
                              || !windowTimesChanged)
            }
        }
    }

    private var windowStartMinutes: Int { minutes(of: windowStart) }
    private var windowEndMinutes: Int { minutes(of: windowEnd) }

    private var windowTimesChanged: Bool {
        windowStartMinutes != SharedStore.blockWindowStartMinutes
            || windowEndMinutes != SharedStore.blockWindowEndMinutes
    }

    private func minutes(of date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute],
                                                    from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private var emergencySection: some View {
        Section("Emergency pass") {
            if store.isPro {
                Stepper("Passes per day: \(SharedStore.emergencyDailyLimitCustom)",
                        value: emergencyLimitBinding, in: 1...5)
            } else {
                LabeledContent("Passes per day", value: "1")
                proRow(title: "Up to 5 passes a day",
                       subtitle: "Pro lets you set your own daily limit.")
            }

            Picker("Unlock task", selection: unlockMethodBinding) {
                ForEach(UnlockMethod.allCases) { method in
                    Text(method.title).tag(method)
                }
            }
            Text(SharedStore.unlockMethod.detail)
                .font(.caption)
                .foregroundStyle(.secondary)

            switch SharedStore.unlockMethod {
            case .wait:
                Stepper("Cooling-off: \(SharedStore.coolingSeconds) seconds",
                        value: coolingSecondsBinding, in: 5...60, step: 5)
            case .breathe:
                Stepper("Breaths: \(SharedStore.breathingCount)",
                        value: breathingCountBinding, in: 1...10)
            case .pushups:
                Stepper("Push-ups: \(SharedStore.pushupCount)",
                        value: pushupCountBinding, in: 1...100, step: 1)
            case .strict:
                Text("No pass, no exceptions — until the allowance resets "
                     + "or the block window ends. While strict mode and "
                     + "protection are on, apps also can't be deleted, "
                     + "so NoScroll can't be removed on impulse.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Completing the task in NoScroll earns 5 minutes. The shield screen sends you here to do it.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func proRow(title: String, subtitle: String) -> some View {
        Button {
            appState.showPaywall = true
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("PRO")
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Theme.accentSoft)
                    .clipShape(Capsule())
            }
        }
    }

    // MARK: - Bindings

    private var allowanceBinding: Binding<Int> {
        Binding(
            get: { useCustom ? -1 : appState.allowanceMinutes },
            set: { value in
                if value == -1 {
                    guard !useCustom else { return }
                    useCustom = true
                    customAllowance = appState.allowanceMinutes
                } else {
                    useCustom = false
                    // Re-picking the current value changes nothing:
                    // no save, no monitoring restart.
                    guard value != appState.allowanceMinutes else { return }
                    appState.setAllowance(value)
                    refreshTick += 1
                }
            }
        )
    }

    private var weekendEnabledBinding: Binding<Bool> {
        Binding(
            get: { SharedStore.useWeekendAllowance },
            set: {
                appState.setWeekendAllowanceEnabled($0)
                refreshTick += 1
            }
        )
    }

    private var weekendAllowanceBinding: Binding<Int> {
        Binding(
            get: { SharedStore.weekendAllowanceMinutes },
            set: { appState.setWeekendAllowance($0); refreshTick += 1 }
        )
    }

    private var windowEnabledBinding: Binding<Bool> {
        Binding(
            get: { appState.blockWindowEnabled },
            set: { appState.setBlockWindowEnabled($0); refreshTick += 1 }
        )
    }

    private var emergencyLimitBinding: Binding<Int> {
        Binding(
            get: { SharedStore.emergencyDailyLimitCustom },
            set: { appState.setEmergencyDailyLimit($0); refreshTick += 1 }
        )
    }

    private var unlockMethodBinding: Binding<UnlockMethod> {
        Binding(
            get: { SharedStore.unlockMethod },
            set: { appState.setUnlockMethod($0); refreshTick += 1 }
        )
    }

    private var coolingSecondsBinding: Binding<Int> {
        Binding(
            get: { SharedStore.coolingSeconds },
            set: { appState.setCoolingSeconds($0); refreshTick += 1 }
        )
    }

    private var breathingCountBinding: Binding<Int> {
        Binding(
            get: { SharedStore.breathingCount },
            set: { appState.setBreathingCount($0); refreshTick += 1 }
        )
    }

    private var pushupCountBinding: Binding<Int> {
        Binding(
            get: { SharedStore.pushupCount },
            set: { appState.setPushupCount($0); refreshTick += 1 }
        )
    }

    private func loadWindowDates() {
        let cal = Calendar.current
        let start = SharedStore.blockWindowStartMinutes
        let end = SharedStore.blockWindowEndMinutes
        windowStart = cal.date(bySettingHour: start / 60, minute: start % 60,
                               second: 0, of: Date()) ?? Date()
        windowEnd = cal.date(bySettingHour: end / 60, minute: end % 60,
                             second: 0, of: Date()) ?? Date()
    }

    /// Keep the allowance picker in sync with the live allowance —
    /// on appear and after a scene switch. A value that isn't one of
    /// the preset tags (including after switching to a scene with a
    /// custom allowance) shows as Custom with the right number.
    private func syncAllowanceState() {
        let current = appState.allowanceMinutes
        useCustom = ![0, 15, 30, 45, 60].contains(current)
        customAllowance = current
    }

    private func applyWindow() {
        guard windowStartMinutes != windowEndMinutes,
              windowTimesChanged else { return }
        appState.applyWindowTimes(startMinutes: windowStartMinutes,
                                  endMinutes: windowEndMinutes)
        refreshTick += 1
    }
}
