import Foundation
import Testing
import MomentumKit
@testable import Momentum

@Suite("Pattern suggestions")
struct V2PatternSuggestionTests {
    private let goal = UUID()
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 9))!
    private let evening = UsualTime(minute: 21 * 60, days: 9, of: 12)

    private func find(usual: UsualTime? = nil, places: [MomentPlace] = [], moments: [Moment] = []) -> [PatternSuggestion] {
        PatternSuggestion.find(goalID: goal, title: "Reading", theme: .learn, usual: usual, places: places, moments: moments, now: now)
    }

    @Test("A steady time with no moment for it suggests a new one around it")
    func newTimeMoment() throws {
        let s = try #require(find(usual: evening).first)
        #expect(s.line == "You usually start Reading around 21:00: 9 of the last 12 times.")
        guard case .create(let m) = s.action else { Issue.record("expected a new moment"); return }
        #expect(m.name == "Around 21:00" && m.includedGoals == [goal])
        #expect(m.conditions == [.timeWindow(start: 20 * 60 + 30, end: 22 * 60, days: [])])
    }

    @Test("An existing time moment covering it is offered instead")
    func addToExisting() throws {
        let evenings = Moment(name: "Evening", conditions: [.timeWindow(start: 19 * 60, end: 23 * 60, days: [])])
        let s = try #require(find(usual: evening, moments: [evenings]).first)
        #expect(s.action == .add(to: evenings) && s.buttonTitle == "Add to Evening")
    }

    @Test("Nothing when a moment already offers it then, or the habit is weak")
    func nothing() {
        let evenings = Moment(name: "Evening", conditions: [.timeWindow(start: 19 * 60, end: 23 * 60, days: [])], includedGoals: [goal])
        #expect(find(usual: evening, moments: [evenings]).isEmpty)
        #expect(find(usual: UsualTime(minute: 21 * 60, days: 5, of: 6)).isEmpty)   // too few days
        #expect(find(usual: UsualTime(minute: 21 * 60, days: 6, of: 12)).isEmpty)  // only half
    }

    @Test("A usual place suggests its moment")
    func place() throws {
        let s = try #require(find(places: [.home, .home, .home, .home, .gym]).first)
        #expect(s.line == "You usually start Reading at home: 4 of the last 5 times.")
        guard case .create(let m) = s.action else { Issue.record("expected a new moment"); return }
        #expect(m.conditions == [.place(.home)] && m.name == "At home")
        let atHome = Moment(name: "When you're at home", conditions: [.places([.home])])
        #expect(find(places: [.home, .home, .home, .home, .gym], moments: [atHome]).first?.action == .add(to: atHome))
        #expect(find(places: [.home, .home, .home, .home]).isEmpty)  // fewer than 5 starts
        // A home moment limited to evenings isn't offered; a new one is.
        let evenings = Moment(name: "You just got home", conditions: [.place(.home), .timeWindow(start: 17 * 60, end: 21 * 60, days: [])])
        guard case .create = find(places: [.home, .home, .home, .home, .gym], moments: [evenings]).first?.action else {
            Issue.record("expected a new moment"); return
        }
    }
}
