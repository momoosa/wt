//
//  PlaceStore.swift
//  Momentum — v2 design
//
//  Home, work and the gym, set once from where you are. iOS tells Momentum when you arrive
//  or leave (even while it's closed), which is what makes place moments and "Only at home"
//  work. Starts are noted with the place, so Momentum learns where each goal happens.
//

import CoreLocation
import Foundation
import NetworkExtension
import MomentumKit
import OSLog

struct SavedPlace: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var radius: Double
    /// The place's Wi-Fi network: being on it counts as being there, which is surer than
    /// GPS indoors. Optional, so places saved before it still load.
    var wifi: String? = nil
}

@MainActor
@Observable
final class PlaceStore {
    static let shared = PlaceStore()
    nonisolated static let kinds: [MomentPlace] = [.home, .work, .gym]
    static let radii: [Double] = [100, 200, 400]
    private static let placesKey = "v2.places", insideKey = "v2.placesInside", startsKey = "v2.placeStarts"

    private(set) var places: [MomentPlace: SavedPlace] = [:]
    /// Places iOS last said you're inside.
    private(set) var inside: Set<MomentPlace> = []
    /// Recent starts' places per goal, newest last.
    private var starts: [String: [String]] = [:]

    private init() {
        let d = UserDefaults.v2
        if let data = d.data(forKey: Self.placesKey),
           let raw = try? JSONDecoder().decode([String: SavedPlace].self, from: data) {
            places = Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in MomentPlace(rawValue: k).map { ($0, v) } })
        }
        inside = Set((d.stringArray(forKey: Self.insideKey) ?? []).compactMap(MomentPlace.init))
        starts = d.dictionary(forKey: Self.startsKey) as? [String: [String]] ?? [:]
    }

    /// Where you are: a saved place, `.out` when you're at none of them, nil with none saved.
    var current: MomentPlace? { Self.current(inside: inside, saved: Set(places.keys)) }

    nonisolated static func current(inside: Set<MomentPlace>, saved: Set<MomentPlace>) -> MomentPlace? {
        guard !saved.isEmpty else { return nil }
        return kinds.first { inside.contains($0) && saved.contains($0) } ?? .out
    }

    /// The saved places whose Wi-Fi this is.
    nonisolated static func onWiFi(_ ssid: String?, of places: [MomentPlace: SavedPlace]) -> Set<MomentPlace> {
        guard let ssid, !ssid.isEmpty else { return [] }
        return Set(places.compactMap { $0.value.wifi == ssid ? $0.key : nil })
    }

    /// Where you are from a fix and the Wi-Fi you're on: either one puts you inside a place.
    nonisolated static func inside(_ location: CLLocation?, ssid: String?, of places: [MomentPlace: SavedPlace]) -> Set<MomentPlace> {
        (location.map { inside($0, of: places) } ?? []).union(onWiFi(ssid, of: places))
    }

    /// The saved places a location falls in (with its accuracy counted in its favour).
    nonisolated static func inside(_ location: CLLocation, of places: [MomentPlace: SavedPlace]) -> Set<MomentPlace> {
        Set(places.compactMap { kind, place in
            let center = CLLocation(latitude: place.latitude, longitude: place.longitude)
            return location.distance(from: center) <= place.radius + min(location.horizontalAccuracy, 50) ? kind : nil
        })
    }

    // MARK: Setting places

    /// Moving a place forgets whether you were inside it: that was the old spot. iOS, a fresh
    /// fix and the Wi-Fi then say whether you're inside the new one ("I'm at home now" says
    /// so itself). A new size or Wi-Fi keeps it until the fix says otherwise.
    func set(_ kind: MomentPlace, _ place: SavedPlace?) {
        let moved = Self.isMove(from: places[kind], to: place)
        places[kind] = place
        if moved || place == nil {
            inside.remove(kind)
        }
        if moved { forgetStarts(at: kind) }
        save()
        PlaceMonitor.shared.sync()
        PlaceMonitor.shared.refresh()
    }

    func entered(_ kind: MomentPlace) {
        inside.insert(kind); saveInside()
        if kind == .home { TravelStore.shared.arrivedHome() }
    }
    func left(_ kind: MomentPlace) {
        inside.remove(kind); saveInside()
        if kind == .home { TravelStore.shared.leftHome() }
    }

    // MARK: Learning

    /// Notes where a goal was started; kept for its last 20 starts.
    func recordStart(goalID: UUID) {
        guard let place = current else { return }
        var list = starts[goalID.uuidString] ?? []
        list.append(place.rawValue)
        starts[goalID.uuidString] = Array(list.suffix(20))
        UserDefaults.v2.set(starts, forKey: Self.startsKey)
    }

    /// Starts noted at a place's old spot say nothing about the new one, so "Usually at home"
    /// is learned again from scratch.
    private func forgetStarts(at kind: MomentPlace) {
        starts = Self.starts(starts, forgetting: kind)
        UserDefaults.v2.set(starts, forKey: Self.startsKey)
    }

    nonisolated static func starts(_ starts: [String: [String]], forgetting kind: MomentPlace) -> [String: [String]] {
        starts.mapValues { $0.filter { $0 != kind.rawValue } }.filter { !$0.value.isEmpty }
    }

    /// Whether setting a place is a move. A new size, or a nudge under 50 m, isn't: what was
    /// learned there still holds. Setting one for the first time isn't either.
    nonisolated static func isMove(from old: SavedPlace?, to new: SavedPlace?) -> Bool {
        guard let old else { return false }
        guard let new else { return true }
        return CLLocation(latitude: old.latitude, longitude: old.longitude)
            .distance(from: CLLocation(latitude: new.latitude, longitude: new.longitude)) > 50
    }

    /// The places a goal's recent starts were at, oldest first.
    func startPlaces(for goalID: UUID) -> [MomentPlace] {
        (starts[goalID.uuidString] ?? []).compactMap(MomentPlace.init)
    }

    /// The saved place a goal is usually started at: 3+ times and most of its starts.
    func usualPlace(for goalID: UUID) -> MomentPlace? {
        Self.usual(in: (starts[goalID.uuidString] ?? []).compactMap(MomentPlace.init))
    }

    nonisolated static func usual(in list: [MomentPlace]) -> MomentPlace? {
        let counts = Dictionary(list.map { ($0, 1) }, uniquingKeysWith: +)
        guard let (place, n) = counts.max(by: { $0.value < $1.value }), place != .out,
              n >= 3, Double(n) >= Double(list.count) * 0.6 else { return nil }
        return place
    }

    private func save() {
        let raw = Dictionary(uniqueKeysWithValues: places.map { ($0.key.rawValue, $0.value) })
        UserDefaults.v2.set(try? JSONEncoder().encode(raw), forKey: Self.placesKey)
        saveInside()
    }

    private func saveInside() { UserDefaults.v2.set(inside.map(\.rawValue), forKey: Self.insideKey) }
}

/// Watches the saved places with iOS's region monitoring. Started at launch, so arrivals
/// that wake the app in the background are heard.
@MainActor
final class PlaceMonitor: NSObject, CLLocationManagerDelegate {
    static let shared = PlaceMonitor()
    private let manager = CLLocationManager()
    /// Everyone waiting on the next fix: opening the app and "I'm at home now" can overlap,
    /// and one mustn't cancel the other.
    private var waiting: [CheckedContinuation<CLLocation?, Never>] = []

    private func nextFix() async -> CLLocation? {
        await withCheckedContinuation { continuation in
            waiting.append(continuation)
            if waiting.count == 1 { manager.requestLocation() }
        }
    }

    private func deliver(_ location: CLLocation?) {
        let all = waiting
        waiting = []
        for c in all { c.resume(returning: location) }
    }

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    var authorization: CLAuthorizationStatus { manager.authorizationStatus }

    /// Call at launch.
    func start() {
        guard !PlaceStore.shared.places.isEmpty else { return }
        sync()
    }

    /// Matches what iOS watches to the saved places, and asks where you are now.
    func sync() {
        let saved = PlaceStore.shared.places
        for region in manager.monitoredRegions where MomentPlace(rawValue: region.identifier).map({ saved[$0] == nil }) ?? true {
            manager.stopMonitoring(for: region)
        }
        for (kind, place) in saved {
            let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude),
                                          radius: min(place.radius, manager.maximumRegionMonitoringDistance),
                                          identifier: kind.rawValue)
            manager.startMonitoring(for: region)
            manager.requestState(for: region)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        let id = region.identifier
        Task { @MainActor in
            guard let kind = MomentPlace(rawValue: id) else { return }
            switch state {
            case .inside: PlaceStore.shared.entered(kind)
            case .outside: PlaceStore.shared.left(kind)
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let id = region.identifier
        Task { @MainActor in
            guard let kind = MomentPlace(rawValue: id) else { return }
            PlaceStore.shared.entered(kind)
            PlaceArrival.arrived(at: kind)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        let id = region.identifier
        Task { @MainActor in MomentPlace(rawValue: id).map(PlaceStore.shared.left) }
    }

    /// On opening the app: one quick fix, checked against each place, in case iOS missed a
    /// crossing (it can, near a place's edge or right after it's saved).
    func refresh() {
        guard !PlaceStore.shared.places.isEmpty,
              [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) else { return }
        Task {
            async let fix = fixWithin(seconds: 15)
            async let ssid = Self.currentWiFi()
            let (location, network) = await (fix, ssid)
            // Neither heard back: leave things as they are.
            guard location != nil || network != nil else { return }
            let places = PlaceStore.shared.places
            let now = PlaceStore.inside(location, ssid: network, of: places)
            for kind in places.keys {
                if now.contains(kind) {
                    PlaceStore.shared.entered(kind)
                } else if location != nil {
                    // Only a fix says you've left: being off a Wi-Fi doesn't.
                    PlaceStore.shared.left(kind)
                }
            }
        }
    }

    /// The Wi-Fi network you're on, nil when on none (or when iOS won't say: it needs
    /// location access and the Wi-Fi entitlement).
    static func currentWiFi() async -> String? {
        await NEHotspotNetwork.fetchCurrent()?.ssid
    }

    // MARK: Where am I

    /// Asks for location (and, after, for "Always" so arrivals are heard while closed), then
    /// returns a fresh fix.
    func currentLocation() async -> CLLocation? {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
            for _ in 0..<60 where manager.authorizationStatus == .notDetermined { try? await Task.sleep(for: .milliseconds(500)) }
        }
        guard [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) else { return nil }
        let location = await fixWithin(seconds: 15)
        if manager.authorizationStatus == .authorizedWhenInUse { manager.requestAlwaysAuthorization() }
        return location
    }

    /// The next fix, or nil if none comes in time. On a timeout everyone waiting is told nil,
    /// so a request that never hears back can't leave "I'm at home now" spinning for good.
    private func fixWithin(seconds: Double) async -> CLLocation? {
        let timeout = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self.deliver(nil) }
        }
        let location = await nextFix()
        timeout.cancel()
        return location
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.deliver(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.deliver(nil) }
    }
}
