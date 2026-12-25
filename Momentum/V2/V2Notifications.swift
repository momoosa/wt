//
//  V2Notifications.swift
//  Momentum — v2 design
//
//  Notifications that aren't nudges: the morning overview, interval ends, and "done for today"
//  when a running session reaches its amount. All are scheduled ahead of time, since
//  the app is usually suspended when they're due.
//

import Foundation
import UserNotifications
import MomentumKit

enum V2Notifications {
    private static let goalDoneID = "v2-goal-done"
    private static let overviewPrefix = "v2-overview-"
    private static let intervalPrefix = "v2-interval-"
    private static let intervalLimit = 20
    private static var center: UNUserNotificationCenter { .current() }

    static func isOwn(_ identifier: String) -> Bool {
        identifier == goalDoneID || identifier == WeeklyReviewSettings.notificationID || identifier == FinishByAlerts.overID || identifier.hasPrefix(intervalPrefix) || identifier.hasPrefix(overviewPrefix)
    }

    // MARK: Settings

    static var overviewEnabled: Bool {
        get { UserDefaults.v2.object(forKey: "v2.overviewEnabled") as? Bool ?? true }
        set { UserDefaults.v2.set(newValue, forKey: "v2.overviewEnabled") }
    }

    /// Minutes since midnight; 08:00 unless changed.
    static var overviewMinute: Int {
        get { UserDefaults.v2.object(forKey: "v2.overviewMinute") as? Int ?? 8 * 60 }
        set { UserDefaults.v2.set(newValue, forKey: "v2.overviewMinute") }
    }

    /// `overviewMinute` as a time today, for the date picker.
    static var overviewDate: Date {
        get { Calendar.current.date(bySettingHour: overviewMinute / 60, minute: overviewMinute % 60, second: 0, of: .now) ?? .now }
        set {
            let c = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            overviewMinute = (c.hour ?? 8) * 60 + (c.minute ?? 0)
        }
    }

    static var goalDoneEnabled: Bool {
        get { UserDefaults.v2.object(forKey: "v2.goalDoneEnabled") as? Bool ?? true }
        set { UserDefaults.v2.set(newValue, forKey: "v2.goalDoneEnabled") }
    }

    /// Goals whose own "notify at target" was changed in Now playing; the rest follow
    /// `goalDoneEnabled`. Stored per goal: whether you want it depends on the activity.
    private static let goalDoneByGoalKey = "v2.goalDoneByGoal"

    /// Notify when this goal reaches its target? The switch in Me → Notifications turning
    /// it off silences every goal, whatever each one says.
    static func goalDoneEnabled(for goalID: UUID) -> Bool {
        guard goalDoneEnabled else { return false }
        let byGoal = UserDefaults.v2.dictionary(forKey: goalDoneByGoalKey) as? [String: Bool] ?? [:]
        return byGoal[goalID.uuidString] ?? true
    }

    static func setGoalDoneEnabled(_ on: Bool, for goalID: UUID) {
        var byGoal = UserDefaults.v2.dictionary(forKey: goalDoneByGoalKey) as? [String: Bool] ?? [:]
        byGoal[goalID.uuidString] = on
        UserDefaults.v2.set(byGoal, forKey: goalDoneByGoalKey)
    }

    static var intervalAlertsEnabled: Bool {
        get { UserDefaults.v2.object(forKey: "v2.intervalAlertsEnabled") as? Bool ?? true }
        set { UserDefaults.v2.set(newValue, forKey: "v2.intervalAlertsEnabled") }
    }

    static func requestPermission() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    // MARK: Goal done

    /// Replaces any earlier one: only one session runs at a time.
    static func scheduleGoalDone(goalID: UUID, title: String, target: TimeInterval, remaining: TimeInterval) {
        FinishByStore.shared.timerChanged()
        guard V2Settings.isEnabled, goalDoneEnabled(for: goalID), target > 0, remaining > 1 else { return cancelGoalDone() }
        let content = UNMutableNotificationContent()
        content.title = "\(title) is done for today"
        content.body = "\(EditorFormat.minutes(max(1, Int((target / 60).rounded())))) reached. The timer is still running, so stop it or keep going."
        content.sound = .default
        // Time Sensitive: through Focus and summaries, so it sounds and vibrates when it happens.
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["goalId": goalID.uuidString]
        center.add(UNNotificationRequest(identifier: goalDoneID, content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: remaining, repeats: false)))
    }

    static func cancelGoalDone() {
        FinishByStore.shared.timerChanged()
        center.removePendingNotificationRequests(withIdentifiers: [goalDoneID])
    }

    // MARK: Interval ends

    /// Replaces the routine's alerts. The app is suspended when the phone is locked, so
    /// these are what tells you a step is over; with the app open they stay silent.
    static func scheduleIntervals(_ alerts: [IntervalTimerManager.Alert], now: Date = .now) {
        let ids = (0..<intervalLimit).map { intervalPrefix + "\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
        guard intervalAlertsEnabled else { return }
        for (id, alert) in zip(ids, alerts) {
            let delay = alert.date.timeIntervalSince(now)
            guard delay > 0.5 else { continue }
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            content.threadIdentifier = "v2-intervals"
            center.add(UNNotificationRequest(identifier: id, content: content,
                                             trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)))
        }
    }

    // MARK: Daily overview

    /// One notification a day for the next week, refreshed whenever the app opens or closes.
    @MainActor
    static func scheduleOverview(goals: [Goal], now: Date = .now, calendar: Calendar = .current) {
        center.removePendingNotificationRequests(withIdentifiers: (1...7).map { overviewPrefix + "\($0)" })
        guard overviewEnabled else { return }
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
                  let date = calendar.date(bySettingHour: overviewMinute / 60, minute: overviewMinute % 60, second: 0, of: day),
                  date > now, !RestDayStore.shared.isRest(day) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            let titles = overviewGoals(goals, weekday: weekday, isToday: offset == 0, now: now).prefix(overviewLimit).map(\.title)
            guard let body = overviewBody(titles) else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Your \(day.formatted(.dateTime.weekday(.wide)))"
            content.body = body
            content.sound = .default
            let when = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            center.add(UNNotificationRequest(identifier: overviewPrefix + "\(weekday)", content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }

    /// A short list to act on, not the whole day.
    private static let overviewLimit = 3

    /// Goals planned for that weekday: important ones first, then those that are behind.
    @MainActor
    static func overviewGoals(_ goals: [Goal], weekday: Int, isToday: Bool, now: Date = .now) -> [Goal] {
        let planned = goals.filter { goal in
            guard goal.status == .active, goal.focusState == .focus || goal.focusState == .alwaysOn else { return false }
            if let settings = goal.v2Settings {
                if case .opportunistic = settings.target { return false }
                if let days = goal.promotedWeekdays, !days.contains(weekday) { return false }
            } else if goal.unifiedTarget(for: weekday) <= 0 { return false }
            return !(isToday && goal.rhythmEvaluation(now: now).doneToday == true)
        }
        let behind = Set(planned.filter { $0.cardStatus(now: now).isBehind }.map(\.id))
        let important = planned.filter(\.isCritical), others = planned.filter { !$0.isCritical }
        return important + others.filter { behind.contains($0.id) } + others.filter { !behind.contains($0.id) }
    }

    /// "One goal today: Guitar.", "Your top 3: Guitar, Run, and Read."
    static func overviewBody(_ titles: [String]) -> String? {
        switch titles.count {
        case 0: nil
        case 1: "One goal today: \(titles[0])."
        default: "Your top \(min(titles.count, overviewLimit)): \(titles.prefix(overviewLimit).formatted(.list(type: .and)))."
        }
    }
}
