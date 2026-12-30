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
                    if !store.isPro {
                        Text("Free plan: up to 3 apps. Pro removes the limit.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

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
                        }
                    }
                    Text("After the allowance, blocked apps stay shielded until tomorrow.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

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
                        Text("No pass, no exceptions — until the allowance resets or the block window ends.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text("Completing the task in NoScroll earns 5 minutes. The shield screen sends you here to do it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Rules")
            .familyActivityPicker(isPresented: $showPicker, selection: $draftSelection)
            .onChange(of: showPicker) { _, isPresented in
                if !isPresented {
                    appState.saveSelection(draftSelection, isPro: store.isPro)
                }
            }
            .onAppear(perform: loadWindowDates)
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
                }
            }
        )
    }

    private var windowEnabledBinding: Binding<Bool> {
        Binding(
            get: { appState.blockWindowEnabled },
            set: { value in
                appState.blockWindowEnabled = value
                SharedStore.blockWindowEnabled = value
                if appState.blockingEnabled {
                    ActivityScheduler.restartMonitoring()
                }
            }
        )
    }

    private var emergencyLimitBinding: Binding<Int> {
        Binding(
            get: { SharedStore.emergencyDailyLimitCustom },
            set: { SharedStore.emergencyDailyLimitCustom = $0; refreshTick += 1 }
        )
    }

    private var unlockMethodBinding: Binding<UnlockMethod> {
        Binding(
            get: { SharedStore.unlockMethod },
            set: { SharedStore.unlockMethod = $0; refreshTick += 1 }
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
        SharedStore.blockWindowStartMinutes = (s.hour ?? 9) * 60 + (s.minute ?? 0)
        SharedStore.blockWindowEndMinutes = (e.hour ?? 18) * 60 + (e.minute ?? 0)
        if appState.blockingEnabled {
            ActivityScheduler.restartMonitoring()
        }
    }
}
