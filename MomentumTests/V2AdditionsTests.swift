//
//  V2AdditionsTests.swift
//  MomentumTests
//
//  Moving a place, the widget's links and Live Activity, and the additions after them.
//

import Testing
import Foundation
import SwiftData
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("v2 — moving a place")
struct PlaceMoveTests {
    private let home = SavedPlace(latitude: 51.5, longitude: -0.12, radius: 100)

    @Test func firstTimeIsNotAMove() {
        #expect(!PlaceStore.isMove(from: nil, to: home))
    }

    @Test func newSizeIsNotAMove() {
        var bigger = home
        bigger.radius = 400
        #expect(!PlaceStore.isMove(from: home, to: bigger))
    }

    @Test func nudgeIsNotAMove() {
        var nudged = home
        nudged.latitude += 0.0002 // about 22 m
        #expect(!PlaceStore.isMove(from: home, to: nudged))
    }

    @Test func newAddressIsAMove() {
        var elsewhere = home
        elsewhere.latitude += 0.01 // about 1.1 km
        #expect(PlaceStore.isMove(from: home, to: elsewhere))
    }

    @Test func removingIsAMove() {
        #expect(PlaceStore.isMove(from: home, to: nil))
    }

    @Test func movingForgetsOnlyThatPlacesStarts() {
        let starts = ["a": ["home", "work", "home"], "b": ["home", "home"], "c": ["gym"]]
        let kept = PlaceStore.starts(starts, forgetting: .home)
        #expect(kept["a"] == ["work"])
        #expect(kept["b"] == nil)
        #expect(kept["c"] == ["gym"])
    }

    @Test func noLongerUsualAfterForgetting() {
        let starts = ["a": ["home", "home", "home", "home"]]
        let before = (starts["a"] ?? []).compactMap(MomentPlace.init)
        #expect(PlaceStore.usual(in: before) == .home)
        let after = (PlaceStore.starts(starts, forgetting: .home)["a"] ?? []).compactMap(MomentPlace.init)
        #expect(PlaceStore.usual(in: after) == nil)
    }
}

@MainActor
@Suite("v2 — widget links and Live Activity")
struct WidgetStartTests {
    private func context() throws -> ModelContext {
        ModelContext(try ModelContainer(for: Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
    }

    @Test func sessionLinkFindsItsSession() throws {
        let ctx = try context()
        let goal = Goal(title: "Read")
        ctx.insert(goal)
        let day = Day(start: .now, end: .now.addingTimeInterval(86_400))
        ctx.insert(day)
        let session = GoalSession(title: "Read", goal: goal, day: day)
        ctx.insert(session)
        #expect(DeepLinkLookup.session(session.id.uuidString, in: [session])?.id == session.id)
    }

    @Test func goalIDFallsBackToTheGoalsSession() throws {
        let ctx = try context()
        let goal = Goal(title: "Read")
        ctx.insert(goal)
        let day = Day(start: .now, end: .now.addingTimeInterval(86_400))
        ctx.insert(day)
        let session = GoalSession(title: "Read", goal: goal, day: day)
        ctx.insert(session)
        #expect(DeepLinkLookup.session(goal.id.uuidString, in: [session])?.id == session.id)
    }

    @Test func unknownIDFindsNothing() throws {
        let ctx = try context()
        let goal = Goal(title: "Read")
        ctx.insert(goal)
        let day = Day(start: .now, end: .now.addingTimeInterval(86_400))
        ctx.insert(day)
        let session = GoalSession(title: "Read", goal: goal, day: day)
        ctx.insert(session)
        #expect(DeepLinkLookup.session(UUID().uuidString, in: [session]) == nil)
    }

    @Test func appTakesOverTheWidgetsLiveActivity() {
        #expect(LiveActivityPick.adopt(sessionID: "b", among: ["a", "b"]) == 1)
    }

    @Test func appStartsItsOwnWhenNoneIsForThisSession() {
        #expect(LiveActivityPick.adopt(sessionID: "c", among: ["a", "b"]) == nil)
        #expect(LiveActivityPick.adopt(sessionID: "c", among: []) == nil)
    }
}
