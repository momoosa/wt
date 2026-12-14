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
        #expect(IntervalTimerManager.countTarget("10") == 10)
        #expect(IntervalTimerManager.countTarget("3 × 12") == 3)
        #expect(IntervalTimerManager.countTarget("max") == nil)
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

    @Test("A target that isn't a number finishes on one tap")
    func nonNumericIsDone() {
        let t = timer(["max", nil])
        t.logRep()
        #expect(t.intervalSessions[0].isCompleted)
        t.stop()
    }
}
