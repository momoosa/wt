//
//  StatsV2View.swift
//  Momentum — v2 design
//
//  README §6.8 (portfolio card, range control, Sunday review card, Log)
//  and §6.9 (weekly review with Lower / Keep / Raise per goal).
//

import SwiftUI
import Charts
import MomentumKit

// MARK: - Data

struct DailyTotal: Identifiable {
    var id: Date { day }
    let day: Date
    let minutes: Double
}

enum StatsMath {
    /// Minutes per calendar day across all goals (time-based only).
    static func dailyTotals(goals: [Goal]) -> [Date: Double] {
        let cal = Calendar.current
        var map: [Date: Double] = [:]
        for goal in goals where goal.targetUnit.isTimeBased {
            for s in goal.goalSessions ?? [] {
                guard let d = s.day?.startDate, s.elapsedTime > 0 else { continue }
                map[cal.startOfDay(for: d), default: 0] += s.elapsedTime / 60
            }
        }
        return map
    }

    static func series(_ map: [Date: Double], days: Int, endingOn end: Date = .now) -> [DailyTotal] {
        let cal = Calendar.current
        let last = cal.startOfDay(for: end)
        return (0..<days).reversed().compactMap { back in
            guard let d = cal.date(byAdding: .day, value: -back, to: last) else { return nil }
            return DailyTotal(day: d, minutes: map[d] ?? 0)
        }
    }

    static func minutes(goal: Goal, in week: DateInterval) -> Double {
        (goal.goalSessions ?? [])
            .filter { week.contains($0.day?.startDate ?? .distantPast) }
            .reduce(0) { $0 + $1.elapsedTime } / 60
    }
}

// MARK: - Stats

struct StatsV2View: View {
    let goals: [Goal]
    @State private var range: Range = .week
    @State private var showReview = false

    enum Range: String, CaseIterable {
        case week = "1W", month = "1M", quarter = "3M", year = "1Y"
        var days: Int {
            switch self {
            case .week: 7
            case .month: 30
            case .quarter: 90
            case .year: 365
            }
        }
    }

    var body: some View {
        let totals = StatsMath.dailyTotals(goals: goals)
        let current = StatsMath.series(totals, days: range.days)
        let previousEnd = Calendar.current.date(byAdding: .day, value: -range.days, to: .now) ?? .now
        let previous = StatsMath.series(totals, days: range.days, endingOn: previousEnd)
        let sum = current.reduce(0) { $0 + $1.minutes }
        let prevSum = previous.reduce(0) { $0 + $1.minutes }
        let change = prevSum > 0 ? (sum - prevSum) / prevSum : nil

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Stats").font(Glow.heading(32)).padding(.top, 8)

                VStack(alignment: .leading, spacing: 10) {
                    Text("FOCUSED \(rangeLabel)".uppercased()).font(Glow.label(10.5)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                    Text(Self.hours(sum)).font(.system(size: 40, weight: .heavy)).monospacedDigit()
                    if let change {
                        Text("\(change >= 0 ? "▲" : "▼") \(Int(abs(change) * 100))% vs the period before")
                            .font(Glow.body(13, weight: .bold))
                            .foregroundStyle(change >= 0 ? Glow.good : Glow.bad)
                    }

                    Chart(current) { point in
                        AreaMark(x: .value("Day", point.day), y: .value("Minutes", point.minutes))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(LinearGradient(colors: [Color(glowHex: 0xED7A9C, opacity: 0.35), .clear],
                                                            startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Day", point.day), y: .value("Minutes", point.minutes))
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                            .foregroundStyle(Glow.accent)
                    }
                    .chartYAxis(.hidden)
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                            AxisValueLabel(format: range == .week ? .dateTime.weekday(.abbreviated) : .dateTime.month(.abbreviated).day())
                        }
                    }
                    .frame(height: 170)

                    Picker("Range", selection: $range.animation()) {
                        ForEach(Range.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                .padding(18)
                .glowCard(radius: 22)

                Button { showReview = true } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("SUNDAY REVIEW").font(Glow.label(10)).tracking(1.4).opacity(0.85)
                            Text("How did this week go?").font(Glow.heading(19))
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 15, weight: .black))
                    }
                    .foregroundStyle(.white)
                    .padding(18)
                    .background(Glow.accent, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(.plain)

                GlowSectionLabel(text: "Log").padding(.top, 4)
                VStack(spacing: 8) {
                    ForEach(recentLog, id: \.id) { entry in
                        HStack(spacing: 12) {
                            GlowGlyphTile(symbol: entry.symbol, theme: entry.theme, size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.title).font(Glow.body(14, weight: .bold))
                                Text(entry.start.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                                    .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                            }
                            Spacer()
                            Text("\(Int(entry.minutes)) min").font(Glow.body(13, weight: .heavy)).monospacedDigit()
                        }
                        .padding(12)
                        .glowCard(radius: 14)
                    }
                    if recentLog.isEmpty {
                        Text("Sessions you finish show up here.").font(Glow.body(13)).foregroundStyle(Glow.inkSoft)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 30)
        }
        .background(Glow.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showReview) {
            WeeklyReviewV2View(goals: goals)
        }
    }

    private var rangeLabel: String {
        switch range {
        case .week: "this week"
        case .month: "this month"
        case .quarter: "last 3 months"
        case .year: "this year"
        }
    }

    private struct LogEntry {
        let id: String
        let title: String
        let start: Date
        let minutes: Double
        let theme: GlowTheme
        let symbol: String
    }

    private var recentLog: [LogEntry] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now
        var seen = Set<String>()
        var result: [LogEntry] = []
        for goal in goals {
            for s in goal.goalSessions ?? [] where (s.day?.startDate ?? .distantPast) >= cutoff {
                for h in s.historicalSessions where !seen.contains(h.id) {
                    seen.insert(h.id)
                    result.append(LogEntry(id: h.id, title: goal.title, start: h.startDate, minutes: h.duration / 60,
                                           theme: goal.glowTheme, symbol: goal.glowSymbol))
                }
            }
        }
        return Array(result.sorted { $0.start > $1.start }.prefix(20))
    }

    static func hours(_ minutes: Double) -> String {
        let m = Int(minutes.rounded())
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }
}

// MARK: - Weekly review

struct WeeklyReviewV2View: View {
    let goals: [Goal]
    @Environment(\.dismiss) private var dismiss
    @State private var choices: [UUID: ReviewAdjustment] = [:]

    private var active: [Goal] { goals.filter { $0.status == .active && $0.targetUnit.isTimeBased && $0.unifiedWeeklyTarget > 0 } }

    var body: some View {
        let cal = Calendar.current
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now) ?? DateInterval(start: .now, duration: 604_800)
        let lastWeek = DateInterval(start: thisWeek.start.addingTimeInterval(-604_800), duration: 604_800)
        let total = active.reduce(0) { $0 + StatsMath.minutes(goal: $1, in: thisWeek) }
        let last = active.reduce(0) { $0 + StatsMath.minutes(goal: $1, in: lastWeek) }
        let series = StatsMath.series(StatsMath.dailyTotals(goals: active), days: 7, endingOn: thisWeek.end.addingTimeInterval(-1))
        let delta = Int((total - last).rounded())

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SUNDAY REVIEW · THIS WEEK").font(Glow.label(10)).tracking(1.4).opacity(0.85)
                        Text(total >= last ? "You kept the momentum." : "A lighter week — that's fine.")
                            .font(Glow.heading(26))
                        Text("\(StatsV2View.hours(total)) · \(delta >= 0 ? "+" : "")\(delta)m vs last week")
                            .font(Glow.body(14, weight: .bold)).opacity(0.9)
                        Chart(series) { p in
                            BarMark(x: .value("Day", p.day, unit: .day), y: .value("Min", p.minutes))
                                .foregroundStyle(.white.opacity(0.85))
                                .cornerRadius(4)
                        }
                        .chartYAxis(.hidden)
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .day)) { _ in
                                AxisValueLabel(format: .dateTime.weekday(.narrow)).foregroundStyle(.white)
                            }
                        }
                        .frame(height: 90)
                    }
                    .foregroundStyle(.white)
                    .padding(18)
                    .background(Glow.accent, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                    if let insight = firstInsight {
                        InsightCardV2(insight: insight, compact: true, onAccept: {}, onDismiss: {})
                    }

                    GlowSectionLabel(text: "Next week, per goal")
                    ForEach(active, id: \.id) { goal in
                        let done = Int(StatsMath.minutes(goal: goal, in: thisWeek).rounded())
                        let target = Int((goal.unifiedWeeklyTarget / 60).rounded())
                        let choice = choices[goal.id] ?? .keep
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                GlowGlyphTile(symbol: goal.glowSymbol, theme: goal.glowTheme, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(goal.title).font(Glow.heading(15))
                                    Text("\(done) of \(target) min · next week \(choice.apply(toMinutes: target)) min")
                                        .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                                }
                            }
                            Picker("Next week", selection: Binding(get: { choice }, set: { choices[goal.id] = $0 })) {
                                Text("Lower").tag(ReviewAdjustment.lower)
                                Text("Keep").tag(ReviewAdjustment.keep)
                                Text("Raise").tag(ReviewAdjustment.raise)
                            }
                            .pickerStyle(.segmented)
                        }
                        .padding(14)
                        .glowCard(radius: 16)
                    }
                }
                .padding(18)
            }
            .background(Glow.paper.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { applyChoices(); dismiss() }.fontWeight(.bold)
                }
            }
        }
    }

    private var firstInsight: Insight? {
        for goal in active {
            let weeks = (1...4).reversed().compactMap { back -> Int? in
                guard let ref = Calendar.current.date(byAdding: .weekOfYear, value: -back, to: .now),
                      let wk = Calendar.current.dateInterval(of: .weekOfYear, for: ref) else { return nil }
                return Int(StatsMath.minutes(goal: goal, in: wk))
            }
            if let i = InsightEngine.targetInsight(goalTitle: goal.title, weeklyMinutes: weeks,
                                                   targetMinutes: Int(goal.unifiedWeeklyTarget / 60)) {
                return i
            }
        }
        return nil
    }

    /// Scales the goal's daily targets so the weekly total matches the new value.
    private func applyChoices() {
        for goal in active {
            guard let choice = choices[goal.id], choice != .keep else { continue }
            let oldWeekly = goal.unifiedWeeklyTarget
            guard oldWeekly > 0 else { continue }
            let newWeekly = Double(choice.apply(toMinutes: Int((oldWeekly / 60).rounded())) * 60)
            let factor = newWeekly / oldWeekly
            goal.unifiedDailyTarget *= factor
            goal.perDayTargets = goal.perDayTargets.mapValues { $0 * factor }
        }
    }
}
