//
//  GoalEditorV2View.swift
//  Momentum — v2 design
//
//  README §17 — goal editor v2 (create + edit). Prototype: Goal Editor v2.html /
//  goal-editor-v3.jsx. Describe it → a sentence builder with a rhythm token,
//  "If you miss one", moments + limits, the session (timer · intervals · tick),
//  extras, and a live "On Today" preview that rides above every picker sheet.
//

import SwiftUI
import SwiftData
import MomentumKit

/// Presented from ContentView (`v2.goalEditor`).
struct GoalEditorV2Request: Identifiable {
    let id = UUID()
    /// nil = create a new goal.
    let goal: Goal?
}

// MARK: - Flow (describe → editor)

struct GoalEditorV2Flow: View {
    let goal: Goal?
    let goals: [Goal]

    /// A new goal exists (uninserted) from the start, so a moment made from the
    /// editor can include it before it's saved.
    @State private var newGoal = Goal(title: "")
    @State private var described: (text: String, draft: GoalDraft)?
    @State private var pack: GoalPack?
    @State private var dirty = false

    var body: some View {
        Group {
            if let goal {
                GoalEditorV2View(goal: goal, isNew: false, prefilled: nil,
                                 initial: GoalEditorV2Saver.draft(for: goal, moments: MomentStore.shared.moments),
                                 goals: goals, dirty: $dirty)
            } else if let described {
                GoalEditorV2View(goal: newGoal, isNew: true, prefilled: described.text,
                                 initial: withDefaultFocus(described.draft), goals: goals, dirty: $dirty)
                    .transition(.move(edge: .trailing))
            } else if let pack {
                GoalPackV2View(pack: pack, goals: goals) {
                    withAnimation(.snappy) { self.pack = nil }
                }
                .transition(.move(edge: .trailing))
            } else {
                GoalDescribeV2View(goals: goals, onPack: { p in
                    withAnimation(.snappy) { pack = p }
                }) { text, draft in
                    withAnimation(.snappy) { described = (text, draft) }
                }
                .transition(.move(edge: .leading))
            }
        }
        .interactiveDismissDisabled(dirty || described != nil)
    }

    /// README §18.7 — new goals start in Focus if they fit, otherwise Ticking over.
    private func withDefaultFocus(_ draft: GoalDraft) -> GoalDraft {
        var d = draft
        d.focusState = FocusStore.shared.defaultState(weeklyMinutes: d.weeklyAskMinutes,
                                                      others: goals.filter { $0.status == .active })
        return d
    }
}

// MARK: - Describe it (README §17.10)

struct GoalDescribeV2View: View {
    let goals: [Goal]
    var onPack: (GoalPack) -> Void = { _ in }
    var onSetUp: (String, GoalDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    private var canSetUp: Bool { !text.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    EditorCloseButton { dismiss() }
                    Spacer()
                }
                .padding(.bottom, 14)

                Text("NEW GOAL").font(Glow.label(10.5)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                Text("What do you want to do more of?")
                    .font(Glow.heading(30)).tracking(-0.8)
                    .padding(.top, 4)
                Text("Say it however you'd say it. Momentum sets the rhythm — you check it.")
                    .font(Glow.body(14, weight: .regular)).foregroundStyle(Glow.inkSoft)
                    .padding(.top, 6)

                HStack(spacing: 8) {
                    TextField("e.g. Read most nights before bed", text: $text)
                        .font(Glow.body(17, weight: .bold))
                        .focused($focused)
                        .submitLabel(.go)
                        .onSubmit(setUp)
                    Button(action: setUp) {
                        Text("Set up")
                            .font(Glow.body(13, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 13).padding(.vertical, 9)
                            .background(canSetUp ? AnyShapeStyle(Glow.accent) : AnyShapeStyle(Glow.paper2),
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSetUp)
                }
                .padding(14)
                .glowCard(radius: 18)
                .padding(.top, 18)

                Text("OR START WITH A PACK").font(Glow.label(10.5)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                    .padding(.top, 22).padding(.bottom, 10)
                VStack(spacing: 8) {
                    ForEach(GoalPacks.all) { pack in
                        GoalPackCard(pack: pack) { focused = false; onPack(pack) }
                    }
                }

                Text("OR TRY ONE OF THESE").font(Glow.label(10.5)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                    .padding(.top, 22).padding(.bottom, 10)

                EditorFlowLayout(spacing: 6, lineSpacing: 8) {
                    ForEach(GoalDescriptionParser.examples, id: \.self) { example in
                        let draft = GoalDescriptionParser.parse(example, moments: MomentStore.shared.moments, goals: goals)
                        Button { onSetUp(example, draft) } label: {
                            HStack(spacing: 7) {
                                Image(systemName: draft.theme.symbol).font(.system(size: 12, weight: .bold))
                                Text(example).font(Glow.body(13, weight: .bold))
                            }
                            .foregroundStyle(draft.theme.accent)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(draft.theme.tint, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(Glow.ink)
        .background(Glow.paper.ignoresSafeArea())
        .onAppear { focused = true }
    }

    private func setUp() {
        guard canSetUp else { return }
        let said = text.trimmingCharacters(in: .whitespaces)
        onSetUp(said, GoalDescriptionParser.parse(said, moments: MomentStore.shared.moments, goals: goals))
    }
}

// MARK: - Editor

enum EditorSheet: Hashable, Identifiable {
    case name, theme, rhythm, count, measure, weekly, minutes, perWeek, perDay, spacing, time, session
    case intervals, step(IntervalItem.Path), moments, limits, link, healthMetric, metricTarget
    var id: Self { self }
}

struct GoalEditorV2View: View {
    let goal: Goal
    let isNew: Bool
    let prefilled: String?
    let initial: GoalDraft
    let goals: [Goal]
    @Binding var dirty: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var draft: GoalDraft
    @State private var sheet: EditorSheet?
    @State private var confirmDiscard = false
    @State private var newMoment: Moment?
    @State private var showPairedApps = false
    @State private var showRoutine = false
    @State private var store = MomentStore.shared

    init(goal: Goal, isNew: Bool, prefilled: String?, initial: GoalDraft, goals: [Goal], dirty: Binding<Bool>) {
        self.goal = goal
        self.isNew = isNew
        self.prefilled = prefilled
        self.initial = initial
        self.goals = goals
        _dirty = dirty
        _draft = State(initialValue: initial)
    }

    private var th: GlowTheme { draft.theme }

    var body: some View {
        NavigationStack {
            editor
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: $showRoutine) {
                    IntervalRoutineScreen(items: $draft.items, theme: th, goalTitle: draft.title)
                }
        }
    }

    private var editor: some View {
        ZStack(alignment: .bottom) {
            Glow.paper.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                ScrollView {
                    content
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .padding(.bottom, 220)
                }
                .scrollDismissesKeyboard(.interactively)
            }

            tray
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .overlay { sheetOverlay }
        .foregroundStyle(Glow.ink)
        .onChange(of: draft) { _, new in dirty = new != initial }
        .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
        .fullScreenCover(item: $newMoment) { moment in
            // README §19.1 — the builder slides up with this goal pre-included; each
            // saved moment (and each "Or another way") becomes a chip here.
            MomentBuilderView(moment: moment, goals: goals.filter { $0.status == .active } + (isNew ? [goal] : []),
                              theme: th, isNew: true) { saved in
                store.upsert(saved)
                draft.directMoments.insert(saved.id)
                draft.excludedMoments.remove(saved.id)
            }
        }
        .sheet(isPresented: $showPairedApps) {
            NavigationStack { PairedAppsView() }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            EditorCloseButton {
                if draft != initial { confirmDiscard = true } else { dismiss() }
            }
            Spacer()
            VStack(spacing: 1) {
                Text(isNew ? "NEW GOAL" : "EDIT GOAL").font(Glow.label(10)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                Text(draft.title.isEmpty ? "Untitled" : draft.title).font(Glow.body(15, weight: .heavy)).lineLimit(1)
            }
            Spacer()
            Color.clear.frame(width: 38, height: 38)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let prefilled {
                HStack(spacing: 8) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: 18, height: 18)
                        .background(Glow.accent, in: Circle())
                    Text("From “\(prefilled)” — tap anything to change it.")
                        .font(Glow.body(12.5, weight: .medium)).foregroundStyle(Glow.inkSoft)
                }
                .padding(.horizontal, 4)
                .padding(.top, 4)
            }

            EditorSectionLabel(n: 1, title: "Goal & rhythm")
            goalCard

            EditorSectionLabel(n: 2, title: "When it shows up") {
                Text("moments decide when").font(Glow.body(11.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
            }
            momentsCard

            EditorSectionLabel(n: 3, title: "The session")
            sessionCard

            EditorSectionLabel(n: 4, title: "This week") {
                Text("focus, not a limit").font(Glow.body(11.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
            }
            thisWeekCard

            EditorSectionLabel(n: 5, title: "Extras")
            extrasCard
        }
    }

    // MARK: ① Goal & rhythm

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { open(.theme) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: th.symbol)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(th.ink)
                            .frame(width: 26, height: 26)
                            .background(th.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Text(th.displayName).font(Glow.body(12.5, weight: .heavy))
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .heavy))
                    }
                    .foregroundStyle(th.accent)
                    .padding(.leading, 6).padding(.trailing, 10).padding(.vertical, 6)
                    .background(th.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Theme, \(th.displayName)")
                Text(isNew ? "theme · picked for you" : "theme")
                    .font(Glow.body(11.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
            }
            .padding(.bottom, 10)

            if draft.isMeasured {
                measuredSentence
            } else {
                EditorSentence(draft: draft, open: open)
                EditorSessionLine(draft: draft, open: open)
                missBox.padding(.top, 14)
            }

            HStack {
                Text(draft.weeklyLoad)
                Spacer()
                Text("No streaks — weekly view")
            }
            .font(Glow.body(12, weight: .regular))
            .foregroundStyle(Glow.inkSoft)
            .padding(.top, 10)
        }
        .padding(16)
        .glowCard(radius: 18)
    }

    /// Steps / calories: "6,000 steps a day, from Apple Health".
    private var measuredSentence: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button { open(.metricTarget) } label: {
                    Text("\(draft.metricTarget.formatted()) \(draft.metricUnit)")
                        .font(Glow.body(20, weight: .heavy))
                        .foregroundStyle(th.accent)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(th.tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                Text("a day").font(Glow.body(20, weight: .heavy))
            }
            Text("Counted from Apple Health (\(draft.healthMetric.displayName)). No timer — Today shows today's count.")
                .font(Glow.body(12.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
        }
    }

    private var missBox: some View {
        let line = draft.missLine
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: line.icon)
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(Glow.onInk)
                .frame(width: 24, height: 24)
                .background(line.critical ? Glow.bad : Glow.ink, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("IF YOU MISS ONE").font(Glow.label(9.5)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                Text(line.text).font(Glow.body(13, weight: .regular)).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(line.critical ? Glow.badTint : Glow.paper,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .animation(.snappy, value: line.critical)
    }

    // MARK: ② When it shows up

    private struct Membership: Identifiable {
        let moment: Moment
        let via: String?
        var id: UUID { moment.id }
    }

    private var memberships: [Membership] {
        let theme = th.momentTheme
        let stored = store.moments.filter { m in
            !draft.excludedMoments.contains(m.id)
                && (draft.directMoments.contains(m.id) || m.includedThemes.contains(theme))
        }.map { m in Membership(moment: m, via: draft.directMoments.contains(m.id) ? nil : "via \(th.displayName)") }
        let pending = draft.pendingMoments.filter { draft.directMoments.contains($0.id) }.map { Membership(moment: $0, via: nil) }
        return stored + pending
    }

    private func isIn(_ m: Moment) -> Bool {
        memberships.contains { $0.moment.id == m.id }
    }

    private func setMembership(_ m: Moment, _ on: Bool) {
        let viaTheme = m.includedThemes.contains(th.momentTheme)
        if on {
            draft.excludedMoments.remove(m.id)
            if !viaTheme { draft.directMoments.insert(m.id) }
        } else {
            draft.directMoments.remove(m.id)
            if viaTheme { draft.excludedMoments.insert(m.id) }   // theme ✕ = exclusion
        }
    }

    private var momentsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("IN THESE MOMENTS").font(Glow.label(10)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                .padding(.bottom, 8)
            if memberships.isEmpty {
                Text(emptyMomentsText).font(Glow.body(12.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
                    .padding(.bottom, 8)
            }
            EditorFlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(memberships) { item in
                    EditorChip(theme: th, onRemove: { withAnimation(.snappy) { setMembership(item.moment, false) } }) {
                        Text(item.moment.name)
                        if let via = item.via { Text(via).fontWeight(.semibold).opacity(0.6) }
                    }
                }
                EditorDashedChip(text: "+ Add to a moment") { open(.moments) }
                EditorDashedChip(text: "✦ New moment", action: startNewMoment)
            }

            Text("ONLY…").font(Glow.label(10)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                .padding(.top, 14).padding(.bottom, 8)
            EditorFlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(draft.limits) { limit in
                    EditorChip(theme: nil, onRemove: { withAnimation(.snappy) { draft.limits.removeAll { $0 == limit } } }) {
                        Text(limit.label)
                    }
                }
                EditorDashedChip(text: "+ Only when…") { open(.limits) }
            }
            Text("“Only” rules are hard limits — the goal never shows outside them.")
                .font(Glow.body(11.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
                .padding(.top, 8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard(radius: 18)
    }

    private var emptyMomentsText: String {
        switch draft.rhythm {
        case .fixed: "Its time is the moment — \(EditorFormat.clock(draft.timeMinute))."
        case .count: "Spacing decides — no moment needed."
        default: "None yet — offered whenever it fits your day."
        }
    }

    // MARK: ③ The session

    @ViewBuilder
    private var sessionCard: some View {
        if draft.isMeasured {
            Text("Nothing to time — Apple Health counts your \(draft.metricUnit) through the day.")
                .font(Glow.body(12.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .glowCard(radius: 18)
        } else {
            timedSessionCard
        }
    }

    private var timedSessionCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            EditorSegmented(options: EditorSessionType.allCases, selection: draft.session, label: \.label) { type in
                withAnimation(.snappy) { setSession(type) }
            }
            switch draft.session {
            case .timer:
                Text(timerText).font(Glow.body(12.5, weight: .regular)).foregroundStyle(Glow.inkSoft).padding(.top, 10)
            case .tick:
                Text("Tap ✓ on Today or the widget. \(draft.rhythm == .count ? "Each tick counts one." : "Add a duration later if you like.")")
                    .font(Glow.body(12.5, weight: .regular)).foregroundStyle(Glow.inkSoft).padding(.top, 10)
            case .intervals:
                IntervalRoutineSummary(items: draft.items, theme: th) { showRoutine = true }
            }
        }
        .padding(16)
        .glowCard(radius: 18)
    }

    private var timerText: AttributedString {
        var s = "One block of **\(EditorFormat.minutes(draft.minutes))** in Now playing"
        if let short = draft.shortMinutes { s += " · short version **\(short) min** when you're drained or it's late" }
        return (try? AttributedString(markdown: s + ".")) ?? AttributedString(s)
    }

    private func setSession(_ type: EditorSessionType) {
        draft.session = type
        if type == .intervals && draft.items.isEmpty { draft.items = IntervalTemplates.items(named: "Run / walk") }
    }

    // MARK: ④ This week (README §18.7)

    private var thisWeekCard: some View {
        let capacity = CapacityModel.shared
        let others = goals.filter { $0.status == .active && $0.id != goal.id }
        let otherLoad = CapacityModel.load(others)
        let free = capacity.freeMinutes
        let fullAsk = draft.weeklyAskMinutes
        let mine = draft.focusState == .focus ? fullAsk : 0
        let total = otherLoad + mine
        let over = total > free
        let freeText = CapacityModel.format(free)
        return VStack(alignment: .leading, spacing: 0) {
            if draft.isAlwaysOn {
                Text("\(Text("Always on.").foregroundStyle(Glow.ink).fontWeight(.heavy)) Important goals sit outside focus and don't count toward your weekly load.")
                    .font(Glow.body(13, weight: .regular)).foregroundStyle(Glow.inkSoft)
            } else {
                FocusSegmented(selection: $draft.focusState)
                Text(focusDescription).font(Glow.body(12.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
                    .padding(.top, 8)
                // Mini meter: other focus load, plus this goal, plus the free-time tick.
                GeometryReader { geo in
                    let maxValue = Double(max(total, free, otherLoad + fullAsk, 1)) * 1.08
                    let w = geo.size.width
                    ZStack(alignment: .leading) {
                        Capsule().fill(Glow.paper2)
                        HStack(spacing: 0) {
                            Rectangle().fill(Color.glow(0xA9B4AE, 0x5D6762))
                                .frame(width: Double(otherLoad) / maxValue * w)
                            Rectangle().fill(over ? Glow.bad : th.accent)
                                .frame(width: Double(mine) / maxValue * w)
                        }
                        .clipShape(Capsule())
                        RoundedRectangle(cornerRadius: 1.5).fill(Glow.ink)
                            .frame(width: 2.5, height: 18)
                            .offset(x: Double(free) / maxValue * w - 1.25)
                    }
                    .animation(.easeInOut(duration: 0.3), value: mine)
                }
                .frame(height: 10)
                .padding(.top, 14)
                Group {
                    switch draft.focusState {
                    case .tickingOver:
                        Text("Commits no time — it uses spare moments. Your focus asks \(Text(CapacityModel.format(otherLoad)).fontWeight(.heavy).foregroundStyle(Glow.ink)) of \(freeText) free.")
                    case .resting:
                        Text("Paused — nothing asked of this week.")
                    default:
                        if fullAsk == 0 {
                            Text("Adds no fixed time — your focus asks \(Text(CapacityModel.format(otherLoad)).fontWeight(.heavy).foregroundStyle(Glow.ink)) of \(freeText) free.")
                        } else {
                            Text("\(isNew ? "This adds" : "This asks") \(Text(CapacityModel.format(mine)).fontWeight(.heavy).foregroundStyle(over ? Glow.bad : Glow.ink)) a week · focus totals \(Text(CapacityModel.format(total)).fontWeight(.heavy).foregroundStyle(Glow.ink)) of \(freeText) free.")
                        }
                    }
                }
                .font(Glow.body(12.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
                .padding(.top, 8)
                if over && draft.focusState == .focus {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("That's \(Text(CapacityModel.format(total - free)).fontWeight(.heavy)) more than last week had.")
                        HStack(spacing: 0) {
                            Button("Start it ticking over") { withAnimation(.snappy) { draft.focusState = .tickingOver } }
                                .font(Glow.body(12.5, weight: .heavy)).underline()
                                .buttonStyle(.plain)
                            Text(" or swap something out of focus in Goals.")
                        }
                    }
                    .font(Glow.body(12.5, weight: .regular))
                    .foregroundStyle(Glow.ink)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.glow(0xFDF3E3, 0x3A3020), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.top, 10)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard(radius: 18)
    }

    private var focusDescription: String {
        switch draft.focusState {
        case .tickingOver: "Shows up when a spare moment fits — about one session a week, no catch-up or nudges."
        case .resting: "Hidden from Today. History kept; bring it back any time."
        default: "Catch-up, nudges and first place on Today."
        }
    }

    // MARK: ⑤ Extras

    private var linkedGoal: Goal? { goals.first { $0.id == draft.linkedGoalID } }
    private var locksDistractions: Bool { memberships.contains { $0.moment.locksDistractions } }

    private var extrasCard: some View {
        VStack(spacing: 0) {
            EditorExtraRow(theme: th, icon: "link", title: "Linked goal",
                           subtitle: linkedGoal.map { "Covers one missed day of \($0.title)" } ?? "A bigger session can cover a missed smaller one",
                           first: true) {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Glow.inkDim)
            }
            .onTapGesture { open(.link) }

            EditorExtraRow(theme: th, icon: "key.fill", title: "Unlocks apps", subtitle: pairedSubtitle) {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Glow.inkDim)
            }
            .onTapGesture { showPairedApps = true }

            EditorExtraRow(theme: th, icon: "moon.fill", title: "Screen-free", subtitle: "Ranks first during wind-down, runs face-down") {
                EditorToggle(isOn: $draft.screenFree, theme: th)
            }

            EditorExtraRow(theme: th, icon: "bell.fill",
                           title: draft.critical ? "Important alerts" : "Nudges",
                           subtitle: draft.critical ? "Time-sensitive at the set time + one follow-up"
                               : (locksDistractions ? "Max 2 a day · lock distractions while one waits" : "One quiet nudge per moment, within your budget")) {
                EditorToggle(isOn: $draft.nudges, theme: th)
            }

            if draft.rhythm == .fixed {
                EditorExtraRow(theme: th, icon: "exclamationmark", title: "Mark as important",
                               subtitle: "For things that really can't slip — like medication") {
                    EditorToggle(isOn: $draft.critical, theme: th)
                }
            }

            EditorExtraRow(theme: th, icon: "heart.fill", title: "Auto-track from Apple Health",
                           subtitle: draft.health ? "\(draft.healthMetric.displayName) counts toward this goal" : "Mindful minutes, workouts, steps…") {
                EditorToggle(isOn: Binding(get: { draft.health }, set: { on in
                    withAnimation(.snappy) {
                        // First switch-on picks the theme's usual metric (mindful for meditation).
                        if on && !draft.health && draft.healthMetric == .workoutTime {
                            draft.healthMetric = GoalDraft.defaultMetric(for: th)
                        }
                        draft.health = on
                    }
                }), theme: th)
            }
            if draft.health {
                EditorExtraRow(theme: th, icon: draft.healthMetric.symbolName, title: "Metric",
                               subtitle: draft.healthMetric.displayName) {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Glow.inkDim)
                }
                .contentShape(Rectangle())
                .onTapGesture { open(.healthMetric) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .glowCard(radius: 18)
    }

    private var pairedSubtitle: String {
        let manager = PairedAppsManager.shared
        return manager.hasPairing(for: th)
            ? "\(manager.summary(for: th)) open during \(th.displayName) sessions"
            : "Set per theme · \(th.displayName)"
    }

    // MARK: Tray

    private var tray: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("ON TODAY").font(Glow.label(9.5)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                .padding(.horizontal, 4).padding(.bottom, 6)
            preview(compact: false)
            Button(action: save) {
                Text("SAVE GOAL")
                    .font(Glow.body(15, weight: .heavy)).tracking(1.2)
                    .foregroundStyle(Glow.onInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(draft.isValid ? Glow.ink : Glow.inkDim, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!draft.isValid)
            .padding(.top, 10)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(alignment: .top) {
            // Content fades under the tray.
            LinearGradient(colors: [Glow.paper.opacity(0), Glow.paper], startPoint: .top, endPoint: .bottom)
                .frame(height: 18)
                .offset(y: -18)
        }
        .background(Glow.paper.ignoresSafeArea(edges: .bottom))
    }

    private func preview(compact: Bool) -> some View {
        let all = memberships
        return EditorPreviewCard(
            draft: draft,
            secondLine: draft.isMeasured
                ? "\(draft.metricTarget.formatted()) \(draft.metricUnit) a day · from Apple Health"
                : "\(progressText) · \(draft.showsUp(firstMoment: all.first?.moment, momentCount: all.count))",
            compact: compact
        )
    }

    /// Real progress for an existing goal, zero for a new one (README §17.7).
    private var progressText: String {
        guard !isNew else { return draft.newProgress }
        return TargetEvaluator.progressText(draft.target, Self.progress(for: goal))
    }

    static func progress(for goal: Goal, now: Date = .now) -> TargetProgress {
        var calendar = Calendar.current
        let start = UserDefaults.standard.integer(forKey: "weekStartDay")
        if (1...7).contains(start) { calendar.firstWeekday = start }
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return TargetProgress() }
        let thisWeek = (goal.goalSessions ?? []).filter { s in s.day.map { week.contains($0.startDate) } ?? false }
        let done = thisWeek.filter { $0.markedComplete || $0.elapsedTime >= 60 }
        let days = Set(done.compactMap { $0.day.map { calendar.component(.weekday, from: $0.startDate) } })
        let today = done.contains { $0.day.map { calendar.isDateInToday($0.startDate) } ?? false }
        return TargetProgress(
            minutesThisWeek: Int(thisWeek.reduce(0) { $0 + $1.elapsedTime } / 60),
            sessionsThisWeek: done.count,
            daysDoneThisWeek: days,
            doneToday: today
        )
    }

    // MARK: Sheets

    private func open(_ s: EditorSheet) {
        // The routine is a screen of its own, not a sheet.
        if s == .intervals { showRoutine = true; return }
        withAnimation(.spring(duration: 0.35, bounce: 0.1)) { sheet = s }
    }

    private func closeSheet() {
        withAnimation(.spring(duration: 0.3, bounce: 0)) { sheet = nil }
    }

    @ViewBuilder
    private var sheetOverlay: some View {
        ZStack(alignment: .bottom) {
            if sheet != nil {
                Color(red: 20 / 255, green: 16 / 255, blue: 12 / 255).opacity(0.32)
                    .ignoresSafeArea()
                    .onTapGesture(perform: closeSheet)
                    .transition(.opacity)
            }
            if let sheet {
                VStack(spacing: 10) {
                    // The preview rides on top of the open sheet, so edits land visibly.
                    preview(compact: true).padding(.horizontal, 16)
                    EditorSheetPanel(title: title(for: sheet), onDone: closeSheet) {
                        EditorSheetContent(
                            sheet: sheet,
                            draft: $draft,
                            goalID: goal.id,
                            goals: goals,
                            moments: store.moments,
                            isIn: isIn,
                            setMembership: setMembership,
                            open: open,
                            close: closeSheet,
                            newMoment: {
                                closeSheet()
                                startNewMoment()
                            }
                        )
                    }
                }
                .transition(.move(edge: .bottom))
            }
        }
    }

    private func title(for sheet: EditorSheet) -> String {
        switch sheet {
        case .name: "Name"
        case .theme: "Theme"
        case .rhythm: "How often?"
        case .count: "How many times a week?"
        case .measure: "Count it in…"
        case .weekly: "Minutes a week"
        case .minutes: "Session length"
        case .perWeek: "Most days means…"
        case .perDay: "Times a day"
        case .spacing: "About every…"
        case .time: "At what time?"
        case .session: "Each time is…"
        case .intervals: "Intervals"
        case .step(let path): IntervalItem.step(at: path, in: draft.items).map { $0.name.isEmpty ? "Step" : $0.name } ?? "Step"
        case .moments: "Add to a moment"
        case .limits: "Only when…"
        case .link: "Linked goal"
        case .healthMetric: "Track from Apple Health"
        case .metricTarget: "Every day"
        }
    }

    private func startNewMoment() {
        // An unsaved goal has no title yet — give the builder's chip something to show.
        if isNew { goal.title = draft.title.isEmpty ? "This goal" : draft.title }
        newMoment = Moment(name: "", conditions: [], includedGoals: [goal.id])
    }

    // MARK: Save

    private func save() {
        guard draft.isValid else { return }
        let saved = GoalEditorV2Saver.save(draft, to: goal, isNew: isNew, context: modelContext, allGoals: goals)
        NotificationCenter.default.post(
            name: NSNotification.Name("ShowToast"),
            object: isNew ? "'\(saved.title)' created" : "'\(saved.title)' updated"
        )
        dirty = false
        dismiss()
    }
}

// MARK: - Sentence (README §17.2)

private struct EditorSentence: View {
    let draft: GoalDraft
    let open: (EditorSheet) -> Void

    private var th: GlowTheme { draft.theme }

    var body: some View {
        EditorFlowLayout(spacing: 4, lineSpacing: 6) {
            Button { open(.name) } label: {
                Text(draft.title.isEmpty ? "Name it" : draft.title)
                    .font(Glow.heading(26)).tracking(-0.6)
                    .foregroundStyle(draft.title.isEmpty ? Glow.inkDim : Glow.ink)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Name, \(draft.title)")
            word("—")
            tokens
        }
        .animation(.snappy, value: draft.rhythm)
    }

    @ViewBuilder
    private var tokens: some View {
        switch draft.rhythm {
        case .week:
            if draft.measure == .minutes {
                token(EditorFormat.minutes(draft.weeklyMinutes), .weekly)
                word("a")
                token("week", .rhythm)
            } else {
                token(draft.stretch > draft.count ? "\(draft.count)–\(draft.stretch)" : "\(draft.count)", .count)
                token(draft.count == 1 && draft.stretch == 1 ? "time" : "times", .measure)
                word("a")
                token("week", .rhythm)
            }
        case .day:
            token(EditorFormat.minutes(draft.minutes), .minutes)
            token("every day", .rhythm)
        case .mostDays:
            token(EditorFormat.minutes(draft.minutes), .minutes)
            word("on")
            token("most days", .rhythm)
            token("\(draft.perWeek) of 7", .perWeek, big: false)
        case .count:
            token("\(draft.perDay)", .perDay)
            word("times")
            token("a day", .rhythm)
            word(",").padding(.leading, -3)
            word("about every")
            token(EditorFormat.minutes(draft.spacing).replacingOccurrences(of: " min", with: "m"), .spacing)
        case .fixed:
            token("at", .rhythm)
            token(EditorFormat.clock(draft.timeMinute), .time)
            word("every day")
            if draft.critical { token("important", .time, accent: true) }
        case .whenever:
            token("whenever it fits", .rhythm)
        }
        word(".").padding(.leading, -3)
    }

    private func token(_ text: String, _ sheet: EditorSheet, big: Bool = true, accent: Bool = false) -> some View {
        EditorToken(text: text, theme: th, big: big, accent: accent) { open(sheet) }
    }

    private func word(_ text: String) -> some View {
        Text(text).font(Glow.heading(22)).tracking(-0.4)
    }
}

private struct EditorSessionLine: View {
    let draft: GoalDraft
    let open: (EditorSheet) -> Void

    var body: some View {
        switch draft.session {
        case .tick:
            line {
                word("logged with")
                EditorToken(text: "a tick", theme: draft.theme, big: false) { open(.session) }
                word("— no timer")
            }
        case .intervals:
            line {
                word("each session,")
                EditorToken(text: draft.sessionSummary, theme: draft.theme, big: false) { open(.intervals) }
            }
        case .timer:
            // Daily / most-days rhythms already carry the minutes in the sentence.
            if draft.rhythm != .day && draft.rhythm != .mostDays {
                line {
                    word("each session")
                    EditorToken(text: EditorFormat.minutes(draft.minutes), theme: draft.theme, big: false) { open(.minutes) }
                }
            }
        }
    }

    private func line<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        EditorFlowLayout(spacing: 4, lineSpacing: 4) { content() }
            .padding(.top, 6)
    }

    private func word(_ text: String) -> some View {
        Text(text).font(Glow.body(14, weight: .semibold)).foregroundStyle(Glow.inkSoft)
    }
}

// MARK: - Preview card (README §17.7)

struct EditorPreviewCard: View {
    let draft: GoalDraft
    let secondLine: String
    var compact = false

    private var th: GlowTheme { draft.theme }

    var body: some View {
        HStack(spacing: compact ? 10 : 12) {
            Image(systemName: th.symbol)
                .font(.system(size: compact ? 14 : 17, weight: .bold))
                .foregroundStyle(th.ink)
                .frame(width: compact ? 30 : 36, height: compact ? 30 : 36)
                .background(.white.opacity(0.55), in: RoundedRectangle(cornerRadius: compact ? 9 : 11, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(draft.title.isEmpty ? "Untitled" : draft.title)
                        .font(Glow.body(15, weight: .heavy)).lineLimit(1)
                    if draft.critical && draft.rhythm == .fixed {
                        Text("IMPORTANT")
                            .font(Glow.label(9)).tracking(1)
                            .foregroundStyle(Color(glowHex: 0xC0392B))
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(.white, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
                Text(secondLine)
                    .font(Glow.body(12, weight: .semibold)).opacity(0.8)
                    .lineLimit(2)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 0)
            Image(systemName: draft.session == .tick ? "checkmark" : "play.fill")
                .font(.system(size: compact ? 11 : 13, weight: .black))
                .foregroundStyle(.white)
                .frame(width: compact ? 32 : 38, height: compact ? 32 : 38)
                .background(th.ink, in: Circle())
        }
        .foregroundStyle(th.ink)
        .padding(compact ? EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10) : EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
        .background(th.gradient, in: RoundedRectangle(cornerRadius: compact ? 14 : 16, style: .continuous))
        .shadow(color: compact ? Glow.heroShadow : .clear, radius: 10, y: 8)
        .animation(.snappy, value: draft)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("On Today: \(draft.title). \(secondLine)")
    }
}
