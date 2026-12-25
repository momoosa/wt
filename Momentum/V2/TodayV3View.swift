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
    var isPaused = false
    var weatherText: String?
    var weatherSymbol: String?
    var placeText: String?
    var weatherCondition: WeatherCondition? = nil
    var recap: RecapData? = nil
    var onPlay: (GoalSession) -> Void
    var onOpen: (GoalSession) -> Void
    var onPlanner: () -> Void
    var onNewGoal: () -> Void = {}
    var onSkip: (GoalSession) -> Void = { _ in }
    var onUnskip: (GoalSession) -> Void = { _ in }
    var onFinishBy: (GoalSession) -> Void = { _ in }
    var onMarkDone: (GoalSession) -> Void = { _ in }
    var onMarkNotDone: (GoalSession) -> Void = { _ in }
    var onOpenRecap: () -> Void = {}
    var onCloseRecap: () -> Void = {}
    /// Shared namespace for the card → detail zoom transition.
    var zoomNamespace: Namespace.ID? = nil
    /// Changes when any session is skipped, brought back or marked done. Today can sit under
    /// a goal's screen when that happens and not hear of it until the next minute's tick;
    /// a new value here redraws it straight away.
    var stateKey: Int = 0
    /// Scroll this goal's card into view (then cleared through `onScrolled`).
    var scrollTarget: UUID? = nil
    var onScrolled: () -> Void = {}

    @State private var dayStrip = DayStripModel()
    @State private var momentStore = MomentStore.shared
    @State private var laterStore = LaterStore.shared
    @State private var showAnyway = ShowAnywayStore.shared
    @State private var finishBy = FinishByStore.shared
    @State private var travel = TravelStore.shared
    @State private var restDays = RestDayStore.shared
    /// Bumped when the weekly review is closed, so it goes away.
    @State private var reviewClosed = 0
    @State private var scrollState = TodayScrollState()
    @State private var showAllSkipped = false
    /// "Change home…" from the top card's reason.
    @State private var placeToSet: MomentPlace?
    @Environment(\.scenePhase) private var scenePhase
    /// Where each section starts, in content coordinates.
    @State private var sectionY: [TodaySection: CGFloat] = [:]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let _ = stateKey
            let now = timeline.date
            // One pass per render: every goal's history is scanned once, then reused.
            let snap = TodaySnapshot(sessions: sessions, now: now, dayStrip: dayStrip,
                                     weatherCondition: weatherCondition, moments: momentStore.moments, later: laterStore,
                                     runningGoalID: sessions.first { $0.id == activeSessionID }?.goal?.id,
                                     promise: finishBy.current, showAnyway: showAnyway.goals(now: now))
            let sections = Self.pills(for: snap)
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let recap, !recap.isEmpty {
                        RecapBannerV2(data: recap, onOpen: onOpenRecap, onClose: onCloseRecap)
                            .padding(.top, 6)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    if restDays.isRest(now) {
                        RestDayCard().transition(.move(edge: .top).combined(with: .opacity))
                    }

                    if let review = weeklyReview(now: now) {
                        WeeklyReviewCard(review: review) {
                            WeeklyReviewSettings.close(review)
                            withAnimation { reviewClosed += 1 }
                        }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    if travel.isOn {
                        TravelOnBanner().transition(.opacity)
                    } else if let away = travel.offer(goals: goals, now: now) {
                        TravelOfferCard(goals: away).transition(.move(edge: .top).combined(with: .opacity))
                    }

                    if let pattern = PatternSuggestionStore.shared.current(for: sessions, now: now) {
                        PatternSuggestionCard(suggestion: pattern)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    if let next = snap.nextUp {
                        NothingFitsCard(title: next.title, reason: next.reason)
                    }

                    // Everything planned for today is done.
                    if snap.isDayDone {
                        DayDoneCard(stats: DayDoneStats(done: snap.done, all: sessions, now: now),
                                    headStarts: HeadStart.pick(snap),
                                    tomorrow: TomorrowPreview.line(sessions: sessions, status: snap.status, now: now),
                                    isRunning: { $0 == activeSessionID },
                                    onPlay: onPlay, onOpen: onOpen)
                            .transition(.scale(scale: 0.96).combined(with: .opacity))
                    }

                    if let hero = snap.ranked.first {
                        HeroCard(session: hero, status: snap.status[hero.id], isRunning: hero.id == activeSessionID,
                                 promise: finishBy.promise(for: hero.goal?.id, now: now),
                                 reason: snap.rankReasons[hero.id],
                                 canSetAside: hero.id != activeSessionID,
                                 onChangePlace: { placeToSet = $0 },
                                 onFinishBy: finishBy.current == nil ? { onFinishBy(hero) } : nil,
                                 onPlay: { onPlay(hero) })
                            .glowZoomSource(id: hero.id, in: zoomNamespace, radius: 24)
                            .onTapGesture { onOpen(hero) }
                            .contextMenu {
                                FinishByMenuItems(session: hero) { onFinishBy(hero) }
                                setAsideMenu(hero)
                            }
                            .transition(.scale(scale: 0.96).combined(with: .opacity))
                            .sectionAnchor(TodaySection.now, in: $sectionY)
                            .id(hero.id)
                    }

                    if snap.ranked.count > 1 {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(Array(snap.ranked.dropFirst().enumerated()), id: \.element.id) { offset, session in
                                CompactCard(session: session, status: snap.status[session.id], rank: offset + 2,
                                            reason: snap.rankReasons[session.id],
                                            isRunning: session.id == activeSessionID,
                                            onPlay: { onPlay(session) })
                                    .glowZoomSource(id: session.id, in: zoomNamespace, radius: 18)
                                    .onTapGesture { onOpen(session) }
                                    .contextMenu {
                                        FinishByMenuItems(session: session) { onFinishBy(session) }
                                        setAsideMenu(session)
                                    }
                            }
                            if snap.ranked.count == 2 { Color.clear.frame(maxWidth: .infinity) }
                        }
                    }

                    BountyCard()

                    if !snap.waiting.isEmpty {
                        let byID = Dictionary(snap.waiting.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                        let single = snap.laterGroups.count == 1
                        // The first group's pill lands on the "Later" label, so it stays in view.
                        GlowSectionLabel(text: single ? snap.laterGroups[0].title : "Later").padding(.top, 6)
                            .sectionAnchor(TodaySection.later(snap.laterGroups.first?.id ?? ""), in: $sectionY)
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(snap.laterGroups) { group in
                                if !single {
                                    let isFirst = group.id == snap.laterGroups.first?.id
                                    LaterGroupHeader(group: group)
                                        .padding(.top, isFirst ? 0 : 8)
                                        .sectionAnchor(TodaySection.later(group.id), in: $sectionY, enabled: !isFirst)
                                }
                                ForEach(group.ids.compactMap { byID[$0] }) { session in
                                    WaitingRow(session: session, status: snap.status[session.id],
                                               isRunning: session.id == activeSessionID,
                                               waitingReason: snap.waitingReasons[session.id],
                                               onPlay: { onPlay(session) })
                                        .glowZoomSource(id: session.id, in: zoomNamespace, radius: 16)
                                        .onTapGesture { onOpen(session) }
                                        .contextMenu {
                                            FinishByMenuItems(session: session) { onFinishBy(session) }
                                            setAsideMenu(session)
                                        }
                                }
                            }
                        }
                    }

                    if !snap.done.isEmpty {
                        GlowSectionLabel(text: "Done today").padding(.top, 6)
                            .sectionAnchor(TodaySection.done, in: $sectionY)
                        VStack(spacing: 8) {
                            ForEach(snap.done) { session in
                                DoneRow(session: session, status: snap.status[session.id],
                                        isRunning: session.id == activeSessionID, onPlay: { onPlay(session) })
                                    .glowZoomSource(id: session.id, in: zoomNamespace, radius: 14)
                                    .onTapGesture { onOpen(session) }
                                    .contextMenu {
                                        // Only a hand-marked goal can be un-marked; time reached stays reached.
                                        if session.markedComplete {
                                            Button("Not done after all", systemImage: "arrow.uturn.backward") { onMarkNotDone(session) }
                                        }
                                    }
                            }
                        }
                    }

                    if !snap.skipped.isEmpty {
                        GlowSectionLabel(text: "Skipped today").padding(.top, 6)
                            .sectionAnchor(TodaySection.skipped, in: $sectionY)
                        let shown = showAllSkipped ? snap.skipped : Array(snap.skipped.prefix(3))
                        VStack(spacing: 8) {
                            ForEach(shown) { session in
                                SkippedRow(session: session) { withAnimation { onUnskip(session) } }
                                    .onTapGesture { onOpen(session) }
                                    .transition(.opacity)
                            }
                            if snap.skipped.count > 3 && !showAllSkipped {
                                Button("Show \(snap.skipped.count - 3) more") { withAnimation { showAllSkipped = true } }
                                    .font(Glow.body(12.5, weight: .bold))
                                    .foregroundStyle(Glow.inkSoft)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .buttonStyle(.plain)
                            }
                        }
                    }

                    if !snap.hiddenNow.isEmpty {
                        GlowSectionLabel(text: "Hidden right now").padding(.top, 6)
                            .sectionAnchor(TodaySection.hidden, in: $sectionY)
                        VStack(spacing: 8) {
                            ForEach(snap.hiddenNow) { session in
                                HiddenRow(session: session, now: now) {
                                    guard let id = session.goal?.id else { return }
                                    withAnimation { showAnyway.set(true, for: id, now: now) }
                                }
                                .onTapGesture { onOpen(session) }
                                .transition(.opacity)
                            }
                        }
                    }

                    if snap.openIDs.isEmpty && snap.done.isEmpty && snap.hiddenTickingOver == 0 && snap.resting == 0 && snap.skipped.isEmpty && snap.hiddenNow.isEmpty {
                        EmptyToday()
                    } else if snap.isDayDone {
                        // The card already offers the held-back goals; just say what's paused.
                        if snap.resting > 0 {
                            Text("\(snap.resting) paused")
                                .font(Glow.body(12.5))
                                .foregroundStyle(Glow.inkSoft)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 8)
                        }
                    } else if snap.hiddenTickingOver > 0 || snap.resting > 0 {
                        Text([snap.hiddenTickingOver > 0 ? "+ \(snap.hiddenTickingOver) more when there's time" : nil,
                              snap.resting > 0 ? "\(snap.resting) paused" : nil].compactMap { $0 }.joined(separator: " · "))
                            .font(Glow.body(12.5))
                            .foregroundStyle(Glow.inkSoft)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 8)
                    } else if snap.skipped.isEmpty && !snap.isDayDone {
                        Text("Nothing else fits right now. Momentum stays quiet until a moment does.")
                            .font(Glow.body(12.5))
                            .foregroundStyle(Glow.inkSoft)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 8)
                    }

                    if weatherText?.isEmpty == false {
                        WeatherCredit().frame(maxWidth: .infinity)
                    }
                }
                .sectionContent()
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .animation(.spring(response: 0.45, dampingFraction: 0.86), value: snap.openIDs)
            }
            .sectionPills(sections, positions: sectionY, proxy: proxy)
            .onChange(of: scrollTarget, initial: true) { _, id in
                guard let id else { return }
                // A skipped goal past the first three is folded away: open the list first.
                if let i = snap.skipped.firstIndex(where: { $0.id == id }), i >= 3 { showAllSkipped = true }
                Task { @MainActor in
                    withAnimation(.smooth(duration: 0.35)) { proxy.scrollTo(id, anchor: .center) }
                    onScrolled()
                }
            }
            .onScrollPhaseChange { _, phase in
                if scrollState.isScrolling != phase.isScrolling { scrollState.isScrolling = phase.isScrolling }
            }
            .environment(scrollState)
            .background(alignment: .top) { SkyBackground(now: now) }
            .background(Glow.paper.ignoresSafeArea())
            // The time of day, always; the moment that's on goes underneath with place and weather.
            .navigationTitle(Self.dayPart(now))
            .navigationSubtitle([snap.activeMomentName, placeText, weatherText].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
            // Minute by minute, and as soon as something changes: finished, run out or still on.
            .onChange(of: PromiseWatch(promise: finishBy.current, now: now, openIDs: snap.openIDs,
                                       running: isPaused ? nil : activeSessionID), initial: true) {
                finishBy.sync(sessions: sessions)
            }
            // A toast when a goal finishes for the day — whether by timer, a log, ticks or Health.
            .onChange(of: DoneWatch(done: Set(snap.done.map(\.id)), all: Set(sessions.map(\.id)))) { old, new in
                DoneToast.post(old: old, new: new, sessions: sessions,
                               everythingDone: snap.ranked.isEmpty && snap.waiting.isEmpty)
            }
            } // ScrollViewReader
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            // The planner bar doubles as the completion island (README §20).
            PlannerIsland(weatherText: weatherText, weatherSymbol: weatherSymbol, onPlanner: onPlanner)
                // The planner sheet zooms out of the bar (ContentView's sheet uses this ID).
                .glowZoomSource(id: "plannerButton", in: zoomNamespace, radius: 30)
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
        }
        .task {
            dayStrip.load()
            noteTimeZone()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                dayStrip.load()
                noteTimeZone()
            }
        }
        .sheet(item: $placeToSet) { PlaceSetupSheet(kind: $0) }
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onNewGoal) {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New goal")
            }
        }
    }

    /// Today's goals, once each.
    private var goals: [Goal] {
        var seen = Set<UUID>()
        return sessions.compactMap(\.goal).filter { seen.insert($0.id).inserted }
    }

    private func noteTimeZone() {
        travel.noteTimeZone(homeSaved: PlaceStore.shared.places[.home] != nil)
    }

    private func weeklyReview(now: Date) -> WeeklyReview? {
        let _ = reviewClosed
        guard let week = WeeklyReview.dueWeek(now: now) else { return nil }
        let review = WeeklyReview.build(goals: goals, week: week, now: now)
        return review.isEmpty || WeeklyReviewSettings.isClosed(review) ? nil : review
    }

    @ViewBuilder
    private func setAsideMenu(_ session: GoalSession) -> some View {
        Button("Mark as done", systemImage: "checkmark.circle") { onMarkDone(session) }
        if let goal = session.goal, session.id != activeSessionID {
            Divider()
            LaterMenuItems(goalID: goal.id)
            Divider()
            Button("Skip today", systemImage: "forward") { onSkip(session) }
        }
    }

    /// This moment, each Later group, Done today.
    private static func pills(for snap: TodaySnapshot) -> [SectionPill<TodaySection>] {
        var pills: [SectionPill<TodaySection>] = []
        if !snap.ranked.isEmpty {
            pills.append(SectionPill(id: .now, title: "This moment", symbol: "sparkles", count: snap.ranked.count))
        }
        for group in snap.laterGroups {
            pills.append(SectionPill(id: .later(group.id), title: group.title, symbol: group.symbol, count: group.ids.count))
        }
        if !snap.done.isEmpty {
            pills.append(SectionPill(id: .done, title: "Done today", symbol: "checkmark.circle.fill", count: snap.done.count))
        }
        if !snap.skipped.isEmpty {
            pills.append(SectionPill(id: .skipped, title: "Skipped", symbol: "forward.fill", count: snap.skipped.count))
        }
        if !snap.hiddenNow.isEmpty {
            pills.append(SectionPill(id: .hidden, title: "Hidden", symbol: "eye.slash", count: snap.hiddenNow.count))
        }
        return pills
    }

    /// "Wednesday evening", "Winding down".
    static func dayPart(_ now: Date) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        let weekday = now.formatted(.dateTime.weekday(.wide))
        switch hour {
        case 5..<12: return "\(weekday) morning"
        case 12..<14: return "\(weekday) lunchtime"
        case 14..<18: return "\(weekday) afternoon"
        case 18..<22: return "\(weekday) evening"
        default: return "Winding down"
        }
    }
}

// MARK: - Sections

enum TodaySection: Hashable {
    case now
    /// One of Later's groups, by `LaterGroup.id`.
    case later(String)
    case done
    case skipped
    case hidden
}

// MARK: - Done toast

private struct PromiseWatch: Equatable {
    var promise: FinishBy?
    var now: Date
    var openIDs: [UUID]
    var running: UUID?
}

private struct DoneWatch: Equatable {
    var done: Set<UUID>
    var all: Set<UUID>
}

@MainActor
private enum DoneToast {
    /// Sessions already announced, so a re-render or a tab switch never repeats one.
    /// Session IDs are per day, so this never stops tomorrow's toast.
    static var announced: Set<UUID> = []

    /// Only goals that were on Today and not done a moment ago — not ones that
    /// arrive already done (a sync, a new day, a goal coming back from resting).
    static func post(old: DoneWatch, new: DoneWatch, sessions: [GoalSession], everythingDone: Bool) {
        let finished = new.done.subtracting(old.done).intersection(old.all).subtracting(announced)
        guard !finished.isEmpty else { return }
        announced.formUnion(finished)
        let done = sessions.filter { finished.contains($0.id) }
        guard !done.isEmpty else { return }
        // The planner bar grows into the toast (README §20).
        CompletionIsland.shared.goalsFinished(done, everythingDone: everythingDone, allSessions: sessions)
    }
}

// MARK: - Snapshot

/// Everything Today shows, worked out once per render. Each goal's history is
/// scanned once (status, done-for-today, counter spacing) instead of once per
/// list, per card and per ranking pass.
@MainActor
struct TodaySnapshot {
    var status: [UUID: GoalCardStatus] = [:]
    var ranked: [GoalSession] = []
    var waiting: [GoalSession] = []
    var done: [GoalSession] = []
    var waitingReasons: [UUID: String] = [:]
    /// "Later", grouped by when each goal comes back.
    var laterGroups: [LaterGroup] = []
    /// When nothing fits now: the first goal coming back, and when.
    var nextUp: (title: String, reason: String?)?
    var activeMomentName: String?
    /// Why each of the top three is there (README §6: never a mystery).
    var rankReasons: [UUID: RankReason] = [:]
    var openIDs: [UUID] = []
    /// Ticking-over goals with no moment right now, and resting goals (README §18.6).
    /// Ticking-over goals held back until one of their moments fits.
    var heldBack: [GoalSession] = []
    var hiddenTickingOver: Int { heldBack.count }
    var resting = 0
    /// Skipped for today; back tomorrow.
    var skipped: [GoalSession] = []
    /// Kept off Today right now by a limit (time, days, home only) or by waiting for a moment.
    var hiddenNow: [GoalSession] = []
    /// Nothing left to do or waiting, and at least one thing done.
    var isDayDone: Bool { ranked.isEmpty && waiting.isEmpty && !done.isEmpty }

    init(sessions: [GoalSession], now: Date, dayStrip: DayStripModel,
         weatherCondition: WeatherCondition?, moments: [Moment], later: LaterStore, runningGoalID: UUID?,
         promise: FinishBy? = nil, showAnyway: Set<UUID> = []) {
        var nextPrompt: [UUID: Date] = [:]
        var states: [UUID: GoalFocus] = [:]
        var open: [GoalSession] = []
        for session in sessions {
            let state = session.goal?.focusState ?? .focus
            // Resting goals leave Today entirely; their history stays.
            if state == .resting { resting += 1; continue }
            if session.status == .skipped { skipped.append(session); continue }
            states[session.id] = state
            let eval = session.goal?.rhythmEvaluation(now: now)
            if var s = eval?.status {
                if state == .tickingOver, let goal = session.goal {
                    // Ticking over: neutral progress, never behind, never an extra.
                    s.isBehind = false
                    s.isExtra = false
                    s.hasPace = false
                    s.short = goal.tickingOverLine(now: now)
                    s.line = s.short
                    s.today = nil
                }
                status[session.id] = s
                if let next = eval?.nextCounterPrompt { nextPrompt[session.id] = next }
            }
            // The running goal stays where it is until it's stopped, even once today's amount is reached.
            let isRunning = runningGoalID != nil && session.goal?.id == runningGoalID
            let isDone = session.markedComplete || (!isRunning && (eval?.doneToday ?? session.hasMetDailyTarget))
            if isDone {
                done.append(session)
                status[session.id]?.next = session.goal?.nextPlan(now: now)
            } else { open.append(session) }
        }

        let context = V2Ranking.context(now: now, dayStrip: dayStrip, weatherCondition: weatherCondition, done: done,
                                        sessions: sessions, runningGoalID: runningGoalID)
        // Ticking-over goals are offered when one of their moments fits (or they have none).
        var visible: [GoalSession] = []
        for session in open {
            let forced = session.goal.map { $0.id == promise?.goalID || showAnyway.contains($0.id) } ?? false
            guard forced || V2Ranking.isVisible(session, context: context) else { hiddenNow.append(session); continue }
            if !forced, states[session.id] == .tickingOver, let goal = session.goal {
                let theme = goal.glowTheme.momentTheme
                let mine = moments.filter { $0.isEnabled && $0.includes(goalID: goal.id, theme: theme) }
                if !mine.isEmpty && !mine.contains(where: { $0.isActive(in: context) }) {
                    heldBack.append(session)
                    continue
                }
            }
            visible.append(session)
        }
        var ordered = V2Ranking.order(visible, context: context, statuses: status, states: states)
        // The goal with a deadline leads until it's done.
        if let i = ordered.firstIndex(where: { $0.goal?.id == promise?.goalID }) { ordered.insert(ordered.remove(at: i), at: 0) }
        openIDs = ordered.map(\.id)

        // Nudges stay quiet on days a goal isn't promoted (README §7).
        // Live Activities started from a widget read each session's daily amount.
        var activityTargets: [String: Double] = [:]
        for session in sessions {
            guard let goal = session.goal else { continue }
            MomentPromotion.days[goal.id] = goal.promotedWeekdays
            if let target = goal.liveActivityTarget(now: now) { activityTargets[session.id.uuidString] = target }
        }
        if let shared = UserDefaults(suiteName: "group.com.moosa.momentum.ios"),
           shared.dictionary(forKey: "LiveActivityTargetsV1") as? [String: Double] != activityTargets {
            shared.set(activityTargets, forKey: "LiveActivityTargetsV1")
        }

        // When each goal comes back. Only goals that fit now take a top spot.
        let forecast = V2Ranking.forecast(now: now, dayStrip: dayStrip)
        var outlookCache: [UUID: MomentOutlook] = [:]
        var slots: [UUID: LaterSlot] = [:]
        for session in ordered {
            guard let goal = session.goal, goal.id != promise?.goalID else { slots[session.id] = .fits; continue }
            if goal.id != runningGoalID, let until = later.date(for: goal.id, now: now) {
                slots[session.id] = LaterSlot(date: until, lead: "Set aside until \(until.formatted(date: .omitted, time: .shortened))")
                continue
            }
            slots[session.id] = V2Ranking.slot(for: goal, status: status[session.id], nextPrompt: nextPrompt[session.id],
                                               moments: moments, context: context, forecast: forecast, cache: &outlookCache)
        }

        // At most two Catch up badges: the most behind focus goals (README §18.6).
        let behind = ordered.filter { states[$0.id] != .tickingOver && status[$0.id]?.isBehind == true }
            .sorted { (status[$0.id]?.fraction ?? 0) < (status[$1.id]?.fraction ?? 0) }
        for session in behind.dropFirst(FocusPlanner.maxCatchUpBadges) { status[session.id]?.isBehind = false }

        ranked = Array(ordered.filter { slots[$0.id]?.fitsNow ?? true }.prefix(3))
        let wind = WindDownManager.shared
        let resting = wind.isResting(now)
        for session in ranked {
            guard let goal = session.goal else { continue }
            rankReasons[session.id] = RankReason.top(
                goalID: goal.id, theme: goal.glowTheme.momentTheme, kind: status[session.id]?.kind,
                isBehind: status[session.id]?.isBehind == true, moments: moments.filter(\.isEnabled), context: context,
                usualTime: LearnedPatterns.shared.usualTime(for: goal, now: now),
                usualPlace: PlaceStore.shared.usualPlace(for: goal.id),
                screenFreeWindDown: resting && wind.settings.screenFreeGoalIDs.contains(goal.id))
        }
        let top = Set(ranked.map(\.id))
        waiting = ordered.filter { !top.contains($0.id) }

        var titles: [UUID: String] = [:]
        for session in sessions { if let g = session.goal { titles[g.id] = g.title } }
        let goalTitle: (UUID) -> String? = { titles[$0] }
        var items: [(id: UUID, slot: LaterSlot)] = []
        for session in waiting {
            var slot = slots[session.id] ?? .fits
            if slot.fitsNow, states[session.id] == .tickingOver { slot.lead = "Fits now" }
            items.append((session.id, slot))
            waitingReasons[session.id] = TodayLater.reason(slot, now: now, goalTitle: goalTitle)
        }
        laterGroups = TodayLater.groups(items, now: now, goalTitle: goalTitle)
        // Nothing fits now: say what's next instead of an empty top.
        if ranked.isEmpty, let first = laterGroups.first?.ids.first, let session = waiting.first(where: { $0.id == first }) {
            nextUp = (session.title, waitingReasons[first])
        }
        activeMomentName = moments.first { $0.isActive(in: context) }?.name

        // The widget mirrors this list (README §4 look, Today's order).
        var styles: [String: WidgetTodaySnapshot.Style] = [:]
        for session in sessions {
            guard let goal = session.goal else { continue }
            styles[goal.id.uuidString] = .init(theme: goal.glowTheme.rawValue, symbol: goal.glowSymbol)
        }
        let widgetItems = (ranked + waiting).compactMap { session -> WidgetTodaySnapshot.Item? in
            guard let goal = session.goal else { return nil }
            let s = status[session.id]
            return WidgetTodaySnapshot.Item(
                goalID: goal.id.uuidString, sessionID: session.id.uuidString, title: session.title,
                theme: goal.glowTheme.rawValue, symbol: goal.glowSymbol,
                line: s?.today?.line ?? s?.short ?? session.v2LengthText ?? "",
                fraction: s?.today?.fraction ?? s?.fraction ?? 0,
                isTick: s?.isTick == true, isBehind: s?.isBehind == true,
                fitsNow: top.contains(session.id),
                finishBy: goal.id == promise?.goalID ? promise?.deadline : nil)
        }
        WidgetTodaySnapshot(dayID: now.yearMonthDayID(with: .current), items: widgetItems,
                            styles: styles, doneCount: done.count).publish()
        WatchConnectivityManager.shared.syncState()
    }
}

private struct SkyBackground: View {
    let now: Date

    private var colors: [Color] {
        switch Calendar.current.component(.hour, from: now) {
        // Dark: graphite with a faint glow of the same part of day.
        case 5..<9: [Color.glow(0xFFD9C2, 0x3A2A26), Color.glow(0xFCE8DA, 0x241D1C)]
        case 9..<17: [Color.glow(0xCFE3FA, 0x1E2B3A), Color.glow(0xE6EFFA, 0x181D24)]
        case 17..<20: [Color.glow(0xFFC7A8, 0x3A2724), Color.glow(0xF6D8E4, 0x261D22)]
        default: [Color.glow(0xC9C6EE, 0x25233D), Color.glow(0xE2E0F5, 0x1A1A26)]
        }
    }

    var body: some View {
        LinearGradient(colors: colors + [Glow.paper], startPoint: .top, endPoint: .bottom)
            .frame(height: 520)
            .frame(maxWidth: .infinity)
            .background(Glow.paper)
            .ignoresSafeArea(edges: [.top, .horizontal])
    }
}

// MARK: - Cards

/// Whether Today is being scrolled. Its own object, so only the views that read it
/// (the glint) redraw when a scroll starts or stops, not the whole list.
@Observable
final class TodayScrollState {
    var isScrolling = false
}

/// The top pick's number: light sweeps across it and a few sparkles twinkle, then it
/// rests for a while. Still, with one sparkle, when Reduce Motion is on.
private struct GlisteningNumber: View {
    let value: Int
    let ink: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(TodayScrollState.self) private var scroll
    /// Each glint is one short run of the animation; between them nothing is drawn.
    @State private var glints = 0

    private struct Glint {
        var sweep: CGFloat = -1
        var first: CGFloat = 0
        var second: CGFloat = 0
        var third: CGFloat = 0
    }

    var body: some View {
        if reduceMotion {
            number(Glint(first: 1))
        } else {
            KeyframeAnimator(initialValue: Glint(), trigger: glints) { number($0) } keyframes: { _ in
                KeyframeTrack(\.sweep) {
                    LinearKeyframe(-1, duration: 0.01)
                    CubicKeyframe(1, duration: 0.9)
                }
                KeyframeTrack(\.first) { twinkle(after: 0.3) }
                KeyframeTrack(\.second) { twinkle(after: 0.6) }
                KeyframeTrack(\.third) { twinkle(after: 0.95) }
            }
            // Every few seconds, and never mid-scroll (each glint redraws every frame).
            .task(id: scroll.isScrolling) {
                guard !scroll.isScrolling else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(4.2))
                    guard !Task.isCancelled else { return }
                    glints += 1
                }
            }
        }
    }

    @KeyframeTrackContentBuilder<CGFloat>
    private func twinkle(after delay: Double) -> some KeyframeTrackContent<CGFloat> {
        LinearKeyframe(0, duration: delay)
        CubicKeyframe(1, duration: 0.3)
        CubicKeyframe(0, duration: 0.5)
    }

    private func number(_ glint: Glint) -> some View {
        let text = Text("\(value)").font(Glow.heading(24))
        return text
            .foregroundStyle(ink)
            .overlay {
                GeometryReader { geo in
                    LinearGradient(colors: [.clear, .white, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: geo.size.width * 1.6, height: geo.size.height * 1.6)
                        .rotationEffect(.degrees(20))
                        .position(x: geo.size.width * (0.5 + 1.8 * glint.sweep), y: geo.size.height / 2)
                }
                .mask { text }
            }
            .overlay {
                ZStack {
                    sparkle(glint.first, size: 11).offset(x: 9, y: -10)
                    sparkle(glint.second, size: 7).offset(x: -9, y: -4)
                    sparkle(glint.third, size: 8).offset(x: 8, y: 8)
                }
            }
            .padding(.trailing, 5)
    }

    private func sparkle(_ amount: CGFloat, size: CGFloat) -> some View {
        Image(systemName: "sparkle")
            .font(.system(size: size, weight: .black))
            .foregroundStyle(.white)
            .scaleEffect(amount)
            .rotationEffect(.degrees(45 * (1 - amount)))
            .opacity(amount)
            .accessibilityHidden(true)
    }
}

private struct HeroCard: View {
    let session: GoalSession
    let status: GoalCardStatus?
    let isRunning: Bool
    var promise: FinishBy?
    var reason: RankReason?
    var canSetAside = true
    var onChangePlace: (MomentPlace) -> Void = { _ in }
    /// nil while another goal has the deadline.
    var onFinishBy: (() -> Void)?
    let onPlay: () -> Void

    var body: some View {
        let theme = session.glowTheme
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    GlisteningNumber(value: 1, ink: theme.ink)
                    Text(promise == nil ? "BEST RIGHT NOW" : "YOUR DEADLINE").font(Glow.label(10)).tracking(1.4)
                }
                .accessibilityElement(children: .combine)
                if status?.isBehind == true { CatchUpTag() }
                if status?.isCritical == true { ImportantTag() }
                Spacer()
                if status?.isTick != true, let length = (promise.map { $0.isTimed ? "\(Int($0.lead / 60))m" : nil } ?? session.v2LengthText) {
                    Text(length).font(Glow.body(13, weight: .heavy))
                }
            }
            .foregroundStyle(theme.ink)

            Text(session.title)
                .font(Glow.heading(26))
                .foregroundStyle(theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            HStack(spacing: 6) {
                if let promise {
                    FinishByTag(promise: promise)
                    if promise.bounty > 0 {
                        GlowChip(text: "Earns \(promise.bounty) min", systemImage: "key.fill", foreground: theme.ink)
                    }
                } else {
                    if let onFinishBy {
                        Button(action: onFinishBy) {
                            GlowChip(text: "Finish by…", systemImage: "flag.checkered", foreground: theme.ink)
                        }
                        .buttonStyle(.plain)
                    }
                    if let reason {
                        reasonMenu(reason, ink: theme.ink)
                    }
                    ForEach(session.v2ReasonChips.prefix(reason == nil ? 2 : 1), id: \.self) {
                        GlowChip(text: $0, foreground: theme.ink, background: .white.opacity(0.35))
                    }
                }
            }

            if session.goal?.screenTimeBlockingEnabled == true {
                GlowChip(text: "Unlocks your blocked apps", systemImage: "key.fill",
                         foreground: theme.ink, background: .white.opacity(0.35))
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 14) {
                if let status {
                    VStack(alignment: .leading, spacing: 6) {
                        if let today = status.today {
                            // Today leads; the week is the context underneath.
                            HStack {
                                Text(today.line)
                                Spacer()
                                Text("\(today.percent)%")
                            }
                            .font(Glow.body(12, weight: .bold))
                            .foregroundStyle(theme.ink.opacity(0.85))
                            GlowPaceBar(fraction: today.fraction, fill: theme.ink)
                            Text(status.line)
                                .font(Glow.body(11, weight: .semibold))
                                .foregroundStyle(theme.ink.opacity(0.65))
                        } else {
                            HStack {
                                Text(status.line)
                                Spacer()
                                if status.hasPace || status.kind.map(Self.isCounter) == true { Text("\(status.percent)%") }
                            }
                            .font(Glow.body(12, weight: .bold))
                            .foregroundStyle(theme.ink.opacity(0.85))
                            GlowPaceBar(fraction: status.fraction, fill: theme.ink)
                        }
                    }
                }
                GlowPlayButton(theme: theme, style: .solid, size: 54, isRunning: isRunning,
                               isTick: status?.isTick == true, action: onPlay)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 204, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            Image(systemName: session.goal?.glowSymbol ?? theme.symbol)
                .font(.system(size: 110, weight: .bold))
                .foregroundStyle(.white.opacity(0.16))
                .offset(x: 18, y: 26)
                .clipped()
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        // The shadow is cast by the plain shape, not the whole card: no off-screen pass
        // to work out its outline on every frame of a scroll.
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(theme.gradient)
                .shadow(color: Glow.heroShadow, radius: 15, y: 14)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
    }

    private static func isCounter(_ kind: TargetKind) -> Bool {
        if case .countPerDay = kind { true } else { false }
    }

    /// Why it's first, and what to do when that's wrong.
    private func reasonMenu(_ reason: RankReason, ink: Color) -> some View {
        Menu {
            Section(reason.detail) {
                if let place = reason.place {
                    let at = MomentWords.place(place, first: true)
                    Button("I'm not \(at)", systemImage: "location.slash") {
                        withAnimation { PlaceStore.shared.left(place) }
                    }
                    Button("Change \(place.rawValue)…", systemImage: "mappin.and.ellipse") { onChangePlace(place) }
                }
            }
            if canSetAside, let goal = session.goal {
                LaterMenuItems(goalID: goal.id)
            }
        } label: {
            GlowChip(text: reason.text, systemImage: reason.symbol, foreground: ink, background: .white.opacity(0.35))
        }
        .accessibilityLabel("Why it's first: \(reason.text)")
    }
}

/// Critical fixed-time goals (scenario 9) — same badge as the editor's preview card.
private struct ImportantTag: View {
    var body: some View {
        Text("IMPORTANT")
            .font(Glow.label(9)).tracking(1)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .foregroundStyle(Color(glowHex: 0xC0392B))   // sits on a gradient: always the light-mode red
            .background(.white, in: Capsule())
    }
}

private struct CompactCard: View {
    let session: GoalSession
    let status: GoalCardStatus?
    let rank: Int
    var reason: RankReason?
    let isRunning: Bool
    let onPlay: () -> Void

    var body: some View {
        let theme = session.glowTheme
        let behind = status?.isBehind == true
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("\(rank)")
                    .font(Glow.label(11))
                    .frame(width: 20, height: 20)
                    .background(.white.opacity(0.6), in: Circle())
                Image(systemName: session.goal?.glowSymbol ?? theme.symbol)
                    .font(.system(size: 13, weight: .bold))
                if behind { CatchUpTag() }
                if status?.isCritical == true { ImportantTag() }
                Spacer(minLength: 0)
            }
            .foregroundStyle(theme.ink)

            Text(session.title)
                .font(Glow.heading(16))
                .foregroundStyle(theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.85)

            if let reason = reason?.text ?? session.v2Reason {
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
                    if let today = status?.today {
                        Text(today.short).font(Glow.body(12, weight: .heavy))
                    } else if let status, status.kind != nil {
                        Text(status.short).font(Glow.body(12, weight: .heavy))
                    } else if let length = session.v2LengthText {
                        Text(length).font(Glow.body(12, weight: .heavy))
                    }
                }
                .foregroundStyle(theme.ink)
                Spacer()
                GlowPlayButton(theme: theme, style: .solid, size: 40, isRunning: isRunning,
                               isTick: status?.isTick == true, action: onPlay)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(theme.gradient)
                .shadow(color: Glow.cardShadow, radius: 3, y: 1)
        }
        .contentShape(Rectangle())
    }
}

private struct WaitingRow: View {
    let session: GoalSession
    let status: GoalCardStatus?
    let isRunning: Bool
    var waitingReason: String? = nil
    let onPlay: () -> Void

    var body: some View {
        let theme = session.glowTheme
        HStack(spacing: 12) {
            GlowGlyphTile(symbol: session.goal?.glowSymbol ?? theme.symbol, theme: theme, size: 38)
            VStack(alignment: .leading, spacing: 4) {
                // The title gets the whole line; progress and tags sit underneath.
                Text(session.title)
                    .font(Glow.heading(15))
                    .foregroundStyle(Glow.ink)
                    .lineLimit(2)
                if let status {
                    FittingRow {
                        Text(status.today?.line ?? status.short)
                            .font(Glow.body(11.5, weight: .bold))
                            .foregroundStyle(Glow.inkSoft)
                            .monospacedDigit()
                            .lineLimit(1)
                        if status.isBehind { CatchUpTag(onGradient: false) }
                        if status.isCritical { CatchUpTag.important }
                    }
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
            GlowPlayButton(theme: theme, style: .gradient, size: 40, isRunning: isRunning,
                           isTick: status?.isTick == true, progress: status?.today?.fraction ?? status?.fraction, action: onPlay)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glowCard(radius: 16)
        .contentShape(Rectangle())
    }
}

/// A small heading inside "Later": "For the weekend", "When it's sunny".
private struct LaterGroupHeader: View {
    let group: LaterGroup

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: group.symbol).font(.system(size: 10.5, weight: .bold))
            Text(group.title).font(Glow.body(12.5, weight: .heavy))
            Text("\(group.ids.count)").font(Glow.body(12, weight: .semibold)).foregroundStyle(Glow.inkDim)
        }
        .foregroundStyle(Glow.inkSoft)
        .padding(.leading, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Shown instead of the hero when no goal fits right now.
private struct NothingFitsCard: View {
    let title: String
    let reason: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Nothing fits right now").font(Glow.heading(20)).foregroundStyle(Glow.ink)
            Text("Next up: \(Text(title).fontWeight(.heavy))\(reason.map { " · \($0)" } ?? "")")
                .font(Glow.body(13))
                .foregroundStyle(Glow.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glowCard(radius: 18)
    }
}

/// "Later" choices, for a goal's menu: set it aside for part of today.
struct LaterMenuItems: View {
    let goalID: UUID
    var onPicked: () -> Void = {}

    var body: some View {
        if LaterStore.shared.date(for: goalID) != nil {
            Button("Bring back now", systemImage: "arrow.uturn.up") { pick(nil) }
        }
        Section("Later") {
            ForEach(LaterStore.options(), id: \.title) { option in
                Button(option.title, systemImage: "clock") { pick(option.date) }
            }
        }
    }

    private func pick(_ date: Date?) {
        let before = LaterStore.shared.date(for: goalID)
        withAnimation { LaterStore.shared.set(date, for: goalID) }
        onPicked()
        if let date {
            let id = goalID
            ToastConfig.post("Set aside until \(date.formatted(date: .omitted, time: .shortened))") {
                withAnimation { LaterStore.shared.set(before, for: id) }
            }
        }
    }
}

private struct DoneRow: View {
    let session: GoalSession
    let status: GoalCardStatus?
    let isRunning: Bool
    /// Doing more than planned still counts.
    let onPlay: () -> Void

    var body: some View {
        let theme = session.glowTheme
        HStack(spacing: 12) {
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(theme.accent)
                .frame(width: 30, height: 30)
                .background(theme.tint, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(session.title)
                    .font(Glow.body(14, weight: .bold))
                    .foregroundStyle(Glow.inkSoft)
                    .strikethrough(true, color: Glow.inkDim)
                if let next = status?.next {
                    Label("Next: \(next)", systemImage: "arrow.turn.down.right")
                        .labelStyle(.titleOnly)
                        .font(Glow.body(11.5))
                        .foregroundStyle(Glow.inkDim)
                        .lineLimit(1)
                }
            }
            Spacer()
            if let status {
                Text(status.today?.doneLine ?? status.short)
                    .font(Glow.body(11.5, weight: .bold)).foregroundStyle(Glow.inkSoft)
            }
            // Ticked goals have no timer to start again.
            if status?.isTick != true {
                GlowPlayButton(theme: theme, style: .gradient, size: 36, isRunning: isRunning, action: onPlay)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glowCard(radius: 14, fill: AnyShapeStyle(Glow.card.opacity(0.6)))
    }
}

/// Set aside for today: dimmed, not struck through (it isn't done), with a way back.
private struct SkippedRow: View {
    let session: GoalSession
    let onBringBack: () -> Void

    var body: some View {
        let theme = session.glowTheme
        HStack(spacing: 12) {
            GlowGlyphTile(symbol: session.goal?.glowSymbol ?? "circle", theme: theme, size: 30)
                .saturation(0.2)
                .opacity(0.7)
            Text(session.goal?.title ?? session.title)
                .font(Glow.body(14, weight: .bold))
                .foregroundStyle(Glow.inkSoft)
                .lineLimit(1)
            Spacer(minLength: 6)
            Button(action: onBringBack) {
                Label("Bring back", systemImage: "arrow.uturn.backward")
                    .font(Glow.body(12, weight: .bold))
                    .foregroundStyle(Glow.ink)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(Glow.paper, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Bring back \(session.goal?.title ?? session.title)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glowCard(radius: 14, fill: AnyShapeStyle(Glow.card.opacity(0.45)))
        .accessibilityElement(children: .contain)
    }
}

/// A goal a limit or a moment keeps off Today right now, with why and a way to show it anyway.
private struct HiddenRow: View {
    let session: GoalSession
    let now: Date
    let onShow: () -> Void

    var body: some View {
        let theme = session.glowTheme
        let title = session.goal?.title ?? session.title
        let absence = session.goal.flatMap { TodayAbsence.absence(goal: $0, session: session, isOnTodayList: true, now: now) }
        HStack(spacing: 12) {
            GlowGlyphTile(symbol: session.goal?.glowSymbol ?? "circle", theme: theme, size: 30)
                .saturation(0.2)
                .opacity(0.7)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Glow.body(14, weight: .bold))
                    .foregroundStyle(Glow.ink)
                    .lineLimit(1)
                if let absence {
                    Text(absence.text)
                        .font(Glow.body(12))
                        .foregroundStyle(Glow.inkSoft)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 6)
            Button(action: onShow) {
                Text("Show today")
                    .font(Glow.body(12, weight: .bold))
                    .foregroundStyle(Glow.ink)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(Glow.paper, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Show \(title) today anyway")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glowCard(radius: 14, fill: AnyShapeStyle(Glow.card.opacity(0.45)))
        .accessibilityElement(children: .contain)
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
            .glassEffect(.regular, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open planner")
    }
}
