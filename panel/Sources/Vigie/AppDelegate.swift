import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let server = ServerProcess()
    private var feed = Feed(port: 4777)
    private var panel: FloatingPanel?
    private var statusItem: StatusItem?
    private var termination: (any DispatchSourceSignal)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let port = ProcessInfo.processInfo.environment["VIGIE_PORT"].flatMap(UInt16.init) {
            feed = Feed(port: Int(port))
        }
        quitOnTerminateSignal()

        let model = PanelModel(feed: feed, server: server)
        let menu = makeMenu()
        let panel = FloatingPanel(
            model: model,
            openLink: { NSWorkspace.shared.open($0) },
            showMenu: { menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) })
        let statusItem = StatusItem(menu: menu) {
            if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
        }
        model.onChange = { [weak model] in
            guard let model else { return }
            statusItem.show(board: model.board, problem: model.problem)
        }
        self.panel = panel
        self.statusItem = statusItem
        panel.orderFrontRegardless()
        Task { await model.run() }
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
        menu.addItem(withTitle: "Ouvrir le mur", action: #selector(openWall), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Ouvrir la scène", action: #selector(openScene), keyEquivalent: "").target =
            self
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quitter Vigie", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }

    @objc private func openWall() { open("wall/") }
    @objc private func openScene() { open("scene/") }

    private func open(_ path: String) {
        if let url = feed.page(path) { NSWorkspace.shared.open(url) }
    }
}
