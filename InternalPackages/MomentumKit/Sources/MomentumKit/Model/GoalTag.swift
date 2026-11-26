//
//  GoalTag.swift
//  MomentumKit
//
//  Created by Assistant on 31/01/2026.
//

import Foundation
import SwiftData
import WeatherKit

/// A tag that can be applied to goals, providing both visual theming and smart recommendation triggers
@Model
public final class GoalTag {
    public var title: String = ""
    public var themeID: String = ""
    
    // Inverse relationships for CloudKit
    @Relationship(deleteRule: .nullify, inverse: \Goal.primaryTag)
    public var goalsAsPrimary: [Goal]? = []
    
    @Relationship(deleteRule: .nullify, inverse: \Goal.otherTags)
    public var goalsAsOther: [Goal]? = []
    
    // Computed property to get the theme preset (handles legacy theme IDs)
    public var theme: ThemePreset {
        ThemeStore.resolve(for: themeID)
    }
    

    
    // Smart Triggers (optional - nil means no constraint)
    public var weatherConditions: [String]? // WeatherCondition raw values
    public var minTemperature: Double? // Celsius
    public var maxTemperature: Double? // Celsius
    public var maxWindSpeed: Double? // km/h — tag hidden when wind exceeds this
    public var timeOfDayPreferences: [String]? // TimeOfDay raw values
    public var locationTypes: [String]? // LocationType raw values
    public var requiresDaylight: Bool = false
    public var isSmart: Bool { // Computed property to check if tag has any triggers
        weatherConditions != nil || minTemperature != nil || maxTemperature != nil || 
        maxWindSpeed != nil || timeOfDayPreferences != nil || locationTypes != nil || requiresDaylight
    }
    
    public init(
        title: String, 
        themeID: String,
        weatherConditions: [WeatherCondition]? = nil,
        temperatureRange: ClosedRange<Double>? = nil,
        timeOfDayPreferences: [TimeOfDay]? = nil,
        locationTypes: [LocationType]? = nil,
        requiresDaylight: Bool = false
    ) {
        self.title = title
        self.themeID = themeID
        self.weatherConditions = weatherConditions?.map { $0.rawValue }
        self.minTemperature = temperatureRange?.lowerBound
        self.maxTemperature = temperatureRange?.upperBound
        self.timeOfDayPreferences = timeOfDayPreferences?.map { $0.rawValue }
        self.locationTypes = locationTypes?.map { $0.rawValue }
        self.requiresDaylight = requiresDaylight
    }
    

    
    // Convenience accessors for type-safe access
    public var weatherConditionsTyped: [WeatherCondition]? {
        weatherConditions?.compactMap { WeatherCondition(rawValue: $0) }
    }
    
    public var timeOfDayPreferencesTyped: [TimeOfDay]? {
        timeOfDayPreferences?.compactMap { TimeOfDay(rawValue: $0) }
    }
    
    public var locationTypesTyped: [LocationType]? {
        locationTypes?.compactMap { LocationType(rawValue: $0) }
    }
    
    public var temperatureRange: ClosedRange<Double>? {
        guard let min = minTemperature, let max = maxTemperature else { return nil }
        return min...max
    }
    
    // MARK: - Editor-friendly properties
    // These properties match the naming used in ContextTagEditorView
    public var requiresTimesOfDay: [TimeOfDay]? {
        get { timeOfDayPreferencesTyped }
        set { timeOfDayPreferences = newValue?.map { $0.rawValue } }
    }
    
    public var requiresWeatherConditions: [WeatherCondition]? {
        get { weatherConditionsTyped }
        set { weatherConditions = newValue?.map { $0.rawValue } }
    }
    
    public var requiresLocations: [LocationType]? {
        get { locationTypesTyped }
        set { locationTypes = newValue?.map { $0.rawValue } }
    }
    
    public var requiresMinTemperature: Double? {
        get { minTemperature }
        set { minTemperature = newValue }
    }
    
    public var requiresMaxTemperature: Double? {
        get { maxTemperature }
        set { maxTemperature = newValue }
    }
    
    public var requiresMaxWindSpeed: Double? {
        get { maxWindSpeed }
        set { maxWindSpeed = newValue }
    }
}


public enum TimeOfDay: String, Codable, CaseIterable, Hashable, Comparable {
    case morning
    case midday
    case afternoon
    case evening
    case night
    
    public var displayName: String {
        switch self {
        case .morning: return "Morning"
        case .midday: return "Midday"
        case .afternoon: return "Afternoon"
        case .evening: return "Evening"
        case .night: return "Night"
        }
    }
    
    public var icon: String {
        switch self {
        case .morning: return "sunrise.fill"
        case .midday: return "sun.max.fill"
        case .afternoon: return "sun.haze.fill"
        case .evening: return "sunset.fill"
        case .night: return "moon.stars.fill"
        }
    }
    
    public static func < (lhs: TimeOfDay, rhs: TimeOfDay) -> Bool {
        let order: [TimeOfDay] = [.morning, .midday, .afternoon, .evening, .night]
        guard let lhsIndex = order.firstIndex(of: lhs),
              let rhsIndex = order.firstIndex(of: rhs) else {
            return false
        }
        return lhsIndex < rhsIndex
    }
    
    /// Convert hour (0-23) to TimeOfDay
    public static func from(hour: Int) -> TimeOfDay {
        switch hour {
        case 6..<10: return .morning
        case 10..<14: return .midday
        case 14..<17: return .afternoon
        case 17..<21: return .evening
        default: return .night
        }
    }
}

// MARK: - Weather Condition

public enum WeatherCondition: String, Codable, CaseIterable {
    case clear
    case partlyCloudy
    case cloudy
    case rainy
    case snowy
    case stormy
    case foggy
    
    public var displayName: String {
        switch self {
        case .clear: return "Clear"
        case .partlyCloudy: return "Partly Cloudy"
        case .cloudy: return "Cloudy"
        case .rainy: return "Rainy"
        case .snowy: return "Snowy"
        case .stormy: return "Stormy"
        case .foggy: return "Foggy"
        }
    }
    
    public var icon: String {
        switch self {
        case .clear: return "sun.max.fill"
        case .partlyCloudy: return "cloud.sun.fill"
        case .cloudy: return "cloud.fill"
        case .rainy: return "cloud.rain.fill"
        case .snowy: return "cloud.snow.fill"
        case .stormy: return "cloud.bolt.fill"
        case .foggy: return "cloud.fog.fill"
        }
    }
}

// MARK: - Location Type

public enum LocationType: String, Codable, CaseIterable {
    case anywhere
    case home
    case outdoor
    case gym
    case office
    case commute
    
    public var displayName: String {
        switch self {
        case .anywhere: return "Anywhere"
        case .home: return "Home"
        case .outdoor: return "Outdoors"
        case .gym: return "Gym"
        case .office: return "Office"
        case .commute: return "Commute"
        }
    }
    
    public var icon: String {
        switch self {
        case .anywhere: return "location.fill"
        case .home: return "house.fill"
        case .outdoor: return "tree.fill"
        case .gym: return "dumbbell.fill"
        case .office: return "building.2.fill"
        case .commute: return "car.fill"
        }
    }
}

// MARK: - Predefined Smart Tags

public extension GoalTag {
    /// Collapses duplicate tags that share a normalised title into a single canonical
    /// tag, reassigning every goal relationship to the survivor before deleting the
    /// extras. Duplicates arise mainly from the first-launch seed racing CloudKit sync
    /// (each device seeds locally before the shared copies arrive) and from editor
    /// paths that create tags by title without a lookup.
    ///
    /// Idempotent and cheap — safe to run on every launch (and again after CloudKit
    /// brings more copies down). Returns the number of duplicates removed.
    @discardableResult
    static func mergeDuplicates(in context: ModelContext) -> Int {
        guard let all = try? context.fetch(FetchDescriptor<GoalTag>()) else { return 0 }

        // Group by trimmed, case-insensitive title.
        var groups: [String: [GoalTag]] = [:]
        for tag in all {
            let key = tag.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { continue }
            groups[key, default: []].append(tag)
        }

        var removed = 0
        for (_, dups) in groups where dups.count > 1 {
            // Pick a deterministic survivor so concurrent devices converge on the same
            // one: most goal references, then a stable ordering by themeID and title.
            let survivor = dups.max { a, b in
                let ra = (a.goalsAsPrimary?.count ?? 0) + (a.goalsAsOther?.count ?? 0)
                let rb = (b.goalsAsPrimary?.count ?? 0) + (b.goalsAsOther?.count ?? 0)
                if ra != rb { return ra < rb }
                if a.themeID != b.themeID { return a.themeID < b.themeID }
                return a.title < b.title
            }!

            for dup in dups where dup !== survivor {
                // Move primary references onto the survivor.
                for goal in dup.goalsAsPrimary ?? [] {
                    goal.primaryTag = survivor
                    if goal.themeID?.isEmpty ?? true { goal.themeID = survivor.themeID }
                }
                // Move secondary references, keeping the array free of duplicates.
                for goal in dup.goalsAsOther ?? [] {
                    var others = goal.otherTags ?? []
                    others.removeAll { $0 === dup }
                    if !others.contains(where: { $0 === survivor }) { others.append(survivor) }
                    goal.otherTags = others
                }
                context.delete(dup)
                removed += 1
            }
        }

        if removed > 0 { try? context.save() }
        return removed
    }

    /// Predefined smart tags — broad categories with sensible triggers
    static func predefinedSmartTags() -> [GoalTag] {
        return [
            GoalTag(
                title: "Movement",
                themeID: "palette_01",
                timeOfDayPreferences: [.morning, .afternoon],
                locationTypes: [.home, .gym, .outdoor]
            ),
            GoalTag(
                title: "Outdoors",
                themeID: "palette_06",
                weatherConditions: [.clear, .partlyCloudy],
                locationTypes: [.outdoor],
                requiresDaylight: true
            ),
            GoalTag(
                title: "Mindfulness",
                themeID: "palette_16",
                timeOfDayPreferences: [.morning, .evening],
                locationTypes: [.home]
            ),
            GoalTag(
                title: "Creative",
                themeID: "palette_07",
                timeOfDayPreferences: [.afternoon, .evening],
                locationTypes: [.home, .office]
            ),
            GoalTag(
                title: "Learning",
                themeID: "palette_17",
                timeOfDayPreferences: [.morning, .afternoon],
                locationTypes: [.home, .office, .commute]
            ),
            GoalTag(
                title: "Reading",
                themeID: "palette_20",
                timeOfDayPreferences: [.evening, .night],
                locationTypes: [.home]
            ),
            GoalTag(
                title: "Deep Work",
                themeID: "palette_18",
                timeOfDayPreferences: [.morning, .midday],
                locationTypes: [.home, .office]
            ),
            GoalTag(
                title: "Wellbeing",
                themeID: "palette_05",
                timeOfDayPreferences: [.evening, .night],
                locationTypes: [.home]
            ),
            GoalTag(
                title: "Social",
                themeID: "palette_14",
                timeOfDayPreferences: [.afternoon, .evening],
                locationTypes: [.anywhere]
            ),
            GoalTag(
                title: "Home",
                themeID: "palette_10",
                timeOfDayPreferences: [.morning, .afternoon],
                locationTypes: [.home]
            ),
            GoalTag(
                title: "Journaling",
                themeID: "palette_15",
                timeOfDayPreferences: [.morning, .evening],
                locationTypes: [.home]
            ),
            GoalTag(
                title: "General",
                themeID: "palette_03"
            )
        ]
    }
    
    // MARK: - Context Matching
    
    /// Checks if the tag's weather conditions match the current weather
    /// - Parameter currentWeather: The current weather condition
    /// - Returns: True if there are no weather requirements OR if the current weather matches one of the required conditions
    func matchesWeather(_ currentWeather: WeatherCondition?) -> Bool {
        guard let requiredConditions = weatherConditionsTyped else {
            return true // No weather requirement means it matches any weather
        }
        
        guard let currentWeather = currentWeather else {
            return false // Tag requires specific weather but current weather is unknown
        }
        
        return requiredConditions.contains(currentWeather)
    }
    
    /// Checks if the tag's temperature range matches the current temperature
    /// - Parameter currentTemperature: The current temperature in Celsius
    /// - Returns: True if there are no temperature requirements OR if the current temperature is within range
    func matchesTemperature(_ currentTemperature: Double?) -> Bool {
        guard let min = minTemperature, let max = maxTemperature else {
            return true // No temperature requirement means it matches any temperature
        }
        
        guard let currentTemperature = currentTemperature else {
            return false // Tag requires specific temperature but current temp is unknown
        }
        
        return currentTemperature >= min && currentTemperature <= max
    }
    
    /// Checks if the tag's wind speed limit matches the current wind speed
    /// - Parameter currentWindSpeed: The current wind speed in km/h
    /// - Returns: True if there is no wind speed requirement OR if the current wind speed is at or below the limit
    func matchesWindSpeed(_ currentWindSpeed: Double?) -> Bool {
        guard let maxWind = maxWindSpeed else {
            return true // No wind speed requirement means it matches any wind speed
        }
        
        guard let currentWindSpeed = currentWindSpeed else {
            return false // Tag requires specific wind speed but current wind is unknown
        }
        
        return currentWindSpeed <= maxWind
    }
    
    /// Checks if the tag's time of day preferences match the current time
    /// - Parameter currentTimeOfDay: The current time of day
    /// - Returns: True if there are no time preferences OR if the current time matches one of the preferred times
    func matchesTimeOfDay(_ currentTimeOfDay: TimeOfDay?) -> Bool {
        guard let requiredTimes = timeOfDayPreferencesTyped else {
            return true // No time preference means it matches any time
        }
        
        guard let currentTimeOfDay = currentTimeOfDay else {
            return false // Tag requires specific time but current time is unknown
        }
        
        return requiredTimes.contains(currentTimeOfDay)
    }
    
    /// Checks if the tag's location requirements match the current location
    /// - Parameter currentLocation: The current location type
    /// - Returns: True if there are no location requirements OR if the current location matches one of the required locations
    func matchesLocation(_ currentLocation: LocationType?) -> Bool {
        guard let requiredLocations = locationTypesTyped else {
            return true // No location requirement means it matches any location
        }
        
        guard let currentLocation = currentLocation else {
            return false // Tag requires specific location but current location is unknown
        }
        
        return requiredLocations.contains(currentLocation)
    }
    
    /// Comprehensive context matching that checks all trigger conditions
    /// - Parameters:
    ///   - weather: Current weather condition
    ///   - temperature: Current temperature in Celsius
    ///   - windSpeed: Current wind speed in km/h
    ///   - timeOfDay: Current time of day
    ///   - location: Current location type
    /// - Returns: True if ALL applicable trigger conditions are met
    func matchesContext(
        weather: WeatherCondition? = nil,
        temperature: Double? = nil,
        windSpeed: Double? = nil,
        timeOfDay: TimeOfDay? = nil,
        location: LocationType? = nil
    ) -> Bool {
        return matchesWeather(weather) &&
               matchesTemperature(temperature) &&
               matchesWindSpeed(windSpeed) &&
               matchesTimeOfDay(timeOfDay) &&
               matchesLocation(location)
    }
    
    /// Calculates a match score (0.0 to 1.0) representing how well the current context matches this tag's triggers
    /// Higher scores indicate better matches and should result in higher recommendation priority
    /// - Parameters:
    ///   - weather: Current weather condition
    ///   - temperature: Current temperature in Celsius
    ///   - windSpeed: Current wind speed in km/h
    ///   - timeOfDay: Current time of day
    ///   - location: Current location type
    /// - Returns: A score from 0.0 (no match) to 1.0 (perfect match)
    func contextMatchScore(
        weather: WeatherCondition? = nil,
        temperature: Double? = nil,
        windSpeed: Double? = nil,
        timeOfDay: TimeOfDay? = nil,
        location: LocationType? = nil
    ) -> Double {
        // If any required condition doesn't match, score is 0
        guard matchesContext(weather: weather, temperature: temperature, windSpeed: windSpeed, timeOfDay: timeOfDay, location: location) else {
            return 0.0
        }
        
        var totalConditions = 0
        var matchedConditions = 0
        
        // Weather matching
        if weatherConditionsTyped != nil {
            totalConditions += 1
            if weather != nil {
                matchedConditions += 1
            }
        }
        
        // Temperature matching
        if minTemperature != nil || maxTemperature != nil {
            totalConditions += 1
            if temperature != nil {
                matchedConditions += 1
            }
        }
        
        // Wind speed matching
        if maxWindSpeed != nil {
            totalConditions += 1
            if windSpeed != nil {
                matchedConditions += 1
            }
        }
        
        // Time of day matching
        if timeOfDayPreferencesTyped != nil {
            totalConditions += 1
            if timeOfDay != nil {
                matchedConditions += 1
            }
        }
        
        // Location matching
        if locationTypesTyped != nil {
            totalConditions += 1
            if location != nil {
                matchedConditions += 1
            }
        }
        
        // If no conditions are defined, return 0.5 (neutral)
        if totalConditions == 0 {
            return 0.5
        }
        
        // Return the proportion of matched conditions
        return Double(matchedConditions) / Double(totalConditions)
    }
}

// MARK: - Relevance Rule Types

/// Tri-state availability for each weekday in the relevance rule.
public enum DayAvailability: String, Codable, CaseIterable, Hashable {
    /// Scheduled day — goal is always surfaced and prioritized.
    case preferred
    /// Not scheduled, but strong signals can still surface the goal.
    case open
    /// Hard block — goal will never appear on this day.
    case never

    public var next: DayAvailability {
        switch self {
        case .preferred: return .open
        case .open: return .never
        case .never: return .preferred
        }
    }
}

/// Controls how a signal affects recommendation: soft boost vs hard requirement.
public enum SignalStrength: String, Codable, CaseIterable, Hashable {
    /// Promotes the goal in ranking when the signal matches (soft).
    case boost
    /// Hides/downranks the goal when the signal does not match (hard).
    case require
    /// Downranks the goal when the signal *does* match (inverse of boost).
    case avoid

    public var displayName: String {
        switch self {
        case .boost: return "Boost"
        case .require: return "Require"
        case .avoid: return "Avoid"
        }
    }
}

/// Whether conditions are combined with AND (all must match) or OR (any one suffices).
public enum ConditionMatchMode: String, Codable, CaseIterable, Hashable {
    case all  // All conditions must match
    case any  // Any single condition matching is enough
    
    public var displayName: String {
        switch self {
        case .all: return "Match ALL"
        case .any: return "Match ANY"
        }
    }
}

/// The types of contextual signals that can influence goal relevance.
public enum SignalType: String, Codable, CaseIterable, Identifiable, Hashable {
    case timeOfDay
    case weather
    case location
    case goalSequence

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .timeOfDay: return "Time of Day"
        case .weather: return "Weather"
        case .location: return "Location"
        case .goalSequence: return "Goal Sequence"
        }
    }

    public var icon: String {
        switch self {
        case .timeOfDay: return "clock.fill"
        case .weather: return "cloud.sun.fill"
        case .location: return "location.fill"
        case .goalSequence: return "arrow.right.arrow.left.circle.fill"
        }
    }
}
