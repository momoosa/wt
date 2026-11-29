//
//  V2Ranking.swift
//  Momentum — v2 design
//
//  Layers v2 signals on top of the existing recommender order (README §11):
//  active moments, critical/fixed times, wind-down screen-free goals,
//  "drained" → short sessions first. The recommender's order stays the
//  tie-breaker, so nothing jumps around without a reason.
//

import Foundation
import MomentumKit

@MainActor
enum V2Ranking {

    static func context(now: Date, dayStrip: DayStripModel, weatherCondition: WeatherCondition?, sessions: [GoalSession]) -> MomentContext {
        let gaps = dayStrip.gaps(after: now, minMinutes: 1)
        let freeNow = gaps.first.flatMap { $0.start <= now.addingTimeInterval(60) ? $0.minutes : nil }
        let lastEnded = dayStrip.busy.filter { $0.end <= now }.map(\.end).max()
        let sinceMeeting = lastEnded.map { Int(now.timeIntervalSince($0) / 60) }

        var completed: [UUID: Date] = [:]
        for s in sessions where s.v2IsDone {
            guard let id = s.goal?.id else { continue }
            completed[id] = s.historicalSessions.map(\.endDate).max() ?? now
        }

        let wind = WindDownManager.shared
        return MomentContext(
            now: now,
            place: nil, // filled by region monitoring once added; place conditions stay false until then
            weather: weatherCondition.map(momentWeather),
            freeMinutesNow: dayStrip.hasCalendarAccess ? freeNow : nil,
            minutesSinceMeetingEnded: sinceMeeting,
            isWFHDay: dayStrip.hasCalendarAccess && !dayStrip.hasOfficeEvent,
            focus: nil,
            exerciseMinutesToday: nil,
            mood: MoodStore.shared.todaysBand,
            minutesToBedtime: wind.settings.enabled ? wind.minutesToBedtime(now) : nil,
            completedToday: completed
        )
    }

    static func momentWeather(_ w: WeatherCondition) -> MomentWeather {
        switch w {
        case .clear: .sun
        case .partlyCloudy, .cloudy, .foggy: .dry
        case .rainy, .snowy, .stormy: .rain
        }
    }

    /// Stable re-order of the recommender's list.
    static func order(_ sessions: [GoalSession], context: MomentContext) -> [GoalSession] {
        let moments = MomentStore.shared.moments
        let wind = WindDownManager.shared
        let resting = wind.isResting(context.now)
        let drained = context.mood == .low

        func score(_ s: GoalSession) -> Double {
            guard let goal = s.goal else { return 0 }
            var v = MomentEvaluator.strength(goalID: goal.id, theme: goal.glowTheme.momentTheme, moments: moments, context: context)
            if resting && wind.settings.screenFreeGoalIDs.contains(goal.id) { v += 2 }
            if drained, let len = s.plannedDuration, len <= 15 { v += 0.3 }
            if goal.weeklyPace(now: context.now).isBehind { v += 0.25 }
            return v
        }

        return sessions.enumerated()
            .map { (index: $0.offset, session: $0.element, score: score($0.element)) }
            .sorted { a, b in a.score != b.score ? a.score > b.score : a.index < b.index }
            .map(\.session)
    }

    static func waitingReason(for s: GoalSession, context: MomentContext) -> String? {
        guard let goal = s.goal else { return nil }
        return MomentEvaluator.waitingReason(goalID: goal.id, theme: goal.glowTheme.momentTheme,
                                             moments: MomentStore.shared.moments, context: context)
    }
}
