import SwiftUI
import StoreKit
import EventKit
import MomentumKit

struct SuggestionsSection: View {
    @Bindable var viewModel: GoalEditorViewModel
    @Binding var scrollProxy: ScrollViewProxy?
    @State private var showingPremiumPaywall = false

    var body: some View {
        Section {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            HStack(spacing: 12) {
                                // Featured tab
                                FeaturedTab(isSelected: viewModel.selectedCategoryIndex == -2)
                                    .id(-2)
                                    .onTapGesture {
                                        withAnimation(AnimationPresets.quickSpring) {
                                            viewModel.selectedCategoryIndex = -2
                                        }
                                        HapticFeedbackManager.trigger(.light)
                                    }
                                
                                // Reminders tab
                                RemindersTab(isSelected: viewModel.selectedCategoryIndex == -1)
                                    .id(-1)
                                    .onTapGesture {
                                        withAnimation(AnimationPresets.quickSpring) {
                                            viewModel.selectedCategoryIndex = -1
                                        }
                                        HapticFeedbackManager.trigger(.light)
                                    }

                                ForEach(Array(viewModel.suggestionsData.categories.enumerated()), id: \.element.id) { index, category in
                                    GoalSuggestionCategoryTab(
                                        category: category,
                                        isSelected: viewModel.selectedCategoryIndex == index
                                    )
                                    .id(index)
                                    .onTapGesture {
                                        withAnimation(AnimationPresets.quickSpring) {
                                            viewModel.selectedCategoryIndex = index
                                        }
                                        HapticFeedbackManager.trigger(.light)
                                    }
                                }
                            }
                            .padding(.horizontal)
                            .padding(.vertical)
                        }
                    }
                    .onAppear {
                        scrollProxy = proxy
                    }
                    .onChange(of: viewModel.selectedCategoryIndex) { _, newIndex in
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo(newIndex, anchor: .center)
                        }
                    }
                }
                Group {
                    if viewModel.selectedCategoryIndex == -2 {
                        FeaturedSuggestionsGrid(
                            viewModel: viewModel,
                            showingPremiumPaywall: $showingPremiumPaywall
                        )
                    } else if viewModel.selectedCategoryIndex == -1 {
                        RemindersTabView(
                            userInput: $viewModel.userInput,
                            onReminderSelected: { reminder in
                                viewModel.userInput = reminder.title ?? ""
                                viewModel.selectedTemplate = nil
                            },
                            showingPremiumPaywall: $showingPremiumPaywall
                        )
                    } else if let category = viewModel.suggestionsData.categories[safe: viewModel.selectedCategoryIndex] {
                        GoalSuggestionCategoryView(
                            category: category,
                            selectedTemplate: $viewModel.selectedTemplate,
                            userInput: $viewModel.userInput
                        )
                        .id(category.id)
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: viewModel.selectedCategoryIndex)
            }

        } header: {
            Text("Suggestions")
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .sheet(isPresented: $showingPremiumPaywall) {
            PremiumPaywallSheet()
        }
    }
}

// MARK: - Featured Tab Pill

struct FeaturedTab: View {
    let isSelected: Bool
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "star.fill")
                .font(.system(size: 14))
                .fontWeight(.semibold)
                .foregroundStyle(isSelected ? .black : .yellow)
                .padding(8)
                .frame(maxHeight: 30)
                .background {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [.yellow, .orange],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            
            Text("Featured")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(isSelected ? Color(.systemBackground) : .primary)
        }
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(isSelected ? .primary : Color(.secondarySystemGroupedBackground))
                .animation(.spring, value: isSelected)
                .transition(.scale)
        )
    }
}

// MARK: - Featured Suggestions Grid

struct FeaturedSuggestionsGrid: View {
    @Bindable var viewModel: GoalEditorViewModel
    @Binding var showingPremiumPaywall: Bool
    
    var body: some View {
        let items = viewModel.suggestionsData.featuredSuggestions
        
        LazyVGrid(columns: [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10)
        ], spacing: 10) {
            ForEach(items, id: \.suggestion.id) { item in
                SuggestionRow(
                    suggestion: item.suggestion,
                    isSelected: viewModel.selectedTemplate?.id == item.suggestion.id,
                    themePreset: item.category.themePreset
                )
                .onTapGesture {
                    if item.suggestion.isPremium == true && !SubscriptionManager.shared.isSubscribed {
                        showingPremiumPaywall = true
                    } else {
                        withAnimation(AnimationPresets.quickSpring) {
                            viewModel.selectedTemplate = item.suggestion
                            viewModel.userInput = item.suggestion.title
                        }
                        HapticFeedbackManager.trigger(.light)
                    }
                }
            }
        }
        .padding(.horizontal)
        .padding(.bottom)
    }
}

// MARK: - Premium Paywall Sheet

struct PremiumPaywallSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var hasProducts: Bool?
    @State private var isPending = false
    
    /// Only what Pro really unlocks.
    private let features = [
        ("chart.bar.fill", "Detailed progress", "Why now, this week and consistency for every goal"),
        ("checklist", "Reminders", "Turn reminders into goals and link a list to one"),
        ("hourglass", "Screen-time goals", "Set limits on daily app use"),
        ("figure.pool.swim", "More from Health", "Cycling, swimming, sleep and mindfulness"),
        ("cloud.sun.fill", "Weather", "Show goals only in the right weather"),
    ]
    
    var body: some View {
        NavigationStack {
            Group {
                switch hasProducts {
                case nil:
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                case true?:
                    SubscriptionStoreView(productIDs: ProProduct.all) { marketing }
                        .subscriptionStoreControlStyle(.prominentPicker)
                        .storeButton(.visible, for: .restorePurchases)
                case false?:
                    ScrollView {
                        marketing
                        Text("Momentum Pro isn't available right now. Please try again later.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(24)
                    }
                }
            }
            .background(Glow.paper.ignoresSafeArea())
            .tint(Glow.good)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .task {
            let products = try? await Product.products(for: ProProduct.all)
            hasProducts = !(products ?? []).isEmpty
        }
        .onInAppPurchaseCompletion { _, result in
            guard case .success(let purchase) = result else { return }
            switch purchase {
            case .success(let verification): await SubscriptionManager.shared.complete(verification)
            case .pending: isPending = true
            default: break
            }
        }
        // Also covers Restore, which finishes without a purchase.
        .onChange(of: SubscriptionManager.shared.isSubscribed) { _, subscribed in
            if subscribed { dismiss() }
        }
        .alert("Waiting for approval", isPresented: $isPending) {
            Button("OK") { dismiss() }
        } message: {
            Text("Pro unlocks as soon as the purchase is approved.")
        }
    }
    
    private var marketing: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text("Momentum Pro").font(.largeTitle.weight(.heavy)).foregroundStyle(Glow.ink)
                Text("More ways to see and shape your goals").font(.subheadline).foregroundStyle(Glow.inkSoft)
            }
            VStack(alignment: .leading, spacing: 16) {
                ForEach(features, id: \.0) { icon, title, subtitle in
                    HStack(spacing: 14) {
                        Image(systemName: icon).font(.body.weight(.bold)).foregroundStyle(Glow.accent).frame(width: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).font(.subheadline.weight(.heavy)).foregroundStyle(Glow.ink)
                            Text(subtitle).font(.caption.weight(.medium)).foregroundStyle(Glow.inkSoft)
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glowCard()
        }
        .padding(20)
    }
}
