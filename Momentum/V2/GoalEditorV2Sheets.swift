//
//  GoalEditorV2Sheets.swift
//  Momentum — v2 design
//
//  Picker sheets, the intervals editor (README §17.6), the duration field
//  (§17.9) and the small controls the goal editor is built from.
//

import SwiftUI
import MomentumKit

// MARK: - Sheet panel

/// Paper panel with a grabber, title and a dark "Done" pill. Changes apply live.
struct EditorSheetPanel<Content: View>: View {
    let title: String
    var onDone: () -> Void
    @ViewBuilder var content: () -> Content

    /// Sized to its content, scrolling only past the cap.
    @State private var contentHeight: CGFloat = 0
    private let maxContentHeight: CGFloat = 470

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule().fill(Glow.inkDim).frame(width: 38, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
            HStack {
                Text(title).font(Glow.heading(17)).lineLimit(1)
                Spacer()
                Button(action: onDone) {
                    Text("Done").font(Glow.body(13, weight: .heavy)).foregroundStyle(Glow.onInk)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(Glow.ink, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 12)
            ScrollView {
                content()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(max(contentHeight, 1), maxContentHeight))
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 16)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
                .fill(Glow.paper)
                .shadow(color: .black.opacity(0.15), radius: 15, y: -8)
                .ignoresSafeArea(edges: .bottom)
        )
        .foregroundStyle(Glow.ink)
    }
}

// MARK: - Sheet content

struct EditorSheetContent: View {
    let sheet: EditorSheet
    @Binding var draft: GoalDraft
    let goalID: UUID
    let goals: [Goal]
    let moments: [Moment]
    let isIn: (Moment) -> Bool
    let setMembership: (Moment, Bool) -> Void
    let open: (EditorSheet) -> Void
    let close: () -> Void
    let newMoment: () -> Void

    private var th: GlowTheme { draft.theme }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch sheet {
            case .name: nameSheet
            case .theme: themeSheet
            case .rhythm: rhythmSheet
            case .count: countSheet
            case .measure: measureSheet
            case .weekly:
                EditorDurationField(value: $draft.weeklyMinutes, theme: th, range: 10...1200, step: 10)
                EditorPresets(values: [30, 60, 90, 120, 180], selection: draft.weeklyMinutes, theme: th,
                              label: EditorFormat.minutes) { draft.weeklyMinutes = $0 }
            case .minutes: minutesSheet
            case .perWeek:
                EditorStepper(value: $draft.perWeek, range: 2...6, theme: th) { "\($0) of 7" }
            case .perDay:
                EditorStepper(value: $draft.perDay, range: 2...16, theme: th) { "\($0)×" }
            case .spacing:
                EditorDurationField(value: $draft.spacing, theme: th, range: 15...480, step: 15)
                EditorPresets(values: [30, 60, 90, 120, 180], selection: draft.spacing, theme: th,
                              label: EditorFormat.minutes) { draft.spacing = $0 }
            case .time: timeSheet
            case .session: sessionSheet
            case .intervals:
                IntervalsEditorV2(items: $draft.items, theme: th) { path in open(.step(path)) }
            case .step(let path): StepSheet(items: $draft.items, path: path, theme: th, close: close)
            case .moments: momentsSheet
            case .limits: LimitsSheet(limits: $draft.limits, theme: th)
            case .link: linkSheet
            case .healthMetric: healthMetricSheet
            case .metricTarget: metricTargetSheet
            }
        }
    }

    // MARK: Apple Health

    private var healthMetricSheet: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(HealthKitMetric.allCases) { metric in
                    EditorChoiceRow(title: metric.displayName,
                                    subtitle: metric.isCountBased ? "A daily count — no timer" : "Minutes count toward the rhythm",
                                    selected: draft.healthMetric == metric, theme: th) {
                        if metric.isCountBased && metric != draft.healthMetric {
                            draft.metricTarget = GoalDraft.defaultTarget(metric)
                        }
                        draft.healthMetric = metric
                        close()
                    }
                }
            }
        }
        .frame(maxHeight: 420)
    }

    private var metricTargetSheet: some View {
        let step = GoalDraft.metricStep(draft.healthMetric)
        let presets = draft.healthMetric == .stepCount ? [4000, 6000, 8000, 10000, 12000] : [200, 300, 400, 500, 700]
        return VStack(alignment: .leading, spacing: 10) {
            EditorStepper(value: Binding(get: { max(1, draft.metricTarget / step) },
                                         set: { draft.metricTarget = $0 * step }),
                          range: 1...(draft.healthMetric == .stepCount ? 60 : 40), theme: th) {
                "\(($0 * step).formatted()) \(draft.metricUnit)"
            }
            EditorPresets(values: presets, selection: draft.metricTarget, theme: th,
                          label: { $0.formatted() }) { draft.metricTarget = $0 }
        }
    }

    // MARK: Simple sheets

    private var nameSheet: some View {
        NameField(title: $draft.title, onSubmit: close)
    }

    private var themeSheet: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(GlowTheme.allCases) { theme in
                    Button { draft.theme = theme } label: {
                        HStack(spacing: 8) {
                            Image(systemName: theme.symbol).font(.system(size: 15, weight: .bold))
                            Text(theme.displayName).font(Glow.body(13.5, weight: .heavy))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(theme.ink)
                        .padding(10)
                        .background(theme.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(draft.theme == theme ? theme.ink : .clear, lineWidth: 2)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(draft.theme == theme ? .isSelected : [])
                }
            }
            Text("Themes set colour, analytics and paired apps — and let moments include every goal of a kind.")
                .font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
        }
    }

    private var rhythmSheet: some View {
        VStack(spacing: 6) {
            ForEach(EditorRhythm.allCases) { r in
                EditorChoiceRow(title: r.title, subtitle: r.detail, selected: draft.rhythm == r, theme: th) {
                    draft.setRhythm(r)
                    close()
                }
            }
        }
    }

    private var countSheet: some View {
        VStack(spacing: 10) {
            EditorStepper(value: Binding(get: { draft.count }, set: { v in
                draft.count = v
                draft.stretch = max(v, draft.stretch)
            }), range: 1...14, theme: th) { "\($0)×" }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add a stretch").font(Glow.body(14, weight: .heavy))
                    Text("Aim for \(draft.count), happy with up to \(max(draft.stretch, draft.count + 1)). Extras never become catch-up.")
                        .font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                }
                Spacer()
                EditorToggle(isOn: Binding(get: { draft.stretch > draft.count },
                                           set: { draft.stretch = $0 ? min(draft.count + 2, 14) : draft.count }), theme: th)
            }
            .padding(12)
            .background(Glow.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            if draft.stretch > draft.count {
                EditorStepper(value: $draft.stretch, range: (draft.count + 1)...14, theme: th) { "up to \($0)×" }
            }
        }
    }

    private var measureSheet: some View {
        VStack(spacing: 6) {
            EditorChoiceRow(title: "Sessions", subtitle: "e.g. 3 times a week", selected: draft.measure == .sessions, theme: th) {
                draft.measure = .sessions
                close()
            }
            EditorChoiceRow(title: "Minutes", subtitle: "e.g. 60 min a week, any split", selected: draft.measure == .minutes, theme: th) {
                if draft.measure != .minutes { draft.weeklyMinutes = max(10, draft.count * draft.minutes) }
                draft.measure = .minutes
                close()
            }
        }
    }

    private var minutesSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            EditorDurationField(value: $draft.minutes, theme: th, range: 1...240)
            EditorPresets(values: [5, 10, 15, 20, 30, 45, 60], selection: draft.minutes, theme: th,
                          label: EditorFormat.minutes) { draft.minutes = $0 }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Short version").font(Glow.body(14, weight: .heavy))
                    Text("For drained days or late nights — still counts.")
                        .font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                }
                Spacer()
                EditorToggle(isOn: Binding(get: { draft.shortMinutes != nil },
                                           set: { draft.shortMinutes = $0 ? min(2, draft.minutes) : nil }), theme: th)
            }
            .padding(12)
            .background(Glow.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.top, 14)
            if draft.shortMinutes != nil {
                EditorStepper(value: Binding(get: { draft.shortMinutes ?? 2 }, set: { draft.shortMinutes = $0 }),
                              range: 1...max(1, draft.minutes), theme: th) { "\($0) min" }
                    .padding(.top, 10)
            }
        }
    }

    private var timeSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            EditorPresets(values: [7 * 60, 8 * 60, 12 * 60 + 30, 18 * 60, 21 * 60, 22 * 60], selection: draft.timeMinute,
                          theme: th, label: EditorFormat.clock) { draft.timeMinute = $0 }
            HStack {
                Text("Another time").font(Glow.body(14, weight: .heavy))
                Spacer()
                DatePicker("Time", selection: Binding(get: {
                    Calendar.current.date(bySettingHour: draft.timeMinute / 60, minute: draft.timeMinute % 60, second: 0, of: .now) ?? .now
                }, set: { date in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                    draft.timeMinute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                }), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .tint(th.accent)
            }
            .padding(12)
            .background(Glow.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.top, 14)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Important").font(Glow.body(14, weight: .heavy))
                    Text("Alert at the time + one follow-up. Skips your nudge budget.")
                        .font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                }
                Spacer()
                EditorToggle(isOn: $draft.critical, theme: th)
            }
            .padding(12)
            .background(Glow.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.top, 8)
        }
    }

    private var sessionSheet: some View {
        VStack(spacing: 6) {
            ForEach([(EditorSessionType.timer, "A timed session"),
                     (.intervals, "Intervals — steps, rests, repeats"),
                     (.tick, "Just a tick — no timer")], id: \.0) { type, label in
                EditorChoiceRow(title: label, subtitle: nil, selected: draft.session == type, theme: th) {
                    draft.session = type
                    if type == .intervals && draft.items.isEmpty { draft.items = IntervalTemplates.items(named: "Run / walk") }
                    close()
                }
            }
        }
    }

    private var momentsSheet: some View {
        VStack(alignment: .leading, spacing: 6) {
            if moments.isEmpty {
                Text("No moments yet.").font(Glow.body(13, weight: .regular)).foregroundStyle(Glow.inkSoft)
            }
            ForEach(moments) { m in
                let on = isIn(m)
                EditorChoiceRow(title: m.name, subtitle: m.summary.isEmpty ? nil : m.summary, selected: on, theme: th) {
                    setMembership(m, !on)
                }
            }
            Button(action: newMoment) {
                Text("+ New moment for \(draft.title.isEmpty ? "this goal" : draft.title) ✦")
                    .font(Glow.body(13, weight: .heavy)).foregroundStyle(th.accent)
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
    }

    private var linkSheet: some View {
        let others = goals.filter { $0.id != goalID && $0.status == .active }
        return VStack(alignment: .leading, spacing: 6) {
            Text("A session of at least 30 min covers one missed day of the linked goal that week. Each goal keeps its own stats.")
                .font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                .padding(.bottom, 4)
            EditorChoiceRow(title: "None", subtitle: nil, selected: draft.linkedGoalID == nil, theme: th) {
                draft.linkedGoalID = nil
            }
            ForEach(others) { g in
                EditorChoiceRow(title: g.title, subtitle: "Covers one missed day of \(g.title)",
                                selected: draft.linkedGoalID == g.id, theme: th) {
                    draft.linkedGoalID = g.id
                }
            }
        }
    }
}

private struct NameField: View {
    @Binding var title: String
    var onSubmit: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        TextField("What's the goal?", text: $title)
            .font(Glow.body(17, weight: .heavy))
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Glow.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .focused($focused)
            .submitLabel(.done)
            .onSubmit(onSubmit)
            .onAppear { focused = true }
    }
}

// MARK: - Limits sheet

private struct LimitsSheet: View {
    @Binding var limits: [GoalLimit]
    let theme: GlowTheme
    @State private var customStart = 8 * 60
    @State private var customEnd = 20 * 60
    @State private var showingCustom = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(GoalLimit.presets) { limit in
                EditorChoiceRow(title: limit.label, subtitle: nil, selected: limits.contains(limit), theme: theme) {
                    toggle(limit)
                }
            }
            let custom = limits.first { if case .window = $0 { true } else { false } }
            EditorChoiceRow(title: custom?.label ?? "A custom window…", subtitle: nil, selected: custom != nil, theme: theme) {
                if let custom { limits.removeAll { $0 == custom } } else { withAnimation(.snappy) { showingCustom.toggle() } }
            }
            if showingCustom && custom == nil {
                HStack {
                    timePicker("From", $customStart)
                    Text("–").font(Glow.body(15, weight: .heavy))
                    timePicker("To", $customEnd)
                    Spacer()
                    Button("Add") {
                        toggle(.window(start: customStart, end: customEnd))
                        showingCustom = false
                    }
                    .font(Glow.body(13, weight: .heavy))
                    .foregroundStyle(theme.accent)
                    .disabled(customEnd <= customStart)
                }
                .padding(12)
                .background(Glow.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    /// Time limits replace each other, as do day limits.
    private func toggle(_ limit: GoalLimit) {
        if limits.contains(limit) {
            limits.removeAll { $0 == limit }
            return
        }
        if limit.isTime { limits.removeAll(where: \.isTime) }
        if limit.isDays { limits.removeAll(where: \.isDays) }
        limits.append(limit)
    }

    private func timePicker(_ label: String, _ minute: Binding<Int>) -> some View {
        DatePicker(label, selection: Binding(get: {
            Calendar.current.date(bySettingHour: minute.wrappedValue / 60, minute: minute.wrappedValue % 60, second: 0, of: .now) ?? .now
        }, set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            minute.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }), displayedComponents: .hourAndMinute)
        .labelsHidden()
        .tint(theme.accent)
    }
}

// MARK: - Step sheet

private struct StepSheet: View {
    @Binding var items: [IntervalItem]
    let path: IntervalItem.Path
    let theme: GlowTheme
    let close: () -> Void

    var body: some View {
        if let step = IntervalItem.step(at: path, in: items) {
            VStack(alignment: .leading, spacing: 0) {
                TextField("Step name", text: Binding(get: { step.name }, set: { name in update { $0.name = name } }))
                    .font(Glow.body(17, weight: .heavy))
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(Glow.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                HStack(spacing: 6) {
                    kindButton("Effort", .effort, step)
                    kindButton("Rest / easy", .rest, step)
                }
                .padding(.top, 10)

                EditorSegmented(options: [false, true], selection: step.reps != nil,
                                label: \.measureLabel, onSheet: true) { counter in
                    update { s in
                        s.measure = counter ? .reps(s.reps ?? "10") : .timed(seconds: s.seconds ?? 30)
                    }
                }
                .padding(.top, 10)

                Text(step.reps != nil ? "HOW MANY — WAITS FOR “DONE”" : "HOW LONG — ADVANCES ON ITS OWN")
                    .font(Glow.label(10.5)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                    .padding(.top, 14).padding(.horizontal, 2)

                if let reps = step.reps {
                    EditorPresets(values: ["5", "8", "10", "12", "15", "20", "3 × 10", "3 × 12"], selection: reps,
                                  theme: theme, label: EditorFormat.reps) { r in update { $0.measure = .reps(r) } }
                } else {
                    EditorDurationField(value: Binding(get: { step.seconds ?? 30 },
                                                       set: { v in update { $0.measure = .timed(seconds: v) } }),
                                        theme: theme, range: 5...7200, unitIsSeconds: true)
                        .padding(.top, 8)
                    EditorPresets(values: [20, 30, 40, 60, 90, 120, 180, 240, 300, 600, 1500], selection: step.seconds ?? 30,
                                  theme: theme, label: EditorFormat.seconds) { v in update { $0.measure = .timed(seconds: v) } }
                }

                Button {
                    IntervalItem.remove(&items, at: path)
                    close()
                } label: {
                    Text("Delete step").font(Glow.body(13, weight: .heavy)).foregroundStyle(Glow.bad)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(Glow.badTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 14)
            }
        }
    }

    private func update(_ change: (inout IntervalStep) -> Void) {
        IntervalItem.update(&items, at: path, change)
    }

    private func kindButton(_ label: String, _ kind: IntervalStep.Kind, _ step: IntervalStep) -> some View {
        Button { update { $0.kind = kind } } label: {
            Text(label).font(Glow.body(13, weight: .heavy))
                .foregroundStyle(step.kind == kind ? theme.onControl : Glow.ink)
                .frame(maxWidth: .infinity).padding(.vertical, 10)
                .background(step.kind == kind ? theme.control : Glow.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private extension Bool {
    var measureLabel: String { self ? "# Counter" : "◷ Timer" }
}

// MARK: - Intervals editor (README §17.6)

struct IntervalsEditorV2: View {
    @Binding var items: [IntervalItem]
    let theme: GlowTheme
    var openStep: (IntervalItem.Path) -> Void

    private var flat: [IntervalStep] { IntervalItem.expand(items) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(IntervalTemplates.all, id: \.name) { template in
                        Button { withAnimation(.snappy) { items = IntervalTemplates.items(named: template.name) } } label: {
                            Text(template.name).font(Glow.body(12, weight: .heavy))
                                .padding(.horizontal, 11).padding(.vertical, 6)
                                .overlay(Capsule().strokeBorder(Glow.inkDim, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            timeline.padding(.top, 10).padding(.bottom, 6)

            HStack {
                Text(stepsSummary)
                Spacer()
                Text("◷ advances on its own · # waits for “Done”")
            }
            .font(Glow.body(12, weight: .regular))
            .foregroundStyle(Glow.inkSoft)
            .padding(.bottom, 6)

            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                switch item {
                case .step(let step):
                    IntervalStepRow(step: step, theme: theme, divider: true) { openStep(.init(item: i, step: nil)) }
                case .group(let times, let steps):
                    groupView(index: i, times: times, steps: steps)
                }
            }

            HStack(spacing: 6) {
                addButton("+ ◷ Timed") { items.append(.step(.timed("Step", 120))) }
                addButton("+ # Reps") { items.append(.step(.counter("Exercise", "10"))) }
                addButton("+ Rest") { items.append(.step(.timed("Rest", 60, .rest))) }
                addButton("+ ↻ Repeat", tinted: true) {
                    items.append(.group(times: 3, steps: [.timed("Effort", 60), .timed("Recover", 60, .rest)]))
                }
            }
            .padding(.top, 10)
            .overlay(alignment: .top) { Rectangle().fill(Glow.hairline).frame(height: 1) }

            Text("In Now playing the ring shrinks into the header and this list becomes the setlist.")
                .font(Glow.body(11.5, weight: .regular)).foregroundStyle(Glow.inkSoft)
                .padding(.top, 8)
        }
        .padding(.top, 12)
    }

    private var stepsSummary: AttributedString {
        let total = IntervalItem.totalSeconds(items)
        var s = "**\(flat.count)** steps"
        if total > 0 { s += " · **\(EditorFormat.minutes(max(1, Int((Double(total) / 60).rounded()))))**" }
        return (try? AttributedString(markdown: s)) ?? AttributedString(s)
    }

    /// Segments proportional to time; a rep step counts as ~45 s wide.
    private var timeline: some View {
        GeometryReader { geo in
            let steps = flat
            let weights = steps.map { CGFloat($0.seconds ?? 45) }
            let gaps = CGFloat(max(steps.count - 1, 0)) * 2
            let total = max(weights.reduce(0, +), 1)
            HStack(spacing: 2) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    segment(step)
                        .frame(width: max(3, (geo.size.width - gaps) * weights[i] / total))
                }
            }
        }
        .frame(height: 24)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel("Routine timeline, \(flat.count) steps")
    }

    @ViewBuilder
    private func segment(_ step: IntervalStep) -> some View {
        if step.reps != nil {
            theme.tint.overlay { EditorStripes().stroke(theme.accent, lineWidth: 3) }.clipped()
        } else if step.isEffort {
            Rectangle().fill(theme.gradient)
        } else {
            Rectangle().fill(Glow.paper2)
        }
    }

    private func groupView(index i: Int, times: Int, steps: [IntervalStep]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("REPEAT").font(Glow.label(10.5)).tracking(1.2).foregroundStyle(theme.accent)
                Spacer()
                miniButton("minus") { setTimes(i, max(2, times - 1)) }
                Text("× \(times)").font(Glow.body(15, weight: .heavy)).frame(minWidth: 30)
                    .contentTransition(.numericText())
                miniButton("plus") { setTimes(i, min(20, times + 1)) }
            }
            .padding(.bottom, 2)
            ForEach(Array(steps.enumerated()), id: \.offset) { j, step in
                IntervalStepRow(step: step, theme: theme, divider: false) { openStep(.init(item: i, step: j)) }
            }
            HStack(spacing: 14) {
                inlineAdd("+ Timed", theme.accent) { appendToGroup(i, .timed("Step", 30)) }
                inlineAdd("+ Reps", theme.accent) { appendToGroup(i, .counter("Exercise", "10")) }
                inlineAdd("+ Rest", Glow.inkSoft) { appendToGroup(i, .timed("Rest", 15, .rest)) }
            }
            .padding(.top, 4)
        }
        .padding(.leading, 10)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5).fill(theme.accent).frame(width: 3)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .top) { Rectangle().fill(Glow.hairline).frame(height: 1) }
    }

    private func setTimes(_ i: Int, _ times: Int) {
        guard case .group(_, let steps) = items[i] else { return }
        withAnimation(.snappy) { items[i] = .group(times: times, steps: steps) }
    }

    private func appendToGroup(_ i: Int, _ step: IntervalStep) {
        guard case .group(let times, var steps) = items[i] else { return }
        steps.append(step)
        items[i] = .group(times: times, steps: steps)
    }

    private func miniButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .heavy))
                .foregroundStyle(theme.accent)
                .frame(width: 28, height: 28)
                .background(theme.tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func inlineAdd(_ label: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(Glow.body(12, weight: .heavy)).foregroundStyle(color)
        }
        .buttonStyle(.plain)
    }

    private func addButton(_ label: String, tinted: Bool = false, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy, action) } label: {
            Text(label).font(Glow.body(12, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(tinted ? theme.accent : Glow.ink)
                .frame(maxWidth: .infinity).padding(.vertical, 9)
                .background(tinted ? theme.tint : Glow.paper, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct IntervalStepRow: View {
    let step: IntervalStep
    let theme: GlowTheme
    let divider: Bool
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                Circle()
                    .fill(step.isEffort ? theme.accent : .clear)
                    .overlay(Circle().strokeBorder(step.isEffort ? theme.accent : Glow.inkDim, lineWidth: 2))
                    .frame(width: 10, height: 10)
                Text(step.name.isEmpty ? "Step" : step.name)
                    .font(Glow.body(14, weight: step.isEffort ? .heavy : .semibold))
                    .foregroundStyle(step.isEffort ? Glow.ink : Glow.inkSoft)
                Spacer()
                HStack(spacing: 4) {
                    Text(step.reps != nil ? "#" : "◷").font(.system(size: 10)).opacity(0.7)
                    Text(step.reps.map(EditorFormat.reps) ?? EditorFormat.seconds(step.seconds ?? 0))
                }
                .font(Glow.body(12.5, weight: .heavy))
                .foregroundStyle(step.isEffort ? theme.accent : Glow.ink)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(step.isEffort ? theme.tint : Glow.paper, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Glow.inkDim)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { if divider { Rectangle().fill(Glow.hairline).frame(height: 1) } }
        .accessibilityLabel("\(step.name), \(step.reps.map(EditorFormat.reps) ?? EditorFormat.seconds(step.seconds ?? 0)), \(step.isEffort ? "effort" : "rest")")
    }
}

struct EditorStripes: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        var x = -rect.height
        while x < rect.width {
            p.move(to: CGPoint(x: x, y: rect.height))
            p.addLine(to: CGPoint(x: x + rect.height, y: 0))
            x += 7
        }
        return p
    }
}

// MARK: - Duration field (README §17.9)

/// Type "35", "1h 15" or "1:30", or nudge with − / +.
struct EditorDurationField: View {
    @Binding var value: Int
    let theme: GlowTheme
    var range: ClosedRange<Int>
    var step: Int? = nil
    var unitIsSeconds = false

    @State private var text = ""
    @State private var selection: TextSelection?
    @FocusState private var focused: Bool

    private var parsed: Int? { EditorFormat.parseDuration(text, seconds: unitIsSeconds) }

    private func show(_ v: Int) -> String { unitIsSeconds ? EditorFormat.seconds(v) : EditorFormat.minutes(v) }

    private var stepSize: Int {
        if let step { return step }
        return unitIsSeconds ? (value < 60 ? 10 : 30) : (value < 10 ? 1 : 5)
    }

    private func clamp(_ v: Int) -> Int { min(max(v, range.lowerBound), range.upperBound) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                EditorStepButton(symbol: "minus", theme: theme) { value = clamp(value - stepSize) }
                TextField("", text: $text, selection: $selection)
                    .font(.system(size: 28, weight: .heavy)).tracking(-0.6)
                    .multilineTextAlignment(.center)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit { focused = false }
                    .onChange(of: text) { _, new in
                        guard focused, let v = EditorFormat.parseDuration(new, seconds: unitIsSeconds), v >= range.lowerBound else { return }
                        value = clamp(v)
                    }
                EditorStepButton(symbol: "plus", theme: theme) { value = clamp(value + stepSize) }
            }
            .padding(8)
            .background(Glow.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(focused ? theme.accent : .clear, lineWidth: 2)
            }
            Text(hint)
                .font(Glow.body(11.5, weight: .regular))
                .foregroundStyle(focused && parsed == nil ? Glow.bad : Glow.inkSoft)
        }
        .onAppear { text = show(value) }
        .onChange(of: value) { _, v in if !focused { text = show(v) } }
        .onChange(of: focused) { _, isFocused in
            if isFocused {
                // Focusing selects all.
                selection = TextSelection(range: text.startIndex..<text.endIndex)
            } else {
                if let p = parsed { value = clamp(p) }
                text = show(value)
            }
        }
    }

    private var hint: String {
        guard focused else { return "Tap to type, or pick a suggestion" }
        guard let p = parsed else { return "Try “35”, “1h 15” or “1:30”" }
        return "= \(show(clamp(p)))"
    }
}

// MARK: - Controls

struct EditorStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let theme: GlowTheme
    var format: (Int) -> String

    var body: some View {
        HStack {
            EditorStepButton(symbol: "minus", theme: theme) { value = max(range.lowerBound, value - 1) }
                .disabled(value <= range.lowerBound)
            Spacer()
            Text(format(value)).font(.system(size: 28, weight: .heavy)).tracking(-0.6)
                .contentTransition(.numericText(value: Double(value)))
                .animation(.snappy, value: value)
            Spacer()
            EditorStepButton(symbol: "plus", theme: theme) { value = min(range.upperBound, value + 1) }
                .disabled(value >= range.upperBound)
        }
        .padding(8)
        .background(Glow.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(format(value))
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: value = min(range.upperBound, value + 1)
            case .decrement: value = max(range.lowerBound, value - 1)
            @unknown default: break
            }
        }
    }
}

struct EditorStepButton: View {
    let symbol: String
    let theme: GlowTheme
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 20, weight: .heavy))
                .foregroundStyle(theme.accent)
                .frame(width: 48, height: 48)
                .background(theme.tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol == "plus" ? "Increase" : "Decrease")
    }
}

struct EditorPresets<V: Hashable>: View {
    let values: [V]
    let selection: V
    let theme: GlowTheme
    var label: (V) -> String
    var onPick: (V) -> Void

    var body: some View {
        EditorFlowLayout(spacing: 6, lineSpacing: 6) {
            ForEach(values, id: \.self) { v in
                Button { onPick(v) } label: {
                    Text(label(v)).font(Glow.body(13, weight: .heavy))
                        .foregroundStyle(v == selection ? theme.onControl : Glow.ink)
                        .padding(.horizontal, 13).padding(.vertical, 8)
                        .background(v == selection ? theme.control : Glow.card, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(v == selection ? .isSelected : [])
            }
        }
        .padding(.top, 10)
    }
}

struct EditorChoiceRow: View {
    let title: String
    let subtitle: String?
    let selected: Bool
    let theme: GlowTheme
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(Glow.body(15, weight: .heavy)).foregroundStyle(Glow.ink)
                    if let subtitle {
                        Text(subtitle).font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(theme.accent)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 11)
            .background(selected ? theme.tint : Glow.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct EditorSegmented<T: Hashable>: View {
    let options: [T]
    let selection: T
    let label: KeyPath<T, String>
    /// Card: paper track, white thumb. On a paper sheet: white track, paper thumb.
    var onSheet = false
    var onSelect: (T) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let on = option == selection
                Button { onSelect(option) } label: {
                    Text(option[keyPath: label]).font(Glow.body(12.5, weight: .heavy))
                        .foregroundStyle(on ? Glow.ink : Glow.inkSoft)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(onSheet ? Glow.paper : Glow.card)
                                    .shadow(color: .black.opacity(onSheet ? 0 : 0.1), radius: 1, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(onSheet ? Glow.card : Glow.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct EditorToken: View {
    let text: String
    let theme: GlowTheme
    var big = true
    var accent = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: big ? 22 : 14, weight: .heavy)).tracking(-0.4)
                .foregroundStyle(accent ? theme.onControl : theme.accent)
                .padding(.horizontal, big ? 10 : 9)
                .padding(.vertical, big ? 3 : 4)
                .background(accent ? theme.control : theme.tint, in: RoundedRectangle(cornerRadius: big ? 11 : 9, style: .continuous))
                .contentTransition(.numericText())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens a picker")
    }
}

struct EditorChip<Label: View>: View {
    let theme: GlowTheme?
    var onRemove: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) { label() }
            Button(action: onRemove) {
                Image(systemName: "xmark").font(.system(size: 9, weight: .heavy)).opacity(0.5)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove")
        }
        .font(Glow.body(12.5, weight: .bold))
        .foregroundStyle(theme?.accent ?? Glow.ink)
        .padding(.leading, 10).padding(.trailing, 6).padding(.vertical, 6)
        .background(theme?.tint ?? Glow.paper, in: Capsule())
    }
}

struct EditorDashedChip: View {
    let text: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text).font(Glow.body(12.5, weight: .bold)).foregroundStyle(Glow.ink)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .overlay(Capsule().strokeBorder(Glow.inkDim, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
        }
        .buttonStyle(.plain)
    }
}

struct EditorToggle: View {
    @Binding var isOn: Bool
    let theme: GlowTheme

    var body: some View {
        Toggle("", isOn: $isOn).labelsHidden().tint(theme.control)
    }
}

struct EditorExtraRow<Right: View>: View {
    let theme: GlowTheme
    let icon: String
    let title: String
    let subtitle: String
    var first = false
    @ViewBuilder var right: () -> Right

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 13, weight: .heavy))
                .foregroundStyle(theme.accent)
                .frame(width: 32, height: 32)
                .background(theme.tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Glow.body(14, weight: .bold))
                Text(subtitle).font(Glow.body(12, weight: .regular)).foregroundStyle(Glow.inkSoft)
            }
            Spacer(minLength: 8)
            right()
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .overlay(alignment: .top) { if !first { Rectangle().fill(Glow.hairline).frame(height: 1) } }
    }
}

struct EditorSectionLabel<Right: View>: View {
    let n: Int
    let title: String
    @ViewBuilder var right: () -> Right

    var body: some View {
        HStack(spacing: 8) {
            Text("\(n)").font(Glow.body(11, weight: .heavy)).foregroundStyle(Glow.onInk)
                .frame(width: 20, height: 20)
                .background(Glow.ink, in: Circle())
            Text(title).font(Glow.body(14, weight: .heavy))
            Spacer()
            right()
        }
        .padding(.horizontal, 4)
        .padding(.top, 20)
        .padding(.bottom, 8)
        .accessibilityAddTraits(.isHeader)
    }
}

extension EditorSectionLabel where Right == EmptyView {
    init(n: Int, title: String) {
        self.init(n: n, title: title) { EmptyView() }
    }
}

struct EditorCloseButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Glow.ink)
                .frame(width: 38, height: 38)
                .background(Glow.card, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }
}

// MARK: - Flow layout

/// Wraps children onto lines — the sentence, chips and presets.
struct EditorFlowLayout: Layout {
    var spacing: CGFloat = 4
    var lineSpacing: CGFloat = 4

    private struct Line { var items: [(index: Int, size: CGSize)] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func lines(for subviews: Subviews, width: CGFloat) -> [Line] {
        var result: [Line] = [Line()]
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if !result[result.count - 1].items.isEmpty && result[result.count - 1].width + spacing + size.width > width {
                result.append(Line())
            }
            var line = result[result.count - 1]
            line.width += (line.items.isEmpty ? 0 : spacing) + size.width
            line.height = max(line.height, size.height)
            line.items.append((i, size))
            result[result.count - 1] = line
        }
        return result
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let ls = lines(for: subviews, width: width)
        let height = ls.reduce(0) { $0 + $1.height } + CGFloat(max(ls.count - 1, 0)) * lineSpacing
        let widest = ls.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for item in line.items {
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y + (line.height - item.size.height) / 2),
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }
}

// MARK: - Focus segmented control (README §18.7)

/// Focus / Ticking over / Resting. A selected Focus is ink-filled; the others
/// use the white thumb.
struct FocusSegmented: View {
    @Binding var selection: GoalFocus

    var body: some View {
        HStack(spacing: 0) {
            ForEach([GoalFocus.focus, .tickingOver, .resting], id: \.self) { state in
                let on = selection == state
                Button { withAnimation(.snappy) { selection = state } } label: {
                    Text(state.label).font(Glow.body(12.5, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.85)
                        .foregroundStyle(on ? (state == .focus ? Glow.onInk : Glow.ink) : Glow.inkSoft)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(state == .focus ? Glow.ink : Glow.card)
                                    .shadow(color: .black.opacity(0.1), radius: 1, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Glow.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
