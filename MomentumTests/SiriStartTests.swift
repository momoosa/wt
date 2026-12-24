//
//  SiriStartTests.swift
//  MomentumTests
//
//  "Hey Siri, start my meditation in Momentum": spoken names find the goal, and a
//  start from Siri does what the play button does.
//

import Testing
import Foundation
import SwiftData
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("Siri — goal names and starting", .serialized)
struct SiriStartTests {
    @Test func spokenNamesFindTheGoal() {
        #expect(GoalEntityQuery.matches("meditation", "Meditate"))
        #expect(GoalEntityQuery.matches("my meditation", "Meditate"))
        #expect(GoalEntityQuery.matches("reading", "Reading"))
        #expect(GoalEntityQuery.matches("steps", "6K Steps"))
        #expect(GoalEntityQuery.matches("kitchen", "Kitchen Cleaning"))
        #expect(!GoalEntityQuery.matches("reading", "Gardening"))
        #expect(!GoalEntityQuery.matches("", "Reading"))
    }

    @Test func variantsForSiri() {
        #expect(GoalEntity.spokenVariants(of: "Meditate").contains("Meditation"))
        #expect(GoalEntity.spokenVariants(of: "Meditate").contains("Meditating"))
        #expect(GoalEntity.spokenVariants(of: "Reading") == ["Read"])
        #expect(GoalEntity.spokenVariants(of: "Morning run") == ["Morning running"])
        #expect(GoalEntity.spokenVariants(of: "Write") == ["Writing"])
        #expect(GoalEntity.spokenVariants(of: "Go").isEmpty)
    }
}

// Makes a SwiftData store, so it joins the suite that runs those one by one.
extension SessionTimerManagerTests {
    @MainActor @Test("A start brings back a skipped goal and clears Later")
    func startBringsGoalBack() throws {
        let container = try ModelContainer(for: Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(container)
        let goal = Goal(title: "Meditate"), now = Date.now
        let day = Day(start: now.startOfDay() ?? now, end: now.endOfDay() ?? now)
        context.insert(goal); context.insert(day)
        let session = GoalSession(title: "Meditate", goal: goal, day: day)
        context.insert(session)
        session.status = .skipped
        LaterStore.shared.set(now.addingTimeInterval(3600), for: goal.id, now: now)

        #expect(V2Start.prepare(session, isRunning: false, context: context) == .timer)
        #expect(session.status == .active)
        #expect(LaterStore.shared.date(for: goal.id, now: now) == nil)
    }
}

@Suite("Now playing — notify at target, per goal", .serialized)
struct TargetAlertTests {
    @Test func perGoalAndTheSwitchInMeWins() {
        let wasOn = V2Notifications.goalDoneEnabled
        defer { V2Notifications.goalDoneEnabled = wasOn }
        let meditate = UUID(), read = UUID()
        V2Notifications.goalDoneEnabled = true
        #expect(V2Notifications.goalDoneEnabled(for: meditate))          // never changed: follows the switch
        V2Notifications.setGoalDoneEnabled(false, for: meditate)
        #expect(!V2Notifications.goalDoneEnabled(for: meditate))
        #expect(V2Notifications.goalDoneEnabled(for: read))              // other goals unaffected
        V2Notifications.goalDoneEnabled = false
        V2Notifications.setGoalDoneEnabled(true, for: read)
        #expect(!V2Notifications.goalDoneEnabled(for: read))             // the switch in Me silences all
    }
}

@Suite("Day done — rating prompt")
struct RatingPromptTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func asksOnTheThirdDayOncePerVersion() {
        var s = RatingPrompt.State(dayDoneDays: ["a", "b"])
        #expect(!RatingPrompt.shouldAsk(s, version: "2.0", now: now))
        s.dayDoneDays.insert("c")
        #expect(RatingPrompt.shouldAsk(s, version: "2.0", now: now))
        s.askedVersion = "2.0"; s.askedAt = now
        #expect(!RatingPrompt.shouldAsk(s, version: "2.0", now: now.addingTimeInterval(200 * 86_400)))
        #expect(!RatingPrompt.shouldAsk(s, version: "2.1", now: now.addingTimeInterval(30 * 86_400)))
        #expect(RatingPrompt.shouldAsk(s, version: "2.1", now: now.addingTimeInterval(121 * 86_400)))
    }
}

extension SessionTimerManagerTests {
    @Test("Siri lookups reuse one database container")
    func siriLookupsShareTheContainer() throws {
        let a = try createSharedModelContainer()
        let b = try createSharedModelContainer()
        #expect(a === b)
    }
}
