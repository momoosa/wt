//
//  DayStripView.swift
//  Momentum — v2 design
//
//  The rest of the day, 06–22 (README §6.3 item 2). Meetings as grey blocks
//  (times only — titles are never read), past dimmed, a now marker, free gaps
//  tinted with the goal that fits.
//

import SwiftUI
import MomentumKit
import EventKit

struct DayStripBusy: Identifiable, Hashable {
    let id = UUID()
    let start: Date
    let end: Date
}

struct DayStripGap: Identifiable, Hashable {
    var id: Date { start }
    let start: Date
    let end: Date
    var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
}

@MainActor
@Observable
final class DayStripModel {
    private(set) var busy: [DayStripBusy] = []
    private(set) var hasCalendarAccess = false
    /// An event today at an office / travel location (from the event's location field, never its title).
    private(set) var hasOfficeEvent = false
    private let store = EKEventStore()

    let startHour = 6
    let endHour = 22

    func load(for date: Date = .now) {
        let status = EKEventStore.authorizationStatus(for: .event)
        hasCalendarAccess = (status == .fullAccess)
        guard hasCalendarAccess else { busy = []; hasOfficeEvent = false; return }

        let cal = Calendar.current
        let dayStart = cal.date(bySettingHour: startHour, minute: 0, second: 0, of: date) ?? date
        let dayEnd = cal.date(bySettingHour: endHour, minute: 0, second: 0, of: date) ?? date
        let predicate = store.predicateForEvents(withStart: dayStart, end: dayEnd, calendars: nil)
        let events = store.events(matching: predicate)
        let officeWords = ["office", "kantoor", "hq", "campus", "airport", "station", "train"]
        hasOfficeEvent = events.contains { e in
            guard let loc = e.location?.lowercased(), !loc.isEmpty else { return false }
            return officeWords.contains { loc.contains($0) }
        }
        busy = events
            .filter { !$0.isAllDay && $0.availability != .free }
            .map { DayStripBusy(start: max($0.startDate, dayStart), end: min($0.endDate, dayEnd)) }
            .sorted { $0.start < $1.start }
    }

    /// Free gaps of at least `minMinutes` from now to the end of the strip.
    func gaps(after now: Date, minMinutes: Int = 10) -> [DayStripGap] {
        let cal = Calendar.current
        guard let dayEnd = cal.date(bySettingHour: endHour, minute: 0, second: 0, of: now) else { return [] }
        var cursor = now
        var result: [DayStripGap] = []
        for block in busy where block.end > cursor {
            if block.start > cursor {
                result.append(DayStripGap(start: cursor, end: block.start))
            }
            cursor = max(cursor, block.end)
        }
        if cursor < dayEnd { result.append(DayStripGap(start: cursor, end: dayEnd)) }
        return result.filter { $0.minutes >= minMinutes }
    }
}

struct DayStripView: View {
    let model: DayStripModel
    let now: Date
    /// Themes of the ranked goals; the first three gaps take ranks 1–3.
    let rankedThemes: [GlowTheme]
    /// Name of the goal that fits the current gap, for the caption.
    var fitsNow: String?

    private var cal: Calendar { .current }

    var body: some View {
        let gaps = model.gaps(after: now)
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Glow.frost)

                    // Free gaps, tinted with the goal that fits.
                    ForEach(Array(gaps.prefix(3).enumerated()), id: \.element.id) { index, gap in
                        let theme = index < rankedThemes.count ? rankedThemes[index] : nil
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(theme?.gradient ?? LinearGradient(colors: [Glow.paper2], startPoint: .leading, endPoint: .trailing))
                            .opacity(0.9)
                            .frame(width: max(width(of: gap.start, gap.end, in: w) - 2, 2), height: 18)
                            .offset(x: x(for: gap.start, in: w) + 1)
                    }

                    // Meetings.
                    ForEach(model.busy) { block in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Glow.ink.opacity(block.end < now ? 0.12 : 0.28))
                            .frame(width: max(width(of: block.start, block.end, in: w), 2), height: 22)
                            .offset(x: x(for: block.start, in: w))
                    }

                    // Past.
                    Rectangle()
                        .fill(Glow.paper.opacity(0.55))
                        .frame(width: x(for: now, in: w))
                        .allowsHitTesting(false)

                    // Now marker.
                    Capsule()
                        .fill(Glow.ink)
                        .frame(width: 2.5, height: 30)
                        .offset(x: x(for: now, in: w) - 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .frame(height: 30)

            HStack {
                ForEach([6, 10, 14, 18, 22], id: \.self) { hour in
                    Text(String(format: "%02d", hour))
                        .font(Glow.label(9))
                        .foregroundStyle(Glow.inkSoft)
                    if hour != 22 { Spacer() }
                }
            }

            Text(caption(gaps))
                .font(Glow.body(12))
                .foregroundStyle(Glow.ink.opacity(0.75))
                .lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }

    private func caption(_ gaps: [DayStripGap]) -> String {
        guard model.hasCalendarAccess else {
            return "Connect your calendar to see free gaps (times only)."
        }
        guard let first = gaps.first, first.start <= now.addingTimeInterval(60) else {
            if let next = gaps.first {
                return "Busy now · next free \(next.start.formatted(date: .omitted, time: .shortened))"
            }
            return "Nothing free before 22:00."
        }
        var parts = ["Now → \(first.end.formatted(date: .omitted, time: .shortened))", "\(first.minutes) min free"]
        if let fitsNow { parts.append("\(fitsNow) fits") }
        if let nextBusy = model.busy.first(where: { $0.start >= first.end }) {
            parts.append("next busy \(nextBusy.start.formatted(date: .omitted, time: .shortened))")
        }
        return parts.joined(separator: " · ")
    }

    private func fraction(_ date: Date) -> Double {
        let start = cal.date(bySettingHour: model.startHour, minute: 0, second: 0, of: now) ?? now
        let span = Double(model.endHour - model.startHour) * 3600
        return min(max(date.timeIntervalSince(start) / span, 0), 1)
    }

    private func x(for date: Date, in width: CGFloat) -> CGFloat { width * fraction(date) }
    private func width(of start: Date, _ end: Date, in width: CGFloat) -> CGFloat {
        width * (fraction(end) - fraction(start))
    }
}
