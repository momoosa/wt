//
//  SessionControlSource.swift
//  Momentum — v2 design
//
//  What the Control Center button starts: Today's top goal that can be timed. Uses the
//  list the app last published, and creates today's session if the app hasn't yet.
//

import Foundation
import SwiftData
import MomentumKit

@MainActor
enum SessionControlSource {
    static func install(_ container: ModelContainer) {
        SessionControl.nextSession = { next(in: container.mainContext) }
    }

    static func next(in context: ModelContext, order: [String]? = nil, now: Date = .now, calendar: Calendar = .current)
        -> (sessionID: String, dayID: String)? {
        let goals = ((try? context.fetch(FetchDescriptor<Goal>())) ?? []).filter {
            $0.status == .active && $0.targetUnit == .seconds && !$0.isTickGoal && $0.focusState != .resting
        }
        let order = order ?? WidgetTodaySnapshot.load()?.items.map(\.goalID) ?? []
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        let sorted = goals.sorted {
            let a = rank[$0.id.uuidString] ?? .max, b = rank[$1.id.uuidString] ?? .max
            return a != b ? a < b : $0.title < $1.title
        }
        let dayID = now.yearMonthDayID(with: calendar)
        let day = try? context.fetch(FetchDescriptor<Day>(predicate: #Predicate { $0.id == dayID })).first
        let sessions = day == nil ? [] : (try? context.fetch(FetchDescriptor<GoalSession>(predicate: #Predicate { $0.day?.id == dayID }))) ?? []
        func session(_ goal: Goal) -> GoalSession? { sessions.first { $0.goal?.id == goal.id } }

        let open = sorted.filter { goal in
            guard let s = session(goal) else { return true }
            return s.status != .skipped && !s.hasMetDailyTarget
        }
        // Everything done: more of the top one beats doing nothing.
        guard let goal = open.first ?? sorted.first(where: { session($0)?.status != .skipped }) else { return nil }
        if let existing = session(goal) { return (existing.id.uuidString, dayID) }

        let today: Day
        if let day { today = day } else {
            let start = calendar.startOfDay(for: now)
            today = Day(start: start, end: calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400), calendar: calendar)
            context.insert(today)
        }
        let created = GoalSession(title: goal.title, goal: goal, day: today)
        context.insert(created)
        guard (try? context.save()) != nil else { return nil }
        return (created.id.uuidString, dayID)
    }
}
