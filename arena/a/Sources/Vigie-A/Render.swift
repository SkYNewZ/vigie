import AppKit
import VigieCore

@MainActor
struct Render {
    let folder: URL
    private let light = Tint(0xf4f4f2)
    private let dark = Tint(0x1b1d22)

    static let cast: [Role] =
        Headgear.allCases.enumerated().map { i, head in
            Role(team: i, headgear: head, skin: i % 5, find: Find(rawValue: i % 4)!)
        }
        + [(1, Headgear.hood), (4, .bun), (5, .beanie), (7, .mohawk)].map {
            Role(team: $0.0, headgear: $0.1, skin: $0.0 % 5, find: Find(rawValue: $0.0 % 4)!, agent: .codex)
        }

    private func page(_ name: String, _ size: CGSize, scale: CGFloat, _ draw: (CGContext) -> Void) throws {
        let context = Clips.context(CGSize(width: size.width * scale, height: size.height * scale))
        context.scaleBy(x: scale, y: scale)
        draw(context)
        try save(context, name)
    }

    func save(_ context: CGContext, _ name: String) throws {
        let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(
            using: .png, properties: [:])!
        try png.write(to: folder.appending(path: name))
    }

    private func fill(_ c: CGContext, _ rect: CGRect, _ tint: Tint) {
        c.setFillColor(tint.cg)
        c.fill(rect)
    }

    static func label(_ c: CGContext, _ text: String, _ at: CGPoint, _ tint: Tint, size: CGFloat = 9) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: .medium),
                .foregroundColor: NSColor(cgColor: tint.cg)!,
            ]
        ).draw(at: at)
        NSGraphicsContext.restoreGraphicsState()
    }

    private func stamp(_ c: CGContext, _ role: Role, _ act: Act, _ phase: CGFloat, at: CGPoint) {
        c.saveGState()
        c.translateBy(x: at.x, y: at.y)
        c.scaleBy(x: DiverArt.scale, y: DiverArt.scale)
        DiverArt(outfit: Outfit(role), act: act).sketch(phase).draw(in: c)
        c.restoreGState()
    }

    static let columns: [(String, Act)] = [
        ("lit", .torch), ("écrit", .slate), ("exécute", .scooter), ("web", .net), ("délègue", .conduct),
        ("autre", .swim), ("attend", .wave(0)), ("> 2 min", .wave(1)), ("> 10 min", .wave(2)),
        ("fini", .present),
        ("au repos", .rest), ("inconnu", .fogged),
    ]

    func states() throws {
        let cell = CGSize(width: 108, height: 112)
        let half = cell.height * CGFloat(Self.cast.count) + 18
        try page("states.png", CGSize(width: cell.width * 12 + 10, height: half * 2), scale: 2) { c in
            for (block, ground) in [light, dark].enumerated() {
                let base = half * CGFloat(1 - block)
                fill(c, CGRect(x: 0, y: base, width: 2000, height: half), ground)
                let text = block == 0 ? Tint(0x33424a) : Tint(0xcfd8da)
                for (row, role) in Self.cast.enumerated() {
                    Self.label(c, role.agent.label, p(6, base + half - 32 - CGFloat(row) * cell.height), text)
                }
                for (i, column) in Self.columns.enumerated() {
                    Self.label(c, column.0, p(CGFloat(i) * cell.width + 44, base + half - 14), text)
                    for (row, role) in Self.cast.enumerated() {
                        let x = CGFloat(i) * cell.width + (column.1.isUpright ? 58 : 48)
                        stamp(
                            c, role, column.1, 0.2,
                            at: p(x, base + half - 18 - CGFloat(row + 1) * cell.height + 34))
                    }
                }
            }
        }
    }

    func strip() throws {
        let rows: [(String, Act, Role)] = [
            ("travaille : nage", .swim, Self.cast[1]), ("travaille : exécute", .scooter, Self.cast[3]),
            ("travaille : écrit", .slate, Self.cast[4]), ("travaille : web", .net, Self.cast[0]),
            ("travaille : délègue", .conduct, Self.cast[6]),
            ("Codex : exécute", .scooter, Self.cast[9]), ("Codex : lit", .torch, Self.cast[10]),
            ("attend", .wave(1), Self.cast[2]), ("Codex : attend", .wave(1), Self.cast[8]),
            ("fini", .present, Self.cast[5]),
        ]
        try page("strip.png", CGSize(width: 8 * 116, height: CGFloat(rows.count) * 118), scale: 2) { c in
            for (i, row) in rows.enumerated() {
                let y = CGFloat(rows.count - 1 - i) * 118
                fill(c, CGRect(x: 0, y: y, width: 1000, height: 118), i % 2 == 0 ? light : dark)
                Self.label(c, row.0, p(8, y + 104), i % 2 == 0 ? Tint(0x33424a) : Tint(0xcfd8da))
                for frame in 0..<8 {
                    stamp(c, row.2, row.1, CGFloat(frame) / 8, at: p(CGFloat(frame) * 116 + 52, y + 36))
                }
            }
        }
    }

    static func demo() throws -> [Session] {
        let port = ProcessInfo.processInfo.environment["VIGIE_PORT"] ?? "4791"
        let data = try Data(contentsOf: URL(string: "http://127.0.0.1:\(port)/api/snapshot")!)
        let sessions = try JSONDecoder().decode(Snapshot.self, from: data).sessions
        precondition(sessions.allSatisfy { $0.id.hasPrefix("demo-") }, "images are made from demo data only")
        return sessions
    }

    func bubbles() throws {
        var casting = Casting()
        let residents = casting.residents(try Self.demo())
        let waiting = residents.first { $0.state == .needsYou }!
        let working = residents.filter { $0.state == .working }
        let codex = residents.first { $0.role.agent == .codex } ?? working[2]
        let speeches = [
            Speech(full: waiting, problem: nil, now: .now), Speech(question: waiting),
            Speech(full: working[0], problem: nil, now: .now), Speech(full: codex, problem: nil, now: .now),
            Speech(full: residents.first { $0.state == .unread }!, problem: nil, now: .now),
            Speech(
                full: residents.first { $0.state == .idle }!, problem: "Données figées depuis 21:55",
                now: .now),
        ]
        try page("bubbles.png", CGSize(width: 860, height: 300), scale: 2) { c in
            fill(c, CGRect(x: 0, y: 0, width: 430, height: 300), light)
            fill(c, CGRect(x: 430, y: 0, width: 430, height: 300), dark)
            for (i, speech) in speeches.enumerated() {
                let view = BubbleView(speech, tailOnLeft: i % 3 != 2)
                c.saveGState()
                c.translateBy(x: 16 + CGFloat(i % 3) * 282, y: (i < 3 ? 222 : 78) - view.frame.height / 2)
                NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
                view.draw(view.bounds)
                c.restoreGState()
            }
        }
    }

    func desk() throws {
        let area = CGRect(x: 0, y: 72, width: 1512, height: 982 - 72 - 33)
        var casting = Casting()
        let overlay = Overlay(area: area, pixels: 2, still: true, menu: NSMenu(), openLink: { _ in })
        overlay.show(casting.residents(try Self.demo()), problem: nil)
        overlay.stage.layoutIfNeeded()
        try page("desk.png", CGSize(width: 1512, height: 982), scale: 2) { c in
            fakeDesktop(c)
            c.translateBy(x: area.minX, y: area.minY)
            overlay.stage.render(in: c)
        }
    }

    private func fakeDesktop(_ c: CGContext) {
        fill(c, CGRect(x: 0, y: 0, width: 1512, height: 982), Tint(0x7f95a3))
        fill(c, CGRect(x: 0, y: 949, width: 1512, height: 33), Tint(0xd7dfe3))
        func round(_ rect: CGRect, _ radius: CGFloat, _ tint: Tint) {
            c.setFillColor(tint.cg)
            c.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            c.fillPath()
        }
        func window(_ rect: CGRect, _ ground: Tint, _ line: Tint, _ side: Tint) {
            round(rect, 12, ground)
            fill(c, CGRect(x: rect.minX, y: rect.minY + 12, width: 190, height: rect.height - 24), side)
            for i in 0..<3 {
                c.setFillColor(line.cg)
                c.fillEllipse(
                    in: CGRect(x: rect.minX + 14 + CGFloat(i) * 20, y: rect.maxY - 26, width: 12, height: 12))
            }
            for i in 0..<Int((rect.height - 90) / 24) {
                let y = rect.maxY - 64 - CGFloat(i) * 24
                fill(c, CGRect(x: rect.minX + 18, y: y, width: 90 + CGFloat(i * 37 % 60), height: 6), line)
                let width = (rect.width - 260) * CGFloat(40 + i * 29 % 55) / 100
                fill(c, CGRect(x: rect.minX + 220, y: y, width: width, height: 6), line)
            }
        }
        window(CGRect(x: 0, y: 72, width: 860, height: 877), Tint(0xfbfbfa), Tint(0xd9dddf), Tint(0xf0f1f1))
        window(CGRect(x: 868, y: 72, width: 644, height: 877), Tint(0x1d1f24), Tint(0x3a3e46), Tint(0x25282e))
        round(CGRect(x: 456, y: 6, width: 600, height: 60), 18, Tint(0xe8edef, 0.7))
        for i in 0..<11 {
            round(
                CGRect(x: 470 + CGFloat(i) * 53, y: 14, width: 44, height: 44), 10,
                Tint([0x8fa7b3, 0xa9b8a0, 0xb8a79a][i % 3]))
        }
    }
}
