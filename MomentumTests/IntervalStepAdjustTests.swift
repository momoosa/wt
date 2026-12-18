import Foundation
import Testing
@testable import Momentum
@testable import MomentumKit

@Suite("Timed step controls", .serialized)
@MainActor
struct IntervalStepAdjustTests {
    private func timer(_ durations: [(Int, Interval.Kind)]) -> (IntervalTimerManager, [IntervalSession], Date) {
        let list = IntervalList(name: "Test")
        let intervals = durations.enumerated().map { i, d in
            let it = Interval(name: "Step \(i + 1)", durationSeconds: d.0, orderIndex: i, kind: d.1)
            it.list = list
            return it
        }
        list.intervals = intervals
        let sessions = intervals.map { IntervalSession(interval: $0) }
        let t = IntervalTimerManager()
        let start = Date(timeIntervalSince1970: 1_000_000)
        t.now = { start }
        t.load(sessions: sessions)
        t.start()
        return (t, sessions, start)
    }

    @Test("+15 s lengthens only this step, and the step runs to its new end")
    func addTime() {
        let (t, sessions, start) = timer([(60, .work), (30, .breakTime)])
        t.now = { start.addingTimeInterval(20) }
        t.adjustCurrent(by: 15)
        #expect(t.secondsRemaining == 55)
        #expect(t.currentDuration == 75)
        t.now = { start.addingTimeInterval(70) }
        t.catchUp()
        #expect(t.currentIntervalIndex == 0 && t.secondsRemaining == 5)
        t.now = { start.addingTimeInterval(76) }
        t.catchUp()
        #expect(sessions[0].isCompleted && sessions[0].elapsedSeconds == 75)
        #expect(t.currentIntervalIndex == 1 && t.currentDuration == 30)  // the next step is untouched
    }

    @Test("−15 s never leaves less than 5 s")
    func takeTime() {
        let (t, _, start) = timer([(60, .work)])
        t.now = { start.addingTimeInterval(50) }
        t.adjustCurrent(by: -15)
        #expect(t.secondsRemaining == 5)
        #expect(t.currentDuration == 55)
    }

    @Test("Ending early keeps only the time done")
    func endEarly() {
        let (t, sessions, start) = timer([(30, .breakTime), (60, .work)])
        t.now = { start.addingTimeInterval(12) }
        t.endCurrentEarly()
        #expect(sessions[0].isCompleted && sessions[0].elapsedSeconds == 12)
        #expect(t.currentIntervalIndex == 1)
        #expect(!t.canAdjustCurrent)  // in the break before the next step
    }

    @Test("Paused: time can still be added, and it counts once resumed")
    func paused() {
        let (t, _, start) = timer([(60, .work)])
        t.now = { start.addingTimeInterval(10) }
        t.pause()
        t.adjustCurrent(by: 15)
        #expect(t.secondsRemaining == 65)
        t.now = { start.addingTimeInterval(100) }
        t.resume()
        t.now = { start.addingTimeInterval(160) }
        t.catchUp()
        #expect(t.secondsRemaining == 5)
    }
}

extension IntervalStepAdjustTests {
    @Test("Get ready: +5 waits longer, Start now begins the step at once")
    func getReady() {
        let (t, _, start) = timer([(10, .work), (30, .work)])
        t.now = { start.addingTimeInterval(11) }   // step 1 over, 4 s into the 5 s gap
        t.catchUp()
        #expect(t.phase == .transition && t.transitionSecondsRemaining == 4)
        t.extendTransition(by: 5)
        #expect(t.transitionSecondsRemaining == 9)
        t.now = { start.addingTimeInterval(16) }
        t.catchUp()
        #expect(t.phase == .transition)             // would have started by now without +5
        t.startNow()
        #expect(t.phase == .playing && t.currentIntervalIndex == 1 && t.secondsRemaining == 30)
    }
}
