import Foundation
import Testing
import MomentumKit
@testable import Momentum

@Suite("Finish by")
struct V2FinishByTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!
        return c
    }

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: hour, minute: minute))!
    }

    private func promise(_ deadline: Date, lead: TimeInterval = 1200, isTimed: Bool = true) -> FinishBy {
        FinishBy(goalID: UUID(), sessionID: UUID(), dayID: "d", title: "Read", theme: "side", symbol: "book",
                 deadline: deadline, lead: lead, isTimed: isTimed)
    }

    @Test("A 20-minute goal due at 18:00 has to start by 17:40")
    func lastSafeStart() {
        #expect(promise(at(18)).lastSafeStart == at(17, 40))
    }

    @Test("Urgent for the last half hour only")
    func urgent() {
        #expect(!FinishBy.isUrgent(at(18), at: at(17, 29)))
        #expect(FinishBy.isUrgent(at(18), at: at(17, 30)))
    }

    @Test("Only offers times that can still be met, all today")
    func options() {
        let morning = FinishBy.options(lead: 1200, now: at(9, 5), calendar: calendar)
        #expect(morning == [at(9, 30), at(10, 30), at(12), at(15)])
        let evening = FinishBy.options(lead: 1200, now: at(22, 10), calendar: calendar)
        #expect(evening == [at(22, 30), at(23, 30)])
        #expect(FinishBy.options(lead: 3600, now: at(23, 30), calendar: calendar).isEmpty)
    }

    @Test("The soonest finish leaves room for the whole goal")
    func earliest() {
        #expect(FinishBy.earliest(lead: 1200, now: at(9, 1)) == at(9, 25))
    }

    @Test("Finds when the amount was reached, across entries and out of order")
    func reached() {
        let entries = [(start: at(12), end: at(12, 30)), (start: at(9), end: at(9, 10))]
        #expect(FinishBy.reached(1200, in: entries) == at(12, 10))
        #expect(FinishBy.reached(3600, in: entries) == nil)
    }

    @Test("The alert says how long it takes and when it's due")
    @MainActor func alertText() {
        let timed = FinishByAlerts.startText(promise(at(18)))
        #expect(timed.title == "Start Read now")
        #expect(timed.body.hasPrefix("It needs 20 min."))
        #expect(FinishByAlerts.startText(promise(at(18), lead: 600, isTimed: false)).title == "10 min left for Read")
    }

    @Test("Today's widget data saved before deadlines existed still loads")
    func oldWidgetData() throws {
        let item = WidgetTodaySnapshot.Item.self
        let full = item.init(goalID: UUID().uuidString, sessionID: "s", title: "Read", theme: "side", symbol: "book", line: "x", fraction: 0,
                             isTick: false, isBehind: false, fitsNow: true, finishBy: at(18))
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(full)) as? [String: Any])
        json["finishBy"] = nil
        let old = try JSONDecoder().decode(item, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.finishBy == nil)
    }

    @Test("New installs get the new design")
    func defaultDesign() {
        let defaults = UserDefaults.standard, saved = defaults.object(forKey: V2Keys.useV2)
        defer { defaults.set(saved, forKey: V2Keys.useV2) }
        defaults.removeObject(forKey: V2Keys.useV2)
        #expect(V2Settings.isEnabled)
        defaults.set(false, forKey: V2Keys.useV2)
        #expect(!V2Settings.isEnabled)
    }
}
