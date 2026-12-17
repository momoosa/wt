//
//  MomentumWidgetLiveActivity.swift
//  MomentumWidget
//
//  The running session on the Lock Screen and in the Dynamic Island, in the v2 look:
//  the goal's theme gradient and glyph, a live timer, a pace bar and round controls.
//  The bar and timer are system-driven (`timerInterval`), so they keep moving while
//  the app is suspended.
//

import ActivityKit
import WidgetKit
import SwiftUI
import MomentumKit
import AppIntents

// Note: MomentumWidgetAttributes is defined in MomentumKit/SessionTimerIntents.swift

// MARK: - What the views need

private struct ActivityModel {
    let attributes: MomentumWidgetAttributes
    let state: MomentumWidgetAttributes.ContentState

    init(_ context: ActivityViewContext<MomentumWidgetAttributes>) {
        attributes = context.attributes
        state = context.state
        // Redrawn when the step ran out while the app was suspended: show the next one.
        if context.isStale, let end = context.state.step?.endsAt, end <= .now.addingTimeInterval(1), let next = context.state.nextStep {
            step = next
        } else {
            step = context.state.step
        }
    }

    /// The routine's step, if the goal has one.
    let step: MomentumWidgetAttributes.Step?

    /// Activities started before the v2 fields existed infer their theme from the title.
    var theme: GlowTheme {
        attributes.glowTheme.flatMap(GlowTheme.init(rawValue:))
            ?? .infer(tagTitle: nil, themeID: nil, goalTitle: attributes.goalTitle)
    }
    var symbol: String { attributes.symbol ?? theme.symbol }
    var target: TimeInterval { attributes.dailyTarget }
    /// When the timer would have started had today's time been one stretch.
    var start: Date { state.startDate.addingTimeInterval(-state.elapsedTime) }

    /// "Run" during a routine, "Paused", or the amount it's heading for.
    var detail: String {
        if !state.isActive { return "Paused" }
        if let step { return "Step \(step.index + 1) of \(step.total)" }
        if let deadline = state.finishBy {
            return (targetText.map { "of \($0) · " } ?? "") + "by \(deadline.formatted(date: .omitted, time: .shortened))"
        }
        return targetText.map { "of \($0) today" } ?? theme.displayName
    }

    var targetText: String? {
        guard target >= 60 else { return nil }
        let minutes = Int((target / 60).rounded())
        return minutes < 60 ? "\(minutes) min" : minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }
}

// MARK: - Pieces

private struct ActivityTimer: View {
    let model: ActivityModel

    var body: some View {
        Group {
            if model.state.isActive {
                Text(timerInterval: model.start...Date.distantFuture, countsDown: false)
            } else {
                Text(Duration.seconds(model.state.elapsedTime).formatted(
                    .time(pattern: model.state.elapsedTime >= 3600 ? .hourMinuteSecond : .minuteSecond)))
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

private struct ActivityBar: View {
    let model: ActivityModel
    let tint: Color

    var body: some View {
        if model.target > 0 {
            Group {
                if model.state.isActive {
                    ProgressView(timerInterval: model.start...model.start.addingTimeInterval(model.target), countsDown: false,
                                 label: { EmptyView() }, currentValueLabel: { EmptyView() })
                } else {
                    ProgressView(value: min(model.state.elapsedTime / model.target, 1))
                }
            }
            .progressViewStyle(.linear)
            .tint(tint)
        }
    }
}

private struct ActivityControls: View {
    let model: ActivityModel
    let size: CGFloat
    /// Pause / play is solid; stop is the quieter one.
    let solid: Color
    let onSolid: Color
    let quiet: Color

    var body: some View {
        HStack(spacing: 10) {
            Button(intent: StopTimerIntent(sessionID: model.attributes.sessionID, dayID: model.attributes.dayID)) {
                disc("stop.fill", fill: quiet, glyph: solid)
            }
            .accessibilityLabel("Stop")
            Button(intent: PauseResumeTimerIntent(sessionID: model.attributes.sessionID, dayID: model.attributes.dayID)) {
                disc(model.state.isActive ? "pause.fill" : "play.fill", fill: solid, glyph: onSolid)
            }
            .accessibilityLabel(model.state.isActive ? "Pause" : "Resume")
        }
        .buttonStyle(.plain)
    }

    private func disc(_ symbol: String, fill: Color, glyph: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.38, weight: .black))
            .foregroundStyle(glyph)
            .frame(width: size, height: size)
            .background(fill, in: Circle())
    }
}

/// "Toe curls ........ 0:24" over its bar, or "4 of 10 reps" for a counted step.
private struct ActivityStepRow: View {
    let model: ActivityModel
    let step: MomentumWidgetAttributes.Step
    let tint: Color

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                Text(step.isBreak ? "Next: \(step.name)" : step.name)
                    .font(Glow.body(14, weight: .heavy)).lineLimit(1)
                Spacer(minLength: 4)
                ActivityStepValue(model: model, step: step)
                    .font(Glow.body(14, weight: .heavy))
            }
            bar.progressViewStyle(.linear).tint(tint)
        }
    }

    @ViewBuilder private var bar: some View {
        if step.isCounter && !step.isBreak {
            ProgressView(value: Double(step.countDone), total: Double(max(step.countTotal ?? 1, 1)))
        } else if model.state.isActive, let start = step.startsAt, let end = step.endsAt, end > start {
            ProgressView(timerInterval: start...end, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
        } else {
            ProgressView(value: step.duration > 0 ? min(max(1 - step.remaining / step.duration, 0), 1) : 0)
        }
    }
}

private struct ActivityStepValue: View {
    let model: ActivityModel
    let step: MomentumWidgetAttributes.Step
    var short = false

    var body: some View {
        Group {
            if step.isCounter && !step.isBreak {
                if let total = step.countTotal {
                    Text(short ? "\(step.countDone)/\(total)" : "\(step.countDone) of \(total) \(step.countUnit)")
                        .contentTransition(.numericText(value: Double(step.countDone)))
                } else {
                    Text("To do")
                }
            } else if model.state.isActive, let start = step.startsAt, let end = step.endsAt, end > start {
                Text(timerInterval: start...end, countsDown: true)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: short ? 46 : 64, alignment: .trailing)
            } else {
                Text(Duration.seconds(step.remaining).formatted(.time(pattern: .minuteSecond)))
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// Previous, count (for counted steps) and next.
private struct ActivityStepControls: View {
    let model: ActivityModel
    let step: MomentumWidgetAttributes.Step
    let size: CGFloat
    let glyph: Color
    let quiet: Color

    var body: some View {
        HStack(spacing: 8) {
            button(.previous, label: "Previous interval") { disc("backward.end.fill") }
            if step.isCounter && !step.isBreak {
                button(.count, label: step.countTotal == nil ? "Done" : "Count one") {
                    Text(step.countTotal == nil ? "Done" : "+1")
                        .font(Glow.body(15, weight: .heavy)).foregroundStyle(glyph)
                        .padding(.horizontal, 16).frame(height: size)
                        .background(quiet, in: Capsule())
                }
            }
            button(.next, label: "Next interval") { disc("forward.end.fill") }
        }
        .buttonStyle(.plain)
    }

    private func button(_ action: IntervalStepAction, label: String, @ViewBuilder content: () -> some View) -> some View {
        Button(intent: IntervalStepIntent(sessionID: model.attributes.sessionID, stepIndex: step.index, action: action), label: content)
            .accessibilityLabel(label)
    }

    private func disc(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.36, weight: .bold)).foregroundStyle(glyph)
            .frame(width: size, height: size)
            .background(quiet, in: Circle())
    }
}

// MARK: - Live Activity

struct MomentumWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MomentumWidgetAttributes.self) { context in
            let model = ActivityModel(context)
            LiveActivityLockScreenView(model: model)
                .dynamicTypeSize(.large)
                .activityBackgroundTint(model.theme.stops[1])
                .activitySystemActionForegroundColor(model.theme.ink)
        } dynamicIsland: { context in
            let model = ActivityModel(context)
            // The island is always black, so the gradient's light end carries the colour.
            let light = model.theme.stops[0]
            // It also cuts off at 160 points, so a routine tightens up here too.
            let compact = model.step != nil
            let top: CGFloat = compact ? 34 : 44
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    glyph(model, size: top)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: compact ? 0 : 2) {
                        Text(model.attributes.goalTitle)
                            .font(Glow.heading(16)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                        Text(model.detail)
                            .font(Glow.body(12.5, weight: .bold)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                    }
                    .dynamicTypeSize(.large)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ActivityTimer(model: model)
                        .dynamicTypeSize(.large)
                        .font(Glow.heading(compact ? 21 : 24)).foregroundStyle(light)
                        .frame(width: compact ? 76 : 88, height: top, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: compact ? 7 : 8) {
                        if let step = model.step {
                            ActivityStepRow(model: model, step: step, tint: light).foregroundStyle(.white)
                        }
                        HStack(spacing: 14) {
                            if let step = model.step {
                                ActivityStepControls(model: model, step: step, size: 32, glyph: light, quiet: .white.opacity(0.16))
                            } else {
                                ActivityBar(model: model, tint: light)
                            }
                            Spacer(minLength: 0)
                            ActivityControls(model: model, size: compact ? 32 : 40, solid: light, onSolid: model.theme.ink, quiet: .white.opacity(0.16))
                        }
                    }
                    .dynamicTypeSize(.large)
                    .padding(.horizontal, 4)
                    .padding(.top, compact ? 0 : 6)
                }
            } compactLeading: {
                glyph(model, size: 24)
            } compactTrailing: {
                Group {
                    if let step = model.step {
                        ActivityStepValue(model: model, step: step, short: true)
                    } else {
                        ActivityTimer(model: model)
                    }
                }
                    .dynamicTypeSize(.large)
                    .font(Glow.body(13, weight: .heavy))
                    .foregroundStyle(light)
                    .frame(width: 46, alignment: .trailing)
            } minimal: {
                glyph(model, size: 24)
            }
            .keylineTint(light)
        }
    }

    private func glyph(_ model: ActivityModel, size: CGFloat) -> some View {
        Image(systemName: model.state.isActive ? model.symbol : "pause.fill")
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(model.theme.ink)
            .frame(width: size, height: size)
            .background(model.theme.gradient, in: Circle())
    }
}

// MARK: - Lock Screen

private struct LiveActivityLockScreenView: View {
    let model: ActivityModel

    var body: some View {
        let theme = model.theme
        // The Lock Screen cuts off at 160 points, so a routine tightens up to fit its extra row.
        let compact = model.step != nil
        VStack(spacing: compact ? 8 : 12) {
            HStack(spacing: 12) {
                Image(systemName: model.symbol)
                    .font(.system(size: compact ? 16 : 18, weight: .bold))
                    .frame(width: compact ? 36 : 42, height: compact ? 36 : 42)
                    .background(.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.attributes.goalTitle)
                        .font(Glow.heading(17)).lineLimit(1).minimumScaleFactor(0.85)
                    Text(model.detail)
                        .font(Glow.body(12.5, weight: .bold)).opacity(0.7).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ActivityTimer(model: model)
                    .font(Glow.heading(compact ? 24 : 30))
                    .frame(width: 112, alignment: .trailing)
            }
            if let step = model.step {
                ActivityStepRow(model: model, step: step, tint: theme.ink)
            }
            HStack(spacing: 16) {
                if let step = model.step {
                    ActivityStepControls(model: model, step: step, size: 38, glyph: theme.ink, quiet: .white.opacity(0.5))
                    Spacer(minLength: 0)
                } else {
                    ActivityBar(model: model, tint: theme.ink)
                    if model.target <= 0 { Spacer(minLength: 0) }
                }
                ActivityControls(model: model, size: compact ? 38 : 42, solid: theme.ink, onSolid: .white, quiet: .white.opacity(0.5))
            }
        }
        .foregroundStyle(theme.ink)
        .padding(compact ? 14 : 16)
        .background(theme.gradient)
    }
}

// MARK: - Preview

extension MomentumWidgetAttributes {
    fileprivate static var preview: MomentumWidgetAttributes {
        MomentumWidgetAttributes(
            sessionID: UUID().uuidString, dayID: "2026-02-08", goalTitle: "Reading", dailyTarget: 3600,
            themeLight: "#93C5FD", themeDark: "#1E40AF", themeNeon: "#3B82F6",
            glowTheme: GlowTheme.learn.rawValue, symbol: "book.closed"
        )
    }
}

#Preview("Notification", as: .content, using: MomentumWidgetAttributes.preview) {
    MomentumWidgetLiveActivity()
} contentStates: {
    MomentumWidgetAttributes.ContentState(elapsedTime: 1800, startDate: .now.addingTimeInterval(-300), isActive: true)
    MomentumWidgetAttributes.ContentState(elapsedTime: 2400, startDate: .now, isActive: false)
}
