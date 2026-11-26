//
//  WeeklyPlanner.swift
//  MomentumKit
//
//  Deterministic, offline generator for a `WeeklyPlan`. It reads durable goal
//  definitions (schedule + relevance + per-day target) and lays out one slot per
//  eligible weekday, preserving any user pin/skip overrides from a prior plan so the
//  weekly rhythm stays stable. No LLM — the day-of layer refines today's slice.
//

import Foundation

public struct WeeklyPlanner {

    public init() {}

    /// Build (or rebuild) the plan for the week containing `date`.
    /// - Parameter existing: the current stored plan; its pin/skip overrides for the
    ///   same week are carried into the new plan so regeneration never reshuffles what
    ///   the user has already arranged.
    public func generate(
        forWeekContaining date: Date,
        goals: [Goal],
        calendar: Calendar = .current,
        existing: WeeklyPlan? = nil
    ) -> WeeklyPlan {
        let weekStart = Self.weekStart(for: date, calendar: calendar)

        // Carry over user overrides only when the existing plan is for the same week.
        var overrides: [String: PlannedSlot] = [:]
        if let existing, calendar.isDate(existing.weekStart, inSameDayAs: weekStart) {
            overrides = Dictionary(existing.slots.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        }

        var slots: [PlannedSlot] = []

        for goal in goals where goal.status == .active {
            let goalID = goal.id.uuidString
            let eligible = eligibleWeekdays(for: goal)

            for weekday in eligible {
                let target = goal.unifiedTarget(for: weekday)
                guard target > 0 else { continue }

                let prior = overrides["\(goalID)#\(weekday)"]
                let timeOfDay = goal.timesForWeekday(weekday).sorted().first

                slots.append(
                    PlannedSlot(
                        goalID: goalID,
                        weekday: weekday,
                        timeOfDay: timeOfDay,
                        targetValue: target,
                        priority: priority(for: goal),
                        reason: nil,
                        pinned: prior?.pinned ?? false,
                        skippedThisWeek: prior?.skippedThisWeek ?? false
                    )
                )
            }

            // Keep pinned slots the user moved onto a day that isn't in the schedule.
            for slot in overrides.values
            where slot.goalID == goalID && slot.pinned && !eligible.contains(slot.weekday) {
                if !slots.contains(where: { $0.id == slot.id }) {
                    slots.append(slot)
                }
            }
        }

        return WeeklyPlan(weekStart: weekStart, generatedAt: date, slots: slots)
    }

    // MARK: - Placement rules

    /// The weekdays a goal is eligible on: its scheduled days (all seven if it has no
    /// schedule), minus any day its relevance rule marks `.never`.
    private func eligibleWeekdays(for goal: Goal) -> [Int] {
        let scheduled = goal.hasSchedule ? goal.scheduledWeekdays : Array(1...7)
        guard goal.hasRelevanceRule else { return scheduled }
        return scheduled.filter { goal.dayAvailability(for: $0) != .never }
    }

    /// v1: neutral priority. A later pass can rank behind-schedule goals higher.
    private func priority(for goal: Goal) -> Int { 3 }

    // MARK: - Week math

    /// Start-of-day of the first day of the week containing `date`, honouring the
    /// user's `Calendar.firstWeekday`.
    public static func weekStart(for date: Date, calendar: Calendar = .current) -> Date {
        let startOfDay = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: startOfDay)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        return calendar.date(byAdding: .day, value: -offset, to: startOfDay) ?? startOfDay
    }
}
