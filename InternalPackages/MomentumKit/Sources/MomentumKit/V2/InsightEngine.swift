//
//  InsightEngine.swift
//  MomentumKit — v2
//
//  "Momentum noticed" (README §6.12): an observation, one suggested change,
//  and the chart that justifies it. Observations only — never medical advice.
//

import Foundation

public enum DayPart: String, CaseIterable, Codable, Sendable {
    case morning, afternoon, evening

    public var displayName: String { rawValue.capitalized }

    public static func of(_ date: Date, calendar: Calendar = .current) -> DayPart {
        switch calendar.component(.hour, from: date) {
        case ..<12: .morning
        case 12..<17: .afternoon
        default: .evening
        }
    }
}

public struct SessionSample: Sendable {
    public var start: Date
    public var minutes: Double
    public var completed: Bool

    public init(start: Date, minutes: Double, completed: Bool) {
        self.start = start
        self.minutes = minutes
        self.completed = completed
    }
}

public struct Insight: Equatable, Sendable {
    public enum Change: Equatable, Sendable {
        case moveToDayPart(DayPart)
        case lowerTarget(toMinutes: Int)
        /// The per-day amount (daily / most-days goals), in minutes.
        case setDailyAmount(toMinutes: Int)
        case pauseNudges
        /// Skipped a lot: offers changing when it fits, ticking over, or resting it.
        case rethinkSkipped
    }

    public var good: String
    public var weak: String?
    public var question: String
    public var actionTitle: String
    public var change: Change
    /// Completion rate by day part, 0…1, for the bar chart.
    public var completionByPart: [DayPart: Double]
}

public enum InsightEngine {

    /// Completion rate per day part. Parts with fewer than 2 samples are omitted.
    public static func completionByPart(_ samples: [SessionSample], calendar: Calendar = .current) -> [DayPart: Double] {
        var result: [DayPart: Double] = [:]
        for part in DayPart.allCases {
            let s = samples.filter { DayPart.of($0.start, calendar: calendar) == part }
            guard s.count >= 2 else { continue }
            result[part] = Double(s.filter(\.completed).count) / Double(s.count)
        }
        return result
    }

    /// Time-of-day skew: best part ≥ 70 % and at least 35 points above the worst.
    public static func timeOfDayInsight(goalTitle: String, samples: [SessionSample], calendar: Calendar = .current) -> Insight? {
        let rates = completionByPart(samples, calendar: calendar)
        guard rates.count >= 2,
              let best = rates.max(by: { $0.value < $1.value }),
              let worst = rates.min(by: { $0.value < $1.value }),
              best.value >= 0.7, best.value - worst.value >= 0.35 else { return nil }
        return Insight(
            good: "You finish \(pct(best.value)) of \(goalTitle) sessions in the \(best.key.rawValue)",
            weak: "only \(pct(worst.value)) in the \(worst.key.rawValue).",
            question: "Make the \(best.key.rawValue) its main moment?",
            actionTitle: "Move to \(best.key.displayName)",
            change: .moveToDayPart(best.key),
            completionByPart: rates
        )
    }

    /// Repeatedly ignored nudges for a goal (from the notification back-off).
    public static func ignoredNudgesInsight(goalTitle: String, backedOff: Bool) -> Insight? {
        guard backedOff else { return nil }
        return Insight(
            good: "Momentum paused nudges for \(goalTitle)",
            weak: "the last 3 went unanswered.",
            question: "Keep them paused, or pick a better moment?",
            actionTitle: "Keep paused",
            change: .pauseNudges,
            completionByPart: [:]
        )
    }

    /// Target consistently out of reach: under 50 % for 3 weeks → suggest lowering.
    public static func targetInsight(goalTitle: String, weeklyMinutes: [Int], targetMinutes: Int) -> Insight? {
        guard targetMinutes > 0, weeklyMinutes.count >= 3 else { return nil }
        let last3 = weeklyMinutes.suffix(3)
        guard last3.allSatisfy({ Double($0) < Double(targetMinutes) * 0.5 }) else { return nil }
        let avg = last3.reduce(0, +) / last3.count
        let newTarget = ReviewAdjustment.lower.apply(toMinutes: max(avg, Int(Double(targetMinutes) * 0.6)))
        return Insight(
            good: "You've kept \(goalTitle) going",
            weak: "but under half the target for 3 weeks.",
            question: "Try \(newTarget) minutes a week for a while?",
            actionTitle: "Set \(newTarget) min",
            change: .lowerTarget(toMinutes: newTarget),
            completionByPart: [:]
        )
    }

    /// Done, but in less than the amount, more than once: the amount is likely just more than
    /// the goal takes (a routine finished in 7 minutes of 10). `markedShortMinutes`: minutes on
    /// each recent day the goal was marked done by hand short of `amount`. Uses the median so
    /// one quick day doesn't pull it down. `routineMinutes`: the routine's timed length, when
    /// every step has one; named when it agrees with the usual time.
    public static func shorterAmountInsight(goalTitle: String, amount: Int, markedShortMinutes: [Double],
                                            routineMinutes: Int?, minimumDays: Int = 4) -> Insight? {
        let days = markedShortMinutes.filter { $0 >= 1 && $0 < Double(amount) }.sorted()
        guard amount > 1, days.count >= minimumDays else { return nil }
        let mid = days.count / 2
        let median = days.count % 2 == 0 ? (days[mid - 1] + days[mid]) / 2 : days[mid]
        let usual = max(1, Int(median.rounded()))
        // Close enough to the amount already: not worth a change.
        guard usual < amount, Double(usual) <= Double(amount) * 0.9 else { return nil }
        let n = days.count
        if let r = routineMinutes, r < amount, abs(r - usual) <= 2 {
            return Insight(
                good: "Your \(goalTitle) routine is \(r) min of steps",
                weak: nil,
                question: "You've marked it done in about \(usual) min on \(n) days. Make the daily amount \(r) min instead of \(amount)?",
                actionTitle: "Set \(r) min",
                change: .setDailyAmount(toMinutes: r),
                completionByPart: [:]
            )
        }
        return Insight(
            good: "\(goalTitle) usually takes you about \(usual) min",
            weak: nil,
            question: "You've marked it done short of \(amount) min on \(n) days. Make the daily amount \(usual) min?",
            actionTitle: "Set \(usual) min",
            change: .setDailyAmount(toMinutes: usual),
            completionByPart: [:]
        )
    }

    /// Skipped on 4+ of the recent days it was planned (and at least 40% of them). `planned`
    /// counts the recent days it had a session, today left out; `skipped` those skipped.
    public static func skippedInsight(goalTitle: String, skipped: Int, planned: Int, minimumSkips: Int = 4) -> Insight? {
        guard skipped >= minimumSkips, planned > 0, Double(skipped) >= Double(planned) * 0.4 else { return nil }
        return Insight(
            good: "",
            weak: "\(goalTitle) was skipped on \(skipped) of the last \(planned) days",
            question: "Maybe it doesn't fit as it is. Change when it comes up, keep it ticking over, or rest it for now?",
            actionTitle: "Choose…",
            change: .rethinkSkipped,
            completionByPart: [:]
        )
    }

    /// The other way round: a daily amount you keep going well past. `dayMinutes` is the time
    /// logged on each recent day it was done (today left out, it isn't over). Suggests the
    /// usual time, on the nearest 5 min (nearest minute under 10), when most days run 20%+ over.
    public static func longerAmountInsight(goalTitle: String, amount: Int, dayMinutes: [Double],
                                           minimumDays: Int = 5) -> Insight? {
        let days = dayMinutes.filter { $0 >= 1 }.sorted()
        guard amount >= 1, days.count >= minimumDays else { return nil }
        let over = days.filter { $0 >= Double(amount) * 1.2 }
        // Most days, not a few long ones.
        guard over.count >= minimumDays, Double(over.count) >= Double(days.count) * 0.6 else { return nil }
        let mid = days.count / 2
        let median = days.count % 2 == 0 ? (days[mid - 1] + days[mid]) / 2 : days[mid]
        guard median >= Double(amount) * 1.2 else { return nil }
        let step = median < 10 ? 1.0 : 5.0
        let suggested = Int((median / step).rounded(.down) * step)
        guard suggested > amount else { return nil }
        let usual = Int(median.rounded())
        return Insight(
            good: "\(goalTitle) usually runs to about \(usual) min",
            weak: nil,
            question: "You've gone well past \(amount) min on \(over.count) of the last \(days.count) days you did it. Make the daily amount \(suggested) min?",
            actionTitle: "Set \(suggested) min",
            change: .setDailyAmount(toMinutes: suggested),
            completionByPart: [:]
        )
    }

    private static func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
}
