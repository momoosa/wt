//
//  SnapshotAssert.swift
//  MomentumTests
//
//  Minimal snapshot testing with SwiftUI's ImageRenderer, no package needed.
//  Each view renders at a fixed width in light and dark; the PNGs live in
//  __Snapshots__/<file>/ next to the test. A missing reference is recorded (the test
//  notes it and passes); a changed image fails and attaches the new render. To
//  re-record everything, delete the folder and run the tests once.
//

import SwiftUI
import Testing
import UIKit
import CoreGraphics

@MainActor
func assertSnapshot<V: View>(
    _ view: V,
    named name: String,
    width: CGFloat = 390,
    height: CGFloat? = nil,
    schemes: [ColorScheme] = [.light, .dark],
    tolerance: Double = 0.005,
    /// Text size to draw at. Larger sizes get their own references ("-ax3").
    dynamicType: DynamicTypeSize = .large,
    filePath: String = #filePath,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let file = URL(filePath: filePath)
    let folder = file.deletingLastPathComponent()
        .appending(path: "__Snapshots__")
        .appending(path: file.deletingPathExtension().lastPathComponent)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

    for scheme in schemes {
        let size = dynamicType == .large ? "" : "-\(sizeName(dynamicType))"
        let label = "\(name)\(size)-\(scheme == .dark ? "dark" : "light")"
        guard let image = render(view, width: width, height: height, scheme: scheme, dynamicType: dynamicType),
              let png = image.pngData() else {
            Issue.record("Couldn't render \(label)", sourceLocation: sourceLocation)
            continue
        }
        let reference = folder.appending(path: "\(label).png")
        guard let saved = try? Data(contentsOf: reference), let savedImage = UIImage(data: saved) else {
            try? png.write(to: reference)
            print("📸 Recorded snapshot \(label)")
            continue
        }
        let diff = difference(image, savedImage)
        if diff > tolerance {
            Attachment.record(png, named: "\(label)-actual.png")
            Attachment.record(saved, named: "\(label)-expected.png")
            Issue.record("Snapshot \(label) differs by \(String(format: "%.2f", diff * 100))% (allowed \(tolerance * 100)%)",
                         sourceLocation: sourceLocation)
        }
    }
}

@MainActor
private func sizeName(_ size: DynamicTypeSize) -> String {
    switch size {
    case .xSmall: "xs"
    case .small: "s"
    case .medium: "m"
    case .large: "l"
    case .xLarge: "xl"
    case .xxLarge: "xxl"
    case .xxxLarge: "xxxl"
    case .accessibility1: "ax1"
    case .accessibility2: "ax2"
    case .accessibility3: "ax3"
    case .accessibility4: "ax4"
    case .accessibility5: "ax5"
    @unknown default: "other"
    }
}

@MainActor
private func render<V: View>(_ view: V, width: CGFloat, height: CGFloat?, scheme: ColorScheme,
                             dynamicType: DynamicTypeSize) -> UIImage? {
    let content = view
        .frame(width: width, height: height)
        .fixedSize(horizontal: false, vertical: height == nil)
        .padding(16)
        .background(scheme == .dark ? Color.black : Color(white: 0.96))
        .environment(\.colorScheme, scheme)
        .environment(\.locale, Locale(identifier: "en_GB"))
        .environment(\.timeZone, TimeZone(identifier: "Europe/London")!)
        .environment(\.dynamicTypeSize, dynamicType)
        .transaction { $0.disablesAnimations = true }
    let renderer = ImageRenderer(content: content)
    renderer.scale = 2
    return renderer.uiImage
}

/// Share of pixels that differ noticeably (or 1 when the sizes differ).
private func difference(_ a: UIImage, _ b: UIImage) -> Double {
    guard let ca = a.cgImage, let cb = b.cgImage, ca.width == cb.width, ca.height == cb.height else { return 1 }
    guard let pa = pixels(ca), let pb = pixels(cb) else { return 1 }
    var changed = 0
    for i in stride(from: 0, to: pa.count, by: 4) {
        let d = max(abs(Int(pa[i]) - Int(pb[i])), abs(Int(pa[i + 1]) - Int(pb[i + 1])),
                    abs(Int(pa[i + 2]) - Int(pb[i + 2])), abs(Int(pa[i + 3]) - Int(pb[i + 3])))
        if d > 24 { changed += 1 }
    }
    return Double(changed) / Double(pa.count / 4)
}

private func pixels(_ image: CGImage) -> [UInt8]? {
    let w = image.width, h = image.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let ok = data.withUnsafeMutableBytes { buffer -> Bool in
        guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    return ok ? data : nil
}
