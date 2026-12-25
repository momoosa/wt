//
//  RestDays.swift
//  Momentum — v2 design
//
//  Days off: a holiday, a sick day, a day you just want back. On a rest day nothing
//  is due, nudges stay quiet, goals are never behind, and the week's targets shrink
//  to the days that are left. "Days in a row" carries over a rest day.
//

import SwiftUI
import MomentumKit

@MainActor
@Observable
final class RestDayStore {
    static let shared = RestDayStore()
    private static let key = "v2.restDays"

    /// "yyyy-M-d" keys (CompletionIsland.dayKey).
    private(set) var days: Set<String>

    private init() {
        days = Set(UserDefaults.v2.stringArray(forKey: Self.key) ?? [])
    }

    func isRest(_ date: Date) -> Bool { days.contains(CompletionIsland.dayKey(date)) }

    func set(_ rest: Bool, on date: Date) { set(rest, from: date, to: date) }

    /// Every day from `start` to `end`, both included.
    func set(_ rest: Bool, from start: Date, to end: Date, calendar: Calendar = .current) {
        var next = days
        for key in Self.keys(from: start, to: end, calendar: calendar) {
            if rest { next.insert(key) } else { next.remove(key) }
        }
        save(next)
    }

    /// Upcoming and today's rest days, in order.
    func upcoming(now: Date = .now, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<400).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.filter(isRest)
    }

    /// Drops days over a month old.
    func prune(now: Date = .now, calendar: Calendar = .current) {
        guard let cutoff = calendar.date(byAdding: .day, value: -35, to: now) else { return }
        let keep = Set(Self.keys(from: cutoff, to: calendar.date(byAdding: .day, value: 400, to: now) ?? now, calendar: calendar))
        save(days.intersection(keep))
    }

    private func save(_ next: Set<String>) {
        guard next != days else { return }
        days = next
        UserDefaults.v2.set(Array(days).sorted(), forKey: Self.key)
    }

    nonisolated static func keys(from start: Date, to end: Date, calendar: Calendar) -> [String] {
        var out: [String] = []
        var day = calendar.startOfDay(for: min(start, end))
        let last = calendar.startOfDay(for: max(start, end))
        while day <= last, out.count < 800 {
            let c = calendar.dateComponents([.year, .month, .day], from: day)
            out.append("\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)")
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return out
    }

    /// Weekdays (1 = Sunday) of this week's rest days.
    func restWeekdays(in week: DateInterval, calendar: Calendar = .current) -> Set<Int> {
        Set((0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
            .filter { isRest($0) }
            .map { calendar.component(.weekday, from: $0) })
    }
}

// MARK: - Rules

enum RestDays {
    /// A weekly target shrunk to the days left after `rest` rest days: 150 min a week
    /// with 2 days off is 107 min. Never below one session while any day is left.
    nonisolated static func adjust(_ kind: TargetKind, restDays rest: Int) -> TargetKind {
        let rest = min(max(rest, 0), 7)
        guard rest > 0 else { return kind }
        let share = Double(7 - rest) / 7
        func scaled(_ n: Int) -> Int {
            guard rest < 7, n > 0 else { return 0 }
            return max(1, Int((Double(n) * share).rounded()))
        }
        switch kind {
        case .minutesPerWeek(let n): return .minutesPerWeek(scaled(n))
        case .sessionsPerWeek(let lo, let hi): return .sessionsPerWeek(min: scaled(lo), stretch: max(scaled(hi), scaled(lo)))
        case .mostDays(let perWeek, let m): return .mostDays(perWeek: min(scaled(perWeek), 7 - rest), minutes: m)
        case .daily, .countPerDay, .fixedTime, .opportunistic: return kind
        }
    }

    /// The days a goal can still be judged on: its promoted days, less the rest days.
    nonisolated static func judgedDays(promoted: Set<Int>?, rest: Set<Int>) -> Set<Int>? {
        guard !rest.isEmpty else { return promoted }
        return (promoted ?? Set(1...7)).subtracting(rest)
    }

    /// Run of days with something logged, ending today (or yesterday, if today has
    /// nothing yet). A rest day neither breaks the run nor adds to it.
    nonisolated static func streak(active: Set<Date>, rest: Set<Date>, today: Date, calendar: Calendar) -> Int {
        var run = 0
        var day = today
        var steps = 0
        while steps < 800 {
            steps += 1
            if active.contains(day) { run += 1 }
            else if !rest.contains(day) { break }
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return run
    }
}

// MARK: - Today

struct RestDayCard: View {
    private let store = RestDayStore.shared

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "beach.umbrella")
                .font(Glow.body(15, weight: .bold))
                .foregroundStyle(Glow.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("REST DAY").font(Glow.label(10)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                Text("Nothing's due today, and nothing falls behind. Anything you do is extra.")
                    .font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Button("End rest day") { withAnimation { store.set(false, on: .now) } }
                    .font(Glow.body(13, weight: .heavy)).foregroundStyle(Glow.inkSoft)
                    .buttonStyle(.plain)
                    .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .glowCard(radius: 18)
    }
}

// MARK: - Me → Rest days

struct RestDaysView: View {
    @State private var store = RestDayStore.shared
    @State private var start = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    @State private var end = Calendar.current.date(byAdding: .day, value: 3, to: .now) ?? .now

    private var restToday: Binding<Bool> {
        Binding(get: { store.isRest(.now) }, set: { store.set($0, on: .now) })
    }

    var body: some View {
        List {
            Section {
                Toggle("Rest today", isOn: restToday)
            } footer: {
                Text("Nothing is due, reminders stay quiet, and this week's targets shrink to the days that are left. Days in a row carry over.")
            }

            Section("Plan time off") {
                DatePicker("From", selection: $start, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                DatePicker("To", selection: $end, in: start..., displayedComponents: .date)
                Button("Add rest days") {
                    store.set(true, from: start, to: end)
                }
            }

            let upcoming = store.upcoming()
            if !upcoming.isEmpty {
                Section("Coming up") {
                    ForEach(upcoming, id: \.self) { day in
                        Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .swipeActions {
                                Button("Remove", role: .destructive) { store.set(false, on: day) }
                            }
                            .accessibilityAction(named: "Remove") { store.set(false, on: day) }
                    }
                }
            }
        }
        .navigationTitle("Rest days")
        .onChange(of: start) { _, new in if end < new { end = new } }
        .onAppear { store.prune() }
    }
}
