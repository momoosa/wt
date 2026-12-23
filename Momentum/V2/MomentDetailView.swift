//
//  MomentDetailView.swift
//  Momentum — v2 design
//
//  Moment detail handoff (23 Dec 2026): answers "why is this moment showing, or
//  not showing, right now?" — a pill and a sentence, then one bento tile per
//  trigger with its live state. Tap a tile to change or remove it. The builder
//  (with its illustrated scene) stays the editor; this screen is for checking.
//

import SwiftUI
import MapKit
import MomentumKit

struct MomentDetailView: View {
    let momentID: UUID
    let goals: [Goal]
    let todaySessions: [GoalSession]
    var runningGoalID: UUID?
    var onPlay: (Goal) -> Void

    @State private var store = MomentStore.shared
    @State private var dayStrip = DayStripModel()
    @State private var editing: String?
    @State private var showBuilder = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    private var moment: Moment? { store.moments.first { $0.id == momentID } }

    var body: some View {
        Group {
            if let moment {
                TimelineView(.everyMinute) { timeline in
                    content(moment, now: timeline.date)
                }
            } else {
                ContentUnavailableView("Moment deleted", systemImage: "sparkles")
            }
        }
        .background(BentoBackground())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .task { dayStrip.load() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { dayStrip.load() } }
        .fullScreenCover(isPresented: $showBuilder) {
            if let moment {
                MomentBuilderView(moment: moment, goals: goals.filter { $0.status == .active }, isNew: false) { saved in
                    store.upsert(saved)
                } onDelete: { id in
                    store.delete(id)
                    dismiss()
                }
            }
        }
    }

    // MARK: Content

    private func content(_ moment: Moment, now: Date) -> some View {
        let draft = MomentBuilderDraft(moment: moment)
        let context = makeContext(now: now)
        var facts = TriggerFacts.live
        facts.goalTitle = goalTitle
        let tiles = TriggerTiles.tiles(for: draft, context: context, facts: facts)
        let headline = MomentHeadline.make(tiles: tiles, isEnabled: moment.isEnabled,
                                           showingFirst: showingFirst(moment, context: context))
        let members = goals.filter { $0.status == .active && moment.includes(goalID: $0.id, theme: $0.glowTheme.momentTheme) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header(moment, headline)
                TriggerBento(tiles: tiles) { editing = $0 } tile: { tile in
                    TriggerTileView(tile: tile, now: now, places: facts.places)
                }
                addRow(draft)
                if !members.isEmpty { goalsCard(members) }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .onAppear { TriggerTiles.log(tiles, momentID: moment.id) }
        .onChange(of: tiles.map(\.state)) { TriggerTiles.log(tiles, momentID: moment.id) }
        .sheet(item: Binding(get: { editing.flatMap { id in tiles.first { $0.id == id } } },
                             set: { if $0 == nil { editing = nil } })) { tile in
            TriggerOptionsSheet(tile: tile, moment: moment, goals: goals.filter { $0.status == .active },
                                goalTitle: goalTitle) { updated in
                store.upsert(updated)
            } close: {
                editing = nil
            }
        }
    }

    private func header(_ moment: Moment, _ headline: MomentHeadline) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                Text(moment.name)
                    .font(.system(size: 34, weight: .heavy))
                    .tracking(-0.8)
                    .foregroundStyle(BentoColor.text)
                    .lineLimit(2).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                StatusPill(headline: headline)
            }
            Text(headline.sentence)
                .font(.system(size: 15))
                .foregroundStyle(BentoColor.status)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
        }
        .padding(.top, 4)
        .animation(.easeInOut(duration: 0.2), value: headline)
    }

    /// Only the triggers not in use. Gone when all 8 are.
    private func addRow(_ draft: MomentBuilderDraft) -> some View {
        let used = Set(draft.stickers.map(\.type))
        let unused = StickerType.allCases.filter { !used.contains($0) && ($0 != .goal || !goals.isEmpty) }
        return Group {
            if !unused.isEmpty {
                FlowLayoutV2(spacing: 8) {
                    ForEach(unused) { type in
                        Button { add(type, to: draft) } label: {
                            Text("Add \(Self.addWord(type))")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(BentoColor.text)
                                .padding(.horizontal, 16).frame(height: 40)
                                .background(BentoColor.chip, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func goalsCard(_ members: [Goal]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("GOALS IN THIS MOMENT")
                .font(.system(size: 12, weight: .bold)).tracking(1.6)
                .foregroundStyle(BentoColor.status)
                .padding(.leading, 6)
            VStack(spacing: 0) {
                ForEach(Array(members.enumerated()), id: \.element.id) { index, goal in
                    if index > 0 { Divider().padding(.horizontal, 18) }
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(goal.title).font(.system(size: 17, weight: .bold)).foregroundStyle(BentoColor.text)
                            if let sub = subtitle(goal) {
                                Text(sub).font(.system(size: 14)).foregroundStyle(BentoColor.status).monospacedDigit()
                            }
                        }
                        Spacer()
                        Button { onPlay(goal) } label: {
                            Image(systemName: runningGoalID == goal.id ? "waveform" : "play.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(BentoColor.text)
                                .frame(width: 46, height: 46)
                                .background(BentoColor.chip, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Start \(goal.title)")
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                }
            }
            .background(BentoColor.tileYes, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(BentoColor.edgeYes, lineWidth: 1))
        }
        .padding(.top, 6)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Edit moment", systemImage: "slider.horizontal.3") { showBuilder = true }
                if let moment {
                    Button(moment.isEnabled ? "Turn off" : "Turn on",
                           systemImage: moment.isEnabled ? "pause.circle" : "play.circle") {
                        store.setEnabled(moment.id, !moment.isEnabled)
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel("More")
        }
    }

    // MARK: Data

    private func makeContext(now: Date) -> MomentContext {
        let done = todaySessions.filter { $0.markedComplete || $0.hasMetDailyTarget }
        return V2Ranking.context(now: now, dayStrip: dayStrip,
                                 weatherCondition: WeatherManager.shared.getCurrentCondition(),
                                 done: done, sessions: todaySessions, runningGoalID: runningGoalID)
    }

    /// Today shows the first moment that's on; if that's another one, say so (§3).
    private func showingFirst(_ moment: Moment, context: MomentContext) -> String? {
        guard let first = store.moments.first(where: { $0.isActive(in: context) }), first.id != moment.id else { return nil }
        return first.name
    }

    private func goalTitle(_ id: UUID?) -> String { goals.first { $0.id == id }?.title ?? "another goal" }

    private func subtitle(_ goal: Goal) -> String? {
        guard let session = todaySessions.first(where: { $0.goal?.id == goal.id }) else { return nil }
        let target = session.effectiveTargetValue
        guard target > 0 else { return nil }
        if session.targetUnit.isTimeBased { return "\(Int(target / 60)) min" }
        return "\(Int(target).formatted()) \(session.targetUnit.label)"
    }

    private func add(_ type: StickerType, to draft: MomentBuilderDraft) {
        guard let moment else { return }
        var d = draft
        d.stickers.append(BuilderCondition(type: type, defaultGoal: goals.first { $0.status == .active }?.id))
        store.upsert(d.moment(name: moment.name))
        editing = type.rawValue
    }

    private static func addWord(_ type: StickerType) -> String {
        switch type {
        case .place: "place"
        case .time: "time"
        case .weather: "weather"
        case .goal: "goal link"
        case .calendar: "calendar"
        case .mood: "mood"
        case .bedtime: "bedtime"
        case .focus: "Focus"
        }
    }
}

// MARK: - Options sheet (§6)

/// The builder's own editor for a sticker, saved as it changes. Conditions the
/// builder can't edit only offer Remove.
private struct TriggerOptionsSheet: View {
    let tile: TriggerTile
    let moment: Moment
    let goals: [Goal]
    let goalTitle: (UUID?) -> String
    var save: (Moment) -> Void
    var close: () -> Void

    @State private var condition: BuilderCondition?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let binding = Binding($condition) {
                StickerEditor(condition: binding, goals: goals, goalTitle: goalTitle, remove: remove, done: close)
            } else {
                HStack {
                    Label(tile.title, systemImage: tile.symbol).font(Glow.body(15, weight: .heavy))
                    Spacer()
                    Button("Remove", action: remove).font(Glow.body(13, weight: .heavy)).foregroundStyle(Glow.bad)
                    Button("Done", action: close).font(Glow.body(13, weight: .heavy))
                }
                Text("This trigger can be removed here. To change it, use Edit moment.")
                    .font(Glow.body(13)).foregroundStyle(Glow.inkSoft)
            }
            if tile.state == .unknown { fixHint }
        }
        .padding(20)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            condition = tile.sticker.flatMap { type in MomentBuilderDraft(moment: moment).stickers.first { $0.type == type } }
        }
        .onChange(of: condition) { _, new in
            guard let new else { return }
            var d = MomentBuilderDraft(moment: moment)
            guard let i = d.stickers.firstIndex(where: { $0.type == new.type }) else { return }
            d.stickers[i] = new
            save(d.moment(name: moment.name))
        }
    }

    /// What's missing for an unknown tile, in words (the fix flows aren't designed yet).
    private var fixHint: some View {
        let text: String = switch tile.sticker {
        case .place: "Momentum needs location access, and the place saved in Me → Places."
        case .focus: "Open iOS Settings → Focus, choose this Focus, then Add Filter → Momentum."
        case .mood: "Say how you feel today on the Today tab."
        case .bedtime: "Set a bedtime in Me → Wind down."
        case .calendar: "Allow calendar access in iOS Settings → Momentum."
        case .weather: "Weather updates when Momentum is open and has your location."
        default: "This can't be checked right now."
        }
        return Label(text, systemImage: "exclamationmark.circle")
            .font(Glow.body(13)).foregroundStyle(Glow.inkSoft)
    }

    private func remove() {
        var d = MomentBuilderDraft(moment: moment)
        if let type = tile.sticker {
            d.stickers.removeAll { $0.type == type }
        } else if let i = Int(tile.id.replacingOccurrences(of: "kept-", with: "")), d.preserved.indices.contains(i) {
            d.preserved.remove(at: i)
        }
        save(d.moment(name: moment.name))
        close()
    }
}

// MARK: - Grid

private struct BentoIndexKey: LayoutValueKey {
    static let defaultValue = -1
}

/// 6 columns, 10 pt gaps, 104 pt rows (§4).
struct BentoLayout: Layout {
    var roles: [TriggerTile.Role]
    var gap: CGFloat = 10
    var rowHeight: CGFloat = 104

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = BentoPlanner.slots(for: roles).map { $0.row + $0.rows }.max() ?? 0
        return CGSize(width: proposal.width ?? 366, height: rows == 0 ? 0 : span(rows, rowHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let unit = (bounds.width - gap * 5) / 6
        let slots = BentoPlanner.slots(for: roles)
        for view in subviews {
            guard let slot = slots.first(where: { $0.index == view[BentoIndexKey.self] }) else { continue }
            view.place(at: CGPoint(x: bounds.minX + CGFloat(slot.column) * (unit + gap),
                                   y: bounds.minY + CGFloat(slot.row) * (rowHeight + gap)),
                       proposal: ProposedViewSize(width: span(slot.columns, unit), height: span(slot.rows, rowHeight)))
        }
    }

    private func span(_ count: Int, _ unit: CGFloat) -> CGFloat { CGFloat(count) * unit + CGFloat(count - 1) * gap }
}

struct TriggerBento<Tile: View>: View {
    let tiles: [TriggerTile]
    let onTap: (String) -> Void
    @ViewBuilder let tile: (TriggerTile) -> Tile

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // At accessibility text sizes: one full-width column whose rows can grow.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(BentoLayout(roles: tiles.map(\.role)))
        layout {
            ForEach(Array(tiles.enumerated()), id: \.element.id) { index, t in
                Button { onTap(t.id) } label: {
                    tile(t)
                        .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? (t.role == .place ? 218 : 104) : nil,
                               maxHeight: typeSize.isAccessibilitySize ? nil : .infinity)
                }
                .buttonStyle(TilePress())
                .layoutValue(key: BentoIndexKey.self, value: index)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(t.title), \(t.detail), \(t.state.spoken)")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onTap(t.id) }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.22) : .timingCurve(0.22, 1, 0.36, 1, duration: 0.46),
                   value: tiles.map(\.id))
    }
}

private struct TilePress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension MomentConditionState {
    var spoken: String {
        switch self {
        case .yes: "holds now"
        case .no: "does not hold now"
        case .unknown: "cannot be checked"
        }
    }
}

// MARK: - Tiles (§5)

private struct TriggerTileView: View {
    let tile: TriggerTile
    let now: Date
    let places: [MomentPlace: SavedPlace]

    var body: some View {
        Group {
            switch tile.role {
            case .place: PlaceTile(tile: tile, places: places)
            case .time: TimeTile(tile: tile, now: now)
            case .small: SmallTile(tile: tile)
            }
        }
        .background(tile.state == .yes ? BentoColor.tileYes : BentoColor.tileNo,
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { TileEdge(state: tile.state) }
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct TileEdge: View {
    let state: MomentConditionState
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        switch state {
        case .yes: shape.strokeBorder(BentoColor.edgeYes, lineWidth: 1)
        case .no: shape.strokeBorder(BentoColor.block, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
        case .unknown: shape.strokeBorder(BentoColor.unknown, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
        }
    }
}

/// Filled tick, minus, or exclamation — state is never shown by colour alone.
private struct StateMark: View {
    let state: MomentConditionState
    var size: CGFloat = 28
    var body: some View {
        switch state {
        case .yes:
            Image(systemName: "checkmark")
                .font(.system(size: size * 0.46, weight: .heavy))
                .foregroundStyle(BentoColor.tick)
                .frame(width: size, height: size)
                .background(BentoColor.accent, in: Circle())
        case .no:
            Image(systemName: "minus.circle").font(.system(size: size * 0.92, weight: .medium)).foregroundStyle(BentoColor.block)
        case .unknown:
            Image(systemName: "exclamationmark.circle").font(.system(size: size * 0.92, weight: .medium)).foregroundStyle(BentoColor.unknown)
        }
    }
}

private struct SmallTile: View {
    let tile: TriggerTile
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                Image(systemName: tile.symbol)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(tile.state == .yes ? BentoColor.accent : BentoColor.status)
                Spacer()
                StateMark(state: tile.state)
            }
            Spacer(minLength: 4)
            Text(tile.title)
                .font(.system(size: 13.5, weight: .bold)).monospacedDigit()
                .foregroundStyle(BentoColor.text)
                .lineLimit(2).minimumScaleFactor(0.8)
            Text(tile.detail)
                .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                .foregroundStyle(tile.state == .no ? BentoColor.blockText : BentoColor.status)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct TimeTile: View {
    let tile: TriggerTile
    let now: Date

    private var windows: [MomentTimeWindow] {
        switch tile.condition {
        case .timeWindow(let s, let e, _): [MomentTimeWindow(start: s, end: e)]
        case .timeWindows(let ws, _): ws
        default: []
        }
    }

    private var days: Set<Int> {
        switch tile.condition {
        case .timeWindow(_, _, let d), .timeWindows(_, let d): d
        default: []
        }
    }

    var body: some View {
        let cal = Calendar.current
        let minute = TriggerTiles.minuteOfDay(now, cal)
        let today = cal.component(.weekday, from: now)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(tile.title)
                    .font(.system(size: 17, weight: .bold)).monospacedDigit()
                    .foregroundStyle(BentoColor.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                StateMark(state: tile.state, size: 26)
            }
            // 24-hour bar: the window filled (two pieces past midnight), a marker for now.
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(BentoColor.track)
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                        Capsule().fill(BentoColor.accent)
                            .frame(width: max(6, w * CGFloat(seg.1 - seg.0) / 1440))
                            .offset(x: w * CGFloat(seg.0) / 1440)
                    }
                    RoundedRectangle(cornerRadius: 1.5).fill(BentoColor.text)
                        .frame(width: 3, height: 18)
                        .offset(x: w * CGFloat(minute) / 1440 - 1.5)
                }
                .frame(height: 10)
                .frame(maxHeight: .infinity)
            }
            .frame(height: 18)
            HStack(spacing: 0) {
                ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in
                    let on = days.isEmpty || days.contains(day)
                    VStack(spacing: 3) {
                        Text(cal.veryShortWeekdaySymbols[day - 1])
                            .font(.system(size: 11, weight: day == today ? .heavy : .semibold))
                            .foregroundStyle(day == today ? BentoColor.text : BentoColor.status)
                        Circle().fill(on ? BentoColor.accent : BentoColor.track).frame(width: 5, height: 5)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.linear(duration: 0.3), value: minute)
    }

    private var segments: [(Int, Int)] {
        windows.flatMap { w in w.start <= w.end ? [(w.start, w.end)] : [(w.start, 1440), (0, w.end)] }
    }
}

private struct PlaceTile: View {
    let tile: TriggerTile
    let places: [MomentPlace: SavedPlace]

    private var pins: [SavedPlace] {
        let wanted: [MomentPlace] = switch tile.condition {
        case .place(let p): [p]
        case .places(let ps): MomentPlace.allCases.filter(ps.contains)
        default: []
        }
        return wanted.compactMap { places[$0] }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if pins.isEmpty {
                BentoColor.land
                Image(systemName: "mappin.slash")
                    .font(.system(size: 28)).foregroundStyle(BentoColor.status)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                PlaceMap(pins: pins, highlight: tile.state == .yes)
            }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(tile.title).font(.system(size: 15, weight: .bold)).foregroundStyle(BentoColor.text)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Text(tile.detail).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(tile.state == .no ? BentoColor.blockText : BentoColor.status)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                StateMark(state: tile.state, size: 26)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(BentoColor.label, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(10)
        }
    }
}

/// A MapKit snapshot (an image, so light and dark are made and cached separately),
/// with the radius circles and pins drawn on top — snapshots don't include overlays.
private struct PlaceMap: View {
    let pins: [SavedPlace]
    let highlight: Bool

    @Environment(\.colorScheme) private var scheme
    @State private var snap: PlaceSnapshot?

    var body: some View {
        GeometryReader { geo in
            let size = CGSize(width: geo.size.width.rounded(), height: geo.size.height.rounded())
            ZStack {
                BentoColor.land
                if let snap, snap.size == size {
                    Image(uiImage: snap.image).resizable()
                    ForEach(Array(snap.circles.enumerated()), id: \.offset) { _, c in
                        Circle()
                            .fill(BentoColor.accent.opacity(0.16))
                            .overlay(Circle().strokeBorder(BentoColor.accent, lineWidth: 2.5))
                            .frame(width: c.radius * 2, height: c.radius * 2)
                            .position(c.center)
                        Circle().fill(BentoColor.accent)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                            .frame(width: 16, height: 16)
                            .position(c.center)
                    }
                }
            }
            .task(id: PlaceSnapshot.key(pins, size, scheme)) {
                guard size.width > 0, size.height > 0 else { return }
                snap = await PlaceSnapshot.make(pins: pins, size: size, dark: scheme == .dark)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct PlaceSnapshot {
    struct Ring { let center: CGPoint; let radius: CGFloat }
    let image: UIImage
    let size: CGSize
    let circles: [Ring]

    @MainActor private static var cache: [String: PlaceSnapshot] = [:]

    static func key(_ pins: [SavedPlace], _ size: CGSize, _ scheme: ColorScheme) -> String {
        let p = pins.map { String(format: "%.5f,%.5f,%.0f", $0.latitude, $0.longitude, $0.radius) }.joined(separator: ";")
        return "\(p)|\(Int(size.width))x\(Int(size.height))|\(scheme == .dark ? "d" : "l")"
    }

    @MainActor
    static func make(pins: [SavedPlace], size: CGSize, dark: Bool) async -> PlaceSnapshot? {
        let key = key(pins, size, dark ? .dark : .light)
        if let hit = cache[key] { return hit }

        let lats = pins.map(\.latitude), lons = pins.map(\.longitude)
        let center = CLLocationCoordinate2D(latitude: (lats.min()! + lats.max()!) / 2,
                                            longitude: (lons.min()! + lons.max()!) / 2)
        // Room for every circle.
        let spreadLat = (lats.max()! - lats.min()!) * 111_000
        let spreadLon = (lons.max()! - lons.min()!) * 111_000 * cos(center.latitude * .pi / 180)
        let radius = pins.map(\.radius).max() ?? 100
        let meters = max(spreadLat, spreadLon) * 1.5 + radius * 5
        let aspect = size.width / size.height
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: center,
                                            latitudinalMeters: meters / min(aspect, 1),
                                            longitudinalMeters: meters * max(aspect, 1))
        options.size = size
        options.pointOfInterestFilter = .excludingAll
        options.traitCollection = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)

        guard let shot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        let rings = pins.map { pin -> Ring in
            let c = CLLocationCoordinate2D(latitude: pin.latitude, longitude: pin.longitude)
            let edge = CLLocationCoordinate2D(latitude: pin.latitude + pin.radius / 111_000, longitude: pin.longitude)
            let p = shot.point(for: c), e = shot.point(for: edge)
            return Ring(center: p, radius: max(10, abs(p.y - e.y)))
        }
        let image = shot.image
        let result = PlaceSnapshot(image: image, size: size, circles: rings)
        cache[key] = result
        return result
    }
}

// MARK: - Pill and background

private struct StatusPill: View {
    let headline: MomentHeadline
    var body: some View {
        Text(headline.pill)
            .font(.system(size: 17, weight: .bold)).monospacedDigit()
            .foregroundStyle(foreground)
            .padding(.horizontal, 16).frame(height: 40)
            .background(background, in: Capsule())
            .fixedSize()
            .accessibilityLabel("Status: \(headline.pill)")
    }

    private var foreground: Color {
        switch headline.tone {
        case .on: BentoColor.tick
        case .waiting: BentoColor.blockText
        case .none, .off: BentoColor.status
        }
    }

    private var background: Color {
        switch headline.tone {
        case .on: BentoColor.accent
        case .waiting: BentoColor.block.opacity(0.16)
        case .none, .off: BentoColor.chip
        }
    }
}

/// #F4F6F7 with soft colour blooms in light; plain #0B0C0E in dark (§9).
private struct BentoBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            BentoColor.background
            if scheme == .light {
                Circle().fill(Color(glowHex: 0x7FC8E6, opacity: 0.55)).frame(width: 420).blur(radius: 90)
                    .offset(x: -110, y: -330)
                Circle().fill(Color(glowHex: 0xF6B69A, opacity: 0.35)).frame(width: 320).blur(radius: 90)
                    .offset(x: 190, y: 40)
                Circle().fill(Color(glowHex: 0x9ED3E8, opacity: 0.35)).frame(width: 380).blur(radius: 100)
                    .offset(x: 0, y: 420)
            }
        }
        .ignoresSafeArea()
    }
}

enum BentoColor {
    static let background = Color.glow(0xF4F6F7, 0x0B0C0E)
    static let tileYes = Color.glow(0xFFFFFF, 0xFFFFFF, lightOpacity: 0.72, darkOpacity: 0.12)
    static let tileNo = Color.glow(0xFFFFFF, 0xFFFFFF, lightOpacity: 0.40, darkOpacity: 0.04)
    static let edgeYes = Color.glow(0xFFFFFF, 0xFFFFFF, lightOpacity: 0.90, darkOpacity: 0.16)
    static let accent = Color.glow(0x0A7EA4, 0x5ED2F0)
    static let tick = Color.glow(0xFFFFFF, 0x08131A)
    static let block = Color.glow(0xC2542A, 0xFF8A5B)
    static let blockText = Color.glow(0xA84420, 0xFF9A70)
    static let unknown = Color.glow(0x0B0C0E, 0xFFFFFF, lightOpacity: 0.5, darkOpacity: 0.5)
    static let text = Color.glow(0x0B0C0E, 0xFFFFFF)
    static let status = Color.glow(0x0B0C0E, 0xFFFFFF, lightOpacity: 0.66, darkOpacity: 0.68)
    static let track = Color.glow(0x0B0C0E, 0xFFFFFF, lightOpacity: 0.10, darkOpacity: 0.14)
    static let chip = Color.glow(0x0B0C0E, 0xFFFFFF, lightOpacity: 0.07, darkOpacity: 0.10)
    static let land = Color.glow(0xE7ECEC, 0x1C1F22)
    static let label = Color.glow(0xFFFFFF, 0x16191C, lightOpacity: 0.86, darkOpacity: 0.86)
}
