//
//  IntervalRoutineScreen.swift
//  Momentum — v2 design
//
//  The interval routine, pushed from the goal editor's session card. Kept to the
//  essentials: the timeline, the steps, and one "Add step" menu. Templates live in
//  the top bar and only show up front when the routine is empty.
//

import SwiftUI
import MomentumKit

struct IntervalRoutineScreen: View {
    @Binding var items: [IntervalItem]
    let theme: GlowTheme
    let goalTitle: String

    @Environment(\.dismiss) private var dismiss
    @State private var editing: IntervalItem.Path?

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if items.isEmpty {
                        templatesCard
                    } else {
                        summary
                        stepCards
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .background(Glow.paper.ignoresSafeArea())
        .overlay { stepOverlay }
        .toolbar(.hidden, for: .navigationBar)
        .foregroundStyle(Glow.ink)
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            circleButton("chevron.left", label: "Back") { dismiss() }
            Spacer()
            VStack(spacing: 1) {
                Text("ROUTINE").font(Glow.label(10)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                Text(goalTitle.isEmpty ? "Untitled" : goalTitle).font(Glow.body(15, weight: .heavy)).lineLimit(1)
            }
            Spacer()
            Menu {
                Section("Replace with a template") {
                    ForEach(IntervalTemplates.all, id: \.name) { template in
                        Button(template.name) { apply(template.name) }
                    }
                }
            } label: {
                Image(systemName: "square.grid.2x2").font(.system(size: 14, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(Glow.card, in: Circle())
            }
            .accessibilityLabel("Templates")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func circleButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .bold))
                .frame(width: 38, height: 38)
                .background(Glow.card, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Summary

    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            IntervalTimeline(items: items, theme: theme)
            Text(summaryText).font(Glow.body(13, weight: .regular)).foregroundStyle(Glow.inkSoft)
        }
        .padding(16)
        .glowCard(radius: 18)
    }

    private var summaryText: AttributedString {
        let steps = IntervalItem.expand(items).count
        let total = IntervalItem.totalSeconds(items)
        var s = "**\(steps)** step\(steps == 1 ? "" : "s")"
        if total > 0 { s += " · **\(EditorFormat.minutes(max(1, Int((Double(total) / 60).rounded()))))**" }
        return (try? AttributedString(markdown: s)) ?? AttributedString(s)
    }

    // MARK: Steps

    /// One card per step; a repeat block is a card holding its own steps.
    private var stepCards: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                switch item {
                case .step(let step):
                    IntervalStepRow(step: step, theme: theme, divider: false) { edit(.init(item: i, step: nil)) }
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .glowCard(radius: 16)
                case .group(let times, let steps):
                    group(index: i, times: times, steps: steps)
                }
            }
            addMenu { add($0) } label: {
                Label("Add step", systemImage: "plus")
                    .font(Glow.body(13, weight: .heavy))
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .background(theme.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(theme.accent)
            }
            Text("Timed steps move on by themselves; counted steps wait for you. Tap a step to repeat it.")
                .font(Glow.body(11.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
                .padding(.horizontal, 4)
        }
    }

    private func group(index i: Int, times: Int, steps: [IntervalStep]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "repeat").font(.system(size: 12, weight: .heavy)).foregroundStyle(theme.accent)
                Text("REPEAT").font(Glow.label(10.5)).tracking(1.2).foregroundStyle(theme.accent)
                Spacer()
                miniButton("minus", label: "Fewer repeats") { setTimes(i, max(2, times - 1)) }
                Text("× \(times)").font(Glow.body(15, weight: .heavy)).frame(minWidth: 30)
                    .contentTransition(.numericText())
                miniButton("plus", label: "More repeats") { setTimes(i, min(20, times + 1)) }
            }
            .padding(.bottom, 2)
            ForEach(Array(steps.enumerated()), id: \.offset) { j, step in
                IntervalStepRow(step: step, theme: theme, divider: false) { edit(.init(item: i, step: j)) }
                    .padding(.horizontal, 12).padding(.vertical, 3)
                    .background(Glow.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            addMenu { appendToGroup(i, $0) } label: {
                Text("+ Add to repeat").font(Glow.body(12, weight: .heavy)).foregroundStyle(theme.accent)
            }
            .padding(.top, 4)
        }
        .padding(14)
        .glowCard(radius: 18)
    }

    // MARK: Adding

    /// Repeating is a setting on each step now; `repeatBlock` only appears in older routines' groups.
    private enum NewStep: CaseIterable {
        case timed, counted, rest, repeatBlock

        var title: String {
            switch self {
            case .timed: "Timed step"
            case .counted: "Counted step"
            case .rest: "Rest"
            case .repeatBlock: "Repeat block"
            }
        }

        var symbol: String {
            switch self {
            case .timed: "timer"
            case .counted: "number"
            case .rest: "pause.circle"
            case .repeatBlock: "repeat"
            }
        }
    }

    private func addMenu<L: View>(_ pick: @escaping (NewStep) -> Void,
                                  @ViewBuilder label: () -> L) -> some View {
        Menu {
            ForEach(NewStep.allCases.filter { $0 != .repeatBlock }, id: \.self) { kind in
                Button { pick(kind) } label: { Label(kind.title, systemImage: kind.symbol) }
            }
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }

    private func add(_ kind: NewStep) {
        withAnimation(.snappy) {
            switch kind {
            case .timed: items.append(.step(.timed("Step", 120)))
            case .counted: items.append(.step(.counter("Exercise", "10")))
            case .rest: items.append(.step(.timed("Rest", 60, .rest)))
            case .repeatBlock: items.append(.group(times: 3, steps: [.timed("Effort", 60), .timed("Recover", 60, .rest)]))
            }
        }
    }

    private func appendToGroup(_ i: Int, _ kind: NewStep) {
        guard case .group(let times, var steps) = items[i] else { return }
        switch kind {
        case .timed: steps.append(.timed("Step", 30))
        case .counted: steps.append(.counter("Exercise", "10"))
        case .rest, .repeatBlock: steps.append(.timed("Rest", 15, .rest))
        }
        withAnimation(.snappy) { items[i] = .group(times: times, steps: steps) }
    }

    private func setTimes(_ i: Int, _ times: Int) {
        guard case .group(_, let steps) = items[i] else { return }
        withAnimation(.snappy) { items[i] = .group(times: times, steps: steps) }
    }

    private func miniButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .heavy))
                .foregroundStyle(theme.accent)
                .frame(width: 28, height: 28)
                .background(theme.tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Templates (empty routine)

    private var templatesCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("START FROM A TEMPLATE").font(Glow.label(10.5)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                .padding(.bottom, 4)
            ForEach(IntervalTemplates.all, id: \.name) { template in
                EditorChoiceRow(title: template.name, subtitle: IntervalItem.summary(template.items),
                                selected: false, theme: theme) { apply(template.name) }
            }
            addMenu { add($0) } label: {
                Text("Or build your own").font(Glow.body(13, weight: .heavy)).foregroundStyle(theme.accent)
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
            }
        }
        .padding(16)
        .glowCard(radius: 18)
    }

    private func apply(_ template: String) {
        withAnimation(.snappy) { items = IntervalTemplates.items(named: template) }
    }

    // MARK: Step editor

    private func edit(_ path: IntervalItem.Path) {
        withAnimation(.spring(duration: 0.35, bounce: 0.1)) { editing = path }
    }

    private func closeStep() {
        withAnimation(.spring(duration: 0.3, bounce: 0)) { editing = nil }
    }

    private var stepOverlay: some View {
        ZStack(alignment: .bottom) {
            if editing != nil {
                Color(red: 20 / 255, green: 16 / 255, blue: 12 / 255).opacity(0.32)
                    .ignoresSafeArea()
                    .onTapGesture(perform: closeStep)
                    .transition(.opacity)
            }
            if let editing {
                EditorSheetPanel(title: stepTitle(editing), onDone: closeStep) {
                    StepSheet(items: $items, path: editing, theme: theme, close: closeStep)
                }
                .transition(.move(edge: .bottom))
            }
        }
    }

    private func stepTitle(_ path: IntervalItem.Path) -> String {
        IntervalItem.step(at: path, in: items).map { $0.name.isEmpty ? "Step" : $0.name } ?? "Step"
    }
}

/// The routine on the goal editor's session card: a glance, and a way in.
struct IntervalRoutineSummary: View {
    let items: [IntervalItem]
    let theme: GlowTheme
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                IntervalTimeline(items: items, theme: theme, height: 14)
                HStack(spacing: 8) {
                    Text(items.isEmpty ? "No steps yet" : IntervalItem.summary(items))
                        .font(Glow.body(13, weight: .heavy))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Text("Edit").font(Glow.body(13, weight: .heavy)).foregroundStyle(theme.accent)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Glow.inkDim)
                }
            }
            .padding(12)
            .background(Glow.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
        .accessibilityLabel("Routine: \(IntervalItem.summary(items)). Edit")
    }
}
