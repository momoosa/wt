//
//  WeekOverviewView.swift
//  Momentum
//
//  The user-facing weekly overview, built on the shared WeeklyPlan: a 7-day strip of
//  what's planned each day (today highlighted) plus a per-goal weekly readout that
//  reflects the count×period targets ("Mon · Wed · Fri — 3 days"). Reads the plan the
//  app writes to the App Group; regenerates on the fly if it's missing or stale.
//

import SwiftUI
import MomentumKit
#if canImport(WidgetKit)
import WidgetKit
#endif

struct WeekOverviewView: View {
    let goals: [Goal]
    @Environment(\.colorScheme) private var colorScheme
    @State private var plan: WeeklyPlan?

    private var activeGoals: [Goal] { goals.filter { $0.status == .active } }
    private var goalsByID: [String: Goal] {
        Dictionary(activeGoals.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private let calendar = Calendar.current

    /// Weekdays (1=Sun…7=Sat) ordered from the user's first weekday.
    private var orderedWeekdays: [Int] {
        (0..<7).map { ((calendar.firstWeekday - 1 + $0) % 7) + 1 }
    }

    private var todayWeekday: Int { calendar.component(.weekday, from: Date()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header
            weekStrip
            perGoalSection
        }
        .padding(.bottom, 20)
        .onAppear(perform: loadPlan)
    }

    // MARK: - Data

    private func loadPlan() {
        let store = WeeklyPlanStore()
        let currentWeekStart = WeeklyPlanner.weekStart(for: Date())
        if let stored = store.load(),
           calendar.isDate(stored.weekStart, inSameDayAs: currentWeekStart) {
            plan = stored
        } else {
            plan = WeeklyPlanner().generate(forWeekContaining: Date(), goals: activeGoals, existing: store.load())
        }
    }

    private func slots(_ weekday: Int) -> [PlannedSlot] {
        plan?.slots(forWeekday: weekday) ?? []
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("This week")
                .font(.title.bold())
            Text(weekRangeText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private var weekRangeText: String {
        guard let plan else { return "" }
        let end = calendar.date(byAdding: .day, value: 6, to: plan.weekStart) ?? plan.weekStart
        let start = plan.weekStart.formatted(.dateTime.month(.abbreviated).day())
        let endStr = end.formatted(.dateTime.month(.abbreviated).day())
        return "\(start) – \(endStr)"
    }

    // MARK: - Week Strip

    private var weekStrip: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel("THE WEEK")
            HStack(spacing: 6) {
                ForEach(orderedWeekdays, id: \.self) { weekday in
                    dayColumn(weekday)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func dayColumn(_ weekday: Int) -> some View {
        let daySlots = slots(weekday)
        let isToday = weekday == todayWeekday
        let symbols = calendar.veryShortStandaloneWeekdaySymbols

        return VStack(spacing: 6) {
            Text(symbols[weekday - 1])
                .font(.caption2.weight(.medium))
                .foregroundStyle(isToday ? .primary : .secondary)

            VStack(spacing: 3) {
                ForEach(Array(daySlots.prefix(4).enumerated()), id: \.offset) { _, slot in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(theme(for: slot).gradient(for: colorScheme))
                        .frame(height: 6)
                }
                if daySlots.count > 4 {
                    Text("+\(daySlots.count - 4)")
                        .font(.system(size: 7, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 40, alignment: .top)

            Text(daySlots.isEmpty ? "Rest" : "\(daySlots.count)")
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(
            isToday ? Color.primary.opacity(0.06) : .clear,
            in: RoundedRectangle(cornerRadius: 10)
        )
    }

    // MARK: - Per-goal weekly readout

    private var perGoalSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel("EACH GOAL")

            if activeGoals.isEmpty {
                Text("No goals yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)
            } else {
                VStack(spacing: 8) {
                    ForEach(activeGoals, id: \.id) { goal in
                        goalRow(goal)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func goalRow(_ goal: Goal) -> some View {
        let goalID = goal.id.uuidString
        let count = plan?.plannedWeekdays(forGoal: goalID).count ?? 0

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Circle()
                    .fill(goal.resolvedTheme.gradient(for: colorScheme))
                    .frame(width: 10, height: 10)

                Text(goal.title)
                    .font(.subheadline.weight(.semibold))

                Spacer(minLength: 8)

                Text("\(count) day\(count == 1 ? "" : "s")")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }

            // Tap a day to add or skip it for this goal this week.
            HStack(spacing: 5) {
                ForEach(orderedWeekdays, id: \.self) { weekday in
                    dayChip(goal: goal, weekday: weekday)
                }
            }
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private func dayChip(goal: Goal, weekday: Int) -> some View {
        let goalID = goal.id.uuidString
        let planned = isPlanned(goalID: goalID, weekday: weekday)
        let symbols = calendar.veryShortStandaloneWeekdaySymbols

        return Button {
            withAnimation(.snappy(duration: 0.18)) {
                toggle(goal: goal, weekday: weekday)
            }
            HapticFeedbackManager.trigger(.light)
        } label: {
            Text(symbols[weekday - 1])
                .font(.caption2.weight(.bold))
                .foregroundStyle(planned ? .white : .secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(
                    planned
                        ? AnyShapeStyle(goal.resolvedTheme.color(for: colorScheme))
                        : AnyShapeStyle(Color.primary.opacity(0.05)),
                    in: RoundedRectangle(cornerRadius: 8)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Editing

    private func isPlanned(goalID: String, weekday: Int) -> Bool {
        plan?.slots.contains { $0.goalID == goalID && $0.weekday == weekday && !$0.skippedThisWeek } ?? false
    }

    /// Add or skip a goal's day for this week. Edits are pins/skips the deterministic
    /// planner preserves on its next regeneration, so they stick.
    private func toggle(goal: Goal, weekday: Int) {
        guard var current = plan else { return }
        let goalID = goal.id.uuidString

        if let idx = current.slots.firstIndex(where: { $0.goalID == goalID && $0.weekday == weekday }) {
            var slot = current.slots[idx]
            if slot.skippedThisWeek {
                slot.skippedThisWeek = false   // re-enable
                slot.pinned = true
            } else {
                slot.skippedThisWeek = true    // skip this week
            }
            current.slots[idx] = slot
        } else {
            // Add a pinned slot on a day the goal isn't normally scheduled.
            let target = goal.unifiedTarget(for: weekday)
            let value = target > 0 ? target : goal.unifiedDailyTarget
            current.slots.append(
                PlannedSlot(
                    goalID: goalID,
                    weekday: weekday,
                    timeOfDay: goal.timesForWeekday(weekday).sorted().first,
                    targetValue: value,
                    pinned: true
                )
            )
        }

        current.generatedAt = Date()
        plan = current
        WeeklyPlanStore().save(current)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    // MARK: - Helpers

    private func theme(for slot: PlannedSlot) -> ThemePreset {
        goalsByID[slot.goalID]?.resolvedTheme ?? ThemeStore.defaultPreset
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption)
            .fontWeight(.bold)
            .tracking(1)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 20)
    }
}
