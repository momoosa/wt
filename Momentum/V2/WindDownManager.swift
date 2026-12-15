//
//  WindDownManager.swift
//  Momentum — v2 design
//
//  README §6.15. Opt-in screen-free hour before bed. Bedtime comes from
//  HealthKit sleep history (typical in-bed time over 14 nights), or is set once.
//  Chosen apps rest until morning; screen-free goals rank first on Today.
//

import SwiftUI
import HealthKit
import FamilyControls
import ManagedSettings
import DeviceActivity
import MomentumKit

struct WindDownSettings: Codable, Equatable {
    enum Source: String, Codable, CaseIterable { case health, manual }
    var enabled = false
    var source: Source = .health
    var manualBedtimeMinute = 23 * 60
    var inferredBedtimeMinute: Int?
    var windowMinutes = 60
    var wakeMinute = 7 * 60
    var screenFreeGoalIDs: Set<UUID> = []
    var restingApps: Data?   // encoded FamilyActivitySelection
}

@MainActor
@Observable
final class WindDownManager {
    static let shared = WindDownManager()
    static let activityName = DeviceActivityName(rawValue: "momentum.winddown")

    private var stored: WindDownSettings

    var settings: WindDownSettings {
        get { stored }
        set {
            guard newValue != stored else { return }
            stored = newValue
            save()
            apply()
        }
    }

    private let healthStore = HKHealthStore()
    private let store = ManagedSettingsStore(named: ManagedSettingsStore.Name(rawValue: "momentum.winddown"))

    private init() {
        if let data = UserDefaults.v2.data(forKey: V2Keys.windDown),
           let s = try? JSONDecoder().decode(WindDownSettings.self, from: data) {
            stored = s
        } else {
            stored = WindDownSettings()
        }
    }

    var bedtimeMinute: Int {
        settings.source == .health ? (settings.inferredBedtimeMinute ?? settings.manualBedtimeMinute) : settings.manualBedtimeMinute
    }

    var windowStartMinute: Int { (bedtimeMinute - settings.windowMinutes + 1440) % 1440 }

    func minutesToBedtime(_ now: Date = .now) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let nowMin = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        var diff = bedtimeMinute - nowMin
        if diff < -12 * 60 { diff += 1440 }
        if diff > 12 * 60 { diff -= 1440 }
        return diff
    }

    /// From window start until wake-up.
    func isResting(_ now: Date = .now) -> Bool {
        guard settings.enabled else { return false }
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let start = windowStartMinute, end = settings.wakeMinute
        return start > end ? (m >= start || m < end) : (m >= start && m < end)
    }

    var restingSelection: FamilyActivitySelection {
        get {
            guard let d = settings.restingApps, let s = try? JSONDecoder().decode(FamilyActivitySelection.self, from: d) else {
                return FamilyActivitySelection()
            }
            return s
        }
        set { settings.restingApps = try? JSONEncoder().encode(newValue) }
    }

    // MARK: Enforcement

    /// Apply or lift the shield for now, and keep the nightly schedule registered
    /// so the monitor extension (if installed) enforces it while the app is closed.
    func apply(now: Date = .now) {
        guard ScreenTimeManager.shared.isAuthorized else { return }
        if isResting(now) {
            let s = restingSelection
            store.shield.applications = s.applicationTokens.isEmpty ? nil : s.applicationTokens
            store.shield.applicationCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)
            store.shield.webDomains = s.webDomainTokens.isEmpty ? nil : s.webDomainTokens
        } else {
            store.clearAllSettings()
        }
        scheduleMonitoring()
    }

    /// "5 more minutes" — once a night.
    func snooze(minutes: Int = 5) {
        let key = "v2.windDownSnoozed." + RecapCoordinator.dayKey(.now)
        guard !UserDefaults.v2.bool(forKey: key) else { return }
        UserDefaults.v2.set(true, forKey: key)
        store.clearAllSettings()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(minutes * 60))
            self?.apply()
        }
    }

    private func scheduleMonitoring() {
        let center = DeviceActivityCenter()
        center.stopMonitoring([Self.activityName])
        guard settings.enabled else { return }
        let start = windowStartMinute
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: start / 60, minute: start % 60),
            intervalEnd: DateComponents(hour: settings.wakeMinute / 60, minute: settings.wakeMinute % 60),
            repeats: true
        )
        try? center.startMonitoring(Self.activityName, during: schedule)
    }

    // MARK: Bedtime from HealthKit

    /// Typical in-bed start over the last 14 nights (median, minutes after midnight, evening-relative).
    func refreshBedtimeFromHealth() async {
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return }
        do {
            try await healthStore.requestAuthorization(toShare: [], read: [type])
        } catch { return }

        let start = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        guard let samples = try? await descriptor.result(for: healthStore) else { return }

        // First in-bed/asleep sample per night (nights keyed by the date 6 h earlier).
        let cal = Calendar.current
        var firstPerNight: [Date: Date] = [:]
        for s in samples {
            let night = cal.startOfDay(for: s.startDate.addingTimeInterval(-6 * 3600))
            if firstPerNight[night] == nil || s.startDate < firstPerNight[night]! { firstPerNight[night] = s.startDate }
        }
        let minutes = firstPerNight.values.map { d -> Int in
            let c = cal.dateComponents([.hour, .minute], from: d)
            let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            return m < 12 * 60 ? m + 1440 : m // after midnight counts as late evening
        }.sorted()
        guard !minutes.isEmpty else { return }
        settings.inferredBedtimeMinute = minutes[minutes.count / 2] % 1440
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) { UserDefaults.v2.set(data, forKey: V2Keys.windDown) }
    }
}

// MARK: - Settings screen

struct WindDownView: View {
    let goals: [Goal]
    @State private var manager = WindDownManager.shared
    @State private var pickingApps = false
    @State private var draft = FamilyActivitySelection()

    var body: some View {
        Form {
            Section {
                Toggle("Wind down before bed", isOn: $manager.settings.enabled)
            } footer: {
                Text("Chosen apps rest until morning. Screen-free goals move to the top of Today.")
            }

            if manager.settings.enabled {
                Section("Bedtime") {
                    Picker("From", selection: $manager.settings.source) {
                        Text("Apple Health").tag(WindDownSettings.Source.health)
                        Text("Set it myself").tag(WindDownSettings.Source.manual)
                    }
                    if manager.settings.source == .health {
                        LabeledContent("Typical bedtime", value: hhmm(manager.bedtimeMinute))
                        Button("Read sleep history again") { Task { await manager.refreshBedtimeFromHealth() } }
                    } else {
                        DatePicker("Bedtime", selection: Binding(
                            get: { date(manager.settings.manualBedtimeMinute) },
                            set: { manager.settings.manualBedtimeMinute = minutes($0) }
                        ), displayedComponents: .hourAndMinute)
                    }
                    Picker("Start winding down", selection: $manager.settings.windowMinutes) {
                        ForEach([30, 45, 60, 90], id: \.self) { Text("\($0) min before").tag($0) }
                    }
                    DatePicker("Apps wake up", selection: Binding(
                        get: { date(manager.settings.wakeMinute) },
                        set: { manager.settings.wakeMinute = minutes($0) }
                    ), displayedComponents: .hourAndMinute)
                }

                Section {
                    Button {
                        draft = manager.restingSelection
                        pickingApps = true
                    } label: {
                        LabeledContent("Apps that rest", value: restingSummary)
                    }
                } footer: {
                    Text("Apps already in Screen Time Downtime don't need adding.")
                }

                Section("Screen-free goals") {
                    ForEach(goals.filter { $0.status == .active }, id: \.id) { goal in
                        Toggle(goal.title, isOn: Binding(
                            get: { manager.settings.screenFreeGoalIDs.contains(goal.id) },
                            set: { on in
                                if on { manager.settings.screenFreeGoalIDs.insert(goal.id) } else { manager.settings.screenFreeGoalIDs.remove(goal.id) }
                            }
                        ))
                        .tint(goal.glowTheme.control)
                    }
                }
            }
        }
        .glowForm()
        .navigationTitle("Wind down")
        .familyActivityPicker(isPresented: $pickingApps, selection: $draft)
        .onChange(of: pickingApps) { _, open in
            if !open { manager.restingSelection = draft }
        }
        .task {
            if manager.settings.enabled, manager.settings.source == .health, manager.settings.inferredBedtimeMinute == nil {
                await manager.refreshBedtimeFromHealth()
            }
        }
    }

    private var restingSummary: String {
        let s = manager.restingSelection
        let n = s.applicationTokens.count + s.categoryTokens.count
        return n == 0 ? "None" : "\(n) selected"
    }

    private func hhmm(_ m: Int) -> String { String(format: "%02d:%02d", (m / 60) % 24, m % 60) }
    private func date(_ m: Int) -> Date { Calendar.current.date(bySettingHour: (m / 60) % 24, minute: m % 60, second: 0, of: .now) ?? .now }
    private func minutes(_ d: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}
