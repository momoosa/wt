//
//  MomentumShieldAction.swift
//  MomentumShieldAction
//
//  The lock screen's buttons. An extension can't open Momentum itself, so "Start a …
//  session" / "Open Momentum" posts a notification that does, then closes the locked app.
//

import ManagedSettings
import UserNotifications

final class MomentumShieldAction: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(action, ShieldReason.find(app: application), completionHandler)
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(action, ShieldReason.find(web: webDomain), completionHandler)
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(action, ShieldReason.find(category: category), completionHandler)
    }

    private func respond(_ action: ShieldAction, _ reason: ShieldReason,
                         _ completion: @escaping (ShieldActionResponse) -> Void) {
        guard action == .primaryButtonPressed else { return completion(.close) }
        let content = UNMutableNotificationContent()
        switch reason {
        case .paired(let theme, let name):
            content.title = "Start a \(name.lowercased()) session"
            content.body = "Tap to pick one in Momentum."
            content.userInfo = ["theme": theme]
        case .other:
            content.title = "Momentum"
            content.body = "Tap to open Momentum."
        case .windDown:
            return completion(.close)
        }
        let request = UNNotificationRequest(identifier: "v2-shield", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { _ in completion(.close) }
    }
}
