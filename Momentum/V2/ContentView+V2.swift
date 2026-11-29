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
}

extension ContentView {

    // MARK: Tabs

    var todayV3Content: some View {
        TodayV3View(
            sessions: cachedFilteredSessions,
            activeSessionID: timerManager?.activeSession?.id,
            weatherText: weatherManager.currentWeather == nil ? nil : weatherManager.weatherDisplayString,
            weatherSymbol: weatherManager.currentWeather == nil ? nil : weatherManager.weatherIcon,
            placeText: nil,
            weatherCondition: weatherManager.getCurrentCondition(),
            recap: v2.bannerVisible ? v2.recapData : nil,
            onPlay: { session in handleV2Play(session) },
            onOpen: { session in navigation.selectedSession = session },
            onPlanner: { navigation.showPlannerSheet = true },
            onNewGoal: { goalEditorViewModel = GoalEditorViewModel() },
            onOpenRecap: { v2.showRecap = true },
            onCloseRecap: { withAnimation { v2.bannerVisible = false } }
        )
        .navigationDestination(item: $navigation.selectedSession) { session in
            v2GoalDetail(session, onAllDetails: { v2.classicDetail = session })
        }
        .navigationDestination(item: $v2.classicDetail) { session in
            classicDetail(session)
        }
    }

    var goalsTabV2Content: some View {
        GoalsTabV2(
            goals: goals,
            todaySessions: Array(sessions),
            activeSessionID: timerManager?.activeSession?.id,
            onPlay: { session in handleV2Play(session) },
            onOpen: { session in v2.goalsTabSession = session },
            onNewGoal: { goalEditorViewModel = GoalEditorViewModel() }
        )
        .navigationDestination(item: $v2.goalsTabSession) { session in
            v2GoalDetail(session, onAllDetails: { v2.goalsTabClassic = session })
        }
        .navigationDestination(item: $v2.goalsTabClassic) { session in
            classicDetail(session)
        }
    }

    var statsV2Content: some View {
        StatsV2View(goals: goals)
    }

    var meV2Content: some View {
        MeV2View(
            goals: goals,
            permissions: permissionsViewModel,
            onOpenAllSettings: { navigation.showSettings = true },
            onReplayOnboarding: { v2.showOnboarding = true }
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
                onSkip: {
                    skip(session: session)
                    navigation.selectedSession = nil
                    v2.goalsTabSession = nil
                },
                onEdit: { goalEditorViewModel = GoalEditorViewModel(existingGoal: goal) },
                onAllDetails: onAllDetails
            )
            .environment(goalStore)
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
            .tint(session.glowTheme.ink)
            .environment(goalStore)
        }
    }

    // MARK: Session

    /// Play on any v2 card: start (or pause) via the existing handler, then open Now playing.
    func handleV2Play(_ session: GoalSession) {
        let wasRunning = timerManager?.activeSession?.id == session.id
        if let goalID = session.goal?.id { NudgeLedger.shared.resolve(goalID: goalID, outcome: .started) }
        handleTimerToggle(for: session)
        if !wasRunning, timerManager?.activeSession?.id == session.id {
            navigation.showNowPlaying = true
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
            }
        )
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
    }

    func v2BecameActive() {
        guard useV2Design else { return }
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
