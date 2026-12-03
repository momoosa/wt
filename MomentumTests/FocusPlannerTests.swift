//
//  FocusPlannerTests.swift
//  MomentumTests
//
//  README §18.9 — 20 sample goals (the Focus & Capacity prototype's data):
//  Always on 1, Focus 4 with load ≤ 0.8 × free, Resting = goals idle ≥ 21 days.
//

import Testing
import Foundation
@testable import MomentumKit

@Suite("Focus planner")
struct FocusPlannerTests {
    /// (target min, done, days since last, important, critical, opportunistic)
    private static let sample: [(String, Int, Int, Int, Bool, Bool, Bool)] = [
        ("run", 90, 30, 2, true, false, false), ("guitar", 60, 0, 9, false, false, false),
        ("med", 0, 0, 0, false, true, false), ("meditate", 70, 40, 0, true, false, false),
        ("spanish", 60, 0, 23, false, false, false), ("read", 105, 45, 1, false, false, false),
        ("kitchen", 50, 20, 1, false, false, false), ("stretch", 21, 6, 3, false, false, false),
        ("physio", 45, 0, 6, true, false, false), ("piano", 60, 0, 31, false, false, false),
        ("journal", 35, 5, 4, false, false, false), ("clean", 60, 0, 8, false, false, false),
        ("side", 180, 30, 5, false, false, false), ("dutch", 35, 0, 17, false, false, false),
        ("walk", 0, 30, 1, false, false, true), ("draw", 40, 0, 26, false, false, false),
        ("nurosym", 90, 30, 2, false, false, false), ("pushups", 30, 10, 2, false, false, false),
        ("admin", 60, 0, 12, false, false, false), ("garden", 20, 0, 15, false, false, false),
    ]
    private static let free = 370   // ~6h 10m

    private static var ids: [String: UUID] = Dictionary(uniqueKeysWithValues: sample.map { ($0.0, UUID()) })

    private var candidates: [FocusCandidate] {
        Self.sample.map { name, target, done, last, important, critical, opportunistic in
            FocusCandidate(goalID: Self.ids[name]!, weeklyTargetMinutes: target, isImportant: important,
                           isCritical: critical, isOpportunistic: opportunistic,
                           isBehind: target > 0 && Double(done) < Double(target) * 0.6 * 0.4,
                           daysSinceLastSession: last)
        }
    }

    @Test func suggestionMatchesTheModel() {
        let states = FocusPlanner.suggest(candidates, freeMinutes: Self.free)
        let count = { (s: GoalFocus) in states.values.filter { $0 == s }.count }
        #expect(count(.alwaysOn) == 1)
        #expect(states[Self.ids["med"]!] == .alwaysOn)
        #expect(count(.focus) == 4)
        #expect(Double(FocusPlanner.load(candidates, states)) <= 0.8 * Double(Self.free))

        let restingNames = Set(Self.sample.filter { $0.3 >= 21 && !$0.5 }.map(\.0))
        let resting = Set(Self.sample.map(\.0).filter { states[Self.ids[$0]!] == .resting })
        #expect(resting == restingNames)
        #expect(resting == ["spanish", "piano", "draw"])

        // Important goals lead; the opportunistic walk never takes a focus slot.
        #expect(states[Self.ids["run"]!] == .focus)
        #expect(states[Self.ids["meditate"]!] == .focus)
        #expect(states[Self.ids["physio"]!] == .focus)
        #expect(states[Self.ids["walk"]!] == .tickingOver)
    }

    @Test func onlyFocusCommitsTime() {
        let run = candidates.first { $0.goalID == Self.ids["run"]! }!
        #expect(FocusPlanner.ask(run, .focus) == 90)
        #expect(FocusPlanner.ask(run, .tickingOver) == 0)
        #expect(FocusPlanner.ask(run, .resting) == 0)
        let med = candidates.first { $0.goalID == Self.ids["med"]! }!
        #expect(FocusPlanner.ask(med, .focus) == 0)
    }

    @Test func triageTriggers() {
        // Everything in focus asks ~18h against ~6h free, with 20 goals.
        #expect(FocusPlanner.needsTriage(candidates, freeMinutes: Self.free))
        #expect(!FocusPlanner.needsTriage(Array(candidates.prefix(5)), freeMinutes: Self.free))
        #expect(!FocusPlanner.needsTriage(candidates, freeMinutes: 5000))
    }

    @Test func restSuggestionWindow() {
        let dutch = candidates.first { $0.goalID == Self.ids["dutch"]! }!   // 17 days
        #expect(FocusPlanner.suggestsRest(dutch, state: .tickingOver))
        #expect(!FocusPlanner.suggestsRest(dutch, state: .focus))
        let spanish = candidates.first { $0.goalID == Self.ids["spanish"]! }!  // 23 days
        #expect(!FocusPlanner.suggestsRest(spanish, state: .tickingOver))
    }

    @Test func reasons() {
        let run = candidates.first { $0.goalID == Self.ids["run"]! }!
        #expect(FocusPlanner.reason(run, .focus) == "You marked it important")
        let spanish = candidates.first { $0.goalID == Self.ids["spanish"]! }!
        #expect(FocusPlanner.reason(spanish, .resting) == "No session in 23 days")
        let kitchen = candidates.first { $0.goalID == Self.ids["kitchen"]! }!
        #expect(FocusPlanner.reason(kitchen, .tickingOver) == "About 1 session a week, no pressure")
    }
}
