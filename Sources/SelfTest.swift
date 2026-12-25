import AppKit

/// Tests that use a scripted mouse, so the real pointer is never moved.
enum SelfTest {
    /// Runs the follower without any window and checks each reaction.
    static func logic() -> Bool {
        var ok = true
        func check(_ n: String, _ b: Bool, _ note: String = "") { print(b ? "PASS" : "FAIL", n, note); ok = ok && b }
        func run(_ secs: Double, _ f: Follower, _ g: (Double, Int) -> MouseSample) -> Set<Act> { var s = Set<Act>(); for i in 0..<Int(secs * 60) { f.step(1 / 60, g(Double(i) / 60, i)); s.insert(f.anim.act) }; return s }
        func at(_ x: CGFloat, _ y: CGFloat) -> MouseSample { var m = MouseSample(); m.p = CGPoint(x: x, y: y); return m }
        func fresh() -> Follower { let f = Follower(); f.size = 0.72; f.jump(to: CGPoint(x: 500, y: 500)); _ = run(1.5, f) { _, _ in at(500, 500) }; return f }

        var f = fresh(); check("settles to idle", f.anim.act == .idle, f.anim.act.rawValue)
        let paw = projectGround(cos(f.anim.heading) * 33, sin(f.anim.heading) * 33)
        check("paws rest on the pointer", hypot(f.pos.x + CGFloat(paw.x) * 0.72 - 500, f.pos.y + CGFloat(paw.y) * 0.72 - 501) < 2)
        for (n, x, y) in [("right", 900.0, 500.0), ("left", 100, 500), ("up", 500, 900), ("down", 500, 100)] {
            f = fresh(); let s = run(0.6, f) { _, _ in at(x, y) }
            check("runs \(n)", s.contains(.run)); check("catches up \(n)", hypot(f.pos.x - x, f.pos.y - y) < 45, "gap \(Int(f.gap))")
        }
        f = fresh(); check("slow move walks", run(1, f) { t, _ in at(500 + 90 * t, 500) }.contains(.walk))
        f = fresh(); check("left click", run(0.1, f) { _, i in var m = at(500, 500); m.leftClicks = i == 2 ? 1 : 0; return m }.contains(.leftPaw))
        f = fresh(); check("right click", run(0.1, f) { _, i in var m = at(500, 500); m.rightClicks = i == 2 ? 1 : 0; return m }.contains(.rightPaw))
        f = fresh(); check("middle click", run(0.1, f) { _, i in var m = at(500, 500); m.otherClicks = i == 2 ? 1 : 0; return m }.contains(.bothPaws))
        f = fresh(); check("drag", run(0.5, f) { t, i in var m = at(500 + 100 * t, 500); m.left = true; m.leftClicks = i == 0 ? 1 : 0; return m }.contains(.drag))
        _ = run(1, f) { _, _ in at(550, 500) }; check("drag ends", f.anim.act == .idle, f.anim.act.rawValue)
        f = fresh(); check("scroll rolls", run(0.4, f) { _, _ in var m = at(500, 500); m.scroll = 4; return m }.contains(.roll))
        _ = run(1, f) { _, _ in at(500, 500) }; check("roll ends", f.anim.act == .idle, f.anim.act.rawValue)
        f = fresh(); check("volume talks", run(0.1, f) { _, i in var m = at(500, 500); m.volume = i == 1 ? 0.5 : nil; return m }.contains(.meow))
        f = fresh(); check("busy waits", run(0.2, f) { _, _ in var m = at(500, 500); m.busy = true; return m }.contains(.loading))
        f = fresh(); var s = run(1.6, f) { t, _ in at(500 + 35 * CGFloat(sin(t * 2 * .pi * 3)), 500) }; check("gentle shake purrs", s.contains(.purr) && !s.contains(.fall))
        f = fresh(); s = run(1.6, f) { t, _ in at(500 + 150 * CGFloat(sin(t * 2 * .pi * 4)), 500) }; check("hard shake falls", s.contains(.fall) && !s.contains(.purr))
        f = fresh(); s = run(50, f) { _, _ in at(500, 500) }; check("sits, then sleeps", s.contains(.sit) && f.anim.act == .sleep)
        check("wakes", run(0.3, f) { _, _ in at(530, 500) }.contains(.wake))
        f = fresh(); f.allowSleep = false; check("no nap when off", !run(60, f) { _, _ in at(500, 500) }.contains(.sleep))
        // Zoomies start every 15 s once the mouse has been still for 10 s. `fresh()` has already used 1.5 s of both.
        func zoom(_ secs: Double, _ f: Follower, _ g: (Int) -> MouseSample = { _ in at(500, 500) }) -> (frames: Int, starts: Int, far: CGFloat, acts: Set<Act>) {
            var r = (frames: 0, starts: 0, far: CGFloat(0), acts: Set<Act>())
            for i in 0..<Int(secs * 60) {
                let was = f.zooming; f.step(1 / 60, g(i))
                if f.zooming { r.frames += 1; r.acts.insert(f.anim.act); r.far = max(r.far, hypot(f.pos.x - 500, f.pos.y - 500)); if !was { r.starts += 1 } }
            }
            return r
        }
        f = fresh(); var z = zoom(13, f); check("no zoomies in the first 15 s", z.frames == 0, "\(z.frames) frames")
        z = zoom(3, f); check("zoomies at 15 s", z.starts == 1 && z.acts == [.run], "\(z.starts) start, \(z.acts.map(\.rawValue))")
        check("zoomies last about 2.4 s", abs(z.frames - 144) <= 2, "\(z.frames) frames at 60 a second")
        check("zoomies dash away from the pointer", z.far > 60, "\(Int(z.far)) pt")
        _ = zoom(1.5, f); check("zoomies end back at the pointer, sitting again", !f.zooming && f.gap < 45 && [.sit, .stretch].contains(f.anim.act), "gap \(Int(f.gap)) \(f.anim.act.rawValue)")
        f = fresh(); z = zoom(60, f); check("zoomies every 15 s", z.starts == 4, "\(z.starts) in 61.5 s")
        f = fresh(); f.allowSleep = true; _ = zoom(43, f); let asleep = f.anim.act == .sleep; z = zoom(1, f); check("zoomies wake a napping cat", asleep && z.acts == [.run])
        f = fresh(); _ = zoom(13.6, f); let begun = f.zooming; _ = zoom(0.1, f) { i in var m = at(500, 500); m.leftClicks = i == 2 ? 1 : 0; return m }
        check("a click stops zoomies", begun && !f.zooming); check("no more zoomies for 15 s after a click", zoom(14, f).starts == 0 && zoom(2, f).starts == 1)
        f = fresh(); f.roam = CGRect(x: 380, y: 380, width: 240, height: 240); var out: CGFloat = 0
        for _ in 0..<20 { f.nextZoomies = 0; for _ in 0..<150 { f.step(1 / 60, at(500, 500)); out = max(out, 380 - f.pos.x, f.pos.x - 620, 380 - f.pos.y, f.pos.y - 620) } }
        check("zoomies stay on the screen", out <= 0, "\(Int(out)) pt outside over 20 zoomies")
        f = fresh(); f.allowZoomies = false; check("no zoomies when off", zoom(130, f).frames == 0)
        f.allowZoomies = true; z = zoom(0.1, f); check("switching zoomies on starts them once the mouse has rested", z.starts == 1 && z.frames == 6, "\(z.frames) of 6 frames")
        f.allowZoomies = false; f.step(1 / 60, at(500, 500)); check("switching zoomies off stops them", !f.zooming)
        let wiggle: (Int) -> MouseSample = { i in at(500 + CGFloat(i % 120), 500) }
        f = fresh(); z = zoom(40, f, wiggle); check("no zoomies while the mouse is in use", z.frames == 0, "\(z.frames) frames in 40 s")
        _ = zoom(0.02, f); z = zoom(9.9, f); let early = z.starts; z = zoom(0.3, f); check("zoomies once the mouse has been still 10 s", early == 0 && z.starts == 1, "\(early) before, \(z.starts) after")
        _ = zoom(0.05, f, wiggle); check("moving the mouse stops zoomies", !f.zooming)
        func cues(_ secs: Double, _ g: (Double, Int) -> MouseSample) -> [Act] { let f = fresh(); var l: [Act] = []; for i in 0..<Int(secs * 60) { f.step(1 / 60, g(Double(i) / 60, i)); if let c = f.cue { l.append(c) } }; return l }
        check("one sound per click", cues(1) { _, i in var m = at(500, 500); m.leftClicks = i == 2 ? 1 : 0; return m } == [.leftPaw])
        check("one sound per scroll", cues(1) { _, _ in var m = at(500, 500); m.scroll = 4; return m } == [.roll])
        check("one sound per volume change", cues(1) { _, i in var m = at(500, 500); m.volume = i == 1 ? 0.5 : nil; return m } == [.meow])
        check("hard shake sounds once", cues(1.6) { t, _ in at(500 + 150 * CGFloat(sin(t * 2 * .pi * 4)), 500) } == [.fall])
        check("moving and resting are silent", cues(60) { t, _ in at(500 + min(400, 300 * t), 500) }.isEmpty)
        let broken = Sounds.shared.broken(); check("every sound file plays", broken.isEmpty, broken.joined(separator: " "))
        for _ in 0..<200 { let r = Style.random(); if (try? JSONDecoder().decode(Style.self, from: JSONEncoder().encode(r))) != r { check("style round trip", false) } }
        f = fresh(); _ = run(0.6, f) { _, _ in at(900, 500) }; _ = run(1.5, f) { _, _ in at(900, 500) }
        check("turns back to face you", abs(wrapAngle(f.anim.heading + 0.8)) < 0.1, "\(f.anim.heading)")
        if ProcessInfo.processInfo.environment["CATCURSOR_DIR"] != nil {
            let q = Model(), was = (q.sounds, q.soundVolume); q.sounds = false; q.soundVolume = 0.3
            check("sound settings are remembered", { let r = Model(); return !r.sounds && r.soundVolume == 0.3 }()); (q.sounds, q.soundVolume) = was
            let w = Model(), had = w.zoomies; w.zoomies = false; check("zoomies setting is remembered", !Model().zoomies); w.zoomies = had
            let a = Model(); a.selected = "marmalade"; a.edit { $0.fur = "3366FF" }; a.edit { $0.name = "Blue" }
            check("editing a built-in makes one copy", a.custom.count == 1 && a.current.name == "Blue" && Style.builtins[1].fur == "F08C2E")
            a.save(); let b = Model(); check("custom style survives a restart", b.custom == a.custom && b.current == a.current)
            b.remove(b.current); check("delete falls back to Midnight", b.custom.isEmpty && b.current.id == "midnight")
        }
        return ok
    }

    /// Plays every reaction on screen with a scripted pointer, saving pictures of the overlay window only.
    static func run(_ o: Overlay, _ m: Model) {
        let s = NSScreen.main!.frame, c = CGPoint(x: s.midX, y: s.midY)
        o.script = { t in
            var x = MouseSample(); x.p = c
            switch t {
            case ..<1.5: x.p = CGPoint(x: c.x + 300 * cos(t * 3), y: c.y + 160 * sin(t * 3))
            case ..<3: x.leftClicks = 0; if abs(t - 2.2) < 0.009 { x.leftClicks = 1 }
            case ..<4: x.scroll = 5
            case ..<5.5: if abs(t - 4.4) < 0.009 { x.volume = 0.8 }
            case ..<7: x.p = CGPoint(x: c.x + 160 * sin(t * 25), y: c.y)
            case ..<20: break                         // zoomies, once the pointer has been still 10 s
            default: return nil
            }
            return x
        }
        o.follower.nextZoomies = 0
        o.start()
        guard let i = CommandLine.arguments.firstIndex(of: "--selftest"), CommandLine.arguments.count > i + 1 else { return }
        let dir = CommandLine.arguments[i + 1]; var n = 0
        Timer.scheduledTimer(withTimeInterval: 0.31, repeats: true) { _ in n += 1; snap(o.windowNumber, "\(dir)/f\(n).png") }
    }

    /// Picture of one of this app's own windows (needs no Screen Recording permission).
    static func snap(_ id: Int, _ path: String) {
        typealias Fn = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let f = dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage") else { return }
        if let i = unsafeBitCast(f, to: Fn.self)(.null, CGWindowListOption.optionIncludingWindow.rawValue, UInt32(id), CGWindowImageOption.boundsIgnoreFraming.rawValue)?.takeRetainedValue() { Still.png(i, path) }
    }
}
