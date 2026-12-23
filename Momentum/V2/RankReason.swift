//
//  RankReason.swift
//  Momentum — v2 design
//
//  Why Today puts a goal first, in a few words: "You're at home", "Set for 07:00",
//  "Usually 07:30". Shown on the top card, so a wrong guess (an out-of-date home, say) is
//  plain to see and quick to put right.
//

import Foundation
import MomentumKit

struct RankReason: Equatable {
    var text: String
    var symbol: String
    /// A sentence for the reason's menu.
    var detail: String
    /// Set when it's first because of where you are: the menu offers "I'm not at home".
    var place: MomentPlace?

    /// The strongest reason, in the order the ranking weighs them. nil when it's first only
    /// because it's a focus goal and nothing else stands out.
    static func top(goalID: UUID, theme: MomentTheme, kind: TargetKind?, isBehind: Bool, moments: [Moment],
                    context: MomentContext, usualTime: UsualTime?, usualPlace: MomentPlace?,
                    screenFreeWindDown: Bool = false, calendar: Calendar = .current) -> RankReason? {
        if let kind, case .fixedTime(let minute, let critical) = kind,
           TargetEvaluator.fixedTimeUrgency(kind, now: context.now, calendar: calendar) > 0 {
            let clock = EditorFormat.clock(minute)
            return RankReason(text: "Set for \(clock)", symbol: critical ? "exclamationmark.circle" : "alarm",
                              detail: critical ? "It's important and set for \(clock)." : "It's set for around \(clock).")
        }
        if screenFreeWindDown {
            return RankReason(text: "Screen-free wind-down", symbol: "moon",
                              detail: "It's one of your screen-free goals, and it's time to wind down.")
        }
        let mine = moments.filter { $0.includes(goalID: goalID, theme: theme) && $0.isActive(in: context, calendar: calendar) }
        if let moment = mine.first {
            if let place = Self.place(in: moment, context: context) {
                let at = MomentWords.place(place, first: true)
                return RankReason(text: "You're \(at)", symbol: "location.fill",
                                  detail: "“\(moment.name)” is on because you're \(at).", place: place)
            }
            return RankReason(text: moment.name, symbol: "sparkles", detail: "“\(moment.name)” is on right now.")
        }
        if let place = context.place, place != .out, place == usualPlace {
            let at = MomentWords.place(place, first: true)
            return RankReason(text: "Usually \(at)", symbol: "location", detail: "You usually do this \(at), and you're there.",
                              place: place)
        }
        if let usualTime, usualTime.closeness(at: context.now) > 0 {
            return RankReason(text: "Usually \(usualTime.clock)", symbol: "clock.arrow.circlepath",
                              detail: "You usually start this around \(usualTime.clock).")
        }
        if isBehind {
            return RankReason(text: "Behind this week", symbol: "chart.line.downtrend.xyaxis",
                              detail: "You're behind on it this week.")
        }
        return nil
    }

    /// The place a moment is on because of, when it has one and you're there.
    private static func place(in moment: Moment, context: MomentContext) -> MomentPlace? {
        guard let here = context.place else { return nil }
        for condition in moment.conditions {
            switch condition {
            case .place(let p) where p == here: return p
            case .places(let ps) where ps.contains(here): return here
            default: continue
            }
        }
        return nil
    }
}
