//
//  RecapV2View.swift
//  Momentum — v2 design
//
//  README §6.2 + §8. Full screen only on the first app-icon open of the
//  morning when yesterday changed today's plan; otherwise a banner on Today
//  until midday. Action launches go straight to the intent.
//

import SwiftUI
import MomentumKit

struct RecapData {
    struct Item: Identifiable {
        var id: UUID { goalID }
        let goalID: UUID
        let title: String
        let theme: GlowTheme
        let done: Bool
    }

    let yesterday: [Item]
    let plan: [GoalSession]
    let missedLeading: GoalSession?

    var doneCount: Int { yesterday.filter(\.done).count }
    var planChanged: Bool { missedLeading != nil }
    var isEmpty: Bool { yesterday.isEmpty }

    @MainActor
    static func build(goals: [Goal], todaySessions: [GoalSession], now: Date = .now) -> RecapData {
        let cal = Calendar.current
        guard let y = cal.date(byAdding: .day, value: -1, to: now) else {
            return RecapData(yesterday: [], plan: [], missedLeading: nil)
        }
        var items: [Item] = []
        for goal in goals where goal.status == .active {
            guard let s = (goal.goalSessions ?? []).first(where: { cal.isDate($0.day?.startDate ?? .distantPast, inSameDayAs: y) }) else { continue }
            // Only goals that were actually on yesterday's plan.
            guard goal.isScheduledDay(cal.component(.weekday, from: y)) || s.elapsedTime > 0 || s.markedComplete else { continue }
            items.append(Item(goalID: goal.id, title: goal.title, theme: goal.glowTheme, done: s.v2IsDone))
        }
        let missed = Set(items.filter { !$0.done }.map(\.goalID))
        let plan = Array(todaySessions.filter { !$0.v2IsDone }.prefix(3))
        let leading = plan.first { missed.contains($0.goal?.id ?? UUID()) }
        return RecapData(yesterday: items, plan: plan, missedLeading: leading)
    }
}

struct RecapV2View: View {
    let data: RecapData
    var onStartDay: () -> Void
    var onAdjust: () -> Void

    private var weekday: String { Date.now.formatted(.dateTime.weekday(.wide)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("\(weekday) · good morning".uppercased()).font(Glow.label(10.5)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                Text("Yesterday you finished \(data.doneCount) of \(data.yesterday.count).")
                    .font(Glow.heading(32))
                Text(coaching).font(Glow.body(15)).foregroundStyle(Glow.inkSoft)

                HStack(spacing: 8) {
                    ForEach(data.yesterday.prefix(6)) { item in
                        Image(systemName: item.done ? "checkmark" : "xmark")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(item.done ? item.theme.ink : Glow.bad)
                            .frame(width: 38, height: 38)
                            .background(item.done ? AnyShapeStyle(item.theme.gradient) : AnyShapeStyle(Color.white),
                                        in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(item.done ? .clear : Glow.bad.opacity(0.4), lineWidth: 1.5))
                    }
                    if let missed = data.missedLeading {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Missed: \(missed.title)").font(Glow.body(13, weight: .heavy)).lineLimit(2)
                            Text("Now today's first pick ↓").font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                        }
                        .padding(.leading, 4)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glowCard()

                GlowSectionLabel(text: "Today's plan").padding(.top, 4)
                VStack(spacing: 8) {
                    ForEach(Array(data.plan.enumerated()), id: \.element.id) { index, session in
                        planRow(session, highlighted: index == 0 && data.missedLeading?.id == session.id)
                    }
                }

                Button(action: onStartDay) {
                    Text("START MY DAY").tracking(1.2)
                        .font(Glow.heading(16))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Glow.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 6)

                Button("Adjust the plan", action: onAdjust)
                    .font(Glow.body(14, weight: .bold))
                    .foregroundStyle(Glow.inkSoft)
                    .frame(maxWidth: .infinity)
            }
            .padding(22)
            .padding(.top, 20)
        }
        .background(Glow.paper.ignoresSafeArea())
    }

    private var coaching: String {
        if let missed = data.missedLeading {
            return "\(missed.title) slipped, so here's today set up to fix it."
        }
        if data.doneCount == data.yesterday.count { return "Everything done. Today keeps the same rhythm." }
        return "Today's plan has room for what's left."
    }

    private func planRow(_ s: GoalSession, highlighted: Bool) -> some View {
        let theme = s.glowTheme
        return HStack(spacing: 12) {
            GlowGlyphTile(symbol: s.goal?.glowSymbol ?? theme.symbol, theme: theme, size: 36, onGradient: highlighted)
            VStack(alignment: .leading, spacing: 3) {
                if highlighted { CatchUpTag() }
                Text(s.title).font(Glow.heading(16))
                if let reason = highlighted ? "Missed yesterday, so it leads today." : s.v2Reason {
                    Text(reason).font(Glow.body(12.5)).opacity(0.8).lineLimit(2)
                }
            }
            Spacer()
            if let len = s.v2LengthText { Text(len).font(Glow.body(13, weight: .heavy)) }
        }
        .foregroundStyle(highlighted ? theme.ink : Glow.ink)
        .padding(14)
        .background(highlighted ? AnyShapeStyle(theme.gradient) : AnyShapeStyle(Color.white),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Glow.cardShadow, radius: 3, y: 1)
    }
}

/// Banner on Today: "Yesterday 3 of 4 · Guitar leads today ›"
struct RecapBannerV2: View {
    let data: RecapData
    var onOpen: () -> Void
    var onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sun.max.fill").foregroundStyle(Color(glowHex: 0xED7A9C))
            Button(action: onOpen) {
                HStack(spacing: 4) {
                    Text("Yesterday \(data.doneCount) of \(data.yesterday.count)")
                        .font(Glow.body(13, weight: .heavy))
                    if let lead = data.missedLeading {
                        Text("· \(lead.title) leads today").font(Glow.body(13)).lineLimit(1)
                    }
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .black))
                }
                .foregroundStyle(Glow.ink)
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Glow.inkSoft)
            }
            .accessibilityLabel("Hide recap")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .glassEffect(.regular, in: Capsule())
    }
}

/// Decides and remembers recap presentation for the day.
@MainActor
enum RecapCoordinator {
    static func presentation(data: RecapData, source: LaunchSource, now: Date = .now) -> RecapPresentation {
        guard !data.isEmpty else { return .none }
        let today = dayKey(now)
        let shown = UserDefaults.v2.string(forKey: V2Keys.recapShownDay) == today
        let justOnboarded = !UserDefaults.v2.bool(forKey: V2Keys.onboardingDone)
        let result = RecapPolicy.presentation(source: source, now: now, mode: V2Settings.recapMode,
                                              planChanged: data.planChanged, fullScreenShownToday: shown,
                                              justOnboarded: justOnboarded)
        // An action launch uses up the day's full-screen recap.
        if result == .fullScreen || [.notificationAction, .widget, .liveActivity].contains(source) {
            UserDefaults.v2.set(today, forKey: V2Keys.recapShownDay)
        }
        return result
    }

    static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
}
