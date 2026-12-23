import CoreGraphics
import Foundation

/// Hovering catches a character at once; resting on it sends it up, out of the way of what it covers.
public struct Pointer: Sendable {
    public static let shyAfter: TimeInterval = 2.5
    public private(set) var hovered: String?
    public private(set) var shy: Set<String> = []
    private var rest: (point: CGPoint, since: Date)?

    public init() {}

    public mutating func track(_ point: CGPoint, areas: [String: CGRect], now: Date, pressed: Bool) {
        shy = shy.filter { areas[$0]?.insetBy(dx: -24, dy: -30).contains(point) == true }
        let over = areas.keys.sorted().first { !shy.contains($0) && areas[$0]!.contains(point) }
        if over != hovered {
            hovered = over
            rest = nil
        }
        guard let over else { return }
        if let rest, hypot(point.x - rest.point.x, point.y - rest.point.y) < 4 {
            if now.timeIntervalSince(rest.since) >= Self.shyAfter, !pressed {
                shy.insert(over)
                hovered = nil
            }
        } else {
            rest = (point, now)
        }
    }
}
