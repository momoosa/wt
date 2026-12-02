// Momentum — data model sketch (handoff v2)
// Reference for README §3, §9, §16 and §17 (goal editor). Value types here; wrap them in SwiftData
// @Model classes (or store as Codable blobs) in the app. Compiles standalone
// against Foundation only.

import Foundation

// MARK: - Themes

/// What kind of goal it is. Drives colour, icon, analytics, paired apps.
/// Themes never carry triggers (README §3.1).
enum ThemeKey: String, Codable, CaseIterable, Identifiable {
    case focus, learn, move, create, meditate, chores, side
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .focus: "Focus"
        case .learn: "Learning"
        case .move: "Movement"
        case .create: "Creative"
        case .meditate: "Mindfulness"
        case .chores: "Chores"
        case .side: "Side project"
        }
    }
}

// MARK: - Goals

enum Weekday: Int, Codable, CaseIterable { case sun = 1, mon, tue, wed, thu, fri, sat }

/// How progress is measured (README §3.4).
enum Target: Codable, Hashable {
    /// Guitar: 60 min a week.
    case minutesPerWeek(Int)
    /// Nurosym 3–5×, Dermadry 5× (min == stretch). Catch-up only against `min`.
    case sessionsPerWeek(min: Int, stretch: Int)
    /// Every day; optional minutes per day. Missed only at end of day.
    case daily(minutes: Int?)
    /// "Most nights": behind only when the week can no longer reach `perWeek`.
    case mostDays(perWeek: Int, minutes: Int?)
    /// Water 8×/day, next prompt `spacingMinutes` after the last log.
    case countPerDay(Int, spacingMinutes: Int)
    /// Walk when the weather is good. Never behind, never missed.
    case opportunistic
    /// Medication at 21:00. `critical` bypasses the notification budget (README §7).
    case fixedTime(minuteOfDay: Int, critical: Bool)
}

/// Constraints on a goal — never triggers (README §3.1 rule 3).
enum Limit: Codable, Hashable {
    case onlyAt(PlaceID)                         // "Only at home"
    case onlyBefore(minuteOfDay: Int)            // "Only before 09:00"
    case onlyAfter(minuteOfDay: Int)             // "Only after 19:00"
    case window(startMinute: Int, endMinute: Int) // "Only 08:00–20:00"
    case days(Set<Weekday>)                      // "Weekdays only" / "Weekends only"
    case notDuringWorkFocus
}

/// One step of an interval routine (README §17.6). Mixed routines are normal:
/// a counter step (waits for "Done") can sit next to timed steps.
struct IntervalStep: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case effort, rest }
    enum Measure: Codable, Hashable {
        case timed(seconds: Int)
        /// "10", "3 × 12" — free text shown as-is; the step waits for "Done".
        case reps(String)
    }
    var id = UUID()
    var name: String
    var kind: Kind = .effort
    var measure: Measure
}

/// A routine is a list of steps and repeat groups (one level deep).
enum IntervalItem: Codable, Hashable {
    case step(IntervalStep)
    case group(times: Int, steps: [IntervalStep])

    /// Flattened in play order — what the timer, setlist and Live Activity use.
    static func expand(_ items: [IntervalItem]) -> [IntervalStep] {
        items.flatMap { item -> [IntervalStep] in
            switch item {
            case .step(let s): return [s]
            case .group(let times, let steps): return Array(repeating: steps, count: max(times, 1)).flatMap { $0 }
            }
        }
    }

    static func totalSeconds(_ items: [IntervalItem]) -> Int {
        expand(items).reduce(0) { sum, s in
            if case .timed(let sec) = s.measure { return sum + sec }
            return sum
        }
    }
}

/// Templates offered in the editor (README §17.6).
enum IntervalTemplates {
    static let runWalk: [IntervalItem] = [
        .step(.init(name: "Warm-up walk", kind: .rest, measure: .timed(seconds: 300))),
        .group(times: 6, steps: [.init(name: "Run", measure: .timed(seconds: 240)),
                                 .init(name: "Walk", kind: .rest, measure: .timed(seconds: 60))]),
        .step(.init(name: "Cool-down", kind: .rest, measure: .timed(seconds: 300))),
    ]
    static let footRehab: [IntervalItem] = [
        .step(.init(name: "Toe curls", measure: .reps("10"))),
        .group(times: 2, steps: [.init(name: "Heel stretch", measure: .timed(seconds: 30)),
                                 .init(name: "Rest", kind: .rest, measure: .timed(seconds: 10))]),
    ]
}

/// How each session is done (README §17.5).
enum SessionType: Codable, Hashable {
    case timer(minutes: Int, shortVersionMinutes: Int?)
    case intervals([IntervalItem])
    case tick
}

/// Scenario 4: a larger goal can absorb a missed smaller one.
struct GoalLink: Codable, Hashable {
    var goalID: UUID
    /// A session of this goal ≥ `minimumMinutes` covers one missed day of `goalID` that week.
    var absorbsMissedDays: Int
    var minimumMinutes: Int
}

struct Goal: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var theme: ThemeKey
    var target: Target
    /// Timer / intervals / tick (README §17.5).
    var session: SessionType
    var limits: [Limit] = []
    var screenFree: Bool = false
    var nudgesEnabled: Bool = true
    var linked: GoalLink?
    var createdAt = Date()
    var archived = false
}

// MARK: - Moments

struct PlaceID: Codable, Hashable, RawRepresentable {
    var rawValue: String
    static let home = PlaceID(rawValue: "home")
    static let desk = PlaceID(rawValue: "desk")
    static let gym = PlaceID(rawValue: "gym")
}

enum WeatherCondition: String, Codable { case dry, rain, sun, cold, warm }
enum FocusKind: String, Codable { case work, personal, sleep, fitness, reading }
enum MoodBand: String, Codable { case low, ok, high }

/// A condition a moment can test (README §3.2).
enum ProgressUnit: String, Codable { case minutes, sessions }
enum ProgressPeriod: String, Codable { case today, week }

enum Condition: Codable, Hashable {
    case place(PlaceID)
    case timeWindow(startMinute: Int, endMinute: Int, days: Set<Weekday>)
    case weather(WeatherCondition)
    case freeGap(minMinutes: Int)
    case afterMeetingEnds(minGapMinutes: Int)
    case wfhDay
    case focus(FocusKind)
    case ringsBelow(exerciseMinutes: Int)
    case mood(MoodBand)
    case beforeBedtime(minutes: Int)
    case afterGoalCompleted(UUID, withinMinutes: Int)
    /// Moment builder (README §19.7)
    case duringGoal(UUID)
    case afterGoalProgress(UUID, amount: Int, unit: ProgressUnit, period: ProgressPeriod)
}

/// When goals surface. Triggers live only here.
struct Moment: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var isEnabled = true
    var conditions: [Condition]
    var includedThemes: Set<ThemeKey> = []
    var includedGoals: Set<UUID> = []
    var excludedGoals: Set<UUID> = []
    /// Optional distraction lock while a nudge from this moment waits (Meditation Moments).
    var locksDistractions = false

    /// Rule 1: in if added individually or via theme, unless excluded.
    func includes(_ goal: Goal) -> Bool {
        guard !excludedGoals.contains(goal.id) else { return false }
        return includedGoals.contains(goal.id) || includedThemes.contains(goal.theme)
    }

    /// Rule 2: the reason shown on goal detail, e.g. "via Chores".
    func membershipReason(for goal: Goal) -> String? {
        guard includes(goal) else { return nil }
        return includedGoals.contains(goal.id) ? nil : "via \(goal.theme.displayName)"
    }
}

// MARK: - Sessions

enum Mood: Int, Codable, CaseIterable { case drained, okay, good, strong, flow }
enum SessionSource: String, Codable { case today, goalDetail, notification, widget, liveActivity, shield, manualEntry }

struct Session: Codable, Hashable, Identifiable {
    var id = UUID()
    var goalID: UUID
    var start: Date
    var seconds: Int
    /// For count / tick goals.
    var count: Int = 1
    var completedIntervals: Int?
    var mood: Mood?
    var source: SessionSource
}

// MARK: - Screen Time pairing

struct Pairing: Codable, Hashable, Identifiable {
    var id = UUID()
    var theme: ThemeKey
    /// nil = every goal in the theme.
    var goalIDs: Set<UUID>?
    /// Encoded FamilyActivitySelection. Store in the App Group container.
    var selection: Data
    var pauseGraceSeconds = 120
}

struct WindDownSettings: Codable, Hashable {
    enum BedtimeSource: String, Codable { case health, sleepFocus, manual }
    var enabled = false
    var source: BedtimeSource = .health
    var manualBedtimeMinute = 23 * 60
    var windowMinutes = 60
    var restingApps: Data?
    var wakeMinute = 7 * 60
}

// MARK: - Notifications & recap

enum NotificationBudget: Int, Codable { case gentle = 1, standard = 3, handsOn = 5 }
enum RecapMode: String, Codable { case fullScreenWhenPlanChanges, alwaysBanner, off }

struct NotificationLedgerEntry: Codable, Hashable {
    enum Outcome: String, Codable { case started, later, notToday, ignored }
    var goalID: UUID?
    var sentAt: Date
    var outcome: Outcome?
}

// MARK: - Weekly progress (derived)

struct WeekProgress {
    var minutes: Int
    var sessions: Int
    var daysDone: Set<Weekday>

    /// "Behind" per README §3.4. `fractionOfWeekElapsed` 0…1.
    func isBehind(_ target: Target, fractionOfWeekElapsed f: Double, daysLeft: Int) -> Bool {
        switch target {
        case .minutesPerWeek(let n):
            return Double(minutes) < Double(n) * f * 0.4
        case .sessionsPerWeek(let min, _):
            return Double(sessions) < Double(min) * f * 0.4
        case .mostDays(let perWeek, _):
            return daysDone.count + daysLeft < perWeek
        case .daily, .countPerDay, .opportunistic, .fixedTime:
            return false // judged per day, never "catch up"
        }
    }
}

// MARK: - Focus & capacity (README §18)

enum FocusState: String, Codable, CaseIterable {
    case focus          // catch-up, nudges, ranking priority; commits its weekly target
    case tickingOver    // offered when a moment fits; ≈1 session/week; commits no time
    case resting        // hidden from Today, excluded from totals; history kept
    case alwaysOn       // critical goals — outside focus and capacity
}

struct FocusCandidate {
    var goalID: UUID
    var weeklyTargetMinutes: Int   // 0 for count / fixed / opportunistic
    var isImportant: Bool
    var isCritical: Bool
    var isOpportunistic: Bool
    var isBehind: Bool
    var daysSinceLastSession: Int
}

enum FocusPlanner {
    /// Committed minutes for a goal in a state (only focus commits time).
    static func ask(_ c: FocusCandidate, _ state: FocusState) -> Int {
        (state == .focus && !c.isCritical) ? c.weeklyTargetMinutes : 0
    }

    static func load(_ candidates: [FocusCandidate], _ states: [UUID: FocusState]) -> Int {
        candidates.reduce(0) { $0 + ask($1, states[$1.goalID] ?? .tickingOver) }
    }

    /// Triage / review suggestion (README §18.3). Deterministic.
    static func suggest(_ candidates: [FocusCandidate], freeMinutes: Int,
                        maxFocus: Int = 4, fillRatio: Double = 0.8, restAfterDays: Int = 21) -> [UUID: FocusState] {
        var states: [UUID: FocusState] = [:]
        for c in candidates {
            states[c.goalID] = c.isCritical ? .alwaysOn
                : (c.daysSinceLastSession >= restAfterDays ? .resting : .tickingOver)
        }
        let scored = candidates
            .filter { states[$0.goalID] == .tickingOver && !$0.isOpportunistic }
            .map { c -> (FocusCandidate, Double) in
                let score = (c.isImportant ? 5 : 0) + (c.isBehind ? 1.5 : 0) + Double(min(c.daysSinceLastSession, 14)) / 14
                return (c, score)
            }
            .sorted { $0.1 > $1.1 }
        var load = 0, count = 0
        for (c, _) in scored where count < maxFocus {
            guard Double(load + c.weeklyTargetMinutes) <= Double(freeMinutes) * fillRatio else { continue }
            states[c.goalID] = .focus
            load += c.weeklyTargetMinutes
            count += 1
        }
        return states
    }

    /// Today shows at most this many Catch up badges (most behind focus goals).
    static let maxCatchUpBadges = 2

    /// "Rest it?" insight window (README §18.5).
    static func suggestsRest(_ c: FocusCandidate, state: FocusState) -> Bool {
        state == .tickingOver && !c.isCritical && (14..<21).contains(c.daysSinceLastSession)
    }
}
