//
//  MomentumApp.swift
//  Momentum
//
//  Created by Mo Moosa on 22/07/2025.
//

import SwiftUI
import CoreSpotlight
import SwiftData
import CoreData
import CloudKit
import MomentumKit
import UserNotifications
import BackgroundTasks
import OSLog
import AppIntents
import EventKit
#if canImport(WidgetKit)
import WidgetKit
#endif


// MARK: - App Delegate for Notification Handling

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    // MARK: - Daily refresh ping (silent push via CloudKit public database)

    private let refreshPingContainerIdentifier = "iCloud.com.moosa.momentum.ios"
    private let refreshPingSubscriptionID = "refresh-ping-subscription"

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        // Set notification delegate to handle foreground notifications
        UNUserNotificationCenter.current().delegate = self

        // Register background refresh task
        registerBackgroundTasks()

        // Listens for arriving at saved places, including when that's what launched the app.
        PlaceMonitor.shared.start()

        // Everything below isn't needed for the first frame, so it runs right after
        // launch returns instead of blocking it.
        DispatchQueue.main.async { [self] in
            // Register for silent remote (push) notifications, e.g. the daily refresh ping
            application.registerForRemoteNotifications()
            subscribeToRefreshPingIfNeeded()

            #if os(iOS)
            // Initialize WatchConnectivity to start listening for Watch messages
            _ = WatchConnectivityManager.shared
            AppLogger.app.info("WatchConnectivityManager initialized")
            #endif
        }

        return true
    }

    // Subscribe (once) to the public-database RefreshPing record so a daily
    // scheduled write to it triggers a silent push that wakes this app.
    func subscribeToRefreshPingIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: "hasSubscribedToRefreshPing") else { return }

        let container = CKContainer(identifier: refreshPingContainerIdentifier)
        let subscription = CKQuerySubscription(
            recordType: "RefreshPing",
            predicate: NSPredicate(value: true),
            subscriptionID: refreshPingSubscriptionID,
            options: [.firesOnRecordCreation, .firesOnRecordUpdate]
        )

        let notificationInfo = CKSubscription.NotificationInfo()
        notificationInfo.shouldSendContentAvailable = true
        subscription.notificationInfo = notificationInfo

        container.publicCloudDatabase.save(subscription) { _, error in
            if let error {
                AppLogger.notifications.error("Failed to subscribe to refresh ping: \(error)")
                return
            }
            UserDefaults.standard.set(true, forKey: "hasSubscribedToRefreshPing")
            AppLogger.notifications.info("Subscribed to daily refresh ping")
        }
    }

    // Handle the silent push: refresh background data/widgets without launching the UI
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any], fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        guard let notification = CKNotification(fromRemoteNotificationDictionary: userInfo),
              notification.subscriptionID == refreshPingSubscriptionID else {
            completionHandler(.noData)
            return
        }

        AppLogger.background.info("Received daily refresh ping")

        #if canImport(WidgetKit)
        WidgetKit.WidgetCenter.shared.reloadAllTimelines()
        AppLogger.background.info("Daily refresh ping: Reloaded widget timelines")
        #endif

        completionHandler(.newData)
    }
    
    // Register background task for widget updates
    func registerBackgroundTasks() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.moosa.ios.momentum.refresh", using: nil) { task in
            self.handleAppRefresh(task: task as! BGAppRefreshTask)
        }
    }
    
    // Handle background refresh
    func handleAppRefresh(task: BGAppRefreshTask) {
        // Schedule next refresh
        scheduleAppRefresh()
        
        // Create task to refresh widget data
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        
        let operation = BlockOperation {
            // Reload widgets with fresh data
            #if canImport(WidgetKit)
            WidgetKit.WidgetCenter.shared.reloadAllTimelines()
            AppLogger.background.info("Background refresh: Reloaded widget timelines")
            #endif
        }
        
        task.expirationHandler = {
            queue.cancelAllOperations()
        }
        
        operation.completionBlock = {
            task.setTaskCompleted(success: !operation.isCancelled)
        }
        
        queue.addOperation(operation)
    }
    
    // Schedule next background refresh
    func scheduleAppRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: "com.moosa.ios.momentum.refresh")
        // Request refresh in 15 minutes (iOS may delay this)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        
        do {
            try BGTaskScheduler.shared.submit(request)
            AppLogger.background.info("Scheduled background refresh")
        } catch {
            AppLogger.background.error("Could not schedule app refresh: \(error)")
        }
    }
    
    // Handle notifications when app is in foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // In the app, the completion island and the recap banner already say it.
        if V2Notifications.isOwn(notification.request.identifier) { return completionHandler([]) }
        // Show banner, play sound, and update badge even when app is in foreground
        completionHandler([.banner, .sound, .badge])
    }
    
    // Handle notification taps
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let userInfo = response.notification.request.content.userInfo
        if FinishByAlerts.handle(response) || PlaceArrival.handle(response) || ShieldTap.handle(response) {
            return completionHandler()
        }
        // v2: launch source for recap rules + notification ledger (no-op when v2 is off)
        UserDefaults.v2.set(response.actionIdentifier == UNNotificationDefaultActionIdentifier
                            ? LaunchSource.notificationBody.rawValue
                            : LaunchSource.notificationAction.rawValue,
                            forKey: V2Keys.lastLaunchSource)
        V2NotificationGate.record(actionIdentifier: response.actionIdentifier, userInfo: userInfo)
        
        // Handle different notification types
        if let goalId = userInfo["goalId"] as? String {
            AppLogger.notifications.debug("User tapped notification for goal: \(goalId)")
            // Note: Navigation to goal detail handled by ContentView's onReceive(OpenSessionFromWidget)
        }
        
        completionHandler()
    }
}

@main
struct MomentumApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    
    static var appShortcutsProvider: MomentumAppShortcutsProvider {
        MomentumAppShortcutsProvider()
    }
    
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Goal.self,
            GoalTag.self,
            GoalSession.self,
            Day.self,
            HistoricalSession.self
        ])

        // Debug: sample data on a temporary database for App Store screenshots.
        if ScreenshotMode.isOn { return MainActor.assumeIsolated { ScreenshotMode.makeContainer(schema: schema) } }

        // Use App Group container for widget access
        let appGroupIdentifier = "group.com.moosa.momentum.ios"
        
        guard let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) else {
            AppLogger.data.error("iOS: App Group container not found for '\(appGroupIdentifier)'")
            fatalError("App Group container not found. Make sure '\(appGroupIdentifier)' is configured.")
        }
        
        let storeURL = containerURL.appendingPathComponent("default.store")
        AppLogger.data.info("iOS: Using shared container at: \(storeURL.path)")
        
        // Check if the database file exists
        if FileManager.default.fileExists(atPath: storeURL.path) {
            AppLogger.data.info("iOS: Database file exists")
            // Get file size
            if let attrs = try? FileManager.default.attributesOfItem(atPath: storeURL.path),
               let fileSize = attrs[.size] as? UInt64 {
                AppLogger.data.info("iOS: Database file size: \(fileSize) bytes")
            }
        } else {
            AppLogger.data.warning("iOS: Database file does NOT exist - will be created")
        }
        
        // CloudKit sync enabled - all models have been updated to meet requirements
        let cloudKitIdentifier = "iCloud.com.moosa.momentum.ios"
        let modelConfiguration = ModelConfiguration(
            url: storeURL,
            cloudKitDatabase: .private(cloudKitIdentifier)
        )
        
        AppLogger.data.info("iOS: CloudKit sync enabled with container: \(cloudKitIdentifier)")

        do {
            let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
            AppLogger.data.info("iOS: ModelContainer created successfully")
            
            #if targetEnvironment(simulator)
            AppLogger.data.info("iOS: Running in simulator. Note that Watch simulator uses a separate App Group container.")
            AppLogger.data.info("iOS: Data will be shared correctly on real devices (paired iPhone + Apple Watch).")
            #endif

            return container
        } catch {
            AppLogger.data.error("iOS: Failed to create ModelContainer: \(error)")
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
    
    init() {
        // Siri and Shortcuts lookups reuse this container instead of opening a second one.
        SharedModelContainer.use(sharedModelContainer)
        // Crash and hang reports from MetricKit, kept for Me → Crash reports.
        CrashReports.shared.start()
        // Control Center can start a session with the app in the background.
        SessionControlSource.install(sharedModelContainer)
        SubscriptionManager.shared.start()
        WatchConnectivityManager.shared.container = sharedModelContainer
    }
    
    @State var goalStore = GoalStore()
    @State var day: Day?
    @Query var days: [Day]
    private let permissionHandler = PermissionsHandler()
    
    @AppStorage("hasSeededDefaultTags") private var hasSeededDefaultTags = false
    
    
    // iCloud data detection for reinstalls
    @State private var iCloudDataObserver: NSObjectProtocol?
    
    // Day change detection
    @State private var dayChangeTimer: Timer?

    // ContentViewModel for dependency injection
    @State private var contentViewModel: ContentViewModel?
    
    // Create ContentViewModel with all dependencies
    private func createContentViewModel() -> ContentViewModel {
        let healthKitManager = HealthKitManager()
        let healthKitSyncService = HealthKitSyncService(healthKitManager: healthKitManager)
        
        // Create repository and logger for SessionViewModel
        let repository = SessionRepository(modelContext: sharedModelContainer.mainContext)
        let logger = ProductionLogger(subsystem: "com.moosa.momentum.ios", category: "SessionViewModel")
        let sessionViewModel = SessionViewModel(repository: repository, logger: logger)
        
        // Create HealthKitViewModel
        let healthKitViewModel = HealthKitViewModel(
            healthKitManager: healthKitManager,
            healthKitSyncService: healthKitSyncService
        )
        
        // Create CalendarViewModel
        let calendarViewModel = CalendarViewModel(calendarEventStore: EKEventStore())
        
        return ContentViewModel(
            navigation: NavigationState(),
            sessionViewModel: sessionViewModel,
            healthKitViewModel: healthKitViewModel,
            calendarViewModel: calendarViewModel,
            planningViewModel: PlanningViewModel(),
            focusFilterStore: FocusFilterStore.shared,
            healthKitManager: healthKitManager,
            weatherManager: WeatherManager.shared
        )
    }

    var body: some Scene {
        WindowGroup {
            Group {
            if let day, let contentViewModel {
                ContentView(
                    day: day,
                    viewModel: contentViewModel
                )
                    // Beyond this the cards no longer fit a phone's width.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .environment(goalStore)
                    .task {
                        // Request ScreenTime authorization on app launch
                        await permissionHandler.requestScreentimeAuthorization()
                        
                        // Start monitoring for day changes
                        startDayChangeMonitoring()
                    }
                    .onDisappear {
                        // Clean up timer when view disappears
                        dayChangeTimer?.invalidate()
                        dayChangeTimer = nil
                    }
            } else {
                Text("")
                    .task {
                        // Initialize ContentViewModel if needed
                        if contentViewModel == nil {
                            contentViewModel = createContentViewModel()
                        }
                        
                        if day == nil {
                            do {
                                let weekStore = WeekStore(modelContext: sharedModelContainer.mainContext)
                                
                                // Clean up any duplicate days from sync conflicts
                                try? weekStore.cleanupDuplicateDays()
                                
                                // Fetch the current day
                                let currentDay = try weekStore.fetchCurrentDay()
                                
                                // Eagerly create sessions for the day to avoid blank screen
                                try createSessionsForDay(currentDay, context: sharedModelContainer.mainContext)
                                
                                // Update the day (this will trigger ContentView to load)
                                self.day = currentDay
                                
                                // Housekeeping isn't needed for the first frame; run it
                                // once the UI is up.
                                Task { @MainActor in
                                    try? await Task.sleep(for: .seconds(1))
                                    runLaunchHousekeeping(context: sharedModelContainer.mainContext)
                                }
                                
                                // Check if this is a fresh install with no goals — listen for iCloud data
                                let goalCount = (try? sharedModelContainer.mainContext.fetchCount(FetchDescriptor<Goal>())) ?? 0
                                if goalCount == 0 {
                                    startListeningForICloudData()
                                }
                                
                                AppLogger.app.info("Initial day load complete with sessions")
                            } catch {
                                AppLogger.app.error("Failed to load initial day: \(error.localizedDescription)")
                            }
                        }
                    }
                
            }
            }
            // On the group, so a tap that launches the app isn't missed while it loads.
            .onContinueUserActivity(CSSearchableItemActionType) { activity in
                guard let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return }
                UserDefaults.v2.set(LaunchSource.deepLink.rawValue, forKey: V2Keys.lastLaunchSource)
                PendingOpen.shared.target = .goal(id)
            }
            .onOpenURL { url in
                UserDefaults.v2.set(LaunchSource.deepLink.rawValue, forKey: V2Keys.lastLaunchSource)
                handleURL(url)
            }
        }
        .modelContainer(sharedModelContainer)
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .background {
                // Schedule background refresh when app goes to background
                appDelegate.scheduleAppRefresh()
            } else if newPhase == .active {
                // Check for day change when app becomes active
                checkForDayChange()
            }
        }
    }
    
    // Handle deep link URLs from widgets
    private func handleURL(_ url: URL) {
        AppLogger.app.debug("Received URL: \(url.absoluteString)")
        
        guard url.scheme == "momentum" else {
            AppLogger.app.warning("Invalid URL scheme")
            return
        }
        
        switch url.host {
        case "goal":
            // Parse URL like: momentum://goal/{sessionID}
            guard let sessionID = url.pathComponents.last,
                  sessionID != "/" else {
                AppLogger.app.warning("Invalid goal URL format")
                return
            }
            AppLogger.app.info("Opening session: \(sessionID)")
            PendingOpen.shared.target = .session(sessionID)
            
        case "start":
            // momentum://start/{goalID}, from the "Finish by" countdown
            PendingOpen.shared.target = .start(url.lastPathComponent)
            
        case "today":
            break
            
        case "search":
            // momentum://search
            AppLogger.app.info("Opening search")
            PendingOpen.shared.target = .search
            
        case "new":
            // momentum://new
            AppLogger.app.info("Opening new goal editor")
            PendingOpen.shared.target = .newGoal
            
        default:
            AppLogger.app.warning("Unknown URL host: \(url.host ?? "none")")
        }
    }
    
    // Listen for iCloud data arriving on a fresh install (reinstall / new device)
    private func startListeningForICloudData() {
        // Remove any previous observer
        if let existing = iCloudDataObserver {
            NotificationCenter.default.removeObserver(existing)
        }
        
        iCloudDataObserver = NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange,
            object: nil,
            queue: .main
        ) { [self] _ in
            let goalCount = (try? sharedModelContainer.mainContext.fetchCount(FetchDescriptor<Goal>())) ?? 0
            
            guard goalCount > 0 else { return }
            
            // Goals have arrived from iCloud — notify via toast
            NotificationCenter.default.post(
                name: NSNotification.Name("ShowToast"),
                object: "Restored \(goalCount) goal\(goalCount == 1 ? "" : "s") from iCloud"
            )
            
            // Create sessions for the newly synced goals
            if let currentDay = day {
                try? createSessionsForDay(currentDay, context: sharedModelContainer.mainContext)
            }
            
            // One-shot: remove observer after showing
            if let observer = iCloudDataObserver {
                NotificationCenter.default.removeObserver(observer)
                iCloudDataObserver = nil
            }
            
            AppLogger.app.info("iCloud data found: \(goalCount) goal(s) restored")
        }
        
        // Stop listening after 30 seconds if no data arrives
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [self] in
            if let observer = iCloudDataObserver {
                NotificationCenter.default.removeObserver(observer)
                iCloudDataObserver = nil
            }
        }
    }
    
    // Monitor for day changes and update the day when midnight passes
    private func startDayChangeMonitoring() {
        // Check every minute for day changes
        dayChangeTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            checkForDayChange()
        }
    }
    
    private func checkForDayChange() {
        guard let currentDay = day else { return }
        
        let currentDayID = Date.now.yearMonthDayID(with: Calendar.current)
        
        // If the day has changed, fetch the new day
        if currentDayID != currentDay.id {
            AppLogger.app.info("Day changed from \(currentDay.id) to \(currentDayID), reloading...")
            
            Task { @MainActor in
                do {
                    let weekStore = WeekStore(modelContext: sharedModelContainer.mainContext)
                    
                    // Clean up any duplicate days from sync conflicts
                    try? weekStore.cleanupDuplicateDays()
                    
                    // Fetch the new current day
                    let newDay = try weekStore.fetchCurrentDay()
                    
                    // Eagerly create sessions for the new day to avoid blank screen
                    try createSessionsForDay(newDay, context: sharedModelContainer.mainContext)
                    
                    // Update the day (this will trigger ContentView to reload)
                    self.day = newDay
                    
                    AppLogger.app.info("Successfully loaded new day: \(currentDayID) with sessions")
                } catch {
                    AppLogger.app.error("Failed to load new day: \(error.localizedDescription)")
                }
            }
        }
    }
    
    /// Post-launch data maintenance that the first frame doesn't depend on.
    private func runLaunchHousekeeping(context: ModelContext) {
        // Seed default tags on first launch
        if !hasSeededDefaultTags {
            seedDefaultTags(context: context)
            hasSeededDefaultTags = true
        }

        // Collapse duplicate tags (first-launch seed racing CloudKit, reinstalls,
        // editor create-by-title paths). Runs every launch so post-sync duplicates
        // self-heal.
        let mergedTags = GoalTag.mergeDuplicates(in: context)
        if mergedTags > 0 {
            AppLogger.data.info("Merged \(mergedTags) duplicate tags")
        }

        // Backfill denormalized themeID on goals that have a primaryTag but haven't
        // stored themeID yet.
        backfillGoalThemeIDs(context: context)
    }

    /// Backfills the denormalized `themeID` on goals that already have a `primaryTag`
    /// but were created before the field existed.
    private func backfillGoalThemeIDs(context: ModelContext) {
        let descriptor = FetchDescriptor<Goal>()
        guard let goals = try? context.fetch(descriptor) else { return }
        
        var updated = 0
        for goal in goals {
            if goal.themeID == nil, let tagThemeID = goal.primaryTag?.themeID, !tagThemeID.isEmpty {
                goal.themeID = tagThemeID
                updated += 1
            }
        }
        
        if updated > 0 {
            try? context.save()
            AppLogger.data.info("Backfilled themeID on \(updated) goals")
        }
    }
    
    /// Seeds the default set of smart tags on first launch
    private func seedDefaultTags(context: ModelContext) {
        let descriptor = FetchDescriptor<GoalTag>()
        let existingTags = (try? context.fetch(descriptor)) ?? []
        let existingTitles = Set(existingTags.map { $0.title.lowercased() })
        
        for tag in GoalTag.predefinedSmartTags() {
            if !existingTitles.contains(tag.title.lowercased()) {
                context.insert(tag)
            }
        }
        
        try? context.save()
        AppLogger.app.info("Seeded default tags")
    }
    
    /// Creates GoalSession objects for all active goals for the given day
    private func createSessionsForDay(_ day: Day, context: ModelContext) throws {
        // Fetch all goals and filter for active ones (status is computed property)
        let goalDescriptor = FetchDescriptor<Goal>()
        let allGoals = try context.fetch(goalDescriptor)
        let activeGoals = allGoals.filter { $0.status == .active }
        
        // Fetch existing sessions for this day
        let dayID = day.id
        let sessionDescriptor = FetchDescriptor<GoalSession>(
            predicate: #Predicate { session in
                session.day?.id == dayID
            }
        )
        let existingSessions = try context.fetch(sessionDescriptor)
        
        // Create sessions for goals that don't have them yet
        for goal in activeGoals {
            if !existingSessions.contains(where: { $0.goal?.id == goal.id }) {
                let session = GoalSession(title: goal.title, goal: goal, day: day)
                context.insert(session)
                
                // Create checklist item sessions
                if let checklistItems = goal.checklistItems {
                    for checklistItem in checklistItems {
                        let itemSession = ChecklistItemSession(checklistItem: checklistItem, session: session)
                        context.insert(itemSession)
                        session.checklist?.append(itemSession)
                    }
                }
                
                AppLogger.app.debug("Created session for goal: \(goal.title)")
            }
        }
        
        // Repair existing sessions whose cached target may be stale (e.g. from iCloud sync)
        for session in existingSessions {
            _ = session.effectiveTargetValue
        }

        // Attach interval routines to every session for the day (idempotent). A session's
        // goal may carry routines that weren't persisted at creation, which would leave
        // no way to run/log them — so reconcile here on the launch path too.
        let sessionsForDay = try context.fetch(sessionDescriptor)
        for session in sessionsForDay {
            guard let goal = session.goal, let lists = goal.intervalLists, !lists.isEmpty else { continue }
            let presentListIDs = Set((session.intervalLists ?? []).compactMap { $0.list?.id })
            for (index, list) in lists.sorted(by: { $0.orderIndex < $1.orderIndex }).enumerated()
            where !presentListIDs.contains(list.id) {
                let listSession = IntervalListSession(list: list, orderIndex: index, goal: session)
                context.insert(listSession)
                for intervalSession in listSession.intervals ?? [] {
                    context.insert(intervalSession)
                }
                if session.intervalLists == nil { session.intervalLists = [] }
                session.intervalLists?.append(listSession)
            }
        }

        // Save if we made changes
        if context.hasChanges {
            try context.save()
            AppLogger.app.info("Created/updated sessions for day \(day.id)")
        }
    }

}
