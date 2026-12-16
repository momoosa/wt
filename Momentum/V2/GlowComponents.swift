//
//  GlowComponents.swift
//  Momentum — v2 design
//
//  Shared pieces: play buttons (§4.5), tags, chips, pace bar, glyph tile.
//

import SwiftUI
import MomentumKit

// MARK: - Play button

/// Top three on Today + goal detail use `.solid` (theme ink, white triangle).
/// Rows on white use `.gradient` (theme gradient, ink triangle).
struct GlowPlayButton: View {
    enum Style { case solid, gradient }

    let theme: GlowTheme
    var style: Style = .solid
    var size: CGFloat = 44
    var isRunning = false
    /// Logged with ✓ instead of a timer (README §17.5).
    var isTick = false
    /// 0…1 — draws a progress ring inside a `.gradient` button's fill (rows on cards).
    var progress: Double? = nil
    let action: () -> Void

    private var ringWidth: CGFloat { size > 40 ? 3 : 2.5 }
    /// From the edge to the middle of the ring.
    private var ringInset: CGFloat { (size > 40 ? 3 : 2) + size * 0.1 }
    /// How far the gradient disc sits inside the frame on a `.gradient` button.
    private var discInset: CGFloat { size * 0.06 }

    /// The ring shows only on a `.gradient` button with some progress.
    private var ringProgress: Double? {
        guard style == .gradient, let progress, progress > 0 else { return nil }
        return progress
    }

    private var symbol: String { isTick ? "checkmark" : (isRunning ? "pause.fill" : "play.fill") }

    var body: some View {
        Button(action: action) {
            ZStack {
                switch style {
                case .solid:
                    Circle().fill(theme.ink)
                case .gradient:
                    // The disc sits a little inside the frame; the ring keeps its size,
                    // and the tap target stays the full frame.
                    Circle()
                        .fill(theme.gradient)
                        .padding(discInset)
                        .shadow(color: Glow.cardShadow, radius: 3, y: 1)
                    if let progress = ringProgress {
                        // The progress ring sits inside the fill, around the symbol —
                        // only once there's some progress, so a fresh goal is a plain button.
                        Circle()
                            .stroke(theme.ink.opacity(0.14), lineWidth: ringWidth)
                            .padding(ringInset)
                        Circle()
                            .trim(from: 0, to: min(progress, 1))
                            .stroke(theme.ink, style: StrokeStyle(lineWidth: ringWidth, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .padding(ringInset)
                            .animation(.smooth, value: progress)
                    }
                }
                Image(systemName: symbol)
                    .font(.system(size: size * (ringProgress == nil ? 0.36 : 0.3), weight: .black))
                    .foregroundStyle(style == .solid ? Color.white : theme.ink)
                    .offset(x: isRunning || isTick ? 0 : size * 0.04)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isTick ? "Log it" : (isRunning ? "Pause" : "Start"))
        .accessibilityValue(progress.map { "\(Int((min(max($0, 0), 1) * 100).rounded())) percent" } ?? "")
    }
}

// MARK: - Tags & chips

struct CatchUpTag: View {
    var onGradient = true

    var body: some View {
        Text("CATCH UP")
            .font(Glow.label(9))
            .tracking(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            // On a gradient the pill is always light, so the red stays the light-mode red.
            .foregroundStyle(onGradient ? Color(glowHex: 0xC0392B) : Glow.onInk)
            .background(onGradient ? Color.white.opacity(0.85) : Glow.bad, in: Capsule())
            .accessibilityLabel("Behind this week")
    }
}

extension CatchUpTag {
    /// Critical fixed-time goals on a card (scenario 9).
    static var important: some View {
        Text("IMPORTANT")
            .font(Glow.label(9))
            .tracking(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .foregroundStyle(Glow.onInk)
            .background(Glow.bad, in: Capsule())
    }
}

/// Side by side, or stacked when larger text leaves no room.
struct FittingRow<Content: View>: View {
    var spacing: CGFloat = 6
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: spacing) { content }
            VStack(alignment: .leading, spacing: 4) { content }
        }
    }
}

struct GlowChip: View {
    let text: String
    var systemImage: String? = nil
    var foreground: Color = Glow.ink
    var background: Color = .white.opacity(0.55)

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage).font(.system(size: 10, weight: .bold))
            }
            Text(text).font(Glow.body(11.5, weight: .bold)).lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .foregroundStyle(foreground)
        .background(background, in: Capsule())
    }
}

struct GlowSectionLabel: View {
    let text: String
    var color: Color = Glow.inkSoft

    var body: some View {
        Text(text.uppercased())
            .font(Glow.label())
            .tracking(1.4)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Pace bar

struct GlowPaceBar: View {
    let fraction: Double
    var track: Color = .white.opacity(0.45)
    var fill: Color = Glow.ink
    var height: CGFloat = 6
    /// Glide between updates — for live timers that tick once a second.
    var animated = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: max(height, geo.size.width * min(max(fraction, 0), 1)))
                    .animation(animated ? .linear(duration: 1) : nil, value: fraction)
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int(fraction * 100)) percent")
    }
}

// MARK: - Glyph tile

struct GlowGlyphTile: View {
    let symbol: String
    let theme: GlowTheme
    var size: CGFloat = 36
    var onGradient = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .bold))
            .foregroundStyle(onGradient ? theme.ink : theme.accent)
            .frame(width: size, height: size)
            .background(onGradient ? Color.white.opacity(0.55) : theme.tint,
                        in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

// MARK: - Card container

extension View {
    func glowCard(radius: CGFloat = 18, fill: AnyShapeStyle = AnyShapeStyle(Glow.card)) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: Glow.cardShadow, radius: 3, y: 1)
    }

    /// Marks this card as the source of a zoom navigation transition into its detail
    /// screen, clipped to the card's corner radius. No-op when `namespace` is nil.
    @ViewBuilder
    func glowZoomSource(id: some Hashable, in namespace: Namespace.ID?, radius: CGFloat) -> some View {
        if let namespace {
            matchedTransitionSource(id: id, in: namespace) { source in
                source.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            }
        } else {
            self
        }
    }
}
