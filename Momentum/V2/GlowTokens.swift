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

    /// Follows the system appearance: `light` in light mode, `dark` in dark mode.
    static func glow(_ light: UInt32, _ dark: UInt32, lightOpacity: Double = 1, darkOpacity: Double = 1) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(glowHex: dark, alpha: darkOpacity)
                : UIColor(glowHex: light, alpha: lightOpacity)
        })
    }

    static func glow(light: Color, dark: Color) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })
    }
}

extension UIColor {
    convenience init(glowHex hex: UInt32, alpha: Double = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

// MARK: - Neutrals, accent, type

/// Light values are README §4. Dark is the "Graphite" direction (§4.6): surfaces go
/// dark, text goes light; theme gradients and the sunset accent stay the same.
enum Glow {
    static let ink = Color.glow(0x1C1C1E, 0xF2F2F4)
    static let inkSoft = Color.glow(0x6E6E73, 0xF2F2F4, darkOpacity: 0.62)
    static let inkDim = Color.glow(0x1C1C1E, 0xF2F2F4, lightOpacity: 0.28, darkOpacity: 0.3)
    /// Text / glyphs on a solid `ink` fill (Save, Done pills).
    static let onInk = Color.glow(0xFFFFFF, 0x141416)
    /// App background.
    static let paper = Color.glow(0xF4F4F7, 0x141416)
    /// Tracks, rest segments, quiet fills.
    static let paper2 = Color.glow(0xE7E7EC, 0x2E2E33)
    /// Cards and fields that sit on paper (white in light mode).
    static let card = Color.glow(0xFFFFFF, 0x232326)
    static let hairline = Color.glow(0x1C1C1E, 0xFFFFFF, lightOpacity: 0.08, darkOpacity: 0.09)
    static let good = Color.glow(0x2E8B57, 0x5FCB93)
    static let bad = Color.glow(0xC0392B, 0xFF6F61)
    /// Translucent chips and tracks on paper or Today's sky.
    static let frost = Color.glow(0xFFFFFF, 0xFFFFFF, lightOpacity: 0.65, darkOpacity: 0.1)
    /// Soft red behind critical copy and destructive buttons.
    static let badTint = Color.glow(0xFDECEA, 0x4F2927)

    /// "Sunset" accent — primary CTAs, new-goal button, app icon.
    static let accent = LinearGradient(
        colors: [Color(glowHex: 0xFF9D8E), Color(glowHex: 0xED7A9C), Color(glowHex: 0xC580DD)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static let cardShadow = Color.glow(0x3C281E, 0x000000, lightOpacity: 0.12, darkOpacity: 0.35)
    static let heroShadow = Color.glow(0x3C281E, 0x000000, lightOpacity: 0.18, darkOpacity: 0.45)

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
    /// Light fills: row icons, chips, selected states. In dark mode, the theme
    /// colour blended into the card colour. Put `accent` on top, never `ink`.
    var tint: Color {
        switch self {
        case .focus: Color.glow(0xFFE4D2, 0x5C4341)
        case .learn: Color.glow(0xE3D9FF, 0x43425C)
        case .move: Color.glow(0xD4F2E0, 0x3F5452)
        case .create: Color.glow(0xFFEBC1, 0x5C493C)
        case .meditate: Color.glow(0xD6E5FF, 0x474B5C)
        case .chores: Color.glow(0xDEEEC4, 0x485348)
        case .side: Color.glow(0xFFCAE0, 0x584050)
        }
    }

    /// Theme colour for text, icons and bars on paper, cards or `tint`:
    /// `ink` in light mode, the gradient's light end in dark mode.
    /// (On the theme gradient itself, keep using `ink` — it's the same in both modes.)
    var accent: Color { Color.glow(light: ink, dark: stops[0]) }

    /// Solid controls on paper or cards: selected chips, toggles, primary buttons.
    var control: Color { Color.glow(light: ink, dark: stops[1]) }
    /// Text / glyphs on `control`.
    var onControl: Color { Color.glow(light: .white, dark: ink) }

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
        // A theme picked in the v2 goal editor wins over inference.
        if let picked = GoalV2Store.shared.theme(for: id) { return picked }
        return GlowTheme.infer(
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
