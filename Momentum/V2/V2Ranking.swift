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
import CoreLocation

@MainActor
enum V2Ranking {

    /// `done`: today's sessions that are already done (for "after another goal" moments).
    /// `sessions`: all of today's sessions; `runningGoalID`: the goal being timed now.
    static func context(now: Date, dayStrip: DayStripModel, weatherCondition: WeatherCondition?, done: [GoalSession],
                        sessions: [GoalSession] = [], runningGoalID: UUID? = nil) -> MomentContext {
        let gaps = dayStrip.gaps(after: now, minMinutes: 1)
        let freeNow = gaps.first.flatMap { $0.start <= now.addingTimeInterval(60) ? $0.minutes : nil }
        let lastEnded = dayStrip.busy.filter { $0.end <= now }.map(\.end).max()
        let sinceMeeting = lastEnded.map { Int(now.timeIntervalSince($0) / 60) }

        var completed: [UUID: Date] = [:]
        for s in done {
            guard let id = s.goal?.id else { continue }
            completed[id] = s.historicalSessions.map(\.endDate).max() ?? now
        }

        let wind = WindDownManager.shared
        // Readings that can't be trusted are unknown, never "no" (moment handoff §2):
        // weather older than an hour, and "away" when iOS won't say where you are.
        let weatherFresh = WeatherManager.shared.readingIsFresh(at: now)
        let places = PlaceStore.shared
        let located = [CLAuthorizationStatus.authorizedAlways, .authorizedWhenInUse].contains(PlaceMonitor.shared.authorization)
        let place = TravelStore.effectivePlace(places.current == .out && !located ? nil : places.current,
                                               travelling: TravelStore.shared.isOn)
        return MomentContext(
            now: now,
            place: place,
            weather: weatherFresh ? weatherCondition.map(momentWeather) : nil,
            weatherTags: weatherFresh && weatherCondition != nil ? WeatherManager.shared.currentMomentTags : nil,
            // With calendar access, no free gap starting now means 0 free minutes, not unknown.
            freeMinutesNow: dayStrip.hasCalendarAccess ? (freeNow ?? 0) : nil,
            minutesSinceMeetingEnded: sinceMeeting,
            isWFHDay: dayStrip.hasCalendarAccess && !dayStrip.hasOfficeEvent,
            focus: FocusFilterStore.shared.activeFocus,
            connectedFocuses: Set(FocusFilterStore.shared.connectedFocuses),
            exerciseMinutesToday: nil,
            mood: MoodStore.shared.todaysBand,
            minutesToBedtime: wind.settings.enabled ? wind.minutesToBedtime(now) : nil,
            completedToday: completed,
            runningGoalID: runningGoalID,
            goalProgress: goalProgress(sessions: sessions, now: now)
        )
    }

    /// Progress only for goals an "after N min / N × of …" moment refers to (README §19.7).
    static func goalProgress(sessions: [GoalSession], now: Date) -> [UUID: MomentGoalProgress] {
        var wanted = Set<UUID>()
        for m in MomentStore.shared.moments where m.isEnabled {
            for c in m.conditions { if case .afterGoalProgress(let id, _, _, _) = c { wanted.insert(id) } }
        }
        guard !wanted.isEmpty else { return [:] }
        var calendar = Calendar.current
        let start = UserDefaults.standard.integer(forKey: "weekStartDay")
        if (1...7).contains(start) { calendar.firstWeekday = start }
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return [:] }
        var result: [UUID: MomentGoalProgress] = [:]
        for session in sessions {
            guard let goal = session.goal, wanted.contains(goal.id), result[goal.id] == nil else { continue }
            let thisWeek = (goal.goalSessions ?? []).filter { s in s.day.map { week.contains($0.startDate) } ?? false }
            let logged = thisWeek.filter { $0.elapsedTime >= 60 || $0.markedComplete }
            result[goal.id] = MomentGoalProgress(
                minutesToday: Int(session.elapsedTime / 60),
                sessionsToday: session.historicalSessions.count,
                minutesWeek: Int(thisWeek.reduce(0) { $0 + $1.elapsedTime } / 60),
                sessionsWeek: logged.count
            )
        }
        return result
    }

    static func momentWeather(_ w: WeatherCondition) -> MomentWeather {
        switch w {
        case .clear: .sun
        case .partlyCloudy, .cloudy, .foggy: .dry
        case .rainy, .snowy, .stormy: .rain
        }
    }

    /// Stable re-order of the recommender's list. `statuses` (by session ID) are
    /// computed once by the caller — each one scans the goal's history.
    static func order(_ sessions: [GoalSession], context: MomentContext, statuses: [UUID: GoalCardStatus],
                      states: [UUID: GoalFocus] = [:]) -> [GoalSession] {
        let moments = MomentStore.shared.moments
        let wind = WindDownManager.shared
        let resting = wind.isResting(context.now)
        let drained = context.mood == .low

        func score(_ s: GoalSession) -> Double {
            guard let goal = s.goal else { return 0 }
            var v = MomentEvaluator.strength(goalID: goal.id, theme: goal.glowTheme.momentTheme, moments: moments, context: context)
            if resting && wind.settings.screenFreeGoalIDs.contains(goal.id) { v += 2 }
            if drained, let len = s.plannedDuration, len <= 15 { v += 0.3 }
            // Habits: the time it's usually started, the place it usually happens.
            v += LearnedPatterns.shared.boost(for: goal, context: context)
            let status = statuses[s.id] ?? goal.cardStatus(now: context.now)
            // README §18.6: focus goals get a strong boost; ticking-over goals compete
            // on moment strength alone.
            let state = states[s.id] ?? .focus
            if state == .focus {
                v += 1.0
                if status.isBehind { v += 0.25 }
                // Extras (sessions 4–5 of a 3–5 range) carry less weight, never catch-up.
                if status.isExtra { v -= 0.3 }
            }
            // Fixed times rise from 30 min before; critical ones pin to the top.
            if let kind = status.kind, case .fixedTime(let minute, _) = kind {
                let c = Calendar.current.dateComponents([.hour, .minute], from: context.now)
                let late = (c.hour ?? 0) * 60 + (c.minute ?? 0) - minute
                // "Around 07:00" means around it: a non-critical time stops pushing 2 h after.
                // Critical ones stay pinned until they're done.
                if status.isCritical || late <= 120 {
                    v += TargetEvaluator.fixedTimeUrgency(kind, now: context.now) * (status.isCritical ? 5 : 1.5)
                }
            }
            return v
        }

        return sessions.enumerated()
            .map { (index: $0.offset, session: $0.element, score: score($0.element)) }
            .sorted { a, b in a.score != b.score ? a.score > b.score : a.index < b.index }
            .map(\.session)
    }

    /// Hard filters (README §17.4): "Only…" limits, and opportunistic goals with
    /// moments appear only while one of them is active. Unknown signals (place,
    /// Focus) never hide a goal.
    static func isVisible(_ s: GoalSession, context: MomentContext, calendar: Calendar = .current) -> Bool {
        guard let goal = s.goal, let settings = goal.v2Settings else { return true }
        let c = calendar.dateComponents([.hour, .minute, .weekday], from: context.now)
        let minute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        for limit in settings.limits {
            switch limit {
            case .onlyBefore(let m): if minute >= m { return false }
            case .onlyAfter(let m): if minute < m { return false }
            case .window(let start, let end): if minute < start || minute >= end { return false }
            case .days(let days): if let wd = c.weekday, !days.contains(wd) { return false }
            case .onlyAtHome: if let place = context.place, place != .home { return false }
            case .notDuringWorkFocus: if context.focus == .work { return false }
            }
        }
        if case .opportunistic = settings.target {
            let theme = goal.glowTheme.momentTheme
            let mine = MomentStore.shared.moments.filter { $0.isEnabled && $0.includes(goalID: goal.id, theme: theme) }
            if !mine.isEmpty && !mine.contains(where: { $0.isActive(in: context) }) { return false }
        }
        return true
    }

    /// What's known about the coming days, for "when does this moment happen next".
    static func forecast(now: Date, dayStrip: DayStripModel?) -> MomentForecast {
        let wind = WindDownManager.shared
        let calendarKnown = dayStrip?.hasCalendarAccess == true
        return MomentForecast(
            hours: WeatherManager.shared.momentForecastHours,
            bedtimeMinute: wind.settings.enabled ? wind.bedtimeMinute : nil,
            wakeMinute: wind.settings.enabled ? wind.settings.wakeMinute : nil,
            busyToday: calendarKnown ? dayStrip?.busy.map { DateInterval(start: $0.start, end: max($0.end, $0.start)) } : nil,
            isWFHToday: calendarKnown && dayStrip?.hasOfficeEvent == false
        )
    }

    /// When a goal that isn't in the top three comes back (README §6.3 "Later").
    /// `cache` holds each moment's outlook for this render.
    static func slot(for goal: Goal, status: GoalCardStatus?, nextPrompt: Date?, moments: [Moment],
                     context: MomentContext, forecast: MomentForecast, cache: inout [UUID: MomentOutlook]) -> LaterSlot {
        let time: (Date) -> String = { $0.formatted(date: .omitted, time: .shortened) }
        // Counters wait out their spacing.
        if let next = nextPrompt { return LaterSlot(date: next, lead: "Next one around \(time(next))") }
        // Set times come back around their time (README §17.7): critical ones 30 min before.
        if let kind = status?.kind, case .fixedTime(let minute, let critical) = kind, (status?.fraction ?? 0) < 1 {
            let due = Calendar.current.startOfDay(for: context.now).addingTimeInterval(Double(minute * 60))
            let from = due.addingTimeInterval(-30 * 60)
            if context.now < from {
                return LaterSlot(date: critical ? from : due,
                                 lead: critical ? "Top of Today from \(time(from))" : "Around \(time(due))")
            }
            return .fits
        }
        let theme = goal.glowTheme.momentTheme
        let mine = moments.filter { $0.isEnabled && !$0.conditions.isEmpty && $0.includes(goalID: goal.id, theme: theme) }
        guard !mine.isEmpty else { return .fits }   // No moment: it fits whenever.
        let outlooks = mine.map { m -> MomentOutlook in
            if let cached = cache[m.id] { return cached }
            let o = MomentOutlookEngine.outlook(for: m, context: context, forecast: forecast)
            cache[m.id] = o
            return o
        }
        guard let best = MomentOutlookEngine.best(outlooks, context: context) else { return .fits }
        var slot = LaterSlot(best)
        if slot.fitsNow { slot.momentName = best.moment.membershipReason(goalID: goal.id, theme: theme) ?? best.moment.name }
        return slot
    }

    /// Counters wait out their spacing — one prompt at a time, never all at once.
    static func isReady(_ s: GoalSession, now: Date) -> Bool {
        s.goal?.nextCounterPrompt(now: now) == nil
    }

    static func waitingReason(for s: GoalSession, context: MomentContext) -> String? {
        guard let goal = s.goal else { return nil }
        if let next = goal.nextCounterPrompt(now: context.now) {
            return "Next one around \(next.formatted(date: .omitted, time: .shortened))"
        }
        return MomentEvaluator.waitingReason(goalID: goal.id, theme: goal.glowTheme.momentTheme,
                                             moments: MomentStore.shared.moments, context: context)
    }
}
