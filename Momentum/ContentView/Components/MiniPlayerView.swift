//
//  MiniPlayerView.swift
//  Momentum
//
//  Floating mini player bar (Apple Music/Podcasts style) shown above the tab bar
//  when a session timer is active.
//

import SwiftUI
import MomentumKit

struct MiniPlayerView: View {
    let session: GoalSession
    let details: ActiveSessionDetails
    let onTapped: () -> Void
    let onStopTapped: () -> Void
    var onPauseTapped: (() -> Void)?
    var currentIntervalName: String?
    var intervalTimeElapsed: TimeInterval?
    
    private var theme: GlowTheme { session.glowTheme }
    
    var body: some View {
        Button(action: onTapped) {
            HStack(spacing: 10) {
                CircularProgressView(
                    progress: details.progress,
                    lineWidth: 3,
                    size: 34,
                    foregroundColor: theme.accent,
                    backgroundColor: theme.tint,
                    animateOnAppear: false
                )
                .overlay {
                    Image(systemName: session.goal?.glowSymbol ?? theme.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.accent)
                }
                
                VStack(alignment: .leading, spacing: 1) {
                    Text(session.title)
                        .font(Glow.body(14.5, weight: .heavy))
                        .foregroundStyle(Glow.ink)
                        .lineLimit(1)
                    
                    if let intervalName = currentIntervalName {
                        HStack(spacing: 4) {
                            Text(intervalName)
                            if let elapsed = intervalTimeElapsed {
                                Text("·")
                                Text(formatMiniCountdown(elapsed))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                            }
                        }
                        .font(Glow.body(12, weight: .semibold))
                        .foregroundStyle(Glow.inkSoft)
                        .lineLimit(1)
                    } else {
                        Text("\(details.currentValue.formatted(style: .hmmss)) · \(Int(details.progress * 100))% of \(details.dailyTarget.formatted(style: .hourMinute))")
                            .font(Glow.body(12, weight: .semibold))
                            .foregroundStyle(Glow.inkSoft)
                            .contentTransition(.numericText())
                    }
                }
                
                Spacer(minLength: 0)
                
                HStack(spacing: 6) {
                    // Pause/Resume button
                    Button(action: { onPauseTapped?() }) {
                        Image(systemName: details.isPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(theme.ink)
                            .frame(width: 32, height: 32)
                            .background(theme.gradient, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(details.isPaused ? "Resume" : "Pause")
                    
                    // Stop button
                    Button(action: onStopTapped) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(theme.accent)
                            .frame(width: 32, height: 32)
                            .background(theme.tint, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
    }
    
    private func formatMiniCountdown(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }
}
