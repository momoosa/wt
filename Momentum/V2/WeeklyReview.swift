//
//  WeeklyReview.swift
//  Momentum — v2 design
//
//  The week in one card: minutes per goal against last week, the best day, what
//  slipped, and one thing to try. On Today from the evening of the week's last day
//  until midday on the first; a notification brings it up. Me → Your week any time.
//

import SwiftUI
import UserNotifications
import MomentumKit

struct WeeklyReview: Equatable {
    struct Row: Identifiable, Equatable {
        let id: UUID
        let title: String
        let theme: GlowTheme
        let minutes: Int
        let lastWeek: Int
        /// This week's target in minutes, after rest days. nil when it has none.
        let target: Int?

        var fraction: Double? { target.map { Double(minutes) / Double(max($0, 1)) } }
        var met: Bool { target.map { minutes >= $0 } ?? false }
        var slipped: Bool { target.map { $0 > 0 && Double(minutes) < Double($0) * 0.5 } ?? false }
    }

    let week: DateInterval
    let rows: [Row]
    let bestDay: Date?
    let bestDayMinutes: Int
    let restDays: Int

    var total: Int { rows.reduce(0) { $0 + $1.minutes } }
    var lastWeekTotal: Int { rows.reduce(0) { $0 + $1.lastWeek } }
    var slipped: [Row] { rows.filter(\.slipped).sorted { ($0.fraction ?? 0) < ($1.fraction ?? 0) } }
    var isEmpty: Bool { rows.allSatisfy { $0.minutes == 0 && $0.lastWeek == 0 } }
    /// "Week of 15 Dec"
    var key: String { CompletionIsland.dayKey(week.start) }

    /// "+40 min on last week", "Same as last week", nil with no last week.
    var comparison: String? {
        guard lastWeekTotal > 0 else { return nil }
        let d = total - lastWeekTotal
        if abs(d) < 5 { return "About the same as last week" }
        return "\(d > 0 ? "+" : "−")\(Self.duration(abs(d))) on last week"
    }

    /// One thing to try next week.
    var suggestion: String {
        if let worst = slipped.first, let target = worst.target {
            if worst.minutes == 0 {
                return "\(worst.title) got no time this week. Give it a moment, a time or a place, so it comes up when it fits."
            }
            let next = max(5, Int((Double(worst.minutes) * 1.25 / 5).rounded()) * 5)
            if next < target {
                return "\(worst.title) got \(worst.minutes) of \(target) min. Aim for \(next) next week: a target you hit beats one you skip."
            }
        }
        let withTargets = rows.filter { $0.target ?? 0 > 0 }
        if !withTargets.isEmpty, withTargets.allSatisfy(\.met) {
            return "Every goal hit its target. Keep the same plan."
        }
        if let bestDay, bestDayMinutes > 0 {
            return "\(bestDay.formatted(.dateTime.weekday(.wide))) was your best day. Plan what matters most for then."
        }
        return "Pick one goal to put first next week."
    }

    static func duration(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes)\u{00A0}min" }
        let h = minutes / 60, m = minutes % 60
        // No-break spaces keep "1 h" together when it wraps.
        return (m == 0 ? "\(h) h" : "\(h) h \(m) min").replacingOccurrences(of: " ", with: "\u{00A0}")
    }

    // MARK: Build

    static func calendar() -> Calendar {
        var calendar = Calendar.current
        let start = UserDefaults.standard.integer(forKey: "weekStartDay")
        if (1...7).contains(start) { calendar.firstWeekday = start }
        return calendar
    }

    /// The week to show on Today: this one from 17:00 on its last day, last week until
    /// midday on the first day. nil the rest of the time.
    static func dueWeek(now: Date, calendar: Calendar = calendar()) -> DateInterval? {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return nil }
        let hour = calendar.component(.hour, from: now)
        let day = calendar.dateComponents([.day], from: week.start, to: calendar.startOfDay(for: now)).day ?? 0
        if day == 6, hour >= 17 { return week }
        if day == 0, hour < 12, let previous = calendar.date(byAdding: .day, value: -7, to: week.start) {
            return calendar.dateInterval(of: .weekOfYear, for: previous)
        }
        return nil
    }

    @MainActor
    static func build(goals: [Goal], week: DateInterval, now: Date = .now, calendar: Calendar = calendar()) -> WeeklyReview {
        let lastWeek = DateInterval(start: week.start.addingTimeInterval(-7 * 86_400), end: week.start)
        var perDay: [Date: Int] = [:]
        var rows: [Row] = []
        let restDays = RestDayStore.shared.restWeekdays(in: week, calendar: calendar).count
        for goal in goals where goal.status == .active && goal.targetUnit.isTimeBased {
            var minutes = 0, previous = 0
            for s in goal.goalSessions ?? [] {
                guard let start = s.day?.startDate else { continue }
                let m = Int(s.v2Elapsed(now: now) / 60)
                if week.contains(start) {
                    minutes += m
                    perDay[calendar.startOfDay(for: start), default: 0] += m
                } else if lastWeek.contains(start) {
                    previous += m
                }
            }
            let weekly = Int((goal.unifiedWeeklyTarget / 60).rounded())
            let target = weekly > 0 ? Int((Double(weekly) * Double(7 - restDays) / 7).rounded()) : nil
            guard minutes > 0 || previous > 0 || (target ?? 0) > 0 else { continue }
            rows.append(Row(id: goal.id, title: goal.title, theme: goal.glowTheme, minutes: minutes,
                            lastWeek: previous, target: target))
        }
        let best = perDay.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }
        return WeeklyReview(week: week, rows: rows.sorted { $0.minutes > $1.minutes || ($0.minutes == $1.minutes && $0.title < $1.title) },
                            bestDay: best?.key, bestDayMinutes: best?.value ?? 0, restDays: restDays)
    }
}

// MARK: - Seen / notification

enum WeeklyReviewSettings {
    private static let closedKey = "v2.weeklyReviewClosed"
    private static let enabledKey = "v2.weeklyReviewEnabled"
    static let notificationID = "v2-weekly-review"

    static var notificationEnabled: Bool {
        get { UserDefaults.v2.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.v2.set(newValue, forKey: enabledKey) }
    }

    static func isClosed(_ review: WeeklyReview) -> Bool {
        UserDefaults.v2.string(forKey: closedKey) == review.key
    }

    static func close(_ review: WeeklyReview) {
        UserDefaults.v2.set(review.key, forKey: closedKey)
    }

    /// 18:00 on the week's last day. Refreshed whenever the app comes to the front.
    static func schedule(now: Date = .now, calendar: Calendar = WeeklyReview.calendar()) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        guard notificationEnabled, let date = nextDate(after: now, calendar: calendar) else { return }
        let content = UNMutableNotificationContent()
        content.title = "Your week"
        content.body = "How it went, and one thing to try next week."
        content.sound = .default
        let when = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        center.add(UNNotificationRequest(identifier: notificationID, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
    }

    static func nextDate(after now: Date, calendar: Calendar) -> Date? {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now),
              let last = calendar.date(byAdding: .day, value: 6, to: week.start),
              let thisWeek = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: last) else { return nil }
        if thisWeek > now { return thisWeek }
        return calendar.date(byAdding: .day, value: 7, to: thisWeek)
    }
}

// MARK: - Views

/// On Today. Tap for the whole week.
struct WeeklyReviewCard: View {
    let review: WeeklyReview
    var onClose: () -> Void
    @State private var showAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("YOUR WEEK").font(Glow.label(10)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark").font(Glow.body(12, weight: .bold)).foregroundStyle(Glow.inkSoft)
                        .frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close your week")
            }
            WeeklyReviewSummary(review: review, limit: 3)
            Button { showAll = true } label: {
                Text("See the whole week").font(Glow.body(13, weight: .heavy)).foregroundStyle(Glow.onInk)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Glow.ink, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .glowCard(radius: 18)
        .sheet(isPresented: $showAll) {
            NavigationStack { WeeklyReviewView(review: review) }
        }
    }
}

struct WeeklyReviewSummary: View {
    let review: WeeklyReview
    var limit = Int.max

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(WeeklyReview.duration(review.total)) across \(review.rows.filter { $0.minutes > 0 }.count) \(review.rows.filter { $0.minutes > 0 }.count == 1 ? "goal" : "goals")")
                    .font(Glow.heading(22)).foregroundStyle(Glow.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let comparison = review.comparison {
                    Text(comparison).font(Glow.body(13)).foregroundStyle(Glow.inkSoft)
                }
            }
            .accessibilityElement(children: .combine)

            VStack(spacing: 8) {
                ForEach(review.rows.prefix(limit)) { row in
                    WeeklyReviewRow(row: row)
                }
            }

            if let best = review.bestDay, review.bestDayMinutes > 0 {
                Label("Best day: \(best.formatted(.dateTime.weekday(.wide))), \(WeeklyReview.duration(review.bestDayMinutes))",
                      systemImage: "star")
                    .font(Glow.body(13, weight: .bold)).foregroundStyle(Glow.ink)
            }
            if review.restDays > 0 {
                Label("\(review.restDays) rest \(review.restDays == 1 ? "day" : "days"), so targets were smaller",
                      systemImage: "beach.umbrella")
                    .font(Glow.body(13, weight: .bold)).foregroundStyle(Glow.inkSoft)
            }
            Label(review.suggestion, systemImage: "lightbulb")
                .font(Glow.body(13, weight: .bold)).foregroundStyle(Glow.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct WeeklyReviewRow: View {
    let row: WeeklyReview.Row
    @Environment(\.dynamicTypeSize) private var typeSize

    private var detail: String {
        var text = row.target.map { "\(row.minutes) of \($0) min" } ?? WeeklyReview.duration(row.minutes)
        if row.lastWeek > 0 || row.minutes > 0 {
            let d = row.minutes - row.lastWeek
            if row.lastWeek > 0, abs(d) >= 5 { text += d > 0 ? " · up \(d)" : " · down \(-d)" }
        }
        return text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // At accessibility sizes the numbers go under the name instead of beside it.
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                                                      : AnyLayout(HStackLayout(spacing: 8))
            layout {
                HStack(spacing: 8) {
                    Image(systemName: row.theme.symbol).font(Glow.body(11, weight: .bold)).foregroundStyle(row.theme.accent)
                        .accessibilityHidden(true)
                    Text(row.title).font(Glow.body(13.5, weight: .heavy)).foregroundStyle(Glow.ink).lineLimit(2)
                    if row.met {
                        Image(systemName: "checkmark.circle.fill").font(Glow.body(13)).foregroundStyle(Glow.good)
                            .accessibilityHidden(true)
                    }
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                Text(detail).font(Glow.body(12.5)).foregroundStyle(row.slipped ? Glow.bad : Glow.inkSoft)
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            }
            if let fraction = row.fraction {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Glow.paper2)
                        Capsule().fill(row.theme.gradient).frame(width: proxy.size.width * min(max(fraction, 0.02), 1))
                    }
                }
                .frame(height: 6)
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(row.met ? "Target met" : row.slipped ? "Behind" : "")
    }
}

/// The whole week (sheet from the card, or Me → Your week).
struct WeeklyReviewView: View {
    let review: WeeklyReview

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(range).font(Glow.label(10.5)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                if review.isEmpty {
                    Text("Nothing logged yet this week.").font(Glow.body(15)).foregroundStyle(Glow.inkSoft)
                } else {
                    WeeklyReviewSummary(review: review)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Glow.paper.ignoresSafeArea())
        .navigationTitle("Your week")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var range: String {
        let end = review.week.end.addingTimeInterval(-1)
        return "\(review.week.start.formatted(.dateTime.day().month(.abbreviated))) – \(end.formatted(.dateTime.day().month(.abbreviated)))".uppercased()
    }
}
