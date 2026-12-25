//
//  ViewSnapshotTests.swift
//  MomentumTests
//
//  Pictures of the v2 cards that draw only from their inputs: the day done card,
//  island toasts, the moment status pill and trigger tiles. Light and dark each.
//

import SwiftUI
import Testing
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("Snapshots", .serialized)
struct ViewSnapshotTests {

    // MARK: Day done

    private static let week = (letters: ["M", "T", "W", "T", "F", "S", "S"], done: [true, true, false, true, true, true, false])

    @Test func dayDoneCard() {
        let stats = DayDoneStats(
            minutes: 95, goalsDone: 3,
            slices: [.init(id: UUID(), title: "Read", minutes: 45, theme: .learn),
                     .init(id: UUID(), title: "Run", minutes: 30, theme: .move),
                     .init(id: UUID(), title: "Meditate", minutes: 20, theme: .meditate)],
            week: Self.week.done, todayIndex: 5, weekLetters: Self.week.letters, streak: 3)
        assertSnapshot(DayDoneCard(stats: stats, tomorrow: "Tomorrow: Read 07:30 · Run 18:00"), named: "day-done")
        assertSnapshot(DayDoneCard(stats: stats, tomorrow: "Tomorrow: Read 07:30 · Run 18:00"), named: "day-done",
                       schemes: [.light], dynamicType: .accessibility2)
    }

    @Test func dayDoneCardSingleTick() {
        let stats = DayDoneStats(minutes: 0, goalsDone: 1, slices: [], week: [false, false, false, false, false, true, false],
                                 todayIndex: 5, weekLetters: Self.week.letters, streak: 1)
        assertSnapshot(DayDoneCard(stats: stats), named: "day-done-tick")
    }

    // MARK: Island toasts

    private func island(_ toast: IslandToast) -> some View {
        IslandContent(toast: toast, island: .shared)
            .background(Glow.card, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    @Test func toastDone() {
        assertSnapshot(island(IslandToast(kind: .done, eyebrow: "Read", line: "Done for today", sub: "25 min · 75 of 150 min this week",
                                          theme: .learn)), named: "toast-done", width: 360)
    }

    @Test func toastMarkedDoneWithUndo() {
        assertSnapshot(island(IslandToast(kind: .done, eyebrow: "Tidy up", line: "Done for today", sub: nil,
                                          theme: .chores, actions: [.undo])), named: "toast-undo", width: 360)
    }

    @Test func toastCount() {
        assertSnapshot(island(IslandToast(kind: .count(done: 3, total: 5), eyebrow: "Water", line: "3 of 5 today", sub: nil,
                                          theme: .side, actions: [.undo])), named: "toast-count", width: 360)
    }

    @Test func toastTargetReached() {
        assertSnapshot(island(IslandToast(kind: .target, eyebrow: "Write", line: "Today’s 40 min — reached", sub: nil,
                                          theme: .create, actions: [.keepGoing, .stop])), named: "toast-target", width: 360)
    }

    @Test func toastDayDone() {
        let toast = IslandToast(kind: .dayDone(late: false), eyebrow: "WEDNESDAY · 18:40", line: "That’s today done.",
                                sub: "3 goals · 95 min. Everything else can wait.", theme: .side,
                                chips: [.init(title: "Read", theme: .learn), .init(title: "Run", theme: .move),
                                        .init(title: "Meditate", theme: .meditate)])
        assertSnapshot(island(toast), named: "toast-day-done", width: 360)
    }

    // MARK: Moment detail

    private func tile(_ role: TriggerTile.Role, _ condition: MomentCondition, _ symbol: String, _ title: String,
                      _ detail: String, _ state: MomentConditionState) -> TriggerTile {
        TriggerTile(id: title, role: role, sticker: nil, condition: condition, symbol: symbol, title: title,
                    detail: detail, state: state, reason: detail)
    }

    @Test func statusPills() {
        let on = tile(.small, .weather(.dry), "sun.max.fill", "Dry", "Dry now", .yes)
        let no = tile(.small, .freeGap(minMinutes: 30), "calendar", "30+ min free", "Busy until 15:00", .no)
        let pills = VStack(alignment: .leading, spacing: 10) {
            StatusPill(headline: .make(tiles: [on], isEnabled: true))
            StatusPill(headline: .make(tiles: [on, no], isEnabled: true))
            StatusPill(headline: .make(tiles: [], isEnabled: true))
            StatusPill(headline: .make(tiles: [on], isEnabled: false))
        }
        assertSnapshot(pills, named: "status-pills", width: 200)
    }

    @Test func smallTiles() {
        let tiles = HStack(spacing: 10) {
            TriggerTileView(tile: tile(.small, .weather(.dry), "sun.max.fill", "Dry", "Dry now", .yes), now: Self.now, places: [:])
            TriggerTileView(tile: tile(.small, .freeGap(minMinutes: 30), "calendar", "30+ min free", "Busy until 15:00", .no),
                            now: Self.now, places: [:])
            TriggerTileView(tile: tile(.small, .focus(.personal), "moon.fill", "Personal Focus", "Filter not added", .unknown),
                            now: Self.now, places: [:])
        }
        .frame(height: 104)
        assertSnapshot(tiles, named: "small-tiles", width: 380)
    }

    @Test func timeTile() {
        let t = tile(.time, .timeWindow(start: 18 * 60, end: 22 * 60, days: [2, 3, 4, 5, 6]), "clock.fill",
                     "18:00–22:00", "Starts in 2 h", .no)
        assertSnapshot(TriggerTileView(tile: t, now: Self.now, places: [:]).frame(height: 104), named: "time-tile", width: 250)
    }

    /// Wednesday 24 Dec 2025, 16:00 London.
    private static let now: Date = {
        var c = DateComponents(year: 2025, month: 12, day: 24, hour: 16)
        c.timeZone = TimeZone(identifier: "Europe/London")
        return Calendar(identifier: .gregorian).date(from: c)!
    }()
}
