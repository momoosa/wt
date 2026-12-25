//
//  MeV2View.swift
//  Momentum — v2 design
//
//  README §6.10 + §7 settings. Signals Momentum reads, paired apps, wind-down,
//  notifications (budget + recap), and the way back to the full Settings.
//

import SwiftUI
import StoreKit
import MomentumKit

struct MeV2View: View {
    let goals: [Goal]
    let permissions: AppPermissionsViewModel
    var onOpenAllSettings: () -> Void
    var onReplayOnboarding: () -> Void
    /// Debug toasts switch to Today, where completion toasts appear.
    var onShowToday: () -> Void = {}

    @State private var paired = PairedAppsManager.shared
    @State private var windDown = WindDownManager.shared
    @AppStorage(V2Keys.useV2) private var useV2 = true
    @State private var crashReports = CrashReports.shared
    @State private var travel = TravelStore.shared
    @State private var restDays = RestDayStore.shared
    @Environment(\.requestReview) private var requestReview
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Me").font(Glow.heading(32)).padding(.top, 8)

                VStack(alignment: .leading, spacing: 10) {
                    GlowSectionLabel(text: "Signals Momentum reads")
                    signal("Location", "location.fill", "Home, desk, gym — for place moments", permissions.status(for: .location)) {
                        Task { await permissions.request(.location) }
                    }
                    signal("Calendar", "calendar", "Free gaps — times only, never titles", permissions.status(for: .calendar)) {
                        Task { await permissions.request(.calendar) }
                    }
                    signal("Notifications", "bell.fill", "One quiet nudge per moment", permissions.status(for: .notifications)) {
                        Task { await permissions.request(.notifications) }
                    }
                    HStack(spacing: 12) {
                        icon("cloud.sun.fill")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Weather").font(Glow.body(14, weight: .bold))
                            Text("Uses your location").font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                            WeatherCredit()
                        }
                        Spacer()
                        Image(systemName: "checkmark").foregroundStyle(Glow.good)
                    }
                }
                .padding(16)
                .glowCard()

                VStack(spacing: 0) {
                    link("Notifications", "bell.badge", V2Settings.budget.displayName) { NotificationSettingsV2View(goals: goals) }
                    Divider().padding(.leading, 56)
                    link("Places", "mappin.and.ellipse",
                         PlaceStore.shared.places.isEmpty ? "Not set" : PlaceStore.kinds.filter { PlaceStore.shared.places[$0] != nil }.map(\.displayName).joined(separator: ", ")) {
                        PlacesView()
                    }
                    Divider().padding(.leading, 56)
                    link("Paired apps", "key.fill",
                         paired.pairedThemes.isEmpty ? "Off" : paired.pairedThemes.map(\.displayName).joined(separator: ", ")) {
                        PairedAppsView()
                    }
                    Divider().padding(.leading, 56)
                    link("Wind down", "moon.zzz.fill",
                         windDown.settings.enabled ? "\(windDown.settings.windowMinutes) min before bed" : "Off") {
                        WindDownView(goals: goals)
                    }
                }
                .glowCard()

                VStack(spacing: 0) {
                    link("Your week", "chart.bar.fill", WeeklyReview.duration(thisWeek.total)) {
                        WeeklyReviewView(review: thisWeek)
                    }
                    Divider().padding(.leading, 56)
                    link("Rest days", "beach.umbrella.fill", restSummary) { RestDaysView() }
                    Divider().padding(.leading, 56)
                    Toggle(isOn: Binding(get: { travel.isOn }, set: { travel.set($0) })) {
                        HStack(spacing: 12) {
                            icon("airplane")
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Travel mode").font(Glow.body(14, weight: .bold))
                                Text("Home goals stay on Today while you're away")
                                    .font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
                            }
                        }
                    }
                    .padding(14)
                }
                .glowCard()

                Text("No points, no streaks to defend. Momentum counts minutes against weekly targets.")
                    .font(Glow.body(13)).foregroundStyle(Glow.inkSoft)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glowCard(fill: AnyShapeStyle(Glow.card.opacity(0.6)))

                VStack(spacing: 0) {
                    row("All settings", "gearshape.fill", action: onOpenAllSettings)
                    Divider().padding(.leading, 56)
                    row("Replay onboarding", "sparkles", action: onReplayOnboarding)
                    Divider().padding(.leading, 56)
                    row("Rate Momentum", "star.fill", action: rate)
                    Divider().padding(.leading, 56)
                    if !crashReports.files.isEmpty {
                        link("Crash reports", "ladybug.fill", "\(crashReports.files.count)") {
                            CrashReportsView()
                        }
                        Divider().padding(.leading, 56)
                    }
                    Toggle(isOn: $useV2) {
                        HStack(spacing: 12) {
                            icon("paintbrush.fill")
                            Text("Momentum v2 design").font(Glow.body(14, weight: .bold))
                        }
                    }
                    .padding(14)
                }
                .glowCard()

                #if DEBUG
                ScreenshotModeSection()
                DebugToastsSection(goals: goals, onShowToday: onShowToday)
                #endif
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 30)
        }
        .background(Glow.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task { await permissions.refresh() }
    }

    private var thisWeek: WeeklyReview {
        let calendar = WeeklyReview.calendar()
        let week = calendar.dateInterval(of: .weekOfYear, for: .now) ?? DateInterval(start: .now, duration: 7 * 86_400)
        return WeeklyReview.build(goals: goals, week: week, calendar: calendar)
    }

    private var restSummary: String {
        let upcoming = restDays.upcoming()
        if restDays.isRest(.now) { return "Today" }
        return upcoming.isEmpty ? "None planned" : "\(upcoming.count) coming up"
    }

    /// The App Store's review page; outside App Store installs (Xcode, TestFlight) the
    /// system rating prompt instead, which shows in Xcode builds.
    private func rate() {
        Task {
            if case .verified(let transaction)? = try? await AppTransaction.shared,
               let appID = transaction.appID,
               let url = URL(string: "https://apps.apple.com/app/id\(appID)?action=write-review") {
                openURL(url)
            } else {
                requestReview()
            }
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(Glow.ink)
            .frame(width: 32, height: 32)
            .background(Glow.paper2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func signal(_ title: String, _ symbol: String, _ reason: String, _ status: PermissionStatus, request: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            icon(symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Glow.body(14, weight: .bold))
                Text(reason).font(Glow.body(12)).foregroundStyle(Glow.inkSoft)
            }
            Spacer()
            switch status {
            case .granted:
                Image(systemName: "checkmark").foregroundStyle(Glow.good)
            case .notDetermined:
                Button("Allow", action: request).font(Glow.body(13, weight: .heavy)).buttonStyle(.bordered)
            case .denied:
                Button("Settings") { permissions.openSystemSettings() }.font(Glow.body(13, weight: .bold)).buttonStyle(.bordered)
            }
        }
    }

    private func link<Destination: View>(_ title: String, _ symbol: String, _ value: String,
                                         @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 12) {
                icon(symbol)
                Text(title).font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.ink)
                Spacer()
                Text(value).font(Glow.body(12.5)).foregroundStyle(Glow.inkSoft).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Glow.inkDim)
            }
            .padding(14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func row(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                icon(symbol)
                Text(title).font(Glow.body(14, weight: .bold)).foregroundStyle(Glow.ink)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Glow.inkDim)
            }
            .padding(14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct NotificationSettingsV2View: View {
    @State private var budget = V2Settings.budget
    @State private var recap = V2Settings.recapMode
    @State private var overview = V2Notifications.overviewEnabled
    @State private var overviewTime = V2Notifications.overviewDate
    @State private var goalDone = V2Notifications.goalDoneEnabled
    @State private var intervalAlerts = V2Notifications.intervalAlertsEnabled
    @State private var weeklyReview = WeeklyReviewSettings.notificationEnabled
    let goals: [Goal]

    var body: some View {
        Form {
            Section {
                Toggle("Daily overview", isOn: $overview)
                if overview {
                    DatePicker("Time", selection: $overviewTime, displayedComponents: .hourAndMinute)
                }
                Toggle("Goal done", isOn: $goalDone)
                Toggle("Interval alerts", isOn: $intervalAlerts)
                Toggle("Weekly review", isOn: $weeklyReview)
            } footer: {
                Text("The overview names your top 3 goals each morning. The weekly review arrives at 18:00 on the last day of your week. Goal done tells you when a running session reaches today's amount, even with the phone locked. Interval alerts tell you when a step ends while you're outside the app. None of these count as nudges.")
            }

            Section {
                Picker("Daily nudges", selection: $budget) {
                    ForEach(NotificationBudget.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("How many nudges")
            } footer: {
                Text("At least 2 hours apart, never two in one free gap, and never guilt. If you ignore three nudges for a goal, Momentum stops nudging it and asks instead. The Sunday review doesn't count.")
            }

            Section {
                Picker("Morning recap", selection: $recap) {
                    ForEach(RecapMode.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
            } footer: {
                Text("Full screen only on your first open of the morning, and only when yesterday changed today's plan. Otherwise it's a small banner until midday.")
            }

            Section("Last 7 days") {
                let week = NudgeLedger.shared.all.filter { $0.sentAt > .now.addingTimeInterval(-7 * 86_400) }
                LabeledContent("Nudges sent", value: "\(week.count)")
                LabeledContent("Started from a nudge", value: "\(week.filter { $0.outcome == .started }.count)")
                if let rate = NotificationPolicy.startRate(NudgeLedger.shared.all, kind: .moment) {
                    LabeledContent("Start rate", value: "\(Int(rate * 100))%")
                }
            }
        }
        .glowForm()
        .navigationTitle("Notifications")
        .onChange(of: budget) { _, v in V2Settings.budget = v }
        .onChange(of: recap) { _, v in V2Settings.recapMode = v }
        .onChange(of: overview) { _, v in
            V2Notifications.overviewEnabled = v
            updateOverview(askFirst: v)
        }
        .onChange(of: overviewTime) { _, v in
            V2Notifications.overviewDate = v
            updateOverview(askFirst: false)
        }
        .onChange(of: intervalAlerts) { _, v in
            V2Notifications.intervalAlertsEnabled = v
            if v { Task { await V2Notifications.requestPermission() } } else { V2Notifications.scheduleIntervals([]) }
        }
        .onChange(of: weeklyReview) { _, v in
            WeeklyReviewSettings.notificationEnabled = v
            Task {
                if v { await V2Notifications.requestPermission() }
                WeeklyReviewSettings.schedule()
            }
        }
        .onChange(of: goalDone) { _, v in
            V2Notifications.goalDoneEnabled = v
            if v { Task { await V2Notifications.requestPermission() } } else { V2Notifications.cancelGoalDone() }
        }
    }

    private func updateOverview(askFirst: Bool) {
        Task {
            if askFirst { await V2Notifications.requestPermission() }
            V2Notifications.scheduleOverview(goals: goals)
        }
    }
}
