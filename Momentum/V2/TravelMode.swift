//
//  TravelMode.swift
//  Momentum — v2 design
//
//  Away from home for a day, or in another time zone: Today asks once whether to keep
//  home goals on. While travel mode is on, wherever you're staying counts as Home for
//  "Only at home" and Home moments. It turns itself off when you're back.
//

import SwiftUI
import MomentumKit

@MainActor
@Observable
final class TravelStore {
    static let shared = TravelStore()
    private static let key = "v2.travel"
    /// Away from home this long before Today asks.
    nonisolated static let awayThreshold: TimeInterval = 20 * 3600

    struct State: Codable, Equatable {
        var isOn = false
        /// When you last left Home (a saved place).
        var awaySince: Date?
        /// The time zone you're in at home.
        var homeZone: String?
        /// "Not now" on this trip. Cleared when you're back.
        var declined = false
    }

    private(set) var state: State
    var isOn: Bool { state.isOn }

    private init() {
        state = UserDefaults.v2.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State()
    }

    func set(_ on: Bool) {
        var s = state
        s.isOn = on
        if on { s.declined = false }
        update(s)
    }

    func decline() {
        var s = state
        s.declined = true
        update(s)
    }

    // MARK: Signals

    func leftHome(now: Date = .now) {
        guard state.awaySince == nil else { return }
        var s = state
        s.awaySince = now
        update(s)
    }

    /// Back at Home: travel mode ends. Says so if it was on.
    func arrivedHome(zone: String = TimeZone.current.identifier) {
        let wasOn = state.isOn
        update(Self.arrived(state, zone: zone))
        if wasOn { ToastConfig.post("Welcome home. Travel mode is off") }
    }

    /// Call when the app comes to the front. Learns the home time zone, and ends a trip
    /// that was only told by the time zone once you're back in it.
    func noteTimeZone(_ zone: String = TimeZone.current.identifier, homeSaved: Bool) {
        let next = Self.noting(state, zone: zone, homeSaved: homeSaved)
        let ended = state.isOn && !next.isOn
        update(next)
        if ended { ToastConfig.post("Back in your time zone. Travel mode is off") }
    }

    private func update(_ s: State) {
        guard s != state else { return }
        state = s
        if let data = try? JSONEncoder().encode(s) { UserDefaults.v2.set(data, forKey: Self.key) }
    }

    // MARK: Rules (pure, for tests)

    nonisolated static func arrived(_ s: State, zone: String) -> State {
        State(isOn: false, awaySince: nil, homeZone: zone, declined: false)
    }

    nonisolated static func noting(_ s: State, zone: String, homeSaved: Bool) -> State {
        var s = s
        guard let home = s.homeZone else { s.homeZone = zone; return s }
        // With no Home saved, the time zone is all there is to go on.
        if zone == home, !homeSaved, s.isOn || s.declined {
            s.isOn = false
            s.declined = false
        }
        return s
    }

    /// Whether Today should ask. `affected` = goals that only show at Home.
    nonisolated static func shouldOffer(_ s: State, now: Date, zone: String, homeSaved: Bool, atHome: Bool,
                                        affected: Int) -> Bool {
        guard !s.isOn, !s.declined, affected > 0, !atHome else { return false }
        let otherZone = s.homeZone.map { $0 != zone } ?? false
        let longAway = homeSaved && (s.awaySince.map { now.timeIntervalSince($0) >= awayThreshold } ?? false)
        return otherZone || longAway
    }

    // MARK: What it changes

    /// Where Today thinks you are. While travelling you're Home, unless at a saved place.
    nonisolated static func effectivePlace(_ place: MomentPlace?, travelling: Bool) -> MomentPlace? {
        guard travelling else { return place }
        return place == .work || place == .gym ? place : .home
    }

    var effectivePlace: MomentPlace? { Self.effectivePlace(PlaceStore.shared.current, travelling: isOn) }

    /// Active goals that only come up at Home: an "Only at home" limit, or every
    /// moment that offers them needs Home.
    static func homeOnlyGoals(_ goals: [Goal], moments: [Moment]? = nil) -> [Goal] {
        let moments = moments ?? MomentStore.shared.moments
        return goals.filter { goal in
            guard goal.status == .active, goal.focusState != .resting else { return false }
            if goal.v2Settings?.limits.contains(.onlyAtHome) == true { return true }
            let theme = goal.glowTheme.momentTheme
            let offering = moments.filter { $0.isEnabled && !$0.conditions.isEmpty && $0.includes(goalID: goal.id, theme: theme) }
            return !offering.isEmpty && offering.allSatisfy(needsHome)
        }
    }

    nonisolated static func needsHome(_ moment: Moment) -> Bool {
        moment.conditions.contains { c in
            switch c {
            case .place(let p): p == .home
            case .places(let ps): ps == [.home]
            default: false
            }
        }
    }

    /// For Today: the goals to name when asking, or nil when it shouldn't ask.
    func offer(goals: [Goal], now: Date = .now) -> [Goal]? {
        let places = PlaceStore.shared
        let affected = Self.homeOnlyGoals(goals)
        let ask = Self.shouldOffer(state, now: now, zone: TimeZone.current.identifier,
                                   homeSaved: places.places[.home] != nil,
                                   atHome: places.current == .home, affected: affected.count)
        return ask ? affected : nil
    }
}

// MARK: - Today cards

/// "Travelling? Meditate waits for Home."
struct TravelOfferCard: View {
    let goals: [Goal]
    private let store = TravelStore.shared

    private var names: String { ListFormatter.localizedString(byJoining: goals.prefix(3).map(\.title)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "airplane")
                    .font(Glow.body(15, weight: .bold))
                    .foregroundStyle(Glow.accent)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("TRAVELLING?").font(Glow.label(10)).tracking(1.3).foregroundStyle(Glow.inkSoft)
                    Text("\(names) \(goals.count == 1 ? "only shows" : "only show") at home. Keep \(goals.count == 1 ? "it" : "them") on Today while you're away?")
                        .font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }
                VStack(alignment: .leading, spacing: 8) { buttons }
            }
            .buttonStyle(.plain)
            .padding(.leading, 34)
        }
        .padding(14)
        .glowCard(radius: 18)
    }

    @ViewBuilder
    private var buttons: some View {
                Button { withAnimation { store.set(true) } } label: {
                    Text("Keep on Today").font(Glow.body(13, weight: .heavy)).foregroundStyle(Glow.onInk)
                        .fixedSize()
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Glow.ink, in: Capsule())
                }
                Button("Not now") { withAnimation { store.decline() } }
                    .font(Glow.body(13, weight: .bold)).foregroundStyle(Glow.inkSoft)
                    .padding(.horizontal, 8).padding(.vertical, 6)
    }
}

/// A thin line while travel mode is on.
struct TravelOnBanner: View {
    private let store = TravelStore.shared

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "airplane").font(Glow.body(12, weight: .bold)).accessibilityHidden(true)
            Text("Travel mode: home goals stay on Today").font(Glow.body(12.5, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Turn off") { withAnimation { store.set(false) } }
                .font(Glow.body(12.5, weight: .heavy))
                .buttonStyle(.plain)
        }
        .foregroundStyle(Glow.inkSoft)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Glow.card.opacity(0.6), in: Capsule())
    }
}
