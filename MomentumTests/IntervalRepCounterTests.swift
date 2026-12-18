//
//  IntervalRepCounterTests.swift
//  MomentumTests
//
//  Counted steps log a rep per tap and finish on the last one.
//

import Testing
import Foundation
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("Interval timer — rep counter")
struct IntervalRepCounterTests {

    private func timer(_ targets: [String?]) -> IntervalTimerManager {
        let sessions = targets.enumerated().map { i, target in
            let interval = Interval(name: "Step \(i)", durationSeconds: 30, orderIndex: i, kind: .work)
            interval.repsTarget = target
            return IntervalSession(interval: interval)
        }
        let t = IntervalTimerManager()
        t.load(sessions: sessions)
        t.start()
        return t
    }

    @Test func targets() {
        typealias C = IntervalTimerManager.Count
        #expect(IntervalTimerManager.count("10") == C(sets: 1, reps: 10))
        #expect(IntervalTimerManager.count("3 × 12") == C(sets: 3, reps: 12))
        #expect(IntervalTimerManager.count("3x12") == C(sets: 3, reps: 12))
        #expect(IntervalTimerManager.count("3 × max") == C(sets: 3, reps: nil))
        #expect(IntervalTimerManager.count("max") == nil)
    }

    @Test("Sets of reps count each rep, set by set")
    func setsOfReps() {
        let t = timer(["2 × 3", nil])
        #expect(t.currentSetLine == "Set 1 of 2" && t.currentRepsTotal == 3)
        t.logRep(); t.logRep()
        #expect(t.currentRepsDone == 2)
        t.logRep()
        #expect(t.currentSetLine == "Set 2 of 2" && t.currentRepsDone == 0)
        #expect(abs(t.currentIntervalProgress - 0.5) < 0.001)
        #expect(t.liveActivitySteps?.current.countUnit == "reps · set 2 of 2")
        t.logRep()
        t.finishSet()
        #expect(t.intervalSessions[0].isCompleted && t.currentIntervalIndex == 1)
        t.stop()
    }

    @Test("Sets without a number of reps count whole sets")
    func setsOnly() {
        let t = timer(["2 × max", nil])
        #expect(t.currentRepsUnit == "sets" && t.currentSetLine == nil)
        t.logRep()
        #expect(t.currentRepsDone == 1)
        t.logRep()
        #expect(t.currentIntervalIndex == 1)
        t.stop()
    }

    @Test("Each tap logs one; the last finishes the step")
    func logsRepsThenAdvances() {
        let t = timer(["3", nil])
        t.logRep(); t.logRep()
        #expect(t.currentRepsDone == 2)
        #expect(t.currentIntervalIndex == 0)
        #expect(abs(t.currentIntervalProgress - 2.0 / 3) < 0.001)
        t.logRep()
        #expect(t.intervalSessions[0].isCompleted)
        #expect(t.currentIntervalIndex == 1)
        t.stop()
    }

    // Steps are 30 s with a 5 s break between them.
    @Test("Time the app spent suspended counts, through several steps")
    func catchesUp() {
        let t = timer([nil, nil, nil, "5", nil])
        let start = Date.now
        t.now = { start }
        t.skipTo(index: 0)
        t.now = { start.addingTimeInterval(45) } // 30 + 5 break + 10 into step 2
        t.catchUp()
        #expect(t.currentIntervalIndex == 1)
        #expect(t.secondsRemaining == 20)
        t.now = { start.addingTimeInterval(3600) }
        t.catchUp()
        #expect(t.currentIntervalIndex == 3) // a counted step waits
        #expect(t.phase == .playing)
        t.stop()
    }

    @Test("Pausing holds the step; stepping while paused stays paused")
    func pauseHolds() {
        let t = timer([nil, nil])
        let start = Date.now
        t.now = { start }
        t.skipTo(index: 0)
        t.now = { start.addingTimeInterval(10) }
        t.pause()
        t.now = { start.addingTimeInterval(500) }
        t.catchUp()
        #expect(t.secondsRemaining == 20)
        t.skipToNext()
        #expect(t.phase == .paused && t.currentIntervalIndex == 1)
        t.resume()
        #expect(t.phase == .playing && t.secondsRemaining == 30)
        t.stop()
    }

    @Test("Live Activity buttons act on the step they were showing")
    func liveActivityButtons() {
        let t = timer([nil, "3", nil])
        let start = Date.now
        t.now = { start }
        t.skipTo(index: 0)
        // The first step ended while suspended: "next" on it lands on the second, not the third.
        t.now = { start.addingTimeInterval(40) }
        t.perform(.next, shownIndex: 0)
        #expect(t.currentIntervalIndex == 1)
        t.perform(.count, shownIndex: 1)
        #expect(t.currentRepsDone == 1)
        #expect(t.liveActivitySteps?.current.countDone == 1)
        t.perform(.previous, shownIndex: 1)
        #expect(t.currentIntervalIndex == 0)
        #expect(t.liveActivitySteps?.next?.name == "Step 1")
        t.stop()
    }

    @Test("A target that isn't a number finishes on one tap")
    func nonNumericIsDone() {
        let t = timer(["max", nil])
        t.logRep()
        #expect(t.intervalSessions[0].isCompleted)
        t.stop()
    }
}
