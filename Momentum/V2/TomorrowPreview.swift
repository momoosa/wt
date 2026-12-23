//
//  TomorrowPreview.swift
//  Momentum — v2 design
//
//  "Tomorrow: Reading 07:30 · Run 18:00" on the day-done card: the goals with a time
//  tomorrow, set or learned, earliest first.
//

import Foundation
import MomentumKit

enum TomorrowPreview {
    struct Candidate: Equatable {
        var title: String
        /// A set time ("around 07:00").
        var fixedMinute: Int?
        /// When it's usually started, learned from history.
        var usualMinute: Int?
        /// Only these weekdays (1 = Sunday); nil for any day.
        var weekdays: Set<Int>?
    }

    struct Item: Equatable {
        var title: String
        var minute: Int
    }

    /// Goals on for `weekday` with a time, set times winning over learned ones, earliest first.
    static func items(_ candidates: [Candidate], weekday: Int, limit: Int = 3) -> [Item] {
        candidates
            .filter { $0.weekdays?.contains(weekday) ?? true }
            .compactMap { c in (c.fixedMinute ?? c.usualMinute).map { Item(title: c.title, minute: $0) } }
            .sorted { $0.minute != $1.minute ? $0.minute < $1.minute : $0.title < $1.title }
            .prefix(limit)
            .map { $0 }
    }

    static func line(_ items: [Item]) -> String? {
        guard !items.isEmpty else { return nil }
        return "Tomorrow: " + items.map { "\($0.title) \(EditorFormat.clock($0.minute))" }.joined(separator: " · ")
    }

    /// From today's goals: focus and always-on ones, with their set or usual time tomorrow.
    @MainActor
    static func line(sessions: [GoalSession], status: [UUID: GoalCardStatus], now: Date,
                     calendar: Calendar = .current) -> String? {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))?
            .addingTimeInterval(12 * 3600) else { return nil }
        var seen = Set<UUID>()
        let candidates: [Candidate] = sessions.compactMap { session in
            guard let goal = session.goal, seen.insert(goal.id).inserted, goal.status == .active,
                  [.focus, .alwaysOn].contains(goal.focusState) else { return nil }
            var fixed: Int?
            if let kind = status[session.id]?.kind, case .fixedTime(let minute, _) = kind { fixed = minute }
            return Candidate(title: goal.title, fixedMinute: fixed,
                             usualMinute: LearnedPatterns.shared.usualTime(ahead: goal, on: tomorrow)?.minute,
                             weekdays: goal.promotedWeekdays)
        }
        return line(items(candidates, weekday: calendar.component(.weekday, from: tomorrow)))
    }
}
