//
//  RatingPrompt.swift
//  Momentum — v2 design
//
//  When to ask for an App Store rating: on the day done card, a good moment,
//  but only once someone has finished their day on 3 different days, at most
//  once per app version and 120 days apart. iOS still decides whether the prompt
//  shows (3 a year at most), so this only picks the moment.
//

import Foundation
import MomentumKit

enum RatingPrompt {
    static let daysNeeded = 3
    static let minimumGap: TimeInterval = 120 * 86_400

    private static let daysKey = "v2.rating.dayDoneDays"
    private static let versionKey = "v2.rating.askedVersion"
    private static let dateKey = "v2.rating.askedAt"

    struct State: Equatable {
        var dayDoneDays: Set<String> = []
        var askedVersion: String?
        var askedAt: Date?
    }

    /// Pure rule, for tests.
    static func shouldAsk(_ s: State, version: String, now: Date) -> Bool {
        guard s.dayDoneDays.count >= daysNeeded, s.askedVersion != version else { return false }
        if let last = s.askedAt, now.timeIntervalSince(last) < minimumGap { return false }
        return true
    }

    static var state: State {
        let d = UserDefaults.v2
        return State(dayDoneDays: Set(d.stringArray(forKey: daysKey) ?? []),
                     askedVersion: d.string(forKey: versionKey),
                     askedAt: d.object(forKey: dateKey) as? Date)
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// The day done card appeared today: count the day; true if now's the time to ask.
    static func dayDone(now: Date = .now) -> Bool {
        var days = state.dayDoneDays
        days.insert(CompletionIsland.dayKey(now))
        UserDefaults.v2.set(Array(days.sorted().suffix(30)), forKey: daysKey)
        return shouldAsk(state, version: appVersion, now: now)
    }

    static func markAsked(now: Date = .now) {
        UserDefaults.v2.set(appVersion, forKey: versionKey)
        UserDefaults.v2.set(now, forKey: dateKey)
    }
}
