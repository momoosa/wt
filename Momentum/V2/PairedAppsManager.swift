//
//  PairedAppsManager.swift
//  Momentum — v2 design
//
//  README §6.13. Apps linked to a theme stay shielded, and unlock only for the
//  duration of a session in that theme. A pause longer than the grace period
//  (2 min) re-locks; finishing re-locks. One named ManagedSettingsStore per
//  theme so pairings never fight each other or the existing goal blocking.
//
//  Note: shields applied here persist while the app is closed (ManagedSettings
//  is system state). Minutes earned with a bounty are locked again by the Device
//  Activity extension (MomentumDeviceActivityMonitor/); a pause isn't yet.
//

import SwiftUI
import FamilyControls
import ManagedSettings
import MomentumKit

@MainActor
@Observable
final class PairedAppsManager {
    static let shared = PairedAppsManager()

    private(set) var selections: [GlowTheme: FamilyActivitySelection] = [:]
    var pauseGraceSeconds: Int = 120
    private(set) var unlockedTheme: GlowTheme?
    private var relockTask: Task<Void, Never>?

    private init() { load() }

    // MARK: Pairings

    func selection(for theme: GlowTheme) -> FamilyActivitySelection {
        selections[theme] ?? FamilyActivitySelection()
    }

    func setSelection(_ selection: FamilyActivitySelection, for theme: GlowTheme) {
        selections[theme] = selection
        save()
        if unlockedTheme != theme { lock(theme) }
    }

    func hasPairing(for theme: GlowTheme) -> Bool {
        guard let s = selections[theme] else { return false }
        return !s.applicationTokens.isEmpty || !s.categoryTokens.isEmpty || !s.webDomainTokens.isEmpty
    }

    /// "2 apps & 1 category" — token names can only be shown with `Label(token)`.
    func summary(for theme: GlowTheme) -> String {
        let s = selection(for: theme)
        var parts: [String] = []
        if !s.applicationTokens.isEmpty { parts.append("\(s.applicationTokens.count) app\(s.applicationTokens.count == 1 ? "" : "s")") }
        if !s.categoryTokens.isEmpty { parts.append("\(s.categoryTokens.count) categor\(s.categoryTokens.count == 1 ? "y" : "ies")") }
        if !s.webDomainTokens.isEmpty { parts.append("\(s.webDomainTokens.count) site\(s.webDomainTokens.count == 1 ? "" : "s")") }
        return parts.isEmpty ? "No apps" : parts.joined(separator: " & ")
    }

    var pairedThemes: [GlowTheme] { GlowTheme.allCases.filter(hasPairing(for:)) }

    // MARK: Session hooks

    /// Call whenever the active session or its paused state changes.
    func sessionDidChange(theme: GlowTheme?, isPaused: Bool) {
        guard ScreenTimeManager.shared.isAuthorized else { return }
        relockTask?.cancel()

        guard let theme, hasPairing(for: theme) else {
            if BountyStore.shared.isOpen() { return setUnlocked(nil) }
            let wasUnlocked = unlockedTheme
            lockAll()
            if let wasUnlocked {
                CompletionIsland.shared.appsRelocked(theme: wasUnlocked, summary: summary(for: wasUnlocked))
            }
            return
        }

        // Earned minutes keep everything open until they run out.
        guard !BountyStore.shared.isOpen() else { return setUnlocked(isPaused ? nil : theme) }

        if isPaused {
            let grace = pauseGraceSeconds
            relockTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(grace))
                guard !Task.isCancelled else { return }
                self?.lock(theme)
                self?.setUnlocked(nil)
            }
        } else {
            unlock(theme)
        }
        for other in pairedThemes where other != theme { lock(other) }
    }

    /// Opens every pairing, for minutes earned with a bounty.
    func openAll() {
        for theme in pairedThemes { store(theme).clearAllSettings() }
    }

    /// Back to normal after earned minutes: all locked, except for a session under way.
    func relock() {
        guard ScreenTimeManager.shared.isAuthorized else { return }
        for theme in pairedThemes where theme != unlockedTheme { lock(theme) }
    }

    func lockAll() {
        setUnlocked(nil)
        for theme in pairedThemes { lock(theme) }
    }

    // MARK: ManagedSettings

    private func store(_ theme: GlowTheme) -> ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name(rawValue: "momentum.paired.\(theme.rawValue)"))
    }

    /// Stored too, so the extension doesn't lock the apps of a session under way.
    private func setUnlocked(_ theme: GlowTheme?) {
        unlockedTheme = theme
        UserDefaults.v2.set(theme?.rawValue, forKey: V2Keys.unlockedTheme)
    }

    private func lock(_ theme: GlowTheme) {
        guard !BountyStore.shared.isOpen() else { return }
        let s = selection(for: theme)
        let st = store(theme)
        st.shield.applications = s.applicationTokens.isEmpty ? nil : s.applicationTokens
        st.shield.applicationCategories = s.categoryTokens.isEmpty ? nil : .specific(s.categoryTokens)
        st.shield.webDomains = s.webDomainTokens.isEmpty ? nil : s.webDomainTokens
    }

    private func unlock(_ theme: GlowTheme) {
        store(theme).clearAllSettings()
        setUnlocked(theme)
    }

    // MARK: Persistence (App Group, so extensions can read it)

    private func load() {
        guard let raw = UserDefaults.v2.dictionary(forKey: V2Keys.pairings) as? [String: Data] else { return }
        for (key, data) in raw {
            guard let theme = GlowTheme(rawValue: key),
                  let sel = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else { continue }
            selections[theme] = sel
        }
    }

    private func save() {
        var raw: [String: Data] = [:]
        for (theme, sel) in selections {
            if let data = try? JSONEncoder().encode(sel) { raw[theme.rawValue] = data }
        }
        UserDefaults.v2.set(raw, forKey: V2Keys.pairings)
    }
}

// MARK: - Settings screen

struct PairedAppsView: View {
    @State private var manager = PairedAppsManager.shared
    @State private var screenTime = ScreenTimeManager.shared
    @State private var picking: GlowTheme?
    @State private var draft = FamilyActivitySelection()

    var body: some View {
        List {
            if !screenTime.isAuthorized {
                Section {
                    Button("Allow Screen Time access") {
                        Task { try? await screenTime.requestAuthorization() }
                    }
                } footer: {
                    Text("Momentum needs Screen Time access to lock and unlock apps. Nothing leaves your phone.")
                }
            }

            Section {
                ForEach(GlowTheme.allCases) { theme in
                    Button {
                        draft = manager.selection(for: theme)
                        picking = theme
                    } label: {
                        HStack(spacing: 12) {
                            GlowGlyphTile(symbol: theme.symbol, theme: theme, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(theme.displayName).foregroundStyle(Glow.ink)
                                Text(manager.hasPairing(for: theme) ? "Unlocks \(manager.summary(for: theme))" : "No paired apps")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: manager.unlockedTheme == theme ? "lock.open.fill" : "lock.fill")
                                .foregroundStyle(manager.hasPairing(for: theme) ? theme.accent : Glow.inkDim)
                        }
                    }
                    .disabled(!screenTime.isAuthorized)
                }
            } header: {
                Text("Unlock while you work")
            } footer: {
                Text("Paired apps stay locked and open only during a session in that theme. Pausing for more than \(manager.pauseGraceSeconds / 60) minutes locks them again. Momentum can't stop audio that's already playing.")
            }

            if BountyStore.shared.minutes > 0 || BountyStore.shared.isOpen() {
                Section {
                    BountyCard().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                } header: {
                    Text("Bounties")
                } footer: {
                    Text("Earned by finishing a goal by its deadline. They open all your paired apps.")
                }
            }

            Section("Pause grace") {
                Picker("Lock again after", selection: $manager.pauseGraceSeconds) {
                    Text("1 min").tag(60)
                    Text("2 min").tag(120)
                    Text("5 min").tag(300)
                }
            }
        }
        .glowForm()
        .navigationTitle("Paired apps")
        .familyActivityPicker(
            isPresented: Binding(get: { picking != nil }, set: { if !$0 { commit() } }),
            selection: $draft
        )
    }

    private func commit() {
        if let theme = picking { manager.setSelection(draft, for: theme) }
        picking = nil
    }
}
