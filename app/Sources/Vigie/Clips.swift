import AppKit
import VigieCore

final class Clip {
    let sketches: [Sketch]
    let frames: [CGImage]
    let order: [Int]
    let seconds: [Double]
    let canvas: CGRect
    var duration: Double { seconds.reduce(0, +) }

    @MainActor init(_ sketches: [Sketch], order: [Int], seconds: [Double], scale: CGFloat) {
        let canvas = sketches.reduce(CGRect.null) { $0.union($1.bounds) }.insetBy(dx: -1, dy: -1).integral
        self.sketches = sketches
        self.order = order
        self.seconds = seconds
        self.canvas = canvas
        frames = sketches.map { sketch in
            let context = Clips.context(CGSize(width: canvas.width * scale, height: canvas.height * scale))
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -canvas.minX, y: -canvas.minY)
            sketch.draw(in: context)
            return context.makeImage()!
        }
    }

    func frame(at time: Double) -> Int {
        var left = time.truncatingRemainder(dividingBy: duration)
        for (frame, length) in zip(order, seconds) {
            if left < length { return frame }
            left -= length
        }
        return order[0]
    }

    // The render server flips through baked frames, so a moving diver costs this process nothing.
    @MainActor var animation: CAAnimation {
        let flip = CAKeyframeAnimation(keyPath: "contents")
        flip.calculationMode = .discrete
        flip.values = order.map { frames[$0] }
        var time = 0.0
        flip.keyTimes =
            [0]
            + seconds.map {
                time += $0
                return NSNumber(value: min(1, time / duration))
            }
        flip.duration = duration
        flip.repeatCount = .infinity
        flip.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 24, preferred: 15)
        return flip
    }
}

@MainActor
final class Clips {
    let badges = Badges()
    private let cache = NSCache<NSString, Clip>()
    var pixels: CGFloat = 2.5 { didSet { if pixels != oldValue { cache.removeAllObjects() } } }

    init() { cache.totalCostLimit = 48 << 20 }

    func clip(_ role: Role, _ act: Act) -> Clip {
        let key = "\(role) \(act)" as NSString
        if let known = cache.object(forKey: key) { return known }
        let art = DiverArt(outfit: Outfit(role), act: act)
        let made: Clip
        let scale = pixels * DiverArt.scale
        switch act {
        case .rest:
            made = Clip(
                [art.sketch(0), art.sketch(0.25), art.sketch(0.5), art.sketch(0, peek: true)],
                order: [0, 1, 2, 1, 0, 1, 2, 1, 0, 3],
                seconds: [1.6, 0.4, 1.6, 0.4, 1.6, 0.4, 1.6, 0.4, 1.2, 1.8], scale: scale)
        case .vigil:
            made = Clip(
                (0..<12).map { art.sketch(CGFloat($0) / 12, blink: $0 == 7) }, order: Array(0..<12),
                seconds: Array(repeating: 0.75, count: 12), scale: scale)
        case .wave(let level):
            let count = 12
            let waves = [2, 3, 4][min(level, 2)]
            let pause = [5.0, 3.0, 1.6][min(level, 2)]
            let cycle = Array(repeating: Array(0..<count), count: waves).flatMap { $0 }
            made = Clip(
                (0..<count).map { art.sketch(CGFloat($0) / CGFloat(count)) } + [art.sketch(0, blink: true)],
                order: cycle + [0, count, 0],
                seconds: cycle.map { _ in 0.085 } + [pause * 0.4, 0.13, pause * 0.6], scale: scale)
        default:
            let (count, duration) = Self.pace(act)
            made = Clip(
                (0..<count).map { art.sketch(CGFloat($0) / CGFloat(count)) },
                order: Array(0..<count), seconds: Array(repeating: duration / Double(count), count: count),
                scale: scale)
        }
        cache.setObject(made, forKey: key, cost: made.frames.reduce(0) { $0 + $1.bytesPerRow * $1.height })
        return made
    }

    func fish(_ role: Role) -> Clip {
        let key = "fish \(role.team)" as NSString
        if let known = cache.object(forKey: key) { return known }
        let art = FishArt(accent: Outfit(role).accent)
        let made = Clip(
            (0..<6).map { art.sketch(CGFloat($0) / 6) }, order: Array(0..<6),
            seconds: Array(repeating: 0.1, count: 6), scale: pixels)
        cache.setObject(made, forKey: key)
        return made
    }

    lazy var bubble: CGImage = {
        let context = Self.context(CGSize(width: 32, height: 32))
        context.setFillColor(Tint(0xdff5f6, 0.5).cg)
        context.fillEllipse(in: CGRect(x: 4, y: 4, width: 24, height: 24))
        context.setStrokeColor(Tint(0x1d5a6b, 0.75).cg)
        context.setLineWidth(5)
        context.strokeEllipse(in: CGRect(x: 4, y: 4, width: 24, height: 24))
        context.setStrokeColor(Tint(0xfafdfb).cg)
        context.setLineWidth(2.6)
        context.strokeEllipse(in: CGRect(x: 5.4, y: 5.4, width: 21.2, height: 21.2))
        context.setFillColor(Tint(0xffffff).cg)
        context.fillEllipse(in: CGRect(x: 9, y: 17, width: 6, height: 6))
        return context.makeImage()!
    }()

    private static func pace(_ act: Act) -> (Int, Double) {
        switch act {
        case .scooter: (10, 0.8)
        case .chart: (12, 4)
        case .slate: (15, 2.4)
        case .spyglass: (14, 3.6)
        case .conduct: (14, 1.6)
        case .hammer: (16, 1.5)
        case .present: (20, 2.6)
        case .fogged: (16, 4)
        default: (16, 1.6)
        }
    }

    static func context(_ size: CGSize) -> CGContext {
        CGContext(
            data: nil, width: Int(ceil(size.width)), height: Int(ceil(size.height)), bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }
}
