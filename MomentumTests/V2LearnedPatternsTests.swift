import CoreLocation
import Foundation
import Testing
import MomentumKit
@testable import Momentum

@Suite("Learned times and places")
struct V2LearnedPatternsTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!
        return c
    }

    /// `daysAgo` before Thursday 17 Dec 2026, at h:m.
    private func at(_ daysAgo: Int, _ h: Int, _ m: Int = 0) -> Date {
        let base = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: h, minute: m))!
        return calendar.date(byAdding: .day, value: -daysAgo, to: base)!
    }

    @Test("Learns a habit from the first start of each day")
    func learnsTime() throws {
        // Weekdays around 07:30; one day also restarted at 18:00.
        let starts = [at(1, 7, 25), at(2, 7, 40), at(3, 7, 30), at(3, 18), at(7, 7, 35), at(8, 12)]
        let usual = try #require(UsualTime.learn(from: starts, now: at(0, 9), calendar: calendar))
        #expect(usual.minute == 7 * 60 + 30)
        #expect(usual.days == 4 && usual.of == 5)
    }

    @Test("No habit from scattered or too few starts")
    func noHabit() {
        #expect(UsualTime.learn(from: [at(1, 7), at(2, 7)], now: at(0, 9), calendar: calendar) == nil)
        #expect(UsualTime.learn(from: [at(1, 7), at(2, 12), at(3, 16), at(4, 21)], now: at(0, 9), calendar: calendar) == nil)
    }

    @Test("Today's and month-old starts don't count")
    func lookback() {
        let starts = [at(0, 7), at(30, 7), at(31, 7), at(1, 7)]
        #expect(UsualTime.learn(from: starts, now: at(0, 9), calendar: calendar) == nil)
    }

    @Test("Weekends learn apart once they have enough days")
    func weekends() throws {
        // Thu 17 Dec: 12, 13 are the weekend before.
        let weekdays = [at(1, 7), at(2, 7), at(3, 7), at(4, 7)]
        let weekend = [at(4 + 1, 10), at(4 + 2, 10), at(11, 10), at(12, 10)]  // Sat/Sun 12–13, 5–6 Dec
        let saturday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 9))!
        let onSaturday = try #require(UsualTime.learn(from: weekdays + weekend, now: saturday, calendar: calendar))
        #expect(onSaturday.minute == 10 * 60)
        let onWeekday = try #require(UsualTime.learn(from: weekdays + weekend, now: at(0, 6), calendar: calendar))
        #expect(onWeekday.minute == 7 * 60)
    }

    @Test("Closest at the usual time, gone an hour away")
    func closeness() {
        let usual = UsualTime(minute: 7 * 60 + 30, days: 4, of: 5)
        #expect(usual.closeness(at: at(0, 7, 30), calendar: calendar) == 1)
        #expect(usual.closeness(at: at(0, 8), calendar: calendar) == 0.5)
        #expect(usual.closeness(at: at(0, 9), calendar: calendar) == 0)
    }

    @Test("Where you are: a saved place, out, or unknown")
    func currentPlace() {
        #expect(PlaceStore.current(inside: [], saved: []) == nil)
        #expect(PlaceStore.current(inside: [], saved: [.home]) == .out)
        #expect(PlaceStore.current(inside: [.gym, .home], saved: [.home, .gym]) == .home)
        // Inside a place that's since been removed.
        #expect(PlaceStore.current(inside: [.work], saved: [.home]) == .out)
    }

    @Test("A usual place needs 3 starts and most of them")
    func usualPlace() {
        #expect(PlaceStore.usual(in: [.home, .home, .home, .gym]) == .home)
        #expect(PlaceStore.usual(in: [.home, .home]) == nil)
        #expect(PlaceStore.usual(in: [.home, .home, .home, .gym, .gym, .gym]) == nil)
        #expect(PlaceStore.usual(in: [.out, .out, .out]) == nil)
    }
}

extension V2LearnedPatternsTests {
    @Test("A location is inside the places it falls in")
    func insidePlaces() {
        let home = SavedPlace(latitude: 51.5007, longitude: -0.1246, radius: 100)
        let gym = SavedPlace(latitude: 51.53, longitude: -0.08, radius: 100)
        func at(_ lat: Double, _ lon: Double) -> CLLocation {
            CLLocation(coordinate: .init(latitude: lat, longitude: lon), altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 10, timestamp: .now)
        }
        #expect(PlaceStore.inside(at(51.5009, -0.1246), of: [.home: home, .gym: gym]) == [.home])   // ~20 m away
        #expect(PlaceStore.inside(at(51.52, -0.10), of: [.home: home, .gym: gym]).isEmpty)
    }
}
