import AppKit
import ImageIO
import UniformTypeIdentifiers
import VigieCore

@MainActor
enum Render {
    static func write(_ context: CGContext, _ url: URL) {
        guard let image = context.makeImage(),
            let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return }
        CGImageDestinationAddImage(out, image, nil)
        CGImageDestinationFinalize(out)
    }

    static func fill(_ c: CGContext, _ rect: CGRect, _ hex: Int, radius: CGFloat = 0) {
        c.setFillColor(NSColor(hex: hex).cgColor)
        c.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        c.fillPath()
    }

    static func label(_ text: String, _ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ hex: Int, size: CGFloat = 11) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        let string = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: NSColor(hex: hex),
        ])
        string.draw(at: CGPoint(x: x - string.size().width / 2, y: y))
        NSGraphicsContext.restoreGraphicsState()
    }

    static func one(_ c: CGContext, _ pose: Pose, at x: CGFloat, top: CGFloat, length: CGFloat, look: Look, t: Double, alpha: CGFloat = 1) {
        c.saveGState()
        c.clip(to: CGRect(x: x - 70, y: top, width: 140, height: 400))
        c.translateBy(x: x, y: top)
        c.setAlpha(alpha)
        c.beginTransparencyLayer(auxiliaryInfo: nil)
        creature(look, pose, length: length, seed: 0).draw(c, t: t)
        c.endTransparencyLayer()
        c.restoreGState()
    }

    static func states(_ url: URL) {
        let works: [(String, Work)] = [("lit", .read), ("écrit", .write), ("lance", .run), ("cherche sur le web", .web), ("délègue", .delegate), ("bricole", .tool)]
        var cells: [(String, Pose, CGFloat, CGFloat)] = works.map { ($0.0, Pose(state: .working, work: $0.1, helpers: $0.1 == .delegate ? 3 : 0), 22, 1) }
        cells += [
            ("t’attend (< 2 min)", Pose(state: .needsYou, step: 0), 36, 1),
            ("t’attend (2 à 10 min)", Pose(state: .needsYou, step: 1), 52, 1),
            ("t’attend (> 10 min)", Pose(state: .needsYou, step: 2), 68, 1),
            ("fini, à lire", Pose(state: .unread), 30, 1),
            ("disponible", Pose(state: .idle), 30, 1),
            ("inconnu", Pose(state: .unknown), 22, 1),
        ]
        cells.append(("données perdues", Pose(state: .working, work: .read), 22, 0.35))
        let claudeCells = 14
        cells.append(("à côté : Claude", Pose(state: .working, work: .read), 22, 1))
        cells += [
            ("Codex lit", Pose(state: .working, work: .read), 22, 1),
            ("Codex écrit", Pose(state: .working, work: .write), 22, 1),
            ("Codex lance", Pose(state: .working, work: .run), 22, 1),
            ("Codex délègue", Pose(state: .working, work: .delegate, helpers: 3), 22, 1),
            ("Codex t’attend", Pose(state: .needsYou, step: 1), 50, 1),
            ("Codex a fini", Pose(state: .unread), 30, 1),
            ("Codex disponible", Pose(state: .idle), 30, 1),
        ]
        let columns = 7
        let cell = CGSize(width: 130, height: 176)
        let rows = (cells.count + columns - 1) / columns
        let panel = CGSize(width: cell.width * CGFloat(columns), height: cell.height * CGFloat(rows))
        guard let c = bitmap(CGSize(width: panel.width, height: panel.height * 2), scale: 2) else { return }
        for (half, colors) in [(0, (0xeceae4, 0x3a3542)), (1, (0x17161c, 0xd8d5df))] {
            let base = CGFloat(half) * panel.height
            fill(c, CGRect(x: 0, y: base, width: panel.width, height: panel.height), colors.0)
            for (i, entry) in cells.enumerated() {
                let x = (CGFloat(i % columns) + 0.5) * cell.width
                let y = base + CGFloat(i / columns) * cell.height
                let look = Look(
                    id: "demo-\(i)", project: ["boutique", "tableau-de-bord", "maison", "media", "meteo"][i % 5],
                    agent: i >= claudeCells ? .codex : .claude)
                one(c, entry.1, at: x, top: y, length: entry.2, look: look, t: 0.3, alpha: entry.3)
                label(entry.0, c, x, y + cell.height - 18, colors.1)
            }
        }
        write(c, url)
    }

    static func strip(_ url: URL) {
        let rows: [(String, Pose, Double)] = [
            ("lance", Pose(state: .working, work: .run), 0.09),
            ("écrit", Pose(state: .working, work: .write), 0.14),
            ("bricole", Pose(state: .working, work: .tool), 0.18),
            ("lit", Pose(state: .working, work: .read), 0.4),
            ("t’attend", Pose(state: .needsYou, step: 0), 0.21),
            ("t’attend, longtemps", Pose(state: .needsYou, step: 2), 0.16),
            ("Codex écrit", Pose(state: .working, work: .write), 0.15),
        ]
        let frames = 8
        let cell = CGSize(width: 110, height: 140)
        let size = CGSize(width: 120 + cell.width * CGFloat(frames), height: cell.height * CGFloat(rows.count))
        guard let c = bitmap(size, scale: 2) else { return }
        fill(c, CGRect(origin: .zero, size: size), 0xeceae4)
        for (r, row) in rows.enumerated() {
            let top = CGFloat(r) * cell.height
            if r % 2 == 1 { fill(c, CGRect(x: 0, y: top, width: size.width, height: cell.height), 0x23212a) }
            label(row.0, c, 60, top + 64, r % 2 == 1 ? 0xd8d5df : 0x3a3542)
            for f in 0..<frames {
                one(c, row.1, at: 120 + (CGFloat(f) + 0.5) * cell.width, top: top, length: 38,
                    look: Look(id: "demo-\(r)", project: ["boutique", "maison", "media", "meteo"][r % 4], agent: row.0.hasPrefix("Codex") ? .codex : .claude),
                    t: Double(f) * row.2)
            }
        }
        write(c, url)
    }

    static func desk(_ url: URL, sessions: [Session]) {
        let size = CGSize(width: 1512, height: 982)
        guard let c = bitmap(size, scale: 1) else { return }
        fill(c, CGRect(origin: .zero, size: size), 0x8d9aa6)
        fill(c, CGRect(x: 0, y: 0, width: 1512, height: 33), 0xdfe3e8)
        label("Terminal   Fichier   Édition   Présentation", c, 180, 9, 0x222222, size: 12)
        fill(c, CGRect(x: 40, y: 70, width: 900, height: 800), 0xfbfaf8, radius: 12)
        fill(c, CGRect(x: 40, y: 70, width: 900, height: 38), 0xe8e5e0, radius: 12)
        fill(c, CGRect(x: 870, y: 130, width: 600, height: 740), 0x1c1b22, radius: 12)
        for i in 0..<30 {
            fill(c, CGRect(x: 70, y: 130 + CGFloat(i) * 23, width: CGFloat(180 + (i * 137) % 520), height: 8), 0xd5d2cc, radius: 4)
            fill(c, CGRect(x: 960, y: 160 + CGFloat(i) * 22, width: CGFloat(80 + (i * 91) % 330), height: 7), 0x3d3b49, radius: 3)
        }
        fill(c, CGRect(x: 470, y: 908, width: 572, height: 66), 0xc4ccd4, radius: 20)
        for i in 0..<9 { fill(c, CGRect(x: 484 + CGFloat(i) * 62, y: 916, width: 50, height: 50), 0x6d7a88, radius: 12) }
        var perches = Perches()
        let placed = place(sessions, perches: &perches, width: size.width, now: .now)
        c.saveGState()
        c.clip(to: CGRect(x: 0, y: 33, width: size.width, height: size.height - 33))
        c.translateBy(x: 0, y: 33)
        for item in placed {
            c.saveGState()
            c.translateBy(x: item.x, y: 0)
            item.tree.draw(c, t: 0.3)
            c.restoreGState()
        }
        if let waiting = placed.first(where: { $0.pose.state == .needsYou }) {
            let bubble = Bubble(waiting.session, question: true)
            bubble.draw(at: bubbleOrigin(waiting, bubble.size, width: size.width), in: c)
        }
        c.restoreGState()
        write(c, url)
    }

    static func all(into directory: URL, port: Int) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        states(directory.appending(path: "states.png"))
        strip(directory.appending(path: "strip.png"))
        guard let url = URL(string: "http://127.0.0.1:\(port)/api/snapshot"),
            let data = try? Data(contentsOf: url),
            let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
            snapshot.sessions.allSatisfy({ $0.id.hasPrefix("demo-") })
        else {
            print("desk.png skipped: no demo server on port \(port)")
            return
        }
        desk(directory.appending(path: "desk.png"), sessions: snapshot.sessions)
    }
}

func bubbleOrigin(_ item: Placed, _ size: CGSize, width: CGFloat) -> CGPoint {
    CGPoint(x: min(max(item.x - size.width / 2, 6), width - size.width - 6), y: item.hit.maxY + 10)
}
