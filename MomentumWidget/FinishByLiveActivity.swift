//
//  FinishByLiveActivity.swift
//  MomentumWidget
//
//  The "Finish by" countdown on the Lock Screen and in the Dynamic Island. The clock runs by
//  itself; the last half hour turns red when the system redraws it as stale.
//

import ActivityKit
import MomentumKit
import SwiftUI
import WidgetKit

private struct FinishByModel {
    let attributes: FinishByAttributes
    let state: FinishByAttributes.ContentState
    let urgent: Bool
    let over: Bool

    init(_ context: ActivityViewContext<FinishByAttributes>) {
        attributes = context.attributes
        state = context.state
        over = state.deadline <= .now
        urgent = context.isStale || FinishBy.isUrgent(state.deadline)
    }

    var theme: GlowTheme { GlowTheme(rawValue: attributes.theme) ?? .side }
    /// Opens the app and starts the goal.
    var startURL: URL { URL(string: "momentum://start/\(attributes.goalID)")! }
    var time: String { state.deadline.formatted(date: .omitted, time: .shortened) }
    var detail: String {
        if over { return "Time's up" }
        let start = state.deadline.addingTimeInterval(-state.lead)
        let parts = [state.isTimed ? "Start by \(start.formatted(date: .omitted, time: .shortened))" : nil,
                     state.bounty > 0 ? "earns \(state.bounty) min" : nil].compactMap { $0 }
        return parts.isEmpty ? "Finish by \(time)" : parts.joined(separator: " · ")
    }
}

private struct FinishByClock: View {
    let model: FinishByModel

    var body: some View {
        Group {
            if model.over { Text("0:00") } else { Text(timerInterval: Date.now...model.state.deadline, countsDown: true) }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

struct FinishByLiveActivity: Widget {
    private static let red = Color(glowHex: 0xC0392B), lightRed = Color(glowHex: 0xFF6F61)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FinishByAttributes.self) { context in
            let model = FinishByModel(context)
            lockScreen(model)
                .dynamicTypeSize(.large)
                .activityBackgroundTint(model.urgent ? Self.red : model.theme.stops[1])
                .activitySystemActionForegroundColor(model.urgent ? .white : model.theme.ink)
                .widgetURL(URL(string: "momentum://today"))
        } dynamicIsland: { context in
            let model = FinishByModel(context)
            let tint = model.urgent ? Self.lightRed : model.theme.stops[0]
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { glyph(model, size: 44).padding(.leading, 4) }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.attributes.title).font(Glow.heading(16)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                        Text("Finish by \(model.time)").font(Glow.body(12.5, weight: .bold)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                    }
                    .dynamicTypeSize(.large)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    FinishByClock(model: model).dynamicTypeSize(.large).font(Glow.heading(22)).foregroundStyle(tint)
                        .frame(width: 92, height: 44, alignment: .trailing).padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(model.detail).font(Glow.body(13, weight: .bold)).foregroundStyle(.white.opacity(0.8))
                        Spacer(minLength: 8)
                        start(model, fill: tint, glyph: model.urgent ? .black : model.theme.ink)
                    }
                    .dynamicTypeSize(.large)
                    .padding(.horizontal, 4).padding(.top, 6)
                }
            } compactLeading: {
                glyph(model, size: 24)
            } compactTrailing: {
                FinishByClock(model: model).dynamicTypeSize(.large).font(Glow.body(13, weight: .heavy)).foregroundStyle(tint)
                    .frame(width: 50, alignment: .trailing)
            } minimal: {
                glyph(model, size: 24)
            }
            .keylineTint(tint)
            .widgetURL(URL(string: "momentum://today"))
        }
    }

    private func lockScreen(_ model: FinishByModel) -> some View {
        let ink: Color = model.urgent ? .white : model.theme.ink
        return HStack(spacing: 12) {
            Image(systemName: model.attributes.symbol)
                .font(.system(size: 18, weight: .bold))
                .frame(width: 42, height: 42)
                .background(.white.opacity(model.urgent ? 0.2 : 0.55), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(model.attributes.title).font(Glow.heading(16)).lineLimit(1).minimumScaleFactor(0.8)
                Text("Finish by \(model.time)").font(Glow.body(12.5, weight: .bold)).lineLimit(1)
                Text(model.detail).font(Glow.body(12)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            FinishByClock(model: model).font(Glow.heading(24)).frame(width: 92, alignment: .trailing)
            start(model, fill: ink, glyph: model.urgent ? Self.red : .white)
        }
        .foregroundStyle(ink)
        .padding(16)
        .background(model.urgent ? AnyShapeStyle(Self.red) : AnyShapeStyle(model.theme.gradient))
    }

    private func start(_ model: FinishByModel, fill: Color, glyph: Color) -> some View {
        Link(destination: model.startURL) {
            Image(systemName: "play.fill").font(.system(size: 15, weight: .black)).foregroundStyle(glyph)
                .frame(width: 40, height: 40).background(fill, in: Circle())
        }
        .accessibilityLabel("Start \(model.attributes.title)")
    }

    private func glyph(_ model: FinishByModel, size: CGFloat) -> some View {
        Image(systemName: "flag.checkered").font(.system(size: size * 0.44, weight: .bold)).foregroundStyle(model.theme.ink)
            .frame(width: size, height: size).background(model.theme.gradient, in: Circle())
    }
}
