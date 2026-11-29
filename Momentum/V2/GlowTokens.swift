//
//  GlowTokens.swift
//  Momentum — v2 design ("Glow")
//
//  Tokens from docs/design_handoff_momentum_v2/README.md §4 (source: glow-kit.jsx).
//

import SwiftUI
import MomentumKit

// MARK: - Colour helper

extension Color {
    /// 0xRRGGBB. Named to avoid clashing with MomentumKit's `Color(hex: String)`.
    init(glowHex hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

// MARK: - Neutrals, accent, type

enum Glow {
    static let ink = Color(glowHex: 0x1C1C1E)
    static let inkSoft = Color(glowHex: 0x6E6E73)
    static let inkDim = Color(glowHex: 0x1C1C1E, opacity: 0.28)
    static let paper = Color(glowHex: 0xF4F4F7)
    static let paper2 = Color(glowHex: 0xE7E7EC)
    static let hairline = Color(glowHex: 0x1C1C1E, opacity: 0.08)
    static let good = Color(glowHex: 0x2E8B57)
    static let bad = Color(glowHex: 0xC0392B)

    /// "Sunset" accent — primary CTAs, new-goal button, app icon.
    static let accent = LinearGradient(
        colors: [Color(glowHex: 0xFF9D8E), Color(glowHex: 0xED7A9C), Color(glowHex: 0xC580DD)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let cardShadow = Color(red: 60 / 255, green: 40 / 255, blue: 30 / 255).opacity(0.12)
    static let heroShadow = Color(red: 60 / 255, green: 40 / 255, blue: 30 / 255).opacity(0.18)

    /// Uppercase 10–11 pt labels with wide tracking.
    static func label(_ size: CGFloat = 10.5) -> Font { .system(size: size, weight: .heavy) }
    static func heading(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy) }
    static func body(_ size: CGFloat = 13, weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight) }
}

// MARK: - Themes

/// The seven v2 themes ("what kind of goal it is"). README §3.1, §4.3.
enum GlowTheme: String, CaseIterable, Identifiable {
    case focus, learn, move, create, meditate, chores, side
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .focus: "Focus"
        case .learn: "Learning"
        case .move: "Movement"
        case .create: "Creative"
        case .meditate: "Mindfulness"
        case .chores: "Chores"
        case .side: "Side project"
        }
    }

    /// Three 135° stops.
    var stops: [Color] {
        switch self {
        case .focus: [Color(glowHex: 0xFFC79A), Color(glowHex: 0xFF9D8E), Color(glowHex: 0xED7A9C)]
        case .learn: [Color(glowHex: 0xCCB6FF), Color(glowHex: 0x9D9CF5), Color(glowHex: 0x84A6F0)]
        case .move: [Color(glowHex: 0xA8EFC9), Color(glowHex: 0x8FDFD0), Color(glowHex: 0x82C7DE)]
        case .create: [Color(glowHex: 0xFFDC8A), Color(glowHex: 0xFFB47C), Color(glowHex: 0xF08B97)]
        case .meditate: [Color(glowHex: 0xB6D6FF), Color(glowHex: 0xACBBF5), Color(glowHex: 0xBAA0EB)]
        case .chores: [Color(glowHex: 0xCFE8AE), Color(glowHex: 0xB0DAA8), Color(glowHex: 0x93D2BB)]
        case .side: [Color(glowHex: 0xFFB6D2), Color(glowHex: 0xEE93C7), Color(glowHex: 0xC580DD)]
        }
    }

    /// Text / controls on the gradient, and the solid play button.
    var ink: Color {
        switch self {
        case .focus: Color(glowHex: 0x4A1F23)
        case .learn: Color(glowHex: 0x231A52)
        case .move: Color(glowHex: 0x16402F)
        case .create: Color(glowHex: 0x4A2A0E)
        case .meditate: Color(glowHex: 0x1A2A52)
        case .chores: Color(glowHex: 0x22401F)
        case .side: Color(glowHex: 0x42143A)
        }
    }

    /// Light fills: row icons, selected states.
    var tint: Color {
        switch self {
        case .focus: Color(glowHex: 0xFFE4D2)
        case .learn: Color(glowHex: 0xE3D9FF)
        case .move: Color(glowHex: 0xD4F2E0)
        case .create: Color(glowHex: 0xFFEBC1)
        case .meditate: Color(glowHex: 0xD6E5FF)
        case .chores: Color(glowHex: 0xDEEEC4)
        case .side: Color(glowHex: 0xFFCAE0)
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: stops, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Default glyph when a goal has no icon of its own.
    var symbol: String {
        switch self {
        case .focus: "scope"
        case .learn: "book.closed"
        case .move: "figure.run"
        case .create: "guitars"
        case .meditate: "circle.circle"
        case .chores: "sparkles"
        case .side: "star"
        }
    }
}

// MARK: - Goal → theme

extension Goal {
    /// Maps the existing tag / theme preset / title onto one of the seven v2 themes.
    /// Replace with a stored property once the v2 model lands (docs/V2_IMPLEMENTATION.md).
    var glowTheme: GlowTheme {
        GlowTheme.infer(
            tagTitle: primaryTag?.title,
            themeID: primaryTag?.themeID ?? themeID,
            goalTitle: title
        )
    }

    var glowSymbol: String { iconName ?? glowTheme.symbol }
}

extension GoalSession {
    var glowTheme: GlowTheme { goal?.glowTheme ?? .side }
}

extension GlowTheme {
    private static let keywords: [(GlowTheme, [String])] = [
        (.meditate, ["meditat", "mindful", "breath", "journal", "calm", "wellness", "wellbeing", "sleep", "relax"]),
        (.move, ["run", "walk", "gym", "workout", "fitness", "yoga", "stretch", "swim", "bike", "cycl", "sport", "exercise", "movement", "physio", "hike", "steps"]),
        (.learn, ["learn", "spanish", "dutch", "french", "language", "study", "course", "duolingo", "lesson", "practice words"]),
        (.create, ["guitar", "piano", "music", "draw", "paint", "write", "writing", "creative", "art", "photo", "sing", "compose"]),
        (.chores, ["clean", "chore", "kitchen", "laundry", "tidy", "house", "dishes", "cook", "garden", "admin at home"]),
        (.focus, ["focus", "deep work", "work", "code", "coding", "email", "admin", "plan"]),
        (.side, ["read", "project", "side", "build"]),
    ]

    private static let presetIDs: [String: GlowTheme] = [
        "palette_01": .focus,
        "palette_04": .create,
        "palette_06": .chores,
    ]

    static func infer(tagTitle: String?, themeID: String?, goalTitle: String) -> GlowTheme {
        for text in [tagTitle, goalTitle].compactMap({ $0?.lowercased() }) where !text.isEmpty {
            if let exact = GlowTheme.allCases.first(where: { $0.displayName.lowercased() == text || $0.rawValue == text }) {
                return exact
            }
            for (theme, words) in keywords where words.contains(where: { text.contains($0) }) {
                return theme
            }
        }
        if let themeID, let mapped = presetIDs[themeID] { return mapped }
        // Stable fallback so a goal keeps its colour between launches.
        let seed = goalTitle.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return GlowTheme.allCases[seed % GlowTheme.allCases.count]
    }
}
