import CoreGraphics
import Foundation
import Testing
@testable import RebarKit

@Test("Transparency effects start on, with Acrylic, also when nothing was saved")
func transparencyDefaults() {
    #expect(Transparency.standard == Transparency(isOn: true, kind: .acrylic))
    #expect(Transparency(saved: nil, kind: nil) == .standard)
    #expect(Transparency(saved: false, kind: nil) == Transparency(isOn: false, kind: .acrylic))
    #expect(Transparency(saved: true, kind: "acrylic").kind == .acrylic)
}

@Test("A type this build does not know falls back to Acrylic")
func unknownTransparencyKind() {
    #expect(Transparency(saved: true, kind: "frosted").kind == .acrylic)
}

@Test("Off, or the Mac's Reduce transparency, makes every surface solid")
func transparencyLook() {
    let on = Transparency(isOn: true, kind: .acrylic)
    #expect(on.look(reduceTransparency: false) == .effect(.acrylic))
    #expect(on.look(reduceTransparency: true) == .solid)
    let off = Transparency(isOn: false, kind: .acrylic)
    #expect(off.look(reduceTransparency: false) == .solid)
    #expect(off.look(reduceTransparency: true) == .solid)
}

@Test("Every type is saved under its own name")
func transparencyKindsRoundTrip() {
    for kind in TransparencyKind.allCases {
        #expect(Transparency(saved: true, kind: kind.rawValue).kind == kind)
    }
}

@Test("Mica is a second type, listed after Acrylic")
func micaIsListed() {
    #expect(TransparencyKind.allCases == [.acrylic, .mica])
    #expect(Transparency(saved: true, kind: "mica").look(reduceTransparency: false) == .effect(.mica))
    #expect(Transparency(saved: true, kind: "mica").look(reduceTransparency: true) == .solid)
}

@Test("The wallpaper is placed on the display as System Settings shows it")
func wallpaperFrames() {
    let display = CGSize(width: 1440, height: 900)
    // A square picture.
    let square = CGSize(width: 1000, height: 1000)
    #expect(WallpaperLayout.frame(picture: square, display: display, placement: .fill)
            == CGRect(x: 0, y: -270, width: 1440, height: 1440))
    #expect(WallpaperLayout.frame(picture: square, display: display, placement: .fit)
            == CGRect(x: 270, y: 0, width: 900, height: 900))
    #expect(WallpaperLayout.frame(picture: square, display: display, placement: .stretch)
            == CGRect(x: 0, y: 0, width: 1440, height: 900))
    #expect(WallpaperLayout.frame(picture: CGSize(width: 400, height: 200), display: display, placement: .center)
            == CGRect(x: 520, y: 350, width: 400, height: 200))
    // A picture of nothing covers the display with its color.
    #expect(WallpaperLayout.frame(picture: .zero, display: display, placement: .fill)
            == CGRect(x: 0, y: 0, width: 1440, height: 900))
}

@Test("macOS's scaling and clipping say which placement it is")
func wallpaperPlacement() {
    let display = CGSize(width: 1440, height: 900)
    let big = CGSize(width: 3000, height: 2000), small = CGSize(width: 400, height: 300)
    #expect(WallpaperPlacement(scaling: .proportionallyUpOrDown, allowsClipping: true, picture: big, display: display) == .fill)
    #expect(WallpaperPlacement(scaling: .proportionallyUpOrDown, allowsClipping: false, picture: big, display: display) == .fit)
    #expect(WallpaperPlacement(scaling: .axesIndependently, allowsClipping: true, picture: big, display: display) == .stretch)
    #expect(WallpaperPlacement(scaling: .none, allowsClipping: true, picture: big, display: display) == .center)
    #expect(WallpaperPlacement(scaling: .proportionallyDown, allowsClipping: true, picture: big, display: display) == .fit)
    #expect(WallpaperPlacement(scaling: .proportionallyDown, allowsClipping: true, picture: small, display: display) == .center)
}

@Test("A surface shows the part of its display's wallpaper behind it")
func wallpaperPart() {
    let main = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let taskbar = CGRect(x: 0, y: 0, width: 1440, height: 60)
    #expect(WallpaperLayout.part(of: taskbar, on: main) == CGRect(x: 0, y: 0, width: 1, height: 60.0 / 900))
    // A menu above the taskbar's middle shows the strip above the taskbar's.
    let menu = CGRect(x: 620, y: 72, width: 200, height: 180)
    let part = WallpaperLayout.part(of: menu, on: main)
    #expect(part.minY == 72.0 / 900 && part.minX == 620.0 / 1440 && part.width == 200.0 / 1440)
    // On a second display to the right, positions count from that display.
    let second = CGRect(x: 1440, y: 0, width: 1440, height: 900)
    #expect(WallpaperLayout.part(of: CGRect(x: 1440, y: 0, width: 720, height: 60), on: second)
            == CGRect(x: 0, y: 0, width: 0.5, height: 60.0 / 900))
}

@Test("Strength starts at 50%, each type's own look, and is kept per type")
func strengthPerType() {
    var transparency = Transparency.standard
    #expect(transparency.strength == 0.5)
    transparency.strength = 0.8
    transparency.kind = .mica
    #expect(transparency.strength == 0.5)
    transparency.strength = 0.2
    transparency.kind = .acrylic
    #expect(transparency.strength == 0.8)
    // Saved and read back by type name; values outside 0...1 are kept inside.
    let saved = Transparency(saved: true, kind: "mica", strengths: transparency.savedStrengths.merging(["frosted": 0.3]) { a, _ in a })
    #expect(saved.strengths == [.acrylic: 0.8, .mica: 0.2])
    #expect(Transparency(saved: true, kind: "acrylic", strengths: ["acrylic": 4]).strength == 1)
}

@Test("At 50% Acrylic is Rebar's look before Strength: an 82% tint")
func acrylicStandard() {
    #expect(TransparencyKind.acrylic.tint(dark: true).opacity(strength: 0.5) == 0.82)
    #expect(TransparencyKind.acrylic.tint(dark: false).opacity(strength: 0.5) == 0.82)
    #expect(TransparencyKind.acrylic.tint(dark: true).gray == 0.11)
    #expect(TransparencyKind.acrylic.tint(dark: false).gray == 0.95)
}

@Test("More strength means a thinner tint; 0% is almost solid")
func strengthLowersTint() {
    for kind in TransparencyKind.allCases {
        for dark in [false, true] {
            let tint = kind.tint(dark: dark)
            let steps = stride(from: 0.0, through: 1.0, by: 0.05).map(tint.opacity(strength:))
            #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 > $1 }, "\(kind) dark \(dark)")
            #expect(tint.opacity(strength: 0) == SurfaceTint.most && SurfaceTint.most >= 0.95)
            #expect(tint.opacity(strength: 1) == tint.least)
        }
    }
}

@Test("At 50%, text keeps a 4.5:1 contrast over a white or black background")
func strengthKeepsContrast() {
    // Text is .primary: black (light) or white (dark) at 85%, as macOS's label color.
    func luminance(_ gray: Double) -> Double { gray <= 0.04045 ? gray / 12.92 : pow((gray + 0.055) / 1.055, 2.4) }
    for kind in TransparencyKind.allCases {
        for dark in [false, true] {
            let tint = kind.tint(dark: dark), opacity = tint.opacity(strength: 0.5)
            // The worst background: white behind a dark tint, black behind a light one.
            let surface = tint.gray * opacity + (dark ? 1 : 0) * (1 - opacity)
            let text = (dark ? 1 : 0) * 0.85 + surface * 0.15
            let (a, b) = (luminance(text), luminance(surface))
            let contrast = (max(a, b) + 0.05) / (min(a, b) + 0.05)
            #expect(contrast >= 4.5, "\(kind) dark \(dark): \(contrast)")
        }
    }
}

@Test("At 100% what is behind shows through nearly as it is")
func strengthSeeThrough() {
    for kind in TransparencyKind.allCases {
        for dark in [false, true] {
            #expect(kind.tint(dark: dark).opacity(strength: 1) <= 0.15, "\(kind) dark \(dark)")
        }
    }
    // Acrylic: the system blur keeps its own fill up to 50%, and has none left at 100%.
    #expect(TransparencyKind.systemFill(strength: 0) == 1)
    #expect(TransparencyKind.systemFill(strength: 0.5) == 1)
    #expect(TransparencyKind.systemFill(strength: 0.75) == 0.5)
    #expect(TransparencyKind.systemFill(strength: 1) == 0)
}

@Test("Only displays whose wallpaper changed, and new ones, are made again")
func wallpaperChanges() {
    let before: [UInt32: String] = [1: "a", 2: "b", 3: "c"]
    #expect(WallpaperWatch.changed(from: before, to: before).isEmpty)
    #expect(WallpaperWatch.changed(from: before, to: [1: "a", 2: "B", 3: "c"]) == [2])
    #expect(WallpaperWatch.changed(from: before, to: [1: "a", 2: "b", 3: "c", 4: "d"]) == [4])
    #expect(WallpaperWatch.changed(from: before, to: [1: "a"]).isEmpty)
    #expect(WallpaperWatch.checkEvery <= 1 && WallpaperWatch.refreshEvery <= 60)
}

@Test("A wallpaper capture leaves out every window above the desktop level")
func wallpaperCaptureLeavesOutWindows() {
    // Levels as macOS reports them: the wallpaper sits below the desktop level.
    let desktop = -2_147_483_623
    #expect(!WallpaperWatch.leavesOut(layer: -2_147_483_624, desktopLevel: desktop)) // the wallpaper
    #expect(WallpaperWatch.leavesOut(layer: -2_147_483_603, desktopLevel: desktop))  // desktop icons
    #expect(WallpaperWatch.leavesOut(layer: 0, desktopLevel: desktop))               // app windows
    #expect(WallpaperWatch.leavesOut(layer: 24, desktopLevel: desktop))              // the menu bar
}
