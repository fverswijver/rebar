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
