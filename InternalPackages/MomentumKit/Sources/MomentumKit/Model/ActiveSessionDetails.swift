//
//  ActiveSessionDetails.swift
//  MomentumKit
//
//  Created by Mo Moosa on 20/08/2025.
//


import SwiftUI
import SwiftData

@Observable
public final class ActiveSessionDetails: SessionProgressProvider, Equatable {
    public static func == (lhs: ActiveSessionDetails, rhs: ActiveSessionDetails) -> Bool {
        lhs.id == rhs.id && lhs.isPaused == rhs.isPaused
    }
    
    public private(set) var id: UUID
    /// The original time the session was started (never changes after init)
    public let originalStartDate: Date
    /// The rolling start date used for live elapsed time calculation (reset on each accumulate)
    public private(set) var startDate: Date
    public private(set) var elapsedTime: TimeInterval = 0
    public var currentTime: Date?
    public private(set) var timeText: String?
    public var dailyTarget: TimeInterval = 0 // Timer UI's own target (not GoalSession's stored property)
    public var unifiedTargetValue: Double = 0 // Unified target in native unit
    public var targetUnit: Goal.TargetUnit = .seconds // Unit of the target
    
    /// The current metric value for non-time goals (e.g. step count from HealthKit)
    public var metricValue: Double = 0
    
    /// Protocol conformance: currentValue depends on the target unit.
    /// For time-based goals: live elapsed time. For count/calorie goals: metricValue from HealthKit.
    public var currentValue: Double {
        if targetUnit.isTimeBased {
            // Access tickCount to establish an observation dependency so progress updates each tick
            _ = tickCount
            if isPaused {
                return elapsedTime
            }
            let liveElapsed = elapsedTime + Date().timeIntervalSince(startDate)
            return liveElapsed
        }
        return metricValue
    }
    public var isPaused: Bool = false // Track if the session is currently paused
    public var onTargetReached: (() -> Void)? // Callback when target is reached
    public var onTick: (() -> Void)? // Callback on every timer tick
    public private(set) var tickCount: Int = 0 // Increments every second to trigger UI updates
    private var timer: Timer?
    let timerInterval: TimeInterval = 1.0
    private var hasNotifiedTargetReached = false // Track if we've already sent the notification

    public init(id: UUID, startDate: Date, elapsedTime: TimeInterval, dailyTarget: TimeInterval = 0, originalStartDate: Date? = nil, onTargetReached: (() -> Void)? = nil) {
        self.id = id
        self.originalStartDate = originalStartDate ?? startDate
        self.startDate = startDate
        self.elapsedTime = elapsedTime
        self.dailyTarget = dailyTarget
        self.onTargetReached = onTargetReached
        
        // If we're already past the target when initializing, mark as notified
        if dailyTarget > 0 && elapsedTime >= dailyTarget {
            hasNotifiedTargetReached = true
        }
    }
    
    public func timerText(currentTime: Date = .now) -> String {
        let elapsed = isPaused ? elapsedTime : elapsedTime + currentTime.timeIntervalSince(startDate)
        
        // If we have a daily target, show it in the format "31m 6s/1h 30m"
        if dailyTarget > 0 {
            return elapsed.formattedProgress(target: dailyTarget)
        } else {
            return elapsed.formatted(style: .components)
        }
    }
    
    public func startUITimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: timerInterval, repeats: true) { _ in
            self.tickCount += 1
            withAnimation {
                self.timeText = self.timerText()                
            }
            self.currentTime = Date()
            
            // Check if target was just reached
            if !self.hasNotifiedTargetReached && self.dailyTarget > 0 {
                if self.hasMetDailyTarget {
                    self.hasNotifiedTargetReached = true
                    self.onTargetReached?()
                }
            }
            
            // Call tick callback for external updates (e.g., Live Activity)
            self.onTick?()
        }
    }
    
    public func stopUITimer() {
        timer?.invalidate()
        timer = nil
    }
    
    /// Adjust the start time by a given offset (positive = earlier, negative = later)
    /// Moves the start: a negative offset means it started earlier (more time logged).
    /// While paused the logged time changes directly, since the start isn't counting.
    /// Never leaves less than nothing logged.
    public func adjustStartTime(by offset: TimeInterval, now: Date = .now) {
        if isPaused {
            elapsedTime = max(0, elapsedTime - offset)
        } else {
            startDate = min(startDate.addingTimeInterval(offset), now.addingTimeInterval(elapsedTime))
        }
    }
    
    /// Takes on a state recorded elsewhere: a Live Activity pause or resume, or the
    /// moment a paused session starts again.
    public func sync(elapsedTime: TimeInterval, startDate: Date) {
        self.elapsedTime = elapsedTime
        self.startDate = startDate
    }

    /// Accumulates elapsed time and resets startDate so the timer can be paused.
    public func accumulateElapsedTime() {
        elapsedTime += Date.now.timeIntervalSince(startDate)
        startDate = Date.now
    }

}
