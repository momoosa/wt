//
//  PlacesView.swift
//  Momentum — v2 design
//
//  Me → Places: set home, work and the gym from where you're standing, and the arrival
//  nudge that follows.
//

import CoreLocation
import MomentumKit
import SwiftUI
import UserNotifications

struct PlacesView: View {
    @State private var store = PlaceStore.shared
    @State private var busy: MomentPlace?
    @State private var failed = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Right now", value: nowText)
            } footer: {
                Text(PlaceMonitor.shared.authorization == .authorizedAlways || store.places.isEmpty
                     ? "Momentum hears when you arrive or leave, even while it's closed. Your location stays on your phone."
                     : "Allow location “Always” in Settings so Momentum knows when you arrive while it's closed.")
            }

            ForEach(PlaceStore.kinds, id: \.self) { kind in
                Section(kind.displayName) {
                    if let place = store.places[kind] {
                        Picker("Size", selection: Binding(get: { place.radius }, set: { r in
                            var changed = place; changed.radius = r; store.set(kind, changed)
                        })) {
                            ForEach(PlaceStore.radii, id: \.self) { Text("\(Int($0)) m").tag($0) }
                        }
                        Button("Move it to where I am") { Task { await setHere(kind, radius: place.radius) } }
                            .disabled(busy != nil)
                        Button("Remove", role: .destructive) { store.set(kind, nil) }
                    } else {
                        Button {
                            Task { await setHere(kind, radius: kind == .work ? 200 : 100) }
                        } label: {
                            HStack {
                                Text("I'm at \(kind == .home ? "home" : kind == .work ? "work" : "the gym") now")
                                if busy == kind { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(busy != nil)
                    }
                }
            }
        }
        .glowForm()
        .navigationTitle("Places")
        .alert("Couldn't find where you are", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check that Momentum can use your location in Settings, then try again.")
        }
    }

    private var nowText: String {
        switch store.current {
        case nil: "No places yet"
        case .out?: "Not at a saved place"
        case let place?: "At \(place.displayName.lowercased())"
        }
    }

    private func setHere(_ kind: MomentPlace, radius: Double) async {
        busy = kind
        defer { busy = nil }
        guard let location = await PlaceMonitor.shared.currentLocation() else { failed = true; return }
        store.set(kind, SavedPlace(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude, radius: radius))
        // You're standing in it.
        store.entered(kind)
    }
}

/// Arriving at a place with a moment for it: one quiet nudge naming the goal that fits.
@MainActor
enum PlaceArrival {
    static let id = "v2-arrival"

    static func arrived(at place: MomentPlace, now: Date = .now) {
        guard V2Settings.isEnabled, UIApplication.shared.applicationState != .active else { return }
        let key = "v2.arrival.\(place.rawValue)." + now.yearMonthDayID(with: .current)
        guard !UserDefaults.v2.bool(forKey: key) else { return }
        let context = MomentContext(now: now, place: place)
        let moments = MomentStore.shared.moments.filter { m in
            m.isActive(in: context) && m.conditions.contains { c in
                switch c {
                case .place(let p): p == place
                case .places(let ps): ps.contains(place)
                default: false
                }
            }
        }
        guard !moments.isEmpty, let snapshot = WidgetTodaySnapshot.load(),
              snapshot.dayID == now.yearMonthDayID(with: .current) else { return }
        // Today's order, first goal one of those moments offers.
        for item in snapshot.items {
            guard let goalID = UUID(uuidString: item.goalID),
                  let moment = moments.first(where: { $0.includes(goalID: goalID, theme: (GlowTheme(rawValue: item.theme) ?? .side).momentTheme) }),
                  V2NotificationGate.shouldSchedule(goalID: goalID, at: now) else { continue }
            UserDefaults.v2.set(true, forKey: key)
            let content = UNMutableNotificationContent()
            content.title = moment.name
            content.body = "\(item.title) fits now."
            content.userInfo = ["goalId": item.goalID]
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
            return
        }
    }

    /// True when the response was to an arrival nudge: it opens the goal.
    static func handle(_ response: UNNotificationResponse) -> Bool {
        guard response.notification.request.identifier == id else { return false }
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let goalID = response.notification.request.content.userInfo["goalId"] as? String {
            PendingOpen.shared.target = .goal(goalID)
        }
        return true
    }
}
