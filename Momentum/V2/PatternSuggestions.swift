//
//  PatternSuggestions.swift
//  Momentum — v2 design
//
//  Turns a steady habit into a moment, once: "You usually start Reading around 21:00.
//  Make it a moment?" One card at a time on Today, at most one a day. Saying no is
//  remembered, so it never nags.
//

import MomentumKit
import SwiftUI

struct PatternSuggestion: Identifiable, Equatable {
    enum Kind: Equatable { case time(Int), place(MomentPlace) }
    enum Action: Equatable {
        /// Add the goal to a moment you already have.
        case add(to: Moment)
        /// A new moment with just this goal.
        case create(Moment)
    }

    var goalID: UUID
    var kind: Kind
    var line: String
    var action: Action

    var id: String {
        switch kind {
        case .time: "\(goalID.uuidString)-time"
        case .place: "\(goalID.uuidString)-place"
        }
    }

    var isTime: Bool { if case .time = kind { true } else { false } }

    var buttonTitle: String {
        switch action {
        case .add(let m): "Add to \(m.name)"
        case .create: "Make it a moment"
        }
    }

    // MARK: Finding them

    /// Stricter than what nudges ranking: 6+ days near the same time, two thirds of the
    /// days it was done; 5+ starts at a place, most of them.
    static let minDays = 6, minPlaceStarts = 5

    static func find(goalID: UUID, title: String, theme: MomentTheme, usual: UsualTime?, places: [MomentPlace],
                     moments: [Moment], now: Date, calendar: Calendar = .current) -> [PatternSuggestion] {
        var found: [PatternSuggestion] = []
        let mine = moments.filter { $0.isEnabled && $0.includes(goalID: goalID, theme: theme) }

        if let usual, usual.days >= minDays, usual.days * 3 >= usual.of * 2,
           let at = calendar.date(bySettingHour: usual.minute / 60, minute: usual.minute % 60, second: 0, of: now) {
            let ctx = MomentContext(now: at)
            // Already offered by a moment that covers that time: nothing to suggest.
            if !mine.contains(where: { covers($0, ctx, calendar) }) {
                let line = "You usually start \(title) around \(usual.clock): \(usual.days) of the last \(usual.of) times."
                if let existing = moments.first(where: { $0.isEnabled && isTimeOnly($0) && covers($0, ctx, calendar) }) {
                    found.append(.init(goalID: goalID, kind: .time(usual.minute), line: line, action: .add(to: existing)))
                } else {
                    let start = max(usual.minute - 30, 0), end = min(usual.minute + 60, 24 * 60 - 1)
                    let moment = Moment(name: "Around \(usual.clock)", conditions: [.timeWindow(start: start, end: end, days: [])],
                                        includedGoals: [goalID], phrase: "it's around \(usual.clock)")
                    found.append(.init(goalID: goalID, kind: .time(usual.minute), line: line, action: .create(moment)))
                }
            }
        }

        if places.count >= minPlaceStarts, let place = PlaceStore.usual(in: places) {
            let n = places.filter { $0 == place }.count
            let name = place == .gym ? "the gym" : place.displayName.lowercased()
            if !mine.contains(where: { mentions($0, place) }) {
                let line = "You usually start \(title) at \(name): \(n) of the last \(places.count) times."
                // Only a moment that's just about the place: "home after 17:00" wouldn't fit a morning walk.
                if let existing = moments.first(where: { $0.isEnabled && isPlaceOnly($0) && mentions($0, place) }) {
                    found.append(.init(goalID: goalID, kind: .place(place), line: line, action: .add(to: existing)))
                } else {
                    let moment = Moment(name: "At \(name)", conditions: [.place(place)], includedGoals: [goalID],
                                        phrase: "you're at \(name)")
                    found.append(.init(goalID: goalID, kind: .place(place), line: line, action: .create(moment)))
                }
            }
        }
        return found
    }

    private static func timeConditions(_ m: Moment) -> [MomentCondition] {
        m.conditions.filter { c in
            switch c { case .timeWindow, .timeWindows: true; default: false }
        }
    }

    private static func isTimeOnly(_ m: Moment) -> Bool {
        !m.conditions.isEmpty && timeConditions(m).count == m.conditions.count
    }

    private static func isPlaceOnly(_ m: Moment) -> Bool {
        !m.conditions.isEmpty && m.conditions.allSatisfy { c in
            switch c { case .place, .places: true; default: false }
        }
    }

    private static func covers(_ m: Moment, _ ctx: MomentContext, _ calendar: Calendar) -> Bool {
        let time = timeConditions(m)
        return !time.isEmpty && time.allSatisfy { $0.holds(in: ctx, calendar: calendar) }
    }

    private static func mentions(_ m: Moment, _ place: MomentPlace) -> Bool {
        m.conditions.contains { c in
            switch c {
            case .place(let p): p == place
            case .places(let ps): ps.contains(place)
            default: false
            }
        }
    }
}

/// What's been said to each suggestion, and the one-a-day pace.
@MainActor
@Observable
final class PatternSuggestionStore {
    static let shared = PatternSuggestionStore()
    private static let decidedKey = "v2.patternDecisions", lastKey = "v2.patternLastDay"

    /// Suggestion ID → hidden until then.
    private var hiddenUntil: [String: Date]
    private var lastDay: String?

    private init() {
        hiddenUntil = (UserDefaults.v2.dictionary(forKey: Self.decidedKey) as? [String: Date]) ?? [:]
        lastDay = UserDefaults.v2.string(forKey: Self.lastKey)
    }

    /// The one to show now, if any.
    func current(for sessions: [GoalSession], now: Date = .now) -> PatternSuggestion? {
        let today = now.yearMonthDayID(with: .current)
        guard lastDay != today else { return nil }
        let moments = MomentStore.shared.moments
        var seen = Set<UUID>()
        for goal in sessions.compactMap(\.goal) where seen.insert(goal.id).inserted && goal.status != .archived {
            let all = PatternSuggestion.find(goalID: goal.id, title: goal.title, theme: goal.glowTheme.momentTheme,
                                             usual: Self.hasSetTime(goal) ? nil : LearnedPatterns.shared.usualTime(for: goal, now: now),
                                             places: PlaceStore.shared.startPlaces(for: goal.id), moments: moments, now: now)
            if let s = all.first(where: { (hiddenUntil[$0.id] ?? .distantPast) <= now }) { return s }
        }
        return nil
    }

    /// "Up at 07:00" already has its time: a moment around it would add nothing.
    private static func hasSetTime(_ goal: Goal) -> Bool {
        if case .fixedTime = goal.rhythmSettings?.target { return true }
        return false
    }

    /// Adds the goal to the moment, or makes the moment.
    func accept(_ s: PatternSuggestion, now: Date = .now) {
        switch s.action {
        case .add(var moment):
            let before = MomentStore.shared.moments.first { $0.id == moment.id } ?? moment
            moment.includedGoals.insert(s.goalID)
            moment.excludedGoals.remove(s.goalID)
            MomentStore.shared.upsert(moment)
            ToastConfig.post("Added to \(moment.name)") { [weak self] in
                MomentStore.shared.upsert(before)
                self?.undecide(s)
            }
        case .create(let moment):
            MomentStore.shared.upsert(moment)
            ToastConfig.post("New moment: \(moment.name)") { [weak self] in
                MomentStore.shared.delete(moment.id)
                self?.undecide(s)
            }
        }
        decide(s, until: .distantFuture, now: now)
    }

    func notNow(_ s: PatternSuggestion, now: Date = .now) {
        decide(s, until: now.addingTimeInterval(14 * 86_400), now: now)
    }

    func never(_ s: PatternSuggestion, now: Date = .now) { decide(s, until: .distantFuture, now: now) }

    /// Undo of an accept: the suggestion can come back.
    private func undecide(_ s: PatternSuggestion) {
        hiddenUntil[s.id] = nil
        UserDefaults.v2.set(hiddenUntil, forKey: Self.decidedKey)
    }

    private func decide(_ s: PatternSuggestion, until: Date, now: Date) {
        hiddenUntil[s.id] = until
        lastDay = now.yearMonthDayID(with: .current)
        UserDefaults.v2.set(hiddenUntil, forKey: Self.decidedKey)
        UserDefaults.v2.set(lastDay, forKey: Self.lastKey)
    }
}

struct PatternSuggestionCard: View {
    let suggestion: PatternSuggestion
    private let store = PatternSuggestionStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: suggestion.isTime ? "clock.arrow.circlepath" : "mappin.and.ellipse")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Glow.accent)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text("MOMENTUM NOTICED").font(Glow.label(10)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                    Text(suggestion.line).font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Menu {
                    Button("Don't suggest this again", systemImage: "hand.raised") { withAnimation { store.never(suggestion) } }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 13, weight: .bold)).foregroundStyle(Glow.inkSoft)
                        .frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .accessibilityLabel("More")
            }
            HStack(spacing: 8) {
                Button { withAnimation { store.accept(suggestion) } } label: {
                    Text(suggestion.buttonTitle).font(Glow.body(13, weight: .heavy)).foregroundStyle(Glow.onInk)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Glow.ink, in: Capsule())
                }
                Button("Not now") { withAnimation { store.notNow(suggestion) } }
                    .font(Glow.body(13, weight: .bold)).foregroundStyle(Glow.inkSoft)
                    .padding(.horizontal, 8)
            }
            .buttonStyle(.plain)
            .padding(.leading, 34)
        }
        .padding(14)
        .glowCard(radius: 18)
    }
}
