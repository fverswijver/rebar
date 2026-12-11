import CoreGraphics
import Foundation
import Testing
@testable import RebarKit

/// Wide thumbnail picker above a 60 pt taskbar on a 1512 pt display:
/// 8 cards spanning almost the entire screen, bottom edge at y = 72.
private let widePicker = CGRect(x: 12, y: 72, width: 1488, height: 172)

@Test("Safe triangle allows diagonal moves toward the first or last thumbnail")
func diagonalHeading() {
    let origin = CGPoint(x: 756, y: 30)
    // Diagonal up-left toward the leftmost thumbnail, crossing neighboring icons.
    #expect(PickerAim.isHeading(from: origin, to: CGPoint(x: 700, y: 38), toward: widePicker))
    #expect(PickerAim.isHeading(from: origin, to: CGPoint(x: 500, y: 55), toward: widePicker))
    #expect(PickerAim.isHeading(from: origin, to: CGPoint(x: 120, y: 72), toward: widePicker))
    // Diagonal up-right toward the rightmost thumbnail.
    #expect(PickerAim.isHeading(from: origin, to: CGPoint(x: 820, y: 38), toward: widePicker))
    #expect(PickerAim.isHeading(from: origin, to: CGPoint(x: 1400, y: 72), toward: widePicker))
    // Straight up into the picker.
    #expect(PickerAim.isHeading(from: origin, to: CGPoint(x: 756, y: 55), toward: widePicker))
    // Fast jump straight into the picker from below.
    #expect(PickerAim.isHeading(from: origin, to: CGPoint(x: 400, y: 95), toward: widePicker))
}

@Test("Horizontal, downward, and outside-cone moves are not heading for the picker")
func nonHeadingMoves() {
    let origin = CGPoint(x: 756, y: 30)
    // Purely horizontal along the taskbar (left or right).
    #expect(!PickerAim.isHeading(from: origin, to: CGPoint(x: 700, y: 30), toward: widePicker))
    #expect(!PickerAim.isHeading(from: origin, to: CGPoint(x: 810, y: 30), toward: widePicker))
    // Downward away from the picker.
    #expect(!PickerAim.isHeading(from: origin, to: CGPoint(x: 700, y: 20), toward: widePicker))
    #expect(!PickerAim.isHeading(from: origin, to: CGPoint(x: 756, y: 10), toward: widePicker))
    // Stationary.
    #expect(!PickerAim.isHeading(from: origin, to: origin, toward: widePicker))
    // Above the picker's bottom edge, outside its sides.
    #expect(!PickerAim.isHeading(from: origin, to: CGPoint(x: 4, y: 80), toward: widePicker))
    #expect(!PickerAim.isHeading(from: origin, to: CGPoint(x: 1510, y: 80), toward: widePicker))
    // Leaving the picker downward (origin already inside or at the picker).
    #expect(!PickerAim.isHeading(from: CGPoint(x: 500, y: 100), to: CGPoint(x: 500, y: 60), toward: widePicker))
    #expect(!PickerAim.isHeading(from: CGPoint(x: 500, y: 72), to: CGPoint(x: 500, y: 80), toward: widePicker))
    // Narrow picker: sweeping too far sideways misses the triangle.
    let narrow = CGRect(x: 652, y: 72, width: 208, height: 172)
    #expect(!PickerAim.isHeading(from: origin, to: CGPoint(x: 600, y: 40), toward: narrow))
    #expect(PickerAim.isHeading(from: origin, to: CGPoint(x: 730, y: 50), toward: narrow))
    // Empty target never matches.
    #expect(!PickerAim.isHeading(from: origin, to: CGPoint(x: 756, y: 50), toward: .zero))
}

@Test("Safe triangle works on secondary displays at negative or offset coordinates")
func secondaryDisplayCoordinates() {
    let secondaryPicker = CGRect(x: -1400, y: -128, width: 1200, height: 172)
    let origin = CGPoint(x: -800, y: -170)
    #expect(PickerAim.isHeading(from: origin, to: CGPoint(x: -1050, y: -150), toward: secondaryPicker))
    #expect(!PickerAim.isHeading(from: origin, to: CGPoint(x: -860, y: -170), toward: secondaryPicker))
    #expect(!PickerAim.isHeading(from: origin, to: CGPoint(x: -860, y: -180), toward: secondaryPicker))
}

@Test("Trail smooths quantized horizontal steps during a shallow diagonal sweep")
func trailSmoothsShallowDiagonal() {
    var aim = PickerAim()
    aim.reset(at: CGPoint(x: 756, y: 30), time: 0.00)
    // Simulate a 120 Hz trackpad aiming at the leftmost thumbnail (~100, 120)
    // with dx-only quantized frames between +1 pt y steps.
    let steps: [(CGFloat, CGFloat, TimeInterval)] = [
        (750, 30, 0.01),
        (744, 31, 0.02),
        (738, 31, 0.03),
        (732, 32, 0.04),
        (726, 32, 0.05),
        (720, 33, 0.06),
        (714, 33, 0.07),
    ]
    for (x, y, t) in steps {
        aim.record(CGPoint(x: x, y: y), at: t)
    }
    // Even though the final step had dy = 0 (which fails a 1-frame check),
    // the trail origin is (756, 30) -> heading!
    #expect(!PickerAim.isHeading(from: CGPoint(x: 720, y: 33), to: CGPoint(x: 714, y: 33), toward: widePicker))
    #expect(aim.isHeading(toward: widePicker))
}

@Test("Resting on an app icon and then sweeping diagonally keeps the resting point as origin")
func restingThenDiagonalSweep() {
    var aim = PickerAim()
    aim.reset(at: CGPoint(x: 756, y: 30), time: 0.0)
    // Pointer stays completely still for 0.8 s, then suddenly sweeps diagonally.
    aim.record(CGPoint(x: 710, y: 38), at: 0.8)
    #expect(aim.isHeading(toward: widePicker))
}

@Test("Turning downward or dipping then climbing updates the trail cleanly")
func directionReversals() {
    var aim = PickerAim()
    aim.reset(at: CGPoint(x: 756, y: 25), time: 0.00)
    aim.record(CGPoint(x: 700, y: 34), at: 0.04)
    #expect(aim.isHeading(toward: widePicker))
    // User changes mind and moves downward inside the neighbor icon.
    aim.record(CGPoint(x: 695, y: 31), at: 0.07)
    #expect(!aim.isHeading(toward: widePicker))

    // User dips slightly on the icon, then sweeps diagonally up-left.
    aim.reset(at: CGPoint(x: 756, y: 35), time: 1.00)
    aim.record(CGPoint(x: 756, y: 28), at: 1.04)
    #expect(!aim.isHeading(toward: widePicker))
    aim.record(CGPoint(x: 715, y: 34), at: 1.08)
    #expect(aim.isHeading(toward: widePicker))
}

@Test("Progress tracking only reports progress when climbing closer to the picker")
func tracksUpwardProgress() {
    var aim = PickerAim()
    aim.reset(at: CGPoint(x: 756, y: 30), time: 0.00)
    aim.record(CGPoint(x: 720, y: 35), at: 0.04)
    let first = aim.trackProgress(toward: widePicker)
    #expect(first.heading && first.progressed)

    // Tiny sub-threshold jitter sideways does not count as new progress.
    aim.record(CGPoint(x: 718, y: 35.5), at: 0.06)
    let tremor = aim.trackProgress(toward: widePicker)
    #expect(tremor.heading && !tremor.progressed)

    // Climbing another 3 pt toward the picker counts as progress.
    aim.record(CGPoint(x: 680, y: 38), at: 0.09)
    let climb = aim.trackProgress(toward: widePicker)
    #expect(climb.heading && climb.progressed)

    // Moving horizontally long enough that the trail becomes horizontal exits heading.
    aim.record(CGPoint(x: 650, y: 38), at: 0.30)
    aim.record(CGPoint(x: 620, y: 38), at: 0.50)
    let flat = aim.trackProgress(toward: widePicker)
    #expect(!flat.heading && !flat.progressed)
}
