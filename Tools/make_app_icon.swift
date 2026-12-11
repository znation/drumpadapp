// make_app_icon.swift — Generates the DrumPad app icon: a 4×4 grid of rounded
// pads on a dark background, each filled with the per-sound color from
// KitPalette (Sources/DrumPadCore/KitPalette.swift is the source of truth).
//
// A plain `swift` script cannot import the DrumPadCore package module, so the
// palette formula is mirrored here: hue = Double(i)/16 (KitSound.allCases
// reading order), saturation 0.75, brightness 0.9. Update both if KitPalette
// changes, then re-run this script and commit the PNGs.
//
// Usage: swift Tools/make_app_icon.swift (from any working directory)
// Writes every PNG under DrumPad/Assets.xcassets/AppIcon.appiconset/ plus its
// Contents.json. Generation is deterministic: the same run twice produces
// pixel-identical files.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Palette (mirror of KitPalette)

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

let padCount = 16 // KitSound.allCases.count
let saturation = 0.75 // KitPalette.saturation
let brightness = 0.9 // KitPalette.brightness

/// HSV → RGB, sRGB, matching the colors the app grid renders.
func padColor(_ index: Int) -> CGColor {
    let h = Double(index) / Double(padCount)
    let i = Int(floor(h * 6)) % 6
    let f = h * 6 - floor(h * 6)
    let v = CGFloat(brightness)
    let p = v * CGFloat(1 - saturation)
    let q = v * CGFloat(1 - f * saturation)
    let t = v * CGFloat(1 - (1 - f) * saturation)
    let r: CGFloat, g: CGFloat, b: CGFloat
    switch i {
    case 0: (r, g, b) = (v, t, p)
    case 1: (r, g, b) = (q, v, p)
    case 2: (r, g, b) = (p, v, t)
    case 3: (r, g, b) = (p, q, v)
    case 4: (r, g, b) = (t, p, v)
    default: (r, g, b) = (v, p, q)
    }
    return CGColor(colorSpace: srgb, components: [r, g, b, 1])!
}

// MARK: - Master rendering

let masterSize = 1024
let background = CGColor(colorSpace: srgb, components: [0.09, 0.09, 0.11, 1])!

func makeContext(size: Int, alpha: Bool = true) -> CGContext {
    let info: CGImageAlphaInfo = alpha
        ? .premultipliedLast
        : .noneSkipLast // app icons must not carry an alpha channel
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8,
        bytesPerRow: 0, space: srgb,
        bitmapInfo: info.rawValue)!
    ctx.setFillColor(background)
    ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
    return ctx
}

func drawMaster(into ctx: CGContext) {
    let margin: CGFloat = 72
    let gutter: CGFloat = 28
    let gridLength = CGFloat(masterSize) - 2 * margin
    let padLength = (gridLength - 3 * gutter) / 4
    let corner = padLength * 0.22
    for i in 0..<padCount {
        let row = CGFloat(i / 4)
        let col = CGFloat(i % 4)
        let x = margin + col * (padLength + gutter)
        // CoreGraphics y grows upward; rows read top-to-bottom like the app grid.
        let y = CGFloat(masterSize) - margin - padLength - row * (padLength + gutter)
        let rect = CGRect(x: x, y: y, width: padLength, height: padLength)
        let path = CGPath(
            roundedRect: rect,
            cornerWidth: corner, cornerHeight: corner, transform: nil)
        ctx.setFillColor(padColor(i))
        ctx.addPath(path)
        ctx.fillPath()
    }
}

let masterCtx = makeContext(size: masterSize)
drawMaster(into: masterCtx)
let masterImage = masterCtx.makeImage()!

// MARK: - Output sizes (AppIcon.appiconset)

// Output anchors to this file's location, not the working directory, so the
// script works from any cwd (a relative path would silently create a stray
// DrumPad/Assets tree wherever the script happened to run from).
let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent() // Tools
    .deletingLastPathComponent() // repo root
let outDir = repoRoot
    .appendingPathComponent("DrumPad/Assets.xcassets/AppIcon.appiconset")

// (pixel size, Contents.json filename, idiom, scale-string, "Nnp" size)
struct IconEntry {
    let pixels: Int
    let filename: String
    let sizeString: String
}

let entries: [IconEntry] = [
    IconEntry(pixels: 40, filename: "Icon-40.png", sizeString: "20x20"),
    IconEntry(pixels: 60, filename: "Icon-60.png", sizeString: "20x20"),
    IconEntry(pixels: 58, filename: "Icon-58.png", sizeString: "29x29"),
    IconEntry(pixels: 87, filename: "Icon-87.png", sizeString: "29x29"),
    IconEntry(pixels: 80, filename: "Icon-80.png", sizeString: "40x40"),
    IconEntry(pixels: 120, filename: "Icon-120.png", sizeString: "40x40"),
    IconEntry(pixels: 152, filename: "Icon-152.png", sizeString: "76x76"),
    IconEntry(pixels: 167, filename: "Icon-167.png", sizeString: "83.5x83.5"),
    IconEntry(pixels: 1024, filename: "Icon-1024.png", sizeString: "1024x1024"),
]

func scaleString(_ pixels: Int, _ sizeString: String) -> String {
    let points = Double(sizeString.split(separator: "x").first!)!
    let scale = Double(pixels) / points
    let text = scale == Double(Int(scale)) ? "\(Int(scale))" : "\(scale)"
    return text + "x"
}

try FileManager.default.createDirectory(
    at: outDir, withIntermediateDirectories: true)

for entry in entries {
    let ctx = makeContext(size: entry.pixels, alpha: false)
    ctx.interpolationQuality = .high
    ctx.draw(masterImage, in: CGRect(x: 0, y: 0, width: entry.pixels, height: entry.pixels))
    let image = ctx.makeImage()!
    let url = outDir.appendingPathComponent(entry.filename)
    let dest = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    // No metadata: keep output byte-identical across runs.
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed writing \(entry.filename)")
    }
}

// MARK: - Contents.json

var json = """
{
  "images" : [
"""
var lines: [String] = []
for entry in entries {
    // Xcode's modern universal appiconset: the App Store size carries no
    // scale key; the rest declare size + scale explicitly.
    let scaleLine = entry.pixels == 1024
        ? ""
        : "      \"scale\" : \"\(scaleString(entry.pixels, entry.sizeString))\",\n"
    lines.append("""
    {
      \"filename\" : "\(entry.filename)",
      \"idiom\" : "universal",
      \"platform\" : "ios",
\(scaleLine)      "size" : "\(entry.sizeString)"
    }
""")
}
json += "\n" + lines.joined(separator: ",\n")
json += """

  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

"""
try json.write(
    to: outDir.appendingPathComponent("Contents.json"),
    atomically: true, encoding: .utf8)

print("Wrote \(entries.count) PNGs + Contents.json to \(outDir)")
