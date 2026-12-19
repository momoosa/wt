//
//  DeviceActivityMonitorExtension.swift
//  MomentumDeviceActivityMonitor (see README.md)
//
//  Enforces wind-down while Momentum is closed: shields the chosen apps at the
//  start of the nightly window and lifts the shield at wake-up. Reads the same
//  App Group settings the app writes (V2Keys.windDown). Also locks the paired apps again when
//  the minutes earned with a bounty run out, and when a paused session outlasts its grace.
//

import DeviceActivity
import ManagedSettings
import FamilyControls
import Foundation

private let appGroup = "group.com.moosa.momentum.ios"
private let windDownKey = "v2.windDown"

/// Mirror of the fields the app stores (WindDownSettings in Momentum/V2).
private struct StoredWindDown: Decodable {
    var enabled: Bool
    var restingApps: Data?
}

final class MomentumDeviceActivityMonitor: DeviceActivityMonitor {
    private let store = ManagedSettingsStore(named: ManagedSettingsStore.Name(rawValue: "momentum.winddown"))

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        guard activity.rawValue == "momentum.winddown",
              let settings = load(), settings.enabled,
              let data = settings.restingApps,
              let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else { return }
        shield(store, with: selection)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        switch activity.rawValue {
        case "momentum.winddown": store.clearAllSettings()
        case "momentum.bounty": lockPairedApps()
        case "momentum.pauseRelock":
            // Resumed in the meantime, or earned minutes are open: leave them.
            guard let defaults = UserDefaults(suiteName: appGroup),
                  defaults.object(forKey: "v2.pauseRelockAt") != nil else { return }
            defaults.removeObject(forKey: "v2.pauseRelockAt")
            if let until = defaults.object(forKey: "v2.bountyUntil") as? Date, until > .now { return }
            lockPairedApps()
            defaults.removeObject(forKey: "v2.unlockedTheme")
        default: break
        }
    }

    /// Mirrors PairedAppsManager.relock(): everything except the apps of a session under way.
    private func lockPairedApps() {
        guard let defaults = UserDefaults(suiteName: appGroup),
              let pairings = defaults.dictionary(forKey: "v2.pairings") as? [String: Data] else { return }
        let running = defaults.string(forKey: "ActiveSessionIDV1")
        let isRunning = running != nil && defaults.string(forKey: "PausedSessionIDV1") != running
        let unlocked = isRunning ? defaults.string(forKey: "v2.unlockedTheme") : nil
        for (theme, data) in pairings where theme != unlocked {
            guard let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else { continue }
            shield(ManagedSettingsStore(named: ManagedSettingsStore.Name(rawValue: "momentum.paired.\(theme)")), with: selection)
        }
    }

    private func shield(_ store: ManagedSettingsStore, with selection: FamilyActivitySelection) {
        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
    }

    private func load() -> StoredWindDown? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: windDownKey) else { return nil }
        return try? JSONDecoder().decode(StoredWindDown.self, from: data)
    }
}
