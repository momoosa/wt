//
//  AdditionsTests.swift
//  MomentumTests
//
//  Hidden-goal reasons and "Show today anyway", Undo on a marked-done toast, crash
//  report storage, the Siri progress and skip helpers, and screenshot sample data.
//

import Testing
import Foundation
import SwiftData
@testable import Momentum
@testable import MomentumKit

@Suite("Hidden right now — reasons")
struct HiddenReasonTests {
    @Test func awayFromHomeSaysSoAndCanBeShown() throws {
        var i = TodayAbsence.Inputs()
        i.limits = [.onlyAtHome]
        i.place = .out
        let a = try #require(TodayAbsence.absence(i))
        #expect(a.text == "Waiting for Home: you're away")
        #expect(a.canShowAnyway)
    }

    @Test func showAnywayClearsALimitOrMoment() {
        var i = TodayAbsence.Inputs()
        i.limits = [.onlyAtHome]
        i.place = .out
        i.waitsFor = ["Home evenings"]
        i.shownAnyway = true
        #expect(TodayAbsence.absence(i) == nil)
    }

    @Test func waitingForMomentsWording() {
        var i = TodayAbsence.Inputs()
        i.waitsFor = ["Home evenings"]
        #expect(TodayAbsence.reason(i) == "Waiting for Home evenings: it isn't on right now")
        i.waitsFor = ["Home evenings", "Rainy days"]
        #expect(TodayAbsence.reason(i) == "Waiting for Home evenings and Rainy days: none is on right now")
        #expect(TodayAbsence.absence(i)?.canShowAnyway == true)
    }

    @Test func restingAndNotPlannedCantBeShownAnyway() {
        var resting = TodayAbsence.Inputs()
        resting.state = .resting
        #expect(TodayAbsence.absence(resting)?.canShowAnyway == false)
        var unplanned = TodayAbsence.Inputs()
        unplanned.isOnTodayList = false
        #expect(TodayAbsence.absence(unplanned)?.canShowAnyway == false)
    }

    @Test func setAsideStillShowsWhenShownAnyway() {
        var i = TodayAbsence.Inputs()
        i.shownAnyway = true
        i.setAsideUntil = Date.now.addingTimeInterval(3600)
        #expect(TodayAbsence.absence(i)?.text.hasPrefix("Set aside until") == true)
    }
}

extension SessionTimerManagerTests {

    @MainActor
    @Test("Show today anyway lasts for today only")
    func showAnywayIsForToday() {
        let store = ShowAnywayStore.shared
        let id = UUID()
        let now = Date.now
        store.set(true, for: id, now: now)
        defer { store.set(false, for: id, now: now) }
        #expect(store.isOn(id, now: now))
        #expect(store.goals(now: now).contains(id))
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
        #expect(!store.isOn(id, now: tomorrow))
        store.set(false, for: id, now: now)
        #expect(!store.isOn(id, now: now))
    }

    @MainActor
    @Test("A goal marked done gets Undo in its toast, without the mood buttons")
    func markedDoneToastOffersUndo() throws {
        let schema = Schema([Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let context = container.mainContext
        let goal = Goal(title: "Read")
        goal.targetUnit = .seconds
        context.insert(goal)
        let now = Date.now
        let day = Day(start: now.startOfDay() ?? now, end: now.endOfDay() ?? now)
        context.insert(day)
        let session = GoalSession(title: "Read", goal: goal, day: day)
        context.insert(session)

        #expect(CompletionIsland.toast(for: session, now: now)?.actions.contains(.undo) == false)
        session.markedComplete = true
        let toast = try #require(CompletionIsland.toast(for: session, now: now))
        #expect(toast.actions == [.undo])
        #expect(!toast.showsMood)
    }

    @MainActor
    @Test("Crash reports keep the newest 20, newest first")
    func crashReportsKeepTheNewest() throws {
        // Runs on the test simulator, whose own saved reports (if any) are cleared too.
        let reports = CrashReports.shared
        reports.deleteAll()
        defer { reports.deleteAll() }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for i in 0..<(CrashReports.keep + 3) {
            reports.save(Data("{\"n\":\(i)}".utf8), kind: "crash", now: start.addingTimeInterval(Double(i) * 60))
        }
        #expect(reports.files.count == CrashReports.keep)
        let newest = try String(contentsOf: try #require(reports.files.first), encoding: .utf8)
        #expect(newest.contains("\"n\":\(CrashReports.keep + 2)"))
        #expect(reports.files.first?.lastPathComponent.contains("-crash-") == true)
    }

    @MainActor
    @Test("Siri skip finds or makes today's session")
    func siriTodaySession() throws {
        let schema = Schema([Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let context = container.mainContext
        let goal = Goal(title: "Run")
        context.insert(goal)
        #expect(try GoalIntentLookup.goal(goal.id.uuidString, in: context)?.id == goal.id)
        #expect(try GoalIntentLookup.todaySession(of: goal, in: context) == nil)
        let made = try #require(try GoalIntentLookup.todaySession(of: goal, in: context, create: true))
        #expect(made.day?.id == Date.now.yearMonthDayID(with: .current))
        #expect(try GoalIntentLookup.todaySession(of: goal, in: context, create: true)?.id == made.id)
    }

    @MainActor
    @Test("Screenshot sample data: six goals, a week of entries and three moments")
    func screenshotSeed() throws {
        let schema = Schema([Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let context = container.mainContext
        var moments: [Moment] = []
        let lateEvening = Calendar.current.date(bySettingHour: 23, minute: 0, second: 0, of: .now)!
        ScreenshotMode.seed(context, now: lateEvening) { moments.append($0) }

        let goals = try context.fetch(FetchDescriptor<Goal>())
        #expect(Set(goals.map(\.title)) == Set(ScreenshotMode.samples.map(\.title)))
        #expect(try context.fetchCount(FetchDescriptor<Day>()) == 7)
        let entries = try context.fetch(FetchDescriptor<HistoricalSession>())
        let expected = ScreenshotMode.samples.reduce(0) { $0 + $1.week.filter { $0 > 0 }.count }
        #expect(entries.count == expected)
        #expect(entries.allSatisfy { $0.endDate < lateEvening && $0.goalIDs.count == 1 })
        #expect(moments.count == 3)
        #expect(moments.allSatisfy { !$0.includedGoals.isEmpty })
        #expect(ScreenshotMode.isOn == false)   // tests never run on sample data
    }
}

@MainActor
@Suite("Siri — progress sentence")
struct SiriProgressTests {
    private func status(short: String, fraction: Double = 0.3) -> GoalCardStatus {
        GoalCardStatus(isBehind: false, isExtra: false, fraction: fraction, short: short, line: short + " this week",
                       isTick: false, isCritical: false, hasPace: true)
    }

    @Test func remainingFromMinutes() {
        #expect(GoalIntentLookup.remainingMinutes(status(short: "40 of 120 min")) == 80)
        #expect(GoalIntentLookup.remainingMinutes(status(short: "130 of 120 min")) == 0)
        #expect(GoalIntentLookup.remainingMinutes(status(short: "3 of 8")) == nil)
        #expect(GoalIntentLookup.remainingMinutes(status(short: "Due 21:00")) == nil)
    }
}

extension SessionTimerManagerTests {
    @MainActor
    @Test("Today lists a goal its days limit hides, and Show today brings it back")
    func todayHiddenAndShowAnyway() throws {
        let schema = Schema([Goal.self, GoalTag.self, GoalSession.self, Day.self, HistoricalSession.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let context = container.mainContext
        let now = Date.now
        let today = Calendar.current.component(.weekday, from: now)

        let goal = Goal(title: "Weekend walk")
        goal.targetUnit = .seconds
        var draft = GoalDraft()
        draft.title = goal.title
        draft.apply(.minutesPerWeek(60))
        draft.limits = [.days(Set(1...7).subtracting([today]))]
        GoalEditorV2Saver.save(draft, to: goal, isNew: true, context: context)
        let day = Day(start: now.startOfDay() ?? now, end: now.endOfDay() ?? now)
        context.insert(day)
        let session = GoalSession(title: goal.title, goal: goal, day: day)
        context.insert(session)
        try context.save()

        func snap(_ forced: Set<UUID>) -> TodaySnapshot {
            TodaySnapshot(sessions: [session], now: now, dayStrip: DayStripModel(), weatherCondition: nil,
                          moments: [], later: LaterStore.shared, runningGoalID: nil, showAnyway: forced)
        }
        let hidden = snap([])
        #expect(hidden.hiddenNow.map(\.id) == [session.id])
        #expect(hidden.openIDs.isEmpty)

        let shown = snap([goal.id])
        #expect(shown.hiddenNow.isEmpty)
        #expect(shown.openIDs == [session.id])
    }
}
