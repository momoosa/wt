//
//  GoalsTabV2.swift
//  Momentum — v2 design
//
//  README §6.7. Segmented Goals | Moments.
//

import SwiftUI
import MomentumKit

struct GoalsTabV2: View {
    let goals: [Goal]
    let todaySessions: [GoalSession]
    let activeSessionID: UUID?
    var onPlay: (GoalSession) -> Void
    var onOpen: (GoalSession) -> Void
    var onNewGoal: () -> Void

    enum Segment: String, CaseIterable { case goals = "Goals", moments = "Moments" }
    @State private var segment: Segment = .goals
    @State private var store = MomentStore.shared
    @State private var editing: Moment?

    private var active: [Goal] {
        goals.filter { $0.status == .active }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(segment.rawValue).font(Glow.heading(32))
                    Spacer()
                    Button(action: segment == .goals ? onNewGoal : { editing = Moment(name: "", conditions: []) }) {
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .black))
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(Glow.accent, in: Circle())
                    }
                    .accessibilityLabel(segment == .goals ? "New goal" : "New moment")
                }
                .padding(.top, 8)

                Picker("Show", selection: $segment) {
                    ForEach(Segment.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if segment == .goals { goalsList } else { momentsList }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 30)
        }
        .background(Glow.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $editing) { moment in
            NavigationStack {
                MomentEditorView(moment: moment, goals: active) { saved in
                    store.upsert(saved)
                    editing = nil
                } onDelete: { id in
                    store.delete(id)
                    editing = nil
                }
            }
        }
        .task { store.migrateIfNeeded(goals: goals) }
    }

    // MARK: Goals

    private var goalsList: some View {
        let paces = active.map { $0.weeklyPace() }
        let done = paces.reduce(0) { $0 + ($1.unit.isTimeBased ? $1.done : 0) }
        let onTarget = paces.filter { $0.fraction >= 1 }.count
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                summaryTile("This week", WeeklyPace.format(done, unit: .seconds))
                summaryTile("Targets met", "\(onTarget) of \(active.count)")
                summaryTile("Active", "\(active.count)")
            }
            ForEach(Array(zip(active, paces)), id: \.0.id) { pair in
                let goal = pair.0
                let pace = pair.1
                let session = todaySessions.first { $0.goal?.id == goal.id }
                HStack(spacing: 12) {
                    GlowGlyphTile(symbol: goal.glowSymbol, theme: goal.glowTheme, size: 40)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(goal.title).font(Glow.heading(15)).lineLimit(1)
                            Text(pace.isBehind ? "BEHIND" : "ON PACE")
                                .font(Glow.label(8.5)).tracking(0.8)
                                .padding(.horizontal, 5).padding(.vertical, 2)
                                .foregroundStyle(pace.isBehind ? .white : goal.glowTheme.ink)
                                .background(pace.isBehind ? Glow.bad : goal.glowTheme.tint, in: Capsule())
                        }
                        Text(pace.summary + ((goal.intervalLists?.isEmpty == false) ? " · intervals" : ""))
                            .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                        GlowPaceBar(fraction: pace.fraction, track: Glow.paper2, fill: goal.glowTheme.ink, height: 5)
                    }
                    if let session {
                        GlowPlayButton(theme: goal.glowTheme, style: .gradient, size: 40,
                                       isRunning: session.id == activeSessionID) { onPlay(session) }
                    }
                }
                .padding(14)
                .glowCard(radius: 16)
                .contentShape(Rectangle())
                .onTapGesture { if let session { onOpen(session) } }
            }
        }
    }

    private func summaryTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased()).font(Glow.label(9)).tracking(1.1).foregroundStyle(Glow.inkSoft)
            Text(value).font(Glow.heading(18)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard(radius: 14)
    }

    // MARK: Moments

    private var momentsList: some View {
        VStack(spacing: 10) {
            Text("Moments decide when goals show up. Add whole themes or single goals.")
                .font(Glow.body(13)).foregroundStyle(Glow.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)

            ForEach(store.moments) { moment in
                MomentCard(moment: moment, goals: active,
                           onToggle: { store.setEnabled(moment.id, $0) },
                           onEdit: { editing = moment })
            }

            Button { editing = Moment(name: "", conditions: []) } label: {
                Label("New moment", systemImage: "plus")
                    .font(Glow.body(14, weight: .heavy))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(Glow.ink)
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Glow.inkDim, style: StrokeStyle(lineWidth: 1.5, dash: [5])))
            }
            .buttonStyle(.plain)
        }
    }
}

private struct MomentCard: View {
    let moment: Moment
    let goals: [Goal]
    var onToggle: (Bool) -> Void
    var onEdit: () -> Void

    private var members: [Goal] {
        goals.filter { moment.includes(goalID: $0.id, theme: $0.glowTheme.momentTheme) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(moment.conditions.first.map { typeLabel($0) } ?? "MOMENT")
                    .font(Glow.label(9.5)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                Spacer()
                Toggle("Enabled", isOn: Binding(get: { moment.isEnabled }, set: onToggle))
                    .labelsHidden()
            }
            Text(moment.name).font(Glow.heading(18))
            FlowChips(items: moment.conditions.map { ($0.symbol, $0.label) })

            let themeChips = moment.includedThemes.sorted { $0.rawValue < $1.rawValue }.map { t -> (String, String) in
                let count = goals.filter { $0.glowTheme.momentTheme == t && !moment.excludedGoals.contains($0.id) }.count
                return ("circle.grid.2x2", "All \(t.displayName) · \(count) goal\(count == 1 ? "" : "s")")
            }
            if !themeChips.isEmpty { FlowChips(items: themeChips, tinted: true) }

            if !members.isEmpty {
                HStack(spacing: -6) {
                    ForEach(members.prefix(3), id: \.id) { g in
                        GlowGlyphTile(symbol: g.glowSymbol, theme: g.glowTheme, size: 28)
                            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white, lineWidth: 2))
                    }
                    Text("  \(members.first?.title ?? "") first\(members.count > 3 ? " · +\(members.count - 3)" : "")")
                        .font(Glow.body(12, weight: .bold)).foregroundStyle(Glow.inkSoft)
                }
            }
        }
        .padding(16)
        .opacity(moment.isEnabled ? 1 : 0.55)
        .glowCard()
        .contentShape(Rectangle())
        .onTapGesture(perform: onEdit)
    }

    private func typeLabel(_ c: MomentCondition) -> String {
        switch c {
        case .place: "LOCATION"
        case .timeWindow: "TIME OF DAY"
        case .weather: "WEATHER"
        case .freeGap, .afterMeetingEnds: "CALENDAR"
        case .wfhDay: "WORK FROM HOME"
        case .focus: "FOCUS"
        case .ringsBelow: "ACTIVITY"
        case .mood: "HOW YOU FEEL"
        case .beforeBedtime: "WIND DOWN"
        case .afterGoalCompleted: "AFTER A GOAL"
        }
    }
}

struct FlowChips: View {
    let items: [(String, String)]
    var tinted = false

    var body: some View {
        FlowLayoutV2(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { item in
                GlowChip(text: item.element.1, systemImage: item.element.0,
                         background: tinted ? Glow.paper2 : Glow.paper)
            }
        }
    }
}

/// Simple wrapping layout for chips.
struct FlowLayoutV2: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > width, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
