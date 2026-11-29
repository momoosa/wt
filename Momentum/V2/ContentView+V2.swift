//
//  ContentView+V2.swift
//  Momentum — v2 design
//
//  Wires the v2 screens into the existing ContentView behind the
//  "useV2Design" setting (Settings → Design → Momentum v2). Everything else —
//  timers, ranking, detail screen, planner — is the existing code.
//

import SwiftUI
import MomentumKit

extension ContentView {

    /// Home tab content when v2 is on.
    var todayV3Content: some View {
        TodayV3View(
            sessions: cachedFilteredSessions,
            activeSessionID: timerManager?.activeSession?.id,
            weatherText: weatherManager.currentWeather == nil ? nil : weatherManager.weatherDisplayString,
            weatherSymbol: weatherManager.currentWeather == nil ? nil : weatherManager.weatherIcon,
            placeText: nil,
            onPlay: { session in handleV2Play(session) },
            onOpen: { session in navigation.selectedSession = session },
            onPlanner: { navigation.showPlannerSheet = true }
        )
        .navigationDestination(item: $navigation.selectedSession) { session in
            if let timerManager, let goal = session.goal {
                GoalSessionDetailView(
                    goal: goal,
                    session: session,
                    animation: animation,
                    timerManager: timerManager,
                    onMarkedComplete: { navigation.selectedSession = nil }
                )
                .tint(session.glowTheme.ink)
                .environment(goalStore)
            }
        }
    }

    /// Play on any v2 card: start (or pause) via the existing handler, then open Now playing.
    func handleV2Play(_ session: GoalSession) {
        let wasRunning = timerManager?.activeSession?.id == session.id
        handleTimerToggle(for: session)
        if !wasRunning, timerManager?.activeSession?.id == session.id {
            navigation.showNowPlaying = true
        }
    }

    /// Now playing v2 with the same callbacks as the classic view.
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
}
