//
//  MomentOutlook.swift
//  MomentumKit — v2
//
//  When will a moment next happen? Today's "Later" list groups waiting goals by
//  the answer, so every condition type is projected forward:
//
//  - Predictable: time windows (and their days), weather (hourly forecast),
//    before bed (the wind-down bedtime), and today's calendar (free gaps,
//    right after a meeting, WFH day).
//  - Not predictable: place, Focus, mood, exercise rings, other goals. They
//    never block a time; they're carried along as "waits on" ("· at the gym").
//
//  The scan walks forward in 5-minute steps from now and returns the first
//  instant where no condition is known to be false.
//

import Foundation

// MARK: - Inputs

/// One forecast hour, already reduced to the moment vocabulary.
public struct MomentForecastHour: Sendable, Hashable {
    public var start: Date
    public var weather: Set<MomentWeather>
    public init(start: Date, weather: Set<MomentWeather>) {
        self.start = start
        self.weather = weather
    }
}

/// What the app knows about the coming days.
public struct MomentForecast: Sendable {
    /// Hourly forecast, any order.
    public var hours: [MomentForecastHour]
    /// Bedtime / wake-up in minutes since midnight, when wind-down knows them.
    public var bedtimeMinute: Int?
    public var wakeMinute: Int?
    /// Today's busy calendar intervals; nil without calendar access.
    public var busyToday: [DateInterval]?
    /// Today is a work-from-home day (only meaningful with calendar access).
    public var isWFHToday: Bool

    public init(hours: [MomentForecastHour] = [], bedtimeMinute: Int? = nil, wakeMinute: Int? = nil,
                busyToday: [DateInterval]? = nil, isWFHToday: Bool = false) {
        self.hours = hours.sorted { $0.start < $1.start }
        self.bedtimeMinute = bedtimeMinute
        self.wakeMinute = wakeMinute
        self.busyToday = busyToday
        self.isWFHToday = isWFHToday
    }

    /// The forecast covers up to here.
    var coverageEnd: Date? { hours.last.map { $0.start.addingTimeInterval(3600) } }

    func weather(at date: Date) -> Set<MomentWeather>? {
        hours.last { $0.start <= date && date < $0.start.addingTimeInterval(3600) }?.weather
    }

    /// Weather tags for a WeatherKit-style reading: "dry" is anything without
    /// rain, "sunny" needs daylight, warm is 22°+ (README §19.4 scene), cold ≤ 8°.
    public static func tags(isClear: Bool, isRain: Bool, isDaylight: Bool, celsius: Double?) -> Set<MomentWeather> {
        var tags: Set<MomentWeather> = []
        if isRain { tags.insert(.rain) } else { tags.insert(.dry) }
        if isClear && isDaylight && !isRain { tags.insert(.sun) }
        if let celsius {
            if celsius >= 22 { tags.insert(.warm) }
            if celsius <= 8 { tags.insert(.cold) }
        }
        return tags
    }
}

// MARK: - Output

public struct MomentOutlook: Sendable, Hashable {
    public enum When: Sendable, Hashable {
        /// Active right now.
        case now
        /// Expected at this time. `dayOnly`: the day is known, the hour isn't
        /// (weather beyond 48 h, or only unpredictable conditions remain).
        case at(Date, dayOnly: Bool)
        /// Nothing predicts it — it waits on `waitsOn`.
        case unknown
    }

    public var moment: Moment
    public var when: When
    /// Conditions nothing can predict that still have to hold then.
    public var waitsOn: [MomentCondition]
    /// The time came from the weather forecast ("Sunny from 14:00").
    public var weatherFromForecast: Set<MomentWeather>
    /// The weather it needs isn't anywhere in the forecast.
    public var notInForecast: Bool

    public var date: Date? {
        if case .at(let d, _) = when { return d }
        return nil
    }
}

// MARK: - Engine

public enum MomentOutlookEngine {
    enum Tri { case yes, no, unknown }

    /// How far ahead to look.
    public static let horizonDays = 8
    static let step = 5

    /// The next time `moment` happens, from `ctx.now`.
    public static func outlook(for moment: Moment, context ctx: MomentContext, forecast: MomentForecast,
                               calendar: Calendar = .current) -> MomentOutlook {
        var result = MomentOutlook(moment: moment, when: .unknown, waitsOn: [], weatherFromForecast: [], notInForecast: false)
        guard moment.isEnabled, !moment.conditions.isEmpty else { return result }
        if moment.isActive(in: ctx, calendar: calendar) {
            result.when = .now
            return result
        }

        let hasTimeWindow = moment.conditions.contains {
            if case .timeWindow = $0 { return true }
            if case .timeWindows = $0 { return true }
            return false
        }
        let today = calendar.startOfDay(for: ctx.now)
        let nowMinute = Int(ctx.now.timeIntervalSince(today) / 60)
        var weatherBlocked = false

        for dayOffset in 0..<horizonDays {
            guard let dayStart = calendar.date(byAdding: .day, value: dayOffset, to: today) else { continue }
            let weekday = calendar.component(.weekday, from: dayStart)
            let minutes = dayOffset == 0
                ? [nowMinute] + Array(stride(from: (nowMinute / step + 1) * step, to: 1440, by: step))
                : Array(stride(from: 0, to: 1440, by: step))
            var first = true
            for (index, minute) in minutes.enumerated() {
                let isNow = dayOffset == 0 && index == 0
                let t = isNow ? ctx.now : dayStart.addingTimeInterval(Double(minute * 60))
                // Asleep: no suggestions unless the moment names a time itself.
                if !isNow, !hasTimeWindow, isAsleep(minute: minute, forecast: forecast) { continue }
                defer { first = false }

                var unknowns: [MomentCondition] = []
                var weatherNo = false, otherNo = false
                var forecastWeather: Set<MomentWeather> = []
                for c in moment.conditions {
                    let (v, fromForecast) = project(c, at: t, minute: minute, weekday: weekday, dayOffset: dayOffset,
                                                    isNow: isNow, ctx: ctx, forecast: forecast, calendar: calendar)
                    switch v {
                    case .yes: forecastWeather.formUnion(fromForecast)
                    case .no: if c.isWeather { weatherNo = true } else { otherNo = true }
                    case .unknown: unknowns.append(c)
                    }
                }
                // "Would have fired, but the weather wasn't right."
                if weatherNo && !otherNo { weatherBlocked = true }
                if weatherNo || otherNo { continue }

                result.waitsOn = unknowns
                result.weatherFromForecast = forecastWeather
                if isNow {
                    // Everything predictable holds already; only the unknowns are missing.
                    result.when = .unknown
                } else if weatherBlocked, unknowns.contains(where: \.isWeather) {
                    // Past the forecast: the weather it needs never showed up in it.
                    result.notInForecast = true
                    result.when = .unknown
                } else {
                    let farWeather = !forecastWeather.isEmpty && t.timeIntervalSince(ctx.now) > 48 * 3600
                    let dayOnly = farWeather || (first && dayOffset > 0 && !hasTimeWindow && forecastWeather.isEmpty)
                    result.when = .at(t, dayOnly: dayOnly)
                }
                return result
            }
        }
        result.notInForecast = weatherBlocked
        return result
    }

    /// The soonest outlook among a goal's moments: active first, then the
    /// earliest time, then unpredictable ones (strongest first).
    public static func best(_ outlooks: [MomentOutlook], context ctx: MomentContext, calendar: Calendar = .current) -> MomentOutlook? {
        if let active = outlooks.first(where: { $0.when == .now }) { return active }
        let timed = outlooks.compactMap { o in o.date.map { (o, $0) } }
        if let soonest = timed.min(by: { a, b in a.1 != b.1 ? a.1 < b.1 : a.0.waitsOn.count < b.0.waitsOn.count }) {
            return soonest.0
        }
        return outlooks.max { $0.moment.strength(in: ctx, calendar: calendar) < $1.moment.strength(in: ctx, calendar: calendar) }
    }

    /// Weekdays (1 = Sunday) on which any of these moments can happen. nil when
    /// one of them can happen any day (or there are none).
    public static func promotedWeekdays(_ moments: [Moment]) -> Set<Int>? {
        let enabled = moments.filter { $0.isEnabled && !$0.conditions.isEmpty }
        guard !enabled.isEmpty else { return nil }
        var all: Set<Int> = []
        for m in enabled {
            var days = Set(1...7)
            for c in m.conditions {
                switch c {
                case .timeWindow(_, _, let d) where !d.isEmpty: days.formIntersection(d)
                case .timeWindows(_, let d) where !d.isEmpty: days.formIntersection(d)
                default: break
                }
            }
            if days.count == 7 { return nil }
            all.formUnion(days)
        }
        return all.count == 7 ? nil : all
    }

    /// A week clock that only counts the days a goal is promoted on: the share of
    /// those days that has passed, and how many are left after today.
    public static func clock(_ base: WeekClock, weekStart: Date, promoted days: Set<Int>, calendar: Calendar = .current) -> WeekClock {
        var total = 0.0, elapsed = 0.0, left = 0
        let today = calendar.startOfDay(for: base.now)
        for i in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: i, to: weekStart),
                  days.contains(calendar.component(.weekday, from: day)) else { continue }
            total += 1
            if day < today { elapsed += 1 }
            else if calendar.isDate(day, inSameDayAs: base.now) {
                elapsed += min(max(base.now.timeIntervalSince(day) / 86_400, 0), 1)
            } else { left += 1 }
        }
        guard total > 0 else { return base }
        return WeekClock(fractionElapsed: elapsed / total, daysLeftAfterToday: left, now: base.now, dayHasEnded: base.dayHasEnded)
    }

    // MARK: Projection

    static func isAsleep(minute: Int, forecast: MomentForecast) -> Bool {
        let bed = forecast.bedtimeMinute ?? 0, wake = forecast.wakeMinute ?? 6 * 60
        return bed > wake ? (minute >= bed || minute < wake) : (minute >= bed && minute < wake)
    }

    /// Whether `c` holds at `t`. The second value is the forecast weather that made it hold.
    static func project(_ c: MomentCondition, at t: Date, minute: Int, weekday: Int, dayOffset: Int, isNow: Bool,
                        ctx: MomentContext, forecast: MomentForecast, calendar: Calendar) -> (Tri, Set<MomentWeather>) {
        func tri(_ b: Bool) -> Tri { b ? .yes : .no }
        switch c {
        case .timeWindow(let start, let end, let days):
            if !days.isEmpty, !days.contains(weekday) { return (.no, []) }
            return (tri(MomentTimeWindow(start: start, end: end).contains(minute: minute)), [])
        case .timeWindows(let windows, let days):
            if !days.isEmpty, !days.contains(weekday) { return (.no, []) }
            return (tri(windows.contains { $0.contains(minute: minute) }), [])

        case .weather(let w): return weather([w], at: t, isNow: isNow, ctx: ctx, forecast: forecast)
        case .weathers(let ws): return weather(ws, at: t, isNow: isNow, ctx: ctx, forecast: forecast)

        case .beforeBedtime(let m):
            if isNow, let toBed = ctx.minutesToBedtime { return (tri(toBed >= 0 && toBed <= m), []) }
            guard let bed = forecast.bedtimeMinute else { return (.unknown, []) }
            var diff = bed - minute
            if diff < -12 * 60 { diff += 1440 }
            if diff > 12 * 60 { diff -= 1440 }
            return (tri(diff >= 0 && diff <= m), [])

        case .freeGap(let need):
            guard dayOffset == 0, let busy = forecast.busyToday else { return (.unknown, []) }
            return (tri(freeMinutes(at: t, busy: busy, calendar: calendar).map { $0 >= need } ?? false), [])
        case .afterMeetingEnds(let minGap, let window):
            guard dayOffset == 0, let busy = forecast.busyToday else { return (.unknown, []) }
            guard let free = freeMinutes(at: t, busy: busy, calendar: calendar), free >= minGap else { return (.no, []) }
            let ended = busy.map(\.end).filter { $0 <= t }.max()
            return (tri(ended.map { t.timeIntervalSince($0) <= Double(window * 60) } ?? false), [])
        case .wfhDay:
            guard dayOffset == 0, forecast.busyToday != nil else { return (.unknown, []) }
            return (tri(forecast.isWFHToday), [])

        case .place(let p): return (isNow && ctx.place != nil ? tri(ctx.place == p) : .unknown, [])
        case .places(let ps): return (isNow && ctx.place != nil ? tri(ps.contains(ctx.place!)) : .unknown, [])
        case .focus(let f): return (isNow && ctx.focus != nil ? tri(ctx.focus == f) : .unknown, [])
        case .focuses(let fs): return (isNow && ctx.focus != nil ? tri(fs.contains(ctx.focus!)) : .unknown, [])
        case .mood(let m): return (isNow && ctx.mood != nil ? tri(ctx.mood == m) : .unknown, [])
        case .moods(let ms): return (isNow && ctx.mood != nil ? tri(ms.contains(ctx.mood!)) : .unknown, [])
        case .ringsBelow(let m):
            // Exercise only goes up during a day: over the line now means over it all day.
            guard let ex = ctx.exerciseMinutesToday else { return (.unknown, []) }
            if dayOffset == 0 { return ex >= m ? (.no, []) : (isNow ? .yes : .unknown, []) }
            return (.unknown, [])

        case .afterGoalCompleted(let id, let within):
            guard dayOffset == 0 else { return (.unknown, []) }
            if let at = ctx.completedToday[id] {
                let minutes = t.timeIntervalSince(at) / 60
                return (tri(minutes >= 0 && minutes <= Double(within)), [])
            }
            return (.unknown, [])
        case .duringGoal(let id):
            return (isNow && ctx.runningGoalID == id ? .yes : .unknown, [])
        case .afterGoalProgress(_, _, _, let period):
            // Progress only grows within its period: reached now means reached until it resets.
            let reached = c.holds(in: ctx, calendar: calendar)
            if reached {
                let sameWeek = calendar.isDate(t, equalTo: ctx.now, toGranularity: .weekOfYear)
                if (period == .today && dayOffset == 0) || (period == .week && sameWeek) { return (.yes, []) }
            }
            return (.unknown, [])
        }
    }

    static func weather(_ wanted: Set<MomentWeather>, at t: Date, isNow: Bool, ctx: MomentContext,
                        forecast: MomentForecast) -> (Tri, Set<MomentWeather>) {
        if isNow || t.timeIntervalSince(ctx.now) < 30 * 60 {
            let current = ctx.weatherTags ?? ctx.weather.map { [$0] }
            if let current { return current.isDisjoint(with: wanted) ? (.no, []) : (.yes, []) }
        }
        guard let tags = forecast.weather(at: t) else { return (.unknown, []) }
        let hit = tags.intersection(wanted)
        return hit.isEmpty ? (.no, []) : (.yes, hit)
    }

    /// Minutes until the next busy block (or the end of the day); nil inside a busy block.
    static func freeMinutes(at t: Date, busy: [DateInterval], calendar: Calendar) -> Int? {
        if busy.contains(where: { $0.start <= t && t < $0.end }) { return nil }
        let endOfDay = calendar.startOfDay(for: t).addingTimeInterval(86_400)
        let next = busy.map(\.start).filter { $0 > t }.min() ?? endOfDay
        return Int(min(next, endOfDay).timeIntervalSince(t) / 60)
    }
}

extension MomentCondition {
    var isWeather: Bool {
        switch self {
        case .weather, .weathers: true
        default: false
        }
    }
}
