import Foundation
import Observation
import MomentumKit

private let appGroupID = "group.com.moosa.momentum.ios"
private let focusTagsKey = "focusFilterActiveTags"

/// Persists and vends the tag titles that the active Focus filter has requested.
/// Written by `MomentumFocusFilter.perform()` and read by `ContentView`.
@Observable
final class FocusFilterStore {

    static let shared = FocusFilterStore()

    /// Tag titles selected by the user for the currently-active Focus.
    /// An empty array means no Focus filter is active — show all goals.
    var activeFocusTagTitles: [String] {
        get {
            defaults?.stringArray(forKey: focusTagsKey) ?? []
        }
        set {
            defaults?.set(newValue, forKey: focusTagsKey)
        }
    }

    var isFocusFilterActive: Bool {
        !activeFocusTagTitles.isEmpty
    }

    // MARK: Which Focus is on (moments)

    /// The Focus that's on now, as chosen in its Momentum filter. nil when none is
    /// on or its filter doesn't say.
    var activeFocus: MomentFocus? {
        get { defaults?.string(forKey: "focusFilterActiveFocus").flatMap(MomentFocus.init(rawValue:)) }
        set {
            defaults?.set(newValue?.rawValue, forKey: "focusFilterActiveFocus")
            guard let newValue, !connectedFocuses.contains(newValue) else { return }
            defaults?.set((connectedFocuses + [newValue]).map(\.rawValue), forKey: "focusFilterConnected")
        }
    }

    /// Focuses that have told Momentum about themselves at least once. iOS has no way
    /// to list the user's Focus modes, so this is how the app learns of them.
    var connectedFocuses: [MomentFocus] {
        (defaults?.stringArray(forKey: "focusFilterConnected") ?? []).compactMap(MomentFocus.init(rawValue:))
    }

    private let defaults: UserDefaults?

    private init() {
        defaults = UserDefaults(suiteName: appGroupID)
    }
}
