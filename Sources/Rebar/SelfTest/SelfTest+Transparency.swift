import AppKit
import RebarKit

extension SelfTest {
    /// Transparency effects (S-086): on with Acrylic by default, off makes
    /// every surface solid at once. Left off for the --after-restart run.
    static func testTransparency(_ rig: Rig) async {
        let taskbar = rig.taskbar, menus = rig.menus
        let settings = TaskbarSettings.shared
        let panel = taskbar.mainPanel
        // With the Mac's Reduce transparency on, every surface is solid whatever the switch says.
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        if reduced { print("NOTE Reduce transparency is on in System Settings: every surface stays solid") }
        check("Transparency effects start on, with Acrylic", settings.transparency == .standard,
              "\(settings.transparency)")
        check("with Acrylic the taskbar blurs what is behind it", hasBlur(panel) != reduced)
        let bar = panel?.frame ?? .zero
        menus.open(.taskbar(SeedData.mainDisplay), centeredOn: bar.midX, above: bar)
        try? await Task.sleep(for: .seconds(0.3))
        check("with Acrylic a menu blurs what is behind it", hasBlur(menus.panel) != reduced)
        settings.transparency.isOn = false
        try? await Task.sleep(for: .seconds(0.3))
        check("turned off, the taskbar and an open menu turn solid at once", !hasBlur(panel) && !hasBlur(menus.panel))
        check("turned off, the type is kept for turning it on again", settings.transparency.kind == .acrylic)
        check("the switch is saved", settings.defaults.object(forKey: "look.transparency") as? Bool == false
              && settings.defaults.string(forKey: "look.transparencyKind") == "acrylic")

        // S-087 Mica: the wallpaper, never the windows behind.
        settings.transparency = Transparency(isOn: true, kind: .mica)
        for _ in 0..<20 where wallpaperPart(panel) == nil { try? await Task.sleep(for: .seconds(0.1)) }
        let made = Wallpapers.shared.made
        check("with Mica the taskbar shows its display's wallpaper, and nothing behind it",
              (wallpaperPart(panel) != nil && !hasBlur(panel)) != reduced)
        // With Reduce transparency on (as on GitHub's runners) Mica is solid and needs no wallpaper.
        check("the wallpaper is blurred off the main thread", reduced || (made >= 1 && !Wallpapers.shared.madeOnMain), "\(made)")
        if !reduced, let screen = panel?.screen {
            menus.open(.taskbar(SeedData.mainDisplay), centeredOn: bar.midX - 200, above: bar)
            try? await Task.sleep(for: .seconds(0.3))
            let expected = WallpaperLayout.part(of: menus.panel.frame, on: screen.frame)
            let shown = wallpaperPart(menus.panel)
            check("a menu shows the part of the wallpaper behind it", shown.map { close($0, expected) } == true,
                  "\(String(describing: shown)) vs \(expected)")
            menus.close()
            menus.open(.taskbar(SeedData.mainDisplay), centeredOn: bar.midX + 200, above: bar)
            try? await Task.sleep(for: .seconds(0.3))
            check("opened elsewhere, it follows, and no wallpaper is made again",
                  wallpaperPart(menus.panel).map { close($0, WallpaperLayout.part(of: menus.panel.frame, on: screen.frame)) } == true
                  && Wallpapers.shared.made == made, "\(Wallpapers.shared.made)")
        }
        check("Mica is saved", settings.defaults.string(forKey: "look.transparencyKind") == "mica")
        if !reduced { await testWallpaperChanges(panel: panel) }

        // S-088 Strength, per type.
        check("Strength starts at 50% for each type", settings.transparency.strength == 0.5
              && settings.transparency.strengths.isEmpty)
        settings.transparency.strength = 0.9
        settings.transparency.kind = .acrylic
        check("Acrylic keeps its own Strength when Mica's changes", settings.transparency.strength == 0.5)
        settings.transparency.strength = 0.25
        settings.transparency.kind = .mica
        check("switching back to Mica brings back its Strength", settings.transparency.strength == 0.9)
        check("both Strengths are saved", settings.defaults.dictionary(forKey: "look.strengths") as? [String: Double]
              == ["mica": 0.9, "acrylic": 0.25], "\(settings.defaults.dictionary(forKey: "look.strengths") ?? [:])")
        // Acrylic at 100%: the system blur's own fill fades out, so what is behind shows through, blurred.
        settings.transparency.kind = .acrylic
        settings.transparency.strength = 1
        try? await Task.sleep(for: .seconds(0.3))
        if !reduced {
            check("Acrylic at 100% keeps the blur and drops the material's own fill",
                  blur(panel)?.shownFill == 0 && hasBlur(panel), "\(String(describing: blur(panel)?.shownFill))")
            settings.transparency.strength = 0.5
            try? await Task.sleep(for: .seconds(0.3))
            check("Acrylic at 50% keeps the material as macOS draws it", blur(panel)?.shownFill == 1)
        }
        settings.transparency.strength = 0.25
        settings.transparency.kind = .mica
        check("Strength changes only the tint, and a stronger one is thinner",
              Win11.surfaceTint(.mica, .dark, strength: 0.9) != Win11.surfaceTint(.mica, .dark, strength: 0.5)
              && TransparencyKind.mica.tint(dark: true).opacity(strength: 0.9) < TransparencyKind.mica.tint(dark: true).opacity(strength: 0.5))
        settings.transparency.isOn = false
        menus.close()
        // Nothing is read or captured while Mica is not in use.
        let before = Wallpapers.shared.made
        Wallpapers.shared.makeAll()
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: NSWorkspace.shared)
        try? await Task.sleep(for: .seconds(WallpaperWatch.afterSpaceSwitch + 0.6))
        check("with Mica not in use, no wallpaper is made again", Wallpapers.shared.made == before, "\(Wallpapers.shared.made - before)")
    }

    /// S-089: a new wallpaper, or a Space switch, reaches Mica without a restart.
    private static func testWallpaperChanges(panel: NSWindow?) async {
        let wallpapers = Wallpapers.shared
        let screens = NSScreen.screens.compactMap { screen in screen.displayID.map { ($0, screen) } }
        for (_, screen) in screens { _ = wallpapers.picture(for: screen) }
        for _ in 0..<20 where screens.contains(where: { wallpapers.pictures[$0.0] == nil }) { try? await Task.sleep(for: .seconds(0.1)) }
        guard let main = panel?.screen?.displayID, let old = wallpapers.pictures[main]?.image else {
            check("every display's wallpaper is made", false)
            return
        }
        let others = screens.filter { $0.0 != main }.compactMap { id, _ in wallpapers.pictures[id]?.image.map { (id, $0) } }
        let started = Date()
        wallpapers.sampleChoice[main] = 1
        for _ in 0..<25 where wallpapers.pictures[main]?.image === old { try? await Task.sleep(for: .seconds(0.1)) }
        let new = wallpapers.pictures[main]?.image
        check("a new wallpaper reaches its display's surfaces within two seconds",
              new != nil && new !== old && Date().timeIntervalSince(started) <= 2, "\(Date().timeIntervalSince(started)) s")
        try? await Task.sleep(for: .seconds(0.2))
        check("the taskbar shows the new wallpaper", wallpaperImage(panel) === new)
        check("other displays keep theirs (\(others.count) other display\(others.count == 1 ? "" : "s"))",
              others.allSatisfy { id, image in wallpapers.pictures[id]?.image === image })
        let made = wallpapers.made
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: NSWorkspace.shared)
        try? await Task.sleep(for: .seconds(WallpaperWatch.afterSpaceSwitch + 0.8))
        check("once a Space switch ends, every display's wallpaper is read again",
              wallpapers.made - made == screens.count, "\(wallpapers.made - made) of \(screens.count)")
        wallpapers.sampleChoice[main] = 0
    }

    /// The picture a window's Mica layer shows.
    private static func wallpaperImage(_ window: NSWindow?) -> CGImage? {
        func search(_ view: NSView) -> CGImage? {
            if view is WallpaperPartView, let contents = view.layer?.contents { return (contents as! CGImage) }
            return view.subviews.lazy.compactMap(search).first
        }
        return window?.contentView.flatMap(search)
    }

    /// The part of its display's wallpaper a window shows with Mica, or nil when it shows none.
    static func wallpaperPart(_ window: NSWindow?) -> CGRect? {
        func search(_ view: NSView) -> CGRect? {
            if let part = (view as? WallpaperPartView)?.part, view.layer?.contents != nil { return part }
            return view.subviews.lazy.compactMap(search).first
        }
        return window?.contentView.flatMap(search)
    }

    private static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.001 && abs(a.minY - b.minY) < 0.001 && abs(a.width - b.width) < 0.001 && abs(a.height - b.height) < 0.001
    }

    /// The system blur a window draws, if any.
    private static func blur(_ window: NSWindow?) -> BlurView? {
        func find(_ view: NSView) -> BlurView? {
            if let blur = view as? BlurView { return blur }
            return view.subviews.lazy.compactMap(find).first
        }
        return window?.contentView.flatMap(find)
    }

    /// Whether a window draws a blur of what is behind it.
    static func hasBlur(_ window: NSWindow?) -> Bool {
        func search(_ view: NSView) -> Bool {
            if let effect = view as? NSVisualEffectView, effect.blendingMode == .behindWindow, !effect.isHidden { return true }
            return view.subviews.contains(where: search)
        }
        return window?.contentView.map(search) ?? false
    }
}
