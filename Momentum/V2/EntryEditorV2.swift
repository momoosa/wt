//
//  EntryEditorV2.swift
//  Momentum — v2 design
//
//  Adding time by hand, and fixing an entry that's already there. One sheet for both,
//  in the goal's theme: how long, when, and a note.
//

import SwiftUI
import SwiftData
import MomentumKit

struct EntryEditorV2: View {
    private enum Mode {
        case add(GoalSession, Day)
        case edit(HistoricalSession)
    }

    private let mode: Mode
    private let goal: Goal
    private let onAdded: (HistoricalSession) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var duration: TimeInterval
    /// nil: it just ended, so the start follows the length.
    @State private var start: Date?
    @State private var note: String
    @FocusState private var noteFocused: Bool

    init(adding session: GoalSession, goal: Goal, day: Day, onAdded: @escaping (HistoricalSession) -> Void = { _ in }) {
        self.onAdded = onAdded
        mode = .add(session, day)
        self.goal = goal
        _duration = State(initialValue: 30 * 60)
        _start = State(initialValue: nil)
        _note = State(initialValue: "")
    }

    init(editing entry: HistoricalSession, goal: Goal) {
        onAdded = { _ in }
        mode = .edit(entry)
        self.goal = goal
        _duration = State(initialValue: max(60, entry.endDate.timeIntervalSince(entry.startDate)))
        _start = State(initialValue: entry.startDate)
        _note = State(initialValue: entry.notes ?? "")
    }

    private static let quick = [5, 10, 15, 30, 45, 60, 90, 120]
    private var theme: GlowTheme { goal.glowTheme }
    private var minutes: Int { max(1, Int((duration / 60).rounded())) }

    private var isNew: Bool { if case .add = mode { true } else { false } }

    private var allowed: ClosedRange<Date> {
        if case .add(_, let day) = mode { return day.startDate...max(day.startDate, min(day.endDate, .now)) }
        return .distantPast ... .now
    }

    private var resolvedStart: Date {
        start ?? max(allowed.lowerBound, allowed.upperBound.addingTimeInterval(-duration))
    }
    private var end: Date { resolvedStart.addingTimeInterval(duration) }
    /// A minute's grace: pickers drop the seconds.
    private var endsInFuture: Bool { end > Date.now.addingTimeInterval(60) }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: 14) {
                    lengthCard
                    whenCard
                    noteCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .scrollDismissesKeyboard(.interactively)
            saveButton
        }
        .foregroundStyle(Glow.ink)
        .background(Glow.paper.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }

    private var topBar: some View {
        HStack {
            EditorCloseButton { dismiss() }
            Spacer()
            VStack(spacing: 1) {
                Text(isNew ? "ADD ENTRY" : "EDIT ENTRY").font(Glow.label(10)).tracking(1.4).foregroundStyle(Glow.inkSoft)
                Text(goal.title).font(Glow.body(15, weight: .heavy)).lineLimit(1)
            }
            Spacer()
            Color.clear.frame(width: 38, height: 38)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    // MARK: How long

    private var lengthCard: some View {
        VStack(spacing: 16) {
            HStack {
                step("minus", label: "Five minutes less", by: -5).disabled(minutes <= 1)
                Spacer()
                Text(EditorFormat.minutes(minutes))
                    .font(Glow.heading(40)).monospacedDigit()
                    .contentTransition(.numericText(value: Double(minutes)))
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                step("plus", label: "Five minutes more", by: 5)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(Self.quick, id: \.self) { value in
                    Button { set(minutes: value) } label: {
                        Text(EditorFormat.minutes(value))
                            .font(Glow.body(12.5, weight: .heavy))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(minutes == value ? theme.ink : .white.opacity(0.45), in: Capsule())
                            .foregroundStyle(minutes == value ? .white : theme.ink)
                    }
                    .accessibilityAddTraits(minutes == value ? .isSelected : [])
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.ink)
        .padding(16)
        .background(theme.gradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func step(_ symbol: String, label: String, by amount: Int) -> some View {
        Button {
            // Lands on fives: 12 → 15, 12 → 10.
            let next = amount > 0 ? (minutes / 5 + 1) * 5 : ((minutes + 4) / 5 - 1) * 5
            set(minutes: next)
        } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .heavy))
                .frame(width: 48, height: 48)
                .background(.white.opacity(0.5), in: Circle())
        }
        .accessibilityLabel(label)
    }

    private func set(minutes value: Int) {
        withAnimation(.snappy(duration: 0.25)) { duration = TimeInterval(min(max(value, 1), 24 * 60) * 60) }
        HapticFeedbackManager.trigger(.light)
    }

    // MARK: When

    private var whenCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            GlowSectionLabel(text: "When")
            if isNew {
                HStack(spacing: 6) {
                    option("Just finished", selected: start == nil) { start = nil }
                    option("Earlier", selected: start != nil) { start = start ?? resolvedStart }
                }
            }
            if start != nil {
                DatePicker("Started", selection: Binding(get: { resolvedStart }, set: { start = $0 }), in: allowed,
                           displayedComponents: isNew ? [.hourAndMinute] : [.date, .hourAndMinute])
                    .font(Glow.body(14, weight: .bold))
                    .tint(theme.accent)
            }
            Text(endsInFuture
                 ? "That would end at \(end.formatted(date: .omitted, time: .shortened)), which hasn't happened yet."
                 : "\(resolvedStart.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))")
                .font(Glow.body(13, weight: .bold)).monospacedDigit()
                .foregroundStyle(endsInFuture ? Glow.bad : Glow.inkSoft)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard()
    }

    private func option(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy(duration: 0.25), action) } label: {
            Text(title).font(Glow.body(13, weight: .heavy))
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(selected ? theme.tint : Glow.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(selected ? theme.accent : Glow.inkSoft)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Note

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            GlowSectionLabel(text: "Note")
            TextField("Optional", text: $note, axis: .vertical)
                .font(Glow.body(14.5, weight: .semibold))
                .lineLimit(2...6)
                .focused($noteFocused)
        }
        .padding(16)
        .glowCard()
        .contentShape(Rectangle())
        .onTapGesture { noteFocused = true }
    }

    // MARK: Save

    private var saveButton: some View {
        Button(action: save) {
            Text(isNew ? "ADD \(EditorFormat.minutes(minutes).uppercased())" : "SAVE ENTRY")
                .font(Glow.body(15, weight: .heavy)).tracking(1.2)
                .foregroundStyle(Glow.onInk)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 56)
                .background(endsInFuture ? Glow.inkDim : Glow.ink, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(endsInFuture)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func save() {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var added: HistoricalSession?
        switch mode {
        case .add(let session, let day):
            let entry = HistoricalSession(title: "\(goal.title) - Manual Entry", start: resolvedStart, end: end,
                                          healthKitType: nil, needsHealthKitRecord: false, notes: text.isEmpty ? nil : text)
            entry.goalIDs = [session.goalID]
            modelContext.insert(entry)
            day.add(historicalSession: entry)
            added = entry
        case .edit(let entry):
            entry.startDate = resolvedStart
            entry.endDate = end
            entry.notes = text.isEmpty ? nil : text
        }
        if modelContext.safeSave() {
            HapticFeedbackManager.trigger(.success)
            if let added { onAdded(added) }
        }
        dismiss()
    }
}

extension View {
    /// A system `Form` or `List` on the v2 paper, with cards and type to match.
    func glowForm() -> some View {
        scrollContentBackground(.hidden)
            .background(Glow.paper.ignoresSafeArea())
            .font(Glow.body(15, weight: .semibold))
            .tint(Glow.good)
    }
}
