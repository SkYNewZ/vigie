import AppKit
import VigieCore

// Drives the real windows with a simulated pointer: the operator's own mouse is never touched.
@MainActor
final class Check: NSObject, NSMenuDelegate {
    private var menuOpened = false
    private let menu = NSMenu()
    func menuWillOpen(_ menu: NSMenu) { menuOpened = true }

    private var opened: [URL] = []
    private var failures = 0

    private func expect(_ name: String, _ truth: Bool) {
        print(truth ? "ok    \(name)" : "FAIL  \(name)")
        if !truth { failures += 1 }
    }

    private func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func session(_ id: Int, _ state: String) -> String {
        let since = (Date.now.timeIntervalSince1970 - 5) * 1000
        return
            #"{"id":"demo-\#(id)","agent":"\#(id % 3 == 0 ? "codex" : "claude")","title":"Essai \#(id)","project":"p\#(id % 3)","state":"\#(state)","since":\#(since),"question":"Je continue ?","action":{"kind":"read","label":"x"},"link":"claude://claude.ai/epitaxy/demo"}"#
    }

    private func residents(_ states: [String]) throws -> [Resident] {
        let json = #"{"sessions":[\#(states.enumerated().map { session($0, $1) }.joined(separator: ","))]}"#
        var casting = Casting()
        return casting.residents(try JSONDecoder().decode(Snapshot.self, from: Data(json.utf8)).sessions)
    }

    private func hit(_ point: CGPoint) -> Int {
        NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
    }

    private func event(_ type: NSEvent.EventType, _ window: NSWindow) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: CGPoint(x: 20, y: 20), modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    func run() async {
        do { try await scenario() } catch { expect("no error: \(error)", false) }
        print(failures == 0 ? "PASS" : "FAILED \(failures)")
        exit(failures == 0 ? 0 : 1)
    }

    private func scenario() async throws {
        await wait(0.3)
        print("      active at launch: \(NSApp.isActive)")
        NSApp.deactivate()
        await wait(0.3)
        let screen = NSScreen.screens[0]
        menu.addItem(withTitle: "Essai de Vigie-A", action: nil, keyEquivalent: "")
        menu.delegate = self
        let overlay = Overlay(
            area: screen.visibleFrame, pixels: screen.backingScaleFactor, still: false, menu: menu,
            openLink: { [weak self] in self?.opened.append($0) })
        let states = [
            "working", "needs_you", "idle", "unread", "working", "unknown", "working", "idle", "needs_you",
            "working",
        ]
        overlay.show(try residents(states), problem: nil)
        overlay.window.orderFrontRegardless()
        await wait(1)

        func place(_ id: String) -> CGPoint {
            let at = overlay.divers[id]!.body(CACurrentMediaTime())
            return CGPoint(x: at.x + overlay.area.minX, y: at.y + overlay.area.minY)
        }
        func shown(_ id: String) -> CGPoint? { overlay.divers[id]!.root.presentation()?.position }
        func bubbleShows() -> Bool {
            let window = overlay.bubble.window
            return window.isVisible && window.frame.width > 100 && window.frame.height > 30
        }
        let middle = CGPoint(x: screen.frame.midX, y: screen.frame.midY)

        expect("ten divers", overlay.divers.count == 10)
        for act: Act in [.torch, .scooter, .net, .swim] {
            for diver in overlay.divers.values where !diver.act.isUpright { diver.rehearse(act) }
            for diver in overlay.divers.values where !diver.act.isUpright {
                expect("\(act) stays inside", overlay.stage.bounds.contains(diver.silhouette))
            }
        }
        for diver in overlay.divers.values where !overlay.stage.bounds.contains(diver.silhouette) {
            expect("inside visibleFrame: \(diver.act) \(diver.silhouette) in \(overlay.stage.bounds)", false)
        }
        let ours = [overlay.window, overlay.catcherWindow, overlay.bubble.window].map(\.windowNumber)
        expect("clicks pass through a diver nobody points at", !ours.contains(hit(place("demo-1"))))
        expect("clicks pass through the middle", !ours.contains(hit(middle)))

        let presented = shown("demo-0") ?? .zero
        let computed = overlay.divers["demo-0"]!.position(CACurrentMediaTime())
        expect(
            "hit area follows what is on screen",
            hypot(presented.x - computed.x, presented.y - computed.y) < 3)

        overlay.pointerMoved(to: place("demo-0"), pressed: false)
        await wait(0.4)
        expect(
            "a swimmer he points at stops and is catchable",
            hit(place("demo-0")) == overlay.catcherWindow.windowNumber)
        expect("hover opens the bubble", bubbleShows())
        expect(
            "no window takes the keyboard",
            NSApp.keyWindow == nil && !overlay.catcherWindow.canBecomeKey)
        expect("the app never becomes active again", !NSApp.isActive)
        let near = overlay.catcherWindow.frame
        expect("only the diver catches clicks", !ours.contains(hit(CGPoint(x: near.midX, y: near.maxY + 40))))
        let closing = Timer(timeInterval: 0.3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.menu.cancelTracking() }
        }
        RunLoop.main.add(closing, forMode: .common)
        overlay.catcherWindow.sendEvent(event(.rightMouseDown, overlay.catcherWindow))
        expect("right-click opens the menu", menuOpened)
        overlay.pointerMoved(to: place("demo-0"), pressed: false)
        overlay.catcherWindow.sendEvent(event(.leftMouseDown, overlay.catcherWindow))
        overlay.catcherWindow.sendEvent(event(.leftMouseUp, overlay.catcherWindow))
        expect("click opens the session", opened.map(\.absoluteString) == ["claude://claude.ai/epitaxy/demo"])
        expect("the catcher leaves after the click", !overlay.catcherWindow.isVisible)

        let before = place("demo-3")
        overlay.pointerMoved(to: before, now: CACurrentMediaTime() - 7, pressed: false)
        overlay.watch(CACurrentMediaTime())
        await wait(2.6)
        let after = place("demo-3")
        expect(
            "a pointer that rests makes him swim aside", hypot(after.x - before.x, after.y - before.y) > 80)
        expect("and frees what was under him", !ours.contains(hit(before)))
        overlay.pointerMoved(to: middle, pressed: false)

        var changed = states
        changed[4] = "needs_you"
        overlay.show(try residents(changed), problem: nil)
        await wait(0.2)
        expect("a new question speaks up", bubbleShows())

        overlay.show(try residents(changed), problem: "Données figées")
        await wait(0.2)
        let still = shown("demo-0")
        await wait(0.6)
        expect(
            "lost data freezes and fades",
            shown("demo-0") == still && (overlay.stage.presentation()?.opacity ?? 1) < 0.5)
        overlay.show(try residents(changed), problem: nil)
        await wait(1)
        expect("and life resumes", overlay.stage.presentation()?.opacity == 1 && shown("demo-0") != still)
        overlay.close()
    }
}
