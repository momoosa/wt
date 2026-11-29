//
//  GlowComponents.swift
//  Momentum — v2 design
//
//  Shared pieces: play buttons (§4.5), tags, chips, pace bar, glyph tile.
//

import SwiftUI

// MARK: - Play button

/// Top three on Today + goal detail use `.solid` (theme ink, white triangle).
/// Rows on white use `.gradient` (theme gradient, ink triangle, white rim).
struct GlowPlayButton: View {
    enum Style { case solid, gradient }

    let theme: GlowTheme
    var style: Style = .solid
    var size: CGFloat = 44
    var isRunning = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                switch style {
                case .solid:
                    Circle().fill(theme.ink)
                case .gradient:
                    Circle()
                        .fill(theme.gradient)
                        .overlay(Circle().strokeBorder(.white, lineWidth: size > 40 ? 3 : 2))
                        .shadow(color: Glow.cardShadow, radius: 3, y: 1)
                }
                Image(systemName: isRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: size * 0.36, weight: .black))
                    .foregroundStyle(style == .solid ? Color.white : theme.ink)
                    .offset(x: isRunning ? 0 : size * 0.04)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isRunning ? "Pause" : "Start")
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
            .foregroundStyle(onGradient ? Glow.bad : .white)
            .background(onGradient ? Color.white.opacity(0.85) : Glow.bad, in: Capsule())
            .accessibilityLabel("Behind this week")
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

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: max(height, geo.size.width * min(max(fraction, 0), 1)))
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
            .foregroundStyle(theme.ink)
            .frame(width: size, height: size)
            .background(onGradient ? Color.white.opacity(0.55) : theme.tint,
                        in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

// MARK: - Card container

extension View {
    func glowCard(radius: CGFloat = 18, fill: AnyShapeStyle = AnyShapeStyle(Color.white)) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: Glow.cardShadow, radius: 3, y: 1)
    }
}
