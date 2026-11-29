//
//  DeviceActivityMonitorExtension.swift
//  MomentumDeviceActivityMonitor (extension target — see README.md)
//
//  Enforces wind-down while Momentum is closed: shields the chosen apps at the
//  start of the nightly window and lifts the shield at wake-up. Reads the same
//  App Group settings the app writes (V2Keys.windDown).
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
        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity.rawValue == "momentum.winddown" else { return }
        store.clearAllSettings()
    }

    private func load() -> StoredWindDown? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: windDownKey) else { return nil }
        return try? JSONDecoder().decode(StoredWindDown.self, from: data)
    }
}
