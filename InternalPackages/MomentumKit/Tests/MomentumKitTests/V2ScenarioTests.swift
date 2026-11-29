//
//  V2ScenarioTests.swift
//  MomentumKit Tests
//
//  README §16 — the eleven scenarios as acceptance tests, plus the v2
//  notification, recap and review rules.
//

import Testing
import Foundation
@testable import MomentumKit

private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Brussels")!
    c.firstWeekday = 2
    return c
}()

/// 2026-11-26 is a Thursday.
private func date(_ day: Int = 26, _ hour: Int, _ minute: Int = 0) -> Date {
    cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
}

@Suite("v2 scenarios (README §16)")
struct V2ScenarioTests {

    // 1 — Dermadry: 5×/week, at home only. Weekly count is the truth.
    @Test func scenario01_DermadryQuotaAndLocation() {
        let home = Moment(name: "At home", conditions: [.place(.home)], includedGoals: [goalA])
        #expect(home.isActive(in: MomentContext(now: date(18), place: .home)))
        #expect(!home.isActive(in: MomentContext(now: date(9), place: .work)))

        let kind = TargetKind.sessionsPerWeek(min: 5, stretch: 5)
        let thursday = WeekClock(fractionElapsed: 0.5, daysLeftAfterToday: 3)
        // Thursday with 1 of 5 → needs every remaining day → catch up.
        #expect(TargetEvaluator.isBehind(kind, TargetProgress(sessionsThisWeek: 1), thursday))
        // Missed days don't stack: nothing is "missed" mid-week.
        #expect(!TargetEvaluator.isMissedToday(kind, TargetProgress(sessionsThisWeek: 1),
                                              WeekClock(fractionElapsed: 0.5, daysLeftAfterToday: 3, dayHasEnded: true)))
    }

    // 2 — Meditate daily, morning OR evening: skipping the morning isn't a miss.
    @Test func scenario02_EitherOrSlots() {
        let morning = Moment(name: "Morning", conditions: [.timeWindow(start: 6 * 60, end: 10 * 60, days: [])], includedGoals: [goalA])
        let evening = Moment(name: "Evening", conditions: [.timeWindow(start: 19 * 60, end: 23 * 60, days: [])], includedGoals: [goalA])
        let atNoon = MomentContext(now: date(12))
        let at8pm = MomentContext(now: date(20))
        #expect(MomentEvaluator.activeMatches(goalID: goalA, theme: .meditate, moments: [morning, evening], context: atNoon).isEmpty)
        #expect(MomentEvaluator.activeMatches(goalID: goalA, theme: .meditate, moments: [morning, evening], context: at8pm).count == 1)

        let kind = TargetKind.daily(minutes: 10)
        let midday = WeekClock(fractionElapsed: 0.5, daysLeftAfterToday: 3, dayHasEnded: false)
        #expect(!TargetEvaluator.isMissedToday(kind, TargetProgress(), midday))
        let endOfDay = WeekClock(fractionElapsed: 0.55, daysLeftAfterToday: 3, dayHasEnded: true)
        #expect(TargetEvaluator.isMissedToday(kind, TargetProgress(), endOfDay))
        #expect(!TargetEvaluator.isBehind(kind, TargetProgress(), endOfDay)) // never catch-up
    }

    // 3 — Nurosym 3–5×: push to 3, 4–5 are extras.
    @Test func scenario03_RangeQuota() {
        let kind = TargetKind.sessionsPerWeek(min: 3, stretch: 5)
        let friday = WeekClock(fractionElapsed: 0.65, daysLeftAfterToday: 2)
        #expect(TargetEvaluator.isBehind(kind, TargetProgress(sessionsThisWeek: 0), friday))
        #expect(!TargetEvaluator.isBehind(kind, TargetProgress(sessionsThisWeek: 3), friday))
        #expect(TargetEvaluator.isExtra(kind, TargetProgress(sessionsThisWeek: 3)))
        #expect(TargetEvaluator.isExtra(kind, TargetProgress(sessionsThisWeek: 4)))
        #expect(!TargetEvaluator.isExtra(kind, TargetProgress(sessionsThisWeek: 5)))
        #expect(TargetEvaluator.isSatisfied(kind, TargetProgress(sessionsThisWeek: 5)))
        #expect(TargetEvaluator.progressText(kind, TargetProgress(sessionsThisWeek: 2)) == "2 of 3 · stretch 5")
    }

    // 4 — Daily clean + weekend clean: a ≥30-min weekend clean absorbs one missed day.
    @Test func scenario04_LinkedGoalsAbsorb() {
        let link = GoalAbsorption(smallGoalID: goalA, bigGoalID: goalB, absorbsMissedDays: 1, minimumMinutes: 30)
        #expect(link.absorbedDays(bigSessionMinutesThisWeek: [45], missedSmallDays: 2) == 1)
        #expect(link.absorbedDays(bigSessionMinutesThisWeek: [20], missedSmallDays: 2) == 0)
        #expect(link.absorbedDays(bigSessionMinutesThisWeek: [45, 40], missedSmallDays: 1) == 1)

        // Both are Chores → a "Chores" theme moment includes both.
        let chores = Moment(name: "Saturday morning", conditions: [.timeWindow(start: 9 * 60, end: 12 * 60, days: [7])], includedThemes: [.chores])
        #expect(chores.includes(goalID: goalA, theme: .chores))
        #expect(chores.includes(goalID: goalB, theme: .chores))
        #expect(chores.membershipReason(goalID: goalA, theme: .chores) == "via Chores")
    }

    // 5 — Walk when the weather is good: never behind, never missed.
    @Test func scenario05_Opportunistic() {
        let dry = Moment(name: "Dry evening", conditions: [.weather(.dry), .timeWindow(start: 17 * 60, end: 21 * 60, days: [])], includedGoals: [goalA])
        #expect(dry.isActive(in: MomentContext(now: date(18), weather: .dry)))
        #expect(!dry.isActive(in: MomentContext(now: date(18), weather: .rain)))
        let waiting = MomentEvaluator.waitingReason(goalID: goalA, theme: .move, moments: [dry], context: MomentContext(now: date(18), weather: .rain))
        #expect(waiting?.contains("dry") == true)

        let kind = TargetKind.opportunistic
        let end = WeekClock(fractionElapsed: 0.9, daysLeftAfterToday: 0, dayHasEnded: true)
        #expect(!TargetEvaluator.isBehind(kind, TargetProgress(), end))
        #expect(!TargetEvaluator.isMissedToday(kind, TargetProgress(), end))
    }

    // 6 — Stretching: interval routine (UI) — the target is the whole routine, daily.
    @Test func scenario06_IntervalRoutineIsDaily() {
        let kind = TargetKind.daily(minutes: 3)
        #expect(TargetEvaluator.isSatisfied(kind, TargetProgress(doneToday: true)))
        #expect(!TargetEvaluator.isSatisfied(kind, TargetProgress(doneToday: false)))
    }

    // 7 — Water 8×/day, ~2 h apart: one prompt at a time.
    @Test func scenario07_CounterWithSpacing() {
        let kind = TargetKind.countPerDay(8, spacingMinutes: 120)
        let last = date(10)
        let next = TargetEvaluator.nextCounterPrompt(kind, TargetProgress(countToday: 3, lastLogToday: last))
        #expect(next == date(12))
        #expect(TargetEvaluator.nextCounterPrompt(kind, TargetProgress(countToday: 8, lastLogToday: last)) == nil)
        #expect(TargetEvaluator.progressText(kind, TargetProgress(countToday: 3)) == "3 of 8")
    }

    // 8 — Physio after the gym: chained via a moment condition.
    @Test func scenario08_ChainedGoal() {
        let afterGym = Moment(name: "After the gym", conditions: [.afterGoalCompleted(goalID: goalB, withinMinutes: 180)], includedGoals: [goalA])
        #expect(!afterGym.isActive(in: MomentContext(now: date(18))))
        #expect(afterGym.isActive(in: MomentContext(now: date(18), completedToday: [goalB: date(17)])))
        #expect(!afterGym.isActive(in: MomentContext(now: date(22), completedToday: [goalB: date(17)])))
    }

    // 9 — Medication 21:00, critical: pinned from 20:30, bypasses budget.
    @Test func scenario09_CriticalFixedTime() {
        let kind = TargetKind.fixedTime(minuteOfDay: 21 * 60, critical: true)
        #expect(TargetEvaluator.fixedTimeUrgency(kind, now: date(20, 0), calendar: cal) == 0)
        #expect(TargetEvaluator.fixedTimeUrgency(kind, now: date(20, 40), calendar: cal) == 0.8)
        #expect(TargetEvaluator.fixedTimeUrgency(kind, now: date(21, 5), calendar: cal) == 1.0)

        let policy = NotificationPolicy(budget: .gentle)
        let full = [NudgeRecord(goalID: goalB, kind: .moment, sentAt: date(9))]
        let r = NotificationPolicy.Request(goalID: goalA, kind: .critical, at: date(21))
        #expect(policy.decide(r, history: full, calendar: cal) == .allow)
        let twice = full + [NudgeRecord(goalID: goalA, kind: .critical, sentAt: date(21)),
                            NudgeRecord(goalID: goalA, kind: .critical, sentAt: date(21, 30))]
        #expect(policy.decide(NotificationPolicy.Request(goalID: goalA, kind: .critical, at: date(21, 45)), history: twice, calendar: cal) != .allow)
    }

    // 10 — Read most nights: forgiving, no streak.
    @Test func scenario10_MostNights() {
        let kind = TargetKind.mostDays(perWeek: 5, minutes: 15)
        // Thursday, 2 nights done, tonight + 3 more possible → reachable.
        let thu = WeekClock(fractionElapsed: 0.5, daysLeftAfterToday: 3)
        #expect(!TargetEvaluator.isBehind(kind, TargetProgress(daysDoneThisWeek: [2, 3]), thu))
        // Saturday with 2 done: tonight + Sunday = 4 max → behind.
        let sat = WeekClock(fractionElapsed: 0.8, daysLeftAfterToday: 1)
        #expect(TargetEvaluator.isBehind(kind, TargetProgress(daysDoneThisWeek: [2, 3]), sat))
        #expect(!TargetEvaluator.isMissedToday(kind, TargetProgress(), WeekClock(fractionElapsed: 0.5, daysLeftAfterToday: 3, dayHasEnded: true)))
    }

    // 11 — Meditate on WFH days: after a meeting + 15 free; max 2 nudges.
    @Test func scenario11_CalendarTriggered() {
        let m = Moment(name: "Between meetings", conditions: [.wfhDay, .afterMeetingEnds(minGap: 15, windowMinutes: 10)], includedGoals: [goalA], maxNudgesPerDay: 2)
        #expect(m.isActive(in: MomentContext(now: date(11), freeMinutesNow: 25, minutesSinceMeetingEnded: 2, isWFHDay: true)))
        #expect(!m.isActive(in: MomentContext(now: date(11), freeMinutesNow: 10, minutesSinceMeetingEnded: 2, isWFHDay: true)))
        #expect(!m.isActive(in: MomentContext(now: date(11), freeMinutesNow: 25, minutesSinceMeetingEnded: 2, isWFHDay: false)))

        var policy = NotificationPolicy(budget: .handsOn)
        policy.maxPerGoalPerDay = m.maxNudgesPerDay
        let two = [NudgeRecord(goalID: goalA, kind: .moment, sentAt: date(9), outcome: .later),
                   NudgeRecord(goalID: goalA, kind: .moment, sentAt: date(11, 30), outcome: .later)]
        let third = NotificationPolicy.Request(goalID: goalA, kind: .moment, at: date(15))
        #expect(policy.decide(third, history: two, calendar: cal) == .deny("Goal's daily limit"))
    }
}

@Suite("v2 policies")
struct V2PolicyTests {

    @Test func budgetSpacingAndGaps() {
        let policy = NotificationPolicy(budget: .standard)
        let h = [NudgeRecord(goalID: goalB, kind: .moment, sentAt: date(9), gapStart: date(9))]
        #expect(policy.decide(.init(goalID: goalA, kind: .moment, at: date(10)), history: h, calendar: cal) == .deny("Too soon after the last nudge"))
        #expect(policy.decide(.init(goalID: goalA, kind: .moment, at: date(9, 10), gapStart: date(9)), history: h, calendar: cal) != .allow)
        #expect(policy.decide(.init(goalID: goalA, kind: .moment, at: date(12)), history: h, calendar: cal) == .allow)
        #expect(policy.decide(.init(goalID: goalA, kind: .moment, at: date(23)), history: h, calendar: cal) == .deny("Quiet hours"))
        #expect(policy.decide(.init(goalID: goalA, kind: .moment, at: date(12), sleepFocusOn: true), history: h, calendar: cal) == .deny("Sleep Focus"))
        #expect(policy.decide(.init(goalID: goalA, kind: .weeklyReview, at: date(23)), history: h, calendar: cal) == .allow)
    }

    @Test func backOff() {
        let policy = NotificationPolicy(budget: .standard)
        let ignored = (0..<3).map { NudgeRecord(goalID: goalA, kind: .moment, sentAt: date(20 + $0, 12), outcome: .ignored) }
        #expect(policy.isGoalBackedOff(goalA, history: ignored))
        let five = (0..<5).map { NudgeRecord(goalID: $0 % 2 == 0 ? goalA : goalB, kind: .moment, sentAt: date(19 + $0, 12), outcome: .ignored) }
        #expect(policy.effectiveBudget(history: five) == 2)
    }

    @Test func recapRules() {
        func p(_ s: LaunchSource, _ h: Int, changed: Bool = true, shown: Bool = false) -> RecapPresentation {
            RecapPolicy.presentation(source: s, now: date(h), mode: .fullScreenWhenPlanChanges, planChanged: changed,
                                     fullScreenShownToday: shown, justOnboarded: false, calendar: cal)
        }
        #expect(p(.appIcon, 8) == .fullScreen)
        #expect(p(.appIcon, 8, changed: false) == .banner)
        #expect(p(.appIcon, 8, shown: true) == .banner)
        #expect(p(.appIcon, 11) == .banner)
        #expect(p(.appIcon, 13) == .none)
        #expect(p(.notificationAction, 8) == .none)
        #expect(p(.widget, 8) == .none)
        #expect(p(.notificationBody, 8) == .banner)
    }

    @Test func reviewAdjustments() {
        #expect(ReviewAdjustment.lower.apply(toMinutes: 60) == 45)
        #expect(ReviewAdjustment.keep.apply(toMinutes: 60) == 60)
        #expect(ReviewAdjustment.raise.apply(toMinutes: 60) == 70)
        #expect(ReviewAdjustment.lower.apply(toMinutes: 5) == 5)
    }

    @Test func timeOfDayInsight() {
        let samples = [
            SessionSample(start: date(8), minutes: 20, completed: true),
            SessionSample(start: date(25, 8), minutes: 20, completed: true),
            SessionSample(start: date(24, 9), minutes: 20, completed: true),
            SessionSample(start: date(18), minutes: 5, completed: false),
            SessionSample(start: date(25, 19), minutes: 0, completed: false),
            SessionSample(start: date(24, 20), minutes: 20, completed: true),
        ]
        let insight = InsightEngine.timeOfDayInsight(goalTitle: "Guitar", samples: samples, calendar: cal)
        #expect(insight?.change == .moveToDayPart(.morning))
    }
}

private let goalA = UUID()
private let goalB = UUID()
