import Foundation
import simd

typealias V3 = SIMD3<Float>
typealias V2 = SIMD2<Float>

func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
func clamp01(_ x: Float) -> Float { min(max(x, 0), 1) }
func smooth(_ x: Float) -> Float { let t = clamp01(x); return t * t * (3 - 2 * t) }
func frac(_ x: Float) -> Float { x - floor(x) }
func wrapAngle(_ a: Float) -> Float { var x = a.truncatingRemainder(dividingBy: 2 * .pi); if x > .pi { x -= 2 * .pi }; if x < -.pi { x += 2 * .pi }; return x }

enum Act: String, CaseIterable, Identifiable {
    case idle, walk, run, sit, loading, sleep, wake, leftPaw, rightPaw, bothPaws, drag, fall, purr, stretch, meow, roll
    var id: String { rawValue }
    var label: String {
        ["idle": "Idle", "walk": "Walk", "run": "Run", "sit": "Sit", "loading": "Loading", "sleep": "Sleep", "wake": "Wake up", "leftPaw": "Left paw", "rightPaw": "Right paw",
         "bothPaws": "Both paws", "drag": "Drag", "fall": "Spin and fall", "purr": "Purr and turn", "stretch": "Stretch", "meow": "Talk", "roll": "Roll"][rawValue]!
    }
    /// Length of one play; nil = lasts as long as the situation does.
    var duration: Float? {
        switch self {
        case .leftPaw, .rightPaw: return 0.42
        case .bothPaws: return 0.5
        case .fall: return 2.6
        case .purr: return 2.0
        case .stretch: return 1.3
        case .wake: return 0.9
        case .meow: return 1.1
        default: return nil
        }
    }
}

/// Joint positions in cat space: x forward, y left, z up, in units where a standing cat is about 100 tall.
/// Plain floats only, so two poses can be blended by blending their memory.
struct Pose {
    var hip = V3(-17, 0, 33), chest = V3(11, 0, 34), head = V3(23, 0, 58)
    var fl = V3(13, 7, 5), fr = V3(13, -7, 5), hl = V3(-20, 7.5, 5), hr = V3(-20, -7.5, 5)
    var tailBase = V3(-11, 0, 7)
    var headYaw: Float = 0, headPitch: Float = 0.24, headRoll: Float = 0, earBack: Float = 0
    var tailUp: Float = 1.2, tailCurl: Float = 0.1, tailSide: Float = 0, tailSideCurl: Float = 0
    var rollX: Float = 0, rollY: Float = 0, lift: Float = 0, hipR: Float = 14.5
    var chestR: Float = 13.5, eyeOpen: Float = 1, mouth: Float = 0, tuck: Float = 0

    static func blend(_ a: Pose, _ b: Pose, _ t: Float) -> Pose {
        var r = a
        withUnsafeMutableBytes(of: &r) { rp in
            withUnsafeBytes(of: b) { bp in
                let x = rp.bindMemory(to: Float.self), y = bp.bindMemory(to: Float.self)
                for i in 0..<x.count { x[i] += (y[i] - x[i]) * t }
            }
        }
        return r
    }
}

enum EyeMode: Float { case open = 0, happy = 1, closed = 2, dizzy = 3 }

/// Turns "what the cat is doing" into a pose, blending smoothly between moves.
final class Animator {
    private(set) var act = Act.idle
    private(set) var t: Float = 0
    private(set) var time: Float = 0
    private(set) var pose = Pose()
    var heading: Float = -2.3        // ground angle; 0 = right, -pi/2 = towards the viewer
    var phase: Float = 0             // walk cycle
    var gait: Float = 1.3            // cycles per second, set by the follower
    var held = false                 // button still down: keep the paw on the ground
    var rollAngle: Float = 0
    var rollSpeed: Float = 5
    var loudness: Float = 0.7
    private var blinkAt: Float = 2, twitchAt: Float = 3

    var finished: Bool { act.duration.map { t >= $0 } ?? false }

    func play(_ a: Act, restart: Bool = false) {
        guard a != act || restart else { return }
        act = a; t = 0
        if a == .roll { rollAngle = 0 }
    }
    func snap() { pose = target() }
    func seek(_ x: Float) { t = x; time = x; phase = x * gait; rollAngle = x * rollSpeed; snap() }

    func step(_ dt: Float) {
        time += dt
        let d = act.duration
        // While the button is held, freeze the tap at the moment of contact.
        if held, act == .leftPaw || act == .rightPaw || act == .bothPaws, t > 0.16 { t = 0.16 } else { t += dt }
        if let d, t > d { t = d }
        phase = frac(phase + gait * dt)
        if act == .roll { rollAngle += rollSpeed * dt }
        if time > blinkAt + 0.16 { blinkAt = time + .random(in: 1.8...4.5) }
        if time > twitchAt + 0.25 { twitchAt = time + .random(in: 2.5...6) }
        let rate: Float
        switch act {
        case .leftPaw, .rightPaw, .bothPaws: rate = 34
        case .walk, .run, .drag, .roll: rate = 24
        case .sleep, .sit, .loading: rate = 7
        default: rate = 13
        }
        // Whole-body rotations wrap, so unwind them before blending back.
        if act != .roll, abs(pose.rollY) > .pi { pose.rollY = wrapAngle(pose.rollY) }
        let goal = target()
        let keepRoll = act == .roll
        pose = Pose.blend(pose, goal, 1 - exp(-rate * dt))
        if keepRoll { pose.rollY = goal.rollY }
    }

    var eyes: EyeMode {
        switch act {
        case .sleep: return t > 0.8 ? .closed : .open
        case .purr, .meow: return .happy
        case .fall: return .dizzy
        case .wake: return t < 0.55 ? .closed : .open
        case .stretch: return t > 0.35 && t < 0.95 ? .closed : .open
        default: return .open
        }
    }
    /// Extra turn on top of the heading (spinning, turning while purring).
    var spin: Float {
        switch act {
        case .purr: return smooth(t / 2) * 2 * .pi
        case .fall: return smooth(t / 0.8) * 4 * .pi
        default: return 0
        }
    }

    private var viewSide: Float { cos(heading) <= 0 ? 1 : -1 }
    private func foot(_ p: Float, _ amp: Float, _ lift: Float) -> V3 {
        let p = frac(p)
        if p < 0.55 { return V3(amp * (1 - 2 * p / 0.55), 0, 0) }
        let q = (p - 0.55) / 0.45
        return V3(amp * (-1 + 2 * smooth(q)), 0, lift * sin(.pi * q))
    }

    private func target() -> Pose {
        var p = Pose()
        let breathe = sin(time * 2.4)
        switch act {
        case .idle, .purr, .meow, .leftPaw, .rightPaw, .bothPaws:
            p.head.z += breathe * 0.7; p.chest.z += breathe * 0.4
            p.tailUp += sin(time * 1.7) * 0.14; p.tailCurl += sin(time * 1.7 - 0.9) * 0.1; p.tailSide = sin(time * 1.1) * 0.3
        case .walk: walk(&p)
        case .run: run(&p)
        case .sit: sit(&p)
        case .loading:
            sit(&p)
            p.headRoll = sin(time * 2.6) * 0.2; p.head.y = -sin(time * 2.6) * 2.5
        case .sleep:
            if t < 0.45 { sit(&p) } else { loaf(&p) }
        case .wake:
            if t < 0.12 { loaf(&p) } else if t < 0.65 { bow(&p) }
        case .stretch: if t < 1.1 { bow(&p); p.tailUp += sin(time * 6) * 0.1 }
        case .drag:
            walk(&p)
            let hl = p.hl, hr = p.hr
            bow(&p)
            p.hl = hl; p.hr = hr
            p.hip = V3(-13, 0, 35); p.chest = V3(15, 0, 24); p.head = V3(25, 0, 41)
            p.fl = V3(32, 5, 7); p.fr = V3(32, -5, 7)
        case .roll:
            p.hip = V3(-6, 0, 21); p.chest = V3(6, 0, 23); p.head = V3(9, 0, 27); p.hipR = 18.5; p.chestR = 18
            p.fl = V3(12, 5, 11); p.fr = V3(12, -5, 11); p.hl = V3(3, 7, 7); p.hr = V3(3, -7, 7)
            p.headPitch = -0.7; p.earBack = 0.8; p.tuck = 1; p.tailBase = V3(-13, 0, -4); p.tailUp = -1.2; p.tailCurl = 0.62
            p.rollY = rollAngle
        case .fall:
            p.tailUp = 0.5
            if t < 0.8 {
                run(&p); p.head.z += 4
            } else if t < 2.15 {
                let k = sin(time * 9) * 1.5
                p.rollX = .pi * 0.9; p.lift = 2
                p.hip = V3(-16, 0, 33); p.chest = V3(12, 0, 34); p.head = V3(34, 0, 37); p.headPitch = -0.85; p.headYaw = 0.35 * viewSide
                p.fl = V3(14 + k, 8, 1); p.fr = V3(10 - k, -8, 1); p.hl = V3(-20 - k, 8, 1); p.hr = V3(-16 + k, -8, 1)
                p.tailUp = 0; p.tailCurl = 0.02
            } else { loaf(&p); p.head.z += 8 }
        }

        switch act {
        case .leftPaw, .rightPaw, .bothPaws:
            let both = act == .bothPaws, hit: Float = 0.07
            if t < hit {                                   // lift the paw
                let up = V3(25, 0, 32)
                if both { p.lift = 9; p.fl = up + V3(4, 6, -6); p.fr = up + V3(4, -6, -6); p.chest.z += 6; p.head += V3(0, 0, 5) }
                else {
                    p.chest += V3(0, 0, 4); p.head += V3(-2, 0, 4)
                    if act == .leftPaw { p.fl = up + V3(0, 7, 0) } else { p.fr = up + V3(0, -7, 0) }
                }
            } else if t < 0.3 {                            // and slap it down on the pointer
                p.chest = V3(16, 0, 26); p.head = V3(28, 0, 45); p.headPitch = 0.05
                if both || act == .leftPaw { p.fl = V3(32, 4, 5) }
                if both || act == .rightPaw { p.fr = V3(32, -4, 5) }
                p.tailUp = 1.5
            }
        case .meow:
            let k = smooth(t / 0.12) * (1 - smooth((t - 0.8) / 0.25))
            p.headPitch = 0.24 + 0.3 * k; p.head.z += 3 * k; p.mouth = k; p.earBack = 0.35 * k
        case .purr:
            p.head.y = sin(time * 40) * 0.5; p.hip.y = -sin(time * 40) * 0.5; p.headPitch = 0.22
            let f = phase * 1
            p.fl += foot(f, 3, 4); p.hr += foot(f, 3, 4); p.fr += foot(f + 0.5, 3, 4); p.hl += foot(f + 0.5, 3, 4)
        default: break
        }

        // At rest, look towards the person at the screen, and keep the resting tail on the visible side.
        let look = wrapAngle(-.pi / 2 - heading)
        switch act {
        case .sit, .loading, .sleep: p.headYaw = max(-0.5, min(0.5, look)); p.tailSide *= viewSide; p.tailSideCurl *= viewSide
        case .idle: p.headYaw = max(-0.25, min(0.25, look))
        default: break
        }
        if [.idle, .sit, .walk, .loading].contains(act) {
            if time > blinkAt { p.eyeOpen = 0 }
            if time > twitchAt { p.earBack += 0.3 }
        }
        return p
    }

    private func walk(_ p: inout Pose) {
        let a: Float = 9, w = phase * 2 * .pi
        p.fl += foot(phase, a, 8); p.hr += foot(phase + 0.08, a, 7); p.fr += foot(phase + 0.5, a, 8); p.hl += foot(phase + 0.58, a, 7)
        let bob = sin(w * 2) * 1.1
        p.hip.z += bob; p.chest.z -= bob * 0.6; p.head.z -= bob * 0.5; p.head.x += sin(w * 2 + 0.6) * 0.9
        p.hip.y = sin(w) * 1.2; p.chest.y = -sin(w) * 1
        p.tailUp = 1.2 + sin(w) * 0.12; p.tailSide = sin(w) * 0.35; p.tailCurl = 0.13
    }
    private func run(_ p: inout Pose) {
        let w = phase * 2 * .pi, s = sin(w), c = cos(w)
        p.hip = V3(-18 - s * 4, 0, 29 + c * 4); p.chest = V3(12 + s * 4, 0, 30 - c * 3); p.head = V3(27 + s * 3, 0, 50 - c * 2.5)
        p.lift = max(0, s) * 7
        p.fl = V3(14 + s * 20, 6, 5 + max(0, c) * 9); p.fr = V3(14 + sin(w - 0.5) * 20, -6, 5 + max(0, cos(w - 0.5)) * 9)
        p.hl = V3(-17 - s * 19, 6.5, 5 + max(0, -c) * 7); p.hr = V3(-17 - sin(w - 0.4) * 19, -6.5, 5 + max(0, -cos(w - 0.4)) * 7)
        p.tailUp = 0.5 + c * 0.25; p.tailCurl = 0.05 + s * 0.07; p.earBack = 0.35; p.hipR = 13.5; p.chestR = 12.5
    }
    private func sit(_ p: inout Pose) {
        let b = sin(time * 2.1)
        p.hip = V3(-8, 0, 17); p.chest = V3(4, 0, 38 + b * 0.5); p.head = V3(9, 0, 63 + b * 0.8); p.hipR = 18.5 + b * 0.2; p.chestR = 13.5
        p.fl = V3(12, 5, 5); p.fr = V3(12, -5, 5); p.hl = V3(5, 11, 5); p.hr = V3(5, -11, 5)
        p.tailBase = V3(-13, 0, -10); p.tailUp = -0.08 + max(0, sin(time * 1.3)) * 0.12; p.tailCurl = 0.05
        p.tailSide = 0.75 + sin(time * 0.9) * 0.15; p.tailSideCurl = 0.03
    }
    private func loaf(_ p: inout Pose) {
        let b = sin(time * 1.6)
        p.hip = V3(-12, 0, 15 + b * 0.5); p.chest = V3(6, 0, 14); p.head = V3(17, 3, 20 + b * 0.5); p.hipR = 16 + b * 0.5; p.chestR = 14
        p.fl = V3(14, 7, 5); p.fr = V3(14, -7, 5); p.hl = V3(-6, 11, 5); p.hr = V3(-6, -11, 5)
        p.headPitch = 0.1; p.headRoll = 0.13; p.tailBase = V3(-13, 0, -9); p.tailUp = 0; p.tailCurl = 0; p.tailSide = 1; p.tailSideCurl = 0.42
    }
    private func bow(_ p: inout Pose) {
        p.hip = V3(-14, 0, 37); p.chest = V3(15, 0, 19); p.head = V3(24, 0, 34); p.headPitch = 0.2
        p.fl = V3(35, 6, 5); p.fr = V3(35, -6, 5); p.tailUp = 1.55; p.tailCurl = 0.06
    }
}
