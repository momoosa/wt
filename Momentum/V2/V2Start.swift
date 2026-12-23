//
//  V2Start.swift
//  Momentum — v2 design
//
//  What every start does, wherever it comes from (the play button, Siri,
//  Shortcuts): a skipped or set-aside goal comes back, Momentum learns where
//  the goal happens, the nudge counts as answered, and a tick goal logs a tick
//  instead of starting a timer. The caller then starts the timer (or not).
//

import Foundation
import SwiftData
import MomentumKit

@MainActor
enum V2Start {
    enum Outcome: Equatable {
        /// A tick goal: one tick was logged; there's no timer.
        case ticked
        /// Start (or stop) the timer as usual.
        case timer
    }

    /// `isRunning`: this session's timer is already going (so this tap stops it).
    @discardableResult
    static func prepare(_ session: GoalSession, isRunning: Bool, context: ModelContext) -> Outcome {
        if session.status == .skipped { session.status = .active }
        if let goalID = session.goal?.id {
            LaterStore.shared.set(nil, for: goalID)
            if !isRunning { PlaceStore.shared.recordStart(goalID: goalID) }
            NudgeLedger.shared.resolve(goalID: goalID, outcome: .started)
        }
        if let goal = session.goal, goal.isTickGoal {
            V2Tick.log(session, context: context)
            return .ticked
        }
        try? context.save()
        return .timer
    }
}
