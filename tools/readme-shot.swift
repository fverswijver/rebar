// Makes docs/readme-header.png: Start open above the taskbar, light at the
// left and dark at the right, split by a diagonal line.
// Usage: APP_SNAPSHOT_PAGES=start-default,bar-start-open tools/snap.sh
//        swift tools/readme-shot.swift [shots folder] [output.png]
import AppKit

let shots = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/WinBar-shots"
let output = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "docs/readme-header.png"

func load(_ name: String) -> CGImage {
    guard let image = NSImage(contentsOfFile: "\(shots)/\(name).png")?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        print("missing \(shots)/\(name).png: run tools/snap.sh first")
        exit(1)
    }
    return image
}

let width = 1600
let margin = 24
let gap = 12

/// One look of the whole scene: a wallpaper, the taskbar across the bottom, Start above it.
func scene(_ look: String, top: CGColor, bottom: CGColor) -> CGImage {
    let start = load("start-default-\(look)")
    let bar = load("bar-start-open-\(look)")
    let height = margin + start.height + gap + bar.height
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let gradient = CGGradient(colorsSpace: nil, colors: [top, bottom] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height), end: CGPoint(x: width, y: 0), options: [])
    // The snapshot's taskbar is narrower than this scene: its plain ends are repeated to the edges.
    let barX = (width - bar.width) / 2
    if let end = bar.cropping(to: CGRect(x: 8, y: 0, width: 1, height: bar.height)) {
        context.draw(end, in: CGRect(x: 0, y: 0, width: barX, height: bar.height))
        context.draw(end, in: CGRect(x: barX + bar.width, y: 0, width: width - barX - bar.width, height: bar.height))
    }
    context.draw(bar, in: CGRect(x: barX, y: 0, width: bar.width, height: bar.height))
    context.draw(start, in: CGRect(x: (width - start.width) / 2, y: bar.height + gap, width: start.width, height: start.height))
    return context.makeImage()!
}

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CGColor {
    CGColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: 1)
}

let light = scene("light", top: color(196, 224, 250), bottom: color(84, 148, 230))
let dark = scene("dark", top: color(22, 44, 92), bottom: color(6, 14, 34))
let height = light.height
let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let full = CGRect(x: 0, y: 0, width: width, height: height)
context.draw(light, in: full)
// The diagonal: from right of the middle at the top to left of the middle at the bottom.
let topX = CGFloat(width) * 0.58
let bottomX = CGFloat(width) * 0.42
context.saveGState()
context.beginPath()
context.addLines(between: [CGPoint(x: topX, y: CGFloat(height)), CGPoint(x: CGFloat(width), y: CGFloat(height)),
                           CGPoint(x: CGFloat(width), y: 0), CGPoint(x: bottomX, y: 0)])
context.closePath()
context.clip()
context.draw(dark, in: full)
context.restoreGState()
context.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
context.setLineWidth(3)
context.strokeLineSegments(between: [CGPoint(x: topX, y: CGFloat(height) + 2), CGPoint(x: bottomX, y: -2)])

let rep = NSBitmapImageRep(cgImage: context.makeImage()!)
guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: output))
print("wrote \(output) \(width)x\(height)")
