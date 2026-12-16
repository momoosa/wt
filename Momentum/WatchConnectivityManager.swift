//
//  WatchConnectivityManager.swift
//  Momentum
//
//  Created by Claude on 08/03/2026.
//
//  Keeps the watch up to date and carries out what's tapped there. Commands take the
//  same route as the widget's buttons, so they also work when iOS wakes the app in the
//  background with no screen open.
//

import Foundation
import SwiftData
import WatchConnectivity
import MomentumKit
import OSLog

final class WatchConnectivityManager: NSObject {
    static let shared = WatchConnectivityManager()

    private let session = WCSession.default
    private let logger = Logger(subsystem: "com.moosa.momentum.ios", category: "WatchConnectivity")
    @MainActor private var lastSent: WatchState?
    /// Set at launch, before any message can arrive.
    @MainActor var container: ModelContainer?

    private override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        session.delegate = self
        session.activate()
    }

    // MARK: - State

    @MainActor
    func syncState() {
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let state = WatchState(today: WidgetTodaySnapshot.load(), timer: currentTimer())
        guard state != lastSent else { return }
        do {
            try session.updateApplicationContext(state.context)
            lastSent = state
        } catch {
            logger.error("Couldn't update the watch: \(error.localizedDescription)")
        }
    }

    @MainActor
    private func currentTimer() -> WatchState.Timer? {
        guard let store = SessionTimerStore(), let id = store.currentSessionID, let goalSession = find(id) else { return nil }
        return WatchState.Timer(
            sessionID: id, title: goalSession.title, theme: goalSession.glowTheme.rawValue,
            symbol: goalSession.goal?.glowSymbol ?? goalSession.glowTheme.symbol,
            elapsed: store.elapsed, startedAt: store.isPaused ? nil : store.startedAt,
            target: goalSession.goal?.liveActivityTarget() ?? 0)
    }

    @MainActor
    private func find(_ id: String) -> GoalSession? {
        guard let uuid = UUID(uuidString: id), let context = container?.mainContext else { return nil }
        return try? context.fetch(FetchDescriptor<GoalSession>(predicate: #Predicate { $0.id == uuid })).first
    }

    // MARK: - Commands

    @MainActor
    func handle(_ message: [String: Any]) async {
        guard let command = (message["command"] as? String).flatMap(WatchCommand.init(rawValue:)),
              let id = message["sessionID"] as? String, let session = find(id), let goal = session.goal,
              let context = container?.mainContext else {
            logger.warning("Ignored a watch command that doesn't match a goal")
            return
        }
        // Held back while the phone was out of reach: too late to start or stop a timer.
        let age = (message["sentAt"] as? TimeInterval).map { Date.now.timeIntervalSince1970 - $0 } ?? 0
        let running = SessionTimerStore()?.currentSessionID
        let dayID = session.day?.id ?? ""
        do {
            switch command {
            case .start where running != id && age < 120:
                _ = try await ToggleTimerIntent(sessionID: id, dayID: dayID).perform()
            case .stop where running == id && age < 120:
                _ = try await ToggleTimerIntent(sessionID: id, dayID: dayID).perform()
            case .pauseResume where running == id && age < 120:
                _ = try await PauseResumeTimerIntent(sessionID: id, dayID: dayID).perform()
            case .log:
                let minutes = message["minutes"] as? Int ?? 0
                guard minutes > 0 else { break }
                let end = Date.now.addingTimeInterval(-age)
                let entry = HistoricalSession(title: "\(goal.title) - Manual Entry", start: end.addingTimeInterval(TimeInterval(-minutes * 60)),
                                              end: end, healthKitType: nil, needsHealthKitRecord: false)
                entry.goalIDs = [goal.id.uuidString]
                context.insert(entry)
                session.day?.add(historicalSession: entry)
                try context.save()
            case .tick:
                V2Tick.log(session, context: context, now: Date.now.addingTimeInterval(-age))
            default:
                break
            }
        } catch {
            logger.error("Watch command failed: \(error.localizedDescription)")
        }
        NotificationCenter.default.post(name: NSNotification.Name("SessionTimerExternalChange"), object: nil)
        lastSent = nil   // the watch shows its own guess until this arrives
        syncState()
    }

    /// WatchConnectivity's dictionaries hold only property-list values.
    private struct Message: @unchecked Sendable { let values: [String: Any] }

    private func receive(_ values: [String: Any]) {
        let message = Message(values: values)
        Task { @MainActor in await handle(message.values) }
    }
}

// MARK: - WCSessionDelegate

extension WatchConnectivityManager: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if let error { logger.error("Activation failed: \(error.localizedDescription)") }
        Task { @MainActor in syncState() }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    /// The watch app was installed, or another watch paired.
    func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            lastSent = nil
            syncState()
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { receive(message) }

    /// The watch asks for a reply so it knows the tap arrived.
    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        receive(message)
        replyHandler(["received": true])
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) { receive(userInfo) }
}
