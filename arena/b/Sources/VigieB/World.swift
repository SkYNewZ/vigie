import AppKit

struct World: Equatable {
    var visible: CGRect
    var window: CGRect?

    var ground: CGFloat { visible.minY + 3 }

    var ledge: CGRect? {
        guard let window, window.width >= 260, window.maxY + 50 <= visible.maxY,
            window.maxY >= visible.minY + 140
        else { return nil }
        return CGRect(x: max(window.minX, visible.minX), y: window.maxY, width: min(window.maxX, visible.maxX) - max(window.minX, visible.minX), height: 0)
    }

    // Bounds only: window titles would need the Screen Recording permission.
    @MainActor static func read(on screen: NSScreen) -> World {
        let origin = screen.frame.origin
        let visible = screen.visibleFrame.offsetBy(dx: -origin.x, dy: -origin.y)
        let top = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let me = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        for entry in list {
            guard entry[kCGWindowLayer] as? Int == 0, entry[kCGWindowOwnerPID] as? Int32 != me,
                (entry[kCGWindowAlpha] as? Double ?? 1) > 0.1,
                let box = entry[kCGWindowBounds] as? NSDictionary, let bounds = CGRect(dictionaryRepresentation: box),
                bounds.width >= 200, bounds.height >= 120
            else { continue }
            let frame = CGRect(x: bounds.minX - origin.x, y: top - bounds.maxY - origin.y, width: bounds.width, height: bounds.height)
            guard frame.intersects(visible) else { continue }
            return World(visible: visible, window: frame)
        }
        return World(visible: visible, window: nil)
    }
}

struct Wish: Equatable {
    let id: String
    let project: String
    let act: Act
    let perch: Bool
    let helpers: Int
}

enum Casting {
    static let helperCap = 3

    static func waveLevel(waited seconds: Double) -> Int { seconds < 60 ? 0 : seconds < 300 ? 1 : 2 }

    static func wish(_ session: Session, now: Double) -> Wish {
        let waited = max(0, (now - (session.since ?? now)) / 1000)
        var act = Act.stand
        var perch = false
        switch session.state {
        case .working:
            act = ["read": .read, "write": .hammer, "run": .crank, "web": .spy][session.action?.kind ?? ""] ?? .carry
        case .needsYou:
            let level = waveLevel(waited: waited)
            act = .wave(level)
            perch = level == 2
        case .unread: act = .present
        case .idle:
            perch = waited < 30 * 60
            act = .nap
        case .unknown: act = .stand
        }
        return Wish(id: session.id, project: session.project ?? "", act: act, perch: perch, helpers: min(session.runningAgents, helperCap))
    }

    static func arrange(_ wishes: [Wish], in world: World) -> [String: CGPoint] {
        var spots: [String: CGPoint] = [:]
        var grounded = wishes
        if let ledge = world.ledge {
            let seats = min(4, Int((ledge.width - 120) / 44))
            let perched = wishes.filter(\.perch).sorted { ($0.act != .nap ? 0 : 1) < ($1.act != .nap ? 0 : 1) }.prefix(max(0, seats))
            for (index, wish) in perched.enumerated() {
                spots[wish.id] = CGPoint(x: ledge.maxX - 34 - 44 * CGFloat(index), y: ledge.minY)
            }
            grounded.removeAll { spots[$0.id] != nil }
        }
        guard !grounded.isEmpty else { return spots }

        var widths: [CGFloat] = []
        for (index, wish) in grounded.enumerated() {
            let gap: CGFloat = index > 0 && grounded[index - 1].project != wish.project ? 26 : 0
            widths.append(58 + 20 * CGFloat(wish.helpers) + gap)
        }
        let total = widths.reduce(0, +)
        let inset = world.visible.insetBy(dx: 10, dy: 0)
        if let window = world.window, window.minY < world.ground + 70, window.maxY > world.ground {
            let left = inset.minX...max(inset.minX, window.minX - 6)
            let right = min(inset.maxX, window.maxX + 6)...inset.maxX
            let leftRoom = left.upperBound - left.lowerBound
            let rightRoom = right.upperBound - right.lowerBound
            var squeeze = min(1, (leftRoom + rightRoom) / total)
            while squeeze >= 0.76 {
                let leftFit = widths.indices.prefix { widths[...$0].reduce(0, +) * squeeze <= leftRoom }.count
                let rest = widths[leftFit...].reduce(0, +) * squeeze
                if rest <= rightRoom {
                    lay(grounded[..<leftFit], widths[..<leftFit], from: left.lowerBound, squeeze: squeeze, into: &spots, world)
                    lay(grounded[leftFit...], widths[leftFit...], from: right.upperBound - rest, squeeze: squeeze, into: &spots, world)
                    return spots
                }
                squeeze -= 0.04
            }
        }
        let room = inset.width
        let squeeze = min(1, room / total)
        var half = 0
        var sum: CGFloat = 0
        while half < widths.count, sum + widths[half] <= total / 2 + 1 {
            sum += widths[half]
            half += 1
        }
        lay(grounded[..<half], widths[..<half], from: inset.minX, squeeze: squeeze, into: &spots, world)
        let rest = widths[half...].reduce(0, +) * squeeze
        lay(grounded[half...], widths[half...], from: inset.maxX - rest, squeeze: squeeze, into: &spots, world)
        return spots
    }

    private static func lay(_ wishes: ArraySlice<Wish>, _ widths: ArraySlice<CGFloat>, from start: CGFloat, squeeze: CGFloat, into spots: inout [String: CGPoint], _ world: World) {
        var x = start
        for (wish, width) in zip(wishes, widths) {
            let slot = width * squeeze
            spots[wish.id] = CGPoint(x: x + slot - 29 * squeeze, y: world.ground)
            x += slot
        }
    }

    static func hit(_ point: CGPoint, feet: CGPoint) -> Bool {
        abs(point.x - feet.x) <= 19 && point.y >= feet.y - 11 && point.y <= feet.y + 52
    }
}

func formatElapsed(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 60 else { return "moins d’une minute" }
    let minutes = Int(min(seconds, 1e9)) / 60
    if minutes < 60 { return "\(minutes) min" }
    if minutes < 24 * 60 { return "\(minutes / 60) h \(String(format: "%02d", minutes % 60))" }
    return "\(minutes / (24 * 60)) j"
}
