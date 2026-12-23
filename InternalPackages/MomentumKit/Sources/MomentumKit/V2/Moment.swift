//
//  Moment.swift
//  MomentumKit — v2
//
//  Moments decide *when* goals surface (README §3). Triggers live only here;
//  goals carry limits, themes carry colour / icon / paired apps.
//  Plain Codable values — persisted as JSON by the app (no SwiftData schema change).
//

import Foundation

// MARK: - Themes

/// The seven v2 themes. Mirrors the app's `GlowTheme` (which adds colours).
public enum MomentTheme: String, Codable, CaseIterable, Sendable, Hashable {
    case focus, learn, move, create, meditate, chores, side

    public var displayName: String {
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

// MARK: - Conditions

public enum MomentPlace: String, Codable, CaseIterable, Sendable {
    case home, work, gym, out
    public var displayName: String { rawValue.capitalized }
}

public enum MomentWeather: String, Codable, CaseIterable, Sendable {
    case dry, rain, sun, cold, warm
    public var displayName: String { rawValue.capitalized }
}

public enum MomentFocus: String, Codable, CaseIterable, Sendable {
    case work, personal, sleep, fitness, reading
    public var displayName: String { rawValue.capitalized }
}

public enum MomentMood: String, Codable, CaseIterable, Sendable {
    case low, ok, high
}

/// A time-of-day window in minutes since midnight (README §19.8).
public struct MomentTimeWindow: Codable, Hashable, Sendable {
    public var start: Int
    public var end: Int
    public init(start: Int, end: Int) { self.start = start; self.end = end }

    func contains(minute: Int) -> Bool {
        start <= end ? (minute >= start && minute < end) : (minute >= start || minute < end)
    }
}

/// "After 20 min of …" vs "after 3 × …" (README §19.7).
public enum MomentProgressUnit: String, Codable, CaseIterable, Sendable { case minutes, sessions }
public enum MomentProgressPeriod: String, Codable, CaseIterable, Sendable { case today, week }

/// Logged progress for a goal, for `afterGoalProgress` conditions.
public struct MomentGoalProgress: Sendable, Hashable {
    public var minutesToday: Int
    public var sessionsToday: Int
    public var minutesWeek: Int
    public var sessionsWeek: Int
    public init(minutesToday: Int = 0, sessionsToday: Int = 0, minutesWeek: Int = 0, sessionsWeek: Int = 0) {
        self.minutesToday = minutesToday
        self.sessionsToday = sessionsToday
        self.minutesWeek = minutesWeek
        self.sessionsWeek = sessionsWeek
    }
}

/// One condition a moment tests (README §3.2). All of a moment's conditions must hold.
public enum MomentCondition: Codable, Hashable, Sendable {
    case place(MomentPlace)
    /// Minutes since midnight; `days` uses Calendar weekday numbers (1 = Sunday). Empty = every day.
    case timeWindow(start: Int, end: Int, days: Set<Int>)
    case weather(MomentWeather)
    case freeGap(minMinutes: Int)
    /// Fires for `windowMinutes` after a meeting ends, if at least `minGap` minutes are free.
    case afterMeetingEnds(minGap: Int, windowMinutes: Int)
    case wfhDay
    case focus(MomentFocus)
    case ringsBelow(exerciseMinutes: Int)
    case mood(MomentMood)
    case beforeBedtime(minutes: Int)
    case afterGoalCompleted(goalID: UUID, withinMinutes: Int)

    // Moment builder (README §19.7–19.8). Multi-select stickers hold several values
    // and the condition holds if ANY of them does ("at home or the gym"). They're
    // separate cases so moments saved with the single-value cases keep decoding.
    case places(Set<MomentPlace>)
    case weathers(Set<MomentWeather>)
    case timeWindows([MomentTimeWindow], days: Set<Int>)
    case moods(Set<MomentMood>)
    case focuses(Set<MomentFocus>)
    /// While a session of that goal is running.
    case duringGoal(goalID: UUID)
    /// Once enough of another goal is logged ("after 20 min of Morning run today").
    case afterGoalProgress(goalID: UUID, amount: Int, unit: MomentProgressUnit, period: MomentProgressPeriod)

    public var label: String {
        switch self {
        case .place(let p): return p.displayName
        case .timeWindow(let s, let e, let days):
            let range = "\(Self.hhmm(s))–\(Self.hhmm(e))"
            if days.isEmpty { return range }
            if days == [2, 3, 4, 5, 6] { return "Weekdays \(range)" }
            if days == [1, 7] { return "Weekends \(range)" }
            return range
        case .weather(let w): return w.displayName
        case .freeGap(let m): return "\(m)+ min free"
        case .afterMeetingEnds(let g, _): return "After a meeting · \(g)+ min free"
        case .wfhDay: return "Work-from-home day"
        case .focus(let f): return "\(f.displayName) Focus"
        case .ringsBelow(let m): return "Under \(m) exercise min"
        case .mood(let m): return "Feeling \(m.rawValue)"
        case .beforeBedtime(let m): return "\(m) min before bed"
        case .afterGoalCompleted: return "After another goal"
        case .places(let ps): return ps.map(\.displayName).sorted().joined(separator: " or ")
        case .weathers(let ws): return ws.map(\.displayName).sorted().joined(separator: " or ")
        case .timeWindows(let windows, let days):
            let range = windows.map { "\(Self.hhmm($0.start))–\(Self.hhmm($0.end))" }.joined(separator: " or ")
            if days == [2, 3, 4, 5, 6] { return "Weekdays \(range)" }
            if days == [1, 7] { return "Weekends \(range)" }
            return range
        case .moods(let ms): return "Feeling " + ms.map(\.rawValue).sorted().joined(separator: " or ")
        case .focuses(let fs): return fs.map(\.displayName).sorted().joined(separator: " or ") + " Focus"
        case .duringGoal: return "While doing another goal"
        case .afterGoalProgress(_, let amount, let unit, let period):
            return "After \(amount)\(unit == .minutes ? " min" : "×") \(period == .today ? "today" : "this week")"
        }
    }

    public var symbol: String {
        switch self {
        case .place: "location.fill"
        case .timeWindow: "clock.fill"
        case .weather: "cloud.sun.fill"
        case .freeGap, .afterMeetingEnds: "calendar"
        case .wfhDay: "house.fill"
        case .focus: "moon.fill"
        case .ringsBelow: "figure.walk"
        case .mood: "face.smiling"
        case .beforeBedtime: "bed.double.fill"
        case .afterGoalCompleted, .afterGoalProgress: "link"
        case .duringGoal: "play.circle.fill"
        case .places: "location.fill"
        case .weathers: "cloud.sun.fill"
        case .timeWindows: "clock.fill"
        case .moods: "face.smiling"
        case .focuses: "moon.fill"
        }
    }

    public static func hhmm(_ minutes: Int) -> String {
        String(format: "%02d:%02d", (minutes / 60) % 24, minutes % 60)
    }
}

// MARK: - Context snapshot

/// Everything a moment can test, captured at one instant. Unknown signals are nil
/// and make conditions that need them false (never "probably true").
public struct MomentContext: Sendable {
    public var now: Date
    public var place: MomentPlace?
    public var weather: MomentWeather?
    /// Every tag the current weather earns ("sunny" is also "dry", 24° is "warm").
    /// When set, weather conditions use it instead of `weather`.
    public var weatherTags: Set<MomentWeather>?
    public var freeMinutesNow: Int?
    public var minutesSinceMeetingEnded: Int?
    public var isWFHDay: Bool
    public var focus: MomentFocus?
    /// Focuses whose Momentum filter has reported in. nil: not known, so an
    /// unseen Focus counts as off (the engine's old behaviour).
    public var connectedFocuses: Set<MomentFocus>?
    public var exerciseMinutesToday: Int?
    public var mood: MomentMood?
    public var minutesToBedtime: Int?
    /// Goal ID → when it was completed today.
    public var completedToday: [UUID: Date]
    /// The goal whose session is running right now (`duringGoal`).
    public var runningGoalID: UUID?
    /// Logged progress by goal (`afterGoalProgress`).
    public var goalProgress: [UUID: MomentGoalProgress]

    public init(
        now: Date = .now,
        place: MomentPlace? = nil,
        weather: MomentWeather? = nil,
        weatherTags: Set<MomentWeather>? = nil,
        freeMinutesNow: Int? = nil,
        minutesSinceMeetingEnded: Int? = nil,
        isWFHDay: Bool = false,
        focus: MomentFocus? = nil,
        connectedFocuses: Set<MomentFocus>? = nil,
        exerciseMinutesToday: Int? = nil,
        mood: MomentMood? = nil,
        minutesToBedtime: Int? = nil,
        completedToday: [UUID: Date] = [:],
        runningGoalID: UUID? = nil,
        goalProgress: [UUID: MomentGoalProgress] = [:]
    ) {
        self.now = now
        self.place = place
        self.weather = weather
        self.weatherTags = weatherTags
        self.freeMinutesNow = freeMinutesNow
        self.minutesSinceMeetingEnded = minutesSinceMeetingEnded
        self.isWFHDay = isWFHDay
        self.focus = focus
        self.connectedFocuses = connectedFocuses
        self.exerciseMinutesToday = exerciseMinutesToday
        self.mood = mood
        self.minutesToBedtime = minutesToBedtime
        self.completedToday = completedToday
        self.runningGoalID = runningGoalID
        self.goalProgress = goalProgress
    }
}

/// What one condition says right now (moment detail handoff §2). "Could not check"
/// is never turned into "no": it blocks the moment, but the screen says what's missing.
public enum MomentConditionState: String, Sendable, Hashable {
    case yes, no, unknown

    /// Several values in one condition ("home or the gym"): one that holds is enough;
    /// an unchecked one only matters when none holds.
    static func any(_ states: [MomentConditionState]) -> MomentConditionState {
        if states.contains(.yes) { return .yes }
        if states.isEmpty || states.contains(.unknown) { return .unknown }
        return .no
    }

    init(_ holds: Bool) { self = holds ? .yes : .no }
}

extension MomentCondition {
    /// The engine's test: only a condition that was checked and holds counts.
    public func holds(in ctx: MomentContext, calendar: Calendar = .current) -> Bool {
        state(in: ctx, calendar: calendar) == .yes
    }

    /// The one evaluator, used by the ranking engine (through `holds`) and the moment screen.
    public func state(in ctx: MomentContext, calendar: Calendar = .current) -> MomentConditionState {
        switch self {
        case .place(let p):
            guard let here = ctx.place else { return .unknown }
            return .init(here == p)
        case .places(let ps):
            guard let here = ctx.place else { return .unknown }
            return .init(ps.contains(here))
        case .timeWindow(let start, let end, let days):
            return .init(Self.inWindow(MomentTimeWindow(start: start, end: end), days: days, at: ctx.now, calendar: calendar))
        case .timeWindows(let windows, let days):
            return .init(windows.contains { Self.inWindow($0, days: days, at: ctx.now, calendar: calendar) })
        case .weather(let w):
            if let tags = ctx.weatherTags { return .init(tags.contains(w)) }
            guard let now = ctx.weather else { return .unknown }
            return .init(now == w)
        case .weathers(let ws):
            if let tags = ctx.weatherTags { return .init(!tags.isDisjoint(with: ws)) }
            guard let now = ctx.weather else { return .unknown }
            return .init(ws.contains(now))
        case .freeGap(let min):
            guard let free = ctx.freeMinutesNow else { return .unknown }
            return .init(free >= min)
        case .afterMeetingEnds(let minGap, let window):
            guard let free = ctx.freeMinutesNow else { return .unknown }
            guard let since = ctx.minutesSinceMeetingEnded else { return .no }
            return .init(since <= window && free >= minGap)
        case .wfhDay:
            guard ctx.freeMinutesNow != nil else { return .unknown }
            return .init(ctx.isWFHDay)
        case .focus(let f):
            return Self.focusState([f], ctx)
        case .focuses(let fs):
            return Self.focusState(fs, ctx)
        case .ringsBelow(let m):
            guard let ex = ctx.exerciseMinutesToday else { return .unknown }
            return .init(ex < m)
        case .mood(let m):
            guard let mood = ctx.mood else { return .unknown }
            return .init(mood == m)
        case .moods(let ms):
            guard let mood = ctx.mood else { return .unknown }
            return .init(ms.contains(mood))
        case .beforeBedtime(let m):
            guard let toBed = ctx.minutesToBedtime else { return .unknown }
            return .init(toBed >= 0 && toBed <= m)
        case .afterGoalCompleted(let id, let within):
            guard let at = ctx.completedToday[id] else { return .no }
            let minutes = ctx.now.timeIntervalSince(at) / 60
            return .init(minutes >= 0 && minutes <= Double(within))
        case .duringGoal(let id):
            return .init(ctx.runningGoalID == id)
        case .afterGoalProgress(let id, let amount, let unit, let period):
            guard let p = ctx.goalProgress[id] else { return .no }
            let value = switch (unit, period) {
            case (.minutes, .today): p.minutesToday
            case (.minutes, .week): p.minutesWeek
            case (.sessions, .today): p.sessionsToday
            case (.sessions, .week): p.sessionsWeek
            }
            return .init(value >= amount)
        }
    }

    /// Start included, end not. A window that passes midnight belongs to the day it
    /// starts: 22:00–01:00 on Fridays holds at 00:30 on Saturday.
    static func inWindow(_ w: MomentTimeWindow, days: Set<Int>, at now: Date, calendar: Calendar) -> Bool {
        let comps = calendar.dateComponents([.hour, .minute, .weekday], from: now)
        let minute = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let today = comps.weekday ?? 1
        let yesterday = today == 1 ? 7 : today - 1
        func on(_ day: Int) -> Bool { days.isEmpty || days.contains(day) }
        if w.start <= w.end { return on(today) && minute >= w.start && minute < w.end }
        return (minute >= w.start && on(today)) || (minute < w.end && on(yesterday))
    }

    /// A Focus whose filter was never added can't be seen, so it's unknown, not off.
    /// Asking for several: one that's on is enough.
    private static func focusState(_ wanted: Set<MomentFocus>, _ ctx: MomentContext) -> MomentConditionState {
        if let on = ctx.focus, wanted.contains(on) { return .yes }
        guard let connected = ctx.connectedFocuses else { return .no }
        return wanted.isSubset(of: connected) ? .no : .unknown
    }
}

// MARK: - Moment

/// Every condition must hold. `waiting` lists the blocking ones (no and unknown
/// together) by index, in the moment's order.
public enum MomentResult: Equatable, Sendable {
    case noTriggers
    case waiting([Int])
    case onNow

    public init(_ states: [MomentConditionState]) {
        if states.isEmpty { self = .noTriggers; return }
        let blocking = states.indices.filter { states[$0] != .yes }
        self = blocking.isEmpty ? .onNow : .waiting(blocking)
    }
}

public struct Moment: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var conditions: [MomentCondition]
    public var includedThemes: Set<MomentTheme>
    public var includedGoals: Set<UUID>
    public var excludedGoals: Set<UUID>
    /// Optional distraction lock while a nudge from this moment waits.
    public var locksDistractions: Bool
    /// Max nudges per day from this moment (calendar moments default to 2).
    public var maxNudgesPerDay: Int
    /// Future-tense phrase for "Shows up when {phrase}", e.g. "you get home".
    public var phrase: String?

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        conditions: [MomentCondition],
        includedThemes: Set<MomentTheme> = [],
        includedGoals: Set<UUID> = [],
        excludedGoals: Set<UUID> = [],
        locksDistractions: Bool = false,
        maxNudgesPerDay: Int = 2,
        phrase: String? = nil
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.conditions = conditions
        self.includedThemes = includedThemes
        self.includedGoals = includedGoals
        self.excludedGoals = excludedGoals
        self.locksDistractions = locksDistractions
        self.maxNudgesPerDay = maxNudgesPerDay
        self.phrase = phrase
    }

    /// Rule 1: in if added individually or via its theme, unless excluded.
    public func includes(goalID: UUID, theme: MomentTheme) -> Bool {
        guard !excludedGoals.contains(goalID) else { return false }
        return includedGoals.contains(goalID) || includedThemes.contains(theme)
    }

    /// Rule 2: "via Chores" when membership comes from the theme.
    public func membershipReason(goalID: UUID, theme: MomentTheme) -> String? {
        guard includes(goalID: goalID, theme: theme) else { return nil }
        return includedGoals.contains(goalID) ? nil : "via \(theme.displayName)"
    }

    /// All conditions hold. A moment with no conditions is never active.
    public func isActive(in ctx: MomentContext, calendar: Calendar = .current) -> Bool {
        isEnabled && result(in: ctx, calendar: calendar) == .onNow
    }

    /// Why the moment is or isn't on, condition by condition (moment detail handoff §3).
    /// The same answer `isActive` uses, so the screen can't explain the wrong thing.
    public func result(in ctx: MomentContext, calendar: Calendar = .current) -> MomentResult {
        MomentResult(conditions.map { $0.state(in: ctx, calendar: calendar) })
    }

    /// 0…1 — share of conditions that hold, for "waiting on" reasons and ranking.
    public func strength(in ctx: MomentContext, calendar: Calendar = .current) -> Double {
        guard isEnabled, !conditions.isEmpty else { return 0 }
        let held = conditions.filter { $0.holds(in: ctx, calendar: calendar) }.count
        return Double(held) / Double(conditions.count)
    }

    /// The first condition that doesn't hold — shown as "Waiting for: …".
    public func missingCondition(in ctx: MomentContext, calendar: Calendar = .current) -> MomentCondition? {
        conditions.first { !$0.holds(in: ctx, calendar: calendar) }
    }

    public var summary: String { conditions.map(\.label).joined(separator: " · ") }
}

// MARK: - Evaluation across moments

public enum MomentEvaluator {
    public struct Match: Sendable {
        public let moment: Moment
        public let reason: String?
    }

    /// Active moments that include this goal, strongest first.
    public static func activeMatches(goalID: UUID, theme: MomentTheme, moments: [Moment], context: MomentContext) -> [Match] {
        moments
            .filter { $0.includes(goalID: goalID, theme: theme) && $0.isActive(in: context) }
            .map { Match(moment: $0, reason: $0.membershipReason(goalID: goalID, theme: theme)) }
    }

    /// Best partial match for "Waiting on a moment" rows.
    public static func waitingReason(goalID: UUID, theme: MomentTheme, moments: [Moment], context: MomentContext) -> String? {
        let candidates = moments.filter { $0.includes(goalID: goalID, theme: theme) && $0.isEnabled }
        guard let best = candidates.max(by: { $0.strength(in: context) < $1.strength(in: context) }) else { return nil }
        if let missing = best.missingCondition(in: context) {
            return "Waits for \(missing.label.lowercased()) · \(best.name)"
        }
        return best.name
    }

    /// Moment-strength signal (0…1) for ranking.
    public static func strength(goalID: UUID, theme: MomentTheme, moments: [Moment], context: MomentContext) -> Double {
        moments
            .filter { $0.includes(goalID: goalID, theme: theme) }
            .map { $0.isActive(in: context) ? 1 : $0.strength(in: context) * 0.5 }
            .max() ?? 0
    }
}
