//
//  GoalHistoryChecklistV2.swift
//  Momentum — v2 design
//
//  Goal detail cards that used to live only in the classic screen: the session
//  history (edit / delete entries across recent days) and the goal's checklist
//  (tick, add, rename, delete). The checklist card is reused, compact, in Now playing.
//

import Combine
import EventKit
import SwiftUI
import SwiftData
import MomentumKit

// MARK: - History

struct GoalHistoryCardV2: View {
    let goal: Goal
    var days = 30

    @Environment(\.modelContext) private var modelContext
    @State private var showAll = false
    @State private var editing: HistoricalSession?
    @State private var toDelete: Entry?

    private static let collapsedCount = 5
    private var theme: GlowTheme { goal.glowTheme }

    struct Entry: Identifiable {
        let session: HistoricalSession
        let day: Day?
        var id: String { session.id }
    }

    /// Every entry for this goal in the last `days` days, newest first.
    private var entries: [Entry] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        // Two sessions on one Day both list that Day's entries, so keep each entry once:
        // repeated IDs made SwiftUI draw rows under the wrong day.
        var seen = Set<String>()
        return (goal.goalSessions ?? [])
            .filter { ($0.day?.startDate ?? .distantPast) >= cutoff }
            .flatMap { s in s.historicalSessions.map { Entry(session: $0, day: s.day) } }
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.session.startDate > $1.session.startDate }
    }

    /// Steps and calories are a count per day, with no timed entries.
    private var isCounted: Bool { goal.targetUnit == .steps || goal.targetUnit == .kilocalories }

    struct DayTotal: Identifiable {
        let date: Date
        let value: Double
        let target: Double
        var id: Date { date }
    }

    /// One row per day for count goals, newest first. A day with two sessions keeps the higher count.
    private var dayTotals: [DayTotal] {
        let cal = Calendar.current
        let cutoff = cal.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        var byDay: [Date: DayTotal] = [:]
        for s in goal.goalSessions ?? [] {
            guard let start = s.day?.startDate, start >= cutoff, start <= .now else { continue }
            let day = cal.startOfDay(for: start)
            let total = DayTotal(date: day, value: s.currentValue, target: s.unifiedTargetValue)
            if let old = byDay[day], old.value >= total.value { continue }
            byDay[day] = total
        }
        return byDay.values.filter { $0.value > 0 }.sorted { $0.date > $1.date }
    }

    var body: some View {
        if isCounted { countedBody } else { timedBody }
    }

    private var countedBody: some View {
        let all = dayTotals
        let visible = showAll ? all : Array(all.prefix(Self.collapsedCount))
        let unit = goal.targetUnit.label
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                GlowSectionLabel(text: "History")
                Spacer()
                if !all.isEmpty {
                    Text("Last \(days) days").font(Glow.body(11.5)).foregroundStyle(Glow.inkSoft).fixedSize()
                }
            }
            .padding(.bottom, 6)
            if all.isEmpty {
                Text("Days with \(unit) from Apple Health show up here.")
                    .font(Glow.body(13)).foregroundStyle(Glow.inkSoft)
                    .padding(.vertical, 8)
            } else {
                ForEach(visible) { day in
                    let met = day.target > 0 && day.value >= day.target
                    HStack(spacing: 10) {
                        Image(systemName: met ? "checkmark" : "heart.fill")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(met ? theme.accent : Color.pink)
                            .frame(width: 26, height: 26)
                            .background(theme.tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Text(Self.dayTitle(day.date))
                            .font(Glow.body(13.5, weight: .bold))
                        Spacer(minLength: 0)
                        Text("\(Int(day.value).formatted()) \(unit)")
                            .font(Glow.body(13, weight: .heavy)).monospacedDigit()
                            .foregroundStyle(Glow.inkSoft)
                    }
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(met ? "Target met" : "")
                }
                if all.count > Self.collapsedCount {
                    Button {
                        withAnimation(.snappy) { showAll.toggle() }
                    } label: {
                        Text(showAll ? "Show less" : "Show all \(all.count)")
                            .font(Glow.body(13, weight: .heavy)).foregroundStyle(theme.accent)
                            .frame(maxWidth: .infinity).padding(.top, 10)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .glowCard(radius: 18)
    }

    private var timedBody: some View {
        let all = entries
        let visible = showAll ? all : Array(all.prefix(Self.collapsedCount))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                GlowSectionLabel(text: "History")
                Spacer()
                if !all.isEmpty {
                    Text("Last \(days) days").font(Glow.body(11.5)).foregroundStyle(Glow.inkSoft).fixedSize()
                }
            }
            .padding(.bottom, 6)

            if all.isEmpty {
                Text("Sessions you log or time show up here.")
                    .font(Glow.body(13)).foregroundStyle(Glow.inkSoft)
                    .padding(.vertical, 8)
            } else {
                ForEach(Array(visible.enumerated()), id: \.element.id) { index, entry in
                    row(entry, first: index == 0 || !Calendar.current.isDate(entry.session.startDate, inSameDayAs: visible[index - 1].session.startDate))
                }
                if all.count > Self.collapsedCount {
                    Button {
                        withAnimation(.snappy) { showAll.toggle() }
                    } label: {
                        Text(showAll ? "Show less" : "Show all \(all.count)")
                            .font(Glow.body(13, weight: .heavy)).foregroundStyle(theme.accent)
                            .frame(maxWidth: .infinity).padding(.top, 10)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .glowCard(radius: 18)
        .sheet(item: $editing) { session in
            EntryEditorV2(editing: session, goal: goal)
        }
        .confirmationDialog("Delete this entry?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible, presenting: toDelete) { entry in
            Button("Delete", role: .destructive) { delete(entry) }
        } message: { entry in
            Text(entry.session.healthKitType != nil
                 ? "It's from Apple Health — it comes back on the next sync unless you delete it in Health too."
                 : "Its time comes off this goal's day.")
        }
    }

    private func row(_ entry: Entry, first: Bool) -> some View {
        let s = entry.session
        let isTick = s.notes == V2Tick.marker
        let fromHealth = s.healthKitType != nil
        return VStack(alignment: .leading, spacing: 4) {
            if first {
                Text(Self.dayTitle(s.startDate).uppercased())
                    .font(Glow.label(9.5)).tracking(1.1).foregroundStyle(Glow.inkSoft)
                    .padding(.top, 10)
            }
            HStack(spacing: 10) {
                Image(systemName: fromHealth ? "heart.fill" : (isTick ? "checkmark" : "timer"))
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(fromHealth ? Color.pink : theme.accent)
                    .frame(width: 26, height: 26)
                    .background(theme.tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(isTick ? s.endDate.formatted(date: .omitted, time: .shortened)
                                : "\(s.startDate.formatted(date: .omitted, time: .shortened)) – \(s.endDate.formatted(date: .omitted, time: .shortened))")
                        .font(Glow.body(13.5, weight: .bold))
                    if fromHealth || (s.notes?.isEmpty == false && !isTick) {
                        Text(fromHealth ? "Apple Health" : (s.notes ?? ""))
                            .font(Glow.body(11.5)).foregroundStyle(Glow.inkSoft).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Text(isTick ? "Tick" : Self.duration(s.duration))
                    .font(Glow.body(13, weight: .heavy)).monospacedDigit()
                    .foregroundStyle(Glow.inkSoft)
                Menu {
                    if !fromHealth && !isTick {
                        Button("Edit", systemImage: "pencil") { editing = s }
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) { toDelete = entry }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(Glow.inkSoft)
                        .frame(width: 30, height: 30).contentShape(Rectangle())
                }
                .accessibilityLabel("Entry actions")
            }
            .padding(.vertical, 4)
        }
    }

    private func delete(_ entry: Entry) {
        withAnimation {
            entry.day?.historicalSessions?.removeAll { $0.id == entry.session.id }
            modelContext.delete(entry.session)
        }
        _ = modelContext.safeSave()
        toDelete = nil
    }

    static func dayTitle(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }

    static func duration(_ seconds: TimeInterval) -> String {
        if seconds < 60 { return "\(max(Int(seconds), 0))s" }
        let m = Int((seconds / 60).rounded())
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(max(m, 0))m"
    }
}

// MARK: - Checklist

enum ChecklistV2 {
    /// Today's ticks for each of the goal's items — added for new items, removed for deleted ones.
    static func sync(_ session: GoalSession, context: ModelContext) {
        guard let goal = session.goal else { return }
        let items = goal.checklistItems ?? []
        let ids = Set(items.map(\.id))
        var list = session.checklist ?? []
        for stale in list where stale.checklistItem.map({ !ids.contains($0.id) }) ?? true {
            context.delete(stale)
        }
        list.removeAll { $0.checklistItem.map { !ids.contains($0.id) } ?? true }
        let have = Set(list.compactMap { $0.checklistItem?.id })
        for item in items where !have.contains(item.id) {
            let tick = ChecklistItemSession(checklistItem: item, session: session)
            context.insert(tick)
            list.append(tick)
        }
        if list.count != (session.checklist ?? []).count || list.map(\.id) != (session.checklist ?? []).map(\.id) {
            session.checklist = list
        }
    }

    static func add(_ title: String, to goal: Goal, session: GoalSession?, context: ModelContext) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let item = ChecklistItem(title: trimmed, goal: goal)
        context.insert(item)
        RemindersSyncService.pushNew(item, goal: goal)
        if goal.checklistItems == nil { goal.checklistItems = [] }
        goal.checklistItems?.append(item)
        if let session { sync(session, context: context) }
        _ = context.safeSave()
    }

    static func delete(_ item: ChecklistItem, session: GoalSession?, context: ModelContext) {
        RemindersSyncService.deleteReminder(for: item)
        item.goal?.checklistItems?.removeAll { $0.id == item.id }
        context.delete(item)
        if let session { sync(session, context: context) }
        _ = context.safeSave()
    }

    static func toggle(_ tick: ChecklistItemSession) {
        tick.isCompleted.toggle()
        if tick.checklistItem?.remindersIdentifier != nil {
            RemindersSyncService.pushCompletionToReminders(item: tick)
        }
    }
}

/// The goal's checklist for today's session. `compact` hides editing (Now playing).
struct ChecklistCardV2: View {
    let goal: Goal
    let session: GoalSession
    var compact = false

    @Environment(\.modelContext) private var modelContext
    @State private var newTitle = ""
    @State private var renaming: ChecklistItem?
    @State private var renameText = ""
    @FocusState private var addFocused: Bool
    @State private var sheet: LinkSheet?
    /// The linked Reminders list; nil until loaded, or if it was deleted.
    @State private var listName: String?
    @State private var listColor: Color?

    private enum LinkSheet: Identifiable { case link, paywall; var id: Self { self } }

    private var theme: GlowTheme { goal.glowTheme }
    private var isLinked: Bool { goal.linkedRemindersListID != nil }

    /// Today's ticks in the goal's item order, grouped by section name.
    private var ticks: [ChecklistItemSession] {
        let order = Dictionary((goal.checklistItems ?? []).enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        return (session.checklist ?? [])
            .filter { $0.checklistItem != nil }
            .sorted { (order[$0.checklistItem!.id] ?? 0) < (order[$1.checklistItem!.id] ?? 0) }
    }

    var body: some View {
        let list = ticks
        let done = list.filter(\.isCompleted).count
        let groups = Dictionary(grouping: list) { $0.checklistItem?.group ?? "" }
        let groupNames = list.compactMap { $0.checklistItem?.group }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                GlowSectionLabel(text: "Checklist")
                Spacer()
                if !list.isEmpty {
                    Text("\(done) of \(list.count)").font(Glow.body(12, weight: .heavy)).foregroundStyle(Glow.inkSoft).fixedSize()
                }
            }
            if !list.isEmpty {
                GlowPaceBar(fraction: Double(done) / Double(list.count), track: Glow.paper2, fill: theme.accent, height: 4)
                    .padding(.top, 8).padding(.bottom, 4)
            }

            ForEach(groupNames, id: \.self) { name in
                if !name.isEmpty {
                    Text(name.uppercased()).font(Glow.label(9.5)).tracking(1.1).foregroundStyle(Glow.inkSoft)
                        .padding(.top, 10)
                }
                ForEach(groups[name] ?? [], id: \.id) { tick in row(tick) }
            }

            if !compact {
                addRow
                remindersRow
            }
        }
        .padding(16)
        .glowCard(radius: 18)
        .onAppear { ChecklistV2.sync(session, context: modelContext) }
        .task(id: goal.linkedRemindersListID) { await syncReminders() }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged).receive(on: RunLoop.main)) { _ in
            Task { await syncReminders() }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .link:
                RemindersListLinkSheet(goal: goal, session: session)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            case .paywall:
                PremiumPaywallSheet()
            }
        }
        .alert("Rename item", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Item", text: $renameText)
            Button("Save") {
                let t = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let item = renaming, !t.isEmpty {
                    item.title = t
                    RemindersSyncService.pushTitle(item)
                    _ = modelContext.safeSave()
                }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private func row(_ tick: ChecklistItemSession) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { ChecklistV2.toggle(tick) }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: tick.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(tick.isCompleted ? theme.accent : Glow.inkDim)
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 2) {
                    Text(tick.checklistItem?.title ?? "")
                        .font(Glow.body(14, weight: .semibold))
                        .strikethrough(tick.isCompleted)
                        .foregroundStyle(tick.isCompleted ? Glow.inkSoft : Glow.ink)
                        .multilineTextAlignment(.leading)
                    if let notes = tick.checklistItem?.notes, !notes.isEmpty, !compact {
                        Text(notes).font(Glow.body(12)).foregroundStyle(Glow.inkSoft).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tick.isCompleted ? .isSelected : [])
        .contextMenu {
            if !compact, let item = tick.checklistItem {
                Button("Rename", systemImage: "pencil") { renameText = item.title; renaming = item }
                Button(item.remindersIdentifier == nil ? "Delete" : "Delete from Reminders too", systemImage: "trash", role: .destructive) {
                    withAnimation { ChecklistV2.delete(item, session: session, context: modelContext) }
                }
            }
        }
    }

    private var addRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").font(.system(size: 14, weight: .heavy))
                .foregroundStyle(theme.accent).frame(width: 20)
            TextField("Add an item", text: $newTitle)
                .font(Glow.body(14))
                .focused($addFocused)
                .submitLabel(.done)
                .onSubmit(add)
        }
        .padding(.top, 8)
    }

    /// "Link a Reminders list", or the linked list with its options.
    @ViewBuilder
    private var remindersRow: some View {
        let isPro = SubscriptionManager.shared.isSubscribed
        Group {
            if isLinked {
                Menu {
                    Button("Change list", systemImage: "arrow.left.arrow.right") { sheet = isPro ? .link : .paywall }
                    Button("Unlink", systemImage: "link.badge.minus", role: .destructive) {
                        RemindersSyncService.unlinkList(from: goal, context: modelContext)
                    }
                } label: {
                    HStack(spacing: 10) {
                        Circle().fill(listColor ?? Glow.inkDim).frame(width: 10, height: 10).frame(width: 20)
                        Text(listName.map { "Reminders list: \($0)" } ?? "Reminders list not available")
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "ellipsis").font(.system(size: 13, weight: .heavy))
                    }
                    .contentShape(Rectangle())
                }
            } else {
                Button { sheet = isPro ? .link : .paywall } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "link").font(.system(size: 13, weight: .heavy)).frame(width: 20)
                        Text("Link a Reminders list")
                        if !isPro { Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold)) }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
            }
        }
        .buttonStyle(.plain)
        .font(Glow.body(13))
        .foregroundStyle(Glow.inkSoft)
        .padding(.top, 14)
    }

    private func syncReminders() async {
        guard isLinked else { return }
        await RemindersSyncService.syncIfLinked(goal: goal, session: session, context: modelContext)
        let list = RemindersSyncService.list(for: goal)
        listName = list?.title
        listColor = list.map { Color(cgColor: $0.cgColor) }
    }

    private func add() {
        withAnimation(.snappy) { ChecklistV2.add(newTitle, to: goal, session: session, context: modelContext) }
        newTitle = ""
        addFocused = true
    }
}
