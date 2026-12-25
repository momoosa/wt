//
//  ContentView+V2.swift
//  Momentum — v2 design
//
//  Wires the v2 screens into the existing ContentView behind the
//  "useV2Design" setting. Timers, ranking, planner, editor and the classic
//  detail screen are the existing code; v2 only re-presents and adds.
//

import SwiftUI
import SwiftData
import MomentumKit
import AppIntents

/// v2-only UI state, held by ContentView as `@State var v2`.
@MainActor
@Observable
final class V2UIState {
    var showRecap = false
    var showOnboarding = false
    var recapData: RecapData?
    var bannerVisible = false
    /// Pushed from GoalDetailV2 → "All details".
    var classicDetail: GoalSession?
    /// Goals tab has its own stack.
    var goalsTabSession: GoalSession?
    var goalsTabClassic: GoalSession?
    /// Goal editor v2 (README §17) — create or edit.
    var goalEditor: GoalEditorV2Request?
    /// Focus triage (README §18.3).
    var showTriage = false
    /// Choosing a "Finish by" time.
    var finishBySession: GoalSession?
}

extension ContentView {

    // MARK: Tabs

    var todayV3Content: some View {
        TodayV3View(
            sessions: cachedFilteredSessions,
            activeSessionID: timerManager?.activeSession?.id,
            isPaused: timerManager?.activeSession?.isPaused ?? false,
            weatherText: weatherManager.currentWeather == nil ? nil : weatherManager.weatherDisplayString,
            weatherSymbol: weatherManager.currentWeather == nil ? nil : weatherManager.weatherIcon,
            placeText: nil,
            weatherCondition: weatherManager.getCurrentCondition(),
            recap: v2.bannerVisible ? v2.recapData : nil,
            onPlay: { session in handleV2Play(session) },
            onOpen: { session in navigation.selectedSession = session },
            onPlanner: { navigation.showPlannerSheet = true },
            onNewGoal: { v2.goalEditor = GoalEditorV2Request(goal: nil) },
            onSkip: { session in withAnimation { skip(session: session) } },
            onUnskip: { session in withAnimation { viewModel.sessionViewModel.resumeSession(session) } },
            onFinishBy: { session in v2.finishBySession = session },
            onMarkDone: { session in markDoneV2(session) },
            onMarkNotDone: { session in markNotDoneV2(session) },
            onOpenRecap: { v2.showRecap = true },
            onCloseRecap: { withAnimation { v2.bannerVisible = false } },
            zoomNamespace: animation,
            stateKey: todayStateKey,
            scrollTarget: navigation.todayScrollTarget,
            onScrolled: { navigation.todayScrollTarget = nil }
        )
        .navigationDestination(item: $navigation.selectedSession) { session in
            v2GoalDetail(session, onAllDetails: { v2.classicDetail = session })
        }
        .navigationDestination(item: $v2.classicDetail) { session in
            classicDetail(session)
        }
        // Siri only understands "Start Meditate in Momentum" once iOS knows the goal names.
        .onChange(of: goals.filter { $0.status == .active }.map(\.title), initial: true) {
            MomentumAppShortcutsProvider.updateAppShortcutParameters()
        }
        // Completion island (README §20)
        .onAppear {
            CompletionIsland.shared.onAction = { action, toast in
                if action == .undo, let id = toast.sessionID, let session = sessions.first(where: { $0.id == id }) {
                    // A hand-marked goal is un-marked; a tick is taken back.
                    if session.markedComplete { markNotDoneV2(session) } else {
                        withAnimation { V2Tick.undoLast(session, context: modelContext) }
                    }
                    return
                }
                guard action == .stop, let id = toast.sessionID,
                      timerManager?.activeSession?.id == id,
                      let session = cachedFilteredSessions.first(where: { $0.id == id }) else { return }
                handleTimerToggle(for: session)
            }
            CompletionIsland.shared.setSuppressed(navigation.showNowPlaying)
        }
        .onChange(of: navigation.showNowPlaying) { _, open in
            CompletionIsland.shared.setSuppressed(open)
        }
        .onReceive(NotificationCenter.default.publisher(for: .momentumTargetReached)) { note in
            // Now playing has its own target moment; the island is for when it's closed.
            if let id = note.object as? UUID { FinishByStore.shared.targetReached(sessionID: id) }
            guard !navigation.showNowPlaying, let id = note.object as? UUID,
                  let session = cachedFilteredSessions.first(where: { $0.id == id }) else { return }
            CompletionIsland.shared.targetReached(session)
        }
    }

    /// Read here, where the view is always on screen, so a skip or "mark as done" made on a
    /// goal's screen redraws Today underneath it.
    var todayStateKey: Int {
        var hasher = Hasher()
        for session in cachedFilteredSessions {
            hasher.combine(session.id)
            hasher.combine(session.status.rawValue)
            hasher.combine(session.markedComplete)
        }
        return hasher.finalize()
    }

    var goalsTabV2Content: some View {
        GoalsTabV2(
            goals: goals,
            todaySessions: Array(sessions),
            activeSessionID: timerManager?.activeSession?.id,
            onPlay: { session in handleV2Play(session) },
            onOpen: { session in v2.goalsTabSession = session },
            onNewGoal: { v2.goalEditor = GoalEditorV2Request(goal: nil) },
            zoomNamespace: animation,
            onRebalance: { v2.showTriage = true }
        )
        .navigationDestination(item: $v2.goalsTabSession) { session in
            v2GoalDetail(session, onAllDetails: { v2.goalsTabClassic = session })
        }
        .navigationDestination(item: $v2.goalsTabClassic) { session in
            classicDetail(session)
        }
    }

    var statsV2Content: some View {
        // README §18.8: totals include focus + ticking over; resting is left out.
        StatsV2View(goals: goals.filter { $0.focusState != .resting })
    }

    var meV2Content: some View {
        MeV2View(
            goals: goals,
            permissions: permissionsViewModel,
            onOpenAllSettings: { navigation.showSettings = true },
            onReplayOnboarding: { v2.showOnboarding = true },
            onShowToday: { navigation.selectedTab = .home }
        )
    }

    // MARK: Detail

    @ViewBuilder
    func v2GoalDetail(_ session: GoalSession, onAllDetails: @escaping () -> Void) -> some View {
        if let goal = session.goal {
            GoalDetailV2View(
                goal: goal,
                session: session,
                isRunning: timerManager?.activeSession?.id == session.id,
                onStart: { handleV2Play(session) },
                onAddEntry: { navigation.sessionToLogManually = session },
                onFinishBy: { v2.finishBySession = session },
                onMarkDone: { markDoneV2(session) },
                onMarkNotDone: { markNotDoneV2(session) },
                onSkip: {
                    if session.status == .skipped {
                        viewModel.sessionViewModel.resumeSession(session)
                    } else {
                        skip(session: session)
                    }
                    navigation.selectedSession = nil
                    v2.goalsTabSession = nil
                },
                onEdit: {
                    // The v2 editor covers time goals; steps / kcal / screen-time goals keep the classic one.
                    if goal.targetUnit == .seconds {
                        v2.goalEditor = GoalEditorV2Request(goal: goal)
                    } else {
                        goalEditorViewModel = GoalEditorViewModel(existingGoal: goal)
                    }
                },
                onAllDetails: onAllDetails,
                isOnTodayList: cachedFilteredSessions.contains { $0.id == session.id }
            )
            .environment(goalStore)
            // Zoom in from the tapped card (Today) or row (Goals tab).
            .navigationTransition(.zoom(sourceID: session.id, in: animation))
        }
    }

    @ViewBuilder
    func classicDetail(_ session: GoalSession) -> some View {
        if let timerManager, let goal = session.goal {
            GoalSessionDetailView(
                goal: goal,
                session: session,
                animation: animation,
                timerManager: timerManager,
                onMarkedComplete: {
                    v2.classicDetail = nil
                    v2.goalsTabClassic = nil
                    navigation.selectedSession = nil
                }
            )
            .tint(session.glowTheme.accent)
            .environment(goalStore)
        }
    }

    // MARK: Session

    /// Play on any v2 card: start (or pause) via the existing handler, then open Now playing.
    func handleV2Play(_ session: GoalSession) {
        let wasRunning = timerManager?.activeSession?.id == session.id
        // The same steps as a start from Siri or Shortcuts (V2Start).
        if V2Start.prepare(session, isRunning: wasRunning, context: modelContext) == .ticked, let goal = session.goal {
            if case .countPerDay? = goal.cardStatus().kind, var toast = CompletionIsland.toast(for: session, now: .now) {
                toast.actions = [.undo]
                CompletionIsland.shared.show(toast)   // dots fill in the island (haptic included)
            } else {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                withAnimation {
                    navigation.toastConfig = ToastConfig(message: "\(goal.title) · \(goal.cardStatus().line)", showUndo: true) {
                        withAnimation { V2Tick.undoLast(session, context: modelContext) }
                    }
                }
            }
            return
        }
        handleTimerToggle(for: session)
        if !wasRunning, timerManager?.activeSession?.id == session.id {
            navigation.showNowPlaying = true
        }
    }

    /// After adding time by hand: says what was added and takes it back on Undo.
    func offerUndo(of entry: HistoricalSession, in session: GoalSession) {
        let minutes = EditorFormat.minutes(max(1, Int((entry.duration / 60).rounded())))
        withAnimation {
            navigation.toastConfig = ToastConfig(message: "Added \(minutes) to \(session.title)", showUndo: true) {
                withAnimation {
                    session.day?.historicalSessions?.removeAll { $0.id == entry.id }
                    modelContext.delete(entry)
                }
                modelContext.safeSave()
            }
        }
    }

    func nowPlayingV2(session: GoalSession, activeSession: ActiveSessionDetails) -> some View {
        NowPlayingV2View(
            session: session,
            activeSessionDetails: activeSession,
            intervalTimer: timerManager?.intervalTimer ?? IntervalTimerManager(),
            onStopTapped: { handleTimerToggle(for: session) },
            onPauseTapped: {
                if activeSession.isPaused {
                    timerManager?.resumeTimer()
                } else {
                    timerManager?.pauseTimer()
                }
            },
            onAdjustStartTime: { adjustment in
                handleStartTimeAdjustment(for: session, adjustment: adjustment)
            },
            onMarkDone: { markDoneV2(session) },
            onTargetAlertChanged: { timerManager?.rescheduleGoalDoneNotification() }
        )
    }

    // MARK: Mark done

    /// Done for today whatever the timer says: a 10-minute goal finished in 7 still counts.
    /// Stops the timer first if this goal is running, so the time is kept.
    func markDoneV2(_ session: GoalSession) {
        if timerManager?.activeSession?.id == session.id { handleTimerToggle(for: session) }
        withAnimation { timerManager?.markGoalAsDone(session: session, day: session.day ?? day, context: modelContext) }
    }

    /// Takes back a "mark as done"; time logged stays.
    func markNotDoneV2(_ session: GoalSession) {
        withAnimation { session.markedComplete = false }
        modelContext.safeSave()
    }

    func sessionCompleteV2(_ data: CelebrationData) -> some View {
        SessionCompleteV2View(
            data: data,
            goal: goals.first { $0.id == data.goalID },
            onStartSuggested: { session in
                navigation.celebrationData = nil
                handleV2Play(session)
            },
            onDismiss: { navigation.celebrationData = nil }
        )
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: Covers

    @ViewBuilder
    var v2RecapCover: some View {
        if let data = v2.recapData {
            RecapV2View(
                data: data,
                onStartDay: {
                    v2.showRecap = false
                    v2.bannerVisible = false
                    if let first = data.plan.first { handleV2Play(first) }
                },
                onAdjust: {
                    v2.showRecap = false
                    navigation.showPlannerSheet = true
                }
            )
        }
    }

    var v2OnboardingCover: some View {
        OnboardingV2View(permissions: permissionsViewModel) { result in
            if let result { createGoal(from: result) }
            UserDefaults.v2.set(true, forKey: V2Keys.onboardingDone)
            v2.showOnboarding = false
        }
    }

    // MARK: Hooks (all no-ops while v2 is off)

    /// Changes whenever the running session or its pause state changes.
    var v2ActiveKey: String {
        guard let a = timerManager?.activeSession else { return "none" }
        return "\(a.id.uuidString)-\(a.isPaused)"
    }

    func v2OnAppear() {
        guard useV2Design else { return }
        MomentStore.shared.migrateIfNeeded(goals: goals)
        if !UserDefaults.v2.bool(forKey: V2Keys.onboardingDone) {
            if goals.filter({ $0.status == .active }).isEmpty {
                v2.showOnboarding = true
            } else {
                UserDefaults.v2.set(true, forKey: V2Keys.onboardingDone)
            }
        }
        v2BecameActive()
        v2CheckTriage()
    }

    /// README §18.3 — offer triage once when the goals ask far more than the week had
    /// (≥ 8 active goals and everything-in-focus > 1.5 × free time).
    func v2CheckTriage() {
        guard useV2Design, !FocusStore.shared.triageDone, !v2.showOnboarding else { return }
        let active = goals.filter { $0.status == .active }
        CapacityModel.shared.refresh()
        let candidates = active.map { $0.focusCandidate() }
        if FocusPlanner.needsTriage(candidates, freeMinutes: CapacityModel.shared.freeMinutes) {
            v2.showTriage = true
        }
    }

    /// The morning overview for the coming week (Me → Notifications).
    func v2ScheduleOverview() {
        V2Notifications.scheduleOverview(goals: useV2Design ? goals : [])
        WeeklyReviewSettings.schedule()
    }

    func v2BecameActive() {
        guard useV2Design else { return }
        v2ScheduleOverview()
        PlaceMonitor.shared.refresh()
        FinishByStore.shared.sync(sessions: Array(sessions))
        FinishByStore.shared.timerChanged()
        BountyStore.shared.closeWhenOver()
        WindDownManager.shared.apply()
        PairedAppsManager.shared.sessionDidChange(
            theme: miniPlayerV2Session?.glowTheme,
            isPaused: timerManager?.activeSession?.isPaused ?? false
        )
        let raw = UserDefaults.v2.string(forKey: V2Keys.lastLaunchSource)
        UserDefaults.v2.removeObject(forKey: V2Keys.lastLaunchSource)
        let source = raw.flatMap(LaunchSource.init(rawValue:)) ?? .appIcon

        Task { @MainActor in
            // Let refreshGoals / deep links settle first.
            try? await Task.sleep(for: .milliseconds(400))
            let data = RecapData.build(goals: goals, todaySessions: cachedFilteredSessions)
            let presentation = RecapCoordinator.presentation(data: data, source: source)
            v2.recapData = data
            switch presentation {
            case .fullScreen:
                v2.showRecap = true
                v2.bannerVisible = false
            case .banner:
                v2.bannerVisible = true
            case .none:
                break
            }
        }
    }

    func v2SessionChanged() {
        guard useV2Design else { return }
        PairedAppsManager.shared.sessionDidChange(
            theme: miniPlayerV2Session?.glowTheme,
            isPaused: timerManager?.activeSession?.isPaused ?? false
        )
    }

    private var miniPlayerV2Session: GoalSession? {
        guard let id = timerManager?.activeSession?.id else { return nil }
        return sessions.first { $0.id == id }
    }

    // MARK: Onboarding → first goal

    func createGoal(from r: OnboardingResult) {
        guard !r.title.isEmpty else { return }
        let goal = Goal(title: r.title)
        goal.iconName = r.theme.symbol
        goal.targetUnit = .seconds
        goal.unifiedDailyTarget = Double(r.minutesPerSession * 60)
        // Spread the slots across the week (Calendar weekdays, 2 = Monday).
        let spread: [[Int]] = [[4], [2, 5], [2, 4, 6], [2, 4, 6, 1], [2, 3, 4, 5, 6], [2, 3, 4, 5, 6, 7], [1, 2, 3, 4, 5, 6, 7]]
        for weekday in spread[min(max(r.timesPerWeek, 1), 7) - 1] {
            goal.setTimes(Set(TimeOfDay.allCases), forWeekday: weekday)
        }
        modelContext.insert(goal)
        try? modelContext.save()
    }
}
