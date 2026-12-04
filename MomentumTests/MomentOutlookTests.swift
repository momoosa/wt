//
//  MomentOutlookTests.swift
//  MomentumTests
//
//  When does a moment next happen, and how Today's "Later" list groups it —
//  one test per kind of condition.
//

import Testing
import Foundation
@testable import Momentum
@testable import MomentumKit

@MainActor
@Suite("Moment outlook")
struct MomentOutlookTests {

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = 2
        return c
    }

    /// Thursday 3 Dec 2026, 10:00 UTC.
    private var thursday10: Date { date(day: 3, hour: 10) }

    private func date(day: Int, hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func moment(_ conditions: [MomentCondition], name: String = "M") -> Moment {
        Moment(name: name, conditions: conditions)
    }

    private func outlook(_ m: Moment, ctx: MomentContext? = nil, forecast: MomentForecast = MomentForecast()) -> MomentOutlook {
        MomentOutlookEngine.outlook(for: m, context: ctx ?? MomentContext(now: thursday10), forecast: forecast, calendar: calendar)
    }

    // MARK: Time

    @Test func weekendMomentOnAThursdayIsSaturdayMorning() {
        let m = moment([.timeWindows([MomentTimeWindow(start: 6 * 60, end: 11 * 60 + 30)], days: [1, 7])])
        let o = outlook(m)
        #expect(o.when == .at(date(day: 5, hour: 6), dayOnly: false))
        #expect(o.waitsOn.isEmpty)
        #expect(MomentOutlookEngine.promotedWeekdays([m]) == [1, 7])
    }

    @Test func laterTodayWindow() {
        let o = outlook(moment([.timeWindow(start: 17 * 60 + 30, end: 21 * 60 + 30, days: [])]))
        #expect(o.when == .at(date(day: 3, hour: 17, minute: 30), dayOnly: false))
    }

    @Test func activeMomentIsNow() {
        let o = outlook(moment([.timeWindow(start: 9 * 60, end: 11 * 60, days: [])]))
        #expect(o.when == .now)
    }

    // MARK: Weather

    @Test func sunnyComesFromTheForecast() {
        let hours = (10...20).map { h in
            MomentForecastHour(start: date(day: 3, hour: h), weather: h >= 14 ? [.sun, .dry] : [.dry])
        }
        let ctx = MomentContext(now: thursday10, weatherTags: [.dry])
        let o = outlook(moment([.weathers([.sun])]), ctx: ctx, forecast: MomentForecast(hours: hours))
        #expect(o.when == .at(date(day: 3, hour: 14), dayOnly: false))
        #expect(o.weatherFromForecast == [.sun])
    }

    @Test func noSunInTheForecastIsUntimed() {
        let hours = (0..<24).map { MomentForecastHour(start: thursday10.addingTimeInterval(Double($0) * 3600), weather: [.rain]) }
        let ctx = MomentContext(now: thursday10, weatherTags: [.rain])
        let o = outlook(moment([.weather(.sun)]), ctx: ctx, forecast: MomentForecast(hours: hours))
        #expect(o.when == .unknown)
        #expect(o.notInForecast)
    }

    @Test func sunnyWeekendBeyondTheForecastWaitsOnTheWeather() {
        let m = moment([.timeWindows([MomentTimeWindow(start: 6 * 60, end: 11 * 60 + 30)], days: [1, 7]), .weathers([.sun])])
        let o = outlook(m, ctx: MomentContext(now: thursday10, weatherTags: [.dry]))
        #expect(o.when == .at(date(day: 5, hour: 6), dayOnly: false))
        #expect(o.waitsOn == [.weathers([.sun])])
        #expect(!o.notInForecast)
    }

    @Test func weatherTags() {
        #expect(MomentForecast.tags(isClear: true, isRain: false, isDaylight: true, celsius: 24) == [.sun, .dry, .warm])
        #expect(MomentForecast.tags(isClear: true, isRain: false, isDaylight: false, celsius: 5) == [.dry, .cold])
        #expect(MomentForecast.tags(isClear: false, isRain: true, isDaylight: true, celsius: 12) == [.rain])
        // A sunny reading also satisfies a "dry" moment now.
        let ctx = MomentContext(now: thursday10, weather: .sun, weatherTags: [.sun, .dry])
        #expect(MomentCondition.weather(.dry).holds(in: ctx))
    }

    // MARK: Unpredictable conditions

    @Test func gymWaitsOnThePlace() {
        let o = outlook(moment([.places([.gym])]))
        #expect(o.when == .unknown)
        #expect(o.waitsOn == [.places([.gym])])
    }

    @Test func homeEveningsIsTimedAndWaitsOnHome() {
        let o = outlook(moment([.place(.home), .timeWindow(start: 17 * 60 + 30, end: 21 * 60 + 30, days: [])]))
        #expect(o.when == .at(date(day: 3, hour: 17, minute: 30), dayOnly: false))
        #expect(o.waitsOn == [.place(.home)])
    }

    @Test func afterAnotherGoalWaitsOnIt() {
        let other = UUID()
        let o = outlook(moment([.afterGoalCompleted(goalID: other, withinMinutes: 60)]))
        #expect(o.when == .unknown)
        #expect(o.waitsOn == [.afterGoalCompleted(goalID: other, withinMinutes: 60)])
    }

    @Test func afterGoalWindowAlreadyPassedMovesToTomorrow() {
        let other = UUID()
        let ctx = MomentContext(now: thursday10, completedToday: [other: date(day: 3, hour: 7)])
        let o = outlook(moment([.afterGoalCompleted(goalID: other, withinMinutes: 60)]), ctx: ctx)
        // Tomorrow, after the default night: the day is known, the hour isn't.
        #expect(o.when == .at(date(day: 4, hour: 6), dayOnly: true))
    }

    // MARK: Bedtime & calendar

    @Test func beforeBedUsesTheBedtime() {
        let o = outlook(moment([.beforeBedtime(minutes: 60)]), forecast: MomentForecast(bedtimeMinute: 23 * 60, wakeMinute: 7 * 60))
        #expect(o.when == .at(date(day: 3, hour: 22), dayOnly: false))
    }

    @Test func freeGapAndAfterMeetingUseTodaysCalendar() {
        let busy = [DateInterval(start: date(day: 3, hour: 9), end: date(day: 3, hour: 12))]
        let fc = MomentForecast(busyToday: busy)
        #expect(outlook(moment([.freeGap(minMinutes: 30)]), forecast: fc).when == .at(date(day: 3, hour: 12), dayOnly: false))
        #expect(outlook(moment([.afterMeetingEnds(minGap: 15, windowMinutes: 10)]), forecast: fc).when
                == .at(date(day: 3, hour: 12), dayOnly: false))
        // Without calendar access it can't be timed today; tomorrow is unknown too.
        #expect(outlook(moment([.freeGap(minMinutes: 30)])).when == .unknown)
    }

    // MARK: Pace

    @Test func promotedClockOnlyCountsPromotedDays() {
        let base = WeekClock(fractionElapsed: 0.5, daysLeftAfterToday: 3, now: thursday10)
        // Week starts Monday 30 Nov 2026.
        let c = MomentOutlookEngine.clock(base, weekStart: calendar.date(from: DateComponents(year: 2026, month: 11, day: 30))!,
                                          promoted: [1, 7], calendar: calendar)
        #expect(c.fractionElapsed == 0)
        #expect(c.daysLeftAfterToday == 2)
    }

    // MARK: Later groups

    @Test func singleGoalsFoldAndPairsGetAHeading() {
        let now = thursday10
        let sat = date(day: 5, hour: 7), sun = date(day: 6, hour: 8)
        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        let groups = TodayLater.groups([
            (a, LaterSlot(date: sat)),
            (b, LaterSlot(date: sun)),
            (c, LaterSlot(waitsOn: [.places([.gym])])),
            (d, .fits),
        ], now: now, calendar: calendar)
        #expect(groups.map(\.title) == ["Also fits now", "For the weekend", "When you're at the gym"])
        #expect(groups[1].ids == [a, b])
        #expect(groups[2].ids == [c])

        // Two leftovers from different groups fold together.
        let e = UUID()
        let more = TodayLater.groups([(a, LaterSlot(date: sat)), (b, LaterSlot(date: sun)),
                                      (c, LaterSlot(waitsOn: [.places([.gym])])), (e, LaterSlot(date: date(day: 4, hour: 8)))],
                                     now: now, calendar: calendar)
        #expect(more.map(\.title) == ["For the weekend", "More later"])
        #expect(more[1].ids == [e, c])
    }

    @Test func conditionsComeBeforeLaterTodayAndTomorrow() {
        let a = UUID(), b = UUID(), c = UUID(), d = UUID(), e = UUID(), f = UUID()
        let groups = TodayLater.groups([
            (a, LaterSlot(date: date(day: 3, hour: 17))),
            (b, LaterSlot(date: date(day: 3, hour: 18))),
            (c, LaterSlot(date: date(day: 4, hour: 8))),
            (d, LaterSlot(date: date(day: 4, hour: 9))),
            (e, LaterSlot(waitsOn: [.place(.home)])),
            (f, LaterSlot(waitsOn: [.place(.home)])),
        ], now: thursday10, calendar: calendar)
        #expect(groups.map(\.title) == ["When you're at home", "Later today", "Tomorrow"])
    }

    @Test func aLoneGroupKeepsItsName() {
        let groups = TodayLater.groups([(UUID(), LaterSlot(date: date(day: 5, hour: 7)))], now: thursday10, calendar: calendar)
        #expect(groups.map(\.title) == ["For the weekend"])
    }

    @Test func conditionGroupTitles() {
        let a = UUID(), b = UUID()
        let groups = TodayLater.groups([
            (a, LaterSlot(waitsOn: [.places([.gym, .home])])),
            (b, LaterSlot(waitsOn: [.places([.home, .gym])])),
        ], now: thursday10, calendar: calendar)
        #expect(groups.map(\.title) == ["When you're at home or the gym"])
        #expect(TodayLater.whenTitle(.focuses([.work]), goalTitle: { _ in nil }) == "In Work Focus")
        #expect(TodayLater.whenTitle(.weathers([.sun]), goalTitle: { _ in nil }) == "When it's sunny")
    }

    @Test func reasons() {
        let now = thursday10
        let sat = LaterSlot(date: date(day: 5, hour: 7), waitsOn: [.weathers([.sun])])
        #expect(TodayLater.reason(sat, now: now, calendar: calendar) == "Saturday morning · if it's sunny")
        let rain = LaterSlot(waitsOn: [.weather(.sun)], notInForecast: true)
        #expect(TodayLater.reason(rain, now: now, calendar: calendar) == "No sun in the forecast yet")
        let gym = LaterSlot(waitsOn: [.place(.gym)])
        #expect(TodayLater.reason(gym, now: now, calendar: calendar) == "When you're at the gym")
        let sunny = LaterSlot(date: date(day: 3, hour: 14), forecastWeather: [.sun])
        #expect(TodayLater.reason(sunny, now: now, calendar: calendar)?.hasPrefix("Sunny from ") == true)
        let far = LaterSlot(date: date(day: 7, hour: 0), dayOnly: true)
        #expect(TodayLater.reason(far, now: now, calendar: calendar) == "Monday")
    }
}
