import SwiftUI

/// Proof it works: daily blocks + protected days.
/// Free plan shows the last 7 days; Pro shows the retained
/// history (protected days are kept for up to 400 days, daily
/// block counts for up to 120 days — not literally forever).
struct HistoryView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var store: StoreManager

    private var rows: [SharedStore.DayHistory] {
        store.isPro ? SharedStore.fullHistory()
                    : SharedStore.recentHistory(days: 7)
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    summaryCard(title: "Current streak",
                                value: "\(SharedStore.effectiveStreakCount) days",
                                icon: "flame.fill")
                    summaryCard(title: "Best streak",
                                value: "\(SharedStore.bestStreak) days",
                                icon: "trophy.fill")
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section(store.isPro ? "Extended history (up to 400 days)"
                    : "Last 7 days") {
                if rows.isEmpty {
                    Text("No history yet. Turn protection on and your "
                         + "first day will appear here.")
                        .foregroundStyle(.secondary)
                }
                ForEach(rows) { row in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.date.formatted(
                                .dateTime.weekday(.abbreviated)
                                    .month(.abbreviated).day()))
                                .font(.subheadline.bold())
                            Text(row.wasProtected
                                 ? "Protection was on"
                                 : "Protection was off")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if row.blocks > 0 {
                            Label("\(row.blocks) blocks",
                                  systemImage: "hand.raised.fill")
                                .font(.subheadline)
                                .foregroundStyle(Theme.accent)
                        } else {
                            Text("No blocks")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if !store.isPro {
                Section {
                    Button {
                        appState.showPaywall = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("See your extended history")
                                    .foregroundStyle(.primary)
                                Text("Pro shows up to 400 days of history, not just the last 7.")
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
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("History")
        .onAppear { appState.refresh() }
    }

    private func summaryCard(title: String, value: String,
                             icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(Theme.accent)
            Text(value)
                .font(.headline)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
