import AppKit
import VigieCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let server = ServerProcess()
    private let feed = Feed(
        port: ProcessInfo.processInfo.environment["VIGIE_PORT"].flatMap(UInt16.init).map(Int.init) ?? 4777)
    private var overlay: Overlay?
    private var casting = Casting.saved
    private var residents: [Resident] = []
    private var problem: String?
    private var lastDataAt = Date.now
    private var serverFailure: String?
    private var hiddenUntil: Date?
    private var termination: (any DispatchSourceSignal)?
    private var pointer = CGPoint.zero

    func applicationDidFinishLaunching(_ notification: Notification) {
        quitOnTerminateSignal()
        build()
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(rebuild), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(rebuild),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        let watch = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followPointer() }
        }
        watch.tolerance = 0.02
        RunLoop.main.add(watch, forMode: .common)
        Task { await run() }
    }

    func applicationWillTerminate(_ notification: Notification) { server.stop() }

    // Launching or reopening an app activates it, which would pull the keyboard away from his work.
    func applicationDidBecomeActive(_ notification: Notification) { NSApp.deactivate() }

    // Opening the app again is the way back from "hide for one hour".
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        hiddenUntil = nil
        refresh()
        return false
    }

    // SIGTERM skips applicationWillTerminate by default and would orphan the child server.
    private func quitOnTerminateSignal() {
        signal(SIGTERM) { _ in }
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        source.resume()
        termination = source
    }

    // MARK: Data

    private func run() async {
        var first = true
        while !Task.isCancelled {
            let result = await feed.fetch()
            if first, case .refused = result { serverFailure = server.start(port: feed.port) }
            first = false
            receive(result)
            try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(100))
        }
    }

    private func receive(_ result: FeedResult) {
        if case .snapshot(let snapshot) = result {
            lastDataAt = .now
            problem = nil
            residents = cast(snapshot.sessions)
            if residents.isEmpty {
                residents = [
                    Resident(
                        guide: "Personne à l’eau", detail: "Aucune session Claude ou Codex ouverte",
                        lost: false)
                ]
            }
        } else if let trouble = trouble(result) {
            problem = trouble
            if residents.isEmpty || residents.first?.id == Resident.guideID {
                residents = [Resident(guide: "Pas de nouvelles des sessions", detail: trouble, lost: true)]
            }
        }
        refresh()
    }

    private func trouble(_ result: FeedResult) -> String? {
        if let serverFailure { return serverFailure }
        guard Date.now.timeIntervalSince(lastDataAt) > 5 else { return nil }
        if !residents.isEmpty, residents.first?.id != Resident.guideID {
            return "Données figées depuis \(lastDataAt.formatted(date: .omitted, time: .shortened))"
        }
        if case .foreign = result { return "Port \(feed.port) occupé par un autre programme" }
        return "Le serveur ne répond pas"
    }

    private func cast(_ sessions: [Session]) -> [Resident] {
        let before = casting
        let next = casting.residents(sessions)
        if casting != before { casting.save() }
        return next
    }

    private func refresh() {
        if let until = hiddenUntil {
            if Date.now < until { return }
            hiddenUntil = nil
        }
        guard !residents.isEmpty else { return }
        if overlay == nil { build() }
        overlay?.show(residents, problem: problem)
        if overlay?.window.isVisible == false { overlay?.window.orderFrontRegardless() }
    }

    // MARK: Screen

    private func build() {
        guard let screen = NSScreen.screens.first else { return }
        overlay = Overlay(
            area: screen.visibleFrame, pixels: screen.backingScaleFactor,
            still: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, menu: makeMenu(),
            openLink: { NSWorkspace.shared.open($0) })
    }

    @objc private func rebuild() {
        overlay?.close()
        overlay = nil
        refresh()
    }

    private func followPointer() {
        let now = NSEvent.mouseLocation
        guard now != pointer else { return }
        pointer = now
        overlay?.pointerMoved(to: now)
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(
            withTitle: "Masquer pendant une heure", action: #selector(hideForAnHour), keyEquivalent: ""
        ).target = self
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quitter Vigie-A", action: #selector(NSApplication.terminate), keyEquivalent: ""
        ).target = NSApp
        return menu
    }

    @objc private func hideForAnHour() {
        hiddenUntil = .now.addingTimeInterval(3600)
        overlay?.close()
        overlay = nil
    }
}

extension Casting {
    private static let key = "casting"

    static var saved: Casting {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Casting.self, from: $0) }
            ?? Casting()
    }

    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }

    mutating func residents(_ sessions: [Session]) -> [Resident] {
        forget(exceptSessions: Set(sessions.map(\.id)), projects: Set(sessions.compactMap(\.project)))
        return sessions.map { session in
            let peers = sessions.filter { $0.project == session.project && $0.id != session.id }.map(\.id)
            return Resident(
                session,
                role: role(session: session.id, project: session.project, peers: peers, agent: session.agent))
        }
    }
}
