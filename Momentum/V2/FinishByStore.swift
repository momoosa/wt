//
//  FinishByStore.swift
//  Momentum — v2 design
//
//  The day's one "Finish by" promise: keeps it, its two alerts and its Lock Screen countdown
//  in step with the timer, and pays out the bounty when the goal is finished in time.
//

import ActivityKit
import Foundation
import MomentumKit
import OSLog
import SwiftUI
import UserNotifications

@MainActor
@Observable
final class FinishByStore {
    static let shared = FinishByStore()
    private static let key = "v2.finishBy"

    private(set) var current: FinishBy?
    /// Ran out unfinished, and hasn't been asked about yet.
    var missed: FinishBy?

    private init() {
        current = UserDefaults.v2.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(FinishBy.self, from: $0) }
    }

    func promise(for goalID: UUID?, now: Date = .now) -> FinishBy? {
        guard let current, current.goalID == goalID, current.dayID == now.yearMonthDayID(with: .current) else { return nil }
        return current
    }

    // MARK: Making and dropping it

    /// Replaces any earlier promise: one at a time keeps it meaningful.
    func commit(_ promise: FinishBy) {
        set(promise)
        LaterStore.shared.set(nil, for: promise.goalID)
        refresh()
        Task {
            // Alerts added before iOS has the user's answer are dropped, so add them again after.
            await V2Notifications.requestPermission()
            refresh()
        }
    }

    func letGo() {
        set(nil)
        refresh()
    }

    private func set(_ promise: FinishBy?) {
        guard promise != current else { return }
        current = promise
        if let promise, let data = try? JSONEncoder().encode(promise) {
            UserDefaults.v2.set(data, forKey: Self.key)
        } else {
            UserDefaults.v2.removeObject(forKey: Self.key)
        }
    }

    // MARK: Keeping up

    /// Checks the promise against today's sessions: finished, run out, or still on.
    func sync(sessions: [GoalSession], now: Date = .now) {
        guard var promise = current else { return }
        guard promise.dayID == now.yearMonthDayID(with: .current) else { return letGo() }
        // Not loaded yet, right after launch.
        guard let session = sessions.first(where: { $0.goal?.id == promise.goalID }) else { return }
        if session.status == .skipped { return letGo() }
        if session.v2IsDone {
            let finished = now <= promise.deadline ? now : session.finishedAt ?? now
            return finish(promise, at: finished)
        }
        if now >= promise.deadline {
            // Still working on it: let them finish.
            guard Self.runningSessionID != session.id else { return }
            missed = promise
            return letGo()
        }
        promise.lead = session.finishByLead.seconds
        promise.sessionID = session.id
        if promise != current {
            set(promise)
            refresh()
        }
    }

    /// The running session reached today's amount.
    func targetReached(sessionID: UUID, now: Date = .now) {
        guard let current, current.sessionID == sessionID else { return }
        finish(current, at: now)
    }

    private func finish(_ promise: FinishBy, at date: Date) {
        letGo()
        guard date <= promise.deadline else { return }
        let spare = Int(promise.deadline.timeIntervalSince(date) / 60)
        var message = spare >= 1 ? "\(promise.title) done with \(EditorFormat.minutes(spare)) to spare" : "\(promise.title) done in time"
        if promise.bounty > 0 {
            BountyStore.shared.earn(promise.bounty)
            message += " · \(promise.bounty) min earned"
        }
        NotificationCenter.default.post(name: NSNotification.Name("ShowToast"), object: message)
    }

    /// The running (not paused) session, as the timer and the Live Activity buttons store it.
    static var runningSessionID: UUID? {
        let id = UserDefaults.v2.string(forKey: "ActiveSessionIDV1")
        guard let id, UserDefaults.v2.string(forKey: "PausedSessionIDV1") != id else { return nil }
        return UUID(uuidString: id)
    }

    /// Call when the timer starts, pauses or stops. Waits a turn, so the timer's state is saved.
    func timerChanged() {
        guard current != nil else { return }
        Task { refresh() }
    }

    /// Alerts and the countdown are for before you start; the session has its own.
    private func refresh(now: Date = .now) {
        let waiting = current.flatMap { $0.deadline > now && Self.runningSessionID != $0.sessionID ? $0 : nil }
        FinishByAlerts.schedule(waiting, now: now)
        FinishByActivity.show(waiting, now: now)
    }
}

// MARK: - What a goal still needs

extension GoalSession {
    /// The time left to do today. Goals without a length get a head start instead.
    var finishByLead: (seconds: TimeInterval, isTimed: Bool) {
        if goal?.isTickGoal == true { return (10 * 60, false) }
        guard targetUnit.isTimeBased else { return (30 * 60, false) }
        let target = goal?.liveActivityTarget() ?? unifiedTargetValue
        guard target > 0 else { return (30 * 60, false) }
        // Whole minutes, so a running clock doesn't change it every second.
        return (max(((target - elapsedTime) / 60).rounded(.up), 1) * 60, true)
    }

    /// When the logged time reached today's amount, for a finish noticed only later.
    var finishedAt: Date? {
        let entries = historicalSessions.map { (start: $0.startDate, end: $0.endDate) }
        if goal?.isTickGoal != true, targetUnit.isTimeBased, let target = goal?.liveActivityTarget(),
           let date = FinishBy.reached(target, in: entries) { return date }
        return entries.map(\.end).max()
    }
}

// MARK: - Alerts

enum FinishByAlerts {
    static let startID = "v2-finishby-start"
    static let overID = "v2-finishby-over"
    static let startAction = "FINISH_BY_START", pickAction = "FINISH_BY_PICK", letGoAction = "FINISH_BY_LET_GO"

    /// Replaces both alerts; nil only removes them.
    static func schedule(_ promise: FinishBy?, now: Date = .now) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [startID, overID])
        guard let promise else { return center.removeDeliveredNotifications(withIdentifiers: [startID, overID]) }
        registerCategories()
        let text = startText(promise)
        add(startID, text.title, text.body, at: promise.lastSafeStart, promise, now: now)
        add(overID, "Time's up for \(promise.title)", "Pick a new time, or let it go for today.", at: promise.deadline, promise, now: now)
    }

    static func startText(_ promise: FinishBy) -> (title: String, body: String) {
        let time = promise.deadline.formatted(date: .omitted, time: .shortened), minutes = Int((promise.lead / 60).rounded())
        return promise.isTimed
            ? ("Start \(promise.title) now", "It needs \(EditorFormat.minutes(minutes)). This is the last safe start to finish by \(time).")
            : ("\(EditorFormat.minutes(minutes)) left for \(promise.title)", "You said you'd finish by \(time).")
    }

    private static func add(_ id: String, _ title: String, _ body: String, at date: Date, _ promise: FinishBy, now: Date) {
        let delay = date.timeIntervalSince(now)
        // Chosen with no time to spare: they're already looking at it.
        guard delay > 30 else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = id
        content.userInfo = ["goalId": promise.goalID.uuidString]
        UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)))
    }

    /// Adds to the app's other categories; setting them replaces the whole list.
    private static func registerCategories() {
        let start = UNNotificationCategory(identifier: startID, actions: [
            UNNotificationAction(identifier: startAction, title: "Start", options: .foreground),
        ], intentIdentifiers: [])
        let over = UNNotificationCategory(identifier: overID, actions: [
            UNNotificationAction(identifier: pickAction, title: "Pick a new time", options: .foreground),
            UNNotificationAction(identifier: letGoAction, title: "Let it go"),
        ], intentIdentifiers: [])
        Task {
            let center = UNUserNotificationCenter.current()
            let others = await center.notificationCategories().filter { $0.identifier != startID && $0.identifier != overID }
            center.setNotificationCategories(others.union([start, over]))
        }
    }

    /// True when the response was to one of these alerts.
    static func handle(_ response: UNNotificationResponse) -> Bool {
        let request = response.notification.request
        guard request.identifier == startID || request.identifier == overID else { return false }
        guard let goalID = request.content.userInfo["goalId"] as? String else { return true }
        switch response.actionIdentifier {
        case startAction: PendingOpen.shared.target = .start(goalID)
        case pickAction:
            FinishByStore.shared.letGo()
            PendingOpen.shared.target = .finishBy(goalID)
        case letGoAction: FinishByStore.shared.letGo()
        case UNNotificationDismissActionIdentifier: break
        default:
            // A tap on the "time's up" alert opens the app, which asks there.
            if request.identifier == startID { PendingOpen.shared.target = .goal(goalID) }
        }
        return true
    }
}

// MARK: - Lock Screen countdown

enum FinishByActivity {
    static func show(_ promise: FinishBy?, now: Date = .now) {
        let running = Activity<FinishByAttributes>.activities
        let keep = promise.flatMap { p in running.first { $0.attributes.goalID == p.goalID.uuidString && $0.activityState != .ended && $0.activityState != .dismissed } }
        for activity in running where activity.id != keep?.id {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        guard let promise, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = FinishByAttributes.ContentState(deadline: promise.deadline, lead: promise.lead,
                                                    isTimed: promise.isTimed, bounty: promise.bounty)
        // Going stale is what makes the system redraw it without the app: once when it turns
        // urgent, or at the deadline if it already is.
        let urgentAt = promise.deadline.addingTimeInterval(-FinishBy.urgentWindow)
        let content = ActivityContent(state: state, staleDate: urgentAt > now ? urgentAt : promise.deadline)
        if let keep {
            Task { await keep.update(content) }
        } else {
            do {
                _ = try Activity.request(attributes: FinishByAttributes(goalID: promise.goalID.uuidString, title: promise.title,
                                                                        theme: promise.theme, symbol: promise.symbol), content: content)
            } catch {
                // Can't start from the background; the next time the app opens does it.
                AppLogger.app.info("Finish-by countdown not shown: \(error.localizedDescription)")
            }
        }
    }
}
