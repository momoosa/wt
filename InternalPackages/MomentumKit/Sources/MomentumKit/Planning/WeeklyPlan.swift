//
//  WeeklyPlan.swift
//  MomentumKit
//
//  A lightweight, Codable weekly plan snapshot: which goals happen on which days,
//  roughly when, and how much. It is a *derived skeleton* (persisted as JSON in the
//  App Group so the app and widget can both read it), not a SwiftData model. The
//  day-of planner refines today's slice with real-time signals; weekly totals stay
//  derived. User edits (pin / skip) live on the slots so regeneration can preserve them.
//

import Foundation

// MARK: - Planned slot

/// One goal occurrence on one weekday of the week.
public struct PlannedSlot: Codable, Equatable, Identifiable, Sendable {
    /// Stable within a week: "\(goalID)#\(weekday)".
    public var id: String
    public var goalID: String
    public var weekday: Int              // 1 = Sunday … 7 = Saturday
    public var timeOfDayRaw: String?     // TimeOfDay rawValue; nil = anytime
    public var targetValue: Double       // that day's target in the goal's native unit
    public var priority: Int             // 1 (high) … 5, relative within the day
    public var reason: String?           // short "why this day" (optional)

    /// User placed or kept this slot — regeneration must not move or drop it.
    public var pinned: Bool
    /// User skipped this occurrence for the current week only.
    public var skippedThisWeek: Bool

    public var timeOfDay: TimeOfDay? {
        get { timeOfDayRaw.flatMap { TimeOfDay(rawValue: $0) } }
        set { timeOfDayRaw = newValue?.rawValue }
    }

    public init(
        goalID: String,
        weekday: Int,
        timeOfDay: TimeOfDay?,
        targetValue: Double,
        priority: Int = 3,
        reason: String? = nil,
        pinned: Bool = false,
        skippedThisWeek: Bool = false
    ) {
        self.id = "\(goalID)#\(weekday)"
        self.goalID = goalID
        self.weekday = weekday
        self.timeOfDayRaw = timeOfDay?.rawValue
        self.targetValue = targetValue
        self.priority = priority
        self.reason = reason
        self.pinned = pinned
        self.skippedThisWeek = skippedThisWeek
    }
}

// MARK: - Weekly plan

public struct WeeklyPlan: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    /// Start-of-day of the week's first day (honours `Calendar.firstWeekday`).
    public var weekStart: Date
    public var generatedAt: Date
    public var slots: [PlannedSlot]

    public init(
        version: Int = WeeklyPlan.currentVersion,
        weekStart: Date,
        generatedAt: Date = Date(),
        slots: [PlannedSlot]
    ) {
        self.version = version
        self.weekStart = weekStart
        self.generatedAt = generatedAt
        self.slots = slots
    }

    // MARK: Queries

    /// Active (non-skipped) slots for a weekday, ordered by priority then time of day.
    public func slots(forWeekday weekday: Int) -> [PlannedSlot] {
        slots
            .filter { $0.weekday == weekday && !$0.skippedThisWeek }
            .sorted {
                if $0.priority != $1.priority { return $0.priority < $1.priority }
                return ($0.timeOfDayRaw ?? "~") < ($1.timeOfDayRaw ?? "~")
            }
    }

    /// All slots (including skipped) for a goal across the week.
    public func slots(forGoal goalID: String) -> [PlannedSlot] {
        slots.filter { $0.goalID == goalID }
    }

    /// Weekdays this goal is planned on (non-skipped), ascending.
    public func plannedWeekdays(forGoal goalID: String) -> [Int] {
        slots
            .filter { $0.goalID == goalID && !$0.skippedThisWeek }
            .map(\.weekday)
            .sorted()
    }

    /// The calendar date for a weekday within this plan's week.
    public func date(forWeekday weekday: Int, calendar: Calendar = .current) -> Date {
        let firstWeekday = calendar.firstWeekday
        // Offset of `weekday` from the week's first day (0…6).
        let offset = (weekday - firstWeekday + 7) % 7
        return calendar.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
    }
}
