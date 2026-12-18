//
//  NowPlayingV2View.swift
//  Momentum — v2 design
//
//  README §6.5. Full-bleed theme gradient.
//  • Single block: 280 pt ring with last week's ghost arc, big elapsed, controls.
//  • Intervals: opens on the ring, then the ring shrinks into a 64 pt header
//    circle and the setlist takes over. One ring view interpolates — no swap.
//  • Landscape: ring and controls on the left, setlist on the right; without
//    intervals, a ring as tall as the screen allows beside the title and controls.
//
//  Drop-in replacement for NowPlayingView: same inputs.
//

import SwiftUI
import SwiftData
import MomentumKit

struct NowPlayingV2View: View {
    let session: GoalSession
    let activeSessionDetails: ActiveSessionDetails
    let intervalTimer: IntervalTimerManager
    let onStopTapped: () -> Void
    var onPauseTapped: (() -> Void)? = nil
    var onAdjustStartTime: ((TimeInterval) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The user's explicit ring/list choice; nil means use the default.
    @State private var listOverride: Bool?
    /// Swipe down to minimise.
    @State private var dragOffset: CGFloat = 0
    @State private var showChecklist = false
    /// The screen's safe area; wider than tall means the side-by-side layout.
    @State private var size: CGSize = .zero
    private var isWide: Bool { size.width > size.height && size.width > 500 }
    @Query private var allGoals: [Goal]

    /// Goals offered by "while I'm doing {this goal}" moments (README §19.7) —
    /// shown as a quiet "Pair with" hint, never a nudge.
    private var pairings: [Goal] {
        guard let id = session.goal?.id else { return [] }
        var ids = Set<UUID>()
        var themes = Set<MomentTheme>()
        for m in MomentStore.shared.moments where m.isEnabled {
            guard m.conditions.contains(where: { if case .duringGoal(let g) = $0 { g == id } else { false } }) else { continue }
            ids.formUnion(m.includedGoals.subtracting(m.excludedGoals))
            themes.formUnion(m.includedThemes)
        }
        return allGoals.filter { g in
            g.id != id && g.status == .active && (ids.contains(g.id) || themes.contains(g.glowTheme.momentTheme))
        }
    }
    @Namespace private var ringSpace

    private var theme: GlowTheme { session.glowTheme }
    private var hasIntervals: Bool { intervalTimer.totalIntervals > 0 }
    /// With intervals, open on the minimised ring + setlist by default.
    private var showList: Bool { listOverride ?? hasIntervals }
    private var target: TimeInterval {
        activeSessionDetails.dailyTarget > 0 ? activeSessionDetails.dailyTarget : session.unifiedTargetValue
    }

    var body: some View {
        // A GeometryReader keeps to the screen even if its content doesn't fit.
        GeometryReader { geo in
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = elapsedTime(at: context.date)
            ZStack {
                theme.gradient.ignoresSafeArea()

                if isWide {
                    wideLayout(elapsed: elapsed)
                } else {
                VStack(spacing: 0) {
                    topBar
                    if showList && hasIntervals {
                        compactHeader(elapsed: elapsed)
                        IntervalSetlist(timer: intervalTimer, theme: theme)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        titleBlock
                        Spacer(minLength: 12)
                        ring(elapsed: elapsed, size: 280, lineWidth: 12)
                            .matchedGeometryEffect(id: "ring", in: ringSpace)
                            .onTapGesture { if hasIntervals { toggleList() } }
                        Spacer(minLength: 12)
                        if hasIntervals, let name = intervalTimer.currentIntervalName {
                            Text(intervalTimer.currentInterval?.repsTarget.map { (["Now: \(name)", intervalTimer.currentSetLine, Self.repsLine($0, timer: intervalTimer)] as [String?]).compactMap { $0 }.joined(separator: " · ") }
                                 ?? "Now: \(name) · \(Self.clock(TimeInterval(intervalTimer.secondsRemaining))) left")
                                .font(Glow.body(14, weight: .bold))
                                .monospacedDigit()
                                .tickingNumbers(intervalTimer.currentIsCounter ? intervalTimer.currentRepsDone : intervalTimer.secondsRemaining)
                                .foregroundStyle(theme.ink.opacity(0.8))
                                .padding(.bottom, 12)
                        }
                    }
                    if let pair = pairings.first {
                        pairPill(pair).padding(.bottom, 10)
                    }
                    if let goal = session.goal, !(goal.checklistItems ?? []).isEmpty {
                        checklistPill.padding(.bottom, 10)
                    }
                    controls()
                    if session.goal?.screenTimeBlockingEnabled == true {
                        unlockPill.padding(.top, 14)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .foregroundStyle(theme.ink)
        // Rounded while dragged; the mask ignores the safe area so the gradient stays full-bleed.
        .mask { RoundedRectangle(cornerRadius: dragOffset > 0 ? 38 : 0, style: .continuous).ignoresSafeArea() }
        .offset(y: dragOffset)
        .simultaneousGesture(dismissDrag)
        .task { loadIntervalsIfNeeded() }
    }

    /// Pull down to minimise (like the chevron). With the setlist showing, the drag
    /// has to start in the header so it doesn't fight the list's scrolling.
    private var dismissDrag: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { value in
                let dy = value.translation.height
                guard dy > 0, dy > abs(value.translation.width) else { return }
                let onList = isWide ? value.startLocation.x > size.width / 2 : showList && value.startLocation.y > 240
                if hasIntervals && onList && dragOffset == 0 { return }
                dragOffset = dy
            }
            .onEnded { value in
                guard dragOffset > 0 else { return }
                if dragOffset > 140 || value.predictedEndTranslation.height > 320 {
                    dismiss()
                } else {
                    withAnimation(.spring(duration: 0.35, bounce: 0.2)) { dragOffset = 0 }
                }
            }
    }

    /// Loads the session's first interval list into the shared timer and starts it,
    /// unless the timer is already running this list (e.g. reopening Now Playing).
    private func loadIntervalsIfNeeded() {
        guard let listSession = session.intervalLists?
            .sorted(by: { $0.orderIndex < $1.orderIndex }).first,
              !(listSession.intervals ?? []).isEmpty else { return }
        let listIDs = Set((listSession.intervals ?? []).map(\.id))
        let alreadyLoaded = !intervalTimer.intervalSessions.isEmpty
            && intervalTimer.intervalSessions.allSatisfy { listIDs.contains($0.id) }
        if alreadyLoaded && intervalTimer.phase != .idle { return }
        if !alreadyLoaded { intervalTimer.load(from: listSession) }
        intervalTimer.start()
        if activeSessionDetails.isPaused { intervalTimer.pause() }
    }

    // MARK: Landscape

    @ViewBuilder
    private func wideLayout(elapsed: TimeInterval) -> some View {
        Group {
            if hasIntervals {
                HStack(spacing: 28) {
                    VStack(spacing: 0) {
                        Text(session.title)
                            .font(Glow.heading(20)).lineLimit(1).minimumScaleFactor(0.8)
                            .padding(.horizontal, 48) // clear of the minimise button
                            .frame(height: 40)
                        Spacer(minLength: 8)
                        ring(elapsed: elapsed, size: min(max(size.height - 150, 120), 320), lineWidth: 10)
                        Spacer(minLength: 10)
                        controls(scale: 0.78)
                    }
                    .frame(width: size.width * 0.42)
                    VStack(spacing: 10) {
                        IntervalSetlist(timer: intervalTimer, theme: theme)
                        pills
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                HStack(spacing: 24) {
                    ring(elapsed: elapsed, size: min(size.height - 32, size.width * 0.42, 420), lineWidth: 14)
                        .frame(maxWidth: .infinity)
                    VStack(spacing: 18) {
                        VStack(spacing: 4) {
                            Text(theme.displayName.uppercased())
                                .font(Glow.label(11)).tracking(1.4).opacity(0.75)
                            titleBlock.padding(.top, -18)
                        }
                        controls()
                        pills
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topLeading) {
            minimiseButton.buttonStyle(.plain).padding(12)
        }
    }

    /// Checklist, pairing and unlock notes, side by side where they fit.
    @ViewBuilder private var pills: some View {
        let hasChecklist = !(session.goal?.checklistItems ?? []).isEmpty
        let unlocks = session.goal?.screenTimeBlockingEnabled == true
        if hasChecklist || unlocks || !pairings.isEmpty {
            FlowLayoutV2(spacing: 8) {
                if hasChecklist { checklistPill }
                if let pair = pairings.first { pairPill(pair) }
                if unlocks { unlockPill }
            }
        }
    }

    // MARK: Pieces

    /// "Checklist · 2 of 5" — opens today's checklist over the timer.
    private var checklistPill: some View {
        let list = session.checklist ?? []
        let done = list.filter(\.isCompleted).count
        return Button { showChecklist = true } label: {
            HStack(spacing: 6) {
                Image(systemName: done == list.count && !list.isEmpty ? "checkmark.circle.fill" : "checklist")
                    .font(.system(size: 12, weight: .bold))
                Text("Checklist · \(done) of \(max(list.count, session.goal?.checklistItems?.count ?? 0))")
                    .font(Glow.body(12.5, weight: .heavy))
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(.white.opacity(0.45), in: Capsule())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showChecklist) {
            if let goal = session.goal {
                ScrollView {
                    ChecklistCardV2(goal: goal, session: session).padding(16)
                }
                .background(Glow.paper.ignoresSafeArea())
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private func pairPill(_ goal: Goal) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles").font(.system(size: 11, weight: .bold))
            Text("\(Text("Pair with · ").font(Glow.body(12.5, weight: .bold)))\(Text("\(goal.title) fits while you do this").font(Glow.body(12.5, weight: .heavy)))")
        }
        .lineLimit(1)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(.white.opacity(0.45), in: Capsule())
        .accessibilityElement(children: .combine)
    }

    private var minimiseButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 16, weight: .bold))
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.4), in: Circle())
        }
        .accessibilityLabel("Minimise")
    }

    private var topBar: some View {
        HStack {
            minimiseButton
            Spacer()
            Text(theme.displayName.uppercased())
                .font(Glow.label(11)).tracking(1.4)
            Spacer()
            if hasIntervals {
                Button { toggleList() } label: {
                    Image(systemName: showList ? "circle.circle" : "list.bullet")
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 40, height: 40)
                        .background(.white.opacity(0.4), in: Circle())
                }
                .accessibilityLabel(showList ? "Show ring" : "Show intervals")
            } else {
                Color.clear.frame(width: 40, height: 40)
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
    }

    private var titleBlock: some View {
        VStack(spacing: 4) {
            Text(session.title)
                .font(Glow.heading(28))
                .multilineTextAlignment(.center)
            if target > 0 {
                Text("Target \(Int((target / 60).rounded()))m")
                    .font(Glow.body(14, weight: .bold))
                    .opacity(0.75)
            }
        }
        .padding(.top, 18)
    }

    private func compactHeader(elapsed: TimeInterval) -> some View {
        HStack(spacing: 14) {
            ring(elapsed: elapsed, size: 64, lineWidth: 5, compact: true)
                .matchedGeometryEffect(id: "ring", in: ringSpace)
                .onTapGesture { toggleList() }
            VStack(alignment: .leading, spacing: 2) {
                Text(session.title).font(Glow.heading(20)).lineLimit(1)
                Text("\(Self.clock(elapsed)) · \(intervalTimer.completedIntervals) of \(intervalTimer.totalIntervals) done")
                    .font(Glow.body(13, weight: .bold))
                    .opacity(0.75)
                    .monospacedDigit()
                    .tickingNumbers(Int(elapsed))
            }
            Spacer()
        }
        .padding(.vertical, 16)
    }

    private func ring(elapsed: TimeInterval, size: CGFloat, lineWidth: CGFloat, compact: Bool = false) -> some View {
        let progress = target > 0 ? elapsed / target : 0
        let ghost = lastWeekSameDay()
        return ZStack {
            Circle().stroke(.white.opacity(0.35), lineWidth: lineWidth)
            if !compact, let ghost, target > 0 {
                Circle()
                    .trim(from: 0, to: min(ghost / target, 1))
                    .stroke(theme.ink.opacity(0.18), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Circle()
                .trim(from: 0, to: min(progress, 1))
                .stroke(theme.ink, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                // No implicit animation here: it caught the drag-to-dismiss offset on each
                // tick and made the fill trail the rest of the screen.

            if compact {
                Text(Self.clock(elapsed))
                    .font(Glow.text(14, weight: .heavy))
                    .monospacedDigit()
                    .tickingNumbers(Int(elapsed))
            } else {
                VStack(spacing: size < 220 ? 0 : 4) {
                    Text(Self.clock(elapsed))
                        .font(.system(size: size * 0.2, weight: .heavy))
                        .monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .tickingNumbers(Int(elapsed))
                    if target > 0 {
                        Text("\(Int(min(progress, 9.99) * 100))% complete")
                            .font(Glow.body(14, weight: .bold))
                            .monospacedDigit()
                            .opacity(0.75)
                            .tickingNumbers(Int(min(progress, 9.99) * 100))
                    }
                    if let ghost, size >= 220 {
                        let diff = Int(((ghost - elapsed) / 60).rounded())
                        Text(diff > 0 ? "▼ \(diff) min to last \(Self.weekdayShort)" : "▲ ahead of last \(Self.weekdayShort)")
                            .font(Glow.body(12, weight: .bold))
                            .opacity(0.65)
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Elapsed \(Self.clock(elapsed))")
    }

    private func controls(scale: CGFloat = 1) -> some View {
        HStack(spacing: 34 * scale) {
            Button(action: onStopTapped) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 20 * scale, weight: .bold))
                    .frame(width: 58 * scale, height: 58 * scale)
                    .background(.white.opacity(0.45), in: Circle())
            }
            .accessibilityLabel("Stop")

            Button { onPauseTapped?() } label: {
                Image(systemName: activeSessionDetails.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 32 * scale, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 90 * scale, height: 90 * scale)
                    .background(theme.ink, in: Circle())
            }
            .accessibilityLabel(activeSessionDetails.isPaused ? "Resume" : "Pause")

            Button {
                if intervalTimer.currentIsCounter {
                    intervalTimer.logRep()
                } else if hasIntervals {
                    intervalTimer.skipToNext()
                } else {
                    // "Add time": started 5 minutes earlier.
                    onAdjustStartTime?(-5 * 60)
                }
            } label: {
                Group {
                    if intervalTimer.currentIsCounter {
                        // Counter steps wait here: each tap logs a rep (or set); the
                        // last one finishes the step. Without a number it's just "Done".
                        if let total = intervalTimer.currentRepsTotal {
                            VStack(spacing: -1) {
                                Text("+1").font(Glow.body(17, weight: .heavy))
                                Text("\(intervalTimer.currentRepsDone)/\(total)")
                                    .font(Glow.body(10.5, weight: .heavy)).opacity(0.7)
                                    .monospacedDigit()
                                    .tickingNumbers(intervalTimer.currentRepsDone)
                            }
                        } else {
                            Text("Done").font(Glow.body(15, weight: .heavy))
                        }
                    } else {
                        Image(systemName: hasIntervals ? "forward.end.fill" : "plus")
                            .font(.system(size: 20, weight: .bold))
                    }
                }
                .frame(width: 58 * scale, height: 58 * scale)
                .background(.white.opacity(intervalTimer.currentIsCounter ? 0.75 : 0.45), in: Circle())
                .contentShape(Circle())
            }
            .contextMenu {
                if intervalTimer.currentIsCounter {
                    if intervalTimer.currentSetLine != nil {
                        Button("Finish this set", systemImage: "checkmark") { intervalTimer.finishSet() }
                    }
                    Button("Skip step", systemImage: "forward.end.fill") { intervalTimer.skipToNext() }
                }
            }
            .accessibilityLabel(intervalTimer.currentIsCounter
                                ? (intervalTimer.currentRepsTotal == nil ? "Done"
                                   : "Log one, \(intervalTimer.currentRepsDone) of \(intervalTimer.currentRepsTotal ?? 0) done")
                                : (hasIntervals ? "Skip to next interval" : "Add five minutes"))
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
    }

    private var unlockPill: some View {
        HStack(spacing: 6) {
            Image(systemName: "key.fill")
            Text(activeSessionDetails.isPaused
                 ? "Apps lock again if paused for 2 min"
                 : "Your blocked apps are unlocked until you finish")
        }
        .font(Glow.body(12.5, weight: .bold))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.white.opacity(0.45), in: Capsule())
    }

    // MARK: Helpers

    private func toggleList() {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.85)) {
            listOverride = !showList
        }
    }

    private func elapsedTime(at date: Date) -> TimeInterval {
        activeSessionDetails.isPaused
            ? activeSessionDetails.elapsedTime
            : activeSessionDetails.elapsedTime + date.timeIntervalSince(activeSessionDetails.startDate)
    }

    /// Time logged on the same weekday last week, for the ghost arc.
    private func lastWeekSameDay() -> TimeInterval? {
        guard let goal = session.goal, let today = session.day?.startDate else { return nil }
        let cal = Calendar.current
        guard let lastWeek = cal.date(byAdding: .day, value: -7, to: today) else { return nil }
        let match = (goal.goalSessions ?? []).first { other in
            guard let start = other.day?.startDate else { return false }
            return cal.isDate(start, inSameDayAs: lastWeek)
        }
        guard let value = match?.elapsedTime, value > 0 else { return nil }
        return value
    }

    private static var weekdayShort: String { Date.now.formatted(.dateTime.weekday(.abbreviated)) }

    /// "10" → "10 reps"; "3 × 12" stays as written.
    static func reps(_ r: String) -> String {
        r.allSatisfy(\.isNumber) ? "\(r) reps" : r
    }

    /// The current counter step: "4 of 10 reps" (in the current set), "1 of 3 sets", or the bare target.
    static func repsLine(_ r: String, timer: IntervalTimerManager) -> String {
        guard let total = timer.currentRepsTotal else { return reps(r) }
        return "\(timer.currentRepsDone) of \(total) \(timer.currentRepsUnit)"
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = max(Int(t), 0)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}

// MARK: - Interval setlist

private struct IntervalSetlist: View {
    let timer: IntervalTimerManager
    let theme: GlowTheme
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The set just finished, shown for a moment before the count starts again from 0.
    @State private var finishedSet: Int?
    @State private var finishedSetTask: Task<Void, Never>?
    /// Counts each "Get ready" that turns into its step, to pulse the card once.
    @State private var starts = 0

    private struct SetKey: Equatable { var step: Int; var set: Int? }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(Array(timer.intervalSessions.enumerated()), id: \.element.id) { index, item in
                        cell(item, index: index, isCurrent: index == timer.currentIntervalIndex && !item.isCompleted)
                            .id(index)
                    }
                }
                .padding(.bottom, 12)
                // One spring for the whole switch: the highlight slides, one step folds
                // open while the last folds shut.
                .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.82),
                           value: timer.currentIntervalIndex)
                // Get ready → go: same step, new phase, so it needs its own trigger.
                .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.75),
                           value: timer.phase == .transition)
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(timer.currentIntervalIndex, anchor: .center) }
            .onChange(of: timer.currentIntervalIndex) { _, i in
                withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { proxy.scrollTo(i, anchor: .center) }
            }
            .onChange(of: timer.phase) { old, new in
                if old == .transition && new == .playing { starts += 1 }
            }
            .onChange(of: SetKey(step: timer.currentIntervalIndex, set: timer.currentSet?.number)) { old, new in
                // Moved on to the next set of the same step: say so, briefly.
                guard old.step == new.step, let was = old.set, let now = new.set, now == was + 1 else {
                    if old.step != new.step { finishedSet = nil }
                    return
                }
                finishedSetTask?.cancel()
                withAnimation(.snappy) { finishedSet = was }
                finishedSetTask = Task {
                    try? await Task.sleep(for: .seconds(1.6))
                    guard !Task.isCancelled else { return }
                    withAnimation(.snappy) { finishedSet = nil }
                }
            }
        }
    }

    /// Every step is the same view, so switching steps animates its size and contents
    /// rather than swapping one view for another. Tapping the current counted step logs one;
    /// tapping another step jumps to it.
    private func cell(_ item: IntervalSession, index: Int, isCurrent: Bool) -> some View {
        // The few seconds before a step starts: the same card, counting you in.
        let ready = isCurrent && timer.phase == .transition
        return VStack(alignment: .leading, spacing: isCurrent ? 8 : 0) {
            if isCurrent {
                HStack {
                    GlowSectionLabel(text: ready ? "Get ready" : "Now", color: theme.ink.opacity(0.7))
                    Spacer()
                    if let set = timer.currentSet {
                        Text("Set \(set.number) of \(set.of)")
                            .font(Glow.body(13, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(theme.ink, in: Capsule())
                            .contentTransition(.numericText(value: Double(set.number)))
                            .accessibilityLabel("Set \(set.number) of \(set.of)")
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if !isCurrent {
                    Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18, weight: .bold))
                        .transition(.opacity.combined(with: .scale(scale: 0.5)))
                }
                Text(item.interval?.name ?? "Interval")
                    .font(isCurrent ? Glow.heading(24) : Glow.body(15, weight: .semibold))
                    .strikethrough(item.isCompleted)
                Spacer()
                Group {
                    if ready {
                        Text("\(timer.transitionSecondsRemaining)")
                            .font(Glow.text(34, weight: .heavy))
                            .tickingNumbers(timer.transitionSecondsRemaining)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                            .accessibilityLabel("Starts in \(timer.transitionSecondsRemaining) seconds")
                    } else if isCurrent, let finishedSet {
                        Label("Set \(finishedSet) done", systemImage: "checkmark.circle.fill")
                            .font(Glow.text(22, weight: .heavy))
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    } else if isCurrent {
                        Text(timer.currentInterval?.repsTarget.map { NowPlayingV2View.repsLine($0, timer: timer) }
                             ?? NowPlayingV2View.clock(TimeInterval(timer.secondsRemaining)))
                            .font(Glow.text(28, weight: .heavy))
                            .tickingNumbers(timer.currentIsCounter ? timer.currentRepsDone : timer.secondsRemaining)
                            .transition(.opacity)
                    } else {
                        Text(item.interval?.repsTarget.map(NowPlayingV2View.reps)
                             ?? NowPlayingV2View.clock(TimeInterval(item.interval?.durationSeconds ?? 0)))
                            .font(Glow.body(13, weight: .bold))
                    }
                }
                .monospacedDigit()
            }
            if isCurrent {
                VStack(alignment: .leading, spacing: 8) {
                    if ready {
                        GlowPaceBar(fraction: timer.transitionProgress, fill: theme.ink.opacity(0.45), animated: true)
                            .id("ready-\(index)")
                            .transition(.opacity)
                    } else if let set = timer.currentSet, let reps = timer.currentRepsTotal, reps > 0 {
                        SetBar(sets: set.of, current: set.number,
                               fraction: Double(timer.currentRepsDone) / Double(reps), fill: theme.ink)
                            .id("bar-\(index)")
                            .transition(.opacity)
                    } else {
                        GlowPaceBar(fraction: timer.currentIntervalProgress, fill: theme.ink, animated: true)
                            // A fresh bar per step, so it starts empty instead of sweeping back.
                            .id("bar-\(index)")
                            .transition(.opacity)
                    }
                    HStack {
                        Text("\(index + 1) of \(timer.totalIntervals)")
                        Spacer()
                        if ready {
                            Text("Up: " + (item.interval?.repsTarget.map(NowPlayingV2View.reps)
                                           ?? NowPlayingV2View.clock(TimeInterval(item.interval?.durationSeconds ?? 0))))
                        } else if let next = nextName { Text("Next: \(next)") }
                    }
                    .font(Glow.body(12.5, weight: .bold))
                    .opacity(0.75)
                    Group {
                        if ready { readyButtons }
                        else if timer.currentIsCounter { countButtons }
                        else { timedButtons(isRest: item.interval?.kind == .breakTime) }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .opacity(item.isCompleted && !isCurrent ? 0.5 : 1)
        .keyframeAnimator(initialValue: 1.0, trigger: starts) { view, scale in
            view.scaleEffect(scale)
        } keyframes: { _ in
            if reduceMotion || !isCurrent {
                LinearKeyframe(1.0, duration: 0.01)
            } else {
                SpringKeyframe(1.03, duration: 0.16, spring: .snappy)
                SpringKeyframe(1.0, duration: 0.35, spring: .bouncy)
            }
        }
        .padding(.horizontal, isCurrent ? 16 : 14)
        .padding(.vertical, isCurrent ? 16 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.22))
                if isCurrent {
                    // The highlight is one shape that moves from step to step.
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(.white.opacity(0.6))
                        .matchedGeometryEffect(id: "current", in: highlight)
                }
            }
        }
        .clipped()
        .contentShape(RoundedRectangle(cornerRadius: isCurrent ? 20 : 14, style: .continuous))
        .onTapGesture {
            if !isCurrent { timer.skipTo(index: index) } else if !ready && timer.currentIsCounter { timer.logRep() }
        }
        .contextMenu {
            if isCurrent {
                if timer.currentIsCounter, timer.currentSetLine != nil {
                    Button("Finish this set", systemImage: "checkmark") { timer.finishSet() }
                }
                Button("Skip step", systemImage: "forward.end.fill") { timer.skipToNext() }
            } else {
                Button("Jump to this step", systemImage: "arrow.turn.down.right") { timer.skipTo(index: index) }
            }
        }
        // The current card keeps its buttons separate for VoiceOver; other rows read as one.
        .accessibilityElement(children: isCurrent ? .contain : .combine)
        .accessibilityAddTraits(isCurrent ? [] : .isButton)
        .accessibilityHint(isCurrent ? "" : "Jumps to this step")
    }

    /// The way to count: a big +1 (or Done, for "max"), with a small undo beside it.
    private var countButtons: some View {
        HStack(spacing: 10) {
            Button { timer.undoRep() } label: {
                Image(systemName: "minus")
                    .font(.system(size: 17, weight: .heavy))
                    .frame(width: 52, height: 52)
                    .background(theme.ink.opacity(0.1), in: Circle())
            }
            .disabled(timer.currentRepsDone == 0)
            .opacity(timer.currentRepsDone == 0 ? 0.35 : 1)
            .accessibilityLabel("Take one back")

            Button { timer.logRep() } label: {
                HStack(spacing: 8) {
                    Image(systemName: timer.currentRepsTotal == nil ? "checkmark" : "plus")
                        .font(.system(size: 17, weight: .black))
                    Text(timer.currentRepsTotal == nil ? "Done" : (timer.currentRepsUnit == "sets" ? "1 set" : "1 rep"))
                        .font(Glow.body(17, weight: .heavy))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(theme.ink, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(CountPressStyle())
            .accessibilityLabel(timer.currentRepsTotal == nil ? "Done"
                                : "Log one, \(timer.currentRepsDone) of \(timer.currentRepsTotal ?? 0) done")
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    /// In the get-ready gap: a few more seconds, or go now.
    private var readyButtons: some View {
        HStack(spacing: 10) {
            Button { timer.extendTransition(by: 5) } label: {
                Text("+5")
                    .font(Glow.body(14, weight: .heavy))
                    .monospacedDigit()
                    .frame(width: 52, height: 52)
                    .background(theme.ink.opacity(0.1), in: Circle())
            }
            .buttonStyle(CountPressStyle())
            .accessibilityLabel("Five more seconds")
            Button { timer.startNow() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill").font(.system(size: 15, weight: .black))
                    Text("Start now").font(Glow.body(17, weight: .heavy))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(theme.ink, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(CountPressStyle())
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    /// For a timed step: ±15 s on this step only, and a way to end it now.
    private func timedButtons(isRest: Bool) -> some View {
        let enabled = timer.canAdjustCurrent
        return HStack(spacing: 10) {
            adjustButton(-15, "Take 15 seconds off this step")
                .disabled(!enabled || timer.secondsRemaining <= 5)
            adjustButton(15, "Add 15 seconds to this step")
                .disabled(!enabled)
            Button { timer.endCurrentEarly() } label: {
                HStack(spacing: 8) {
                    Image(systemName: isRest ? "forward.fill" : "checkmark")
                        .font(.system(size: 15, weight: .black))
                    Text(isRest ? "Skip rest" : "Done early")
                        .font(Glow.body(17, weight: .heavy))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(theme.ink, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(CountPressStyle())
            .disabled(!enabled)
            .accessibilityHint(isRest ? "Starts the next step now" : "Ends this step, keeping the time you did")
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.5)
        .padding(.top, 4)
    }

    private func adjustButton(_ delta: Int, _ label: String) -> some View {
        Button { timer.adjustCurrent(by: delta) } label: {
            Text(delta > 0 ? "+15" : "−15")
                .font(Glow.body(14, weight: .heavy))
                .monospacedDigit()
                .frame(width: 52, height: 52)
                .background(theme.ink.opacity(0.1), in: Circle())
        }
        .buttonStyle(CountPressStyle())
        .accessibilityLabel(label)
    }

    private var nextName: String? {
        let next = timer.currentIntervalIndex + 1
        guard next < timer.intervalSessions.count else { return nil }
        return timer.intervalSessions[next].interval?.name
    }
}

/// One segment per set: finished sets stay full, the current one fills as you count.
private struct SetBar: View {
    let sets: Int
    let current: Int
    let fraction: Double
    let fill: Color

    var body: some View {
        HStack(spacing: 5) {
            ForEach(1...max(sets, 1), id: \.self) { n in
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(fill.opacity(0.15))
                        Capsule().fill(fill)
                            .frame(width: geo.size.width * (n < current ? 1 : n == current ? min(max(fraction, 0), 1) : 0))
                    }
                }
                .frame(height: 8)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: fraction)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: current)
        .accessibilityHidden(true)
    }
}

/// Squashes a little under the finger, so each count feels pressed.
private struct CountPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

extension View {
    /// Live numbers (timers, counts) roll digit by digit as they change. The animation
    /// is scoped to the text, so it never catches the screen's drag-to-dismiss offset.
    func tickingNumbers<V: BinaryInteger>(_ value: V) -> some View {
        contentTransition(.numericText(value: Double(value)))
            .animation(.snappy(duration: 0.3), value: value)
    }
}
