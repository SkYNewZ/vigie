import AppKit
import VigieCore

@MainActor
final class DiverLayer {
    let root = CALayer()
    private(set) var resident: Resident
    private(set) var act: Act
    private(set) var isHeld = false
    let lane: Lane
    private(set) var stay: Stay

    private let clips: Clips
    private let still: Bool
    private let bob = CALayer()
    private let facing = CALayer()
    let sprite = CALayer()
    // Inside the sprite so that it follows him, turned back so that it always reads upright.
    private let hook = CALayer()
    let badge = CALayer()
    private var bubbles: [CALayer] = []
    private var fish: [CALayer] = []

    private struct Trip {
        var from: CGFloat
        var to: CGFloat
        var insetFrom: CGFloat = 0
        var insetTo: CGFloat = 0
        var start: CFTimeInterval
        var duration: CFTimeInterval
        var eased: Bool
    }
    private var trip: Trip
    private var outbound = true
    // The tallest act, the buoy wave, covers 93 points; the rest is the catcher's slack and the bobbing.
    private static let aside: CGFloat = 100
    private var actChangedAt: CFTimeInterval = 0
    private var heading: CGFloat = 1
    private(set) var clip: Clip
    private var played = 0.0
    private var playingSince: CFTimeInterval?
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
        clip = clips.clip(resident.role, act)
        let depth = act.pace == nil || still ? stay.middle : stay.from + (stay.to - stay.from) * gait
        trip = Trip(from: depth, to: depth, start: now, duration: 0, eased: true)
        if enters, !still {
            trip.duration = 2.4
            trip.insetFrom = -Lane.margin - 60
        }
        actChangedAt = -100
        played = still ? 0 : clip.duration * gait

        for layer in [root, bob, facing, sprite, hook, badge] { layer.actions = Self.noActions }
        root.addSublayer(bob)
        bob.addSublayer(facing)
        facing.addSublayer(sprite)
        sprite.addSublayer(hook)
        hook.addSublayer(badge)
        badge.bounds = CGRect(x: 0, y: 0, width: Badges.side, height: Badges.side)
        for _ in 0..<3 {
            let bubble = CALayer()
            bubble.actions = Self.noActions
            bubble.contents = clips.bubble
            bubbles.append(bubble)
            bob.insertSublayer(bubble, at: 0)
        }
        dress(now)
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

    func inset(_ now: CFTimeInterval) -> CGFloat {
        trip.insetFrom + (trip.insetTo - trip.insetFrom) * progress(now)
    }

    private func progress(_ now: CFTimeInterval) -> CGFloat {
        guard trip.duration > 0 else { return 1 }
        let t = min(1, max(0, (now - trip.start) / trip.duration))
        return trip.eased ? t * t * (3 - 2 * t) : t
    }

    var arrival: CFTimeInterval { trip.start + trip.duration }

    private func isTravelling(_ now: CFTimeInterval) -> Bool { now < arrival }

    var dodging: Bool { trip.insetTo > 0 }

    func isAside(_ now: CFTimeInterval) -> Bool { dodging && !isTravelling(now) }

    func position(_ now: CFTimeInterval) -> CGPoint {
        let depth = depth(now)
        let lift: CGFloat =
            if act.isUpright {
                depth > lane.cornerDepth - 40 ? act == .rest ? 3 : 8 : 0
            } else {
                12 + 5 * sin(depth / 48 + gait * 6)
            }
        return lane.point(depth, inset: lift + inset(now))
    }

    // Those who wait or rest have one spot; a worker belongs anywhere in his stay.
    private func berth(_ now: CFTimeInterval) -> CGFloat {
        resident.state == .working && !still ? min(max(depth(now), stay.from), stay.to) : stay.middle
    }

    func home(_ now: CFTimeInterval) -> CGPoint { lane.point(berth(now)) }

    private func placing(_ now: CFTimeInterval) -> CGAffineTransform {
        let at = position(now)
        let tilt = act.isUpright ? 0 : pitch(at: depth(now))
        return CGAffineTransform(rotationAngle: tilt)
            .concatenating(CGAffineTransform(scaleX: DiverArt.scale * heading, y: DiverArt.scale))
            .concatenating(CGAffineTransform(translationX: at.x, y: at.y))
    }

    func frame(_ now: CFTimeInterval) -> Int {
        clip.frame(at: played + (playingSince.map { max(0, now - $0) } ?? 0))
    }

    // What is drawn at this moment, in overlay coordinates.
    func silhouette(_ now: CFTimeInterval) -> Silhouette {
        var sketch = clip.sketches[frame(now)]
        if badge.contents != nil {
            sketch.ellipse(
                act.badge, Badges.side / 2 / DiverArt.scale, Badges.side / 2 / DiverArt.scale, Tint(0))
        }
        return Silhouette(sketch: sketch, placing: placing(now))
    }

    // Everything his gesture sweeps.
    func extent(_ now: CFTimeInterval) -> CGRect { clip.canvas.applying(placing(now)) }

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
        if next.logo != previous.logo || next.project != previous.project {
            badge.contents = clips.badges.plate(next, side: Badges.side, pixels: clips.pixels)
        }

        var wanted = Act(next.state, kind: next.kind, urgency: next.urgency(now: .now))
        // Tools change every few seconds; a prop that flickers reads as noise, so each one stays a while.
        let sameJob = next.state == .working && previous.state == .working
        if sameJob, now - actChangedAt < 10 { wanted = act }
        let moved = nextStay != stay
        stay = nextStay
        guard !isHeld else {
            if wanted != act, next.state != previous.state { change(to: wanted, now) }
            return
        }
        if wanted != act { change(to: wanted, now) }
        if dodging { return }
        settle(now, moved: moved)
    }

    private func settle(_ now: CFTimeInterval, moved: Bool) {
        if trip.insetTo != 0 { return glide(to: berth(now), now) }
        if isTravelling(now), trip.insetFrom != 0 { return }
        if act.pace != nil, !still {
            let isOut = min(depth(now), trip.to) < stay.from - 20 || max(depth(now), trip.to) > stay.to + 20
            guard isOut else { return patrol(now, moved: moved) }
            if !trip.eased || abs(trip.to - berth(now)) > 1 { glide(to: berth(now), now) }
            return
        }
        if resident.state == .working, !still, trip.eased, trip.to > stay.from - 20, trip.to < stay.to + 20 {
            return
        }
        let goal = berth(now)
        if abs(goal - depth(now)) > 1 {
            if abs(trip.to - goal) > 1 || !trip.eased { glide(to: goal, now) }
        } else if isTravelling(now), !trip.eased {
            halt(now)
        }
    }

    func rehearse(_ other: Act) { change(to: other, CACurrentMediaTime()) }

    private func change(to wanted: Act, _ now: CFTimeInterval) {
        act = wanted
        actChangedAt = now
        played = 0
        dress(now)
        herd()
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
        let speed = (act.pace ?? 15) * (1 + 0.25 * gait)
        go(to: goal, now, lasting: abs(goal - depth(now)) / speed, eased: false)
    }

    private func glide(to goal: CGFloat, _ now: CFTimeInterval) {
        let length = max(abs(goal - depth(now)), abs(inset(now)))
        guard length > 1 else { return }
        go(to: goal, now, lasting: still ? 0 : max(0.9, length / 62))
    }

    private func halt(_ now: CFTimeInterval) { go(to: depth(now), inset: inset(now), now, lasting: 0) }

    private func go(
        to goal: CGFloat, inset goalInset: CGFloat = 0, _ now: CFTimeInterval,
        lasting duration: CFTimeInterval, eased: Bool = true
    ) {
        trip = Trip(
            from: depth(now), to: goal, insetFrom: inset(now), insetTo: goalInset, start: now,
            duration: duration, eased: eased)
        travel(now)
    }

    func hold(_ now: CFTimeInterval) {
        isHeld = true
        pause(now)
        halt(now)
    }

    func release(_ now: CFTimeInterval) {
        guard isHeld else { return }
        isHeld = false
        play(now)
        if dodging { makeWay(now) } else { settle(now, moved: true) }
    }

    func goHome(_ now: CFTimeInterval) { glide(to: berth(now), now) }

    func makeWay(_ now: CFTimeInterval) {
        guard inset(now) < Self.aside else { return }
        go(to: depth(now), inset: Self.aside, now, lasting: still ? 0 : 0.35)
    }

    // A pointer that rests in the way of a swimmer turns him round before he reaches it.
    func turnBack(from pointer: CGPoint, _ now: CFTimeInterval) {
        guard act.pace != nil, !isHeld, !dodging, isTravelling(now), trip.insetFrom == 0 else { return }
        let ahead = lane.point(depth(now + 2.5))
        let near = body(now)
        let gapAhead = hypot(ahead.x - pointer.x, ahead.y - pointer.y)
        guard gapAhead < 62, gapAhead < hypot(near.x - pointer.x, near.y - pointer.y) else { return }
        swim(to: trip.to > trip.from ? stay.from : stay.to, now)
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

    private func dress(_ now: CFTimeInterval) {
        clip = clips.clip(resident.role, act)
        let scale = DiverArt.scale
        sprite.bounds = CGRect(
            x: 0, y: 0, width: clip.canvas.width * scale, height: clip.canvas.height * scale)
        sprite.anchorPoint = CGPoint(
            x: -clip.canvas.minX / clip.canvas.width, y: -clip.canvas.minY / clip.canvas.height)
        hook.position = CGPoint(
            x: (act.badge.x - clip.canvas.minX) * scale, y: (act.badge.y - clip.canvas.minY) * scale)
        badge.contents = clips.badges.plate(resident, side: Badges.side, pixels: clips.pixels)
        sprite.contents = clip.frames[0]
        sprite.removeAnimation(forKey: "act")
        playingSince = nil
        if !isHeld { play(now) }
        guard !still else { return }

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

    private func play(_ now: CFTimeInterval) {
        guard !still, playingSince == nil else { return }
        let animation = clip.animation
        animation.beginTime = now
        animation.timeOffset = played
        animation.fillMode = .backwards
        sprite.add(animation, forKey: "act")
        playingSince = now
    }

    // He holds the pose while he is pointed at, so that the pixels that catch the click stay the visible ones.
    private func pause(_ now: CFTimeInterval) {
        guard let since = playingSince else { return }
        sprite.contents = clip.frames[frame(now)]
        sprite.removeAnimation(forKey: "act")
        played += max(0, now - since)
        playingSince = nil
    }

    private func pitch(at depth: CGFloat) -> CGFloat {
        let climb = lane.pitch(depth)
        let sway = 0.1 * cos(depth / 48 + gait * 6)
        return (outbound ? climb : -climb) + sway
    }

    private func travel(_ now: CFTimeInterval) {
        let inward: CGFloat = lane.side == .left ? 1 : -1
        if trip.to != trip.from { outbound = trip.to > trip.from }
        let before = heading
        heading = act.isUpright || outbound ? inward : -inward
        facing.transform = CATransform3DMakeScale(heading, 1, 1)
        badge.transform = facing.transform
        if before != heading, !still {
            let turn = CABasicAnimation(keyPath: "transform.scale.x")
            turn.fromValue = before
            turn.toValue = heading
            turn.duration = 0.45
            turn.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            facing.add(turn, forKey: "turn")
            badge.add(turn, forKey: "turn")
        }

        let steps = 32
        let times = (0...steps).map { trip.start + trip.duration * Double($0) / Double(steps) }
        root.position = position(arrival)
        let tilt = act.isUpright ? 0 : pitch(at: trip.to)
        sprite.transform = CATransform3DMakeRotation(tilt, 0, 0, 1)
        hook.transform = CATransform3DMakeRotation(-tilt, 0, 0, 1)
        root.removeAnimation(forKey: "travel")
        sprite.removeAnimation(forKey: "pitch")
        hook.removeAnimation(forKey: "pitch")
        breathe(act.isUpright ? 0 : pitch(at: (trip.from + trip.to) / 2))
        guard trip.duration > 0, !still else { return }

        let path = CAKeyframeAnimation(keyPath: "position")
        path.values = times.map { NSValue(point: position($0)) }
        path.duration = trip.duration
        path.beginTime = trip.start
        path.preferredFrameRateRange = Self.smooth
        root.add(path, forKey: "travel")
        guard !act.isUpright else { return }
        let tilting = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        tilting.values = times.map { pitch(at: depth($0)) }
        tilting.duration = trip.duration
        tilting.beginTime = trip.start
        tilting.preferredFrameRateRange = Self.calm
        sprite.add(tilting, forKey: "pitch")
        let upright = tilting.copy() as! CAKeyframeAnimation
        upright.values = times.map { -pitch(at: depth($0)) }
        hook.add(upright, forKey: "pitch")
    }

    private func breathe(_ tilt: CGFloat) {
        let art = DiverArt(outfit: Outfit(resident.role), act: act)
        let turned = CGAffineTransform(rotationAngle: tilt)
        let local = art.mouth.applying(turned)
        let mouth = CGPoint(x: local.x * DiverArt.scale * heading, y: local.y * DiverArt.scale)
        let busy = resident.state == .working
        let period = busy ? 3.4 : 7.0
        let drift = act.isUpright ? 5 * heading : -heading * 13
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
        for one in fish { one.removeFromSuperlayer() }
        // Four pilot fish read as a school; the bubble gives the exact number. Who delegates has at least one.
        let count = min(max(resident.helpers, act == .conduct ? 1 : 0), 4)
        let clip = clips.fish(resident.role)
        let inward: CGFloat = lane.side == .left ? 1 : -1
        fish = (0..<count).map { i in
            let one = CALayer()
            one.actions = Self.noActions
            one.bounds = CGRect(origin: .zero, size: clip.canvas.size)
            one.contents = clip.frames[0]
            bob.insertSublayer(one, at: 0)
            if act == .conduct {
                line(one, place: CGFloat(i) - CGFloat(count - 1) / 2, facing: -inward, clip)
                return one
            }
            let start = 2 * CGFloat.pi * (CGFloat(i) / CGFloat(count) + gait)
            func at(_ a: CGFloat) -> CGPoint {
                CGPoint(x: inward * 18 + 40 * cos(a), y: 9 + 27 * sin(a) + 3 * sin(a * 3))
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
            return one
        }
    }

    // A choir in front of its conductor, nodding one after the other.
    private func line(_ one: CALayer, place: CGFloat, facing: CGFloat, _ clip: Clip) {
        let angle = 0.12 + place * 0.44
        one.position = CGPoint(x: -facing * 44 * cos(angle), y: 4 + 44 * sin(angle))
        one.transform = CATransform3DMakeScale(facing, 1, 1)
        guard !still else { return }
        let nod = CABasicAnimation(keyPath: "position.y")
        nod.byValue = 4
        nod.duration = 0.8
        nod.autoreverses = true
        nod.repeatCount = .infinity
        nod.timeOffset = 1.6 + 0.25 * place
        nod.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        nod.preferredFrameRateRange = Self.calm
        one.add(nod, forKey: "nod")
        one.add(clip.animation, forKey: "tail")
    }
}
