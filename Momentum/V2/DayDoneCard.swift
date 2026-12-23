//
//  DayDoneCard.swift
//  Momentum
//
//  Today, once everything planned is done: a quiet "that's today" with what the day added up
//  to. Takes the place of the main card; the Done list stays below it.
//

import SwiftUI
import StoreKit
import MomentumKit

/// What today added up to. Worked out once per Today render from the done sessions and
/// their goals' history.
struct DayDoneStats: Equatable {
    struct Slice: Equatable, Identifiable {
        let id: UUID
        let title: String
        let minutes: Int
        let theme: GlowTheme
    }

    /// Timed minutes today, across every goal.
    var minutes: Int
    /// Goals done today, timed or ticked.
    var goalsDone: Int
    /// Today's timed goals, most minutes first.
    var slices: [Slice]
    /// This week, first day first: whether anything was done that day.
    var week: [Bool]
    /// Where today sits in `week`.
    var todayIndex: Int
    /// The week's day letters, in the same order.
    var weekLetters: [String]
    /// Days in a row with something done, today included.
    var streak: Int

    init(minutes: Int, goalsDone: Int, slices: [Slice], week: [Bool], todayIndex: Int,
         weekLetters: [String], streak: Int) {
        self.minutes = minutes
        self.goalsDone = goalsDone
        self.slices = slices
        self.week = week
        self.todayIndex = todayIndex
        self.weekLetters = weekLetters
        self.streak = streak
    }

    init(done: [GoalSession], all: [GoalSession], now: Date) {
        var calendar = Calendar.current
        let start = UserDefaults.standard.integer(forKey: "weekStartDay")
        if (1...7).contains(start) { calendar.firstWeekday = start }

        slices = done.compactMap { session in
            guard session.targetUnit.isTimeBased else { return nil }
            let m = Int(session.v2Elapsed(now: now) / 60)
            guard m > 0 else { return nil }
            return Slice(id: session.id, title: session.goal?.title ?? session.title, minutes: m, theme: session.glowTheme)
        }
        .sorted { $0.minutes > $1.minutes }
        minutes = slices.reduce(0) { $0 + $1.minutes }
        goalsDone = done.count

        // Every day any goal had something logged, from all of today's goals' history.
        var active = Set<Date>()
        for goal in uniqueGoals(all) {
            for s in goal.goalSessions ?? [] {
                guard let day = s.day?.startDate else { continue }
                if s.markedComplete || s.v2Elapsed(now: now) >= 60 || s.currentValue > 0 || V2Tick.count(in: s) > 0 {
                    active.insert(calendar.startOfDay(for: day))
                }
            }
        }
        let today = calendar.startOfDay(for: now)
        if !done.isEmpty { active.insert(today) }

        let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? today
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
        week = days.map { active.contains(calendar.startOfDay(for: $0)) }
        todayIndex = days.firstIndex { calendar.isDate($0, inSameDayAs: now) } ?? 0
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        weekLetters = days.map { symbols[calendar.component(.weekday, from: $0) - 1] }

        var run = 0
        var day = today
        while active.contains(day), run < 366 {
            run += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        streak = run
    }
}

/// Something worth doing once today's done, because it puts you ahead.
struct HeadStart: Identifiable {
    let session: GoalSession
    let reason: String
    let isTick: Bool
    var id: UUID { session.id }

    /// Weekly-minutes goals with room left (minutes today count for the week), least full
    /// first; then ticking-over goals that were waiting for time. Skipped, paused and
    /// per-day or per-session goals don't gain from more today, so they're left out.
    static func pick(_ snap: TodaySnapshot, limit: Int = 3) -> [HeadStart] {
        var weekly: [(HeadStart, Double)] = []
        for session in snap.done {
            guard let s = snap.status[session.id], !s.isTick, s.hasPace, s.fraction < 1 else { continue }
            switch s.kind {
            case .minutesPerWeek?, nil: break      // nil: older goals, judged by the week's minutes
            default: continue
            }
            weekly.append((HeadStart(session: session, reason: s.line, isTick: false), s.fraction))
        }
        let ahead = weekly.sorted { $0.1 < $1.1 }.map(\.0)
        let waiting = snap.heldBack.map { session in
            HeadStart(session: session, reason: "Ticking over · now's a good time",
                      isTick: snap.status[session.id]?.isTick == true)
        }
        return Array((ahead + waiting).prefix(limit))
    }
}

private func uniqueGoals(_ sessions: [GoalSession]) -> [Goal] {
    var seen = Set<ObjectIdentifier>()
    return sessions.compactMap(\.goal).filter { seen.insert(ObjectIdentifier($0)).inserted }
}

struct DayDoneCard: View {
    let stats: DayDoneStats
    var headStarts: [HeadStart] = []
    /// "Tomorrow: Reading 07:30 · Run 18:00".
    var tomorrow: String?
    var isRunning: (UUID) -> Bool = { _ in false }
    var onPlay: (GoalSession) -> Void = { _ in }
    var onOpen: (GoalSession) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            if !stats.slices.isEmpty { split }
            HStack(spacing: 10) {
                tile(value: "\(stats.goalsDone)", label: stats.goalsDone == 1 ? "goal done" : "goals done")
                tile(value: "\(stats.streak)", label: stats.streak == 1 ? "day in a row" : "days in a row")
            }
            weekStrip
            if let tomorrow {
                Label(tomorrow, systemImage: "sunrise")
                    .font(Glow.body(13, weight: .semibold))
                    .foregroundStyle(Glow.ink)
                    .lineLimit(2)
            }
            if headStarts.isEmpty {
                Text("Anything more is a bonus. Start any goal below to keep going.")
                    .font(Glow.body(12.5))
                    .foregroundStyle(Glow.inkSoft)
            } else {
                headStartList
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard(radius: 24)
        .onAppear { appeared = true }
        // A finished day is a good moment to ask for a rating (RatingPrompt decides how often).
        // After the celebration has landed, and only if the card is still on screen.
        .task {
            guard RatingPrompt.dayDone() else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, scenePhase == .active else { return }
            RatingPrompt.markAsked()
            requestReview()
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                Circle().fill(ringGradient)
                Image(systemName: "checkmark")
                    .font(.system(size: 22, weight: .black))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                    .symbolEffect(.bounce, value: appeared)
            }
            .frame(width: 52, height: 52)
            .scaleEffect(appeared || reduceMotion ? 1 : 0.6)
            .animation(.spring(response: 0.5, dampingFraction: 0.6), value: appeared)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("That's today done")
                    .font(Glow.heading(22))
                    .foregroundStyle(Glow.ink)
                Text(subtitle)
                    .font(Glow.body(13.5))
                    .foregroundStyle(Glow.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        guard stats.minutes > 0 else { return "Every goal for today is ticked off." }
        let goals = stats.slices.count == 1 ? "1 goal" : "\(stats.slices.count) goals"
        return "\(EditorFormat.minutes(stats.minutes)) across \(goals)"
    }

    /// The colours of the goals done today, round the tick.
    private var ringGradient: AngularGradient {
        var colors = stats.slices.map { $0.theme.stops[0] }
        if colors.isEmpty { colors = GlowTheme.allCases.prefix(3).map { $0.stops[0] } }
        if colors.count == 1 { colors = stats.slices[0].theme.stops }
        return AngularGradient(colors: colors + [colors[0]], center: .center)
    }

    // MARK: Minutes by goal

    private var split: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                let gap: CGFloat = 3
                let total = CGFloat(max(stats.minutes, 1))
                let width = geo.size.width - gap * CGFloat(stats.slices.count - 1)
                HStack(spacing: gap) {
                    ForEach(stats.slices) { slice in
                        Capsule()
                            .fill(slice.theme.gradient)
                            .frame(width: max(8, width * CGFloat(slice.minutes) / total * (appeared || reduceMotion ? 1 : 0)))
                    }
                }
                .animation(.spring(response: 0.7, dampingFraction: 0.85).delay(0.1), value: appeared)
            }
            .frame(height: 12)

            // Up to three, then "and N more".
            let shown = stats.slices.prefix(3)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(shown) { slice in
                    HStack(spacing: 8) {
                        Circle().fill(slice.theme.gradient).frame(width: 8, height: 8)
                        Text(slice.title).font(Glow.body(13)).foregroundStyle(Glow.ink).lineLimit(1)
                        Spacer()
                        Text(EditorFormat.minutes(slice.minutes))
                            .font(Glow.body(13, weight: .bold)).foregroundStyle(Glow.inkSoft)
                            .monospacedDigit()
                    }
                }
                if stats.slices.count > 3 {
                    let rest = stats.slices.dropFirst(3)
                    Text("and \(rest.count) more · \(EditorFormat.minutes(rest.reduce(0) { $0 + $1.minutes }))")
                        .font(Glow.body(12)).foregroundStyle(Glow.inkDim)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Tiles

    private func tile(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(Glow.heading(24)).foregroundStyle(Glow.ink).monospacedDigit()
            Text(label).font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Glow.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: This week

    private var weekStrip: some View {
        HStack(spacing: 0) {
            ForEach(stats.week.indices, id: \.self) { i in
                let isToday = i == stats.todayIndex
                let isFuture = i > stats.todayIndex
                VStack(spacing: 6) {
                    ZStack {
                        if stats.week[i] {
                            Circle().fill(dayFill)
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .black))
                                .foregroundStyle(.white)
                        } else {
                            Circle().strokeBorder(Glow.inkDim, style: StrokeStyle(lineWidth: 1.5, dash: isFuture ? [2, 3] : []))
                        }
                    }
                    .frame(width: 26, height: 26)
                    Text(stats.weekLetters[i])
                        .font(Glow.body(11, weight: isToday ? .heavy : .semibold))
                        .foregroundStyle(isToday ? Glow.ink : Glow.inkDim)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week: \(stats.week.prefix(stats.todayIndex + 1).filter { $0 }.count) of \(stats.todayIndex + 1) days so far")
    }

    // MARK: Head start

    private var headStartList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider().padding(.bottom, 4)
            VStack(alignment: .leading, spacing: 2) {
                Text("Get a head start").font(Glow.heading(16)).foregroundStyle(Glow.ink)
                Text("Anything more is a bonus, and these put you ahead.")
                    .font(Glow.body(12.5)).foregroundStyle(Glow.inkSoft)
            }
            ForEach(headStarts) { item in
                let theme = item.session.glowTheme
                HStack(spacing: 12) {
                    GlowGlyphTile(symbol: item.session.goal?.glowSymbol ?? "circle", theme: theme, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.session.goal?.title ?? item.session.title)
                            .font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.ink).lineLimit(1)
                        Text(item.reason)
                            .font(Glow.body(12)).foregroundStyle(Glow.inkSoft).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    GlowPlayButton(theme: theme, style: .gradient, size: 38, isRunning: isRunning(item.session.id),
                                   isTick: item.isTick) { onPlay(item.session) }
                }
                .contentShape(Rectangle())
                .onTapGesture { onOpen(item.session) }
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: "Open") { onOpen(item.session) }
            }
        }
    }

    private var dayFill: AnyShapeStyle {
        if let theme = stats.slices.first?.theme { return AnyShapeStyle(theme.gradient) }
        return AnyShapeStyle(Glow.ink)
    }
}
