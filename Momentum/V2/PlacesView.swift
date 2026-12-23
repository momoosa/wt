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
    @State private var setting: MomentPlace?
    @State private var checkingWiFi: MomentPlace?
    @State private var noWiFi = false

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
                        wifiRow(kind, place)
                        Button("Change \(kind.displayName.lowercased())…") { setting = kind }
                        Button("Remove", role: .destructive) { store.set(kind, nil) }
                    } else {
                        Button("Set \(kind.displayName.lowercased())…") { setting = kind }
                    }
                }
            }
        }
        .glowForm()
        .navigationTitle("Places")
        .sheet(item: $setting) { kind in PlaceSetupSheet(kind: kind) }
        .alert("No Wi-Fi found", isPresented: $noWiFi) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Join the Wi-Fi there first. Momentum also needs location access to see which network you're on.")
        }
    }

    /// "Wi-Fi: Flat 4" with Remove, or "Use the Wi-Fi I'm on".
    @ViewBuilder
    private func wifiRow(_ kind: MomentPlace, _ place: SavedPlace) -> some View {
        if let wifi = place.wifi {
            LabeledContent("Wi-Fi", value: wifi)
                .swipeActions {
                    Button("Forget", role: .destructive) {
                        var changed = place; changed.wifi = nil; store.set(kind, changed)
                    }
                }
                .contextMenu {
                    Button("Forget this Wi-Fi", systemImage: "wifi.slash", role: .destructive) {
                        var changed = place; changed.wifi = nil; store.set(kind, changed)
                    }
                }
        } else {
            Button {
                Task { await useCurrentWiFi(kind, place) }
            } label: {
                HStack {
                    Label("Use the Wi-Fi I'm on", systemImage: "wifi")
                    if checkingWiFi == kind { Spacer(); ProgressView() }
                }
            }
            .disabled(checkingWiFi != nil)
        }
    }

    private func useCurrentWiFi(_ kind: MomentPlace, _ place: SavedPlace) async {
        checkingWiFi = kind
        defer { checkingWiFi = nil }
        // iOS only names the network for apps with location access.
        if PlaceMonitor.shared.authorization == .notDetermined { _ = await PlaceMonitor.shared.currentLocation() }
        guard let ssid = await PlaceMonitor.currentWiFi() else {
            noWiFi = true
            return
        }
        var changed = place
        changed.wifi = ssid
        store.set(kind, changed)
        store.entered(kind)
    }

    private var nowText: String {
        switch store.current {
        case nil: "No places yet"
        case .out?: "Not at a saved place"
        case let place?: "At \(place.displayName.lowercased())"
        }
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
