//
//  SessionTimerManager.swift
//  MomentumKit
//
//  Created by Mo Moosa on 22/01/2026.
//

import SwiftUI
import SwiftData
import MomentumKit
import Foundation
import AVFoundation
import OSLog

#if canImport(WidgetKit)
import WidgetKit
#endif

#if canImport(UIKit)
import UIKit
#endif

#if canImport(ActivityKit)
import ActivityKit
#endif

/// Manages timer state and historical session creation for goal sessions
@Observable
public final class SessionTimerManager {
    /// The currently active session being timed
    public private(set) var activeSession: ActiveSessionDetails?
    
    /// Callback when external changes are detected (e.g., widget stopped the timer)
    public var onExternalChange: (() -> Void)?
    
    /// Interval timer — persists across NowPlayingView presentations
    let intervalTimer = IntervalTimerManager()
    
    /// Current interval information derived from intervalTimer
    var currentIntervalName: String? {
        if intervalTimer.isActive {
            return intervalTimer.currentIntervalName
        }
        return nil
    }
    var intervalProgress: Double? {
        if intervalTimer.isActive {
            return intervalTimer.currentIntervalProgress
        }
        return nil
    }
    var intervalTimeRemaining: TimeInterval? {
        if intervalTimer.isActive {
            return TimeInterval(intervalTimer.secondsRemaining)
        }
        return nil
    }
    var intervalTimeElapsed: TimeInterval? {
        if intervalTimer.isActive {
            let duration = intervalTimer.currentIntervalSession?.interval?.durationSeconds ?? 0
            return TimeInterval(duration - intervalTimer.secondsRemaining)
        }
        return nil
    }
    
    private let goalStore: GoalStore
    private let modelContext: ModelContext
    private let healthKitManager = HealthKitManager()
    private var userDefaultsObserver: NSObjectProtocol?
    
    /// Tracks if we're currently processing a stopped session to prevent duplicate handling
    private var isProcessingStoppedSession = false
    
    #if canImport(ActivityKit)
    private var liveActivity: Activity<MomentumWidgetAttributes>?
    private var liveActivityUpdateCounter: Int = 0
    #endif
    
    // MARK: - UserDefaults Keys for Timer Persistence
    private let activeSessionElapsedTimeKey = "ActiveSessionElapsedTimeV1"
    private let activeSessionStartDateKey = "ActiveSessionStartDateV1"
    private let activeSessionOriginalStartDateKey = "ActiveSessionOriginalStartDateV1"
    private let activeSessionIDKey = "ActiveSessionIDV1"
    
    // App Group identifier for sharing data with widgets
    private let appGroupIdentifier = "group.com.moosa.momentum.ios"
    
    // Shared UserDefaults for widget communication
    private var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupIdentifier)
    }
    
    public init(goalStore: GoalStore, modelContext: ModelContext) {
        self.goalStore = goalStore
        self.modelContext = modelContext
        setupUserDefaultsObservation()
        setupExternalChangeNotification()
    }
    
    deinit {
        if let observer = userDefaultsObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }
    
    // MARK: - UserDefaults Observation
    
    /// Sets up observation of UserDefaults changes from widgets
    private func setupUserDefaultsObservation() {
        // UserDefaults.didChangeNotification doesn't work across processes
        // Instead, we'll check for changes when the app becomes active
        #if os(iOS)
        userDefaultsObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.checkForExternalChanges()
        }
        #endif
    }
    
    /// Sets up observation for external change notifications from intents
    private func setupExternalChangeNotification() {
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("SessionTimerExternalChange"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            AppLogger.sessionTimer.debug("Received external change notification from intent")
            self?.checkForExternalChanges()
        }
        
        #if os(iOS)
        // Observe toggle requests from Watch
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("ToggleTimerFromWatch"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let sessionID = notification.userInfo?["sessionID"] as? UUID else { return }
            AppLogger.sessionTimer.info("Received toggle timer request from Watch for session: \(sessionID)")
            Task { @MainActor in
                await self?.handleToggleFromWatch(sessionID: sessionID)
            }
        }
        
        // Observe start timer requests from Watch
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("StartTimerFromWatch"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let sessionID = notification.userInfo?["sessionID"] as? UUID else { return }
            AppLogger.sessionTimer.info("Received start timer request from Watch for session: \(sessionID)")
            Task { @MainActor in
                await self?.handleStartFromWatch(sessionID: sessionID)
            }
        }
        
        // Observe quick log requests from Watch
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("QuickLogFromWatch"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let sessionID = notification.userInfo?["sessionID"] as? UUID,
                  let minutes = notification.userInfo?["minutes"] as? Int else { return }
            AppLogger.sessionTimer.info("Received quick log request from Watch for session: \(sessionID), minutes: \(minutes)")
            Task { @MainActor in
                await self?.handleQuickLogFromWatch(sessionID: sessionID, minutes: minutes)
            }
        }
        #endif
    }
    
    /// Handles toggle timer request from Watch
    @MainActor
    private func handleToggleFromWatch(sessionID: UUID) async {
        AppLogger.sessionTimer.info("handleToggleFromWatch: Processing toggle for session \(sessionID)")
        
        // Fetch the session and today's day
        let descriptor = FetchDescriptor<GoalSession>(
            predicate: #Predicate { $0.id == sessionID }
        )
        
        guard let session = try? modelContext.fetch(descriptor).first else {
            AppLogger.sessionTimer.error("handleToggleFromWatch: Session not found")
            return
        }
        
        // Get today's day
        let calendar = Calendar.current
        let todayComponents = calendar.dateComponents([.year, .month, .day], from: Date())
        
        let dayDescriptor = FetchDescriptor<Day>()
        guard let allDays = try? modelContext.fetch(dayDescriptor),
              let today = allDays.first(where: { day in
                  let dayComponents = calendar.dateComponents([.year, .month, .day], from: day.startDate)
                  return dayComponents.year == todayComponents.year &&
                         dayComponents.month == todayComponents.month &&
                         dayComponents.day == todayComponents.day
              }) else {
            AppLogger.sessionTimer.error("handleToggleFromWatch: Today not found")
            return
        }
        
        // Use the existing toggleTimer method
        toggleTimer(for: session, in: today)
    }
    
    /// Handles start timer request from Watch
    @MainActor
    private func handleStartFromWatch(sessionID: UUID) async {
        AppLogger.sessionTimer.info("handleStartFromWatch: Processing start for session \(sessionID)")
        
        // Fetch the session
        let descriptor = FetchDescriptor<GoalSession>(
            predicate: #Predicate { $0.id == sessionID }
        )
        
        guard let session = try? modelContext.fetch(descriptor).first else {
            AppLogger.sessionTimer.error("handleStartFromWatch: Session not found")
            return
        }
        
        // Use the existing startTimer method
        startTimer(for: session)
    }
    
    /// Handles quick log request from Watch - adds time without starting timer
    @MainActor
    private func handleQuickLogFromWatch(sessionID: UUID, minutes: Int) async {
        AppLogger.sessionTimer.info("handleQuickLogFromWatch: Processing quick log for session \(sessionID), minutes: \(minutes)")
        
        // Fetch the session
        let descriptor = FetchDescriptor<GoalSession>(
            predicate: #Predicate { $0.id == sessionID }
        )
        
        guard let session = try? modelContext.fetch(descriptor).first else {
            AppLogger.sessionTimer.error("handleQuickLogFromWatch: Session not found")
            return
        }
        
        // Get today
        let calendar = Calendar.current
        let todayComponents = calendar.dateComponents([.year, .month, .day], from: Date())
        
        let dayDescriptor = FetchDescriptor<Day>()
        guard let allDays = try? modelContext.fetch(dayDescriptor),
              let today = allDays.first(where: { day in
                  let dayComponents = calendar.dateComponents([.year, .month, .day], from: day.startDate)
                  return dayComponents.year == todayComponents.year &&
                         dayComponents.month == todayComponents.month &&
                         dayComponents.day == todayComponents.day
              }) else {
            AppLogger.sessionTimer.error("handleQuickLogFromWatch: Today not found")
            return
        }
        
        // Create a historical session for the quick log
        let duration = TimeInterval(minutes * 60)
        let now = Date()
        let startDate = now.addingTimeInterval(-duration)
        
        let historicalSession = HistoricalSession(
            title: session.goal?.title ?? "Quick Log",
            start: startDate,
            end: now,
            needsHealthKitRecord: false
        )
        historicalSession.goalIDs = [session.goal?.id.uuidString ?? ""]
        
        // Add to today and insert into context
        modelContext.insert(historicalSession)
        today.historicalSessions?.append(historicalSession)
        
        do {
            try modelContext.save()
            AppLogger.sessionTimer.info("Quick log saved: \(minutes) minutes for session \(sessionID)")
            
            #if os(iOS)
            // Haptic feedback
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            
            // Reload widgets
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
            #endif
        } catch {
            AppLogger.sessionTimer.error("Failed to save quick log: \(error.localizedDescription)")
        }
    }
    
    /// Handles a session that was stopped externally (from widget/Live Activity)
    @MainActor
    private func handleStoppedSession(sessionID: String) async {
        AppLogger.sessionTimer.debug("handleStoppedSession: Called for session \(sessionID)")
        AppLogger.sessionTimer.debug("handleStoppedSession: Thread = \(Thread.isMainThread ? "MAIN" : "BACKGROUND")")
        
        guard let defaults = sharedDefaults else {
            AppLogger.sessionTimer.error("handleStoppedSession: No shared defaults")
            return
        }
        
        // Get the elapsed time that was accumulated
        let elapsedTime = defaults.double(forKey: activeSessionElapsedTimeKey)
        AppLogger.sessionTimer.debug("handleStoppedSession: Elapsed time = \(elapsedTime)s")
        
        // Check all relevant keys
        let allKeys = defaults.dictionaryRepresentation().filter { $0.key.contains("Session") || $0.key.contains("Elapsed") || $0.key.contains("Active") }
        AppLogger.sessionTimer.debug("handleStoppedSession: All session-related keys in UserDefaults:")
        for (key, value) in allKeys {
            AppLogger.sessionTimer.debug("   - \(key): \(String(describing: value))")
        }
        
        guard elapsedTime > 0 else {
            AppLogger.sessionTimer.warning("SessionTimerManager: No elapsed time for stopped session (elapsed=\(elapsedTime))")
            defaults.removeObject(forKey: activeSessionElapsedTimeKey)
            return
        }
        
        // Find the session in the data store
        guard let sessionUUID = UUID(uuidString: sessionID) else {
            AppLogger.sessionTimer.warning("SessionTimerManager: Invalid session ID")
            return
        }
        
        let context = modelContext
        let descriptor = FetchDescriptor<GoalSession>(
            predicate: #Predicate { $0.id == sessionUUID }
        )
        
        // Fetch the session - if it doesn't exist, the goal was likely deleted (cascade)
        guard let session = try? context.fetch(descriptor).first else {
            AppLogger.sessionTimer.warning("SessionTimerManager: Session not found for ID \(sessionUUID) - goal may have been deleted")
            defaults.removeObject(forKey: activeSessionElapsedTimeKey)
            defaults.removeObject(forKey: "StoppedSessionIDV1")
            defaults.synchronize()
            return
        }
        
        // Access the goal directly from the session
        guard let goal = session.goal else {
            AppLogger.sessionTimer.error("handleStoppedSession: Session has no goal")
            return
        }
        let sessionTitle = session.title
        let goalID = goal.id.uuidString
        
        AppLogger.sessionTimer.debug("handleStoppedSession: Found session '\(sessionTitle)' for goal '\(goal.title)'")
        
        // Create historical session from accumulated time
        let endDate = Date()
        let startDate = endDate.addingTimeInterval(-elapsedTime)
        let historicalSession = HistoricalSession(
            title: sessionTitle,
            start: startDate,
            end: endDate,
            healthKitType: nil,
            needsHealthKitRecord: false
        )
        historicalSession.goalIDs = [goalID]
        
        AppLogger.sessionTimer.debug("handleStoppedSession: Creating historical session from \(startDate) to \(endDate)")
        
        session.day?.add(historicalSession: historicalSession)
        context.insert(historicalSession)
        
        // Clear elapsed time (flag was already cleared by caller)
        defaults.removeObject(forKey: activeSessionElapsedTimeKey)
        defaults.synchronize()
        
        do {
            try context.save()
            AppLogger.sessionTimer.info("SessionTimerManager: Created historical session for stopped session (elapsed: \(elapsedTime)s)")
        } catch {
            AppLogger.sessionTimer.error("SessionTimerManager: Failed to save historical session: \(error)")
        }
    }
    
    /// Syncs a session started from the widget to the main app
    @MainActor
    private func syncExternalSessionToApp(sessionID: String) async {
        AppLogger.sessionTimer.debug("syncExternalSessionToApp: Syncing session \(sessionID) from widget to app")
        
        guard let defaults = sharedDefaults else {
            AppLogger.sessionTimer.error("syncExternalSessionToApp: No shared defaults")
            return
        }
        
        // Find the session in the model context
        guard let sessionUUID = UUID(uuidString: sessionID) else {
            AppLogger.sessionTimer.error("syncExternalSessionToApp: Invalid session UUID")
            return
        }
        
        let fetchDescriptor = FetchDescriptor<GoalSession>(
            predicate: #Predicate { $0.id == sessionUUID }
        )
        
        guard let session = try? modelContext.fetch(fetchDescriptor).first else {
            AppLogger.sessionTimer.error("syncExternalSessionToApp: Could not find session")
            return
        }
        
        // Get elapsed time and start date from UserDefaults
        let elapsedTime = defaults.double(forKey: activeSessionElapsedTimeKey)
        let startDateInterval = defaults.double(forKey: activeSessionStartDateKey)
        let startDate = startDateInterval > 0 ? Date(timeIntervalSince1970: startDateInterval) : Date()
        
        AppLogger.sessionTimer.debug("syncExternalSessionToApp: Creating ActiveSessionDetails with elapsed=\(elapsedTime)s, start=\(startDate)")
        
        // Create ActiveSessionDetails
        let newActiveSession = ActiveSessionDetails(
            id: session.id,
            startDate: startDate,
            elapsedTime: elapsedTime,
            dailyTarget: session.targetUnit.isTimeBased ? session.unifiedTargetValue : 0
        ) {
            // Callback when target is reached
            self.onTargetReached(for: session)
        }
        newActiveSession.unifiedTargetValue = session.unifiedTargetValue
        newActiveSession.targetUnit = session.targetUnit
        if !session.targetUnit.isTimeBased {
            newActiveSession.metricValue = session.currentValue
        }
        
        activeSession = newActiveSession
        
        // Wire up the onTick callback to update Live Activity
        newActiveSession.onTick = { [weak self] in
            self?.updateFromActiveSession()
        }
        
        newActiveSession.startUITimer()
        
        // Start Live Activity (widget extensions cannot create Live Activities, only the main app can)
        #if canImport(ActivityKit)
        AppLogger.sessionTimer.debug("syncExternalSessionToApp: Creating Live Activity from main app")
        startLiveActivity(for: session, activeSession: newActiveSession)
        
        // Clear the flag now that we've created the Live Activity
        defaults.removeObject(forKey: "ShouldStartLiveActivity")
        defaults.synchronize()
        #else
        startLiveActivity(for: session, activeSession: newActiveSession)
        #endif
        
        AppLogger.sessionTimer.info("syncExternalSessionToApp: Session synced successfully")
    }
    
    /// Checks if timer state was changed externally (e.g., by widget) and syncs
    public func checkForExternalChanges() {
        AppLogger.sessionTimer.debug("checkForExternalChanges: Called")
        
        guard let defaults = sharedDefaults else {
            AppLogger.sessionTimer.error("checkForExternalChanges: No shared defaults")
            return
        }
        
        let storedSessionID = defaults.string(forKey: activeSessionIDKey)
        let pausedSessionID = defaults.string(forKey: "PausedSessionIDV1")
        let stoppedSessionID = defaults.string(forKey: "StoppedSessionIDV1")
        let currentSessionID = activeSession?.id.uuidString
        
        AppLogger.sessionTimer.debug("checkForExternalChanges: stored=\(storedSessionID ?? "nil"), paused=\(pausedSessionID ?? "nil"), stopped=\(stoppedSessionID ?? "nil"), current=\(currentSessionID ?? "nil")")
        
        // Check if a session was stopped externally and needs to be saved
        if let stoppedSessionID = stoppedSessionID, !isProcessingStoppedSession {
            AppLogger.sessionTimer.debug("SessionTimerManager: Found stopped session \(stoppedSessionID), creating historical session")
            
            // Clear the flag immediately to prevent re-processing
            defaults.removeObject(forKey: "StoppedSessionIDV1")
            defaults.synchronize()
            
            // Mark as processing
            isProcessingStoppedSession = true
            
            Task { @MainActor in
                await self.handleStoppedSession(sessionID: stoppedSessionID)
                self.isProcessingStoppedSession = false
            }
        }
        
        #if canImport(ActivityKit)
        // Check if Live Activity needs to be ended (stopped but not paused)
        if let activity = liveActivity {
            let activitySessionID = activity.attributes.sessionID
            // If the activity's session is not active and not paused, end it
            if storedSessionID != activitySessionID && pausedSessionID != activitySessionID {
                AppLogger.sessionTimer.debug("SessionTimerManager: Live Activity session is stopped, ending it")
                endLiveActivity()
            }
        }
        #endif
        
        // Check if a paused session was resumed (storedSessionID matches and pausedSessionID is cleared)
        if let activeSession, activeSession.isPaused {
            // If the session is marked as paused but storedSessionID now matches (resumed)
            if storedSessionID == activeSession.id.uuidString {
                AppLogger.sessionTimer.debug("SessionTimerManager: Session resumed")
                activeSession.isPaused = false
                activeSession.startUITimer()
                
                // Notify that external change occurred so UI can refresh
                Task { @MainActor in
                    self.onExternalChange?()
                }
            }
        }
        
        // If states don't match, something changed externally
        if storedSessionID != currentSessionID {
            AppLogger.sessionTimer.debug("SessionTimerManager: Detected external state change")
            AppLogger.sessionTimer.debug("   Current: \(currentSessionID ?? "none"), Stored: \(storedSessionID ?? "none"), Paused: \(pausedSessionID ?? "none")")
            
            // Stop current timer if we have one but it's not active (and not paused)
            if let activeSession, storedSessionID == nil {
                // Check if it's paused instead of stopped
                if pausedSessionID == activeSession.id.uuidString {
                    AppLogger.sessionTimer.debug("   → Timer is paused (keeping session visible)")
                    activeSession.stopUITimer()
                    activeSession.isPaused = true
                    // Keep the session in activeSession so it remains visible in UI
                    // Don't end Live Activity - it's just paused
                    // The Live Activity will continue showing the paused state
                } else {
                    AppLogger.sessionTimer.debug("   → Stopping timer (was stopped externally)")
                    activeSession.stopUITimer()
                    self.activeSession = nil
                    // Live Activity already ended above if needed
                }
            }
            // Or if the session ID changed
            else if let activeSession, let storedID = storedSessionID, storedID != activeSession.id.uuidString {
                AppLogger.sessionTimer.debug("   → Stopping timer (different session started externally)")
                activeSession.stopUITimer()
                self.activeSession = nil
            }
            // New session started from widget (no current session, but stored session exists)
            else if activeSession == nil, let storedID = storedSessionID {
                AppLogger.sessionTimer.debug("   → New session started from widget, syncing to app")
                Task { @MainActor in
                    await self.syncExternalSessionToApp(sessionID: storedID)
                }
            }
            
            // Notify that external change occurred so UI can refresh
            Task { @MainActor in
                self.onExternalChange?()
            }
        }
    }
    
    // MARK: - Timer Control
    
    /// Starts or stops the timer for a given session
    public func toggleTimer(for session: GoalSession, in day: Day) {
        withAnimation(AnimationPresets.smoothSpring) {
            if let activeSession, activeSession.id == session.id {
                // Check if paused - if so, resume
                if activeSession.isPaused {
                    resumeTimer()
                } else {
                    // Stop the timer
                    stopTimer(for: session, in: day)
                }
            } else {
                // Start the timer
                startTimer(for: session)
            }
        }
    }
    
    /// Pauses the currently active timer without stopping it
    public func pauseTimer() {
        guard let activeSession, !activeSession.isPaused else { return }
        
        AppLogger.sessionTimer.debug("Pausing active session")
        
        // Accumulate elapsed time so far and mark as paused
        activeSession.accumulateElapsedTime()
        activeSession.isPaused = true
        
        // Stop the UI timer
        activeSession.stopUITimer()
        
        // Persist paused state
        guard let defaults = sharedDefaults else { return }
        defaults.set(activeSession.id.uuidString, forKey: "PausedSessionIDV1")
        defaults.set(activeSession.elapsedTime, forKey: activeSessionElapsedTimeKey)
        defaults.set(activeSession.startDate.timeIntervalSince1970, forKey: activeSessionStartDateKey)
        defaults.set(activeSession.originalStartDate.timeIntervalSince1970, forKey: activeSessionOriginalStartDateKey)
        defaults.synchronize()
        
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        
        #if os(iOS)
        HapticFeedbackManager.trigger(.medium)
        #endif
    }
    
    /// Resumes a paused timer
    public func resumeTimer() {
        guard let activeSession, activeSession.isPaused else { return }
        
        AppLogger.sessionTimer.debug("Resuming paused session")
        
        // Clear paused flag
        activeSession.isPaused = false
        
        // Restart the UI timer
        activeSession.startUITimer()
        
        // Update UserDefaults to mark as active
        guard let defaults = sharedDefaults else { return }
        defaults.set(activeSession.id.uuidString, forKey: activeSessionIDKey)
        defaults.removeObject(forKey: "PausedSessionIDV1")
        defaults.synchronize()
        
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        
        #if os(iOS)
        // Success haptic feedback
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        // Send timer state to Watch if we can find the session
        let sessionID = activeSession.id
        if let session = try? modelContext.fetch(FetchDescriptor<GoalSession>(
            predicate: #Predicate { $0.id == sessionID }
        )).first {
            WatchConnectivityManager.shared.sendTimerState(
                sessionID: sessionID,
                isActive: true,
                isPaused: false,
                elapsedTime: session.elapsedTime,
                startDate: activeSession.startDate,
                goalTitle: session.title,
                dailyTarget: session.unifiedTargetValue
            )
        }
        #endif
    }
    
    /// Starts a timer for the given session
    public func startTimer(for session: GoalSession) {
        // Stop any existing timer
        if let existingSession = activeSession {
            existingSession.stopUITimer()
        }
        
        // If this session was marked as complete, unmark it
        if session.markedComplete {
            session.markedComplete = false
            AppLogger.sessionTimer.debug("Unmarked session as complete - resuming work")
        }
        
        // Create new active session
        let newActiveSession = ActiveSessionDetails(
            id: session.id,
            startDate: .now,
            elapsedTime: session.elapsedTime,
            dailyTarget: session.targetUnit.isTimeBased ? session.unifiedTargetValue : 0
        ) {
            // Callback when target is reached
            self.onTargetReached(for: session)
        }
        newActiveSession.unifiedTargetValue = session.unifiedTargetValue
        newActiveSession.targetUnit = session.targetUnit
        if !session.targetUnit.isTimeBased {
            newActiveSession.metricValue = session.currentValue
        }
        
        activeSession = newActiveSession
        saveTimerState()
        
        // Wire up the onTick callback to update Live Activity
        newActiveSession.onTick = { [weak self] in
            self?.updateFromActiveSession()
        }
        
        newActiveSession.startUITimer()
        
        // Start Live Activity
        startLiveActivity(for: session, activeSession: newActiveSession)
        
        // Send start notification if enabled
        if session.goal?.scheduleNotificationsEnabled == true, let goal = session.goal {
            Task { @MainActor in
                let notificationManager = GoalNotificationManager()
                await notificationManager.sendSessionStartNotification(for: goal)
            }
        }
        
        #if os(iOS)
        // Success haptic feedback
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        #endif
    }
    
    /// Stops the timer and creates a historical session
    public func stopTimer(for session: GoalSession, in day: Day) {
        guard let activeSession, activeSession.id == session.id else { return }
        
        let startDate = activeSession.originalStartDate
        let endDate = Date.now
        
        // Save the session to create a historical entry
        let historicalSession = goalStore.save(
            session: session,
            in: day,
            startDate: startDate,
            endDate: endDate
        )
        
        // Write to HealthKit if the goal has a writable metric
        if let goal = session.goal,
           let metric = goal.healthKitMetric,
           metric.supportsWrite,
           goal.healthKitSyncEnabled == true,
           let historicalSession = historicalSession {
            Task { @MainActor in
                do {
                    _ = try await healthKitManager.writeSession(
                        metric: metric,
                        startDate: startDate,
                        endDate: endDate
                    )
                    
                    // Stays a Momentum session (healthKitType nil). Tagging it as a Health
                    // import made the next sync delete it: imports skip this app's own
                    // samples, so it looked like it had been removed from Health.
                    historicalSession.needsHealthKitRecord = false
                    
                    AppLogger.healthKit.info("Wrote session to HealthKit: \(metric.displayName)")
                } catch {
                    AppLogger.healthKit.error("Failed to write session to HealthKit: \(error)")
                }
            }
        }
        
        // Stop and clear the active session
        activeSession.stopUITimer()
        self.activeSession = nil
        saveTimerState()
        
        // End Live Activity
        endLiveActivity()
        
        #if os(iOS)
        // Play completion sound
        playCompletionSound()
        
        // Medium impact haptic feedback
        HapticFeedbackManager.trigger(.medium)
        
        // Notify Watch that timer stopped
        WatchConnectivityManager.shared.sendTimerStopped(sessionID: session.id)
        #endif
    }
    
    /// Gets the timer text for display
    public func timerText(for session: GoalSession) -> String? {
        guard let activeSession, activeSession.id == session.id else {
            return nil
        }
        return activeSession.timerText()
    }
    
    /// Checks if the given session is currently active
    public func isActive(_ session: GoalSession) -> Bool {
        return activeSession?.id == session.id
    }
    
    /// Clears the active session without creating a historical entry (for forced cleanup)
    public func clearActiveSession() {
        if let activeSession {
            activeSession.stopUITimer()
            self.activeSession = nil
            saveTimerState()
            endLiveActivity()
        }
    }
    
    // MARK: - Timer State Persistence
    
    /// Saves the current timer state to UserDefaults
    private func saveTimerState() {
        guard let defaults = sharedDefaults else {
            AppLogger.sessionTimer.warning("SessionTimerManager: Failed to access shared UserDefaults")
            return
        }
        
        if let activeSession {
            defaults.set(activeSession.id.uuidString, forKey: activeSessionIDKey)
            defaults.set(activeSession.startDate.timeIntervalSince1970, forKey: activeSessionStartDateKey)
            defaults.set(activeSession.originalStartDate.timeIntervalSince1970, forKey: activeSessionOriginalStartDateKey)
            defaults.set(activeSession.elapsedTime, forKey: activeSessionElapsedTimeKey)
        } else {
            defaults.removeObject(forKey: activeSessionStartDateKey)
            defaults.removeObject(forKey: activeSessionOriginalStartDateKey)
            defaults.removeObject(forKey: activeSessionIDKey)
            defaults.removeObject(forKey: activeSessionElapsedTimeKey)
        }
        
        // Force synchronization of UserDefaults
        defaults.synchronize()
        
        // Reload widgets when timer state changes
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
    
    /// Loads the timer state from UserDefaults on app launch
    public func loadTimerState(sessions: [GoalSession]) {
        // Check for stopped sessions first (in case app wasn't running when stopped)
        if let stoppedSessionID = sharedDefaults?.string(forKey: "StoppedSessionIDV1"),
           !isProcessingStoppedSession {
            AppLogger.sessionTimer.debug("loadTimerState: Found stopped session on app launch: \(stoppedSessionID)")
            
            // Clear the flag immediately to prevent re-processing
            sharedDefaults?.removeObject(forKey: "StoppedSessionIDV1")
            sharedDefaults?.synchronize()
            
            // Mark as processing
            isProcessingStoppedSession = true
            
            Task { @MainActor in
                await self.handleStoppedSession(sessionID: stoppedSessionID)
                self.isProcessingStoppedSession = false
            }
        }
        
        guard let defaults = sharedDefaults,
              let idString = defaults.string(forKey: activeSessionIDKey),
              let uuid = UUID(uuidString: idString) else {
            return
        }
        
        let timeInterval = defaults.double(forKey: activeSessionStartDateKey)
        let elapsed = defaults.double(forKey: activeSessionElapsedTimeKey)
        
        // Find the session to get the daily target
        guard let session = sessions.first(where: { $0.id == uuid }) else {
            // Session no longer exists, clear state
            saveTimerState()
            return
        }
        
        let startDate = Date(timeIntervalSince1970: timeInterval)
        let originalStartInterval = defaults.double(forKey: activeSessionOriginalStartDateKey)
        let originalStartDate = originalStartInterval > 0 ? Date(timeIntervalSince1970: originalStartInterval) : startDate
        
        // Recreate the active session
        let restoredSession = ActiveSessionDetails(
            id: uuid,
            startDate: startDate,
            elapsedTime: elapsed,
            dailyTarget: session.targetUnit.isTimeBased ? session.unifiedTargetValue : 0,
            originalStartDate: originalStartDate
        ) {
            self.onTargetReached(for: session)
        }
        restoredSession.unifiedTargetValue = session.unifiedTargetValue
        restoredSession.targetUnit = session.targetUnit
        if !session.targetUnit.isTimeBased {
            restoredSession.metricValue = session.currentValue
        }
        
        activeSession = restoredSession
        
        // Sync GoalSession.currentValue with the dynamic elapsed time
        let dynamicElapsed = elapsed + Date.now.timeIntervalSince(startDate)
        if session.targetUnit.isTimeBased {
            session.currentValue = dynamicElapsed
        }
        
        // Wire up the onTick callback to update Live Activity
        restoredSession.onTick = { [weak self] in
            self?.updateFromActiveSession()
        }
        
        restoredSession.startUITimer()
    }
    
    // MARK: - Session Actions
    
    /// Marks a goal as done by setting the completion flag
    public func markGoalAsDone(session: GoalSession, day: Day, context: ModelContext) {
        // Set the manual completion flag
        session.markedComplete = true
        
        // Mark all checklist items as complete
        if let checklist = session.checklist {
            for item in checklist {
                item.isCompleted = true
            }
        }
        
        // Save context
        try? context.save()
        
        // Send completion notification
        if session.goal?.completionNotificationsEnabled == true, let goal = session.goal {
            Task { @MainActor in
                let notificationManager = GoalNotificationManager()
                await notificationManager.sendCompletionNotification(
                    for: goal,
                    elapsedTime: session.elapsedTime
                )
            }
        }
    }
    
    // MARK: - Private Helpers
    
    private func onTargetReached(for session: GoalSession) {
        // Handle target reached event (e.g., send notification)
        #if os(iOS)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        #endif
        
        // Send completion notification if enabled
        if session.goal?.completionNotificationsEnabled == true, let goal = session.goal {
            Task { @MainActor in
                let notificationManager = GoalNotificationManager()
                await notificationManager.sendCompletionNotification(
                    for: goal,
                    elapsedTime: session.elapsedTime
                )
            }
        }
        // v2: the planner-bar island offers Keep going / Stop (README §20).
        let sessionID = session.id
        Task { @MainActor in NotificationCenter.default.post(name: .momentumTargetReached, object: sessionID) }
        print("🎯 Target reached for session: \(session.title)")
    }
    
    // MARK: - Live Activity Management
    
    #if canImport(ActivityKit)
    private func startLiveActivity(for session: GoalSession, activeSession: ActiveSessionDetails) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            AppLogger.sessionTimer.warning("Live Activities are not enabled")
            return
        }
        
        // End any existing activity
        endLiveActivity()
        
        let theme = session.goal?.resolvedTheme ?? ThemeStore.defaultPreset
        let attributes = MomentumWidgetAttributes(
            sessionID: session.id.uuidString,
            dayID: session.day?.id ?? "",
            goalTitle: session.title,
            dailyTarget: session.goal?.liveActivityTarget() ?? session.unifiedTargetValue,
            themeLight: (theme.lightColors.first ?? .gray).toHex(),
            themeDark: (theme.darkColors.last ?? .gray).toHex(),
            themeNeon: (theme.darkColors.first ?? .gray).toHex()
        )
        
        let contentState = MomentumWidgetAttributes.ContentState(
            elapsedTime: activeSession.elapsedTime,
            startDate: activeSession.startDate,
            isActive: true
        )
        
        do {
            liveActivity = try Activity.request(
                attributes: attributes,
                content: .init(state: contentState, staleDate: nil),
                pushType: nil
            )
            AppLogger.sessionTimer.info("Live Activity started: \(session.title)")
            
            // Set up observation of ActiveSessionDetails timer
            setupLiveActivityObservation()
        } catch {
            AppLogger.sessionTimer.error("Failed to start Live Activity: \(error)")
        }
    }
    
    private func setupLiveActivityObservation() {
        // Reset update counter
        liveActivityUpdateCounter = 0
        
        // The ActiveSessionDetails timer already fires every second
        // We'll update Live Activity every 5 ticks (5 seconds)
        // This happens automatically through observation in updateFromActiveSession()
    }
    
    /// Call this method from the ActiveSessionDetails timer callback
    public func updateFromActiveSession() {
        guard let activeSession = activeSession else { 
            AppLogger.sessionTimer.warning("updateFromActiveSession called but no active session")
            return 
        }
        
        // Calculate the true elapsed time: initial elapsed + time since timer started
        let dynamicElapsed = activeSession.elapsedTime + Date.now.timeIntervalSince(activeSession.startDate)
        
        // Sync GoalSession.currentValue so UI that reads session.progress stays accurate
        if let session = goalStore.sessions.first(where: { $0.id == activeSession.id }) {
            if session.targetUnit.isTimeBased {
                session.currentValue = dynamicElapsed
            } else {
                // For non-time goals, sync metric value from GoalSession (updated by HealthKit)
                activeSession.metricValue = session.currentValue
            }
        }
        
        #if canImport(ActivityKit)
        // Update Live Activity with the dynamic elapsed time
        updateLiveActivity(
            elapsedTime: dynamicElapsed,
            startDate: Date.now,
            isActive: true,
            intervalName: currentIntervalName
        )
        #endif
    }
    
    private func updateLiveActivity(elapsedTime: TimeInterval, startDate: Date, isActive: Bool, intervalName: String? = nil) {
        guard let activity = liveActivity else { return }
        
        Task {
            let contentState = MomentumWidgetAttributes.ContentState(
                elapsedTime: elapsedTime,
                startDate: startDate,
                isActive: isActive,
                currentIntervalName: intervalName
            )
            
            // Set staleDate to 1 second in the future to encourage frequent updates
            let staleDate = Date.now.addingTimeInterval(1)
            await activity.update(.init(state: contentState, staleDate: staleDate))
        }
    }
    
    private func endLiveActivity() {
        guard let activity = liveActivity else { return }
        
        // Reset update counter
        liveActivityUpdateCounter = 0
        
        Task {
            await activity.end(
                .init(state: activity.content.state, staleDate: nil),
                dismissalPolicy: .immediate
            )
            liveActivity = nil
            AppLogger.sessionTimer.info("Live Activity ended")
        }
    }
    #endif
    
    // MARK: - Sound Effects
    
    #if os(iOS)
    /// Plays a completion sound when a session ends
    private func playCompletionSound() {
        // Use system sound for session completion
        // You can replace this with a custom sound file by adding it to your project
        // and using: AudioServicesPlaySystemSound(SystemSoundID(kSystemSoundID_Vibrate))
        
        // For a custom sound file, use this approach:
        // if let soundURL = Bundle.main.url(forResource: "completion", withExtension: "mp3") {
        //     var soundID: SystemSoundID = 0
        //     AudioServicesCreateSystemSoundID(soundURL as CFURL, &soundID)
        //     AudioServicesPlaySystemSound(soundID)
        // }
        
        // Using system sound for now (Glass tone)
        AudioServicesPlaySystemSound(1057)
    }
    #endif
}

// MARK: - Color Extension

extension Color {
    func toHex() -> String {
        #if canImport(UIKit)
        guard let components = UIColor(self).cgColor.components else { return "#000000" }
        let r = components[0]
        let g = components.count > 1 ? components[1] : r
        let b = components.count > 2 ? components[2] : r
        return String(format: "#%02lX%02lX%02lX", lroundf(Float(r * 255)), lroundf(Float(g * 255)), lroundf(Float(b * 255)))
        #else
        return "#000000"
        #endif
    }
}
