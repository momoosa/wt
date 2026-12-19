//
//  ShieldReason.swift
//  Why Momentum has an app locked, read from the App Group the app writes.
//  (The same file is in MomentumShieldAction/: extensions can't share the app's code.)
//

import FamilyControls
import Foundation
import ManagedSettings

enum ShieldReason {
    /// Paired with a theme: opens during a session in it.
    case paired(theme: String, name: String)
    /// Wind down: resting until the morning.
    case windDown(wakeMinute: Int)
    /// Locked some other way (a goal's own app blocking).
    case other

    private static let defaults = UserDefaults(suiteName: "group.com.moosa.momentum.ios")

    static func find(app: ApplicationToken? = nil, category: ActivityCategoryToken? = nil,
                     web: WebDomainToken? = nil) -> ShieldReason {
        func matches(_ s: FamilyActivitySelection) -> Bool {
            if let app, s.applicationTokens.contains(app) { return true }
            if let category, s.categoryTokens.contains(category) { return true }
            if let web, s.webDomainTokens.contains(web) { return true }
            return false
        }
        // Wind down's own lock is on (at night): that's the reason, even for a paired app,
        // since starting a session won't open it until morning.
        if shields(ManagedSettingsStore(named: .init(rawValue: "momentum.winddown")), app: app, category: category, web: web),
           let data = defaults?.data(forKey: "v2.windDown"),
           let wind = try? JSONDecoder().decode(StoredWindDown.self, from: data) {
            return .windDown(wakeMinute: wind.wakeMinute ?? 7 * 60)
        }
        if let pairings = defaults?.dictionary(forKey: "v2.pairings") as? [String: Data] {
            for theme in themeOrder {
                guard let data = pairings[theme],
                      let s = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data), matches(s) else { continue }
                return .paired(theme: theme, name: themeNames[theme] ?? theme.capitalized)
            }
        }
        if let data = defaults?.data(forKey: "v2.windDown"),
           let wind = try? JSONDecoder().decode(StoredWindDown.self, from: data), wind.enabled,
           let apps = wind.restingApps, let s = try? JSONDecoder().decode(FamilyActivitySelection.self, from: apps), matches(s) {
            return .windDown(wakeMinute: wind.wakeMinute ?? 7 * 60)
        }
        return .other
    }

    private static func shields(_ store: ManagedSettingsStore, app: ApplicationToken?,
                                category: ActivityCategoryToken?, web: WebDomainToken?) -> Bool {
        if let app, store.shield.applications?.contains(app) == true { return true }
        if let web, store.shield.webDomains?.contains(web) == true { return true }
        if let category, case .specific(let categories, _)? = store.shield.applicationCategories,
           categories.contains(category) { return true }
        return false
    }

    private struct StoredWindDown: Decodable {
        var enabled: Bool
        var wakeMinute: Int?
        var restingApps: Data?
    }

    /// Mirrors GlowTheme (MomentumKit): raw values and display names.
    static let themeOrder = ["focus", "learn", "move", "create", "meditate", "chores", "side"]
    static let themeNames = ["focus": "Work", "learn": "Learning", "move": "Movement", "create": "Creative",
                             "meditate": "Mindfulness", "chores": "Chores", "side": "Side project"]
}
