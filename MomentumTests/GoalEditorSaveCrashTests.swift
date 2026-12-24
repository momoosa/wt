//
//  GoalEditorSaveCrashTests.swift
//  MomentumTests
//
//  Saving the goal editor after taking a goal out of a place moment crashed on the
//  phone while SwiftData merged history from a second container on the same file.
//  These run against an on-disk store (history on, like the app) rather than memory.
//

import Testing
import Foundation
import SwiftData
@testable import Momentum
@testable import MomentumKit

private let schema = Schema([Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self])

/// A store file of its own; deleted afterwards.
private func diskContainer() throws -> (ModelContainer, URL) {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("editor-save-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let config = ModelConfiguration(schema: schema, url: dir.appendingPathComponent("test.store"), cloudKitDatabase: .none)
    return (try ModelContainer(for: schema, configurations: [config]), dir)
}

@MainActor
private func meditation(in context: ModelContext) throws -> (Goal, GoalSession) {
    let goal = Goal(title: "Meditate")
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

extension SessionTimerManagerTests {

    @MainActor
    @Test("Taking a goal out of its home moment saves, and the moment lets it go")
    func removingHomeMomentSaves() throws {
        let (container, dir) = try diskContainer()
        defer { try? FileManager.default.removeItem(at: dir) }
        let context = container.mainContext
        let (goal, _) = try meditation(in: context)

        let home = Moment(name: "Test home \(UUID().uuidString.prefix(6))", conditions: [.place(.home)], includedGoals: [goal.id])
        MomentStore.shared.upsert(home)
        defer { MomentStore.shared.delete(home.id) }

        var draft = GoalEditorV2Saver.draft(for: goal, moments: MomentStore.shared.moments)
        #expect(draft.directMoments.contains(home.id))
        draft.directMoments.remove(home.id)
        GoalEditorV2Saver.save(draft, to: goal, isNew: false, context: context)

        let saved = try #require(MomentStore.shared.moments.first { $0.id == home.id })
        #expect(!saved.includes(goalID: goal.id, theme: goal.glowTheme.momentTheme))
        #expect(!context.hasChanges)

        // Opening the editor again shows no link, and saving again is fine.
        let again = GoalEditorV2Saver.draft(for: goal, moments: MomentStore.shared.moments)
        #expect(!again.directMoments.contains(home.id))
        GoalEditorV2Saver.save(again, to: goal, isNew: false, context: context)
        #expect(!context.hasChanges)
    }

    @MainActor
    @Test("A goal in a moment by its theme is kept out once excluded")
    func excludingThemeMomentSaves() throws {
        let (container, dir) = try diskContainer()
        defer { try? FileManager.default.removeItem(at: dir) }
        let context = container.mainContext
        let (goal, _) = try meditation(in: context)
        let theme = goal.glowTheme.momentTheme

        let home = Moment(name: "Test home \(UUID().uuidString.prefix(6))", conditions: [.place(.home)], includedThemes: [theme])
        MomentStore.shared.upsert(home)
        defer { MomentStore.shared.delete(home.id) }

        var draft = GoalEditorV2Saver.draft(for: goal, moments: MomentStore.shared.moments)
        draft.excludedMoments.insert(home.id)
        GoalEditorV2Saver.save(draft, to: goal, isNew: false, context: context)

        let saved = try #require(MomentStore.shared.moments.first { $0.id == home.id })
        #expect(!saved.includes(goalID: goal.id, theme: theme))
        #expect(GoalEditorV2Saver.draft(for: goal, moments: MomentStore.shared.moments).excludedMoments.contains(home.id))
    }

    @MainActor
    @Test("Saving the editor without changing the target leaves today's session alone")
    func unchangedTargetDoesNotTouchSessions() throws {
        let (container, dir) = try diskContainer()
        defer { try? FileManager.default.removeItem(at: dir) }
        let main = container.mainContext
        let (goal, session) = try meditation(in: main)
        GoalEditorV2Saver.save(GoalEditorV2Saver.draft(for: goal, moments: []), to: goal, isNew: false, context: main)
        let sessionID = session.id

        // Like a Siri skip: a second context on the same container.
        let other = ModelContext(container)
        try #require(try other.fetch(FetchDescriptor<GoalSession>(predicate: #Predicate { $0.id == sessionID })).first).status = .skipped
        try other.save()

        // Rename only: the stale session in the main context must not be written back.
        var draft = GoalEditorV2Saver.draft(for: goal, moments: [])
        draft.title = "Meditation"
        GoalEditorV2Saver.save(draft, to: goal, isNew: false, context: main)

        let check = ModelContext(container)
        let s = try #require(try check.fetch(FetchDescriptor<GoalSession>(predicate: #Predicate { $0.id == sessionID })).first)
        #expect(s.status == .skipped)
        #expect(s.goal?.title == "Meditation")
    }

    @MainActor
    @Test("A new target still reaches today's session")
    func changedTargetUpdatesSession() throws {
        let (container, dir) = try diskContainer()
        defer { try? FileManager.default.removeItem(at: dir) }
        let main = container.mainContext
        let (goal, session) = try meditation(in: main)
        var draft = GoalEditorV2Saver.draft(for: goal, moments: [])
        draft.apply(.daily(minutes: 25))
        GoalEditorV2Saver.save(draft, to: goal, isNew: false, context: main)
        #expect(session.unifiedTargetValue == 25 * 60)
    }

    @MainActor
    @Test("Setting the same daily target doesn't mark a session changed")
    func sameTargetLeavesSessionClean() throws {
        let (container, dir) = try diskContainer()
        defer { try? FileManager.default.removeItem(at: dir) }
        let main = container.mainContext
        let (goal, session) = try meditation(in: main)
        session.updateDailyTarget()
        try main.save()
        session.updateDailyTarget()
        #expect(!session.hasChanges)
        _ = goal
    }

    @MainActor
    @Test("Editor saves in a row on a store with history don't fail")
    func repeatedSavesOnDisk() throws {
        let (container, dir) = try diskContainer()
        defer { try? FileManager.default.removeItem(at: dir) }
        let context = container.mainContext
        let (goal, _) = try meditation(in: context)
        for minutes in [10, 15, 20, 10] {
            var draft = GoalEditorV2Saver.draft(for: goal, moments: [])
            draft.apply(.daily(minutes: minutes))
            GoalEditorV2Saver.save(draft, to: goal, isNew: false, context: context)
            #expect(!context.hasChanges)
        }
        #expect(goal.targetPeriod == .day)
    }

    @Test("Once a container is registered, lookups never open another")
    func registeredContainerIsNotRebuilt() throws {
        _ = try createSharedModelContainer()   // the app's, or the first one built
        var built = false
        _ = try SharedModelContainer.get { built = true; throw CancellationError() }
        #expect(!built)
    }

    @MainActor
    @Test("Siri goal lookups read from the shared container")
    func siriQueryUsesSharedContainer() async throws {
        let shared = try createSharedModelContainer()
        let ids = Set(((try? shared.mainContext.fetch(FetchDescriptor<Goal>())) ?? []).filter { $0.status == .active }.map(\.id.uuidString))
        let found = Set(try await GoalEntityQuery().suggestedEntities().map(\.id))
        #expect(found == ids)
    }
}
