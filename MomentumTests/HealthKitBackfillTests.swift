//
//  HealthKitBackfillTests.swift
//  MomentumTests
//
//  Health data recorded on a day the app was never opened should still reach that day.
//

import Testing
import Foundation
import SwiftData
import HealthKit
@testable import Momentum
@testable import MomentumKit

/// A Health store holding mindful time per day.
private final class FakeHealthStore: HealthKitManaging {
    /// Seconds of external mindful time, keyed by the start of the day.
    var mindful: [Date: TimeInterval] = [:]
    var steps: [Date: Double] = [:]

    var isHealthKitAvailable: Bool { true }
    func isAuthorized(for metric: HealthKitMetric) -> Bool { true }
    func requestAuthorization(for metrics: [HealthKitMetric]) async throws {}

    private func total<V: AdditiveArithmetic>(_ values: [Date: V], from start: Date, to end: Date) -> V {
        values.filter { $0.key >= Calendar.current.startOfDay(for: start) && $0.key <= end }
            .values.reduce(.zero, +)
    }

    func fetchDuration(for metric: HealthKitMetric, from startDate: Date, to endDate: Date) async throws -> TimeInterval {
        total(mindful, from: startDate, to: endDate)
    }
    func fetchTodayDuration(for metric: HealthKitMetric) async throws -> TimeInterval {
        total(mindful, from: .now, to: .now)
    }
    func fetchCount(for metric: HealthKitMetric, from startDate: Date, to endDate: Date) async throws -> Double {
        total(steps, from: startDate, to: endDate)
    }
    func fetchTodayCount(for metric: HealthKitMetric) async throws -> Double {
        total(steps, from: .now, to: .now)
    }
    func observeMetric(_ metric: HealthKitMetric, onChange: @escaping (TimeInterval) -> Void) throws -> HKObserverQuery {
        fatalError("Not used")
    }
    func stopObserving(_ query: HKObserverQuery) {}
    func fetchSamples(for metric: HealthKitMetric, from startDate: Date, to endDate: Date) async throws -> [HealthKitSample] {
        try await fetchExternalSamples(for: metric, from: startDate, to: endDate)
    }
    func fetchExternalDuration(for metric: HealthKitMetric, from startDate: Date, to endDate: Date) async throws -> TimeInterval {
        total(mindful, from: startDate, to: endDate)
    }
    func fetchExternalSamples(for metric: HealthKitMetric, from startDate: Date, to endDate: Date) async throws -> [HealthKitSample] {
        mindful.filter { $0.key >= Calendar.current.startOfDay(for: startDate) && $0.key <= endDate }.map { day, seconds in
            let start = day.addingTimeInterval(9 * 3600)
            return HealthKitSample(id: "mindful-\(day.timeIntervalSince1970)", startDate: start,
                                   endDate: start.addingTimeInterval(seconds), duration: seconds,
                                   metric: metric, sourceName: "Calm")
        }
    }
    func writeSession(metric: HealthKitMetric, startDate: Date, endDate: Date) async throws -> String { "" }
}

@MainActor
@Suite("HealthKit backfill")
struct HealthKitBackfillTests {

    private func makeContext() throws -> ModelContext {
        let schema = Schema([Day.self, GoalSession.self, HistoricalSession.self, Goal.self, GoalTag.self,
                             ChecklistItemSession.self, IntervalListSession.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        return ModelContext(container)
    }

    private func startOfDay(daysAgo: Int) -> Date {
        let today = Calendar.current.startOfDay(for: .now)
        return Calendar.current.date(byAdding: .day, value: -daysAgo, to: today)!
    }

    private func day(_ context: ModelContext, daysAgo: Int) throws -> Day? {
        let id = startOfDay(daysAgo: daysAgo).yearMonthDayID(with: .current)
        return try context.fetch(FetchDescriptor<Day>(predicate: #Predicate { $0.id == id })).first
    }

    private func meditationGoal(_ context: ModelContext) -> Goal {
        let goal = Goal(title: "Meditate", healthKitMetric: .mindfulMinutes, healthKitSyncEnabled: true)
        goal.targetUnit = .seconds
        context.insert(goal)
        return goal
    }

    @Test("A mindful session from a day the app wasn't opened lands on that day")
    func missedDayIsCreatedWithItsHealthTime() async throws {
        let context = try makeContext()
        let goal = meditationGoal(context)
        let store = FakeHealthStore()
        store.mindful[startOfDay(daysAgo: 1)] = 600
        let service = HealthKitSyncService(healthKitManager: store)

        await service.backfillRecentDays(for: [goal], modelContext: context)

        let yesterday = try #require(try day(context, daysAgo: 1))
        let session = try #require(yesterday.sessions?.first { $0.goal?.id == goal.id })
        #expect(session.healthKitTime == 600)
    }

    @Test("Days with no Health data aren't created")
    func emptyDaysAreSkipped() async throws {
        let context = try makeContext()
        let goal = meditationGoal(context)
        let store = FakeHealthStore()
        store.mindful[startOfDay(daysAgo: 3)] = 300
        let service = HealthKitSyncService(healthKitManager: store)

        await service.backfillRecentDays(for: [goal], modelContext: context)

        #expect(try day(context, daysAgo: 1) == nil)
        #expect(try day(context, daysAgo: 2) == nil)
        #expect(try day(context, daysAgo: 3) != nil)
    }

    @Test("An existing past day's session picks up Health time recorded later")
    func existingDayIsRefreshed() async throws {
        let context = try makeContext()
        let goal = meditationGoal(context)
        let start = startOfDay(daysAgo: 2)
        let existing = Day(start: start, end: start.endOfDay() ?? start)
        context.insert(existing)
        let session = GoalSession(title: goal.title, goal: goal, day: existing)
        context.insert(session)
        try context.save()

        let store = FakeHealthStore()
        store.mindful[start] = 900
        let service = HealthKitSyncService(healthKitManager: store)

        await service.backfillRecentDays(for: [goal], modelContext: context)

        #expect(session.healthKitTime == 900)
        #expect(existing.sessions?.filter { $0.goal?.id == goal.id }.count == 1)
    }

    @Test("Archived goals aren't backfilled")
    func archivedGoalsAreSkipped() async throws {
        let context = try makeContext()
        let goal = meditationGoal(context)
        goal.status = .archived
        let store = FakeHealthStore()
        store.mindful[startOfDay(daysAgo: 1)] = 600
        let service = HealthKitSyncService(healthKitManager: store)

        await service.backfillRecentDays(for: [goal], modelContext: context)

        #expect(try day(context, daysAgo: 1) == nil)
    }

    @Test("A past day's step count is that day's, not today's")
    func pastStepsUseThatDaysCount() async throws {
        let context = try makeContext()
        let goal = Goal(title: "Walk", healthKitMetric: .stepCount, healthKitSyncEnabled: true)
        goal.targetUnit = .steps
        context.insert(goal)
        let store = FakeHealthStore()
        store.steps[startOfDay(daysAgo: 1)] = 4_000
        store.steps[startOfDay(daysAgo: 0)] = 9_000
        let service = HealthKitSyncService(healthKitManager: store)

        await service.backfillRecentDays(for: [goal], modelContext: context)

        let yesterday = try #require(try day(context, daysAgo: 1))
        let session = try #require(yesterday.sessions?.first { $0.goal?.id == goal.id })
        #expect(session.currentValue == 4_000)
    }
}
