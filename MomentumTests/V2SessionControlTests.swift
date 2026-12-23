//
//  V2SessionControlTests.swift
//  MomentumTests
//
//  Sessions started and stopped outside the app, routines surviving a relaunch and the
//  locked phone, undo, and Pro.
//

import Testing
import Foundation
import SwiftData
import StoreKit
import StoreKitTest
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("v2 — timer outside the app, routines, undo, Pro", .serialized)
struct V2SessionControlTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func defaults() -> UserDefaults {
        let name = "test-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    private func context() throws -> ModelContext {
        ModelContext(try ModelContainer(for: Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)))
    }

    private func makeSession(_ title: String, in context: ModelContext, day: Day? = nil) -> GoalSession {
        let goal = Goal(title: title)
        goal.targetUnit = .seconds
        goal.unifiedDailyTarget = 1800
        let begin = Calendar.current.startOfDay(for: .now)
        let day = day ?? Day(start: begin, end: begin.addingTimeInterval(86_400))
        let session = GoalSession(title: title, goal: goal, day: day)
        context.insert(goal); context.insert(day); context.insert(session)
        return session
    }

    // MARK: Store

    @Test("Stop, start and stop again keeps both runs")
    func twoRuns() throws {
        let store = try #require(SessionTimerStore(defaults: defaults()))
        store.start("A", logged: 60, now: start)
        store.stop(now: start.addingTimeInterval(100))
        store.start("A", logged: 60, now: start.addingTimeInterval(200))
        #expect(store.elapsed == 160) // counts on from the run that isn't saved yet
        store.stop(now: start.addingTimeInterval(250))
        let runs = store.takeStoppedRuns()
        #expect(runs.map(\.total) == [160, 210])
        #expect(runs.map(\.endedAt) == [start.addingTimeInterval(100), start.addingTimeInterval(250)])
        #expect(store.takeStoppedRuns().isEmpty)
        #expect(store.currentSessionID == nil)
    }

    @Test("Starting another goal ends the first one instead of losing it")
    func switching() throws {
        let store = try #require(SessionTimerStore(defaults: defaults()))
        store.start("A", logged: 0, now: start)
        store.start("B", logged: 0, now: start.addingTimeInterval(300))
        #expect(store.currentSessionID == "B")
        #expect(store.takeStoppedRuns() == [StoppedRun(sessionID: "A", total: 300, endedAt: start.addingTimeInterval(300))])
    }

    @Test("A stop left by an older version is still picked up")
    func legacyStop() throws {
        let d = defaults()
        d.set("A", forKey: "StoppedSessionIDV1")
        d.set(120.0, forKey: "ActiveSessionElapsedTimeV1")
        let store = try #require(SessionTimerStore(defaults: d))
        #expect(store.takeStoppedRuns(now: start) == [StoppedRun(sessionID: "A", total: 120, endedAt: start)])
        #expect(d.string(forKey: "StoppedSessionIDV1") == nil)
    }

    @Test("Logged runs keep their own times and add up once")
    func logging() throws {
        let context = try context()
        let session = makeSession("Read", in: context)
        let manager = SessionTimerManager(goalStore: GoalStore(), modelContext: context)
        let id = session.id.uuidString
        let end = Calendar.current.startOfDay(for: .now).addingTimeInterval(3600)
        manager.log(StoppedRun(sessionID: id, total: 100, endedAt: end))
        manager.log(StoppedRun(sessionID: id, total: 250, endedAt: end.addingTimeInterval(400)))
        let entries = session.historicalSessions.sorted { $0.startDate < $1.startDate }
        #expect(entries.map { $0.endDate.timeIntervalSince($0.startDate).rounded() } == [100, 150])
        #expect(entries.map(\.endDate) == [end, end.addingTimeInterval(400)])
        #expect(abs(session.elapsedTime - 250) < 0.5)
    }

    // MARK: Control Center

    @Test("Starts Today's first goal that's still open")
    func nextSession() throws {
        let context = try context()
        let a = makeSession("A", in: context)
        let b = makeSession("B", in: context, day: a.day)
        let order = [b, a].compactMap { $0.goal?.id.uuidString }
        #expect(SessionControlSource.next(in: context, order: order)?.sessionID == b.id.uuidString)
        b.markedComplete = true
        #expect(SessionControlSource.next(in: context, order: order)?.sessionID == a.id.uuidString)
    }

    @Test("Makes today's session when the app hasn't been opened yet")
    func createsSession() throws {
        let context = try context()
        let goal = Goal(title: "Early")
        goal.targetUnit = .seconds
        goal.unifiedDailyTarget = 600
        context.insert(goal)
        let next = try #require(SessionControlSource.next(in: context, order: []))
        let sessions = try context.fetch(FetchDescriptor<GoalSession>())
        #expect(sessions.map(\.id.uuidString) == [next.sessionID])
    }

    // MARK: Routines

    private func steps(_ reps: [String?]) -> [IntervalSession] {
        reps.enumerated().map { i, target in
            let interval = Interval(name: "Step \(i)", durationSeconds: 30, orderIndex: i, kind: .work)
            interval.repsTarget = target
            return IntervalSession(interval: interval)
        }
    }

    @Test("A routine picks up where it would have been")
    func restores() throws {
        let sessions = steps([nil, nil, nil])
        let timer = IntervalTimerManager()
        timer.now = { self.start }
        timer.load(sessions: sessions); timer.start()
        timer.now = { self.start.addingTimeInterval(10) }
        let saved = try #require(timer.saved(sessionID: UUID(), sessionElapsed: 10))
        timer.stop()

        // Ran on for 45 s with the app closed: step 1 (20 left), break (5), 20 into step 2.
        let again = IntervalTimerManager()
        again.now = { self.start.addingTimeInterval(55) }
        #expect(again.restore(saved, sessions: sessions, sessionElapsed: 55, isPaused: false))
        #expect(again.currentIntervalIndex == 1)
        #expect(again.secondsRemaining == 10)
        #expect(sessions[0].isCompleted)
        again.stop()
    }

    @Test("Time spent paused doesn't move the routine on")
    func restoresPaused() throws {
        let sessions = steps([nil, nil])
        let timer = IntervalTimerManager()
        timer.now = { self.start }
        timer.load(sessions: sessions); timer.start()
        let saved = try #require(timer.saved(sessionID: UUID(), sessionElapsed: 0))
        timer.stop()
        let again = IntervalTimerManager()
        again.now = { self.start.addingTimeInterval(1000) } // ran 10 s, then paused
        #expect(again.restore(saved, sessions: sessions, sessionElapsed: 10, isPaused: true))
        #expect(again.phase == .paused)
        #expect(again.currentIntervalIndex == 0)
        #expect(again.secondsRemaining == 20)
        #expect(!again.restore(saved, sessions: steps([nil]), sessionElapsed: 10, isPaused: true)) // edited since
        again.stop()
    }

    @Test("Alerts cover each step up to one that waits for you")
    func alerts() {
        let timer = IntervalTimerManager()
        timer.now = { self.start }
        timer.load(sessions: steps([nil, nil, "8", nil])); timer.start()
        let alerts = timer.upcomingAlerts()
        #expect(alerts.map { $0.date.timeIntervalSince(start) } == [30, 65])
        #expect(alerts.last?.body == "Next: Step 2 · 8 reps")
        timer.pause()
        #expect(timer.upcomingAlerts().isEmpty)
        timer.stop()
    }

    // MARK: Watch, undo

    @Test("The watch's state survives the trip")
    func watchState() {
        let timer = WatchState.Timer(sessionID: "A", title: "Read", theme: "learn", symbol: "book", elapsed: 60, startedAt: start, target: 600)
        let state = WatchState(today: nil, timer: timer)
        #expect(WatchState(context: state.context) == state)
        #expect(timer.total(at: start.addingTimeInterval(240)) == 300)
        #expect(timer.fraction(at: start.addingTimeInterval(240)) == 0.5)
    }

    @Test("Undo takes back the last tick and reopens the goal")
    func undoTick() throws {
        let context = try context()
        let session = makeSession("Pill", in: context)
        V2Tick.log(session, context: context)
        #expect(V2Tick.count(in: session) == 1 && session.markedComplete)
        V2Tick.undoLast(session, context: context)
        #expect(V2Tick.count(in: session) == 0 && !session.markedComplete)
    }

    // MARK: Pro

    @Test("A verified purchase unlocks Pro straight away")
    func purchase() async throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Momentum.storekit")
        let store = try SKTestSession(contentsOf: url)
        store.disableDialogs = true
        store.clearTransactions()
        // Under xcodebuild the app can't see this test store: no products, no entitlements.
        // Prices, the owned list and refunds have to be checked by running from Xcode.
        let pro = SubscriptionManager.shared
        pro.debugOverride = false
        await pro.refresh()
        #expect(!pro.isSubscribed)
        let bought = try await store.buyProduct(identifier: ProProduct.monthly)
        await pro.complete(.verified(bought))
        #expect(pro.isSubscribed, "Unlocked straight away")
        store.clearTransactions()
        await pro.refresh()
    }
}
