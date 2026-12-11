// make_launch_screen.swift — Generates the DrumPad launch screen image: the
// app icon's 4×4 grid of rounded pads on the same dark background, centered
// on a 4:3 iPad-landscape canvas so the launch art matches the home-screen
// icon and the dark UI that follows it (no white flash at launch).
//
// Modeled on Tools/make_app_icon.swift: the palette formula is mirrored here
// (a plain `swift` script cannot import the DrumPadCore package module):
// hue = Double(i)/16 (KitSound.allCases reading order), saturation 0.75,
// brightness 0.9. Update both if KitPalette changes, then re-run this script
// and commit the PNG.
//
// Usage: swift Tools/make_launch_screen.swift (from any working directory)
// Writes DrumPad/Assets.xcassets/LaunchScreen.imageset/LaunchScreen.png plus
// its Contents.json. Generation is deterministic: the same run twice produces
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

// MARK: - Canvas geometry

// 4:3 iPad landscape, matching the app's landscape-only orientations.
let canvasWidth = 2048
let canvasHeight = 1536

// The icon's grid geometry, scaled to the launch canvas: the grid is a
// centered square whose side keeps the icon's proportions (margin 72,
// gutter 28, corner 0.22×pad on a 1024 master), so the launch art reads as
// the same artwork as the home-screen icon.
let gridSide: CGFloat = 1180
let gridOrigin = CGPoint(
    x: (CGFloat(canvasWidth) - gridSide) / 2,
    y: (CGFloat(canvasHeight) - gridSide) / 2)

let iconMaster: CGFloat = 1024
let margin = gridSide * 72 / iconMaster
let gutter = gridSide * 28 / iconMaster
let gridLength = gridSide - 2 * margin
let padLength = (gridLength - 3 * gutter) / 4
let corner = padLength * 0.22

let background = CGColor(colorSpace: srgb, components: [0.09, 0.09, 0.11, 1])!

let ctx = CGContext(
    data: nil, width: canvasWidth, height: canvasHeight, bitsPerComponent: 8,
    bytesPerRow: 0, space: srgb,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.setFillColor(background)
ctx.fill(CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))

for i in 0..<padCount {
    let row = CGFloat(i / 4)
    let col = CGFloat(i % 4)
    let x = gridOrigin.x + margin + col * (padLength + gutter)
    // CoreGraphics y grows upward; rows read top-to-bottom like the app grid.
    let y = gridOrigin.y + gridSide - margin - padLength - row * (padLength + gutter)
    let rect = CGRect(x: x, y: y, width: padLength, height: padLength)
    let path = CGPath(
        roundedRect: rect,
        cornerWidth: corner, cornerHeight: corner, transform: nil)
    ctx.setFillColor(padColor(i))
    ctx.addPath(path)
    ctx.fillPath()
}

// MARK: - Output (LaunchScreen.imageset)

// Output anchors to this file's location, not the working directory, so the
// script works from any cwd (a relative path would silently create a stray
// DrumPad/Assets tree wherever the script happened to run from).
let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent() // Tools
    .deletingLastPathComponent() // repo root
let outDir = repoRoot
    .appendingPathComponent("DrumPad/Assets.xcassets/LaunchScreen.imageset")
try FileManager.default.createDirectory(
    at: outDir, withIntermediateDirectories: true)

let image = ctx.makeImage()!
let url = outDir.appendingPathComponent("LaunchScreen.png")
let dest = CGImageDestinationCreateWithURL(
    url as CFURL, UTType.png.identifier as CFString, 1, nil)!
// No metadata: keep output byte-identical across runs.
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else {
    fatalError("Failed writing LaunchScreen.png")
}

let json = """
{
  "images" : [
    {
      "filename" : "LaunchScreen.png",
      "idiom" : "universal",
      "platform" : "ios",
      "scale" : "1x"
    }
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

print("Wrote LaunchScreen.png + Contents.json to \(outDir)")
