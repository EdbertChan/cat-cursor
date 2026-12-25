import AppKit

/// One frame of mouse state. The live app reads it from the system; the self-test feeds a script.
struct MouseSample {
    var p = CGPoint.zero
    var left = false, right = false, other = false        // currently held
    var leftClicks = 0, rightClicks = 0, otherClicks = 0  // new presses since last frame
    var scroll: CGFloat = 0
    var volume: Float? = nil                              // set when the volume just changed
    var busy = false, small = false
}

/// Decides what the cat does and where it stands. Position is the cat's feet, in screen points.
final class Follower {
    let anim = Animator()
    var pos = CGPoint(x: 400, y: 400)
    var size: CGFloat = 1                 // points per rig unit
    var allowSleep = true
    var allowZoomies = true { didSet { if allowZoomies, !oldValue { nextZoomies = clock } } }   // switched on: they start as soon as the mouse has rested
    private(set) var shrink: CGFloat = 1
    private(set) var idle: Double = 0
    private(set) var gap: CGFloat = 0
    private(set) var cue: Act?            // set for the one frame where a move with a sound begins
    private var last: CGPoint?
    private var wanted: Float = -2.3
    private var downAt: CGPoint?, dragging = false, scrollIdle: Double = 9
    private var reversals: [(at: Double, speed: Double)] = [], dirX: CGFloat = 0, runX: CGFloat = 0, runStart: Double = 0
    private var clock: Double = 0, cooldown: Double = 0, nextStretch = 14.0
    private(set) var zooming = false
    static let zoomiesEvery = 15.0        // seconds from one start to the next
    static let zoomiesRest = 10.0         // seconds the mouse must have been still
    var nextZoomies = Follower.zoomiesEvery   // on the follower's own clock, in seconds
    var roam: CGRect?                     // zoomies stay inside this
    private var zoomiesEnd = 0.0, nextDash = 0.0, dashTo = CGPoint.zero

    func step(_ dt: Double, _ m: MouseSample) {
        clock += dt; cooldown -= dt; cue = nil
        let from = last ?? m.p; last = m.p
        let dx = m.p.x - from.x, moved = hypot(dx, m.p.y - from.y)
        let wasIdle = idle
        if moved > 0.5 || m.leftClicks + m.rightClicks + m.otherClicks > 0 || m.scroll != 0 { idle = 0 } else { idle += dt }
        if idle < wasIdle { nextStretch = .random(in: 12...17) }
        shrink += ((m.small ? 0.62 : 1) - shrink) * CGFloat(1 - exp(-12 * dt))
        let k = size * shrink, act = anim.act

        // Shake: several quick left-right reversals. Speed tells petting from shaking.
        if dx != 0 {
            if dx * dirX < 0 {
                if abs(runX) > 14, clock - runStart < 0.6 { reversals.append((clock, Double(abs(runX)) / max(0.01, clock - runStart))) }
                runX = 0; runStart = clock
            }
            if runX == 0 { runStart = clock - dt }
            runX += dx; dirX = dx
        }
        reversals.removeAll { clock - $0.at > 1.3 }
        var shake: Act?
        if reversals.count >= 5, cooldown <= 0, !m.left {
            let v = reversals.map(\.speed).reduce(0, +) / Double(reversals.count)
            shake = v > 1100 ? .fall : .purr
            reversals.removeAll(); cooldown = 3
        }

        // Zoomies: once the mouse has rested 10 seconds, every 15 seconds the cat tears around the pointer for a couple of seconds. Using the mouse ends them.
        let pressed = m.left || m.right || m.other || m.leftClicks + m.rightClicks + m.otherClicks > 0
        let locked = (act == .fall || act == .purr) && !anim.finished
        let rested = idle >= Follower.zoomiesRest
        if zooming { if pressed || !rested || shake != nil || clock >= zoomiesEnd || !allowZoomies { zooming = false } }
        else if allowZoomies, rested, clock >= nextZoomies, !pressed, shake == nil, !locked { zooming = true; zoomiesEnd = clock + 2.4; nextZoomies = clock + Follower.zoomiesEvery; nextDash = clock }
        if zooming, clock >= nextDash {
            nextDash = clock + 0.3
            let a = CGFloat.random(in: 0..<(2 * .pi)), r = CGFloat.random(in: 150...260) * k
            dashTo = CGPoint(x: m.p.x + cos(a) * r, y: m.p.y + sin(a) * r * 0.62)
            if let b = roam?.insetBy(dx: 40 * k, dy: 40 * k), !b.isEmpty { dashTo = CGPoint(x: min(b.maxX, max(b.minX, dashTo.x)), y: min(b.maxY, max(b.minY, dashTo.y))) }
        }
        let aim = zooming ? dashTo : m.p

        // Where to look and stand: paws just behind the pointer.
        let reach: Float = 33
        func paw(_ h: Float) -> CGPoint { let g = projectGround(cos(h) * reach, sin(h) * reach); return CGPoint(x: CGFloat(g.x) * k, y: CGFloat(g.y) * k - 1) }
        let to = CGPoint(x: aim.x - pos.x, y: aim.y - pos.y), dist = hypot(to.x, to.y)
        if dist > 38 * k { wanted = atan2(Float(to.y) / 0.62, Float(to.x)) }
        else if idle > 0.35, !m.left, act != .fall, act != .purr {
            // Settle facing the viewer, so the body never hides what the pointer is on for long.
            wanted = cos(wanted) <= 0 ? -2.35 : -0.8
        }
        if !locked {
            let turn = wrapAngle(wanted - anim.heading), maxTurn = Float(dt) * 13
            anim.heading = wrapAngle(anim.heading + max(-maxTurn, min(maxTurn, turn * Float(1 - exp(-18 * dt)))))
        }
        let q = paw(anim.heading), goal = CGPoint(x: aim.x - q.x, y: aim.y - q.y)
        let ex = goal.x - pos.x, ey = goal.y - pos.y, err = hypot(ex, ey)
        gap = dist
        var speed: CGFloat = 0
        if !locked || dist > 260 {
            let f = CGFloat(1 - exp(-(m.left ? 22.0 : 11.0) * dt))
            pos.x += ex * f; pos.y += ey * f
            speed = err * f / CGFloat(dt)
        }
        let unit = speed / k   // rig units per second

        // Pick the move, most urgent first.
        anim.held = m.left || m.right || m.other
        if m.leftClicks > 0 { downAt = m.p }
        if !m.left { downAt = nil; dragging = false } else if let d = downAt, hypot(m.p.x - d.x, m.p.y - d.y) > 6 { dragging = true }
        scrollIdle = m.scroll != 0 ? 0 : scrollIdle + dt
        let moving = unit > 26 || err > 9 * k
        if let s = shake {
            if s == .fall { anim.heading = cos(anim.heading) <= 0 ? -2.75 : -0.4; wanted = anim.heading }
            anim.play(s, restart: true); cue = s
        }
        else if m.leftClicks > 0 { anim.play(.leftPaw, restart: true); cue = .leftPaw }
        else if m.rightClicks > 0 { anim.play(.rightPaw, restart: true); cue = .rightPaw }
        else if m.otherClicks > 0 { anim.play(.bothPaws, restart: true); cue = .bothPaws }
        else if dragging { anim.play(.drag) }
        else if zooming { anim.play(.run) }
        else if let v = m.volume {
            anim.loudness = v
            let again = act == .meow
            anim.play(.meow, restart: true); cue = .meow
            if again { anim.step(0.13) }          // already talking: skip the pop-in
        }
        else if act.duration != nil, !anim.finished, !(moving && (act == .stretch || act == .wake) && dist > 70 * k) { }
        else if scrollIdle < 0.32, abs(m.scroll) > 0 || act == .roll { if act != .roll { cue = .roll }; anim.play(.roll) }
        else if moving {
            if act == .sleep, anim.t > 3, dist < 90 * k { anim.play(.wake) }
            else { anim.play(unit > (act == .run ? 190 : 260) ? .run : .walk) }
        }
        else if m.busy { anim.play(.loading) }
        else if act == .sleep, idle < 0.1 { anim.play(.wake) }
        else if idle > 40, allowSleep { anim.play(.sleep) }
        else if idle > 6 { if idle > nextStretch { nextStretch = idle + .random(in: 14...24); anim.play(.stretch, restart: true) } else { anim.play(.sit) } }
        else { anim.play(.idle) }

        anim.gait = anim.act == .run ? Float(min(3.4, max(2, unit / 120))) : Float(min(2.6, max(1.1, unit / 55)))
        if m.scroll != 0 { anim.rollSpeed = max(4, min(16, Float(abs(m.scroll)) * 1.1 + 4)) * (m.scroll > 0 ? -1 : 1) }
        anim.step(Float(dt))
    }
    func jump(to p: CGPoint) { pos = p; last = p }
}
