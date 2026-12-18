//
//  GoalEditorV2Model.swift
//  Momentum — v2 design
//
//  The goal editor's draft and all of its copy (README §17): the rhythm grammar,
//  "If you miss one", the weekly load, the "On Today" preview line, interval
//  layouts and templates, "Only…" limits, duration parsing and the
//  describe-it parser. Pure values — no SwiftData; GoalEditorV2Saver persists.
//

import Foundation
import SwiftUI
import MomentumKit

// MARK: - Rhythm

enum EditorRhythm: String, CaseIterable, Identifiable, Codable {
    case week, day, mostDays, count, fixed, whenever
    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: "A week"
        case .day: "Every day"
        case .mostDays: "Most days"
        case .count: "Times a day"
        case .fixed: "At a set time"
        case .whenever: "Whenever it fits"
        }
    }

    var detail: String {
        switch self {
        case .week: "Sessions or minutes across the week. Best for most goals."
        case .day: "Once a day, whenever a moment fits."
        case .mostDays: "A forgiving number of days — missing one is fine."
        case .count: "Little and often, spaced through the day."
        case .fixed: "Same time every day. Can be marked important."
        case .whenever: "No target. Shows up when its moment does."
        }
    }
}

enum WeekMeasure: String, Codable { case sessions, minutes }

enum EditorSessionType: String, CaseIterable, Identifiable, Codable {
    case timer, intervals, tick
    var id: String { rawValue }
    var label: String {
        switch self {
        case .timer: "Timer"
        case .intervals: "Intervals"
        case .tick: "Just a tick"
        }
    }
}

// MARK: - Interval layout (README §17.6)

/// One step of a routine. Mixed routines are normal: a counter step (waits for
/// "Done") can sit next to timed steps.
struct IntervalStep: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case effort, rest }
    enum Measure: Codable, Hashable {
        case timed(seconds: Int)
        /// "10", "3 × 12" — shown as written; the step waits for "Done".
        case reps(String)
    }

    var id = UUID()
    var name: String
    var kind: Kind = .effort
    var measure: Measure
    /// How many times in a row: 10 × 1 rep, 8 × 40 s.
    var times = 1
    /// A break between the repeats (not after the last); 0 for none.
    var restBetween = 0
    /// What the break is called ("Walk"); "Rest" when nil.
    var restName: String?

    init(id: UUID = UUID(), name: String, kind: Kind = .effort, measure: Measure,
         times: Int = 1, restBetween: Int = 0, restName: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.measure = measure
        self.times = times
        self.restBetween = restBetween
        self.restName = restName
    }

    private enum CodingKeys: String, CodingKey { case id, name, kind, measure, times, restBetween, restName }

    /// Routines saved before repeats existed have none of the repeat fields.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .effort
        measure = try c.decode(Measure.self, forKey: .measure)
        times = try c.decodeIfPresent(Int.self, forKey: .times) ?? 1
        restBetween = try c.decodeIfPresent(Int.self, forKey: .restBetween) ?? 0
        restName = try c.decodeIfPresent(String.self, forKey: .restName)
    }

    /// The steps it plays as: each repeat ("Push-up · 2 of 10"), with the breaks between.
    var played: [IntervalStep] {
        guard times > 1 else { return [self] }
        return (1...times).flatMap { i -> [IntervalStep] in
            var copy = IntervalStep(name: "\(name) · \(i) of \(times)", kind: kind, measure: measure)
            copy.id = id
            guard i < times, restBetween > 0 else { return [copy] }
            return [copy, .timed(restName ?? "Rest", restBetween, .rest)]
        }
    }

    /// "Heel stretch 30s", "10 Toe curls", with "2 × " in front when it repeats.
    var summary: String {
        let value = reps.map { "\($0) \(name)" } ?? "\(name) \(EditorFormat.seconds(seconds ?? 0))"
        return times > 1 ? "\(times) × \(value)" : value
    }

    var seconds: Int? { if case .timed(let s) = measure { s } else { nil } }
    var reps: String? { if case .reps(let r) = measure { r } else { nil } }
    var isEffort: Bool { kind == .effort }

    static func timed(_ name: String, _ seconds: Int, _ kind: Kind = .effort) -> IntervalStep {
        IntervalStep(name: name, kind: kind, measure: .timed(seconds: seconds))
    }

    /// `times` in a row, with `rest` seconds between them.
    func repeated(_ times: Int, rest: Int = 0, restName: String? = nil) -> IntervalStep {
        var s = self
        s.times = times
        s.restBetween = rest
        s.restName = restName
        return s
    }

    static func counter(_ name: String, _ reps: String) -> IntervalStep {
        IntervalStep(name: name, kind: .effort, measure: .reps(reps))
    }
}

/// A routine is a list of steps, each of which can repeat. Repeat groups (one level deep)
/// are how older routines repeated several steps; they still load and play. Stored as
/// JSON in `IntervalList.layoutData`; `IntervalList.intervals` holds the flat play order.
enum IntervalItem: Codable, Hashable {
    case step(IntervalStep)
    case group(times: Int, steps: [IntervalStep])

    static func expand(_ items: [IntervalItem]) -> [IntervalStep] {
        items.flatMap { item -> [IntervalStep] in
            switch item {
            case .step(let s): return s.played
            case .group(let times, let steps): return Array(repeating: steps.flatMap(\.played), count: max(times, 1)).flatMap { $0 }
            }
        }
    }

    static func totalSeconds(_ items: [IntervalItem]) -> Int {
        expand(items).reduce(0) { $0 + ($1.seconds ?? 0) }
    }

    /// Session-line summary (README §17.6).
    static func summary(_ items: [IntervalItem]) -> String {
        // As written, before repeats are spelled out.
        let written = items.flatMap { item -> [IntervalStep] in
            switch item { case .step(let s): [s]; case .group(_, let steps): steps }
        }
        guard !written.isEmpty else { return "No steps yet" }
        let counted = written.filter { $0.reps != nil }.count
        if counted == written.count { return "\(counted) exercises" }
        if counted > 0 {
            // Mixed: read it as a sequence — "10 Toe curls → 2 × Heel stretch 30s".
            let parts: [String] = items.compactMap { item in
                switch item {
                case .step(let s): return s.isEffort ? s.summary : nil
                case .group(let times, let group):
                    return "\(times) × " + group.filter(\.isEffort).map(\.summary).joined(separator: " / ")
                }
            }
            return parts.count > 2 ? parts.prefix(2).joined(separator: " → ") + " → …" : parts.joined(separator: " → ")
        }
        let core: String
        if let s = written.first(where: { $0.times > 1 && $0.isEffort }) {
            core = s.summary + (s.restBetween > 0 ? " / \(s.restName ?? "Rest") \(EditorFormat.seconds(s.restBetween))" : "")
        } else if case .group(let times, let group)? = items.first(where: { if case .group = $0 { true } else { false } }) {
            core = "\(times) × " + group.map { "\($0.name) \(EditorFormat.seconds($0.seconds ?? 0))" }.joined(separator: " / ")
        } else {
            core = "\(expand(items).count) steps"
        }
        return "\(core) · \(EditorFormat.minutes(max(1, Int((Double(totalSeconds(items)) / 60).rounded()))))"
    }

    // Path helpers — (item index, step index within a group).
    struct Path: Hashable, Identifiable {
        var item: Int
        var step: Int?
        var id: String { "\(item)-\(step ?? -1)" }
    }

    static func step(at path: Path, in items: [IntervalItem]) -> IntervalStep? {
        guard items.indices.contains(path.item) else { return nil }
        switch items[path.item] {
        case .step(let s): return path.step == nil ? s : nil
        case .group(_, let steps):
            guard let j = path.step, steps.indices.contains(j) else { return nil }
            return steps[j]
        }
    }

    static func update(_ items: inout [IntervalItem], at path: Path, _ change: (inout IntervalStep) -> Void) {
        guard items.indices.contains(path.item) else { return }
        switch items[path.item] {
        case .step(var s):
            change(&s)
            items[path.item] = .step(s)
        case .group(let times, var steps):
            guard let j = path.step, steps.indices.contains(j) else { return }
            change(&steps[j])
            items[path.item] = .group(times: times, steps: steps)
        }
    }

    static func remove(_ items: inout [IntervalItem], at path: Path) {
        guard items.indices.contains(path.item) else { return }
        guard let j = path.step, case .group(let times, var steps) = items[path.item] else {
            items.remove(at: path.item)
            return
        }
        guard steps.indices.contains(j) else { return }
        steps.remove(at: j)
        if steps.isEmpty { items.remove(at: path.item) } else { items[path.item] = .group(times: times, steps: steps) }
    }
}

enum IntervalTemplates {
    static let all: [(name: String, items: [IntervalItem])] = [
        ("Run / walk", [
            .step(.timed("Warm-up walk", 300, .rest)),
            .step(.timed("Run", 240).repeated(6, rest: 60, restName: "Walk")),
            .step(.timed("Cool-down", 300, .rest)),
        ]),
        ("HIIT 40/20", [
            .step(.timed("Warm-up", 180, .rest)),
            .step(.timed("Work", 40).repeated(8, rest: 20)),
            .step(.timed("Cool-down", 180, .rest)),
        ]),
        ("Pomodoro", [
            .step(.timed("Focus", 1500).repeated(4, rest: 300, restName: "Break")),
        ]),
        ("Stretch 6 × 30s", ["Hamstring", "Hip flexor", "Shoulders", "Calves", "Quads", "Back"].map { .step(.timed($0, 30)) }),
        ("Foot rehab", [
            .step(.counter("Toe curls", "10")),
            .step(.timed("Heel stretch", 30).repeated(2, rest: 10)),
        ]),
        ("Sets & reps", [
            .step(.counter("Squats", "3 × 12")),
            .step(.timed("Rest", 60, .rest)),
            .step(.counter("Push-ups", "3 × 10")),
        ]),
    ]

    /// Fresh IDs each time a template is applied.
    static func items(named name: String) -> [IntervalItem] {
        let items = all.first { $0.name == name }?.items ?? all[0].items
        return items.map { item in
            switch item {
            case .step(var s): s.id = UUID(); return .step(s)
            case .group(let t, let steps): return .group(times: t, steps: steps.map { var s = $0; s.id = UUID(); return s })
            }
        }
    }
}

// MARK: - Limits (README §17.4) — hard filters, never triggers

enum GoalLimit: Codable, Hashable, Identifiable {
    case onlyAtHome
    case onlyBefore(minute: Int)
    case onlyAfter(minute: Int)
    case window(start: Int, end: Int)
    /// Calendar weekdays, 1 = Sunday.
    case days(Set<Int>)
    case notDuringWorkFocus

    static let weekdays: GoalLimit = .days([2, 3, 4, 5, 6])
    static let weekends: GoalLimit = .days([1, 7])
    static let presets: [GoalLimit] = [.onlyAtHome, .onlyBefore(minute: 9 * 60), .onlyAfter(minute: 19 * 60), .weekdays, .weekends, .notDuringWorkFocus]

    var id: String { label }

    var label: String {
        switch self {
        case .onlyAtHome: return "Only at home"
        case .onlyBefore(let m): return "Only before \(EditorFormat.clock(m))"
        case .onlyAfter(let m): return "Only after \(EditorFormat.clock(m))"
        case .window(let s, let e): return "Only \(EditorFormat.clock(s))–\(EditorFormat.clock(e))"
        case .days(let d):
            if d == [2, 3, 4, 5, 6] { return "Weekdays only" }
            if d == [1, 7] { return "Weekends only" }
            let names = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            let order = [2, 3, 4, 5, 6, 7, 1]
            return "Only " + order.filter(d.contains).map { names[$0] }.joined(separator: ", ")
        case .notDuringWorkFocus: return "Not during Work Focus"
        }
    }

    var isTime: Bool {
        switch self {
        case .onlyBefore, .onlyAfter, .window: true
        default: false
        }
    }

    var isDays: Bool { if case .days = self { true } else { false } }

    var dayset: Set<Int>? { if case .days(let d) = self { d } else { nil } }

    /// Nearest legacy time-of-day buckets, so v1 screens keep respecting the limit.
    var timesOfDay: Set<TimeOfDay>? {
        func overlapping(_ start: Int, _ end: Int) -> Set<TimeOfDay> {
            Set(TimeOfDay.allCases.filter { t in
                let (s, e) = MomentStore.window(for: t)
                return s < end && e > start
            })
        }
        switch self {
        case .onlyBefore(let m): return overlapping(0, m)
        case .onlyAfter(let m): return overlapping(m, 24 * 60)
        case .window(let s, let e): return overlapping(s, e)
        default: return nil
        }
    }
}

// MARK: - Formatting

enum EditorFormat {
    /// 45 → "45 min", 60 → "1h", 75 → "1h 15m".
    static func minutes(_ m: Int) -> String {
        m >= 60 ? "\(m / 60)h" + (m % 60 > 0 ? " \(m % 60)m" : "") : "\(m) min"
    }

    /// 30 → "30s", 90 → "1:30", 240 → "4m".
    static func seconds(_ s: Int) -> String {
        guard s >= 60 else { return "\(s)s" }
        return s % 60 > 0 ? String(format: "%d:%02d", s / 60, s % 60) : "\(s / 60)m"
    }

    static func clock(_ minuteOfDay: Int) -> String {
        String(format: "%02d:%02d", (minuteOfDay / 60) % 24, minuteOfDay % 60)
    }

    /// "10" → "10 reps"; "3 × 12" stays as written.
    static func reps(_ r: String) -> String {
        r.allSatisfy(\.isNumber) ? "\(r) reps" : r
    }

    /// README §17.9. `unitIsSeconds` fields read a bare number as minutes too.
    static func parseDuration(_ text: String, seconds unitIsSeconds: Bool) -> Int? {
        let t = text.lowercased().trimmingCharacters(in: .whitespaces)
        func match(_ pattern: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: pattern),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
            return (0..<m.numberOfRanges).map { i in
                Range(m.range(at: i), in: t).map { String(t[$0]) } ?? ""
            }
        }
        if let m = match(#"^(\d+)\s*h(?:ours?|rs?)?\s*(\d+)?\s*(?:m(?:in)?s?)?$"#) {
            let h = Int(m[1]) ?? 0, mins = Int(m[2]) ?? 0
            return unitIsSeconds ? h * 3600 + mins * 60 : h * 60 + mins
        }
        if let m = match(#"^(\d+):(\d{1,2})$"#) {
            return (Int(m[1]) ?? 0) * 60 + (Int(m[2]) ?? 0)
        }
        if let m = match(#"^(\d+)\s*s(?:ec(?:onds?)?)?$"#) {
            let s = Int(m[1]) ?? 0
            return unitIsSeconds ? s : max(1, Int((Double(s) / 60).rounded()))
        }
        if let m = match(#"^(\d+)\s*(?:m|min|mins|minutes?)?$"#) {
            let n = Int(m[1]) ?? 0
            return unitIsSeconds ? n * 60 : n
        }
        return nil
    }
}

// MARK: - Draft

struct GoalDraft: Equatable {
    var title = ""
    var theme: GlowTheme = .side
    var rhythm: EditorRhythm = .week
    var measure: WeekMeasure = .sessions
    var count = 3
    var stretch = 3
    var weeklyMinutes = 60
    /// Session length (timer).
    var minutes = 20
    /// Short version for drained days / late nights.
    var shortMinutes: Int?
    var perWeek = 5
    var perDay = 8
    var spacing = 120
    var timeMinute = 21 * 60
    var critical = false
    var session: EditorSessionType = .timer
    var items: [IntervalItem] = []
    var limits: [GoalLimit] = []
    /// Moments that include this goal directly.
    var directMoments: Set<UUID> = []
    /// Theme moments this goal opts out of (Moment rule 2).
    var excludedMoments: Set<UUID> = []
    /// Moments to create on save (from the describe-it parser).
    var pendingMoments: [Moment] = []
    var screenFree = false
    var nudges = true
    var health = false
    /// What Apple Health reads into this goal.
    var healthMetric: HealthKitMetric = .workoutTime
    /// Daily amount for a counted metric (steps, kcal).
    var metricTarget = 6000
    /// "Covers one missed day of {goal}".
    var linkedGoalID: UUID?
    /// README §18.7 — Focus / Ticking over / Resting (critical goals are Always on).
    var focusState: GoalFocus = .focus

    // MARK: Target

    var target: TargetKind {
        switch rhythm {
        case .week:
            return measure == .minutes ? .minutesPerWeek(weeklyMinutes) : .sessionsPerWeek(min: count, stretch: max(stretch, count))
        case .day: return .daily(minutes: minutes)
        case .mostDays: return .mostDays(perWeek: perWeek, minutes: minutes)
        case .count: return .countPerDay(perDay, spacingMinutes: spacing)
        case .fixed: return .fixedTime(minuteOfDay: timeMinute, critical: critical)
        case .whenever: return .opportunistic
        }
    }

    mutating func apply(_ target: TargetKind) {
        switch target {
        case .minutesPerWeek(let n):
            rhythm = .week; measure = .minutes; weeklyMinutes = n
        case .sessionsPerWeek(let lo, let hi):
            rhythm = .week; measure = .sessions; count = lo; stretch = max(hi, lo)
        case .daily(let m):
            rhythm = .day; if let m { minutes = m }
        case .mostDays(let p, let m):
            rhythm = .mostDays; perWeek = p; if let m { minutes = m }
        case .countPerDay(let n, let s):
            rhythm = .count; perDay = n; spacing = s
        case .fixedTime(let m, let c):
            rhythm = .fixed; timeMinute = m; critical = c
        case .opportunistic:
            rhythm = .whenever
        }
    }

    /// Switch rhythm, carrying values across and defaulting the rest (README §17.2).
    mutating func setRhythm(_ r: EditorRhythm) {
        guard r != rhythm else { return }
        switch r {
        case .week:
            measure = .sessions
            stretch = max(stretch, count)
        case .day, .mostDays, .whenever:
            break
        case .count:
            session = .tick
        case .fixed:
            if session != .intervals { session = .tick }
        }
        if r != .fixed { critical = false }
        rhythm = r
    }

    // MARK: Copy

    /// The "If you miss one" line — must match TargetEvaluator's rules (README §17.3).
    var missLine: (icon: String, text: AttributedString, critical: Bool) {
        func md(_ s: String) -> AttributedString {
            (try? AttributedString(markdown: s)) ?? AttributedString(s)
        }
        switch rhythm {
        case .week:
            if measure == .sessions && stretch > count {
                return ("arrow.up.right", md("Momentum pushes for **\(count)**. Sessions \(count + 1)–\(stretch) are offered as gentle extras — never catch-up."), false)
            }
            if measure == .sessions {
                return ("arrow.triangle.2.circlepath", md("Missed days don't stack — the weekly count is the truth. It moves up late in the week if you're behind."), false)
            }
            return ("arrow.triangle.2.circlepath", md("Minutes count wherever they land. Behind pace shows **Catch up**; no streaks."), false)
        case .day:
            let short = shortMinutes.map { " — with a **\($0)-min** version at night" } ?? ""
            return ("circle.lefthalf.filled", md("Skip a moment and it waits for the next one. Only counts as missed at the end of the day\(short)."), false)
        case .mostDays:
            return ("moon.fill", md("Missing a night is fine. Only behind when **\(perWeek)** is out of reach this week."), false)
        case .count:
            return ("circle.bottomrighthalf.pattern.checkered", md("One reminder at a time, about **\(EditorFormat.minutes(spacing))** after the last. Never all at once."), false)
        case .fixed:
            let time = EditorFormat.clock(timeMinute)
            if critical {
                return ("exclamationmark", md("Top of Today from 30 min before, an alert at **\(time)** and one follow-up. Doesn't use your nudge budget."), true)
            }
            return ("clock", md("Moves to the top of Today around **\(time)**. One quiet nudge if you allow it."), false)
        case .whenever:
            return ("infinity", md("Never missed, never in catch-up. It appears when its moment does and vanishes without guilt."), false)
        }
    }

    /// Footer: "≈ 3h 30m a week", "56 a week", "no target".
    var weeklyLoad: String {
        switch rhythm {
        case .week:
            if measure == .minutes { return "\(EditorFormat.minutes(weeklyMinutes)) a week" }
            let hi = stretch > count ? "–\(EditorFormat.minutes(stretch * perSessionMinutes))" : ""
            return "≈ \(EditorFormat.minutes(count * perSessionMinutes))\(hi) a week"
        case .day: return "≈ \(EditorFormat.minutes(7 * perSessionMinutes)) a week"
        case .mostDays: return "≈ \(EditorFormat.minutes(perWeek * perSessionMinutes)) a week"
        case .count: return "\(perDay * 7) a week"
        case .fixed: return "7 a week"
        case .whenever: return "no target"
        }
    }

    /// New goals start at zero (README §17.7).
    var newProgress: String {
        switch rhythm {
        case .week:
            if measure == .minutes { return "0 of \(weeklyMinutes) min this week" }
            return "0 of \(count)\(stretch > count ? "–\(stretch)" : "") this week"
        case .day: return "0 of 7 this week"
        case .mostDays: return "0 of \(perWeek) days this week"
        case .count: return "0 of \(perDay) today"
        case .fixed: return "Daily at \(EditorFormat.clock(timeMinute))"
        case .whenever: return "No target"
        }
    }

    /// A future condition, never a live status (README §17.7).
    func showsUp(firstMoment: Moment?, momentCount: Int) -> String {
        if let m = firstMoment {
            let more = momentCount > 1 ? " +\(momentCount - 1)" : ""
            let phrase = MomentPhrases.phrase(for: m)
            // "Shows up before work", not "Shows up when before work".
            let lead = ["before ", "after ", "between "].contains { phrase.hasPrefix($0) } ? "Shows up" : "Shows up when"
            return "\(lead) \(phrase)\(more)"
        }
        switch rhythm {
        case .fixed:
            return critical
                ? "Top of Today from \(EditorFormat.clock((timeMinute - 30 + 1440) % 1440))"
                : "Shows up around \(EditorFormat.clock(timeMinute))"
        case .count: return "Spaced through the day"
        default: return "Shows up when it fits"
        }
    }

    /// Minutes one session takes — the timer, the routine's length, or a token minute for a tick.
    var sessionMinutes: Int {
        switch session {
        case .timer: return minutes
        case .intervals:
            let steps = IntervalItem.expand(items)
            let timed = IntervalItem.totalSeconds(items)
            let counters = steps.filter { $0.reps != nil }.count * 45
            return max(1, Int((Double(timed + counters) / 60).rounded()))
        case .tick: return 1
        }
    }

    /// Minutes that count per session: the sentence's minutes for daily / most-days
    /// rhythms (they're shown there), otherwise what the session itself takes.
    var perSessionMinutes: Int {
        rhythm == .day || rhythm == .mostDays ? minutes : sessionMinutes
    }

    var sessionSummary: String { IntervalItem.summary(items) }

    /// Important set times sit outside focus (README §18.1).
    var isAlwaysOn: Bool { rhythm == .fixed && critical }

    /// What this goal asks of a week in focus (README §18.2).
    var weeklyAskMinutes: Int {
        switch rhythm {
        case .week: measure == .minutes ? weeklyMinutes : count * perSessionMinutes
        case .day: 7 * perSessionMinutes
        case .mostDays: perWeek * perSessionMinutes
        case .count, .fixed, .whenever: 0
        }
    }

    var isValid: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    // MARK: Measured (steps, calories)

    /// Tracked by a counted Health metric: a daily amount instead of a timed rhythm.
    var isMeasured: Bool { health && healthMetric.isCountBased }

    var metricUnit: String { healthMetric == .stepCount ? "steps" : "kcal" }

    /// Stepper increment and a sensible starting amount for a counted metric.
    static func metricStep(_ metric: HealthKitMetric) -> Int { metric == .stepCount ? 500 : 50 }
    static func defaultTarget(_ metric: HealthKitMetric) -> Int { metric == .stepCount ? 6000 : 400 }

    /// The default metric for a theme when Health is switched on.
    static func defaultMetric(for theme: GlowTheme) -> HealthKitMetric {
        theme == .meditate ? .mindfulMinutes : .workoutTime
    }
}

// MARK: - Moment phrases

enum MomentPhrases {
    private static let known: [String: String] = [
        "you just got home": "you get home",
        "before the house wakes": "before the house wakes",
        "wind down": "you wind down",
        "between meetings · wfh days": "between meetings on WFH days",
        "after the gym": "after the gym",
        "dry evening": "it's a dry evening",
        "evening at home": "you're home in the evening",
        "quiet evening": "it's a quiet evening",
        "saturday morning": "it's Saturday morning",
        "before work": "before work",
        "rainy evening at home": "it's a rainy evening at home",
        "sunny lunch break": "it's a sunny lunch break",
    ]

    static func phrase(for moment: Moment) -> String {
        if let p = moment.phrase, !p.isEmpty { return p }
        return known[moment.name.lowercased()] ?? "“\(moment.name)” lands"
    }
}

// MARK: - Describe it → draft (README §17.10)

enum GoalDescriptionParser {
    static let examples = [
        "Drink water 8 times a day", "Take my medication at 9pm", "Walk when the weather is good",
        "Nurosym 3 to 5 times a week", "Read most nights before bed", "Stretch every day — 6 stretches",
        "Physio after the gym", "Run with walk intervals", "Meditate between meetings",
    ]

    /// Parsed locally — no confidence tiers; the "If you miss one" line is the confirmation.
    static func parse(_ text: String, moments: [Moment], goals: [Goal]) -> GoalDraft {
        let t = text.lowercased()
        var d = GoalDraft()
        d.title = title(from: text)
        d.theme = GlowTheme.infer(tagTitle: nil, themeID: nil, goalTitle: text)
        // Scenario themes the shared keyword table doesn't know (README §16).
        if t.range(of: #"water|drink|hydrat"#, options: .regularExpression) != nil { d.theme = .chores }
        if t.range(of: #"medic|pill|vitamin|nurosym|dermadry|treatment"#, options: .regularExpression) != nil { d.theme = .side }
        if t.range(of: #"rehab|foot|feet|toe|heel"#, options: .regularExpression) != nil { d.theme = .move }

        func ints(_ pattern: String) -> [Int]? {
            guard let re = try? NSRegularExpression(pattern: pattern),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
            return (1..<m.numberOfRanges).map { i in Range(m.range(at: i), in: t).flatMap { Int(t[$0]) } ?? -1 }
        }
        func has(_ pattern: String) -> Bool { t.range(of: pattern, options: .regularExpression) != nil }

        if let m = ints(#"(\d+)\s*(?:min|mins|minutes)\b(?!\s*a week)"#) { d.minutes = max(1, m[0]) }

        // Rhythm — first match wins.
        if has(#"\d+\s*times a day|water|every \d+\s*h"#) {
            d.rhythm = .count
            if let n = ints(#"(\d+)\s*times a day"#) { d.perDay = min(max(n[0], 2), 16) }
            if let h = ints(#"every (\d+)\s*h"#) { d.spacing = min(max(h[0] * 60, 15), 480) }
            d.session = .tick
        } else if has(#"medic|pill|\bat \d"#) {
            d.rhythm = .fixed
            if let m = ints(#"at (\d{1,2})(?::(\d{2}))?\s*(am|pm)?"#) {
                var h = m[0]
                let mins = max(m[1], 0)
                if has(#"at \d{1,2}(:\d{2})?\s*pm"#), h < 12 { h += 12 }
                if has(#"at \d{1,2}(:\d{2})?\s*am"#), h == 12 { h = 0 }
                d.timeMinute = (h % 24) * 60 + mins
            }
            d.critical = has(#"medic|pill"#)
            d.session = .tick
        } else if has(#"weather|sunny|when it'?s (dry|nice|sunny)"#) {
            d.rhythm = .whenever
            d.minutes = has(#"\d+\s*min"#) ? d.minutes : 30
            attach(named: "Dry evening", to: &d, moments: moments) {
                Moment(name: "Dry evening", conditions: [.weather(.dry), .timeWindow(start: 17 * 60, end: 21 * 60, days: [])],
                       phrase: "it's a dry evening")
            }
        } else if let r = ints(#"(\d+)\s*(?:to|-|–)\s*(\d+)"#) {
            d.rhythm = .week; d.measure = .sessions
            d.count = min(max(r[0], 1), 14); d.stretch = min(max(r[1], d.count), 14)
            if !has(#"\d+\s*min"#) { d.minutes = 30 }
        } else if has(#"most (nights|days)"#) {
            d.rhythm = .mostDays; d.perWeek = 5
            if !has(#"\d+\s*min"#) { d.minutes = 15 }
        } else if has(#"every ?day|daily|between meetings|wfh"#) {
            d.rhythm = .day
            if !has(#"\d+\s*min"#) { d.minutes = 10 }
        } else if let w = ints(#"(\d+)\s*(?:min|mins|minutes) a week"#) {
            d.rhythm = .week; d.measure = .minutes; d.weeklyMinutes = w[0]
        } else if let n = ints(#"(\d+)\s*times a week"#) {
            d.rhythm = .week; d.measure = .sessions; d.count = min(max(n[0], 1), 14); d.stretch = d.count
        }

        // Session.
        if has(#"routine|stretches|interval|run ?/ ?walk|hiit|pomodoro|physio|sets|reps"#) {
            d.session = .intervals
            let template: String
            if has("stretch") { template = "Stretch 6 × 30s" }
            else if has("hiit") { template = "HIIT 40/20" }
            else if has("pomodoro") { template = "Pomodoro" }
            else if has(#"physio|sets|reps"#) { template = "Sets & reps" }
            else if has(#"foot|toe|heel"#) { template = "Foot rehab" }
            else { template = "Run / walk" }
            d.items = IntervalTemplates.items(named: template)
            // A daily routine's minutes are the routine's length.
            if d.rhythm == .day || d.rhythm == .mostDays { d.minutes = d.sessionMinutes }
        }

        // Moments and limits.
        if has(#"after (the )?gym"#), let gym = goals.first(where: { $0.title.lowercased().contains("gym") }) {
            attach(named: "After the gym", to: &d, moments: moments) {
                Moment(name: "After the gym", conditions: [.afterGoalCompleted(goalID: gym.id, withinMinutes: 180)],
                       phrase: "after the gym")
            }
        }
        if has(#"meeting|wfh"#) {
            attach(named: "Between meetings · WFH days", to: &d, moments: moments) {
                Moment(name: "Between meetings · WFH days", conditions: [.afterMeetingEnds(minGap: 15, windowMinutes: 30), .wfhDay],
                       phrase: "between meetings on WFH days")
            }
        }
        if has(#"before bed|at night|nights"#) {
            d.limits.append(.onlyAfter(minute: 19 * 60))
            d.screenFree = true
        }
        if has(#"at home"#) { d.limits.append(.onlyAtHome) }
        if has("weekend") { d.limits.append(.weekends) } else if has("weekday") { d.limits.append(.weekdays) }

        return d
    }

    private static func attach(named name: String, to d: inout GoalDraft, moments: [Moment], make: () -> Moment) {
        if let existing = moments.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            d.directMoments.insert(existing.id)
        } else {
            let m = make()
            d.pendingMoments.append(m)
            d.directMoments.insert(m.id)
        }
    }

    /// "Drink water 8 times a day" → "Drink water".
    static func title(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"\s+(\d|every\b|each\b|at\s|when\b|whenever\b|most\b|daily\b|after\b|before\b|between\b|with\b|on\s|for\s|—|–|-\s|,)"#
        var title = trimmed
        if let r = trimmed.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
            title = String(trimmed[..<r.lowerBound])
        }
        title = title.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        if title.isEmpty { title = trimmed }
        return title.prefix(1).uppercased() + title.dropFirst()
    }
}
