//
//  FinishBy.swift
//  MomentumKit
//
//  "Finish by": one goal a day can carry a deadline the user set for themselves. Shared by the
//  app, the widget and the countdown on the Lock Screen.
//

import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

public struct FinishBy: Codable, Equatable, Sendable {
    /// The countdown changes colour for this long before the deadline.
    public static let urgentWindow: TimeInterval = 30 * 60

    public var goalID: UUID
    public var sessionID: UUID
    /// The day it was promised for (`yearMonthDayID`).
    public var dayID: String
    public var title: String
    public var theme: String
    public var symbol: String
    public var deadline: Date
    /// How long the goal still needs.
    public var lead: TimeInterval
    /// False for goals without a length (ticks, steps): `lead` is only a head start.
    public var isTimed: Bool
    /// Minutes of paired apps earned by finishing in time; 0 for none.
    public var bounty: Int

    public init(goalID: UUID, sessionID: UUID, dayID: String, title: String, theme: String, symbol: String,
                deadline: Date, lead: TimeInterval, isTimed: Bool, bounty: Int = 0) {
        self.goalID = goalID
        self.sessionID = sessionID
        self.dayID = dayID
        self.title = title
        self.theme = theme
        self.symbol = symbol
        self.deadline = deadline
        self.lead = lead
        self.isTimed = isTimed
        self.bounty = bounty
    }

    public var lastSafeStart: Date { deadline.addingTimeInterval(-lead) }

    public static func isUrgent(_ deadline: Date, at now: Date = .now) -> Bool {
        now >= deadline.addingTimeInterval(-urgentWindow)
    }

    // MARK: Choosing a time

    /// The soonest the goal could be finished, on the next five minutes.
    public static func earliest(lead: TimeInterval, now: Date) -> Date {
        let step: TimeInterval = 300
        return Date(timeIntervalSinceReferenceDate: ((now.timeIntervalSinceReferenceDate + lead) / step).rounded(.up) * step)
    }

    /// The last minute of today.
    public static func latest(now: Date, calendar: Calendar = .current) -> Date {
        calendar.date(bySettingHour: 23, minute: 59, second: 0, of: now) ?? now
    }

    /// Up to four times to pick from, all today: soon, an hour after that, then the round
    /// times of the day still ahead.
    public static func options(lead: TimeInterval, now: Date, calendar: Calendar = .current) -> [Date] {
        let half: TimeInterval = 1800
        let first = earliest(lead: lead, now: now)
        let soon = Date(timeIntervalSinceReferenceDate: (first.timeIntervalSinceReferenceDate / half).rounded(.up) * half)
        let rounds = [12, 15, 18, 21].compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: now) }
            .filter { $0 > soon.addingTimeInterval(3600) }
        let all = [soon, soon.addingTimeInterval(3600)] + rounds
        return Array(all.filter { $0 <= latest(now: now, calendar: calendar) }.prefix(4))
    }

    /// When a run of work reached `target` seconds; nil if it never did.
    public static func reached(_ target: TimeInterval, in entries: [(start: Date, end: Date)]) -> Date? {
        var total: TimeInterval = 0
        for entry in entries.sorted(by: { $0.start < $1.start }) {
            let length = max(entry.end.timeIntervalSince(entry.start), 0)
            if total + length >= target - 1 { return entry.start.addingTimeInterval(max(target - total, 0)) }
            total += length
        }
        return nil
    }
}

#if canImport(ActivityKit) && os(iOS)
/// The countdown on the Lock Screen until the goal is started or finished.
public struct FinishByAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var deadline: Date
        public var lead: TimeInterval
        public var isTimed: Bool
        public var bounty: Int

        public init(deadline: Date, lead: TimeInterval, isTimed: Bool, bounty: Int) {
            self.deadline = deadline
            self.lead = lead
            self.isTimed = isTimed
            self.bounty = bounty
        }
    }

    public var goalID: String
    public var title: String
    public var theme: String
    public var symbol: String

    public init(goalID: String, title: String, theme: String, symbol: String) {
        self.goalID = goalID
        self.title = title
        self.theme = theme
        self.symbol = symbol
    }
}
#endif
