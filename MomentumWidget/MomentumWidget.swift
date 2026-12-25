//
//  MomentumWidget.swift
//  MomentumWidget
//
//  Created by Mo Moosa on 01/02/2026.
//

import WidgetKit
import SwiftUI
import SwiftData
import MomentumKit
import AppIntents

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SimpleEntry {
        SimpleEntry(date: Date(), recommendations: [], configuration: ConfigurationAppIntent())
    }

    func snapshot(for configuration: ConfigurationAppIntent, in context: Context) async -> SimpleEntry {
        let recs = await snapshotRecommendations()
        return SimpleEntry(date: Date(), recommendations: recs, configuration: configuration)
    }

    @MainActor
    private func snapshotRecommendations() -> [WidgetItem] {
        guard let context = makeContext() else { return [] }
        return recommendations(for: Date(), context: context, timer: readActiveTimer())
    }

    func timeline(for configuration: ConfigurationAppIntent, in context: Context) async -> Timeline<SimpleEntry> {
        await buildTimeline(configuration: configuration)
    }

    // MARK: - Timeline construction

    /// A day-spanning, midnight-crossing timeline. Recommendations are derived from
    /// the durable goal definitions for each entry's date, so the widget stays
    /// accurate as the day progresses and rolls over — even on days the app itself
    /// never ran — without needing a server push.
    @MainActor
    private func buildTimeline(configuration: ConfigurationAppIntent) -> Timeline<SimpleEntry> {
        let calendar = Calendar.current
        let now = Date()
        let startOfTomorrow = calendar.startOfDay(
            for: calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
        )

        guard let context = makeContext() else {
            return Timeline(entries: [SimpleEntry(date: now, recommendations: [], configuration: configuration)],
                            policy: .after(Self.nextMorningRefresh(after: now, calendar: calendar)))
        }

        let timer = readActiveTimer()

        // Timer active: refresh quickly so the live count stays fresh.
        if timer != nil {
            let recs = recommendations(for: now, context: context, timer: timer)
            let entries: [SimpleEntry] = stride(from: 0, through: 3, by: 1).compactMap { minute in
                calendar.date(byAdding: .minute, value: minute, to: now).map {
                    SimpleEntry(date: $0, recommendations: recs, configuration: configuration)
                }
            }
            return Timeline(entries: entries, policy: .atEnd)
        }

        // Idle: an entry now, one at each remaining time-of-day boundary today, one just
        // after midnight showing tomorrow's plan, and one at tomorrow morning. Each entry
        // recomputes for its own date, so the day rolls over correctly even without a
        // live reload.
        let morning = Self.nextMorningRefresh(after: now, calendar: calendar)
        var dates: [Date] = [now]
        for hour in [10, 14, 17, 21] {
            if let boundary = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now),
               boundary > now, boundary < startOfTomorrow {
                dates.append(boundary)
            }
        }
        // A deadline changes colour for its last half hour, and goes once it's over.
        if let deadline = WidgetTodaySnapshot.load()?.items.lazy.compactMap(\.finishBy).first {
            dates += [deadline.addingTimeInterval(-FinishBy.urgentWindow), deadline].filter { $0 > now && $0 < startOfTomorrow }
        }
        dates.append(startOfTomorrow.addingTimeInterval(30))
        dates.append(morning)
        dates = Array(Set(dates)).sorted()

        let entries = dates.map { date in
            SimpleEntry(date: date,
                        recommendations: recommendations(for: date, context: context, timer: nil),
                        configuration: configuration)
        }
        // Guarantee a refresh every morning (and so, daily): picks up overnight plan
        // regeneration, newly materialised sessions, and progress.
        return Timeline(entries: entries, policy: .after(morning))
    }

    /// The next ~6 AM local time strictly after `now` — the widget's daily morning refresh.
    static func nextMorningRefresh(after now: Date, calendar: Calendar, hour: Int = 6) -> Date {
        if let today = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now), today > now {
            return today
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    // MARK: - Shared store

    private var appGroupIdentifier: String { "group.com.moosa.momentum.ios" }

    /// Held for the life of the extension: a `ModelContext` doesn't keep its container
    /// alive, so a container local to `makeContext()` was freed on return and the next
    /// fetch trapped inside SwiftData — the widget crashed and never rendered.
    @MainActor private static var sharedContainer: ModelContainer?

    @MainActor
    private func makeContext() -> ModelContext? {
        if let container = Self.sharedContainer {
            let context = ModelContext(container)
            context.autosaveEnabled = false
            return context
        }
        let schema = Schema([
            Goal.self, GoalTag.self, GoalSession.self, Day.self,
            HistoricalSession.self, ChecklistItemSession.self, IntervalListSession.self,
        ])
        guard let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) else {
            print("❌ Widget: Failed to get App Group container URL for \(appGroupIdentifier)")
            return nil
        }
        let storeURL = containerURL.appendingPathComponent("default.store")
        // Only the app syncs with iCloud: a second syncing store on the same file risks
        // conflicting history (and the widget only reads).
        let modelConfiguration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
        guard let container = try? ModelContainer(for: schema, configurations: [modelConfiguration]) else {
            print("❌ Widget: Failed to create model container")
            return nil
        }
        Self.sharedContainer = container
        let context = ModelContext(container)
        context.autosaveEnabled = false  // The widget is read-only; never persist changes.
        return context
    }

    private struct ActiveTimerInfo {
        let sessionID: String
        let startDate: Double
        let elapsed: Double
        var isPaused = false
    }

    /// The running or paused session, as the app and the intents leave it.
    private func readActiveTimer() -> ActiveTimerInfo? {
        guard let store = SessionTimerStore(defaults: UserDefaults(suiteName: appGroupIdentifier)),
              let id = store.currentSessionID, !id.isEmpty else { return nil }
        return ActiveTimerInfo(
            sessionID: id,
            startDate: store.isPaused ? 0 : (store.startedAt?.timeIntervalSince1970 ?? 0),
            elapsed: store.elapsed,
            isPaused: store.isPaused
        )
    }

    // MARK: - Recommendations

    /// Today mirrors the app's v2 list (order, theme, today line) from the snapshot the
    /// app publishes; other days — and today before the app has run — are derived from
    /// the durable goals and the weekly plan, so the widget is never empty for lack of
    /// a snapshot. Either way each row is enriched with its live session when one exists.
    @MainActor
    private func recommendations(for date: Date, context: ModelContext, timer: ActiveTimerInfo?) -> [WidgetItem] {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: date)
        let dayID = date.yearMonthDayID(with: calendar)

        let activeGoals = ((try? context.fetch(FetchDescriptor<Goal>())) ?? []).filter { $0.status == .active }
        let goalsByID = Dictionary(activeGoals.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { a, _ in a })

        // Materialised session rows for this date, if the app has created them.
        var sessionByGoal: [UUID: GoalSession] = [:]
        if let day = try? context.fetch(FetchDescriptor<Day>(predicate: #Predicate { $0.id == dayID })).first {
            let did = day.id
            let sessions = (try? context.fetch(FetchDescriptor<GoalSession>(predicate: #Predicate { $0.day?.id == did }))) ?? []
            for session in sessions {
                if let gid = session.goal?.id { sessionByGoal[gid] = session }
            }
        }

        let snapshot = WidgetTodaySnapshot.load()
        if let snapshot, snapshot.dayID == dayID {
            return snapshot.items.prefix(10).compactMap { item in
                guard let goal = goalsByID[item.goalID] else { return nil }
                let session = sessionByGoal[goal.id]
                if session?.status == .skipped { return nil }
                var made = makeItem(goal: goal, session: session, dayID: dayID, timer: timer,
                                    theme: GlowTheme(rawValue: item.theme) ?? .side, symbol: item.symbol,
                                    line: item.line, fraction: item.fraction, isTick: item.isTick, isBehind: item.isBehind)
                if let deadline = item.finishBy, deadline > date, !made.isTimerActive {
                    made.finishBy = deadline
                    made.isUrgent = FinishBy.isUrgent(deadline, at: date)
                    made.isBehind = false
                    // Starting through the app stops the "last safe start" alert.
                    made.opensApp = true
                    made.startURL = URL(string: "momentum://start/\(item.goalID)")
                }
                return made
            }
        }

        // Membership and order come from the weekly plan's slice for this weekday.
        let plan = loadOrBuildPlan(goals: activeGoals, on: date)
        var result: [WidgetItem] = []
        for slot in plan.slots(forWeekday: weekday) {
            guard let goal = goalsByID[slot.goalID] else { continue }
            let session = sessionByGoal[goal.id]
            if let session, session.status == .skipped || session.hasMetDailyTarget { continue }
            let style = snapshot?.styles[goal.id.uuidString]
            let theme = style.flatMap { GlowTheme(rawValue: $0.theme) }
                ?? GlowTheme.infer(tagTitle: goal.primaryTag?.title, themeID: goal.primaryTag?.themeID ?? goal.themeID, goalTitle: goal.title)
            let target = slot.targetValue ?? goal.unifiedTarget(for: weekday)
            let line = session?.formattedTime ?? placeholderLine(goal: goal, target: target)
            result.append(makeItem(goal: goal, session: session, dayID: dayID, timer: timer,
                                   theme: theme, symbol: style?.symbol ?? goal.iconName ?? theme.symbol,
                                   line: line, fraction: session?.progress ?? 0, isTick: false, isBehind: false))
            if result.count >= 10 { break }
        }
        return result
    }

    /// The stored weekly plan for the week containing `date`, or a freshly generated one
    /// when the app hasn't written it yet. Never writes — the widget stays read-only.
    @MainActor
    private func loadOrBuildPlan(goals: [Goal], on date: Date) -> WeeklyPlan {
        let store = WeeklyPlanStore()
        let weekStart = WeeklyPlanner.weekStart(for: date)
        if let stored = store.load(), Calendar.current.isDate(stored.weekStart, inSameDayAs: weekStart) {
            return stored
        }
        return WeeklyPlanner().generate(forWeekContaining: date, goals: goals, existing: store.load())
    }

    @MainActor
    private func makeItem(goal: Goal, session: GoalSession?, dayID: String, timer: ActiveTimerInfo?,
                          theme: GlowTheme, symbol: String, line: String, fraction: Double,
                          isTick: Bool, isBehind: Bool) -> WidgetItem {
        let readOnlyHealth = goal.healthKitSyncEnabled && goal.healthKitMetric != nil
            && !(goal.healthKitMetric?.supportsWrite ?? true)
        var timerStart: Date? = nil
        var elapsed = session?.elapsedTime ?? 0
        let isCurrent = session != nil && timer?.sessionID == session?.id.uuidString
        let isPaused = isCurrent && timer?.isPaused == true
        let isActive = isCurrent && !isPaused
        if isActive, let start = timer?.startDate, start > 0 {
            timerStart = Date(timeIntervalSince1970: start)
            if let base = timer?.elapsed { elapsed = base }
        }
        if isPaused, let base = timer?.elapsed { elapsed = base }
        var item = WidgetItem(
            id: session?.id ?? goal.id, dayID: dayID, title: session?.title ?? goal.title,
            theme: theme, symbol: symbol, line: line, fraction: fraction, isTick: isTick, isBehind: isBehind,
            isTimerActive: isActive, timerStartDate: timerStart, elapsedTime: elapsed,
            // Ticks, read-only Health goals and goals without a session yet open the app.
            opensApp: session == nil || isTick || readOnlyHealth
        )
        item.isPaused = isPaused
        // No session yet: play asks the app to start the goal (it makes today's session),
        // rather than opening a goal link that has no session to match.
        if session == nil, !isTick, !readOnlyHealth {
            item.startURL = URL(string: "momentum://start/\(goal.id.uuidString)")
        }
        return item
    }

    @MainActor
    private func placeholderLine(goal: Goal, target: Double) -> String {
        switch goal.targetUnit {
        case .seconds, .screenTime:
            return TimeInterval(0).formattedProgress(target: target)
        case .steps:
            return "0 of \(Int(target).formatted()) steps"
        case .kilocalories:
            return "0 of \(Int(target)) kcal"
        }
    }
}

// MARK: - Model

struct WidgetItem: Identifiable {
    /// The session's ID, or the goal's when the app hasn't created today's session.
    let id: UUID
    let dayID: String
    let title: String
    let theme: GlowTheme
    let symbol: String
    let line: String
    let fraction: Double
    let isTick: Bool
    var isBehind: Bool
    let isTimerActive: Bool
    let timerStartDate: Date?
    let elapsedTime: TimeInterval
    var opensApp: Bool
    /// The user's deadline, while it's still ahead.
    var finishBy: Date?
    var isUrgent = false
    var startURL: URL?
    /// Started, then paused: play resumes, and stop sits beside it.
    var isPaused = false
    var isCurrent: Bool { isTimerActive || isPaused }

    var url: URL { URL(string: "momentum://goal/\(id.uuidString)")! }
}

struct SimpleEntry: TimelineEntry {
    let date: Date
    let recommendations: [WidgetItem]
    let configuration: ConfigurationAppIntent

    /// Goals already done today, from the app's snapshot (0 on other days).
    var doneCount: Int {
        guard let snapshot = WidgetTodaySnapshot.load(),
              snapshot.dayID == date.yearMonthDayID(with: .current) else { return 0 }
        return snapshot.doneCount
    }
}

// MARK: - Views

struct MomentumWidgetEntryView: View {
    @Environment(\.widgetFamily) var widgetFamily
    var entry: Provider.Entry

    var body: some View {
        Group {
            switch widgetFamily {
            case .systemMedium: MediumWidgetView(entry: entry)
            case .systemLarge, .systemExtraLarge: LargeWidgetView(entry: entry)
            default: SmallWidgetView(entry: entry)
            }
        }
        .containerBackground(for: .widget) {
            // Small is just coloured text; the bigger sizes keep the sky and gradient cards.
            if widgetFamily == .systemSmall { Color.clear } else { WidgetSky(date: entry.date) }
        }
    }
}

/// Today's sky behind the list — the same part-of-day tint as the app's Today.
struct WidgetSky: View {
    let date: Date

    var body: some View {
        let colors: [Color] = switch Calendar.current.component(.hour, from: date) {
        case 5..<9: [Color.glow(0xFFD9C2, 0x3A2A26), Color.glow(0xFCE8DA, 0x241D1C)]
        case 9..<17: [Color.glow(0xCFE3FA, 0x1E2B3A), Color.glow(0xE6EFFA, 0x181D24)]
        case 17..<20: [Color.glow(0xFFC7A8, 0x3A2724), Color.glow(0xF6D8E4, 0x261D22)]
        default: [Color.glow(0xC9C6EE, 0x25233D), Color.glow(0xE2E0F5, 0x1A1A26)]
        }
        LinearGradient(colors: colors + [Glow.paper], startPoint: .top, endPoint: .bottom)
    }
}

/// The solid (hero) or gradient (row) play button, with the progress ring on rows.
struct WidgetPlayButton: View {
    enum Style { case solid, gradient }
    @Environment(\.widgetRenderingMode) private var renderingMode
    let item: WidgetItem
    var style: Style = .solid
    var size: CGFloat = 36

    private var symbol: String {
        item.isTick ? "checkmark" : (item.isTimerActive ? "pause.fill" : "play.fill")   // paused: play resumes
    }

    private var face: some View {
        ZStack {
            switch style {
            case .solid:
                Circle().fill(item.theme.ink)
            case .gradient:
                // Clear and tinted Home Screens keep only opacity: a solid disc would hide the glyph.
                Circle().fill(item.theme.gradient).opacity(renderingMode == .fullColor ? 1 : 0.2).padding(size * 0.06)
                if item.fraction > 0 {
                    let inset = 2 + size * 0.1
                    Circle().stroke(item.theme.ink.opacity(0.14), lineWidth: 2.5).padding(inset)
                    Circle().trim(from: 0, to: min(item.fraction, 1))
                        .stroke(item.theme.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(inset)
                }
            }
            Image(systemName: symbol)
                .font(.system(size: size * (style == .gradient && item.fraction > 0 ? 0.3 : 0.36), weight: .black))
                .foregroundStyle(style == .solid ? Color.white : item.theme.ink)
                .offset(x: item.isTimerActive || item.isTick ? 0 : size * 0.04)
        }
        .frame(width: size, height: size)
    }

    var body: some View {
        if item.isCurrent {
            // Pauses and resumes; the stop button beside it ends the run.
            Button(intent: PauseResumeTimerIntent(sessionID: item.id.uuidString, dayID: item.dayID)) { face }
                .buttonStyle(.plain)
                .accessibilityLabel(item.isPaused ? "Resume \(item.title)" : "Pause \(item.title)")
        } else if item.opensApp {
            Link(destination: item.startURL ?? item.url) { face }
        } else {
            Button(intent: ToggleTimerIntent(sessionID: item.id.uuidString, dayID: item.dayID)) { face }
                .buttonStyle(.plain)
        }
    }
}

/// Ends the running or paused session; shown beside its pause button.
struct WidgetStopButton: View {
    let item: WidgetItem
    var size: CGFloat = 28
    /// On the hero's gradient, or on a plain card.
    var onGradient = true

    var body: some View {
        Button(intent: StopTimerIntent(sessionID: item.id.uuidString, dayID: item.dayID)) {
            Image(systemName: "stop.fill")
                .font(.system(size: size * 0.34, weight: .black))
                .foregroundStyle(item.theme.ink)
                .frame(width: size, height: size)
                .background(onGradient ? Color.white.opacity(0.55) : item.theme.tint, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Stop \(item.title)")
    }
}

/// "12 of 20 min today", or the live count while the timer runs.
struct WidgetLine: View {
    let item: WidgetItem
    var font: Font = Glow.body(11.5, weight: .heavy)
    /// "12 of 20 min" where space is tight.
    var dropToday = false
    /// Red that reads on what's behind it: the gradients stay light in dark mode.
    var onGradient = false

    private var urgent: AnyShapeStyle { AnyShapeStyle(onGradient ? Color(glowHex: 0xB02A1E) : Glow.bad) }

    var body: some View {
        if item.isTimerActive, let start = item.timerStartDate {
            Text(timerInterval: start.addingTimeInterval(-item.elapsedTime)...Date.distantFuture, countsDown: false)
                .font(font).monospacedDigit()
        } else if item.isPaused {
            Text("Paused · \(Duration.seconds(item.elapsedTime).formatted(.time(pattern: item.elapsedTime >= 3600 ? .hourMinuteSecond : .minuteSecond)))")
                .font(font).monospacedDigit().lineLimit(1)
        } else if let deadline = item.finishBy {
            HStack(spacing: 3) {
                Image(systemName: "flag.checkered").imageScale(.small)
                Text("\(deadline, format: .dateTime.hour().minute()) · ")
                    + Text(timerInterval: Date.now...max(deadline, .now), countsDown: true)
            }
                .font(font).monospacedDigit().lineLimit(1)
                .foregroundStyle(item.isUrgent ? urgent : AnyShapeStyle(.foreground))
        } else {
            let line = dropToday && item.line.hasSuffix(" today") ? String(item.line.dropLast(6)) : item.line
            Text(line).font(font).lineLimit(1)
        }
    }
}

struct WidgetCatchUp: View {
    var onGradient = true

    var body: some View {
        Text("CATCH UP")
            .font(Glow.label(8.5))
            .tracking(0.8)
            .padding(.horizontal, 5)
            .padding(.vertical, 2.5)
            .foregroundStyle(onGradient ? Color(glowHex: 0xC0392B) : Glow.onInk)
            .background(onGradient ? Color.white.opacity(0.85) : Glow.bad, in: Capsule())
    }
}

/// The top goal on its theme gradient — Today's hero card in miniature.
struct WidgetHero: View {
    let item: WidgetItem
    var titleSize: CGFloat = 16
    var playSize: CGFloat = 38

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: item.symbol)
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 28, height: 28)
                    .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                Spacer(minLength: 0)
                if item.isBehind { WidgetCatchUp() }
            }
            Text(item.title)
                .font(Glow.heading(titleSize))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 6) {
                WidgetLine(item: item, font: Glow.body(11.5, weight: .heavy), onGradient: true)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if item.isCurrent { WidgetStopButton(item: item, size: playSize * 0.74) }
                WidgetPlayButton(item: item, style: .solid, size: playSize)
            }
        }
        .foregroundStyle(item.theme.ink)
    }
}

/// A "Later" row: glyph tile, title, line, gradient play button with ring.
/// Compact (medium widget) drops the tile to leave room for the title.
struct WidgetRow: View {
    let item: WidgetItem
    var compact = false
    var titleLines = 1
    var outer: Set<WidgetCorner> = []

    var body: some View {
        HStack(spacing: compact ? 6 : 9) {
            if !compact {
                Image(systemName: item.symbol)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(item.theme.accent)
                    .frame(width: 32, height: 32)
                    .background(item.theme.tint, in: RoundedRectangle(cornerRadius: 9.5, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(Glow.heading(compact ? 12.5 : 14))
                    .foregroundStyle(Glow.ink)
                    .lineLimit(titleLines)
                    .minimumScaleFactor(0.85)
                HStack(spacing: 5) {
                    WidgetLine(item: item, font: Glow.body(compact ? 10.5 : 11.5, weight: .bold), dropToday: compact)
                        .foregroundStyle(Glow.inkSoft)
                        .minimumScaleFactor(0.85)
                    if item.isBehind && !compact { WidgetCatchUp(onGradient: false) }
                }
            }
            Spacer(minLength: 2)
            if item.isCurrent && !compact { WidgetStopButton(item: item, size: 28, onGradient: false) }
            WidgetPlayButton(item: item, style: .gradient, size: compact ? (titleLines > 1 ? 30 : 28) : 34)
        }
        .padding(.leading, compact ? 11 : 11)
        .padding(.trailing, compact ? 8 : 11)
        .padding(.vertical, compact ? (titleLines > 1 ? 7 : 3) : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(WidgetCard(fill: Glow.card, radius: 14, outer: outer))
    }
}

struct WidgetAllDone: View {
    let doneCount: Int

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: doneCount > 0 ? "checkmark.circle.fill" : "sun.max.fill")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Glow.accent)
            Text(doneCount > 0 ? "All done for today" : "Nothing planned")
                .font(Glow.heading(14))
                .foregroundStyle(Glow.ink)
            if doneCount > 0 {
                Text("\(doneCount) goal\(doneCount == 1 ? "" : "s") done")
                    .font(Glow.body(11.5))
                    .foregroundStyle(Glow.inkSoft)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: Small — the top three

/// One of Today's top three, its title in the theme gradient.
struct WidgetPill: View {
    let item: WidgetItem

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(Glow.heading(12))
                    .foregroundStyle(item.theme.textGradient)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                WidgetLine(item: item, font: Glow.body(9.5, weight: .bold), dropToday: true)
                    .foregroundStyle(Glow.inkSoft)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 2)
            WidgetPlayButton(item: item, style: .gradient, size: 28)
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SmallWidgetView: View {
    let entry: Provider.Entry

    var body: some View {
        let top = Array(entry.recommendations.prefix(3))
        Group {
            if top.isEmpty {
                WidgetAllDone(doneCount: entry.doneCount)
            } else {
                VStack(spacing: 5) {
                    ForEach(top) { item in
                        Link(destination: item.url) {
                            WidgetPill(item: item)
                        }
                    }
                    // Keep pills the same height when fewer than three are left.
                    ForEach(top.count..<3, id: \.self) { _ in Color.clear }
                }
                .padding(8)
            }
        }
    }
}

// MARK: Medium — the top four: hero + three rows

struct MediumWidgetView: View {
    let entry: Provider.Entry

    var body: some View {
        let items = entry.recommendations
        let rows = Array(items.dropFirst().prefix(3))
        Group {
            if let first = items.first {
                HStack(spacing: 8) {
                    Link(destination: first.url) {
                        WidgetHero(item: first, titleSize: 15, playSize: 34)
                            .padding(12)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .modifier(WidgetCard(fill: first.theme.gradient, radius: 16, outer: items.count > 1 ? .leading : .all))
                    }
                    if items.count > 1 {
                        VStack(spacing: rows.count > 2 ? 5 : 6) {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { index, item in
                                Link(destination: item.url) {
                                    WidgetRow(item: item, compact: true, titleLines: rows.count > 2 ? 1 : 2,
                                              outer: Set.ends(index, of: max(rows.count, 2)).intersection([.topTrailing, .bottomTrailing]))
                                }
                            }
                            if rows.count == 1 { Spacer(minLength: 0).frame(maxHeight: .infinity) }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(9)
            } else {
                WidgetAllDone(doneCount: entry.doneCount)
            }
        }
    }
}

// MARK: Large — the top three, then Later

/// Second and third of the top three: a half-width gradient card.
struct WidgetMiniCard: View {
    let item: WidgetItem
    var outer: Set<WidgetCorner> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: item.symbol)
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                Spacer(minLength: 0)
                if item.isBehind { WidgetCatchUp() }
            }
            Text(item.title)
                .font(Glow.heading(13.5))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 4) {
                WidgetLine(item: item, font: Glow.body(10.5, weight: .heavy), dropToday: true, onGradient: true)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                WidgetPlayButton(item: item, style: .solid, size: 30)
            }
        }
        .foregroundStyle(item.theme.ink)
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(WidgetCard(fill: item.theme.gradient, radius: 16, outer: outer))
    }
}

struct LargeWidgetView: View {
    let entry: Provider.Entry

    var body: some View {
        let items = entry.recommendations
        let pair = Array(items.dropFirst().prefix(2))
        let later = Array(items.dropFirst(3).prefix(2))
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text("TODAY")
                    .font(Glow.label(10.5))
                    .tracking(1.4)
                    .foregroundStyle(Glow.inkSoft)
                Spacer()
                Text(summary(left: items.count, done: entry.doneCount))
                    .font(Glow.body(11.5, weight: .bold))
                    .foregroundStyle(Glow.inkSoft)
            }
            .padding(.horizontal, 4)

            if let first = items.first {
                Link(destination: first.url) {
                    WidgetHero(item: first, titleSize: 17, playSize: 38)
                        .padding(13)
                        .frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: .topLeading)
                        .modifier(WidgetCard(fill: first.theme.gradient, radius: 18, outer: pair.isEmpty && later.isEmpty ? .all : .top))
                }
                if !pair.isEmpty {
                    HStack(spacing: 7) {
                        ForEach(Array(pair.enumerated()), id: \.element.id) { index, item in
                            Link(destination: item.url) {
                                WidgetMiniCard(item: item, outer: !later.isEmpty ? [] : index == 0 ? [.bottomLeading] : [.bottomTrailing])
                            }
                        }
                        if pair.count == 1 { Color.clear.frame(maxWidth: .infinity) }
                    }
                    .frame(minHeight: 96, maxHeight: .infinity)
                }
                if !later.isEmpty {
                    Text("LATER")
                        .font(Glow.label(9.5))
                        .tracking(1.4)
                        .foregroundStyle(Glow.inkSoft)
                        .padding(.horizontal, 4)
                        .padding(.top, 2)
                    ForEach(Array(later.enumerated()), id: \.element.id) { index, item in
                        Link(destination: item.url) {
                            WidgetRow(item: item, compact: true, outer: index == later.count - 1 ? .bottom : [])
                                .frame(height: 42)
                        }
                    }
                }
            } else {
                WidgetAllDone(doneCount: entry.doneCount)
            }
        }
        .padding(12)
    }

    private func summary(left: Int, done: Int) -> String {
        switch (left, done) {
        case (0, _): ""
        case (_, 0): "\(left) to go"
        default: "\(left) to go · \(done) done"
        }
    }
}

struct MomentumWidget: Widget {
    let kind: String = "MomentumWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ConfigurationAppIntent.self, provider: Provider()) { entry in
            // Fixed sizes: the layout fills the widget exactly.
            MomentumWidgetEntryView(entry: entry)
                .dynamicTypeSize(.large)
        }
        .configurationDisplayName("Momentum")
        .description("What's next today, in the order Today shows it.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

// MARK: - Previews

private extension WidgetItem {
    static func sample(_ title: String, _ theme: GlowTheme, line: String, fraction: Double, behind: Bool = false) -> WidgetItem {
        WidgetItem(id: UUID(), dayID: "2026-12-03", title: title, theme: theme, symbol: theme.symbol, line: line,
                   fraction: fraction, isTick: false, isBehind: behind, isTimerActive: false, timerStartDate: nil,
                   elapsedTime: 0, opensApp: false)
    }
    static let samples: [WidgetItem] = [
        .sample("Deep work block", .focus, line: "20 of 90 min today", fraction: 0.22, behind: true),
        .sample("Spanish practice", .learn, line: "0 of 15 min today", fraction: 0),
        .sample("Evening walk", .move, line: "12 of 30 min today", fraction: 0.4),
        .sample("Meditate", .meditate, line: "2 of 5 this week", fraction: 0.4),
        .sample("Guitar", .create, line: "0 of 20 min today", fraction: 0),
    ]
}

#Preview(as: .systemSmall) {
    MomentumWidget()
} timeline: {
    SimpleEntry(date: .now, recommendations: WidgetItem.samples, configuration: ConfigurationAppIntent())
}

#Preview(as: .systemMedium) {
    MomentumWidget()
} timeline: {
    SimpleEntry(date: .now, recommendations: WidgetItem.samples, configuration: ConfigurationAppIntent())
}

#Preview(as: .systemLarge) {
    MomentumWidget()
} timeline: {
    SimpleEntry(date: .now, recommendations: WidgetItem.samples, configuration: ConfigurationAppIntent())
}

// MARK: Card shape

/// A corner of a card that sits against the matching corner of the widget.
enum WidgetCorner: Hashable { case topLeading, topTrailing, bottomLeading, bottomTrailing }

extension Set where Element == WidgetCorner {
    static let top: Self = [.topLeading, .topTrailing]
    static let bottom: Self = [.bottomLeading, .bottomTrailing]
    static let leading: Self = [.topLeading, .bottomLeading]
    static let all: Self = [.topLeading, .topTrailing, .bottomLeading, .bottomTrailing]
}

private extension Set where Element == WidgetCorner {
    /// The widget corners a row touches in a full-width column of `count` rows.
    static func ends(_ index: Int, of count: Int) -> Set<WidgetCorner> {
        var corners: Set<WidgetCorner> = []
        if index == 0 { corners.formUnion([.topLeading, .topTrailing]) }
        if index == count - 1 { corners.formUnion([.bottomLeading, .bottomTrailing]) }
        return corners
    }
}

/// A card whose `outer` corners run parallel to the widget's: iOS works out the radius from
/// the widget's own and the gap between them. The rest keep `radius`.
struct WidgetCard<Fill: ShapeStyle>: ViewModifier {
    let fill: Fill
    let radius: CGFloat
    let outer: Set<WidgetCorner>

    func body(content: Content) -> some View {
        content.background(fill, in: ConcentricRectangle(
            topLeadingCorner: style(.topLeading),
            topTrailingCorner: style(.topTrailing),
            bottomLeadingCorner: style(.bottomLeading),
            bottomTrailingCorner: style(.bottomTrailing)
        ))
    }

    private func style(_ corner: WidgetCorner) -> Edge.Corner.Style {
        outer.contains(corner) ? .concentric(minimum: .fixed(radius)) : .fixed(radius)
    }
}
