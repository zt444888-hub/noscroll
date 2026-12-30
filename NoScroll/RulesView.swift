import FamilyControls
import SwiftUI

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
        NavigationStack {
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
                    appState.saveSelection(draftSelection, isPro: store.isPro)
                    refreshTick += 1
                }
            }
            .onAppear {
                loadWindowDates()
                appState.refresh()
                refreshTick += 1
            }
            .alert("Scheduled change",
                   isPresented: Binding(
                    get: { appState.relaxationNotice != nil },
                    set: { if !$0 { appState.relaxationNotice = nil } }
                   )) {
                Button("Got it", role: .cancel) {
                    appState.relaxationNotice = nil
                }
            } message: {
                Text(appState.relaxationNotice ?? "")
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
        return "\(max(5, scene.allowanceMinutes)) min/day\(window)"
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
                    Text("\(appState.selection.applicationTokens.count) apps")
                        .foregroundStyle(.secondary)
                }
            }
            Text("A blocked app won't open at all — including its "
                 + "built-in messages/DMs. Keep separate chat apps "
                 + "unblocked so conversations always get through.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !store.isPro {
                Text("Free plan: up to 3 apps. Pro removes the limit.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var allowanceSection: some View {
        Section("Daily allowance") {
            Picker("Allowance", selection: allowanceBinding) {
                ForEach([15, 30, 45, 60], id: \.self) { minutes in
                    Text("\(minutes) minutes").tag(minutes)
                }
                Text("Custom").tag(-1)
            }
            if useCustom {
                Stepper("Custom: \(customAllowance) minutes",
                        value: $customAllowance, in: 5...480, step: 5)
                Button("Apply custom allowance") {
                    appState.setAllowance(customAllowance)
                    refreshTick += 1
                }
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
                if SharedStore.useWeekendAllowance {
                    Stepper("Weekend: \(SharedStore.weekendAllowanceMinutes) minutes",
                            value: weekendAllowanceBinding,
                            in: 5...480, step: 5)
                    Text("Applies Saturday and Sunday. Raising it is "
                         + "delayed like other relaxations.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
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
                Button("Apply window") { applyWindow() }
            }
        }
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
                    useCustom = true
                    customAllowance = appState.allowanceMinutes
                } else {
                    useCustom = false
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
                SharedStore.useWeekendAllowance = $0
                SharedStore.logChange($0 ? "Weekend allowance on"
                                         : "Weekend allowance off")
                ActivityScheduler.restartMonitoring()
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
            set: { SharedStore.coolingSeconds = $0; refreshTick += 1 }
        )
    }

    private var breathingCountBinding: Binding<Int> {
        Binding(
            get: { SharedStore.breathingCount },
            set: { SharedStore.breathingCount = $0; refreshTick += 1 }
        )
    }

    private var pushupCountBinding: Binding<Int> {
        Binding(
            get: { SharedStore.pushupCount },
            set: { SharedStore.pushupCount = $0; refreshTick += 1 }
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

    private func applyWindow() {
        let cal = Calendar.current
        let s = cal.dateComponents([.hour, .minute], from: windowStart)
        let e = cal.dateComponents([.hour, .minute], from: windowEnd)
        appState.applyWindowTimes(
            startMinutes: (s.hour ?? 9) * 60 + (s.minute ?? 0),
            endMinutes: (e.hour ?? 18) * 60 + (e.minute ?? 0))
        refreshTick += 1
    }
}
