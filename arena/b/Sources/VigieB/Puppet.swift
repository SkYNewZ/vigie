import CoreGraphics
import Foundation

enum Act: Hashable {
    case stand, walk, carry, hammer, crank, read, spy, present, sit, nap, float
    case wave(Int)

    var period: Double {
        switch self {
        case .stand: 5
        case .walk: 0.95
        case .carry: 1.15
        case .hammer: 1.35
        case .crank: 2.3
        case .read: 6.5
        case .spy: 5.5
        case .present: 4.5
        case .sit: 6.8
        case .nap: 5.5
        case .float: 3.4
        case .wave(let level): [1.7, 1.35, 1.1][min(level, 2)]
        }
    }

    var stillPhase: Double {
        switch self {
        case .hammer: 0.5
        case .wave: 0.25
        case .nap: 0.7
        case .walk, .carry: 0.2
        default: 0.3
        }
    }
}

enum PartID: Int, CaseIterable {
    case prop, armFar, legFar, legNear, body, head, hat, tip, spin, extra, tool, armNear
}

struct Joint: Equatable {
    var p = CGPoint.zero
    var r: CGFloat = 0
    var stretch: CGFloat = 1
    var scale: CGFloat = 1
    var opacity: CGFloat = 1
}

struct Ink {
    let path: CGPath
    var fill: CGColor?
    var stroke: CGColor? = Paint.ink
    var width: CGFloat = 0.9
}

private let tau = CGFloat.pi * 2
private let armLength: CGFloat = 9.6
private let headCentre = CGPoint(x: 1.2, y: 6)

private func turn(_ v: CGPoint, _ angle: CGFloat) -> CGPoint {
    CGPoint(x: v.x * cos(angle) - v.y * sin(angle), y: v.x * sin(angle) + v.y * cos(angle))
}
private func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
private func ease(_ x: CGFloat) -> CGFloat {
    let t = min(max(x, 0), 1)
    return t * t * (3 - 2 * t)
}

private struct Rig {
    var pelvis = pt(0, 9.2)
    var lean: CGFloat = 0
    var head: CGFloat = 0
    var hat: CGFloat = 0
    var tip: CGFloat = 0
    var legN: CGFloat = 0
    var legF: CGFloat = 0
    var armN = Joint()
    var armF = Joint()
    var tool = Joint(opacity: 0)
    var spin = Joint(opacity: 0)
    var extra = Joint(opacity: 0)

    var shoulderN: CGPoint { pelvis + turn(pt(1, 13.2), lean) }
    var shoulderF: CGPoint { pelvis + turn(pt(-0.8, 13.4), lean) }
    var neck: CGPoint { pelvis + turn(pt(0.3, 14.3), lean) }
    var handN: CGPoint { shoulderN + turn(pt(0, -armLength * armN.stretch), armN.r) }
    func face(_ local: CGPoint) -> CGPoint { neck + turn(local, lean + head) }

    mutating func swing(near: CGFloat, far: CGFloat) {
        armN = Joint(r: near)
        armF = Joint(r: far)
    }

    static func aim(from shoulder: CGPoint, at target: CGPoint) -> Joint {
        let dx = target.x - shoulder.x
        let dy = target.y - shoulder.y
        return Joint(r: atan2(dx, -dy), stretch: min(max(hypot(dx, dy) / armLength, 0.7), 1.5))
    }
    mutating func reachNear(_ target: CGPoint) { armN = Self.aim(from: shoulderN, at: target) }
    mutating func reachFar(_ target: CGPoint) { armF = Self.aim(from: shoulderF, at: target) }

    func joints(hatApex: CGPoint) -> [PartID: Joint] {
        var near = armN
        near.p = shoulderN
        var far = armF
        far.p = shoulderF
        let skull = face(headCentre)
        var held = tool
        held.p = handN
        return [
            .prop: Joint(),
            .armFar: far,
            .legFar: Joint(p: pelvis + pt(-1.5, 0), r: legF),
            .legNear: Joint(p: pelvis + pt(1.3, 0), r: legN),
            .body: Joint(p: pelvis, r: lean),
            .head: Joint(p: neck, r: lean + head),
            .hat: Joint(p: skull, r: lean + head + hat),
            .tip: Joint(p: skull + turn(hatApex, lean + head + hat), r: lean + head + hat + tip),
            .spin: spin, .extra: extra, .tool: held, .armNear: near,
        ]
    }
}

enum Puppet {
    static let wheel = CGPoint(x: 13.5, y: 14.5)

    static func pose(_ act: Act, _ phase: Double, hat: Hat) -> [PartID: Joint] {
        let u = CGFloat(phase)
        let a = sin(tau * u)
        let b = sin(2 * tau * u)
        var rig = Rig()
        switch act {
        case .stand:
            rig.lean = 0.012 * a
            rig.swing(near: 0.06, far: -0.08)
            rig.tip = 0.06 * a

        case .walk:
            rig.pelvis.y += 0.9 * (1 - abs(a))
            rig.lean = -0.07
            rig.legN = 0.55 * a
            rig.legF = -0.55 * a
            rig.swing(near: -0.45 * a, far: 0.45 * a)
            rig.head = 0.03 * b
            rig.hat = -0.04 * b
            rig.tip = 0.3 * sin(2 * tau * u - 1)

        case .carry:
            rig.pelvis.y += 0.7 * (1 - abs(a))
            rig.lean = 0.1
            rig.legN = 0.42 * a
            rig.legF = -0.42 * a
            let grip = rig.pelvis + pt(8.6, 10.6 + 0.4 * b)
            rig.reachNear(grip)
            rig.reachFar(grip + pt(4.5, 0.4))
            rig.tool = Joint(r: 0.05 * b)
            rig.tip = 0.25 * sin(2 * tau * u - 1)

        case .hammer:
            let raised: CGFloat
            let arm: CGFloat
            if u < 0.55 {
                raised = ease(u / 0.55)
                arm = 1.05 + 1.5 * raised
            } else if u < 0.68 {
                let k = (u - 0.55) / 0.13
                raised = 1 - k * k
                arm = 1 + 1.55 * raised
            } else {
                let k = (u - 0.68) / 0.32
                raised = 0
                arm = 1 + 0.05 * k + 0.14 * sin(.pi * k) * (1 - k)
            }
            rig.lean = -0.13 + 0.1 * raised
            rig.pelvis.y += 0.5 * raised
            rig.armN = Joint(r: arm)
            rig.reachFar(pt(12.6, 10.6))
            rig.tool = Joint(r: arm - .pi / 2 + 0.5 * raised)
            rig.head = -0.12 + 0.1 * raised
            rig.hat = u > 0.68 ? -0.1 * sin(.pi * (u - 0.68) / 0.32) : 0
            rig.tip = 0.35 * sin(tau * (u - 0.22))
            if u > 0.67, u < 0.86 {
                let k = (u - 0.67) / 0.19
                rig.extra = Joint(p: pt(19.6, 14.4), r: k, scale: 0.5 + 0.7 * k, opacity: 1 - k)
            }

        case .crank:
            let angle = -tau * u
            let handle = wheel + turn(pt(3.6, 0), angle)
            rig.pelvis.x += 0.9 * cos(angle)
            rig.pelvis.y += 0.35 * sin(angle)
            rig.lean = -0.2 - 0.05 * cos(angle)
            rig.reachNear(handle)
            rig.reachFar(pt(11, 18.2))
            rig.head = -0.04
            rig.tip = 0.3 * sin(angle - 1)
            rig.spin = Joint(p: wheel, r: angle)
            let v = (2 * u).truncatingRemainder(dividingBy: 1)
            rig.extra = Joint(
                p: pt(17.4 + 2 * v, 25 + 9 * v), scale: 0.5 + 0.9 * v, opacity: min(1, 5 * v) * (1 - v))

        case .read:
            rig.lean = -0.06
            rig.pelvis.y += 0.25 * a
            let book = rig.pelvis + pt(7.6, 10.8)
            rig.reachNear(book)
            rig.reachFar(book + pt(3.2, 0.6))
            if u > 0.8, u < 0.94 {
                let k = sin(.pi * (u - 0.8) / 0.14)
                rig.reachFar(book + pt(3.2 - 2 * k, 0.6 + 6 * k))
            }
            rig.tool = Joint(r: 0.5)
            rig.head = -0.24 + 0.05 * sin(3 * tau * u)
            rig.tip = 0.15 * sin(3 * tau * u - 1)

        case .spy:
            rig.lean = 0.05 + 0.1 * a
            rig.head = 0.12 * a
            rig.pelvis.y += 0.8 * max(0, a)
            let aim = rig.lean + rig.head + 0.06
            rig.reachNear(rig.face(pt(5.4, 7.3)) + turn(pt(5.5, -2), aim))
            rig.tool = Joint(r: aim)
            rig.armF = Joint(r: -0.35)
            rig.tip = -0.3 * cos(tau * u)

        case .wave(let level):
            rig.head = 0.12
            rig.tip = 0.3 * sin(tau * u - 1.1)
            if level == 0 {
                rig.lean = 0.04 * a
                rig.armN = Joint(r: 2.2 + 0.28 * a, stretch: 1.15)
                rig.armF = Joint(r: -0.15)
            } else if level == 1 {
                rig.pelvis.y += 0.9 + 0.5 * b
                rig.lean = 0.07 * a
                rig.armN = Joint(r: 2.3 + 0.3 * a, stretch: 1.2)
                rig.armF = Joint(r: -0.3 - 0.2 * a)
                rig.tool = Joint(r: rig.armN.r - .pi / 2 + 0.3 * sin(tau * u - 1.1))
            } else {
                let hop = max(0, a)
                rig.pelvis.y += 5.5 * hop
                rig.legN = 0.5 * hop
                rig.legF = -0.4 * hop
                rig.lean = 0.08 * a
                rig.armN = Joint(r: 2.35 + 0.35 * a, stretch: 1.25)
                rig.armF = Joint(r: 1.75 - 0.4 * a, stretch: 1.1)
                rig.tool = Joint(r: rig.armN.r - .pi / 2 + 0.4 * sin(tau * u - 1.2), scale: 1.3)
                rig.hat = 0.12 * sin(tau * u - 1.6)
            }

        case .present:
            rig.lean = 0.09
            rig.head = 0.1
            if u > 0.5, u < 0.7 { rig.pelvis.y += 1.2 * abs(sin(tau * (u - 0.5) / 0.2)) }
            rig.swing(near: 1.3 + 0.12 * a, far: -0.45)
            rig.tip = 0.12 * b
            rig.extra = Joint(p: pt(19, 21.5 + 0.8 * a), r: 0.4 * a, scale: 0.8 + 0.2 * b)

        case .sit:
            rig.pelvis = pt(0, 4.4)
            rig.lean = 0.05 + 0.02 * a
            rig.legN = 0.1 + 0.26 * b
            rig.legF = 0.1 + 0.26 * sin(2 * tau * u - 2.2)
            rig.swing(near: -0.3, far: 0.4)
            rig.head = 0.1 * sin(tau * u - 0.5)
            rig.tip = 0.2 * sin(2 * tau * u - 1)

        case .nap:
            rig.pelvis = pt(-2, 2.8)
            rig.lean = 0.42 + 0.02 * a
            rig.head = -0.72 + 0.03 * a
            rig.hat = -0.5
            rig.legN = 1.47
            rig.legF = 1.62
            rig.reachNear(rig.pelvis + pt(4.5, 5 + 0.3 * a))
            rig.reachFar(rig.pelvis + pt(-7.5, -2.2))
            rig.tip = -0.25
            let k = u < 0.82 ? ease(u / 0.82) : 1 - (u - 0.82) / 0.18
            rig.extra = Joint(
                p: rig.face(pt(9.2, 3.2)) + pt(1.2 * k, 1.4 * k), scale: 0.25 + 0.75 * k, opacity: 0.9)

        case .float:
            rig.lean = 0.06 * sin(tau * u - 0.5)
            rig.head = 0.15
            rig.legN = 0.15 + 0.12 * a
            rig.legF = -0.1 + 0.12 * sin(tau * u - 1)
            rig.armN = Joint(r: 2.55 + 0.05 * a, stretch: 1.2)
            rig.armF = Joint(r: 0.2)
            rig.tool = Joint(r: 0.08 * a)
        }
        return rig.joints(hatApex: apex(hat))
    }

    static func apex(_ hat: Hat) -> CGPoint {
        switch hat {
        case .cone: pt(-4.7, 19)
        case .beanie: pt(-0.8, 11.2)
        case .brim: pt(-6.2, 4.5)
        case .tall: pt(-1.5, 15)
        case .nightcap: pt(-2.2, 8.5)
        case .helmet: pt(-3.4, 8.6)
        }
    }

    static func shapes(_ part: PartID, look: Look, act: Act) -> [Ink] {
        switch part {
        case .legNear, .legFar:
            return [
                Ink(path: capsule(pt(0, 0.5), pt(0, -7), 4.4), fill: Paint.trousers),
                Ink(path: box(-2.4, -9.2, 7.2, 3.6, 1.8), fill: look.codex ? Paint.steel : Paint.boot),
            ]
        case .armNear, .armFar:
            return [
                Ink(path: capsule(pt(0, 0), pt(0, -7.4), 4), fill: look.tunic),
                Ink(path: circle(pt(0, -armLength), 2.1), fill: look.codex ? Paint.cream : look.skin),
            ]
        case .body:
            let w = look.girth
            let path = CGMutablePath()
            path.move(to: pt(-6.2 * w, -1.5))
            path.addQuadCurve(to: pt(-4.2, 12), control: pt(-6.6 * w, 7))
            path.addQuadCurve(to: pt(4.6, 12), control: pt(0.2, 18.5))
            path.addQuadCurve(to: pt(6.4 * w, -1.5), control: pt(7 * w, 7))
            path.addQuadCurve(to: pt(-6.2 * w, -1.5), control: pt(0, -3.4))
            path.closeSubpath()
            let belt = Ink(path: capsule(pt(-5.6 * w, 3.2), pt(6 * w, 3.2), 1.5), fill: Paint.cream, width: 0.6)
            guard look.codex else { return [Ink(path: path, fill: look.tunic), belt] }
            return [
                Ink(path: box(-11.2, 2.4, 7.4, 11.4, 2), fill: Paint.steel),
                Ink(path: circle(pt(-8.6, 10.6), 1.1), fill: Paint.star, width: 0.5),
                Ink(path: path, fill: look.tunic), belt,
            ]
        case .head:
            var inks = [
                Ink(path: circle(pt(7.3, 5.2), 1.6), fill: look.skin),
                Ink(path: circle(headCentre, 6), fill: look.skin),
                Ink(path: circle(pt(2.6, 3.9), 1.4), fill: rgb(0xf08a7a, 0.55), stroke: nil),
                Ink(path: circle(pt(4.6, 7), 0.95), fill: Paint.ink, stroke: nil),
            ]
            if look.beard > 0 {
                let path = CGMutablePath()
                let end = look.beard == 1 ? pt(4.2, -2.6) : pt(5, -7.6)
                path.move(to: pt(-3.2, 3.6))
                path.addQuadCurve(to: end, control: pt(-1.6, -2.4))
                path.addQuadCurve(to: pt(7, 3.6), control: pt(7.6, -0.6))
                path.addQuadCurve(to: pt(-3.2, 3.6), control: pt(2, 6.4))
                path.closeSubpath()
                inks.append(Ink(path: path, fill: Paint.cream))
            }
            return inks
        case .hat: return hat(look)
        case .tip: return tip(look)
        case .tool: return tool(look, act)
        case .prop: return prop(look, act)
        case .spin:
            guard act == .crank else { return [] }
            let spokes = CGMutablePath()
            for k in 0..<3 {
                let v = turn(pt(4.6, 0), CGFloat(k) * .pi / 3)
                spokes.move(to: pt(-v.x, -v.y))
                spokes.addLine(to: v)
            }
            return [
                Ink(path: circle(.zero, 4.8), fill: Paint.cream),
                Ink(path: spokes, fill: nil, width: 0.7),
                Ink(path: circle(pt(3.6, 0), 1.5), fill: Paint.signal, width: 0.6),
            ]
        case .extra:
            switch act {
            case .crank: return [Ink(path: circle(.zero, 2.4), fill: Paint.cream, width: 0.6)]
            case .nap: return [Ink(path: circle(.zero, 2.7), fill: rgb(0xdff1fb, 0.85), width: 0.6)]
            case .present: return [Ink(path: star(6.4, 2, points: 4), fill: Paint.star, width: 0.8)]
            case .hammer: return [Ink(path: star(3.6, 1.2, points: 5), fill: Paint.star, width: 0.5)]
            default: return []
            }
        }
    }

    private static func hat(_ look: Look) -> [Ink] {
        let c = look.hatColour
        let path = CGMutablePath()
        switch look.hat {
        case .cone:
            path.move(to: pt(-8, 2.2))
            path.addQuadCurve(to: pt(-4.7, 19), control: pt(-7.6, 11))
            path.addQuadCurve(to: pt(7.4, 3.6), control: pt(1.8, 9))
            path.addQuadCurve(to: pt(-8, 2.2), control: pt(-0.2, 1.2))
            path.closeSubpath()
            return [Ink(path: path, fill: c)]
        case .beanie:
            path.move(to: pt(-7.8, 1.6))
            path.addCurve(to: pt(6.6, 2.6), control1: pt(-8.2, 14), control2: pt(7.3, 14))
            path.addQuadCurve(to: pt(-7.8, 1.6), control: pt(-0.6, 0.6))
            path.closeSubpath()
            return [
                Ink(path: path, fill: c),
                Ink(path: capsule(pt(-7.3, 2.6), pt(6.3, 3.6), 3.2), fill: look.tunic),
            ]
        case .brim:
            path.move(to: pt(-6.2, 3.5))
            path.addCurve(to: pt(5.3, 4.3), control1: pt(-6, 11.5), control2: pt(5, 12))
            path.closeSubpath()
            return [
                Ink(path: path, fill: c),
                Ink(path: capsule(pt(-11.7, 2.6), pt(10.8, 4), 2.4), fill: c),
                Ink(path: capsule(pt(-5.8, 5), pt(4.9, 5.7), 1.3), fill: look.tunic, width: 0.5),
            ]
        case .tall:
            path.move(to: pt(-7.2, 2.4))
            path.addLine(to: pt(-5.6, 13.6))
            path.addQuadCurve(to: pt(3.6, 14.4), control: pt(-1.2, 16.4))
            path.addLine(to: pt(6.2, 3.4))
            path.addQuadCurve(to: pt(-7.2, 2.4), control: pt(-0.6, 1.2))
            path.closeSubpath()
            return [
                Ink(path: path, fill: c),
                Ink(path: capsule(pt(-6.4, 4.6), pt(5.4, 5.5), 2), fill: Paint.cream, width: 0.6),
            ]
        case .nightcap:
            path.move(to: pt(-7.8, 1.6))
            path.addCurve(to: pt(6.6, 2.6), control1: pt(-8, 11.5), control2: pt(7, 11.5))
            path.addQuadCurve(to: pt(-7.8, 1.6), control: pt(-0.6, 0.6))
            path.closeSubpath()
            return [
                Ink(path: path, fill: c),
                Ink(path: capsule(pt(-7.3, 2.4), pt(6.3, 3.4), 2.6), fill: Paint.cream, width: 0.6),
            ]
        case .helmet:
            path.move(to: pt(7.6, 1.4))
            path.addCurve(to: pt(-7.8, 0.6), control1: pt(8, 12.6), control2: pt(-8.2, 12.6))
            path.addLine(to: pt(-7.2, -4.6))
            path.addQuadCurve(to: pt(-1.6, 0.8), control: pt(-2.4, -4.8))
            path.closeSubpath()
            return [
                Ink(path: path, fill: c),
                Ink(path: capsule(pt(0.6, 1.6), pt(9.2, 2.2), 2.2), fill: Paint.steel, width: 0.7),
                Ink(path: circle(pt(-2.4, -0.6), 2.3), fill: Paint.steel, width: 0.7),
            ]
        }
    }

    private static func tip(_ look: Look) -> [Ink] {
        switch look.hat {
        case .cone:
            return [
                Ink(path: capsule(pt(0.6, -0.8), pt(-1.8, 0.8), 2.2), fill: look.hatColour),
                Ink(path: circle(pt(-3, 1.6), 2.5), fill: Paint.cream),
            ]
        case .beanie:
            return [Ink(path: circle(pt(0, 1.4), 2.7), fill: Paint.cream)]
        case .brim:
            let path = CGMutablePath()
            path.move(to: pt(0.5, 1))
            path.addLine(to: pt(-6.5, 0.6))
            path.addLine(to: pt(-4.8, -1))
            path.addLine(to: pt(-6, -3))
            path.addLine(to: pt(0.5, -1))
            path.closeSubpath()
            return [Ink(path: path, fill: look.tunic, width: 0.6)]
        case .tall:
            let cord = CGMutablePath()
            cord.move(to: .zero)
            cord.addQuadCurve(to: pt(-5.5, -3), control: pt(-4.5, 1))
            return [
                Ink(path: cord, fill: nil, width: 0.8),
                Ink(path: capsule(pt(-5.5, -3), pt(-5.8, -6.4), 2.2), fill: Paint.cream, width: 0.6),
            ]
        case .nightcap:
            let path = CGMutablePath()
            path.move(to: pt(3.4, -1.4))
            path.addQuadCurve(to: pt(-9.4, -4.2), control: pt(-3.8, 5.4))
            path.addQuadCurve(to: pt(-2.6, -3.6), control: pt(-5.4, -0.6))
            path.closeSubpath()
            return [
                Ink(path: path, fill: look.hatColour),
                Ink(path: circle(pt(-10, -5.4), 2.4), fill: Paint.cream),
            ]
        case .helmet:
            let wire = CGMutablePath()
            wire.move(to: pt(0, -1))
            wire.addQuadCurve(to: pt(-1.6, 6.4), control: pt(0.6, 3))
            return [
                Ink(path: wire, fill: nil, width: 0.9),
                Ink(path: circle(pt(-1.8, 7.6), 1.9), fill: Paint.star, width: 0.7),
            ]
        }
    }

    private static func tool(_ look: Look, _ act: Act) -> [Ink] {
        switch act {
        case .hammer:
            return [
                Ink(path: capsule(pt(-2, 0), pt(8, 0), 1.7), fill: Paint.wood, width: 0.6),
                Ink(path: box(6.6, -4, 4.4, 8, 1.2), fill: Paint.steel),
            ]
        case .read:
            return [
                Ink(path: box(-3.4, 5.6, 8, 1.8, 0.6), fill: Paint.cream, width: 0.6),
                Ink(path: box(-4.4, -1.4, 9.6, 7.6, 1.1), fill: rgb(0xc24e43)),
                Ink(path: capsule(pt(-1.6, 2.4), pt(2.6, 2.4), 0.9), fill: Paint.cream, stroke: nil),
            ]
        case .spy:
            return [
                Ink(path: capsule(pt(-3.6, 0), pt(4, 0), 3), fill: Paint.brass),
                Ink(path: box(3.4, -2.6, 6.4, 5.2, 1.2), fill: Paint.brass),
                Ink(path: box(9.4, -3, 1.8, 6, 0.8), fill: Paint.cream, width: 0.6),
            ]
        case .carry:
            let planks = CGMutablePath()
            planks.move(to: pt(-3, -3))
            planks.addLine(to: pt(8, -3))
            planks.move(to: pt(2.5, -7.4))
            planks.addLine(to: pt(2.5, 1.4))
            return [
                Ink(path: box(-3, -7.4, 11, 8.8, 1), fill: Paint.wood),
                Ink(path: planks, fill: nil, width: 0.6),
            ]
        case .wave(let level) where level > 0:
            let pennant = CGMutablePath()
            pennant.move(to: pt(13.4, 0.5))
            pennant.addLine(to: pt(6.2, 0.5))
            pennant.addQuadCurve(to: pt(11.4, 8.4), control: pt(8.6, 5.4))
            pennant.addQuadCurve(to: pt(13.4, 0.5), control: pt(11.4, 4))
            pennant.closeSubpath()
            return [
                Ink(path: capsule(pt(-1.5, 0), pt(13.6, 0), 1.4), fill: Paint.wood, width: 0.6),
                Ink(path: pennant, fill: Paint.signal),
            ]
        case .float:
            let string = CGMutablePath()
            string.move(to: .zero)
            string.addQuadCurve(to: pt(0, 16), control: pt(2, 8))
            let knot = CGMutablePath()
            knot.move(to: pt(0, 17))
            knot.addLine(to: pt(-1.5, 15.2))
            knot.addLine(to: pt(1.5, 15.2))
            knot.closeSubpath()
            return [
                Ink(path: string, fill: nil, width: 0.7),
                Ink(path: knot, fill: look.hatColour, width: 0.6),
                Ink(
                    path: CGPath(ellipseIn: CGRect(x: -6.5, y: 16.6, width: 13, height: 15.6), transform: nil),
                    fill: look.hatColour),
                Ink(path: capsule(pt(-3.2, 26), pt(-2, 28.4), 1.6), fill: rgb(0xffffff, 0.7), stroke: nil),
            ]
        default: return []
        }
    }

    private static func prop(_ look: Look, _ act: Act) -> [Ink] {
        switch act {
        case .hammer:
            return [
                Ink(path: box(11.6, 0, 10, 9.4, 1.6), fill: Paint.wood),
                Ink(
                    path: CGPath(ellipseIn: CGRect(x: 11.6, y: 7.6, width: 10, height: 3.6), transform: nil),
                    fill: Paint.woodLight),
                Ink(path: capsule(pt(16.8, 9.4), pt(16.8, 11.6), 0.9), fill: Paint.steel, width: 0.5),
            ]
        case .crank:
            return [
                Ink(path: box(9.6, 0, 2.4, 3.4, 0.6), fill: Paint.trousers),
                Ink(path: box(17, 0, 2.4, 3.4, 0.6), fill: Paint.trousers),
                Ink(path: box(15.6, 18, 3.4, 5, 0.6), fill: Paint.trousers),
                Ink(path: box(14.8, 22.2, 5, 1.8, 0.8), fill: Paint.steel),
                Ink(path: box(8.4, 2.6, 12.2, 16.6, 2.6), fill: Paint.steel),
                Ink(path: capsule(pt(10.6, 5.6), pt(18.4, 5.6), 1.2), fill: look.hatColour, width: 0.5),
            ]
        case .present:
            let bow = CGMutablePath()
            bow.addEllipse(in: CGRect(x: 14.4, y: 11.8, width: 4.6, height: 3.8))
            bow.addEllipse(in: CGRect(x: 18.6, y: 11.8, width: 4.6, height: 3.8))
            return [
                Ink(path: box(12, 0, 13.6, 12, 1.4), fill: rgb(0xe3b877)),
                Ink(path: box(17.5, 0, 2.6, 12, 0), fill: look.hatColour, width: 0.6),
                Ink(path: bow, fill: look.hatColour, width: 0.7),
            ]
        default: return []
        }
    }

    private static func circle(_ c: CGPoint, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r), transform: nil)
    }

    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(
            roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
            transform: nil)
    }

    private static func capsule(_ a: CGPoint, _ b: CGPoint, _ width: CGFloat) -> CGPath {
        let line = CGMutablePath()
        line.move(to: a)
        line.addLine(to: b)
        return line.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 4)
    }

    private static func star(_ outer: CGFloat, _ inner: CGFloat, points: Int) -> CGPath {
        let path = CGMutablePath()
        for k in 0..<(points * 2) {
            let v = turn(pt(0, k % 2 == 0 ? outer : inner), CGFloat(k) * .pi / CGFloat(points))
            if k == 0 { path.move(to: v) } else { path.addLine(to: v) }
        }
        path.closeSubpath()
        return path
    }
}
