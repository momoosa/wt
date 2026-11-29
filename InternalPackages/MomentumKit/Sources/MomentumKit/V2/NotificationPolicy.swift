//
//  NotificationPolicy.swift
//  MomentumKit — v2
//
//  README §7. A pure gate: given what was already sent today and how the user
//  reacted, may this nudge go out? Never guilt, never spam.
//

import Foundation

public enum NotificationBudget: Int, Codable, CaseIterable, Sendable {
    case gentle = 1, standard = 3, handsOn = 5

    public var displayName: String {
        switch self {
        case .gentle: "Gentle · 1 a day"
        case .standard: "Standard · 3 a day"
        case .handsOn: "Hands-on · 5 a day"
        }
    }
}

public enum NudgeKind: String, Codable, Sendable {
    case moment          // counts toward the budget
    case weeklyReview    // never counts
    case critical        // fixed-time critical goals (scenario 9) — bypasses budget/back-off
    case counter         // countPerDay prompts, only if the user enabled them
}

public enum NudgeOutcome: String, Codable, Sendable {
    case started, later, notToday, ignored
}

public struct NudgeRecord: Codable, Hashable, Sendable {
    public var goalID: UUID?
    public var kind: NudgeKind
    public var sentAt: Date
    public var outcome: NudgeOutcome?
    /// Free gap identity (its start), so we never send two in one gap.
    public var gapStart: Date?

    public init(goalID: UUID?, kind: NudgeKind, sentAt: Date, outcome: NudgeOutcome? = nil, gapStart: Date? = nil) {
        self.goalID = goalID
        self.kind = kind
        self.sentAt = sentAt
        self.outcome = outcome
        self.gapStart = gapStart
    }
}

public struct NotificationPolicy: Sendable {
    public var budget: NotificationBudget
    public var minSpacing: TimeInterval = 2 * 3600
    public var maxPerGoalPerDay = 2
    public var quietStartMinute = 22 * 60
    public var quietEndMinute = 7 * 60

    public init(budget: NotificationBudget = .standard) {
        self.budget = budget
    }

    public enum Decision: Equatable, Sendable {
        case allow
        case deny(String)
    }

    public struct Request: Sendable {
        public var goalID: UUID?
        public var kind: NudgeKind
        public var at: Date
        public var gapStart: Date?
        public var sleepFocusOn: Bool
        public var workFocusOn: Bool
        public var goalAllowedInWorkFocus: Bool
        public var silencedUntil: Date?

        public init(goalID: UUID?, kind: NudgeKind, at: Date, gapStart: Date? = nil,
                    sleepFocusOn: Bool = false, workFocusOn: Bool = false,
                    goalAllowedInWorkFocus: Bool = false, silencedUntil: Date? = nil) {
            self.goalID = goalID
            self.kind = kind
            self.at = at
            self.gapStart = gapStart
            self.sleepFocusOn = sleepFocusOn
            self.workFocusOn = workFocusOn
            self.goalAllowedInWorkFocus = goalAllowedInWorkFocus
            self.silencedUntil = silencedUntil
        }
    }

    /// Effective budget after auto back-off (5 ignored in a row overall → −1, floor 1).
    public func effectiveBudget(history: [NudgeRecord]) -> Int {
        let recent = history.filter { $0.kind == .moment }.sorted { $0.sentAt > $1.sentAt }.prefix(5)
        let backedOff = recent.count == 5 && recent.allSatisfy { $0.outcome == .ignored }
        return max(1, budget.rawValue - (backedOff ? 1 : 0))
    }

    /// 3 ignored nudges in a row for one goal → stop nudging it (raise an insight instead).
    public func isGoalBackedOff(_ goalID: UUID, history: [NudgeRecord]) -> Bool {
        let last3 = history.filter { $0.goalID == goalID && $0.kind == .moment }
            .sorted { $0.sentAt > $1.sentAt }.prefix(3)
        return last3.count == 3 && last3.allSatisfy { $0.outcome == .ignored }
    }

    public func decide(_ r: Request, history: [NudgeRecord], calendar: Calendar = .current) -> Decision {
        switch r.kind {
        case .weeklyReview:
            return .allow
        case .critical:
            // Critical goals: one at due time + one follow-up; still respect Sleep Focus.
            if r.sleepFocusOn { return .deny("Sleep Focus") }
            let todays = history.filter { $0.goalID == r.goalID && $0.kind == .critical && calendar.isDate($0.sentAt, inSameDayAs: r.at) }
            return todays.count < 2 ? .allow : .deny("Critical follow-up already sent")
        case .moment, .counter:
            break
        }

        if r.sleepFocusOn { return .deny("Sleep Focus") }
        if r.workFocusOn && !r.goalAllowedInWorkFocus { return .deny("Work Focus") }
        if let until = r.silencedUntil, r.at < until { return .deny("Not today") }

        let comps = calendar.dateComponents([.hour, .minute], from: r.at)
        let minute = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let inQuiet = quietStartMinute > quietEndMinute
            ? (minute >= quietStartMinute || minute < quietEndMinute)
            : (minute >= quietStartMinute && minute < quietEndMinute)
        if inQuiet { return .deny("Quiet hours") }

        let today = history.filter { calendar.isDate($0.sentAt, inSameDayAs: r.at) && ($0.kind == .moment || $0.kind == .counter) }

        if today.count >= effectiveBudget(history: history) { return .deny("Daily budget used") }
        if let last = today.map(\.sentAt).max(), r.at.timeIntervalSince(last) < minSpacing {
            return .deny("Too soon after the last nudge")
        }
        if let gap = r.gapStart, today.contains(where: { $0.gapStart == gap }) {
            return .deny("Already nudged in this free gap")
        }
        if let goal = r.goalID {
            if today.filter({ $0.goalID == goal }).count >= maxPerGoalPerDay { return .deny("Goal's daily limit") }
            if isGoalBackedOff(goal, history: history) { return .deny("Ignored 3 times — backed off") }
        }
        return .allow
    }

    /// Start-rate per kind; under ~15 % means it's spam (README §7).
    public static func startRate(_ history: [NudgeRecord], kind: NudgeKind) -> Double? {
        let sent = history.filter { $0.kind == kind && $0.outcome != nil }
        guard sent.count >= 5 else { return nil }
        return Double(sent.filter { $0.outcome == .started }.count) / Double(sent.count)
    }
}

// MARK: - Recap launch rules (README §8)

public enum LaunchSource: String, Codable, Sendable {
    case appIcon, notificationAction, notificationBody, widget, liveActivity, deepLink
}

public enum RecapMode: String, Codable, CaseIterable, Sendable {
    case fullScreenWhenPlanChanges, alwaysBanner, off

    public var displayName: String {
        switch self {
        case .fullScreenWhenPlanChanges: "Full screen when the plan changes"
        case .alwaysBanner: "Always a banner"
        case .off: "Off"
        }
    }
}

public enum RecapPresentation: Equatable, Sendable {
    case fullScreen, banner, none
}

public enum RecapPolicy {
    /// - Parameters:
    ///   - fullScreenShownToday: the day's full-screen recap was already used (incl. by an action launch).
    ///   - planChanged: yesterday's misses changed today's order.
    public static func presentation(
        source: LaunchSource,
        now: Date,
        mode: RecapMode,
        planChanged: Bool,
        fullScreenShownToday: Bool,
        justOnboarded: Bool,
        calendar: Calendar = .current
    ) -> RecapPresentation {
        guard mode != .off, !justOnboarded else { return .none }
        let hour = calendar.component(.hour, from: now)
        guard hour < 12 else { return .none }          // banner only until midday
        let morning = hour < 11

        switch source {
        case .notificationAction, .widget, .liveActivity:
            return .none                                  // straight to the intent; banner later
        case .notificationBody, .deepLink:
            return .banner
        case .appIcon:
            if mode == .fullScreenWhenPlanChanges, morning, planChanged, !fullScreenShownToday {
                return .fullScreen
            }
            return .banner
        }
    }
}

// MARK: - Weekly review adjustments (README §6.9)

public enum ReviewAdjustment: String, CaseIterable, Sendable {
    case lower, keep, raise

    /// lower ≈ ×0.75, raise ≈ ×1.15, rounded to 5 (min 5).
    public func apply(toMinutes minutes: Int) -> Int {
        let factor: Double = switch self {
        case .lower: 0.75
        case .keep: 1
        case .raise: 1.15
        }
        let raw = Double(minutes) * factor
        return max(5, Int((raw / 5).rounded()) * 5)
    }
}
