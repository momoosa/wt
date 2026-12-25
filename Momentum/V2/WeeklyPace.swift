//
//  WeeklyPace.swift
//  Momentum — v2 design
//
//  Weekly progress + "behind" rule (README §3.1, §3.4). No streaks.
//

import Foundation
import MomentumKit

struct WeeklyPace: Equatable {
    /// In the goal's native unit (seconds for time goals).
    var done: Double
    var target: Double
    var sessionsThisWeek: Int
    var unit: Goal.TargetUnit
    /// 0…1, how far through the week we are.
    var weekElapsed: Double

    var fraction: Double { target > 0 ? min(done / target, 1) : 0 }
    var percent: Int { Int((fraction * 100).rounded()) }
    var remaining: Double { max(target - done, 0) }

    /// Behind = below ~40 % of the expected pace, once the week has properly started.
    var isBehind: Bool {
        guard target > 0, weekElapsed > 0.2 else { return false }
        return done < target * weekElapsed * 0.4
    }

    /// "20 of 60 min"
    var summary: String {
        "\(Self.format(done, unit: unit, withUnit: false)) of \(Self.format(target, unit: unit))"
    }

    var remainingText: String { "\(Self.format(remaining, unit: unit)) left this week" }

    static func format(_ value: Double, unit: Goal.TargetUnit, withUnit: Bool = true) -> String {
        if unit.isTimeBased {
            let minutes = Int((value / 60).rounded())
            if minutes >= 120, minutes % 60 == 0, withUnit { return "\(minutes / 60) h" }
            return withUnit ? "\(minutes) min" : "\(minutes)"
        }
        let n = Int(value.rounded())
        return withUnit ? "\(n.formatted()) \(unit.label)" : n.formatted()
    }
}

extension Goal {
    /// Sums this calendar week's sessions. Week start follows the app's `weekStartDay` setting.
    func weeklyPace(now: Date = .now) -> WeeklyPace {
        var calendar = Calendar.current
        let start = UserDefaults.standard.integer(forKey: "weekStartDay")
        if (1...7).contains(start) { calendar.firstWeekday = start }

        let week = calendar.dateInterval(of: .weekOfYear, for: now)
            ?? DateInterval(start: calendar.startOfDay(for: now), duration: 7 * 86_400)

        let thisWeek = (goalSessions ?? []).filter { session in
            guard let dayStart = session.day?.startDate else { return false }
            return week.contains(dayStart)
        }

        let unit = targetUnit
        let done = thisWeek.reduce(0.0) { sum, session in
            sum + (unit.isTimeBased ? session.v2Elapsed(now: now) : session.currentValue)
        }
        let started = thisWeek.filter { $0.v2Elapsed(now: now) > 0 || $0.currentValue > 0 || $0.markedComplete }.count
        let elapsed = min(max(now.timeIntervalSince(week.start) / week.duration, 0), 1)

        // Rest days take their share off the week's target.
        let rest = RestDayStore.shared.restWeekdays(in: week, calendar: calendar).count
        return WeeklyPace(
            done: done,
            target: unifiedWeeklyTarget * Double(7 - rest) / 7,
            sessionsThisWeek: started,
            unit: unit,
            weekElapsed: elapsed
        )
    }
}

extension GoalSession {
    /// One-line reason for Today cards, strongest signal first.
    var v2Reason: String? {
        if let reasoning = plannedReasoning, !reasoning.isEmpty { return reasoning }
        return safeRecommendationReasons.first?.displayName
    }

    var v2ReasonChips: [String] {
        Array(safeRecommendationReasons.prefix(3).map(\.displayName))
    }

    /// Session length shown on cards ("20m").
    var v2LengthText: String? {
        if let planned = plannedDuration, planned > 0 { return "\(planned)m" }
        guard targetUnit.isTimeBased, unifiedTargetValue > 0 else { return nil }
        let remaining = max(unifiedTargetValue - v2Elapsed(now: .now), 0)
        return "\(max(Int((remaining / 60).rounded()), 1))m"
    }

    /// Rhythm-aware for goals saved through the v2 editor (a 3×/week goal is done
    /// for today after one full session, a counter after its last tick); otherwise
    /// the legacy daily target.
    var v2IsDone: Bool {
        if markedComplete { return true }
        if let byRhythm = goal?.isDoneToday() { return byRhythm }
        return hasMetDailyTarget
    }
}
