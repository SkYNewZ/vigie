import AppKit
import QuartzCore

enum Backdrop {
    static let light = rgb(0xf3f1ec)
    static let dark = rgb(0x1d2126)
}

func label(_ text: String, at origin: CGPoint, size: CGFloat = 10, colour: CGColor = rgb(0x6b7480)) -> CATextLayer {
    let layer = CATextLayer()
    layer.string = text
    layer.font = NSFont.systemFont(ofSize: size, weight: .medium)
    layer.fontSize = size
    layer.foregroundColor = colour
    layer.contentsScale = 2
    layer.anchorPoint = .zero
    layer.frame = CGRect(origin: origin, size: CGSize(width: 220, height: size + 5))
    return layer
}

func block(_ frame: CGRect, _ colour: CGColor, radius: CGFloat = 0) -> CALayer {
    let layer = CALayer()
    layer.frame = frame
    layer.backgroundColor = colour
    layer.cornerRadius = radius
    return layer
}

func export(_ root: CALayer, to url: URL, scale: CGFloat = 2) {
    let size = root.bounds.size
    let context = CGContext(
        data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: scale, y: scale)
    root.render(in: context)
    let image = NSBitmapImageRep(cgImage: context.makeImage()!)
    try! image.representation(using: .png, properties: [:])!.write(to: url)
    print(url.path)
}

@MainActor
enum Render {
    static let rows: [(String, Act, Int)] = [
        ("working · read", .read, 0), ("working · write", .hammer, 0), ("working · run", .crank, 0),
        ("working · web", .spy, 0), ("working · delegate + helpers", .carry, 2),
        ("needs_you · first minute", .wave(0), 0), ("needs_you · after 1 min", .wave(1), 0),
        ("needs_you · after 5 min", .wave(2), 0), ("unread", .present, 0), ("idle · on a window edge", .sit, 0),
        ("idle · on the ground", .nap, 0), ("unknown", .stand, 0), ("on the way · walk", .walk, 0),
        ("on the way · up to a window", .float, 0),
    ]

    static func looks() -> [Look] {
        (0..<10).map { Look(project: ["boutique", "tableau-de-bord", "maison", "media", "meteo"][$0 % 5], id: "demo-\($0)") }
            + [Look(project: "maison", id: "x", codex: true), Look(project: "meteo", id: "y", codex: true)]
    }

    static func place(_ look: Look, _ act: Act, phase: Double? = nil, at point: CGPoint, in root: CALayer, helpers: Int = 0, faded: Bool = false) {
        let figure = Figure(look: look)
        figure.play(act, phase: phase)
        figure.position = point
        if faded { figure.opacity = 0.38 }
        root.addSublayer(figure)
        for k in 0..<helpers {
            let small = Figure(look: Look(project: "", id: "h\(k)", helper: true).recoloured(like: look))
            small.play(.carry, phase: 0.2 + 0.3 * Double(k))
            small.position = CGPoint(x: point.x - 24 - 20 * CGFloat(k), y: point.y)
            root.addSublayer(small)
        }
    }

    static func states(to url: URL) {
        let all = looks()
        let rowHeight: CGFloat = 78
        let half: CGFloat = 330
        let width = 190 + 2 * half
        let height = CGFloat(rows.count + 3) * rowHeight + 30
        let root = block(CGRect(x: 0, y: 0, width: width, height: height), Backdrop.light)
        root.addSublayer(block(CGRect(x: 190 + half, y: 0, width: half, height: height), Backdrop.dark))
        func row(_ index: Int) -> CGFloat { height - 30 - CGFloat(index + 1) * rowHeight + 14 }
        for (index, (name, act, helpers)) in rows.enumerated() {
            let y = row(index)
            root.addSublayer(label(name, at: CGPoint(x: 14, y: y + 14)))
            for side in 0..<2 {
                for k in 0..<4 {
                    let look = k == 3 ? all[10 + side] : all[(index * 3 + k + side * 5) % 10]
                    let x = 190 + CGFloat(side) * half + 62 + CGFloat(k) * 76
                    if act == .sit { root.addSublayer(block(CGRect(x: x - 22, y: y - 14, width: 44, height: 14), rgb(0x8a929c, 0.35), radius: 2)) }
                    place(look, act, at: CGPoint(x: x, y: y), in: root, helpers: k == 0 ? helpers : 0)
                }
            }
        }
        let cast = row(rows.count)
        root.addSublayer(label("the cast · one look per session", at: CGPoint(x: 14, y: cast + 14)))
        let lost = row(rows.count + 1)
        root.addSublayer(label("data lost · frozen and faded", at: CGPoint(x: 14, y: lost + 14)))
        let codex = row(rows.count + 2)
        root.addSublayer(label("Codex folk · helmet, pack, antenna", at: CGPoint(x: 14, y: codex + 14)))
        for side in 0..<2 {
            for k in 0..<5 {
                let x = 190 + CGFloat(side) * half + 40 + CGFloat(k) * 62
                place(all[k + side * 5], .stand, at: CGPoint(x: x, y: cast), in: root)
                place(all[(k * 3 + side) % 10], [.hammer, .wave(1), .read, .nap, .carry][k], at: CGPoint(x: x, y: lost), in: root, faded: true)
                place(Look(project: ["boutique", "maison", "media", "meteo", "tableau-de-bord"][k], id: "c\(k)", codex: true), [.stand, .hammer, .wave(1), .crank, .sit][k], at: CGPoint(x: x, y: codex), in: root)
            }
        }
        export(root, to: url)
    }

    static func strip(to url: URL) {
        let all = looks()
        let acts: [(String, Act)] = [
            ("read", .read), ("write", .hammer), ("run", .crank), ("web", .spy), ("delegate", .carry),
            ("needs_you 0", .wave(0)), ("needs_you 1", .wave(1)), ("needs_you 2", .wave(2)),
            ("unread", .present), ("idle", .nap), ("idle edge", .sit), ("float", .float),
        ]
        let frames = 8
        let rowHeight: CGFloat = 80
        let cell: CGFloat = 78
        let width = 110 + CGFloat(frames) * cell
        let height = CGFloat(acts.count) * rowHeight + 24
        let root = block(CGRect(x: 0, y: 0, width: width, height: height), Backdrop.light)
        for (index, (name, act)) in acts.enumerated() {
            let y = height - CGFloat(index + 1) * rowHeight + 14
            let dark = (5...7).contains(index) || index == 9
            if dark { root.addSublayer(block(CGRect(x: 0, y: y - 14, width: width, height: rowHeight), Backdrop.dark)) }
            root.addSublayer(label(name, at: CGPoint(x: 12, y: y + 14), colour: dark ? rgb(0xaab3bd) : rgb(0x6b7480)))
            for frame in 0..<frames {
                let x = 110 + CGFloat(frame) * cell + 30
                place(all[(index * 7 + 2) % 12], act, phase: Double(frame) / Double(frames), at: CGPoint(x: x, y: y), in: root)
            }
        }
        export(root, to: url)
    }
}

extension Look {
    func recoloured(like other: Look) -> Look {
        var copy = self
        copy.colour = other.colour
        return copy
    }
}

extension Render {
    static func desk(to url: URL) {
        let port = ProcessInfo.processInfo.environment["VIGIE_PORT"] ?? "4792"
        guard let data = try? Data(contentsOf: URL(string: "http://127.0.0.1:\(port)/api/snapshot")!),
            let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data)
        else { return print("desk.png skipped: no demo server on \(port)") }
        let size = CGSize(width: 1512, height: 982)
        let root = block(CGRect(origin: .zero, size: size), rgb(0x8e999e))
        root.addSublayer(block(CGRect(x: 0, y: 958, width: 1512, height: 24), rgb(0xf4f4f4, 0.7)))
        let window = CGRect(x: 330, y: 170, width: 860, height: 620)
        let back = block(CGRect(x: 90, y: 250, width: 700, height: 600), rgb(0x23272d), radius: 12)
        root.addSublayer(back)
        let front = block(window, rgb(0xfdfdfc), radius: 12)
        front.borderColor = rgb(0x000000, 0.18)
        front.borderWidth = 0.5
        front.addSublayer(block(CGRect(x: 0, y: 592, width: 860, height: 28), rgb(0xececea)))
        front.masksToBounds = true
        for k in 0..<3 { front.addSublayer(block(CGRect(x: 12 + 20 * CGFloat(k), y: 600, width: 12, height: 12), rgb(0xc9c9c6), radius: 6)) }
        for k in 0..<9 { front.addSublayer(block(CGRect(x: 40, y: 530 - 52 * CGFloat(k), width: [520, 640, 380, 700, 460, 580, 300, 660, 420][k], height: 12), rgb(0xe4e4e1), radius: 6)) }
        root.addSublayer(front)
        let dock = block(CGRect(x: 446, y: 8, width: 620, height: 64), rgb(0xf2f2f2, 0.45), radius: 18)
        for k in 0..<11 { dock.addSublayer(block(CGRect(x: 10 + 55 * CGFloat(k), y: 8, width: 48, height: 48), rgb(0xffffff, 0.55), radius: 11)) }
        root.addSublayer(dock)

        let director = Director(world: World(visible: CGRect(x: 0, y: 78, width: 1512, height: 880), window: window), still: true)
        director.root.frame = root.bounds
        root.addSublayer(director.root)
        director.update(snapshot.sessions)
        if let waiting = director.cast.values.first(where: { $0.wish.act == .wave(1) }) { director.ask(waiting, now: .now) }
        director.hover(director.cast.values.first { $0.session.state == .unread })
        export(root, to: url)
    }
}
