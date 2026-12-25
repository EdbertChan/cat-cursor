import AppKit
import simd

// Draws the promo video with the app's own characters and mouse reactions, driven by a scripted pointer.
// promo <width> <height> <studio folder> | ffmpeg ...      or      promo poster <out.png> | promo moves <out.png>
let ink = NSColor(hex: "141414"), paper = NSColor(hex: "E8E8E8"), gold = NSColor(hex: "E5B437")
func style(_ id: String) -> Style { Style.builtins.first { $0.id == id }! }
func font(_ s: CGFloat, _ w: NSFont.Weight = .heavy) -> NSFont { let f = NSFont.systemFont(ofSize: s, weight: w); return NSFont(descriptor: f.fontDescriptor.withDesign(.rounded)!, size: s)! }
func context(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
}
func text(_ c: CGContext, _ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ w: NSFont.Weight = .heavy, _ col: NSColor = ink) {
    let old = NSGraphicsContext.current; NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    let a = NSAttributedString(string: s, attributes: [.font: font(size, w), .foregroundColor: col, .kern: -size * 0.015]), z = a.size()
    a.draw(at: CGPoint(x: x - z.width / 2, y: y - z.height / 2)); NSGraphicsContext.current = old
}
func card(_ c: CGContext, _ r: CGRect, _ rad: CGFloat, _ col: NSColor, shadow: CGFloat = 0) {
    c.saveGState(); if shadow > 0 { c.setShadow(offset: CGSize(width: 0, height: -shadow * 0.4), blur: shadow, color: NSColor(white: 0, alpha: 0.25).cgColor) }
    c.addPath(CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil)); c.setFillColor(col.cgColor); c.fillPath(); c.restoreGState()
}
/// Feet at p, k pixels per rig unit.
func character(_ c: CGContext, _ a: Animator, _ s: Style, _ p: CGPoint, _ k: CGFloat) {
    c.saveGState(); defer { c.restoreGState() }
    c.translateBy(x: p.x - CGFloat(originU.x) * k, y: p.y - CGFloat(originU.y) * k)
    if s.animal == .picture {
        let hop = abs(sin(CGFloat(a.phase) * 2 * .pi)) * 7 * k
        if let i = Sticker.image(s) { c.setFillColor(NSColor(white: 0, alpha: 0.13).cgColor); c.fillEllipse(in: CGRect(x: 94 * k, y: 50 * k, width: 60 * k, height: 15 * k)); c.draw(i, in: CGRect(x: 81 * k, y: 43 * k + hop, width: 78 * k, height: 78 * k)) }
        return
    }
    let f = buildRig(a.pose, style: s, heading: a.heading + a.spin, eyes: a.eyes, spinner: a.act == .loading ? frac(a.time * 1.1) : -1, time: a.time)
    let all = CGRect(x: 0, y: 0, width: CGFloat(canvasW), height: CGFloat(canvasH))
    if let i = Renderer.shared.image(f, crop: all, scale: k) { c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)) }
    c.scaleBy(x: k, y: k); Effects.draw(c, a, f, s)
}
func file(_ c: CGContext, _ p: CGPoint, _ on: Bool) {
    if on { card(c, CGRect(x: p.x - 66, y: p.y - 66, width: 132, height: 142), 16, NSColor(white: 0, alpha: 0.1)) }
    card(c, CGRect(x: p.x - 44, y: p.y - 56, width: 88, height: 114), 9, .white, shadow: 10)
    for i in 0..<5 { card(c, CGRect(x: p.x - 28, y: p.y + 30 - CGFloat(i) * 14, width: i == 4 ? 34 : 56, height: 5), 2.5, NSColor(white: 0.78, alpha: 1)) }
    if on { card(c, CGRect(x: p.x - 78, y: p.y - 112, width: 156, height: 36), 9, NSColor(hex: "0A64DC")) }
    text(c, "treats.txt", p.x, p.y - 94, 25, .semibold, on ? .white : ink)
}

if CommandLine.arguments[1] == "poster" || CommandLine.arguments[1] == "moves" {
    let moves = CommandLine.arguments[1] == "moves", W = 2400, H = 1350, c = context(W, H)
    c.setFillColor(paper.cgColor); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
    text(c, moves ? "It reacts to what you do" : "Your cursor, but alive", 1200, 1230, 96)
    let m: [(Act, Float, String, Float)] = [(.walk, 0.3, "Move", -2.3), (.leftPaw, 0.13, "Click", -2.3), (.rightPaw, 0.04, "Right click", -2.3), (.drag, 0.2, "Drag", -2.3), (.roll, 1.05, "Scroll", -2.2), (.purr, 0.35, "Shake gently", -2.5), (.meow, 0.4, "Volume", -2.3), (.fall, 1.4, "Shake hard", -2.75), (.loading, 0.9, "Open an app", -2.2), (.sleep, 3.3, "Leave it alone", -2.2)]
    let cols = moves ? 5 : 6
    for i in 0..<(moves ? 10 : 12) {
        let a = Animator(), x = 2400 / CGFloat(cols) * (CGFloat(i % cols) + 0.5), y: CGFloat = i < cols ? 720 : 190
        if moves { a.heading = m[i].3; a.gait = 1.6; a.play(m[i].0); a.seek(m[i].1) } else { a.heading = i % 2 == 0 ? -2.2 : -0.95; a.gait = 1.6; a.play([.idle, .walk, .sit][i % 3]); a.seek(0.3 + Float(i % 4) * 0.1) }
        let s = moves ? style("midnight") : Style.builtins[i]
        character(c, a, s, CGPoint(x: x, y: y), moves ? 3 : 3.1); text(c, moves ? m[i].2 : s.name, x, y - 95, 38, .bold)
    }
    Still.png(c.makeImage()!, CommandLine.arguments[2]); exit(0)
}

let W = Int(CommandLine.arguments[1])!, H = Int(CommandLine.arguments[2])!, fps = 60.0
let from = CommandLine.arguments.count > 4 ? Double(CommandLine.arguments[4])! : 0, to = CommandLine.arguments.count > 5 ? Double(CommandLine.arguments[5])! : 36
// SHORTS=1 keeps everything clear of the buttons and title that YouTube Shorts draws on top.
let shorts = ProcessInfo.processInfo.environment["SHORTS"] != nil
let stageY = CGFloat(H - 1080) / 2 + (shorts ? 110 : 0), tall = H > W
let shots = (1...4).compactMap { NSImage(contentsOfFile: "\(CommandLine.arguments[3])/ui\($0).png")?.cgImage(forProposedRect: nil, context: nil, hints: nil) }
let icon = Still.appIcon(style("midnight"), px: 512)!

// time, x, y on a 1080 square, y up
let path: [(Double, CGFloat, CGFloat)] = [(0, 330, 430), (0.35, 330, 430), (1.2, 800, 470), (1.7, 800, 470), (2.4, 420, 560), (3.2, 420, 560), (3.8, 285, 350), (4.7, 285, 350), (5.7, 760, 430), (6.1, 760, 430), (6.6, 520, 330), (8.3, 520, 330), (8.7, 500, 285), (17.6, 500, 285)]
let looks: [(Double, String, Act)] = [(0, "midnight", .idle), (21, "midnight", .walk), (21.7, "marmalade", .run), (22.2, "tuxedo", .walk), (22.7, "calico", .run), (23.2, "siamese", .walk), (23.7, "bear", .walk), (24.2, "puppy", .run), (24.7, "bunny", .run), (25.35, "bunny", .meow), (26.0, "fox", .run), (26.65, "fox", .meow)]
let model = Animator(); var lookNow = 0
let captions: [(Double, Double, String)] = [(-1, 3.1, "My cursor is a cat now"), (3.3, 4.6, "Click. It taps."), (4.7, 6.1, "Drag. It pulls."), (6.3, 8.2, "Scroll. It rolls."), (8.5, 10.2, "Turn up the volume."), (10.4, 13.6, "Pet it. It purrs."), (13.8, 15.1, "Shake it too hard…"), (15.2, 17.4, "…and it gets dizzy."), (17.7, 20.9, "Leave it alone. It naps."), (21.1, 27.2, "Not a cat person?"), (27.4, 29.9, "12 characters inside"), (30.1, 33.2, "Or make your own")]
let clicks = [4.1, 4.75], volumes = [8.9, 9.7]

func ease(_ x: Double) -> CGFloat { let t = min(max(x, 0), 1); return CGFloat(t * t * (3 - 2 * t)) }
func pointer(_ t: Double) -> CGPoint {
    var p = CGPoint(x: path[0].1, y: path[0].2)
    for i in 1..<path.count where t >= path[i - 1].0 { let a = path[i - 1], b = path[i], k = ease((t - a.0) / (b.0 - a.0)); p = CGPoint(x: a.1 + (b.1 - a.1) * k, y: a.2 + (b.2 - a.2) * k) }
    if t > 10.4, t < 11.9 { p.x += 42 * CGFloat(sin((t - 10.4) * 2 * .pi * 3)) }
    if t > 13.9, t < 15.3 { p.x += 200 * CGFloat(sin((t - 13.9) * 2 * .pi * 4)) }
    return p
}

let f = Follower(), c = context(W, H)
f.size = 2.7; f.jump(to: CGPoint(x: 420, y: 470))
var napped = false, scrolled: CGFloat = 0, filePos = CGPoint(x: 285, y: 330)
let crew = (0..<12).map { i -> Animator in let a = Animator(); a.heading = [-2.3, -0.85][i % 2]; a.play([.walk, .idle, .run, .walk][i % 4]); a.gait = [1.6, 1.4, 2.5, 1.5][i % 4]; a.phase = Float(i) * 0.17; return a }
var last = -1.0

for n in 0..<Int(to * fps) {
    let t = Double(n) / fps
    var m = MouseSample(); m.p = pointer(t)
    m.leftClicks = clicks.contains { last < $0 && t >= $0 } ? 1 : 0
    m.left = (t >= 4.1 && t < 4.22) || (t >= 4.75 && t < 5.8)
    if t > 6.7, t < 7.9 { m.scroll = 5; scrolled += 7 }
    if volumes.contains(where: { last < $0 && t >= $0 }) { m.volume = t < 9.5 ? 0.45 : 1 }
    if t >= 17.6, !napped { napped = true; for _ in 0..<Int(38.6 * 60) { var q = MouseSample(); q.p = m.p; f.step(1 / 60, q) } }
    last = t
    f.step(1 / fps, m)
    if t >= 4.75, t < 5.8 { filePos = CGPoint(x: m.p.x, y: m.p.y - 20) }
    if t > 27 { for a in crew { a.step(Float(1 / fps)) } }
    if t >= 21, let i = looks.lastIndex(where: { t >= $0.0 }) {
        if i != lookNow { lookNow = i; model.heading = looks[i].1 == "fox" || i % 2 == 0 ? -0.95 : -2.2; model.gait = looks[i].2 == .run ? 2.5 : 1.7; model.play(looks[i].2, restart: true) }
        model.step(Float(1 / fps))
    }
    guard t >= from else { continue }

    c.saveGState()
    c.setFillColor(paper.cgColor); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
    c.translateBy(x: 0, y: stageY)
    if t < 27.4 {
        let zoom = 1 + 0.35 * ease((t - 8.4) / 0.8) * (1 - ease((t - 13.3) / 0.5)) + 0.35 * ease((t - 17.6) / 1.5) * (1 - ease((t - 20.8) / 0.5))
        let ctr = CGPoint(x: 540, y: 270)
        func Z(_ p: CGPoint) -> CGPoint { CGPoint(x: ctr.x + (p.x - ctr.x) * zoom, y: ctr.y + (p.y - ctr.y) * zoom) }
        let show = ease((t - 2.9) / 0.3) * (1 - ease((t - 6.05) / 0.25))
        if show > 0.01 { c.saveGState(); c.setAlpha(show); c.beginTransparencyLayer(auxiliaryInfo: nil); file(c, filePos, t > 4.1); c.endTransparencyLayer(); c.restoreGState() }
        let page = ease((t - 6.1) / 0.3) * (1 - ease((t - 8.15) / 0.25))
        if page > 0.01 {
            let r = CGRect(x: 250, y: 130 - 60 * (1 - page), width: 580, height: 600)
            c.saveGState(); c.setAlpha(page); c.beginTransparencyLayer(auxiliaryInfo: nil)
            card(c, r, 22, .white, shadow: 30)
            c.addPath(CGPath(roundedRect: r, cornerWidth: 22, cornerHeight: 22, transform: nil)); c.clip()
            for i in 0..<30 { let y = r.maxY - 90 - CGFloat(i) * 52 + scrolled; if i % 6 == 0 { card(c, CGRect(x: 300, y: y, width: 260, height: 24), 12, NSColor(white: 0.55, alpha: 1)) } else { card(c, CGRect(x: 300, y: y, width: 480 - CGFloat((i * 37) % 120), height: 14), 7, NSColor(white: 0.86, alpha: 1)) } }
            c.setFillColor(NSColor(hex: "F3F3F1").cgColor); c.fill(CGRect(x: r.minX, y: r.maxY - 52, width: r.width, height: 52))
            for (i, h) in ["EC6A5E", "F4BF4F", "61C554"].enumerated() { c.setFillColor(NSColor(hex: h).cgColor); c.fillEllipse(in: CGRect(x: r.minX + 22 + CGFloat(i) * 30, y: r.maxY - 36, width: 19, height: 19)) }
            c.endTransparencyLayer(); c.restoreGState()
        }
        if t < 21, t > 8.7, t < 10.6 {                       // volume bar
            let v: CGFloat = 0.25 + 0.2 * ease((t - 8.85) / 0.25) + 0.55 * ease((t - 9.65) / 0.25), al = ease((t - 8.7) / 0.15) * (1 - ease((t - 10.4) / 0.2))
            c.saveGState(); c.setAlpha(al); let r = CGRect(x: 90, y: 220, width: 54, height: 380); card(c, r, 27, .white, shadow: 14)
            c.addPath(CGPath(roundedRect: r, cornerWidth: 27, cornerHeight: 27, transform: nil)); c.clip(); c.setFillColor(gold.cgColor); c.fill(CGRect(x: r.minX, y: r.minY, width: 54, height: 380 * v)); c.restoreGState()
        }
        let look = looks.last { t >= $0.0 }!, age = t - look.0, s = style(look.1), fp = t >= 21 ? CGPoint(x: 540, y: 290) : Z(f.pos), k = f.size * zoom
        let pop: CGFloat = t > 21.6 && look.2 != .meow ? 1 + 0.16 * CGFloat(exp(-age * 9)) * CGFloat(cos(age * 22)) : 1
        if t > 21.6, age < 0.35, look.2 != .meow {
            for i in 0..<10 { let g = CGFloat(i) / 10 * 2 * .pi, q = 170 + 380 * CGFloat(age), r = 13 * CGFloat(1 - age / 0.35); c.setFillColor(NSColor(hex: s.animal == .cat ? s.fur : s.fur).cgColor); c.fillEllipse(in: CGRect(x: fp.x + cos(g) * q - r, y: fp.y + 105 + sin(g) * q * 0.8 - r, width: 2 * r, height: 2 * r)) }
        }
        if t >= 21 { character(c, model, s, CGPoint(x: 540, y: 255), 3.7 * pop) } else { character(c, f.anim, s, fp, k * pop)
        let d = Z(m.p); c.setFillColor(NSColor.white.cgColor); c.fillEllipse(in: CGRect(x: d.x - 10, y: d.y - 10, width: 20, height: 20)); c.setFillColor(NSColor(white: 0.25, alpha: 1).cgColor); c.fillEllipse(in: CGRect(x: d.x - 7, y: d.y - 7, width: 14, height: 14)) }
        if t > 21.7 { text(c, s.name, 540, 105, 60, .bold, NSColor(white: 0.35, alpha: 1)) }
    } else if t < 30 {
        for i in 0..<12 {
            let k = ease((t - 27.4 - Double(i) * 0.05) / 0.3); guard k > 0.02 else { continue }
            let spot = shorts ? CGPoint(x: 175 + CGFloat(i % 3) * 290, y: 745 - CGFloat(i / 3) * 240) : CGPoint(x: 135 + CGFloat(i % 4) * 270, y: 620 - CGFloat(i / 4) * 255)
            character(c, crew[i], Style.builtins[i], spot, (shorts ? 1.85 : 1.75) * k)
        }
    } else if t < 33.3 {
        let i = min(shots.count - 1, Int((t - 30) / 0.82)), k = ease((t - 30) / 0.4), g = shots[i]
        let w: CGFloat = (shorts ? 850 : 980) + (shorts ? 30 : 50) * CGFloat((t - 30) / 3.3), mid: CGFloat = shorts ? 485 : 540, h = w * CGFloat(g.height) / CGFloat(g.width)
        c.interpolationQuality = .high; c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -16), blur: 50, color: NSColor(white: 0, alpha: 0.3).cgColor); c.draw(g, in: CGRect(x: mid - w / 2, y: (shorts ? 560 : 445) - h / 2 - 700 * (1 - k), width: w, height: h)); c.restoreGState()
    } else {
        let k = ease((t - 33.3) / 0.35), b = 1 + 0.12 * CGFloat(exp(-(t - 33.4) * 6)) * CGFloat(cos((t - 33.4) * 14)), z = 380 * k * b
        c.interpolationQuality = .high; c.draw(icon, in: CGRect(x: 540 - z / 2, y: 690 - z / 2, width: z, height: z))
        c.setAlpha(ease((t - 33.6) / 0.3)); text(c, "Cat Cursor", 540, 400, 120); text(c, "Free for Mac", 540, 300, 54, .bold, NSColor(white: 0.35, alpha: 1))
        c.setAlpha(ease((t - 33.9) / 0.3)); card(c, CGRect(x: 135, y: 145, width: 810, height: 84), 42, gold); text(c, "github.com/brocketdesign/cat-cursor", 540, 187, 39, .bold); c.setAlpha(1)
    }
    for (a, b, s) in captions where t >= a && t < b + 0.2 {
        let k = ease((t - a) / 0.22) * (1 - ease((t - b) / 0.2)); c.saveGState(); c.setAlpha(k); text(c, s, 540, (tall ? 1080 : 950) - 24 * (1 - k), 84); c.restoreGState()
    }
    c.restoreGState()
    fwrite(c.data!, 1, W * H * 4, stdout)
}
