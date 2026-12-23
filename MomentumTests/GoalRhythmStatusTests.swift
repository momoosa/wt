//
//  GoalRhythmStatusTests.swift
//  MomentumTests
//
//  Today / ranking read a goal's saved rhythm (README §16 scenarios).
//

import Testing
import Foundation
import SwiftData
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("Goal rhythm status")
struct GoalRhythmStatusTests {

    private func makeContext() throws -> ModelContext {
        let schema = Schema([Day.self, GoalSession.self, HistoricalSession.self, Goal.self, GoalTag.self,
                             ChecklistItemSession.self, IntervalListSession.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        return ModelContext(container)
    }

    /// A goal with today's session.
    private func makeGoal(_ context: ModelContext) -> (Goal, GoalSession, Day) {
        let goal = Goal(title: "Test")
        goal.targetUnit = .seconds
        context.insert(goal)
        let now = Date.now
        let day = Day(start: now.startOfDay() ?? now, end: now.endOfDay() ?? now)
        context.insert(day)
        let session = GoalSession(title: goal.title, goal: goal, day: day)
        context.insert(session)
        try? context.save()
        return (goal, session, day)
    }

    private func addEntry(_ goal: Goal, _ day: Day, _ context: ModelContext, end: Date, seconds: TimeInterval, tick: Bool) {
        let entry = HistoricalSession(title: "Entry", start: end.addingTimeInterval(-seconds), end: end,
                                      needsHealthKitRecord: false, notes: tick ? V2Tick.marker : nil)
        entry.goalIDs.append(goal.id.uuidString)
        day.add(historicalSession: entry)
        context.insert(entry)
        try? context.save()
    }

    private func settings(_ target: TargetKind, session: EditorSessionType = .timer, minutes: Int = 20) -> GoalV2Settings {
        GoalV2Settings(theme: "move", target: target, session: session, sessionMinutes: minutes,
                       perSessionMinutes: minutes, shortMinutes: nil, limits: [], nudges: true, link: nil)
    }

    @Test func scenario07_counterCountsTicksAndWaitsOutSpacing() throws {
        let context = try makeContext()
        let (goal, _, day) = makeGoal(context)
        let s = settings(.countPerDay(8, spacingMinutes: 120), session: .tick, minutes: 1)
        let last = Date.now.addingTimeInterval(-30 * 60)
        for i in 0..<3 { addEntry(goal, day, context, end: last.addingTimeInterval(Double(-i) * 3600), seconds: 60, tick: true) }

        let status = goal.cardStatus(s, now: .now)
        #expect(status.short == "3 of 8")
        #expect(status.line == "3 of 8 today")
        #expect(status.isTick)
        #expect(!status.hasPace)
        #expect(!goal.isDoneToday(s, now: .now))
        let next = try #require(goal.nextCounterPrompt(s, now: .now))
        #expect(abs(next.timeIntervalSince(last.addingTimeInterval(120 * 60))) < 1)
    }

    @Test func counterIsDoneAfterLastTick() throws {
        let context = try makeContext()
        let (goal, _, day) = makeGoal(context)
        let s = settings(.countPerDay(2, spacingMinutes: 60), session: .tick, minutes: 1)
        addEntry(goal, day, context, end: .now.addingTimeInterval(-7200), seconds: 60, tick: true)
        addEntry(goal, day, context, end: .now.addingTimeInterval(-60), seconds: 60, tick: true)
        #expect(goal.isDoneToday(s, now: .now))
        #expect(goal.nextCounterPrompt(s, now: .now) == nil)
    }

    @Test func scenario03_rangeCountsFullSessionsOnly() throws {
        let context = try makeContext()
        let (goal, _, day) = makeGoal(context)
        let s = settings(.sessionsPerWeek(min: 3, stretch: 5), minutes: 30)

        addEntry(goal, day, context, end: .now.addingTimeInterval(-3600), seconds: 10 * 60, tick: false)
        #expect(goal.cardStatus(s, now: .now).short == "0 of 3–5")
        #expect(!goal.isDoneToday(s, now: .now))   // a short session doesn't take it off Today

        addEntry(goal, day, context, end: .now.addingTimeInterval(-60), seconds: 25 * 60, tick: false)
        let status = goal.cardStatus(s, now: .now)
        #expect(status.short == "1 of 3–5")
        #expect(status.line == "1 of 3–5 this week")
        #expect(status.hasPace)
        #expect(goal.isDoneToday(s, now: .now))   // one session a day
    }

    @Test func scenario09_criticalFixedTime() throws {
        let context = try makeContext()
        let (goal, session, _) = makeGoal(context)
        let s = settings(.fixedTime(minuteOfDay: 21 * 60, critical: true), session: .tick, minutes: 1)
        let status = goal.cardStatus(s, now: .now)
        #expect(status.isCritical)
        #expect(status.short == "Due 21:00")
        #expect(status.line == "Daily at 21:00")
        #expect(!status.isBehind)

        session.markedComplete = true
        #expect(goal.cardStatus(s, now: .now).short == "Done")
        #expect(goal.isDoneToday(s, now: .now))
    }

    @Test func scenario05_opportunisticIsNeverBehind() throws {
        let context = try makeContext()
        let (goal, _, _) = makeGoal(context)
        let s = settings(.opportunistic, minutes: 30)
        let status = goal.cardStatus(s, now: .now)
        #expect(!status.isBehind)
        #expect(!status.hasPace)
        #expect(status.short == "When it fits")
        #expect(!goal.isDoneToday(s, now: .now))
    }

    @Test func goalsWithoutV2SettingsKeepWeeklyPace() throws {
        let context = try makeContext()
        let (goal, _, _) = makeGoal(context)
        goal.unifiedDailyTarget = 600
        let status = goal.cardStatus()
        #expect(status.kind == nil)
        #expect(status.line == "\(goal.weeklyPace().summary) this week")
    }

    @Test func stepsGoalShowsTodayCountAndNextPlan() throws {
        let context = try makeContext()
        let (goal, session, _) = makeGoal(context)
        goal.targetUnit = .steps
        goal.unifiedDailyTarget = 6_000
        goal.preferredTimesOfDay = ["evening", "morning"]
        session.currentValue = 23_369

        let today = try #require(goal.cardStatus().today)
        #expect(today.target == 6_000)
        #expect(today.doneLine == "\(23_369.formatted()) steps today")
        // A Tuesday, so the weekend never moves the next plan to Monday.
        let tuesday = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))!
        #expect(goal.nextPlan(now: tuesday) == "Tomorrow morning · \(6_000.formatted()) steps")
    }

    @Test func stepsGoalSavedFromV2EditorKeepsItsDailyCount() throws {
        let context = try makeContext()
        let (goal, session, _) = makeGoal(context)
        var d = GoalDraft()
        d.title = "Walk"
        d.theme = .move
        d.health = true
        d.healthMetric = .stepCount
        d.metricTarget = 8_000
        GoalEditorV2Saver.save(d, to: goal, isNew: false, context: context)
        session.currentValue = 3_200

        #expect(goal.targetUnit == .steps)
        #expect(goal.healthKitMetric == .stepCount)
        #expect(goal.rhythmSettings == nil)          // the v2 rhythm doesn't apply…
        #expect(goal.v2Settings != nil)              // …but theme & limits are kept
        let today = try #require(goal.cardStatus().today)
        #expect(today.target == 8_000)
        #expect(today.short == "\(3_200.formatted()) of \(8_000.formatted()) steps")

        let back = GoalEditorV2Saver.draft(for: goal, moments: [])
        #expect(back.isMeasured)
        #expect(back.metricTarget == 8_000)

        // Switching back to a timed metric restores a timed goal.
        var timed = back
        timed.healthMetric = .mindfulMinutes
        GoalEditorV2Saver.save(timed, to: goal, isNew: false, context: context)
        #expect(goal.targetUnit == .seconds)
        #expect(goal.rhythmSettings != nil)
    }
}
