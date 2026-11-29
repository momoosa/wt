//
//  TodayV3View.swift
//  Momentum — v2 design
//
//  README §6.3. Moment header → day strip → hero (rank 1) → two compact cards
//  (ranks 2–3) → "Waiting on a moment" rows → done today. Planner bar sits
//  above the tab bar. Ranking comes from the existing recommender: sessions are
//  shown in the order they arrive.
//

import SwiftUI
import MomentumKit

struct TodayV3View: View {
    /// Today's sessions, already ranked (ContentView's filtered list).
    let sessions: [GoalSession]
    let activeSessionID: UUID?
    var weatherText: String?
    var weatherSymbol: String?
    var placeText: String?
    var weatherCondition: WeatherCondition? = nil
    var recap: RecapData? = nil
    var onPlay: (GoalSession) -> Void
    var onOpen: (GoalSession) -> Void
    var onPlanner: () -> Void
    var onNewGoal: () -> Void = {}
    var onOpenRecap: () -> Void = {}
    var onCloseRecap: () -> Void = {}

    @State private var dayStrip = DayStripModel()
    @State private var momentStore = MomentStore.shared
    @Environment(\.scenePhase) private var scenePhase

    private var context: MomentContext {
        V2Ranking.context(now: .now, dayStrip: dayStrip, weatherCondition: weatherCondition, sessions: sessions)
    }
    private var open: [GoalSession] {
        V2Ranking.order(sessions.filter { !$0.v2IsDone }, context: context)
    }
    private var done: [GoalSession] { sessions.filter(\.v2IsDone) }
    private var ranked: [GoalSession] { Array(open.prefix(3)) }
    private var waiting: [GoalSession] { Array(open.dropFirst(3)) }

    private var activeMomentName: String? {
        momentStore.moments.first { $0.isActive(in: context) }?.name
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let now = timeline.date
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let recap, !recap.isEmpty {
                        RecapBannerV2(data: recap, onOpen: onOpenRecap, onClose: onCloseRecap)
                            .padding(.top, 6)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    MomentHeader(
                        now: now,
                        placeText: placeText,
                        weatherText: weatherText,
                        weatherSymbol: weatherSymbol,
                        chips: ranked.first?.v2ReasonChips ?? [],
                        momentName: activeMomentName,
                        onNewGoal: onNewGoal
                    )

                    DayStripView(
                        model: dayStrip,
                        now: now,
                        rankedThemes: ranked.map(\.glowTheme),
                        fitsNow: ranked.first?.title
                    )

                    if let hero = ranked.first {
                        HeroCard(session: hero, isRunning: hero.id == activeSessionID,
                                 onPlay: { onPlay(hero) })
                            .onTapGesture { onOpen(hero) }
                            .transition(.scale(scale: 0.96).combined(with: .opacity))
                    }

                    if ranked.count > 1 {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(Array(ranked.dropFirst().enumerated()), id: \.element.id) { offset, session in
                                CompactCard(session: session, rank: offset + 2,
                                            isRunning: session.id == activeSessionID,
                                            onPlay: { onPlay(session) })
                                    .onTapGesture { onOpen(session) }
                            }
                            if ranked.count == 2 { Color.clear.frame(maxWidth: .infinity) }
                        }
                    }

                    if !waiting.isEmpty {
                        GlowSectionLabel(text: "Waiting on a moment").padding(.top, 6)
                        VStack(spacing: 8) {
                            ForEach(waiting) { session in
                                WaitingRow(session: session, isRunning: session.id == activeSessionID,
                                           waitingReason: V2Ranking.waitingReason(for: session, context: context),
                                           onPlay: { onPlay(session) })
                                    .onTapGesture { onOpen(session) }
                            }
                        }
                    }

                    if !done.isEmpty {
                        GlowSectionLabel(text: "Done today").padding(.top, 6)
                        VStack(spacing: 8) {
                            ForEach(done) { session in
                                DoneRow(session: session).onTapGesture { onOpen(session) }
                            }
                        }
                    }

                    if open.isEmpty && done.isEmpty {
                        EmptyToday()
                    } else {
                        Text("Nothing else fits right now. Momentum stays quiet until a moment does.")
                            .font(Glow.body(12.5))
                            .foregroundStyle(Glow.inkSoft)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .animation(.spring(response: 0.45, dampingFraction: 0.86), value: open.map(\.id))
            }
            .background(alignment: .top) { SkyBackground(now: now) }
            .background(Glow.paper.ignoresSafeArea())
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            PlannerBar(weatherText: weatherText, weatherSymbol: weatherSymbol, action: onPlanner)
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
        }
        .task { dayStrip.load() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { dayStrip.load() }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - Header

private struct MomentHeader: View {
    let now: Date
    var placeText: String?
    var weatherText: String?
    var weatherSymbol: String?
    var chips: [String]
    var momentName: String? = nil
    var onNewGoal: () -> Void = {}

    private var part: (pill: String, name: String) {
        let hour = Calendar.current.component(.hour, from: now)
        let weekday = now.formatted(.dateTime.weekday(.wide))
        switch hour {
        case 5..<12: return ("MORNING", "\(weekday) morning")
        case 12..<14: return ("MIDDAY", "\(weekday) lunchtime")
        case 14..<18: return ("AFTERNOON", "\(weekday) afternoon")
        case 18..<22: return ("EVENING", "\(weekday) evening")
        default: return ("NIGHT", "Winding down")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(part.pill)
                    .font(Glow.label(10))
                    .tracking(1.4)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(.white.opacity(0.6), in: Capsule())
                    .foregroundStyle(Glow.ink)
                Spacer()
                Button(action: onNewGoal) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Glow.accent, in: Circle())
                }
                .accessibilityLabel("New goal")
            }

            Text(now.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 46, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(Glow.ink)
                .padding(.top, 4)

            HStack(spacing: 6) {
                if let weatherSymbol { Image(systemName: weatherSymbol) }
                Text([placeText, weatherText].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
            }
            .font(Glow.body(13.5))
            .foregroundStyle(Glow.ink.opacity(0.7))

            Text(momentName ?? part.name)
                .font(Glow.heading(22))
                .foregroundStyle(Glow.ink)
                .padding(.top, 2)

            if !chips.isEmpty {
                HStack(spacing: 6) {
                    ForEach(chips, id: \.self) { GlowChip(text: $0) }
                }
                .padding(.top, 2)
            }
        }
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
    }
}

private struct SkyBackground: View {
    let now: Date

    private var colors: [Color] {
        switch Calendar.current.component(.hour, from: now) {
        case 5..<9: [Color(glowHex: 0xFFD9C2), Color(glowHex: 0xFCE8DA)]
        case 9..<17: [Color(glowHex: 0xCFE3FA), Color(glowHex: 0xE6EFFA)]
        case 17..<20: [Color(glowHex: 0xFFC7A8), Color(glowHex: 0xF6D8E4)]
        default: [Color(glowHex: 0xC9C6EE), Color(glowHex: 0xE2E0F5)]
        }
    }

    var body: some View {
        LinearGradient(colors: colors + [Glow.paper], startPoint: .top, endPoint: .bottom)
            .frame(height: 520)
            .frame(maxWidth: .infinity)
            .background(Glow.paper)
            .ignoresSafeArea(edges: .top)
    }
}

// MARK: - Cards

private struct HeroCard: View {
    let session: GoalSession
    let isRunning: Bool
    let onPlay: () -> Void

    var body: some View {
        let theme = session.glowTheme
        let pace = session.goal?.weeklyPace()
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("1 · BEST RIGHT NOW")
                    .font(Glow.label(10)).tracking(1.4)
                if pace?.isBehind == true { CatchUpTag() }
                Spacer()
                if let length = session.v2LengthText {
                    Text(length).font(Glow.body(13, weight: .heavy))
                }
            }
            .foregroundStyle(theme.ink)

            Text(session.title)
                .font(Glow.heading(26))
                .foregroundStyle(theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            if !session.v2ReasonChips.isEmpty {
                HStack(spacing: 6) {
                    ForEach(session.v2ReasonChips, id: \.self) {
                        GlowChip(text: $0, foreground: theme.ink)
                    }
                }
            }

            if session.goal?.screenTimeBlockingEnabled == true {
                GlowChip(text: "Unlocks your blocked apps", systemImage: "key.fill",
                         foreground: theme.ink, background: .white.opacity(0.35))
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 14) {
                if let pace {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(pace.summary) this week")
                            Spacer()
                            Text("\(pace.percent)%")
                        }
                        .font(Glow.body(12, weight: .bold))
                        .foregroundStyle(theme.ink.opacity(0.85))
                        GlowPaceBar(fraction: pace.fraction, fill: theme.ink)
                    }
                }
                GlowPlayButton(theme: theme, style: .solid, size: 54, isRunning: isRunning, action: onPlay)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 204, alignment: .topLeading)
        .background(theme.gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(alignment: .topTrailing) {
            Image(systemName: session.goal?.glowSymbol ?? theme.symbol)
                .font(.system(size: 110, weight: .bold))
                .foregroundStyle(.white.opacity(0.16))
                .offset(x: 18, y: 26)
                .clipped()
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Glow.heroShadow, radius: 15, y: 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
    }
}

private struct CompactCard: View {
    let session: GoalSession
    let rank: Int
    let isRunning: Bool
    let onPlay: () -> Void

    var body: some View {
        let theme = session.glowTheme
        let behind = session.goal?.weeklyPace().isBehind == true
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("\(rank)")
                    .font(Glow.label(11))
                    .frame(width: 20, height: 20)
                    .background(.white.opacity(0.6), in: Circle())
                Image(systemName: session.goal?.glowSymbol ?? theme.symbol)
                    .font(.system(size: 13, weight: .bold))
                if behind { CatchUpTag() }
                Spacer(minLength: 0)
            }
            .foregroundStyle(theme.ink)

            Text(session.title)
                .font(Glow.heading(16))
                .foregroundStyle(theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.85)

            if let reason = session.v2Reason {
                Text(reason)
                    .font(Glow.body(11.5))
                    .foregroundStyle(theme.ink.opacity(0.75))
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    if session.goal?.screenTimeBlockingEnabled == true {
                        Image(systemName: "key.fill").font(.system(size: 10, weight: .bold))
                    }
                    if let length = session.v2LengthText {
                        Text(length).font(Glow.body(12, weight: .heavy))
                    }
                }
                .foregroundStyle(theme.ink)
                Spacer()
                GlowPlayButton(theme: theme, style: .solid, size: 40, isRunning: isRunning, action: onPlay)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
        .background(theme.gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Glow.cardShadow, radius: 3, y: 1)
        .contentShape(Rectangle())
    }
}

private struct WaitingRow: View {
    let session: GoalSession
    let isRunning: Bool
    var waitingReason: String? = nil
    let onPlay: () -> Void

    var body: some View {
        let theme = session.glowTheme
        let pace = session.goal?.weeklyPace()
        HStack(spacing: 12) {
            GlowGlyphTile(symbol: session.goal?.glowSymbol ?? theme.symbol, theme: theme, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.title)
                        .font(Glow.heading(15))
                        .foregroundStyle(Glow.ink)
                        .lineLimit(1)
                    if pace?.isBehind == true { CatchUpTag(onGradient: false) }
                }
                HStack(spacing: 4) {
                    if let reason = waitingReason ?? session.v2Reason { Text(reason).lineLimit(1) }
                    if session.goal?.screenTimeBlockingEnabled == true {
                        Image(systemName: "key.fill").font(.system(size: 9, weight: .bold))
                    }
                }
                .font(Glow.body(12))
                .foregroundStyle(Glow.inkSoft)
            }
            Spacer(minLength: 6)
            if let pace {
                Text(pace.summary)
                    .font(Glow.body(11.5, weight: .bold))
                    .foregroundStyle(Glow.inkSoft)
                    .monospacedDigit()
            }
            GlowPlayButton(theme: theme, style: .gradient, size: 38, isRunning: isRunning, action: onPlay)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glowCard(radius: 16)
        .contentShape(Rectangle())
    }
}

private struct DoneRow: View {
    let session: GoalSession

    var body: some View {
        let theme = session.glowTheme
        HStack(spacing: 12) {
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(theme.ink)
                .frame(width: 30, height: 30)
                .background(theme.tint, in: Circle())
            Text(session.title)
                .font(Glow.body(14, weight: .bold))
                .foregroundStyle(Glow.inkSoft)
                .strikethrough(true, color: Glow.inkDim)
            Spacer()
            if let pace = session.goal?.weeklyPace() {
                Text(pace.summary).font(Glow.body(11.5)).foregroundStyle(Glow.inkSoft)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glowCard(radius: 14, fill: AnyShapeStyle(Color.white.opacity(0.6)))
    }
}

private struct EmptyToday: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "sun.horizon").font(.system(size: 34, weight: .semibold))
            Text("Nothing planned yet").font(Glow.heading(18))
            Text("Add a goal with the + button, or open the planner.")
                .font(Glow.body(13))
                .foregroundStyle(Glow.inkSoft)
        }
        .foregroundStyle(Glow.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - Planner bar

/// Glass pill above the tab bar: time · weather · themes · filter (README §5).
struct PlannerBar: View {
    var weatherText: String?
    var weatherSymbol: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                GlowChip(text: "Any time", systemImage: "clock", background: .white.opacity(0.7))
                if let weatherText, !weatherText.isEmpty {
                    GlowChip(text: weatherText, systemImage: weatherSymbol ?? "cloud.sun", background: .white.opacity(0.7))
                }
                GlowChip(text: "All themes", systemImage: "circle.grid.2x2", background: .white.opacity(0.7))
                Spacer(minLength: 0)
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Glow.ink, in: Circle())
            }
            .padding(6)
            .padding(.leading, 2)
            .glassEffect(.regular, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open planner")
    }
}
