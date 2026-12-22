//
//  MomentBuilderView.swift
//  Momentum — v2 design
//
//  README §19 — the full-screen moment builder: a living scene, tap-to-add
//  stickers, a sentence of tokens, an auto name and a "how often" gut check.
//  The plain Form (MomentEditorView) stays as "Edit as list" in the ⋯ menu.
//

import SwiftUI
import MomentumKit

struct MomentBuilderView: View {
    let goals: [Goal]
    /// Token colours: the goal's theme from the goal editor, Mindfulness from Moments.
    var theme: GlowTheme = .meditate
    var isNew: Bool
    /// Called for every saved moment — "Or another way" saves one and keeps going.
    var onSave: (Moment) -> Void
    var onDelete: ((UUID) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft: MomentBuilderDraft
    @State private var initial: MomentBuilderDraft
    @State private var editing: StickerType?
    @State private var justAdded: StickerType?
    @State private var celebrate = 0
    @State private var saving = false
    @State private var savedWays: [String] = []
    @State private var showGoalPicker = false
    @State private var showList = false
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    @State private var moods = MoodStore.shared

    init(moment: Moment, goals: [Goal], theme: GlowTheme = .meditate, isNew: Bool,
         onSave: @escaping (Moment) -> Void, onDelete: ((UUID) -> Void)? = nil) {
        self.goals = goals
        self.theme = theme
        self.isNew = isNew
        self.onSave = onSave
        self.onDelete = onDelete
        var d = MomentBuilderDraft(moment: moment)
        // A name that matches the generated one stays automatic.
        let titles = Dictionary(goals.map { ($0.id, $0.title) }, uniquingKeysWith: { a, _ in a })
        if d.customName == MomentWords.autoName(d.stickers, goalTitle: { titles[$0 ?? UUID()] ?? "another goal" }) {
            d.customName = nil
        }
        _draft = State(initialValue: d)
        _initial = State(initialValue: d)
    }

    private func goalTitle(_ id: UUID?) -> String {
        goals.first { $0.id == id }?.title ?? "another goal"
    }

    private var autoName: String { MomentWords.autoName(draft.stickers, goalTitle: goalTitle) }
    private var name: String { draft.customName ?? autoName }
    private var sceneIsNight: Bool {
        draft.stickers.contains { $0.type == .bedtime }
            || (draft.stickers.first { $0.type == .time }?.windows.first.map { Daypart.of($0).id == "night" } ?? false)
    }

    var body: some View {
        GeometryReader { proxy in
            content(topInset: proxy.safeAreaInsets.top)
        }
    }

    private func content(topInset: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            Glow.paper.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    MomentScene(stickers: draft.stickers, goal: { id in goals.first { $0.id == id } },
                                celebrate: celebrate, topInset: topInset) { type in
                        withAnimation(.snappy) { editing = type }
                    }
                    sheet
                        .padding(.top, -18)
                }
            }
            .scrollIndicators(.hidden)
            .ignoresSafeArea(edges: .top)
            .overlay(alignment: .top) { topBar }

            saveTray
        }
        .foregroundStyle(Glow.ink)
        .sheet(isPresented: $showGoalPicker) {
            MomentGoalPicker(draft: $draft, goals: goals.filter { $0.status == .active })
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showList) {
            NavigationStack {
                MomentEditorView(moment: draft.moment(name: name), goals: goals.filter { $0.status == .active }) { saved in
                    onSave(saved)
                    showList = false
                    dismiss()
                } onDelete: { id in
                    onDelete?(id)
                    showList = false
                    dismiss()
                }
            }
        }
        .confirmationDialog("Delete “\(name)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete moment", role: .destructive) { onDelete?(draft.id); dismiss() }
        } message: {
            Text("Its goals stay; they just won't be offered by this moment.")
        }
        .confirmationDialog("Discard this moment?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
    }

    // MARK: Top bar (over the scene)

    private var topBar: some View {
        HStack {
            Button {
                if draft != initial && draft.hasConditions { confirmDiscard = true } else { dismiss() }
            } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(glowHex: 0x1C1C1E))
                    .frame(width: 38, height: 38)
                    .background(.white.opacity(0.75), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            Spacer()
            Text(isNew ? "NEW MOMENT" : "EDIT MOMENT")
                .font(Glow.label(10.5)).tracking(1.3)
                .foregroundStyle(Color(glowHex: 0x1C1C1E))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.white.opacity(0.75), in: Capsule())
            Menu {
                Button("Edit as list", systemImage: "list.bullet") { showList = true }
                Toggle("Lock distractions while a nudge waits", isOn: $draft.locksDistractions)
                if !isNew, onDelete != nil {
                    Button("Delete moment", systemImage: "trash", role: .destructive) { confirmDelete = true }
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(glowHex: 0x1C1C1E))
                    .frame(width: 38, height: 38)
                    .background(.white.opacity(0.75), in: Circle())
            }
            .accessibilityLabel("More")
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: The sheet under the scene

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            nameField
            if !savedWays.isEmpty {
                Text("Saved " + savedWays.map { "“\($0)”" }.joined(separator: ", ") + " — now another way to offer the same goals.")
                    .font(Glow.body(12.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
                    .padding(.top, 2)
            }
            sentence.padding(.top, 4)
            if draft.hasConditions {
                Button(action: orAnotherWay) {
                    Text("+ Or another way…").font(Glow.body(12.5, weight: .heavy)).foregroundStyle(Glow.ink)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .overlay(Capsule().strokeBorder(Glow.inkDim, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            gutCheck.padding(.top, 10)
            tray.padding(.top, 14)
            goalsSection.padding(.top, 16)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 120)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous)
                .fill(Glow.paper)
        )
    }

    private var nameField: some View {
        HStack(alignment: .top, spacing: 8) {
            TextField("A new moment", text: Binding(get: { name }, set: { draft.customName = $0 }), axis: .vertical)
                .font(Glow.text(25, weight: .heavy)).tracking(-0.6)
                .lineLimit(1...2)
                .submitLabel(.done)
            if draft.customName != nil {
                Button { withAnimation(.snappy) { draft.customName = nil } } label: {
                    Text("✦ auto").font(Glow.body(11, weight: .heavy)).foregroundStyle(Glow.ink)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(Glow.paper2, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
                .accessibilityLabel("Use the automatic name")
            } else {
                Image(systemName: "pencil").font(.system(size: 13, weight: .bold)).foregroundStyle(Glow.inkDim).padding(.top, 8)
            }
        }
    }

    // MARK: Sentence (goal-editor token style, §17.2)

    private var sentence: some View {
        EditorFlowLayout(spacing: 4, lineSpacing: 6) {
            word("When")
            if !draft.hasConditions {
                Text("…").font(Glow.heading(22)).foregroundStyle(Glow.inkDim)
            }
            ForEach(Array(draft.stickers.enumerated()), id: \.element.type) { i, c in
                if i > 0 { word("and") }
                stickerToken(c)
            }
            ForEach(Array(draft.preserved.enumerated()), id: \.offset) { i, c in
                if i > 0 || !draft.stickers.isEmpty { word("and") }
                // Kept from the list editor — editable there.
                Button { showList = true } label: {
                    Text(c.label.lowercased()).font(Glow.text(22, weight: .heavy)).tracking(-0.4)
                        .foregroundStyle(Glow.inkSoft)
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background(Glow.paper2, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Edit in the list editor")
            }
            if draft.hasConditions { word(".").padding(.leading, -3) }
        }
    }

    private func stickerToken(_ c: BuilderCondition) -> some View {
        let selected = editing == c.type
        let phrase = MomentWords.phrase(c, goalTitle: goalTitle)
        var text = AttributedString(phrase)
        // "or" inside a token at 55% and a lighter weight (§19.2).
        var search = text.startIndex
        while let r = text[search...].range(of: " or ") {
            text[r].font = .system(size: 22, weight: .bold)
            text[r].foregroundColor = (selected ? theme.onControl : theme.accent).opacity(0.55)
            search = r.upperBound
        }
        return Button { withAnimation(.snappy) { editing = selected ? nil : c.type } } label: {
            Text(text)
                .font(Glow.text(22, weight: .heavy)).tracking(-0.4)
                .foregroundStyle(selected ? theme.onControl : theme.accent)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(selected ? theme.control : theme.tint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .scaleEffect(justAdded == c.type ? 1.08 : 1)
        .animation(.spring(response: 0.5, dampingFraction: 0.45), value: justAdded)
    }

    private func word(_ s: String) -> some View {
        Text(s).font(Glow.heading(22)).tracking(-0.4)
    }

    // MARK: Gut check (§19.6)

    @ViewBuilder
    private var gutCheck: some View {
        if draft.hasConditions {
            let hasHistory = goals.contains { g in
                (g.goalSessions ?? []).contains { s in
                    (s.day?.startDate).map { $0 > Date.now.addingTimeInterval(-7 * 86_400) } == true && s.elapsedTime > 0
                }
            }
            if !hasHistory {
                gutLine("Momentum will learn how often this happens.", dot: Glow.inkDim, warn: false)
            } else if let f = MomentFrequency.estimate(draft.stickers, goals: goals, moods: moods.entries) {
                gutLine(f.text,
                        dot: f.tone == .rare ? Color(glowHex: 0xE0A030) : f.tone == .often ? Color(glowHex: 0x7FB3E0) : Glow.good,
                        warn: f.tone == .rare)
            }
        }
    }

    private func gutLine(_ text: String, dot: Color, warn: Bool) -> some View {
        HStack(spacing: 8) {
            Circle().fill(dot).frame(width: 8, height: 8)
            Text(text).font(Glow.body(12.5, weight: .regular))
                .foregroundStyle(warn ? Color(glowHex: 0xB7791F) : Glow.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Tray — stickers or the selected sticker's editor

    private var tray: some View {
        Group {
            if let type = editing, let index = draft.stickers.firstIndex(where: { $0.type == type }) {
                StickerEditor(condition: $draft.stickers[index], goals: goals.filter { $0.status == .active },
                              goalTitle: goalTitle,
                              remove: { withAnimation(.snappy) { draft.stickers.removeAll { $0.type == type }; editing = nil } },
                              done: { withAnimation(.snappy) { editing = nil } })
                    .id(type)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                stickerGrid
            }
        }
        .padding(14)
        .background(Color.glow(0xEDEDF2, 0x1E1E21), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private static let tilts: [Double] = [-2, 1.5, -1, 2, 1, -2, 2, -1.5]

    private var stickerGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("STICKERS · TAP TO ADD").font(Glow.label(10.5)).tracking(1.3).foregroundStyle(Glow.inkSoft)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(Array(StickerType.allCases.enumerated()), id: \.element) { i, type in
                    let on = draft.stickers.contains { $0.type == type }
                    Button { add(type) } label: {
                        VStack(spacing: 4) {
                            Image(systemName: type.symbol).font(.system(size: 18, weight: .semibold))
                            Text(type.label).font(Glow.body(11, weight: .heavy)).multilineTextAlignment(.center)
                                .lineLimit(2).minimumScaleFactor(0.85)
                        }
                        .foregroundStyle(on ? Glow.onInk : Glow.ink)
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .padding(.vertical, 6)
                        .background(on ? Glow.ink : Glow.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: on ? .clear : Glow.cardShadow, radius: 3, y: 2)
                    }
                    .buttonStyle(StickerButtonStyle(tilt: Self.tilts[i]))
                    .accessibilityLabel(type.label)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Text("All stickers must be true at once. Want an “or”? Pick several options inside a sticker — or tap “Or another way”.")
                .font(Glow.body(11.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
        }
    }

    private func add(_ type: StickerType) {
        // One of each type: tapping an added sticker opens its editor.
        if draft.stickers.contains(where: { $0.type == type }) {
            withAnimation(.snappy) { editing = type }
            return
        }
        let defaultGoal = goals.first { $0.status == .active && !draft.includedGoals.contains($0.id) }?.id ?? goals.first?.id
        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
            draft.stickers.append(BuilderCondition(type: type, defaultGoal: defaultGoal))
            editing = type
            justAdded = type
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            justAdded = nil
        }
    }

    // MARK: Offers these goals

    private var goalsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("OFFERS THESE GOALS").font(Glow.label(10.5)).tracking(1.3).foregroundStyle(Glow.inkSoft)
            EditorFlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(GlowTheme.allCases.filter { draft.includedThemes.contains($0.momentTheme) }) { t in
                    goalChip("All \(t.displayName)", symbol: t.symbol, theme: t) { draft.includedThemes.remove(t.momentTheme) }
                }
                ForEach(goals.filter { draft.includedGoals.contains($0.id) }, id: \.id) { g in
                    goalChip(g.title, symbol: g.glowSymbol, theme: g.glowTheme) { draft.includedGoals.remove(g.id) }
                }
                Button { showGoalPicker = true } label: {
                    Text("+ goals or whole themes").font(Glow.body(12.5, weight: .heavy)).foregroundStyle(Glow.ink)
                        .padding(.horizontal, 11).padding(.vertical, 6)
                        .overlay(Capsule().strokeBorder(Glow.inkDim, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func goalChip(_ title: String, symbol: String, theme: GlowTheme, remove: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(theme.accent)
            Text(title).font(Glow.body(12.5, weight: .heavy)).lineLimit(1)
            Button { withAnimation(.snappy) { remove() } } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .heavy)).opacity(0.45)
                    .frame(width: 16, height: 16).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(title)")
        }
        .padding(.leading, 10).padding(.trailing, 6).padding(.vertical, 6)
        .background(Glow.card, in: Capsule())
        .shadow(color: Glow.cardShadow, radius: 1, y: 1)
    }

    // MARK: Save

    private var saveTray: some View {
        let short = name.count > 26 ? String(name.prefix(24)) + "…" : name
        return Button(action: save) {
            Text(saving ? "✨ Moment saved" : draft.hasConditions ? "Save “\(short)”" : "Add a sticker first")
                .font(Glow.body(15.5, weight: .heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 56)
                .background(draft.hasConditions ? AnyShapeStyle(Glow.accent) : AnyShapeStyle(Glow.paper2),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!draft.hasConditions || saving)
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(alignment: .top) {
            LinearGradient(colors: [Glow.paper.opacity(0), Glow.paper], startPoint: .top, endPoint: .bottom)
                .frame(height: 16).offset(y: -16)
        }
        .background(Glow.paper.ignoresSafeArea(edges: .bottom))
    }

    private func save() {
        guard draft.hasConditions else { return }
        let moment = draft.moment(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        saving = true
        celebrate += 1
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 300 : 950))
            onSave(moment)
            dismiss()
        }
    }

    /// An "or" across stickers is a second moment for the same goals (§19.8).
    private func orAnotherWay() {
        let saved = name
        onSave(draft.moment(name: saved.trimmingCharacters(in: .whitespacesAndNewlines)))
        celebrate += 1
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.snappy) {
            savedWays.append(saved)
            draft.id = UUID()
            draft.stickers = []
            draft.preserved = []
            draft.customName = nil
            editing = nil
        }
        initial = draft
    }
}

// MARK: - Sticker button

private struct StickerButtonStyle: ButtonStyle {
    let tilt: Double
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .rotationEffect(.degrees(configuration.isPressed ? 0 : tilt))
            .scaleEffect(configuration.isPressed ? 1.06 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Condition editors (§19.4)

private struct StickerEditor: View {
    @Binding var condition: BuilderCondition
    let goals: [Goal]
    let goalTitle: (UUID?) -> String
    var remove: () -> Void
    var done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: condition.type.symbol).font(.system(size: 14, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(Glow.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(condition.type.label).font(Glow.body(15, weight: .heavy))
                    Text("…when \(MomentWords.phrase(condition, goalTitle: goalTitle))")
                        .font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft).lineLimit(2)
                }
                Spacer(minLength: 6)
                Button("Remove", action: remove)
                    .font(Glow.body(13, weight: .heavy)).foregroundStyle(Glow.bad)
                    .buttonStyle(.plain)
                Button(action: done) {
                    Text("Done").font(Glow.body(13, weight: .heavy)).foregroundStyle(Glow.onInk)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(Glow.ink, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            options
            if condition.type.isMulti {
                Text("Tap more than one for “or” — e.g. \(condition.type.orExample).")
                    .font(Glow.body(11.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
            }
        }
    }

    @ViewBuilder
    private var options: some View {
        switch condition.type {
        case .place:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(MomentPlace.allCases, id: \.self) { p in
                        Opt(title: p.displayName, on: condition.places.contains(p)) { BuilderCondition.toggle(p, in: &condition.places) }
                    }
                }
                UnsetPlacesNote(places: condition.places)
            }
        case .weather:
            HStack(spacing: 6) {
                ForEach([(MomentWeather.sun, "Sunny"), (.dry, "Dry"), (.rain, "Rainy"), (.cold, "Cold"), (.warm, "Warm")], id: \.0) { w, label in
                    Opt(title: label, on: condition.weathers.contains(w)) { BuilderCondition.toggle(w, in: &condition.weathers) }
                }
            }
        case .time:
            VStack(spacing: 10) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(Daypart.all) { part in
                        Opt(title: part.label, sub: "\(MomentCondition.hhmm(part.start))–\(MomentCondition.hhmm(part.end))",
                            on: condition.windows.contains(where: part.matches)) { condition.toggleWindow(part) }
                    }
                }
                DaySlider(window: Binding(get: { condition.windows[0] }, set: { condition.windows[0] = $0 }))
                HStack(spacing: 6) {
                    ForEach(DayChoice.allCases, id: \.self) { d in
                        Opt(title: d.label, on: condition.days == d) { condition.days = d }
                    }
                }
            }
        case .goal:
            VStack(alignment: .leading, spacing: 10) {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(goals, id: \.id) { g in
                            let on = condition.goalID == g.id
                            let t = g.glowTheme
                            Button { condition.goalID = g.id } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: g.glowSymbol).font(.system(size: 12, weight: .bold))
                                    Text(g.title).font(Glow.body(12.5, weight: .heavy)).lineLimit(1)
                                }
                                .foregroundStyle(on ? t.ink : t.accent)
                                .padding(.leading, 8).padding(.trailing, 11).padding(.vertical, 6)
                                .background(on ? AnyShapeStyle(t.gradient) : AnyShapeStyle(t.tint), in: Capsule())
                                .overlay(Capsule().strokeBorder(on ? t.ink : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
                HStack(spacing: 6) {
                    Opt(title: "While I'm doing it", sub: "e.g. a podcast while you tidy", on: condition.goalMode == .during) { condition.goalMode = .during }
                    Opt(title: "After I've done…", sub: "once you've done some", on: condition.goalMode == .after) { condition.goalMode = .after }
                }
                if condition.goalMode == .after {
                    HStack(spacing: 8) {
                        MiniStep(value: $condition.amount, range: condition.unit == .minutes ? 5...240 : 1...14,
                                 step: condition.unit == .minutes ? 5 : 1, suffix: "")
                        HStack(spacing: 4) {
                            Opt(title: "min", on: condition.unit == .minutes) { condition.unit = .minutes; condition.amount = 20 }
                            Opt(title: "sessions", on: condition.unit == .sessions) { condition.unit = .sessions; condition.amount = 1 }
                        }
                    }
                    HStack(spacing: 4) {
                        Opt(title: "today", on: condition.period == .today) { condition.period = .today }
                        Opt(title: "this week", on: condition.period == .week) { condition.period = .week }
                    }
                }
            }
        case .calendar:
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Opt(title: "A free gap", sub: "times only, never titles", on: condition.calendarMode == .gap) { condition.calendarMode = .gap }
                    Opt(title: "Right after a meeting", sub: "for 10 min after it ends", on: condition.calendarMode == .afterMeeting) { condition.calendarMode = .afterMeeting }
                }
                if condition.calendarMode == .gap {
                    MiniStep(value: $condition.gapMinutes, range: 5...120, step: 5, suffix: " min")
                }
            }
        case .mood:
            HStack(spacing: 6) {
                ForEach([(MomentMood.low, "Drained"), (.ok, "Okay"), (.high, "Great")], id: \.0) { m, label in
                    Opt(title: label, on: condition.moods.contains(m)) { BuilderCondition.toggle(m, in: &condition.moods) }
                }
            }
        case .bedtime:
            MiniStep(value: $condition.bedtimeMinutes, range: 15...120, step: 15, suffix: " min")
        case .focus:
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(MomentFocus.allCases, id: \.self) { f in
                    Opt(title: f.displayName, on: condition.focuses.contains(f)) { BuilderCondition.toggle(f, in: &condition.focuses) }
                }
            }
        }
    }
}

private struct Opt: View {
    let title: String
    var sub: String?
    let on: Bool
    var action: () -> Void

    var body: some View {
        Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.7), action) } label: {
            VStack(spacing: 2) {
                Text(title).font(Glow.body(13.5, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
                if let sub {
                    Text(sub).font(Glow.body(10.5, weight: .regular)).opacity(0.7).lineLimit(2).multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(on ? Glow.onInk : Glow.ink)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 6).padding(.vertical, 10)
            .background(on ? Glow.ink : Glow.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: on ? .clear : .black.opacity(0.06), radius: 1, y: 1)
            .scaleEffect(on ? 1.03 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct MiniStep: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step = 1
    var suffix = ""

    var body: some View {
        HStack(spacing: 6) {
            button("minus") { value = max(range.lowerBound, value - step) }
            Text("\(value)\(suffix)").font(Glow.body(16, weight: .heavy)).monospacedDigit()
                .frame(minWidth: 54)
                .contentTransition(.numericText(value: Double(value)))
            button("plus") { value = min(range.upperBound, value + step) }
        }
        .padding(4)
        .background(Glow.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value)\(suffix)")
        .accessibilityAdjustableAction { dir in
            value = dir == .increment ? min(range.upperBound, value + step) : max(range.lowerBound, value - step)
        }
    }

    private func button(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy, action) } label: {
            Image(systemName: symbol).font(.system(size: 14, weight: .heavy))
                .frame(width: 32, height: 32)
                .background(Glow.paper, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Two handles over the day's sky gradient, 05:00 → 24:00 in 15-minute steps.
private struct DaySlider: View {
    @Binding var window: MomentTimeWindow
    private let minM = 300, maxM = 1440

    var body: some View {
        VStack(spacing: 14) {
            GeometryReader { geo in
                let w = geo.size.width
                let x: (Int) -> CGFloat = { CGFloat($0 - minM) / CGFloat(maxM - minM) * w }
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(stops: [
                            .init(color: Color(glowHex: 0x2B2D5C), location: 0), .init(color: Color(glowHex: 0xFFD3B8), location: 0.1),
                            .init(color: Color(glowHex: 0xAFD6FF), location: 0.35), .init(color: Color(glowHex: 0xC9DEF7), location: 0.6),
                            .init(color: Color(glowHex: 0xFFAE8A), location: 0.78), .init(color: Color(glowHex: 0x5C4F92), location: 0.9),
                            .init(color: Color(glowHex: 0x24285A), location: 1),
                        ], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 14)
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(.white, lineWidth: 3)
                        .frame(width: max(x(window.end) - x(window.start), 12), height: 20)
                        .offset(x: x(window.start))
                    handle(window.start).offset(x: x(window.start) - 14)
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("daySlider")).onChanged { v in
                            window.start = min(snap(v.location.x, w), window.end - 30)
                        })
                    handle(window.end).offset(x: x(window.end) - 14)
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("daySlider")).onChanged { v in
                            window.end = max(snap(v.location.x, w), window.start + 30)
                        })
                }
                .frame(height: 28)
                .coordinateSpace(name: "daySlider")
            }
            .frame(height: 28)
            HStack {
                ForEach(["05", "09", "13", "17", "21", "24"], id: \.self) { h in
                    Text(h).font(Glow.body(10.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
                    if h != "24" { Spacer() }
                }
            }
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Time window")
        .accessibilityValue("\(MomentCondition.hhmm(window.start)) to \(MomentCondition.hhmm(window.end))")
    }

    /// Drag locations are in the track's coordinate space.
    private func snap(_ x: CGFloat, _ width: CGFloat) -> Int {
        let m = Double(minM) + Double(x / max(width, 1)) * Double(maxM - minM)
        return min(max(Int((m / 15).rounded()) * 15, minM), maxM)
    }

    private func handle(_ m: Int) -> some View {
        Text(MomentCondition.hhmm(m).replacingOccurrences(of: ":00", with: ""))
            .font(Glow.body(9.5, weight: .heavy))
            .monospacedDigit()
            .fixedSize()
            .foregroundStyle(Color(glowHex: 0x1C1C1E))
            .padding(.horizontal, 6)
            .frame(minWidth: 28, minHeight: 28)
            .background(.white, in: Capsule())
            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
            .contentShape(Rectangle().inset(by: -8))
    }
}

// MARK: - Goals & themes picker

private struct MomentGoalPicker: View {
    @Binding var draft: MomentBuilderDraft
    let goals: [Goal]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(GlowTheme.allCases) { t in
                        Toggle(isOn: Binding(get: { draft.includedThemes.contains(t.momentTheme) }, set: { on in
                            if on { draft.includedThemes.insert(t.momentTheme) } else { draft.includedThemes.remove(t.momentTheme) }
                        })) {
                            Label("All \(t.displayName)", systemImage: t.symbol)
                        }
                        .tint(t.control)
                    }
                } header: { Text("Whole themes") } footer: { Text("New goals in these themes join automatically.") }

                Section("Goals") {
                    ForEach(goals, id: \.id) { g in
                        let viaTheme = draft.includedThemes.contains(g.glowTheme.momentTheme)
                        let on = viaTheme ? !draft.excludedGoals.contains(g.id) : draft.includedGoals.contains(g.id)
                        Button {
                            if viaTheme {
                                if on { draft.excludedGoals.insert(g.id) } else { draft.excludedGoals.remove(g.id) }
                            } else {
                                if on { draft.includedGoals.remove(g.id) } else { draft.includedGoals.insert(g.id) }
                            }
                        } label: {
                            HStack {
                                GlowGlyphTile(symbol: g.glowSymbol, theme: g.glowTheme, size: 28)
                                VStack(alignment: .leading) {
                                    Text(g.title).foregroundStyle(Glow.ink)
                                    if viaTheme {
                                        Text(on ? "via \(g.glowTheme.displayName)" : "left out")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(on ? g.glowTheme.accent : Glow.inkDim)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Offers these goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
