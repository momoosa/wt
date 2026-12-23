//
//  V2TodayActionsTests.swift
//  MomentumTests
//
//  Later, the morning overview's wording, Focus-mode moments and pausing.
//

import Testing
import Foundation
import SwiftData
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("v2 — later, overview, Focus, pause", .serialized)
struct V2TodayActionsTests {
    private func at(_ hour: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now)!
    }

    @Test("Later only offers times that are still today")
    func laterOptions() {
        #expect(LaterStore.options(now: at(9)).map(\.title) == ["In an hour", "In 3 hours", "This evening"])
        #expect(LaterStore.options(now: at(20)).map(\.title) == ["In an hour", "In 3 hours"])
        #expect(LaterStore.options(now: at(22)).map(\.title) == ["In an hour"])
    }

    @Test("A goal comes back once its time passes, or when it's cleared")
    func laterExpires() {
        let store = LaterStore.shared, id = UUID(), now = Date.now
        store.set(now.addingTimeInterval(600), for: id, now: now)
        #expect(store.date(for: id, now: now) != nil)
        #expect(store.date(for: id, now: now.addingTimeInterval(601)) == nil)
        store.set(nil, for: id, now: now)
        #expect(store.date(for: id, now: now) == nil)
    }

    @Test func overviewWording() {
        #expect(V2Notifications.overviewBody([]) == nil)
        #expect(V2Notifications.overviewBody(["Run"]) == "One goal today: Run.")
        #expect(V2Notifications.overviewBody(["A", "B", "C", "D", "E"])?.hasPrefix("Your top 3: A, B") == true)
        #expect(V2Notifications.overviewBody(["A", "B", "C", "D", "E"])?.contains("D") == false)
    }

    @Test("A Focus moment is active only while its Focus is on")
    func focusMoment() {
        let store = FocusFilterStore.shared, before = store.activeFocus
        defer { store.activeFocus = before }
        let moment = Moment(name: "Work Focus", conditions: [.focus(.work)])
        func active() -> Bool {
            moment.isActive(in: V2Ranking.context(now: .now, dayStrip: DayStripModel(), weatherCondition: nil, done: []))
        }
        store.activeFocus = nil
        #expect(!active())
        store.activeFocus = .work
        #expect(active())
        store.activeFocus = .sleep
        #expect(!active())
    }
}

// Timer state is stored app-wide, so these join the suite that runs its timer tests one by one.
extension SessionTimerManagerTests {
    @Test("Time spent paused isn't counted, and reopening the app keeps it paused")
    func pauseIsNotCounted() async throws {
        let container = try ModelContainer(for: Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(container)
        let goal = Goal(title: "Read"), now = Date.now
        let day = Day(start: now.startOfDay() ?? now, end: now.endOfDay() ?? now)
        context.insert(goal); context.insert(day)
        let session = GoalSession(title: "Read", goal: goal, day: day)
        context.insert(session)
        try context.save()
        let manager = SessionTimerManager(goalStore: GoalStore(), modelContext: context)
        defer { manager.clearActiveSession() }

        manager.startTimer(for: session)
        manager.pauseTimer()
        manager.checkForExternalChanges()
        #expect(manager.activeSession?.isPaused == true)
        try await Task.sleep(for: .seconds(2))
        manager.resumeTimer()
        #expect((manager.activeSession?.currentValue ?? 99) < 1)

        manager.pauseTimer()
        let relaunched = SessionTimerManager(goalStore: GoalStore(), modelContext: context)
        relaunched.loadTimerState(sessions: [session])
        #expect(relaunched.activeSession?.isPaused == true)
    }

    @Test("Stopping logs the time worked, without pauses or what was already logged")
    func stopLogsWorkedTime() async throws {
        let container = try ModelContainer(for: Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(container)
        let goal = Goal(title: "Read"), now = Date.now
        let day = Day(start: now.startOfDay() ?? now, end: now.endOfDay() ?? now)
        context.insert(goal); context.insert(day)
        let session = GoalSession(title: "Read", goal: goal, day: day)
        context.insert(session)
        try context.save()
        let manager = SessionTimerManager(goalStore: GoalStore(), modelContext: context)
        defer { manager.clearActiveSession() }

        for round in 1...2 {
            manager.startTimer(for: session)
            try await Task.sleep(for: .seconds(1))
            manager.pauseTimer()
            try await Task.sleep(for: .seconds(2))
            manager.resumeTimer()
            manager.stopTimer(for: session, in: day)
            let entries = session.historicalSessions
            #expect(entries.count == round)
            #expect(entries.allSatisfy { $0.endDate.timeIntervalSince($0.startDate) < 1.8 })
        }
    }
}
