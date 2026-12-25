//
//  GoalsTabV2.swift
//  Momentum — v2 design
//
//  README §6.7. Segmented Goals | Moments.
//

import SwiftUI
import MomentumKit
import SwiftData

struct GoalsTabV2: View {
    let goals: [Goal]
    let todaySessions: [GoalSession]
    let activeSessionID: UUID?
    var onPlay: (GoalSession) -> Void
    var onOpen: (GoalSession) -> Void
    var onNewGoal: () -> Void
    /// Shared namespace for the row → detail zoom transition.
    var zoomNamespace: Namespace.ID? = nil
    /// Opens focus triage (README §18.3) from the meter's "Rebalance".
    var onRebalance: () -> Void = {}

    enum Segment: String, CaseIterable { case goals = "Goals", moments = "Moments" }
    @State private var segment: Segment = .goals
    @State private var store = MomentStore.shared
    @State private var editing: Moment?
    /// The moment whose detail screen is open (README: moment detail handoff).
    @State private var openMoment: MomentRoute?
    @State private var focus = FocusStore.shared
    @State private var capacity = CapacityModel.shared
    @State private var restingOpen = false
    @State private var stateSheetGoal: Goal?
    @State private var archivedOpen = false
    @State private var goalToDelete: Goal?
    /// How the goal list is grouped; remembered between launches.
    @AppStorage("GoalsTabSortV1") private var sortRaw = GoalSort.focus.rawValue
    private var sort: GoalSort { GoalSort(rawValue: sortRaw) ?? .focus }
    @Environment(\.modelContext) private var modelContext

    private var active: [Goal] {
        goals.filter { $0.status == .active }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    private var archived: [Goal] {
        goals.filter { $0.status == .archived }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(segment.rawValue).font(Glow.heading(32))
                    Spacer()
                    if segment == .goals && !active.isEmpty { sortMenu }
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
        .fullScreenCover(item: $editing) { moment in
            MomentBuilderView(moment: moment, goals: active,
                              isNew: !store.moments.contains { $0.id == moment.id }) { saved in
                store.upsert(saved)
            } onDelete: { id in
                store.delete(id)
            }
        }
        .navigationDestination(item: $openMoment) { route in
            MomentDetailView(momentID: route.id, goals: goals, todaySessions: todaySessions,
                             runningGoalID: todaySessions.first { $0.id == activeSessionID }?.goal?.id) { goal in
                if let session = todaySessions.first(where: { $0.goal?.id == goal.id }) { onPlay(session) }
            }
        }
        .sheet(item: $stateSheetGoal) { goal in
            FocusStateSheet(goal: goal, goals: active, freeMinutes: capacity.freeMinutes) { state in
                focus.set(state, for: goal.id, seed: active)
                stateSheetGoal = nil
            }
            .presentationDetents([.height(390)])
            .presentationDragIndicator(.visible)
        }
        .task {
            store.migrateIfNeeded(goals: goals)
            capacity.refresh()
        }
    }

    // MARK: Goals

    /// README §18.4 — the capacity meter, then sections by focus state.
    private var goalsList: some View {
        // Each status scans the goal's history — work them out once.
        let statuses = Dictionary(active.map { ($0.id, $0.cardStatus()) }, uniquingKeysWith: { a, _ in a })
        let states = Dictionary(active.map { ($0.id, $0.focusState) }, uniquingKeysWith: { a, _ in a })
        let load = CapacityModel.load(active, states: states)
        return VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                CapacityMeter(load: load, free: capacity.freeMinutes, freeLabel: capacity.freeLabel, compact: true)
                if active.count > 1 {
                    Button(action: onRebalance) {
                        Text("Rebalance").font(Glow.body(12.5, weight: .heavy)).foregroundStyle(Glow.ink)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .overlay(Capsule().strokeBorder(Glow.inkDim, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .glowCard(radius: 18)

            switch sort {
            case .focus:
                ForEach([GoalFocus.alwaysOn, .focus, .tickingOver, .resting], id: \.self) { state in
                    let list = active.filter { states[$0.id] == state }
                    if !list.isEmpty {
                        section(state, list: list, statuses: statuses)
                    }
                }
            case .theme:
                // Within a theme: always on, focus, ticking over, resting — then A–Z.
                let byTheme = Dictionary(grouping: active, by: \.glowTheme)
                ForEach(GlowTheme.allCases) { theme in
                    if let list = byTheme[theme] {
                        let ordered = list.sorted { (Self.focusOrder(states[$0.id]), $0.title.lowercased())
                                                    < (Self.focusOrder(states[$1.id]), $1.title.lowercased()) }
                        themeSection(theme, list: ordered, states: states, statuses: statuses)
                    }
                }
            case .alphabetical:
                plainSection(active, states: states, statuses: statuses)
            }

            if !archived.isEmpty { archivedSection }
        }
        .confirmationDialog("Delete “\(goalToDelete?.title ?? "")”?",
                            isPresented: Binding(get: { goalToDelete != nil }, set: { if !$0 { goalToDelete = nil } }),
                            titleVisibility: .visible, presenting: goalToDelete) { goal in
            Button("Delete goal and its history", role: .destructive) {
                withAnimation { GoalManager.delete(goal, from: modelContext) }
                goalToDelete = nil
            }
            if goal.status != .archived {
                Button("Archive instead") { setArchived(goal, true) }
            }
        } message: { _ in
            Text("This removes every session logged for it and can't be undone. Archiving hides it and keeps the history.")
        }
    }

    // MARK: Archive

    private func setArchived(_ goal: Goal, _ archive: Bool) {
        guard (goal.status == .archived) != archive else { return }
        withAnimation(.snappy) { GoalManager.toggleArchive(goal, context: modelContext) }
        goalToDelete = nil
        guard archive else { return }
        let context = modelContext
        ToastConfig.post("“\(goal.title)” archived") {
            guard goal.status == .archived else { return }
            withAnimation(.snappy) { GoalManager.toggleArchive(goal, context: context) }
        }
    }

    /// Archived goals: off Today and out of the numbers, history kept. Collapsed by default.
    private var archivedSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.snappy) { archivedOpen.toggle() } } label: {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Text("Archived"))\(Text(" · \(archived.count)").foregroundStyle(Glow.inkSoft).fontWeight(.semibold))")
                            .font(Glow.body(15, weight: .heavy))
                        Text("Off Today and your numbers. History kept.").font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                    }
                    Spacer()
                    Image(systemName: archivedOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .bold)).foregroundStyle(Glow.inkSoft)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.bottom, archivedOpen ? 4 : 0)

            if archivedOpen {
                ForEach(archived, id: \.id) { goal in
                    HStack(spacing: 12) {
                        GlowGlyphTile(symbol: goal.glowSymbol, theme: goal.glowTheme, size: 38)
                        Text(goal.title).font(Glow.heading(15)).lineLimit(2)
                        Spacer(minLength: 0)
                        Button { setArchived(goal, false) } label: {
                            Text("Restore").font(Glow.body(12.5, weight: .heavy)).foregroundStyle(Glow.ink)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .overlay(Capsule().strokeBorder(Glow.inkDim, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 11)
                    .overlay(alignment: .top) { Rectangle().fill(Glow.hairline).frame(height: 1) }
                    .opacity(0.8)
                    .contentShape(Rectangle())
                    .contextMenu {
                        Button("Restore", systemImage: "arrow.uturn.backward") { setArchived(goal, false) }
                        Button("Delete", systemImage: "trash", role: .destructive) { goalToDelete = goal }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, archivedOpen ? 6 : 12)
        .glowCard(radius: 18)
    }

    // MARK: Sort

    private var sortMenu: some View {
        Menu {
            Picker("Group by", selection: $sortRaw) {
                ForEach(GoalSort.allCases) { option in
                    Label(option.label, systemImage: option.symbol).tag(option.rawValue)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Glow.ink)
                .frame(width: 42, height: 42)
                .background(Glow.card, in: Circle())
                .shadow(color: Glow.cardShadow, radius: 3, y: 1)
        }
        .accessibilityLabel("Group goals by \(sort.label.lowercased())")
    }

    private static func focusOrder(_ state: GoalFocus?) -> Int {
        switch state ?? .focus {
        case .alwaysOn: 0
        case .focus: 1
        case .tickingOver: 2
        case .resting: 3
        }
    }

    /// One theme's goals; each row keeps its focus pill.
    private func themeSection(_ theme: GlowTheme, list: [Goal], states: [UUID: GoalFocus],
                              statuses: [UUID: GoalCardStatus]) -> some View {
        let weekly = list.filter { states[$0.id] == .focus }.reduce(0) { $0 + $1.weeklyTargetMinutes }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: theme.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(theme.ink)
                    .frame(width: 26, height: 26)
                    .background(theme.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text("\(Text(theme.displayName))\(Text(" · \(list.count)").foregroundStyle(Glow.inkSoft).fontWeight(.semibold))")
                    .font(Glow.body(15, weight: .heavy))
                Spacer()
                if weekly > 0 {
                    Text("\(CapacityModel.format(weekly))/wk")
                        .font(Glow.body(12, weight: .heavy)).foregroundStyle(Glow.inkSoft)
                }
            }
            .padding(.bottom, 6)
            ForEach(list, id: \.id) { goal in
                goalRow(goal, state: states[goal.id] ?? .focus, status: statuses[goal.id] ?? goal.cardStatus())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .glowCard(radius: 18)
    }

    /// Every active goal, A–Z, in one card.
    private func plainSection(_ list: [Goal], states: [UUID: GoalFocus], statuses: [UUID: GoalCardStatus]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(Text("All goals"))\(Text(" · \(list.count)").foregroundStyle(Glow.inkSoft).fontWeight(.semibold))")
                .font(Glow.body(15, weight: .heavy))
                .padding(.bottom, 6)
            ForEach(list, id: \.id) { goal in
                goalRow(goal, state: states[goal.id] ?? .focus, status: statuses[goal.id] ?? goal.cardStatus())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard(radius: 18)
    }

    private func section(_ state: GoalFocus, list: [Goal], statuses: [UUID: GoalCardStatus]) -> some View {
        let collapsible = state == .resting
        let open = !collapsible || restingOpen
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if collapsible { withAnimation(.snappy) { restingOpen.toggle() } }
            } label: {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Text(state.label))\(Text(" · \(list.count)").foregroundStyle(Glow.inkSoft).fontWeight(.semibold))")
                            .font(Glow.body(15, weight: .heavy))
                        Text(state.detail).font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                    }
                    Spacer()
                    if state == .focus {
                        Text("\(CapacityModel.format(list.reduce(0) { $0 + $1.weeklyTargetMinutes }))/wk")
                            .font(Glow.body(12, weight: .heavy)).foregroundStyle(Glow.inkSoft)
                    }
                    if collapsible {
                        Image(systemName: open ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(Glow.inkSoft)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(collapsible)
            .padding(.bottom, open ? 4 : 0)

            if open {
                ForEach(list, id: \.id) { goal in
                    goalRow(goal, state: state, status: statuses[goal.id] ?? goal.cardStatus(), showsState: false)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, open ? 6 : 12)
        .glowCard(radius: 18)
    }

    /// Priority is the normal state, so only the other two are labelled, and not under
    /// a heading that already says it.
    private func goalRow(_ goal: Goal, state: GoalFocus, status: GoalCardStatus, showsState: Bool = true) -> some View {
        let session = todaySessions.first { $0.goal?.id == goal.id }
        let progress: String = switch state {
        case .alwaysOn, .focus: status.line + ((goal.intervalLists?.isEmpty == false && !status.isBehind) ? " · intervals" : "")
        case .tickingOver: goal.isOpportunistic ? "\(goal.tickingOverLine()) · when it fits" : goal.tickingOverLine()
        case .resting: "Last: \(goal.daysSinceLastSession())d ago"
        }
        return HStack(spacing: 12) {
            GlowGlyphTile(symbol: goal.glowSymbol, theme: goal.glowTheme, size: 38)
            VStack(alignment: .leading, spacing: 5) {
                Text(goal.title).font(Glow.heading(15)).lineLimit(2)
                FittingRow {
                    if state == .alwaysOn {
                        if showsState { FocusPill(state: .alwaysOn, interactive: false) }
                    } else if state != .focus, showsState {
                        Button { stateSheetGoal = goal } label: { FocusPill(state: state) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(state.label). Change priority")
                    }
                    Text(progress).font(Glow.body(12)).foregroundStyle(Glow.inkSoft).lineLimit(1)
                    if state == .focus && status.isBehind {
                        Text("CATCH UP").font(Glow.label(8.5)).tracking(0.8)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .foregroundStyle(Glow.onInk)
                            .background(Glow.bad, in: Capsule())
                            .fixedSize()
                    }
                }
                if state == .focus && status.hasPace {
                    GlowPaceBar(fraction: status.fraction, track: Glow.paper2, fill: goal.glowTheme.accent, height: 4)
                }
            }
            Spacer(minLength: 0)
            if let session, state != .resting {
                GlowPlayButton(theme: goal.glowTheme, style: .gradient, size: 40,
                               isRunning: session.id == activeSessionID,
                               isTick: status.isTick, progress: state == .focus || state == .alwaysOn ? status.fraction : nil) { onPlay(session) }
            }
        }
        .padding(.vertical, 11)
        .overlay(alignment: .top) { Rectangle().fill(Glow.hairline).frame(height: 1) }
        .opacity(state == .resting ? 0.55 : 1)
        .glowZoomSource(id: session?.id ?? goal.id, in: zoomNamespace, radius: 16)
        .contentShape(Rectangle())
        .onTapGesture { if let session { onOpen(session) } }
        .contextMenu {
            if state != .alwaysOn {
                Button("Change priority", systemImage: "flag") { stateSheetGoal = goal }
            }
            Button("Archive", systemImage: "archivebox") { setArchived(goal, true) }
                .disabled(session?.id == activeSessionID)
            Button("Delete", systemImage: "trash", role: .destructive) { goalToDelete = goal }
                .disabled(session?.id == activeSessionID)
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
                           onEdit: { openMoment = MomentRoute(id: moment.id) })
            }

            Button { editing = Moment(name: "", conditions: []) } label: {
                Label("New moment", systemImage: "plus")
                    .font(Glow.body(14, weight: .heavy))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(Glow.ink)
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Glow.inkDim, style: StrokeStyle(lineWidth: 1.5, dash: [5])))
            }
            .buttonStyle(.plain)

            FocusImportCard(moments: store.moments) { editing = $0 }
        }
    }
}

/// Makes a moment from a Focus mode. iOS doesn't let apps list Focus modes or see which
/// one is on; each Focus has to be given Momentum's filter once, so the card says how.
private struct FocusImportCard: View {
    let moments: [Moment]
    var onImport: (Moment) -> Void

    private var available: [MomentFocus] {
        MomentFocus.allCases.filter { focus in
            !moments.contains { $0.conditions.contains { condition in
                switch condition {
                case .focus(let f): f == focus
                case .focuses(let fs): fs.contains(focus)
                default: false
                }
            } }
        }
    }

    var body: some View {
        let connected = FocusFilterStore.shared.connectedFocuses
        VStack(alignment: .leading, spacing: 10) {
            Text("FROM YOUR FOCUS MODES").font(Glow.label(9.5)).tracking(1.3).foregroundStyle(Glow.inkSoft)
            if !available.isEmpty {
                FlowLayoutV2(spacing: 6) {
                    ForEach(available, id: \.self) { focus in
                        Button { onImport(Self.moment(for: focus)) } label: {
                            GlowChip(text: focus.displayName, systemImage: "plus", background: Glow.paper)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("New moment for \(focus.displayName) Focus")
                    }
                }
            }
            Text("To let Momentum know when a Focus is on, open iOS Settings → Focus, choose one, then Add Filter → Momentum.")
                .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
            if !connected.isEmpty {
                Label("Connected: \(connected.map(\.displayName).joined(separator: ", "))", systemImage: "checkmark")
                    .font(Glow.body(12, weight: .bold)).foregroundStyle(Glow.good)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard()
    }

    static func moment(for focus: MomentFocus) -> Moment {
        let themes: Set<MomentTheme> = switch focus {
        case .work: [.focus]
        case .fitness: [.move]
        case .reading: [.learn]
        case .personal: [.create, .side]
        case .sleep: [.meditate]
        }
        return Moment(name: "\(focus.displayName) Focus", conditions: [.focus(focus)], includedThemes: themes)
    }
}

struct MomentRoute: Identifiable, Hashable {
    let id: UUID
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
                            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Glow.card, lineWidth: 2))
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
        case .place, .places: "LOCATION"
        case .timeWindow, .timeWindows: "TIME OF DAY"
        case .weather, .weathers: "WEATHER"
        case .freeGap, .afterMeetingEnds: "CALENDAR"
        case .wfhDay: "WORK FROM HOME"
        case .focus, .focuses: "FOCUS"
        case .ringsBelow: "ACTIVITY"
        case .mood, .moods: "HOW YOU FEEL"
        case .beforeBedtime: "WIND DOWN"
        case .afterGoalCompleted, .afterGoalProgress: "AFTER A GOAL"
        case .duringGoal: "DURING A GOAL"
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


// MARK: - Priority sheet (README §18.4)

/// How much a goal matters right now, and what that asks of the week.
struct FocusStateSheet: View {
    let goal: Goal
    let goals: [Goal]
    let freeMinutes: Int
    var onPick: (GoalFocus) -> Void

    var body: some View {
        let current = goal.focusState
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                GlowGlyphTile(symbol: goal.glowSymbol, theme: goal.glowTheme, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(goal.title).font(Glow.body(13, weight: .bold)).foregroundStyle(Glow.inkSoft).lineLimit(1)
                    Text("How much does this matter right now?").font(Glow.heading(17))
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .padding(.bottom, 6)
            ForEach([GoalFocus.focus, .tickingOver, .resting], id: \.self) { state in
                Button { onPick(state) } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(state.label).font(Glow.body(15, weight: .heavy)).foregroundStyle(Glow.ink)
                            Text(state.detail).font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                        }
                        Spacer()
                        if current == state {
                            Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy))
                                .foregroundStyle(goal.glowTheme.accent)
                        }
                    }
                    .padding(12)
                    .background(current == state ? goal.glowTheme.tint : Glow.card,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(current == state ? .isSelected : [])
            }
            if let effect {
                Text(effect).font(Glow.body(12.5)).foregroundStyle(Glow.inkSoft)
                    .padding(.horizontal, 4).padding(.top, 4)
            }
        }
        .foregroundStyle(Glow.ink)
        .padding(18)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Glow.paper.ignoresSafeArea())
    }

    /// What moving it would do to the week. Nothing for goals with no weekly time.
    private var effect: String? {
        let minutes = goal.weeklyTargetMinutes
        guard minutes > 0 else { return nil }
        let time = CapacityModel.format(minutes)
        if goal.focusState == .focus { return "Moving it out of Priority frees up \(time) a week." }
        let total = CapacityModel.load(goals) + minutes
        return "Making it a priority adds \(time) a week."
            + (total > freeMinutes ? " That's \(CapacityModel.format(total - freeMinutes)) more than you have." : "")
    }
}

/// How the Goals tab groups its list.
enum GoalSort: String, CaseIterable, Identifiable {
    case focus, theme, alphabetical
    var id: String { rawValue }

    var label: String {
        switch self {
        case .focus: "Priority"
        case .theme: "Theme"
        case .alphabetical: "A–Z"
        }
    }

    var symbol: String {
        switch self {
        case .focus: "flag"
        case .theme: "circle.grid.2x2"
        case .alphabetical: "textformat"
        }
    }
}
