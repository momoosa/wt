//
//  CompletionIsland.swift
//  Momentum — v2 design
//
//  README §20. Completion toasts that ARE the planner bar: like the Dynamic
//  Island, the bar springs upward to fit the toast, its chips give way to the
//  toast content, the goal's ring fills and ticks, then it settles back into
//  the bar. "That's today done" grows it further into a warm sunset card.
//
//  Fed by TodayV3View (goals finishing for the day), SessionTimerManager
//  (target reached while the timer runs) and PairedAppsManager (apps relock).
//

import SwiftUI
import MomentumKit

// MARK: - Model

struct IslandToast: Identifiable, Equatable {
    enum Kind: Equatable {
        case done           // done for today
        case weekly         // weekly target hit
        case extra          // a stretch session above the floor
        case count(done: Int, total: Int)
        case critical       // an important (fixed-time) goal ticked
        case target         // target reached, timer still running
        case relock         // paired apps locked again
        case summary([GlowTheme])
        case dayDone(late: Bool)
    }

    enum Action: Equatable {
        case keepGoing, stop, undo

        var title: String {
            switch self {
            case .keepGoing: "Keep going"
            case .stop: "Stop"
            case .undo: "Undo"
            }
        }
    }

    struct DoneChip: Equatable, Identifiable {
        var id: String { title }
        var title: String
        var theme: GlowTheme
    }

    let id = UUID()
    var kind: Kind
    var eyebrow: String
    var line: String
    var sub: String?
    var theme: GlowTheme
    var goalID: UUID?
    var sessionID: UUID?
    var actions: [Action] = []
    var showsMood = false
    var chips: [DoneChip] = []
    /// Seconds before it collapses on its own.
    var duration: Double = 5

    var isDayDone: Bool { if case .dayDone = kind { return true } else { return false } }

    /// Full sentence for VoiceOver.
    var announcement: String { [eyebrow, line, sub].compactMap { $0 }.joined(separator: ", ") }
}

// MARK: - Queue

@MainActor
@Observable
final class CompletionIsland {
    static let shared = CompletionIsland()

    private(set) var current: IslandToast?
    private var queue: [IslandToast] = []
    private var dismissTask: Task<Void, Never>?
    /// Set by ContentView+V2 so actions can reach the timer.
    @ObservationIgnored var onAction: ((IslandToast.Action, IslandToast) -> Void)?
    /// While true (Now playing on screen), toasts wait — Now playing has its own completion screen.
    private(set) var isSuppressed = false

    func setSuppressed(_ value: Bool) {
        isSuppressed = value
        if !value, current == nil { presentNext() }
    }

    private static let dayDoneKey = "v2.dayDoneShownOn"

    func show(_ toast: IslandToast) {
        // Same goal merges: the newer, richer toast wins (done → weekly).
        if let goal = toast.goalID {
            if current?.goalID == goal, !(current?.isDayDone ?? false) { present(toast); return }
            queue.removeAll { $0.goalID == goal }
        }
        if toast.isDayDone {
            let today = Self.dayKey(.now)
            guard UserDefaults.v2.string(forKey: Self.dayDoneKey) != today else { return }
            UserDefaults.v2.set(today, forKey: Self.dayDoneKey)
        }
        if current == nil && !isSuppressed { present(toast) } else { queue.append(toast); queue = Array(queue.suffix(3)) }
    }

    func dismiss() {
        dismissTask?.cancel()
        current = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            self.presentNext()
        }
    }

    func perform(_ action: IslandToast.Action) {
        guard let toast = current else { return }
        onAction?(action, toast)
        dismiss()
    }

    /// Long press pauses the countdown; release restarts it.
    func hold(_ holding: Bool) {
        guard let toast = current else { return }
        if holding { dismissTask?.cancel() } else { scheduleDismiss(toast) }
    }

    private func presentNext() {
        guard current == nil, !isSuppressed, !queue.isEmpty else { return }
        present(queue.removeFirst())
    }

    private func present(_ toast: IslandToast) {
        current = toast
        Self.haptic(for: toast.kind)
        AccessibilityNotification.Announcement(toast.announcement).post()
        scheduleDismiss(toast)
    }

    private func scheduleDismiss(_ toast: IslandToast) {
        dismissTask?.cancel()
        let seconds = toast.isDayDone ? 9 : toast.duration + 0.6
        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, self?.current?.id == toast.id else { return }
            self?.dismiss()
        }
    }

    private static func haptic(for kind: IslandToast.Kind) {
        #if os(iOS)
        switch kind {
        case .done, .weekly, .dayDone, .extra, .summary, .critical:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .count, .relock, .target:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        #endif
    }

    static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
}

// MARK: - Building toasts from what happened

extension CompletionIsland {

    /// Goals that just finished for the day on Today (timer, log, ticks or Health).
    func goalsFinished(_ finished: [GoalSession], everythingDone: Bool, allSessions: [GoalSession], now: Date = .now) {
        if finished.count >= 2 {
            let themes = finished.prefix(3).map(\.glowTheme)
            show(IslandToast(kind: .summary(Array(themes)), eyebrow: "\(finished.count) goals done",
                             line: finished.map(\.title).formatted(.list(type: .and)),
                             sub: "Done for today", theme: themes.first ?? .side, duration: 5))
        } else if let session = finished.first, let toast = Self.toast(for: session, now: now) {
            show(toast)
        }
        if everythingDone { show(Self.dayDone(allSessions: allSessions, now: now)) }
    }

    static func toast(for session: GoalSession, now: Date) -> IslandToast? {
        guard let goal = session.goal else { return nil }
        let status = goal.cardStatus(now: now)
        let theme = goal.glowTheme
        var t = IslandToast(kind: .done, eyebrow: session.title, line: "Done for today", sub: nil,
                            theme: theme, goalID: goal.id, sessionID: session.id)
        let minutes = Int((session.elapsedTime / 60).rounded())
        let lead = minutes > 0 ? "\(minutes) min" : nil

        if status.isCritical {
            t.kind = .critical
            t.line = "Done at \(now.formatted(date: .omitted, time: .shortened))"
            t.sub = "Follow-up alert cancelled"
        } else if case .countPerDay(let n, _)? = status.kind {
            let done = min(n, V2Tick.count(in: session))
            t.kind = .count(done: done, total: n)
            t.line = "\(done) of \(n) today"
            t.sub = done >= n ? "All done for today" : nil
            t.duration = 4
        } else if status.isExtra {
            t.kind = .extra
            t.line = "An extra — \(status.short)"
            t.sub = "Extras never count against you"
            t.duration = 4.5
        } else if status.hasPace && status.fraction >= 1 {
            t.kind = .weekly
            t.line = "\(status.short) this week ✓"
            t.sub = "Anything more is a bonus"
        } else {
            // Ticking-over goals get the quiet version: minutes only, no weekly progress.
            let ticking = goal.focusState == .tickingOver
            t.sub = ticking ? lead : [lead, status.line].compactMap { $0 }.joined(separator: " · ")
            t.showsMood = !status.isTick
            t.duration = 6
        }
        if session.markedComplete {
            t.actions = [.undo]
            t.showsMood = false   // room for Undo
        }
        return t
    }

    static func dayDone(allSessions: [GoalSession], now: Date) -> IslandToast {
        let done = allSessions.filter(\.v2IsDone)
        let minutes = Int(done.reduce(0) { $0 + $1.elapsedTime } / 60)
        let wind = WindDownManager.shared
        let toBed = wind.settings.enabled ? wind.minutesToBedtime(now) : nil
        let late = toBed.map { $0 > 0 && $0 <= wind.settings.windowMinutes + 45 } ?? false
        let count = done.count
        let body: String = {
            let lead = "\(count == 1 ? "1 goal" : "\(count) goals") · \(minutes) min."
            if late, let toBed {
                let start = Calendar.current.date(byAdding: .minute, value: toBed - wind.settings.windowMinutes, to: now) ?? now
                return "\(lead) Wind-down starts at \(start.formatted(date: .omitted, time: .shortened)) — a good night to read."
            }
            return "\(lead) Everything else can wait."
        }()
        return IslandToast(
            kind: .dayDone(late: late),
            eyebrow: "\(now.formatted(.dateTime.weekday(.wide))) · \(now.formatted(date: .omitted, time: .shortened))".uppercased(),
            line: "That’s today done.", sub: body, theme: .side,
            chips: done.prefix(4).map { .init(title: $0.title, theme: $0.glowTheme) }
        )
    }

    /// Target reached while the timer is still running.
    func targetReached(_ session: GoalSession) {
        show(IslandToast(kind: .target, eyebrow: session.title,
                         line: "Today’s \(Int((session.unifiedTargetValue / 60).rounded())) min — reached",
                         sub: nil, theme: session.glowTheme,
                         goalID: session.goal?.id, sessionID: session.id,
                         actions: [.keepGoing, .stop], duration: 8))
    }

    /// A paired-apps session ended (README §6.13).
    func appsRelocked(theme: GlowTheme, summary: String) {
        show(IslandToast(kind: .relock, eyebrow: summary, line: "Locked again",
                         sub: "Back with your next \(theme.displayName.lowercased()) session", theme: theme, duration: 3.5))
    }
}

// MARK: - The island (planner bar ⇄ toast)

struct PlannerIsland: View {
    var weatherText: String?
    var weatherSymbol: String?
    let onPlanner: () -> Void

    @State private var island = CompletionIsland.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let toast = island.current
        let day = toast?.isDayDone ?? false
        let shape = RoundedRectangle(cornerRadius: toast == nil ? 24 : (day ? 30 : 26), style: .continuous)

        ZStack(alignment: .bottom) {
            if let toast {
                IslandContent(toast: toast, island: island)
                    .id(toast.id)
                    .transition(.opacity.combined(with: .offset(y: -6)))
            } else {
                PlannerChips(weatherText: weatherText, weatherSymbol: weatherSymbol, action: onPlanner)
                    .transition(.opacity.combined(with: .offset(y: 10)).combined(with: .scale(scale: 0.96, anchor: .bottom)))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)   // a floating bar: it can't grow with the page
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                if let toast, !day {
                    LinearGradient(colors: [toast.theme.tint, toast.theme.tint.opacity(0)],
                                   startPoint: .leading, endPoint: UnitPoint(x: 0.55, y: 0.5))
                }
                if day { Glow.accent }
            }
            .animation(.easeInOut(duration: 0.4), value: toast?.id)
        }
        .clipShape(shape)
        .glassEffect(.regular, in: shape)
        .shadow(color: .black.opacity(toast == nil ? 0.06 : 0.18), radius: toast == nil ? 8 : 20, y: toast == nil ? 3 : 12)
        .padding(.horizontal, toast == nil ? 0 : -6)   // grows a little wider, like the Dynamic Island
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.72), value: toast?.id)
        .gesture(
            DragGesture(minimumDistance: 12).onEnded { value in
                if value.translation.height > 30, island.current != nil { island.dismiss() }
            }
        )
        .onLongPressGesture(minimumDuration: 0.25, maximumDistance: 20, perform: {}, onPressingChanged: { island.hold($0) })
    }
}

/// The planner bar's content, without its own glass (the island owns the material).
private struct PlannerChips: View {
    var weatherText: String?
    var weatherSymbol: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                GlowChip(text: "Any time", systemImage: "clock", background: Glow.frost)
                if let weatherText, !weatherText.isEmpty {
                    GlowChip(text: weatherText, systemImage: weatherSymbol ?? "cloud.sun", background: Glow.frost)
                }
                GlowChip(text: "All themes", systemImage: "circle.grid.2x2", background: Glow.frost)
                Spacer(minLength: 0)
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Glow.onInk)
                    .frame(width: 36, height: 36)
                    .background(Glow.ink, in: Circle())
            }
            .padding(6)
            .padding(.leading, 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open planner")
    }
}

// MARK: - Content

struct IslandContent: View {
    let toast: IslandToast
    let island: CompletionIsland

    var body: some View {
        Group {
            if toast.isDayDone {
                DayDoneContent(toast: toast, island: island)
            } else {
                standard
            }
        }
        // There's no close button: VoiceOver gets a Dismiss action and the scrub gesture.
        .accessibilityAction(named: "Dismiss") { island.dismiss() }
        .accessibilityAction(.escape) { island.dismiss() }
    }

    private var standard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                disc
                VStack(alignment: .leading, spacing: 1) {
                    Text(toast.eyebrow)
                        .font(Glow.text(11, weight: .heavy))
                        .foregroundStyle(Glow.inkSoft)
                        .lineLimit(1)
                    Text(toast.line)
                        .font(Glow.text(15.5, weight: .heavy))
                        .foregroundStyle(Glow.ink)
                        .lineLimit(2)
                    if let sub = toast.sub {
                        Text(sub).font(Glow.text(12, weight: .semibold)).foregroundStyle(Glow.inkSoft).lineLimit(1)
                    }
                    if case .count(let done, let total) = toast.kind {
                        CountDots(done: done, total: total, theme: toast.theme).padding(.top, 5)
                    }
                }
                Spacer(minLength: 4)
                if toast.showsMood { MoodButtons(toast: toast, island: island) }
                if !toast.actions.isEmpty { actionButtons }
            }
            .padding(12)
            TimerLine(duration: toast.duration, theme: toast.theme)
                .padding(.horizontal, 22)
                .padding(.bottom, 5)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var disc: some View {
        switch toast.kind {
        case .summary(let themes):
            ZStack(alignment: .leading) {
                ForEach(Array(themes.enumerated()), id: \.offset) { i, th in
                    RingTick(theme: th, style: .check, delay: Double(i) * 0.12).offset(x: CGFloat(i) * 7)
                }
            }
            .frame(width: 40 + CGFloat(max(themes.count - 1, 0)) * 7, alignment: .leading)
        case .relock:
            RingTick(theme: toast.theme, style: .symbol("lock.fill"))
        case .critical, .count:
            RingTick(theme: toast.theme, style: .check)
        default:
            RingTick(theme: toast.theme, style: .ring)
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 6) {
            ForEach(Array(toast.actions.enumerated()), id: \.offset) { i, action in
                let primary = i == toast.actions.count - 1
                Button {
                    island.perform(action)
                } label: {
                    Text(action.title)
                        .lineLimit(1).fixedSize()
                        .font(Glow.text(12.5, weight: .heavy))
                        // Theme control colours read in both modes; a fixed white pill
                        // with adaptive ink went white-on-white in dark mode.
                        .foregroundStyle(primary ? toast.theme.onControl : Glow.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(primary ? AnyShapeStyle(toast.theme.control) : AnyShapeStyle(Glow.card), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Theme disc; the ring sweeps to full, then a ✓ pops in.
private struct RingTick: View {
    enum Style: Equatable { case ring, check, symbol(String) }
    let theme: GlowTheme
    var style: Style = .ring
    var delay: Double = 0
    @State private var sweep: CGFloat = 0
    @State private var ticked = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var symbolName: String {
        if case .symbol(let s) = style { return s }
        return "checkmark"
    }

    var body: some View {
        ZStack {
            Circle().fill(theme.gradient)
            if style == .ring {
                Circle().stroke(Color.white.opacity(0.45), lineWidth: 3).padding(3)
                Circle().trim(from: 0, to: sweep)
                    .stroke(theme.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(3)
            }
            Image(systemName: symbolName)
                .font(.system(size: 16, weight: .black))
                .foregroundStyle(theme.ink)
                .scaleEffect(ticked ? 1 : 0.01)
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
        .task {
            if reduceMotion { sweep = 1; ticked = true; return }
            try? await Task.sleep(for: .seconds(delay))
            if style == .ring {
                withAnimation(.easeInOut(duration: 0.7)) { sweep = 1 }
                try? await Task.sleep(for: .seconds(0.65))
            }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { ticked = true }
        }
    }
}

private struct CountDots: View {
    let done: Int
    let total: Int
    let theme: GlowTheme
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<total, id: \.self) { i in
                Circle()
                    .fill(i < done ? AnyShapeStyle(theme.accent) : AnyShapeStyle(Glow.ink.opacity(0.14)))
                    .frame(width: 8, height: 8)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct MoodButtons: View {
    let toast: IslandToast
    let island: CompletionIsland
    @State private var picked: SessionMood?

    var body: some View {
        HStack(spacing: 4) {
            ForEach([SessionMood.drained, .good, .flow], id: \.self) { mood in
                Button {
                    picked = mood
                    if let goal = toast.goalID { MoodStore.shared.record(mood, goalID: goal) }
                    Task { try? await Task.sleep(for: .seconds(0.8)); island.dismiss() }
                } label: {
                    Image(systemName: picked == mood ? "checkmark" : mood.symbol)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(picked == mood ? toast.theme.onControl : Glow.ink)
                        .frame(width: 34, height: 34)
                        .background(picked == mood ? AnyShapeStyle(toast.theme.control) : AnyShapeStyle(Glow.card), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Felt \(mood.label.lowercased())")
            }
        }
    }
}

private struct TimerLine: View {
    let duration: Double
    let theme: GlowTheme
    @State private var remaining: CGFloat = 1

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(Glow.ink.opacity(0.06))
                .overlay(alignment: .leading) {
                    Capsule().fill(theme.accent.opacity(0.4)).frame(width: geo.size.width * remaining)
                }
        }
        .frame(height: 2)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .seconds(0.6))
            withAnimation(.linear(duration: duration)) { remaining = 0 }
        }
    }
}

private struct DayDoneContent: View {
    let toast: IslandToast
    let island: CompletionIsland
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(toast.eyebrow).font(Glow.text(10.5, weight: .heavy)).tracking(1.4).opacity(0.9)
            Text(toast.line).font(Glow.text(26, weight: .heavy)).padding(.top, 4)
            if let sub = toast.sub {
                Text(sub).font(Glow.text(13.5, weight: .semibold)).opacity(0.95).padding(.top, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(toast.chips.enumerated()), id: \.element.id) { i, chip in
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .black))
                                .frame(width: 20, height: 20)
                                .background(chip.theme.gradient, in: Circle())
                            Text(chip.title).font(Glow.text(12, weight: .heavy)).lineLimit(1)
                        }
                        .foregroundStyle(chip.theme.ink)
                        .padding(.leading, 5).padding(.trailing, 10).padding(.vertical, 5)
                        .background(Color.white.opacity(0.92), in: Capsule())
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown ? 0 : 10)
                        .animation(.spring(response: 0.45, dampingFraction: 0.75).delay(0.35 + Double(i) * 0.1), value: shown)
                    }
                }
            }
            .padding(.top, 12)
            HStack(spacing: 8) {
                Button { island.dismiss() } label: {
                    Text("Nice")
                        .font(Glow.text(13.5, weight: .heavy))
                        // White on the sunset gradient in both modes, so the text stays dark.
                        .foregroundStyle(Color(glowHex: 0x1C1C1E))
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 14)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Confetti(fire: shown) }
        .onAppear { shown = true }
        .accessibilityElement(children: .contain)
    }
}

/// A small burst from the top of the card. Off under Reduce Motion.
private struct Confetti: View {
    let fire: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let colors: [Color] = [.white, Color(glowHex: 0xFFD36E), Color(glowHex: 0xFFE8F0), Color(glowHex: 0x8FDFD0)]

    var body: some View {
        ZStack {
            if !reduceMotion {
                ForEach(0..<22, id: \.self) { i in
                    let angle = Double(i) * 0.55
                    RoundedRectangle(cornerRadius: 2)
                        .fill(colors[i % colors.count])
                        .frame(width: i % 3 == 0 ? 9 : 6, height: i % 3 == 0 ? 4 : 6)
                        .offset(x: fire ? cos(angle) * Double(70 + (i % 5) * 16) : 0,
                                y: fire ? -Double(10 + (i % 7) * 12) : 30)
                        .rotationEffect(.degrees(fire ? Double(i * 47) : 0))
                        .opacity(fire ? 0 : 1)
                        .animation(.easeOut(duration: 1.2).delay(0.45 + Double(i % 6) * 0.03), value: fire)
                }
            }
        }
        .frame(height: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension Notification.Name {
    /// Posted by SessionTimerManager with the session's UUID when today's target is reached.
    static let momentumTargetReached = Notification.Name("MomentumTargetReached")
}
