//
//  SessionTimerStore.swift
//  MomentumKit
//
//  The running timer as the widget, Live Activity, Control Center and Siri see it:
//  a few values in the App Group. A run stopped while the app is closed waits in a
//  list until the app logs it, so stopping and starting again never loses time.
//

import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// A run that ended outside the app and hasn't been logged yet.
public struct StoppedRun: Codable, Equatable, Sendable {
    public var sessionID: String
    /// Today's time when it stopped, including what was there before the run.
    public var total: TimeInterval
    public var endedAt: Date

    public init(sessionID: String, total: TimeInterval, endedAt: Date) {
        self.sessionID = sessionID
        self.total = total
        self.endedAt = endedAt
    }
}

public struct SessionTimerStore {
    public static let appGroup = "group.com.moosa.momentum.ios"

    private enum Key {
        static let active = "ActiveSessionIDV1"
        static let start = "ActiveSessionStartDateV1"
        static let originalStart = "ActiveSessionOriginalStartDateV1"
        static let elapsed = "ActiveSessionElapsedTimeV1"
        static let paused = "PausedSessionIDV1"
        static let stopped = "StoppedRunsV1"
        /// Written by versions that kept only the last stop.
        static let legacyStopped = "StoppedSessionIDV1"
    }

    private let defaults: UserDefaults

    public init?(defaults: UserDefaults? = UserDefaults(suiteName: SessionTimerStore.appGroup)) {
        guard let defaults else { return nil }
        self.defaults = defaults
    }

    /// The running or paused session.
    public var currentSessionID: String? {
        defaults.string(forKey: Key.active) ?? defaults.string(forKey: Key.paused)
    }

    public var isPaused: Bool {
        guard let paused = defaults.string(forKey: Key.paused) else { return false }
        return paused == currentSessionID
    }

    /// Ends the current run and leaves it for the app to log.
    @discardableResult
    public func stop(now: Date = .now) -> String? {
        guard let id = currentSessionID else { return nil }
        var total = defaults.double(forKey: Key.elapsed)
        let start = defaults.double(forKey: Key.start)
        if !isPaused, start > 0 { total += max(0, now.timeIntervalSince1970 - start) }
        save(runs + [StoppedRun(sessionID: id, total: total, endedAt: now)])
        for key in [Key.active, Key.start, Key.originalStart, Key.elapsed, Key.paused] { defaults.removeObject(forKey: key) }
        defaults.synchronize()
        return id
    }

    /// Starts a session, first ending whichever one was running.
    /// `logged`: today's time already saved for it.
    public func start(_ sessionID: String, logged: TimeInterval, now: Date = .now) {
        stop(now: now)
        // Time from a run the app hasn't logged yet counts as already there.
        let pending = runs.filter { $0.sessionID == sessionID }.map(\.total).max() ?? 0
        defaults.set(sessionID, forKey: Key.active)
        defaults.set(now.timeIntervalSince1970, forKey: Key.start)
        defaults.set(now.timeIntervalSince1970, forKey: Key.originalStart)
        defaults.set(max(logged, pending), forKey: Key.elapsed)
        defaults.synchronize()
    }

    public var startedAt: Date? {
        let start = defaults.double(forKey: Key.start)
        return start > 0 ? Date(timeIntervalSince1970: start) : nil
    }

    public var elapsed: TimeInterval { defaults.double(forKey: Key.elapsed) }

    /// Hands over the unsaved runs, oldest first, and empties the list.
    public func takeStoppedRuns(now: Date = .now) -> [StoppedRun] {
        var result = runs
        if let id = defaults.string(forKey: Key.legacyStopped) {
            if currentSessionID == nil {
                result.append(StoppedRun(sessionID: id, total: elapsed, endedAt: now))
                defaults.removeObject(forKey: Key.elapsed)
            }
            defaults.removeObject(forKey: Key.legacyStopped)
        }
        defaults.removeObject(forKey: Key.stopped)
        defaults.synchronize()
        return result
    }

    private var runs: [StoppedRun] {
        defaults.data(forKey: Key.stopped).flatMap { try? JSONDecoder().decode([StoppedRun].self, from: $0) } ?? []
    }

    private func save(_ runs: [StoppedRun]) {
        defaults.set(try? JSONEncoder().encode(runs), forKey: Key.stopped)
    }
}

public enum SessionControl {
    public static let kind = "MomentumSessionControl"

    /// Redraws the Control Center button.
    public static func reload() {
        #if os(iOS) && canImport(WidgetKit)
        if #available(iOS 18.0, *) { ControlCenter.shared.reloadControls(ofKind: kind) }
        #endif
    }

    /// Set by the app, which can open its own store and create today's session if needed.
    /// Returns the session and day to start, or nil when nothing can be timed.
    @MainActor public static var nextSession: (() -> (sessionID: String, dayID: String)?)?
}
