import AppKit

@MainActor
final class StageView: NSView {
    var onClick: () -> Void = {}
    var onMenu: (NSEvent) -> Void = { _ in }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick() }
    override func rightMouseDown(with event: NSEvent) { onMenu(event) }
}

@MainActor
final class Overlay: NSPanel {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let server = ServerProcess()
    private var feed = Feed(port: 4777)
    private var overlay: Overlay!
    private var director: Director!
    private var termination: (any DispatchSourceSignal)?
    private var lastData = Date.now
    private var hiddenUntil: Date?
    private var pendingWorld: World?

    private var screen: NSScreen { NSScreen.screens.first ?? NSScreen.main! }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let port = ProcessInfo.processInfo.environment["VIGIE_PORT"].flatMap(UInt16.init) { feed = Feed(port: Int(port)) }
        quitOnTerminateSignal()
        let workspace = NSWorkspace.shared
        director = Director(world: World.read(on: screen), still: workspace.accessibilityDisplayShouldReduceMotion)
        overlay = Overlay(screen: screen)
        let view = StageView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        view.layer?.addSublayer(director.root)
        view.onClick = { [weak self] in
            guard let link = self?.director.hovered?.session.link else { return }
            NSWorkspace.shared.open(link)
        }
        view.onMenu = { [weak self] event in
            guard let self, self.director.hovered != nil else { return }
            NSMenu.popUpContextMenu(self.makeMenu(), with: event, for: view)
        }
        overlay.contentView = view
        overlay.orderFrontRegardless()
        if ProcessInfo.processInfo.environment["VIGIE_DEBUG"] != nil {
            print("window \(overlay.windowNumber)")
            fflush(stdout)
        }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reframe() }
        }
        workspace.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.director.still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
        }
        let pointer = Timer(timeInterval: 1.0 / 12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.trackPointer() }
        }
        pointer.tolerance = 0.01
        RunLoop.main.add(pointer, forMode: .common)
        Task { await run() }
    }

    private func reframe() {
        overlay.setFrame(screen.frame, display: true)
        overlay.contentView?.frame = CGRect(origin: .zero, size: screen.frame.size)
        director.world = World.read(on: screen)
    }

    private func trackPointer() {
        guard overlay.isVisible else { return }
        director.step()
        let mouse = NSEvent.mouseLocation
        let origin = overlay.frame.origin
        let aimed = director.pointer(at: CGPoint(x: mouse.x - origin.x, y: mouse.y - origin.y))
        if overlay.ignoresMouseEvents == aimed { overlay.ignoresMouseEvents = !aimed }
    }

    private func run() async {
        var first = true
        while !Task.isCancelled {
            let result = await feed.fetch()
            if first, case .refused = result { _ = server.start(port: feed.port) }
            first = false
            if let until = hiddenUntil, Date.now >= until {
                hiddenUntil = nil
                overlay.orderFrontRegardless()
            }
            if case .snapshot(let snapshot) = result {
                lastData = .now
                director.freeze(false)
                // A window being dragged or a quick app switch must not send everybody walking: wait for it to settle.
                let seen = World.read(on: screen)
                if seen == pendingWorld { director.world = seen }
                pendingWorld = seen
                director.update(snapshot.sessions)
            } else if Date.now.timeIntervalSince(lastData) > 5 {
                director.freeze(true)
            }
            try? await Task.sleep(for: .seconds(1))
        }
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

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Masquer pendant une heure", action: #selector(hideForAnHour), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quitter Vigie-B", action: #selector(NSApplication.terminate), keyEquivalent: "")
        return menu
    }

    @objc private func hideForAnHour() {
        hiddenUntil = Date.now.addingTimeInterval(3600)
        director.hover(nil)
        overlay.ignoresMouseEvents = true
        overlay.orderOut(nil)
    }
}
