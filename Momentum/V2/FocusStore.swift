//
//  FocusStore.swift
//  Momentum — v2 design
//
//  README §18 — focus states (App Group JSON until they move into SwiftData),
//  the capacity model (what focus asks vs the free time last week had) and the
//  capacity meter component.
//

import SwiftUI
import EventKit
import MomentumKit

// MARK: - Store

@MainActor
@Observable
final class FocusStore {
    static let shared = FocusStore()
    private static let file = "focus.json"

    private struct Stored: Codable {
        var states: [String: GoalFocus] = [:]
        var changedAt: Date?
        var triageDone = false
    }

    private var stored: Stored

    private init() {
        stored = V2File.load(Stored.self, from: Self.file) ?? Stored()
    }

    /// A focus set exists once triage, the review or the editor has assigned states.
    var hasFocus: Bool { !stored.states.isEmpty }
    var triageDone: Bool {
        get { stored.triageDone }
        set { stored.triageDone = newValue; persist() }
    }
    var changedAt: Date? { stored.changedAt }

    /// Critical goals are always on. Until a focus set exists every goal is Focus,
    /// so nothing changes for people who never triage; after that, new or
    /// unassigned goals tick over.
    func state(for goal: Goal) -> GoalFocus {
        if goal.isCritical { return .alwaysOn }
        if let s = stored.states[goal.id.uuidString] { return s == .alwaysOn ? .focus : s }
        return hasFocus ? .tickingOver : .focus
    }

    func storedState(for id: UUID) -> GoalFocus? { stored.states[id.uuidString] }

    /// `seed`: the goals in play. The first assignment pins everyone's current
    /// state (Focus) so creating a focus set doesn't flip the rest to Ticking over.
    func set(_ state: GoalFocus, for id: UUID, seed: [Goal] = []) {
        guard stored.states[id.uuidString] != state else { return }
        if !hasFocus {
            for g in seed where g.status == .active && !g.isCritical { stored.states[g.id.uuidString] = .focus }
        }
        stored.states[id.uuidString] = state
        stored.changedAt = .now
        persist()
    }

    /// Triage / review: replace the whole set.
    func apply(_ states: [UUID: GoalFocus]) {
        for (id, s) in states { stored.states[id.uuidString] = s }
        stored.changedAt = .now
        persist()
    }

    /// Default for a new goal (README §18.7): Focus if it fits the week, otherwise
    /// Ticking over. Before any focus set exists, everything is Focus.
    func defaultState(weeklyMinutes: Int, others: [Goal]) -> GoalFocus {
        guard hasFocus else { return .focus }
        let load = CapacityModel.load(others)
        return load + weeklyMinutes <= CapacityModel.shared.freeMinutes ? .focus : .tickingOver
    }

    /// Nudges go to focus goals only (plus critical ones) — README §18.8.
    func allowsNudges(goalID: UUID?) -> Bool {
        guard let goalID else { return true }
        if case .fixedTime(_, true)? = GoalV2Store.shared.targetKind(for: goalID) { return true }
        if let s = stored.states[goalID.uuidString] { return s == .focus || s == .alwaysOn }
        return !hasFocus
    }

    private func persist() { V2File.save(stored, to: Self.file) }
}

// MARK: - Goal facts for focus

extension Goal {
    var isCritical: Bool {
        if case .fixedTime(_, true)? = v2Settings?.target { return true }
        return false
    }

    var isOpportunistic: Bool {
        if case .opportunistic? = v2Settings?.target { return true }
        return false
    }

    var focusState: GoalFocus { FocusStore.shared.state(for: self) }

    /// What the goal asks of a week in focus (README §18.2). Counts, set times
    /// and opportunistic goals add nothing.
    var weeklyTargetMinutes: Int {
        guard let s = rhythmSettings else {
            return targetUnit.isTimeBased ? Int((unifiedWeeklyTarget / 60).rounded()) : 0
        }
        let per = max(s.perSessionMinutes ?? s.sessionMinutes, 1)
        switch s.target {
        case .minutesPerWeek(let n): return n
        case .sessionsPerWeek(let lo, _): return lo * per
        case .daily(let m): return 7 * (m ?? per)
        case .mostDays(let p, let m): return p * (m ?? per)
        case .countPerDay, .fixedTime, .opportunistic: return 0
        }
    }

    /// Days since the last logged session. A goal with no sessions at all counts
    /// from its first scheduled day, so a brand-new goal is 0, never "stale".
    func daysSinceLastSession(now: Date = .now) -> Int {
        let calendar = Calendar.current
        let sessions = goalSessions ?? []
        let logged = sessions.filter { $0.elapsedTime >= 60 || $0.markedComplete }.compactMap { $0.day?.startDate }
        let anchor = logged.max() ?? sessions.compactMap { $0.day?.startDate }.min() ?? now
        return max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: anchor),
                                              to: calendar.startOfDay(for: now)).day ?? 0)
    }

    func focusCandidate(now: Date = .now, status: GoalCardStatus? = nil) -> FocusCandidate {
        FocusCandidate(
            goalID: id,
            weeklyTargetMinutes: weeklyTargetMinutes,
            isImportant: false,   // no separate "important" flag yet — only critical set times
            isCritical: isCritical,
            isOpportunistic: isOpportunistic,
            isBehind: (status ?? cardStatus(now: now)).isBehind,
            daysSinceLastSession: daysSinceLastSession(now: now)
        )
    }

    /// Neutral copy for goals that aren't in focus (README §18.1).
    func tickingOverLine(now: Date = .now) -> String {
        let minutes = Int(weeklyPace(now: now).done / 60)
        if minutes > 0 { return "\(minutes) min this week" }
        let days = daysSinceLastSession(now: now)
        let hasHistory = (goalSessions ?? []).contains { $0.elapsedTime >= 60 || $0.markedComplete }
        guard hasHistory else { return "No sessions yet" }
        return days == 0 ? "Last: today" : "Last: \(days)d ago"
    }
}

// MARK: - Capacity

/// Free time last week inside your moments (README §18.2): EventKit gaps between
/// 06:00 and 22:00 inside enabled moments' time windows; without calendar access,
/// the moments' windows themselves.
@MainActor
@Observable
final class CapacityModel {
    static let shared = CapacityModel()

    private(set) var freeMinutes = 0
    private(set) var fromCalendar = false
    private let store = EKEventStore()

    private init() { refresh() }

    var freeLabel: String {
        fromCalendar ? "~\(Self.format(freeMinutes)) free last week" : "~\(Self.format(freeMinutes)) in your moments"
    }

    func refresh(now: Date = .now) {
        let calendar = Calendar.current
        let windows = Self.momentWindows()
        fromCalendar = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        var total = 0
        for back in 1...7 {
            guard let day = calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: now)) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            var free = Self.merge(windows.filter { $0.days.isEmpty || $0.days.contains(weekday) }.map { ($0.start, $0.end) })
                .map { (max($0.0, 6 * 60), min($0.1, 22 * 60)) }
                .filter { $0.1 > $0.0 }
            if fromCalendar {
                let start = calendar.date(byAdding: .hour, value: 6, to: day) ?? day
                let end = calendar.date(byAdding: .hour, value: 22, to: day) ?? day
                let busy = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
                    .filter { !$0.isAllDay && $0.availability != .free }
                    .map { e -> (Int, Int) in
                        let s = calendar.dateComponents([.hour, .minute], from: max(e.startDate, start))
                        let f = calendar.dateComponents([.hour, .minute], from: min(e.endDate, end))
                        return ((s.hour ?? 0) * 60 + (s.minute ?? 0), (f.hour ?? 0) * 60 + (f.minute ?? 0))
                    }
                free = Self.subtract(busy, from: free)
            }
            var minutes = free.reduce(0) { $0 + ($1.1 - $1.0) }
            if !fromCalendar {
                // Moments say when goals may show, not how much of that time is free.
                // Without a calendar, assume at most 2h a weekday and 4h a weekend day.
                minutes = min(minutes, [1, 7].contains(weekday) ? 240 : 120)
            }
            total += minutes
        }
        freeMinutes = total
    }

    private struct Window { var start: Int; var end: Int; var days: Set<Int> }

    /// Time windows of enabled moments (plus the wind-down hour). Two hours an
    /// evening when no moment has a time yet.
    private static func momentWindows() -> [Window] {
        var result: [Window] = []
        for m in MomentStore.shared.moments where m.isEnabled {
            for c in m.conditions {
                switch c {
                case .timeWindow(let s, let e, let d): result.append(Window(start: s, end: e, days: d))
                case .timeWindows(let ws, let d): result += ws.map { Window(start: $0.start, end: $0.end, days: d) }
                case .beforeBedtime(let minutes):
                    let bed = WindDownManager.shared.bedtimeMinute
                    result.append(Window(start: bed - minutes, end: bed, days: []))
                default: break
                }
            }
        }
        return result.isEmpty ? [Window(start: 19 * 60, end: 21 * 60, days: [])] : result
    }

    private static func merge(_ ranges: [(Int, Int)]) -> [(Int, Int)] {
        let sorted = ranges.filter { $0.1 > $0.0 }.sorted { $0.0 < $1.0 }
        var out: [(Int, Int)] = []
        for r in sorted {
            if let last = out.last, r.0 <= last.1 { out[out.count - 1].1 = max(last.1, r.1) } else { out.append(r) }
        }
        return out
    }

    private static func subtract(_ busy: [(Int, Int)], from free: [(Int, Int)]) -> [(Int, Int)] {
        var result = free
        for b in merge(busy) {
            result = result.flatMap { f -> [(Int, Int)] in
                guard b.1 > f.0, b.0 < f.1 else { return [f] }
                return [(f.0, b.0), (b.1, f.1)].filter { $0.1 > $0.0 }
            }
        }
        return result
    }

    /// 370 → "6h 10m", 45 → "45m"
    static func format(_ m: Int) -> String {
        m >= 60 ? "\(m / 60)h" + (m % 60 > 0 ? String(format: " %02dm", m % 60) : "") : "\(m)m"
    }

    // MARK: Load

    static func load(_ goals: [Goal], states: [UUID: GoalFocus]? = nil, now: Date = .now) -> Int {
        goals.reduce(0) { sum, g in
            let state = states?[g.id] ?? g.focusState
            return sum + ((state == .focus && !g.isCritical) ? g.weeklyTargetMinutes : 0)
        }
    }
}

// MARK: - Capacity meter (README §18.2)

struct CapacityMeter: View {
    let load: Int
    let free: Int
    var freeLabel: String
    var compact = false
    /// Triage before a focus exists: "Your goals ask for…".
    var everything = false

    private var over: Bool { load > free }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(Text(everything ? "Your goals need " : "Your priorities need "))\(Text(CapacityModel.format(load)).foregroundStyle(over ? Glow.bad : Glow.good))\(Text(" a week"))")
                .font(Glow.body(compact ? 13 : 15, weight: .heavy))
            GeometryReader { geo in
                let maxValue = Double(max(load, free, 1)) * 1.1
                let w = geo.size.width
                let loadW = min(Double(load) / maxValue, 1) * w
                let freeX = Double(free) / maxValue * w
                ZStack(alignment: .leading) {
                    Capsule().fill(Glow.paper2)
                    Capsule()
                        .fill(LinearGradient(stops: over ? [
                            .init(color: Color(glowHex: 0x8FD3A8), location: 0),
                            .init(color: Color(glowHex: 0x8FD3A8), location: Double(free) / Double(max(load, 1))),
                            .init(color: Color(glowHex: 0xF0A08F), location: Double(free) / Double(max(load, 1))),
                            .init(color: Color(glowHex: 0xE0574A), location: 1),
                        ] : [
                            .init(color: Color(glowHex: 0xA8EFC9), location: 0),
                            .init(color: Color(glowHex: 0x5FBF8A), location: 1),
                        ], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(loadW, load > 0 ? 6 : 0))
                    RoundedRectangle(cornerRadius: 1.5).fill(Glow.ink)
                        .frame(width: 2.5, height: 22)
                        .offset(x: freeX - 1.25)
                }
                .animation(.easeInOut(duration: 0.35), value: load)
            }
            .frame(height: 12)
            HStack {
                Text(over ? "\(CapacityModel.format(load - free)) more than you had" : "\(CapacityModel.format(free - load)) to spare")
                Spacer()
                Text("▏" + freeLabel)
            }
            .font(Glow.body(11.5, weight: .regular))
            .foregroundStyle(Glow.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Priority ▾" pill (README §18.4): ink-filled for Priority, outlined otherwise.
struct FocusPill: View {
    let state: GoalFocus
    var interactive = true

    var body: some View {
        Text(state.label + (interactive ? " ▾" : ""))
            .font(Glow.body(11.5, weight: .heavy))
            .lineLimit(1)
            .foregroundStyle(state == .focus ? Glow.onInk : state == .alwaysOn ? Glow.bad : Glow.ink)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(state == .focus ? Glow.ink : .clear, in: Capsule())
            .overlay {
                if state != .focus {
                    Capsule().strokeBorder(state == .resting ? Glow.inkDim : Glow.ink.opacity(0.18), lineWidth: 1.5)
                }
            }
    }
}

extension GoalFocus {
    /// One-line description (README §18.4 / prototype STATE_META).
    var detail: String {
        switch self {
        case .focus: "First on Today, with reminders and catch-up"
        case .tickingOver: "Shows up when it fits, no reminders"
        case .resting: "Hidden from Today, history kept"
        case .alwaysOn: "Always on Today, whatever else is going on"
        }
    }
}
