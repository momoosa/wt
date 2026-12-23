//
//  IntervalTimerManager.swift
//  Momentum
//
//  Manages countdown timing through a sequence of intervals within a goal session.
//  Runs alongside SessionTimerManager — this handles the sub-structure (which interval,
//  how many seconds left) while SessionTimerManager tracks overall elapsed time.
//

import Foundation
import SwiftUI
import MomentumKit
import AVFoundation

@Observable
@MainActor
final class IntervalTimerManager {
    
    // MARK: - Public State
    
    enum Phase: Equatable {
        case idle
        case playing
        case paused
        case transition  // Brief rest between intervals
        case completed
    }
    
    /// Current phase of interval playback
    private(set) var phase: Phase = .idle
    
    /// Index of the current interval in the sorted sequence
    private(set) var currentIntervalIndex: Int = 0
    
    /// Seconds remaining in the current interval countdown
    private(set) var secondsRemaining: Int = 0
    /// Seconds added to (or taken off) the step you're on with ±15 s. Gone at the next step.
    private(set) var currentExtraSeconds = 0
    
    /// The ordered list of interval sessions being played
    private(set) var intervalSessions: [IntervalSession] = []
    
    /// Transition countdown (seconds remaining in the rest between intervals)
    private(set) var transitionSecondsRemaining: Int = 0
    
    /// Duration of the transition period between intervals
    let transitionDuration: Int = 5
    /// This gap's length, once "+5" has been tapped.
    private(set) var currentTransitionLength: Int = 5
    
    // MARK: - Callbacks
    
    var onIntervalComplete: ((IntervalSession) -> Void)?
    var onAllIntervalsComplete: (() -> Void)?
    var onPhaseChange: ((Phase) -> Void)?
    /// The step, its count or whether it's running changed (not every second).
    var onStepChange: (() -> Void)?
    
    // MARK: - Computed Properties
    
    var currentIntervalSession: IntervalSession? {
        guard currentIntervalIndex >= 0, currentIntervalIndex < intervalSessions.count else { return nil }
        return intervalSessions[currentIntervalIndex]
    }
    
    var currentInterval: Interval? {
        currentIntervalSession?.interval
    }
    
    var currentIntervalName: String? {
        currentInterval?.name
    }
    
    var currentIntervalKind: Interval.Kind? {
        currentInterval?.kind
    }
    
    /// The current step is a counter ("10 reps"): it waits for Done instead of counting down.
    var currentIsCounter: Bool { currentInterval?.isCounter ?? false }

    /// What a counter step counts: "10" is 10 reps, "3 × 12" is 3 sets of 12 reps, "3 × max"
    /// is 3 sets. nil when nothing is a number ("max"): the step just waits for Done.
    struct Count: Equatable {
        var sets: Int
        /// Reps in each set; nil counts whole sets.
        var reps: Int?

        /// Taps to finish the step.
        var taps: Int { sets * (reps ?? 1) }

        /// Where `done` taps leave you: the set you're on (from 1), and reps logged in it.
        func position(_ done: Int) -> (set: Int, reps: Int) {
            guard let reps else { return (min(done + 1, sets), done) }
            let set = min(done / reps, sets - 1)
            return (set + 1, done - set * reps)
        }
    }

    static func count(_ target: String) -> Count? {
        let parts = target.split(whereSeparator: { $0 == "×" || $0 == "x" || $0 == "X" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let numbers = parts.map { Int($0).flatMap { $0 > 0 ? $0 : nil } }
        switch numbers.count {
        case 1: return numbers[0].map { Count(sets: 1, reps: $0) }
        case 2...: return numbers[0].map { Count(sets: $0, reps: numbers[1]) }
        default: return nil
        }
    }

    var currentCount: Count? { currentInterval?.repsTarget.flatMap(Self.count) }

    /// What the current set counts to: its reps, or the number of sets when only sets count.
    var currentRepsTotal: Int? { currentCount.map { $0.reps ?? $0.sets } }

    /// Taps on the current counter step, across its sets. Stored in the session's
    /// elapsedSeconds, which counter steps otherwise don't use.
    private var currentTaps: Int { currentIsCounter ? (currentIntervalSession?.elapsedSeconds ?? 0) : 0 }

    /// Reps logged in the current set (or sets, when only sets count).
    var currentRepsDone: Int { currentCount?.position(currentTaps).reps ?? currentTaps }

    /// Which set you're on and how many there are, while a step has several sets of reps.
    var currentSet: (number: Int, of: Int)? {
        guard let count = currentCount, count.sets > 1, count.reps != nil else { return nil }
        return (count.position(currentTaps).set, count.sets)
    }

    /// "Set 2 of 3" while a step has several sets of reps.
    var currentSetLine: String? {
        guard let count = currentCount, count.sets > 1, count.reps != nil else { return nil }
        return "Set \(count.position(currentTaps).set) of \(count.sets)"
    }

    var currentRepsUnit: String { currentCount?.reps == nil ? "sets" : "reps" }

    /// Logs one rep (or set). The last rep of a set starts the next; the last of all finishes the step.
    func logRep() {
        guard currentIsCounter, let current = currentIntervalSession else { return }
        guard let count = currentCount else { skipToNext(); return }
        current.elapsedSeconds = min(current.elapsedSeconds + 1, count.taps)
        finishIfDone(current, count)
    }

    /// Takes back the last rep logged on this step, for a mis-tap.
    func undoRep() {
        guard currentIsCounter, let current = currentIntervalSession, current.elapsedSeconds > 0 else { return }
        current.elapsedSeconds -= 1
        HapticFeedbackManager.trigger(.light)
        onStepChange?()
    }

    /// Counts the rest of the current set as done, for when the reps weren't tapped one by one.
    func finishSet() {
        guard currentIsCounter, let current = currentIntervalSession else { return }
        guard let count = currentCount, let reps = count.reps else { logRep(); return }
        current.elapsedSeconds = min((current.elapsedSeconds / reps + 1) * reps, count.taps)
        finishIfDone(current, count)
    }

    private func finishIfDone(_ current: IntervalSession, _ count: Count) {
        if current.elapsedSeconds >= count.taps {
            completeCurrentInterval()
        } else {
            // A firmer tap when a set is finished.
            let setDone = count.reps.map { current.elapsedSeconds % $0 == 0 } ?? false
            HapticFeedbackManager.trigger(setDone ? .medium : .light)
            onStepChange?()
        }
    }

    var totalIntervals: Int {
        intervalSessions.count
    }
    
    var completedIntervals: Int {
        intervalSessions.filter(\.isCompleted).count
    }
    
    /// The current timed step's length, with any time added or taken off.
    var currentDuration: Int { (currentInterval?.durationSeconds ?? 0) + currentExtraSeconds }

    /// ±15 s and the like are only for a timed step that's running or paused, not its break.
    var canAdjustCurrent: Bool { !currentIsCounter && (phase == .playing || phase == .paused) }

    /// Adds or takes off time from the current timed step only. Never leaves less than 5 s.
    func adjustCurrent(by delta: Int) {
        guard canAdjustCurrent else { return }
        catchUp()
        guard canAdjustCurrent else { return }
        let left = max(5, secondsRemaining + delta)
        guard left != secondsRemaining else { return }
        currentExtraSeconds += left - secondsRemaining
        secondsRemaining = left
        if phase == .playing { deadline = now().addingTimeInterval(TimeInterval(left)) }
        HapticFeedbackManager.trigger(.light)
        onStepChange?()
    }

    /// Ends the current timed step now ("Skip rest", "Done early"), keeping only the time
    /// actually spent on it.
    func endCurrentEarly() {
        guard canAdjustCurrent, let current = currentIntervalSession else { return }
        catchUp()
        guard canAdjustCurrent, current === currentIntervalSession else { return }
        current.elapsedSeconds = max(0, currentDuration - secondsRemaining)
        current.isCompleted = true
        onIntervalComplete?(current)
        advanceToNextInterval()
    }

    /// "Start now" in the get-ready gap between steps.
    func startNow() {
        guard phase == .transition else { return }
        finishTransition(at: now(), quiet: false)
        if timer == nil { startTimer() }
    }

    /// "+5" in the get-ready gap: a little longer to get into position.
    func extendTransition(by seconds: Int = 5) {
        guard phase == .transition, let end = deadline else { return }
        deadline = end.addingTimeInterval(TimeInterval(seconds))
        transitionSecondsRemaining += seconds
        currentTransitionLength += seconds
        HapticFeedbackManager.trigger(.light)
        onStepChange?()
    }

    /// How far through the get-ready gap you are (0 to 1).
    var transitionProgress: Double {
        guard currentTransitionLength > 0 else { return 0 }
        return min(1, max(0, 1 - Double(transitionSecondsRemaining) / Double(currentTransitionLength)))
    }

    /// Progress through the current interval (0.0 to 1.0)
    var currentIntervalProgress: Double {
        guard let interval = currentInterval else { return 0 }
        if interval.isCounter {
            guard let taps = currentCount?.taps else { return 0 }
            return Double(currentTaps) / Double(taps)
        }
        let total = currentDuration
        guard total > 0 else { return 0 }
        let elapsed = total - secondsRemaining
        return min(1, max(0, Double(elapsed) / Double(total)))
    }
    
    /// Overall progress through all intervals (0.0 to 1.0)
    var overallProgress: Double {
        guard !intervalSessions.isEmpty else { return 0 }
        
        let totalDuration = intervalSessions.reduce(0) { $0 + ($1.interval?.durationSeconds ?? 0) }
        guard totalDuration > 0 else { return 0 }
        
        var elapsedTotal = 0
        for (index, session) in intervalSessions.enumerated() {
            if session.isCompleted {
                elapsedTotal += session.interval?.durationSeconds ?? 0
            } else if index == currentIntervalIndex {
                elapsedTotal += max(0, min(currentDuration - secondsRemaining, session.interval?.durationSeconds ?? 0))
                break
            }
        }
        
        return Double(elapsedTotal) / Double(totalDuration)
    }
    
    /// Total duration of all intervals in seconds
    var totalDurationSeconds: Int {
        intervalSessions.reduce(0) { $0 + ($1.interval?.durationSeconds ?? 0) }
    }
    
    /// Time remaining across all intervals
    var totalTimeRemaining: TimeInterval {
        var remaining = 0
        for (index, session) in intervalSessions.enumerated() {
            if session.isCompleted { continue }
            if index == currentIntervalIndex {
                remaining += secondsRemaining
            } else {
                remaining += session.interval?.durationSeconds ?? 0
            }
        }
        return TimeInterval(remaining)
    }
    
    var isActive: Bool {
        phase == .playing || phase == .paused || phase == .transition
    }
    
    // MARK: - Private
    
    @ObservationIgnored
    private nonisolated(unsafe) var timer: Timer?

    /// When the running countdown (step or break) ends; nil when paused or on a counter.
    /// Counting against the clock keeps the routine right after the app was suspended.
    @ObservationIgnored
    private(set) var deadline: Date?

    /// The clock, replaceable in tests.
    @ObservationIgnored
    var now: () -> Date = { .now }
    
    deinit {
        timer?.invalidate()
    }
    
    // MARK: - Lifecycle
    
    /// Load intervals from an IntervalListSession and prepare for playback
    func load(from listSession: IntervalListSession) {
        let sorted = (listSession.intervals ?? []).sorted { $0.interval?.orderIndex ?? 0 < $1.interval?.orderIndex ?? 0 }
        intervalSessions = sorted
        currentIntervalIndex = 0
        currentExtraSeconds = 0
        phase = .idle
        
        // Reset all completion states
        for session in sorted {
            session.isCompleted = false
            session.elapsedSeconds = 0
        }
    }
    
    /// Load intervals directly from an array (for previews/testing)
    func load(sessions: [IntervalSession]) {
        intervalSessions = sessions
        currentIntervalIndex = 0
        phase = .idle
    }
    
    // MARK: - Playback Control
    
    func start() {
        guard !intervalSessions.isEmpty else { return }
        
        // Find the first incomplete interval
        if let firstIncomplete = intervalSessions.firstIndex(where: { !$0.isCompleted }) {
            currentIntervalIndex = firstIncomplete
        } else {
            currentIntervalIndex = 0
            // Reset all
            for session in intervalSessions {
                session.isCompleted = false
                session.elapsedSeconds = 0
            }
        }
        
        beginStep(at: now())
        phase = .playing
        onPhaseChange?(.playing)
        startTimer()
        onStepChange?()
        
        HapticFeedbackManager.trigger(.medium)
    }
    
    func pause() {
        catchUp()
        guard phase == .playing || phase == .transition else { return }
        stopTimer()
        deadline = nil
        phase = .paused
        onPhaseChange?(.paused)
        onStepChange?()
    }
    
    func resume() {
        guard phase == .paused else { return }
        phase = .playing
        deadline = currentIsCounter ? nil : now().addingTimeInterval(TimeInterval(secondsRemaining))
        onPhaseChange?(.playing)
        startTimer()
        onStepChange?()
    }
    
    func togglePause() {
        if phase == .paused {
            resume()
        } else if phase == .playing || phase == .transition {
            pause()
        }
    }
    
    func stop() {
        stopTimer()
        deadline = nil
        phase = .idle
        onPhaseChange?(.idle)
        onStepChange?()
    }
    
    /// Stops and forgets the loaded routine, so the next goal doesn't inherit its steps.
    func unload() {
        guard !intervalSessions.isEmpty || phase != .idle else { return }
        intervalSessions = []
        currentIntervalIndex = 0
        currentExtraSeconds = 0
        secondsRemaining = 0
        stop()
    }

    /// Skip to the next interval
    func skipToNext() {
        guard currentIntervalIndex < intervalSessions.count else { return }
        
        // Mark current as completed
        if let current = currentIntervalSession {
            current.isCompleted = true
            current.elapsedSeconds = current.interval?.durationSeconds ?? 0
            onIntervalComplete?(current)
        }
        
        advanceToNextInterval()
    }
    
    /// Skip to a specific interval by index
    func skipTo(index targetIndex: Int) {
        guard targetIndex >= 0, targetIndex < intervalSessions.count else { return }
        
        // Mark all intervals before target as completed
        for i in 0..<targetIndex {
            intervalSessions[i].isCompleted = true
            intervalSessions[i].elapsedSeconds = intervalSessions[i].interval?.durationSeconds ?? 0
        }
        
        // Reset target and all after it
        for i in targetIndex..<intervalSessions.count {
            intervalSessions[i].isCompleted = false
            intervalSessions[i].elapsedSeconds = 0
        }
        
        currentIntervalIndex = targetIndex
        playFromCurrentStep()
        
        HapticFeedbackManager.trigger(.medium)
    }
    
    /// Skip back to the previous interval
    func skipToPrevious() {
        guard currentIntervalIndex > 0 else {
            // Restart current interval
            currentIntervalSession?.elapsedSeconds = 0
            playFromCurrentStep()
            return
        }
        
        // Un-complete previous interval
        let prevIndex = currentIntervalIndex - 1
        let prevSession = intervalSessions[prevIndex]
        prevSession.isCompleted = false
        prevSession.elapsedSeconds = 0
        
        currentIntervalIndex = prevIndex
        playFromCurrentStep()
    }

    /// Restarts the current step's countdown. A paused routine stays paused.
    private func playFromCurrentStep() {
        beginStep(at: now())
        if phase == .paused {
            deadline = nil
        } else if phase != .playing {
            phase = .playing
            onPhaseChange?(.playing)
            startTimer()
        }
        onStepChange?()
    }

    private func beginStep(at start: Date) {
        currentExtraSeconds = 0
        let seconds = currentInterval?.durationSeconds ?? 0
        secondsRemaining = seconds
        deadline = currentIsCounter ? nil : start.addingTimeInterval(TimeInterval(seconds))
    }
    
    // MARK: - Timer
    
    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }
    
    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
    
    private func tick() {
        let before = phase == .transition ? transitionSecondsRemaining : secondsRemaining
        let step = currentIntervalIndex, was = phase
        catchUp()
        // Haptic at 3, 2, 1
        let left = phase == .transition ? transitionSecondsRemaining : secondsRemaining
        if step == currentIntervalIndex, was == phase, left != before, (1...3).contains(left) {
            HapticFeedbackManager.trigger(.light)
        }
    }

    /// Brings the routine up to the current time, through every step that ended
    /// since the last look. Counter steps hold until the user finishes them.
    func catchUp() {
        catchUp(to: now())
    }

    private func catchUp(to time: Date) {
        // Timers can fire a touch early; don't wait another second for the last bit.
        while let end = deadline, end.timeIntervalSince(time) < 0.3 {
            if phase == .playing {
                completeCurrentInterval(at: end, quiet: time.timeIntervalSince(end) > 2)
            } else if phase == .transition {
                finishTransition(at: end, quiet: time.timeIntervalSince(end) > 2)
            } else {
                return
            }
        }
        guard let end = deadline else { return }
        let left = max(0, Int(end.timeIntervalSince(time).rounded()))
        if phase == .transition {
            transitionSecondsRemaining = left
        } else if phase == .playing {
            secondsRemaining = left
            if let current = currentIntervalSession, current.interval != nil {
                current.elapsedSeconds = max(0, currentDuration - left)
            }
        }
    }
    
    private func completeCurrentInterval(at end: Date? = nil, quiet: Bool = false) {
        guard let current = currentIntervalSession else { return }
        
        current.isCompleted = true
        if !(current.interval?.isCounter ?? false) { current.elapsedSeconds = currentDuration }
        onIntervalComplete?(current)
        
        // End of a step: a clear double tap, distinct from the start buzz.
        if !quiet { HapticFeedbackManager.trigger(.success) }
        
        advanceToNextInterval(at: end, haptic: false)
    }
    
    private func advanceToNextInterval(at start: Date? = nil, haptic: Bool = true) {
        currentExtraSeconds = 0
        let nextIndex = currentIntervalIndex + 1
        
        if nextIndex >= intervalSessions.count {
            // All intervals complete
            stopTimer()
            deadline = nil
            phase = .completed
            onPhaseChange?(.completed)
            onStepChange?()
            onAllIntervalsComplete?()
            HapticFeedbackManager.trigger(.success)
            return
        }
        
        // Start transition period before next interval. The next step shows its full
        // time (and an empty bar) during the break rather than the last step's 0:00.
        currentIntervalIndex = nextIndex
        secondsRemaining = currentIntervalSession?.interval?.durationSeconds ?? 0
        // Skipped while paused: wait on the next step instead of starting its break.
        if phase == .paused {
            onStepChange?()
            return
        }
        // A rest needs no "get ready": it starts straight away.
        guard gap(before: nextIndex) > 0 else {
            if timer == nil { startTimer() }
            finishTransition(at: start ?? now(), quiet: true)
            if haptic { HapticFeedbackManager.trigger(.medium) }
            return
        }
        transitionSecondsRemaining = transitionDuration
        currentTransitionLength = transitionDuration
        deadline = (start ?? now()).addingTimeInterval(TimeInterval(transitionDuration))
        phase = .transition
        onPhaseChange?(.transition)
        if timer == nil { startTimer() }
        onStepChange?()
        
        if haptic { HapticFeedbackManager.trigger(.medium) }
    }
    
    /// Seconds of "get ready" before the step at `index`: none before a rest.
    func gap(before index: Int) -> Int {
        guard intervalSessions.indices.contains(index) else { return transitionDuration }
        return intervalSessions[index].interval?.kind == .breakTime ? 0 : transitionDuration
    }

    private func finishTransition(at start: Date, quiet: Bool) {
        beginStep(at: start)
        phase = .playing
        onPhaseChange?(.playing)
        onStepChange?()
        
        // The break is over: a firm buzz as the next step starts.
        if !quiet { HapticFeedbackManager.trigger(.heavy) }
    }

    // MARK: - Saving and restoring

    /// Where the routine is, for picking it up after the app was closed.
    struct Saved: Codable, Equatable {
        enum Phase: String, Codable { case playing, paused, transition, completed }
        var sessionID: UUID
        var phase: Phase
        var index: Int
        var deadline: Date?
        var secondsRemaining: Int
        var done: [Bool]
        var counts: [Int]
        var savedAt: Date
        /// The session's timed total when this was saved, to tell how much it ran since.
        var sessionElapsed: TimeInterval
        /// ±15 s on the step it was on (absent in older saves).
        var extra: Int?
    }

    func saved(sessionID: UUID, sessionElapsed: TimeInterval) -> Saved? {
        let saved: Saved.Phase
        switch phase {
        case .idle: return nil
        case .playing: saved = .playing
        case .paused: saved = .paused
        case .transition: saved = .transition
        case .completed: saved = .completed
        }
        return Saved(sessionID: sessionID, phase: saved, index: currentIntervalIndex, deadline: deadline,
                     secondsRemaining: secondsRemaining, done: intervalSessions.map(\.isCompleted),
                     counts: intervalSessions.map(\.elapsedSeconds), savedAt: now(), sessionElapsed: sessionElapsed,
                     extra: currentExtraSeconds)
    }

    /// Puts the routine back where it was, moved on by however long the session has run
    /// since. False when the routine has changed and can't be matched up.
    @discardableResult
    func restore(_ saved: Saved, sessions: [IntervalSession], sessionElapsed: TimeInterval, isPaused: Bool) -> Bool {
        guard !sessions.isEmpty, saved.done.count == sessions.count, saved.counts.count == sessions.count,
              sessions.indices.contains(saved.index) else { return false }
        stopTimer()
        intervalSessions = sessions
        for (i, session) in sessions.enumerated() {
            session.isCompleted = saved.done[i]
            session.elapsedSeconds = saved.counts[i]
        }
        currentIntervalIndex = saved.index
        currentExtraSeconds = saved.extra ?? 0
        secondsRemaining = saved.secondsRemaining
        deadline = nil
        let time = now()
        switch saved.phase {
        case .completed:
            phase = .completed
        case .paused:
            phase = .paused
            if !isPaused { resume() }
        case .playing, .transition:
            phase = saved.phase == .playing ? .playing : .transition
            // Time the session was paused doesn't count towards the step.
            let ran = max(0, sessionElapsed - saved.sessionElapsed)
            let idle = max(0, time.timeIntervalSince(saved.savedAt) - ran)
            deadline = saved.deadline?.addingTimeInterval(idle)
            catchUp(to: time)
            if isPaused { pause() } else if isActive { startTimer() }
        }
        onPhaseChange?(phase)
        onStepChange?()
        return true
    }

    // MARK: - Alerts while the phone is locked

    struct Alert: Equatable {
        var date: Date
        var title: String
        var body: String
    }

    /// When each coming step ends, up to the next one that waits for the user.
    func upcomingAlerts(limit: Int = 20) -> [Alert] {
        guard let deadline, phase == .playing || phase == .transition else { return [] }
        var alerts: [Alert] = []
        var index = currentIntervalIndex
        var end = deadline
        if phase == .transition {
            guard let interval = currentInterval, !interval.isCounter else { return [] }
            end = deadline.addingTimeInterval(TimeInterval(interval.durationSeconds))
        }
        while alerts.count < limit, intervalSessions.indices.contains(index),
              let interval = intervalSessions[index].interval {
            guard intervalSessions.indices.contains(index + 1), let next = intervalSessions[index + 1].interval else {
                alerts.append(Alert(date: end, title: "\(interval.name) done", body: "That's the whole routine."))
                break
            }
            let amount = next.isCounter ? (next.repsTarget.map { EditorFormat.reps($0) } ?? "")
                                        : EditorFormat.seconds(next.durationSeconds)
            alerts.append(Alert(date: end, title: "\(interval.name) done",
                                body: "Next: \(next.name)\(amount.isEmpty ? "" : " · \(amount)")"))
            if next.isCounter { break }
            index += 1
            end = end.addingTimeInterval(TimeInterval(gap(before: index) + next.durationSeconds))
        }
        return alerts
    }

    // MARK: - Live Activity

    /// Carries out a Live Activity button. `index` is the step it was showing.
    func perform(_ action: IntervalStepAction, shownIndex index: Int) {
        catchUp()
        guard isActive else { return }
        switch action {
        case .previous:
            skipToPrevious()
        case .next:
            // Already moved past the step that was on screen: that was the "next".
            if currentIntervalIndex <= index { skipToNext() } else { onStepChange?() }
        case .count:
            if currentIntervalIndex == index { logRep() } else { onStepChange?() }
        }
    }

    /// The current step and the one after it, for the Live Activity.
    var liveActivitySteps: (current: MomentumWidgetAttributes.Step, next: MomentumWidgetAttributes.Step?)? {
        guard isActive, let current = step(at: currentIntervalIndex) else { return nil }
        if phase == .transition, let deadline {
            var pause = current
            pause.isBreak = true
            pause.duration = TimeInterval(currentTransitionLength)
            pause.remaining = TimeInterval(transitionSecondsRemaining)
            pause.startsAt = deadline.addingTimeInterval(-TimeInterval(currentTransitionLength))
            pause.endsAt = deadline
            return (pause, step(at: currentIntervalIndex, startingAt: deadline))
        }
        var running = current
        if running.isCounter == false { running.duration = TimeInterval(currentDuration) }
        running.remaining = TimeInterval(secondsRemaining)
        if let deadline {
            running.startsAt = deadline.addingTimeInterval(-running.duration)
            running.endsAt = deadline
        }
        let next = deadline.flatMap {
            step(at: currentIntervalIndex + 1, startingAt: $0.addingTimeInterval(TimeInterval(gap(before: currentIntervalIndex + 1))))
        }
        return (running, next)
    }

    private func step(at index: Int, startingAt start: Date? = nil) -> MomentumWidgetAttributes.Step? {
        guard intervalSessions.indices.contains(index), let interval = intervalSessions[index].interval else { return nil }
        let seconds = TimeInterval(interval.durationSeconds)
        let runs = !interval.isCounter
        let count = interval.repsTarget.flatMap(Self.count)
        let taps = interval.isCounter ? intervalSessions[index].elapsedSeconds : 0
        return .init(name: interval.name, index: index, total: intervalSessions.count,
                     startsAt: runs ? start : nil, endsAt: runs ? start?.addingTimeInterval(seconds) : nil,
                     duration: seconds, remaining: seconds, isCounter: interval.isCounter,
                     countDone: count.map { $0.position(taps).reps } ?? taps,
                     countTotal: count.map { $0.reps ?? $0.sets },
                     countUnit: count.map { c in
                         guard let _ = c.reps, c.sets > 1 else { return c.reps == nil ? "sets" : "reps" }
                         return "reps · set \(c.position(taps).set) of \(c.sets)"
                     } ?? "reps")
    }
}
