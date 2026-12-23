import AppKit
import VigieCore

@MainActor
final class Overlay {
    let window = overlayPanel()
    let bubble = BubblePanel()
    let stage = CALayer()
    private(set) var divers: [String: DiverLayer] = [:]
    private(set) var hovered: String?
    private lazy var catcher = Catcher(
        onClick: { [weak self] in self?.click() },
        onMenu: { [weak self] in self?.menu(at: $0) },
        onScroll: { [weak self] in self?.yieldHovered() })
    var catcherWindow: NSWindow { catcher.window }

    private let openLink: (URL) -> Void
    private let menu: NSMenu
    private let clips = Clips()
    private var sides: [String: Side] = [:]
    private var residents: [Resident] = []
    private(set) var area: CGRect
    private let still: Bool
    private var problem: String?
    private(set) var isFrozen = false
    private var announcements: [String] = []
    private var announced: (id: String, until: Date)?

    private var pointer = CGPoint(x: -9999, y: -9999)
    private var movedAt: CFTimeInterval = -100
    private var hoveredAt: CFTimeInterval = 0

    init(area: CGRect, pixels: CGFloat, still: Bool, menu: NSMenu, openLink: @escaping (URL) -> Void) {
        self.area = area
        self.still = still
        self.menu = menu
        self.openLink = openLink
        clips.pixels = pixels * 1.25
        let view = NSView(frame: CGRect(origin: .zero, size: area.size))
        stage.frame = view.bounds
        view.layer = CALayer()
        view.wantsLayer = true
        view.layer?.addSublayer(stage)
        stage.masksToBounds = true
        // An implicit fade would never run on a layer whose clock has just been stopped.
        stage.actions = DiverLayer.noActions
        window.setFrame(area, display: false)
        window.contentView = view
    }

    func close() {
        catcher.withdraw()
        bubble.hide()
        window.orderOut(nil)
    }

    // MARK: Residents

    func show(_ next: [Resident], problem: String?) {
        let now = CACurrentMediaTime()
        let firstTime = divers.isEmpty
        if (problem != nil) != (self.problem != nil) {
            freeze(problem != nil && next.first?.id != Resident.guideID)
        }
        self.problem = problem
        for resident in next where resident.state == .needsYou {
            let before = residents.first { $0.id == resident.id }
            if let before, before.state != .needsYou || before.question != resident.question {
                announcements.append(resident.id)
            }
        }
        residents = next

        let live = Set(next.map(\.id))
        for (id, diver) in divers where !live.contains(id) {
            if hovered == id { leaveHovered(now) }
            diver.leave()
            divers[id] = nil
            sides[id] = nil
        }
        for resident in next where sides[resident.id] == nil {
            let right = sides.values.count { $0 == .right }
            sides[resident.id] = right <= sides.count - right ? .right : .left
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for side in Side.allCases {
            let lane = Lane(side: side, size: area.size)
            let here = next.filter { sides[$0.id] == side }
            let stays = Layout.stays(here.map { ($0.id, $0.state) }, in: lane)
            for resident in here {
                guard let stay = stays[resident.id] else { continue }
                if let diver = divers[resident.id] {
                    diver.update(resident, stay: stay, now: now)
                } else {
                    let diver = DiverLayer(
                        resident, lane: lane, stay: stay, clips: clips, still: still, now: now,
                        enters: !firstTime)
                    divers[resident.id] = diver
                    stage.addSublayer(diver.root)
                }
            }
        }
        CATransaction.commit()
        watch(now)
    }

    // Lost data must not look alive: everybody stops where he is and fades.
    private func freeze(_ frozen: Bool) {
        let now = CACurrentMediaTime()
        isFrozen = frozen
        if frozen {
            divers.values.forEach { $0.hold(now) }
            stage.timeOffset = stage.convertTime(now, from: nil)
            stage.speed = 0
        } else {
            stage.speed = 1
            stage.timeOffset = 0
            for (id, diver) in divers where id != hovered { diver.release(now) }
        }
        stage.opacity = frozen ? 0.4 : 1
    }

    // MARK: Pointer

    func pointerMoved(
        to point: CGPoint, now: CFTimeInterval = CACurrentMediaTime(),
        pressed: Bool = NSEvent.pressedMouseButtons != 0
    ) {
        pointer = CGPoint(x: point.x - area.minX, y: point.y - area.minY)
        movedAt = now
        let target = divers.values
            .map { ($0, distance($0.body(now), pointer)) }
            .filter { $0.1 < Catcher.radius }
            .min { $0.1 < $1.1 }?.0
        if let hovered, let diver = divers[hovered], distance(diver.body(now), pointer) < Catcher.radius + 6 {
            return
        }
        if hovered != nil { leaveHovered(now) }
        if let target, !pressed { enter(target, now) }
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    private func enter(_ diver: DiverLayer, _ now: CFTimeInterval) {
        hovered = diver.resident.id
        hoveredAt = now
        diver.hold(now)
        catcher.cover(
            screen(diver.body(now)), label: "\(diver.resident.title), \(diver.resident.caption(now: .now))")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            guard let self, self.hovered == diver.resident.id, self.hoveredAt == now else { return }
            self.speak()
        }
    }

    private func speak() {
        guard let hovered, let diver = divers[hovered] else { return }
        announced = nil
        bubble.show(
            Speech(full: diver.resident, problem: problem, now: .now),
            at: screen(diver.body(CACurrentMediaTime())), area: area)
    }

    private func leaveHovered(_ now: CFTimeInterval) {
        guard let id = hovered else { return }
        hovered = nil
        catcher.withdraw()
        bubble.hide()
        if !isFrozen { divers[id]?.release(now) }
    }

    private func yieldHovered(_ now: CFTimeInterval = CACurrentMediaTime()) {
        guard let id = hovered, let diver = divers[id] else { return }
        hovered = nil
        catcher.withdraw()
        bubble.hide()
        if !isFrozen { diver.makeWay(from: pointer, now) }
    }

    // Runs once a second with the data: whoever drifts onto a resting pointer moves, not the pointer.
    func watch(_ now: CFTimeInterval) {
        let resting = now - movedAt
        if hovered != nil {
            if resting > 6 { yieldHovered(now) } else if now - hoveredAt > 0.16 { speak() }
        }
        guard !isFrozen else { return }
        for (id, diver) in divers where id != hovered {
            if diver.dodging {
                if distance(diver.home, pointer) > 120 { diver.resume(now) }
            } else if resting > 0.8, !diver.turnsBack(from: pointer, now),
                distance(diver.body(now), pointer) < Catcher.radius + 14
            {
                diver.makeWay(from: pointer, now)
            }
        }
        announce()
    }

    private func announce() {
        guard hovered == nil else { return }
        if let current = announced {
            guard Date.now > current.until || divers[current.id]?.resident.state != .needsYou else {
                return follow(current.id)
            }
            announced = nil
            bubble.hide()
        }
        guard !announcements.isEmpty else { return }
        let id = announcements.removeFirst()
        guard divers[id]?.resident.state == .needsYou else { return }
        announced = (id, .now.addingTimeInterval(8))
        follow(id)
    }

    private func follow(_ id: String) {
        guard let diver = divers[id] else { return }
        bubble.show(
            Speech(question: diver.resident), at: screen(diver.body(CACurrentMediaTime() + 0.5)), area: area)
    }

    private func screen(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x + area.minX, y: point.y + area.minY)
    }

    private func click() {
        guard let hovered, let link = divers[hovered]?.resident.link else { return }
        openLink(link)
        leaveHovered(CACurrentMediaTime())
    }

    private func menu(at event: NSEvent) {
        bubble.hide()
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        leaveHovered(CACurrentMediaTime())
    }
}
