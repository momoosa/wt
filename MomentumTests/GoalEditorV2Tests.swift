//
//  GoalEditorV2Tests.swift
//  MomentumTests
//
//  README §17.11: each scenario artboard is a test case — creating it must give
//  the same sentence facts, "If you miss one" text, preview line and session summary.
//

import Testing
import Foundation
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("Goal editor v2")
struct GoalEditorV2Tests {

    private func miss(_ d: GoalDraft) -> String { String(d.missLine.text.characters) }

    private func draft(_ build: (inout GoalDraft) -> Void) -> GoalDraft {
        var d = GoalDraft()
        d.title = "Goal"
        build(&d)
        return d
    }

    // MARK: Scenarios (README §16)

    @Test func scenario01_Dermadry() {
        let d = draft { $0.apply(.sessionsPerWeek(min: 5, stretch: 5)); $0.minutes = 20 }
        #expect(miss(d) == "Missed days don't stack — the weekly count is the truth. It moves up late in the week if you're behind.")
        #expect(d.weeklyLoad == "≈ 1h 40m a week")
        #expect(d.newProgress == "0 of 5 this week")
    }

    @Test func scenario02_MeditateMorningOrEvening() {
        let d = draft { $0.apply(.daily(minutes: 10)) }
        #expect(miss(d) == "Skip a moment and it waits for the next one. Only counts as missed at the end of the day.")
        #expect(d.weeklyLoad == "≈ 1h 10m a week")
        #expect(d.newProgress == "0 of 7 this week")
    }

    @Test func scenario03_NurosymRange() {
        let d = draft { $0.apply(.sessionsPerWeek(min: 3, stretch: 5)); $0.minutes = 30 }
        #expect(miss(d) == "Momentum pushes for 3. Sessions 4–5 are offered as gentle extras — never catch-up.")
        #expect(d.weeklyLoad == "≈ 1h 30m–2h 30m a week")
        #expect(d.newProgress == "0 of 3–5 this week")
        #expect(d.target == .sessionsPerWeek(min: 3, stretch: 5))
    }

    @Test func scenario04_WeekendClean() {
        let d = draft { $0.apply(.sessionsPerWeek(min: 1, stretch: 1)); $0.minutes = 60; $0.limits = [.weekends] }
        #expect(d.weeklyLoad == "≈ 1h a week")
        #expect(d.newProgress == "0 of 1 this week")
        #expect(GoalLimit.weekends.label == "Weekends only")
    }

    @Test func scenario05_WalkWhenDry() {
        let dry = Moment(name: "Dry evening", conditions: [.weather(.dry)])
        let d = draft { $0.apply(.opportunistic) }
        #expect(miss(d) == "Never missed, never in catch-up. It appears when its moment does and vanishes without guilt.")
        #expect(d.weeklyLoad == "no target")
        #expect(d.newProgress == "No target")
        #expect(d.showsUp(firstMoment: dry, momentCount: 2) == "Shows up when it's a dry evening +1")
        #expect(d.showsUp(firstMoment: nil, momentCount: 0) == "Shows up when it fits")
        let beforeWork = Moment(name: "Before work", conditions: [])
        #expect(d.showsUp(firstMoment: beforeWork, momentCount: 1) == "Shows up before work")
        let custom = Moment(name: "Lunch walk", conditions: [])
        #expect(d.showsUp(firstMoment: custom, momentCount: 1) == "Shows up when “Lunch walk” lands")
    }

    @Test func dailyRoutineLoadFollowsSentenceMinutes() {
        let d = draft { $0.apply(.daily(minutes: 20)); $0.session = .intervals; $0.items = IntervalTemplates.items(named: "Foot rehab") }
        #expect(d.weeklyLoad == "≈ 2h 20m a week")
        #expect(d.perSessionMinutes == 20)
    }

    @Test func scenario06_StretchingRoutine() {
        let d = draft { $0.apply(.daily(minutes: 3)); $0.session = .intervals; $0.items = IntervalTemplates.items(named: "Stretch 6 × 30s") }
        #expect(d.sessionSummary == "6 steps · 3 min")
        #expect(d.sessionMinutes == 3)
    }

    @Test func scenario07_Water() {
        let d = draft { $0.apply(.countPerDay(8, spacingMinutes: 120)); $0.session = .tick }
        #expect(miss(d) == "One reminder at a time, about 2h after the last. Never all at once.")
        #expect(d.weeklyLoad == "56 a week")
        #expect(d.newProgress == "0 of 8 today")
        #expect(d.showsUp(firstMoment: nil, momentCount: 0) == "Spaced through the day")
    }

    @Test func scenario08_PhysioReps() {
        let items: [IntervalItem] = [.step(.counter("Clamshells", "3 × 12")), .step(.counter("Bridges", "3 × 10")), .step(.counter("Band rows", "3 × 15"))]
        let d = draft { $0.session = .intervals; $0.items = items }
        #expect(d.sessionSummary == "3 exercises")
    }

    @Test func scenario09_MedicationCritical() {
        let d = draft { $0.apply(.fixedTime(minuteOfDay: 21 * 60, critical: true)); $0.session = .tick }
        #expect(miss(d) == "Top of Today from 30 min before, an alert at 21:00 and one follow-up. Doesn't use your nudge budget.")
        #expect(d.missLine.critical)
        #expect(d.weeklyLoad == "7 a week")
        #expect(d.newProgress == "Daily at 21:00")
        #expect(d.showsUp(firstMoment: nil, momentCount: 0) == "Top of Today from 20:30")
    }

    @Test func scenario10_ReadMostNights() {
        let d = draft { $0.apply(.mostDays(perWeek: 5, minutes: 15)) }
        #expect(miss(d) == "Missing a night is fine. Only behind when 5 is out of reach this week.")
        #expect(d.weeklyLoad == "≈ 1h 15m a week")
        #expect(d.newProgress == "0 of 5 days this week")
    }

    @Test func scenario11_MeditateWFHShortVersion() {
        let d = draft { $0.apply(.daily(minutes: 10)); $0.shortMinutes = 2 }
        #expect(miss(d) == "Skip a moment and it waits for the next one. Only counts as missed at the end of the day — with a 2-min version at night.")
    }

    @Test func guitarMinutesPerWeek() {
        let d = draft { $0.apply(.minutesPerWeek(60)); $0.minutes = 20 }
        #expect(miss(d) == "Minutes count wherever they land. Behind pace shows Catch up; no streaks.")
        #expect(d.weeklyLoad == "1h a week")
        #expect(d.newProgress == "0 of 60 min this week")
    }

    // MARK: Intervals

    @Test func intervalSummaries() {
        #expect(IntervalItem.summary(IntervalTemplates.items(named: "Run / walk")) == "6 × Run 4m / Walk 1m · 39 min")
        #expect(IntervalItem.summary(IntervalTemplates.items(named: "Foot rehab")) == "10 Toe curls → 2 × Heel stretch 30s")
        // Toe curls, heel stretch, rest, heel stretch: no rest after the last repeat.
        #expect(IntervalItem.expand(IntervalTemplates.items(named: "Foot rehab")).map(\.name)
                == ["Toe curls", "Heel stretch · 1 of 2", "Rest", "Heel stretch · 2 of 2"])
    }

    @Test("Any step repeats, with a break between: 10 × 1 rep, 3 × 30 s")
    func repeatedSteps() {
        let items: [IntervalItem] = [.step(.counter("Push-up", "1").repeated(10, rest: 20)),
                                     .step(.timed("Plank", 30).repeated(3))]
        let steps = IntervalItem.expand(items)
        #expect(steps.count == 10 + 9 + 3)
        #expect(steps.filter { $0.name == "Rest" }.allSatisfy { $0.seconds == 20 && !$0.isEffort })
        #expect(steps.last?.name == "Plank · 3 of 3")
        #expect(IntervalItem.totalSeconds(items) == 9 * 20 + 3 * 30)
        #expect(IntervalItem.summary(items) == "10 × 1 Push-up → 3 × Plank 30s")
    }

    @Test("Routines saved before repeats existed still load")
    func oldStepsDecode() throws {
        let old = #"[{"step":{"_0":{"id":"6F9B2C1E-0000-4000-8000-000000000001","name":"Stretch","kind":"effort","measure":{"timed":{"seconds":30}}}}}]"#
        let items = try JSONDecoder().decode([IntervalItem].self, from: Data(old.utf8))
        guard case .step(let s)? = items.first else { Issue.record("no step"); return }
        #expect(s.times == 1 && s.restBetween == 0 && s.seconds == 30)
    }

    @Test func layoutRoundTripsThroughJSON() throws {
        let items = IntervalTemplates.items(named: "Foot rehab")
        let data = try JSONEncoder().encode(items)
        #expect(try JSONDecoder().decode([IntervalItem].self, from: data) == items)
    }

    @Test func rhythmSwitchDefaults() {
        var d = GoalDraft()
        d.setRhythm(.count)
        #expect(d.session == .tick)
        d.session = .intervals
        d.setRhythm(.fixed)
        #expect(d.session == .intervals)   // set time keeps intervals
        d.critical = true
        d.setRhythm(.day)
        #expect(!d.critical)
    }

    // MARK: Describe it → editor (README §17.10)

    @Test func parsesWater() {
        let d = GoalDescriptionParser.parse("Drink water 8 times a day", moments: [], goals: [])
        #expect(d.title == "Drink water")
        #expect(d.target == .countPerDay(8, spacingMinutes: 120))
        #expect(d.session == .tick)
        #expect(d.theme == .chores)
    }

    @Test func parsesMedication() {
        let d = GoalDescriptionParser.parse("Take my medication at 9pm", moments: [], goals: [])
        #expect(d.title == "Take my medication")
        #expect(d.target == .fixedTime(minuteOfDay: 21 * 60, critical: true))
        #expect(d.session == .tick)
    }

    @Test func parsesWeatherWalkAndAddsMoment() {
        let d = GoalDescriptionParser.parse("Walk when the weather is good", moments: [], goals: [])
        #expect(d.title == "Walk")
        #expect(d.rhythm == .whenever)
        #expect(d.pendingMoments.map(\.name) == ["Dry evening"])
        #expect(d.directMoments == Set(d.pendingMoments.map(\.id)))

        let existing = Moment(name: "Dry evening", conditions: [.weather(.dry)])
        let reused = GoalDescriptionParser.parse("Walk when the weather is good", moments: [existing], goals: [])
        #expect(reused.pendingMoments.isEmpty)
        #expect(reused.directMoments == [existing.id])
    }

    @Test func parsesRange() {
        let d = GoalDescriptionParser.parse("Nurosym 3 to 5 times a week", moments: [], goals: [])
        #expect(d.title == "Nurosym")
        #expect(d.target == .sessionsPerWeek(min: 3, stretch: 5))
    }

    @Test func parsesMostNights() {
        let d = GoalDescriptionParser.parse("Read most nights before bed", moments: [], goals: [])
        #expect(d.title == "Read")
        #expect(d.target == .mostDays(perWeek: 5, minutes: 15))
        #expect(d.limits.contains(.onlyAfter(minute: 19 * 60)))
        #expect(d.screenFree)
    }

    @Test func parsesDailyRoutine() {
        let d = GoalDescriptionParser.parse("Stretch every day — 6 stretches", moments: [], goals: [])
        #expect(d.title == "Stretch")
        #expect(d.rhythm == .day)
        #expect(d.session == .intervals)
        #expect(d.sessionSummary == "6 steps · 3 min")
        #expect(d.minutes == 3)
    }

    @Test func parsesMeetingsMoment() {
        let d = GoalDescriptionParser.parse("Meditate between meetings", moments: [], goals: [])
        #expect(d.title == "Meditate")
        #expect(d.target == .daily(minutes: 10))
        #expect(d.pendingMoments.first?.conditions == [.afterMeetingEnds(minGap: 15, windowMinutes: 30), .wfhDay])
    }

    @Test func unparsedFallsBackToThreeTimesAWeek() {
        let d = GoalDescriptionParser.parse("Guitar practice", moments: [], goals: [])
        #expect(d.title == "Guitar practice")
        #expect(d.target == .sessionsPerWeek(min: 3, stretch: 3))
        #expect(d.minutes == 20)
        #expect(d.theme == .create)
    }

    // MARK: Packs

    @Test func sleepBetterPackIsWellFormed() {
        let pack = GoalPacks.sleepBetter
        #expect(pack.items.allSatisfy { $0.draft.isValid })
        #expect(Set(pack.items.map { $0.draft.title.lowercased() }).count == pack.items.count)
        #expect(pack.items.filter { $0.onByDefault }.count == 4)
    }

    @Test func sleepBetterSummaries() {
        let byID = Dictionary(uniqueKeysWithValues: GoalPacks.sleepBetter.items.map { ($0.id, $0.draft) })
        #expect(byID["morning-walk"]?.compactSummary == "15 min every day · only before 11:00")
        #expect(byID["midday-walk"]?.compactSummary == "15 min on 5 of 7 days · only 11:30–14:30")
        #expect(byID["screen-free-hour"]?.compactSummary == "1h every day · only after 20:00 · screen-free")
        #expect(byID["wake-time"]?.compactSummary == "Daily at 07:00 · tick it off")
        #expect(byID["wake-time"]?.missLine.critical == false)
    }

    // MARK: Duration input (README §17.9)

    @Test(arguments: [
        ("35", 35), ("35m", 35), ("35 min", 35), ("1h", 60), ("1h 15", 75), ("1 hr 15 min", 75), ("1:30", 90), ("90s", 2),
    ])
    func parsesMinutes(input: String, expected: Int) {
        #expect(EditorFormat.parseDuration(input, seconds: false) == expected)
    }

    @Test func parsesSeconds() {
        #expect(EditorFormat.parseDuration("90s", seconds: true) == 90)
        #expect(EditorFormat.parseDuration("1:30", seconds: true) == 90)
        #expect(EditorFormat.parseDuration("35", seconds: true) == 35 * 60)   // a bare number means minutes
        #expect(EditorFormat.parseDuration("soon", seconds: true) == nil)
    }

    @Test func formats() {
        #expect(EditorFormat.minutes(45) == "45 min")
        #expect(EditorFormat.minutes(75) == "1h 15m")
        #expect(EditorFormat.seconds(90) == "1:30")
        #expect(EditorFormat.seconds(240) == "4m")
        #expect(EditorFormat.reps("10") == "10 reps")
        #expect(EditorFormat.reps("3 × 12") == "3 × 12")
    }
}
