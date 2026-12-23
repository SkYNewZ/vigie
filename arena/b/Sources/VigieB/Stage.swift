import AppKit
import QuartzCore

final class Bubble: CALayer {
    private let paper = CAShapeLayer()
    private let text = CATextLayer()

    override init() {
        super.init()
        paper.fillColor = Paint.cream
        paper.strokeColor = Paint.ink
        paper.lineWidth = 1
        paper.lineJoin = .round
        paper.shadowColor = Paint.ink
        paper.shadowOpacity = 0.25
        paper.shadowRadius = 5
        paper.shadowOffset = CGSize(width: 0, height: -2)
        text.isWrapped = true
        text.truncationMode = .end
        text.contentsScale = 2
        text.anchorPoint = .zero
        addSublayer(paper)
        addSublayer(text)
        opacity = 0
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { nil }

    static func lines(_ parts: [(String, CGFloat, NSFont.Weight, CGFloat)]) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (index, (string, size, weight, alpha)) in parts.enumerated() where !string.isEmpty {
            let clipped = string.count > 150 ? String(string.prefix(149)) + "…" : string
            result.append(
                NSAttributedString(
                    string: (index > 0 && result.length > 0 ? "\n" : "") + clipped,
                    attributes: [
                        .font: NSFont.systemFont(ofSize: size, weight: weight),
                        .foregroundColor: NSColor(cgColor: Paint.ink)!.withAlphaComponent(alpha),
                    ]))
        }
        return result
    }

    func show(_ string: NSAttributedString, above feet: CGPoint, within area: CGRect) {
        let fit = string.boundingRect(
            with: CGSize(width: 236, height: 120), options: [.usesLineFragmentOrigin, .usesFontLeading])
        let size = CGSize(width: ceil(fit.width) + 20, height: min(ceil(fit.height), 120) + 14)
        let below = feet.y + 62 + size.height > area.maxY
        let x = min(max(feet.x - size.width / 2, area.minX + 6), area.maxX - size.width - 6)
        let y = below ? feet.y - 18 - size.height : feet.y + 60
        let tail = min(max(feet.x - x, 14), size.width - 14)
        let box = CGRect(origin: .zero, size: size)
        let path = CGMutablePath()
        path.addRoundedRect(in: box, cornerWidth: 9, cornerHeight: 9)
        let edge: CGFloat = below ? size.height : 0
        let point: CGFloat = below ? size.height + 6 : -6
        path.move(to: CGPoint(x: tail - 5, y: edge))
        path.addLine(to: CGPoint(x: tail, y: point))
        path.addLine(to: CGPoint(x: tail + 5, y: edge))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frame = CGRect(origin: CGPoint(x: x.rounded(), y: y.rounded()), size: size)
        paper.path = path
        text.string = string
        text.frame = CGRect(x: 10, y: 7, width: size.width - 20, height: size.height - 14)
        CATransaction.commit()
        opacity = 1
    }

    func hide() { opacity = 0 }
}

@MainActor
final class Actor {
    let id: String
    var session: Session
    var wish: Wish
    let group = CALayer()
    let figure: Figure
    var helpers: [Figure] = []
    var spot = CGPoint.zero
    var arrival = Date.distantPast
    var trip: (from: CGPoint, start: Date, flat: Bool)?
    var actSince = Date.distantPast
    var aside: CGFloat = 0
    var asideFrom: CGFloat = 0
    var pointerAwaySince: Date?
    var question: Bubble?
    var questionUntil = Date.distantPast

    init(session: Session, wish: Wish) {
        id = session.id
        self.session = session
        self.wish = wish
        figure = Figure(look: Look(project: session.project ?? "", id: session.id, codex: session.codex))
        group.addSublayer(figure)
    }

    var feet: CGPoint {
        CGPoint(x: group.position.x + figure.position.x, y: group.position.y)
    }
}

@MainActor
final class Director {
    let root = CALayer()
    var world: World { didSet { if world != oldValue { relayout() } } }
    var still: Bool { didSet { if still != oldValue { replay() } } }
    private(set) var cast: [String: Actor] = [:]
    private(set) var hovered: Actor?
    private var sessions: [Session] = []
    private var hoverSince = Date.distantPast
    private var lastPointer = CGPoint.zero
    private var pointerMovedAt = Date.distantPast
    private let hoverBubble = Bubble()
    private var frozen = false
    private var started = Date.now

    init(world: World, still: Bool) {
        self.world = world
        self.still = still
        root.addSublayer(hoverBubble)
        hoverBubble.zPosition = 10
    }

    func update(_ sessions: [Session], now: Date = .now) {
        self.sessions = sessions
        let stamp = now.timeIntervalSince1970 * 1000
        let wishes = sessions.map { Casting.wish($0, now: stamp) }
        let spots = Casting.arrange(wishes, in: world)
        for (id, actor) in cast where spots[id] == nil {
            actor.group.removeFromSuperlayer()
            actor.question?.removeFromSuperlayer()
            cast[id] = nil
            if hovered === actor { hovered = nil; hoverBubble.hide() }
        }
        for (session, wish) in zip(sessions, wishes) {
            guard var target = spots[session.id] else { continue }
            let actor: Actor
            if let known = cast[session.id] {
                actor = known
                let startedWaiting = session.state == .needsYou && known.session.state != .needsYou
                actor.session = session
                actor.wish = wish
                if startedWaiting { ask(actor, now: now) }
            } else {
                actor = Actor(session: session, wish: wish)
                cast[session.id] = actor
                root.insertSublayer(actor.group, below: hoverBubble)
                actor.group.position = target
                actor.spot = target
                settle(actor, now: now)
                let waited = (stamp - (session.since ?? stamp)) / 1000
                if session.state == .needsYou, waited < 30 || now.timeIntervalSince(started) > 5 { ask(actor, now: now) }
            }
            if actor.aside != 0 {
                target.x = min(max(target.x + actor.aside, world.visible.minX + 24), world.visible.maxX - 24)
            }
            syncHelpers(actor)
            if hypot(target.x - actor.spot.x, target.y - actor.spot.y) > 1 {
                travel(actor, to: target, now: now)
            } else if now >= actor.arrival {
                settle(actor, now: now)
            }
            if let bubble = actor.question, now > actor.questionUntil {
                bubble.removeFromSuperlayer()
                actor.question = nil
            }
        }
    }

    func relayout() { update(sessions) }

    private func replay() {
        for actor in cast.values {
            actor.actSince = .distantPast
            actor.trip = nil
            actor.arrival = .distantPast
            actor.group.position = actor.spot
            actor.figure.pacing = nil
            actor.figure.position.x = 0
            let act = role(actor)
            actor.figure.facing = side(actor, act)
            actor.figure.play(act)
            if act == .carry, !still { actor.figure.pacing = (30, 0, 20) }
            syncHelpers(actor, force: true)
        }
    }

    private func role(_ actor: Actor) -> Act {
        let perched = actor.spot.y > world.ground + 1
        if actor.wish.act == .nap, perched { return .sit }
        return actor.wish.act
    }

    private func side(_ actor: Actor, _ act: Act) -> CGFloat {
        if case .wave = act { return actor.spot.x > world.visible.midX ? -1 : 1 }
        if act == .sit { return actor.spot.x > (world.ledge?.midX ?? 0) ? -1 : 1 }
        return actor.figure.look.facesLeft && actor.wish.helpers == 0 ? -1 : 1
    }

    private func settle(_ actor: Actor, now: Date) {
        let act = role(actor)
        guard act != actor.figure.act else { return }
        let busy: Set<Act> = [.read, .hammer, .crank, .spy, .carry]
        if let current = actor.figure.act, busy.contains(current), busy.contains(act),
            now.timeIntervalSince(actor.actSince) < 2.5
        {
            return
        }
        actor.actSince = now
        actor.figure.pacing = act == .carry && !still ? (30, 0, 20) : nil
        actor.figure.position.x = 0
        actor.figure.facing = side(actor, act)
        actor.figure.play(act)
        syncHelpers(actor, force: true)
    }

    private func syncHelpers(_ actor: Actor, force: Bool = false) {
        guard force || actor.helpers.count != actor.wish.helpers else { return }
        actor.helpers.forEach { $0.removeFromSuperlayer() }
        let back: CGFloat = -1
        actor.helpers = (0..<actor.wish.helpers).map { index in
            let look = Look(project: actor.session.project ?? "", id: "\(actor.id)-\(index)", codex: actor.session.codex, helper: true)
            let helper = Figure(look: look)
            let x = back * (26 + 20 * CGFloat(index))
            helper.position = CGPoint(x: x, y: 0)
            let travelling = Date.now < actor.arrival
            helper.play(travelling ? (actor.figure.act == .float ? .float : .walk) : .carry)
            helper.facing = travelling ? actor.figure.facing : -back
            if !travelling, !still { helper.pacing = (7, x, 9 + CGFloat(index) * 2) }
            actor.group.insertSublayer(helper, below: actor.figure)
            return helper
        }
    }

    private func travel(_ actor: Actor, to target: CGPoint, now: Date) {
        let from = actor.group.position
        actor.spot = target
        guard !still else {
            actor.group.position = target
            return settle(actor, now: now)
        }
        let distance = hypot(target.x - from.x, target.y - from.y)
        let flat = abs(target.y - from.y) < 2
        actor.trip = (from, now, flat)
        actor.arrival = now.addingTimeInterval(flat ? Double(distance / 42) : min(max(Double(distance / 110), 1.6), 7))
        actor.figure.pacing = nil
        actor.figure.position.x = 0
        let act: Act = flat ? .walk : .float
        actor.figure.facing = target.x >= from.x ? 1 : -1
        if actor.figure.act != act { actor.figure.play(act) }
        syncHelpers(actor, force: true)
    }

    // Twelve drawn poses a second, like cut-out animation: the render server composites the screen once per
    // pose, where looping Core Animation made it composite at the full refresh rate.
    func step(now: Date = .now) {
        guard !frozen, !still else { return }
        let time = now.timeIntervalSinceReferenceDate
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for actor in cast.values {
            if let trip = actor.trip {
                let length = actor.arrival.timeIntervalSince(trip.start)
                var k = length > 0 ? CGFloat(min(1, now.timeIntervalSince(trip.start) / length)) : 1
                if !trip.flat { k = k * k * (3 - 2 * k) }
                actor.group.position = CGPoint(
                    x: trip.from.x + (actor.spot.x - trip.from.x) * k, y: trip.from.y + (actor.spot.y - trip.from.y) * k)
                if now >= actor.arrival {
                    actor.trip = nil
                    settle(actor, now: now)
                }
            }
            actor.figure.step(time)
            actor.helpers.forEach { $0.step(time) }
        }
        CATransaction.commit()
    }

    func ask(_ actor: Actor, now: Date) {
        actor.question?.removeFromSuperlayer()
        let bubble = Bubble()
        root.insertSublayer(bubble, below: hoverBubble)
        actor.question = bubble
        actor.questionUntil = now.addingTimeInterval(8)
        let text = actor.session.question ?? "Une réponse à donner"
        bubble.show(Bubble.lines([(text, 12, .medium, 1)]), above: actor.spot, within: world.visible)
    }

    func describe(_ session: Session, now: Date = .now) -> NSAttributedString {
        let elapsed = session.since.map { formatElapsed(now.timeIntervalSince1970 - $0 / 1000) }
        var facts = [session.project ?? "", session.codex ? "Codex" : "Claude", session.state.label + (elapsed.map { " depuis \($0)" } ?? "")]
        if session.runningAgents > 0 { facts.append(session.runningAgents == 1 ? "1 aide" : "\(session.runningAgents) aides") }
        var detail = ""
        switch session.state {
        case .needsYou: detail = session.question ?? "Une réponse à donner"
        case .working: detail = session.action?.label ?? ""
        case .idle: detail = "Disponible : cliquer pour lui donner du travail"
        default: break
        }
        return Bubble.lines([
            (session.title ?? "Session sans titre", 12, .semibold, 1),
            (facts.filter { !$0.isEmpty }.joined(separator: " · "), 10.5, .regular, 0.62),
            (detail, 11.5, .regular, 0.9),
        ])
    }

    func actor(at point: CGPoint) -> Actor? {
        cast.values.filter { Casting.hit(point, feet: $0.feet) }.min { abs($0.feet.x - point.x) < abs($1.feet.x - point.x) }
    }

    func hover(_ actor: Actor?) {
        hovered = actor
        hoverSince = .now
        guard let actor else { return hoverBubble.hide() }
        actor.question?.removeFromSuperlayer()
        actor.question = nil
        hoverBubble.show(describe(actor.session), above: actor.feet, within: world.visible)
    }

    // A character is aimed at only when the pointer came to it; one that walks under a resting pointer lets clicks through.
    func pointer(at point: CGPoint, now: Date = .now) -> Bool {
        if hypot(point.x - lastPointer.x, point.y - lastPointer.y) > 1.5 {
            pointerMovedAt = now
            lastPointer = point
        }
        let hit = actor(at: point)
        if hit !== hovered {
            if hit == nil || now.timeIntervalSince(pointerMovedAt) < 0.5 { hover(hit) }
        } else if let hit, hit.session.state != .needsYou, now.timeIntervalSince(hoverSince) > 4 {
            hit.asideFrom = hit.spot.x
            hit.aside = hit.spot.x + 76 > world.visible.maxX - 24 || (point.x > hit.spot.x && hit.spot.x - 76 > world.visible.minX + 24) ? -76 : 76
            hit.pointerAwaySince = nil
            hover(nil)
            relayout()
        }
        for actor in cast.values where actor.aside != 0 {
            if abs(point.x - actor.asideFrom) < 60, abs(point.y - actor.spot.y - 20) < 70 {
                actor.pointerAwaySince = nil
            } else if let since = actor.pointerAwaySince {
                if now.timeIntervalSince(since) > 1.5 {
                    actor.aside = 0
                    relayout()
                }
            } else {
                actor.pointerAwaySince = now
            }
        }
        return hovered != nil
    }

    func freeze(_ lost: Bool) {
        frozen = lost
        root.opacity = lost ? 0.38 : 1
    }
}
