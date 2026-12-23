//
//  LearnedPatterns.swift
//  Momentum — v2 design
//
//  What Momentum learns from what you actually do: the time you usually start a goal, and
//  the place you're usually at. Both nudge Today's order and show as the card's reason.
//

import Foundation
import MomentumKit

/// The time of day a goal usually gets started, from the last four weeks.
struct UsualTime: Equatable {
    /// Minutes after midnight, on the nearest five.
    var minute: Int
    /// Days it started near that time, and days with any start.
    var days: Int
    var of: Int

    static let lookback = 28
    /// "Around 07:30" means within this many minutes either side.
    static let spread = 45

    /// nil until there's a habit: 3+ days near the same time, at least half of the days it was done.
    /// Weekdays and weekends are learned apart when each has enough days.
    static func learn(from starts: [Date], now: Date, calendar: Calendar = .current) -> UsualTime? {
        let today = calendar.startOfDay(for: now)
        guard let from = calendar.date(byAdding: .day, value: -lookback, to: today) else { return nil }
        // The first start of each day before today: a long session's restarts aren't habits.
        var firstByDay: [Date: Date] = [:]
        for start in starts where start >= from && start < today {
            let day = calendar.startOfDay(for: start)
            if firstByDay[day].map({ start < $0 }) ?? true { firstByDay[day] = start }
        }
        let weekend = calendar.isDateInWeekend(now)
        let sameKind = firstByDay.filter { calendar.isDateInWeekend($0.key) == weekend }.map(\.value)
        return fit(sameKind, calendar) ?? fit(Array(firstByDay.values), calendar)
    }

    private static func fit(_ starts: [Date], _ calendar: Calendar) -> UsualTime? {
        let minutes = starts.map { d -> Int in
            let c = calendar.dateComponents([.hour, .minute], from: d)
            return (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }.sorted()
        guard minutes.count >= 3 else { return nil }
        // The 90-minute window holding the most starts.
        var best: [Int] = []
        for m in minutes {
            let near = minutes.filter { $0 >= m && $0 <= m + spread * 2 }
            if near.count > best.count { best = near }
        }
        guard best.count >= 3, best.count * 2 >= minutes.count else { return nil }
        let median = best[(best.count - 1) / 2]
        return UsualTime(minute: Int((Double(median) / 5).rounded()) * 5, days: best.count, of: minutes.count)
    }

    /// 1 at the usual time, falling to 0 an hour either side.
    func closeness(at now: Date, calendar: Calendar = .current) -> Double {
        let c = calendar.dateComponents([.hour, .minute], from: now)
        let d = abs((c.hour ?? 0) * 60 + (c.minute ?? 0) - minute)
        return max(0, 1 - Double(d) / 60)
    }

    var clock: String { EditorFormat.clock(minute) }
}

@MainActor
final class LearnedPatterns {
    static let shared = LearnedPatterns()
    private var cache: [UUID: (key: String, value: UsualTime?)] = [:]

    /// Worked out once a day per goal. Only days before today count, so nothing logged
    /// today can change it, and Today can ask on every redraw without reading history.
    func usualTime(for goal: Goal, now: Date = .now) -> UsualTime? {
        let key = now.yearMonthDayID(with: .current)
        if let hit = cache[goal.id], hit.key == key { return hit.value }
        let starts = (goal.goalSessions ?? []).flatMap { $0.historicalSessions.map(\.startDate) }
        let value = UsualTime.learn(from: starts, now: now)
        cache[goal.id] = (key, value)
        return value
    }

    private var ahead: [UUID: (key: String, value: UsualTime?)] = [:]

    /// The usual time on another day (tomorrow, for the day-done card), cached apart so it
    /// doesn't push out today's.
    func usualTime(ahead goal: Goal, on date: Date) -> UsualTime? {
        let key = date.yearMonthDayID(with: .current)
        if let hit = ahead[goal.id], hit.key == key { return hit.value }
        let starts = (goal.goalSessions ?? []).flatMap { $0.historicalSessions.map(\.startDate) }
        let value = UsualTime.learn(from: starts, now: date)
        ahead[goal.id] = (key, value)
        return value
    }

    /// How much Today lifts a goal for its habits: up to 0.5 at its usual time, 0.4 at its usual place.
    func boost(for goal: Goal, context: MomentContext) -> Double {
        var v = (usualTime(for: goal, now: context.now)?.closeness(at: context.now) ?? 0) * 0.5
        if let place = context.place, place == PlaceStore.shared.usualPlace(for: goal.id) { v += 0.4 }
        return v
    }

    /// "Usually 07:30" within the hour around it, or "Usually at home" while you're there.
    func reason(for goal: Goal, now: Date = .now) -> String? {
        if let usual = usualTime(for: goal, now: now), usual.closeness(at: now) > 0 { return "Usually \(usual.clock)" }
        if let place = PlaceStore.shared.current, place != .out, place == PlaceStore.shared.usualPlace(for: goal.id) {
            return "Usually at \(place.displayName.lowercased())"
        }
        return nil
    }
}
