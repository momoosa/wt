//
//  V2NotificationGate.swift
//  Momentum — v2 design
//
//  Bridges MomentumKit's NotificationPolicy (README §7) to real scheduling.
//  Call `shouldSchedule` right before adding a goal nudge; it records the
//  nudge in the ledger when allowed. Responses call `record(response:)`.
//

import Foundation
import UserNotifications
import MomentumKit

/// Each goal's promoted weekdays, refreshed whenever Today works out its list,
/// so nudges scheduled from elsewhere (only a goal ID in hand) can respect them.
@MainActor
enum MomentPromotion {
    static var days: [UUID: Set<Int>] = [:]
}

enum V2NotificationGate {
    /// Returns false when the policy says no. No-op (true) when v2 is off.
    static func shouldSchedule(goalID: UUID?, at date: Date, kind: NudgeKind = .moment, gapStart: Date? = nil) -> Bool {
        guard V2Settings.isEnabled else { return true }
        // README §18.8: nudges are for focus goals (and critical ones) only.
        guard FocusStore.shared.allowsNudges(goalID: goalID) else { return false }
        // Rest days are quiet.
        if RestDayStore.shared.isRest(date) { return false }
        // Promoted on certain days only (a weekend moment): quiet on the others.
        if let goalID, let days = MomentPromotion.days[goalID],
           !days.contains(Calendar.current.component(.weekday, from: date)) { return false }
        NudgeLedger.shared.expireStale()
        let policy = NotificationPolicy(budget: V2Settings.budget)
        let request = NotificationPolicy.Request(
            goalID: goalID,
            kind: kind,
            at: date,
            gapStart: gapStart,
            sleepFocusOn: false,
            workFocusOn: false,
            goalAllowedInWorkFocus: true,
            silencedUntil: goalID.flatMap { V2Settings.silencedUntil(goalID: $0) }
        )
        guard policy.decide(request, history: NudgeLedger.shared.all) == .allow else { return false }
        NudgeLedger.shared.append(NudgeRecord(goalID: goalID, kind: kind, sentAt: date, gapStart: gapStart))
        return true
    }

    /// Moment-led, ≤ 2 lines, actionable, no exclamation marks (README §7).
    static func content(goalTitle: String, minutes: Int, momentName: String?, reason: String?) -> (title: String, body: String) {
        let title = momentName.map { "\($0) just landed" } ?? "\(goalTitle) fits now"
        let reasonPart = reason.map { "\($0). " } ?? ""
        return (title, "\(reasonPart)\(goalTitle) is at the top of Today · \(minutes) min")
    }

    /// Hook from the notification delegate.
    static func record(actionIdentifier: String, userInfo: [AnyHashable: Any]) {
        let id = (userInfo["goalId"] as? String).flatMap(UUID.init(uuidString:))
        let outcome: NudgeOutcome
        switch actionIdentifier {
        case UNNotificationDismissActionIdentifier: outcome = .ignored
        case "LATER", "SNOOZE", "snooze": outcome = .later
        case "NOT_TODAY", "SKIP", "skip":
            outcome = .notToday
            if let id {
                let tomorrow = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
                V2Settings.silence(goalID: id, until: tomorrow)
            }
        default: outcome = .started
        }
        NudgeLedger.shared.resolve(goalID: id, outcome: outcome)
    }
}
