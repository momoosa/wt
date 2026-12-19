import Foundation
import Testing
import MomentumKit
@testable import Momentum

@Suite("Moving a session's start")
struct StartTimeAdjustTests {
    @Test("Paused: starting earlier adds the time to what's logged")
    func pausedAddsTime() {
        let d = ActiveSessionDetails(id: UUID(), startDate: .now, elapsedTime: 600)
        d.isPaused = true
        d.adjustStartTime(by: -300)
        #expect(d.elapsedTime == 900)
        d.adjustStartTime(by: 2000)   // can't go below nothing
        #expect(d.elapsedTime == 0)
    }

    @Test("Running: a later start never makes the time negative")
    func runningClamps() {
        let now = Date()
        let d = ActiveSessionDetails(id: UUID(), startDate: now.addingTimeInterval(-60), elapsedTime: 0)
        d.adjustStartTime(by: -300, now: now)
        #expect(abs(d.startDate.timeIntervalSince(now.addingTimeInterval(-360))) < 0.01)
        d.adjustStartTime(by: 3600, now: now)
        #expect(d.startDate <= now)
    }
}

@Suite("Running session counts on Today")
@MainActor
struct LiveSessionTests {
    @Test("A running session adds its run to today's time; others don't")
    func liveElapsed() {
        let now = Date()
        let goal = Goal(title: "Read")
        let day = Day(start: now, end: now, calendar: .current)
        let session = GoalSession(title: "Read", goal: goal, day: day)
        let live = ActiveSessionDetails(id: session.id, startDate: now.addingTimeInterval(-600), elapsedTime: 0)
        LiveSession.active = live
        defer { LiveSession.active = nil }
        #expect(abs(session.v2Elapsed(now: now) - 600) < 1)
        live.isPaused = true
        #expect(session.v2Elapsed(now: now) == 0)   // paused: only what's banked
        let other = GoalSession(title: "Walk", goal: Goal(title: "Walk"), day: day)
        #expect(other.v2Elapsed(now: now) == 0)
    }
}

@Suite("Day done stats")
@MainActor
struct DayDoneStatsTests {
    @Test("Adds today's minutes per goal and counts the streak back from today")
    func stats() {
        let cal = Calendar.current
        let now = Date()
        let read = Goal(title: "Read"), walk = Goal(title: "Walk")
        func session(_ goal: Goal, daysAgo: Int, minutes: Double) -> GoalSession {
            let d = cal.date(byAdding: .day, value: -daysAgo, to: now)!
            let s = GoalSession(title: goal.title, goal: goal, day: Day(start: d, end: d, calendar: cal))
            s.markedComplete = true
            goal.goalSessions = (goal.goalSessions ?? []) + [s]
            return s
        }
        let r0 = session(read, daysAgo: 0, minutes: 25)
        let w0 = session(walk, daysAgo: 0, minutes: 40)
        _ = session(read, daysAgo: 1, minutes: 10)
        _ = session(walk, daysAgo: 2, minutes: 10)
        _ = session(read, daysAgo: 4, minutes: 10)   // gap on day 3 ends the streak
        // Walk is running with 40 min so far; Read is ticked off with no time.
        LiveSession.active = ActiveSessionDetails(id: w0.id, startDate: now.addingTimeInterval(-2400), elapsedTime: 0)
        defer { LiveSession.active = nil }
        let stats = DayDoneStats(done: [r0, w0], all: [r0, w0], now: now)
        #expect(stats.minutes == 40)
        #expect(stats.slices.map(\.title) == ["Walk"])
        #expect(stats.goalsDone == 2)
        #expect(stats.streak == 3)
        #expect(stats.week[stats.todayIndex])
    }
}
