//
//  Surface.swift
//  Momentum — v2 design
//
//  Screens both designs share (All details, the classic goal editor, settings) take
//  their backgrounds from here: v2 colours with v2 on, the system ones otherwise.
//

import SwiftUI
import MomentumKit

@MainActor
enum Surface {
    static var isV2: Bool { V2Settings.isEnabled }

    static var page: Color { isV2 ? Glow.paper : Color(.systemGroupedBackground) }
    static var editorPage: Color { isV2 ? Glow.paper : Color(.secondarySystemBackground) }
    static var card: Color { isV2 ? Glow.card : Color(.secondarySystemGroupedBackground) }
    static var inset: Color { isV2 ? Glow.paper : Color(.tertiarySystemGroupedBackground) }
    static var fill: Color { isV2 ? Glow.paper2 : Color(.tertiarySystemFill) }
    static var track: Color { isV2 ? Glow.paper2 : Color(.systemGray5) }
}

extension View {
    /// `glowForm()` for forms and lists both designs use.
    @ViewBuilder
    func sharedForm() -> some View {
        if Surface.isV2 { glowForm() } else { self }
    }
}
