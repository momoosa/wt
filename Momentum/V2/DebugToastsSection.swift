//
//  DebugToastsSection.swift
//  Momentum — v2 design
//
//  Debug builds only: a button for every toast, to check how each one looks.
//  Completion toasts live in Today's planner bar, so each button switches to
//  Today first and shows the toast once the tab is on screen.
//

#if DEBUG
import SwiftUI
import MomentumKit

struct DebugToastsSection: View {
    let goals: [Goal]
    var onShowToday: () -> Void

    private var goal: Goal? { goals.first { $0.status == .active } }
    private var theme: GlowTheme { goal?.glowTheme ?? .meditate }
    private var title: String { goal?.title ?? "Meditation" }

    private struct Sample: Identifiable {
        let id: String
        let symbol: String
        let make: () -> IslandToast?
    }

    private var samples: [Sample] {
        let id = goal?.id
        return [
            Sample(id: "Done for today", symbol: "checkmark.circle") {
                IslandToast(kind: .done, eyebrow: "Done for today", line: title, sub: "10 min · nice and steady",
                            theme: theme, goalID: id, actions: [.undo], showsMood: true)
            },
            Sample(id: "Weekly target hit", symbol: "calendar.badge.checkmark") {
                IslandToast(kind: .weekly, eyebrow: "Weekly target hit", line: title, sub: "5 of 5 this week",
                            theme: theme, goalID: id)
            },
            Sample(id: "Extra session", symbol: "plus.circle") {
                IslandToast(kind: .extra, eyebrow: "A bit extra", line: title, sub: "15 min above today's amount",
                            theme: theme, goalID: id)
            },
            Sample(id: "Count (3 of 5)", symbol: "number.circle") {
                IslandToast(kind: .count(done: 3, total: 5), eyebrow: "3 of 5", line: title, sub: "Two to go",
                            theme: theme, goalID: id, actions: [.undo])
            },
            Sample(id: "Important goal ticked", symbol: "exclamationmark.circle") {
                IslandToast(kind: .critical, eyebrow: "Done on time", line: title, sub: "The one that mattered today",
                            theme: theme, goalID: id)
            },
            Sample(id: "Target reached, timer running", symbol: "timer") {
                IslandToast(kind: .target, eyebrow: "Target reached", line: title, sub: "Still timing",
                            theme: theme, goalID: id, actions: [.keepGoing, .stop], duration: 8)
            },
            Sample(id: "Apps locked again", symbol: "lock") {
                IslandToast(kind: .relock, eyebrow: "Instagram, YouTube", line: "Locked again",
                            sub: "Unlocks with your next session", theme: theme)
            },
            Sample(id: "Several goals done", symbol: "square.stack") {
                let themes = Array(GlowTheme.allCases.prefix(3))
                return IslandToast(kind: .summary(themes), eyebrow: "3 goals done",
                                   line: "Reading, 6K Steps and \(title)", sub: "Done for today", theme: themes[0])
            },
            Sample(id: "Day done", symbol: "sparkles") {
                IslandToast(kind: .dayDone(late: false), eyebrow: "All done for today", line: "Everything's done",
                            sub: "Enjoy the rest of your day", theme: theme, chips: dayChips)
            },
            Sample(id: "Day done (late)", symbol: "moon.stars") {
                IslandToast(kind: .dayDone(late: true), eyebrow: "All done, just in time", line: "Everything's done",
                            sub: "Time to wind down", theme: theme, chips: dayChips)
            },
        ]
    }

    private var dayChips: [IslandToast.DoneChip] {
        let real = goals.filter { $0.status == .active }.prefix(4)
            .map { IslandToast.DoneChip(title: $0.title, theme: $0.glowTheme) }
        return real.isEmpty ? [IslandToast.DoneChip(title: title, theme: theme)] : Array(real)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GlowSectionLabel(text: "Debug · toasts")
            Text("Each one switches to Today, where completion toasts appear.")
                .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
            ForEach(samples) { sample in
                button(sample.id, sample.symbol) {
                    guard let toast = sample.make() else { return }
                    CompletionIsland.shared.dismiss()
                    CompletionIsland.shared.show(toast)
                }
            }
            button("Plain text toast", "text.bubble") {
                NotificationCenter.default.post(name: NSNotification.Name("ShowToast"), object: "New moment: Wind down")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard()
    }

    private func button(_ label: String, _ symbol: String, show: @escaping () -> Void) -> some View {
        Button {
            onShowToday()
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                show()
            }
        } label: {
            Label(label, systemImage: symbol)
                .font(Glow.body(14, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
