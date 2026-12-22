//
//  MomentEditorView.swift
//  Momentum — v2 design
//
//  Name + conditions + membership (whole themes, single goals, exclusions).
//  Not designed in the handoff (§13) — a plain, native form until it is.
//

import SwiftUI
import MomentumKit

struct MomentEditorView: View {
    @State var moment: Moment
    let goals: [Goal]
    var onSave: (Moment) -> Void
    var onDelete: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var addingCondition = false

    var body: some View {
        Form {
            Section("Name") {
                TextField("e.g. You just got home", text: $moment.name)
            }

            Section {
                ForEach(Array(moment.conditions.enumerated()), id: \.offset) { index, condition in
                    ConditionRow(condition: Binding(
                        get: { moment.conditions[index] },
                        set: { moment.conditions[index] = $0 }
                    ), goals: goals)
                }
                .onDelete { moment.conditions.remove(atOffsets: $0) }
                Menu {
                    Button("Place", systemImage: "location.fill") { moment.conditions.append(.place(.home)) }
                    Button("Time of day", systemImage: "clock.fill") { moment.conditions.append(.timeWindow(start: 17 * 60, end: 21 * 60, days: [])) }
                    Button("Weather", systemImage: "cloud.sun.fill") { moment.conditions.append(.weather(.dry)) }
                    Button("Free time in calendar", systemImage: "calendar") { moment.conditions.append(.freeGap(minMinutes: 20)) }
                    Button("After a meeting", systemImage: "calendar.badge.clock") { moment.conditions.append(.afterMeetingEnds(minGap: 15, windowMinutes: 10)) }
                    Button("Work-from-home day", systemImage: "house.fill") { moment.conditions.append(.wfhDay) }
                    Button("Focus", systemImage: "moon.fill") { moment.conditions.append(.focus(.personal)) }
                    Button("Activity rings", systemImage: "figure.walk") { moment.conditions.append(.ringsBelow(exerciseMinutes: 30)) }
                    Button("How you feel", systemImage: "face.smiling") { moment.conditions.append(.mood(.low)) }
                    Button("Before bedtime", systemImage: "bed.double.fill") { moment.conditions.append(.beforeBedtime(minutes: 60)) }
                    if let first = goals.first {
                        Button("After another goal", systemImage: "link") { moment.conditions.append(.afterGoalCompleted(goalID: first.id, withinMinutes: 180)) }
                    }
                } label: {
                    Label("Add condition", systemImage: "plus.circle.fill")
                }
            } header: {
                Text("When — all of these")
            } footer: {
                Text("Momentum only reads calendar times, never titles.")
            }

            Section {
                ForEach(GlowTheme.allCases) { theme in
                    Toggle(isOn: Binding(
                        get: { moment.includedThemes.contains(theme.momentTheme) },
                        set: { on in
                            if on { moment.includedThemes.insert(theme.momentTheme) } else { moment.includedThemes.remove(theme.momentTheme) }
                        }
                    )) {
                        Label("All \(theme.displayName)", systemImage: theme.symbol)
                    }
                    .tint(theme.accent)
                }
            } header: {
                Text("Whole themes")
            } footer: {
                Text("New goals in these themes join automatically.")
            }

            Section("Goals") {
                ForEach(goals, id: \.id) { goal in
                    let viaTheme = moment.includedThemes.contains(goal.glowTheme.momentTheme)
                    let included = viaTheme ? !moment.excludedGoals.contains(goal.id) : moment.includedGoals.contains(goal.id)
                    Button {
                        toggle(goal, viaTheme: viaTheme, included: included)
                    } label: {
                        HStack {
                            GlowGlyphTile(symbol: goal.glowSymbol, theme: goal.glowTheme, size: 28)
                            VStack(alignment: .leading) {
                                Text(goal.title).foregroundStyle(Glow.ink)
                                if viaTheme {
                                    Text(included ? "via \(goal.glowTheme.displayName)" : "excluded")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: included ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(included ? goal.glowTheme.accent : Glow.inkDim)
                        }
                    }
                }
            }

            Section("Nudges") {
                Stepper("Up to \(moment.maxNudgesPerDay) a day", value: $moment.maxNudgesPerDay, in: 0...5)
                Toggle("Lock distractions while a nudge waits", isOn: $moment.locksDistractions)
            }

            if MomentStore.shared.moments.contains(where: { $0.id == moment.id }) {
                Section {
                    Button("Delete moment", role: .destructive) { onDelete(moment.id) }
                }
            }
        }
        .glowForm()
        .navigationTitle(moment.name.isEmpty ? "New moment" : moment.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { onSave(moment) }
                    .disabled(moment.name.trimmingCharacters(in: .whitespaces).isEmpty || moment.conditions.isEmpty)
            }
        }
    }

    private func toggle(_ goal: Goal, viaTheme: Bool, included: Bool) {
        if viaTheme {
            if included { moment.excludedGoals.insert(goal.id) } else { moment.excludedGoals.remove(goal.id) }
        } else {
            if included { moment.includedGoals.remove(goal.id) } else { moment.includedGoals.insert(goal.id) }
        }
    }
}

private struct ConditionRow: View {
    @Binding var condition: MomentCondition
    let goals: [Goal]

    var body: some View {
        switch condition {
        case .place(let p):
            VStack(alignment: .leading, spacing: 6) {
                Picker(selection: Binding(get: { p }, set: { condition = .place($0) })) {
                    ForEach(MomentPlace.allCases, id: \.self) { Text($0.displayName).tag($0) }
                } label: { Label("Place", systemImage: condition.symbol) }
                UnsetPlacesNote(places: [p])
            }

        case .timeWindow(let start, let end, let days):
            VStack(alignment: .leading) {
                Label("Time of day", systemImage: condition.symbol)
                DatePicker("From", selection: Binding(get: { date(start) }, set: { condition = .timeWindow(start: minutes($0), end: end, days: days) }),
                           displayedComponents: .hourAndMinute)
                DatePicker("Until", selection: Binding(get: { date(end) }, set: { condition = .timeWindow(start: start, end: minutes($0), days: days) }),
                           displayedComponents: .hourAndMinute)
                Picker("Days", selection: Binding(get: { dayPreset(days) }, set: { condition = .timeWindow(start: start, end: end, days: $0.days) })) {
                    ForEach(DayPreset.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }

        case .weather(let w):
            Picker(selection: Binding(get: { w }, set: { condition = .weather($0) })) {
                ForEach(MomentWeather.allCases, id: \.self) { Text($0.displayName).tag($0) }
            } label: { Label("Weather", systemImage: condition.symbol) }

        case .freeGap(let m):
            Stepper(value: Binding(get: { m }, set: { condition = .freeGap(minMinutes: $0) }), in: 5...120, step: 5) {
                Label("\(m)+ min free", systemImage: condition.symbol)
            }

        case .afterMeetingEnds(let gap, let window):
            Stepper(value: Binding(get: { gap }, set: { condition = .afterMeetingEnds(minGap: $0, windowMinutes: window) }), in: 5...60, step: 5) {
                Label("After a meeting · \(gap)+ min free", systemImage: condition.symbol)
            }

        case .wfhDay:
            Label("Work-from-home day (no office or travel event)", systemImage: condition.symbol)

        case .focus(let f):
            Picker(selection: Binding(get: { f }, set: { condition = .focus($0) })) {
                ForEach(MomentFocus.allCases, id: \.self) { Text($0.displayName).tag($0) }
            } label: { Label("Focus", systemImage: condition.symbol) }

        case .ringsBelow(let m):
            Stepper(value: Binding(get: { m }, set: { condition = .ringsBelow(exerciseMinutes: $0) }), in: 5...90, step: 5) {
                Label("Under \(m) exercise min today", systemImage: condition.symbol)
            }

        case .mood(let m):
            Picker(selection: Binding(get: { m }, set: { condition = .mood($0) })) {
                ForEach(MomentMood.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            } label: { Label("Feeling", systemImage: condition.symbol) }

        case .beforeBedtime(let m):
            Stepper(value: Binding(get: { m }, set: { condition = .beforeBedtime(minutes: $0) }), in: 15...120, step: 15) {
                Label("\(m) min before bed", systemImage: condition.symbol)
            }

        case .afterGoalCompleted(let id, let within):
            Picker(selection: Binding(get: { id }, set: { condition = .afterGoalCompleted(goalID: $0, withinMinutes: within) })) {
                ForEach(goals, id: \.id) { Text($0.title).tag($0.id) }
            } label: { Label("After", systemImage: condition.symbol) }

        // Built in the moment builder (README §19); the list shows them read-only.
        case .places, .weathers, .timeWindows, .moods, .focuses, .duringGoal, .afterGoalProgress:
            Label(condition.label, systemImage: condition.symbol)
        }
    }

    enum DayPreset: String, CaseIterable {
        case every = "Every day", weekdays = "Weekdays", weekends = "Weekends"
        var days: Set<Int> {
            switch self {
            case .every: []
            case .weekdays: [2, 3, 4, 5, 6]
            case .weekends: [1, 7]
            }
        }
    }

    private func dayPreset(_ days: Set<Int>) -> DayPreset {
        DayPreset.allCases.first { $0.days == days } ?? .every
    }

    private func date(_ minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: (minutes / 60) % 24, minute: minutes % 60, second: 0, of: .now) ?? .now
    }

    private func minutes(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}
