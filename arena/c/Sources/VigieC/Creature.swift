import AppKit
import VigieCore

extension NSColor {
    convenience init(hex: Int) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

enum Paint {
    static let ink = NSColor(hex: 0x2b2433)
    static let paper = NSColor(hex: 0xfff6e6)
    static let coral = NSColor(hex: 0xf2603c)
    static let gold = NSColor(hex: 0xf5c02c)
    static let wood = NSColor(hex: 0xc98a4b)
    static let steel = NSColor(hex: 0x9fb0bd)
    static let bodies: [NSColor] = [0xf4826a, 0xf2bc3f, 0x4fb8a8, 0x8f8ce0, 0xec8fb4, 0x8fbf55, 0x5fa8e6, 0xd8a272]
        .map { NSColor(hex: $0) }
}

struct Look: Equatable {
    let color: Int
    let shape: Int
    let hat: Int

    let agent: Agency

    init(id: String, project: String, agent: Agency = .claude) {
        self.agent = agent
        color = stableHash(project) % Paint.bodies.count
        shape = stableHash(id) % 4
        hat = stableHash(id + "hat") % 6
    }
}

struct Pose: Equatable {
    var state: SessionState
    var work: Work = .tool
    var step = 0
    var helpers = 0
}

let characterScale: CGFloat = 1.14

private func path(_ build: (CGMutablePath) -> Void) -> CGPath {
    let p = CGMutablePath()
    build(p)
    return p
}
private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
private func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), transform: nil)
}
private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
}
private func line(_ points: CGPoint...) -> CGPath { path { $0.addLines(between: points) } }
private func curve(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint) -> CGPath {
    path { $0.move(to: a); $0.addQuadCurve(to: b, control: c) }
}
private func polygon(_ points: [CGPoint]) -> CGPath { path { $0.addLines(between: points); $0.closeSubpath() } }

/// Cut paper: a cream edge under an ink line keeps each piece legible on any wallpaper.
private func cut(_ shape: CGPath, _ fill: NSColor) -> [Shape] {
    [
        Shape(path: shape, fill: fill, stroke: Paint.paper, width: 4.6),
        Shape(path: shape, fill: fill, stroke: Paint.ink, width: 1.3),
    ]
}
private func cord(_ shape: CGPath, _ color: NSColor, _ width: CGFloat) -> [Shape] {
    [
        Shape(path: shape, stroke: Paint.paper, width: width + 3.2),
        Shape(path: shape, stroke: Paint.ink, width: width + 1.4),
        Shape(path: shape, stroke: color, width: width),
    ]
}
private func thread(_ a: CGPoint, _ b: CGPoint) -> [Shape] {
    [
        Shape(path: line(a, b), stroke: Paint.paper.withAlphaComponent(0.85), width: 2.6),
        Shape(path: line(a, b), stroke: Paint.ink.withAlphaComponent(0.8), width: 1),
    ]
}

private enum Eyes { case open, down, wink, happy, shut, wide }

private struct Figure {
    let look: Look
    let skin: NSColor
    var working = false

    var wound: Bool { look.agent == .codex }

    var halfWidth: CGFloat { (wound ? [15, 17, 16, 13] : [16, 15, 17, 14])[look.shape] }

    // Codex: straight edges everywhere, so the outline alone tells them from the round ones.
    private var cutCorners: CGPath {
        switch look.shape {
        case 0: polygon([p(-9, 3), p(9, 3), p(15, 9), p(15, 27), p(9, 33), p(-9, 33), p(-15, 27), p(-15, 9)])
        case 1: polygon([p(-9, 2), p(9, 2), p(17, 18), p(9, 34), p(-9, 34), p(-17, 18)])
        case 2: polygon([p(-10, 3), p(10, 3), p(16, 33), p(-16, 33)])
        default: box(-13, 2, 26, 33, 3)
        }
    }

    /// Butterfly key of a clockwork toy, turning while its owner works.
    private func windUpKey(turning: Bool) -> Node {
        let wings = Node(
            at: p(-9, 0),
            shapes: cut(oval(-1, -6, 9, 11), Paint.gold) + cut(oval(-1, 6, 9, 11), Paint.gold),
            motions: turning ? [Motion(key: .sy, values: [1, 0.25, 1], period: 1.2)] : [])
        return Node(at: p(-halfWidth + 1, 17), shapes: cord(line(p(0, 0), p(-8, 0)), Paint.steel, 2.6), kids: [wings])
    }

    var silhouette: CGPath {
        if wound { return cutCorners }
        return switch look.shape {
        case 0: oval(0, 18, 32, 31)
        case 1:
            path {
                $0.move(to: p(0, 2))
                $0.addCurve(to: p(16, 24), control1: p(13, 2), control2: p(9, 14))
                $0.addCurve(to: p(0, 34), control1: p(20, 31), control2: p(10, 34))
                $0.addCurve(to: p(-16, 24), control1: p(-10, 34), control2: p(-20, 31))
                $0.addCurve(to: p(0, 2), control1: p(-9, 14), control2: p(-13, 2))
            }
        case 2: box(-16, 3, 32, 30, 12)
        default: box(-14, 1, 28, 34, 14)
        }
    }

    var hat: [Node] {
        if wound {
            let bolt = Node(at: p(0, 3), shapes: cut(box(-7, -5, 14, 6, 1.5), Paint.steel))
            return [windUpKey(turning: working), bolt]
        }
        var node = Node(at: p(0, 4))
        switch look.hat {
        case 0:
            node.shapes = cut(path { $0.move(to: p(1, -1)); $0.addQuadCurve(to: p(15, -9), control: p(4, -13)); $0.addQuadCurve(to: p(1, -1), control: p(13, 0)) }, NSColor(hex: 0x74b84a))
        case 1:
            node.shapes = [-1.0, 1.0].flatMap { side in cut(polygon([p(side * 5, 1), p(side * 14, -8), p(side * 14, 7)]), skin) }
        case 2:
            node.shapes = cord(curve(p(-2, 0), p(-8, -10), p(-13, -5)), skin, 2.6) + cord(curve(p(3, 0), p(7, -11), p(13, -8)), skin, 2.6)
        case 3:
            node.shapes = cut(path { $0.move(to: p(-12, 3)); $0.addCurve(to: p(12, 3), control1: p(-11, -11), control2: p(11, -11)); $0.closeSubpath() }, Paint.ink.blended(withFraction: 0.25, of: skin)!) + cut(oval(10, -7, 8, 8), Paint.paper)
        case 4:
            node.shapes = [-1.0, 1.0].flatMap { side in cord(line(p(side * 4, 1), p(side * 11, -7)), Paint.ink, 0.8) + cut(oval(side * 12, -8, 6, 6), Paint.gold) }
        default:
            node.shapes = cut(polygon([p(0, 0), p(-13, -7), p(-13, 5)]), Paint.coral) + cut(polygon([p(0, 0), p(13, -7), p(13, 5)]), Paint.coral) + cut(oval(0, -1, 6, 6), Paint.coral)
        }
        return [node]
    }

    func face(_ eyes: Eyes, mouth: CGFloat = 0, blink: Double) -> Node {
        var face = Node(at: p(0, 15))
        for side in [-1.0, 1.0] {
            var eye = Node(at: p(side * 6, 0))
            switch eyes {
            case .happy:
                eye.shapes = [Shape(path: curve(p(-3, 1), p(0, -4), p(3, 1)), stroke: Paint.ink, width: 1.7)]
            case .shut:
                eye.shapes = [Shape(path: curve(p(-3, 0), p(0, 3), p(3, 0)), stroke: Paint.ink, width: 1.5)]
            case .wink where side > 0:
                eye.shapes = [Shape(path: line(p(-3, 0), p(3, 0)), stroke: Paint.ink, width: 1.7)]
            default:
                let size: CGFloat = eyes == .wide ? 10 : 8.4
                let dy: CGFloat = eyes == .down ? 1.6 : eyes == .wide ? -0.4 : 0
                eye.shapes = [
                    Shape(path: oval(0, 0, size, size), fill: Paint.paper, stroke: Paint.ink, width: 0.9),
                    Shape(path: oval(0, dy, size * 0.52, size * 0.56), fill: Paint.ink),
                    Shape(path: oval(0.9, dy - 1.1, 1.6, 1.6), fill: Paint.paper),
                ]
                eye.motions = [Motion(key: .sy, values: [1, 1, 1, 1, 1, 1, 1, 0.1, 1], period: 4.6, phase: blink)]
            }
            face.kids.append(eye)
        }
        if mouth > 0 {
            face.shapes = [Shape(path: path { $0.addArc(center: p(0, 6.5), radius: mouth, startAngle: 0, endAngle: .pi, clockwise: false); $0.closeSubpath() }, fill: Paint.ink)]
        } else {
            face.shapes = [Shape(path: curve(p(-2.4, 7), p(0, 9), p(2.4, 7)), stroke: Paint.ink, width: 1.2)]
        }
        return face
    }

    var body: Node {
        let cheeks = [-9.0, 9.0].map { x in
            wound
                ? Shape(path: oval(x, 22, 3.6, 3.6), fill: Paint.steel, stroke: Paint.ink, width: 0.8)
                : Shape(path: oval(x, 21, 5, 3.4), fill: Paint.coral.withAlphaComponent(0.4))
        }
        return Node(shapes: cut(silhouette, skin) + cheeks)
    }

    /// Arm hanging from its shoulder; `angle` swings it, 0 points down, positive turns clockwise.
    func arm(_ side: CGFloat, angle: CGFloat, length: CGFloat = 11, motions: [Motion] = [], holding: [Node] = []) -> Node {
        Node(
            at: p(side * (halfWidth - 3), 21), angle: angle,
            shapes: cord(line(p(0, 0), p(0, length)), skin, 5),
            motions: motions, kids: holding)
    }

    func leg(_ side: CGFloat, motions: [Motion]) -> Node {
        Node(
            at: p(side * 6, 30),
            shapes: cord(line(p(0, 0), p(side * 1, 11)), skin, 3.4)
                + cut(oval(side * 3, 12, 9, 5.6), Paint.ink.blended(withFraction: 0.18, of: skin)!),
            motions: motions)
    }
}

/// The whole character hanging from its thread. The origin is the point where the thread leaves the top of the screen.
func creature(_ look: Look, _ pose: Pose, length: CGFloat, seed: Int) -> Node {
    var skin = Paint.bodies[look.color]
    if pose.state == .unknown { skin = skin.blended(withFraction: 0.7, of: NSColor(hex: 0xb9b6bd))! }
    let figure = Figure(look: look, skin: skin, working: pose.state == .working)
    let phase = Double(seed % 97) / 13
    let sway: CGFloat = pose.state == .needsYou ? CGFloat(waitSway(step: pose.step)) : pose.state == .working ? 0.035 : 0.014
    let tempo = pose.state == .needsYou ? 3.6 : pose.state == .working ? 4.4 : 8
    var pendulum = Node(motions: [Motion(key: .angle, values: [0, sway, 0, -sway, 0], period: tempo, phase: phase)])
    let hanger = hang(figure, pose, phase: phase)
    var hung = hanger.node
    hung.at.y = length
    hung.scale = characterScale
    // The thread starts far above the screen edge so a bouncing drop never shows its end.
    let top = p(0, -240)
    if hanger.ties.isEmpty {
        pendulum.shapes = thread(top, p(0, length + 3))
    } else {
        pendulum.shapes = thread(top, .zero)
            + hanger.ties.flatMap { thread(.zero, p($0.x * characterScale, $0.y * characterScale + length)) }
    }
    pendulum.kids = [hung] + helpers(figure, count: min(pose.helpers, 3), floor: length + hanger.floor * characterScale, phase: phase)
    return pendulum
}

private struct Hanger {
    var node: Node
    var ties: [CGPoint] = []
    var floor: CGFloat = 40
}

private func hang(_ f: Figure, _ pose: Pose, phase: Double) -> Hanger {
    let dangle = [
        f.leg(-1, motions: [Motion(key: .angle, values: [0.12, -0.14, 0.12], period: 2.8, phase: phase)]),
        f.leg(1, motions: [Motion(key: .angle, values: [-0.14, 0.12, -0.14], period: 2.8, phase: phase)]),
    ]
    let still = [f.leg(-1, motions: []), f.leg(1, motions: [])]
    switch pose.state {
    case .working: return working(f, pose.work, legs: dangle, phase: phase)
    case .needsYou: return waiting(f, step: pose.step, legs: dangle, phase: phase)
    case .unread:
        let gift = Node(at: p(0, 28), shapes: cut(box(-14, -8, 28, 20, 3), Paint.paper)
            + [Shape(path: box(-3, -8, 6, 20, 0), fill: Paint.coral), Shape(path: box(-14, -1, 28, 5, 0), fill: Paint.coral)]
            + cut(path { $0.move(to: p(0, -8)); $0.addCurve(to: p(0, -8), control1: p(-18, -19), control2: p(-8, -2)); $0.addCurve(to: p(0, -8), control1: p(8, -2), control2: p(18, -19)) }, Paint.coral))
        let sparkles = [(p(-25, 8), 0.0), (p(24, 2), 1.3), (p(22, 34), 2.4)].map { spot, delay in
            Node(at: spot, shapes: cut(polygon([p(0, -7), p(1.8, -1.8), p(7, 0), p(1.8, 1.8), p(0, 7), p(-1.8, 1.8), p(-7, 0), p(-1.8, -1.8)]), Paint.gold),
                 motions: [Motion(key: .sx, values: [1, 0.45, 1], period: 3.6, phase: delay), Motion(key: .sy, values: [1, 0.45, 1], period: 3.6, phase: delay)])
        }
        let arms = [f.arm(-1, angle: -0.5, length: 10), f.arm(1, angle: 0.5, length: 10)]
        let node = Node(kids: f.hat + still + [f.body, f.face(.happy, mouth: 3.4, blink: phase), gift] + arms + sparkles)
        return Hanger(node: node)
    case .idle:
        let breathe = Motion(key: .sy, values: [1, 1.05, 1], period: 5, phase: phase)
        let sleeper = Node(at: p(-9, -12), angle: -0.38, kids: f.hat + [f.body, f.face(.shut, blink: phase)])
        let resting = Node(motions: [breathe], kids: [sleeper])
        let cloth = cut(path {
            $0.move(to: p(-31, 8)); $0.addQuadCurve(to: p(31, 8), control: p(0, 26))
            $0.addQuadCurve(to: p(-31, 8), control: p(0, 52))
        }, NSColor(hex: 0xf0dcc0)) + [
            Shape(path: curve(p(-27, 13), p(0, 36), p(27, 13)), stroke: Paint.coral.withAlphaComponent(0.8), width: 2),
        ]
        let legs = [(p(9, 27), -1.15), (p(13, 31), -0.75)].enumerated().map { i, spot in
            Node(
                at: spot.0, angle: spot.1,
                shapes: cord(line(p(0, 0), p(0, 15)), f.skin, 4) + cut(oval(0, 16, 9, 6), Paint.ink.blended(withFraction: 0.18, of: f.skin)!),
                motions: [Motion(key: .angle, values: [0, i == 0 ? 0.16 : -0.1, 0], period: 6, phase: phase)])
        }
        let bubble = Node(at: p(-13, 8), shapes: [
            Shape(path: oval(-6, -5, 12, 12), fill: NSColor(hex: 0xbfe4f5).withAlphaComponent(0.85), stroke: Paint.ink, width: 0.9),
            Shape(path: oval(-8, -8, 3, 3), fill: Paint.paper),
        ], motions: [
            Motion(key: .sx, values: [1, 0.35, 1], period: 5, phase: phase),
            Motion(key: .sy, values: [1, 0.35, 1], period: 5, phase: phase),
        ])
        let node = Node(kids: [resting] + legs + [Node(shapes: cloth), bubble])
        return Hanger(node: node, ties: [p(-30, 9), p(30, 9)], floor: 34)
    case .unknown:
        let arms = [f.arm(-1, angle: 0.25), f.arm(1, angle: -0.25)]
        let node = Node(at: .zero, kids: f.hat + still + [f.body, f.face(.open, blink: phase)] + arms)
        return Hanger(node: node)
    }
}

private func working(_ f: Figure, _ work: Work, legs: [Node], phase: Double) -> Hanger {
    switch work {
    case .run:
        var wheel = Node(at: p(0, 24), shapes: cord(oval(0, 0, 60, 60), Paint.wood, 3))
        var spokes = Node(motions: [Motion(key: .angle, values: [0, .pi / 2, .pi, .pi * 1.5, .pi * 2], period: 2.4)])
        spokes.shapes = (0..<6).map { i in
            let a = CGFloat(i) * .pi / 3
            return Shape(path: line(p(cos(a) * 21, sin(a) * 21), p(cos(a) * 29, sin(a) * 29)), stroke: Paint.wood, width: 2.4)
        }
        wheel.kids = [spokes]
        let run = [-1.0, 1.0].map { side in
            f.leg(side, motions: [Motion(key: .angle, values: side < 0 ? [0.75, -0.75, 0.75] : [-0.75, 0.75, -0.75], period: 0.7)])
        }
        let arms = [-1.0, 1.0].map { side in
            f.arm(side, angle: -side * 0.9, motions: [Motion(key: .angle, values: [-0.6, 0.6, -0.6], period: 0.7, phase: side < 0 ? 0 : 0.35)])
        }
        let runner = Node(at: p(0, 4), scale: 0.86, kids: f.hat + run + [f.body, f.face(.open, mouth: 2.6, blink: phase)] + arms)
        var bouncing = runner
        bouncing.motions = [Motion(key: .y, values: [0, -2, 0], period: 0.35)]
        return Hanger(node: Node(kids: [wheel, bouncing]), floor: 56)
    case .read:
        let pages = [-1.0, 1.0].flatMap { side in
            cut(polygon([p(0, 2), p(side * 17, -4), p(side * 17, 11), p(0, 16)]), Paint.paper)
                + [4.0, 8.0].map { y in Shape(path: line(p(side * 3, y), p(side * 13, y - 3.6)), stroke: Paint.steel, width: 1) }
        }
        let flip = Node(at: p(0, 2), shapes: cut(polygon([p(0, 0), p(15, -7), p(15, 8), p(0, 14)]), Paint.paper),
            motions: [Motion(key: .sx, values: [1, 1, 1, -1, -1], period: 3.2, phase: phase), Motion(key: .alpha, values: [0, 0, 1, 1, 0], period: 3.2, phase: phase)])
        let book = Node(at: p(0, 24), shapes: cut(box(-19, -3, 38, 18, 2), Paint.coral) + pages, kids: [flip])
        var face = f.face(.down, blink: phase)
        face.motions = [Motion(key: .x, values: [-2, 2, -2], period: 2.6, phase: phase)]
        let arms = [f.arm(-1, angle: -0.35), f.arm(1, angle: 0.35)]
        return Hanger(node: Node(kids: f.hat + legs + [f.body, face, book] + arms), floor: 44)
    case .write:
        let sheet = Node(at: p(4, 34), angle: -0.08, shapes: cut(box(-17, -6, 30, 19, 2), Paint.paper)
            + [-1.0, 4.0, 9.0].map { y in Shape(path: line(p(-13, y), p(4, y)), stroke: Paint.steel, width: 1.1) })
        let pencil = Node(at: p(0, 11), angle: 1.5, scale: 0.82, shapes:
            cut(box(-3.4, -16, 6.8, 26, 1), Paint.gold) + cut(box(-3.4, -20, 6.8, 6, 2), Paint.coral)
            + cut(polygon([p(-3.4, 10), p(3.4, 10), p(0, 17)]), Paint.wood))
        let hand = f.arm(1, angle: -0.95, length: 11, motions: [Motion(key: .angle, values: [0, 0.3, 0.02, 0.35, 0], period: 1.1)], holding: [pencil])
        return Hanger(node: Node(kids: f.hat + legs + [f.body, f.face(.down, mouth: 0, blink: phase), sheet, f.arm(-1, angle: 0.3), hand]), floor: 46)
    case .web:
        let glass = Node(at: p(5, 14), angle: -0.3, shapes:
            cut(box(0, -3.5, 13, 7, 1.5), Paint.wood) + cut(box(12, -5, 12, 10, 1.5), Paint.gold) + cut(box(23, -6.5, 9, 13, 2), Paint.wood)
            + [Shape(path: oval(32, 0, 3.4, 11), fill: NSColor(hex: 0xbfe4f5), stroke: Paint.ink, width: 1)],
            motions: [Motion(key: .angle, values: [0.18, -0.35, -0.35, 0.18, 0.18], period: 6, phase: phase)])
        let arms = [f.arm(-1, angle: -1.2, length: 13), f.arm(1, angle: -1.0, length: 9)]
        return Hanger(node: Node(kids: f.hat + legs + [f.body, f.face(.wink, mouth: 2.4, blink: phase), glass] + arms))
    case .delegate:
        let baton = Node(at: p(0, 11), angle: 0, shapes: cord(line(p(0, 0), p(0, 15)), Paint.paper, 1.6) + cut(oval(0, 15, 4, 4), Paint.coral))
        let lead = f.arm(1, angle: -2.2, motions: [Motion(key: .angle, values: [-0.3, 0.45, -0.1, 0.45, -0.3], period: 2, phase: phase)], holding: [baton])
        let point = f.arm(-1, angle: 0.9, length: 13, motions: [Motion(key: .angle, values: [0, 0.35, 0], period: 2, phase: phase)])
        let horn = Node(at: p(0, 25), shapes: cut(polygon([p(-4, -3), p(4, -3), p(0, 3)]), Paint.coral))
        return Hanger(node: Node(kids: f.hat + legs + [f.body, f.face(.open, mouth: 3.2, blink: phase), horn, point, lead]))
    case .tool:
        let anvil = Node(at: p(-10, 34), shapes: cut(polygon([p(-12, -5), p(10, -5), p(6, 1), p(2, 1), p(5, 8), p(-9, 8), p(-6, 1), p(-9, 1)]), Paint.steel))
        let hammer = Node(at: p(0, 11), shapes: cord(line(p(0, 0), p(0, 11)), Paint.wood, 2.8) + cut(box(-8, 9, 16, 8, 2), Paint.steel))
        let swing = f.arm(1, angle: -0.2, motions: [Motion(key: .angle, values: [0.9, -1.9, -1.9, 0.9, 0.9], period: 1.4, phase: phase)], holding: [hammer])
        return Hanger(node: Node(kids: f.hat + legs + [f.body, f.face(.down, mouth: 2.2, blink: phase), anvil, f.arm(-1, angle: 0.7, length: 12), swing]), floor: 46)
    }
}

private func waiting(_ f: Figure, step: Int, legs: [Node], phase: Double) -> Hanger {
    func flag(_ size: CGFloat) -> Node {
        let cloth = Node(at: p(0, 23), shapes: cut(path {
            $0.move(to: p(0, 1)); $0.addQuadCurve(to: p(size, -4), control: p(size * 0.5, -9))
            $0.addLine(to: p(size * 0.72, -size * 0.34)); $0.addLine(to: p(size, -size * 0.7))
            $0.addQuadCurve(to: p(0, -size * 0.6), control: p(size * 0.45, -size * 0.45)); $0.closeSubpath()
        }, Paint.coral), motions: [Motion(key: .sx, values: [1, 0.7, 1.05, 0.8, 1], period: 1.8)])
        return Node(at: p(0, reach), angle: .pi + 2.15 - 0.25, shapes: cord(line(p(0, -4), p(0, 24)), Paint.wood, 2), kids: [cloth])
    }
    let beat = step == 0 ? 1.7 : step == 1 ? 1.4 : 1.2
    let reach: CGFloat = 19
    let palm = Node(at: p(0, reach), shapes: cut(oval(0, 0, 9, 9), f.skin))
    let high = f.arm(
        1, angle: -2.15, length: reach,
        motions: [Motion(key: .angle, values: [-0.45, 0.45, -0.45], period: beat, phase: phase)],
        holding: step == 0 ? [palm] : [flag(step == 1 ? 20 : 25)])
    var other = f.arm(-1, angle: 0.6)
    if step == 2 {
        let bell = Node(at: p(0, 17), angle: .pi + 1.6, shapes:
            cut(path { $0.move(to: p(-9, 14)); $0.addCurve(to: p(9, 14), control1: p(-6, -6), control2: p(6, -6)); $0.closeSubpath() }, Paint.gold)
            + cut(oval(0, 16, 5, 5), Paint.wood),
            motions: [Motion(key: .angle, values: [0.35, -0.35, 0.35], period: 0.8)])
        other = f.arm(-1, angle: 1.55, length: 17, motions: [Motion(key: .angle, values: [0, 0.2, 0], period: beat)], holding: [bell])
    }
    let hop = CGFloat(step) * 1.5 + 2
    let node = Node(
        motions: [Motion(key: .y, values: [0, -hop, 0, 0, 0], period: beat * 2, phase: phase)],
        kids: f.hat + legs + [f.body, f.face(.wide, mouth: 3.6 + CGFloat(step) * 0.5, blink: phase), other, high])
    return Hanger(node: node)
}

private func helpers(_ f: Figure, count: Int, floor: CGFloat, phase: Double) -> [Node] {
    (0..<max(count, 0)).map { i in
        let x: CGFloat = count == 1 ? 0 : (CGFloat(i) - CGFloat(count - 1) / 2) * 21
        let drop: CGFloat = i == 1 ? 24 : 13
        let small = Figure(look: Look(id: "helper\(i)\(f.look.shape)", project: "", agent: f.look.agent), skin: f.skin)
        let body = Node(at: p(0, drop), scale: 0.48, kids: (small.wound ? small.hat : []) + [
            small.leg(-1, motions: []), small.leg(1, motions: []), small.body,
            small.face(.open, mouth: 3, blink: phase + Double(i)),
            small.arm(1, angle: -2.4, motions: [Motion(key: .angle, values: [-0.5, 0.5, -0.5], period: 0.9, phase: Double(i) * 0.3)]),
            small.arm(-1, angle: 0.6),
        ])
        return Node(
            at: p(x, floor - 3), shapes: thread(.zero, p(0, drop + 2)),
            motions: [Motion(key: .angle, values: [0.16, -0.16, 0.16], period: 3.2, phase: Double(i) * 0.9)],
            kids: [body])
    }
}
