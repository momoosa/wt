//
//  WatchActiveSessionView.swift
//  MomentumWatch Watch App
//
//  Created by Mo Moosa on 02/03/2026.
//
//  The running session: a clock the watch draws itself, progress, pause and stop.
//

import SwiftUI
import MomentumKit
import WatchKit

struct WatchActiveSessionView: View {
    let timer: WatchState.Timer

    private var theme: GlowTheme { GlowTheme(rawValue: timer.theme) ?? .side }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let fraction = timer.fraction(at: context.date)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: timer.symbol).font(.system(size: 11, weight: .bold))
                    Text(timer.title).font(Glow.heading(14)).lineLimit(1)
                }
                Group {
                    if let start = timer.clockStart {
                        Text(timerInterval: start...Date.distantFuture, countsDown: false)
                    } else {
                        Text(Duration.seconds(timer.elapsed).formatted(.time(pattern: timer.elapsed >= 3600 ? .hourMinuteSecond : .minuteSecond)))
                            .opacity(0.6)
                    }
                }
                .font(Glow.heading(32)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                if timer.target > 0 {
                    ProgressView(value: fraction).tint(theme.ink)
                    Text(status(fraction)).font(Glow.body(11.5, weight: .bold))
                }
                HStack(spacing: 8) {
                    control(timer.startedAt == nil ? "play.fill" : "pause.fill", timer.startedAt == nil ? "Resume" : "Pause",
                            solid: true) { send(.pauseResume, haptic: timer.startedAt == nil ? .start : .stop) }
                    control("stop.fill", "Stop", solid: false) { send(.stop, haptic: .success) }
                }
                .padding(.top, 2)
            }
            .foregroundStyle(theme.ink)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.gradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func status(_ fraction: Double) -> String {
        let goal = "\(Int((timer.target / 60).rounded())) min"
        if timer.startedAt == nil { return "Paused · \(Int(fraction * 100))% of \(goal)" }
        return fraction >= 1 ? "\(goal) reached" : "\(Int(fraction * 100))% of \(goal)"
    }

    private func control(_ symbol: String, _ label: String, solid: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .black))
                .foregroundStyle(solid ? theme.stops[0] : theme.ink)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(solid ? AnyShapeStyle(theme.ink) : AnyShapeStyle(.white.opacity(0.4)), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func send(_ command: WatchCommand, haptic: WKHapticType) {
        WKInterfaceDevice.current().play(haptic)
        WatchConnectivityManager.shared.send(command, sessionID: timer.sessionID)
    }
}
