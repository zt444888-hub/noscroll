import SwiftUI

/// The unlock task the user must complete to earn a 5-minute emergency
/// pass. The method and its parameters are chosen by the user in Rules.
/// The shield screen cannot run this UI, so it always happens in-app.
struct UnlockTaskView: View {
    @Environment(\.dismiss) private var dismiss
    var onConfirm: () -> Void

    var body: some View {
        Group {
            switch SharedStore.unlockMethod {
            case .wait:
                WaitTaskView(onConfirm: confirm, onCancel: { dismiss() })
            case .breathe:
                BreatheTaskView(onConfirm: confirm, onCancel: { dismiss() })
            case .pushups:
                PushupsTaskView(onConfirm: confirm, onCancel: { dismiss() })
            case .strict:
                StrictInfoView(onCancel: { dismiss() })
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }

    private func confirm() {
        onConfirm()
        dismiss()
    }
}

private struct TaskScaffold<Content: View>: View {
    let icon: String
    let title: String
    let message: String
    @ViewBuilder var content: Content
    var onCancel: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundStyle(Theme.accent)
            Text(title)
                .font(.title2.bold())
            Text(message)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            content
            Button("Never mind", role: .cancel) { onCancel() }
        }
    }
}

/// Cooling-off countdown (user-set 5-60 seconds).
private struct WaitTaskView: View {
    var onConfirm: () -> Void
    var onCancel: () -> Void
    @State private var secondsLeft = SharedStore.coolingSeconds
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        TaskScaffold(
            icon: "hourglass",
            title: "Take a breath",
            message: secondsLeft > 0
                ? "Wait \(secondsLeft)s. Still want those 5 minutes?"
                : "OK. 5 minutes, then the shield comes back.",
            onCancel: onCancel
        ) {
            Button("Use emergency pass") { onConfirm() }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
                .disabled(secondsLeft > 0)
        }
        .onReceive(timer) { _ in
            if secondsLeft > 0 { secondsLeft -= 1 }
        }
    }
}

/// Guided breathing: follow the circle, in for 4s, out for 4s.
private struct BreatheTaskView: View {
    var onConfirm: () -> Void
    var onCancel: () -> Void
    @State private var breathsDone = 0
    @State private var expanded = false
    @State private var phaseText = "Breathe in"
    private var target: Int { SharedStore.breathingCount }

    var body: some View {
        TaskScaffold(
            icon: "wind",
            title: "Breathe with the circle",
            message: breathsDone >= target
                ? "Done. 5 minutes, then the shield comes back."
                : "\(phaseText) — breath \(min(breathsDone + 1, target)) of \(target)",
            onCancel: onCancel
        ) {
            Circle()
                .fill(Theme.accentSoft)
                .overlay(Circle().stroke(Theme.accent, lineWidth: 2))
                .frame(width: 140, height: 140)
                .scaleEffect(expanded ? 1.25 : 0.8)
            Button("Use emergency pass") { onConfirm() }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
                .disabled(breathsDone < target)
        }
        .task { await runBreathing() }
    }

    private func runBreathing() async {
        while breathsDone < target {
            phaseText = "Breathe in"
            withAnimation(.easeInOut(duration: 4)) { expanded = true }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if Task.isCancelled { return }
            phaseText = "Breathe out"
            withAnimation(.easeInOut(duration: 4)) { expanded = false }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if Task.isCancelled { return }
            breathsDone += 1
        }
    }
}

/// Push-ups counted by tapping. No motion sensors, no permissions —
/// honor system: be honest with yourself.
private struct PushupsTaskView: View {
    var onConfirm: () -> Void
    var onCancel: () -> Void
    @State private var count = 0
    private var target: Int { SharedStore.pushupCount }

    var body: some View {
        TaskScaffold(
            icon: "figure.strengthtraining.traditional",
            title: "Earn it: \(target) push-ups",
            message: count >= target
                ? "Done. 5 minutes, then the shield comes back."
                : "Tap after each push-up. Honor system — nobody is watching, be honest with yourself.",
            onCancel: onCancel
        ) {
            Text("\(count) / \(target)")
                .font(.system(size: 44, weight: .bold, design: .rounded))
            Button(count >= target ? "Use emergency pass" : "I did one") {
                if count >= target {
                    onConfirm()
                } else {
                    count += 1
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
        }
    }
}

/// Strict mode: there is no task and no pass.
private struct StrictInfoView: View {
    var onCancel: () -> Void

    var body: some View {
        TaskScaffold(
            icon: "lock.fill",
            title: "Strict mode is on",
            message: "You chose no emergency passes. Blocked apps stay blocked until the daily allowance resets or the block window ends. You can change this in Rules.",
            onCancel: onCancel
        ) {
            EmptyView()
        }
    }
}
