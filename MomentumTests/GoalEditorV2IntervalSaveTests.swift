//
//  GoalEditorV2IntervalSaveTests.swift
//  MomentumTests
//
//  Adding intervals to an existing goal must reach today's session straight away.
//

import Testing
import Foundation
import SwiftData
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("Goal editor v2 — saving intervals")
struct GoalEditorV2IntervalSaveTests {

    private func makeContext() throws -> ModelContext {
        let schema = Schema([Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        return ModelContext(container)
    }

    /// An existing timer goal with today's session.
    private func timerGoal(_ context: ModelContext) throws -> (Goal, GoalSession) {
        let goal = Goal(title: "Walk")
        goal.targetUnit = .seconds
        context.insert(goal)
        let now = Date.now
        let day = Day(start: now.startOfDay() ?? now, end: now.endOfDay() ?? now)
        context.insert(day)
        let session = GoalSession(title: goal.title, goal: goal, day: day)
        context.insert(session)
        try context.save()
        return (goal, session)
    }

    @Test("Today's session gets the routine as soon as it's saved")
    func addedRoutineReachesTodaysSession() throws {
        let context = try makeContext()
        let (goal, session) = try timerGoal(context)

        var draft = GoalEditorV2Saver.draft(for: goal, moments: [])
        draft.session = .intervals
        draft.items = IntervalTemplates.items(named: "Run / walk")
        GoalEditorV2Saver.save(draft, to: goal, isNew: false, context: context)

        let list = try #require(goal.intervalLists?.first)
        #expect(list.intervals?.count == IntervalItem.expand(draft.items).count)
        let attached = try #require(session.intervalLists?.first)
        #expect(attached.list?.id == list.id)
        #expect(attached.intervals?.count == list.intervals?.count)
    }

    @Test("Saving an unchanged routine doesn't add a second copy")
    func unchangedRoutineIsNotDuplicated() throws {
        let context = try makeContext()
        let (goal, session) = try timerGoal(context)

        var draft = GoalEditorV2Saver.draft(for: goal, moments: [])
        draft.session = .intervals
        draft.items = IntervalTemplates.items(named: "Run / walk")
        GoalEditorV2Saver.save(draft, to: goal, isNew: false, context: context)
        GoalEditorV2Saver.save(GoalEditorV2Saver.draft(for: goal, moments: []), to: goal, isNew: false, context: context)

        #expect(session.intervalLists?.count == 1)
    }

    @Test("A changed routine replaces today's unstarted copy")
    func changedRoutineReplacesTodaysCopy() throws {
        let context = try makeContext()
        let (goal, session) = try timerGoal(context)

        var draft = GoalEditorV2Saver.draft(for: goal, moments: [])
        draft.session = .intervals
        draft.items = IntervalTemplates.items(named: "Run / walk")
        GoalEditorV2Saver.save(draft, to: goal, isNew: false, context: context)
        draft.items = IntervalTemplates.items(named: "Pomodoro")
        GoalEditorV2Saver.save(draft, to: goal, isNew: false, context: context)

        let list = try #require(goal.intervalLists?.first)
        #expect(session.intervalLists?.count == 1)
        #expect(session.intervalLists?.first?.list?.id == list.id)
    }
}
