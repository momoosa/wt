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
    /// README §18.5 — 1 · The week → 2 · Next week's focus → 3 · Targets.
    @State private var step = 1
    @State private var focusSet: Set<UUID> = []
    @State private var rested: Set<UUID> = []
    @State private var keptTicking: Set<UUID> = []
    @State private var capacity = CapacityModel.shared

    private var active: [Goal] { goals.filter { $0.status == .active && $0.targetUnit.isTimeBased && $0.unifiedWeeklyTarget > 0 } }
    private var allActive: [Goal] { goals.filter { $0.status == .active } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch step {
                    case 1: weekStep
                    case 2: focusStep
                    default: targetsStep
                    }
                }
                .padding(18)
                .padding(.bottom, 90)
            }
            .background(Glow.paper.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { bottomBar }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if step > 1 {
                        Button("Back") { withAnimation(.snappy) { step -= 1 } }
                    } else {
                        Button("Close") { dismiss() }
                    }
                }
            }
            .animation(.snappy, value: step)
            .onAppear(perform: preselectFocus)
        }
    }

    // MARK: 1 · The week

    @ViewBuilder
    private var weekStep: some View {
        let cal = Calendar.current
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now) ?? DateInterval(start: .now, duration: 604_800)
        let lastWeek = DateInterval(start: thisWeek.start.addingTimeInterval(-604_800), duration: 604_800)
        let counted = active.filter { $0.focusState != .resting }
        let total = counted.reduce(0) { $0 + StatsMath.minutes(goal: $1, in: thisWeek) }
        let last = counted.reduce(0) { $0 + StatsMath.minutes(goal: $1, in: lastWeek) }
        let series = StatsMath.series(StatsMath.dailyTotals(goals: counted), days: 7, endingOn: thisWeek.end.addingTimeInterval(-1))
        let delta = Int((total - last).rounded())
        VStack(alignment: .leading, spacing: 8) {
            Text("SUNDAY REVIEW · STEP 1 OF 3").font(Glow.label(10)).tracking(1.4).opacity(0.85)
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
    }

    // MARK: 2 · Next week's focus

    private func state(for g: Goal) -> GoalFocus {
        if g.isCritical { return .alwaysOn }
        if rested.contains(g.id) || (g.focusState == .resting && !focusSet.contains(g.id)) { return .resting }
        return focusSet.contains(g.id) ? .focus : .tickingOver
    }

    private var plannedStates: [UUID: GoalFocus] {
        Dictionary(allActive.map { ($0.id, state(for: $0)) }, uniquingKeysWith: { a, _ in a })
    }

    @ViewBuilder
    private var focusStep: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("SUNDAY REVIEW · STEP 2 OF 3").font(Glow.label(10.5)).tracking(1.4).opacity(0.9)
            Text("Next week's priorities").font(Glow.heading(26))
            Text("Pick 3–5. Everything else waits for spare time.").font(Glow.body(13.5, weight: .regular)).opacity(0.95)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Glow.accent, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

        CapacityMeter(load: CapacityModel.load(allActive, states: plannedStates), free: capacity.freeMinutes,
                      freeLabel: capacity.freeLabel, compact: true)
            .padding(14).glowCard(radius: 18)

        // Rest suggestions: 14–20 days without a session and not in focus.
        ForEach(allActive.filter { g in
            !g.isCritical && !focusSet.contains(g.id) && !rested.contains(g.id) && !keptTicking.contains(g.id)
                && g.focusState != .resting && (14..<21).contains(g.daysSinceLastSession())
        }, id: \.id) { g in
            restSuggestion(g)
        }

        VStack(spacing: 0) {
            ForEach(focusCandidates, id: \.id) { g in candidateRow(g) }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .glowCard(radius: 18)
    }

    private var focusCandidates: [Goal] {
        allActive
            .filter { !$0.isCritical && !$0.isOpportunistic && state(for: $0) != .resting }
            .sorted { a, b in
                let fa = focusSet.contains(a.id), fb = focusSet.contains(b.id)
                if fa != fb { return fa }
                return a.daysSinceLastSession() > b.daysSinceLastSession()
            }
    }

    private func restSuggestion(_ g: Goal) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "sparkle").font(.system(size: 10, weight: .black)).foregroundStyle(.white)
                    .frame(width: 22, height: 22).background(Glow.accent, in: Circle())
                Text("MOMENTUM NOTICED").font(Glow.label(10.5)).tracking(1.3).foregroundStyle(Color(glowHex: 0xC0577F))
            }
            Text("\(Text("\(g.title) hasn't had a session in \(g.daysSinceLastSession()) days.").foregroundStyle(Glow.bad)) Pause it for now?")
                .font(Glow.body(16, weight: .heavy))
            Text("It leaves Today and your numbers. One tap brings it back, history intact.")
                .font(Glow.body(12.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
            HStack(spacing: 8) {
                Button { withAnimation(.snappy) { _ = rested.insert(g.id) } } label: {
                    Text("Pause it").font(Glow.body(13.5, weight: .heavy)).foregroundStyle(Glow.onInk)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Glow.ink, in: Capsule())
                }
                Button("Keep it") { withAnimation(.snappy) { _ = keptTicking.insert(g.id) } }
                    .font(Glow.body(13.5, weight: .heavy)).foregroundStyle(Glow.inkSoft)
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(16)
        .glowCard(radius: 18)
    }

    private func candidateRow(_ g: Goal) -> some View {
        let on = focusSet.contains(g.id)
        let status = g.cardStatus()
        let days = g.daysSinceLastSession()
        let why = status.isBehind ? "\(status.short) — behind" : days >= 7 ? "No turn for \(days) days" : status.short
        return Button {
            withAnimation(.snappy) { if on { focusSet.remove(g.id) } else { focusSet.insert(g.id) } }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(on ? Glow.onInk : .clear)
                    .frame(width: 24, height: 24)
                    .background(on ? Glow.ink : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay { if !on { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Glow.inkDim, lineWidth: 2) } }
                GlowGlyphTile(symbol: g.glowSymbol, theme: g.glowTheme, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(g.title).font(Glow.body(14, weight: .heavy)).foregroundStyle(Glow.ink)
                    Text(why).font(Glow.body(11.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
                }
                Spacer()
                Text(CapacityModel.format(g.weeklyTargetMinutes)).font(Glow.body(12, weight: .heavy)).foregroundStyle(Glow.inkSoft)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { Rectangle().fill(Glow.hairline).frame(height: 1) }
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Rotation (README §18.5): last week's focus, minus any that hit their target
    /// two weeks running, plus the highest-scoring ticking-over goal.
    private func preselectFocus() {
        guard focusSet.isEmpty else { return }
        capacity.refresh()
        var set = Set(allActive.filter { $0.focusState == .focus && !$0.isCritical }.map(\.id))
        for g in allActive where set.contains(g.id) && hitTargetTwoWeeksRunning(g) { set.remove(g.id) }
        let ticking = allActive.filter { $0.focusState == .tickingOver && !$0.isOpportunistic && !$0.isCritical }
        if let best = ticking.max(by: { FocusPlanner.score($0.focusCandidate()) < FocusPlanner.score($1.focusCandidate()) }) {
            set.insert(best.id)
        }
        focusSet = set
    }

    private func hitTargetTwoWeeksRunning(_ g: Goal) -> Bool {
        let target = Double(g.weeklyTargetMinutes)
        guard target > 0 else { return false }
        return (1...2).allSatisfy { back in
            guard let ref = Calendar.current.date(byAdding: .weekOfYear, value: -back, to: .now),
                  let wk = Calendar.current.dateInterval(of: .weekOfYear, for: ref) else { return false }
            return StatsMath.minutes(goal: g, in: wk) >= target
        }
    }

    // MARK: 3 · Targets (focus goals only)

    @ViewBuilder
    private var targetsStep: some View {
        let thisWeek = Calendar.current.dateInterval(of: .weekOfYear, for: .now) ?? DateInterval(start: .now, duration: 604_800)
        VStack(alignment: .leading, spacing: 4) {
            Text("SUNDAY REVIEW · STEP 3 OF 3").font(Glow.label(10.5)).tracking(1.4).opacity(0.9)
            Text("Targets").font(Glow.heading(26))
            Text("Only for your priorities. The rest don't need one.").font(Glow.body(13.5, weight: .regular)).opacity(0.95)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Glow.accent, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

        let focusGoals = active.filter { focusSet.contains($0.id) }
        if focusGoals.isEmpty {
            Text("No priorities picked. Everything waits for spare time next week.")
                .font(Glow.body(13, weight: .regular)).foregroundStyle(Glow.inkSoft)
        }
        ForEach(focusGoals, id: \.id) { goal in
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

    // MARK: Bottom bar

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if step == 2 && focusSet.count > 5 {
                Text("\(focusSet.count) priorities. More than 5 rarely sticks")
                    .font(Glow.body(12, weight: .bold)).foregroundStyle(Color(glowHex: 0xB7791F))
            }
            Button {
                withAnimation(.snappy) {
                    if step < 3 { step += 1 } else { finish() }
                }
            } label: {
                Text(step == 1 ? "Next: priorities" : step == 2 ? "Next: targets · \(focusSet.count) picked" : "Save the week")
                    .font(Glow.body(15, weight: .heavy)).tracking(0.4)
                    .foregroundStyle(Glow.onInk)
                    .frame(maxWidth: .infinity).frame(minHeight: 56)
                    .background(Glow.ink, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 6)
        .background(Glow.paper)
    }

    private func finish() {
        FocusStore.shared.apply(plannedStates.filter { $0.value != .alwaysOn })
        applyChoices()
        dismiss()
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
        for goal in active where focusSet.contains(goal.id) {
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
