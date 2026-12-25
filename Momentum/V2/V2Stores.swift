//
//  V2Stores.swift
//  Momentum — v2 design
//
//  Small JSON / UserDefaults stores for v2 state that the SwiftData schema
//  doesn't cover yet: moments, session moods, the notification ledger and
//  v2 settings. Kept out of SwiftData on purpose — the schema is declared in
//  five places (app, widget, watch, intents) and a mismatch can drop data.
//  Everything lives in the App Group so extensions can read it.
//

import Foundation
import SwiftUI
import MomentumKit

enum V2Keys {
    static let appGroup = "group.com.moosa.momentum.ios"
    static let useV2 = "useV2Design"
    static let budget = "v2.notificationBudget"
    static let recapMode = "v2.recapMode"
    static let recapShownDay = "v2.recapFullScreenShownDay"
    static let onboardingDone = "v2.onboardingDone"
    static let silenced = "v2.silencedGoals"          // [goalID: Date]
    static let windDown = "v2.windDown"
    static let pairings = "v2.pairings"
    static let unlockedTheme = "v2.unlockedTheme"
    static let lastLaunchSource = "v2.lastLaunchSource"
}

extension UserDefaults {
    static var v2: UserDefaults {
        UserDefaults(suiteName: ScreenshotMode.isOn ? ScreenshotMode.suite : V2Keys.appGroup) ?? .standard
    }
}

// MARK: - JSON file helper

enum V2File {
    static func url(_ name: String) -> URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: V2Keys.appGroup)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent(ScreenshotMode.isOn ? ScreenshotMode.folderName : "v2", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }

    static func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, to name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url(name), options: .atomic)
    }
}

// MARK: - Theme bridge

extension GlowTheme {
    var momentTheme: MomentTheme { MomentTheme(rawValue: rawValue) ?? .side }
    init(_ m: MomentTheme) { self = GlowTheme(rawValue: m.rawValue) ?? .side }
}

// MARK: - Moments

@MainActor
@Observable
final class MomentStore {
    static let shared = MomentStore()
    private static let file = "moments.json"

    private(set) var moments: [Moment] = []
    private(set) var didMigrate = false

    private init() {
        if let saved = V2File.load([Moment].self, from: Self.file) {
            moments = saved
            didMigrate = true
        }
    }

    func upsert(_ moment: Moment) {
        if let i = moments.firstIndex(where: { $0.id == moment.id }) {
            moments[i] = moment
        } else {
            moments.append(moment)
        }
        persist()
    }

    func delete(_ id: UUID) {
        moments.removeAll { $0.id == id }
        persist()
    }

    func setEnabled(_ id: UUID, _ enabled: Bool) {
        guard let i = moments.firstIndex(where: { $0.id == id }) else { return }
        moments[i].isEnabled = enabled
        persist()
    }

    func moments(for goal: Goal) -> [(Moment, String?)] {
        let theme = goal.glowTheme.momentTheme
        return moments
            .filter { $0.includes(goalID: goal.id, theme: theme) }
            .map { ($0, $0.membershipReason(goalID: goal.id, theme: theme)) }
    }

    private func persist() { V2File.save(moments, to: Self.file) }

    // MARK: One-time migration (docs/V2_IMPLEMENTATION.md)

    /// Turns each smart `GoalTag` into a Moment carrying its triggers and goals,
    /// and per-goal weather/location triggers into a moment for that goal.
    /// Runs once; the old fields are left untouched so v1 keeps working.
    func migrateIfNeeded(goals: [Goal]) {
        guard !didMigrate else { return }
        defer { didMigrate = true; persist() }

        var seenTags = Set<String>()
        for goal in goals where goal.status == .active {
            let tags = [goal.primaryTag].compactMap { $0 } + (goal.otherTags ?? [])
            for tag in tags where tag.isSmart {
                let key = tag.title.lowercased()
                if seenTags.contains(key) {
                    if let i = moments.firstIndex(where: { $0.name.lowercased() == key }) {
                        moments[i].includedGoals.insert(goal.id)
                    }
                    continue
                }
                seenTags.insert(key)
                let conditions = Self.conditions(
                    times: tag.timeOfDayPreferencesTyped ?? [],
                    weather: tag.weatherConditionsTyped ?? [],
                    places: tag.locationTypesTyped ?? []
                )
                guard !conditions.isEmpty else { continue }
                moments.append(Moment(name: tag.title, conditions: conditions, includedGoals: [goal.id]))
            }

            // Per-goal triggers → a moment for that goal.
            var goalConditions = Self.conditions(
                times: goal.preferredTimesOfDay.compactMap(TimeOfDay.init(rawValue:)),
                weather: goal.weatherEnabled ? (goal.weatherConditionsTyped ?? []) : [],
                places: []
            )
            if goal.locationEnabled { goalConditions.append(.place(.home)) }
            if goal.weatherEnabled || goal.locationEnabled, !goalConditions.isEmpty {
                moments.append(Moment(name: "\(goal.title) moment", conditions: goalConditions, includedGoals: [goal.id]))
            }
        }

        if moments.isEmpty { moments = Self.starterMoments() }
    }

    static func conditions(times: [TimeOfDay], weather: [WeatherCondition], places: [LocationType]) -> [MomentCondition] {
        var result: [MomentCondition] = []
        // Several times of day → one window spanning them (moments AND their conditions).
        let windows = times.map(window(for:))
        if let start = windows.map(\.0).min(), let end = windows.map(\.1).max() {
            result.append(.timeWindow(start: start, end: end, days: []))
        }
        if let w = weather.first {
            switch w {
            case .clear: result.append(.weather(.sun))
            case .partlyCloudy, .cloudy, .foggy: result.append(.weather(.dry))
            case .rainy, .snowy, .stormy: result.append(.weather(.rain))
            }
        }
        if let p = places.first(where: { $0 != .anywhere }) {
            switch p {
            case .home: result.append(.place(.home))
            case .office: result.append(.place(.work))
            case .gym: result.append(.place(.gym))
            case .outdoor, .commute: result.append(.place(.out))
            case .anywhere: break
            }
        }
        return result
    }

    static func window(for t: TimeOfDay) -> (Int, Int) {
        switch t {
        case .morning: (6 * 60, 11 * 60)
        case .midday: (11 * 60, 14 * 60)
        case .afternoon: (14 * 60, 18 * 60)
        case .evening: (18 * 60, 22 * 60)
        case .night: (21 * 60, 24 * 60)
        }
    }

    static func starterMoments() -> [Moment] {
        [
            Moment(name: "Before work", conditions: [.timeWindow(start: 6 * 60 + 30, end: 9 * 60, days: [2, 3, 4, 5, 6])],
                   includedThemes: [.move, .meditate]),
            Moment(name: "You just got home", conditions: [.place(.home), .timeWindow(start: 17 * 60, end: 21 * 60, days: [])],
                   includedThemes: [.chores, .create]),
            Moment(name: "Rainy evening at home", conditions: [.weather(.rain), .place(.home)],
                   includedThemes: [.chores, .learn]),
            Moment(name: "Wind down", conditions: [.beforeBedtime(minutes: 60)],
                   includedThemes: [.side, .meditate]),
        ]
    }
}

// MARK: - Show anyway

/// Goals brought onto Today for the rest of the day despite their limits or moments
/// (for when, say, you're away and a home-only goal would never show).
@MainActor
@Observable
final class ShowAnywayStore {
    static let shared = ShowAnywayStore()
    private static let key = "v2.showAnyway"

    /// Goal ID → the day it was shown on.
    private(set) var days: [String: String]

    private init() {
        days = (UserDefaults.v2.dictionary(forKey: Self.key) as? [String: String]) ?? [:]
    }

    func isOn(_ goalID: UUID, now: Date = .now) -> Bool {
        days[goalID.uuidString] == CompletionIsland.dayKey(now)
    }

    func goals(now: Date = .now) -> Set<UUID> {
        let today = CompletionIsland.dayKey(now)
        return Set(days.filter { $0.value == today }.compactMap { UUID(uuidString: $0.key) })
    }

    func set(_ on: Bool, for goalID: UUID, now: Date = .now) {
        let today = CompletionIsland.dayKey(now)
        var next = days.filter { $0.value == today }   // drop old days
        next[goalID.uuidString] = on ? today : nil
        guard next != days else { return }
        days = next
        UserDefaults.v2.set(days, forKey: Self.key)
    }
}


/// Goals set aside with "Later": out of the top three until the time passes.
@MainActor
@Observable
final class LaterStore {
    static let shared = LaterStore()
    private static let key = "v2.laterUntil"

    private(set) var until: [String: Date]

    private init() {
        until = (UserDefaults.v2.dictionary(forKey: Self.key) as? [String: Date]) ?? [:]
    }

    /// nil once the time has passed.
    func date(for goalID: UUID, now: Date = .now) -> Date? {
        until[goalID.uuidString].flatMap { $0 > now ? $0 : nil }
    }

    func set(_ date: Date?, for goalID: UUID, now: Date = .now) {
        guard date != nil || until[goalID.uuidString] != nil else { return }
        until = until.filter { $0.value > now }
        until[goalID.uuidString] = date
        UserDefaults.v2.set(until, forKey: Self.key)
        // Nudges for it wait too.
        if let date { V2Settings.silence(goalID: goalID, until: date) }
    }

    /// Today only: an hour, three hours, this evening. "Tomorrow" is what Skip today does.
    static func options(now: Date = .now, calendar: Calendar = .current) -> [(title: String, date: Date)] {
        let midnight = calendar.startOfDay(for: now).addingTimeInterval(86_400)
        var result: [(title: String, date: Date)] = [("In an hour", now.addingTimeInterval(3600)),
                                                     ("In 3 hours", now.addingTimeInterval(3 * 3600))]
        if let evening = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: now), evening > now.addingTimeInterval(3600) {
            result.append(("This evening", evening))
        }
        return result.filter { $0.date < midnight }
    }
}

// MARK: - Session moods

enum SessionMood: Int, Codable, CaseIterable, Identifiable {
    case drained, okay, good, strong, flow
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .drained: "Drained"
        case .okay: "Okay"
        case .good: "Good"
        case .strong: "Strong"
        case .flow: "Flow"
        }
    }
    var symbol: String {
        switch self {
        case .drained: "battery.25percent"
        case .okay: "minus.circle"
        case .good: "hand.thumbsup"
        case .strong: "bolt"
        case .flow: "wind"
        }
    }
    var band: MomentMood {
        switch self {
        case .drained: .low
        case .okay, .good: .ok
        case .strong, .flow: .high
        }
    }
}

@MainActor
@Observable
final class MoodStore {
    static let shared = MoodStore()
    private static let file = "moods.json"
    struct Entry: Codable { var goalID: UUID; var at: Date; var mood: SessionMood }

    private(set) var entries: [Entry] = V2File.load([Entry].self, from: MoodStore.file) ?? []

    func record(_ mood: SessionMood, goalID: UUID, at: Date = .now) {
        entries.append(Entry(goalID: goalID, at: at, mood: mood))
        if entries.count > 2000 { entries.removeFirst(entries.count - 2000) }
        V2File.save(entries, to: Self.file)
    }

    /// Latest mood today, for the mood condition.
    var todaysBand: MomentMood? {
        entries.last(where: { Calendar.current.isDateInToday($0.at) })?.mood.band
    }
}

// MARK: - Notification ledger

/// Thread-safe enough for its use: written from the scheduler, read in Me / review.
final class NudgeLedger: @unchecked Sendable {
    static let shared = NudgeLedger()
    private static let file = "nudges.json"
    private let lock = NSLock()
    private var records: [NudgeRecord]

    private init() {
        records = V2File.load([NudgeRecord].self, from: Self.file) ?? []
    }

    var all: [NudgeRecord] { lock.withLock { records } }

    func append(_ r: NudgeRecord) {
        lock.withLock {
            records.append(r)
            let cutoff = Date().addingTimeInterval(-30 * 86_400)
            records.removeAll { $0.sentAt < cutoff }
            V2File.save(records, to: Self.file)
        }
    }

    /// Marks the most recent unanswered nudge for a goal.
    func resolve(goalID: UUID?, outcome: NudgeOutcome) {
        lock.withLock {
            guard let i = records.lastIndex(where: { $0.goalID == goalID && $0.outcome == nil }) else { return }
            records[i].outcome = outcome
            V2File.save(records, to: Self.file)
        }
    }

    /// Anything still unanswered after 3 h counts as ignored.
    func expireStale(now: Date = .now) {
        lock.withLock {
            var changed = false
            for i in records.indices where records[i].outcome == nil && now.timeIntervalSince(records[i].sentAt) > 3 * 3600 {
                records[i].outcome = .ignored
                changed = true
            }
            if changed { V2File.save(records, to: Self.file) }
        }
    }
}

// MARK: - Settings

enum V2Settings {
    static var budget: NotificationBudget {
        get { NotificationBudget(rawValue: UserDefaults.v2.integer(forKey: V2Keys.budget)) ?? .standard }
        set { UserDefaults.v2.set(newValue.rawValue, forKey: V2Keys.budget) }
    }

    static var recapMode: RecapMode {
        get { RecapMode(rawValue: UserDefaults.v2.string(forKey: V2Keys.recapMode) ?? "") ?? .fullScreenWhenPlanChanges }
        set { UserDefaults.v2.set(newValue.rawValue, forKey: V2Keys.recapMode) }
    }

    static var isEnabled: Bool { UserDefaults.standard.object(forKey: V2Keys.useV2) as? Bool ?? true }

    static func silence(goalID: UUID, until: Date) {
        var map = (UserDefaults.v2.dictionary(forKey: V2Keys.silenced) as? [String: Date]) ?? [:]
        map[goalID.uuidString] = until
        UserDefaults.v2.set(map, forKey: V2Keys.silenced)
    }

    static func silencedUntil(goalID: UUID) -> Date? {
        (UserDefaults.v2.dictionary(forKey: V2Keys.silenced) as? [String: Date])?[goalID.uuidString]
    }
}
