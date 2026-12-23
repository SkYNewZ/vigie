import CoreGraphics
import VigieCore

enum Act: Hashable {
    case chart, slate, scooter, spyglass, conduct, hammer
    case wave(Int)
    case present, vigil, rest, fogged

    var isUpright: Bool { self != .scooter }

    // Points per second along the lane; nil for those who need a fixed spot to do their job.
    var pace: CGFloat? {
        switch self {
        case .scooter: 34
        case .chart, .spyglass: 9
        default: nil
        }
    }

    // Where the project badge hangs, in drawing units.
    var badge: CGPoint {
        switch self {
        case .chart: p(-25, -14)
        case .slate: p(-27, -5)
        case .scooter: p(-2, 9)
        case .hammer: p(-24.5, -5)
        case .rest: p(0, -14)
        case .vigil: p(-21, -1)
        default: p(-13, -5)
        }
    }

    init(_ state: SessionState, kind: String?, urgency: Int) {
        switch state {
        case .needsYou: self = .wave(urgency)
        case .unread: self = .present
        case .background: self = .vigil
        case .idle: self = .rest
        case .unknown: self = .fogged
        case .working:
            switch kind {
            case "read": self = .chart
            case "write": self = .slate
            case "run": self = .scooter
            case "web": self = .spyglass
            case "delegate": self = .conduct
            default: self = .hammer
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
    let agent: Agency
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
        agent = role.agent
        metal = Tint([0xc98238, 0xd9a93f, 0x9fb0b5, 0x5fa58f][role.headgear.rawValue % 4])
    }
}

private let ink = Tint(0x0b1f29)
private let steel = Tint(0xaebfc4)
private let glass = Tint(0xdcf5f4)
private let cream = Tint(0xfdfaf0)
private let signal = Tint(0xff5a1f)
private let pencil = Tint(0xffc02e)
private let wood = Tint(0xb9793f)
private let brass = Tint(0xe0a63a)
private let coral = Tint(0xff7d6e)

private enum Eyes { case open, wide, shut, peek, happy, fogged }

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

    var mouth: CGPoint {
        switch act {
        case .scooter: p(30, 2)
        case .rest: p(-14, 18)
        case .slate, .hammer, .vigil: p(-8, 20)
        default: p(4, 20)
        }
    }

    func sketch(_ phase: CGFloat, blink: Bool = false, peek: Bool = false) -> Sketch {
        var s = Sketch()
        let turn = phase * 2 * .pi
        switch act {
        case .scooter: s.placed(at: p(-4, 0), scale: 0.9) { s in swimmer(&s, phase, turn) }
        case .chart: reader(&s, turn)
        // Half-way, so that the still pose already has something on the slate.
        case .slate: writer(&s, (phase + 0.55).truncatingRemainder(dividingBy: 1), turn)
        case .spyglass: lookout(&s, turn)
        case .conduct: conductor(&s, turn)
        case .hammer: s.placed(at: p(1.5, 0)) { s in smith(&s, phase, turn) }
        case .wave(let level): waver(&s, turn, level: level, blink: blink)
        case .present: presenter(&s, turn)
        case .vigil: s.placed(at: p(2, 0)) { s in watchman(&s, phase, blink: blink) }
        case .rest: s.placed(at: .zero, scale: 0.92) { s in sleeper(&s, turn, peek: peek) }
        case .fogged: fogged(&s, turn)
        }
        return s
    }

    // MARK: Swimming

    private func swimmer(_ s: inout Sketch, _ phase: CGFloat, _ t: CGFloat) {
        wake(&s, phase)
        flutter(&s, t + .pi, 0.3, far: true)
        let hands = p(40, -4)
        s.tube(p(17, 0), p(22, -10), p(hands.x - 3, hands.y - 1), 6, outfit.suit.shade)
        flutter(&s, t, 0.3, far: false)

        switch outfit.agent {
        case .claude:
            s.placed(at: p(6, 11.5), turn: 0.1) { s in
                s.tube(p(11, 0), nil, p(15, 0), 3.4, steel)
                s.box(p(0, 0), 25, 10.5, radius: 5.2, outfit.accent)
                s.box(p(-1, 2.4), 17, 2, radius: 1, outfit.accent.light, rim: false)
                s.box(p(-1, -3.2), 22, 2.4, radius: 1.2, outfit.accent.shade, rim: false)
                s.box(p(-3, 0), 2.4, 10.5, radius: 0.6, ink, rim: false)
            }
        case .codex: break
        case .antigravity: s.placed(at: p(4, 10), turn: -.pi / 2 + 0.1) { s in jetPack(&s, 20) }
        }
        s.blob([p(-9, 4), p(4, 9.5), p(20, 11), p(27, 5), p(21, -6), p(8, -7.5), p(-8, -5)], outfit.suit)
        s.tube(p(6, 7.6), p(9, 0), p(6, -5.6), 2.3, outfit.accent, rim: false)

        if outfit.agent == .codex { s.tube(p(17, 11), p(21, 3), p(18, -6), 6, outfit.metal.shade) }
        scooter(&s, t)
        head(&s, p(26, 10), Face(turn: 3.4, gaze: p(0.9, 0), tilt: 0.06 + 0.03 * sin(t)), t)
        s.tube(p(16, -1), p(22, -12), hands, 6.2, outfit.suit)
        glove(&s, hands)
    }

    // The propeller blows a jet of foam under the diver and far behind his fins.
    private func wake(_ s: inout Sketch, _ phase: CGFloat) {
        let foam = Tint(0xe8fbff)
        for i in 0..<7 {
            let run = (CGFloat(i) + phase) / 7
            let size = 1.8 + 3.6 * sin(run * .pi)
            let side: CGFloat = i % 2 == 0 ? 3.4 : -3.4
            let at = p(26 - 98 * run, -13 + 6 * run + side * (0.4 + run))
            s.ellipse(at, size, size, foam)
            s.ellipse(at, size * 0.55, size * 0.55, Tint(0x9ddcea), rim: false)
        }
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
        switch outfit.agent {
        case .claude: break
        case .codex: return boot(&s, at, angle, far, upper: Tint(0x7a4a2a), sole: Tint(0x77868c))
        case .antigravity: return boot(&s, at, angle, far, upper: cream, sole: outfit.accent)
        }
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

    private func boot(
        _ s: inout Sketch, _ at: CGPoint, _ angle: CGFloat, _ far: Bool, upper: Tint, sole: Tint
    ) {
        s.placed(at: at, turn: angle) { s in
            s.box(p(3.5, 0), 12, 10, radius: 3, far ? upper.shade : upper)
            s.box(p(10, 0), 5, 14, radius: 2, sole)
            s.tube(p(4, -4), nil, p(4, 4), 1.6, outfit.accent, rim: false)
        }
    }

    private func scooter(_ s: inout Sketch, _ t: CGFloat) {
        s.placed(at: p(62, -4 + 0.5 * sin(t)), turn: 0.03 * sin(t)) { s in
            let blade = 11 * abs(cos(t))
            s.tube(p(-24, -blade), nil, p(-24, blade), 3.4, steel)
            s.box(p(-19, 0), 5, 22, radius: 2, ink)
            s.blob(
                [p(-18, 11), p(4, 14.5), p(22, 11), p(29, 0), p(22, -11), p(4, -14.5), p(-18, -11)],
                outfit.accent)
            s.tube(p(-6, 11.6), p(-2, 0), p(-6, -11.6), 5, ink, rim: false)
            s.tube(p(3, 7), nil, p(13, 5.6), 2.6, outfit.accent.light, rim: false)
            s.ellipse(p(19.5, 0), 4, 5.6, ink, rim: false)
            s.ellipse(p(20.3, 0), 2.8, 4.2, Tint(0xfff3a6), rim: false)
            s.tube(p(-20, 5), nil, p(-10, 13), 3, ink)
        }
    }

    // MARK: Upright

    private func jetPack(_ s: inout Sketch, _ width: CGFloat) {
        for x in [-width / 2 + 5, width / 2 - 5] {
            s.box(p(x, -13), 7, 6, radius: 1.5, ink)
        }
        s.box(p(0, 0), width, 23, radius: 5.5, steel)
        s.box(p(0, -5), width, 3, radius: 0, outfit.accent, rim: false)
    }

    private func torso(_ s: inout Sketch) {
        switch outfit.agent {
        case .claude:
            s.placed(at: p(-9, 9), turn: 0.14) { s in
                s.box(p(0, 14), 3.4, 5, radius: 1.2, steel)
                s.box(p(0, 0), 10, 25, radius: 5, outfit.accent)
                s.box(p(-2.6, 0), 1.8, 18, radius: 0.9, outfit.accent.light, rim: false)
            }
        case .codex: break
        case .antigravity: s.placed(at: p(0, 9)) { s in jetPack(&s, 33) }
        }
        s.blob([p(-9.5, 19), p(9.5, 19), p(10, 9), p(7.5, -4), p(-7.5, -4), p(-10, 9)], outfit.suit)
        s.tube(p(-5, 16), p(-5.5, 8), p(-5, 1), 2.2, outfit.accent, rim: false)
        s.tube(p(5, 16), p(5.5, 8), p(5, 1), 2.2, outfit.accent, rim: false)
        s.tube(p(-6.6, 1), nil, p(6.6, 1), 2.6, ink, rim: false)
        s.box(p(0, 1), 3.6, 3, radius: 0.8, steel, rim: false)
        guard outfit.agent == .codex else { return }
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

    // Seated beside a big dive timer: only the hand of the timer moves.
    private func watchman(_ s: inout Sketch, _ phase: CGFloat, blink: Bool) {
        s.placed(at: p(-14, 0)) { s in
            fin(&s, p(-12, -10), .pi + 0.32, bend: 1)
            fin(&s, p(12, -10), -0.32, bend: -1)
            torso(&s)
            s.tube(p(-4, -2), p(-19, -1), p(9, -11), 7.6, outfit.suit.shade)
            s.tube(p(4, -2), p(19, -1), p(-9, -11), 7.6, outfit.suit)
            head(
                &s, p(0, 28), Face(eyes: blink ? .shut : .open, turn: 2.2, gaze: p(1.2, -1.3), tilt: -0.12), 0
            )
            folded(&s, p(-8.5, 15), p(-16, 4), p(6, 6.6), glove: p(8.4, 8.6))
            folded(&s, p(8.5, 15), p(16, 3), p(-6, 9), glove: p(-8.6, 9.6))
        }
        timer(&s, p(29, 0), phase)
    }

    private func timer(_ s: inout Sketch, _ at: CGPoint, _ phase: CGFloat) {
        s.placed(at: at) { s in
            s.tube(p(-8, -14), nil, p(-12, -21), 4, ink)
            s.tube(p(8, -14), nil, p(12, -21), 4, ink)
            s.box(p(0, 19), 6, 7, radius: 1, steel)
            s.box(p(0, 23), 12, 4.4, radius: 2, ink)
            s.ellipse(.zero, 18, 18, brass)
            s.ellipse(.zero, 14.4, 14.4, cream, rim: false)
            let hand = .pi / 2 - phase * 2 * .pi
            let sector = CGMutablePath()
            sector.move(to: .zero)
            sector.addArc(
                center: .zero, radius: 13, startAngle: .pi / 2, endAngle: hand - 0.001, clockwise: true)
            sector.closeSubpath()
            s.add(sector, signal, rim: false)
            for i in 0..<4 {
                let a = CGFloat(i) * .pi / 2
                s.tube(polar(.zero, a, 11), nil, polar(.zero, a, 12.6), 1.8, ink, rim: false)
            }
            s.tube(.zero, nil, polar(.zero, hand, 10), 3, ink, rim: false)
            s.ellipse(.zero, 2.8, 2.8, ink, rim: false)
        }
    }

    private func sleeper(_ s: inout Sketch, _ t: CGFloat, peek: Bool) {
        let breath = 0.5 - 0.5 * cos(t)
        for side in [-1, 1] as [CGFloat] {
            let tint = side < 0 ? coral.shade.mixed(coral, 0.55) : coral
            func branch(_ from: CGPoint, _ through: CGPoint, _ to: CGPoint, _ width: CGFloat) {
                s.tube(
                    p(side * from.x, from.y), p(side * through.x, through.y), p(side * to.x, to.y), width,
                    tint)
            }
            branch(p(41, -30), p(43, -8), p(35, 14), 5)
            branch(p(41.5, -14), p(45.5, -8), p(45, 5), 4)
            branch(p(40.5, 0), p(43, 8), p(41, 20), 4)
            s.tube(p(side * 37, -31), nil, p(side * 44.5, -31), 5, Tint(0x7d8a90))
        }
        // An arm behind the head, the other one hanging out.
        s.tube(p(-10, 9), p(-16, 27), p(-29, 19), 5.6, outfit.suit.shade)
        fin(&s, p(23, 9), 0.95, bend: 1 + breath)
        fin(&s, p(17, 9), 1.3, bend: breath)
        s.blob(
            [
                p(-12, 4), p(-4, 13 + 2 * breath), p(8, 10 + breath), p(20, 14), p(28, 8), p(20, -4),
                p(-12, -6),
            ],
            outfit.suit)
        s.tube(p(1, 11 + breath), p(3, 4), p(2, -4), 2.3, outfit.accent, rim: false)
        s.placed(at: p(-19, 11 + 0.6 * breath), turn: 0.5) { s in
            head(&s, .zero, Face(eyes: peek ? .peek : .shut, turn: 0.6, gaze: p(-0.4, -0.6)), 0)
        }
        let cloth = CGMutablePath()
        cloth.move(to: p(-38, 14))
        cloth.addQuadCurve(to: p(38, 14), control: p(0, -13))
        cloth.addQuadCurve(to: p(-38, 14), control: p(0, -62))
        cloth.closeSubpath()
        s.add(cloth, cream)
        for (deep, tint) in [(-24, signal), (-36, outfit.accent), (-48, signal)] as [(CGFloat, Tint)] {
            s.tube(p(-33, 9 + deep * 0.05), p(0, deep), p(33, 9 + deep * 0.05), 3.6, tint, rim: false)
        }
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

    private func reader(_ s: inout Sketch, _ t: CGFloat) {
        let scan = sin(t)
        let flap = 1.4 * sin(t * 2)
        treading(&s, t * 2, 0.9)
        torso(&s)
        for side in [-1, 1] as [CGFloat] {
            s.tube(p(side * 8, 14), p(side * 20, 16), p(side * 35, 3), 6, outfit.suit)
        }
        head(&s, p(0, 30), Face(turn: 2.4 * scan, gaze: p(1.2 * scan, -1.7), tilt: -0.05 * scan), t)
        let edge = 21 + flap
        func panel(_ side: CGFloat, _ inset: CGFloat) -> [CGPoint] {
            [
                p(side * inset, 15 - inset * 0.8), p(side * 18, 19 - inset),
                p(side * (36 - inset), edge - inset), p(side * (36 - inset), edge - 37 + inset),
                p(side * 18, -19 + inset), p(side * inset, -23 + inset),
            ]
        }
        let sea = Tint(0x8fd3de)
        s.polygon(panel(-1, 0), cream)
        s.polygon(panel(1, 0), cream.shade.mixed(cream, 0.7))
        s.polygon(panel(-1, 3), sea, rim: false)
        s.polygon(panel(1, 3), sea.mixed(ink, 0.14), rim: false)
        s.blob(
            [p(-34, 6), p(-24, 14), p(-14, 8), p(-18, 0), p(-28, -4), p(-34, -8)], Tint(0xf0c66b), rim: false)
        s.blob([p(12, -14), p(16, -4), p(27, -6), p(32, -12), p(22, -15)], Tint(0x79b46a), rim: false)
        for at in [p(-13, -6), p(-6, -9), p(2, -7), p(8, -1)] {
            s.tube(p(at.x - 1.8, at.y - 0.6), nil, p(at.x + 1.8, at.y + 0.6), 2.2, ink, rim: false)
        }
        for way in [-1, 1] as [CGFloat] {
            s.tube(p(13, 7 - 4 * way), nil, p(21, 7 + 4 * way), 3, signal, rim: false)
        }
        for side in [-1, 1] as [CGFloat] { glove(&s, p(side * 35.5, edge - 18)) }
    }

    private func writer(_ s: inout Sketch, _ phase: CGFloat, _ t: CGFloat) {
        let rows: [CGFloat] = [24, 17, 21]
        let row = Int(phase * 3) % 3
        let along = phase * 3 - CGFloat(row)
        let tip = p(-12 + rows[row] * along, 9 - CGFloat(row) * 9)
        s.placed(at: p(-14, 0)) { s in
            treading(&s, t, 0.9)
            torso(&s)
            arm(&s, -1, elbow: p(-15, 8), hand: p(-7, 0))
        }
        s.placed(at: p(17, -3), turn: -0.1) { s in
            s.box(p(0, 0), 41, 43, radius: 4, wood)
            s.box(p(0, 0), 33.5, 35.5, radius: 2, Tint(0x24363d), rim: false)
            for line in 0...row {
                let y = 9 - CGFloat(line) * 9
                s.tube(p(-12, y), nil, p(line == row ? tip.x : -12 + rows[line], y), 3.4, cream, rim: false)
            }
        }
        head(&s, p(-13, 29), Face(turn: 2.4, gaze: p(1, -1.4), tilt: -0.1), t)
        s.placed(at: p(17, -3), turn: -0.1) { s in
            s.placed(at: tip, turn: 1.02 - 0.16 * along) { s in
                s.polygon([p(0, 0), p(9, 4.6), p(9, -4.6)], Tint(0xf3d3a2))
                s.polygon([p(0, 0), p(3.6, 1.8), p(3.6, -1.8)], ink, rim: false)
                s.box(p(26, 0), 34, 9.2, radius: 0.6, pencil)
                s.box(p(26, -2.8), 34, 3, radius: 0, pencil.shade.mixed(pencil, 0.5), rim: false)
                s.box(p(44, 0), 4, 9.6, radius: 0.6, steel)
                s.box(p(49, 0), 7.6, 9.2, radius: 2.8, Tint(0xf0708a))
            }
        }
        let grip = p(27 + tip.x, 11 + tip.y)
        s.tube(p(-6, 14), nil, p(4, 7), 6.2, outfit.suit)
        s.tube(p(4, 7), nil, grip, 5.6, outfit.suit)
        glove(&s, grip)
    }

    private func lookout(_ s: inout Sketch, _ t: CGFloat) {
        let pan = 0.16 + 0.15 * sin(t)
        let reach = 3.5 * sin(t * 2)
        treading(&s, t * 2, 0.9)
        torso(&s)
        s.tube(p(-8, 15), p(-25, 9), p(-9, 2), 6, outfit.suit.shade)
        glove(&s, p(-9, 2))
        head(&s, p(0, 28), Face(turn: 3, gaze: p(1, 0.4), tilt: pan * 0.7), t)
        s.placed(at: p(9, 29), turn: pan) { s in
            s.box(p(43 + reach, 0), 26, 17, radius: 2, brass)
            s.box(p(43 + reach, -5), 26, 3.4, radius: 0, brass.shade, rim: false)
            s.box(p(43 + reach, 4.6), 22, 2.6, radius: 1, brass.light, rim: false)
            s.box(p(55 + reach, 0), 5, 20.5, radius: 2, ink)
            s.ellipse(p(57.6 + reach, 0), 2.6, 8.4, glass, rim: false)
            s.box(p(23, 0), 26, 12.6, radius: 1.6, wood)
            s.box(p(23, -3.6), 26, 2.8, radius: 0, wood.shade, rim: false)
            s.box(p(33.5, 0), 4, 14.6, radius: 1, brass)
            s.box(p(6, 0), 11, 9, radius: 1.6, brass)
            s.box(p(0.5, 0), 4, 11.6, radius: 1.6, ink)
        }
        let grip = polar(p(9, 25), pan - 0.05, 20)
        s.tube(p(8, 15), nil, p(20, 11), 6.2, outfit.suit)
        s.tube(p(20, 11), nil, grip, 5.6, outfit.suit)
        glove(&s, grip)
    }

    private func conductor(_ s: inout Sketch, _ t: CGFloat) {
        treading(&s, t, 1)
        torso(&s)
        let beat = sin(t)
        let red = Tint(0xe5324b)
        head(&s, p(0, 28), Face(turn: 1.6 + 0.8 * beat, gaze: p(0.9, 0.3), tilt: -0.1 * beat), t)
        for side in [-1, 1] as [CGFloat] { s.polygon([p(0, 14), p(side * 8.5, 19), p(side * 8.5, 9)], red) }
        s.ellipse(p(0, 14), 2.6, 2.6, red.light, rim: false)
        arm(
            &s, -1, elbow: p(-20, 15 - 2 * beat), hand: p(-28, 30 - 8 * beat), open: true,
            lean: 0.4 - 0.3 * beat)
        let right = p(26, 27 + 10 * beat)
        s.placed(at: right, turn: 0.75 + 0.6 * beat) { s in
            s.tube(p(-4, 0), nil, p(29, 0), 3.2, Tint(0x5b3521))
            s.ellipse(p(29, 0), 2.6, 2.6, cream)
            s.ellipse(p(-4, 0), 3.4, 3.4, wood)
        }
        arm(&s, 1, elbow: p(18, 14 + 2 * beat), hand: right)
    }

    private func smith(_ s: inout Sketch, _ phase: CGFloat, _ t: CGFloat) {
        let lift = Self.swing(phase)
        let struck = phase >= 0.74 && phase < 0.92
        let angle = -0.36 + 2.5 * lift
        s.placed(at: p(-13, 0)) { s in
            treading(&s, t, 0.6)
            torso(&s)
        }
        let stone = Tint(0x84939a)
        s.blob([p(9, -34), p(11, -20), p(20, -11), p(33, -10), p(44, -20), p(46, -34), p(27, -37)], stone)
        s.blob([p(13, -31), p(17, -20), p(25, -17), p(24, -30)], stone.light, rim: false)
        s.tube(p(30, -15), p(33, -22), p(29, -30), 1.8, stone.shade, rim: false)
        if struck {
            s.polygon(
                (0..<14).map { polar(p(29, -8), CGFloat($0) * .pi / 7, $0 % 2 == 0 ? 17 : 8) }, Tint(0xffd84a)
            )
            for at in [p(6, 8), p(44, 10), p(50, -4)] { s.ellipse(at, 2.4, 2.4, stone) }
        }
        let bend = 1 - lift
        head(
            &s, p(-12 + 2 * bend, 28),
            Face(eyes: struck ? .shut : .open, turn: 2.2, gaze: p(1, -1.2), tilt: 0.1 - 0.24 * bend), t)
        let shoulder = p(-7, 14)
        let hands = polar(shoulder, angle + 0.1, 17)
        s.placed(at: hands, turn: angle) { s in
            s.tube(p(-5, 0), nil, p(24, 0), 4, wood)
            s.box(p(25, 0), 15, 24, radius: 3, Tint(0x5d6f78))
            for y in [-9, 9] as [CGFloat] { s.box(p(25, y), 15, 4, radius: 1, steel, rim: false) }
        }
        s.tube(p(-19, 14), nil, polar(hands, angle + .pi, 3), 5.6, outfit.suit.shade)
        s.tube(shoulder, nil, hands, 6.2, outfit.suit)
        glove(&s, polar(hands, angle + .pi, 4))
        glove(&s, polar(hands, angle, 3))
    }

    // Slow lift, short hold, fast strike, small rebound.
    private static func swing(_ phase: CGFloat) -> CGFloat {
        switch phase {
        case ..<0.5: 0.5 - 0.5 * cos(phase * 2 * .pi)
        case ..<0.62: 1
        case ..<0.76: 1 - pow((phase - 0.62) / 0.14, 2)
        default: 0.09 * sin((phase - 0.76) / 0.24 * .pi)
        }
    }

    // MARK: Head

    private func head(_ s: inout Sketch, _ at: CGPoint, _ face: Face, _ t: CGFloat) {
        s.placed(at: at, turn: face.tilt) { s in
            let x = face.turn
            switch outfit.agent {
            case .claude: break
            case .codex: return helmet(&s, x, face, t)
            case .antigravity: return dome(&s, x, face, t)
            }
            skull(&s, x, t)
            s.tube(p(-11.6, 0.6), p(x, 2), p(11.6, 0.6), 2.6, ink, rim: false)
            mask(&s, p(x * 1.25, 0.6), face)
            headgearInFront(&s, x)
            let lips = p(x * 1.3, -7.8)
            s.tube(lips, p(x + 11, -12), p(10.5, -4), 1.8, ink, rim: false)
            s.box(lips, 8, 5.6, radius: 2.4, ink, rim: false)
            s.ellipse(lips, 1.9, 1.7, outfit.accent, rim: false)
        }
    }

    private func skull(_ s: inout Sketch, _ x: CGFloat, _ t: CGFloat) {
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
    }

    private func dome(_ s: inout Sketch, _ x: CGFloat, _ face: Face, _ t: CGFloat) {
        s.placed(at: p(0, 2)) { s in
            s.ellipse(.zero, 17, 16.6, outfit.accent)
            s.ellipse(.zero, 15.2, 14.8, ink, rim: false)
            s.ellipse(.zero, 14.4, 14, glass, rim: false)
            s.placed(at: p(0, -2.5), scale: 0.76) { s in
                skull(&s, x, t)
                headgearInFront(&s, x)
                guard face.eyes != .fogged else { return }
                s.placed(at: p(x * 1.1, -1)) { s in
                    eyes(&s, face)
                    s.tube(
                        p(-2.4, -5), p(0, face.eyes == .happy ? -8.4 : -6.6), p(2.4, -5), 1.4, ink, rim: false
                    )
                }
            }
            if face.eyes == .fogged {
                s.ellipse(.zero, 14.4, 14, Tint(0xaebdc1, 0.8), rim: false)
                s.placed(at: p(0, -1), scale: 1.3) { s in eyes(&s, face) }
            }
            s.tube(p(-11, 2.6), p(-9.4, 9), p(-3.6, 11.2), 2, Tint(0xffffff, 0.85), rim: false)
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
        case .peek:
            s.tube(p(-5.8, -0.4), p(-3.9, -1.4), p(-2, -0.4), 1.3, ink, rim: false)
            s.ellipse(p(3.9 + g.x, g.y), 2.3, 2.6, ink, rim: false)
            s.ellipse(p(4.6 + g.x, g.y + 0.9), 0.8, 0.8, cream, rim: false)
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
        // The dome's glass must stay visible around the hair.
        case .afro where outfit.agent == .antigravity: s.ellipse(p(-x * 0.4, 4), 14.4, 13, outfit.hair)
        case .afro: s.ellipse(p(-x * 0.4, 4), 16.5, 14.5, outfit.hair)
        case .bun:
            s.ellipse(p(-x * 1.4, 13.6), 5.6, 5, outfit.hair)
            s.tube(p(-x * 1.4 - 2.6, 10.4), nil, p(-x * 1.4 + 2.6, 10.4), 2.2, outfit.accent)
        // The usual tail would stick out of the dome.
        case .pony where outfit.agent == .antigravity:
            s.tube(p(-9, 6), p(-18, 9 + sway), p(-14, -5 + sway), 5, outfit.hair)
            s.ellipse(p(-10.4, 7), 2.6, 2.6, outfit.accent)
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
