//
//  V2Notifications.swift
//  Momentum — v2 design
//
//  Two notifications that aren't nudges: the morning overview, and "done for today"
//  when a running session reaches its amount. Both are scheduled ahead of time, since
//  the app is usually suspended when they're due.
//

import Foundation
import UserNotifications
import MomentumKit

enum V2Notifications {
    private static let goalDoneID = "v2-goal-done"
    private static let overviewPrefix = "v2-overview-"
    private static var center: UNUserNotificationCenter { .current() }

    static func isOwn(_ identifier: String) -> Bool {
        identifier == goalDoneID || identifier.hasPrefix(overviewPrefix)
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

    static func requestPermission() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    // MARK: Goal done

    /// Replaces any earlier one: only one session runs at a time.
    static func scheduleGoalDone(goalID: UUID, title: String, target: TimeInterval, remaining: TimeInterval) {
        guard V2Settings.isEnabled, goalDoneEnabled, target > 0, remaining > 1 else { return cancelGoalDone() }
        let content = UNMutableNotificationContent()
        content.title = "\(title) is done for today"
        content.body = "\(EditorFormat.minutes(max(1, Int((target / 60).rounded())))) reached. The timer is still running, so stop it or keep going."
        content.sound = .default
        content.userInfo = ["goalId": goalID.uuidString]
        center.add(UNNotificationRequest(identifier: goalDoneID, content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: remaining, repeats: false)))
    }

    static func cancelGoalDone() {
        center.removePendingNotificationRequests(withIdentifiers: [goalDoneID])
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
                  date > now else { continue }
            let weekday = calendar.component(.weekday, from: day)
            let titles = overviewGoals(goals, weekday: weekday, isToday: offset == 0, now: now).map(\.title)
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

    /// Goals planned for that weekday: in focus or important, important ones first.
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
        return planned.filter(\.isCritical) + planned.filter { !$0.isCritical }
    }

    /// "Guitar", "Guitar and Run", "4 goals: Guitar, Run, Read and 1 more".
    static func overviewBody(_ titles: [String]) -> String? {
        switch titles.count {
        case 0: return nil
        case 1: return "One goal today: \(titles[0])."
        case 2, 3: return "\(titles.count) goals today: \(titles.formatted(.list(type: .and)))."
        default: return "\(titles.count) goals today: \((titles.prefix(3) + ["\(titles.count - 3) more"]).formatted(.list(type: .and)))."
        }
    }
}
