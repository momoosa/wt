//
//  BountyStore.swift
//  Momentum — v2 design
//
//  Minutes earned by finishing a goal by its deadline, spent on the paired apps: they open
//  for a while, then the Device Activity extension locks them again, app open or not.
//

import DeviceActivity
import Foundation
import MomentumKit
import OSLog

@MainActor
@Observable
final class BountyStore {
    static let shared = BountyStore()
    /// Small and fixed on purpose: enough to want, not enough to lose an evening to.
    static let chunk = 10
    static let choices = [0, 10, 20, 30]
    private static let minutesKey = "v2.bountyMinutes", untilKey = "v2.bountyUntil"
    private static let activity = DeviceActivityName(rawValue: "momentum.bounty")

    private(set) var minutes = UserDefaults.v2.integer(forKey: minutesKey)
    private(set) var openUntil = UserDefaults.v2.object(forKey: untilKey) as? Date
    @ObservationIgnored private var closing: Task<Void, Never>?

    /// Bounties need apps that are locked the rest of the time.
    var isAvailable: Bool { ScreenTimeManager.shared.isAuthorized && !PairedAppsManager.shared.pairedThemes.isEmpty }
    func isOpen(now: Date = .now) -> Bool { openUntil.map { $0 > now } ?? false }

    func earn(_ amount: Int) { setMinutes(minutes + amount) }

    /// Opens the paired apps for `chunk` minutes. False when iOS won't time it: nothing is
    /// spent then, since nothing would lock them again.
    @discardableResult
    func spend(now: Date = .now) -> Bool {
        guard minutes >= Self.chunk, !isOpen(now: now) else { return false }
        let until = now.addingTimeInterval(Double(Self.chunk) * 60)
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        // iOS won't time less than 15 minutes, so the stretch it's given starts in the past.
        let schedule = DeviceActivitySchedule(intervalStart: Calendar.current.dateComponents(parts, from: until.addingTimeInterval(-16 * 60)),
                                              intervalEnd: Calendar.current.dateComponents(parts, from: until), repeats: false)
        do { try DeviceActivityCenter().startMonitoring(Self.activity, during: schedule) } catch {
            AppLogger.app.error("Couldn't time the earned minutes: \(error.localizedDescription)")
            return false
        }
        setMinutes(minutes - Self.chunk)
        openUntil = until
        UserDefaults.v2.set(until, forKey: Self.untilKey)
        PairedAppsManager.shared.openAll()
        closeWhenOver(now: now)
        return true
    }

    /// Locks the apps again once the time is up, if the app is open by then.
    func closeWhenOver(now: Date = .now) {
        guard let openUntil else { return }
        closing?.cancel()
        closing = Task {
            try? await Task.sleep(for: .seconds(max(openUntil.timeIntervalSince(now), 0)))
            guard !Task.isCancelled else { return }
            self.openUntil = nil
            UserDefaults.v2.removeObject(forKey: Self.untilKey)
            PairedAppsManager.shared.relock()
        }
    }

    private func setMinutes(_ value: Int) {
        minutes = max(value, 0)
        UserDefaults.v2.set(minutes, forKey: Self.minutesKey)
    }
}
