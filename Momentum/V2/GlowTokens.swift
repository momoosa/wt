//
//  GlowTokens.swift
//  Momentum — v2 design ("Glow")
//
//  Tokens from docs/design_handoff_momentum_v2/README.md §4 (source: glow-kit.jsx).
//

import SwiftUI
import MomentumKit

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
