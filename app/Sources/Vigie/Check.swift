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

    private func session(_ id: Int, _ state: String, _ kind: String) -> String {
        let since = (Date.now.timeIntervalSince1970 - 5) * 1000
        let jobs = (0..<2).map {
            #"{"id":"b\#($0)","kind":"command","label":"Surveiller la CI","since":\#(since)}"#
        }
        return
            #"{"id":"demo-\#(id)","agent":"\#(id % 3 == 0 ? "codex" : "claude")","title":"Essai \#(id)","project":"p\#(id % 3)","state":"\#(state)","since":\#(since),"question":"Je continue ?","action":{"kind":"\#(kind)","label":"x"},"background":[\#(state == "background" ? jobs.joined(separator: ",") : "")],"logo":"/nowhere.svg","link":"claude://claude.ai/epitaxy/demo"}"#
    }

    private func residents(_ states: [String], kind: String = "read") throws -> [Resident] {
        let rows = states.enumerated().map { session($0, $1, kind) }.joined(separator: ",")
        var casting = Casting()
        return casting.residents(
            try JSONDecoder().decode(Snapshot.self, from: Data(#"{"sessions":[\#(rows)]}"#.utf8)).sessions)
    }

    private func hit(_ point: CGPoint) -> Int {
        NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
    }

    // The check runs on a screen in use: a failure must tell a window of another app from a defect.
    private func owner(_ window: Int) -> String {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        let top = windows?.first { $0[kCGWindowNumber as String] as? Int == window }
        return top?[kCGWindowOwnerName as String] as? String ?? "nothing"
    }

    private func event(_ type: NSEvent.EventType, _ window: NSWindow) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: CGPoint(x: 20, y: 20), modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func overlay(pointer: CGPoint = CGPoint(x: -999, y: -999), still: Bool = false) -> Overlay {
        let screen = NSScreen.screens[0]
        return Overlay(
            area: screen.visibleFrame, pixels: screen.backingScaleFactor, still: still, menu: menu,
            pointer: pointer, openLink: { [weak self] in self?.opened.append($0) })
    }

    private func place(_ id: String, _ overlay: Overlay) -> CGPoint {
        let at = overlay.divers[id]!.body(CACurrentMediaTime())
        return CGPoint(x: at.x + overlay.area.minX, y: at.y + overlay.area.minY)
    }

    private func isReadable(_ bubble: BubblePanel) -> Bool {
        bubble.window.isVisible && bubble.window.frame.width > 100 && bubble.window.frame.height > 30
            && bubble.window.contentView?.frame.size == bubble.window.frame.size
    }

    func run() async {
        do {
            await wait(0.3)
            print("      active at launch: \(NSApp.isActive)")
            NSApp.deactivate()
            menu.addItem(withTitle: "Essai de Vigie", action: nil, keyEquivalent: "")
            menu.delegate = self
            try drawn()
            try clearOfHome()
            try comingBack()
            try touchedTwice()
            try oneByOne()
            try words()
            try await onScreen()
        } catch { expect("no error: \(error)", false) }
        print(failures == 0 ? "PASS" : "FAILED \(failures)")
        exit(failures == 0 ? 0 : 1)
    }

    // MARK: Without showing anything

    private static let acts: [Act] = [
        .chart, .slate, .scooter, .spyglass, .conduct, .hammer, .wave(2), .present, .vigil, .rest, .fogged,
    ]

    private func drawn() throws {
        let states = [
            "working", "needs_you", "idle", "unread", "background", "unknown", "working", "idle", "working",
            "working",
        ]
        let dry = overlay()
        dry.show(try residents(states), problem: nil)
        let now = CACurrentMediaTime()
        for act in Self.acts {
            for diver in dry.divers.values { diver.rehearse(act) }
            for diver in dry.divers.values where !dry.stage.bounds.contains(diver.extent(now)) {
                let isAtHome = Act(diver.resident.state, kind: "run", urgency: 2).isUpright == act.isUpright
                if isAtHome || act.isUpright {
                    expect("\(act) inside the screen: \(diver.extent(now))", false)
                }
            }
            let badges = dry.divers.values.map { diver in
                let zero = diver.badge.convert(CGPoint.zero, to: dry.stage)
                let right = diver.badge.convert(CGPoint(x: 1, y: 0), to: dry.stage)
                let up = diver.badge.convert(CGPoint(x: 0, y: 1), to: dry.stage)
                return diver.badge.contents != nil && abs(right.x - zero.x - 1) < 0.01
                    && abs(up.y - zero.y - 1) < 0.01
            }
            expect(
                "\(act): badge upright, never mirrored, on ten divers",
                badges.count == 10 && !badges.contains(false))
        }
    }

    private func clearOfHome() throws {
        let states = ["working", "idle", "unread", "background", "unknown"]
        let dry = overlay(still: true)
        dry.show(try residents((0..<20).map { states[$0 % 5] }), problem: nil)
        let now = CACurrentMediaTime()
        for act in Self.acts {
            var (touched, covered, outside) = (0, 0, 0)
            for diver in dry.divers.values {
                diver.rehearse(act)
                let home = diver.extent(now)
                let shape = diver.silhouette(now)
                diver.makeWay(now)
                let aside = diver.extent(now)
                if dry.stage.bounds.contains(home), !dry.stage.bounds.contains(aside) { outside += 1 }
                for x in stride(from: home.minX - 4, through: home.maxX + 4, by: 6) {
                    for y in stride(from: home.minY - 4, through: home.maxY + 4, by: 6)
                    where shape.contains(CGPoint(x: x, y: y), within: Catcher.slack) {
                        touched += 1
                        if aside.contains(CGPoint(x: x, y: y)) { covered += 1 }
                    }
                }
                diver.goHome(now)
            }
            expect(
                "\(act): one step aside clears his place (\(touched) points, \(covered) covered, \(outside) outside)",
                touched > 200 && covered == 0 && outside == 0)
        }
    }

    private func comingBack() throws {
        let calm = overlay(still: true)
        calm.show(try residents(Array(repeating: "working", count: 10), kind: "other"), problem: nil)
        expect(
            "with Reduce Motion, the still drawing is the one that catches",
            calm.divers.values.allSatisfy { $0.sprite.contents as AnyObject === $0.clip.frames[$0.frame(0)] })

        for kind in ["write", "delegate", "other", "read", "run"] {
            let dry = overlay()
            dry.show(try residents(Array(repeating: "working", count: 14), kind: kind), problem: nil)
            let now = CACurrentMediaTime()
            func gap(_ diver: DiverLayer, _ now: CFTimeInterval) -> CGFloat {
                let at = diver.position(now)
                return stride(from: diver.stay.from, through: diver.stay.to, by: 2).map {
                    hypot(diver.lane.point($0).x - at.x, diver.lane.point($0).y - at.y)
                }.min() ?? 0
            }
            let divers = Array(dry.divers.values)
            for diver in divers { diver.makeWay(now) }
            let away = divers.filter { $0.isAside(now + 0.4) && gap($0, now + 0.4) > 60 }
            for diver in divers { diver.goHome(now + 4) }
            expect(
                "\(kind): \(away.count) divers who stepped aside all come back",
                away.count == 14 && away.allSatisfy { gap($0, now + 6) < 30 })
            let swimmers = divers.filter { $0.act.pace != nil && $0.stay.to - $0.stay.from > 20 }
            if swimmers.isEmpty { continue }
            for diver in swimmers { diver.update(diver.resident, stay: diver.stay, now: now + 7) }
            expect(
                "\(kind): \(swimmers.count) swimmers are off again",
                swimmers.allSatisfy { $0.position(now + 7.1) != $0.position(now + 7.6) })
        }

        let first = overlay()
        first.show(try residents(["working", "idle"]), problem: nil)
        let rebuilt = overlay(pointer: place("demo-1", first))
        rebuilt.show(try residents(["working", "idle"]), problem: nil)
        rebuilt.watch(CACurrentMediaTime() + 1.5)
        expect(
            "after a rebuild, a motionless pointer still makes him move", rebuilt.divers["demo-1"]!.dodging)
        first.close()
        rebuilt.close()
    }

    private func touchedTwice() throws {
        let guide = Resident(guide: "Personne à l’eau", detail: "", lost: false)
        for (name, crowd) in [
            ("a sleeper", try residents(["idle"])), ("a swimmer", try residents(["working"], kind: "run")),
            ("the guide", [guide]),
        ] {
            let dry = overlay()
            dry.show(crowd, problem: nil)
            let id = crowd[0].id
            let diver = dry.divers[id]!
            let now = CACurrentMediaTime()
            func there(_ point: CGPoint) -> CGPoint {
                CGPoint(x: point.x + dry.area.minX, y: point.y + dry.area.minY)
            }
            let home = diver.body(now)
            dry.pointerMoved(to: there(home), now: now, pressed: false)
            expect("\(name): the first touch only makes him step aside", dry.hovered == nil && diver.dodging)
            dry.pointerMoved(to: there(diver.body(now + 0.2)), now: now + 0.2, pressed: false)
            expect("\(name): on his way he is no target", dry.hovered == nil)
            let aside = diver.body(now + 0.4)
            dry.pointerMoved(to: there(aside), now: now + 0.3, pressed: false)
            dry.arm(now + 0.4, pressed: false)
            expect("\(name): who waits for him there can talk to him", dry.hovered == id)
            dry.pointerMoved(to: there(home), now: now + 1, pressed: false)
            expect(
                "\(name): leaving him for the freed place does not bring him back",
                dry.hovered == nil && diver.isAside(now + 1))
            dry.pointerMoved(to: there(aside), now: now + 1.1, pressed: false)
            expect("\(name): he can be pointed at again", dry.hovered == id)
            dry.watch(now + 7.5)
            let after = diver.silhouette(now + 10)
            expect(
                "\(name): a pointer that rests on him sends him home, out of its way",
                dry.hovered == nil && !diver.dodging && diver.inset(now + 10) == 0
                    && !after.contains(aside, within: Catcher.slack))

            let place = diver.body(now + 10)
            dry.pointerMoved(to: there(place), now: now + 10, pressed: false)
            dry.watch(now + 60)
            expect("\(name): a pointer on the freed place keeps him away", diver.isAside(now + 60))
            dry.pointerMoved(to: CGPoint(x: dry.area.midX, y: dry.area.midY), now: now + 61, pressed: false)
            dry.watch(now + 61)
            expect("\(name): then he goes home", !diver.dodging)
            dry.pointerMoved(to: there(place), now: now + 61.2, pressed: false)
            expect("\(name): unless the pointer is there first", diver.dodging && dry.hovered == nil)
        }

        let calm = overlay(still: true)
        calm.show(try residents(["idle"]), problem: nil)
        calm.pointerMoved(to: place("demo-0", calm), pressed: false)
        expect(
            "with Reduce Motion he is aside at once",
            calm.hovered == nil && calm.divers["demo-0"]!.isAside(CACurrentMediaTime()))
        calm.pointerMoved(to: place("demo-0", calm), pressed: false)
        expect("and there he can be pointed at", calm.hovered == "demo-0")

        let busy = overlay()
        busy.show(try residents(["working"], kind: "run"), problem: nil)
        busy.pointerMoved(to: place("demo-0", busy), pressed: false)
        let diver = busy.divers["demo-0"]!
        let later = CACurrentMediaTime() + 1
        let before = diver.position(later)
        busy.show(try residents(["working"], kind: "write"), problem: nil)
        let now = diver.position(later)
        expect(
            "a change of tool leaves him aside",
            diver.act == .slate && diver.isAside(later) && hypot(now.x - before.x, now.y - before.y) < 20)

        let lost = overlay()
        lost.show(try residents(["idle"]), problem: nil)
        lost.show(try residents(["idle"]), problem: "Données figées")
        lost.pointerMoved(to: place("demo-0", lost), pressed: false)
        expect(
            "a frozen diver is pointed at where he is",
            lost.hovered == "demo-0" && !lost.divers["demo-0"]!.dodging)
        lost.show(try residents(["idle"]), problem: nil)
        expect(
            "and steps aside when life resumes", lost.hovered == nil && lost.divers["demo-0"]!.dodging)
    }

    private func oneByOne() throws {
        let dry = overlay()
        dry.show(try residents(Array(repeating: "idle", count: 8)), problem: nil)
        let row = ["demo-0", "demo-2", "demo-4", "demo-6"]
        let homes = row.map { place($0, dry) }
        var now = CACurrentMediaTime()
        for (index, home) in homes.enumerated() {
            now += 0.5
            dry.pointerMoved(to: home, now: now, pressed: false)
            expect(
                "sleeper \(index + 1) of the row steps aside, alone",
                row.map { dry.divers[$0]!.dodging } == row.indices.map { $0 <= index }
                    && dry.hovered == nil)
        }
        let point = CGPoint(x: homes[3].x - dry.area.minX, y: homes[3].y - dry.area.minY)
        expect(
            "and nobody covers the pointer",
            dry.divers.values.allSatisfy { !$0.extent(now + 0.4).contains(point) })
        dry.pointerMoved(to: CGPoint(x: dry.area.midX, y: dry.area.midY), now: now + 1, pressed: false)
        dry.watch(now + 1)
        expect(
            "the whole row comes home",
            row.allSatisfy { !dry.divers[$0]!.dodging && dry.divers[$0]!.inset(now + 3) == 0 })
    }

    private func words() throws {
        let watching = try residents(["background"])[0]
        let speech = Speech(full: watching, problem: nil, now: .now)
        expect(
            "the bubble names the background task", speech.body?.contains("Attend : Surveiller la CI") == true
        )
        expect("and counts the others", speech.body?.hasSuffix("+ 1 autre") == true)
        expect("in French", speech.caption.contains("Tâche en arrière-plan"))
        expect("he watches, neither works nor sleeps", Act(.background, kind: "run", urgency: 0) == .vigil)
        let home = NSHomeDirectory()
        expect(
            "no logo is read where macOS would ask",
            !Badges.isFree("\(home)/Documents/a.svg") && !Badges.isFree("\(home)/src/../Desktop/a.svg")
                && !Badges.isFree("/Volumes/x/a.svg") && Badges.isFree("\(home)/src/a.svg"))
    }

    // MARK: On his screen, for a few seconds

    private func onScreen() async throws {
        let began = CACurrentMediaTime()
        let overlay = overlay()
        func place(_ id: String) -> CGPoint { self.place(id, overlay) }
        func shown(_ id: String) -> CGPoint? { overlay.divers[id]!.root.presentation()?.position }
        let middle = CGPoint(x: overlay.area.midX, y: overlay.area.midY)
        let states = [
            "working", "needs_you", "idle", "unread", "working", "unknown", "working", "background",
            "needs_you", "working",
        ]
        overlay.show(try residents(states), problem: nil)
        overlay.window.orderFrontRegardless()
        let launched = CACurrentMediaTime()
        await wait(0.2)
        expect("who already waits at launch is announced", isReadable(overlay.bubble))
        let firstBubble = overlay.bubble.window.frame
        overlay.watch(launched + 8.5)
        expect("then the next one", isReadable(overlay.bubble) && overlay.bubble.window.frame != firstBubble)
        overlay.watch(launched + 17)
        expect("then silence", !overlay.bubble.window.isVisible)

        let ours = [overlay.window, overlay.catcherWindow, overlay.bubble.window].map(\.windowNumber)
        expect("clicks pass through a diver nobody points at", !ours.contains(hit(place("demo-1"))))
        expect("clicks pass through the middle", !ours.contains(hit(middle)))
        await wait(0.6)
        let now = CACurrentMediaTime()
        let presented = shown("demo-0") ?? .zero
        let computed = overlay.divers["demo-0"]!.position(now)
        expect(
            "hit area follows what is on screen",
            hypot(presented.x - computed.x, presented.y - computed.y) < 3)
        let inStep = overlay.divers.values.count { diver in
            let image = diver.sprite.presentation()?.contents as AnyObject
            return [-0.1, -0.05, 0, 0.05].contains { image === diver.clip.frames[diver.frame(now + $0)] }
        }
        expect("and the drawing that is on screen (\(inStep) of 10)", inStep >= 9)

        var homes: [String: CGPoint] = [:]
        for id in ["demo-1", "demo-0", "demo-3", "demo-7"] {
            let home = place(id)
            homes[id] = home
            overlay.pointerMoved(to: middle, pressed: false)
            overlay.pointerMoved(to: home, pressed: false)
            expect(
                "\(id) \(overlay.divers[id]!.act): the first touch lets the click through",
                !ours.contains(hit(home)) && overlay.hovered == nil && !overlay.bubble.window.isVisible)
            await wait(0.4)
            let target = place(id)
            let seen = shown(id) ?? .zero
            let expected = overlay.divers[id]!.position(CACurrentMediaTime())
            let spot = CGPoint(x: home.x - overlay.area.minX, y: home.y - overlay.area.minY)
            expect(
                "\(id): then he is seen aside and his place is free",
                hypot(seen.x - expected.x, seen.y - expected.y) < 3 && !ours.contains(hit(home))
                    && !overlay.divers[id]!.extent(CACurrentMediaTime()).contains(spot))

            let start = CACurrentMediaTime()
            overlay.pointerMoved(to: target, pressed: false)
            while hit(target) != overlay.catcherWindow.windowNumber, CACurrentMediaTime() - start < 0.2 {
                await wait(0.002)
            }
            let delay = Int((CACurrentMediaTime() - start) * 1000)
            if delay > 40 { print("      on top of him: \(owner(hit(target)))") }
            expect("\(id): a jump straight onto him there is caught in \(delay) ms", delay < 45)
            let isOnFloor = home.y < overlay.area.minY + 80
            let inward: CGFloat = isOnFloor ? 0 : home.x < middle.x ? 85 : -85
            overlay.pointerMoved(
                to: CGPoint(x: target.x + inward, y: target.y + (isOnFloor ? 85 : 0)), pressed: false)
            await wait(0.04)
            expect(
                "\(id): someone coming near needs no more wait",
                overlay.hovered == nil && hit(place(id)) == overlay.catcherWindow.windowNumber)
            overlay.pointerMoved(to: place(id), pressed: false)
            await wait(0.06)
            let frame = overlay.catcherWindow.frame
            let shape = overlay.divers[id]!.silhouette(CACurrentMediaTime()).moved(by: overlay.area.origin)
            var (body, empty, wrong) = (0, 0, 0)
            for x in stride(from: frame.minX + 1, to: frame.maxX, by: 5) {
                for y in stride(from: frame.minY + 1, to: frame.maxY, by: 5) {
                    let isCatcher = hit(CGPoint(x: x, y: y)) == overlay.catcherWindow.windowNumber
                    if shape.contains(CGPoint(x: x, y: y), within: 3.5) {
                        body += 1
                        if !isCatcher { wrong += 1 }
                    } else if !shape.contains(CGPoint(x: x, y: y), within: 6.5) {
                        empty += 1
                        if isCatcher { wrong += 1 }
                    }
                }
            }
            expect(
                "\(id): only the silhouette catches (\(body) points on him, \(empty) empty, \(wrong) wrong)",
                body > 20 && empty > 20 && wrong == 0)
        }

        overlay.pointerMoved(to: place("demo-0"), pressed: false)
        await wait(0.3)
        expect("the second touch opens a bubble he can read", isReadable(overlay.bubble))
        expect(
            "no window takes the keyboard",
            NSApp.keyWindow == nil && !overlay.catcherWindow.canBecomeKey && !NSApp.isActive)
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

        let aside = place("demo-3")
        overlay.pointerMoved(to: aside, pressed: false)
        overlay.pointerMoved(to: aside, now: CACurrentMediaTime() - 7, pressed: false)
        overlay.watch(CACurrentMediaTime())
        await wait(1.8)
        let back = place("demo-3")
        expect(
            "a pointer that rests on him sends him home",
            hypot(back.x - homes["demo-3"]!.x, back.y - homes["demo-3"]!.y) < 1)
        expect("and frees what was under him", !ours.contains(hit(aside)))
        overlay.pointerMoved(to: middle, pressed: false)
        overlay.watch(CACurrentMediaTime())
        expect("everybody else goes home too", overlay.divers.values.allSatisfy { !$0.dodging })

        var changed = states
        changed[4] = "needs_you"
        overlay.show(try residents(changed), problem: nil)
        expect("a new question speaks up", isReadable(overlay.bubble))
        overlay.show(try residents(changed), problem: "Données figées")
        expect("lost data takes the question away", !overlay.bubble.window.isVisible)
        await wait(0.2)
        let still = shown("demo-0")
        overlay.pointerMoved(to: place("demo-9"), pressed: false)
        await wait(0.4)
        expect(
            "a frozen diver still explains himself, where he is",
            isReadable(overlay.bubble) && hit(place("demo-9")) == overlay.catcherWindow.windowNumber)
        expect(
            "lost data freezes and fades",
            shown("demo-0") == still && (overlay.stage.presentation()?.opacity ?? 1) < 0.5)
        overlay.pointerMoved(to: middle, pressed: false)
        overlay.show(try residents(changed), problem: nil)
        await wait(0.8)
        expect("and life resumes", overlay.stage.presentation()?.opacity == 1 && shown("demo-0") != still)

        let next = self.overlay()
        next.inherit(overlay)
        overlay.close()
        next.show(try residents(changed), problem: nil)
        expect("a new screen layout does not ask again", !next.bubble.window.isVisible)
        next.close()
        print("      on screen for \(Int(CACurrentMediaTime() - began)) s")
    }
}
