//
//  IntervalSessionOverview.swift
//  Momentum
//
//  Pre-session view showing the interval list for a goal session.
//  A readable dark canvas with the goal's theme used as accents (step badges and
//  the Start button) rather than a full-bleed gradient behind the text.
//

import SwiftUI
import MomentumKit

struct IntervalSessionOverview: View {
    let session: GoalSession
    let listSession: IntervalListSession
    let onStart: () -> Void
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ThemePreset {
        session.theme
    }

    private var sortedIntervals: [IntervalSession] {
        (listSession.intervals ?? []).sorted {
            ($0.interval?.orderIndex ?? 0) < ($1.interval?.orderIndex ?? 0)
        }
    }

    private var totalDuration: TimeInterval {
        TimeInterval(sortedIntervals.reduce(0) { $0 + ($1.interval?.durationSeconds ?? 0) })
    }

    var body: some View {
        ZStack {
            // Readable dark canvas with a subtle brand glow up top.
            Color(.systemBackground).ignoresSafeArea()

            theme.gradient(for: .dark)
                .opacity(0.22)
                .frame(height: 320)
                .frame(maxHeight: .infinity, alignment: .top)
                .blur(radius: 60)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        headerSection
                        intervalListSection
                        Spacer(minLength: 24)
                    }
                    .padding(.top, 20)
                }

                startButton
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack {
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(.white.opacity(0.14)))
            }

            Spacer()

            Text(session.goal?.primaryTag?.title.uppercased() ?? "")
                .font(.caption)
                .fontWeight(.bold)
                .tracking(2)
                .foregroundStyle(.white.opacity(0.55))

            Spacer()

            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(session.goal?.title ?? session.title)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            HStack(spacing: 10) {
                Label("\(sortedIntervals.count) moves", systemImage: "list.bullet")
                Text("·").foregroundStyle(.white.opacity(0.35))
                Label(totalDuration.formatted(style: .hourMinute), systemImage: "clock")
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 20)
    }

    // MARK: - Interval List

    private var intervalListSection: some View {
        VStack(spacing: 0) {
            ForEach(Array(sortedIntervals.enumerated()), id: \.element.id) { index, intervalSession in
                intervalRow(intervalSession, index: index)

                if index < sortedIntervals.count - 1 {
                    Divider()
                        .overlay(Color.white.opacity(0.08))
                        .padding(.leading, 64)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
        .padding(.horizontal, 20)
    }

    private func intervalRow(_ intervalSession: IntervalSession, index: Int) -> some View {
        let isRest = intervalSession.interval?.kind == .breakTime

        return HStack(spacing: 14) {
            // Step badge — theme gradient for an exercise, muted for a rest.
            Text("\(index + 1)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(isRest ? .white.opacity(0.75) : .white)
                .frame(width: 32, height: 32)
                .background {
                    if isRest {
                        Circle().fill(.white.opacity(0.12))
                    } else {
                        Circle().fill(theme.gradient(for: .dark))
                    }
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(intervalSession.interval?.name ?? "Interval")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)

                if let interval = intervalSession.interval {
                    Text(intervalKindLabel(interval))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.55))
                }
            }

            Spacer()

            if let duration = intervalSession.interval?.durationSeconds {
                Text(formatDuration(duration))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.white.opacity(0.08)))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
    }

    // MARK: - Start Button

    private var startButton: some View {
        Button {
            HapticFeedbackManager.trigger(.medium)
            onStart()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "play.fill")
                    .font(.body.weight(.bold))
                Text("Start session")
                    .font(.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(theme.gradient(for: .dark))
            )
            .shadow(color: theme.color(for: .dark).opacity(0.5), radius: 16, y: 6)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }

    // MARK: - Helpers

    private func intervalKindLabel(_ interval: Interval) -> String {
        switch interval.kind {
        case .work: return "Exercise"
        case .breakTime: return "Rest"
        }
    }

    private func formatDuration(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let secs = seconds % 60
        if minutes > 0 && secs > 0 { return "\(minutes)m \(secs)s" }
        if minutes > 0 { return "\(minutes)m" }
        return "\(secs)s"
    }
}
