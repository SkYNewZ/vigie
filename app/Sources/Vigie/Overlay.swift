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
        onScroll: { [weak self] in self?.leaveHovered(CACurrentMediaTime(), goingHome: true) })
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
    private var announced: (id: String, until: CFTimeInterval)?

    private var pointer: CGPoint
    private var movedAt = CACurrentMediaTime()
    private var hoveredAt: CFTimeInterval = 0
    private var armed: (id: String, at: CFTimeInterval)?

    init(
        area: CGRect, pixels: CGFloat, still: Bool, menu: NSMenu, pointer: CGPoint,
        openLink: @escaping (URL) -> Void
    ) {
        self.area = area
        self.pointer = CGPoint(x: pointer.x - area.minX, y: pointer.y - area.minY)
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

    // A new screen layout must not make everybody ask his question again.
    func inherit(_ old: Overlay) {
        residents = old.residents
        announcements = (old.announced.map { [$0.id] } ?? []) + old.announcements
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
            if before?.state != .needsYou || before?.question != resident.question,
                !announcements.contains(resident.id)
            {
                announcements.append(resident.id)
            }
        }
        residents = next

        let live = Set(next.map(\.id))
        for (id, diver) in divers where !live.contains(id) {
            if hovered == id { leaveHovered(now) }
            if armed?.id == id {
                armed = nil
                catcher.withdraw()
            }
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
            if announced != nil { hush() }
            for diver in divers.values { diver.hold(now) }
            stage.timeOffset = stage.convertTime(now, from: nil)
            stage.speed = 0
        } else {
            stage.speed = 1
            stage.timeOffset = 0
            leaveHovered(now)
            for diver in divers.values { diver.release(now) }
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
        if let hovered, let diver = divers[hovered],
            diver.silhouette(now).contains(pointer, within: Catcher.slack)
        {
            return
        }
        leaveHovered(now)
        if let target = target(now), !pressed { enter(target, now) } else { arm(now, pressed: pressed) }
    }

    private func touches(_ diver: DiverLayer, _ now: CFTimeInterval) -> Bool {
        diver.extent(now).insetBy(dx: -Catcher.slack, dy: -Catcher.slack).contains(pointer)
            && diver.silhouette(now).contains(pointer, within: Catcher.slack - 2)
    }

    private func catchable(_ now: CFTimeInterval) -> [DiverLayer] {
        divers.values.filter { isFrozen || $0.isAside(now) }
    }

    private func nearest(_ divers: [DiverLayer], _ now: CFTimeInterval) -> DiverLayer? {
        divers.min { distance($0.body(now), pointer) < distance($1.body(now), pointer) }
    }

    private func target(_ now: CFTimeInterval) -> DiverLayer? {
        nearest(catchable(now).filter { touches($0, now) }, now)
    }

    private func makeRoom(_ now: CFTimeInterval) {
        for (id, diver) in divers where !diver.dodging {
            let isInTheWay =
                diver.inset(now) > 0
                ? diver.extent(diver.arrival).contains(pointer) : touches(diver, now)
            guard isInTheWay else { continue }
            diver.makeWay(now)
            if announced?.id == id { hush() }
        }
    }

    // The window server needs a frame to take the catcher into account, so it is in place before he arrives.
    // It only covers the silhouette: being early costs no click to anybody else.
    func arm(_ now: CFTimeInterval = CACurrentMediaTime(), pressed: Bool = NSEvent.pressedMouseButtons != 0) {
        guard hovered == nil else { return }
        if !isFrozen { makeRoom(now) }
        if !pressed, let target = target(now), target.arrival > movedAt {
            movedAt = now
            return enter(target, now)
        }
        let near = nearest(
            catchable(now).filter { $0.extent(now).insetBy(dx: -80, dy: -80).contains(pointer) }, now)
        guard let near, now - movedAt < 1 else {
            if armed != nil { catcher.withdraw() }
            armed = nil
            return
        }
        if let armed, armed.id == near.resident.id, now - armed.at < 0.05 { return }
        armed = (near.resident.id, now)
        cover(near, now)
    }

    func isNear(_ point: CGPoint) -> Bool {
        let point = CGPoint(x: point.x - area.minX, y: point.y - area.minY)
        let now = CACurrentMediaTime()
        return divers.values.contains { $0.extent(now).insetBy(dx: -200, dy: -200).contains(point) }
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    private func enter(_ diver: DiverLayer, _ now: CFTimeInterval) {
        hovered = diver.resident.id
        hoveredAt = now
        armed = nil
        diver.hold(now)
        cover(diver, now)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            guard let self, self.hovered == diver.resident.id, self.hoveredAt == now else { return }
            self.speak()
        }
    }

    private func cover(_ diver: DiverLayer, _ now: CFTimeInterval) {
        guard window.isVisible else { return }
        catcher.cover(
            diver.silhouette(now).moved(by: area.origin),
            label: "\(diver.resident.title), \(diver.resident.caption(now: .now))")
    }

    private func speak() {
        guard let hovered, let diver = divers[hovered] else { return }
        announced = nil
        bubble.show(
            Speech(full: diver.resident, problem: problem, now: .now), logo: logo(diver),
            beside: extent(diver), area: area)
    }

    private func logo(_ diver: DiverLayer) -> CGImage? {
        clips.badges.plate(diver.resident, side: BubbleView.logoSide, pixels: clips.pixels)
    }

    private func extent(_ diver: DiverLayer) -> CGRect {
        diver.extent(CACurrentMediaTime()).offsetBy(dx: area.minX, dy: area.minY)
    }

    private func leaveHovered(_ now: CFTimeInterval, goingHome: Bool = false) {
        guard let id = hovered else { return }
        hovered = nil
        catcher.withdraw()
        bubble.hide()
        guard !isFrozen, let diver = divers[id] else { return }
        diver.release(now)
        if goingHome { diver.goHome(now) }
    }

    // Runs once a second with the data: whoever drifts onto a resting pointer moves, not the pointer.
    func watch(_ now: CFTimeInterval) {
        let resting = now - movedAt
        if let hovered, let diver = divers[hovered] {
            if resting > 6 {
                leaveHovered(now, goingHome: true)
            } else if now - hoveredAt > 0.16 {
                cover(diver, now)
                speak()
            }
        }
        guard !isFrozen else { return }
        for (id, diver) in divers where id != hovered {
            if diver.dodging {
                if distance(diver.home(now), pointer) > 120 { diver.goHome(now) }
            } else if resting > 0.8 {
                diver.turnBack(from: pointer, now)
            }
        }
        arm(now)
        announce(now)
    }

    private func announce(_ now: CFTimeInterval) {
        guard hovered == nil else { return }
        if let current = announced {
            guard now > current.until || divers[current.id]?.resident.state != .needsYou else {
                return follow(current.id)
            }
            hush()
        }
        guard !announcements.isEmpty else { return }
        let id = announcements.removeFirst()
        guard divers[id]?.resident.state == .needsYou else { return }
        announced = (id, now + 8)
        follow(id)
    }

    private func hush() {
        announced = nil
        bubble.hide()
    }

    private func follow(_ id: String) {
        guard let diver = divers[id] else { return }
        bubble.show(Speech(question: diver.resident), logo: logo(diver), beside: extent(diver), area: area)
    }

    private func click() {
        guard let id = hovered ?? armed?.id, let link = divers[id]?.resident.link else { return }
        openLink(link)
        leaveHovered(CACurrentMediaTime())
    }

    private func menu(at event: NSEvent) {
        bubble.hide()
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        leaveHovered(CACurrentMediaTime())
    }
}
