import AppKit
import VigieCore

@MainActor
final class DiverLayer {
    let root = CALayer()
    private(set) var resident: Resident
    private(set) var act: Act
    private(set) var isHeld = false
    private(set) var dodging = false
    let lane: Lane
    private(set) var stay: Stay

    private let clips: Clips
    private let still: Bool
    private let bob = CALayer()
    private let facing = CALayer()
    private let sprite = CALayer()
    private var bubbles: [CALayer] = []
    private var fish: [CALayer] = []

    private struct Trip {
        var from: CGFloat
        var to: CGFloat
        var start: CFTimeInterval
        var duration: CFTimeInterval
        var eased: Bool
        var entrance: CGFloat = 0
    }
    private var trip: Trip
    private var actChangedAt: CFTimeInterval = 0
    private var heading: CGFloat = 1
    private let gait: CGFloat

    init(
        _ resident: Resident, lane: Lane, stay: Stay, clips: Clips, still: Bool, now: CFTimeInterval,
        enters: Bool
    ) {
        self.resident = resident
        self.lane = lane
        self.stay = stay
        self.clips = clips
        self.still = still
        act = Act(resident.state, kind: resident.kind, urgency: resident.urgency(now: .now))
        gait = CGFloat(stableHash(resident.id) % 100) / 100
        let depth = act.isUpright ? stay.middle : stay.from + (stay.to - stay.from) * gait
        trip = Trip(from: depth, to: depth, start: now, duration: 0, eased: true)
        if enters, !still {
            trip.duration = 2.4
            trip.entrance = -Lane.margin - 60
        }
        actChangedAt = -100

        for layer in [root, bob, facing, sprite] { layer.actions = Self.noActions }
        root.addSublayer(bob)
        bob.addSublayer(facing)
        facing.addSublayer(sprite)
        for _ in 0..<3 {
            let bubble = CALayer()
            bubble.actions = Self.noActions
            bubble.contents = clips.bubble
            bubbles.append(bubble)
            bob.insertSublayer(bubble, at: 0)
        }
        dress()
        travel(now)
        herd()
    }

    static let noActions: [String: any CAAction] = Dictionary(
        uniqueKeysWithValues: [
            "position", "bounds", "contents", "transform", "opacity", "sublayers", "onOrderIn", "onOrderOut",
            "hidden",
        ]
        .map { ($0, NSNull()) })

    // MARK: Where he is

    private func depth(_ now: CFTimeInterval) -> CGFloat { trip.from + (trip.to - trip.from) * progress(now) }

    private func progress(_ now: CFTimeInterval) -> CGFloat {
        guard trip.duration > 0 else { return 1 }
        let t = min(1, max(0, (now - trip.start) / trip.duration))
        return trip.eased ? t * t * (3 - 2 * t) : t
    }

    private func isTravelling(_ now: CFTimeInterval) -> Bool { now < trip.start + trip.duration }

    private func place(_ depth: CGFloat) -> CGPoint {
        if act.isUpright {
            let lift: CGFloat = depth > lane.cornerDepth - 40 && act != .rest ? 8 : 0
            return lane.point(depth, inset: lift)
        }
        return lane.point(depth, inset: 12 + 5 * sin(depth / 48 + gait * 6))
    }

    func position(_ now: CFTimeInterval) -> CGPoint {
        var point = place(depth(now))
        point.x += trip.entrance * (1 - progress(now)) * (lane.side == .left ? 1 : -1)
        return point
    }

    var home: CGPoint { lane.point(act.isUpright ? stay.middle : depth(CACurrentMediaTime())) }

    var silhouette: CGRect {
        let now = CACurrentMediaTime()
        let art = DiverArt(outfit: Outfit(resident.role), act: act)
        let ink = (0..<8).reduce(CGRect.null) { $0.union(art.sketch(CGFloat($1) / 8).bounds) }
        let at = position(now)
        let tilt = act.isUpright ? 0 : pitch(at: depth(now), outbound: trip.to >= trip.from)
        return ink.applying(
            CGAffineTransform(rotationAngle: tilt)
                .concatenating(CGAffineTransform(scaleX: DiverArt.scale * heading, y: DiverArt.scale))
                .concatenating(CGAffineTransform(translationX: at.x, y: at.y)))
    }

    // Centre of the visible body, in overlay coordinates.
    func body(_ now: CFTimeInterval) -> CGPoint {
        let at = position(now)
        return act.isUpright ? CGPoint(x: at.x, y: at.y + 7) : CGPoint(x: at.x + heading * 4, y: at.y + 2)
    }

    // MARK: Changes

    func update(_ next: Resident, stay nextStay: Stay, now: CFTimeInterval) {
        let previous = resident
        resident = next
        if next.role.team != previous.role.team || next.helpers != previous.helpers { herd() }

        var wanted = Act(next.state, kind: next.kind, urgency: next.urgency(now: .now))
        // Tools change every few seconds; a prop that flickers reads as noise, so each one stays a while.
        let sameJob = next.state == .working && previous.state == .working
        if sameJob, now - actChangedAt < 7 { wanted = act }
        let moved = nextStay != stay
        stay = nextStay
        guard !isHeld else {
            if wanted != act, next.state != previous.state { change(to: wanted, now) }
            return
        }
        if wanted != act { change(to: wanted, now) }
        if dodging { return }
        if act.isUpright {
            if next.state != .working {
                if moved || (abs(trip.to - stay.middle) > 1) { glide(to: stay.middle, now) }
            } else if moved, depth(now) < stay.from - 20 || depth(now) > stay.to + 20 {
                glide(to: min(max(depth(now), stay.from), stay.to), now)
            } else if isTravelling(now), !trip.eased {
                halt(now)
            }
        } else if !still {
            patrol(now, moved: moved)
        } else if moved {
            glide(to: stay.middle, now)
        }
    }

    func rehearse(_ other: Act) { change(to: other, CACurrentMediaTime()) }

    private func change(to wanted: Act, _ now: CFTimeInterval) {
        act = wanted
        actChangedAt = now
        dress()
        if !still {
            let settle = CASpringAnimation(keyPath: "transform.scale")
            settle.fromValue = 0.82
            settle.toValue = 1
            settle.damping = 9
            settle.stiffness = 140
            settle.duration = settle.settlingDuration
            bob.add(settle, forKey: "settle")
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.35
            sprite.add(fade, forKey: "change")
        }
        travel(now)
    }

    private func patrol(_ now: CFTimeInterval, moved: Bool) {
        let here = depth(now)
        let inside = here >= stay.from - 4 && here <= stay.to + 4
        if isTravelling(now), !moved || inside, trip.to >= stay.from - 4, trip.to <= stay.to + 4 { return }
        let goal = abs(here - stay.to) > abs(here - stay.from) ? stay.to : stay.from
        guard abs(goal - here) > 6 else { return }
        swim(to: goal, now)
    }

    private func swim(to goal: CGFloat, _ now: CFTimeInterval) {
        let here = depth(now)
        let speed: CGFloat = act == .scooter ? 34 : 15 + 5 * gait
        trip = Trip(from: here, to: goal, start: now, duration: abs(goal - here) / speed, eased: false)
        travel(now)
    }

    private func glide(to goal: CGFloat, _ now: CFTimeInterval) {
        let here = depth(now)
        let length = abs(goal - here)
        guard length > 1 else { return }
        trip = Trip(
            from: here, to: goal, start: now, duration: still ? 0 : max(0.9, length / 62), eased: true)
        travel(now)
    }

    private func halt(_ now: CFTimeInterval) {
        let here = depth(now)
        trip = Trip(from: here, to: here, start: now, duration: 0, eased: true)
        travel(now)
    }

    func hold(_ now: CFTimeInterval) {
        isHeld = true
        halt(now)
    }

    func release(_ now: CFTimeInterval) {
        guard isHeld else { return }
        isHeld = false
        resume(now)
    }

    func resume(_ now: CFTimeInterval) {
        dodging = false
        if act.isUpright {
            if resident.state != .working { glide(to: stay.middle, now) }
        } else if !still {
            patrol(now, moved: true)
        }
    }

    func makeWay(from pointer: CGPoint, _ now: CFTimeInterval) {
        isHeld = false
        dodging = true
        let here = depth(now)
        let choices = [here - 120, here + 120].map { min(max($0, 80), lane.length - 20) }
        func gap(_ depth: CGFloat) -> CGFloat {
            let at = lane.point(depth)
            return hypot(at.x - pointer.x, at.y - pointer.y)
        }
        glide(to: gap(choices[0]) > gap(choices[1]) ? choices[0] : choices[1], now)
    }

    // A pointer that rests in the way of a swimmer turns him round before he reaches it.
    func turnsBack(from pointer: CGPoint, _ now: CFTimeInterval) -> Bool {
        guard !act.isUpright, !isHeld, !dodging, isTravelling(now) else { return false }
        let ahead = lane.point(depth(now + 2.5))
        let near = body(now)
        let gapAhead = hypot(ahead.x - pointer.x, ahead.y - pointer.y)
        guard gapAhead < 62, gapAhead < hypot(near.x - pointer.x, near.y - pointer.y) else { return false }
        swim(to: trip.to > trip.from ? stay.from : stay.to, now)
        return true
    }

    func leave() {
        CATransaction.begin()
        CATransaction.setCompletionBlock { [root] in MainActor.assumeIsolated { root.removeFromSuperlayer() }
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = still ? 0.01 : 0.9
        root.opacity = 0
        root.add(fade, forKey: "leave")
        CATransaction.commit()
    }

    // MARK: Layers

    private static let calm = CAFrameRateRange(minimum: 8, maximum: 20, preferred: 12)
    private static let smooth = CAFrameRateRange(minimum: 20, maximum: 40, preferred: 30)

    private func dress() {
        let clip = clips.clip(resident.role, act)
        let scale = DiverArt.scale
        sprite.bounds = CGRect(
            x: 0, y: 0, width: clip.canvas.width * scale, height: clip.canvas.height * scale)
        sprite.anchorPoint = CGPoint(
            x: -clip.canvas.minX / clip.canvas.width, y: -clip.canvas.minY / clip.canvas.height)
        sprite.contents = clip.frames[0]
        guard !still else { return }
        let animation = clip.animation
        animation.timeOffset = clip.duration * gait
        sprite.add(animation, forKey: "act")

        let bobbing = CABasicAnimation(keyPath: "position.y")
        bobbing.fromValue = -1.6
        bobbing.toValue = 1.6
        bobbing.duration = 2.4 + gait
        bobbing.autoreverses = true
        bobbing.repeatCount = .infinity
        bobbing.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bobbing.preferredFrameRateRange = Self.calm
        bob.add(bobbing, forKey: "bob")
    }

    private func pitch(at depth: CGFloat, outbound: Bool) -> CGFloat {
        let climb = lane.pitch(depth)
        let sway = 0.1 * cos(depth / 48 + gait * 6)
        return (outbound ? climb : -climb) + sway
    }

    private func travel(_ now: CFTimeInterval) {
        let inward: CGFloat = lane.side == .left ? 1 : -1
        let outbound = trip.to >= trip.from
        let before = heading
        if act.isUpright {
            heading = act == .slate || act == .conduct ? inward : 1
        } else {
            heading = outbound ? inward : -inward
        }
        facing.transform = CATransform3DMakeScale(heading, 1, 1)
        if before != heading, !still {
            let turn = CABasicAnimation(keyPath: "transform.scale.x")
            turn.fromValue = before
            turn.toValue = heading
            turn.duration = 0.45
            turn.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            facing.add(turn, forKey: "turn")
        }

        let steps = 32
        let times = (0...steps).map { trip.start + trip.duration * Double($0) / Double(steps) }
        let end = trip.start + trip.duration
        root.position = position(end)
        let tilt = act.isUpright ? 0 : pitch(at: trip.to, outbound: outbound)
        sprite.transform = CATransform3DMakeRotation(tilt, 0, 0, 1)
        root.removeAnimation(forKey: "travel")
        sprite.removeAnimation(forKey: "pitch")
        breathe(act.isUpright ? 0 : pitch(at: (trip.from + trip.to) / 2, outbound: outbound))
        guard trip.duration > 0, !still else { return }

        let path = CAKeyframeAnimation(keyPath: "position")
        path.values = times.map { NSValue(point: position($0)) }
        path.duration = trip.duration
        path.beginTime = trip.start
        path.preferredFrameRateRange = Self.smooth
        root.add(path, forKey: "travel")
        guard !act.isUpright else { return }
        let tilting = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        tilting.values = times.map { pitch(at: depth($0), outbound: outbound) }
        tilting.duration = trip.duration
        tilting.beginTime = trip.start
        tilting.preferredFrameRateRange = Self.calm
        sprite.add(tilting, forKey: "pitch")
    }

    private func breathe(_ tilt: CGFloat) {
        let art = DiverArt(outfit: Outfit(resident.role), act: act)
        let turned = CGAffineTransform(rotationAngle: tilt)
        let local = art.mouth.applying(turned)
        let mouth = CGPoint(x: local.x * DiverArt.scale * heading, y: local.y * DiverArt.scale)
        let busy = resident.state == .working
        let period = busy ? 3.4 : 7.0
        let drift = act.isUpright ? 5 : -heading * 13
        for (i, bubble) in bubbles.enumerated() {
            bubble.removeAllAnimations()
            bubble.isHidden = !busy && i > 0
            let size: CGFloat = [6.5, 4.6, 3.4][i]
            bubble.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            let step = CGFloat(i)
            let rise: CGFloat = 30 + 9 * step
            bubble.position = CGPoint(x: mouth.x + drift * (0.5 + 0.2 * step), y: mouth.y + 14 + 9 * step)
            bubble.opacity = 0.9
            guard !still else { continue }
            let path = CAKeyframeAnimation(keyPath: "position")
            path.values = (0...6).map { k in
                let t = CGFloat(k) / 6
                return NSValue(
                    point: CGPoint(
                        x: mouth.x + drift * t + 2.2 * sin(t * 9 + step * 2), y: mouth.y + rise * t))
            }
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.95, 0.9, 0]
            fade.keyTimes = [0, 0.12, 0.65, 1]
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.5
            grow.toValue = 1.15
            let life = CAAnimationGroup()
            life.animations = [path, fade, grow]
            life.duration = 2.1
            life.fillMode = .both
            let loop = CAAnimationGroup()
            loop.animations = [life]
            loop.duration = period
            loop.repeatCount = .infinity
            loop.timeOffset = period * gait - 0.28 * Double(i) + period
            loop.preferredFrameRateRange = Self.calm
            bubble.opacity = 0
            bubble.add(loop, forKey: "breath")
        }
    }

    private func herd() {
        fish.forEach { $0.removeFromSuperlayer() }
        // Four pilot fish read as a school; the bubble gives the exact number.
        let count = min(resident.helpers, 4)
        let clip = clips.fish(resident.role)
        let inward: CGFloat = lane.side == .left ? 18 : -18
        fish = (0..<count).map { i in
            let one = CALayer()
            one.actions = Self.noActions
            one.bounds = CGRect(origin: .zero, size: clip.canvas.size)
            one.contents = clip.frames[0]
            let start = 2 * CGFloat.pi * (CGFloat(i) / CGFloat(count) + gait)
            func at(_ a: CGFloat) -> CGPoint {
                CGPoint(x: inward + 40 * cos(a), y: 9 + 27 * sin(a) + 3 * sin(a * 3))
            }
            one.position = at(start)
            one.transform = CATransform3DMakeScale(sin(start) > 0 ? -1 : 1, 1, 1)
            if !still {
                let steps = 36
                let angles = (0...steps).map { start + 2 * .pi * CGFloat($0) / CGFloat(steps) }
                let orbit = CAKeyframeAnimation(keyPath: "position")
                orbit.values = angles.map { NSValue(point: at($0)) }
                let turn = CAKeyframeAnimation(keyPath: "transform.scale.x")
                turn.values = angles.map { max(-1, min(1, -4 * sin($0))) }
                let loop = CAAnimationGroup()
                loop.animations = [orbit, turn]
                loop.duration = 11
                loop.repeatCount = .infinity
                loop.preferredFrameRateRange = Self.smooth
                one.add(loop, forKey: "orbit")
                one.add(clip.animation, forKey: "tail")
            }
            bob.insertSublayer(one, at: 0)
            return one
        }
    }
}
