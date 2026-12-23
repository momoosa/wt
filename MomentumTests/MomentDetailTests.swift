//
//  MomentDetailTests.swift
//  MomentumTests
//
//  Moment detail handoff §11 "Done when": the bento fills with no holes, unknown is
//  never no, past-midnight windows, either of two places, and the headline wording.
//

import Testing
import Foundation
@testable import Momentum
@testable import MomentumKit

@Suite("Moment detail — bento layout")
struct BentoPlannerTests {
    @Test func everySetOfTriggersFillsTheGrid() {
        for hasPlace in [false, true] {
            for hasTime in [false, true] {
                for small in 0...12 {
                    var roles: [TriggerTile.Role] = Array(repeating: .small, count: small)
                    if hasTime { roles.insert(.time, at: min(1, roles.count)) }
                    if hasPlace { roles.append(.place) }
                    let slots = BentoPlanner.slots(for: roles)
                    var cells = Set<[Int]>()
                    var area = 0
                    for slot in slots {
                        area += slot.columns * slot.rows
                        #expect(slot.column + slot.columns <= 6)
                        for y in 0..<slot.rows { for x in 0..<slot.columns { cells.insert([slot.row + y, slot.column + x]) } }
                    }
                    let rows = slots.map { $0.row + $0.rows }.max() ?? 0
                    #expect(Set(slots.map(\.index)) == Set(roles.indices), "every tile placed: \(roles)")
                    #expect(cells.count == area, "overlap in \(roles)")
                    #expect(cells.count == rows * 6, "hole in \(roles)")
                }
            }
        }
    }

    @Test func tilesKeepTheirOrder() {
        // place 4x2 with two small beside it, then time 4x1 with one small, then the rest.
        let roles: [TriggerTile.Role] = [.small, .place, .small, .time, .small, .small, .small, .small]
        let slots = BentoPlanner.slots(for: roles).sorted { ($0.row, $0.column) < ($1.row, $1.column) }
        #expect(slots.map(\.index) == [1, 0, 2, 3, 4, 5, 6, 7])
        #expect(slots.first { $0.index == 1 }?.columns == 4)
        #expect(slots.first { $0.index == 3 }?.columns == 4)
    }
}

@Suite("Moment detail — trigger state")
struct TriggerStateTests {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    /// 18 December 2026 is a Friday (weekday 6).
    private func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func windowStartIsInAndEndIsOut() {
        let evening = MomentCondition.timeWindow(start: 1230, end: 1350, days: [6])
        #expect(evening.state(in: MomentContext(now: date(18, 20, 30)), calendar: utc) == .yes)
        #expect(evening.state(in: MomentContext(now: date(18, 22, 30)), calendar: utc) == .no)
    }

    @Test func pastMidnightBelongsToTheDayItStarts() {
        let late = MomentCondition.timeWindow(start: 1320, end: 60, days: [6])
        #expect(late.state(in: MomentContext(now: date(19, 0, 30)), calendar: utc) == .yes)   // Saturday 00:30
        #expect(late.state(in: MomentContext(now: date(18, 0, 30)), calendar: utc) == .no)    // Friday 00:30
        #expect(late.state(in: MomentContext(now: date(18, 23, 0)), calendar: utc) == .yes)
    }

    @Test func noLocationIsUnknownNotNo() {
        let home = MomentCondition.place(.home)
        #expect(home.state(in: MomentContext(place: nil)) == .unknown)
        #expect(home.state(in: MomentContext(place: .out)) == .no)
        #expect(home.holds(in: MomentContext(place: nil)) == false)
    }

    @Test func eitherOfTwoPlacesIsEnough() {
        let either = MomentCondition.places([.home, .gym])
        #expect(either.state(in: MomentContext(place: .gym)) == .yes)
        #expect(either.state(in: MomentContext(place: .work)) == .no)
    }

    @Test func missingReadingsAreUnknown() {
        let ctx = MomentContext()
        #expect(MomentCondition.mood(.low).state(in: ctx) == .unknown)
        #expect(MomentCondition.freeGap(minMinutes: 30).state(in: ctx) == .unknown)
        #expect(MomentCondition.weather(.rain).state(in: ctx) == .unknown)
        #expect(MomentCondition.beforeBedtime(minutes: 60).state(in: ctx) == .unknown)
        #expect(MomentCondition.freeGap(minMinutes: 30).state(in: MomentContext(freeMinutesNow: 20)) == .no)
    }

    @Test func focusWithoutItsFilterIsUnknown() {
        let personal = MomentCondition.focus(.personal)
        #expect(personal.state(in: MomentContext(connectedFocuses: [])) == .unknown)
        #expect(personal.state(in: MomentContext(connectedFocuses: [.personal])) == .no)
        #expect(personal.state(in: MomentContext(focus: .personal, connectedFocuses: [.personal])) == .yes)
        // Without connection info the engine keeps its old answer: off.
        #expect(personal.state(in: MomentContext()) == .no)
    }

    @Test func engineAndScreenAgree() {
        let moment = Moment(name: "Wind down", conditions: [.place(.home), .mood(.low)])
        let ctx = MomentContext(place: .home)
        #expect(moment.result(in: ctx) == .waiting([1]))
        #expect(moment.isActive(in: ctx) == false)
        #expect(moment.isActive(in: MomentContext(place: .home, mood: .low)))
        #expect(Moment(name: "Empty", conditions: []).result(in: ctx) == .noTriggers)
    }
}

@Suite("Moment detail — headline")
struct MomentHeadlineTests {
    private func tile(_ state: MomentConditionState, _ reason: String) -> TriggerTile {
        TriggerTile(id: reason, role: .small, sticker: nil, condition: .wfhDay, symbol: "", title: "",
                    detail: "", state: state, reason: reason)
    }

    @Test func wording() {
        #expect(MomentHeadline.make(tiles: [], isEnabled: true).pill == "No triggers")
        #expect(MomentHeadline.make(tiles: [tile(.yes, "a")], isEnabled: true).pill == "On now")
        let one = MomentHeadline.make(tiles: [tile(.yes, "a"), tile(.no, "Personal Focus is off")], isEnabled: true)
        #expect(one.pill == "Waiting on 1")
        #expect(one.sentence == "Not showing because Personal Focus is off.")
        let four = MomentHeadline.make(tiles: [tile(.no, "a"), tile(.unknown, "b"), tile(.no, "c"), tile(.no, "d")], isEnabled: true)
        #expect(four.pill == "Waiting on 4")
        #expect(four.sentence == "Not showing because a and b, and 2 more.")
        #expect(MomentHeadline.make(tiles: [tile(.yes, "a")], isEnabled: true, showingFirst: "Gym").sentence.contains("Gym"))
        #expect(MomentHeadline.make(tiles: [tile(.yes, "a")], isEnabled: false).pill == "Off")
    }
}
