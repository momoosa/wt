//
//  WatchConnectivityManager.swift
//  MomentumWatch Watch App
//
//  Created by Claude on 08/03/2026.
//
//  Receives what Today looks like and the running session, and sends taps to the iPhone.
//

import SwiftUI
import WatchConnectivity
import WidgetKit
import MomentumKit
import OSLog

@MainActor
@Observable
final class WatchConnectivityManager: NSObject {
    static let shared = WatchConnectivityManager()

    private(set) var state = WatchState.load()
    /// Short line under the list when a tap has to wait for the iPhone.
    private(set) var notice: String?
    @ObservationIgnored private let logger = Logger(subsystem: "com.moosa.momentum.watchkitapp", category: "WatchConnectivity")

    private override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ command: WatchCommand, sessionID: String, minutes: Int = 0) {
        guessResult(of: command, sessionID: sessionID)
        let session = WCSession.default
        let message = command.message(sessionID: sessionID, minutes: minutes)
        guard session.isReachable else { return queue(message, command) }
        session.sendMessage(message, replyHandler: { _ in }) { error in
            let text = error.localizedDescription
            Task { @MainActor in
                self.logger.error("Not delivered: \(text)")
                self.queue(command.message(sessionID: sessionID, minutes: minutes), command)
            }
        }
    }

    private func queue(_ message: [String: Any], _ command: WatchCommand) {
        switch command {
        case .log, .tick:
            // Safe to arrive late: the time it was tapped goes with it.
            WCSession.default.transferUserInfo(message)
            show("Saved. Your iPhone will add it.")
        default:
            state = WatchState.load()   // take the guess back
            show("Can't reach your iPhone")
        }
    }

    private func show(_ text: String) {
        notice = text
        Task {
            try? await Task.sleep(for: .seconds(4))
            if notice == text { notice = nil }
        }
    }

    /// Shows the result straight away; the iPhone's answer replaces it.
    private func guessResult(of command: WatchCommand, sessionID: String) {
        let now = Date.now
        switch command {
        case .start:
            guard let item = state?.today?.items.first(where: { $0.sessionID == sessionID }) else { return }
            state?.timer = .init(sessionID: sessionID, title: item.title, theme: item.theme, symbol: item.symbol,
                                 elapsed: 0, startedAt: now, target: 0)
        case .stop:
            state?.timer = nil
        case .pauseResume:
            guard var timer = state?.timer else { return }
            timer.elapsed = timer.total(at: now)
            timer.startedAt = timer.startedAt == nil ? now : nil
            state?.timer = timer
        case .log, .tick:
            break
        }
    }

    private func apply(_ new: WatchState) {
        state = new
        new.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension WatchConnectivityManager: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        guard let new = WatchState(context: session.receivedApplicationContext) else { return }
        Task { @MainActor in apply(new) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let new = WatchState(context: applicationContext) else { return }
        Task { @MainActor in apply(new) }
    }
}
