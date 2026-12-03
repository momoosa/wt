//
//  MomentBuilderTests.swift
//  MomentumTests
//
//  README §19 — moment builder conditions, "or" logic, phrases and auto names.
//

import Testing
import Foundation
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("Moment builder")
struct MomentBuilderTests {
    let run = UUID()
    let kitchen = UUID()

    private func title(_ id: UUID?) -> String {
        id == run ? "Run" : id == kitchen ? "Kitchen ten minutes" : "another goal"
    }

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now)!
    }

    // MARK: §19.7 — new conditions

    @Test func afterTwentyMinutesOfRunToday() {
        let c = MomentCondition.afterGoalProgress(goalID: run, amount: 20, unit: .minutes, period: .today)
        let at15 = MomentContext(goalProgress: [run: MomentGoalProgress(minutesToday: 15)])
        let at20 = MomentContext(goalProgress: [run: MomentGoalProgress(minutesToday: 20)])
        #expect(!c.holds(in: at15))
        #expect(c.holds(in: at20))
        #expect(!c.holds(in: MomentContext()))
    }

    @Test func afterSessionsThisWeek() {
        let c = MomentCondition.afterGoalProgress(goalID: run, amount: 3, unit: .sessions, period: .week)
        #expect(!c.holds(in: MomentContext(goalProgress: [run: MomentGoalProgress(sessionsWeek: 2)])))
        #expect(c.holds(in: MomentContext(goalProgress: [run: MomentGoalProgress(sessionsWeek: 3)])))
    }

    @Test func whileDoingKitchenOnlyWhileItRuns() {
        let c = MomentCondition.duringGoal(goalID: kitchen)
        #expect(c.holds(in: MomentContext(runningGoalID: kitchen)))
        #expect(!c.holds(in: MomentContext(runningGoalID: run)))
        #expect(!c.holds(in: MomentContext()))
    }

    // MARK: §19.8 — "or" inside a sticker, "and" across

    @Test func multiSelectHoldsIfAnyValueDoes() {
        #expect(MomentCondition.places([.home, .gym]).holds(in: MomentContext(place: .gym)))
        #expect(!MomentCondition.places([.home, .gym]).holds(in: MomentContext(place: .work)))
        #expect(MomentCondition.weathers([.sun, .dry]).holds(in: MomentContext(weather: .dry)))
        #expect(MomentCondition.moods([.low, .ok]).holds(in: MomentContext(mood: .ok)))

        let morningOrEvening = MomentCondition.timeWindows(
            [MomentTimeWindow(start: 360, end: 660), MomentTimeWindow(start: 1050, end: 1290)], days: [])
        #expect(morningOrEvening.holds(in: MomentContext(now: at(7))))
        #expect(morningOrEvening.holds(in: MomentContext(now: at(19))))
        #expect(!morningOrEvening.holds(in: MomentContext(now: at(13))))
    }

    @Test func momentNeedsEveryStickerToHold() {
        let m = Moment(name: "Sunny mornings at home",
                       conditions: [.place(.home), .weather(.sun), .timeWindow(start: 360, end: 660, days: [])])
        #expect(m.isActive(in: MomentContext(now: at(8), place: .home, weather: .sun)))
        #expect(!m.isActive(in: MomentContext(now: at(8), place: .home, weather: .rain)))
    }

    @Test func oldMomentsStillDecode() throws {
        let old = Moment(name: "Before work", conditions: [.place(.home), .timeWindow(start: 390, end: 540, days: [2, 3, 4, 5, 6])])
        let data = try JSONEncoder().encode([old])
        let back = try JSONDecoder().decode([Moment].self, from: data)
        #expect(back == [old])
    }

    // MARK: Builder ↔ Moment

    @Test func stickersRoundTrip() {
        var place = BuilderCondition(type: .place)
        place.places = [.home, .gym]
        #expect(place.condition == .places([.home, .gym]))
        #expect(BuilderCondition.from(place.condition)?.places.sorted { $0.rawValue < $1.rawValue } == [.gym, .home])

        var single = BuilderCondition(type: .weather)
        single.weathers = [.rain]
        #expect(single.condition == .weather(.rain))

        var goal = BuilderCondition(type: .goal, defaultGoal: run)
        goal.amount = 20
        #expect(goal.condition == .afterGoalProgress(goalID: run, amount: 20, unit: .minutes, period: .today))
    }

    @Test func draftKeepsConditionsTheBuilderCantDraw() {
        let wfh = Moment(name: "Between meetings · WFH days", conditions: [.afterMeetingEnds(minGap: 15, windowMinutes: 30), .wfhDay])
        let draft = MomentBuilderDraft(moment: wfh)
        #expect(draft.stickers.map(\.type) == [.calendar])
        #expect(draft.preserved == [.wfhDay])
        let saved = draft.moment(name: wfh.name)
        #expect(saved.conditions.contains(.wfhDay))
        #expect(saved.conditions.contains(.afterMeetingEnds(minGap: 15, windowMinutes: 10)))
    }

    // MARK: §19.4 — phrases

    @Test func phrases() {
        var place = BuilderCondition(type: .place); place.places = [.home, .gym]
        #expect(MomentWords.phrase(place, goalTitle: title) == "at home or the gym")

        var time = BuilderCondition(type: .time); time.days = .weekdays
        #expect(MomentWords.phrase(time, goalTitle: title) == "in the morning on weekdays")
        time.windows = [MomentTimeWindow(start: 435, end: 570)]
        time.days = .every
        #expect(MomentWords.phrase(time, goalTitle: title) == "07:15–09:30")

        var weather = BuilderCondition(type: .weather); weather.weathers = [.sun, .dry]
        #expect(MomentWords.phrase(weather, goalTitle: title) == "it's sunny or dry")

        var after = BuilderCondition(type: .goal, defaultGoal: run)
        #expect(MomentWords.phrase(after, goalTitle: title) == "after 20 min of Run today")
        after.unit = .sessions; after.amount = 3; after.period = .week
        #expect(MomentWords.phrase(after, goalTitle: title) == "after 3 × Run this week")

        var during = BuilderCondition(type: .goal, defaultGoal: kitchen); during.goalMode = .during
        #expect(MomentWords.phrase(during, goalTitle: title) == "while I'm doing kitchen ten minutes")

        var gap = BuilderCondition(type: .calendar)
        #expect(MomentWords.phrase(gap, goalTitle: title) == "I have 20+ min free")
        gap.calendarMode = .afterMeeting
        #expect(MomentWords.phrase(gap, goalTitle: title) == "right after a meeting")

        var focus = BuilderCondition(type: .focus); focus.focuses = [.work, .reading]
        #expect(MomentWords.phrase(focus, goalTitle: title) == "in Work or Reading Focus")
    }

    // MARK: §19.5 — auto names

    @Test func autoNames() {
        func name(_ build: () -> [BuilderCondition]) -> String { MomentWords.autoName(build(), goalTitle: title) }

        #expect(name {
            var w = BuilderCondition(type: .weather); w.weathers = [.sun]
            return [w, BuilderCondition(type: .time), BuilderCondition(type: .place)]
        } == "Sunny mornings at home")

        #expect(name {
            var w = BuilderCondition(type: .weather); w.weathers = [.rain]
            var t = BuilderCondition(type: .time); t.windows = [MomentTimeWindow(start: 1050, end: 1290)]
            return [w, t, BuilderCondition(type: .place)]
        } == "Rainy evenings at home")

        #expect(name {
            [BuilderCondition(type: .goal, defaultGoal: run), BuilderCondition(type: .place)]
        } == "After run at home")

        #expect(name {
            var c = BuilderCondition(type: .calendar); c.calendarMode = .afterMeeting
            return [c, BuilderCondition(type: .place), BuilderCondition(type: .mood)]
        } == "Between meetings at home when drained")

        #expect(name { [BuilderCondition(type: .bedtime), BuilderCondition(type: .place)] } == "Before bed at home")

        // Scenario 2 and §19.8 plurals.
        #expect(name {
            var t = BuilderCondition(type: .time)
            t.windows = [MomentTimeWindow(start: 360, end: 660), MomentTimeWindow(start: 1050, end: 1290)]
            return [t, BuilderCondition(type: .place)]
        } == "Mornings & evenings at home")

        #expect(name {
            var w = BuilderCondition(type: .weather); w.weathers = [.sun, .dry]
            var p = BuilderCondition(type: .place); p.places = [.home, .gym]
            return [w, BuilderCondition(type: .time), p]
        } == "Sunny or dry mornings at home or gym")
    }

    // MARK: §19.6 — gut check wording

    @Test func gutCheckTones() {
        #expect(MomentFrequency(timesLastWeek: 0, next: nil).text == "Rare — less than once a week. Try fewer stickers.")
        #expect(MomentFrequency(timesLastWeek: 12, next: nil).text == "Very often — about 12× last week. Add a sticker to narrow it.")
        #expect(MomentFrequency(timesLastWeek: 4, next: "Sat ~08:40").text == "About 4× last week · next likely Sat ~08:40")
    }
}
