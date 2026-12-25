//
//  GoalRhythmStatus.swift
//  Momentum — v2 design
//
//  What Today, the Goals tab, goal detail and the ranking show for a goal.
//  Goals saved through the v2 editor are judged by their rhythm (TargetKind,
//  README §3.4 / §16) via MomentumKit's TargetEvaluator; everything else falls
//  back to the weekly-minutes pace (WeeklyPace) exactly as before.
//

import Foundation
import SwiftData
import MomentumKit

// MARK: - Status

/// The session that's running now, so Today's progress counts it as it goes rather than
/// only once it's stopped. Set by SessionTimerManager.
enum LiveSession {
    static var active: ActiveSessionDetails?
}

extension GoalSession {
    /// Time logged today, plus the run under way if this is the running session. Worked out
    /// from `now`, not the timer's tick, so views showing it redraw on their own schedule.
    func v2Elapsed(now: Date) -> TimeInterval {
        let logged = elapsedTime
        guard let live = LiveSession.active, live.id == id, targetUnit.isTimeBased else { return logged }
        let total = live.isPaused ? live.elapsedTime : live.elapsedTime + max(0, now.timeIntervalSince(live.startDate))
        return max(logged, total)
    }
}

struct GoalCardStatus: Equatable {
    /// Shows CATCH UP. Only quota rhythms can be behind.
    var isBehind: Bool
    /// A session above the floor of a range — gentle, never catch-up, never nudged.
    var isExtra: Bool
    var fraction: Double
    /// "20 of 60 min", "3 of 8", "Due 21:00".
    var short: String
    /// "20 of 60 min this week", "3 of 8 today".
    var line: String
    /// Logged with ✓ instead of a timer.
    var isTick: Bool
    var isCritical: Bool
    /// Has a quota that can be on pace or behind (shows ON PACE / BEHIND).
    var hasPace: Bool
    /// nil for goals never saved through the v2 editor.
    var kind: TargetKind?
    /// Today's share for goals with a daily amount — what Today leads with.
    var today: TodayProgress?
    /// "Tomorrow morning · 6,000 steps" — the next planned session, for done goals.
    var next: String? = nil

    var percent: Int { Int((min(max(fraction, 0), 1) * 100).rounded()) }
}

struct TodayProgress: Equatable {
    /// Today's amount in `unit` (minutes for time goals).
    var minutes: Int
    var target: Int
    /// "min", "steps", "kcal".
    var unit = "min"
    var fraction: Double { Double(minutes) / Double(max(target, 1)) }
    var percent: Int { Int((min(max(fraction, 0), 1) * 100).rounded()) }
    /// "7 of 10 min", "3,214 of 6,000 steps"
    var short: String { "\(minutes.formatted()) of \(target.formatted()) \(unit)" }
    /// "7 of 10 min today"
    var line: String { short + " today" }
    /// "23,369 steps today" — once the day is done, the target no longer matters.
    var doneLine: String { "\(minutes.formatted()) \(unit) today" }
}

// MARK: - Ticks

/// A tick is a one-minute manual entry tagged in its notes, so it syncs like any
/// other entry and v1 screens see it as a minute (the legacy target is a minute per tick).
enum V2Tick {
    static let marker = "momentum.v2.tick"

    static func count(in session: GoalSession) -> Int {
        session.historicalSessions.filter { $0.notes == marker }.count
    }

    static func last(in session: GoalSession) -> Date? {
        session.historicalSessions.filter { $0.notes == marker }.map(\.endDate).max()
    }

    /// Logs one tick on today's session. Returns the count today.
    @discardableResult
    static func log(_ session: GoalSession, context: ModelContext, now: Date = .now) -> Int {
        guard let goal = session.goal, let day = session.day else { return 0 }
        let entry = HistoricalSession(title: "\(goal.title) - Tick", start: now.addingTimeInterval(-60), end: now,
                                      needsHealthKitRecord: false, notes: marker)
        entry.goalIDs.append(goal.id.uuidString)
        day.add(historicalSession: entry)
        context.insert(entry)
        // A tick that isn't a counter (medication, a one-off) completes the day.
        if case .countPerDay? = goal.v2Settings?.target {} else { session.markedComplete = true }
        try? context.save()
        return count(in: session)
    }

    /// Takes back the latest tick.
    static func undoLast(_ session: GoalSession, context: ModelContext) {
        guard let entry = session.historicalSessions.filter({ $0.notes == marker }).max(by: { $0.endDate < $1.endDate }) else { return }
        session.day?.historicalSessions?.removeAll { $0.id == entry.id }
        context.delete(entry)
        if case .countPerDay? = session.goal?.v2Settings?.target {} else if count(in: session) == 0 { session.markedComplete = false }
        try? context.save()
    }
}

// MARK: - Goal → status

extension Goal {
    var v2Settings: GoalV2Settings? { GoalV2Store.shared.settings(for: id) }
    /// The v2 rhythm, for goals measured in time. Step and calorie goals keep a daily
    /// count target (legacy fields) even when saved through the v2 editor — their
    /// theme, limits and nudges still come from `v2Settings`.
    var rhythmSettings: GoalV2Settings? { targetUnit.isTimeBased ? v2Settings : nil }
    var isTickGoal: Bool { v2Settings?.session == .tick }

    func cardStatus(now: Date = .now) -> GoalCardStatus {
        guard let settings = rhythmSettings else {
            let pace = weeklyPace(now: now)
            var behind = pace.isBehind && !RestDayStore.shared.isRest(now)
            // Promoted on certain days only: judge the pace against those days.
            if behind, let days = promotedWeekdays {
                let base = WeekClock(fractionElapsed: pace.weekElapsed, daysLeftAfterToday: 0, now: now)
                let c = MomentOutlookEngine.clock(base, weekStart: Self.v2Week(for: now).start, promoted: days)
                behind = c.fractionElapsed > 0.2 && pace.done < pace.target * c.fractionElapsed * 0.4
            }
            return GoalCardStatus(isBehind: behind, isExtra: false, fraction: pace.fraction,
                                  short: pace.summary, line: "\(pace.summary) this week",
                                  isTick: false, isCritical: false, hasPace: true, kind: nil,
                                  today: todayProgress(settings: nil, now: now))
        }
        return cardStatus(settings, now: now)
    }

    /// Today's minutes against today's amount, for goals that have one: legacy
    /// goals (their per-day target), every day / most days, and per-session goals.
    /// Weekly-minutes goals stay weekly — minutes count wherever they land.
    func todayProgress(settings: GoalV2Settings?, now: Date) -> TodayProgress? {
        let calendar = Calendar.current
        guard let today = (goalSessions ?? []).first(where: { s in s.day.map { calendar.isDate($0.startDate, inSameDayAs: now) } ?? false })
        else { return nil }
        let minutes = Int(today.v2Elapsed(now: now) / 60)
        guard let settings else {
            let dayTarget = unifiedTarget(for: calendar.component(.weekday, from: now))
            guard targetUnit.isTimeBased else {
                // Steps / calories: today's count against today's share of the weekly target.
                let target = Int(dayTarget.rounded())
                return target > 0 ? TodayProgress(minutes: Int(today.currentValue.rounded()), target: target,
                                                  unit: targetUnit.label) : nil
            }
            let target = Int((dayTarget / 60).rounded())
            return target > 0 ? TodayProgress(minutes: minutes, target: target) : nil
        }
        guard settings.session != .tick else { return nil }
        let per = max(settings.perSessionMinutes ?? settings.sessionMinutes, 1)
        switch settings.target {
        case .daily(let m): return TodayProgress(minutes: minutes, target: m ?? per)
        case .mostDays(_, let m): return TodayProgress(minutes: minutes, target: m ?? per)
        case .sessionsPerWeek: return TodayProgress(minutes: minutes, target: per)
        case .minutesPerWeek, .countPerDay, .fixedTime, .opportunistic: return nil
        }
    }

    /// Seconds a Live Activity measures today's time against — the same daily
    /// amount Today's ring uses, not the legacy per-day average (which spreads a
    /// weekly rhythm across every day). Weekly-minutes goals use one session.
    func liveActivityTarget(now: Date = .now) -> TimeInterval? {
        guard targetUnit.isTimeBased else { return nil }
        let settings = rhythmSettings
        if let target = todayProgress(settings: settings, now: now)?.target, target > 0 {
            return Double(target) * 60
        }
        if let settings, settings.session != .tick {
            return Double(max(settings.perSessionMinutes ?? settings.sessionMinutes, 1)) * 60
        }
        return nil
    }

    /// Enabled moments that offer this goal (directly or through its theme).
    var offeringMoments: [Moment] {
        let theme = glowTheme.momentTheme
        return MomentStore.shared.moments.filter { $0.isEnabled && !$0.conditions.isEmpty && $0.includes(goalID: id, theme: theme) }
    }

    /// Weekdays (1 = Sunday) the goal is promoted on: its moments' days, narrowed
    /// by an "Only on" days limit. nil = any day.
    var promotedWeekdays: Set<Int>? {
        var days = MomentOutlookEngine.promotedWeekdays(offeringMoments)
        for case .days(let d) in v2Settings?.limits ?? [] where !d.isEmpty {
            days = (days ?? Set(1...7)).intersection(d)
        }
        guard let days, !days.isEmpty, days.count < 7 else { return nil }
        return days
    }

    /// This week, following the app's week-start setting.
    static func v2Week(for now: Date) -> DateInterval {
        var calendar = Calendar.current
        let start = UserDefaults.standard.integer(forKey: "weekStartDay")
        if (1...7).contains(start) { calendar.firstWeekday = start }
        return calendar.dateInterval(of: .weekOfYear, for: now)
            ?? DateInterval(start: calendar.startOfDay(for: now), duration: 7 * 86_400)
    }

    /// When and how much the next session is, from tomorrow: "Saturday morning · 60 min".
    /// Moments decide the day and time when they can; otherwise the next day with
    /// an amount, at the earliest time of day planned for it.
    /// nil for rhythms without a per-day amount (weekly minutes, counters, fixed times).
    func nextPlan(now: Date) -> String? {
        let calendar = Calendar.current
        let settings = rhythmSettings
        func amount(_ weekday: Int) -> String?? {
            if let settings {
                guard settings.session != .tick else { return .some(nil) }
                let per = max(settings.perSessionMinutes ?? settings.sessionMinutes, 1)
                switch settings.target {
                case .daily(let m), .mostDays(_, let m): return "\(m ?? per) min"
                case .sessionsPerWeek: return "\(per) min"
                case .minutesPerWeek, .countPerDay, .fixedTime, .opportunistic: return .some(nil)
                }
            }
            let target = unifiedTarget(for: weekday)
            return target > 0 ? WeeklyPace.format(target, unit: targetUnit) : nil
        }
        // `.some(nil)`: this rhythm has no per-day amount at all.
        if case .some(.none) = amount(1) { return nil }

        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return nil }
        let promoted = promotedWeekdays
        let moments = offeringMoments
        if !moments.isEmpty {
            let ctx = MomentContext(now: tomorrow)
            let forecast = V2Ranking.forecast(now: tomorrow, dayStrip: nil)
            let outlooks = moments.map { MomentOutlookEngine.outlook(for: $0, context: ctx, forecast: forecast) }
            if let best = MomentOutlookEngine.best(outlooks, context: ctx) {
                let date: Date? = best.when == .now ? tomorrow : best.date
                if let date, let a = amount(calendar.component(.weekday, from: date)) ?? nil,
                   promoted.map({ $0.contains(calendar.component(.weekday, from: date)) }) ?? true {
                    let dayOnly: Bool = if case .at(_, let d) = best.when { d } else { true }
                    let when = TodayLater.when(date, dayOnly: dayOnly, weather: best.weatherFromForecast, now: now)
                    return "\(when) · \(a)"
                }
            }
        }
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: tomorrow) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            guard isScheduledDay(weekday), promoted.map({ $0.contains(weekday) }) ?? true,
                  let a = amount(weekday) ?? nil else { continue }
            let times = timesForWeekday(weekday).isEmpty
                ? Set(preferredTimesOfDay.compactMap(TimeOfDay.init(rawValue:)))
                : timesForWeekday(weekday)
            let dayText = offset == 0 ? "Tomorrow" : day.formatted(.dateTime.weekday(.wide))
            let when = times.min().map { "\(dayText) \($0.displayName.lowercased())" } ?? dayText
            return "\(when) · \(a)"
        }
        return nil
    }

    func cardStatus(_ settings: GoalV2Settings, now: Date) -> GoalCardStatus {
        let (p, clock) = rhythmProgress(settings, now: now)
        return cardStatus(settings, progress: p, clock: clock)
    }

    /// The rhythm's target for this week, shrunk for the week's rest days.
    func restAdjustedTarget(_ settings: GoalV2Settings, now: Date) -> TargetKind {
        let rest = RestDayStore.shared.restWeekdays(in: Self.v2Week(for: now))
        return RestDays.adjust(settings.target, restDays: rest.count)
    }

    func cardStatus(_ settings: GoalV2Settings, progress p: TargetProgress, clock: WeekClock) -> GoalCardStatus {
        let week = Self.v2Week(for: clock.now)
        let restDays = RestDayStore.shared.restWeekdays(in: week)
        let kind = RestDays.adjust(settings.target, restDays: restDays.count)
        var status = GoalCardStatus(
            isBehind: TargetEvaluator.isBehind(kind, p, clock),
            isExtra: TargetEvaluator.isExtra(kind, p),
            fraction: 0, short: "", line: "",
            isTick: settings.session == .tick,
            isCritical: false, hasPace: false, kind: kind,
            today: todayProgress(settings: settings, now: clock.now)
        )
        // A goal promoted on certain days (a weekend moment, "only on Sat/Sun") isn't
        // behind on the other days — only once its days left can't cover the rest.
        // Rest days are left out the same way.
        if status.isBehind, let days = RestDays.judgedDays(promoted: promotedWeekdays, rest: restDays) {
            let c = MomentOutlookEngine.clock(clock, weekStart: week.start, promoted: days)
            status.isBehind = !days.isEmpty && TargetEvaluator.isBehind(kind, p, c)
        }
        if RestDayStore.shared.isRest(clock.now) { status.isBehind = false }
        switch kind {
        case .minutesPerWeek(let n):
            status.fraction = Double(p.minutesThisWeek) / Double(max(n, 1))
            status.short = "\(p.minutesThisWeek) of \(n) min"
            status.line = status.short + " this week"
            status.hasPace = true
        case .sessionsPerWeek(let lo, let hi):
            status.fraction = Double(p.sessionsThisWeek) / Double(max(lo, 1))
            status.short = "\(p.sessionsThisWeek) of \(lo)" + (hi > lo ? "–\(hi)" : "")
            status.line = status.short + " this week"
            status.hasPace = true
        case .daily:
            let days = max(7 - restDays.count, 1)
            status.fraction = Double(p.daysDoneThisWeek.count) / Double(days)
            status.short = "\(p.daysDoneThisWeek.count) of \(days)"
            status.line = status.short + " this week"
        case .mostDays(let perWeek, _):
            let done = p.daysDoneThisWeek.count + p.absorbedDays
            status.fraction = Double(done) / Double(max(perWeek, 1))
            status.short = "\(done) of \(perWeek) days"
            status.line = status.short + " this week"
            status.hasPace = true
        case .countPerDay(let n, _):
            status.fraction = Double(p.countToday) / Double(max(n, 1))
            status.short = "\(p.countToday) of \(n)"
            status.line = status.short + " today"
        case .fixedTime(let minute, let critical):
            status.fraction = p.doneToday ? 1 : 0
            status.short = p.doneToday ? "Done" : "Due \(EditorFormat.clock(minute))"
            status.line = p.doneToday ? "Done today" : "Daily at \(EditorFormat.clock(minute))"
            status.isCritical = critical
        case .opportunistic:
            status.fraction = p.doneToday ? 1 : 0
            status.short = p.doneToday ? "Done today" : "When it fits"
            status.line = status.short
        }
        return status
    }

    /// Everything Today needs about a goal, from one pass over its sessions.
    /// (`cardStatus`, `isDoneToday` and `nextCounterPrompt` each re-scan the history.)
    struct RhythmEvaluation {
        var status: GoalCardStatus
        /// nil for goals never saved through the v2 editor (use the legacy daily target).
        var doneToday: Bool?
        var nextCounterPrompt: Date?
    }

    func rhythmEvaluation(now: Date = .now) -> RhythmEvaluation {
        guard let settings = rhythmSettings else {
            return RhythmEvaluation(status: cardStatus(now: now), doneToday: nil, nextCounterPrompt: nil)
        }
        let (p, clock) = rhythmProgress(settings, now: now)
        let kind = restAdjustedTarget(settings, now: now)
        var done = TargetEvaluator.isSatisfied(kind, p)
        if !done {
            switch kind {
            case .minutesPerWeek, .sessionsPerWeek, .mostDays: done = p.doneToday
            default: break
            }
        }
        var next: Date?
        if case .countPerDay = kind, let n = TargetEvaluator.nextCounterPrompt(kind, p), n > now { next = n }
        return RhythmEvaluation(status: cardStatus(settings, progress: p, clock: clock),
                                doneToday: done, nextCounterPrompt: next)
    }

    /// Done for today, judged by the rhythm. nil for goals never saved through the v2 editor.
    func isDoneToday(now: Date = .now) -> Bool? {
        guard let settings = rhythmSettings else { return nil }
        return isDoneToday(settings, now: now)
    }

    func isDoneToday(_ settings: GoalV2Settings, now: Date) -> Bool {
        let (p, _) = rhythmProgress(settings, now: now)
        let kind = restAdjustedTarget(settings, now: now)
        if TargetEvaluator.isSatisfied(kind, p) { return true }
        switch kind {
        case .minutesPerWeek, .sessionsPerWeek, .mostDays:
            return p.doneToday   // one session a day; the rest of the week stays open
        default:
            return false
        }
    }

    /// Next counter prompt ("about every 2h after the last"), when it's still in the future.
    func nextCounterPrompt(now: Date = .now) -> Date? {
        guard let settings = v2Settings else { return nil }
        return nextCounterPrompt(settings, now: now)
    }

    func nextCounterPrompt(_ settings: GoalV2Settings, now: Date) -> Date? {
        guard case .countPerDay = settings.target else { return nil }
        let (p, _) = rhythmProgress(settings, now: now)
        guard let next = TargetEvaluator.nextCounterPrompt(settings.target, p), next > now else { return nil }
        return next
    }

    // MARK: Progress facts

    func rhythmProgress(_ settings: GoalV2Settings, now: Date) -> (TargetProgress, WeekClock) {
        var calendar = Calendar.current
        let start = UserDefaults.standard.integer(forKey: "weekStartDay")
        if (1...7).contains(start) { calendar.firstWeekday = start }
        let week = calendar.dateInterval(of: .weekOfYear, for: now)
            ?? DateInterval(start: calendar.startOfDay(for: now), duration: 7 * 86_400)

        let perSession = Double(max(settings.perSessionMinutes ?? settings.sessionMinutes, 1) * 60)
        let thisWeek = (goalSessions ?? []).filter { s in s.day.map { week.contains($0.startDate) } ?? false }
        // A session counts once it reaches its length, is ticked or is marked done.
        func isDone(_ s: GoalSession) -> Bool {
            s.markedComplete || V2Tick.count(in: s) > 0 || s.v2Elapsed(now: now) >= perSession - 1
        }
        let done = thisWeek.filter(isDone)
        let today = thisWeek.first { $0.day.map { calendar.isDate($0.startDate, inSameDayAs: now) } ?? false }

        var p = TargetProgress(
            minutesThisWeek: Int(thisWeek.reduce(0) { $0 + $1.v2Elapsed(now: now) } / 60),
            sessionsThisWeek: done.count,
            daysDoneThisWeek: Set(done.compactMap { $0.day.map { calendar.component(.weekday, from: $0.startDate) } }),
            doneToday: today.map(isDone) ?? false,
            countToday: today.map(V2Tick.count) ?? 0,
            lastLogToday: today.flatMap(V2Tick.last)
        )
        if case .countPerDay(let n, _) = settings.target { p.doneToday = p.countToday >= n }

        let todayIndex = calendar.dateComponents([.day], from: week.start, to: calendar.startOfDay(for: now)).day ?? 0
        p.absorbedDays = absorbedDays(week: week, calendar: calendar, done: p.daysDoneThisWeek, todayIndex: todayIndex)

        let clock = WeekClock(
            fractionElapsed: min(max(now.timeIntervalSince(week.start) / week.duration, 0), 1),
            daysLeftAfterToday: max(0, 6 - todayIndex),
            now: now
        )
        return (p, clock)
    }

    /// Scenario 4: a bigger linked goal's long-enough sessions cover missed days of this one.
    private func absorbedDays(week: DateInterval, calendar: Calendar, done: Set<Int>, todayIndex: Int) -> Int {
        guard let entry = GoalV2Store.shared.all.first(where: { $0.value.link?.smallGoalID == id }),
              let link = entry.value.link,
              let bigID = UUID(uuidString: entry.key),
              let context = modelContext else { return 0 }
        let descriptor = FetchDescriptor<Goal>(predicate: #Predicate { $0.id == bigID })
        guard let big = try? context.fetch(descriptor).first else { return 0 }
        let bigMinutes = (big.goalSessions ?? [])
            .filter { s in s.day.map { week.contains($0.startDate) } ?? false }
            .map { Int($0.elapsedTime / 60) }
        // Days before today that this goal missed.
        let pastWeekdays = (0..<todayIndex).compactMap { offset -> Int? in
            calendar.date(byAdding: .day, value: offset, to: week.start).map { calendar.component(.weekday, from: $0) }
        }
        let missed = pastWeekdays.filter { !done.contains($0) }.count
        return link.absorbedDays(bigSessionMinutesThisWeek: bigMinutes, missedSmallDays: missed)
    }
}
