import AppKit
import QuartzCore
import VigieCore

@MainActor
final class Overlay: NSObject, NSApplicationDelegate {
    private static let depth: CGFloat = 380
    private static let announceFor: TimeInterval = 7

    private struct Signature: Equatable {
        let look: Look
        let pose: Pose
        let x: CGFloat
        let length: CGFloat
    }

    private struct Hung {
        var item: Placed
        var signature: Signature
        let holder: CALayer
        let workSince: Date
    }

    private let port: Int
    private let server = ServerProcess()
    private let session: URLSession
    private var serverFailure: String?
    private var termination: (any DispatchSourceSignal)?

    private var panel: Panel!
    private let root = CALayer()
    private let stage = CALayer()
    private let bubbles = CALayer()

    private var sessions: [Session] = []
    private var lastDataAt = Date.now
    private var everHadData = false
    private var frozen: String?
    private var perches = Perches()
    private var hung: [String: Hung] = [:]
    private var announcing: [String: Date] = [:]
    private var waitingBefore: Set<String> = []
    private var pointer = Pointer()
    private var shownBubbles: [String: String] = [:]
    private var hiddenUntil: Date?

    init(port: Int) {
        self.port = port
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 4
        configuration.connectionProxyDictionary = [:]
        session = URLSession(configuration: configuration)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        quitOnTerminateSignal()
        panel = Panel()
        let view = StageView()
        view.layer = root
        view.wantsLayer = true
        view.onClick = { [weak self] in self?.open() }
        view.onMenu = { [weak self] event, view in self?.showMenu(event, view) }
        panel.contentView = view
        stage.isGeometryFlipped = true
        bubbles.isGeometryFlipped = true
        root.addSublayer(stage)
        root.addSublayer(bubbles)
        frame()
        panel.orderFrontRegardless()
        print("window \(panel.windowNumber)")
        fflush(stdout)

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.redraw(all: true) } }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.redraw(all: true) } }

        let pointer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.track() }
        }
        pointer.tolerance = 0.03
        RunLoop.main.add(pointer, forMode: .common)
        Task { await run() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        unhide()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { server.stop() }

    // SIGTERM skips applicationWillTerminate by default and would orphan the child server.
    private func quitOnTerminateSignal() {
        signal(SIGTERM) { _ in }
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        source.resume()
        termination = source
    }

    // MARK: data

    private func run() async {
        var first = true
        while !Task.isCancelled {
            await poll(startingIfNeeded: first)
            first = false
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func poll(startingIfNeeded: Bool) async {
        var problem = "Le serveur ne répond pas"
        do {
            let (data, _) = try await session.data(from: URL(string: "http://127.0.0.1:\(port)/api/snapshot")!)
            if let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) {
                sessions = snapshot.sessions
                lastDataAt = .now
                everHadData = true
                thaw()
                redraw()
                return
            }
            problem = "Le port \(port) est pris par un autre programme"
        } catch let error as URLError where error.code == .cannotConnectToHost {
            if startingIfNeeded { serverFailure = server.start(port: port) }
        } catch {}
        guard Date.now.timeIntervalSince(lastDataAt) > 5, frozen == nil else { return }
        if everHadData {
            freeze("Données figées depuis \(lastDataAt.formatted(date: .omitted, time: .shortened))")
        } else {
            let json = try? JSONSerialization.data(withJSONObject: ["sessions": [["id": "vigie", "title": serverFailure ?? problem]]])
            sessions = json.flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }?.sessions ?? []
            freeze(serverFailure ?? problem)
            redraw(all: true)
        }
    }

    private func freeze(_ reason: String) {
        frozen = reason
        let now = stage.convertTime(CACurrentMediaTime(), from: nil)
        stage.speed = 0
        stage.timeOffset = now
        stage.opacity = 1
        root.opacity = 0.4
    }

    private func thaw() {
        guard frozen != nil else { return }
        frozen = nil
        let paused = stage.timeOffset
        stage.speed = 1
        stage.timeOffset = 0
        stage.beginTime = 0
        stage.beginTime = stage.convertTime(CACurrentMediaTime(), from: nil) - paused
        root.opacity = 1
        redraw(all: true)
    }

    // MARK: drawing

    // A spring added under a stopped clock would stay at its start, off screen.
    private var animates: Bool { !reduceMotion && frozen == nil }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func frame() {
        guard let area = NSScreen.screens.first?.visibleFrame else { return }
        let depth = min(Self.depth, area.height)
        let wanted = CGRect(x: area.minX, y: area.maxY - depth, width: area.width, height: depth)
        guard panel.frame != wanted else { return }
        panel.setFrame(wanted, display: true)
        for layer in [root, stage, bubbles] { layer.frame = CGRect(origin: .zero, size: wanted.size) }
    }

    private func redraw(all: Bool = false) {
        frame()
        if all {
            hung.values.forEach { $0.holder.removeFromSuperlayer() }
            hung = [:]
            shownBubbles = [:]
            bubbles.sublayers = nil
        }
        let placed = place(sessions, perches: &perches, width: panel.frame.width, now: .now)
        let live = Set(placed.map(\.session.id))
        for (id, old) in hung where !live.contains(id) {
            hung[id] = nil
            move(old.holder, to: -(old.item.length + 120))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { old.holder.removeFromSuperlayer() }
        }
        let scale = panel.backingScaleFactor
        for var item in placed {
            let id = item.session.id
            var workSince = Date.now
            if let shown = hung[id], shown.item.pose.state == .working, item.pose.state == .working {
                item.pose.work = heldWork(shown.item.pose.work, since: shown.workSince, wanted: item.pose.work, now: .now)
                if item.pose.work == shown.item.pose.work { workSince = shown.workSince }
            }
            let signature = Signature(look: item.look, pose: item.pose, x: item.x, length: item.length)
            if hung[id]?.signature == signature {
                hung[id]?.item = item
                continue
            }
            let old = hung[id]
            old?.holder.removeFromSuperlayer()
            let holder = CALayer()
            holder.position = CGPoint(x: item.x, y: pointer.shy.contains(id) ? lift(item) : 0)
            holder.addSublayer(item.tree.layer(animated: !reduceMotion, scale: scale))
            stage.addSublayer(holder)
            hung[id] = Hung(item: item, signature: signature, holder: holder, workSince: workSince)
            if !pointer.shy.contains(id), animates, !all {
                let from = old.map { $0.item.length - item.length } ?? -(item.length + 80)
                if from != 0 { spring(holder, from: from, to: 0) }
            }
        }
        let waiting = Set(placed.filter { $0.pose.state == .needsYou }.map(\.session.id))
        for id in waiting.subtracting(waitingBefore) { announcing[id] = .now.addingTimeInterval(Self.announceFor) }
        waitingBefore = waiting
        showBubbles()
    }

    private func lift(_ item: Placed) -> CGFloat { -(item.length + 30) }

    private func spring(_ layer: CALayer, from: CGFloat, to: CGFloat) {
        let spring = CASpringAnimation(keyPath: "position.y")
        spring.fromValue = from
        spring.toValue = to
        spring.damping = 11
        spring.stiffness = 45
        spring.duration = spring.settlingDuration
        layer.add(spring, forKey: "drop")
    }

    private func move(_ layer: CALayer, to y: CGFloat) {
        let from = layer.presentation()?.position.y ?? layer.position.y
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.position.y = y
        CATransaction.commit()
        if animates { spring(layer, from: from, to: y) }
    }

    private func showBubbles() {
        announcing = announcing.filter { $0.value > .now }
        var wanted: [String: Bool] = announcing.mapValues { _ in true }
        let hovered = pointer.hovered
        if let hovered { wanted[hovered] = false }
        var keys: [String: String] = [:]
        for (id, question) in wanted {
            guard let item = hung[id]?.item, !pointer.shy.contains(id) else { continue }
            var bubble = Bubble(item.session, question: question)
            if let frozen { bubble = Bubble(title: frozen, lines: []) }
            keys[id] = "\(bubble.title)|\(bubble.lines.map(\.0))|\(item.x)|\(item.length)"
        }
        guard keys != shownBubbles else { return }
        shownBubbles = keys
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bubbles.sublayers = nil
        let scale = panel.backingScaleFactor
        var taken: [CGRect] = []
        for id in keys.keys.sorted(by: { ($0 == hovered ? 1 : 0, $0) < ($1 == hovered ? 1 : 0, $1) }) {
            guard let item = hung[id]?.item else { continue }
            var bubble = Bubble(item.session, question: wanted[id] == true)
            if let frozen { bubble = Bubble(title: frozen, lines: []) }
            let layer = CALayer()
            var origin = bubbleOrigin(item, bubble.size, width: panel.frame.width)
            origin.x -= 2
            origin.y -= 2
            while let other = taken.first(where: { $0.intersects(CGRect(origin: origin, size: bubble.size)) }), id != hovered {
                origin.y = other.maxY + 6
            }
            taken.append(CGRect(origin: origin, size: bubble.size))
            layer.frame = CGRect(origin: origin, size: CGSize(width: bubble.size.width + 4, height: bubble.size.height + 4))
            layer.contents = bubble.image(scale: scale)
            layer.contentsScale = scale
            // The host layer is geometry-flipped, the bitmap is already upright.
            layer.contentsGravity = .resize
            bubbles.addSublayer(layer)
        }
        CATransaction.commit()
    }

    // MARK: pointer

    private func track() {
        if let until = hiddenUntil {
            if Date.now >= until { unhide() }
            return
        }
        let mouse = NSEvent.mouseLocation
        let point = CGPoint(x: mouse.x - panel.frame.minX, y: panel.frame.maxY - mouse.y)
        let before = pointer.shy
        pointer.track(point, areas: hung.mapValues(\.item.hit), now: .now, pressed: NSEvent.pressedMouseButtons != 0)
        for id in before.symmetricDifference(pointer.shy) {
            if let entry = hung[id] { move(entry.holder, to: pointer.shy.contains(id) ? lift(entry.item) : 0) }
        }
        panel.ignoresMouseEvents = pointer.hovered == nil
        showBubbles()
    }

    private func open() {
        if let hovered = pointer.hovered, let link = hung[hovered]?.item.session.link { NSWorkspace.shared.open(link) }
    }

    private func showMenu(_ event: NSEvent, _ view: NSView) {
        let menu = NSMenu()
        menu.addItem(withTitle: "Les cacher pendant une heure", action: #selector(hideForAnHour), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quitter Vigie-C", action: #selector(NSApplication.terminate), keyEquivalent: "")
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    @objc private func hideForAnHour() {
        hiddenUntil = .now.addingTimeInterval(3600)
        panel.orderOut(nil)
    }

    private func unhide() {
        hiddenUntil = nil
        panel.orderFrontRegardless()
    }
}

private final class Panel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Vigie-C"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class StageView: NSView {
    var onClick: () -> Void = {}
    var onMenu: (NSEvent, NSView) -> Void = { _, _ in }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick() }
    override func rightMouseDown(with event: NSEvent) { onMenu(event, self) }
}
