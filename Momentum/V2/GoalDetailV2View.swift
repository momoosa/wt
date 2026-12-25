//
//  GoalDetailV2View.swift
//  Momentum — v2 design
//
//  README §6.4. Glow layout: goal card at the top (no streak — CATCH UP / ON PACE),
//  START SESSION, Add entry / Skip today / Edit goal, then "Momentum noticed",
//  this week's bars, Waits for (moments, "via theme"), intervals, paired apps.
//  "All details" opens the classic GoalSessionDetailView.
//

import SwiftUI
import Charts
import SwiftData
import MomentumKit

struct GoalDetailV2View: View {
    let goal: Goal
    let session: GoalSession
    let isRunning: Bool
    var onStart: () -> Void
    var onAddEntry: () -> Void
    var onFinishBy: () -> Void
    var onMarkDone: () -> Void = {}
    var onMarkNotDone: () -> Void = {}
    var onSkip: () -> Void
    var onEdit: () -> Void
    var onAllDetails: () -> Void
    /// Whether Today's list was given this session (a Focus filter or a missing session leaves it out).
    var isOnTodayList = true

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var confirmDelete = false
    @State private var showsPriority = false
    @Query private var allGoals: [Goal]
    @State private var moments = MomentStore.shared
    @State private var dismissedInsight = false
    @State private var acceptedInsight = false
    @State private var rethinkingSkips = false

    private var theme: GlowTheme { goal.glowTheme }
    private var pace: WeeklyPace { goal.weeklyPace() }
    private var status: GoalCardStatus { goal.cardStatus() }
    private var isSkipped: Bool { session.status == .skipped }

    private enum DetailSection: Hashable { case overview, checklist, week, history, waitsFor, intervals }
    /// Where each section starts, in content coordinates.
    @State private var sectionY: [DetailSection: CGFloat] = [:]

    private var pills: [SectionPill<DetailSection>] {
        let items = goal.checklistItems?.count ?? 0
        var pills: [SectionPill<DetailSection>] = [
            SectionPill(id: .overview, title: "Overview", symbol: "target"),
            SectionPill(id: .checklist, title: "Checklist", symbol: "checklist", count: items > 0 ? items : nil),
            SectionPill(id: .week, title: "This week", symbol: "chart.bar.fill"),
            SectionPill(id: .history, title: "History", symbol: "clock.arrow.circlepath"),
            SectionPill(id: .waitsFor, title: "Waits for", symbol: "sparkles"),
        ]
        if let routine {
            pills.append(SectionPill(id: .intervals, title: "Intervals", symbol: "timer", count: routine.steps.count))
        }
        return pills
    }

    private var routine: (name: String, steps: [Interval])? {
        guard let list = goal.intervalLists?.sorted(by: { $0.orderIndex < $1.orderIndex }).first,
              let steps = list.intervals, !steps.isEmpty else { return nil }
        return (list.name, steps)
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: 14) {
                card
                    .sectionAnchor(DetailSection.overview, in: $sectionY)
                startButton
                actionTiles
                markDoneRow
                if !isSkipped, !session.v2IsDone {
                    FinishByRow(session: session, onPick: onFinishBy)
                }
                Text(remainingLine)
                    .font(Glow.body(13))
                    .foregroundStyle(Glow.inkSoft)
                if let absence = TodayAbsence.absence(goal: goal, session: session, isOnTodayList: isOnTodayList) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Not on Today: \(absence.text)", systemImage: "eye.slash")
                            .font(Glow.body(13, weight: .bold))
                            .foregroundStyle(Glow.inkSoft)
                        if absence.canShowAnyway {
                            Button("Show today anyway") {
                                withAnimation { ShowAnywayStore.shared.set(true, for: goal.id) }
                            }
                            .font(Glow.body(13, weight: .bold))
                            .foregroundStyle(Glow.ink)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .background(Glow.paper, in: Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .glowCard()
                }

                if let insight, !dismissedInsight {
                    InsightCardV2(insight: insight, accepted: acceptedInsight,
                                  onAccept: { apply(insight) },
                                  onDismiss: { withAnimation { dismissedInsight = true } })
                }

                ChecklistCardV2(goal: goal, session: session)
                    .sectionAnchor(DetailSection.checklist, in: $sectionY)
                weekBars
                    .sectionAnchor(DetailSection.week, in: $sectionY)
                GoalHistoryCardV2(goal: goal)
                    .sectionAnchor(DetailSection.history, in: $sectionY)
                waitsFor
                    .sectionAnchor(DetailSection.waitsFor, in: $sectionY)
                if let routine {
                    intervalsSummary(routine.name, routine.steps)
                        .sectionAnchor(DetailSection.intervals, in: $sectionY)
                }
                if goal.screenTimeBlockingEnabled || PairedAppsManager.shared.hasPairing(for: theme) {
                    unlocksRow
                }

                #if DEBUG
                GoalDataDebugCard(goal: goal, session: session)
                #endif
                Button("All details", action: onAllDetails)
                    .font(Glow.body(14, weight: .bold))
                    .foregroundStyle(Glow.inkSoft)
                    .padding(.top, 4)
            }
            .sectionContent()
            .padding(.horizontal, 18)
            .padding(.bottom, 30)
        }
        .sectionPills(pills, positions: sectionY, proxy: proxy)
        } // ScrollViewReader
        .background(Glow.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("GOAL DETAIL").font(Glow.label(11)).tracking(1.4).foregroundStyle(Glow.inkSoft)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Edit goal", systemImage: "pencil", action: onEdit)
                    if goal.focusState != .alwaysOn {
                        Button("Change priority", systemImage: "flag") { showsPriority = true }
                    }
                    Button("All details", systemImage: "list.bullet", action: onAllDetails)
                    Divider()
                    Button("Archive goal", systemImage: "archivebox", action: archive)
                        .disabled(isRunning)
                    Button("Delete goal", systemImage: "trash", role: .destructive) { confirmDelete = true }
                        .disabled(isRunning)
                } label: { Image(systemName: "ellipsis") }
            }
        }
        .sheet(isPresented: $showsPriority) {
            let active = allGoals.filter { $0.status == .active }
            FocusStateSheet(goal: goal, goals: active, freeMinutes: CapacityModel.shared.freeMinutes) { state in
                FocusStore.shared.set(state, for: goal.id, seed: active)
                showsPriority = false
            }
            .presentationDetents([.height(390)])
            .presentationDragIndicator(.visible)
        }
        .confirmationDialog("What would help with “\(goal.title)”?", isPresented: $rethinkingSkips, titleVisibility: .visible) {
            Button("Change when it comes up") {
                withAnimation { acceptedInsight = true }
                onEdit()
            }
            Button("Keep it ticking over") { setFocus(.tickingOver) }
            Button("Rest it for now") { setFocus(.resting) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Ticking over offers it only when one of its moments fits, with no weekly target. Resting takes it off Today; its history is kept.")
        }
        .confirmationDialog("Delete “\(goal.title)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete goal and its history", role: .destructive, action: delete)
            Button("Archive instead") { archive() }
        } message: {
            Text("This removes every session logged for it and can't be undone. Archiving hides it and keeps the history.")
        }
    }

    /// Hidden from Today and Goals; restore it from Goals → Archived.
    private func archive() {
        let goal = goal, context = modelContext
        GoalManager.toggleArchive(goal, context: context)
        ToastConfig.post("“\(goal.title)” archived") {
            if goal.status == .archived { GoalManager.toggleArchive(goal, context: context) }
        }
        dismiss()
    }

    /// Leave the screen first — it reads the goal and session being deleted.
    private func delete() {
        let goal = goal, context = modelContext, title = goal.title
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            GoalManager.delete(goal, from: context)
            NotificationCenter.default.post(name: NSNotification.Name("ShowToast"), object: "“\(title)” deleted")
        }
    }

    // MARK: Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                GlowGlyphTile(symbol: goal.glowSymbol, theme: theme, size: 40, onGradient: true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("MOMENTUM").font(Glow.label(9.5)).tracking(1.4).opacity(0.7)
                    Text(theme.displayName).font(Glow.heading(16))
                }
                Spacer()
                if goal.focusState == .tickingOver || goal.focusState == .resting {
                    // Not in focus: no pace judgement (README §18.1).
                    Button { showsPriority = true } label: {
                        Text(goal.focusState.label.uppercased())
                            .font(Glow.label(10)).tracking(1.2)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .foregroundStyle(theme.ink.opacity(0.8))
                            .background(.white.opacity(0.5), in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else if status.hasPace || status.isCritical {
                    Text(status.isCritical ? "IMPORTANT" : (status.isBehind ? "CATCH UP" : "ON PACE"))
                        .font(Glow.label(10)).tracking(1.2)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .foregroundStyle(status.isBehind || status.isCritical ? Color(glowHex: 0xC0392B) : theme.ink)
                        .background(.white.opacity(0.7), in: Capsule())
                }
            }

            Text(goal.title)
                .font(Glow.heading(30))
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            VStack(alignment: .leading, spacing: 6) {
                GlowPaceBar(fraction: status.kind == nil ? pace.fraction : status.fraction, fill: theme.ink, height: 8)
                Text(status.kind == nil
                     ? "\(pace.percent)% OF THIS WEEK · \(WeeklyPace.format(pace.done, unit: pace.unit, withUnit: false)) / \(WeeklyPace.format(pace.target, unit: pace.unit))".uppercased()
                     : status.line.uppercased())
                    .font(Glow.label(10)).tracking(1.1).opacity(0.8)
            }

            HStack(alignment: .top) {
                stat("This week", WeeklyPace.format(pace.done, unit: pace.unit))
                Spacer()
                stat("Target", WeeklyPace.format(pace.target, unit: pace.unit))
                Spacer()
                stat("Sessions", sessionsText)
            }

            if PairedAppsManager.shared.hasPairing(for: theme) {
                GlowChip(text: "Unlocks \(PairedAppsManager.shared.summary(for: theme))", systemImage: "key.fill",
                         foreground: theme.ink, background: .white.opacity(0.45))
            }
        }
        .foregroundStyle(theme.ink)
        .padding(20)
        .background(theme.gradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: goal.glowSymbol)
                .font(.system(size: 130, weight: .bold))
                .foregroundStyle(.white.opacity(0.14))
                .offset(x: 20, y: 24)
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Glow.heroShadow, radius: 15, y: 12)
        .padding(.top, 6)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(Glow.label(9.5)).tracking(1.2).opacity(0.7)
            Text(value).font(Glow.heading(22)).monospacedDigit()
        }
    }

    private var sessionsText: String {
        let planned = max(goal.sessionCount ?? goal.scheduledWeekdays.count, 1)
        return "\(pace.sessionsThisWeek) of \(planned)"
    }

    private var remainingLine: String {
        guard pace.remaining > 0 else { return "Weekly target reached. Anything more is a bonus." }
        let sessionMinutes = session.plannedDuration ?? max(Int((session.unifiedTargetValue / 60).rounded()), 10)
        let left = Int((pace.remaining / 60).rounded())
        let count = max(1, Int((Double(left) / Double(max(sessionMinutes, 1))).rounded(.up)))
        return pace.unit.isTimeBased
            ? "\(left) min left this week · about \(count) session\(count == 1 ? "" : "s") of \(sessionMinutes) min"
            : pace.remainingText
    }

    // MARK: Actions

    private var startButton: some View {
        Button(action: onStart) {
            HStack(spacing: 10) {
                Image(systemName: status.isTick ? "checkmark" : (isRunning ? "pause.fill" : "play.fill"))
                Text(status.isTick ? "LOG IT" : (isRunning ? "PAUSE SESSION" : "START SESSION")).tracking(1.2)
            }
            .font(Glow.heading(16))
            .foregroundStyle(theme.onControl)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(theme.control, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// "Mark as done for today" — for when it's done in less than the amount (a routine
    /// finished early). Once marked: says so, with a way to take it back.
    @ViewBuilder private var markDoneRow: some View {
        if session.markedComplete {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.accent)
                Text("Marked done for today").foregroundStyle(Glow.inkSoft)
                Button("Undo", action: onMarkNotDone)
                    .fontWeight(.heavy)
                    .foregroundStyle(Glow.ink)
                    .frame(minHeight: 44)
            }
            .font(Glow.body(13))
        } else if !isSkipped, !session.v2IsDone {
            Button(action: onMarkDone) {
                Label("Mark as done for today", systemImage: "checkmark.circle")
                    .font(Glow.body(13.5, weight: .bold))
                    .foregroundStyle(Glow.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
        }
    }

    private var actionTiles: some View {
        HStack(spacing: 10) {
            tile("Add entry", "plus", onAddEntry)
            Menu {
                LaterMenuItems(goalID: goal.id) { dismiss() }
            } label: {
                tileLabel(LaterStore.shared.date(for: goal.id)?.formatted(date: .omitted, time: .shortened) ?? "Later", "clock")
            }
            .buttonStyle(.plain)
            .disabled(isRunning || isSkipped)
            .opacity(isRunning || isSkipped ? 0.45 : 1)
            tile(isSkipped ? "Undo skip" : "Skip today", isSkipped ? "arrow.uturn.backward" : "forward", onSkip)
                .disabled(isRunning)
                .opacity(isRunning ? 0.45 : 1)
            tile("Edit goal", "pencil", onEdit)
        }
    }

    private func tile(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { tileLabel(title, symbol) }
            .buttonStyle(.plain)
    }

    private func tileLabel(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 18, weight: .bold))
            Text(title.uppercased()).font(Glow.label(10)).tracking(0.6)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(Glow.ink)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 72)
        .glowCard(radius: 16)
    }

    // MARK: Insight

    private var insight: Insight? {
        let cutoff = Calendar.current.date(byAdding: .day, value: -28, to: .now) ?? .now
        let recent = (goal.goalSessions ?? []).filter { ($0.day?.startDate ?? .distantPast) >= cutoff }
        let samples: [SessionSample] = recent.flatMap { s -> [SessionSample] in
            let hist = s.historicalSessions
            if hist.isEmpty {
                // Untouched planned day: count as an unfinished afternoon slot only if it was planned.
                guard let planned = s.plannedStartTime else { return [] }
                return [SessionSample(start: planned, minutes: 0, completed: false)]
            }
            return hist.map { SessionSample(start: $0.startDate, minutes: $0.duration / 60, completed: s.hasMetDailyTarget) }
        }
        if let k = skippedInsight { return k }
        if let s = shorterAmountInsight { return s }
        if let l = longerAmountInsight { return l }
        if let t = InsightEngine.timeOfDayInsight(goalTitle: goal.title, samples: samples) { return t }

        let policy = NotificationPolicy(budget: V2Settings.budget)
        if let n = InsightEngine.ignoredNudgesInsight(goalTitle: goal.title,
                                                      backedOff: policy.isGoalBackedOff(goal.id, history: NudgeLedger.shared.all)) {
            return n
        }
        return InsightEngine.targetInsight(goalTitle: goal.title,
                                           weeklyMinutes: weeklyMinutesHistory(weeks: 4),
                                           targetMinutes: Int(goal.unifiedWeeklyTarget / 60))
    }

    /// Daily and most-days goals: today's amount in minutes, nil for other rhythms.
    private var dailyAmount: Int? {
        guard let s = goal.rhythmSettings else { return nil }
        switch s.target {
        case .daily(let m), .mostDays(_, let m): return m ?? s.sessionMinutes
        default: return nil
        }
    }

    /// Marked done by hand in less than the amount, on several of the last 14 days.
    private var shorterAmountInsight: Insight? {
        guard let amount = dailyAmount else { return nil }
        let cutoff = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now
        let minutes = (goal.goalSessions ?? [])
            .filter { $0.markedComplete && ($0.day?.startDate ?? .distantPast) >= cutoff }
            .map { $0.elapsedTime / 60 }
        return InsightEngine.shorterAmountInsight(goalTitle: goal.title, amount: amount,
                                                  markedShortMinutes: minutes, routineMinutes: routineMinutes)
    }

    /// Skipped on many of the last 10 days it was planned. Only for focus goals: one already
    /// ticking over or resting has had this conversation.
    private var skippedInsight: Insight? {
        guard goal.focusState == .focus else { return nil }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let cutoff = calendar.date(byAdding: .day, value: -10, to: today) ?? today
        let recent = (goal.goalSessions ?? []).filter { s in s.day.map { $0.startDate >= cutoff && $0.startDate < today } ?? false }
        return InsightEngine.skippedInsight(goalTitle: goal.title, skipped: recent.filter { $0.status == .skipped }.count,
                                            planned: recent.count)
    }

    /// Gone well past the amount on most of the last 14 days (today not counted).
    private var longerAmountInsight: Insight? {
        guard let amount = dailyAmount else { return nil }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let cutoff = calendar.date(byAdding: .day, value: -14, to: today) ?? today
        let minutes = (goal.goalSessions ?? [])
            .filter { s in s.day.map { $0.startDate >= cutoff && $0.startDate < today } ?? false }
            .map { $0.elapsedTime / 60 }
        return InsightEngine.longerAmountInsight(goalTitle: goal.title, amount: amount, dayMinutes: minutes)
    }

    /// The routine's length when every step is timed; nil with counted steps (no fixed length).
    private var routineMinutes: Int? {
        let items = GoalEditorV2Saver.draft(for: goal, moments: moments.moments).items
        let steps = IntervalItem.expand(items)
        guard !steps.isEmpty, steps.allSatisfy({ $0.reps == nil }) else { return nil }
        return max(1, Int((Double(IntervalItem.totalSeconds(items)) / 60).rounded()))
    }

    private func weeklyMinutesHistory(weeks: Int) -> [Int] {
        let cal = Calendar.current
        return (1...weeks).reversed().compactMap { back -> Int? in
            guard let ref = cal.date(byAdding: .weekOfYear, value: -back, to: .now),
                  let week = cal.dateInterval(of: .weekOfYear, for: ref) else { return nil }
            let total = (goal.goalSessions ?? [])
                .filter { week.contains($0.day?.startDate ?? .distantPast) }
                .reduce(0.0) { $0 + $1.elapsedTime }
            return Int(total / 60)
        }
    }

    private func setFocus(_ state: GoalFocus) {
        FocusStore.shared.set(state, for: goal.id, seed: allGoals.filter { $0.status == .active })
        withAnimation { acceptedInsight = true }
    }

    private func apply(_ insight: Insight) {
        switch insight.change {
        case .moveToDayPart(let part):
            let window: (Int, Int) = switch part {
            case .morning: (6 * 60, 12 * 60)
            case .afternoon: (12 * 60, 17 * 60)
            case .evening: (17 * 60, 22 * 60)
            }
            moments.upsert(Moment(name: "\(goal.title) · \(part.displayName)",
                                  conditions: [.timeWindow(start: window.0, end: window.1, days: [])],
                                  includedGoals: [goal.id]))
        case .lowerTarget(let minutes):
            let days = Double(goal.hasSchedule ? max(goal.scheduledWeekdays.count, 1) : 7)
            goal.unifiedDailyTarget = Double(minutes * 60) / days
            goal.perDayTargets = [:]
        case .setDailyAmount(let minutes):
            // Through the editor's own save, so the rhythm, legacy fields and plan agree.
            var draft = GoalEditorV2Saver.draft(for: goal, moments: moments.moments)
            draft.minutes = minutes
            _ = GoalEditorV2Saver.save(draft, to: goal, isNew: false, context: modelContext, allGoals: allGoals)
        case .pauseNudges:
            V2Settings.silence(goalID: goal.id, until: .now.addingTimeInterval(7 * 86_400))
        case .rethinkSkipped:
            // The choice is made in the dialog; the card stays until then.
            rethinkingSkips = true
            return
        }
        withAnimation { acceptedInsight = true }
    }

    // MARK: Week bars

    private var weekBars: some View {
        let cal = Calendar.current
        let week = cal.dateInterval(of: .weekOfYear, for: .now)
        // Steps and calories are a count per day (the higher one if a day has two
        // sessions); everything else is minutes.
        let counted = goal.targetUnit == .steps || goal.targetUnit == .kilocalories
        let days: [(String, Double)] = (0..<7).map { offset in
            let date = cal.date(byAdding: .day, value: offset, to: week?.start ?? .now) ?? .now
            let sessions = (goal.goalSessions ?? [])
                .filter { cal.isDate($0.day?.startDate ?? .distantPast, inSameDayAs: date) }
            let value = counted
                ? sessions.map(\.currentValue).max() ?? 0
                : (sessions.map(\.elapsedTime).max() ?? 0) / 60
            return (date.formatted(.dateTime.weekday(.narrow)), value)
        }
        return VStack(alignment: .leading, spacing: 10) {
            GlowSectionLabel(text: "This week")
            Chart(Array(days.enumerated()), id: \.offset) { item in
                BarMark(x: .value("Day", "\(item.offset)\(item.element.0)"),
                        y: .value(counted ? goal.targetUnit.label : "Minutes", item.element.1))
                    .foregroundStyle(theme.gradient)
                    .cornerRadius(5)
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let s = value.as(String.self) { Text(String(s.dropFirst())) }
                    }
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 110)
        }
        .padding(16)
        .glowCard()
    }

    // MARK: Waits for

    private var waitsFor: some View {
        let list = moments.moments(for: goal)
        return VStack(alignment: .leading, spacing: 10) {
            GlowSectionLabel(text: "Waits for")
            if list.isEmpty {
                Text("No moment yet — it'll be offered whenever it fits.")
                    .font(Glow.body(13)).foregroundStyle(Glow.inkSoft)
            }
            ForEach(list, id: \.0.id) { entry in
                let moment = entry.0
                let via = entry.1
                HStack(spacing: 10) {
                    Image(systemName: moment.conditions.first?.symbol ?? "sparkles")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.accent)
                        .frame(width: 30, height: 30)
                        .background(theme.tint, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(moment.name).font(Glow.body(14, weight: .bold))
                            if let via { Text("(\(via))").font(Glow.body(12)).foregroundStyle(Glow.inkSoft) }
                        }
                        Text(moment.summary).font(Glow.body(12)).foregroundStyle(Glow.inkSoft).lineLimit(1)
                    }
                    Spacer()
                    if !moment.isEnabled { Text("Off").font(Glow.label(10)).foregroundStyle(Glow.inkSoft) }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard()
    }

    private func intervalsSummary(_ name: String, _ intervals: [Interval]) -> some View {
        let sorted = intervals.sorted { $0.orderIndex < $1.orderIndex }
        let total = sorted.reduce(0) { $0 + $1.durationSeconds }
        return VStack(alignment: .leading, spacing: 8) {
            GlowSectionLabel(text: "Intervals · \(name.isEmpty ? "Routine" : name)")
            Text("\(sorted.count) steps · \(total / 60) min").font(Glow.body(14, weight: .bold))
            Text(sorted.prefix(6).map(\.name).joined(separator: " → "))
                .font(Glow.body(12)).foregroundStyle(Glow.inkSoft).lineLimit(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard()
    }

    private var unlocksRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "key.fill").foregroundStyle(theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("Unlocks while you work").font(Glow.body(14, weight: .bold))
                Text(PairedAppsManager.shared.hasPairing(for: theme)
                     ? "\(PairedAppsManager.shared.summary(for: theme)) open only during \(theme.displayName) sessions"
                     : "Blocked apps stay locked until this goal is done")
                    .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
            }
            Spacer()
        }
        .padding(16)
        .glowCard()
    }
}

// MARK: - Insight card

struct InsightCardV2: View {
    let insight: Insight
    var accepted = false
    var compact = false
    var onAccept: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkle")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Glow.accent, in: Circle())
                Text("MOMENTUM NOTICED").font(Glow.label(10.5)).tracking(1.4).foregroundStyle(Color(glowHex: 0xC0577F))
            }

            if accepted {
                Text("Done — Momentum will use that from now on.")
                    .font(Glow.body(15, weight: .bold)).foregroundStyle(Glow.ink)
            } else {
                (Text(insight.good.isEmpty ? "" : insight.good + " ").foregroundColor(Glow.good)
                 + Text(insight.weak ?? "").foregroundColor(Glow.bad))
                    .font(Glow.heading(17))
                Text(insight.question).font(Glow.body(13.5)).foregroundStyle(Glow.inkSoft)
                HStack(spacing: 8) {
                    Button(action: onAccept) {
                        Text(insight.actionTitle)
                            .font(Glow.body(14, weight: .heavy))
                            .foregroundStyle(Glow.onInk)
                            .padding(.horizontal, 16).padding(.vertical, 11)
                            .background(Glow.ink, in: Capsule())
                    }
                    Button("Dismiss", action: onDismiss)
                        .font(Glow.body(14, weight: .bold))
                        .foregroundStyle(Glow.inkSoft)
                        .padding(.horizontal, 10)
                }
                .buttonStyle(.plain)
            }

            if !compact, !insight.completionByPart.isEmpty {
                Divider().padding(.vertical, 2)
                Text("COMPLETION BY TIME OF DAY").font(Glow.label(9.5)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                ForEach(DayPart.allCases, id: \.self) { part in
                    if let rate = insight.completionByPart[part] {
                        HStack {
                            Text(part.displayName).font(Glow.body(12.5)).frame(width: 80, alignment: .leading)
                            GlowPaceBar(fraction: rate, track: Glow.paper2,
                                        fill: rate >= 0.7 ? Glow.good : (rate >= 0.4 ? Color(glowHex: 0xD99A1E) : Glow.bad))
                            Text("\(Int(rate * 100))%").font(Glow.body(12, weight: .bold)).frame(width: 40, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard()
    }
}
