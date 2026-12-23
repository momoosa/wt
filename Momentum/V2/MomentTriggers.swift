//
//  MomentTriggers.swift
//  Momentum — v2 design
//
//  Moment detail handoff (23 Dec 2026) §2–§5: one tile per trigger with its live
//  state and words, and the hole-free bento layout. The yes / no / unknown answer
//  comes from MomentumKit's `MomentCondition.state(in:)`, the same evaluator the
//  ranking engine uses, so this screen can't explain the wrong thing.
//

import Foundation
import MomentumKit
import CoreLocation
import OSLog

/// One tile: a builder sticker (place, time, …) or a condition the builder can't
/// edit (work-from-home day, rings, after a goal), kept as a small tile.
struct TriggerTile: Identifiable, Equatable {
    enum Role: Equatable { case place, time, small }

    let id: String
    let role: Role
    /// nil for conditions the builder can't edit.
    let sticker: StickerType?
    let condition: MomentCondition
    let symbol: String
    /// The condition in words: "30+ min free".
    let title: String
    /// The live fact: "35 min now". Never just "not met".
    let detail: String
    let state: MomentConditionState
    /// Fits after "Not showing because": "Personal Focus is off".
    let reason: String
}

/// What the tiles need besides the moment context.
struct TriggerFacts {
    var places: [MomentPlace: SavedPlace] = [:]
    var locationAllowed = true
    var bedtimeMinute: Int?
    var weatherTags: Set<MomentWeather>?
    var goalTitle: (UUID?) -> String = { _ in "another goal" }

    @MainActor static var live: TriggerFacts {
        let places = PlaceStore.shared
        let wind = WindDownManager.shared
        return TriggerFacts(
            places: places.places,
            locationAllowed: [CLAuthorizationStatus.authorizedAlways, .authorizedWhenInUse].contains(PlaceMonitor.shared.authorization),
            bedtimeMinute: wind.settings.enabled ? wind.bedtimeMinute : nil,
            weatherTags: WeatherManager.shared.currentMomentTags
        )
    }
}

enum TriggerTiles {
    private static let log = Logger(subsystem: "com.moosa.momentum", category: "MomentDetail")

    /// Tiles in the user's order (place and time get their own slots in the layout,
    /// never reordered by state, so tiles don't jump when a state changes).
    static func tiles(for draft: MomentBuilderDraft, context: MomentContext, facts: TriggerFacts,
                      calendar: Calendar = .current) -> [TriggerTile] {
        var result: [TriggerTile] = draft.stickers.map { sticker in
            let c = sticker.condition
            let state = c.state(in: context, calendar: calendar)
            return tile(id: sticker.type.rawValue, sticker: sticker, condition: c, state: state,
                        context: context, facts: facts, calendar: calendar)
        }
        for (i, c) in draft.preserved.enumerated() {
            let state = c.state(in: context, calendar: calendar)
            result.append(plainTile(id: "kept-\(i)", condition: c, state: state, context: context))
        }
        return result
    }

    /// Logged on every evaluation — the quickest way to find a moment that never appears (§7).
    static func log(_ tiles: [TriggerTile], momentID: UUID) {
        for t in tiles {
            log.debug("moment \(momentID.uuidString, privacy: .public) trigger \(t.id, privacy: .public) \(t.state.rawValue, privacy: .public) \(t.detail, privacy: .public)")
        }
    }

    // MARK: Words per trigger

    private static func tile(id: String, sticker: BuilderCondition, condition c: MomentCondition,
                             state: MomentConditionState, context ctx: MomentContext,
                             facts: TriggerFacts, calendar: Calendar) -> TriggerTile {
        func make(role: TriggerTile.Role = .small, _ symbol: String, _ title: String, _ detail: String, _ reason: String) -> TriggerTile {
            TriggerTile(id: id, role: role, sticker: sticker.type, condition: c, symbol: symbol,
                        title: title, detail: detail, state: state, reason: reason)
        }

        switch sticker.type {
        case .place:
            let names = sticker.places.map(placeName)
            let title = names.joined(separator: " or ")
            let unsaved = sticker.places.filter { $0 != .out && facts.places[$0] == nil }
            switch state {
            case .yes:
                let here = ctx.place.map(placeName) ?? title
                return make(role: .place, "house.fill", title, names.count > 1 ? "At \(here) now" : "You are here", "")
            case .no:
                return make(role: .place, "house.fill", title, "Not here now", "you're not \(placePhrase(sticker.places))")
            case .unknown:
                let detail = !unsaved.isEmpty && unsaved.count == sticker.places.count
                    ? "Place not set" : (facts.locationAllowed ? "No recent location" : "Location is off")
                return make(role: .place, "house.fill", title, detail, "your location can't be checked")
            }

        case .time:
            let title = sticker.windows.map { "\(MomentCondition.hhmm($0.start))–\(MomentCondition.hhmm($0.end))" }
                .joined(separator: " · ")
            let minute = minuteOfDay(ctx.now, calendar)
            switch state {
            case .yes:
                let end = sticker.windows.first { window(contains: $0, minute) }?.end ?? sticker.windows[0].end
                return make(role: .time, "clock", title, "Until \(MomentCondition.hhmm(end))", "")
            default:
                let weekday = calendar.component(.weekday, from: ctx.now)
                let dayOK = sticker.days.days.isEmpty || sticker.days.days.contains(weekday)
                if !dayOK { return make(role: .time, "clock", title, "Not today", "today isn't one of its days") }
                let next = sticker.windows.map(\.start).filter { $0 > minute }.min()
                let detail = next.map { "Starts \(MomentCondition.hhmm($0))" } ?? "Done for today"
                return make(role: .time, "clock", title, detail, "it's outside \(title)")
            }

        case .calendar:
            switch c {
            case .afterMeetingEnds:
                let detail: String = switch state {
                case .yes: "A meeting just ended"
                case .no: "No meeting just ended"
                case .unknown: "No calendar access"
                }
                return make("calendar", "After a meeting", detail,
                            state == .unknown ? "your calendar can't be read" : "no meeting has just ended")
            default:
                let need = sticker.gapMinutes
                guard let free = ctx.freeMinutesNow else {
                    return make("calendar", "\(need)+ min free", "No calendar access", "your calendar can't be read")
                }
                let detail = free >= 600 ? "Free all day" : (free == 0 ? "No free time now" : "\(free) min now")
                return make("calendar", "\(need)+ min free", detail,
                            free == 0 ? "you have no free time now" : "you only have \(free) min free")
            }

        case .focus:
            let names = sticker.focuses.map(\.displayName)
            let title = names.joined(separator: " or ") + " Focus"
            switch state {
            case .yes: return make("moon", title, "On now", "")
            case .no: return make("moon", title, "Off now", "\(title) is off")
            case .unknown: return make("moon", title, "Filter not added", "Momentum can't see \(title) yet")
            }

        case .bedtime:
            let lead = sticker.bedtimeMinutes
            let title = lead % 60 == 0 ? "\(lead / 60) hr before bed" : "\(lead) min before bed"
            guard let bed = facts.bedtimeMinute else {
                return make("bed.double", title, "No bedtime set", "no bedtime is set")
            }
            let from = MomentCondition.hhmm((bed - lead + 1440) % 1440)
            return state == .yes
                ? make("bed.double", title, "Since \(from)", "")
                : make("bed.double", title, "From \(from)", "it's not \(from) yet")

        case .weather:
            let words = sticker.weathers.map(MomentWords.weatherAdjective)
            let title = words.joined(separator: " or ")
            let now = (facts.weatherTags ?? []).sorted { $0.rawValue < $1.rawValue }
                .map(MomentWords.weatherAdjective)
            switch state {
            case .yes: return make("cloud.sun", title, "\(now.first { words.contains($0) } ?? words[0]) now", "")
            case .no:
                return make("cloud.sun", title, now.isEmpty ? "Not now" : "\(now.prefix(2).joined(separator: ", ")) now",
                            "it isn't \(sticker.weathers.map(MomentWords.weatherWord).joined(separator: " or "))")
            case .unknown: return make("cloud.sun", title, "No recent weather", "the weather can't be checked")
            }

        case .mood:
            let title = "Feeling " + sticker.moods.map(MomentWords.moodWord).joined(separator: " or ")
            switch state {
            case .yes: return make("face.smiling", title, "Set today", "")
            case .no:
                let said = ctx.mood.map(MomentWords.moodWord) ?? "something else"
                return make("face.smiling", title, "You said \(said)", "you said you're \(said)")
            case .unknown: return make("face.smiling", title, "Not set today", "you haven't said how you feel today")
            }

        case .goal:
            let name = facts.goalTitle(sticker.goalID)
            if sticker.goalMode == .during {
                return make("link", "While doing \(name)", state == .yes ? "Running now" : "Not running",
                            "\(name) isn't running")
            }
            let unitWord = sticker.unit == .minutes ? "min" : "×"
            let period = sticker.period == .today ? "today" : "this week"
            let title = "After \(sticker.amount)\(sticker.unit == .minutes ? " min" : "×") of \(name)"
            let p = sticker.goalID.flatMap { ctx.goalProgress[$0] }
            let done = switch (sticker.unit, sticker.period) {
            case (.minutes, .today): p?.minutesToday ?? 0
            case (.minutes, .week): p?.minutesWeek ?? 0
            case (.sessions, .today): p?.sessionsToday ?? 0
            case (.sessions, .week): p?.sessionsWeek ?? 0
            }
            let detail = sticker.unit == .minutes ? "\(done) \(unitWord) \(period)" : "\(done)× \(period)"
            return make("link", title, detail, "\(name) has \(done) of \(sticker.amount) \(sticker.unit == .minutes ? "min" : "times") \(period)")
        }
    }

    /// Conditions the builder can't edit: the label and a plain status.
    private static func plainTile(id: String, condition c: MomentCondition, state: MomentConditionState,
                                  context ctx: MomentContext) -> TriggerTile {
        let detail: String
        let reason: String
        switch c {
        case .wfhDay:
            detail = state == .yes ? "No office events" : (state == .no ? "Office day" : "No calendar access")
            reason = state == .unknown ? "your calendar can't be read" : "today looks like an office day"
        case .ringsBelow(let m):
            detail = state == .unknown ? "No Health data" : "\(ctx.exerciseMinutesToday ?? 0) min today"
            reason = state == .unknown ? "exercise minutes can't be read" : "you've done \(m)+ exercise minutes"
        default:
            detail = switch state { case .yes: "Holds now"; case .no: "Not now"; case .unknown: "Can't check" }
            reason = "\(c.label.lowercased()) doesn't hold"
        }
        return TriggerTile(id: id, role: .small, sticker: nil, condition: c, symbol: c.symbol,
                           title: c.label, detail: detail, state: state, reason: reason)
    }

    // MARK: Helpers

    static func placeName(_ p: MomentPlace) -> String { p == .out ? "Out and about" : p.displayName }

    private static func placePhrase(_ ps: [MomentPlace]) -> String {
        ps.map { MomentWords.place($0, first: true) }.joined(separator: " or ")
    }

    static func minuteOfDay(_ date: Date, _ calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private static func window(contains w: MomentTimeWindow, _ minute: Int) -> Bool {
        w.start <= w.end ? (minute >= w.start && minute < w.end) : (minute >= w.start || minute < w.end)
    }
}

// MARK: - Overall result (§3)

struct MomentHeadline: Equatable {
    enum Tone { case on, waiting, none, off }
    let pill: String
    let sentence: String
    let tone: Tone

    /// `showingFirst`: another moment that's on and comes first, so it's the one Today shows.
    static func make(tiles: [TriggerTile], isEnabled: Bool, showingFirst: String? = nil) -> MomentHeadline {
        guard isEnabled else {
            return MomentHeadline(pill: "Off", sentence: "This moment is turned off, so it never shows up.", tone: .off)
        }
        switch MomentResult(tiles.map(\.state)) {
        case .noTriggers:
            return MomentHeadline(pill: "No triggers", sentence: "Add a trigger to say when this shows up.", tone: .none)
        case .onNow:
            let sentence = showingFirst.map { "Every trigger holds, but “\($0)” is on too and comes first in Today." }
                ?? "Every trigger holds, so these goals can show up now."
            return MomentHeadline(pill: "On now", sentence: sentence, tone: .on)
        case .waiting(let indexes):
            let reasons = indexes.map { tiles[$0].reason }
            let shown = reasons.prefix(2).joined(separator: " and ")
            let extra = reasons.count - 2
            return MomentHeadline(pill: "Waiting on \(reasons.count)",
                                  sentence: "Not showing because \(shown)" + (extra > 0 ? ", and \(extra) more." : "."),
                                  tone: .waiting)
        }
    }
}

// MARK: - Layout (§4)

struct BentoSlot: Equatable {
    let index: Int
    let column: Int
    let row: Int
    let columns: Int
    let rows: Int
}

/// 6 columns. Place 2 rows high, time 1 row, small tiles fill the rest with no holes.
enum BentoPlanner {
    static func slots(for roles: [TriggerTile.Role]) -> [BentoSlot] {
        var slots: [BentoSlot] = []
        var rest = roles.indices.filter { roles[$0] == .small }
        var row = 0

        func put(_ index: Int, at column: Int, _ columns: Int, _ rows: Int = 1, down: Int = 0) {
            slots.append(BentoSlot(index: index, column: column, row: row + down, columns: columns, rows: rows))
        }

        if let place = roles.firstIndex(of: .place) {
            let beside = Array(rest.prefix(2))
            rest.removeFirst(beside.count)
            put(place, at: 0, beside.isEmpty ? 6 : 4, 2)
            if beside.count == 1 {
                put(beside[0], at: 4, 2, 2)
            } else {
                for (i, index) in beside.enumerated() { put(index, at: 4, 2, down: i) }
            }
            row += 2
        }

        if let time = roles.firstIndex(of: .time) {
            let paired = rest.count == 1 || rest.count >= 4
            put(time, at: 0, paired ? 4 : 6)
            if paired { put(rest.removeFirst(), at: 4, 2) }
            row += 1
        }

        while !rest.isEmpty {
            let perRow = (rest.count == 2 || rest.count == 4) ? 2 : min(3, rest.count)
            let width = 6 / perRow
            for (i, index) in rest.prefix(perRow).enumerated() { put(index, at: i * width, width) }
            rest.removeFirst(perRow)
            row += 1
        }
        return slots
    }
}
