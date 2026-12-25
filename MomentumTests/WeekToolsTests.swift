//
//  WeekToolsTests.swift
//  MomentumTests
//
//  Travel mode, rest days, the weekly review, the new goal packs and Spotlight entries.
//

import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import Momentum
@testable import MomentumKit

private let london: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/London")!
    c.firstWeekday = 2
    return c
}()

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
    london.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

@Suite("Travel mode rules")
struct TravelRulesTests {
    typealias S = TravelStore.State
    let now = date(2025, 12, 24)

    @Test func asksAfterADayAwayFromHome() {
        let away = S(awaySince: now.addingTimeInterval(-21 * 3600), homeZone: "Europe/London")
        #expect(TravelStore.shouldOffer(away, now: now, zone: "Europe/London", homeSaved: true, atHome: false, affected: 1))
        let justLeft = S(awaySince: now.addingTimeInterval(-3 * 3600), homeZone: "Europe/London")
        #expect(!TravelStore.shouldOffer(justLeft, now: now, zone: "Europe/London", homeSaved: true, atHome: false, affected: 1))
    }

    @Test func asksInAnotherTimeZoneEvenWithoutHomeSaved() {
        let s = S(homeZone: "Europe/London")
        #expect(TravelStore.shouldOffer(s, now: now, zone: "Asia/Dubai", homeSaved: false, atHome: false, affected: 2))
        #expect(!TravelStore.shouldOffer(s, now: now, zone: "Europe/London", homeSaved: false, atHome: false, affected: 2))
    }

    @Test func staysQuietWhenNothingNeedsHomeOrAlreadyAnswered() {
        let s = S(homeZone: "Europe/London")
        #expect(!TravelStore.shouldOffer(s, now: now, zone: "Asia/Dubai", homeSaved: false, atHome: false, affected: 0))
        var declined = s; declined.declined = true
        #expect(!TravelStore.shouldOffer(declined, now: now, zone: "Asia/Dubai", homeSaved: false, atHome: false, affected: 2))
        var on = s; on.isOn = true
        #expect(!TravelStore.shouldOffer(on, now: now, zone: "Asia/Dubai", homeSaved: false, atHome: false, affected: 2))
        #expect(!TravelStore.shouldOffer(s, now: now, zone: "Asia/Dubai", homeSaved: true, atHome: true, affected: 2))
    }

    @Test func comingHomeEndsTheTrip() {
        let s = S(isOn: true, awaySince: now, homeZone: "Asia/Dubai", declined: true)
        #expect(TravelStore.arrived(s, zone: "Europe/London") == S(homeZone: "Europe/London"))
    }

    @Test func timeZoneLearnsHomeAndEndsZoneOnlyTrips() {
        #expect(TravelStore.noting(S(), zone: "Europe/London", homeSaved: false).homeZone == "Europe/London")
        let trip = S(isOn: true, homeZone: "Europe/London")
        #expect(TravelStore.noting(trip, zone: "Europe/London", homeSaved: false).isOn == false)
        // With Home saved, arriving there ends it instead.
        #expect(TravelStore.noting(trip, zone: "Europe/London", homeSaved: true).isOn == true)
        #expect(TravelStore.noting(trip, zone: "Asia/Dubai", homeSaved: false).isOn == true)
    }

    @Test func travellingCountsAsHomeExceptAtWorkOrGym() {
        #expect(TravelStore.effectivePlace(.out, travelling: true) == .home)
        #expect(TravelStore.effectivePlace(nil, travelling: true) == .home)
        #expect(TravelStore.effectivePlace(.gym, travelling: true) == .gym)
        #expect(TravelStore.effectivePlace(.out, travelling: false) == .out)
        #expect(TravelStore.effectivePlace(nil, travelling: false) == nil)
    }

    @Test func momentsThatNeedHome() {
        #expect(TravelStore.needsHome(Moment(name: "a", conditions: [.place(.home)], phrase: "")))
        #expect(TravelStore.needsHome(Moment(name: "b", conditions: [.places([.home]), .weather(.dry)], phrase: "")))
        #expect(!TravelStore.needsHome(Moment(name: "c", conditions: [.places([.home, .gym])], phrase: "")))
        #expect(!TravelStore.needsHome(Moment(name: "d", conditions: [.timeWindow(start: 0, end: 60, days: [])], phrase: "")))
    }
}

@Suite("Rest day rules")
struct RestDayRulesTests {
    @Test func weeklyTargetsShrink() {
        #expect(RestDays.adjust(.minutesPerWeek(140), restDays: 2) == .minutesPerWeek(100))
        #expect(RestDays.adjust(.sessionsPerWeek(min: 3, stretch: 4), restDays: 2) == .sessionsPerWeek(min: 2, stretch: 3))
        #expect(RestDays.adjust(.mostDays(perWeek: 5, minutes: 20), restDays: 2) == .mostDays(perWeek: 4, minutes: 20))
        #expect(RestDays.adjust(.mostDays(perWeek: 6, minutes: nil), restDays: 3) == .mostDays(perWeek: 3, minutes: nil))
        #expect(RestDays.adjust(.minutesPerWeek(10), restDays: 6) == .minutesPerWeek(1))
        #expect(RestDays.adjust(.minutesPerWeek(150), restDays: 7) == .minutesPerWeek(0))
        #expect(RestDays.adjust(.daily(minutes: 10), restDays: 3) == .daily(minutes: 10))
        #expect(RestDays.adjust(.minutesPerWeek(150), restDays: 0) == .minutesPerWeek(150))
    }

    @Test func judgedDaysLeaveOutRest() {
        #expect(RestDays.judgedDays(promoted: nil, rest: []) == nil)
        #expect(RestDays.judgedDays(promoted: nil, rest: [1, 7]) == [2, 3, 4, 5, 6])
        #expect(RestDays.judgedDays(promoted: [1, 7], rest: [7]) == [1])
    }

    @Test func restDaysCarryTheRun() {
        let d = (0..<6).map { london.startOfDay(for: date(2025, 12, 20 + $0)) }   // 20…25 Dec
        // Active 20, 21, rest 22–23, active 24, 25.
        let active: Set<Date> = [d[0], d[1], d[4], d[5]]
        #expect(RestDays.streak(active: active, rest: [d[2], d[3]], today: d[5], calendar: london) == 4)
        #expect(RestDays.streak(active: active, rest: [], today: d[5], calendar: london) == 2)
        // Resting today with nothing logged keeps yesterday's run.
        #expect(RestDays.streak(active: [d[3], d[4]], rest: [d[5]], today: d[5], calendar: london) == 2)
        #expect(RestDays.streak(active: [d[3], d[4]], rest: [], today: d[5], calendar: london) == 0)
    }

    @Test func keysSpanMonths() {
        let keys = RestDayStore.keys(from: date(2025, 12, 30), to: date(2026, 1, 2), calendar: london)
        #expect(keys == ["2025-12-30", "2025-12-31", "2026-1-1", "2026-1-2"])
        #expect(RestDayStore.keys(from: date(2026, 1, 2), to: date(2025, 12, 31), calendar: london).count == 3)
    }
}

private extension String {
    /// No-break spaces as plain ones.
    var plain: String { replacingOccurrences(of: "\u{00A0}", with: " ") }
}

@Suite("Weekly review")
struct WeeklyReviewTests {
    private func row(_ title: String, _ minutes: Int, last: Int = 0, target: Int? = nil) -> WeeklyReview.Row {
        .init(id: UUID(), title: title, theme: .learn, minutes: minutes, lastWeek: last, target: target)
    }

    private func review(_ rows: [WeeklyReview.Row], best: Date? = nil, bestMinutes: Int = 0, rest: Int = 0) -> WeeklyReview {
        WeeklyReview(week: DateInterval(start: date(2025, 12, 15, 0), duration: 7 * 86_400), rows: rows,
                     bestDay: best, bestDayMinutes: bestMinutes, restDays: rest)
    }

    @Test func dueFromSundayEveningToMondayMidday() {
        // Week starts Monday 15 Dec.
        #expect(WeeklyReview.dueWeek(now: date(2025, 12, 21, 16, 59), calendar: london) == nil)
        let sunday = WeeklyReview.dueWeek(now: date(2025, 12, 21, 18), calendar: london)
        #expect(sunday?.start == date(2025, 12, 15, 0))
        let monday = WeeklyReview.dueWeek(now: date(2025, 12, 22, 9), calendar: london)
        #expect(monday?.start == date(2025, 12, 15, 0))
        #expect(WeeklyReview.dueWeek(now: date(2025, 12, 22, 12), calendar: london) == nil)
        #expect(WeeklyReview.dueWeek(now: date(2025, 12, 17), calendar: london) == nil)
    }

    @Test func notificationIsSundayAtSix() {
        #expect(WeeklyReviewSettings.nextDate(after: date(2025, 12, 17), calendar: london) == date(2025, 12, 21, 18))
        #expect(WeeklyReviewSettings.nextDate(after: date(2025, 12, 21, 19), calendar: london) == date(2025, 12, 28, 18))
    }

    @Test func totalsAndComparison() {
        let r = review([row("Read", 90, last: 60), row("Run", 40, last: 30)])
        #expect(r.total == 130)
        #expect(r.comparison?.plain == "+40 min on last week")
        #expect(review([row("Read", 30, last: 90)]).comparison?.plain == "−1 h on last week")
        #expect(review([row("Read", 30, last: 32)]).comparison?.plain == "About the same as last week")
        #expect(review([row("Read", 30)]).comparison == nil)
        #expect(WeeklyReview.duration(125).plain == "2 h 5 min")
    }

    @Test func suggestsTheGoalThatSlippedMost() {
        let r = review([row("Read", 100, target: 120), row("Guitar", 20, target: 90), row("Run", 0, target: 60)])
        #expect(r.slipped.map(\.title) == ["Run", "Guitar"])
        #expect(r.suggestion.hasPrefix("Run got no time this week."))
        let small = review([row("Guitar", 20, target: 90)])
        #expect(small.suggestion == "Guitar got 20 of 90 min. Aim for 25 next week: a target you hit beats one you skip.")
    }

    @Test func praisesAWeekOnTarget() {
        let r = review([row("Read", 130, target: 120), row("Run", 60, target: 60), row("Tidy", 10)])
        #expect(r.slipped.isEmpty)
        #expect(r.suggestion == "Every goal hit its target. Keep the same plan.")
    }

    @Test func otherwiseNamesTheBestDay() {
        let r = review([row("Read", 80, target: 120)], best: date(2025, 12, 20), bestMinutes: 50)
        #expect(r.suggestion.hasPrefix("Saturday was your best day"))
    }
}

@Suite("Goal packs")
struct GoalPackTests {
    @Test func everyPackIsWellFormed() {
        #expect(Set(GoalPacks.all.map(\.id)).count == GoalPacks.all.count)
        #expect(GoalPacks.all.count == 5)
        for pack in GoalPacks.all {
            #expect(pack.items.allSatisfy { $0.draft.isValid }, "\(pack.name)")
            #expect(Set(pack.items.map(\.id)).count == pack.items.count, "\(pack.name)")
            #expect(Set(pack.items.map { $0.draft.title.lowercased() }).count == pack.items.count, "\(pack.name)")
            #expect(pack.items.contains { $0.onByDefault }, "\(pack.name)")
            for item in pack.items where item.draft.session == .intervals {
                #expect(!item.draft.items.isEmpty, "\(item.id) has no routine")
            }
            #expect(!pack.why.isEmpty && !pack.tagline.isEmpty)
        }
    }

    @Test func newPackSummaries() {
        let items = Dictionary(uniqueKeysWithValues: GoalPacks.all.flatMap(\.items).map { ($0.id, $0.draft) })
        #expect(items["daily-walk"]?.compactSummary == "20 min every day")
        #expect(items["focus-block"]?.compactSummary == "4–5× a week · 1h 30m · weekdays only · screen-free")
        #expect(items["inbox"]?.compactSummary == "Daily at 16:00 · tick it off · weekdays only")
        #expect(items["read"]?.compactSummary == "20 min on 5 of 7 days · screen-free")
    }
}

extension SessionTimerManagerTests {
    @MainActor
    @Test("Rest days are stored by day and counted in this week")
    func restDaysStore() {
        let store = RestDayStore.shared
        let today = Date.now
        let wasRest = store.isRest(today)
        defer { store.set(wasRest, on: today) }
        store.set(true, on: today)
        #expect(store.isRest(today))
        #expect(store.upcoming().first.map { Calendar.current.isDate($0, inSameDayAs: today) } == true)
        let week = Goal.v2Week(for: today)
        #expect(store.restWeekdays(in: week).contains(Calendar.current.component(.weekday, from: today)))
        store.set(false, on: today)
        #expect(!store.isRest(today))
    }

    @MainActor
    @Test("Spotlight entries carry the goal's moments and spoken names")
    func spotlightEntries() {
        let goal = Goal(title: "Meditate")
        var moment = Moment(name: "Quiet morning", conditions: [.timeWindow(start: 360, end: 600, days: [])], phrase: "")
        moment.includedGoals = [goal.id]
        let entry = SpotlightIndex.entries(for: [goal], moments: [moment]).first
        #expect(entry?.title == "Meditate")
        #expect(entry?.keywords.contains("Quiet morning") == true)
        #expect(entry?.keywords.contains("Meditation") == true)
        #expect(entry?.detail.contains("when Quiet morning") == true)
    }
}

