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
        case pauseNudges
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

    private static func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
}
