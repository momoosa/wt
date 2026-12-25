//
//  GoalPacks.swift
//  Momentum — v2 design
//
//  Packs: a handful of goals for one outcome, added in one go. Each item is a
//  GoalDraft (the editor's model), so pack goals get rhythms, limits, moments and
//  screen-free exactly as if they'd been made in the goal editor.
//

import Foundation
import SwiftData
import MomentumKit

struct GoalPack: Identifiable {
    let id: String
    let name: String
    let tagline: String
    let why: String
    let theme: GlowTheme
    let symbol: String
    let items: [GoalPackItem]
    /// Offer to set up wind-down (resting apps an hour before bed).
    var offersWindDown = false
}

struct GoalPackItem: Identifiable {
    let id: String
    let draft: GoalDraft
    /// One line on why it helps.
    let why: String
    var onByDefault = true
    /// Moments it joins, found by name or created.
    var moments: [MomentTemplate] = []
}

struct MomentTemplate {
    let name: String
    let conditions: [MomentCondition]
    let phrase: String

    func make() -> Moment { Moment(name: name, conditions: conditions, phrase: phrase) }
}

// MARK: - Packs

enum GoalPacks {
    static let all: [GoalPack] = [sleepBetter, moveMore, calmMind, readAndLearn, deepWork]

    private static let morningLight = MomentTemplate(
        name: "Morning light", conditions: [.timeWindow(start: 6 * 60 + 30, end: 11 * 60, days: [])],
        phrase: "it's light out in the morning")
    private static let lunchBreak = MomentTemplate(
        name: "Lunch break", conditions: [.timeWindow(start: 11 * 60 + 30, end: 14 * 60 + 30, days: [])],
        phrase: "it's lunchtime")
    private static let windDown = MomentTemplate(
        name: "Wind down", conditions: [.beforeBedtime(minutes: 60)],
        phrase: "you wind down")

    private static func draft(_ title: String, _ theme: GlowTheme, _ build: (inout GoalDraft) -> Void) -> GoalDraft {
        var d = GoalDraft()
        d.title = title
        d.theme = theme
        build(&d)
        return d
    }

    static let sleepBetter = GoalPack(
        id: "sleep-better",
        name: "Sleep better",
        tagline: "Daylight early, screens down late.",
        why: "Light in the first half of the day sets your body clock; a calm, screen-free last hour lets it run. Small, steady habits beat a perfect night.",
        theme: .meditate,
        symbol: "moon.stars.fill",
        items: [
            GoalPackItem(
                id: "morning-walk",
                draft: draft("Morning light walk", .move) {
                    $0.apply(.daily(minutes: 15))
                    $0.limits = [.onlyBefore(minute: 11 * 60)]
                },
                why: "Outdoor light within a few hours of waking anchors your sleep rhythm.",
                moments: [morningLight]),
            GoalPackItem(
                id: "midday-walk",
                draft: draft("Midday walk", .move) {
                    $0.apply(.mostDays(perWeek: 5, minutes: 15))
                    $0.limits = [.window(start: 11 * 60 + 30, end: 14 * 60 + 30)]
                },
                why: "More daylight and movement by day makes you sleepier at night.",
                moments: [lunchBreak]),
            GoalPackItem(
                id: "screen-free-hour",
                draft: draft("Screen-free last hour", .meditate) {
                    $0.apply(.daily(minutes: 60))
                    $0.limits = [.onlyAfter(minute: 20 * 60)]
                    $0.screenFree = true
                },
                why: "Phone down an hour before bed — less light, less scrolling, easier to drift off.",
                moments: [windDown]),
            GoalPackItem(
                id: "wake-time",
                draft: draft("Up at the same time", .meditate) {
                    $0.apply(.fixedTime(minuteOfDay: 7 * 60, critical: false))
                    $0.session = .tick
                },
                why: "A steady wake-up time, weekends too, matters more than an early night."),
            GoalPackItem(
                id: "read-before-bed",
                draft: draft("Read before bed", .side) {
                    $0.apply(.mostDays(perWeek: 5, minutes: 15))
                    $0.limits = [.onlyAfter(minute: 19 * 60)]
                    $0.screenFree = true
                },
                why: "A paper book is a gentle off-ramp from the day.",
                onByDefault: false,
                moments: [windDown]),
            GoalPackItem(
                id: "evening-stretch",
                draft: draft("Evening stretch", .move) {
                    $0.apply(.daily(minutes: 3))
                    $0.session = .intervals
                    $0.items = IntervalTemplates.items(named: "Stretch 6 × 30s")
                    $0.limits = [.onlyAfter(minute: 20 * 60)]
                    $0.screenFree = true
                },
                why: "Three slow minutes to let your body know the day is done.",
                onByDefault: false,
                moments: [windDown]),
            GoalPackItem(
                id: "afternoon-coffee",
                draft: draft("Last coffee by 2pm", .chores) {
                    $0.apply(.fixedTime(minuteOfDay: 14 * 60, critical: false))
                    $0.session = .tick
                },
                why: "Caffeine lingers for hours — tick it off once you've had your last cup.",
                onByDefault: false),
        ],
        offersWindDown: true
    )

    private static let dryOutside = MomentTemplate(
        name: "Dry and out", conditions: [.weathers([.dry, .sun])],
        phrase: "it's dry out")
    private static let afterMeeting = MomentTemplate(
        name: "After a meeting", conditions: [.afterMeetingEnds(minGap: 15, windowMinutes: 30)],
        phrase: "a meeting just ended")
    private static let quietMorning = MomentTemplate(
        name: "Quiet morning", conditions: [.timeWindow(start: 8 * 60, end: 12 * 60, days: [2, 3, 4, 5, 6])],
        phrase: "it's a weekday morning")

    static let moveMore = GoalPack(
        id: "move-more",
        name: "Move more",
        tagline: "A little every day, more when it's nice out.",
        why: "Most of the benefit comes from going from nothing to something. Short walks and a couple of proper workouts a week beat one heroic session.",
        theme: .move,
        symbol: "figure.walk",
        items: [
            GoalPackItem(
                id: "daily-walk",
                draft: draft("Walk", .move) { $0.apply(.daily(minutes: 20)) },
                why: "Twenty minutes a day adds up to over two hours a week.",
                moments: [dryOutside]),
            GoalPackItem(
                id: "workout",
                draft: draft("Workout", .move) {
                    $0.apply(.sessionsPerWeek(min: 2, stretch: 3))
                    $0.minutes = 30
                    $0.session = .intervals
                    $0.items = IntervalTemplates.items(named: "Sets & reps")
                },
                why: "Two or three strength sessions a week keep muscles and joints working."),
            GoalPackItem(
                id: "move-break",
                draft: draft("Stand up and stretch", .move) {
                    $0.apply(.countPerDay(3, spacingMinutes: 120))
                    $0.session = .tick
                    $0.limits = [.weekdays]
                },
                why: "Breaking up long sits matters, even if you exercise.",
                moments: [afterMeeting]),
            GoalPackItem(
                id: "run",
                draft: draft("Run", .move) {
                    $0.apply(.sessionsPerWeek(min: 2, stretch: 3))
                    $0.minutes = 30
                    $0.session = .intervals
                    $0.items = IntervalTemplates.items(named: "Run / walk")
                },
                why: "Run/walk intervals build up to running without the injuries.",
                onByDefault: false,
                moments: [dryOutside]),
        ]
    )

    static let calmMind = GoalPack(
        id: "calm-mind",
        name: "Calm mind",
        tagline: "A few quiet minutes, most days.",
        why: "Short, regular practice does more than long, rare sessions. Pair it with something you already do and it stops needing willpower.",
        theme: .meditate,
        symbol: "leaf.fill",
        items: [
            GoalPackItem(
                id: "meditate",
                draft: draft("Meditate", .meditate) { $0.apply(.mostDays(perWeek: 5, minutes: 10)) },
                why: "Ten minutes on most days is enough to notice a difference.",
                moments: [morningLight]),
            GoalPackItem(
                id: "journal",
                draft: draft("Journal", .meditate) {
                    $0.apply(.mostDays(perWeek: 4, minutes: 10))
                    $0.limits = [.onlyAfter(minute: 19 * 60)]
                    $0.screenFree = true
                },
                why: "Writing the day down gets it out of your head before bed.",
                moments: [windDown]),
            GoalPackItem(
                id: "breathe",
                draft: draft("Breathe", .meditate) {
                    $0.apply(.countPerDay(2, spacingMinutes: 180))
                    $0.session = .tick
                },
                why: "A minute of slow breathing between things resets a busy day.",
                onByDefault: false,
                moments: [afterMeeting]),
            GoalPackItem(
                id: "outside",
                draft: draft("Time outside", .move) { $0.apply(.minutesPerWeek(120)) },
                why: "Two hours a week outdoors is linked to feeling better, however you split it.",
                onByDefault: false,
                moments: [dryOutside]),
        ]
    )

    static let readAndLearn = GoalPack(
        id: "read-and-learn",
        name: "Read and learn",
        tagline: "Pages and practice, a bit at a time.",
        why: "Little and often beats cramming: you remember more and it's easier to keep going.",
        theme: .learn,
        symbol: "book.fill",
        items: [
            GoalPackItem(
                id: "read",
                draft: draft("Read", .learn) {
                    $0.apply(.mostDays(perWeek: 5, minutes: 20))
                    $0.screenFree = true
                },
                why: "Twenty minutes is about a book a month.",
                moments: [windDown]),
            GoalPackItem(
                id: "language",
                draft: draft("Practise a language", .learn) { $0.apply(.daily(minutes: 10)) },
                why: "Daily practice, even short, is what makes words stick."),
            GoalPackItem(
                id: "course",
                draft: draft("Work through a course", .learn) { $0.apply(.minutesPerWeek(90)) },
                why: "Ninety minutes a week finishes most online courses in a couple of months.",
                onByDefault: false),
            GoalPackItem(
                id: "instrument",
                draft: draft("Practise an instrument", .create) { $0.apply(.mostDays(perWeek: 4, minutes: 20)) },
                why: "Regular short practice beats a long weekend session.",
                onByDefault: false),
        ]
    )

    static let deepWork = GoalPack(
        id: "deep-work",
        name: "Deep work",
        tagline: "Protected time for the work that matters.",
        why: "Hard work needs long, undisturbed blocks. Plan them for when you're sharpest, and keep the shallow stuff for later.",
        theme: .focus,
        symbol: "brain.head.profile",
        items: [
            GoalPackItem(
                id: "focus-block",
                draft: draft("Focus block", .focus) {
                    $0.apply(.sessionsPerWeek(min: 4, stretch: 5))
                    $0.minutes = 90
                    $0.limits = [.weekdays]
                    $0.screenFree = true
                },
                why: "Ninety minutes is long enough to get properly into something.",
                moments: [quietMorning]),
            GoalPackItem(
                id: "pomodoro",
                draft: draft("Pomodoros", .focus) {
                    $0.apply(.minutesPerWeek(300))
                    $0.session = .intervals
                    $0.items = IntervalTemplates.items(named: "Pomodoro")
                    $0.limits = [.weekdays]
                },
                why: "Twenty-five minutes on, five off, for days that won't give you a long block.",
                onByDefault: false),
            GoalPackItem(
                id: "inbox",
                draft: draft("Clear the inbox", .chores) {
                    $0.apply(.fixedTime(minuteOfDay: 16 * 60, critical: false))
                    $0.session = .tick
                    $0.limits = [.weekdays]
                },
                why: "Once a day, late, so email doesn't eat the morning."),
            GoalPackItem(
                id: "side-project",
                draft: draft("Side project", .side) { $0.apply(.minutesPerWeek(180)) },
                why: "Three hours a week keeps a project moving without taking over.",
                onByDefault: false),
        ]
    )

    // MARK: Install

    /// Goals in the pack that already exist (same title) are skipped.
    static func existingTitles(_ goals: [Goal]) -> Set<String> {
        Set(goals.filter { $0.status == .active }.map { $0.title.lowercased() })
    }

    /// Saves the chosen items as goals. Moments are found by name, or created once
    /// and shared between items. Returns the goals created.
    @MainActor
    @discardableResult
    static func install(_ items: [GoalPackItem], existingGoals: [Goal], context: ModelContext) -> [Goal] {
        let store = MomentStore.shared
        let skip = existingTitles(existingGoals)
        var created: [Goal] = []
        for item in items where !skip.contains(item.draft.title.lowercased()) {
            var draft = item.draft
            for template in item.moments {
                let moment = store.moments.first { $0.name.caseInsensitiveCompare(template.name) == .orderedSame }
                    ?? { let m = template.make(); store.upsert(m); return m }()
                draft.directMoments.insert(moment.id)
            }
            draft.focusState = FocusStore.shared.defaultState(weeklyMinutes: draft.weeklyAskMinutes, others: existingGoals + created)
            created.append(GoalEditorV2Saver.save(draft, to: Goal(title: draft.title), isNew: true, context: context,
                                                  allGoals: existingGoals + created))
        }
        return created
    }
}

// MARK: - Compact summary for pack rows

extension GoalDraft {
    /// "15 min every day · only before 11:00 · screen-free"
    var compactSummary: String {
        var parts: [String] = []
        switch rhythm {
        case .week:
            parts.append(measure == .minutes ? "\(EditorFormat.minutes(weeklyMinutes)) a week"
                         : "\(count)\(stretch > count ? "–\(stretch)" : "")× a week · \(EditorFormat.minutes(perSessionMinutes))")
        case .day: parts.append("\(EditorFormat.minutes(minutes)) every day")
        case .mostDays: parts.append("\(EditorFormat.minutes(minutes)) on \(perWeek) of 7 days")
        case .count: parts.append("\(perDay)× a day")
        case .fixed: parts.append("Daily at \(EditorFormat.clock(timeMinute))")
        case .whenever: parts.append("Whenever it fits")
        }
        if session == .intervals { parts.append(IntervalItem.summary(items)) }
        if session == .tick { parts.append("tick it off") }
        parts += limits.map { $0.label.prefix(1).lowercased() + $0.label.dropFirst() }
        if screenFree { parts.append("screen-free") }
        return parts.joined(separator: " · ")
    }
}
