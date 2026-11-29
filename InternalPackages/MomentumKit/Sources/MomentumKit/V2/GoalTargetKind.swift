//
//  GoalTargetKind.swift
//  MomentumKit — v2
//
//  How progress is judged for each target kind (README §3.4) and the rules the
//  scenarios demand (§16): weekly quotas, ranges, daily either/or slots,
//  forgiving "most days", counters with spacing, opportunistic, critical fixed time.
//  No streaks anywhere.
//

import Foundation

public enum TargetKind: Codable, Hashable, Sendable {
    case minutesPerWeek(Int)
    case sessionsPerWeek(min: Int, stretch: Int)
    case daily(minutes: Int?)
    case mostDays(perWeek: Int, minutes: Int?)
    case countPerDay(Int, spacingMinutes: Int)
    case opportunistic
    case fixedTime(minuteOfDay: Int, critical: Bool)
}

/// Progress facts the evaluator needs. Build it from sessions; keep it dumb.
public struct TargetProgress: Sendable {
    /// Minutes logged this week.
    public var minutesThisWeek: Int
    /// Sessions this week (distinct logged sessions, any length).
    public var sessionsThisWeek: Int
    /// Weekday numbers (1 = Sunday) that have a completed session this week.
    public var daysDoneThisWeek: Set<Int>
    /// Done today (daily goals).
    public var doneToday: Bool
    /// Count logged today (counter goals).
    public var countToday: Int
    public var lastLogToday: Date?
    /// Days absorbed by a linked bigger goal this week (scenario 4).
    public var absorbedDays: Int

    public init(minutesThisWeek: Int = 0, sessionsThisWeek: Int = 0, daysDoneThisWeek: Set<Int> = [],
                doneToday: Bool = false, countToday: Int = 0, lastLogToday: Date? = nil, absorbedDays: Int = 0) {
        self.minutesThisWeek = minutesThisWeek
        self.sessionsThisWeek = sessionsThisWeek
        self.daysDoneThisWeek = daysDoneThisWeek
        self.doneToday = doneToday
        self.countToday = countToday
        self.lastLogToday = lastLogToday
        self.absorbedDays = absorbedDays
    }
}

public struct WeekClock: Sendable {
    /// 0…1 through the week.
    public var fractionElapsed: Double
    /// Whole days left after today.
    public var daysLeftAfterToday: Int
    public var now: Date
    public var dayHasEnded: Bool

    public init(fractionElapsed: Double, daysLeftAfterToday: Int, now: Date = .now, dayHasEnded: Bool = false) {
        self.fractionElapsed = fractionElapsed
        self.daysLeftAfterToday = daysLeftAfterToday
        self.now = now
        self.dayHasEnded = dayHasEnded
    }
}

public enum TargetEvaluator {

    /// Shows CATCH UP. Only ever true for quota-style kinds.
    public static func isBehind(_ kind: TargetKind, _ p: TargetProgress, _ clock: WeekClock) -> Bool {
        guard clock.fractionElapsed > 0.2 else { return false }
        switch kind {
        case .minutesPerWeek(let n):
            return Double(p.minutesThisWeek) < Double(n) * clock.fractionElapsed * 0.4
        case .sessionsPerWeek(let min, _):
            // Against the floor only; also behind once reaching it needs every remaining day.
            let needed = min - p.sessionsThisWeek
            if needed > 0 && needed >= clock.daysLeftAfterToday + 1 { return true }
            return Double(p.sessionsThisWeek) < Double(min) * clock.fractionElapsed * 0.4
        case .mostDays(let perWeek, _):
            let reachable = p.daysDoneThisWeek.count + p.absorbedDays + clock.daysLeftAfterToday + (p.doneToday ? 0 : 1)
            return reachable < perWeek
        case .daily, .countPerDay, .opportunistic, .fixedTime:
            return false
        }
    }

    /// A session above the floor of a range is an "extra" — gentle, never catch-up, never nudged.
    public static func isExtra(_ kind: TargetKind, _ p: TargetProgress) -> Bool {
        if case .sessionsPerWeek(let min, let stretch) = kind {
            return p.sessionsThisWeek >= min && p.sessionsThisWeek < stretch
        }
        return false
    }

    /// Whether the goal should still be offered at all this week / today.
    public static func isSatisfied(_ kind: TargetKind, _ p: TargetProgress) -> Bool {
        switch kind {
        case .minutesPerWeek(let n): return p.minutesThisWeek >= n
        case .sessionsPerWeek(_, let stretch): return p.sessionsThisWeek >= stretch
        case .daily: return p.doneToday
        case .mostDays(let perWeek, _): return p.doneToday || p.daysDoneThisWeek.count + p.absorbedDays >= perWeek
        case .countPerDay(let n, _): return p.countToday >= n
        case .opportunistic: return p.doneToday
        case .fixedTime: return p.doneToday
        }
    }

    /// "Missed" is only ever decided at the end of the day, and never for opportunistic goals.
    public static func isMissedToday(_ kind: TargetKind, _ p: TargetProgress, _ clock: WeekClock) -> Bool {
        guard clock.dayHasEnded else { return false }
        switch kind {
        case .daily, .fixedTime: return !p.doneToday && p.absorbedDays == 0
        case .countPerDay(let n, _): return p.countToday < n
        case .minutesPerWeek, .sessionsPerWeek, .mostDays, .opportunistic: return false
        }
    }

    /// Next prompt for counters: `spacing` after the last log, one at a time.
    public static func nextCounterPrompt(_ kind: TargetKind, _ p: TargetProgress) -> Date? {
        guard case .countPerDay(let n, let spacing) = kind, p.countToday < n else { return nil }
        guard let last = p.lastLogToday else { return nil } // first one comes from the moment
        return last.addingTimeInterval(TimeInterval(spacing * 60))
    }

    /// Ranking boost for fixed-time goals: rises from 30 min before; critical goals pin to the top.
    public static func fixedTimeUrgency(_ kind: TargetKind, now: Date, calendar: Calendar = .current) -> Double {
        guard case .fixedTime(let minute, let critical) = kind else { return 0 }
        let c = calendar.dateComponents([.hour, .minute], from: now)
        let nowMin = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let delta = nowMin - minute
        if delta < -30 { return 0 }
        if delta < 0 { return critical ? 0.8 : 0.5 }
        return critical ? 1.0 : 0.7
    }

    /// Short progress text for cards.
    public static func progressText(_ kind: TargetKind, _ p: TargetProgress) -> String {
        switch kind {
        case .minutesPerWeek(let n): return "\(p.minutesThisWeek) of \(n) min"
        case .sessionsPerWeek(let min, let stretch):
            return min == stretch ? "\(p.sessionsThisWeek) of \(min)" : "\(p.sessionsThisWeek) of \(min) · stretch \(stretch)"
        case .daily: return p.doneToday ? "Today ✓" : "\(p.daysDoneThisWeek.count) of 7 this week"
        case .mostDays(let perWeek, _): return "\(p.daysDoneThisWeek.count + p.absorbedDays) of \(perWeek) days"
        case .countPerDay(let n, _): return "\(p.countToday) of \(n)"
        case .opportunistic: return p.doneToday ? "Done today" : "When it fits"
        case .fixedTime(let minute, _): return p.doneToday ? "Done" : "Due \(MomentCondition.hhmm(minute))"
        }
    }
}

/// Scenario 4: a weekend clean of at least `minimumMinutes` covers one missed weekday clean.
public struct GoalAbsorption: Codable, Hashable, Sendable {
    public var smallGoalID: UUID
    public var bigGoalID: UUID
    public var absorbsMissedDays: Int
    public var minimumMinutes: Int

    public init(smallGoalID: UUID, bigGoalID: UUID, absorbsMissedDays: Int = 1, minimumMinutes: Int = 30) {
        self.smallGoalID = smallGoalID
        self.bigGoalID = bigGoalID
        self.absorbsMissedDays = absorbsMissedDays
        self.minimumMinutes = minimumMinutes
    }

    /// Days of the small goal covered, given the big goal's session lengths this week.
    public func absorbedDays(bigSessionMinutesThisWeek: [Int], missedSmallDays: Int) -> Int {
        let qualifying = bigSessionMinutesThisWeek.filter { $0 >= minimumMinutes }.count
        return min(qualifying * absorbsMissedDays, missedSmallDays)
    }
}
