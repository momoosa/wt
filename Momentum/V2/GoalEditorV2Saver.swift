//
//  GoalEditorV2Saver.swift
//  Momentum — v2 design
//
//  Loads a Goal into a GoalDraft and saves it back (README §17.11):
//  • v2-only facts (target kind, theme, session type, limits, nudges, link) go to
//    the App Group JSON store, keyed by goal ID — like Moments.
//  • The nearest legacy fields (unifiedDailyTarget, targetPeriod, sessionCount,
//    schedule, day availability) are written too, so v1 screens, widgets and the
//    watch still show something sensible.
//  • Intervals: IntervalList + flat Interval rows; the layout with repeat groups
//    rides along in IntervalList.layoutData.
//

import Foundation
import SwiftData
import SwiftUI
import MomentumKit

// MARK: - Store

struct GoalV2Settings: Codable, Equatable {
    var theme: String
    var target: TargetKind
    var session: EditorSessionType
    var sessionMinutes: Int
    /// Minutes a session needs to count (the routine's length, a minute for a tick).
    /// Optional so settings saved before it existed still decode.
    var perSessionMinutes: Int?
    var shortMinutes: Int?
    var limits: [GoalLimit]
    var nudges: Bool
    var link: GoalAbsorption?
}

@MainActor
@Observable
final class GoalV2Store {
    static let shared = GoalV2Store()
    private static let file = "goals.json"

    private(set) var all: [String: GoalV2Settings]

    private init() {
        all = V2File.load([String: GoalV2Settings].self, from: Self.file) ?? [:]
    }

    func settings(for id: UUID) -> GoalV2Settings? { all[id.uuidString] }

    func set(_ settings: GoalV2Settings, for id: UUID) {
        guard all[id.uuidString] != settings else { return }
        all[id.uuidString] = settings
        V2File.save(all, to: Self.file)
    }

    func theme(for id: UUID) -> GlowTheme? {
        all[id.uuidString].flatMap { GlowTheme(rawValue: $0.theme) }
    }

    func targetKind(for id: UUID) -> TargetKind? { all[id.uuidString]?.target }

    /// The link where `id` is the bigger goal that covers another's missed day.
    func absorption(coveredBy id: UUID) -> GoalAbsorption? { all[id.uuidString]?.link }
}

// MARK: - Load

enum GoalEditorV2Saver {

    /// Builds a draft from an existing goal: the stored v2 settings first, the
    /// legacy fields for anything never saved through this editor.
    static func draft(for goal: Goal, moments: [Moment]) -> GoalDraft {
        var d = GoalDraft()
        d.title = goal.title
        d.theme = goal.glowTheme
        let stored = GoalV2Store.shared.settings(for: goal.id)

        if let stored {
            d.apply(stored.target)
            d.session = stored.session
            d.minutes = stored.sessionMinutes
            d.shortMinutes = stored.shortMinutes
            d.limits = stored.limits
            d.nudges = stored.nudges
            d.linkedGoalID = stored.link?.smallGoalID
        } else {
            let daily = max(1, Int((goal.unifiedDailyTarget / 60).rounded()))
            if let amount = goal.sessionAmount, amount > 0 { d.minutes = amount } else { d.minutes = daily }
            if goal.targetPeriod == .day {
                d.apply(.daily(minutes: d.minutes))
            } else if let n = goal.sessionCount, n > 0, goal.sessionAmount != nil {
                d.apply(.sessionsPerWeek(min: n, stretch: n))
            } else {
                d.apply(.minutesPerWeek(max(10, Int((goal.unifiedWeeklyTarget / 60).rounded()))))
            }
            d.limits = legacyLimits(goal)
            d.session = (goal.intervalLists ?? []).contains { !($0.intervals ?? []).isEmpty } ? .intervals : .timer
        }

        if let list = goal.intervalLists?.sorted(by: { $0.orderIndex < $1.orderIndex }).first {
            d.items = layout(of: list)
        }
        if d.session == .intervals && d.items.isEmpty { d.session = .timer }

        for m in moments {
            if m.includedGoals.contains(goal.id) { d.directMoments.insert(m.id) }
            if m.excludedGoals.contains(goal.id) { d.excludedMoments.insert(m.id) }
        }
        d.screenFree = WindDownManager.shared.settings.screenFreeGoalIDs.contains(goal.id)
        d.health = goal.healthKitSyncEnabled
        d.healthMetric = goal.healthKitMetric ?? GoalDraft.defaultMetric(for: d.theme)
        if goal.targetUnit == .steps || goal.targetUnit == .kilocalories {
            d.health = true
            if !d.healthMetric.isCountBased { d.healthMetric = goal.targetUnit == .steps ? .stepCount : .activeEnergyBurned }
            let amount = Int(goal.unifiedDailyTarget.rounded())
            d.metricTarget = amount > 0 ? amount : GoalDraft.defaultTarget(d.healthMetric)
        }
        d.focusState = goal.focusState == .alwaysOn ? .focus : goal.focusState
        return d
    }

    /// The saved layout, or the flat intervals read back as plain steps.
    static func layout(of list: IntervalList) -> [IntervalItem] {
        if let data = list.layoutData, let items = try? JSONDecoder().decode([IntervalItem].self, from: data) {
            return items
        }
        return (list.intervals ?? []).sorted { $0.orderIndex < $1.orderIndex }.map { interval in
            let kind: IntervalStep.Kind = interval.kind == .work ? .effort : .rest
            let measure: IntervalStep.Measure = interval.repsTarget.map { .reps($0) } ?? .timed(seconds: interval.durationSeconds)
            return .step(IntervalStep(name: interval.name, kind: kind, measure: measure))
        }
    }

    /// A schedule that skips days reads back as a days limit, so saving never widens it.
    private static func legacyLimits(_ goal: Goal) -> [GoalLimit] {
        let days = goal.hasSchedule ? Set(goal.scheduledWeekdays) : Set(1...7)
        guard !days.isEmpty, days.count < 7 else { return [] }
        return [.days(days)]
    }

    // MARK: - Save

    /// Persists the draft onto `goal` (inserted when `isNew`). Returns the goal.
    @discardableResult
    static func save(_ d: GoalDraft, to goal: Goal, isNew: Bool, context: ModelContext, allGoals: [Goal] = []) -> Goal {
        let title = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
        goal.title = title
        if isNew || goal.iconName == nil || GlowTheme.allCases.contains(where: { $0.symbol == goal.iconName }) {
            goal.iconName = d.theme.symbol
        }

        writeSchedule(d, to: goal)
        if d.isMeasured { writeMeasuredTarget(d, to: goal) } else { writeLegacyTarget(d, to: goal) }
        writeIntervals(d, to: goal, context: context)

        goal.healthKitSyncEnabled = d.health
        if d.health { goal.healthKitMetric = d.healthMetric }

        // Screen-free lives with wind-down (ranks first while resting).
        var wind = WindDownManager.shared.settings
        if d.screenFree { wind.screenFreeGoalIDs.insert(goal.id) } else { wind.screenFreeGoalIDs.remove(goal.id) }
        WindDownManager.shared.settings = wind

        writeMoments(d, goalID: goal.id)

        GoalV2Store.shared.set(GoalV2Settings(
            theme: d.theme.rawValue,
            target: d.target,
            session: d.session,
            sessionMinutes: d.minutes,
            perSessionMinutes: d.perSessionMinutes,
            shortMinutes: d.shortMinutes,
            limits: d.limits,
            nudges: d.nudges,
            link: d.linkedGoalID.map { GoalAbsorption(smallGoalID: $0, bigGoalID: goal.id) }
        ), for: goal.id)

        if !d.isAlwaysOn {
            FocusStore.shared.set(d.focusState, for: goal.id, seed: allGoals.filter { $0.id != goal.id })
        }

        if isNew { context.insert(goal) }
        for session in goal.goalSessions ?? [] { session.updateDailyTarget() }
        try? context.save()
        return goal
    }

    /// Day limits → schedule + day availability; time limits → time-of-day buckets.
    private static func writeSchedule(_ d: GoalDraft, to goal: Goal) {
        let days = d.limits.compactMap(\.dayset).first ?? Set(1...7)
        let limitTimes = d.limits.compactMap(\.timesOfDay).first
        for weekday in 1...7 {
            guard days.contains(weekday) else {
                goal.setTimes([], forWeekday: weekday)
                goal.setDayAvailability(.never, for: weekday)
                continue
            }
            // Keep any times the goal already had unless a time limit says otherwise.
            let existing = goal.timesForWeekday(weekday)
            goal.setTimes(limitTimes ?? (existing.isEmpty ? Set(TimeOfDay.allCases) : existing), forWeekday: weekday)
            if goal.dayAvailability(for: weekday) == .never { goal.setDayAvailability(.open, for: weekday) }
        }
    }

    /// Steps / calories: a daily count from Health. Today and the status line read
    /// these legacy fields (see `Goal.rhythmSettings`).
    private static func writeMeasuredTarget(_ d: GoalDraft, to goal: Goal) {
        goal.targetUnit = d.healthMetric == .stepCount ? .steps : .kilocalories
        goal.unifiedDailyTarget = Double(max(1, d.metricTarget))
        goal.perDayTargets.removeAll()
        goal.targetPeriod = .day
        goal.sessionCount = 1
    }

    /// Writes unifiedDailyTarget & co. so the weekly sum matches the rhythm.
    private static func writeLegacyTarget(_ d: GoalDraft, to goal: Goal) {
        let days = max(1, (d.limits.compactMap(\.dayset).first ?? Set(1...7)).count)
        let m = d.perSessionMinutes
        let dailyMinutes: Double
        let period: Goal.TargetPeriod
        let sessions: Int
        switch d.rhythm {
        case .week:
            let weekly = d.measure == .minutes ? d.weeklyMinutes : d.count * m
            dailyMinutes = Double(weekly) / Double(days)
            period = .week
            sessions = d.measure == .minutes ? max(1, d.weeklyMinutes / max(m, 1)) : d.count
        case .day:
            dailyMinutes = Double(m); period = .day; sessions = 1
        case .mostDays:
            dailyMinutes = Double(d.perWeek * m) / Double(days); period = .week; sessions = d.perWeek
        case .count:
            dailyMinutes = Double(d.perDay); period = .day; sessions = d.perDay   // a token minute per tick
        case .fixed:
            dailyMinutes = Double(m); period = .day; sessions = 1
        case .whenever:
            dailyMinutes = Double(m) / Double(days); period = .week; sessions = 1
        }
        goal.targetUnit = .seconds
        goal.unifiedDailyTarget = max(60, dailyMinutes * 60)
        goal.perDayTargets.removeAll()
        goal.targetPeriod = period
        goal.sessionCount = sessions
        goal.sessionAmount = m
    }

    /// One routine per goal. A changed routine gets a fresh list so today's
    /// sessions pick it up; the old list is detached, not deleted, to keep history.
    private static func writeIntervals(_ d: GoalDraft, to goal: Goal, context: ModelContext) {
        let current = goal.intervalLists?.sorted(by: { $0.orderIndex < $1.orderIndex }).first
        let wanted = d.session == .intervals ? d.items : []
        let steps = IntervalItem.expand(wanted)

        if let current, !steps.isEmpty, layout(of: current) == wanted {   // unchanged
            attachToToday(current, goal: goal, context: context)
            return
        }
        if current == nil && steps.isEmpty { return }

        for old in goal.intervalLists ?? [] {
            dropUnstartedSessions(of: old, goal: goal, context: context)
            old.goal = nil
        }
        goal.intervalLists = []
        guard !steps.isEmpty else { return }

        let list = IntervalList(name: goal.title)
        list.addIntervals(steps.enumerated().map { i, step in
            let interval = Interval(name: step.name, durationSeconds: step.seconds ?? 0, orderIndex: i,
                                    kind: step.isEffort ? .work : .breakTime)
            interval.repsTarget = step.reps
            return interval
        })
        list.layoutData = try? JSONEncoder().encode(wanted)
        list.goal = goal
        context.insert(list)
        goal.intervalLists = [list]
        attachToToday(list, goal: goal, context: context)
    }

    /// Gives today's session its copy of the routine now. Otherwise starting it right after
    /// saving runs a plain timer until something else refreshes today's sessions.
    private static func attachToToday(_ list: IntervalList, goal: Goal, context: ModelContext) {
        for session in goal.goalSessions ?? [] {
            guard let day = session.day, Calendar.current.isDateInToday(day.startDate),
                  !(session.intervalLists ?? []).contains(where: { $0.list?.id == list.id }) else { continue }
            let listSession = IntervalListSession(list: list, orderIndex: 0, goal: session)
            context.insert(listSession)
            for intervalSession in listSession.intervals ?? [] {
                context.insert(intervalSession)
            }
            if session.intervalLists == nil { session.intervalLists = [] }
            session.intervalLists?.append(listSession)
        }
    }

    /// Today's copies of a routine that hasn't been started yet.
    private static func dropUnstartedSessions(of list: IntervalList, goal: Goal, context: ModelContext) {
        for session in goal.goalSessions ?? [] {
            guard let day = session.day, Calendar.current.isDateInToday(day.startDate) else { continue }
            for listSession in session.intervalLists ?? [] where listSession.list?.id == list.id {
                let started = (listSession.intervals ?? []).contains { $0.isCompleted || $0.elapsedSeconds > 0 }
                guard !started else { continue }
                session.intervalLists?.removeAll { $0.id == listSession.id }
                context.delete(listSession)
            }
        }
    }

    private static func writeMoments(_ d: GoalDraft, goalID: UUID) {
        let store = MomentStore.shared
        for var m in d.pendingMoments where d.directMoments.contains(m.id) {
            m.includedGoals.insert(goalID)
            store.upsert(m)
        }
        for var m in store.moments {
            let before = m
            if d.directMoments.contains(m.id) { m.includedGoals.insert(goalID) } else { m.includedGoals.remove(goalID) }
            if d.excludedMoments.contains(m.id) { m.excludedGoals.insert(goalID) } else { m.excludedGoals.remove(goalID) }
            if m != before { store.upsert(m) }
        }
    }
}
