//
//  FinishByViews.swift
//  Momentum — v2 design
//
//  Choosing a "Finish by" time, the live countdown, and what's asked once it runs out.
//

import MomentumKit
import SwiftUI

/// "Finish by 18:00 · 1:12:04", red for the last half hour.
struct FinishByTag: View {
    let promise: FinishBy
    var font: Font = Glow.body(12, weight: .heavy)

    var body: some View {
        // Redraws when it turns urgent and when it runs out; the clock runs itself.
        TimelineView(.explicit([promise.deadline.addingTimeInterval(-FinishBy.urgentWindow), promise.deadline])) { _ in
            let now = Date.now, urgent = FinishBy.isUrgent(promise.deadline, at: now)
            HStack(spacing: 5) {
                Image(systemName: "flag.checkered").font(.system(size: 10, weight: .black))
                Text(promise.deadline, format: .dateTime.hour().minute())
                if now < promise.deadline {
                    Text(timerInterval: now...promise.deadline, countsDown: true).monospacedDigit()
                        .opacity(0.8)
                } else {
                    Text("Time's up")
                }
            }
            .font(font)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 9).padding(.vertical, 5)
            .foregroundStyle(urgent ? Color.white : Color(glowHex: 0x1C1C1E))
            .background(urgent ? Color(glowHex: 0xC0392B) : .white.opacity(0.75), in: Capsule())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Finish by \(promise.deadline.formatted(date: .omitted, time: .shortened))")
    }
}

/// "Finish by…" in a goal's menu, or its choices once promised.
struct FinishByMenuItems: View {
    let session: GoalSession
    var onPick: () -> Void

    var body: some View {
        if FinishByStore.shared.promise(for: session.goal?.id) != nil {
            Button("Change finish time", systemImage: "flag.checkered", action: onPick)
            Button("Drop the deadline", systemImage: "xmark") { withAnimation { FinishByStore.shared.letGo() } }
        } else {
            Button("Finish by…", systemImage: "flag.checkered", action: onPick)
        }
    }
}

struct FinishBySheet: View {
    let session: GoalSession

    @Environment(\.dismiss) private var dismiss
    @State private var opened = Date.now
    @State private var time = Date.now
    @State private var bounty = 0
    private let store = FinishByStore.shared
    private let lead: (seconds: TimeInterval, isTimed: Bool)

    init(session: GoalSession) {
        self.session = session
        lead = session.finishByLead
    }

    private var theme: GlowTheme { session.glowTheme }
    private var earliest: Date { FinishBy.earliest(lead: lead.isTimed ? lead.seconds : 0, now: opened) }
    private var latest: Date { FinishBy.latest(now: opened) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Finish by").font(Glow.heading(26)).foregroundStyle(Glow.ink)
                    Text(lead.isTimed ? "\(session.title) needs \(EditorFormat.minutes(Int(lead.seconds / 60)))." : session.title)
                        .font(Glow.body(14)).foregroundStyle(Glow.inkSoft)
                }

                if earliest > latest {
                    Text("There isn't enough of today left for this one.")
                        .font(Glow.body(15, weight: .bold)).foregroundStyle(Glow.ink)
                } else {
                    picker
                }
            }
            .padding(20)
            .padding(.top, 8)
        }
        .background(Glow.paper.ignoresSafeArea())
        .onAppear {
            let kept = store.promise(for: session.goal?.id)
            time = kept?.deadline ?? options.first ?? earliest
            if let kept { bounty = kept.bounty }
        }
    }

    private var options: [Date] { FinishBy.options(lead: lead.isTimed ? lead.seconds : 0, now: opened) }

    @ViewBuilder private var picker: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.self) { option in
                chip(option.formatted(date: .omitted, time: .shortened), isOn: option == time) { time = option }
            }
        }
        DatePicker("Another time", selection: $time, in: earliest...latest, displayedComponents: .hourAndMinute)
            .font(Glow.body(15, weight: .bold))
            .padding(14).glowCard(radius: 16)

        if BountyStore.shared.isAvailable {
            VStack(alignment: .leading, spacing: 10) {
                Label("Bounty", systemImage: "key.fill").font(Glow.body(15, weight: .bold)).foregroundStyle(Glow.ink)
                HStack(spacing: 8) {
                    ForEach(BountyStore.choices, id: \.self) { minutes in
                        chip(minutes == 0 ? "None" : "\(minutes) min", isOn: minutes == bounty) { bounty = minutes }
                    }
                }
                Text("Finish in time to earn minutes on your paired apps. Best for goals you put off, not ones you already enjoy.")
                    .font(Glow.body(12.5)).foregroundStyle(Glow.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14).glowCard(radius: 16)
        }

        Text(note).font(Glow.body(13)).foregroundStyle(Glow.inkSoft)

        Button(action: commit) {
            Text("I'll finish by \(time.formatted(date: .omitted, time: .shortened))")
                .font(Glow.heading(16))
                .foregroundStyle(theme.onControl)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(theme.control, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var note: String {
        var text = "You'll get one alert at \(time.addingTimeInterval(-lead.seconds).formatted(date: .omitted, time: .shortened)), "
            + (lead.isTimed ? "the latest you can start and still make it." : "with \(EditorFormat.minutes(Int(lead.seconds / 60))) left.")
        if time.addingTimeInterval(-lead.seconds) <= opened.addingTimeInterval(30) { text = "To make it, start right away." }
        if let other = store.current, other.goalID != session.goal?.id {
            text += " This replaces \(other.title) by \(other.deadline.formatted(date: .omitted, time: .shortened))."
        }
        return text
    }

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Glow.body(14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(isOn ? Glow.onInk : Glow.ink)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(isOn ? Glow.ink : Glow.card, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func commit() {
        guard let goal = session.goal else { return }
        withAnimation {
            store.commit(FinishBy(goalID: goal.id, sessionID: session.id, dayID: Date.now.yearMonthDayID(with: .current),
                                  title: session.title, theme: theme.rawValue, symbol: goal.glowSymbol,
                                  deadline: time, lead: lead.seconds, isTimed: lead.isTimed,
                                  bounty: BountyStore.shared.isAvailable ? bounty : 0))
        }
        dismiss()
    }
}

/// Goal detail's row: set a deadline, or see and change the one you have.
struct FinishByRow: View {
    let session: GoalSession
    var onPick: () -> Void

    var body: some View {
        let promise = FinishByStore.shared.promise(for: session.goal?.id)
        HStack(spacing: 10) {
            Button(action: onPick) {
                HStack(spacing: 10) {
                    Image(systemName: "flag.checkered").font(.system(size: 15, weight: .bold))
                        .foregroundStyle(session.glowTheme.accent).frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Finish by").font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.ink)
                        Text(promise.map { $0.bounty > 0 ? "Finish in time to earn \($0.bounty) min of apps" : "One alert at the last safe start" }
                             ?? "Give yourself a deadline today")
                            .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                    }
                    Spacer(minLength: 4)
                    if promise == nil {
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Glow.inkDim)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let promise {
                Menu { FinishByMenuItems(session: session, onPick: onPick) } label: {
                    FinishByTag(promise: promise).background(Glow.paper2, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .glowCard(radius: 16)
    }
}

/// Minutes waiting to be spent, or the time left on the ones being spent.
struct BountyCard: View {
    private let store = BountyStore.shared
    @State private var failed = false

    var body: some View {
        if store.isOpen() || (store.minutes >= BountyStore.chunk && store.isAvailable) {
            HStack(spacing: 12) {
                Image(systemName: store.isOpen() ? "lock.open.fill" : "key.fill").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Glow.accent).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    if let until = store.openUntil, store.isOpen() {
                        Text("Your apps are open").font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.ink)
                        Text("Until \(until.formatted(date: .omitted, time: .shortened))").font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                    } else {
                        Text("\(EditorFormat.minutes(store.minutes)) earned").font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.ink)
                        Text("For finishing in time").font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                    }
                }
                Spacer(minLength: 4)
                if !store.isOpen() {
                    Button { withAnimation { failed = !store.spend() } } label: {
                        Text("Use \(BountyStore.chunk) min").font(Glow.body(13, weight: .heavy)).foregroundStyle(Glow.onInk)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(Glow.ink, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .glowCard(radius: 16)
            .alert("Couldn't open your apps", isPresented: $failed) {} message: {
                Text("iOS wouldn't time the \(BountyStore.chunk) minutes, so nothing was spent. Try again in a moment.")
            }
        }
    }
}

/// Asks once about a deadline that ran out: a new time, or let it go.
struct FinishByPrompt: ViewModifier {
    let session: (UUID) -> GoalSession?
    @Binding var picking: GoalSession?

    func body(content: Content) -> some View {
        let store = FinishByStore.shared
        content
            .alert("Time's up for \(store.missed?.title ?? "your goal")",
                   isPresented: Binding(get: { store.missed != nil }, set: { if !$0 { store.missed = nil } }),
                   presenting: store.missed) { missed in
                Button("Pick a new time") { picking = session(missed.goalID) }
                Button("Let it go", role: .cancel) {}
            } message: { _ in
                Text("It happens. Give it another time, or leave it for today.")
            }
            .sheet(item: $picking) { session in
                FinishBySheet(session: session)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
    }
}
