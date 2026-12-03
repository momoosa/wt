//
//  MomentBuilderScene.swift
//  Momentum — v2 design
//
//  README §19.3 — the living scene above the moment builder. A ZStack of layers
//  driven by the sticker list: the sky cross-fades by daypart, the sun springs
//  along its arc, weather drifts and falls, props pop onto the hill. Laid out on
//  the prototype's 390 × 330 canvas and scaled to the screen width.
//  Reduce Motion: no drift, rain, rotation or bobbing — just state cross-fades.
//

import SwiftUI
import MomentumKit

struct MomentScene: View {
    let stickers: [BuilderCondition]
    let goal: (UUID?) -> Goal?
    var celebrate = 0
    /// Status-bar height: the sky fills it, everything else starts below it.
    var topInset: CGFloat = 0
    var onTap: (StickerType) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let height: CGFloat = 330

    private func find(_ t: StickerType) -> BuilderCondition? { stickers.first { $0.type == t } }

    /// morning · midday · afternoon · evening · night · none
    private var part: String {
        if find(.bedtime) != nil { return "night" }
        if let t = find(.time), let first = t.windows.first { return Daypart.of(first).id }
        return "none"
    }

    var isNight: Bool { part == "night" }
    private var rain: Bool { find(.weather)?.weathers.first == .rain }
    private var cold: Bool { find(.weather)?.weathers.first == .cold }
    private var sunny: Bool { [MomentWeather.sun, .warm].contains(find(.weather)?.weathers.first ?? .dry) }
    private var cloudy: Bool { [MomentWeather.dry, .rain, .cold].contains(find(.weather)?.weathers.first ?? .sun) && find(.weather) != nil }

    private static let skies: [(String, UInt32, UInt32)] = [
        ("morning", 0xFFD3B8, 0xFDEBDD), ("midday", 0xAFD6FF, 0xE5F1FF), ("afternoon", 0xC9DEF7, 0xF5EADB),
        ("evening", 0xFFAE8A, 0xD8A2D8), ("night", 0x24285A, 0x5C4F92), ("none", 0xDCE7F4, 0xF4F4F7),
    ]

    /// Position on the 06:00 → 22:00 arc, in canvas points.
    private static func arcPoint(_ window: MomentTimeWindow?) -> CGPoint {
        let mid = window.map { Double($0.start + $0.end) / 2 } ?? 780
        let k = min(max((mid - 360) / 960, 0), 1)
        return CGPoint(x: 40 + k * 310, y: 190 - sin(.pi * k) * 130)
    }

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / 390
            ZStack(alignment: .topLeading) {
                sky
                if isNight { Stars(paused: reduceMotion).frame(width: geo.size.width, height: 150) }

                if let t = find(.time) {
                    ArcPath()
                        .stroke(.white.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [3, 6]))
                        .frame(width: 390, height: 220)
                        .scaleEffect(scale, anchor: .topLeading)
                    ForEach(Array(t.windows.dropFirst().enumerated()), id: \.offset) { _, w in
                        let p = Self.arcPoint(w)
                        Circle()
                            .fill(RadialGradient(colors: [Color(glowHex: 0xFFF3B0), Color(glowHex: 0xFFC85A), Color(glowHex: 0xFFA94D)],
                                                 center: UnitPoint(x: 0.35, y: 0.35), startRadius: 0, endRadius: 22))
                            .frame(width: 36, height: 36)
                            .opacity(0.45)
                            .position(x: p.x * scale, y: p.y)
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }

                sunOrMoon
                    .position(x: Self.arcPoint(find(.time)?.windows.first).x * scale, y: Self.arcPoint(find(.time)?.windows.first).y)
                    .animation(reduceMotion ? .easeInOut(duration: 0.7) : .spring(response: 0.7, dampingFraction: 0.62), value: find(.time)?.windows.first)
                    .opacity(rain ? 0.35 : 1)

                if cloudy {
                    DriftingClouds(dark: rain, paused: reduceMotion, width: geo.size.width)
                        .transition(.opacity)
                }
                if rain { Precipitation(kind: .rain, paused: reduceMotion).transition(.opacity) }
                if cold { Precipitation(kind: .snow, paused: reduceMotion).transition(.opacity) }

                Hills(night: isNight, rain: rain)
                    .frame(width: geo.size.width, height: 120)
                    .offset(y: Self.height - 120)

                props(scale: scale)

                if stickers.isEmpty {
                    Text("Add stickers to build the moment ↓")
                        .font(Glow.body(14, weight: .bold))
                        .foregroundStyle(Color(glowHex: 0x1C1C1E).opacity(0.6))
                        .frame(width: geo.size.width)
                        .offset(y: 120)
                }

                if celebrate > 0 {
                    Confetti(trigger: celebrate)
                        .position(x: geo.size.width / 2, y: 170)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geo.size.width, height: Self.height, alignment: .topLeading)
            .offset(y: topInset)
            .background(alignment: .top) {
                // The sky's top colour runs up behind the status bar.
                sky.frame(height: Self.height + topInset, alignment: .top)
            }
            .frame(width: geo.size.width, height: Self.height + topInset, alignment: .topLeading)
            .clipped()
            .animation(.easeInOut(duration: 0.7), value: part)
            .animation(.easeInOut(duration: 0.7), value: find(.weather)?.weathers)
            .animation(.spring(response: 0.55, dampingFraction: 0.55), value: stickers)
        }
        .frame(height: Self.height + topInset)
    }

    // MARK: Sky & sun

    private var sky: some View {
        ZStack {
            ForEach(Self.skies, id: \.0) { key, top, bottom in
                LinearGradient(colors: [Color(glowHex: top), Color(glowHex: bottom)], startPoint: .top, endPoint: .bottom)
                    .opacity(key == part ? 1 : 0)
            }
            LinearGradient(colors: [Color(glowHex: 0x8C9BB0), Color(glowHex: 0xC3CCD8)], startPoint: .top, endPoint: .bottom)
                .opacity(rain ? 0.75 : 0)
            if cold {
                LinearGradient(colors: [Color(red: 210 / 255, green: 235 / 255, blue: 1).opacity(0.6), .clear], startPoint: .top, endPoint: .bottom)
            }
        }
    }

    @ViewBuilder
    private var sunOrMoon: some View {
        if isNight {
            Image(systemName: "moon.fill")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Color(glowHex: 0xFFF6D8))
                .shadow(color: Color(glowHex: 0xFFF6D8).opacity(0.7), radius: 15)
                .frame(width: 52, height: 52)
                .transition(.opacity)
        } else {
            ZStack {
                if sunny { SunRays(paused: reduceMotion).frame(width: 84, height: 84) }
                Circle()
                    .fill(RadialGradient(colors: [Color(glowHex: 0xFFF3B0), Color(glowHex: 0xFFC85A), Color(glowHex: 0xFFA94D)],
                                         center: UnitPoint(x: 0.35, y: 0.35), startRadius: 0, endRadius: 34))
                    .frame(width: 52, height: 52)
                    .shadow(color: Color(red: 1, green: 190 / 255, blue: 80 / 255).opacity(sunny ? 0.8 : 0.45), radius: sunny ? 20 : 9)
            }
            .transition(.opacity)
        }
    }

    // MARK: Props

    @ViewBuilder
    private func props(scale: CGFloat) -> some View {
        let lit = isNight || part == "evening"
        if let p = find(.place) {
            let hasAlt = p.places.count > 1
            PlaceProp(place: p.places[0], lit: lit)
                .id("place-\(p.places[0].rawValue)")
                .placed(left: (hasAlt ? 104 : 150) * scale, bottom: 52, height: PlaceProp.height(p.places[0]))
                .onTapGesture { onTap(.place) }
                .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
            if hasAlt {
                PlaceProp(place: p.places[1], lit: lit)
                    .overlay(alignment: .topLeading) {
                        SceneBadge(text: "or").offset(x: -14, y: 18)
                    }
                    .scaleEffect(0.78, anchor: .bottomLeading)
                    .id("place2-\(p.places[1].rawValue)")
                    .placed(left: 214 * scale, bottom: 58, height: PlaceProp.height(p.places[1]))
                    .onTapGesture { onTap(.place) }
                    .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
            }
        }
        if let w = find(.weather) {
            if w.weathers.count > 1 {
                SceneBadge(text: "or " + w.weathers.dropFirst().map(MomentWords.weatherWord).joined(separator: " / "))
                    .placed(right: 20, top: 104)
                    .onTapGesture { onTap(.weather) }
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            } else if w.weathers.first == .warm {
                SceneBadge(text: "22°+", symbol: "thermometer.sun.fill")
                    .placed(right: 20, top: 104)
                    .onTapGesture { onTap(.weather) }
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
        if let g = find(.goal) {
            GoalBubble(condition: g, goal: goal(g.goalID))
                .bobbing(true, paused: reduceMotion)
                .id("goal-\(g.goalID?.uuidString ?? "")-\(g.goalMode.rawValue)")
                .placed(left: 16, top: 108)
                .onTapGesture { onTap(.goal) }
                .transition(.scale(scale: 0.3).combined(with: .opacity))
        }
        if let c = find(.calendar) {
            CalendarCard(condition: c)
                .bobbing(true, paused: reduceMotion, period: 3.6)
                .id("cal-\(c.calendarMode.rawValue)")
                .placed(right: 16, top: 104)
                .onTapGesture { onTap(.calendar) }
                .transition(.scale(scale: 0.3).combined(with: .opacity))
        }
        if let m = find(.mood) {
            MoodBubble(mood: m.moods[0])
                .bobbing(true, paused: reduceMotion, period: 2.8)
                .id("mood-\(m.moods[0].rawValue)")
                .placed(right: find(.calendar) != nil ? 120 : 26, bottom: 118, height: 44)
                .onTapGesture { onTap(.mood) }
                .transition(.scale(scale: 0.3).combined(with: .opacity))
        }
        if find(.bedtime) != nil {
            BedProp(paused: reduceMotion)
                .placed(left: 268 * scale, bottom: 54, height: 50)
                .onTapGesture { onTap(.bedtime) }
                .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
        }
        if let f = find(.focus) {
            SceneBadge(text: f.focuses.map(\.displayName).joined(separator: " or ") + " Focus", symbol: "moon.fill")
                .placed(left: 18, bottom: 112, height: 28)
                .onTapGesture { onTap(.focus) }
                .transition(.scale(scale: 0.3).combined(with: .opacity))
        }
    }
}

// MARK: - Placement on the 330pt-tall canvas

private extension View {
    func placed(left: CGFloat? = nil, right: CGFloat? = nil, top: CGFloat? = nil, bottom: CGFloat? = nil, height: CGFloat = 0) -> some View {
        let y = top ?? (MomentScene.height - (bottom ?? 0) - height)
        return frame(maxWidth: .infinity, alignment: right != nil ? .trailing : .leading)
            .padding(.leading, left ?? 0)
            .padding(.trailing, right ?? 0)
            .offset(y: y)
    }

    func bobbing(_ on: Bool, paused: Bool, period: Double = 3.2) -> some View {
        modifier(Bob(on: on && !paused, period: period))
    }
}

private struct Bob: ViewModifier {
    let on: Bool
    let period: Double
    func body(content: Content) -> some View {
        if on {
            TimelineView(.animation) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                content.offset(y: -2.5 + 2.5 * cos(t * 2 * .pi / period))
            }
        } else {
            content
        }
    }
}

// MARK: - Sky pieces

private struct ArcPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 40, y: 190))
        p.addQuadCurve(to: CGPoint(x: 350, y: 190), control: CGPoint(x: 195, y: -70))
        return p
    }
}

private struct Stars: View {
    let paused: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: paused)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { gc, size in
                for i in 0..<14 {
                    let x = CGFloat((i * 71) % 370 + 10) * size.width / 390
                    let y = CGFloat((i * 37) % 120 + 14)
                    let speed = 1.6 + Double(i % 4) * 0.4
                    let alpha = paused ? 0.8 : 0.2 + 0.8 * (0.5 + 0.5 * sin(t * 2 * .pi / speed + Double(i) * 0.2))
                    gc.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3)), with: .color(.white.opacity(alpha)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct SunRays: View {
    let paused: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) { ctx in
            let angle = paused ? 0 : (ctx.date.timeIntervalSinceReferenceDate / 18).truncatingRemainder(dividingBy: 1) * 360
            Canvas { gc, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                for i in 0..<12 {
                    let a = Double(i) * .pi / 6
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + cos(a - 0.07) * 28, y: c.y + sin(a - 0.07) * 28))
                    p.addLine(to: CGPoint(x: c.x + cos(a) * 42, y: c.y + sin(a) * 42))
                    p.addLine(to: CGPoint(x: c.x + cos(a + 0.07) * 28, y: c.y + sin(a + 0.07) * 28))
                    p.closeSubpath()
                    gc.fill(p, with: .color(Color(red: 1, green: 214 / 255, blue: 120 / 255).opacity(0.55)))
                }
            }
            .rotationEffect(.degrees(angle))
        }
        .allowsHitTesting(false)
    }
}

private struct CloudShape: View {
    var dark: Bool
    var body: some View {
        let fill = dark ? Color(glowHex: 0x7F8DA3) : .white
        ZStack(alignment: .bottomLeading) {
            Circle().fill(fill).frame(width: 36, height: 36).offset(x: 6, y: -4)
            Circle().fill(fill).frame(width: 48, height: 48).offset(x: 28, y: -10)
            Circle().fill(fill).frame(width: 40, height: 40).offset(x: 62, y: -6)
            Capsule().fill(fill).frame(width: 110, height: 26).offset(x: 6)
        }
        .frame(width: 130, height: 52, alignment: .bottomLeading)
    }
}

private struct DriftingClouds: View {
    let dark: Bool
    let paused: Bool
    let width: CGFloat
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { i in
                    let duration = 22.0 + Double(i) * 7
                    let phase = paused ? 0.3 + Double(i) * 0.25 : ((t / duration) + Double(i) * 0.36).truncatingRemainder(dividingBy: 1)
                    CloudShape(dark: dark)
                        .scaleEffect(1 - CGFloat(i) * 0.18, anchor: .topLeading)
                        .opacity(dark ? 0.95 : 0.85)
                        .offset(x: -120 + phase * (width + 240), y: 40 + CGFloat(i) * 34)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct Precipitation: View {
    enum Kind { case rain, snow }
    let kind: Kind
    let paused: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { gc, size in
                let count = kind == .rain ? 34 : 16
                for i in 0..<count {
                    let duration = kind == .rain ? 0.7 + Double(i % 5) * 0.12 : 3 + Double(i % 4)
                    let delay = kind == .rain ? Double(i % 7) * 0.13 : Double(i) * 0.3
                    let phase = paused ? Double(i % 10) / 10 : ((t + delay) / duration).truncatingRemainder(dividingBy: 1)
                    let x = CGFloat((i * (kind == .rain ? 53 : 61)) % 390) * size.width / 390
                    let y = -20 + phase * (MomentScene.height + 20)
                    if kind == .rain {
                        gc.fill(Path(roundedRect: CGRect(x: x, y: y, width: 1.6, height: 14), cornerRadius: 1), with: .color(.white.opacity(0.75)))
                    } else {
                        gc.fill(Path(ellipseIn: CGRect(x: x + phase * 20, y: y, width: 5, height: 5)), with: .color(.white))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct Hills: View {
    let night: Bool
    let rain: Bool
    var body: some View {
        Canvas { gc, size in
            let sx = size.width / 390
            var back = Path()
            back.move(to: CGPoint(x: 0, y: 50))
            back.addQuadCurve(to: CGPoint(x: 200 * sx, y: 40), control: CGPoint(x: 90 * sx, y: 18))
            back.addQuadCurve(to: CGPoint(x: 390 * sx, y: 30), control: CGPoint(x: 300 * sx, y: 58))
            back.addLine(to: CGPoint(x: size.width, y: size.height))
            back.addLine(to: CGPoint(x: 0, y: size.height))
            back.closeSubpath()
            var front = Path()
            front.move(to: CGPoint(x: 0, y: 78))
            front.addQuadCurve(to: CGPoint(x: 240 * sx, y: 74), control: CGPoint(x: 120 * sx, y: 56))
            front.addQuadCurve(to: CGPoint(x: 390 * sx, y: 66), control: CGPoint(x: 320 * sx, y: 90))
            front.addLine(to: CGPoint(x: size.width, y: size.height))
            front.addLine(to: CGPoint(x: 0, y: size.height))
            front.closeSubpath()
            gc.fill(back, with: .color(Color(glowHex: night ? 0x3E5A4F : rain ? 0x8FB49B : 0xB9E2B0)))
            gc.fill(front, with: .color(Color(glowHex: night ? 0x2F4A40 : rain ? 0x7AA287 : 0x9FD69A)))
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Props

private struct PlaceProp: View {
    let place: MomentPlace
    let lit: Bool

    static func height(_ p: MomentPlace) -> CGFloat {
        switch p {
        case .home: 86
        case .work: 110
        case .gym: 80
        case .out: 84
        }
    }

    private var window: Color { lit ? Color(glowHex: 0xFFD86B) : Color(glowHex: 0xCFE6FF) }

    var body: some View {
        switch place {
        case .home:
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color(glowHex: 0xC9573F)).frame(width: 10, height: 16).offset(x: 64, y: 14)
                Triangle().fill(Color(glowHex: 0xE86F5C))
                    .overlay(Triangle().stroke(Color(glowHex: 0xC9573F), style: StrokeStyle(lineWidth: 3, lineJoin: .round)))
                    .frame(width: 80, height: 32).offset(x: 8, y: 8)
                RoundedRectangle(cornerRadius: 4).fill(Color(glowHex: 0xFFF4E6)).frame(width: 60, height: 44).offset(x: 18, y: 38)
                if lit { Circle().fill(Color(glowHex: 0xFFD86B).opacity(0.25)).frame(width: 32, height: 32).offset(x: 20, y: 41) }
                RoundedRectangle(cornerRadius: 2).fill(window).frame(width: 16, height: 14).offset(x: 28, y: 50)
                RoundedRectangle(cornerRadius: 2).fill(Color(glowHex: 0x8C5A3C)).frame(width: 14, height: 26).offset(x: 54, y: 56)
            }
            .frame(width: 96, height: 86, alignment: .topLeading)
        case .work:
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 4).fill(Color(glowHex: 0xE8EEF6)).frame(width: 62, height: 102).offset(x: 14, y: 6)
                ForEach(0..<12, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5).fill(window).frame(width: 11, height: 12)
                        .offset(x: 22 + CGFloat(i % 3) * 17, y: 16 + CGFloat(i / 3) * 20)
                }
                Rectangle().fill(Color(glowHex: 0x8693A6)).frame(width: 14, height: 18).offset(x: 38, y: 90)
            }
            .frame(width: 90, height: 110, alignment: .topLeading)
        case .gym:
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 5).fill(Color(glowHex: 0xFDE7D9)).frame(width: 88, height: 54).offset(x: 8, y: 24)
                RoundedRectangle(cornerRadius: 4).fill(Color(glowHex: 0xED7A9C)).frame(width: 88, height: 14).offset(x: 8, y: 16)
                Image(systemName: "dumbbell.fill").font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Color(glowHex: 0x4A2A3A)).offset(x: 34, y: 38)
            }
            .frame(width: 104, height: 80, alignment: .topLeading)
        case .out:
            ZStack(alignment: .topLeading) {
                Ellipse().fill(Color(glowHex: 0xE9D8B5)).frame(width: 100, height: 22).offset(x: 10, y: 66)
                Rectangle().fill(Color(glowHex: 0x7A5A3C)).frame(width: 6, height: 26).offset(x: 23, y: 50)
                Circle().fill(Color(glowHex: 0x6CBF7E)).frame(width: 40, height: 40).offset(x: 6, y: 16)
                Rectangle().fill(Color(glowHex: 0x7A5A3C)).frame(width: 6, height: 30).offset(x: 87, y: 48)
                Circle().fill(Color(glowHex: 0x58AE6E)).frame(width: 48, height: 48).offset(x: 66, y: 6)
            }
            .frame(width: 120, height: 84, alignment: .topLeading)
        }
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return p
    }
}

private struct GoalBubble: View {
    let condition: BuilderCondition
    let goal: Goal?
    @State private var filled = false

    var body: some View {
        let theme = goal?.glowTheme ?? .side
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(.white.opacity(0.5))
                if condition.goalMode == .after {
                    Circle()
                        .trim(from: 0, to: filled ? 0.72 : 0)
                        .stroke(theme.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(1.5)
                }
                Image(systemName: goal?.glowSymbol ?? theme.symbol).font(.system(size: 15, weight: .bold))
            }
            .frame(width: 36, height: 36)
            .overlay(alignment: .topTrailing) {
                if condition.goalMode == .during {
                    Circle().fill(Color(glowHex: 0xFF5A5A))
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                        .frame(width: 11, height: 11)
                        .phaseAnimator([1.0, 1.35]) { v, s in v.scaleEffect(s) } animation: { _ in .easeInOut(duration: 0.6) }
                        .offset(x: 2, y: -2)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(goal?.title ?? "Pick a goal").font(Glow.body(12.5, weight: .heavy)).lineLimit(1)
                Text(subtitle).font(Glow.body(10.5, weight: .bold)).opacity(0.75)
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.leading, 8).padding(.trailing, 12).padding(.vertical, 8)
        .background(theme.gradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Color(red: 60 / 255, green: 40 / 255, blue: 30 / 255).opacity(0.2), radius: 9, y: 8)
        .onAppear { withAnimation(.easeOut(duration: 1.2)) { filled = true } }
    }

    private var subtitle: String {
        if condition.goalMode == .during { return "now playing" }
        let when = condition.period == .week ? "this week" : "today"
        return condition.unit == .minutes ? "\(condition.amount) min \(when) ✓" : "\(condition.amount) done \(when) ✓"
    }
}

private struct CalendarCard: View {
    let condition: BuilderCondition
    var body: some View {
        let green = Color(glowHex: 0x2E8B57)
        VStack(spacing: 0) {
            Text("TODAY").font(Glow.label(9.5)).tracking(1).foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Color(glowHex: 0xED7A9C))
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 3).fill(Color(glowHex: 0xE7E7EC)).frame(height: 10)
                RoundedRectangle(cornerRadius: 4)
                    .fill(green.opacity(0.08))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(green, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])))
                    .overlay { if condition.calendarMode == .gap { Text("\(condition.gapMinutes)+ min").font(Glow.body(9, weight: .heavy)).foregroundStyle(green) } }
                    .frame(height: condition.calendarMode == .gap ? 22 : 10)
                RoundedRectangle(cornerRadius: 3).fill(condition.calendarMode == .afterMeeting ? Color(glowHex: 0xB9C1CF) : Color(glowHex: 0xE7E7EC)).frame(height: 10)
                if condition.calendarMode == .afterMeeting {
                    Text("meeting ends ↓").font(Glow.body(9, weight: .heavy)).foregroundStyle(green)
                }
            }
            .padding(6)
        }
        .frame(width: 92)
        .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: Color(red: 60 / 255, green: 40 / 255, blue: 30 / 255).opacity(0.18), radius: 9, y: 8)
    }
}

private struct MoodBubble: View {
    let mood: MomentMood
    var body: some View {
        let symbol = switch mood {
        case .low: "battery.25percent"
        case .ok: "face.smiling"
        case .high: "sparkles"
        }
        Image(systemName: symbol)
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(Color(glowHex: 0x1C1C1E))
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                Rectangle().fill(.white).frame(width: 12, height: 12).rotationEffect(.degrees(45)).offset(x: 10, y: 5)
            }
            .shadow(color: .black.opacity(0.14), radius: 7, y: 6)
    }
}

private struct BedProp: View {
    let paused: Bool
    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4).fill(Color(glowHex: 0xC8B7F0)).frame(width: 70, height: 16).offset(x: 4, y: 22)
            RoundedRectangle(cornerRadius: 4).fill(.white).frame(width: 20, height: 14).offset(x: 4, y: 12)
            Rectangle().fill(Color(glowHex: 0x7A6BA8)).frame(width: 5, height: 12).offset(x: 4, y: 36)
            Rectangle().fill(Color(glowHex: 0x7A6BA8)).frame(width: 5, height: 12).offset(x: 69, y: 36)
            Text("z z").font(Glow.body(14, weight: .heavy)).foregroundStyle(.white)
                .phaseAnimator(paused ? [0.0] : [0.0, 1.0]) { v, p in v.offset(y: -18 - 6 * p).opacity(0.5 + 0.5 * p) } animation: { _ in .easeInOut(duration: 1) }
                .offset(x: 50)
        }
        .frame(width: 78, height: 50, alignment: .topLeading)
    }
}

private struct SceneBadge: View {
    let text: String
    var symbol: String?
    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 11, weight: .bold)) }
            Text(text).font(Glow.body(12, weight: .heavy))
        }
        .foregroundStyle(Color(glowHex: 0x1C1C1E))
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(.white.opacity(0.85), in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 6, y: 4)
    }
}

/// A burst from the scene centre on save.
private struct Confetti: View {
    let trigger: Int
    @State private var go = false
    private let colors: [UInt32] = [0xFF9D8E, 0xED7A9C, 0xC580DD, 0xFFD36E, 0x8FDFD0]

    var body: some View {
        ZStack {
            ForEach(0..<18, id: \.self) { i in
                let a = Double(i) * 2.1
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(glowHex: colors[i % 5]))
                    .frame(width: 8, height: 8)
                    .rotationEffect(.degrees(go ? Double(i) * 90 : 0))
                    .offset(x: go ? cos(a) * (110 + Double(i % 3) * 30) : 0,
                            y: go ? sin(a * 1.7) * 120 - 40 : 0)
                    .opacity(go ? 0 : 1)
            }
        }
        .onAppear { withAnimation(.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.9)) { go = true } }
        .id(trigger)
    }
}
