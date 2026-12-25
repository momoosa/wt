//
//  WeekToolsSnapshotTests.swift
//  MomentumTests
//
//  The weekly review, rest day and travel cards, and the goal packs, at the standard
//  text size (light and dark) and at the largest size the app allows.
//

import SwiftUI
import Testing
@testable import Momentum
@testable import MomentumKit

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/London")!
    return c.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}

@MainActor
@Suite("Snapshots — week tools", .serialized)
struct WeekToolsSnapshotTests {
    private static let review: WeeklyReview = {
        let rows: [WeeklyReview.Row] = [
            .init(id: UUID(), title: "Read", theme: .learn, minutes: 140, lastWeek: 100, target: 120),
            .init(id: UUID(), title: "Run", theme: .move, minutes: 60, lastWeek: 90, target: 90),
            .init(id: UUID(), title: "Guitar", theme: .create, minutes: 15, lastWeek: 20, target: 80),
        ]
        return WeeklyReview(week: DateInterval(start: date(2025, 12, 15, 0), duration: 7 * 86_400), rows: rows,
                            bestDay: date(2025, 12, 20), bestDayMinutes: 75, restDays: 1)
    }()

    @Test func weeklyReviewCard() {
        assertSnapshot(WeeklyReviewCard(review: Self.review, onClose: {}), named: "weekly-review")
        assertSnapshot(WeeklyReviewCard(review: Self.review, onClose: {}), named: "weekly-review",
                       schemes: [.light], dynamicType: .accessibility2)
    }

    @Test func restDayCard() {
        assertSnapshot(RestDayCard(), named: "rest-day")
        assertSnapshot(RestDayCard(), named: "rest-day", schemes: [.light], dynamicType: .accessibility2)
    }

    @Test func travelCards() {
        let goals = [Goal(title: "Meditate"), Goal(title: "Guitar")]
        assertSnapshot(TravelOfferCard(goals: goals), named: "travel-offer")
        assertSnapshot(TravelOfferCard(goals: goals), named: "travel-offer", schemes: [.light], dynamicType: .accessibility2)
        assertSnapshot(TravelOnBanner(), named: "travel-on")
        assertSnapshot(TravelOnBanner(), named: "travel-on", schemes: [.light], dynamicType: .accessibility2)
    }

    @Test func packCards() {
        let cards = VStack(spacing: 8) { ForEach(GoalPacks.all) { GoalPackCard(pack: $0) {} } }
        assertSnapshot(cards, named: "packs")
        assertSnapshot(cards, named: "packs", schemes: [.light], dynamicType: .accessibility2)
    }
}
