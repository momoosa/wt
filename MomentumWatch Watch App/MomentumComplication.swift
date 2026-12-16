//
//  MomentumComplication.swift
//  MomentumWatch Watch App
//
//  Created by Claude on 08/03/2026.
//

import SwiftUI
import WidgetKit
import SwiftData
import MomentumKit

struct MomentumComplication: Widget {
    let kind: String = "MomentumComplication"
    
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            ComplicationEntryView(entry: entry)
        }
        .configurationDisplayName("Momentum")
        .description("Track your goal progress")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

struct ComplicationEntry: TimelineEntry {
    let date: Date
    let state: WatchState?

    var items: [WidgetTodaySnapshot.Item] {
        guard let today = state?.today, today.dayID == date.yearMonthDayID(with: .current) else { return [] }
        return today.items
    }
    var doneFraction: Double {
        let done = items.isEmpty ? 0 : state?.today?.doneCount ?? 0
        return items.isEmpty ? 0 : Double(done) / Double(done + items.count)
    }
}

/// Reads what the iPhone last sent; the watch app reloads it whenever that changes.
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> ComplicationEntry { ComplicationEntry(date: .now, state: nil) }

    func getSnapshot(in context: Context, completion: @escaping (ComplicationEntry) -> Void) {
        completion(ComplicationEntry(date: .now, state: WatchState.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ComplicationEntry>) -> Void) {
        let state = WatchState.load(), now = Date.now
        // The clock draws itself; the ring needs an entry every few minutes.
        let running = state?.timer?.startedAt != nil
        let entries = (0..<(running ? 12 : 1)).map { ComplicationEntry(date: now.addingTimeInterval(Double($0) * 300), state: state) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600))))
    }
}

struct ComplicationEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ComplicationEntry

    private var timer: WatchState.Timer? { entry.state?.timer }

    var body: some View {
        switch family {
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text(timer.map(\.title) ?? entry.items.first?.title ?? "Momentum")
        default: circular
        }
    }

    private var circular: some View {
        Gauge(value: timer?.fraction(at: entry.date) ?? entry.doneFraction) {
            Image(systemName: timer?.symbol ?? "sun.max.fill")
        } currentValueLabel: {
            Image(systemName: timer?.symbol ?? entry.items.first?.symbol ?? "checkmark")
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let timer {
                Text(timer.title).font(.headline).lineLimit(1)
                if let start = timer.clockStart {
                    Text(timerInterval: start...Date.distantFuture, countsDown: false).monospacedDigit()
                } else {
                    Text("Paused").foregroundStyle(.secondary)
                }
            } else if let next = entry.items.first {
                Text(next.title).font(.headline).lineLimit(1)
                Text(next.line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            } else {
                Text("Momentum").font(.headline)
                Text("Nothing waiting").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
