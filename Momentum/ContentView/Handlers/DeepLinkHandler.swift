//
//  DeepLinkHandler.swift
//  Momentum
//
//  Extracted from ContentView.swift — Deep link handling
//

import SwiftUI
import MomentumKit
import OSLog

/// Where a link, the widget or iPhone search wants to go. Held until the main screen can
/// open it, because iOS delivers it before that exists when it launches the app.
@MainActor
@Observable
final class PendingOpen {
    enum Target: Equatable { case goal(String), session(String), start(String), finishBy(String), search, newGoal }
    
    static let shared = PendingOpen()
    var target: Target?
}

// MARK: - Deep Link Handling

extension ContentView {
    
    /// Asks about a deadline that ran out, keeps iPhone search up to date and opens what's picked there or in the widget.
    var searchHooks: some View {
        Color.clear
            .onChange(of: PendingOpen.shared.target, initial: true) { openPending() }
            .onChange(of: sessions.count, initial: true) { openPending() }
            .onChange(of: SpotlightIndex.entries(for: goals), initial: true) { SpotlightIndex.update(goals) }
            .modifier(FinishByPrompt(session: { id in sessions.first { $0.goal?.id == id } }, picking: $v2.finishBySession))
    }
    
    /// At launch, goals wait here until today's sessions have loaded.
    func openPending() {
        switch PendingOpen.shared.target {
        case .goal(let id):
            guard let session = sessions.first(where: { $0.goal?.id.uuidString == id }) else { return }
            show(session)
        case .session(let id):
            // The widget links a goal by its ID when it had no session for it yet.
            guard let session = DeepLinkLookup.session(id, in: Array(sessions)) else { return }
            show(session)
        case .start(let id):
            guard let session = sessions.first(where: { $0.goal?.id.uuidString == id }) else { return }
            navigation.selectedTab = .home
            // Already running or done: nothing to start. Ticks would be logged, so open those.
            if timerManager?.activeSession?.id == session.id {
                if timerManager?.activeSession?.isPaused == true { timerManager?.resumeTimer() }
                navigation.showNowPlaying = true
            } else if session.v2IsDone || session.goal?.isTickGoal == true {
                show(session)
            } else {
                handleV2Play(session)
            }
        case .finishBy(let id):
            guard let session = sessions.first(where: { $0.goal?.id.uuidString == id }) else { return }
            FinishByStore.shared.missed = nil
            navigation.selectedTab = .home
            v2.finishBySession = session
        case .search:
            NotificationCenter.default.post(name: NSNotification.Name("OpenSearch"), object: nil)
        case .newGoal:
            NotificationCenter.default.post(name: NSNotification.Name("OpenNewGoal"), object: nil)
        case nil:
            return
        }
        PendingOpen.shared.target = nil
    }
    
    private func show(_ session: GoalSession) {
        navigation.showNowPlaying = false
        let wasHome = navigation.selectedTab == .home
        navigation.selectedTab = .home
        guard useV2Design, cachedFilteredSessions.contains(where: { $0.id == session.id }) else {
            navigation.selectedSession = session
            return
        }
        // Back to Today first, scroll its card into view, then open it: the screen zooms out
        // of the card and back into it, instead of from somewhere off screen.
        navigation.selectedSession = nil
        navigation.todayScrollTarget = session.id
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(wasHome ? 400 : 600))
            navigation.selectedSession = session
        }
    }
    
    func handleDeepLink(sessionID: String?) {
        guard let sessionID = sessionID,
              let uuid = UUID(uuidString: sessionID),
              let session = sessions.first(where: { $0.id == uuid }) else {
            AppLogger.app.warning("Session not found for ID: \(sessionID ?? "nil")")
            return
        }
        
        AppLogger.app.info("Found session to open: \(session.title)")
        
        // Open the session detail using selectedSession which triggers NavigationLink
        navigation.selectedSession = session
        
    }
}

enum DeepLinkLookup {
    /// A session link's session, or, since the widget links a goal by its ID when it had no
    /// session for it yet, that goal's session.
    static func session(_ id: String, in sessions: [GoalSession]) -> GoalSession? {
        sessions.first { $0.id.uuidString == id } ?? sessions.first { $0.goal?.id.uuidString == id }
    }
}
