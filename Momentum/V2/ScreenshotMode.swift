//
//  ScreenshotMode.swift
//  Momentum — v2 design
//
//  Debug builds only: sample goals for App Store screenshots. While it's on, the app
//  runs on an in-memory database, its own settings folder and its own defaults, all
//  filled with tidy example data, so real goals are never read or changed. Switch it in
//  Me → Debug, then quit and reopen. Launch argument: -screenshotMode.
//

import Foundation
import SwiftData
import SwiftUI
import MomentumKit

enum ScreenshotMode {
    static let key = "debug.screenshotMode"
    static let suite = "com.moosa.momentum.screenshots"

    /// Read once, so the whole run agrees.
    static let isOn: Bool = {
        #if DEBUG
        UserDefaults.standard.bool(forKey: key) || ProcessInfo.processInfo.arguments.contains("-screenshotMode")
        #else
        false
        #endif
    }()

    /// The settings folder V2File uses while it's on.
    static let folderName = "v2-screenshots"

    // MARK: Database

    /// A fresh in-memory database with this week's sample data.
    @MainActor
    static func makeContainer(schema: Schema) -> ModelContainer {
        resetSettings()
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        // swiftlint:disable:next force_try
        let container = try! ModelContainer(for: schema, configurations: [config])
        seed(container.mainContext)
        return container
    }

    /// Starts every run from the same sample settings.
    @MainActor
    private static func resetSettings() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        let dir = V2File.url("x").deletingLastPathComponent()
        try? FileManager.default.removeItem(at: dir)
        UserDefaults.v2.set(true, forKey: V2Keys.onboardingDone)
    }

    struct Sample {
        var title: String
        var theme: GlowTheme
        var target: TargetKind
        var minutes: Int
        /// Minutes logged on each of the last 7 days, oldest first (the last is today).
        var week: [Int]
        /// Hour each entry started.
        var hour: Int
    }

    static let samples: [Sample] = [
        Sample(title: "Read", theme: .learn, target: .minutesPerWeek(150), minutes: 25,
               week: [30, 0, 25, 40, 0, 20, 0], hour: 21),
        Sample(title: "Run", theme: .move, target: .sessionsPerWeek(min: 3, stretch: 4), minutes: 30,
               week: [32, 0, 0, 28, 0, 0, 0], hour: 7),
        Sample(title: "Meditate", theme: .meditate, target: .daily(minutes: 10), minutes: 10,
               week: [10, 12, 10, 10, 8, 10, 10], hour: 7),
        Sample(title: "Write", theme: .create, target: .minutesPerWeek(120), minutes: 40,
               week: [0, 45, 0, 40, 0, 0, 0], hour: 10),
        Sample(title: "Guitar", theme: .side, target: .minutesPerWeek(90), minutes: 20,
               week: [20, 0, 15, 0, 25, 0, 0], hour: 19),
        Sample(title: "Tidy up", theme: .chores, target: .mostDays(perWeek: 4, minutes: 15), minutes: 15,
               week: [15, 15, 0, 15, 0, 10, 0], hour: 18),
    ]

    @MainActor
    static func seed(_ context: ModelContext, now: Date = .now, calendar: Calendar = .current,
                     saveMoment: @MainActor (Moment) -> Void = { MomentStore.shared.upsert($0) }) {
        let today = calendar.startOfDay(for: now)
        let days: [Day] = (0..<7).map { i in
            let start = calendar.date(byAdding: .day, value: i - 6, to: today) ?? today
            let day = Day(start: start, end: calendar.date(byAdding: .day, value: 1, to: start) ?? start, calendar: calendar)
            context.insert(day)
            return day
        }

        var goals: [String: Goal] = [:]
        for sample in samples {
            let goal = Goal(title: sample.title)
            goal.targetUnit = .seconds
            var draft = GoalDraft()
            draft.title = sample.title
            draft.theme = sample.theme
            draft.minutes = sample.minutes
            draft.apply(sample.target)
            GoalEditorV2Saver.save(draft, to: goal, isNew: true, context: context)
            goals[sample.title] = goal

            for (i, minutes) in sample.week.enumerated() where minutes > 0 {
                let day = days[i]
                // Today's entries end before now.
                let start = calendar.date(bySettingHour: sample.hour, minute: 5, second: 0, of: day.startDate) ?? day.startDate
                let end = start.addingTimeInterval(Double(minutes * 60))
                guard end < now else { continue }
                let entry = HistoricalSession(title: sample.title, start: start, end: end, needsHealthKitRecord: false)
                entry.goalIDs = [goal.id.uuidString]
                context.insert(entry)
                if day.historicalSessions == nil { day.historicalSessions = [] }
                day.historicalSessions?.append(entry)
            }
        }
        try? context.save()

        let id: (String) -> Set<UUID> = { goals[$0].map { [$0.id] } ?? [] }
        let moments = [
            Moment(name: "Home evenings", conditions: [.place(.home), .timeWindow(start: 18 * 60, end: 22 * 60, days: [])],
                   includedGoals: id("Read").union(id("Guitar")), phrase: "you're home in the evening"),
            Moment(name: "Before work", conditions: [.timeWindow(start: 6 * 60 + 30, end: 9 * 60, days: [2, 3, 4, 5, 6])],
                   includedGoals: id("Meditate").union(id("Run")), phrase: "it's early on a workday"),
            Moment(name: "Dry and free", conditions: [.weather(.dry), .freeGap(minMinutes: 45)],
                   includedGoals: id("Run"), phrase: "it's dry and you have time"),
        ]
        for moment in moments { saveMoment(moment) }
    }
}

#if DEBUG
/// Me → Debug: the switch.
struct ScreenshotModeSection: View {
    @AppStorage(ScreenshotMode.key) private var wanted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $wanted) {
                Text("Screenshot mode").font(Glow.body(14, weight: .bold))
            }
            Text(status)
                .font(Glow.body(12))
                .foregroundStyle(Glow.inkSoft)
        }
        .padding(14)
        .glowCard()
    }

    private var status: String {
        let base = "Sample goals for App Store screenshots, on a temporary database. Your goals aren't touched."
        if wanted == ScreenshotMode.isOn { return ScreenshotMode.isOn ? "On. " + base : base }
        return base + " Quit and reopen Momentum to switch."
    }
}
#endif
