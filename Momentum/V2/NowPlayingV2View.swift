//
//  NowPlayingV2View.swift
//  Momentum — v2 design
//
//  README §6.5. Full-bleed theme gradient.
//  • Single block: 280 pt ring with last week's ghost arc, big elapsed, controls.
//  • Intervals: opens on the ring, then the ring shrinks into a 64 pt header
//    circle and the setlist takes over. One ring view interpolates — no swap.
//
//  Drop-in replacement for NowPlayingView: same inputs.
//

import SwiftUI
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
    @State private var showList = false
    @Namespace private var ringSpace

    private var theme: GlowTheme { session.glowTheme }
    private var hasIntervals: Bool { intervalTimer.totalIntervals > 0 }
    private var target: TimeInterval {
        activeSessionDetails.dailyTarget > 0 ? activeSessionDetails.dailyTarget : session.unifiedTargetValue
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = elapsedTime(at: context.date)
            ZStack {
                theme.gradient.ignoresSafeArea()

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
                            Text("Now: \(name) · \(Self.clock(TimeInterval(intervalTimer.secondsRemaining))) left")
                                .font(Glow.body(14, weight: .bold))
                                .foregroundStyle(theme.ink.opacity(0.8))
                                .padding(.bottom, 12)
                        }
                    }
                    controls
                    if session.goal?.screenTimeBlockingEnabled == true {
                        unlockPill.padding(.top, 14)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
            }
        }
        .foregroundStyle(theme.ink)
        .task {
            guard hasIntervals, !showList else { return }
            try? await Task.sleep(for: .seconds(1.4))
            toggleList()
        }
    }

    // MARK: Pieces

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.4), in: Circle())
            }
            .accessibilityLabel("Minimise")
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
                .animation(.linear(duration: 0.9), value: progress)

            if compact {
                Text(Self.clock(elapsed))
                    .font(.system(size: 14, weight: .heavy))
                    .monospacedDigit()
            } else {
                VStack(spacing: 4) {
                    Text(Self.clock(elapsed))
                        .font(.system(size: 56, weight: .heavy))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if target > 0 {
                        Text("\(Int(min(progress, 9.99) * 100))% complete")
                            .font(Glow.body(14, weight: .bold))
                            .opacity(0.75)
                    }
                    if let ghost {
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

    private var controls: some View {
        HStack(spacing: 34) {
            Button(action: onStopTapped) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 20, weight: .bold))
                    .frame(width: 58, height: 58)
                    .background(.white.opacity(0.45), in: Circle())
            }
            .accessibilityLabel("Stop")

            Button { onPauseTapped?() } label: {
                Image(systemName: activeSessionDetails.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 32, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 90, height: 90)
                    .background(theme.ink, in: Circle())
            }
            .accessibilityLabel(activeSessionDetails.isPaused ? "Resume" : "Pause")

            Button {
                if hasIntervals {
                    intervalTimer.skipToNext()
                } else {
                    // "Add time": started 5 minutes earlier.
                    onAdjustStartTime?(-5 * 60)
                }
            } label: {
                Image(systemName: hasIntervals ? "forward.end.fill" : "plus")
                    .font(.system(size: 20, weight: .bold))
                    .frame(width: 58, height: 58)
                    .background(.white.opacity(0.45), in: Circle())
            }
            .accessibilityLabel(hasIntervals ? "Skip to next interval" : "Add five minutes")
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
            showList.toggle()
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

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if let name = timer.currentIntervalName {
                    VStack(alignment: .leading, spacing: 8) {
                        GlowSectionLabel(text: "Now", color: theme.ink.opacity(0.7))
                        HStack(alignment: .firstTextBaseline) {
                            Text(name).font(Glow.heading(24))
                            Spacer()
                            Text(NowPlayingV2View.clock(TimeInterval(timer.secondsRemaining)))
                                .font(.system(size: 28, weight: .heavy))
                                .monospacedDigit()
                        }
                        GlowPaceBar(fraction: timer.currentIntervalProgress, fill: theme.ink)
                        HStack {
                            Text("\(timer.currentIntervalIndex + 1) of \(timer.totalIntervals)")
                            Spacer()
                            if let next = nextName { Text("Next: \(next)") }
                        }
                        .font(Glow.body(12.5, weight: .bold))
                        .opacity(0.75)
                    }
                    .padding(16)
                    .background(.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }

                ForEach(Array(timer.intervalSessions.enumerated()), id: \.element.id) { index, item in
                    let isCurrent = index == timer.currentIntervalIndex
                    HStack(spacing: 12) {
                        Image(systemName: item.isCompleted ? "checkmark.circle.fill" : (isCurrent ? "play.circle.fill" : "circle"))
                            .font(.system(size: 18, weight: .bold))
                        Text(item.interval?.name ?? "Interval")
                            .font(Glow.body(15, weight: isCurrent ? .heavy : .semibold))
                            .strikethrough(item.isCompleted)
                        Spacer()
                        Text(isCurrent
                             ? "\(NowPlayingV2View.clock(TimeInterval(timer.secondsRemaining))) left"
                             : NowPlayingV2View.clock(TimeInterval(item.interval?.durationSeconds ?? 0)))
                            .font(Glow.body(13, weight: .bold))
                            .monospacedDigit()
                    }
                    .opacity(item.isCompleted ? 0.5 : 1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(isCurrent ? Color.white.opacity(0.55) : Color.white.opacity(0.22),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .onTapGesture { timer.skipTo(index: index) }
                }
            }
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
    }

    private var nextName: String? {
        let next = timer.currentIntervalIndex + 1
        guard next < timer.intervalSessions.count else { return nil }
        return timer.intervalSessions[next].interval?.name
    }
}
