//
//  PlaceSetupSheet.swift
//  Momentum — v2 design
//
//  Sets home, work or the gym: from where you're standing, or by searching for the address,
//  so you can set home while you're out. Opened from Places (Me and Settings) and from a
//  moment's "Where" when that place isn't set yet.
//

import CoreLocation
import MapKit
import MomentumKit
import SwiftUI

struct PlaceSetupSheet: View {
    let kind: MomentPlace
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var search = AddressSearch()
    @State private var busy = false
    @State private var problem: Problem?

    private enum Problem: Identifiable {
        case locationOff, noFix, notFound
        var id: Self { self }
    }

    private var noun: String { kind == .home ? "home" : kind == .work ? "work" : "the gym" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        Task { await useCurrentLocation() }
                    } label: {
                        HStack {
                            Label("I'm at \(noun) now", systemImage: "location.fill")
                            if busy { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(busy)
                } footer: {
                    Text("Uses where your phone is right now.")
                }

                Section {
                    TextField("Search for an address", text: $search.query)
                        .textContentType(.fullStreetAddress)
                        .autocorrectionDisabled()
                    ForEach(search.results, id: \.self) { result in
                        Button {
                            Task { await choose(result) }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.title).foregroundStyle(Glow.ink)
                                if !result.subtitle.isEmpty {
                                    Text(result.subtitle).font(.caption).foregroundStyle(Glow.inkSoft)
                                }
                            }
                        }
                        .disabled(busy)
                    }
                } header: {
                    Text("Or find it")
                } footer: {
                    Text("Your places stay on your phone.")
                }
            }
            .glowForm()
            .navigationTitle("Set \(kind.displayName.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .alert(title, isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                if problem == .locationOff {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
                Button("OK", role: .cancel) {}
            } message: {
                Text(message)
            }
        }
    }

    private var title: String {
        switch problem {
        case .locationOff: "Location is off for Momentum"
        case .noFix: "Couldn't find where you are"
        case .notFound: "Couldn't find that address"
        case nil: ""
        }
    }

    private var message: String {
        switch problem {
        case .locationOff: "Turn on location for Momentum in Settings, or search for the address instead."
        case .noFix: "Your phone didn't get a location in time. Try again, or search for the address instead."
        case .notFound: "Try another search."
        case nil: ""
        }
    }

    private var radius: Double { kind == .work ? 200 : 100 }

    private func useCurrentLocation() async {
        busy = true
        defer { busy = false }
        guard let location = await PlaceMonitor.shared.currentLocation() else {
            let auth = PlaceMonitor.shared.authorization
            problem = (auth == .denied || auth == .restricted) ? .locationOff : .noFix
            return
        }
        save(location.coordinate, standingInIt: true)
    }

    private func choose(_ completion: MKLocalSearchCompletion) async {
        busy = true
        defer { busy = false }
        let response = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start()
        guard let coordinate = response?.mapItems.first?.location.coordinate else { problem = .notFound; return }
        save(coordinate, standingInIt: false)
    }

    private func save(_ coordinate: CLLocationCoordinate2D, standingInIt: Bool) {
        let size = PlaceStore.shared.places[kind]?.radius ?? radius
        // The Wi-Fi stays: a pin moved to the right spot is still the same home.
        PlaceStore.shared.set(kind, SavedPlace(latitude: coordinate.latitude, longitude: coordinate.longitude, radius: size,
                                               wifi: PlaceStore.shared.places[kind]?.wifi))
        if standingInIt { PlaceStore.shared.entered(kind) }
        onSaved()
        dismiss()
    }
}

/// Address suggestions as you type.
@MainActor
@Observable
final class AddressSearch: NSObject, MKLocalSearchCompleterDelegate {
    var query = "" {
        didSet { query.isEmpty ? (results = []) : (completer.queryFragment = query) }
    }
    private(set) var results: [MKLocalSearchCompletion] = []
    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let found = Array(completer.results.prefix(6))
        Task { @MainActor in self.results = self.query.isEmpty ? [] : found }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in self.results = [] }
    }
}

/// Under a moment's "Where": a place it uses that hasn't been set, with a way to set it.
struct UnsetPlacesNote: View {
    let places: [MomentPlace]
    @State private var store = PlaceStore.shared
    @State private var setting: MomentPlace?

    var body: some View {
        let unset = places.filter { PlaceStore.kinds.contains($0) && store.places[$0] == nil }
        if !unset.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(unset, id: \.self) { kind in
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.slash").foregroundStyle(Glow.inkSoft)
                        Text("\(kind.displayName) isn't set yet")
                            .font(Glow.body(12.5)).foregroundStyle(Glow.inkSoft)
                        Spacer(minLength: 6)
                        Button("Set \(kind.displayName.lowercased())") { setting = kind }
                            .font(Glow.body(12.5, weight: .heavy))
                            .buttonStyle(.plain)
                            .foregroundStyle(Glow.ink)
                            .frame(minHeight: 36)
                    }
                }
            }
            .sheet(item: $setting) { kind in
                PlaceSetupSheet(kind: kind)
            }
        }
    }
}

extension MomentPlace: @retroactive Identifiable {
    public var id: String { rawValue }
}
