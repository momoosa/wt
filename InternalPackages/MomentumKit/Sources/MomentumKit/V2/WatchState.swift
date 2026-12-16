//
//  WatchState.swift
//  MomentumKit
//
//  Everything the watch shows, sent from the iPhone as one application context: Today
//  in its order, and the running session. The latest one always wins, so it's right
//  even when the watch wasn't reachable at the time.
//

import Foundation

public struct WatchState: Codable, Equatable, Sendable {
    public struct Timer: Codable, Equatable, Sendable {
        public var sessionID: String
        public var title: String
        public var theme: String
        public var symbol: String
        /// Today's time when `startedAt` was set.
        public var elapsed: TimeInterval
        /// nil while paused.
        public var startedAt: Date?
        /// 0 when the goal has no daily amount.
        public var target: TimeInterval

        public init(sessionID: String, title: String, theme: String, symbol: String,
                    elapsed: TimeInterval, startedAt: Date?, target: TimeInterval) {
            self.sessionID = sessionID
            self.title = title
            self.theme = theme
            self.symbol = symbol
            self.elapsed = elapsed
            self.startedAt = startedAt
            self.target = target
        }

        public func total(at date: Date) -> TimeInterval {
            elapsed + (startedAt.map { max(0, date.timeIntervalSince($0)) } ?? 0)
        }

        public func fraction(at date: Date) -> Double {
            target > 0 ? min(1, total(at: date) / target) : 0
        }

        /// What a clock can count from.
        public var clockStart: Date? { startedAt?.addingTimeInterval(-elapsed) }
    }

    public var today: WidgetTodaySnapshot?
    public var timer: Timer?

    public init(today: WidgetTodaySnapshot?, timer: Timer?) {
        self.today = today
        self.timer = timer
    }

    private static let key = "WatchStateV1"

    /// For `updateApplicationContext` and back.
    public var context: [String: Any] {
        (try? JSONEncoder().encode(self)).map { [Self.key: $0] } ?? [:]
    }

    public init?(context: [String: Any]) {
        guard let data = context[Self.key] as? Data,
              let state = try? JSONDecoder().decode(WatchState.self, from: data) else { return nil }
        self = state
    }

    /// The last one received, shared with the complication.
    public static func load(_ defaults: UserDefaults? = UserDefaults(suiteName: SessionTimerStore.appGroup)) -> WatchState? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(WatchState.self, from: $0) }
    }

    public func save(_ defaults: UserDefaults? = UserDefaults(suiteName: SessionTimerStore.appGroup)) {
        defaults?.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}

/// What the watch asks the iPhone to do.
public enum WatchCommand: String, Sendable {
    case start, stop, pauseResume, log, tick

    public func message(sessionID: String, minutes: Int = 0) -> [String: Any] {
        ["command": rawValue, "sessionID": sessionID, "minutes": minutes, "sentAt": Date.now.timeIntervalSince1970]
    }
}
