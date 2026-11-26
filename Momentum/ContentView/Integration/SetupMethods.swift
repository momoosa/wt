//
//  SetupMethods.swift
//  Momentum
//
//  Extracted from ContentView.swift — Setup, lifecycle, and goals change handling
//

import SwiftUI
import SwiftData
import MomentumKit
import HealthKit
import CoreLocation
import UserNotifications
import OSLog

// MARK: - Setup Methods

extension ContentView {

    /// Presents the planner half sheet ("plan ahead") once per calendar day, on the
    /// first open of the day, without animation. It stays out of the way otherwise: it only surfaces when the
    /// user is idle at the Home tab (no sheet, editor, or session in progress) and has
    /// at least one active goal to summarise. Dismissing it is a normal sheet swipe.
    func maybeShowDailySummary() {
        guard dailySummaryEnabled else { return }

        // Already shown today? `lastDailySummaryDay` holds the start-of-day timestamp
        // of the last presentation; only surface again once a new day has started.
        let todayStart = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        guard lastDailySummaryDay < todayStart else { return }

        // Only when idle at the Home root, with something worth summarising.
        guard navigation.selectedTab == .home,
              !navigation.showPlannerSheet,
              !navigation.showNowPlaying,
              !navigation.showAllGoals,
              !navigation.showSettings,
              !navigation.showDayOverview,
              !navigation.showIntervalFlow,
              navigation.selectedSession == nil,
              navigation.sessionToLogManually == nil,
              goalEditorViewModel == nil,
              goals.contains(where: { $0.status == .active })
        else { return }

        lastDailySummaryDay = todayStart
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            navigation.showPlannerSheet = true
        }
    }

    func setupOnAppear() {
        // Guard against re-running setup (e.g., if .task re-fires)
        guard !hasCompletedSetup else { return }
        hasCompletedSetup = true
        
        // Sync ViewModel's timerManager with ContentView's (ViewModel is injected from WeektimeApp)
        viewModel.timerManager = timerManager

        // Initialize timer manager if needed
        if timerManager == nil {
            let manager = SessionTimerManager(goalStore: goalStore, modelContext: modelContext)
            
            // Set up callback for external changes (e.g., widget stopping timer)
            manager.onExternalChange = { [weak manager] in
                // Note: SwiftData automatically tracks changes from other contexts
                // We just need to reload the timer state to sync with UserDefaults
                manager?.loadTimerState(sessions: sessions)
            }
            
            timerManager = manager
        }
        
        // Load saved timer states from UserDefaults
        timerManager?.loadTimerState(sessions: sessions)
        
        // Update GoalStore for App Intents
        goalStore.goals = goals
        goalStore.sessions = sessions
        
        // Critical path: create missing sessions immediately so UI is populated
        refreshGoals()
        
        // Defer non-critical work so it doesn't compete with the first render, and
        // stagger it so it doesn't all land at once. Tasks are tracked for
        // cancellation on view disappear.
        backgroundTasks.append(Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            // Calendar events are supplementary UI
            fetchNextCalendarEvent()
            // Rewrites the weekly plan and reloads widgets; nothing on screen needs it
            regenerateWeeklyPlan()
        })

        backgroundTasks.append(Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            // HealthKit sync runs async and updates state when done
            syncHealthKitData()
            
            // Start HealthKit observers for real-time updates (e.g., when steps
            // change while the app is open or shortly after returning to foreground)
            viewModel.startHealthKitObservers(for: goals) { [self] in
                syncHealthKitData()
            }
        })

        backgroundTasks.append(Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            // Auto-plan once per day on launch if we haven't already
            await checkAndRunAutoPlan()
        })

        backgroundTasks.append(Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            // Reschedule notifications for all goals with notifications enabled
            await rescheduleGoalNotifications()
        })
        
        // Initialize weather data asynchronously in background to avoid blocking launch
        // Skip if location permission hasn't been granted yet — the permissions screen handles this
        if CLLocationManager().authorizationStatus != .notDetermined {
            backgroundTasks.append(Task(priority: .background) {
                weatherManager.refreshWeatherIfNeeded()
            })
        }
    }
    
    /// Reschedule notifications for all goals with schedule notifications enabled
    @MainActor
    func rescheduleGoalNotifications() async {
        // Skip if notification permission hasn't been granted yet — the permissions screen handles this
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard settings.authorizationStatus != .notDetermined else { return }
        
        let notificationManager = GoalNotificationManager()
        
        // Get all active goals with schedule notifications enabled
        let notificationGoals = goals.filter { $0.scheduleNotificationsEnabled && $0.hasSchedule && $0.status == .active }
        
        guard !notificationGoals.isEmpty else {
            AppLogger.notifications.debug("No goals with notifications enabled")
            return
        }
        
        AppLogger.notifications.info("Rescheduling notifications for \(notificationGoals.count) goals...")
        
        do {
            try await notificationManager.rescheduleAllGoals(goals: notificationGoals)
        } catch {
            AppLogger.notifications.error("Failed to reschedule notifications: \(error)")
        }
    }
    
    /// Check if we should auto-plan and run it if needed
    func checkAndRunAutoPlan() async {
        AppLogger.planner.debug("Auto-plan check: hasAutoPlannedToday=\(planningViewModel.hasAutoPlannedToday), goals.count=\(goals.count)")
        
        // Skip if we've already auto-planned in this session (prevents duplicate runs)
        guard !planningViewModel.hasAutoPlannedToday else {
            AppLogger.planner.debug("Skipping: already planned in this session")
            return
        }
        
        // Mark as started immediately to prevent concurrent runs
        planningViewModel.hasAutoPlannedToday = true
        
        // Skip if there are no goals
        guard !goals.isEmpty else {
            AppLogger.planner.debug("Skipping: no goals available")
            planningViewModel.hasAutoPlannedToday = false // Reset so it can try again if goals are added
            return
        }
        
        // Check if less than 1 hour has passed since last plan generation
        let currentTime = Date().timeIntervalSince1970
        let timeSinceLastPlan = currentTime - lastPlanGeneratedTimestamp
        let oneHourInSeconds: Double = 3600
        
        if lastPlanGeneratedTimestamp > 0 && timeSinceLastPlan < oneHourInSeconds {
            let remainingMinutes = Int((oneHourInSeconds - timeSinceLastPlan) / 60)
            AppLogger.planner.debug("Skipping: Plan generated \(Int(timeSinceLastPlan / 60)) minutes ago. Will regenerate in \(remainingMinutes) minutes")
            planningViewModel.hasAutoPlannedToday = false // Reset so it can try again later
            return
        }
        
        AppLogger.planner.info("Starting auto-plan...")
        
        
        await generateDailyPlan()
    }
    
    /// Update recommendation reasons for existing planned sessions
    func updateExistingSessionReasons() async {
        await MainActor.run {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                for session in sessions where session.plannedStartTime != nil {
                    guard let goal = session.goal else { continue }
                    let reasons = calculateRecommendationReasons(for: session, goal: goal)
                    session.recommendationReasons = reasons
                }
                modelContext.safeSave(showingToast: $navigation.toastConfig)
            }
        }
    }
    
    func handleGoalsChange(old: [Goal], new: [Goal]) {
        // Refresh sessions to match the updated goals
        refreshGoals()
        
        // Only sync HealthKit if new HealthKit-enabled goals were added
        let newHealthKitGoals = new.filter { newGoal in
            newGoal.healthKitSyncEnabled &&
            newGoal.healthKitMetric != nil &&
            !old.contains(where: { $0.id == newGoal.id })
        }
        
        if !newHealthKitGoals.isEmpty {
            backgroundTasks.append(Task {
                let newMetrics = newHealthKitGoals.compactMap { $0.healthKitMetric }
                if !newMetrics.isEmpty {
                    do {
                        try await healthKitManager.requestAuthorization(for: newMetrics)
                    } catch {
                        AppLogger.healthKit.error("HealthKit authorization failed for new goals: \(error)")
                    }
                }
                // Only sync for the newly added goals
                syncHealthKitData()
            })
        }
    }
}
