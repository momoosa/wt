//
//  FocusTriageView.swift
//  Momentum — v2 design
//
//  README §18.3 — triage: "{n} goals. {k} are behind." → a suggested focus you
//  can tweak → "A week that fits." Shown once when the goals ask far more than
//  the week has, and from Goals → Rebalance any time.
//

import SwiftUI
import MomentumKit

struct FocusTriageView: View {
    let goals: [Goal]
    var onDone: () -> Void

    @State private var step = 0
    @State private var states: [UUID: GoalFocus] = [:]
    @State private var capacity = CapacityModel.shared
    @State private var candidates: [UUID: FocusCandidate] = [:]

    private var active: [Goal] { goals.filter { $0.status == .active } }
    private var load: Int { CapacityModel.load(active, states: states) }
    private func count(_ s: GoalFocus) -> Int { active.filter { states[$0.id] == s }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch step {
            case 0: intro
            case 1: pick
            default: done
            }
        }
        .foregroundStyle(Glow.ink)
        .background(Glow.paper.ignoresSafeArea())
        .animation(.snappy, value: step)
        .onAppear {
            capacity.refresh()
            for g in active { candidates[g.id] = g.focusCandidate() }
            states = Dictionary(active.map { ($0.id, $0.isCritical ? GoalFocus.alwaysOn : .focus) }, uniquingKeysWith: { a, _ in a })
        }
    }

    // MARK: 1 · The problem

    private var intro: some View {
        let behind = active.filter { candidates[$0.id]?.isBehind == true }.count
        let allFocus = Dictionary(active.map { ($0.id, $0.isCritical ? GoalFocus.alwaysOn : .focus) }, uniquingKeysWith: { a, _ in a })
        return VStack(alignment: .leading, spacing: 0) {
            header(eyebrow: "YOUR GOALS", title: "\(active.count) goals. \(behind) \(behind == 1 ? "is" : "are") behind.")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(CapacityModel.load(active, states: allFocus) > capacity.freeMinutes
                         ? "That's not a willpower problem. Together they need more time than your week had."
                         : "They fit in your week for now. Fewer priorities still make the ones that matter stand out.")
                        .font(Glow.body(15, weight: .regular)).foregroundStyle(Glow.inkSoft)
                    CapacityMeter(load: CapacityModel.load(active, states: allFocus), free: capacity.freeMinutes,
                                  freeLabel: capacity.freeLabel, everything: true)
                        .padding(16).glowCard(radius: 18)
                    Text("Pick a few \(Text("priorities").fontWeight(.heavy)) for this week. The rest show up \(Text("when there's time").fontWeight(.heavy)), without reminders or catch-up. Anything you've drifted from can be \(Text("paused").fontWeight(.heavy)).")
                        .font(Glow.body(14, weight: .regular))
                    VStack(spacing: 0) {
                        ForEach([GoalFocus.focus, .tickingOver, .resting], id: \.self) { s in
                            HStack(spacing: 10) {
                                FocusPill(state: s, interactive: false)
                                Text(s.detail).font(Glow.body(13, weight: .regular)).foregroundStyle(Glow.inkSoft)
                                Spacer()
                            }
                            .padding(.vertical, 10)
                            .overlay(alignment: .top) { Rectangle().fill(Glow.hairline).frame(height: 1) }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
            }
            VStack(spacing: 12) {
                cta("Suggest priorities", sunset: true) {
                    let c = active.compactMap { candidates[$0.id] }
                    states = FocusPlanner.suggest(c, freeMinutes: capacity.freeMinutes)
                    step = 1
                }
                Button("Not now") {
                    FocusStore.shared.triageDone = true
                    onDone()
                }
                .font(Glow.body(13, weight: .bold)).foregroundStyle(Glow.inkSoft)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
    }

    // MARK: 2 · This week's focus

    private var pick: some View {
        VStack(alignment: .leading, spacing: 0) {
            header(eyebrow: "SUGGESTED · TAP A LABEL TO MOVE IT", title: "This week's priorities")
            CapacityMeter(load: load, free: capacity.freeMinutes, freeLabel: capacity.freeLabel, compact: true)
                .padding(14).glowCard(radius: 18)
                .padding(.horizontal, 20).padding(.top, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach([GoalFocus.alwaysOn, .focus, .tickingOver, .resting], id: \.self) { s in
                        let list = active.filter { states[$0.id] == s }
                        if !list.isEmpty {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("\(s.label.uppercased()) · \(list.count)")
                                        .font(Glow.label(10.5)).tracking(1.3)
                                        .foregroundStyle(s == .alwaysOn ? Glow.bad : s == .resting ? Glow.inkDim : s == .focus ? Glow.ink : Glow.inkSoft)
                                    if s == .focus && list.count > 5 {
                                        Text("more than 5 rarely sticks").font(Glow.body(11.5, weight: .bold)).foregroundStyle(Color(glowHex: 0xB7791F))
                                    }
                                }
                                .padding(.bottom, 2)
                                ForEach(list, id: \.id) { g in row(g, state: s) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            cta("Use these · \(count(.focus)) \(count(.focus) == 1 ? "priority" : "priorities")") { step = 2 }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Glow.paper)
                .overlay(alignment: .top) { Rectangle().fill(Glow.hairline).frame(height: 1) }
        }
    }

    private func row(_ g: Goal, state: GoalFocus) -> some View {
        HStack(spacing: 12) {
            GlowGlyphTile(symbol: g.glowSymbol, theme: g.glowTheme, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(g.title).font(Glow.body(14.5, weight: .heavy)).lineLimit(1)
                Text(candidates[g.id].map { FocusPlanner.reason($0, state) } ?? "")
                    .font(Glow.body(11.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
            }
            Spacer()
            if state == .alwaysOn {
                FocusPill(state: state, interactive: false)
            } else {
                Button {
                    withAnimation(.snappy) {
                        states[g.id] = state == .focus ? .tickingOver : state == .tickingOver ? .resting : .focus
                    }
                } label: { FocusPill(state: state) }
                .buttonStyle(.plain)
                .accessibilityLabel("\(state.label). Tap to move")
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Rectangle().fill(Glow.hairline).frame(height: 1) }
        .opacity(state == .resting ? 0.55 : 1)
    }

    // MARK: 3 · A week that fits

    private var done: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Image(systemName: "checkmark")
                .font(.system(size: 26, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(Glow.accent, in: Circle())
                .padding(.bottom, 20)
            Text("A week that fits.").font(Glow.heading(30)).tracking(-0.8)
            Text("\(Text("\(count(.focus))").foregroundStyle(Glow.ink).fontWeight(.heavy)) \(count(.focus) == 1 ? "priority leads" : "priorities lead") Today. \(Text("\(count(.tickingOver))").foregroundStyle(Glow.ink).fontWeight(.heavy)) for when there's time. \(Text("\(count(.resting))").foregroundStyle(Glow.ink).fontWeight(.heavy)) paused, with nothing lost.")
                .font(Glow.body(15, weight: .regular)).foregroundStyle(Glow.inkSoft)
                .padding(.top, 10)
            CapacityMeter(load: load, free: capacity.freeMinutes, freeLabel: capacity.freeLabel, compact: true)
                .padding(16).glowCard(radius: 18)
                .padding(.top, 20)
            Text("Priorities rotate in the Sunday review, so everything gets its turn over a month.")
                .font(Glow.body(13, weight: .regular)).foregroundStyle(Glow.inkSoft)
                .padding(.top, 16)
            Spacer()
            cta("Go to Today") {
                FocusStore.shared.apply(states.filter { $0.value != .alwaysOn })
                FocusStore.shared.triageDone = true
                onDone()
            }
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 12)
    }

    // MARK: Pieces

    private func header(eyebrow: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(eyebrow).font(Glow.label(10.5)).tracking(1.4).foregroundStyle(Glow.inkSoft)
            Text(title).font(Glow.heading(30)).tracking(-0.8).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 4)
    }

    private func cta(_ title: String, sunset: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(Glow.body(15, weight: .heavy)).tracking(0.4)
                .foregroundStyle(sunset ? .white : Glow.onInk)
                .frame(maxWidth: .infinity).frame(minHeight: 56)
                .background(sunset ? AnyShapeStyle(Glow.accent) : AnyShapeStyle(Glow.ink),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
