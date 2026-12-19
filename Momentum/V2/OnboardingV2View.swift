//
//  OnboardingV2View.swift
//  Momentum — v2 design
//
//  README §6.1. Welcome (drifting goal cards) → intro pager whose hero card
//  reshapes between pages and becomes a phone on the last page, where the same
//  three goals re-rank as the moment changes → setup (goal, week slots,
//  four permissions, moments live).
//
//  The pager is driven by one continuous `position` (0…4) that follows the
//  finger; every element's frame is interpolated from it.
//

import SwiftUI
import FamilyControls
import HealthKit
import MomentumKit

struct OnboardingResult {
    var title: String
    var theme: GlowTheme
    var timesPerWeek: Int
    var minutesPerSession: Int
}

struct OnboardingV2View: View {
    let permissions: AppPermissionsViewModel
    var onFinish: (OnboardingResult?) -> Void

    enum Stage { case welcome, intro, setup }
    @State private var stage: Stage = .welcome
    @State private var carried: OnboardingSuggestion?

    var body: some View {
        ZStack {
            switch stage {
            case .welcome:
                WelcomeV2(
                    onPick: { s in carried = s; withAnimation(.easeInOut(duration: 0.4)) { stage = .intro } },
                    onTypeOwn: { carried = nil; withAnimation { stage = .setup } },
                    onHow: { carried = nil; withAnimation(.easeInOut(duration: 0.4)) { stage = .intro } },
                    onSkip: { onFinish(nil) }
                )
                .transition(.opacity)
            case .intro:
                IntroPagerV2(
                    carried: carried,
                    onBack: { withAnimation { stage = .welcome } },
                    onDone: { withAnimation { stage = .setup } }
                )
                .transition(.opacity)
            case .setup:
                SetupV2(carried: carried, permissions: permissions, onFinish: onFinish)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }
}

// MARK: - Suggestions

struct OnboardingSuggestion: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let minutesPerWeek: Int
    let sessions: Int
    let theme: GlowTheme

    static let rails: [[OnboardingSuggestion]] = [
        [.init(name: "Walk", minutesPerWeek: 300, sessions: 5, theme: .move),
         .init(name: "Meditate", minutesPerWeek: 70, sessions: 7, theme: .meditate),
         .init(name: "Run", minutesPerWeek: 90, sessions: 3, theme: .move),
         .init(name: "Journal", minutesPerWeek: 35, sessions: 7, theme: .meditate)],
        [.init(name: "Write", minutesPerWeek: 120, sessions: 4, theme: .create),
         .init(name: "Guitar", minutesPerWeek: 90, sessions: 3, theme: .create),
         .init(name: "Piano", minutesPerWeek: 100, sessions: 5, theme: .create),
         .init(name: "Tidy up", minutesPerWeek: 70, sessions: 7, theme: .chores)],
        [.init(name: "Spanish", minutesPerWeek: 90, sessions: 6, theme: .learn),
         .init(name: "Stretch", minutesPerWeek: 70, sessions: 7, theme: .move),
         .init(name: "Read", minutesPerWeek: 105, sessions: 7, theme: .side),
         .init(name: "Side project", minutesPerWeek: 180, sessions: 3, theme: .side)],
    ]
}

// MARK: - Welcome

private struct WelcomeV2: View {
    var onPick: (OnboardingSuggestion) -> Void
    var onTypeOwn: () -> Void
    var onHow: () -> Void
    var onSkip: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("MOMENTUM").font(Glow.label(10.5)).tracking(1.6).opacity(0.6)
                Text("Welcome to your Momentum").font(Glow.heading(34))
                Text("What do you want to do more of?").font(Glow.body(16)).opacity(0.7)
            }
            .padding(.horizontal, 24)
            .padding(.top, 40)

            TimelineView(.animation(paused: reduceMotion)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                VStack(spacing: 12) {
                    ForEach(OnboardingSuggestion.rails.indices, id: \.self) { row in
                        rail(OnboardingSuggestion.rails[row], offset: reduceMotion ? 0 : CGFloat(t * (row.isMultiple(of: 2) ? 14 : -11)), row: row)
                    }
                }
            }
            .padding(.vertical, 28)

            Button { onPick(OnboardingSuggestion(name: "Run", minutesPerWeek: 90, sessions: 3, theme: .move)) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "figure.run").font(.system(size: 20, weight: .bold))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Run for 30 minutes").font(Glow.heading(18))
                        Text("3 slots · 90 minutes a week").font(Glow.body(13))
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 15, weight: .black))
                }
                .foregroundStyle(.white)
                .padding(18)
                .background(Glow.accent, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)

            HStack(spacing: 4) {
                Text("Tap a card to start with it, or")
                Button("type your own", action: onTypeOwn).fontWeight(.heavy).underline()
            }
            .font(Glow.body(13))
            .opacity(0.75)
            .frame(maxWidth: .infinity)
            .padding(.top, 14)

            Spacer()

            HStack {
                Button("How does this work?", action: onHow).fontWeight(.heavy)
                Spacer()
                Button("Skip", action: onSkip).opacity(0.6)
            }
            .font(Glow.body(15))
            .padding(.horizontal, 24)
            .padding(.bottom, 14)
        }
        .foregroundStyle(.white)
        .background(Color(glowHex: 0x1C1C1E).ignoresSafeArea())   // welcome is always dark
    }

    private func rail(_ items: [OnboardingSuggestion], offset: CGFloat, row: Int) -> some View {
        let cardW: CGFloat = 176, gap: CGFloat = 12
        let period = CGFloat(items.count + 1) * (cardW + gap)
        let x = offset.truncatingRemainder(dividingBy: period)
        return GeometryReader { _ in
            HStack(spacing: gap) {
                ForEach(0..<3, id: \.self) { _ in
                    ForEach(items) { s in
                        Button { onPick(s) } label: { card(s, width: cardW) }.buttonStyle(.plain)
                    }
                    Button(action: onTypeOwn) {
                        Text("Something else")
                            .font(Glow.body(14, weight: .bold))
                            .frame(width: cardW).frame(minHeight: 70)
                            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5])))
                    }
                    .buttonStyle(.plain)
                }
            }
            .offset(x: x - period + CGFloat(row) * 40)
        }
        .frame(minHeight: 70)
    }

    private func card(_ s: OnboardingSuggestion, width: CGFloat) -> some View {
        HStack(spacing: 10) {
            Image(systemName: s.theme.symbol).font(.system(size: 16, weight: .bold))
            VStack(alignment: .leading, spacing: 2) {
                Text(s.name).font(Glow.heading(16))
                Text(minutes(s.minutesPerWeek) + " a week").font(Glow.body(11.5))
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(s.theme.ink)
        .padding(.horizontal, 14)
        .frame(width: width).frame(minHeight: 70)
        .background(s.theme.gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func minutes(_ m: Int) -> String { m >= 60 ? "\(m / 60)h \(String(format: "%02d", m % 60))m" : "\(m)m" }
}

// MARK: - Intro pager

private struct HeroRect {
    var x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, rot: Double, radius: CGFloat
    static func lerp(_ a: HeroRect, _ b: HeroRect, _ t: CGFloat) -> HeroRect {
        HeroRect(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t, w: a.w + (b.w - a.w) * t,
                 h: a.h + (b.h - a.h) * t, rot: a.rot + (b.rot - a.rot) * Double(t), radius: a.radius + (b.radius - a.radius) * t)
    }
}

private struct IntroPagerV2: View {
    let carried: OnboardingSuggestion?
    var onBack: () -> Void
    var onDone: () -> Void

    @State private var position: CGFloat = 0
    @State private var drag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let pages = 5
    /// Hero geometry per page in a 390 × 844 design space (centre x/y, size, tilt, radius).
    private let hero: [HeroRect] = [
        HeroRect(x: 195, y: 330, w: 300, h: 220, rot: -3, radius: 26),
        HeroRect(x: 195, y: 320, w: 280, h: 180, rot: 2, radius: 24),
        HeroRect(x: 195, y: 330, w: 320, h: 230, rot: 0, radius: 22),
        HeroRect(x: 195, y: 320, w: 230, h: 230, rot: 0, radius: 115),
        HeroRect(x: 195, y: 410, w: 190, h: 390, rot: 0, radius: 34),
    ]

    private let copy: [(String, String)] = [
        ("Most goal apps nag at the wrong time.", "Reminders at 09:00, streaks you lose on a busy day."),
        ("Your goals are weekly.", "Momentum plans slots across the week, not a daily checkbox."),
        ("Miss a slot? The week re-plans.", "The minutes move to the next free day. No guilt."),
        ("Start when it fits.", "One tap starts a timer. Momentum counts the minutes."),
        ("Same goals. Different moment. Different order.", "Place, time, weather, your calendar and how you feel decide what's first."),
    ]

    var body: some View {
        GeometryReader { geo in
            let sx = geo.size.width / 390, sy = geo.size.height / 844
            let pos = min(max(position - drag / max(geo.size.width, 1), 0), CGFloat(pages - 1))
            let i = Int(pos.rounded(.down)), t = pos - CGFloat(i)
            let rect = HeroRect.lerp(hero[i], hero[min(i + 1, pages - 1)], t)

            ZStack {
                MorphSky(position: pos)
                    .ignoresSafeArea()

                satellites(pos: pos, sx: sx, sy: sy)

                heroCard(pos: pos)
                    .frame(width: rect.w * sx, height: rect.h * sy)
                    .clipShape(RoundedRectangle(cornerRadius: rect.radius * min(sx, sy), style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: rect.radius * min(sx, sy), style: .continuous)
                            .strokeBorder(Color(glowHex: 0x1C1C1E), lineWidth: max(0, (pos - 3)) * 7)
                    )
                    .shadow(color: Glow.heroShadow, radius: 20, y: 14)
                    .rotationEffect(.degrees(rect.rot))
                    .position(x: rect.x * sx, y: rect.y * sy)

                VStack(spacing: 0) {
                    HStack {
                        Button(action: { position < 0.5 ? onBack() : go(to: Int(position.rounded()) - 1) }) {
                            Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold))
                                .frame(width: 40, height: 40).background(Glow.frost, in: Circle())
                        }
                        Spacer()
                        Button("Skip", action: onDone).font(Glow.body(15, weight: .bold))
                    }
                    .foregroundStyle(Glow.ink)
                    .padding(.horizontal, 20)

                    Spacer()

                    ZStack(alignment: .topLeading) {
                        ForEach(0..<pages, id: \.self) { p in
                            let d = pos - CGFloat(p)
                            VStack(alignment: .leading, spacing: 8) {
                                Text(p == pages - 1 && carried != nil ? "How it works · with your goal" : "HOW IT WORKS")
                                    .font(Glow.label(10.5)).tracking(1.4).opacity(0.6)
                                Text(copy[p].0).font(Glow.heading(28))
                                Text(copy[p].1).font(Glow.body(15)).opacity(0.75)
                            }
                            .offset(x: -d * 70)
                            .opacity(Double(max(0, 1 - abs(d) * 1.6)))
                        }
                    }
                    .foregroundStyle(Glow.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 150, alignment: .top)
                    .padding(.horizontal, 24)

                    HStack(spacing: 6) {
                        ForEach(0..<pages, id: \.self) { p in
                            let near = max(0, 1 - abs(pos - CGFloat(p)))
                            Capsule().fill(Glow.ink.opacity(0.25 + 0.75 * near))
                                .frame(width: 7 + 16 * near, height: 7)
                        }
                        Spacer()
                        Button {
                            if position >= CGFloat(pages - 1) - 0.01 { onDone() } else { go(to: Int(position.rounded()) + 1) }
                        } label: {
                            Text(position >= CGFloat(pages - 1) - 0.01 ? (carried.map { "Plan my \($0.name.lowercased()) week" } ?? "Get started") : "Next")
                                .font(Glow.body(15, weight: .heavy))
                                .foregroundStyle(Glow.onInk)
                                .padding(.horizontal, 22).padding(.vertical, 14)
                                .background(Glow.ink, in: Capsule())
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { drag = $0.translation.width }
                    .onEnded { v in
                        let w = max(geo.size.width, 1)
                        let projected = position - v.predictedEndTranslation.width / w
                        drag = 0
                        position = min(max(position - v.translation.width / w, 0), CGFloat(pages - 1))
                        go(to: Int(projected.rounded()))
                    }
            )
        }
        .onAppear { if carried != nil { position = CGFloat(pages - 1) } }
    }

    private func go(to page: Int) {
        let target = CGFloat(min(max(page, 0), pages - 1))
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .timingCurve(0.25, 1, 0.5, 1, duration: 0.62)) {
            position = target
        }
    }

    // Hero content cross-fades with position.
    @ViewBuilder
    private func heroCard(pos: CGFloat) -> some View {
        ZStack {
            Glow.card
            layer(0, pos) { MissedList() }
            layer(1, pos) { WeeklyGoalCard(goal: carried) }
            layer(2, pos) { ReplanWeek() }
            layer(3, pos) { LiveTimer(theme: carried?.theme ?? .move) }
            layer(4, pos) { RankingPhone(carried: carried) }
        }
    }

    private func layer<Content: View>(_ p: Int, _ pos: CGFloat, @ViewBuilder _ content: () -> Content) -> some View {
        content().opacity(Double(max(0, 1 - abs(pos - CGFloat(p)) * 1.8)))
    }

    // Two chips per page that fly in at different speeds with drift.
    private func satellites(pos: CGFloat, sx: CGFloat, sy: CGFloat) -> some View {
        let chips: [[(String, CGFloat, CGFloat, Double, Bool)]] = [
            [("Streak lost · 12 days", 110, 470, -6, true), ("Reminder · 09:00", 290, 190, 5, false)],
            [("90 min a week", 95, 200, -4, false), ("3 slots", 300, 430, 6, false)],
            [("Wed missed → Thu", 110, 470, -3, true), ("No guilt", 300, 200, 4, false)],
            [("Unlocks Podcasts", 100, 460, -5, false), ("+20 min", 300, 190, 6, false)],
            [("Rain · 18:41", 90, 170, -4, false), ("Home · 45 min free", 300, 640, 5, false)],
        ]
        return ZStack {
            ForEach(0..<pages, id: \.self) { p in
                let d = pos - CGFloat(p)
                ForEach(0..<chips[p].count, id: \.self) { k in
                    let c = chips[p][k]
                    let speed: CGFloat = k == 0 ? 1.6 : 2.2
                    Text(c.0)
                        .font(Glow.body(12.5, weight: .heavy))
                        .foregroundStyle(c.4 ? Glow.onInk : Glow.ink)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(c.4 ? AnyShapeStyle(Glow.bad) : AnyShapeStyle(Glow.card), in: Capsule())
                        .shadow(color: Glow.cardShadow, radius: 4, y: 2)
                        .rotationEffect(.degrees(c.3 + Double(d) * 12))
                        .position(x: (c.1 - d * 160 * speed) * sx, y: (c.2 + d * 60) * sy)
                        .opacity(Double(max(0, 1 - abs(d) * 1.4)))
                }
            }
        }
    }
}

// MARK: Hero contents

private struct MissedList: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach([("Morning run", "0 of 3 this week"), ("Spanish", "Streak lost · 12 days"), ("Guitar practice", "Overdue since Monday")], id: \.0) { row in
                HStack {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Glow.bad)
                    VStack(alignment: .leading) {
                        Text(row.0).font(Glow.body(14, weight: .bold))
                        Text(row.1).font(Glow.body(12)).foregroundStyle(Glow.bad)
                    }
                }
            }
        }
        .foregroundStyle(Glow.ink)
        .padding(20)
    }
}

private struct WeeklyGoalCard: View {
    let goal: OnboardingSuggestion?
    var body: some View {
        let g = goal ?? OnboardingSuggestion(name: "Run", minutesPerWeek: 90, sessions: 3, theme: .move)
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: g.theme.symbol).font(.system(size: 22, weight: .bold))
            Text(g.name).font(Glow.heading(26))
            Text("\(g.minutesPerWeek) min a week · \(g.sessions) slots").font(Glow.body(14, weight: .bold))
            GlowPaceBar(fraction: 0.33, fill: g.theme.ink)
        }
        .foregroundStyle(g.theme.ink)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(g.theme.gradient)
    }
}

private struct ReplanWeek: View {
    @State private var moved = false
    var body: some View {
        let days = ["M", "T", "W", "T", "F", "S", "S"]
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(0..<7, id: \.self) { d in
                VStack(spacing: 6) {
                    let slot = d == 0 || (moved ? d == 3 : d == 2) || d == 5
                    RoundedRectangle(cornerRadius: 6)
                        .fill(slot ? AnyShapeStyle(GlowTheme.move.gradient) : AnyShapeStyle(Glow.paper2))
                        .frame(height: slot ? 90 : 30)
                        .overlay {
                            if d == 2 && moved {
                                Image(systemName: "xmark").font(.system(size: 11, weight: .black)).foregroundStyle(Glow.bad)
                            }
                        }
                    Text(days[d]).font(Glow.label(10)).foregroundStyle(Glow.inkSoft)
                }
            }
        }
        .padding(20)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { moved.toggle() }
            }
        }
    }
}

private struct LiveTimer: View {
    let theme: GlowTheme
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let s = 724 + Int(ctx.date.timeIntervalSinceReferenceDate) % 600
            VStack(spacing: 4) {
                Text(String(format: "%d:%02d", s / 60, s % 60)).font(.system(size: 40, weight: .heavy)).monospacedDigit()
                    .tickingNumbers(s)
                Text("of 20 min").font(Glow.body(13, weight: .bold)).opacity(0.7)
            }
            .foregroundStyle(theme.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.gradient)
        }
    }
}

// MARK: The morph — phone with re-ranking goals

private struct MorphMoment {
    let type: String, time: String, place: String, name: String
    let order: [Int]
    let sky: [Color]
}

private let morphMoments: [MorphMoment] = [
    .init(type: "TIME OF DAY", time: "06:40", place: "Home · dry", name: "Before the house wakes", order: [0, 2, 1],
          sky: [Color(glowHex: 0xFFD9C2), Color(glowHex: 0xFCE8DA)]),
    .init(type: "FOCUS", time: "12:35", place: "Desk · Work Focus", name: "Lunch break", order: [2, 0, 1],
          sky: [Color(glowHex: 0xCFE3FA), Color(glowHex: 0xE6EFFA)]),
    .init(type: "LOCATION", time: "17:05", place: "Home · 45 min free", name: "You just got home", order: [1, 2, 0],
          sky: [Color(glowHex: 0xFFC7A8), Color(glowHex: 0xF6D8E4)]),
    .init(type: "WEATHER", time: "18:41", place: "Rain until 21:00", name: "Rainy evening at home", order: [2, 1, 0],
          sky: [Color(glowHex: 0xB9C4D6), Color(glowHex: 0xDCE2EC)]),
    .init(type: "HOW YOU FEEL", time: "21:30", place: "Drained · 20 min", name: "Wind down", order: [1, 0, 2],
          sky: [Color(glowHex: 0xC9C6EE), Color(glowHex: 0xE2E0F5)]),
]

private struct MorphSky: View {
    let position: CGFloat
    var body: some View {
        TimelineView(.periodic(from: .now, by: 2.4)) { ctx in
            let idx = Int(ctx.date.timeIntervalSinceReferenceDate / 2.4) % morphMoments.count
            let onLast = max(0, position - 3)
            ZStack {
                Glow.paper
                LinearGradient(colors: morphMoments[idx].sky + [Glow.paper], startPoint: .top, endPoint: .bottom)
                    .opacity(Double(onLast))
                    .animation(.easeInOut(duration: 0.9), value: idx)
            }
        }
    }
}

private struct RankingPhone: View {
    let carried: OnboardingSuggestion?

    private var trio: [(String, GlowTheme, Bool)] {
        let base: [(String, GlowTheme, Bool)] = [
            ("Morning run", .move, false),
            ("Guitar practice", .create, false),
            ("Kitchen ten minutes", .chores, false),
        ]
        return base.enumerated().map { i, g in
            if i == 0, let c = carried { return (c.name, c.theme, true) }
            return g
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2.4)) { ctx in
            let idx = Int(ctx.date.timeIntervalSinceReferenceDate / 2.4) % morphMoments.count
            let m = morphMoments[idx]
            VStack(alignment: .leading, spacing: 8) {
                Text(m.type).font(Glow.label(8)).tracking(1.2).opacity(0.6)
                Text(m.time).font(Glow.text(26, weight: .heavy)).monospacedDigit()
                Text(m.name).font(Glow.heading(13)).lineLimit(1)
                Text(m.place).font(Glow.body(10)).opacity(0.7).lineLimit(1)
                ForEach(m.order, id: \.self) { gi in
                    let g = trio[gi]
                    let first = gi == m.order.first
                    HStack(spacing: 6) {
                        Image(systemName: g.1.symbol).font(.system(size: first ? 12 : 10, weight: .bold))
                        Text(g.0).font(Glow.body(first ? 12.5 : 11, weight: .heavy)).lineLimit(1)
                        Spacer(minLength: 0)
                        if g.2 {
                            Text("YOURS").font(Glow.label(7)).padding(.horizontal, 4).padding(.vertical, 2)
                                .background(.white.opacity(0.7), in: Capsule())
                        }
                        if first { Image(systemName: "play.fill").font(.system(size: 10, weight: .black)) }
                    }
                    .foregroundStyle(first ? g.1.ink : Glow.ink)
                    .padding(.horizontal, 10)
                    .frame(height: first ? 58 : 36)
                    .background(first ? AnyShapeStyle(g.1.gradient) : AnyShapeStyle(Glow.paper),
                                in: RoundedRectangle(cornerRadius: first ? 14 : 10, style: .continuous))
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Glow.ink)
            .padding(.horizontal, 12)
            .padding(.top, 30)
            .animation(.spring(response: 0.55, dampingFraction: 0.82), value: idx)
        }
    }
}

// MARK: - Setup

private struct SetupV2: View {
    let carried: OnboardingSuggestion?
    let permissions: AppPermissionsViewModel
    var onFinish: (OnboardingResult?) -> Void

    @State private var step = 0
    @State private var title = ""
    @State private var timesPerWeek = 3
    @State private var minutes = 30
    @State private var missedDay: Int?
    @State private var location = true
    @State private var calendar = true
    @State private var weather = true
    @State private var health = false
    @State private var notifications = true
    @State private var pickingApps = false
    @State private var appsDraft = FamilyActivitySelection()
    @State private var appsChosen = false

    private let total = 5
    private var theme: GlowTheme {
        carried?.theme ?? GlowTheme.infer(tagTitle: nil, themeID: nil, goalTitle: title)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                ForEach(0..<total, id: \.self) { i in
                    Capsule().fill(i <= step ? Glow.ink : Glow.paper2).frame(height: 4)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch step {
                    case 0: goalStep
                    case 1: slotsStep
                    case 2: permissionsStep
                    case 3: appsStep
                    default: liveStep
                    }
                }
                .padding(24)
            }

            HStack {
                if step > 0 {
                    Button("Back") { withAnimation { step -= 1 } }.font(Glow.body(15, weight: .bold)).foregroundStyle(Glow.inkSoft)
                }
                Spacer()
                Button(action: next) {
                    Text(ctaTitle)
                        .font(Glow.body(16, weight: .heavy))
                        .foregroundStyle(step == total - 1 ? Color.white : Glow.onInk)
                        .padding(.horizontal, 26).padding(.vertical, 15)
                        .background(step == total - 1 ? AnyShapeStyle(Glow.accent) : AnyShapeStyle(Glow.ink), in: Capsule())
                }
                .disabled(step == 0 && title.trimmingCharacters(in: .whitespaces).isEmpty)
                .opacity(step == 0 && title.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .foregroundStyle(Glow.ink)
        .background(Glow.paper.ignoresSafeArea())
        .onAppear {
            if let c = carried {
                title = c.name
                timesPerWeek = c.sessions
                minutes = max(5, c.minutesPerWeek / max(c.sessions, 1))
            }
        }
    }

    private var ctaTitle: String {
        switch step {
        case 0: return "Continue"
        case 1: return "Looks good"
        case 2:
            let on = [location, calendar, weather, health].filter { $0 }.count
            return on == 4 ? "Suggest my moments" : "Continue with \(on) of 4"
        case 3: return appsChosen ? "Continue" : "Skip for now"
        default: return "Go to Today"
        }
    }

    private func next() {
        if step == 2 { requestPermissions() }
        if step == total - 1 {
            UserDefaults.v2.set(true, forKey: V2Keys.onboardingDone)
            onFinish(OnboardingResult(title: title.trimmingCharacters(in: .whitespaces), theme: theme,
                                      timesPerWeek: timesPerWeek, minutesPerSession: minutes))
            return
        }
        withAnimation(.easeInOut(duration: 0.3)) { step += 1 }
    }

    // Step 1
    private var goalStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What do you want to do more of?").font(Glow.heading(28))
            TextField("e.g. Guitar practice", text: $title)
                .font(Glow.heading(20))
                .padding(16)
                .glowCard(radius: 16)
            FlowLayoutV2(spacing: 8) {
                ForEach(OnboardingSuggestion.rails.flatMap { $0 }) { s in
                    Button { title = s.name; timesPerWeek = s.sessions; minutes = max(5, s.minutesPerWeek / s.sessions) } label: {
                        GlowChip(text: s.name, systemImage: s.theme.symbol, foreground: s.theme.accent, background: s.theme.tint)
                    }
                    .buttonStyle(.plain)
                }
            }
            Stepper("\(timesPerWeek) times a week", value: $timesPerWeek, in: 1...7)
                .font(Glow.body(16, weight: .bold))
            Stepper("\(minutes) minutes each", value: $minutes, in: 5...120, step: 5)
                .font(Glow.body(16, weight: .bold))
            Text("That's \(timesPerWeek * minutes) minutes a week.").font(Glow.body(14)).foregroundStyle(Glow.inkSoft)
        }
    }

    // Step 2 — tap a slot to miss it; it moves to the next free day.
    private var slots: [Int] {
        let base: [Int] = {
            let spread: [[Int]] = [[3], [1, 4], [0, 2, 4], [0, 2, 4, 6], [0, 1, 2, 3, 4], [0, 1, 2, 3, 4, 5], Array(0..<7)]
            return spread[min(max(timesPerWeek, 1), 7) - 1]
        }()
        guard let missed = missedDay, base.contains(missed) else { return base }
        var result = base.filter { $0 != missed }
        if let free = ((missed + 1)..<7).first(where: { !base.contains($0) }) { result.append(free) }
        return result.sorted()
    }

    private var slotsStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your week, in slots").font(Glow.heading(28))
            Text("Tap a slot to miss it and watch it move.").font(Glow.body(15)).foregroundStyle(Glow.inkSoft)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0..<7, id: \.self) { d in
                    let on = slots.contains(d)
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(on ? AnyShapeStyle(theme.gradient) : AnyShapeStyle(Glow.paper2))
                            .frame(height: on ? 120 : 40)
                            .overlay(alignment: .top) {
                                if on { Text("\(minutes)m").font(Glow.label(10)).foregroundStyle(theme.ink).padding(.top, 8) }
                            }
                            .onTapGesture {
                                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { missedDay = on ? d : nil }
                            }
                        Text(["M", "T", "W", "T", "F", "S", "S"][d]).font(Glow.label(11)).foregroundStyle(Glow.inkSoft)
                    }
                }
            }
            .frame(height: 160, alignment: .bottom)
            if missedDay != nil {
                Text("Missed — moved to the next free day. Still \(timesPerWeek * minutes) minutes this week.")
                    .font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.good)
            }
        }
    }

    // Step 3 — four permissions, four reasons.
    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Four permissions, four reasons.").font(Glow.heading(28))
            perm("Location", "location.fill", "To know when you're home, at your desk or at the gym.", "“You just got home”", $location)
            perm("Calendar", "calendar", "Free gaps between meetings. Times only, never titles.", "“45 minutes free, nothing after”", $calendar)
            perm("Weather", "cloud.sun.fill", "Dry evenings for a walk, rainy ones for chores.", "“Dry until 21:00”", $weather)
            perm("Apple Health", "heart.fill", "Exercise minutes and bedtime, read-only.", "“Rings are low today”", $health)
            Text(footnote).font(Glow.body(12.5)).foregroundStyle(Glow.inkSoft)
            Divider()
            Toggle(isOn: $notifications) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Notifications").font(Glow.body(15, weight: .bold))
                    Text("One quiet nudge when a moment lands. Never guilt.").font(Glow.body(12.5)).foregroundStyle(Glow.inkSoft)
                }
            }
        }
    }

    private var footnote: String {
        var lost: [String] = []
        if !location { lost.append("place moments") }
        if !calendar { lost.append("free-gap moments") }
        if !weather { lost.append("weather moments") }
        if !health { lost.append("activity and bedtime moments") }
        return lost.isEmpty ? "Everything on. You can change any of these in Me." : "Without these you'll lose \(lost.joined(separator: ", ")). Time-of-day moments always work."
    }

    private func perm(_ title: String, _ symbol: String, _ reason: String, _ example: String, _ on: Binding<Bool>) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(theme.accent)
                .frame(width: 34, height: 34).background(theme.tint, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Glow.body(15, weight: .bold))
                Text(reason).font(Glow.body(12.5)).foregroundStyle(Glow.inkSoft)
                Text(example).font(Glow.body(12.5, weight: .bold))
                    .strikethrough(!on.wrappedValue)
                    .foregroundStyle(on.wrappedValue ? theme.accent : Glow.inkDim)
            }
            Spacer()
            Toggle(title, isOn: on).labelsHidden().tint(theme.control)
        }
        .padding(14)
        .glowCard(radius: 16)
    }

    private func requestPermissions() {
        Task {
            if location || weather { await permissions.request(.location) }
            if calendar { await permissions.request(.calendar) }
            if notifications { await permissions.request(.notifications) }
            if health, HKHealthStore.isHealthDataAvailable() {
                let types: Set<HKObjectType> = [HKQuantityType(.appleExerciseTime), HKCategoryType(.sleepAnalysis)]
                try? await HKHealthStore().requestAuthorization(toShare: [], read: types)
            }
        }
    }

    // Step 4 — optional: lock distracting apps until there's been time for the goal.
    private var appsStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Earn your apps").font(Glow.heading(28))
                Text("Optional. Momentum can keep distracting apps closed until you've made time for \(title.isEmpty ? "your goal" : title).")
                    .font(Glow.body(15)).foregroundStyle(Glow.inkSoft)
            }
            ScreenTimeExplainerPoints(theme: theme)
                .padding(16)
                .glowCard(radius: 18)
            if appsChosen {
                Label("\(PairedAppsManager.shared.summary(for: theme)) open during \(theme.displayName.lowercased()) sessions",
                      systemImage: "checkmark.circle.fill")
                    .font(Glow.body(14, weight: .bold))
                    .foregroundStyle(theme.accent)
            }
            Button {
                Task {
                    if !ScreenTimeManager.shared.isAuthorized { try? await ScreenTimeManager.shared.requestAuthorization() }
                    guard ScreenTimeManager.shared.isAuthorized else { return }
                    appsDraft = PairedAppsManager.shared.selection(for: theme)
                    pickingApps = true
                }
            } label: {
                Label(appsChosen ? "Change apps" : "Choose apps", systemImage: "apps.iphone")
                    .font(Glow.body(15, weight: .heavy))
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(theme.tint, in: Capsule())
            }
            .buttonStyle(.plain)
            Text("iOS asks for Screen Time access first. You can set this up later in Me → Paired apps.")
                .font(Glow.body(12.5)).foregroundStyle(Glow.inkSoft)
        }
        .familyActivityPicker(isPresented: $pickingApps, selection: $appsDraft)
        .onChange(of: pickingApps) { _, open in
            guard !open else { return }
            PairedAppsManager.shared.setSelection(appsDraft, for: theme)
            appsChosen = PairedAppsManager.shared.hasPairing(for: theme)
        }
    }

    // Step 5
    private var liveStep: some View {
        let suggested = MomentStore.starterMoments().filter { $0.includedThemes.contains(theme.momentTheme) }
        return VStack(alignment: .leading, spacing: 14) {
            Text("Your moments are live").font(Glow.heading(28))
            Text("\(title) will show up when one of these lands. Edit them any time in Goals → Moments.")
                .font(Glow.body(15)).foregroundStyle(Glow.inkSoft)
            ForEach(suggested.isEmpty ? Array(MomentStore.starterMoments().prefix(2)) : suggested) { m in
                HStack(spacing: 12) {
                    Image(systemName: m.conditions.first?.symbol ?? "sparkles")
                        .frame(width: 34, height: 34).background(theme.tint, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.name).font(Glow.body(15, weight: .bold))
                        Text(m.summary).font(Glow.body(12.5)).foregroundStyle(Glow.inkSoft)
                    }
                    Spacer()
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.accent)
                }
                .padding(14)
                .glowCard(radius: 16)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Better than last week").font(Glow.heading(18))
                Text("This week: \(timesPerWeek) × \(minutes) min = \(timesPerWeek * minutes) min planned.")
                    .font(Glow.body(14)).foregroundStyle(Glow.inkSoft)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.tint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}
