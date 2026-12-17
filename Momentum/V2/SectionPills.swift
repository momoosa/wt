//
//  SectionPills.swift
//  Momentum — v2 design
//
//  The pills floating over Today and Goal detail: one per section, lit for the section
//  being read; tapping one scrolls to it.
//

import SwiftUI
import MomentumKit

struct SectionPill<ID: Hashable>: Identifiable {
    let id: ID
    let title: String
    let symbol: String
    var count: Int?
}

extension View {
    /// Records where a section starts and makes it a scroll target for its pill.
    /// Goes inside content marked with `sectionContent()`.
    @ViewBuilder
    func sectionAnchor<ID: Hashable>(_ id: ID, in positions: Binding<[ID: CGFloat]>, enabled: Bool = true) -> some View {
        if enabled {
            self.id(id)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("sectionContent")).minY } action: {
                    positions.wrappedValue[id] = $0
                }
        } else {
            self
        }
    }

    /// Marks the scroll view's content as what section positions are measured in.
    func sectionContent() -> some View {
        coordinateSpace(.named("sectionContent"))
    }

    /// Pills over a scroll view, just under the navigation bar. A single section needs none.
    func sectionPills<ID: Hashable>(_ pills: [SectionPill<ID>], positions: [ID: CGFloat], proxy: ScrollViewProxy) -> some View {
        modifier(SectionPillsOverlay(pills: pills, positions: positions, proxy: proxy))
    }
}

private struct SectionPillsOverlay<ID: Hashable>: ViewModifier {
    let pills: [SectionPill<ID>]
    let positions: [ID: CGFloat]
    let proxy: ScrollViewProxy

    @State private var active: ID?
    /// A tapped pill stays lit until the user scrolls by hand.
    @State private var tapped: ID?

    func body(content: Content) -> some View {
        content
            // Highlight the section under the pills (the last one whose top has scrolled up to them).
            .onScrollGeometryChange(for: ID?.self) { geo in
                let top = geo.contentOffset.y + geo.contentInsets.top - 8 + 24
                let present = pills.map(\.id)
                // Scrolled to the end: the last section can't reach the pills, so it wins.
                // (containerSize excludes the insets.)
                let visibleTop = geo.contentOffset.y + geo.contentInsets.top
                if visibleTop > 4, visibleTop + geo.containerSize.height >= geo.contentSize.height - 2 {
                    return present.last
                }
                return present.last { (positions[$0] ?? .infinity) <= top } ?? present.first
            } action: { _, new in
                if tapped == nil { active = new }
            }
            .onScrollPhaseChange { _, phase in
                if phase == .interacting { tapped = nil }
            }
            // The margin keeps the first card (and scroll-to targets) clear of the pills.
            .contentMargins(.top, pills.count > 1 ? 46 : 0, for: .scrollContent)
            .overlay(alignment: .top) {
                if pills.count > 1 {
                    SectionPillRow(pills: pills, active: active ?? pills.first?.id) { id in
                        tapped = id
                        active = id
                        withAnimation(.snappy) { proxy.scrollTo(id, anchor: .top) }
                    }
                }
            }
    }
}

private struct SectionPillRow<ID: Hashable>: View {
    let pills: [SectionPill<ID>]
    let active: ID?
    var onTap: (ID) -> Void

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(pills) { pill in
                        let on = pill.id == active
                        Button {
                            onTap(pill.id)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: pill.symbol).font(.system(size: 11, weight: .bold))
                                Text(pill.title).font(Glow.body(13, weight: .bold)).lineLimit(1)
                                if let count = pill.count {
                                    Text("\(count)").font(Glow.body(12, weight: .semibold))
                                        .foregroundStyle(on ? Glow.onInk.opacity(0.7) : Glow.inkSoft)
                                }
                            }
                            .foregroundStyle(on ? Glow.onInk : Glow.ink)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .glassEffect(on ? .regular.tint(Glow.ink).interactive() : .regular.interactive(), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .id(pill.id)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 6)
            }
        }
        .scrollIndicators(.hidden)
        .animation(.snappy, value: active)
        // The row can outrun the screen: keep the lit one in view.
        .onChange(of: active) { _, id in
            guard let id else { return }
            withAnimation(.snappy) { proxy.scrollTo(id, anchor: .center) }
        }
        } // ScrollViewReader
    }
}
