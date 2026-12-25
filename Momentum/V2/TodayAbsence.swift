//
//  TodayAbsence.swift
//  Momentum — v2 design
//
//  Why a goal isn't on Today right now, in words, for its screen. Mirrors the checks
//  TodaySnapshot and V2Ranking.isVisible make, in the same order.
//

import Foundation
import MomentumKit

enum TodayAbsence {
    struct Inputs {
        var isOnTodayList = true
        var focusFilterActive = false
        var state: GoalFocus = .focus
        var isSkipped = false
        var isDone = false
        var limits: [GoalLimit] = []
        var minute = 0
        /// 1 = Sunday.
        var weekday = 1
        var place: MomentPlace?
        var focus: MomentFocus?
        /// Names of the enabled moments it waits for, when only those bring it up.
        var waitsFor: [String] = []
        var setAsideUntil: Date?
        /// Brought onto Today for the rest of the day with "Show today anyway".
        var shownAnyway = false
    }

    struct Absence: Equatable {
        var text: String
        /// A limit or a moment keeps it off: "Show today anyway" can bring it back.
        var canShowAnyway = false
    }

    /// nil when it's on Today's list (at the top or under Later).
    static func reason(_ i: Inputs) -> String? { absence(i)?.text }

    static func absence(_ i: Inputs) -> Absence? {
        if !i.isOnTodayList {
            return Absence(text: i.focusFilterActive ? "Hidden by the Focus that's on" : "Not planned for today")
        }
        if i.state == .resting { return Absence(text: "Resting, so it stays off Today until you bring it back") }
        if i.isSkipped { return nil }
        if i.isDone { return Absence(text: "Done for today, so it's in Today's done list") }
        if !i.shownAnyway {
            for limit in i.limits {
                let text: String?
                switch limit {
                case .onlyBefore(let m) where i.minute >= m:
                    text = "Only shows before \(EditorFormat.clock(m))"
                case .onlyAfter(let m) where i.minute < m:
                    text = "Shows from \(EditorFormat.clock(m))"
                case .window(let s, let e) where i.minute < s || i.minute >= e:
                    text = "Only shows \(EditorFormat.clock(s))–\(EditorFormat.clock(e))"
                case .days(let d) where !d.contains(i.weekday):
                    text = "\(limit.label), so not today"
                case .onlyAtHome where i.place != nil && i.place != .home:
                    text = "Waiting for Home: you're away"
                case .notDuringWorkFocus where i.focus == .work:
                    text = "Hidden while Work Focus is on"
                default:
                    text = nil
                }
                if let text { return Absence(text: text, canShowAnyway: true) }
            }
            if !i.waitsFor.isEmpty {
                let names = ListFormatter.localizedString(byJoining: i.waitsFor)
                let tail = i.waitsFor.count == 1 ? "it isn't on right now" : "none is on right now"
                return Absence(text: "Waiting for \(names): \(tail)", canShowAnyway: true)
            }
        }
        if let until = i.setAsideUntil {
            return Absence(text: "Set aside until \(until.formatted(date: .omitted, time: .shortened))")
        }
        return nil
    }

    /// Reads the goal and the stores Today uses.
    @MainActor
    static func reason(goal: Goal, session: GoalSession, isOnTodayList: Bool, now: Date = .now,
                       calendar: Calendar = .current) -> String? {
        absence(goal: goal, session: session, isOnTodayList: isOnTodayList, now: now, calendar: calendar)?.text
    }

    @MainActor
    static func absence(goal: Goal, session: GoalSession, isOnTodayList: Bool, now: Date = .now,
                        calendar: Calendar = .current) -> Absence? {
        let c = calendar.dateComponents([.hour, .minute, .weekday], from: now)
        let state = goal.focusState
        let settings = goal.v2Settings
        let theme = goal.glowTheme.momentTheme
        let mine = MomentStore.shared.moments.filter { $0.isEnabled && $0.includes(goalID: goal.id, theme: theme) }
        let context = V2Ranking.context(now: now, dayStrip: DayStripModel(), weatherCondition: nil, done: [])
        let onlyByMoments: Bool = {
            if state == .tickingOver { return true }
            if case .opportunistic = settings?.target { return true }
            return false
        }()
        let waits = onlyByMoments && !mine.isEmpty && !mine.contains { $0.isActive(in: context) }
        let eval = goal.rhythmEvaluation(now: now)
        return absence(Inputs(
            isOnTodayList: isOnTodayList,
            focusFilterActive: FocusFilterStore.shared.isFocusFilterActive,
            state: state,
            isSkipped: session.status == .skipped,
            isDone: session.markedComplete || (eval.doneToday ?? session.hasMetDailyTarget),
            limits: settings?.limits ?? [],
            minute: (c.hour ?? 0) * 60 + (c.minute ?? 0),
            weekday: c.weekday ?? 1,
            place: TravelStore.shared.effectivePlace,
            focus: FocusFilterStore.shared.activeFocus,
            waitsFor: waits ? mine.map(\.name) : [],
            setAsideUntil: LaterStore.shared.date(for: goal.id, now: now),
            shownAnyway: ShowAnywayStore.shared.isOn(goal.id, now: now)
        ))
    }
}

#if DEBUG
import SwiftUI

/// Debug builds only: this goal's sessions and entries for the last few days, with the
/// dates and Day each belongs to, to track down entries landing on the wrong day.
struct GoalDataDebugCard: View {
    let goal: Goal
    let session: GoalSession
    @State private var open = false

    var body: some View {
        DisclosureGroup("Debug: sessions and entries", isExpanded: $open) {
            VStack(alignment: .leading, spacing: 6) {
                Text("This screen: \(short(session.id.uuidString)) on \(session.day?.id ?? "no day")")
                ForEach(rows, id: \.self) { Text($0) }
            }
            .font(.system(size: 11, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(Glow.body(13, weight: .bold))
        .padding(14)
        .glowCard()
    }

    private var rows: [String] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -3, to: .now) ?? .distantPast
        let sessions = (goal.goalSessions ?? []).filter { ($0.day?.startDate ?? .distantPast) >= cutoff }
            .sorted { ($0.day?.startDate ?? .distantPast) > ($1.day?.startDate ?? .distantPast) }
        var out: [String] = []
        for s in sessions {
            let day = s.day
            out.append("S \(short(s.id.uuidString)) day \(day?.id ?? "-") [\(day.map { stamp($0.startDate) } ?? "-")] "
                       + "\(s.status.rawValue)\(s.markedComplete ? " marked" : "") \(Int(s.elapsedTime / 60))m")
            for e in (day?.historicalSessions ?? []).filter({ $0.goalIDs.contains(goal.id.uuidString) })
                .sorted(by: { $0.startDate < $1.startDate }) {
                out.append("   E \(short(e.id)) \(stamp(e.startDate))–\(stamp(e.endDate))\(e.healthKitType == nil ? "" : " health")")
            }
        }
        return out
    }

    private func short(_ id: String) -> String { String(id.prefix(6)) }
    private func stamp(_ d: Date) -> String { d.formatted(.dateTime.day().month(.abbreviated).hour().minute()) }
}
#endif
