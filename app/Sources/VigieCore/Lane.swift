import CoreGraphics
import Foundation

public enum Side: CaseIterable, Sendable { case left, right }

// One lane per side of the screen: down the edge, round the corner, then along the outer part of the bottom.
// A place on it is one number, the depth, so nobody ever crosses the middle of the screen.
public struct Lane: Equatable, Sendable {
    public let side: Side
    public let size: CGSize
    public static let margin: CGFloat = 34
    public static let floor: CGFloat = 25
    private static let corner: CGFloat = 70

    public init(side: Side, size: CGSize) {
        self.side = side
        self.size = size
    }

    private var straight: CGFloat { max(0, size.height - Self.floor - Self.corner) }
    private var arc: CGFloat { Self.corner * .pi / 2 }
    public var cornerDepth: CGFloat { straight + arc }
    public var length: CGFloat { cornerDepth + max(0, size.width * 0.3 - Self.margin - Self.corner) }

    public func point(_ depth: CGFloat, inset: CGFloat = 0) -> CGPoint {
        let x: CGFloat
        let y: CGFloat
        if depth <= straight {
            (x, y) = (Self.margin + inset, size.height - depth)
        } else if depth < cornerDepth {
            let angle = (depth - straight) / Self.corner
            let radius = Self.corner - inset
            x = Self.margin + Self.corner - radius * cos(angle)
            y = Self.floor + Self.corner - radius * sin(angle)
        } else {
            (x, y) = (Self.margin + Self.corner + depth - cornerDepth, Self.floor + inset)
        }
        return CGPoint(x: side == .left ? x : size.width - x, y: y)
    }

    // Climb angle of a swimmer moving toward the bottom centre; the way back is its opposite.
    public func pitch(_ depth: CGFloat) -> CGFloat {
        let steepest: CGFloat = 1.1
        if depth <= straight { return -steepest }
        if depth >= cornerDepth { return 0 }
        return -steepest * (1 - (depth - straight) / arc)
    }
}

public struct Stay: Equatable, Sendable {
    public let from: CGFloat
    public let to: CGFloat
    public var middle: CGFloat { (from + to) / 2 }
}

public enum Layout {
    // Depth tells the state: waiting at the surface, finished just below, workers in open water, those who watch or rest on the floor.
    public static func stays(_ residents: [(id: String, state: SessionState)], in lane: Lane) -> [String:
        Stay]
    {
        func ids(_ states: SessionState...) -> [String] {
            residents.filter { states.contains($0.state) }.map(\.id)
        }
        var result: [String: Stay] = [:]
        let restRoom: CGFloat = 74
        let surface: CGFloat = lane.side == .left ? 44 : 6
        let waiting = ids(.needsYou)
        let unread = ids(.unread)
        let resting = ids(.background) + ids(.idle, .unknown)
        let workers = ids(.working)

        let wanted =
            CGFloat(waiting.count) * 116 + CGFloat(unread.count) * 84 + CGFloat(resting.count) * restRoom
        let room = lane.length - surface - CGFloat(workers.count) * 90
        let squeeze = min(1, max(0.2, room / max(1, wanted)))

        var depth = surface
        for id in waiting {
            // The buoy takes the upper part of the stay, the diver hangs in the lower part.
            let hip = depth + 86 * squeeze
            result[id] = Stay(from: hip, to: hip)
            depth += 116 * squeeze
        }
        depth = max(depth, 90)
        for id in unread {
            let hip = depth + 56 * squeeze
            result[id] = Stay(from: hip, to: hip)
            depth += 84 * squeeze
        }

        let restWidth = CGFloat(resting.count) * restRoom * squeeze
        let restFrom = max(depth, min(lane.cornerDepth - 20, lane.length - restWidth))
        for (index, id) in resting.enumerated() {
            let middle = restFrom + (CGFloat(index) + 0.5) * restRoom * squeeze
            result[id] = Stay(from: middle, to: middle)
        }

        let gap: CGFloat = 40
        func share(_ ids: ArraySlice<String>, _ from: CGFloat, _ to: CGFloat) {
            let width = max(0, to - from) / CGFloat(max(1, ids.count))
            for (index, id) in ids.enumerated() {
                let start = from + CGFloat(index) * width
                let inner = min(gap, width / 3)
                result[id] = Stay(from: start + inner, to: start + width - inner)
            }
        }
        let floorFrom = restFrom + restWidth
        func roomEach(_ onFloor: Int) -> CGFloat {
            let onSide = workers.count - onFloor
            let side = onSide == 0 ? .infinity : (restFrom - depth) / CGFloat(onSide)
            let floor = onFloor == 0 ? .infinity : (lane.length - floorFrom) / CGFloat(onFloor)
            return min(side, floor)
        }
        let half = workers.count / 2
        let onFloor =
            half > 0 && roomEach(half) >= 150
            ? half : (0...workers.count).max { roomEach($0) < roomEach($1) } ?? 0
        let sideEnd = resting.isEmpty && onFloor == 0 ? lane.length : restFrom
        share(workers.dropLast(onFloor), depth, sideEnd)
        share(workers.suffix(onFloor), max(floorFrom, sideEnd), lane.length)
        return result
    }
}
