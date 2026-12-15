import AppIntents
import MomentumKit

/// Which Focus the filter belongs to; iOS doesn't say, so the user picks it once.
enum FocusKindOption: String, AppEnum {
    case work, personal, sleep, fitness, reading

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Focus"
    static var caseDisplayRepresentations: [FocusKindOption: DisplayRepresentation] = [
        .work: "Work", .personal: "Personal", .sleep: "Sleep", .fitness: "Fitness", .reading: "Reading"
    ]
}

/// Allows the user to configure which goal tags are visible during a given Focus mode.
/// Set up in Settings → Focus → [Focus Name] → Add Filter → Momentum.
struct MomentumFocusFilter: SetFocusFilterIntent {

    static var title: LocalizedStringResource = "Momentum Focus"
    static var description = IntentDescription(
        "Turn on your moments for this Focus, and optionally show only goals with certain tags."
    )

    var displayRepresentation: DisplayRepresentation {
        let name = focus.map { "\($0.rawValue.capitalized) moments" } ?? "Choose a Focus"
        return DisplayRepresentation(title: "\(name)")
    }

    /// Switches on moments that use this Focus.
    @Parameter(title: "This Focus is", description: "Turns on the moments you've set up for this Focus.")
    var focus: FocusKindOption?

    /// The tag titles the user wants to see during this Focus.
    /// Leaving this empty means all goals are shown (no filtering).
    @Parameter(title: "Tags", description: "Goal tags to show during this Focus. Leave empty to show all goals.")
    var tags: [String]?

    func perform() async throws -> some IntentResult {
        let activeTags = tags ?? []
        // iOS calls this with everything empty when the Focus ends.
        let active = focus.flatMap { MomentFocus(rawValue: $0.rawValue) }
        await MainActor.run {
            FocusFilterStore.shared.activeFocus = active
            FocusFilterStore.shared.activeFocusTagTitles = activeTags
        }
        return .result()
    }
}
