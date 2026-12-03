//
//  MomentBuilderModel.swift
//  Momentum — v2 design
//
//  The moment builder's working model (README §19): one sticker per type,
//  multi-select "or" inside a sticker, "and" across stickers. Converts to and
//  from `Moment`, and writes the sentence, the auto name and the gut check.
//

import Foundation
import MomentumKit

// MARK: - Stickers

enum StickerType: String, CaseIterable, Identifiable {
    case place, time, weather, goal, calendar, mood, bedtime, focus
    var id: String { rawValue }

    var label: String {
        switch self {
        case .place: "Where"
        case .time: "Time of day"
        case .weather: "Weather"
        case .goal: "Another goal"
        case .calendar: "Calendar"
        case .mood: "How I feel"
        case .bedtime: "Before bed"
        case .focus: "Focus mode"
        }
    }

    var symbol: String {
        switch self {
        case .place: "house"
        case .time: "sun.max"
        case .weather: "cloud"
        case .goal: "link"
        case .calendar: "calendar"
        case .mood: "face.smiling"
        case .bedtime: "moon"
        case .focus: "scope"
        }
    }

    /// Stickers where several options mean "or" (README §19.8).
    var isMulti: Bool { [.place, .time, .weather, .mood, .focus].contains(self) }

    var orExample: String {
        switch self {
        case .time: "morning or evening"
        case .place: "home or the gym"
        case .weather: "sunny or dry"
        default: "either"
        }
    }
}

enum DayChoice: String, CaseIterable {
    case every, weekdays, weekends
    var days: Set<Int> {
        switch self {
        case .every: []
        case .weekdays: [2, 3, 4, 5, 6]
        case .weekends: [1, 7]
        }
    }
    var label: String {
        switch self {
        case .every: "Every day"
        case .weekdays: "Weekdays"
        case .weekends: "Weekends"
        }
    }
    static func from(_ days: Set<Int>) -> DayChoice { allCases.first { $0.days == days } ?? .every }
}

struct Daypart: Identifiable {
    let id: String
    let label: String
    let noun: String
    let start: Int
    let end: Int

    static let all = [
        Daypart(id: "morning", label: "Morning", noun: "mornings", start: 360, end: 660),
        Daypart(id: "midday", label: "Lunchtime", noun: "lunchtimes", start: 690, end: 840),
        Daypart(id: "afternoon", label: "Afternoon", noun: "afternoons", start: 840, end: 1050),
        Daypart(id: "evening", label: "Evening", noun: "evenings", start: 1050, end: 1290),
        Daypart(id: "night", label: "Night", noun: "nights", start: 1260, end: 1410),
    ]

    static func of(_ w: MomentTimeWindow) -> Daypart {
        let mid = (w.start + w.end) / 2
        return all.first { mid >= $0.start && mid < $0.end } ?? (mid < 360 ? all[4] : all[3])
    }

    func matches(_ w: MomentTimeWindow) -> Bool { w.start == start && w.end == end }

    /// "in the morning" · "at lunchtime" · "at night"
    var phrase: String {
        switch id {
        case "midday": "at lunchtime"
        case "night": "at night"
        default: "in the \(label.lowercased())"
        }
    }
}

enum GoalStickerMode: String { case during, after }
enum CalendarStickerMode: String { case gap, afterMeeting }

/// One sticker's settings. Multi-select values keep their tap order (first = primary).
struct BuilderCondition: Equatable, Identifiable {
    var type: StickerType
    var id: StickerType { type }

    var places: [MomentPlace] = [.home]
    var windows: [MomentTimeWindow] = [MomentTimeWindow(start: 360, end: 660)]
    var days: DayChoice = .every
    var weathers: [MomentWeather] = [.sun]
    var goalID: UUID?
    var goalMode: GoalStickerMode = .after
    var amount = 20
    var unit: MomentProgressUnit = .minutes
    var period: MomentProgressPeriod = .today
    var calendarMode: CalendarStickerMode = .gap
    var gapMinutes = 20
    var meetingMinGap = 0
    var moods: [MomentMood] = [.low]
    var bedtimeMinutes = 60
    var focuses: [MomentFocus] = [.work]

    init(type: StickerType, defaultGoal: UUID? = nil) {
        self.type = type
        self.goalID = defaultGoal
    }

    /// Toggle an option; the last one can't be removed (use Remove for the sticker).
    static func toggle<T: Equatable>(_ value: T, in list: inout [T]) {
        if let i = list.firstIndex(of: value) {
            if list.count > 1 { list.remove(at: i) }
        } else {
            list.append(value)
        }
    }

    mutating func toggleWindow(_ part: Daypart) {
        if let i = windows.firstIndex(where: part.matches) {
            if windows.count > 1 { windows.remove(at: i) }
        } else {
            windows.append(MomentTimeWindow(start: part.start, end: part.end))
        }
    }

    // MARK: To / from MomentCondition

    var condition: MomentCondition {
        switch type {
        case .place: places.count == 1 ? .place(places[0]) : .places(Set(places))
        case .time:
            windows.count == 1
                ? .timeWindow(start: windows[0].start, end: windows[0].end, days: days.days)
                : .timeWindows(windows, days: days.days)
        case .weather: weathers.count == 1 ? .weather(weathers[0]) : .weathers(Set(weathers))
        case .goal:
            goalMode == .during
                ? .duringGoal(goalID: goalID ?? UUID())
                : .afterGoalProgress(goalID: goalID ?? UUID(), amount: amount, unit: unit, period: period)
        case .calendar:
            calendarMode == .gap ? .freeGap(minMinutes: gapMinutes) : .afterMeetingEnds(minGap: meetingMinGap, windowMinutes: 10)
        case .mood: moods.count == 1 ? .mood(moods[0]) : .moods(Set(moods))
        case .bedtime: .beforeBedtime(minutes: bedtimeMinutes)
        case .focus: focuses.count == 1 ? .focus(focuses[0]) : .focuses(Set(focuses))
        }
    }

    /// nil for conditions the builder can't edit (they're kept as they are).
    static func from(_ c: MomentCondition) -> BuilderCondition? {
        switch c {
        case .place(let p): var b = BuilderCondition(type: .place); b.places = [p]; return b
        case .places(let ps): var b = BuilderCondition(type: .place); b.places = MomentPlace.allCases.filter(ps.contains); return b.places.isEmpty ? nil : b
        case .timeWindow(let s, let e, let d):
            var b = BuilderCondition(type: .time); b.windows = [MomentTimeWindow(start: s, end: e)]; b.days = .from(d); return b
        case .timeWindows(let ws, let d):
            var b = BuilderCondition(type: .time); b.windows = ws; b.days = .from(d); return ws.isEmpty ? nil : b
        case .weather(let w): var b = BuilderCondition(type: .weather); b.weathers = [w]; return b
        case .weathers(let ws): var b = BuilderCondition(type: .weather); b.weathers = MomentWeather.allCases.filter(ws.contains); return b.weathers.isEmpty ? nil : b
        case .duringGoal(let id): var b = BuilderCondition(type: .goal, defaultGoal: id); b.goalMode = .during; return b
        case .afterGoalProgress(let id, let amount, let unit, let period):
            var b = BuilderCondition(type: .goal, defaultGoal: id)
            b.goalMode = .after; b.amount = amount; b.unit = unit; b.period = period
            return b
        case .freeGap(let m): var b = BuilderCondition(type: .calendar); b.calendarMode = .gap; b.gapMinutes = m; return b
        case .afterMeetingEnds(let gap, _):
            var b = BuilderCondition(type: .calendar); b.calendarMode = .afterMeeting; b.meetingMinGap = gap; return b
        case .mood(let m): var b = BuilderCondition(type: .mood); b.moods = [m]; return b
        case .moods(let ms): var b = BuilderCondition(type: .mood); b.moods = MomentMood.allCases.filter(ms.contains); return b.moods.isEmpty ? nil : b
        case .beforeBedtime(let m): var b = BuilderCondition(type: .bedtime); b.bedtimeMinutes = m; return b
        case .focus(let f): var b = BuilderCondition(type: .focus); b.focuses = [f]; return b
        case .focuses(let fs): var b = BuilderCondition(type: .focus); b.focuses = MomentFocus.allCases.filter(fs.contains); return b.focuses.isEmpty ? nil : b
        case .wfhDay, .ringsBelow, .afterGoalCompleted:
            return nil
        }
    }
}

// MARK: - Words (README §19.4)

enum MomentWords {
    static func place(_ p: MomentPlace, first: Bool) -> String {
        let full = switch p {
        case .home: "at home"
        case .work: "at work"
        case .gym: "at the gym"
        case .out: "out and about"
        }
        return first ? full : full.replacingOccurrences(of: "at ", with: "", options: .anchored)
    }

    static func weatherWord(_ w: MomentWeather) -> String {
        switch w {
        case .sun: "sunny"
        case .dry: "dry"
        case .rain: "raining"
        case .cold: "cold"
        case .warm: "warm"
        }
    }

    static func weatherAdjective(_ w: MomentWeather) -> String {
        switch w {
        case .sun: "Sunny"
        case .dry: "Dry"
        case .rain: "Rainy"
        case .cold: "Chilly"
        case .warm: "Warm"
        }
    }

    static func moodWord(_ m: MomentMood) -> String {
        switch m {
        case .low: "drained"
        case .ok: "okay"
        case .high: "feeling great"
        }
    }

    /// "Morning run" → "morning run" (keeps acronyms).
    static func lowerFirst(_ s: String) -> String {
        guard let first = s.first else { return s }
        if s.count > 1, s[s.index(after: s.startIndex)].isUppercase { return s }
        return first.lowercased() + s.dropFirst()
    }

    /// The sentence phrase for a sticker; "or" splits the token into parts.
    static func phrase(_ c: BuilderCondition, goalTitle: (UUID?) -> String) -> String {
        switch c.type {
        case .place:
            return c.places.enumerated().map { place($1, first: $0 == 0) }.joined(separator: " or ")
        case .time:
            let exact = c.windows.allSatisfy { Daypart.of($0).matches($0) }
            let core = exact
                ? c.windows.map { Daypart.of($0).phrase }.joined(separator: " or ")
                : c.windows.map { "\(MomentCondition.hhmm($0.start))–\(MomentCondition.hhmm($0.end))" }.joined(separator: " or ")
            let days = c.days == .weekdays ? " on weekdays" : c.days == .weekends ? " at weekends" : ""
            return core + days
        case .weather:
            return "it's " + c.weathers.map(weatherWord).joined(separator: " or ")
        case .goal:
            let title = goalTitle(c.goalID)
            if c.goalMode == .during { return "while I'm doing \(lowerFirst(title))" }
            let amount = c.unit == .minutes ? "\(c.amount) min of \(title)" : "\(c.amount) × \(title)"
            return "after \(amount) \(c.period == .week ? "this week" : "today")"
        case .calendar:
            return c.calendarMode == .gap ? "I have \(c.gapMinutes)+ min free" : "right after a meeting"
        case .mood:
            return "I'm " + c.moods.map(moodWord).joined(separator: " or ")
        case .bedtime:
            return "\(c.bedtimeMinutes) min before bed"
        case .focus:
            return "in " + c.focuses.map(\.displayName).joined(separator: " or ") + " Focus"
        }
    }

    /// README §19.5 — lead with the most distinctive part, then up to two qualifiers.
    static func autoName(_ conds: [BuilderCondition], goalTitle: (UUID?) -> String) -> String {
        guard !conds.isEmpty else { return "A new moment" }
        func find(_ t: StickerType) -> BuilderCondition? { conds.first { $0.type == t } }
        let w = find(.weather), t = find(.time), p = find(.place), g = find(.goal),
            cal = find(.calendar), m = find(.mood), b = find(.bedtime), f = find(.focus)

        var nouns: [String] = []
        for window in t?.windows ?? [] where !nouns.contains(Daypart.of(window).noun) { nouns.append(Daypart.of(window).noun) }
        let noun = nouns.isEmpty ? nil : nouns.joined(separator: " & ")
        func goalPhrase(_ g: BuilderCondition, capital: Bool) -> String {
            let title = lowerFirst(goalTitle(g.goalID))
            let s = g.goalMode == .during ? "while doing \(title)" : "after \(title)"
            return capital ? s.prefix(1).uppercased() + s.dropFirst() : s
        }

        let lead: String
        if noun != nil || w != nil {
            let adj = w.map { $0.weathers.enumerated().map { $0 == 0 ? weatherAdjective($1) : weatherAdjective($1).lowercased() }.joined(separator: " or ") + " " } ?? ""
            lead = adj + (noun ?? "days")
        } else if let g {
            lead = goalPhrase(g, capital: true)
        } else if let cal {
            lead = cal.calendarMode == .gap ? "Free gaps" : "Between meetings"
        } else if b != nil {
            lead = "Before bed"
        } else if let m {
            lead = ["low": "Drained moments", "ok": "Okay moments", "high": "Good-mood moments"][m.moods[0].rawValue] ?? "Moments"
        } else if let f {
            lead = "\(f.focuses[0].displayName) Focus time"
        } else {
            lead = "Moments"
        }

        var quals: [String] = []
        if let p {
            quals.append(p.places.count > 1
                ? "at " + p.places.map { place($0, first: true).replacingOccurrences(of: "at the ", with: "").replacingOccurrences(of: "at ", with: "") }.joined(separator: " or ")
                : place(p.places[0], first: true))
        }
        if let g, noun != nil || w != nil { quals.append(goalPhrase(g, capital: false)) }
        if let cal, !lead.hasPrefix("Free"), !lead.hasPrefix("Between") {
            quals.append(cal.calendarMode == .gap ? "with time to spare" : "between meetings")
        }
        if b != nil, lead != "Before bed" { quals.append("before bed") }
        if let m, !lead.contains("moments") {
            let q = ["low": "when drained", "ok": "", "high": "when buzzing"][m.moods[0].rawValue] ?? ""
            if !q.isEmpty { quals.append(q) }
        }
        let name = ([lead] + quals.prefix(2)).joined(separator: " ")
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}

// MARK: - Gut check (README §19.6)

struct MomentFrequency: Equatable {
    var timesLastWeek: Int
    var next: String?

    enum Tone { case rare, normal, often }
    var tone: Tone { timesLastWeek < 1 ? .rare : timesLastWeek > 10 ? .often : .normal }

    var text: String {
        switch tone {
        case .rare: return "Rare — less than once a week. Try fewer stickers."
        case .often: return "Very often — about \(timesLastWeek)× last week. Add a sticker to narrow it."
        case .normal: return "About \(timesLastWeek)× last week" + (next.map { " · next likely \($0)" } ?? "")
        }
    }

    /// Replays the last 7 days where Momentum has the signal (days of the week,
    /// goal sessions, moods); place, weather, calendar and Focus use typical rates
    /// until their history is recorded.
    @MainActor
    static func estimate(_ conds: [BuilderCondition], goals: [Goal], moods: [MoodStore.Entry], now: Date = .now) -> MomentFrequency? {
        guard !conds.isEmpty else { return nil }
        let calendar = Calendar.current
        let lastWeek = (1...7).compactMap { calendar.date(byAdding: .day, value: -$0, to: calendar.startOfDay(for: now)) }

        var f = 14.0  // ~two chances a day
        for c in conds {
            switch c.type {
            case .place:
                let rate: [MomentPlace: Double] = [.home: 0.65, .work: 0.4, .gym: 0.15, .out: 0.35]
                f *= min(1, c.places.reduce(0) { $0 + (rate[$1] ?? 0.3) })
            case .time:
                let span = Double(c.windows.reduce(0) { $0 + max($1.end - $1.start, 0) })
                let days = c.days.days.isEmpty ? 7 : lastWeek.filter { c.days.days.contains(calendar.component(.weekday, from: $0)) }.count
                f *= min(1, span / 960 * 1.7) * Double(days) / 7
            case .weather:
                let rate: [MomentWeather: Double] = [.sun: 0.4, .dry: 0.7, .rain: 0.3, .cold: 0.35, .warm: 0.4]
                f *= min(1, c.weathers.reduce(0) { $0 + (rate[$1] ?? 0.3) })
            case .goal:
                // Days last week on which that goal had a session.
                let goal = goals.first { $0.id == c.goalID }
                let active = Set((goal?.goalSessions ?? []).compactMap { s -> Date? in
                    guard let day = s.day?.startDate, s.elapsedTime >= 60 || s.markedComplete else { return nil }
                    return calendar.startOfDay(for: day)
                })
                let days = lastWeek.filter(active.contains).count
                f *= c.goalMode == .during ? Double(days) / 7 * 0.6 : Double(days) / 7 * (c.period == .week ? 0.9 : 0.7)
            case .calendar:
                f *= c.calendarMode == .gap ? max(0.2, 0.85 - Double(c.gapMinutes) / 100) : 0.5
            case .mood:
                let recent = moods.filter { $0.at >= (lastWeek.last ?? now) }
                if recent.isEmpty {
                    f *= min(1, 0.3 * Double(c.moods.count))
                } else {
                    let bands = Set(c.moods)
                    let days = Set(recent.filter { bands.contains($0.mood.band) }.map { calendar.startOfDay(for: $0.at) }).count
                    f *= Double(days) / 7
                }
            case .bedtime:
                f *= 0.9
            case .focus:
                f *= min(1, 0.5 * Double(c.focuses.count))
            }
        }
        return MomentFrequency(timesLastWeek: Int(f.rounded()), next: nextLikely(conds, now: now))
    }

    /// Next time the time-of-day / day sticker opens up, e.g. "Sat ~08:40".
    private static func nextLikely(_ conds: [BuilderCondition], now: Date) -> String? {
        let calendar = Calendar.current
        let start: Int
        var days: Set<Int> = []
        if let t = conds.first(where: { $0.type == .time }) {
            start = (t.windows.map(\.start).min() ?? 360) + 40
            days = t.days.days
        } else if let b = conds.first(where: { $0.type == .bedtime }) {
            start = 23 * 60 - b.bedtimeMinutes + 10
        } else {
            return nil
        }
        let nowMinute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        for offset in 0..<8 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { continue }
            if !days.isEmpty && !days.contains(calendar.component(.weekday, from: day)) { continue }
            if offset == 0 && start <= nowMinute { continue }
            let label = offset == 0 ? "today" : offset == 1 ? "tomorrow" : day.formatted(.dateTime.weekday(.abbreviated))
            return "\(label) ~\(MomentCondition.hhmm(start))"
        }
        return nil
    }
}

// MARK: - Draft

/// What the builder edits. Conditions it can't draw are carried through untouched.
struct MomentBuilderDraft: Equatable {
    var id: UUID
    var stickers: [BuilderCondition] = []
    var preserved: [MomentCondition] = []
    var customName: String?
    var includedGoals: Set<UUID> = []
    var includedThemes: Set<MomentTheme> = []
    var excludedGoals: Set<UUID> = []
    var isEnabled = true
    var locksDistractions = false
    var maxNudgesPerDay = 2
    var phrase: String?

    init(moment: Moment) {
        id = moment.id
        for c in moment.conditions {
            if let b = BuilderCondition.from(c), !stickers.contains(where: { $0.type == b.type }) {
                stickers.append(b)
            } else {
                preserved.append(c)
            }
        }
        customName = moment.name.isEmpty ? nil : moment.name
        includedGoals = moment.includedGoals
        includedThemes = moment.includedThemes
        excludedGoals = moment.excludedGoals
        isEnabled = moment.isEnabled
        locksDistractions = moment.locksDistractions
        maxNudgesPerDay = moment.maxNudgesPerDay
        phrase = moment.phrase
    }

    func moment(name: String) -> Moment {
        Moment(id: id, name: name, isEnabled: isEnabled,
               conditions: stickers.map(\.condition) + preserved,
               includedThemes: includedThemes, includedGoals: includedGoals, excludedGoals: excludedGoals,
               locksDistractions: locksDistractions, maxNudgesPerDay: maxNudgesPerDay, phrase: phrase)
    }

    var hasConditions: Bool { !stickers.isEmpty || !preserved.isEmpty }
}
