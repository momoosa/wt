//
//  TodayLater.swift
//  Momentum — v2 design
//
//  Today's "Later" list: every goal that isn't in the top three, grouped by when
//  it comes back — Also fits now → Later today → Tomorrow → a weekday / For the
//  weekend → Next week → condition groups nothing can time ("When you're at the
//  gym"). Groups of one fold into "More later" so the list never turns into a
//  wall of headers (a single leftover keeps its own heading). Times come from MomentOutlookEngine.
//

import Foundation
import MomentumKit

/// When one goal comes back, and why.
struct LaterSlot: Equatable {
    /// Fits right now; only waiting because the top three are full.
    var fitsNow = false
    var date: Date?
    /// The day is known, the hour isn't.
    var dayOnly = false
    /// Unpredictable conditions that still need to hold.
    var waitsOn: [MomentCondition] = []
    /// Weather the forecast promised for `date`.
    var forecastWeather: Set<MomentWeather> = []
    /// The weather it needs isn't in the forecast.
    var notInForecast = false
    /// A reason that replaces the generated one ("Next one around 14:30").
    var lead: String?
    /// The moment that brings it back.
    var momentName: String?

    static let fits = LaterSlot(fitsNow: true)

    init(fitsNow: Bool = false, date: Date? = nil, dayOnly: Bool = false, waitsOn: [MomentCondition] = [],
         forecastWeather: Set<MomentWeather> = [], notInForecast: Bool = false, lead: String? = nil, momentName: String? = nil) {
        self.fitsNow = fitsNow
        self.date = date
        self.dayOnly = dayOnly
        self.waitsOn = waitsOn
        self.forecastWeather = forecastWeather
        self.notInForecast = notInForecast
        self.lead = lead
        self.momentName = momentName
    }

    init(_ o: MomentOutlook) {
        self.init(fitsNow: o.when == .now, date: o.date, waitsOn: o.waitsOn, forecastWeather: o.weatherFromForecast,
                  notInForecast: o.notInForecast, momentName: o.moment.name)
        if case .at(_, let dayOnly) = o.when { self.dayOnly = dayOnly }
    }
}

struct LaterGroup: Identifiable, Equatable {
    var id: String
    var title: String
    var symbol: String
    var ids: [UUID]
}

enum TodayLater {

    // MARK: Grouping

    private enum Key: Hashable {
        case now, today, tomorrow, weekend, day(Date), nextWeek
        case condition(String)
        case other
    }

    /// `items` in ranking order. `goalTitle` names goals in "After …" groups.
    static func groups(_ items: [(id: UUID, slot: LaterSlot)], now: Date, calendar: Calendar = .current,
                       goalTitle: (UUID) -> String? = { _ in nil }) -> [LaterGroup] {
        var order: [Key] = []
        var members: [Key: [(UUID, LaterSlot)]] = [:]
        var titles: [Key: (String, String)] = [:]
        for (id, slot) in items {
            let (key, title, symbol) = key(for: slot, now: now, calendar: calendar, goalTitle: goalTitle)
            if members[key] == nil { order.append(key); titles[key] = (title, symbol) }
            members[key, default: []].append((id, slot))
        }

        // Now → conditions (getting home or the sun coming out can happen any minute)
        // → timed groups by their earliest time → anything else.
        func rank(_ k: Key) -> (Int, Date) {
            let soonest = members[k]?.compactMap(\.1.date).min() ?? .distantFuture
            switch k {
            case .now: return (0, .distantPast)
            case .condition: return (1, .distantFuture)
            case .today, .tomorrow, .weekend, .day, .nextWeek: return (2, soonest)
            case .other: return (3, .distantFuture)
            }
        }
        let sorted = order.enumerated().sorted { a, b in
            let ra = rank(a.element), rb = rank(b.element)
            if ra.0 != rb.0 { return ra.0 < rb.0 }
            if ra.1 != rb.1 { return ra.1 < rb.1 }
            return a.offset < b.offset
        }.map(\.element)

        func byTime(_ list: [(UUID, LaterSlot)]) -> [UUID] {
            list.enumerated().sorted { a, b in
                let da = a.element.1.date ?? .distantFuture, db = b.element.1.date ?? .distantFuture
                return da != db ? da < db : a.offset < b.offset
            }.map(\.element.0)
        }

        var result: [LaterGroup] = []
        var folded: [(UUID, LaterSlot)] = []
        for k in sorted {
            let list = members[k] ?? []
            // "Also fits now" stays its own group even with one goal: it fits now.
            if list.count < 2 && k != .now { folded.append(contentsOf: list); continue }
            let (title, symbol) = titles[k] ?? ("Later", "clock")
            result.append(LaterGroup(id: "\(k)", title: title, symbol: symbol, ids: byTime(list)))
        }
        if !folded.isEmpty {
            if folded.count == 1 {
                // One goal adds a heading either way, so it keeps its own ("Tomorrow").
                let (_, title, symbol) = key(for: folded[0].1, now: now, calendar: calendar, goalTitle: goalTitle)
                result.append(LaterGroup(id: "more", title: title, symbol: symbol, ids: [folded[0].0]))
            } else {
                // Alone it's simply "Later"; after other groups it's the rest.
                result.append(LaterGroup(id: "more", title: result.isEmpty ? "Later" : "More later",
                                         symbol: "ellipsis.circle", ids: byTime(folded)))
            }
        }
        return result
    }

    private static func key(for slot: LaterSlot, now: Date, calendar: Calendar,
                            goalTitle: (UUID) -> String?) -> (Key, String, String) {
        if slot.fitsNow { return (.now, "Also fits now", "sparkles") }
        if let date = slot.date {
            let today = calendar.startOfDay(for: now)
            let day = calendar.startOfDay(for: date)
            let offset = calendar.dateComponents([.day], from: today, to: day).day ?? 0
            let weekday = calendar.component(.weekday, from: date)
            switch offset {
            case ...0: return (.today, "Later today", "clock")
            case 1: return (.tomorrow, "Tomorrow", "sunrise")
            case 2...6 where weekday == 1 || weekday == 7: return (.weekend, "For the weekend", "sun.max")
            case 2...6: return (.day(day), "On \(date.formatted(.dateTime.weekday(.wide)))", "calendar")
            default: return (.nextWeek, "Next week", "calendar")
            }
        }
        if let first = slot.waitsOn.first {
            let key = conditionKey(first)
            return (.condition(key), whenTitle(first, goalTitle: goalTitle), first.symbol)
        }
        return (.other, "Whenever it fits", "clock")
    }

    /// Conditions of the same kind and values share a group.
    private static func conditionKey(_ c: MomentCondition) -> String {
        switch c {
        case .place(let p): "place:\(p.rawValue)"
        case .places(let ps): "place:" + ps.map(\.rawValue).sorted().joined(separator: ",")
        case .weather(let w): "weather:\(w.rawValue)"
        case .weathers(let ws): "weather:" + ws.map(\.rawValue).sorted().joined(separator: ",")
        case .focus(let f): "focus:\(f.rawValue)"
        case .focuses(let fs): "focus:" + fs.map(\.rawValue).sorted().joined(separator: ",")
        case .mood(let m): "mood:\(m.rawValue)"
        case .moods(let ms): "mood:" + ms.map(\.rawValue).sorted().joined(separator: ",")
        case .afterGoalCompleted(let id, _): "after:\(id)"
        case .afterGoalProgress(let id, _, _, _): "after:\(id)"
        case .duringGoal(let id): "during:\(id)"
        case .freeGap, .afterMeetingEnds: "calendar"
        case .wfhDay: "wfh"
        case .ringsBelow: "rings"
        case .beforeBedtime: "bed"
        case .timeWindow, .timeWindows: "time"
        }
    }

    // MARK: Words

    /// "you're at home or the gym", "it's sunny", "in Work Focus" — README §19.4 phrasing.
    static func phrase(_ c: MomentCondition, goalTitle: (UUID) -> String?) -> (text: String, isClause: Bool) {
        func places(_ ps: [MomentPlace]) -> String {
            "you're " + ps.enumerated().map { MomentWords.place($1, first: $0 == 0) }.joined(separator: " or ")
        }
        func title(_ id: UUID) -> String { goalTitle(id).map(MomentWords.lowerFirst) ?? "another goal" }
        switch c {
        case .place(let p): return (places([p]), true)
        case .places(let ps): return (places(MomentPlace.allCases.filter(ps.contains)), true)
        case .weather(let w): return ("it's " + MomentWords.weatherWord(w), true)
        case .weathers(let ws):
            return ("it's " + MomentWeather.allCases.filter(ws.contains).map(MomentWords.weatherWord).joined(separator: " or "), true)
        case .focus(let f): return ("in \(f.displayName) Focus", false)
        case .focuses(let fs):
            return ("in " + MomentFocus.allCases.filter(fs.contains).map(\.displayName).joined(separator: " or ") + " Focus", false)
        case .mood(let m): return ("you're " + MomentWords.moodWord(m), true)
        case .moods(let ms):
            return ("you're " + MomentMood.allCases.filter(ms.contains).map(MomentWords.moodWord).joined(separator: " or "), true)
        case .afterGoalCompleted(let id, _): return ("after \(title(id))", false)
        case .afterGoalProgress(let id, let amount, let unit, let period):
            let a = unit == .minutes ? "\(amount) min of \(title(id))" : "\(amount) × \(title(id))"
            return ("after \(a) \(period == .week ? "this week" : "today")", false)
        case .duringGoal(let id): return ("while doing \(title(id))", false)
        case .freeGap(let m): return ("you have \(m)+ min free", true)
        case .afterMeetingEnds: return ("right after a meeting", false)
        case .wfhDay: return ("on a work-from-home day", false)
        case .ringsBelow(let m): return ("you're under \(m) exercise min", true)
        case .beforeBedtime(let m): return ("\(m) min before bed", false)
        case .timeWindow, .timeWindows: return (c.label, false)
        }
    }

    /// Group title: "When you're at the gym", "In Work Focus", "After morning run".
    static func whenTitle(_ c: MomentCondition, goalTitle: (UUID) -> String?) -> String {
        let p = phrase(c, goalTitle: goalTitle)
        return p.isClause ? "When " + p.text : capitalized(p.text)
    }

    /// The row's reason: when it comes back, plus anything it still waits on.
    static func reason(_ slot: LaterSlot, now: Date, calendar: Calendar = .current,
                       goalTitle: (UUID) -> String? = { _ in nil }) -> String? {
        if let lead = slot.lead { return lead }
        if slot.fitsNow { return slot.momentName }
        if slot.notInForecast, let weather = slot.waitsOn.first(where: \.isWeatherCondition) {
            return notInForecast(weather)
        }
        let waits = slot.waitsOn.map { phrase($0, goalTitle: goalTitle) }
        if let date = slot.date {
            var text = when(date, dayOnly: slot.dayOnly, weather: slot.forecastWeather, now: now, calendar: calendar)
            if !waits.isEmpty {
                text += " · " + waits.map { $0.isClause ? "if \($0.text)" : $0.text }.joined(separator: ", ")
            }
            return text
        }
        guard !waits.isEmpty else { return slot.momentName }
        let first = waits[0]
        return ([first.isClause ? "When \(first.text)" : capitalized(first.text)] + waits.dropFirst().map(\.text))
            .joined(separator: " and ")
    }

    /// "Sunny from 14:00", "Tomorrow morning", "Saturday", "Saturday looks sunny".
    static func when(_ date: Date, dayOnly: Bool, weather: Set<MomentWeather>, now: Date, calendar: Calendar = .current) -> String {
        let offset = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        let dayName = offset <= 0 ? "Today" : offset == 1 ? "Tomorrow" : date.formatted(.dateTime.weekday(.wide))
        let adjective = MomentWeather.allCases.first(where: weather.contains).map(MomentWords.weatherAdjective)
        if dayOnly {
            guard let w = MomentWeather.allCases.first(where: weather.contains) else { return dayName }
            return "\(dayName) looks \(MomentWords.weatherWord(w))"
        }
        if offset <= 0 {
            let time = date.formatted(date: .omitted, time: .shortened)
            return adjective.map { "\($0) from \(time)" } ?? "From \(time)"
        }
        let part = daypart(date, calendar: calendar)
        let base = "\(dayName) \(part)"
        return adjective.map { "\(base), \($0.lowercased())" } ?? base
    }

    static func daypart(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        // README §19.4 dayparts.
        switch m {
        case 300..<690: return "morning"
        case 690..<840: return "lunchtime"
        case 840..<1050: return "afternoon"
        case 1050..<1260: return "evening"
        default: return "night"
        }
    }

    static func notInForecast(_ c: MomentCondition) -> String {
        let wanted: [MomentWeather] = switch c {
        case .weather(let w): [w]
        case .weathers(let ws): MomentWeather.allCases.filter(ws.contains)
        default: []
        }
        let words = wanted.map { w -> String in
            switch w {
            case .sun: "sun"
            case .dry: "dry spell"
            case .rain: "rain"
            case .cold: "cold spell"
            case .warm: "warm spell"
            }
        }
        return "No \(words.joined(separator: " or ")) in the forecast yet"
    }

    private static func capitalized(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
}

extension MomentCondition {
    var isWeatherCondition: Bool {
        switch self {
        case .weather, .weathers: true
        default: false
        }
    }
}
