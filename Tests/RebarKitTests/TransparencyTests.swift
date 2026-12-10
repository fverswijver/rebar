import CoreGraphics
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
