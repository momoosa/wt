//
//  ScreenTimeExplainer.swift
//  Momentum — v2 design
//
//  What Momentum does with Screen Time, said before iOS asks for it: in setup (optional,
//  skippable) and before the first prompt from Me → Paired apps.
//

import FamilyControls
import MomentumKit
import SwiftUI

/// The points themselves, shared by the sheet and the setup step.
struct ScreenTimeExplainerPoints: View {
    var theme: GlowTheme = .focus

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            point("hand.tap.fill", "You choose the apps",
                  "Pick the ones that pull you away, like social or video. Nothing is locked unless you add it.")
            point("key.fill", "They open while you're on a goal",
                  "Pair apps with a kind of goal. They open during a session of it, or for a few minutes you earn by finishing on time.")
            point("moon.zzz.fill", "Optional wind down",
                  "Rest chosen apps from bedtime until morning, if you want to.")
            point("switch.2", "Your call, any time",
                  "Change or turn it all off in Me → Paired apps. It uses Apple's Screen Time, and nothing leaves your phone.")
        }
    }

    private func point(_ symbol: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(theme.accent)
                .frame(width: 34, height: 34)
                .background(theme.tint, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Glow.body(15, weight: .bold))
                Text(body).font(Glow.body(13)).foregroundStyle(Glow.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Shown before iOS's Screen Time prompt. `onDone` gets whether access was given.
struct ScreenTimeExplainerSheet: View {
    var onDone: (Bool) -> Void
    @State private var asking = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Earn your apps").font(Glow.heading(28))
                Text("Momentum can keep distracting apps closed until you've made time for your goals.")
                    .font(Glow.body(15)).foregroundStyle(Glow.inkSoft)
            }
            ScreenTimeExplainerPoints()
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                Button {
                    asking = true
                    Task {
                        try? await ScreenTimeManager.shared.requestAuthorization()
                        asking = false
                        let ok = ScreenTimeManager.shared.isAuthorized
                        dismiss()
                        onDone(ok)
                    }
                } label: {
                    Text(asking ? "Asking…" : "Continue")
                        .font(Glow.body(16, weight: .heavy))
                        .foregroundStyle(Glow.onInk)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Glow.ink, in: Capsule())
                }
                .disabled(asking)
                Text("iOS will ask you to allow Screen Time access next.")
                    .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                    .frame(maxWidth: .infinity)
                Button("Not now") { dismiss(); onDone(false) }
                    .font(Glow.body(15, weight: .bold)).foregroundStyle(Glow.inkSoft)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(24)
        .foregroundStyle(Glow.ink)
        .background(Glow.paper.ignoresSafeArea())
        .presentationDetents([.large])
    }
}
