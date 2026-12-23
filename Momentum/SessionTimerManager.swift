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
    public private(set) var activeSession: ActiveSessionDetails? {
        didSet { LiveSession.active = activeSession }
    }
    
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
    
    #if canImport(ActivityKit)
    private var liveActivity: Activity<MomentumWidgetAttributes>?
    @ObservationIgnored
    private var lastActivityState: MomentumWidgetAttributes.ContentState?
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
        intervalTimer.onStepChange = { [weak self] in self?.routineChanged() }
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
        // Next, previous and count buttons in the Live Activity
        NotificationCenter.default.addObserver(
            forName: IntervalStepRequest.notification, object: nil, queue: .main
        ) { [weak self] notification in
            guard let request = notification.object as? IntervalStepRequest else { return }
            MainActor.assumeIsolated {
                guard let self, self.activeSession?.id.uuidString == request.sessionID else { return }
                self.intervalTimer.perform(request.action, shownIndex: request.stepIndex)
            }
        }
        #endif
    }
    
    /// Logs runs that ended outside the app (widget, Live Activity, Control Center, Siri).
    private func logStoppedRuns() {
        guard let runs = SessionTimerStore(defaults: sharedDefaults)?.takeStoppedRuns(), !runs.isEmpty else { return }
        Task { @MainActor in
            for run in runs { self.log(run) }
        }
    }
    
    @MainActor
    func log(_ run: StoppedRun) {
        guard let id = UUID(uuidString: run.sessionID) else { return }
        // Gone when its goal was deleted.
        guard let session = try? modelContext.fetch(FetchDescriptor<GoalSession>(predicate: #Predicate { $0.id == id })).first,
              let goal = session.goal else {
            AppLogger.sessionTimer.warning("Stopped session \(run.sessionID) no longer exists")
            return
        }
        let worked = Self.worked(total: run.total, in: session)
        guard worked > 0 else { return }
        let entry = HistoricalSession(title: session.title, start: run.endedAt.addingTimeInterval(-worked), end: run.endedAt,
                                      healthKitType: nil, needsHealthKitRecord: false)
        entry.goalIDs = [goal.id.uuidString]
        session.day?.add(historicalSession: entry)
        modelContext.insert(entry)
        do {
            try modelContext.save()
            AppLogger.sessionTimer.info("Logged a run stopped outside the app: \(worked)s")
            writeToHealth(entry, goal: goal)
        } catch {
            AppLogger.sessionTimer.error("Failed to log a stopped run: \(error)")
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
            dailyTarget: session.targetUnit.isTimeBased ? Self.target(for: session) : 0
        ) {
            // Callback when target is reached
            self.onTargetReached(for: session)
        }
        newActiveSession.unifiedTargetValue = Self.target(for: session)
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
        
        startRoutine(for: session)
        scheduleGoalDoneNotification()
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
        let currentSessionID = activeSession?.id.uuidString
        #if canImport(ActivityKit)
        // An intent may have changed the Live Activity itself.
        lastActivityState = nil
        #endif
        
        AppLogger.sessionTimer.debug("checkForExternalChanges: stored=\(storedSessionID ?? "nil"), paused=\(pausedSessionID ?? "nil"), current=\(currentSessionID ?? "nil")")
        
        logStoppedRuns()
        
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
            // Resumed elsewhere: it's stored as active and no longer as paused.
            // (A pause made in the app keeps the active ID too.)
            if storedSessionID == activeSession.id.uuidString, pausedSessionID != storedSessionID {
                AppLogger.sessionTimer.debug("SessionTimerManager: Session resumed")
                let start = defaults.double(forKey: activeSessionStartDateKey)
                activeSession.sync(elapsedTime: defaults.double(forKey: activeSessionElapsedTimeKey),
                                   startDate: start > 0 ? Date(timeIntervalSince1970: start) : .now)
                activeSession.isPaused = false
                activeSession.startUITimer()
                intervalTimer.resume()
                scheduleGoalDoneNotification()
                updateFromActiveSession()
                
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
                    if !activeSession.isPaused {
                        activeSession.sync(elapsedTime: defaults.double(forKey: activeSessionElapsedTimeKey), startDate: .now)
                        activeSession.isPaused = true
                    }
                    intervalTimer.pause()
                    updateFromActiveSession()
                    V2Notifications.cancelGoalDone()
                    // Keep the session in activeSession so it remains visible in UI
                    // Don't end Live Activity - it's just paused
                    // The Live Activity will continue showing the paused state
                } else {
                    AppLogger.sessionTimer.debug("   → Stopping timer (was stopped externally)")
                    activeSession.stopUITimer()
                    self.activeSession = nil
                    intervalTimer.unload()
                    V2Notifications.cancelGoalDone()
                    // Live Activity already ended above if needed
                }
            }
            // Or if the session ID changed
            else if let activeSession, let storedID = storedSessionID, storedID != activeSession.id.uuidString {
                AppLogger.sessionTimer.debug("   → Stopping timer (different session started externally)")
                activeSession.stopUITimer()
                self.activeSession = nil
                intervalTimer.unload()
                Task { @MainActor in
                    await self.syncExternalSessionToApp(sessionID: storedID)
                }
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
    
    // MARK: - Routine

    private static let routineKey = "RoutineStateV1"
    @ObservationIgnored private var lastAlerts: [IntervalTimerManager.Alert] = []

    private func routineChanged() {
        updateFromActiveSession()
        saveRoutine()
        let alerts = intervalTimer.upcomingAlerts()
        if alerts != lastAlerts {
            lastAlerts = alerts
            V2Notifications.scheduleIntervals(alerts)
        }
    }

    private func saveRoutine() {
        guard let defaults = sharedDefaults else { return }
        if let activeSession,
           let saved = intervalTimer.saved(sessionID: activeSession.id, sessionElapsed: Self.total(activeSession)) {
            defaults.set(try? JSONEncoder().encode(saved), forKey: Self.routineKey)
        } else {
            defaults.removeObject(forKey: Self.routineKey)
        }
    }

    private static func total(_ active: ActiveSessionDetails) -> TimeInterval {
        active.elapsedTime + (active.isPaused ? 0 : Date.now.timeIntervalSince(active.startDate))
    }

    /// Starts the goal's routine with its session, or picks it up where it was.
    private func startRoutine(for session: GoalSession) {
        guard V2Settings.isEnabled, let activeSession,
              let list = session.intervalLists?.sorted(by: { $0.orderIndex < $1.orderIndex }).first,
              let steps = list.intervals?.sorted(by: { ($0.interval?.orderIndex ?? 0) < ($1.interval?.orderIndex ?? 0) }),
              !steps.isEmpty else {
            // No routine for this goal: don't leave the last goal's steps loaded.
            intervalTimer.unload()
            return
        }
        if let data = sharedDefaults?.data(forKey: Self.routineKey),
           let saved = try? JSONDecoder().decode(IntervalTimerManager.Saved.self, from: data),
           saved.sessionID == session.id,
           intervalTimer.restore(saved, sessions: steps, sessionElapsed: Self.total(activeSession), isPaused: activeSession.isPaused) {
            return
        }
        if Set(intervalTimer.intervalSessions.map(\.id)) != Set(steps.map(\.id)) { intervalTimer.load(from: list) }
        intervalTimer.start()
        if activeSession.isPaused { intervalTimer.pause() }
        #if os(iOS)
        if steps.contains(where: { $0.interval?.isCounter == false }) {
            Task {
                await V2Notifications.requestPermission()
                // iOS drops alerts scheduled before the first answer, so set them again.
                lastAlerts = []
                routineChanged()
                scheduleGoalDoneNotification()
            }
        }
        #endif
    }

    // MARK: - Timer Control

    /// What today asks for, as Today and the Live Activity show it. The session's own
    /// cached target can be a seventh of a weekly amount.
    private static func target(for session: GoalSession) -> Double {
        guard V2Settings.isEnabled, session.targetUnit.isTimeBased else { return session.unifiedTargetValue }
        return session.goal?.liveActivityTarget() ?? session.unifiedTargetValue
    }
    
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
        V2Notifications.cancelGoalDone()
        #if canImport(ActivityKit)
        intervalTimer.pause()
        updateFromActiveSession()
        #endif
        
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        SessionControl.reload()
        #endif
        
        #if os(iOS)
        HapticFeedbackManager.trigger(.medium)
        #endif
    }
    
    /// Resumes a paused timer
    public func resumeTimer() {
        guard let activeSession, activeSession.isPaused else { return }
        
        AppLogger.sessionTimer.debug("Resuming paused session")
        
        // Clear paused flag, counting from now so the pause itself isn't logged
        activeSession.sync(elapsedTime: activeSession.elapsedTime, startDate: .now)
        activeSession.isPaused = false
        
        // Restart the UI timer
        activeSession.startUITimer()
        
        saveTimerState()
        scheduleGoalDoneNotification()
        #if canImport(ActivityKit)
        intervalTimer.resume()
        // Gone after an app update, for one; a fresh one takes its place.
        let id = activeSession.id
        if liveActivity == nil,
           let session = try? modelContext.fetch(FetchDescriptor<GoalSession>(predicate: #Predicate { $0.id == id })).first {
            startLiveActivity(for: session, activeSession: activeSession)
        }
        updateFromActiveSession()
        #endif
        
        #if os(iOS)
        // Success haptic feedback
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        #endif
    }
    
    /// Starts a timer for the given session
    public func startTimer(for session: GoalSession) {
        // Stop any existing timer
        if let existingSession = activeSession {
            existingSession.stopUITimer()
            // The last goal's routine doesn't carry over.
            if existingSession.id != session.id { intervalTimer.unload() }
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
            dailyTarget: session.targetUnit.isTimeBased ? Self.target(for: session) : 0
        ) {
            // Callback when target is reached
            self.onTargetReached(for: session)
        }
        newActiveSession.unifiedTargetValue = Self.target(for: session)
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
        startRoutine(for: session)
        scheduleGoalDoneNotification()
        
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
    
    /// The timer counts on from what today already had; this is the part it added.
    private static func worked(total: TimeInterval, in session: GoalSession) -> TimeInterval {
        max(0, total - session.elapsedTime)
    }

    /// Saves a logged session to Health when the goal's metric allows it.
    private func writeToHealth(_ entry: HistoricalSession, goal: Goal) {
        guard let metric = goal.healthKitMetric, metric.supportsWrite, goal.healthKitSyncEnabled == true else { return }
        let start = entry.startDate, end = entry.endDate
        Task { @MainActor in
            do {
                _ = try await healthKitManager.writeSession(metric: metric, startDate: start, endDate: end)
                // Stays a Momentum session (healthKitType nil). Tagging it as a Health
                // import made the next sync delete it: imports skip this app's own
                // samples, so it looked like it had been removed from Health.
                entry.needsHealthKitRecord = false
                AppLogger.healthKit.info("Wrote session to HealthKit: \(metric.displayName)")
            } catch {
                AppLogger.healthKit.error("Failed to write session to HealthKit: \(error)")
            }
        }
    }

    /// Stops the timer and creates a historical session
    public func stopTimer(for session: GoalSession, in day: Day) {
        guard let activeSession, activeSession.id == session.id else { return }
        
        // Only the time worked: pauses are left out, and "add time" is included.
        let endDate = Date.now
        let total = activeSession.elapsedTime + (activeSession.isPaused ? 0 : endDate.timeIntervalSince(activeSession.startDate))
        let startDate = endDate.addingTimeInterval(-Self.worked(total: total, in: session))
        
        // Save the session to create a historical entry
        let historicalSession = goalStore.save(
            session: session,
            in: day,
            startDate: startDate,
            endDate: endDate
        )
        
        if let goal = session.goal, let historicalSession { writeToHealth(historicalSession, goal: goal) }
        
        // Stop and clear the active session
        activeSession.stopUITimer()
        self.activeSession = nil
        intervalTimer.unload()
        saveTimerState()
        
        // End Live Activity
        endLiveActivity()
        
        #if os(iOS)
        // Play completion sound
        playCompletionSound()
        
        // Medium impact haptic feedback
        HapticFeedbackManager.trigger(.medium)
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
            intervalTimer.unload()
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
            if !activeSession.isPaused { defaults.removeObject(forKey: "PausedSessionIDV1") }
        } else {
            V2Notifications.cancelGoalDone()
            defaults.removeObject(forKey: "PausedSessionIDV1")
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
        SessionControl.reload()
        #endif
        #if os(iOS)
        Task { @MainActor in WatchConnectivityManager.shared.syncState() }
        #endif
    }
    
    /// Loads the timer state from UserDefaults on app launch
    public func loadTimerState(sessions: [GoalSession]) {
        // Runs that ended while the app was closed come first.
        logStoppedRuns()
        
        // A session paused from the Live Activity is stored only as paused.
        let pausedID = sharedDefaults?.string(forKey: "PausedSessionIDV1")
        guard let defaults = sharedDefaults,
              let idString = defaults.string(forKey: activeSessionIDKey)
                ?? (defaults.object(forKey: activeSessionElapsedTimeKey) == nil ? nil : pausedID),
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
            dailyTarget: session.targetUnit.isTimeBased ? Self.target(for: session) : 0,
            originalStartDate: originalStartDate
        ) {
            self.onTargetReached(for: session)
        }
        restoredSession.unifiedTargetValue = Self.target(for: session)
        restoredSession.targetUnit = session.targetUnit
        if !session.targetUnit.isTimeBased {
            restoredSession.metricValue = session.currentValue
        }
        
        restoredSession.isPaused = pausedID == idString
        activeSession = restoredSession
        #if canImport(ActivityKit)
        // Pick the Live Activity back up, so pausing and stopping here still reach it.
        liveActivity = liveActivity ?? Activity<MomentumWidgetAttributes>.activities.first { $0.attributes.sessionID == idString }
        #endif
        
        // Sync GoalSession.currentValue with the dynamic elapsed time
        let dynamicElapsed = restoredSession.isPaused ? elapsed : elapsed + Date.now.timeIntervalSince(startDate)
        if session.targetUnit.isTimeBased {
            session.currentValue = dynamicElapsed
        }
        
        // Wire up the onTick callback to update Live Activity
        restoredSession.onTick = { [weak self] in
            self?.updateFromActiveSession()
        }
        
        if !restoredSession.isPaused { restoredSession.startUITimer() }
        startRoutine(for: session)
    }
    
    /// "Guitar is done for today", at the moment the running session reaches today's
    /// amount. Scheduled ahead, since the app is usually suspended by then.
    /// After the running goal's "notify at target" changes (Now playing's bell).
    public func rescheduleGoalDoneNotification() { scheduleGoalDoneNotification() }

    private func scheduleGoalDoneNotification() {
        guard let activeSession, !activeSession.isPaused else { return V2Notifications.cancelGoalDone() }
        let id = activeSession.id
        guard let session = try? modelContext.fetch(FetchDescriptor<GoalSession>(predicate: #Predicate { $0.id == id })).first,
              let goal = session.goal, goal.targetUnit.isTimeBased else { return V2Notifications.cancelGoalDone() }
        let target = goal.liveActivityTarget() ?? session.unifiedTargetValue
        let elapsed = activeSession.elapsedTime + Date.now.timeIntervalSince(activeSession.startDate)
        V2Notifications.scheduleGoalDone(goalID: goal.id, title: session.title, target: target, remaining: target - elapsed)
    }
    
    /// Moves the running session's start (Now playing's +5 min).
    public func adjustStartTime(by offset: TimeInterval) {
        guard let activeSession else { return }
        activeSession.adjustStartTime(by: offset)
        saveTimerState()
        // So added time isn't taken for time the routine ran.
        saveRoutine()
        scheduleGoalDoneNotification()
    }
    
    // MARK: - Session Actions
    
    /// Marks a goal as done by setting the completion flag
    public func markGoalAsDone(session: GoalSession, day: Day, context: ModelContext) {
        // Set the manual completion flag
        session.markedComplete = true
        
        // Mark all checklist items as complete
        if let checklist = session.checklist {
            for item in checklist where !item.isCompleted {
                item.isCompleted = true
                #if os(iOS)
                RemindersSyncService.pushCompletionToReminders(item: item)
                #endif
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
        // (v2 schedules its own ahead of time; see scheduleGoalDoneNotification.)
        if session.goal?.completionNotificationsEnabled == true, let goal = session.goal,
           !(V2Settings.isEnabled && V2Notifications.goalDoneEnabled) {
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
        
        // The widget's play button and Control Center start their own Live Activity before
        // the app hears of the start. Take that one over instead of adding a second, and end
        // any left over from another session.
        let running = Activity<MomentumWidgetAttributes>.activities.filter { $0.activityState == .active }
        let adopt = LiveActivityPick.adopt(sessionID: session.id.uuidString, among: running.map(\.attributes.sessionID))
        for (index, activity) in running.enumerated() where index != adopt {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        if let adopt {
            liveActivity = running[adopt]
            AppLogger.sessionTimer.info("Live Activity taken over: \(session.title)")
            updateFromActiveSession()
            return
        }
        
        let theme = session.goal?.resolvedTheme ?? ThemeStore.defaultPreset
        let attributes = MomentumWidgetAttributes(
            sessionID: session.id.uuidString,
            dayID: session.day?.id ?? "",
            goalTitle: session.title,
            dailyTarget: session.goal?.liveActivityTarget() ?? session.unifiedTargetValue,
            themeLight: (theme.lightColors.first ?? .gray).toHex(),
            themeDark: (theme.darkColors.last ?? .gray).toHex(),
            themeNeon: (theme.darkColors.first ?? .gray).toHex(),
            glowTheme: session.goal?.glowTheme.rawValue,
            symbol: session.goal?.glowSymbol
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
            updateFromActiveSession()
        } catch {
            AppLogger.sessionTimer.error("Failed to start Live Activity: \(error)")
        }
    }
    
    /// Call this method from the ActiveSessionDetails timer callback
    public func updateFromActiveSession() {
        guard let activeSession else { return }
        
        // Calculate the true elapsed time: initial elapsed + time since timer started
        let dynamicElapsed = activeSession.elapsedTime
            + (activeSession.isPaused ? 0 : Date.now.timeIntervalSince(activeSession.startDate))
        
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
        updateLiveActivity(for: activeSession)
        #endif
    }
    
    /// Sends the Live Activity what it shows, only when that changed: it draws the
    /// running clocks itself from the dates.
    private func updateLiveActivity(for session: ActiveSessionDetails) {
        guard let activity = liveActivity else { return }
        let steps = intervalTimer.liveActivitySteps
        let state = MomentumWidgetAttributes.ContentState(
            elapsedTime: session.elapsedTime,
            startDate: session.startDate,
            isActive: !session.isPaused,
            currentIntervalName: currentIntervalName,
            step: steps?.current,
            nextStep: steps?.next,
            finishBy: FinishByStore.shared.current.flatMap { $0.sessionID == session.id ? $0.deadline : nil }
        )
        guard state != lastActivityState else { return }
        lastActivityState = state
        // When the step runs out the system redraws once, which shows the next one
        // even if the app is suspended.
        let stale = session.isPaused ? nil : steps?.current.endsAt
        Task { await activity.update(.init(state: state, staleDate: stale)) }
    }
    
    private func endLiveActivity() {
        guard let activity = liveActivity else { return }
        
        lastActivityState = nil
        // Cleared right away: a new activity may be requested before the old one has ended.
        liveActivity = nil
        
        Task {
            await activity.end(
                .init(state: activity.content.state, staleDate: nil),
                dismissalPolicy: .immediate
            )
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

/// Which running Live Activity the app should take over for a session: the first one for it.
enum LiveActivityPick {
    static func adopt(sessionID: String, among running: [String]) -> Int? {
        running.firstIndex(of: sessionID)
    }
}
