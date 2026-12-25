//
//  GoalPackV2View.swift
//  Momentum — v2 design
//
//  A pack: pick which of its goals to add, then add them in one go.
//  Reached from the new-goal screen ("Or start with a pack").
//

import SwiftUI
import SwiftData
import MomentumKit

/// Card on the new-goal screen.
struct GoalPackCard: View {
    let pack: GoalPack
    var action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: pack.symbol)
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 42, height: 42)
                    .background(.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(pack.name).font(Glow.heading(17))
                    Text("\(pack.items.count) goals · \(pack.tagline)")
                        .font(Glow.body(12.5, weight: .semibold)).opacity(0.8)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .heavy)).opacity(0.6)
            }
            .foregroundStyle(pack.theme.ink)
            .padding(14)
            .background(pack.theme.gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Glow.cardShadow, radius: 3, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(pack.name) pack, \(pack.items.count) goals. \(pack.tagline)")
    }
}

struct GoalPackV2View: View {
    let pack: GoalPack
    let goals: [Goal]
    var onBack: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var chosen: Set<String>
    @State private var showWindDown = false
    @State private var windDown = WindDownManager.shared

    init(pack: GoalPack, goals: [Goal], onBack: @escaping () -> Void) {
        self.pack = pack
        self.goals = goals
        self.onBack = onBack
        let existing = GoalPacks.existingTitles(goals)
        _chosen = State(initialValue: Set(pack.items.filter { $0.onByDefault && !existing.contains($0.draft.title.lowercased()) }.map(\.id)))
    }

    private var existing: Set<String> { GoalPacks.existingTitles(goals) }
    private var toAdd: [GoalPackItem] {
        pack.items.filter { chosen.contains($0.id) && !existing.contains($0.draft.title.lowercased()) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Button(action: onBack) {
                            Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold)).foregroundStyle(Glow.ink)
                                .frame(width: 38, height: 38)
                                .background(Glow.card, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back")
                        Spacer()
                        Text("PACK").font(Glow.label(10)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                        Spacer()
                        Color.clear.frame(width: 38, height: 38)
                    }
                    .padding(.bottom, 14)

                    hero

                    Text("PICK WHAT FITS").font(Glow.label(10.5)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                        .padding(.top, 22).padding(.bottom, 10).padding(.horizontal, 4)

                    VStack(spacing: 8) {
                        ForEach(pack.items) { item in row(item) }
                    }

                    if pack.offersWindDown { windDownRow.padding(.top, 14) }

                    Text("Each one is a normal goal — change its rhythm, moments or limits any time.")
                        .font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                        .padding(.top, 12).padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)

            addButton
        }
        .foregroundStyle(Glow.ink)
        .background(Glow.paper.ignoresSafeArea())
        .sheet(isPresented: $showWindDown) {
            NavigationStack { WindDownView(goals: goals) }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: pack.symbol)
                .font(.system(size: 22, weight: .bold))
                .frame(width: 46, height: 46)
                .background(.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            Text(pack.name).font(Glow.heading(30)).tracking(-0.6)
            Text(pack.tagline).font(Glow.body(15, weight: .bold))
            Text(pack.why).font(Glow.body(13.5, weight: .regular)).opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(pack.theme.ink)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(pack.theme.gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(alignment: .topTrailing) {
            Image(systemName: pack.symbol)
                .font(.system(size: 120, weight: .bold))
                .foregroundStyle(.white.opacity(0.16))
                .offset(x: 18, y: -6)
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Glow.heroShadow, radius: 12, y: 10)
    }

    private func row(_ item: GoalPackItem) -> some View {
        let added = existing.contains(item.draft.title.lowercased())
        let on = Binding(get: { chosen.contains(item.id) }, set: { isOn in
            if isOn { chosen.insert(item.id) } else { chosen.remove(item.id) }
        })
        let theme = item.draft.theme
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.draft.session == .tick ? "checkmark" : theme.symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(theme.accent)
                .frame(width: 38, height: 38)
                .background(theme.tint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.draft.title).font(Glow.heading(15))
                Text(item.draft.compactSummary).font(Glow.body(12, weight: .bold)).foregroundStyle(theme.accent.opacity(0.9))
                Text(item.why).font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            if added {
                Text("ADDED").font(Glow.label(9)).tracking(1).foregroundStyle(Glow.inkSoft)
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(Glow.paper, in: Capsule())
            } else {
                EditorToggle(isOn: on, theme: theme)
            }
        }
        .padding(14)
        .glowCard(radius: 16)
        .opacity(added ? 0.6 : 1)
        .contentShape(Rectangle())
        .onTapGesture { if !added { withAnimation(.snappy) { on.wrappedValue.toggle() } } }
        .accessibilityElement(children: .combine)
        .accessibilityValue(added ? "Already added" : (on.wrappedValue ? "Selected" : "Not selected"))
    }

    private var windDownRow: some View {
        Button { showWindDown = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "iphone.slash")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(pack.theme.accent)
                    .frame(width: 38, height: 38)
                    .background(pack.theme.tint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Wind-down for your phone").font(Glow.heading(15))
                    Text(windDown.settings.enabled
                         ? "On — resting apps lock an hour before bed"
                         : "Lock the apps you pick an hour before bed")
                        .font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                }
                Spacer(minLength: 6)
                Text(windDown.settings.enabled ? "On" : "Set up")
                    .font(Glow.body(13, weight: .heavy)).foregroundStyle(pack.theme.accent)
            }
            .padding(14)
            .glowCard(radius: 16)
        }
        .buttonStyle(.plain)
    }

    private var addButton: some View {
        Button(action: add) {
            Text(toAdd.isEmpty ? "PICK AT LEAST ONE" : "ADD \(toAdd.count) GOAL\(toAdd.count == 1 ? "" : "S")")
                .font(Glow.body(15, weight: .heavy)).tracking(1.2)
                .foregroundStyle(Glow.onInk)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 56)
                .background(toAdd.isEmpty ? Glow.inkDim : Glow.ink, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .contentTransition(.numericText())
        }
        .buttonStyle(.plain)
        .disabled(toAdd.isEmpty)
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(alignment: .top) {
            LinearGradient(colors: [Glow.paper.opacity(0), Glow.paper], startPoint: .top, endPoint: .bottom)
                .frame(height: 18).offset(y: -18)
        }
        .background(Glow.paper.ignoresSafeArea(edges: .bottom))
        .animation(.snappy, value: toAdd.count)
    }

    private func add() {
        let created = GoalPacks.install(toAdd, existingGoals: goals, context: modelContext)
        NotificationCenter.default.post(
            name: NSNotification.Name("ShowToast"),
            object: "Added \(created.count) goal\(created.count == 1 ? "" : "s") from \(pack.name)"
        )
        dismiss()
    }
}
