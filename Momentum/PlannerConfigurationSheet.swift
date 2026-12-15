//
//  PlannerConfigurationSheet.swift
//  Momentum
//
//  Created by Mo Moosa on 20/01/2026.
//
import SwiftUI
import EventKit
import MomentumKit

// MARK: - FlowLayout
struct TagFlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(
            in: proposal.replacingUnspecifiedDimensions().width,
            subviews: subviews,
            spacing: spacing
        )
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(
            in: bounds.width,
            subviews: subviews,
            spacing: spacing
        )
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + result.positions[index].x, y: bounds.minY + result.positions[index].y), proposal: .unspecified)
        }
    }
    
    struct FlowResult {
        var size: CGSize = .zero
        var positions: [CGPoint] = []
        
        init(in maxWidth: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var currentX: CGFloat = 0
            var currentY: CGFloat = 0
            var lineHeight: CGFloat = 0
            
            for subview in subviews {
                let size = subview.sizeThatFits(.unspecified)
                
                if currentX + size.width > maxWidth && currentX > 0 {
                    // Move to next line
                    currentX = 0
                    currentY += lineHeight + spacing
                    lineHeight = 0
                }
                
                positions.append(CGPoint(x: currentX, y: currentY))
                
                currentX += size.width + spacing
                lineHeight = max(lineHeight, size.height)
            }
            
            size = CGSize(width: maxWidth, height: currentY + lineHeight)
        }
    }
}

// MARK: - ThemeTag
struct ThemeTag: View {
    let theme: GoalTag
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    
    var body: some View {
        Button(action: action) {
            Text(theme.title)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(isSelected ? .white : theme.theme.color(for: colorScheme))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(isSelected ? theme.theme.color(for: colorScheme) : (theme.theme.colors(for: colorScheme).first ?? theme.theme.color(for: colorScheme)).opacity(0.5))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(theme.theme.color(for: colorScheme).opacity(isSelected ? 0 : 0.3), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

struct PlannerConfigurationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Binding var selectedThemes: Set<String>
    @Binding var availableTimeMinutes: Int
    @Binding var selectedWeather: WeatherCondition?
    let allThemes: [GoalTag]
    let sessions: [GoalSession]
    let currentWeather: WeatherCondition?
    let nextEvent: EKEvent?
    let calendarFreeMinutes: Int? // nil = no calendar access
    let animation: Namespace.ID
    let onConfirm: () -> Void
    
    // Time range: 5–180 in 5–minute steps
    private let timeStep = 5
    private let timeMin = 5
    private let timeMax = 180
    
    // All weather conditions from the enum
    private let weatherOptions: [WeatherCondition] = WeatherCondition.allCases
    
    @State private var hasAutoSelected = false
    @State private var dragAccumulator: CGFloat = 0
    
    /// Weather to display as active — user override or live weather
    private var effectiveWeather: WeatherCondition? {
        selectedWeather ?? currentWeather
    }
    
    /// Current time of day for context matching
    private var currentTimeOfDay: TimeOfDay {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return .morning
        case 12..<14: return .midday
        case 14..<17: return .afternoon
        case 17..<21: return .evening
        default: return .night
        }
    }
    
    /// Check if a tag's triggers match the current context
    private func tagMatchesContext(_ tag: GoalTag) -> Bool {
        guard tag.isSmart else { return false }
        
        // Check time of day match
        if let times = tag.timeOfDayPreferencesTyped, !times.isEmpty {
            if !times.contains(currentTimeOfDay) { return false }
        }
        
        // Check weather match
        if let conditions = tag.weatherConditionsTyped, !conditions.isEmpty {
            if let weather = effectiveWeather {
                if !conditions.contains(weather) { return false }
            }
            // If no weather data, don't penalize — just skip weather check
        }
        
        return true
    }
    
    /// Titles of tags whose triggers match right now
    private var suggestedThemeKeys: Set<String> {
        Set(allThemes.filter { tagMatchesContext($0) }.map { $0.title.lowercased() })
    }
    
    /// Themes sorted: suggested first, then alphabetical
    private var sortedThemes: [GoalTag] {
        let suggested = suggestedThemeKeys
        return allThemes.sorted { a, b in
            let aMatches = suggested.contains(a.title.lowercased())
            let bMatches = suggested.contains(b.title.lowercased())
            if aMatches != bMatches { return aMatches }
            return a.title.localizedCompare(b.title) == .orderedAscending
        }
    }
    
    private var matchingSessionCount: Int {
        sessions.filter { session in
            guard session.status == .active,
                  session.unifiedTargetValue > 0,
                  !session.hasMetDailyTarget else { return false }
            
            // Filter by theme
            if !selectedThemes.isEmpty {
                guard let tagTitle = session.goal?.primaryTag?.title.lowercased(),
                      selectedThemes.contains(tagTitle) else { return false }
            }
            
            // Filter by time
            if availableTimeMinutes > 0 {
                let sessionMinutes = session.unifiedTargetValue / 60
                if sessionMinutes > Double(availableTimeMinutes) { return false }
            }
            
            return true
        }.count
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    
                    availableTimeSection
                    
                    weatherSection
                    
                    themesSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .safeAreaInset(edge: .bottom) {
                confirmButton
            }
            .safeAreaInset(edge: .top) {
                HStack {
                    EditorCloseButton { dismiss() }
                    Spacer()
                    Text("Tune the list").font(Glow.body(15, weight: .heavy))
                    Spacer()
                    Color.clear.frame(width: 38, height: 38)
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 6)
                .background(Glow.paper)
            }
            .toolbar(.hidden, for: .navigationBar)
            .background(Glow.paper.ignoresSafeArea())
            .foregroundStyle(Glow.ink)
        }
        .navigationTransition(
            .zoom(sourceID: "plannerButton", in: animation)
        )
    }
    
    
    // MARK: - Available Time Section
    
    private var availableTimeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            GlowSectionLabel(text: "I have")
        
            
            // Calendar context hint
            if let freeMinutes = calendarFreeMinutes {
                calendarHint(freeMinutes: freeMinutes)
            }
            
            HStack {
                timeButton("minus", label: "Five minutes less", by: -timeStep).disabled(availableTimeMinutes <= timeMin)
                Spacer()
                Text(formattedTime)
                    .font(Glow.heading(40)).monospacedDigit()
                    .contentTransition(.numericText())
                Spacer()
                timeButton("plus", label: "Five minutes more", by: timeStep).disabled(availableTimeMinutes >= timeMax)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 5)
                    .onChanged { value in
                        let delta = value.translation.width - dragAccumulator
                        // Every 20pt of drag = 1 step
                        let steps = Int(delta / 20)
                        if steps != 0 {
                            dragAccumulator += CGFloat(steps) * 20
                            adjustTime(by: steps * timeStep)
                        }
                    }
                    .onEnded { _ in dragAccumulator = 0 }
            )
        }
        .padding(16)
        .glowCard()
    }

    private func timeButton(_ symbol: String, label: String, by amount: Int) -> some View {
        Button { adjustTime(by: amount) } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .heavy))
                .frame(width: 48, height: 48)
                .background(Glow.paper, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
    
    private var formattedTime: String {
        if availableTimeMinutes >= 60 {
            let h = availableTimeMinutes / 60
            let m = availableTimeMinutes % 60
            return m > 0 ? "\(h)h \(m)m" : "\(h)h"
        }
        return "\(availableTimeMinutes)m"
    }
    
    private func adjustTime(by amount: Int) {
        let newValue = availableTimeMinutes + amount
        let clamped = max(timeMin, min(timeMax, newValue))
        guard clamped != availableTimeMinutes else { return }
        withAnimation(AnimationPresets.quickSpring) {
            availableTimeMinutes = clamped
        }
        HapticFeedbackManager.trigger(.light)
    }
    
    private func calendarHint(freeMinutes: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "calendar")
                .font(.caption)
                .foregroundStyle(.blue)
            
            Group {
                if let event = nextEvent {
                    let minutesUntil = Int(event.startDate.timeIntervalSince(Date()) / 60)
                    if minutesUntil > 0 {
                        Text("\(formatFreeTime(freeMinutes)) free today · next event in \(formatFreeTime(minutesUntil))")
                    } else {
                        Text("\(formatFreeTime(freeMinutes)) free remaining today")
                    }
                } else {
                    Text("\(formatFreeTime(freeMinutes)) free today — no upcoming events")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
    
    // MARK: - Weather Section
    
    private var weatherSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            GlowSectionLabel(text: "Weather")
            
            if let detected = currentWeather {
                Text("\(detected.displayName) detected from weather data.")
                    .font(Glow.body(12.5))
                    .foregroundStyle(Glow.inkSoft)
            }
            
            TagFlowLayout(spacing: 8) {
                ForEach(weatherOptions, id: \.self) { condition in
                    let isSelected = effectiveWeather == condition
                    let isDetected = currentWeather == condition && selectedWeather == nil
                    Button {
                        withAnimation(AnimationPresets.quickSpring) {
                            if selectedWeather == condition {
                                selectedWeather = nil // Revert to auto
                            } else {
                                selectedWeather = condition
                            }
                        }
                        HapticFeedbackManager.trigger(.light)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: condition.icon)
                                .font(.caption)
                            Text(condition.displayName)
                                .font(Glow.body(13.5, weight: .bold))
                            if isDetected {
                                Image(systemName: "location.fill")
                                    .font(.system(size: 8))
                            }
                        }
                        .foregroundStyle(isSelected ? Glow.onInk : Glow.ink)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(isSelected ? Glow.ink : Glow.paper, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard()
    }
    
    // MARK: - Themes Section
    
    private var themesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                GlowSectionLabel(text: "Themes")
                
                if !selectedThemes.isEmpty {
                    Button {
                        withAnimation(AnimationPresets.quickSpring) {
                            selectedThemes.removeAll()
                        }
                        HapticFeedbackManager.trigger(.light)
                    } label: {
                        Text("Clear").font(Glow.body(12, weight: .heavy)).foregroundStyle(Glow.inkSoft)
                    }
                    .buttonStyle(.plain)
                }
            }
            
            if !suggestedThemeKeys.isEmpty {
                Text("Auto-selected based on current time & weather.")
                    .font(Glow.body(12.5))
                    .foregroundStyle(Glow.inkSoft)
            }
            
            TagFlowLayout(spacing: 8) {
                ForEach(sortedThemes, id: \.title) { tag in
                    let tagKey = tag.title.lowercased()
                    let isSelected = selectedThemes.contains(tagKey)
                    let isSuggested = suggestedThemeKeys.contains(tagKey)
                    
                    Button {
                        withAnimation(AnimationPresets.quickSpring) {
                            if isSelected {
                                selectedThemes.remove(tagKey)
                            } else {
                                selectedThemes.insert(tagKey)
                            }
                        }
                        HapticFeedbackManager.trigger(.light)
                    } label: {
                        let glow = GlowTheme.infer(tagTitle: tag.title, themeID: tag.themeID, goalTitle: tag.title)
                        HStack(spacing: 6) {
                            Image(systemName: isSuggested && !isSelected ? "sparkle" : glow.symbol)
                                .font(.system(size: 11, weight: .bold))
                            Text(tag.title).font(Glow.body(13.5, weight: .bold))
                        }
                        .foregroundStyle(isSelected ? glow.ink : Glow.ink)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(isSelected ? AnyShapeStyle(glow.gradient) : AnyShapeStyle(Glow.paper), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .glowCard()
        .onAppear {
            guard !hasAutoSelected else { return }
            hasAutoSelected = true
            
            // Auto-select themes that match the current context
            let suggested = suggestedThemeKeys
            if !suggested.isEmpty && selectedThemes.isEmpty {
                selectedThemes = suggested
            }
        }
    }
    
    // MARK: - Confirm Button
    
    private var confirmButton: some View {
        Button {
            #if os(iOS)
            let impact = UINotificationFeedbackGenerator()
            impact.notificationOccurred(.success)
            #endif
            
            onConfirm()
        } label: {
            Text("SHOW \(matchingSessionCount) GOAL\(matchingSessionCount == 1 ? "" : "S")")
                .font(Glow.body(15, weight: .heavy)).tracking(1.2)
                .foregroundStyle(Glow.onInk)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Glow.ink, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Glow.paper)
    }
    
    // MARK: - Helpers
    
    private func formatFreeTime(_ minutes: Int) -> String {
        if minutes >= 60 {
            let h = minutes / 60
            let m = minutes % 60
            return m > 0 ? "\(h)h \(m)m" : "\(h)h"
        }
        return "\(minutes)m"
    }
}
