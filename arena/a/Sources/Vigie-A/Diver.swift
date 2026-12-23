import CoreGraphics
import VigieCore

enum Act: Hashable {
    case swim, torch, scooter, net, slate, conduct
    case wave(Int)
    case present, rest, fogged

    var isUpright: Bool {
        switch self {
        case .swim, .torch, .scooter, .net: false
        default: true
        }
    }

    var staysPut: Bool { isUpright }

    init(_ state: SessionState, kind: String?, urgency: Int) {
        switch state {
        case .needsYou: self = .wave(urgency)
        case .unread: self = .present
        case .idle: self = .rest
        case .unknown: self = .fogged
        case .working:
            switch kind {
            case "read": self = .torch
            case "write": self = .slate
            case "run": self = .scooter
            case "web": self = .net
            case "delegate": self = .conduct
            default: self = .swim
            }
        }
    }
}

struct Outfit {
    let suit: Tint
    let accent: Tint
    let skin: Tint
    let hair: Tint
    let headgear: Headgear
    let find: Find
    let isHardHat: Bool
    let metal: Tint

    private static let teams: [(Int, Int)] = [
        (0x1d3f52, 0xf6c22f), (0x96303f, 0xf6e3c3), (0x0d6f73, 0xff8f86), (0x5440a0, 0x93e6bd),
        (0x2f6340, 0xd5e65c), (0x2566b4, 0xeef5fa), (0x6b4534, 0x62d6d6), (0x2a2a33, 0xf78fb6),
    ]
    private static let skins = [0xf3cba8, 0xdba47c, 0xb97a50, 0x8a5636, 0xf0b795]
    private static let hairs = [0x3a2418, 0x15100f, 0xb5642a, 0x17110f, 0xe2b04a]

    init(_ role: Role) {
        let team = Self.teams[role.team % Self.teams.count]
        suit = Tint(team.0)
        accent = Tint(team.1)
        skin = Tint(Self.skins[role.skin % 5])
        hair = Tint(Self.hairs[role.skin % 5])
        headgear = role.headgear
        find = role.find
        isHardHat = role.agent == .codex
        metal = Tint([0xc98238, 0xd9a93f, 0x9fb0b5, 0x5fa58f][role.headgear.rawValue % 4])
    }
}

private let ink = Tint(0x0b1f29)
private let steel = Tint(0xaebfc4)
private let glass = Tint(0xdcf5f4)
private let cream = Tint(0xfdfaf0)
private let signal = Tint(0xff5a1f)

private enum Eyes { case open, wide, shut, happy, fogged }

private struct Face {
    var eyes = Eyes.open
    var turn: CGFloat = 0
    var gaze = CGPoint.zero
    var tilt: CGFloat = 0
}

// Units are drawing units; y is up; the origin is the diver's hip.
struct DiverArt {
    let outfit: Outfit
    let act: Act
    static let scale: CGFloat = 0.71

    var canvas: CGRect {
        switch act {
        case .wave: CGRect(x: -34, y: -40, width: 80, height: 136)
        case .present: CGRect(x: -34, y: -40, width: 68, height: 120)
        case _ where act.isUpright: CGRect(x: -36, y: -40, width: 72, height: 98)
        default: CGRect(x: -50, y: -28, width: 132, height: 62)
        }
    }

    var mouth: CGPoint { act.isUpright ? p(4, 20) : p(35, 2) }

    func sketch(_ phase: CGFloat, blink: Bool = false, glance: CGFloat = 0) -> Sketch {
        var s = Sketch()
        let turn = phase * 2 * .pi
        switch act {
        case .swim, .torch, .scooter, .net: swimmer(&s, turn)
        case .slate: writer(&s, phase, turn)
        case .conduct: conductor(&s, turn)
        case .wave(let level): waver(&s, turn, level: level, blink: blink)
        case .present: presenter(&s, turn)
        case .rest: buddha(&s, blink: blink, glance: glance)
        case .fogged: fogged(&s, turn)
        }
        return s
    }

    // MARK: Swimming

    private func swimmer(_ s: inout Sketch, _ t: CGFloat) {
        let effort: CGFloat = act == .scooter ? 0.3 : 1
        flutter(&s, t + .pi, effort, far: true)
        let hands: CGPoint
        switch act {
        case .torch: hands = p(35, -9)
        case .scooter: hands = p(41, -6)
        case .net: hands = p(37, -11)
        default: hands = p(29, -12)
        }
        s.tube(p(17, 0), p(20, -12), p(hands.x - 3, hands.y - 1), 6, outfit.suit.shade)
        flutter(&s, t, effort, far: false)

        if !outfit.isHardHat {
            s.placed(at: p(6, 11.5), turn: 0.1) { s in
                s.tube(p(11, 0), nil, p(15, 0), 3.4, steel)
                s.box(p(0, 0), 25, 10.5, radius: 5.2, outfit.accent)
                s.box(p(-1, 2.4), 17, 2, radius: 1, outfit.accent.light, rim: false)
                s.box(p(-1, -3.2), 22, 2.4, radius: 1.2, outfit.accent.shade, rim: false)
                s.box(p(-3, 0), 2.4, 10.5, radius: 0.6, ink, rim: false)
            }
        }
        s.blob([p(-9, 4), p(4, 9.5), p(20, 11), p(27, 5), p(21, -6), p(8, -7.5), p(-8, -5)], outfit.suit)
        s.tube(p(6, 7.6), p(9, 0), p(6, -5.6), 2.3, outfit.accent, rim: false)

        if outfit.isHardHat { s.tube(p(17, 11), p(21, 3), p(18, -6), 6, outfit.metal.shade) }
        if act == .scooter { scooter(&s, t) }
        if act == .torch { torch(&s, t, hands) }
        head(
            &s, p(28, 9), Face(turn: 3.4, gaze: p(0.9, act == .torch ? -0.8 : 0), tilt: 0.06 + 0.03 * sin(t)),
            t)
        if act == .net { net(&s, t, hands) }
        s.tube(p(16, -1), p(20, -13), hands, 6.2, outfit.suit)
        glove(&s, hands)
    }

    private func flutter(_ s: inout Sketch, _ t: CGFloat, _ effort: CGFloat, far: Bool) {
        let swing = sin(t) * effort
        let late = sin(t - 0.9) * effort
        let ankle = p(-26, swing * 8.5 - 1)
        fin(&s, ankle, .pi + swing * 0.18 + late * -0.42, bend: late * 5, far: far)
        s.tube(
            p(-4, 0), p(-15, swing * 1 + (cos(t) * effort - 0.4) * 3), ankle, 7.8,
            far ? outfit.suit.shade : outfit.suit)
        s.tube(
            p(ankle.x + 2.5, ankle.y - 3), nil, p(ankle.x + 2.5, ankle.y + 3), 1.8, outfit.accent, rim: false)
    }

    private func fin(_ s: inout Sketch, _ at: CGPoint, _ angle: CGFloat, bend: CGFloat, far: Bool = false) {
        if outfit.isHardHat { return boot(&s, at, angle, far) }
        s.placed(at: at, turn: angle) { s in
            let tint = far ? outfit.accent.shade : outfit.accent
            let path = CGMutablePath()
            path.move(to: p(-3, 3.2))
            path.addQuadCurve(to: p(18, 5.6 + bend), control: p(8, 3.4))
            path.addQuadCurve(to: p(19, -5.4 + bend), control: p(21.5, bend))
            path.addQuadCurve(to: p(-3, -3.2), control: p(8, -3.4))
            path.closeSubpath()
            s.add(path, tint)
            for y in [2.0, -2.0] as [CGFloat] {
                s.tube(p(5, y * 0.7), p(10, y), p(15.5, y * 1.2 + bend * 0.85), 1, tint.shade, rim: false)
            }
        }
    }

    private func boot(_ s: inout Sketch, _ at: CGPoint, _ angle: CGFloat, _ far: Bool) {
        let leather = far ? Tint(0x7a4a2a).shade : Tint(0x7a4a2a)
        s.placed(at: at, turn: angle) { s in
            s.box(p(3.5, 0), 12, 10, radius: 3, leather)
            s.box(p(10, 0), 5, 14, radius: 2, Tint(0x77868c))
            s.tube(p(4, -4), nil, p(4, 4), 1.6, outfit.accent, rim: false)
        }
    }

    private func torch(_ s: inout Sketch, _ t: CGFloat, _ hand: CGPoint) {
        s.placed(at: hand, turn: -0.12 + 0.16 * sin(t)) { s in
            s.polygon(
                [p(9, 2.5), p(39, 13), p(43, 0), p(39, -13), p(9, -2.5)], Tint(0xffdf5e, 0.42), rim: false)
            s.polygon([p(9, 2), p(33, 7), p(35, 0), p(33, -7), p(9, -2)], Tint(0xfff0a0, 0.75), rim: false)
            s.box(p(3, 0), 11, 5, radius: 2, ink)
            s.box(p(8.6, 0), 3.4, 7.6, radius: 1.4, steel)
        }
    }

    private func scooter(_ s: inout Sketch, _ t: CGFloat) {
        s.placed(at: p(53, -7 + 0.5 * sin(t)), turn: 0.03 * sin(t)) { s in
            let blade = 6.5 * abs(cos(t))
            s.tube(p(-13, -blade), nil, p(-13, blade), 2.4, steel)
            s.blob(
                [p(-13, 6.5), p(4, 8.5), p(17, 6.5), p(20, 0), p(17, -6.5), p(4, -8.5), p(-13, -6.5)],
                outfit.accent)
            s.tube(p(-2, 6.6), p(1, 0), p(-2, -6.6), 3, ink, rim: false)
            s.tube(p(4, 3.6), nil, p(10, 3), 1.8, outfit.accent.light, rim: false)
            s.ellipse(p(14.4, 0), 2.6, 3.4, glass, rim: false)
            s.tube(p(-12, 4), nil, p(-5, 5.5), 2.6, ink)
        }
    }

    private func net(_ s: inout Sketch, _ t: CGFloat, _ hand: CGPoint) {
        s.placed(at: hand, turn: 0.24 + 0.24 * sin(t)) { s in
            let lag = 3 * cos(t)
            s.tube(p(-11, 0), nil, p(20, 0), 2.6, Tint(0xc98a4b))
            s.blob([p(27, 11), p(14, 13 + lag), p(6, 6 + lag), p(13, -8), p(27, -9)], Tint(0xe9f6f5, 0.85))
            for y in [-4.0, 1.0, 6.0] as [CGFloat] {
                s.tube(p(11, y * 0.7 + 1 + lag * 0.6), nil, p(26, y), 0.9, Tint(0x4c8790), rim: false)
            }
            for x in [14.0, 19.0] as [CGFloat] {
                s.tube(p(x, -6), p(x - 2, 1), p(x, 9 + lag * 0.4), 0.9, Tint(0x4c8790), rim: false)
            }
            s.tube(p(25, -9.5), p(30, 0), p(25, 11), 2.4, ink)
        }
    }

    // MARK: Upright

    private func torso(_ s: inout Sketch, tank: Bool = true) {
        if tank, !outfit.isHardHat {
            s.placed(at: p(-9, 9), turn: 0.14) { s in
                s.box(p(0, 14), 3.4, 5, radius: 1.2, steel)
                s.box(p(0, 0), 10, 25, radius: 5, outfit.accent)
                s.box(p(-2.6, 0), 1.8, 18, radius: 0.9, outfit.accent.light, rim: false)
            }
        }
        s.blob([p(-9.5, 19), p(9.5, 19), p(10, 9), p(7.5, -4), p(-7.5, -4), p(-10, 9)], outfit.suit)
        s.tube(p(-5, 16), p(-5.5, 8), p(-5, 1), 2.2, outfit.accent, rim: false)
        s.tube(p(5, 16), p(5.5, 8), p(5, 1), 2.2, outfit.accent, rim: false)
        s.tube(p(-6.6, 1), nil, p(6.6, 1), 2.6, ink, rim: false)
        s.box(p(0, 1), 3.6, 3, radius: 0.8, steel, rim: false)
        guard outfit.isHardHat else { return }
        s.blob([p(-12, 19), p(12, 19), p(11, 12), p(0, 9), p(-11, 12)], outfit.metal.shade)
        for x in [-6.5, 0, 6.5] as [CGFloat] {
            s.ellipse(p(x, 13.4), 1.1, 1.1, outfit.metal.light, rim: false)
        }
    }

    private func leg(
        _ s: inout Sketch, _ side: CGFloat, _ ankle: CGPoint, _ angle: CGFloat, bend: CGFloat = 0
    ) {
        fin(&s, ankle, angle, bend: bend, far: false)
        s.tube(p(side * 3.8, -1), p(side * 6.4, -7), ankle, 7.4, side < 0 ? outfit.suit.shade : outfit.suit)
    }

    private func treading(_ s: inout Sketch, _ t: CGFloat, _ amount: CGFloat = 1) {
        let a = sin(t) * amount
        let b = sin(t - 0.9) * amount
        leg(&s, -1, p(-5.5 + a, -15 + a * 1.4), -.pi / 2 - 0.42 + b * 0.14, bend: b * 1.6)
        leg(&s, 1, p(5.5 + a, -15 - a * 1.4), -.pi / 2 + 0.42 + b * 0.14, bend: b * 1.6)
    }

    private func arm(
        _ s: inout Sketch, _ side: CGFloat, elbow: CGPoint, hand: CGPoint, open: Bool = false,
        lean: CGFloat = 0
    ) {
        let tint = side < 0 ? outfit.suit.shade : outfit.suit
        s.tube(p(side * 8, 15), nil, elbow, 6.2, tint)
        s.tube(elbow, nil, hand, 5.6, tint)
        if open { palm(&s, hand, lean) } else { glove(&s, hand) }
    }

    private func glove(_ s: inout Sketch, _ at: CGPoint) { s.ellipse(at, 3.7, 3.5, outfit.accent) }

    private func palm(_ s: inout Sketch, _ at: CGPoint, _ angle: CGFloat) {
        s.placed(at: at, turn: angle) { s in
            for (x, reach) in [(-2.7, 6.2), (0, 7.4), (2.7, 6.2)] as [(CGFloat, CGFloat)] {
                s.tube(p(x * 0.8, 1), nil, p(x * 1.25, reach), 2.5, outfit.accent)
            }
            s.tube(p(-1, 0), nil, p(-5.6, 1.8), 2.4, outfit.accent)
            s.ellipse(p(0, 1), 4, 3.7, outfit.accent)
        }
    }

    private func waver(_ s: inout Sketch, _ t: CGFloat, level: Int, blink: Bool) {
        treading(&s, t, 0.8)
        let fill = [0.62, 0.82, 1][min(level, 2)] as CGFloat
        let line = p(-15, 27)
        s.placed(at: p(-19, 45), turn: 0.05 + 0.035 * sin(t)) { s in
            s.tube(p(4, -19), nil, p(0, 0), 1.3, cream)
            buoy(&s, height: 44 * fill, half: 5.2 + 2.6 * fill)
        }
        torso(&s)
        arm(&s, -1, elbow: p(-16, 13), hand: line)
        let sweep = 0.5 - 0.5 * sin(t)
        let elbow = p(19, 18)
        head(&s, p(0, 28), Face(eyes: blink ? .shut : .wide, turn: 0.8, tilt: -0.05 - 0.05 * sin(t)), t)
        let hand = polar(elbow, .pi / 2 - sweep, 13 + CGFloat(level))
        arm(&s, 1, elbow: elbow, hand: hand, open: true, lean: -sweep)
    }

    private func buoy(_ s: inout Sketch, height h: CGFloat, half w: CGFloat) {
        let tube = CGMutablePath()
        tube.move(to: p(-w * 0.45, 0))
        tube.addQuadCurve(to: p(-w, h * 0.26), control: p(-w, h * 0.08))
        tube.addLine(to: p(-w, h - w))
        tube.addQuadCurve(to: p(w, h - w), control: p(0, h + w * 0.9))
        tube.addLine(to: p(w, h * 0.26))
        tube.addQuadCurve(to: p(w * 0.45, 0), control: p(w, h * 0.08))
        tube.closeSubpath()
        s.add(tube, signal)
        s.tube(
            p(w * 0.62, h * 0.24), nil, p(w * 0.62, h - w), w * 0.5, signal.shade.mixed(signal, 0.55),
            rim: false)
        s.tube(p(-w * 0.45, h * 0.3), nil, p(-w * 0.45, h - w * 0.9), w * 0.28, signal.light, rim: false)
        s.box(p(0, h * 0.72), w * 2, 5, radius: 0, cream, rim: false)
        s.tube(p(-w * 0.3, 0), nil, p(w * 0.3, 0), 2.6, ink)
    }

    private func presenter(_ s: inout Sketch, _ t: CGFloat) {
        treading(&s, t, 1)
        torso(&s)
        let lift = 1.3 * sin(t)
        let tilt = 0.05 * sin(t)
        s.placed(at: p(0, 52 + lift), turn: tilt) { s in treasure(&s) }
        head(&s, p(0, 25), Face(eyes: .happy, tilt: tilt), t)
        for side in [-1, 1] as [CGFloat] {
            arm(&s, side, elbow: p(side * 17, 27), hand: p(side * 10.5, 45 + lift))
        }
    }

    private func treasure(_ s: inout Sketch) {
        switch outfit.find {
        case .amphora:
            let clay = Tint(0xd98a4e)
            s.placed(at: p(0, 0), turn: 1.35) { s in
                s.tube(p(4, 5), p(12, 9), p(11, 2), 2.2, clay.shade)
                s.tube(p(4, -5), p(12, -9), p(11, -2), 2.2, clay.shade)
                s.blob([p(9, 3), p(3, 9.5), p(-9, 6), p(-14, 0), p(-9, -6), p(3, -9.5), p(9, -3)], clay)
                s.box(p(10.5, 0), 6, 5, radius: 1, clay)
                s.box(p(13.4, 0), 2.6, 8, radius: 1.2, clay)
                s.tube(p(0.5, 5.4), p(2, 0), p(0.5, -5.4), 1.8, clay.shade, rim: false)
                s.tube(p(-4, 4.6), p(-3, 0), p(-4, -4.6), 1.2, clay.shade, rim: false)
            }
        case .starfish:
            let star = Tint(0xe0457b)
            s.placed(at: p(0, 1)) { s in
                var ring: [CGPoint] = []
                for i in 0..<5 {
                    let a = .pi / 2 + CGFloat(i) * 2 * .pi / 5
                    ring.append(contentsOf: [polar(.zero, a - 0.13, 13.5), polar(.zero, a + 0.13, 13.5)])
                    ring.append(polar(.zero, a + .pi / 5, 3.6))
                }
                s.blob(ring, star)
                for i in 0..<5 {
                    s.ellipse(
                        polar(.zero, .pi / 2 + CGFloat(i) * 2 * .pi / 5, 5.4), 1, 1, star.light, rim: false)
                }
            }
        case .pearl:
            let shell = Tint(0xb58bd8)
            s.blob([p(-12, 1), p(-11, 11), p(0, 16), p(11, 11), p(12, 1), p(0, -1)], shell)
            for x in [-6.0, 0, 6] as [CGFloat] {
                s.tube(p(x * 0.5, 2), nil, p(x * 1.05, 11), 1.2, shell.shade, rim: false)
            }
            s.blob([p(-13, 2), p(13, 2), p(9, -7), p(-9, -7)], shell.shade)
            s.ellipse(p(0, 2.6), 4.6, 4.6, cream)
            s.ellipse(p(-1.4, 4), 1.4, 1.4, Tint(0xffffff), rim: false)
        case .chest:
            let wood = Tint(0xa5642f)
            s.ellipse(p(-4, 5), 3.6, 3.6, Tint(0xffd23e))
            s.ellipse(p(3, 6), 3.6, 3.6, Tint(0xffd23e))
            s.ellipse(p(3, 6), 1.7, 1.7, Tint(0xd99a14), rim: false)
            s.placed(at: p(-9, 5), turn: 0.42) { s in
                s.box(p(10, 5), 21, 7, radius: 3, wood)
                s.box(p(10, 2.4), 21, 2, radius: 0.6, Tint(0xf0b93a), rim: false)
            }
            s.box(p(0, -1.5), 22, 11, radius: 1.8, wood)
            s.box(p(0, 2.8), 22, 2.2, radius: 0.6, Tint(0xf0b93a), rim: false)
            s.box(p(0, 0), 4.6, 5.4, radius: 1, Tint(0xf0b93a), rim: false)
        }
    }

    private func buddha(_ s: inout Sketch, blink: Bool, glance: CGFloat) {
        fin(&s, p(-12, -10), .pi + 0.32, bend: 1)
        fin(&s, p(12, -10), -0.32, bend: -1)
        torso(&s)
        s.tube(p(-4, -2), p(-19, -1), p(9, -11), 7.6, outfit.suit.shade)
        s.tube(p(4, -2), p(19, -1), p(-9, -11), 7.6, outfit.suit)
        head(
            &s, p(0, 28),
            Face(eyes: blink ? .shut : .open, turn: glance * 1.6, gaze: p(glance, 0.2), tilt: -glance * 0.05),
            0)
        folded(&s, p(-8.5, 15), p(-16, 4), p(6, 6.6), glove: p(8.4, 8.6))
        folded(&s, p(8.5, 15), p(16, 3), p(-6, 9), glove: p(-8.6, 9.6))
    }

    private func folded(
        _ s: inout Sketch, _ shoulder: CGPoint, _ elbow: CGPoint, _ wrist: CGPoint, glove at: CGPoint
    ) {
        s.tube(shoulder, elbow, wrist, 8, outfit.suit.shade.shade, rim: false)
        glove(&s, at)
        s.tube(shoulder, elbow, wrist, 5.8, outfit.suit.mixed(Tint(0xffffff), 0.16))
    }

    private func fogged(_ s: inout Sketch, _ t: CGFloat) {
        treading(&s, t, 0.6)
        torso(&s)
        let drift = sin(t)
        head(&s, p(0, 28), Face(eyes: .fogged, tilt: 0.05 * drift), t)
        arm(&s, -1, elbow: p(-15, 9), hand: p(-18, 1 + drift))
        arm(&s, 1, elbow: p(15, 9), hand: p(18, 1 + drift))
    }

    private func writer(_ s: inout Sketch, _ phase: CGFloat, _ t: CGFloat) {
        treading(&s, t, 0.9)
        torso(&s)
        head(&s, p(0, 28), Face(turn: 1.6, gaze: p(0.7, -1.5), tilt: -0.09), t)
        let scribble = phase * 3
        let row = Int(scribble) % 3
        let along = scribble - CGFloat(Int(scribble))
        s.tube(p(-8, 15), p(-14, 6), p(-6, 3), 6, outfit.suit.shade)
        s.placed(at: p(7, 6), turn: -0.14) { s in
            s.box(p(0, 0), 23, 18, radius: 2.4, cream)
            s.box(p(0, 8), 23, 2.6, radius: 1, steel, rim: false)
            for line in 0...row {
                let end = line == row ? -8 + 15 * along : [7, 4, 6][line]
                s.tube(
                    p(-8, 3.6 - CGFloat(line) * 4.4), nil, p(end, 3.6 - CGFloat(line) * 4.4), 1.7, ink,
                    rim: false)
            }
            let tip = p(-8 + 15 * along, 3.6 - CGFloat(row) * 4.4)
            s.tube(tip, nil, p(tip.x + 6, tip.y + 6.5), 2.4, Tint(0xf4b22c))
            s.tube(p(tip.x + 14, tip.y - 1), nil, p(tip.x + 6, tip.y + 3), 5.8, outfit.suit)
            s.ellipse(p(tip.x + 5, tip.y + 3.4), 3.6, 3.4, outfit.accent)
        }
        glove(&s, p(-6, 2))
    }

    private func conductor(_ s: inout Sketch, _ t: CGFloat) {
        treading(&s, t, 1)
        torso(&s)
        let beat = sin(t)
        head(&s, p(0, 28), Face(turn: 1.4 * beat, gaze: p(beat * 0.9, 0.3), tilt: -0.08 * beat), t)
        let left = p(-20 - 2 * beat, 20 - 7 * beat)
        let right = p(20 - 2 * beat, 20 + 7 * beat)
        arm(&s, -1, elbow: p(-16, 11), hand: left, open: true, lean: 0.5 - 0.3 * beat)
        s.tube(right, nil, polar(right, 1.15 + 0.5 * beat, 14), 1.8, Tint(0xc98a4b))
        arm(&s, 1, elbow: p(16, 11), hand: right)
    }

    // MARK: Head

    private func head(_ s: inout Sketch, _ at: CGPoint, _ face: Face, _ t: CGFloat) {
        s.placed(at: at, turn: face.tilt) { s in
            let x = face.turn
            if outfit.isHardHat { return helmet(&s, x, face, t) }
            hairBehind(&s, x, t)
            let wearsHood = outfit.headgear == .hood || outfit.headgear == .crest
            let shell = wearsHood ? outfit.suit : outfit.headgear == .mohawk ? outfit.skin : outfit.hair
            s.ellipse(p(0, 0), 12.4, 11.8, shell)
            s.ellipse(p(x, -2.4), 9.6 - abs(x) * 0.25, 9, outfit.skin, rim: false)
            if outfit.headgear == .beard {
                s.blob(
                    [p(x - 10, -2), p(x - 9, -11), p(x, -17), p(x + 9, -11), p(x + 10, -2), p(x, -5)],
                    outfit.hair)
            }
            s.tube(p(-11.6, 0.6), p(x, 2), p(11.6, 0.6), 2.6, ink, rim: false)
            mask(&s, p(x * 1.25, 0.6), face)
            headgearInFront(&s, x)
            let lips = p(x * 1.3, -7.8)
            s.tube(lips, p(x + 11, -12), p(10.5, -4), 1.8, ink, rim: false)
            s.box(lips, 8, 5.6, radius: 2.4, ink, rim: false)
            s.ellipse(lips, 1.9, 1.7, outfit.accent, rim: false)
        }
    }

    private func helmet(_ s: inout Sketch, _ x: CGFloat, _ face: Face, _ t: CGFloat) {
        let metal = outfit.metal
        s.tube(p(-9, 7), p(-25, 9 + sin(t)), p(-15, -12), 2.8, Tint(0x3a4c55))
        if [.mohawk, .crest].contains(outfit.headgear) {
            s.placed(at: p(0, 3)) { s in hairBehind(&s, x, t) }
        } else if outfit.headgear != .beanie {
            s.box(p(-x * 0.5, 14.6), 7, 5, radius: 1.6, metal.shade)
        }
        s.ellipse(p(0, 0.5), 14.4, 14, metal)
        s.tube(p(-10, 4), p(-8, 10.6), p(-2, 11.6), 2, metal.light, rim: false)
        s.ellipse(p(-12.2 + x * 0.6, -1), 2.6, 4, metal.shade, rim: false)
        if x < 2 { s.ellipse(p(12.2, -1), 2.6, 4, metal.shade, rim: false) }
        s.placed(at: p(x * 1.1, -1)) { s in
            s.ellipse(p(0, 0), 10.2, 10, metal.shade, rim: false)
            for i in 0..<8 {
                s.ellipse(polar(.zero, CGFloat(i) * .pi / 4 + 0.39, 9), 0.9, 0.9, metal.light, rim: false)
            }
            let isFogged = face.eyes == .fogged
            s.ellipse(p(0, 0), 7.9, 7.7, ink, rim: false)
            s.ellipse(p(0, 0), 7, 6.8, isFogged ? Tint(0xaebdc1) : outfit.skin, rim: false)
            s.placed(at: p(0, isFogged ? 0 : 0.8), scale: isFogged ? 0.85 : 0.82) { s in eyes(&s, face) }
            if !isFogged {
                s.tube(
                    p(-1.8, -3.6), p(0, face.eyes == .happy ? -6.2 : -4.8), p(1.8, -3.6), 1.1, ink, rim: false
                )
            }
            s.tube(p(-5.4, 2.2), p(-4.2, 5), p(-1.4, 5.6), 1.2, Tint(0xffffff, 0.85), rim: false)
        }
        if outfit.headgear == .beanie { s.placed(at: p(0, 4)) { s in headgearInFront(&s, x) } }
    }

    private func mask(_ s: inout Sketch, _ at: CGPoint, _ face: Face) {
        s.placed(at: at) { s in
            s.box(p(0, 0), 20, 11.6, radius: 4.8, ink)
            s.box(p(0, 0), 16.8, 8.6, radius: 3.4, face.eyes == .fogged ? Tint(0xaebdc1) : glass, rim: false)
            eyes(&s, face)
        }
    }

    private func eyes(_ s: inout Sketch, _ face: Face) {
        let g = face.gaze
        switch face.eyes {
        case .open, .wide:
            let r: CGFloat = face.eyes == .wide ? 2.5 : 2.1
            for x in [-3.9, 3.9] as [CGFloat] {
                s.ellipse(p(x + g.x, g.y * 0.8), r, r * 1.12, ink, rim: false)
                s.ellipse(p(x + g.x + 0.7, g.y * 0.8 + 0.9), 0.75, 0.75, cream, rim: false)
            }
        case .shut:
            for x in [-3.9, 3.9] as [CGFloat] {
                s.tube(p(x - 1.9, -0.4), p(x, -1.4), p(x + 1.9, -0.4), 1.3, ink, rim: false)
            }
        case .happy:
            for x in [-3.9, 3.9] as [CGFloat] {
                s.tube(p(x - 2.2, -1.2), p(x, 3.4), p(x + 2.2, -1.2), 1.5, ink, rim: false)
            }
        case .fogged:
            s.tube(p(-6, 1.6), p(-2, 3), p(2, 1.4), 1.3, cream, rim: false)
            s.tube(p(-2, -1.6), p(2, -0.4), p(6, -1.8), 1.3, cream, rim: false)
        }
    }

    private func hairBehind(_ s: inout Sketch, _ x: CGFloat, _ t: CGFloat) {
        let sway = sin(t - 1)
        switch outfit.headgear {
        case .afro: s.ellipse(p(-x * 0.4, 4), 16.5, 14.5, outfit.hair)
        case .bun:
            s.ellipse(p(-x * 1.4, 13.6), 5.6, 5, outfit.hair)
            s.tube(p(-x * 1.4 - 2.6, 10.4), nil, p(-x * 1.4 + 2.6, 10.4), 2.2, outfit.accent)
        case .pony:
            s.tube(p(-8, 5), p(-20, 8 + sway * 2), p(-20, -6 + sway * 2.4), 5.4, outfit.hair)
            s.ellipse(p(-11.6, 6.4), 2.6, 2.6, outfit.accent)
        case .mohawk:
            for i in 0..<5 {
                let a = 0.95 + CGFloat(i) * 0.31
                s.placed(at: polar(p(-x * 0.5, 0), a, 10), turn: a) { s in
                    s.polygon(
                        [p(0, 3.4), p(8.4 - abs(CGFloat(i) - 2), 0.6 * sway), p(0, -3.4)], outfit.accent)
                }
            }
        case .crest:
            s.placed(at: p(-x * 0.8, 9)) { s in
                s.blob([p(8, 0), p(2, 8), p(-7, 13), p(-6, 5), p(-8, 0)], outfit.accent)
            }
        default: break
        }
    }

    private func headgearInFront(_ s: inout Sketch, _ x: CGFloat) {
        switch outfit.headgear {
        case .beanie:
            let wool = Tint(0xc92a3e)
            s.blob([p(-12, 5), p(-11, 13), p(-3, 18), p(5, 17), p(12, 11), p(12, 5)], wool)
            s.tube(p(-10.4, 6.6), p(0, 9.4), p(10.4, 6.6), 4.6, wool.light)
            s.ellipse(p(-1, 17.6), 3.4, 3.4, cream)
        case .hood: s.tube(p(x * 0.6, 7.6), nil, p(x * 0.2, 11), 3.6, outfit.accent, rim: false)
        case .bun, .pony, .beard:
            s.tube(p(x - 7.4, 6.8), p(x + 1, 10.4), p(x + 8, 5.6), 3.4, outfit.hair, rim: false)
        default: break
        }
    }
}

struct FishArt {
    let accent: Tint
    static let canvas = CGRect(x: -12, y: -8, width: 23, height: 16)

    func sketch(_ phase: CGFloat) -> Sketch {
        var s = Sketch()
        let flick = sin(phase * 2 * .pi)
        s.polygon(
            [p(-4, 0), p(-9.4, 4.4 + flick), p(-7.6, flick * 0.6), p(-9.4, -4.4 + flick)], accent.shade)
        s.blob([p(8.6, 0), p(4, 4.8), p(-3, 3.8), p(-7, 0), p(-3, -3.8), p(4, -4.8)], accent)
        s.tube(p(0.4, 2.6), p(-0.6, 0), p(0.4, -2.6), 1.7, ink, rim: false)
        s.tube(p(-3, 1.8), nil, p(-3, -1.8), 1.3, ink, rim: false)
        s.ellipse(p(4.3, 0.9), 1.15, 1.2, ink, rim: false)
        return s
    }
}
