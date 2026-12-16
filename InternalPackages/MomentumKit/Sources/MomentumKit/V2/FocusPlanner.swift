//
//  FocusPlanner.swift
//  MomentumKit — v2
//
//  README §18 — focus & capacity. A soft focus set, sized by the real week:
//  Focus goals get catch-up, nudges and ranking priority and commit their weekly
//  target; Ticking over goals use spare moments (≈1 session a week, no pressure);
//  Resting goals are paused; critical goals are Always on, outside the count.
//  No hard cap.
//

import Foundation

public enum GoalFocus: String, Codable, CaseIterable, Sendable {
    /// Catch-up, nudges, ranking priority; commits its weekly target.
    case focus
    /// Offered when a moment fits; ≈1 session a week; commits no time.
    case tickingOver
    /// Hidden from Today, excluded from totals; history kept.
    case resting
    /// Critical goals — outside focus and capacity.
    case alwaysOn

    public var label: String {
        switch self {
        // "Focus" on its own means an iOS Focus everywhere the user can see it.
        case .focus: "Priority"
        case .tickingOver: "When there's time"
        case .resting: "Paused"
        case .alwaysOn: "Important"
        }
    }
}

public struct FocusCandidate: Sendable, Hashable {
    public var goalID: UUID
    /// 0 for count / fixed / opportunistic goals.
    public var weeklyTargetMinutes: Int
    public var isImportant: Bool
    public var isCritical: Bool
    public var isOpportunistic: Bool
    public var isBehind: Bool
    public var daysSinceLastSession: Int

    public init(goalID: UUID, weeklyTargetMinutes: Int, isImportant: Bool = false, isCritical: Bool = false,
                isOpportunistic: Bool = false, isBehind: Bool = false, daysSinceLastSession: Int = 0) {
        self.goalID = goalID
        self.weeklyTargetMinutes = weeklyTargetMinutes
        self.isImportant = isImportant
        self.isCritical = isCritical
        self.isOpportunistic = isOpportunistic
        self.isBehind = isBehind
        self.daysSinceLastSession = daysSinceLastSession
    }
}

public enum FocusPlanner {
    /// Committed minutes for a goal in a state (only focus commits time).
    public static func ask(_ c: FocusCandidate, _ state: GoalFocus) -> Int {
        (state == .focus && !c.isCritical) ? c.weeklyTargetMinutes : 0
    }

    public static func load(_ candidates: [FocusCandidate], _ states: [UUID: GoalFocus]) -> Int {
        candidates.reduce(0) { $0 + ask($1, states[$1.goalID] ?? .tickingOver) }
    }

    /// Triage / review suggestion (README §18.3). Deterministic.
    public static func suggest(_ candidates: [FocusCandidate], freeMinutes: Int,
                               maxFocus: Int = 4, fillRatio: Double = 0.8, restAfterDays: Int = 21) -> [UUID: GoalFocus] {
        var states: [UUID: GoalFocus] = [:]
        for c in candidates {
            states[c.goalID] = c.isCritical ? .alwaysOn
                : (c.daysSinceLastSession >= restAfterDays ? .resting : .tickingOver)
        }
        let scored = candidates
            .filter { states[$0.goalID] == .tickingOver && !$0.isOpportunistic }
            .map { c -> (FocusCandidate, Double) in (c, score(c)) }
            // Stable for equal scores: keep the caller's order.
            .enumerated()
            .sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }
            .map(\.element)
        var load = 0, count = 0
        for (c, _) in scored where count < maxFocus {
            guard Double(load + c.weeklyTargetMinutes) <= Double(freeMinutes) * fillRatio else { continue }
            states[c.goalID] = .focus
            load += c.weeklyTargetMinutes
            count += 1
        }
        return states
    }

    public static func score(_ c: FocusCandidate) -> Double {
        (c.isImportant ? 5 : 0) + (c.isBehind ? 1.5 : 0) + Double(min(c.daysSinceLastSession, 14)) / 14
    }

    /// Why a goal landed where it did (README §18.3).
    public static func reason(_ c: FocusCandidate, _ state: GoalFocus) -> String {
        switch state {
        case .alwaysOn: return "Always on Today, never counted"
        case .resting: return c.daysSinceLastSession >= 21 ? "No session in \(c.daysSinceLastSession) days" : "Paused by you"
        case .focus:
            if c.isImportant { return "You marked it important" }
            if c.isBehind { return "Furthest behind" }
            return "No turn for \(c.daysSinceLastSession) days"
        case .tickingOver:
            return c.isOpportunistic ? "Whenever it fits — no target" : "About 1 session a week, no pressure"
        }
    }

    /// Today shows at most this many Catch up badges (most behind focus goals).
    public static let maxCatchUpBadges = 2

    /// "Rest it?" insight window (README §18.5).
    public static func suggestsRest(_ c: FocusCandidate, state: GoalFocus) -> Bool {
        state == .tickingOver && !c.isCritical && (14..<21).contains(c.daysSinceLastSession)
    }

    /// Triage triggers when everything-in-focus asks well over the week (README §18.3).
    public static func needsTriage(_ candidates: [FocusCandidate], freeMinutes: Int) -> Bool {
        let all = Dictionary(uniqueKeysWithValues: candidates.map { ($0.goalID, $0.isCritical ? GoalFocus.alwaysOn : .focus) })
        return candidates.count >= 8 && Double(load(candidates, all)) > 1.5 * Double(freeMinutes)
    }
}
