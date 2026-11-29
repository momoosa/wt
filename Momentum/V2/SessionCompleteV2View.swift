//
//  SessionCompleteV2View.swift
//  Momentum — v2 design
//
//  README §6.6. Theme disc, "{Goal} done", "+N min · X of Y this week",
//  How did it feel? (feeds the mood condition), paired apps lock notice,
//  next suggestion. No streak.
//

import SwiftUI
import MomentumKit

struct SessionCompleteV2View: View {
    let data: CelebrationData
    let goal: Goal?
    var onStartSuggested: (GoalSession) -> Void
    var onDismiss: () -> Void

    @State private var mood: SessionMood?

    private var theme: GlowTheme {
        goal?.glowTheme ?? GlowTheme.infer(tagTitle: nil, themeID: nil, goalTitle: data.goalTitle)
    }

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: goal?.glowSymbol ?? theme.symbol)
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(theme.ink)
                .frame(width: 72, height: 72)
                .background(theme.gradient, in: Circle())
                .padding(.top, 22)

            VStack(spacing: 4) {
                Text("\(data.goalTitle) done").font(Glow.heading(24)).multilineTextAlignment(.center)
                Text(subtitle).font(Glow.body(14)).foregroundStyle(Glow.inkSoft)
            }

            VStack(spacing: 10) {
                Text("HOW DID IT FEEL?").font(Glow.label(10.5)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                HStack(spacing: 8) {
                    ForEach(SessionMood.allCases) { m in
                        Button {
                            mood = m
                            MoodStore.shared.record(m, goalID: data.goalID)
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: m.symbol).font(.system(size: 16, weight: .bold))
                                Text(m.label).font(Glow.body(11, weight: .bold))
                            }
                            .foregroundStyle(mood == m ? theme.ink : Glow.ink)
                            .frame(maxWidth: .infinity, minHeight: 58)
                            .background(mood == m ? AnyShapeStyle(theme.gradient) : AnyShapeStyle(Glow.paper2),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(mood == m ? .isSelected : [])
                    }
                }
                if mood == .drained {
                    Text("Momentum will offer shorter versions for the rest of today.")
                        .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                }
            }

            if PairedAppsManager.shared.hasPairing(for: theme) {
                Label("\(PairedAppsManager.shared.summary(for: theme)) locked again until your next \(theme.displayName.lowercased()) session.",
                      systemImage: "lock.fill")
                    .font(Glow.body(12.5))
                    .foregroundStyle(Glow.inkSoft)
                    .multilineTextAlignment(.center)
            }

            Spacer(minLength: 0)

            if let next = data.suggestedNextSession {
                Button { onStartSuggested(next) } label: {
                    HStack {
                        Text("Next: \(next.title)").lineLimit(1)
                        Spacer()
                        Image(systemName: "play.fill")
                    }
                    .font(Glow.body(15, weight: .heavy))
                    .foregroundStyle(next.glowTheme.ink)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 52)
                    .background(next.glowTheme.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Button(action: onDismiss) {
                Text("Back to Today")
                    .font(Glow.body(15, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Glow.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
        .background(Glow.paper.ignoresSafeArea())
    }

    private var subtitle: String {
        let minutes = Int((data.sessionDuration / 60).rounded())
        guard let goal else { return "+\(minutes) min" }
        let pace = goal.weeklyPace()
        return "+\(minutes) min · \(pace.summary) this week"
    }
}
