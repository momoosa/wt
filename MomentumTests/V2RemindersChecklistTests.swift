//
//  V2RemindersChecklistTests.swift
//  MomentumTests
//
//  A goal's checklist linked to a Reminders list.
//

import EventKit
import Foundation
import SwiftData
import Testing
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("v2 — Reminders checklist", .serialized)
struct V2RemindersChecklistTests {
    private let store = EKEventStore()
    private let container: ModelContainer
    private let goal: Goal
    private let session: GoalSession
    private var context: ModelContext { container.mainContext }

    init() throws {
        let schema = Schema([Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self,
                             ChecklistItem.self, ChecklistItemSession.self, IntervalList.self, Interval.self,
                             IntervalListSession.self, IntervalSession.self])
        container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let start = Calendar.current.startOfDay(for: .now)
        let day = Day(start: start, end: start.addingTimeInterval(86_400), calendar: .current)
        goal = Goal(title: "Rehab")
        container.mainContext.insert(goal)
        container.mainContext.insert(day)
        session = GoalSession(title: "Rehab", goal: goal, day: day)
        container.mainContext.insert(session)
    }

    private func reminder(_ title: String, done: Date? = nil, repeats: Bool = false) -> EKReminder {
        let r = EKReminder(eventStore: store)
        r.title = title
        if repeats { r.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)) }
        if let done { r.isCompleted = true; r.completionDate = done }
        return r
    }

    private func apply(_ reminders: [EKReminder]) {
        RemindersSyncService.apply(reminders, to: goal, session: session, context: context)
    }

    private var titles: [String] { (goal.checklistItems ?? []).map(\.title).sorted() }
    private func tick(_ title: String) -> ChecklistItemSession? {
        session.checklist?.first { $0.checklistItem?.title == title }
    }

    @Test("Only open reminders come in, not ones finished long ago")
    func noOldReminders() {
        apply([reminder("Buy band"), reminder("Old", done: .now.addingTimeInterval(-86_400 * 30))])
        #expect(titles == ["Buy band"])
        #expect(session.checklist?.count == 1)
    }

    @Test("Syncing twice adds nothing, and the goal's own items stay")
    func repeatSync() {
        ChecklistV2.add("Mine", to: goal, session: session, context: context)
        let a = reminder("A")
        apply([a]); apply([a])
        #expect(titles == ["A", "Mine"])
        #expect(session.checklist?.count == 2)
        apply([])
        #expect(titles == ["Mine"])
    }

    @Test("Ticks follow Reminders both ways")
    func completion() {
        let a = reminder("A")
        apply([a])
        a.isCompleted = true
        apply([a])
        #expect(tick("A")?.isCompleted == true)
        a.isCompleted = false
        apply([a])
        #expect(tick("A")?.isCompleted == false)
        #expect(!a.isCompleted, "A sync never completes a reminder")
    }

    @Test("Completed on an earlier day: off the list")
    func finishedYesterday() {
        let a = reminder("A")
        apply([a])
        a.isCompleted = true
        a.completionDate = .now.addingTimeInterval(-86_400)
        apply([a])
        #expect(titles.isEmpty)
        #expect(session.checklist?.isEmpty == true)
    }

    @Test("A repeating reminder stays ticked today without completing the next one")
    func repeating() {
        let next = reminder("Stretch", repeats: true)
        apply([next])
        // What Reminders leaves behind once it's completed there.
        apply([next, reminder("Stretch", done: .now)])
        #expect(titles == ["Stretch"])
        #expect(tick("Stretch")?.isCompleted == true)
        apply([next, reminder("Stretch", done: .now)])
        #expect(!next.isCompleted)
    }
}
