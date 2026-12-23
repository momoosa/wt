//
//  V2AdditionsTests.swift
//  MomentumTests
//
//  Moving a place, the widget's links and Live Activity, and the additions after them.
//

import Testing
import Foundation
import SwiftData
import CoreLocation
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
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)))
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

@MainActor
@Suite("v2 — why a goal is first")
struct RankReasonTests {
    private let goal = UUID()
    private var calendar: Calendar { .current }
    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: hour, minute: minute))!
    }

    private func reason(kind: TargetKind? = nil, behind: Bool = false, moments: [Moment] = [], place: MomentPlace? = nil,
                        now: Date? = nil, usualTime: UsualTime? = nil, usualPlace: MomentPlace? = nil,
                        windDown: Bool = false) -> RankReason? {
        RankReason.top(goalID: goal, theme: .focus, kind: kind, isBehind: behind, moments: moments,
                       context: MomentContext(now: now ?? at(10), place: place), usualTime: usualTime,
                       usualPlace: usualPlace, screenFreeWindDown: windDown, calendar: calendar)
    }

    @Test func placeMomentSaysWhereYouAre() {
        let home = Moment(name: "At home", conditions: [.place(.home)], includedGoals: [goal])
        let r = reason(moments: [home], place: .home)
        #expect(r?.text == "You're at home")
        #expect(r?.place == .home)
    }

    @Test func eitherPlaceNamesTheOneYoureAt() {
        let m = Moment(name: "Home or gym", conditions: [.places([.home, .gym])], includedGoals: [goal])
        #expect(reason(moments: [m], place: .gym)?.place == .gym)
    }

    @Test func otherMomentsUseTheirName() {
        let m = Moment(name: "Mornings", conditions: [.timeWindow(start: 9 * 60, end: 11 * 60, days: [])], includedGoals: [goal])
        let r = reason(moments: [m])
        #expect(r?.text == "Mornings")
        #expect(r?.place == nil)
    }

    @Test func inactiveMomentsAreNoReason() {
        let home = Moment(name: "At home", conditions: [.place(.home)], includedGoals: [goal])
        #expect(reason(moments: [home], place: .work) == nil)
    }

    @Test func momentsForOtherGoalsAreNoReason() {
        let home = Moment(name: "At home", conditions: [.place(.home)], includedGoals: [UUID()])
        #expect(reason(moments: [home], place: .home) == nil)
    }

    @Test func setTimeComesFirst() {
        let home = Moment(name: "At home", conditions: [.place(.home)], includedGoals: [goal])
        let r = reason(kind: .fixedTime(minuteOfDay: 10 * 60, critical: true), moments: [home], place: .home)
        #expect(r?.text == "Set for 10:00")
    }

    @Test func usualPlaceWhileThere() {
        #expect(reason(place: .home, usualPlace: .home)?.text == "Usually at home")
        #expect(reason(place: .work, usualPlace: .home) == nil)
    }

    @Test func usualTimeNearIt() {
        let usual = UsualTime(minute: 10 * 60, days: 4, of: 5)
        #expect(reason(now: at(10, 15), usualTime: usual)?.text == "Usually 10:00")
        #expect(reason(now: at(15), usualTime: usual) == nil)
    }

    @Test func behindIsTheLastReason() {
        #expect(reason(behind: true)?.text == "Behind this week")
        #expect(reason() == nil)
    }

    @Test func windDown() {
        #expect(reason(windDown: true)?.text == "Screen-free wind-down")
    }
}

@Suite("v2 — longer daily amount")
struct LongerAmountInsightTests {
    @Test func suggestsTheUsualTimeOnTheNearestFive() {
        let i = InsightEngine.longerAmountInsight(goalTitle: "Read", amount: 10, dayMinutes: [16, 18, 15, 17, 21, 14])
        #expect(i?.change == .setDailyAmount(toMinutes: 15))
        #expect(i?.actionTitle == "Set 15 min")
    }

    @Test func nearestMinuteForShortAmounts() {
        let i = InsightEngine.longerAmountInsight(goalTitle: "Stretch", amount: 5, dayMinutes: [7, 7, 8, 7, 7])
        #expect(i?.change == .setDailyAmount(toMinutes: 7))
    }

    @Test func quietWithAFewLongDays() {
        #expect(InsightEngine.longerAmountInsight(goalTitle: "A", amount: 10, dayMinutes: [25, 25, 10, 10, 10, 10, 10, 25]) == nil)
    }

    @Test func quietJustOver() {
        #expect(InsightEngine.longerAmountInsight(goalTitle: "A", amount: 10, dayMinutes: [11, 11, 11, 11, 11, 11]) == nil)
    }

    @Test func quietWithTooFewDays() {
        #expect(InsightEngine.longerAmountInsight(goalTitle: "A", amount: 10, dayMinutes: [20, 20, 20, 20]) == nil)
    }

    @Test func daysNotDoneDontCount() {
        let i = InsightEngine.longerAmountInsight(goalTitle: "A", amount: 10, dayMinutes: [0, 0, 0, 20, 20, 20, 20, 20])
        #expect(i?.change == .setDailyAmount(toMinutes: 20))
    }
}

@Suite("v2 — goals that keep getting skipped")
struct SkippedInsightTests {
    @Test func asksAfterFourSkips() {
        let i = InsightEngine.skippedInsight(goalTitle: "Run", skipped: 4, planned: 10)
        #expect(i?.change == .rethinkSkipped)
        #expect(i?.weak == "Run was skipped on 4 of the last 10 days")
    }

    @Test func quietWithFewSkips() {
        #expect(InsightEngine.skippedInsight(goalTitle: "Run", skipped: 3, planned: 10) == nil)
    }

    @Test func quietWhenMostDaysWereDone() {
        #expect(InsightEngine.skippedInsight(goalTitle: "Run", skipped: 4, planned: 11) == nil)
    }

    @Test func quietWithNothingPlanned() {
        #expect(InsightEngine.skippedInsight(goalTitle: "Run", skipped: 0, planned: 0) == nil)
    }
}

@Suite("v2 — tomorrow on the day-done card")
struct TomorrowPreviewTests {
    typealias C = TomorrowPreview.Candidate

    @Test func earliestFirstSetTimesWin() {
        let items = TomorrowPreview.items([
            C(title: "Run", fixedMinute: nil, usualMinute: 18 * 60),
            C(title: "Pills", fixedMinute: 8 * 60, usualMinute: 9 * 60),
            C(title: "Read", fixedMinute: nil, usualMinute: 7 * 60 + 30),
        ], weekday: 3)
        #expect(items.map(\.title) == ["Read", "Pills", "Run"])
        #expect(items[1].minute == 8 * 60)
        #expect(TomorrowPreview.line(items) == "Tomorrow: Read 07:30 · Pills 08:00 · Run 18:00")
    }

    @Test func leavesOutGoalsWithoutATime() {
        let items = TomorrowPreview.items([C(title: "Write", fixedMinute: nil, usualMinute: nil)], weekday: 3)
        #expect(items.isEmpty)
        #expect(TomorrowPreview.line(items) == nil)
    }

    @Test func leavesOutGoalsNotOnThatDay() {
        let items = TomorrowPreview.items([C(title: "Gym", fixedMinute: nil, usualMinute: 18 * 60, weekdays: [2, 4])], weekday: 3)
        #expect(items.isEmpty)
    }

    @Test func atMostThree() {
        let many = (0..<5).map { C(title: "G\($0)", fixedMinute: nil, usualMinute: 8 * 60 + $0) }
        #expect(TomorrowPreview.items(many, weekday: 1).count == 3)
    }
}

@Suite("v2 — home Wi-Fi")
struct PlaceWiFiTests {
    private let places: [MomentPlace: SavedPlace] = [
        .home: SavedPlace(latitude: 51.5, longitude: -0.12, radius: 100, wifi: "Flat 4"),
        .work: SavedPlace(latitude: 51.52, longitude: -0.08, radius: 200),
    ]

    @Test func homeWiFiMeansHome() {
        #expect(PlaceStore.onWiFi("Flat 4", of: places) == [.home])
    }

    @Test func otherWiFiMeansNothing() {
        #expect(PlaceStore.onWiFi("Cafe", of: places).isEmpty)
        #expect(PlaceStore.onWiFi(nil, of: places).isEmpty)
        #expect(PlaceStore.onWiFi("", of: places).isEmpty)
    }

    @Test func wiFiCountsEvenWhenGPSIsOff() {
        let far = CLLocation(latitude: 51.6, longitude: -0.3)
        #expect(PlaceStore.inside(far, ssid: "Flat 4", of: places) == [.home])
    }

    @Test func gpsAloneStillWorks() {
        let atWork = CLLocation(latitude: 51.52, longitude: -0.08)
        #expect(PlaceStore.inside(atWork, ssid: nil, of: places) == [.work])
    }

    @Test func placesSavedBeforeWiFiStillLoad() throws {
        let old = #"{"home":{"latitude":51.5,"longitude":-0.12,"radius":100}}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode([String: SavedPlace].self, from: old)
        #expect(decoded["home"]?.wifi == nil)
        #expect(decoded["home"]?.radius == 100)
    }
}
